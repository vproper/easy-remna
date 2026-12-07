#!/usr/bin/env bash
# ==============================================================================
# lib/wizard.sh — интерактивный пошаговый мастер настройки («ответил и забыл»)
#
# Особенности:
#   - Два режима опроса: Быстрый (минимум вопросов, полная рандомизация) и Подробный (9 шагов)
#   - Нумерованные меню с понятными описаниями и умными дефолтами по ASN/стране
#   - Автоопределение вашего SSH IP ($SSH_CLIENT) для fail2ban whitelist
#   - Все вопросы задаются ДО старта; возможность отредактировать любой шаг
#     или только сохранить .env (--save-only)
#   - Полностью автономное выполнение с прогресс-баром [k/N], таймером,
#     опциональной настройкой каскада и авто-импортом клиентов, финальным doctor
# ==============================================================================

[[ -n "${_EASY_REMNA_WIZARD_LOADED:-}" ]] && return 0
_EASY_REMNA_WIZARD_LOADED=1

WIZ_PROFILE="quick"          # quick | full
WIZ_CASCADE_TOKENS=()        # er-exit://... токены, введённые в мастере
WIZ_CASCADE_STRATEGY="leastPing"
WIZ_IMPORT_TYPE=""           # "" | remnawave | 3xui | marzban
WIZ_IMPORT_FILE=""
WIZ_SAVE_ENV_PATH=""
WIZ_TOTAL_STEPS=12
WIZ_CURRENT_STEP=0
WIZ_START_TS=0

_wiz_lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
_wiz_upper() { printf '%s' "$1" | tr '[:lower:]' '[:upper:]'; }

_wiz_hr() {
    printf '%b────────────────────────────────────────────────────────────────────────%b\n' "$C_DIM" "$C_RESET"
}

_wiz_header() {
    local step_label="$1"
    local title="$2"
    local hint="${3:-}"
    printf '\n'
    _wiz_hr
    printf '%b[%s]%b %b%s%b\n' "${C_BOLD}${C_CYAN}" "$step_label" "$C_RESET" "${C_BOLD}" "$title" "$C_RESET"
    [[ -n "$hint" ]] && printf '%b%s%b\n' "$C_DIM" "$hint" "$C_RESET"
    _wiz_hr
}

_wiz_read() {
    local var_name="$1"
    local prompt_text="$2"
    local default_val="${3:-}"
    local is_secret="${4:-false}"
    local input=""

    if [[ "$is_secret" == "true" ]]; then
        if [[ -n "$default_val" ]]; then
            printf '%s [%s]: ' "$prompt_text" "$(msg 'задано, Enter — оставить' 'set, Enter — keep')"
        else
            printf '%s [%s]: ' "$prompt_text" "$(msg 'Enter — автогенерация' 'Enter — auto-generate')"
        fi
        if [[ -t 0 ]]; then
            read -r -s input || true
            printf '\n'
        else
            read -r input || true
        fi
    else
        if [[ -n "$default_val" ]]; then
            printf '%s [%s]: ' "$prompt_text" "$default_val"
        else
            printf '%s: ' "$prompt_text"
        fi
        read -r input || true
    fi

    # Обрезаем лишние пробелы по краям
    input="$(printf '%s' "$input" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    if [[ -n "$input" ]]; then
        printf -v "$var_name" '%s' "$input"
    else
        printf -v "$var_name" '%s' "$default_val"
    fi
}

_wiz_yn() {
    local prompt_text="$1"
    local default_ans="${2:-y}"
    local hint="[Y/n]"
    local dl
    dl="$(_wiz_lower "$default_ans")"
    [[ "$dl" == "n" || "$dl" == "false" ]] && hint="[y/N]"
    local ans=""
    printf '%s %s: ' "$prompt_text" "$hint"
    read -r ans || true
    ans="$(_wiz_lower "${ans:-$default_ans}")"
    case "$ans" in
        y|yes|д|да|true|1) return 0 ;;
        *) return 1 ;;
    esac
}

# Рисует прогресс-бар и выполняет шаг с замером времени
_wiz_run_stage() {
    local label="$1"
    shift
    WIZ_CURRENT_STEP=$((WIZ_CURRENT_STEP + 1))
    local pct=$(( WIZ_CURRENT_STEP * 100 / WIZ_TOTAL_STEPS ))
    (( pct > 100 )) && pct=100
    local filled=$(( pct / 5 ))
    local empty=$(( 20 - filled ))
    local bar="" i
    for (( i=0; i<filled; i++ )); do bar+="█"; done
    for (( i=0; i<empty; i++ )); do bar+="░"; done

    printf '\n%b[%2d/%2d] %s %3d%% · %s%b\n' \
        "${C_BOLD}${C_BLUE}" "$WIZ_CURRENT_STEP" "$WIZ_TOTAL_STEPS" "$bar" "$pct" "$label" "$C_RESET"
    _log_write STEP "WIZARD [${WIZ_CURRENT_STEP}/${WIZ_TOTAL_STEPS}] ${label}"

    local t0 t1 elapsed
    t0="$(date +%s)"
    local log_mark=0
    [[ -f "$EASY_REMNA_LOG" ]] && log_mark="$(wc -l < "$EASY_REMNA_LOG" | tr -d ' ')"

    if "$@"; then
        t1="$(date +%s)"
        elapsed=$(( t1 - t0 ))
        printf '%b  ✓ %s (%ds): %s%b\n' "$C_GREEN" "$(msg 'Готово' 'Done')" "$elapsed" "$label" "$C_RESET"
        return 0
    else
        local rc=$?
        log_err "$(msg \
            "Ошибка на этапе [${WIZ_CURRENT_STEP}/${WIZ_TOTAL_STEPS}]: ${label} (код ${rc})" \
            "Failed at stage [${WIZ_CURRENT_STEP}/${WIZ_TOTAL_STEPS}]: ${label} (exit ${rc})")"
        if [[ -f "$EASY_REMNA_LOG" ]]; then
            printf '%b--- %s (%s) ---%b\n' "$C_YELLOW" "$(msg 'Последние строки лога' 'Last log lines')" "$EASY_REMNA_LOG" "$C_RESET" >&2
            tail -n +"$((log_mark + 1))" "$EASY_REMNA_LOG" | tail -n 25 >&2 || true
        fi
        return "$rc"
    fi
}

# Инициализация случайных значений, если они ещё пусты
_wiz_fill_randomized_defaults() {
    if [[ "$ROLE" == "single" || "$ROLE" == "panel" ]]; then
        if [[ "${SINGLE_DOMAIN_MODE:-false}" == "true" ]]; then
            PANEL_DOMAIN="$MAIN_DOMAIN"
            SUB_DOMAIN="$MAIN_DOMAIN"
        else
            [[ -z "${PANEL_DOMAIN:-}" ]] && PANEL_DOMAIN="$(gen_random_subdomain "$MAIN_DOMAIN")"
            [[ -z "${SUB_DOMAIN:-}" ]] && SUB_DOMAIN="$(gen_random_subdomain "$MAIN_DOMAIN")"
            while [[ "$SUB_DOMAIN" == "$PANEL_DOMAIN" ]]; do
                SUB_DOMAIN="$(gen_random_subdomain "$MAIN_DOMAIN")"
            done
        fi
        [[ -z "${ADMIN_USER:-}" ]]          && ADMIN_USER="$(gen_random_username 14)"
        [[ -z "${ADMIN_PASSWORD:-}" ]]      && ADMIN_PASSWORD="$(gen_strong_password 28)"
        [[ -z "${PANEL_COOKIE_GATE:-}" ]]   && PANEL_COOKIE_GATE="true"
        [[ -z "${PANEL_COOKIE_NAME:-}" ]]   && PANEL_COOKIE_NAME="$(gen_random_ident "s" 10)"
        [[ -z "${PANEL_SECRET_PARAM:-}" ]]  && PANEL_SECRET_PARAM="$(gen_random_ident "k" 10)"
        [[ -z "${PANEL_SECRET_KEY:-}" ]]    && PANEL_SECRET_KEY="$(gen_alnum 28)"
        [[ -z "${PANEL_REDIRECT_PATH:-}" ]] && PANEL_REDIRECT_PATH="$(gen_random_path_segment 12)"
        [[ -z "${PANEL_LOGOUT_PATH:-}" ]]   && PANEL_LOGOUT_PATH="$(gen_random_path_segment 12)"
        [[ -z "${REMNA_TOKEN_NAME:-}" ]]    && REMNA_TOKEN_NAME="tok-$(gen_hex 4)"
        if [[ "${SUB_PREFIX_MODE:-auto}" != "root" && -z "${SUB_PREFIX:-}" ]]; then
            SUB_PREFIX="$(gen_random_path_segment 12)"
        fi
        if [[ "${SINGLE_DOMAIN_MODE:-false}" != "true" && -z "${SUB_REDIRECT_PATH:-}" ]]; then
            SUB_REDIRECT_PATH="$(gen_random_path_segment 12)"
        fi
    else
        PANEL_DOMAIN=""
        SUB_DOMAIN=""
        SINGLE_DOMAIN_MODE="false"
    fi

    ENABLE_XHTTP="${ENABLE_XHTTP:-true}"
    ENABLE_HYSTERIA2="${ENABLE_HYSTERIA2:-true}"
    XHTTP_MODE="${XHTTP_MODE:-auto}"
    HY2_UDP_IDLE_TIMEOUT="${HY2_UDP_IDLE_TIMEOUT:-60}"
    HY2_MASQ_TYPE="${HY2_MASQ_TYPE:-proxy}"
    BLOCK_RU_ON_SERVER="${BLOCK_RU_ON_SERVER:-true}"
    BLOCK_TORRENT="${BLOCK_TORRENT:-true}"

    if [[ "$ROLE" != "panel" ]]; then
        [[ -z "${XHTTP_PATH:-}" ]] && XHTTP_PATH="$(gen_slug_path)"
        [[ -z "${NODE_PORT:-}" ]]  && NODE_PORT="$(gen_random_port 18000 58999)"
        NODE_COUNTRY="$(_wiz_upper "${NODE_COUNTRY:-${WIZ_DETECTED_CC:-DE}}")"
        [[ -z "${NODE_NAME:-}" ]]  && NODE_NAME="${NODE_COUNTRY}-${ROLE}-$(gen_lower_alnum 4)"
    fi

    WL_MODE="${WL_MODE:-off}"
    WL_XPADDING_BYTES="${WL_XPADDING_BYTES:-100-1000}"
    WL_SC_MAX_POST_BYTES="${WL_SC_MAX_POST_BYTES:-1000000}"
    WL_SC_MIN_INTERVAL_MS="${WL_SC_MIN_INTERVAL_MS:-30}"
    WL_FRAGMENT_LENGTH="${WL_FRAGMENT_LENGTH:-50-100}"
    WL_FRAGMENT_INTERVAL="${WL_FRAGMENT_INTERVAL:-10-20}"
    WL_HY2_SALAMANDER="${WL_HY2_SALAMANDER:-false}"
    case "$WL_MODE" in
        anti-dpi)
            WL_ENABLED="true"; WL_ANTI_DPI="true"; WL_FRAGMENT="${WL_FRAGMENT:-true}"; WL_CDN_ENABLED="false"
            WL_SUB_ANTIDPI_HOST="${WL_SUB_ANTIDPI_HOST:-true}"
            ;;
        cdn|single-cdn)
            WL_MODE="cdn"
            WL_ENABLED="true"; WL_ANTI_DPI="true"; WL_FRAGMENT="${WL_FRAGMENT:-true}"; WL_CDN_ENABLED="true"
            WL_CDN_PROVIDER="$(whitelist_resolve_cdn_provider "${WL_CDN_PROVIDER:-vk}" 2>/dev/null || echo custom)"
            whitelist_apply_cdn_preset "$WL_CDN_PROVIDER" "false"
            WL_CDN_DOMAIN="${WL_CDN_DOMAIN:-$MAIN_DOMAIN}"
            WL_CDN_SNI="${WL_CDN_SNI:-$WL_CDN_DOMAIN}"
            WL_CDN_HOST_HEADER="${WL_CDN_HOST_HEADER:-$WL_CDN_DOMAIN}"
            WL_CDN_PROXY_SUB="${WL_CDN_PROXY_SUB:-false}"
            WL_SUB_SEPARATE_SQUAD="${WL_SUB_SEPARATE_SQUAD:-false}"
            WL_CDN_FRONTS_FILE="${WL_CDN_FRONTS_FILE:-${EASY_REMNA_ETC}/cdn-fronts.json}"
            [[ -z "${WL_CDN_XHTTP_PATH:-}" ]] && WL_CDN_XHTTP_PATH="$(gen_slug_path)"
            ;;
        ru-bridge)
            WL_ENABLED="true"; WL_ANTI_DPI="true"; WL_FRAGMENT="${WL_FRAGMENT:-true}"
            XHTTP_MODE="packet-up"
            WL_CDN_ENABLED="${WL_CDN_ENABLED:-false}"
            ;;
        *)
            WL_MODE="off"; WL_ENABLED="false"; WL_ANTI_DPI="false"; WL_FRAGMENT="false"; WL_CDN_ENABLED="false"
            ;;
    esac
    if [[ "$WL_HY2_SALAMANDER" == "true" && -z "${WL_HY2_SALAMANDER_PASS:-}" ]]; then
        WL_HY2_SALAMANDER_PASS="$(gen_alnum 24)"
    fi

    [[ -z "${LE_EMAIL:-}" && -n "${MAIN_DOMAIN:-}" ]] && LE_EMAIL="hostmaster@${MAIN_DOMAIN}"
    SSL_METHOD="${SSL_METHOD:-http01}"
    INCLUDE_WWW="${INCLUDE_WWW:-false}"
    DECOY_THEME="${DECOY_THEME:-random}"
    DECOY_LANG="${DECOY_LANG:-en}"
    SSH_PORT="${SSH_PORT:-${WIZ_ACTIVE_SSH:-22}}"
    F2B_404_MAXRETRY="${F2B_404_MAXRETRY:-15}"
    F2B_429_MAXRETRY="${F2B_429_MAXRETRY:-8}"
    F2B_503_MAXRETRY="${F2B_503_MAXRETRY:-5}"
    F2B_CHAIN_MAXRETRY="${F2B_CHAIN_MAXRETRY:-20}"
    AUTO_UPDATE_ENABLED="${AUTO_UPDATE_ENABLED:-true}"
    AUTO_UPDATE_CALENDAR="${AUTO_UPDATE_CALENDAR:-*-*-* 04:15:00}"
    AUTO_UPDATE_XRAY_BINARY="${AUTO_UPDATE_XRAY_BINARY:-true}"
    BACKUP_ENABLED="${BACKUP_ENABLED:-true}"
    BACKUP_CALENDAR="${BACKUP_CALENDAR:-*-*-* 03:30:00}"
    BACKUP_DIR="${BACKUP_DIR:-/var/backups/easy-remna}"
    BACKUP_RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-14}"
}

# --- Интерактивные шаги 1..9 ---

