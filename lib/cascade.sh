#!/usr/bin/env bash
# ==============================================================================
# lib/cascade.sh — настройка каскадов (Entry -> [Mid] -> Exit),
#                  мульти-хоп цепочек и балансировки/failover (leastPing / leastLoad)
#                  Строго через XHTTP (TCP 443) или Hysteria2 (UDP 443), БЕЗ Reality!
# ==============================================================================

[[ -n "${_EASY_REMNA_CASCADE_LOADED:-}" ]] && return 0
_EASY_REMNA_CASCADE_LOADED=1

readonly CASCADE_UPSTREAMS_DEFAULT="${EASY_REMNA_ETC}/cascade-upstreams.json"

_ensure_cascade_file() {
    mkdir -p "$EASY_REMNA_ETC"
    local f="${CASCADE_UPSTREAMS_FILE:-$CASCADE_UPSTREAMS_DEFAULT}"
    CASCADE_UPSTREAMS_FILE="$f"
    if [[ ! -f "$f" ]]; then
        cat > "$f" <<'EOF'
{
  "strategy": "leastPing",
  "probe_url": "https://www.gstatic.com/generate_204",
  "probe_interval": "60s",
  "upstreams": []
}
EOF
        chmod 600 "$f"
    fi
    printf '%s' "$f"
}

# Генерирует компактный токен сопряжения er-exit://<base64> на Exit-сервере
# (и при наличии панели создаёт сервисного пользователя cascade-relay-<name>,
#  чтобы Remnawave НЕ затирал его при синхронизации clients!)
cascade_export_exit_token() {
    load_config
    local protocol="${1:-xhttp}"
    local relay_name="${2:-svc_$(gen_lower_alnum 8)}"

    [[ "$protocol" == "xhttp" || "$protocol" == "hysteria2" ]] || \
        die "Протокол каскада должен быть 'xhttp' (TCP 443) или 'hysteria2' (UDP 443). Reality не используется."

    local auth_id=""
    if [[ -n "${REMNA_API_TOKEN:-}" ]] && curl -fsS --max-time 3 "http://127.0.0.1:3001/health" >/dev/null 2>&1; then
        log_info "Создаю/получаю сервисного пользователя '${relay_name}' в Remnawave (устойчиво к очистке clients)..."
        local user_json
        user_json="$(python3 "${SCRIPT_DIR}/tools/remna_api.py" ensure-cascade-user \
            --url "http://127.0.0.1:3000" \
            --token "$REMNA_API_TOKEN" \
            --username "$relay_name" \
            ${INTERNAL_SQUAD_UUID:+--squad-uuid "$INTERNAL_SQUAD_UUID"})"
        if [[ "$protocol" == "xhttp" ]]; then
            auth_id="$(jq -r '.vless_uuid // empty' <<< "$user_json")"
        else
            auth_id="$(jq -r '.hy2_auth // .trojan_password // .vless_uuid // empty' <<< "$user_json")"
        fi
    else
        log_warn "Локальная панель Remnawave не обнаружена. Укажите UUID/пароль пользователя из вашей панели вручную."
        prompt_val auth_id "UUID (для XHTTP) или пароль/auth (для Hysteria2) сервисного пользователя Exit-ноды" "" "false"
        [[ -n "$auth_id" ]] || die "Не задан UUID/auth."
    fi

    local sal_pw=""
    [[ "${WL_HY2_SALAMANDER:-false}" == "true" ]] && sal_pw="${WL_HY2_SALAMANDER_PASS:-}"
    local exp_path="${XHTTP_PATH:-/assets/stream}"
    local exp_mode="${XHTTP_MODE:-auto}"
    if [[ "$protocol" == "xhttp" && "${3:-}" == "--cdn" && -n "${WL_CDN_XHTTP_PATH:-}" ]]; then
        exp_path="${WL_CDN_XHTTP_PATH}"
        exp_mode="packet-up"
    fi

    local payload token
    payload="$(python3 - "$protocol" "$MAIN_DOMAIN" "$exp_path" "$exp_mode" "$auth_id" "$relay_name" "$sal_pw" <<'PYEOF'
import sys, json
proto, domain, xpath, xmode, auth, name, sal_pw = sys.argv[1:8]
obj = {
    "v": 1,
    "tag": f"exit-{name}",
    "protocol": proto,
    "address": domain,
    "port": 443,
    "sni": domain,
    "auth": auth,
}
if proto == "xhttp":
    obj["path"] = xpath
    obj["mode"] = xmode
