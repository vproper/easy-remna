#!/usr/bin/env bash
# ==============================================================================
# lib/common.sh — общие утилиты, логирование, проверка ОС, загрузка конфига
# ==============================================================================

[[ -n "${_EASY_REMNA_COMMON_LOADED:-}" ]] && return 0
_EASY_REMNA_COMMON_LOADED=1

readonly EASY_REMNA_VERSION="1.0.0"
readonly EASY_REMNA_HOME="/opt/easy-remna"
readonly EASY_REMNA_ETC="/etc/easy-remna"
readonly EASY_REMNA_CONF="${EASY_REMNA_ETC}/config.env"
readonly EASY_REMNA_CREDS="${EASY_REMNA_ETC}/credentials.txt"
readonly EASY_REMNA_LOG="/var/log/easy-remna.log"
readonly REMNA_PANEL_DIR="/opt/remnawave"
readonly REMNA_SUB_DIR="/opt/remnawave/subscription"
readonly REMNA_NODE_DIR="/opt/remnanode"
readonly REMNA_GEO_DIR="/opt/remnanode/geodata"
readonly DECOY_WEB_ROOT="/var/www/decoy"
readonly ACME_WEB_ROOT="/var/www/certbot"
readonly XHTTP_SOCK_DIR="/dev/shm/remnawave"
readonly XHTTP_SOCK_PATH="${XHTTP_SOCK_DIR}/xhttp.sock"
readonly XHTTP_CDN_SOCK_PATH="${XHTTP_SOCK_DIR}/xhttp-cdn.sock"
readonly DECOY_INTERNAL_PORT="8088"

# Палитра (отключается если не TTY)
if [[ -t 1 ]]; then
    C_RESET='\033[0m'
    C_BOLD='\033[1m'
    C_DIM='\033[2m'
    C_RED='\033[0;31m'
    C_GREEN='\033[0;32m'
    C_YELLOW='\033[1;33m'
    C_BLUE='\033[0;34m'
    C_CYAN='\033[0;36m'
    C_MAGENTA='\033[0;35m'
else
    C_RESET='' C_BOLD='' C_DIM='' C_RED='' C_GREEN='' C_YELLOW='' C_BLUE='' C_CYAN='' C_MAGENTA=''
fi

_log_write() {
    local level="$1"
    shift
    local msg="$*"
    local ts
    ts="$(date '+%Y-%m-%d %H:%M:%S')"
    if [[ -w "$(dirname "$EASY_REMNA_LOG")" ]] || [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
        mkdir -p "$(dirname "$EASY_REMNA_LOG")" 2>/dev/null || true
        printf '[%s] [%s] %s\n' "$ts" "$level" "$msg" >> "$EASY_REMNA_LOG" 2>/dev/null || true
    fi
}

log_info()    { _log_write INFO    "$*"; printf '%b[INFO]%b %s\n'    "$C_CYAN"   "$C_RESET" "$*"; }
log_ok()      { _log_write OK      "$*"; printf '%b[ OK ]%b %s\n'    "$C_GREEN"  "$C_RESET" "$*"; }
log_warn()    { _log_write WARN    "$*"; printf '%b[WARN]%b %s\n'    "$C_YELLOW" "$C_RESET" "$*" >&2; }
log_err()     { _log_write ERROR   "$*"; printf '%b[ERR ]%b %s\n'    "$C_RED"    "$C_RESET" "$*" >&2; }
log_step()    { _log_write STEP    "$*"; printf '\n%b==> %s%b\n'      "${C_BOLD}${C_BLUE}" "$*" "$C_RESET"; }

die() {
    log_err "$*"
    exit 1
}

require_root() {
    if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
        if [[ "${UI_LANG:-ru}" == "en" ]]; then
            die "Please run as root (e.g.: sudo bash $0 ...)."
        else
            die "Запустите скрипт от root (например: sudo bash $0 ...)."
        fi
    fi
}

check_os() {
    if [[ ! -r /etc/os-release ]]; then
        die "Не удалось определить ОС (/etc/os-release отсутствует)."
    fi
    # shellcheck disable=SC1091
    source /etc/os-release
    OS_ID="${ID:-unknown}"
    OS_VERSION_ID="${VERSION_ID:-0}"
    OS_CODENAME="${VERSION_CODENAME:-}"
    case "$OS_ID" in
        ubuntu)
            local major="${OS_VERSION_ID%%.*}"
            if (( major < 22 )); then
                die "Требуется Ubuntu 22.04 или новее (обнаружена ${OS_VERSION_ID})."
            fi
            ;;
        debian)
            local major="${OS_VERSION_ID%%.*}"
            if (( major < 12 )); then
                die "Требуется Debian 12 (Bookworm) или новее (обнаружена ${OS_VERSION_ID})."
            fi
            ;;
        *)
            log_warn "ОС ${OS_ID} ${OS_VERSION_ID} официально не тестировалась. Рекомендуется Debian 12/13 или Ubuntu 22.04/24.04."
            ;;
    esac
    ARCH="$(dpkg --print-architecture 2>/dev/null || uname -m)"
    export OS_ID OS_VERSION_ID OS_CODENAME ARCH
}

