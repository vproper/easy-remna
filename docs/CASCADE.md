**🇷🇺 Русский** · [🇬🇧 English](en/CASCADE.md) · [🇮🇷 فارسی](fa/CASCADE.md) · [🇨🇳 简体中文](zh-CN/CASCADE.md) · [⬅ README](../README.md)

# Пошаговая инструкция: каскады, РФ-мост и авто-failover (`Entry → [Mid] → Exit`)

Эта инструкция описывает, как объединить **два и более VPS** в каскад (цепочку), настроить **входной РФ-мост** для обхода жёстких L3/L4 «белых списков», собрать **мульти-хоп** (`Entry → Mid → Exit`) и включить **балансировку с автоматическим failover** (`leastPing` / `leastLoad`).

Все межнодовые соединения идут **строго по порту 443** — `VLESS + XHTTP + TLS` (TCP 443) или `Hysteria2` (UDP 443), **БЕЗ Reality**.

---

## Содержание

1. [Что выбрать: РФ-мост (каскад) или один VPS + CDN?](#1-что-выбрать-рф-мост-каскад-или-один-vps--cdn)
2. [Архитектура и роли серверов](#2-архитектура-и-роли-серверов)
3. [Сценарий 1 — Классический РФ-мост (`Entry → Exit`)](#3-сценарий-1--классический-рф-мост-entry--exit)
4. [Сценарий 2 — Балансировка и авто-failover (2+ Exit-сервера)](#4-сценарий-2--балансировка-и-авто-failover-2-exit-сервера)
5. [Сценарий 3 — Мульти-хоп (`Entry → Mid → Exit`)](#5-сценарий-3--мульти-хоп-entry--mid--exit)
6. [Распределённая панель (удалённые ноды `exit` / `entry` / `mid`)](#6-распределённая-панель-удалённые-ноды-exit--entry--mid)
7. [Управление каскадом (шпаргалка команд)](#7-управление-каскадом-шпаргалка-команд)
8. [Диагностика и частые ошибки](#8-диагностика-и-частые-ошибки)

---

## 1. Что выбрать: РФ-мост (каскад) или один VPS + CDN?

| Критерий | Один зарубежный VPS + CDN ([`docs/CDN-SETUP.md`](CDN-SETUP.md)) | Каскад: РФ-мост (`entry`) → Зарубежный `exit` |
|---|---|---|
| Сколько VPS нужно | **1** (зарубежный) | **2+** (РФ-облако + зарубежный Exit) |
| Оплата трафика | По ГБ на тарифе CDN (VK/Yandex/EdgeCenter) | Фиксированная цена VPS (обычно дешевле при большом трафике!) |
| Поддержка UDP / Hysteria2 от клиента | Нет (только TCP HTTPS `packet-up`) | **Да** (и XHTTP TCP 443, и Hysteria2 UDP 443!) |
| Обход жёстких L3/L4 белых списков | Высокий (если CDN-пул в БС) | **Максимальный** (если IP вашего РФ-облака в БС) |
| Изоляция cloud metadata (SSRF) | Включена | **Включена** (`169.254.0.0/16`, `100.64.0.0/10`, `fd00:ec2::254/128` → `BLOCK`) |

---

## 2. Архитектура и роли серверов

```mermaid
flowchart LR
    C["Клиент в РФ"] -- "XHTTP packet-up / Hy2 (443)" --> E["Entry (РФ-облако · ru-bridge)"]
    E -- "XHTTP + TLS fragment (TCP 443)" --> M["Mid (опционально · --via)"]
    M -- "XHTTP / Hy2 (443)" --> X1["Exit #1 (DE · основной)"]
    E -. "failover leastPing" .-> X2["Exit #2 (NL · резерв)"]
    X1 --> I["Интернет (MAX/RU → BLOCK)"]
    X2 --> I
```

- **`single`** — панель Remnawave + Subscription Page + локальная нода `remnanode` на одном сервере.
- **`panel`** — только панель и страница подписок (без VPN-ноды).
- **`entry`** — входной сервер (например, Yandex Cloud / VK Cloud / Selectel / Cloud.ru / МТС / Timeweb) — принимает клиентов и пересылает трафик на `exit` / `mid`.
- **`mid`** — промежуточный хоп для мульти-хопа `Entry → Mid → Exit`.
- **`exit`** — зарубежный выходной сервер, выпускающий трафик в интернет.

> **Важно про сервисного пользователя:** когда на `exit` (с панелью) выполняется `cascade export-token`, `easy-remna` создаёт в Remnawave **настоящего сервисного пользователя** (`svc_<rand>`, без срока и лимита) через API, а не дописывает «голый» UUID в JSON. Благодаря этому панель **не затрёт** каскадное подключение при синхронизации клиентов!

---

## 3. Сценарий 1 — Классический РФ-мост (`Entry → Exit`)

### Шаг 1. Настройте зарубежный **Exit**-сервер

На зарубежном VPS установите `easy-remna` (роль `single` — если панель на нём, либо `exit` — если панель отдельно):

```bash
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash
```

После установки на **Exit**-сервере выпустите токен сопряжения `er-exit://...`:

```bash
# Вариант A: межнодовый канал по VLESS + XHTTP + TLS (TCP 443) — самый надёжный с TLS fragment
sudo easy-remna cascade export-token xhttp de1

# Вариант B: по Hysteria2 (UDP 443) — минимальный пинг, если канал между РФ и Exit не режет UDP
sudo easy-remna cascade export-token hysteria2 de1

# Вариант C: если на Exit включён CDN packet-up путь — экспортировать именно его
sudo easy-remna cascade export-token xhttp de1 --cdn
```

*(Если на Exit нет локальной панели, скрипт попросит вручную ввести `vlessUuid` или `trojanPassword` сервисного пользователя из вашей панели Remnawave.)*

Скопируйте выданную строку **`er-exit://eyJ2Ijox...`** (храните в секрете — внутри зашиты домен, путь и UUID!).

---

### Шаг 2. Установите входной **Entry**-сервер (в РФ-облаке)

На сервере в РФ запустите мастер:

```bash
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash
```

В мастере выберите:
1. **Роль:** `2` (**`entry`**) *(либо `single`, если хотите, чтобы панель стояла прямо на этом сервере — для безопасности лучше держать панель за рубежом!)*.
2. **Домен:** для входного РФ-моста допустим даже `.ru` / `.рф` домен (ради SNI в белых списках — мастер автоматически разрешит его для роли `entry`).
3. **Обход БС / DPI:** мастер сам определит РФ/облачный ASN и порекомендует **`4` (`ru-bridge`)**:
   - переключит XHTTP в **`mode=packet-up`**;
   - включит **`xPaddingBytes` + `xmux`**;
   - включит **TLS ClientHello `fragment`** на плече `Entry → Exit` *(применяется только к TCP XHTTP, UDP Hysteria2 не ломается!)*;
   - заблокирует облачные metadata IP (`169.254.0.0/16`, `100.64.0.0/10`, `fd00:ec2::254/128`).
4. **Шаг 7 (Каскад):** вставьте токен **`er-exit://...`** прямо в мастере — всё подключится автоматически!

---

### Шаг 3. Или подключите Exit-токен вручную после установки

На **Entry**-сервере:

```bash
# Добавить Exit по токену (можно добавить несколько!)
sudo easy-remna cascade add --token "er-exit://eyJ2Ijox..."

# Проверить список (секреты маскируются!)
sudo easy-remna cascade list

# Сгенерировать, проверить через 'xray run -test' и применить профиль
sudo easy-remna cascade apply

# Проверить сетевую доступность Exit-серверов
sudo easy-remna cascade test
```

> Если на `entry` нет локального API-токена панели, `cascade apply` сохранит готовый проверенный Xray JSON в **`/etc/easy-remna/xray-cascade-profile.json`** — загрузите его в **Remnawave Panel → Config Profiles** и привяжите к вашей `entry`-ноде!

---

### Шаг 4. (Опционально) Ручное добавление без токена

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

## 4. Сценарий 2 — Балансировка и авто-failover (2+ Exit-сервера)

Просто добавьте **два или больше** Exit-узлов на `Entry`:

```bash
sudo easy-remna cascade add --token "er-exit://<TOKEN_DE>" --tag exit-de
sudo easy-remna cascade add --token "er-exit://<TOKEN_NL>" --tag exit-nl
sudo easy-remna cascade add --token "er-exit://<TOKEN_FI>" --tag exit-fi

# Выберите стратегию балансировки
sudo easy-remna cascade strategy leastPing

# Примените и проверьте
sudo easy-remna cascade apply
sudo easy-remna cascade test
```

Доступные стратегии:

| Стратегия | Как работает | Авто-healthcheck (`observatory`) |
|---|---|---|
| **`leastPing`** *(по умолчанию)* | Выбирает Exit с минимальным пингом; при падении автоматически переключается на живой | **Да** (`generate_204` каждые `60s`) |
| **`leastLoad`** | Распределяет по наименьшей задержке и стабильности (лучшие 3 узла) | **Да** |
| **`roundRobin`** | Поочерёдно распределяет новые соединения между всеми Exit | Нет |
| **`random`** | Случайный выбор Exit на каждое соединение | Нет |

Параметры `probe_url` и `probe_interval` при желании можно отредактировать в `/etc/easy-remna/cascade-upstreams.json` (после правки выполните `sudo easy-remna cascade apply`).

---

## 5. Сценарий 3 — Мульти-хоп (`Entry → Mid → Exit`)

Для двойного транзита (например `РФ → Казахстан/Турция → Нидерланды`) используется Xray `sockopt.dialerProxy` через флаг **`--via <tag>`**:

```bash
# 1. На Mid-сервере выпустите токен и добавьте его на Entry как 'mid-kz':
sudo easy-remna cascade add --token "er-exit://<TOKEN_MID>" --tag mid-kz

# 2. На Exit-сервере выпустите токен и добавьте его на Entry ЧЕРЕЗ 'mid-kz':
sudo easy-remna cascade add --token "er-exit://<TOKEN_EXIT>" --tag exit-nl --via mid-kz

# 3. Примените (Entry сам поймёт, что 'mid-kz' — промежуточный хоп, а 'exit-nl' — конечный leaf!)
sudo easy-remna cascade apply
```

> При включённом `WL_FRAGMENT=true` TLS-фрагментация (`FRAGMENT-OUT`) автоматически вешается **только на первый TCP-хоп** (`mid-kz`), не конфликтуя с `--via` на последующих хопах!

---

## 6. Распределённая панель (удалённые ноды `exit` / `entry` / `mid`)

По умолчанию `easy-remna` держит `NODE_PORT` (случайный порт `18000–58999`) **закрытым** в UFW. Чтобы удалённая панель Remnawave смогла управлять нодой:

1. В **Remnawave Panel → Nodes → Add Node** создайте ноду и скопируйте **`SECRET_KEY`**.
2. На удалённой ноде при установке (`wizard` / `install`) введите `SECRET_KEY` и IP сервера панели.
3. Либо откройте `NODE_PORT` **строго с одного IP панели** позже:
   ```bash
   sudo easy-remna firewall allow-panel <IP_ПАНЕЛИ> [NODE_PORT]
   ```
   Правило сохраняется в `/etc/easy-remna/allowed-panel-ips.list` и **переживает** `easy-remna firewall apply` и перезагрузку.

---

## 7. Управление каскадом (шпаргалка команд)

```bash
# На Exit/Mid:
sudo easy-remna cascade export-token xhttp [имя] [--cdn]
sudo easy-remna cascade export-token hysteria2 [имя]

# На Entry:
sudo easy-remna cascade list
sudo easy-remna cascade add --token "er-exit://..." [--tag my-exit] [--via mid-tag]
sudo easy-remna cascade remove <tag>
sudo easy-remna cascade strategy <leastPing|leastLoad|random|roundRobin>
sudo easy-remna cascade apply
sudo easy-remna cascade test

# Дополнительно через интерактивную донастройку (раздел 6):
sudo easy-remna reconfigure
```

---

## 8. Диагностика и частые ошибки

| Проблема | Причина | Решение |
|---|---|---|
| `cascade test` показывает `FAIL` на XHTTP/TCP 443 | ТСПУ режет прямой доступ с РФ-моста к Exit или Exit-порт 443 недоступен | Проверьте `curl -vI https://<exit-domain>/` с `Entry`. Включите `ru-bridge` с `--fragment` (`sudo easy-remna whitelist enable --mode ru-bridge --fragment`). |
| `Entry → Exit` работает, но клиенты не проходят после перезапуска панели | В `exit` прописали ручной UUID, которого нет в пользователях панели | Пересоздайте токен через `cascade export-token` на Exit (создастся сервисный пользователь `svc_*` в `Default-Squad` панели). |
| На `Entry` по Hysteria2 до `Exit` потери / нет ответа | Провайдер режет UDP между РФ и зарубежным ДЦ | Переключите межнодовый канал на **`xhttp`** (TCP 443), а от клиента до `Entry` можете оставить и `Hysteria2`, и `XHTTP`. |
| Профиль каскада сгенерирован, но трафик идёт напрямую с `Entry` | На удалённой `Entry`-ноде без локальной панели JSON не загружен в Config Profiles | Скопируйте `/etc/easy-remna/xray-cascade-profile.json` в **Remnawave Panel → Config Profiles** и назначьте его `Entry`-ноде. |
| На `Exit` в `fail2ban` забанило IP вашего `Entry`-моста | Много ошибочных запросов / старый путь XHTTP | На **Exit** выполните: `sudo easy-remna fail2ban whitelist <IP_ENTRY>`. |
| Нужно включить `Salamander` на Hysteria2 между `Entry` и `Exit` | На канале режут QUIC-заголовки | `easy-remna whitelist enable --mode anti-dpi --salamander` *(ВНИМАНИЕ: скрывает HTTP/3-заглушку для браузеров на UDP 443; TCP HTTPS заглушка остаётся)*. Токен `export-token hysteria2` подхватит пароль автоматически. |
