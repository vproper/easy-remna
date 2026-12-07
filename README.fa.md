<p align="center">
  <a href="README.md">🇷🇺 Русский</a> ·
  <a href="README.en.md">🇬🇧 English</a> ·
  <strong>🇮🇷 فارسی</strong> ·
  <a href="README.zh-CN.md">🇨🇳 简体中文</a>
</p>

<p align="center">
  <img src="docs/images/fa/banner.svg" alt="easy-remna — نصب‌کننده خودکار Remnawave v3+" width="100%">
</p>

# easy-remna

<table dir="rtl">
  <tr>
    <td width="136" align="center">
      <img src="docs/images/fa/mascot.svg" alt="Remmy — گربه نماد easy-remna، نگهبان پورت 443" width="124">
    </td>
    <td>
      نصب‌کننده خودکار و ابزار مدیریت CLI برای <strong>Remnawave</strong> (آخرین نسخه رسمی <code>v3+</code> با سازگاری عقب‌رو برای <code>v2.7+</code>) روی <strong>Ubuntu 22.04+/24.04+</strong> و <strong>Debian 12+</strong>.<br><br>
      <em>با <strong>Remmy</strong> آشنا شوید — گربه نماد پروژه و نگهبان پورت <code>443</code>: مراقب XHTTP و Hysteria2 است، پشت ۱۶ سایت پوششی HTTP/3 استتار می‌کند، با <code>fail2ban</code> جلوی اسکنرها را می‌گیرد و وقتی همه‌چیز آرام است روی نود failover چرت می‌زند.</em>
    </td>
  </tr>
</table>

> **پیش‌نیازها:** یک سرور مجازی (VPS) خام (یا سروری که از قبل Remnawave روی آن نصب شده) با دسترسی `root`، دامنه اختصاصی (توصیه می‌شود در پسوندهای `.ru`/`.su`/`.рф` نباشد، مگر برای نقش سرور پل ورودی روسیه) و پورت‌های باز در فایروال ارائه‌دهنده سرور: `22/TCP`، `80/TCP`، `443/TCP` و `443/UDP`. ابزارهای پایتون پروژه فقط از کتابخانه استاندارد استفاده می‌کنند (`0` وابستگی `pip`).

## راهنماها و مستندات

| راهنما | محتوا |
|---|---|
| **[`docs/fa/CLIENTS.md`](docs/fa/CLIENTS.md)** | اتصال کاربران (**Happ، v2rayNG، v2rayN، Karing، Sing-box، Mihomo/FlClash**)، انتخاب اتصال عادی در برابر دور زدن فهرست سفید (Whitelist)، بررسی مسیریابی و متن آماده ارسال در تلگرام |
| **[`docs/fa/CDN-SETUP.md`](docs/fa/CDN-SETUP.md)** | دور زدن «فهرست سفید» (Whitelist) با **تنها یک VPS خارج از کشور** (اتصال جداگانه در اشتراک) — راهنمای گام‌به‌گام **VK Cloud، Yandex، EdgeCenter، Selectel، Gcore، Cloudflare، Fastly، AWS CloudFront، custom** + عیب‌یابی |
| **[`docs/fa/CASCADE.md`](docs/fa/CASCADE.md)** | تانل‌های زنجیره‌ای **`Entry → [Mid] → Exit`**، پل ورودی روسیه (`ru-bridge`)، توکن‌های `er-exit://`، چندپرشی (`--via`)، توزیع بار / failover خودکار (`leastPing` / `leastLoad`) و نودهای راه‌دور |
| **[`docs/fa/MIGRATION.md`](docs/fa/MIGRATION.md)** | انتقال کاربران از **3X-UI** (`x-ui.db` / JSON)، **Marzban** (Live API / JSON) و پنل **Remnawave** دیگر (`--to-json`، `--dry-run`، مدیریت تداخل‌ها، اسکوادها و نگاشت فیلدها) |
| **[`docs/fa/BACKUP-RESTORE.md`](docs/fa/BACKUP-RESTORE.md)** | پشتیبان‌گیری خودکار، رمزنگاری **AES-256-CBC**، ارسال به **Telegram**، **rclone** (S3/GDrive/Yandex Disk)، انتقال به VPS جدید، تغییر دامنه (`--domain`) و بازگردانی اسنپ‌شات‌های پیش از به‌روزرسانی پایگاه داده |
| **[`docs/fa/OPERATIONS.md`](docs/fa/OPERATIONS.md)** | DNS و SSL (HTTP-01 / Cloudflare DNS-01)، `cookie-gate`، چرخش کلیدهای محرمانه، UFW + `DOCKER-USER`، تغییر پورت SSH، `fail2ban`، سایت‌های پوششی (Decoy)، به‌روزرسانی با بازگشت خودکار `Xray-core`، مسیریابی سفارشی و رفع اشکال |

## اجرا با 1 کلیک

```bash
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash
```

*(یا با `wget`: `wget -qO- https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash`)*

- روی **سرور خام**، ویزارد تعاملی گام‌به‌گام به‌طور خودکار باز می‌شود («پاسخ بده و با خیال راحت تکیه بزن»).
- روی **سروری که از قبل نصب شده**، بخش پیکربندی مجدد تعاملی (reconfigure) همراه با نمایش تفاوت‌ها («قبلی → جدید») باز می‌شود.
- اسکریپت `install.sh` به‌طور خودکار جدیدترین فایل‌ها را در `/opt/easy-remna` دانلود می‌کند، دستور سراسری `easy-remna` را می‌سازد و `/dev/tty` را به‌درستی برای ورودی تعاملی متصل می‌کند.

> **زبان رابط کاربری CLI:** خود ابزار خط فرمان `easy-remna` از دو زبان **روسی (`ru`)** و **انگلیسی (`en`)** پشتیبانی می‌کند (مستندات کامل به فارسی، انگلیسی، روسی و چینی در دسترس است). در اولین اجرا، ویزارد به‌صورت تعاملی زبان CLI را از شما می‌پرسد؛ همچنین می‌توانید در هر زمان با فلگ `--lang en|ru`، متغیر محیطی `EASY_REMNA_LANG=en` یا دستور `sudo easy-remna lang en|ru` زبان CLI را انتخاب و ذخیره کنید.

