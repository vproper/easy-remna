#!/usr/bin/env python3
"""
tools/generate_decoys.py — генератор 8 полноценных многостраничных сайтов-заглушек
                           без внешних зависимостей (0 сторонних CDN/шрифтов/трекеров).

Каждый сайт включает:
  - 6 взаимосвязанных страниц (index, catalog/projects, services/guide, journal/schedule, about, contact)
  - privacy.html + стилизованные 404.html, 429.html, 503.html (для схемы fail2ban)
  - assets/style.css, assets/app.js, favicon.svg, robots.txt, sitemap.xml, manifest.json
  - Поддержка языков: en (по умолчанию) и ru
  - Уникальные SVG-иллюстрации, цветовые палитры, типографика и интерактивные виджеты
"""

from __future__ import annotations

import argparse
import datetime as dt
import html
import json
from pathlib import Path
from typing import Any, Dict, List


THEMES: Dict[str, Dict[str, Any]] = {
    "nordic-arch": {
        "brand": "Nordic Frame",
        "city": {"en": "Copenhagen, Denmark", "ru": "Копенгаген / Таллин"},
        "address": "Bredgade 45, 1260 København K",
        "phone": "+45 33 14 28 90",
        "email_prefix": "studio",
        "summary": {
            "en": "Minimalist architectural studio (timber & passive housing)",
            "ru": "Минималистичное архитектурное бюро (деревянное и пассивное жильё)",
        },
        "palette": {
            "bg": "#f6f5f1",
            "surface": "#ffffff",
            "surface_alt": "#eceae2",
            "ink": "#181917",
            "muted": "#5d605a",
            "accent": "#2f4f46",
            "accent_ink": "#ffffff",
            "border": "#dcd9cf",
            "font_head": "'Iowan Old Style', 'Palatino Linotype', Georgia, serif",
            "font_body": "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif",
            "radius": "4px",
        },
        "hero_style": "arch",
        "widget": "filter",
        "pages": [
            ("index", "Home", "Главная"),
            ("projects", "Projects", "Проекты"),
            ("services", "Practice", "Услуги"),
            ("journal", "Journal", "Журнал"),
            ("about", "Studio", "Бюро"),
            ("contact", "Contact", "Контакты"),
        ],
        "copy": {
            "en": {
                "eyebrow": "Architecture & Spatial Planning · Est. 2016",
                "h1": "Quiet timber buildings shaped for northern light.",
                "lead": "We design residential houses, public pavilions, and adaptive reuse interiors using cross-laminated timber, lime plaster, and passive solar principles.",
                "cta1": "Explore projects",
                "cta2": "Start a conversation",
                "stats": [("42", "Completed works"), ("14", "Timber patents & details"), ("88%", "Lower embodied carbon"), ("6", "Nordic design awards")],
                "categories": ["All", "Residential", "Public", "Interior"],
                "items": [
                    ("Fjord Pavilion", "Public", "2025 · Aarhus", "A cantilevered larch shelter along the coastal promenade with natural rainwater collection and acoustic cedar baffles."),
                    ("Villa Lyngby", "Residential", "2025 · Lyngby", "210 m² single-storey family residence framed around a birch courtyard, heated exclusively by geothermal loop."),
                    ("Bredgade Reading Room", "Interior", "2024 · Copenhagen", "Adaptive reuse of a 1920s print workshop into a calm daylight library with modular ash shelving."),
                    ("Solvang Boathouse", "Public", "2024 · Roskilde", "Community rowing club built on helical steel piles with untreated Douglas fir siding."),
                    ("Klint Cliff House", "Residential", "2024 · Bornholm", "Low-slung granite and pine retreat tucked beneath coastal winds with triple-glazed south apertures."),
                    ("Atelier Nørrebro", "Interior", "2023 · Copenhagen", "Minimal ceramics workshop combining limewashed concrete floors with north-facing sawtooth skylights."),
                ],
                "services": [
                    ("01", "Feasibility & Site Study", "Topographic survey analysis, solar path modeling, zoning review, and preliminary lifecycle budgeting before drawing the first wall."),
                    ("02", "Architectural Design", "Full RIBA-equivalent phases from concept massing and physical scale models to tender documentation and timber joinery drawings."),
                    ("03", "Passive Retrofit", "Energy upgrades for historic masonry and mid-century structures focusing on breathable wood-fiber insulation and airtightness."),
                    ("04", "Interior Architecture", "Bespoke millwork, acoustic ceilings, natural stone detailing, and daylight calibration built to age gracefully over decades."),
                ],
                "articles": [
                    ("2026-10-14", "Why we specify untreated heartwood larch for coastal facades", "Examining eight years of weathering data across four exposed sites in Jutland and Bornholm."),
                    ("2026-08-29", "Daylight factors in deep urban courtyard conversions", "Simple geometric adjustments to window reveals can lift winter illuminance by over 35%."),
                    ("2026-06-11", "Circular fasteners: building CLT floors meant to be disassembled", "Replacing structural adhesives with reversible beech dowels and indexed steel plates."),
                ],
                "about_text": "Nordic Frame is an independent practice of eleven architects, structural researchers, and model makers based in central Copenhagen. Every commission starts with walking the site across seasons, listening to microclimate patterns, and selecting regional materials within a 400 km radius.",
                "team": [("Mikkel Lindholm", "Founding Partner, Lead Architect"), ("Astrid Nørgaard", "Partner, Timber Engineering"), ("Henrik Dalgaard", "Head of Interiors"), ("Freja Møller", "Sustainability Analyst")],
            },
            "ru": {
                "eyebrow": "Архитектура и среда · Осн. 2016",
                "h1": "Спокойная деревянная архитектура для северного света.",
                "lead": "Проектируем частные дома, общественные павильоны и интерьеры с применением CLT-панелей, известковой штукатурки и принципов пассивного энергосбережения.",
                "cta1": "Смотреть проекты",
                "cta2": "Обсудить задачу",
                "stats": [("42", "Реализованных объекта"), ("14", "Типовых узлов CLT"), ("88%", "Ниже углеродный след"), ("6", "Отраслевых премий")],
                "categories": ["Все", "Жильё", "Общественные", "Интерьер"],
                "items": [
                    ("Павильон у фьорда", "Общественные", "2025 · Орхус", "Консольный навес из лиственницы вдоль набережной с естественным водоотводом и акустическими ламелями."),
                    ("Вилла Люнгбю", "Жильё", "2025 · Люнгбю", "Одноэтажный дом 210 м² вокруг внутреннего дворика с берёзами и геотермальным отоплением."),
                    ("Читальный зал Бредгаде", "Интерьер", "2024 · Копенгаген", "Реконструкция типографии 1920-х годов в светлую библиотеку с модульными стеллажами из ясеня."),
                    ("Эллинг Сольванг", "Общественные", "2024 · Роскилле", "Гребной клуб на винтовых сваях с фасадом из необработанной пихты Дугласа."),
                    ("Дом на скале Клинт", "Жильё", "2024 · Борнхольм", "Приземистый дом из гранита и сосны, защищённый от морского ветра, с южным остеклением."),
                    ("Ателье Нёрребро", "Интерьер", "2023 · Копенгаген", "Керамическая мастерская с известково-бетонным полом и северными зенитными фонарями."),
                ],
                "services": [
                    ("01", "Анализ участка", "Инсоляция, роза ветров, градостроительные ограничения и оценка бюджета жизненного цикла здания."),
                    ("02", "Архитектурный проект", "Полный цикл от объёмной концепции и физических макетов до рабочей документации и узлов CLT."),
                    ("03", "Бережная реновация", "Энергоэффективное обновление исторических зданий с паропроницаемым древесно-волокнистым утеплением."),
                    ("04", "Интерьерная архитектура", "Авторская столярка, акустика, натуральный камень и тонкая настройка дневного освещения."),
                ],
                "articles": [
                    ("2026-10-14", "Необработанная лиственница на прибрежных фасадах", "Итоги восьмилетних наблюдений за естественным старением древесины на четырёх объектах."),
                    ("2026-08-29", "Естественный свет в глубоких городских дворах", "Как геометрия откосов повышает зимнюю освещённость помещений более чем на 35%."),
                    ("2026-06-11", "Разборные перекрытия CLT без клея", "Переход на буковые нагели и индексируемые стальные пластины для повторного использования."),
                ],
                "about_text": "Nordic Frame — независимое бюро из одиннадцати архитекторов, инженеров по деревянным конструкциям и макетчиков. Каждый проект начинается с изучения микроклимата участка и подбора локальных материалов.",
                "team": [("Миккель Линдхольм", "Партнёр, главный архитектор"), ("Астрид Нёргор", "Партнёр, конструкции CLT"), ("Хенрик Дальгор", "Руководитель интерьеров"), ("Фрейя Мёллер", "Инженер энергоэффективности")],
            },
        },
    },
    "alpine-roast": {
        "brand": "Alpine Roast",
        "city": {"en": "Zurich, Switzerland", "ru": "Цюрих, Швейцария"},
        "address": "Limmatstrasse 118, 8005 Zürich",
        "phone": "+41 44 580 19 42",
        "email_prefix": "roastery",
        "summary": {
            "en": "Specialty coffee roastery & brew guide with ratio calculator",
            "ru": "Обжарочная спешелти-кофе и гид с калькулятором заваривания",
        },
        "palette": {
            "bg": "#faf6f0",
            "surface": "#ffffff",
            "surface_alt": "#f1e8dc",
            "ink": "#241914",
            "muted": "#6e5a4f",
            "accent": "#8c4a27",
            "accent_ink": "#ffffff",
            "border": "#e3d5c5",
            "font_head": "Georgia, 'Times New Roman', serif",
            "font_body": "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif",
            "radius": "10px",
        },
        "hero_style": "coffee",
        "widget": "coffee_calc",
        "pages": [
            ("index", "Home", "Главная"),
            ("projects", "Coffees", "Сорта"),
            ("services", "Brew Guide", "Заваривание"),
            ("journal", "Roast Log", "Журнал"),
            ("about", "Roastery", "О нас"),
            ("contact", "Contact", "Контакты"),
        ],
        "copy": {
            "en": {
                "eyebrow": "Small-Batch Specialty Roastery · Zurich",
                "h1": "High-altitude lots roasted lightly every Tuesday.",
                "lead": "Direct-trade washed and honey-processed arabica roasted on an electric fluid-bed roaster for clean sweetness, bright florals, and crisp terroir clarity.",
                "cta1": "Current harvest",
                "cta2": "Wholesale inquiry",
                "stats": [("1,950m", "Avg. farm altitude"), ("86.8", "Mean SCA cup score"), ("100%", "Electric hydro-powered"), ("48h", "Dispatch after roast")],
                "categories": ["All", "Filter", "Espresso", "Decaf"],
                "items": [
                    ("Ethiopia Worka Sakaro", "Filter", "Washed · 2,080m · 250g", "Jasmine blossom, white peach, and bergamot tea finish. Ideal for V60 and Kalita Wave."),
                    ("Colombia Huila El Mirador", "Filter", "Pink Bourbon · 1,890m · 250g", "Red currant, blood orange zest, and raw cane sugar with silky medium body."),
                    ("Guatemala Huehuetenango", "Espresso", "Washed · 1,750m · 500g", "Roasted hazelnut, dark cocoa nib, and baked plum. Balanced in flat whites and straight shots."),
                    ("Kenya Nyeri Karatina", "Filter", "SL28/SL34 · 1,920m · 250g", "Vibrant blackcurrant, rhubarb acidity, and crisp grapefruit aromatics."),
                    ("Brazil Mantiqueira Blend", "Espresso", "Pulped Natural · 1,380m · 1kg", "Milk chocolate, toasted almond, and caramel sweetness crafted for daily espresso bars."),
                    ("Colombia Sugar Cane Decaf", "Decaf", "EA Process · 1,720m · 250g", "Naturally decaffeinated with fermented molasses; notes of pear, nougat, and brown spice."),
                ],
                "services": [
                    ("V60", "Pour-Over Filter", "15 g coffee · 250 ml water at 93 °C · Medium-fine grind · Total draw-down 2:45 with three gentle circular pours."),
                    ("AP", "AeroPress Inverted", "16 g coffee · 220 ml water at 91 °C · 90 s steep · Press slowly for 30 s to emphasize juicy sweetness."),
                    ("ESP", "Modern Espresso", "18.5 g dose · 40 g yield · 93.5 °C · 9 bar · Target 28–31 s with a soft 5 s pre-infusion."),
                    ("CB", "Slow Cold Brew", "65 g coarse grind · 750 ml filtered cold water · Steep 14 hours at 6 °C · Paper-filter for clean clarity."),
                ],
                "articles": [
                    ("2026-11-02", "Water alkalinity: why soft Alpine water lifts floral coffees", "Balancing magnesium hardness and bicarbonate buffer for consistent extraction at home."),
                    ("2026-09-18", "Field notes from Huila: harvesting Pink Bourbon in late rain", "Sorting cherry ripeness by Brix readings at Finca El Mirador."),
                    ("2026-07-09", "Switching our 15 kg roaster to renewable hydro electricity", "Cleaner heat transfer, zero exhaust residue, and tighter repeatability across profiles."),
                ],
                "about_text": "Founded beside the Limmat river in 2019, Alpine Roast works directly with twelve smallholder cooperatives in East Africa and the Andes. We publish full farmgate pricing and roast curves with every seasonal release.",
                "team": [("Lukas Keller", "Head Roaster"), ("Elena Rossi", "Green Coffee Buyer"), ("Jonas Meier", "Quality & Cupping Lead"), ("Nadia Brunner", "Barista Trainer")],
            },
            "ru": {
                "eyebrow": "Микрообжарочная спешелти-кофе · Цюрих",
                "h1": "Высокогорные лоты светлой обжарки каждый вторник.",
                "lead": "Мытая и хани-арабика прямых поставок на электрическом ростере для чистой сладости, цветочного аромата и прозрачного терруара.",
                "cta1": "Свежий урожай",
                "cta2": "Оптовым партнёрам",
                "stats": [("1 950м", "Средняя высота ферм"), ("86.8", "Средний балл SCA"), ("100%", "ГЭС-электричество"), ("48ч", "Отправка после обжарки")],
                "categories": ["Все", "Фильтр", "Эспрессо", "Декаф"],
                "items": [
                    ("Эфиопия Ворка Сакаро", "Фильтр", "Мытая · 2 080м · 250г", "Цветы жасмина, белый персик и послевкусие чая с бергамотом. Идеален для V60 и Kalita."),
                    ("Колумбия Уила Эль Мирадор", "Фильтр", "Розовый бурбон · 1 890м · 250г", "Красная смородина, цедра красного апельсина и тростниковый сахар."),
                    ("Гватемала Уэуэтенанго", "Эспрессо", "Мытая · 1 750м · 500г", "Жареный фундук, какао-крупка и печёная слива. Хорош в эспрессо и с молоком."),
                    ("Кения Ньери Каратина", "Фильтр", "SL28/SL34 · 1 920м · 250г", "Яркая чёрная смородина, ревень и свежая грейпфрутовая кислотность."),
                    ("Бразилия Мантикейра", "Эспрессо", "Пульп-натурал · 1 380м · 1кг", "Молочный шоколад, миндаль и карамельная сладость на каждый день."),
                    ("Колумбия Декаф EA", "Декаф", "Тростниковый · 1 720м · 250г", "Бережная декофеинизация этилацетатом из тростника: груша, нуга и специи."),
                ],
                "services": [
                    ("V60", "Воронка V60", "15 г кофе · 250 мл воды 93 °C · Средне-мелкий помол · Время 2:45, три плавных вливания."),
                    ("AP", "Аэропресс", "16 г кофе · 220 мл воды 91 °C · Настаивание 90 с · Медленный продавливание 30 с."),
                    ("ESP", "Эспрессо", "18.5 г закладка · 40 г выход · 93.5 °C · 9 бар · Экстракция 28–31 с."),
                    ("CB", "Колд-брю", "65 г крупного помола · 750 мл холодной воды · 14 часов при 6 °C · Фильтрация через бумагу."),
                ],
                "articles": [
                    ("2026-11-02", "Щёлочность воды: как мягкая вода раскрывает цветочные лоты", "Баланс магния и бикарбонатов для стабильной домашней чашки."),
                    ("2026-09-18", "Заметки из Уилы: сбор розового бурбона в сезон дождей", "Сортировка спелых ягод по шкале Брикс на ферме Эль Мирадор."),
                    ("2026-07-09", "Переход ростера 15 кг на электричество", "Точный контроль конвекции и повторяемость профилей без дымного привкуса."),
                ],
                "about_text": "Alpine Roast основана в 2019 году и работает напрямую с двенадцатью фермерскими кооперативами Восточной Африки и Анд. Мы публикуем закупочные цены и профили обжарки каждого сезонного лота.",
                "team": [("Лукас Келлер", "Главный обжарщик"), ("Елена Росси", "Закупщик зелёного зерна"), ("Йонас Майер", "Контроль качества"), ("Надя Бруннер", "Тренер-бариста")],
            },
        },
    },
    "veloce-studio": {
        "brand": "Veloce Studio",
        "city": {"en": "Amsterdam, Netherlands", "ru": "Амстердам, Нидерланды"},
        "address": "Prinsengracht 263, 1016 GV Amsterdam",
        "phone": "+31 20 794 03 18",
        "email_prefix": "hello",
        "summary": {
            "en": "Dark-themed independent branding, UI & motion studio",
            "ru": "Тёмная независимая студия брендинга, интерфейсов и моушн-дизайна",
        },
        "palette": {
            "bg": "#0f1115",
            "surface": "#171a21",
            "surface_alt": "#1f242e",
            "ink": "#f1f3f7",
            "muted": "#9aa3b2",
            "accent": "#6366f1",
            "accent_ink": "#ffffff",
            "border": "#2a303d",
            "font_head": "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif",
            "font_body": "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif",
            "radius": "12px",
        },
        "hero_style": "grid",
        "widget": "filter",
        "pages": [
            ("index", "Home", "Главная"),
            ("projects", "Work", "Кейсы"),
            ("services", "Capabilities", "Услуги"),
            ("journal", "Notes", "Заметки"),
            ("about", "Studio", "О студии"),
            ("contact", "Contact", "Контакты"),
        ],
        "copy": {
            "en": {
                "eyebrow": "Independent Design & Systems · Amsterdam",
                "h1": "Sharp digital identities built to ship fast.",
                "lead": "We partner with product teams across Europe to craft coherent design systems, typography-led websites, and tactile motion graphics.",
                "cta1": "Selected work",
                "cta2": "Book a sprint",
                "stats": [("60+", "Launches shipped"), ("4 wks", "Avg. identity sprint"), ("12", "Design systems"), ("9", "Senior specialists")],
                "categories": ["All", "Identity", "Product", "Motion"],
                "items": [
                    ("Krono Audio", "Identity", "2026 · Berlin", "Complete visual language, hardware packaging, and custom display numerals for modular synthesizers."),
                    ("Verge Ledger", "Product", "2026 · London", "Multi-currency treasury dashboard and 140-component Figma + React design system."),
                    ("Pulse Transit", "Motion", "2025 · Rotterdam", "Real-time station wayfinding animations and crisp low-contrast night-mode signage."),
                    ("Forma Optics", "Identity", "2025 · Milan", "Editorial e-commerce refresh, art direction, and tactile lookbook system."),
                    ("Strata Maps", "Product", "2025 · Zurich", "Vector cartography palette engineered for high legibility on outdoor OLED screens."),
                    ("Mono Festival", "Motion", "2024 · Amsterdam", "Generative kinetic poster suite and stage visuals for a three-day sound symposium."),
                ],
                "services": [
                    ("01", "Brand Systems", "Positioning workshops, wordmarks, color architecture, grid rules, and practical usage guides built for in-house teams."),
                    ("02", "Product Design", "End-to-end UX flows, interactive prototyping, accessibility audits (WCAG AA), and component token pipelines."),
                    ("03", "Motion Direction", "UI micro-interactions, launch films, and SVG/CSS transitions that clarify state without hurting battery life."),
                    ("04", "Design Engineering", "Clean semantic HTML/CSS, zero-bloat landing pages, and performance tuning hitting 99+ Lighthouse scores."),
                ],
                "articles": [
                    ("2026-10-28", "Tokenizing dark surfaces without muddy greys", "Why slight cool chroma shifts preserve depth better than pure neutral steps."),
                    ("2026-09-04", "Optical sizing matters more than ever on compact displays", "Practical guidelines for pairing variable display headlines with dense data tables."),
                    ("2026-07-19", "Designing calm error states users actually read", "Turning rate-limit and offline screens into transparent moments of trust."),
                ],
                "about_text": "Veloce is a nine-person design practice on the Prinsengracht. No account layers or bloated decks — you collaborate directly with the designers and engineers building your product.",
                "team": [("Bram van Dijk", "Creative Director"), ("Sanne de Vries", "Head of Product"), ("Matteo Conti", "Motion Lead"), ("Lotte Bakker", "Design Engineer")],
            },
            "ru": {
                "eyebrow": "Дизайн и цифровые системы · Амстердам",
                "h1": "Чёткая айдентика и интерфейсы без лишнего шума.",
                "lead": "Помогаем продуктовым командам выстраивать дизайн-системы, типографические сайты и осмысленную анимацию.",
                "cta1": "Избранные кейсы",
                "cta2": "Забронировать спринт",
                "stats": [("60+", "Запущенных проектов"), ("4 нед", "Средний спринт"), ("12", "Дизайн-систем"), ("9", "Старших специалистов")],
                "categories": ["Все", "Айдентика", "Продукт", "Моушн"],
                "items": [
                    ("Krono Audio", "Айдентика", "2026 · Берлин", "Фирменный стиль, упаковка и набор цифр для линейки модульных синтезаторов."),
                    ("Verge Ledger", "Продукт", "2026 · Лондон", "Казначейская панель и дизайн-система из 140 компонентов."),
                    ("Pulse Transit", "Моушн", "2025 · Роттердам", "Анимация табло навигации и ночные сценарии отображения."),
                    ("Forma Optics", "Айдентика", "2025 · Милан", "Обновление онлайн-витрины, арт-дирекшн и система каталогов."),
                    ("Strata Maps", "Продукт", "2025 · Цюрих", "Цветовая палитра векторных карт для читаемости на ярком солнце."),
                    ("Mono Festival", "Моушн", "2024 · Амстердам", "Генеративная графика афиш и сценические визуалы для музыкального симпозиума."),
                ],
                "services": [
                    ("01", "Бренд-системы", "Позиционирование, логотипы, цветовая архитектура, сетки и понятные гайдлайны для команды."),
                    ("02", "Продуктовый дизайн", "Сценарии, прототипы, доступность WCAG AA и токенизированные библиотеки компонентов."),
                    ("03", "Моушн-дирекшн", "Микровзаимодействия интерфейсов, промо-ролики и лёгкие SVG/CSS-переходы."),
                    ("04", "Дизайн-инжиниринг", "Семантическая вёрстка, быстрые сайты без лишних зависимостей и оптимизация скорости."),
                ],
                "articles": [
                    ("2026-10-28", "Токены тёмных интерфейсов без «грязного» серого", "Как лёгкий холодный оттенок сохраняет читаемую глубину слоёв."),
                    ("2026-09-04", "Оптические начертания на компактных экранах", "Подбор шрифтовых пар для плотных таблиц и аналитических дашбордов."),
                    ("2026-07-19", "Спокойные экраны ошибок, которые реально читают", "Как проектировать понятные страницы 404, 429 и 503."),
                ],
                "about_text": "Veloce — компактная студия из девяти дизайнеров и фронтенд-инженеров. Без посредников: вы работаете напрямую с авторами результата.",
                "team": [("Брам ван Дейк", "Креативный директор"), ("Санне де Врис", "Руководитель продукта"), ("Маттео Конти", "Лид моушн-дизайна"), ("Лотте Баккер", "Дизайн-инженер")],
            },
        },
    },
    "helios-solar": {
        "brand": "Helios Grid",
        "city": {"en": "Munich, Germany", "ru": "Мюнхен, Германия"},
        "address": "Leopoldstrasse 74, 80802 München",
        "phone": "+49 89 4120 7730",
        "email_prefix": "engineering",
        "summary": {
            "en": "Solar microgrid engineering with interactive kWh calculator",
            "ru": "Инжиниринг солнечных микросетей с калькулятором выработки кВт·ч",
        },
        "palette": {
            "bg": "#f2f7f4",
            "surface": "#ffffff",
            "surface_alt": "#e3eee7",
            "ink": "#13211a",
            "muted": "#4b6156",
            "accent": "#15803d",
            "accent_ink": "#ffffff",
            "border": "#cde0d4",
            "font_head": "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif",
            "font_body": "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif",
            "radius": "8px",
        },
        "hero_style": "solar",
        "widget": "solar_calc",
        "pages": [
            ("index", "Home", "Главная"),
            ("projects", "Installations", "Объекты"),
            ("services", "Solutions", "Решения"),
            ("journal", "Reports", "Отчёты"),
            ("about", "Company", "О компании"),
            ("contact", "Contact", "Контакты"),
        ],
        "copy": {
            "en": {
                "eyebrow": "Commercial PV & Storage Engineering · Bavaria",
                "h1": "Predictable clean energy for roofs and microgrids.",
                "lead": "We engineer, simulate, and commission bifacial rooftop arrays, LFP battery storage, and dynamic load controllers for warehouses, campuses, and homes.",
                "cta1": "View installations",
                "cta2": "Request audit",
                "stats": [("38 MW", "Commissioned PV"), ("19 MWh", "Battery storage"), ("99.4%", "Inverter uptime"), ("24/7", "Telemetry monitoring")],
                "categories": ["All", "Commercial", "Storage", "Residential"],
                "items": [
                    ("Augsburg Logistics Hub", "Commercial", "1.4 MWp · 2026", "East-west ballasted bifacial rooftop array covering 72% of daytime cold-storage load."),
                    ("Isar Campus Microgrid", "Storage", "620 kWp / 1.2 MWh · 2025", "Peak-shaving LFP container paired with EV fleet smart chargers across four buildings."),
                    ("Rosenheim Timber Mill", "Commercial", "880 kWp · 2025", "High-snow-load mounting geometry generating 940 MWh annually for kiln operations."),
                    ("Starnberg Passive Villa", "Residential", "22 kWp / 30 kWh · 2025", "Flush dark-glass tiles with hybrid inverter and seamless backup transfer under 15 ms."),
                    ("Nuremberg Dairy Plant", "Storage", "950 kWh · 2024", "Modular indoor battery racks cutting grid demand surcharges by 41%."),
                    ("Garmisch Alpine Lodge", "Residential", "18 kWp / 40 kWh · 2024", "Steep-pitch winter-optimized panels shedding snow naturally during January peaks."),
                ],
                "services": [
                    ("01", "Yield & Shade Audit", "3D LiDAR roof scanning, PVsyst hourly simulations, and conservative 25-year financial payback forecasts."),
                    ("02", "Bifacial PV Engineering", "Structural wind/snow load certification, string sizing, surge protection, and low-loss DC cabling."),
                    ("03", "LFP Energy Storage", "Safe lithium iron phosphate racks designed for peak shaving, arbitrage, and islanded backup."),
                    ("04", "O&M Telemetry", "String-level IV-curve diagnostics, thermal drone inspections, and preventive inverter servicing."),
                ],
                "articles": [
                    ("2026-11-05", "East-west vs. south tilt on flat European roofs", "Why lower-tilt east-west rows yield up to 24% higher self-consumption without clipping."),
                    ("2026-08-14", "Sizing LFP storage for negative midday spot prices", "Data from six Bavarian warehouses across spring and summer 2026."),
                    ("2026-05-22", "Snow-shedding albedo gains on bifacial alpine arrays", "Measured winter rear-side irradiance improvements above 18%."),
                ],
                "about_text": "Helios Grid unites electrical engineers, certified roof structuralists, and grid-code specialists in Munich. We operate strictly vendor-neutral, selecting components based on verified field longevity.",
                "team": [("Dr. Stefan Weber", "Managing Director"), ("Katrin Bauer", "Lead Grid Engineer"), ("Markus Hofmann", "Storage Systems"), ("Julia Richter", "Project Operations")],
            },
            "ru": {
                "eyebrow": "Солнечная энергетика и накопители · Бавария",
                "h1": "Предсказуемая чистая энергия для зданий и микросетей.",
                "lead": "Проектируем и вводим в эксплуатацию двусторонние солнечные станции, накопители LFP и системы управления нагрузкой.",
                "cta1": "Наши объекты",
                "cta2": "Заказать аудит",
                "stats": [("38 МВт", "Установленная мощность"), ("19 МВт·ч", "Ёмкость накопителей"), ("99.4%", "Доступность инверторов"), ("24/7", "Мониторинг")],
                "categories": ["Все", "Коммерческие", "Накопители", "Частные"],
                "items": [
                    ("Логистический центр Аугсбург", "Коммерческие", "1.4 МВт · 2026", "Балластная крышная СЭС восток–запад, покрывающая 72% дневного потребления."),
                    ("Кампус Изар", "Накопители", "620 кВт / 1.2 МВт·ч · 2025", "Сглаживание пиковых нагрузок и умная зарядка электротранспорта."),
                    ("Лесопилка Розенхайм", "Коммерческие", "880 кВт · 2025", "Усиленный каркас под высокую снеговую нагрузку, выработка 940 МВт·ч/год."),
                    ("Вилла Штарнберг", "Частные", "22 кВт / 30 кВт·ч · 2025", "Интегрированная тёмная панель с резервным переключением быстрее 15 мс."),
                    ("Завод Нюрнберг", "Накопители", "950 кВт·ч · 2024", "Модульные стойки LFP, снизившие плату за пиковую мощность на 41%."),
                    ("Шале Гармиш", "Частные", "18 кВт / 40 кВт·ч · 2024", "Зимний угол наклона для быстрого схода снега в высокогорье."),
                ],
                "services": [
                    ("01", "Энергоаудит", "3D-сканирование кровли, почасовое моделирование генерации и прогноз окупаемости на 25 лет."),
                    ("02", "Проектирование СЭС", "Расчёт ветровых и снеговых нагрузок, подбор стрингов и молниезащита."),
                    ("03", "Накопители LFP", "Безопасные литий-железо-фосфатные системы для резервирования и сглаживания пиков."),
                    ("04", "Сервис и диагностика", "Постринговая телеметрия, тепловизионный осмотр и плановое ТО инверторов."),
                ],
                "articles": [
                    ("2026-11-05", "Восток–запад против юга на плоских кровлях", "Почему раскладка восток–запад повышает собственное потребление до 24%."),
                    ("2026-08-14", "Расчёт накопителей при дневных минимумах тарифа", "Статистика шести промышленных объектов за сезон 2026 года."),
                    ("2026-05-22", "Эффект альбедо снега для двусторонних панелей", "Прирост зимней генерации тыльной стороны выше 18%."),
                ],
                "about_text": "Helios Grid объединяет инженеров-электриков, конструкторов и специалистов по сетевым стандартам. Подбираем оборудование независимо от вендоров, опираясь на полевую статистику отказов.",
                "team": [("Штефан Вебер", "Управляющий директор"), ("Катрин Бауэр", "Главный инженер"), ("Маркус Хофман", "Системы хранения"), ("Юлия Рихтер", "Руководитель проектов")],
            },
        },
    },
    "meridian-log": {
        "brand": "Meridian Notes",
        "city": {"en": "Helsinki, Finland", "ru": "Хельсинки, Финляндия"},
        "address": "Kaikukatu 4, 00530 Helsinki",
        "phone": "+358 9 4245 0812",
        "email_prefix": "editor",
        "summary": {
            "en": "Clean Linux / SRE / Systems engineering blog & handbook",
            "ru": "Инженерный блог и справочник по Linux, SRE и базам данных",
        },
        "palette": {
            "bg": "#f8fafc",
            "surface": "#ffffff",
            "surface_alt": "#eef2f6",
            "ink": "#0f172a",
            "muted": "#475569",
            "accent": "#0284c7",
            "accent_ink": "#ffffff",
            "border": "#cbd5e1",
            "font_head": "'SFMono-Regular', ui-monospace, Menlo, Consolas, monospace",
            "font_body": "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif",
            "radius": "6px",
        },
        "hero_style": "code",
        "widget": "filter",
        "pages": [
            ("index", "Home", "Главная"),
            ("projects", "Tools", "Утилиты"),
            ("services", "Handbook", "Справочник"),
            ("journal", "Articles", "Статьи"),
            ("about", "Author", "Об авторе"),
            ("contact", "Contact", "Контакты"),
        ],
        "copy": {
            "en": {
                "eyebrow": "Systems Engineering & Performance Journal",
                "h1": "Practical field notes on Linux, SQLite, and boring infra.",
                "lead": "Long-form debugging stories, reproducible benchmarks, kernel tuning checklists, and tiny single-binary open-source tools written in Go, Rust, and Python.",
                "cta1": "Browse tools",
                "cta2": "Say hello",
                "stats": [("118", "Published essays"), ("14", "Small CLI tools"), ("0 KB", "Third-party trackers"), ("2018", "Online since")],
                "categories": ["All", "Linux", "Storage", "Tooling"],
                "items": [
                    ("pgstat-top", "Storage", "Rust · MIT", "Zero-dependency terminal viewer for PostgreSQL 18 lock queues, WAL velocity, and vacuum progress."),
                    ("sysdiff", "Linux", "Python · Apache-2.0", "Deterministic diff tool comparing /etc/sysctl.d profiles and live kernel parameters across hosts."),
                    ("csvfold", "Tooling", "Go · MIT", "Streaming CSV aggregator capable of pivoting 10 GB log dumps inside 32 MB of RAM."),
                    ("walcheck", "Storage", "Go · MIT", "Offline integrity verifier for SQLite WAL checkpoints and snapshot backups."),
                    ("unitlint", "Linux", "Python · MIT", "Static analyzer checking systemd unit files for sandboxing gaps and restart loops."),
                    ("fmtbench", "Tooling", "Rust · BSD-3", "Micro-benchmark harness producing clean Markdown tables and percentile histograms."),
                ],
                "services": [
                    ("01", "systemd Hardening", "ProtectSystem=strict, PrivateTmp=yes, NoNewPrivileges=yes, and minimal CapabilityBoundingSet templates."),
                    ("02", "PostgreSQL Maintenance", "Autovacuum scale factors, checkpoint_completion_target, shared_buffers sizing, and logical backup drills."),
                    ("03", "Observability Hygiene", "Structured JSON logs, bounded metric cardinality, logrotate sizing, and actionable SLO alerts."),
                    ("04", "Backup Verification", "Why untested backups do not exist: weekly automated restore checks inside throwaway containers."),
                ],
                "articles": [
                    ("2026-11-20", "Measuring epoll tail latency under synthetic burst loads", "Comparing kernel 6.12 scheduler settings across NVMe-backed virtual machines."),
                    ("2026-10-03", "Why our SQLite write path handles 45k inserts/sec in WAL mode", "Batching transactions, mmap_size tuning, and avoiding unexpected checkpoint stalls."),
                    ("2026-08-17", "Designing readable CLI exit codes and human-friendly errors", "Small ergonomic habits that save hours during 3 AM incident triage."),
                ],
                "about_text": "Written and maintained by Mikko Korhonen, an infrastructure engineer in Helsinki focused on predictable Linux systems, relational databases, and static documentation that still renders fast ten years from now.",
                "team": [("Mikko Korhonen", "Author & Maintainer"), ("Aino Laine", "Technical Reviewer"), ("Olli Mäkinen", "Benchmarks & CI"), ("Kaisa Heikkinen", "Copy Editor")],
            },
            "ru": {
                "eyebrow": "Журнал системного инжиниринга и SRE",
                "h1": "Практические заметки о Linux, PostgreSQL и надёжной инфраструктуре.",
                "lead": "Разборы реальных инцидентов, воспроизводимые бенчмарки, чек-листы настройки ядра и компактные CLI-утилиты.",
                "cta1": "Открыть утилиты",
                "cta2": "Написать автору",
                "stats": [("118", "Статей и разборов"), ("14", "CLI-утилит"), ("0 КБ", "Сторонних трекеров"), ("2018", "В сети с")],
                "categories": ["Все", "Linux", "Хранилища", "Инструменты"],
                "items": [
                    ("pgstat-top", "Хранилища", "Rust · MIT", "Консольный монитор блокировок, скорости WAL и прогресса vacuum для PostgreSQL 18."),
                    ("sysdiff", "Linux", "Python · Apache-2.0", "Сравнение профилей /etc/sysctl.d и текущих параметров ядра между серверами."),
                    ("csvfold", "Инструменты", "Go · MIT", "Потоковый агрегатор CSV-файлов объёмом 10+ ГБ в пределах 32 МБ памяти."),
                    ("walcheck", "Хранилища", "Go · MIT", "Офлайн-проверка целостности чекпоинтов SQLite WAL и резервных копий."),
                    ("unitlint", "Linux", "Python · MIT", "Статический анализатор systemd unit-файлов на наличие директив изоляции."),
                    ("fmtbench", "Инструменты", "Rust · BSD-3", "Инструмент микробенчмарков с выводом таблиц Markdown и перцентилей."),
                ],
                "services": [
                    ("01", "Изоляция systemd", "Шаблоны с ProtectSystem=strict, PrivateTmp=yes и минимальным набором capabilities."),
                    ("02", "PostgreSQL в проде", "Настройка autovacuum, checkpoint, shared_buffers и регулярная проверка дампов."),
                    ("03", "Логи и метрики", "Структурированный вывод, контроль кардинальности, logrotate и осмысленные алерты."),
                    ("04", "Тест восстановления", "Еженедельная автоматическая проверка бэкапов во временном контейнере."),
                ],
                "articles": [
                    ("2026-11-20", "Хвостовые задержки epoll при импульсной нагрузке", "Сравнение параметров планировщика Linux 6.12 на облачных инстансах."),
                    ("2026-10-03", "45 тысяч вставок в секунду в SQLite WAL", "Группировка транзакций, настройка mmap_size и устранение пауз чекпоинта."),
                    ("2026-08-17", "Коды возврата и понятные ошибки в CLI", "Простые приёмы, которые экономят часы при разборе ночных аварий."),
                ],
                "about_text": "Meridian Notes ведёт инженер инфраструктуры Микко Корхонен. Главный принцип — предсказуемые системы без лишней магии и статическая документация, которая работает быстро везде.",
                "team": [("Микко Корхонен", "Автор и редактор"), ("Айно Лайне", "Технический ревьюер"), ("Олли Мякинен", "Бенчмарки и CI"), ("Кайса Хейккинен", "Корректор")],
            },
        },
    },
    "botanica-lab": {
        "brand": "Botanica Lab",
        "city": {"en": "Lyon, France", "ru": "Лион, Франция"},
        "address": "19 Rue Auguste Comte, 69002 Lyon",
        "phone": "+33 4 72 41 68 15",
        "email_prefix": "care",
        "summary": {
            "en": "Botanical skincare apothecary with ingredient guide & FAQ",
            "ru": "Мастерская натуральной косметики с составами и FAQ-аккордеоном",
        },
        "palette": {
            "bg": "#f7f4ee",
            "surface": "#ffffff",
            "surface_alt": "#ebe6da",
            "ink": "#22261e",
            "muted": "#5f6558",
            "accent": "#5b6e4a",
            "accent_ink": "#ffffff",
            "border": "#d9d3c4",
            "font_head": "'Palatino Linotype', Georgia, serif",
            "font_body": "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif",
            "radius": "14px",
        },
        "hero_style": "leaf",
        "widget": "faq",
        "pages": [
            ("index", "Home", "Главная"),
            ("projects", "Formulas", "Каталог"),
            ("services", "Ingredients", "Компоненты"),
            ("journal", "FAQ", "Вопросы"),
            ("about", "Atelier", "О мастерской"),
            ("contact", "Contact", "Контакты"),
        ],
        "copy": {
            "en": {
                "eyebrow": "Cold-Pressed Botanical Formulations · Lyon",
                "h1": "Gentle daily care formulated in glass, never rushed.",
                "lead": "Short-ingredient serums, barrier balms, and hydrosols crafted in small numbered batches using organic Alpine herbs and cold-pressed seed oils.",
                "cta1": "Browse formulas",
                "cta2": "Stockist request",
                "stats": [("11", "Core formulas"), ("99.6%", "Natural origin"), ("100%", "Refillable glass"), ("0", "Synthetic fragrance")],
                "categories": ["All", "Face", "Body", "Hydrosols"],
                "items": [
                    ("Oat & Ceramide Balm", "Face", "50 ml · Batch #104", "Fragrance-free comforting barrier cream supporting dry and wind-exposed skin."),
                    ("Sea Buckthorn Oil Serum", "Face", "30 ml · Batch #112", "Cold-pressed berry lipid blend rich in omega-7 and natural beta-carotene."),
                    ("Verbena Leaf Cleanser", "Face", "150 ml · Batch #098", "Low-foam amino acid gel that lifts daily SPF without tightening."),
                    ("Chamomile Steam Hydrosol", "Hydrosols", "100 ml · Batch #121", "First-pass copper-still distillate from organic Roman chamomile blossoms."),
                    ("Cedar & Hinoki Body Oil", "Body", "200 ml · Batch #089", "Fast-absorbing sweet almond and squalane oil with subtle woody notes."),
                    ("Neroli Mist Tonic", "Hydrosols", "100 ml · Batch #117", "Refreshing bitter-orange flower water bottled immediately after harvest."),
                ],
                "services": [
                    ("01", "Colloidal Oat", "Finely milled kernel flour rich in beta-glucans to calm visible redness and reinforce moisture."),
                    ("02", "Olive Squalane", "Weightless biomimetic emollient mirroring natural skin lipids for smooth absorption."),
                    ("03", "Copper-Still Hydrosols", "Distilled slowly at atmospheric pressure in small 80-liter batches for delicate aromatic integrity."),
                    ("04", "Niacinamide 4%", "Moderate, clinically balanced concentration supporting even tone without irritation."),
                ],
                "articles": [
                    ("How should I store cold-pressed oils?", "Keep bottles tightly closed below 22 °C away from direct sunlight. Each UV-filtering amber jar preserves freshness for 12 months after opening.", ""),
                    ("Are your formulas safe for sensitive skin?", "Every facial product is formulated without essential oils, drying alcohols, or artificial dyes, and dermatologically patch-tested in France.", ""),
                    ("Do you offer bottle refills?", "Yes. Guests visiting our Lyon workshop receive a 15% credit when returning clean glass jars for sanitization and refilling.", ""),
                    ("What does the batch number mean?", "Each label stamps the exact compounding date and supplier lot traceability code so you know how fresh your formula is.", ""),
                ],
                "about_text": "Botanica Lab began in 2020 as a two-table compounding room in Lyon. Our cosmetic chemists favor quiet, well-studied botanicals and full percentage transparency over passing beauty trends.",
                "team": [("Camille Laurent", "Founder & Chemist"), ("Thomas Moreau", "Botanical Sourcing"), ("Claire Petit", "Quality Assurance"), ("Hugo Garnier", "Packaging & Refills")],
            },
            "ru": {
                "eyebrow": "Натуральные формулы малых партий · Лион",
                "h1": "Бережный ежедневный уход в тёмном стекле.",
                "lead": "Лаконичные сыворотки, барьерные бальзамы и гидролаты из органических трав и масел холодного отжима без синтетических отдушек.",
                "cta1": "Смотреть каталог",
                "cta2": "Сотрудничество",
                "stats": [("11", "Базовых формул"), ("99.6%", "Природный состав"), ("100%", "Стеклянная тара"), ("0", "Синтетических отдушек")],
                "categories": ["Все", "Лицо", "Тело", "Гидролаты"],
                "items": [
                    ("Бальзам с овсом и церамидами", "Лицо", "50 мл · Партия #104", "Питательный крем без отдушек для восстановления сухой и чувствительной кожи."),
                    ("Сыворотка с облепихой", "Лицо", "30 мл · Партия #112", "Масло холодного отжима, богатое омега-7 и бета-каротином."),
                    ("Гель с вербеной", "Лицо", "150 мл · Партия #098", "Мягкое очищение на аминокислотах без ощущения стянутости."),
                    ("Гидролат ромашки", "Гидролаты", "100 мл · Партия #121", "Первая паровая дистилляция в медном аламбике из свежих соцветий."),
                    ("Масло для тела Кедр", "Тело", "200 мл · Партия #089", "Лёгкий сквалан и масло сладкого миндаля с тонким древесным ароматом."),
                    ("Тоник-мист Нероли", "Гидролаты", "100 мл · Партия #117", "Освежающая цветочная вода горького апельсина свежего сбора."),
                ],
                "services": [
                    ("01", "Коллоидный овёс", "Источник бета-глюканов, мягко успокаивающий кожу и удерживающий влагу."),
                    ("02", "Оливковый сквалан", "Невесомый эмолент, родственный естественным липидам кожи."),
                    ("03", "Медная дистилляция", "Медленное получение гидролатов партиями по 80 литров без перегрева."),
                    ("04", "Ниацинамид 4%", "Сбалансированная концентрация для ровного тона без раздражения."),
                ],
                "articles": [
                    ("Как правильно хранить масла холодного отжима?", "В плотно закрытом флаконе при температуре до 22 °C вдали от прямых солнечных лучей. Срок после вскрытия — 12 месяцев.", ""),
                    ("Подходят ли средства чувствительной коже?", "Все средства для лица созданы без эфирных масел, красителей и агрессивных ПАВ и проходят дерматологический контроль.", ""),
                    ("Есть ли программа рефиллов?", "Да, чистые стеклянные флаконы можно вернуть в мастерскую для стерилизации и повторного наполнения со скидкой 15%.", ""),
                    ("Что означает номер партии на этикетке?", "По нему можно отследить точную дату приготовления и происхождение каждого растительного компонента.", ""),
                ],
                "about_text": "Botanica Lab выросла из небольшой рецептурной лаборатории, открытой в 2020 году. Мы делаем ставку на понятные короткие составы и проверенные десятилетиями ингредиенты.",
                "team": [("Камиль Лоран", "Основатель и химик"), ("Тома Моро", "Закупка сырья"), ("Клер Пети", "Контроль качества"), ("Юго Гарнье", "Упаковка и рефиллы")],
            },
        },
    },
    "kinetix-fit": {
        "brand": "Kinetix Studio",
        "city": {"en": "Vienna, Austria", "ru": "Вена, Австрия"},
        "address": "Neubaugasse 32, 1070 Wien",
        "phone": "+43 1 524 89 10",
        "email_prefix": "desk",
        "summary": {
            "en": "Pilates, mobility & recovery studio with interactive schedule",
            "ru": "Студия пилатеса и мобильности с интерактивным расписанием",
        },
        "palette": {
            "bg": "#f5f4f8",
            "surface": "#ffffff",
            "surface_alt": "#e9e6f0",
            "ink": "#1a1824",
            "muted": "#5d5870",
            "accent": "#0d9488",
            "accent_ink": "#ffffff",
            "border": "#dad6e5",
            "font_head": "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif",
            "font_body": "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif",
            "radius": "12px",
        },
        "hero_style": "wave",
        "widget": "schedule",
        "pages": [
            ("index", "Home", "Главная"),
            ("projects", "Programs", "Программы"),
            ("services", "Memberships", "Абонементы"),
            ("journal", "Schedule", "Расписание"),
            ("about", "Coaches", "Тренеры"),
            ("contact", "Contact", "Контакты"),
        ],
        "copy": {
            "en": {
                "eyebrow": "Pilates · Mobility · Strength · Vienna 1070",
                "h1": "Move better, recover deeper, train sustainably.",
                "lead": "Small-group reformer pilates, joint mobility classes, and physiotherapy-informed strength coaching limited to eight participants per room.",
                "cta1": "Explore programs",
                "cta2": "Trial session",
                "stats": [("8 max", "Guests per class"), ("34", "Weekly sessions"), ("6", "Certified coaches"), ("420 m²", "Daylight studio")],
                "categories": ["All", "Pilates", "Mobility", "Strength"],
                "items": [
                    ("Reformer Foundations", "Pilates", "50 min · All levels", "Controlled spinal articulation, breath pacing, and core stability on balanced spring carriages."),
                    ("Reformer Dynamic", "Pilates", "55 min · Intermediate", "Fluid athletic transitions targeting glutes, unilateral balance, and shoulder endurance."),
                    ("Desk Reset Mobility", "Mobility", "45 min · All levels", "Thoracic openers, hip capsule drills, and neck decompression designed for long screen days."),
                    ("Functional Kettlebell", "Strength", "55 min · Intermediate", "Progressive hinge, squat, and carry mechanics coached with meticulous technique cues."),
                    ("Evening Stretch & Breath", "Mobility", "50 min · Gentle", "Down-regulating parasympathetic mobility accompanied by slow nasal breathing."),
                    ("1:1 Assessment", "Strength", "60 min · Private", "Postural screening, movement goals, and a tailored four-week studio or home plan."),
                ],
                "services": [
                    ("€26", "Single Drop-In", "Any mat, mobility, or kettlebell session. Valid 30 days from purchase; grip socks provided."),
                    ("€115", "5-Class Pack", "Flexible mix of Reformer and Strength classes with 12-hour free cancellation window."),
                    ("€169", "Monthly Calm (8x)", "Two classes per week, complimentary guest pass once per quarter, and priority waitlist."),
                    ("€240", "Unlimited Studio", "Full access to all group classes plus one semi-annual 1:1 movement check-in."),
                ],
                "articles": [
                    ("Mon", "07:30 Reformer Foundations · Anna|12:15 Desk Reset Mobility · Paul|18:00 Functional Kettlebell · Sofia|19:30 Evening Stretch · Anna", ""),
                    ("Wed", "08:00 Reformer Dynamic · Sofia|13:00 Core & Spine Mat · Lukas|17:30 Reformer Foundations · Anna|19:00 Kettlebell Flow · Paul", ""),
                    ("Fri", "07:30 Morning Mobility · Lukas|12:00 Reformer Foundations · Anna|16:45 Reformer Dynamic · Sofia|18:15 Breath & Recovery · Lukas", ""),
                    ("Sat", "09:30 Weekend Reformer · Anna|11:00 Full-Body Mobility · Paul|12:30 Functional Strength · Sofia", ""),
                ],
                "about_text": "Located in a quiet courtyard off Neubaugasse, Kinetix was built as an antidote to loud mirror-wall gyms. Natural oak floors, quiet acoustics, and attentive cueing help every body progress without rush.",
                "team": [("Anna Gruber", "Founder, Reformer Lead"), ("Paul Steiner", "Mobility & Rehab"), ("Sofia Novak", "Strength Coach"), ("Lukas Berger", "Breathwork & Mat")],
            },
            "ru": {
                "eyebrow": "Пилатес · Мобильность · Сила · Вена",
                "h1": "Двигайтесь свободно и тренируйтесь без перегрузок.",
                "lead": "Мини-группы до 8 человек: пилатес на реформерах, суставная мобильность и бережные силовые тренировки под контролем тренеров.",
                "cta1": "Программы",
                "cta2": "Пробное занятие",
                "stats": [("до 8", "Человек в группе"), ("34", "Занятия в неделю"), ("6", "Сертифицированных тренеров"), ("420 м²", "Светлый зал")],
                "categories": ["Все", "Пилатес", "Мобильность", "Сила"],
                "items": [
                    ("Реформер База", "Пилатес", "50 мин · Любой уровень", "Мягкая работа с позвоночником, дыханием и глубокими мышцами кора."),
                    ("Реформер Динамика", "Пилатес", "55 мин · Средний", "Плавные связки на баланс, выносливость плечевого пояса и силу ног."),
                    ("Разгрузка спины", "Мобильность", "45 мин · Любой уровень", "Раскрытие грудного отдела, подвижность тазобедренных суставов после офиса."),
                    ("Функциональный гиревой", "Сила", "55 мин · Средний", "Базовая техника приседа, тяги и стабилизации с контролем каждого повторения."),
                    ("Вечерний стретч", "Мобильность", "50 мин · Мягкий", "Спокойная растяжка и дыхательные техники для качественного сна."),
                    ("Индивидуальная диагностика", "Сила", "60 мин · 1 на 1", "Оценка осанки и персональный план занятий на четыре недели."),
                ],
                "services": [
                    ("€26", "Разовое занятие", "Любой класс мобильности, мата или силовой. Действует 30 дней."),
                    ("€115", "Пакет 5 занятий", "Комбинируйте реформер и силовые классы, бесплатная отмена за 12 часов."),
                    ("€169", "Абонемент 8 в месяц", "Два занятия в неделю, гостевой визит раз в квартал и приоритет записи."),
                    ("€240", "Безлимит", "Неограниченные групповые занятия и персональная диагностика раз в полгода."),
                ],
                "articles": [
                    ("Пн", "07:30 Реформер База · Анна|12:15 Разгрузка спины · Пауль|18:00 Функциональная сила · София|19:30 Вечерний стретч · Анна", ""),
                    ("Ср", "08:00 Реформер Динамика · София|13:00 Здоровая спина · Лукас|17:30 Реформер База · Анна|19:00 Гиревой класс · Пауль", ""),
                    ("Пт", "07:30 Утренняя мобильность · Лукас|12:00 Реформер База · Анна|16:45 Реформер Динамика · София|18:15 Дыхание и баланс · Лукас", ""),
                    ("Сб", "09:30 Утренний реформер · Анна|11:00 Полная мобильность · Пауль|12:30 Силовой микс · София", ""),
                ],
                "about_text": "Kinetix расположена в тихом внутреннем дворике. Дубовые полы, спокойная акустика и внимательные подсказки тренера вместо громкой музыки и спешки.",
                "team": [("Анна Грубер", "Основатель, пилатес"), ("Пауль Штайнер", "Мобильность и ЛФК"), ("София Новак", "Силовые программы"), ("Лукас Бергер", "Дыхание и мат")],
            },
        },
    },
    "harbor-books": {
        "brand": "Harbor Press",
        "city": {"en": "Edinburgh, Scotland", "ru": "Эдинбург, Шотландия"},
        "address": "14 Victoria Street, Edinburgh EH1 2HG",
        "phone": "+44 131 496 0421",
        "email_prefix": "books",
        "summary": {
            "en": "Independent book publisher & essay journal with genre filter",
            "ru": "Независимое издательство и книжный каталог с фильтром жанров",
        },
        "palette": {
            "bg": "#fbf9f4",
            "surface": "#ffffff",
            "surface_alt": "#f0ebe0",
            "ink": "#1f1d1a",
            "muted": "#615b51",
            "accent": "#9f1239",
            "accent_ink": "#ffffff",
            "border": "#dfd8ca",
            "font_head": "'Baskerville', 'Palatino Linotype', Georgia, serif",
            "font_body": "Georgia, 'Times New Roman', serif",
            "radius": "3px",
        },
        "hero_style": "books",
        "widget": "filter",
        "pages": [
            ("index", "Home", "Главная"),
            ("projects", "Catalogue", "Книги"),
            ("services", "Events", "Встречи"),
            ("journal", "Essays", "Эссе"),
            ("about", "Press", "Издательство"),
            ("contact", "Contact", "Контакты"),
        ],
        "copy": {
            "en": {
                "eyebrow": "Independent Literary Press · Est. 2014",
                "h1": "Sewn-binding editions on cities, craft, and sea travel.",
                "lead": "We publish twelve carefully edited non-fiction books and translated novellas each year, printed on uncoated Munken paper in Scotland and Belgium.",
                "cta1": "Browse catalogue",
                "cta2": "Submissions",
                "stats": [("140+", "Titles in print"), ("28", "Translated authors"), ("100%", "Thread-sewn spines"), ("12", "Annual releases")],
                "categories": ["All", "Essays", "History", "Fiction"],
                "items": [
                    ("Salt & Granite", "Essays", "Hardcover · 248 pp · ISBN 978-1-914201-44-8", "Twelve winter walks along Scottish lighthouses reflecting on weather, solitude, and maritime maps."),
                    ("The Quiet Typefounder", "History", "Paperback · 312 pp · ISBN 978-1-914201-39-4", "Archival portrait of nineteenth-century Edinburgh punchcutters and the books they shaped."),
                    ("Harbor in October", "Fiction", "Flap Softcover · 196 pp · ISBN 978-1-914201-51-6", "A spare translated novella about a ferry mechanic restoring a wooden launch before first frost."),
                    ("Letters from a Clockmaker", "History", "Hardcover · 276 pp · ISBN 978-1-914201-33-2", "Annotated correspondence exploring precision escapements and observatory timekeeping."),
                    ("Notes on Small Libraries", "Essays", "Paperback · 184 pp · ISBN 978-1-914201-48-6", "Essays celebrating municipal reading rooms, margin notes, and card catalogues across Europe."),
                    ("Three Bridges North", "Fiction", "Paperback · 224 pp · ISBN 978-1-914201-41-7", "Linked short stories set aboard overnight trains between Glasgow, Bergen, and Inverness."),
                ],
                "services": [
                    ("12 Dec", "Evening Reading: Salt & Granite", "19:00 at Victoria Street shop. Author Q&A with Callum Reid followed by warm cider and book signing."),
                    ("19 Dec", "Letterpress Bookmark Workshop", "14:00 hands-on afternoon setting lead type on our restored 1958 tabletop platen press."),
                    ("09 Jan", "Translators in Conversation", "18:30 panel exploring rhythm and dialect in contemporary Nordic and Scottish short fiction."),
                    ("24 Jan", "Winter Bookbinding Clinic", "11:00 repair workshop showing simple Japanese stab-binding and paper hinge conservation."),
                ],
                "articles": [
                    ("2026-11-12", "Why thread-sewn signatures are worth the extra week at press", "A book meant to be reread should open completely flat on a kitchen table without cracking."),
                    ("2026-09-25", "Choosing uncoated cream paper for long evening reading", "Opacity, grain direction, and gentle contrast reduce eye strain far better than bright white gloss."),
                    ("2026-07-04", "On keeping a small backlist permanently alive", "Most books find their truest readers years after publication month."),
                ],
                "about_text": "Harbor Press runs out of a narrow bookshop and two editorial rooms above Victoria Street. Every edition is typeset in-house, proofread on paper three times, and distributed to independent bookshops worldwide.",
                "team": [("Fiona MacLeod", "Publisher & Editor"), ("Callum Reid", "Non-Fiction Editor"), ("Graham Stewart", "Book Designer"), ("Isla Campbell", "Bookshop Manager")],
            },
            "ru": {
                "eyebrow": "Независимое издательство · Осн. 2014",
                "h1": "Прошитые издания о городах, ремёслах и морских дорогах.",
                "lead": "Выпускаем двенадцать книг нон-фикшн и переводных повестей в год на матовой дизайнерской бумаге без бликов.",
                "cta1": "Открыть каталог",
                "cta2": "Авторам",
                "stats": [("140+", "Изданных книг"), ("28", "Переводных авторов"), ("100%", "Ниткошвейный блок"), ("12", "Новинок в год")],
                "categories": ["Все", "Эссе", "История", "Проза"],
                "items": [
                    ("Соль и гранит", "Эссе", "Твёрдый переплёт · 248 с.", "Двенадцать зимних прогулок к северным маякам: о погоде, одиночестве и морских картах."),
                    ("Тихий словолитчик", "История", "Мягкая обложка · 312 с.", "Архивная история шрифтовых мастерских XIX века и ремесла книгопечатания."),
                    ("Гавань в октябре", "Проза", "С клапанами · 196 с.", "Камерная повесть о механике парома, восстанавливающем деревянный катер до заморозков."),
                    ("Письма часовщика", "История", "Твёрдый переплёт · 276 с.", "Комментированная переписка о точных механизмах и обсерваторном времени."),
                    ("Заметки о малых библиотеках", "Эссе", "Мягкая обложка · 184 с.", "Очерки о городских читальных залах, пометах на полях и бумажных каталогах."),
                    ("Три моста на север", "Проза", "Мягкая обложка · 224 с.", "Связанные рассказы о ночных поездах между портовыми городами."),
                ],
                "services": [
                    ("12 дек", "Чтение книги «Соль и гранит»", "19:00 в книжной лавке. Встреча с автором, вопросы из зала и подписание экземпляров."),
                    ("19 дек", "Мастер-класс высокой печати", "14:00: ручной набор и печать закладок на настольном прессе 1958 года."),
                    ("09 янв", "Разговор с переводчиками", "18:30: дискуссия о ритме и интонации современной северной малой прозы."),
                    ("24 янв", "Переплётная мастерская", "11:00: бережная реставрация корешков и японский открытый переплёт."),
                ],
                "articles": [
                    ("2026-11-12", "Зачем тратить лишнюю неделю на ниткошвейный переплёт", "Хорошая книга должна свободно раскрываться на столе и выдерживать десятки перечитываний."),
                    ("2026-09-25", "Как выбрать матовую бумагу для вечернего чтения", "Направление волокна, пухлость и мягкий оттенок берегут глаза лучше яркого глянца."),
                    ("2026-07-04", "Почему мы поддерживаем старые тиражи", "Настоящего читателя многие книги находят спустя годы после выхода."),
                ],
                "about_text": "Harbor Press работает над небольшой книжной лавкой в старом городе. Каждая книга верстается внутри редакции и трижды вычитывается с бумаги перед отправкой в типографию.",
                "team": [("Фиона Маклауд", "Издатель и редактор"), ("Каллум Рид", "Редактор нон-фикшн"), ("Грэм Стюарт", "Художник книги"), ("Айла Кэмпбелл", "Управляющая лавкой")],
            },
        },
    },
}

