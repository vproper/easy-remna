[🇷🇺 Русский](../CDN-SETUP.md) · [🇬🇧 English](../en/CDN-SETUP.md) · [🇮🇷 فارسی](../fa/CDN-SETUP.md) · **🇨🇳 简体中文** · [⬅ README](../../README.zh-CN.md)

# 分步指南：使用单台境外 VPS 配置 CDN 绕过“白名单”（БС）

本指南介绍如何仅凭**一台境外 VPS** 和自有 CDN 资源（VK Cloud CDN、Yandex Cloud CDN、EdgeCenter、Selectel、Gcore、Cloudflare、Fastly、AWS CloudFront 或任意自建反向代理），在 Remnawave 订阅中配置**独立的白名单绕过节点（`connection`）** — **无需第二台俄罗斯服务器，也不使用 Reality**。

---

## 目录

1. [工作原理](#1-工作原理)
2. [用户订阅中的呈现效果](#2-用户订阅中的呈现效果)
3. [准备工作与客观限制](#3-准备工作与客观限制)
4. [步骤 1 — 在服务器上启用 CDN 模式](#4-步骤-1--在服务器上启用-cdn-模式)
5. [步骤 2 — 在 CDN 控制台完成配置](#5-步骤-2--在-cdn-控制台完成配置)
   - [VK Cloud CDN (`vk`)](#vk-cloud-cdn-vk)
   - [Yandex Cloud CDN (`yandex`)](#yandex-cloud-cdn-yandex)
   - [EdgeCenter CDN (`edgecenter`)](#edgecenter-cdn-edgecenter)
   - [Selectel CDN (`selectel`)](#selectel-cdn-selectel)
   - [Gcore CDN (`gcore`)](#gcore-cdn-gcore)
   - [Cloudflare CDN (`cloudflare`)](#cloudflare-cdn-cloudflare)
   - [Fastly CDN (`fastly`)](#fastly-cdn-fastly)
   - [AWS CloudFront (`cloudfront`)](#aws-cloudfront-cloudfront)
   - [自定义 CDN / 反向代理 (`custom`)](#自定义-cdn--反向代理-custom)
6. [步骤 3 — 验证配置（`cdn-test`）](#6-步骤-3--验证配置cdn-test)
7. [步骤 4 — 在客户端刷新订阅（含白名单模式）](#7-步骤-4--在客户端刷新订阅含白名单模式)
8. [步骤 5 — 同时接入多个 CDN 与 Cross-CDN Split](#8-步骤-5--同时接入多个-cdn-与-cross-cdn-split)
9. [步骤 6 — 节省付费 CDN 流量（独立分组）](#9-步骤-6--节省付费-cdn-流量独立分组)
10. [故障排查与常见错误](#10-故障排查与常见错误)

---

## 1. 工作原理

```mermaid
flowchart LR
    U["客户端 (Happ / v2rayNG / Sing-box)"]
    subgraph NORMAL["常规模式 (直连 · 免费)"]
        D1["DE XHTTP · auto (TCP 443)"]
        D2["DE Hysteria2 · QUIC (UDP 443)"]
    end
    subgraph BS["白名单模式 (独立节点)"]
        CDN["白名单 CDN 前端 · VK / Yandex / EdgeCenter · HTTPS:443 · TTL = 0"]
        NGX["VPS 上的 Nginx 源站 · gzip off · no-store · Real-IP · 可选 Origin-Verify"]
        SOCK["VLESS-XHTTP-CDN-IN · xhttp-cdn.sock · mode=packet-up"]
    end
    NET["境外互联网 (MAX → BLOCK · RU → BLOCK)"]

    U --> D1 --> NET
    U --> D2 --> NET
    U -- "HTTPS GET/POST · SNI/Host: cdn.example.com" --> CDN
    CDN -- "HTTPS:443 · SNI: example.com" --> NGX --> SOCK --> NET
```

**为什么选择 `XHTTP packet-up`，而不是 WebSocket / Reality？**
- 许多俄罗斯 CDN 默认禁用 `Upgrade: websocket` 或限制 WebSocket 长连接。`XHTTP packet-up` 仅依赖**标准 HTTP/1.1 `GET` + 短 `POST` 分片**，可以顺利穿过任意关闭缓存的 L7 CDN。
- **Reality** 从原理上无法穿透 CDN，且在 `easy-remna` 中完全禁用。
- 位于 `https://example.com/` 的伪装站点继续同时通过 **HTTPS (TCP 443)** 与 **HTTP/3 (UDP 443)** 免认证正常展示。
- 您的 CDN 前端域名会自动写入客户端模板的 DNS 例外列表（交由 `77.88.8.8` 解析且不加 `!geoip:ru` 过滤），确保在白名单模式下，非 `.ru` 自定义 CNAME 域名仍能正确解析为白名单内的俄罗斯边缘 IP。

---

## 2. 用户订阅中的呈现效果

启用白名单绕过后，原有的直连节点**不会被破坏，也不会被改道走付费 CDN**。`easy-remna` 会在 Remnawave Panel 中创建**独立的 `Host` 节点**（自动在节点上激活 `VLESS-XHTTP-CDN-IN` 入站并下发 `xhttpExtraParams`）：

| 订阅中的节点名称 | 入站（Inbound） | 流量路径 | 建议开启时机 |
|---|---|---|---|
| `DE XHTTP` | `VLESS-XHTTP-IN` | 直连 VPS（TCP 443，`auto`） | 日常使用（最高速度，0 CDN 费用） |
| `DE Hysteria2` | `HYSTERIA2-IN` | 直连 VPS（UDP 443，QUIC） | 日常使用（移动网络高速低延迟） |
| `DE Обход БС · Anti-DPI` *（`anti-dpi` 模式或 `--with-antidpi-conn`）* | `VLESS-XHTTP-IN` | 直连 VPS + `xPaddingBytes` + `xmux` | 遭遇 16–20 KB TCP 断流/卡死时（非白名单） |
| **`DE Обход БС · VK CDN`** | `VLESS-XHTTP-CDN-IN` | 经 VK Cloud CDN（`packet-up`、`no-store`） | **当运营商开启“白名单”时！** |
| **`DE Обход БС · Yandex CDN`** *（添加第 2 家 CDN 时）* | `VLESS-XHTTP-CDN-IN` | 经 Yandex Cloud CDN（`packet-up`、`no-store`） | 备用白名单绕过通道 |

> 可使用 `--remark "DE VK 备用"` 自定义节点名称（最长 35 个字符）。

查看订阅中的节点列表并获取 `vless://` 模板：

```bash
sudo easy-remna whitelist sub-preview
```

---

## 3. 准备工作与客观限制

- 境外 VPS 已安装 `easy-remna`，且主域名（下文示例为 `origin.example.com`）已签发有效的 **Let's Encrypt** 证书。
- 已注册所选 CDN 服务商的自有账号（**请遵守服务商的 ToS 与使用条款**）。
- **流量计费：** 俄罗斯 CDN（`vk`、`yandex`、`edgecenter`、`selectel`）按出站流量 **每 GB 计费**。建议提醒用户**仅在白名单生效期间**切换至 `DE Обход БС · ...`，或通过[独立分组 `Whitelist-Bypass`](#9-步骤-6--节省付费-cdn-流量独立分组) 按需授权。
- **CDN 域名：**
  - **方案 A（推荐）：** 新建中性子域名，例如 `cdn-a1b2.example.com`（避免包含 `vpn`/`proxy`/`bypass` 字样），将其 `CNAME` 指向 CDN 分配的技术域名。
  - **方案 B（不使用自定义 CNAME）：** 直接使用 CDN 提供的技术域名（例如 `cl-xxxxxx.edgecenter.ru` 或 VK/Yandex/CloudFront 分配的域名）作为 `--cdn-domain`。**无需**在 VPS 上为该域名申请 Let's Encrypt 证书，因为 CDN 回源 VPS 时使用的 SNI 是 `origin.example.com`。
- 无 CDN 且无第二台俄罗斯中转桥的**“裸”境外 IP** 无法突破运营商严格的 L3/L4 IP 白名单。

### 已支持 CDN 预设对比

| ID | 服务商 | 区域 | 白名单适配度 | CIDR 自动更新来源 | `scMaxEachPostBytes` |
|---|---|---|---|---|---|
| `vk` | **VK Cloud CDN** | RU | **高** | RIPEstat `AS47764`、`AS47541`、`AS211963` | `500 000` |
| `yandex` | **Yandex Cloud CDN** | RU | **高** | JSON + RIPEstat `AS200350` | `500 000` |
| `edgecenter` | **EdgeCenter CDN** | RU | **高** | 官方 API + RIPEstat `AS210756` | `500 000` |
| `selectel` | **Selectel CDN** | RU | **高** | RIPEstat `AS49505` | `500 000` |
| `gcore` | Gcore CDN | Global | 中 *（含 1 TB 免费额度）* | 官方 API `api.gcore.com` | `750 000` |
| `cloudflare` | Cloudflare CDN | Global | 中 *（常受 TSPU 限速/拦截）* | `ips-v4` / `ips-v6` | `1 000 000` |
| `fastly` | Fastly CDN | Global | 中 | 官方 API `api.fastly.com` | `750 000` |
| `cloudfront` | AWS CloudFront | Global | 中 *（含 1 TB 免费额度）* | AWS `ip-ranges.json` | `750 000` |
| `custom` | 任意自建 CDN/代理 | Any | 取决于代理本身 | 手动指定（`--trusted-cidrs`） | `500 000` |

---

## 4. 步骤 1 — 在服务器上启用 CDN 模式

### 方式 A — 交互式配置（向导 / 增量重配）

```bash
sudo easy-remna
# 在已安装服务器上依次选择：1 (重配 / reconfigure) → 5 (白名单 / DPI 绕过) → 3 (cdn)
```

向导会询问服务商（`1–9`）、客户端 CDN 域名、是否开启 **CDN 订阅镜像**、独立节点分发范围（**全员** `Default-Squad` 或**按需** `Whitelist-Bypass`），以及是否启用 **`Origin-Verify`** 密钥请求头。

### 方式 B — 单条 CLI 命令

```bash
# VK Cloud CDN 示例（全员立即可见的独立节点 + Origin-Verify + 订阅镜像）
sudo easy-remna whitelist enable \
  --mode cdn \
  --cdn-provider vk \
  --cdn-domain cdn-a1b2.example.com \
  --origin-secret \
  --proxy-sub
```

常用参数说明：
- `--remark "DE VK [БС]"` — 自定义订阅中的节点名称。
- `--separate-squad` — 将 CDN 节点放入独立分组 `Whitelist-Bypass`（默认 `--all-users` 即 `Default-Squad`）。
- `--origin-secret` — 生成随机密钥请求头 `X-Edge-xxxx: <28 位字符>`；绕过 CDN 直接访问 XHTTP 路径的请求将返回 `404`。
- `--proxy-sub` — 开启订阅镜像 `https://<cdn-domain>/<SUB_PREFIX>/<shortUuid>`（带 `Cache-Control: no-store`）。
- `--with-antidpi-conn` — 额外创建直连 `DE Обход БС · Anti-DPI` 节点（不消耗 CDN 流量）。

执行完毕后，`easy-remna` 会立即打印并将**包含精确参数的专属配置清单**保存至 `/etc/easy-remna/cdn-guide-*.txt`（`chmod 600`）。随时可重新查看：

```bash
sudo easy-remna whitelist cdn-guide
```

---

## 5. 步骤 2 — 在 CDN 控制台完成配置

> **适用于所有 CDN 的通用黄金法则：**
> 1. Origin（源站）：**`https://<MAIN_DOMAIN>:443`**（协议 **HTTPS**，SNI = `<MAIN_DOMAIN>`）。
> 2. 针对路径 **`<WL_CDN_XHTTP_PATH>*`**（精确路径请从 `easy-remna whitelist cdn-guide` 获取），**必须**配置：
>    - CDN 缓存 = **关闭 / 不缓存（`TTL = 0`）**；
>    - 压缩（Gzip / Brotli）= **关闭**（否则缓冲会破坏 `GET` 流）；
>    - 允许的 HTTP 方法 = **`GET`、`HEAD`、`POST`、`OPTIONS`**；
>    - 大文件分片（Slicing / Large file delivery）= **关闭**。
> 3. 如果启用了 `--origin-secret`，请在 **Origin Request Headers**（回源请求头）中添加 `cdn-guide` 输出的精确键值对 `X-Edge-xxxx: <secret>`。
> 4. 如果启用了 `--proxy-sub`，请为路径 **`/<SUB_PREFIX>/*`** 添加**第二条规则**，同样设置 `TTL = 0`（不缓存）。

> 您 VPS 上的 Nginx **已经**自动配置 `gzip off;`、`Cache-Control: no-store, no-cache, must-revalidate, proxy-revalidate, max-age=0`、`Pragma: no-cache`、`Expires: 0`、`X-Accel-Buffering: no`，并且同时接受 `<MAIN_DOMAIN>` 与 `<cdn-domain>` 作为 `Host`。

---

### VK Cloud CDN (`vk`)

控制台地址：https://mcs.mail.ru/app/

1. 进入 **CDN → CDN resources（CDN 资源）→ Create resource（创建资源）**。
2. **自定义域名（CNAME）：** 填写 `cdn-a1b2.example.com`（创建后在您的 DNS 中添加 `CNAME` 指向系统分配的 `*.cdn...` 地址 — 或直接将该技术域名用作 `--cdn-domain`）。
3. **源站（Origin）：** 选择“指定自定义源站”：
   - 源站地址：`<MAIN_DOMAIN>`（**不要**填 IP 地址，以确保 TLS SNI 匹配！）。
   - 回源协议：**HTTPS**（端口 `443`）。
4. **回源 Host 请求头（Origin Host Header）：** 选择“自定义” → `<MAIN_DOMAIN>`。
5. **CDN 侧 SSL 证书：** 开启 HTTPS，并在 CNAME 生效后申请 VK Cloud 提供的免费 **Let's Encrypt** 证书。
6. **缓存规则（Rules）：** 新建规则：
   - 路径匹配：**`<WL_CDN_XHTTP_PATH>*`**（示例：`/chunks/9a2f4b1c-8d3e0a7b5c1f*`）。
   - CDN 缓存：**不缓存（`TTL = 0`）**。
   - 浏览器缓存：**关闭 / `0`**。
   - 忽略 Set-Cookie / Query String：**关闭**（必须完整透传查询参数！）。
   - Gzip / Brotli 压缩（若规则中提供）：**关闭**。
7. **HTTP 方法与协议：** 启用 **HTTP/2**，允许 **`GET`、`HEAD`、`POST`、`OPTIONS`**。
8. *（若启用 `--origin-secret`）* **回源 HTTP 请求头：** 添加 `X-Edge-xxxx` = `<secret>`。
9. *（若启用 `--proxy-sub`）* 为 **`/<SUB_PREFIX>/*`** 添加第二条规则 → **不缓存（`TTL = 0`）**。
10. 等待 3–10 分钟，待配置同步至 VK Cloud 边缘节点。

---

### Yandex Cloud CDN (`yandex`)

控制台地址：https://console.yandex.cloud/

1. 打开 **Cloud CDN → Origin groups（源站组）→ Create origin group（创建源站组）**：
   - 源站域名：`<MAIN_DOMAIN>:443`。
2. 进入 **Resources（资源）→ Create resource（创建资源）**：
   - 内容分发域名：`cdn-a1b2.example.com`（在 DNS 服务商处添加 `CNAME` 指向 Yandex CDN 提供的记录）。
   - 源站组：选择第 1 步创建的源站组。
   - 回源协议：**HTTPS**（`443`）。
   - `Host` 请求头：**自定义** → `<MAIN_DOMAIN>`。
3. **SSL 标签页：** 通过 **Yandex Certificate Manager** 为 `cdn-a1b2.example.com` 签发 **Let's Encrypt** 证书（或上传自有证书）并绑定到该资源。
4. **Rules（规则）→ Create rule（创建规则）：**
   - 路径匹配：**`<WL_CDN_XHTTP_PATH>*`**。
   - CDN 边缘缓存：**不缓存（`0 sec`）**。
   - 浏览器缓存：**0 sec**。
   - 压缩（内容优化 → Gzip / Brotli）：**关闭**。
   - 允许的 HTTP 方法：**`GET`、`HEAD`、`POST`、`OPTIONS`**。
   - Query 参数：**保留 / 透传全部**。
5. *（若启用 `--origin-secret`）* **回源请求头：** 添加 `X-Edge-xxxx: <secret>`。
6. *（若启用 `--proxy-sub`）* 为 **`/<SUB_PREFIX>/*`** 添加第二条规则 → **不缓存（`0 sec`）**。

---

### EdgeCenter CDN (`edgecenter`)

控制台地址：https://auth.edgecenter.ru/

1. **CDN → Create CDN resource（创建 CDN 资源）。**
2. **自定义域名：** `cdn-a1b2.example.com`（在 DNS 中配置 `CNAME`）。
3. **源站：** `<MAIN_DOMAIN>`，协议 **HTTPS**（`443`）。
4. **SSL：** 为 `cdn-a1b2.example.com` 启用 **Let's Encrypt**。
5. **Options → HTTP headers → Change `Host` header：** `<MAIN_DOMAIN>`。
6. **Rules → Create rule → 路径：`<WL_CDN_XHTTP_PATH>*`：**
   - CDN 缓存：**不缓存**（`TTL = 0`）。
   - 浏览器缓存：**关闭**。
   - Gzip / Brotli / Fetch compressed：**关闭**。
   - 大文件分片优化（Slicing）：**关闭**。
   - HTTP 方法：**`GET`、`HEAD`、`POST`、`OPTIONS`**。
7. *（若启用 `--origin-secret`）* Options → 回源请求头 → `X-Edge-xxxx: <secret>`。
8. *（若启用 `--proxy-sub`）* 为 **`/<SUB_PREFIX>/*`** 添加第二条规则 → **不缓存**。

---

### Selectel CDN (`selectel`)

控制台地址：https://my.selectel.ru/

1. **CDN → Create CDN resource**（选择网络/供应商时，请选**俄罗斯区域**以适配白名单）。
2. **源站：** `<MAIN_DOMAIN>`，协议 **HTTPS**（`443`）。**分发域名：** `cdn-a1b2.example.com`（DNS 配置 `CNAME`）。
3. **回源 Host：** `<MAIN_DOMAIN>`。在边缘节点签发 **Let's Encrypt** 证书。
4. **Rules → `<WL_CDN_XHTTP_PATH>*`：** 关闭缓存（`TTL = 0`）与 Gzip/Brotli；允许 `GET`、`HEAD`、`POST`、`OPTIONS`。
5. *（可选）* 如果 Selectel CDN 使用了 `AS49505` 之外的合作节点 IP，请手动追加信任网段：
   ```bash
   sudo easy-remna whitelist enable --mode cdn --cdn-provider selectel --trusted-cidrs "<CIDR1> <CIDR2>"
   ```

---

### Gcore CDN (`gcore`)

控制台地址：https://portal.gcore.com/ *（提供每月 1 TB 免费套餐）*

1. **CDN → Create CDN resource** → Custom domain `cdn-a1b2.example.com`（`CNAME`）。
2. **Origin：** `<MAIN_DOMAIN>`，Protocol：**HTTPS**（`443`）。
3. **SSL：** 启用 **Let's Encrypt**。
4. **Options → Host header：** `<MAIN_DOMAIN>`。
5. **Rules → Create rule → Path: `<WL_CDN_XHTTP_PATH>*`：**
   - Edge caching：**Do not cache**（`TTL = 0`）。
   - Gzip / Brotli / Large files slicing：**Off**。
   - Allowed methods：`GET`、`HEAD`、`POST`、`OPTIONS`。
6. *（若启用 `--origin-secret`）* Request headers to origin → `X-Edge-xxxx: <secret>`。

---

### Cloudflare CDN (`cloudflare`)

控制台地址：https://dash.cloudflare.com/

> **提示：** 在俄罗斯多数运营商网络中，Cloudflare 常被 TSPU 限速或阻断（ECH、16 KB 断流）。面对严格白名单请优先使用 **VK / Yandex / EdgeCenter / Selectel**，将 Cloudflare 作为备用。

1. **DNS → Records：** 为 `cdn-a1b2.example.com` 创建 `A` 记录（指向 VPS IP）或 `CNAME`（指向 `<MAIN_DOMAIN>`），并开启代理（**橙色云朵**）。
2. **SSL/TLS → Overview：** 选择 **`Full (strict)`**（VPS 已具备有效的 ECDSA Let's Encrypt 证书）。
3. **Caching → Cache Rules → Create rule：**
   - When：`URI Path` **starts with** `<WL_CDN_XHTTP_PATH>`
   - Then：**Bypass cache**。
4. **Network：** 开启 **HTTP/2**（可按需开启 HTTP/3）。
5. **Speed → Optimization：** 若已开启 **Rocket Loader**，请将其关闭。
6. *（若启用 `--origin-secret`）* **Rules → Transform Rules → Modify Request Header** → 当 `URI Path starts with <WL_CDN_XHTTP_PATH>` 时，Set static `X-Edge-xxxx` = `<secret>`。
7. *（若启用 `--proxy-sub`）* 在 Cache Rule（**Bypass cache**）和 Transform Rule 中追加条件 `OR URI Path starts with /<SUB_PREFIX>/`。

---

### Fastly CDN (`fastly`)

控制台地址：https://manage.fastly.com/

1. **Create CDN Service：** Domain `cdn-a1b2.example.com`（`CNAME` 指向 Fastly）。
2. **Origins → Host：** `<MAIN_DOMAIN>`，Enable TLS = **Yes**，Port = **`443`**，SNI hostname = `<MAIN_DOMAIN>`，Override Host = `<MAIN_DOMAIN>`。
3. **Settings → Request Settings → Create：**
   - Condition：`req.url ~ "^<WL_CDN_XHTTP_PATH>"`
   - Action：**Pass**（禁用缓存）。
4. 对 `req.url ~ "^<WL_CDN_XHTTP_PATH>"` 关闭 Gzip 压缩。
5. *（若启用 `--origin-secret`）* **Content → Headers → Request** → Set `X-Edge-xxxx` = `"<secret>"`。

---

### AWS CloudFront (`cloudfront`)

控制台地址：https://console.aws.amazon.com/cloudfront/ *（每月 1 TB 免费套餐）*

1. **Create distribution：**
   - Origin domain：`<MAIN_DOMAIN>`，Protocol：**HTTPS only**（`443`）。
   - Alternate domain name (CNAME)：`cdn-a1b2.example.com` + 位于 **`us-east-1`** 的 ACM 证书*（或直接使用分配的 `*.cloudfront.net` 作为 `--cdn-domain`）*。
2. **Behaviors → Create behavior：**
   - Path pattern：**`<WL_CDN_XHTTP_PATH>*`**
   - Allowed HTTP methods：**`GET, HEAD, OPTIONS, PUT, POST, PATCH, DELETE`**
   - Cache policy：**`CachingDisabled`**
   - Origin request policy：**`AllViewerExceptHostHeader`** *（回源 Host 将为 `<MAIN_DOMAIN>`）*
   - Compress objects automatically：**No**
3. *（若启用 `--origin-secret`）* 在 Origin 设置 → **Add custom header**：`X-Edge-xxxx` = `<secret>`。
4. *（若启用 `--proxy-sub`）* 为 **`/<SUB_PREFIX>/*`** 创建第二个 Behavior，同样使用 `CachingDisabled`。

---

### 自定义 CDN / 反向代理 (`custom`)

适用于 CDNvideo、NGENIX、DDoS-Guard、Timeweb/Cloud.ru Load Balancer 或自建 Nginx：

- 将 `https://<cdn-domain>:443` 反向代理至 `https://<MAIN_DOMAIN>:443`（SNI：`<MAIN_DOMAIN>`，Host：`<MAIN_DOMAIN>`）。
- 关闭缓存（`TTL = 0`）、设置 `proxy_buffering off`、`proxy_request_buffering off`、`gzip off`，并将 `read/send timeout` 调大至 `300–600s`。
- 务必将代理的回源出口 IP/CIDR 加入信任列表（避免 `fail2ban` 误封您的代理！）：

```bash
sudo easy-remna whitelist enable \
  --mode cdn \
  --cdn-provider custom \
  --cdn-domain cdn.example.com \
  --trusted-cidrs "203.0.113.0/24 198.51.100.10/32"
```

---

## 6. 步骤 3 — 验证配置（`cdn-test`）

在 CDN 控制台保存规则 5–10 分钟后，于服务器端运行：

```bash
sudo easy-remna whitelist update-cdn-ips
sudo easy-remna whitelist cdn-test
```

**正常输出应包含：**
- `https://cdn-a1b2.example.com/` 伪装站点返回 `HTTP 200`（浏览器可通过 CDN 正常访问伪装站点）。
- `Cache-Control: no-store` 成功穿透 CDN。
- CDN 响应头（`X-Cache` / `CF-Cache-Status`）中**不包含 `HIT`**（应为 `MISS`、`BYPASS`、`DYNAMIC` 或为空）。

也可在本地电脑使用 `curl` 手动检查：

```bash
curl -sSI "https://cdn-a1b2.example.com/<WL_CDN_XHTTP_PATH>" | grep -iE '^(http/|cache-control|x-cache|cf-cache-status|content-encoding)'
```

---

## 7. 步骤 4 — 在客户端刷新订阅（含白名单模式）

1. 打开客户端（**Happ**、**v2rayNG**、**v2rayN**、**Shadowrocket**、**Karing**、**Sing-box**、**Mihomo/FlClash**）并点击**“更新订阅”**。
2. 在原有的 `DE XHTTP` 和 `DE Hysteria2` 旁会出现一个新节点：
   - **`DE Обход БС · VK CDN`** *（或您指定的 `--remark`）*。
3. 平时请继续使用 `DE XHTTP` / `DE Hysteria2`；遇到运营商开启“白名单”时，再切换至 **`DE Обход БС · VK CDN`**。

### 如果白名单已经开启，如何更新订阅？

只要启用了 `--proxy-sub`（且在 CDN 控制台为 `/<SUB_PREFIX>/*` 配置了 `TTL = 0` 规则），客户端即可**直接通过白名单 CDN** 刷新订阅：

```text
https://cdn-a1b2.example.com/<SUB_PREFIX>/<shortUuid>
```

*（精确 URL 可在 `/etc/easy-remna/credentials.txt` 和 `sudo easy-remna whitelist sub-preview` 中查看。）*

### 手动填入 `xhttpExtraParams`（仅针对极旧版本 Remnawave 面板）

`easy-remna` 在创建/更新 Host 时会自动发送 `xhttpExtraParams`（v3 / v2.8+）和 `xHttpExtraParams`（v2.7）。如果您的面板版本不接受该 API 字段，请复制以下文件中的 JSON：

```bash
cat /opt/easy-remna/client-templates/whitelist-cdn-fronts-extra.json
```

并将其中的 `"extra"` 块粘贴至 **Remnawave Panel → Hosts → `DE Обход БС · ...` → Advanced → xHTTP extra parameters**。

---

## 8. 步骤 5 — 同时接入多个 CDN 与 Cross-CDN Split

单台境外 VPS 可以同时挂在 **2–3 家不同 CDN** 之后（若某运营商封锁 VK 或资源异常，用户在订阅中一键即可切换到 Yandex 或 EdgeCenter）：

```bash
# 添加第 2 个 CDN 前端（订阅中将新增独立的 'DE Обход БС · Yandex CDN'）
sudo easy-remna whitelist cdn-add \
  --provider yandex \
  --domain cdn-ya.example.com

# 添加第 3 个 CDN 前端，自定义名称并启用非对称 split download
# （上行 POST 走 EdgeCenter，下行 GET 经 VK CDN 返回！）
sudo easy-remna whitelist cdn-add \
  --provider edgecenter \
  --domain cdn-ec.example.com \
  --download-domain cdn-a1b2.example.com \
  --remark "DE Обход БС · Split EC+VK"

# 查看所有 CDN 前端及订阅节点列表
sudo easy-remna whitelist cdn-list
sudo easy-remna whitelist sub-preview

# 移除不需要的 CDN（自动从订阅中清理其 Host！）
sudo easy-remna whitelist cdn-remove cdn-ec.example.com
```

---

## 9. 步骤 6 — 节省付费 CDN 流量（独立分组）

默认情况下，`VLESS-XHTTP-CDN-IN` 会加入 `Default-Squad` — **所有**用户都会立即获得该独立节点。

如果您希望**仅向特定用户**开放付费俄罗斯 CDN：

```bash
sudo easy-remna whitelist enable \
  --mode cdn \
  --cdn-provider vk \
  --cdn-domain cdn-a1b2.example.com \
  --separate-squad
```

变更效果：
- `Default-Squad` **仅保留**直连节点 `DE XHTTP` 和 `DE Hysteria2`。
- 自动创建独立的 Internal Squad **`Whitelist-Bypass`**，包含 `VLESS-XHTTP-CDN-IN` 入站。
- 在 **Remnawave Panel → Users → 目标用户 → Internal Squads** 中勾选 **`Whitelist-Bypass`** — 用户刷新订阅后即可看到 `DE Обход БС · VK CDN`。

恢复为全员可见：

```bash
sudo easy-remna whitelist enable --mode cdn --cdn-provider vk --cdn-domain cdn-a1b2.example.com --all-users
```

---

## 10. 故障排查与常见错误

| 现象 / 错误 | 原因 | 解决方法 |
|---|---|---|
| 客户端报 `HTTP 403` / `404` / `421 Misdirected Request` | 客户端在 `Host` 中发送了源站域名而非 CDN 域名 | 检查 Remnawave Panel → Hosts：白名单 Host 的 `address`、`sni` 和 `host` 均须填写 **CDN 域名**（`cdn-a1b2.example.com`），而非 `origin.example.com`。重新执行 `sudo easy-remna whitelist apply`。 |
| `cdn-test` 显示 `X-Cache: HIT` 或隧道 1 秒后卡死 | CDN 缓存了 XHTTP 路径或对响应启用了压缩 | 在 CDN 控制台为 `<WL_CDN_XHTTP_PATH>*` 添加规则 → **不缓存（`TTL = 0`）**，关闭 **Gzip / Brotli** 与 **Slicing**。 |
| 启用 `--origin-secret` 后 XHTTP 路径返回 `HTTP 404` | CDN 未向源站透传 `X-Edge-xxxx` 密钥请求头 | 通过 `sudo easy-remna whitelist cdn-guide` 核对精确的头名称与值，并在 CDN 控制台的 **Origin Request Headers** 中添加（或用 `--no-origin-secret` 关闭）。 |
| CDN 返回 `HTTP 502` / `525` / SSL 错误 | CDN 通过 IP 回源或 SNI 不匹配 | 在 CDN 控制台将 Origin 设为 **`<MAIN_DOMAIN>`**（填域名而非 IP！），协议 **HTTPS (443)**，SSL 模式 **Full (strict)**。 |
| **所有**经 CDN 连接的客户端突然中断 | CDN 新增了边缘 IP 并被 `fail2ban` 误封 | 执行 `sudo easy-remna whitelist update-cdn-ips` 并检查 `sudo easy-remna fail2ban status`。必要时运行 `sudo easy-remna fail2ban unban <IP>`。*（CIDR 也会通过 `easy-remna-autoupdate.timer` 每日自动更新。）* |
| 白名单模式下无法解析自定义域名 `cdn.example.com` | 运营商封锁了 `1.1.1.1` / DoH | 刷新客户端模板（`sudo easy-remna whitelist apply`）— CDN 域名会自动走 `77.88.8.8` 且不加 `!geoip:ru`。若连非 `.ru` DNS 也被拦截，请改用 CDN 提供的 `.ru` 技术域名。 |
| 订阅中仍残留已删除的旧 CDN | 客户端未刷新订阅或 Host 未同步 | 执行 `sudo easy-remna whitelist apply`（自动删除/停用过期白名单 Host），然后在客户端刷新订阅。 |
| 付费 CDN 流量消耗过大 | 用户一直挂着 `DE Обход БС · ...` 节点 | 使用 `--separate-squad` 将 CDN 迁入独立分组（`Whitelist-Bypass`），并提醒用户仅在白名单期间切换。 |
