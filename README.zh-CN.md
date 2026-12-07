<p align="center">
  <a href="README.md">🇷🇺 Русский</a> ·
  <a href="README.en.md">🇬🇧 English</a> ·
  <a href="README.fa.md">🇮🇷 فارسی</a> ·
  <strong>🇨🇳 简体中文</strong>
</p>

<p align="center">
  <img src="docs/images/zh-CN/banner.svg" alt="easy-remna — Remnawave v3+ 自动安装器" width="100%">
</p>

# easy-remna

<table>
  <tr>
    <td width="136" align="center">
      <img src="docs/images/zh-CN/mascot.svg" alt="Remmy — easy-remna 吉祥物猫咪，443 端口守护猫" width="124">
    </td>
    <td>
      适用于 <strong>Ubuntu 22.04+/24.04+</strong> 和 <strong>Debian 12+</strong> 的 <strong>Remnawave</strong> 自动安装器与 CLI 管理工具（支持最新官方 v3+，向下兼容 v2.7+）。<br><br>
      <em>来认识一下 <strong>Remmy</strong> — 我们的吉祥物猫咪与 <code>443</code> 端口守护猫：它看守着 XHTTP + Hysteria2，乔装成 16 套 HTTP/3 伪装站点，用 <code>fail2ban</code> 赶走扫描器，并在一切稳定运行时在备用 failover 节点上打盹。</em>
    </td>
  </tr>
</table>

> **前置要求：** 一台干净的（或已部署 Remnawave 的）具备 `root` 权限的 VPS、自有域名（除作为俄罗斯入口中转桥外，建议不要使用 `.ru`/`.su`/`.рф` 域名），以及在服务商防火墙放行端口 `22/TCP`、`80/TCP`、`443/TCP`、`443/UDP`。内置 Python 工具仅依赖标准库（`0` pip 第三方依赖）。

## 使用指南与文档

| 文档 | 内容简介 |
|---|---|
| **[`docs/zh-CN/CLIENTS.md`](docs/zh-CN/CLIENTS.md)** | 客户端接入指南（**Happ、v2rayNG、v2rayN、Karing、Sing-box、Mihomo/FlClash**）、常规节点 vs 白名单绕过节点选择、分流验证及可直接转发的 Telegram 用户说明模板 |
| **[`docs/zh-CN/CDN-SETUP.md`](docs/zh-CN/CDN-SETUP.md)** | **单台境外 VPS** 绕过运营商“白名单”方案（作为订阅中的独立节点）— **VK Cloud、Yandex、EdgeCenter、Selectel、Gcore、Cloudflare、Fastly、AWS CloudFront、custom** 分步配置与故障排查 |
| **[`docs/zh-CN/CASCADE.md`](docs/zh-CN/CASCADE.md)** | **`Entry → [Mid] → Exit`** 级联中转、俄罗斯入口桥接（`ru-bridge`）、`er-exit://` 配对令牌、多跳中转（`--via`）、负载均衡 / 自动故障转移（`leastPing` / `leastLoad`）及远程节点管理 |
| **[`docs/zh-CN/MIGRATION.md`](docs/zh-CN/MIGRATION.md)** | 从 **3X-UI**（`x-ui.db` / JSON）、**Marzban**（实时 API / JSON）及其他 **Remnawave** 面板迁移用户（`--to-json`、`--dry-run`、冲突策略、分组分配、字段映射） |
| **[`docs/zh-CN/BACKUP-RESTORE.md`](docs/zh-CN/BACKUP-RESTORE.md)** | 自动备份、**AES-256-CBC** 加密、推送到 **Telegram**、**rclone**（S3 / Google Drive / Yandex Disk）、迁移到新 VPS、更换域名（`--domain`）及更新前数据库快照回滚 |
| **[`docs/zh-CN/OPERATIONS.md`](docs/zh-CN/OPERATIONS.md)** | DNS 与 SSL（HTTP-01 / Cloudflare DNS-01）、`cookie-gate`、密钥轮换、UFW + `DOCKER-USER`、修改 SSH 端口、`fail2ban`、伪装站点、含 `Xray-core` 自动回滚的更新、自定义分流与故障排查 |

## 一键启动

```bash
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash
```

*（或使用 `wget`：`wget -qO- https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash`）*

- 在**全新服务器**上会自动启动分步交互式向导（“一次回答，全程自动完成”）。
- 在**已安装服务器**上会自动进入交互式增量重配，并展示“变更前 → 变更后”的 diff 对比。
- `install.sh` 会自动将最新文件拉取至 `/opt/easy-remna`，注册全局命令 `easy-remna`，并正确关联 `/dev/tty` 以支持交互式输入。

### CLI 界面语言切换（俄语 / 英语）

`easy-remna` 命令行工具内置**俄语（`ru`）**和**英语（`en`）**双语界面，支持以下 4 种方式选择或切换：

1. **首次运行交互式选择：** 初次执行向导时会自动提示选择 CLI 语言（`en` / `ru`）。
2. **命令行参数：** 任意命令附加 `--lang en` 或 `--lang ru`（例如 `sudo easy-remna --lang en wizard`）。
3. **环境变量：** 设置 `EASY_REMNA_LANG=en`（或 `ru`），适合一键安装与自动化脚本。
4. **永久切换命令：** 运行 `sudo easy-remna lang en` 或 `sudo easy-remna lang ru`。