gen_hex() {
    local bytes="${1:-32}"
    openssl rand -hex "$bytes"
}

gen_alnum() {
    local len="${1:-24}"
    python3 -c "import secrets, string; a=string.ascii_letters+string.digits; print(''.join(secrets.choice(a) for _ in range(${len})))"
}

gen_lower_alnum() {
    local len="${1:-12}"
    python3 -c "import secrets, string; a=string.ascii_lowercase+string.digits; print(''.join(secrets.choice(a) for _ in range(${len})))"
}

# Стойкий пароль (>=28 симв., гарантированно upper + lower + digit + спецсимвол, без $ и кавычек)
gen_strong_password() {
    local len="${1:-28}"
    python3 - "$len" <<'PYEOF'
import secrets, string, sys
n = max(24, int(sys.argv[1]))
lo = string.ascii_lowercase
up = string.ascii_uppercase
dg = string.digits
sp = "@!%*?_-+"
pool = lo + up + dg + sp
chars = (
    [secrets.choice(lo) for _ in range(3)]
    + [secrets.choice(up) for _ in range(3)]
    + [secrets.choice(dg) for _ in range(3)]
    + [secrets.choice(sp) for _ in range(2)]
    + [secrets.choice(pool) for _ in range(n - 11)]
)
secrets.SystemRandom().shuffle(chars)
print("".join(chars))
PYEOF
}

# Случайный логин (начинается с буквы, только lowercase + цифры, совместим со всеми DTO)
gen_random_username() {
    local len="${1:-14}"
    python3 - "$len" <<'PYEOF'
import secrets, string, sys
n = max(8, int(sys.argv[1]))
first = secrets.choice(string.ascii_lowercase)
rest = "".join(secrets.choice(string.ascii_lowercase + string.digits) for _ in range(n - 1))
print(first + rest)
PYEOF
}

# Нейтральный случайный поддомен (без слов 'panel'/'sub'/'vpn', безопасен для CT-логов LE)
gen_random_subdomain() {
    local base_domain="$1"
    python3 - "$base_domain" <<'PYEOF'
import secrets, string, sys
prefixes = [
    "cdn", "edge", "static", "media", "assets", "app", "cloud",
    "hub", "sync", "files", "core", "origin", "cache", "pub",
    "dl", "fs", "srv", "img", "web", "node", "dist", "eu",
]
p = secrets.choice(prefixes)
suffix = "".join(secrets.choice(string.ascii_lowercase + string.digits) for _ in range(8))
print(f"{p}-{suffix}.{sys.argv[1]}")
PYEOF
}

# Случайный сегмент пути (для SUB_PREFIX, редиректов, logout)
gen_random_path_segment() {
    local len="${1:-12}"
    python3 - "$len" <<'PYEOF'
import secrets, string, sys
n = max(8, int(sys.argv[1]))
first = secrets.choice(string.ascii_lowercase)
rest = "".join(secrets.choice(string.ascii_lowercase + string.digits) for _ in range(n - 1))
print(first + rest)
PYEOF
}