elif proto == "hysteria2" and sal_pw:
    obj["salamander_password"] = sal_pw
print(json.dumps(obj, separators=(",", ":")))
PYEOF
)"
    token="er-exit://$(printf '%s' "$payload" | base64 -w 0 2>/dev/null || printf '%s' "$payload" | base64 | tr -d '\n')"

    printf '\n%b=== Токен подключения Exit-ноды (храните в секрете!) ===%b\n' "${C_BOLD}${C_GREEN}" "$C_RESET"
    printf '%s\n\n' "$token"
    printf 'На Entry/Mid сервере выполните:\n'
    printf '  %beasy-remna cascade add --token "%s"%b\n' "$C_CYAN" "$token" "$C_RESET"
    printf '  %beasy-remna cascade apply%b\n\n' "$C_CYAN" "$C_RESET"
}

cascade_add_upstream() {
    load_config
    local f
    f="$(_ensure_cascade_file)"

    local token="" tag="" proto="" addr="" port="443" sni="" auth="" xpath="" xmode="auto" chain_via="" sal_pw="" dl_dom=""
    while (( $# > 0 )); do
        case "$1" in
            --token)           token="$2"; shift 2 ;;
            --tag)             tag="$2"; shift 2 ;;
            --protocol)        proto="$2"; shift 2 ;;
            --address)         addr="$2"; shift 2 ;;
            --port)            port="$2"; shift 2 ;;
            --sni)             sni="$2"; shift 2 ;;
            --auth|--uuid)     auth="$2"; shift 2 ;;
            --path)            xpath="$2"; shift 2 ;;
            --mode)            xmode="$2"; shift 2 ;;
            --via)             chain_via="$2"; shift 2 ;;
            --salamander-pass) sal_pw="$2"; shift 2 ;;
            --download-domain) dl_dom="$2"; shift 2 ;;
            *) die "Неизвестный флаг cascade add: $1" ;;
        esac
    done

    if [[ -n "$token" ]]; then
        local b64="${token#er-exit://}"
        local decoded
        decoded="$(printf '%s' "$b64" | base64 -d 2>/dev/null)" || die "Некорректный формат токена er-exit://..."
        tag="${tag:-$(jq -r '.tag' <<< "$decoded")}"
        proto="$(jq -r '.protocol' <<< "$decoded")"
        addr="$(jq -r '.address' <<< "$decoded")"
        port="$(jq -r '.port // 443' <<< "$decoded")"
        sni="$(jq -r '.sni // .address' <<< "$decoded")"
        auth="$(jq -r '.auth' <<< "$decoded")"
        xpath="$(jq -r '.path // "/assets/stream"' <<< "$decoded")"
        xmode="$(jq -r '.mode // "auto"' <<< "$decoded")"
        [[ -z "$sal_pw" ]] && sal_pw="$(jq -r '.salamander_password // empty' <<< "$decoded")"
    else
        prompt_val tag   "Имя (tag) выходного сервера (например exit-de-1)" "exit-1"
        prompt_val proto "Транспорт до Exit-ноды (xhttp / hysteria2)" "xhttp"
        prompt_val addr  "Домен (или IP) Exit-ноды" ""
        prompt_val port  "Порт Exit-ноды" "443"
        prompt_val sni   "SNI (TLS домен Exit-ноды)" "$addr"
        prompt_val auth  "VLESS UUID (для xhttp) или auth-пароль (для hysteria2)" "" "true"
        if [[ "$proto" == "xhttp" ]]; then
            prompt_val xpath "Путь XHTTP на Exit-ноде (например /api/xxxx)" ""
            prompt_val xmode "Режим XHTTP (auto / stream-one / stream-up / packet-up)" "auto"
        fi
        prompt_val chain_via "Мульти-хоп: dialerProxy tag предыдущего хопа (Enter — напрямую)" ""
    fi

    [[ "$proto" == "xhttp" || "$proto" == "hysteria2" ]] || die "Поддерживаются только 'xhttp' и 'hysteria2' (Reality запрещён)."
    [[ -n "$tag" && -n "$addr" && -n "$auth" ]] || die "Обязательны: tag, address, auth."
    is_valid_port "$port" || die "Некорректный порт: $port"

    python3 - "$f" "$tag" "$proto" "$addr" "$port" "$sni" "$auth" "$xpath" "$xmode" "$chain_via" "$sal_pw" "$dl_dom" <<'PYEOF'
