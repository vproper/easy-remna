#!/usr/bin/env bash
# ==============================================================================
# lib/whitelist.sh — настройка обхода «белых списков» (БС) и жёсткого DPI/ТСПУ
#                    (без Reality! Совместимо с XHTTP + Hysteria2 + Nginx 443)
#
# Поддерживаемые применимые механизмы:
#   1. anti-dpi   — XHTTP padding (xPaddingBytes), чанки packet-up, xmux-ротация
#                   соединений (против 16-20 КБ TCP-заморозки), TLS ClientHello fragment
#   2. cdn        — второй случайный XHTTP путь в режиме packet-up (HTTP/1.1 proxy_pass,
#                   работает через любой CDN / WAF / белый reverse-proxy), Real-IP для
#                   Cloudflare/CDN + защита от самобана fail2ban, split downloadSettings
#   3. ru-bridge  — пресет для входной ноды в РФ-облаке (Yandex/VK/Selectel/etc.):
#                   packet-up + anti-dpi + fragment на плече мост->Exit + жёсткий блок
#                   облачных metadata IP (169.254.169.254, 169.254.16.16, 100.100.100.200)
#   4. salamander — опциональная UDP-обфускация Hysteria2 (ВЫКЛ по умолчанию, т.к.
#                   скрывает QUIC и отключает HTTP/3-заглушку для обычных браузеров)
# ==============================================================================

[[ -n "${_EASY_REMNA_WHITELIST_LOADED:-}" ]] && return 0
_EASY_REMNA_WHITELIST_LOADED=1

readonly WL_TRUSTED_IPS_FILE="${EASY_REMNA_ETC}/cdn-trusted-ips.list"
readonly NGINX_REALIP_SNIPPET="/etc/nginx/snippets/easy-remna-realip.conf"

# Проверка окружения сервера и честная оценка применимости методов обхода БС
whitelist_check() {
    load_config
    log_step "Диагностика применимости обхода «белых списков» (БС)"

    local info_json ip cc org
    info_json="$(curl -4fsS --max-time 6 "https://ipinfo.io/json" 2>/dev/null || echo '{}')"
    ip="$(jq -r '.ip // empty' <<< "$info_json" 2>/dev/null || true)"
    cc="$(jq -r '.country // empty' <<< "$info_json" 2>/dev/null || true)"
    org="$(jq -r '.org // empty' <<< "$info_json" 2>/dev/null || true)"

    [[ -z "$ip" ]] && ip="$(detect_public_ip)"
    printf '  Внешний IPv4:  %s\n' "${ip:-не определён}"
    printf '  Страна:        %s\n' "${cc:-не определена}"
    printf '  ASN / Хостер:  %s\n' "${org:-не определён}"
    printf '  Текущая роль:  %s\n\n' "${ROLE:-не задана}"

    local is_ru_cloud="false"
    if [[ "${cc^^}" == "RU" ]]; then
        if grep -iqE 'yandex|vk\.com|mail\.ru|vkontakte|selectel|sber|cloud\.ru|mts|megafon|beeline|vimpelcom|rostelecom|timeweb|beget|firstvds|edgecenter|tinkoff|ozon|wildberries|miran|servers\.ru' <<< "$org"; then
            is_ru_cloud="true"
            log_ok "Обнаружен российский облачный пул (${org})."
            echo "  -> Рекомендуемый режим: 'ru-bridge' (входная нода каскада + XHTTP packet-up + fragment до зарубежного Exit)."
        else
            log_info "Сервер находится в РФ (${org:-unknown ASN})."
            echo "  -> Подходит как входная нода каскада ('ru-bridge'), если IP провайдера доступен у ваших мобильных операторов в режиме БС."
        fi
    else
        log_warn "Сервер находится за пределами РФ (${cc:-unknown})."
        cat <<'EOF'
  Важно понимать ограничения:
  • При жёстком L3/L4 IP-белом списке оператора пакеты напрямую на зарубежный VPS
    не дойдут ни с каким протоколом. Для такого сценария нужен каскад:
      Клиент -> Входная нода в белом РФ-облаке (easy-remna --role entry) -> Этот Exit VPS
    ЛИБО разрешённый L7 CDN / reverse-proxy фронт перед этим сервером.
  • На одном зарубежном сервере реально применимы:
      1) Режим 'cdn'      — второй XHTTP packet-up путь за CDN/WAF + split downloadSettings + Real-IP
      2) Режим 'anti-dpi' — XHTTP padding + xmux-ротация соединений (против 16–20 КБ заморозки) + TLS fragment
