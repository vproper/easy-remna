<p align="center">
  <strong>🇷🇺 Русский</strong> ·
  <a href="README.en.md">🇬🇧 English</a> ·
  <a href="README.fa.md">🇮🇷 فارسی</a> ·
  <a href="README.zh-CN.md">🇨🇳 简体中文</a>
</p>

<p align="center">
  <img src="docs/images/banner.svg" alt="easy-remna — Remnawave v3+ Auto-Installer" width="100%">
</p>

# easy-remna

<table>
  <tr>
    <td width="136" align="center">
      <img src="docs/images/mascot.svg" alt="Remmy — маскот-котик easy-remna, страж порта 443" width="124">
    </td>
    <td>
      Автоматический установщик и CLI-менеджер <strong>Remnawave</strong> (последняя официальная версия v3+, обратная совместимость с v2.7+) для <strong>Ubuntu 22.04+/24.04+</strong> и <strong>Debian 12+</strong>.<br><br>
      <em>Познакомьтесь с <strong>Remmy</strong> — нашим маскотом-котиком и стражем порта <code>443</code>: он следит за XHTTP + Hysteria2, маскируется под один из 16 HTTP/3-сайтов, шипит на сканеры в <code>fail2ban</code> и дремлет на резервной failover-ноде, пока всё работает.</em>
    </td>
  </tr>
</table>

> **Требования:** чистый (или уже настроенный с Remnawave) VPS с `root`-доступом, свой домен (рекомендуется не в зоне `.ru`/`.su`/`.рф`, кроме роли входного РФ-моста) и открытые на стороне хостера порты `22/TCP`, `80/TCP`, `443/TCP`, `443/UDP`. Python-утилиты используют только стандартную библиотеку (`0` pip-зависимостей).

## Инструкции и документация

| Инструкция | О чём внутри |
|---|---|
| **[`docs/CLIENTS.md`](docs/CLIENTS.md)** | Подключение клиентов (**Happ, v2rayNG, v2rayN, Karing, Sing-box, Mihomo/FlClash**), выбор обычного vs БС-подключения, проверка маршрутизации и готовая памятка для Telegram |
| **[`docs/CDN-SETUP.md`](docs/CDN-SETUP.md)** | Обход «белых списков» с **одного зарубежного VPS** (отдельный connection в подписке) — пошаговая настройка **VK Cloud, Yandex, EdgeCenter, Selectel, Gcore, Cloudflare, Fastly, AWS CloudFront, custom** + troubleshooting |
| **[`docs/CASCADE.md`](docs/CASCADE.md)** | Каскады **`Entry → [Mid] → Exit`**, входной РФ-мост (`ru-bridge`), токены `er-exit://`, мульти-хоп (`--via`), балансировка / авто-failover (`leastPing` / `leastLoad`) и удалённые ноды |
| **[`docs/MIGRATION.md`](docs/MIGRATION.md)** | Перенос клиентов с **3X-UI** (`x-ui.db` / JSON), **Marzban** (Live API / JSON) и другой панели **Remnawave** (`--to-json`, `--dry-run`, конфликты, сквады, маппинг полей) |
| **[`docs/BACKUP-RESTORE.md`](docs/BACKUP-RESTORE.md)** | Автобэкапы, шифрование **AES-256-CBC**, отправка в **Telegram**, **rclone** (S3/GDrive/Яндекс Диск), переезд на новый VPS, смена домена (`--domain`) и откат pre-update снапшотов БД |
| **[`docs/OPERATIONS.md`](docs/OPERATIONS.md)** | DNS и SSL (HTTP-01 / Cloudflare DNS-01), `cookie-gate`, ротация секретов, UFW + `DOCKER-USER`, смена SSH-порта, `fail2ban`, заглушки, обновления с откатом `Xray-core`, кастомный роутинг и решение проблем |

## Запуск в 1 клик

```bash
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash
```

*(или через `wget`: `wget -qO- https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash`)*

- На **чистом сервере** автоматически откроется пошаговый мастер («ответил и откинулся на спинку кресла»).
- На **уже установленном сервере** откроется интерактивная донастройка с diff «было → стало».
- Команда `install.sh` сама скачает актуальные файлы в `/opt/easy-remna`, создаст глобальную команду `easy-remna` и корректно подключит `/dev/tty` для интерактивного ввода.

Другие варианты запуска через `curl`:

```bash
# Сразу открыть донастройку
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- reconfigure

# Запустить сразу на английском (поддерживаются ru / en; на чистом сервере спрашивается автоматически)
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --lang en
# (или: ... | sudo EASY_REMNA_LANG=en bash; переключить позже: sudo easy-remna lang en|ru)

# Полностью автоматическая установка по готовому .env
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- install --non-interactive --config ./my.env

# Только обновить сам скрипт easy-remna без запуска мастера
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --update-only

# Установить конкретную ветку или тег
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo EASY_REMNA_REF=main bash
```