import sys, json
from pathlib import Path

path = Path(sys.argv[1])
tag, proto, addr, port, sni, auth, xpath, xmode, via, sal_pw, dl_dom = sys.argv[2:13]
data = json.loads(path.read_text(encoding="utf-8"))
upstreams = [u for u in data.get("upstreams", []) if u.get("tag") != tag]
entry = {
    "tag": tag,
    "protocol": proto,
    "address": addr,
    "port": int(port),
    "sni": sni or addr,
    "auth": auth,
}
if proto == "xhttp":
    entry["path"] = "/" + xpath.lstrip("/") if xpath else "/"
    entry["mode"] = xmode or "auto"
    if dl_dom:
        entry["download_domain"] = dl_dom
elif proto == "hysteria2" and sal_pw:
    entry["salamander_password"] = sal_pw
if via:
    entry["dialer_proxy"] = via
upstreams.append(entry)
data["upstreams"] = upstreams
path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
PYEOF

    CASCADE_ENABLED="true"
    save_config
    log_ok "Upstream '${tag}' (${proto} -> ${addr}:${port}${chain_via:+, via ${chain_via}}) добавлен в каскад."
}

cascade_remove_upstream() {
    load_config
    local tag="$1"
    [[ -n "$tag" ]] || die "Укажите tag для удаления."
    local f
    f="$(_ensure_cascade_file)"
    python3 - "$f" "$tag" <<'PYEOF'
import sys, json
from pathlib import Path
p = Path(sys.argv[1])
tag = sys.argv[2]
data = json.loads(p.read_text(encoding="utf-8"))
before = len(data.get("upstreams", []))
data["upstreams"] = [u for u in data.get("upstreams", []) if u.get("tag") != tag]
p.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print(f"removed={before - len(data['upstreams'])} remaining={len(data['upstreams'])}")
PYEOF
    local rem
    rem="$(jq '.upstreams | length' "$f")"
    if (( rem == 0 )); then
        CASCADE_ENABLED="false"
    fi
    save_config
    log_ok "Upstream '${tag}' удалён (осталось: ${rem}). Выполните 'easy-remna cascade apply'."
}

cascade_set_strategy() {
    load_config
    local strat="$1"
    [[ "$strat" == "leastPing" || "$strat" == "leastLoad" || "$strat" == "random" || "$strat" == "roundRobin" ]] || \
        die "Стратегия должна быть: leastPing, leastLoad, random или roundRobin."
    local f
    f="$(_ensure_cascade_file)"
    python3 - "$f" "$strat" <<'PYEOF'
import sys, json
from pathlib import Path
p = Path(sys.argv[1])
d = json.loads(p.read_text(encoding="utf-8"))
d["strategy"] = sys.argv[2]
p.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
PYEOF
    log_ok "Стратегия балансировки каскада: ${strat}"
}

cascade_list() {
    load_config
    local f="${CASCADE_UPSTREAMS_FILE:-$CASCADE_UPSTREAMS_DEFAULT}"
    printf '%b=== Конфигурация каскада (CASCADE_ENABLED=%s) ===%b\n' "$C_BOLD" "${CASCADE_ENABLED:-false}" "$C_RESET"
    if [[ ! -f "$f" ]]; then
        echo "(каскад не настроен)"
        return 0
    fi
    jq '{strategy, probe_url, probe_interval, upstreams: [.upstreams[] | del(.auth, .salamander_password) + {auth: "***masked***"} + (if .salamander_password then {salamander_password: "***masked***"} else {} end)]}' "$f"
}