سایر روش‌های اجرا با `curl`:

```bash
# اجرا با زبان انگلیسی در CLI
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo EASY_REMNA_LANG=en bash
# یا با فلگ --lang:
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --lang en

# باز کردن مستقیم پیکربندی مجدد (reconfigure)
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- reconfigure

# نصب کاملاً خودکار بر اساس فایل .env آماده
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- install --non-interactive --config ./my.env

# فقط به‌روزرسانی خود اسکریپت easy-remna بدون اجرای ویزارد
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --update-only

# نصب شاخه (branch) یا تگ (tag) مشخص
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo EASY_REMNA_REF=main bash
```

### یا نصب دستی با `git clone`

```bash
git clone https://github.com/vproper/easy-remna.git
cd easy-remna
chmod +x easy-remna.sh
sudo ./easy-remna.sh --lang en
```

## قابلیت‌های اسکریپت

1. **Remnawave + XHTTP + Hysteria2 (بدون Reality)**
   - فایل‌های رسمی `docker-compose-prod.yml` و `.env.sample` را دانلود می‌کند (`remnawave/backend`، PostgreSQL 18، Valkey، `remnawave/subscription-page`، `remnawave/node`).
   - به‌طور خودکار سوپر-ادمین را ثبت می‌کند، توکن API می‌سازد، Config Profile، Node، Hosts و Internal Squad ایجاد می‌کند و قالب‌های کلاینت را از طریق REST API بارگذاری می‌نماید.
   - **بدون Reality** — فقط **VLESS + XHTTP + TLS** (روی TCP 443 پشت Nginx) و **Hysteria2** بومی در `Xray-core` (روی UDP 443).
   - **مسیریابی روسیه (RU) و MAX**:
     - **در سمت سرور:** پیام‌رسان **MAX** (`max.ru`، `oneme.ru`، `calls.okcdn.ru` و غیره) و سرویس‌های روسی را بر اساس **دامنه** (`.ru`، `.su`، `.рф`، `geosite:category-ru`، `geosite:category-gov-ru`، `ru-available-only-inside`، `vk.com`، `yandex.com` و غیره) و **GeoIP** (`geoip:ru`، `runetfreedom`) مسدود می‌کند.
     - **در سمت کلاینت** (قالب‌های `XRAY_JSON`، `SINGBOX` نسخه 1.12+ با `rule_set`/`action: reject`، فایل YAML برای `MIHOMO` و دیپ‌لینک `happ://routing/onadd/...`): **MAX → BLOCK** (قانون شماره 1 + DNS blackhole!)، **RU (دامنه‌ها + GeoIP) → DIRECT**، بقیه ترافیک → **PROXY**. *(فهرست دامنه‌ها در [config/routing-lists.json](config/routing-lists.json) قابل ویرایش است.)*
2. **Nginx + سایت پوششی HTTPS و HTTP/3 بدون احراز هویت + تصادفی‌سازی کامل**
   - پشتیبانی از **زیردامنه‌های خنثی و تصادفی** مجزا (مثلاً `edge-a7k2m9p4.example.com` و `cdn-4c8d1e2b.example.com` — بدون کلمات `panel`/`sub` در لاگ‌های عمومی Certificate Transparency!) و همچنین حالت تک‌دامنه.
   - موارد زیر به‌طور خودکار تصادفی‌سازی می‌شوند: نام کاربری (14 کاراکتر) و رمز عبور (28 کاراکتر) ادمین، کاربر/دیتابیس/رمز PostgreSQL، نام کاربری/رمز متریک‌ها، تمام کلیدهای رمزنگاری، نام کوکی و پارامتر query برای `cookie-gate`، مسیرهای ریدایرکت پنل/اشتراک/خروج، پیشوند اشتراک، مسیر XHTTP، پورت `remnanode` (`18000–58999`)، نام توکن API و قالب سایت پوششی (`random`).
   - فعال بودن `gzip` (مورد نیاز برای `remnawave/subscription-page` در نسخه v3).
   - **16 سایت پوششی (Decoy) چندصفحه‌ای + تولید رویه‌ای (`procedural`)** (شامل 6 صفحه + `privacy.html` + `404/429/503.html`، `sitemap.xml`، `robots.txt`، بدون هیچ CDN خارجی، به دو زبان `en` و `ru`).
   - رد اتصال TLS روی IP خام (`ssl_reject_handshake on`).
   - چرخش `cookie-gate` و مسیرهای ریدایرکت با یک دستور بدون قطع شدن اشتراک کاربران: `sudo easy-remna rotate-secrets`.
3. **fail2ban: الگوی مسدودسازی پلکانی `404 → 429 → 503`**
   - Nginx نرخ درخواست‌ها (`429`) و تعداد اتصالات (`503`) را محدود می‌کند و خطاهای `404` تکراری را به `503` ارتقا می‌دهد.
   - جیل‌های `easy-remna-404`، `easy-remna-429`، `easy-remna-503`، `easy-remna-chain`، `easy-remna-probe`، `easy-remna-recidive` (7 روزه) و `sshd` با action سفارشی که **هم TCP و هم UDP** را مسدود می‌کند.
4. **فایروال سخت‌گیرانه**
   - `UFW` تمام پورت‌های ورودی را می‌بندد، به‌جز **22/TCP** (یا پورت فعال `sshd`)، **80/TCP**، **443/TCP** و **443/UDP**.
   - تمام پورت‌های Docker مربوط به پنل/پایگاه داده/صفحه اشتراک منحصراً به `127.0.0.1` متصل می‌شوند و سرویس دائمی systemd با نام `easy-remna-docker-fw` دور زدن UFW را از طریق زنجیره `DOCKER-USER` می‌بندد.
   - فعال‌سازی `BBR + FQ` و افزایش بافرهای UDP برای کارایی بهتر QUIC/Hysteria2.
5. **Let's Encrypt با تمدید خودکار**
   - `Certbot` (با کلید `ECDSA P-256`)، گواهی یکپارچه SAN، روش `HTTP-01` (تغییر خودکار به webroot) یا `DNS-01` (Cloudflare).
   - `certbot.timer` + deploy-hook به‌طور خودکار Nginx را reload و `remnanode` را restart می‌کنند (تا Hysteria2 گواهی جدید را دریافت کند).