### Или вручную через `git clone`

```bash
git clone https://github.com/vproper/easy-remna.git
cd easy-remna
chmod +x easy-remna.sh
sudo ./easy-remna.sh
```

## Что делает скрипт

1. **Remnawave + XHTTP + Hysteria2 (без Reality)**
   - Скачивает официальные `docker-compose-prod.yml` и `.env.sample` (`remnawave/backend`, PostgreSQL 18, Valkey, `remnawave/subscription-page`, `remnawave/node`).
   - Автоматически регистрирует супер-админа, выпускает API-токен, создаёт Config Profile, Node, Hosts, Internal Squad и загружает клиентские шаблоны через REST API.
   - **Никакого Reality** — только **VLESS + XHTTP + TLS** (TCP 443 за Nginx) и нативный **Hysteria2** в Xray-core (UDP 443).
   - **Маршрутизация РФ и MAX**:
     - **На сервере:** блокирует **MAX** (`max.ru`, `oneme.ru`, `calls.okcdn.ru` и др.) и российские сервисы по **доменам** (`.ru`, `.su`, `.рф`, `geosite:category-ru`, `geosite:category-gov-ru`, `ru-available-only-inside`, `vk.com`, `yandex.com` и др.) и **GeoIP** (`geoip:ru`, `runetfreedom`).
     - **На клиенте** (шаблоны `XRAY_JSON`, `SINGBOX` 1.12+ с `rule_set`/`action: reject`, `MIHOMO` YAML и deep-link `happ://routing/onadd/...`): **MAX → BLOCK** (правило №1 + DNS blackhole!), **РФ (домены + GeoIP) → DIRECT**, остальное → **PROXY**.
2. **Nginx + HTTPS & HTTP/3 сайт-заглушка без авторизации + полная рандомизация**
   - Поддержка выделенных **нейтральных случайных поддоменов** (например `edge-a7k2m9p4.example.com`, `cdn-4c8d1e2b.example.com` — без слов `panel`/`sub` в Certificate Transparency логах!) и режима одного домена.
   - Автоматически рандомизируются: логин (14 симв.) и пароль (28 симв.) админа, пользователь/БД/пароль PostgreSQL, логин/пароль метрик, все криптоключи, имя cookie и query-параметр `cookie-gate`, пути редиректа панели/подписок/выхода, префикс подписок, путь XHTTP, порт `remnanode` (`18000–58999`), имя API-токена и тема сайта-заглушки (`random`).
   - Включён `gzip` (требуется для `remnawave/subscription-page` в v3).
   - **16 многостраничных сайтов-заглушек + процедурная генерация (`procedural`)** (6 страниц + `privacy.html` + `404/429/503.html`, `sitemap.xml`, `robots.txt`, 0 внешних CDN, языки `en` и `ru`).
   - Отклонение TLS по голому IP (`ssl_reject_handshake on`).
   - Ротация cookie-gate и редиректов одной командой без обрыва подписок: `sudo easy-remna rotate-secrets`.
3. **fail2ban: схема банов `404 → 429 → 503`**
   - Nginx ограничивает частоту запросов (`429`), число соединений (`503`) и эскалирует повторные `404` в `503`.
   - Джейлы `easy-remna-404`, `easy-remna-429`, `easy-remna-503`, `easy-remna-chain`, `easy-remna-probe`, `easy-remna-recidive` (7 дней) и `sshd` с кастомным action, блокирующим **и TCP, и UDP**.
4. **Жёсткий фаервол**
   - UFW закрывает все входящие порты, кроме **22/TCP** (или активного порта sshd), **80/TCP**, **443/TCP** и **443/UDP**.
   - Все Docker-порты панели/БД/подписок привязаны строго к `127.0.0.1` + постоянный systemd-сервис `easy-remna-docker-fw` закрывает обход UFW через цепочку `DOCKER-USER`.
   - BBR + FQ + увеличенные UDP-буферы для QUIC/Hysteria2.
5. **Let's Encrypt с автопродлением**
   - Certbot (ECDSA P-256), единый SAN-сертификат, HTTP-01 (автопереключение на webroot) или DNS-01 (Cloudflare).
   - `certbot.timer` + deploy-hook автоматически перезагружают Nginx и перезапускают `remnanode` (чтобы Hysteria2 подхватил новый сертификат).
6. **Автообновление панели и Xray-core**
   - Ежедневный `easy-remna-autoupdate.timer` с pre-update дампом БД: обновляет Docker-образы, проверяет свежий релиз `XTLS/Xray-core` (с проверкой **SHA256** и **автоматическим откатом** при сбое!) и обновляет `runetfreedom/russia-v2ray-rules-dat`.
