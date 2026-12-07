#!/usr/bin/env bash
# ==============================================================================
# lib/ssl.sh — выпуск и автопродление сертификатов Let's Encrypt (Certbot)
#              ECDSA P-256 + deploy-hook для перезагрузки Nginx и Remnanode (Hysteria2)
# ==============================================================================

[[ -n "${_EASY_REMNA_SSL_LOADED:-}" ]] && return 0
_EASY_REMNA_SSL_LOADED=1

# Основное имя сертификата (lineage) в /etc/letsencrypt/live/<name>/
get_cert_name() {
    printf '%s' "${MAIN_DOMAIN}"
}

get_cert_fullchain() {
    printf '/etc/letsencrypt/live/%s/fullchain.pem' "$(get_cert_name)"
}

get_cert_privkey() {
    printf '/etc/letsencrypt/live/%s/privkey.pem' "$(get_cert_name)"
}

# Устанавливает deploy-hook для автоматической перезагрузки Nginx и Hysteria2 после продления
install_certbot_deploy_hook() {
    mkdir -p /etc/letsencrypt/renewal-hooks/deploy
    cat > /etc/letsencrypt/renewal-hooks/deploy/easy-remna-reload.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

# Безопасные права на чтение ключей (root:root 640 для archive, чтобы remnanode в контейнере под root мог читать)
if [[ -d /etc/letsencrypt/live ]]; then
    chmod 755 /etc/letsencrypt/live /etc/letsencrypt/archive 2>/dev/null || true
fi

# Перезагружаем Nginx без разрыва соединений
if systemctl is-active --quiet nginx; then
    nginx -t && systemctl reload nginx
fi

# Перезапускаем Remnanode, чтобы Xray-core (Hysteria2 UDP 443) подхватил обновлённый сертификат
if command -v docker >/dev/null 2>&1 && docker ps --format '{{.Names}}' | grep -qx 'remnanode'; then
    docker restart remnanode >/dev/null 2>&1 || true
fi

logger -t easy-remna "SSL certificate renewed and applied to nginx/remnanode (${RENEWED_DOMAINS:-unknown})"
EOF
    chmod 750 /etc/letsencrypt/renewal-hooks/deploy/easy-remna-reload.sh
}

# Выпуск или расширение единого SAN-сертификата Let's Encrypt на все домены сервера
issue_ssl_certificates() {
    local email="${LE_EMAIL:-}"
    local method="${SSL_METHOD:-http01}"
    local cert_name
    cert_name="$(get_cert_name)"

    [[ -n "$MAIN_DOMAIN" ]] || die "MAIN_DOMAIN не задан."
    [[ -n "$email" ]] || die "LE_EMAIL не задан."

    log_step "Выпуск сертификатов Let's Encrypt (метод: ${method}, ключ: ECDSA P-256)"

    local domains=()
    mapfile -t domains < <(get_unique_domains)
    local d_args=()
    local d
    for d in "${domains[@]}"; do
        d_args+=("-d" "$d")
    done
    log_info "Домены в SAN-сертификате: ${domains[*]}"

    mkdir -p "$ACME_WEB_ROOT"
    chown -R www-data:www-data "$ACME_WEB_ROOT" 2>/dev/null || true

    install_certbot_deploy_hook

    local common_args=(
        certonly
        --non-interactive
        --agree-tos
        --email "$email"
        --cert-name "$cert_name"
        --key-type ecdsa
        --elliptic-curve secp256r1
        --expand
        --keep-until-expiring
        "${d_args[@]}"
    )

    if [[ "$method" == "dns-cloudflare" ]]; then
        [[ -n "${CF_API_TOKEN:-}" ]] || die "Для dns-cloudflare требуется CF_API_TOKEN."
        local cf_ini="${EASY_REMNA_ETC}/cloudflare.ini"
        mkdir -p "$EASY_REMNA_ETC"
        printf 'dns_cloudflare_api_token = %s\n' "$CF_API_TOKEN" > "$cf_ini"
        chmod 600 "$cf_ini"
        certbot "${common_args[@]}" \
            --dns-cloudflare \
            --dns-cloudflare-credentials "$cf_ini" \
            --dns-cloudflare-propagation-seconds 25
    else
        # HTTP-01: если nginx уже активен и отдаёт ACME webroot — используем webroot, иначе standalone
        if systemctl is-active --quiet nginx && [[ -f /etc/nginx/conf.d/00-acme-http.conf ]]; then
            certbot "${common_args[@]}" --webroot -w "$ACME_WEB_ROOT"
        else
            local was_running="false"
            if systemctl is-active --quiet nginx; then
                was_running="true"
                systemctl stop nginx
            fi
            if ! certbot "${common_args[@]}" --standalone --http-01-port 80; then
                [[ "$was_running" == "true" ]] && systemctl start nginx || true
                die "Не удалось выпустить сертификат Let's Encrypt. Проверьте A-записи DNS и доступность порта 80."
            fi
            # Переводим renewal-конфиг на webroot, чтобы автопродление работало без остановки nginx
            local renewal_conf="/etc/letsencrypt/renewal/${cert_name}.conf"
            if [[ -f "$renewal_conf" ]]; then
                python3 - "$renewal_conf" "$ACME_WEB_ROOT" "${domains[@]}" <<'PYEOF'
import sys, re
from pathlib import Path

conf_path = Path(sys.argv[1])
webroot = sys.argv[2]
domains = sys.argv[3:]
txt = conf_path.read_text(encoding="utf-8")
txt = re.sub(r"(?m)^authenticator\s*=\s*standalone\s*$", "authenticator = webroot", txt)
if "webroot_path" not in txt:
    txt = re.sub(r"(?m)^(authenticator\s*=\s*webroot\s*)$", rf"\1\nwebroot_path = {webroot},", txt)
if "[[webroot_map]]" not in txt:
    mapping = "\n[[webroot_map]]\n" + "\n".join(f"{d} = {webroot}" for d in domains) + "\n"
    txt += mapping
conf_path.write_text(txt, encoding="utf-8")
PYEOF
            fi
            [[ "$was_running" == "true" ]] && systemctl start nginx || true
        fi
    fi

    # Проверка наличия файлов сертификата
    local fullchain privkey
    fullchain="$(get_cert_fullchain)"
    privkey="$(get_cert_privkey)"
    [[ -s "$fullchain" && -s "$privkey" ]] || die "Файлы сертификата не найдены после выпуска: ${fullchain}"

    # Включаем таймер автопродления certbot
    if systemctl list-unit-files | grep -q '^certbot\.timer'; then
        systemctl enable --now certbot.timer >/dev/null 2>&1 || true
        log_ok "Таймер автопродления certbot.timer активен."
    else
        cat > /etc/cron.d/easy-remna-certbot <<'EOF'
SHELL=/bin/sh
PATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin
17 2,14 * * * root certbot renew -q
EOF
        chmod 644 /etc/cron.d/easy-remna-certbot
        log_ok "Cron автопродления certbot настроен."
    fi

    log_ok "Сертификат Let's Encrypt готов: ${fullchain}"
}

renew_ssl_certificates() {
    log_step "Проверка/принудительное продление сертификатов Let's Encrypt"
    local dry="${1:-false}"
    if [[ "$dry" == "true" ]]; then
        certbot renew --dry-run
    else
        certbot renew
    fi
    log_ok "Проверка продления завершена."
}

ssl_status() {
    certbot certificates 2>/dev/null || echo "Certbot сертификаты не найдены."
    printf '\n'
    systemctl status certbot.timer --no-pager -l 2>/dev/null | head -n 15 || true
}