6. **به‌روزرسانی خودکار پنل و Xray-core**
   - تایمر روزانه `easy-remna-autoupdate.timer` با دامپ پایگاه داده پیش از به‌روزرسانی: ایمیج‌های Docker را آپدیت می‌کند، آخرین نسخه `XTLS/Xray-core` را دریافت می‌نماید (با بررسی **SHA256** و **بازگشت خودکار (rollback)** در صورت خطا!) و `runetfreedom/russia-v2ray-rules-dat` را به‌روز نگه می‌دارد.
7. **پشتیبان‌گیری، بازیابی و انتقال کاربران**
   - پشتیبان‌گیری کامل (`pg_dump`، `.env`، compose، Nginx، `fail2ban`، `/etc/letsencrypt`، سایت پوششی و خروجی JSON کاربران)، رمزنگاری اختیاری **AES-256-CBC (PBKDF2)**، چرخش خودکار نسخه‌ها و آپلود به Telegram / `rclone`.
   - بازیابی روی همان سرور یا سرور جدید (همراه با گزینه `--domain` برای تغییر دامنه).
   - انتقال کاربران: `Remnawave ↔ Remnawave` (JSON/CSV و همگام‌سازی مستقیم API)، مهاجرت از **3x-ui** (`x-ui.db` / JSON) و **Marzban** (JSON / API).
8. **تانل‌های زنجیره‌ای / کاسکاد (Bridge / Relay / Multi-Hop)**
   - مسیر `Client → Entry → [Mid] → Exit → Internet` از طریق **VLESS+XHTTP+TLS (443/tcp)** یا **Hysteria2 (443/udp)** (بدون Reality!).
   - ایجاد خودکار کاربر سرویسی در Remnawave (مقاوم در برابر پاک شدن فهرست `clients` هنگام همگام‌سازی پنل).
   - پشتیبانی از چند سرور Exit با failover خودکار (`leastPing` / `leastLoad` / `random` / `roundRobin`).
9. **دور زدن «فهرست سفید» (Whitelist) و DPI/TSPU شدید (اختیاری، بدون Reality)**
   - **محدودیت واقعی و شفاف:** اگر اپراتور موبایل تمام IPهای خارج از کشور را در لایه L3/L4 مسدود کند، هیچ تنظیمی روی *یک* VPS خارجی به‌تنهایی از فیلتر IP عبور نمی‌کند — برای این حالت به یک سرور پل ورودی در ابر داخل فهرست سفید (کاسکاد `entry → exit`) یا یک CDN/reverse-proxy مجاز نیاز است.
   - دستور `easy-remna whitelist check` کشور و ASN/ارائه‌دهنده سرور را تشخیص می‌دهد و حالت مناسب را پیشنهاد می‌کند:
     - `anti-dpi` — پارامترهای `xPaddingBytes` در XHTTP، قطعه‌بندی `scMaxEachPostBytes`، چرخش `xmux` در سمت کلاینت (مقابله با قفل شدن TCP بعد از 16–20 کیلوبایت) و `fragment` روی TLS ClientHello.
     - `cdn` — افزودن **دومین مسیر تصادفی XHTTP `packet-up`** (با `proxy_pass` روی HTTP/1.1 بدون بافر — سازگار با هر CDN/WAF)، دانلود خودکار رنج‌های CIDR کلودفلر / CDNهای فعال در `set_real_ip_from` Nginx **و** `fail2ban ignoreip` (جلوگیری از بن شدن تصادفی CDN)، ساخت هاست پشتیبان `XHTTP-CDN` در پنل و پشتیبانی اختیاری از split `downloadSettings`.
     - `ru-bridge` — پیش‌تنظیم سرور پل ورودی روسیه (Yandex/VK/Selectel و غیره): `packet-up` + `anti-dpi` + `FRAGMENT-OUT` در مسیر TCP بین `پل → Exit` + مسدودسازی دائمی IPهای metadata ابری (`169.254.0.0/16`، `100.64.0.0/10`، `fd00:ec2::254/128`).
     - `--salamander` (به‌صورت پیش‌فرض خاموش) — مبهم‌سازی اختیاری UDP برای Hysteria2 (`finalmask.udp`)؛ **توجه:** با فعال کردن آن، مرورگرها دیگر سایت پوششی HTTP/3 را روی UDP 443 نمی‌بینند (سایت پوششی HTTPS روی TCP همچنان فعال می‌ماند).

## معماری اشتراک‌گذاری پورت 443

<p align="center">
  <img src="docs/images/fa/architecture.svg" alt="معماری پورت 443 TCP/UDP و تانل زنجیره‌ای" width="100%">
</p>

> اگر Hysteria2 غیرفعال باشد (یا نقش `panel` انتخاب شده باشد)، Nginx به‌طور خودکار `listen 443 quic reuseport; http3 on;` بومی را فعال می‌کند.

## مسیریابی MAX و سرویس‌های روسیه (RU)

<p align="center">
  <img src="docs/images/fa/routing.svg" alt="مسیریابی MAX و سرویس‌های روسیه" width="100%">
</p>

## شروع سریع

<p align="center">
  <img src="docs/images/fa/wizard-preview.svg" alt="ویزارد تعاملی wizard و پیکربندی مجدد reconfigure" width="100%">
</p>

### ویزارد تعاملی («پاسخ بده و با خیال راحت تکیه بزن»)

```bash
chmod +x easy-remna.sh
sudo ./easy-remna.sh
# یا به‌صورت صریح (و با انتخاب زبان انگلیسی CLI):
sudo ./easy-remna.sh --lang en wizard
```

- روی **سرور خام**، ویزارد گام‌به‌گام به‌طور خودکار اجرا می‌شود:
  - **حالت سریع (Quick)** (4 تا 5 سوال؛ تمامی اطلاعات ورود، زیردامنه‌ها، کوکی، مسیرها و سایت پوششی به‌طور خودکار تصادفی تولید می‌شوند).
  - **حالت پیشرفته / کامل (Detailed)** (9 گام: نقش سرور، دامنه‌ها، SSL، پنل، ترنسپورت‌ها، دور زدن فهرست سفید، کاسکاد `er-exit://...`، سایت پوششی، فهرست سفید IP برای SSH، بکاپ AES-256، تلگرام و ایمپورت خودکار کاربران).