其他 `curl` 启动方式：

```bash
# 以英文 CLI 界面启动一键安装
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo EASY_REMNA_LANG=en bash

# 直接进入交互式重配
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- reconfigure

# 使用命令行参数指定语言
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --lang en wizard

# 基于已有 .env 文件全自动无人值守安装
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- install --non-interactive --config ./my.env

# 仅更新 easy-remna 脚本本身，不启动向导
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --update-only

# 安装指定分支或标签
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo EASY_REMNA_REF=main bash
```

### 手动通过 `git clone` 启动

```bash
git clone https://github.com/vproper/easy-remna.git
cd easy-remna
chmod +x easy-remna.sh
sudo ./easy-remna.sh
```

## 核心功能

1. **Remnawave + XHTTP + Hysteria2（不使用 Reality）**
   - 自动下载官方 `docker-compose-prod.yml` 和 `.env.sample`（`remnawave/backend`、PostgreSQL 18、Valkey、`remnawave/subscription-page`、`remnawave/node`）。
   - 通过 REST API 自动注册超级管理员、签发 API Token、创建 Config Profile、Node、Hosts、Internal Squad 并上传客户端模板。
   - **完全不使用 Reality** — 仅采用 **VLESS + XHTTP + TLS**（位于 Nginx 后的 TCP 443）和 Xray-core 原生 **Hysteria2**（UDP 443）。
   - **俄罗斯服务与 MAX 分流规则**：
     - **服务端：** 拦截 **MAX**（`max.ru`、`oneme.ru`、`calls.okcdn.ru` 等），并按**域名**（`.ru`、`.su`、`.рф`、`geosite:category-ru`、`geosite:category-gov-ru`、`ru-available-only-inside`、`vk.com`、`yandex.com` 等）与 **GeoIP**（`geoip:ru`、`runetfreedom`）拦截俄罗斯本地服务。
     - **客户端**（`XRAY_JSON`、`SINGBOX` 1.12+ 含 `rule_set`/`action: reject`、`MIHOMO` YAML 及 `happ://routing/onadd/...` 深度链接）：**MAX → BLOCK**（第 1 条最高优先级规则 + DNS 黑洞），**俄罗斯（域名 + GeoIP）→ DIRECT**，其余流量 → **PROXY**。
2. **Nginx + HTTPS & HTTP/3 免认证伪装站点 + 全量随机化**
   - 支持独立的**中性随机子域名**（例如 `edge-a7k2m9p4.example.com`、`cdn-4c8d1e2b.example.com` — 在 Certificate Transparency 日志中不暴露 `panel`/`sub` 字样），同时也支持单域名模式。
   - 自动随机化以下所有敏感项：管理员用户名（14 位）与密码（28 位）、PostgreSQL 用户名/数据库名/密码、监控指标凭据、全部加密密钥、`cookie-gate` 的 Cookie 名与查询参数、面板/订阅/登出跳转路径、订阅前缀、XHTTP 路径、`remnanode` 端口（`18000–58999`）、API Token 名称以及伪装站点主题（`random`）。
   - 默认启用 `gzip`（Remnawave v3 的 `remnawave/subscription-page` 必需）。
   - **16 套多页面伪装站点 + 程序化生成（`procedural`）**（6 个页面 + `privacy.html` + `404/429/503.html`、`sitemap.xml`、`robots.txt`，0 个外部 CDN 依赖，支持 `en` 和 `ru` 双语）。
   - 拒绝直接通过裸 IP 发起的 TLS 握手（`ssl_reject_handshake on`）。
   - 一条命令即可轮换 `cookie-gate` 和跳转路径且不影响现有订阅：`sudo easy-remna rotate-secrets`。
3. **fail2ban：`404 → 429 → 503` 递进封禁机制**
   - Nginx 限制请求速率（`429`）、并发连接数（`503`），并将重复 `404` 升级为 `503`。
   - 内置 `easy-remna-404`、`easy-remna-429`、`easy-remna-503`、`easy-remna-chain`、`easy-remna-probe`、`easy-remna-recidive`（7 天）及 `sshd` 规则，自定义 action 同时封禁 **TCP 与 UDP**。
4. **严格防火墙策略**
   - UFW 默认关闭所有入站端口，仅放行 **22/TCP**（或当前实际的 sshd 端口）、**80/TCP**、**443/TCP** 和 **443/UDP**。
   - 面板/数据库/订阅页的所有 Docker 端口均严格绑定至 `127.0.0.1`，并通过常驻 systemd 服务 `easy-remna-docker-fw` 锁死 `DOCKER-USER` 链，防止 Docker 绕过 UFW。
   - 开启 BBR + FQ 并调大 UDP 缓冲区，优化 QUIC/Hysteria2 传输。
5. **Let's Encrypt 证书与自动续期**
   - Certbot（ECDSA P-256）、单一 SAN 多域名证书，支持 HTTP-01（自动切换 webroot）或 DNS-01（Cloudflare）。
   - `certbot.timer` + deploy-hook 自动重载 Nginx 并重启 `remnanode`（确保 Hysteria2 加载新证书）。
