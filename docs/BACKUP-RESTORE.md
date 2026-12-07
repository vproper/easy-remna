**🇷🇺 Русский** · [🇬🇧 English](en/BACKUP-RESTORE.md) · [🇮🇷 فارسی](fa/BACKUP-RESTORE.md) · [🇨🇳 简体中文](zh-CN/BACKUP-RESTORE.md) · [⬅ README](../README.md)

# Бэкапы, восстановление и переезд на новый VPS / домен

`easy-remna` автоматически делает ежедневные полные бэкапы (PostgreSQL + переносимый JSON клиентов + конфиги + SSL), поддерживает шифрование **AES-256-CBC (PBKDF2)**, отправку в **Telegram**, выгрузку через **rclone** (S3 / Google Drive / Яндекс Диск / Backblaze B2) и восстановление **со сменой домена**.

---

## Содержание

1. [Что входит в бэкап](#1-что-входит-в-бэкап)
2. [Создание и просмотр бэкапов](#2-создание-и-просмотр-бэкапов)
3. [Автоматические бэкапы, шифрование AES-256, Telegram и rclone](#3-автоматические-бэкапы-шифрование-aes-256-telegram-и-rclone)
4. [Восстановление на том же сервере](#4-восстановление-на-том-же-сервере)
5. [Полный переезд на новый VPS (с тем же доменом)](#5-полный-переезд-на-новый-vps-с-тем-же-доменом)
6. [Переезд со сменой домена (`--domain`)](#6-переезд-со-сменой-домена---domain)
7. [Быстрый откат только БД PostgreSQL (pre-update снапшоты)](#7-быстрый-откат-только-бд-postgresql-pre-update-снапшоты)
8. [Ручная расшифровка `.enc` архива](#8-ручная-расшифровка-enc-архива)

---

## 1. Что входит в бэкап

Каждый архив `easy-remna-<domain>-YYYYMMDD-HHMMSS.tar.gz` *(или `.tar.gz.enc`, права `chmod 600`)* содержит:

- `manifest.json` — версия, дата UTC, роль, домены, тема заглушки, hostname;
- `remnawave-db.sql` — полный логический дамп PostgreSQL (`pg_dump --clean --if-exists`);
- `users-export.json` — переносимый API-экспорт всех пользователей *(на случай мажорного обновления БД)*;
- `/etc/easy-remna/` — `config.env`, `credentials.txt`, `xray-profile.json`, `cdn-fronts.json`, `cdn-guide-*.txt`, `cascade-upstreams.json`, `allowed-panel-ips.list`;
- `/opt/remnawave/` и `/opt/remnanode/` — `docker-compose.yml`, `.env` (**включая `APP_SECRET` и ключи БД!**), `geodata` *(тяжёлые бинарники `xray-core` исключаются и перекачиваются автоматически)*;
- `/etc/nginx/` — все vhost'ы, сниппеты и пользовательские редиректы;
- `/etc/fail2ban/{jail.d,filter.d,action.d}/`;
- `/etc/letsencrypt/` — сертификаты, ключи и deploy-hook;
- `/var/www/decoy/` — текущий сайт-заглушка;
- `/opt/easy-remna/config/` и `/opt/easy-remna/client-templates/`.

> **Храните бэкапы в безопасности!** Без шифрования архив содержит `APP_SECRET`, пароли БД, API-токен, приватные SSL-ключи и UUID всех пользователей. Для облака и Telegram **обязательно включайте `BACKUP_ENCRYPT_PASS`**.

---

## 2. Создание и просмотр бэкапов

```bash
# Создать полный бэкап в каталог по умолчанию (/var/backups/easy-remna)
sudo easy-remna backup create

# Создать бэкап в указанную директорию
sudo easy-remna backup create /mnt/backup

# Список локальных бэкапов
sudo easy-remna backup list
```

---

## 3. Автоматические бэкапы, шифрование AES-256, Telegram и rclone

По умолчанию `easy-remna-backup.timer` запускается **ежедневно в `03:30`** (+ случайная задержка до 15 мин) и хранит архивы **14 дней** (`BACKUP_RETENTION_DAYS`).

Проще всего настроить всё интерактивно:

```bash
sudo easy-remna reconfigure
# Выберите раздел: 9 (Обновления и бэкапы)
```

### Настройка Telegram-бота (отправка бэкапов + отчёты об обновлениях)

1. В Telegram напишите **@BotFather** → `/newbot` → скопируйте **`TG_BOT_TOKEN`**.
2. Откройте созданного бота и нажмите **Start** (или добавьте его в закрытый канал/группу).
3. Узнайте **`TG_CHAT_ID`** (например, напишите боту @userinfobot или запросите `curl -s "https://api.telegram.org/bot<TOKEN>/getUpdates"`).
4. Укажите токен и Chat ID в `easy-remna reconfigure` → раздел `9` и проверьте:
   ```bash
   sudo easy-remna backup create
   ```

> **Лимит Telegram Bot API:** файлы **< 48 МБ** отправляются прямо документом; если архив больше — бот пришлёт текстовое уведомление с путём к файлу на сервере (в этом случае используйте **rclone**).

### Настройка выгрузки в облако через `rclone` (S3 / Google Drive / B2 / Яндекс Диск)

```bash
# 1. Установите rclone и создайте remote (например 's3bkp')
sudo apt-get update && sudo apt-get install -y rclone
sudo rclone config

# 2. Проверьте доступ
sudo rclone lsd s3bkp:

# 3. Укажите в easy-remna reconfigure (раздел 9) RCLONE_REMOTE:
#    например: s3bkp:my-bucket/remnawave
```

### Проверка статуса таймера

```bash
systemctl status easy-remna-backup.timer
systemctl list-timers 'easy-remna-*'
journalctl -u easy-remna-backup.service -n 50 --no-pager
```

---

## 4. Восстановление на том же сервере

```bash
# Список доступных архивов
sudo easy-remna backup list

# Восстановление обычного архива
sudo easy-remna backup restore /var/backups/easy-remna/easy-remna-example.com-20261208-033000.tar.gz

# Восстановление зашифрованного .enc архива (пароль спросит интерактивно или через --password)
sudo easy-remna backup restore /var/backups/easy-remna/easy-remna-example.com-20261208-033000.tar.gz.enc

# Без перезаписи текущих SSL-сертификатов
sudo easy-remna backup restore /path/to/backup.tar.gz --no-certs

# Неинтерактивно (для скриптов)
sudo easy-remna backup restore /path/to/backup.tar.gz.enc --password "СЕКРЕТ" --yes
```

Скрипт покажет `manifest.json`, запросит подтверждение, остановит контейнеры, распакует файлы, зальёт дамп PostgreSQL (сохранив прежний `APP_SECRET`!), перезапустит Nginx, Docker, `fail2ban` и фаервол.

---

## 5. Полный переезд на новый VPS (с тем же доменом)

1. На **старом** сервере создайте свежий бэкап и скопируйте его на новый:
   ```bash
   sudo easy-remna backup create
   scp /var/backups/easy-remna/easy-remna-*.tar.gz* root@<IP_НОВОГО_VPS>:/root/
   ```
2. На **новом** чистом VPS (Ubuntu 22.04/24.04 или Debian 12+) скачайте только CLI `easy-remna` (без запуска мастера):
   ```bash
   curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --update-only
   ```
3. Поставьте базовые пакеты (Docker, Nginx, fail2ban, UFW, Certbot) — если ещё не стоят:
   ```bash
   sudo apt-get update && sudo apt-get install -y ca-certificates curl gnupg jq python3 openssl rsync ufw fail2ban certbot iptables-persistent sqlite3
   curl -fsSL https://get.docker.com | sudo sh
   sudo bash -c 'source /opt/easy-remna/lib/common.sh; source /opt/easy-remna/lib/nginx.sh; check_os; install_nginx_modern'
   ```
4. Разверните бэкап:
   ```bash
   sudo easy-remna backup restore /root/easy-remna-*.tar.gz*
   ```
5. В DNS переключите **`A`-записи** домена (`example.com`, поддомены панели и подписок) на **`<IP_НОВОГО_VPS>`**.
6. Восстановите systemd-таймеры и проверьте здоровье:
   ```bash
   sudo easy-remna update --enable
   sudo easy-remna reconfigure   # опционально: раздел 9 (вкл. backup timer)
   sudo easy-remna doctor
   ```
7. Удалите архив из `/root/` после проверки (`rm -f /root/easy-remna-*.tar.gz*`). **Ссылки подписок клиентов НЕ меняются!**

---

## 6. Переезд со сменой домена (`--domain`)

1. Направьте DNS **`A`-записи нового домена** (`newdomain.com` + те же нейтральные префиксы поддоменов панели/подписок, либо `*.newdomain.com`) на IP сервера.
2. Запустите восстановление с флагом **`--domain`**:
   ```bash
   sudo easy-remna backup restore /root/easy-remna-old.com-....tar.gz.enc --domain newdomain.com --no-certs
   ```
   Скрипт автоматически:
   - заменит `old.com` → `newdomain.com` в `MAIN_DOMAIN`, `PANEL_DOMAIN`, `SUB_DOMAIN` и `/opt/remnawave/.env`;
   - выпустит новый ECDSA SAN-сертификат Let's Encrypt;
   - перегенерирует сайт-заглушку и Nginx под новый домен.
3. **Обязательно после смены домена:**
   - перегенерируйте Xray-профиль и обновите хосты в панели (путь к сертификату Hysteria2 изменится на `/etc/letsencrypt/live/newdomain.com/`!):
     ```bash
     sudo easy-remna whitelist apply
     ```
   - в **Remnawave Panel → Hosts** проверьте, что `address`, `sni` и `host` у прямых хостов указывают на `newdomain.com` (а если используется CDN — обновите Origin в ЛК CDN на `newdomain.com`).
   - выполните `sudo easy-remna doctor`.

---

## 7. Быстрый откат только БД PostgreSQL (pre-update снапшоты)

Перед каждым автообновлением `easy-remna` сохраняет сжатый дамп БД в `/var/backups/easy-remna/db-snapshots/` *(хранятся последние 10 штук)*:

```bash
ls -lh /var/backups/easy-remna/db-snapshots/

# Восстановление конкретного снапшота БД:
cd /opt/remnawave
PG_USER="$(grep '^POSTGRES_USER=' .env | cut -d= -f2- | tr -d '"')"
PG_DB="$(grep '^POSTGRES_DB=' .env | cut -d= -f2- | tr -d '"')"

docker compose stop remnawave
gunzip -c /var/backups/easy-remna/db-snapshots/remnawave-db-pre-update-YYYYMMDD-HHMMSS.sql.gz \
  | docker exec -i remnawave-db psql -U "$PG_USER" -d "$PG_DB"
docker compose start remnawave
```

---

## 8. Ручная расшифровка `.enc` архива

Шифрование выполняется стандартным OpenSSL (`AES-256-CBC`, `PBKDF2`, `100 000` итераций) — вы можете расшифровать архив на любом Linux/macOS даже без `easy-remna`:

```bash
openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 \
  -in easy-remna-example.com-20261208-033000.tar.gz.enc \
  -out restored.tar.gz

# Просмотреть содержимое без распаковки
tar -tzf restored.tar.gz | head -n 40

# Извлечь только переносимый JSON пользователей
tar -xzf restored.tar.gz ./users-export.json
```