7. **Бэкап, восстановление и перенос клиентов**
   - Полные бэкапы (`pg_dump`, `.env`, compose, Nginx, fail2ban, `/etc/letsencrypt`, заглушка, JSON-экспорт пользователей), опциональное шифрование **AES-256-CBC (PBKDF2)**, ротация, выгрузка в Telegram / `rclone`.
   - Восстановление на том же или новом сервере (с опцией `--domain` для смены домена).
   - Перенос клиентов: `Remnawave ↔ Remnawave` (JSON/CSV и прямой API sync), миграция из **3x-ui** (`x-ui.db` / JSON) и **Marzban** (JSON / API).
8. **Каскады (Bridge / Relay / Multi-Hop)**
   - `Client → Entry → [Mid] → Exit → Internet` через **VLESS+XHTTP+TLS (443/tcp)** или **Hysteria2 (443/udp)** (без Reality!).
   - Автоматический сервисный пользователь Remnawave (устойчиво к очистке `clients` при синхронизации).
   - Поддержка нескольких Exit-серверов с авто-failover (`leastPing` / `leastLoad` / `random` / `roundRobin`).
9. **Обход «белых списков» (БС) и жёсткого DPI/ТСПУ (опционально, без Reality)**
   - **Честное ограничение:** если мобильный оператор режет все зарубежные IP на уровне L3/L4, ни одна настройка на *одном* зарубежном VPS не пробьёт IP-фильтр — требуется входной мост в белом РФ-облаке (каскад `entry → exit`) или разрешённый CDN/reverse-proxy фронт.
   - `easy-remna whitelist check` — определяет страну и ASN/провайдера сервера и подсказывает применимый режим:
     - `anti-dpi` — XHTTP `xPaddingBytes`, чанки `scMaxEachPostBytes`, клиентская ротация `xmux` (против 16–20 КБ TCP-заморозки) и TLS ClientHello `fragment`.
     - `cdn` — добавляет **второй случайный путь XHTTP `packet-up`** (HTTP/1.1 `proxy_pass` без буферизации — работает за любым CDN/WAF), автозагрузку CIDR Cloudflare / пользовательских прокси в Nginx `set_real_ip_from` **и** `fail2ban ignoreip` (защита от самобана CDN), резервный Host `XHTTP-CDN` в панели и опциональный split `downloadSettings`.
     - `ru-bridge` — пресет входного РФ-моста (Yandex/VK/Selectel и др.): `packet-up` + `anti-dpi` + `FRAGMENT-OUT` на TCP-плече `мост → Exit` + постоянная блокировка облачных metadata IP (`169.254.0.0/16`, `100.64.0.0/10`, `fd00:ec2::254/128`).
     - `--salamander` (выключен по умолчанию) — опциональная UDP-обфускация Hysteria2 (`finalmask.udp`); **внимание:** при включении браузеры перестают видеть HTTP/3-заглушку на UDP 443 (TCP HTTPS сохраняется).

## Архитектура разделения порта 443

<p align="center">
  <img src="docs/images/architecture.svg" alt="Архитектура порта 443 TCP/UDP и каскада" width="100%">
</p>

> Если Hysteria2 отключён (или выбрана роль `panel`), Nginx автоматически поднимает нативный `listen 443 quic reuseport; http3 on;`.

## Маршрутизация MAX и РФ

<p align="center">
  <img src="docs/images/routing.svg" alt="Маршрутизация MAX и российских сервисов" width="100%">
</p>

## Быстрый старт

<p align="center">
  <img src="docs/images/wizard-preview.svg" alt="Интерактивный мастер wizard и донастройка reconfigure" width="100%">
</p>

### Интерактивный мастер («ответил и откинулся на спинку кресла»)

```bash
chmod +x easy-remna.sh
sudo ./easy-remna.sh
# или явно:
sudo ./easy-remna.sh wizard
```

- На **чистом сервере** автоматически запускается пошаговый мастер:
  - **Быстрый режим** (4–5 вопросов, все креды, поддомены, cookie, пути и заглушка рандомизируются сами).
  - **Подробный режим** (9 шагов: роль, домены, SSL, панель, транспорты, обход БС, каскад `er-exit://...`, заглушка, SSH IP whitelist, бэкапы AES-256, Telegram, авто-импорт клиентов).
- На **уже установленном сервере** при запуске `sudo ./easy-remna.sh` (или `sudo easy-remna reconfigure`) показывается текущая конфигурация и сразу предлагается **интерактивная донастройка**: отмечаете нужные разделы (`1–11`, например `5 7 9`), отвечаете только по ним, видите diff «было → стало» и список затрагиваемых сервисов, а скрипт автономно обновляет **только их** (БД, пользователи и неизменённые секреты сохраняются). Поддерживается также мягкий подхват уже стоящего Remnawave без `config.env`.
- Все вопросы задаются **до старта**: перед запуском выводится сводка с возможностью отредактировать любой шаг (`1–9`), проверить DNS A-записи или сохранить ответы в `.env` (`s`).
- После подтверждения установка идёт **полностью автономно** (прогресс-бар `[k/N]`, таймер, авто-`doctor`, финальная карточка доступов и уведомление в Telegram).
- Подготовить `.env` заранее (даже локально, без `root`):