6. **面板与 Xray-core 自动更新**
   - 每日运行的 `easy-remna-autoupdate.timer` 会在更新前自动导出数据库快照：升级 Docker 镜像、拉取最新 `XTLS/Xray-core`（含 **SHA256** 校验，启动失败时**自动回滚**）并更新 `runetfreedom/russia-v2ray-rules-dat`。
7. **备份、恢复与用户迁移**
   - 完整备份（`pg_dump`、`.env`、compose、Nginx、fail2ban、`/etc/letsencrypt`、伪装站点、用户 JSON 导出），支持可选 **AES-256-CBC (PBKDF2)** 加密、自动轮转及推送至 Telegram / `rclone`。
   - 支持本机或新服务器一键恢复（可通过 `--domain` 更换域名）。
   - 用户迁移：支持 `Remnawave ↔ Remnawave`（JSON/CSV 及实时 API 同步），以及从 **3x-ui**（`x-ui.db` / JSON）和 **Marzban**（JSON / API）导入。
8. **级联中转（Bridge / Relay / Multi-Hop）**
   - 支持 `Client → Entry → [Mid] → Exit → Internet`，节点间通过 **VLESS+XHTTP+TLS (443/tcp)** 或 **Hysteria2 (443/udp)** 互联（不使用 Reality）。
   - 自动创建 Remnawave 服务用户（面板同步 `clients` 时不会被清除）。
   - 支持多台 Exit 出口服务器及自动故障转移（`leastPing` / `leastLoad` / `random` / `roundRobin`）。
9. **绕过“白名单”（БС）与严格 DPI/TSPU（可选，不使用 Reality）**
   - **客观限制说明：** 若移动运营商在 L3/L4 层拦截所有境外 IP，仅靠*单台*境外 VPS 上的任何参数调整都无法突破 IP 过滤 — 此时必须在允许访问的俄罗斯云厂商部署入口中转桥（`entry → exit` 级联），或前置可访问的 CDN/反向代理。
   - `easy-remna whitelist check` — 自动检测服务器所属国家及 ASN/运营商，推荐最适合的模式：
     - `anti-dpi` — 启用 XHTTP `xPaddingBytes`、`scMaxEachPostBytes` 分片、客户端 `xmux` 连接轮换（对抗 16–20 KB TCP 断流/卡死）以及 TLS ClientHello `fragment`。
     - `cdn` — 新增**第二个随机 XHTTP `packet-up` 路径**（无缓冲 HTTP/1.1 `proxy_pass`，兼容任意 CDN/WAF），自动拉取 Cloudflare / 自定义代理的 CIDR 写入 Nginx `set_real_ip_from` **和** `fail2ban ignoreip`（防止误封 CDN 节点），在面板中创建备用 `XHTTP-CDN` Host，并支持可选的 split `downloadSettings`。
     - `ru-bridge` — 俄罗斯入口中转桥预设（Yandex/VK/Selectel 等）：`packet-up` + `anti-dpi` + `中转桥 → Exit` TCP 段启用 `FRAGMENT-OUT` + 永久拦截云厂商 metadata IP（`169.254.0.0/16`、`100.64.0.0/10`、`fd00:ec2::254/128`）。
     - `--salamander`（默认关闭）— 可选的 Hysteria2 UDP 混淆（`finalmask.udp`）；**注意：** 开启后浏览器将无法在 UDP 443 上看到 HTTP/3 伪装站点（TCP HTTPS 伪装站点不受影响）。

## 443 端口分流架构

<p align="center">
  <img src="docs/images/zh-CN/architecture.svg" alt="443 TCP/UDP 端口分流与级联架构" width="100%">
</p>

> 如果关闭 Hysteria2（或服务器角色为 `panel`），Nginx 会自动启用原生的 `listen 443 quic reuseport; http3 on;`。

## MAX 与俄罗斯流量分流

<p align="center">
  <img src="docs/images/zh-CN/routing.svg" alt="MAX 与俄罗斯服务分流规则" width="100%">
</p>

## 快速开始

<p align="center">
  <img src="docs/images/zh-CN/wizard-preview.svg" alt="交互式向导 wizard 与增量重配 reconfigure" width="100%">
</p>

### 交互式向导（“一次回答，全程自动完成”）

```bash
chmod +x easy-remna.sh
sudo ./easy-remna.sh
# 或显式指定（可附加 --lang en|ru）：
sudo ./easy-remna.sh wizard
```

- 在**全新服务器**上自动启动分步向导：
  - **快速模式**（4–5 个问题，所有凭据、子域名、Cookie、路径与伪装站点自动随机生成）。
  - **详细模式**（9 个步骤：角色、域名、SSL、面板、传输协议、白名单绕过、`er-exit://...` 级联、伪装站点、SSH IP 白名单、AES-256 备份、Telegram、自动导入用户）。
