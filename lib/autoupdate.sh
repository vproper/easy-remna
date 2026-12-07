#!/usr/bin/env bash
# ==============================================================================
# lib/autoupdate.sh — автообновление панели Remnawave, subscription-page,
#                     remnanode, Xray-core (с проверкой SHA256 и откатом) и geodata
# ==============================================================================

[[ -n "${_EASY_REMNA_AUTOUPDATE_LOADED:-}" ]] && return 0
_EASY_REMNA_AUTOUPDATE_LOADED=1

readonly UPDATE_BIN="/usr/local/sbin/easy-remna-autoupdate"

# Скачивает и проверяет свежие ru-geoip.dat / ru-geosite.dat (runetfreedom)
update_geodata_files() {
    local routing_json="${SCRIPT_DIR}/config/routing-lists.json"
    [[ -f "$routing_json" ]] || routing_json="${EASY_REMNA_HOME}/config/routing-lists.json"
    [[ -f "$routing_json" ]] || die "Не найден routing-lists.json"

    mkdir -p "$REMNA_GEO_DIR"

    local geoip_url geosite_url geoip_sha_url geosite_sha_url
    geoip_url="$(jq -r '.geodata_sources.xray_geoip_ru_url' "$routing_json")"
    geosite_url="$(jq -r '.geodata_sources.xray_geosite_ru_url' "$routing_json")"
    geoip_sha_url="$(jq -r '.geodata_sources.xray_geoip_ru_sha256_url' "$routing_json")"
    geosite_sha_url="$(jq -r '.geodata_sources.xray_geosite_ru_sha256_url' "$routing_json")"

    local changed="false"
    _fetch_dat() {
        local url="$1" sha_url="$2" dst="$3"
        local tmp_file tmp_sha
        tmp_file="$(mktemp)"
        tmp_sha="$(mktemp)"
        if ! curl -fsSL --retry 3 --max-time 60 -o "$tmp_file" "$url"; then
            rm -f "$tmp_file" "$tmp_sha"
            log_warn "Не удалось скачать ${url}"
            return 1
        fi
        # Минимальная проверка размера (> 50 KB)
        local sz
        sz="$(wc -c < "$tmp_file" | tr -d ' ')"
        if (( sz < 51200 )); then
            rm -f "$tmp_file" "$tmp_sha"
            log_warn "Подозрительно маленький файл geodata (${sz} байт): ${url}"
            return 1
        fi
        # Проверка SHA256 если контрольная сумма доступна
        if [[ -n "$sha_url" && "$sha_url" != "null" ]] && curl -fsSL --max-time 20 -o "$tmp_sha" "$sha_url" 2>/dev/null; then
            local expected actual
            expected="$(awk '{print tolower($1); exit}' "$tmp_sha")"
            actual="$(sha256sum "$tmp_file" | awk '{print tolower($1)}')"
            if [[ "$expected" =~ ^[a-f0-9]{64}$ && "$expected" != "$actual" ]]; then
                rm -f "$tmp_file" "$tmp_sha"
                log_warn "Несовпадение SHA256 для ${dst}: expected=${expected}, actual=${actual}"
                return 1
            fi
        fi
        local old_hash="" new_hash
        [[ -f "$dst" ]] && old_hash="$(sha256sum "$dst" | awk '{print $1}')"
        new_hash="$(sha256sum "$tmp_file" | awk '{print $1}')"
        if [[ "$old_hash" != "$new_hash" ]]; then
            mv -f "$tmp_file" "$dst"
            chmod 644 "$dst"
            changed="true"
            log_ok "Обновлён файл geodata: ${dst} (${sz} байт)"
        else
            rm -f "$tmp_file"
            log_info "Файл geodata актуален: ${dst}"
        fi
        rm -f "$tmp_sha"
        return 0
    }

    _fetch_dat "$geoip_url" "$geoip_sha_url" "${REMNA_GEO_DIR}/ru-geoip.dat" || true
    _fetch_dat "$geosite_url" "$geosite_sha_url" "${REMNA_GEO_DIR}/ru-geosite.dat" || true

    [[ "$changed" == "true" ]] && return 0 || return 2
}

