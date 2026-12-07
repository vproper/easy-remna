<p align="center">
  <a href="README.md">🇷🇺 Русский</a> ·
  <strong>🇬🇧 English</strong> ·
  <a href="README.fa.md">🇮🇷 فارسی</a> ·
  <a href="README.zh-CN.md">🇨🇳 简体中文</a>
</p>

<p align="center">
  <img src="docs/images/en/banner.svg" alt="easy-remna — Remnawave v3+ Auto-Installer" width="100%">
</p>

# easy-remna

<table>
  <tr>
    <td width="136" align="center">
      <img src="docs/images/en/mascot.svg" alt="Remmy — easy-remna cat mascot, Port 443 Guardian" width="124">
    </td>
    <td>
      Automated installer and CLI manager for <strong>Remnawave</strong> (latest official v3+, backward-compatible with v2.7+) on <strong>Ubuntu 22.04+/24.04+</strong> and <strong>Debian 12+</strong>.<br><br>
      <em>Meet <strong>Remmy</strong> — our cat mascot and Port <code>443</code> Guardian: watching over XHTTP + Hysteria2, dressing up as 16 HTTP/3 decoy sites, hissing at scanners in <code>fail2ban</code>, and napping on the standby failover node while everything purrs.</em>
    </td>
  </tr>
</table>

> **Requirements:** a fresh (or existing Remnawave) VPS with `root` access, your own domain (preferably not in `.ru`/`.su`/`.рф`, unless used as a Russian entry bridge), and ports `22/TCP`, `80/TCP`, `443/TCP`, and `443/UDP` open at your hosting provider. Python utilities rely exclusively on the standard library (`0` pip dependencies).

## Guides & Documentation

| Guide | What's inside |
|---|---|
| **[`docs/en/CLIENTS.md`](docs/en/CLIENTS.md)** | Connecting client apps (**Happ, v2rayNG, v2rayN, Karing, Sing-box, Mihomo/FlClash**), choosing standard vs. whitelist-bypass connections, verifying routing, and a ready-to-send Telegram user guide |
| **[`docs/en/CDN-SETUP.md`](docs/en/CDN-SETUP.md)** | Bypassing mobile "whitelists" from a **single foreign VPS** (separate connection in the subscription) — step-by-step setup for **VK Cloud, Yandex, EdgeCenter, Selectel, Gcore, Cloudflare, Fastly, AWS CloudFront, custom** + troubleshooting |
| **[`docs/en/CASCADE.md`](docs/en/CASCADE.md)** | **`Entry → [Mid] → Exit`** cascades, Russian entry bridge (`ru-bridge`), `er-exit://` pairing tokens, multi-hop (`--via`), load balancing / auto-failover (`leastPing` / `leastLoad`), and remote nodes |
| **[`docs/en/MIGRATION.md`](docs/en/MIGRATION.md)** | Migrating users from **3X-UI** (`x-ui.db` / JSON), **Marzban** (Live API / JSON), and another **Remnawave** panel (`--to-json`, `--dry-run`, conflicts, squads, field mapping) |
| **[`docs/en/BACKUP-RESTORE.md`](docs/en/BACKUP-RESTORE.md)** | Automated backups, **AES-256-CBC** encryption, **Telegram** delivery, **rclone** (S3/GDrive/Yandex Disk), migrating to a new VPS, changing domains (`--domain`), and pre-update DB snapshot rollbacks |
| **[`docs/en/OPERATIONS.md`](docs/en/OPERATIONS.md)** | DNS & SSL (HTTP-01 / Cloudflare DNS-01), `cookie-gate`, secret rotation, UFW + `DOCKER-USER`, changing the SSH port, `fail2ban`, decoy sites, updates with `Xray-core` rollback, custom routing, and troubleshooting |

## One-Click Launch

```bash
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash
```

*(or via `wget`: `wget -qO- https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash`)*

- On a **fresh server**, an interactive step-by-step wizard launches automatically ("answer a few questions, then sit back").
- On an **already installed server**, an interactive reconfigurator opens with a "before → after" diff.
- `install.sh` automatically downloads the latest files into `/opt/easy-remna`, creates the global `easy-remna` command, and properly attaches `/dev/tty` for interactive input.

### CLI Language Selector

On first run, `easy-remna` prompts interactively to choose the interface language (**English** or **Russian**). You can also set or change it at any time:

```bash
# One-click launch directly in English
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo EASY_REMNA_LANG=en bash

# Pass --lang for a single invocation (en or ru)
sudo easy-remna --lang en wizard

# Or set via environment variable
sudo EASY_REMNA_LANG=en easy-remna status

# Persist the default CLI language
sudo easy-remna lang en   # or: sudo easy-remna lang ru
```

