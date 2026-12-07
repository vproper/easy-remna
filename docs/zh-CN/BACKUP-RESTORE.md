[🇷🇺 Русский](../BACKUP-RESTORE.md) · [🇬🇧 English](../en/BACKUP-RESTORE.md) · [🇮🇷 فارسی](../fa/BACKUP-RESTORE.md) · **🇨🇳 简体中文** · [⬅ README](../../README.zh-CN.md)

# 备份、恢复与迁移至新 VPS / 更换域名

`easy-remna` 默认每日自动执行完整备份（PostgreSQL + 可移植用户 JSON + 全部配置 + SSL 证书），支持 **AES-256-CBC (PBKDF2)** 加密、推送到 **Telegram**、通过 **rclone** 上传至云存储（S3 / Google Drive / Yandex Disk / Backblaze B2），以及**带域名更换的一键恢复**。

---

## 目录

1. [备份包含哪些内容](#1-备份包含哪些内容)
2. [创建与查看备份](#2-创建与查看备份)
3. [自动备份、AES-256 加密、Telegram 与 rclone](#3-自动备份aes-256-加密telegram-与-rclone)
4. [在本机恢复](#4-在本机恢复)
5. [完整迁移到新 VPS（保留原域名）](#5-完整迁移到新-vps保留原域名)
6. [迁移并更换域名（`--domain`）](#6-迁移并更换域名--domain)
7. [仅快速回滚 PostgreSQL 数据库（更新前快照）](#7-仅快速回滚-postgresql-数据库更新前快照)
8. [手动解密 `.enc` 归档文件](#8-手动解密-enc-归档文件)

---

## 1. 备份包含哪些内容

每个归档文件 `easy-remna-<domain>-YYYYMMDD-HHMMSS.tar.gz`*（或 `.tar.gz.enc`，权限 `chmod 600`）*包含：

- `manifest.json` — 版本号、UTC 日期、服务器角色、域名列表、伪装站点主题、hostname；
- `remnawave-db.sql` — 完整的 PostgreSQL 逻辑转储（`pg_dump --clean --if-exists`）；
- `users-export.json` — 可移植的全量用户 API 导出*（用于应对数据库大版本升级）*；
- `/etc/easy-remna/` — `config.env`、`credentials.txt`、`xray-profile.json`、`cdn-fronts.json`、`cdn-guide-*.txt`、`cascade-upstreams.json`、`allowed-panel-ips.list`；
- `/opt/remnawave/` 与 `/opt/remnanode/` — `docker-compose.yml`、`.env`（**含 `APP_SECRET` 与数据库密钥！**）、`geodata`*（体积较大的 `xray-core` 二进制文件会被排除并在恢复时自动重新下载）*；
- `/etc/nginx/` — 所有虚拟主机配置、snippet 片段及自定义重定向；
- `/etc/fail2ban/{jail.d,filter.d,action.d}/`；
- `/etc/letsencrypt/` — 证书、私钥与 deploy-hook；
- `/var/www/decoy/` — 当前伪装站点文件；
- `/opt/easy-remna/config/` 与 `/opt/easy-remna/client-templates/`。

> **请妥善保管备份文件！** 未加密的归档包含 `APP_SECRET`、数据库密码、API Token、SSL 私钥及所有用户的 UUID。上传至云存储或 Telegram 时，**务必设置 `BACKUP_ENCRYPT_PASS` 开启加密**。

---

## 2. 创建与查看备份

```bash
# 在默认目录（/var/backups/easy-remna）创建完整备份
sudo easy-remna backup create

# 将备份创建到指定目录
sudo easy-remna backup create /mnt/backup

# 查看本地备份列表
sudo easy-remna backup list
```

---

## 3. 自动备份、AES-256 加密、Telegram 与 rclone

默认情况下，`easy-remna-backup.timer` **每天 `03:30`**（叠加最多 15 分钟随机延迟）运行，默认保留 **14 天**内的归档（`BACKUP_RETENTION_DAYS`）。

最便捷的方式是通过交互式重配完成设置：

```bash
sudo easy-remna reconfigure
# 选择模块：9（更新与备份）
```

### 配置 Telegram 机器人（推送备份 + 更新报告）

1. 在 Telegram 中私聊 **@BotFather** → 发送 `/newbot` → 复制 **`TG_BOT_TOKEN`**。
2. 打开创建好的机器人并点击 **Start**（或将其拉入私密频道/群组）。
3. 获取 **`TG_CHAT_ID`**（例如私聊 @userinfobot，或执行 `curl -s "https://api.telegram.org/bot<TOKEN>/getUpdates"`）。
4. 在 `easy-remna reconfigure` → 模块 `9` 中填入 Token 与 Chat ID，然后测试：
   ```bash
   sudo easy-remna backup create
   ```

> **Telegram Bot API 大小限制：** 小于 **48 MB** 的文件会直接以文档形式发送；若归档超出限制，机器人仅发送包含服务器文件路径的文本通知（此时请改用 **rclone**）。

### 通过 `rclone` 上传到云存储（S3 / Google Drive / B2 / Yandex Disk）

```bash
# 1. 安装 rclone 并创建 remote（例如命名为 's3bkp'）
sudo apt-get update && sudo apt-get install -y rclone
sudo rclone config

# 2. 验证连接权限
sudo rclone lsd s3bkp:

# 3. 在 easy-remna reconfigure（模块 9）中填写 RCLONE_REMOTE：
#    示例：s3bkp:my-bucket/remnawave
```

### 检查定时器状态

```bash
systemctl status easy-remna-backup.timer
systemctl list-timers 'easy-remna-*'
journalctl -u easy-remna-backup.service -n 50 --no-pager
```

---

## 4. 在本机恢复

```bash
# 查看可用备份
sudo easy-remna backup list

# 恢复未加密归档
sudo easy-remna backup restore /var/backups/easy-remna/easy-remna-example.com-20261208-033000.tar.gz

# 恢复 AES-256 加密的 .enc 归档（交互式输入密码，或通过 --password 传入）
sudo easy-remna backup restore /var/backups/easy-remna/easy-remna-example.com-20261208-033000.tar.gz.enc

# 恢复时不覆盖当前 SSL 证书
sudo easy-remna backup restore /path/to/backup.tar.gz --no-certs

# 非交互式恢复（适用于脚本）
sudo easy-remna backup restore /path/to/backup.tar.gz.enc --password "SECRET" --yes
```

脚本会展示 `manifest.json` 并请求确认，随后停止容器、解压文件、导入 PostgreSQL 转储（**完整保留原有 `APP_SECRET`！**），并重启 Nginx、Docker、`fail2ban` 与防火墙。

---

## 5. 完整迁移到新 VPS（保留原域名）

1. 在**旧服务器**上创建最新备份并传至新服务器：
   ```bash
   sudo easy-remna backup create
   scp /var/backups/easy-remna/easy-remna-*.tar.gz* root@<NEW_VPS_IP>:/root/
   ```
2. 在**新的**干净 VPS（Ubuntu 22.04/24.04 或 Debian 12+）上仅拉取 `easy-remna` CLI（不启动向导）：
   ```bash
   curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --update-only
   ```
3. 安装基础软件包（Docker、Nginx、fail2ban、UFW、Certbot）— 若尚未安装：
   ```bash
   sudo apt-get update && sudo apt-get install -y ca-certificates curl gnupg jq python3 openssl rsync ufw fail2ban certbot iptables-persistent sqlite3
   curl -fsSL https://get.docker.com | sudo sh
   sudo bash -c 'source /opt/easy-remna/lib/common.sh; source /opt/easy-remna/lib/nginx.sh; check_os; install_nginx_modern'
   ```
4. 执行恢复：
   ```bash
   sudo easy-remna backup restore /root/easy-remna-*.tar.gz*
   ```
5. 在 DNS 服务商处将域名的 **`A` 记录**（`example.com` 以及面板和订阅子域名）切换指向 **`<NEW_VPS_IP>`**。
6. 重新启用 systemd 定时器并运行健康检查：
   ```bash
   sudo easy-remna update --enable
   sudo easy-remna reconfigure   # 可选：模块 9（启用 backup timer）
   sudo easy-remna doctor
   ```
7. 验证无误后删除 `/root/` 下的备份归档（`rm -f /root/easy-remna-*.tar.gz*`）。**所有用户的订阅链接均保持不变！**

---

## 6. 迁移并更换域名（`--domain`）

1. 将**新域名的 DNS `A` 记录**（`newdomain.com` + 原有相同的中性面板/订阅子域名前缀，或 `*.newdomain.com`）指向服务器 IP。
2. 带 **`--domain`** 参数执行恢复：
   ```bash
   sudo easy-remna backup restore /root/easy-remna-old.com-....tar.gz.enc --domain newdomain.com --no-certs
   ```
   脚本会自动完成以下操作：
   - 将 `MAIN_DOMAIN`、`PANEL_DOMAIN`、`SUB_DOMAIN` 及 `/opt/remnawave/.env` 中的 `old.com` 替换为 `newdomain.com`；
   - 签发新的 Let's Encrypt ECDSA SAN 证书；
   - 按新域名重新生成伪装站点与 Nginx 配置。
3. **更换域名后的必做步骤：**
   - 重新生成 Xray 配置并刷新面板中的 Host（Hysteria2 证书路径已变为 `/etc/letsencrypt/live/newdomain.com/`！）：
     ```bash
     sudo easy-remna whitelist apply
     ```
   - 在 **Remnawave Panel → Hosts** 中确认直连 Host 的 `address`、`sni` 和 `host` 均已指向 `newdomain.com`（若使用 CDN，请同步将 CDN 控制台的 Origin 更新为 `newdomain.com`）。
   - 执行 `sudo easy-remna doctor` 检查。

---

## 7. 仅快速回滚 PostgreSQL 数据库（更新前快照）

每次自动更新前，`easy-remna` 都会在 `/var/backups/easy-remna/db-snapshots/` 保存一份压缩的数据库快照*（默认保留最近 10 份）*：

```bash
ls -lh /var/backups/easy-remna/db-snapshots/

# 恢复指定的数据库快照：
cd /opt/remnawave
PG_USER="$(grep '^POSTGRES_USER=' .env | cut -d= -f2- | tr -d '"')"
PG_DB="$(grep '^POSTGRES_DB=' .env | cut -d= -f2- | tr -d '"')"

docker compose stop remnawave
gunzip -c /var/backups/easy-remna/db-snapshots/remnawave-db-pre-update-YYYYMMDD-HHMMSS.sql.gz \
  | docker exec -i remnawave-db psql -U "$PG_USER" -d "$PG_DB"
docker compose start remnawave
```

---

## 8. 手动解密 `.enc` 归档文件

备份采用标准 OpenSSL 加密（`AES-256-CBC`、`PBKDF2`、`100 000` 次迭代）— 即使没有安装 `easy-remna`，也可以在任意 Linux / macOS 上直接解密：

```bash
openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 \
  -in easy-remna-example.com-20261208-033000.tar.gz.enc \
  -out restored.tar.gz

# 不解压查看归档内容
tar -tzf restored.tar.gz | head -n 40

# 仅提取可移植的用户 JSON 文件
tar -xzf restored.tar.gz ./users-export.json
```
