#!/usr/bin/env bash
# ==============================================================================
# lib/firewall.sh — жёсткий фаервол (только 22/tcp, 80/tcp, 443/tcp, 443/udp)
#                   + защита DOCKER-USER от обхода UFW + sysctl BBR/QUIC tuning
# ==============================================================================

[[ -n "${_EASY_REMNA_FIREWALL_LOADED:-}" ]] && return 0
_EASY_REMNA_FIREWALL_LOADED=1

configure_sysctl_tuning() {
    log_step "Настройка сетевого стека (BBR + буферы UDP/QUIC + защита ядра)"
    cat > /etc/sysctl.d/99-easy-remna.conf <<'EOF'
# BBR + FQ для высокой скорости XHTTP/TCP и Hysteria2/QUIC
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr

# Увеличенные буферы UDP для Hysteria2 / HTTP/3 (QUIC)
net.core.rmem_max = 16777216
net.core.wmem_max = 16777216
net.core.rmem_default = 1048576
net.core.wmem_default = 1048576
net.ipv4.udp_rmem_min = 16384
net.ipv4.udp_wmem_min = 16384
net.ipv4.tcp_rmem = 4096 87380 16777216
net.ipv4.tcp_wmem = 4096 65536 16777216

# Базовая сетевая гигиена
net.ipv4.tcp_syncookies = 1
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv6.conf.all.accept_redirects = 0
net.ipv6.conf.default.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.icmp_echo_ignore_broadcasts = 1
net.ipv4.tcp_fastopen = 3
net.core.somaxconn = 65535
net.core.netdev_max_backlog = 16384
EOF
    sysctl --system >/dev/null 2>&1 || log_warn "Некоторые sysctl-параметры недоступны в этой виртуализации (например OpenVZ/LXC)."
    log_ok "Параметры ядра применены."
}

# Определяет основной внешний сетевой интерфейс
_detect_ext_iface() {
    local iface
    iface="$(ip -4 route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev") {print $(i+1); exit}}')" || true
    printf '%s' "${iface:-eth0}"
}

# Устанавливает постоянный systemd-сервис, защищающий цепочку DOCKER-USER,
# чтобы проброшенные Docker-порты НЕ могли обойти UFW.
install_docker_user_guard() {
    local ssh_port="${SSH_PORT:-22}"
    local ext_iface
    ext_iface="$(_detect_ext_iface)"

    cat > /usr/local/sbin/easy-remna-docker-fw <<EOF
#!/usr/bin/env bash
set -euo pipefail

EXT_IFACE="${ext_iface}"
SSH_PORT="${ssh_port}"

apply_chain() {
    local bin="\$1"
    command -v "\$bin" >/dev/null 2>&1 || return 0
    "\$bin" -L DOCKER-USER -n >/dev/null 2>&1 || return 0

    "\$bin" -F DOCKER-USER
    # Разрешаем установленные соединения и внутренний трафик Docker
    "\$bin" -A DOCKER-USER -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
    "\$bin" -A DOCKER-USER ! -i "\$EXT_IFACE" -j RETURN
    # На внешнем интерфейсе в контейнеры пускаем ТОЛЬКО 80/tcp, 443/tcp, 443/udp
    "\$bin" -A DOCKER-USER -i "\$EXT_IFACE" -p tcp -m multiport --dports 80,443 -j RETURN
    "\$bin" -A DOCKER-USER -i "\$EXT_IFACE" -p udp --dport 443 -j RETURN
    # Всё остальное с внешнего интерфейса в Docker-мосты — DROP
    "\$bin" -A DOCKER-USER -i "\$EXT_IFACE" -j DROP
    "\$bin" -A DOCKER-USER -j RETURN
}

apply_chain iptables
apply_chain ip6tables || true
EOF
    chmod 750 /usr/local/sbin/easy-remna-docker-fw

    cat > /etc/systemd/system/easy-remna-docker-fw.service <<'EOF'
[Unit]
Description=easy-remna DOCKER-USER firewall guard (block ports except 80/tcp, 443/tcp+udp)
After=docker.service ufw.service
Requires=docker.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/easy-remna-docker-fw
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable easy-remna-docker-fw.service >/dev/null 2>&1 || true
    /usr/local/sbin/easy-remna-docker-fw || log_warn "Цепочка DOCKER-USER ещё не создана (будет применена после старта Docker)."
}