- روی **سروری که از قبل نصب شده**، اجرای `sudo ./easy-remna.sh` (یا `sudo easy-remna reconfigure`) پیکربندی فعلی را نشان می‌دهد و مستقیماً **پیکربندی مجدد تعاملی** را پیشنهاد می‌کند: بخش‌های دلخواه (`1–11`، مثلاً `5 7 9`) را انتخاب می‌کنید، فقط به سوالات همان بخش‌ها پاسخ می‌دهید، تفاوت «قبلی → جدید» و فهرست سرویس‌های تحت‌تأثیر را می‌بینید و اسکریپت به‌طور خودکار **فقط همان سرویس‌ها** را به‌روز می‌کند (پایگاه داده، کاربران و کلیدهای تغییرنیافته حفظ می‌شوند). همچنین پشتیبانی از شناسایی نرم نصب موجود Remnawave بدون `config.env` وجود دارد.
- تمام سوالات **قبل از شروع** پرسیده می‌شوند: پیش از اجرا، خلاصه‌ای با امکان ویرایش هر گام (`1–9`)، بررسی رکوردهای DNS A یا ذخیره پاسخ‌ها در فایل `.env` (`s`) نمایش داده می‌شود.
- پس از تأیید، نصب **به‌طور کاملاً خودکار** انجام می‌شود (نوار پیشرفت `[k/N]`، تایمر، اجرای خودکار `doctor`، کارت نهایی اطلاعات دسترسی و اعلان در تلگرام).
- آماده‌سازی فایل `.env` از قبل (حتی روی سیستم شخصی و بدون دسترسی `root`):

```bash
./easy-remna.sh wizard --save-only ./my.env
```

### نصب کاملاً خودکار با فایل پیکربندی

```bash
cp examples/config.example.env my.env
nano my.env
sudo ./easy-remna.sh install --non-interactive --config ./my.env
```

پس از نصب، دستور `easy-remna` در سراسر سیستم در دسترس است و تمام اطلاعات دسترسی در `/etc/easy-remna/credentials.txt` (با دسترسی `chmod 600`) ذخیره می‌شود.

## 16 سایت پوششی (Decoy) چندصفحه‌ای

<p align="center">
  <img src="docs/images/fa/decoys-gallery.svg" alt="گالری 16 سایت پوششی چندصفحه‌ای" width="100%">
</p>

| # | شناسه (ID) | نام | موضوع و بخش تعاملی |
|---:|---|---|---|
| 1 | `nordic-arch` | Nordic Frame | دفتر معماری، چیدمان روشن تحریریه، فیلتر پروژه‌ها |
| 2 | `alpine-roast` | Alpine Roast | برشته‌کاری قهوه تخصصی، ماشین‌حساب نسبت دم‌آوری |
| 3 | `veloce-studio` | Veloce Studio | استودیو تاریک برندینگ و موشن‌دیزاین، فیلتر نمونه‌کارها |
| 4 | `helios-solar` | Helios Grid | انرژی خورشیدی، ماشین‌حساب تولید `kWh` و صرفه‌جویی |
| 5 | `meridian-log` | Meridian Notes | وبلاگ مهندسی Linux/PostgreSQL/SRE، فیلتر ابزارها |
| 6 | `botanica-lab` | Botanica Lab | لوازم آرایشی طبیعی، کاتالوگ فرمول‌ها و آکاردئون FAQ |
| 7 | `kinetix-fit` | Kinetix Studio | استودیو پیلاتس و تحرک‌پذیری، برنامه تعاملی هفتگی |
| 8 | `harbor-books` | Harbor Press | انتشارات مستقل کتاب، طراحی کلاسیک serif |
| 9 | `terra-ceramic` | Terra & Kiln | استودیو سرامیک دست‌ساز و دوره‌های سفالگری، فیلتر آثار |
| 10 | `stratos-weather` | Stratos Meteo | پرتال تاریک ایستگاه‌های هواشناسی ساحلی و تله‌متری، فیلتر پست‌ها |
| 11 | `lumen-photo` | Lumen Archive | لابراتوار تاریک عکاسی آنالوگ و چاپ فیلم، فیلتر مجموعه‌ها |
| 12 | `verve-bakery` | Verve Bakehouse | نانوایی صنعتی/سنتی خمیرترش، آکاردئون FAQ تخمیر |
| 13 | `baltic-bike` | Baltic Cycles | کارگاه دوچرخه‌های شهری، ماشین‌حساب اندازه تنه دوچرخه |
| 14 | `solis-vinyl` | Solis Records | فروشگاه تاریک وینیل مستقل و ناشر جاز، فیلتر آثار |
| 15 | `fjord-hotel` | Fjord House | بوتیک‌هتل و سونای هیزمی کنار آبدره، برنامه فصلی |
| 16 | `forma-wood` | Forma Joinery | کارگاه نجاری مبلمان چوب بلوط و گردو، فیلتر محصولات |

### تولید رویه‌ای سایت‌های پوششی (`procedural`)

<p align="center">
  <img src="docs/images/fa/procedural-showcase.svg" alt="نمونه‌هایی از سایت‌های پوششی تولیدشده به روش procedural" width="100%">
</p>

برای آنکه سایت پوششی سرور شما **تضمینی منحصربه‌فرد** باشد (از نظر برند، پالت رنگی، گرافیک SVG و چیدمان با هیچ قالبی یکسان نباشد)، در ویزارد گزینه `procedural` (`p`) را انتخاب کنید یا اجرا کنید:

```bash
# فعال‌سازی سایت پوششی رویه‌ای (برند، شهر، تیم، پالت HSL، SVG و متن‌های یکتا)
sudo easy-remna decoy switch procedural en

# تولید دوباره یک سایت کاملاً جدید و یکتا با 1 دستور (seed جدید)
sudo easy-remna decoy reroll en
sudo easy-remna decoy reroll ru
```

مقدار `DECOY_SEED` در `/etc/easy-remna/config.env` ذخیره می‌شود؛ بنابراین هنگام تغییر تنظیمات دامنه، خروجی قطعی و ثابت است اما با `decoy reroll` کاملاً تغییر می‌کند.