try:
    from decoy_themes_extra import EXTRA_THEMES as _EXTRA_THEMES
    from procedural_decoy import build_procedural_theme, procedural_card_svg, procedural_hero_svg
    THEMES.update(_EXTRA_THEMES)
except ImportError:
    import sys as _sys
    _sys.path.insert(0, str(Path(__file__).resolve().parent))
    from decoy_themes_extra import EXTRA_THEMES as _EXTRA_THEMES
    from procedural_decoy import build_procedural_theme, procedural_card_svg, procedural_hero_svg
    THEMES.update(_EXTRA_THEMES)


def _hero_svg(style: str, p: Dict[str, str], brand: str = "") -> str:
    if style.startswith("procedural:"):
        return procedural_hero_svg(style.split(":", 1)[1], p, brand or "Studio")
    acc = p["accent"]
    surf = p["surface_alt"]
    ink = p["ink"]
    brd = p["border"]
    if style == "arch":
        return f"""<svg viewBox="0 0 560 380" class="hero-art" role="img" aria-label="Architectural elevation drawing">
  <rect width="560" height="380" rx="8" fill="{surf}"/>
  <g stroke="{brd}" stroke-width="1">
    <line x1="0" y1="300" x2="560" y2="300"/><line x1="40" y1="0" x2="40" y2="380"/>
    <line x1="280" y1="0" x2="280" y2="380" stroke-dasharray="4 4"/>
  </g>
  <polygon points="80,300 80,150 260,95 480,145 480,300" fill="{p['surface']}" stroke="{ink}" stroke-width="2"/>
  <rect x="115" y="175" width="70" height="125" fill="{acc}" opacity="0.18" stroke="{ink}" stroke-width="1.5"/>
  <rect x="205" y="175" width="110" height="82" fill="{acc}" opacity="0.28" stroke="{ink}" stroke-width="1.5"/>
  <line x1="260" y1="175" x2="260" y2="257" stroke="{ink}" stroke-width="1.2"/>
  <rect x="340" y="175" width="105" height="125" fill="{acc}" opacity="0.88"/>
  <g stroke="{p['surface']}" stroke-width="1.4" opacity="0.65">
    <line x1="360" y1="175" x2="360" y2="300"/><line x1="380" y1="175" x2="380" y2="300"/>
    <line x1="400" y1="175" x2="400" y2="300"/><line x1="420" y1="175" x2="420" y2="300"/>
  </g>
  <circle cx="455" cy="70" r="24" fill="{acc}" opacity="0.22"/>
  <text x="80" y="335" font-size="11" fill="{p['muted']}" font-family="monospace">ELEVATION 01 · CLT 1:100 · SOUTH FACADE</text>
</svg>"""
    if style == "coffee":
        return f"""<svg viewBox="0 0 560 380" class="hero-art" role="img" aria-label="Pour over coffee illustration">
  <rect width="560" height="380" rx="12" fill="{surf}"/>
  <circle cx="280" cy="190" r="130" fill="{acc}" opacity="0.12"/>
  <polygon points="200,115 360,115 305,215 255,215" fill="{p['surface']}" stroke="{ink}" stroke-width="2.5"/>
  <path d="M235,215 L325,215 L345,305 Q345,320 330,320 L230,320 Q215,320 215,305 Z" fill="{acc}" opacity="0.85"/>
  <path d="M245,95 Q255,65 245,45 M280,95 Q292,62 280,40 M315,95 Q325,68 315,48" fill="none" stroke="{acc}" stroke-width="3" stroke-linecap="round" opacity="0.6"/>
  <rect x="175" y="320" width="210" height="10" rx="5" fill="{ink}" opacity="0.8"/>
  <text x="195" y="355" font-size="11" fill="{p['muted']}" font-family="monospace">15G · 250ML · 93°C · 2:45</text>
</svg>"""
    if style == "grid":
        return f"""<svg viewBox="0 0 560 380" class="hero-art" role="img" aria-label="Modular design system preview">
  <rect width="560" height="380" rx="12" fill="{surf}"/>
  <rect x="34" y="34" width="230" height="145" rx="10" fill="{p['surface']}" stroke="{brd}"/>
  <rect x="52" y="54" width="90" height="12" rx="6" fill="{acc}"/>
  <rect x="52" y="80" width="180" height="8" rx="4" fill="{ink}" opacity="0.25"/>
  <rect x="52" y="98" width="140" height="8" rx="4" fill="{ink}" opacity="0.16"/>
  <circle cx="215" cy="138" r="22" fill="{acc}" opacity="0.35"/>
  <rect x="286" y="34" width="240" height="312" rx="10" fill="{p['surface']}" stroke="{brd}"/>
  <rect x="308" y="60" width="196" height="110" rx="8" fill="{acc}" opacity="0.85"/>
  <path d="M320,150 Q370,75 420,125 T492,85" fill="none" stroke="#fff" stroke-width="3"/>
  <rect x="308" y="192" width="90" height="60" rx="6" fill="{surf}"/>
  <rect x="414" y="192" width="90" height="60" rx="6" fill="{surf}"/>
  <rect x="308" y="272" width="196" height="44" rx="6" fill="{acc}" opacity="0.2" stroke="{acc}"/>
  <rect x="34" y="201" width="230" height="145" rx="10" fill="{p['surface']}" stroke="{brd}"/>
  <text x="54" y="255" font-size="44" font-weight="700" fill="{ink}" font-family="sans-serif">Aa 01</text>
  <text x="54" y="292" font-size="11" fill="{p['muted']}" font-family="monospace">GRID 12 · SCALE 1.25 · AA+</text>
</svg>"""
    if style == "solar":
        return f"""<svg viewBox="0 0 560 380" class="hero-art" role="img" aria-label="Solar photovoltaic microgrid diagram">
  <rect width="560" height="380" rx="10" fill="{surf}"/>
  <circle cx="445" cy="82" r="36" fill="#eab308" opacity="0.35"/>
  <circle cx="445" cy="82" r="20" fill="#eab308" opacity="0.85"/>
  <polygon points="75,270 155,140 395,140 315,270" fill="{acc}" opacity="0.9" stroke="{ink}" stroke-width="2"/>
  <g stroke="{p['surface']}" stroke-width="1.5" opacity="0.7">
    <line x1="115" y1="205" x2="355" y2="205"/><line x1="135" y1="172" x2="375" y2="172"/>
    <line x1="95" y1="238" x2="335" y2="238"/><line x1="215" y1="140" x2="135" y2="270"/>
    <line x1="275" y1="140" x2="195" y2="270"/><line x1="335" y1="140" x2="255" y2="270"/>
  </g>
  <rect x="415" y="195" width="90" height="110" rx="8" fill="{p['surface']}" stroke="{ink}" stroke-width="2"/>
  <rect x="431" y="220" width="58" height="18" rx="3" fill="{acc}"/>
  <rect x="431" y="246" width="58" height="18" rx="3" fill="{acc}" opacity="0.75"/>
  <rect x="431" y="272" width="58" height="18" rx="3" fill="{acc}" opacity="0.5"/>
  <path d="M350,248 L415,248" stroke="{ink}" stroke-width="2" stroke-dasharray="6 4"/>
  <text x="75" y="330" font-size="11" fill="{p['muted']}" font-family="monospace">BIFACIAL ARRAY · LFP STORAGE · +24.8 kW</text>
</svg>"""
    if style == "code":
        return f"""<svg viewBox="0 0 560 380" class="hero-art" role="img" aria-label="Terminal output preview">
  <rect width="560" height="380" rx="8" fill="#0f172a"/>
  <circle cx="28" cy="24" r="5" fill="#ef4444"/><circle cx="46" cy="24" r="5" fill="#eab308"/><circle cx="64" cy="24" r="5" fill="#22c55e"/>
  <text x="28" y="72" font-size="13" fill="#38bdf8" font-family="monospace">$ pgstat-top --interval 1s</text>
  <text x="28" y="106" font-size="12" fill="#94a3b8" font-family="monospace">DB: analytics   TPS: 4,812   WAL: 18.4 MB/s</text>
  <text x="28" y="132" font-size="12" fill="#94a3b8" font-family="monospace">HIT RATIO: 99.72%   LOCKS: 0 waiting</text>
  <rect x="28" y="158" width="504" height="1" fill="#1e293b"/>
  <text x="28" y="190" font-size="12" fill="#22c55e" font-family="monospace">[OK] checkpoint_sync    p95 =  1.8 ms</text>
  <text x="28" y="216" font-size="12" fill="#22c55e" font-family="monospace">[OK] autovacuum_worker  p95 =  4.2 ms</text>
  <text x="28" y="242" font-size="12" fill="#e2e8f0" font-family="monospace">[OK] snapshot_verify    sha256 match</text>
  <polyline points="28,330 95,316 160,322 225,295 290,302 355,278 420,286 490,265 530,270" fill="none" stroke="#38bdf8" stroke-width="2.5"/>
</svg>"""
    if style == "leaf":
        return f"""<svg viewBox="0 0 560 380" class="hero-art" role="img" aria-label="Botanical amber bottles">
  <rect width="560" height="380" rx="14" fill="{surf}"/>
  <circle cx="280" cy="195" r="135" fill="{acc}" opacity="0.14"/>
  <rect x="180" y="130" width="90" height="175" rx="16" fill="{acc}" opacity="0.88"/>
  <rect x="206" y="102" width="38" height="28" rx="4" fill="{ink}"/>
  <rect x="192" y="178" width="66" height="72" rx="4" fill="{p['surface']}"/>
  <rect x="295" y="168" width="84" height="137" rx="14" fill="{p['surface']}" stroke="{ink}" stroke-width="2"/>
  <rect x="319" y="142" width="36" height="26" rx="4" fill="{ink}"/>
  <rect x="308" y="206" width="58" height="54" rx="3" fill="{surf}"/>
  <path d="M125,290 Q145,190 215,155" fill="none" stroke="{acc}" stroke-width="2" opacity="0.5"/>
  <text x="198" y="218" font-size="9" fill="{ink}" font-family="monospace">BATCH #104</text>
  <text x="198" y="232" font-size="8" fill="{p['muted']}" font-family="monospace">50 ML</text>
</svg>"""
    if style == "wave":
        return f"""<svg viewBox="0 0 560 380" class="hero-art" role="img" aria-label="Movement flow geometry">
  <rect width="560" height="380" rx="14" fill="{surf}"/>
  <path d="M0,250 C120,160 220,310 340,210 C420,145 490,190 560,145 L560,380 L0,380 Z" fill="{acc}" opacity="0.18"/>
  <path d="M0,285 C130,205 240,335 370,235 C445,180 500,220 560,185" fill="none" stroke="{acc}" stroke-width="3.5"/>
  <circle cx="170" cy="145" r="46" fill="{p['surface']}" stroke="{acc}" stroke-width="2.5"/>
  <circle cx="290" cy="120" r="28" fill="{acc}" opacity="0.8"/>
  <circle cx="385" cy="160" r="18" fill="{ink}" opacity="0.15"/>
  <text x="40" y="340" font-size="11" fill="{p['muted']}" font-family="monospace">BREATH · ALIGNMENT · CONTROL</text>
</svg>"""
    if style == "ceramic":
        return f"""<svg viewBox="0 0 560 380" class="hero-art" role="img" aria-label="Stoneware vessels silhouette">
  <rect width="560" height="380" rx="12" fill="{surf}"/>
  <ellipse cx="280" cy="316" rx="190" ry="14" fill="{ink}" opacity="0.1"/>
  <path d="M150,310 C130,235 148,165 186,142 L186,112 L242,112 L242,142 C280,165 298,235 278,310 Z" fill="{acc}" opacity="0.88"/>
  <path d="M300,310 C290,250 302,195 335,180 L405,180 C438,195 450,250 440,310 Z" fill="{p['surface']}" stroke="{ink}" stroke-width="2.2"/>
  <line x1="304" y1="230" x2="436" y2="230" stroke="{acc}" stroke-width="3" opacity="0.55"/>
  <line x1="302" y1="254" x2="438" y2="254" stroke="{acc}" stroke-width="2" opacity="0.35"/>
  <text x="150" y="352" font-size="11" fill="{p['muted']}" font-family="monospace">STONEWARE · 1240°C · SMALL BATCH</text>
</svg>"""
    if style == "radar":
        return f"""<svg viewBox="0 0 560 380" class="hero-art" role="img" aria-label="Coastal meteorological telemetry radar">
  <rect width="560" height="380" rx="10" fill="{surf}"/>
  <g stroke="{acc}" stroke-opacity="0.25" fill="none">
    <circle cx="220" cy="190" r="45"/><circle cx="220" cy="190" r="90"/><circle cx="220" cy="190" r="135"/>
    <line x1="85" y1="190" x2="355" y2="190"/><line x1="220" y1="55" x2="220" y2="325"/>
  </g>
  <path d="M220,190 L315,105 A135,135 0 0,1 355,190 Z" fill="{acc}" opacity="0.22"/>
  <circle cx="282" cy="146" r="5" fill="{acc}"/><circle cx="176" cy="238" r="4" fill="#34d399"/>
  <rect x="382" y="70" width="144" height="240" rx="8" fill="{p['surface']}" stroke="{brd}"/>
  <text x="398" y="106" font-size="11" fill="{p['muted']}" font-family="monospace">WIND  14.2 m/s</text>
  <text x="398" y="136" font-size="11" fill="{acc}" font-family="monospace">GUST  19.8 m/s</text>
  <text x="398" y="166" font-size="11" fill="{ink}" font-family="monospace">PRES  1008.4 hPa</text>
  <text x="398" y="196" font-size="11" fill="#34d399" font-family="monospace">WAVE  2.1 m</text>
  <polyline points="396,282 418,266 442,272 466,246 490,254 512,232" fill="none" stroke="{acc}" stroke-width="2.2"/>
</svg>"""
    if style == "camera":
        return f"""<svg viewBox="0 0 560 380" class="hero-art" role="img" aria-label="Medium format analog camera">
  <rect width="560" height="380" rx="8" fill="{surf}"/>
  <rect x="120" y="96" width="320" height="196" rx="14" fill="{p['surface']}" stroke="{brd}" stroke-width="2"/>
  <rect x="180" y="70" width="90" height="26" rx="5" fill="{p['surface']}" stroke="{brd}" stroke-width="2"/>
  <circle cx="280" cy="194" r="68" fill="{surf}" stroke="{acc}" stroke-width="3"/>
  <circle cx="280" cy="194" r="44" fill="{p['bg']}" stroke="{ink}" stroke-opacity="0.3" stroke-width="2"/>
  <circle cx="264" cy="178" r="10" fill="{acc}" opacity="0.55"/>
  <circle cx="395" cy="128" r="10" fill="{acc}" opacity="0.85"/>
  <text x="148" y="338" font-size="11" fill="{p['muted']}" font-family="monospace">80MM F/2.8 · SILVER GELATIN · 120 FILM</text>
</svg>"""
    if style == "vinyl":
        return f"""<svg viewBox="0 0 560 380" class="hero-art" role="img" aria-label="Vinyl record and sleeve">
  <rect width="560" height="380" rx="10" fill="{surf}"/>
  <circle cx="340" cy="190" r="126" fill="#0b0909" stroke="{brd}" stroke-width="2"/>
  <circle cx="340" cy="190" r="96" fill="none" stroke="#ffffff" stroke-opacity="0.08"/>
  <circle cx="340" cy="190" r="68" fill="none" stroke="#ffffff" stroke-opacity="0.08"/>
  <circle cx="340" cy="190" r="42" fill="{acc}"/>
  <circle cx="340" cy="190" r="6" fill="#0b0909"/>
  <rect x="86" y="64" width="212" height="252" rx="4" fill="{p['surface']}" stroke="{brd}" stroke-width="1.8"/>
  <rect x="108" y="92" width="168" height="118" rx="3" fill="{acc}" opacity="0.24"/>
  <text x="108" y="246" font-size="14" font-weight="700" fill="{ink}" font-family="serif">SOL-024</text>
  <text x="108" y="268" font-size="10.5" fill="{p['muted']}" font-family="monospace">45 RPM · 180G STEREO</text>
</svg>"""
    # books
    return f"""<svg viewBox="0 0 560 380" class="hero-art" role="img" aria-label="Editorial sewn hardcover books">
  <rect width="560" height="380" rx="6" fill="{surf}"/>
  <rect x="110" y="80" width="90" height="230" rx="3" fill="{acc}" stroke="{ink}" stroke-width="1.5"/>
  <rect x="206" y="64" width="102" height="246" rx="3" fill="{p['surface']}" stroke="{ink}" stroke-width="1.5"/>
  <rect x="314" y="96" width="84" height="214" rx="3" fill="#2c3e50" stroke="{ink}" stroke-width="1.5"/>
  <rect x="404" y="112" width="46" height="198" rx="3" fill="{p['surface_alt']}" stroke="{ink}" stroke-width="1.5"/>
  <line x1="224" y1="112" x2="290" y2="112" stroke="{ink}" stroke-width="2"/>
  <line x1="224" y1="128" x2="275" y2="128" stroke="{p['muted']}" stroke-width="1.5"/>
  <circle cx="257" cy="215" r="22" fill="{acc}" opacity="0.2" stroke="{acc}"/>
  <line x1="70" y1="312" x2="490" y2="312" stroke="{ink}" stroke-width="2.5"/>
  <text x="110" y="344" font-size="11" fill="{p['muted']}" font-family="monospace">EDITIONS 2014–2026 · THREAD-SEWN · UNCOATED</text>
</svg>"""