# Обновление бинарника Xray-core до последнего стабильного релиза XTLS/Xray-core
# (только если релиз новее встроенного в remnanode, с проверкой SHA256 и откатом)
update_xray_core_binary() {
    [[ -d "$REMNA_NODE_DIR" ]] || return 0
    log_info "Проверка обновлений Xray-core (XTLS/Xray-core)..."

    local arch_zip
    case "$(uname -m)" in
        x86_64|amd64)  arch_zip="Xray-linux-64.zip" ;;
        aarch64|arm64) arch_zip="Xray-linux-arm64-v8a.zip" ;;
        *)
            log_warn "Неподдерживаемая архитектура $(uname -m) для ручного обновления Xray-core; используется встроенный в remnanode."
            return 0
            ;;
    esac

    local release_json latest_tag latest_ver
    release_json="$(curl -fsSL --max-time 20 "https://api.github.com/repos/XTLS/Xray-core/releases/latest" 2>/dev/null)" || {
        log_warn "Не удалось запросить GitHub API для Xray-core."
        return 0
    }
    latest_tag="$(jq -r '.tag_name // empty' <<< "$release_json")"
    [[ -n "$latest_tag" ]] || return 0
    latest_ver="${latest_tag#v}"

    # Текущая версия внутри работающего remnanode
    local current_ver=""
    if docker ps --format '{{.Names}}' | grep -qx 'remnanode'; then
        current_ver="$(docker exec remnanode xray version 2>/dev/null | awk 'NR==1{print $2}' | tr -d 'v')" || true
    fi

    if [[ -n "$current_ver" ]] && dpkg --compare-versions "$current_ver" ge "$latest_ver" 2>/dev/null; then
        log_ok "Xray-core уже актуален: v${current_ver} (последний релиз: v${latest_ver})."
        return 0
    fi

    log_info "Доступен новый Xray-core: v${latest_ver} (текущий: v${current_ver:-unknown}). Скачиваю..."
    local dl_url dgst_url tmp_dir
    dl_url="https://github.com/XTLS/Xray-core/releases/download/${latest_tag}/${arch_zip}"
    dgst_url="${dl_url}.dgst"
    tmp_dir="$(mktemp -d)"

    if ! curl -fsSL --retry 3 --max-time 120 -o "${tmp_dir}/${arch_zip}" "$dl_url"; then
        rm -rf "$tmp_dir"
        log_warn "Не удалось скачать ${dl_url}."
        return 1
    fi

    # Проверка SHA256 по .dgst (XTLS публикует строку 'SHA2-256= <hash>')
    if curl -fsSL --max-time 20 -o "${tmp_dir}/xray.dgst" "$dgst_url" 2>/dev/null; then
        local expected actual
        expected="$(sed -n 's/^SHA2-256=[[:space:]]*\([a-fA-F0-9]\{64\}\).*/\1/p' "${tmp_dir}/xray.dgst" | tr '[:upper:]' '[:lower:]' | head -n1)"
        actual="$(sha256sum "${tmp_dir}/${arch_zip}" | awk '{print tolower($1)}')"
        if [[ -n "$expected" && "$expected" != "$actual" ]]; then
            rm -rf "$tmp_dir"
            log_err "КРИТИЧНО: не совпал SHA256 для Xray-core ${latest_tag}! Отказ от установки."
            return 1
        fi
        log_ok "SHA256 Xray-core ${latest_tag} подтверждён."
    else
        log_warn "Файл .dgst недоступен, пропускаю проверку подписи."
    fi

    unzip -q -o "${tmp_dir}/${arch_zip}" xray -d "$tmp_dir" || {
        rm -rf "$tmp_dir"
        log_warn "Ошибка распаковки ${arch_zip}."
        return 1
    }
    chmod 755 "${tmp_dir}/xray"

    # Базовая проверка запуска бинарника на хосте
    if ! "${tmp_dir}/xray" version >/dev/null 2>&1; then
        rm -rf "$tmp_dir"
        log_warn "Новый бинарник Xray-core не прошёл 'xray version'."
        return 1
    fi

    local target_bin="${REMNA_NODE_DIR}/xray-core"
    local backup_bin="${REMNA_NODE_DIR}/xray-core.prev"
    local had_prev="false"
    if [[ -f "$target_bin" ]]; then
        cp -a "$target_bin" "$backup_bin"
        had_prev="true"
    fi
    mv -f "${tmp_dir}/xray" "$target_bin"
    rm -rf "$tmp_dir"

    # Добавляем override-файл docker-compose для монтирования ./xray-core:/usr/local/bin/xray
    local override="${REMNA_NODE_DIR}/docker-compose.xray.yml"
    cat > "$override" <<'EOF'