- 在**已安装服务器**上运行 `sudo ./easy-remna.sh`（或 `sudo easy-remna reconfigure`）时，会展示当前配置并直接提供**交互式增量重配**：只需勾选要修改的模块（`1–11`，例如 `5 7 9`），仅回答对应问题，查看“变更前 → 变更后”的 diff 以及受影响的服务列表，随后脚本自动**仅更新相关模块**（数据库、用户及未修改的密钥均完整保留）。同时支持平滑接管尚未生成 `config.env` 的现有 Remnawave 实例。
- 所有问题均在**执行前**一次性询问完毕：正式安装前会显示汇总清单，支持返回修改任意步骤（`1–9`）、检查 DNS A 记录，或将答案保存为 `.env`（`s`）。
- 确认后全程**无人值守自动执行**（带 `[k/N]` 进度条、计时器、自动 `doctor` 体检、最终凭据卡片及 Telegram 通知）。
- 也可提前生成 `.env`（甚至在本地无需 `root` 权限）：

```bash
./easy-remna.sh wizard --save-only ./my.env
```

### 通过配置文件全自动安装

参考模板文件：[examples/config.example.env](examples/config.example.env)。

```bash
cp examples/config.example.env my.env
nano my.env
sudo ./easy-remna.sh install --non-interactive --config ./my.env
```

安装完成后可直接使用全局命令 `easy-remna`，所有访问凭据保存在 `/etc/easy-remna/credentials.txt`（`chmod 600`）。

## 16 套多页面伪装站点

<p align="center">
  <img src="docs/images/zh-CN/decoys-gallery.svg" alt="16 套多页面伪装站点画廊" width="100%">
</p>

| # | ID | 名称 | 主题风格与交互功能 |
|---:|---|---|---|
| 1 | `nordic-arch` | Nordic Frame | 建筑设计事务所，浅色杂志风排版，项目筛选器 |
| 2 | `alpine-roast` | Alpine Roast | 精品咖啡烘焙工坊，手冲水粉比计算器 |
| 3 | `veloce-studio` | Veloce Studio | 深色品牌与动效设计工作室，案例筛选器 |
| 4 | `helios-solar` | Helios Grid | 太阳能光伏能源，发电量（kWh）与节能计算器 |
| 5 | `meridian-log` | Meridian Notes | Linux / PostgreSQL / SRE 工程博客，工具筛选器 |
| 6 | `botanica-lab` | Botanica Lab | 天然护肤实验室，配方目录与 FAQ 折叠面板 |
| 7 | `kinetix-fit` | Kinetix Studio | 普拉提与体态工作室，按日交互式课程表 |
| 8 | `harbor-books` | Harbor Press | 独立图书出版社，经典衬线体排版 |
| 9 | `terra-ceramic` | Terra & Kiln | 原创陶艺工作室与拉坯课程，作品筛选器 |
| 10 | `stratos-weather` | Stratos Meteo | 深色沿海气象站与遥测门户，文章筛选器 |
| 11 | `lumen-photo` | Lumen Archive | 深色胶片暗房实验室与印相馆，系列筛选器 |
| 12 | `verve-bakery` | Verve Bakehouse | 天然酵母手工烘焙坊，发酵工艺 FAQ 折叠面板 |
| 13 | `baltic-bike` | Baltic Cycles | 城市自行车工坊，车架尺寸计算器 |
| 14 | `solis-vinyl` | Solis Records | 深色独立黑胶唱片店与爵士厂牌，发行筛选器 |
| 15 | `fjord-hotel` | Fjord House | 峡湾精品酒店与木柴桑拿，季节性日程表 |
| 16 | `forma-wood` | Forma Joinery | 橡木与胡桃木实木家具工坊，家具筛选器 |

### 程序化伪装站点生成（`procedural`）

<p align="center">
  <img src="docs/images/zh-CN/procedural-showcase.svg" alt="程序化生成的伪装站点示例" width="100%">
</p>

若希望您服务器上的伪装站点**绝对独一无二**（品牌名、配色方案、SVG 图形与布局均不与任何预置模板重复），可在向导中选择 `procedural`（`p`），或执行：

```bash
# 启用程序化伪装站点（唯一品牌、城市、团队、HSL 配色、SVG 与文案）
sudo easy-remna decoy switch procedural en

# 一键重新生成全新的唯一站点（刷新 seed）
sudo easy-remna decoy reroll en
sudo easy-remna decoy reroll ru
```

`DECOY_SEED` 保存在 `/etc/easy-remna/config.env` 中，因此在重新配置域名时生成结果保持一致；执行 `decoy reroll` 时则会彻底焕新。

热切换预置主题（即时同步更新 HTTPS 与 HTTP/3）：

```bash
sudo easy-remna decoy switch baltic-bike en
sudo easy-remna decoy switch random ru
```

## fail2ban 封禁流程（`404 → 429 → 503`）

<p align="center">
  <img src="docs/images/zh-CN/fail2ban-flow.svg" alt="fail2ban 404 -> 429 -> 503 -> Recidive 封禁流程图" width="100%">
</p>