def _card_svg(idx: int, accent: str, surface_alt: str, ink: str) -> str:
    hue_op = [0.22, 0.35, 0.16, 0.42, 0.28, 0.5][idx % 6]
    shapes = [
        f'<rect x="36" y="28" width="100" height="72" rx="4" fill="{accent}" opacity="{hue_op}"/><circle cx="220" cy="64" r="30" fill="{accent}" opacity="0.7"/>',
        f'<polygon points="40,104 140,26 260,104" fill="{accent}" opacity="{hue_op}"/><line x1="40" y1="104" x2="260" y2="104" stroke="{ink}" stroke-width="2" opacity="0.4"/>',
        f'<circle cx="95" cy="64" r="38" fill="{accent}" opacity="0.65"/><rect x="152" y="36" width="110" height="56" rx="8" fill="{ink}" opacity="0.1"/>',
        f'<path d="M20,95 Q90,15 160,72 T280,35" fill="none" stroke="{accent}" stroke-width="5"/><circle cx="160" cy="72" r="8" fill="{accent}"/>',
        f'<rect x="44" y="26" width="32" height="80" fill="{accent}" opacity="0.8"/><rect x="88" y="42" width="32" height="64" fill="{accent}" opacity="0.5"/><rect x="132" y="58" width="32" height="48" fill="{accent}" opacity="0.3"/><rect x="184" y="26" width="76" height="80" rx="6" fill="{ink}" opacity="0.08"/>',
        f'<circle cx="150" cy="64" r="42" fill="none" stroke="{accent}" stroke-width="4" opacity="0.7"/><circle cx="150" cy="64" r="20" fill="{accent}" opacity="0.35"/>',
    ]
    return f'<svg viewBox="0 0 300 128" class="card-thumb" aria-hidden="true"><rect width="300" height="128" fill="{surface_alt}"/>{shapes[idx % 6]}</svg>'


