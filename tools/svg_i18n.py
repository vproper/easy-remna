#!/usr/bin/env python3
"""
tools/svg_i18n.py — translation tables & font-stack localization for README SVG diagrams.

Supported output languages:
  - en    -> docs/images/en/*.svg
  - fa    -> docs/images/fa/*.svg      (Persian / فارسی)
  - zh-CN -> docs/images/zh-CN/*.svg   (Simplified Chinese / 简体中文)
"""

from __future__ import annotations

import html
import re
from typing import Dict

CYRILLIC_RE = re.compile(r"[\u0400-\u04FF]")
PERSIAN_RE = re.compile(r"[\u0600-\u06FF]")
# Leading terminal/list markers stay anchored on the left when wrapping Persian text in RLI/PDI.
_RTL_PREFIX_RE = re.compile(r"^((?:✓|★|✅|•|→|\+|#\d+)\s+)(.*)$")

FONT_REPLACEMENTS: Dict[str, Dict[str, str]] = {
    "en": {},
    "fa": {
        'font-family="system-ui,-apple-system,Segoe UI,Roboto,sans-serif"':
            'font-family="Vazirmatn,Tahoma,\'Noto Sans Arabic\',system-ui,-apple-system,sans-serif"',
        'font-family="system-ui,-apple-system,sans-serif"':
            'font-family="Vazirmatn,Tahoma,\'Noto Sans Arabic\',system-ui,-apple-system,sans-serif"',
        'font-family="system-ui,sans-serif"':
            'font-family="Vazirmatn,Tahoma,\'Noto Sans Arabic\',system-ui,sans-serif"',
        'font-family="ui-monospace,SFMono-Regular,Menlo,monospace"':
            'font-family="ui-monospace,SFMono-Regular,Menlo,Vazirmatn,Tahoma,\'Noto Sans Arabic\',monospace"',
        'font-family="ui-monospace,monospace"':
            'font-family="ui-monospace,Vazirmatn,Tahoma,\'Noto Sans Arabic\',monospace"',
    },
    "zh-CN": {
        'font-family="system-ui,-apple-system,Segoe UI,Roboto,sans-serif"':
            'font-family="\'PingFang SC\',\'Noto Sans CJK SC\',\'Microsoft YaHei\',system-ui,-apple-system,sans-serif"',
        'font-family="system-ui,-apple-system,sans-serif"':
            'font-family="\'PingFang SC\',\'Noto Sans CJK SC\',\'Microsoft YaHei\',system-ui,-apple-system,sans-serif"',
        'font-family="system-ui,sans-serif"':
            'font-family="\'PingFang SC\',\'Noto Sans CJK SC\',\'Microsoft YaHei\',system-ui,sans-serif"',
        'font-family="ui-monospace,SFMono-Regular,Menlo,monospace"':
            'font-family="ui-monospace,SFMono-Regular,Menlo,\'PingFang SC\',\'Noto Sans CJK SC\',\'Microsoft YaHei\',monospace"',
        'font-family="ui-monospace,monospace"':
            'font-family="ui-monospace,\'PingFang SC\',\'Noto Sans CJK SC\',\'Microsoft YaHei\',monospace"',
    },
}

