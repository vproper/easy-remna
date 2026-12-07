#!/usr/bin/env bash
# ==============================================================================
# lib/remnawave.sh — развёртывание Remnawave Panel (latest v3+), Subscription Page,
#                    Remnanode (Xray-core), geodata и автонастройка через API
#                    (XHTTP + Hysteria2, БЕЗ Reality, блокировка RU + MAX)
# ==============================================================================

[[ -n "${_EASY_REMNA_REMNAWAVE_LOADED:-}" ]] && return 0
_EASY_REMNA_REMNAWAVE_LOADED=1

readonly REMNA_BACKEND_COMPOSE_URL="https://raw.githubusercontent.com/remnawave/backend/refs/heads/main/docker-compose-prod.yml"
readonly REMNA_BACKEND_ENV_URL="https://raw.githubusercontent.com/remnawave/backend/refs/heads/main/.env.sample"
readonly CLIENT_TEMPLATES_DIR="/opt/easy-remna/client-templates"

# Создаёт /dev/shm/remnawave и гарантирует его создание после каждой перезагрузки
ensure_xhttp_socket_dir() {
    mkdir -p "$XHTTP_SOCK_DIR"
    chmod 0777 "$XHTTP_SOCK_DIR"
    cat > /etc/tmpfiles.d/easy-remna.conf <<EOF
d ${XHTTP_SOCK_DIR} 0777 root root -
EOF
    systemd-tmpfiles --create /etc/tmpfiles.d/easy-remna.conf >/dev/null 2>&1 || true
}

# Безопасная установка переменной в .env (если есть — обновляем, иначе добавляем)
_env_set() {
    local file="$1" key="$2" val="$3"
    python3 - "$file" "$key" "$val" <<'PYEOF'
import sys, re
from pathlib import Path
p = Path(sys.argv[1])
key, val = sys.argv[2], sys.argv[3]
lines = p.read_text(encoding="utf-8").splitlines() if p.exists() else []
pat = re.compile(rf"^{re.escape(key)}=")
found = False
out = []
for line in lines:
    if pat.match(line):
        out.append(f"{key}={val}")
        found = True
    else:
        out.append(line)
if not found:
    out.append(f"{key}={val}")
p.write_text("\n".join(out) + "\n", encoding="utf-8")
PYEOF
}

# Принудительно проверяет, что все ports в docker-compose.yml привязаны к 127.0.0.1
_enforce_loopback_ports() {
    local compose_file="$1"
    python3 - "$compose_file" <<'PYEOF'
import sys, re
from pathlib import Path

p = Path(sys.argv[1])
txt = p.read_text(encoding="utf-8")

def repl(m):
    indent, quote, host_port, cont_port, endq = m.groups()
    return f"{indent}{quote}127.0.0.1:{host_port}:{cont_port}{endq}"

# Преобразуем голые "- '3000:3000'" или "- 3000:${APP_PORT:-3000}" в 127.0.0.1:...
txt = re.sub(
    r'^(\s*-\s*)(["\']?)(\d+):([^"\'\s]+)(["\']?)\s*$',
    repl,
    txt,
    flags=re.M,
)
p.write_text(txt, encoding="utf-8")
PYEOF
}

_write_fallback_panel_compose() {
    local dst="$1"
    cat > "$dst" <<'EOF'
services:
  remnawave-db:
    image: postgres:18-alpine
    container_name: remnawave-db
    hostname: remnawave-db
    restart: always
    env_file:
      - .env
    environment:
      - POSTGRES_USER=${POSTGRES_USER:-postgres}
      - POSTGRES_PASSWORD=${POSTGRES_PASSWORD}
      - POSTGRES_DB=${POSTGRES_DB:-postgres}
      - TZ=UTC
    ports:
      - '127.0.0.1:6767:5432'
    volumes:
      - remnawave-db-data:/var/lib/postgresql
    networks:
      - remnawave-network
    healthcheck:
      test: ['CMD-SHELL', 'pg_isready -U $${POSTGRES_USER:-postgres} -d $${POSTGRES_DB:-postgres}']
      interval: 3s
      timeout: 10s
      retries: 5

  remnawave-redis:
    image: valkey/valkey:9-alpine
    container_name: remnawave-redis
    hostname: remnawave-redis
    restart: always
    networks:
      - remnawave-network
    volumes:
      - valkey-socket:/var/run/valkey
    healthcheck:
      test: ['CMD', 'valkey-cli', 'ping']
      interval: 3s
      timeout: 10s
      retries: 5

  remnawave:
    image: remnawave/backend:latest
    container_name: remnawave
    hostname: remnawave
    restart: always
    env_file:
      - .env
    ports:
      - '127.0.0.1:3000:${APP_PORT:-3000}'
      - '127.0.0.1:3001:${METRICS_PORT:-3001}'
    volumes:
      - valkey-socket:/var/run/valkey
    networks:
      - remnawave-network
    depends_on:
      remnawave-db:
        condition: service_healthy
      remnawave-redis:
        condition: service_healthy
    healthcheck:
      test: ['CMD-SHELL', 'curl -fsS http://127.0.0.1:${METRICS_PORT:-3001}/health || exit 1']
      interval: 15s
      timeout: 5s
      retries: 5
      start_period: 30s

networks:
  remnawave-network:
    name: remnawave-network
    driver: bridge

volumes:
  remnawave-db-data:
    name: remnawave-db-data
  valkey-socket:
    name: valkey-socket
EOF
}