تغییر قالب آماده به‌صورت آنی (همزمان هم HTTPS و هم HTTP/3 را به‌روزرسانی می‌کند):

```bash
sudo easy-remna decoy switch baltic-bike en
sudo easy-remna decoy switch random ru
```

## الگوی مسدودسازی fail2ban (`404 → 429 → 503`)

<p align="center">
  <img src="docs/images/fa/fail2ban-flow.svg" alt="الگوی مسدودسازی fail2ban 404 -> 429 -> 503 -> Recidive" width="100%">
</p>

| جیل (Jail) | محرک | آستانه | بازه زمانی | مدت بن پایه (رشد `×2`) |
|---|---|---|---|---|
| `easy-remna-404` | جستجوی صفحات ناموجود (`404`) | 15 | 1 دقیقه | 15 دقیقه |
| `easy-remna-429` | عبور از `limit_req` در Nginx (`429`) | 8 | 1 دقیقه | 1 ساعت |
| `easy-remna-503` | تشدید `404` تکراری / `limit_conn` (`503`) | 5 | 2 دقیقه | 6 ساعت |
| `easy-remna-chain` | موج تجمعی `404 + 429 + 503` | 20 | 2 دقیقه | 2 ساعت |
| `easy-remna-probe` | اسکنرها (`.env`، `.git`، `wp-login.php`، `../`) | 3 | 5 دقیقه | 24 ساعت |
| `easy-remna-recidive` | مسدودسازی‌های مکرر در هر جیل | 3 | 24 ساعت | **7 روز** |
| `sshd` | تلاش ناموفق ورود SSH (بروت‌فورس) | 5 | 10 دقیقه | 1 ساعت |

## تانل‌های زنجیره‌ای و دور زدن «فهرست سفید» (Whitelist)

<p align="center">
  <img src="docs/images/fa/cascade-whitelist.svg" alt="توپولوژی‌های کاسکاد و دور زدن فهرست سفید" width="100%">
</p>

> 📖 **راهنمای گام‌به‌گام کاسکاد (`Entry → [Mid] → Exit`)، سرور پل روسیه و توزیع بار:** **[`docs/fa/CASCADE.md`](docs/fa/CASCADE.md)**

### دور زدن فهرست سفید به‌عنوان اتصال جداگانه در اشتراک + تنظیم CDN

اگر فقط **یک VPS خارج از کشور** دارید (بدون اجاره سرور دوم در داخل فهرست سفید)، می‌توانید یک منبع CDN شخصی در حالت `cdn` / `single-cdn` مقابل آن قرار دهید. اتصالات مستقیم عادی **بدون تغییر می‌مانند** و دور زدن فهرست سفید به‌عنوان یک **اتصال (`Host`) جداگانه** به اشتراک Remnawave اضافه می‌شود:

```text
اشتراک کاربر (Happ / v2rayNG / v2rayN / Sing-box / Mihomo):
  • DE XHTTP                  — اتصال عادی و سریع (مستقیم به VPS، بدون هزینه CDN)
  • DE Hysteria2              — اتصال عادی UDP/QUIC (مستقیم به VPS، بدون هزینه CDN)
  • DE Обход БС · VK CDN      — اتصال جداگانه (VLESS + XHTTP packet-up, TTL = 0)
  • DE Обход БС · Yandex CDN  — اتصال پشتیبان دوم (با دستور cdn-add)
  • DE Обход БС · Anti-DPI    — اتصال مستقیم Anti-DPI جداگانه (padding + xmux)
```

*(نام پیش‌فرض اتصال‌های دور زدن فهرست سفید در پنل با `--remark` کاملاً قابل سفارشی‌سازی است.)*

> 📖 **راهنمای کامل و گام‌به‌گام برای هر 9 ارائه‌دهنده CDN (VK Cloud، Yandex Cloud، EdgeCenter، Selectel، Gcore، Cloudflare، Fastly، AWS CloudFront، custom) + جدول عیب‌یابی:** **[`docs/fa/CDN-SETUP.md`](docs/fa/CDN-SETUP.md)**

ویژگی‌های کلیدی:
- **اتصال جداگانه + فعال‌سازی خودکار:** هنگام فعال‌سازی، به‌طور خودکار `activeInbounds` نود را به‌روزرسانی می‌کند، `xhttpExtraParams` (`xPaddingBytes`، `scMaxEachPostBytes`، `xmux`، `downloadSettings`) را با سازگاری `v3 → v2.7` ارسال می‌نماید و هنگام `cdn-remove` / `disable` هاست‌های قدیمی را از اشتراک پاک می‌کند.
- **صرفه‌جویی در ترافیک پولی CDN:** به‌صورت پیش‌فرض اتصال `DE Обход БС · ...` در `Default-Squad` قرار می‌گیرد (**در دسترس همه کاربران**)، اما با فلگ `--separate-squad` به اسکواد جداگانه **`Whitelist-Bypass`** منتقل می‌شود (قابل تخصیص انتخابی در پنل).
- **9 پیش‌تنظیم آماده** ([config/cdn-providers.json](config/cdn-providers.json)): `vk`، `yandex`، `edgecenter`، `selectel`، `gcore`، `cloudflare`، `fastly`، `cloudfront`، `custom` (**VLESS + XHTTP `packet-up`**، بدون WebSocket و **بدون Reality**).
- **ضدکش خودکار در Origin (Nginx) + DNS پشت فهرست سفید:** `gzip off;`، `Cache-Control: no-store, max-age=0`، تایم‌اوت `600s` و تفکیک نام دامنه‌های سفارشی CDN در قالب‌های کلاینت از طریق `77.88.8.8` (بدون فیلتر `!geoip:ru`).
- **محافظت در برابر بن شدن CDN در `fail2ban`:** دانلود و تجمیع خودکار رنج‌های IPv4/IPv6 CIDR مربوط به CDNهای فعال + به‌روزرسانی روزانه در `easy-remna-autoupdate.timer`.
- **گزینه‌های اختیاری:** هدر `Origin-Verify` (`--origin-secret`؛ درخواست‌های مستقیم بدون عبور از CDN پاسخ `404` می‌گیرند)، **آینه (Mirror) اشتراک از طریق CDN** (`--proxy-sub`) و **cross-CDN split** (`POST` از یک CDN و `GET` از CDN دیگر).

