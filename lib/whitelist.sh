#!/usr/bin/env bash
# ==============================================================================
# lib/whitelist.sh — настройка обхода «белых списков» (БС) и жёсткого DPI/ТСПУ
#                    (без Reality! Совместимо с XHTTP + Hysteria2 + Nginx 443)
#
# Поддерживаемые применимые механизмы:
#   1. anti-dpi   — XHTTP padding (xPaddingBytes), чанки packet-up, xmux-ротация
#                   соединений (против 16-20 КБ TCP-заморозки), TLS ClientHello fragment
#   2. cdn        — обход БС с ЕДИНОГО зарубежного VPS через легитимные CDN-фронты:
#      (single-cdn) VK Cloud CDN, Yandex Cloud CDN, EdgeCenter, Selectel, Gcore,
#                   Cloudflare, Fastly, AWS CloudFront или custom reverse-proxy.
#                   Второй случайный XHTTP путь в режиме packet-up (HTTP/1.1 без WS),
#                   строгий anti-cache (Cache-Control: no-store + gzip off),
#                   авто-загрузка и схлопывание CIDR (Real-IP + fail2ban ignoreip),
#                   мульти-CDN фронты (cdn-fronts.json), cross-CDN split downloadSettings,
#                   опц. Origin-Verify заголовок и зеркало подписок через CDN.
#   3. ru-bridge  — пресет для входной ноды в РФ-облаке (Yandex/VK/Selectel/etc.):
#                   packet-up + anti-dpi + fragment на плече мост->Exit + жёсткий блок
#                   облачных metadata IP (169.254.0.0/16, 100.64.0.0/10, fd00:ec2::254/128)
#   4. salamander — опциональная UDP-обфускация Hysteria2 (ВЫКЛ по умолчанию, т.к.
#                   скрывает QUIC и отключает HTTP/3-заглушку для обычных браузеров)
# ==============================================================================

[[ -n "${_EASY_REMNA_WHITELIST_LOADED:-}" ]] && return 0
_EASY_REMNA_WHITELIST_LOADED=1

readonly WL_TRUSTED_IPS_FILE="${EASY_REMNA_ETC}/cdn-trusted-ips.list"
readonly WL_CDN_FRONTS_DEFAULT="${EASY_REMNA_ETC}/cdn-fronts.json"
readonly NGINX_REALIP_SNIPPET="/etc/nginx/snippets/easy-remna-realip.conf"

_wl_upper() { printf '%s' "$1" | tr '[:lower:]' '[:upper:]'; }
_wl_lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

_wl_cdn_helper() {
    local p="${SCRIPT_DIR:-$EASY_REMNA_HOME}/tools/cdn_helper.py"
    [[ -f "$p" ]] || p="${EASY_REMNA_HOME}/tools/cdn_helper.py"
    printf '%s' "$p"
}

_wl_cdn_catalog() {
    local p="${SCRIPT_DIR:-$EASY_REMNA_HOME}/config/cdn-providers.json"
    [[ -f "$p" ]] || p="${EASY_REMNA_HOME}/config/cdn-providers.json"
    printf '%s' "$p"
}

_wl_fronts_file() {
    printf '%s' "${WL_CDN_FRONTS_FILE:-$WL_CDN_FRONTS_DEFAULT}"
}

# Преобразует номер меню (1..9) или алиас в канонический ID CDN-провайдера
whitelist_resolve_cdn_provider() {
    local raw
    raw="$(_wl_lower "${1:-}")"
    case "$raw" in
        1|vk|vkcloud|vk-cloud|mcs|mailru)          printf 'vk' ;;
        2|yandex|yc|ya|yandexcloud|yandex-cloud)   printf 'yandex' ;;
        3|edgecenter|ec|edge-center)               printf 'edgecenter' ;;
        4|selectel|sel)                            printf 'selectel' ;;
        5|gcore|g-core)                            printf 'gcore' ;;
        6|cloudflare|cf)                           printf 'cloudflare' ;;
        7|fastly)                                  printf 'fastly' ;;
        8|cloudfront|aws|aws-cloudfront)           printf 'cloudfront' ;;
        9|custom|proxy|other)                      printf 'custom' ;;
        *) return 1 ;;
    esac
}

# Выводит компактный нумерованный список CDN-провайдеров
whitelist_print_cdn_menu() {
    if is_en; then
        cat <<'EOF'
  CDN provider (single-VPS whitelist bypass, XHTTP packet-up):
    1) vk          — VK Cloud CDN       [RU · High for whitelists] (AS47764/AS47541)
    2) yandex      — Yandex Cloud CDN   [RU · High for whitelists] (AS200350)
    3) edgecenter  — EdgeCenter CDN     [RU · High for whitelists] (public IP API + AS210756)
    4) selectel    — Selectel CDN       [RU · High for whitelists] (AS49505)
    5) gcore       — Gcore CDN          [Global · Medium]          (1 TB/mo Free, IP API)
    6) cloudflare  — Cloudflare CDN     [Global · Medium]          (often throttled by TSPU)
    7) fastly      — Fastly CDN         [Global · Medium]          (official IP API)
    8) cloudfront  — AWS CloudFront     [Global · Medium]          (1 TB/mo Free, ip-ranges.json)
    9) custom      — Custom CDN / reverse-proxy (manual CIDRs)
EOF
        return 0
    fi
    cat <<'EOF'
  CDN-провайдер (для обхода БС с одного зарубежного VPS, XHTTP packet-up):
    1) vk          — VK Cloud CDN       [РФ · Высокая для БС] (AS47764/AS47541)
    2) yandex      — Yandex Cloud CDN   [РФ · Высокая для БС] (AS200350)
    3) edgecenter  — EdgeCenter CDN     [РФ · Высокая для БС] (публичный IP API + AS210756)
    4) selectel    — Selectel CDN       [РФ · Высокая для БС] (AS49505)
    5) gcore       — Gcore CDN          [Глоб. · Средняя]     (1 ТБ/мес Free, IP API)
    6) cloudflare  — Cloudflare CDN     [Глоб. · Средняя]     (часто режется ТСПУ в РФ)
    7) fastly      — Fastly CDN         [Глоб. · Средняя]     (офиц. IP API)
    8) cloudfront  — AWS CloudFront     [Глоб. · Средняя]     (1 ТБ/мес Free, ip-ranges.json)
    9) custom      — Свой CDN / reverse-proxy (ручные CIDR)
EOF
}

# Подгружает оптимальные параметры чанков/заголовков из config/cdn-providers.json
whitelist_apply_cdn_preset() {
    local prov="$1"
    local force="${2:-false}"
    local helper catalog
    helper="$(_wl_cdn_helper)"
    catalog="$(_wl_cdn_catalog)"
    [[ -f "$helper" && -f "$catalog" ]] || return 0

    local p_post p_int p_pad p_hdr
    p_post="$(python3 "$helper" --catalog "$catalog" get-preset "$prov" --field sc_max_post_bytes 2>/dev/null || echo 500000)"
    p_int="$(python3 "$helper" --catalog "$catalog" get-preset "$prov" --field sc_min_interval_ms 2>/dev/null || echo 30)"
    p_pad="$(python3 "$helper" --catalog "$catalog" get-preset "$prov" --field xpadding_bytes 2>/dev/null || echo 100-1000)"
    p_hdr="$(python3 "$helper" --catalog "$catalog" get-preset "$prov" --field realip_header 2>/dev/null || echo X-Forwarded-For)"

    if [[ "$force" == "true" || -z "${WL_SC_MAX_POST_BYTES:-}" ]]; then
        WL_SC_MAX_POST_BYTES="$p_post"
    fi
    if [[ "$force" == "true" || -z "${WL_SC_MIN_INTERVAL_MS:-}" ]]; then
        WL_SC_MIN_INTERVAL_MS="$p_int"
    fi
    if [[ "$force" == "true" || -z "${WL_XPADDING_BYTES:-}" ]]; then
        WL_XPADDING_BYTES="$p_pad"
    fi
    if [[ "$force" == "true" || -z "${WL_CDN_REALIP_HEADER:-}" ]]; then
        WL_CDN_REALIP_HEADER="$p_hdr"
    fi
}