```bash
./easy-remna.sh wizard --save-only ./my.env
```

### Полностью автоматическая установка по конфигу

```bash
cp examples/config.example.env my.env
nano my.env
sudo ./easy-remna.sh install --non-interactive --config ./my.env
```

После установки глобально доступна команда `easy-remna`, а все доступы сохраняются в `/etc/easy-remna/credentials.txt` (`chmod 600`).

## 16 многостраничных сайтов-заглушек

<p align="center">
  <img src="docs/images/decoys-gallery.svg" alt="Галерея 16 многостраничных сайтов-заглушек" width="100%">
</p>

| # | ID | Название | Тематика и интерактив |
|---:|---|---|---|
| 1 | `nordic-arch` | Nordic Frame | Архитектурное бюро, светлая редакционная вёрстка, фильтр проектов |
| 2 | `alpine-roast` | Alpine Roast | Обжарочная спешелти-кофе, калькулятор пропорций заваривания |
| 3 | `veloce-studio` | Veloce Studio | Тёмная студия брендинга и моушн-дизайна, фильтр кейсов |
| 4 | `helios-solar` | Helios Grid | Солнечная энергетика, калькулятор выработки кВт·ч и экономии |
| 5 | `meridian-log` | Meridian Notes | Инженерный блог по Linux/PostgreSQL/SRE, фильтр утилит |
| 6 | `botanica-lab` | Botanica Lab | Натуральная косметика, каталог формул и FAQ-аккордеон |
| 7 | `kinetix-fit` | Kinetix Studio | Студия пилатеса и мобильности, интерактивное расписание по дням |
| 8 | `harbor-books` | Harbor Press | Независимое книжное издательство, классическая serif-вёрстка |
| 9 | `terra-ceramic` | Terra & Kiln | Студия авторской керамики и гончарные курсы, фильтр изделий |
| 10 | `stratos-weather` | Stratos Meteo | Тёмный портал прибрежных метеостанций и телеметрии, фильтр постов |
| 11 | `lumen-photo` | Lumen Archive | Тёмная аналоговая фотолаборатория и плёночная печать, фильтр серий |
| 12 | `verve-bakery` | Verve Bakehouse | Ремесленная пекарня на закваске, FAQ-аккордеон по ферментации |
| 13 | `baltic-bike` | Baltic Cycles | Веломастерская городских велосипедов, калькулятор ростовки рамы |
| 14 | `solis-vinyl` | Solis Records | Тёмный независимый виниловый магазин и джаз-лейбл, фильтр релизов |
| 15 | `fjord-hotel` | Fjord House | Бутик-отель и дровяная баня у фьорда, сезонное расписание |
| 16 | `forma-wood` | Forma Joinery | Столярная мастерская мебели из массива дуба и ореха, фильтр мебели |

### Процедурная генерация заглушек (`procedural`)

<p align="center">
  <img src="docs/images/procedural-showcase.svg" alt="Примеры процедурно сгенерированных сайтов-заглушек" width="100%">
</p>

Чтобы сайт-заглушка на вашем сервере был **гарантированно уникальным** (не совпал ни с одним шаблоном по бренду, цветовой палитре, SVG-графике и вёрстке), выберите `procedural` в мастере (`p`) или выполните:

```bash
# Включить процедурную заглушку (уникальный бренд, город, команда, HSL-палитра, SVG, тексты)
sudo easy-remna decoy switch procedural en

# Перегенерировать совершенно новый уникальный сайт в 1 команду (новый seed)
sudo easy-remna decoy reroll en
sudo easy-remna decoy reroll ru
```

`DECOY_SEED` сохраняется в `/etc/easy-remna/config.env`, поэтому генерация детерминирована при перенастройке домена, но меняется полностью при `decoy reroll`.

Смена готовой темы на лету (мгновенно обновляет и HTTPS, и HTTP/3):

```bash
sudo easy-remna decoy switch baltic-bike en
sudo easy-remna decoy switch random ru
```

## Схема банов fail2ban (`404 → 429 → 503`)

<p align="center">
  <img src="docs/images/fail2ban-flow.svg" alt="Схема банов fail2ban 404 -> 429 -> 503 -> Recidive" width="100%">
</p>

