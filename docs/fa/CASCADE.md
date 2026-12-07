[🇷🇺 Русский](../CASCADE.md) · [🇬🇧 English](../en/CASCADE.md) · **🇮🇷 فارسی** · [🇨🇳 简体中文](../zh-CN/CASCADE.md) · [⬅ README](../../README.fa.md)

# راهنمای گام‌به‌گام: تانل زنجیره‌ای (Cascade)، پل ورودی روسیه و failover خودکار (`Entry → [Mid] → Exit`)

این راهنما توضیح می‌دهد چگونه **دو یا چند VPS** را به‌صورت زنجیره‌ای (کاسکاد) به هم متصل کنید، یک **سرور پل ورودی در روسیه (`ru-bridge`)** برای دور زدن «فهرست سفید» (Whitelist) سخت‌گیرانه L3/L4 بسازید، مسیر **چندپرشی (`Entry → Mid → Exit`)** ایجاد نمایید و **توزیع بار همراه با failover خودکار** (`leastPing` / `leastLoad`) را فعال کنید.

تمام اتصالات بین نودها **منحصراً روی پورت 443** انجام می‌شوند — با **VLESS + XHTTP + TLS** (`TCP 443`) یا **Hysteria2** (`UDP 443`) و **بدون Reality**.

---

## فهرست مطالب