configure_firewall() {
    local ssh_port="${SSH_PORT:-22}"
    is_valid_port "$ssh_port" || die "Некорректный SSH_PORT: ${ssh_port}"

    log_step "Настройка фаервола UFW (разрешены ТОЛЬКО ${ssh_port}/TCP, 80/TCP, 443/TCP, 443/UDP)"

    # Проверяем реальный порт sshd, чтобы случайно не потерять доступ
    local active_ssh_port=""
    active_ssh_port="$(sshd -T 2>/dev/null | awk '/^port /{print $2; exit}')" || true
    if [[ -n "$active_ssh_port" && "$active_ssh_port" != "$ssh_port" ]]; then
        log_warn "sshd слушает порт ${active_ssh_port}, а в конфиге указан ${ssh_port}. Использую ${active_ssh_port}, чтобы не потерять SSH!"
        ssh_port="$active_ssh_port"
        SSH_PORT="$active_ssh_port"
    fi

    # Сохраняем существующие правила для node-port от конкретных IP (если каскад уже настроен)
    local saved_node_rules=()
    if [[ -f "${EASY_REMNA_ETC}/allowed-panel-ips.list" ]]; then
        mapfile -t saved_node_rules < <(grep -Ev '^\s*(#|$)' "${EASY_REMNA_ETC}/allowed-panel-ips.list" || true)
    fi

    ufw --force reset >/dev/null
    ufw default deny incoming >/dev/null
    ufw default allow outgoing >/dev/null
    ufw default deny routed >/dev/null

    # Строго разрешённые публичные порты:
    # 1. SSH (по умолчанию 22/TCP)
    ufw allow "${ssh_port}/tcp" comment "easy-remna SSH" >/dev/null
    # 2. HTTP (80/TCP) — ACME HTTP-01 + редирект на HTTPS
    ufw allow 80/tcp comment "easy-remna HTTP/ACME" >/dev/null
    # 3. HTTPS + XHTTP (443/TCP)
    ufw allow 443/tcp comment "easy-remna HTTPS/XHTTP" >/dev/null
    # 4. HTTP/3 + Hysteria2 (443/UDP)
    ufw allow 443/udp comment "easy-remna HTTP3/Hysteria2" >/dev/null

    # Локальный интерфейс всегда разрешён
    ufw allow in on lo >/dev/null

    # Восстановление точечных правил для удалённой панели (только если явно настроены для распределённого каскада)
    local entry panel_ip nport
    for entry in "${saved_node_rules[@]}"; do
        panel_ip="${entry%%:*}"
        nport="${entry##*:}"
        if [[ -n "$panel_ip" && -n "$nport" ]] && is_valid_port "$nport"; then
            ufw allow from "$panel_ip" to any port "$nport" proto tcp comment "easy-remna panel->node" >/dev/null
            log_info "Разрешён точечный доступ панели ${panel_ip} -> ${nport}/tcp."
        fi
    done

    ufw logging low >/dev/null
    ufw --force enable >/dev/null

    install_docker_user_guard
    configure_sysctl_tuning

    log_ok "Фаервол активен. Открыты наружу только: ${ssh_port}/tcp, 80/tcp, 443/tcp, 443/udp."
}

# Для распределённого каскада (панель на другом сервере): разрешить NODE_PORT строго с IP панели
firewall_allow_panel_ip() {
    local panel_ip="$1"
    local node_port="${2:-${NODE_PORT:-2222}}"
    [[ -n "$panel_ip" ]] || die "Укажите IP панели."
    is_valid_port "$node_port" || die "Некорректный порт ноды: ${node_port}"
    mkdir -p "$EASY_REMNA_ETC"
    local list_file="${EASY_REMNA_ETC}/allowed-panel-ips.list"
    touch "$list_file"
    chmod 600 "$list_file"
    grep -qxF "${panel_ip}:${node_port}" "$list_file" || printf '%s:%s\n' "$panel_ip" "$node_port" >> "$list_file"
    ufw allow from "$panel_ip" to any port "$node_port" proto tcp comment "easy-remna panel->node" >/dev/null
    log_ok "Открыт порт ${node_port}/tcp СТРОГО для IP панели ${panel_ip}."
}

firewall_status() {
    printf '%b=== UFW Status ===%b\n' "$C_BOLD" "$C_RESET"
    ufw status verbose || true
    printf '\n%b=== Слушающие внешние сокеты ===%b\n' "$C_BOLD" "$C_RESET"
    ss -tulnp | awk 'NR==1 || ($5 !~ /^127\./ && $5 !~ /^\[::1\]/)' || true
    printf '\n%b=== DOCKER-USER (IPv4) ===%b\n' "$C_BOLD" "$C_RESET"
    iptables -L DOCKER-USER -n -v 2>/dev/null || echo "(цепочка DOCKER-USER отсутствует)"
}