| Jail | 触发条件 | 阈值 | 检测窗口 | 基础封禁时长（每次 ×2 递增） |
|---|---|---|---|---|
| `easy-remna-404` | 爆破/扫描不存在的页面（`404`） | 15 | 1 分钟 | 15 分钟 |
| `easy-remna-429` | 触发 Nginx `limit_req` 限速（`429`） | 8 | 1 分钟 | 1 小时 |
| `easy-remna-503` | 重复 `404` 升级 / `limit_conn` 限流（`503`） | 5 | 2 分钟 | 6 小时 |
| `easy-remna-chain` | `404 + 429 + 503` 累计突发 | 20 | 2 分钟 | 2 小时 |
| `easy-remna-probe` | 敏感路径扫描器（`.env`、`.git`、`wp-login.php`、`../`） | 3 | 5 分钟 | 24 小时 |
| `easy-remna-recidive` | 在任意 jail 中反复被封 | 3 | 24 小时 | **7 天** |
| `sshd` | SSH 暴力破解 | 5 | 10 分钟 | 1 小时 |

## 级联中转与绕过“白名单”

<p align="center">
  <img src="docs/images/zh-CN/cascade-whitelist.svg" alt="级联中转与白名单绕过拓扑图" width="100%">
</p>

> 📖 **级联中转（`Entry → [Mid] → Exit`）、俄罗斯入口桥与负载均衡分步指南：** **[`docs/zh-CN/CASCADE.md`](docs/zh-CN/CASCADE.md)**

### 将白名单绕过作为订阅中的独立节点 + CDN 配置

如果您只有**一台境外 VPS**（未租用第二台俄罗斯服务器），可以在其前端接入自有 CDN 资源并启用 `cdn` / `single-cdn` 模式。原有的直连节点**完全不受影响** — 白名单绕过通道会作为**独立节点（`Host`）**出现在 Remnawave 订阅中：

```text
用户订阅列表（Happ / v2rayNG / v2rayN / Sing-box / Mihomo）：
  • DE XHTTP                  — 日常高速直连（直连 VPS，0 CDN 流量费）
  • DE Hysteria2              — 日常 UDP/QUIC（直连 VPS，0 CDN 流量费）
  • DE Обход БС · VK CDN      — 独立备用节点（VLESS + XHTTP packet-up，TTL = 0）
  • DE Обход БС · Yandex CDN  — 第 2 备用节点（通过 cdn-add 添加）
  • DE Обход БС · Anti-DPI    — 独立直连 Anti-DPI 节点（padding + xmux）
```

> 📖 **全部 9 家 CDN（VK Cloud、Yandex Cloud、EdgeCenter、Selectel、Gcore、Cloudflare、Fastly、AWS CloudFront、custom）详细分步配置与故障排查表：** **[`docs/zh-CN/CDN-SETUP.md`](docs/zh-CN/CDN-SETUP.md)**

核心特性：
- **独立节点 + 自动激活：** 启用后自动更新节点的 `activeInbounds`，下发 `xhttpExtraParams`（`xPaddingBytes`、`scMaxEachPostBytes`、`xmux`、`downloadSettings`，支持 v3 → v2.7 回退）；执行 `cdn-remove` / `disable` 时自动清理订阅中失效的白名单节点。
- **节省付费 CDN 流量：** 默认将 `DE Обход БС · ...` 加入 `Default-Squad`（**全员立即可见**）；附加 `--separate-squad` 参数可隔离至独立分组 **`Whitelist-Bypass`**（在面板中按需授权）。
- **9 套内置预设**（[config/cdn-providers.json](config/cdn-providers.json)）：`vk`、`yandex`、`edgecenter`、`selectel`、`gcore`、`cloudflare`、`fastly`、`cloudfront`、`custom`（采用 **VLESS + XHTTP `packet-up`**，不使用 WebSocket，**不使用 Reality**）。
- **源站（Nginx）自动禁缓存 + 白名单下 DNS 解析：** `gzip off;`、`Cache-Control: no-store, max-age=0`、`600s` 超时；客户端模板中的自定义 CDN 域名自动通过 `77.88.8.8` 解析（不套用 `!geoip:ru` 过滤）。
- **防止 `fail2ban` 误封 CDN：** 自动拉取并聚合所有已启用 CDN 的 IPv4/IPv6 CIDR，并通过 `easy-remna-autoupdate.timer` 每日刷新。
- **高级可选项：** `Origin-Verify` 回源校验请求头（`--origin-secret`，绕过 CDN 直连源站返回 `404`）、**CDN 订阅镜像**（`--proxy-sub`）以及 **cross-CDN split**（`POST` 走一家 CDN，`GET` 走另一家 CDN）。

**3 步快速启用：**
1. 在服务器上执行：`sudo easy-remna whitelist enable --mode cdn --cdn-provider vk --cdn-domain cdn-vk.example.com --origin-secret --proxy-sub`
2. 在 CDN 控制台创建指向 `https://<MAIN_DOMAIN>:443` 的资源，并为 `sudo easy-remna whitelist cdn-guide` 输出的路径配置 **`TTL = 0`（禁用缓存与 Gzip）**（各厂商详细步骤见 [docs/zh-CN/CDN-SETUP.md](docs/zh-CN/CDN-SETUP.md)）。
3. 执行 `sudo easy-remna whitelist cdn-test` 测试回源，通过 `sudo easy-remna whitelist sub-preview` 查看节点列表，并在客户端刷新订阅。