def _build_css(p: Dict[str, str]) -> str:
    return f""":root {{
  --bg: {p['bg']};
  --surface: {p['surface']};
  --surface-alt: {p['surface_alt']};
  --ink: {p['ink']};
  --muted: {p['muted']};
  --accent: {p['accent']};
  --accent-ink: {p['accent_ink']};
  --border: {p['border']};
  --font-head: {p['font_head']};
  --font-body: {p['font_body']};
  --radius: {p['radius']};
}}
*, *::before, *::after {{ box-sizing: border-box; }}
html {{ scroll-behavior: smooth; }}
body {{
  margin: 0;
  background: var(--bg);
  color: var(--ink);
  font-family: var(--font-body);
  line-height: 1.65;
  -webkit-font-smoothing: antialiased;
}}
a {{ color: inherit; text-decoration: none; }}
.container {{ max-width: 1120px; margin: 0 auto; padding: 0 24px; }}
header.site-header {{
  position: sticky; top: 0; z-index: 40;
  background: color-mix(in srgb, var(--bg) 90%, transparent);
  backdrop-filter: blur(10px);
  border-bottom: 1px solid var(--border);
}}
.nav-wrap {{
  display: flex; align-items: center; justify-content: space-between;
  height: 68px; gap: 20px;
}}
.brand {{
  display: inline-flex; align-items: center; gap: 10px;
  font-family: var(--font-head); font-weight: 700; font-size: 1.12rem; letter-spacing: -0.01em;
}}
.brand-mark {{
  width: 26px; height: 26px; border-radius: var(--radius);
  background: var(--accent); display: inline-grid; place-items: center;
  color: var(--accent-ink); font-size: 0.78rem; font-weight: 800;
}}
nav.main-nav {{ display: flex; align-items: center; gap: 6px; }}
nav.main-nav a {{
  padding: 7px 12px; border-radius: var(--radius);
  font-size: 0.92rem; color: var(--muted); transition: background .15s, color .15s;
}}
nav.main-nav a:hover, nav.main-nav a.active {{
  color: var(--ink); background: var(--surface-alt);
}}
.nav-toggle {{
  display: none; background: none; border: 1px solid var(--border);
  color: var(--ink); padding: 6px 10px; border-radius: var(--radius); cursor: pointer;
}}
main {{ min-height: calc(100vh - 260px); }}
.hero {{ padding: 72px 0 56px; }}
.hero-grid {{
  display: grid; grid-template-columns: 1.15fr 0.95fr; gap: 48px; align-items: center;
}}
.eyebrow {{
  display: inline-block; font-size: 0.78rem; letter-spacing: 0.08em;
  text-transform: uppercase; color: var(--accent); font-weight: 600; margin-bottom: 14px;
}}
h1, h2, h3 {{ font-family: var(--font-head); line-height: 1.18; margin: 0 0 14px; letter-spacing: -0.02em; }}
h1 {{ font-size: clamp(2.1rem, 4.2vw, 3.25rem); }}
h2 {{ font-size: clamp(1.5rem, 2.8vw, 2.1rem); }}
h3 {{ font-size: 1.15rem; }}
.lead {{ font-size: 1.08rem; color: var(--muted); max-width: 58ch; margin: 0 0 28px; }}
.actions {{ display: flex; flex-wrap: wrap; gap: 12px; }}
.btn {{
  display: inline-flex; align-items: center; justify-content: center;
  padding: 11px 20px; border-radius: var(--radius); font-weight: 600; font-size: 0.94rem;
  border: 1px solid transparent; cursor: pointer; transition: opacity .15s, transform .15s;
}}
.btn:hover {{ opacity: 0.9; transform: translateY(-1px); }}
.btn-primary {{ background: var(--accent); color: var(--accent-ink); }}
.btn-ghost {{ background: transparent; color: var(--ink); border-color: var(--border); }}
.hero-art {{ width: 100%; height: auto; display: block; border-radius: var(--radius); border: 1px solid var(--border); }}
.stats {{
  display: grid; grid-template-columns: repeat(4, 1fr); gap: 16px;
  padding: 28px 0; border-top: 1px solid var(--border); border-bottom: 1px solid var(--border);
  margin: 12px 0 48px;
}}
.stat strong {{ display: block; font-family: var(--font-head); font-size: 1.65rem; color: var(--ink); }}
.stat span {{ font-size: 0.86rem; color: var(--muted); }}
section.band {{ padding: 48px 0; }}
.section-head {{ display: flex; justify-content: space-between; align-items: flex-end; gap: 16px; margin-bottom: 26px; flex-wrap: wrap; }}
.grid-3 {{ display: grid; grid-template-columns: repeat(3, 1fr); gap: 22px; }}
.grid-2 {{ display: grid; grid-template-columns: repeat(2, 1fr); gap: 22px; }}
.card {{
  background: var(--surface); border: 1px solid var(--border); border-radius: var(--radius);
  overflow: hidden; display: flex; flex-direction: column; transition: border-color .15s, transform .15s;
}}
.card:hover {{ border-color: var(--accent); transform: translateY(-2px); }}
.card-thumb {{ width: 100%; height: 150px; object-fit: cover; display: block; border-bottom: 1px solid var(--border); }}
.card-body {{ padding: 20px; flex: 1; }}
.meta {{ font-size: 0.8rem; color: var(--accent); font-weight: 600; text-transform: uppercase; letter-spacing: 0.05em; margin-bottom: 6px; }}
.card p {{ margin: 0; color: var(--muted); font-size: 0.94rem; }}
.filter-bar {{ display: flex; flex-wrap: wrap; gap: 8px; margin-bottom: 24px; }}
.chip {{
  padding: 7px 14px; border-radius: 999px; border: 1px solid var(--border);
  background: var(--surface); color: var(--muted); font-size: 0.86rem; cursor: pointer;
}}
.chip.active, .chip:hover {{ background: var(--accent); color: var(--accent-ink); border-color: var(--accent); }}
.widget-box {{
  background: var(--surface); border: 1px solid var(--border); border-radius: var(--radius);
  padding: 26px; margin: 28px 0;
}}
.calc-grid {{ display: grid; grid-template-columns: repeat(3, 1fr); gap: 16px; margin-top: 16px; }}
.field label {{ display: block; font-size: 0.85rem; color: var(--muted); margin-bottom: 6px; }}
.field input, .field select, .field textarea {{
  width: 100%; padding: 10px 12px; border-radius: var(--radius);
  border: 1px solid var(--border); background: var(--bg); color: var(--ink);
  font-family: inherit; font-size: 0.95rem;
}}
.calc-result {{
  margin-top: 18px; padding: 16px; border-radius: var(--radius);
  background: var(--surface-alt); display: flex; gap: 28px; flex-wrap: wrap;
}}
.calc-result strong {{ font-size: 1.25rem; color: var(--accent); display: block; }}
.list-row {{
  padding: 22px 0; border-bottom: 1px solid var(--border);
  display: grid; grid-template-columns: 120px 1fr; gap: 20px; align-items: baseline;
}}
.list-row:first-child {{ border-top: 1px solid var(--border); }}
.list-tag {{ font-family: monospace; font-size: 0.85rem; color: var(--accent); font-weight: 700; }}
.faq-item {{ border-bottom: 1px solid var(--border); }}
.faq-btn {{
  width: 100%; text-align: left; padding: 18px 0; background: none; border: 0;
  color: var(--ink); font-family: var(--font-head); font-size: 1.05rem; font-weight: 600;
  cursor: pointer; display: flex; justify-content: space-between; align-items: center;
}}
.faq-panel {{ display: none; padding: 0 0 18px; color: var(--muted); }}
.faq-item.open .faq-panel {{ display: block; }}
.notice {{
  margin-top: 14px; padding: 12px 16px; border-radius: var(--radius);
  background: var(--surface-alt); border-left: 3px solid var(--accent); display: none;
}}
.page-banner {{ padding: 48px 0 28px; border-bottom: 1px solid var(--border); margin-bottom: 32px; }}
.error-wrap {{ padding: 96px 0; text-align: center; }}
.error-code {{ font-family: var(--font-head); font-size: clamp(4rem, 12vw, 7rem); color: var(--accent); line-height: 1; margin-bottom: 12px; }}
footer.site-footer {{
  margin-top: 64px; border-top: 1px solid var(--border); padding: 40px 0;
  color: var(--muted); font-size: 0.88rem;
}}
.footer-grid {{ display: flex; justify-content: space-between; gap: 24px; flex-wrap: wrap; }}
.footer-links {{ display: flex; gap: 18px; flex-wrap: wrap; }}
@media (max-width: 860px) {{
  .hero-grid, .grid-3, .grid-2, .calc-grid {{ grid-template-columns: 1fr; }}
  .stats {{ grid-template-columns: repeat(2, 1fr); }}
  .list-row {{ grid-template-columns: 1fr; gap: 6px; }}
  nav.main-nav {{
    display: none; position: absolute; left: 0; right: 0; top: 68px;
    background: var(--surface); border-bottom: 1px solid var(--border);
    flex-direction: column; padding: 12px 24px 18px; align-items: stretch;
  }}
  nav.main-nav.open {{ display: flex; }}
  .nav-toggle {{ display: inline-flex; }}
}}
"""


