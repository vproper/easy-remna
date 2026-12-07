[🇷🇺 Русский](../OPERATIONS.md) · **🇬🇧 English** · [🇮🇷 فارسی](../fa/OPERATIONS.md) · [🇨🇳 简体中文](../zh-CN/OPERATIONS.md) · [⬅ README](../../README.en.md)

# Operations, DNS/SSL, Security & Troubleshooting

Day-to-day operations handbook for `easy-remna`: preparing DNS and Let's Encrypt (including Cloudflare DNS-01), panel access and secret rotation, firewall rules, `fail2ban`, decoy websites, auto-updates, custom routing lists, and troubleshooting.

---

## Table of Contents

1. [DNS and SSL Setup (HTTP-01 / Cloudflare DNS-01)](#1-dns-and-ssl-setup-http-01--cloudflare-dns-01)
2. [Panel Login (`cookie-gate`) and Secret Rotation](#2-panel-login-cookie-gate-and-secret-rotation)
3. [Nginx Redirects](#3-nginx-redirects)
4. [Firewall (UFW + `DOCKER-USER`) and Changing the SSH Port](#4-firewall-ufw--docker-user-and-changing-the-ssh-port)
5. [Managing `fail2ban` (`404 → 429 → 503`)](#5-managing-fail2ban-404--429--503)
6. [Decoy Websites (16 Themes + `procedural`)](#6-decoy-websites-16-themes--procedural)
7. [Updates and `Xray-core` Rollback](#7-updates-and-xray-core-rollback)
8. [Custom Routing Domains (`routing-lists.json`)](#8-custom-routing-domains-routing-listsjson)
9. [Full Diagnostics and Troubleshooting](#9-full-diagnostics-and-troubleshooting)
10. [Uninstalling `easy-remna`](#10-uninstalling-easy-remna)

---

## 1. DNS and SSL Setup (HTTP-01 / Cloudflare DNS-01)

> **Do not use `.ru` / `.su` / `.рф` domains** for a foreign server — they match `DIRECT` rules on clients and `BLOCK` rules on the server *(exception: a Russian entry bridge with `--role entry`)*.

### Option A — Dedicated Random Subdomains *(recommended)*

By default, the wizard creates neutral subdomains without words like `panel`/`sub`/`vpn` (e.g., `edge-a7k2m9p4.example.com` and `media-x9q3b1n8.example.com` — safe in public Let's Encrypt Certificate Transparency logs).

- **Easiest approach:** create **2 records** at your DNS provider beforehand (proxy/orange cloud **OFF**, "DNS only"):
  ```text
  A   @    ->  <SERVER_IP>
  A   *    ->  <SERVER_IP>
  ```
- **Or individually:** the wizard prints the generated subdomains and waits while you add their `A` records (with automatic DNS verification before running Certbot).

### Option B — Single Domain (`SINGLE_DOMAIN_MODE="true"`)

Requires only **one** `A @ -> <SERVER_IP>` record. The panel is hidden behind `cookie-gate` on `MAIN_DOMAIN`, and subscriptions live under a random 12-character path `https://example.com/<SUB_PREFIX>/<shortUuid>`.

### Option C — Cloudflare DNS-01 (`SSL_METHOD="dns-cloudflare"`)

Allows certificate issuance without exposing HTTP-01:
1. Open Cloudflare → **My Profile → API Tokens → Create Token**.
2. Pick the **Edit zone DNS** template:
   - Permissions: `Zone` → `DNS` → `Edit`
   - Zone Resources: `Include` → `Specific zone` → `example.com`
3. Copy the token and paste it into the wizard (`Step 3 → 2`). It is stored in `/etc/easy-remna/cloudflare.ini` (`chmod 600`).

### SSL Management Commands

```bash
sudo easy-remna ssl status             # expiration dates and SAN domains (ECDSA P-256)
sudo easy-remna ssl renew --dry-run    # safe dry-run test of auto-renewal
sudo easy-remna ssl issue              # issue or expand SAN certificate
```

After every renewal, the deploy-hook `/etc/letsencrypt/renewal-hooks/deploy/easy-remna-reload.sh` triggers automatically — reloading **Nginx** (`reload`) and restarting **`remnanode`** (so Hysteria2 loads the new key).

---

## 2. Panel Login (`cookie-gate`) and Secret Rotation

All credentials are saved in **`/etc/easy-remna/credentials.txt`** (`chmod 600`):

```bash
sudo cat /etc/easy-remna/credentials.txt
```

- Opening the panel domain **without** the secret link displays a regular **decoy website** (the panel is completely invisible to scanners).
- To log in, open the secret login link (`https://<panel>/auth/login?<param>=<secret>`) or the short redirect (`https://<main>/<random>`) — your browser receives an `HttpOnly; Secure; SameSite=Lax` cookie valid for 30 days.
- To "re-hide" the panel in that browser, open the `cookie-gate` reset link (`https://<panel>/<logout-random>`).
- API requests sending `Authorization: Bearer <REMNA_API_TOKEN>` (bots, scripts, `migrate`) work **without** the cookie.

### Secret Rotation (if the panel link leaked)

```bash
sudo easy-remna rotate-secrets
```

Instantly regenerates `PANEL_COOKIE_NAME`, `PANEL_SECRET_PARAM`, `PANEL_SECRET_KEY`, `PANEL_REDIRECT_PATH`, `PANEL_LOGOUT_PATH`, and `SUB_REDIRECT_PATH`, reloads Nginx, and updates `credentials.txt`. **Active client subscriptions (`SUB_DOMAIN/SUB_PREFIX`) are NOT affected!**

---

## 3. Nginx Redirects

Handy for short links to the panel, setup guides, a Telegram bot, or redirecting old URLs after migration:

```bash
sudo easy-remna nginx redirect-add /bot https://t.me/my_vpn_bot 302
sudo easy-remna nginx redirect-add /old-sub https://new-sub.example.com/ 301
sudo easy-remna nginx redirect-list
sudo easy-remna nginx redirect-del /bot
sudo easy-remna nginx reload
```

If `nginx -t` detects a syntax error, the rule is rolled back automatically.

---

## 4. Firewall (UFW + `DOCKER-USER`) and Changing the SSH Port

Strictly **4 rules** are exposed publicly:
- **`<SSH_PORT>/tcp`** (default `22/tcp`)
- **`80/tcp`** (ACME HTTP-01 + 301 → HTTPS)
- **`443/tcp`** (Nginx HTTPS + VLESS XHTTP)
- **`443/udp`** (Hysteria2 + HTTP/3 decoy site)

All Docker ports (`3000`, `3001`, `3010`, `6767`) are bound to `127.0.0.1`, and the `easy-remna-docker-fw.service` systemd unit locks down the `DOCKER-USER` chain so Docker cannot bypass UFW.

### Safely Changing the SSH Port

1. First edit `Port` in `/etc/ssh/sshd_config`, temporarily open the new port (`sudo ufw allow 22222/tcp`), and restart `sshd`.
2. **Test logging in via SSH in a new terminal window** before closing your current session!
3. Then apply the firewall: `easy-remna` auto-detects the live port via `sshd -T` and closes the old `22/tcp`:
   ```bash
   sudo easy-remna firewall apply
   sudo easy-remna firewall status
   ```

### Allowing `NODE_PORT` Strictly for a Remote Panel IP

```bash
sudo easy-remna firewall allow-panel 203.0.113.50
```

---

## 5. Managing `fail2ban` (`404 → 429 → 503`)

`easy-remna-drop` blocks offenders across **both TCP and UDP** simultaneously (protecting HTTPS/XHTTP as well as Hysteria2/QUIC). Ban durations grow exponentially (`×2`, up to `14d`).

```bash
# Status of all 7 jails (sshd, 404, 429, 503, chain, probe, recidive)
sudo easy-remna fail2ban status

# Unban your own IP
sudo easy-remna fail2ban unban 203.0.113.10

# Permanently whitelist a home/office IP or Entry bridge IP
sudo easy-remna fail2ban whitelist 203.0.113.10

# Adjust 404/429/503 thresholds interactively
sudo easy-remna reconfigure   # section 8
```

> **Locked yourself out of SSH?** Open your hosting provider's web console (VNC / Serial) and run:
> `fail2ban-client unban <YOUR_IP>` and `easy-remna fail2ban whitelist <YOUR_IP>`.

---

## 6. Decoy Websites (16 Themes + `procedural`)

Each site includes 6 pages + `404`/`429`/`503` + `robots.txt`/`sitemap.xml`/`favicon.svg`/`manifest.json`, **0 external links or CDNs**, and is served simultaneously over **HTTPS (TCP 443)** and **HTTP/3 (UDP 443)** without authentication.

```bash
easy-remna decoy list                       # list all 16 built-in themes + procedural
sudo easy-remna decoy switch baltic-bike en # switch to a built-in theme (en / ru)
sudo easy-remna decoy switch random ru      # random pick from the 16 themes
sudo easy-remna decoy switch procedural en  # unique procedural site (brand, palette, SVG, copy)
sudo easy-remna decoy reroll en             # generate a BRAND-NEW unique site (new DECOY_SEED)
```

---

## 7. Updates and `Xray-core` Rollback

`easy-remna-autoupdate.timer` runs daily at `04:15` (+ up to 30 min random jitter):
1. Creates a fast **pre-update DB snapshot** (`/var/backups/easy-remna/db-snapshots/`).
2. Updates Docker images: `remnawave/backend`, `remnawave/subscription-page`, `remnawave/node`.
3. Downloads the latest **`XTLS/Xray-core`** release with **SHA256 (`.dgst`)** verification; if `remnanode` fails to start, it **automatically rolls back** to the previous binary and sends a Telegram alert!
4. Refreshes `ru-geoip.dat` / `ru-geosite.dat` (`runetfreedom`).
5. When CDN mode is active, refreshes trusted IP ranges for all active CDNs.

```bash
sudo easy-remna update --run-now     # run a full update cycle right now
sudo easy-remna update --xray-only   # update Xray-core only
sudo easy-remna update --geo-only    # update RU geodata only
sudo easy-remna update --enable      # enable the systemd timer
sudo easy-remna update --disable     # disable the systemd timer

# Update the easy-remna script itself from GitHub (preserves settings and client-templates!)
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --update-only
```

---

## 8. Custom Routing Domains (`routing-lists.json`)

All domain lists live in `/opt/easy-remna/config/routing-lists.json`:
- `max_block.domain_suffix` / `domain_full` / `ip_cidr` — hard block (rule #1 on both server and client);
- `ru_services.extra_domain_suffix` — extra domains (`BLOCK` on server, `DIRECT` on client).

After editing, apply your changes:

```bash
# 1. Validate JSON syntax
python3 -m json.tool /opt/easy-remna/config/routing-lists.json >/dev/null

# 2. Regenerate the Xray profile (validated with 'xray run -test') and update client templates in the panel
sudo easy-remna whitelist apply
# (if a cascade is configured, also run: sudo easy-remna cascade apply)
```

---

## 9. Full Diagnostics and Troubleshooting

### Essential Diagnostic Commands

```bash
sudo easy-remna status               # Docker containers and all systemd timers
sudo easy-remna doctor               # auto-check Nginx, SSL, HTTPS, HTTP/3, no Reality, MAX #1, ports
sudo nginx -t                        # verify Nginx config syntax
ss -tulnp | grep -E ':(22|80|443) '  # inspect processes listening on public ports
docker ps -a                         # container statuses
docker logs --tail 50 remnawave      # panel logs
docker logs --tail 50 remnanode      # Xray-core node logs
tail -n 50 /var/log/easy-remna.log   # installer log
```

### Common Issues

| Symptom | Cause | Fix |
|---|---|---|
| Certbot fails to issue cert (`Connection refused` / `NXDOMAIN`) | `A` record hasn't propagated yet, Cloudflare "orange cloud" proxy is enabled, or port `80` is used by Apache/Caddy | Check `dig +short example.com`. Disable Cloudflare proxy for HTTP-01 (or choose `dns-cloudflare`). Free port `80`: `ss -tlnp \| grep :80`. |
| Panel loads the decoy site instead of the login page | Missing `cookie-gate` cookie in the browser | Open the full login link from `sudo cat /etc/easy-remna/credentials.txt` (with `?k...=...`). |
| `502 Bad Gateway` on the panel domain | `remnawave` container is still booting or the DB is down | Wait 30 seconds and check `docker ps` and `docker logs --tail 50 remnawave`. |
| `remnanode` won't start / stuck `Restarting` | Wrong `SECRET_KEY`, missing `/etc/letsencrypt/live/<domain>/`, or UDP `443` already in use | Inspect `docker logs --tail 50 remnanode`. Ensure `ss -ulnp \| grep :443` is not held by Nginx (when Hy2 is enabled, `xray` must own UDP 443). |
| HTTP/3 doesn't respond even though HTTPS works | `WL_HY2_SALAMANDER=true` is enabled or ISP blocks UDP 443 | Check `sudo easy-remna whitelist status`. To restore the HTTP/3 decoy: `--no-salamander`. |
| Subscription page loads unstyled / with an error | `SUB_PREFIX` mismatch between Nginx and `remnawave-subscription-page` | Re-apply via `sudo easy-remna reconfigure` → section `1` (or `sudo easy-remna nginx reload`). |
| Empty `xhttp.sock` in logs after manual `docker compose up` | `/dev/shm/remnawave` disappeared after editing | Run `sudo systemd-tmpfiles --create /etc/tmpfiles.d/easy-remna.conf && sudo docker restart remnanode`. |
| Need CDN whitelist bypass / client migration | — | See [`docs/en/CDN-SETUP.md`](CDN-SETUP.md) and [`docs/en/MIGRATION.md`](MIGRATION.md). |

---

## 10. Uninstalling `easy-remna`

```bash
sudo easy-remna uninstall
```

The script asks for confirmation and offers to take a final backup before removal. Containers, Nginx configs, `fail2ban` rules, and `easy-remna` timers are removed; **SSL certificates in `/etc/letsencrypt` and backups in `/var/backups/easy-remna` are preserved**.
