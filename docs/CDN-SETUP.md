**🇷🇺 Русский** · [🇬🇧 English](en/CDN-SETUP.md) · [🇮🇷 فارسی](fa/CDN-SETUP.md) · [🇨🇳 简体中文](zh-CN/CDN-SETUP.md) · [⬅ README](../README.md)

# Пошаговая инструкция: настройка CDN для обхода «белых списков» (БС) с одного зарубежного VPS

Эта инструкция описывает, как настроить **отдельное подключение (`connection`) обхода БС** в подписке Remnawave, используя **единственный зарубежный VPS** и собственный CDN-ресурс (VK Cloud CDN, Yandex Cloud CDN, EdgeCenter, Selectel, Gcore, Cloudflare, Fastly, AWS CloudFront или любой свой reverse-proxy) — **без второго РФ-сервера и без Reality**.

---

## Содержание

1. [Как это работает](#1-как-это-работает)
2. [Как это выглядит в подписке пользователя](#2-как-это-выглядит-в-подписке-пользователя)
3. [Что нужно заранее и честные ограничения](#3-что-нужно-заранее-и-честные-ограничения)
4. [Шаг 1 — Включение CDN-режима на сервере](#4-шаг-1--включение-cdn-режима-на-сервере)
5. [Шаг 2 — Настройка в личном кабинете CDN](#5-шаг-2--настройка-в-личном-кабинете-cdn)
   - [VK Cloud CDN (`vk`)](#vk-cloud-cdn-vk)
   - [Yandex Cloud CDN (`yandex`)](#yandex-cloud-cdn-yandex)
   - [EdgeCenter CDN (`edgecenter`)](#edgecenter-cdn-edgecenter)
   - [Selectel CDN (`selectel`)](#selectel-cdn-selectel)
   - [Gcore CDN (`gcore`)](#gcore-cdn-gcore)
   - [Cloudflare CDN (`cloudflare`)](#cloudflare-cdn-cloudflare)
   - [Fastly CDN (`fastly`)](#fastly-cdn-fastly)
   - [AWS CloudFront (`cloudfront`)](#aws-cloudfront-cloudfront)
   - [Свой CDN / reverse-proxy (`custom`)](#свой-cdn--reverse-proxy-custom)
6. [Шаг 3 — Проверка работы (`cdn-test`)](#6-шаг-3--проверка-работы-cdn-test)
7. [Шаг 4 — Обновление подписки у клиентов (включая режим БС)](#7-шаг-4--обновление-подписки-у-клиентов-включая-режим-бс)
8. [Шаг 5 — Несколько CDN сразу и Cross-CDN Split](#8-шаг-5--несколько-cdn-сразу-и-cross-cdn-split)
9. [Шаг 6 — Экономия платного трафика CDN (отдельный сквад)](#9-шаг-6--экономия-платного-трафика-cdn-отдельный-сквад)
10. [Диагностика и частые ошибки](#10-диагностика-и-частые-ошибки)

---

## 1. Как это работает

```mermaid
flowchart LR
    U["Клиент в РФ<br/>Happ / v2rayNG / Sing-box"]
    subgraph NORMAL["Обычный режим (напрямую, бесплатно)"]
        D1["DE XHTTP · auto (TCP 443)"]
        D2["DE Hysteria2 · QUIC (UDP 443)"]
    end
    subgraph BS["Режим БС (отдельный connection)"]
        CDN["Белый CDN-фронт<br/>VK / Yandex / EdgeCenter / ...<br/>HTTPS:443 · TTL = 0"]
        NGX["Nginx Origin на вашем VPS<br/>gzip off · Cache-Control: no-store<br/>Real-IP · опц. Origin-Verify"]
        SOCK["VLESS-XHTTP-CDN-IN<br/>xhttp-cdn.sock · mode=packet-up"]
    end
    NET["Зарубежный интернет<br/>(MAX → BLOCK · RU → BLOCK)"]

    U --> D1 --> NET
    U --> D2 --> NET
    U -- "HTTPS GET/POST<br/>SNI/Host: cdn.example.com" --> CDN
    CDN -- "HTTPS:443<br/>SNI: example.com" --> NGX --> SOCK --> NET
```

**Почему `XHTTP packet-up`, а не WebSocket / Reality?**
- Многие российские CDN отключают `Upgrade: websocket` по умолчанию или ограничивают длинные WS-сессии. `XHTTP packet-up` работает через **обычные HTTP/1.1 `GET` + короткие `POST` чанки** и проходит через любой L7 CDN с выключенным кэшированием.
- **Reality** через CDN не работает в принципе и в `easy-remna` полностью запрещён.
- Сайт-заглушка на `https://example.com/` продолжает отдаваться **и по HTTPS (TCP 443), и по HTTP/3 (UDP 443)** без авторизации.
- Домены ваших CDN-фронтов автоматически добавляются в DNS-исключения клиентских шаблонов (`77.88.8.8` без фильтра `!geoip:ru`), чтобы кастомный не-`.ru` CNAME-домен корректно резолвился в белый российский edge-IP в режиме БС.

---

## 2. Как это выглядит в подписке пользователя

После включения обхода БС обычные прямые подключения **не ломаются и не перенаправляются через платный CDN**. Вместо этого `easy-remna` создаёт в Remnawave Panel **отдельные `Host`-подключения** (с автоматической активацией инбаунда `VLESS-XHTTP-CDN-IN` на ноде и передачей `xhttpExtraParams`):

| Подключение в подписке | Инбаунд | Куда идёт трафик | Когда включать пользователю |
|---|---|---|---|
| `DE XHTTP` | `VLESS-XHTTP-IN` | Напрямую на VPS (TCP 443, `auto`) | Каждый день (максимальная скорость, 0 ₽ за CDN) |
| `DE Hysteria2` | `HYSTERIA2-IN` | Напрямую на VPS (UDP 443, QUIC) | Каждый день (высокая скорость на мобильной сети) |
| `DE Обход БС · Anti-DPI` *(в режиме `anti-dpi` или `--with-antidpi-conn`)* | `VLESS-XHTTP-IN` | Напрямую на VPS + `xPaddingBytes` + `xmux` | При 16–20 КБ TCP-заморозке (без БС) |
| **`DE Обход БС · VK CDN`** | `VLESS-XHTTP-CDN-IN` | Через VK Cloud CDN (`packet-up`, `no-store`) | **Когда оператор включил «белые списки»!** |
| **`DE Обход БС · Yandex CDN`** *(если добавлен 2-й CDN)* | `VLESS-XHTTP-CDN-IN` | Через Yandex Cloud CDN (`packet-up`, `no-store`) | Резервный обход БС |

> Название подключения можно задать вручную флагом `--remark "DE VK Резерв"` (до 35 символов).

Проверить список подключений в подписке и получить шаблоны `vless://`:

```bash
sudo easy-remna whitelist sub-preview
```

---

## 3. Что нужно заранее и честные ограничения

- На зарубежном VPS уже установлен `easy-remna` с валидным **Let's Encrypt** сертификатом на основной домен (в примерах ниже: `origin.example.com`).
- Вы зарегистрированы в выбранном CDN-провайдере (собственный аккаунт, **соблюдайте ToS/правила сервиса**).
- **Оплата трафика:** российские CDN (`vk`, `yandex`, `edgecenter`, `selectel`) тарифицируются **за гигабайты** исходящего трафика. Поэтому рекомендуется объяснить пользователям, чтобы они выбирали `DE Обход БС · ...` **только при активных белых списках**, либо выдавать CDN выборочно через [отдельный сквад `Whitelist-Bypass`](#9-шаг-6--экономия-платного-трафика-cdn-отдельный-сквад).
- **Домен для CDN:**
  - **Вариант A (рекомендуется):** создайте нейтральный поддомен, например `cdn-a1b2.example.com` (без слов `vpn`/`proxy`/`bypass`), и направьте `CNAME` на технический домен, который выдаст CDN.
  - **Вариант B (без своего CNAME):** используйте технический домен, выданный самим CDN (например `cl-xxxxxx.edgecenter.ru` или выданный домен VK/Yandex/CloudFront) — его же укажите в `--cdn-domain`. Выпускать Let's Encrypt на VPS для этого домена **не нужно**, т.к. CDN обращается к вашему VPS по SNI `origin.example.com`.
- **«Голый» зарубежный IP** без CDN и без второго РФ-моста не обойдёт жёсткий L3/L4 IP-белый список оператора.

### Сравнение поддерживаемых CDN-пресетов

| ID | Провайдер | Регион | Пригодность для БС | Автообновление CIDR | `scMaxEachPostBytes` |
|---|---|---|---|---|---|
| `vk` | **VK Cloud CDN** | RU | **Высокая** | RIPEstat `AS47764`, `AS47541`, `AS211963` | `500 000` |
| `yandex` | **Yandex Cloud CDN** | RU | **Высокая** | JSON + RIPEstat `AS200350` | `500 000` |
| `edgecenter` | **EdgeCenter CDN** | RU | **Высокая** | Офиц. API + RIPEstat `AS210756` | `500 000` |
| `selectel` | **Selectel CDN** | RU | **Высокая** | RIPEstat `AS49505` | `500 000` |
| `gcore` | Gcore CDN | Global | Средняя *(есть 1 ТБ Free)* | Офиц. API `api.gcore.com` | `750 000` |
| `cloudflare` | Cloudflare CDN | Global | Средняя *(часто режется ТСПУ)* | `ips-v4` / `ips-v6` | `1 000 000` |
| `fastly` | Fastly CDN | Global | Средняя | Офиц. API `api.fastly.com` | `750 000` |
| `cloudfront` | AWS CloudFront | Global | Средняя *(есть 1 ТБ Free)* | AWS `ip-ranges.json` | `750 000` |
| `custom` | Любой свой CDN/прокси | Any | Зависит от прокси | Вручную (`--trusted-cidrs`) | `500 000` |

---

## 4. Шаг 1 — Включение CDN-режима на сервере

### Вариант А — Интерактивно (мастер / донастройка)

```bash
sudo easy-remna
# На уже установленном сервере выберите: 1 (Донастроить) → 5 (Обход БС / DPI) → 3 (cdn)
```

Мастер спросит провайдера (`1–9`), клиентский домен CDN, нужно ли **зеркало подписок через CDN**, кому выдавать отдельный connection (**всем** в `Default-Squad` или **выборочно** в `Whitelist-Bypass`), и нужен ли секретный заголовок **`Origin-Verify`**.

### Вариант Б — Одной командой CLI

```bash
# Пример для VK Cloud CDN (отдельный connection сразу у всех пользователей + Origin-Verify + зеркало подписок)
sudo easy-remna whitelist enable \
  --mode cdn \
  --cdn-provider vk \
  --cdn-domain cdn-a1b2.example.com \
  --origin-secret \
  --proxy-sub
```

Полезные флаги:
- `--remark "DE VK [БС]"` — своё название подключения в подписке.
- `--separate-squad` — вынести CDN-подключение в отдельный сквад `Whitelist-Bypass` (по умолчанию `--all-users` = `Default-Squad`).
- `--origin-secret` — сгенерировать секретный заголовок `X-Edge-xxxx: <28 симв.>`; любые прямые запросы на путь XHTTP мимо CDN получат `404`.
- `--proxy-sub` — открыть зеркало подписок `https://<cdn-domain>/<SUB_PREFIX>/<shortUuid>` с `Cache-Control: no-store`.
- `--with-antidpi-conn` — дополнительно создать прямой connection `DE Обход БС · Anti-DPI` (без расхода CDN).

Сразу после выполнения `easy-remna` выведет и сохранит **персональную шпаргалку с точными значениями** в `/etc/easy-remna/cdn-guide-*.txt` (`chmod 600`). Её можно перечитать в любой момент:

```bash
sudo easy-remna whitelist cdn-guide
```

---

## 5. Шаг 2 — Настройка в личном кабинете CDN

> **Единое золотое правило для ВСЕХ CDN:**
> 1. Origin (источник): **`https://<MAIN_DOMAIN>:443`** (протокол **HTTPS**, SNI = `<MAIN_DOMAIN>`).
> 2. Для пути **`<WL_CDN_XHTTP_PATH>*`** (точный путь возьмите из `easy-remna whitelist cdn-guide`) **ОБЯЗАТЕЛЬНО:**
>    - Кэширование на CDN = **ВЫКЛ / Не кэшировать (`TTL = 0`)**;
>    - Сжатие (Gzip / Brotli) = **ВЫКЛ** (иначе буферизация сломает поток `GET`);
>    - HTTP-методы = **`GET`, `HEAD`, `POST`, `OPTIONS`** разрешены;
>    - Нарезка больших файлов (Slicing / Large file delivery) = **ВЫКЛ**.
> 3. Если вы включили `--origin-secret`, добавьте в **Origin Request Headers** (заголовки запроса к источнику) ровно ту пару `X-Edge-xxxx: <секрет>`, которую выдал `cdn-guide`.
> 4. Если вы включили `--proxy-sub`, добавьте **второе правило** для пути **`/<SUB_PREFIX>/*`** с `TTL = 0` (не кэшировать).

> Nginx на вашем VPS **уже** отправляет `gzip off;`, `Cache-Control: no-store, no-cache, must-revalidate, proxy-revalidate, max-age=0`, `Pragma: no-cache`, `Expires: 0`, `X-Accel-Buffering: no` и принимает `Host` как `<MAIN_DOMAIN>`, так и `<cdn-domain>`.

---

### VK Cloud CDN (`vk`)

Личный кабинет: https://mcs.mail.ru/app/

1. Перейдите в **CDN → CDN-ресурсы → Создать ресурс**.
2. **Персональный домен (CNAME):** введите ваш `cdn-a1b2.example.com` (после создания пропишите `CNAME` в DNS вашего домена на выданный адрес вида `*.cdn...` — либо используйте сам технический домен как `--cdn-domain`).
3. **Источник (Origin):** выберите «Указать свой источник»:
   - Адрес источника: `<MAIN_DOMAIN>` (НЕ IP-адрес, чтобы совпал TLS SNI!).
   - Протокол взаимодействия с источником: **HTTPS** (порт `443`).
4. **Заголовок Host к источнику (Origin Host Header):** «Свой» → `<MAIN_DOMAIN>`.
5. **SSL-сертификат на стороне CDN:** включите HTTPS и выберите выпуск бесплатного **Let's Encrypt** от VK Cloud (после того как CNAME применится в DNS).
6. **Правила кэширования (Rules):** создайте правило:
   - Шаблон пути: **`<WL_CDN_XHTTP_PATH>*`** (пример: `/chunks/9a2f4b1c-8d3e0a7b5c1f*`).
   - Кэширование на CDN: **Не кэшировать (`TTL = 0`)**.
   - Кэширование в браузере: **Отключено / `0`**.
   - Игнорировать Set-Cookie / Query String: **Выкл** (обязательно передавать query string!).
   - Сжатие Gzip / Brotli (если есть в правиле): **Выкл**.
7. **HTTP-методы и протокол:** включите **HTTP/2**, разрешите **`GET`, `HEAD`, `POST`, `OPTIONS`**.
8. *(Если включали `--origin-secret`)* **HTTP-заголовки запроса к источнику:** добавьте `X-Edge-xxxx` = `<секрет>`.
9. *(Если включали `--proxy-sub`)* Добавьте второе правило для **`/<SUB_PREFIX>/*`** → **Не кэшировать (`TTL = 0`)**.
10. Подождите 3–10 минут, пока конфигурация раскатится на edge-узлы VK Cloud.

---

### Yandex Cloud CDN (`yandex`)

Личный кабинет: https://console.yandex.cloud/

1. Откройте **Cloud CDN → Группы источников → Создать группу источников**:
   - Домен источника: `<MAIN_DOMAIN>:443`.
2. Перейдите в **Ресурсы → Создать ресурс**:
   - Домен раздачи контента: `cdn-a1b2.example.com` (пропишите `CNAME` у вашего DNS-провайдера на выданную запись Yandex CDN).
   - Группа источников: выберите созданную на шаге 1.
   - Протокол обращения к источнику: **HTTPS** (`443`).
   - Заголовок `Host`: **Указать свой** → `<MAIN_DOMAIN>`.
3. Вкладка **SSL:** выпустите сертификат **Let's Encrypt** через **Yandex Certificate Manager** (или загрузите свой) для `cdn-a1b2.example.com` и привяжите к ресурсу.
4. Вкладка **Правила → Создать правило:**
   - Шаблон пути: **`<WL_CDN_XHTTP_PATH>*`**.
   - Кэширование на серверах CDN: **Не кэшировать (`0 сек`)**.
   - Кэширование в браузере: **0 сек**.
   - Сжатие (Оптимизация контента → Gzip / Brotli): **Выкл**.
   - Разрешённые HTTP-методы: **`GET`, `HEAD`, `POST`, `OPTIONS`**.
   - Query-параметры: **Учитывать / передавать все**.
5. *(Если `--origin-secret`)* **Заголовки запросов к источнику:** добавьте `X-Edge-xxxx: <секрет>`.
6. *(Если `--proxy-sub`)* Второе правило **`/<SUB_PREFIX>/*`** → **Не кэшировать (`0 сек`)**.

---

### EdgeCenter CDN (`edgecenter`)

Личный кабинет: https://auth.edgecenter.ru/

1. **CDN → Создать CDN-ресурс.**
2. **Персональный домен:** `cdn-a1b2.example.com` (настройте `CNAME` в DNS).
3. **Источник:** `<MAIN_DOMAIN>`, протокол **HTTPS** (`443`).
4. **SSL:** включите **Let's Encrypt** для `cdn-a1b2.example.com`.
5. **Опции → HTTP-заголовки → Изменить заголовок `Host`:** `<MAIN_DOMAIN>`.
6. **Правила → Создать правило → Путь: `<WL_CDN_XHTTP_PATH>*`:**
   - Кэширование в CDN: **Не кэшировать** (`TTL = 0`).
   - Кэширование в браузере: **Выкл**.
   - Gzip / Brotli / Fetch compressed: **Выкл**.
   - Оптимизация доставки больших файлов (Slicing): **Выкл**.
   - HTTP-методы: **`GET`, `HEAD`, `POST`, `OPTIONS`**.
7. *(Если `--origin-secret`)* Опции → Заголовки запроса к источнику → `X-Edge-xxxx: <секрет>`.
8. *(Если `--proxy-sub`)* Второе правило **`/<SUB_PREFIX>/*`** → **Не кэшировать**.

---

### Selectel CDN (`selectel`)

Личный кабинет: https://my.selectel.ru/

1. **CDN → Создать CDN-ресурс** (при выборе сети/провайдера выбирайте **российский сегмент** для работы в БС).
2. **Источник:** `<MAIN_DOMAIN>`, протокол **HTTPS** (`443`). **Домен раздачи:** `cdn-a1b2.example.com` (`CNAME` в DNS).
3. **Host к источнику:** `<MAIN_DOMAIN>`. Выпустите **Let's Encrypt** на edge.
4. **Правила → `<WL_CDN_XHTTP_PATH>*`:** отключите кэширование (`TTL = 0`) и Gzip/Brotli; разрешите `GET`, `HEAD`, `POST`, `OPTIONS`.
5. *(Опционально)* Если Selectel CDN использует партнёрский пул IP вне `AS49505`, добавьте их диапазоны через:
   ```bash
   sudo easy-remna whitelist enable --mode cdn --cdn-provider selectel --trusted-cidrs "<CIDR1> <CIDR2>"
   ```

---

### Gcore CDN (`gcore`)

Личный кабинет: https://portal.gcore.com/ *(есть бесплатный тариф до 1 ТБ/мес)*

1. **CDN → Create CDN resource** → Custom domain `cdn-a1b2.example.com` (`CNAME`).
2. **Origin:** `<MAIN_DOMAIN>`, Protocol: **HTTPS** (`443`).
3. **SSL:** Enable **Let's Encrypt**.
4. **Options → Host header:** `<MAIN_DOMAIN>`.
5. **Rules → Create rule → Path: `<WL_CDN_XHTTP_PATH>*`:**
   - Edge caching: **Do not cache** (`TTL = 0`).
   - Gzip / Brotli / Large files slicing: **Off**.
   - Allowed methods: `GET`, `HEAD`, `POST`, `OPTIONS`.
6. *(Если `--origin-secret`)* Request headers to origin → `X-Edge-xxxx: <секрет>`.

---

### Cloudflare CDN (`cloudflare`)

Личный кабинет: https://dash.cloudflare.com/

> **Примечание:** в РФ на многих операторах Cloudflare замедляется/блокируется ТСПУ (ECH, 16 КБ). Для жёстких БС используйте **VK / Yandex / EdgeCenter / Selectel**, а Cloudflare держите как резерв.

1. **DNS → Records:** создайте `A`-запись (на IP VPS) или `CNAME` (на `<MAIN_DOMAIN>`) для `cdn-a1b2.example.com` с включённым прокси (**оранжевое облако**).
2. **SSL/TLS → Overview:** выберите **`Full (strict)`** (на VPS валидный ECDSA Let's Encrypt).
3. **Caching → Cache Rules → Create rule:**
   - When: `URI Path` **starts with** `<WL_CDN_XHTTP_PATH>`
   - Then: **Bypass cache**.
4. **Network:** включите **HTTP/2** (при желании — HTTP/3).
5. **Speed → Optimization:** отключите **Rocket Loader**, если включён.
6. *(Если `--origin-secret`)* **Rules → Transform Rules → Modify Request Header** → Set static `X-Edge-xxxx` = `<секрет>` для `URI Path starts with <WL_CDN_XHTTP_PATH>`.
7. *(Если `--proxy-sub`)* Добавьте `OR URI Path starts with /<SUB_PREFIX>/` в Cache Rule (**Bypass cache**) и Transform Rule.

---

### Fastly CDN (`fastly`)

Личный кабинет: https://manage.fastly.com/

1. **Create CDN Service:** Domain `cdn-a1b2.example.com` (`CNAME` на Fastly).
2. **Origins → Host:** `<MAIN_DOMAIN>`, Enable TLS = **Yes**, Port = **`443`**, SNI hostname = `<MAIN_DOMAIN>`, Override Host = `<MAIN_DOMAIN>`.
3. **Settings → Request Settings → Create:**
   - Condition: `req.url ~ "^<WL_CDN_XHTTP_PATH>"`
   - Action: **Pass** (отключает кэш).
4. Отключите Gzip compression для `req.url ~ "^<WL_CDN_XHTTP_PATH>"`.
5. *(Если `--origin-secret`)* **Content → Headers → Request** → Set `X-Edge-xxxx` = `"<секрет>"`.

---

### AWS CloudFront (`cloudfront`)

Личный кабинет: https://console.aws.amazon.com/cloudfront/ *(1 ТБ/мес Free Tier)*

1. **Create distribution:**
   - Origin domain: `<MAIN_DOMAIN>`, Protocol: **HTTPS only** (`443`).
   - Alternate domain name (CNAME): `cdn-a1b2.example.com` + ACM-сертификат в **`us-east-1`** *(или используйте выданный `*.cloudfront.net` как `--cdn-domain`)*.
2. **Behaviors → Create behavior:**
   - Path pattern: **`<WL_CDN_XHTTP_PATH>*`**
   - Allowed HTTP methods: **`GET, HEAD, OPTIONS, PUT, POST, PATCH, DELETE`**
   - Cache policy: **`CachingDisabled`**
   - Origin request policy: **`AllViewerExceptHostHeader`** *(Host будет `<MAIN_DOMAIN>`)*
   - Compress objects automatically: **No**
3. *(Если `--origin-secret`)* В настройках Origin → **Add custom header**: `X-Edge-xxxx` = `<секрет>`.
4. *(Если `--proxy-sub`)* Создайте второй Behavior для **`/<SUB_PREFIX>/*`** с `CachingDisabled`.

---

### Свой CDN / reverse-proxy (`custom`)

Подходит для CDNvideo, NGENIX, DDoS-Guard, Timeweb/Cloud.ru Load Balancer или собственного Nginx:

- Проксируйте `https://<cdn-domain>:443` → `https://<MAIN_DOMAIN>:443` (SNI: `<MAIN_DOMAIN>`, Host: `<MAIN_DOMAIN>`).
- Отключите кэш (`TTL = 0`), `proxy_buffering off`, `proxy_request_buffering off`, `gzip off`, увеличьте `read/send timeout` до `300–600s`.
- Обязательно добавьте выходные IP/CIDR прокси в доверенные (чтобы `fail2ban` не забанил ваш прокси!):

```bash
sudo easy-remna whitelist enable \
  --mode cdn \
  --cdn-provider custom \
  --cdn-domain cdn.example.com \
  --trusted-cidrs "203.0.113.0/24 198.51.100.10/32"
```

---

## 6. Шаг 3 — Проверка работы (`cdn-test`)

Через 5–10 минут после сохранения правил в ЛК CDN выполните на сервере:

```bash
sudo easy-remna whitelist update-cdn-ips
sudo easy-remna whitelist cdn-test
```

**Что должно быть в выводе:**
- `HTTPS заглушка https://cdn-a1b2.example.com/ → HTTP 200` (браузер открывает ваш сайт-заглушку через CDN).
- `Cache-Control: no-store проходит через CDN!`
- В заголовках CDN (`X-Cache` / `CF-Cache-Status`) **НЕТ `HIT`** (должно быть `MISS`, `BYPASS`, `DYNAMIC` или пусто).

Ручная проверка с локального ПК через `curl`:

```bash
curl -sSI "https://cdn-a1b2.example.com/<WL_CDN_XHTTP_PATH>" | grep -iE '^(http/|cache-control|x-cache|cf-cache-status|content-encoding)'
```

---

## 7. Шаг 4 — Обновление подписки у клиентов (включая режим БС)

1. Откройте клиент (**Happ**, **v2rayNG**, **v2rayN**, **Shadowrocket**, **Karing**, **Sing-box**, **Mihomo/FlClash**) и нажмите **«Обновить подписку»**.
2. В списке серверов рядом с привычными `DE XHTTP` и `DE Hysteria2` появится отдельный пункт:
   - **`DE Обход БС · VK CDN`** *(или ваш `--remark`)*.
3. В обычное время используйте `DE XHTTP` / `DE Hysteria2`. Когда включились «белые списки» — переключитесь на **`DE Обход БС · VK CDN`**.

### Как обновить подписку, если БС уже включились?

Если вы включили `--proxy-sub` (и добавили правило `TTL = 0` для `/<SUB_PREFIX>/*` в ЛК CDN), клиенты могут обновлять подписку **через сам белый CDN**:

```text
https://cdn-a1b2.example.com/<SUB_PREFIX>/<shortUuid>
```

*(Точный URL показан в `/etc/easy-remna/credentials.txt` и в `sudo easy-remna whitelist sub-preview`.)*

### Ручная вставка `xhttpExtraParams` (если очень старая версия панели Remnawave)

`easy-remna` автоматически отправляет `xhttpExtraParams` (v3 / v2.8+) и `xHttpExtraParams` (v2.7) при создании/обновлении хоста. Если ваша версия панели не принимает это поле по API, скопируйте готовый JSON из:

```bash
cat /opt/easy-remna/client-templates/whitelist-cdn-fronts-extra.json
```

и вставьте блок `"extra"` в **Remnawave Panel → Hosts → `DE Обход БС · ...` → Advanced → xHTTP extra parameters**.

---

## 8. Шаг 5 — Несколько CDN сразу и Cross-CDN Split

Один зарубежный VPS может одновременно работать за **2–3 разными CDN** (если один оператор режет VK или упал ресурс — пользователь в 1 тап переключается на Yandex или EdgeCenter прямо в подписке):

```bash
# Добавить 2-й CDN-фронт (в подписке появится отдельный 'DE Обход БС · Yandex CDN')
sudo easy-remna whitelist cdn-add \
  --provider yandex \
  --domain cdn-ya.example.com

# Добавить 3-й CDN-фронт со своим названием и асимметричным split download
# (upload POST идёт через EdgeCenter, download GET возвращается через VK CDN!)
sudo easy-remna whitelist cdn-add \
  --provider edgecenter \
  --domain cdn-ec.example.com \
  --download-domain cdn-a1b2.example.com \
  --remark "DE Обход БС · Split EC+VK"

# Посмотреть все фронты и подключения в подписке
sudo easy-remna whitelist cdn-list
sudo easy-remna whitelist sub-preview

# Удалить ненужный CDN (автоматически уберёт его Host из подписки!)
sudo easy-remna whitelist cdn-remove cdn-ec.example.com
```

---

## 9. Шаг 6 — Экономия платного трафика CDN (отдельный сквад)

По умолчанию `VLESS-XHTTP-CDN-IN` включён в `Default-Squad` — отдельный connection сразу получают **все** пользователи.

Если вы хотите выдавать платный RU CDN **только избранным пользователям**:

```bash
sudo easy-remna whitelist enable \
  --mode cdn \
  --cdn-provider vk \
  --cdn-domain cdn-a1b2.example.com \
  --separate-squad
```

Что изменится:
- `Default-Squad` оставит **только** прямые `DE XHTTP` и `DE Hysteria2`.
- Создастся отдельный Internal Squad **`Whitelist-Bypass`** с инбаундом `VLESS-XHTTP-CDN-IN`.
- В **Remnawave Panel → Users → нужный пользователь → Internal Squads** отметьте галочку **`Whitelist-Bypass`** — и после обновления подписки у него появится `DE Обход БС · VK CDN`.

Вернуть выдачу всем пользователям:

```bash
sudo easy-remna whitelist enable --mode cdn --cdn-provider vk --cdn-domain cdn-a1b2.example.com --all-users
```

---

## 10. Диагностика и частые ошибки

| Симптом / ошибка | Причина | Решение |
|---|---|---|
| `HTTP 403` / `404` / `421 Misdirected Request` на клиенте | Клиент шлёт в `Host` домен origin вместо домена CDN | Проверьте в Remnawave Panel → Hosts: у БС-хоста поля `address`, `sni` и `host` должны указывать на **домен CDN** (`cdn-a1b2.example.com`), а не `origin.example.com`. Перепримените `sudo easy-remna whitelist apply`. |
| `cdn-test` показывает `X-Cache: HIT` или туннель виснет через 1 сек | CDN кэширует путь XHTTP или сжимает ответы | В ЛК CDN создайте правило для `<WL_CDN_XHTTP_PATH>*` → **Не кэшировать (`TTL = 0`)**, отключите **Gzip / Brotli** и **Slicing**. |
| `HTTP 404` на пути XHTTP при включённом `--origin-secret` | CDN не передаёт секретный заголовок `X-Edge-xxxx` к origin | Проверьте точное имя и значение в `sudo easy-remna whitelist cdn-guide` и добавьте в **Origin Request Headers** в ЛК CDN (или отключите: `--no-origin-secret`). |
| `HTTP 502` / `525` / SSL error со стороны CDN | CDN подключается к VPS по IP или с неверным SNI | В ЛК CDN укажите Origin = **`<MAIN_DOMAIN>`** (домен, а не IP!), протокол **HTTPS (443)**, SSL-режим **Full (strict)**. |
| Перестали подключаться ВСЕ клиенты через CDN | CDN добавил новый edge IP и он попал в `fail2ban` | Выполните `sudo easy-remna whitelist update-cdn-ips` и проверьте `sudo easy-remna fail2ban status`. При необходимости `sudo easy-remna fail2ban unban <IP>`. *(Автообновление CIDR также запускается ежедневно через `easy-remna-autoupdate.timer`.)* |
| За БС не резолвится кастомный домен `cdn.example.com` | Оператор блокирует `1.1.1.1` / DoH | Обновите клиентские шаблоны (`sudo easy-remna whitelist apply`) — домены CDN автоматически направляются на `77.88.8.8` без фильтра `!geoip:ru`. Если блокируют и не-`.ru` DNS — используйте технический `.ru` домен самого CDN. |
| В подписке появился старый удалённый CDN | Не обновлена подписка на клиенте или Host не синхронизирован | Выполните `sudo easy-remna whitelist apply` (автоматически удаляет/отключает устаревшие БС-хосты) и обновите подписку в приложении. |
| Слишком большой расход платных ГБ на CDN | Пользователи сидят через `DE Обход БС · ...` постоянно | Переведите CDN в отдельный сквад `--separate-squad` (`Whitelist-Bypass`) и предупредите пользователей включать его только во время БС. |