APP_JS = """(function () {
  var toggle = document.querySelector('.nav-toggle');
  var nav = document.querySelector('.main-nav');
  if (toggle && nav) {
    toggle.addEventListener('click', function () {
      var open = nav.classList.toggle('open');
      toggle.setAttribute('aria-expanded', open ? 'true' : 'false');
    });
  }

  document.querySelectorAll('[data-filter-group]').forEach(function (bar) {
    var group = bar.getAttribute('data-filter-group');
    var cards = document.querySelectorAll('[data-item-group="' + group + '"]');
    bar.querySelectorAll('.chip').forEach(function (btn) {
      btn.addEventListener('click', function () {
        bar.querySelectorAll('.chip').forEach(function (c) { c.classList.remove('active'); });
        btn.classList.add('active');
        var val = btn.getAttribute('data-filter');
        cards.forEach(function (card) {
          var cat = card.getAttribute('data-category');
          card.style.display = (val === 'ALL' || cat === val) ? '' : 'none';
        });
      });
    });
  });

  document.querySelectorAll('.faq-btn').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var item = btn.closest('.faq-item');
      if (item) item.classList.toggle('open');
    });
  });

  var doseEl = document.getElementById('coffee-dose');
  var ratioEl = document.getElementById('coffee-ratio');
  var methodEl = document.getElementById('coffee-method');
  if (doseEl && ratioEl && methodEl) {
    var recalcCoffee = function () {
      var dose = Math.max(5, Math.min(100, parseFloat(doseEl.value) || 15));
      var ratio = Math.max(2, Math.min(20, parseFloat(ratioEl.value) || 16));
      var water = Math.round(dose * ratio);
      var bloom = Math.round(dose * 2.5);
      document.getElementById('out-water').textContent = water + ' ml';
      document.getElementById('out-bloom').textContent = bloom + ' ml';
      document.getElementById('out-temp').textContent = methodEl.value;
    };
    doseEl.addEventListener('input', recalcCoffee);
    ratioEl.addEventListener('input', recalcCoffee);
    methodEl.addEventListener('change', recalcCoffee);
    recalcCoffee();
  }

  var areaEl = document.getElementById('solar-area');
  var tiltEl = document.getElementById('solar-tilt');
  var rateEl = document.getElementById('solar-rate');
  if (areaEl && tiltEl && rateEl) {
    var recalcSolar = function () {
      var area = Math.max(10, Math.min(20000, parseFloat(areaEl.value) || 120));
      var factor = parseFloat(tiltEl.value) || 1.0;
      var rate = Math.max(0.05, Math.min(1.5, parseFloat(rateEl.value) || 0.28));
      var kwp = (area * 0.205).toFixed(1);
      var annual = Math.round(area * 0.205 * 1040 * factor);
      var savings = Math.round(annual * rate * 0.72);
      document.getElementById('out-kwp').textContent = kwp + ' kWp';
      document.getElementById('out-kwh').textContent = annual.toLocaleString() + ' kWh/yr';
      document.getElementById('out-eur').textContent = '€' + savings.toLocaleString() + '/yr';
    };
    areaEl.addEventListener('input', recalcSolar);
    tiltEl.addEventListener('change', recalcSolar);
    rateEl.addEventListener('input', recalcSolar);
    recalcSolar();
  }

  var inseamEl = document.getElementById('bike-inseam');
  var bikeTypeEl = document.getElementById('bike-type');
  if (inseamEl && bikeTypeEl) {
    var recalcBike = function () {
      var inseam = Math.max(60, Math.min(105, parseFloat(inseamEl.value) || 82));
      var factor = parseFloat(bikeTypeEl.value) || 0.66;
      var cm = Math.round(inseam * factor);
      var sz = cm < 51 ? 'XS / S' : cm < 55 ? 'M' : cm < 59 ? 'L' : 'XL';
      document.getElementById('out-frame-cm').textContent = cm + ' cm';
      document.getElementById('out-frame-sz').textContent = sz;
      document.getElementById('out-saddle').textContent = Math.round(inseam * 0.883) + ' cm';
    };
    inseamEl.addEventListener('input', recalcBike);
    bikeTypeEl.addEventListener('change', recalcBike);
    recalcBike();
  }

  var form = document.getElementById('contact-form');
  if (form) {
    form.addEventListener('submit', function (e) {
      e.preventDefault();
      var box = document.getElementById('contact-notice');
      if (box) box.style.display = 'block';
      form.reset();
    });
  }
})();
"""