# Гарантирует, что основной WL_CDN_DOMAIN зарегистрирован в cdn-fronts.json
_wl_sync_primary_front() {
    [[ "${WL_CDN_ENABLED:-false}" == "true" && -n "${WL_CDN_DOMAIN:-}" ]] || return 0
    local helper catalog ffile
    helper="$(_wl_cdn_helper)"
    catalog="$(_wl_cdn_catalog)"
    ffile="$(_wl_fronts_file)"
    WL_CDN_FRONTS_FILE="$ffile"
    [[ -f "$helper" && -f "$catalog" ]] || return 0

    if [[ ! -f "$ffile" ]] || [[ "$(python3 "$helper" list-fronts --file "$ffile" --json 2>/dev/null || echo '[]')" == "[]" ]]; then
        local prov="${WL_CDN_PROVIDER:-custom}"
        local resolved_prov
        resolved_prov="$(whitelist_resolve_cdn_provider "$prov" 2>/dev/null || echo custom)"
        python3 "$helper" --catalog "$catalog" add-front \
            --file "$ffile" \
            --provider "$resolved_prov" \
            --domain "$WL_CDN_DOMAIN" \
            --sni "${WL_CDN_SNI:-$WL_CDN_DOMAIN}" \
            --host-header "${WL_CDN_HOST_HEADER:-$WL_CDN_DOMAIN}" \
            --origin-host "${MAIN_DOMAIN:-}" \
            --sc-max-post "${WL_SC_MAX_POST_BYTES:-0}" \
            --download-domain "${WL_DOWNLOAD_DOMAIN:-}" \
            --download-path "${WL_DOWNLOAD_PATH:-}" >/dev/null 2>&1 || true
    fi
}

# Генерирует и сохраняет шпаргалки настройки ЛК CDN в /etc/easy-remna/cdn-guide-*.txt
whitelist_cdn_guide() {
    load_config
    local target="${1:-all}"
    local helper catalog ffile
    helper="$(_wl_cdn_helper)"
    catalog="$(_wl_cdn_catalog)"
    ffile="$(_wl_fronts_file)"
    [[ -f "$helper" && -f "$catalog" ]] || die "Не найден tools/cdn_helper.py или config/cdn-providers.json"

    local origin="${MAIN_DOMAIN:-example.com}"
    local cpath="${WL_CDN_XHTTP_PATH:-/assets/cdn-stream}"
    local quiet_flag=""
    [[ "${2:-}" == "--quiet" ]] && quiet_flag="--quiet"

    mkdir -p "$EASY_REMNA_ETC"
    local sub_args=()
    if [[ "${WL_CDN_PROXY_SUB:-false}" == "true" && -n "${SUB_PREFIX:-}" ]]; then
        sub_args+=(--proxy-sub --sub-prefix "$SUB_PREFIX")
    fi

    if [[ "$target" != "all" ]]; then
        local pid
        pid="$(whitelist_resolve_cdn_provider "$target" 2>/dev/null || true)"
        [[ -n "$pid" ]] || die "Неизвестный CDN-провайдер: '${target}'. См.: easy-remna whitelist cdn-providers"
        local out_file="${EASY_REMNA_ETC}/cdn-guide-${pid}.txt"
        python3 "$helper" --catalog "$catalog" generate-guide \
            --provider "$pid" \
            --origin-domain "$origin" \
            --cdn-domain "${WL_CDN_DOMAIN:-cdn.${origin}}" \
            --cdn-sni "${WL_CDN_SNI:-${WL_CDN_DOMAIN:-cdn.${origin}}}" \
            --cdn-path "$cpath" \
            --host-header-to-origin "$origin" \
            --origin-header "${WL_CDN_ORIGIN_HEADER:-}" \
            --origin-secret "${WL_CDN_ORIGIN_SECRET:-}" \
            --download-domain "${WL_DOWNLOAD_DOMAIN:-}" \
            ${sub_args[@]+"${sub_args[@]}"} \
            --output "$out_file" \
            ${quiet_flag:+$quiet_flag}
        [[ -z "$quiet_flag" ]] && log_info "Инструкция сохранена: ${out_file} (chmod 600)"
        return 0
    fi

    local fronts_json="[]"
    [[ -f "$ffile" ]] && fronts_json="$(python3 "$helper" list-fronts --file "$ffile" --json 2>/dev/null || echo '[]')"

    if [[ "$fronts_json" != "[]" && -n "$fronts_json" ]]; then
        python3 - "$helper" "$catalog" "$ffile" "$EASY_REMNA_ETC" "$origin" "$cpath" \
            "${WL_CDN_ORIGIN_HEADER:-}" "${WL_CDN_ORIGIN_SECRET:-}" \
            "${WL_CDN_PROXY_SUB:-false}" "${SUB_PREFIX:-}" "${quiet_flag}" <<'PYEOF'
import json, subprocess, sys
from pathlib import Path

helper, catalog, ffile, etc_dir, origin, cpath, ohdr, osec, psub, spref, qflag = sys.argv[1:]
fronts = json.loads(Path(ffile).read_text(encoding="utf-8")).get("fronts") or []
for fr in fronts:
    pid = fr.get("provider", "custom")
    tag = fr.get("tag", pid)
    out = Path(etc_dir) / f"cdn-guide-{tag}.txt"
    cmd = [
        sys.executable, helper, "--catalog", catalog, "generate-guide",
        "--provider", pid,
        "--origin-domain", origin,
        "--cdn-domain", fr.get("domain") or origin,
        "--cdn-sni", fr.get("sni") or fr.get("domain") or origin,
        "--cdn-path", cpath,
        "--host-header-to-origin", fr.get("origin_host") or origin,
        "--origin-header", ohdr,
        "--origin-secret", osec,
        "--download-domain", fr.get("download_domain") or "",
        "--output", str(out),
    ]
    if psub == "true" and spref:
        cmd.extend(["--proxy-sub", "--sub-prefix", spref])
    if qflag:
        cmd.append("--quiet")
    subprocess.check_call(cmd)
    if not qflag:
        print(f"  [Файл]: {out} (chmod 600)\n")
PYEOF
    else
        local pid="${WL_CDN_PROVIDER:-vk}"
        pid="$(whitelist_resolve_cdn_provider "$pid" 2>/dev/null || echo vk)"
        whitelist_cdn_guide "$pid" "${2:-}"
    fi
}

whitelist_cdn_providers() {
    local helper catalog
    helper="$(_wl_cdn_helper)"
    catalog="$(_wl_cdn_catalog)"
    python3 "$helper" --catalog "$catalog" list-providers --lang "${UI_LANG:-ru}"
}

