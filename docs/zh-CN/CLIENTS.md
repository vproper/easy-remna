[🇷🇺 Русский](../CLIENTS.md) · [🇬🇧 English](../en/CLIENTS.md) · [🇮🇷 فارسی](../fa/CLIENTS.md) · **🇨🇳 简体中文** · [⬅ README](../../README.zh-CN.md)

# 客户端使用指南：在任意设备上连接

本指南介绍如何在 **iOS、Android、Windows、macOS 和 Linux** 上将 **Remnawave**（`easy-remna`）订阅导入客户端应用，如何选择节点（日常直连 vs 白名单绕过），以及如何验证分流规则是否生效。

---

## 目录

1. [选择哪款客户端](#1-选择哪款客户端)
2. [在列表中选择哪个节点](#2-在列表中选择哪个节点)
3. [各客户端分步配置](#3-各客户端分步配置)
4. [在“白名单”模式下更新订阅](#4-在白名单模式下更新订阅)
5. [如何验证分流（俄罗斯 / 境外 / MAX）](#5-如何验证分流俄罗斯--境外--max)
6. [可直接发送给用户的说明模板（Telegram）](#6-可直接发送给用户的说明模板telegram)
7. [用户常见问题](#7-用户常见问题)

---

## 1. 选择哪款客户端

`easy-remna` 使用现代传输协议 **VLESS + XHTTP + TLS**（TCP 443）与 **Hysteria2**（UDP 443）— 不支持 XHTTP 的旧版客户端**无法连接**。推荐应用如下：

| 平台 | 推荐客户端 | 支持 XHTTP | 支持 Hysteria2 | 订阅自动下发分流 |
|---|---|---|---|---|
| **iOS / iPadOS** | **Happ** *（推荐）*、Shadowrocket、Karing、V2Box | 是 | 是 | **Happ**：支持（`happ://routing/onadd/...`） |
| **Android** | **Happ** *（推荐）*、**v2rayNG**（最新版）、Karing、FlClash | 是 | 是 | **Happ / v2rayNG / Karing**：支持 |
| **Windows** | **Happ**、**v2rayN**（Xray-core 24.11+）、Throne、FlClash、Clash Verge Rev | 是 | 是 | 支持（`XRAY_JSON` / `SINGBOX` / `MIHOMO`） |
| **macOS** | **Happ**、v2rayN、Karing、FlClash、Clash Verge Rev | 是 | 是 | 支持 |
| **Linux** | **v2rayN**、Throne、FlClash、`xray` / `sing-box` CLI | 是 | 是 | 支持 |

> 请始终将客户端更新至**最新版本**（内核需 `Xray-core >= 24.11` / `25.x` 或 `sing-box >= 1.12`），否则 `XHTTP packet-up` 和原生 `Hysteria2` 可能无法连接。

---

## 2. 在列表中选择哪个节点

导入订阅后，客户端内会出现多个节点*（注：`Обход БС` 为默认生成的俄语标识，意为“白名单绕过”；管理员可通过 `--remark` 自定义名称）*：

| 订阅中的默认名称 | 传输协议 | 适用场景 |
|---|---|---|
| **`DE XHTTP`** | VLESS + XHTTP（`auto`，TCP 443） | **日常主力** — 稳定可靠，适合 Wi-Fi 与移动网络 |
| **`DE Hysteria2`** | Hysteria2（QUIC，UDP 443） | **日常高速** — 若运营商未拦截 UDP，延迟最低、速度最快 |
| **`DE Обход БС · Anti-DPI`** *（若已启用）* | VLESS + XHTTP（`padding` + `xmux`） | 移动网络下连接在传输 16–20 KB 后“卡死”时使用（非严格白名单） |
| **`DE Обход БС · VK CDN`** *（或 Yandex / EdgeCenter）* | VLESS + XHTTP（经 CDN 的 `packet-up`） | **仅在运营商开启“白名单”（БС）且常规 `XHTTP` / `Hysteria2` 无法连接时使用！** |

> **提示：** 请勿长期挂着 `DE Обход БС · <CDN>` — 常规的 `DE XHTTP` 和 `DE Hysteria2` 速度更快，且不消耗付费 CDN 流量。

---

## 3. 各客户端分步配置

在浏览器中打开管理员提供的**订阅链接**（格式如 `https://<sub-domain>/<prefix>/<shortUuid>`），或直接复制链接：Remnawave 订阅页会显示一键导入按钮。

### Happ（iOS / Android / Windows / macOS）— 最简单的方式

1. 从 App Store / Google Play / GitHub Releases 安装 **Happ**。
2. 点击 **`+`** → **“从剪贴板粘贴”** *（Paste from clipboard）*，或在浏览器打开订阅链接后点击 **Add to Happ**。
3. 分流规则（`MAX → BLOCK`、`RU → DIRECT`，其余 → `PROXY`）会通过订阅响应头**自动拉取**（`routing-enable: 1`、`routing: happ://routing/onadd/...`）。
   - *如果规则未自动生效：* 管理员可发送服务器文件 `/opt/easy-remna/client-templates/happ-routing-deeplink.txt` 中的深度链接 — 在手机上打开 `happ://routing/onadd/...` 并确认添加即可。
4. 选择 **`DE XHTTP`** 或 **`DE Hysteria2`**，点击连接按钮。

### v2rayNG（Android）

1. 安装最新版 **v2rayNG**（GitHub `2dust/v2rayNG` 或 Google Play）。
2. 打开菜单 **`≡` → 订阅分组设置 → `+`** → 粘贴订阅 URL → 保存。
3. 返回主界面，点击 **`⋮` → 更新订阅**。
4. 选择节点（`DE XHTTP` / `DE Hysteria2` / `DE Обход БС · ...`），点击 **`V`（连接）**。
5. 客户端分流：在 Remnawave 订阅中选择 **`RU-Direct-Block-MAX (Xray)`** 模板（服务器端对应文件为 `/opt/easy-remna/client-templates/xray-client.json`）。

### v2rayN（Windows / macOS / Linux）

1. 下载最新版 **v2rayN**（`2dust/v2rayN`）并更新 **Xray-core** 内核（*检查更新 → Xray*）。
2. 打开 **订阅分组 → 添加** → 粘贴订阅 URL → **更新订阅**。
3. 在底部选择 **系统代理（System Proxy）** *（仅浏览器/遵循代理的应用）* 或 **开启 Tun（Enable Tun）** *（接管整机流量，需管理员权限）*。
4. 选择 `DE XHTTP` / `DE Hysteria2` → 按 `Enter` 激活。

### Karing / Sing-box（SFI / SFA）/ Hiddify / Throne

1. 添加订阅链接（*Add Profile → URL*）。
2. Remnawave 会自动下发兼容 **Sing-box 1.12+** 的配置文件（`RU-Direct-Block-MAX (Singbox)`，含俄罗斯 `rule_set` 以及针对 MAX 的 `action: reject`）。
3. 建议开启订阅自动更新（例如每 12–24 小时一次），以便自动获取新增的备用 CDN 节点。

### FlClash / Clash Verge Rev / Mihomo

1. 进入 **Profiles → New / Import URL** → 粘贴订阅链接。
2. 激活配置文件（对应模板 **`RU-Direct-Block-MAX (Mihomo)`**）。
3. 在 **Proxies → `PROXY`** 中选择 `DE XHTTP`、`DE Hysteria2` 或所需的 `DE Обход БС · ...` 节点。

> **管理员说明：** 所有生成的客户端模板均保存在服务器的 `/opt/easy-remna/client-templates/` 目录下：
> - `xray-client.json`
> - `singbox-client.json`
> - `mihomo-client.yaml`
> - `happ-routing.json` 与 `happ-routing-deeplink.txt`
> - `whitelist-xhttp-extra.json` 与 `whitelist-cdn-fronts-extra.json`
> - `whitelist-bs-connections.txt`（现成的白名单绕过 `vless://` 模板）

---

## 4. 在“白名单”模式下更新订阅

如果运营商已经启用白名单限制，导致主订阅链接 `https://<SUB_DOMAIN>/...` 无法打开：

- 若管理员已启用 **CDN 订阅镜像**（`--proxy-sub`），只需将链接中的域名替换为 CDN 域名：
  ```text
  原链接：https://<SUB_DOMAIN>/<SUB_PREFIX>/<shortUuid>
  新链接：https://<CDN_DOMAIN>/<SUB_PREFIX>/<shortUuid>
  ```
- 若未启用镜像 — 请先连接已保存在本地的 `DE Обход БС · ...` 节点（或切换至家庭 Wi-Fi），然后再点击**“更新订阅”**。

---

## 5. 如何验证分流（俄罗斯 / 境外 / MAX）

连接成功后，在浏览器（或通过 `curl`）中依次访问以下地址：

1. **境外服务**（例如 `https://ifconfig.me` 或 `https://ipinfo.io`）→ 应显示**境外 VPS 的 IP**（如 `DE`）。
2. **俄罗斯服务**（例如 `https://2ip.io`、Gosuslugi、俄罗斯银行网站）→ 应显示**您原本的本地 IP**（流量走 `DIRECT` 直连，不经过 VPN）。
3. **MAX 即时通讯**（`max.ru`、`oneme.ru`）→ **应无法打开**（客户端第 1 条规则 + DNS 黑洞 `0.0.0.0` 拦截，同时服务端第 1 条规则亦拦截）。
4. **伪装站点检查**（在浏览器直接访问 VPS 主域名）→ 应显示正常的多页面网站，无账号密码弹窗（HTTPS 与 HTTP/3 均可正常打开）。

---

## 6. 可直接发送给用户的说明模板（Telegram）

复制以下文本并替换您的订阅链接：

```text
🔐 VPN 连接快速指南

1. 安装客户端（推荐 Happ）：
   • iOS / Android / Windows / macOS：Happ（请更新至最新版）
   • 备选：v2rayNG（Android）、v2rayN（电脑）、Karing、FlClash

2. 导入您的专属订阅链接（请勿分享给他人）：
   👉 https://<SUB_DOMAIN>/<SUB_PREFIX>/<shortUuid>

3. 节点选择建议：
   • DE XHTTP / DE Hysteria2 — 日常使用（高速、稳定）。
   • DE Обход БС · ... — 仅在移动网络开启“白名单”且常规节点无法连接时开启。

4. 俄罗斯本地网站、银行与政务服务默认直连（无需关闭 VPN）。

5. 若在“白名单”模式下无法刷新节点列表，请使用备用订阅链接：
   👉 https://<CDN_DOMAIN>/<SUB_PREFIX>/<shortUuid>
```

---

## 7. 用户常见问题

- **为什么在移动网络或公司 Wi-Fi 下 `Hysteria2` 连不上？** — 部分运营商或企业网络会封锁 UDP 443。请切换为 **`DE XHTTP`**（TCP 443）。
- **为什么 `XHTTP` 已连接但网页打不开，或在 16 KB 处“卡住”？** — 请切换为 **`DE Обход БС · Anti-DPI`** 或 **`DE Обход БС · <CDN>`**。
- **开启 VPN 后打不开俄罗斯银行 App/网页。** — 请刷新订阅，并确认客户端已启用 `RU-Direct-Block-MAX` 分流规则（在 Happ 中检查设置里的 Routing 是否已打开）。
- **提示 `unsupported network: xhttp` / `unknown transport` 错误。** — 客户端版本过旧。请将 Happ / v2rayNG / v2rayN / Sing-box 更新至最新版本。
- **列表里没有 `DE Обход БС · CDN` 节点。** — 请先刷新订阅。如果依然没有，可能是管理员通过独立分组 `Whitelist-Bypass` 按需分配 CDN 节点，请联系管理员开启。