_wiz_step_1_role() {
    _wiz_header "$(msg 'Шаг 1' 'Step 1')" \
        "$(msg 'Сценарий и роль этого сервера' 'Server scenario & role')" \
        "$(msg 'Выберите, какую задачу выполняет этот VPS.' 'Choose what role this VPS will serve.')"
    if is_en; then
        cat <<'EOF'
  1) All-in-one (single)       — Remnawave Panel + VPN node (XHTTP + Hysteria2) [recommended]
  2) Entry bridge (entry)      — Client ingress (e.g. RU cloud for whitelist bypass) → cascade to Exit
  3) Exit server (exit)        — Foreign VPN exit node (connects to panel / cascade)
  4) Intermediate hop (mid)    — Middle hop in a multi-hop chain (Entry → Mid → Exit)
  5) Panel only (panel)        — Management panel & subscription page only (no VPN node)
EOF
    else
        cat <<'EOF'
  1) Всё-в-одном (single)     — Панель Remnawave + VPN-нода (XHTTP + Hysteria2) [рекомендуется]
  2) Входной мост (entry)     — Приём клиентов (например, РФ-облако для обхода БС) → каскад на Exit
  3) Выходной сервер (exit)   — Зарубежная VPN-нода (подключается к панели / каскаду)
  4) Промежуточный узел (mid) — Средний хоп мульти-хоп цепочки (Entry → Mid → Exit)
  5) Только панель (panel)    — Только панель управления и страница подписок (без VPN)
EOF
    fi
    local def_num="1"
    case "${ROLE:-single}" in
        single) def_num="1" ;;
        entry)  def_num="2" ;;
        exit)   def_num="3" ;;
        mid)    def_num="4" ;;
        panel)  def_num="5" ;;
    esac
    local ch=""
    while true; do
        _wiz_read ch "$(msg 'Ваш выбор [1-5]' 'Your choice [1-5]')" "$def_num"
        case "$ch" in
            1|single) ROLE="single"; break ;;
            2|entry)  ROLE="entry";  break ;;
            3|exit)   ROLE="exit";   break ;;
            4|mid)    ROLE="mid";    break ;;
            5|panel)  ROLE="panel";  break ;;
            *) log_warn "$(msg 'Введите число от 1 до 5.' 'Enter a number between 1 and 5.')" ;;
        esac
    done

    if [[ "$ROLE" == "exit" || "$ROLE" == "entry" || "$ROLE" == "mid" ]]; then
        printf '\n'
        _wiz_read NODE_SECRET_KEY "$(msg 'Вставьте SECRET_KEY ноды (из панели Remnawave → Nodes → Add)' 'Paste node SECRET_KEY (from Remnawave Panel → Nodes → Add)')" "${NODE_SECRET_KEY:-}" "true"
        _wiz_read WIZ_REMOTE_PANEL_IP "$(msg 'IP сервера панели Remnawave (для точечного доступа к порту ноды, Enter — пропустить)' 'Remnawave panel server IP (for strict node-port firewall rule, Enter — skip)')" "${WIZ_REMOTE_PANEL_IP:-}"
    fi
}

_wiz_step_2_domains() {
    _wiz_header "$(msg 'Шаг 2' 'Step 2')" \
        "$(msg 'Домен и адреса панели / подписок' 'Domain and panel / subscription URLs')" \
        "$(msg 'По умолчанию панель и подписки получают случайные нейтральные поддомены и пути.' 'By default, panel and subscription endpoints get neutral randomized subdomains & paths.')"
    while true; do
        _wiz_read MAIN_DOMAIN "$(msg 'Основной домен (например, mybrand.com)' 'Primary domain (e.g. mybrand.com)')" "${MAIN_DOMAIN:-}"
        MAIN_DOMAIN="${MAIN_DOMAIN#http://}"
        MAIN_DOMAIN="${MAIN_DOMAIN#https://}"
        MAIN_DOMAIN="${MAIN_DOMAIN%%/*}"
        if ! is_valid_domain "$MAIN_DOMAIN"; then
            log_warn "$(msg "Некорректный домен: '${MAIN_DOMAIN}'. Пример: mybrand.com" "Invalid domain: '${MAIN_DOMAIN}'. Example: mybrand.com")"
            MAIN_DOMAIN=""
            continue
        fi
        if is_ru_tld "$MAIN_DOMAIN"; then
            if [[ "$ROLE" == "entry" ]]; then
                log_info "$(msg 'Замечен .ru/.рф домен (для входного РФ-моста допустимо ради SNI в белых списках).' 'Detected .ru TLD (allowed for RU entry bridge SNI in whitelists).')"
            else
                log_warn "$(msg "Домен ${MAIN_DOMAIN} в зоне .ru/.su/.рф — для зарубежного сервера лучше использовать нероссийский домен!" "Domain ${MAIN_DOMAIN} uses a Russian TLD — use a non-RU domain for a foreign server!")"
                _wiz_yn "$(msg "Всё равно использовать ${MAIN_DOMAIN}?" "Continue with ${MAIN_DOMAIN} anyway?")" "n" || { MAIN_DOMAIN=""; continue; }
            fi
        fi
        break
    done

    if [[ "$WIZ_PROFILE" == "full" ]]; then
        _wiz_yn "$(msg "Добавить www.${MAIN_DOMAIN} в сертификат и Nginx?" "Include www.${MAIN_DOMAIN} in SSL cert & Nginx?")" "${INCLUDE_WWW:-n}" && INCLUDE_WWW="true" || INCLUDE_WWW="false"
    fi

    if [[ "$ROLE" == "single" || "$ROLE" == "panel" ]]; then
        printf '\n%s:\n' "$(msg 'Схема адресов панели и подписок' 'Panel & subscription address layout')"
        if is_en; then
            echo "  1) Neutral random subdomains (e.g. edge-a7k2m9p4.${MAIN_DOMAIN}) [recommended]"
            echo "  2) Single domain (${MAIN_DOMAIN}) with random paths & cookie-gate (no extra DNS A records)"
            echo "  3) Enter custom subdomains manually"
        else
            echo "  1) Случайные нейтральные поддомены (например edge-a7k2m9p4.${MAIN_DOMAIN}) [рекомендуется]"
            echo "  2) Один домен (${MAIN_DOMAIN}) со случайными путями и cookie-gate (не нужны лишние A-записи)"
            echo "  3) Задать свои поддомены вручную"
        fi
        local def_scheme="1"
        [[ "${SINGLE_DOMAIN_MODE:-false}" == "true" ]] && def_scheme="2"
        local sc=""
        _wiz_read sc "$(msg 'Выберите схему [1-3]' 'Select layout [1-3]')" "$def_scheme"
        case "$sc" in
            2)
                SINGLE_DOMAIN_MODE="true"
                PANEL_DOMAIN="$MAIN_DOMAIN"
                SUB_DOMAIN="$MAIN_DOMAIN"
                ;;
            3)
                SINGLE_DOMAIN_MODE="false"
                while true; do
                    _wiz_read PANEL_DOMAIN "Домен панели" "${PANEL_DOMAIN:-$(gen_random_subdomain "$MAIN_DOMAIN")}"
                    is_valid_domain "$PANEL_DOMAIN" && break
                    log_warn "Некорректный домен панели."
                done
                while true; do
                    _wiz_read SUB_DOMAIN "Домен подписок" "${SUB_DOMAIN:-$(gen_random_subdomain "$MAIN_DOMAIN")}"
                    is_valid_domain "$SUB_DOMAIN" && break
                    log_warn "Некорректный домен подписок."
                done
                ;;
            *)
                SINGLE_DOMAIN_MODE="false"
                PANEL_DOMAIN="$(gen_random_subdomain "$MAIN_DOMAIN")"
                SUB_DOMAIN="$(gen_random_subdomain "$MAIN_DOMAIN")"
                while [[ "$SUB_DOMAIN" == "$PANEL_DOMAIN" ]]; do
                    SUB_DOMAIN="$(gen_random_subdomain "$MAIN_DOMAIN")"
                done
                log_ok "Сгенерированы поддомены:"
                printf '    Панель:   %s\n' "$PANEL_DOMAIN"
                printf '    Подписки: %s\n' "$SUB_DOMAIN"
                ;;
        esac

        if [[ "$WIZ_PROFILE" == "full" ]]; then
            local sp_in=""
            _wiz_read sp_in "Префикс пути подписок (Enter = случайный 12-симв., '-' = корень /)" "${SUB_PREFIX:-}"
            if [[ "$sp_in" == "-" || "$sp_in" == "none" ]]; then
                SUB_PREFIX=""
                SUB_PREFIX_MODE="root"
            elif [[ -n "$sp_in" ]]; then
                SUB_PREFIX="$sp_in"
                SUB_PREFIX_MODE="custom"
            else
                SUB_PREFIX="$(gen_random_path_segment 12)"
                SUB_PREFIX_MODE="auto"
            fi
            _wiz_read PANEL_REDIRECT_PATH "Короткий путь редиректа на панель (Enter = случайный)" "${PANEL_REDIRECT_PATH:-}"
            if [[ "$SINGLE_DOMAIN_MODE" != "true" ]]; then
                _wiz_read SUB_REDIRECT_PATH "Короткий путь редиректа подписок (Enter = случайный)" "${SUB_REDIRECT_PATH:-}"
            fi
        fi
    fi
}

_wiz_step_3_ssl() {
    _wiz_header "$(msg 'Шаг 3' 'Step 3')" \
        "$(msg 'SSL-сертификат Let'\''s Encrypt (автопродление)' 'Let'\''s Encrypt SSL certificate (auto-renew)')" \
        "$(msg 'Выпускается единый ECDSA P-256 SAN-сертификат + deploy-hook для Nginx и Hysteria2.' 'Issues a single ECDSA P-256 SAN cert + deploy-hook for Nginx and Hysteria2.')"
    _wiz_read LE_EMAIL "$(msg 'Email для уведомлений Let'\''s Encrypt' 'Email for Let'\''s Encrypt notifications')" "${LE_EMAIL:-hostmaster@${MAIN_DOMAIN}}"
    printf '\n%s:\n' "$(msg 'Способ подтверждения домена' 'Domain validation method')"
    if is_en; then
        echo "  1) HTTP-01 (automatic via port 80, requires DNS A records) [default]"
        echo "  2) DNS-01 via Cloudflare API (no port 80 wait required)"
    else
        echo "  1) HTTP-01 (автоматически через порт 80, нужны A-записи DNS) [по умолчанию]"
        echo "  2) DNS-01 через Cloudflare API (удобно без ожидания A-записей)"
    fi
    local def_ssl="1"
    [[ "${SSL_METHOD:-http01}" == "dns-cloudflare" ]] && def_ssl="2"
    local sc=""
    _wiz_read sc "$(msg 'Способ [1-2]' 'Method [1-2]')" "$def_ssl"
    if [[ "$sc" == "2" ]]; then
        SSL_METHOD="dns-cloudflare"
        while [[ -z "${CF_API_TOKEN:-}" ]]; do
            _wiz_read CF_API_TOKEN "$(msg 'Cloudflare API Token (права Zone:DNS:Edit)' 'Cloudflare API Token (Zone:DNS:Edit scope)')" "${CF_API_TOKEN:-}" "true"
            [[ -n "${CF_API_TOKEN:-}" ]] || log_warn "$(msg 'Токен Cloudflare обязателен для DNS-01.' 'Cloudflare token is required for DNS-01.')"
        done
    else
        SSL_METHOD="http01"
    fi
}

_wiz_step_4_panel_auth() {
    [[ "$ROLE" == "single" || "$ROLE" == "panel" ]] || return 0
    _wiz_header "Шаг 4" "Доступ к панели Remnawave" \
        "Пустые поля автоматически рандомизируются (логин 14 симв., пароль 28 симв., БД/метрики/cookie)."
    local rand_u="${ADMIN_USER:-$(gen_random_username 14)}"
    _wiz_read ADMIN_USER "Логин администратора" "$rand_u"
    _wiz_read ADMIN_PASSWORD "Пароль администратора" "${ADMIN_PASSWORD:-}" "true"
    [[ -z "$ADMIN_PASSWORD" ]] && ADMIN_PASSWORD="$(gen_strong_password 28)"
    _wiz_yn "Включить стелс cookie-gate (без секретной ссылки на домене панели — сайт-заглушка)?" "y" \
        && PANEL_COOKIE_GATE="true" || PANEL_COOKIE_GATE="false"
}

_wiz_step_5_transports() {
    [[ "$ROLE" != "panel" ]] || return 0
    _wiz_header "Шаг 5" "Транспорты (без Reality) и маршрутизация" \
        "Reality отключён. MAX блокируется везде; РФ блокируется на сервере и идёт в direct на клиенте."
    _wiz_yn "Включить VLESS + XHTTP + TLS (TCP 443 за Nginx)?" "y" && ENABLE_XHTTP="true" || ENABLE_XHTTP="false"
    if [[ "$ENABLE_XHTTP" == "true" ]]; then
        echo "  Режим XHTTP: 1) auto [по умолчанию]  2) packet-up (для CDN/БС)  3) stream-one  4) stream-up"
        local xm=""
        _wiz_read xm "Выбор [1-4]" "1"
        case "$xm" in
            2|packet-up)  XHTTP_MODE="packet-up" ;;
            3|stream-one) XHTTP_MODE="stream-one" ;;
            4|stream-up)  XHTTP_MODE="stream-up" ;;
            *)            XHTTP_MODE="auto" ;;
        esac
        _wiz_read XHTTP_PATH "Путь XHTTP (Enter = случайный нейтральный путь)" "${XHTTP_PATH:-}"
    fi
    _wiz_yn "Включить Hysteria2 (UDP 443 + HTTP/3 сайт-заглушка)?" "y" && ENABLE_HYSTERIA2="true" || ENABLE_HYSTERIA2="false"
    if [[ "$ENABLE_XHTTP" != "true" && "$ENABLE_HYSTERIA2" != "true" ]]; then
        log_warn "Нужен хотя бы один транспорт — включаю XHTTP."
        ENABLE_XHTTP="true"
    fi
    if [[ "$ENABLE_HYSTERIA2" == "true" ]]; then
        _wiz_read HY2_UDP_IDLE_TIMEOUT "UDP idle timeout Hysteria2, сек (2..600)" "${HY2_UDP_IDLE_TIMEOUT:-60}"
        echo "  HTTP/3 маскировка: 1) proxy (локальный Nginx -> тот же сайт-заглушка) [рекомендуется]  2) file (напрямую из /var/www/decoy)"
        local mq=""
        _wiz_read mq "Выбор [1-2]" "1"
        [[ "$mq" == "2" ]] && HY2_MASQ_TYPE="file" || HY2_MASQ_TYPE="proxy"
    fi
    _wiz_yn "Блокировать российские домены и GeoIP на сервере (на клиенте — direct)?" "y" && BLOCK_RU_ON_SERVER="true" || BLOCK_RU_ON_SERVER="false"
    _wiz_yn "Блокировать BitTorrent на сервере?" "y" && BLOCK_TORRENT="true" || BLOCK_TORRENT="false"
    _wiz_read NODE_COUNTRY "Код страны ноды (2 буквы ISO)" "${NODE_COUNTRY:-${WIZ_DETECTED_CC:-DE}}"
    _wiz_read NODE_NAME "Имя ноды (Enter = случайное с суффиксом)" "${NODE_NAME:-}"
    _wiz_read NODE_PORT "Внутренний порт ноды (Enter = случайный 18000–58999)" "${NODE_PORT:-}"
}

