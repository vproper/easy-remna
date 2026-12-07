[🇷🇺 Русский](../MIGRATION.md) · [🇬🇧 English](../en/MIGRATION.md) · [🇮🇷 فارسی](../fa/MIGRATION.md) · **🇨🇳 简体中文** · [⬅ README](../../README.zh-CN.md)

# 分步指南：从 3X-UI、Marzban（及其他 Remnawave）迁移用户

`easy-remna` 内置迁移工具（[`tools/remna_migrate.py`](../../tools/remna_migrate.py)，无外部第三方依赖），可将用户安全迁移至 **Remnawave v3+ / v2.7+**，支持导出预览（`--to-json`）、试运行（`--dry-run`）、保留原有 UUID/密码以及冲突处理策略。

> **重要提示：** `easy-remna` 采用 **VLESS + XHTTP + TLS**（TCP 443）与 **Hysteria2**（UDP 443），**不使用 Reality**。迁移后旧的 `vless://...security=reality` 或 `vmess://` 链接将失效 — 用户需要使用**新的 Remnawave 订阅链接**（其 `vlessUuid`、密码、流量上限与到期时间均会自动保留）。

---

## 目录

1. [哪些数据会被迁移，哪些不会](#1-哪些数据会被迁移哪些不会)
2. [安全迁移通用流程](#2-安全迁移通用流程)
3. [从 3X-UI 迁移（SQLite `x-ui.db` 或 JSON）](#3-从-3x-ui-迁移sqlite-x-uidb-或-json)
4. [从 Marzban 迁移（Live API 或 JSON）](#4-从-marzban-迁移live-api-或-json)
5. [扩展：从另一台 Remnawave 面板迁移](#5-扩展从另一台-remnawave-面板迁移)
6. [通过交互式菜单 / 向导导入](#6-通过交互式菜单--向导导入)
7. [迁移参数与分组（Squad）选择](#7-迁移参数与分组squad选择)
8. [迁移后检查清单](#8-迁移后检查清单)
9. [故障排查与常见错误](#9-故障排查与常见错误)

---

## 1. 哪些数据会被迁移，哪些不会

### 字段映射对比

| Remnawave 字段 | 来自 **3X-UI**（`x-ui.db` / JSON） | 来自 **Marzban**（API / JSON） | 说明 |
|---|---|---|---|
| `username` | `email` *（回退：`id`）* | `username` | 清洗为 `[a-zA-Z0-9_-]`，长度 `3..36` 字符 |
| `status` | `enable`：`true → ACTIVE`，`false → DISABLED` | `active → ACTIVE`、`disabled → DISABLED`、`limited → LIMITED`、`expired → EXPIRED`、**`on_hold → DISABLED`** | Marzban 中待激活的 `on_hold` 会转为 `DISABLED` |
| `vlessUuid` | `id` *（若为有效 36 位 UUID）* | `proxies.vless.id` | 默认保留（可通过 `--regenerate-secrets` 重新生成） |
| `trojanPassword` | `password` | `proxies.trojan.password` | 默认保留 |
| `ssPassword` | — | `proxies.shadowsocks.password` | 默认保留 |
| `shortUuid` | `subId` | — | 保留 3X-UI 订阅 token（若未被占用） |
| `trafficLimitBytes` | `totalGB` *（在 3X-UI 数据库中以字节存储）* | `data_limit` *（字节）* | `0` = 不限流量 |
| `trafficLimitStrategy` | `NO_RESET` | `no_reset → NO_RESET`、`day → DAY`、`week → WEEK`、`month → MONTH`、**`year → NO_RESET`** | 按年重置策略会转换为 `NO_RESET` |
| `expireAt` | `expiryTime` *（Unix 毫秒/秒）* | `expire` *（Unix 秒）* | `0` / 为空 → `2099-12-31T23:59:59.000Z` |
| `telegramId` | `tgId` *（若为纯数字）* | — | 便于绑定 Telegram 机器人 |
| `hwidDeviceLimit` | `limitIp` *（若 `> 0`）* | — | 设备数量限制 |
| `description` | `migrated from 3x-ui (<remark>)` | `note` *（或 `migrated from Marzban`）* | 最长 500 字符 |

### **不会**自动迁移的数据（请提前知悉）

- **历史已用流量**（3X-UI 中的 `up + down`、Marzban 中的 `used_traffic`）— 仅迁移*流量上限*，新面板中的已用计数器从 `0` 开始。
- **3X-UI“首次连接后开始计时”**（负数 `expiryTime < 0`）— 会被转换为永久有效 `2099-12-31T23:59:59.000Z`。建议提前用 `--to-json` 检查此类用户。
- **VMess / Shadowsocks 协议与 Reality 密钥** — 用户将接入新的 Remnawave 入站（`VLESS + XHTTP + TLS`、`Hysteria2`，以及可选的 `Обход БС · CDN`）。
- **3X-UI 不同入站中的重复 `email`** — 仅保留首次出现的记录（在 Remnawave 中，单个用户会自动获得所属分组内所有入站的访问权限）。

---

## 2. 安全迁移通用流程

```mermaid
flowchart LR
    A["1. 导出旧数据 (x-ui.db / Marzban)"] --> B["2. 备份新库 (backup create)"]
    B --> C["3. 预览 JSON (--to-json)"]
    C --> D["4. 试运行 (--dry-run)"]
    D --> E["5. 正式导入 (--on-conflict skip)"]
    E --> F["6. 删除含 UUID 的临时文件"]
```

在运行 `easy-remna` 的新服务器上导入前，请务必先创建一次备份（以便需要时秒级回滚）：

```bash
sudo easy-remna backup create
```

---

## 3. 从 3X-UI 迁移（SQLite `x-ui.db` 或 JSON）

### 步骤 1. 从旧服务器获取 `x-ui.db`

#### 若 3X-UI 直接安装在宿主机（通常位于 `/etc/x-ui/x-ui.db`）

在**旧服务器**上创建一致的 SQLite 备份（即使 3X-UI 正在运行也安全，且会自动刷写 WAL 日志！）：

```bash
# 方式 1（推荐，使用 sqlite3）：
sqlite3 /etc/x-ui/x-ui.db ".backup '/tmp/x-ui-backup.db'"

# 方式 2（若未安装 sqlite3 — 短暂停止面板）：
systemctl stop x-ui && cp /etc/x-ui/x-ui.db /tmp/x-ui-backup.db && systemctl start x-ui
```

#### 若 3X-UI 运行在 Docker 中

```bash
# 查找容器名（通常为 3x-ui）
docker ps --format '{{.Names}}'
# 从容器内拷贝数据库
docker cp 3x-ui:/etc/x-ui/x-ui.db /tmp/x-ui-backup.db
# （或直接从宿主机挂载卷复制，常见路径：/opt/3x-ui/db/x-ui.db 或 ~/3x-ui/db/x-ui.db）
```

#### 将文件传输到新服务器（通过 `scp`）

在**旧服务器**（或本地电脑）上执行：

```bash
chmod 600 /tmp/x-ui-backup.db
scp /tmp/x-ui-backup.db root@<NEW_SERVER_IP>:/root/x-ui.db
```

> **通过 3X-UI 网页端导出：** 登录 3X-UI 面板 → **Settings → Export Database**（下载 `x-ui.db`），再上传至新服务器的 `/root/x-ui.db`。
>
> **通过 JSON 文件导入：** `from-3xui` 同样支持以下 JSON 格式：
> - 入站数组 `[{"remark": "...", "settings": "{...}"}]`；
> - 3X-UI API `/panel/api/inbounds/list` 响应（`{"obj": [...]}`）；
> - 对象 `{"inbounds": [...]}` 或 `{"clients": [...]}`；
> - 扁平用户列表 `[{"email": "alice", "id": "uuid", ...}]`。

---

### 步骤 2. 预览：转换为 JSON 并核对用户

在**新服务器**上执行：

```bash
chmod 600 /root/x-ui.db

# 仅执行格式转换（不会修改 Remnawave 面板！）
sudo easy-remna migrate from-3xui /root/x-ui.db --to-json /root/xui-preview.json

# 查看总人数及前几条记录
jq '{count, sample: .users[:3]}' /root/xui-preview.json
```

如有需要，可直接编辑 `/root/xui-preview.json`（例如修正负数 `expiryTime` 用户的 `expireAt` 或调整 `username`），修改后再使用 `easy-remna migrate import` 导入该 JSON。

---

### 步骤 3. 试运行（`--dry-run`）

```bash
sudo easy-remna migrate from-3xui /root/x-ui.db --dry-run
```

终端将逐行输出预演结果：
```text
[DRY-RUN] CREATE alice (limit=107374182400, expire=2027-03-01T00:00:00.000Z)
[DRY-RUN] CREATE bob (limit=0, expire=2099-12-31T23:59:59.000Z)
{"parsed": 2, "created": 2, "updated": 0, "skipped": 0, "failed": 0}
```

---

### 步骤 4. 正式导入 Remnawave

```bash
# 直接从 x-ui.db 导入（跳过同名已有用户，保留 UUID 与 subId）
sudo easy-remna migrate from-3xui /root/x-ui.db --on-conflict skip

# 或者，若您手动编辑过 /root/xui-preview.json：
sudo easy-remna migrate import /root/xui-preview.json --on-conflict skip
```

完成后会打印 JSON 报告：`{"parsed": 42, "created": 42, "updated": 0, "skipped": 0, "failed": 0}`。

---

## 4. 从 Marzban 迁移（Live API 或 JSON）

支持**两种方式**：直接连接运行中的 Marzban API，**或**通过 JSON 文件导入。

### 方式 A — 通过 Marzban API 直接迁移（最快）

适用于新服务器能够通过 HTTPS/HTTP 访问旧 Marzban 面板的场景：

```bash
# 1. 导出为 JSON 预览（不修改 Remnawave）
sudo easy-remna migrate from-marzban \
  --marzban-url "https://old-marzban.example.com:8000" \
  --marzban-user "admin" \
  --marzban-pass "YOUR_MARZBAN_PASSWORD" \
  --to-json /root/marzban-preview.json

# （若 Marzban 使用自签名 SSL 证书，请附加 --insecure）

# 2. 检查结果（留意 on_hold -> DISABLED 状态变更！）
jq '{count, sample: .users[:3]}' /root/marzban-preview.json

# 3. 试运行
sudo easy-remna migrate import /root/marzban-preview.json --dry-run

# 4. 正式导入
sudo easy-remna migrate import /root/marzban-preview.json --on-conflict skip
```

也可不生成中间文件直接导入（先带 `--dry-run`，确认无误后去掉）：

```bash
sudo easy-remna migrate from-marzban \
  --marzban-url "https://old-marzban.example.com:8000" \
  --marzban-user "admin" \
  --marzban-pass "YOUR_MARZBAN_PASSWORD" \
  --on-conflict skip \
  --dry-run
```

> **安全提示：** 执行包含 `--marzban-pass` 的命令后，请从 bash 历史记录中删除该行（`history -d $(history 1 | awk '{print $1}')`），或改用方式 B 通过 JSON 文件导出。

---

### 方式 B — 通过 JSON 文件迁移（适用于 Marzban 被防火墙隔离）

#### 1. 在**旧 Marzban 服务器**上导出用户

通过本地 API（默认端口 `8000`）：

```bash
# 获取 JWT Token（密码隐藏输入）
read -r -p "Marzban 管理员用户名: " MZB_USER
read -r -s -p "Marzban 管理员密码: " MZB_PASS; echo

MZB_TOKEN="$(curl -kfsS -X POST "http://127.0.0.1:8000/api/admin/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  --data-urlencode "username=${MZB_USER}" \
  --data-urlencode "password=${MZB_PASS}" \
  | jq -r '.access_token')"

# 将所有用户保存为 JSON
curl -kfsS "http://127.0.0.1:8000/api/users" \
  -H "Authorization: Bearer ${MZB_TOKEN}" \
  -o /tmp/marzban-users.json
chmod 600 /tmp/marzban-users.json

# 核对用户总数
jq '.users | length' /tmp/marzban-users.json
```

*（如果 Marzban 在 8000 或 443 端口监听 HTTPS，请将 `http://127.0.0.1:8000` 替换为 `https://127.0.0.1:8000` 或 `https://your-domain`。）*

#### 2. 将 JSON 拷贝到**新服务器**

```bash
scp /tmp/marzban-users.json root@<NEW_SERVER_IP>:/root/marzban-users.json
```

#### 3. 在**新服务器**上预演并导入

```bash
chmod 600 /root/marzban-users.json

# 试运行
sudo easy-remna migrate from-marzban /root/marzban-users.json --dry-run

# 正式导入（保留 VLESS UUID、Trojan 与 Shadowsocks 密码）
sudo easy-remna migrate from-marzban /root/marzban-users.json --on-conflict skip
```

---

## 5. 扩展：从另一台 Remnawave 面板迁移

### 方式 1 — API 直接同步（`sync`）

```bash
# 试运行
sudo easy-remna migrate sync \
  --source-url "https://old-panel.example.com" \
  --source-token "eyJ..." \
  --on-conflict skip \
  --dry-run

# 正式迁移
sudo easy-remna migrate sync \
  --source-url "https://old-panel.example.com" \
  --source-token "eyJ..." \
  --on-conflict skip
```

### 方式 2 — 通过 JSON / CSV 文件

```bash
# 在旧服务器上（JSON 用于完整迁移，CSV 用于报表/Excel）：
sudo easy-remna migrate export /root/remna-users.json
sudo easy-remna migrate export /root/remna-users.csv

# 在新服务器上：
sudo easy-remna migrate import /root/remna-users.json --on-conflict skip --dry-run
sudo easy-remna migrate import /root/remna-users.json --on-conflict skip
```

> 如需完整迁移**整个** Remnawave 面板（包括历史记录、节点、Host、配置与 SSL 证书），推荐使用 `easy-remna backup create` → `easy-remna backup restore <archive> [--domain newdomain.com]`（详见 [`docs/zh-CN/BACKUP-RESTORE.md`](BACKUP-RESTORE.md)）。

---

## 6. 通过交互式菜单 / 向导导入

如果不希望手动输入 CLI 命令：

- **首次安装时：** `sudo easy-remna wizard` → 模式 **2（详细）** → **第 9 步** → “安装完成后立即导入现有用户？” → 选择 `3x-ui` / `Marzban` / `Remnawave JSON` 并填写文件路径。
- **已安装服务器（增量重配）：** `sudo easy-remna reconfigure` → 模块 **`11`（导入用户）**。
- **完整管理菜单：** `sudo easy-remna` → 菜单 **`10`（用户迁移）** → `d`（3x-ui）/ `e`（Marzban）。

---

## 7. 迁移参数与分组（Squad）选择

所有命令（`import`、`sync`、`from-3xui`、`from-marzban`）均支持相同的通用参数：

| 参数 | 默认值 | 说明 |
|---|---|---|
| `--dry-run` | 关闭 | 仅展示将要创建/更新的用户，**不写入** Remnawave |
| `--to-json <file.json>` | — | *（仅 `from-3xui` 与 `from-marzban`）* 仅转换为 JSON 供人工核对/编辑 |
| `--on-conflict skip` | **是** | 跳过已存在的同名 `username` 用户 |
| `--on-conflict update` | — | 更新已有用户的状态、流量上限、`expireAt` 等字段 |
| `--on-conflict rename` | — | 以 `_2`、`_3` 等后缀创建副本 |
| `--squad-uuid <uuid>` | 第 1 个分组（`Default-Squad`） | 指定目标 Internal Squad（可**多次传入**！） |
| `--regenerate-secrets` | 关闭 | 为所有用户重新生成新的 `vlessUuid`、密码和 `shortUuid`，而非保留旧值 |
| `--insecure` | 关闭 | 忽略旧 Marzban / Remnawave 服务器的 SSL 证书校验错误 |

### 如何同时赋予迁移用户直连权限与 CDN 白名单绕过（`Whitelist-Bypass`）

从 `/etc/easy-remna/config.env` 查询分组 UUID：

```bash
grep -E '^(INTERNAL_SQUAD_UUID|WL_BS_SQUAD_UUID)=' /etc/easy-remna/config.env
```

导入时同时传入两个 `--squad-uuid`：

```bash
sudo easy-remna migrate from-3xui /root/x-ui.db \
  --squad-uuid "<INTERNAL_SQUAD_UUID>" \
  --squad-uuid "<WL_BS_SQUAD_UUID>" \
  --on-conflict skip
```

---

## 8. 迁移后检查清单

1. **在 Remnawave 面板中核对用户：** 使用 `/etc/easy-remna/credentials.txt` 中的登录链接进入面板 → **Users** — 确认用户总数、状态、`expireAt` 到期时间及分组（`Default-Squad`）绑定均准确无误。
2. **核查 `on_hold`（Marzban）与永久用户（3X-UI）：**
   - Marzban 的 `on_hold` 用户在迁移后状态为 `DISABLED` — 按需手动激活。
   - 3X-UI 中 `expiryTime` 为负（首次连接起算）的用户默认获得 `2099-12-31`。
3. **抽样测试 1–2 个用户的订阅：** 从面板复制新订阅链接并导入 **Happ / v2rayNG / v2rayN / Shadowrocket / Sing-box / Mihomo**，验证：
   - `DE XHTTP`（TCP 443）连通；
   - `DE Hysteria2`（UDP 443）连通；
   - `DE Обход БС · ...` 连通*（若启用了 CDN — 参见 [`docs/zh-CN/CDN-SETUP.md`](CDN-SETUP.md)）*；
   - 俄罗斯网站走 `DIRECT`，MAX（`max.ru`）被拦截。
4. **向用户分发新的订阅链接：**
   - 订阅地址：`https://<SUB_DOMAIN>/<SUB_PREFIX>/<shortUuid>` *（白名单环境下可使用 CDN 订阅镜像）*。
   - 短链接跳转（若已开启）：`https://<MAIN_DOMAIN>/<SUB_REDIRECT_PATH>/<shortUuid>`。
   - 如果在**同一域名**上迁移，可通过 `sudo easy-remna nginx redirect-add </old> <https://...> 302` 为旧路径设置跳转。
   - 从 **3X-UI** 迁移时，`subId` 已保留为 `shortUuid`，若您有机器人或群发工具，可轻松批量拼接新 URL（或通过 `sudo easy-remna migrate export /root/new-users.csv` 导出完整清单）。
5. **务必删除两台服务器上含密钥（UUID/密码）的临时导出文件！**

```bash
# 在新服务器上：
rm -f /root/x-ui.db /root/xui-preview.json /root/marzban-users.json /root/marzban-preview.json /root/remna-users.json /root/remna-users.csv

# 在旧服务器上：
rm -f /tmp/x-ui-backup.db /tmp/marzban-users.json
```

---

## 9. 故障排查与常见错误

| 问题 / 错误 | 原因 | 解决方法 |
|---|---|---|
| `sqlite3.OperationalError: database is locked` 或导出用户为空 | 面板运行时直接复制 `x-ui.db`，未刷写 WAL 日志（`x-ui.db-wal`） | 使用 `sqlite3 /etc/x-ui/x-ui.db ".backup '/tmp/x-ui-backup.db'"` 备份，或在 `cp` 前短暂停止 `x-ui`。 |
| 导入后 `failed > 0`，或 `vlessUuid` / `shortUuid` 发生变化 | `shortUuid`/`vlessUuid` 与现有用户冲突，或 `subId` 格式未通过严格校验 | 脚本会自动回退并使用新的 UUID/shortUuid 创建用户（检查 stderr 中的 `[ERR]`）。若存在大面积冲突，请附加 `--regenerate-secrets` 运行。 |
| 用户名中的西里尔字母 / 空格 / `@` / `.` 消失 | Remnawave 仅允许 `username` 使用 `[a-zA-Z0-9_-]`（3–36 字符） | 工具会自动将非法字符替换为 `_`（如 `ivan.petrov@mail` → `ivan_petrov_mail`）。请先通过 `--to-json` 预览映射结果。 |
| 从 3X-UI 迁入的用户数少于面板行数 | 同一个 `email` 出现在多个入站中（例如 VLESS + Hysteria） | 属于正常现象：相同 `email` 会自动合并为同一个 Remnawave 用户，并可访问其分组内的全部协议。 |
| Marzban 迁移结果 `0` 个用户或报 `HTTP 401` | 账号密码错误，或非 `sudo` 管理员 | 确认该 Marzban 账号为 sudo 管理员，且 URL 末尾不含 `/dashboard`（应为 `https://panel.example.com:8000`）。 |
| `from-marzban` 报 `SSL: CERTIFICATE_VERIFY_FAILED` | 使用自签名证书或通过 IP 访问 | 添加 `--insecure` 参数，或在旧服务器本地导出 JSON（方式 B）。 |
| Marzban 用户超过 1000 且 API 未返回全部 | 旧版 Marzban 或反向代理的分页限制/超时 | 使用显式参数 `curl ".../api/users?offset=0&limit=5000"` 导出后作为 JSON 文件导入。 |
| 导入后所有用户均显示 `0 GB used` | 历史已用流量不参与迁移 | 属于预期行为；仅迁移 `trafficLimitBytes` 流量上限与 `expireAt` 到期时间。 |
| 部分从 3X-UI 迁入的用户订阅内无节点 | 未绑定 Internal Squad 或节点为空 | 在面板中确认用户已勾选 `Default-Squad`，并执行 `sudo easy-remna whitelist sub-preview` 检查。 |
