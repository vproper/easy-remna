#!/usr/bin/env bash
# ==============================================================================
# tests/verify.sh — локальная проверка синтаксиса, всех 8 заглушек,
#                   Xray-конфигов (без Reality, порядок MAX -> BLOCK / RU -> DIRECT),
#                   каскадов и миграции клиентов через mock HTTP API.
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "==> 1. Проверка синтаксиса Bash (bash -n)"
for f in "${ROOT}/install.sh" "${ROOT}/easy-remna.sh" "${ROOT}"/lib/*.sh "${ROOT}/tests/verify.sh"; do
    bash -n "$f"
    echo "  [OK] ${f#"${ROOT}/"}"
done

if command -v shellcheck >/dev/null 2>&1; then
    echo "==> 1b. ShellCheck"
    shellcheck -S warning -x -e SC1091,SC2034 "${ROOT}/easy-remna.sh" "${ROOT}"/lib/*.sh || true
fi

echo "==> 2. Проверка синтаксиса Python (py_compile) и JSON"
python3 -m py_compile "${ROOT}/tools/remna_api.py" "${ROOT}/tools/remna_migrate.py" "${ROOT}/tools/cdn_helper.py" "${ROOT}/tools/generate_decoys.py" "${ROOT}/tools/decoy_themes_extra.py" "${ROOT}/tools/procedural_decoy.py" "${ROOT}/tools/cat_mascot.py" "${ROOT}/tools/svg_i18n.py" "${ROOT}/tools/generate_readme_assets.py"
python3 -c "import json; json.load(open('${ROOT}/config/routing-lists.json')); json.load(open('${ROOT}/config/cdn-providers.json'))"
echo "  [OK] Python, routing-lists.json и cdn-providers.json валидны"

echo "==> 3. Проверка генерации всех 16 многостраничных заглушек (EN + RU)"
python3 - "$ROOT" "$TMP" <<'PYEOF'
import re, sys
from pathlib import Path

root = Path(sys.argv[1])
tmp = Path(sys.argv[2])
sys.path.insert(0, str(root / "tools"))
import generate_decoys as gd

assert len(gd.THEMES) == 16, f"Expected 16 themes, got {len(gd.THEMES)}"
required = [
    "index.html", "projects.html", "services.html", "journal.html",
    "about.html", "contact.html", "privacy.html",
    "404.html", "429.html", "503.html",
    "robots.txt", "sitemap.xml", "favicon.svg", "manifest.json",
    "assets/style.css", "assets/app.js",
]
external_pat = re.compile(r'(?:src|href)=["\']https?://(?!demo\.example\.org)', re.I)

for tid in gd.THEMES:
    for lang in ("en", "ru"):
        out = tmp / f"{tid}-{lang}"
        gd.generate_site(tid, "demo.example.org", lang, out)
        for rel in required:
            p = out / rel
            assert p.is_file() and p.stat().st_size > 20, f"Missing/empty {tid}/{lang}/{rel}"
        for html_file in out.glob("*.html"):
            txt = html_file.read_text(encoding="utf-8")
            assert not external_pat.search(txt), f"External CDN link found in {html_file}"
            assert "remnawave" not in txt.lower() and "vpn" not in txt.lower(), f"Leak keyword in {html_file}"
print(f"  [OK] Все {len(gd.THEMES)} тем x 2 языка = {len(gd.THEMES)*2} сборок валидны (по {len(required)} файлов, 0 внешних ссылок)")

# 3b. Процедурная генерация: детерминированность по seed + уникальность между разными seed (EN + RU)
import hashlib
p1a, p1b, p2, p2ru = tmp / "proc-1a", tmp / "proc-1b", tmp / "proc-2", tmp / "proc-2-ru"
s1a = gd.generate_site("procedural", "demo.example.org", "en", p1a, seed="a1b2c3d4e5f6")
s1b = gd.generate_site("procedural", "demo.example.org", "en", p1b, seed="a1b2c3d4e5f6")
s2  = gd.generate_site("procedural", "demo.example.org", "en", p2,  seed="ff00ee11dd22")
s2r = gd.generate_site("procedural", "demo.example.org", "ru", p2ru, seed="ff00ee11dd22")
assert s1a == s1b == "a1b2c3d4e5f6" and s2 == s2r == "ff00ee11dd22"
for d in (p1a, p1b, p2, p2ru):
    for rel in required:
        assert (d / rel).is_file() and (d / rel).stat().st_size > 20, f"Missing {d}/{rel}"
    for hf in d.glob("*.html"):
        txt = hf.read_text(encoding="utf-8")
        assert not external_pat.search(txt), f"External link in {hf}"
        assert "remnawave" not in txt.lower() and "vpn" not in txt.lower()
assert (p1a / "index.html").read_text() == (p1b / "index.html").read_text(), "Same seed must be deterministic"
assert (p1a / "index.html").read_text() != (p2 / "index.html").read_text(), "Different seeds must produce unique sites"
assert (p1a / "assets/style.css").read_text() != (p2 / "assets/style.css").read_text(), "Different seeds must produce unique CSS palettes"
print("  [OK] Процедурная генерация (детерминизм по seed, уникальность HTML/CSS/SVG, EN+RU, 0 внешних ссылок)")
PYEOF

echo "==> 4. Проверка серверных Xray-профилей (single, cascade multi-hop, balancer) и клиентских шаблонов"
python3 - "$ROOT" "$TMP" <<'PYEOF'
import base64, json, sys
from pathlib import Path

root = Path(sys.argv[1])
tmp = Path(sys.argv[2])
sys.path.insert(0, str(root / "tools"))
import remna_api as ra

lists = ra.load_routing_lists(root / "config" / "routing-lists.json")

# 4a. Одиночный сервер: XHTTP + Hysteria2, БЕЗ Reality
cfg = ra.build_server_config(
    routing_lists=lists,
    domain="demo.example.org",
    cert_path="/etc/letsencrypt/live/demo.example.org/fullchain.pem",
    key_path="/etc/letsencrypt/live/demo.example.org/privkey.pem",
    enable_xhttp=True,
    enable_hysteria2=True,
    block_ru=True,
    use_default_geosite=True,
    use_ext_ru_geo=True,
)
raw = json.dumps(cfg)
assert "reality" not in raw.lower(), "Reality must NOT appear!"
tags = [ib["tag"] for ib in cfg["inbounds"]]
assert tags == ["VLESS-XHTTP-IN", "HYSTERIA2-IN"], tags
assert "port" not in cfg["inbounds"][0], "Unix socket inbound should omit port"
hy2 = cfg["inbounds"][1]
assert hy2["protocol"] == "hysteria" and hy2["settings"]["version"] == 2
assert hy2["streamSettings"]["hysteriaSettings"]["masquerade"]["type"] == "proxy"
assert hy2["streamSettings"]["hysteriaSettings"]["masquerade"]["url"] == "http://127.0.0.1:8088"

# Первое правило — блокировка MAX!
r0 = cfg["routing"]["rules"][0]
assert r0["outboundTag"] == "BLOCK"
assert "domain:max.ru" in r0["domain"] and "domain:oneme.ru" in r0["domain"]

# РФ блокируется и по домену, и по geoip
ru_dom_blocked = any(
    r.get("outboundTag") == "BLOCK" and "regexp:.*\\.ru$" in r.get("domain", [])
    for r in cfg["routing"]["rules"]
)
ru_ip_blocked = any(
    r.get("outboundTag") == "BLOCK" and "geoip:ru" in r.get("ip", [])
    for r in cfg["routing"]["rules"]
)
assert ru_dom_blocked and ru_ip_blocked

# 4b. Мульти-хоп каскад (Entry -> Mid -> Exit)
cfg_chain = ra.build_server_config(
    routing_lists=lists,
    domain="entry.example.org",
    cert_path="/c.pem",
    key_path="/k.pem",
    cascade_data={
        "strategy": "leastPing",
        "upstreams": [
            {"tag": "mid-fi", "protocol": "xhttp", "address": "mid.example.org", "port": 443, "auth": "11111111-1111-1111-1111-111111111111", "path": "/cdn/abc"},
            {"tag": "exit-de", "protocol": "hysteria2", "address": "exit.example.org", "port": 443, "auth": "secret-pw", "dialer_proxy": "mid-fi"},
        ],
    },
)
assert "reality" not in json.dumps(cfg_chain).lower()
assert cfg_chain["routing"]["rules"][-1]["outboundTag"] == "exit-de"
exit_ob = [o for o in cfg_chain["outbounds"] if o["tag"] == "exit-de"][0]
assert exit_ob["streamSettings"]["sockopt"]["dialerProxy"] == "mid-fi"

# 4c. Балансировщик нескольких Exit-нод
cfg_bal = ra.build_server_config(
    routing_lists=lists,
    domain="entry.example.org",
    cert_path="/c.pem",
    key_path="/k.pem",
    cascade_data={
        "strategy": "leastPing",
        "upstreams": [
            {"tag": "exit-1", "protocol": "xhttp", "address": "e1.example.org", "port": 443, "auth": "11111111-1111-1111-1111-111111111111", "path": "/p1"},
            {"tag": "exit-2", "protocol": "hysteria2", "address": "e2.example.org", "port": 443, "auth": "pw2"},
        ],
    },
)
assert cfg_bal["observatory"]["subjectSelector"] == ["exit-1", "exit-2"]
assert cfg_bal["routing"]["rules"][-1]["balancerTag"] == "cascade-balancer"

# 4d. Клиентские шаблоны: MAX -> BLOCK СТРОГО ДО RU -> DIRECT!
tpls = ra.build_client_templates(lists, "demo.example.org")
xr_rules = tpls["xray_json"]["routing"]["rules"]
idx_max = next(i for i, r in enumerate(xr_rules) if r.get("outboundTag") == "block" and "domain:max.ru" in r.get("domain", []))
idx_ru = next(i for i, r in enumerate(xr_rules) if r.get("outboundTag") == "direct" and "regexp:.*\\.ru$" in r.get("domain", []))
idx_ru_ip = next(i for i, r in enumerate(xr_rules) if r.get("outboundTag") == "direct" and "geoip:ru" in r.get("ip", []))
assert idx_max < idx_ru < idx_ru_ip, (idx_max, idx_ru, idx_ru_ip)

sb_rules = tpls["singbox_json"]["route"]["rules"]
sb_max = next(i for i, r in enumerate(sb_rules) if r.get("action") == "reject" and "max.ru" in r.get("domain_suffix", []))
sb_ru = next(i for i, r in enumerate(sb_rules) if r.get("outbound") == "direct" and ".ru" in r.get("domain_suffix", []))
assert sb_max < sb_ru

mh = tpls["mihomo_yaml"]
assert mh.index("DOMAIN-SUFFIX,max.ru,REJECT") < mh.index("DOMAIN-SUFFIX,ru,DIRECT")
assert mh.index("DOMAIN-SUFFIX,oneme.ru,REJECT") < mh.index("DOMAIN-SUFFIX,ru,DIRECT")

hp = tpls["happ_deeplink"]
assert hp.startswith("happ://routing/onadd/")
decoded_hp = json.loads(base64.b64decode(hp.split("happ://routing/onadd/", 1)[1]))
assert decoded_hp["RouteOrder"] == "block-proxy-direct"
assert "domain:max.ru" in decoded_hp["BlockSites"]
assert "geoip:ru" in decoded_hp["DirectIp"]

print("  [OK] Xray single, multi-hop cascade, balancer, Xray/Sing-box/Mihomo/Happ шаблоны проверены")
PYEOF

echo "==> 5. Интеграционный тест REST API и миграции клиентов (mock Remnawave v3 + 3x-ui SQLite + Marzban)"
python3 - "$ROOT" "$TMP" <<'PYEOF'
import http.server, json, sqlite3, subprocess, sys, threading
from pathlib import Path

root = Path(sys.argv[1])
tmp = Path(sys.argv[2])

state = {
    "users": [
        {
            "id": 1,
            "uuid": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
            "username": "alice",
            "status": "ACTIVE",
            "vlessUuid": "11111111-2222-3333-4444-555555555555",
            "trojanPassword": "tpw",
            "shortUuid": "alice123",
            "trafficLimitBytes": 10737418240,
            "trafficLimitStrategy": "MONTH",
            "expireAt": "2027-01-01T00:00:00.000Z",
            "description": "vip",
            "activeInternalSquads": [{"uuid": "sq-1"}],
        }
    ],
    "profiles": [],
    "nodes": [],
    "hosts": [],
    "squads": [{"uuid": "sq-1", "name": "Default-Squad", "inbounds": []}],
    "templates": [],
    "sub_settings": {"uuid": "ss-1", "customResponseHeaders": {}},
}

class MockHandler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass
    def _send(self, code, obj):
        body = json.dumps({"response": obj}).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def _read_json(self):
        n = int(self.headers.get("Content-Length", "0"))
        return json.loads(self.rfile.read(n).decode("utf-8")) if n else {}
    def do_GET(self):
        p = self.path.split("?")[0]
        if p == "/api/keygen":
            self._send(200, {"pubKey": "MOCK_NODE_SECRET"})
        elif p == "/api/config-profiles":
            self._send(200, {"configProfiles": state["profiles"]})
        elif p == "/api/nodes":
            self._send(200, state["nodes"])
        elif p == "/api/hosts":
            self._send(200, state["hosts"])
        elif p == "/api/internal-squads":
            self._send(200, {"internalSquads": state["squads"]})
        elif p == "/api/subscription-templates":
            self._send(200, {"templates": state["templates"]})
        elif p == "/api/subscription-settings":
            self._send(200, state["sub_settings"])
        elif p == "/api/users":
            self._send(200, {"total": len(state["users"]), "users": state["users"]})
        else:
            self._send(404, {"error": p})
    def do_POST(self):
        p = self.path.split("?")[0]
        b = self._read_json()
        if p == "/api/auth/register":
            self._send(201, {"accessToken": "jwt-mock"})
        elif p == "/api/tokens":
            self._send(201, {"token": "rw-mock-token"})
        elif p == "/api/config-profiles":
            prof = {
                "uuid": "prof-1",
                "name": b["name"],
                "config": b["config"],
                "inbounds": [
                    {"uuid": "ib-xhttp", "tag": "VLESS-XHTTP-IN", "network": "xhttp"},
                    {"uuid": "ib-hy2", "tag": "HYSTERIA2-IN", "network": "hysteria"},
                ],
            }
            state["profiles"].append(prof)
            self._send(201, prof)
        elif p == "/api/nodes":
            state["nodes"].append(b)
            self._send(201, b)
        elif p == "/api/hosts":
            state["hosts"].append(b)
            self._send(201, b)
        elif p == "/api/subscription-templates":
            state["templates"].append({"uuid": f"tpl-{len(state['templates'])+1}", **b})
            self._send(201, b)
        elif p == "/api/users":
            u = {"id": len(state["users"]) + 1, "uuid": f"u-{len(state['users'])+1}", **b}
            state["users"].append(u)
            self._send(201, u)
        else:
            self._send(404, {"error": p})
    def do_PATCH(self):
        p = self.path.split("?")[0]
        b = self._read_json()
        self._send(200, b)

srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), MockHandler)
port = srv.server_address[1]
t = threading.Thread(target=srv.serve_forever, daemon=True)
t.start()
base = f"http://127.0.0.1:{port}"

try:
    # bootstrap-auth
    out = subprocess.check_output([
        sys.executable, str(root / "tools/remna_api.py"), "bootstrap-auth",
        "--url", base, "--username", "admin", "--password", "Secret12345!"
    ], text=True)
    auth = json.loads(out)
    assert auth["api_token"] == "rw-mock-token"
    assert auth["node_secret_key"] == "MOCK_NODE_SECRET"

    # build-server-config + provision
    prof_path = tmp / "prof.json"
    subprocess.check_call([
        sys.executable, str(root / "tools/remna_api.py"), "build-server-config",
        "--routing-lists", str(root / "config/routing-lists.json"),
        "--domain", "demo.example.org", "--cert", "/c.pem", "--key", "/k.pem",
        "--enable-xhttp", "--enable-hysteria2", "--block-ru", "--output", str(prof_path)
    ])
    prov = json.loads(subprocess.check_output([
        sys.executable, str(root / "tools/remna_api.py"), "provision",
        "--url", base, "--token", "rw-mock-token",
        "--profile-name", "easy-demo", "--profile-file", str(prof_path),
        "--domain", "demo.example.org", "--create-node", "--enable-xhttp", "--enable-hysteria2"
    ], text=True))
    assert prov["profile_uuid"] == "prof-1"
    assert len(state["nodes"]) == 1 and len(state["hosts"]) == 2

    # push-client-templates
    tdir = tmp / "ctpls"
    subprocess.check_call([
        sys.executable, str(root / "tools/remna_api.py"), "push-client-templates",
        "--url", base, "--token", "rw-mock-token",
        "--routing-lists", str(root / "config/routing-lists.json"),
        "--server-domain", "demo.example.org", "--out-dir", str(tdir)
    ])
    assert len(state["templates"]) == 3
    assert (tdir / "happ-routing-deeplink.txt").is_file()

    # export & import Remnawave users
    exp = tmp / "users.json"
    subprocess.check_call([
        sys.executable, str(root / "tools/remna_migrate.py"), "export-remnawave",
        "--url", base, "--token", "rw-mock-token", "--output", str(exp)
    ])
    assert json.loads(exp.read_text())["count"] == 1

    # 3x-ui SQLite test
    db_path = tmp / "x-ui.db"
    conn = sqlite3.connect(str(db_path))
    conn.execute("CREATE TABLE inbounds (remark TEXT, settings TEXT)")
    conn.execute("INSERT INTO inbounds VALUES (?, ?)", (
        "de-vless",
        json.dumps({"clients": [{"id": "99999999-8888-7777-6666-555555555555", "email": "bob@xui", "enable": True, "totalGB": 5368709120, "expiryTime": 1893456000000, "subId": "bobsub"}]})
    ))
    conn.commit(); conn.close()
    res_xui = json.loads(subprocess.check_output([
        sys.executable, str(root / "tools/remna_migrate.py"), "import-3xui",
        "--input", str(db_path), "--url", base, "--token", "rw-mock-token"
    ], text=True))
    assert res_xui["created"] == 1

    # Marzban JSON test
    mzb = tmp / "marzban.json"
    mzb.write_text(json.dumps({"users": [
        {"username": "carol", "status": "active", "data_limit": 0, "proxies": {"vless": {"id": "77777777-6666-5555-4444-333333333333"}}, "expire": 1893456000}
    ]}))
    res_mzb = json.loads(subprocess.check_output([
        sys.executable, str(root / "tools/remna_migrate.py"), "import-marzban",
        "--input", str(mzb), "--url", base, "--token", "rw-mock-token"
    ], text=True))
    assert res_mzb["created"] == 1

    # ensure-cascade-user
    cu = json.loads(subprocess.check_output([
        sys.executable, str(root / "tools/remna_api.py"), "ensure-cascade-user",
        "--url", base, "--token", "rw-mock-token", "--username", "relay-exit-1", "--squad-uuid", "sq-1"
    ], text=True))
    assert cu["username"] == "relay-exit-1"

    assert len(state["users"]) == 4, [u["username"] for u in state["users"]]
    print("  [OK] API bootstrap, provision, templates, export, 3x-ui SQLite, Marzban JSON, cascade user — всё успешно!")
finally:
    srv.shutdown()
PYEOF

echo "==> 6. Проверка регулярных выражений fail2ban (404 -> 429 -> 503 + probe + chain)"
python3 - "$ROOT" <<'PYEOF'
import re, sys
from pathlib import Path

f2b_src = (Path(sys.argv[1]) / "lib" / "fail2ban.sh").read_text(encoding="utf-8")
blocks = re.findall(
    r"cat > /etc/fail2ban/filter\.d/(easy-remna-[^.]+\.conf) <<'EOF'\n(.*?)\nEOF",
    f2b_src,
    flags=re.S,
)
assert len(blocks) == 5, f"Expected 5 filters, found {len(blocks)}"
host_re = r"(?:\d{1,3}(?:\.\d{1,3}){3}|[0-9a-fA-F:]+)"

filters = {}
for name, body in blocks:
    fr = re.search(r"(?m)^failregex\s*=\s*(.+)$", body).group(1).replace("<HOST>", host_re)
    ir_m = re.search(r"(?m)^ignoreregex\s*=\s*(.*)$", body)
    ir = ir_m.group(1).strip().replace("<HOST>", host_re) if ir_m else ""
    filters[name] = (re.compile(fr), re.compile(ir) if ir else None)

def matched(fname, line):
    fr, ir = filters[fname]
    if ir and ir.search(line):
        return False
    return bool(fr.search(line))

l200 = '198.51.100.7 - [07/Dec/2026:22:15:01 +0000] "GET /projects.html HTTP/2.0" 200 4120 "-" "Mozilla/5.0" host="example.com" proto="HTTP/2.0"'
l404 = '198.51.100.7 - [07/Dec/2026:22:15:02 +0000] "GET /secret-admin HTTP/2.0" 404 1824 "-" "curl/8.5" host="example.com" proto="HTTP/2.0"'
lfav = '198.51.100.7 - [07/Dec/2026:22:15:02 +0000] "GET /favicon.ico HTTP/2.0" 404 120 "-" "Mozilla/5.0" host="example.com" proto="HTTP/2.0"'
l429 = '198.51.100.7 - [07/Dec/2026:22:15:03 +0000] "GET /page-99 HTTP/2.0" 429 1400 "-" "ffuf" host="example.com" proto="HTTP/2.0"'
l503 = '2001:db8::42 - [07/Dec/2026:22:15:04 +0000] "GET /page-100 HTTP/2.0" 503 1400 "-" "ffuf" host="example.com" proto="HTTP/2.0"'
lenv = '198.51.100.9 - [07/Dec/2026:22:15:05 +0000] "GET /.env HTTP/1.1" 404 1824 "-" "scanner" host="example.com" proto="HTTP/1.1"'

assert not matched("easy-remna-404.conf", l200)
assert matched("easy-remna-404.conf", l404)
assert not matched("easy-remna-404.conf", lfav), "favicon.ico must be ignored"
assert matched("easy-remna-429.conf", l429)
assert not matched("easy-remna-429.conf", l404)
assert matched("easy-remna-503.conf", l503)
assert all(matched("easy-remna-chain.conf", x) for x in (l404, l429, l503))
assert not matched("easy-remna-chain.conf", l200)
assert matched("easy-remna-probe.conf", lenv)
assert not matched("easy-remna-probe.conf", l404)
print("  [OK] Все 5 фильтров fail2ban проверены (IPv4 + IPv6 + ignoreregex)")
PYEOF

echo "==> 7. Проверка рандомизации кредов, поддоменов, путей и отсутствия статичных cookie/путей"
bash -c "
set -euo pipefail
source '${ROOT}/lib/common.sh'

u1=\$(gen_random_username 14); u2=\$(gen_random_username 14)
[[ \"\$u1\" =~ ^[a-z][a-z0-9]{13}\$ && \"\$u1\" != 'admin' && \"\$u1\" != \"\$u2\" ]]

pw=\$(gen_strong_password 28)
python3 - \"\$pw\" <<'PY'
import re, sys
p = sys.argv[1]
assert len(p) == 28, len(p)
assert re.search(r'[a-z]', p) and re.search(r'[A-Z]', p) and re.search(r'[0-9]', p)
assert re.search(r'[@!%*?_\-+]', p)
assert '\$' not in p and '\"' not in p and \"'\" not in p
PY

s1=\$(gen_random_subdomain example.org); s2=\$(gen_random_subdomain example.org)
[[ \"\$s1\" != \"\$s2\" && \"\$s1\" == *.example.org ]]
[[ \"\$s1\" != *panel* && \"\$s1\" != *sub* && \"\$s1\" != *vpn* ]]

ck=\$(gen_random_ident s 10); qp=\$(gen_random_ident k 10)
[[ \"\$ck\" =~ ^s[a-z0-9]{9}\$ && \"\$qp\" =~ ^k[a-z0-9]{9}\$ ]]

xp=\$(gen_slug_path)
[[ \"\$xp\" =~ ^/[a-z0-9]+/[0-9a-f]{8}-[0-9a-f]{12}\$ ]]

np=\$(gen_random_port 18000 58999)
(( np >= 18000 && np <= 58999 ))

# Убеждаемся, что в lib/nginx.sh нет захардкоженных er_gate / er-logout / rw-admin
! grep -qE 'cookie_er_gate|er_gate=|/er-logout|rw-admin' '${ROOT}/lib/nginx.sh'

# Убеждаемся, что config.example.env оставляет креды и адреса панели/подписок пустыми для авто-рандомизации
for k in PANEL_DOMAIN SUB_DOMAIN ADMIN_USER ADMIN_PASSWORD XHTTP_PATH PANEL_COOKIE_NAME PANEL_SECRET_PARAM PANEL_SECRET_KEY PANEL_REDIRECT_PATH PANEL_LOGOUT_PATH SUB_PREFIX SUB_REDIRECT_PATH NODE_PORT; do
    grep -qE \"^\${k}=\\\"\\\"\" '${ROOT}/examples/config.example.env' || { echo \"FAIL: \${k} not empty in config.example.env\"; exit 1; }
done
grep -qE '^DECOY_THEME=\"random\"' '${ROOT}/examples/config.example.env'
"
echo "  [OK] Рандомизация логина, 28-симв. пароля, поддоменов, cookie, путей, XHTTP, NODE_PORT и заглушки проверена"

echo "==> 8. Проверка модуля обхода «белых списков» (anti-dpi, CDN packet-up, fragment, metadata, Salamander)"
python3 - "$ROOT" "$TMP" <<'PYEOF'
import json, sys
from pathlib import Path

root = Path(sys.argv[1])
tmp = Path(sys.argv[2])
sys.path.insert(0, str(root / "tools"))
import remna_api as ra

lists = ra.load_routing_lists(root / "config" / "routing-lists.json")

# 8a. Режим CDN + anti-dpi + fragment в каскаде (fragment только на TCP XHTTP, НЕ на Hysteria2!)
cfg_wl = ra.build_server_config(
    routing_lists=lists,
    domain="demo.example.org",
    cert_path="/c.pem",
    key_path="/k.pem",
    enable_xhttp=True,
    enable_hysteria2=True,
    wl_anti_dpi=True,
    wl_xpadding="120-900",
    wl_sc_max_post=512000,
    wl_cdn_xhttp_path="/feed/a1b2c3d4-e5f60718293a",
    wl_fragment=True,
    wl_fragment_length="50-100",
    wl_fragment_interval="10-20",
    hy2_salamander_pass="",
    cascade_data={
        "strategy": "leastPing",
        "upstreams": [
            {"tag": "exit-xhttp", "protocol": "xhttp", "address": "e1.example.org", "port": 443, "auth": "11111111-1111-1111-1111-111111111111", "path": "/p1", "mode": "packet-up", "download_domain": "dl.example.org"},
            {"tag": "exit-hy2", "protocol": "hysteria2", "address": "e2.example.org", "port": 443, "auth": "hy2-pw"},
        ],
    },
)
assert "reality" not in json.dumps(cfg_wl).lower(), "Reality must NOT appear in whitelist profile!"

# 3 инбаунда: основной XHTTP, резервный XHTTP-CDN (packet-up), Hysteria2 (без Salamander по умолчанию)
ib_by_tag = {ib["tag"]: ib for ib in cfg_wl["inbounds"]}
assert set(ib_by_tag.keys()) == {"VLESS-XHTTP-IN", "VLESS-XHTTP-CDN-IN", "HYSTERIA2-IN"}
assert ib_by_tag["VLESS-XHTTP-IN"]["streamSettings"]["xhttpSettings"]["xPaddingBytes"] == "120-900"
cdn_xs = ib_by_tag["VLESS-XHTTP-CDN-IN"]["streamSettings"]["xhttpSettings"]
assert cdn_xs["mode"] == "packet-up" and cdn_xs["scMaxEachPostBytes"] == 512000
assert "finalmask" not in ib_by_tag["HYSTERIA2-IN"]["streamSettings"], "Salamander must be OFF by default to keep HTTP/3 decoy!"

# Блокировка облачных metadata IP (169.254.0.0/16, 100.64.0.0/10, fd00:ec2::254/128)
blocked_ips = [ip for r in cfg_wl["routing"]["rules"] if r.get("outboundTag") == "BLOCK" for ip in r.get("ip", [])]
assert "169.254.0.0/16" in blocked_ips and "100.64.0.0/10" in blocked_ips and "fd00:ec2::254/128" in blocked_ips

# FRAGMENT-OUT привязан к TCP XHTTP, но НЕ к UDP Hysteria2
ob_by_tag = {o["tag"]: o for o in cfg_wl["outbounds"]}
assert "FRAGMENT-OUT" in ob_by_tag
assert ob_by_tag["FRAGMENT-OUT"]["settings"]["fragment"]["packets"] == "tlshello"
assert ob_by_tag["exit-xhttp"]["streamSettings"]["sockopt"]["dialerProxy"] == "FRAGMENT-OUT"
assert ob_by_tag["exit-xhttp"]["streamSettings"]["xhttpSettings"]["extra"]["downloadSettings"]["address"] == "dl.example.org"
assert "sockopt" not in ob_by_tag["exit-hy2"]["streamSettings"], "UDP Hysteria2 must NOT use TCP fragment dialerProxy!"

# 8b. Явное включение опционального Salamander
cfg_sal = ra.build_server_config(
    routing_lists=lists,
    domain="demo.example.org",
    cert_path="/c.pem",
    key_path="/k.pem",
    hy2_salamander_pass="RandomSalPass1234567890",
)
hy2_sal = [ib for ib in cfg_sal["inbounds"] if ib["tag"] == "HYSTERIA2-IN"][0]
assert hy2_sal["streamSettings"]["finalmask"]["udp"][0]["type"] == "salamander"
assert hy2_sal["streamSettings"]["finalmask"]["udp"][0]["settings"]["password"] == "RandomSalPass1234567890"

# 8c. Клиентские шаблоны с fragment + split downloadSettings extra
tpls_wl = ra.build_client_templates(
    lists,
    "demo.example.org",
    wl_anti_dpi=True,
    wl_fragment=True,
    wl_download_domain="dl.example.org",
    wl_download_path="/feed/a1b2c3d4-e5f60718293a",
)
assert any(o.get("tag") == "fragment" for o in tpls_wl["xray_json"]["outbounds"])
ex = tpls_wl["whitelist_xhttp_extra"]
assert ex["xmux"]["cMaxReuseTimes"] == "16-32"
assert ex["downloadSettings"]["address"] == "dl.example.org"

print("  [OK] Обход БС: dual XHTTP packet-up, padding/xmux, downloadSettings, TCP-only fragment, cloud metadata block, опц. Salamander")
PYEOF

echo "==> 9. End-to-end тест интерактивного мастера (wizard --save-only: быстрый + правка шага)"
WIZ_OUT="${TMP}/wizard-generated.env"
# Входные ответы:
#   1 (быстрый режим)
#   1 (роль single)
#   demo.example.org (домен)
#   1 (случайные поддомены)
#   "" (email по умолчанию)
#   1 (HTTP-01)
#   2 (whitelist: anti-dpi)
#   2 (заглушка alpine-roast)
#   1 (язык en)
#   n (без Telegram)
#   8 (редактируем шаг 8 прямо со сводки!)
#   5 (меняем заглушку на meridian-log)
#   2 (меняем язык на ru)
#   y (подтверждаем и сохраняем!)
printf '1\n1\n1\ndemo.example.org\n1\n\n1\n2\n2\n1\nn\n8\n5\n2\ny\n' \
    | env -u SSH_CLIENT -u SSH_CONNECTION -u UI_LANG -u EASY_REMNA_LANG bash "${ROOT}/easy-remna.sh" wizard --offline-probe --save-only "$WIZ_OUT" >/dev/null

bash -c "
set -euo pipefail
source '${WIZ_OUT}'
[[ \"\$ROLE\" == 'single' ]]
[[ \"\$MAIN_DOMAIN\" == 'demo.example.org' ]]
[[ \"\$PANEL_DOMAIN\" == *.demo.example.org && \"\$PANEL_DOMAIN\" != 'panel.demo.example.org' ]]
[[ \"\$SUB_DOMAIN\" == *.demo.example.org && \"\$SUB_DOMAIN\" != 'sub.demo.example.org' && \"\$SUB_DOMAIN\" != \"\$PANEL_DOMAIN\" ]]
[[ \"\$ADMIN_USER\" != 'admin' && \${#ADMIN_USER} -eq 14 ]]
[[ \${#ADMIN_PASSWORD} -eq 28 ]]
[[ \"\$WL_MODE\" == 'anti-dpi' && \"\$WL_ANTI_DPI\" == 'true' && \"\$WL_FRAGMENT\" == 'true' ]]
[[ \"\$DECOY_THEME\" == 'meridian-log' && \"\$DECOY_LANG\" == 'ru' ]]
[[ -n \"\$PANEL_COOKIE_NAME\" && -n \"\$PANEL_SECRET_PARAM\" && -n \"\$PANEL_SECRET_KEY\" ]]
[[ -n \"\$PANEL_REDIRECT_PATH\" && -n \"\$PANEL_LOGOUT_PATH\" && -n \"\$SUB_PREFIX\" && -n \"\$SUB_REDIRECT_PATH\" ]]
[[ \"\$XHTTP_PATH\" == /*/* ]]
(( NODE_PORT >= 18000 && NODE_PORT <= 58999 ))
"
echo "  [OK] Интерактивный мастер (быстрый режим + правка шага 8 + полная рандомизация + экспорт .env) работает!"

