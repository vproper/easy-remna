[🇷🇺 Русский](../MIGRATION.md) · **🇬🇧 English** · [🇮🇷 فارسی](../fa/MIGRATION.md) · [🇨🇳 简体中文](../zh-CN/MIGRATION.md) · [⬅ README](../../README.en.md)

# Step-by-Step Guide: Migrating Users from 3X-UI, Marzban (and Another Remnawave)

`easy-remna` includes a built-in migration tool ([`tools/remna_migrate.py`](../../tools/remna_migrate.py), zero external dependencies) that lets you safely migrate users to **Remnawave v3+ / v2.7+** with preview mode (`--to-json`, `--dry-run`), preserved UUIDs/passwords, and conflict handling.

> **Important:** `easy-remna` uses **VLESS + XHTTP + TLS** (TCP 443) and **Hysteria2** (UDP 443) **without Reality**. Legacy `vless://...security=reality` or `vmess://` links will stop working after migrating — users will need their **new Remnawave subscription URL** (while their `vlessUuid`, passwords, traffic limits, and expiration dates are preserved automatically).

---

## Table of Contents

1. [What Gets Migrated (and What Doesn't)](#1-what-gets-migrated-and-what-doesnt)
2. [General Rules for a Safe Migration](#2-general-rules-for-a-safe-migration)
3. [Migrating from 3X-UI (SQLite `x-ui.db` or JSON)](#3-migrating-from-3x-ui-sqlite-x-uidb-or-json)
4. [Migrating from Marzban (Live API or JSON)](#4-migrating-from-marzban-live-api-or-json)
5. [Bonus: Migrating from Another Remnawave Panel](#5-bonus-migrating-from-another-remnawave-panel)
6. [Interactive Import via Menu / Wizard](#6-interactive-import-via-menu--wizard)
7. [Migration Flags and Squad Selection](#7-migration-flags-and-squad-selection)
8. [Post-Migration Checklist](#8-post-migration-checklist)
9. [Troubleshooting and Common Errors](#9-troubleshooting-and-common-errors)

---

## 1. What Gets Migrated (and What Doesn't)

### Field Mapping Comparison

| Remnawave field | From **3X-UI** (`x-ui.db` / JSON) | From **Marzban** (API / JSON) | Notes |
|---|---|---|---|
| `username` | `email` *(fallback: `id`)* | `username` | Sanitized to `[a-zA-Z0-9_-]`, length `3..36` chars |
| `status` | `enable`: `true → ACTIVE`, `false → DISABLED` | `active → ACTIVE`, `disabled → DISABLED`, `limited → LIMITED`, `expired → EXPIRED`, **`on_hold → DISABLED`** | Deferred `on_hold` users from Marzban become `DISABLED` |
| `vlessUuid` | `id` *(if valid 36-char UUID)* | `proxies.vless.id` | Preserved by default (override with `--regenerate-secrets`) |
| `trojanPassword` | `password` | `proxies.trojan.password` | Preserved by default |
| `ssPassword` | — | `proxies.shadowsocks.password` | Preserved by default |
| `shortUuid` | `subId` | — | Preserves the 3X-UI subscription token (if available) |
| `trafficLimitBytes` | `totalGB` *(stored in bytes inside 3X-UI DB)* | `data_limit` *(bytes)* | `0` = unlimited |
| `trafficLimitStrategy` | `NO_RESET` | `no_reset → NO_RESET`, `day → DAY`, `week → WEEK`, `month → MONTH`, **`year → NO_RESET`** | Yearly reset maps to `NO_RESET` |
| `expireAt` | `expiryTime` *(Unix ms/sec)* | `expire` *(Unix sec)* | `0` / empty → `2099-12-31T23:59:59.000Z` |
| `telegramId` | `tgId` *(if numeric)* | — | Handy for Telegram bot linking |
| `hwidDeviceLimit` | `limitIp` *(if `> 0`)* | — | Device count limit |
| `description` | `migrated from 3x-ui (<remark>)` | `note` *(or `migrated from Marzban`)* | Up to 500 characters |

### What is **NOT** migrated automatically (plan ahead)

- **Already consumed traffic** (`up + down` in 3X-UI, `used_traffic` in Marzban) — only the *limit* is migrated; usage counters start at `0` in the new panel.
- **"Activate after first connection" timers** in 3X-UI (negative `expiryTime < 0`) — converted to never-expiring `2099-12-31T23:59:59.000Z`. Review those users via `--to-json` beforehand.
- **VMess / Shadowsocks / Reality keys** — clients connect to the new Remnawave inbounds (`VLESS + XHTTP + TLS`, `Hysteria2`, and optionally CDN whitelist bypass).
- **Duplicate `email` values across multiple 3X-UI inbounds** — the first occurrence is kept (in Remnawave, a single user automatically has access to every inbound in their squad).

---

## 2. General Rules for a Safe Migration

```mermaid
flowchart LR
    A["1. Export dump (x-ui.db / Marzban)"] --> B["2. Backup (backup create)"]
    B --> C["3. Inspect (--to-json)"]
    C --> D["4. Dry run (--dry-run)"]
    D --> E["5. Import (--on-conflict skip)"]
    E --> F["6. Delete dumps with UUIDs"]
```

Always take a database snapshot on your new `easy-remna` server before importing (so you can roll back in seconds if needed):

```bash
sudo easy-remna backup create
```

---

## 3. Migrating from 3X-UI (SQLite `x-ui.db` or JSON)

### Step 1. Copy `x-ui.db` from the old server

#### If 3X-UI is installed natively (usually `/etc/x-ui/x-ui.db`)

On the **old** server, create a consistent SQLite backup (safe even while 3X-UI is running, and flushes the WAL journal!):

```bash
# Option 1 (recommended, with sqlite3):
sqlite3 /etc/x-ui/x-ui.db ".backup '/tmp/x-ui-backup.db'"

# Option 2 (if sqlite3 is not installed — briefly stop the panel):
systemctl stop x-ui && cp /etc/x-ui/x-ui.db /tmp/x-ui-backup.db && systemctl start x-ui
```

#### If 3X-UI runs in Docker

```bash
# Find the container name (usually 3x-ui)
docker ps --format '{{.Names}}'
# Copy the DB out of the container
docker cp 3x-ui:/etc/x-ui/x-ui.db /tmp/x-ui-backup.db
# (or from the host volume, commonly /opt/3x-ui/db/x-ui.db or ~/3x-ui/db/x-ui.db)
```

#### Transfer the file to the new server (via `scp`)

Run on the **old** server (or from your local machine):

```bash
chmod 600 /tmp/x-ui-backup.db
scp /tmp/x-ui-backup.db root@<NEW_SERVER_IP>:/root/x-ui.db
```

> **Alternative via 3X-UI web UI:** open 3X-UI → **Settings → Export Database** (downloads `x-ui.db`) and upload it to `/root/x-ui.db` on the new server.
>
> **Alternative via JSON:** `from-3xui` also accepts JSON files in any of these formats:
> - array of inbounds `[{"remark": "...", "settings": "{...}"}]`;
> - 3X-UI API `/panel/api/inbounds/list` response (`{"obj": [...]}`);
> - object `{"inbounds": [...]}` or `{"clients": [...]}`;
> - flat client list `[{"email": "alice", "id": "uuid", ...}]`.

---

### Step 2. Preview: convert to JSON and inspect users

On the **new** server:

```bash
chmod 600 /root/x-ui.db

# Convert only (Remnawave panel is NOT modified!)
sudo easy-remna migrate from-3xui /root/x-ui.db --to-json /root/xui-preview.json

# Inspect total count and first few entries
jq '{count, sample: .users[:3]}' /root/xui-preview.json
```

If needed, edit `/root/xui-preview.json` (for example, adjust `expireAt` on users who had a negative `expiryTime`, or tweak `username`), and then import the edited JSON via `easy-remna migrate import`.

---

### Step 3. Dry run (`--dry-run`)

```bash
sudo easy-remna migrate from-3xui /root/x-ui.db --dry-run
```

You will see a line-by-line preview:
```text
[DRY-RUN] CREATE alice (limit=107374182400, expire=2027-03-01T00:00:00.000Z)
[DRY-RUN] CREATE bob (limit=0, expire=2099-12-31T23:59:59.000Z)
{"parsed": 2, "created": 2, "updated": 0, "skipped": 0, "failed": 0}
```

---

### Step 4. Live import into Remnawave

```bash
# Import directly from x-ui.db (existing usernames skipped; UUIDs and subId preserved)
sudo easy-remna migrate from-3xui /root/x-ui.db --on-conflict skip

# OR if you manually edited /root/xui-preview.json:
sudo easy-remna migrate import /root/xui-preview.json --on-conflict skip
```

At the end, a JSON summary is printed: `{"parsed": 42, "created": 42, "updated": 0, "skipped": 0, "failed": 0}`.

---

## 4. Migrating from Marzban (Live API or JSON)

There are **two methods**: connecting directly to a live Marzban API **or** importing from a JSON dump.

### Method A — Direct migration via Marzban API (fastest)

Works when the new server can reach the Marzban panel over HTTPS/HTTP:

```bash
# 1. Preview to JSON (does not modify Remnawave)
sudo easy-remna migrate from-marzban \
  --marzban-url "https://old-marzban.example.com:8000" \
  --marzban-user "admin" \
  --marzban-pass "YOUR_MARZBAN_PASSWORD" \
  --to-json /root/marzban-preview.json

# (add --insecure if Marzban uses a self-signed SSL certificate)

# 2. Check the result (note on_hold -> DISABLED statuses!)
jq '{count, sample: .users[:3]}' /root/marzban-preview.json

# 3. Dry run
sudo easy-remna migrate import /root/marzban-preview.json --dry-run

# 4. Live import
sudo easy-remna migrate import /root/marzban-preview.json --on-conflict skip
```

Or import directly without an intermediate file (run with `--dry-run` first, then without):

```bash
sudo easy-remna migrate from-marzban \
  --marzban-url "https://old-marzban.example.com:8000" \
  --marzban-user "admin" \
  --marzban-pass "YOUR_MARZBAN_PASSWORD" \
  --on-conflict skip \
  --dry-run
```

> **Security tip:** after running a command with `--marzban-pass`, remove that line from your bash history (`history -d $(history 1 | awk '{print $1}')`) or use Method B with an exported JSON file.

---

### Method B — Via JSON file (when Marzban is firewalled)

#### 1. Export users on the **old** Marzban server

Using the local API (typically port `8000`):

```bash
# Obtain a JWT token (password prompt is hidden)
read -r -p "Marzban admin username: " MZB_USER
read -r -s -p "Marzban admin password: " MZB_PASS; echo

MZB_TOKEN="$(curl -kfsS -X POST "http://127.0.0.1:8000/api/admin/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  --data-urlencode "username=${MZB_USER}" \
  --data-urlencode "password=${MZB_PASS}" \
  | jq -r '.access_token')"

# Save all users to JSON
curl -kfsS "http://127.0.0.1:8000/api/users" \
  -H "Authorization: Bearer ${MZB_TOKEN}" \
  -o /tmp/marzban-users.json
chmod 600 /tmp/marzban-users.json

# Verify user count
jq '.users | length' /tmp/marzban-users.json
```

*(If Marzban listens on HTTPS port 8000 or 443, replace `http://127.0.0.1:8000` with `https://127.0.0.1:8000` or `https://your-domain`.)*

#### 2. Copy the JSON to the **new** server

```bash
scp /tmp/marzban-users.json root@<NEW_SERVER_IP>:/root/marzban-users.json
```

#### 3. Preview and import on the **new** server

```bash
chmod 600 /root/marzban-users.json

# Dry run
sudo easy-remna migrate from-marzban /root/marzban-users.json --dry-run

# Live import (preserves VLESS UUIDs, Trojan, and Shadowsocks passwords)
sudo easy-remna migrate from-marzban /root/marzban-users.json --on-conflict skip
```

---

## 5. Bonus: Migrating from Another Remnawave Panel

### Option 1 — Direct API sync (`sync`)

```bash
# Dry run
sudo easy-remna migrate sync \
  --source-url "https://old-panel.example.com" \
  --source-token "eyJ..." \
  --on-conflict skip \
  --dry-run

# Live sync
sudo easy-remna migrate sync \
  --source-url "https://old-panel.example.com" \
  --source-token "eyJ..." \
  --on-conflict skip
```

### Option 2 — Via JSON / CSV file

```bash
# On the old server (JSON for full migration, CSV for reports/Excel):
sudo easy-remna migrate export /root/remna-users.json
sudo easy-remna migrate export /root/remna-users.csv

# On the new server:
sudo easy-remna migrate import /root/remna-users.json --on-conflict skip --dry-run
sudo easy-remna migrate import /root/remna-users.json --on-conflict skip
```

> To relocate an **entire** Remnawave panel (with history, nodes, hosts, configs, and SSL), prefer `easy-remna backup create` → `easy-remna backup restore <archive> [--domain newdomain.com]`. See [`BACKUP-RESTORE.md`](BACKUP-RESTORE.md).

---

## 6. Interactive Import via Menu / Wizard

If you prefer not to run CLI commands manually:

- **During initial installation:** `sudo easy-remna wizard` → mode **2 (Detailed)** → **Step 9** → import existing clients right after installation → choose `3x-ui` / `Marzban` / `Remnawave JSON` and enter the file path.
- **On an existing server (reconfigure):** `sudo easy-remna reconfigure` → section **`11` (Client import)**.
- **From the full management menu:** `sudo easy-remna` → option **`10` (Client migration)** → `d` (3x-ui) / `e` (Marzban).

---

## 7. Migration Flags and Squad Selection

All commands (`import`, `sync`, `from-3xui`, `from-marzban`) accept the same flags:

| Flag | Default | Description |
|---|---|---|
| `--dry-run` | off | Show which users would be created/updated **without** writing to Remnawave |
| `--to-json <file.json>` | — | *(For `from-3xui` and `from-marzban`)* Convert to JSON only for manual review/editing |
| `--on-conflict skip` | **yes** | Skip users whose `username` already exists |
| `--on-conflict update` | — | Update status, traffic limit, `expireAt`, and fields of existing users |
| `--on-conflict rename` | — | Create a duplicate with suffix `_2`, `_3`, ... |
| `--squad-uuid <uuid>` | 1st squad (`Default-Squad`) | Assign a specific Internal Squad (may be repeated **multiple times**!) |
| `--regenerate-secrets` | off | Generate fresh `vlessUuid`, passwords, and `shortUuid` instead of preserving old ones |
| `--insecure` | off | Ignore SSL certificate errors on the source Marzban/Remnawave server |

### Granting migrated users both direct access and CDN whitelist bypass (`Whitelist-Bypass`)

Look up the squad UUIDs in `/etc/easy-remna/config.env`:

```bash
grep -E '^(INTERNAL_SQUAD_UUID|WL_BS_SQUAD_UUID)=' /etc/easy-remna/config.env
```

Pass both `--squad-uuid` flags during import:

```bash
sudo easy-remna migrate from-3xui /root/x-ui.db \
  --squad-uuid "<INTERNAL_SQUAD_UUID>" \
  --squad-uuid "<WL_BS_SQUAD_UUID>" \
  --on-conflict skip
```

---

## 8. Post-Migration Checklist

1. **Verify users in Remnawave Panel:** open the login URL from `/etc/easy-remna/credentials.txt` → **Users** — confirm counts, statuses, `expireAt` dates, and squad membership (`Default-Squad`).
2. **Review `on_hold` (from Marzban) and never-expiring users (from 3X-UI):**
   - Marzban `on_hold` accounts are imported as `DISABLED` — activate the ones you need manually.
   - 3X-UI accounts with negative `expiryTime` (countdown on first connect) receive `2099-12-31`.
3. **Test subscriptions on 1–2 devices:** copy a new subscription URL from the panel and import it into **Happ / v2rayNG / v2rayN / Shadowrocket / Sing-box / Mihomo**. Verify:
   - `DE XHTTP` (TCP 443) works;
   - `DE Hysteria2` (UDP 443) works;
   - `DE Обход БС · ...` works *(if CDN is enabled — see [`docs/en/CDN-SETUP.md`](CDN-SETUP.md))*;
   - Russian sites go `DIRECT`, MAX (`max.ru`) is blocked.
4. **Distribute new subscription URLs to users:**
   - Subscription URL: `https://<SUB_DOMAIN>/<SUB_PREFIX>/<shortUuid>` *(or the CDN mirror URL if the user is behind a whitelist)*.
   - Short redirect (if enabled): `https://<MAIN_DOMAIN>/<SUB_REDIRECT_PATH>/<shortUuid>`.
   - If keeping the **same domain**, you can redirect legacy URLs via `sudo easy-remna nginx redirect-add </old> <https://...> 302`.
   - When migrating from **3X-UI**, `subId` is preserved as `shortUuid`, making batch URL construction easy if you have a bot or mailer (or export a ready list via `sudo easy-remna migrate export /root/new-users.csv`).
5. **Delete temporary dumps containing secrets (UUIDs/passwords) on both servers!**

```bash
# On the new server:
rm -f /root/x-ui.db /root/xui-preview.json /root/marzban-users.json /root/marzban-preview.json /root/remna-users.json /root/remna-users.csv

# On the old server:
rm -f /tmp/x-ui-backup.db /tmp/marzban-users.json
```

---

## 9. Troubleshooting and Common Errors

| Issue / error | Cause | Fix |
|---|---|---|
| `sqlite3.OperationalError: database is locked` or missing clients | `x-ui.db` was copied without flushing the WAL journal (`x-ui.db-wal`) while the panel was live | Create the backup using `sqlite3 /etc/x-ui/x-ui.db ".backup '/tmp/x-ui-backup.db'"`, or briefly stop `x-ui` during `cp`. |
| `failed > 0` during import, or `vlessUuid` / `shortUuid` changed | `shortUuid`/`vlessUuid` collision with an existing user, or strict `subId` format validation | The script automatically falls back and creates the user with a fresh UUID/shortUuid (check `[ERR]` on stderr). For widespread collisions, re-run with `--regenerate-secrets`. |
| Cyrillic / spaces / `@` / `.` stripped from usernames | Remnawave only allows `[a-zA-Z0-9_-]` (3–36 chars) in `username` | Invalid characters are automatically replaced with `_` (e.g., `ivan.petrov@mail` → `ivan_petrov_mail`). Preview the mapping ahead of time with `--to-json`. |
| Fewer users migrated from 3X-UI than rows shown in the panel | The same `email` appeared across multiple inbounds (e.g., VLESS + Hysteria) | Expected behavior: duplicate `email` entries merge into a single Remnawave user who automatically gets every protocol in their squad. |
| `0` users migrated from Marzban or `HTTP 401` | Wrong username/password or account is not a `sudo` admin | Ensure the Marzban account has `sudo` admin privileges and omit `/dashboard` from the URL (e.g., `https://panel.example.com:8000`). |
| `SSL: CERTIFICATE_VERIFY_FAILED` on `from-marzban` | Self-signed certificate or connecting by raw IP | Pass `--insecure`, or export the JSON locally on the old server (Method B). |
| Marzban has > 1000 users and the API didn't return all of them | Page limit/timeout on older Marzban builds or reverse proxies | Export with an explicit range `curl ".../api/users?offset=0&limit=5000"` and import the JSON file. |
| Every user shows `0 GB used` after import | Historical traffic usage is not migrated | Expected behavior; only `trafficLimitBytes` and `expireAt` are transferred. |
| Some migrated 3X-UI users have no connections in their subscription | No Internal Squad assigned or node has no active inbounds | Verify users belong to `Default-Squad` in the panel and check `sudo easy-remna whitelist sub-preview`. |
