[🇷🇺 Русский](../CDN-SETUP.md) · [🇬🇧 English](../en/CDN-SETUP.md) · **🇮🇷 فارسی** · [🇨🇳 简体中文](../zh-CN/CDN-SETUP.md) · [⬅ README](../../README.fa.md)

# راهنمای گام‌به‌گام: تنظیم CDN برای دور زدن «فهرست سفید» (Whitelist) با یک VPS خارجی

این راهنما توضیح می‌دهد چگونه یک **اتصال (`connection`) جداگانه برای دور زدن فهرست سفید** در اشتراک Remnawave راه‌اندازی کنید، با استفاده از **تنها یک VPS خارج از کشور** و منبع CDN شخصی خودتان (VK Cloud CDN، Yandex Cloud CDN، EdgeCenter، Selectel، Gcore، Cloudflare، Fastly، AWS CloudFront یا هر reverse-proxy دلخواه) — **بدون نیاز به سرور دوم و بدون Reality**.

---

## فهرست مطالب

1. [نحوه عملکرد](#1-نحوه-عملکرد)
2. [نمایش در اشتراک کاربر](#2-نمایش-در-اشتراک-کاربر)
3. [پیش‌نیازها و محدودیت‌های واقعی](#3-پیشنیازها-و-محدودیتهای-واقعی)
4. [گام 1 — فعال‌سازی حالت CDN روی سرور](#4-گام-1--فعالسازی-حالت-cdn-روی-سرور)
5. [گام 2 — پیکربندی در پنل کاربری CDN](#5-گام-2--پیکربندی-در-پنل-کاربری-cdn)
   - [VK Cloud CDN (`vk`)](#vk-cloud-cdn-vk)
   - [Yandex Cloud CDN (`yandex`)](#yandex-cloud-cdn-yandex)
   - [EdgeCenter CDN (`edgecenter`)](#edgecenter-cdn-edgecenter)
   - [Selectel CDN (`selectel`)](#selectel-cdn-selectel)
   - [Gcore CDN (`gcore`)](#gcore-cdn-gcore)
   - [Cloudflare CDN (`cloudflare`)](#cloudflare-cdn-cloudflare)
   - [Fastly CDN (`fastly`)](#fastly-cdn-fastly)
   - [AWS CloudFront (`cloudfront`)](#aws-cloudfront-cloudfront)
   - [CDN یا reverse-proxy اختصاصی (`custom`)](#cdn-یا-reverse-proxy-اختصاصی-custom)
6. [گام 3 — بررسی عملکرد (`cdn-test`)](#6-گام-3--بررسی-عملکرد-cdn-test)
7. [گام 4 — بروزرسانی اشتراک کاربران (حتی در حالت فهرست سفید)](#7-گام-4--بروزرسانی-اشتراک-کاربران-حتی-در-حالت-فهرست-سفید)
8. [گام 5 — استفاده همزمان از چند CDN و Cross-CDN Split](#8-گام-5--استفاده-همزمان-از-چند-cdn-و-cross-cdn-split)
9. [گام 6 — صرفه‌جویی در ترافیک پولی CDN (اسکواد جداگانه)](#9-گام-6--صرفهجویی-در-ترافیک-پولی-cdn-اسکواد-جداگانه)
10. [عیب‌یابی و خطاهای رایج](#10-عیبیابی-و-خطاهای-رایج)

---

## 1. نحوه عملکرد

```mermaid
flowchart LR
    U["Client · Happ / v2rayNG / Sing-box"]
    subgraph NORMAL["Normal mode (direct, free)"]
        D1["DE XHTTP · auto (TCP 443)"]
        D2["DE Hysteria2 · QUIC (UDP 443)"]
    end
    subgraph BS["Whitelist bypass mode (separate connection)"]
        CDN["Allowed CDN front · VK / Yandex / EdgeCenter · HTTPS:443 · TTL = 0"]
        NGX["Nginx Origin on VPS · gzip off · Cache-Control: no-store · Real-IP · opt. Origin-Verify"]
        SOCK["VLESS-XHTTP-CDN-IN · xhttp-cdn.sock · mode=packet-up"]
    end
    NET["Open Internet (MAX -> BLOCK · RU -> BLOCK)"]

    U --> D1 --> NET
    U --> D2 --> NET
    U -- "HTTPS GET/POST · SNI/Host: cdn.example.com" --> CDN
    CDN -- "HTTPS:443 · SNI: example.com" --> NGX --> SOCK --> NET
```

**چرا `XHTTP packet-up` و نه WebSocket یا Reality؟**
- بسیاری از CDNهای روسی به‌صورت پیش‌فرض `Upgrade: websocket` را غیرفعال می‌کنند یا نشست‌های طولانی WebSocket را محدود می‌سازند. `XHTTP packet-up` از طریق **درخواست‌های عادی HTTP/1.1 `GET` + قطعات کوتاه `POST`** کار می‌کند و از هر CDN لایه 7 با کش خاموش عبور می‌نماید.
- **Reality** ذاتاً از پشت CDN کار نمی‌کند و در `easy-remna` به‌طور کامل ممنوع است.
- سایت پوششی روی `https://example.com/` همچنان **هم روی HTTPS (TCP 443) و هم روی HTTP/3 (UDP 443)** بدون نیاز به احراز هویت سرو می‌شود.
- دامنه‌های CDN شما به‌طور خودکار به استثناهای DNS در قالب‌های کلاینت اضافه می‌شوند (`77.88.8.8` بدون فیلتر `!geoip:ru`) تا دامنه CNAME سفارشی (غیر `.ru`) در حالت فهرست سفید به‌درستی به IP لبه مجاز تفکیک (resolve) شود.

---

## 2. نمایش در اشتراک کاربر

پس از فعال کردن حالت دور زدن فهرست سفید، اتصال‌های مستقیم عادی **خراب نمی‌شوند و از CDN پولی عبور داده نمی‌شوند**. در عوض، `easy-remna` در Remnawave Panel **اتصال‌های `Host` جداگانه** ایجاد می‌کند (با فعال‌سازی خودکار اینباند `VLESS-XHTTP-CDN-IN` روی نود و ارسال `xhttpExtraParams`):

| اتصال در اشتراک | اینباند | مسیر ترافیک | زمان فعال کردن توسط کاربر |
|---|---|---|---|
| `DE XHTTP` | `VLESS-XHTTP-IN` | مستقیم به VPS (TCP 443، `auto`) | هر روز (حداکثر سرعت، بدون هزینه CDN) |
| `DE Hysteria2` | `HYSTERIA2-IN` | مستقیم به VPS (UDP 443، QUIC) | هر روز (سرعت بالا روی اینترنت موبایل) |
| `DE Обход БС · Anti-DPI` *(در حالت `anti-dpi` یا `--with-antidpi-conn`)* | `VLESS-XHTTP-IN` | مستقیم به VPS + `xPaddingBytes` + `xmux` | هنگام قفل شدن TCP در 16–20 کیلوبایت (بدون فهرست سفید) |
| **`DE Обход БС · VK CDN`** | `VLESS-XHTTP-CDN-IN` | از طریق VK Cloud CDN (`packet-up`، `no-store`) | **وقتی اپراتور «فهرست سفید» را فعال کرده است!** |
| **`DE Обход БС · Yandex CDN`** *(در صورت افزودن CDN دوم)* | `VLESS-XHTTP-CDN-IN` | از طریق Yandex Cloud CDN (`packet-up`، `no-store`) | اتصال پشتیبان برای دور زدن فهرست سفید |

> نام نمایشی اتصال را می‌توانید به‌صورت دستی با فلگ `--remark "DE VK Backup"` (تا 35 کاراکتر) تعیین کنید.

برای بررسی فهرست اتصال‌های اشتراک و دریافت قالب‌های `vless://`:

```bash
sudo easy-remna whitelist sub-preview
```

---

## 3. پیش‌نیازها و محدودیت‌های واقعی

- روی VPS خارجی شما `easy-remna` همراه با گواهی معتبر **Let's Encrypt** برای دامنه اصلی نصب شده باشد (در مثال‌های زیر: `origin.example.com`).
- در ارائه‌دهنده CDN انتخابی ثبت‌نام کرده باشید (حساب کاربری شخصی؛ **قوانین و ToS سرویس را رعایت کنید**).
- **هزینه ترافیک:** CDNهای روسی (`vk`، `yandex`، `edgecenter`، `selectel`) **بر اساس گیگابایت** ترافیک خروجی هزینه محاسبه می‌کنند. بنابراین توصیه می‌شود به کاربران بگویید اتصال `DE Обход БС · ...` را **فقط هنگام فعال بودن فهرست سفید** انتخاب کنند، یا CDN را به‌صورت انتخابی از طریق [اسکواد جداگانه `Whitelist-Bypass`](#9-گام-6--صرفهجویی-در-ترافیک-پولی-cdn-اسکواد-جداگانه) ارائه دهید.
- **دامنه برای CDN:**
  - **روش A (پیشنهادی):** یک زیردامنه خنثی بسازید، مثلاً `cdn-a1b2.example.com` (بدون کلمات `vpn`/`proxy`/`bypass`) و رکورد `CNAME` آن را به دامنه فنی ارائه‌شده توسط CDN متصل کنید.
  - **روش B (بدون CNAME شخصی):** از دامنه فنی خود CDN استفاده کنید (مثلاً `cl-xxxxxx.edgecenter.ru` یا دامنه ارائه‌شده توسط VK/Yandex/CloudFront) و همان را در `--cdn-domain` وارد نمایید. صدور گواهی Let's Encrypt روی VPS برای این دامنه **لازم نیست**، زیرا CDN با SNI `origin.example.com` به VPS شما متصل می‌شود.
- **IP خارجی «خام»** بدون CDN و بدون سرور پل داخلی نمی‌تواند فهرست سفید سخت‌گیرانه L3/L4 اپراتور را دور بزند.

### مقایسه پیش‌تنظیم‌های پشتیبانی‌شده CDN

| شناسه | ارائه‌دهنده | منطقه | کارایی برای فهرست سفید | آپدیت خودکار CIDR | `scMaxEachPostBytes` |
|---|---|---|---|---|---|
| `vk` | **VK Cloud CDN** | RU | **بالا** | RIPEstat `AS47764`، `AS47541`، `AS211963` | `500 000` |
| `yandex` | **Yandex Cloud CDN** | RU | **بالا** | JSON + RIPEstat `AS200350` | `500 000` |
| `edgecenter` | **EdgeCenter CDN** | RU | **بالا** | API رسمی + RIPEstat `AS210756` | `500 000` |
| `selectel` | **Selectel CDN** | RU | **بالا** | RIPEstat `AS49505` | `500 000` |
| `gcore` | Gcore CDN | Global | متوسط *(دارای 1 ترابایت رایگان)* | API رسمی `api.gcore.com` | `750 000` |
| `cloudflare` | Cloudflare CDN | Global | متوسط *(اغلب توسط TSPU محدود می‌شود)* | `ips-v4` / `ips-v6` | `1 000 000` |
| `fastly` | Fastly CDN | Global | متوسط | API رسمی `api.fastly.com` | `750 000` |
| `cloudfront` | AWS CloudFront | Global | متوسط *(دارای 1 ترابایت رایگان)* | AWS `ip-ranges.json` | `750 000` |
| `custom` | هر CDN یا پروکسی دلخواه | Any | بسته به پروکسی | دستی (`--trusted-cidrs`) | `500 000` |

---

## 4. گام 1 — فعال‌سازی حالت CDN روی سرور

### روش الف — تعاملی (ویزارد / پیکربندی مجدد)

```bash
sudo easy-remna
# روی سرور نصب‌شده انتخاب کنید: 1 (Reconfigure) → 5 (Whitelist / DPI bypass) → 3 (cdn)
```

ویزارد از شما ارائه‌دهنده (`1–9`)، دامنه کلاینت CDN، نیاز به **آینه (Mirror) اشتراک از طریق CDN**، نحوه تخصیص اتصال جداگانه (**همه کاربران** در `Default-Squad` یا **انتخابی** در `Whitelist-Bypass`) و فعال‌سازی هدر محرمانه **`Origin-Verify`** را می‌پرسد.

### روش ب — با یک دستور CLI

```bash
# مثال برای VK Cloud CDN (اتصال جداگانه برای همه کاربران + Origin-Verify + آینه اشتراک)
sudo easy-remna whitelist enable \
  --mode cdn \
  --cdn-provider vk \
  --cdn-domain cdn-a1b2.example.com \
  --origin-secret \
  --proxy-sub
```

فلگ‌های کاربردی:
- `--remark "DE VK [Bypass]"` — نام دلخواه اتصال در اشتراک.
- `--separate-squad` — انتقال اتصال CDN به اسکواد جداگانه `Whitelist-Bypass` (پیش‌فرض `--all-users` = `Default-Squad`).
- `--origin-secret` — تولید هدر محرمانه `X-Edge-xxxx: <28 chars>`؛ هر درخواست مستقیم به مسیر XHTTP بدون عبور از CDN پاسخ `404` می‌گیرد.
- `--proxy-sub` — باز کردن آینه اشتراک روی `https://<cdn-domain>/<SUB_PREFIX>/<shortUuid>` با هدر `Cache-Control: no-store`.
- `--with-antidpi-conn` — ساخت یک اتصال مستقیم اضافه `DE Обход БС · Anti-DPI` (بدون مصرف ترافیک CDN).

بلافاصله پس از اجرا، `easy-remna` یک **برگه راهنمای شخصی‌سازی‌شده با مقادیر دقیق** چاپ کرده و در `/etc/easy-remna/cdn-guide-*.txt` (`chmod 600`) ذخیره می‌کند. هر زمان می‌توانید دوباره آن را ببینید:

```bash
sudo easy-remna whitelist cdn-guide
```

---

## 5. گام 2 — پیکربندی در پنل کاربری CDN

> **قانون طلایی مشترک برای همه CDNها:**
> 1. Origin (مبدا): **`https://<MAIN_DOMAIN>:443`** (پروتکل **HTTPS**، SNI = `<MAIN_DOMAIN>`).
> 2. برای مسیر **`<WL_CDN_XHTTP_PATH>*`** (مسیر دقیق را از `easy-remna whitelist cdn-guide` بردارید) **الزامی است:**
>    - کش در CDN = **خاموش / بدون کش (`TTL = 0`)**؛
>    - فشرده‌سازی (Gzip / Brotli) = **خاموش** (در غیر این صورت بافرینگ جریان `GET` را مختل می‌کند)؛
>    - متدهای HTTP مجاز = **`GET`، `HEAD`، `POST`، `OPTIONS`**؛
>    - برش فایل‌های حجیم (Slicing / Large file delivery) = **خاموش**.
> 3. اگر `--origin-secret` را فعال کرده‌اید، در بخش **Origin Request Headers** دقیقاً همان جفت `X-Edge-xxxx: <secret>` را که `cdn-guide` داده اضافه کنید.
> 4. اگر `--proxy-sub` را فعال کرده‌اید، یک **قانون دوم** برای مسیر **`/<SUB_PREFIX>/*`** با `TTL = 0` (بدون کش) اضافه کنید.

> سرور Nginx روی VPS شما **از قبل** هدرهای `gzip off;`، `Cache-Control: no-store, no-cache, must-revalidate, proxy-revalidate, max-age=0`، `Pragma: no-cache`، `Expires: 0` و `X-Accel-Buffering: no` را ارسال می‌کند و مقدار `Host` را هم برای `<MAIN_DOMAIN>` و هم `<cdn-domain>` می‌پذیرد.

---

### VK Cloud CDN (`vk`)

پنل کاربری: https://mcs.mail.ru/app/

1. به بخش **CDN → CDN resources → Create resource** بروید.
2. **Custom domain (CNAME):** دامنه `cdn-a1b2.example.com` خود را وارد کنید (پس از ساخت، در DNS دامنه یک رکورد `CNAME` به آدرس ارائه‌شده مثل `*.cdn...` بسازید — یا از خود دامنه فنی به‌عنوان `--cdn-domain` استفاده کنید).
3. **Origin:** گزینه «Specify custom origin» را انتخاب کنید:
   - آدرس Origin: `<MAIN_DOMAIN>` (نه آدرس IP، تا TLS SNI مطابقت داشته باشد!).
   - پروتکل ارتباط با Origin: **HTTPS** (پورت `443`).
4. **Origin Host Header:** گزینه «Custom» → `<MAIN_DOMAIN>`.
5. **گواهی SSL در سمت CDN:** HTTPS را فعال کرده و صدور گواهی رایگان **Let's Encrypt** توسط VK Cloud را انتخاب کنید (پس از ثبت و اعمال CNAME در DNS).
6. **قوانین کش (Rules):** یک قانون بسازید:
   - الگوی مسیر: **`<WL_CDN_XHTTP_PATH>*`** (مثال: `/chunks/9a2f4b1c-8d3e0a7b5c1f*`).
   - کش در CDN: **Do not cache (`TTL = 0`)**.
   - کش در مرورگر: **خاموش / `0`**.
   - نادیده گرفتن Set-Cookie / Query String: **خاموش** (ارسال query string الزامی است!).
   - فشرده‌سازی Gzip / Brotli (در صورت وجود در قانون): **خاموش**.
7. **متدها و پروتکل HTTP:** گزینه **HTTP/2** را فعال کنید و متدهای **`GET`، `HEAD`، `POST`، `OPTIONS`** را مجاز نمایید.
8. *(در صورت فعال بودن `--origin-secret`)* در **Origin Request Headers** مقدار `X-Edge-xxxx` = `<secret>` را اضافه کنید.
9. *(در صورت فعال بودن `--proxy-sub`)* قانون دوم را برای **`/<SUB_PREFIX>/*`** → **Do not cache (`TTL = 0`)** اضافه کنید.
10. 3 تا 10 دقیقه صبر کنید تا تنظیمات روی سرورهای لبه VK Cloud منتشر شود.

---

### Yandex Cloud CDN (`yandex`)

پنل کاربری: https://console.yandex.cloud/

1. وارد **Cloud CDN → Origin groups → Create origin group** شوید:
   - دامنه Origin: `<MAIN_DOMAIN>:443`.
2. به **Resources → Create resource** بروید:
   - دامنه توزیع محتوا: `cdn-a1b2.example.com` (رکورد `CNAME` را در DNS خود به آدرس داده‌شده توسط Yandex CDN تنظیم کنید).
   - Origin group: گروه ساخته‌شده در مرحله 1 را انتخاب کنید.
   - پروتکل ارتباط با Origin: **HTTPS** (`443`).
   - هدر `Host`: **Custom** → `<MAIN_DOMAIN>`.
3. تب **SSL:** از طریق **Yandex Certificate Manager** یک گواهی **Let's Encrypt** برای `cdn-a1b2.example.com` صادر کنید (یا گواهی خود را آپلود نمایید) و به منبع متصل کنید.
4. تب **Rules → Create rule:**
   - الگوی مسیر: **`<WL_CDN_XHTTP_PATH>*`**.
   - کش روی سرورهای CDN: **Do not cache (`0 sec`)**.
   - کش مرورگر: **0 sec**.
   - فشرده‌سازی (Content optimization → Gzip / Brotli): **خاموش**.
   - متدهای HTTP مجاز: **`GET`، `HEAD`، `POST`، `OPTIONS`**.
   - پارامترهای Query: **ارسال / لحاظ کردن همه**.
5. *(در صورت `--origin-secret`)* **Origin request headers:** مقدار `X-Edge-xxxx: <secret>` را اضافه کنید.
6. *(در صورت `--proxy-sub`)* قانون دوم **`/<SUB_PREFIX>/*`** → **Do not cache (`0 sec`)**.

---

### EdgeCenter CDN (`edgecenter`)

پنل کاربری: https://auth.edgecenter.ru/

1. **CDN → Create CDN resource.**
2. **Custom domain:** `cdn-a1b2.example.com` (رکورد `CNAME` را در DNS تنظیم کنید).
3. **Origin:** `<MAIN_DOMAIN>`، پروتکل **HTTPS** (`443`).
4. **SSL:** **Let's Encrypt** را برای `cdn-a1b2.example.com` فعال کنید.
5. **Options → HTTP headers → Change `Host` header:** `<MAIN_DOMAIN>`.
6. **Rules → Create rule → Path: `<WL_CDN_XHTTP_PATH>*`:**
   - کش در CDN: **Do not cache** (`TTL = 0`).
   - کش مرورگر: **خاموش**.
   - Gzip / Brotli / Fetch compressed: **خاموش**.
   - بهینه‌سازی تحویل فایل‌های حجیم (Slicing): **خاموش**.
   - متدهای HTTP: **`GET`، `HEAD`، `POST`، `OPTIONS`**.
7. *(در صورت `--origin-secret`)* Options → Origin request headers → `X-Edge-xxxx: <secret>`.
8. *(در صورت `--proxy-sub`)* قانون دوم **`/<SUB_PREFIX>/*`** → **Do not cache**.

---

### Selectel CDN (`selectel`)

پنل کاربری: https://my.selectel.ru/

1. **CDN → Create CDN resource** (هنگام انتخاب شبکه/ارائه‌دهنده، برای عملکرد در فهرست سفید **بخش روسیه (Russian segment)** را انتخاب کنید).
2. **Origin:** `<MAIN_DOMAIN>`، پروتکل **HTTPS** (`443`). **دامنه توزیع:** `cdn-a1b2.example.com` (`CNAME` در DNS).
3. **هدر Host به Origin:** `<MAIN_DOMAIN>`. گواهی **Let's Encrypt** را روی edge صادر کنید.
4. **Rules → `<WL_CDN_XHTTP_PATH>*`:** کش (`TTL = 0`) و Gzip/Brotli را خاموش کنید؛ متدهای `GET`، `HEAD`، `POST`، `OPTIONS` را مجاز نمایید.
5. *(اختیاری)* اگر Selectel CDN از استخر IP همکار خارج از `AS49505` استفاده می‌کند، رنج‌های آن را اضافه کنید:
   ```bash
   sudo easy-remna whitelist enable --mode cdn --cdn-provider selectel --trusted-cidrs "<CIDR1> <CIDR2>"
   ```

---

### Gcore CDN (`gcore`)

پنل کاربری: https://portal.gcore.com/ *(دارای پلن رایگان تا 1 ترابایت در ماه)*

1. **CDN → Create CDN resource** → Custom domain `cdn-a1b2.example.com` (`CNAME`).
2. **Origin:** `<MAIN_DOMAIN>`، Protocol: **HTTPS** (`443`).
3. **SSL:** فعال‌سازی **Let's Encrypt**.
4. **Options → Host header:** `<MAIN_DOMAIN>`.
5. **Rules → Create rule → Path: `<WL_CDN_XHTTP_PATH>*`:**
   - Edge caching: **Do not cache** (`TTL = 0`).
   - Gzip / Brotli / Large files slicing: **Off**.
   - Allowed methods: `GET`، `HEAD`، `POST`، `OPTIONS`.
6. *(در صورت `--origin-secret`)* Request headers to origin → `X-Edge-xxxx: <secret>`.

---

### Cloudflare CDN (`cloudflare`)

پنل کاربری: https://dash.cloudflare.com/

> **نکته:** در بسیاری از اپراتورهای روسیه، Cloudflare توسط TSPU کند یا مسدود می‌شود (ECH، محدودیت 16 کیلوبایت). برای فهرست سفید شدید از **VK / Yandex / EdgeCenter / Selectel** استفاده کنید و Cloudflare را به‌عنوان گزینه پشتیبان نگه دارید.

1. **DNS → Records:** یک رکورد `A` (به IP سرور VPS) یا `CNAME` (به `<MAIN_DOMAIN>`) برای `cdn-a1b2.example.com` با حالت پروکسی روشن (**ابر نارنجی**) بسازید.
2. **SSL/TLS → Overview:** گزینه **`Full (strict)`** را انتخاب کنید (روی VPS گواهی معتبر ECDSA Let's Encrypt وجود دارد).
3. **Caching → Cache Rules → Create rule:**
   - When: `URI Path` **starts with** `<WL_CDN_XHTTP_PATH>`
   - Then: **Bypass cache**.
4. **Network:** **HTTP/2** (و در صورت تمایل HTTP/3) را فعال کنید.
5. **Speed → Optimization:** در صورت فعال بودن، **Rocket Loader** را خاموش کنید.
6. *(در صورت `--origin-secret`)* **Rules → Transform Rules → Modify Request Header** → Set static `X-Edge-xxxx` = `<secret>` برای شرط `URI Path starts with <WL_CDN_XHTTP_PATH>`.
7. *(در صورت `--proxy-sub`)* شرط `OR URI Path starts with /<SUB_PREFIX>/` را به Cache Rule (**Bypass cache**) و Transform Rule اضافه کنید.

---

### Fastly CDN (`fastly`)

پنل کاربری: https://manage.fastly.com/

1. **Create CDN Service:** Domain `cdn-a1b2.example.com` (`CNAME` به Fastly).
2. **Origins → Host:** `<MAIN_DOMAIN>`، Enable TLS = **Yes**، Port = **`443`**، SNI hostname = `<MAIN_DOMAIN>`، Override Host = `<MAIN_DOMAIN>`.
3. **Settings → Request Settings → Create:**
   - Condition: `req.url ~ "^<WL_CDN_XHTTP_PATH>"`
   - Action: **Pass** (کش را غیرفعال می‌کند).
4. فشرده‌سازی Gzip را برای `req.url ~ "^<WL_CDN_XHTTP_PATH>"` غیرفعال کنید.
5. *(در صورت `--origin-secret`)* **Content → Headers → Request** → Set `X-Edge-xxxx` = `"<secret>"`.

---

### AWS CloudFront (`cloudfront`)

پنل کاربری: https://console.aws.amazon.com/cloudfront/ *(دارای 1 ترابایت در ماه Free Tier)*

1. **Create distribution:**
   - Origin domain: `<MAIN_DOMAIN>`، Protocol: **HTTPS only** (`443`).
   - Alternate domain name (CNAME): `cdn-a1b2.example.com` + گواهی ACM در منطقه **`us-east-1`** *(یا از دامنه ارائه‌شده `*.cloudfront.net` به‌عنوان `--cdn-domain` استفاده کنید)*.
2. **Behaviors → Create behavior:**
   - Path pattern: **`<WL_CDN_XHTTP_PATH>*`**
   - Allowed HTTP methods: **`GET, HEAD, OPTIONS, PUT, POST, PATCH, DELETE`**
   - Cache policy: **`CachingDisabled`**
   - Origin request policy: **`AllViewerExceptHostHeader`** *(مقدار Host همان `<MAIN_DOMAIN>` خواهد بود)*
   - Compress objects automatically: **No**
3. *(در صورت `--origin-secret`)* در تنظیمات Origin → **Add custom header**: `X-Edge-xxxx` = `<secret>`.
4. *(در صورت `--proxy-sub`)* یک Behavior دوم برای **`/<SUB_PREFIX>/*`** با `CachingDisabled` بسازید.

---

### CDN یا reverse-proxy اختصاصی (`custom`)

مناسب برای CDNvideo، NGENIX، DDoS-Guard، لودبالانسر Timeweb/Cloud.ru یا Nginx شخصی شما:

- ترافیک `https://<cdn-domain>:443` را به `https://<MAIN_DOMAIN>:443` پروکسی کنید (SNI: `<MAIN_DOMAIN>`، Host: `<MAIN_DOMAIN>`).
- کش را خاموش کنید (`TTL = 0`)، گزینه‌های `proxy_buffering off`، `proxy_request_buffering off`، `gzip off` را تنظیم کنید و `read/send timeout` را تا `300–600s` افزایش دهید.
- حتماً IP/CIDRهای خروجی پروکسی را به فهرست معتبر اضافه کنید (تا `fail2ban` پروکسی شما را بن نکند!):

```bash
sudo easy-remna whitelist enable \
  --mode cdn \
  --cdn-provider custom \
  --cdn-domain cdn.example.com \
  --trusted-cidrs "203.0.113.0/24 198.51.100.10/32"
```

---

## 6. گام 3 — بررسی عملکرد (`cdn-test`)

5 تا 10 دقیقه پس از ذخیره قوانین در پنل CDN، روی سرور اجرا کنید:

```bash
sudo easy-remna whitelist update-cdn-ips
sudo easy-remna whitelist cdn-test
```

**در خروجی چه باید ببینید:**
- سایت پوششی `https://cdn-a1b2.example.com/` → پاسخ `HTTP 200` (مرورگر سایت پوششی را از طریق CDN باز می‌کند).
- هدر `Cache-Control: no-store` از CDN عبور می‌کند.
- در هدرهای CDN (`X-Cache` / `CF-Cache-Status`) **مقدار `HIT` وجود ندارد** (باید `MISS`، `BYPASS`، `DYNAMIC` یا خالی باشد).

تست دستی از کامپیوتر شخصی با `curl`:

```bash
curl -sSI "https://cdn-a1b2.example.com/<WL_CDN_XHTTP_PATH>" | grep -iE '^(http/|cache-control|x-cache|cf-cache-status|content-encoding)'
```

---

## 7. گام 4 — بروزرسانی اشتراک کاربران (حتی در حالت فهرست سفید)

1. اپلیکیشن کلاینت (**Happ**، **v2rayNG**، **v2rayN**، **Shadowrocket**، **Karing**، **Sing-box**، **Mihomo/FlClash**) را باز کرده و **Update subscription** را بزنید.
2. در فهرست سرورها، در کنار `DE XHTTP` و `DE Hysteria2` یک گزینه جداگانه اضافه می‌شود:
   - **`DE Обход БС · VK CDN`** *(یا `--remark` سفارشی شما)*.
3. در شرایط عادی از `DE XHTTP` / `DE Hysteria2` استفاده کنید. هنگامی که «فهرست سفید» فعال شد، به **`DE Обход БС · VK CDN`** تغییر دهید.

### اگر فهرست سفید از قبل فعال شده باشد، اشتراک چگونه به‌روزرسانی می‌شود؟

اگر `--proxy-sub` را فعال کرده‌اید (و قانون `TTL = 0` را برای `/<SUB_PREFIX>/*` در پنل CDN ثبت نموده‌اید)، کاربران می‌توانند اشتراک را **از طریق خود CDN مجاز** به‌روزرسانی کنند:

```text
https://cdn-a1b2.example.com/<SUB_PREFIX>/<shortUuid>
```

*(آدرس دقیق در `/etc/easy-remna/credentials.txt` و در خروجی `sudo easy-remna whitelist sub-preview` نمایش داده می‌شود.)*

### وارد کردن دستی `xhttpExtraParams` (برای نسخه‌های بسیار قدیمی پنل Remnawave)

`easy-remna` هنگام ساخت یا به‌روزرسانی هاست به‌طور خودکار `xhttpExtraParams` (در `v3 / v2.8+`) و `xHttpExtraParams` (در `v2.7`) را ارسال می‌کند. اگر نسخه پنل شما این فیلد را از طریق API نپذیرفت، JSON آماده را از مسیر زیر کپی کنید:

```bash
cat /opt/easy-remna/client-templates/whitelist-cdn-fronts-extra.json
```

و بلوک `"extra"` را در مسیر **Remnawave Panel → Hosts → `DE Обход БС · ...` → Advanced → xHTTP extra parameters** قرار دهید.

---

## 8. گام 5 — استفاده همزمان از چند CDN و Cross-CDN Split

یک VPS خارجی می‌تواند به‌طور همزمان پشت **2 تا 3 CDN مختلف** کار کند (اگر یک اپراتور VK را محدود کرد یا منبعی از کار افتاد، کاربر با 1 لمس در همان اشتراک به Yandex یا EdgeCenter تغییر می‌دهد):

```bash
# افزودن CDN دوم (گزینه جداگانه 'DE Обход БС · Yandex CDN' در اشتراک ظاهر می‌شود)
sudo easy-remna whitelist cdn-add \
  --provider yandex \
  --domain cdn-ya.example.com

# افزودن CDN سوم با نام دلخواه و دانلود نامتقارن (split download)
# (آپلود POST از طریق EdgeCenter و دانلود GET از طریق VK CDN!)
sudo easy-remna whitelist cdn-add \
  --provider edgecenter \
  --domain cdn-ec.example.com \
  --download-domain cdn-a1b2.example.com \
  --remark "DE Bypass · Split EC+VK"

# مشاهده تمام CDNها و اتصالات اشتراک
sudo easy-remna whitelist cdn-list
sudo easy-remna whitelist sub-preview

# حذف CDN اضافی (هاست مربوطه به‌طور خودکار از اشتراک پاک می‌شود!)
sudo easy-remna whitelist cdn-remove cdn-ec.example.com
```

---

## 9. گام 6 — صرفه‌جویی در ترافیک پولی CDN (اسکواد جداگانه)

به‌طور پیش‌فرض، `VLESS-XHTTP-CDN-IN` در `Default-Squad` قرار دارد — یعنی **همه** کاربران اتصال جداگانه را دریافت می‌کنند.

اگر می‌خواهید CDN پولی را **فقط به کاربران منتخب** بدهید:

```bash
sudo easy-remna whitelist enable \
  --mode cdn \
  --cdn-provider vk \
  --cdn-domain cdn-a1b2.example.com \
  --separate-squad
```

چه تغییری رخ می‌دهد:
- در `Default-Squad` **فقط** اتصال‌های مستقیم `DE XHTTP` و `DE Hysteria2` باقی می‌مانند.
- یک اسکواد داخلی جداگانه با نام **`Whitelist-Bypass`** شامل اینباند `VLESS-XHTTP-CDN-IN` ساخته می‌شود.
- در **Remnawave Panel → Users → کاربر مورد نظر → Internal Squads** تیک **`Whitelist-Bypass`** را بزنید — پس از به‌روزرسانی اشتراک، اتصال `DE Обход БС · VK CDN` برای او نمایش داده می‌شود.

برای بازگرداندن دسترسی به همه کاربران:

```bash
sudo easy-remna whitelist enable --mode cdn --cdn-provider vk --cdn-domain cdn-a1b2.example.com --all-users
```

---

## 10. عیب‌یابی و خطاهای رایج

| نشانه / خطا | علت | راه‌حل |
|---|---|---|
| `HTTP 403` / `404` / `421 Misdirected Request` در کلاینت | کلاینت در هدر `Host` دامنه origin را به‌جای دامنه CDN می‌فرستد | در **Remnawave Panel → Hosts** بررسی کنید که فیلدهای `address`، `sni` و `host` روی **دامنه CDN** (`cdn-a1b2.example.com`) تنظیم شده باشند، نه `origin.example.com`. دستور `sudo easy-remna whitelist apply` را دوباره اجرا کنید. |
| `cdn-test` مقدار `X-Cache: HIT` نشان می‌دهد یا تانل پس از 1 ثانیه قفل می‌شود | CDN مسیر XHTTP را کش یا پاسخ‌ها را فشرده می‌کند | در پنل CDN برای `<WL_CDN_XHTTP_PATH>*` قانون **Do not cache (`TTL = 0`)** بسازید و **Gzip / Brotli** و **Slicing** را غیرفعال کنید. |
| `HTTP 404` روی مسیر XHTTP با `--origin-secret` فعال | CDN هدر محرمانه `X-Edge-xxxx` را به origin ارسال نمی‌کند | نام و مقدار دقیق را با `sudo easy-remna whitelist cdn-guide` ببینید و به **Origin Request Headers** در پنل CDN اضافه کنید (یا با `--no-origin-secret` غیرفعالش نمایید). |
| `HTTP 502` / `525` / خطای SSL از سمت CDN | CDN با IP یا با SNI اشتباه به VPS وصل می‌شود | در پنل CDN مقدار Origin را **`<MAIN_DOMAIN>`** (نام دامنه، نه IP!)، پروتکل را **HTTPS (443)** و حالت SSL را **Full (strict)** بگذارید. |
| اتصال **همه** کاربران از طریق CDN ناگهان قطع شد | CDN یک IP لبه جدید اضافه کرده و در `fail2ban` بن شده است | دستور `sudo easy-remna whitelist update-cdn-ips` را اجرا کنید و `sudo easy-remna fail2ban status` را چک نمایید. در صورت نیاز: `sudo easy-remna fail2ban unban <IP>`. *(آپدیت خودکار CIDR به‌صورت روزانه توسط `easy-remna-autoupdate.timer` نیز اجرا می‌شود.)* |
| دامنه سفارشی `cdn.example.com` پشت فهرست سفید resolve نمی‌شود | اپراتور `1.1.1.1` / DoH را مسدود کرده است | قالب‌های کلاینت را به‌روزرسانی کنید (`sudo easy-remna whitelist apply`) — دامنه‌های CDN به‌طور خودکار به `77.88.8.8` بدون فیلتر `!geoip:ru` هدایت می‌شوند. اگر DNS دامنه‌های غیر `.ru` نیز بسته است، از دامنه فنی `.ru` خود CDN استفاده کنید. |
| یک CDN حذف‌شده قدیمی هنوز در اشتراک دیده می‌شود | اشتراک در کلاینت آپدیت نشده یا هاست همگام‌سازی نشده است | دستور `sudo easy-remna whitelist apply` را اجرا کنید (هاست‌های قدیمی را خودکار حذف/غیرفعال می‌کند) و اشتراک را در اپلیکیشن به‌روزرسانی کنید. |
| مصرف بیش‌ازحد گیگابایت پولی روی CDN | کاربران به‌طور دائم روی `DE Обход БС · ...` مانده‌اند | CDN را به اسکواد جداگانه `--separate-squad` (`Whitelist-Bypass`) منتقل کنید و به کاربران یادآوری کنید فقط هنگام فعال بودن فهرست سفید از آن استفاده کنند. |