services:
  remnanode:
    volumes:
      - ./xray-core:/usr/local/bin/xray:ro
EOF

    (
        cd "$REMNA_NODE_DIR"
        docker compose -f docker-compose.yml -f docker-compose.xray.yml up -d --force-recreate remnanode
    )

    sleep 5
    local running="false"
    if docker ps --filter "name=^/remnanode$" --filter "status=running" --format '{{.Names}}' | grep -qx 'remnanode'; then
        local new_ver
        new_ver="$(docker exec remnanode xray version 2>/dev/null | awk 'NR==1{print $2}')" || true
        if [[ -n "$new_ver" ]]; then
            running="true"
            log_ok "Xray-core успешно обновлён до ${new_ver}!"
            rm -f "$backup_bin"
            return 0
        fi
    fi

    if [[ "$running" != "true" ]]; then
        log_err "remnanode не стартовал с Xray-core ${latest_tag}! Выполняю автоматический откат..."
        if [[ "$had_prev" == "true" ]]; then
            mv -f "$backup_bin" "$target_bin"
            (cd "$REMNA_NODE_DIR" && docker compose -f docker-compose.yml -f docker-compose.xray.yml up -d --force-recreate remnanode) || true
        else
            rm -f "$target_bin" "$override"
            (cd "$REMNA_NODE_DIR" && docker compose -f docker-compose.yml up -d --force-recreate remnanode) || true
        fi
        send_telegram_msg "⚠️ <b>easy-remna (${MAIN_DOMAIN:-server})</b>: откат Xray-core ${latest_tag} после сбоя запуска remnanode."
        return 1
    fi
}