_write_fallback_panel_env() {
    local dst="$1"
    cat > "$dst" <<'EOF'
APP_PORT=3000
METRICS_PORT=3001
METRICS_USER=admin
METRICS_PASS=change_me
API_INSTANCES=1
APP_SECRET=change_me
JWT_AUTH_SECRET=change_me
JWT_API_TOKENS_SECRET=change_me
IS_TELEGRAM_NOTIFICATIONS_ENABLED=false
WEBHOOK_ENABLED=false
WEBHOOK_SECRET_HEADER=change_me
FRONT_END_DOMAIN=example.com
SUB_PUBLIC_DOMAIN=sub.example.com
DATABASE_URL="postgresql://postgres:change_me@remnawave-db:5432/postgres"
REDIS_HOST=remnawave-redis
REDIS_PORT=6379
POSTGRES_USER=postgres
POSTGRES_PASSWORD=change_me
POSTGRES_DB=postgres
IS_DOCS_ENABLED=false
EOF
}

deploy_remnawave_panel() {
    log_step "Развёртывание панели Remnawave (последняя официальная версия)"
    mkdir -p "$REMNA_PANEL_DIR"
    chmod 700 "$REMNA_PANEL_DIR"

    local compose_file="${REMNA_PANEL_DIR}/docker-compose.yml"
    local env_file="${REMNA_PANEL_DIR}/.env"

    if ! curl -fsSL --retry 3 --max-time 30 -o "$compose_file" "$REMNA_BACKEND_COMPOSE_URL"; then
        log_warn "Не удалось скачать официальный docker-compose-prod.yml с GitHub; использую встроенный шаблон Remnawave v3."
        _write_fallback_panel_compose "$compose_file"
    else
        log_ok "Скачан актуальный docker-compose-prod.yml из remnawave/backend."
    fi
    _enforce_loopback_ports "$compose_file"

    if [[ ! -f "$env_file" ]]; then
        if ! curl -fsSL --retry 3 --max-time 30 -o "$env_file" "$REMNA_BACKEND_ENV_URL"; then
            log_warn "Не удалось скачать официальный .env.sample; использую встроенный шаблон."
            _write_fallback_panel_env "$env_file"
        fi
        chmod 600 "$env_file"

        local app_secret metrics_user metrics_pass webhook_secret jwt_auth jwt_api pg_user pg_db pg_pass
        app_secret="$(gen_hex 64)"
        metrics_user="mt_$(gen_lower_alnum 8)"
        metrics_pass="$(gen_hex 32)"
        webhook_secret="$(gen_hex 32)"
        jwt_auth="$(gen_hex 64)"
        jwt_api="$(gen_hex 64)"
        pg_user="pg_$(gen_lower_alnum 8)"
        pg_db="db_$(gen_lower_alnum 8)"
        pg_pass="$(gen_hex 24)"

        _env_set "$env_file" "APP_SECRET" "$app_secret"
        _env_set "$env_file" "METRICS_USER" "$metrics_user"
        _env_set "$env_file" "METRICS_PASS" "$metrics_pass"
        _env_set "$env_file" "WEBHOOK_SECRET_HEADER" "$webhook_secret"
        # Для совместимости с v2.x если поле присутствует в .env.sample
        if grep -q '^JWT_AUTH_SECRET=' "$env_file"; then
            _env_set "$env_file" "JWT_AUTH_SECRET" "$jwt_auth"
        fi
        if grep -q '^JWT_API_TOKENS_SECRET=' "$env_file"; then
            _env_set "$env_file" "JWT_API_TOKENS_SECRET" "$jwt_api"
        fi

        _env_set "$env_file" "POSTGRES_USER" "$pg_user"
        _env_set "$env_file" "POSTGRES_DB" "$pg_db"
        _env_set "$env_file" "POSTGRES_PASSWORD" "$pg_pass"
        _env_set "$env_file" "DATABASE_URL" "\"postgresql://${pg_user}:${pg_pass}@remnawave-db:5432/${pg_db}\""
        log_ok "Сгенерированы случайные креды БД (${pg_user}/${pg_db}), метрик (${metrics_user}) и криптоключи."
    else
        log_info "Найден существующий ${env_file} — сохраняю секреты и пароль БД."
    fi

    # Домены панели и подписок (без протокола и завершающего '/')
    local fe_domain="${PANEL_DOMAIN}"
    [[ "${SINGLE_DOMAIN_MODE:-false}" == "true" ]] && fe_domain="${MAIN_DOMAIN}"

    local sub_pub="${SUB_DOMAIN}"
    local sub_prefix="${SUB_PREFIX:-}"
    sub_prefix="${sub_prefix#/}"
    sub_prefix="${sub_prefix%/}"
    if [[ "${SINGLE_DOMAIN_MODE:-false}" == "true" ]]; then
        [[ -z "$sub_prefix" ]] && sub_prefix="$(gen_random_path_segment 12)" && SUB_PREFIX="$sub_prefix"
        sub_pub="${MAIN_DOMAIN}/${sub_prefix}"
    elif [[ -n "$sub_prefix" ]]; then
        sub_pub="${SUB_DOMAIN}/${sub_prefix}"
    fi

    _env_set "$env_file" "FRONT_END_DOMAIN" "$fe_domain"
    _env_set "$env_file" "SUB_PUBLIC_DOMAIN" "$sub_pub"
    if grep -q '^PANEL_DOMAIN=' "$env_file"; then
        _env_set "$env_file" "PANEL_DOMAIN" "$fe_domain"
    fi
    _env_set "$env_file" "APP_PORT" "3000"
    _env_set "$env_file" "METRICS_PORT" "3001"
    chmod 600 "$env_file"

    (
        cd "$REMNA_PANEL_DIR"
        docker compose pull
        docker compose up -d
    )

    # Ожидаем готовности панели на 127.0.0.1:3000
    log_info "Ожидаю готовности Remnawave backend (127.0.0.1:3000)..."
    local i ready="false"
    for i in $(seq 1 45); do
        if curl -fsS --max-time 3 "http://127.0.0.1:3001/health" >/dev/null 2>&1 || \
           curl -sS --max-time 3 -o /dev/null -w '%{http_code}' "http://127.0.0.1:3000/api/auth/status" 2>/dev/null | grep -qE '^(200|401|403|404)$'; then
            ready="true"
            break
        fi
        sleep 2
    done
    [[ "$ready" == "true" ]] || die "Remnawave panel не запустилась за 90 сек. Проверьте: docker logs remnawave"
    log_ok "Панель Remnawave запущена и отвечает на 127.0.0.1:3000."
}