| Джейл | Триггер | Порог | Окно | Базовый бан (растёт ×2) |
|---|---|---|---|---|
| `easy-remna-404` | Перебор несуществующих страниц (`404`) | 15 | 1 мин | 15 мин |
| `easy-remna-429` | Превышение `limit_req` Nginx (`429`) | 8 | 1 мин | 1 час |
| `easy-remna-503` | Эскалация повторных `404` / `limit_conn` (`503`) | 5 | 2 мин | 6 часов |
| `easy-remna-chain` | Суммарная волна `404 + 429 + 503` | 20 | 2 мин | 2 часа |
| `easy-remna-probe` | Сканеры (`.env`, `.git`, `wp-login.php`, `../`) | 3 | 5 мин | 24 часа |
| `easy-remna-recidive` | Повторные баны в любом джейле | 3 | 24 ч | **7 дней** |
| `sshd` | Перебор SSH | 5 | 10 мин | 1 час |

## Каскады и обход «белых списков»

<p align="center">
  <img src="docs/images/cascade-whitelist.svg" alt="Топологии каскадов и обхода белых списков" width="100%">
</p>

> 📖 **Пошаговая инструкция по каскадам (`Entry → [Mid] → Exit`), РФ-мосту и балансировке:** **[`docs/CASCADE.md`](docs/CASCADE.md)**

### Обход БС как отдельный connection в подписке + настройка CDN

Если у вас **один зарубежный VPS** (без аренды второго РФ-сервера), можно поставить перед ним собственный CDN-ресурс в режиме `cdn` / `single-cdn`. Обычные прямые подключения **не затрагиваются** — обход БС добавляется в подписку Remnawave как **отдельное подключение (`Host`)**:

```text
Подписка пользователя (Happ / v2rayNG / v2rayN / Sing-box / Mihomo):
  • DE XHTTP                  — обычный быстрый (напрямую на VPS, 0 ₽ за CDN)
  • DE Hysteria2              — обычный UDP/QUIC (напрямую на VPS, 0 ₽ за CDN)
  • DE Обход БС · VK CDN      — ОТДЕЛЬНЫЙ connection (VLESS + XHTTP packet-up, TTL=0)
  • DE Обход БС · Yandex CDN  — 2-й резервный connection (при cdn-add)
  • DE Обход БС · Anti-DPI    — отдельный прямой Anti-DPI connection (padding + xmux)
```

> 📖 **Подробная пошаговая инструкция по настройке всех 9 CDN (VK Cloud, Yandex Cloud, EdgeCenter, Selectel, Gcore, Cloudflare, Fastly, AWS CloudFront, custom) + таблица диагностики ошибок:** **[`docs/CDN-SETUP.md`](docs/CDN-SETUP.md)**

Ключевые возможности:
- **Отдельное подключение + авто-активация:** при включении автоматически обновляет `activeInbounds` ноды, передаёт `xhttpExtraParams` (`xPaddingBytes`, `scMaxEachPostBytes`, `xmux`, `downloadSettings`) с фоллбэком v3 → v2.7, а при `cdn-remove` / `disable` удаляет устаревшие БС-хосты из подписки.
- **Экономия платного трафика CDN:** по умолчанию `DE Обход БС · ...` попадает в `Default-Squad` (**сразу всем**), а с флагом `--separate-squad` выносится в отдельный сквад **`Whitelist-Bypass`** (выдаётся выборочно в панели).
- **9 готовых пресетов** ([config/cdn-providers.json](config/cdn-providers.json)): `vk`, `yandex`, `edgecenter`, `selectel`, `gcore`, `cloudflare`, `fastly`, `cloudfront`, `custom` (**VLESS + XHTTP `packet-up`**, без WebSocket и **без Reality**).
- **Авто-антикэш на origin (Nginx) + DNS за БС:** `gzip off;`, `Cache-Control: no-store, max-age=0`, `600s` таймауты, а кастомные домены CDN в клиентских шаблонах резолвятся через `77.88.8.8` (без фильтра `!geoip:ru`).
- **Защита от самобана `fail2ban`:** авто-загрузка и схлопывание IPv4/IPv6 CIDR активных CDN + ежедневное обновление в `easy-remna-autoupdate.timer`.
- **Опционально:** `Origin-Verify` заголовок (`--origin-secret`, прямые запросы мимо CDN → `404`), **зеркало подписок через CDN** (`--proxy-sub`) и **cross-CDN split** (`POST` через один CDN, `GET` через другой).

**Быстрый старт за 3 шага:**
1. На сервере: `sudo easy-remna whitelist enable --mode cdn --cdn-provider vk --cdn-domain cdn-vk.example.com --origin-secret --proxy-sub`
2. В ЛК CDN создайте ресурс на `https://<MAIN_DOMAIN>:443` и правило **`TTL = 0` (без кэша и Gzip)** для пути из `sudo easy-remna whitelist cdn-guide` (подробно по каждому провайдеру — в [docs/CDN-SETUP.md](docs/CDN-SETUP.md)).
3. Проверьте `sudo easy-remna whitelist cdn-test`, посмотрите подключения `sudo easy-remna whitelist sub-preview` и обновите подписку в приложении.