run_full_update() {
    load_config
    log_step "Запуск обновления Remnawave, Xray-core и geodata"

    local report=""
    local need_node_restart="false"

    # 1. Pre-update бэкап БД (если установлена панель)
    if [[ -d "$REMNA_PANEL_DIR" ]] && docker ps --format '{{.Names}}' | grep -qx 'remnawave-db'; then
        if declare -F backup_create_quick_db >/dev/null 2>&1; then
            backup_create_quick_db "pre-update" || log_warn "Не удалось сделать pre-update дамп БД."
        fi
    fi

    # 2. Обновление панели Remnawave
    if [[ -f "${REMNA_PANEL_DIR}/docker-compose.yml" ]]; then
        log_info "Проверка обновлений панели Remnawave..."
        local old_img new_img
        old_img="$(docker inspect --format '{{.Image}}' remnawave 2>/dev/null || true)"
        (cd "$REMNA_PANEL_DIR" && docker compose pull -q remnawave) || log_warn "Ошибка pull remnawave."
        (cd "$REMNA_PANEL_DIR" && docker compose up -d remnawave) || log_warn "Ошибка recreate remnawave."
        new_img="$(docker inspect --format '{{.Image}}' remnawave 2>/dev/null || true)"
        if [[ -n "$new_img" && "$old_img" != "$new_img" ]]; then
            report+="• Панель Remnawave обновлена\n"
            log_ok "Панель Remnawave обновлена."
        else
            log_info "Панель Remnawave актуальна."
        fi
    fi

    # 3. Обновление страницы подписок
    if [[ -f "${REMNA_SUB_DIR}/docker-compose.yml" ]]; then
        local old_sub new_sub
        old_sub="$(docker inspect --format '{{.Image}}' remnawave-subscription-page 2>/dev/null || true)"
        (cd "$REMNA_SUB_DIR" && docker compose pull -q) || true
        (cd "$REMNA_SUB_DIR" && docker compose up -d) || true
        new_sub="$(docker inspect --format '{{.Image}}' remnawave-subscription-page 2>/dev/null || true)"
        if [[ -n "$new_sub" && "$old_sub" != "$new_sub" ]]; then
            report+="• Subscription Page обновлён\n"
            log_ok "Subscription Page обновлён."
        fi
    fi

    # 4. Обновление образа remnanode
    if [[ -f "${REMNA_NODE_DIR}/docker-compose.yml" ]]; then
        local compose_args=(-f docker-compose.yml)
        [[ -f "${REMNA_NODE_DIR}/docker-compose.xray.yml" ]] && compose_args+=(-f docker-compose.xray.yml)
        local old_node new_node
        old_node="$(docker inspect --format '{{.Image}}' remnanode 2>/dev/null || true)"
        (cd "$REMNA_NODE_DIR" && docker compose "${compose_args[@]}" pull -q) || true
        (cd "$REMNA_NODE_DIR" && docker compose "${compose_args[@]}" up -d) || true
        new_node="$(docker inspect --format '{{.Image}}' remnanode 2>/dev/null || true)"
        if [[ -n "$new_node" && "$old_node" != "$new_node" ]]; then
            report+="• Remnanode обновлён\n"
            log_ok "Remnanode обновлён."
            # Если встроенный в новый образ Xray >= нашего override, убираем лишний override
            if [[ -f "${REMNA_NODE_DIR}/docker-compose.xray.yml" ]]; then
                local bundled_ver mounted_ver
                bundled_ver="$(docker run --rm --entrypoint xray remnawave/node:latest version 2>/dev/null | awk 'NR==1{print $2}' | tr -d 'v')" || true
                mounted_ver="$("${REMNA_NODE_DIR}/xray-core" version 2>/dev/null | awk 'NR==1{print $2}' | tr -d 'v')" || true
                if [[ -n "$bundled_ver" && -n "$mounted_ver" ]] && dpkg --compare-versions "$bundled_ver" ge "$mounted_ver" 2>/dev/null; then
                    log_info "Новый образ remnanode уже содержит Xray v${bundled_ver} >= v${mounted_ver}; возвращаюсь на встроенный бинарник."
                    rm -f "${REMNA_NODE_DIR}/docker-compose.xray.yml" "${REMNA_NODE_DIR}/xray-core"
                    (cd "$REMNA_NODE_DIR" && docker compose up -d --force-recreate remnanode) || true
                fi
            fi
        fi
    fi

    # 5. Обновление Xray-core (если включено)
    if [[ "${AUTO_UPDATE_XRAY_BINARY:-true}" == "true" && -d "$REMNA_NODE_DIR" ]]; then
        local before_x after_x
        before_x="$(docker exec remnanode xray version 2>/dev/null | awk 'NR==1{print $2}')" || true
        update_xray_core_binary || true
        after_x="$(docker exec remnanode xray version 2>/dev/null | awk 'NR==1{print $2}')" || true
        if [[ -n "$after_x" && "$before_x" != "$after_x" ]]; then
            report+="• Xray-core: ${before_x:-?} → ${after_x}\n"
        fi
    fi

    # 6. Обновление geodata (ru-geoip.dat / ru-geosite.dat)
    if [[ -d "$REMNA_NODE_DIR" ]]; then
        local rc=0
        update_geodata_files || rc=$?
        if (( rc == 0 )); then
            need_node_restart="true"
            report+="• Geodata (RU) обновлены\n"
        fi
    fi

    if [[ "$need_node_restart" == "true" ]] && docker ps --format '{{.Names}}' | grep -qx 'remnanode'; then
        docker restart remnanode >/dev/null 2>&1 || true
        log_ok "remnanode перезапущен для применения новых geodata."
    fi

    # 7. Обновление доверенных IP-диапазонов активных CDN (чтобы fail2ban не забанил новый edge IP)
    if [[ "${WL_CDN_ENABLED:-false}" == "true" ]] && declare -F whitelist_write_realip_config >/dev/null 2>&1; then
        local old_cdn_hash="" new_cdn_hash=""
        [[ -f "${EASY_REMNA_ETC}/cdn-trusted-ips.list" ]] && old_cdn_hash="$(sha256sum "${EASY_REMNA_ETC}/cdn-trusted-ips.list" | awk '{print $1}')"
        whitelist_write_realip_config || log_warn "Не удалось обновить списки IP CDN."
        [[ -f "${EASY_REMNA_ETC}/cdn-trusted-ips.list" ]] && new_cdn_hash="$(sha256sum "${EASY_REMNA_ETC}/cdn-trusted-ips.list" | awk '{print $1}')"
        if [[ -n "$new_cdn_hash" && "$old_cdn_hash" != "$new_cdn_hash" ]]; then
            nginx -t >/dev/null 2>&1 && systemctl reload nginx 2>/dev/null || true
            declare -F configure_fail2ban >/dev/null 2>&1 && configure_fail2ban || true
            report+="• Диапазоны IP CDN обновлены\n"
        fi
    fi

    # Очистка старых неиспользуемых образов
    docker image prune -f >/dev/null 2>&1 || true

    if [[ -n "$report" ]]; then
        send_telegram_msg "$(printf '✅ <b>easy-remna (%s)</b>: обновление завершено\n%b' "${MAIN_DOMAIN:-server}" "$report")"
    fi
    log_ok "Цикл автообновления завершён."
}