deploy_subscription_page() {
    local api_token="${REMNA_API_TOKEN:-}"
    [[ -n "$api_token" ]] || {
        log_warn "REMNA_API_TOKEN отсутствует — пропускаю запуск remnawave-subscription-page."
        return 0
    }

    log_step "Развёртывание Remnawave Subscription Page (127.0.0.1:3010)"
    mkdir -p "$REMNA_SUB_DIR"
    chmod 700 "$REMNA_SUB_DIR"

    local sub_prefix="${SUB_PREFIX:-}"
    sub_prefix="${sub_prefix#/}"
    sub_prefix="${sub_prefix%/}"
    if [[ "${SINGLE_DOMAIN_MODE:-false}" == "true" && -z "$sub_prefix" ]]; then
        sub_prefix="$(gen_random_path_segment 12)"
        SUB_PREFIX="$sub_prefix"
    fi

    # Определяем имя docker-сети панели (обычно remnawave-network)
    local net_name
    net_name="$(docker inspect --format '{{range $k,$v := .NetworkSettings.Networks}}{{$k}}{{end}}' remnawave 2>/dev/null | awk '{print $1}')" || true
    net_name="${net_name:-remnawave-network}"

    cat > "${REMNA_SUB_DIR}/.env" <<EOF
APP_PORT=3010
REMNAWAVE_PANEL_URL=http://remnawave:3000
REMNAWAVE_API_TOKEN=${api_token}
CUSTOM_SUB_PREFIX=${sub_prefix}
MARZBAN_LEGACY_LINK_ENABLED=false
EOF
    chmod 600 "${REMNA_SUB_DIR}/.env"

    cat > "${REMNA_SUB_DIR}/docker-compose.yml" <<EOF
services:
  remnawave-subscription-page:
    image: remnawave/subscription-page:latest
    container_name: remnawave-subscription-page
    hostname: remnawave-subscription-page
    restart: always
    env_file:
      - .env
    ports:
      - '127.0.0.1:3010:3010'
    networks:
      - ${net_name}

networks:
  ${net_name}:
    external: true
EOF

    (
        cd "$REMNA_SUB_DIR"
        docker compose pull -q
        docker compose up -d --force-recreate
    )
    log_ok "Subscription Page запущен на 127.0.0.1:3010 (сжатие Gzip включено в Nginx)."
}