> **Честные ограничения:** «голый» зарубежный IP без CDN и без РФ-моста не обойдёт жёсткий L3/L4 IP-белый список. Нужен **собственный аккаунт** выбранного CDN (у RU CDN оплата по ГБ; соблюдайте ToS провайдера) и правило `TTL = 0` на путь XHTTP.

## Бэкапы, автообновление и перенос клиентов

<p align="center">
  <img src="docs/images/backup-migrate.svg" alt="Перенос клиентов, бэкапы AES-256 и автообновление" width="100%">
</p>

> 📖 **Подробные инструкции:** перенос клиентов с **3X-UI / Marzban / Remnawave** — **[`docs/MIGRATION.md`](docs/MIGRATION.md)** · бэкапы **AES-256 / Telegram / rclone** и переезд на новый VPS / домен — **[`docs/BACKUP-RESTORE.md`](docs/BACKUP-RESTORE.md)** · эксплуатация и troubleshooting — **[`docs/OPERATIONS.md`](docs/OPERATIONS.md)**.

## Основные команды CLI

```bash
# Мастер, донастройка, диагностика, статус и ротация стелс-секретов
sudo easy-remna wizard
sudo easy-remna reconfigure
sudo easy-remna status
sudo easy-remna doctor
sudo easy-remna rotate-secrets

# Редиректы Nginx
sudo easy-remna nginx redirect-add /panel-go https://panel.example.com/ 302
sudo easy-remna nginx redirect-list
sudo easy-remna nginx redirect-del /panel-go

# Обновления
sudo easy-remna update --run-now
sudo easy-remna update --xray-only
sudo easy-remna update --geo-only

# Бэкап и восстановление (включая перенос на новый домен)
sudo easy-remna backup create
sudo easy-remna backup restore /var/backups/easy-remna/easy-remna-example.com-....tar.gz
sudo easy-remna backup restore /path/to/backup.tar.gz.enc --domain newdomain.com

# Перенос клиентов (подробная инструкция: docs/MIGRATION.md)
sudo easy-remna migrate export /root/users.json
sudo easy-remna migrate import /root/users.json --on-conflict skip --dry-run
sudo easy-remna migrate sync --source-url https://old.example.com --source-token rw_xxx
sudo easy-remna migrate from-3xui /root/x-ui.db --dry-run
sudo easy-remna migrate from-3xui /root/x-ui.db --on-conflict skip
sudo easy-remna migrate from-marzban /root/marzban-users.json --dry-run
sudo easy-remna migrate from-marzban --marzban-url https://old.example.com:8000 --marzban-user admin --marzban-pass '...' --dry-run

# Обход «белых списков» / DPI (без Reality)
sudo easy-remna whitelist check
sudo easy-remna whitelist cdn-providers
sudo easy-remna whitelist enable --mode anti-dpi

# Обход БС с ОДНОГО зарубежного VPS — отдельный connection в подписке (подробнее: docs/CDN-SETUP.md)
sudo easy-remna whitelist enable --mode cdn --cdn-provider vk --cdn-domain cdn-vk.example.com --origin-secret --proxy-sub
# (добавьте --separate-squad, чтобы выдавать платный CDN только пользователям в скваде Whitelist-Bypass)
# Добавить 2-й резервный CDN (со своим названием и/или асимметричным split download)
sudo easy-remna whitelist cdn-add --provider yandex --domain cdn-ya.example.com --download-domain cdn-vk.example.com --remark "DE Обход БС · Yandex"
sudo easy-remna whitelist cdn-list
sudo easy-remna whitelist sub-preview        # список отдельных подключений в подписке + vless:// шаблоны
sudo easy-remna whitelist cdn-guide          # точная шпаргалка для ЛК CDN (Origin, TTL=0, заголовки)
sudo easy-remna whitelist cdn-test           # проверить HTTPS и Cache-Control: no-store через CDN
sudo easy-remna whitelist update-cdn-ips     # обновить CIDR всех активных CDN (алиас: update-cf-ips)
sudo easy-remna whitelist cdn-remove <tag>   # удалить CDN и убрать его connection из подписки

# Режим РФ-моста (каскад), статус и отключение
sudo easy-remna whitelist enable --mode ru-bridge --fragment
sudo easy-remna whitelist status
sudo easy-remna whitelist disable

# Настройка каскада (Entry -> Exit)
# 1. На Exit-сервере:
sudo easy-remna cascade export-token xhttp
# (или hysteria2)
# 2. На Entry-сервере:
sudo easy-remna cascade add --token "er-exit://..."
# Для мульти-хопа (Entry -> Mid -> Exit) добавьте --via <tag-mid>
# Для балансировки нескольких Exit-нод:
sudo easy-remna cascade strategy leastPing
sudo easy-remna cascade apply
sudo easy-remna cascade test
```

## Структура репозитория

