"""
tools/procedural_decoy.py — процедурный генератор уникальных многостраничных
сайтов-заглушек (бренд, город, команда, тексты EN/RU, HSL-палитра с контролем
контраста, процедурные SVG-иллюстрации, вариации вёрстки).

Только стандартная библиотека Python 3.
"""

from __future__ import annotations

import colorsys
import datetime as dt
import hashlib
import random
from typing import Any, Dict, List, Tuple


def _hsl_hex(h: float, s: float, l: float) -> str:
    r, g, b = colorsys.hls_to_rgb(h % 1.0, max(0.0, min(1.0, l)), max(0.0, min(1.0, s)))
    return f"#{int(round(r * 255)):02x}{int(round(g * 255)):02x}{int(round(b * 255)):02x}"


def _seeded_rng(seed: str, salt: str = "") -> random.Random:
    digest = hashlib.sha256(f"{seed}:{salt}".encode("utf-8")).digest()
    return random.Random(int.from_bytes(digest[:8], "big"))


# Словари для реалистичной комбинаторики брендов и локаций
BRAND_A = [
    "Kestrel", "Norden", "Solvay", "Alder", "Boreal", "Vektor", "Orbis", "Halcyon",
    "Linden", "Corvus", "Tundra", "Marlow", "Sable", "Cairn", "Vesper", "Arden",
    "Bramwell", "Kova", "Soren", "Oakhaven", "Riven", "Calder", "Torin", "Maren",
]
BRAND_B = {
    "arch":    ["Architects", "Spatial", "Atelier", "Timberworks", "Studio"],
    "tech":    ["Systems", "Labs", "Dynamics", "Telemetry", "Engineering"],
    "craft":   ["Workshop", "Goods", "Foundry", "Joinery", "Craft"],
    "food":    ["Roasters", "Provisions", "Bakehouse", "Kitchen", "Pantry"],
    "energy":  ["Grid", "Energy", "Power", "Microgrid", "Renewables"],
    "press":   ["Press", "Editions", "Journal", "Books", "Archive"],
}

CITIES = [
    ("Oslo, Norway", "Осло, Норвегия", "Akersgata {n}, 0158 Oslo", "+47 22 {a:02d} {b:02d} {c:02d}"),
    ("Gothenburg, Sweden", "Гётеборг, Швеция", "Magasinsgatan {n}, 411 18 Göteborg", "+46 31 {a:02d} {b:02d} {c:02d}"),
    ("Basel, Switzerland", "Базель, Швейцария", "Freie Strasse {n}, 4001 Basel", "+41 61 2{a:02d} {b:02d} {c:02d}"),
    ("Utrecht, Netherlands", "Утрехт, Нидерланды", "Oudegracht {n}, 3511 AD Utrecht", "+31 30 2{a:02d} {b:02d} {c:02d}"),
    ("Graz, Austria", "Грац, Австрия", "Herrengasse {n}, 8010 Graz", "+43 316 {a:02d} {b:02d} {c:02d}"),
    ("Ghent, Belgium", "Гент, Бельгия", "Korenlei {n}, 9000 Gent", "+32 9 2{a:02d} {b:02d} {c:02d}"),
    ("Porto, Portugal", "Порту, Португалия", "Rua das Flores {n}, 4050-265 Porto", "+351 22 2{a:02d} {b:02d} {c:02d}"),
    ("Turku, Finland", "Турку, Финляндия", "Aurakatu {n}, 20100 Turku", "+358 2 4{a:02d} {b:02d} {c:02d}"),
    ("Brno, Czechia", "Брно, Чехия", "Masarykova {n}, 602 00 Brno", "+420 542 {a:02d} {b:02d} {c:02d}"),
    ("Kraków, Poland", "Краков, Польша", "ul. Józefa {n}, 31-056 Kraków", "+48 12 4{a:02d} {b:02d} {c:02d}"),
    ("Aarhus, Denmark", "Орхус, Дания", "Mejlgade {n}, 8000 Aarhus C", "+45 86 {a:02d} {b:02d} {c:02d}"),
    ("Bologna, Italy", "Болонья, Италия", "Via Santo Stefano {n}, 40125 Bologna", "+39 051 {a:02d} {b:02d} {c:02d}"),
]