deploy_remnanode() {
    local secret_key="${NODE_SECRET_KEY:-}"
    local node_port="${NODE_PORT:-2222}"
    [[ -n "$secret_key" ]] || die "NODE_SECRET_KEY не задан для remnanode."

    log_step "Развёртывание Remnanode (Xray-core: XHTTP + Hysteria2, БЕЗ Reality)"
    mkdir -p "$REMNA_NODE_DIR" "$REMNA_GEO_DIR"
    chmod 700 "$REMNA_NODE_DIR"
    ensure_xhttp_socket_dir

    # Загружаем свежие ru-geoip.dat и ru-geosite.dat (монтируем поштучно, не затирая дефолтные!)
    update_geodata_files || true

    local geo_mounts=""
    if [[ -s "${REMNA_GEO_DIR}/ru-geoip.dat" ]]; then
        geo_mounts+="      - ${REMNA_GEO_DIR}/ru-geoip.dat:/usr/local/share/xray/ru-geoip.dat:ro"$'\n'
    fi
    if [[ -s "${REMNA_GEO_DIR}/ru-geosite.dat" ]]; then
        geo_mounts+="      - ${REMNA_GEO_DIR}/ru-geosite.dat:/usr/local/share/xray/ru-geosite.dat:ro"$'\n'
    fi

    # Монтируем decoy-директорию read-only на случай выбора HY2_MASQ_TYPE="file"
    cat > "${REMNA_NODE_DIR}/.env" <<EOF
NODE_PORT=${node_port}
SECRET_KEY="${secret_key}"
EOF
    chmod 600 "${REMNA_NODE_DIR}/.env"

    cat > "${REMNA_NODE_DIR}/docker-compose.yml" <<EOF
services:
  remnanode:
    image: remnawave/node:latest
    container_name: remnanode
    hostname: remnanode
    restart: always
    network_mode: host
    cap_add:
      - NET_ADMIN
    ulimits:
      nofile:
        soft: 1048576
        hard: 1048576
    env_file:
      - .env
    volumes:
      - /etc/letsencrypt:/etc/letsencrypt:ro
      - ${XHTTP_SOCK_DIR}:${XHTTP_SOCK_DIR}
      - ${DECOY_WEB_ROOT}:${DECOY_WEB_ROOT}:ro
${geo_mounts}
EOF

    local compose_args=(-f docker-compose.yml)
    [[ -f "${REMNA_NODE_DIR}/docker-compose.xray.yml" ]] && compose_args+=(-f docker-compose.xray.yml)

    (
        cd "$REMNA_NODE_DIR"
        docker compose "${compose_args[@]}" pull -q
        docker compose "${compose_args[@]}" up -d --force-recreate
    )

    sleep 3
    if docker ps --filter "name=^/remnanode$" --filter "status=running" --format '{{.Names}}' | grep -qx 'remnanode'; then
        local xver
        xver="$(docker exec remnanode xray version 2>/dev/null | head -n1)" || xver="unknown"
        log_ok "Remnanode запущен (${xver})."
    else
        die "Remnanode не удалось запустить. Проверьте: docker logs remnanode"
    fi
}

# Проверяет сгенерированный Xray JSON реальным бинарником xray внутри remnanode
validate_xray_config_in_container() {
    local cfg_file="$1"
    if ! docker ps --format '{{.Names}}' | grep -qx 'remnanode'; then
        log_warn "remnanode не запущен — пропускаю проверку 'xray run -test'."
        return 0
    fi
    if docker exec -i remnanode xray run -test -config stdin < "$cfg_file" >/tmp/er-xray-test.log 2>&1; then
        log_ok "Конфигурация Xray-core прошла 'xray run -test' без ошибок!"
        rm -f /tmp/er-xray-test.log
        return 0
    else
        log_warn "Предупреждение 'xray run -test':"
        tail -n 15 /tmp/er-xray-test.log >&2 || true
        return 1
    fi
}

