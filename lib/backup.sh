#!/usr/bin/env bash
# ==============================================================================
# lib/backup.sh — бэкап, восстановление (включая перенос на новый сервер/домен),
#                 расписание systemd, выгрузка в Telegram/rclone/SCP
#                 и перенос клиентов (Remnawave <-> Remnawave, 3x-ui, Marzban)
# ==============================================================================

[[ -n "${_EASY_REMNA_BACKUP_LOADED:-}" ]] && return 0
_EASY_REMNA_BACKUP_LOADED=1

readonly BACKUP_BIN="/usr/local/sbin/easy-remna-backup"

# Быстрый дамп только БД + .env (используется перед автообновлением)
backup_create_quick_db() {
    local tag="${1:-manual}"
    local bdir="${BACKUP_DIR:-/var/backups/easy-remna}/db-snapshots"
    mkdir -p "$bdir"
    chmod 700 "$bdir"
    local ts
    ts="$(date '+%Y%m%d-%H%M%S')"
    local pg_user pg_db
    pg_user="$(grep -E '^POSTGRES_USER=' "${REMNA_PANEL_DIR}/.env" 2>/dev/null | cut -d= -f2- | tr -d '"' || echo postgres)"
    pg_db="$(grep -E '^POSTGRES_DB=' "${REMNA_PANEL_DIR}/.env" 2>/dev/null | cut -d= -f2- | tr -d '"' || echo postgres)"
    pg_user="${pg_user:-postgres}"
    pg_db="${pg_db:-postgres}"

    local out="${bdir}/remnawave-db-${tag}-${ts}.sql.gz"
    docker exec remnawave-db pg_dump -U "$pg_user" --clean --if-exists "$pg_db" | gzip -9 > "$out"
    chmod 600 "$out"
    # Храним последние 10 pre-update дампов
    ls -1t "${bdir}"/remnawave-db-*.sql.gz 2>/dev/null | tail -n +11 | xargs -r rm -f
    log_ok "Снапшот БД сохранён: ${out}"
}