1. [کدام را انتخاب کنیم: سرور پل (کاسکاد) یا یک VPS + CDN؟](#1-کدام-را-انتخاب-کنیم-سرور-پل-کاسکاد-یا-یک-vps--cdn)
2. [معماری و نقش سرورها](#2-معماری-و-نقش-سرورها)
3. [سناریو 1 — سرور پل کلاسیک (`Entry → Exit`)](#3-سناریو-1--سرور-پل-کلاسیک-entry--exit)
4. [سناریو 2 — توزیع بار و failover خودکار (2+ سرور Exit)](#4-سناریو-2--توزیع-بار-و-failover-خودکار-2-سرور-exit)
5. [سناریو 3 — چندپرشی / Multi-Hop (`Entry → Mid → Exit`)](#5-سناریو-3--چندپرشی--multi-hop-entry--mid--exit)
6. [پنل توزیع‌شده (نودهای راه‌دور `exit` / `entry` / `mid`)](#6-پنل-توزیعشده-نودهای-راهدور-exit--entry--mid)
7. [مدیریت کاسکاد (برگه تقلب دستورات)](#7-مدیریت-کاسکاد-برگه-تقلب-دستورات)
8. [عیب‌یابی و خطاهای رایج](#8-عیبیابی-و-خطاهای-رایج)

---

## 1. کدام را انتخاب کنیم: سرور پل (کاسکاد) یا یک VPS + CDN؟

| معیار | یک VPS خارجی + CDN ([`docs/fa/CDN-SETUP.md`](CDN-SETUP.md)) | کاسکاد: پل ورودی (`entry`) → `exit` خارجی |
|---|---|---|
| تعداد VPS مورد نیاز | **1** (خارج از کشور) | **2+** (ابر داخلی در فهرست سفید + Exit خارجی) |
| هزینه ترافیک | بر اساس گیگابایت در تعرفه CDN (VK/Yandex/EdgeCenter) | قیمت ثابت VPS (در ترافیک بالا معمولاً بسیار ارزان‌تر!) |
| پشتیبانی از UDP / Hysteria2 از سمت کلاینت | خیر (فقط TCP HTTPS `packet-up`) | **بله** (هم XHTTP TCP 443 و هم Hysteria2 UDP 443!) |
| دور زدن فهرست سفید سخت‌گیرانه L3/L4 | بالا (در صورت حضور رنج CDN در فهرست سفید) | **حداکثری** (در صورت حضور IP ابر داخلی در فهرست سفید) |
| جداسازی cloud metadata (ضد SSRF) | فعال | **فعال** (`169.254.0.0/16`، `100.64.0.0/10`، `fd00:ec2::254/128` → `BLOCK`) |

---

## 2. معماری و نقش سرورها

```mermaid
flowchart LR
    C["Client"] -- "XHTTP packet-up / Hy2 (443)" --> E["Entry (RU cloud · ru-bridge)"]
    E -- "XHTTP + TLS fragment (TCP 443)" --> M["Mid (optional · --via)"]
    M -- "XHTTP / Hy2 (443)" --> X1["Exit #1 (DE · primary)"]
    E -. "failover leastPing" .-> X2["Exit #2 (NL · backup)"]
    X1 --> I["Internet (MAX/RU -> BLOCK)"]
    X2 --> I
```

- **`single`** — پنل Remnawave + صفحه اشتراک + نود محلی `remnanode` روی یک سرور.
- **`panel`** — فقط پنل و صفحه اشتراک (بدون نود VPN).
- **`entry`** — سرور ورودی (مثلاً Yandex Cloud / VK Cloud / Selectel / Cloud.ru / MTS / Timeweb) — کاربران را می‌پذیرد و ترافیک را به `exit` / `mid` هدایت می‌کند.
- **`mid`** — سرور میانی برای مسیر چندپرشی `Entry → Mid → Exit`.
- **`exit`** — سرور خروجی خارج از کشور که ترافیک را به اینترنت آزاد می‌رساند.

> **نکته مهم درباره کاربر سرویسی (Service User):** وقتی روی `exit` (دارای پنل) دستور `cascade export-token` را اجرا می‌کنید، `easy-remna` از طریق API یک **کاربر سرویسی واقعی** (`svc_<rand>`، بدون تاریخ انقضا و بدون محدودیت حجم) در Remnawave می‌سازد و UUID را صرفاً به‌صورت دستی در JSON نمی‌نویسد. به این ترتیب هنگام همگام‌سازی کاربران، پنل اتصال کاسکاد را **پاک نمی‌کند**!

---

## 3. سناریو 1 — سرور پل کلاسیک (`Entry → Exit`)

### گام 1. راه‌اندازی سرور **Exit** خارج از کشور

روی VPS خارجی، `easy-remna` را نصب کنید (نقش `single` اگر پنل روی همین سرور است، یا `exit` اگر پنل جداگانه است):

```bash
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash
```

پس از نصب، روی سرور **Exit** یک توکن اتصال `er-exit://...` صادر کنید:

```bash
# گزینه A: کانال بین‌نودی با VLESS + XHTTP + TLS (TCP 443) — پایدارترین گزینه همراه با TLS fragment
sudo easy-remna cascade export-token xhttp de1

# گزینه B: با Hysteria2 (UDP 443) — کمترین پینگ در صورتی که مسیر بین Entry و Exit ترافیک UDP را محدود نکند
sudo easy-remna cascade export-token hysteria2 de1

# گزینه C: اگر روی Exit مسیر CDN packet-up فعال است — خروجی گرفتن از همان مسیر
sudo easy-remna cascade export-token xhttp de1 --cdn
```

*(اگر روی سرور Exit پنل محلی نصب نباشد، اسکریپت از شما می‌خواهد `vlessUuid` یا `trojanPassword` کاربر سرویسی را به‌صورت دستی از پنل Remnawave خود وارد کنید.)*

رشته تولیدشده **`er-exit://eyJ2Ijox...`** را کپی کنید (آن را محرمانه نگه دارید — دامنه، مسیر و UUID درون آن قرار دارند!).

---

### گام 2. نصب سرور ورودی **Entry** (در ابر روسیه / شبکه مجاز)

روی سرور ورودی، ویزارد را اجرا کنید:

```bash
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash
```

در ویزارد موارد زیر را انتخاب کنید:
1. **نقش (Role):** گزینه `2` (**`entry`**) *(یا `single` اگر می‌خواهید پنل دقیقاً روی همین سرور باشد — برای امنیت بیشتر توصیه می‌شود پنل خارج از کشور نگهداری شود!)*.
2. **دامنه:** برای پل ورودی روسیه حتی دامنه‌های `.ru` / `.рф` نیز مجازند (برای SNI در فهرست سفید — ویزارد برای نقش `entry` به‌طور خودکار اجازه می‌دهد).
3. **دور زدن فهرست سفید / DPI:** ویزارد به‌طور خودکار ASN روسیه/ابری را تشخیص می‌دهد و گزینه **`4` (`ru-bridge`)** را پیشنهاد می‌کند:
   - حالت XHTTP را به **`mode=packet-up`** تغییر می‌دهد؛
   - **`xPaddingBytes` + `xmux`** را فعال می‌سازد؛
   - **TLS ClientHello `fragment`** را روی مسیر `Entry → Exit` فعال می‌کند *(فقط روی TCP XHTTP اعمال می‌شود و به UDP Hysteria2 آسیبی نمی‌زند!)*؛
   - IPهای cloud metadata (`169.254.0.0/16`، `100.64.0.0/10`، `fd00:ec2::254/128`) را مسدود می‌کند.
4. **گام 7 (کاسکاد):** توکن **`er-exit://...`** را مستقیماً در ویزارد وارد کنید — همه‌چیز خودکار متصل می‌شود!

---

### گام 3. یا اتصال دستی توکن Exit پس از نصب

روی سرور **Entry** اجرا کنید:

```bash
# افزودن Exit با توکن (می‌توانید چند سرور Exit اضافه کنید!)
sudo easy-remna cascade add --token "er-exit://eyJ2Ijox..."

# مشاهده فهرست (مقادیر محرمانه مخفی نمایش داده می‌شوند!)
sudo easy-remna cascade list

# تولید، اعتبارسنجی با 'xray run -test' و اعمال پروفایل
sudo easy-remna cascade apply

# تست دسترس‌پذیری شبکه‌ای سرورهای Exit
sudo easy-remna cascade test
```

> اگر روی سرور `entry` توکن محلی API پنل وجود نداشته باشد، دستور `cascade apply` فایل Xray JSON آماده و تست‌شده را در **`/etc/easy-remna/xray-cascade-profile.json`** ذخیره می‌کند — آن را در **Remnawave Panel → Config Profiles** بارگذاری کرده و به نود `entry` متصل نمایید!

---

### گام 4. (اختیاری) افزودن دستی بدون توکن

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

## 4. سناریو 2 — توزیع بار و failover خودکار (2+ سرور Exit)

کافی است **دو یا چند** نود Exit روی `Entry` اضافه کنید:

```bash
sudo easy-remna cascade add --token "er-exit://<TOKEN_DE>" --tag exit-de
sudo easy-remna cascade add --token "er-exit://<TOKEN_NL>" --tag exit-nl
sudo easy-remna cascade add --token "er-exit://<TOKEN_FI>" --tag exit-fi

# انتخاب استراتژی توزیع بار
sudo easy-remna cascade strategy leastPing

# اعمال و تست
sudo easy-remna cascade apply
sudo easy-remna cascade test
```

استراتژی‌های موجود:

| استراتژی | نحوه عملکرد | بررسی سلامت خودکار (`observatory`) |
|---|---|---|
| **`leastPing`** *(پیش‌فرض)* | سرور Exit با کمترین پینگ را انتخاب می‌کند؛ هنگام قطعی به‌طور خودکار روی سرور سالم سوئیچ می‌کند | **بله** (`generate_204` هر `60s`) |
| **`leastLoad`** | ترافیک را بر اساس کمترین تأخیر و بیشترین پایداری توزیع می‌کند (3 نود برتر) | **بله** |
| **`roundRobin`** | اتصالات جدید را به‌نوبت بین تمام Exitها پخش می‌کند | خیر |
| **`random`** | انتخاب تصادفی یک Exit برای هر اتصال جدید | خیر |

در صورت تمایل می‌توانید پارامترهای `probe_url` و `probe_interval` را در فایل `/etc/easy-remna/cascade-upstreams.json` ویرایش کنید (پس از ویرایش، `sudo easy-remna cascade apply` را اجرا نمایید).

---

## 5. سناریو 3 — چندپرشی / Multi-Hop (`Entry → Mid → Exit`)

برای عبور دو مرحله‌ای (مثلاً `روسیه → قزاقستان/ترکیه → هلند`) از ویژگی `sockopt.dialerProxy` در Xray و فلگ **`--via <tag>`** استفاده می‌شود:

```bash
# 1. روی سرور Mid توکن بسازید و روی Entry با نام 'mid-kz' اضافه کنید:
sudo easy-remna cascade add --token "er-exit://<TOKEN_MID>" --tag mid-kz

# 2. روی سرور Exit توکن بسازید و روی Entry از طریق 'mid-kz' اضافه کنید:
sudo easy-remna cascade add --token "er-exit://<TOKEN_EXIT>" --tag exit-nl --via mid-kz

# 3. اعمال کنید (Entry خودش تشخیص می‌دهد 'mid-kz' سرور میانی و 'exit-nl' مقصد نهایی است!)
sudo easy-remna cascade apply
```

> هنگام فعال بودن `WL_FRAGMENT=true`، قطعه‌بندی TLS (`FRAGMENT-OUT`) به‌طور خودکار **فقط روی اولین پرش TCP** (`mid-kz`) اعمال می‌شود و با `--via` روی پرش‌های بعدی تداخل ندارد!

---

## 6. پنل توزیع‌شده (نودهای راه‌دور `exit` / `entry` / `mid`)

به‌طور پیش‌فرض، `easy-remna` پورت `NODE_PORT` (یک پورت تصادفی در بازه `18000–58999`) را در `UFW` **بسته** نگه می‌دارد. برای اینکه پنل راه‌دور Remnawave بتواند نود را مدیریت کند:

1. در **Remnawave Panel → Nodes → Add Node** نود را بسازید و **`SECRET_KEY`** را کپی کنید.
2. هنگام نصب نود راه‌دور (`wizard` / `install`)، مقدار `SECRET_KEY` و IP سرور پنل را وارد کنید.
3. یا بعداً پورت `NODE_PORT` را **منحصراً برای IP سرور پنل** باز کنید:
   ```bash
   sudo easy-remna firewall allow-panel <PANEL_IP> [NODE_PORT]
   ```
   این قانون در `/etc/easy-remna/allowed-panel-ips.list` ذخیره می‌شود و پس از اجرای `easy-remna firewall apply` یا ریبوت سرور **باقی می‌ماند**.

---

## 7. مدیریت کاسکاد (برگه تقلب دستورات)

```bash
# روی سرور Exit یا Mid:
sudo easy-remna cascade export-token xhttp [name] [--cdn]
sudo easy-remna cascade export-token hysteria2 [name]

# روی سرور Entry:
sudo easy-remna cascade list
sudo easy-remna cascade add --token "er-exit://..." [--tag my-exit] [--via mid-tag]
sudo easy-remna cascade remove <tag>
sudo easy-remna cascade strategy <leastPing|leastLoad|random|roundRobin>
sudo easy-remna cascade apply
sudo easy-remna cascade test

# همچنین از طریق پیکربندی مجدد تعاملی (بخش 6):
sudo easy-remna reconfigure
```

---

## 8. عیب‌یابی و خطاهای رایج

| مشکل | علت | راه‌حل |
|---|---|---|
| دستور `cascade test` روی XHTTP/TCP 443 مقدار `FAIL` نشان می‌دهد | سیستم فیلترینگ (TSPU) دسترسی مستقیم Entry به Exit را محدود کرده یا پورت 443 روی Exit بسته است | از روی `Entry` دستور `curl -vI https://<exit-domain>/` را اجرا کنید. حالت `ru-bridge` را با `--fragment` فعال نمایید (`sudo easy-remna whitelist enable --mode ru-bridge --fragment`). |
| `Entry → Exit` کار می‌کند ولی پس از ری‌استارت پنل، کاربران متصل نمی‌شوند | در `exit` یک UUID دستی ثبت شده که در کاربران پنل وجود ندارد | توکن را دوباره با `cascade export-token` روی Exit صادر کنید (تا کاربر سرویسی `svc_*` در `Default-Squad` ساخته شود). |
| در مسیر Hysteria2 از `Entry` به `Exit` افت بسته (packet loss) یا قطعی وجود دارد | ارائه‌دهنده مسیر UDP بین دو دیتاسنتر را محدود می‌کند | کانال بین‌نودی را به **`xhttp`** (`TCP 443`) تغییر دهید؛ بین کلاینت و `Entry` همچنان می‌توانید هم `Hysteria2` و هم `XHTTP` را نگه دارید. |
| پروفایل کاسکاد ساخته شده اما ترافیک مستقیماً از `Entry` خارج می‌شود | روی نود `Entry` بدون پنل محلی، فایل JSON در Config Profiles پنل بارگذاری نشده است | فایل `/etc/easy-remna/xray-cascade-profile.json` را در **Remnawave Panel → Config Profiles** وارد کرده و به نود `Entry` اختصاص دهید. |
| روی سرور `Exit`، `fail2ban` آدرس IP سرور `Entry` را بن کرده است | ارسال درخواست‌های خطادار زیاد یا مسیر قدیمی XHTTP | روی **Exit** اجرا کنید: `sudo easy-remna fail2ban whitelist <ENTRY_IP>`. |
| نیاز به فعال کردن `Salamander` روی Hysteria2 بین `Entry` و `Exit` | هدرهای QUIC در مسیر مسدود می‌شوند | دستور `easy-remna whitelist enable --mode anti-dpi --salamander` *(هشدار: سایت پوششی HTTP/3 را روی UDP 443 از دید مرورگرها پنهان می‌کند؛ سایت HTTPS روی TCP باقی می‌ماند)*. توکن `export-token hysteria2` رمز را خودکار در بر می‌گیرد. |