# Единый сборщик аргументов build-server-config (заполняет массив XRAY_PROFILE_ARGS)
build_xray_profile_cli_args() {
    local routing_json="$1"
    local out_file="$2"
    local use_ext="${3:-false}"
    local use_default_geosite="${4:-true}"
    local hy2_masq="${5:-${HY2_MASQ_TYPE:-proxy}}"
    local cascade_file="${6:-${CASCADE_UPSTREAMS_FILE:-}}"

    XRAY_PROFILE_ARGS=(
        build-server-config
        --routing-lists "$routing_json"
        --domain "$MAIN_DOMAIN"
        --cert "$(get_cert_fullchain)"
        --key "$(get_cert_privkey)"
        --xhttp-socket "${XHTTP_SOCK_PATH},0666"
        --xhttp-path "${XHTTP_PATH:-/assets/stream}"
        --xhttp-mode "${XHTTP_MODE:-auto}"
        --hy2-port 443
        --hy2-idle-timeout "${HY2_UDP_IDLE_TIMEOUT:-60}"
        --hy2-masq-type "$hy2_masq"
        --hy2-masq-url "http://127.0.0.1:${DECOY_INTERNAL_PORT}"
        --hy2-masq-dir "$DECOY_WEB_ROOT"
        --output "$out_file"
    )
    [[ "${ENABLE_XHTTP:-true}" == "true" ]] && XRAY_PROFILE_ARGS+=(--enable-xhttp)
    [[ "${ENABLE_HYSTERIA2:-true}" == "true" ]] && XRAY_PROFILE_ARGS+=(--enable-hysteria2)
    [[ "${BLOCK_RU_ON_SERVER:-true}" == "true" ]] && XRAY_PROFILE_ARGS+=(--block-ru)
    [[ "${BLOCK_TORRENT:-true}" == "true" ]] && XRAY_PROFILE_ARGS+=(--block-torrent)
    [[ "$use_ext" == "true" ]] && XRAY_PROFILE_ARGS+=(--use-ext-ru-geo)
    [[ "$use_default_geosite" == "true" ]] && XRAY_PROFILE_ARGS+=(--use-default-geosite)
    if [[ -n "$cascade_file" && -f "$cascade_file" ]]; then
        XRAY_PROFILE_ARGS+=(--cascade-upstreams "$cascade_file")
    fi

    # Параметры обхода белых списков / DPI (lib/whitelist.sh)
    if [[ "${WL_ANTI_DPI:-false}" == "true" ]]; then
        XRAY_PROFILE_ARGS+=(
            --wl-anti-dpi
            --wl-xpadding "${WL_XPADDING_BYTES:-100-1000}"
            --wl-sc-max-post "${WL_SC_MAX_POST_BYTES:-1000000}"
        )
    fi
    if [[ "${WL_CDN_ENABLED:-false}" == "true" && -n "${WL_CDN_XHTTP_PATH:-}" ]]; then
        XRAY_PROFILE_ARGS+=(
            --wl-cdn-xhttp-path "${WL_CDN_XHTTP_PATH}"
            --wl-cdn-xhttp-socket "${XHTTP_CDN_SOCK_PATH},0666"
        )
    fi
    if [[ "${WL_FRAGMENT:-false}" == "true" ]]; then
        XRAY_PROFILE_ARGS+=(
            --wl-fragment
            --wl-fragment-length "${WL_FRAGMENT_LENGTH:-50-100}"
            --wl-fragment-interval "${WL_FRAGMENT_INTERVAL:-10-20}"
        )
    fi
    if [[ "${WL_HY2_SALAMANDER:-false}" == "true" && -n "${WL_HY2_SALAMANDER_PASS:-}" ]]; then
        XRAY_PROFILE_ARGS+=(--hy2-salamander-pass "${WL_HY2_SALAMANDER_PASS}")
    fi
}