_wiz_step_6_whitelist() {
    [[ "$ROLE" != "panel" ]] || return 0
    _wiz_header "$(msg 'Шаг 6' 'Step 6')" \
        "$(msg 'Обход «белых списков» (БС) и жёсткого DPI/ТСПУ' 'Whitelist & strict DPI bypass')" \
        "$(msg 'При жёстком IP-белом списке нужен РФ-мост (каскад) или разрешённый CDN. Reality не используется.' 'Strict IP whitelists require a RU bridge (cascade) or whitelisted CDN. No Reality.')"

    local rec_num="2" rec_hint="anti-dpi"
    if [[ "$ROLE" == "entry" || "$(_wiz_upper "${NODE_COUNTRY:-${WIZ_DETECTED_CC:-}}")" == "RU" ]]; then
        rec_num="4"
        rec_hint="$(msg 'ru-bridge (обнаружена РФ / входная роль)' 'ru-bridge (RU / entry role detected)')"
    fi
    if is_en; then
        printf '  Detected: country=%s, ASN=%s → recommended: %b%s%b\n\n' \
            "${WIZ_DETECTED_CC:-?}" "${WIZ_DETECTED_ORG:-?}" "$C_GREEN" "$rec_hint" "$C_RESET"
        cat <<'EOF'
  1) off       — Base configuration without extra obfuscation
  2) anti-dpi  — Separate Anti-DPI connection (XHTTP padding + xmux vs 16–20 KB freeze + TLS fragment)
  3) cdn       — Single foreign VPS behind a CDN (VK / Yandex / EdgeCenter / Selectel / Gcore / CF / Fastly / CloudFront)
  4) ru-bridge — Entry RU bridge preset (packet-up + anti-dpi + fragment toward Exit)
EOF
    else
        printf '  Определено: страна=%s, хостер=%s → рекомендация: %b%s%b\n\n' \
            "${WIZ_DETECTED_CC:-?}" "${WIZ_DETECTED_ORG:-?}" "$C_GREEN" "$rec_hint" "$C_RESET"
        cat <<'EOF'
  1) off       — Базовая конфигурация без доп. обфускации
  2) anti-dpi  — XHTTP padding + xmux-ротация (от 16–20 КБ заморозки) + TLS fragment
  3) cdn       — ОДИН зарубежный VPS за белым CDN (VK Cloud / Yandex / EdgeCenter / Selectel / Gcore / CF / Fastly / CloudFront)
  4) ru-bridge — Пресет для входного РФ-моста (packet-up + anti-dpi + fragment до Exit)
EOF
    fi
    local wc=""
    _wiz_read wc "$(msg 'Выберите режим [1-4]' 'Select mode [1-4]')" "$rec_num"
    case "$wc" in
        1|off)              WL_MODE="off" ;;
        3|cdn|single-cdn)   WL_MODE="cdn" ;;
        4|ru-bridge)        WL_MODE="ru-bridge" ;;
        *)                  WL_MODE="anti-dpi" ;;
    esac

    if [[ "$WL_MODE" == "cdn" ]]; then
        printf '\n'
        whitelist_print_cdn_menu
        local cp=""
        while true; do
            _wiz_read cp "$(msg 'Выберите провайдера CDN [1-9 или ID]' 'Select CDN provider [1-9 or ID]')" "${WL_CDN_PROVIDER:-1}"
            local resolved_cp=""
            resolved_cp="$(whitelist_resolve_cdn_provider "$cp" 2>/dev/null || true)"
            if [[ -n "$resolved_cp" ]]; then
                WL_CDN_PROVIDER="$resolved_cp"
                break
            fi
            log_warn "$(msg \
                "Неизвестный провайдер '${cp}'. Введите число 1–9 или ID (vk, yandex, edgecenter, selectel, gcore, cloudflare, fastly, cloudfront, custom)." \
                "Unknown provider '${cp}'. Enter 1–9 or an ID (vk, yandex, edgecenter, selectel, gcore, cloudflare, fastly, cloudfront, custom).")"
        done
        whitelist_apply_cdn_preset "$WL_CDN_PROVIDER" "true"
        if [[ "$WL_CDN_PROVIDER" == "custom" ]]; then
            _wiz_read WL_TRUSTED_PROXY_CIDRS "$(msg 'Доверенные IP/CIDR вашего прокси/CDN (через пробел)' 'Trusted proxy/CDN IP/CIDRs (space-separated)')" "${WL_TRUSTED_PROXY_CIDRS:-}"
            _wiz_read WL_CDN_REALIP_HEADER "$(msg 'Заголовок реального IP' 'Real-IP header name')" "${WL_CDN_REALIP_HEADER:-X-Forwarded-For}"
        fi
        _wiz_read WL_CDN_DOMAIN "$(msg 'Клиентский домен CDN-фронта (CNAME или тех. домен CDN)' 'Client-facing CDN domain (CNAME or CDN default domain)')" "${WL_CDN_DOMAIN:-$MAIN_DOMAIN}"
        WL_CDN_DOMAIN="${WL_CDN_DOMAIN#https://}"; WL_CDN_DOMAIN="${WL_CDN_DOMAIN#http://}"; WL_CDN_DOMAIN="${WL_CDN_DOMAIN%%/*}"
        _wiz_read WL_CDN_SNI "$(msg 'SNI CDN-фронта' 'CDN TLS SNI')" "${WL_CDN_SNI:-$WL_CDN_DOMAIN}"
        WL_CDN_HOST_HEADER="$WL_CDN_DOMAIN"
        _wiz_yn "$(msg 'Открыть зеркало подписок через CDN (обновление подписок в режиме БС)?' 'Expose subscription mirror via CDN (refresh subs behind whitelists)?')" "${WL_CDN_PROXY_SUB:-y}" \
            && WL_CDN_PROXY_SUB="true" || WL_CDN_PROXY_SUB="false"
        if is_en; then
            echo "  Who should receive the separate CDN bypass connection in their subscription?"
            echo "    1) All users (Default-Squad, alongside normal XHTTP & Hy2) [default]"
            echo "    2) Selected users only (separate 'Whitelist-Bypass' squad — saves paid CDN GBs)"
        else
            echo "  Кому выдавать отдельное подключение 'Обход БС · CDN' в подписке?"
            echo "    1) Всем пользователям (в Default-Squad, рядом с обычными XHTTP и Hy2) [по умолчанию]"
            echo "    2) Выборочно (отдельный сквад Whitelist-Bypass — экономит платный трафик RU CDN)"
        fi
        local sq_ch=""
        _wiz_read sq_ch "$(msg 'Выбор [1-2]' 'Choice [1-2]')" "$([[ "${WL_SUB_SEPARATE_SQUAD:-false}" == "true" ]] && echo 2 || echo 1)"
        [[ "$sq_ch" == "2" ]] && WL_SUB_SEPARATE_SQUAD="true" || WL_SUB_SEPARATE_SQUAD="false"
        if _wiz_yn "$(msg 'Включить секретный Origin-Verify заголовок (прямые запросы мимо CDN → 404)?' 'Enable secret Origin-Verify header (direct requests bypassing CDN → 404)?')" "$([[ -n "${WL_CDN_ORIGIN_SECRET:-}" ]] && echo y || echo n)"; then
            [[ -z "${WL_CDN_ORIGIN_HEADER:-}" ]] && WL_CDN_ORIGIN_HEADER="X-Edge-$(gen_hex 2)"
            [[ -z "${WL_CDN_ORIGIN_SECRET:-}" ]] && WL_CDN_ORIGIN_SECRET="$(gen_alnum 28)"
        else
            WL_CDN_ORIGIN_HEADER=""
            WL_CDN_ORIGIN_SECRET=""
        fi
        _wiz_read WL_DOWNLOAD_DOMAIN "$(msg 'Асимметричный split downloadSettings домен (напр. 2-й CDN; Enter — не разделять)' 'Asymmetric split downloadSettings domain (e.g. 2nd CDN; Enter — none)')" "${WL_DOWNLOAD_DOMAIN:-}"
        log_info "$(msg \
            "После установки готовая шпаргалка для ЛК ${WL_CDN_PROVIDER} (Origin, TTL=0, заголовки) сохранится в /etc/easy-remna/cdn-guide-*.txt." \
            "After install, a ready CDN dashboard guide for ${WL_CDN_PROVIDER} (Origin, TTL=0, headers) will be saved to /etc/easy-remna/cdn-guide-*.txt.")"
        log_info "$(msg \
            'Добавить резервный 2-й CDN (напр. Yandex/EdgeCenter) можно командой: sudo easy-remna whitelist cdn-add' \
            'Add a backup 2nd CDN anytime with: sudo easy-remna whitelist cdn-add')"
    fi

    if [[ "$WIZ_PROFILE" == "full" && "$WL_MODE" != "off" ]]; then
        _wiz_yn "Включить TLS ClientHello fragment (только для TCP XHTTP)?" "y" && WL_FRAGMENT="true" || WL_FRAGMENT="false"
        if [[ "${ENABLE_HYSTERIA2:-true}" == "true" ]]; then
            log_warn "Salamander (UDP-обфускация Hysteria2) скрывает QUIC, но отключает HTTP/3-заглушку для обычных браузеров!"
            _wiz_yn "Включить Salamander на Hysteria2?" "n" && WL_HY2_SALAMANDER="true" || WL_HY2_SALAMANDER="false"
        fi
    fi
}

_wiz_step_7_cascade() {
    [[ "$ROLE" == "panel" || "$ROLE" == "exit" ]] && return 0
    if [[ "$WIZ_PROFILE" == "quick" && "$ROLE" == "single" ]]; then
        return 0
    fi
    _wiz_header "Шаг 7" "Настройка каскада (Exit-серверы)" \
        "Если Exit-сервер уже настроен, выполните на нём 'easy-remna cascade export-token' и вставьте токен сюда."

    local def_ask="n"
    [[ "$ROLE" == "entry" || "$ROLE" == "mid" ]] && def_ask="y"
    if ! _wiz_yn "Подключить Exit-сервер(ы) каскада прямо сейчас?" "$def_ask"; then
        return 0
    fi
    WIZ_CASCADE_TOKENS=()
    while true; do
        local tok=""
        _wiz_read tok "Токен er-exit://... (Enter — закончить добавление)" ""
        [[ -z "$tok" ]] && break
        if [[ "$tok" != er-exit://* ]]; then
            log_warn "Токен должен начинаться с 'er-exit://'. Попробуйте ещё раз."
            continue
        fi
        WIZ_CASCADE_TOKENS+=("$tok")
        log_ok "Добавлен Exit-токен #${#WIZ_CASCADE_TOKENS[@]}."
    done
    if (( ${#WIZ_CASCADE_TOKENS[@]} > 1 )); then
        echo "  Стратегия балансировки: 1) leastPing [по умолчанию]  2) leastLoad  3) roundRobin  4) random"
        local st=""
        _wiz_read st "Выбор [1-4]" "1"
        case "$st" in
            2) WIZ_CASCADE_STRATEGY="leastLoad" ;;
            3) WIZ_CASCADE_STRATEGY="roundRobin" ;;
            4) WIZ_CASCADE_STRATEGY="random" ;;
            *) WIZ_CASCADE_STRATEGY="leastPing" ;;
        esac
    fi
}

_wiz_step_8_decoy() {
    local count="${#DECOY_THEMES[@]}"
    _wiz_header "$(msg 'Шаг 8' 'Step 8')" \
        "$(msg 'Многостраничный сайт-заглушка (HTTPS + HTTP/3)' 'Multi-page decoy website (HTTPS + HTTP/3)')" \
        "$(msg "Отдаётся всем без авторизации (6 страниц + 404/429/503, 0 внешних CDN, ${count} готовых + procedural)." "Served without auth (6 pages + 404/429/503, 0 external CDNs, ${count} themes + procedural).")"
    echo "  0) random          — $(msg "Случайный выбор из ${count} готовых тем [по умолчанию]" "Random pick from ${count} built-in themes [default]")"
    decoy_list_themes | tail -n +2
    local dc=""
    _wiz_read dc "$(msg "Выберите p (процедурный), 0 (random), номер [1-${count}] или ID темы" "Choose p (procedural), 0 (random), number [1-${count}], or theme ID")" "0"
    if [[ -z "$dc" || "$dc" == "0" || "$dc" == "random" ]]; then
        DECOY_THEME="random"
    elif [[ "$dc" == "p" || "$dc" == "P" || "$dc" == "procedural" || "$dc" == "proc" ]]; then
        DECOY_THEME="procedural"
        DECOY_SEED="$(gen_hex 6)"
        log_ok "$(msg "Выбрана процедурная генерация (seed=${DECOY_SEED})." "Procedural generation selected (seed=${DECOY_SEED}).")"
    elif [[ "$dc" =~ ^[0-9]+$ ]] && (( dc >= 1 && dc <= count )); then
        DECOY_THEME="${DECOY_THEMES[$((dc - 1))]}"
    elif decoy_resolve_theme "$dc" >/dev/null 2>&1; then
        DECOY_THEME="$dc"
    else
        log_warn "$(msg "Неизвестная тема '${dc}', выбрано random." "Unknown theme '${dc}', falling back to random.")"
        DECOY_THEME="random"
    fi
    echo "  $(msg 'Язык сайта: 1) en (естественнее для зарубежных VPS) [по умолчанию]  2) ru' 'Decoy site language: 1) en (recommended for foreign VPS) [default]  2) ru')"
    local dl=""
    _wiz_read dl "$(msg 'Язык [1-2]' 'Language [1-2]')" "1"
    [[ "$dl" == "2" || "$dl" == "ru" ]] && DECOY_LANG="ru" || DECOY_LANG="en"
}

_wiz_step_9_ops() {
    _wiz_header "$(msg 'Шаг 9' 'Step 9')" \
        "$(msg 'Автоматизация, защита, бэкапы и Telegram' 'Automation, security, backups & Telegram')" \
        "$(msg 'Все тяжёлые задачи работают сами по systemd timers.' 'All recurring tasks run automatically via systemd timers.')"

    # В быстром режиме спрашиваем только про SSH IP whitelist (если найден) и Telegram
    if [[ -n "${WIZ_ADMIN_SSH_IP:-}" ]]; then
        if _wiz_yn "$(msg "Добавить ваш текущий IP (${WIZ_ADMIN_SSH_IP}) в белый список fail2ban?" "Add your current IP (${WIZ_ADMIN_SSH_IP}) to fail2ban whitelist?")" "y"; then
            if ! grep -qwF "$WIZ_ADMIN_SSH_IP" <<< "${F2B_IGNORE_IPS:-}"; then
                F2B_IGNORE_IPS="${F2B_IGNORE_IPS:+${F2B_IGNORE_IPS} }${WIZ_ADMIN_SSH_IP}"
            fi
        fi
    fi

    if [[ "$WIZ_PROFILE" == "full" ]]; then
        _wiz_read SSH_PORT "Порт SSH (наружу откроются только он, 80/tcp, 443/tcp+udp)" "${SSH_PORT:-${WIZ_ACTIVE_SSH:-22}}"
        _wiz_read F2B_IGNORE_IPS "Доп. доверенные IP/CIDR для fail2ban (через пробел)" "${F2B_IGNORE_IPS:-}"
        _wiz_yn "Включить ежедневное автообновление панели, Xray-core (с откатом) и RU geodata?" "y" \
            && AUTO_UPDATE_ENABLED="true" || AUTO_UPDATE_ENABLED="false"
        if [[ "$AUTO_UPDATE_ENABLED" == "true" ]]; then
            _wiz_read AUTO_UPDATE_CALENDAR "Расписание автообновления (systemd OnCalendar)" "${AUTO_UPDATE_CALENDAR:-*-*-* 04:15:00}"
            _wiz_yn "Обновлять бинарник Xray-core сверх образа remnanode (SHA256)?" "y" \
                && AUTO_UPDATE_XRAY_BINARY="true" || AUTO_UPDATE_XRAY_BINARY="false"
        fi
        _wiz_yn "Включить ежедневные полные бэкапы?" "y" && BACKUP_ENABLED="true" || BACKUP_ENABLED="false"
        if [[ "$BACKUP_ENABLED" == "true" ]]; then
            _wiz_read BACKUP_RETENTION_DAYS "Сколько дней хранить локальные бэкапы" "${BACKUP_RETENTION_DAYS:-14}"
            _wiz_read BACKUP_ENCRYPT_PASS "Пароль шифрования бэкапов AES-256 (Enter — без шифрования)" "${BACKUP_ENCRYPT_PASS:-}" "true"
            _wiz_read RCLONE_REMOTE "rclone remote для выгрузки (например s3:bucket/remna, Enter — нет)" "${RCLONE_REMOTE:-}"
        fi
    fi

    if _wiz_yn "$(msg 'Подключить Telegram-бота (отчёты об обновлениях и отправка бэкапов)?' 'Connect a Telegram bot (update reports & backup uploads)?')" "n"; then
        _wiz_read TG_BOT_TOKEN "Telegram Bot Token" "${TG_BOT_TOKEN:-}" "true"
        _wiz_read TG_CHAT_ID "Telegram Chat ID" "${TG_CHAT_ID:-}"
    fi

    if [[ "$WIZ_PROFILE" == "full" && ( "$ROLE" == "single" || "$ROLE" == "panel" ) ]]; then
        if _wiz_yn "Импортировать существующих клиентов сразу после установки?" "n"; then
            echo "  Источник: 1) Remnawave JSON  2) 3x-ui (x-ui.db / JSON)  3) Marzban JSON"
            local it=""
            _wiz_read it "Выбор [1-3]" "1"
            case "$it" in
                1) WIZ_IMPORT_TYPE="remnawave" ;;
                2) WIZ_IMPORT_TYPE="3xui" ;;
                3) WIZ_IMPORT_TYPE="marzban" ;;
            esac
            _wiz_read WIZ_IMPORT_FILE "Полный путь к файлу на этом сервере" ""
            if [[ -n "$WIZ_IMPORT_FILE" && ! -f "$WIZ_IMPORT_FILE" ]]; then
                log_warn "Файл '${WIZ_IMPORT_FILE}' не найден — импорт пропущен (можно сделать позже через 'easy-remna migrate')."
                WIZ_IMPORT_TYPE=""
                WIZ_IMPORT_FILE=""
            fi
        fi
    fi
}

