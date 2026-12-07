[🇷🇺 Русский](../BACKUP-RESTORE.md) · **🇬🇧 English** · [🇮🇷 فارسی](../fa/BACKUP-RESTORE.md) · [🇨🇳 简体中文](../zh-CN/BACKUP-RESTORE.md) · [⬅ README](../../README.en.md)

# Backups, Restore, and Moving to a New VPS / Domain

`easy-remna` creates automated daily full backups (PostgreSQL + portable user JSON + configs + SSL), supports **AES-256-CBC (PBKDF2)** encryption, **Telegram** delivery, **rclone** uploads (S3 / Google Drive / Yandex Disk / Backblaze B2), and restoring **with a domain change**.

---

## Table of Contents

1. [What Is Included in a Backup](#1-what-is-included-in-a-backup)
2. [Creating and Listing Backups](#2-creating-and-listing-backups)
3. [Automated Backups, AES-256 Encryption, Telegram, and rclone](#3-automated-backups-aes-256-encryption-telegram-and-rclone)
4. [Restoring on the Same Server](#4-restoring-on-the-same-server)
5. [Full Migration to a New VPS (Same Domain)](#5-full-migration-to-a-new-vps-same-domain)
6. [Moving with a Domain Change (`--domain`)](#6-moving-with-a-domain-change---domain)
7. [Quick PostgreSQL-Only Rollback (Pre-Update Snapshots)](#7-quick-postgresql-only-rollback-pre-update-snapshots)
8. [Manual Decryption of an `.enc` Archive](#8-manual-decryption-of-an-enc-archive)

---

## 1. What Is Included in a Backup

Each archive `easy-remna-<domain>-YYYYMMDD-HHMMSS.tar.gz` *(or `.tar.gz.enc`, permissions `chmod 600`)* contains:

- `manifest.json` — version, UTC timestamp, server role, domains, decoy theme, hostname;
- `remnawave-db.sql` — full logical PostgreSQL dump (`pg_dump --clean --if-exists`);
- `users-export.json` — portable API export of all users *(handy across major DB upgrades)*;
- `/etc/easy-remna/` — `config.env`, `credentials.txt`, `xray-profile.json`, `cdn-fronts.json`, `cdn-guide-*.txt`, `cascade-upstreams.json`, `allowed-panel-ips.list`;
- `/opt/remnawave/` and `/opt/remnanode/` — `docker-compose.yml`, `.env` (**including `APP_SECRET` and DB credentials!**), `geodata` *(large `xray-core` binaries are excluded and re-downloaded automatically)*;
- `/etc/nginx/` — all vhosts, snippets, and custom redirects;
- `/etc/fail2ban/{jail.d,filter.d,action.d}/`;
- `/etc/letsencrypt/` — certificates, private keys, and deploy-hook;
- `/var/www/decoy/` — active decoy website;
- `/opt/easy-remna/config/` and `/opt/easy-remna/client-templates/`.

> **Keep backups secure!** Without encryption, the archive contains `APP_SECRET`, DB passwords, the API token, private SSL keys, and every user's UUID. For cloud storage and Telegram, **always set `BACKUP_ENCRYPT_PASS`**.

---

## 2. Creating and Listing Backups

```bash
# Create a full backup in the default directory (/var/backups/easy-remna)
sudo easy-remna backup create

# Create a backup in a custom directory
sudo easy-remna backup create /mnt/backup

# List local backups
sudo easy-remna backup list
```

---

## 3. Automated Backups, AES-256 Encryption, Telegram, and rclone

By default, `easy-remna-backup.timer` runs **daily at `03:30`** (+ up to 15 min random jitter) and retains archives for **14 days** (`BACKUP_RETENTION_DAYS`).

The easiest way to configure everything is interactively:

```bash
sudo easy-remna reconfigure
# Pick section: 9 (Updates & backups)
```

### Setting up a Telegram bot (backup uploads + update reports)

1. In Telegram, message **@BotFather** → `/newbot` → copy your **`TG_BOT_TOKEN`**.
2. Open the new bot and tap **Start** (or add it to a private channel/group).
3. Find your **`TG_CHAT_ID`** (e.g., message `@userinfobot` or run `curl -s "https://api.telegram.org/bot<TOKEN>/getUpdates"`).
4. Enter the token and Chat ID in `easy-remna reconfigure` → section `9`, then test:
   ```bash
   sudo easy-remna backup create
   ```

> **Telegram Bot API limit:** files **< 48 MB** are uploaded directly as documents; if an archive is larger, the bot sends a text notification with the server file path (use **rclone** for larger archives).

### Setting up cloud uploads via `rclone` (S3 / Google Drive / B2 / Yandex Disk)

```bash
# 1. Install rclone and configure a remote (e.g. 's3bkp')
sudo apt-get update && sudo apt-get install -y rclone
sudo rclone config

# 2. Verify access
sudo rclone lsd s3bkp:

# 3. Set RCLONE_REMOTE inside easy-remna reconfigure (section 9):
#    e.g.: s3bkp:my-bucket/remnawave
```

### Checking timer status

```bash
systemctl status easy-remna-backup.timer
systemctl list-timers 'easy-remna-*'
journalctl -u easy-remna-backup.service -n 50 --no-pager
```

---

## 4. Restoring on the Same Server

```bash
# List available archives
sudo easy-remna backup list

# Restore a plain archive
sudo easy-remna backup restore /var/backups/easy-remna/easy-remna-example.com-20261208-033000.tar.gz

# Restore an encrypted .enc archive (prompts for password interactively, or pass --password)
sudo easy-remna backup restore /var/backups/easy-remna/easy-remna-example.com-20261208-033000.tar.gz.enc

# Skip overwriting existing SSL certificates
sudo easy-remna backup restore /path/to/backup.tar.gz --no-certs

# Non-interactive (for scripting)
sudo easy-remna backup restore /path/to/backup.tar.gz.enc --password "SECRET" --yes
```

The script displays `manifest.json`, asks for confirmation, stops containers, extracts files, restores the PostgreSQL dump (preserving the original `APP_SECRET`!), and restarts Nginx, Docker, `fail2ban`, and the firewall.

---

## 5. Full Migration to a New VPS (Same Domain)

1. On the **old** server, create a fresh backup and copy it to the new VPS:
   ```bash
   sudo easy-remna backup create
   scp /var/backups/easy-remna/easy-remna-*.tar.gz* root@<NEW_VPS_IP>:/root/
   ```
2. On the **new** clean VPS (Ubuntu 22.04/24.04 or Debian 12+), download only the `easy-remna` CLI (without launching the wizard):
   ```bash
   curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --update-only
   ```
3. Install base packages (Docker, Nginx, fail2ban, UFW, Certbot) if not already installed:
   ```bash
   sudo apt-get update && sudo apt-get install -y ca-certificates curl gnupg jq python3 openssl rsync ufw fail2ban certbot iptables-persistent sqlite3
   curl -fsSL https://get.docker.com | sudo sh
   sudo bash -c 'source /opt/easy-remna/lib/common.sh; source /opt/easy-remna/lib/nginx.sh; check_os; install_nginx_modern'
   ```
4. Restore the backup:
   ```bash
   sudo easy-remna backup restore /root/easy-remna-*.tar.gz*
   ```
5. In DNS, switch the domain's **`A` records** (`example.com`, panel subdomain, subscription subdomain) to **`<NEW_VPS_IP>`**.
6. Re-enable systemd timers and run health checks:
   ```bash
   sudo easy-remna update --enable
   sudo easy-remna reconfigure   # optional: section 9 (enable backup timer)
   sudo easy-remna doctor
   ```
7. Delete the archive from `/root/` after verification (`rm -f /root/easy-remna-*.tar.gz*`). **Client subscription URLs do NOT change!**

---

## 6. Moving with a Domain Change (`--domain`)

1. Point DNS **`A` records for the new domain** (`newdomain.com` + the same neutral panel/subscription subdomain prefixes, or `*.newdomain.com`) to the server's IP.
2. Run restore with the **`--domain`** flag:
   ```bash
   sudo easy-remna backup restore /root/easy-remna-old.com-....tar.gz.enc --domain newdomain.com --no-certs
   ```
   The script automatically:
   - replaces `old.com` → `newdomain.com` in `MAIN_DOMAIN`, `PANEL_DOMAIN`, `SUB_DOMAIN`, and `/opt/remnawave/.env`;
   - issues a new ECDSA SAN Let's Encrypt certificate;
   - regenerates the decoy website and Nginx configs for the new domain.
3. **Mandatory steps after changing domains:**
   - regenerate the Xray profile and sync panel hosts (the Hysteria2 certificate path changes to `/etc/letsencrypt/live/newdomain.com/`!):
     ```bash
     sudo easy-remna whitelist apply
     ```
   - in **Remnawave Panel → Hosts**, verify that `address`, `sni`, and `host` on direct hosts point to `newdomain.com` (and if using a CDN, update the Origin in your CDN dashboard to `newdomain.com`).
   - run `sudo easy-remna doctor`.

---

## 7. Quick PostgreSQL-Only Rollback (Pre-Update Snapshots)

Before every auto-update, `easy-remna` saves a compressed DB dump in `/var/backups/easy-remna/db-snapshots/` *(keeps the latest 10)*:

```bash
ls -lh /var/backups/easy-remna/db-snapshots/

# Restore a specific DB snapshot:
cd /opt/remnawave
PG_USER="$(grep '^POSTGRES_USER=' .env | cut -d= -f2- | tr -d '"')"
PG_DB="$(grep '^POSTGRES_DB=' .env | cut -d= -f2- | tr -d '"')"

docker compose stop remnawave
gunzip -c /var/backups/easy-remna/db-snapshots/remnawave-db-pre-update-YYYYMMDD-HHMMSS.sql.gz \
  | docker exec -i remnawave-db psql -U "$PG_USER" -d "$PG_DB"
docker compose start remnawave
```

---

## 8. Manual Decryption of an `.enc` Archive

Encryption uses standard OpenSSL (`AES-256-CBC`, `PBKDF2`, `100 000` iterations) — you can decrypt an archive on any Linux or macOS machine even without `easy-remna`:

```bash
openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 \
  -in easy-remna-example.com-20261208-033000.tar.gz.enc \
  -out restored.tar.gz

# Inspect contents without extracting
tar -tzf restored.tar.gz | head -n 40

# Extract only the portable user JSON export
tar -xzf restored.tar.gz ./users-export.json
```