**شروع سریع در 3 گام:**
1. روی سرور اجرا کنید: `sudo easy-remna whitelist enable --mode cdn --cdn-provider vk --cdn-domain cdn-vk.example.com --origin-secret --proxy-sub`
2. در پنل CDN، یک منبع به مقصد `https://<MAIN_DOMAIN>:443` بسازید و قانون **`TTL = 0` (بدون کش و بدون Gzip)** را برای مسیر ارائه‌شده در خروجی `sudo easy-remna whitelist cdn-guide` تنظیم کنید (جزئیات هر ارائه‌دهنده در [docs/fa/CDN-SETUP.md](docs/fa/CDN-SETUP.md)).
3. با `sudo easy-remna whitelist cdn-test` تست کنید، لیست اتصالات را با `sudo easy-remna whitelist sub-preview` ببینید و اشتراک را در اپلیکیشن کلاینت به‌روزرسانی کنید.

> **محدودیت‌های واقعی:** IP خارجی «خام» بدون CDN و بدون سرور پل داخلی نمی‌تواند فهرست سفید سخت‌گیرانه L3/L4 اپراتور را دور بزند. همچنین باید **حساب کاربری شخصی** در CDN انتخابی داشته باشید (CDNهای روسی بر اساس گیگابایت هزینه دریافت می‌کنند؛ قوانین ToS ارائه‌دهنده را رعایت کنید) و قانون `TTL = 0` روی مسیر XHTTP الزامی است.

## پشتیبان‌گیری، به‌روزرسانی خودکار و انتقال کاربران

<p align="center">
  <img src="docs/images/fa/backup-migrate.svg" alt="انتقال کاربران، بکاپ AES-256 و به‌روزرسانی خودکار" width="100%">
</p>

> 📖 **راهنماهای جامع:** انتقال کاربران از **3X-UI / Marzban / Remnawave** — **[`docs/fa/MIGRATION.md`](docs/fa/MIGRATION.md)** · پشتیبان‌گیری **AES-256 / Telegram / rclone** و مهاجرت به VPS یا دامنه جدید — **[`docs/fa/BACKUP-RESTORE.md`](docs/fa/BACKUP-RESTORE.md)** · نگهداری، امنیت و عیب‌یابی — **[`docs/fa/OPERATIONS.md`](docs/fa/OPERATIONS.md)**.

## دستورات اصلی CLI

```bash
# تغییر زبان رابط کاربری CLI (انگلیسی یا روسی؛ قابل تنظیم با --lang en|ru یا EASY_REMNA_LANG=en)
sudo easy-remna lang en
sudo easy-remna lang ru

# ویزارد، پیکربندی مجدد، عیب‌یابی، وضعیت و چرخش کلیدهای مخفی‌سازی
sudo easy-remna wizard
sudo easy-remna reconfigure
sudo easy-remna status
sudo easy-remna doctor
sudo easy-remna rotate-secrets

# ریدایرکت‌های Nginx
sudo easy-remna nginx redirect-add /panel-go https://panel.example.com/ 302
sudo easy-remna nginx redirect-list
sudo easy-remna nginx redirect-del /panel-go

# به‌روزرسانی‌ها
sudo easy-remna update --run-now
sudo easy-remna update --xray-only
sudo easy-remna update --geo-only

# پشتیبان‌گیری و بازیابی (از جمله انتقال به دامنه جدید)
sudo easy-remna backup create
sudo easy-remna backup restore /var/backups/easy-remna/easy-remna-example.com-....tar.gz
sudo easy-remna backup restore /path/to/backup.tar.gz.enc --domain newdomain.com

# انتقال کاربران (راهنمای کامل: docs/fa/MIGRATION.md)
sudo easy-remna migrate export /root/users.json
sudo easy-remna migrate import /root/users.json --on-conflict skip --dry-run
sudo easy-remna migrate sync --source-url https://old.example.com --source-token rw_xxx
sudo easy-remna migrate from-3xui /root/x-ui.db --dry-run
sudo easy-remna migrate from-3xui /root/x-ui.db --on-conflict skip
sudo easy-remna migrate from-marzban /root/marzban-users.json --dry-run
sudo easy-remna migrate from-marzban --marzban-url https://old.example.com:8000 --marzban-user admin --marzban-pass '...' --dry-run

# دور زدن «فهرست سفید» / DPI (بدون Reality)
sudo easy-remna whitelist check
sudo easy-remna whitelist cdn-providers
sudo easy-remna whitelist enable --mode anti-dpi

# دور زدن فهرست سفید با یک VPS خارجی — اتصال جداگانه در اشتراک (جزئیات: docs/fa/CDN-SETUP.md)
sudo easy-remna whitelist enable --mode cdn --cdn-provider vk --cdn-domain cdn-vk.example.com --origin-secret --proxy-sub
# (برای محدود کردن CDN پولی به کاربران اسکواد Whitelist-Bypass فلگ --separate-squad را اضافه کنید)
# افزودن CDN پشتیبان دوم (با نام دلخواه و/یا دانلود نامتقارن split)
sudo easy-remna whitelist cdn-add --provider yandex --domain cdn-ya.example.com --download-domain cdn-vk.example.com --remark "DE Bypass · Yandex"
sudo easy-remna whitelist cdn-list
sudo easy-remna whitelist sub-preview        # فهرست اتصالات جداگانه اشتراک + قالب‌های vless://
sudo easy-remna whitelist cdn-guide          # برگه راهنمای دقیق برای پنل CDN (Origin، TTL = 0، هدرها)
sudo easy-remna whitelist cdn-test           # بررسی HTTPS و عبور Cache-Control: no-store از CDN
sudo easy-remna whitelist update-cdn-ips     # به‌روزرسانی CIDR تمام CDNهای فعال (نام مستعار: update-cf-ips)
sudo easy-remna whitelist cdn-remove <tag>   # حذف CDN و پاک کردن اتصال آن از اشتراک

# حالت سرور پل روسیه (کاسکاد)، وضعیت و غیرفعال‌سازی
sudo easy-remna whitelist enable --mode ru-bridge --fragment
sudo easy-remna whitelist status
sudo easy-remna whitelist disable

# راه‌اندازی کاسکاد (Entry -> Exit)
# 1. روی سرور Exit:
sudo easy-remna cascade export-token xhttp
# (یا hysteria2)
# 2. روی سرور Entry:
sudo easy-remna cascade add --token "er-exit://..."
# برای چندپرشی (Entry -> Mid -> Exit) فلگ --via <tag-mid> را اضافه کنید
# برای توزیع بار بین چند نود Exit:
sudo easy-remna cascade strategy leastPing
sudo easy-remna cascade apply
sudo easy-remna cascade test
```