# Единый сборщик аргументов 'remna_api.py provision' (заполняет массив REMNA_PROVISION_ARGS)
build_remna_provision_args() {
    local api_url="$1"
    local token="$2"
    local profile_file="$3"
    local create_node="${4:-false}"
    local sync_bs_hosts="${5:-true}"

    REMNA_PROVISION_ARGS=(
        provision
        --url "$api_url"
        --token "$token"
        --profile-name "easy-remna-${MAIN_DOMAIN%%.*}"
        --profile-file "$profile_file"
        --domain "$MAIN_DOMAIN"
        --xhttp-path "${XHTTP_PATH:-/assets/stream}"
        --xhttp-mode "${XHTTP_MODE:-auto}"
        --node-name "${NODE_NAME:-Main-Node}"
        --node-address "127.0.0.1"
        --node-port "${NODE_PORT:-2222}"
        --node-country "${NODE_COUNTRY:-DE}"
        --squad-name "Default-Squad"
        --wl-xpadding "${WL_XPADDING_BYTES:-100-1000}"
        --wl-sc-max-post "${WL_SC_MAX_POST_BYTES:-500000}"
        --wl-sc-min-interval "${WL_SC_MIN_INTERVAL_MS:-30}"
    )
    [[ "$create_node" == "true" ]] && REMNA_PROVISION_ARGS+=(--create-node)
    [[ "${ENABLE_XHTTP:-true}" == "true" ]] && REMNA_PROVISION_ARGS+=(--enable-xhttp)
    [[ "${ENABLE_HYSTERIA2:-true}" == "true" ]] && REMNA_PROVISION_ARGS+=(--enable-hysteria2)
    [[ "$sync_bs_hosts" == "true" ]] && REMNA_PROVISION_ARGS+=(--wl-sync-bs-hosts)

    # Отдельный Anti-DPI connection в подписке (по умолчанию включён в режиме anti-dpi)
    local want_antidpi="${WL_SUB_ANTIDPI_HOST:-}"
    if [[ -z "$want_antidpi" && "${WL_MODE:-off}" == "anti-dpi" && "${WL_ANTI_DPI:-false}" == "true" ]]; then
        want_antidpi="true"
    fi
    [[ "$want_antidpi" == "true" && "${WL_ANTI_DPI:-false}" == "true" ]] && REMNA_PROVISION_ARGS+=(--wl-antidpi-host)

    # Отдельный(ые) CDN connection(ы) обхода БС в подписке
    if [[ "${WL_CDN_ENABLED:-false}" == "true" && -n "${WL_CDN_XHTTP_PATH:-}" ]]; then
        REMNA_PROVISION_ARGS+=(--wl-cdn-xhttp-path "${WL_CDN_XHTTP_PATH}")
        [[ -n "${WL_CDN_DOMAIN:-}" ]] && REMNA_PROVISION_ARGS+=(--wl-cdn-domain "${WL_CDN_DOMAIN}")
        [[ -n "${WL_CDN_SNI:-}" ]] && REMNA_PROVISION_ARGS+=(--wl-cdn-sni "${WL_CDN_SNI}")
        [[ -n "${WL_CDN_HOST_HEADER:-}" ]] && REMNA_PROVISION_ARGS+=(--wl-cdn-host-header "${WL_CDN_HOST_HEADER}")
        [[ -n "${WL_CDN_PROVIDER:-}" ]] && REMNA_PROVISION_ARGS+=(--wl-cdn-provider "${WL_CDN_PROVIDER}")
        [[ -n "${WL_DOWNLOAD_DOMAIN:-}" ]] && REMNA_PROVISION_ARGS+=(--wl-download-domain "${WL_DOWNLOAD_DOMAIN}")
        [[ -n "${WL_DOWNLOAD_PATH:-}" ]] && REMNA_PROVISION_ARGS+=(--wl-download-path "${WL_DOWNLOAD_PATH}")
        local _cdn_ff="${WL_CDN_FRONTS_FILE:-${EASY_REMNA_ETC}/cdn-fronts.json}"
        [[ -f "$_cdn_ff" ]] && REMNA_PROVISION_ARGS+=(--wl-cdn-fronts "$_cdn_ff")
        [[ "${WL_SUB_SEPARATE_SQUAD:-false}" == "true" ]] && REMNA_PROVISION_ARGS+=(--wl-separate-squad)
    fi
}