install_autoupdate_timer() {
    local enabled="${AUTO_UPDATE_ENABLED:-true}"
    local calendar="${AUTO_UPDATE_CALENDAR:-*-*-* 04:15:00}"

    log_step "Настройка автообновления панели, Xray-core и geodata (systemd timer)"

    cat > "$UPDATE_BIN" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
exec /usr/local/bin/easy-remna update --run-now
EOF
    chmod 750 "$UPDATE_BIN"

    cat > /etc/systemd/system/easy-remna-autoupdate.service <<EOF
[Unit]
Description=easy-remna automatic update (Remnawave Panel, Node, Xray-core, Geodata)
After=network-online.target docker.service
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=${UPDATE_BIN}
Nice=10
IOSchedulingClass=idle
StandardOutput=journal
StandardError=journal
EOF

    cat > /etc/systemd/system/easy-remna-autoupdate.timer <<EOF
[Unit]
Description=Schedule easy-remna automatic updates

[Timer]
OnCalendar=${calendar}
RandomizedDelaySec=1800
Persistent=true

[Install]
WantedBy=timers.target
EOF

    systemctl daemon-reload
    if [[ "$enabled" == "true" ]]; then
        systemctl enable --now easy-remna-autoupdate.timer >/dev/null 2>&1
        log_ok "Таймер автообновления включён (${calendar} + случайная задержка до 30 мин)."
    else
        systemctl disable --now easy-remna-autoupdate.timer >/dev/null 2>&1 || true
        log_info "Таймер автообновления отключён (можно включить через 'easy-remna update --enable')."
    fi
}