# Печать красивой сводки перед запуском
_wiz_print_summary() {
    local resolved_theme="$DECOY_THEME"
    [[ "$resolved_theme" == "random" ]] && resolved_theme="random (выберется при старте)"
    printf '\n'
    printf '%b╔══════════════════════════════════════════════════════════════════════╗%b\n' "${C_BOLD}${C_GREEN}" "$C_RESET"
    if is_en; then
        printf '%b║             REVIEW CONFIGURATION BEFORE AUTO-INSTALL                ║%b\n' "${C_BOLD}${C_GREEN}" "$C_RESET"
    else
        printf '%b║             ПРОВЕРКА КОНФИГУРАЦИИ ПЕРЕД АВТОУСТАНОВКОЙ              ║%b\n' "${C_BOLD}${C_GREEN}" "$C_RESET"
    fi
    printf '%b╚══════════════════════════════════════════════════════════════════════╝%b\n' "${C_BOLD}${C_GREEN}" "$C_RESET"
    printf '  %s %b%s%b (%s: %s)\n' "$(msg '1. Роль сервера:        ' '1. Server role:         ')" "$C_BOLD" "$ROLE" "$C_RESET" "$(msg 'язык' 'lang')" "${UI_LANG:-ru}"
    printf '  2. Основной домен:       %s (www=%s)\n' "$MAIN_DOMAIN" "$INCLUDE_WWW"
    if [[ "$ROLE" == "single" || "$ROLE" == "panel" ]]; then
        printf '     Домен панели:         %s %s\n' "$PANEL_DOMAIN" "$([[ "$SINGLE_DOMAIN_MODE" == "true" ]] && echo '(один домен)' || echo '(рандомизирован/выделен)')"
        printf '     Домен подписок:       %s (префикс: %s)\n' "$SUB_DOMAIN" "${SUB_PREFIX:+/${SUB_PREFIX}}"
        printf '     Короткий редирект:    /%s → панель%s\n' "$PANEL_REDIRECT_PATH" "${SUB_REDIRECT_PATH:+, /${SUB_REDIRECT_PATH}/<id> → подписка}"
    fi
    printf '  3. SSL Let'\''s Encrypt:    %s (email: %s)\n' "$SSL_METHOD" "$LE_EMAIL"
    if [[ "$ROLE" == "single" || "$ROLE" == "panel" ]]; then
        printf '  4. Админ панели:         %s / %s (cookie-gate=%s)\n' "$ADMIN_USER" "******** (${#ADMIN_PASSWORD} симв.)" "$PANEL_COOKIE_GATE"
        printf '     PostgreSQL / Metrics: случайные логины, БД и пароли\n'
    fi
    if [[ "$ROLE" != "panel" ]]; then
        printf '  5. Транспорты:           XHTTP=%s (%s, %s) | Hysteria2=%s (UDP 443, %s) | Reality=НЕТ\n' \
            "$ENABLE_XHTTP" "$XHTTP_MODE" "$XHTTP_PATH" "$ENABLE_HYSTERIA2" "$HY2_MASQ_TYPE"
        printf '     Маршрутизация:        MAX → BLOCK везде | РФ → %s на сервере, DIRECT на клиенте\n' \
            "$([[ "$BLOCK_RU_ON_SERVER" == "true" ]] && echo 'BLOCK' || echo 'DIRECT')"
        printf '     Нода:                 %s (%s, внутр. порт %s)\n' "$NODE_NAME" "$NODE_COUNTRY" "$NODE_PORT"
        printf '  6. Обход БС / DPI:       %s' "$WL_MODE"
        if [[ "$WL_CDN_ENABLED" == "true" ]]; then
            printf ' (CDN[%s]: %s, отд. connection: %s, sub-mirror=%s%s)' \
                "${WL_CDN_PROVIDER:-custom}" "$WL_CDN_DOMAIN" \
                "$([[ "${WL_SUB_SEPARATE_SQUAD:-false}" == "true" ]] && echo 'сквад Whitelist-Bypass' || echo 'всем в подписке')" \
                "${WL_CDN_PROXY_SUB:-false}" \
                "$([[ -n "${WL_CDN_ORIGIN_SECRET:-}" ]] && echo ", origin-verify=${WL_CDN_ORIGIN_HEADER}" || echo '')"
        elif [[ "$WL_MODE" == "anti-dpi" ]]; then
            printf ' (отд. connection: Обход БС · Anti-DPI)'
        fi
        [[ "$WL_HY2_SALAMANDER" == "true" ]] && printf ' [Salamander ВКЛ]'
        printf '\n'
    fi
    if (( ${#WIZ_CASCADE_TOKENS[@]} > 0 )); then
        printf '  7. Каскад:               %d Exit-узел(а), стратегия %s\n' "${#WIZ_CASCADE_TOKENS[@]}" "$WIZ_CASCADE_STRATEGY"
    elif [[ "$ROLE" == "entry" || "$ROLE" == "mid" ]]; then
        printf '  7. Каскад:               (добавите позже через easy-remna cascade add)\n'
    fi
    printf '  8. Сайт-заглушка:        %s (язык: %s, HTTPS + HTTP/3 без авторизации)\n' "$resolved_theme" "$DECOY_LANG"
    printf '  9. Фаервол / fail2ban:   порты %s/tcp, 80/tcp, 443/tcp+udp | 404→429→503 | ignore: %s\n' \
        "$SSH_PORT" "${F2B_IGNORE_IPS:-127.0.0.1}"
    printf '     Автообновления:       %s (%s, Xray-core=%s)\n' "$AUTO_UPDATE_ENABLED" "$AUTO_UPDATE_CALENDAR" "$AUTO_UPDATE_XRAY_BINARY"
    printf '     Автобэкапы:           %s (%s дн., AES-256=%s, Telegram=%s)\n' \
        "$BACKUP_ENABLED" "$BACKUP_RETENTION_DAYS" \
        "$([[ -n "${BACKUP_ENCRYPT_PASS:-}" ]] && echo 'да' || echo 'нет')" \
        "$([[ -n "${TG_BOT_TOKEN:-}" ]] && echo 'да' || echo 'нет')"
    [[ -n "$WIZ_IMPORT_FILE" ]] && printf '     Импорт клиентов:      %s (%s)\n' "$WIZ_IMPORT_TYPE" "$WIZ_IMPORT_FILE"
    _wiz_hr
}

# Сохраняет ответы мастера в переносимый .env файл (chmod 600)
_wiz_export_env_file() {
    local target="$1"
    mkdir -p "$(dirname "$target")"
    local tmp
    tmp="$(mktemp)"
    chmod 600 "$tmp"
    local keys=(
        UI_LANG
        ROLE MAIN_DOMAIN INCLUDE_WWW PANEL_DOMAIN SUB_DOMAIN SINGLE_DOMAIN_MODE
        LE_EMAIL SSL_METHOD CF_API_TOKEN
        ADMIN_USER ADMIN_PASSWORD REMNA_TOKEN_NAME
        ENABLE_XHTTP XHTTP_MODE XHTTP_PATH
        ENABLE_HYSTERIA2 HY2_UDP_IDLE_TIMEOUT HY2_MASQ_TYPE
        PANEL_COOKIE_GATE PANEL_COOKIE_NAME PANEL_SECRET_PARAM PANEL_SECRET_KEY
        PANEL_REDIRECT_PATH PANEL_LOGOUT_PATH
        SUB_PREFIX SUB_REDIRECT_PATH
        DECOY_THEME DECOY_LANG DECOY_SEED
        BLOCK_RU_ON_SERVER BLOCK_TORRENT
        NODE_COUNTRY NODE_NAME NODE_PORT NODE_SECRET_KEY
        SSH_PORT F2B_IGNORE_IPS
        F2B_404_MAXRETRY F2B_429_MAXRETRY F2B_503_MAXRETRY F2B_CHAIN_MAXRETRY
        WL_ENABLED WL_MODE WL_ANTI_DPI WL_XPADDING_BYTES WL_SC_MAX_POST_BYTES WL_SC_MIN_INTERVAL_MS
        WL_FRAGMENT WL_FRAGMENT_LENGTH WL_FRAGMENT_INTERVAL
        WL_CDN_ENABLED WL_CDN_PROVIDER WL_CDN_DOMAIN WL_CDN_SNI WL_CDN_HOST_HEADER WL_CDN_XHTTP_PATH
        WL_CDN_REALIP_HEADER WL_TRUSTED_PROXY_CIDRS WL_CDN_FRONTS_FILE
        WL_CDN_ORIGIN_HEADER WL_CDN_ORIGIN_SECRET WL_CDN_PROXY_SUB
        WL_SUB_SEPARATE_SQUAD WL_SUB_ANTIDPI_HOST
        WL_DOWNLOAD_DOMAIN WL_DOWNLOAD_PATH
        WL_HY2_SALAMANDER WL_HY2_SALAMANDER_PASS
        AUTO_UPDATE_ENABLED AUTO_UPDATE_CALENDAR AUTO_UPDATE_XRAY_BINARY
        BACKUP_ENABLED BACKUP_CALENDAR BACKUP_DIR BACKUP_RETENTION_DAYS
        BACKUP_ENCRYPT_PASS TG_BOT_TOKEN TG_CHAT_ID RCLONE_REMOTE
    )
    {
        printf '# Сгенерировано мастером easy-remna v%s (%s)\n' "$EASY_REMNA_VERSION" "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
        printf '# Повторный запуск: sudo ./easy-remna.sh install --non-interactive --config %s\n\n' "$target"
        local k val esc
        for k in "${keys[@]}"; do
            val="${!k:-}"
            esc="${val//\'/\'\\\'\'}"
            printf "%s='%s'\n" "$k" "$esc"
        done
    } > "$tmp"
    mv -f "$tmp" "$target"
    chmod 600 "$target"
    log_ok "Конфигурация сохранена в ${target} (chmod 600)."
}

# Проверка DNS ДО начала автономной установки (чтобы Certbot не остановился на полпути)
_wiz_preflight_dns() {
    [[ "${SSL_METHOD:-http01}" == "http01" && -n "${WIZ_PUB_IP:-}" ]] || return 0
    printf '\n%bНеобходимые DNS A-записи (или wildcard *.%s → %s):%b\n' \
        "$C_YELLOW" "$MAIN_DOMAIN" "$WIZ_PUB_IP" "$C_RESET"
    local d
    while IFS= read -r d; do
        printf '  A  %-40s → %s\n' "$d" "$WIZ_PUB_IP"
    done < <(get_unique_domains)
    printf '\n'

    while true; do
        local dns_ok="true"
        while IFS= read -r d; do
            check_domain_dns "$d" "$WIZ_PUB_IP" || dns_ok="false"
        done < <(get_unique_domains)
        [[ "$dns_ok" == "true" ]] && return 0
        printf '\n'
        if _wiz_yn "Добавьте A-записи у регистратора/в DNS и нажмите Enter для повторной проверки?" "y"; then
            continue
        fi
        _wiz_yn "Всё равно начать установку без подтверждения DNS?" "n" && return 0
        return 1
    done
}

# Автономное выполнение всех шагов (0 вопросов!)
_wiz_execute_unattended() {
    NON_INTERACTIVE="true"
    DECOY_THEME="$(decoy_resolve_theme "${DECOY_THEME:-random}")"
    WIZ_START_TS="$(date +%s)"
    WIZ_CURRENT_STEP=0

    # Считаем точное число этапов
    WIZ_TOTAL_STEPS=10
    [[ "${#WIZ_CASCADE_TOKENS[@]}" -gt 0 ]] && WIZ_TOTAL_STEPS=$((WIZ_TOTAL_STEPS + 1))
    [[ -n "$WIZ_IMPORT_FILE" && -n "$WIZ_IMPORT_TYPE" ]] && WIZ_TOTAL_STEPS=$((WIZ_TOTAL_STEPS + 1))

    printf '\n%b════════════════════════════════════════════════════════════════════════%b\n' "${C_BOLD}${C_MAGENTA}" "$C_RESET"
    printf '%b  %s%b\n' "${C_BOLD}${C_MAGENTA}" \
        "$(msg 'Всё собрано! Можно откинуться на спинку кресла — настраиваю сервер...' 'All set! Sit back and relax — configuring your server...')" "$C_RESET"
    printf '%b  %s: %s%b\n' "$C_DIM" "$(msg 'Подробный лог' 'Detailed log')" "$EASY_REMNA_LOG" "$C_RESET"
    printf '%b════════════════════════════════════════════════════════════════════════%b\n' "${C_BOLD}${C_MAGENTA}" "$C_RESET"

    # Сохраняем IP удалённой панели для распределённой ноды, если задан
    if [[ -n "${WIZ_REMOTE_PANEL_IP:-}" && -n "${NODE_PORT:-}" ]]; then
        mkdir -p "$EASY_REMNA_ETC"
        printf '%s:%s\n' "$WIZ_REMOTE_PANEL_IP" "$NODE_PORT" >> "${EASY_REMNA_ETC}/allowed-panel-ips.list"
        sort -u -o "${EASY_REMNA_ETC}/allowed-panel-ips.list" "${EASY_REMNA_ETC}/allowed-panel-ips.list"
    fi

    _wiz_run_stage "Установка системных пакетов и Docker" install_base_packages
    _wiz_run_stage "Установка CLI easy-remna и сохранение конфига" _wiz_stage_self_cli
    _wiz_run_stage "Настройка фаервола (только ${SSH_PORT}/tcp, 80/tcp, 443/tcp+udp) + BBR" configure_firewall
    _wiz_run_stage "Установка Nginx (HTTP/2, HTTP/3 QUIC, gRPC, gzip)" install_nginx_modern
    _wiz_run_stage "Генерация многостраничного сайта-заглушки '${DECOY_THEME}' (${DECOY_LANG})" \
        deploy_decoy_site "$DECOY_THEME" "$MAIN_DOMAIN" "$DECOY_LANG" "$DECOY_WEB_ROOT"
    _wiz_run_stage "Выпуск SSL-сертификатов Let's Encrypt (${SSL_METHOD})" issue_ssl_certificates
    _wiz_run_stage "Настройка Nginx (HTTPS + HTTP/3, XHTTP, cookie-gate, Real-IP, 404/429/503)" _wiz_stage_nginx_and_f2b

    if [[ "$ROLE" == "single" || "$ROLE" == "panel" ]]; then
        _wiz_run_stage "Развёртывание Remnawave Panel, БД, Subscription Page и автонастройка API" _wiz_stage_panel_and_node
    else
        _wiz_run_stage "Развёртывание Remnanode (Xray-core) и генерация профиля" _wiz_stage_remote_node
    fi

    if (( ${#WIZ_CASCADE_TOKENS[@]} > 0 )); then
        _wiz_run_stage "Подключение каскада (${#WIZ_CASCADE_TOKENS[@]} Exit-узел(а), ${WIZ_CASCADE_STRATEGY})" _wiz_stage_cascade
    fi

    if [[ -n "$WIZ_IMPORT_FILE" && -n "$WIZ_IMPORT_TYPE" ]]; then
        _wiz_run_stage "Импорт клиентов (${WIZ_IMPORT_TYPE}: ${WIZ_IMPORT_FILE})" _wiz_stage_import_clients
    fi

    _wiz_run_stage "Настройка таймеров автообновления и автобэкапов" _wiz_stage_timers
    _wiz_run_stage "Финальная самодиагностика (doctor)" _wiz_stage_finish

    local total_sec=$(( $(date +%s) - WIZ_START_TS ))
    local mins=$(( total_sec / 60 ))
    local secs=$(( total_sec % 60 ))

    printf '\n'
    cat "$EASY_REMNA_CREDS"
    printf '\n%b✅ %s%b\n' "${C_BOLD}${C_GREEN}" \
        "$(msg "ВСЁ ГОТОВО за ${mins} мин ${secs} сек!" "ALL DONE in ${mins}m ${secs}s!")" "$C_RESET"
    printf '   %s %b%s%b (chmod 600)\n' "$(msg 'Сводка доступов:' 'Credentials:    ')" "$C_CYAN" "$EASY_REMNA_CREDS" "$C_RESET"
    printf '   %s %bsudo easy-remna%b\n\n' "$(msg 'Управление:     ' 'Manage:         ')" "$C_CYAN" "$C_RESET"

    send_telegram_msg "✅ <b>easy-remna</b>: сервер <code>${MAIN_DOMAIN}</code> (${ROLE}) успешно настроен за ${mins}м ${secs}с. Заглушка: <code>${DECOY_THEME}</code>. Доступы в <code>${EASY_REMNA_CREDS}</code>."
}

_wiz_stage_self_cli() {
    install_self_cli "$SCRIPT_DIR"
    save_config
}

_wiz_stage_nginx_and_f2b() {
    _wl_sync_primary_front
    whitelist_write_realip_config
    configure_nginx
    configure_fail2ban
    if [[ "${WL_CDN_ENABLED:-false}" == "true" ]]; then
        whitelist_cdn_guide "all" "--quiet" || true
    fi
}

_wiz_stage_panel_and_node() {
    deploy_remnawave_panel
    bootstrap_remnawave_via_api
    /usr/local/sbin/easy-remna-docker-fw 2>/dev/null || true
}

_wiz_stage_remote_node() {
    deploy_remnanode
    if [[ "${AUTO_UPDATE_XRAY_BINARY:-true}" == "true" ]]; then
        update_xray_core_binary || true
    fi
    local routing_json="${EASY_REMNA_HOME}/config/routing-lists.json"
    local node_prof="${EASY_REMNA_ETC}/xray-${ROLE}-profile.json"
    local has_ext_geo="false"
    [[ -s "${REMNA_GEO_DIR}/ru-geoip.dat" && -s "${REMNA_GEO_DIR}/ru-geosite.dat" ]] && has_ext_geo="true"
    build_xray_profile_cli_args "$routing_json" "$node_prof" "$has_ext_geo" "true" "$HY2_MASQ_TYPE"
    python3 "${EASY_REMNA_HOME}/tools/remna_api.py" "${XRAY_PROFILE_ARGS[@]}"
    validate_xray_config_in_container "$node_prof" || true
    /usr/local/sbin/easy-remna-docker-fw 2>/dev/null || true
}

_wiz_stage_cascade() {
    local tok
    for tok in "${WIZ_CASCADE_TOKENS[@]}"; do
        cascade_add_upstream --token "$tok"
    done
    if (( ${#WIZ_CASCADE_TOKENS[@]} > 1 )); then
        cascade_set_strategy "$WIZ_CASCADE_STRATEGY"
    fi
    cascade_apply
    cascade_test || true
}

_wiz_stage_import_clients() {
    case "$WIZ_IMPORT_TYPE" in
        remnawave) cmd_migrate import "$WIZ_IMPORT_FILE" --on-conflict skip ;;
        3xui)      cmd_migrate from-3xui "$WIZ_IMPORT_FILE" --on-conflict skip ;;
        marzban)   cmd_migrate from-marzban "$WIZ_IMPORT_FILE" --on-conflict skip ;;
    esac
}

_wiz_stage_timers() {
    install_autoupdate_timer
    install_backup_timer
    save_config
    write_credentials_summary
}

_wiz_stage_finish() {
    cmd_doctor || log_warn "Некоторые проверки doctor вернули предупреждение (см. выше)."
}

# Главная точка входа мастера
cmd_wizard() {
    local save_only_path=""
    local offline_probe="false"
    local reconfigure_mode="false"
    local input_conf=""
    while (( $# > 0 )); do
        case "$1" in
            --save-only)     save_only_path="$2"; shift 2 ;;
            --offline-probe) offline_probe="true"; shift ;;
            --reconfigure)   reconfigure_mode="true"; shift ;;
            --config)        input_conf="$2"; shift 2 ;;
            *) die "Неизвестный флаг wizard: $1" ;;
        esac
    done

    if [[ "$reconfigure_mode" == "true" ]]; then
        cmd_reconfigure \
            ${save_only_path:+--save-only "$save_only_path"} \
            ${input_conf:+--config "$input_conf"} \
            $([[ "$offline_probe" == "true" ]] && echo "--offline-probe")
        return $?
    fi

    if [[ -z "$save_only_path" ]]; then
        require_root
        check_os
    fi

    if [[ -n "$input_conf" ]]; then
        [[ -f "$input_conf" ]] || die "$(msg "Файл конфига не найден: ${input_conf}" "Config file not found: ${input_conf}")"
        load_config "$input_conf"
    elif [[ -f "$EASY_REMNA_CONF" ]]; then
        load_config "$EASY_REMNA_CONF"
    fi

    print_banner
    # Спрашиваем язык интерфейса (RU / EN), если ещё не задан через --lang / env / config.env
    if [[ "${UI_LANG_EXPLICIT:-false}" != "true" && -z "${UI_LANG:-}" ]]; then
        i18n_select_lang
        printf '\n'
    else
        UI_LANG="${UI_LANG:-ru}"
        export UI_LANG
    fi

    printf '%b  %s%b\n\n' \
        "${C_BOLD}" \
        "$(msg 'Мастер автоматической настройки — ответьте на вопросы и откиньтесь на спинку кресла!' 'Auto-setup wizard — answer a few questions, then sit back and relax!')" \
        "$C_RESET"

    # Быстрое автоопределение окружения
    WIZ_PUB_IP=""
    WIZ_DETECTED_CC="DE"
    WIZ_DETECTED_ORG="unknown"
    WIZ_ACTIVE_SSH="22"
    WIZ_ADMIN_SSH_IP=""
    WIZ_REMOTE_PANEL_IP=""

    if [[ "$offline_probe" != "true" ]]; then
        local info_json
        info_json="$(curl -4fsS --max-time 3 "https://ipinfo.io/json" 2>/dev/null || echo '{}')"
        WIZ_PUB_IP="$(jq -r '.ip // empty' <<< "$info_json" 2>/dev/null || true)"
        WIZ_DETECTED_CC="$(jq -r '.country // empty' <<< "$info_json" 2>/dev/null || true)"
        WIZ_DETECTED_ORG="$(jq -r '.org // empty' <<< "$info_json" 2>/dev/null || true)"
        [[ -z "$WIZ_PUB_IP" ]] && WIZ_PUB_IP="$(detect_public_ip)"
        [[ -z "$WIZ_DETECTED_CC" ]] && WIZ_DETECTED_CC="DE"
    fi
    if command -v sshd >/dev/null 2>&1; then
        local sp
        sp="$(sshd -T 2>/dev/null | awk '/^port /{print $2; exit}' || true)"
        [[ -n "$sp" ]] && WIZ_ACTIVE_SSH="$sp"
    fi
    if [[ -n "${SSH_CLIENT:-}" ]]; then
        WIZ_ADMIN_SSH_IP="${SSH_CLIENT%% *}"
    elif [[ -n "${SSH_CONNECTION:-}" ]]; then
        WIZ_ADMIN_SSH_IP="${SSH_CONNECTION%% *}"
    fi

    if is_en; then
        printf '  %bEnvironment:%b IP=%s | Country=%s | ASN=%s | SSH port=%s%s\n\n' \
            "$C_DIM" "$C_RESET" \
            "${WIZ_PUB_IP:-—}" "${WIZ_DETECTED_CC:-—}" "${WIZ_DETECTED_ORG:-—}" "$WIZ_ACTIVE_SSH" \
            "${WIZ_ADMIN_SSH_IP:+ | Your IP=${WIZ_ADMIN_SSH_IP}}"
        echo "Choose wizard mode:"
        echo "  1) Quick (recommended) — 4–5 key questions, everything else is auto-randomized optimally"
        echo "  2) Full                — all 9 steps (transports, ports, fail2ban, AES-256 backups, migration)"
    else
        printf '  %bОкружение:%b IP=%s | Страна=%s | ASN=%s | SSH порт=%s%s\n\n' \
            "$C_DIM" "$C_RESET" \
            "${WIZ_PUB_IP:-—}" "${WIZ_DETECTED_CC:-—}" "${WIZ_DETECTED_ORG:-—}" "$WIZ_ACTIVE_SSH" \
            "${WIZ_ADMIN_SSH_IP:+ | Ваш IP=${WIZ_ADMIN_SSH_IP}}"
        echo "Выберите режим мастера:"
        echo "  1) Быстрый (рекомендуется) — 4–5 главных вопросов, остальное рандомизируется и ставится оптимально"
        echo "  2) Подробный               — все 9 шагов (транспорты, порты, пороги, бэкапы AES-256, импорт клиентов)"
    fi
    local mode_ch=""
    _wiz_read mode_ch "$(msg 'Режим [1-2]' 'Mode [1-2]')" "1"
    [[ "$mode_ch" == "2" ]] && WIZ_PROFILE="full" || WIZ_PROFILE="quick"

    # Последовательный опрос
    _wiz_step_1_role
    _wiz_step_2_domains
    _wiz_step_3_ssl
    if [[ "$WIZ_PROFILE" == "full" ]]; then
        _wiz_step_4_panel_auth
        _wiz_step_5_transports
    fi
    _wiz_step_6_whitelist
    _wiz_step_7_cascade
    _wiz_step_8_decoy
    _wiz_step_9_ops

    # Заполняем все не заданные поля случайными безопасными значениями
    _wiz_fill_randomized_defaults

    # Цикл подтверждения и точечного редактирования
    while true; do
        _wiz_print_summary
        if [[ -n "$save_only_path" ]]; then
            printf '  %s\n' "$(msg \
                "[y/Enter] Сохранить в ${save_only_path}   [1-9] Изменить шаг   [n] Отмена" \
                "[y/Enter] Save to ${save_only_path}   [1-9] Edit step   [n] Cancel")"
        else
            if is_en; then
                printf '  [y/Enter] %bStart installation!%b   [1-9] Edit step   [s] Save .env   [n] Cancel\n' \
                    "${C_BOLD}${C_GREEN}" "$C_RESET"
            else
                printf '  [y/Enter] %bЗапустить установку!%b   [1-9] Изменить шаг   [s] Сохранить в .env   [n] Отмена\n' \
                    "${C_BOLD}${C_GREEN}" "$C_RESET"
            fi
        fi
        local act=""
        _wiz_read act "$(msg 'Действие' 'Action')" "y"
        act="$(_wiz_lower "$act")"
        case "$act" in
            y|yes|д|да|"")
                if [[ -n "$save_only_path" ]]; then
                    _wiz_export_env_file "$save_only_path"
                    return 0
                fi
                if ! _wiz_preflight_dns; then
                    log_info "Возвращаюсь к экрану сводки (можно поменять домены через '2' или метод SSL через '3')."
                    continue
                fi
                _wiz_execute_unattended
                return 0
                ;;
            s|save)
                local spath="${WIZ_SAVE_ENV_PATH:-./easy-remna-answers.env}"
                _wiz_read spath "Куда сохранить .env файл" "$spath"
                WIZ_SAVE_ENV_PATH="$spath"
                _wiz_export_env_file "$spath"
                if ! _wiz_yn "Продолжить и запустить установку сейчас?" "n"; then
                    return 0
                fi
                ;;
            1) _wiz_step_1_role; _wiz_fill_randomized_defaults ;;
            2) _wiz_step_2_domains; _wiz_fill_randomized_defaults ;;
            3) _wiz_step_3_ssl; _wiz_fill_randomized_defaults ;;
            4) _wiz_step_4_panel_auth; _wiz_fill_randomized_defaults ;;
            5) _wiz_step_5_transports; _wiz_fill_randomized_defaults ;;
            6) _wiz_step_6_whitelist; _wiz_fill_randomized_defaults ;;
            7) _wiz_step_7_cascade; _wiz_fill_randomized_defaults ;;
            8) _wiz_step_8_decoy; _wiz_fill_randomized_defaults ;;
            9) _wiz_step_9_ops; _wiz_fill_randomized_defaults ;;
            n|no|н|нет|q|quit)
                log_info "Установка отменена пользователем."
                return 0
                ;;
            *)
                log_warn "Введите y (запуск), 1–9 (правка шага), s (сохранить .env) или n (выход)."
                ;;
        esac
    done
}

