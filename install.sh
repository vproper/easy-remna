#!/usr/bin/env bash
# ==============================================================================
# install.sh — запуск easy-remna в один клик через curl / wget
#
# Примеры:
#   curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash
#   curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- reconfigure
#   curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- install --non-interactive --config ./my.env
#   curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --update-only
#
# Переменные окружения:
#   EASY_REMNA_REPO   GitHub-репозиторий (по умолчанию: vproper/easy-remna)
#   EASY_REMNA_REF    Ветка или тег      (по умолчанию: main)
#   EASY_REMNA_DIR    Куда установить    (по умолчанию: /opt/easy-remna)
#   EASY_REMNA_LOCAL_ARCHIVE  Локальный .tar.gz (для офлайн-установки / тестов)
# ==============================================================================

set -euo pipefail

REPO="${EASY_REMNA_REPO:-vproper/easy-remna}"
REF="${EASY_REMNA_REF:-main}"
INSTALL_DIR="${EASY_REMNA_DIR:-/opt/easy-remna}"
BIN_LINK="${EASY_REMNA_BIN:-/usr/local/bin/easy-remna}"
LOCAL_ARCHIVE="${EASY_REMNA_LOCAL_ARCHIVE:-}"
UPDATE_ONLY="false"
UI_LANG="${EASY_REMNA_LANG:-${UI_LANG:-}}"

PASSTHROUGH_ARGS=()
while (( $# > 0 )); do
    case "$1" in
        --repo)         REPO="$2"; shift 2 ;;
        --ref|--branch) REF="$2"; shift 2 ;;
        --dir)          INSTALL_DIR="$2"; shift 2 ;;
        --update-only)  UPDATE_ONLY="true"; shift ;;
        --lang|-l)      UI_LANG="$2"; PASSTHROUGH_ARGS+=("--lang" "$2"); shift 2 ;;
        *)              PASSTHROUGH_ARGS+=("$1"); shift ;;
    esac
done

_is_en() {
    case "$(printf '%s' "${UI_LANG:-}" | tr '[:upper:]' '[:lower:]')" in
        en|eng|english|en_us|en_gb) return 0 ;;
        *) return 1 ;;
    esac
}
_t() { _is_en && printf '%s' "$2" || printf '%s' "$1"; }

_info() { printf '\033[0;36m[INFO]\033[0m %s\n' "$*"; }
_ok()   { printf '\033[0;32m[ OK ]\033[0m %s\n' "$*"; }
_err()  { printf '\033[0;31m[ERR ]\033[0m %s\n' "$*" >&2; }

_print_install_banner() {
    local W="" D="" G="" C="" Y="" CB="" R=""
    if [[ -t 1 ]]; then
        W='\033[1m' D='\033[2m' G='\033[0;32m' C='\033[0;36m' Y='\033[1;33m' CB='\033[1;36m' R='\033[0m'
    fi
    local title sub1 sub2 sub3
    title="$(_t "easy-remna · Установщик в 1 клик" "easy-remna · 1-Click Installer")"
    sub1="$(_t "Remnawave v3+ (XHTTP + Hysteria2, без Reality)" "Remnawave v3+ (XHTTP + Hysteria2, no Reality)")"
    sub2="$(_t "16 HTTP/3 заглушек · fail2ban · Обход БС / CDN" "16 HTTP/3 Decoys · fail2ban · Whitelist / CDN")"
    sub3="$(_t "Remmy — страж порта 443" "Remmy — Port 443 Guardian")  |  ${REPO}@${REF}"
    printf '\n'
    printf '    %b/\\___/\\%b  %b))%b    %b%s%b\n' "$W" "$R" "$G" "$R" "$CB" "$title" "$R"
    printf '   %b/%b  %b|||%b  %b\\%b %b)%b     %b──────────────────────────────────────────────%b\n' "$W" "$R" "$D" "$R" "$W" "$R" "$G" "$R" "$D" "$R"
    printf '  %b=(%b %bo%b %b.%b %bo%b %b)=%b      %b%s%b\n' "$W" "$R" "$CB" "$R" "$D" "$R" "$CB" "$R" "$W" "$R" "$W" "$sub1" "$R"
    printf '   %b\\   w   /%b  %b_%b    %b%s%b\n' "$W" "$R" "$W" "$R" "$D" "$sub2" "$R"
    printf '   %b~=%b%b(443)%b%b=~%b %b( )%b   %b%s%b\n' "$C" "$R" "$Y" "$R" "$C" "$R" "$W" "$R" "$C" "$sub3" "$R"
    printf '   %b/ |   | \\ / /%b\n' "$W" "$R"
    printf '  %b(__)___(__)_/%b\n\n' "$W" "$R"
}

_print_install_banner

if [[ "${EASY_REMNA_SKIP_ROOT_CHECK:-0}" != "1" && "${EUID:-$(id -u)}" -ne 0 ]]; then
    _err "$(_t "Требуются права root. Запустите так:" "Root privileges required. Run as:")"
    printf '  curl -fsSL https://raw.githubusercontent.com/%s/%s/install.sh | sudo bash\n' "$REPO" "$REF" >&2
    exit 1
fi

_download() {
    local url="$1" dst="$2"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 3 --max-time 90 -o "$dst" "$url"
    elif command -v wget >/dev/null 2>&1; then
        wget -qO "$dst" "$url"
    else
        if command -v apt-get >/dev/null 2>&1; then
            DEBIAN_FRONTEND=noninteractive apt-get update -qq && \
            DEBIAN_FRONTEND=noninteractive apt-get install -y -qq curl ca-certificates >/dev/null
            curl -fsSL --retry 3 --max-time 90 -o "$dst" "$url"
        else
            _err "Не найден curl или wget."
            exit 1
        fi
    fi
}

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