EOF
    fi

    # Проверяем, есть ли облачный metadata endpoint (важно для изоляции SSRF)
    if curl -fsS --max-time 1 "http://169.254.169.254/" >/dev/null 2>&1 || \
       curl -fsS --max-time 1 "http://169.254.16.16/" >/dev/null 2>&1; then
        log_info "Обнаружен локальный cloud metadata endpoint — блокировка 169.254.0.0/16 и 100.64.0.0/10 в Xray обязательна (включена автоматически)."
    fi

    if [[ "$is_ru_cloud" == "true" ]]; then
        return 0
    fi
    return 0
}

# Загружает актуальные IPv4/IPv6 CIDR Cloudflare + пользовательские WL_TRUSTED_PROXY_CIDRS
whitelist_write_realip_config() {
    mkdir -p "$EASY_REMNA_ETC" /etc/nginx/snippets
    local provider="${WL_CDN_PROVIDER:-custom}"
    local tmp_ips
    tmp_ips="$(mktemp)"

    if [[ "${WL_CDN_ENABLED:-false}" == "true" && "$provider" == "cloudflare" ]]; then
        log_info "Загружаю актуальные диапазоны IP Cloudflare..."
        curl -fsSL --max-time 15 "https://www.cloudflare.com/ips-v4" >> "$tmp_ips" 2>/dev/null || \
            log_warn "Не удалось скачать ips-v4 Cloudflare."
        printf '\n' >> "$tmp_ips"
        curl -fsSL --max-time 15 "https://www.cloudflare.com/ips-v6" >> "$tmp_ips" 2>/dev/null || \
            log_warn "Не удалось скачать ips-v6 Cloudflare."
        printf '\n' >> "$tmp_ips"
    fi

    if [[ -n "${WL_TRUSTED_PROXY_CIDRS:-}" ]]; then
        local cidr
        for cidr in ${WL_TRUSTED_PROXY_CIDRS//,/ }; do
            [[ -n "$cidr" ]] && printf '%s\n' "$cidr" >> "$tmp_ips"
        done
    fi

    # Оставляем только валидные IPv4/IPv6/CIDR строки
    grep -E '^[0-9a-fA-F:.]+(/[0-9]{1,3})?$' "$tmp_ips" | sort -u > "$WL_TRUSTED_IPS_FILE" || true
    rm -f "$tmp_ips"
    chmod 644 "$WL_TRUSTED_IPS_FILE"

    if [[ "${WL_CDN_ENABLED:-false}" == "true" && -s "$WL_TRUSTED_IPS_FILE" ]]; then
        local header_name="${WL_CDN_REALIP_HEADER:-}"
        if [[ -z "$header_name" ]]; then
            [[ "$provider" == "cloudflare" ]] && header_name="CF-Connecting-IP" || header_name="X-Forwarded-For"
        fi
        {
            printf '# Автогенерируемый список доверенных CDN/reverse-proxy (easy-remna whitelist)\n'
            while IFS= read -r c; do
                [[ -n "$c" ]] && printf 'set_real_ip_from %s;\n' "$c"
            done < "$WL_TRUSTED_IPS_FILE"
            printf 'real_ip_header %s;\n' "$header_name"
            printf 'real_ip_recursive on;\n'
        } > "$NGINX_REALIP_SNIPPET"
        local cnt
        cnt="$(wc -l < "$WL_TRUSTED_IPS_FILE" | tr -d ' ')"
        log_ok "Nginx Real-IP настроен (${cnt} CIDR, заголовок: ${header_name})."
    else
        printf '# Доверенные CDN/reverse-proxy не настроены\n' > "$NGINX_REALIP_SNIPPET"
        : > "$WL_TRUSTED_IPS_FILE"
    fi
}

# Применяет текущие WL_* настройки к Nginx, fail2ban, Xray Config Profile и клиентским шаблонам
whitelist_apply() {
    load_config
    [[ -n "${MAIN_DOMAIN:-}" ]] || die "Конфигурация easy-remna не найдена. Сначала выполните install."

    log_step "Применение настроек обхода белых списков / DPI (режим: ${WL_MODE:-off})"

    whitelist_write_realip_config

    if [[ "${WL_CDN_ENABLED:-false}" == "true" && -z "${WL_CDN_XHTTP_PATH:-}" ]]; then
        WL_CDN_XHTTP_PATH="$(gen_slug_path)"
    fi
    if [[ "${WL_HY2_SALAMANDER:-false}" == "true" && -z "${WL_HY2_SALAMANDER_PASS:-}" ]]; then
        WL_HY2_SALAMANDER_PASS="$(gen_alnum 24)"
    fi
    save_config

    # 1. Nginx (Real-IP + второй путь XHTTP packet-up для CDN)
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

    # 4. Обновляем профиль, CDN-хост и клиентские шаблоны в Remnawave Panel (если есть API токен)
    local api_url="${REMNA_API_URL:-http://127.0.0.1:3000}"
    if [[ -n "${REMNA_API_TOKEN:-}" ]]; then
        local prov_args=(
            provision
            --url "$api_url"
            --token "$REMNA_API_TOKEN"
            --profile-name "easy-remna-${MAIN_DOMAIN%%.*}"
            --profile-file "$out_profile"
            --domain "$MAIN_DOMAIN"
            --xhttp-path "${XHTTP_PATH:-/assets/stream}"
            --xhttp-mode "${XHTTP_MODE:-auto}"
            --node-name "${NODE_NAME:-Main-Node}"
            --node-address "127.0.0.1"
            --node-port "${NODE_PORT:-2222}"
            --node-country "${NODE_COUNTRY:-DE}"
            --squad-name "Default-Squad"
        )
        [[ "${ENABLE_XHTTP:-true}" == "true" ]] && prov_args+=(--enable-xhttp)
        [[ "${ENABLE_HYSTERIA2:-true}" == "true" ]] && prov_args+=(--enable-hysteria2)
        if [[ "${WL_CDN_ENABLED:-false}" == "true" && -n "${WL_CDN_XHTTP_PATH:-}" ]]; then
            prov_args+=(--wl-cdn-xhttp-path "$WL_CDN_XHTTP_PATH")
            [[ -n "${WL_CDN_DOMAIN:-}" ]] && prov_args+=(--wl-cdn-domain "$WL_CDN_DOMAIN")
            [[ -n "${WL_CDN_SNI:-}" ]] && prov_args+=(--wl-cdn-sni "$WL_CDN_SNI")
        fi
        python3 "${SCRIPT_DIR}/tools/remna_api.py" "${prov_args[@]}" >/dev/null && \
            log_ok "Профиль и хосты Remnawave обновлены с параметрами обхода БС." || \
            log_warn "Не удалось обновить профиль по API; готовый JSON: ${out_profile}"

        local tpl_args=(
            push-client-templates
            --url "$api_url"
            --token "$REMNA_API_TOKEN"
            --routing-lists "$routing_json"
            --server-domain "$MAIN_DOMAIN"
            --out-dir "$CLIENT_TEMPLATES_DIR"
            --xhttp-path "${WL_CDN_XHTTP_PATH:-${XHTTP_PATH:-/assets/stream}}"
        )
        [[ "${WL_ANTI_DPI:-false}" == "true" ]] && tpl_args+=(--wl-anti-dpi)
        [[ "${WL_FRAGMENT:-false}" == "true" ]] && tpl_args+=(--wl-fragment)
        [[ -n "${WL_FRAGMENT_LENGTH:-}" ]] && tpl_args+=(--wl-fragment-length "$WL_FRAGMENT_LENGTH")
        [[ -n "${WL_FRAGMENT_INTERVAL:-}" ]] && tpl_args+=(--wl-fragment-interval "$WL_FRAGMENT_INTERVAL")
        [[ -n "${WL_DOWNLOAD_DOMAIN:-}" ]] && tpl_args+=(--wl-download-domain "$WL_DOWNLOAD_DOMAIN")
        [[ -n "${WL_DOWNLOAD_PATH:-}" ]] && tpl_args+=(--wl-download-path "$WL_DOWNLOAD_PATH")
        python3 "${SCRIPT_DIR}/tools/remna_api.py" "${tpl_args[@]}" || \
            log_warn "Клиентские шаблоны сохранены локально в ${CLIENT_TEMPLATES_DIR}."
    else
        # Нода без локальной панели — всё равно генерируем локальный extra JSON
        local tpl_args=(
            push-client-templates
            --routing-lists "$routing_json"
            --server-domain "$MAIN_DOMAIN"
            --out-dir "$CLIENT_TEMPLATES_DIR"
            --xhttp-path "${WL_CDN_XHTTP_PATH:-${XHTTP_PATH:-/assets/stream}}"
        )
        [[ "${WL_ANTI_DPI:-false}" == "true" ]] && tpl_args+=(--wl-anti-dpi)
        [[ "${WL_FRAGMENT:-false}" == "true" ]] && tpl_args+=(--wl-fragment)
        [[ -n "${WL_DOWNLOAD_DOMAIN:-}" ]] && tpl_args+=(--wl-download-domain "$WL_DOWNLOAD_DOMAIN")
        python3 "${SCRIPT_DIR}/tools/remna_api.py" "${tpl_args[@]}" || true
        log_info "Готовый серверный профиль Xray сохранён в ${out_profile}."
    fi

    if declare -F write_credentials_summary >/dev/null 2>&1; then
        write_credentials_summary
    fi
    log_ok "Настройки обхода белых списков применены!"
}

# Интерактивное или CLI-включение режима обхода БС
whitelist_enable() {
    load_config
    local mode="" cdn_dom="" cdn_sni="" cdn_prov="" cidrs="" dl_dom="" dl_path=""
    local frag="" salamander=""

    while (( $# > 0 )); do
        case "$1" in
            --mode)            mode="$2"; shift 2 ;;
            --cdn-domain)      cdn_dom="$2"; shift 2 ;;
            --cdn-sni)         cdn_sni="$2"; shift 2 ;;
            --cdn-provider)    cdn_prov="$2"; shift 2 ;;
            --trusted-cidrs)   cidrs="$2"; shift 2 ;;
            --download-domain) dl_dom="$2"; shift 2 ;;
            --download-path)   dl_path="$2"; shift 2 ;;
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
        echo "  2) cdn       — всё из anti-dpi + резервный XHTTP packet-up путь за CDN/WAF + Real-IP + split download"
        echo "  3) ru-bridge — пресет входного РФ-моста (packet-up + anti-dpi + fragment на плече мост->Exit)"
        prompt_val mode "Выберите режим (anti-dpi / cdn / ru-bridge)" "${WL_MODE:-anti-dpi}"
    fi

    case "$mode" in
        1|anti-dpi)
            WL_MODE="anti-dpi"
            WL_ENABLED="true"
            WL_ANTI_DPI="true"
            WL_FRAGMENT="${frag:-true}"
            WL_CDN_ENABLED="false"
            ;;
        2|cdn)
            WL_MODE="cdn"
            WL_ENABLED="true"
            WL_ANTI_DPI="true"
            WL_FRAGMENT="${frag:-true}"
            WL_CDN_ENABLED="true"
            WL_CDN_PROVIDER="${cdn_prov:-${WL_CDN_PROVIDER:-cloudflare}}"
            prompt_val WL_CDN_PROVIDER "Провайдер CDN / фронта (cloudflare / custom)" "$WL_CDN_PROVIDER"
            prompt_val WL_CDN_DOMAIN "Домен или IP CDN-фронта (через который подключается клиент)" "${cdn_dom:-${WL_CDN_DOMAIN:-$MAIN_DOMAIN}}"
            prompt_val WL_CDN_SNI "SNI для CDN-хоста (обычно совпадает с доменом CDN)" "${cdn_sni:-${WL_CDN_SNI:-$WL_CDN_DOMAIN}}"
            if [[ "$WL_CDN_PROVIDER" == "custom" ]]; then
                prompt_val WL_TRUSTED_PROXY_CIDRS "Доверенные IP/CIDR вашего reverse-proxy/CDN (через пробел)" "${cidrs:-${WL_TRUSTED_PROXY_CIDRS:-}}"
                prompt_val WL_CDN_REALIP_HEADER "Заголовок реального IP от прокси" "${WL_CDN_REALIP_HEADER:-X-Forwarded-For}"
            else
                [[ -n "$cidrs" ]] && WL_TRUSTED_PROXY_CIDRS="$cidrs"
                WL_CDN_REALIP_HEADER="CF-Connecting-IP"
            fi
            prompt_val WL_DOWNLOAD_DOMAIN "Асимметричный XHTTP downloadSettings домен (Enter — не разделять)" "${dl_dom:-${WL_DOWNLOAD_DOMAIN:-}}"
            if [[ -n "${WL_DOWNLOAD_DOMAIN:-}" ]]; then
                prompt_val WL_DOWNLOAD_PATH "Путь downloadSettings (Enter — такой же как CDN XHTTP)" "${dl_path:-${WL_DOWNLOAD_PATH:-}}"
            fi
            [[ -z "${WL_CDN_XHTTP_PATH:-}" ]] && WL_CDN_XHTTP_PATH="$(gen_slug_path)"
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
            die "Неизвестный режим whitelist: '${mode}'. Допустимы: anti-dpi, cdn, ru-bridge."
            ;;
    esac

    WL_XPADDING_BYTES="${WL_XPADDING_BYTES:-100-1000}"
    WL_SC_MAX_POST_BYTES="${WL_SC_MAX_POST_BYTES:-1000000}"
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
}