def _render_shell(
    theme: Dict[str, Any],
    domain: str,
    lang: str,
    active_slug: str,
    page_title: str,
    description: str,
    body_html: str,
) -> str:
    brand = html.escape(theme["brand"])
    initials = "".join(w[0] for w in theme["brand"].split()[:2]).upper()
    year = dt.datetime.now(dt.timezone.utc).year
    email = f"{theme['email_prefix']}@{domain}"
    city = html.escape(theme["city"][lang])
    nav_links = []
    for slug, label_en, label_ru in theme["pages"]:
        label = html.escape(label_ru if lang == "ru" else label_en)
        href = "/" if slug == "index" else f"/{slug}.html"
        cls = ' class="active"' if slug == active_slug else ""
        nav_links.append(f'<a href="{href}"{cls}>{label}</a>')
    privacy_lbl = "Конфиденциальность" if lang == "ru" else "Privacy"
    menu_lbl = "Меню" if lang == "ru" else "Menu"
    canonical = f"https://{domain}/" if active_slug == "index" else f"https://{domain}/{active_slug}.html"

    return f"""<!DOCTYPE html>
<html lang="{lang}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{html.escape(page_title)} — {brand}</title>
  <meta name="description" content="{html.escape(description)}">
  <link rel="canonical" href="{html.escape(canonical)}">
  <link rel="icon" type="image/svg+xml" href="/favicon.svg">
  <link rel="manifest" href="/manifest.json">
  <meta property="og:type" content="website">
  <meta property="og:title" content="{html.escape(page_title)} — {brand}">
  <meta property="og:description" content="{html.escape(description)}">
  <meta property="og:url" content="{html.escape(canonical)}">
  <link rel="stylesheet" href="/assets/style.css">
</head>
<body>
  <header class="site-header">
    <div class="container nav-wrap">
      <a class="brand" href="/"><span class="brand-mark">{html.escape(initials)}</span><span>{brand}</span></a>
      <button class="nav-toggle" type="button" aria-expanded="false" aria-label="{menu_lbl}">{menu_lbl}</button>
      <nav class="main-nav" aria-label="Primary">
        {"".join(nav_links)}
      </nav>
    </div>
  </header>
  <main>
{body_html}
  </main>
  <footer class="site-footer">
    <div class="container footer-grid">
      <div>
        <strong>{brand}</strong> · {city}<br>
        <span>{html.escape(theme['address'])} · <a href="mailto:{html.escape(email)}">{html.escape(email)}</a></span>
      </div>
      <div class="footer-links">
        <a href="/privacy.html">{privacy_lbl}</a>
        <a href="/sitemap.xml">Sitemap</a>
        <span>© {year} {brand}</span>
      </div>
    </div>
  </footer>
  <script src="/assets/app.js" defer></script>
</body>
</html>
"""