FIRST_NAMES_EN = [
    "Henrik", "Astrid", "Lukas", "Clara", "Mads", "Sofia", "Nils", "Elena",
    "Jonas", "Maja", "Viktor", "Freja", "Tomas", "Linnea", "Oskar", "Nora",
]
LAST_NAMES_EN = [
    "Lindberg", "Holm", "Bauer", "Vogel", "Keller", "Bergman", "Novak", "Richter",
    "Solberg", "Sorensen", "Kramer", "Nieminen", "De Vries", "Moretti", "Kowalski", "Madsen",
]
FIRST_NAMES_RU = [
    "Хенрик", "Астрид", "Лукас", "Клара", "Мадс", "София", "Нильс", "Елена",
    "Йонас", "Майя", "Виктор", "Фрейя", "Томас", "Линнея", "Оскар", "Нора",
]
LAST_NAMES_RU = [
    "Линдберг", "Хольм", "Бауэр", "Фогель", "Келлер", "Бергман", "Новак", "Рихтер",
    "Сольберг", "Сёренсен", "Крамер", "Ниеминен", "де Врис", "Моретти", "Ковальски", "Мадсен",
]

INDUSTRIES: Dict[str, Dict[str, Any]] = {
    "arch": {
        "email_prefix": "studio",
        "pages": [("index", "Home", "Главная"), ("projects", "Projects", "Проекты"), ("services", "Practice", "Услуги"), ("journal", "Journal", "Журнал"), ("about", "Studio", "Бюро"), ("contact", "Contact", "Контакты")],
        "categories": {"en": ["All", "Timber", "Public", "Retrofit"], "ru": ["Все", "Дерево", "Общественные", "Реновация"]},
        "h1": {
            "en": [
                "Measured timber spaces shaped for northern seasons.",
                "Calm civic buildings engineered for low embodied carbon.",
                "Adaptive architecture rooted in local stone and wood.",
            ],
            "ru": [
                "Спокойные деревянные пространства для северного климата.",
                "Современная архитектура с минимальным углеродным следом.",
                "Бережная реконструкция и здания из локального камня и дерева.",
            ],
        },
        "lead": {
            "en": "Independent architectural practice specializing in passive residential houses, daylight public halls, and reversible CLT joinery.",
            "ru": "Независимое архитектурное бюро: пассивные дома, светлые общественные пространства и сборно-разборные конструкции CLT.",
        },
        "roles": {"en": ["Principal Architect", "Timber Engineer", "Interior Lead", "Sustainability"], "ru": ["Главный архитектор", "Инженер CLT", "Интерьеры", "Энергоэффективность"]},
        "nouns_en": ["Pavilion", "Courtyard House", "Reading Room", "Boathouse", "Atelier", "Timber Hall", "Gallery", "Terrace"],
        "nouns_ru": ["Павильон", "Дом с двориком", "Читальный зал", "Эллинг", "Ателье", "Деревянный зал", "Галерея", "Терраса"],
        "desc_en": "Cross-laminated timber framing, breathable wood-fiber insulation, and tuned south-facing daylight apertures.",
        "desc_ru": "Каркас из CLT-панелей, паропроницаемое утепление и точная настройка естественного освещения.",
        "svc_en": [("Site & Solar Audit", "Microclimate study, sun-path modeling, and lifecycle budgeting."), ("Architectural Design", "Concept massing, scale models, and full tender documentation."), ("Passive Retrofit", "Energy upgrades preserving historic masonry and natural ventilation."), ("Interior Millwork", "Custom ash joinery, acoustic baffles, and durable mineral finishes.")],
        "svc_ru": [("Анализ участка", "Инсоляция, роза ветров и расчёт жизненного цикла здания."), ("Проектирование", "От объёмной концепции и макетов до рабочей документации."), ("Бережная реновация", "Повышение энергоэффективности без потери исторического облика."), ("Столярные интерьеры", "Авторская мебель, акустика и натуральные минеральные отделки.")],
    },
    "tech": {
        "email_prefix": "hello",
        "pages": [("index", "Home", "Главная"), ("projects", "Systems", "Системы"), ("services", "Capabilities", "Решения"), ("journal", "Notes", "Заметки"), ("about", "Team", "Команда"), ("contact", "Contact", "Контакты")],
        "categories": {"en": ["All", "Telemetry", "Embedded", "Tooling"], "ru": ["Все", "Телеметрия", "Электроника", "Утилиты"]},
        "h1": {
            "en": [
                "Low-power field instrumentation built for harsh climates.",
                "Deterministic Linux telemetry and quiet edge hardware.",
                "Open industrial sensors engineered for ten-year uptime.",
            ],
            "ru": [
                "Энергоэффективная полевая телеметрия для сложного климата.",
                "Предсказуемые Linux-системы и компактные промышленные датчики.",
                "Инженерное оборудование с расчётным ресурсом более десяти лет.",
            ],
        },
        "lead": {
            "en": "We design autonomous environmental loggers, resilient embedded firmware, and lightweight diagnostic tools with zero cloud lock-in.",
            "ru": "Разрабатываем автономные регистраторы данных, надёжные прошивки и лёгкие диагностические утилиты без привязки к облакам.",
        },
        "roles": {"en": ["Systems Lead", "Firmware Engineer", "Hardware Design", "Field Ops"], "ru": ["Системный архитектор", "Инженер прошивок", "Схемотехник", "Полевая эксплуатация"]},
        "nouns_en": ["Logger Node", "Baro Array", "Acoustic Probe", "Thermal Relay", "Gateway", "Sensor Mast", "Pulse Counter", "Power Bus"],
        "nouns_ru": ["Регистратор", "Баропост", "Акустический зонд", "Термореле", "Шлюз данных", "Метеомачта", "Счётчик импульсов", "Модуль питания"],
        "desc_en": "Ultra-low quiescent current, industrial temperature rating (-40 to +75 °C), and signed offline archive exports.",
        "desc_ru": "Сверхнизкое энергопотребление, рабочий диапазон от −40 до +75 °C и локальный экспорт архивов.",
        "svc_en": [("Sensor Prototyping", "PCB layout, enclosure sealing (IP67), and thermal chamber calibration."), ("Embedded Firmware", "Deterministic C/Rust drivers with watchdog recovery and OTA verification."), ("Data Pipelines", "Compact time-series storage and CSV/Parquet export scripts."), ("Long-Term Audits", "Battery sizing, lightning protection, and preventive field calibration.")],
        "svc_ru": [("Прототипирование", "Разводка плат, герметизация IP67 и калибровка в термокамере."), ("Встроенное ПО", "Надёжные драйверы на C/Rust с аппаратным watchdog."), ("Конвейеры данных", "Компактное хранение временных рядов и экспорт в CSV/Parquet."), ("Аудит объектов", "Расчёт автономного питания, грозозащита и поверка.")],
    },
    "craft": {
        "email_prefix": "workshop",
        "pages": [("index", "Home", "Главная"), ("projects", "Catalogue", "Каталог"), ("services", "Process", "Процесс"), ("journal", "Journal", "Дневник"), ("about", "Workshop", "Мастерская"), ("contact", "Contact", "Контакты")],
        "categories": {"en": ["All", "Wood", "Ceramic", "Metal"], "ru": ["Все", "Дерево", "Керамика", "Металл"]},
        "h1": {
            "en": [
                "Small-batch objects shaped by hand for daily longevity.",
                "Honest hardwood, stoneware, and brushed brass craft.",
                "Tactile everyday furniture and vessels built to be repaired.",
            ],
            "ru": [
                "Предметы малых серий ручной работы на каждый день.",
                "Честный массив дерева, каменная керамика и матовая латунь.",
                "Тактильная мебель и утварь, рассчитанные на долгую службу.",
            ],
        },
        "lead": {
            "en": "A collective workshop producing numbered runs of solid-oak tables, wheel-thrown stoneware, and spun-aluminum desk lamps.",
            "ru": "Мастерская выпускает номерные серии столов из массива, гончарной посуды и настольных светильников.",
        },
        "roles": {"en": ["Master Maker", "Material Lead", "Finishing", "Client Care"], "ru": ["Главный мастер", "Технолог материалов", "Отделка", "Работа с заказами"]},
        "nouns_en": ["Trestle Table", "Ash Stool", "Pouring Vessel", "Desk Lamp", "Wall Shelf", "Serving Tray", "Bench", "Cabinet"],
        "nouns_ru": ["Обеденный стол", "Табурет из ясеня", "Графин", "Настольная лампа", "Настенная полка", "Поднос", "Скамья", "Шкафчик"],
        "desc_en": "Finished with VOC-free plant oils and traditional mechanical joinery so every surface can be refreshed decades later.",
        "desc_ru": "Покрытие натуральным маслом без растворителей и классические шиповые узлы с возможностью реставрации.",
        "svc_en": [("Custom Dimensions", "Tailored sizing and timber grain matching prior to cutting."), ("Small Hospitality Runs", "Durable tableware and seating sets co-developed with cafes."), ("Repair & Refinishing", "Light planing, re-oiling, and hardware replacement for past pieces."), ("Weekend Workshops", "Guided two-day sessions introducing hand planes and wheel throwing.")],
        "svc_ru": [("Индивидуальные размеры", "Подбор досок и согласование рисунка массива до раскроя."), ("Серии для кафе", "Износостойкая посуда и мебель под конкретный интерьер."), ("Реставрация", "Лёгкая шлифовка, обновление масла и замена фурнитуры."), ("Мастер-классы", "Двухдневные практические занятия по столярному и гончарному делу.")],
    },
    "food": {
        "email_prefix": "hello",
        "pages": [("index", "Home", "Главная"), ("projects", "Seasonal", "Сезонное"), ("services", "Method", "Подход"), ("journal", "Notes", "Заметки"), ("about", "Roastery", "О нас"), ("contact", "Contact", "Контакты")],
        "categories": {"en": ["All", "Roast", "Pantry", "Bakery"], "ru": ["Все", "Обжарка", "Лавка", "Выпечка"]},
        "h1": {
            "en": [
                "Small-batch harvests roasted and fermented every week.",
                "Traceable single-origin lots and stone-milled grains.",
                "Clean seasonal flavors prepared without shortcuts.",
            ],
            "ru": [
                "Свежая еженедельная обжарка и ремесленная ферментация.",
                "Прозрачные моносорта и цельнозерновая мука каменного помола.",
                "Чистый сезонный вкус без спешки и лишних добавок.",
            ],
        },
        "lead": {
            "en": "Direct partnerships with highland farms and regional mills bringing bright filter coffees, wild-fermented loaves, and cold-pressed oils.",
            "ru": "Прямая работа с высокогорными фермами и местными мельницами: светлый фильтр-кофе, хлеб на закваске и масла холодного отжима.",
        },
        "roles": {"en": ["Head Roaster", "Green Buyer", "Fermentation Lead", "Quality Control"], "ru": ["Главный обжарщик", "Закупка сырья", "Технолог", "Контроль качества"]},
        "nouns_en": ["Washed Lot", "Honey Reserve", "Country Loaf", "Spelt Tin", "Herbal Infusion", "Cold-Pressed Oil", "Espresso Blend", "Decaf Lot"],
        "nouns_ru": ["Мытый лот", "Хани-резерв", "Подовый хлеб", "Полбяной хлеб", "Травяной сбор", "Масло отжима", "Эспрессо-бленд", "Декаф-лот"],
        "desc_en": "Packed in recyclable mono-material pouches within 24 hours of production with full harvest date and lot traceability.",
        "desc_ru": "Фасуется в перерабатываемую упаковку в течение 24 часов с указанием даты урожая и номера партии.",
        "svc_en": [("Weekly Dispatch", "Roasted or baked every Tuesday and dispatched across Europe within 48 hours."), ("Cafe Wholesale", "Dial-in recipes, water filtration checks, and consistent seasonal blends."), ("Tasting Cuppings", "Open Friday afternoon tastings exploring new regional harvests."), ("Private Subscriptions", "Flexible bi-weekly deliveries paused or adjusted anytime.")],
        "svc_ru": [("Еженедельная отправка", "Свежий выпуск каждый вторник и быстрая доставка за 48 часов."), ("Поставки кофейням", "Подбор рецептов, проверка воды и стабильные сезонные бленды."), ("Открытые каппинги", "Дегустации новых урожаев по пятницам."), ("Подписка на свежие лоты", "Гибкий график доставки раз в две недели.")],
    },
    "energy": {
        "email_prefix": "engineering",
        "pages": [("index", "Home", "Главная"), ("projects", "Sites", "Объекты"), ("services", "Solutions", "Решения"), ("journal", "Reports", "Отчёты"), ("about", "Company", "Компания"), ("contact", "Contact", "Контакты")],
        "categories": {"en": ["All", "Solar", "Storage", "Thermal"], "ru": ["Все", "Солнце", "Накопители", "Тепло"]},
        "h1": {
            "en": [
                "Resilient clean-energy microgrids for roofs and campuses.",
                "Predictable solar generation paired with safe LFP storage.",
                "Practical energy engineering verified by real-world telemetry.",
            ],
            "ru": [
                "Надёжные солнечные микросети для зданий и кампусов.",
                "Предсказуемая генерация и безопасные накопители LFP.",
                "Практический энергоинжиниринг с подтверждённой телеметрией.",
            ],
        },
        "lead": {
            "en": "Vendor-neutral engineering of rooftop PV arrays, peak-shaving battery containers, and heat-pump load controllers.",
            "ru": "Независимое проектирование крышных СЭС, накопителей для сглаживания пиков и систем управления нагрузкой.",
        },
        "roles": {"en": ["Lead Engineer", "Grid Architect", "Storage Systems", "Project Ops"], "ru": ["Главный инженер", "Архитектор сетей", "Системы хранения", "Руководитель проектов"]},
        "nouns_en": ["Logistics Array", "Campus Microgrid", "LFP Bank", "Heat Pump Hub", "Timber Mill PV", "Harbor Charger", "Alpine Lodge", "Cold Store PV"],
        "nouns_ru": ["СЭС логистики", "Кампусная микросеть", "Блок LFP", "Тепловой узел", "Станция цеха", "Портовая зарядка", "Горный объект", "Складская СЭС"],
        "desc_en": "Hourly yield simulation, certified snow/wind mounting, and string-level IV diagnostics for 25-year performance.",
        "desc_ru": "Почасовое моделирование генерации, сертифицированный крепёж и постринговая диагностика.",
        "svc_en": [("Yield & Shade Audit", "3D roof modeling and conservative 25-year payback calculations."), ("PV Commissioning", "Low-loss DC routing, surge arrestors, and grid-code compliance."), ("LFP Battery Racks", "Indoor or containerized storage cutting demand charges."), ("Preventive O&M", "Annual thermal drone scans and inverter firmware checks.")],
        "svc_ru": [("Энергоаудит", "3D-моделирование кровли и консервативный расчёт окупаемости."), ("Ввод СЭС", "Низкие потери DC, молниезащита и соответствие сетевым нормам."), ("Стойки LFP", "Сглаживание пиков потребления и резервирование."), ("Сервис и ТО", "Ежегодный тепловизионный осмотр и диагностика инверторов.")],
    },
    "press": {
        "email_prefix": "editorial",
        "pages": [("index", "Home", "Главная"), ("projects", "Editions", "Издания"), ("services", "Events", "Встречи"), ("journal", "Essays", "Эссе"), ("about", "Press", "Редакция"), ("contact", "Contact", "Контакты")],
        "categories": {"en": ["All", "Essays", "Monographs", "Fiction"], "ru": ["Все", "Эссе", "Монографии", "Проза"]},
        "h1": {
            "en": [
                "Thread-sewn books on craft, landscape, and urban history.",
                "Independent print editions typeset for calm evening reading.",
                "Small-run monographs printed on uncoated European paper.",
            ],
            "ru": [
                "Ниткошвейные издания о ремёслах, ландшафте и истории городов.",
                "Независимые книги, свёрстанные для спокойного вечернего чтения.",
                "Малотиражные монографии на матовой дизайнерской бумаге.",
            ],
        },
        "lead": {
            "en": "An independent editorial house publishing twelve carefully proofread non-fiction volumes and translated novellas each year.",
            "ru": "Независимое издательство, выпускающее двенадцать тщательно вычитанных книг нон-фикшн и переводных повестей в год.",
        },
        "roles": {"en": ["Publisher", "Senior Editor", "Book Designer", "Distribution"], "ru": ["Издатель", "Старший редактор", "Художник книги", "Распространение"]},
        "nouns_en": ["Northern Letters", "Stone & Tide", "Quiet Bridges", "Paper & Lead", "Winter Atlas", "Harbor Notes", "Field Monograph", "Night Train"],
        "nouns_ru": ["Северные письма", "Камень и прилив", "Тихие мосты", "Бумага и свинец", "Зимний атлас", "Заметки гавани", "Полевая монография", "Ночной поезд"],
        "desc_en": "Printed on 115 gsm uncoated cream paper with lay-flat sewn signatures and blind-debossed linen boards.",
        "desc_ru": "Матовая кремовая бумага 115 г/м², раскрывающийся ниткошвейный блок и тканевый переплёт.",
        "svc_en": [("Bookshop Distribution", "Direct wholesale supply to independent bookshops across 18 countries."), ("Evening Readings", "Monthly author talks, Q&A sessions, and small exhibitions."), ("Custom Monographs", "Editorial design and print supervision for museums and architects."), ("Backlist Archive", "Every title kept in print in numbered, lightly revised impressions.")],
        "svc_ru": [("Поставки в книжные", "Прямая работа с независимыми книжными магазинами."), ("Вечерние чтения", "Ежемесячные встречи с авторами и камерные выставки."), ("Заказные монографии", "Редактура и предпечатная подготовка для музеев и бюро."), ("Живой бэклист", "Поддерживаем тиражи всех изданий каталога.")],
    },
}