# Единый сборщик аргументов 'remna_api.py push-client-templates' (заполняет массив REMNA_TPL_ARGS)
build_remna_tpl_args() {
    local routing_json="$1"
    local out_dir="$2"
    local api_url="${3:-}"
    local token="${4:-}"

    REMNA_TPL_ARGS=(
        push-client-templates
        --routing-lists "$routing_json"
        --server-domain "$MAIN_DOMAIN"
        --node-country "${NODE_COUNTRY:-DE}"
        --out-dir "$out_dir"
        --xhttp-path "${WL_CDN_XHTTP_PATH:-${XHTTP_PATH:-/assets/stream}}"
        --direct-xhttp-path "${XHTTP_PATH:-/assets/stream}"
    )
    [[ -n "$api_url" && -n "$token" ]] && REMNA_TPL_ARGS+=(--url "$api_url" --token "$token")
    if [[ "${WL_ANTI_DPI:-false}" == "true" ]]; then
        REMNA_TPL_ARGS+=(
            --wl-anti-dpi
            --wl-xpadding "${WL_XPADDING_BYTES:-100-1000}"
            --wl-sc-max-post "${WL_SC_MAX_POST_BYTES:-1000000}"
            --wl-sc-min-interval "${WL_SC_MIN_INTERVAL_MS:-30}"
        )
        local want_antidpi="${WL_SUB_ANTIDPI_HOST:-}"
        [[ -z "$want_antidpi" && "${WL_MODE:-off}" == "anti-dpi" ]] && want_antidpi="true"
        [[ "$want_antidpi" == "true" ]] && REMNA_TPL_ARGS+=(--wl-antidpi-host)
    fi
    if [[ "${WL_FRAGMENT:-false}" == "true" ]]; then
        REMNA_TPL_ARGS+=(
            --wl-fragment
            --wl-fragment-length "${WL_FRAGMENT_LENGTH:-50-100}"
            --wl-fragment-interval "${WL_FRAGMENT_INTERVAL:-10-20}"
        )
    fi
    [[ -n "${WL_DOWNLOAD_DOMAIN:-}" ]] && REMNA_TPL_ARGS+=(--wl-download-domain "${WL_DOWNLOAD_DOMAIN}")
    [[ -n "${WL_DOWNLOAD_PATH:-}" ]] && REMNA_TPL_ARGS+=(--wl-download-path "${WL_DOWNLOAD_PATH}")
    if [[ "${WL_CDN_ENABLED:-false}" == "true" ]]; then
        [[ -n "${WL_CDN_DOMAIN:-}" ]] && REMNA_TPL_ARGS+=(--wl-cdn-domain "${WL_CDN_DOMAIN}")
        [[ -n "${WL_CDN_PROVIDER:-}" ]] && REMNA_TPL_ARGS+=(--wl-cdn-provider "${WL_CDN_PROVIDER}")
        local _tpl_ff="${WL_CDN_FRONTS_FILE:-${EASY_REMNA_ETC}/cdn-fronts.json}"
        [[ -f "$_tpl_ff" ]] && REMNA_TPL_ARGS+=(--wl-cdn-fronts "$_tpl_ff")
    fi
}