## ساختار مخزن

```text
easy-remna/
├── install.sh                   # نصب‌کننده Bootstrap برای اجرا با 1 کلیک از طریق curl
├── easy-remna.sh                # CLI اصلی و اجرای تعاملی
├── config/
│   ├── routing-lists.json       # فهرست دامنه‌های MAX، RU و آدرس فایل‌های geodata
│   └── cdn-providers.json       # پیش‌تنظیم 9 CDN (VK Cloud، Yandex، EdgeCenter، Selectel، Gcore، CF، Fastly، CloudFront، custom)
├── examples/
│   └── config.example.env       # نمونه فایل .env برای نصب --non-interactive
├── lib/
│   ├── common.sh                # توابع کمکی، لاگ‌گیری و مولدهای تصادفی‌سازی
│   ├── wizard.sh                # ویزارد گام‌به‌گام (wizard) و پیکربندی مجدد (reconfigure)
│   ├── remnawave.sh             # Panel (v3+)، Subscription Page، Remnanode، geodata
│   ├── nginx.sh                 # HTTPS + HTTP/3، XHTTP، cookie-gate، ریدایرکت‌ها، Real-IP
│   ├── decoy.sh                 # مدیریت سایت‌های پوششی چندصفحه‌ای (16 قالب + procedural)
│   ├── ssl.sh                   # Let's Encrypt (Certbot ECDSA P-256) + deploy-hook
│   ├── fail2ban.sh              # بن‌های پلکانی 404 → 429 → 503 + probe + recidive
│   ├── firewall.sh              # UFW (22, 80, 443 TCP/UDP) + DOCKER-USER + BBR/QUIC
│   ├── autoupdate.sh            # به‌روزرسانی خودکار پنل، Xray-core (SHA256 + rollback) و geodata
│   ├── backup.sh                # پشتیبان‌گیری (AES-256، Telegram، rclone) و بازیابی
│   ├── cascade.sh               # کاسکاد Entry → [Mid] → Exit و توزیع بار با failover
│   └── whitelist.sh             # دور زدن «فهرست سفید» / DPI (anti-dpi، cdn، ru-bridge)
├── docs/
│   ├── fa/                      # مستندات فارسی (CLIENTS، CDN-SETUP، CASCADE، MIGRATION، BACKUP-RESTORE، OPERATIONS)
│   ├── CLIENTS.md               # راهنمای اتصال کاربران (Happ، v2rayNG، v2rayN، Sing-box، Mihomo)
│   ├── CDN-SETUP.md             # راهنمای گام‌به‌گام هر 9 CDN + عیب‌یابی
│   ├── CASCADE.md               # کاسکاد Entry → [Mid] → Exit، پل ورودی و توزیع بار / failover
│   ├── MIGRATION.md             # راهنمای انتقال کاربران از 3X-UI، Marzban و Remnawave
│   ├── BACKUP-RESTORE.md        # بکاپ (AES-256، Telegram، rclone)، مهاجرت به VPS و دامنه جدید
│   ├── OPERATIONS.md            # DNS/SSL، cookie-gate، UFW، fail2ban، آپدیت، مسیریابی و عیب‌یابی
│   └── images/                  # بنر SVG، نمودارهای معماری/مسیریابی/fail2ban و گالری سایت‌های پوششی
├── tools/
│   ├── remna_api.py             # کلاینت REST API پنل Remnawave v3/v2 + مولد پیکربندی
│   ├── remna_migrate.py         # انتقال کاربران (Remnawave، 3x-ui، Marzban)
│   ├── cdn_helper.py            # مدیر CDN، تجمیع خودکار CIDR و مولد راهنمای پنل CDN
│   ├── generate_decoys.py       # مولد 16 سایت پوششی چندصفحه‌ای + procedural (EN/RU)
│   ├── decoy_themes_extra.py    # 8 قالب پوششی اضافه
│   ├── procedural_decoy.py      # مولد رویه‌ای (برند، پالت HSL، SVG، محتوا)
│   └── generate_readme_assets.py # مولد تصاویر SVG برای README
└── tests/
    └── verify.sh                # بررسی خودکار محلی (12 مرحله)
```

## ویرایش فهرست‌های MAX و RU

تمام دامنه‌ها و منابع geodata در فایل [config/routing-lists.json](config/routing-lists.json) قرار دارند. پس از ویرایش، پروفایل و قالب‌های کلاینت را از طریق `tools/remna_api.py` یا اجرای مجدد `easy-remna cascade apply` (یا `sudo easy-remna whitelist apply`) به‌روزرسانی کنید.

## بررسی محلی (تست‌ها)

```bash
bash tests/verify.sh
```

## قدردانی و تشکر

`easy-remna` یک **نصب‌کننده خودکار مستقل و ساخته‌شده توسط جامعه کاربری (independent community installer)** است که تنها به لطف تلاش ارزشمند توسعه‌دهندگان و پژوهشگران دنیای متن‌باز (open-source) ممکن شده است. سپاس فراوان از:

