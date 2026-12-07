[🇷🇺 Русский](../MIGRATION.md) · [🇬🇧 English](../en/MIGRATION.md) · **🇮🇷 فارسی** · [🇨🇳 简体中文](../zh-CN/MIGRATION.md) · [⬅ README](../../README.fa.md)

# راهنمای گام‌به‌گام: انتقال کاربران از 3X-UI، Marzban (و پنل Remnawave دیگر)

`easy-remna` دارای ابزار مهاجرت داخلی ([`tools/remna_migrate.py`](../../tools/remna_migrate.py)، بدون هیچ وابستگی خارجی) است که به شما اجازه می‌دهد کاربران را به‌صورت ایمن به **Remnawave v3+ / v2.7+** منتقل کنید؛ با امکان پیش‌نمایش (`--to-json`، `--dry-run`)، حفظ UUID و رمزها و کنترل تداخل نام‌های کاربری.

> **مهم:** `easy-remna` از **VLESS + XHTTP + TLS** (`TCP 443`) و **Hysteria2** (`UDP 443`) **بدون Reality** استفاده می‌کند. لینک‌های قدیمی `vless://...security=reality` یا `vmess://` پس از انتقال کار نخواهند کرد — کاربران به **لینک اشتراک جدید Remnawave** نیاز دارند (اما `vlessUuid`، رمزها، محدودیت حجم و تاریخ انقضای آن‌ها به‌طور خودکار حفظ و منتقل می‌شود).

---

## فهرست مطالب