backup_create_full() {
    load_config
    local out_dir="${1:-${BACKUP_DIR:-/var/backups/easy-remna}}"
    local enc_pass="${2:-${BACKUP_ENCRYPT_PASS:-}}"
    local skip_upload="${3:-false}"

    mkdir -p "$out_dir"
    chmod 700 "$out_dir"

    local ts host_slug stage archive_path
    ts="$(date '+%Y%m%d-%H%M%S')"
    host_slug="${MAIN_DOMAIN:-$(hostname -s)}"
    stage="$(mktemp -d)"
    chmod 700 "$stage"

    log_step "Создание полного бэкапа easy-remna (${host_slug})"

    # 1. Метаданные бэкапа
    cat > "${stage}/manifest.json" <<EOF
{
  "tool": "easy-remna",
  "version": "${EASY_REMNA_VERSION}",
  "created_at_utc": "$(date -u '+%Y-%m-%dT%H:%M:%SZ')",
  "role": "${ROLE:-single}",
  "main_domain": "${MAIN_DOMAIN:-}",
  "panel_domain": "${PANEL_DOMAIN:-}",
  "sub_domain": "${SUB_DOMAIN:-}",
  "decoy_theme": "${DECOY_THEME:-}",
  "hostname": "$(hostname -f 2>/dev/null || hostname)"
}
EOF

    # 2. Дамп PostgreSQL (если панель на этом сервере)
    if docker ps --format '{{.Names}}' | grep -qx 'remnawave-db'; then
        local pg_user pg_db
        pg_user="$(grep -E '^POSTGRES_USER=' "${REMNA_PANEL_DIR}/.env" 2>/dev/null | cut -d= -f2- | tr -d '"' || echo postgres)"
        pg_db="$(grep -E '^POSTGRES_DB=' "${REMNA_PANEL_DIR}/.env" 2>/dev/null | cut -d= -f2- | tr -d '"' || echo postgres)"
        pg_user="${pg_user:-postgres}"
        pg_db="${pg_db:-postgres}"
        log_info "Дамп PostgreSQL (${pg_db})..."
        docker exec remnawave-db pg_dump -U "$pg_user" --clean --if-exists "$pg_db" > "${stage}/remnawave-db.sql"
    fi

    # 3. Экспорт клиентов через API (удобный переносимый JSON на случай смены мажорной версии БД!)
    if [[ -n "${REMNA_API_TOKEN:-}" ]] && curl -fsS --max-time 3 "http://127.0.0.1:3001/health" >/dev/null 2>&1; then
        python3 "${SCRIPT_DIR}/tools/remna_migrate.py" export-remnawave \
            --url "http://127.0.0.1:3000" \
            --token "$REMNA_API_TOKEN" \
            --output "${stage}/users-export.json" >/dev/null 2>&1 && \
            log_ok "Экспортирован переносимый JSON клиентов." || true
    fi

    # 4. Файлы конфигурации и сертификаты
    local copy_paths=(
        "/etc/easy-remna"
        "/opt/remnawave"
        "/opt/remnanode"
        "/etc/nginx"
        "/etc/fail2ban/jail.d"
        "/etc/fail2ban/filter.d"
        "/etc/fail2ban/action.d"
        "/etc/letsencrypt"
        "/var/www/decoy"
        "/opt/easy-remna/config"
        "/opt/easy-remna/client-templates"
    )
    mkdir -p "${stage}/fs"
    local p
    for p in "${copy_paths[@]}"; do
        if [[ -e "$p" ]]; then
            local rel="${p#/}"
            mkdir -p "${stage}/fs/$(dirname "$rel")"
            # Исключаем тяжёлые бинарники xray-core и *.prev из бэкапа (они перекачиваются)
            rsync -a --exclude 'xray-core' --exclude 'xray-core.prev' "$p" "${stage}/fs/$(dirname "$rel")/" 2>/dev/null || true
        fi
    done

    archive_path="${out_dir}/easy-remna-${host_slug}-${ts}.tar.gz"
    tar -C "$stage" -czf "$archive_path" .
    chmod 600 "$archive_path"
    rm -rf "$stage"

    # Опциональное шифрование AES-256-CBC + PBKDF2
    if [[ -n "$enc_pass" ]]; then
        local enc_path="${archive_path}.enc"
        openssl enc -aes-256-cbc -salt -pbkdf2 -iter 100000 \
            -in "$archive_path" -out "$enc_path" -pass "pass:${enc_pass}"
        rm -f "$archive_path"
        chmod 600 "$enc_path"
        archive_path="$enc_path"
        log_ok "Бэкап зашифрован (AES-256-CBC PBKDF2)."
    fi

    local sz
    sz="$(du -h "$archive_path" | awk '{print $1}')"
    log_ok "Полный бэкап создан: ${archive_path} (${sz})"

    # Ротация старых бэкапов
    local retention="${BACKUP_RETENTION_DAYS:-14}"
    if [[ "$retention" =~ ^[0-9]+$ ]] && (( retention > 0 )); then
        find "$out_dir" -maxdepth 1 -type f \( -name 'easy-remna-*.tar.gz' -o -name 'easy-remna-*.tar.gz.enc' \) \
            -mtime +"$retention" -delete 2>/dev/null || true
    fi

    # Выгрузка во внешнее хранилище (если настроено)
    if [[ "$skip_upload" != "true" ]]; then
        if [[ -n "${RCLONE_REMOTE:-}" ]] && command -v rclone >/dev/null 2>&1; then
            log_info "Выгрузка бэкапа в rclone: ${RCLONE_REMOTE}..."
            rclone copy "$archive_path" "$RCLONE_REMOTE" && log_ok "Выгружено в ${RCLONE_REMOTE}." || log_warn "Ошибка выгрузки rclone."
        fi
        if [[ -n "${TG_BOT_TOKEN:-}" && -n "${TG_CHAT_ID:-}" ]]; then
            local bytes
            bytes="$(wc -c < "$archive_path" | tr -d ' ')"
            if (( bytes < 48000000 )); then
                curl -fsS --max-time 60 -X POST "https://api.telegram.org/bot${TG_BOT_TOKEN}/sendDocument" \
                    -F "chat_id=${TG_CHAT_ID}" \
                    -F "document=@${archive_path}" \
                    -F "caption=📦 easy-remna backup (${host_slug}, ${sz})" >/dev/null 2>&1 && \
                    log_ok "Бэкап отправлен в Telegram." || log_warn "Не удалось отправить бэкап в Telegram."
            else
                send_telegram_msg "📦 <b>easy-remna (${host_slug})</b>: бэкап создан (${sz}), превышает лимит Telegram 50MB: <code>${archive_path}</code>"
            fi
        fi
    fi

    printf '%s\n' "$archive_path"
}