### پنل مدیریت
- **تیم [Remnawave](https://github.com/remnawave)** ([مستندات](https://docs.rw)) — برای پنل مدیریت مدرن، سریع و خوش‌ساخت (`backend`، `subscription-page`، `node`)، REST API v3 کاربردی و توسعه فعال اکوسیستم. *(`easy-remna` پروژه رسمی Remnawave نیست.)*

### هسته‌ها، پروتکل‌ها و ترنسپورت‌ها
- **[Project X / XTLS (`Xray-core`)](https://github.com/XTLS/Xray-core)** — برای VLESS، ترنسپورت XHTTP (`packet-up`، `xmux`، `downloadSettings`)، قطعه‌بندی TLS ClientHello و پشتیبانی بومی از Hysteria2.
- **[Aperture Internet Laboratory (`Hysteria 2`)](https://github.com/apernet/hysteria)** — برای پروتکل Hysteria 2 بر بستر QUIC و ایده پوشش HTTP/3 masquerade.
- **[SagerNet (`sing-box`)](https://github.com/SagerNet/sing-box)** — برای هسته جامع چندپلتفرمی و قالب rule-set با پسوند `.srs`.
- **[MetaCubeX (`mihomo`)](https://github.com/MetaCubeX/mihomo)** — برای توسعه هسته Mihomo (Clash Meta) و قوانین باینری `.mrs`.

### داده‌های جغرافیایی، مسیریابی و اطلاعات شبکه
- **[runetfreedom (`russia-v2ray-rules-dat`)](https://github.com/runetfreedom/russia-v2ray-rules-dat)** — برای پایگاه‌های `geoip.dat` و `geosite.dat` روسی که به‌طور منظم همراه با هش SHA256 به‌روزرسانی می‌شوند.
- **[SagerNet `sing-geoip`](https://github.com/SagerNet/sing-geoip) / [`sing-geosite`](https://github.com/SagerNet/sing-geosite)** و **[MetaCubeX `meta-rules-dat`](https://github.com/MetaCubeX/meta-rules-dat)** — برای مجموعه قوانین آماده مسیریابی سمت کلاینت.
- **[RIPE NCC (`RIPEstat`)](https://stat.ripe.net/)** — برای API باز BGP که دریافت و تجمیع خودکار رنج‌های CIDR معتبر CDNها را ممکن می‌سازد.

### اپلیکیشن‌های کلاینت و پنل‌های مشابه
- سازندگان و نگه‌دارندگان **[Happ](https://www.happ.su/)**، **[v2rayNG](https://github.com/2dust/v2rayNG)**، **[v2rayN](https://github.com/2dust/v2rayN)**، **[Karing](https://github.com/KaringX/karing)**، **[FlClash](https://github.com/chen08209/FlClash)**، **[Clash Verge Rev](https://github.com/clash-verge-rev/clash-verge-rev)** و **[Hiddify](https://github.com/hiddify/hiddify-app)** — برای کلاینت‌های کاربردی با پشتیبانی از XHTTP، Hysteria2 و مسیریابی منعطف.
- تیم‌های **[3X-UI (`MHSanaei/3x-ui`)](https://github.com/MHSanaei/3x-ui)** و **[Marzban (`Gozargah/Marzban`)](https://github.com/Gozargah/Marzban)** — برای نقش بزرگشان در زیرساخت self-hosted متن‌باز.

### زیرساخت پایه و امنیت
- توسعه‌دهندگان **[Nginx](https://nginx.org/)**، **[PostgreSQL](https://www.postgresql.org/)**، **[Valkey](https://github.com/valkey-io/valkey)**، **[Docker](https://www.docker.com/)**، **[Let's Encrypt](https://letsencrypt.org/)** و **[EFF Certbot](https://certbot.eff.org/)**، **[Fail2ban](https://github.com/fail2ban/fail2ban)**، **UFW / Netfilter (`iptables`)**، **[OpenSSL](https://www.openssl.org/)**، **[rclone](https://github.com/rclone/rclone)**، **jq**، **SQLite** و **Python**.
- تمام پژوهشگران و نویسندگان تحلیل‌های فنی درباره DPI / XHTTP / «فهرست سفید» (از جمله اعضای جامعه متن‌باز مقابله با سانسور) و همچنین کاربرانی که باگ‌ها *(و غلط‌های املایی در بنرهای ASCII!)* را گزارش می‌کنند و به بهتر شدن این ابزار کمک می‌رسانند.

### نماد پروژه و حامیان پشمالو 🐾
- **[رِمی (Remmy)](docs/images/fa/mascot.svg)** — گربه نماد رسمی پروژه و نگهبان همیشه بیدار پورت `443` که در README و بنر CLI به شما خوش‌آمد می‌گوید.
- **تمام گربه‌های تیم نمودارها** — گربه مدیر سیستم عینکی، گربه کنجکاو آنتن‌به‌سر، گربه پلیس ترافیک `DIRECT`/`BLOCK`، گربه خوشتیپ با عینک آفتابی، چهار گربه نگهبان `fail2ban` (`404 → 429 → 503 → Recidive`)، گربه کارآگاه با کلاه و تک‌عینک، گربه جادوگر `wizard`، گربه آرام با فنجان قهوه، گربه نقاش با کلاه بره، مینی‌گربه‌های رویه‌ای، گربه نینجا روی ابر CDN، گربه پیک انتقال کاربران، نگهبان خواب‌آلود بکاپ‌های شبانه و گربه‌هایی که آسوده روی ترمینال و نود پشتیبان failover چرت می‌زنند.
- **و همه گربه‌های دنیا** — خانگی، خیابانی و پناهگاهی؛ آن‌هایی که وسط استقرار سرور روی کیبورد قدم می‌زنند، روی روتر و لپ‌تاپ گرم می‌شوند، در روزهای سخت خرخر می‌کنند و به ما یادآوری می‌کنند اینترنت اصلاً برای چه ساخته شده است.

> اگر `easy-remna` برایتان مفید بوده است، پیش از هر چیز با دادن ستاره (★) و حمایت مالی از توسعه‌دهندگان **Remnawave**، **Xray-core**، **Hysteria**، **sing-box**، **mihomo** و **runetfreedom** حمایت کنید!
>
> 🐾 **و یک خواهش صمیمانه دیگر از طرف ما و رِمی:** اگر برایتان مقدور است، حتی با مبلغی اندک، تهیه غذا و دارو، کار داوطلبانه یا بازنشر آگهی‌های واگذاری، از **یک پناهگاه معتبر حیوانات بی‌سرپرست** در شهر خود (یا انجمن‌های مورد اعتماد حمایت از حیوانات) پشتیبانی کنید. هیچ کمکی کوچک نیست — حتی هزینه یک فنجان قهوه واقعاً ارزشمند و حیاتی است. 💛