1. [چه مواردی منتقل می‌شوند و چه مواردی نه](#1-چه-مواردی-منتقل-میشوند-و-چه-مواردی-نه)
2. [اصول کلی مهاجرت ایمن](#2-اصول-کلی-مهاجرت-ایمن)
3. [انتقال از 3X-UI (فایل SQLite `x-ui.db` یا JSON)](#3-انتقال-از-3x-ui-فایل-sqlite-x-uidb-یا-json)
4. [انتقال از Marzban (Live API یا JSON)](#4-انتقال-از-marzban-live-api-یا-json)
5. [نکته تکمیلی: انتقال از پنل Remnawave دیگر](#5-نکته-تکمیلی-انتقال-از-پنل-remnawave-دیگر)
6. [ایمپورت تعاملی از طریق منو / ویزارد](#6-ایمپورت-تعاملی-از-طریق-منو--ویزارد)
7. [فلگ‌های مهاجرت و انتخاب اسکوادها](#7-فلگهای-مهاجرت-و-انتخاب-اسکوادها)
8. [کارهایی که پس از انتقال باید انجام دهید (چک‌لیست)](#8-کارهایی-که-پس-از-انتقال-باید-انجام-دهید-چکلیست)
9. [عیب‌یابی و خطاهای رایج](#9-عیبیابی-و-خطاهای-رایج)

---

## 1. چه مواردی منتقل می‌شوند و چه مواردی نه

### مقایسه نگاشت فیلدها

| فیلد در Remnawave | از **3X-UI** (`x-ui.db` / JSON) | از **Marzban** (API / JSON) | توضیح |
|---|---|---|---|
| `username` | `email` *(جایگزین: `id`)* | `username` | پاک‌سازی به `[a-zA-Z0-9_-]` با طول `3..36` کاراکتر |
| `status` | `enable`: `true → ACTIVE`، `false → DISABLED` | `active → ACTIVE`، `disabled → DISABLED`، `limited → LIMITED`، `expired → EXPIRED`، **`on_hold → DISABLED`** | کاربران `on_hold` در Marzban با وضعیت `DISABLED` ثبت می‌شوند |
| `vlessUuid` | `id` *(در صورت معتبر بودن UUID 36 کاراکتری)* | `proxies.vless.id` | به‌صورت پیش‌فرض حفظ می‌شود (با `--regenerate-secrets` جدید ساخته می‌شود) |
| `trojanPassword` | `password` | `proxies.trojan.password` | به‌صورت پیش‌فرض حفظ می‌شود |
| `ssPassword` | — | `proxies.shadowsocks.password` | به‌صورت پیش‌فرض حفظ می‌شود |
| `shortUuid` | `subId` | — | توکن اشتراک 3X-UI را حفظ می‌کند (در صورت آزاد بودن) |
| `trafficLimitBytes` | `totalGB` *(در دیتابیس 3X-UI بر حسب بایت ذخیره می‌شود)* | `data_limit` *(بایت)* | `0` = نامحدود |
| `trafficLimitStrategy` | `NO_RESET` | `no_reset → NO_RESET`، `day → DAY`، `week → WEEK`، `month → MONTH`، **`year → NO_RESET`** | ریست سالانه به `NO_RESET` تبدیل می‌شود |
| `expireAt` | `expiryTime` *(Unix میلی‌ثانیه/ثانیه)* | `expire` *(Unix ثانیه)* | `0` یا خالی → `2099-12-31T23:59:59.000Z` |
| `telegramId` | `tgId` *(اگر عددی باشد)* | — | مناسب برای اتصال به ربات تلگرام |
| `hwidDeviceLimit` | `limitIp` *(اگر `> 0`)* | — | محدودیت تعداد دستگاه‌ها |
| `description` | `migrated from 3x-ui (<remark>)` | `note` *(یا `migrated from Marzban`)* | حداکثر 500 کاراکتر |

### مواردی که به‌طور خودکار منتقل **نمی‌شوند** (پیشاپیش در نظر بگیرید)

- **ترافیک مصرف‌شده قبلی** (`up + down` در 3X-UI و `used_traffic` در Marzban) — فقط *سقف حجم* منتقل می‌شود و شمارنده مصرف در پنل جدید از `0` آغاز می‌گردد.
- **تایمر «شروع انقضا پس از اولین اتصال»** در 3X-UI (`expiryTime < 0`) — به بدون انقضا (`2099-12-31T23:59:59.000Z`) تبدیل می‌شود. این کاربران را پیشاپیش در خروجی `--to-json` بررسی کنید.
- **پروتکل‌های VMess / Shadowsocks / کلیدهای Reality** — کاربران به اینباندهای جدید Remnawave (`VLESS + XHTTP + TLS`، `Hysteria2` و در صورت فعال بودن `CDN bypass`) متصل می‌شوند.
- **مقادیر تکراری `email` در اینباندهای مختلف 3X-UI** — اولین مورد انتخاب می‌شود (در Remnawave هر کاربر به‌طور خودکار به تمام اینباندهای اسکواد خود دسترسی دارد).

---

## 2. اصول کلی مهاجرت ایمن

```mermaid
flowchart LR
    A["1. Export dump (x-ui.db / Marzban)"] --> B["2. Backup (backup create)"]
    B --> C["3. Inspect (--to-json)"]
    C --> D["4. Dry run (--dry-run)"]
    D --> E["5. Import (--on-conflict skip)"]
    E --> F["6. Delete dumps with UUIDs"]
```

پیش از ایمپورت روی سرور جدید `easy-remna`، همیشه یک بکاپ از پایگاه داده بگیرید تا در صورت نیاز در چند ثانیه به حالت قبل برگردید:

```bash
sudo easy-remna backup create
```

---

## 3. انتقال از 3X-UI (فایل SQLite `x-ui.db` یا JSON)

### گام 1. دریافت پایگاه داده `x-ui.db` از سرور قدیمی

#### اگر 3X-UI مستقیماً روی سیستم نصب است (معمولاً `/etc/x-ui/x-ui.db`)

روی **سرور قدیمی** یک کپی سالم و سازگار از SQLite بگیرید (حتی هنگام روشن بودن 3X-UI امن است و ژورنال WAL را تخلیه می‌کند!):

```bash
# روش 1 (پیشنهادی، با sqlite3):
sqlite3 /etc/x-ui/x-ui.db ".backup '/tmp/x-ui-backup.db'"

# روش 2 (اگر sqlite3 نصب نیست — پنل را لحظه‌ای متوقف کنید):
systemctl stop x-ui && cp /etc/x-ui/x-ui.db /tmp/x-ui-backup.db && systemctl start x-ui
```

#### اگر 3X-UI داخل Docker اجرا می‌شود

```bash
# یافتن نام کانتینر (معمولاً 3x-ui)
docker ps --format '{{.Names}}'
# کپی پایگاه داده از کانتینر
docker cp 3x-ui:/etc/x-ui/x-ui.db /tmp/x-ui-backup.db
# (یا از volume روی هاست، اغلب /opt/3x-ui/db/x-ui.db یا ~/3x-ui/db/x-ui.db)
```

#### انتقال فایل به سرور جدید (با `scp`)

روی **سرور قدیمی** (یا کامپیوتر شخصی) اجرا کنید:

```bash
chmod 600 /tmp/x-ui-backup.db
scp /tmp/x-ui-backup.db root@<NEW_SERVER_IP>:/root/x-ui.db
```

> **روش جایگزین از پنل وب 3X-UI:** وارد 3X-UI شوید → **Settings → Export Database** (فایل `x-ui.db` دانلود می‌شود) و آن را در `/root/x-ui.db` روی سرور جدید آپلود کنید.
>
> **روش جایگزین با JSON:** دستور `from-3xui` فایل‌های JSON را با قالب‌های زیر نیز می‌پذیرد:
> - آرایه‌ای از اینباندها `[{"remark": "...", "settings": "{...}"}]`؛
> - خروجی API 3X-UI از `/panel/api/inbounds/list` (`{"obj": [...]}`)؛
> - آبجکت `{"inbounds": [...]}` یا `{"clients": [...]}`؛
> - فهرست ساده کاربران `[{"email": "alice", "id": "uuid", ...}]`.

---

### گام 2. پیش‌نمایش: تبدیل به JSON و بررسی کاربران

روی **سرور جدید**:

```bash
chmod 600 /root/x-ui.db

# فقط تبدیل (پنل Remnawave هیچ تغییری نمی‌کند!)
sudo easy-remna migrate from-3xui /root/x-ui.db --to-json /root/xui-preview.json

# مشاهده تعداد و چند رکورد اول
jq '{count, sample: .users[:3]}' /root/xui-preview.json
```

در صورت نیاز فایل `/root/xui-preview.json` را ویرایش کنید (مثلاً `expireAt` کاربران دارای `expiryTime` منفی یا `username`ها را اصلاح نمایید) — پس از ویرایش، فایل JSON را با دستور `easy-remna migrate import` وارد کنید.

---

### گام 3. اجرای آزمایشی (`--dry-run`)

```bash
sudo easy-remna migrate from-3xui /root/x-ui.db --dry-run
```

فهرستی خط‌به‌خط مشاهده خواهید کرد:

```text
[DRY-RUN] CREATE alice (limit=107374182400, expire=2027-03-01T00:00:00.000Z)
[DRY-RUN] CREATE bob (limit=0, expire=2099-12-31T23:59:59.000Z)
{"parsed": 2, "created": 2, "updated": 0, "skipped": 0, "failed": 0}
```

---

### گام 4. ایمپورت نهایی به Remnawave

```bash
# ایمپورت مستقیم از x-ui.db (نام‌های کاربری موجود رد می‌شوند؛ UUID و subId حفظ می‌گردند)
sudo easy-remna migrate from-3xui /root/x-ui.db --on-conflict skip

# یا اگر /root/xui-preview.json را به‌صورت دستی ویرایش کرده‌اید:
sudo easy-remna migrate import /root/xui-preview.json --on-conflict skip
```

در پایان یک گزارش JSON چاپ می‌شود: `{"parsed": 42, "created": 42, "updated": 0, "skipped": 0, "failed": 0}`.

---

## 4. انتقال از Marzban (Live API یا JSON)

**دو روش** در دسترس است: اتصال مستقیم به API سرور در حال اجرای Marzban **یا** ایمپورت از فایل JSON.

### روش الف — انتقال مستقیم از طریق API Marzban (سریع‌ترین)

زمانی کار می‌کند که سرور جدید از طریق HTTPS/HTTP به پنل Marzban دسترسی داشته باشد:

```bash
# 1. پیش‌نمایش در JSON (بدون تغییر در Remnawave)
sudo easy-remna migrate from-marzban \
  --marzban-url "https://old-marzban.example.com:8000" \
  --marzban-user "admin" \
  --marzban-pass "YOUR_MARZBAN_PASSWORD" \
  --to-json /root/marzban-preview.json

# (اگر Marzban گواهی SSL خودامضا دارد، فلگ --insecure را اضافه کنید)

# 2. بررسی نتیجه (به تبدیل وضعیت on_hold -> DISABLED دقت کنید!)
jq '{count, sample: .users[:3]}' /root/marzban-preview.json

# 3. اجرای آزمایشی
sudo easy-remna migrate import /root/marzban-preview.json --dry-run

# 4. ایمپورت نهایی
sudo easy-remna migrate import /root/marzban-preview.json --on-conflict skip
```

یا مستقیماً بدون فایل میانی (ابتدا با `--dry-run` و سپس بدون آن):

```bash
sudo easy-remna migrate from-marzban \
  --marzban-url "https://old-marzban.example.com:8000" \
  --marzban-user "admin" \
  --marzban-pass "YOUR_MARZBAN_PASSWORD" \
  --on-conflict skip \
  --dry-run
```

> **نکته امنیتی:** پس از اجرای دستور دارای `--marzban-pass`، آن خط را از تاریخچه bash پاک کنید (`history -d $(history 1 | awk '{print $1}')`) یا از روش ب با فایل JSON میانی استفاده نمایید.

---

### روش ب — از طریق فایل JSON (اگر پنل Marzban پشت فایروال است)

#### 1. خروجی گرفتن از کاربران روی **سرور قدیمی** Marzban

از طریق API محلی (معمولاً پورت `8000`):

```bash
# دریافت توکن JWT (رمز عبور به‌صورت مخفی وارد می‌شود)
read -r -p "Marzban admin username: " MZB_USER
read -r -s -p "Marzban admin password: " MZB_PASS; echo

MZB_TOKEN="$(curl -kfsS -X POST "http://127.0.0.1:8000/api/admin/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  --data-urlencode "username=${MZB_USER}" \
  --data-urlencode "password=${MZB_PASS}" \
  | jq -r '.access_token')"

# ذخیره تمام کاربران در JSON
curl -kfsS "http://127.0.0.1:8000/api/users" \
  -H "Authorization: Bearer ${MZB_TOKEN}" \
  -o /tmp/marzban-users.json
chmod 600 /tmp/marzban-users.json

# بررسی تعداد کاربران
jq '.users | length' /tmp/marzban-users.json
```

*(اگر Marzban روی HTTPS در پورت `8000` یا `443` اجرا می‌شود، `http://127.0.0.1:8000` را با `https://127.0.0.1:8000` یا `https://your-domain` جایگزین کنید.)*

#### 2. کپی فایل JSON به **سرور جدید**

```bash
scp /tmp/marzban-users.json root@<NEW_SERVER_IP>:/root/marzban-users.json
```

#### 3. بررسی و ایمپورت روی **سرور جدید**

```bash
chmod 600 /root/marzban-users.json

# اجرای آزمایشی
sudo easy-remna migrate from-marzban /root/marzban-users.json --dry-run

# ایمپورت نهایی (با حفظ VLESS UUID و رمزهای Trojan و Shadowsocks)
sudo easy-remna migrate from-marzban /root/marzban-users.json --on-conflict skip
```

---

## 5. نکته تکمیلی: انتقال از پنل Remnawave دیگر

### گزینه 1 — همگام‌سازی مستقیم از طریق API (`sync`)

```bash
# اجرای آزمایشی
sudo easy-remna migrate sync \
  --source-url "https://old-panel.example.com" \
  --source-token "eyJ..." \
  --on-conflict skip \
  --dry-run

# انتقال نهایی
sudo easy-remna migrate sync \
  --source-url "https://old-panel.example.com" \
  --source-token "eyJ..." \
  --on-conflict skip
```

### گزینه 2 — از طریق فایل JSON / CSV

```bash
# روی سرور قدیمی (JSON برای انتقال کامل، CSV برای گزارش‌گیری/اکسل):
sudo easy-remna migrate export /root/remna-users.json
sudo easy-remna migrate export /root/remna-users.csv

# روی سرور جدید:
sudo easy-remna migrate import /root/remna-users.json --on-conflict skip --dry-run
sudo easy-remna migrate import /root/remna-users.json --on-conflict skip
```

> برای انتقال کامل **کل** پنل Remnawave (با تاریخچه، نودها، هاست‌ها، تنظیمات و گواهی SSL) بهتر است از `easy-remna backup create` → `easy-remna backup restore <archive> [--domain newdomain.com]` استفاده کنید.

---

## 6. ایمپورت تعاملی از طریق منو / ویزارد

اگر نمی‌خواهید دستورات CLI را دستی تایپ کنید:

- **هنگام نصب اولیه:** `sudo easy-remna wizard` → حالت **2 (Detailed)** → **گام 9** → «Import existing clients right after install?» → گزینه `3x-ui` / `Marzban` / `Remnawave JSON` را انتخاب کرده و مسیر فایل را وارد کنید.
- **روی سرور نصب‌شده (پیکربندی مجدد):** `sudo easy-remna reconfigure` → بخش **`11` (Client import)**.
- **از منوی کامل مدیریت:** `sudo easy-remna` → گزینه **`10` (Client migration)** → `d` (3x-ui) / `e` (Marzban).

---

## 7. فلگ‌های مهاجرت و انتخاب اسکوادها

تمام دستورات (`import`، `sync`، `from-3xui`، `from-marzban`) از فلگ‌های یکسانی پشتیبانی می‌کنند:

| فلگ | پیش‌فرض | توضیح |
|---|---|---|
| `--dry-run` | خاموش | نمایش کاربرانی که ایجاد یا به‌روزرسانی می‌شوند، **بدون** ثبت در Remnawave |
| `--to-json <file.json>` | — | *(برای `from-3xui` و `from-marzban`)* فقط تبدیل به JSON برای بررسی و ویرایش دستی |
| `--on-conflict skip` | **بله** | رد کردن کاربران موجود با `username` یکسان |
| `--on-conflict update` | — | به‌روزرسانی وضعیت، سقف ترافیک، `expireAt` و فیلدهای کاربران موجود |
| `--on-conflict rename` | — | ساخت نسخه جدید با پسوند `_2`، `_3` و ... |
| `--squad-uuid <uuid>` | اولین اسکواد (`Default-Squad`) | تخصیص اسکواد داخلی مشخص (**قابل تکرار برای چند اسکواد!**) |
| `--regenerate-secrets` | خاموش | تولید `vlessUuid`، رمزها و `shortUuid` جدید به‌جای حفظ مقادیر قبلی |
| `--insecure` | خاموش | نادیده گرفتن خطاهای گواهی SSL در سرور قدیمی Marzban/Remnawave |

### تخصیص همزمان دسترسی مستقیم و CDN دور زدن فهرست سفید (`Whitelist-Bypass`) به کاربران منتقل‌شده

ابتدا UUID اسکوادها را از `/etc/easy-remna/config.env` ببینید:

```bash
grep -E '^(INTERNAL_SQUAD_UUID|WL_BS_SQUAD_UUID)=' /etc/easy-remna/config.env
```

سپس هر دو `--squad-uuid` را هنگام ایمپورت ارسال کنید:

```bash
sudo easy-remna migrate from-3xui /root/x-ui.db \
  --squad-uuid "<INTERNAL_SQUAD_UUID>" \
  --squad-uuid "<WL_BS_SQUAD_UUID>" \
  --on-conflict skip
```

---

## 8. کارهایی که پس از انتقال باید انجام دهید (چک‌لیست)

1. **کاربران را در پنل Remnawave بررسی کنید:** لینک ورود موجود در `/etc/easy-remna/credentials.txt` را باز کنید → **Users** — مطمئن شوید تعداد، وضعیت‌ها، تاریخ `expireAt` و اتصال به اسکواد (`Default-Squad`) درست هستند.
2. **کاربران `on_hold` (از Marzban) و بدون انقضا (از 3X-UI) را چک کنید:**
   - در Marzban کاربران `on_hold` با وضعیت `DISABLED` منتقل شده‌اند — موارد لازم را دستی فعال کنید.
   - در 3X-UI کاربران دارای `expiryTime` منفی (شروع پس از اولین اتصال) تاریخ `2099-12-31` گرفته‌اند.
3. **اشتراک را روی 1 تا 2 کاربر تست کنید:** لینک اشتراک جدید را از پنل کپی کرده و در **Happ / v2rayNG / v2rayN / Shadowrocket / Sing-box / Mihomo** وارد کنید. بررسی نمایید:
   - `DE XHTTP` (`TCP 443`) کار می‌کند؛
   - `DE Hysteria2` (`UDP 443`) کار می‌کند؛
   - `DE Обход БС · ...` کار می‌کند *(اگر CDN فعال است — ببینید: [`docs/fa/CDN-SETUP.md`](CDN-SETUP.md))*؛
   - سایت‌های روسی به `DIRECT` می‌روند و MAX (`max.ru`) مسدود است.
4. **لینک‌های اشتراک جدید را به کاربران تحویل دهید:**
   - آدرس اشتراک: `https://<SUB_DOMAIN>/<SUB_PREFIX>/<shortUuid>` *(یا از طریق آینه CDN هنگام فهرست سفید)*.
   - ریدایرکت کوتاه (در صورت فعال بودن): `https://<MAIN_DOMAIN>/<SUB_REDIRECT_PATH>/<shortUuid>`.
   - اگر روی **همان دامنه قبلی** مهاجرت می‌کنید، می‌توانید برای لینک‌های قدیمی با دستور `sudo easy-remna nginx redirect-add </old> <https://...> 302` ریدایرکت بسازید.
   - هنگام مهاجرت از **3X-UI** توکن `subId` به‌عنوان `shortUuid` حفظ شده است؛ بنابراین اگر ربات یا سیستم ارسال پیام دارید به‌راحتی می‌توانید لینک‌های جدید را به‌صورت گروهی بسازید (یا فهرست آماده را با `sudo easy-remna migrate export /root/new-users.csv` خروجی بگیرید).
5. **فایل‌های دامپ موقت حاوی مقادیر محرمانه (UUID و رمزها) را روی هر دو سرور پاک کنید!**

```bash
# روی سرور جدید:
rm -f /root/x-ui.db /root/xui-preview.json /root/marzban-users.json /root/marzban-preview.json /root/remna-users.json /root/remna-users.csv

# روی سرور قدیمی:
rm -f /tmp/x-ui-backup.db /tmp/marzban-users.json
```

---

## 9. عیب‌یابی و خطاهای رایج

| مشکل / خطا | علت | راه‌حل |
|---|---|---|
| `sqlite3.OperationalError: database is locked` یا لیست خالی کاربران | فایل `x-ui.db` حین اجرای پنل بدون تخلیه ژورنال WAL (`x-ui.db-wal`) کپی شده است | با `sqlite3 /etc/x-ui/x-ui.db ".backup '/tmp/x-ui-backup.db'"` کپی بگیرید یا هنگام `cp` سرویس `x-ui` را موقتاً متوقف کنید. |
| مقدار `failed > 0` هنگام ایمپورت یا تغییر `vlessUuid` / `shortUuid` | تداخل `shortUuid`/`vlessUuid` با کاربر موجود یا اعتبارسنجی سخت‌گیرانه قالب `subId` | اسکریپت خودکار fallback انجام می‌دهد و کاربر را با UUID/shortUuid جدید می‌سازد (`[ERR]` را در stderr ببینید). در تداخل‌های گسترده از `--regenerate-secrets` استفاده کنید. |
| حذف حروف غیرلاتین / فاصله / `@` / `.` از نام‌ها | Remnawave در `username` فقط `[a-zA-Z0-9_-]` (3 تا 36 کاراکتر) را می‌پذیرد | ابزار به‌طور خودکار کاراکترهای غیرمجاز را به `_` تبدیل می‌کند (مثلاً `ivan.petrov@mail` → `ivan_petrov_mail`). پیش از ایمپورت با `--to-json` بررسی کنید. |
| تعداد کاربران منتقل‌شده از 3X-UI کمتر از سطرهای پنل است | یک `email` مشابه در چند اینباند مختلف (مثلاً VLESS + Hysteria) تکرار شده است | این طبیعی است: موارد تکراری بر اساس `email` در یک کاربر Remnawave ادغام می‌شوند که به تمام پروتکل‌های اسکواد خود دسترسی دارد. |
| از Marzban تعداد `0` کاربر منتقل شد یا خطای `HTTP 401` | نام کاربری/رمز اشتباه است یا اکانت Marzban دسترسی `sudo` ندارد | مطمئن شوید حساب Marzban از نوع sudo-admin است و URL بدون `/dashboard` وارد شده (مثلاً `https://panel.example.com:8000`). |
| خطای `SSL: CERTIFICATE_VERIFY_FAILED` در `from-marzban` | گواهی خودامضا یا اتصال با IP | فلگ `--insecure` را اضافه کنید یا JSON را به‌صورت محلی روی سرور قدیمی استخراج نمایید (روش ب). |
| بیش از 1000 کاربر در Marzban دارید و API همه را برنگرداند | محدودیت یا تایم‌اوت در نسخه‌های قدیمی Marzban یا پروکسی | با پارامتر صریح خروجی بگیرید: `curl ".../api/users?offset=0&limit=5000"` و به‌عنوان فایل JSON ایمپورت کنید. |
| پس از ایمپورت همه کاربران `0 GB used` دارند | تاریخچه ترافیک مصرف‌شده منتقل نمی‌شود | رفتار مورد انتظار است؛ فقط سقف حجم `trafficLimitBytes` و تاریخ `expireAt` منتقل می‌شوند. |
| بخشی از کاربران 3X-UI در اشتراک هیچ اتصالی ندارند | اسکواد داخلی تنظیم نشده یا نود خالی است | در پنل مطمئن شوید برای کاربران `Default-Squad` انتخاب شده و خروجی `sudo easy-remna whitelist sub-preview` را بررسی کنید. |
