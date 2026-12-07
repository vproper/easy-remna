**🇷🇺 Русский** · [🇬🇧 English](en/MIGRATION.md) · [🇮🇷 فارسی](fa/MIGRATION.md) · [🇨🇳 简体中文](zh-CN/MIGRATION.md) · [⬅ README](../README.md)

# Пошаговая инструкция: перенос клиентов с 3X-UI, Marzban (и другой Remnawave)

`easy-remna` включает встроенный инструмент миграции ([`tools/remna_migrate.py`](../tools/remna_migrate.py), без внешних зависимостей), который позволяет безопасно перенести пользователей в **Remnawave v3+ / v2.7+** с предпросмотром (`--to-json`, `--dry-run`), сохранением UUID/паролей и контролем конфликтов.

> **Важно:** `easy-remna` использует **VLESS + XHTTP + TLS** (TCP 443) и **Hysteria2** (UDP 443) **без Reality**. Старые `vless://...security=reality` или `vmess://` ссылки после переезда перестанут работать — пользователям потребуется **новая ссылка подписки Remnawave** (при этом их `vlessUuid`, пароли, лимиты и даты окончания переносятся автоматически).

---

## Содержание

1. [Что переносится, а что нет](#1-что-переносится-а-что-нет)
2. [Общие правила безопасного переезда](#2-общие-правила-безопасного-переезда)
3. [Перенос с 3X-UI (SQLite `x-ui.db` или JSON)](#3-перенос-с-3x-ui-sqlite-x-uidb-или-json)
4. [Перенос с Marzban (Live API или JSON)](#4-перенос-с-marzban-live-api-или-json)
5. [Бонус: перенос с другой панели Remnawave](#5-бонус-перенос-с-другой-панели-remnawave)
6. [Интерактивный импорт через меню / мастер](#6-интерактивный-импорт-через-меню--мастер)
7. [Флаги миграции и выбор сквадов](#7-флаги-миграции-и-выбор-сквадов)
8. [Что сделать после переноса (чек-лист)](#8-что-сделать-после-переноса-чек-лист)
9. [Диагностика и частые ошибки](#9-диагностика-и-частые-ошибки)

---

## 1. Что переносится, а что нет

### Сравнение маппинга полей

| Поле в Remnawave | Из **3X-UI** (`x-ui.db` / JSON) | Из **Marzban** (API / JSON) | Примечание |
|---|---|---|---|
| `username` | `email` *(фоллбэк: `id`)* | `username` | Санитизируется в `[a-zA-Z0-9_-]`, длина `3..36` симв. |
| `status` | `enable`: `true → ACTIVE`, `false → DISABLED` | `active → ACTIVE`, `disabled → DISABLED`, `limited → LIMITED`, `expired → EXPIRED`, **`on_hold → DISABLED`** | Отложенные `on_hold` из Marzban станут `DISABLED` |
| `vlessUuid` | `id` *(если валидный 36-симв. UUID)* | `proxies.vless.id` | Сохраняется по умолчанию (отключается `--regenerate-secrets`) |
| `trojanPassword` | `password` | `proxies.trojan.password` | Сохраняется по умолчанию |
| `ssPassword` | — | `proxies.shadowsocks.password` | Сохраняется по умолчанию |
| `shortUuid` | `subId` | — | Сохраняет токен подписки 3X-UI (если не занят) |
| `trafficLimitBytes` | `totalGB` *(в БД 3X-UI хранится в байтах)* | `data_limit` *(байты)* | `0` = безлимит |
| `trafficLimitStrategy` | `NO_RESET` | `no_reset → NO_RESET`, `day → DAY`, `week → WEEK`, `month → MONTH`, **`year → NO_RESET`** | Сброс раз в год переводится в `NO_RESET` |
| `expireAt` | `expiryTime` *(Unix мс/сек)* | `expire` *(Unix сек)* | `0` / пусто → `2099-12-31T23:59:59.000Z` |
| `telegramId` | `tgId` *(если число)* | — | Удобно для привязки к Telegram-боту |
| `hwidDeviceLimit` | `limitIp` *(если `> 0`)* | — | Ограничение по устройствам |
| `description` | `migrated from 3x-ui (<remark>)` | `note` *(или `migrated from Marzban`)* | До 500 символов |

### Что **НЕ** переносится автоматически (учитывайте заранее)

- **Уже израсходованный трафик** (`up + down` в 3X-UI, `used_traffic` в Marzban) — переносится только *лимит*, счётчик потребления в новой панели начинается с `0`.
- **Таймер «активация после первого подключения»** в 3X-UI (отрицательный `expiryTime < 0`) — преобразуется в бессрочный `2099-12-31T23:59:59.000Z`. Проверьте таких клиентов в `--to-json` заранее.
- **Протоколы VMess / Shadowsocks / Reality-ключи** — клиенты подключаются к новым инбаундам Remnawave (`VLESS + XHTTP + TLS`, `Hysteria2`, опционально `Обход БС · CDN`).
- **Дубликаты `email` в разных инбаундах 3X-UI** — берётся первое вхождение (в Remnawave один пользователь автоматически получает доступ сразу ко всем инбаундам своего сквада).

---

## 2. Общие правила безопасного переезда

```mermaid
flowchart LR
    A["1. Снять дамп (x-ui.db / Marzban)"] --> B["2. Бэкап (backup create)"]
    B --> C["3. Проверка (--to-json)"]
    C --> D["4. Сухой прогон (--dry-run)"]
    D --> E["5. Импорт (--on-conflict skip)"]
    E --> F["6. Удалить дампы с UUID"]
```

Перед импортом на новом сервере с `easy-remna` всегда сделайте снимок БД (чтобы при желании откатиться за секунды):

```bash
sudo easy-remna backup create
```

---

## 3. Перенос с 3X-UI (SQLite `x-ui.db` или JSON)

### Шаг 1. Заберите базу `x-ui.db` со старого сервера

#### Если 3X-UI установлен напрямую в систему (обычно `/etc/x-ui/x-ui.db`)

На **старом** сервере сделайте консистентную копию SQLite (это безопасно даже при работающем 3X-UI и сбрасывает WAL-журнал!):

```bash
# Вариант 1 (рекомендуется, с sqlite3):
sqlite3 /etc/x-ui/x-ui.db ".backup '/tmp/x-ui-backup.db'"

# Вариант 2 (если sqlite3 не установлен — кратко остановите панель):
systemctl stop x-ui && cp /etc/x-ui/x-ui.db /tmp/x-ui-backup.db && systemctl start x-ui
```

#### Если 3X-UI работает в Docker

```bash
# Найдите имя контейнера (обычно 3x-ui)
docker ps --format '{{.Names}}'
# Скопируйте БД из контейнера
docker cp 3x-ui:/etc/x-ui/x-ui.db /tmp/x-ui-backup.db
# (либо с тома на хосте, часто /opt/3x-ui/db/x-ui.db или ~/3x-ui/db/x-ui.db)
```

#### Перенесите файл на новый сервер (через `scp`)

Выполните на **старом** сервере (или с локального ПК):

```bash
chmod 600 /tmp/x-ui-backup.db
scp /tmp/x-ui-backup.db root@<IP_НОВОГО_СЕРВЕРА>:/root/x-ui.db
```

> **Альтернатива через веб-интерфейс 3X-UI:** откройте панель 3X-UI → **Settings → Export Database** (скачается `x-ui.db`) и загрузите на новый сервер в `/root/x-ui.db`.
>
> **Альтернатива через JSON:** `from-3xui` также понимает JSON-файлы в форматах:
> - массив инбаундов `[{"remark": "...", "settings": "{...}"}]`;
> - ответ API 3X-UI `/panel/api/inbounds/list` (`{"obj": [...]}`);
> - объект `{"inbounds": [...]}` или `{"clients": [...]}`;
> - плоский список клиентов `[{"email": "alice", "id": "uuid", ...}]`.

---

### Шаг 2. Предпросмотр: конвертируйте в JSON и проверьте клиентов

На **новом** сервере:

```bash
chmod 600 /root/x-ui.db

# Только конвертация (панель Remnawave НЕ затрагивается!)
sudo easy-remna migrate from-3xui /root/x-ui.db --to-json /root/xui-preview.json

# Посмотрите количество и первые пару записей
jq '{count, sample: .users[:3]}' /root/xui-preview.json
```

При необходимости отредактируйте `/root/xui-preview.json` (например, поправьте `expireAt` у клиентов с отрицательным `expiryTime` или скорректируйте `username`) — после правок импортируйте уже JSON командой `easy-remna migrate import`.

---

### Шаг 3. Сухой прогон (`--dry-run`)

```bash
sudo easy-remna migrate from-3xui /root/x-ui.db --dry-run
```

Вы увидите построчный список:
```text
[DRY-RUN] CREATE alice (limit=107374182400, expire=2027-03-01T00:00:00.000Z)
[DRY-RUN] CREATE bob (limit=0, expire=2099-12-31T23:59:59.000Z)
{"parsed": 2, "created": 2, "updated": 0, "skipped": 0, "failed": 0}
```

---

### Шаг 4. Боевой импорт в Remnawave

```bash
# Импорт напрямую из x-ui.db (существующие логины пропускаются, UUID и subId сохраняются)
sudo easy-remna migrate from-3xui /root/x-ui.db --on-conflict skip

# ИЛИ если вы вручную правили /root/xui-preview.json:
sudo easy-remna migrate import /root/xui-preview.json --on-conflict skip
```

В конце выведется JSON-отчёт: `{"parsed": 42, "created": 42, "updated": 0, "skipped": 0, "failed": 0}`.

---

## 4. Перенос с Marzban (Live API или JSON)

Доступны **два способа**: прямое подключение к API работающего Marzban **или** импорт из JSON-файла.

### Способ А — Прямой перенос по API Marzban (самый быстрый)

Работает, если новый сервер имеет доступ по HTTPS/HTTP к панели Marzban:

```bash
# 1. Предпросмотр в JSON (без изменения Remnawave)
sudo easy-remna migrate from-marzban \
  --marzban-url "https://old-marzban.example.com:8000" \
  --marzban-user "admin" \
  --marzban-pass "ВАШ_ПАРОЛЬ_MARZBAN" \
  --to-json /root/marzban-preview.json

# (если на Marzban самоподписанный SSL-сертификат — добавьте --insecure)

# 2. Проверьте результат (обратите внимание на статусы on_hold -> DISABLED!)
jq '{count, sample: .users[:3]}' /root/marzban-preview.json

# 3. Сухой прогон
sudo easy-remna migrate import /root/marzban-preview.json --dry-run

# 4. Боевой импорт
sudo easy-remna migrate import /root/marzban-preview.json --on-conflict skip
```

Либо сразу без промежуточного файла (сначала с `--dry-run`, потом без него):

```bash
sudo easy-remna migrate from-marzban \
  --marzban-url "https://old-marzban.example.com:8000" \
  --marzban-user "admin" \
  --marzban-pass "ВАШ_ПАРОЛЬ_MARZBAN" \
  --on-conflict skip \
  --dry-run
```

> **Совет по безопасности:** после команды с `--marzban-pass` очистите строку из истории bash (`history -d $(history 1 | awk '{print $1}')`) или используйте Способ Б с промежуточным JSON-файлом.

---

### Способ Б — Через JSON-файл (если панель Marzban закрыта фаерволом)

#### 1. Выгрузите пользователей на **старом** сервере Marzban

Через локальный API (порт обычно `8000`):

```bash
# Получить JWT-токен (пароль введёте скрыто)
read -r -p "Логин админа Marzban: " MZB_USER
read -r -s -p "Пароль админа Marzban: " MZB_PASS; echo

MZB_TOKEN="$(curl -kfsS -X POST "http://127.0.0.1:8000/api/admin/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  --data-urlencode "username=${MZB_USER}" \
  --data-urlencode "password=${MZB_PASS}" \
  | jq -r '.access_token')"

# Сохранить всех пользователей в JSON
curl -kfsS "http://127.0.0.1:8000/api/users" \
  -H "Authorization: Bearer ${MZB_TOKEN}" \
  -o /tmp/marzban-users.json
chmod 600 /tmp/marzban-users.json

# Проверить количество
jq '.users | length' /tmp/marzban-users.json
```

*(Если Marzban слушает HTTPS на порту 8000 или 443 — замените `http://127.0.0.1:8000` на `https://127.0.0.1:8000` или `https://ваш-домен`.)*

#### 2. Скопируйте JSON на **новый** сервер

```bash
scp /tmp/marzban-users.json root@<IP_НОВОГО_СЕРВЕРА>:/root/marzban-users.json
```

#### 3. Проверьте и импортируйте на **новом** сервере

```bash
chmod 600 /root/marzban-users.json

# Сухой прогон
sudo easy-remna migrate from-marzban /root/marzban-users.json --dry-run

# Боевой импорт (с сохранением VLESS UUID, Trojan и Shadowsocks паролей)
sudo easy-remna migrate from-marzban /root/marzban-users.json --on-conflict skip
```

---

## 5. Бонус: перенос с другой панели Remnawave

### Вариант 1 — Прямая синхронизация по API (`sync`)

```bash
# Сухой прогон
sudo easy-remna migrate sync \
  --source-url "https://old-panel.example.com" \
  --source-token "eyJ..." \
  --on-conflict skip \
  --dry-run

# Боевой перенос
sudo easy-remna migrate sync \
  --source-url "https://old-panel.example.com" \
  --source-token "eyJ..." \
  --on-conflict skip
```

### Вариант 2 — Через файл JSON / CSV

```bash
# На старом сервере (JSON для полного переноса, CSV для отчёта/Excel):
sudo easy-remna migrate export /root/remna-users.json
sudo easy-remna migrate export /root/remna-users.csv

# На новом сервере:
sudo easy-remna migrate import /root/remna-users.json --on-conflict skip --dry-run
sudo easy-remna migrate import /root/remna-users.json --on-conflict skip
```

> Для полного переезда **всей** панели Remnawave (с историей, нодами, хостами, конфигами и SSL) лучше использовать `easy-remna backup create` → `easy-remna backup restore <archive> [--domain newdomain.com]`.

---

## 6. Интерактивный импорт через меню / мастер

Если не хочется вводить CLI-команды вручную:

- **При первичной установке:** `sudo easy-remna wizard` → режим **2 (Подробный)** → **Шаг 9** → «Импортировать существующих клиентов сразу после установки?» → выберите `3x-ui` / `Marzban` / `Remnawave JSON` и укажите путь к файлу.
- **На уже установленном сервере (донастройка):** `sudo easy-remna reconfigure` → раздел **`11` (Импорт клиентов)**.
- **Из полного меню управления:** `sudo easy-remna` → пункт **`10` (Перенос клиентов)** → `d` (3x-ui) / `e` (Marzban).

---

## 7. Флаги миграции и выбор сквадов

Все команды (`import`, `sync`, `from-3xui`, `from-marzban`) поддерживают одинаковые флаги:

| Флаг | По умолчанию | Описание |
|---|---|---|
| `--dry-run` | выкл | Показать, кто будет создан/обновлён, **без** записи в Remnawave |
| `--to-json <file.json>` | — | *(Для `from-3xui` и `from-marzban`)* Только сконвертировать в JSON для ручной проверки/правки |
| `--on-conflict skip` | **да** | Пропускать уже существующих пользователей с таким же `username` |
| `--on-conflict update` | — | Обновлять статус, лимит трафика, `expireAt` и поля существующих пользователей |
| `--on-conflict rename` | — | Создавать копию с суффиксом `_2`, `_3`, ... |
| `--squad-uuid <uuid>` | 1-й сквад (`Default-Squad`) | Назначить конкретный Internal Squad (можно указать **несколько раз**!) |
| `--regenerate-secrets` | выкл | Сгенерировать всем новые `vlessUuid`, пароли и `shortUuid` вместо сохранения старых |
| `--insecure` | выкл | Игнорировать ошибки SSL-сертификата на старом сервере Marzban/Remnawave |

### Как сразу выдать перенесённым клиентам и прямой доступ, и CDN обход БС (`Whitelist-Bypass`)

Посмотрите UUID сквадов из `/etc/easy-remna/config.env`:

```bash
grep -E '^(INTERNAL_SQUAD_UUID|WL_BS_SQUAD_UUID)=' /etc/easy-remna/config.env
```

Передайте оба `--squad-uuid` при импорте:

```bash
sudo easy-remna migrate from-3xui /root/x-ui.db \
  --squad-uuid "<INTERNAL_SQUAD_UUID>" \
  --squad-uuid "<WL_BS_SQUAD_UUID>" \
  --on-conflict skip
```

---

## 8. Что сделать после переноса (чек-лист)

1. **Проверьте пользователей в панели Remnawave:** откройте ссылку входа из `/etc/easy-remna/credentials.txt` → **Users** — убедитесь, что количество, статусы, даты `expireAt` и привязка к скваду (`Default-Squad`) верны.
2. **Проверьте `on_hold` (из Marzban) и бессрочных (из 3X-UI):**
   - В Marzban клиенты `on_hold` перенеслись со статусом `DISABLED` — активируйте нужных вручную.
   - В 3X-UI клиенты с отрицательным `expiryTime` (отсчёт с первого подключения) получили `2099-12-31`.
3. **Протестируйте подписку на 1–2 клиентах:** скопируйте новую ссылку подписки из панели и импортируйте в **Happ / v2rayNG / v2rayN / Shadowrocket / Sing-box / Mihomo**. Проверьте:
   - `DE XHTTP` (TCP 443) работает;
   - `DE Hysteria2` (UDP 443) работает;
   - `DE Обход БС · ...` работает *(если включён CDN — см. [`docs/CDN-SETUP.md`](CDN-SETUP.md))*;
   - РФ-сайты идут в `DIRECT`, MAX (`max.ru`) заблокирован.
4. **Раздайте клиентам новые ссылки подписки:**
   - Адрес подписки: `https://<SUB_DOMAIN>/<SUB_PREFIX>/<shortUuid>` *(или через зеркало CDN, если клиент за БС)*.
   - Короткий редирект (если включён): `https://<MAIN_DOMAIN>/<SUB_REDIRECT_PATH>/<shortUuid>`.
   - Если переезжаете **на том же домене**, можно настроить редирект старых ссылок через `sudo easy-remna nginx redirect-add </old> <https://...> 302`.
   - При переезде с **3X-UI** токен `subId` сохранился как `shortUuid`, поэтому при наличии бота или рассылки легко сформировать новые URL пакетно (или выгрузить готовый список через `sudo easy-remna migrate export /root/new-users.csv`).
5. **Удалите временные дампы с секретами (UUID/паролями) на обоих серверах!**

```bash
# На новом сервере:
rm -f /root/x-ui.db /root/xui-preview.json /root/marzban-users.json /root/marzban-preview.json /root/remna-users.json /root/remna-users.csv

# На старом сервере:
rm -f /tmp/x-ui-backup.db /tmp/marzban-users.json
```

---

## 9. Диагностика и частые ошибки

| Проблема / ошибка | Причина | Решение |
|---|---|---|
| `sqlite3.OperationalError: database is locked` или пустые клиенты | Скопирован `x-ui.db` без сброса WAL-журнала (`x-ui.db-wal`) во время работы панели | Сделайте копию через `sqlite3 /etc/x-ui/x-ui.db ".backup '/tmp/x-ui-backup.db'"` либо временно остановите `x-ui` на время `cp`. |
| `failed > 0` при импорте или изменился `vlessUuid` / `shortUuid` | Конфликт `shortUuid`/`vlessUuid` с уже существующим пользователем или строгая валидация формата `subId` | Скрипт автоматически делает фоллбэк и создаёт пользователя с новым UUID/shortUuid (проверьте `[ERR]` в stderr). При массовых коллизиях запустите с `--regenerate-secrets`. |
| Пропали кириллица / пробелы / `@` / `.` в именах | Remnawave разрешает в `username` только `[a-zA-Z0-9_-]` (3–36 симв.) | Инструмент автоматически заменяет недопустимые символы на `_` (например `ivan.petrov@mail` → `ivan_petrov_mail`). Проверьте маппинг заранее через `--to-json`. |
| Из 3X-UI перенеслось меньше клиентов, чем строк в панели | Один и тот же `email` встречался в нескольких инбаундах (например, VLESS + Hysteria) | Это нормально: дубликаты по `email` объединяются в одного пользователя Remnawave, которому доступны все протоколы его сквада. |
| В Marzban перенеслись `0` пользователей или `HTTP 401` | Неверный логин/пароль или Marzban требует `sudo` админа | Проверьте, что учётная запись в Marzban — sudo-администратор, а URL указан без `/dashboard` (например `https://panel.example.com:8000`). |
| `SSL: CERTIFICATE_VERIFY_FAILED` при `from-marzban` | Самоподписанный сертификат или подключение по IP | Добавьте флаг `--insecure` либо выгрузите JSON локально на старом сервере (Способ Б). |
| В Marzban > 1000 пользователей и API вернул не всех | Лимит/таймаут в старых версиях Marzban или прокси | Выгрузите с явным параметром `curl ".../api/users?offset=0&limit=5000"` и импортируйте как JSON-файл. |
| У всех клиентов после импорта `0 GB used` | История потреблённого трафика не переносится | Ожидаемое поведение; переносится только лимит `trafficLimitBytes` и дата `expireAt`. |
| У части клиентов из 3X-UI нет подключений в подписке | Не задан Internal Squad или пустая нода | Убедитесь, что в панели у пользователей выбран `Default-Squad`, и проверьте `sudo easy-remna whitelist sub-preview`. |
