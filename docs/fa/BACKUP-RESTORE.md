[🇷🇺 Русский](../BACKUP-RESTORE.md) · [🇬🇧 English](../en/BACKUP-RESTORE.md) · **🇮🇷 فارسی** · [🇨🇳 简体中文](../zh-CN/BACKUP-RESTORE.md) · [⬅ README](../../README.fa.md)

# پشتیبان‌گیری، بازیابی و انتقال به VPS یا دامنه جدید

`easy-remna` به‌طور خودکار روزانه نسخه پشتیبان کامل (PostgreSQL + خروجی JSON قابل حمل کاربران + فایل‌های پیکربندی + گواهی‌های SSL) تهیه می‌کند و از رمزنگاری **AES-256-CBC (PBKDF2)**، ارسال به **Telegram**، آپلود با **rclone** (S3 / Google Drive / Yandex Disk / Backblaze B2) و بازیابی **همراه با تغییر دامنه** پشتیبانی می‌نماید.

---

## فهرست مطالب

1. [محتویات نسخه پشتیبان](#1-محتویات-نسخه-پشتیبان)
2. [ساخت و مشاهده نسخه‌های پشتیبان](#2-ساخت-و-مشاهده-نسخههای-پشتیبان)
3. [پشتیبان‌گیری خودکار، رمزنگاری AES-256، Telegram و rclone](#3-پشتیبانگیری-خودکار-رمزنگاری-aes-256-telegram-و-rclone)
4. [بازیابی روی همان سرور](#4-بازیابی-روی-همان-سرور)
5. [انتقال کامل به VPS جدید (با همان دامنه)](#5-انتقال-کامل-به-vps-جدید-با-همان-دامنه)
6. [انتقال همراه با تغییر دامنه (`--domain`)](#6-انتقال-همراه-با-تغییر-دامنه---domain)
7. [بازگردانی سریع فقط پایگاه داده PostgreSQL (اسنپ‌شات‌های pre-update)](#7-بازگردانی-سریع-فقط-پایگاه-داده-postgresql-اسنپشاتهای-pre-update)
8. [رمزگشایی دستی آرشیو `.enc`](#8-رمزگشایی-دستی-آرشیو-enc)

---

## 1. محتویات نسخه پشتیبان

هر آرشیو `easy-remna-<domain>-YYYYMMDD-HHMMSS.tar.gz` *(یا `.tar.gz.enc` با دسترسی `chmod 600`)* شامل موارد زیر است:

- `manifest.json` — نسخه، تاریخ UTC، نقش سرور، دامنه‌ها، قالب سایت پوششی و hostname؛
- `remnawave-db.sql` — دامپ منطقی کامل PostgreSQL (`pg_dump --clean --if-exists`)؛
- `users-export.json` — خروجی قابل حمل API از تمام کاربران *(برای موارد ارتقای نسخه اصلی دیتابیس)*؛
- `/etc/easy-remna/` — `config.env`، `credentials.txt`، `xray-profile.json`، `cdn-fronts.json`، `cdn-guide-*.txt`، `cascade-upstreams.json` و `allowed-panel-ips.list`؛
- `/opt/remnawave/` و `/opt/remnanode/` — `docker-compose.yml`، `.env` (**شامل `APP_SECRET` و کلیدهای پایگاه داده!**) و `geodata` *(باینری‌های حجیم `xray-core` مستثنی شده و خودکار دوباره دانلود می‌شوند)*؛
- `/etc/nginx/` — تمامی vhostها، اسنیپت‌ها و ریدایرکت‌های سفارشی؛
- `/etc/fail2ban/{jail.d,filter.d,action.d}/`؛
- `/etc/letsencrypt/` — گواهی‌ها، کلیدها و deploy-hook؛
- `/var/www/decoy/` — سایت پوششی فعلی؛
- `/opt/easy-remna/config/` و `/opt/easy-remna/client-templates/`.

> **نسخه‌های پشتیبان را در جای امن نگه دارید!** بدون رمزنگاری، این آرشیو شامل `APP_SECRET`، رمزهای پایگاه داده، توکن API، کلیدهای خصوصی SSL و UUID تمامی کاربران است. برای ذخیره ابری و ارسال به تلگرام **حتماً `BACKUP_ENCRYPT_PASS` را فعال کنید**.

---

## 2. ساخت و مشاهده نسخه‌های پشتیبان

```bash
# ساخت بکاپ کامل در مسیر پیش‌فرض (/var/backups/easy-remna)
sudo easy-remna backup create

# ساخت بکاپ در مسیر دلخواه
sudo easy-remna backup create /mnt/backup

# فهرست بکاپ‌های محلی
sudo easy-remna backup list
```

---

## 3. پشتیبان‌گیری خودکار، رمزنگاری AES-256، Telegram و rclone

به‌صورت پیش‌فرض، `easy-remna-backup.timer` **هر روز ساعت `03:30`** (+ تأخیر تصادفی تا 15 دقیقه) اجرا می‌شود و آرشیوها را **14 روز** نگه می‌دارد (`BACKUP_RETENTION_DAYS`).

ساده‌ترین راه برای تنظیم همه موارد به‌صورت تعاملی:

```bash
sudo easy-remna reconfigure
# بخش 9 (Updates and backups) را انتخاب کنید
```

### تنظیم ربات تلگرام (ارسال بکاپ + گزارش‌های به‌روزرسانی)

1. در تلگرام به **@BotFather** پیام دهید → `/newbot` → مقدار **`TG_BOT_TOKEN`** را کپی کنید.
2. ربات ساخته‌شده را باز کرده و **Start** را بزنید (یا آن را به کانال/گروه خصوصی اضافه کنید).
3. شناسه **`TG_CHAT_ID`** را بیابید (مثلاً از ربات `@userinfobot` یا با دستور `curl -s "https://api.telegram.org/bot<TOKEN>/getUpdates"`).
4. توکن و Chat ID را در `easy-remna reconfigure` → بخش `9` وارد کنید و تست نمایید:
   ```bash
   sudo easy-remna backup create
   ```

> **محدودیت Telegram Bot API:** فایل‌های **کوچک‌تر از 48 مگابایت** مستقیماً به‌عنوان سند ارسال می‌شوند؛ اگر آرشیو بزرگ‌تر باشد، ربات یک پیام متنی همراه با مسیر فایل روی سرور می‌فرستد (در این حالت از **rclone** استفاده کنید).

### تنظیم آپلود ابری با `rclone` (S3 / Google Drive / B2 / Yandex Disk)

```bash
# 1. نصب rclone و ساخت یک remote (مثلاً با نام 's3bkp')
sudo apt-get update && sudo apt-get install -y rclone
sudo rclone config

# 2. تست دسترسی
sudo rclone lsd s3bkp:

# 3. در easy-remna reconfigure (بخش 9) مقدار RCLONE_REMOTE را وارد کنید:
#    مثال: s3bkp:my-bucket/remnawave
```

### بررسی وضعیت تایمر

```bash
systemctl status easy-remna-backup.timer
systemctl list-timers 'easy-remna-*'
journalctl -u easy-remna-backup.service -n 50 --no-pager
```

---

## 4. بازیابی روی همان سرور

```bash
# مشاهده فهرست آرشیوهای موجود
sudo easy-remna backup list

# بازیابی آرشیو عادی
sudo easy-remna backup restore /var/backups/easy-remna/easy-remna-example.com-20261208-033000.tar.gz

# بازیابی آرشیو رمزنگاری‌شده .enc (رمز عبور به‌صورت تعاملی یا با --password دریافت می‌شود)
sudo easy-remna backup restore /var/backups/easy-remna/easy-remna-example.com-20261208-033000.tar.gz.enc

# بدون بازنویسی گواهی‌های SSL فعلی
sudo easy-remna backup restore /path/to/backup.tar.gz --no-certs

# حالت غیرتعاملی (مناسب اسکریپت‌ها)
sudo easy-remna backup restore /path/to/backup.tar.gz.enc --password "SECRET" --yes
```

اسکریپت محتوای `manifest.json` را نمایش می‌دهد، تأیید می‌گیرد، کانتینرها را متوقف می‌کند، فایل‌ها را استخراج می‌نماید، دامپ PostgreSQL را بارگذاری می‌کند (**با حفظ همان `APP_SECRET` قبلی!**) و Nginx، Docker، `fail2ban` و فایروال را مجدداً راه‌اندازی می‌کند.

---

## 5. انتقال کامل به VPS جدید (با همان دامنه)

1. روی **سرور قدیمی** یک بکاپ تازه بگیرید و به سرور جدید کپی کنید:
   ```bash
   sudo easy-remna backup create
   scp /var/backups/easy-remna/easy-remna-*.tar.gz* root@<NEW_VPS_IP>:/root/
   ```
2. روی **VPS جدید و خام** (Ubuntu 22.04/24.04 یا Debian 12+) فقط CLI ابزار `easy-remna` را دانلود کنید (بدون اجرای ویزارد):
   ```bash
   curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --update-only
   ```
3. بسته‌های پایه (Docker، Nginx، `fail2ban`، `UFW`، Certbot) را در صورت نصب نبودن نصب کنید:
   ```bash
   sudo apt-get update && sudo apt-get install -y ca-certificates curl gnupg jq python3 openssl rsync ufw fail2ban certbot iptables-persistent sqlite3
   curl -fsSL https://get.docker.com | sudo sh
   sudo bash -c 'source /opt/easy-remna/lib/common.sh; source /opt/easy-remna/lib/nginx.sh; check_os; install_nginx_modern'
   ```
4. نسخه پشتیبان را بازیابی کنید:
   ```bash
   sudo easy-remna backup restore /root/easy-remna-*.tar.gz*
   ```
5. در DNS، **رکوردهای `A`** دامنه (`example.com` و زیردامنه‌های پنل و اشتراک) را به **`<NEW_VPS_IP>`** تغییر دهید.
6. تایمرهای systemd را بازیابی کرده و سلامت سیستم را بررسی کنید:
   ```bash
   sudo easy-remna update --enable
   sudo easy-remna reconfigure   # اختیاری: بخش 9 (فعال‌سازی backup timer)
   sudo easy-remna doctor
   ```
7. پس از اطمینان از صحت عملکرد، آرشیو را از `/root/` پاک کنید (`rm -f /root/easy-remna-*.tar.gz*`). **لینک‌های اشتراک کاربران هیچ تغییری نمی‌کنند!**

---

## 6. انتقال همراه با تغییر دامنه (`--domain`)

1. **رکوردهای `A` دامنه جدید** (`newdomain.com` + همان پیشوندهای خنثی زیردامنه‌های پنل/اشتراک یا `*.newdomain.com`) را به IP سرور متصل کنید.
2. بازیابی را با فلگ **`--domain`** اجرا نمایید:
   ```bash
   sudo easy-remna backup restore /root/easy-remna-old.com-....tar.gz.enc --domain newdomain.com --no-certs
   ```
   اسکریپت به‌طور خودکار:
   - مقدار `old.com` را به `newdomain.com` در `MAIN_DOMAIN`، `PANEL_DOMAIN`، `SUB_DOMAIN` و `/opt/remnawave/.env` جایگزین می‌کند؛
   - یک گواهی جدید ECDSA SAN از Let's Encrypt صادر می‌نماید؛
   - سایت پوششی و تنظیمات Nginx را برای دامنه جدید بازسازی می‌کند.
3. **اقدامات الزامی پس از تغییر دامنه:**
   - پروفایل Xray را بازتولید و هاست‌ها را در پنل به‌روزرسانی کنید (مسیر گواهی Hysteria2 به `/etc/letsencrypt/live/newdomain.com/` تغییر می‌کند!):
     ```bash
     sudo easy-remna whitelist apply
     ```
   - در **Remnawave Panel → Hosts** بررسی کنید که `address`، `sni` و `host` در هاست‌های مستقیم به `newdomain.com` اشاره کنند (و در صورت استفاده از CDN، مقدار Origin را در پنل CDN به `newdomain.com` تغییر دهید).
   - دستور `sudo easy-remna doctor` را اجرا کنید.

---

## 7. بازگردانی سریع فقط پایگاه داده PostgreSQL (اسنپ‌شات‌های pre-update)

پیش از هر به‌روزرسانی خودکار، `easy-remna` یک دامپ فشرده از پایگاه داده در `/var/backups/easy-remna/db-snapshots/` ذخیره می‌کند *(10 نسخه آخر نگهداری می‌شوند)*:

```bash
ls -lh /var/backups/easy-remna/db-snapshots/

# بازیابی یک اسنپ‌شات مشخص از پایگاه داده:
cd /opt/remnawave
PG_USER="$(grep '^POSTGRES_USER=' .env | cut -d= -f2- | tr -d '"')"
PG_DB="$(grep '^POSTGRES_DB=' .env | cut -d= -f2- | tr -d '"')"

docker compose stop remnawave
gunzip -c /var/backups/easy-remna/db-snapshots/remnawave-db-pre-update-YYYYMMDD-HHMMSS.sql.gz \
  | docker exec -i remnawave-db psql -U "$PG_USER" -d "$PG_DB"
docker compose start remnawave
```

---

## 8. رمزگشایی دستی آرشیو `.enc`

رمزنگاری با OpenSSL استاندارد (`AES-256-CBC`، `PBKDF2`، `100 000` تکرار) انجام می‌شود — بنابراین می‌توانید آرشیو را روی هر سیستم Linux یا macOS حتی بدون `easy-remna` رمزگشایی کنید:

```bash
openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 \
  -in easy-remna-example.com-20261208-033000.tar.gz.enc \
  -out restored.tar.gz

# مشاهده فهرست فایل‌ها بدون استخراج
tar -tzf restored.tar.gz | head -n 40

# استخراج فقط فایل JSON قابل حمل کاربران
tar -xzf restored.tar.gz ./users-export.json
```