Other `curl` launch options:

```bash
# Jump straight into reconfiguration
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- reconfigure

# Launch in English with an explicit flag
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --lang en

# Fully unattended installation from a prepared .env file
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- install --non-interactive --config ./my.env

# Update only the easy-remna script itself without launching the wizard
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --update-only

# Install a specific branch or tag
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo EASY_REMNA_REF=main bash
```

### Or manually via `git clone`

```bash
git clone https://github.com/vproper/easy-remna.git
cd easy-remna
chmod +x easy-remna.sh
sudo ./easy-remna.sh --lang en
```

## What It Does

1. **Remnawave + XHTTP + Hysteria2 (No Reality)**
   - Downloads the official `docker-compose-prod.yml` and `.env.sample` (`remnawave/backend`, PostgreSQL 18, Valkey, `remnawave/subscription-page`, `remnawave/node`).
   - Automatically registers a super-admin, issues an API token, creates the Config Profile, Node, Hosts, and Internal Squad, and uploads client templates via the REST API.
   - **Zero Reality** — strictly **VLESS + XHTTP + TLS** (TCP 443 behind Nginx) and native **Hysteria2** inside Xray-core (UDP 443).
   - **Russian & MAX Routing**:
     - **Server-side:** blocks **MAX** (`max.ru`, `oneme.ru`, `calls.okcdn.ru`, etc.) and Russian services by **domain** (`.ru`, `.su`, `.рф`, `geosite:category-ru`, `geosite:category-gov-ru`, `ru-available-only-inside`, `vk.com`, `yandex.com`, etc.) and **GeoIP** (`geoip:ru`, `runetfreedom`).
     - **Client-side** (`XRAY_JSON`, `SINGBOX` 1.12+ with `rule_set`/`action: reject`, `MIHOMO` YAML templates, and `happ://routing/onadd/...` deep-link): **MAX → BLOCK** (rule #1 + DNS blackhole!), **RU (domains + GeoIP) → DIRECT**, everything else → **PROXY**.
2. **Nginx + Unauthenticated HTTPS & HTTP/3 Decoy Site + Full Randomization**
   - Supports dedicated **neutral random subdomains** (e.g., `edge-a7k2m9p4.example.com`, `cdn-4c8d1e2b.example.com` — no `panel`/`sub` strings leaking into Certificate Transparency logs!) as well as single-domain mode.
   - Automatically randomizes: admin username (14 chars) and password (28 chars), PostgreSQL user/DB/password, metrics username/password, all cryptographic keys, `cookie-gate` cookie name and query parameter, panel/subscription/logout redirect paths, subscription prefix, XHTTP path, `remnanode` port (`18000–58999`), API token name, and decoy theme (`random`).
   - Enables `gzip` (required by `remnawave/subscription-page` in v3).
   - **16 multi-page decoy websites + procedural generator (`procedural`)** (6 pages + `privacy.html` + `404/429/503.html`, `sitemap.xml`, `robots.txt`, 0 external CDNs, `en` and `ru` locales).
   - Rejects bare-IP TLS handshakes (`ssl_reject_handshake on`).
   - One-command rotation of `cookie-gate` and redirects without disrupting client subscriptions: `sudo easy-remna rotate-secrets`.
3. **fail2ban: Progressive `404 → 429 → 503` Ban Scheme**
   - Nginx enforces request rate limits (`429`), connection limits (`503`), and escalates repeated `404` responses to `503`.
   - Jails: `easy-remna-404`, `easy-remna-429`, `easy-remna-503`, `easy-remna-chain`, `easy-remna-probe`, `easy-remna-recidive` (7 days), and `sshd`, using a custom action that blocks **both TCP and UDP**.
4. **Hardened Firewall**
   - UFW blocks all inbound ports except **22/TCP** (or the active `sshd` port), **80/TCP**, **443/TCP**, and **443/UDP**.
   - All Docker ports for the panel/DB/subscriptions are bound strictly to `127.0.0.1`, plus a persistent `easy-remna-docker-fw` systemd service closes UFW bypass via the `DOCKER-USER` chain.
   - BBR + FQ + enlarged UDP buffers tuned for QUIC/Hysteria2.
5. **Let's Encrypt with Auto-Renewal**
   - Certbot (ECDSA P-256), unified SAN certificate, HTTP-01 (auto-switching to webroot) or DNS-01 (Cloudflare).
   - `certbot.timer` + deploy-hook automatically reload Nginx and restart `remnanode` (so Hysteria2 picks up the renewed certificate).
6. **Auto-Updates for Panel & Xray-core**
   - Daily `easy-remna-autoupdate.timer` with a pre-update DB dump: updates Docker images, fetches the latest `XTLS/Xray-core` release (with **SHA256** verification and **automatic rollback** on failure!), and refreshes `runetfreedom/russia-v2ray-rules-dat`.
7. **Backup, Restore & Client Migration**
   - Full backups (`pg_dump`, `.env`, compose files, Nginx, fail2ban, `/etc/letsencrypt`, decoy site, JSON user export), optional **AES-256-CBC (PBKDF2)** encryption, retention rotation, Telegram / `rclone` upload.
   - Restore onto the same or a brand-new server (with `--domain` support for changing domains).
   - Client migration: `Remnawave ↔ Remnawave` (JSON/CSV and direct API sync), plus migration from **3x-ui** (`x-ui.db` / JSON) and **Marzban** (JSON / API).
8. **Cascades (Bridge / Relay / Multi-Hop)**
   - `Client → Entry → [Mid] → Exit → Internet` over **VLESS+XHTTP+TLS (443/tcp)** or **Hysteria2 (443/udp)** (no Reality!).
   - Automatically provisions a real Remnawave service user (survives `clients` wipe during panel sync).
   - Supports multiple Exit servers with auto-failover (`leastPing` / `leastLoad` / `random` / `roundRobin`).
9. **Whitelist Bypass & Heavy DPI / TSPU Evasion (Optional, No Reality)**
   - **Honest limitation:** if a mobile carrier drops all foreign IPs at L3/L4, no tweak on a *single* foreign VPS can punch through an IP filter — you need an entry bridge inside a whitelisted Russian cloud (`entry → exit` cascade) or an allowed CDN/reverse-proxy front.
   - `easy-remna whitelist check` detects the server's country and ASN/provider and recommends the right mode:
     - `anti-dpi` — XHTTP `xPaddingBytes`, `scMaxEachPostBytes` chunking, client `xmux` rotation (against 16–20 KB TCP freezes), and TLS ClientHello `fragment`.
     - `cdn` — adds a **second randomized XHTTP `packet-up` path** (unbuffered HTTP/1.1 `proxy_pass` — works behind any CDN/WAF), auto-loads Cloudflare / custom proxy CIDRs into Nginx `set_real_ip_from` **and** `fail2ban ignoreip` (preventing self-banning your CDN), creates a backup `XHTTP-CDN` Host in the panel, and supports optional split `downloadSettings`.
     - `ru-bridge` — Russian entry-bridge preset (Yandex/VK/Selectel, etc.): `packet-up` + `anti-dpi` + `FRAGMENT-OUT` on the TCP `bridge → Exit` leg + permanent blocking of cloud metadata IPs (`169.254.0.0/16`, `100.64.0.0/10`, `fd00:ec2::254/128`).
     - `--salamander` (disabled by default) — optional Hysteria2 UDP obfuscation (`finalmask.udp`); **warning:** when enabled, browsers can no longer see the HTTP/3 decoy site on UDP 443 (TCP HTTPS decoy remains intact).

## Port 443 Split Architecture

<p align="center">
  <img src="docs/images/en/architecture.svg" alt="Port 443 TCP/UDP split and cascade architecture" width="100%">
</p>

> If Hysteria2 is disabled (or the `panel` role is selected), Nginx automatically enables native `listen 443 quic reuseport; http3 on;`.

## MAX & RU Routing

<p align="center">
  <img src="docs/images/en/routing.svg" alt="MAX and Russian services routing" width="100%">
</p>

## Quick Start

<p align="center">
  <img src="docs/images/en/wizard-preview.svg" alt="Interactive wizard and reconfigure preview" width="100%">
</p>

### Interactive Wizard ("Answer & Sit Back")

```bash
chmod +x easy-remna.sh
sudo ./easy-remna.sh
# or explicitly (with language flag):
sudo ./easy-remna.sh --lang en wizard
```

- On a **fresh server**, the first run prompts for language (`en` / `ru`) and launches the step-by-step wizard:
  - **Quick mode** (4–5 questions; all credentials, subdomains, cookies, paths, and decoy site are randomized automatically).
  - **Detailed mode** (9 steps: role, domains, SSL, panel, transports, whitelist bypass, `er-exit://...` cascade, decoy site, SSH IP whitelist, AES-256 backups, Telegram, auto-import of clients).
- On an **already installed server**, running `sudo ./easy-remna.sh` (or `sudo easy-remna reconfigure`) shows your current config and immediately offers **interactive reconfiguration**: pick the sections to change (`1–11`, e.g., `5 7 9`), answer only those prompts, review the "before → after" diff and affected services list, and the script updates **only those components** unattended (database, users, and unchanged secrets remain intact). It can also gently adopt an existing Remnawave setup that lacks `config.env`.
- Every question is asked **before anything starts**: before execution, a summary lets you edit any step (`1–9`), check DNS `A` records, or save answers to a `.env` file (`s`).
- Once confirmed, installation runs **completely unattended** (progress bar `[k/N]`, elapsed timer, auto-`doctor`, final credentials card, and Telegram notification).
- Prepare a `.env` file ahead of time (even locally, without `root`):

```bash
./easy-remna.sh wizard --save-only ./my.env
```

### Fully Unattended Install via Config File

```bash
cp examples/config.example.env my.env
nano my.env
sudo ./easy-remna.sh install --non-interactive --config ./my.env
```

After installation, the global `easy-remna` command is available everywhere, and all credentials are saved in `/etc/easy-remna/credentials.txt` (`chmod 600`).

*(See [`examples/config.example.env`](examples/config.example.env) for all available configuration variables.)*

## 16 Multi-Page Decoy Websites

<p align="center">
  <img src="docs/images/en/decoys-gallery.svg" alt="Gallery of 16 multi-page decoy websites" width="100%">
</p>

| # | ID | Name | Theme & interactive feature |
|---:|---|---|---|
| 1 | `nordic-arch` | Nordic Frame | Architecture studio, light editorial layout, project filter |
| 2 | `alpine-roast` | Alpine Roast | Specialty coffee roastery, brew ratio calculator |
| 3 | `veloce-studio` | Veloce Studio | Dark branding & motion design studio, case-study filter |
| 4 | `helios-solar` | Helios Grid | Solar energy, kWh output & savings calculator |
| 5 | `meridian-log` | Meridian Notes | Linux/PostgreSQL/SRE engineering blog, utility filter |
| 6 | `botanica-lab` | Botanica Lab | Natural cosmetics, formula catalog & FAQ accordion |
| 7 | `kinetix-fit` | Kinetix Studio | Pilates & mobility studio, interactive daily schedule |
| 8 | `harbor-books` | Harbor Press | Independent book publisher, classic serif layout |
| 9 | `terra-ceramic` | Terra & Kiln | Artisan ceramics studio & pottery classes, item filter |
| 10 | `stratos-weather` | Stratos Meteo | Dark coastal weather-station & telemetry portal, post filter |
| 11 | `lumen-photo` | Lumen Archive | Dark analog photo lab & film printing, series filter |
| 12 | `verve-bakery` | Verve Bakehouse | Artisan sourdough bakery, fermentation FAQ accordion |
| 13 | `baltic-bike` | Baltic Cycles | Urban bicycle workshop, frame size calculator |
| 14 | `solis-vinyl` | Solis Records | Dark indie vinyl shop & jazz label, release filter |
| 15 | `fjord-hotel` | Fjord House | Boutique fjord hotel & wood-fired sauna, seasonal schedule |
| 16 | `forma-wood` | Forma Joinery | Solid oak & walnut furniture workshop, catalog filter |

### Procedural Decoy Generation (`procedural`)

<p align="center">
  <img src="docs/images/en/procedural-showcase.svg" alt="Examples of procedurally generated decoy websites" width="100%">
</p>

To ensure your server's decoy website is **guaranteed unique** (never sharing a brand name, color palette, SVG artwork, or layout with any built-in template), choose `procedural` in the wizard (`p`) or run:

```bash
# Enable a procedural decoy site (unique brand, city, team, HSL palette, SVG art, copy)
sudo easy-remna decoy switch procedural en

# Regenerate a completely fresh unique site in 1 command (new seed)
sudo easy-remna decoy reroll en
sudo easy-remna decoy reroll ru
```

`DECOY_SEED` is saved in `/etc/easy-remna/config.env`, making generation deterministic during domain reconfiguration while regenerating everything on `decoy reroll`.

Switch between built-in themes on the fly (instantly updates both HTTPS and HTTP/3):

```bash
sudo easy-remna decoy switch baltic-bike en
sudo easy-remna decoy switch random ru
```

## fail2ban Ban Scheme (`404 → 429 → 503`)

<p align="center">
  <img src="docs/images/en/fail2ban-flow.svg" alt="fail2ban ban escalation 404 -> 429 -> 503 -> Recidive" width="100%">
</p>

| Jail | Trigger | Threshold | Window | Base ban (doubles ×2) |
|---|---|---|---|---|
| `easy-remna-404` | Probing missing pages (`404`) | 15 | 1 min | 15 min |
| `easy-remna-429` | Exceeding Nginx `limit_req` (`429`) | 8 | 1 min | 1 hour |
| `easy-remna-503` | Escalated repeated `404` / `limit_conn` (`503`) | 5 | 2 min | 6 hours |
| `easy-remna-chain` | Combined wave of `404 + 429 + 503` | 20 | 2 min | 2 hours |
| `easy-remna-probe` | Scanners (`.env`, `.git`, `wp-login.php`, `../`) | 3 | 5 min | 24 hours |
| `easy-remna-recidive` | Repeat bans across any jail | 3 | 24 h | **7 days** |
| `sshd` | SSH brute-force attempts | 5 | 10 min | 1 hour |

## Cascades & Whitelist Bypass

<p align="center">
  <img src="docs/images/en/cascade-whitelist.svg" alt="Cascade and whitelist bypass topologies" width="100%">
</p>

> 📖 **Step-by-step guide for cascades (`Entry → [Mid] → Exit`), Russian entry bridge, and load balancing:** **[`docs/en/CASCADE.md`](docs/en/CASCADE.md)**

### Whitelist Bypass as a Separate Subscription Connection + CDN Setup

If you have a **single foreign VPS** (without renting a second Russian server), you can place your own CDN resource in front of it in `cdn` / `single-cdn` mode. Normal direct connections remain **untouched** — whitelist bypass is added to the Remnawave subscription as a **separate connection (`Host`)**:

```text
User subscription (Happ / v2rayNG / v2rayN / Sing-box / Mihomo):
  • DE XHTTP                  — standard fast (direct to VPS, zero CDN cost)
  • DE Hysteria2              — standard UDP/QUIC (direct to VPS, zero CDN cost)
  • DE Обход БС · VK CDN      — SEPARATE connection (VLESS + XHTTP packet-up, TTL=0)
  • DE Обход БС · Yandex CDN  — 2nd backup connection (via cdn-add)
  • DE Обход БС · Anti-DPI    — separate direct Anti-DPI connection (padding + xmux)
```

*(Note: `Обход БС` is the default Russian label for "Whitelist Bypass"; you can set any custom name with `--remark`, e.g. `--remark "DE Bypass · VK CDN"`.)*

> 📖 **Detailed step-by-step setup for all 9 CDNs (VK Cloud, Yandex Cloud, EdgeCenter, Selectel, Gcore, Cloudflare, Fastly, AWS CloudFront, custom) + error diagnostics table:** **[`docs/en/CDN-SETUP.md`](docs/en/CDN-SETUP.md)**

Key highlights:
- **Separate connection + auto-activation:** automatically updates the node's `activeInbounds`, sends `xhttpExtraParams` (`xPaddingBytes`, `scMaxEachPostBytes`, `xmux`, `downloadSettings`) with a v3 → v2.7 fallback, and removes stale bypass hosts from subscriptions on `cdn-remove` / `disable`.
- **Save paid CDN bandwidth:** by default, bypass hosts go into `Default-Squad` (**all users immediately**); pass `--separate-squad` to move them into a dedicated **`Whitelist-Bypass`** squad (assign selectively in the panel).
- **9 built-in presets** ([config/cdn-providers.json](config/cdn-providers.json)): `vk`, `yandex`, `edgecenter`, `selectel`, `gcore`, `cloudflare`, `fastly`, `cloudfront`, `custom` (**VLESS + XHTTP `packet-up`**, no WebSocket and **no Reality**).
- **Automatic anti-cache on origin (Nginx) + whitelist-safe DNS:** `gzip off;`, `Cache-Control: no-store, max-age=0`, `600s` timeouts, and custom CDN domains in client templates resolve via `77.88.8.8` (without the `!geoip:ru` filter).
- **Self-ban protection for `fail2ban`:** auto-fetches and collapses IPv4/IPv6 CIDRs of active CDNs, refreshed daily by `easy-remna-autoupdate.timer`.
- **Optional:** `Origin-Verify` header (`--origin-secret`, direct requests bypassing the CDN get `404`), **CDN subscription mirror** (`--proxy-sub`), and **cross-CDN split** (`POST` via one CDN, `GET` via another).

**3-step quick start:**
1. On the server: `sudo easy-remna whitelist enable --mode cdn --cdn-provider vk --cdn-domain cdn-vk.example.com --origin-secret --proxy-sub`
2. In your CDN dashboard, create a resource pointing to `https://<MAIN_DOMAIN>:443` and add a **`TTL = 0` (no cache, no Gzip)** rule for the path shown by `sudo easy-remna whitelist cdn-guide` (provider-by-provider steps are in [docs/en/CDN-SETUP.md](docs/en/CDN-SETUP.md)).
3. Run `sudo easy-remna whitelist cdn-test`, inspect connections with `sudo easy-remna whitelist sub-preview`, and update the subscription in your client app.

> **Honest limitations:** a "bare" foreign IP without a CDN or Russian bridge will not bypass a strict L3/L4 IP whitelist. You need your **own account** with the chosen CDN (Russian CDNs bill per GB; respect the provider's ToS) and a `TTL = 0` rule on the XHTTP path.

## Backups, Auto-Updates & Client Migration

<p align="center">
  <img src="docs/images/en/backup-migrate.svg" alt="Client migration, AES-256 backups, and auto-updates" width="100%">
</p>

> 📖 **Detailed guides:** migrating users from **3X-UI / Marzban / Remnawave** — **[`docs/en/MIGRATION.md`](docs/en/MIGRATION.md)** · **AES-256 / Telegram / rclone** backups and moving to a new VPS / domain — **[`docs/en/BACKUP-RESTORE.md`](docs/en/BACKUP-RESTORE.md)** · operations & troubleshooting — **[`docs/en/OPERATIONS.md`](docs/en/OPERATIONS.md)**.

## Core CLI Commands

```bash
# CLI interface language (en | ru)
sudo easy-remna lang en
sudo easy-remna --lang ru status

# Wizard, reconfiguration, diagnostics, status, and stealth secret rotation
sudo easy-remna wizard
sudo easy-remna reconfigure
sudo easy-remna status
sudo easy-remna doctor
sudo easy-remna rotate-secrets

# Nginx redirects
sudo easy-remna nginx redirect-add /panel-go https://panel.example.com/ 302
sudo easy-remna nginx redirect-list
sudo easy-remna nginx redirect-del /panel-go

# Updates
sudo easy-remna update --run-now
sudo easy-remna update --xray-only
sudo easy-remna update --geo-only

# Backup and restore (including domain change)
sudo easy-remna backup create
sudo easy-remna backup restore /var/backups/easy-remna/easy-remna-example.com-....tar.gz
sudo easy-remna backup restore /path/to/backup.tar.gz.enc --domain newdomain.com

# Client migration (detailed guide: docs/en/MIGRATION.md)
sudo easy-remna migrate export /root/users.json
sudo easy-remna migrate import /root/users.json --on-conflict skip --dry-run
sudo easy-remna migrate sync --source-url https://old.example.com --source-token rw_xxx
sudo easy-remna migrate from-3xui /root/x-ui.db --dry-run
sudo easy-remna migrate from-3xui /root/x-ui.db --on-conflict skip
sudo easy-remna migrate from-marzban /root/marzban-users.json --dry-run
sudo easy-remna migrate from-marzban --marzban-url https://old.example.com:8000 --marzban-user admin --marzban-pass '...' --dry-run

# Whitelist / DPI bypass (no Reality)
sudo easy-remna whitelist check
sudo easy-remna whitelist cdn-providers
sudo easy-remna whitelist enable --mode anti-dpi

# Whitelist bypass from a SINGLE foreign VPS — separate subscription connection (see docs/en/CDN-SETUP.md)
sudo easy-remna whitelist enable --mode cdn --cdn-provider vk --cdn-domain cdn-vk.example.com --origin-secret --proxy-sub
# (add --separate-squad to restrict paid CDN access to users in the Whitelist-Bypass squad)
# Add a 2nd backup CDN (with a custom remark and/or asymmetric split download)
sudo easy-remna whitelist cdn-add --provider yandex --domain cdn-ya.example.com --download-domain cdn-vk.example.com --remark "DE Bypass · Yandex"
sudo easy-remna whitelist cdn-list
sudo easy-remna whitelist sub-preview        # list separate subscription connections + vless:// templates
sudo easy-remna whitelist cdn-guide          # exact cheat sheet for your CDN dashboard (Origin, TTL=0, headers)
sudo easy-remna whitelist cdn-test           # verify HTTPS and Cache-Control: no-store through the CDN
sudo easy-remna whitelist update-cdn-ips     # refresh CIDRs for all active CDNs (alias: update-cf-ips)
sudo easy-remna whitelist cdn-remove <tag>   # remove a CDN and delete its connection from subscriptions

# RU-bridge mode (cascade), status, and disable
sudo easy-remna whitelist enable --mode ru-bridge --fragment
sudo easy-remna whitelist status
sudo easy-remna whitelist disable

# Cascade setup (Entry -> Exit)
# 1. On the Exit server:
sudo easy-remna cascade export-token xhttp
# (or hysteria2)
# 2. On the Entry server:
sudo easy-remna cascade add --token "er-exit://..."
# For multi-hop (Entry -> Mid -> Exit), add --via <tag-mid>
# To load-balance across multiple Exit nodes:
sudo easy-remna cascade strategy leastPing
sudo easy-remna cascade apply
sudo easy-remna cascade test
```

## Repository Structure

```text
easy-remna/
├── install.sh                    # One-click bootstrap installer via curl
├── easy-remna.sh                 # Main CLI and interactive launcher
├── config/
│   ├── routing-lists.json        # MAX & RU domain lists and geodata URLs
│   └── cdn-providers.json        # 9 CDN presets (VK Cloud, Yandex, EdgeCenter, Selectel, Gcore, CF, Fastly, CloudFront, custom)
├── examples/
│   └── config.example.env        # Sample .env for --non-interactive installation
├── lib/
│   ├── common.sh                 # Utilities, logging, randomization generators
│   ├── wizard.sh                 # Step-by-step wizard and reconfigurator
│   ├── remnawave.sh              # Panel (v3+), Subscription Page, Remnanode, geodata
│   ├── nginx.sh                  # HTTPS + HTTP/3, XHTTP, cookie-gate, redirects, Real-IP
│   ├── decoy.sh                  # Management of 16 multi-page decoy websites + procedural mode
│   ├── ssl.sh                    # Let's Encrypt (Certbot ECDSA P-256) + deploy-hook
│   ├── fail2ban.sh               # Progressive 404 → 429 → 503 bans + probe + recidive
│   ├── firewall.sh               # UFW (22, 80, 443 TCP/UDP) + DOCKER-USER + BBR/QUIC
│   ├── autoupdate.sh             # Auto-updates for panel, Xray-core (SHA256 + rollback), geodata
│   ├── backup.sh                 # Backups (AES-256, Telegram, rclone) and restore
│   ├── cascade.sh                # Entry → [Mid] → Exit cascades and failover balancing
│   └── whitelist.sh              # Whitelist / DPI bypass (anti-dpi, cdn, ru-bridge)
├── docs/
│   ├── *.md                      # Russian guides
│   ├── en/                       # English guides
│   │   ├── CLIENTS.md            # Client setup (Happ, v2rayNG, v2rayN, Sing-box, Mihomo) + user note
│   │   ├── CDN-SETUP.md          # Complete step-by-step setup for all 9 CDNs + troubleshooting
│   │   ├── CASCADE.md            # Entry → [Mid] → Exit cascades, RU bridge, and failover balancing
│   │   ├── MIGRATION.md          # Step-by-step migration from 3X-UI, Marzban, and Remnawave
│   │   ├── BACKUP-RESTORE.md     # Backups (AES-256, Telegram, rclone), VPS migration, domain change
│   │   └── OPERATIONS.md         # DNS/SSL, cookie-gate, UFW, fail2ban, updates, routing, troubleshooting
│   └── images/                   # SVG banner, architecture/routing/fail2ban diagrams, decoy gallery
├── tools/
│   ├── remna_api.py              # Remnawave v3/v2 REST API client + config generator
│   ├── remna_migrate.py          # Client migration (Remnawave, 3x-ui, Marzban)
│   ├── cdn_helper.py             # CDN front manager, CIDR aggregator, and CDN dashboard guide generator
│   ├── generate_decoys.py        # Generator for 16 multi-page decoy sites + procedural (EN/RU)
│   ├── decoy_themes_extra.py     # Additional 8 decoy themes
│   ├── procedural_decoy.py       # Procedural generator (brand, HSL palette, SVG, content)
│   └── generate_readme_assets.py # SVG diagram generator for README
└── tests/
    └── verify.sh                 # Automated local verification suite (12 stages)
```

## Editing MAX & RU Routing Lists

All domains and geodata sources live in [config/routing-lists.json](config/routing-lists.json). After making edits, refresh the profile and client templates via `tools/remna_api.py` or by re-running `easy-remna whitelist apply` (and `easy-remna cascade apply` if using a cascade).

## Local Verification (Tests)

```bash
bash tests/verify.sh
```

## Acknowledgments

`easy-remna` is an independent community auto-installer made possible only by the tremendous work of developers and researchers across the open-source community. Huge thanks to:

### Control Panel
- **The [Remnawave](https://github.com/remnawave) team** ([documentation](https://docs.rw)) — for a modern, fast, thoughtfully designed control panel (`backend`, `subscription-page`, `node`), clean REST API v3, and vibrant ecosystem. *(`easy-remna` is not an official Remnawave project.)*

### Cores, Protocols & Transports
- **[Project X / XTLS (`Xray-core`)](https://github.com/XTLS/Xray-core)** — for VLESS, the XHTTP transport (`packet-up`, `xmux`, `downloadSettings`), TLS ClientHello fragmentation, and native Hysteria2 support.
- **[Aperture Internet Laboratory (`Hysteria 2`)](https://github.com/apernet/hysteria)** — for the Hysteria 2 protocol over QUIC and the HTTP/3 masquerade concept.
- **[SagerNet (`sing-box`)](https://github.com/SagerNet/sing-box)** — for the universal cross-platform core and `.srs` rule-set format.
- **[MetaCubeX (`mihomo`)](https://github.com/MetaCubeX/mihomo)** — for maintaining the Mihomo (Clash Meta) core and binary `.mrs` rules.

### Geodata, Routing & Network Intelligence
- **[runetfreedom (`russia-v2ray-rules-dat`)](https://github.com/runetfreedom/russia-v2ray-rules-dat)** — for regularly updated Russian `geoip.dat` and `geosite.dat` databases with SHA256 checksums.
- **[SagerNet `sing-geoip`](https://github.com/SagerNet/sing-geoip) / [`sing-geosite`](https://github.com/SagerNet/sing-geosite)** and **[MetaCubeX `meta-rules-dat`](https://github.com/MetaCubeX/meta-rules-dat)** — for ready-to-use client routing rule sets.
- **[RIPE NCC (`RIPEstat`)](https://stat.ripe.net/)** — for the open BGP API that powers automatic fetching and aggregation of trusted CDN CIDR ranges.

### Client Apps & Related Panels
- The authors and maintainers of **[Happ](https://www.happ.su/)**, **[v2rayNG](https://github.com/2dust/v2rayNG)**, **[v2rayN](https://github.com/2dust/v2rayN)**, **[Karing](https://github.com/KaringX/karing)**, **[FlClash](https://github.com/chen08209/FlClash)**, **[Clash Verge Rev](https://github.com/clash-verge-rev/clash-verge-rev)**, and **[Hiddify](https://github.com/hiddify/hiddify-app)** — for polished clients supporting XHTTP, Hysteria2, and flexible routing.
- The **[3X-UI (`MHSanaei/3x-ui`)](https://github.com/MHSanaei/3x-ui)** and **[Marzban (`Gozargah/Marzban`)](https://github.com/Gozargah/Marzban)** teams — for their huge contributions to self-hosted open-source infrastructure.

### Core Infrastructure & Security
- The developers of **[Nginx](https://nginx.org/)**, **[PostgreSQL](https://www.postgresql.org/)**, **[Valkey](https://github.com/valkey-io/valkey)**, **[Docker](https://www.docker.com/)**, **[Let's Encrypt](https://letsencrypt.org/)** and **[EFF Certbot](https://certbot.eff.org/)**, **[Fail2ban](https://github.com/fail2ban/fail2ban)**, **UFW / Netfilter (`iptables`)**, **[OpenSSL](https://www.openssl.org/)**, **[rclone](https://github.com/rclone/rclone)**, **jq**, **SQLite**, and **Python**.
- All researchers and authors of technical deep-dives on DPI / XHTTP / whitelists (including the anti-censorship open-source community), plus every user who reports bugs *(and typos in ASCII banners!)* and helps make this tool better.

### Mascot & Feline Support 🐾
- **[Remmy](docs/images/en/mascot.svg)** — our official cat mascot and tireless Port `443` Guardian who greets you in the README and the CLI banner.
- **The entire diagram cat crew** — the winking sysadmin cat in glasses, curious antenna cat, `DIRECT`/`BLOCK` traffic-cop cat, cool shades client cat, the four escalating `fail2ban` cats (`404 → 429 → 503 → Recidive`), incognito detective cat with fedora and monocle, starry-hat `wizard` cat, chill coffee cat, painter cat in a beret, the procedural accent mini-cats, cloud-hopper ninja cat, migration courier cat, sleepy night-watch backup cat, and the cats peacefully napping on the terminal and standby failover node.
- **And every cat in the world** — pampered house cats, stray cats, and shelter cats alike; the ones stepping across keyboards mid-deploy, keeping warm on routers and laptops, purring through tough days, and reminding us what the internet was really built for.

> If you find `easy-remna` useful, please show your support first with stars (★) and donations to the developers of **Remnawave**, **Xray-core**, **Hysteria**, **sing-box**, **mihomo**, and **runetfreedom**!
>
> 🐾 **And one more heartfelt request from us and Remmy:** if you can, please chip in a small donation — or help with food, medicine, volunteering, or sharing adoption posts — for a **trusted local animal shelter or rescue** near you. No contribution is too small; even the price of a single cup of coffee truly matters and helps save lives. 💛