# Nginx-безопасное имя cookie или query-параметра (^[a-z][a-z0-9]{9}$)
gen_random_ident() {
    local prefix="${1:-c}"
    local len="${2:-10}"
    python3 - "$prefix" "$len" <<'PYEOF'
import secrets, string, sys
pref = sys.argv[1][0].lower()
n = max(6, int(sys.argv[2])) - 1
print(pref + "".join(secrets.choice(string.ascii_lowercase + string.digits) for _ in range(n)))
PYEOF
}

gen_random_port() {
    local pmin="${1:-18000}"
    local pmax="${2:-58999}"
    python3 -c "import secrets; print(${pmin} + secrets.randbelow(${pmax} - ${pmin} + 1))"
}

gen_slug_path() {
    local prefix="${1:-}"
    python3 - "$prefix" <<'PYEOF'
import secrets, sys
prefixes = ["assets", "static", "media", "content", "files", "dist", "chunks", "data", "feed", "sync", "bundles", "v2"]
p = sys.argv[1] or secrets.choice(prefixes)
print(f"/{p}/{secrets.token_hex(4)}-{secrets.token_hex(6)}")
PYEOF
}

is_valid_domain() {
    local d="$1"
    [[ "$d" =~ ^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,63}$ ]]
}

is_ru_tld() {
    local d
    d="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
    [[ "$d" =~ \.(ru|su|xn--p1ai|xn--p1acf|xn--80adxhks|xn--80asehdb|xn--80aswg|xn--c1avg)$ ]]
}

is_valid_port() {
    local p="$1"
    [[ "$p" =~ ^[0-9]+$ ]] && (( p >= 1 && p <= 65535 ))
}

detect_public_ip() {
    local ip=""
    for svc in "https://api.ipify.org" "https://ifconfig.me/ip" "https://icanhazip.com"; do
        ip="$(curl -4fsS --max-time 4 "$svc" 2>/dev/null | tr -d '[:space:]')" || true
        if [[ "$ip" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
            printf '%s' "$ip"
            return 0
        fi
    done
    ip="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") {print $(i+1); exit}}')" || true
    printf '%s' "$ip"
}

detect_country_code() {
    local cc=""
    cc="$(curl -4fsS --max-time 4 "https://ipinfo.io/country" 2>/dev/null | tr -d '[:space:]' | tr '[:lower:]' '[:upper:]')" || true
    if [[ "$cc" =~ ^[A-Z]{2}$ ]]; then
        printf '%s' "$cc"
    else
        printf 'DE'
    fi
}

check_domain_dns() {
    local domain="$1"
    local expected_ip="$2"
    local resolved=""
    resolved="$(getent ahostsv4 "$domain" 2>/dev/null | awk '{print $1}' | sort -u | tr '\n' ' ')" || true
    if [[ -z "$resolved" ]]; then
        log_warn "Домен ${domain} пока не резолвится в IPv4. Убедитесь, что A-запись указывает на ${expected_ip}."
        return 1
    fi
    if [[ -n "$expected_ip" ]] && ! grep -qw "$expected_ip" <<< "$resolved"; then
        log_warn "Домен ${domain} резолвится в [${resolved% }], ожидался IP сервера ${expected_ip}."
        return 1
    fi
    log_ok "DNS ${domain} -> ${expected_ip} подтверждён."
    return 0
}

prompt_val() {
    local var_name="$1"
    local prompt_text="$2"
    local default_val="${3:-}"
    local is_secret="${4:-false}"
    local current="${!var_name:-}"

    if [[ "${NON_INTERACTIVE:-false}" == "true" ]]; then
        if [[ -z "$current" ]]; then
            printf -v "$var_name" '%s' "$default_val"
        fi
        return 0
    fi

    local shown_default="${current:-$default_val}"
    local input=""
    if [[ "$is_secret" == "true" ]]; then
        if [[ -n "$shown_default" ]]; then
            if [[ "${UI_LANG:-ru}" == "en" ]]; then
                read -r -s -p "${prompt_text} [set, Enter — keep]: " input
            else
                read -r -s -p "${prompt_text} [задано, Enter — оставить]: " input
            fi
        else
            if [[ "${UI_LANG:-ru}" == "en" ]]; then
                read -r -s -p "${prompt_text} [Enter — auto-generate]: " input
            else
                read -r -s -p "${prompt_text} [Enter — автогенерация]: " input
            fi
        fi
        printf '\n'
    else
        if [[ -n "$shown_default" ]]; then
            read -r -p "${prompt_text} [${shown_default}]: " input
        else
            read -r -p "${prompt_text}: " input
        fi
    fi

    if [[ -n "$input" ]]; then
        printf -v "$var_name" '%s' "$input"
    else
        printf -v "$var_name" '%s' "$shown_default"
    fi
}

