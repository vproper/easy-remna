#!/usr/bin/env bash
# ==============================================================================
# lib/i18n.sh — выбор и локализация языка CLI / мастера (Русский / English)
#               Совместимо с Bash 3.2+ (macOS) и Bash 5+ (Ubuntu/Debian)
# ==============================================================================

[[ -n "${_EASY_REMNA_I18N_LOADED:-}" ]] && return 0
_EASY_REMNA_I18N_LOADED=1

UI_LANG_EXPLICIT="${UI_LANG_EXPLICIT:-false}"

i18n_normalize_lang() {
    local raw
    raw="$(printf '%s' "${1:-}" | tr '[:upper:]' '[:lower:]' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    case "$raw" in
        1|ru|rus|russian|ru_ru|ru-ru|рус|русский) printf 'ru' ;;
        2|en|eng|english|en_us|en_gb|en-us|англ|английский) printf 'en' ;;
        *) return 1 ;;
    esac
}

# Инициализация языка из переменных окружения (если заданы до запуска)
i18n_init_from_env() {
    local env_lang="${EASY_REMNA_LANG:-${UI_LANG:-}}"
    if [[ -n "$env_lang" ]]; then
        local norm=""
        if norm="$(i18n_normalize_lang "$env_lang" 2>/dev/null)"; then
            UI_LANG="$norm"
            UI_LANG_EXPLICIT="true"
            export UI_LANG
        fi
    fi
}

is_en() {
    [[ "${UI_LANG:-ru}" == "en" ]]
}

# Возвращает строку на активном языке: msg "Русский" "English"
msg() {
    if is_en; then
        printf '%s' "$2"
    else
        printf '%s' "$1"
    fi
}

# Интерактивный выбор языка (Русский / English)
i18n_select_lang() {
    local current="${UI_LANG:-ru}"
    local def_num="1"
    [[ "$current" == "en" ]] && def_num="2"

    printf '\n'
    printf '  %bLanguage / Язык интерфейса:%b\n' "${C_BOLD:-}" "${C_RESET:-}"
    printf '    1) Русский (ru)%s\n' "$([[ "$def_num" == "1" ]] && echo ' [по умолчанию / default]' || echo '')"
    printf '    2) English (en)%s\n' "$([[ "$def_num" == "2" ]] && echo ' [default / по умолчанию]' || echo '')"
    local ans="" norm=""
    while true; do
        printf '  Choice / Выбор [%s]: ' "$def_num"
        read -r ans || true
        [[ -z "$ans" ]] && ans="$def_num"
        if norm="$(i18n_normalize_lang "$ans" 2>/dev/null)"; then
            UI_LANG="$norm"
            UI_LANG_EXPLICIT="true"
            export UI_LANG
            return 0
        fi
        printf '  Please enter 1 (ru) or 2 (en) / Введите 1 (ru) или 2 (en).\n'
    done
}

# Команда CLI: easy-remna lang [ru|en]
cmd_lang() {
    local arg="${1:-}"
    local had_conf="false"
    [[ -f "$EASY_REMNA_CONF" ]] && had_conf="true"

    if [[ -z "$arg" ]]; then
        [[ "$had_conf" == "true" ]] && load_config "$EASY_REMNA_CONF"
        i18n_select_lang
    else
        local norm=""
        norm="$(i18n_normalize_lang "$arg" 2>/dev/null || true)"
        [[ -n "$norm" ]] || die "$(msg \
            "Неизвестный язык: '${arg}'. Доступны: ru, en." \
            "Unknown language: '${arg}'. Supported: ru, en.")"
        UI_LANG="$norm"
        UI_LANG_EXPLICIT="true"
        export UI_LANG
    fi

    if [[ "$had_conf" == "true" && "${EUID:-$(id -u)}" -eq 0 ]]; then
        local new_lang="$UI_LANG"
        load_config "$EASY_REMNA_CONF"
        UI_LANG="$new_lang"
        export UI_LANG
        save_config
        log_ok "$(msg \
            "Язык интерфейса сохранён: Русский (ru) в ${EASY_REMNA_CONF}." \
            "Interface language saved: English (en) in ${EASY_REMNA_CONF}.")"
    elif [[ "$had_conf" == "true" ]]; then
        log_warn "$(msg \
            "Для сохранения языка в ${EASY_REMNA_CONF} запустите с sudo: sudo easy-remna lang ${UI_LANG}" \
            "Run with sudo to save language to ${EASY_REMNA_CONF}: sudo easy-remna lang ${UI_LANG}")"
    else
        log_ok "$(msg \
            "Выбран язык: Русский (ru). Запустите 'sudo easy-remna --lang ru wizard' для установки." \
            "Selected language: English (en). Run 'sudo easy-remna --lang en wizard' to install.")"
    fi
}

i18n_init_from_env