whitelist_disable() {
    load_config
    WL_ENABLED="false"
    WL_MODE="off"
    WL_ANTI_DPI="false"
    WL_FRAGMENT="false"
    WL_CDN_ENABLED="false"
    WL_HY2_SALAMANDER="false"
    save_config
    whitelist_apply
    log_ok "Дополнительные настройки обхода белых списков отключены."
}

whitelist_status() {
    load_config
    printf '%b=== Статус обхода «белых списков» / DPI ===%b\n' "$C_BOLD" "$C_RESET"
    printf '  Включено:               %s (режим: %s)\n' "${WL_ENABLED:-false}" "${WL_MODE:-off}"
    printf '  XHTTP Anti-DPI:         %s (xPaddingBytes=%s, maxPost=%s, xmux=on)\n' \
        "${WL_ANTI_DPI:-false}" "${WL_XPADDING_BYTES:-100-1000}" "${WL_SC_MAX_POST_BYTES:-1000000}"
    printf '  TLS ClientHello Frag:   %s (length=%s, interval=%s ms)\n' \
        "${WL_FRAGMENT:-false}" "${WL_FRAGMENT_LENGTH:-50-100}" "${WL_FRAGMENT_INTERVAL:-10-20}"
    printf '  CDN packet-up фронт:    %s\n' "${WL_CDN_ENABLED:-false}"
    if [[ "${WL_CDN_ENABLED:-false}" == "true" ]]; then
        printf '    Провайдер:            %s (заголовок: %s)\n' "${WL_CDN_PROVIDER:-custom}" "${WL_CDN_REALIP_HEADER:-X-Forwarded-For}"
        printf '    Домен / SNI:          %s / %s\n' "${WL_CDN_DOMAIN:-—}" "${WL_CDN_SNI:-—}"
        printf '    Путь XHTTP (p-up):    %s\n' "${WL_CDN_XHTTP_PATH:-—}"
        printf '    Split download:       %s\n' "${WL_DOWNLOAD_DOMAIN:-отключено}"
        local cnt=0
        [[ -f "$WL_TRUSTED_IPS_FILE" ]] && cnt="$(grep -c '.' "$WL_TRUSTED_IPS_FILE" 2>/dev/null || echo 0)"
        printf '    Доверенных CIDR:      %s (%s)\n' "$cnt" "$WL_TRUSTED_IPS_FILE"
    fi
    printf '  Hysteria2 Salamander:   %s%s\n' "${WL_HY2_SALAMANDER:-false}" \
        "$([[ "${WL_HY2_SALAMANDER:-false}" == "true" ]] && echo ' (HTTP/3 заглушка скрыта, работает TCP HTTPS)' || echo ' (HTTP/3 заглушка активна)')"
    printf '  Cloud Metadata блок:    всегда ВКЛ (169.254.0.0/16, 100.64.0.0/10, 100.100.100.200/32, fd00:ec2::254/128)\n'
}
