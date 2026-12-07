[🇷🇺 Русский](../OPERATIONS.md) · [🇬🇧 English](../en/OPERATIONS.md) · **🇮🇷 فارسی** · [🇨🇳 简体中文](../zh-CN/OPERATIONS.md) · [⬅ README](../../README.fa.md)

# نگهداری، DNS/SSL، امنیت و عیب‌یابی

مرجع کار روزمره با `easy-remna`: آماده‌سازی DNS و Let's Encrypt (از جمله Cloudflare DNS-01)، ورود به پنل و چرخش کلیدهای محرمانه، فایروال، `fail2ban`، سایت‌های پوششی، به‌روزرسانی‌های خودکار، ویرایش فهرست‌های مسیریابی و عیب‌یابی.

---

## فهرست مطالب

1. [آماده‌سازی DNS و SSL (HTTP-01 / Cloudflare DNS-01)](#1-آمادهسازی-dns-و-ssl-http-01--cloudflare-dns-01)
2. [ورود به پنل (`cookie-gate`) و چرخش کلیدهای محرمانه](#2-ورود-به-پنل-cookie-gate-و-چرخش-کلیدهای-محرمانه)
3. [ریدایرکت‌های Nginx](#3-ریدایرکتهای-nginx)
4. [فایروال (UFW + `DOCKER-USER`) و تغییر پورت SSH](#4-فایروال-ufw--docker-user-و-تغییر-پورت-ssh)
5. [مدیریت `fail2ban` (`404 → 429 → 503`)](#5-مدیریت-fail2ban-404--429--503)
6. [سایت‌های پوششی (16 قالب + `procedural`)](#6-سایتهای-پوششی-16-قالب--procedural)
7. [بروزرسانی‌ها و بازگشت خودکار `Xray-core`](#7-بروزرسانیها-و-بازگشت-خودکار-xray-core)
8. [دامنه‌های سفارشی در مسیریابی (`routing-lists.json`)](#8-دامنههای-سفارشی-در-مسیریابی-routing-listsjson)
9. [تشخیص کامل و رفع مشکلات](#9-تشخیص-کامل-و-رفع-مشکلات)
10. [حذف کامل `easy-remna`](#10-حذف-کامل-easy-remna)

---

## 1. آماده‌سازی DNS و SSL (HTTP-01 / Cloudflare DNS-01)

> **از دامنه‌های `.ru` / `.su` / `.рф`** برای سرور خارج از کشور استفاده نکنید — این دامنه‌ها در کلاینت شامل قانون `DIRECT` و در سرور شامل `BLOCK` می‌شوند *(استثنا: پل ورودی روسیه با `--role entry`)*.

### روش A — زیردامنه‌های تصادفی مجزا *(پیشنهادی)*

به‌طور پیش‌فرض، ویزارد زیردامنه‌های خنثی و بدون کلمات `panel`/`sub`/`vpn` می‌سازد (مثلاً `edge-a7k2m9p4.example.com` و `media-x9q3b1n8.example.com` — امن برای لاگ‌های عمومی Certificate Transparency در Let's Encrypt).

- **ساده‌ترین حالت:** از قبل **2 رکورد** در پنل DNS اضافه کنید (پروکسی/ابر **خاموش**، حالت «DNS only»):
  ```text
  A   @    ->  <SERVER_IP>
  A   *    ->  <SERVER_IP>
  ```
- **یا به‌صورت دقیق:** ویزارد زیردامنه‌های تولیدشده را نمایش می‌دهد و منتظر می‌ماند تا رکوردهای `A` را اضافه کنید (با بررسی خودکار DNS پیش از اجرای Certbot).

### روش B — حالت تک‌دامنه (`SINGLE_DOMAIN_MODE="true"`)

تنها به **یک** رکورد `A @ -> <SERVER_IP>` نیاز است. پنل پشت `cookie-gate` روی `MAIN_DOMAIN` پنهان می‌شود و اشتراک‌ها در یک مسیر تصادفی 12 کاراکتری `https://example.com/<SUB_PREFIX>/<shortUuid>` سرو می‌شوند.

### روش C — Cloudflare DNS-01 (`SSL_METHOD="dns-cloudflare"`)

امکان صدور گواهی بدون نیاز به باز بودن HTTP-01 را فراهم می‌کند:
1. وارد Cloudflare شوید → **My Profile → API Tokens → Create Token**.
2. قالب **Edit zone DNS** را انتخاب کنید:
   - Permissions: `Zone` → `DNS` → `Edit`
   - Zone Resources: `Include` → `Specific zone` → `example.com`
3. توکن را کپی کرده و در ویزارد وارد نمایید (`گام 3 → 2`). توکن در `/etc/easy-remna/cloudflare.ini` (`chmod 600`) ذخیره می‌شود.

### دستورات مدیریت SSL

```bash
sudo easy-remna ssl status             # تاریخ انقضا و دامنه‌های گواهی SAN (ECDSA P-256)
sudo easy-remna ssl renew --dry-run    # تست ایمن تمدید خودکار
sudo easy-remna ssl issue              # صدور یا گسترش گواهی SAN
```

پس از هر تمدید، اسکریپت deploy-hook در مسیر `/etc/letsencrypt/renewal-hooks/deploy/easy-remna-reload.sh` به‌طور خودکار اجرا می‌شود — **Nginx** را `reload` و **`remnanode`** را `restart` می‌کند (تا Hysteria2 کلید جدید را دریافت کند).

---

## 2. ورود به پنل (`cookie-gate`) و چرخش کلیدهای محرمانه

تمامی اطلاعات دسترسی در **`/etc/easy-remna/credentials.txt`** (`chmod 600`) ذخیره شده‌اند:

```bash
sudo cat /etc/easy-remna/credentials.txt
```

- هنگام باز کردن دامنه پنل **بدون** لینک محرمانه، Nginx یک **سایت پوششی عادی** نمایش می‌دهد (پنل از دید اسکنرها کاملاً نامرئی است).
- برای ورود، لینک کامل ورود (`https://<panel>/auth/login?<param>=<secret>`) یا ریدایرکت کوتاه (`https://<main>/<random>`) را باز کنید — مرورگر یک کوکی `HttpOnly; Secure; SameSite=Lax` با اعتبار 30 روز دریافت می‌کند.
- برای «پنهان کردن» دوباره پنل روی همان مرورگر، لینک بازنشانی `cookie-gate` (`https://<panel>/<logout-random>`) را باز کنید.
- درخواست‌های API با هدر `Authorization: Bearer <REMNA_API_TOKEN>` (ربات‌ها، اسکریپت‌ها، `migrate`) **بدون** نیاز به کوکی کار می‌کنند.

### چرخش مقادیر محرمانه (اگر لینک پنل لو رفت)

```bash
sudo easy-remna rotate-secrets
```

به‌صورت آنی `PANEL_COOKIE_NAME`، `PANEL_SECRET_PARAM`، `PANEL_SECRET_KEY`، `PANEL_REDIRECT_PATH`، `PANEL_LOGOUT_PATH` و `SUB_REDIRECT_PATH` را از نو تولید می‌کند، Nginx را reload می‌نماید و `credentials.txt` را به‌روز می‌کند. **اشتراک‌های فعال کاربران (`SUB_DOMAIN/SUB_PREFIX`) هیچ تغییری نمی‌کنند!**

---

## 3. ریدایرکت‌های Nginx

کاربردی برای ساخت لینک‌های کوتاه به پنل، راهنما، ربات تلگرام یا ریدایرکت آدرس‌های قدیمی پس از مهاجرت:

```bash
sudo easy-remna nginx redirect-add /bot https://t.me/my_vpn_bot 302
sudo easy-remna nginx redirect-add /old-sub https://new-sub.example.com/ 301
sudo easy-remna nginx redirect-list
sudo easy-remna nginx redirect-del /bot
sudo easy-remna nginx reload
```

در صورت بروز خطای نحوی در `nginx -t`، قانون به‌طور خودکار به حالت قبل برگردانده می‌شود.

---

## 4. فایروال (UFW + `DOCKER-USER`) و تغییر پورت SSH

به‌صورت عمومی **دقیقاً 4 قانون** باز است:
- **`<SSH_PORT>/tcp`** (پیش‌فرض `22/tcp`)
- **`80/tcp`** (ACME HTTP-01 + ریدایرکت 301 → HTTPS)
- **`443/tcp`** (Nginx HTTPS + VLESS XHTTP)
- **`443/udp`** (Hysteria2 + سایت پوششی HTTP/3)

تمام پورت‌های Docker (`3000`، `3001`، `3010`، `6767`) به `127.0.0.1` متصل شده‌اند و سرویس `easy-remna-docker-fw.service` زنجیره `DOCKER-USER` را می‌بندد تا Docker نتواند UFW را دور بزند.

### نحوه تغییر ایمن پورت SSH

1. ابتدا مقدار `Port` را در `/etc/ssh/sshd_config` تغییر دهید، پورت جدید را موقتاً باز کنید (`sudo ufw allow 22222/tcp`) و `sshd` را ری‌استارت نمایید.
2. **ورود SSH را در یک پنجره ترمینال جدید تست کنید** و پنجره فعلی را نبندید!
3. سپس فایروال را اعمال کنید: `easy-remna` خودش پورت واقعی را از طریق `sshd -T` تشخیص می‌دهد و پورت قدیمی `22/tcp` را می‌بندد:
   ```bash
   sudo easy-remna firewall apply
   sudo easy-remna firewall status
   ```

### باز کردن `NODE_PORT` فقط برای IP پنل راه‌دور

```bash
sudo easy-remna firewall allow-panel 203.0.113.50
```

---

## 5. مدیریت `fail2ban` (`404 → 429 → 503`)

اکشن `easy-remna-drop` IP متخلف را همزمان روی **TCP و UDP** مسدود می‌کند (محافظت از هم HTTPS/XHTTP و هم Hysteria2/QUIC). مدت مسدودسازی به‌صورت نمایی (`×2` تا سقف `14d`) افزایش می‌یابد.

```bash
# وضعیت تمام 7 جیل (sshd, 404, 429, 503, chain, probe, recidive)
sudo easy-remna fail2ban status

# رفع مسدودیت (unban) IP خودتان
sudo easy-remna fail2ban unban 203.0.113.10

# افزودن دائمی IP خانه/دفتر یا IP سرور Entry به فهرست سفید
sudo easy-remna fail2ban whitelist 203.0.113.10

# تغییر آستانه‌های 404/429/503 به‌صورت تعاملی
sudo easy-remna reconfigure   # بخش 8
```

> **به‌اشتباه خودتان را در SSH بن کردید؟** از طریق کنسول وب (VNC / Serial) در پنل ارائه‌دهنده سرور وارد شوید و اجرا کنید:
> `fail2ban-client unban <YOUR_IP>` و `easy-remna fail2ban whitelist <YOUR_IP>`.

---

## 6. سایت‌های پوششی (16 قالب + `procedural`)

هر سایت شامل 6 صفحه + صفحات `404`/`429`/`503` + `robots.txt`/`sitemap.xml`/`favicon.svg`/`manifest.json` با **0 لینک یا CDN خارجی** است و همزمان روی **HTTPS (`TCP 443`)** و **HTTP/3 (`UDP 443`)** بدون احراز هویت ارائه می‌شود.

```bash
easy-remna decoy list                       # فهرست 16 قالب آماده + procedural
sudo easy-remna decoy switch baltic-bike en # تغییر به قالب آماده (en / ru)
sudo easy-remna decoy switch random ru      # انتخاب تصادفی از بین 16 قالب
sudo easy-remna decoy switch procedural en  # سایت رویه‌ای یکتا (برند، پالت، SVG، متن‌ها)
sudo easy-remna decoy reroll en             # تولید یک سایت یکتای جدید (DECOY_SEED جدید)
```

---

## 7. بروزرسانی‌ها و بازگشت خودکار `Xray-core`

تایمر `easy-remna-autoupdate.timer` هر روز ساعت `04:15` (+ تأخیر تصادفی تا 30 دقیقه):
1. یک **دامپ سریع pre-update از پایگاه داده** می‌گیرد (`/var/backups/easy-remna/db-snapshots/`).
2. ایمیج‌های Docker (`remnawave/backend`، `remnawave/subscription-page`، `remnawave/node`) را به‌روزرسانی می‌کند.
3. آخرین نسخه **`XTLS/Xray-core`** را با بررسی **SHA256 (`.dgst`)** دریافت می‌کند؛ اگر `remnanode` اجرا نشود، **به‌طور خودکار به باینری قبلی برمی‌گردد (rollback)** و هشدار به تلگرام می‌فرستد!
4. فایل‌های `ru-geoip.dat` / `ru-geosite.dat` (`runetfreedom`) را به‌روز می‌کند.
5. در صورت فعال بودن CDN، رنج‌های IP معتبر CDNهای فعال را به‌روزرسانی می‌نماید.

```bash
sudo easy-remna update --run-now     # اجرای چرخه کامل همین حالا
sudo easy-remna update --xray-only   # فقط به‌روزرسانی Xray-core
sudo easy-remna update --geo-only    # فقط به‌روزرسانی RU geodata
sudo easy-remna update --enable      # فعال‌سازی تایمر systemd
sudo easy-remna update --disable     # غیرفعال‌سازی تایمر systemd

# به‌روزرسانی خود اسکریپت easy-remna از GitHub (بدون بازنشانی تنظیمات و client-templates!)
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --update-only
```

---

## 8. دامنه‌های سفارشی در مسیریابی (`routing-lists.json`)

تمام فهرست‌های دامنه در `/opt/easy-remna/config/routing-lists.json` قرار دارند:
- `max_block.domain_suffix` / `domain_full` / `ip_cidr` — مسدودسازی قطعی (قانون شماره 1 در سرور و کلاینت)؛
- `ru_services.extra_domain_suffix` — دامنه‌های اضافه (`BLOCK` در سرور، `DIRECT` در کلاینت).

پس از ویرایش، تغییرات را اعمال کنید:

```bash
# 1. بررسی معتبر بودن ساختار JSON
python3 -m json.tool /opt/easy-remna/config/routing-lists.json >/dev/null

# 2. بازتولید پروفایل Xray (با تست 'xray run -test') و قالب‌های کلاینت در پنل
sudo easy-remna whitelist apply
# (اگر کاسکاد روی سرور فعال است، این دستور را نیز اجرا کنید: sudo easy-remna cascade apply)
```

---

## 9. تشخیص کامل و رفع مشکلات

### دستورات پایه بررسی وضعیت

```bash
sudo easy-remna status               # کانتینرهای Docker و تمام تایمرهای systemd
sudo easy-remna doctor               # بررسی خودکار Nginx، SSL، HTTPS، HTTP/3، نبود Reality، MAX #1 و پورت‌ها
sudo nginx -t                        # بررسی صحت پیکربندی Nginx
ss -tulnp | grep -E ':(22|80|443) '  # بررسی سرویس‌های گوش‌دهنده روی پورت‌های عمومی
docker ps -a                         # وضعیت کانتینرها
docker logs --tail 50 remnawave      # لاگ‌های پنل
docker logs --tail 50 remnanode      # لاگ‌های نود Xray-core
tail -n 50 /var/log/easy-remna.log   # لاگ نصب‌کننده
```

### مشکلات رایج

| نشانه | علت | راه‌حل |
|---|---|---|
| Certbot گواهی صادر نمی‌کند (`Connection refused` / `NXDOMAIN`) | رکورد `A` هنوز منتشر نشده، «ابر نارنجی» Cloudflare روشن است یا پورت `80` توسط Apache/Caddy اشغال شده | خروجی `dig +short example.com` را بررسی کنید. هنگام HTTP-01 پروکسی Cloudflare را خاموش کنید (یا `dns-cloudflare` را انتخاب نمایید). پورت `80` را آزاد کنید: `ss -tlnp \| grep :80`. |
| دامنه پنل به‌جای صفحه ورود، سایت پوششی را باز می‌کند | کوکی `cookie-gate` در مرورگر وجود ندارد | لینک کامل ورود (دارای `?k...=...`) را از `sudo cat /etc/easy-remna/credentials.txt` باز کنید. |
| خطای `502 Bad Gateway` روی دامنه پنل | کانتینر `remnawave` هنوز در حال بالا آمدن است یا پایگاه داده متوقف شده | 30 ثانیه صبر کنید و `docker ps` و `docker logs --tail 50 remnawave` را چک نمایید. |
| `remnanode` اجرا نمی‌شود / در وضعیت `Restarting` است | خطای `SECRET_KEY`، نبود `/etc/letsencrypt/live/<domain>/` یا اشغال بودن UDP `443` | `docker logs --tail 50 remnanode` را بررسی کنید. مطمئن شوید `ss -ulnp \| grep :443` توسط Nginx اشغال نشده (با Hy2 فعال، باید `xray` روی UDP 443 گوش دهد). |
| HTTP/3 پاسخ نمی‌دهد در حالی که HTTPS کار می‌کند | گزینه `WL_HY2_SALAMANDER=true` فعال است یا اپراتور UDP 443 را می‌بندد | `sudo easy-remna whitelist status` را بررسی کنید. برای بازگرداندن سایت پوششی HTTP/3: `--no-salamander`. |
| صفحه اشتراک بدون استایل یا با خطا باز می‌شود | ناهماهنگی `SUB_PREFIX` بین Nginx و `remnawave-subscription-page` | دوباره اعمال کنید: `sudo easy-remna reconfigure` → بخش `1` (یا `sudo easy-remna nginx reload`). |
| پس از `docker compose up` دستی، فایل `xhttp.sock` در لاگ خالی/ناموجود است | پوشه `/dev/shm/remnawave` پس از تغییر از بین رفته است | اجرا کنید: `sudo systemd-tmpfiles --create /etc/tmpfiles.d/easy-remna.conf && sudo docker restart remnanode`. |
| نیاز به دور زدن فهرست سفید با CDN یا انتقال کاربران | — | راهنماهای [`docs/fa/CDN-SETUP.md`](CDN-SETUP.md) و [`docs/fa/MIGRATION.md`](MIGRATION.md) را ببینید. |

---

## 10. حذف کامل `easy-remna`

```bash
sudo easy-remna uninstall
```

اسکریپت تأیید می‌گیرد و پیشنهاد می‌کند پیش از حذف یک نسخه پشتیبان نهایی تهیه شود. کانتینرها، تنظیمات Nginx، `fail2ban` و تایمرهای `easy-remna` حذف می‌شوند؛ **گواهی‌های `/etc/letsencrypt` و نسخه‌های پشتیبان در `/var/backups/easy-remna` حفظ می‌شوند**.