> **客观限制说明：** 无 CDN 且无俄罗斯入口桥的“裸”境外 IP 无法绕过运营商严格的 L3/L4 IP 白名单。您需要拥有所选 CDN 的**自有账号**（俄罗斯 CDN 按 GB 计费，请遵守服务商 ToS），并务必为 XHTTP 路径设置 `TTL = 0` 规则。

## 备份、自动更新与用户迁移

<p align="center">
  <img src="docs/images/zh-CN/backup-migrate.svg" alt="用户迁移、AES-256 备份与自动更新" width="100%">
</p>

> 📖 **详细指南：** 从 **3X-UI / Marzban / Remnawave** 迁移用户 — **[`docs/zh-CN/MIGRATION.md`](docs/zh-CN/MIGRATION.md)** · **AES-256 / Telegram / rclone** 备份与更换 VPS/域名 — **[`docs/zh-CN/BACKUP-RESTORE.md`](docs/zh-CN/BACKUP-RESTORE.md)** · 日常运维与故障排查 — **[`docs/zh-CN/OPERATIONS.md`](docs/zh-CN/OPERATIONS.md)**。

## 常用 CLI 命令

```bash
# 切换 CLI 界面语言（俄语 / 英语；也支持 --lang en|ru 与环境变量 EASY_REMNA_LANG=en）
sudo easy-remna lang en
sudo easy-remna lang ru

# 向导、增量重配、状态、诊断与隐蔽密钥轮换
sudo easy-remna wizard
sudo easy-remna reconfigure
sudo easy-remna status
sudo easy-remna doctor
sudo easy-remna rotate-secrets

# Nginx 重定向管理
sudo easy-remna nginx redirect-add /panel-go https://panel.example.com/ 302
sudo easy-remna nginx redirect-list
sudo easy-remna nginx redirect-del /panel-go

# 更新
sudo easy-remna update --run-now
sudo easy-remna update --xray-only
sudo easy-remna update --geo-only

# 备份与恢复（支持更换新域名）
sudo easy-remna backup create
sudo easy-remna backup restore /var/backups/easy-remna/easy-remna-example.com-....tar.gz
sudo easy-remna backup restore /path/to/backup.tar.gz.enc --domain newdomain.com

# 用户迁移（详细说明：docs/zh-CN/MIGRATION.md）
sudo easy-remna migrate export /root/users.json
sudo easy-remna migrate import /root/users.json --on-conflict skip --dry-run
sudo easy-remna migrate sync --source-url https://old.example.com --source-token rw_xxx
sudo easy-remna migrate from-3xui /root/x-ui.db --dry-run
sudo easy-remna migrate from-3xui /root/x-ui.db --on-conflict skip
sudo easy-remna migrate from-marzban /root/marzban-users.json --dry-run
sudo easy-remna migrate from-marzban --marzban-url https://old.example.com:8000 --marzban-user admin --marzban-pass '...' --dry-run

# 绕过“白名单” / DPI（不使用 Reality）
sudo easy-remna whitelist check
sudo easy-remna whitelist cdn-providers
sudo easy-remna whitelist enable --mode anti-dpi

# 单台境外 VPS 绕过白名单 — 订阅中的独立节点（详见：docs/zh-CN/CDN-SETUP.md）
sudo easy-remna whitelist enable --mode cdn --cdn-provider vk --cdn-domain cdn-vk.example.com --origin-secret --proxy-sub
# （添加 --separate-squad 可仅向 Whitelist-Bypass 分组用户下发付费 CDN 节点）
# 添加第 2 个备用 CDN（支持自定义名称及非对称 split download）
sudo easy-remna whitelist cdn-add --provider yandex --domain cdn-ya.example.com --download-domain cdn-vk.example.com --remark "DE Обход БС · Yandex"
sudo easy-remna whitelist cdn-list
sudo easy-remna whitelist sub-preview        # 查看订阅中的独立节点及 vless:// 模板
sudo easy-remna whitelist cdn-guide          # 输出精确的 CDN 控制台配置清单（Origin、TTL = 0、请求头）
sudo easy-remna whitelist cdn-test           # 检查通过 CDN 访问 HTTPS 与 Cache-Control: no-store
sudo easy-remna whitelist update-cdn-ips     # 刷新所有已启用 CDN 的 CIDR（别名：update-cf-ips）
sudo easy-remna whitelist cdn-remove <tag>   # 移除指定 CDN 并从订阅中删除对应节点

# 俄罗斯入口桥模式（级联）、查看状态与关闭
sudo easy-remna whitelist enable --mode ru-bridge --fragment
sudo easy-remna whitelist status
sudo easy-remna whitelist disable

# 配置级联中转（Entry -> Exit）
# 1. 在 Exit 服务器上：
sudo easy-remna cascade export-token xhttp
# （或 hysteria2）
# 2. 在 Entry 服务器上：
sudo easy-remna cascade add --token "er-exit://..."
# 如需多跳中转（Entry -> Mid -> Exit），请添加 --via <tag-mid>
# 多 Exit 出口负载均衡策略：
sudo easy-remna cascade strategy leastPing
sudo easy-remna cascade apply
sudo easy-remna cascade test
```