prompt_yes_no() {
    local prompt_text="$1"
    local default_ans="${2:-y}"
    local def_low
    def_low="$(printf '%s' "$default_ans" | tr '[:upper:]' '[:lower:]')"
    if [[ "${NON_INTERACTIVE:-false}" == "true" ]]; then
        [[ "$def_low" == "y" || "$def_low" == "true" ]]
        return $?
    fi
    local hint="[Y/n]"
    [[ "$def_low" == "n" || "$def_low" == "false" ]] && hint="[y/N]"
    local ans=""
    read -r -p "${prompt_text} ${hint}: " ans
    ans="$(printf '%s' "${ans:-$default_ans}" | tr '[:upper:]' '[:lower:]')"
    [[ "$ans" =~ ^(y|yes|д|да|true|1)$ ]]
}

# Безопасное сохранение key=value в /etc/easy-remna/config.env (chmod 600)
save_config() {
    mkdir -p "$EASY_REMNA_ETC"
    chmod 700 "$EASY_REMNA_ETC"
    local tmp
    tmp="$(mktemp "${EASY_REMNA_ETC}/.config.env.XXXXXX")"
    chmod 600 "$tmp"

    local keys=(
        UI_LANG
        ROLE MAIN_DOMAIN INCLUDE_WWW PANEL_DOMAIN SUB_DOMAIN SINGLE_DOMAIN_MODE
        LE_EMAIL SSL_METHOD CF_API_TOKEN
        ADMIN_USER REMNA_API_TOKEN REMNA_API_URL REMNA_TOKEN_NAME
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
        AUTO_UPDATE_ENABLED AUTO_UPDATE_CALENDAR AUTO_UPDATE_XRAY_BINARY
        BACKUP_ENABLED BACKUP_CALENDAR BACKUP_DIR BACKUP_RETENTION_DAYS
        BACKUP_ENCRYPT_PASS TG_BOT_TOKEN TG_CHAT_ID RCLONE_REMOTE
        CONFIG_PROFILE_UUID INTERNAL_SQUAD_UUID XHTTP_INBOUND_UUID HY2_INBOUND_UUID
        CASCADE_ENABLED CASCADE_UPSTREAMS_FILE
        WL_ENABLED WL_MODE WL_ANTI_DPI WL_XPADDING_BYTES WL_SC_MAX_POST_BYTES WL_SC_MIN_INTERVAL_MS
        WL_FRAGMENT WL_FRAGMENT_LENGTH WL_FRAGMENT_INTERVAL
        WL_CDN_ENABLED WL_CDN_PROVIDER WL_CDN_DOMAIN WL_CDN_SNI WL_CDN_HOST_HEADER WL_CDN_XHTTP_PATH
        WL_CDN_REALIP_HEADER WL_TRUSTED_PROXY_CIDRS WL_CDN_FRONTS_FILE
        WL_CDN_ORIGIN_HEADER WL_CDN_ORIGIN_SECRET WL_CDN_PROXY_SUB
        WL_SUB_SEPARATE_SQUAD WL_SUB_ANTIDPI_HOST WL_BS_SQUAD_UUID
        WL_DOWNLOAD_DOMAIN WL_DOWNLOAD_PATH
        WL_HY2_SALAMANDER WL_HY2_SALAMANDER_PASS
    )

    {
        printf '# easy-remna state config (auto-managed, chmod 600)\n'
        printf '# Updated: %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
        local k val escaped
        for k in "${keys[@]}"; do
            val="${!k:-}"
            # Экранируем одинарные кавычки безопасно для bash source
            escaped="${val//\'/\'\\\'\'}"
            printf "%s='%s'\n" "$k" "$escaped"
        done
    } > "$tmp"
    mv -f "$tmp" "$EASY_REMNA_CONF"
    chmod 600 "$EASY_REMNA_CONF"
}

