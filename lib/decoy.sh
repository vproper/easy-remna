#!/usr/bin/env bash
# ==============================================================================
# lib/decoy.sh — установка, переключение и просмотр 8 многостраничных заглушек
# ==============================================================================

[[ -n "${_EASY_REMNA_DECOY_LOADED:-}" ]] && return 0
_EASY_REMNA_DECOY_LOADED=1

readonly DECOY_THEMES=(
    "nordic-arch"
    "alpine-roast"
    "veloce-studio"
    "helios-solar"
    "meridian-log"
    "botanica-lab"
    "kinetix-fit"
    "harbor-books"
    "terra-ceramic"
    "stratos-weather"
    "lumen-photo"
    "verve-bakery"
    "baltic-bike"
    "solis-vinyl"
    "fjord-hotel"
    "forma-wood"
)

decoy_list_themes() {
    python3 "${SCRIPT_DIR}/tools/generate_decoys.py" --list
}

decoy_resolve_theme() {
    local requested="${1:-nordic-arch}"
    if [[ "$requested" == "random" ]]; then
        local idx=$(( RANDOM % ${#DECOY_THEMES[@]} ))
        printf '%s' "${DECOY_THEMES[$idx]}"
        return 0
    fi
    local t
    for t in "${DECOY_THEMES[@]}"; do
        if [[ "$t" == "$requested" ]]; then
            printf '%s' "$t"
            return 0
        fi
    done
    die "Неизвестная тема заглушки: '${requested}'. Доступны: ${DECOY_THEMES[*]} или random."
}

deploy_decoy_site() {
    local theme="${1:-${DECOY_THEME:-nordic-arch}}"
    local domain="${2:-${MAIN_DOMAIN:-example.com}}"
    local lang="${3:-${DECOY_LANG:-en}}"
    local out_dir="${4:-${DECOY_WEB_ROOT}}"

    theme="$(decoy_resolve_theme "$theme")"
    DECOY_THEME="$theme"
    DECOY_LANG="$lang"

    log_step "Генерация многостраничного сайта-заглушки: '${theme}' (язык: ${lang}, домен: ${domain})"

    local tmp_dir
    tmp_dir="$(mktemp -d)"
    python3 "${SCRIPT_DIR}/tools/generate_decoys.py" \
        --theme "$theme" \
        --domain "$domain" \
        --lang "$lang" \
        --output "$tmp_dir"

    mkdir -p "$out_dir"
    rsync -a --delete "${tmp_dir}/" "${out_dir}/"
    rm -rf "$tmp_dir"

    # Права на чтение для nginx/www-data и remnanode (если используется file masquerade)
    chmod -R a+rX "$out_dir"
    local nginx_user="www-data"
    id -u nginx >/dev/null 2>&1 && nginx_user="nginx"
    chown -R "${nginx_user}:${nginx_user}" "$out_dir" 2>/dev/null || true

    local page_count
    page_count="$(find "$out_dir" -maxdepth 1 -name '*.html' | wc -l | tr -d ' ')"
    log_ok "Сайт-заглушка '${theme}' развёрнут в ${out_dir} (${page_count} HTML-страниц + CSS/JS/SVG/sitemap/robots)."
}

decoy_switch() {
    local theme="${1:-}"
    local lang="${2:-}"
    load_config
    if [[ -z "$theme" ]]; then
        decoy_list_themes
        read -r -p "Выберите ID темы (или random) [${DECOY_THEME:-nordic-arch}]: " theme
        theme="${theme:-${DECOY_THEME:-nordic-arch}}"
    fi
    if [[ -z "$lang" ]]; then
        lang="${DECOY_LANG:-en}"
    fi
    deploy_decoy_site "$theme" "${MAIN_DOMAIN:-example.com}" "$lang" "$DECOY_WEB_ROOT"
    save_config
    if systemctl is-active --quiet nginx; then
        systemctl reload nginx || true
    fi
    log_ok "Тема переключена на '${DECOY_THEME}' (HTTPS + HTTP/3 отдают новый сайт мгновенно)."
}