# Exact replacements per language (applied longest-key-first so substrings never collide).
# Keep strings compact to prevent text overflow inside fixed SVG <rect> boxes!
TRANSLATIONS: Dict[str, Dict[str, str]] = {
    "en": {
        # mascot.svg
        "Страж порта 443": "Port 443 Guardian",

        # banner.svg
        "Автоустановщик и менеджер Remnawave v3+ · Запуск в 1 клик":
            "Remnawave v3+ Auto-Installer & CLI Manager · 1-Click Setup",
        "★ Готово за 2 мин 12 сек!":
            "★ Done in 2m 12s!",

        # architecture.svg
        "Архитектура разделения порта 443 (TCP + UDP) и каскада":
            "Port 443 (TCP + UDP) Split & Cascade Architecture",
        "Наружу открыты ТОЛЬКО 22/TCP (SSH), 80/TCP (ACME → 301), 443/TCP и 443/UDP · DOCKER-USER закрыт · Без Reality":
            "Public ports ONLY: 22/TCP (SSH), 80/TCP (ACME → 301), 443/TCP & 443/UDP · DOCKER-USER guarded · No Reality",
        "Браузеры / DPI": "Browsers / DPI",
        "VPN-клиенты": "VPN Clients",
        "• /  → Сайт-заглушка (no auth)": "• /  → Decoy site (no auth)",
        "• Авторизован → Прокси Xray": "• Auth OK → Xray Proxy",
        "• Браузер/DPI → HTTP/3 masq": "• Browser/DPI → HTTP/3 masq",
        "16 Сайтов-заглушек": "16 Decoy Websites",
        "6 стр. + 404/429/503 · 0 CDN": "6 pages + 404/429/503 · 0 CDN",
        "Только 127.0.0.1 (закрыто UFW)": "127.0.0.1 only (UFW blocked)",
        "BLOCK: MAX + РФ + Metadata": "BLOCK: MAX + RU + Metadata",
        "Автообновление + SHA256 откат": "Auto-update + SHA256 rollback",
        "HTTP/3 masquerade → тот же Decoy": "HTTP/3 masquerade → same Decoy",
        "Выход / Каскад": "Egress / Cascade",
        "Single: DIRECT → Интернет": "Single: DIRECT → Internet",
        "Интернет": "Internet",

        # routing.svg
        "Маршрутизация трафика: Клиент vs Сервер":
            "Traffic Routing Matrix: Client vs Server",
        "Единый источник правил: config/routing-lists.json · Шаблоны: Xray JSON, Sing-box 1.12+, Mihomo YAML, Happ deep-link":
            "Single source of truth: config/routing-lists.json · Templates: Xray JSON, Sing-box 1.12+, Mihomo YAML, Happ deep-link",
        "На клиенте (подписка)": "Client-side (subscription)",
        "#3  РФ (.ru/.рф, geosite-ru, geoip:ru)": "#3  RU (.ru/.su/IDN, geosite-ru, geoip:ru)",
        "DIRECT (минуя VPN)": "DIRECT (bypass VPN)",
        "#4  Весь остальной трафик": "#4  All other traffic",
        "На сервере (Xray-core / Remnanode)": "Server-side (Xray-core / Remnanode)",
        "#3  РФ (домены + ru-geosite + geoip:ru)": "#3  RU (domains + ru-geosite + geoip:ru)",
        "#4  Мировой трафик": "#4  Global traffic",

        # fail2ban-flow.svg
        "Прогрессивная защита от перебора: 404 → 429 → 503 → Recidive (TCP + UDP)":
            "Progressive Brute-Force Defense: 404 → 429 → 503 → Recidive (TCP + UDP)",
        "Перебор страниц / путей": "Page / path probing",
        "15 хитов / 1 мин": "15 hits / 1 min",
        "Бан: 15 мин (×2)": "Ban: 15 min (×2)",
        "+ эскалация 404 → 503": "+ 404 → 503 escalation",
        "Срабатывание limit_req": "limit_req triggered",
        "8 хитов / 1 мин": "8 hits / 1 min",
        "Бан: 1 час (×2)": "Ban: 1 hour (×2)",
        "+ chain 404+429+503 (2ч)": "+ chain 404+429+503 (2h)",
        "Флуд 404 / limit_conn": "404 flood / limit_conn",
        "5 хитов / 2 мин": "5 hits / 2 min",
        "Бан: 6 часов (×2)": "Ban: 6 hours (×2)",
        "Сканеры .env/.git → 24ч": "Scanners .env/.git → 24h",
        "Повторные баны в логе": "Repeat bans in log",
        "3 бана за 24 часа": "3 bans in 24 hours",
        "Бан: 7 ДНЕЙ (DROP)": "Ban: 7 DAYS (DROP)",
        "Блокирует TCP + UDP 443": "Blocks TCP + UDP 443",

        # decoys-gallery.svg
        "Галерея 16 многостраничных сайтов-заглушек (EN / RU · 0 внешних CDN)":
            "Gallery of 16 Multi-Page Decoy Websites (EN / RU · 0 external CDNs)",
        "Каждый вариант: 6 страниц + privacy + 404/429/503 + sitemap.xml + интерактивные фильтры / калькуляторы / FAQ / расписание":
            "Each theme: 6 pages + privacy + 404/429/503 + sitemap.xml + interactive filters / calculators / FAQ / schedule",

        # wizard-preview.svg
        "Интерактивный режим: первичная установка (wizard) и донастройка (reconfigure)":
            "Interactive Mode: Initial Setup (wizard) & Reconfiguration (reconfigure)",
        "Одна команда sudo easy-remna — на чистом сервере запускает мастер, на установленном открывает донастройку с diff":
            "One command sudo easy-remna — runs wizard on clean VPS, or opens reconfigure with diff on existing installs",
        "Чистый VPS — sudo ./easy-remna.sh (wizard)":
            "Clean VPS — sudo easy-remna (wizard)",
        "[Шаг 1] Роль: 1) single · 2) entry · 3) exit":
            "[Step 1] Role: 1) single · 2) entry · 3) exit",
        "[Шаг 2] Домен: mybrand.com → поддомены рандомизированы":
            "[Step 2] Domain: mybrand.com → random subdomains",
        "[Шаг 8] Заглушка: p (procedural, seed=a7f3c91b2e04)":
            "[Step 8] Decoy: p (procedural, seed=a7f3c91b2e04)",
        "Всё собрано! Можно откинуться на спинку кресла...":
            "All set! Sit back and relax — configuring...",
        "✓ doctor: 12/12 проверок пройдено":
            "✓ doctor: 12/12 checks passed",
        "✅ ВСЁ ГОТОВО за 2 мин 14 сек! → credentials.txt":
            "✅ ALL DONE in 2m 14s! → credentials.txt",
        "Установленный VPS — sudo easy-remna (reconfigure)":
            "Installed VPS — sudo easy-remna (reconfigure)",
        "Что донастроить? (напр. 3 5 7): ":
            "Sections to reconfigure (e.g. 3 5 7): ",
        "=== ИЗМЕНЕНИЯ ДЛЯ ПРИМЕНЕНИЯ (DIFF) ===":
            "=== CHANGES TO APPLY (DIFF) ===",
        "• Ротация cookie-gate и редиректов (подписки OK)":
            "• Rotate cookie-gate & redirects (subs untouched)",
        "Обновятся ТОЛЬКО: Real-IP · Decoy · Nginx · f2b · Xray":
            "Updates ONLY: Real-IP · Decoy · Nginx · f2b · Xray",
        "(БД PostgreSQL, клиенты и SSL не затрагиваются)":
            "(PostgreSQL DB, users & SSL are untouched)",
        "✅ Донастройка завершена за 9 сек!":
            "✅ Reconfiguration complete in 9s!",

        # procedural-showcase.svg
        "Процедурная генерация заглушек: 4 разных seed → 4 уникальных сайта":
            "Procedural Decoy Generator: 4 Seeds → 4 Unique Websites",
        "Уникальные бренд, отрасль, город, команда, HSL-палитра (светлая/тёмная), SVG-композиция и расположение блоков":
            "Unique brand, industry, city, team, light/dark HSL palette, geometric SVG artwork, and layout flip",

        # cascade-whitelist.svg
        "Топологии каскадов и обхода «белых списков» (строго без Reality)":
            "Cascade & Whitelist Bypass Topologies (strictly NO Reality)",
        "Все межнодовые соединения идут по TCP 443 (XHTTP+TLS) или UDP 443 (Hysteria2) с авто-созданием сервисного пользователя":
            "All inter-node links use TCP 443 (XHTTP+TLS) or UDP 443 (Hysteria2) with auto-created service user",
        "A · RU-мост (wl mode: ru-bridge) — для жёстких L3/L4 IP-белых списков":
            "A · RU Bridge (wl mode: ru-bridge) — for strict L3/L4 IP whitelists",
        "Клиент (РФ)": "Client (RU)",
        "Entry в РФ-облаке (packet-up + frag)": "Entry in RU cloud (packet-up + frag)",
        "Exit за рубежом (XHTTP / Hy2)": "Foreign Exit (XHTTP / Hy2)",
        "B · Один зарубежный VPS за белым CDN (wl mode: cdn / single-cdn) — БЕЗ второго РФ-сервера · XHTTP packet-up · TTL=0":
            "B · Single foreign VPS behind CDN (mode: cdn / single-cdn) — NO 2nd RU VPS · XHTTP packet-up · TTL=0",
        "Клиент (+xmux)": "Client (+xmux)",
        "C · Мульти-хоп и авто-failover (easy-remna cascade strategy leastPing / leastLoad)":
            "C · Multi-hop & Auto-Failover (easy-remna cascade strategy leastPing / leastLoad)",

        # backup-migrate.svg
        "Перенос клиентов, зашифрованные бэкапы и автообновление с откатом":
            "Client Migration, Encrypted Backups & Auto-Update with Rollback",
        "Миграция клиентов (easy-remna migrate)":
            "Client Migration (easy-remna migrate)",
        "Сохраняет UUID / shortUuid / лимиты":
            "Preserves UUID / shortUuid / limits",
        "Автоматизация (systemd timers)":
            "Automation (systemd timers)",
        "03:30 · Бэкапы (pg_dump + .env + SSL + Nginx + users.json)":
            "03:30 · Backups (pg_dump + .env + SSL + Nginx + users.json)",
        "→ AES-256-CBC (опц.) → Ротация N дн. → Telegram / S3 rclone":
            "→ AES-256-CBC (opt.) → N-day retention → Telegram / S3 rclone",
        "04:15 · Автообновление (Pre-backup → Docker + Xray-core + RU geo)":
            "04:15 · Auto-update (Pre-backup → Docker + Xray-core + RU geo)",
        "→ Проверка SHA256 (.dgst) + healthcheck → Автооткат при сбое":
            "→ SHA256 (.dgst) verify + healthcheck → Auto-rollback on error",
    },

    "fa": {
        # mascot.svg
        "Страж порта 443": "نگهبان پورت 443",

        # banner.svg
        "Автоустановщик и менеджер Remnawave v3+ · Запуск в 1 клик":
            "نصب‌کننده خودکار و مدیر CLI برای \u2066Remnawave v3+\u2069 · نصب با ۱ کلیک",
        "No Reality": "بدون Reality",
        "16 HTTP/3 Decoys": "۱۶ سایت پوششی \u2066HTTP/3\u2069",
        "Cascade / Bridge": "کاسکید / پل",
        "Whitelist / Anti-DPI": "عبور از لیست سفید",
        "MAX Block + RU": "مسدودسازی \u2066MAX + RU\u2069",
        "Auto-Randomize": "تصادفی‌سازی خودکار",
        "✓ UFW: 22, 80, 443 only": "✓ \u2066UFW: 22, 80, 443\u2069 (فقط)",
        "★ Готово за 2 мин 12 сек!": "★ آماده در ۲ دقیقه و ۱۲ ثانیه!",

        # architecture.svg
        "Архитектура разделения порта 443 (TCP + UDP) и каскада":
            "معماری تفکیک پورت 443 \u2066(TCP + UDP)\u2069 و کاسکید",
        "Наружу открыты ТОЛЬКО 22/TCP (SSH), 80/TCP (ACME → 301), 443/TCP и 443/UDP · DOCKER-USER закрыт · Без Reality":
            "پورت‌های باز: فقط \u206622/TCP\u2069، \u206680/TCP\u2069، \u2066443/TCP\u2069 و \u2066443/UDP\u2069 · حفاظت \u2066DOCKER-USER\u2069 · بدون Reality",
        "Браузеры / DPI": "مرورگرها / DPI",
        "VPN-клиенты": "کلاینت‌های VPN",
        "(80, 443 only)": "(فقط \u206680, 443\u2069)",
        "• /  → Сайт-заглушка (no auth)": "• \u2066/\u2069 ← سایت پوششی (بدون رمز)",
        "• Авторизован → Прокси Xray": "• احراز هویت ← پروکسی Xray",
        "• Браузер/DPI → HTTP/3 masq": "• مرورگر/DPI ← پوشش \u2066HTTP/3\u2069",
        "16 Сайтов-заглушек": "۱۶ سایت پوششی",
        "6 стр. + 404/429/503 · 0 CDN": "۶ صفحه + \u2066404/429/503\u2069 · بدون CDN",
        "Только 127.0.0.1 (закрыто UFW)": "فقط \u2066127.0.0.1\u2069 (بسته در UFW)",
        "BLOCK: MAX + РФ + Metadata": "BLOCK: MAX + RU + Metadata",
        "Автообновление + SHA256 откат": "به‌روزرسانی + بازگشت SHA256",
        "HTTP/3 masquerade → тот же Decoy": "پوشش \u2066HTTP/3\u2069 ← همان سایت پوششی",
        "Выход / Каскад": "خروجی / کاسکید",
        "Single: DIRECT → Интернет": "تک‌سرور: DIRECT ← اینترنت",
        "Интернет": "اینترنت",

        # routing.svg
        "Маршрутизация трафика: Клиент vs Сервер":
            "مسیریابی ترافیک: کلاینت در برابر سرور",
        "Единый источник правил: config/routing-lists.json · Шаблоны: Xray JSON, Sing-box 1.12+, Mihomo YAML, Happ deep-link":
            "منبع واحد: \u2066config/routing-lists.json\u2069 · قالب‌ها: \u2066Xray JSON, Sing-box 1.12+, Mihomo YAML, Happ\u2069",
        "На клиенте (подписка)": "سمت کلاینت (لینک اشتراک)",
        "#3  РФ (.ru/.рф, geosite-ru, geoip:ru)": "#3  RU (.ru/.su/IDN, geosite-ru, geoip:ru)",
        "DIRECT (минуя VPN)": "DIRECT (بدون VPN)",
        "#4  Весь остальной трафик": "#4  سایر ترافیک‌ها",
        "На сервере (Xray-core / Remnanode)": "سمت سرور \u2066(Xray-core / Remnanode)\u2069",
        "#3  РФ (домены + ru-geosite + geoip:ru)": "#3  RU (دامنه‌ها + ru-geosite + geoip:ru)",
        "#4  Мировой трафик": "#4  ترافیک جهانی",

        # fail2ban-flow.svg
        "Прогрессивная защита от перебора: 404 → 429 → 503 → Recidive (TCP + UDP)":
            "محافظت پلکانی fail2ban: \u2066404 → 429 → 503 → Recidive (TCP + UDP)\u2069",
        "Перебор страниц / путей": "جستجوی مسیرها و صفحات",
        "15 хитов / 1 мин": "۱۵ درخواست / ۱ دقیقه",
        "Бан: 15 мин (×2)": "مسدود: ۱۵ دقیقه \u2066(×2)\u2069",
        "+ эскалация 404 → 503": "+ تشدید \u2066404 → 503\u2069",
        "Срабатывание limit_req": "فعال شدن limit_req",
        "8 хитов / 1 мин": "۸ درخواست / ۱ دقیقه",
        "Бан: 1 час (×2)": "مسدود: ۱ ساعت \u2066(×2)\u2069",
        "+ chain 404+429+503 (2ч)": "+ زنجیره \u2066404+429+503\u2069 (۲ ساعت)",
        "Флуд 404 / limit_conn": "حمله \u2066404 / limit_conn\u2069",
        "5 хитов / 2 мин": "۵ درخواست / ۲ دقیقه",
        "Бан: 6 часов (×2)": "مسدود: ۶ ساعت \u2066(×2)\u2069",
        "Сканеры .env/.git → 24ч": "اسکنرهای \u2066.env/.git\u2069 ← ۲۴ ساعت",
        "Повторные баны в логе": "مسدودیت‌های تکراری",
        "3 бана за 24 часа": "۳ بار در ۲۴ ساعت",
        "Бан: 7 ДНЕЙ (DROP)": "مسدود: ۷ روز \u2066(DROP)\u2069",
        "Блокирует TCP + UDP 443": "مسدودسازی \u2066TCP + UDP 443\u2069",

        # decoys-gallery.svg
        "Галерея 16 многостраничных сайтов-заглушек (EN / RU · 0 внешних CDN)":
            "گالری ۱۶ سایت پوششی چندصفحه‌ای (\u2066EN / RU\u2069 · بدون CDN خارجی)",
        "Каждый вариант: 6 страниц + privacy + 404/429/503 + sitemap.xml + интерактивные фильтры / калькуляторы / FAQ / расписание":
            "هر قالب: ۶ صفحه + حریم خصوصی + \u2066404/429/503\u2069 + \u2066sitemap.xml\u2069 + فیلتر / ماشین‌حساب / FAQ / برنامه زمانی",
        "6 pages + 404/429/503": "۶ صفحه + \u2066404/429/503\u2069",

        # wizard-preview.svg
        "Интерактивный режим: первичная установка (wizard) и донастройка (reconfigure)":
            "حالت تعاملی: نصب اولیه (wizard) و بازپیکربندی (reconfigure)",
        "Одна команда sudo easy-remna — на чистом сервере запускает мастер, на установленном открывает донастройку с diff":
            "یک دستور \u2066sudo easy-remna\u2069 — روی سرور خام ویزارد و روی سرور نصب‌شده بازپیکربندی با diff باز می‌شود",
        "Чистый VPS — sudo ./easy-remna.sh (wizard)":
            "سرور خام — \u2066sudo easy-remna (wizard)\u2069",
        "[Шаг 1] Роль: 1) single · 2) entry · 3) exit":
            "[مرحله ۱] نقش: \u20661) single · 2) entry · 3) exit\u2069",
        "[Шаг 2] Домен: mybrand.com → поддомены рандомизированы":
            "[مرحله ۲] دامنه: \u2066mybrand.com\u2069 ← زیردامنه‌های تصادفی",
        "[Шаг 8] Заглушка: p (procedural, seed=a7f3c91b2e04)":
            "[مرحله ۸] پوشش: \u2066p (procedural, seed=a7f3c91b2e04)\u2069",
        "Всё собрано! Можно откинуться на спинку кресла...":
            "همه‌چیز آماده است! در حال پیکربندی خودکار...",
        "✓ doctor: 12/12 проверок пройдено":
            "✓ \u2066doctor: 12/12\u2069 بررسی موفق",
        "✅ ВСЁ ГОТОВО за 2 мин 14 сек! → credentials.txt":
            "✅ آماده در ۲ دقیقه و ۱۴ ثانیه! ← \u2066credentials.txt\u2069",
        "Установленный VPS — sudo easy-remna (reconfigure)":
            "سرور نصب‌شده — \u2066sudo easy-remna (reconfigure)\u2069",
        "Что донастроить? (напр. 3 5 7): ":
            "بخش‌های ویرایش (مثلاً \u20663 5 7\u2069): ",
        "=== ИЗМЕНЕНИЯ ДЛЯ ПРИМЕНЕНИЯ (DIFF) ===":
            "=== تغییرات جهت اعمال (DIFF) ===",
        "• Ротация cookie-gate и редиректов (подписки OK)":
            "• چرخش \u2066cookie-gate\u2069 و ریدایرکت‌ها (اشتراک‌ها سالم)",
        "Обновятся ТОЛЬКО: Real-IP · Decoy · Nginx · f2b · Xray":
            "به‌روزرسانی فقط: \u2066Real-IP · Decoy · Nginx · f2b · Xray\u2069",
        "(БД PostgreSQL, клиенты и SSL не затрагиваются)":
            "(دیتابیس PostgreSQL، کاربران و SSL دست‌نخورده)",
        "✅ Донастройка завершена за 9 сек!":
            "✅ بازپیکربندی در ۹ ثانیه انجام شد!",

        # procedural-showcase.svg
        "Процедурная генерация заглушек: 4 разных seed → 4 уникальных сайта":
            "تولید رویه‌ای سایت پوششی: ۴ seed مختلف ← ۴ سایت یکتا",
        "Уникальные бренд, отрасль, город, команда, HSL-палитра (светлая/тёмная), SVG-композиция и расположение блоков":
            "برند، حوزه، شهر، تیم، پالت رنگ HSL (روشن/تیره)، گرافیک SVG و چیدمان یکتا برای هر سرور",

        # cascade-whitelist.svg
        "Топологии каскадов и обхода «белых списков» (строго без Reality)":
            "توپولوژی‌های کاسکید و عبور از لیست سفید (کاملاً بدون Reality)",
        "Все межнодовые соединения идут по TCP 443 (XHTTP+TLS) или UDP 443 (Hysteria2) с авто-созданием сервисного пользователя":
            "تمام اتصال‌های بین‌سروری روی \u2066TCP 443 (XHTTP+TLS)\u2069 یا \u2066UDP 443 (Hysteria2)\u2069 با کاربر سرویسی خودکار",
        "A · RU-мост (wl mode: ru-bridge) — для жёстких L3/L4 IP-белых списков":
            "A · پل ورودی \u2066(mode: ru-bridge)\u2069 — برای لیست‌های سفید سخت‌گیرانه \u2066L3/L4\u2069",
        "Клиент (РФ)": "کلاینت",
        "Entry в РФ-облаке (packet-up + frag)": "سرور Entry ابری \u2066(packet-up + frag)\u2069",
        "Exit за рубежом (XHTTP / Hy2)": "سرور Exit خارجی \u2066(XHTTP / Hy2)\u2069",
        "B · Один зарубежный VPS за белым CDN (wl mode: cdn / single-cdn) — БЕЗ второго РФ-сервера · XHTTP packet-up · TTL=0":
            "B · تک‌سرور خارجی پشت CDN \u2066(mode: cdn / single-cdn)\u2069 — بدون سرور دوم · \u2066XHTTP packet-up · TTL=0\u2069",
        "Клиент (+xmux)": "کلاینت \u2066(+xmux)\u2069",
        "C · Мульти-хоп и авто-failover (easy-remna cascade strategy leastPing / leastLoad)":
            "C · چندمرحله‌ای و Failover خودکار \u2066(strategy leastPing / leastLoad)\u2069",

        # backup-migrate.svg
        "Перенос клиентов, зашифрованные бэкапы и автообновление с откатом":
            "انتقال کاربران، بکاپ رمزنگاری‌شده و به‌روزرسانی خودکار با بازگشت",
        "Миграция клиентов (easy-remna migrate)":
            "انتقال کاربران \u2066(easy-remna migrate)\u2069",
        "Сохраняет UUID / shortUuid / лимиты":
            "حفظ \u2066UUID / shortUuid\u2069 و محدودیت‌ها",
        "Автоматизация (systemd timers)":
            "اتوماسیون \u2066(systemd timers)\u2069",
        "03:30 · Бэкапы (pg_dump + .env + SSL + Nginx + users.json)":
            "\u206603:30\u2069 · بکاپ \u2066(pg_dump + .env + SSL + Nginx + users.json)\u2069",
        "→ AES-256-CBC (опц.) → Ротация N дн. → Telegram / S3 rclone":
            "→ \u2066AES-256-CBC\u2069 (اختیاری) ← نگهداری N روز ← \u2066Telegram / S3\u2069",
        "04:15 · Автообновление (Pre-backup → Docker + Xray-core + RU geo)":
            "\u206604:15\u2069 · آپدیت خودکار (بکاپ ← \u2066Docker + Xray-core + geodata\u2069)",
        "→ Проверка SHA256 (.dgst) + healthcheck → Автооткат при сбое":
            "→ بررسی \u2066SHA256 (.dgst)\u2069 + تست سلامت ← بازگشت خودکار",
    },

    "zh-CN": {
        # mascot.svg
        "Страж порта 443": "443 端口守护猫",

        # banner.svg
        "Автоустановщик и менеджер Remnawave v3+ · Запуск в 1 клик":
            "Remnawave v3+ 一键自动安装与 CLI 管理工具",
        "No Reality": "无 Reality",
        "16 HTTP/3 Decoys": "16 套 HTTP/3 伪装站",
        "Cascade / Bridge": "级联 / 中转桥",
        "Whitelist / Anti-DPI": "白名单 / 抗 DPI",
        "MAX Block + RU": "屏蔽 MAX + RU 分流",
        "Auto-Randomize": "全参数随机化",
        "✓ UFW: 22, 80, 443 only": "✓ UFW: 仅开放 22, 80, 443",
        "★ Готово за 2 мин 12 сек!": "★ 2 分 12 秒部署完成！",

        # architecture.svg
        "Архитектура разделения порта 443 (TCP + UDP) и каскада":
            "443 端口（TCP + UDP）分流与级联架构",
        "Наружу открыты ТОЛЬКО 22/TCP (SSH), 80/TCP (ACME → 301), 443/TCP и 443/UDP · DOCKER-USER закрыт · Без Reality":
            "仅对外开放 22/TCP (SSH)、80/TCP (ACME → 301)、443/TCP 与 443/UDP · 锁定 DOCKER-USER · 禁用 Reality",
        "Браузеры / DPI": "浏览器 / DPI",
        "VPN-клиенты": "VPN 客户端",
        "(80, 443 only)": "(仅 80 / 443)",
        "• /  → Сайт-заглушка (no auth)": "• /  → 伪装站点 (免鉴权)",
        "• Авторизован → Прокси Xray": "• 已鉴权 → Xray 代理",
        "• Браузер/DPI → HTTP/3 masq": "• 浏览器/DPI → HTTP/3 伪装",
        "16 Сайтов-заглушек": "16 套多页伪装站",
        "6 стр. + 404/429/503 · 0 CDN": "6 页面 + 404/429/503 · 零外链",
        "Только 127.0.0.1 (закрыто UFW)": "仅监听 127.0.0.1 (UFW 拦截)",
        "BLOCK: MAX + РФ + Metadata": "拦截: MAX + RU + 云元数据",
        "Автообновление + SHA256 откат": "自动更新 + SHA256 失败回滚",
        "HTTP/3 masquerade → тот же Decoy": "HTTP/3 回落 → 同一伪装站",
        "Выход / Каскад": "出口 / 级联",
        "Single: DIRECT → Интернет": "单机: DIRECT → 互联网",
        "Интернет": "互联网",

        # routing.svg
        "Маршрутизация трафика: Клиент vs Сервер":
            "流量路由矩阵：客户端 vs 服务端",
        "Единый источник правил: config/routing-lists.json · Шаблоны: Xray JSON, Sing-box 1.12+, Mihomo YAML, Happ deep-link":
            "统一规则源: config/routing-lists.json · 模板: Xray JSON、Sing-box 1.12+、Mihomo YAML、Happ",
        "На клиенте (подписка)": "客户端（订阅规则）",
        "#3  РФ (.ru/.рф, geosite-ru, geoip:ru)": "#3  RU (.ru/.su/IDN, geosite-ru, geoip:ru)",
        "DIRECT (минуя VPN)": "DIRECT (直连)",
        "#4  Весь остальной трафик": "#4  其余全部流量",
        "На сервере (Xray-core / Remnanode)": "服务端（Xray-core / Remnanode）",
        "#3  РФ (домены + ru-geosite + geoip:ru)": "#3  RU (域名 + ru-geosite + geoip:ru)",
        "#4  Мировой трафик": "#4  国际流量",

        # fail2ban-flow.svg
        "Прогрессивная защита от перебора: 404 → 429 → 503 → Recidive (TCP + UDP)":
            "渐进式防扫描封禁：404 → 429 → 503 → Recidive（TCP + UDP）",
        "Перебор страниц / путей": "目录 / 页面爆破",
        "15 хитов / 1 мин": "15 次 / 1 分钟",
        "Бан: 15 мин (×2)": "封禁：15 分钟 (×2)",
        "+ эскалация 404 → 503": "+ 404 → 503 升级",
        "Срабатывание limit_req": "触发 limit_req 限流",
        "8 хитов / 1 мин": "8 次 / 1 分钟",
        "Бан: 1 час (×2)": "封禁：1 小时 (×2)",
        "+ chain 404+429+503 (2ч)": "+ 组合波次封禁 (2 小时)",
        "Флуд 404 / limit_conn": "404 洪水 / limit_conn",
        "5 хитов / 2 мин": "5 次 / 2 分钟",
        "Бан: 6 часов (×2)": "封禁：6 小时 (×2)",
        "Сканеры .env/.git → 24ч": "扫描 .env/.git → 24 小时",
        "Повторные баны в логе": "日志中重复触发封禁",
        "3 бана за 24 часа": "24 小时内 3 次封禁",
        "Бан: 7 ДНЕЙ (DROP)": "封禁：7 天 (DROP)",
        "Блокирует TCP + UDP 443": "同时拦截 TCP + UDP 443",

        # decoys-gallery.svg
        "Галерея 16 многостраничных сайтов-заглушек (EN / RU · 0 внешних CDN)":
            "16 套多页伪装网站预览（EN / RU · 零外部 CDN）",
        "Каждый вариант: 6 страниц + privacy + 404/429/503 + sitemap.xml + интерактивные фильтры / калькуляторы / FAQ / расписание":
            "每套包含：6 页面 + 隐私页 + 404/429/503 + sitemap.xml + 交互筛选 / 计算器 / FAQ / 日程表",
        "6 pages + 404/429/503": "6 页面 + 404/429/503",

        # wizard-preview.svg
        "Интерактивный режим: первичная установка (wizard) и донастройка (reconfigure)":
            "交互模式：首次安装向导 (wizard) 与增量修改 (reconfigure)",
        "Одна команда sudo easy-remna — на чистом сервере запускает мастер, на установленном открывает донастройку с diff":
            "单条命令 sudo easy-remna — 全新 VPS 启动向导，已安装环境自动进入带 diff 的重配模式",
        "Чистый VPS — sudo ./easy-remna.sh (wizard)":
            "全新 VPS — sudo easy-remna (wizard)",
        "[Шаг 1] Роль: 1) single · 2) entry · 3) exit":
            "[步骤 1] 角色: 1) single · 2) entry · 3) exit",
        "[Шаг 2] Домен: mybrand.com → поддомены рандомизированы":
            "[步骤 2] 域名: mybrand.com → 自动生成随机子域",
        "[Шаг 8] Заглушка: p (procedural, seed=a7f3c91b2e04)":
            "[步骤 8] 伪装站: p (procedural, seed=a7f3c91b2e04)",
        "Всё собрано! Можно откинуться на спинку кресла...":
            "参数已就绪，开始全自动无人值守部署...",
        "✓ doctor: 12/12 проверок пройдено":
            "✓ doctor: 12/12 项自检通过",
        "✅ ВСЁ ГОТОВО за 2 мин 14 сек! → credentials.txt":
            "✅ 2 分 14 秒全部完成！→ credentials.txt",
        "Установленный VPS — sudo easy-remna (reconfigure)":
            "已安装 VPS — sudo easy-remna (reconfigure)",
        "Что донастроить? (напр. 3 5 7): ":
            "选择要修改的模块 (如 3 5 7): ",
        "=== ИЗМЕНЕНИЯ ДЛЯ ПРИМЕНЕНИЯ (DIFF) ===":
            "=== 待应用变更预览 (DIFF) ===",
        "• Ротация cookie-gate и редиректов (подписки OK)":
            "• 轮换 cookie-gate 与短链 (不影响订阅)",
        "Обновятся ТОЛЬКО: Real-IP · Decoy · Nginx · f2b · Xray":
            "仅更新: Real-IP · Decoy · Nginx · f2b · Xray",
        "(БД PostgreSQL, клиенты и SSL не затрагиваются)":
            "(PostgreSQL 数据库、用户与 SSL 保持不变)",
        "✅ Донастройка завершена за 9 сек!":
            "✅ 增量重配完成（耗时 9 秒）！",

        # procedural-showcase.svg
        "Процедурная генерация заглушек: 4 разных seed → 4 уникальных сайта":
            "程序化伪装站生成：4 个不同 seed → 4 个独一无二的网站",
        "Уникальные бренд, отрасль, город, команда, HSL-палитра (светлая/тёмная), SVG-композиция и расположение блоков":
            "每台服务器生成专属品牌、行业、城市、团队、明暗 HSL 配色、几何 SVG 图形与镜像布局",

        # cascade-whitelist.svg
        "Топологии каскадов и обхода «белых списков» (строго без Reality)":
            "级联中转与白名单绕过拓扑（严格禁用 Reality）",
        "Все межнодовые соединения идут по TCP 443 (XHTTP+TLS) или UDP 443 (Hysteria2) с авто-созданием сервисного пользователя":
            "所有节点间链路均走 TCP 443 (XHTTP+TLS) 或 UDP 443 (Hysteria2)，并自动创建专用中继账号",
        "A · RU-мост (wl mode: ru-bridge) — для жёстких L3/L4 IP-белых списков":
            "A · 入口桥接 (mode: ru-bridge) — 适用于严格 L3/L4 IP 白名单",
        "Клиент (РФ)": "客户端",
        "Entry в РФ-облаке (packet-up + frag)": "云端 Entry 入口 (packet-up + frag)",
        "Exit за рубежом (XHTTP / Hy2)": "海外 Exit 出口 (XHTTP / Hy2)",
        "B · Один зарубежный VPS за белым CDN (wl mode: cdn / single-cdn) — БЕЗ второго РФ-сервера · XHTTP packet-up · TTL=0":
            "B · 单台海外 VPS + 白名单 CDN (mode: cdn / single-cdn) — 无需中转机 · XHTTP packet-up · TTL=0",
        "Клиент (+xmux)": "客户端 (+xmux)",
        "C · Мульти-хоп и авто-failover (easy-remna cascade strategy leastPing / leastLoad)":
            "C · 多跳级联与自动故障转移 (strategy leastPing / leastLoad)",

        # backup-migrate.svg
        "Перенос клиентов, зашифрованные бэкапы и автообновление с откатом":
            "用户迁移、加密备份与带回滚的自动更新",
        "Миграция клиентов (easy-remna migrate)":
            "用户迁移 (easy-remna migrate)",
        "Сохраняет UUID / shortUuid / лимиты":
            "保留 UUID / shortUuid / 流量与到期",
        "Автоматизация (systemd timers)":
            "定时自动化 (systemd timers)",
        "03:30 · Бэкапы (pg_dump + .env + SSL + Nginx + users.json)":
            "03:30 · 全量备份 (pg_dump + .env + SSL + Nginx + users.json)",
        "→ AES-256-CBC (опц.) → Ротация N дн. → Telegram / S3 rclone":
            "→ AES-256-CBC (可选) → 保留 N 天 → Telegram / S3 rclone",
        "04:15 · Автообновление (Pre-backup → Docker + Xray-core + RU geo)":
            "04:15 · 自动更新 (预备份 → Docker + Xray-core + geodata)",
        "→ Проверка SHA256 (.dgst) + healthcheck → Автооткат при сбое":
            "→ SHA256 (.dgst) 校验 + 健康检查 → 失败自动回滚",
    },
}


