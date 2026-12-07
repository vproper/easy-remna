[🇷🇺 Русский](../OPERATIONS.md) · [🇬🇧 English](../en/OPERATIONS.md) · [🇮🇷 فارسی](../fa/OPERATIONS.md) · **🇨🇳 简体中文** · [⬅ README](../../README.zh-CN.md)

# 日常运维、DNS/SSL、安全防护与故障排查

本手册涵盖 `easy-remna` 的日常运维操作：DNS 与 Let's Encrypt 证书准备（含 Cloudflare DNS-01）、面板登录与密钥轮换、防火墙、`fail2ban`、伪装站点管理、自动更新、自定义分流规则以及常见故障排查。

---

## 目录

1. [准备 DNS 与 SSL（HTTP-01 / Cloudflare DNS-01）](#1-准备-dns-与-sslhttp-01--cloudflare-dns-01)
2. [面板登录（`cookie-gate`）与密钥轮换](#2-面板登录cookie-gate与密钥轮换)
3. [Nginx 重定向](#3-nginx-重定向)
4. [防火墙（UFW + `DOCKER-USER`）与修改 SSH 端口](#4-防火墙ufw--docker-user与修改-ssh-端口)
5. [管理 `fail2ban`（`404 → 429 → 503`）](#5-管理-fail2ban404--429--503)
6. [伪装站点（16 套主题 + `procedural`）](#6-伪装站点16-套主题--procedural)
7. [更新与 `Xray-core` 回滚](#7-更新与-xray-core-回滚)
8. [自定义分流域名（`routing-lists.json`）](#8-自定义分流域名routing-listsjson)
9. [全面诊断与故障排查](#9-全面诊断与故障排查)
10. [卸载 `easy-remna`](#10-卸载-easy-remna)

---

## 1. 准备 DNS 与 SSL（HTTP-01 / Cloudflare DNS-01）

> **请勿为境外服务器使用 `.ru` / `.su` / `.рф` 域名** — 这些后缀在客户端会命中 `DIRECT`、在服务端会命中 `BLOCK` 规则*（俄罗斯入口中转桥 `--role entry` 除外）*。

### 方案 A — 独立随机子域名 *（推荐）*

默认情况下，向导会生成不含 `panel`/`sub`/`vpn` 字样的中性子域名（例如 `edge-a7k2m9p4.example.com` 和 `media-x9q3b1n8.example.com`，在 Let's Encrypt 公开的 CT 日志中更加隐蔽）。

- **最省事的方式：** 提前在 DNS 服务商添加 **2 条记录**（**关闭**代理/橙色云朵，保持“DNS only”）：
  ```text
  A   @    ->  <SERVER_IP>
  A   *    ->  <SERVER_IP>
  ```
- **或精确添加：** 向导会展示随机生成的子域名并暂停等待您添加 `A` 记录（启动 Certbot 前会自动校验 DNS 解析）。

### 方案 B — 单域名模式（`SINGLE_DOMAIN_MODE="true"`）

只需 **1 条** `A @ -> <SERVER_IP>` 记录。面板隐藏在 `MAIN_DOMAIN` 的 `cookie-gate` 之后，订阅则位于 12 位随机路径 `https://example.com/<SUB_PREFIX>/<shortUuid>`。

### 方案 C — Cloudflare DNS-01（`SSL_METHOD="dns-cloudflare"`）

无需开放 HTTP-01 验证即可签发证书：
1. 登录 Cloudflare → **My Profile → API Tokens → Create Token**。
2. 选择 **Edit zone DNS** 模板：
   - Permissions：`Zone` → `DNS` → `Edit`
   - Zone Resources：`Include` → `Specific zone` → `example.com`
3. 复制 Token 并在向导（`第 3 步 → 2`）中粘贴。Token 将保存于 `/etc/easy-remna/cloudflare.ini`（`chmod 600`）。

### SSL 管理命令

```bash
sudo easy-remna ssl status             # 查看 SAN 证书（ECDSA P-256）有效期与域名
sudo easy-remna ssl renew --dry-run    # 安全测试自动续期
sudo easy-remna ssl issue              # 签发 / 扩展 SAN 证书
```

每次续期成功后会自动触发 deploy-hook `/etc/letsencrypt/renewal-hooks/deploy/easy-remna-reload.sh` — 重载 **Nginx**（`reload`）并重启 **`remnanode`**（确保 Hysteria2 加载新私钥与证书）。

---

## 2. 面板登录（`cookie-gate`）与密钥轮换

所有访问凭据均存放在 **`/etc/easy-remna/credentials.txt`**（`chmod 600`）：

```bash
sudo cat /etc/easy-remna/credentials.txt
```

- 在**未携带**密钥链接的情况下直接访问面板域名，Nginx 仅返回普通的**伪装站点**（面板对扫描器完全不可见）。
- 登录时请打开凭据文件中的登录链接（`https://<panel>/auth/login?<param>=<secret>`）或短链接跳转（`https://<main>/<random>`）— 浏览器将获得有效期 30 天的 `HttpOnly; Secure; SameSite=Lax` Cookie。
- 若要在当前浏览器中重新“隐藏”面板，访问 `cookie-gate` 登出/重置链接（`https://<panel>/<logout-random>`）即可。
- 携带 `Authorization: Bearer <REMNA_API_TOKEN>` 请求头的 API 调用（机器人、脚本、`migrate`）**无需** Cookie 即可正常工作。

### 密钥轮换（若面板入口链接意外泄露）

```bash
sudo easy-remna rotate-secrets
```

该命令会立即重新生成 `PANEL_COOKIE_NAME`、`PANEL_SECRET_PARAM`、`PANEL_SECRET_KEY`、`PANEL_REDIRECT_PATH`、`PANEL_LOGOUT_PATH` 和 `SUB_REDIRECT_PATH`，重载 Nginx 并更新 `credentials.txt`。**现有用户订阅链接（`SUB_DOMAIN/SUB_PREFIX`）完全不受影响！**

---

## 3. Nginx 重定向

便于为面板、使用说明、Telegram 机器人配置短链接，或在迁移后重定向旧 URL：

```bash
sudo easy-remna nginx redirect-add /bot https://t.me/my_vpn_bot 302
sudo easy-remna nginx redirect-add /old-sub https://new-sub.example.com/ 301
sudo easy-remna nginx redirect-list
sudo easy-remna nginx redirect-del /bot
sudo easy-remna nginx reload
```

如果 `nginx -t` 检测到语法错误，规则会自动回滚。

---

## 4. 防火墙（UFW + `DOCKER-USER`）与修改 SSH 端口

公网**严格仅开放 4 条规则：**
- **`<SSH_PORT>/tcp`**（默认 `22/tcp`）
- **`80/tcp`**（ACME HTTP-01 验证 + 301 → HTTPS）
- **`443/tcp`**（Nginx HTTPS + VLESS XHTTP）
- **`443/udp`**（Hysteria2 + HTTP/3 伪装站点）

所有 Docker 端口（`3000`、`3001`、`3010`、`6767`）均绑定到 `127.0.0.1`，并通过 systemd 服务 `easy-remna-docker-fw.service` 限制 `DOCKER-USER` 链，防止 Docker 绕过 UFW。

### 安全修改 SSH 端口步骤

1. 先修改 `/etc/ssh/sshd_config` 中的 `Port`，临时放行新端口（`sudo ufw allow 22222/tcp`）并重启 `sshd`。
2. **不要关闭当前终端！另开一个终端窗口验证新端口 SSH 登录正常。**
3. 确认无误后重新应用防火墙：`easy-remna` 会通过 `sshd -T` 自动检测实际生效端口并关闭旧的 `22/tcp`：
   ```bash
   sudo easy-remna firewall apply
   sudo easy-remna firewall status
   ```

### 仅对远程面板 IP 放行 `NODE_PORT`

```bash
sudo easy-remna firewall allow-panel 203.0.113.50
```

---

## 5. 管理 `fail2ban`（`404 → 429 → 503`）

`easy-remna-drop` 会同时在 **TCP 与 UDP** 上封禁攻击者（兼顾防护 HTTPS/XHTTP 与 Hysteria2/QUIC）。封禁时长按指数递增（`×2`，最高 `14d`）。

```bash
# 查看全部 7 个 jail 的状态（sshd、404、429、503、chain、probe、recidive）
sudo easy-remna fail2ban status

# 解封自己的 IP
sudo easy-remna fail2ban unban 203.0.113.10

# 将家庭/办公室 IP 或 Entry 中转桥 IP 永久加入白名单
sudo easy-remna fail2ban whitelist 203.0.113.10

# 交互式调整 404/429/503 阈值
sudo easy-remna reconfigure   # 模块 8
```

> **不小心把自己的 SSH IP 封了？** 通过服务商后台的网页控制台（VNC / Serial）登录服务器，然后执行：
> `fail2ban-client unban <YOUR_IP>` 和 `easy-remna fail2ban whitelist <YOUR_IP>`。

---

## 6. 伪装站点（16 套主题 + `procedural`）

每套站点包含 6 个页面 + `404`/`429`/`503` + `robots.txt`/`sitemap.xml`/`favicon.svg`/`manifest.json`，**0 个外链/外部 CDN**，同时通过 **HTTPS (TCP 443)** 和 **HTTP/3 (UDP 443)** 免认证提供访问。

```bash
easy-remna decoy list                       # 列出 16 套预置主题 + procedural
sudo easy-remna decoy switch baltic-bike en # 切换预置主题（en / ru）
sudo easy-remna decoy switch random ru      # 从 16 套中随机抽取
sudo easy-remna decoy switch procedural en  # 启用唯一程序化站点（品牌、配色、SVG、文案）
sudo easy-remna decoy reroll en             # 生成全新的唯一站点（刷新 DECOY_SEED）
```

---

## 7. 更新与 `Xray-core` 回滚

定时器 `easy-remna-autoupdate.timer` 每天 `04:15`（叠加最多 30 分钟随机延迟）执行：
1. 生成快速**更新前数据库快照**（`/var/backups/easy-remna/db-snapshots/`）。
2. 拉取更新 `remnawave/backend`、`remnawave/subscription-page`、`remnawave/node` Docker 镜像。
3. 下载最新版 **`XTLS/Xray-core`** 并执行 **SHA256 (`.dgst`)** 校验；若 `remnanode` 启动失败，会**自动回滚**到旧版二进制文件并发送 Telegram 告警！
4. 更新 `ru-geoip.dat` / `ru-geosite.dat`（`runetfreedom`）。
5. 若已启用 CDN，自动刷新所有活跃 CDN 的可信 IP 网段。

```bash
sudo easy-remna update --run-now     # 立即执行完整更新流程
sudo easy-remna update --xray-only   # 仅更新 Xray-core
sudo easy-remna update --geo-only    # 仅更新 RU geodata
sudo easy-remna update --enable      # 启用 systemd 定时器
sudo easy-remna update --disable     # 停用 systemd 定时器

# 从 GitHub 仅更新 easy-remna 脚本自身（不重置配置与 client-templates！）
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --update-only
```

---

## 8. 自定义分流域名（`routing-lists.json`）

所有域名规则均位于 `/opt/easy-remna/config/routing-lists.json`：
- `max_block.domain_suffix` / `domain_full` / `ip_cidr` — 强制拦截（服务端与客户端均为第 1 条规则）；
- `ru_services.extra_domain_suffix` — 追加域名（服务端 `BLOCK`，客户端 `DIRECT`）。

编辑后应用变更：

```bash
# 1. 校验 JSON 语法
python3 -m json.tool /opt/easy-remna/config/routing-lists.json >/dev/null

# 2. 重新生成 Xray 配置（含 'xray run -test' 校验）并更新面板中的客户端模板
sudo easy-remna whitelist apply
# （如果服务器配置了级联，请额外执行：sudo easy-remna cascade apply）
```

---

## 9. 全面诊断与故障排查

### 基础排查命令

```bash
sudo easy-remna status               # 查看 Docker 容器与所有 systemd 定时器
sudo easy-remna doctor               # 自动检查 Nginx、SSL、HTTPS、HTTP/3、无 Reality、MAX #1、端口
sudo nginx -t                        # 校验 Nginx 配置语法
ss -tulnp | grep -E ':(22|80|443) '  # 查看公网端口监听进程
docker ps -a                         # 查看容器状态
docker logs --tail 50 remnawave      # 查看面板日志
docker logs --tail 50 remnanode      # 查看 Xray-core 节点日志
tail -n 50 /var/log/easy-remna.log   # 查看安装器日志
```

### 常见问题

| 现象 | 原因 | 解决方法 |
|---|---|---|
| Certbot 无法签发证书（`Connection refused` / `NXDOMAIN`） | `A` 记录尚未生效、开启了 Cloudflare“橙色云朵”代理，或 `80` 端口被 Apache/Caddy 占用 | 运行 `dig +short example.com` 检查解析。HTTP-01 验证期间关闭 Cloudflare 代理（或改用 `dns-cloudflare`）。释放 `80` 端口：`ss -tlnp \| grep :80`。 |
| 访问面板域名显示伪装站点而非登录页 | 浏览器缺少 `cookie-gate` Cookie | 打开 `sudo cat /etc/easy-remna/credentials.txt` 中的完整登录链接（带 `?k...=...`）。 |
| 面板域名报 `502 Bad Gateway` | `remnawave` 容器仍在启动中，或数据库异常 | 等待 30 秒，再检查 `docker ps` 与 `docker logs --tail 50 remnawave`。 |
| `remnanode` 无法启动 / 状态 `Restarting` | `SECRET_KEY` 错误、缺少 `/etc/letsencrypt/live/<domain>/` 或 UDP `443` 被占用 | 查看 `docker logs --tail 50 remnanode`。确认 `ss -ulnp \| grep :443` 未被 Nginx 占用（启用 Hy2 时 UDP 443 必须由 `xray` 监听）。 |
| HTTPS 正常但 HTTP/3 无响应 | 启用了 `WL_HY2_SALAMANDER=true`，或运营商拦截 UDP 443 | 检查 `sudo easy-remna whitelist status`。恢复 HTTP/3 伪装站点请使用 `--no-salamander`。 |
| 订阅页缺少样式 / 报错 | Nginx 与 `remnawave-subscription-page` 的 `SUB_PREFIX` 不一致 | 重新应用配置：`sudo easy-remna reconfigure` → 模块 `1`（或 `sudo easy-remna nginx reload`）。 |
| 手动 `docker compose up` 后日志提示 `xhttp.sock` 为空 | 改动后 `/dev/shm/remnawave` 目录丢失 | 执行 `sudo systemd-tmpfiles --create /etc/tmpfiles.d/easy-remna.conf && sudo docker restart remnanode`。 |
| 需要配置 CDN 白名单绕过 / 迁移用户 | — | 请参阅 [`docs/zh-CN/CDN-SETUP.md`](CDN-SETUP.md) 与 [`docs/zh-CN/MIGRATION.md`](MIGRATION.md)。 |

---

## 10. 卸载 `easy-remna`

```bash
sudo easy-remna uninstall
```

脚本会要求确认，并在卸载前提示是否创建最后一次备份。该操作会移除容器、Nginx 配置、`fail2ban` 规则与 `easy-remna` 定时器；**`/etc/letsencrypt` 中的证书与 `/var/backups/easy-remna` 中的备份会安全保留**。