# Проверка окружения сервера и честная оценка применимости методов обхода БС
whitelist_check() {
    load_config
    log_step "Диагностика применимости обхода «белых списков» (БС)"

    local info_json ip cc org cc_up
    info_json="$(curl -4fsS --max-time 6 "https://ipinfo.io/json" 2>/dev/null || echo '{}')"
    ip="$(jq -r '.ip // empty' <<< "$info_json" 2>/dev/null || true)"
    cc="$(jq -r '.country // empty' <<< "$info_json" 2>/dev/null || true)"
    org="$(jq -r '.org // empty' <<< "$info_json" 2>/dev/null || true)"
    cc_up="$(_wl_upper "$cc")"

    [[ -z "$ip" ]] && ip="$(detect_public_ip)"
    printf '  Внешний IPv4:  %s\n' "${ip:-не определён}"
    printf '  Страна:        %s\n' "${cc:-не определена}"
    printf '  ASN / Хостер:  %s\n' "${org:-не определён}"
    printf '  Текущая роль:  %s\n\n' "${ROLE:-не задана}"

    if [[ "$cc_up" == "RU" ]]; then
        if grep -iqE 'yandex|vk\.com|mail\.ru|vkontakte|selectel|sber|cloud\.ru|mts|megafon|beeline|vimpelcom|rostelecom|timeweb|beget|firstvds|edgecenter|tinkoff|ozon|wildberries|miran|servers\.ru' <<< "$org"; then
            log_ok "Обнаружен российский облачный пул (${org})."
            echo "  -> Рекомендуемый режим: 'ru-bridge' (входная нода каскада + XHTTP packet-up + fragment до зарубежного Exit)."
        else
            log_info "Сервер находится в РФ (${org:-unknown ASN})."
            echo "  -> Подходит как входная нода каскада ('ru-bridge'), если IP провайдера доступен в режиме БС."
        fi
    else
        log_warn "Сервер находится за пределами РФ (${cc:-unknown})."
        cat <<'EOF'
  Как обойти БС с ОДНОГО зарубежного VPS (без аренды второго РФ-сервера):
  • Прямые пакеты на «голый» зарубежный IP при жёстком L3/L4 белом списке не пройдут,
    НО можно поставить перед этим VPS легитимный CDN-фронт (режим 'cdn' / 'single-cdn'):
      Клиент (РФ) ─HTTPS:443─▶ VK Cloud / Yandex / EdgeCenter / Selectel CDN ─HTTPS:443─▶ Этот VPS
    Используется XHTTP mode=packet-up (обычные HTTP GET + POST, БЕЗ WebSocket и БЕЗ Reality),
    с авто-отключением кэша/gzip в Nginx, авто-загрузкой CDN CIDR (чтобы fail2ban не забанил CDN),
    опц. Origin-Verify заголовком и зеркалом подписок через тот же CDN.

  • Честные ограничения single-VPS CDN:
      1) Нужен собственный аккаунт в выбранном CDN (трафик платный за ГБ; соблюдайте ToS).
      2) В ЛК CDN нужно создать ресурс на ваш origin и правило «Не кэшировать (TTL = 0)» для пути XHTTP.
      3) Для отказоустойчивости можно подключить 2–3 CDN сразу (easy-remna whitelist cdn-add)
         и даже разделить upload/download между разными CDN (split downloadSettings).

  • Альтернативы:
      • Режим 'anti-dpi'  — если БС нет, но есть DPI/ТСПУ (16–20 КБ TCP-заморозка).
      • Режим 'ru-bridge' — классический каскад (второй VPS в белом РФ-облаке → этот Exit).

  Посмотреть все 9 пресетов CDN:
      easy-remna whitelist cdn-providers
EOF
    fi

    if curl -fsS --max-time 1 "http://169.254.169.254/" >/dev/null 2>&1 || \
       curl -fsS --max-time 1 "http://169.254.16.16/" >/dev/null 2>&1; then
        log_info "Обнаружен локальный cloud metadata endpoint — блокировка 169.254.0.0/16 и 100.64.0.0/10 в Xray обязательна (включена автоматически)."
    fi
    return 0
}

# Загружает, валидирует и схлопывает актуальные IPv4/IPv6 CIDR всех активных CDN + WL_TRUSTED_PROXY_CIDRS
whitelist_write_realip_config() {
    mkdir -p "$EASY_REMNA_ETC" /etc/nginx/snippets
    local helper catalog ffile
    helper="$(_wl_cdn_helper)"
    catalog="$(_wl_cdn_catalog)"
    ffile="$(_wl_fronts_file)"

    if [[ "${WL_CDN_ENABLED:-false}" == "true" && -f "$helper" && -f "$catalog" ]]; then
        local active_provs
        active_provs="$(python3 "$helper" active-providers --file "$ffile" --primary "${WL_CDN_PROVIDER:-custom}" 2>/dev/null || echo "${WL_CDN_PROVIDER:-custom}")"
        log_info "Обновляю доверенные CIDR для CDN: ${active_provs:-custom}..."

        local fetch_res=""
        fetch_res="$(python3 "$helper" --catalog "$catalog" fetch-cidrs \
            --providers "$active_provs" \
            --extra "${WL_TRUSTED_PROXY_CIDRS:-}" \
            --explicit-header "${WL_CDN_REALIP_HEADER:-}" \
            --output "$WL_TRUSTED_IPS_FILE" 2>/dev/null || true)"

        local cnt=0 header_name="${WL_CDN_REALIP_HEADER:-X-Forwarded-For}"
        if [[ -n "$fetch_res" ]]; then
            cnt="$(jq -r '.count // 0' <<< "$fetch_res" 2>/dev/null || echo 0)"
            header_name="$(jq -r '.realip_header // "X-Forwarded-For"' <<< "$fetch_res" 2>/dev/null || echo 'X-Forwarded-For')"
            # Если смешано несколько разных CDN — всегда безопаснее X-Forwarded-For
            if [[ "$active_provs" == *,* && -z "${WL_CDN_REALIP_HEADER:-}" ]]; then
                header_name="X-Forwarded-For"
            fi
        elif [[ -s "$WL_TRUSTED_IPS_FILE" ]]; then
            cnt="$(grep -c '.' "$WL_TRUSTED_IPS_FILE" 2>/dev/null || echo 0)"
        fi

        if [[ -s "$WL_TRUSTED_IPS_FILE" && "$cnt" -gt 0 ]]; then
            {
                printf '# Автогенерируемый список доверенных CDN/reverse-proxy (easy-remna whitelist: %s)\n' "$active_provs"
                while IFS= read -r c; do
                    [[ -n "$c" ]] && printf 'set_real_ip_from %s;\n' "$c"
                done < "$WL_TRUSTED_IPS_FILE"
                printf 'real_ip_header %s;\n' "$header_name"
                printf 'real_ip_recursive on;\n'
            } > "$NGINX_REALIP_SNIPPET"
            log_ok "Nginx Real-IP настроен (${cnt} схлопнутых CIDR, провайдеры: ${active_provs}, заголовок: ${header_name})."
        else
            printf '# Доверенные CDN CIDR не загружены (добавьте WL_TRUSTED_PROXY_CIDRS при необходимости)\n' > "$NGINX_REALIP_SNIPPET"
            log_warn "Не удалось получить CIDR для ${active_provs}. Добавьте диапазоны CDN вручную через WL_TRUSTED_PROXY_CIDRS, чтобы fail2ban не забанил edge-узлы."
        fi
        return 0
    fi

    printf '# Доверенные CDN/reverse-proxy не настроены\n' > "$NGINX_REALIP_SNIPPET"
    : > "$WL_TRUSTED_IPS_FILE"
}

whitelist_update_cdn_ips() {
    load_config
    local force_prov="${1:-}"
    if [[ -n "$force_prov" ]]; then
        WL_CDN_PROVIDER="$(whitelist_resolve_cdn_provider "$force_prov" 2>/dev/null || echo "$force_prov")"
        WL_CDN_ENABLED="true"
    fi
    whitelist_write_realip_config
    nginx -t && systemctl reload nginx
    configure_fail2ban
    log_ok "Списки доверенных IP CDN обновлены в Nginx и fail2ban."
}

