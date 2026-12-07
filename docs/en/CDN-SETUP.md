[🇷🇺 Русский](../CDN-SETUP.md) · **🇬🇧 English** · [🇮🇷 فارسی](../fa/CDN-SETUP.md) · [🇨🇳 简体中文](../zh-CN/CDN-SETUP.md) · [⬅ README](../../README.en.md)

# Step-by-Step Guide: Configuring a CDN for Whitelist Bypass from a Single Foreign VPS

This guide explains how to set up a **separate whitelist-bypass `connection`** in your Remnawave subscription using a **single foreign VPS** and your own CDN resource (VK Cloud CDN, Yandex Cloud CDN, EdgeCenter, Selectel, Gcore, Cloudflare, Fastly, AWS CloudFront, or any custom reverse proxy) — **without a second Russian server and without Reality**.

---

## Table of Contents

1. [How It Works](#1-how-it-works)
2. [How It Appears in the User's Subscription](#2-how-it-appears-in-the-users-subscription)
3. [Prerequisites and Honest Limitations](#3-prerequisites-and-honest-limitations)
4. [Step 1 — Enabling CDN Mode on the Server](#4-step-1--enabling-cdn-mode-on-the-server)
5. [Step 2 — Configuring Your CDN Dashboard](#5-step-2--configuring-your-cdn-dashboard)
   - [VK Cloud CDN (`vk`)](#vk-cloud-cdn-vk)
   - [Yandex Cloud CDN (`yandex`)](#yandex-cloud-cdn-yandex)
   - [EdgeCenter CDN (`edgecenter`)](#edgecenter-cdn-edgecenter)
   - [Selectel CDN (`selectel`)](#selectel-cdn-selectel)
   - [Gcore CDN (`gcore`)](#gcore-cdn-gcore)
   - [Cloudflare CDN (`cloudflare`)](#cloudflare-cdn-cloudflare)
   - [Fastly CDN (`fastly`)](#fastly-cdn-fastly)
   - [AWS CloudFront (`cloudfront`)](#aws-cloudfront-cloudfront)
   - [Custom CDN / Reverse Proxy (`custom`)](#custom-cdn--reverse-proxy-custom)
6. [Step 3 — Verifying the Setup (`cdn-test`)](#6-step-3--verifying-the-setup-cdn-test)
7. [Step 4 — Updating Client Subscriptions (Including Whitelist Mode)](#7-step-4--updating-client-subscriptions-including-whitelist-mode)
8. [Step 5 — Multiple CDNs and Cross-CDN Split](#8-step-5--multiple-cdns-and-cross-cdn-split)
9. [Step 6 — Saving Paid CDN Traffic (Separate Squad)](#9-step-6--saving-paid-cdn-traffic-separate-squad)
10. [Troubleshooting and Common Errors](#10-troubleshooting-and-common-errors)

---

## 1. How It Works

```mermaid
flowchart LR
    U["Client in RU (Happ · v2rayNG · Sing-box)"]
    subgraph NORMAL["Normal Mode (Direct, Free)"]
        D1["DE XHTTP · auto (TCP 443)"]
        D2["DE Hysteria2 · QUIC (UDP 443)"]
    end
    subgraph BS["Whitelist Mode (Separate Connection)"]
        CDN["Whitelisted CDN Front (VK · Yandex · EdgeCenter · HTTPS:443 · TTL=0)"]
        NGX["Nginx Origin on VPS (gzip off · no-store · Real-IP · opt. Origin-Verify)"]
        SOCK["VLESS-XHTTP-CDN-IN (xhttp-cdn.sock · mode=packet-up)"]
    end
    NET["Foreign Internet (MAX -> BLOCK · RU -> BLOCK)"]

    U --> D1 --> NET
    U --> D2 --> NET
    U -- "HTTPS GET/POST · SNI/Host: cdn.example.com" --> CDN
    CDN -- "HTTPS:443 · SNI: example.com" --> NGX --> SOCK --> NET
```

**Why `XHTTP packet-up` instead of WebSocket or Reality?**
- Many Russian CDNs disable `Upgrade: websocket` by default or throttle long-lived WS sessions. `XHTTP packet-up` uses **standard HTTP/1.1 `GET` + short `POST` chunks** and works through any L7 CDN with caching turned off.
- **Reality** cannot traverse CDNs at all and is strictly disallowed in `easy-remna`.
- The decoy site at `https://example.com/` continues to be served over **both HTTPS (TCP 443) and HTTP/3 (UDP 443)** without authentication.
- Your CDN front domains are automatically added to DNS exceptions in client templates (`77.88.8.8` without the `!geoip:ru` filter) so that a custom non-`.ru` CNAME domain still resolves to a whitelisted Russian edge IP under whitelist mode.

---

## 2. How It Appears in the User's Subscription

Enabling whitelist bypass **does not break or reroute** regular direct connections through a paid CDN. Instead, `easy-remna` creates **separate `Host` connections** in Remnawave Panel (automatically activating the `VLESS-XHTTP-CDN-IN` inbound on the node and passing `xhttpExtraParams`):

| Subscription entry | Inbound | Traffic path | When users should pick it |
|---|---|---|---|
| `DE XHTTP` | `VLESS-XHTTP-IN` | Direct to VPS (TCP 443, `auto`) | Every day (maximum speed, zero CDN cost) |
| `DE Hysteria2` | `HYSTERIA2-IN` | Direct to VPS (UDP 443, QUIC) | Every day (high speed on mobile networks) |
| `DE Обход БС · Anti-DPI` *(in `anti-dpi` mode or `--with-antidpi-conn`)* | `VLESS-XHTTP-IN` | Direct to VPS + `xPaddingBytes` + `xmux` | On 16–20 KB TCP freezes (no strict whitelist) |
| **`DE Обход БС · VK CDN`** | `VLESS-XHTTP-CDN-IN` | Via VK Cloud CDN (`packet-up`, `no-store`) | **When the carrier enforces whitelists!** |
| **`DE Обход БС · Yandex CDN`** *(if a 2nd CDN is added)* | `VLESS-XHTTP-CDN-IN` | Via Yandex Cloud CDN (`packet-up`, `no-store`) | Backup whitelist bypass |

> By default, the generated remark uses the Russian prefix `Обход БС` ("Whitelist Bypass"). You can customize it manually with `--remark "DE Bypass · VK"` (up to 35 characters).

Inspect the subscription connections and display ready-to-use `vless://` templates:

```bash
sudo easy-remna whitelist sub-preview
```

---

## 3. Prerequisites and Honest Limitations

- `easy-remna` is already installed on your foreign VPS with a valid **Let's Encrypt** certificate for the main domain (referred to below as `origin.example.com`).
- You have your own account with the chosen CDN provider (**comply with the provider's ToS/acceptable-use policy**).
- **Bandwidth billing:** Russian CDNs (`vk`, `yandex`, `edgecenter`, `selectel`) bill **per gigabyte** of egress traffic. Advise your users to pick the CDN entry **only when whitelists are active**, or restrict access selectively via a [separate `Whitelist-Bypass` squad](#9-step-6--saving-paid-cdn-traffic-separate-squad).
- **CDN domain:**
  - **Option A (recommended):** create a neutral subdomain such as `cdn-a1b2.example.com` (avoid words like `vpn`/`proxy`/`bypass`) and point a `CNAME` record to the technical domain issued by the CDN.
  - **Option B (no custom CNAME):** use the technical domain issued by the CDN itself (e.g., `cl-xxxxxx.edgecenter.ru` or the VK/Yandex/CloudFront hostname) and pass it to `--cdn-domain`. You do **not** need a Let's Encrypt certificate for that domain on your VPS because the CDN connects to your origin using SNI `origin.example.com`.
- A **"bare" foreign IP** without a CDN or a Russian entry bridge cannot bypass a strict L3/L4 carrier IP whitelist.

### Comparison of Supported CDN Presets

| ID | Provider | Region | Whitelist suitability | Auto CIDR updates | `scMaxEachPostBytes` |
|---|---|---|---|---|---|
| `vk` | **VK Cloud CDN** | RU | **High** | RIPEstat `AS47764`, `AS47541`, `AS211963` | `500 000` |
| `yandex` | **Yandex Cloud CDN** | RU | **High** | JSON + RIPEstat `AS200350` | `500 000` |
| `edgecenter` | **EdgeCenter CDN** | RU | **High** | Official API + RIPEstat `AS210756` | `500 000` |
| `selectel` | **Selectel CDN** | RU | **High** | RIPEstat `AS49505` | `500 000` |
| `gcore` | Gcore CDN | Global | Medium *(1 TB/mo free tier)* | Official API `api.gcore.com` | `750 000` |
| `cloudflare` | Cloudflare CDN | Global | Medium *(often throttled by TSPU)* | `ips-v4` / `ips-v6` | `1 000 000` |
| `fastly` | Fastly CDN | Global | Medium | Official API `api.fastly.com` | `750 000` |
| `cloudfront` | AWS CloudFront | Global | Medium *(1 TB/mo free tier)* | AWS `ip-ranges.json` | `750 000` |
| `custom` | Any custom CDN/proxy | Any | Depends on proxy | Manual (`--trusted-cidrs`) | `500 000` |

---

## 4. Step 1 — Enabling CDN Mode on the Server

### Option A — Interactive (Wizard / Reconfigure)

```bash
sudo easy-remna
# On an existing server, choose: 1 (Reconfigure) → 5 (Whitelist / DPI Bypass) → 3 (cdn)
```

The wizard asks for the provider (`1–9`), client CDN domain, whether to enable a **CDN subscription mirror**, who receives the separate connection (**all users** in `Default-Squad` or **selectively** in `Whitelist-Bypass`), and whether to add a secret **`Origin-Verify`** header.

### Option B — Single CLI Command

```bash
# Example for VK Cloud CDN (separate connection for all users + Origin-Verify + subscription mirror)
sudo easy-remna whitelist enable \
  --mode cdn \
  --cdn-provider vk \
  --cdn-domain cdn-a1b2.example.com \
  --origin-secret \
  --proxy-sub
```

Useful flags:
- `--remark "DE VK [Bypass]"` — custom connection name in the subscription.
- `--separate-squad` — place the CDN connection in a separate `Whitelist-Bypass` squad (default is `--all-users` = `Default-Squad`).
- `--origin-secret` — generate a secret `X-Edge-xxxx: <28 chars>` header; any direct request to the XHTTP path bypassing the CDN gets `404`.
- `--proxy-sub` — expose a subscription mirror at `https://<cdn-domain>/<SUB_PREFIX>/<shortUuid>` with `Cache-Control: no-store`.
- `--with-antidpi-conn` — also create a direct `DE Обход БС · Anti-DPI` connection (no CDN bandwidth spent).

Immediately afterward, `easy-remna` prints and saves a **personalized cheat sheet with exact values** in `/etc/easy-remna/cdn-guide-*.txt` (`chmod 600`). View it any time:

```bash
sudo easy-remna whitelist cdn-guide
```

---

## 5. Step 2 — Configuring Your CDN Dashboard

> **Golden rules for ALL CDNs:**
> 1. Origin: **`https://<MAIN_DOMAIN>:443`** (**HTTPS** protocol, SNI = `<MAIN_DOMAIN>`).
> 2. For path **`<WL_CDN_XHTTP_PATH>*`** (copy the exact path from `easy-remna whitelist cdn-guide`), you **MUST** set:
>    - CDN edge caching = **OFF / Do not cache (`TTL = 0`)**;
>    - Compression (Gzip / Brotli) = **OFF** (otherwise buffering breaks the `GET` stream);
>    - Allowed HTTP methods = **`GET`, `HEAD`, `POST`, `OPTIONS`**;
>    - Large-file slicing / segmented delivery = **OFF**.
> 3. If you enabled `--origin-secret`, add the exact `X-Edge-xxxx: <secret>` pair from `cdn-guide` under **Origin Request Headers**.
> 4. If you enabled `--proxy-sub`, add a **second rule** for **`/<SUB_PREFIX>/*`** with `TTL = 0` (do not cache).

> Nginx on your VPS **already** sends `gzip off;`, `Cache-Control: no-store, no-cache, must-revalidate, proxy-revalidate, max-age=0`, `Pragma: no-cache`, `Expires: 0`, and `X-Accel-Buffering: no`, and accepts both `<MAIN_DOMAIN>` and `<cdn-domain>` in `Host`.

---

### VK Cloud CDN (`vk`)

Dashboard: https://mcs.mail.ru/app/

1. Go to **CDN → CDN Resources → Create Resource**.
2. **Custom domain (CNAME):** enter your `cdn-a1b2.example.com` (after creation, add a `CNAME` record in your DNS pointing to the assigned `*.cdn...` hostname — or use the technical hostname directly as `--cdn-domain`).
3. **Origin:** select "Specify custom origin":
   - Origin address: `<MAIN_DOMAIN>` (NOT an IP address, so TLS SNI matches!).
   - Origin protocol: **HTTPS** (port `443`).
4. **Origin Host Header:** "Custom" → `<MAIN_DOMAIN>`.
5. **CDN SSL certificate:** enable HTTPS and issue a free **Let's Encrypt** certificate through VK Cloud (once the `CNAME` propagates in DNS).
6. **Caching Rules:** create a rule:
   - Path pattern: **`<WL_CDN_XHTTP_PATH>*`** (e.g., `/chunks/9a2f4b1c-8d3e0a7b5c1f*`).
   - CDN caching: **Do not cache (`TTL = 0`)**.
   - Browser caching: **Disabled / `0`**.
   - Ignore Set-Cookie / Query String: **Off** (query strings must be forwarded!).
   - Gzip / Brotli compression (if present in the rule): **Off**.
7. **HTTP methods & protocol:** enable **HTTP/2**, allow **`GET`, `HEAD`, `POST`, `OPTIONS`**.
8. *(If `--origin-secret` is enabled)* **Origin Request Headers:** add `X-Edge-xxxx` = `<secret>`.
9. *(If `--proxy-sub` is enabled)* Add a second rule for **`/<SUB_PREFIX>/*`** → **Do not cache (`TTL = 0`)**.
10. Wait 3–10 minutes for the configuration to roll out to VK Cloud edge nodes.

---

### Yandex Cloud CDN (`yandex`)

Dashboard: https://console.yandex.cloud/

1. Open **Cloud CDN → Origin groups → Create origin group**:
   - Origin domain: `<MAIN_DOMAIN>:443`.
2. Go to **CDN resources → Create resource**:
   - Content distribution domain: `cdn-a1b2.example.com` (create the `CNAME` record provided by Yandex CDN at your DNS provider).
   - Origin group: select the group created in step 1.
   - Origin protocol: **HTTPS** (`443`).
   - `Host` header: **Custom** → `<MAIN_DOMAIN>`.
3. **SSL tab:** issue a **Let's Encrypt** certificate via **Yandex Certificate Manager** (or upload your own) for `cdn-a1b2.example.com` and attach it to the resource.
4. **Rules tab → Create rule:**
   - Path pattern: **`<WL_CDN_XHTTP_PATH>*`**.
   - CDN server caching: **Do not cache (`0 sec`)**.
   - Browser caching: **0 sec**.
   - Compression (Content optimization → Gzip / Brotli): **Off**.
   - Allowed HTTP methods: **`GET`, `HEAD`, `POST`, `OPTIONS`**.
   - Query parameters: **Include / forward all**.
5. *(If `--origin-secret`)* **Origin request headers:** add `X-Edge-xxxx: <secret>`.
6. *(If `--proxy-sub`)* Add a second rule **`/<SUB_PREFIX>/*`** → **Do not cache (`0 sec`)**.

---

### EdgeCenter CDN (`edgecenter`)

Dashboard: https://auth.edgecenter.ru/

1. **CDN → Create CDN resource.**
2. **Custom domain:** `cdn-a1b2.example.com` (configure `CNAME` in DNS).
3. **Origin:** `<MAIN_DOMAIN>`, protocol **HTTPS** (`443`).
4. **SSL:** enable **Let's Encrypt** for `cdn-a1b2.example.com`.
5. **Options → HTTP headers → Change `Host` header:** `<MAIN_DOMAIN>`.
6. **Rules → Create rule → Path: `<WL_CDN_XHTTP_PATH>*`:**
   - CDN caching: **Do not cache** (`TTL = 0`).
   - Browser caching: **Off**.
   - Gzip / Brotli / Fetch compressed: **Off**.
   - Large files delivery optimization (Slicing): **Off**.
   - HTTP methods: **`GET`, `HEAD`, `POST`, `OPTIONS`**.
7. *(If `--origin-secret`)* Options → Request headers to origin → `X-Edge-xxxx: <secret>`.
8. *(If `--proxy-sub`)* Add a second rule **`/<SUB_PREFIX>/*`** → **Do not cache**.

---

### Selectel CDN (`selectel`)

Dashboard: https://my.selectel.ru/

1. **CDN → Create CDN resource** (when selecting the network/provider, choose the **Russian segment** for whitelist bypass).
2. **Origin:** `<MAIN_DOMAIN>`, protocol **HTTPS** (`443`). **Distribution domain:** `cdn-a1b2.example.com` (`CNAME` in DNS).
3. **Origin Host header:** `<MAIN_DOMAIN>`. Issue **Let's Encrypt** on the edge.
4. **Rules → `<WL_CDN_XHTTP_PATH>*`:** disable caching (`TTL = 0`) and Gzip/Brotli; allow `GET`, `HEAD`, `POST`, `OPTIONS`.
5. *(Optional)* If Selectel CDN uses partner IP pools outside `AS49505`, add their CIDRs with:
   ```bash
   sudo easy-remna whitelist enable --mode cdn --cdn-provider selectel --trusted-cidrs "<CIDR1> <CIDR2>"
   ```

---

### Gcore CDN (`gcore`)

Dashboard: https://portal.gcore.com/ *(includes a free tier up to 1 TB/month)*

1. **CDN → Create CDN resource** → Custom domain `cdn-a1b2.example.com` (`CNAME`).
2. **Origin:** `<MAIN_DOMAIN>`, Protocol: **HTTPS** (`443`).
3. **SSL:** Enable **Let's Encrypt**.
4. **Options → Host header:** `<MAIN_DOMAIN>`.
5. **Rules → Create rule → Path: `<WL_CDN_XHTTP_PATH>*`:**
   - Edge caching: **Do not cache** (`TTL = 0`).
   - Gzip / Brotli / Large files slicing: **Off**.
   - Allowed methods: `GET`, `HEAD`, `POST`, `OPTIONS`.
6. *(If `--origin-secret`)* Request headers to origin → `X-Edge-xxxx: <secret>`.

---

### Cloudflare CDN (`cloudflare`)

Dashboard: https://dash.cloudflare.com/

> **Note:** on many Russian carriers, Cloudflare is throttled or blocked by TSPU (ECH, 16 KB stall). For strict whitelists, use **VK / Yandex / EdgeCenter / Selectel**, and keep Cloudflare as a fallback.

1. **DNS → Records:** create an `A` record (to the VPS IP) or `CNAME` (to `<MAIN_DOMAIN>`) for `cdn-a1b2.example.com` with proxying enabled (**orange cloud**).
2. **SSL/TLS → Overview:** select **`Full (strict)`** (your VPS has a valid ECDSA Let's Encrypt cert).
3. **Caching → Cache Rules → Create rule:**
   - When: `URI Path` **starts with** `<WL_CDN_XHTTP_PATH>`
   - Then: **Bypass cache**.
4. **Network:** enable **HTTP/2** (and optionally HTTP/3).
5. **Speed → Optimization:** disable **Rocket Loader** if enabled.
6. *(If `--origin-secret`)* **Rules → Transform Rules → Modify Request Header** → Set static `X-Edge-xxxx` = `<secret>` when `URI Path starts with <WL_CDN_XHTTP_PATH>`.
7. *(If `--proxy-sub`)* Add `OR URI Path starts with /<SUB_PREFIX>/` to both the Cache Rule (**Bypass cache**) and the Transform Rule.

---

### Fastly CDN (`fastly`)

Dashboard: https://manage.fastly.com/

1. **Create CDN Service:** Domain `cdn-a1b2.example.com` (`CNAME` to Fastly).
2. **Origins → Host:** `<MAIN_DOMAIN>`, Enable TLS = **Yes**, Port = **`443`**, SNI hostname = `<MAIN_DOMAIN>`, Override Host = `<MAIN_DOMAIN>`.
3. **Settings → Request Settings → Create:**
   - Condition: `req.url ~ "^<WL_CDN_XHTTP_PATH>"`
   - Action: **Pass** (disables caching).
4. Disable Gzip compression for `req.url ~ "^<WL_CDN_XHTTP_PATH>"`.
5. *(If `--origin-secret`)* **Content → Headers → Request** → Set `X-Edge-xxxx` = `"<secret>"`.

---

### AWS CloudFront (`cloudfront`)

Dashboard: https://console.aws.amazon.com/cloudfront/ *(1 TB/month Free Tier)*

1. **Create distribution:**
   - Origin domain: `<MAIN_DOMAIN>`, Protocol: **HTTPS only** (`443`).
   - Alternate domain name (CNAME): `cdn-a1b2.example.com` + ACM certificate in **`us-east-1`** *(or use the assigned `*.cloudfront.net` domain as `--cdn-domain`)*.
2. **Behaviors → Create behavior:**
   - Path pattern: **`<WL_CDN_XHTTP_PATH>*`**
   - Allowed HTTP methods: **`GET, HEAD, OPTIONS, PUT, POST, PATCH, DELETE`**
   - Cache policy: **`CachingDisabled`**
   - Origin request policy: **`AllViewerExceptHostHeader`** *(`Host` will be `<MAIN_DOMAIN>`)*
   - Compress objects automatically: **No**
3. *(If `--origin-secret`)* In Origin settings → **Add custom header**: `X-Edge-xxxx` = `<secret>`.
4. *(If `--proxy-sub`)* Create a second Behavior for **`/<SUB_PREFIX>/*`** with `CachingDisabled`.

---

### Custom CDN / Reverse Proxy (`custom`)

Suitable for CDNvideo, NGENIX, DDoS-Guard, Timeweb/Cloud.ru Load Balancer, or your own Nginx:

- Proxy `https://<cdn-domain>:443` → `https://<MAIN_DOMAIN>:443` (SNI: `<MAIN_DOMAIN>`, Host: `<MAIN_DOMAIN>`).
- Disable caching (`TTL = 0`), set `proxy_buffering off`, `proxy_request_buffering off`, `gzip off`, and raise `read/send timeout` to `300–600s`.
- Be sure to whitelist your proxy's egress IPs/CIDRs (so `fail2ban` never bans your proxy!):

```bash
sudo easy-remna whitelist enable \
  --mode cdn \
  --cdn-provider custom \
  --cdn-domain cdn.example.com \
  --trusted-cidrs "203.0.113.0/24 198.51.100.10/32"
```

---

## 6. Step 3 — Verifying the Setup (`cdn-test`)

Wait 5–10 minutes after saving rules in your CDN dashboard, then run on the server:

```bash
sudo easy-remna whitelist update-cdn-ips
sudo easy-remna whitelist cdn-test
```

**Expected output:**
- Decoy site `https://cdn-a1b2.example.com/ → HTTP 200` (a browser loads your decoy site through the CDN).
- `Cache-Control: no-store` passes through the CDN untouched.
- CDN headers (`X-Cache` / `CF-Cache-Status`) do **NOT** show `HIT` (should be `MISS`, `BYPASS`, `DYNAMIC`, or absent).

Manual check from your local PC using `curl`:

```bash
curl -sSI "https://cdn-a1b2.example.com/<WL_CDN_XHTTP_PATH>" | grep -iE '^(http/|cache-control|x-cache|cf-cache-status|content-encoding)'
```

---

## 7. Step 4 — Updating Client Subscriptions (Including Whitelist Mode)

1. Open your client (**Happ**, **v2rayNG**, **v2rayN**, **Shadowrocket**, **Karing**, **Sing-box**, **Mihomo/FlClash**) and tap **Update subscription**.
2. Alongside your usual `DE XHTTP` and `DE Hysteria2`, a new standalone entry appears:
   - **`DE Обход БС · VK CDN`** *(or your custom `--remark`)*.
3. Use `DE XHTTP` / `DE Hysteria2` during normal conditions. When whitelists are active, switch to **`DE Обход БС · VK CDN`**.

### How to update a subscription if whitelists are already active?

If you enabled `--proxy-sub` (and added a `TTL = 0` rule for `/<SUB_PREFIX>/*` in your CDN dashboard), clients can refresh their subscription **through the whitelisted CDN itself**:

```text
https://cdn-a1b2.example.com/<SUB_PREFIX>/<shortUuid>
```

*(The exact URL is listed in `/etc/easy-remna/credentials.txt` and `sudo easy-remna whitelist sub-preview`.)*

### Manual `xhttpExtraParams` entry (very old Remnawave versions only)

`easy-remna` automatically sends `xhttpExtraParams` (v3 / v2.8+) and `xHttpExtraParams` (v2.7) when creating/updating a host. If your panel version rejects this field over API, copy the generated JSON from:

```bash
cat /opt/easy-remna/client-templates/whitelist-cdn-fronts-extra.json
```

and paste the `"extra"` object into **Remnawave Panel → Hosts → `DE Обход БС · ...` → Advanced → xHTTP extra parameters**.

---

## 8. Step 5 — Multiple CDNs and Cross-CDN Split

A single foreign VPS can run behind **2–3 different CDNs simultaneously** (if one carrier blocks VK or a resource goes down, users switch to Yandex or EdgeCenter in one tap right inside their subscription):

```bash
# Add a 2nd CDN front (adds a separate 'DE Обход БС · Yandex CDN' entry)
sudo easy-remna whitelist cdn-add \
  --provider yandex \
  --domain cdn-ya.example.com

# Add a 3rd CDN front with a custom remark and asymmetric split download
# (upload POST travels via EdgeCenter, download GET returns via VK CDN!)
sudo easy-remna whitelist cdn-add \
  --provider edgecenter \
  --domain cdn-ec.example.com \
  --download-domain cdn-a1b2.example.com \
  --remark "DE Bypass · Split EC+VK"

# List all configured fronts and preview subscription entries
sudo easy-remna whitelist cdn-list
sudo easy-remna whitelist sub-preview

# Remove an unneeded CDN (automatically removes its Host from subscriptions!)
sudo easy-remna whitelist cdn-remove cdn-ec.example.com
```

---

## 9. Step 6 — Saving Paid CDN Traffic (Separate Squad)

By default, `VLESS-XHTTP-CDN-IN` is assigned to `Default-Squad` — **every** user gets the separate connection immediately.

To grant paid Russian CDN access **only to selected users**:

```bash
sudo easy-remna whitelist enable \
  --mode cdn \
  --cdn-provider vk \
  --cdn-domain cdn-a1b2.example.com \
  --separate-squad
```

What changes:
- `Default-Squad` retains **only** direct `DE XHTTP` and `DE Hysteria2`.
- A separate Internal Squad named **`Whitelist-Bypass`** is created containing `VLESS-XHTTP-CDN-IN`.
- In **Remnawave Panel → Users → target user → Internal Squads**, check **`Whitelist-Bypass`** — once they refresh their subscription, `DE Обход БС · VK CDN` appears.

Revert to granting CDN access to all users:

```bash
sudo easy-remna whitelist enable --mode cdn --cdn-provider vk --cdn-domain cdn-a1b2.example.com --all-users
```

---

## 10. Troubleshooting and Common Errors

| Symptom / error | Cause | Fix |
|---|---|---|
| `HTTP 403` / `404` / `421 Misdirected Request` on client | Client sends the origin domain instead of the CDN domain in `Host` | Check **Remnawave Panel → Hosts**: `address`, `sni`, and `host` on the bypass host must point to the **CDN domain** (`cdn-a1b2.example.com`), not `origin.example.com`. Re-apply with `sudo easy-remna whitelist apply`. |
| `cdn-test` shows `X-Cache: HIT` or tunnel stalls after 1 sec | CDN caches the XHTTP path or compresses responses | In the CDN dashboard, create a rule for `<WL_CDN_XHTTP_PATH>*` → **Do not cache (`TTL = 0`)**, disable **Gzip / Brotli** and **Slicing**. |
| `HTTP 404` on XHTTP path with `--origin-secret` enabled | CDN does not forward the secret `X-Edge-xxxx` header to origin | Verify exact name and value via `sudo easy-remna whitelist cdn-guide` and add it under **Origin Request Headers** in the CDN dashboard (or disable with `--no-origin-secret`). |
| `HTTP 502` / `525` / SSL error from CDN | CDN connects to VPS by IP or with the wrong SNI | Set Origin = **`<MAIN_DOMAIN>`** (domain name, not IP!), protocol **HTTPS (443)**, SSL mode **Full (strict)**. |
| ALL clients via CDN suddenly fail to connect | CDN added a new edge IP that got banned by `fail2ban` | Run `sudo easy-remna whitelist update-cdn-ips` and inspect `sudo easy-remna fail2ban status`. If needed: `sudo easy-remna fail2ban unban <IP>`. *(CIDR auto-refresh also runs daily via `easy-remna-autoupdate.timer`.)* |
| Custom domain `cdn.example.com` fails to resolve under whitelist | Carrier blocks `1.1.1.1` / DoH | Refresh client templates (`sudo easy-remna whitelist apply`) — CDN domains are routed to `77.88.8.8` without the `!geoip:ru` filter. If non-`.ru` DNS is also blocked, use the CDN's own technical `.ru` hostname. |
| An old deleted CDN still appears in the subscription | Client subscription wasn't refreshed or Host wasn't synced | Run `sudo easy-remna whitelist apply` (automatically removes/disables stale bypass hosts) and refresh the subscription in the app. |
| Excessive paid CDN bandwidth usage | Users leave `DE Обход БС · ...` active permanently | Switch CDN to `--separate-squad` (`Whitelist-Bypass`) and remind users to enable it only during whitelist events. |
