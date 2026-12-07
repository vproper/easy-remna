#!/usr/bin/env bash
# ==============================================================================
# lib/nginx.sh — установка Nginx (mainline с HTTP/2, HTTP/3 QUIC, gRPC, gzip),
#                редиректы панели/подписок, cookie-gate, XHTTP proxy,
#                отдача сайта-заглушки по HTTPS и HTTP/3 (без авторизации)
#                + лимиты для схемы fail2ban 404 -> 429 -> 503
# ==============================================================================

[[ -n "${_EASY_REMNA_NGINX_LOADED:-}" ]] && return 0
_EASY_REMNA_NGINX_LOADED=1

readonly NGINX_REDIRECTS_CONF="/etc/nginx/snippets/easy-remna-redirects.conf"
readonly NGINX_LOG_F2B="/var/log/nginx/easy-remna-access.log"

install_nginx_modern() {
    log_step "Установка Nginx с поддержкой HTTP/2, HTTP/3 (QUIC), gRPC и Gzip"

    # Проверяем, есть ли уже достаточно свежий Nginx (>= 1.25.1 для http2 on / http3 on)
    local need_repo="true"
    if command -v nginx >/dev/null 2>&1; then
        local ver
        ver="$(nginx -v 2>&1 | sed -n 's|.*nginx/\([0-9.]*\).*|\1|p')"
        if [[ -n "$ver" ]] && dpkg --compare-versions "$ver" ge "1.25.1" && nginx -V 2>&1 | grep -q 'http_v3_module'; then
            log_ok "Nginx ${ver} с модулем http_v3_module уже установлен."
            need_repo="false"
        fi
    fi

    if [[ "$need_repo" == "true" ]]; then
        export DEBIAN_FRONTEND=noninteractive
        mkdir -p /etc/apt/keyrings
        curl -fsSL https://nginx.org/keys/nginx_signing.key | gpg --dearmor --yes -o /etc/apt/keyrings/nginx-archive-keyring.gpg

        local distro="${OS_ID:-ubuntu}"
        local codename="${OS_CODENAME:-$(lsb_release -cs)}"
        if [[ "$distro" != "ubuntu" && "$distro" != "debian" ]]; then
            distro="debian"
        fi

        cat > /etc/apt/sources.list.d/nginx.list <<EOF
deb [signed-by=/etc/apt/keyrings/nginx-archive-keyring.gpg] https://nginx.org/packages/mainline/${distro} ${codename} nginx
EOF
        cat > /etc/apt/preferences.d/99nginx <<'EOF'
Package: *
Pin: origin nginx.org
Pin-Priority: 900
EOF
        apt-get update -qq
        if ! apt-get install -y -qq nginx >/dev/null 2>&1; then
            log_warn "Не удалось поставить nginx mainline из nginx.org, пробую стандартный пакет ОС..."
            rm -f /etc/apt/sources.list.d/nginx.list /etc/apt/preferences.d/99nginx
            apt-get update -qq
            apt-get install -y -qq nginx >/dev/null
        fi
    fi

    mkdir -p /etc/nginx/conf.d /etc/nginx/snippets /var/log/nginx "$ACME_WEB_ROOT" "$DECOY_WEB_ROOT"
    rm -f /etc/nginx/conf.d/default.conf /etc/nginx/sites-enabled/default 2>/dev/null || true

    # Единый системный пользователь (nginx на nginx.org, www-data на Debian/Ubuntu)
    NGINX_USER="www-data"
    if id -u nginx >/dev/null 2>&1; then
        NGINX_USER="nginx"
    fi
    export NGINX_USER

    systemctl enable nginx >/dev/null 2>&1 || true
    log_ok "Nginx установлен: $(nginx -v 2>&1)"
}

_nginx_has_http3() {
    nginx -V 2>&1 | grep -q 'http_v3_module'
}

_nginx_supports_http2_directive() {
    local ver
    ver="$(nginx -v 2>&1 | sed -n 's|.*nginx/\([0-9.]*\).*|\1|p')"
    [[ -n "$ver" ]] && dpkg --compare-versions "$ver" ge "1.25.1"
}

# Генерирует безопасную Nginx-проверку секретного заголовка от CDN (если заданы header + secret)
_nginx_origin_secret_guard() {
    local hdr="${1:-${WL_CDN_ORIGIN_HEADER:-}}"
    local sec="${2:-${WL_CDN_ORIGIN_SECRET:-}}"
    [[ -n "$hdr" && -n "$sec" ]] || return 0
    if [[ ! "$hdr" =~ ^[A-Za-z][A-Za-z0-9-]{1,40}$ ]]; then
        log_warn "WL_CDN_ORIGIN_HEADER '${hdr}' содержит недопустимые символы — проверка заголовка пропущена."
        return 0
    fi
    if [[ ! "$sec" =~ ^[A-Za-z0-9_-]{8,128}$ ]]; then
        log_warn "WL_CDN_ORIGIN_SECRET содержит недопустимые символы — проверка заголовка пропущена."
        return 0
    fi
    local ngx_var
    ngx_var="$(printf '%s' "$hdr" | tr '[:upper:]-' '[:lower:]_')"
    printf '    if ($http_%s != "%s") {\n        return 404;\n    }\n' "$ngx_var" "$sec"
}