# Применяет текущие WL_* настройки к Nginx, fail2ban, Xray Config Profile, Hosts и клиентским шаблонам
whitelist_apply() {
    load_config
    [[ -n "${MAIN_DOMAIN:-}" ]] || die "Конфигурация easy-remna не найдена. Сначала выполните install."

    log_step "Применение настроек обхода белых списков / DPI (режим: ${WL_MODE:-off})"

    if [[ "${WL_CDN_ENABLED:-false}" == "true" ]]; then
        [[ -z "${WL_CDN_XHTTP_PATH:-}" ]] && WL_CDN_XHTTP_PATH="$(gen_slug_path)"
        whitelist_apply_cdn_preset "${WL_CDN_PROVIDER:-custom}" "false"
        _wl_sync_primary_front
    fi
    if [[ "${WL_HY2_SALAMANDER:-false}" == "true" && -z "${WL_HY2_SALAMANDER_PASS:-}" ]]; then
        WL_HY2_SALAMANDER_PASS="$(gen_alnum 24)"
    fi

    whitelist_write_realip_config
    save_config

    # 1. Nginx (Real-IP + второй путь XHTTP packet-up без кэша/gzip + server_name всех CDN + опц. зеркало подписок)
    configure_nginx

    # 2. fail2ban (добавляем CIDR доверенных CDN/мостов в ignoreip, чтобы не забанить CDN!)
    configure_fail2ban

    # 3. Перегенерируем серверный Xray профиль и проверяем через xray run -test
    local routing_json="${SCRIPT_DIR}/config/routing-lists.json"
    [[ -f "$routing_json" ]] || routing_json="${EASY_REMNA_HOME}/config/routing-lists.json"
    local out_profile="${EASY_REMNA_ETC}/xray-profile.json"
    local has_ext_geo="false"
    [[ -s "${REMNA_GEO_DIR}/ru-geoip.dat" && -s "${REMNA_GEO_DIR}/ru-geosite.dat" ]] && has_ext_geo="true"

    build_xray_profile_cli_args "$routing_json" "$out_profile" "$has_ext_geo" "true" "${HY2_MASQ_TYPE:-proxy}"
    python3 "${SCRIPT_DIR}/tools/remna_api.py" "${XRAY_PROFILE_ARGS[@]}"

    if ! validate_xray_config_in_container "$out_profile"; then
        log_warn "Повторная проверка Xray-профиля без ext geosite тегов..."
        build_xray_profile_cli_args "$routing_json" "$out_profile" "false" "true" "${HY2_MASQ_TYPE:-proxy}"
        python3 "${SCRIPT_DIR}/tools/remna_api.py" "${XRAY_PROFILE_ARGS[@]}"
        if ! validate_xray_config_in_container "$out_profile"; then
            log_warn "Повторная проверка с базовыми domain/regexp/geoip:ru правилами..."
            build_xray_profile_cli_args "$routing_json" "$out_profile" "false" "false" "${HY2_MASQ_TYPE:-proxy}"
            python3 "${SCRIPT_DIR}/tools/remna_api.py" "${XRAY_PROFILE_ARGS[@]}"
            validate_xray_config_in_container "$out_profile" || \
                log_warn "Проверьте ${out_profile} и /tmp/er-xray-test.log."
        fi
    fi

    # 4. Обновляем профиль, activeInbounds ноды, отдельные БС-хосты и клиентские шаблоны в Remnawave Panel
    local api_url="${REMNA_API_URL:-http://127.0.0.1:3000}"
    if [[ -n "${REMNA_API_TOKEN:-}" ]]; then
        build_remna_provision_args "$api_url" "$REMNA_API_TOKEN" "$out_profile" "false" "true"
        local prov_out=""
        if prov_out="$(python3 "${SCRIPT_DIR}/tools/remna_api.py" "${REMNA_PROVISION_ARGS[@]}")"; then
            local bs_sq
            bs_sq="$(jq -r '.bs_squad_uuid // empty' <<< "$prov_out" 2>/dev/null || true)"
            [[ -n "$bs_sq" ]] && WL_BS_SQUAD_UUID="$bs_sq" && save_config
            local bs_list
            bs_list="$(jq -r '(.bs_hosts // []) | join(", ")' <<< "$prov_out" 2>/dev/null || true)"
            local rm_list
            rm_list="$(jq -r '(.removed_bs_hosts // []) | join(", ")' <<< "$prov_out" 2>/dev/null || true)"
            log_ok "Профиль, activeInbounds ноды и хосты Remnawave обновлены."
            [[ -n "$bs_list" ]] && log_ok "Отдельные подключения в подписке: ${bs_list}"
            [[ -n "$rm_list" ]] && log_info "Удалены устаревшие БС-подключения: ${rm_list}"
            if [[ "${WL_SUB_SEPARATE_SQUAD:-false}" == "true" && "${WL_CDN_ENABLED:-false}" == "true" ]]; then
                log_info "Режим выдачи CDN: отдельный сквад 'Whitelist-Bypass' (назначьте его нужным пользователям в панели)."
            elif [[ "${WL_CDN_ENABLED:-false}" == "true" ]]; then
                log_info "Режим выдачи CDN: Default-Squad (отдельное подключение сразу в подписке у ВСЕХ пользователей)."
            fi
        else
            log_warn "Не удалось обновить профиль по API; готовый JSON: ${out_profile}"
        fi

        build_remna_tpl_args "$routing_json" "$CLIENT_TEMPLATES_DIR" "$api_url" "$REMNA_API_TOKEN"
        python3 "${SCRIPT_DIR}/tools/remna_api.py" "${REMNA_TPL_ARGS[@]}" || \
            log_warn "Клиентские шаблоны сохранены локально в ${CLIENT_TEMPLATES_DIR}."
    else
        build_remna_tpl_args "$routing_json" "$CLIENT_TEMPLATES_DIR"
        python3 "${SCRIPT_DIR}/tools/remna_api.py" "${REMNA_TPL_ARGS[@]}" || true
        log_info "Готовый серверный профиль Xray сохранён в ${out_profile}."
    fi

    # 5. Обновляем пошаговые инструкции для каждого активного CDN-фронта
    if [[ "${WL_CDN_ENABLED:-false}" == "true" ]]; then
        whitelist_cdn_guide "all" "--quiet" || true
        log_ok "Шпаргалки настройки ЛК CDN сохранены в ${EASY_REMNA_ETC}/cdn-guide-*.txt (просмотр: easy-remna whitelist cdn-guide)."
    fi

    if declare -F write_credentials_summary >/dev/null 2>&1; then
        write_credentials_summary
    fi
    log_ok "Настройки обхода белых списков применены!"
}