```text
easy-remna/
├── install.sh                   # Bootstrap-установщик для запуска в 1 клик через curl
├── easy-remna.sh                # Главный CLI и интерактивный запуск
├── config/
│   ├── routing-lists.json       # Списки доменов MAX, РФ и URL геоданных
│   └── cdn-providers.json       # Пресеты 9 CDN (VK Cloud, Yandex, EdgeCenter, Selectel, Gcore, CF, Fastly, CloudFront, custom)
├── examples/
│   └── config.example.env       # Пример .env для --non-interactive установки
├── lib/
│   ├── common.sh                # Утилиты, логирование, генераторы рандомизации
│   ├── i18n.sh                  # Выбор языка CLI / мастера (Русский / English)
│   ├── wizard.sh                # Пошаговый мастер (wizard) и донастройка (reconfigure)
│   ├── remnawave.sh             # Panel (v3+), Subscription Page, Remnanode, geodata
│   ├── nginx.sh                 # HTTPS + HTTP/3, XHTTP, cookie-gate, редиректы, Real-IP
│   ├── decoy.sh                 # Управление 8 многостраничными сайтами-заглушками
│   ├── ssl.sh                   # Let's Encrypt (Certbot ECDSA P-256) + deploy-hook
│   ├── fail2ban.sh              # Прогрессивные баны 404 → 429 → 503 + probe + recidive
│   ├── firewall.sh              # UFW (22, 80, 443 TCP/UDP) + DOCKER-USER + BBR/QUIC
│   ├── autoupdate.sh            # Автообновление панели, Xray-core (SHA256 + откат), geodata
│   ├── backup.sh                # Бэкапы (AES-256, Telegram, rclone) и восстановление
│   ├── cascade.sh               # Каскады Entry → [Mid] → Exit и failover-балансировка
│   └── whitelist.sh             # Обход «белых списков» / DPI (anti-dpi, cdn, ru-bridge)
├── docs/
│   ├── CLIENTS.md               # Подключение клиентов (Happ, v2rayNG, v2rayN, Sing-box, Mihomo) + памятка
│   ├── CDN-SETUP.md             # Полная пошаговая инструкция по настройке всех 9 CDN + troubleshooting
│   ├── CASCADE.md               # Каскады Entry → [Mid] → Exit, РФ-мост и балансировка / failover
│   ├── MIGRATION.md             # Пошаговая инструкция по переносу клиентов с 3X-UI, Marzban и Remnawave
│   ├── BACKUP-RESTORE.md        # Бэкапы (AES-256, Telegram, rclone), переезд на новый VPS и смена домена
│   ├── OPERATIONS.md            # DNS/SSL, cookie-gate, UFW, fail2ban, обновления, роутинг и troubleshooting
│   └── images/                  # SVG-баннер, схемы архитектуры/маршрутизации/fail2ban и галерея заглушек
├── tools/
│   ├── remna_api.py             # REST API клиент Remnawave v3/v2 + генератор конфигов
│   ├── remna_migrate.py         # Перенос клиентов (Remnawave, 3x-ui, Marzban)
│   ├── cdn_helper.py            # Менеджер CDN-фронтов, авто-схлопывание CIDR и генератор инструкций ЛК CDN
│   ├── generate_decoys.py       # Генератор 16 многостраничных заглушек + procedural (EN/RU)
│   ├── decoy_themes_extra.py    # Дополнительные 8 тем заглушек
│   ├── procedural_decoy.py      # Процедурный генератор (бренд, HSL-палитра, SVG, контент)
│   └── generate_readme_assets.py # Генератор SVG-иллюстраций для README
└── tests/
    └── verify.sh                # Автоматическая локальная проверка (12 этапов)
```

## Редактирование списков MAX и РФ

Все домены и источники геоданных вынесены в [config/routing-lists.json](config/routing-lists.json). После правок обновите профиль и клиентские шаблоны через `tools/remna_api.py` или повторный `easy-remna cascade apply`.

## Локальная проверка (тесты)

```bash
bash tests/verify.sh
```

## Благодарности

`easy-remna` — это независимый community-автоустановщик, который стал возможен только благодаря титаническому труду разработчиков и исследователей из open-source сообщества. Огромное спасибо:

