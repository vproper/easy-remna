[🇷🇺 Русский](../CASCADE.md) · **🇬🇧 English** · [🇮🇷 فارسی](../fa/CASCADE.md) · [🇨🇳 简体中文](../zh-CN/CASCADE.md) · [⬅ README](../../README.en.md)

# Step-by-Step Guide: Cascades, RU Bridge, and Auto-Failover (`Entry → [Mid] → Exit`)

This guide explains how to chain **two or more VPS servers** into a cascade, set up a **Russian entry bridge** to bypass strict L3/L4 "whitelists", build a **multi-hop** route (`Entry → Mid → Exit`), and enable **load balancing with automatic failover** (`leastPing` / `leastLoad`).

All inter-node links run **strictly on port 443** — `VLESS + XHTTP + TLS` (TCP 443) or `Hysteria2` (UDP 443), **WITHOUT Reality**.

---

## Table of Contents

1. [Which to Choose: RU Bridge (Cascade) or Single VPS + CDN?](#1-which-to-choose-ru-bridge-cascade-or-single-vps--cdn)
2. [Architecture and Server Roles](#2-architecture-and-server-roles)
3. [Scenario 1 — Classic RU Bridge (`Entry → Exit`)](#3-scenario-1--classic-ru-bridge-entry--exit)
4. [Scenario 2 — Load Balancing and Auto-Failover (2+ Exit Servers)](#4-scenario-2--load-balancing-and-auto-failover-2-exit-servers)
5. [Scenario 3 — Multi-Hop (`Entry → Mid → Exit`)](#5-scenario-3--multi-hop-entry--mid--exit)
6. [Distributed Panel (Remote `exit` / `entry` / `mid` Nodes)](#6-distributed-panel-remote-exit--entry--mid-nodes)
7. [Cascade Management (Command Cheat Sheet)](#7-cascade-management-command-cheat-sheet)
8. [Troubleshooting and Common Errors](#8-troubleshooting-and-common-errors)

---

## 1. Which to Choose: RU Bridge (Cascade) or Single VPS + CDN?

| Criterion | Single foreign VPS + CDN ([`docs/en/CDN-SETUP.md`](CDN-SETUP.md)) | Cascade: RU bridge (`entry`) → Foreign `exit` |
|---|---|---|
| Number of VPS servers | **1** (foreign) | **2+** (RU cloud + foreign Exit) |
| Bandwidth billing | Per GB on CDN plan (VK/Yandex/EdgeCenter) | Flat VPS price (usually cheaper at high volume!) |
| Client UDP / Hysteria2 support | No (TCP HTTPS `packet-up` only) | **Yes** (both XHTTP TCP 443 and Hysteria2 UDP 443!) |
| Bypassing strict L3/L4 whitelists | High (if CDN IP pool is whitelisted) | **Maximum** (if your RU cloud IP is whitelisted) |
| Cloud metadata isolation (SSRF) | Enabled | **Enabled** (`169.254.0.0/16`, `100.64.0.0/10`, `fd00:ec2::254/128` → `BLOCK`) |

---

## 2. Architecture and Server Roles

```mermaid
flowchart LR
    C["Client in RU"] -- "XHTTP packet-up / Hy2 (443)" --> E["Entry (RU Cloud · ru-bridge)"]
    E -- "XHTTP + TLS fragment (TCP 443)" --> M["Mid (optional · --via)"]
    M -- "XHTTP / Hy2 (443)" --> X1["Exit #1 (DE · primary)"]
    E -. "failover leastPing" .-> X2["Exit #2 (NL · backup)"]
    X1 --> I["Internet (MAX/RU -> BLOCK)"]
    X2 --> I
```

- **`single`** — Remnawave panel + Subscription Page + local `remnanode` on one server.
- **`panel`** — panel and subscription page only (no VPN node).
- **`entry`** — entry server (e.g., Yandex Cloud / VK Cloud / Selectel / Cloud.ru / MTS / Timeweb) — accepts client connections and forwards traffic to `exit` / `mid`.
- **`mid`** — intermediate relay hop for multi-hop `Entry → Mid → Exit`.
- **`exit`** — foreign exit server releasing traffic to the internet.

> **Important note on the service user:** when running `cascade export-token` on an `exit` (with a panel), `easy-remna` creates a **real Remnawave service user** (`svc_<rand>`, unlimited and never expiring) via the API instead of appending a raw UUID into JSON. This ensures the panel **never wipes** the cascade link during client synchronization!

---

## 3. Scenario 1 — Classic RU Bridge (`Entry → Exit`)

### Step 1. Set up the foreign **Exit** server

On the foreign VPS, install `easy-remna` (role `single` if the panel runs on it, or `exit` if the panel is hosted separately):

```bash
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash
```

Once installed, issue an `er-exit://...` pairing token on the **Exit** server:

```bash
# Option A: inter-node link over VLESS + XHTTP + TLS (TCP 443) — most reliable with TLS fragment
sudo easy-remna cascade export-token xhttp de1

# Option B: over Hysteria2 (UDP 443) — lowest ping if the path between RU and Exit allows UDP
sudo easy-remna cascade export-token hysteria2 de1

# Option C: if Exit has the CDN packet-up path enabled — export that path specifically
sudo easy-remna cascade export-token xhttp de1 --cdn
```

*(If there is no local panel on the Exit server, the script prompts you to enter the `vlessUuid` or `trojanPassword` of a service user from your Remnawave panel manually.)*

Copy the generated **`er-exit://eyJ2Ijox...`** string (keep it secret — it embeds the domain, path, and UUID!).

---

### Step 2. Install the **Entry** server (in a Russian cloud)

On the Russian VPS, launch the wizard:

```bash
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash
```

In the wizard, choose:
1. **Role:** `2` (**`entry`**) *(or `single` if you want the panel directly on this server — for security, keeping the panel abroad is strongly recommended!)*.
2. **Domain:** for an `entry` Russian bridge, even a `.ru` / `.рф` domain is allowed (for whitelisted SNI — the wizard automatically permits it for the `entry` role).
3. **Whitelist / DPI bypass:** the wizard automatically detects the Russian/cloud ASN and recommends **`4` (`ru-bridge`)**, which:
   - switches XHTTP to **`mode=packet-up`**;
   - enables **`xPaddingBytes` + `xmux`**;
   - enables **TLS ClientHello `fragment`** on the `Entry → Exit` leg *(applied only to TCP XHTTP, leaving UDP Hysteria2 intact!)*;
   - blocks cloud metadata IPs (`169.254.0.0/16`, `100.64.0.0/10`, `fd00:ec2::254/128`).
4. **Step 7 (Cascade):** paste the **`er-exit://...`** token directly in the wizard — everything connects automatically!

---

### Step 3. Or attach an Exit token manually after installation

On the **Entry** server:

```bash
# Add an Exit via token (you can add multiple!)
sudo easy-remna cascade add --token "er-exit://eyJ2Ijox..."

# Inspect the list (secrets are masked!)
sudo easy-remna cascade list

# Generate, validate via 'xray run -test', and apply the profile
sudo easy-remna cascade apply

# Test network reachability to Exit servers
sudo easy-remna cascade test
```

> If the `entry` server has no local panel API token, `cascade apply` saves the validated Xray JSON to **`/etc/easy-remna/xray-cascade-profile.json`** — upload it under **Remnawave Panel → Config Profiles** and assign it to your `entry` node!

---

### Step 4. (Optional) Manual addition without a token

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

## 4. Scenario 2 — Load Balancing and Auto-Failover (2+ Exit Servers)

Simply add **two or more** Exit nodes on `Entry`:

```bash
sudo easy-remna cascade add --token "er-exit://<TOKEN_DE>" --tag exit-de
sudo easy-remna cascade add --token "er-exit://<TOKEN_NL>" --tag exit-nl
sudo easy-remna cascade add --token "er-exit://<TOKEN_FI>" --tag exit-fi

# Select a balancing strategy
sudo easy-remna cascade strategy leastPing

# Apply and verify
sudo easy-remna cascade apply
sudo easy-remna cascade test
```

Available strategies:

| Strategy | How it works | Auto health-check (`observatory`) |
|---|---|---|
| **`leastPing`** *(default)* | Picks the Exit with the lowest latency; automatically switches to a healthy one on failure | **Yes** (`generate_204` every `60s`) |
| **`leastLoad`** | Distributes across lowest latency and highest stability (top 3 nodes) | **Yes** |
| **`roundRobin`** | Rotates new connections across all Exits in sequence | No |
| **`random`** | Picks a random Exit for each connection | No |

You can customize `probe_url` and `probe_interval` in `/etc/easy-remna/cascade-upstreams.json` (run `sudo easy-remna cascade apply` after editing).

---

## 5. Scenario 3 — Multi-Hop (`Entry → Mid → Exit`)

For double transit (e.g., `Russia → Kazakhstan/Turkey → Netherlands`), `easy-remna` uses Xray `sockopt.dialerProxy` via the **`--via <tag>`** flag:

```bash
# 1. On the Mid server, export a token and add it on Entry as 'mid-kz':
sudo easy-remna cascade add --token "er-exit://<TOKEN_MID>" --tag mid-kz

# 2. On the Exit server, export a token and add it on Entry VIA 'mid-kz':
sudo easy-remna cascade add --token "er-exit://<TOKEN_EXIT>" --tag exit-nl --via mid-kz

# 3. Apply (Entry automatically recognizes 'mid-kz' as an intermediate hop and 'exit-nl' as the terminal leaf!)
sudo easy-remna cascade apply
```

> When `WL_FRAGMENT=true`, TLS fragmentation (`FRAGMENT-OUT`) is automatically attached **only to the first TCP hop** (`mid-kz`), avoiding any conflict with `--via` on subsequent hops!

---

## 6. Distributed Panel (Remote `exit` / `entry` / `mid` Nodes)

By default, `easy-remna` keeps `NODE_PORT` (a random port in `18000–58999`) **closed** in UFW. To let a remote Remnawave panel manage a node:

1. In **Remnawave Panel → Nodes → Add Node**, create the node and copy its **`SECRET_KEY`**.
2. During installation on the remote node (`wizard` / `install`), provide the `SECRET_KEY` and the panel server's IP.
3. Or open `NODE_PORT` **strictly for the panel's IP** later:
   ```bash
   sudo easy-remna firewall allow-panel <PANEL_IP> [NODE_PORT]
   ```
   The rule is persisted in `/etc/easy-remna/allowed-panel-ips.list` and **survives** `easy-remna firewall apply` and reboots.

---

## 7. Cascade Management (Command Cheat Sheet)

```bash
# On Exit / Mid:
sudo easy-remna cascade export-token xhttp [name] [--cdn]
sudo easy-remna cascade export-token hysteria2 [name]

# On Entry:
sudo easy-remna cascade list
sudo easy-remna cascade add --token "er-exit://..." [--tag my-exit] [--via mid-tag]
sudo easy-remna cascade remove <tag>
sudo easy-remna cascade strategy <leastPing|leastLoad|random|roundRobin>
sudo easy-remna cascade apply
sudo easy-remna cascade test

# Or interactively via reconfigure (section 6):
sudo easy-remna reconfigure
```

---

## 8. Troubleshooting and Common Errors

| Issue | Cause | Fix |
|---|---|---|
| `cascade test` shows `FAIL` on XHTTP/TCP 443 | TSPU blocks direct access from the RU bridge to Exit, or port 443 is unreachable on Exit | Run `curl -vI https://<exit-domain>/` from `Entry`. Enable `ru-bridge` with `--fragment` (`sudo easy-remna whitelist enable --mode ru-bridge --fragment`). |
| `Entry → Exit` works initially, then stops after a panel restart | A raw manual UUID not backed by a panel user was placed on `exit` | Regenerate the token with `cascade export-token` on Exit (creates a `svc_*` service user in `Default-Squad`). |
| Packet loss / timeouts on Hysteria2 between `Entry` and `Exit` | Provider drops/throttles UDP between Russia and the foreign datacenter | Switch the inter-node link to **`xhttp`** (TCP 443); you can still keep both `Hysteria2` and `XHTTP` for `Client → Entry`. |
| Cascade profile was generated, yet traffic still exits directly from `Entry` | On a remote `Entry` node without a local panel, the JSON was not uploaded to Config Profiles | Copy `/etc/easy-remna/xray-cascade-profile.json` into **Remnawave Panel → Config Profiles** and assign it to the `Entry` node. |
| `fail2ban` on `Exit` banned your `Entry` bridge IP | Repeated invalid requests / outdated XHTTP path | On **Exit**, run: `sudo easy-remna fail2ban whitelist <ENTRY_IP>`. |
| Need `Salamander` on Hysteria2 between `Entry` and `Exit` | QUIC headers are being filtered on the inter-node link | Run `easy-remna whitelist enable --mode anti-dpi --salamander` *(WARNING: hides the HTTP/3 decoy site from browsers on UDP 443; TCP HTTPS decoy remains intact)*. `export-token hysteria2` automatically includes the password. |