# Добавить дополнительный CDN-фронт (мульти-CDN на одном зарубежном VPS: VK + Yandex + EdgeCenter + ...)
whitelist_cdn_add() {
    load_config
    [[ -n "${MAIN_DOMAIN:-}" ]] || die "Конфигурация easy-remna не найдена. Сначала выполните install."

    local prov="" domain="" sni="" host_hdr="" origin_host="" dl_dom="" dl_path="" tag="" remark="" note=""
    local sc_max="0" want_secret="" want_proxy_sub="" want_sep_sq="" do_apply="true"

    while (( $# > 0 )); do
        case "$1" in
            --provider)        prov="$2"; shift 2 ;;
            --domain)          domain="$2"; shift 2 ;;
            --sni)             sni="$2"; shift 2 ;;
            --host-header)     host_hdr="$2"; shift 2 ;;
            --origin-host)     origin_host="$2"; shift 2 ;;
            --download-domain) dl_dom="$2"; shift 2 ;;
            --download-path)   dl_path="$2"; shift 2 ;;
            --tag)             tag="$2"; shift 2 ;;
            --remark)          remark="$2"; shift 2 ;;
            --sc-max-post)     sc_max="$2"; shift 2 ;;
            --note)            note="$2"; shift 2 ;;
            --origin-secret)   want_secret="true"; shift ;;
            --proxy-sub)       want_proxy_sub="true"; shift ;;
            --separate-squad)  want_sep_sq="true"; shift ;;
            --all-users)       want_sep_sq="false"; shift ;;
            --no-apply)        do_apply="false"; shift ;;
            *) die "Неизвестный флаг whitelist cdn-add: $1" ;;
        esac
    done

    if [[ -z "$prov" ]]; then
        whitelist_print_cdn_menu
        prompt_val prov "Выберите провайдера CDN [1-9 или ID]" "vk"
    fi
    prov="$(whitelist_resolve_cdn_provider "$prov" 2>/dev/null || true)"
    [[ -n "$prov" ]] || die "Неизвестный CDN-провайдер. Список: easy-remna whitelist cdn-providers"

    if [[ -z "$domain" ]]; then
        prompt_val domain "Клиентский домен CDN-фронта (CNAME или тех. домен, напр. cdn-vk.${MAIN_DOMAIN})" ""
    fi
    [[ -n "$domain" ]] || die "Укажите --domain CDN-фронта."
    domain="${domain#https://}"; domain="${domain#http://}"; domain="${domain%%/*}"

    [[ -z "$sni" ]] && sni="$domain"
    [[ -z "$host_hdr" ]] && host_hdr="$domain"

    local helper catalog ffile
    helper="$(_wl_cdn_helper)"
    catalog="$(_wl_cdn_catalog)"
    ffile="$(_wl_fronts_file)"
    WL_CDN_FRONTS_FILE="$ffile"

    local add_out
    add_out="$(python3 "$helper" --catalog "$catalog" add-front \
        --file "$ffile" \
        --provider "$prov" \
        --domain "$domain" \
        --sni "$sni" \
        --host-header "$host_hdr" \
        --origin-host "${origin_host:-$MAIN_DOMAIN}" \
        --tag "$tag" \
        --sc-max-post "$sc_max" \
        --download-domain "$dl_dom" \
        --download-path "$dl_path" \
        --remark "$remark" \
        --note "$note")"

    WL_ENABLED="true"
    WL_ANTI_DPI="true"
    [[ "${WL_MODE:-off}" == "off" || "${WL_MODE:-off}" == "anti-dpi" ]] && WL_MODE="cdn"
    WL_CDN_ENABLED="true"
    if [[ -z "${WL_CDN_DOMAIN:-}" ]]; then
        WL_CDN_PROVIDER="$prov"
        WL_CDN_DOMAIN="$domain"
        WL_CDN_SNI="$sni"
        WL_CDN_HOST_HEADER="$host_hdr"
        whitelist_apply_cdn_preset "$prov" "true"
    else
        # Если добавили 2-й CDN другого провайдера — сбрасываем CF-специфичный заголовок в пользу X-Forwarded-For
        if [[ "${WL_CDN_PROVIDER:-}" != "$prov" && "${WL_CDN_REALIP_HEADER:-}" =~ ^(CF-Connecting-IP|Fastly-Client-IP)$ ]]; then
            WL_CDN_REALIP_HEADER="X-Forwarded-For"
        fi
    fi
    [[ -z "${WL_CDN_XHTTP_PATH:-}" ]] && WL_CDN_XHTTP_PATH="$(gen_slug_path)"
    if [[ "$want_secret" == "true" ]]; then
        [[ -z "${WL_CDN_ORIGIN_HEADER:-}" ]] && WL_CDN_ORIGIN_HEADER="X-Edge-$(gen_hex 2)"
        [[ -z "${WL_CDN_ORIGIN_SECRET:-}" ]] && WL_CDN_ORIGIN_SECRET="$(gen_alnum 28)"
    fi
    [[ "$want_proxy_sub" == "true" ]] && WL_CDN_PROXY_SUB="true"
    [[ -n "$want_sep_sq" ]] && WL_SUB_SEPARATE_SQUAD="$want_sep_sq"

    save_config
    local act rtag
    act="$(jq -r '.action' <<< "$add_out")"
    rtag="$(jq -r '.front.tag' <<< "$add_out")"
    log_ok "CDN-фронт '${rtag}' (${prov}: ${domain}) ${act}."

    if [[ "$do_apply" == "true" ]]; then
        whitelist_apply
        printf '\n'
        whitelist_cdn_guide "$prov"
    fi
}

whitelist_cdn_remove() {
    load_config
    local target="${1:-}"
    [[ -n "$target" ]] || die "Использование: easy-remna whitelist cdn-remove <tag|domain>"
    local helper ffile
    helper="$(_wl_cdn_helper)"
    ffile="$(_wl_fronts_file)"
    [[ -f "$ffile" ]] || die "Файл фронтов ${ffile} не найден."

    local rem_out
    rem_out="$(python3 "$helper" remove-front --file "$ffile" "$target")"
    local total
    total="$(jq -r '.total // 0' <<< "$rem_out")"
    log_ok "CDN-фронт '${target}' удалён (осталось: ${total})."

    if (( total == 0 )); then
        WL_CDN_DOMAIN=""
        WL_CDN_SNI=""
        WL_CDN_HOST_HEADER=""
        log_info "Все CDN-фронты удалены. Чтобы полностью отключить CDN-инбаунд, выполните 'easy-remna whitelist disable' или переключите режим на 'anti-dpi'."
    else
        # Обновляем primary WL_CDN_* если удалили его
        local first_dom first_prov first_sni first_host
        first_dom="$(python3 -c "import json; d=json.load(open('${ffile}'))['fronts'][0]; print(d['domain'])")"
        first_prov="$(python3 -c "import json; d=json.load(open('${ffile}'))['fronts'][0]; print(d['provider'])")"
        first_sni="$(python3 -c "import json; d=json.load(open('${ffile}'))['fronts'][0]; print(d.get('sni') or d['domain'])")"
        first_host="$(python3 -c "import json; d=json.load(open('${ffile}'))['fronts'][0]; print(d.get('host_header') or d['domain'])")"
        if [[ "${WL_CDN_DOMAIN:-}" == "$target" || -z "${WL_CDN_DOMAIN:-}" ]]; then
            WL_CDN_DOMAIN="$first_dom"
            WL_CDN_PROVIDER="$first_prov"
            WL_CDN_SNI="$first_sni"
            WL_CDN_HOST_HEADER="$first_host"
        fi
    fi
    save_config
    whitelist_apply
}

whitelist_cdn_list() {
    load_config
    local helper ffile
    helper="$(_wl_cdn_helper)"
    ffile="$(_wl_fronts_file)"
    printf '%b=== Настроенные CDN-фронты (single-VPS обход БС) ===%b\n' "$C_BOLD" "$C_RESET"
    printf '  Origin: %s | XHTTP packet-up путь: %s\n' "${MAIN_DOMAIN:-—}" "${WL_CDN_XHTTP_PATH:-—}"
    if [[ -n "${WL_CDN_ORIGIN_HEADER:-}" && -n "${WL_CDN_ORIGIN_SECRET:-}" ]]; then
        printf '  Origin-Verify заголовок: %s: *** (%d симв.)\n' "$WL_CDN_ORIGIN_HEADER" "${#WL_CDN_ORIGIN_SECRET}"
    else
        printf '  Origin-Verify заголовок: выключен\n'
    fi
    printf '  Зеркало подписок через CDN: %s\n\n' "${WL_CDN_PROXY_SUB:-false}"
    python3 "$helper" list-fronts --file "$ffile"
}