### Панель управления
- **Команде [Remnawave](https://github.com/remnawave)** ([документация](https://docs.rw)) — за современную, быструю и продуманную панель управления (`backend`, `subscription-page`, `node`), удобный REST API v3 и активное развитие экосистемы. *(`easy-remna` не является официальным проектом Remnawave.)*

### Ядра, протоколы и транспорты
- **[Project X / XTLS (`Xray-core`)](https://github.com/XTLS/Xray-core)** — за VLESS, транспорт XHTTP (`packet-up`, `xmux`, `downloadSettings`), TLS ClientHello fragmentation и нативную поддержку Hysteria2.
- **[Aperture Internet Laboratory (`Hysteria 2`)](https://github.com/apernet/hysteria)** — за протокол Hysteria 2 поверх QUIC и концепцию HTTP/3 masquerade.
- **[SagerNet (`sing-box`)](https://github.com/SagerNet/sing-box)** — за универсальное кроссплатформенное ядро и формат `.srs` rule-set.
- **[MetaCubeX (`mihomo`)](https://github.com/MetaCubeX/mihomo)** — за развитие ядра Mihomo (Clash Meta) и бинарных правил `.mrs`.

### Геоданные, маршрутизация и сетевые данные
- **[runetfreedom (`russia-v2ray-rules-dat`)](https://github.com/runetfreedom/russia-v2ray-rules-dat)** — за регулярно обновляемые российские базы `geoip.dat` и `geosite.dat` с контрольными суммами SHA256.
- **[SagerNet `sing-geoip`](https://github.com/SagerNet/sing-geoip) / [`sing-geosite`](https://github.com/SagerNet/sing-geosite)** и **[MetaCubeX `meta-rules-dat`](https://github.com/MetaCubeX/meta-rules-dat)** — за готовые клиентские наборы правил маршрутизации.
- **[RIPE NCC (`RIPEstat`)](https://stat.ripe.net/)** — за открытый BGP API, позволяющий автоматически подтягивать и схлопывать доверенные CIDR-диапазоны CDN.

### Клиентские приложения и смежные панели
- Авторам и мейнтейнерам **[Happ](https://www.happ.su/)**, **[v2rayNG](https://github.com/2dust/v2rayNG)**, **[v2rayN](https://github.com/2dust/v2rayN)**, **[Karing](https://github.com/KaringX/karing)**, **[FlClash](https://github.com/chen08209/FlClash)**, **[Clash Verge Rev](https://github.com/clash-verge-rev/clash-verge-rev)** и **[Hiddify](https://github.com/hiddify/hiddify-app)** — за удобные клиенты с поддержкой XHTTP, Hysteria2 и гибкой маршрутизации.
- Командам **[3X-UI (`MHSanaei/3x-ui`)](https://github.com/MHSanaei/3x-ui)** и **[Marzban (`Gozargah/Marzban`)](https://github.com/Gozargah/Marzban)** — за огромный вклад в open-source self-hosted инфраструктуру.

### Базовая инфраструктура и безопасность
- Разработчикам **[Nginx](https://nginx.org/)**, **[PostgreSQL](https://www.postgresql.org/)**, **[Valkey](https://github.com/valkey-io/valkey)**, **[Docker](https://www.docker.com/)**, **[Let's Encrypt](https://letsencrypt.org/)** и **[EFF Certbot](https://certbot.eff.org/)**, **[Fail2ban](https://github.com/fail2ban/fail2ban)**, **UFW / Netfilter (`iptables`)**, **[OpenSSL](https://www.openssl.org/)**, **[rclone](https://github.com/rclone/rclone)**, **jq**, **SQLite** и **Python**.
- Всем исследователям, авторам технических разборов DPI / XHTTP / «белых списков» (включая участников антицензурного open-source сообщества), а также пользователям, которые находят баги *(и опечатки в ASCII-баннерах!)* и помогают делать инструмент лучше.

### Маскот и пушистая поддержка 🐾
- **[Рэмми (Remmy)](docs/images/mascot.svg)** — нашему официальному маскоту-котику и бессменному стражу порта `443`, который приветствует в README и в CLI-баннере.
- **Всей команде котиков со схем** — котику-сисадмину в очках, любопытному котику с антенной, регулировщику `DIRECT`/`BLOCK`, крутому котику в очках, четвёрке охранников `fail2ban` (`404 → 429 → 503 → Recidive`), котику-детективу в шляпе и с моноклем, волшебнику `wizard`, чилловому котику с кофе, художнику в берете, процедурным мини-котикам, ниндзя на CDN-облаке, курьеру миграции, сонному ночному сторожу бэкапов и котикам, мирно спящим на терминале и резервной failover-ноде.
- **И вообще всем котикам на свете** — домашним, уличным и приютским; тем, кто важно ходит по клавиатуре прямо во время деплоя, греется на роутерах и ноутбуках, мурчит в трудный день и напоминает, ради чего вообще существует интернет.

> Если вам полезен `easy-remna`, поддержите звёздами (★) и донатами в первую очередь разработчиков **Remnawave**, **Xray-core**, **Hysteria**, **sing-box**, **mihomo** и **runetfreedom**!
>
> 🐾 **И ещё одна важная просьба от нас и Рэмми:** если есть возможность — поддержите хотя бы небольшой копеечкой, кормом, лекарствами, волонтёрством или добрым репостом **проверенный приют для бездомных животных** в вашем городе (или фонд помощи животным, которому вы доверяете). Маленькой помощи не бывает — даже стоимость одной чашки кофе для хвостатых правда очень важна и нужна. 💛