load_config() {
    local file="${1:-$EASY_REMNA_CONF}"
    local _forced_lang=""
    [[ "${UI_LANG_EXPLICIT:-false}" == "true" && -n "${UI_LANG:-}" ]] && _forced_lang="$UI_LANG"
    if [[ -f "$file" ]]; then
        # shellcheck disable=SC1090
        source "$file"
    fi
    if [[ -n "$_forced_lang" ]]; then
        UI_LANG="$_forced_lang"
    fi
    [[ -n "${UI_LANG:-}" ]] && export UI_LANG
}

# Установка базовых системных пакетов и Docker
install_base_packages() {
    log_step "Установка системных пакетов и зависимостей"
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq
    apt-get install -y -qq --no-install-recommends \
        ca-certificates curl gnupg lsb-release apt-transport-https \
        jq python3 openssl unzip zip tar gzip rsync \
        ufw iptables iptables-persistent fail2ban \
        certbot cron logrotate iproute2 dnsutils netcat-openbsd \
        sqlite3 > /dev/null

    if [[ "${SSL_METHOD:-http01}" == "dns-cloudflare" ]]; then
        apt-get install -y -qq python3-certbot-dns-cloudflare > /dev/null
    fi

    if ! command -v docker >/dev/null 2>&1; then
        log_info "Устанавливаю Docker и Docker Compose plugin..."
        curl -fsSL https://get.docker.com | sh
        systemctl enable --now docker
    else
        log_ok "Docker уже установлен: $(docker --version)"
    fi

    if ! docker compose version >/dev/null 2>&1; then
        log_info "Устанавливаю docker-compose-plugin..."
        apt-get install -y -qq docker-compose-plugin > /dev/null
    fi
    log_ok "Базовые пакеты готовы."
}

# Копирование проекта в /opt/easy-remna и создание symlink /usr/local/bin/easy-remna
install_self_cli() {
    local src_dir="$1"
    if [[ "$(realpath "$src_dir")" != "$(realpath -m "$EASY_REMNA_HOME")" ]]; then
        mkdir -p "$EASY_REMNA_HOME"
        rsync -a --delete --exclude '.git' --exclude '__pycache__' "${src_dir}/" "${EASY_REMNA_HOME}/"
    fi
    chmod +x "${EASY_REMNA_HOME}/easy-remna.sh"
    chmod +x "${EASY_REMNA_HOME}/tools/"*.py 2>/dev/null || true
    ln -sf "${EASY_REMNA_HOME}/easy-remna.sh" /usr/local/bin/easy-remna
    log_ok "CLI установлен: команда 'easy-remna' доступна глобально."
}

# Отправка уведомления в Telegram (если настроены TG_BOT_TOKEN и TG_CHAT_ID)
send_telegram_msg() {
    local text="$1"
    [[ -z "${TG_BOT_TOKEN:-}" || -z "${TG_CHAT_ID:-}" ]] && return 0
    curl -fsS --max-time 10 -X POST "https://api.telegram.org/bot${TG_BOT_TOKEN}/sendMessage" \
        -d "chat_id=${TG_CHAT_ID}" \
        -d "parse_mode=HTML" \
        --data-urlencode "text=${text}" >/dev/null 2>&1 || true
}

# Проверка наличия всех нужных доменов (уникальный список)
get_unique_domains() {
    local list=()
    local d
    for d in "${MAIN_DOMAIN:-}" "${PANEL_DOMAIN:-}" "${SUB_DOMAIN:-}"; do
        [[ -z "$d" ]] && continue
        list+=("$d")
    done
    if [[ "${INCLUDE_WWW:-false}" == "true" && -n "${MAIN_DOMAIN:-}" ]]; then
        list+=("www.${MAIN_DOMAIN}")
    fi
    printf '%s\n' "${list[@]}" | awk '!seen[$0]++'
}