# Проверяет доступность каждого CDN-фронта по HTTPS + отсутствие кэширования на пути XHTTP
whitelist_cdn_test() {
    load_config
    [[ "${WL_CDN_ENABLED:-false}" == "true" ]] || die "CDN-режим выключен. Включите: easy-remna whitelist enable --mode cdn"
    local helper ffile
    helper="$(_wl_cdn_helper)"
    ffile="$(_wl_fronts_file)"
    log_step "Проверка CDN-фронтов (HTTPS + anti-cache на пути ${WL_CDN_XHTTP_PATH:-/})"

    local domains=()
    if [[ -f "$ffile" ]]; then
        local d
        while IFS= read -r d; do
            [[ -n "$d" ]] && domains+=("$d")
        done < <(python3 -c "import json; print('\n'.join(f['domain'] for f in json.load(open('${ffile}')).get('fronts',[]) if f.get('domain')))" 2>/dev/null || true)
    fi
    if (( ${#domains[@]} == 0 )) && [[ -n "${WL_CDN_DOMAIN:-}" ]]; then
        domains+=("$WL_CDN_DOMAIN")
    fi
    (( ${#domains[@]} > 0 )) || die "Нет настроенных CDN-доменов."

    local cpath="/${WL_CDN_XHTTP_PATH#/}"
    local dom ok_all="true"
    for dom in "${domains[@]}"; do
        printf '\n%b[%s]%b\n' "$C_CYAN" "$dom" "$C_RESET"
        local root_code
        root_code="$(curl -fsS --max-time 8 -o /dev/null -w '%{http_code}' "https://${dom}/" 2>/dev/null || echo '000')"
        if [[ "$root_code" == "200" ]]; then
            log_ok "HTTPS заглушка https://${dom}/ → HTTP 200"
        else
            log_warn "HTTPS https://${dom}/ → HTTP ${root_code} (проверьте CNAME, SSL на CDN и Origin https://${MAIN_DOMAIN}:443)"
            ok_all="false"
        fi

        local hdrs
        hdrs="$(curl -sSD - --max-time 8 -o /dev/null "https://${dom}${cpath}" 2>/dev/null | tr -d '\r' || true)"
        local x_code
        x_code="$(awk 'NR==1{print $2}' <<< "$hdrs")"
        if [[ -z "$x_code" ]]; then
            log_warn "Путь XHTTP https://${dom}${cpath} не ответил."
            ok_all="false"
            continue
        fi
        printf '  XHTTP endpoint status: HTTP %s\n' "$x_code"
        if [[ "$x_code" == "404" && -n "${WL_CDN_ORIGIN_SECRET:-}" ]]; then
            log_warn "Получен 404 — проверьте, что в ЛК CDN добавлен Origin Request Header: ${WL_CDN_ORIGIN_HEADER}"
            ok_all="false"
        fi
        if grep -iq '^cache-control:.*no-store' <<< "$hdrs"; then
            log_ok "Cache-Control: no-store проходит через CDN!"
        else
            log_warn "Заголовок 'Cache-Control: no-store' не виден — убедитесь, что в ЛК CDN отключено кэширование (TTL = 0) для '${cpath}*'!"
        fi
        local cache_st
        cache_st="$(grep -iE '^(x-cache|cf-cache-status|cache-status):' <<< "$hdrs" | head -n 2 | tr '\n' ' ' || true)"
        if [[ -n "$cache_st" ]]; then
            printf '  CDN cache header: %s\n' "$cache_st"
            if grep -iqE '\bHIT\b' <<< "$cache_st"; then
                log_err "ВНИМАНИЕ: CDN вернул HIT (кэширует XHTTP)! Туннель НЕ будет работать — задайте TTL = 0 для '${cpath}*'."
                ok_all="false"
            fi
        fi
    done

    [[ "$ok_all" == "true" ]] && log_ok "Все CDN-фронты выглядят готовыми!" || log_warn "Есть замечания — см. шпаргалку: easy-remna whitelist cdn-guide"
}

# Предпросмотр отдельных подключений (connections) в подписке пользователя
whitelist_sub_preview() {
    load_config
    local cc
    cc="$(_wl_upper "${NODE_COUNTRY:-DE}")"
    printf '%b=== Подключения (connections) в подписке Remnawave ===%b\n\n' "$C_BOLD" "$C_RESET"
    printf '  Обычные (прямой трафик на %s, бесплатно):\n' "${MAIN_DOMAIN:-—}"
    [[ "${ENABLE_XHTTP:-true}" == "true" ]] && \
        printf '    • %-28s  VLESS + XHTTP (%s) → %s:443\n' "${cc} XHTTP" "${XHTTP_MODE:-auto}" "${MAIN_DOMAIN:-—}"
    [[ "${ENABLE_HYSTERIA2:-true}" == "true" ]] && \
        printf '    • %-28s  Hysteria2 (UDP/QUIC) → %s:443\n' "${cc} Hysteria2" "${MAIN_DOMAIN:-—}"

    printf '\n  Отдельные подключения обхода «белых списков» (БС):\n'
    local has_any="false"
    local want_ad="${WL_SUB_ANTIDPI_HOST:-}"
    [[ -z "$want_ad" && "${WL_MODE:-off}" == "anti-dpi" && "${WL_ANTI_DPI:-false}" == "true" ]] && want_ad="true"
    if [[ "$want_ad" == "true" && "${WL_ANTI_DPI:-false}" == "true" ]]; then
        printf '    • %-28s  VLESS + XHTTP + padding/xmux → %s:443 [Default-Squad]\n' \
            "${cc} Обход БС · Anti-DPI" "${MAIN_DOMAIN:-—}"
        has_any="true"
    fi
    if [[ "${WL_CDN_ENABLED:-false}" == "true" ]]; then
        local sq_label="Default-Squad (всем пользователям)"
        [[ "${WL_SUB_SEPARATE_SQUAD:-false}" == "true" ]] && sq_label="Whitelist-Bypass (отдельный сквад, выборочно!)"
        local ffile
        ffile="$(_wl_fronts_file)"
        if [[ -f "$ffile" ]]; then
            python3 - "$ffile" "$cc" "$sq_label" "${SCRIPT_DIR:-$EASY_REMNA_HOME}/tools" <<'PYEOF'
import json, sys
from pathlib import Path
ffile, cc, sq_label, tdir = sys.argv[1:]
sys.path.insert(0, tdir)
import remna_api as ra
fronts = json.loads(Path(ffile).read_text(encoding="utf-8")).get("fronts") or []
seen = {}
for fr in fronts:
    prov = str(fr.get("provider") or "custom").lower()
    cust = str(fr.get("remark") or "").strip()
    dup = 0
    if not cust:
        seen[prov] = seen.get(prov, 0) + 1
        dup = seen[prov]
    rmk = ra.build_cdn_host_remark(cc, provider=prov, short_label=fr.get("short_label", ""), custom_remark=cust, dup_index=dup)
    dl = f" | split DL → {fr['download_domain']}" if fr.get("download_domain") else ""
    print(f"    • {rmk:<28}  CDN({prov}) packet-up → {fr.get('domain','—')}:443{dl}  [{sq_label}]")
PYEOF
            has_any="true"
        elif [[ -n "${WL_CDN_DOMAIN:-}" ]]; then
            printf '    • %-28s  CDN(%s) packet-up → %s:443 [%s]\n' \
                "${cc} Обход БС · CDN" "${WL_CDN_PROVIDER:-custom}" "$WL_CDN_DOMAIN" "$sq_label"
            has_any="true"
        fi
    fi
    [[ "$has_any" == "false" ]] && echo "    (не настроены — включите: sudo easy-remna whitelist enable --mode cdn)"

    local sp="${SUB_PREFIX:-}"
    sp="${sp#/}"; sp="${sp%/}"
    if [[ "${WL_CDN_ENABLED:-false}" == "true" && "${WL_CDN_PROXY_SUB:-false}" == "true" && -n "$sp" ]]; then
        printf '\n  Зеркало обновления подписки (работает за БС!):\n'
        printf '    https://%s/%s/<shortUuid>\n' "${WL_CDN_DOMAIN:-$MAIN_DOMAIN}" "$sp"
    fi

    local conn_file="${CLIENT_TEMPLATES_DIR}/whitelist-bs-connections.txt"
    if [[ -f "$conn_file" ]]; then
        printf '\n  Шаблоны vless:// (%s):\n' "$conn_file"
        sed 's/^/    /' "$conn_file"
    fi
    printf '\n  Полная инструкция по настройке CDN: %s/docs/CDN-SETUP.md\n' "${EASY_REMNA_HOME}"
}

# Интерактивное или CLI-включение режима обхода БС
whitelist_enable() {
    load_config
    local mode="" cdn_dom="" cdn_sni="" cdn_prov="" cdn_host="" cdn_remark="" cidrs="" dl_dom="" dl_path=""
    local frag="" salamander="" want_secret="" secret_hdr="" secret_val="" want_proxy_sub=""
    local want_sep_sq="" want_antidpi_conn=""

    while (( $# > 0 )); do
        case "$1" in
            --mode)            mode="$2"; shift 2 ;;
            --cdn-domain)      cdn_dom="$2"; shift 2 ;;
            --cdn-sni)         cdn_sni="$2"; shift 2 ;;
            --cdn-host-header) cdn_host="$2"; shift 2 ;;
            --cdn-provider)    cdn_prov="$2"; shift 2 ;;
            --remark)          cdn_remark="$2"; shift 2 ;;
            --trusted-cidrs)   cidrs="$2"; shift 2 ;;
            --download-domain) dl_dom="$2"; shift 2 ;;
            --download-path)   dl_path="$2"; shift 2 ;;
            --origin-secret)   want_secret="true"; shift ;;
            --no-origin-secret) want_secret="false"; shift ;;
            --origin-header)   secret_hdr="$2"; shift 2 ;;
            --origin-secret-val) secret_val="$2"; want_secret="true"; shift 2 ;;
            --proxy-sub)       want_proxy_sub="true"; shift ;;
            --no-proxy-sub)    want_proxy_sub="false"; shift ;;
            --separate-squad)  want_sep_sq="true"; shift ;;
            --all-users)       want_sep_sq="false"; shift ;;
            --with-antidpi-conn) want_antidpi_conn="true"; shift ;;
            --no-antidpi-conn)   want_antidpi_conn="false"; shift ;;
            --fragment)        frag="true"; shift ;;
            --no-fragment)     frag="false"; shift ;;
            --salamander)      salamander="true"; shift ;;
            --no-salamander)   salamander="false"; shift ;;
            *) die "Неизвестный флаг whitelist enable: $1" ;;
        esac
    done

    if [[ -z "$mode" ]]; then
        whitelist_check
        printf '\nДоступные режимы обхода белых списков / DPI (без Reality):\n'
        echo "  1) anti-dpi  — XHTTP padding + xmux-ротация + TLS fragment (совместимо с HTTP/3 заглушкой)"
        echo "  2) cdn       — ОДИН зарубежный VPS за белым CDN (VK Cloud / Yandex / EdgeCenter / Selectel / Gcore / CF / Fastly / CloudFront)"
        echo "  3) ru-bridge — пресет входного РФ-моста (packet-up + anti-dpi + fragment на плече мост->Exit)"
        prompt_val mode "Выберите режим (anti-dpi / cdn / ru-bridge)" "${WL_MODE:-cdn}"
    fi

    case "$(_wl_lower "$mode")" in
        1|anti-dpi)
            WL_MODE="anti-dpi"
            WL_ENABLED="true"
            WL_ANTI_DPI="true"
            WL_FRAGMENT="${frag:-true}"
            WL_CDN_ENABLED="false"
            WL_SUB_ANTIDPI_HOST="${want_antidpi_conn:-true}"
            ;;
        2|cdn|single-cdn)
            WL_MODE="cdn"
            WL_ENABLED="true"
            WL_ANTI_DPI="true"
            WL_FRAGMENT="${frag:-true}"
            WL_CDN_ENABLED="true"
            if [[ -z "$cdn_prov" && "${NON_INTERACTIVE:-false}" != "true" ]]; then
                whitelist_print_cdn_menu
            fi
            local prov_in="${cdn_prov:-${WL_CDN_PROVIDER:-vk}}"
            prompt_val prov_in "Провайдер CDN [1-9 или vk/yandex/edgecenter/selectel/gcore/cloudflare/fastly/cloudfront/custom]" "$prov_in"
            WL_CDN_PROVIDER="$(whitelist_resolve_cdn_provider "$prov_in" 2>/dev/null || true)"
            [[ -n "$WL_CDN_PROVIDER" ]] || die "Неизвестный CDN-провайдер: '${prov_in}'. См.: easy-remna whitelist cdn-providers"

            whitelist_apply_cdn_preset "$WL_CDN_PROVIDER" "true"

            prompt_val WL_CDN_DOMAIN "Домен CDN-фронта (CNAME или тех. домен CDN, для клиентов)" "${cdn_dom:-${WL_CDN_DOMAIN:-$MAIN_DOMAIN}}"
            WL_CDN_DOMAIN="${WL_CDN_DOMAIN#https://}"; WL_CDN_DOMAIN="${WL_CDN_DOMAIN#http://}"; WL_CDN_DOMAIN="${WL_CDN_DOMAIN%%/*}"
            prompt_val WL_CDN_SNI "SNI для CDN-хоста (обычно совпадает с доменом CDN)" "${cdn_sni:-${WL_CDN_SNI:-$WL_CDN_DOMAIN}}"
            WL_CDN_HOST_HEADER="${cdn_host:-${WL_CDN_HOST_HEADER:-$WL_CDN_DOMAIN}}"

            if [[ "$WL_CDN_PROVIDER" == "custom" ]]; then
                prompt_val WL_TRUSTED_PROXY_CIDRS "Доверенные IP/CIDR вашего reverse-proxy/CDN (через пробел)" "${cidrs:-${WL_TRUSTED_PROXY_CIDRS:-}}"
                prompt_val WL_CDN_REALIP_HEADER "Заголовок реального IP от прокси" "${WL_CDN_REALIP_HEADER:-X-Forwarded-For}"
            else
                [[ -n "$cidrs" ]] && WL_TRUSTED_PROXY_CIDRS="$cidrs"
            fi

            if [[ "$want_secret" == "true" ]]; then
                WL_CDN_ORIGIN_HEADER="${secret_hdr:-${WL_CDN_ORIGIN_HEADER:-X-Edge-$(gen_hex 2)}}"
                WL_CDN_ORIGIN_SECRET="${secret_val:-${WL_CDN_ORIGIN_SECRET:-$(gen_alnum 28)}}"
            elif [[ "$want_secret" == "false" ]]; then
                WL_CDN_ORIGIN_HEADER=""
                WL_CDN_ORIGIN_SECRET=""
            elif [[ "${NON_INTERACTIVE:-false}" != "true" ]]; then
                if prompt_yes_no "Включить секретный Origin-Verify заголовок (прямые запросы мимо CDN → 404)?" "n"; then
                    WL_CDN_ORIGIN_HEADER="${WL_CDN_ORIGIN_HEADER:-X-Edge-$(gen_hex 2)}"
                    WL_CDN_ORIGIN_SECRET="${WL_CDN_ORIGIN_SECRET:-$(gen_alnum 28)}"
                fi
            fi

            if [[ "$want_proxy_sub" == "true" ]]; then
                WL_CDN_PROXY_SUB="true"
            elif [[ "$want_proxy_sub" == "false" ]]; then
                WL_CDN_PROXY_SUB="false"
            elif [[ "${NON_INTERACTIVE:-false}" != "true" ]]; then
                prompt_yes_no "Открыть зеркало подписок через CDN (чтобы обновлять подписку за БС)?" "y" \
                    && WL_CDN_PROXY_SUB="true" || WL_CDN_PROXY_SUB="false"
            else
                WL_CDN_PROXY_SUB="${WL_CDN_PROXY_SUB:-false}"
            fi

            if [[ -n "$want_sep_sq" ]]; then
                WL_SUB_SEPARATE_SQUAD="$want_sep_sq"
            elif [[ "${NON_INTERACTIVE:-false}" != "true" ]]; then
                echo "  Кому выдавать отдельное подключение CDN в подписке?"
                echo "    1) Всем пользователям (в Default-Squad: появится рядом с обычными XHTTP и Hy2) [по умолчанию]"
                echo "    2) Выборочно (отдельный сквад 'Whitelist-Bypass' — экономит платный трафик RU CDN)"
                local sq_ch=""
                prompt_val sq_ch "Выбор [1-2]" "$([[ "${WL_SUB_SEPARATE_SQUAD:-false}" == "true" ]] && echo 2 || echo 1)"
                [[ "$sq_ch" == "2" ]] && WL_SUB_SEPARATE_SQUAD="true" || WL_SUB_SEPARATE_SQUAD="false"
            else
                WL_SUB_SEPARATE_SQUAD="${WL_SUB_SEPARATE_SQUAD:-false}"
            fi
            [[ -n "$want_antidpi_conn" ]] && WL_SUB_ANTIDPI_HOST="$want_antidpi_conn"

            prompt_val WL_DOWNLOAD_DOMAIN "Асимметричный XHTTP downloadSettings домен (напр. 2-й CDN; Enter — не разделять)" "${dl_dom:-${WL_DOWNLOAD_DOMAIN:-}}"
            if [[ -n "${WL_DOWNLOAD_DOMAIN:-}" ]]; then
                prompt_val WL_DOWNLOAD_PATH "Путь downloadSettings (Enter — такой же как CDN XHTTP)" "${dl_path:-${WL_DOWNLOAD_PATH:-}}"
            fi
            [[ -z "${WL_CDN_XHTTP_PATH:-}" ]] && WL_CDN_XHTTP_PATH="$(gen_slug_path)"

            # Регистрируем/обновляем этот фронт в cdn-fronts.json
            local helper catalog ffile
            helper="$(_wl_cdn_helper)"
            catalog="$(_wl_cdn_catalog)"
            ffile="$(_wl_fronts_file)"
            WL_CDN_FRONTS_FILE="$ffile"
            if [[ -f "$helper" && -f "$catalog" ]]; then
                python3 "$helper" --catalog "$catalog" add-front \
                    --file "$ffile" \
                    --provider "$WL_CDN_PROVIDER" \
                    --domain "$WL_CDN_DOMAIN" \
                    --sni "$WL_CDN_SNI" \
                    --host-header "$WL_CDN_HOST_HEADER" \
                    --origin-host "${MAIN_DOMAIN:-}" \
                    --sc-max-post "${WL_SC_MAX_POST_BYTES:-500000}" \
                    --download-domain "${WL_DOWNLOAD_DOMAIN:-}" \
                    --download-path "${WL_DOWNLOAD_PATH:-}" \
                    --remark "$cdn_remark" >/dev/null || true
            fi
            ;;
        3|ru-bridge)
            WL_MODE="ru-bridge"
            WL_ENABLED="true"
            WL_ANTI_DPI="true"
            WL_FRAGMENT="${frag:-true}"
            XHTTP_MODE="packet-up"
            WL_CDN_ENABLED="${WL_CDN_ENABLED:-false}"
            log_info "Основной XHTTP переключён в mode=packet-up (оптимально для РФ-мостов и БС)."
            ;;
        *)
            die "Неизвестный режим whitelist: '${mode}'. Допустимы: anti-dpi, cdn (single-cdn), ru-bridge."
            ;;
    esac

    WL_XPADDING_BYTES="${WL_XPADDING_BYTES:-100-1000}"
    WL_SC_MAX_POST_BYTES="${WL_SC_MAX_POST_BYTES:-1000000}"
    WL_SC_MIN_INTERVAL_MS="${WL_SC_MIN_INTERVAL_MS:-30}"
    WL_FRAGMENT_LENGTH="${WL_FRAGMENT_LENGTH:-50-100}"
    WL_FRAGMENT_INTERVAL="${WL_FRAGMENT_INTERVAL:-10-20}"

    if [[ "$salamander" == "true" ]]; then
        log_warn "ВНИМАНИЕ: Salamander XOR-обфускация UDP 443 скрывает QUIC от DPI, но обычные браузеры НЕ смогут открыть сайт-заглушку по HTTP/3 (TCP HTTPS продолжит работать)."
        WL_HY2_SALAMANDER="true"
        [[ -z "${WL_HY2_SALAMANDER_PASS:-}" ]] && WL_HY2_SALAMANDER_PASS="$(gen_alnum 24)"
    elif [[ "$salamander" == "false" ]]; then
        WL_HY2_SALAMANDER="false"
    else
        WL_HY2_SALAMANDER="${WL_HY2_SALAMANDER:-false}"
    fi

    save_config
    whitelist_apply

    if [[ "${WL_CDN_ENABLED:-false}" == "true" ]]; then
        printf '\n'
        whitelist_cdn_guide "${WL_CDN_PROVIDER:-vk}"
    fi
}