def procedural_hero_svg(seed: str, p: Dict[str, str], brand: str) -> str:
    """Генерирует уникальную процедурную SVG-композицию по seed (5 стилей)."""
    rng = _seeded_rng(seed, "hero-svg")
    acc, surf, surf0, ink, brd, muted = p["accent"], p["surface_alt"], p["surface"], p["ink"], p["border"], p["muted"]
    mode = rng.choice(["bauhaus", "topo", "isometric", "orbital", "bars"])

    elems: List[str] = [f'<rect width="560" height="380" rx="10" fill="{surf}"/>']
    if mode == "bauhaus":
        for _ in range(rng.randint(5, 8)):
            x, y = rng.randint(30, 440), rng.randint(30, 260)
            w, h = rng.randint(45, 150), rng.randint(45, 130)
            op = round(rng.uniform(0.14, 0.85), 2)
            fill = rng.choice([acc, surf0, ink])
            if rng.random() < 0.45:
                r = rng.randint(22, 68)
                elems.append(f'<circle cx="{x + r}" cy="{y + r}" r="{r}" fill="{fill}" opacity="{op}"/>')
            else:
                elems.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rng.choice([0, 4, 10])}" fill="{fill}" opacity="{op}" stroke="{brd}" stroke-opacity="0.5"/>')
        elems.append(f'<line x1="36" y1="316" x2="524" y2="316" stroke="{ink}" stroke-width="1.5" opacity="0.35"/>')
    elif mode == "topo":
        for i in range(6):
            y0 = 110 + i * 36
            c1, c2 = rng.randint(90, 220), rng.randint(310, 460)
            d1, d2 = rng.randint(-55, 55), rng.randint(-55, 55)
            op = round(0.18 + i * 0.11, 2)
            elems.append(f'<path d="M0,{y0} C{c1},{y0+d1} {c2},{y0+d2} 560,{y0-d1//2}" fill="none" stroke="{acc}" stroke-width="{round(1.4 + i*0.35,1)}" opacity="{op}"/>')
        for _ in range(4):
            cx, cy = rng.randint(80, 480), rng.randint(70, 280)
            elems.append(f'<circle cx="{cx}" cy="{cy}" r="{rng.randint(4, 14)}" fill="{acc}" opacity="0.75"/>')
    elif mode == "isometric":
        for i in range(4):
            bx = 85 + i * 100
            bh = rng.randint(80, 210)
            by = 300 - bh
            op = round(0.25 + i * 0.18, 2)
            elems.append(f'<polygon points="{bx},{by} {bx+42},{by-22} {bx+84},{by} {bx+42},{by+22}" fill="{surf0}" stroke="{ink}" stroke-opacity="0.3"/>')
            elems.append(f'<polygon points="{bx},{by} {bx+42},{by+22} {bx+42},{300} {bx},{278}" fill="{acc}" opacity="{op}"/>')
            elems.append(f'<polygon points="{bx+42},{by+22} {bx+84},{by} {bx+84},{278} {bx+42},{300}" fill="{ink}" opacity="0.14"/>')
    elif mode == "orbital":
        cx, cy = rng.randint(230, 330), rng.randint(155, 205)
        for r in (48, 86, 124, 162):
            elems.append(f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="none" stroke="{acc}" stroke-opacity="0.28" stroke-dasharray="{rng.choice(["", "5 5", "10 4"])}"/>')
        for _ in range(6):
            ang = rng.uniform(0, 6.28)
            dist = rng.choice([48, 86, 124])
            import math
            px, py = int(cx + dist * math.cos(ang)), int(cy + dist * math.sin(ang))
            elems.append(f'<circle cx="{px}" cy="{py}" r="{rng.randint(6, 16)}" fill="{acc}" opacity="{round(rng.uniform(0.45, 0.92), 2)}"/>')
        elems.append(f'<circle cx="{cx}" cy="{cy}" r="20" fill="{acc}"/>')
    else:  # bars
        for i in range(11):
            bx = 44 + i * 44
            bh = rng.randint(45, 225)
            op = round(rng.uniform(0.25, 0.9), 2)
            elems.append(f'<rect x="{bx}" y="{302 - bh}" width="26" height="{bh}" rx="4" fill="{acc}" opacity="{op}"/>')
        elems.append(f'<line x1="36" y1="306" x2="524" y2="306" stroke="{ink}" stroke-opacity="0.3" stroke-width="1.5"/>')

    code = hashlib.sha256(seed.encode()).hexdigest()[:6].upper()
    elems.append(f'<text x="36" y="352" font-size="11" fill="{muted}" font-family="monospace">{brand.upper()} · EDITION {code}</text>')
    return f'<svg viewBox="0 0 560 380" class="hero-art" role="img" aria-label="Abstract artwork">{"".join(elems)}</svg>'


def procedural_card_svg(seed: str, idx: int, p: Dict[str, str]) -> str:
    rng = _seeded_rng(seed, f"card-{idx}")
    acc, surf, ink = p["accent"], p["surface_alt"], p["ink"]
    parts = [f'<rect width="300" height="128" fill="{surf}"/>']
    for _ in range(3):
        op = round(rng.uniform(0.18, 0.78), 2)
        kind = rng.randint(0, 2)
        if kind == 0:
            parts.append(f'<circle cx="{rng.randint(40,260)}" cy="{rng.randint(24,104)}" r="{rng.randint(14,42)}" fill="{acc}" opacity="{op}"/>')
        elif kind == 1:
            parts.append(f'<rect x="{rng.randint(20,210)}" y="{rng.randint(16,74)}" width="{rng.randint(40,95)}" height="{rng.randint(22,64)}" rx="{rng.choice([0,4,10])}" fill="{rng.choice([acc, ink])}" opacity="{op}"/>')
        else:
            parts.append(f'<path d="M10,{rng.randint(30,110)} Q150,{rng.randint(10,115)} 290,{rng.randint(20,110)}" fill="none" stroke="{acc}" stroke-width="{rng.randint(2,5)}" opacity="{op}"/>')
    return f'<svg viewBox="0 0 300 128" class="card-thumb" aria-hidden="true">{"".join(parts)}</svg>'


def build_procedural_theme(seed: str) -> Dict[str, Any]:
    """Строит полностью уникальный детерминированный словарь темы по seed."""
    rng = _seeded_rng(seed, "theme")
    ind_key = rng.choice(list(INDUSTRIES.keys()))
    ind = INDUSTRIES[ind_key]

    brand = f"{rng.choice(BRAND_A)} {rng.choice(BRAND_B[ind_key])}"
    city_en, city_ru, addr_tpl, phone_tpl = rng.choice(CITIES)
    address = addr_tpl.format(n=rng.randint(8, 148))
    phone = phone_tpl.format(a=rng.randint(10, 95), b=rng.randint(10, 95), c=rng.randint(10, 95))
    est_year = rng.randint(2012, 2023)

    # Гармоничная палитра (светлая 68% / тёмная 32%) с гарантированным контрастом
    dark = rng.random() < 0.32
    hue = rng.random()
    if dark:
        bg = _hsl_hex(hue, rng.uniform(0.14, 0.28), rng.uniform(0.06, 0.10))
        surface = _hsl_hex(hue, rng.uniform(0.14, 0.26), rng.uniform(0.11, 0.15))
        surface_alt = _hsl_hex(hue, rng.uniform(0.14, 0.26), rng.uniform(0.16, 0.21))
        ink = _hsl_hex(hue, 0.12, 0.94)
        muted = _hsl_hex(hue, 0.14, 0.66)
        border = _hsl_hex(hue, 0.18, 0.24)
        accent_h = (hue + rng.choice([0.0, 0.08, 0.45, 0.55])) % 1.0
        accent = _hsl_hex(accent_h, rng.uniform(0.58, 0.82), rng.uniform(0.56, 0.66))
        accent_ink = "#0b0f17"
    else:
        bg = _hsl_hex(hue, rng.uniform(0.10, 0.24), rng.uniform(0.955, 0.98))
        surface = "#ffffff"
        surface_alt = _hsl_hex(hue, rng.uniform(0.12, 0.26), rng.uniform(0.90, 0.935))
        ink = _hsl_hex(hue, 0.18, 0.12)
        muted = _hsl_hex(hue, 0.12, 0.38)
        border = _hsl_hex(hue, 0.14, 0.83)
        accent_h = (hue + rng.choice([0.0, 0.06, 0.5])) % 1.0
        accent = _hsl_hex(accent_h, rng.uniform(0.45, 0.72), rng.uniform(0.30, 0.42))
        accent_ink = "#ffffff"

    font_head = rng.choice([
        "'Iowan Old Style', 'Palatino Linotype', Georgia, serif",
        "Georgia, 'Times New Roman', serif",
        "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif",
        "'SFMono-Regular', ui-monospace, Menlo, Consolas, monospace",
    ])
    radius = f"{rng.choice([3, 5, 8, 10, 14])}px"

    # Уникальная команда (4 человека)
    idxs = rng.sample(range(len(FIRST_NAMES_EN)), 4)
    lidxs = rng.sample(range(len(LAST_NAMES_EN)), 4)
    team_en = [(f"{FIRST_NAMES_EN[idxs[i]]} {LAST_NAMES_EN[lidxs[i]]}", ind["roles"]["en"][i]) for i in range(4)]
    team_ru = [(f"{FIRST_NAMES_RU[idxs[i]]} {LAST_NAMES_RU[lidxs[i]]}", ind["roles"]["ru"][i]) for i in range(4)]

    # Уникальные 6 карточек
    n_order = rng.sample(range(len(ind["nouns_en"])), 6)
    cats_en = ind["categories"]["en"][1:]
    cats_ru = ind["categories"]["ru"][1:]
    items_en, items_ru = [], []
    for i, ni in enumerate(n_order):
        c_idx = i % len(cats_en)
        yr = rng.choice([2024, 2025, 2026])
        code = f"#{rng.randint(10, 99)}"
        items_en.append((f"{rng.choice(BRAND_A)} {ind['nouns_en'][ni]}", cats_en[c_idx], f"{yr} · {code}", ind["desc_en"]))
        items_ru.append((f"{ind['nouns_ru'][ni]} {code}", cats_ru[c_idx], f"{yr} · {city_ru.split(',')[0]}", ind["desc_ru"]))

    services_en = [(f"0{i+1}", t, d) for i, (t, d) in enumerate(ind["svc_en"])]
    services_ru = [(f"0{i+1}", t, d) for i, (t, d) in enumerate(ind["svc_ru"])]

    widget = rng.choice(["filter", "faq"])
    if widget == "faq":
        articles_en = [
            (f"How does {brand} approach new commissions?", f"Every engagement begins with a short scoping call and written timeline from our {city_en.split(',')[0]} team.", ""),
            ("What are typical lead times?", f"Standard deliveries take {rng.randint(2, 6)}–{rng.randint(7, 10)} weeks depending on seasonal workload.", ""),
            ("Do you work with international clients?", "Yes, we collaborate with partners across Europe and ship documented deliverables worldwide.", ""),
            ("Where are materials and components sourced?", "We prioritize regional European suppliers with transparent documentation and verifiable longevity.", ""),
        ]
        articles_ru = [
            (f"Как начать работу с {brand}?", "Начинаем с короткого брифа, оценки сроков и прозрачной сметы до старта работ.", ""),
            ("Какие стандартные сроки?", f"Обычный цикл занимает {rng.randint(2, 6)}–{rng.randint(7, 10)} недель в зависимости от объёма.", ""),
            ("Работаете ли с международными заказчиками?", "Да, мы сотрудничаем с командами по всей Европе и отправляем заказы по миру.", ""),
            ("Откуда поступают материалы?", "Используем проверенных региональных поставщиков с понятным происхождением сырья.", ""),
        ]
    else:
        today = dt.datetime.now(dt.timezone.utc)
        dates = [(today - dt.timedelta(days=d)).strftime("%Y-%m-%d") for d in (14, 52, 108)]
        articles_en = [
            (dates[0], f"Field notes from our {city_en.split(',')[0]} studio ({est_year}–2026)", ind["desc_en"]),
            (dates[1], f"Material longevity benchmarks across {rng.randint(12, 48)} completed works", ind["lead"]["en"]),
            (dates[2], "Why calm documentation outlasts noisy marketing", f"Lessons learned at {brand} over {2026 - est_year} years of independent practice."),
        ]
        articles_ru = [
            (dates[0], f"Заметки из мастерской в г. {city_ru.split(',')[0]} ({est_year}–2026)", ind["desc_ru"]),
            (dates[1], f"Итоги наблюдений по {rng.randint(12, 48)} реализованным проектам", ind["lead"]["ru"]),
            (dates[2], "Почему понятная документация важнее громкого маркетинга", f"Опыт {brand} за {2026 - est_year} лет независимой практики."),
        ]

    stats_en = [
        (f"{rng.randint(24, 180)}+", "Completed works"),
        (f"{2026 - est_year} yrs", "In practice"),
        (f"{rng.randint(96, 99)}.{rng.randint(1, 9)}%", "Reliability"),
        (f"{rng.randint(4, 14)}", "Specialists"),
    ]
    stats_ru = [
        (f"{rng.randint(24, 180)}+", "Реализовано"),
        (f"{2026 - est_year} лет", "В работе"),
        (f"{rng.randint(96, 99)}.{rng.randint(1, 9)}%", "Надёжность"),
        (f"{rng.randint(4, 14)}", "Специалистов"),
    ]

    h1_idx = rng.randrange(len(ind["h1"]["en"]))
    return {
        "brand": brand,
        "city": {"en": city_en, "ru": city_ru},
        "address": address,
        "phone": phone,
        "email_prefix": ind["email_prefix"],
        "summary": {
            "en": f"Procedurally generated {ind_key} site ({brand})",
            "ru": f"Процедурный сайт ({brand}, {city_ru})",
        },
        "palette": {
            "bg": bg,
            "surface": surface,
            "surface_alt": surface_alt,
            "ink": ink,
            "muted": muted,
            "accent": accent,
            "accent_ink": accent_ink,
            "border": border,
            "font_head": font_head,
            "font_body": "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif",
            "radius": radius,
        },
        "hero_style": f"procedural:{seed}",
        "procedural_seed": seed,
        "hero_flip": rng.random() < 0.45,
        "widget": widget,
        "pages": ind["pages"],
        "copy": {
            "en": {
                "eyebrow": f"{brand} · {city_en} · Est. {est_year}",
                "h1": ind["h1"]["en"][h1_idx],
                "lead": ind["lead"]["en"],
                "cta1": f"Explore {ind['pages'][1][1].lower()}",
                "cta2": "Get in touch",
                "stats": stats_en,
                "categories": ind["categories"]["en"],
                "items": items_en,
                "services": services_en,
                "articles": articles_en,
                "about_text": f"{brand} is an independent team based in {city_en}, founded in {est_year}. {ind['lead']['en']}",
                "team": team_en,
            },
            "ru": {
                "eyebrow": f"{brand} · {city_ru} · Осн. {est_year}",
                "h1": ind["h1"]["ru"][h1_idx],
                "lead": ind["lead"]["ru"],
                "cta1": "Смотреть каталог",
                "cta2": "Связаться с нами",
                "stats": stats_ru,
                "categories": ind["categories"]["ru"],
                "items": items_ru,
                "services": services_ru,
                "articles": articles_ru,
                "about_text": f"{brand} — независимая команда из г. {city_ru.split(',')[0]}, основанная в {est_year} году. {ind['lead']['ru']}",
                "team": team_ru,
            },
        },
    }
