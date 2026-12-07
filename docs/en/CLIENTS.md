[🇷🇺 Русский](../CLIENTS.md) · **🇬🇧 English** · [🇮🇷 فارسی](../fa/CLIENTS.md) · [🇨🇳 简体中文](../zh-CN/CLIENTS.md) · [⬅ README](../../README.en.md)

# Client Setup Guide: Connecting on Any Device

This guide explains how to add a **Remnawave** (`easy-remna`) subscription to client apps on **iOS, Android, Windows, macOS, and Linux**, how to choose the right connection (standard vs. whitelist bypass), and how to verify routing.

---

## Table of Contents

1. [Which App to Choose](#1-which-app-to-choose)
2. [Which Connection to Pick](#2-which-connection-to-pick)
3. [Step-by-Step App Setup](#3-step-by-step-app-setup)
4. [How to Update a Subscription Under Whitelist Restrictions](#4-how-to-update-a-subscription-under-whitelist-restrictions)
5. [How to Verify Routing (RU / Foreign / MAX)](#5-how-to-verify-routing-ru--foreign--max)
6. [Ready-to-Send User Guide (Telegram)](#6-ready-to-send-user-guide-telegram)
7. [Frequently Asked Questions](#7-frequently-asked-questions)

---

## 1. Which App to Choose

`easy-remna` uses modern transports — **VLESS + XHTTP + TLS** (TCP 443) and **Hysteria2** (UDP 443). Older clients without XHTTP support **will not work**. Recommended apps:

| Platform | Recommended clients | XHTTP support | Hysteria2 support | Auto-routing from subscription |
|---|---|---|---|---|
| **iOS / iPadOS** | **Happ** *(recommended)*, Shadowrocket, Karing, V2Box | Yes | Yes | **Happ**: yes (`happ://routing/onadd/...`) |
| **Android** | **Happ** *(recommended)*, **v2rayNG** (latest release), Karing, FlClash | Yes | Yes | **Happ / v2rayNG / Karing**: yes |
| **Windows** | **Happ**, **v2rayN** (Xray-core 24.11+), Throne, FlClash, Clash Verge Rev | Yes | Yes | Yes (`XRAY_JSON` / `SINGBOX` / `MIHOMO`) |
| **macOS** | **Happ**, v2rayN, Karing, FlClash, Clash Verge Rev | Yes | Yes | Yes |
| **Linux** | **v2rayN**, Throne, FlClash, `xray` / `sing-box` CLI | Yes | Yes | Yes |

> Always update your app to the **latest version** (`Xray-core >= 24.11` / `25.x` or `sing-box >= 1.12`); otherwise `XHTTP packet-up` and native `Hysteria2` may fail to connect.

---

## 2. Which Connection to Pick

After importing the subscription, several server entries will appear in your app:

| Entry name in subscription | Transport | When to use |
|---|---|---|
| **`DE XHTTP`** | VLESS + XHTTP (`auto`, TCP 443) | **Everyday (primary)** — reliable on both Wi-Fi and mobile networks |
| **`DE Hysteria2`** | Hysteria2 (QUIC, UDP 443) | **Everyday (fast)** — lowest latency and highest throughput when your carrier doesn't throttle UDP |
| **`DE Обход БС · Anti-DPI`** *(if enabled)* | VLESS + XHTTP (`padding` + `xmux`) | When mobile connections stall after 16–20 KB (without a strict IP whitelist) |
| **`DE Обход БС · VK CDN`** *(or Yandex / EdgeCenter)* | VLESS + XHTTP (`packet-up` over CDN) | **Only when your carrier enables "whitelists"** and standard `XHTTP` / `Hysteria2` fail to open! |

*(Default bypass labels include `Обход БС`, meaning "Whitelist Bypass"; administrators can set custom names via `--remark`, e.g., `DE Bypass · VK CDN`.)*

> **Tip:** do not leave `DE Обход БС · <CDN>` enabled all the time — regular `DE XHTTP` and `DE Hysteria2` are faster and don't consume paid CDN bandwidth.

---

## 3. Step-by-Step App Setup

Open the **subscription URL** received from your administrator (`https://<sub-domain>/<prefix>/<shortUuid>`) in a browser (or copy it directly): the Remnawave subscription page provides one-click import buttons.

### Happ (iOS / Android / Windows / macOS) — Easiest Option

1. Install **Happ** from the App Store / Google Play / GitHub Releases.
2. Tap **`+`** → **Paste from clipboard**, or open the subscription URL in a browser and tap **Add to Happ**.
3. Routing (`MAX → BLOCK`, `RU → DIRECT`, everything else → `PROXY`) is applied **automatically** via subscription response headers (`routing-enable: 1`, `routing: happ://routing/onadd/...`).
   - *If rules didn't apply automatically:* your administrator can share the deep-link from `/opt/easy-remna/client-templates/happ-routing-deeplink.txt` — simply open the `happ://routing/onadd/...` link on your phone and confirm.
4. Select **`DE XHTTP`** or **`DE Hysteria2`** and tap Connect.

### v2rayNG (Android)

1. Install the latest version of **v2rayNG** (GitHub `2dust/v2rayNG` or Google Play).
2. Open **`≡` → Subscription group setting → `+`** → paste the subscription URL → save.
3. On the home screen, tap **`⋮` → Update subscription**.
4. Select a server (`DE XHTTP` / `DE Hysteria2` / `DE Обход БС · ...`) and tap **`V` (Connect)**.
5. For client-side routing: select the **`RU-Direct-Block-MAX (Xray)`** template in your Remnawave subscription (also stored on the server at `/opt/easy-remna/client-templates/xray-client.json`).

### v2rayN (Windows / macOS / Linux)

1. Download the latest **v2rayN** (`2dust/v2rayN`) and update **Xray-core** (*Check update → Xray*).
2. Go to **Subscription group → Add** → paste the subscription URL → **Update subscription**.
3. At the bottom, choose **System Proxy** *(browsers/apps only)* or **Enable Tun** *(all system traffic; requires administrator privileges)*.
4. Select `DE XHTTP` / `DE Hysteria2` → press `Enter`.

### Karing / Sing-box (SFI / SFA) / Hiddify / Throne

1. Add the subscription URL (*Add Profile → URL*).
2. Remnawave automatically serves a **Sing-box 1.12+**-compatible profile (`RU-Direct-Block-MAX (Singbox)`, with `rule_set` for RU and `action: reject` for MAX).
3. Enable automatic subscription updates (e.g., every 12–24 hours) so newly added backup CDN connections show up automatically.

### FlClash / Clash Verge Rev / Mihomo

1. Go to **Profiles → New / Import URL** → paste the subscription URL.
2. Activate the profile (uses the **`RU-Direct-Block-MAX (Mihomo)`** template).
3. Under **Proxies → `PROXY`**, select `DE XHTTP`, `DE Hysteria2`, or the desired `DE Обход БС · ...` entry.

> **For administrators:** all generated client templates are stored on the server in `/opt/easy-remna/client-templates/`:
> - `xray-client.json`
> - `singbox-client.json`
> - `mihomo-client.yaml`
> - `happ-routing.json` and `happ-routing-deeplink.txt`
> - `whitelist-xhttp-extra.json` and `whitelist-cdn-fronts-extra.json`
> - `whitelist-bs-connections.txt` (ready-to-use `vless://` bypass connection templates)

---

## 4. How to Update a Subscription Under Whitelist Restrictions

If your mobile carrier has already enforced a strict whitelist and the primary subscription link `https://<SUB_DOMAIN>/...` fails to load:

- If your administrator enabled the **CDN subscription mirror** (`--proxy-sub`), replace only the domain part with the CDN domain:
  ```text
  Before: https://<SUB_DOMAIN>/<SUB_PREFIX>/<shortUuid>
  After:  https://<CDN_DOMAIN>/<SUB_PREFIX>/<shortUuid>
  ```
- If the mirror is not enabled, connect first using a previously saved `DE Обход БС · ...` entry (or over home Wi-Fi), and then tap **Update subscription**.

---

## 5. How to Verify Routing (RU / Foreign / MAX)

After connecting, open in a browser (or check with `curl`):

1. **Foreign service** (e.g., `https://ifconfig.me` or `https://ipinfo.io`) → should display your **foreign VPS IP** (e.g., `DE`).
2. **Russian service** (e.g., `https://2ip.io`, Gosuslugi, Russian banks) → should display your **normal Russian IP** (traffic goes `DIRECT`, bypassing the VPN).
3. **MAX messenger** (`max.ru`, `oneme.ru`) → **must NOT open** (blocked by rule #1 and DNS blackhole `0.0.0.0` on the client, as well as rule #1 on the server).
4. **Decoy website check** (opening the VPS main domain in a browser) → displays a normal multi-page website without asking for a login or password (over both HTTPS and HTTP/3).

---

## 6. Ready-to-Send User Guide (Telegram)

Copy and fill in your subscription link:

```text
🔐 VPN Setup (Quick Guide)

1. Install an app (we recommend Happ):
   • iOS / Android / Windows / macOS: Happ (latest version)
   • Alternatives: v2rayNG (Android), v2rayN (PC), Karing, FlClash

2. Add your personal subscription (do NOT share it with others):
   👉 https://<SUB_DOMAIN>/<SUB_PREFIX>/<shortUuid>

3. Which server to pick:
   • DE XHTTP / DE Hysteria2 — use EVERY DAY (fast and stable).
   • DE Обход БС · ... (Whitelist Bypass) — turn on ONLY when your mobile carrier activates whitelists and normal servers stop working.

4. Russian websites, banks, and Gosuslugi connect directly (no need to turn off the VPN).

5. If the server list won't update during whitelist restrictions, use the backup link:
   👉 https://<CDN_DOMAIN>/<SUB_PREFIX>/<shortUuid>
```

---

## 7. Frequently Asked Questions

- **Why won't `Hysteria2` connect on mobile data / office Wi-Fi?** — Some carriers and corporate networks block UDP 443. Switch to **`DE XHTTP`** (TCP 443).
- **Why does `XHTTP` connect, but sites never finish loading / stall at 16 KB?** — Switch to **`DE Обход БС · Anti-DPI`** or **`DE Обход БС · <CDN>`**.
- **A Russian banking app won't open with the VPN enabled.** — Update the subscription and make sure the `RU-Direct-Block-MAX` routing profile is active (in Happ, verify that Routing is enabled in settings).
- **Error `unsupported network: xhttp` / `unknown transport`.** — Your app is outdated. Update Happ / v2rayNG / v2rayN / Sing-box to the latest release.
- **No `DE Обход БС · CDN` entry in my server list.** — Refresh the subscription. If it is still missing, your administrator may restrict CDN access to the separate `Whitelist-Bypass` squad — contact your admin.