# Применяет конфиг каскада: генерирует Xray Config Profile, валидирует и обновляет в Remnawave Panel
cascade_apply() {
    load_config
    local api_url="${REMNA_API_URL:-http://127.0.0.1:3000}"
    local api_token="${REMNA_API_TOKEN:-}"
    local f
    f="$(_ensure_cascade_file)"
    local routing_json="${SCRIPT_DIR}/config/routing-lists.json"
    [[ -f "$routing_json" ]] || routing_json="${EASY_REMNA_HOME}/config/routing-lists.json"

    local out_profile="${EASY_REMNA_ETC}/xray-cascade-profile.json"
    local has_ext_geo="false"
    [[ -s "${REMNA_GEO_DIR}/ru-geoip.dat" && -s "${REMNA_GEO_DIR}/ru-geosite.dat" ]] && has_ext_geo="true"

    log_step "Генерация и применение Xray-профиля каскада"

    build_xray_profile_cli_args "$routing_json" "$out_profile" "$has_ext_geo" "true" "${HY2_MASQ_TYPE:-proxy}" "$f"
    python3 "${SCRIPT_DIR}/tools/remna_api.py" "${XRAY_PROFILE_ARGS[@]}"

    if ! validate_xray_config_in_container "$out_profile"; then
        log_warn "Пробую без ext geosite тегов..."
        build_xray_profile_cli_args "$routing_json" "$out_profile" "false" "true" "${HY2_MASQ_TYPE:-proxy}" "$f"
        python3 "${SCRIPT_DIR}/tools/remna_api.py" "${XRAY_PROFILE_ARGS[@]}"
        validate_xray_config_in_container "$out_profile" || log_warn "Проверьте ${out_profile} вручную."
    fi

    if [[ -n "$api_token" ]]; then
        local prof_name="easy-remna-cascade-${MAIN_DOMAIN%%.*}"
        python3 "${SCRIPT_DIR}/tools/remna_api.py" update-or-create-profile \
            --url "$api_url" \
            --token "$api_token" \
            --profile-name "$prof_name" \
            ${CONFIG_PROFILE_UUID:+--profile-uuid "$CONFIG_PROFILE_UUID"} \
            --profile-file "$out_profile" && \
            log_ok "Профиль каскада загружен в Remnawave Panel!" || \
            log_warn "Не удалось загрузить профиль в API; импортируйте вручную из ${out_profile}."
    else
        log_info "Локальный API-токен не задан. Готовый Xray JSON для Config Profile в панели сохранён в:"
        log_info "  ${out_profile}"
    fi
}

# Проверка сетевой доступности всех Exit-серверов каскада
cascade_test() {
    load_config
    local f="${CASCADE_UPSTREAMS_FILE:-$CASCADE_UPSTREAMS_DEFAULT}"
    [[ -f "$f" ]] || die "Файл каскада не найден: $f"
    log_step "Проверка доступности Exit-узлов каскада"

    local count
    count="$(jq '.upstreams | length' "$f")"
    if (( count == 0 )); then
        log_warn "Список upstreams пуст."
        return 0
    fi

    local i tag proto addr port sni
    for (( i=0; i<count; i++ )); do
        tag="$(jq -r ".upstreams[$i].tag" "$f")"
        proto="$(jq -r ".upstreams[$i].protocol" "$f")"
        addr="$(jq -r ".upstreams[$i].address" "$f")"
        port="$(jq -r ".upstreams[$i].port" "$f")"
        sni="$(jq -r ".upstreams[$i].sni" "$f")"

        if [[ "$proto" == "xhttp" ]]; then
            local ms
            ms="$(curl -o /dev/null -sS --max-time 6 -w '%{http_code} %{time_connect}s' "https://${addr}:${port}/" 2>/dev/null || echo "FAIL")"
            if [[ "$ms" != "FAIL" ]]; then
                log_ok "[${tag}] XHTTP/TCP ${addr}:${port} (SNI=${sni}) -> HTTP ${ms}"
            else
                log_err "[${tag}] XHTTP/TCP ${addr}:${port} недоступен!"
            fi
        else
            # Для Hysteria2 (UDP 443) проверяем TLS/TCP заглушку + UDP reachability / curl --http3 если поддерживается
            if curl --help all 2>/dev/null | grep -q -- '--http3-only'; then
                local h3
                h3="$(curl --http3-only -o /dev/null -sS --max-time 6 -w '%{http_code} %{time_connect}s' "https://${addr}:${port}/" 2>/dev/null || echo "FAIL")"
                if [[ "$h3" != "FAIL" ]]; then
                    log_ok "[${tag}] Hysteria2/HTTP3 UDP ${addr}:${port} -> HTTP/3 ${h3}"
                    continue
                fi
            fi
            if nc -zuv -w 3 "$addr" "$port" >/dev/null 2>&1; then
                log_ok "[${tag}] Hysteria2 UDP ${addr}:${port} открыт (для полной проверки QUIC нужен curl с HTTP/3)."
            else
                log_warn "[${tag}] Не удалось подтвердить UDP ${addr}:${port}."
            fi
        fi
    done
}