def _wrap_rtl_isolate(text: str) -> str:
    """Wraps Persian/mixed RTL strings in Unicode RLI..PDI (U+2067..U+2069)
    so embedded Latin runs and parentheses order naturally without shifting
    SVG text-anchor coordinates off-canvas."""
    if not PERSIAN_RE.search(text):
        return text
    trail = text[len(text.rstrip(" ")) :]
    core = text.rstrip(" ")
    m = _RTL_PREFIX_RE.match(core)
    if m:
        prefix, body = m.group(1), m.group(2)
        return f"{prefix}\u2067{body}\u2069{trail}"
    return f"\u2067{core}\u2069{trail}"


def localize_svg(svg_text: str, lang: str, filename: str = "") -> str:
    """Applies font fallbacks and XML-safe text translations for a target language."""
    if lang not in TRANSLATIONS:
        raise ValueError(f"Unsupported SVG language: {lang}")

    out = svg_text
    for old_font, new_font in FONT_REPLACEMENTS.get(lang, {}).items():
        out = out.replace(old_font, new_font)

    table = TRANSLATIONS[lang]
    # Longest keys first to avoid partial substring replacement
    for src in sorted(table.keys(), key=len, reverse=True):
        dst = table[src]
        if lang == "fa":
            dst = _wrap_rtl_isolate(dst)
        src_esc = html.escape(src, quote=False)
        dst_esc = html.escape(dst, quote=False)
        out = out.replace(src_esc, dst_esc)

    if CYRILLIC_RE.search(out):
        sample = sorted(set(re.findall(r"[^\n<>]*[\u0400-\u04FF][^\n<>]*", out)))[:5]
        raise ValueError(f"Untranslated Cyrillic remaining in {lang}/{filename}: {sample}")

    return out
