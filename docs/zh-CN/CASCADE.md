[🇷🇺 Русский](../CASCADE.md) · [🇬🇧 English](../en/CASCADE.md) · [🇮🇷 فارسی](../fa/CASCADE.md) · **🇨🇳 简体中文** · [⬅ README](../../README.zh-CN.md)

# 分步指南：级联中转、俄罗斯入口桥与自动故障转移（`Entry → [Mid] → Exit`）

本指南介绍如何将**两台及以上的 VPS** 串联为级联中转链路，部署用于绕过严格 L3/L4“白名单”的**俄罗斯入口中转桥**，搭建**多跳中转**（`Entry → Mid → Exit`），以及启用带**自动故障转移的负载均衡**（`leastPing` / `leastLoad`）。

所有节点间连接均**严格使用 443 端口** — `VLESS + XHTTP + TLS`（TCP 443）或 `Hysteria2`（UDP 443），**完全不使用 Reality**。

---

## 目录

1. [方案对比：俄罗斯入口桥（级联）还是单台 VPS + CDN？](#1-方案对比俄罗斯入口桥级联还是单台-vps--cdn)
2. [架构与服务器角色](#2-架构与服务器角色)
3. [场景 1 — 经典俄罗斯入口桥（`Entry → Exit`）](#3-场景-1--经典俄罗斯入口桥entry--exit)
4. [场景 2 — 负载均衡与自动故障转移（2 台及以上 Exit）](#4-场景-2--负载均衡与自动故障转移2-台及以上-exit)
5. [场景 3 — 多跳中转（`Entry → Mid → Exit`）](#5-场景-3--多跳中转entry--mid--exit)
6. [分布式面板（远程 `exit` / `entry` / `mid` 节点）](#6-分布式面板远程-exit--entry--mid-节点)
7. [级联管理速查表](#7-级联管理速查表)
8. [故障排查与常见错误](#8-故障排查与常见错误)

---

## 1. 方案对比：俄罗斯入口桥（级联）还是单台 VPS + CDN？

| 对比维度 | 单台境外 VPS + CDN（[`docs/zh-CN/CDN-SETUP.md`](CDN-SETUP.md)） | 级联：俄罗斯入口桥（`entry`）→ 境外 `exit` |
|---|---|---|
| 所需 VPS 数量 | **1**（境外） | **2+**（俄罗斯云服务器 + 境外 Exit） |
| 流量费用 | 按 CDN 套餐每 GB 计费（VK/Yandex/EdgeCenter） | VPS 固定月费（**大流量场景通常更划算**） |
| 客户端 UDP / Hysteria2 支持 | 不支持（仅 TCP HTTPS `packet-up`） | **支持**（同时支持 XHTTP TCP 443 与 Hysteria2 UDP 443） |
| 绕过严格 L3/L4 白名单能力 | 高（前提是 CDN 网段在白名单内） | **极高**（前提是俄罗斯云 IP 在白名单内） |
| 云 metadata 隔离（防 SSRF） | 已启用 | **已启用**（`169.254.0.0/16`、`100.64.0.0/10`、`fd00:ec2::254/128` → `BLOCK`） |

---

## 2. 架构与服务器角色

```mermaid
flowchart LR
    C["客户端"] -- "XHTTP packet-up / Hy2 (443)" --> E["Entry (俄罗斯云服务器 · ru-bridge)"]
    E -- "XHTTP + TLS fragment (TCP 443)" --> M["Mid (可选 · --via)"]
    M -- "XHTTP / Hy2 (443)" --> X1["Exit #1 (DE · 主出口)"]
    E -. "failover leastPing" .-> X2["Exit #2 (NL · 备用出口)"]
    X1 --> I["互联网 (MAX/RU → BLOCK)"]
    X2 --> I
```

- **`single`** — 在同一台服务器上运行 Remnawave 面板 + Subscription Page + 本地 `remnanode` 节点。
- **`panel`** — 仅运行面板与订阅页（不含 VPN 节点）。
- **`entry`** — 入口服务器（例如 Yandex Cloud / VK Cloud / Selectel / Cloud.ru / MTS / Timeweb）— 接收客户端连接并将流量转发至 `exit` / `mid`。
- **`mid`** — 中间跳服务器，用于 `Entry → Mid → Exit` 多跳链路。
- **`exit`** — 境外出口服务器，将流量送出至公网。

> **关于服务用户的重要说明：** 在带面板的 `exit` 上执行 `cascade export-token` 时，`easy-remna` 会通过 API 在 Remnawave 中创建一个**真实的服务用户**（`svc_<rand>`，无过期时间、无流量上限），而不是直接往 JSON 里硬写裸 UUID。因此面板同步用户时**绝不会覆盖或清除**级联连接！

---

## 3. 场景 1 — 经典俄罗斯入口桥（`Entry → Exit`）

### 步骤 1. 部署境外 **Exit** 服务器

在境外 VPS 上安装 `easy-remna`（若面板部署于此选 `single`，若面板独立部署则选 `exit`）：

```bash
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash
```

安装完成后，在 **Exit** 服务器上签发配对令牌 `er-exit://...`：

```bash
# 方案 A：节点间走 VLESS + XHTTP + TLS (TCP 443) — 搭配 TLS fragment 最稳健
sudo easy-remna cascade export-token xhttp de1

# 方案 B：节点间走 Hysteria2 (UDP 443) — 若俄罗斯至 Exit 间未封锁 UDP，延迟最低
sudo easy-remna cascade export-token hysteria2 de1

# 方案 C：若 Exit 已启用 CDN packet-up 路径，可直接导出该路径
sudo easy-remna cascade export-token xhttp de1 --cdn
```

*（如果 Exit 上没有本地面板，脚本会提示手动输入 Remnawave 面板中服务用户的 `vlessUuid` 或 `trojanPassword`。）*

复制生成的 **`er-exit://eyJ2Ijox...`** 字符串（请妥善保管 — 其中包含域名、路径与 UUID！）。

---

### 步骤 2. 部署入口 **Entry** 服务器（俄罗斯云）

在俄罗斯服务器上运行安装向导：

```bash
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash
```

在向导中依次选择：
1. **角色：** `2`（**`entry`**）*（如果希望把面板直接装在这台机器上可选 `single`，但出于安全考虑建议将面板放在境外！）*。
2. **域名：** 作为俄罗斯入口桥时，允许使用 `.ru` / `.рф` 域名（便于 SNI 命中白名单 — 向导会自动为 `entry` 角色放行）。
3. **白名单 / DPI 绕过：** 向导会自动识别俄罗斯/云厂商 ASN，并推荐 **`4`（`ru-bridge`）**：
   - 将 XHTTP 切换为 **`mode=packet-up`**；
   - 开启 **`xPaddingBytes` + `xmux`**；
   - 在 `Entry → Exit` 链路启用 **TLS ClientHello `fragment`** *（仅作用于 TCP XHTTP，不会破坏 UDP Hysteria2！）*；
   - 拦截云厂商 metadata IP（`169.254.0.0/16`、`100.64.0.0/10`、`fd00:ec2::254/128`）。
4. **第 7 步（级联）：** 直接在向导中粘贴 **`er-exit://...`** 令牌 — 全程自动完成对接！

---

### 步骤 3. 或在安装后手动绑定 Exit 令牌

在 **Entry** 服务器上执行：

```bash
# 通过令牌添加 Exit（可添加多个！）
sudo easy-remna cascade add --token "er-exit://eyJ2Ijox..."

# 查看列表（密钥会自动脱敏！）
sudo easy-remna cascade list

# 生成配置、通过 'xray run -test' 校验并应用
sudo easy-remna cascade apply

# 测试 Exit 服务器的网络连通性
sudo easy-remna cascade test
```

> 如果 `entry` 上没有本地面板 API Token，`cascade apply` 会将校验通过的 Xray JSON 保存至 **`/etc/easy-remna/xray-cascade-profile.json`** — 请将其上传到 **Remnawave Panel → Config Profiles** 并绑定给您的 `entry` 节点！

---

### 步骤 4.（可选）不使用令牌手动添加

```bash
sudo easy-remna cascade add \
  --tag exit-de-1 \
  --protocol xhttp \
  --address exit-de.example.com \
  --port 443 \
  --sni exit-de.example.com \
  --uuid "11111111-2222-3333-4444-555555555555" \
  --path "/chunks/abcd1234-567890abcdef" \
  --mode packet-up \
  --download-domain "dl.example.com"
```

---

## 4. 场景 2 — 负载均衡与自动故障转移（2 台及以上 Exit）

只需在 `Entry` 上添加**两个或更多** Exit 节点：

```bash
sudo easy-remna cascade add --token "er-exit://<TOKEN_DE>" --tag exit-de
sudo easy-remna cascade add --token "er-exit://<TOKEN_NL>" --tag exit-nl
sudo easy-remna cascade add --token "er-exit://<TOKEN_FI>" --tag exit-fi

# 选择负载均衡策略
sudo easy-remna cascade strategy leastPing

# 应用并测试
sudo easy-remna cascade apply
sudo easy-remna cascade test
```

可选策略：

| 策略 | 工作方式 | 自动健康检查（`observatory`） |
|---|---|---|
| **`leastPing`** *（默认）* | 优先选择延迟最低的 Exit；宕机时自动切换至可用节点 | **是**（每 `60s` 请求一次 `generate_204`） |
| **`leastLoad`** | 综合最低延迟与稳定性分担流量（选取最优 3 个节点） | **是** |
| **`roundRobin`** | 按顺序轮询将新连接分配给所有 Exit | 否 |
| **`random`** | 每次连接随机选择一个 Exit | 否 |

如需调整 `probe_url` 与 `probe_interval`，可编辑 `/etc/easy-remna/cascade-upstreams.json`（修改后执行 `sudo easy-remna cascade apply`）。

---

## 5. 场景 3 — 多跳中转（`Entry → Mid → Exit`）

若需双层中转（例如 `俄罗斯 → 哈萨克斯坦/土耳其 → 荷兰`），可通过 **`--via <tag>`** 参数调用 Xray 的 `sockopt.dialerProxy`：

```bash
# 1. 在 Mid 服务器导出令牌，并在 Entry 上添加为 'mid-kz'：
sudo easy-remna cascade add --token "er-exit://<TOKEN_MID>" --tag mid-kz

# 2. 在 Exit 服务器导出令牌，并在 Entry 上指定经由 'mid-kz' 转发：
sudo easy-remna cascade add --token "er-exit://<TOKEN_EXIT>" --tag exit-nl --via mid-kz

# 3. 应用配置（Entry 会自动识别 'mid-kz' 为中间跳、'exit-nl' 为最终出口 leaf！）
sudo easy-remna cascade apply
```

> 当 `WL_FRAGMENT=true` 开启时，TLS 分片（`FRAGMENT-OUT`）会自动**仅挂载在第一跳 TCP 出站**（`mid-kz`）上，不会与后续跳数的 `--via` 发生冲突！

---

## 6. 分布式面板（远程 `exit` / `entry` / `mid` 节点）

默认情况下，`easy-remna` 在 UFW 中保持 `NODE_PORT`（`18000–58999` 随机端口）**关闭**。要让远程 Remnawave 面板管理该节点：

1. 在 **Remnawave Panel → Nodes → Add Node** 中创建节点并复制 **`SECRET_KEY`**。
2. 在远程节点安装（`wizard` / `install`）时填入 `SECRET_KEY` 及面板服务器 IP。
3. 或在安装后**仅对面板的单个 IP** 放行 `NODE_PORT`：
   ```bash
   sudo easy-remna firewall allow-panel <PANEL_IP> [NODE_PORT]
   ```
   该规则保存在 `/etc/easy-remna/allowed-panel-ips.list` 中，在执行 `easy-remna firewall apply` 或重启服务器后依然**持久化保留**。

---

## 7. 级联管理速查表

```bash
# 在 Exit / Mid 上：
sudo easy-remna cascade export-token xhttp [名称] [--cdn]
sudo easy-remna cascade export-token hysteria2 [名称]

# 在 Entry 上：
sudo easy-remna cascade list
sudo easy-remna cascade add --token "er-exit://..." [--tag my-exit] [--via mid-tag]
sudo easy-remna cascade remove <tag>
sudo easy-remna cascade strategy <leastPing|leastLoad|random|roundRobin>
sudo easy-remna cascade apply
sudo easy-remna cascade test

# 也可通过交互式重配管理（第 6 项）：
sudo easy-remna reconfigure
```

---

## 8. 故障排查与常见错误

| 问题 | 原因 | 解决方法 |
|---|---|---|
| `cascade test` 显示 XHTTP/TCP 443 `FAIL` | TSPU 拦截了俄罗斯桥到 Exit 的直连，或 Exit 的 443 端口不可达 | 在 `Entry` 上执行 `curl -vI https://<exit-domain>/`。开启带 `--fragment` 的 `ru-bridge`（`sudo easy-remna whitelist enable --mode ru-bridge --fragment`）。 |
| `Entry → Exit` 原本正常，面板重启后客户端不通 | 在 `exit` 中手动填写了不存在于面板用户库中的 UUID | 在 Exit 上使用 `cascade export-token` 重新生成令牌（会在面板 `Default-Squad` 中创建 `svc_*` 服务用户）。 |
| `Entry` 通过 Hysteria2 连 `Exit` 丢包或无响应 | 运营商拦截了俄罗斯与境外机房之间的 UDP | 将节点间隧道改用 **`xhttp`**（TCP 443）；客户端到 `Entry` 这一段仍可保留 `Hysteria2` 与 `XHTTP`。 |
| 级联配置已生成，但流量仍从 `Entry` 直接出去 | 无本地面板的远程 `Entry` 节点尚未将 JSON 上传至 Config Profiles | 将 `/etc/easy-remna/xray-cascade-profile.json` 复制到 **Remnawave Panel → Config Profiles** 并绑定至 `Entry` 节点。 |
| `Exit` 上的 `fail2ban` 封禁了 `Entry` 中转桥的 IP | 错误请求过多或使用了旧的 XHTTP 路径 | 在 **Exit** 上执行：`sudo easy-remna fail2ban whitelist <ENTRY_IP>`。 |
| 需要在 `Entry` 与 `Exit` 间的 Hysteria2 启用 `Salamander` | 链路拦截了 QUIC 协议头 | 运行 `easy-remna whitelist enable --mode anti-dpi --salamander`*（注意：这会使浏览器无法在 UDP 443 上看到 HTTP/3 伪装站点，TCP HTTPS 伪装站点不受影响）*。`export-token hysteria2` 会自动携带密码。 |