ARCHIVE="${TMP_DIR}/easy-remna.tar.gz"
SRC_DIR=""

if [[ -n "$LOCAL_ARCHIVE" ]]; then
    [[ -f "$LOCAL_ARCHIVE" ]] || { _err "$(_t "Локальный архив не найден:" "Local archive not found:") ${LOCAL_ARCHIVE}"; exit 1; }
    _info "$(_t "Распаковка локального архива" "Extracting local archive") ${LOCAL_ARCHIVE}..."
    cp "$LOCAL_ARCHIVE" "$ARCHIVE"
else
    _info "$(_t "Загрузка" "Downloading") easy-remna (${REPO}@${REF})..."
    # Пробуем ветку, затем тег (refs/tags) — работает и с main, и с v1.0.0
    TAR_URL_HEAD="https://github.com/${REPO}/archive/refs/heads/${REF}.tar.gz"
    TAR_URL_TAG="https://github.com/${REPO}/archive/refs/tags/${REF}.tar.gz"
    if ! _download "$TAR_URL_HEAD" "$ARCHIVE" 2>/dev/null; then
        if ! _download "$TAR_URL_TAG" "$ARCHIVE" 2>/dev/null; then
            if command -v git >/dev/null 2>&1; then
                _info "$(_t "Скачивание tarball не удалось, пробую git clone..." "Tarball download failed, trying git clone...")"
                git clone --depth 1 --branch "$REF" "https://github.com/${REPO}.git" "${TMP_DIR}/repo"
                SRC_DIR="${TMP_DIR}/repo"
            else
                _err "$(_t "Не удалось загрузить ${REPO}@${REF}. Проверьте доступ к GitHub и имя ветки/тега." "Failed to download ${REPO}@${REF}. Check GitHub access and branch/tag name.")"
                exit 1
            fi
        fi
    fi
fi

if [[ -z "$SRC_DIR" ]]; then
    if ! command -v tar >/dev/null 2>&1; then
        DEBIAN_FRONTEND=noninteractive apt-get update -qq && \
        DEBIAN_FRONTEND=noninteractive apt-get install -y -qq tar gzip >/dev/null
    fi
    mkdir -p "${TMP_DIR}/extract"
    tar -C "${TMP_DIR}/extract" -xzf "$ARCHIVE"
    # Находим каталог с easy-remna.sh (архив GitHub содержит верхний каталог repo-branch/)
    if [[ -f "${TMP_DIR}/extract/easy-remna.sh" ]]; then
        SRC_DIR="${TMP_DIR}/extract"
    else
        SRC_DIR="$(find "${TMP_DIR}/extract" -maxdepth 2 -name 'easy-remna.sh' -print -quit | xargs -r dirname 2>/dev/null || true)"
        if [[ -z "$SRC_DIR" ]]; then
            local_found="$(find "${TMP_DIR}/extract" -maxdepth 2 -name 'easy-remna.sh' | head -n 1)"
            [[ -n "$local_found" ]] && SRC_DIR="$(dirname "$local_found")"
        fi
    fi
fi

if [[ -z "$SRC_DIR" || ! -f "${SRC_DIR}/easy-remna.sh" ]]; then
    _err "В загруженном архиве не найден easy-remna.sh."
    exit 1
fi

# Обновляем /opt/easy-remna бережно (сохраняем client-templates/ и .git исключаем)
mkdir -p "$INSTALL_DIR"
if command -v rsync >/dev/null 2>&1; then
    rsync -a --delete \
        --exclude '.git' \
        --exclude '__pycache__' \
        --exclude 'client-templates' \
        "${SRC_DIR}/" "${INSTALL_DIR}/"
else
    rm -rf "${INSTALL_DIR}/lib" "${INSTALL_DIR}/tools" "${INSTALL_DIR}/examples" "${INSTALL_DIR}/tests"
    cp -a "${SRC_DIR}/." "${INSTALL_DIR}/"
    rm -rf "${INSTALL_DIR}/.git" "${INSTALL_DIR}/__pycache__"
fi

chmod +x "${INSTALL_DIR}/easy-remna.sh" "${INSTALL_DIR}/install.sh" 2>/dev/null || true
chmod +x "${INSTALL_DIR}/tools/"*.py "${INSTALL_DIR}/tests/"*.sh 2>/dev/null || true

mkdir -p "$(dirname "$BIN_LINK")"
ln -sf "${INSTALL_DIR}/easy-remna.sh" "$BIN_LINK"
_ok "$(_t \
    "easy-remna установлен в ${INSTALL_DIR} (команда: $(basename "$BIN_LINK"))." \
    "easy-remna installed to ${INSTALL_DIR} (command: $(basename "$BIN_LINK")).")"

[[ -n "${UI_LANG:-}" ]] && export EASY_REMNA_LANG="$UI_LANG"

if [[ "$UPDATE_ONLY" == "true" ]]; then
    exit 0
fi

# При запуске через "curl ... | sudo bash" stdin занят пайпом —
# переподключаем /dev/tty, чтобы интерактивный мастер и меню работали корректно!
if (( ${#PASSTHROUGH_ARGS[@]} > 0 )); then
    if [[ ! -t 0 && -r /dev/tty ]]; then
        exec "${INSTALL_DIR}/easy-remna.sh" "${PASSTHROUGH_ARGS[@]}" </dev/tty
    else
        exec "${INSTALL_DIR}/easy-remna.sh" "${PASSTHROUGH_ARGS[@]}"
    fi
else
    if [[ ! -t 0 && -r /dev/tty ]]; then
        exec "${INSTALL_DIR}/easy-remna.sh" </dev/tty
    else
        exec "${INSTALL_DIR}/easy-remna.sh"
    fi
fi