# Генерирует location-блок XHTTP packet-up для CDN (VK Cloud, Yandex Cloud, EdgeCenter, Cloudflare и др.)
_nginx_build_cdn_xhttp_block() {
    local raw_path="$1"
    local sock_path="${2:-$XHTTP_CDN_SOCK_PATH}"
    local cdn_path="/${raw_path#/}"
    cdn_path="${cdn_path%/}"
    local guard=""
    guard="$(_nginx_origin_secret_guard)"
    [[ -n "$guard" ]] && guard="${guard}"$'\n'
    cat <<EOF

# XHTTP packet-up для CDN / reverse-proxy (VK/Yandex/EdgeCenter/Selectel/Gcore/CF — строго без кэша и gzip!)
location ^~ ${cdn_path} {
    access_log off;
    gzip off;
    keepalive_requests 10000;
${guard}    client_max_body_size 0;
    client_body_timeout 5m;
    proxy_http_version 1.1;
    proxy_buffering off;
    proxy_request_buffering off;
    proxy_cache off;
    proxy_no_cache 1;
    proxy_cache_bypass 1;
    chunked_transfer_encoding on;
    add_header Cache-Control "no-store, no-cache, must-revalidate, proxy-revalidate, max-age=0" always;
    add_header Pragma "no-cache" always;
    add_header Expires "0" always;
    add_header X-Accel-Buffering "no" always;
    proxy_read_timeout 600s;
    proxy_send_timeout 600s;
    proxy_set_header Host \$host;
    proxy_set_header X-Real-IP \$remote_addr;
    proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
    proxy_pass http://unix:${sock_path};
}
EOF
}

# Собирает уникальный список server_name для 10-main-decoy.conf (включая все CDN-фронты)
_nginx_collect_main_server_names() {
    local helper="${SCRIPT_DIR:-$EASY_REMNA_HOME}/tools/cdn_helper.py"
    [[ -f "$helper" ]] || helper="${EASY_REMNA_HOME}/tools/cdn_helper.py"
    local fronts_file="${WL_CDN_FRONTS_FILE:-${EASY_REMNA_ETC}/cdn-fronts.json}"
    local extras=("${MAIN_DOMAIN}")
    [[ "${INCLUDE_WWW:-false}" == "true" ]] && extras+=("www.${MAIN_DOMAIN}")
    if [[ "${WL_CDN_ENABLED:-false}" == "true" ]]; then
        [[ -n "${WL_CDN_DOMAIN:-}" ]] && extras+=("${WL_CDN_DOMAIN}")
        [[ -n "${WL_CDN_HOST_HEADER:-}" ]] && extras+=("${WL_CDN_HOST_HEADER}")
        [[ -n "${WL_DOWNLOAD_DOMAIN:-}" ]] && extras+=("${WL_DOWNLOAD_DOMAIN}")
        if [[ -f "$helper" && -f "$fronts_file" ]]; then
            local all_names
            all_names="$(python3 "$helper" server-names --file "$fronts_file" "${extras[@]}" 2>/dev/null || true)"
            if [[ -n "$all_names" ]]; then
                # Гарантируем, что MAIN_DOMAIN стоит первым (primary server_name)
                printf '%s' "${MAIN_DOMAIN}"
                local nm
                for nm in $all_names; do
                    [[ "$nm" != "${MAIN_DOMAIN}" ]] && printf ' %s' "$nm"
                done
                return 0
            fi
        fi
    fi
    local out="${MAIN_DOMAIN}" nm
    for nm in "${extras[@]}"; do
        if [[ "$nm" != "${MAIN_DOMAIN}" ]] && is_valid_domain "$nm"; then
            case " ${out} " in
                *" ${nm} "*) ;;
                *) out="${out} ${nm}" ;;
            esac
        fi
    done
    printf '%s' "$out"
}