backup_restore_full() {
    local archive="$1"
    local enc_pass="${2:-${BACKUP_ENCRYPT_PASS:-}}"
    local new_domain="${3:-}"
    local restore_certs="${4:-true}"

    [[ -f "$archive" ]] || die "Файл бэкапа не найден: ${archive}"
    log_step "Восстановление из бэкапа: ${archive}"

    local stage
    stage="$(mktemp -d)"
    chmod 700 "$stage"

    local tar_file="$archive"
    if [[ "$archive" == *.enc ]]; then
        if [[ -z "$enc_pass" ]]; then
            read -r -s -p "Введите пароль расшифровки бэкапа: " enc_pass
            printf '\n'
        fi
        tar_file="${stage}/decrypted.tar.gz"
        openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 \
            -in "$archive" -out "$tar_file" -pass "pass:${enc_pass}" || {
            rm -rf "$stage"
            die "Неверный пароль или повреждённый архив."
        }
    fi

    mkdir -p "${stage}/unpack"
    tar -C "${stage}/unpack" -xzf "$tar_file"

    if [[ -f "${stage}/unpack/manifest.json" ]]; then
        log_info "Метаданные бэкапа:"
        cat "${stage}/unpack/manifest.json"
    fi

    if ! prompt_yes_no "Восстановить все настройки и БД? Текущие данные будут перезаписаны" "n"; then
        rm -rf "$stage"
        log_info "Восстановление отменено."
        return 0
    fi

    # Останавливаем текущие сервисы
    [[ -f "${REMNA_SUB_DIR}/docker-compose.yml" ]] && (cd "$REMNA_SUB_DIR" && docker compose down) || true
    [[ -f "${REMNA_NODE_DIR}/docker-compose.yml" ]] && (cd "$REMNA_NODE_DIR" && docker compose down) || true
    [[ -f "${REMNA_PANEL_DIR}/docker-compose.yml" ]] && (cd "$REMNA_PANEL_DIR" && docker compose stop remnawave) || true

    # Восстанавливаем файлы
    local fs_dir="${stage}/unpack/fs"
    if [[ -d "$fs_dir" ]]; then
        local exclude_args=()
        [[ "$restore_certs" != "true" ]] && exclude_args+=(--exclude 'etc/letsencrypt/**')
        rsync -a "${exclude_args[@]}" "${fs_dir}/" /
        chmod 600 "$EASY_REMNA_CONF" "${REMNA_PANEL_DIR}/.env" "${REMNA_NODE_DIR}/.env" "${REMNA_SUB_DIR}/.env" 2>/dev/null || true
    fi

    load_config
    ensure_xhttp_socket_dir

    # Восстанавливаем PostgreSQL (с тем же .env / APP_SECRET!)
    if [[ -f "${stage}/unpack/remnawave-db.sql" && -f "${REMNA_PANEL_DIR}/docker-compose.yml" ]]; then
        log_info "Запускаю remnawave-db и восстанавливаю дамп PostgreSQL..."
        (cd "$REMNA_PANEL_DIR" && docker compose up -d remnawave-db)
        local i pg_user pg_db
        pg_user="$(grep -E '^POSTGRES_USER=' "${REMNA_PANEL_DIR}/.env" 2>/dev/null | cut -d= -f2- | tr -d '"' || echo postgres)"
        pg_db="$(grep -E '^POSTGRES_DB=' "${REMNA_PANEL_DIR}/.env" 2>/dev/null | cut -d= -f2- | tr -d '"' || echo postgres)"
        pg_user="${pg_user:-postgres}"
        pg_db="${pg_db:-postgres}"
        for i in $(seq 1 30); do
            docker exec remnawave-db pg_isready -U "$pg_user" -d "$pg_db" >/dev/null 2>&1 && break
            sleep 1
        done
        docker exec -i remnawave-db psql -U "$pg_user" -d "$pg_db" < "${stage}/unpack/remnawave-db.sql" >/dev/null
        log_ok "База данных PostgreSQL восстановлена."
    fi

    # Если при переносе на новый сервер указан новый домен
    if [[ -n "$new_domain" && "$new_domain" != "${MAIN_DOMAIN:-}" ]]; then
        log_info "Смена домена при восстановлении: ${MAIN_DOMAIN:-old} -> ${new_domain}"
        local old_domain="${MAIN_DOMAIN}"
        MAIN_DOMAIN="$new_domain"
        PANEL_DOMAIN="${PANEL_DOMAIN//${old_domain}/${new_domain}}"
        SUB_DOMAIN="${SUB_DOMAIN//${old_domain}/${new_domain}}"
        [[ -f "${REMNA_PANEL_DIR}/.env" ]] && {
            _env_set "${REMNA_PANEL_DIR}/.env" "FRONT_END_DOMAIN" "$PANEL_DOMAIN"
            local sp="${SUB_PREFIX:-}"
            [[ -n "$sp" ]] && _env_set "${REMNA_PANEL_DIR}/.env" "SUB_PUBLIC_DOMAIN" "${SUB_DOMAIN}/${sp}" \
                           || _env_set "${REMNA_PANEL_DIR}/.env" "SUB_PUBLIC_DOMAIN" "${SUB_DOMAIN}"
        }
        save_config
        issue_ssl_certificates
        deploy_decoy_site "${DECOY_THEME:-nordic-arch}" "$MAIN_DOMAIN" "${DECOY_LANG:-en}"
        configure_nginx
    else
        nginx -t && systemctl restart nginx || log_warn "Проверьте конфигурацию Nginx (возможно, нужны новые SSL-сертификаты)."
    fi

    # Поднимаем контейнеры
    [[ -f "${REMNA_PANEL_DIR}/docker-compose.yml" ]] && (cd "$REMNA_PANEL_DIR" && docker compose up -d)
    [[ -f "${REMNA_SUB_DIR}/docker-compose.yml" ]] && (cd "$REMNA_SUB_DIR" && docker compose up -d)
    [[ -f "${REMNA_NODE_DIR}/docker-compose.yml" ]] && (cd "$REMNA_NODE_DIR" && docker compose up -d)
    systemctl restart fail2ban 2>/dev/null || true
    configure_firewall

    rm -rf "$stage"
    log_ok "Восстановление полностью завершено!"
    if [[ -n "$new_domain" ]]; then
        log_warn "При смене домена обновите адрес хостов (Hosts) и путь к сертификату Hysteria2 в панели Remnawave."
    fi
}