def _render_widget(widget: str, lang: str) -> str:
    if widget == "coffee_calc":
        t = (
            ("Калькулятор заваривания", "Кофе (г)", "Пропорция (1:N)", "Метод / Температура", "Вода", "Предсмачивание", "Температура")
            if lang == "ru"
            else ("Brew Ratio Calculator", "Coffee dose (g)", "Ratio (1:N)", "Method / Temp", "Total water", "Bloom pour", "Water temp")
        )
        return f"""<div class="widget-box">
  <h3>{t[0]}</h3>
  <div class="calc-grid">
    <div class="field"><label for="coffee-dose">{t[1]}</label><input id="coffee-dose" type="number" min="5" max="100" value="15"></div>
    <div class="field"><label for="coffee-ratio">{t[2]}</label><input id="coffee-ratio" type="number" min="2" max="20" step="0.5" value="16.5"></div>
    <div class="field"><label for="coffee-method">{t[3]}</label><select id="coffee-method"><option value="93 °C">V60 / Filter</option><option value="91 °C">AeroPress</option><option value="93.5 °C">Espresso</option><option value="6 °C">Cold Brew</option></select></div>
  </div>
  <div class="calc-result">
    <div><span class="meta">{t[4]}</span><strong id="out-water">248 ml</strong></div>
    <div><span class="meta">{t[5]}</span><strong id="out-bloom">38 ml</strong></div>
    <div><span class="meta">{t[6]}</span><strong id="out-temp">93 °C</strong></div>
  </div>
</div>"""
    if widget == "solar_calc":
        t = (
            ("Оценка выработки кровли", "Площадь (м²)", "Ориентация", "Тариф (€/кВт·ч)", "Мощность", "Выработка", "Экономия")
            if lang == "ru"
            else ("Rooftop Yield Estimator", "Usable roof area (m²)", "Orientation", "Electricity rate (€/kWh)", "Est. array size", "Annual generation", "Est. offset")
        )
        return f"""<div class="widget-box">
  <h3>{t[0]}</h3>
  <div class="calc-grid">
    <div class="field"><label for="solar-area">{t[1]}</label><input id="solar-area" type="number" min="10" max="20000" value="160"></div>
    <div class="field"><label for="solar-tilt">{t[2]}</label><select id="solar-tilt"><option value="1.05">South 30°</option><option value="0.96">East / West 12°</option><option value="0.88">Flat 5°</option></select></div>
    <div class="field"><label for="solar-rate">{t[3]}</label><input id="solar-rate" type="number" min="0.05" max="1.5" step="0.01" value="0.28"></div>
  </div>
  <div class="calc-result">
    <div><span class="meta">{t[4]}</span><strong id="out-kwp">32.8 kWp</strong></div>
    <div><span class="meta">{t[5]}</span><strong id="out-kwh">35,818 kWh/yr</strong></div>
    <div><span class="meta">{t[6]}</span><strong id="out-eur">€7,221/yr</strong></div>
  </div>
</div>"""
    if widget == "bike_calc":
        t = (
            ("Подбор ростовки рамы", "Длина ноги по внутр. шву (см)", "Тип велосипеда", "Размер рамы", "Ростовка", "Высота седла")
            if lang == "ru"
            else ("Frame Size Calculator", "Inseam length (cm)", "Riding style", "Seat tube", "Frame size", "Saddle height")
        )
        return f"""<div class="widget-box">
  <h3>{t[0]}</h3>
  <div class="calc-grid">
    <div class="field"><label for="bike-inseam">{t[1]}</label><input id="bike-inseam" type="number" min="60" max="105" value="82"></div>
    <div class="field"><label for="bike-type">{t[2]}</label><select id="bike-type"><option value="0.66">Commuter / City</option><option value="0.67">Gravel / Road</option><option value="0.62">Cargo / Utility</option></select></div>
    <div class="field"><label>&nbsp;</label><div style="padding:10px 0;color:var(--muted);font-size:0.88rem">BB → Saddle ≈ 0.883 × inseam</div></div>
  </div>
  <div class="calc-result">
    <div><span class="meta">{t[3]}</span><strong id="out-frame-cm">54 cm</strong></div>
    <div><span class="meta">{t[4]}</span><strong id="out-frame-sz">M</strong></div>
    <div><span class="meta">{t[5]}</span><strong id="out-saddle">72 cm</strong></div>
  </div>
</div>"""
    return ""