## 仓库目录结构

```text
easy-remna/
├── install.sh                    # 用于 curl 一键启动的引导安装脚本
├── easy-remna.sh                 # 主 CLI 入口与交互式启动器
├── config/
│   ├── routing-lists.json        # MAX、俄罗斯服务域名列表及 Geo 数据下载地址
│   └── cdn-providers.json        # 9 家 CDN 预设（VK Cloud、Yandex、EdgeCenter、Selectel、Gcore、CF、Fastly、CloudFront、custom）
├── examples/
│   └── config.example.env        # --non-interactive 无人值守安装 .env 示例
├── lib/
│   ├── common.sh                 # 通用工具函数、日志与随机化生成器
│   ├── wizard.sh                 # 分步安装向导（wizard）与增量重配（reconfigure）
│   ├── remnawave.sh              # Panel (v3+)、Subscription Page、Remnanode、geodata
│   ├── nginx.sh                  # HTTPS + HTTP/3、XHTTP、cookie-gate、重定向、Real-IP
│   ├── decoy.sh                  # 多页面伪装站点管理
│   ├── ssl.sh                    # Let's Encrypt（Certbot ECDSA P-256）+ deploy-hook
│   ├── fail2ban.sh               # 404 → 429 → 503 递进封禁 + probe + recidive
│   ├── firewall.sh               # UFW（22、80、443 TCP/UDP）+ DOCKER-USER + BBR/QUIC
│   ├── autoupdate.sh             # 面板、Xray-core（SHA256 + 回滚）与 geodata 自动更新
│   ├── backup.sh                 # 备份（AES-256、Telegram、rclone）与恢复
│   ├── cascade.sh                # Entry → [Mid] → Exit 级联与故障转移负载均衡
│   └── whitelist.sh              # “白名单” / DPI 绕过（anti-dpi、cdn、ru-bridge）
├── docs/
│   ├── CLIENTS.md                # 俄语文档（英文在 docs/en/，波斯语在 docs/fa/，简体中文在 docs/zh-CN/）
│   ├── zh-CN/
│   │   ├── CLIENTS.md            # 客户端接入指南（Happ、v2rayNG、v2rayN、Sing-box、Mihomo）+ 用户说明模板
│   │   ├── CDN-SETUP.md          # 9 家 CDN 完整分步配置指南 + 故障排查
│   │   ├── CASCADE.md            # Entry → [Mid] → Exit 级联、俄罗斯入口桥与负载均衡 / failover
│   │   ├── MIGRATION.md          # 从 3X-UI、Marzban 与 Remnawave 迁移用户指南
│   │   ├── BACKUP-RESTORE.md     # 备份（AES-256、Telegram、rclone）、迁移新 VPS 与更换域名
│   │   └── OPERATIONS.md         # DNS/SSL、cookie-gate、UFW、fail2ban、更新、分流与故障排查
│   └── images/                   # SVG 横幅、架构/分流/fail2ban 示意图与伪装站点画廊
├── tools/
│   ├── remna_api.py              # Remnawave v3/v2 REST API 客户端 + 配置生成器
│   ├── remna_migrate.py          # 用户迁移工具（Remnawave、3x-ui、Marzban）
│   ├── cdn_helper.py             # CDN 前端管理、CIDR 自动聚合与控制台配置清单生成器
│   ├── generate_decoys.py        # 16 套多页面伪装站点 + procedural 生成器（EN/RU）
│   ├── decoy_themes_extra.py     # 额外 8 套伪装站点主题
│   ├── procedural_decoy.py       # 程序化生成器（品牌、HSL 配色、SVG、文案内容）
│   └── generate_readme_assets.py # README SVG 插图生成器
└── tests/
    └── verify.sh                 # 本地自动化验证脚本（12 个阶段）
```

## 自定义 MAX 与俄罗斯域名列表

所有域名列表与 Geo 数据源均集中在 [config/routing-lists.json](config/routing-lists.json)。编辑后请通过 `tools/remna_api.py`（或执行 `sudo easy-remna whitelist apply` / `sudo easy-remna cascade apply`）更新服务端配置与客户端模板。

## 本地测试验证

```bash
bash tests/verify.sh
```

## 致谢

`easy-remna` 是一个独立的社区自动安装项目，它的诞生离不开开源社区开发者与研究者的辛勤付出。谨向以下项目与团队致以诚挚感谢：

