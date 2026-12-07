**🇷🇺 Русский** · [🇬🇧 English](en/OPERATIONS.md) · [🇮🇷 فارسی](fa/OPERATIONS.md) · [🇨🇳 简体中文](zh-CN/OPERATIONS.md) · [⬅ README](../README.md)

# Эксплуатация, DNS/SSL, безопасность и решение проблем

Справочник по повседневной работе с `easy-remna`: подготовка DNS и Let's Encrypt (включая Cloudflare DNS-01), вход в панель и ротация секретов, фаервол, `fail2ban`, сайты-заглушки, автообновления, правка списков маршрутизации и диагностика неисправностей.

---

## Содержание

1. [Подготовка DNS и SSL (HTTP-01 / Cloudflare DNS-01)](#1-подготовка-dns-и-ssl-http-01--cloudflare-dns-01)
2. [Вход в панель (`cookie-gate`) и ротация секретов](#2-вход-в-панель-cookie-gate-и-ротация-секретов)
3. [Редиректы Nginx](#3-редиректы-nginx)
4. [Фаервол (UFW + `DOCKER-USER`) и смена SSH-порта](#4-фаервол-ufw--docker-user-и-смена-ssh-порта)
5. [Управление `fail2ban` (`404 → 429 → 503`)](#5-управление-fail2ban-404--429--503)
6. [Сайты-заглушки (16 тем + `procedural`)](#6-сайты-заглушки-16-тем--procedural)
7. [Обновления и откат `Xray-core`](#7-обновления-и-откат-xray-core)
8. [Свои домены в маршрутизации (`routing-lists.json`)](#8-свои-домены-в-маршрутизации-routing-listsjson)
9. [Полная диагностика и решение проблем](#9-полная-диагностика-и-решение-проблем)
10. [Удаление `easy-remna`](#10-удаление-easy-remna)

---

## 1. Подготовка DNS и SSL (HTTP-01 / Cloudflare DNS-01)

> **Не используйте `.ru` / `.su` / `.рф` домены** для зарубежного сервера — они попадают в правила `DIRECT` на клиенте и `BLOCK` на сервере *(исключение: входной РФ-мост `--role entry`)*.

### Вариант A — Отдельные случайные поддомены *(рекомендуется)*

По умолчанию мастер создаёт нейтральные поддомены без слов `panel`/`sub`/`vpn` (например, `edge-a7k2m9p4.example.com` и `media-x9q3b1n8.example.com` — безопасно для публичных CT-логов Let's Encrypt).

- **Удобнее всего:** добавьте у DNS-провайдера **2 записи** заранее (прокси/облако **выкл**, «DNS only»):
  ```text
  A   @    ->  <IP_СЕРВЕРА>
  A   *    ->  <IP_СЕРВЕРА>
  ```
- **Либо точечно:** мастер покажет сгенерированные поддомены и подождёт, пока вы добавите для них `A`-записи (с автопроверкой DNS перед запуском Certbot).

### Вариант B — Один домен (`SINGLE_DOMAIN_MODE="true"`)

Нужна всего **одна** запись `A @ -> <IP_СЕРВЕРА>`. Панель прячется за `cookie-gate` на `MAIN_DOMAIN`, а подписки — на случайном 12-символьном пути `https://example.com/<SUB_PREFIX>/<shortUuid>`.

### Вариант C — Cloudflare DNS-01 (`SSL_METHOD="dns-cloudflare"`)

Позволяет выпускать сертификат без открытого HTTP-01:
1. Откройте Cloudflare → **My Profile → API Tokens → Create Token**.
2. Выберите шаблон **Edit zone DNS**:
   - Permissions: `Zone` → `DNS` → `Edit`
   - Zone Resources: `Include` → `Specific zone` → `example.com`
3. Скопируйте токен и вставьте в мастере (`Шаг 3 → 2`). Токен сохранится в `/etc/easy-remna/cloudflare.ini` (`chmod 600`).

### Команды управления SSL

```bash
sudo easy-remna ssl status             # сроки и домены SAN-сертификата (ECDSA P-256)
sudo easy-remna ssl renew --dry-run    # безопасная проверка автопродления
sudo easy-remna ssl issue              # выпустить / расширить SAN-сертификат
```

После каждого продления автоматически срабатывает deploy-hook `/etc/letsencrypt/renewal-hooks/deploy/easy-remna-reload.sh` — он перезагружает **Nginx** (`reload`) и перезапускает **`remnanode`** (чтобы Hysteria2 подхватил новый ключ).

---

## 2. Вход в панель (`cookie-gate`) и ротация секретов

Все доступы лежат в **`/etc/easy-remna/credentials.txt`** (`chmod 600`):

```bash
sudo cat /etc/easy-remna/credentials.txt
```

- При открытии домена панели **без** секретной ссылки Nginx отдаёт обычный **сайт-заглушку** (панель полностью невидима для сканеров).
- Для входа откройте `Ссылка входа` (`https://<panel>/auth/login?<param>=<secret>`) или `Короткий редирект` (`https://<main>/<random>`) — браузер получит `HttpOnly; Secure; SameSite=Lax` cookie на 30 дней.
- Чтобы «спрятать» панель обратно на этом браузере — откройте `Сброс cookie-gate` (`https://<panel>/<logout-random>`).
- API-запросы с заголовком `Authorization: Bearer <REMNA_API_TOKEN>` (боты, скрипты, `migrate`) работают **без** cookie.

### Ротация секретов (если засветили ссылку панели)

```bash
sudo easy-remna rotate-secrets
```

Мгновенно перегенерирует `PANEL_COOKIE_NAME`, `PANEL_SECRET_PARAM`, `PANEL_SECRET_KEY`, `PANEL_REDIRECT_PATH`, `PANEL_LOGOUT_PATH` и `SUB_REDIRECT_PATH`, перезагрузит Nginx и обновит `credentials.txt`. **Действующие подписки клиентов (`SUB_DOMAIN/SUB_PREFIX`) НЕ затрагиваются!**

---

## 3. Редиректы Nginx

Удобно для коротких ссылок на панель, инструкции, Telegram-бота или редиректа старых URL после миграции:

```bash
sudo easy-remna nginx redirect-add /bot https://t.me/my_vpn_bot 302
sudo easy-remna nginx redirect-add /old-sub https://new-sub.example.com/ 301
sudo easy-remna nginx redirect-list
sudo easy-remna nginx redirect-del /bot
sudo easy-remna nginx reload
```

При ошибке синтаксиса `nginx -t` правило откатывается автоматически.

---

## 4. Фаервол (UFW + `DOCKER-USER`) и смена SSH-порта

Публично открыты **строго 4 правила:**
- **`<SSH_PORT>/tcp`** (по умолчанию `22/tcp`)
- **`80/tcp`** (ACME HTTP-01 + 301 → HTTPS)
- **`443/tcp`** (Nginx HTTPS + VLESS XHTTP)
- **`443/udp`** (Hysteria2 + HTTP/3 сайт-заглушка)

Все Docker-порты (`3000`, `3001`, `3010`, `6767`) привязаны к `127.0.0.1`, а systemd-юнит `easy-remna-docker-fw.service` закрывает цепочку `DOCKER-USER`, чтобы Docker не мог обойти UFW.

### Как безопасно сменить SSH-порт

1. Сначала поменяйте `Port` в `/etc/ssh/sshd_config`, временно откройте новый порт (`sudo ufw allow 22222/tcp`) и перезапустите `sshd`.
2. **Проверьте вход по SSH в новом окне терминала**, не закрывая старое!
3. Затем примените фаервол: `easy-remna` сам проверит реальный порт через `sshd -T` и закроет старый `22/tcp`:
   ```bash
   sudo easy-remna firewall apply
   sudo easy-remna firewall status
   ```

### Открыть `NODE_PORT` только для IP удалённой панели

```bash
sudo easy-remna firewall allow-panel 203.0.113.50
```

---

## 5. Управление `fail2ban` (`404 → 429 → 503`)

`easy-remna-drop` блокирует нарушителя одновременно по **TCP и UDP** (защищает и HTTPS/XHTTP, и Hysteria2/QUIC). Баны растут экспоненциально (`×2`, до `14d`).

```bash
# Статус всех 7 джейлов (sshd, 404, 429, 503, chain, probe, recidive)
sudo easy-remna fail2ban status

# Разбанить свой IP
sudo easy-remna fail2ban unban 203.0.113.10

# Добавить свой домашний/офисный IP или IP Entry-моста в белый список навсегда
sudo easy-remna fail2ban whitelist 203.0.113.10

# Изменить пороги 404/429/503 интерактивно
sudo easy-remna reconfigure   # раздел 8
```

> **Забанили сами себя по SSH?** Зайдите через веб-консоль (VNC / Serial) у хостера и выполните:
> `fail2ban-client unban <ВАШ_IP>` и `easy-remna fail2ban whitelist <ВАШ_IP>`.

---

## 6. Сайты-заглушки (16 тем + `procedural`)

Каждый сайт состоит из 6 страниц + `404`/`429`/`503` + `robots.txt`/`sitemap.xml`/`favicon.svg`/`manifest.json`, **0 внешних ссылок/CDN**, и одновременно отдаётся по **HTTPS (TCP 443)** и **HTTP/3 (UDP 443)** без авторизации.

```bash
easy-remna decoy list                       # список 16 готовых тем + procedural
sudo easy-remna decoy switch baltic-bike en # сменить готовую тему (en / ru)
sudo easy-remna decoy switch random ru      # случайная из 16
sudo easy-remna decoy switch procedural en  # уникальный процедурный сайт (бренд, палитра, SVG, тексты)
sudo easy-remna decoy reroll en             # сгенерировать НОВЫЙ уникальный сайт (новый DECOY_SEED)
```

---

## 7. Обновления и откат `Xray-core`

Таймер `easy-remna-autoupdate.timer` ежедневно в `04:15` (+ случайная задержка до 30 мин):
1. Делает быстрый **pre-update дамп БД** (`/var/backups/easy-remna/db-snapshots/`).
2. Обновляет Docker-образы `remnawave/backend`, `remnawave/subscription-page`, `remnawave/node`.
3. Подтягивает последний релиз **`XTLS/Xray-core`** с проверкой **SHA256 (`.dgst`)**; если `remnanode` не стартует — **автоматически откатывает** на предыдущий бинарник и шлёт алерт в Telegram!
4. Обновляет `ru-geoip.dat` / `ru-geosite.dat` (`runetfreedom`).
5. При включённом CDN обновляет доверенные IP-диапазоны активных CDN.

```bash
sudo easy-remna update --run-now     # запустить полный цикл прямо сейчас
sudo easy-remna update --xray-only   # обновить только Xray-core
sudo easy-remna update --geo-only    # обновить только RU geodata
sudo easy-remna update --enable      # включить systemd-таймер
sudo easy-remna update --disable     # выключить systemd-таймер

# Обновить сам скрипт easy-remna из GitHub (без сброса настроек и client-templates!)
curl -fsSL https://raw.githubusercontent.com/vproper/easy-remna/main/install.sh | sudo bash -s -- --update-only
```

---

## 8. Свои домены в маршрутизации (`routing-lists.json`)

Все списки доменов лежат в `/opt/easy-remna/config/routing-lists.json`:
- `max_block.domain_suffix` / `domain_full` / `ip_cidr` — жёсткая блокировка (правило #1 и на сервере, и на клиенте);
- `ru_services.extra_domain_suffix` — дополнительные домены (`BLOCK` на сервере, `DIRECT` на клиенте).

После редактирования примените изменения:

```bash
# 1. Проверьте, что JSON валиден
python3 -m json.tool /opt/easy-remna/config/routing-lists.json >/dev/null

# 2. Перегенерируйте Xray-профиль (с проверкой 'xray run -test') и клиентские шаблоны в панели
sudo easy-remna whitelist apply
# (если на сервере настроен каскад — дополнительно: sudo easy-remna cascade apply)
```

---

## 9. Полная диагностика и решение проблем

### Базовые команды проверки

```bash
sudo easy-remna status               # контейнеры Docker и все systemd-таймеры
sudo easy-remna doctor               # автопроверка Nginx, SSL, HTTPS, HTTP/3, без Reality, MAX #1, портов
sudo nginx -t                        # проверка синтаксиса Nginx
ss -tulnp | grep -E ':(22|80|443) '  # кто слушает публичные порты
docker ps -a                         # статус контейнеров
docker logs --tail 50 remnawave      # логи панели
docker logs --tail 50 remnanode      # логи Xray-core ноды
tail -n 50 /var/log/easy-remna.log   # лог установщика
```

### Частые проблемы

| Симптом | Причина | Решение |
|---|---|---|
| Certbot не выпускает сертификат (`Connection refused` / `NXDOMAIN`) | `A`-запись ещё не обновилась, включено «оранжевое облако» Cloudflare или порт `80` занят Apache/Caddy | Проверьте `dig +short example.com`. Отключите прокси Cloudflare на время HTTP-01 (или выберите `dns-cloudflare`). Освободите порт `80`: `ss -tlnp \| grep :80`. |
| Панель открывает сайт-заглушку вместо логина | Нет `cookie-gate` cookie в браузере | Откройте полную ссылку входа из `sudo cat /etc/easy-remna/credentials.txt` (с `?k...=...`). |
| Ошибка `502 Bad Gateway` на домене панели | Контейнер `remnawave` ещё запускается или упала БД | Подождите 30 сек и проверьте `docker ps` и `docker logs --tail 50 remnawave`. |
| `remnanode` не стартует / статус `Restarting` | Ошибка `SECRET_KEY`, нет `/etc/letsencrypt/live/<domain>/` или занят UDP `443` | Проверьте `docker logs --tail 50 remnanode`. Убедитесь, что `ss -ulnp \| grep :443` не занят Nginx (если Hy2 включён, UDP 443 должен слушать `xray`). |
| HTTP/3 не отвечает, хотя HTTPS работает | Включён `WL_HY2_SALAMANDER=true` или провайдер режет UDP 443 | Проверьте `sudo easy-remna whitelist status`. Чтобы вернуть HTTP/3-заглушку: `--no-salamander`. |
| Страница подписок открывается без стилей / с ошибкой | Несоответствие `SUB_PREFIX` в Nginx и `remnawave-subscription-page` | Перепримените: `sudo easy-remna reconfigure` → раздел `1` (или `sudo easy-remna nginx reload`). |
| После ручного `docker compose up` в логах пустой `xhttp.sock` | Исчез `/dev/shm/remnawave` после правки | Выполните `sudo systemd-tmpfiles --create /etc/tmpfiles.d/easy-remna.conf && sudo docker restart remnanode`. |
| Нужен обход БС через CDN / перенос клиентов | — | См. [`docs/CDN-SETUP.md`](CDN-SETUP.md) и [`docs/MIGRATION.md`](MIGRATION.md). |

---

## 10. Удаление `easy-remna`

```bash
sudo easy-remna uninstall
```

Скрипт спросит подтверждение и предложит сделать финальный бэкап перед удалением. Контейнеры, конфиги Nginx, `fail2ban` и таймеры `easy-remna` удаляются; **сертификаты в `/etc/letsencrypt` и бэкапы в `/var/backups/easy-remna` сохраняются**.
