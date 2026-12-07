#!/usr/bin/env bash
# ==============================================================================
# lib/fail2ban.sh — защита от перебора страниц по схеме 404 -> 429 -> 503,
#                   ловушка сканеров уязвимостей, recidive (7д) и sshd
# ==============================================================================

[[ -n "${_EASY_REMNA_FAIL2BAN_LOADED:-}" ]] && return 0
_EASY_REMNA_FAIL2BAN_LOADED=1

configure_fail2ban() {
    log_step "Настройка fail2ban (прогрессивная схема банов 404 -> 429 -> 503 + recidive + sshd)"

    local ssh_port="${SSH_PORT:-22}"
    local ignore_ips="127.0.0.1/8 ::1"
    if [[ -n "${F2B_IGNORE_IPS:-}" ]]; then
        ignore_ips="${ignore_ips} ${F2B_IGNORE_IPS}"
    fi
    # Доверенные CIDR CDN/reverse-proxy (whitelist mode) — чтобы fail2ban никогда не забанил IP самого CDN!
    if [[ -s "${EASY_REMNA_ETC}/cdn-trusted-ips.list" ]]; then
        local cdn_ips_block
        cdn_ips_block="$(python3 - "${EASY_REMNA_ETC}/cdn-trusted-ips.list" <<'PYEOF'
import sys
from pathlib import Path
items = [ln.strip() for ln in Path(sys.argv[1]).read_text(encoding="utf-8").splitlines() if ln.strip()]
lines = []
for i in range(0, len(items), 8):
    lines.append("    " + " ".join(items[i:i+8]))
print("\n".join(lines))
PYEOF
        )"
        [[ -n "$cdn_ips_block" ]] && ignore_ips="${ignore_ips}"$'\n'"${cdn_ips_block}"
    fi

    local r404="${F2B_404_MAXRETRY:-15}"
    local r429="${F2B_429_MAXRETRY:-8}"
    local r503="${F2B_503_MAXRETRY:-5}"
    local rchain="${F2B_CHAIN_MAXRETRY:-20}"

    mkdir -p /etc/fail2ban/filter.d /etc/fail2ban/action.d /etc/fail2ban/jail.d
    touch /var/log/nginx/easy-remna-access.log /var/log/fail2ban.log

    # Универсальный action через iptables/ip6tables, блокирующий И TCP И UDP (важно для Hysteria2/HTTP3!)
    cat > /etc/fail2ban/action.d/easy-remna-drop.conf <<'EOF'
[INCLUDES]
before = iptables-common.conf

[Definition]
actionstart = <iptables> -N f2b-<name>
              <iptables> -A f2b-<name> -j <returntype>
              <iptables> -I INPUT -j f2b-<name>
              <iptables> -L DOCKER-USER -n >/dev/null 2>&1 && <iptables> -I DOCKER-USER -j f2b-<name> || true

actionstop = <iptables> -D INPUT -j f2b-<name> 2>/dev/null || true
             <iptables> -D DOCKER-USER -j f2b-<name> 2>/dev/null || true
             <iptables> -F f2b-<name> 2>/dev/null || true
             <iptables> -X f2b-<name> 2>/dev/null || true

actioncheck = <iptables> -n -L INPUT | grep -q 'f2b-<name>[ \t]'

actionban = <iptables> -I f2b-<name> 1 -s <ip> -j DROP

actionunban = <iptables> -D f2b-<name> -s <ip> -j DROP

[Init]
returntype = RETURN
EOF

    # --- Фильтр 1: 404 Not Found (перебор страниц / директорий) ---
    cat > /etc/fail2ban/filter.d/easy-remna-404.conf <<'EOF'
[Definition]
failregex = ^<HOST> - \[[^\]]+\] "(?:GET|POST|HEAD|OPTIONS|PUT|DELETE|PATCH) [^"]*" 404 \d+
ignoreregex = ^<HOST> - \[[^\]]+\] "GET /(?:favicon\.ico|robots\.txt|apple-touch-icon[^"]*\.png|browserconfig\.xml) HTTP/
EOF

    # --- Фильтр 2: 429 Too Many Requests (превышение rate-limit Nginx) ---
    cat > /etc/fail2ban/filter.d/easy-remna-429.conf <<'EOF'
[Definition]
failregex = ^<HOST> - \[[^\]]+\] "(?:GET|POST|HEAD|OPTIONS|PUT|DELETE|PATCH) [^"]*" 429 \d+
ignoreregex =
EOF

    # --- Фильтр 3: 503 Service Unavailable (эскалация перебора 404 / флуд соединений) ---
    cat > /etc/fail2ban/filter.d/easy-remna-503.conf <<'EOF'
[Definition]
failregex = ^<HOST> - \[[^\]]+\] "(?:GET|POST|HEAD|OPTIONS|PUT|DELETE|PATCH) [^"]*" 503 \d+
ignoreregex =
EOF

    # --- Фильтр 4: Комбинированная цепочка 404 -> 429 -> 503 ---
    cat > /etc/fail2ban/filter.d/easy-remna-chain.conf <<'EOF'
[Definition]
failregex = ^<HOST> - \[[^\]]+\] "(?:GET|POST|HEAD|OPTIONS|PUT|DELETE|PATCH) [^"]*" (?:404|429|503) \d+
ignoreregex = ^<HOST> - \[[^\]]+\] "GET /(?:favicon\.ico|robots\.txt) HTTP/
EOF

    # --- Фильтр 5: Целенаправленные сканеры уязвимостей ---
    cat > /etc/fail2ban/filter.d/easy-remna-probe.conf <<'EOF'