backup_list() {
    load_config
    local bdir="${BACKUP_DIR:-/var/backups/easy-remna}"
    printf '%b=== Бэкапы в %s ===%b\n' "$C_BOLD" "$bdir" "$C_RESET"
    if [[ -d "$bdir" ]]; then
        ls -lh "$bdir" 2>/dev/null || true
    else
        echo "(директория отсутствует)"
    fi
}

install_backup_timer() {
    local enabled="${BACKUP_ENABLED:-true}"
    local calendar="${BACKUP_CALENDAR:-*-*-* 03:30:00}"

    log_step "Настройка автоматических бэкапов (systemd timer)"

    cat > "$BACKUP_BIN" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
exec /usr/local/bin/easy-remna backup create
EOF
    chmod 750 "$BACKUP_BIN"

    cat > /etc/systemd/system/easy-remna-backup.service <<EOF
[Unit]
Description=easy-remna scheduled full backup
After=docker.service network-online.target

[Service]
Type=oneshot
ExecStart=${BACKUP_BIN}
Nice=15
IOSchedulingClass=idle
EOF

    cat > /etc/systemd/system/easy-remna-backup.timer <<EOF
[Unit]
Description=Schedule easy-remna daily backups

[Timer]
OnCalendar=${calendar}
RandomizedDelaySec=900
Persistent=true

[Install]
WantedBy=timers.target
EOF

    systemctl daemon-reload
    if [[ "$enabled" == "true" ]]; then
        systemctl enable --now easy-remna-backup.timer >/dev/null 2>&1
        log_ok "Таймер бэкапов включён (${calendar}, хранение ${BACKUP_RETENTION_DAYS:-14} дн.)."
    else
        systemctl disable --now easy-remna-backup.timer >/dev/null 2>&1 || true
        log_info "Таймер бэкапов отключён."
    fi
}