### 控制面板
- **[Remnawave](https://github.com/remnawave) 团队**（[官方文档](https://docs.rw)）— 打造了现代、高效、设计精良的控制面板（`backend`、`subscription-page`、`node`）、易用的 REST API v3 以及活跃的生态系统。*（声明：`easy-remna` 并非 Remnawave 官方项目，而是独立社区安装器。）*

### 核心、协议与传输层
- **[Project X / XTLS (`Xray-core`)](https://github.com/XTLS/Xray-core)** — 贡献了 VLESS、XHTTP 传输协议（`packet-up`、`xmux`、`downloadSettings`）、TLS ClientHello 分片以及原生 Hysteria2 支持。
- **[Aperture Internet Laboratory (`Hysteria 2`)](https://github.com/apernet/hysteria)** — 贡献了基于 QUIC 的 Hysteria 2 协议与 HTTP/3 伪装理念。
- **[SagerNet (`sing-box`)](https://github.com/SagerNet/sing-box)** — 贡献了通用跨平台代理核心与 `.srs` rule-set 格式。
- **[MetaCubeX (`mihomo`)](https://github.com/MetaCubeX/mihomo)** — 持续推进 Mihomo（Clash Meta）核心与 `.mrs` 二进制规则集。

### 地理数据、分流与网络信息
- **[runetfreedom (`russia-v2ray-rules-dat`)](https://github.com/runetfreedom/russia-v2ray-rules-dat)** — 定期维护带 SHA256 校验和的俄罗斯 `geoip.dat` 与 `geosite.dat` 规则库。
- **[SagerNet `sing-geoip`](https://github.com/SagerNet/sing-geoip) / [`sing-geosite`](https://github.com/SagerNet/sing-geosite)** 与 **[MetaCubeX `meta-rules-dat`](https://github.com/MetaCubeX/meta-rules-dat)** — 提供开箱即用的客户端分流规则集。
- **[RIPE NCC (`RIPEstat`)](https://stat.ripe.net/)** — 提供开放 BGP API，使自动拉取并聚合可信 CDN CIDR 网段成为可能。

### 客户端应用与同类面板
- 感谢 **[Happ](https://www.happ.su/)**、**[v2rayNG](https://github.com/2dust/v2rayNG)**、**[v2rayN](https://github.com/2dust/v2rayN)**、**[Karing](https://github.com/KaringX/karing)**、**[FlClash](https://github.com/chen08209/FlClash)**、**[Clash Verge Rev](https://github.com/clash-verge-rev/clash-verge-rev)** 与 **[Hiddify](https://github.com/hiddify/hiddify-app)** 的作者与维护者 — 提供了支持 XHTTP、Hysteria2 和灵活分流的优秀客户端。
- 感谢 **[3X-UI (`MHSanaei/3x-ui`)](https://github.com/MHSanaei/3x-ui)** 与 **[Marzban (`Gozargah/Marzban`)](https://github.com/Gozargah/Marzban)** 团队 — 为开源自托管基础设施作出的巨大贡献。

### 基础设施与安全组件
- 感谢 **[Nginx](https://nginx.org/)**、**[PostgreSQL](https://www.postgresql.org/)**、**[Valkey](https://github.com/valkey-io/valkey)**、**[Docker](https://www.docker.com/)**、**[Let's Encrypt](https://letsencrypt.org/)** 与 **[EFF Certbot](https://certbot.eff.org/)**、**[Fail2ban](https://github.com/fail2ban/fail2ban)**、**UFW / Netfilter (`iptables`)**、**[OpenSSL](https://www.openssl.org/)**、**[rclone](https://github.com/rclone/rclone)**、**jq**、**SQLite** 与 **Python** 的开发者。
- 感谢所有 DPI / XHTTP / “白名单”技术研究者与分析文章作者（包括开源反审查社区成员），以及积极反馈 Bug*（甚至指出 ASCII 横幅拼写错误！）*、帮助改进工具的每一位用户。

### 吉祥物与猫咪后援团 🐾
- **[Remmy](docs/images/zh-CN/mascot.svg)** — 我们的官方吉祥物猫咪、忠职的 `443` 端口守护猫，一直在 README 和 CLI 横幅里迎接每一位用户。
- **示意图里的全体猫咪伙伴** — 戴眼镜眨眼的运维猫、好奇的天线猫、手持 `DIRECT`/`BLOCK` 指挥牌的交警猫、戴墨镜的酷炫客户端猫、`fail2ban` 四阶段守卫猫（`404 → 429 → 503 → Recidive`）、戴礼帽与单片眼镜的伪装侦探猫、戴星空帽的 `wizard` 魔法猫、端着咖啡的摸鱼猫、戴贝雷帽的画家猫、各具专属配色的程序化迷你猫、踏在 CDN 云朵上的忍者猫、负责迁移的快递猫、值守深夜备份的睡帽猫，以及安心趴在终端和备用 failover 节点上打盹的猫咪。
- **以及全世界的每一只猫咪** — 家猫、流浪猫与救助站里的毛孩子们；那些总在部署到一半时踩过键盘、趴在路由器和笔记本上取暖、在疲惫时发出呼噜声，并提醒我们互联网最初为何如此温暖的可爱生灵。

> 如果 `easy-remna` 对您有所帮助，请优先为 **Remnawave**、**Xray-core**、**Hysteria**、**sing-box**、**mihomo** 和 **runetfreedom** 的开发者点亮 Star（★）并提供赞助支持！
>
> 🐾 **来自我们和 Remmy 的一份小小请求：** 如果条件允许，请用一点零花钱、猫粮狗粮、药品、志愿服务或转发领养信息，支持您身边**值得信赖的流浪动物救助站 / 收容所**。善意不分大小，哪怕只是一杯咖啡的钱，对毛孩子们来说也真的非常重要、非常需要。💛