# Полная автоматическая инициализация панели, профиля, ноды, хостов, сквада и клиентских шаблонов через API
bootstrap_remnawave_via_api() {
    log_step "Автонастройка Remnawave через REST API (XHTTP + Hysteria2, без Reality, RU + MAX routing)"

    local api_url="http://127.0.0.1:3000"
    local routing_json="${SCRIPT_DIR}/config/routing-lists.json"
    [[ -f "$routing_json" ]] || routing_json="${EASY_REMNA_HOME}/config/routing-lists.json"
    mkdir -p "$CLIENT_TEMPLATES_DIR"

    local has_ext_geo="false"
    if [[ -s "${REMNA_GEO_DIR}/ru-geoip.dat" && -s "${REMNA_GEO_DIR}/ru-geosite.dat" ]]; then
        has_ext_geo="true"
    fi

    # 1. Регистрация супер-админа / вход + выпуск API токена + keygen для ноды
    [[ -z "${REMNA_TOKEN_NAME:-}" ]] && REMNA_TOKEN_NAME="tok-$(gen_hex 4)"
    local boot_out
    boot_out="$(python3 "${SCRIPT_DIR}/tools/remna_api.py" bootstrap-auth \
        --url "$api_url" \
        --username "${ADMIN_USER}" \
        --password "${ADMIN_PASSWORD}" \
        --token-name "${REMNA_TOKEN_NAME}" \
        ${REMNA_API_TOKEN:+--existing-token "$REMNA_API_TOKEN"})"

    REMNA_API_TOKEN="$(jq -r '.api_token' <<< "$boot_out")"
    NODE_SECRET_KEY="$(jq -r '.node_secret_key // empty' <<< "$boot_out")"
    REMNA_API_URL="$api_url"
    [[ -n "$REMNA_API_TOKEN" && "$REMNA_API_TOKEN" != "null" ]] || die "Не удалось получить API-токен Remnawave."
    save_config
    log_ok "Авторизация и API-токен Remnawave настроены."

    # 2. Запускаем Subscription Page
    deploy_subscription_page

    # 3. Если роль single — запускаем локальный remnanode (ДО валидации Xray JSON, чтобы проверить его живым бинарником!)
    if [[ "${ROLE:-single}" == "single" && -n "$NODE_SECRET_KEY" ]]; then
        deploy_remnanode
        # Опционально подтягиваем самый свежий релиз Xray-core
        if [[ "${AUTO_UPDATE_XRAY_BINARY:-true}" == "true" ]]; then
            update_xray_core_binary || true
        fi
    fi

    # 4. Генерируем серверный Xray JSON (с живой проверкой xray run -test и безопасным фоллбэком geosite/masq)
    local generated_profile="${EASY_REMNA_ETC}/xray-profile.json"

    _build_server_profile() {
        build_xray_profile_cli_args "$routing_json" "$generated_profile" "$1" "$2" "$3"
        python3 "${SCRIPT_DIR}/tools/remna_api.py" "${XRAY_PROFILE_ARGS[@]}"
    }

    _build_server_profile "$has_ext_geo" "true" "${HY2_MASQ_TYPE:-proxy}"
    if [[ "${ROLE:-single}" == "single" ]] && ! validate_xray_config_in_container "$generated_profile"; then
        log_warn "Повторная генерация профиля без ext-тегов geosite (возможны отличия категорий в текущем .dat)..."
        _build_server_profile "false" "true" "${HY2_MASQ_TYPE:-proxy}"
        if ! validate_xray_config_in_container "$generated_profile"; then
            log_warn "Повторная генерация с базовыми domain/regexp/geoip:ru правилами (100% совместимость)..."
            _build_server_profile "false" "false" "${HY2_MASQ_TYPE:-proxy}"
            if ! validate_xray_config_in_container "$generated_profile"; then
                log_warn "Проверяю Hysteria2 masquerade type=file..."
                _build_server_profile "false" "false" "file"
                validate_xray_config_in_container "$generated_profile" || \
                    log_warn "Не удалось пройти xray run -test автоматически. Проверьте /tmp/er-xray-test.log и профиль в панели."
            fi
        fi
    fi

    # 5. Загружаем Config Profile, создаём/обновляем Node (для single), Hosts (вкл. отдельные БС connection'ы), Internal Squads
    local _create_node="false"
    [[ "${ROLE:-single}" == "single" ]] && _create_node="true"
    build_remna_provision_args "$api_url" "$REMNA_API_TOKEN" "$generated_profile" "$_create_node" "true"

    local prov_out
    if prov_out="$(python3 "${SCRIPT_DIR}/tools/remna_api.py" "${REMNA_PROVISION_ARGS[@]}")"; then
        CONFIG_PROFILE_UUID="$(jq -r '.profile_uuid // empty' <<< "$prov_out")"
        INTERNAL_SQUAD_UUID="$(jq -r '.squad_uuid // empty' <<< "$prov_out")"
        WL_BS_SQUAD_UUID="$(jq -r '.bs_squad_uuid // empty' <<< "$prov_out")"
        XHTTP_INBOUND_UUID="$(jq -r '.xhttp_inbound_uuid // empty' <<< "$prov_out")"
        HY2_INBOUND_UUID="$(jq -r '.hy2_inbound_uuid // empty' <<< "$prov_out")"
        save_config
        log_ok "Профиль (${CONFIG_PROFILE_UUID:-ok}), хосты и Internal Squad настроены в Remnawave."
    else
        log_warn "Автосоздание части объектов через API завершилось с предупреждением — сохранён готовый профиль: ${generated_profile}"
    fi

    # 6. Генерация и загрузка клиентских шаблонов маршрутизации
    #    (RU -> DIRECT, MAX -> BLOCK [высший приоритет!], остальное -> PROXY, DNS CDN -> 77.88.8.8)
    build_remna_tpl_args "$routing_json" "$CLIENT_TEMPLATES_DIR" "$api_url" "$REMNA_API_TOKEN"
    python3 "${SCRIPT_DIR}/tools/remna_api.py" "${REMNA_TPL_ARGS[@]}" || \
        log_warn "Не все шаблоны удалось отправить по API, но все файлы сохранены локально в ${CLIENT_TEMPLATES_DIR}."

    log_ok "Клиентские шаблоны маршрутизации (Xray JSON, Sing-box 1.12+, Mihomo YAML, Happ deep-link) готовы в ${CLIENT_TEMPLATES_DIR}."
}