whitelist_disable() {
    load_config
    WL_ENABLED="false"
    WL_MODE="off"
    WL_ANTI_DPI="false"
    WL_FRAGMENT="false"
    WL_CDN_ENABLED="false"
    WL_CDN_PROXY_SUB="false"
    WL_SUB_ANTIDPI_HOST="false"
    WL_HY2_SALAMANDER="false"
    save_config
    whitelist_apply
    log_ok "Дополнительные настройки обхода белых списков отключены (устаревшие БС-подключения убраны из подписки)."
}

whitelist_status() {
    load_config
    printf '%b=== Статус обхода «белых списков» / DPI ===%b\n' "$C_BOLD" "$C_RESET"
    printf '  Включено:               %s (режим: %s)\n' "${WL_ENABLED:-false}" "${WL_MODE:-off}"
    printf '  XHTTP Anti-DPI:         %s (xPaddingBytes=%s, maxPost=%s, minInt=%sms, xmux=on)\n' \
        "${WL_ANTI_DPI:-false}" "${WL_XPADDING_BYTES:-100-1000}" "${WL_SC_MAX_POST_BYTES:-1000000}" "${WL_SC_MIN_INTERVAL_MS:-30}"
    printf '  TLS ClientHello Frag:   %s (length=%s, interval=%s ms)\n' \
        "${WL_FRAGMENT:-false}" "${WL_FRAGMENT_LENGTH:-50-100}" "${WL_FRAGMENT_INTERVAL:-10-20}"
    printf '  CDN packet-up фронт:    %s\n' "${WL_CDN_ENABLED:-false}"
    if [[ "${WL_CDN_ENABLED:-false}" == "true" ]]; then
        printf '    Основной провайдер:   %s (Real-IP заголовок: %s)\n' "${WL_CDN_PROVIDER:-custom}" "${WL_CDN_REALIP_HEADER:-X-Forwarded-For}"
        printf '    Домен / SNI / Host:   %s / %s / %s\n' "${WL_CDN_DOMAIN:-—}" "${WL_CDN_SNI:-—}" "${WL_CDN_HOST_HEADER:-${WL_CDN_DOMAIN:-—}}"
        printf '    Путь XHTTP (p-up):    %s (anti-cache no-store + gzip off)\n' "${WL_CDN_XHTTP_PATH:-—}"
        printf '    Origin-Verify header: %s\n' \
            "$([[ -n "${WL_CDN_ORIGIN_HEADER:-}" && -n "${WL_CDN_ORIGIN_SECRET:-}" ]] && echo "${WL_CDN_ORIGIN_HEADER}: *** (${#WL_CDN_ORIGIN_SECRET} симв.)" || echo 'выкл')"
        printf '    Зеркало подписок CDN: %s\n' "${WL_CDN_PROXY_SUB:-false}"
        printf '    Выдача в подписке:    %s\n' \
            "$([[ "${WL_SUB_SEPARATE_SQUAD:-false}" == "true" ]] && echo "отдельный сквад 'Whitelist-Bypass' (выборочно)" || echo "Default-Squad (отдельный connection у всех)")"
        printf '    Split download:       %s\n' "${WL_DOWNLOAD_DOMAIN:-отключено}"
        local cnt=0
        [[ -f "$WL_TRUSTED_IPS_FILE" ]] && cnt="$(grep -c '.' "$WL_TRUSTED_IPS_FILE" 2>/dev/null || echo 0)"
        printf '    Доверенных CIDR:      %s (%s)\n' "$cnt" "$WL_TRUSTED_IPS_FILE"
        local ffile helper
        ffile="$(_wl_fronts_file)"
        helper="$(_wl_cdn_helper)"
        if [[ -f "$ffile" && -f "$helper" ]]; then
            printf '\n  Активные CDN-фронты (%s):\n' "$ffile"
            python3 "$helper" list-fronts --file "$ffile"
        fi
    fi
    printf '  Hysteria2 Salamander:   %s%s\n' "${WL_HY2_SALAMANDER:-false}" \
        "$([[ "${WL_HY2_SALAMANDER:-false}" == "true" ]] && echo ' (HTTP/3 заглушка скрыта, работает TCP HTTPS)' || echo ' (HTTP/3 заглушка активна)')"
    printf '  Cloud Metadata блок:    всегда ВКЛ (169.254.0.0/16, 100.64.0.0/10, fd00:ec2::254/128)\n'
}