[Definition]
failregex = ^<HOST> - \[[^\]]+\] "(?:GET|POST|HEAD) [^"]*(?:\.env|\.git|wp-login\.php|wp-admin|xmlrpc\.php|phpmyadmin|adminer|cgi-bin|phpunit|actuator|\.\./|etc/passwd|shell\.php|eval-stdin)[^"]*" (?:400|403|404|429|444|503) \d+
ignoreregex =
EOF

    # --- Определяем sshd backend (systemd journal на Debian 12 / Ubuntu 24.04) ---
    local ssh_backend="systemd"
    local ssh_logpath=""
    if [[ -f /var/log/auth.log ]]; then
        ssh_backend="auto"
        ssh_logpath="logpath = /var/log/auth.log"
    fi

    # --- Конфигурация джейлов ---
    cat > /etc/fail2ban/jail.d/easy-remna.local <<EOF
[DEFAULT]
ignoreip = ${ignore_ips}
bantime.increment = true
bantime.factor = 2
bantime.formula = ban.Time * (1<<(ban.Count if ban.Count<20 else 20)) * banFactor
bantime.maxtime = 14d
bantime.rndtime = 120
banaction = easy-remna-drop
banaction_allports = easy-remna-drop

# SSH брутфорс
[sshd]
enabled = true
port = ${ssh_port}
backend = ${ssh_backend}
${ssh_logpath}
maxretry = 5
findtime = 10m
bantime = 1h

# Ступень 1: перебор страниц (404) -> бан 15 мин (с экспоненциальным ростом)
[easy-remna-404]
enabled = true
filter = easy-remna-404
logpath = /var/log/nginx/easy-remna-access.log
maxretry = ${r404}
findtime = 1m
bantime = 15m

# Ступень 2: срабатывания rate-limit (429) -> бан 1 час
[easy-remna-429]
enabled = true
filter = easy-remna-429
logpath = /var/log/nginx/easy-remna-access.log
maxretry = ${r429}
findtime = 1m
bantime = 1h

# Ступень 3: жёсткая эскалация / флуд (503) -> бан 6 часов
[easy-remna-503]
enabled = true
filter = easy-remna-503
logpath = /var/log/nginx/easy-remna-access.log
maxretry = ${r503}
findtime = 2m
bantime = 6h

# Комбинированная волна 404+429+503 -> бан 2 часа
[easy-remna-chain]
enabled = true
filter = easy-remna-chain
logpath = /var/log/nginx/easy-remna-access.log
maxretry = ${rchain}
findtime = 2m
bantime = 2h

# Сканеры уязвимостей (.env, .git, wp-login, path traversal) -> бан 24 часа
[easy-remna-probe]
enabled = true
filter = easy-remna-probe
logpath = /var/log/nginx/easy-remna-access.log
maxretry = 3
findtime = 5m
bantime = 24h

# Рецидивисты: 3 бана за сутки в любом джейле -> бан 7 дней (TCP + UDP)
[easy-remna-recidive]
enabled = true
filter = recidive
logpath = /var/log/fail2ban.log
banaction = easy-remna-drop
maxretry = 3
findtime = 1d
bantime = 7d
EOF

    systemctl enable fail2ban >/dev/null 2>&1 || true
    systemctl restart fail2ban

    # Небольшая проверка готовности сокета fail2ban
    local i
    for i in $(seq 1 10); do
        if fail2ban-client ping >/dev/null 2>&1; then
            break
        fi
        sleep 1
    done

    if fail2ban-client ping >/dev/null 2>&1; then
        log_ok "fail2ban активен. Джейлы: sshd, easy-remna-404, easy-remna-429, easy-remna-503, easy-remna-chain, easy-remna-probe, easy-remna-recidive."
    else
        log_warn "fail2ban запущен, но не ответил на ping — проверьте 'journalctl -u fail2ban -n 30'."
    fi
}

fail2ban_status() {
    printf '%b=== fail2ban Status ===%b\n' "$C_BOLD" "$C_RESET"
    local jails=(sshd easy-remna-404 easy-remna-429 easy-remna-503 easy-remna-chain easy-remna-probe easy-remna-recidive)
    local j
    for j in "${jails[@]}"; do
        printf '\n%b[%s]%b\n' "$C_CYAN" "$j" "$C_RESET"
        fail2ban-client status "$j" 2>/dev/null || echo "  (неактивен)"
    done
}

fail2ban_unban_ip() {
    local ip="$1"
    [[ -n "$ip" ]] || die "Укажите IP для разблокировки."
    fail2ban-client unban "$ip" 2>/dev/null || true
    log_ok "IP ${ip} разблокирован во всех джейлах fail2ban."
}

fail2ban_whitelist_ip() {
    local ip="$1"
    [[ -n "$ip" ]] || die "Укажите IP/CIDR для добавления в белый список."
    load_config
    if ! grep -qwF "$ip" <<< "${F2B_IGNORE_IPS:-}"; then
        F2B_IGNORE_IPS="${F2B_IGNORE_IPS:+${F2B_IGNORE_IPS} }${ip}"
        save_config
    fi
    fail2ban_unban_ip "$ip"
    configure_fail2ban
    log_ok "IP ${ip} добавлен в белый список fail2ban."
}