echo "==> 10. End-to-end тест донастройки уже установленного сервера (reconfigure --save-only + diff)"
RECONF_OUT="${TMP}/wizard-reconfigured.env"
# Берём уже сгенерированный WIZ_OUT и донастраиваем ТОЛЬКО разделы 3 (ротация секретов), 7 (заглушка) и 8 (fail2ban)
# Ввод:
#   "3 7 8" (выбор разделов)
#   y (оставить cookie-gate), y (ротировать cookie/секрет/редиректы)
#   6 (заглушка botanica-lab), 1 (язык en)
#   "" (SSH порт без изменений), "203.0.113.10" (whitelist IP), "20" (404), "10" (429), "6" (503), "25" (chain)
#   y (подтвердить сохранение)
DIFF_LOG="${TMP}/reconf-diff.txt"
printf '3 7 8\ny\ny\n6\n1\n\n203.0.113.10\n20\n10\n6\n25\ny\n' \
    | env -u SSH_CLIENT -u SSH_CONNECTION bash "${ROOT}/easy-remna.sh" reconfigure \
        --offline-probe --config "$WIZ_OUT" --save-only "$RECONF_OUT" > "$DIFF_LOG"

bash -c "
set -euo pipefail
source '${WIZ_OUT}'
OLD_PANEL=\"\$PANEL_DOMAIN\"; OLD_SUB=\"\$SUB_DOMAIN\"; OLD_USER=\"\$ADMIN_USER\"; OLD_PW=\"\$ADMIN_PASSWORD\"
OLD_XHTTP=\"\$XHTTP_PATH\"; OLD_PORT=\"\$NODE_PORT\"; OLD_CK=\"\$PANEL_COOKIE_NAME\"; OLD_SK=\"\$PANEL_SECRET_KEY\"