# ==============================================================================
# Интерактивный режим ДОНАСТРОЙКИ уже установленного сервера (reconfigure)
#   - Не трогает БД, пользователей и неизменённые секреты
#   - Спрашивает только отмеченные пользователем блоки (мультивыбор: напр. "4 5 7")
#   - Показывает diff "Было → Стало" и точный список затрагиваемых сервисов
#   - После [Enter/y] автономно применяет изменения с прогресс-баром [k/N]
# ==============================================================================

# Мягкий импорт базовых значений, если Remnawave уже стоит без /etc/easy-remna/config.env
detect_existing_installation() {
    if [[ -f "$EASY_REMNA_CONF" ]]; then
        return 0
    fi
    if [[ -f "${REMNA_PANEL_DIR}/.env" || -f "${REMNA_NODE_DIR}/docker-compose.yml" ]]; then
        return 2
    fi
    return 1
}

_wiz_import_unmanaged_defaults() {
    if [[ -f "${REMNA_PANEL_DIR}/.env" ]]; then
        local fe sub
        fe="$(grep -E '^FRONT_END_DOMAIN=' "${REMNA_PANEL_DIR}/.env" 2>/dev/null | cut -d= -f2- | tr -d '"' | tr -d "'" || true)"
        sub="$(grep -E '^SUB_PUBLIC_DOMAIN=' "${REMNA_PANEL_DIR}/.env" 2>/dev/null | cut -d= -f2- | tr -d '"' | tr -d "'" || true)"
        [[ -n "$fe" && -z "${PANEL_DOMAIN:-}" ]] && PANEL_DOMAIN="$fe"
        if [[ -n "$sub" && -z "${SUB_DOMAIN:-}" ]]; then
            SUB_DOMAIN="${sub%%/*}"
            [[ "$sub" == */* ]] && SUB_PREFIX="${sub#*/}"
        fi
        if [[ -z "${MAIN_DOMAIN:-}" && -n "$fe" ]]; then
            MAIN_DOMAIN="$fe"
        fi
        if [[ -f "${REMNA_NODE_DIR}/docker-compose.yml" ]]; then
            ROLE="${ROLE:-single}"
        else
            ROLE="${ROLE:-panel}"
        fi
    elif [[ -f "${REMNA_NODE_DIR}/docker-compose.yml" ]]; then
        ROLE="${ROLE:-exit}"
    fi
    if [[ -f "${REMNA_NODE_DIR}/.env" && -z "${NODE_PORT:-}" ]]; then
        NODE_PORT="$(grep -E '^NODE_PORT=' "${REMNA_NODE_DIR}/.env" 2>/dev/null | cut -d= -f2- | tr -d '"' || true)"
    fi
}

_wiz_snapshot_vars() {
    local dst_file="$1"
    local tracked=(
        UI_LANG
        MAIN_DOMAIN INCLUDE_WWW PANEL_DOMAIN SUB_DOMAIN SINGLE_DOMAIN_MODE
        LE_EMAIL SSL_METHOD CF_API_TOKEN
        PANEL_COOKIE_GATE PANEL_COOKIE_NAME PANEL_SECRET_PARAM PANEL_SECRET_KEY
        PANEL_REDIRECT_PATH PANEL_LOGOUT_PATH SUB_PREFIX SUB_REDIRECT_PATH
        ENABLE_XHTTP XHTTP_MODE XHTTP_PATH
        ENABLE_HYSTERIA2 HY2_UDP_IDLE_TIMEOUT HY2_MASQ_TYPE
        BLOCK_RU_ON_SERVER BLOCK_TORRENT NODE_COUNTRY NODE_NAME NODE_PORT
        WL_ENABLED WL_MODE WL_ANTI_DPI WL_XPADDING_BYTES WL_SC_MAX_POST_BYTES WL_SC_MIN_INTERVAL_MS
        WL_FRAGMENT WL_FRAGMENT_LENGTH WL_FRAGMENT_INTERVAL
        WL_CDN_ENABLED WL_CDN_PROVIDER WL_CDN_DOMAIN WL_CDN_SNI WL_CDN_HOST_HEADER WL_CDN_XHTTP_PATH
        WL_CDN_REALIP_HEADER WL_TRUSTED_PROXY_CIDRS WL_CDN_FRONTS_FILE
        WL_CDN_ORIGIN_HEADER WL_CDN_ORIGIN_SECRET WL_CDN_PROXY_SUB
        WL_SUB_SEPARATE_SQUAD WL_SUB_ANTIDPI_HOST
        WL_DOWNLOAD_DOMAIN WL_DOWNLOAD_PATH
        WL_HY2_SALAMANDER WL_HY2_SALAMANDER_PASS
        DECOY_THEME DECOY_LANG DECOY_SEED
        SSH_PORT F2B_IGNORE_IPS F2B_404_MAXRETRY F2B_429_MAXRETRY F2B_503_MAXRETRY F2B_CHAIN_MAXRETRY
        AUTO_UPDATE_ENABLED AUTO_UPDATE_CALENDAR AUTO_UPDATE_XRAY_BINARY
        BACKUP_ENABLED BACKUP_CALENDAR BACKUP_DIR BACKUP_RETENTION_DAYS
        BACKUP_ENCRYPT_PASS TG_BOT_TOKEN TG_CHAT_ID RCLONE_REMOTE
    )
    : > "$dst_file"
    chmod 600 "$dst_file"
    local k
    for k in "${tracked[@]}"; do
        printf '%s=%s\n' "$k" "${!k:-}" >> "$dst_file"
    done
}

_wiz_print_diff() {
    local before_file="$1"
    local after_file="$2"
    python3 - "$before_file" "$after_file" <<'PYEOF'
import sys
from pathlib import Path

secret_keys = {
    "CF_API_TOKEN", "PANEL_SECRET_KEY", "WL_HY2_SALAMANDER_PASS",
    "WL_CDN_ORIGIN_SECRET", "BACKUP_ENCRYPT_PASS", "TG_BOT_TOKEN",
}
def load_kv(p):
    out = {}
    for line in Path(p).read_text(encoding="utf-8").splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            out[k] = v
    return out

def fmt(k, v):
    if not v:
        return "(пусто)"
    if k in secret_keys:
        return f"*** ({len(v)} симв.)"
    return v

b, a = load_kv(sys.argv[1]), load_kv(sys.argv[2])
changes = [(k, b.get(k, ""), a.get(k, "")) for k in a if b.get(k, "") != a.get(k, "")]
if not changes:
    print("  (параметры config.env не изменились)")
else:
    for k, old, new in changes:
        print(f"  • {k:<24} {fmt(k, old)}  →  {fmt(k, new)}")
PYEOF
}

_wiz_reconf_apply_panel_env() {
    local env_file="${REMNA_PANEL_DIR}/.env"
    [[ -f "$env_file" ]] || return 0

    local fe_domain="${PANEL_DOMAIN}"
    [[ "${SINGLE_DOMAIN_MODE:-false}" == "true" ]] && fe_domain="${MAIN_DOMAIN}"

    local sub_pub="${SUB_DOMAIN}"
    local sp="${SUB_PREFIX:-}"
    sp="${sp#/}"; sp="${sp%/}"
    if [[ "${SINGLE_DOMAIN_MODE:-false}" == "true" ]]; then
        [[ -z "$sp" ]] && sp="$(gen_random_path_segment 12)" && SUB_PREFIX="$sp"
        sub_pub="${MAIN_DOMAIN}/${sp}"
    elif [[ -n "$sp" ]]; then
        sub_pub="${SUB_DOMAIN}/${sp}"
    fi

    # Меняем ТОЛЬКО домены — APP_SECRET, POSTGRES_* и DATABASE_URL не трогаем!
    _env_set "$env_file" "FRONT_END_DOMAIN" "$fe_domain"
    _env_set "$env_file" "SUB_PUBLIC_DOMAIN" "$sub_pub"
    grep -q '^PANEL_DOMAIN=' "$env_file" && _env_set "$env_file" "PANEL_DOMAIN" "$fe_domain"

    (cd "$REMNA_PANEL_DIR" && docker compose up -d remnawave)

    if [[ -f "${REMNA_SUB_DIR}/.env" && -f "${REMNA_SUB_DIR}/docker-compose.yml" ]]; then
        _env_set "${REMNA_SUB_DIR}/.env" "CUSTOM_SUB_PREFIX" "$sp"
        (cd "$REMNA_SUB_DIR" && docker compose up -d --force-recreate)
    fi
    log_ok "Домены в .env панели и subscription-page обновлены (БД и секреты сохранены)."
}

_wiz_reconf_apply_xray() {
    local routing_json="${SCRIPT_DIR}/config/routing-lists.json"
    [[ -f "$routing_json" ]] || routing_json="${EASY_REMNA_HOME}/config/routing-lists.json"
    local out_profile="${EASY_REMNA_ETC}/xray-profile.json"
    [[ "${ROLE:-single}" != "single" && "${ROLE:-single}" != "panel" ]] && \
        out_profile="${EASY_REMNA_ETC}/xray-${ROLE}-profile.json"

    local has_ext_geo="false"
    [[ -s "${REMNA_GEO_DIR}/ru-geoip.dat" && -s "${REMNA_GEO_DIR}/ru-geosite.dat" ]] && has_ext_geo="true"

    build_xray_profile_cli_args "$routing_json" "$out_profile" "$has_ext_geo" "true" "${HY2_MASQ_TYPE:-proxy}"
    python3 "${SCRIPT_DIR}/tools/remna_api.py" "${XRAY_PROFILE_ARGS[@]}"

    if ! validate_xray_config_in_container "$out_profile"; then
        build_xray_profile_cli_args "$routing_json" "$out_profile" "false" "true" "${HY2_MASQ_TYPE:-proxy}"
        python3 "${SCRIPT_DIR}/tools/remna_api.py" "${XRAY_PROFILE_ARGS[@]}"
        if ! validate_xray_config_in_container "$out_profile"; then
            build_xray_profile_cli_args "$routing_json" "$out_profile" "false" "false" "${HY2_MASQ_TYPE:-proxy}"
            python3 "${SCRIPT_DIR}/tools/remna_api.py" "${XRAY_PROFILE_ARGS[@]}"
            validate_xray_config_in_container "$out_profile" || log_warn "Проверьте ${out_profile} вручную."
        fi
    fi

    # Обновляем NODE_PORT в /opt/remnanode/.env если поменялся
    if [[ -f "${REMNA_NODE_DIR}/.env" && -n "${NODE_PORT:-}" ]]; then
        local cur_np
        cur_np="$(grep -E '^NODE_PORT=' "${REMNA_NODE_DIR}/.env" | cut -d= -f2- | tr -d '"' || true)"
        if [[ -n "$cur_np" && "$cur_np" != "$NODE_PORT" ]]; then
            _env_set "${REMNA_NODE_DIR}/.env" "NODE_PORT" "$NODE_PORT"
            local cargs=(-f docker-compose.yml)
            [[ -f "${REMNA_NODE_DIR}/docker-compose.xray.yml" ]] && cargs+=(-f docker-compose.xray.yml)
            (cd "$REMNA_NODE_DIR" && docker compose "${cargs[@]}" up -d --force-recreate remnanode)
        fi
    fi

    local api_url="${REMNA_API_URL:-http://127.0.0.1:3000}"
    if [[ -n "${REMNA_API_TOKEN:-}" ]]; then
        build_remna_provision_args "$api_url" "$REMNA_API_TOKEN" "$out_profile" "false" "true"
        python3 "${SCRIPT_DIR}/tools/remna_api.py" "${REMNA_PROVISION_ARGS[@]}" >/dev/null || \
            log_warn "Не удалось обновить профиль по API; готовый JSON: ${out_profile}"

        build_remna_tpl_args "$routing_json" "$CLIENT_TEMPLATES_DIR" "$api_url" "$REMNA_API_TOKEN"
        python3 "${SCRIPT_DIR}/tools/remna_api.py" "${REMNA_TPL_ARGS[@]}" || true
    fi
}

_wiz_show_live_card() {
    printf '%b╔══════════════════════════════════════════════════════════════════════╗%b\n' "${C_BOLD}${C_CYAN}" "$C_RESET"
    if is_en; then
        printf '%b║                   CURRENT SERVER CONFIGURATION                      ║%b\n' "${C_BOLD}${C_CYAN}" "$C_RESET"
    else
        printf '%b║                   ТЕКУЩАЯ КОНФИГУРАЦИЯ СЕРВЕРА                      ║%b\n' "${C_BOLD}${C_CYAN}" "$C_RESET"
    fi
    printf '%b╚══════════════════════════════════════════════════════════════════════╝%b\n' "${C_BOLD}${C_CYAN}" "$C_RESET"
    printf '  %s: %b%s%b | %s: %b%s%b | %s: %b%s (%s)%b | UI: %s\n' \
        "$(msg 'Роль' 'Role')" "$C_BOLD" "${ROLE:-single}" "$C_RESET" \
        "$(msg 'Домен' 'Domain')" "$C_GREEN" "${MAIN_DOMAIN:-—}" "$C_RESET" \
        "$(msg 'Заглушка' 'Decoy')" "$C_MAGENTA" "${DECOY_THEME:-—}" "${DECOY_LANG:-en}" "$C_RESET" "${UI_LANG:-ru}"
    if [[ "${ROLE:-single}" == "single" || "${ROLE:-single}" == "panel" ]]; then
        printf '  Панель: %s (cookie-gate=%s) | Подписки: %s%s\n' \
            "${PANEL_DOMAIN:-—}" "${PANEL_COOKIE_GATE:-true}" \
            "${SUB_DOMAIN:-—}" "${SUB_PREFIX:+/${SUB_PREFIX}}"
    fi
    if [[ "${ROLE:-single}" != "panel" ]]; then
        printf '  Транспорты: XHTTP=%s (%s) | Hysteria2=%s | БС/DPI: %s | Каскад: %s\n' \
            "${ENABLE_XHTTP:-true}" "${XHTTP_MODE:-auto}" \
            "${ENABLE_HYSTERIA2:-true}" "${WL_MODE:-off}" "${CASCADE_ENABLED:-false}"
    fi
    if command -v systemctl >/dev/null 2>&1; then
        printf '  Службы: nginx=%s | fail2ban=%s | autoupdate=%s | backup=%s\n' \
            "$(systemctl is-active nginx 2>/dev/null || echo -)" \
            "$(systemctl is-active fail2ban 2>/dev/null || echo -)" \
            "$(systemctl is-active easy-remna-autoupdate.timer 2>/dev/null || echo -)" \
            "$(systemctl is-active easy-remna-backup.timer 2>/dev/null || echo -)"
    fi
    printf '\n'
}

cmd_reconfigure() {
    local save_only_path=""
    local offline_probe="false"
    local input_conf=""
    while (( $# > 0 )); do
        case "$1" in
            --save-only)     save_only_path="$2"; shift 2 ;;
            --offline-probe) offline_probe="true"; shift ;;
            --config)        input_conf="$2"; shift 2 ;;
            *) die "Неизвестный флаг reconfigure: $1" ;;
        esac
    done

    if [[ -z "$save_only_path" ]]; then
        require_root
    fi

    if [[ -n "$input_conf" ]]; then
        [[ -f "$input_conf" ]] || die "Файл конфига не найден: ${input_conf}"
        load_config "$input_conf"
    elif [[ -f "$EASY_REMNA_CONF" ]]; then
        load_config "$EASY_REMNA_CONF"
    else
        _wiz_import_unmanaged_defaults
        [[ -n "${MAIN_DOMAIN:-}" ]] || die "Установленная конфигурация не найдена. Запустите 'sudo easy-remna wizard'."
    fi

    WIZ_PROFILE="full"
    WIZ_PUB_IP=""
    WIZ_DETECTED_CC="${NODE_COUNTRY:-DE}"
    WIZ_DETECTED_ORG="unknown"
    WIZ_ACTIVE_SSH="${SSH_PORT:-22}"
    WIZ_ADMIN_SSH_IP=""
    WIZ_REMOTE_PANEL_IP=""
    WIZ_CASCADE_TOKENS=()
    WIZ_CASCADE_REMOVE=()
    WIZ_CASCADE_STRATEGY=""
    WIZ_REDIR_ADDS=()
    WIZ_REDIR_DELS=()
    WIZ_IMPORT_TYPE=""
    WIZ_IMPORT_FILE=""
    local do_ssl_renew="false"
    local do_rotate_secrets="false"

    if [[ "$offline_probe" != "true" ]]; then
        WIZ_PUB_IP="$(detect_public_ip)"
    fi
    if [[ -n "${SSH_CLIENT:-}" ]]; then
        WIZ_ADMIN_SSH_IP="${SSH_CLIENT%% *}"
    elif [[ -n "${SSH_CONNECTION:-}" ]]; then
        WIZ_ADMIN_SSH_IP="${SSH_CONNECTION%% *}"
    fi

    local snap_before snap_after
    snap_before="$(mktemp)"
    snap_after="$(mktemp)"
    # Подставляем пути по значению, т.к. RETURN trap при set -u видит local после выхода из скоупа
    # shellcheck disable=SC2064
    trap "rm -f '${snap_before}' '${snap_after}'; trap - RETURN" RETURN
    _wiz_snapshot_vars "$snap_before"

    print_banner
    _wiz_show_live_card

    if is_en; then
        printf '%bInteractive Reconfigure%b — database, users, and untouched secrets are preserved.\n' "$C_BOLD" "$C_RESET"
        printf '%bEnter section numbers separated by spaces (e.g. 5 7 9), or all / 0 (back):%b\n\n' "$C_DIM" "$C_RESET"
        printf '   1) Domains & URLs       [%s | panel: %s | sub: %s%s]\n' \
            "${MAIN_DOMAIN:-—}" "${PANEL_DOMAIN:-—}" "${SUB_DOMAIN:-—}" "${SUB_PREFIX:+/${SUB_PREFIX}}"
        printf '   2) SSL Let'\''s Encrypt    [%s | %s]\n' "${SSL_METHOD:-http01}" "${LE_EMAIL:-—}"
        printf '   3) Panel security       [cookie-gate=%s | rotate secrets/links]\n' "${PANEL_COOKIE_GATE:-true}"
        printf '   4) Transports & routing [XHTTP=%s (%s) | Hy2=%s | RU block=%s]\n' \
            "${ENABLE_XHTTP:-true}" "${XHTTP_MODE:-auto}" "${ENABLE_HYSTERIA2:-true}" "${BLOCK_RU_ON_SERVER:-true}"
        printf '   5) Whitelist / DPI      [%s%s]\n' \
            "${WL_MODE:-off}" "$([[ "${WL_CDN_ENABLED:-false}" == "true" ]] && echo ", CDN=${WL_CDN_DOMAIN}" || echo '')"
        printf '   6) Cascade (Entry→Exit) [%s]\n' "${CASCADE_ENABLED:-false}"
        printf '   7) Decoy website        [%s (%s)]\n' "${DECOY_THEME:-—}" "${DECOY_LANG:-en}"
        printf '   8) Firewall & fail2ban  [SSH=%s | limits %s/%s/%s | whitelist]\n' \
            "${SSH_PORT:-22}" "${F2B_404_MAXRETRY:-15}" "${F2B_429_MAXRETRY:-8}" "${F2B_503_MAXRETRY:-5}"
        printf '   9) Updates & backups    [upd=%s | bkp=%s (%sd) | TG=%s]\n' \
            "${AUTO_UPDATE_ENABLED:-true}" "${BACKUP_ENABLED:-true}" "${BACKUP_RETENTION_DAYS:-14}" \
            "$([[ -n "${TG_BOT_TOKEN:-}" ]] && echo 'yes' || echo 'no')"
        printf '  10) Nginx redirects      [add / remove short links]\n'
    else
        printf '%bИнтерактивная донастройка%b — БД, пользователи и неизменённые секреты сохраняются.\n' "$C_BOLD" "$C_RESET"
        printf '%bУкажите номера нужных разделов через пробел (например: 5 7 9), или all / 0 (назад):%b\n\n' "$C_DIM" "$C_RESET"
        printf '   1) Домены и адреса      [%s | панель: %s | подписки: %s%s]\n' \
            "${MAIN_DOMAIN:-—}" "${PANEL_DOMAIN:-—}" "${SUB_DOMAIN:-—}" "${SUB_PREFIX:+/${SUB_PREFIX}}"
        printf '   2) SSL Let'\''s Encrypt    [%s | %s]\n' "${SSL_METHOD:-http01}" "${LE_EMAIL:-—}"
        printf '   3) Безопасность панели  [cookie-gate=%s | ротация секретов/ссылок]\n' "${PANEL_COOKIE_GATE:-true}"
        printf '   4) Транспорты и роутинг [XHTTP=%s (%s) | Hy2=%s | RU block=%s]\n' \
            "${ENABLE_XHTTP:-true}" "${XHTTP_MODE:-auto}" "${ENABLE_HYSTERIA2:-true}" "${BLOCK_RU_ON_SERVER:-true}"
        printf '   5) Обход БС / DPI       [%s%s]\n' \
            "${WL_MODE:-off}" "$([[ "${WL_CDN_ENABLED:-false}" == "true" ]] && echo ", CDN=${WL_CDN_DOMAIN}" || echo '')"
        printf '   6) Каскад (Entry→Exit)  [%s]\n' "${CASCADE_ENABLED:-false}"
        printf '   7) Сайт-заглушка        [%s (%s)]\n' "${DECOY_THEME:-—}" "${DECOY_LANG:-en}"
        printf '   8) Фаервол и fail2ban   [SSH=%s | пороги %s/%s/%s | whitelist]\n' \
            "${SSH_PORT:-22}" "${F2B_404_MAXRETRY:-15}" "${F2B_429_MAXRETRY:-8}" "${F2B_503_MAXRETRY:-5}"
        printf '   9) Обновления и бэкапы  [upd=%s | bkp=%s (%sд) | TG=%s]\n' \
            "${AUTO_UPDATE_ENABLED:-true}" "${BACKUP_ENABLED:-true}" "${BACKUP_RETENTION_DAYS:-14}" \
            "$([[ -n "${TG_BOT_TOKEN:-}" ]] && echo 'да' || echo 'нет')"
        printf '  10) Редиректы Nginx      [добавить / удалить короткие ссылки]\n'
    fi
    printf '  11) %s\n' "$(msg 'Импорт клиентов      [Remnawave JSON / 3x-ui / Marzban]' 'Client migration     [Remnawave JSON / 3X-UI / Marzban]')"
    printf '  12) %s [%s]\n' "$(msg 'Язык интерфейса      ' 'Interface language   ')" "${UI_LANG:-ru}"
    printf '   0) %s\n\n' "$(msg 'Отмена / назад' 'Cancel / back')"

    local selection=""
    _wiz_read selection "$(msg 'Что донастроить? (напр. 5 7)' 'Sections to reconfigure (e.g. 5 7)')" ""
    selection="$(_wiz_lower "${selection//,/ }")"
    [[ -z "$selection" || "$selection" == "0" || "$selection" == "q" ]] && {
        log_info "Донастройка отменена."
        return 0
    }
    [[ "$selection" == "all" || "$selection" == "все" ]] && selection="1 2 3 4 5 6 7 8 9"

    local dirty_ssl="false" dirty_decoy="false" dirty_realip="false"
    local dirty_nginx="false" dirty_f2b="false" dirty_fw="false"
    local dirty_panel_env="false" dirty_xray="false" dirty_cascade="false"
    local dirty_timers="false" dirty_redir="false" dirty_import="false"

    local old_main="${MAIN_DOMAIN:-}" old_panel="${PANEL_DOMAIN:-}" old_sub="${SUB_DOMAIN:-}"
    local old_sp="${SUB_PREFIX:-}" old_www="${INCLUDE_WWW:-false}" old_sdm="${SINGLE_DOMAIN_MODE:-false}"

    local tok
    for tok in $selection; do
        case "$tok" in
            1)
                _wiz_step_2_domains
                dirty_nginx="true"
                if [[ "$MAIN_DOMAIN" != "$old_main" || "$PANEL_DOMAIN" != "$old_panel" || "$SUB_DOMAIN" != "$old_sub" || "$INCLUDE_WWW" != "$old_www" ]]; then
                    dirty_ssl="true"
                fi
                if [[ "$MAIN_DOMAIN" != "$old_main" ]]; then
                    dirty_decoy="true"
                    dirty_xray="true"
                fi
                if [[ "$PANEL_DOMAIN" != "$old_panel" || "$SUB_DOMAIN" != "$old_sub" || "$SUB_PREFIX" != "$old_sp" || "$SINGLE_DOMAIN_MODE" != "$old_sdm" ]]; then
                    dirty_panel_env="true"
                fi
                ;;
            2)
                _wiz_step_3_ssl
                dirty_ssl="true"
                if _wiz_yn "Принудительно проверить/перевыпустить SAN-сертификат сейчас?" "y"; then
                    do_ssl_renew="true"
                fi
                ;;
            3)
                _wiz_header "Донастройка" "Безопасность панели и стелс-ссылки" \
                    "Пароль/логин существующего админа в БД не затрагиваются."
                _wiz_yn "Включить cookie-gate (без секретной ссылки — сайт-заглушка)?" "${PANEL_COOKIE_GATE:-y}" \
                    && PANEL_COOKIE_GATE="true" || PANEL_COOKIE_GATE="false"
                if _wiz_yn "Сгенерировать новые случайные cookie, query-параметр, секрет и короткие редиректы?" "y"; then
                    do_rotate_secrets="true"
                    PANEL_COOKIE_NAME="$(gen_random_ident "s" 10)"
                    PANEL_SECRET_PARAM="$(gen_random_ident "k" 10)"
                    PANEL_SECRET_KEY="$(gen_alnum 28)"
                    PANEL_REDIRECT_PATH="$(gen_random_path_segment 12)"
                    PANEL_LOGOUT_PATH="$(gen_random_path_segment 12)"
                    [[ "${SINGLE_DOMAIN_MODE:-false}" != "true" ]] && SUB_REDIRECT_PATH="$(gen_random_path_segment 12)"
                fi
                dirty_nginx="true"
                ;;
            4)
                _wiz_step_5_transports
                dirty_nginx="true"
                dirty_xray="true"
                ;;
            5)
                _wiz_step_6_whitelist
                _wiz_fill_randomized_defaults
                dirty_realip="true"
                dirty_nginx="true"
                dirty_f2b="true"
                dirty_xray="true"
                ;;
            6)
                _wiz_header "Донастройка" "Каскад (Entry → [Mid] → Exit)" \
                    "Можно добавить новые Exit-токены, удалить старые и сменить стратегию балансировки."
                [[ -f "${CASCADE_UPSTREAMS_FILE:-$CASCADE_UPSTREAMS_DEFAULT}" ]] && cascade_list || echo "  (сейчас каскад пуст)"
                if _wiz_yn "Добавить Exit-токен(ы) er-exit://...?" "y"; then
                    while true; do
                        local ct=""
                        _wiz_read ct "Токен er-exit://... (Enter — закончить)" ""
                        [[ -z "$ct" ]] && break
                        if [[ "$ct" == er-exit://* ]]; then
                            WIZ_CASCADE_TOKENS+=("$ct")
                            dirty_cascade="true"
                        else
                            log_warn "Токен должен начинаться с er-exit://"
                        fi
                    done
                fi
                if _wiz_yn "Удалить какой-либо существующий upstream по tag?" "n"; then
                    local rtag=""
                    _wiz_read rtag "Введите tag(s) через пробел" ""
                    if [[ -n "$rtag" ]]; then
                        local rt
                        for rt in $rtag; do WIZ_CASCADE_REMOVE+=("$rt"); done
                        dirty_cascade="true"
                    fi
                fi
                if _wiz_yn "Изменить стратегию балансировки?" "n"; then
                    echo "  1) leastPing  2) leastLoad  3) roundRobin  4) random"
                    local cs=""
                    _wiz_read cs "Выбор [1-4]" "1"
                    case "$cs" in
                        2) WIZ_CASCADE_STRATEGY="leastLoad" ;;
                        3) WIZ_CASCADE_STRATEGY="roundRobin" ;;
                        4) WIZ_CASCADE_STRATEGY="random" ;;
                        *) WIZ_CASCADE_STRATEGY="leastPing" ;;
                    esac
                    dirty_cascade="true"
                fi
                ;;
            7)
                _wiz_step_8_decoy
                dirty_decoy="true"
                ;;
            8)
                _wiz_header "Донастройка" "Фаервол (UFW) и fail2ban (404 → 429 → 503)"
                local old_ssh="${SSH_PORT:-22}"
                _wiz_read SSH_PORT "Порт SSH" "${SSH_PORT:-22}"
                [[ "$SSH_PORT" != "$old_ssh" ]] && dirty_fw="true"
                if [[ -n "$WIZ_ADMIN_SSH_IP" ]] && ! grep -qwF "$WIZ_ADMIN_SSH_IP" <<< "${F2B_IGNORE_IPS:-}"; then
                    if _wiz_yn "Добавить ваш текущий IP (${WIZ_ADMIN_SSH_IP}) в белый список fail2ban?" "y"; then
                        F2B_IGNORE_IPS="${F2B_IGNORE_IPS:+${F2B_IGNORE_IPS} }${WIZ_ADMIN_SSH_IP}"
                    fi
                fi
                _wiz_read F2B_IGNORE_IPS "Белый список IP/CIDR fail2ban (через пробел)" "${F2B_IGNORE_IPS:-}"
                _wiz_read F2B_404_MAXRETRY "Порог банов 404 (за 1 мин)" "${F2B_404_MAXRETRY:-15}"
                _wiz_read F2B_429_MAXRETRY "Порог банов 429 (за 1 мин)" "${F2B_429_MAXRETRY:-8}"
                _wiz_read F2B_503_MAXRETRY "Порог банов 503 (за 2 мин)" "${F2B_503_MAXRETRY:-5}"
                _wiz_read F2B_CHAIN_MAXRETRY "Порог суммарной волны 404+429+503 (за 2 мин)" "${F2B_CHAIN_MAXRETRY:-20}"
                if [[ "${ROLE:-single}" != "single" && "${ROLE:-single}" != "panel" ]]; then
                    _wiz_read WIZ_REMOTE_PANEL_IP "Разрешить порт ноды ${NODE_PORT:-2222}/tcp для IP панели (Enter — не менять)" ""
                    [[ -n "$WIZ_REMOTE_PANEL_IP" ]] && dirty_fw="true"
                fi
                dirty_f2b="true"
                ;;
            9)
                _wiz_header "Донастройка" "Автообновления, бэкапы и Telegram / rclone"
                _wiz_yn "Включить ежедневное автообновление (панель + нода + geodata)?" "${AUTO_UPDATE_ENABLED:-y}" \
                    && AUTO_UPDATE_ENABLED="true" || AUTO_UPDATE_ENABLED="false"
                if [[ "$AUTO_UPDATE_ENABLED" == "true" ]]; then
                    _wiz_read AUTO_UPDATE_CALENDAR "Расписание автообновления (OnCalendar)" "${AUTO_UPDATE_CALENDAR:-*-*-* 04:15:00}"
                    _wiz_yn "Обновлять бинарник Xray-core сверх образа (SHA256)?" "${AUTO_UPDATE_XRAY_BINARY:-y}" \
                        && AUTO_UPDATE_XRAY_BINARY="true" || AUTO_UPDATE_XRAY_BINARY="false"
                fi
                _wiz_yn "Включить ежедневные полные бэкапы?" "${BACKUP_ENABLED:-y}" \
                    && BACKUP_ENABLED="true" || BACKUP_ENABLED="false"
                if [[ "$BACKUP_ENABLED" == "true" ]]; then
                    _wiz_read BACKUP_CALENDAR "Расписание бэкапов (OnCalendar)" "${BACKUP_CALENDAR:-*-*-* 03:30:00}"
                    _wiz_read BACKUP_RETENTION_DAYS "Хранить бэкапы (дней)" "${BACKUP_RETENTION_DAYS:-14}"
                    _wiz_read BACKUP_ENCRYPT_PASS "Пароль шифрования AES-256 ('-' = убрать)" "${BACKUP_ENCRYPT_PASS:-}" "true"
                    [[ "$BACKUP_ENCRYPT_PASS" == "-" ]] && BACKUP_ENCRYPT_PASS=""
                    _wiz_read RCLONE_REMOTE "rclone remote ('-' = убрать)" "${RCLONE_REMOTE:-}"
                    [[ "$RCLONE_REMOTE" == "-" ]] && RCLONE_REMOTE=""
                fi
                if _wiz_yn "Настроить / обновить Telegram-бота?" "$([[ -n "${TG_BOT_TOKEN:-}" ]] && echo y || echo n)"; then
                    _wiz_read TG_BOT_TOKEN "Telegram Bot Token ('-' = отключить)" "${TG_BOT_TOKEN:-}" "true"
                    if [[ "$TG_BOT_TOKEN" == "-" ]]; then
                        TG_BOT_TOKEN=""; TG_CHAT_ID=""
                    else
                        _wiz_read TG_CHAT_ID "Telegram Chat ID" "${TG_CHAT_ID:-}"
                    fi
                fi
                dirty_timers="true"
                ;;
            10)
                _wiz_header "Донастройка" "Пользовательские редиректы Nginx"
                [[ -f "$NGINX_REDIRECTS_CONF" ]] && nginx_redirect_list || echo "  (пусто)"
                while _wiz_yn "Добавить редирект?" "n"; do
                    local rp="" ru="" rc="302"
                    _wiz_read rp "Путь на ${MAIN_DOMAIN} (например /docs)" ""
                    _wiz_read ru "Целевой URL (https://...)" ""
                    _wiz_read rc "Код (301/302)" "302"
                    [[ -n "$rp" && -n "$ru" ]] && WIZ_REDIR_ADDS+=("${rp}|${ru}|${rc}") && dirty_redir="true"
                done
                while _wiz_yn "Удалить редирект?" "n"; do
                    local dp=""
                    _wiz_read dp "Путь для удаления (например /docs)" ""
                    [[ -n "$dp" ]] && WIZ_REDIR_DELS+=("$dp") && dirty_redir="true"
                done
                ;;
            11)
                _wiz_header "Донастройка" "Импорт клиентов"
                echo "  1) Remnawave JSON   2) 3x-ui (x-ui.db / JSON)   3) Marzban JSON"
                local it=""
                _wiz_read it "Источник [1-3]" "1"
                case "$it" in
                    1) WIZ_IMPORT_TYPE="remnawave" ;;
                    2) WIZ_IMPORT_TYPE="3xui" ;;
                    3) WIZ_IMPORT_TYPE="marzban" ;;
                esac
                _wiz_read WIZ_IMPORT_FILE "Путь к файлу" ""
                if [[ -n "$WIZ_IMPORT_FILE" && -f "$WIZ_IMPORT_FILE" ]]; then
                    dirty_import="true"
                else
                    log_warn "$(msg "Файл '${WIZ_IMPORT_FILE}' не найден — пропущено." "File '${WIZ_IMPORT_FILE}' not found — skipped.")"
                    WIZ_IMPORT_TYPE=""; WIZ_IMPORT_FILE=""
                fi
                ;;
            12)
                i18n_select_lang
                ;;
            *)
                log_warn "Неизвестный номер раздела: '${tok}' — пропущено."
                ;;
        esac
    done

    _wiz_fill_randomized_defaults
    _wiz_snapshot_vars "$snap_after"

    # Собираем список затрагиваемых действий
    local actions=()
    [[ "$dirty_fw" == "true" ]]        && actions+=("Фаервол UFW")
    [[ "$dirty_realip" == "true" ]]    && actions+=("CDN Real-IP списки")
    [[ "$dirty_decoy" == "true" ]]     && actions+=("Сайт-заглушка")
    [[ "$dirty_ssl" == "true" ]]       && actions+=("Let's Encrypt SSL")
    [[ "$dirty_panel_env" == "true" ]] && actions+=("Remnawave Panel & Sub .env")
    [[ "$dirty_nginx" == "true" ]]     && actions+=("Nginx reload")
    [[ "$dirty_redir" == "true" ]]     && actions+=("Редиректы Nginx")
    [[ "$dirty_f2b" == "true" ]]       && actions+=("fail2ban")
    [[ "$dirty_xray" == "true" ]]      && actions+=("Xray профиль + шаблоны API")
    [[ "$dirty_cascade" == "true" ]]   && actions+=("Каскад + тест Exit")
    [[ "$dirty_timers" == "true" ]]    && actions+=("systemd таймеры")
    [[ "$dirty_import" == "true" ]]    && actions+=("Импорт клиентов")

    printf '\n'
    printf '%b╔══════════════════════════════════════════════════════════════════════╗%b\n' "${C_BOLD}${C_GREEN}" "$C_RESET"
    printf '%b║                  ИЗМЕНЕНИЯ ДЛЯ ПРИМЕНЕНИЯ (DIFF)                    ║%b\n' "${C_BOLD}${C_GREEN}" "$C_RESET"
    printf '%b╚══════════════════════════════════════════════════════════════════════╝%b\n' "${C_BOLD}${C_GREEN}" "$C_RESET"
    _wiz_print_diff "$snap_before" "$snap_after"
    [[ "$do_rotate_secrets" == "true" ]] && echo "  • Ротация cookie-gate и коротких редиректов (подписки клиентов не затронуты)"
    (( ${#WIZ_CASCADE_TOKENS[@]} > 0 )) && echo "  • Добавить Exit-узлов в каскад: ${#WIZ_CASCADE_TOKENS[@]}"
    (( ${#WIZ_CASCADE_REMOVE[@]} > 0 )) && echo "  • Удалить Exit-узлов: ${WIZ_CASCADE_REMOVE[*]}"
    [[ -n "$WIZ_CASCADE_STRATEGY" ]]    && echo "  • Стратегия каскада → ${WIZ_CASCADE_STRATEGY}"
    (( ${#WIZ_REDIR_ADDS[@]} > 0 ))     && echo "  • Добавить редиректов Nginx: ${#WIZ_REDIR_ADDS[@]}"
    (( ${#WIZ_REDIR_DELS[@]} > 0 ))     && echo "  • Удалить редиректов Nginx: ${#WIZ_REDIR_DELS[@]}"
    [[ -n "$WIZ_IMPORT_FILE" ]]         && echo "  • Импорт клиентов: ${WIZ_IMPORT_TYPE} (${WIZ_IMPORT_FILE})"
    printf '\n  %bБудут обновлены компоненты:%b %s\n' "$C_BOLD" "$C_RESET" "${actions[*]:-(только сохранение конфига)}"
    _wiz_hr

    if [[ -n "$save_only_path" ]]; then
        if _wiz_yn "Сохранить обновлённую конфигурацию в ${save_only_path}?" "y"; then
            _wiz_export_env_file "$save_only_path"
        fi
        return 0
    fi

    if ! _wiz_yn "Применить эти изменения автоматически сейчас?" "y"; then
        log_info "Изменения не применены."
        return 0
    fi

    if [[ "$dirty_ssl" == "true" ]]; then
        _wiz_preflight_dns || { log_info "Отменено до выпуска SSL."; return 0; }
    fi

    NON_INTERACTIVE="true"
    [[ "$dirty_decoy" == "true" ]] && DECOY_THEME="$(decoy_resolve_theme "${DECOY_THEME:-random}")"
    WIZ_START_TS="$(date +%s)"
    WIZ_CURRENT_STEP=0
    WIZ_TOTAL_STEPS=$(( ${#actions[@]} + 2 ))

    printf '\n%b  Применяю выбранные изменения — можно откинуться на спинку кресла...%b\n' "${C_BOLD}${C_MAGENTA}" "$C_RESET"

    _wiz_run_stage "Сохранение обновлённого config.env" save_config

    if [[ "$dirty_fw" == "true" ]]; then
        if [[ -n "$WIZ_REMOTE_PANEL_IP" ]]; then
            _wiz_run_stage "Обновление UFW + доступ панели ${WIZ_REMOTE_PANEL_IP}" _wiz_reconf_fw_panel
        else
            _wiz_run_stage "Переприменение фаервола UFW (${SSH_PORT}/tcp, 80/tcp, 443/tcp+udp)" configure_firewall
        fi
    fi
    [[ "$dirty_realip" == "true" ]]    && _wiz_run_stage "Синхронизация CDN-фронтов и обновление доверенных CIDR" _wiz_reconf_sync_cdn
    [[ "$dirty_decoy" == "true" ]]     && _wiz_run_stage "Обновление сайта-заглушки '${DECOY_THEME}' (${DECOY_LANG})" \
        deploy_decoy_site "$DECOY_THEME" "$MAIN_DOMAIN" "$DECOY_LANG" "$DECOY_WEB_ROOT"
    [[ "$dirty_ssl" == "true" ]]       && _wiz_run_stage "Выпуск/обновление SSL Let's Encrypt" issue_ssl_certificates
    [[ "$dirty_panel_env" == "true" ]] && _wiz_run_stage "Обновление доменов Remnawave Panel и Subscription Page" _wiz_reconf_apply_panel_env
    [[ "$dirty_nginx" == "true" ]]     && _wiz_run_stage "Перегенерация и перезагрузка Nginx" configure_nginx
    [[ "$dirty_redir" == "true" ]]     && _wiz_run_stage "Применение пользовательских редиректов Nginx" _wiz_reconf_apply_redirs
    [[ "$dirty_f2b" == "true" ]]       && _wiz_run_stage "Обновление джейлов fail2ban" configure_fail2ban
    [[ "$dirty_xray" == "true" ]]      && _wiz_run_stage "Обновление Xray Config Profile, Hosts и клиентских шаблонов" _wiz_reconf_apply_xray
    [[ "$dirty_cascade" == "true" ]]   && _wiz_run_stage "Обновление и проверка каскада" _wiz_reconf_apply_cascade
    [[ "$dirty_timers" == "true" ]]    && _wiz_run_stage "Обновление таймеров автообновления и бэкапов" _wiz_stage_timers
    [[ "$dirty_import" == "true" ]]    && _wiz_run_stage "Импорт клиентов (${WIZ_IMPORT_TYPE})" _wiz_stage_import_clients

    _wiz_run_stage "Обновление credentials.txt и быстрая проверка (doctor)" _wiz_reconf_finish

    local total_sec=$(( $(date +%s) - WIZ_START_TS ))
    printf '\n%b✅ Донастройка завершена за %d сек!%b\n' "${C_BOLD}${C_GREEN}" "$total_sec" "$C_RESET"
    printf '   Актуальные доступы: %b%s%b\n\n' "$C_CYAN" "$EASY_REMNA_CREDS" "$C_RESET"
    if [[ "$do_rotate_secrets" == "true" || "$dirty_panel_env" == "true" ]]; then
        cat "$EASY_REMNA_CREDS"
    fi
    send_telegram_msg "🔧 <b>easy-remna</b>: донастройка <code>${MAIN_DOMAIN}</code> завершена за ${total_sec}с (${actions[*]:-config})."
}

_wiz_reconf_sync_cdn() {
    if [[ "${WL_CDN_ENABLED:-false}" == "true" && -n "${WL_CDN_DOMAIN:-}" ]]; then
        local helper catalog ffile
        helper="$(_wl_cdn_helper)"
        catalog="$(_wl_cdn_catalog)"
        ffile="$(_wl_fronts_file)"
        WL_CDN_FRONTS_FILE="$ffile"
        if [[ -f "$helper" && -f "$catalog" ]]; then
            python3 "$helper" --catalog "$catalog" add-front \
                --file "$ffile" \
                --provider "${WL_CDN_PROVIDER:-custom}" \
                --domain "$WL_CDN_DOMAIN" \
                --sni "${WL_CDN_SNI:-$WL_CDN_DOMAIN}" \
                --host-header "${WL_CDN_HOST_HEADER:-$WL_CDN_DOMAIN}" \
                --origin-host "${MAIN_DOMAIN:-}" \
                --sc-max-post "${WL_SC_MAX_POST_BYTES:-500000}" \
                --download-domain "${WL_DOWNLOAD_DOMAIN:-}" \
                --download-path "${WL_DOWNLOAD_PATH:-}" >/dev/null 2>&1 || true
        fi
    fi
    whitelist_write_realip_config
    if [[ "${WL_CDN_ENABLED:-false}" == "true" ]]; then
        whitelist_cdn_guide "all" "--quiet" || true
    fi
}

_wiz_reconf_fw_panel() {
    configure_firewall
    firewall_allow_panel_ip "$WIZ_REMOTE_PANEL_IP" "${NODE_PORT:-2222}"
}

_wiz_reconf_apply_redirs() {
    local item rp ru rc
    for item in "${WIZ_REDIR_DELS[@]}"; do
        nginx_redirect_del "$item"
    done
    for item in "${WIZ_REDIR_ADDS[@]}"; do
        rp="${item%%|*}"
        local rest="${item#*|}"
        ru="${rest%%|*}"
        rc="${rest##*|}"
        nginx_redirect_add "$rp" "$ru" "$rc"
    done
}

_wiz_reconf_apply_cascade() {
    local t
    for t in "${WIZ_CASCADE_REMOVE[@]}"; do
        cascade_remove_upstream "$t"
    done
    for t in "${WIZ_CASCADE_TOKENS[@]}"; do
        cascade_add_upstream --token "$t"
    done
    [[ -n "$WIZ_CASCADE_STRATEGY" ]] && cascade_set_strategy "$WIZ_CASCADE_STRATEGY"
    cascade_apply
    cascade_test || true
}

_wiz_reconf_finish() {
    save_config
    write_credentials_summary
    cmd_doctor || log_warn "Некоторые проверки doctor вернули предупреждение."
}
