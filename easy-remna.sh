#!/usr/bin/env bash
# ==============================================================================
# easy-remna.sh — автоматическая установка и управление Remnawave (v3+)
#
# Возможности:
#   1. Remnawave последней версии на свой домен: XHTTP + Hysteria2 (БЕЗ Reality),
#      блокировка РФ (geoip + домены) на сервере, direct на клиенте,
#      блокировка MAX и на сервере, и на клиенте (высший приоритет).
#   2. Nginx: редиректы панели и подписок, cookie-gate, gzip (для v3),
#      8 многостраничных сайтов-заглушек по HTTPS и HTTP/3 без авторизации.
#   3. fail2ban: прогрессивная схема банов от перебора (404 -> 429 -> 503),
#      ловушка сканеров, recidive (7д) и sshd (блокировка TCP + UDP).
#   4. Фаервол UFW + DOCKER-USER: закрыты все порты кроме 22/TCP, 80/TCP, 443/TCP+UDP.
#   5. Let's Encrypt (Certbot, ECDSA P-256) с автопродлением и deploy-hook.
#   6. Автообновление панели, subscription-page, remnanode, Xray-core (SHA256 + откат) и geodata.
#   7. Бэкап/восстановление (включая AES-256 и смену домена) + перенос клиентов (Remnawave, 3x-ui, Marzban).
#   8. Каскады (Entry -> [Mid] -> Exit) и failover-балансировка (leastPing / leastLoad).
# ==============================================================================

set -euo pipefail