source '${RECONF_OUT}'
# Нетронутые разделы обязаны сохраниться 1-в-1!
[[ \"\$PANEL_DOMAIN\" == \"\$OLD_PANEL\" && \"\$SUB_DOMAIN\" == \"\$OLD_SUB\" ]]
[[ \"\$ADMIN_USER\" == \"\$OLD_USER\" && \"\$ADMIN_PASSWORD\" == \"\$OLD_PW\" ]]
[[ \"\$XHTTP_PATH\" == \"\$OLD_XHTTP\" && \"\$NODE_PORT\" == \"\$OLD_PORT\" ]]
# Изменённые разделы обязаны обновиться!
[[ \"\$PANEL_COOKIE_NAME\" != \"\$OLD_CK\" && \"\$PANEL_SECRET_KEY\" != \"\$OLD_SK\" ]]
[[ \"\$DECOY_THEME\" == 'botanica-lab' && \"\$DECOY_LANG\" == 'en' ]]
[[ \"\$F2B_IGNORE_IPS\" == '203.0.113.10' && \"\$F2B_404_MAXRETRY\" == '20' && \"\$F2B_503_MAXRETRY\" == '6' ]]
# В diff-выводе показаны только затронутые компоненты (БЕЗ Let's Encrypt SSL и БЕЗ Xray!)
grep -q 'DECOY_THEME' '${DIFF_LOG}'
grep -q 'Сайт-заглушка' '${DIFF_LOG}'
grep -q 'Nginx reload' '${DIFF_LOG}'
grep -q 'fail2ban' '${DIFF_LOG}'
! grep -q \"Let's Encrypt SSL\" '${DIFF_LOG}'
"
echo "  [OK] Донастройка (мультивыбор 3 7 8, diff, сохранение неизменённых полей, точечный список сервисов) работает!"

echo "==> 11. Проверка 1-click установщика (install.sh из tarball с сохранением client-templates)"
FAKE_TAR="${TMP}/easy-remna-main.tar.gz"
FAKE_DEST="${TMP}/opt-easy-remna"
FAKE_BIN="${TMP}/bin/easy-remna"
tar -C "$(dirname "$ROOT")" --exclude='.git' --exclude='__pycache__' -czf "$FAKE_TAR" "$(basename "$ROOT")"
mkdir -p "${FAKE_DEST}/client-templates"
echo "keep-me" > "${FAKE_DEST}/client-templates/custom.txt"
EASY_REMNA_SKIP_ROOT_CHECK=1 \
EASY_REMNA_LOCAL_ARCHIVE="$FAKE_TAR" \
EASY_REMNA_DIR="$FAKE_DEST" \
EASY_REMNA_BIN="$FAKE_BIN" \
    bash "${ROOT}/install.sh" --update-only >/dev/null
[[ -L "$FAKE_BIN" && -x "${FAKE_DEST}/easy-remna.sh" ]]
[[ "$(cat "${FAKE_DEST}/client-templates/custom.txt")" == "keep-me" ]]
"$FAKE_BIN" --version | grep -q 'easy-remna '
echo "  [OK] install.sh распаковывает архив, создаёт symlink и сохраняет client-templates"

echo "==> 12. Проверка single-VPS CDN обхода БС (9 пресетов, CIDR collapse, multi-CDN Hosts, Nginx anti-cache, wizard)"
python3 - "$ROOT" "$TMP" <<'PYEOF'
import http.server, json, subprocess, sys, threading
from pathlib import Path

root = Path(sys.argv[1])
tmp = Path(sys.argv[2])
sys.path.insert(0, str(root / "tools"))
import cdn_helper as ch

# 12a. Каталог из 9 провайдеров
cat = ch.load_catalog(root / "config" / "cdn-providers.json")
expected_ids = {"vk", "yandex", "edgecenter", "selectel", "gcore", "cloudflare", "fastly", "cloudfront", "custom"}
assert set(cat.keys()) == expected_ids, f"Unexpected providers: {set(cat.keys())}"
for pid in ("vk", "yandex", "edgecenter", "selectel"):
    assert cat[pid]["ru_whitelist_tier"] == "high"
    assert cat[pid]["sc_max_post_bytes"] == 500000
    assert cat[pid]["ip_sources"], f"{pid} must have ip_sources"

# 12b. Парсинг всех форматов публичных IP-фидов + схлопывание + защита от 0.0.0.0/0
assert ch.parse_cidrs_from_payload("text_lines", "# cmt\n173.245.48.0/20\n2400:cb00::/32\n") == ["173.245.48.0/20", "2400:cb00::/32"]
assert ch.parse_cidrs_from_payload("gcore_json", json.dumps({"addresses": ["92.223.96.0/22"], "addresses_v6": ["2a03:90c0::/32"]})) == ["92.223.96.0/22", "2a03:90c0::/32"]
assert ch.parse_cidrs_from_payload("fastly_json", json.dumps({"addresses": ["23.235.32.0/20"], "ipv6_addresses": ["2a04:4e40::/32"]})) == ["23.235.32.0/20", "2a04:4e40::/32"]
assert ch.parse_cidrs_from_payload("aws_cloudfront", json.dumps({
    "prefixes": [{"service": "CLOUDFRONT", "ip_prefix": "13.32.0.0/15"}, {"service": "EC2", "ip_prefix": "3.0.0.0/8"}],
    "ipv6_prefixes": [{"service": "CLOUDFRONT", "ipv6_prefix": "2600:9000::/28"}],
})) == ["13.32.0.0/15", "2600:9000::/28"]
assert ch.parse_cidrs_from_payload("ripestat_asn", json.dumps({
    "data": {"prefixes": [{"prefix": "5.61.16.0/22"}, {"prefix": "5.61.20.0/22"}]}
})) == ["5.61.16.0/22", "5.61.20.0/22"]
assert ch.parse_cidrs_from_payload("json_prefixes", json.dumps({"prefixes": ["84.201.128.0/18", {"prefix": "158.160.0.0/16"}]})) == ["84.201.128.0/18", "158.160.0.0/16"]

collapsed = ch.collapse_valid_cidrs(["5.61.16.0/22", "5.61.20.0/22", "0.0.0.0/0", "::/0", "1.0.0.0/4", "not-an-ip", "2a00:1148::/32"])
assert collapsed == ["5.61.16.0/21", "2a00:1148::/32"], f"Bad collapse: {collapsed}"
assert ch.resolve_realip_header(["cloudflare"], cat) == "CF-Connecting-IP"
assert ch.resolve_realip_header(["fastly"], cat) == "Fastly-Client-IP"
assert ch.resolve_realip_header(["vk", "cloudflare"], cat) == "X-Forwarded-For"

# 12c. Мульти-CDN реестр (add / list / server-names / active-providers / remove) + генерация инструкций
fronts_file = tmp / "cdn-fronts.json"
subprocess.check_call([
    sys.executable, str(root / "tools/cdn_helper.py"), "add-front",
    "--file", str(fronts_file), "--provider", "vk",
    "--domain", "cdn-vk.example.org", "--download-domain", "cdn-ya.example.org",
], stdout=subprocess.DEVNULL)
subprocess.check_call([
    sys.executable, str(root / "tools/cdn_helper.py"), "add-front",
    "--file", str(fronts_file), "--provider", "yandex",
    "--domain", "cdn-ya.example.org",
], stdout=subprocess.DEVNULL)
provs = subprocess.check_output([sys.executable, str(root / "tools/cdn_helper.py"), "active-providers", "--file", str(fronts_file)], text=True).strip()
assert provs == "vk,yandex", provs
snames = subprocess.check_output([sys.executable, str(root / "tools/cdn_helper.py"), "server-names", "--file", str(fronts_file), "origin.example.org"], text=True).strip().split()
assert {"cdn-vk.example.org", "cdn-ya.example.org", "origin.example.org"}.issubset(set(snames))

guide_vk = tmp / "guide-vk.txt"
subprocess.check_call([
    sys.executable, str(root / "tools/cdn_helper.py"), "generate-guide",
    "--provider", "vk", "--origin-domain", "origin.example.org",
    "--cdn-domain", "cdn-vk.example.org", "--cdn-path", "/media/a1b2-c3d4e5",
    "--origin-header", "X-Edge-Ab12", "--origin-secret", "SuperSecretToken1234",
    "--proxy-sub", "--sub-prefix", "sub99xyz",
    "--download-domain", "cdn-ya.example.org",
    "--output", str(guide_vk), "--quiet",
])
gtxt = guide_vk.read_text(encoding="utf-8")
for needle in ("VK Cloud CDN", "TTL = 0", "/media/a1b2-c3d4e5*", "origin.example.org", "X-Edge-Ab12: SuperSecretToken1234", "https://cdn-vk.example.org/sub99xyz/<shortUuid>", "cdn-ya.example.org"):
    assert needle in gtxt, f"Missing '{needle}' in VK CDN guide"

# 12d. remna_api.py provision + push-client-templates с несколькими CDN-фронтами (VK + Yandex)
cdn_prof = tmp / "cdn-prof.json"
subprocess.check_call([
    sys.executable, str(root / "tools/remna_api.py"), "build-server-config",
    "--routing-lists", str(root / "config/routing-lists.json"),
    "--domain", "origin.example.org", "--cert", "/c.pem", "--key", "/k.pem",
    "--enable-xhttp", "--enable-hysteria2", "--block-ru",
    "--wl-anti-dpi", "--wl-sc-max-post", "500000",
    "--wl-cdn-xhttp-path", "/media/a1b2-c3d4e5",
    "--output", str(cdn_prof),
])
assert "reality" not in cdn_prof.read_text(encoding="utf-8").lower()

m_state = {
    "nodes": [{"uuid": "node-1", "name": "Main-Node", "address": "127.0.0.1", "configProfile": {"activeConfigProfileUuid": "p1", "activeInbounds": ["ib-x", "ib-h"]}}],
    "hosts": [
        {"uuid": "h-old-bs", "remark": "DE XHTTP-CF [BS]", "inbound": {"configProfileInboundUuid": "ib-c"}},
    ],
    "squads": [{"uuid": "sq1", "name": "Default-Squad", "inbounds": ["ib-x", "ib-h"]}],
    "deleted_hosts": [],
    "patched_nodes": [],
    "patched_hosts": [],
}
class CdnMock(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def _send(self, code, obj):
        b = json.dumps({"response": obj}).encode("utf-8")
        self.send_response(code); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def _read(self):
        n = int(self.headers.get("Content-Length", "0"))
        return json.loads(self.rfile.read(n).decode("utf-8")) if n else {}
    def do_GET(self):
        p = self.path.split("?")[0]
        if p == "/api/config-profiles": self._send(200, {"configProfiles": []})
        elif p == "/api/nodes": self._send(200, m_state["nodes"])
        elif p == "/api/hosts": self._send(200, m_state["hosts"])
        elif p == "/api/internal-squads": self._send(200, {"internalSquads": m_state["squads"]})
        else: self._send(200, {})
    def do_POST(self):
        p = self.path.split("?")[0]; b = self._read()
        if p == "/api/config-profiles":
            self._send(201, {"uuid": "p1", "inbounds": [
                {"uuid": "ib-x", "tag": "VLESS-XHTTP-IN", "network": "xhttp"},
                {"uuid": "ib-c", "tag": "VLESS-XHTTP-CDN-IN", "network": "xhttp"},
                {"uuid": "ib-h", "tag": "HYSTERIA2-IN", "network": "hysteria"},
            ]})
        elif p == "/api/hosts":
            item = {"uuid": f"h-{len(m_state['hosts'])+1}", **b}
            m_state["hosts"].append(item); self._send(201, item)
        elif p == "/api/internal-squads":
            sq = {"uuid": f"sq-{len(m_state['squads'])+1}", **b}
            m_state["squads"].append(sq); self._send(201, sq)
        else: self._send(201, b)
    def do_PATCH(self):
        p = self.path.split("?")[0]; b = self._read()
        if p.startswith("/api/nodes"):
            m_state["patched_nodes"].append(b)
        elif p.startswith("/api/hosts"):
            m_state["patched_hosts"].append(b)
            for h in m_state["hosts"]:
                if h.get("uuid") == b.get("uuid"):
                    h.update(b)
        elif p.startswith("/api/internal-squads"):
            for s in m_state["squads"]:
                if s.get("uuid") == b.get("uuid"):
                    s.update(b)
        self._send(200, b)
    def do_DELETE(self):
        p = self.path.split("?")[0]
        if p.startswith("/api/hosts/"):
            hu = p.rsplit("/", 1)[-1]
            m_state["deleted_hosts"].append(hu)
            m_state["hosts"] = [h for h in m_state["hosts"] if h.get("uuid") != hu]
            self._send(200, {"deleted": hu})
        else:
            self._send(404, {})

msrv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), CdnMock)
threading.Thread(target=msrv.serve_forever, daemon=True).start()
mbase = f"http://127.0.0.1:{msrv.server_address[1]}"
try:
    # 1) Default-Squad (всем пользователям) + отдельный Anti-DPI connection + VK & Yandex CDN + удаление устаревшего h-old-bs
    p_res = json.loads(subprocess.check_output([
        sys.executable, str(root / "tools/remna_api.py"), "provision",
        "--url", mbase, "--token", "tok",
        "--profile-name", "p-cdn", "--profile-file", str(cdn_prof),
        "--domain", "origin.example.org", "--node-country", "DE",
        "--enable-xhttp", "--enable-hysteria2",
        "--wl-antidpi-host", "--wl-sync-bs-hosts",
        "--wl-cdn-xhttp-path", "/media/a1b2-c3d4e5",
        "--wl-cdn-fronts", str(fronts_file),
    ], text=True))
    assert p_res["bs_squad_mode"] == "default"
    assert "h-old-bs" in m_state["deleted_hosts"], "Stale BS host must be removed!"
    # Существующая нода обязана получить PATCH с новым ib-c в activeInbounds!
    assert m_state["patched_nodes"], "Existing node must be PATCHed with new activeInbounds!"
    assert set(m_state["patched_nodes"][-1]["configProfile"]["activeInbounds"]) == {"ib-x", "ib-c", "ib-h"}
    # В Default-Squad включены все 3 инбаунда (отдельный БС connection виден всем)
    assert set(m_state["squads"][0]["inbounds"]) == {"ib-x", "ib-c", "ib-h"}

    by_remark = {h["remark"]: h for h in m_state["hosts"]}
    assert {"DE XHTTP", "DE Hysteria2", "DE Обход БС · Anti-DPI", "DE Обход БС · VK CDN", "DE Обход БС · Yandex CDN"}.issubset(set(by_remark.keys())), list(by_remark.keys())
    # КРИТИЧНО: клиентский Host обязан совпадать с доменом CDN, а НЕ с origin.example.org!
    assert by_remark["DE Обход БС · VK CDN"]["host"] == "cdn-vk.example.org"
    assert by_remark["DE Обход БС · Yandex CDN"]["host"] == "cdn-ya.example.org"
    assert by_remark["DE Обход БС · VK CDN"]["xhttpExtraParams"]["scMaxEachPostBytes"] == 500000
    assert by_remark["DE Обход БС · VK CDN"]["xhttpExtraParams"]["downloadSettings"]["address"] == "cdn-ya.example.org"
    # Прямой DE XHTTP остаётся чистым (без xhttpExtraParams), а отдельный Anti-DPI connection — с xmux!
    assert "xhttpExtraParams" not in by_remark["DE XHTTP"]
    assert by_remark["DE Обход БС · Anti-DPI"]["xhttpExtraParams"]["xmux"]["cMaxReuseTimes"] == "16-32"

    # 2) Режим --wl-separate-squad: Default-Squad без CDN, отдельный сквад 'Whitelist-Bypass' только с ib-c!
    p_sep = json.loads(subprocess.check_output([
        sys.executable, str(root / "tools/remna_api.py"), "provision",
        "--url", mbase, "--token", "tok",
        "--profile-name", "p-cdn", "--profile-file", str(cdn_prof),
        "--domain", "origin.example.org", "--node-country", "DE",
        "--enable-xhttp", "--enable-hysteria2",
        "--wl-separate-squad", "--wl-sync-bs-hosts",
        "--wl-cdn-xhttp-path", "/media/a1b2-c3d4e5",
        "--wl-cdn-fronts", str(fronts_file),
    ], text=True))
    assert p_sep["bs_squad_mode"] == "separate" and p_sep["bs_squad_uuid"]
    sq_by_name = {s["name"]: s for s in m_state["squads"]}
    assert set(sq_by_name["Default-Squad"]["inbounds"]) == {"ib-x", "ib-h"}
    assert sq_by_name["Whitelist-Bypass"]["inbounds"] == ["ib-c"]
    assert m_state["patched_hosts"], "Existing CDN hosts must be updated via PATCH!"
finally:
    msrv.shutdown()

tpl_out = tmp / "cdn-tpls"
subprocess.check_call([
    sys.executable, str(root / "tools/remna_api.py"), "push-client-templates",
    "--routing-lists", str(root / "config/routing-lists.json"),
    "--server-domain", "origin.example.org", "--node-country", "DE",
    "--out-dir", str(tpl_out),
    "--xhttp-path", "/media/a1b2-c3d4e5", "--direct-xhttp-path", "/assets/direct",
    "--wl-anti-dpi", "--wl-antidpi-host",
    "--wl-cdn-fronts", str(fronts_file),
])
pf_extra = json.loads((tpl_out / "whitelist-cdn-fronts-extra.json").read_text(encoding="utf-8"))
assert len(pf_extra) == 2
vk_entry = next(v for v in pf_extra.values() if v["provider"] == "vk")
assert vk_entry["remark"] == "DE Обход БС · VK CDN"
assert vk_entry["extra"]["scMaxEachPostBytes"] == 500000
assert vk_entry["extra"]["scMinPostsIntervalMs"] == 35
assert vk_entry["extra"]["downloadSettings"]["address"] == "cdn-ya.example.org"

# Проверка DNS-маршрутизации кастомных CDN-доменов (через 77.88.8.8 БЕЗ !geoip:ru)
xc = json.loads((tpl_out / "xray-client.json").read_text(encoding="utf-8"))
cdn_dns = xc["dns"]["servers"][0]
assert cdn_dns["address"] == "77.88.8.8" and "expectIPs" not in cdn_dns
assert "full:cdn-vk.example.org" in cdn_dns["domains"] and "full:cdn-ya.example.org" in cdn_dns["domains"]
sc = json.loads((tpl_out / "singbox-client.json").read_text(encoding="utf-8"))
assert any(r.get("server") == "dns-direct" and "cdn-vk.example.org" in (r.get("domain") or []) for r in sc["dns"]["rules"])
mc = (tpl_out / "mihomo-client.yaml").read_text(encoding="utf-8")
assert "'cdn-vk.example.org': [77.88.8.8, 77.88.8.1]" in mc

# Проверка готовых vless:// шаблонов в whitelist-bs-connections.txt
bs_txt = (tpl_out / "whitelist-bs-connections.txt").read_text(encoding="utf-8")
assert "vless://<USER_UUID>@cdn-vk.example.org:443?" in bs_txt
assert "type=xhttp" in bs_txt and "mode=packet-up" in bs_txt
assert "DE Обход БС · Anti-DPI" in bs_txt and "DE Обход БС · VK CDN" in bs_txt

# Проверка наличия и полноты инструкции docs/CDN-SETUP.md
doc_md = (root / "docs" / "CDN-SETUP.md").read_text(encoding="utf-8")
for term in ("VK Cloud CDN", "Yandex Cloud CDN", "EdgeCenter CDN", "Selectel CDN", "Gcore CDN", "Cloudflare CDN", "Fastly CDN", "AWS CloudFront", "TTL = 0", "Whitelist-Bypass", "sub-preview"):
    assert term in doc_md, f"Missing '{term}' in docs/CDN-SETUP.md"

subprocess.check_call([
    sys.executable, str(root / "tools/cdn_helper.py"), "remove-front",
    "--file", str(fronts_file), "cdn-ya.example.org",
], stdout=subprocess.DEVNULL)
assert len(ch.load_fronts(fronts_file)["fronts"]) == 1
PYEOF

# 12e. Проверка генерации Nginx XHTTP-CDN блока (gzip off, no-store, 600s, Origin-Verify, multi-CDN server_name)
bash -c "
set -euo pipefail
SCRIPT_DIR='${ROOT}'
source '${ROOT}/lib/common.sh'
source '${ROOT}/lib/nginx.sh'
MAIN_DOMAIN='origin.example.org'
WL_CDN_ENABLED='true'
WL_CDN_DOMAIN='cdn-vk.example.org'
WL_CDN_ORIGIN_HEADER='X-Edge-A1B2'
WL_CDN_ORIGIN_SECRET='MySuperSecret12345'
WL_CDN_FRONTS_FILE='${TMP}/cdn-fronts.json'

blk=\$(_nginx_build_cdn_xhttp_block '/media/a1b2-c3d4e5' '/dev/shm/remnawave/xhttp-cdn.sock')
grep -q 'gzip off;' <<< \"\$blk\"
grep -q 'Cache-Control \"no-store, no-cache, must-revalidate, proxy-revalidate, max-age=0\" always;' <<< \"\$blk\"
grep -q 'Pragma \"no-cache\" always;' <<< \"\$blk\"
grep -q 'Expires \"0\" always;' <<< \"\$blk\"
grep -q 'proxy_read_timeout 600s;' <<< \"\$blk\"
grep -q 'if (\$http_x_edge_a1b2 != \"MySuperSecret12345\")' <<< \"\$blk\"
# Убеждаемся, что после закрывающей скобки if есть перевод строки (не склеено с client_max_body_size!)
! grep -q '}    client_max_body_size' <<< \"\$blk\"

sn=\$(_nginx_collect_main_server_names)
[[ \"\$sn\" == origin.example.org* && \"\$sn\" == *cdn-vk.example.org* ]]
"

# 12f. E2E тест мастера с выбором single-VPS VK Cloud CDN (режим 3 -> провайдер 1=vk -> отдельный сквад 2)
WIZ_CDN_OUT="${TMP}/wizard-vk-cdn.env"
# Ввод: 1(быстрый), 1(single), origin.example.org, 1(rand sub), ""(email), 1(http01),
#       3(cdn), 1(vk), cdn-vk.example.org, ""(sni=cdn-vk), y(proxy-sub), 2(separate squad Whitelist-Bypass),
#       y(origin-secret), cdn-ya.example.org(split dl),
#       0(decoy random), 1(en), n(no TG), y(save!)
printf '1\n1\n1\norigin.example.org\n1\n\n1\n3\n1\ncdn-vk.example.org\n\ny\n2\ny\ncdn-ya.example.org\n0\n1\nn\ny\n' \
    | env -u SSH_CLIENT -u SSH_CONNECTION -u UI_LANG -u EASY_REMNA_LANG bash "${ROOT}/easy-remna.sh" wizard --offline-probe --save-only "$WIZ_CDN_OUT" >/dev/null
bash -c "
set -euo pipefail
source '${WIZ_CDN_OUT}'
[[ \"\$WL_MODE\" == 'cdn' && \"\$WL_CDN_ENABLED\" == 'true' && \"\$WL_CDN_PROVIDER\" == 'vk' ]]
[[ \"\$WL_CDN_DOMAIN\" == 'cdn-vk.example.org' && \"\$WL_CDN_HOST_HEADER\" == 'cdn-vk.example.org' ]]
[[ \"\$WL_SC_MAX_POST_BYTES\" == '500000' && \"\$WL_SC_MIN_INTERVAL_MS\" == '35' ]]
[[ \"\$WL_CDN_PROXY_SUB\" == 'true' && \"\$WL_SUB_SEPARATE_SQUAD\" == 'true' ]]
[[ -n \"\$WL_CDN_ORIGIN_HEADER\" && \${#WL_CDN_ORIGIN_SECRET} -eq 28 ]]
[[ \"\$WL_DOWNLOAD_DOMAIN\" == 'cdn-ya.example.org' ]]
"
echo "  [OK] Single-VPS CDN (9 пресетов, CIDR collapse, multi-CDN Hosts, Nginx anti-cache + Origin-Verify, wizard VK CDN) проверен!"

echo "==> 13. Проверка выбора языка CLI (ru / en) и мультиязычной документации (ru / en / fa / zh-CN)"
bash "${ROOT}/easy-remna.sh" --lang en --help | grep -q 'Usage:'
bash "${ROOT}/easy-remna.sh" --lang ru --help | grep -q 'Использование:'
EASY_REMNA_LANG=en bash "${ROOT}/easy-remna.sh" whitelist cdn-providers | grep -q 'Supported CDN presets'
bash "${ROOT}/easy-remna.sh" --lang ru whitelist cdn-providers | grep -q 'Поддерживаемые CDN-пресеты'
bash "${ROOT}/easy-remna.sh" lang en | grep -q 'English (en)'

# Интерактивный выбор английского (2) в чистом мастере
WIZ_EN_OUT="${TMP}/wizard-en.env"
WIZ_EN_LOG="${TMP}/wizard-en.log"
printf '2\n1\n1\nen-demo.example.org\n1\n\n1\n2\n0\n1\nn\ny\n' \
    | env -u SSH_CLIENT -u SSH_CONNECTION -u UI_LANG -u EASY_REMNA_LANG bash "${ROOT}/easy-remna.sh" wizard --offline-probe --save-only "$WIZ_EN_OUT" > "$WIZ_EN_LOG"
grep -q 'Choose wizard mode:' "$WIZ_EN_LOG"
grep -q 'REVIEW CONFIGURATION BEFORE AUTO-INSTALL' "$WIZ_EN_LOG"
bash -c "set -euo pipefail; source '${WIZ_EN_OUT}'; [[ \"\$UI_LANG\" == 'en' && \"\$MAIN_DOMAIN\" == 'en-demo.example.org' ]]"

# Переключение языка en -> ru через reconfigure (раздел 12)
RECONF_LANG_OUT="${TMP}/wizard-lang-ru.env"
printf '12\n1\ny\n' \
    | env -u SSH_CLIENT -u SSH_CONNECTION -u UI_LANG -u EASY_REMNA_LANG bash "${ROOT}/easy-remna.sh" reconfigure \
        --offline-probe --config "$WIZ_EN_OUT" --save-only "$RECONF_LANG_OUT" >/dev/null
bash -c "set -euo pipefail; source '${RECONF_LANG_OUT}'; [[ \"\$UI_LANG\" == 'ru' ]]"

# Проверка всех 4 языков документации, относительных ссылок и 36 локализованных SVG
python3 - "$ROOT" <<'PYEOF'
import re, sys
import xml.etree.ElementTree as ET
from pathlib import Path

root = Path(sys.argv[1])
guides = ["CLIENTS.md", "CDN-SETUP.md", "CASCADE.md", "MIGRATION.md", "BACKUP-RESTORE.md", "OPERATIONS.md"]
locales = ("en", "fa", "zh-CN")
expected = [
    root / "README.md",
    root / "README.en.md",
    root / "README.fa.md",
    root / "README.zh-CN.md",
]
for g in guides:
    expected.append(root / "docs" / g)
    for lang in locales:
        expected.append(root / "docs" / lang / g)

link_re = re.compile(r'\[[^\]]+\]\(([^)#]+)(?:#[^)]*)?\)')
href_re = re.compile(r'href=["\']([^"\'#]+)(?:#[^"\']*)?["\']')
src_re = re.compile(r'src=["\']([^"\'#]+)(?:#[^"\']*)?["\']')
for mf in expected:
    assert mf.is_file() and mf.stat().st_size > 200, f"Missing/too small doc: {mf}"
    txt = mf.read_text(encoding="utf-8")
    for rx in (link_re, href_re, src_re):
        for m in rx.finditer(txt):
            tgt = m.group(1).strip()
            if not tgt or tgt.startswith(("http://", "https://", "mailto:", "happ://")):
                continue
            resolved = (mf.parent / tgt).resolve()
            assert resolved.exists(), f"Broken link/src in {mf}: {tgt}"

# Проверка 40 SVG (10 базовых ru + 10x3 локализованных en/fa/zh-CN, включая mascot.svg)
img_root = root / "docs" / "images"
base_svgs = sorted(p.name for p in img_root.glob("*.svg"))
assert len(base_svgs) == 10, f"Expected 10 base SVGs, got {len(base_svgs)}: {base_svgs}"
cyr_re = re.compile(r"[\u0400-\u04FF]")
total_svgs = 0
for sub in ("",) + locales:
    d = img_root / sub if sub else img_root
    names = sorted(p.name for p in d.glob("*.svg"))
    assert names == base_svgs, f"SVG set mismatch in {d}: {names}"
    for name in names:
        raw = (d / name).read_text(encoding="utf-8")
        ET.fromstring(raw)
        if sub:
            assert not cyr_re.search(raw), f"Untranslated Cyrillic in {sub}/{name}"
        total_svgs += 1

for lang in locales:
    rd = (root / f"README.{lang}.md").read_text(encoding="utf-8")
    assert not re.search(r'src=["\']docs/images/[^/"]+\.svg["\']', rd), f"Unlocalized image src in README.{lang}.md"
    loc_imgs = sorted(re.findall(rf'src=["\']docs/images/{re.escape(lang)}/([^/"]+\.svg)["\']', rd))
    assert loc_imgs == base_svgs, f"Missing localized SVG refs in README.{lang}.md: {loc_imgs}"

print(f"  [OK] i18n (ru/en CLI + wizard + reconfigure), {len(expected)} файлов документации и {total_svgs} SVG (ru/en/fa/zh-CN) валидны!")
PYEOF

echo ""
echo "✅ ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ УСПЕШНО!"