configure_nginx() {
    log_step "Генерация конфигурации Nginx (HTTPS + HTTP/3, XHTTP, редиректы, cookie-gate, 404/429/503)"

    local nginx_user="www-data"
    id -u nginx >/dev/null 2>&1 && nginx_user="nginx"

    local fullchain privkey
    fullchain="$(get_cert_fullchain)"
    privkey="$(get_cert_privkey)"
    [[ -s "$fullchain" && -s "$privkey" ]] || die "SSL-сертификат не найден (${fullchain}). Сначала выполните выпуск SSL."

    local role="${ROLE:-single}"
    local has_panel="false"
    local has_node="false"
    [[ "$role" == "single" || "$role" == "panel" ]] && has_panel="true"
    [[ "$role" == "single" || "$role" == "exit" || "$role" == "entry" || "$role" == "mid" ]] && has_node="true"

    local enable_xhttp="${ENABLE_XHTTP:-true}"
    local enable_hy2="${ENABLE_HYSTERIA2:-true}"
    local xhttp_mode="${XHTTP_MODE:-auto}"
    local xhttp_path="${XHTTP_PATH:-/api/v2/stream}"
    # Убираем завершающий слэш и гарантируем ведущий
    xhttp_path="/${xhttp_path#/}"
    xhttp_path="${xhttp_path%/}"

    # Когда Hysteria2 работает на этой ноде, UDP 443 занят Xray-core Hysteria2,
    # который отдаёт наш же сайт-заглушку по HTTP/3 через masquerade -> http://127.0.0.1:8088.
    # Когда Hysteria2 отключён (или роль panel-only), Nginx сам слушает UDP 443 (QUIC/HTTP3).
    local nginx_native_h3="false"
    if [[ "$has_node" == "false" || "$enable_hy2" != "true" ]]; then
        if _nginx_has_http3; then
            nginx_native_h3="true"
            log_info "Режим HTTP/3: нативный Nginx QUIC на 443/UDP."
        else
            log_warn "Сборка Nginx без http_v3_module — HTTP/3 недоступен без Hysteria2."
        fi
    else
        log_info "Режим HTTP/3: UDP 443 обслуживает Hysteria2 (Xray-core) с HTTP/3 masquerade -> Nginx 127.0.0.1:${DECOY_INTERNAL_PORT} (идентичный сайт-заглушка без авторизации)."
    fi

    local listen_tls_v4="listen 443 ssl;"
    local listen_tls_v6="listen [::]:443 ssl;"
    local http2_line="http2 on;"
    if ! _nginx_supports_http2_directive; then
        listen_tls_v4="listen 443 ssl http2;"
        listen_tls_v6="listen [::]:443 ssl http2;"
        http2_line=""
    fi

    # Реальный IP за доверенными CDN/reverse-proxy (если включён режим whitelist cdn)
    if [[ ! -f /etc/nginx/snippets/easy-remna-realip.conf ]]; then
        printf '# Доверенные CDN/reverse-proxy не настроены\n' > /etc/nginx/snippets/easy-remna-realip.conf
    fi

    # Основной /etc/nginx/nginx.conf (gzip обязателен для Remnawave v3 subscription-page!)
    cat > /etc/nginx/nginx.conf <<EOF
user ${nginx_user};
worker_processes auto;
worker_rlimit_nofile 65535;
pid /run/nginx.pid;
error_log /var/log/nginx/error.log warn;

events {
    worker_connections 8192;
    multi_accept on;
    use epoll;
}

http {
    include       /etc/nginx/mime.types;
    default_type  application/octet-stream;
    server_tokens off;

    # Выделенный формат лога для fail2ban (чёткий IP, статус 404/429/503, метод, URI, протокол)
    log_format er_main '\$remote_addr - [\$time_local] "\$request" \$status \$body_bytes_sent "\$http_referer" "\$http_user_agent" host="\$host" proto="\$server_protocol"';
    access_log ${NGINX_LOG_F2B} er_main buffer=16k flush=2s;

    sendfile        on;
    tcp_nopush      on;
    tcp_nodelay     on;
    keepalive_timeout  65;
    keepalive_requests 1000;
    types_hash_max_size 2048;
    client_max_body_size 16M;

    # Сжатие (в Remnawave v3 subscription-page отдаёт ответы без встроенного сжатия)
    gzip on;
    gzip_vary on;
    gzip_proxied any;
    gzip_comp_level 5;
    gzip_min_length 256;
    gzip_types
        text/plain text/css text/xml text/javascript
        application/json application/javascript application/xml
        application/rss+xml application/yaml text/yaml
        image/svg+xml font/woff2;

    # Оптимизация TLS
    ssl_session_cache shared:ER_SSL:20m;
    ssl_session_timeout 1d;
    ssl_session_tickets off;
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305;
    ssl_prefer_server_ciphers off;

    # --- Зоны ограничения запросов для схемы 404 -> 429 -> 503 ---
    # 1) Общий rate-limit -> при превышении отдаёт HTTP 429
    limit_req_zone \$binary_remote_addr zone=er_general:20m rate=15r/s;
    # 2) Лимит для чувствительных маршрутов/подписок -> HTTP 429
    limit_req_zone \$binary_remote_addr zone=er_sub:10m rate=6r/s;
    # 3) Ловушка повторных 404 (эскалация 404 -> 503 при переборе страниц!)
    limit_req_zone \$binary_remote_addr zone=er_notfound:20m rate=4r/m;
    # 4) Лимит одновременных соединений -> при флуде отдаёт HTTP 503
    limit_conn_zone \$binary_remote_addr zone=er_conn:10m;

    limit_req_log_level warn;
    limit_conn_log_level warn;

    # Не редиректить порт 8088 при внутреннем проксировании Hysteria2
    port_in_redirect off;
    absolute_redirect off;

    map \$http_upgrade \$connection_upgrade {
        default upgrade;
        ''      close;
    }

    include /etc/nginx/snippets/easy-remna-realip.conf;
    include /etc/nginx/conf.d/*.conf;
}
EOF

    # SSL snippet
    cat > /etc/nginx/snippets/easy-remna-ssl.conf <<EOF
ssl_certificate     ${fullchain};
ssl_certificate_key ${privkey};
add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
add_header X-Content-Type-Options "nosniff" always;
add_header X-Frame-Options "SAMEORIGIN" always;
add_header Referrer-Policy "strict-origin-when-cross-origin" always;
add_header Alt-Svc 'h3=":443"; ma=86400' always;
EOF

    # Общие правила сайта-заглушки + ловушки сканеров + эскалация 404 -> 429 -> 503
    cat > /etc/nginx/snippets/easy-remna-decoy-common.conf <<EOF
root ${DECOY_WEB_ROOT};
index index.html;

limit_conn er_conn 40;
limit_conn_status 503;

error_page 404 =404 /404.html;
error_page 429 =429 /429.html;
error_page 503 =503 /503.html;

# Эскалация 404 -> 503 при активном переборе страниц
location = /404.html {
    internal;
    limit_req zone=er_notfound burst=8 nodelay;
    limit_req_status 503;
    root ${DECOY_WEB_ROOT};
}

location = /429.html {
    internal;
    root ${DECOY_WEB_ROOT};
}

location = /503.html {
    internal;
    root ${DECOY_WEB_ROOT};
}

# Ловушка классических уязвимостей / перебора (сразу 404 с жёстким порогом 503)
location ~* /\.(env|git|svn|htaccess|htpasswd|DS_Store|dockerenv) {
    limit_req zone=er_notfound burst=2 nodelay;
    limit_req_status 503;
    return 404;
}

location ~* ^/(wp-login\.php|wp-admin|wp-content|xmlrpc\.php|phpmyadmin|pma|adminer|cgi-bin|vendor/phpunit|actuator|console/login|solr|config\.php|backup\.sql|dump\.sql) {
    limit_req zone=er_notfound burst=2 nodelay;
    limit_req_status 503;
    return 404;
}
EOF

    # Отдельный snippet кэширования статики (подключается ТОЛЬКО на чистом домене заглушки,
    # чтобы regex-location не перехватывал .js/.css/.svg панели и страницы подписок!)
    cat > /etc/nginx/snippets/easy-remna-decoy-static.conf <<'EOF'
location ~* \.(css|js|svg|png|jpg|jpeg|webp|ico|woff2|txt|xml|json)$ {
    limit_req zone=er_general burst=60 nodelay;
    limit_req_status 429;
    expires 7d;
    add_header Cache-Control "public, max-age=604800";
    add_header Alt-Svc 'h3=":443"; ma=86400' always;
    try_files $uri =404;
}
EOF

    # Snippet для XHTTP (без rate-limit и без логов трафика, чтобы VPN-клиенты не попадали в fail2ban)
    if [[ "$has_node" == "true" && "$enable_xhttp" == "true" ]]; then
        if [[ "$xhttp_mode" == "packet-up" ]]; then
            cat > /etc/nginx/snippets/easy-remna-xhttp.conf <<EOF
location ^~ ${xhttp_path} {
    access_log off;
    client_max_body_size 0;
    client_body_timeout 5m;
    proxy_http_version 1.1;
    proxy_buffering off;
    proxy_request_buffering off;
    proxy_cache off;
    proxy_read_timeout 315s;
    proxy_send_timeout 315s;
    proxy_set_header Host \$host;
    proxy_set_header X-Real-IP \$remote_addr;
    proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
    proxy_pass http://unix:${XHTTP_SOCK_PATH};
}
EOF
        else
            # auto / stream-one / stream-up — оптимально через HTTP/2 (h2c) grpc_pass
            cat > /etc/nginx/snippets/easy-remna-xhttp.conf <<EOF
location ^~ ${xhttp_path} {
    access_log off;
    client_max_body_size 0;
    client_body_timeout 5m;
    grpc_read_timeout 315s;
    grpc_send_timeout 315s;
    grpc_socket_keepalive on;
    grpc_buffer_size 64k;
    grpc_set_header Host \$host;
    grpc_set_header X-Real-IP \$remote_addr;
    grpc_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
    grpc_pass unix:${XHTTP_SOCK_PATH};
}
EOF
        fi
    else
        printf '# XHTTP отключён\n' > /etc/nginx/snippets/easy-remna-xhttp.conf
    fi

    # Резервный путь XHTTP packet-up для CDN / WAF / reverse-proxy (обход БС)
    if [[ "$has_node" == "true" && "${WL_CDN_ENABLED:-false}" == "true" && -n "${WL_CDN_XHTTP_PATH:-}" ]]; then
        _nginx_build_cdn_xhttp_block "$WL_CDN_XHTTP_PATH" "$XHTTP_CDN_SOCK_PATH" >> /etc/nginx/snippets/easy-remna-xhttp.conf
    fi

    # Файл пользовательских редиректов (сохраняем, если уже создан)
    if [[ ! -f "$NGINX_REDIRECTS_CONF" ]]; then
        cat > "$NGINX_REDIRECTS_CONF" <<'EOF'
# Пользовательские редиректы easy-remna (управление: easy-remna nginx redirect-add/list/del)
EOF
    fi

    # Очищаем старые наши конфиги в conf.d
    rm -f /etc/nginx/conf.d/00-acme-http.conf \
          /etc/nginx/conf.d/05-default-reject.conf \
          /etc/nginx/conf.d/10-main-decoy.conf \
          /etc/nginx/conf.d/20-panel.conf \
          /etc/nginx/conf.d/30-subscription.conf \
          /etc/nginx/conf.d/90-decoy-internal-h3.conf

    # 1) HTTP (80/TCP): ACME challenge + 301 на HTTPS
    cat > /etc/nginx/conf.d/00-acme-http.conf <<EOF
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;

    location ^~ /.well-known/acme-challenge/ {
        root ${ACME_WEB_ROOT};
        default_type "text/plain";
        allow all;
    }

    location / {
        return 301 https://\$host\$request_uri;
    }
}
EOF

    # 2) Отклонение TLS-рукопожатий по голому IP / чужим SNI (не светим сертификат домена!)
    local h3_default_lines=""
    if [[ "$nginx_native_h3" == "true" ]]; then
        h3_default_lines="    listen 443 quic reuseport default_server;
    listen [::]:443 quic reuseport default_server;"
    fi
    cat > /etc/nginx/conf.d/05-default-reject.conf <<EOF
server {
    listen 443 ssl default_server;
    listen [::]:443 ssl default_server;
${h3_default_lines}
    server_name _;
    ssl_reject_handshake on;
}
EOF

    # 3) Внутренний loopback-сервер 127.0.0.1:8088 для HTTP/3 masquerade из Xray-core Hysteria2
    if [[ "$has_node" == "true" && "$enable_hy2" == "true" ]]; then
        cat > /etc/nginx/conf.d/90-decoy-internal-h3.conf <<EOF
server {
    listen 127.0.0.1:${DECOY_INTERNAL_PORT};
    server_name _;

    # Логируем отдельно (127.0.0.1 в ignoreip fail2ban, но реальный XFF можно видеть при аудите)
    set_real_ip_from 127.0.0.1;
    real_ip_header X-Forwarded-For;
    access_log /var/log/nginx/easy-remna-h3-masq.log er_main;

    root ${DECOY_WEB_ROOT};
    index index.html;

    add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;
    add_header Alt-Svc 'h3=":443"; ma=86400' always;

    error_page 404 =404 /404.html;
    location = /404.html { internal; root ${DECOY_WEB_ROOT}; }

    location ~* /\.(env|git|svn|htaccess|htpasswd|DS_Store) {
        return 404;
    }

    location / {
        try_files \$uri \$uri.html \$uri/ =404;
    }
}
EOF
    fi

    # Подготовка строк для нативного HTTP/3 (если Hysteria2 отключён)
    local h3_vhost_lines=""
    if [[ "$nginx_native_h3" == "true" ]]; then
        h3_vhost_lines="    listen 443 quic;
    listen [::]:443 quic;
    http3 on;
    quic_retry on;"
    fi

    local main_server_names
    main_server_names="$(_nginx_collect_main_server_names)"

    local panel_cookie_name="${PANEL_COOKIE_NAME:-}"
    [[ -z "$panel_cookie_name" ]] && panel_cookie_name="$(gen_random_ident "s" 10)" && PANEL_COOKIE_NAME="$panel_cookie_name"
    local panel_secret="${PANEL_SECRET_KEY:-}"
    [[ -z "$panel_secret" ]] && panel_secret="$(gen_alnum 28)" && PANEL_SECRET_KEY="$panel_secret"
    local panel_secret_param="${PANEL_SECRET_PARAM:-}"
    [[ -z "$panel_secret_param" ]] && panel_secret_param="$(gen_random_ident "k" 10)" && PANEL_SECRET_PARAM="$panel_secret_param"

    local panel_redir="${PANEL_REDIRECT_PATH:-}"
    panel_redir="${panel_redir#/}"
    panel_redir="${panel_redir%/}"
    if [[ -z "$panel_redir" && "$has_panel" == "true" ]]; then
        panel_redir="$(gen_random_path_segment 12)"
        PANEL_REDIRECT_PATH="$panel_redir"
    fi

    local panel_logout="${PANEL_LOGOUT_PATH:-}"
    panel_logout="${panel_logout#/}"
    panel_logout="${panel_logout%/}"
    if [[ -z "$panel_logout" && "$has_panel" == "true" ]]; then
        panel_logout="$(gen_random_path_segment 12)"
        PANEL_LOGOUT_PATH="$panel_logout"
    fi

    local sub_prefix="${SUB_PREFIX:-}"
    sub_prefix="${sub_prefix#/}"
    sub_prefix="${sub_prefix%/}"

    local sub_redir="${SUB_REDIRECT_PATH:-}"
    sub_redir="${sub_redir#/}"
    sub_redir="${sub_redir%/}"
    if [[ -z "$sub_redir" && "$has_panel" == "true" && "${SINGLE_DOMAIN_MODE:-false}" != "true" ]]; then
        sub_redir="$(gen_random_path_segment 12)"
        SUB_REDIRECT_PATH="$sub_redir"
    fi

    # 4) Конфигурация в зависимости от SINGLE_DOMAIN_MODE и наличия панели
    if [[ "$has_panel" == "true" && "${SINGLE_DOMAIN_MODE:-false}" == "true" ]]; then
        # --- РЕЖИМ ОДНОГО ДОМЕНА (main + panel cookie-gate + sub prefix + xhttp + decoy) ---
        local sub_loc_prefix="$sub_prefix"
        if [[ -z "$sub_loc_prefix" ]]; then
            sub_loc_prefix="$(gen_random_path_segment 12)"
            SUB_PREFIX="$sub_loc_prefix"
        fi
        cat > /etc/nginx/conf.d/10-main-decoy.conf <<EOF
upstream remnawave_panel {
    server 127.0.0.1:3000;
    keepalive 32;
}

upstream remnawave_sub {
    server 127.0.0.1:3010;
    keepalive 16;
}

map \$cookie_${panel_cookie_name} \$er_panel_auth {
    default 0;
    "${panel_secret}" 1;
}

server {
    ${listen_tls_v4}
    ${listen_tls_v6}
    ${http2_line}
${h3_vhost_lines}
    server_name ${main_server_names};

    include /etc/nginx/snippets/easy-remna-ssl.conf;
    include /etc/nginx/snippets/easy-remna-xhttp.conf;
    include /etc/nginx/snippets/easy-remna-redirects.conf;
    include /etc/nginx/snippets/easy-remna-decoy-common.conf;

    # Секретный вход в панель -> выставляет HttpOnly cookie и редиректит на /auth/login
    location = /${panel_redir} {
        limit_req zone=er_sub burst=5 nodelay;
        limit_req_status 429;
        add_header Set-Cookie "${panel_cookie_name}=${panel_secret}; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=2592000" always;
        return 302 /auth/login;
    }

    # Секретный выход (сброс cookie -> снова сайт-заглушка)
    location = /${panel_logout} {
        add_header Set-Cookie "${panel_cookie_name}=; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=0" always;
        return 302 /;
    }

    # Подписки по случайному префиксу /${sub_loc_prefix}/...
    location ^~ /${sub_loc_prefix}/ {
        limit_req zone=er_sub burst=20 nodelay;
        limit_req_status 429;
        add_header Cache-Control "no-store, no-cache, must-revalidate, max-age=0" always;
        add_header Pragma "no-cache" always;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$connection_upgrade;
        proxy_pass http://remnawave_sub;
    }

    # Встроенный /api/sub доступен клиентам подписок напрямую
    location ^~ /api/sub/ {
        limit_req zone=er_sub burst=20 nodelay;
        limit_req_status 429;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_pass http://remnawave_panel;
    }

    location @panel_backend {
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$connection_upgrade;
        proxy_buffering off;
        proxy_pass http://remnawave_panel;
    }

    # Без cookie отдаём многостраничный сайт-заглушку без авторизации
    location / {
        error_page 418 = @panel_backend;
        if (\$arg_${panel_secret_param} = "${panel_secret}") {
            add_header Set-Cookie "${panel_cookie_name}=${panel_secret}; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=2592000" always;
            return 302 \$uri;
        }
        if (\$er_panel_auth = 1) {
            return 418;
        }
        limit_req zone=er_general burst=35 nodelay;
        limit_req_status 429;
        try_files \$uri \$uri.html \$uri/ =404;
    }
}
EOF
    else
        # --- РЕЖИМ ВЫДЕЛЕННЫХ ДОМЕНОВ (рекомендуемый документацией Remnawave) ---
        local panel_redir_block=""
        local sub_redir_block=""
        if [[ "$has_panel" == "true" ]]; then
            if [[ -n "$panel_redir" ]]; then
                if [[ "${PANEL_COOKIE_GATE:-true}" == "true" ]]; then
                    panel_redir_block="    # Короткий случайный редирект на панель со стелс-ключом
    location = /${panel_redir} {
        limit_req zone=er_sub burst=5 nodelay;
        limit_req_status 429;
        return 302 https://${PANEL_DOMAIN}/auth/login?${panel_secret_param}=${panel_secret};
    }"
                else
                    panel_redir_block="    # Короткий случайный редирект на панель
    location = /${panel_redir} {
        limit_req zone=er_sub burst=5 nodelay;
        limit_req_status 429;
        return 302 https://${PANEL_DOMAIN}/;
    }"
                fi
            fi

            if [[ -n "$sub_redir" && "${SUB_DOMAIN}" != "${MAIN_DOMAIN}" ]]; then
                local target_sub_base="https://${SUB_DOMAIN}"
                [[ -n "$sub_prefix" ]] && target_sub_base="${target_sub_base}/${sub_prefix}"
                sub_redir_block="    # Короткий случайный редирект ссылок подписок -> ${SUB_DOMAIN}
    location ~ ^/${sub_redir}/([A-Za-z0-9_-]+)(/.*)?\$ {
        limit_req zone=er_sub burst=20 nodelay;
        limit_req_status 429;
        return 302 ${target_sub_base}/\$1\$2\$is_args\$args;
    }"
            fi

            # Опциональное зеркало подписок через белый CDN (обновление подписок в режиме БС!)
            if [[ "${WL_CDN_ENABLED:-false}" == "true" && "${WL_CDN_PROXY_SUB:-false}" == "true" && -n "$sub_prefix" ]]; then
                local sub_guard=""
                sub_guard="$(_nginx_origin_secret_guard)"
                [[ -n "$sub_guard" ]] && sub_guard="$(printf '%s\n' "$sub_guard" | sed 's/^/    /')"$'\n'
                sub_redir_block="${sub_redir_block}

    # Зеркало подписок через CDN (strict no-cache, чтобы клиенты за БС могли обновлять подписки)
    location ^~ /${sub_prefix}/ {
${sub_guard}        limit_req zone=er_sub burst=25 nodelay;
        limit_req_status 429;
        add_header Cache-Control \"no-store, no-cache, must-revalidate, max-age=0\" always;
        add_header Pragma \"no-cache\" always;
        proxy_http_version 1.1;
        proxy_cache off;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_pass http://127.0.0.1:3010;
    }"
            fi
        fi

        # 4a) Основной домен (сайт-заглушка без авторизации + XHTTP + редиректы)
        cat > /etc/nginx/conf.d/10-main-decoy.conf <<EOF
server {
    ${listen_tls_v4}
    ${listen_tls_v6}
    ${http2_line}
${h3_vhost_lines}
    server_name ${main_server_names};

    include /etc/nginx/snippets/easy-remna-ssl.conf;
    include /etc/nginx/snippets/easy-remna-xhttp.conf;
    include /etc/nginx/snippets/easy-remna-redirects.conf;
    include /etc/nginx/snippets/easy-remna-decoy-common.conf;
    include /etc/nginx/snippets/easy-remna-decoy-static.conf;

${panel_redir_block}

${sub_redir_block}

    # Многостраничный сайт-заглушка (отдаётся без авторизации по HTTPS и HTTP/3)
    location / {
        limit_req zone=er_general burst=35 nodelay;
        limit_req_status 429;
        try_files \$uri \$uri.html \$uri/ =404;
    }
}
EOF

        # 4b) Поддомен панели Remnawave
        if [[ "$has_panel" == "true" ]]; then
            if [[ "${PANEL_COOKIE_GATE:-true}" == "true" ]]; then
                cat > /etc/nginx/conf.d/20-panel.conf <<EOF
upstream remnawave_panel {
    server 127.0.0.1:3000;
    keepalive 32;
}

map \$cookie_${panel_cookie_name} \$er_panel_auth {
    default 0;
    "${panel_secret}" 1;
}

server {
    ${listen_tls_v4}
    ${listen_tls_v6}
    ${http2_line}
${h3_vhost_lines}
    server_name ${PANEL_DOMAIN};

    include /etc/nginx/snippets/easy-remna-ssl.conf;
    include /etc/nginx/snippets/easy-remna-decoy-common.conf;

    # Сброс cookie-gate (случайный путь)
    location = /${panel_logout} {
        add_header Set-Cookie "${panel_cookie_name}=; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=0" always;
        return 302 /;
    }

    # Legacy/прямые подписки /api/sub/ пропускаем без cookie
    location ^~ /api/sub/ {
        limit_req zone=er_sub burst=20 nodelay;
        limit_req_status 429;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_pass http://remnawave_panel;
    }

    # Вход по API Bearer-токену (для ботов/скриптов/миграции)
    location ^~ /api/ {
        error_page 418 = @panel_backend;
        if (\$http_authorization ~* "^Bearer ") {
            return 418;
        }
        if (\$er_panel_auth = 1) {
            return 418;
        }
        limit_req zone=er_notfound burst=6 nodelay;
        limit_req_status 503;
        return 404;
    }

    location @panel_backend {
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$connection_upgrade;
        proxy_buffering off;
        proxy_pass http://remnawave_panel;
    }

    # Без секретной cookie отдаём сайт-заглушку без авторизации
    location / {
        error_page 418 = @panel_backend;
        if (\$arg_${panel_secret_param} = "${panel_secret}") {
            add_header Set-Cookie "${panel_cookie_name}=${panel_secret}; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=2592000" always;
            return 302 \$uri;
        }
        if (\$er_panel_auth = 1) {
            return 418;
        }
        limit_req zone=er_general burst=35 nodelay;
        limit_req_status 429;
        try_files \$uri \$uri.html \$uri/ =404;
    }
}
EOF
            else
                cat > /etc/nginx/conf.d/20-panel.conf <<EOF
upstream remnawave_panel {
    server 127.0.0.1:3000;
    keepalive 32;
}

server {
    ${listen_tls_v4}
    ${listen_tls_v6}
    ${http2_line}
${h3_vhost_lines}
    server_name ${PANEL_DOMAIN};

    include /etc/nginx/snippets/easy-remna-ssl.conf;

    location / {
        limit_req zone=er_general burst=40 nodelay;
        limit_req_status 429;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$connection_upgrade;
        proxy_buffering off;
        proxy_pass http://remnawave_panel;
    }
}
EOF
            fi

            # 4c) Поддомен подписок (remnawave-subscription-page с gzip + заглушка на корне '/')
            if [[ "${SUB_DOMAIN}" != "${PANEL_DOMAIN}" ]]; then
                local sub_proxy_block=""
                if [[ -n "$sub_prefix" ]]; then
                    sub_proxy_block="    # Страница подписок и конфиги клиентов
    location ^~ /${sub_prefix}/ {
        limit_req zone=er_sub burst=25 nodelay;
        limit_req_status 429;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$connection_upgrade;
        proxy_pass http://remnawave_sub;
    }

    # Ассеты сайта-заглушки (не конфликтуют с хэшированными бандлами страницы подписок)
    location = /assets/style.css { try_files \$uri =404; expires 7d; }
    location = /assets/app.js    { try_files \$uri =404; expires 7d; }
    location = /favicon.svg      { try_files \$uri =404; expires 7d; }
    location = /manifest.json    { try_files \$uri =404; expires 7d; }

    # Ресурсы Next/Vite/static страницы подписок
    location ~ ^/(?:(_next|assets|api)/|favicon\.ico\$) {
        limit_req zone=er_general burst=40 nodelay;
        limit_req_status 429;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_pass http://remnawave_sub;
    }

    # Все остальные пути (включая '/') -> сайт-заглушка без авторизации
    location / {
        limit_req zone=er_general burst=35 nodelay;
        limit_req_status 429;
        try_files \$uri \$uri.html \$uri/ =404;
    }"
                else
                    sub_proxy_block="    # Ассеты и корень '/' отдают сайт-заглушку без авторизации
    location = /assets/style.css { try_files \$uri =404; expires 7d; }
    location = /assets/app.js    { try_files \$uri =404; expires 7d; }
    location = /favicon.svg      { try_files \$uri =404; expires 7d; }
    location = /manifest.json    { try_files \$uri =404; expires 7d; }
    location = / {
        limit_req zone=er_general burst=35 nodelay;
        limit_req_status 429;
        try_files /index.html =404;
    }

    location / {
        limit_req zone=er_sub burst=25 nodelay;
        limit_req_status 429;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$connection_upgrade;
        proxy_pass http://remnawave_sub;
    }"
                fi

                cat > /etc/nginx/conf.d/30-subscription.conf <<EOF
upstream remnawave_sub {
    server 127.0.0.1:3010;
    keepalive 16;
}

server {
    ${listen_tls_v4}
    ${listen_tls_v6}
    ${http2_line}
${h3_vhost_lines}
    server_name ${SUB_DOMAIN};

    include /etc/nginx/snippets/easy-remna-ssl.conf;
    include /etc/nginx/snippets/easy-remna-decoy-common.conf;

${sub_proxy_block}
}
EOF
            fi
        fi
    fi

    # Подготавливаем лог-файлы до старта fail2ban
    touch "$NGINX_LOG_F2B" /var/log/nginx/easy-remna-h3-masq.log
    chown "${nginx_user}:${nginx_user}" "$NGINX_LOG_F2B" /var/log/nginx/easy-remna-h3-masq.log 2>/dev/null || true

    # Logrotate для наших логов
    cat > /etc/logrotate.d/easy-remna-nginx <<EOF
/var/log/nginx/easy-remna-*.log {
    daily
    missingok
    rotate 14
    compress
    delaycompress
    notifempty
    create 0640 ${nginx_user} adm
    sharedscripts
    postrotate
        [ -s /run/nginx.pid ] && kill -USR1 \$(cat /run/nginx.pid)
    endscript
}
EOF

    nginx -t || die "Ошибка валидации конфигурации Nginx (nginx -t)."
    if systemctl is-active --quiet nginx; then
        systemctl reload nginx
    else
        systemctl start nginx
    fi
    log_ok "Nginx настроен и запущен."
}

# Управление пользовательскими редиректами (ссылки панели, подписок, старые URL)
nginx_redirect_add() {
    local from_path="$1"
    local to_url="$2"
    local code="${3:-302}"
    [[ -n "$from_path" && -n "$to_url" ]] || die "Использование: nginx redirect-add </from> <https://target> [301|302]"
    [[ "$code" == "301" || "$code" == "302" ]] || die "Код редиректа должен быть 301 или 302."
    from_path="/${from_path#/}"

    mkdir -p "$(dirname "$NGINX_REDIRECTS_CONF")"
    touch "$NGINX_REDIRECTS_CONF"

    # Удаляем прежний блок для того же пути, если был
    nginx_redirect_del "$from_path" "quiet" || true

    cat >> "$NGINX_REDIRECTS_CONF" <<EOF
# BEGIN_REDIR ${from_path}
location = ${from_path} {
    return ${code} ${to_url};
}
# END_REDIR ${from_path}
EOF
    if nginx -t; then
        systemctl reload nginx
        log_ok "Редирект добавлен: ${from_path} -> ${to_url} (${code})"
    else
        nginx_redirect_del "$from_path" "quiet" || true
        die "Некорректное правило редиректа; изменения откачены."
    fi
}

nginx_redirect_del() {
    local from_path="$1"
    local quiet="${2:-}"
    from_path="/${from_path#/}"
    [[ -f "$NGINX_REDIRECTS_CONF" ]] || return 0
    python3 - "$NGINX_REDIRECTS_CONF" "$from_path" <<'PYEOF'
import sys, re
from pathlib import Path
p = Path(sys.argv[1])
target = re.escape(sys.argv[2])
txt = p.read_text(encoding="utf-8")
new_txt = re.sub(rf"# BEGIN_REDIR {target}\n.*?# END_REDIR {target}\n?", "", txt, flags=re.S)
p.write_text(new_txt, encoding="utf-8")
PYEOF
    if [[ "$quiet" != "quiet" ]]; then
        nginx -t && systemctl reload nginx
        log_ok "Редирект удалён: ${from_path}"
    fi
}

nginx_redirect_list() {
    printf '%b=== Пользовательские редиректы (%s) ===%b\n' "$C_BOLD" "$NGINX_REDIRECTS_CONF" "$C_RESET"
    if [[ -f "$NGINX_REDIRECTS_CONF" ]]; then
        cat "$NGINX_REDIRECTS_CONF"
    else
        echo "(пусто)"
    fi
}