SOURCE="${BASH_SOURCE[0]}"
while [[ -L "$SOURCE" ]]; do
    DIR="$(cd -P "$(dirname "$SOURCE")" >/dev/null 2>&1 && pwd)"
    SOURCE="$(readlink "$SOURCE")"
    [[ "$SOURCE" != /* ]] && SOURCE="${DIR}/${SOURCE}"
done
SCRIPT_DIR="$(cd -P "$(dirname "$SOURCE")" >/dev/null 2>&1 && pwd)"
export SCRIPT_DIR

# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"
# shellcheck source=lib/i18n.sh
source "${SCRIPT_DIR}/lib/i18n.sh"
# shellcheck source=lib/firewall.sh
source "${SCRIPT_DIR}/lib/firewall.sh"
# shellcheck source=lib/ssl.sh
source "${SCRIPT_DIR}/lib/ssl.sh"
# shellcheck source=lib/decoy.sh
source "${SCRIPT_DIR}/lib/decoy.sh"
# shellcheck source=lib/nginx.sh
source "${SCRIPT_DIR}/lib/nginx.sh"
# shellcheck source=lib/fail2ban.sh
source "${SCRIPT_DIR}/lib/fail2ban.sh"
# shellcheck source=lib/autoupdate.sh
source "${SCRIPT_DIR}/lib/autoupdate.sh"
# shellcheck source=lib/backup.sh
source "${SCRIPT_DIR}/lib/backup.sh"
# shellcheck source=lib/remnawave.sh
source "${SCRIPT_DIR}/lib/remnawave.sh"
# shellcheck source=lib/cascade.sh
source "${SCRIPT_DIR}/lib/cascade.sh"
# shellcheck source=lib/whitelist.sh
source "${SCRIPT_DIR}/lib/whitelist.sh"
# shellcheck source=lib/wizard.sh
source "${SCRIPT_DIR}/lib/wizard.sh"

NON_INTERACTIVE="false"
CUSTOM_CONFIG_FILE=""

print_banner() {
    local cols="${COLUMNS:-0}"
    if [[ ! "$cols" =~ ^[0-9]+$ || "$cols" -eq 0 ]]; then
        cols="$(tput cols 2>/dev/null || true)"
    fi
    [[ "$cols" =~ ^[0-9]+$ ]] || cols=80

    local b_sub1 b_sub2
    if is_en; then
        b_sub1="Remmy · Port 443 Guardian · XHTTP + Hysteria2 (no Reality)"
        b_sub2="Remnawave Auto-Installer v${EASY_REMNA_VERSION} · HTTP/3 Decoy · UFW + fail2ban"
    else
        b_sub1="Remmy · Страж порта 443 · XHTTP + Hysteria2 (без Reality)"
        b_sub2="Автоустановщик Remnawave v${EASY_REMNA_VERSION} · HTTP/3 Decoy · UFW + fail2ban"
    fi

    local W="${C_BOLD}" D="${C_DIM}" G="${C_GREEN}" C="${C_CYAN}" Y="${C_YELLOW}" R="${C_RESET}"
    local CB="${C_BOLD}${C_CYAN}"

    printf '\n'
    if (( cols >= 92 )); then
        printf '    %b/\\___/\\%b  %b))%b     %b_____     _     ____  __   __    ____   _____  __  __  _   _     _%b\n' \
            "$W" "$R" "$G" "$R" "$CB" "$R"
        printf '   %b/%b  %b|||%b  %b\\%b %b)%b     %b| ____|   / \\   / ___| \\ \\ / /   |  _ \\ | ____||  \\/  || \\ | |   / \\%b\n' \
            "$W" "$R" "$D" "$R" "$W" "$R" "$G" "$R" "$CB" "$R"
        printf '  %b=(%b %bo%b %b.%b %bo%b %b)=%b      %b|  _|    / _ \\  \\___ \\  \\ V /    | |_) ||  _|  | |\\/| ||  \\| |  / _ \\%b\n' \
            "$W" "$R" "$CB" "$R" "$D" "$R" "$CB" "$R" "$W" "$R" "$CB" "$R"
        printf '   %b\\   w   /%b  %b_%b    %b| |___  / ___ \\  ___) |  | |     |  _ < | |___ | |  | || |\\  | / ___ \\%b\n' \
            "$W" "$R" "$W" "$R" "$CB" "$R"
        printf '   %b~=%b%b(443)%b%b=~%b %b( )%b   %b|_____|/_/   \\_\\|____/   |_|     |_| \\_\\|_____||_|  |_||_| \\_|/_/   \\_\\%b\n' \
            "$C" "$R" "$Y" "$R" "$C" "$R" "$W" "$R" "$CB" "$R"
        printf '   %b/ |   | \\ / /%b    %b%s%b\n' \
            "$W" "$R" "$C" "$b_sub1" "$R"
        printf '  %b(__)___(__)_/%b     %b%s%b\n\n' \
            "$W" "$R" "$D" "$b_sub2" "$R"
    else
        printf '%b' "$CB"
        cat <<'EOF'
  _____     _     ____  __   __    ____   _____  __  __  _   _     _
 | ____|   / \   / ___| \ \ / /   |  _ \ | ____||  \/  || \ | |   / \
 |  _|    / _ \  \___ \  \ V /    | |_) ||  _|  | |\/| ||  \| |  / _ \
 | |___  / ___ \  ___) |  | |     |  _ < | |___ | |  | || |\  | / ___ \
 |_____|/_/   \_\|____/   |_|     |_| \_\|_____||_|  |_||_| \_|/_/   \_\
EOF
        printf '%b' "$R"
        printf '    %b/\\___/\\%b  %b))%b\n' "$W" "$R" "$G" "$R"
        if is_en; then
            printf '   %b/%b  %b|||%b  %b\\%b %b)%b     %bRemmy · Port 443 Guardian%b\n' "$W" "$R" "$D" "$R" "$W" "$R" "$G" "$R" "$C" "$R"
            printf '  %b=(%b %bo%b %b.%b %bo%b %b)=%b      %bRemnawave Auto-Installer v%s%b\n' "$W" "$R" "$CB" "$R" "$D" "$R" "$CB" "$R" "$W" "$R" "$W" "$EASY_REMNA_VERSION" "$R"
            printf '   %b\\   w   /%b  %b_%b    %bXHTTP + Hysteria2 (no Reality)%b\n' "$W" "$R" "$W" "$R" "$D" "$R"
            printf '   %b~=%b%b(443)%b%b=~%b %b( )%b   %bHTTP/3 Decoy · UFW + fail2ban%b\n' "$C" "$R" "$Y" "$R" "$C" "$R" "$W" "$R" "$D" "$R"
        else
            printf '   %b/%b  %b|||%b  %b\\%b %b)%b     %bRemmy · Страж порта 443%b\n' "$W" "$R" "$D" "$R" "$W" "$R" "$G" "$R" "$C" "$R"
            printf '  %b=(%b %bo%b %b.%b %bo%b %b)=%b      %bАвтоустановщик Remnawave v%s%b\n' "$W" "$R" "$CB" "$R" "$D" "$R" "$CB" "$R" "$W" "$R" "$W" "$EASY_REMNA_VERSION" "$R"
            printf '   %b\\   w   /%b  %b_%b    %bXHTTP + Hysteria2 (без Reality)%b\n' "$W" "$R" "$W" "$R" "$D" "$R"
            printf '   %b~=%b%b(443)%b%b=~%b %b( )%b   %bHTTP/3 Decoy · UFW + fail2ban%b\n' "$C" "$R" "$Y" "$R" "$C" "$R" "$W" "$R" "$D" "$R"
        fi
        printf '   %b/ |   | \\ / /%b\n' "$W" "$R"
        printf '  %b(__)___(__)_/%b\n\n' "$W" "$R"
    fi
}

usage() {
    if is_en; then
        cat <<EOF
Usage:
  easy-remna [--lang ru|en]                  Clean server → wizard; installed → reconfigure / menu
  easy-remna lang [ru|en]                    Switch CLI language (Russian / English)
  easy-remna wizard [--save-only <file.env>] Step-by-step initial setup wizard
  easy-remna reconfigure [--save-only <f>]   Interactive reconfiguration (keeps DB & secrets)
  easy-remna install [options]               Install via CLI or pre-built .env file
      --non-interactive                      Unattended installation (no prompts)
      --config <file.env>                    Load variables from .env file
      --role <single|panel|exit|entry|mid>   Server role
      --domain <example.com>                 Primary domain

  easy-remna decoy list                      List 16 decoy themes + procedural mode
  easy-remna decoy switch [theme] [en|ru]    Switch decoy website (procedural / random / ID)
  easy-remna decoy reroll [en|ru]            Generate a brand-new unique procedural website

  easy-remna nginx reload                    Regenerate and reload Nginx
  easy-remna nginx redirect-add </p> <url> [301|302]
  easy-remna nginx redirect-del </p>
  easy-remna nginx redirect-list

  easy-remna ssl status                      Let's Encrypt certificates status
  easy-remna ssl issue                       Issue/expand ECDSA P-256 SAN certificate
  easy-remna ssl renew [--dry-run]           Test/renew certificates

  easy-remna fail2ban status                 Status of 404/429/503/probe/recidive/sshd jails
  easy-remna fail2ban unban <ip>             Unban an IP address
  easy-remna fail2ban whitelist <ip>         Add IP/CIDR to ignoreip
  easy-remna fail2ban apply                  Reapply fail2ban configuration

  easy-remna firewall status                 UFW and DOCKER-USER status
  easy-remna firewall apply                  Enforce strict policy (22/tcp, 80/tcp, 443/tcp+udp)
  easy-remna firewall allow-panel <ip> [port] Allow NODE_PORT strictly from panel IP

  easy-remna update [--run-now]              Update panel, node, Xray-core, geodata & CDN IPs
  easy-remna update --xray-only              Update Xray-core binary only (SHA256 + rollback)
  easy-remna update --geo-only               Update RU geodata files only
  easy-remna update --enable|--disable       Enable/disable auto-update systemd timer

  easy-remna backup create [dir]             Create full backup (DB + configs + SSL)
  easy-remna backup list                     List local backups
  easy-remna backup restore <archive> [--domain <new.com>] [--no-certs] [--password <pw>] [--yes]

  easy-remna migrate export <out.json|csv>   Export users from local Remnawave panel
  easy-remna migrate import <in.json> [--on-conflict skip|update|rename] [--dry-run]
  easy-remna migrate sync --source-url <url> --source-token <tok> [--dry-run]
  easy-remna migrate from-3xui <x-ui.db|export.json> [--to-json <out.json>] [--dry-run]
  easy-remna migrate from-marzban [export.json] [--marzban-url <url> --marzban-user <u> --marzban-pass <p>] [--dry-run]

  easy-remna cascade export-token [xhttp|hysteria2] [name] [--cdn]
  easy-remna cascade add [--token er-exit://...] [--protocol xhttp|hysteria2 ...] [--via <tag>]
  easy-remna cascade remove <tag>
  easy-remna cascade strategy <leastPing|leastLoad|random|roundRobin>
  easy-remna cascade list
  easy-remna cascade apply                   Apply cascade Xray config profile
  easy-remna cascade test                    Test connectivity to Exit nodes

  easy-remna whitelist check                 Assess whitelist bypass options on this VPS (ASN/country)
  easy-remna whitelist cdn-providers         List 9 CDN presets (VK, Yandex, EdgeCenter, Selectel, Gcore, CF, Fastly, CloudFront, custom)
  easy-remna whitelist enable [--mode anti-dpi|cdn|single-cdn|ru-bridge] [--cdn-provider <id>] [--cdn-domain <d>] [--remark <name>] [--separate-squad|--all-users] [--origin-secret] [--proxy-sub] [--with-antidpi-conn] [--download-domain <d>] [--fragment] [--salamander]
  easy-remna whitelist cdn-add --provider <id> --domain <cdn-dom> [--remark <name>] [--sni <sni>] [--download-domain <d>] [--separate-squad|--all-users] [--origin-secret] [--proxy-sub]
  easy-remna whitelist cdn-remove <tag|dom>  Remove CDN front and its subscription connection
  easy-remna whitelist cdn-list              List configured CDN fronts (multi-CDN on one VPS)
  easy-remna whitelist sub-preview           Show separate subscription connections + vless:// templates
  easy-remna whitelist cdn-guide [id|all]    Step-by-step CDN dashboard guide (Origin, TTL=0, headers)
  easy-remna whitelist cdn-test              Verify HTTPS & Cache-Control: no-store via each CDN
  easy-remna whitelist update-cdn-ips [id]   Refresh trusted CIDRs for active CDNs (alias: update-cf-ips)
  easy-remna whitelist disable               Disable whitelist bypass & clean up bypass hosts
  easy-remna whitelist status                Show active whitelist bypass parameters

  easy-remna rotate-secrets                  Rotate panel cookie-gate / secret / short redirects
  easy-remna status                          Services and configuration summary
  easy-remna doctor                          Self-diagnostics (ports, HTTP/3, no Reality, MAX/RU)
  easy-remna uninstall                       Full uninstall (with confirmation)

Global option: -l, --lang <ru|en>   (or env EASY_REMNA_LANG=en / UI_LANG=en)
EOF
        return 0
    fi
    cat <<EOF
Использование:
  easy-remna [--lang ru|en]                  Чистый сервер → мастер; установлен → донастройка / меню
  easy-remna lang [ru|en]                    Сменить язык интерфейса (Русский / English)
  easy-remna wizard [--save-only <file.env>] Пошаговый мастер первичной установки
  easy-remna reconfigure [--save-only <f>]   Интерактивная донастройка (без сброса БД и секретов)
  easy-remna install [опции]                 Установка (CLI / по готовому .env файлу)
      --non-interactive                      Установка без вопросов
      --config <file.env>                    Загрузить параметры из .env файла
      --role <single|panel|exit|entry|mid>   Роль сервера
      --domain <example.com>                 Основной домен

  easy-remna decoy list                      Список 16 заглушек + процедурный режим
  easy-remna decoy switch [theme] [en|ru]    Сменить сайт-заглушку (procedural / random / ID)
  easy-remna decoy reroll [en|ru]            Сгенерировать новый уникальный процедурный сайт

  easy-remna nginx reload                    Перегенерировать и перезагрузить Nginx
  easy-remna nginx redirect-add </p> <url> [301|302]
  easy-remna nginx redirect-del </p>
  easy-remna nginx redirect-list

  easy-remna ssl status                      Статус сертификатов Let's Encrypt
  easy-remna ssl issue                       Выпустить/обновить SAN-сертификат
  easy-remna ssl renew [--dry-run]           Проверить/продлить сертификаты

  easy-remna fail2ban status                 Статус джейлов 404/429/503/probe/recidive/sshd
  easy-remna fail2ban unban <ip>             Разбанить IP
  easy-remna fail2ban whitelist <ip>         Добавить IP в ignoreip
  easy-remna fail2ban apply                  Переприменить конфиг fail2ban

  easy-remna firewall status                 Статус UFW и DOCKER-USER
  easy-remna firewall apply                  Применить политику (22/tcp, 80/tcp, 443/tcp+udp)
  easy-remna firewall allow-panel <ip> [port] Открыть NODE_PORT строго с IP панели

  easy-remna update [--run-now]              Обновить панель, ноду, Xray-core и geodata
  easy-remna update --xray-only              Обновить только бинарник Xray-core
  easy-remna update --geo-only               Обновить только RU geodata
  easy-remna update --enable|--disable       Вкл/выкл systemd таймер автообновления

  easy-remna backup create [dir]             Создать полный бэкап (БД + конфиги + SSL)
  easy-remna backup list                     Список локальных бэкапов
  easy-remna backup restore <archive> [--domain <new.com>] [--no-certs]

  easy-remna migrate export <out.json|csv>   Экспорт клиентов из локальной панели
  easy-remna migrate import <in.json> [--on-conflict skip|update|rename] [--dry-run]
  easy-remna migrate sync --source-url <url> --source-token <tok> [--dry-run]
  easy-remna migrate from-3xui <x-ui.db|export.json> [--to-json <out.json>] [--dry-run]
  easy-remna migrate from-marzban <export.json> [--to-json <out.json>] [--dry-run]

  easy-remna cascade export-token [xhttp|hysteria2] [name]
  easy-remna cascade add [--token er-exit://...] [--protocol xhttp|hysteria2 ...]
  easy-remna cascade remove <tag>
  easy-remna cascade strategy <leastPing|leastLoad|random|roundRobin>
  easy-remna cascade list
  easy-remna cascade apply                   Применить Xray-профиль каскада
  easy-remna cascade test                    Проверить доступность Exit-узлов

  easy-remna whitelist check                 Оценить применимость обхода БС на этом сервере (ASN/страна)
  easy-remna whitelist cdn-providers         Список 9 пресетов CDN (VK Cloud, Yandex, EdgeCenter, Selectel, Gcore, CF, Fastly, CloudFront, custom)
  easy-remna whitelist enable [--mode anti-dpi|cdn|single-cdn|ru-bridge] [--cdn-provider <id>] [--cdn-domain <d>] [--remark <name>] [--separate-squad|--all-users] [--origin-secret] [--proxy-sub] [--with-antidpi-conn] [--download-domain <d>] [--fragment] [--salamander]
  easy-remna whitelist cdn-add --provider <id> --domain <cdn-dom> [--remark <name>] [--sni <sni>] [--download-domain <d>] [--separate-squad|--all-users] [--origin-secret] [--proxy-sub]
  easy-remna whitelist cdn-remove <tag|dom>  Удалить CDN-фронт и его connection из подписки
  easy-remna whitelist cdn-list              Список настроенных CDN-фронтов (мульти-CDN на одном VPS)
  easy-remna whitelist sub-preview           Показать отдельные подключения (connections) в подписке + vless://
  easy-remna whitelist cdn-guide [id|all]    Пошаговая шпаргалка настройки ЛК CDN (Origin, TTL=0, заголовки)
  easy-remna whitelist cdn-test              Проверить HTTPS и Cache-Control: no-store через каждый CDN
  easy-remna whitelist update-cdn-ips [id]   Обновить доверенные CIDR всех активных CDN (алиас: update-cf-ips)
  easy-remna whitelist disable               Отключить доп. настройки обхода БС
  easy-remna whitelist status                Показать активные параметры обхода БС

  easy-remna rotate-secrets                  Перегенерировать cookie/секрет/редиректы панели и подписок
  easy-remna status                          Сводка состояния сервисов и ссылок
  easy-remna doctor                          Самодиагностика (порты, HTTP/3, без Reality, MAX/RU)
  easy-remna uninstall                       Полное удаление (с подтверждением)
EOF
}

write_credentials_summary() {
    mkdir -p "$EASY_REMNA_ETC"
    local panel_url sub_url short_panel_url short_sub_url logout_url
    local sp="${SUB_PREFIX:-}"
    sp="${sp#/}"; sp="${sp%/}"
    local pr="${PANEL_REDIRECT_PATH:-}"
    pr="${pr#/}"; pr="${pr%/}"
    local sr="${SUB_REDIRECT_PATH:-}"
    sr="${sr#/}"; sr="${sr%/}"
    local lo="${PANEL_LOGOUT_PATH:-}"
    lo="${lo#/}"; lo="${lo%/}"
    local qparam="${PANEL_SECRET_PARAM:-${PANEL_SECRET_KEY:-}}"

    if [[ "${SINGLE_DOMAIN_MODE:-false}" == "true" ]]; then
        if [[ "${PANEL_COOKIE_GATE:-true}" == "true" ]]; then
            panel_url="https://${MAIN_DOMAIN}/auth/login?${qparam}=${PANEL_SECRET_KEY}"
            short_panel_url="https://${MAIN_DOMAIN}/${pr}"
            logout_url="https://${MAIN_DOMAIN}/${lo}"
        else
            panel_url="https://${MAIN_DOMAIN}/"
            short_panel_url="$panel_url"
            logout_url="—"
        fi
        sub_url="https://${MAIN_DOMAIN}/${sp}/<shortUuid>"
        short_sub_url="$sub_url"
    else
        if [[ "${PANEL_COOKIE_GATE:-true}" == "true" ]]; then
            panel_url="https://${PANEL_DOMAIN}/auth/login?${qparam}=${PANEL_SECRET_KEY}"
            logout_url="https://${PANEL_DOMAIN}/${lo}"
        else
            panel_url="https://${PANEL_DOMAIN}/"
            logout_url="—"
        fi
        short_panel_url="${pr:+https://${MAIN_DOMAIN}/${pr}}"
        sub_url="https://${SUB_DOMAIN}${sp:+/${sp}}/<shortUuid>"
        short_sub_url="${sr:+https://${MAIN_DOMAIN}/${sr}/<shortUuid>}"
    fi

    local pg_user="—" pg_db="—" metrics_user="—"
    if [[ -f "${REMNA_PANEL_DIR}/.env" ]]; then
        pg_user="$(grep -E '^POSTGRES_USER=' "${REMNA_PANEL_DIR}/.env" | cut -d= -f2- | tr -d '"' || echo '—')"
        pg_db="$(grep -E '^POSTGRES_DB=' "${REMNA_PANEL_DIR}/.env" | cut -d= -f2- | tr -d '"' || echo '—')"
        metrics_user="$(grep -E '^METRICS_USER=' "${REMNA_PANEL_DIR}/.env" | cut -d= -f2- | tr -d '"' || echo '—')"
    fi

    local happ_link=""
    [[ -f "${CLIENT_TEMPLATES_DIR}/happ-routing-deeplink.txt" ]] && \
        happ_link="$(cat "${CLIENT_TEMPLATES_DIR}/happ-routing-deeplink.txt")"

    cat > "$EASY_REMNA_CREDS" <<EOF
================================================================================
easy-remna v${EASY_REMNA_VERSION} — сводка установки ($(date '+%Y-%m-%d %H:%M:%S %Z'))
================================================================================
Роль сервера:        ${ROLE}
Основной домен:      https://${MAIN_DOMAIN}/  (сайт-заглушка '${DECOY_THEME}', HTTPS + HTTP/3, без авторизации)
Открытые порты:      ${SSH_PORT:-22}/TCP, 80/TCP, 443/TCP, 443/UDP

--- Панель Remnawave (рандомизировано) ---
Домен панели:        ${PANEL_DOMAIN:-—}
Ссылка входа:        ${panel_url}
Короткий редирект:   ${short_panel_url:-—}
Сброс cookie-gate:   ${logout_url:-—}
Cookie-gate имя:     ${PANEL_COOKIE_NAME:-—} (параметр: ${qparam:-—})
Логин админа:        ${ADMIN_USER:-—}
Пароль админа:       ${ADMIN_PASSWORD:-(использован существующий)}
API токен (${REMNA_TOKEN_NAME:-api}): ${REMNA_API_TOKEN:-—}
PostgreSQL (user/db): ${pg_user} / ${pg_db} (пароль в ${REMNA_PANEL_DIR}/.env)
Metrics user:        ${metrics_user} (пароль в ${REMNA_PANEL_DIR}/.env)

--- Подписки (рандомизировано) ---
Домен подписок:      ${SUB_DOMAIN:-—}
Префикс пути:        ${sp:+/${sp}}
URL подписок:        ${sub_url}
Короткий редирект:   ${short_sub_url:-—}

--- Транспорты (Reality отключён!) ---
XHTTP (TCP 443):     ${ENABLE_XHTTP:-true} (path: ${XHTTP_PATH:-—}, mode: ${XHTTP_MODE:-auto})
Hysteria2 (UDP 443): ${ENABLE_HYSTERIA2:-true} (masquerade: ${HY2_MASQ_TYPE:-proxy} -> сайт-заглушка HTTP/3)
Node Port:           ${NODE_PORT:-—} (рандомизирован, закрыт UFW)

--- Обход «белых списков» / DPI ---
Статус / режим:      ${WL_ENABLED:-false} (${WL_MODE:-off})
XHTTP Anti-DPI:      ${WL_ANTI_DPI:-false} (padding: ${WL_XPADDING_BYTES:-100-1000}, maxPost: ${WL_SC_MAX_POST_BYTES:-1000000}, xmux: on)
TLS Fragment:        ${WL_FRAGMENT:-false} (${WL_FRAGMENT_LENGTH:-50-100} / ${WL_FRAGMENT_INTERVAL:-10-20}ms)
CDN packet-up путь:  $([[ "${WL_CDN_ENABLED:-false}" == "true" ]] && echo "${WL_CDN_XHTTP_PATH:-—} (${WL_CDN_DOMAIN:-$MAIN_DOMAIN}, ${WL_CDN_PROVIDER:-custom}, anti-cache no-store + gzip off)" || echo "отключён")
CDN Origin-Verify:   $([[ -n "${WL_CDN_ORIGIN_HEADER:-}" && -n "${WL_CDN_ORIGIN_SECRET:-}" ]] && echo "${WL_CDN_ORIGIN_HEADER}: ${WL_CDN_ORIGIN_SECRET}" || echo "выкл")
CDN зеркало подп.:   $([[ "${WL_CDN_ENABLED:-false}" == "true" && "${WL_CDN_PROXY_SUB:-false}" == "true" && -n "$sp" ]] && echo "https://${WL_CDN_DOMAIN:-$MAIN_DOMAIN}/${sp}/<shortUuid> (TTL=0)" || echo "выкл")
CDN шпаргалка ЛК:    $([[ "${WL_CDN_ENABLED:-false}" == "true" ]] && echo "${EASY_REMNA_ETC}/cdn-guide-*.txt (команда: easy-remna whitelist cdn-guide)" || echo "—")
Выдача в подписке:   $([[ "${WL_CDN_ENABLED:-false}" == "true" ]] && ([[ "${WL_SUB_SEPARATE_SQUAD:-false}" == "true" ]] && echo "отдельный connection в скваде 'Whitelist-Bypass' (выборочно)" || echo "отдельный connection в Default-Squad (сразу у всех)") || ([[ "${WL_MODE:-off}" == "anti-dpi" ]] && echo "отдельный connection '${NODE_COUNTRY:-DE} Обход БС · Anti-DPI'" || echo "—"))
Предпросмотр подп.:  easy-remna whitelist sub-preview  (${CLIENT_TEMPLATES_DIR}/whitelist-bs-connections.txt)
Полный гайд CDN:     ${EASY_REMNA_HOME}/docs/CDN-SETUP.md
Split download:      ${WL_DOWNLOAD_DOMAIN:-отключён}
Hy2 Salamander:      $([[ "${WL_HY2_SALAMANDER:-false}" == "true" ]] && echo "вкл (pass: ${WL_HY2_SALAMANDER_PASS:-—})" || echo "выкл (HTTP/3 заглушка активна)")
Extra JSON (клиент): ${CLIENT_TEMPLATES_DIR}/whitelist-xhttp-extra.json

--- Маршрутизация ---
Сервер:              MAX -> BLOCK | РФ (geoip + домены) -> BLOCK (BLOCK_RU=${BLOCK_RU_ON_SERVER:-true})
Клиент:              MAX -> BLOCK (правило #1!) | РФ (geoip + домены) -> DIRECT | Остальное -> PROXY
Шаблоны клиентов:    ${CLIENT_TEMPLATES_DIR}/
Happ deep-link:      ${happ_link:-(см. ${CLIENT_TEMPLATES_DIR}/happ-routing-deeplink.txt)}

--- Автоматизация ---
SSL автопродление:   certbot.timer + deploy-hook (nginx reload + remnanode restart)
Автообновление:      easy-remna-autoupdate.timer (${AUTO_UPDATE_CALENDAR:-*-*-* 04:15:00})
Автобэкапы:          easy-remna-backup.timer (${BACKUP_CALENDAR:-*-*-* 03:30:00}, ${BACKUP_DIR:-/var/backups/easy-remna})
fail2ban:            404 -> 429 -> 503 -> chain -> probe -> recidive (7д) + sshd
Ротация секретов:    sudo easy-remna rotate-secrets
================================================================================
EOF
    chmod 600 "$EASY_REMNA_CREDS"
}

cmd_rotate_secrets() {
    require_root
    load_config
    [[ -n "${MAIN_DOMAIN:-}" ]] || die "Конфигурация easy-remna не найдена. Сначала выполните install."
    log_step "Ротация стелс-адресов и секретов Nginx (cookie-gate и редиректы)"

    PANEL_COOKIE_NAME="$(gen_random_ident "s" 10)"
    PANEL_SECRET_PARAM="$(gen_random_ident "k" 10)"
    PANEL_SECRET_KEY="$(gen_alnum 28)"
    PANEL_REDIRECT_PATH="$(gen_random_path_segment 12)"
    PANEL_LOGOUT_PATH="$(gen_random_path_segment 12)"
    if [[ "${SINGLE_DOMAIN_MODE:-false}" != "true" ]]; then
        SUB_REDIRECT_PATH="$(gen_random_path_segment 12)"
    fi

    save_config
    configure_nginx
    write_credentials_summary

    log_ok "Секреты и короткие редиректы обновлены! Новые ссылки (действующие подписки клиентов НЕ затронуты):"
    if [[ "${SINGLE_DOMAIN_MODE:-false}" == "true" ]]; then
        printf '  Панель:   https://%s/auth/login?%s=%s\n' "$MAIN_DOMAIN" "$PANEL_SECRET_PARAM" "$PANEL_SECRET_KEY"
        printf '  Редирект: https://%s/%s\n' "$MAIN_DOMAIN" "$PANEL_REDIRECT_PATH"
        printf '  Выход:    https://%s/%s\n' "$MAIN_DOMAIN" "$PANEL_LOGOUT_PATH"
    else
        printf '  Панель:           https://%s/auth/login?%s=%s\n' "$PANEL_DOMAIN" "$PANEL_SECRET_PARAM" "$PANEL_SECRET_KEY"
        printf '  Редирект панели:  https://%s/%s\n' "$MAIN_DOMAIN" "$PANEL_REDIRECT_PATH"
        printf '  Выход:            https://%s/%s\n' "$PANEL_DOMAIN" "$PANEL_LOGOUT_PATH"
        printf '  Редирект подписок: https://%s/%s/<shortUuid>\n' "$MAIN_DOMAIN" "$SUB_REDIRECT_PATH"
    fi
    log_info "Обновлённая сводка сохранена в ${EASY_REMNA_CREDS}."
}

cmd_install() {
    require_root
    check_os

    local cli_role="" cli_domain=""
    while (( $# > 0 )); do
        case "$1" in
            --non-interactive) NON_INTERACTIVE="true"; shift ;;
            --config)          CUSTOM_CONFIG_FILE="$2"; shift 2 ;;
            --role)            cli_role="$2"; shift 2 ;;
            --domain)          cli_domain="$2"; shift 2 ;;
            *) die "Неизвестный флаг install: $1" ;;
        esac
    done

    # Загружаем прежний конфиг (если переустановка) и переданный --config
    load_config "$EASY_REMNA_CONF"
    if [[ -n "$CUSTOM_CONFIG_FILE" ]]; then
        [[ -f "$CUSTOM_CONFIG_FILE" ]] || die "Файл конфига не найден: ${CUSTOM_CONFIG_FILE}"
        load_config "$CUSTOM_CONFIG_FILE"
    fi
    [[ -n "$cli_role" ]] && ROLE="$cli_role"
    [[ -n "$cli_domain" ]] && MAIN_DOMAIN="$cli_domain"

    print_banner
    local pub_ip
    pub_ip="$(detect_public_ip)"
    log_info "Внешний IPv4 сервера: ${pub_ip:-не определён} | ОС: ${OS_ID} ${OS_VERSION_ID} (${ARCH})"

    # --- Сбор параметров ---
    prompt_val ROLE "Роль сервера (single / panel / exit / entry / mid)" "${ROLE:-single}"
    case "$ROLE" in
        single|panel|exit|entry|mid) ;;
        *) die "Неизвестная роль: ${ROLE}. Допустимы: single, panel, exit, entry, mid." ;;
    esac

    prompt_val MAIN_DOMAIN "Основной домен (для заглушки и VPN, например example.com)" "${MAIN_DOMAIN:-}"
    MAIN_DOMAIN="${MAIN_DOMAIN#http://}"
    MAIN_DOMAIN="${MAIN_DOMAIN#https://}"
    MAIN_DOMAIN="${MAIN_DOMAIN%%/*}"
    is_valid_domain "$MAIN_DOMAIN" || die "Некорректный домен: '${MAIN_DOMAIN}'"
    if is_ru_tld "$MAIN_DOMAIN"; then
        log_warn "ВНИМАНИЕ: домен ${MAIN_DOMAIN} находится в российской зоне (.ru/.su/.рф)! Рекомендуется использовать нероссийский домен, т.к. РФ-зона идёт в direct/block."
        if [[ "$NON_INTERACTIVE" != "true" ]]; then
            prompt_yes_no "Продолжить с доменом ${MAIN_DOMAIN}?" "n" || exit 1
        fi
    fi

    if [[ -z "${INCLUDE_WWW:-}" ]]; then
        if prompt_yes_no "Включить www.${MAIN_DOMAIN} в SSL-сертификат и Nginx?" "n"; then
            INCLUDE_WWW="true"
        else
            INCLUDE_WWW="false"
        fi
    fi

    if [[ "$ROLE" == "single" || "$ROLE" == "panel" ]]; then
        if [[ -z "${SINGLE_DOMAIN_MODE:-}" ]]; then
            if prompt_yes_no "Использовать отдельные случайные поддомены для панели и подписок? (рекомендуется)" "y"; then
                SINGLE_DOMAIN_MODE="false"
            else
                SINGLE_DOMAIN_MODE="true"
            fi
        fi
        if [[ "$SINGLE_DOMAIN_MODE" == "true" ]]; then
            PANEL_DOMAIN="$MAIN_DOMAIN"
            SUB_DOMAIN="$MAIN_DOMAIN"
        else
            local def_panel_dom def_sub_dom
            def_panel_dom="${PANEL_DOMAIN:-$(gen_random_subdomain "$MAIN_DOMAIN")}"
            def_sub_dom="${SUB_DOMAIN:-$(gen_random_subdomain "$MAIN_DOMAIN")}"
            while [[ "$def_sub_dom" == "$def_panel_dom" ]]; do
                def_sub_dom="$(gen_random_subdomain "$MAIN_DOMAIN")"
            done
            prompt_val PANEL_DOMAIN "Домен панели Remnawave (нейтральный случайный по умолчанию)" "$def_panel_dom"
            prompt_val SUB_DOMAIN   "Домен страницы подписок (нейтральный случайный по умолчанию)" "$def_sub_dom"
            is_valid_domain "$PANEL_DOMAIN" || die "Некорректный PANEL_DOMAIN: ${PANEL_DOMAIN}"
            is_valid_domain "$SUB_DOMAIN"   || die "Некорректный SUB_DOMAIN: ${SUB_DOMAIN}"
            if [[ "$NON_INTERACTIVE" != "true" && -n "$pub_ip" ]]; then
                printf '\n%bНастройте DNS A-записи (или wildcard *.%s -> %s):%b\n' "$C_YELLOW" "$MAIN_DOMAIN" "$pub_ip" "$C_RESET"
                printf '  A  %-38s -> %s\n' "$MAIN_DOMAIN" "$pub_ip"
                [[ "$INCLUDE_WWW" == "true" ]] && printf '  A  %-38s -> %s\n' "www.${MAIN_DOMAIN}" "$pub_ip"
                [[ "$PANEL_DOMAIN" != "$MAIN_DOMAIN" ]] && printf '  A  %-38s -> %s\n' "$PANEL_DOMAIN" "$pub_ip"
                [[ "$SUB_DOMAIN" != "$MAIN_DOMAIN" && "$SUB_DOMAIN" != "$PANEL_DOMAIN" ]] && printf '  A  %-38s -> %s\n' "$SUB_DOMAIN" "$pub_ip"
                printf '\n'
            fi
        fi
    else
        PANEL_DOMAIN=""
        SUB_DOMAIN=""
        SINGLE_DOMAIN_MODE="false"
    fi

    prompt_val LE_EMAIL "Email для Let's Encrypt" "${LE_EMAIL:-hostmaster-${MAIN_DOMAIN%%.*}@${MAIN_DOMAIN}}"
    prompt_val SSL_METHOD "Метод Let's Encrypt (http01 / dns-cloudflare)" "${SSL_METHOD:-http01}"
    if [[ "$SSL_METHOD" == "dns-cloudflare" ]]; then
        prompt_val CF_API_TOKEN "Cloudflare API Token (Zone:DNS:Edit)" "${CF_API_TOKEN:-}" "true"
    fi

    # DNS pre-flight проверка (с возможностью подождать и перепроверить после создания случайных поддоменов)
    if [[ "$SSL_METHOD" == "http01" && -n "$pub_ip" ]]; then
        while true; do
            local dns_ok="true" d
            while IFS= read -r d; do
                check_domain_dns "$d" "$pub_ip" || dns_ok="false"
            done < <(get_unique_domains)
            [[ "$dns_ok" == "true" || "$NON_INTERACTIVE" == "true" ]] && break
            if prompt_yes_no "Не все DNS-записи указывают на ${pub_ip}. Добавить записи и проверить DNS снова?" "y"; then
                continue
            fi
            prompt_yes_no "Продолжить выпуск SSL без подтверждения DNS?" "n" || exit 1
            break
        done
    fi

    # Параметры панели (все креды, cookie, query-параметры и пути рандомизированы по умолчанию!)
    if [[ "$ROLE" == "single" || "$ROLE" == "panel" ]]; then
        local def_admin_user="${ADMIN_USER:-$(gen_random_username 14)}"
        prompt_val ADMIN_USER "Логин администратора Remnawave (случайный по умолчанию)" "$def_admin_user"
        [[ -z "$ADMIN_USER" ]] && ADMIN_USER="$(gen_random_username 14)"
        prompt_val ADMIN_PASSWORD "Пароль администратора Remnawave (Enter = 28-симв. случайный)" "${ADMIN_PASSWORD:-}" "true"
        [[ -z "$ADMIN_PASSWORD" ]] && ADMIN_PASSWORD="$(gen_strong_password 28)"

        PANEL_COOKIE_GATE="${PANEL_COOKIE_GATE:-true}"
        if [[ "$NON_INTERACTIVE" != "true" ]]; then
            prompt_yes_no "Включить стелс cookie-gate для панели (без секретной ссылки — заглушка)?" "y" && PANEL_COOKIE_GATE="true" || PANEL_COOKIE_GATE="false"
        fi
        [[ -z "${PANEL_COOKIE_NAME:-}" ]] && PANEL_COOKIE_NAME="$(gen_random_ident "s" 10)"
        [[ "$PANEL_COOKIE_NAME" =~ ^[a-zA-Z][a-zA-Z0-9_]{5,31}$ ]] || PANEL_COOKIE_NAME="$(gen_random_ident "s" 10)"

        [[ -z "${PANEL_SECRET_PARAM:-}" ]] && PANEL_SECRET_PARAM="$(gen_random_ident "k" 10)"
        [[ "$PANEL_SECRET_PARAM" =~ ^[a-zA-Z][a-zA-Z0-9_]{5,31}$ ]] || PANEL_SECRET_PARAM="$(gen_random_ident "k" 10)"

        [[ -z "${PANEL_SECRET_KEY:-}" ]] && PANEL_SECRET_KEY="$(gen_alnum 28)"
        [[ "$PANEL_SECRET_KEY" =~ ^[a-zA-Z0-9_]{12,64}$ ]] || {
            log_warn "PANEL_SECRET_KEY содержит недопустимые для Nginx символы — перегенерирую."
            PANEL_SECRET_KEY="$(gen_alnum 28)"
        }
        [[ -z "${PANEL_REDIRECT_PATH:-}" ]] && PANEL_REDIRECT_PATH="$(gen_random_path_segment 12)"
        [[ -z "${PANEL_LOGOUT_PATH:-}" ]] && PANEL_LOGOUT_PATH="$(gen_random_path_segment 12)"
        [[ -z "${REMNA_TOKEN_NAME:-}" ]] && REMNA_TOKEN_NAME="tok-$(gen_hex 4)"

        local def_sub_prefix="${SUB_PREFIX:-$(gen_random_path_segment 12)}"
        prompt_val SUB_PREFIX "Префикс пути подписок на ${SUB_DOMAIN} ('-' = корень, Enter = случайный)" "$def_sub_prefix"
        [[ "$SUB_PREFIX" == "-" || "$SUB_PREFIX" == "none" ]] && SUB_PREFIX=""

        local def_sub_redir="${SUB_REDIRECT_PATH:-$(gen_random_path_segment 12)}"
        prompt_val SUB_REDIRECT_PATH "Алиас редиректа подписок на ${MAIN_DOMAIN} (Enter = случайный)" "$def_sub_redir"
        [[ -z "$SUB_REDIRECT_PATH" ]] && SUB_REDIRECT_PATH="$(gen_random_path_segment 12)"
    fi

    # Параметры транспортов (строго XHTTP + Hysteria2, БЕЗ Reality)
    ENABLE_XHTTP="${ENABLE_XHTTP:-true}"
    ENABLE_HYSTERIA2="${ENABLE_HYSTERIA2:-true}"
    XHTTP_MODE="${XHTTP_MODE:-auto}"
    HY2_UDP_IDLE_TIMEOUT="${HY2_UDP_IDLE_TIMEOUT:-60}"
    HY2_MASQ_TYPE="${HY2_MASQ_TYPE:-proxy}"
    if [[ "$ROLE" != "panel" ]]; then
        if [[ -z "${XHTTP_PATH:-}" ]]; then
            XHTTP_PATH="$(gen_slug_path)"
        fi
        prompt_val XHTTP_MODE "Режим XHTTP (auto / stream-one / stream-up / packet-up)" "$XHTTP_MODE"
        BLOCK_RU_ON_SERVER="${BLOCK_RU_ON_SERVER:-true}"
        BLOCK_TORRENT="${BLOCK_TORRENT:-true}"
        [[ -z "${NODE_PORT:-}" ]] && NODE_PORT="$(gen_random_port 18000 58999)"
        local auto_cc
        auto_cc="$(detect_country_code)"
        prompt_val NODE_COUNTRY "Код страны ноды (2 буквы ISO)" "${NODE_COUNTRY:-$auto_cc}"
        prompt_val NODE_NAME "Имя ноды в панели" "${NODE_NAME:-${NODE_COUNTRY^^}-${ROLE}-$(gen_lower_alnum 4)}"

        if [[ "$ROLE" == "exit" || "$ROLE" == "entry" || "$ROLE" == "mid" ]]; then
            prompt_val NODE_SECRET_KEY "SECRET_KEY ноды (из Remnawave Panel -> Nodes -> Add)" "${NODE_SECRET_KEY:-}" "true"
            [[ -n "$NODE_SECRET_KEY" ]] || die "Для роли '${ROLE}' требуется NODE_SECRET_KEY от вашей панели Remnawave."
            local remote_panel_ip=""
            prompt_val remote_panel_ip "IP-адрес сервера панели Remnawave (для точечного открытия ${NODE_PORT}/tcp, Enter — пропустить)" ""
            if [[ -n "$remote_panel_ip" ]]; then
                mkdir -p "$EASY_REMNA_ETC"
                printf '%s:%s\n' "$remote_panel_ip" "$NODE_PORT" >> "${EASY_REMNA_ETC}/allowed-panel-ips.list"
                sort -u -o "${EASY_REMNA_ETC}/allowed-panel-ips.list" "${EASY_REMNA_ETC}/allowed-panel-ips.list"
            fi
        fi

        # Обход «белых списков» / DPI (автоматическая рекомендация по роли и стране)
        if [[ -z "${WL_MODE:-}" && "$NON_INTERACTIVE" != "true" ]]; then
            local rec_wl="anti-dpi"
            if [[ "$ROLE" == "entry" || "${NODE_COUNTRY^^}" == "RU" ]]; then
                rec_wl="ru-bridge"
                log_info "Рекомендуемый режим обхода БС для входной/РФ-ноды: ru-bridge (XHTTP packet-up + padding/xmux + fragment до Exit)."
            else
                log_info "Для зарубежного сервера при жёстких IP-белых списках нужен РФ-мост (каскад) или CDN-фронт; на самом сервере применимы anti-dpi и cdn."
            fi
            if prompt_yes_no "Включить настройки обхода белых списков / DPI (режим: off / anti-dpi / cdn / ru-bridge)?" "y"; then
                prompt_val WL_MODE "Режим обхода БС (anti-dpi / cdn / ru-bridge)" "$rec_wl"
            else
                WL_MODE="off"
            fi
        fi
        WL_MODE="${WL_MODE:-off}"
        case "$WL_MODE" in
            anti-dpi)
                WL_ENABLED="true"; WL_ANTI_DPI="true"; WL_FRAGMENT="${WL_FRAGMENT:-true}"; WL_CDN_ENABLED="false"
                WL_SUB_ANTIDPI_HOST="${WL_SUB_ANTIDPI_HOST:-true}"
                ;;
            cdn|single-cdn)
                WL_MODE="cdn"
                WL_ENABLED="true"; WL_ANTI_DPI="true"; WL_FRAGMENT="${WL_FRAGMENT:-true}"; WL_CDN_ENABLED="true"
                [[ "$NON_INTERACTIVE" != "true" ]] && whitelist_print_cdn_menu
                local _prov_in="${WL_CDN_PROVIDER:-vk}"
                prompt_val _prov_in "Провайдер CDN [1-9 или vk/yandex/edgecenter/selectel/gcore/cloudflare/fastly/cloudfront/custom]" "$_prov_in"
                WL_CDN_PROVIDER="$(whitelist_resolve_cdn_provider "$_prov_in" 2>/dev/null || true)"
                [[ -n "$WL_CDN_PROVIDER" ]] || die "Неизвестный WL_CDN_PROVIDER: '${_prov_in}'."
                whitelist_apply_cdn_preset "$WL_CDN_PROVIDER" "false"
                prompt_val WL_CDN_DOMAIN "Клиентский домен CDN-фронта" "${WL_CDN_DOMAIN:-$MAIN_DOMAIN}"
                WL_CDN_DOMAIN="${WL_CDN_DOMAIN#https://}"; WL_CDN_DOMAIN="${WL_CDN_DOMAIN#http://}"; WL_CDN_DOMAIN="${WL_CDN_DOMAIN%%/*}"
                prompt_val WL_CDN_SNI "SNI CDN-фронта" "${WL_CDN_SNI:-$WL_CDN_DOMAIN}"
                WL_CDN_HOST_HEADER="${WL_CDN_HOST_HEADER:-$WL_CDN_DOMAIN}"
                WL_CDN_PROXY_SUB="${WL_CDN_PROXY_SUB:-false}"
                WL_SUB_SEPARATE_SQUAD="${WL_SUB_SEPARATE_SQUAD:-false}"
                WL_CDN_FRONTS_FILE="${WL_CDN_FRONTS_FILE:-${EASY_REMNA_ETC}/cdn-fronts.json}"
                if [[ "$WL_CDN_PROVIDER" == "custom" ]]; then
                    prompt_val WL_TRUSTED_PROXY_CIDRS "Доверенные IP/CIDR прокси/CDN (через пробел)" "${WL_TRUSTED_PROXY_CIDRS:-}"
                    WL_CDN_REALIP_HEADER="${WL_CDN_REALIP_HEADER:-X-Forwarded-For}"
                fi
                prompt_val WL_DOWNLOAD_DOMAIN "Асимметричный XHTTP downloadSettings домен (Enter — нет)" "${WL_DOWNLOAD_DOMAIN:-}"
                [[ -z "${WL_CDN_XHTTP_PATH:-}" ]] && WL_CDN_XHTTP_PATH="$(gen_slug_path)"
                ;;
            ru-bridge)
                WL_ENABLED="true"; WL_ANTI_DPI="true"; WL_FRAGMENT="${WL_FRAGMENT:-true}"
                XHTTP_MODE="packet-up"
                [[ "${WL_CDN_ENABLED:-false}" == "true" && -z "${WL_CDN_XHTTP_PATH:-}" ]] && WL_CDN_XHTTP_PATH="$(gen_slug_path)"
                ;;
            off|"")
                WL_ENABLED="false"; WL_MODE="off"; WL_ANTI_DPI="false"; WL_FRAGMENT="false"; WL_CDN_ENABLED="false"
                ;;
            *)
                die "Неизвестный WL_MODE: '${WL_MODE}' (допустимы: off, anti-dpi, cdn, ru-bridge)."
                ;;
        esac
        WL_XPADDING_BYTES="${WL_XPADDING_BYTES:-100-1000}"
        WL_SC_MAX_POST_BYTES="${WL_SC_MAX_POST_BYTES:-1000000}"
        WL_FRAGMENT_LENGTH="${WL_FRAGMENT_LENGTH:-50-100}"
        WL_FRAGMENT_INTERVAL="${WL_FRAGMENT_INTERVAL:-10-20}"
        WL_HY2_SALAMANDER="${WL_HY2_SALAMANDER:-false}"
        if [[ "$WL_HY2_SALAMANDER" == "true" && -z "${WL_HY2_SALAMANDER_PASS:-}" ]]; then
            WL_HY2_SALAMANDER_PASS="$(gen_alnum 24)"
        fi
    fi

    # Выбор сайта-заглушки (8 вариантов; по умолчанию random!)
    if [[ "$NON_INTERACTIVE" != "true" ]]; then
        printf '\n'
        decoy_list_themes
    fi
    prompt_val DECOY_THEME "Выберите тему многостраничной заглушки (Enter = random)" "${DECOY_THEME:-random}"
    DECOY_THEME="$(decoy_resolve_theme "$DECOY_THEME")"
    prompt_val DECOY_LANG "Язык сайта-заглушки (en / ru)" "${DECOY_LANG:-en}"

    # Сеть, обновления, бэкапы
    SSH_PORT="${SSH_PORT:-22}"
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

    # --- Выполнение этапов ---
    install_base_packages
    install_self_cli "$SCRIPT_DIR"
    save_config

    configure_firewall
    install_nginx_modern
    _wl_sync_primary_front
    whitelist_write_realip_config
    deploy_decoy_site "$DECOY_THEME" "$MAIN_DOMAIN" "$DECOY_LANG" "$DECOY_WEB_ROOT"
    issue_ssl_certificates
    configure_nginx
    configure_fail2ban
    if [[ "${WL_CDN_ENABLED:-false}" == "true" ]]; then
        whitelist_cdn_guide "all" "--quiet" || true
    fi

    if [[ "$ROLE" == "single" || "$ROLE" == "panel" ]]; then
        deploy_remnawave_panel
        bootstrap_remnawave_via_api
    else
        deploy_remnanode
        if [[ "$AUTO_UPDATE_XRAY_BINARY" == "true" ]]; then
            update_xray_core_binary || true
        fi
        # Генерируем эталонный Xray-профиль для этой ноды (с учётом параметров обхода БС)
        local routing_json="${EASY_REMNA_HOME}/config/routing-lists.json"
        local node_prof="${EASY_REMNA_ETC}/xray-${ROLE}-profile.json"
        local has_ext_geo="false"
        [[ -s "${REMNA_GEO_DIR}/ru-geoip.dat" && -s "${REMNA_GEO_DIR}/ru-geosite.dat" ]] && has_ext_geo="true"
        build_xray_profile_cli_args "$routing_json" "$node_prof" "$has_ext_geo" "true" "$HY2_MASQ_TYPE"
        python3 "${EASY_REMNA_HOME}/tools/remna_api.py" "${XRAY_PROFILE_ARGS[@]}"
        validate_xray_config_in_container "$node_prof" || true
        log_info "Профиль Xray для роли '${ROLE}' сохранён в ${node_prof}"
    fi

    # Повторно применяем DOCKER-USER guard уже после создания docker-сетей
    /usr/local/sbin/easy-remna-docker-fw 2>/dev/null || true

    install_autoupdate_timer
    install_backup_timer

    save_config
    write_credentials_summary

    printf '\n'
    cat "$EASY_REMNA_CREDS"
    log_ok "Готово! Полная сводка сохранена в ${EASY_REMNA_CREDS} (chmod 600)."

    if [[ "$ROLE" == "entry" || "$ROLE" == "mid" ]]; then
        printf '\n%bСледующий шаг для каскада:%b\n' "$C_YELLOW" "$C_RESET"
        printf '  1) На Exit-сервере выполните: easy-remna cascade export-token xhttp\n'
        printf '  2) На этом сервере выполните: easy-remna cascade add --token "er-exit://..." && easy-remna cascade apply\n'
    fi
}

cmd_status() {
    load_config
    print_banner
    printf '%b=== %s ===%b\n' "$C_BOLD" "$(msg 'Конфигурация' 'Configuration')" "$C_RESET"
    if is_en; then
        printf 'Role: %s | Domain: %s | Decoy: %s (%s) | Cascade: %s | UI lang: %s\n\n' \
            "${ROLE:-not installed}" "${MAIN_DOMAIN:-—}" "${DECOY_THEME:-—}" "${DECOY_LANG:-en}" "${CASCADE_ENABLED:-false}" "${UI_LANG:-ru}"
    else
        printf 'Роль: %s | Домен: %s | Заглушка: %s (%s) | Каскад: %s | Язык: %s\n\n' \
            "${ROLE:-не установлена}" "${MAIN_DOMAIN:-—}" "${DECOY_THEME:-—}" "${DECOY_LANG:-en}" "${CASCADE_ENABLED:-false}" "${UI_LANG:-ru}"
    fi

    printf '%b=== %s ===%b\n' "$C_BOLD" "$(msg 'Docker контейнеры' 'Docker containers')" "$C_RESET"
    docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Image}}' 2>/dev/null || msg "(Docker недоступен)" "(Docker unavailable)"

    printf '\n%b=== %s ===%b\n' "$C_BOLD" "$(msg 'Системные службы и таймеры' 'System services & timers')" "$C_RESET"
    local unit
    for unit in nginx fail2ban ufw certbot.timer easy-remna-autoupdate.timer easy-remna-backup.timer; do
        printf '  %-32s %s\n' "$unit" "$(systemctl is-active "$unit" 2>/dev/null || echo inactive)"
    done

    if [[ -f "$EASY_REMNA_CREDS" ]]; then
        printf '\n%s: %s\n' "$(msg 'Сводка доступа' 'Credentials summary')" "$EASY_REMNA_CREDS"
    fi
}

cmd_doctor() {
    load_config
    log_step "Самодиагностика easy-remna"
    local fails=0

    _chk() {
        local label="$1"; shift
        if "$@" >/dev/null 2>&1; then
            log_ok "$label"
        else
            log_err "$label"
            fails=$((fails + 1))
        fi
    }

    _chk "Nginx конфигурация валидна (nginx -t)" nginx -t
    _chk "Nginx активен" systemctl is-active --quiet nginx
    _chk "fail2ban активен" fail2ban-client ping
    _chk "UFW активен" bash -c "ufw status | grep -q 'Status: active'"
    _chk "Certbot таймер активен" systemctl is-active --quiet certbot.timer
    _chk "Таймер автообновления активен" systemctl is-active --quiet easy-remna-autoupdate.timer
    _chk "Таймер бэкапов активен" systemctl is-active --quiet easy-remna-backup.timer

    if [[ -n "${MAIN_DOMAIN:-}" ]]; then
        _chk "HTTPS заглушка https://${MAIN_DOMAIN}/ отвечает 200 без авторизации" \
            bash -c "test \"\$(curl -ksS --max-time 6 -o /dev/null -w '%{http_code}' 'https://${MAIN_DOMAIN}/')\" = '200'"
        _chk "Заголовок Alt-Svc h3=\":443\" присутствует" \
            bash -c "curl -ksSI --max-time 6 'https://${MAIN_DOMAIN}/' | grep -iq 'alt-svc:.*h3=\":443\"'"
        _chk "Несуществующая страница отдаёт 404 (для fail2ban)" \
            bash -c "test \"\$(curl -ksS --max-time 6 -o /dev/null -w '%{http_code}' 'https://${MAIN_DOMAIN}/definitely-missing-page-check')\" = '404'"
        if curl --help all 2>/dev/null | grep -q -- '--http3-only'; then
            _chk "HTTP/3 (QUIC UDP 443) заглушка отвечает 200 без авторизации" \
                bash -c "test \"\$(curl --http3-only -ksS --max-time 6 -o /dev/null -w '%{http_code}' 'https://${MAIN_DOMAIN}/')\" = '200'"
        else
            log_info "Локальный curl без --http3-only — проверяю наличие UDP 443 сокета..."
            _chk "Порт 443/UDP прослушивается" bash -c "ss -ulnp | grep -q ':443 '"
        fi
    fi

    # Проверка отсутствия Reality и порядка правила MAX -> BLOCK
    local prof="${EASY_REMNA_ETC}/xray-profile.json"
    if [[ -f "$prof" ]]; then
        _chk "В серверном Xray-профиле НЕТ Reality" bash -c "! grep -iq 'reality' '${prof}'"
        _chk "Первое правило Xray на сервере блокирует MAX (max.ru / oneme.ru)" \
            python3 -c "import json; d=json.load(open('${prof}')); r=d['routing']['rules'][0]; assert r['outboundTag']=='BLOCK' and 'domain:max.ru' in r['domain'] and 'domain:oneme.ru' in r['domain']"
        _chk "Облачные metadata IP (169.254.0.0/16, 100.64.0.0/10) заблокированы" \
            python3 -c "import json; d=json.load(open('${prof}')); ips=[x for r in d['routing']['rules'] if r.get('outboundTag')=='BLOCK' for x in r.get('ip',[])]; assert '169.254.0.0/16' in ips and '100.64.0.0/10' in ips"
    fi

    # Проверка лишних открытых портов (предупреждение)
    local extra_ports
    extra_ports="$(ss -tulnH | awk '{print $5}' | grep -Ev '^(127\.|\[::1\]|::1)' | awk -F: '{print $NF}' | sort -un | grep -Ev "^(${SSH_PORT:-22}|80|443|53|68|546)$" || true)"
    if [[ -n "$extra_ports" ]]; then
        log_warn "Обнаружены слушающие сокеты (защищены UFW, проверьте): $(echo "$extra_ports" | tr '\n' ' ')"
    else
        log_ok "Лишних публичных портов нет (только ${SSH_PORT:-22}, 80, 443)."
    fi

    if (( fails == 0 )); then
        log_ok "Диагностика пройдена без ошибок!"
    else
        log_warn "Найдено замечаний: ${fails}"
        return 1
    fi
}

cmd_migrate() {
    load_config
    local action="${1:-}"
    shift || true
    local local_url="${REMNA_API_URL:-http://127.0.0.1:3000}"
    local local_tok="${REMNA_API_TOKEN:-}"

    case "$action" in
        export)
            local out="${1:-}"
            [[ -n "$out" ]] || die "Использование: easy-remna migrate export <file.json|file.csv>"
            shift
            python3 "${SCRIPT_DIR}/tools/remna_migrate.py" export-remnawave \
                --url "$local_url" --token "$local_tok" --output "$out" "$@"
            ;;
        import)
            local inp="${1:-}"
            [[ -n "$inp" ]] || die "Использование: easy-remna migrate import <file.json> [--on-conflict skip|update|rename] [--dry-run]"
            shift
            python3 "${SCRIPT_DIR}/tools/remna_migrate.py" import-remnawave \
                --url "$local_url" --token "$local_tok" --input "$inp" "$@"
            ;;
        sync)
            python3 "${SCRIPT_DIR}/tools/remna_migrate.py" sync-remnawave \
                --target-url "$local_url" --target-token "$local_tok" "$@"
            ;;
        from-3xui)
            local inp="${1:-}"
            [[ -n "$inp" ]] || die "Использование: easy-remna migrate from-3xui <x-ui.db|export.json> [--to-json out.json] [--dry-run]"
            shift
            python3 "${SCRIPT_DIR}/tools/remna_migrate.py" import-3xui \
                --input "$inp" --url "$local_url" --token "$local_tok" "$@"
            ;;
        from-marzban)
            local inp="${1:-}"
            if [[ -n "$inp" && "$inp" != --* ]]; then
                shift
                python3 "${SCRIPT_DIR}/tools/remna_migrate.py" import-marzban \
                    --input "$inp" --url "$local_url" --token "$local_tok" "$@"
            else
                python3 "${SCRIPT_DIR}/tools/remna_migrate.py" import-marzban \
                    --url "$local_url" --token "$local_tok" "$@"
            fi
            ;;
        *)
            die "Подкоманды migrate: export, import, sync, from-3xui, from-marzban"
            ;;
    esac
}

cmd_uninstall() {
    require_root
    log_warn "ВНИМАНИЕ: это остановит и удалит контейнеры Remnawave/Remnanode, конфиги Nginx, fail2ban и таймеры easy-remna!"
    if ! prompt_yes_no "Продолжить удаление?" "n"; then
        return 0
    fi
    if prompt_yes_no "Сделать финальный бэкап перед удалением?" "y"; then
        backup_create_full || true
    fi

    systemctl disable --now easy-remna-autoupdate.timer easy-remna-backup.timer easy-remna-docker-fw.service 2>/dev/null || true
    rm -f /etc/systemd/system/easy-remna-*.{service,timer}
    systemctl daemon-reload

    [[ -f "${REMNA_SUB_DIR}/docker-compose.yml" ]] && (cd "$REMNA_SUB_DIR" && docker compose down -v) || true
    [[ -f "${REMNA_NODE_DIR}/docker-compose.yml" ]] && (cd "$REMNA_NODE_DIR" && docker compose down -v) || true
    [[ -f "${REMNA_PANEL_DIR}/docker-compose.yml" ]] && (cd "$REMNA_PANEL_DIR" && docker compose down -v) || true

    rm -rf "$REMNA_PANEL_DIR" "$REMNA_NODE_DIR" "$DECOY_WEB_ROOT" "$EASY_REMNA_ETC"
    rm -f /etc/nginx/conf.d/00-acme-http.conf /etc/nginx/conf.d/05-default-reject.conf \
          /etc/nginx/conf.d/10-main-decoy.conf /etc/nginx/conf.d/20-panel.conf \
          /etc/nginx/conf.d/30-subscription.conf /etc/nginx/conf.d/90-decoy-internal-h3.conf \
          /etc/nginx/snippets/easy-remna-*.conf
    rm -f /etc/fail2ban/jail.d/easy-remna.local /etc/fail2ban/filter.d/easy-remna-*.conf /etc/fail2ban/action.d/easy-remna-drop.conf
    rm -f /usr/local/sbin/easy-remna-* /usr/local/bin/easy-remna /etc/tmpfiles.d/easy-remna.conf /etc/sysctl.d/99-easy-remna.conf
    systemctl restart fail2ban 2>/dev/null || true
    nginx -t >/dev/null 2>&1 && systemctl reload nginx || true
    log_ok "easy-remna удалён (сертификаты в /etc/letsencrypt и бэкапы в /var/backups/easy-remna сохранены)."
}

interactive_menu() {
    require_root
    while true; do
        print_banner
        load_config
        if [[ -n "${MAIN_DOMAIN:-}" ]]; then
            if is_en; then
                printf '  Domain: %b%s%b | Role: %b%s%b | Decoy: %b%s%b | Lang: %s\n\n' \
                    "$C_GREEN" "$MAIN_DOMAIN" "$C_RESET" "$C_CYAN" "${ROLE:-single}" "$C_RESET" "$C_MAGENTA" "${DECOY_THEME:-—}" "$C_RESET" "${UI_LANG:-en}"
            else
                printf '  Домен: %b%s%b | Роль: %b%s%b | Заглушка: %b%s%b | Язык: %s\n\n' \
                    "$C_GREEN" "$MAIN_DOMAIN" "$C_RESET" "$C_CYAN" "${ROLE:-single}" "$C_RESET" "$C_MAGENTA" "${DECOY_THEME:-—}" "$C_RESET" "${UI_LANG:-ru}"
            fi
        fi
        if is_en; then
            cat <<'EOF'
  1) Reconfigure installed server (pick sections → diff → apply)
  2) Full setup / reinstall wizard
  3) Switch decoy website (16 themes + procedural generator)
  4) Nginx: manage panel / subscription redirects
  5) SSL Let's Encrypt: status / renew
  6) fail2ban (404 → 429 → 503): status / unban IP / whitelist
  7) Firewall (22, 80, 443 TCP/UDP): status / reapply
  8) Update now (panel + node + Xray-core + RU geodata + CDN IPs)
  9) Backup & restore (AES-256 / Telegram / rclone)
 10) Client migration (Remnawave / 3X-UI / Marzban)
 11) Cascade setup (Entry → [Mid] → Exit / failover)
 12) Whitelist bypass / DPI (ASN check, anti-dpi, 9 CDNs, RU bridge)
 13) Status & self-diagnostics (doctor)
 14) Show access credentials (credentials.txt)
 15) Rotate secrets & redirects (cookie-gate / short links)
 16) Switch language / Сменить язык [ru / en]
 17) Uninstall easy-remna
  0) Exit
EOF
        else
            cat <<'EOF'
  1) Донастроить установленный сервер (выбрать разделы → применить)
  2) Полный мастер установки / переустановки (wizard)
  3) Сменить сайт-заглушку (16 тем + процедурная генерация)
  4) Nginx: управление редиректами панели / подписок
  5) SSL Let's Encrypt: статус / продление
  6) fail2ban (404 → 429 → 503): статус / разбан IP / белый список
  7) Фаервол (22, 80, 443 TCP/UDP): статус / переприменить
  8) Обновить сейчас (панель + нода + Xray-core + RU geodata)
  9) Бэкап и восстановление
 10) Перенос клиентов (Remnawave / 3x-ui / Marzban)
 11) Настройка каскада (Entry → [Mid] → Exit / failover)
 12) Обход «белых списков» / DPI (проверка ASN, anti-dpi, CDN, RU-мост)
 13) Статус и самодиагностика (doctor)
 14) Показать сводку доступа (credentials.txt)
 15) Ротация секретов и редиректов (cookie-gate / ссылки)
 16) Сменить язык / Switch language [ru / en]
 17) Удалить easy-remna
  0) Выход
EOF
        fi
        printf '\n'
        local choice=""
        read -r -p "$(msg 'Выберите пункт [0-17]' 'Select option [0-17]'): " choice
        case "$choice" in
            1) cmd_reconfigure ;;
            2) cmd_wizard ;;
            3) decoy_switch ;;
            4)
                echo "a) Список  b) Добавить  c) Удалить  d) Перегенерировать Nginx"
                read -r -p "> " sub
                case "$sub" in
                    a) nginx_redirect_list ;;
                    b)
                        read -r -p "Путь на ${MAIN_DOMAIN} (например /go): " fp
                        read -r -p "Целевой URL (https://...): " tu
                        read -r -p "Код (301/302) [302]: " cd_
                        nginx_redirect_add "$fp" "$tu" "${cd_:-302}"
                        ;;
                    c)
                        read -r -p "Путь для удаления: " fp
                        nginx_redirect_del "$fp"
                        ;;
                    d) configure_nginx ;;
                esac
                ;;
            5)
                ssl_status
                prompt_yes_no "Запустить тестовое продление (certbot renew --dry-run)?" "n" && renew_ssl_certificates "true"
                ;;
            6)
                echo "a) Статус  b) Разбанить IP  c) Добавить IP в whitelist"
                read -r -p "> " sub
                case "$sub" in
                    a) fail2ban_status ;;
                    b) read -r -p "IP: " ip; fail2ban_unban_ip "$ip" ;;
                    c) read -r -p "IP/CIDR: " ip; fail2ban_whitelist_ip "$ip" ;;
                esac
                ;;
            7)
                firewall_status
                prompt_yes_no "Переприменить строгие правила UFW + DOCKER-USER?" "n" && configure_firewall
                ;;
            8) run_full_update ;;
            9)
                echo "a) Создать полный бэкап  b) Список  c) Восстановить из архива"
                read -r -p "> " sub
                case "$sub" in
                    a) backup_create_full ;;
                    b) backup_list ;;
                    c)
                        backup_list
                        read -r -p "Путь к архиву (.tar.gz / .enc): " ar
                        read -r -p "Новый домен (Enter — оставить прежний): " nd
                        backup_restore_full "$ar" "" "$nd" "true"
                        ;;
                esac
                ;;
            10)
                echo "a) Экспорт JSON  b) Импорт JSON  c) Прямой sync с другой панели  d) Импорт из 3x-ui  e) Импорт из Marzban"
                read -r -p "> " sub
                case "$sub" in
                    a) read -r -p "Путь файла [/root/remna-users.json]: " f; cmd_migrate export "${f:-/root/remna-users.json}" ;;
                    b) read -r -p "Путь JSON: " f; read -r -p "Конфликты (skip/update/rename) [skip]: " c; cmd_migrate import "$f" --on-conflict "${c:-skip}" ;;
                    c) read -r -p "Source URL: " su; read -r -s -p "Source Token: " st; echo; cmd_migrate sync --source-url "$su" --source-token "$st" ;;
                    d) read -r -p "Путь к x-ui.db или JSON: " f; cmd_migrate from-3xui "$f" ;;
                    e) read -r -p "Путь к Marzban JSON: " f; cmd_migrate from-marzban "$f" ;;
                esac
                ;;
            11)
                echo "a) Список  b) Экспорт токена Exit-ноды  c) Добавить Exit/Mid  d) Удалить  e) Стратегия  f) Применить  g) Тест"
                read -r -p "> " sub
                case "$sub" in
                    a) cascade_list ;;
                    b) read -r -p "Протокол (xhttp/hysteria2) [xhttp]: " pr; cascade_export_exit_token "${pr:-xhttp}" ;;
                    c)
                        read -r -p "Токен er-exit://... (Enter — ввод вручную): " tk
                        if [[ -n "$tk" ]]; then cascade_add_upstream --token "$tk"; else cascade_add_upstream; fi
                        ;;
                    d) read -r -p "Tag для удаления: " tg; cascade_remove_upstream "$tg" ;;
                    e) read -r -p "Стратегия (leastPing/leastLoad/random/roundRobin): " st; cascade_set_strategy "$st" ;;
                    f) cascade_apply ;;
                    g) cascade_test ;;
                esac
                ;;
            12)
                echo "a) Проверка применимости (ASN)  b) Включить / настроить  c) Статус"
                echo "d) Список 9 пресетов CDN        e) Добавить CDN-фронт    f) Список CDN-фронтов"
                echo "g) Удалить CDN-фронт            h) Шпаргалка ЛК CDN      i) Тест CDN (HTTPS/no-cache)"
                echo "j) Обновить CIDR всех CDN       k) Подключения в подписке (sub-preview)  l) Отключить"
                read -r -p "> " sub
                case "$sub" in
                    a) whitelist_check ;;
                    b) whitelist_enable ;;
                    c) whitelist_status ;;
                    d) whitelist_cdn_providers ;;
                    e) whitelist_cdn_add ;;
                    f) whitelist_cdn_list ;;
                    g) read -r -p "Tag или домен CDN для удаления: " ct; whitelist_cdn_remove "$ct" ;;
                    h) whitelist_cdn_guide all ;;
                    i) whitelist_cdn_test ;;
                    j) whitelist_update_cdn_ips ;;
                    k) whitelist_sub_preview ;;
                    l) whitelist_disable ;;
                esac
                ;;
            13) cmd_status; printf '\n'; cmd_doctor || true ;;
            14) [[ -f "$EASY_REMNA_CREDS" ]] && cat "$EASY_REMNA_CREDS" || echo "Файл ${EASY_REMNA_CREDS} ещё не создан." ;;
            15) cmd_rotate_secrets ;;
            16) cmd_lang ;;
            17) cmd_uninstall ;;
            0)  exit 0 ;;
            *)  log_warn "$(msg 'Неверный выбор.' 'Invalid choice.')" ;;
        esac
        printf '\n'
        read -r -p "$(msg 'Нажмите Enter для продолжения...' 'Press Enter to continue...')" _
    done
}

main() {
    # Парсинг глобального флага --lang / -l до подкоманды
    local _args=()
    while (( $# > 0 )); do
        case "$1" in
            --lang|-l)
                [[ $# -ge 2 ]] || die "Missing value for $1 (expected: ru | en)"
                local _norm_l=""
                _norm_l="$(i18n_normalize_lang "$2" 2>/dev/null || true)"
                [[ -n "$_norm_l" ]] || die "Unknown language '$2' (expected: ru | en)"
                UI_LANG="$_norm_l"
                UI_LANG_EXPLICIT="true"
                export UI_LANG
                shift 2
                ;;
            --lang=*)
                local _lv="${1#*=}" _norm_l=""
                _norm_l="$(i18n_normalize_lang "$_lv" 2>/dev/null || true)"
                [[ -n "$_norm_l" ]] || die "Unknown language '${_lv}' (expected: ru | en)"
                UI_LANG="$_norm_l"
                UI_LANG_EXPLICIT="true"
                export UI_LANG
                shift
                ;;
            *)
                _args+=("$1")
                shift
                ;;
        esac
    done
    if (( ${#_args[@]} > 0 )); then
        set -- "${_args[@]}"
    else
        set --
    fi

    # Подгружаем сохранённый язык из config.env (если флаг/env не заданы явно)
    if [[ "${UI_LANG_EXPLICIT:-false}" != "true" && -r "$EASY_REMNA_CONF" ]]; then
        local _saved_lang=""
        _saved_lang="$(sed -n "s/^UI_LANG=['\"]*\([a-zA-Z_-]*\)['\"]*$/\1/p" "$EASY_REMNA_CONF" 2>/dev/null | head -n 1 || true)"
        if [[ -n "$_saved_lang" ]]; then
            UI_LANG="$(i18n_normalize_lang "$_saved_lang" 2>/dev/null || echo ru)"
            export UI_LANG
        fi
    fi

    if (( $# == 0 )); then
        require_root
        local det_rc=0
        detect_existing_installation || det_rc=$?

        if (( det_rc == 0 )); then
            # Уже установлен через easy-remna -> показываем текущее состояние и сразу предлагаем донастройку!
            load_config "$EASY_REMNA_CONF"
            print_banner
            _wiz_show_live_card
            if is_en; then
                echo "easy-remna is already installed. What would you like to do?"
                echo "  1) Reconfigure (pick sections, review diff, and apply) [default]"
                echo "  2) Open full management menu (status, backup, unban IP, updates...)"
                echo "  3) Run full setup wizard from scratch"
                echo "  4) Switch language / Сменить язык [current: ${UI_LANG:-en}]"
                echo "  0) Exit"
            else
                echo "easy-remna уже установлен. Что сделать?"
                echo "  1) Донастроить (выбрать разделы, увидеть diff «было → стало» и применить) [по умолчанию]"
                echo "  2) Открыть полное меню управления (статус, бэкап, разбан IP, обновления...)"
                echo "  3) Запустить полный мастер с начала (wizard)"
                echo "  4) Сменить язык / Switch language [сейчас: ${UI_LANG:-ru}]"
                echo "  0) Выход"
            fi
            printf '\n'
            local entry_ch=""
            read -r -p "$(msg 'Выбор [1]' 'Choice [1]'): " entry_ch
            case "${entry_ch:-1}" in
                1) cmd_reconfigure ;;
                2) interactive_menu ;;
                3) cmd_wizard ;;
                4) cmd_lang; main ;;
                0) return 0 ;;
                *) interactive_menu ;;
            esac
            return 0
        elif (( det_rc == 2 )); then
            print_banner
            [[ "${UI_LANG_EXPLICIT:-false}" != "true" ]] && i18n_select_lang
            if is_en; then
                log_warn "Existing Remnawave installation detected (/opt/remnawave or /opt/remnanode) without easy-remna config."
                log_info "Your database and APP_SECRET in existing .env will NOT be overwritten."
                echo "  1) Adopt existing installation and reconfigure [default]"
                echo "  2) Run full wizard (preserving existing DB .env)"
                echo "  3) Open management menu"
                echo "  0) Exit"
            else
                log_warn "Обнаружена существующая установка Remnawave (/opt/remnawave или /opt/remnanode) без конфига easy-remna."
                log_info "БД и APP_SECRET в существующем .env НЕ будут перезаписаны."
                echo "  1) Подхватить существующую установку и донастроить [по умолчанию]"
                echo "  2) Запустить полный мастер (сохранив существующий .env БД)"
                echo "  3) Открыть меню управления"
                echo "  0) Выход"
            fi
            local entry_ch=""
            read -r -p "$(msg 'Выбор [1]' 'Choice [1]'): " entry_ch
            case "${entry_ch:-1}" in
                1) cmd_reconfigure ;;
                2) _wiz_import_unmanaged_defaults; cmd_wizard ;;
                3) interactive_menu ;;
                0) return 0 ;;
            esac
            return 0
        else
            # Чистый сервер -> сначала выбор языка (RU/EN), затем сразу пошаговый мастер!
            print_banner
            [[ "${UI_LANG_EXPLICIT:-false}" != "true" ]] && i18n_select_lang
            log_info "$(msg \
                "Обнаружен чистый сервер (конфигурация ${EASY_REMNA_CONF} не найдена)." \
                "Clean server detected (configuration ${EASY_REMNA_CONF} not found).")"
            if prompt_yes_no "$(msg \
                'Запустить пошаговый мастер автонастройки? (n — открыть обычное меню)' \
                'Launch the step-by-step auto-setup wizard? (n — open management menu)')" "y"; then
                cmd_wizard
                return 0
            fi
            interactive_menu
            return 0
        fi
    fi

    local cmd="$1"
    shift
    case "$cmd" in
        -h|--help|help)      usage ;;
        -v|--version)        echo "easy-remna ${EASY_REMNA_VERSION}" ;;
        lang|language)       cmd_lang "$@" ;;
        wizard)              cmd_wizard "$@" ;;
        reconfigure|config)  cmd_reconfigure "$@" ;;
        install)             cmd_install "$@" ;;
        rotate-secrets) cmd_rotate_secrets ;;
        status)         cmd_status ;;
        doctor)         require_root; cmd_doctor ;;
        uninstall)      cmd_uninstall ;;

        decoy)
            local sub="${1:-list}"; shift || true
            case "$sub" in
                list)   decoy_list_themes ;;
                switch) require_root; decoy_switch "$@" ;;
                reroll) require_root; decoy_reroll "$@" ;;
                *)      die "Использование: easy-remna decoy {list|switch [theme] [en|ru]|reroll [en|ru]}" ;;
            esac
            ;;

        nginx)
            require_root; load_config
            local sub="${1:-reload}"; shift || true
            case "$sub" in
                reload)        configure_nginx ;;
                redirect-add)  nginx_redirect_add "$@" ;;
                redirect-del)  nginx_redirect_del "$@" ;;
                redirect-list) nginx_redirect_list ;;
                *)             die "Использование: easy-remna nginx {reload|redirect-add|redirect-del|redirect-list}" ;;
            esac
            ;;

        ssl)
            require_root; load_config
            local sub="${1:-status}"; shift || true
            case "$sub" in
                status) ssl_status ;;
                issue)  issue_ssl_certificates ;;
                renew)  [[ "${1:-}" == "--dry-run" ]] && renew_ssl_certificates "true" || renew_ssl_certificates "false" ;;
                *)      die "Использование: easy-remna ssl {status|issue|renew [--dry-run]}" ;;
            esac
            ;;

        fail2ban)
            require_root; load_config
            local sub="${1:-status}"; shift || true
            case "$sub" in
                status)    fail2ban_status ;;
                unban)     fail2ban_unban_ip "${1:-}" ;;
                whitelist) fail2ban_whitelist_ip "${1:-}" ;;
                apply)     configure_fail2ban ;;
                *)         die "Использование: easy-remna fail2ban {status|unban <ip>|whitelist <ip>|apply}" ;;
            esac
            ;;

        firewall)
            require_root; load_config
            local sub="${1:-status}"; shift || true
            case "$sub" in
                status)      firewall_status ;;
                apply)       configure_firewall ;;
                allow-panel) firewall_allow_panel_ip "$@" ;;
                *)           die "Использование: easy-remna firewall {status|apply|allow-panel <ip> [port]}" ;;
            esac
            ;;

        update)
            require_root; load_config
            case "${1:---run-now}" in
                --run-now)   run_full_update ;;
                --xray-only) update_xray_core_binary ;;
                --geo-only)
                    rc=0; update_geodata_files || rc=$?
                    (( rc == 0 )) && docker restart remnanode >/dev/null 2>&1 || true
                    ;;
                --enable)    AUTO_UPDATE_ENABLED="true"; save_config; install_autoupdate_timer ;;
                --disable)   AUTO_UPDATE_ENABLED="false"; save_config; install_autoupdate_timer ;;
                *)           die "Использование: easy-remna update [--run-now|--xray-only|--geo-only|--enable|--disable]" ;;
            esac
            ;;

        backup)
            require_root; load_config
            local sub="${1:-create}"; shift || true
            case "$sub" in
                create)  backup_create_full "$@" ;;
                list)    backup_list ;;
                restore)
                    local ar="${1:-}" new_dom="" rcerts="true" epass=""
                    [[ -n "$ar" ]] || die "Укажите путь к архиву."
                    shift
                    while (( $# > 0 )); do
                        case "$1" in
                            --domain)   new_dom="$2"; shift 2 ;;
                            --no-certs) rcerts="false"; shift ;;
                            --password) epass="$2"; shift 2 ;;
                            --yes)      NON_INTERACTIVE="true"; shift ;;
                            *) die "Неизвестный флаг restore: $1" ;;
                        esac
                    done
                    backup_restore_full "$ar" "$epass" "$new_dom" "$rcerts"
                    ;;
                *) die "Использование: easy-remna backup {create|list|restore <archive>}" ;;
            esac
            ;;

        migrate)
            require_root
            cmd_migrate "$@"
            ;;

        cascade)
            require_root
            local sub="${1:-list}"; shift || true
            case "$sub" in
                export-token) cascade_export_exit_token "$@" ;;
                add)          cascade_add_upstream "$@" ;;
                remove|del)   cascade_remove_upstream "${1:-}" ;;
                strategy)     cascade_set_strategy "${1:-}" ;;
                list)         cascade_list ;;
                apply)        cascade_apply ;;
                test)         cascade_test ;;
                *)            die "Использование: easy-remna cascade {export-token|add|remove|strategy|list|apply|test}" ;;
            esac
            ;;

        whitelist)
            local sub="${1:-status}"; shift || true
            case "$sub" in
                cdn-providers|providers) whitelist_cdn_providers ;;
                check)                   require_root; whitelist_check ;;
                enable)                  require_root; whitelist_enable "$@" ;;
                disable)                 require_root; whitelist_disable ;;
                apply)                   require_root; whitelist_apply ;;
                status)                  require_root; whitelist_status ;;
                cdn-add)                 require_root; whitelist_cdn_add "$@" ;;
                cdn-remove|cdn-del)      require_root; whitelist_cdn_remove "${1:-}" ;;
                cdn-list)                require_root; whitelist_cdn_list ;;
                sub-preview|preview)     require_root; whitelist_sub_preview ;;
                cdn-guide)               require_root; whitelist_cdn_guide "${1:-all}" ;;
                cdn-test)                require_root; whitelist_cdn_test ;;
                update-cdn-ips)          require_root; whitelist_update_cdn_ips "${1:-}" ;;
                update-cf-ips)           require_root; whitelist_update_cdn_ips "cloudflare" ;;
                *) die "Использование: easy-remna whitelist {check|cdn-providers|enable|disable|apply|status|cdn-add|cdn-remove|cdn-list|sub-preview|cdn-guide|cdn-test|update-cdn-ips|update-cf-ips}" ;;
            esac
            ;;

        *)
            log_err "Неизвестная команда: ${cmd}"
            usage
            exit 1
            ;;
    esac
}

main "$@"