def generate_site(theme_id: str, domain: str, lang: str, out_dir: Path, seed: str = "") -> str:
    if lang not in ("en", "ru"):
        raise ValueError("lang must be 'en' or 'ru'")

    used_seed = seed
    if theme_id == "procedural":
        if not used_seed:
            import secrets as _secrets
            used_seed = _secrets.token_hex(6)
        theme = build_procedural_theme(used_seed)
    else:
        if theme_id not in THEMES:
            raise ValueError(f"Unknown theme '{theme_id}'. Available: procedural, {', '.join(THEMES)}")
        theme = THEMES[theme_id]

    p = theme["palette"]
    c = theme["copy"][lang]
    pages_map = {slug: (ru if lang == "ru" else en) for slug, en, ru in theme["pages"]}
    email = f"{theme['email_prefix']}@{domain}"
    proc_seed = theme.get("procedural_seed", "")

    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "assets").mkdir(exist_ok=True)

    (out_dir / "assets" / "style.css").write_text(_build_css(p), encoding="utf-8")
    (out_dir / "assets" / "app.js").write_text(APP_JS, encoding="utf-8")

    initials = "".join(w[0] for w in theme["brand"].split()[:2]).upper()
    (out_dir / "favicon.svg").write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">'
        f'<rect width="64" height="64" rx="12" fill="{p["accent"]}"/>'
        f'<text x="50%" y="54%" dominant-baseline="middle" text-anchor="middle" '
        f'fill="{p["accent_ink"]}" font-family="sans-serif" font-weight="800" font-size="26">{initials}</text></svg>\n',
        encoding="utf-8",
    )
    (out_dir / "manifest.json").write_text(
        json.dumps(
            {
                "name": theme["brand"],
                "short_name": theme["brand"],
                "start_url": "/",
                "display": "standalone",
                "background_color": p["bg"],
                "theme_color": p["accent"],
            },
            indent=2,
            ensure_ascii=False,
        )
        + "\n",
        encoding="utf-8",
    )

    # Helper to render item cards
    def render_cards(items: List[Any], limit: int = 6) -> str:
        out = []
        for idx, (title, cat, meta, desc) in enumerate(items[:limit]):
            thumb = (
                procedural_card_svg(proc_seed, idx, p)
                if proc_seed
                else _card_svg(idx, p["accent"], p["surface_alt"], p["ink"])
            )
            out.append(
                f'<article class="card" data-item-group="main" data-category="{html.escape(cat)}">'
                f'{thumb}<div class="card-body">'
                f'<div class="meta">{html.escape(cat)} · {html.escape(meta)}</div>'
                f'<h3>{html.escape(title)}</h3>'
                f'<p>{html.escape(desc)}</p></div></article>'
            )
        return "".join(out)

    # 1. index.html
    stats_html = "".join(
        f'<div class="stat"><strong>{html.escape(v)}</strong><span>{html.escape(lbl)}</span></div>'
        for v, lbl in c["stats"]
    )
    view_all_lbl = "Смотреть всё →" if lang == "ru" else "View all →"
    featured_lbl = "Избранное" if lang == "ru" else "Featured highlights"
    svc_preview = "".join(
        f'<div class="card"><div class="card-body"><div class="meta">{html.escape(num)}</div>'
        f'<h3>{html.escape(title)}</h3><p>{html.escape(desc)}</p></div></div>'
        for num, title, desc in c["services"][:2]
    )
    hero_copy_block = f"""        <div>
          <span class="eyebrow">{html.escape(c['eyebrow'])}</span>
          <h1>{html.escape(c['h1'])}</h1>
          <p class="lead">{html.escape(c['lead'])}</p>
          <div class="actions">
            <a class="btn btn-primary" href="/projects.html">{html.escape(c['cta1'])}</a>
            <a class="btn btn-ghost" href="/contact.html">{html.escape(c['cta2'])}</a>
          </div>
        </div>"""
    hero_art_block = f"        <div>{_hero_svg(theme['hero_style'], p, theme['brand'])}</div>"
    hero_inner = (hero_art_block + "\n" + hero_copy_block) if theme.get("hero_flip") else (hero_copy_block + "\n" + hero_art_block)
    index_body = f"""    <section class="hero">
      <div class="container hero-grid">
{hero_inner}
      </div>
    </section>
    <div class="container"><div class="stats">{stats_html}</div></div>
    <section class="band">
      <div class="container">
        <div class="section-head">
          <h2>{featured_lbl}</h2>
          <a class="meta" href="/projects.html">{view_all_lbl}</a>
        </div>
        <div class="grid-3">{render_cards(c['items'], 3)}</div>
        {_render_widget(theme['widget'], lang)}
      </div>
    </section>
    <section class="band">
      <div class="container">
        <div class="section-head">
          <h2>{html.escape(pages_map['services'])}</h2>
          <a class="meta" href="/services.html">{view_all_lbl}</a>
        </div>
        <div class="grid-2">{svc_preview}</div>
      </div>
    </section>"""
    (out_dir / "index.html").write_text(
        _render_shell(theme, domain, lang, "index", pages_map["index"], c["lead"], index_body),
        encoding="utf-8",
    )

    # 2. projects.html (with interactive filter chips)
    chips = []
    for idx, cat in enumerate(c["categories"]):
        fval = "ALL" if idx == 0 else html.escape(cat)
        active = " active" if idx == 0 else ""
        chips.append(f'<button type="button" class="chip{active}" data-filter="{fval}">{html.escape(cat)}</button>')
    projects_body = f"""    <div class="page-banner"><div class="container">
      <span class="eyebrow">{html.escape(theme['brand'])}</span>
      <h1>{html.escape(pages_map['projects'])}</h1>
      <p class="lead">{html.escape(c['lead'])}</p>
    </div></div>
    <section class="band"><div class="container">
      <div class="filter-bar" data-filter-group="main">{"".join(chips)}</div>
      <div class="grid-3">{render_cards(c['items'], 6)}</div>
    </div></section>"""
    (out_dir / "projects.html").write_text(
        _render_shell(theme, domain, lang, "projects", pages_map["projects"], c["lead"], projects_body),
        encoding="utf-8",
    )

    # 3. services.html
    svc_cards = "".join(
        f'<div class="card"><div class="card-body"><div class="meta">{html.escape(num)}</div>'
        f'<h3>{html.escape(title)}</h3><p>{html.escape(desc)}</p></div></div>'
        for num, title, desc in c["services"]
    )
    services_body = f"""    <div class="page-banner"><div class="container">
      <span class="eyebrow">{html.escape(theme['brand'])}</span>
      <h1>{html.escape(pages_map['services'])}</h1>
      <p class="lead">{html.escape(c['about_text'])}</p>
    </div></div>
    <section class="band"><div class="container">
      <div class="grid-2">{svc_cards}</div>
      {_render_widget(theme['widget'], lang)}
    </div></section>"""
    (out_dir / "services.html").write_text(
        _render_shell(theme, domain, lang, "services", pages_map["services"], c["about_text"], services_body),
        encoding="utf-8",
    )

    # 4. journal.html (articles OR FAQ accordion OR schedule tabs)
    if theme["widget"] == "faq":
        faq_html = "".join(
            f'<div class="faq-item{" open" if i == 0 else ""}">'
            f'<button class="faq-btn" type="button"><span>{html.escape(q)}</span><span>+</span></button>'
            f'<div class="faq-panel">{html.escape(a)}</div></div>'
            for i, (q, a, _) in enumerate(c["articles"])
        )
        journal_inner = f'<div class="widget-box">{faq_html}</div>'
    elif theme["widget"] == "schedule":
        day_chips = [
            f'<button type="button" class="chip{" active" if i == 0 else ""}" data-filter="{html.escape(d)}">{html.escape(d)}</button>'
            for i, (d, _, _) in enumerate(c["articles"])
        ]
        all_lbl = "Все дни" if lang == "ru" else "All days"
        day_chips.insert(0, f'<button type="button" class="chip active" data-filter="ALL">{all_lbl}</button>')
        day_chips[1] = day_chips[1].replace(" active", "")
        rows = []
        for day, entries, _ in c["articles"]:
            for slot in entries.split("|"):
                rows.append(
                    f'<div class="list-row" data-item-group="sched" data-category="{html.escape(day)}">'
                    f'<span class="list-tag">{html.escape(day)}</span>'
                    f'<div><strong>{html.escape(slot.strip())}</strong></div></div>'
                )
        journal_inner = f'<div class="filter-bar" data-filter-group="sched">{"".join(day_chips)}</div><div>{"".join(rows)}</div>'
    else:
        rows = [
            f'<article class="list-row"><span class="list-tag">{html.escape(d)}</span>'
            f'<div><h3>{html.escape(t)}</h3><p style="color:var(--muted);margin:0">{html.escape(s)}</p></div></article>'
            for d, t, s in c["articles"]
        ]
        journal_inner = "".join(rows)

    journal_body = f"""    <div class="page-banner"><div class="container">
      <span class="eyebrow">{html.escape(theme['brand'])}</span>
      <h1>{html.escape(pages_map['journal'])}</h1>
    </div></div>
    <section class="band"><div class="container">{journal_inner}</div></section>"""
    (out_dir / "journal.html").write_text(
        _render_shell(theme, domain, lang, "journal", pages_map["journal"], c["lead"], journal_body),
        encoding="utf-8",
    )

    # 5. about.html
    team_lbl = "Команда" if lang == "ru" else "People"
    team_cards = "".join(
        f'<div class="card"><div class="card-body"><div class="meta">{html.escape(role)}</div>'
        f'<h3>{html.escape(name)}</h3></div></div>'
        for name, role in c["team"]
    )
    about_body = f"""    <div class="page-banner"><div class="container">
      <span class="eyebrow">{html.escape(theme['city'][lang])}</span>
      <h1>{html.escape(pages_map['about'])}</h1>
      <p class="lead">{html.escape(c['about_text'])}</p>
    </div></div>
    <section class="band"><div class="container">
      <div class="stats">{stats_html}</div>
      <h2>{team_lbl}</h2>
      <div class="grid-2">{team_cards}</div>
    </div></section>"""
    (out_dir / "about.html").write_text(
        _render_shell(theme, domain, lang, "about", pages_map["about"], c["about_text"], about_body),
        encoding="utf-8",
    )

    # 6. contact.html
    ft = (
        ("Адрес", "Телефон", "Почта", "Часы работы", "Пн–Пт, 09:00–18:00", "Имя", "Email", "Сообщение", "Отправить", "Спасибо! Ваше сообщение принято, мы ответим в течение 1–2 рабочих дней.")
        if lang == "ru"
        else ("Address", "Phone", "Email", "Hours", "Mon–Fri, 09:00–18:00", "Your name", "Email address", "Message", "Send inquiry", "Thank you — your message has been noted. We typically reply within two business days.")
    )
    contact_body = f"""    <div class="page-banner"><div class="container">
      <span class="eyebrow">{html.escape(theme['city'][lang])}</span>
      <h1>{html.escape(pages_map['contact'])}</h1>
    </div></div>
    <section class="band"><div class="container grid-2">
      <div class="card"><div class="card-body">
        <div class="meta">{ft[0]}</div><p style="margin-bottom:16px">{html.escape(theme['address'])}</p>
        <div class="meta">{ft[1]}</div><p style="margin-bottom:16px">{html.escape(theme['phone'])}</p>
        <div class="meta">{ft[2]}</div><p style="margin-bottom:16px"><a href="mailto:{html.escape(email)}">{html.escape(email)}</a></p>
        <div class="meta">{ft[3]}</div><p>{ft[4]}</p>
      </div></div>
      <div class="card"><div class="card-body">
        <form id="contact-form">
          <div class="field" style="margin-bottom:14px"><label for="c-name">{ft[5]}</label><input id="c-name" required></div>
          <div class="field" style="margin-bottom:14px"><label for="c-email">{ft[6]}</label><input id="c-email" type="email" required></div>
          <div class="field" style="margin-bottom:16px"><label for="c-msg">{ft[7]}</label><textarea id="c-msg" rows="4" required></textarea></div>
          <button class="btn btn-primary" type="submit">{ft[8]}</button>
          <div id="contact-notice" class="notice" role="status">{ft[9]}</div>
        </form>
      </div></div>
    </div></section>"""
    (out_dir / "contact.html").write_text(
        _render_shell(theme, domain, lang, "contact", pages_map["contact"], theme["address"], contact_body),
        encoding="utf-8",
    )

    # 7. privacy.html
    priv_title = "Политика конфиденциальности" if lang == "ru" else "Privacy Notice"
    priv_text = (
        f"Этот сайт ({domain}) является статическим информационным ресурсом {theme['brand']}. "
        f"Мы не используем рекламные трекеры, сторонние скрипты аналитики или межсайтовые cookie. "
        f"По вопросам обработки обращений пишите на {email}."
        if lang == "ru"
        else f"This website ({domain}) is a static informational site published by {theme['brand']}. "
        f"We do not load third-party advertising trackers, behavioral analytics, or cross-site cookies. "
        f"Server logs are kept briefly solely for operational reliability and abuse prevention. "
        f"For privacy inquiries, please write to {email}."
    )
    priv_body = f"""    <div class="page-banner"><div class="container">
      <h1>{priv_title}</h1>
    </div></div>
    <section class="band"><div class="container"><div class="card"><div class="card-body">
      <p style="font-size:1rem">{html.escape(priv_text)}</p>
    </div></div></div></section>"""
    (out_dir / "privacy.html").write_text(
        _render_shell(theme, domain, lang, "privacy", priv_title, priv_text, priv_body),
        encoding="utf-8",
    )

    # 8. Custom styled error pages: 404.html, 429.html, 503.html
    err_specs = [
        ("404", "Page not found" if lang == "en" else "Страница не найдена",
         "The requested page may have moved or no longer exists." if lang == "en" else "Запрошенная страница перемещена или не существует."),
        ("429", "Too many requests" if lang == "en" else "Слишком много запросов",
         "Please slow down and retry your request in a moment." if lang == "en" else "Пожалуйста, уменьшите частоту запросов и повторите чуть позже."),
        ("503", "Service temporarily unavailable" if lang == "en" else "Сервис временно недоступен",
         "The server is currently rate-limiting automated traffic. Please try again later." if lang == "en" else "Сервер временно ограничил обработку запросов. Повторите попытку позже."),
    ]
    back_lbl = "На главную" if lang == "ru" else "Return home"
    for code, etitle, edesc in err_specs:
        ebody = f"""    <section class="error-wrap"><div class="container">
      <div class="error-code">{code}</div>
      <h1>{html.escape(etitle)}</h1>
      <p class="lead" style="margin:0 auto 24px">{html.escape(edesc)}</p>
      <a class="btn btn-primary" href="/">{back_lbl}</a>
    </div></section>"""
        (out_dir / f"{code}.html").write_text(
            _render_shell(theme, domain, lang, code, f"{code} {etitle}", edesc, ebody),
            encoding="utf-8",
        )

    # 9. robots.txt & sitemap.xml
    (out_dir / "robots.txt").write_text(
        f"User-agent: *\nAllow: /\n\nSitemap: https://{domain}/sitemap.xml\n",
        encoding="utf-8",
    )
    today = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d")
    urls = [f"https://{domain}/"] + [
        f"https://{domain}/{slug}.html"
        for slug, _, _ in theme["pages"]
        if slug != "index"
    ] + [f"https://{domain}/privacy.html"]
    sm_entries = "\n".join(
        f"  <url><loc>{html.escape(u)}</loc><lastmod>{today}</lastmod></url>" for u in urls
    )
    (out_dir / "sitemap.xml").write_text(
        f'<?xml version="1.0" encoding="UTF-8"?>\n'
        f'<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
        f'{sm_entries}\n</urlset>\n',
        encoding="utf-8",
    )
    return used_seed


def main() -> int:
    p = argparse.ArgumentParser(description="easy-remna multi-page decoy site generator (16 themes + procedural)")
    p.add_argument("--list", action="store_true", help="Показать список доступных тем")
    p.add_argument("--theme", default="nordic-arch")
    p.add_argument("--seed", default="", help="Seed для --theme procedural (пусто = случайный)")
    p.add_argument("--domain", default="example.com")
    p.add_argument("--lang", default="en", choices=["en", "ru"])
    p.add_argument("--output", default="")
    args = p.parse_args()

    if args.list:
        print(f"Доступные многостраничные сайты-заглушки ({len(THEMES)} готовых + procedural):")
        print("  P. procedural      — Уникальный сайт  | Процедурная генерация бренда, палитры, SVG и текстов")
        for idx, (tid, t) in enumerate(THEMES.items(), 1):
            print(f"  {idx:>2}. {tid:<15} — {t['brand']:<16} | {t['summary']['ru']}")
        return 0

    if not args.output:
        p.error("--output is required when not using --list")
    used_seed = generate_site(args.theme, args.domain, args.lang, Path(args.output), seed=args.seed)
    if args.theme == "procedural" and used_seed:
        print(used_seed)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
