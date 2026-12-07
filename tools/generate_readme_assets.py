#!/usr/bin/env python3
"""
tools/generate_readme_assets.py — генератор чистых векторных иллюстраций (SVG)
для README.md (docs/images/):
  1. banner.svg          — шапка проекта
  2. architecture.svg    — схема разделения TCP/UDP 443 + HTTP/3 masquerade + каскад
  3. routing.svg         — маршрутизация MAX (BLOCK везде) и РФ (DIRECT клиент / BLOCK сервер)
  4. fail2ban-flow.svg   — прогрессивная схема банов 404 -> 429 -> 503 -> 7d Recidive
  5. decoys-gallery.svg  — автогенерируемая галерея превью всех 16 сайтов-заглушек
"""

from __future__ import annotations

import html
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import generate_decoys as gd  # noqa: E402

OUT_DIR = ROOT / "docs" / "images"


def write_banner() -> None:
    n_themes = len(gd.THEMES)
    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 320" width="1200" height="320" role="img" aria-label="easy-remna banner">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#0b1020"/>
      <stop offset="55%" stop-color="#111936"/>
      <stop offset="100%" stop-color="#0e2238"/>
    </linearGradient>
    <linearGradient id="acc" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0%" stop-color="#38bdf8"/>
      <stop offset="50%" stop-color="#818cf8"/>
      <stop offset="100%" stop-color="#34d399"/>
    </linearGradient>
    <pattern id="dots" width="28" height="28" patternUnits="userSpaceOnUse">
      <circle cx="2" cy="2" r="1.2" fill="#94a3b8" opacity="0.14"/>
    </pattern>
  </defs>
  <rect width="1200" height="320" rx="18" fill="url(#bg)"/>
  <rect width="1200" height="320" rx="18" fill="url(#dots)"/>
  <circle cx="1050" cy="60" r="180" fill="#38bdf8" opacity="0.08"/>
  <circle cx="960" cy="290" r="150" fill="#34d399" opacity="0.07"/>

  <!-- Left brand block -->
  <rect x="56" y="48" width="12" height="106" rx="6" fill="url(#acc)"/>
  <text x="88" y="106" font-family="system-ui,-apple-system,Segoe UI,Roboto,sans-serif" font-size="56" font-weight="800" fill="#f8fafc" letter-spacing="-1.5">easy-remna</text>
  <text x="88" y="144" font-family="system-ui,-apple-system,Segoe UI,Roboto,sans-serif" font-size="21" fill="#cbd5e1">Автоустановщик и менеджер Remnawave v3+ · Запуск в 1 клик</text>

  <!-- Feature pills -->
  <g font-family="ui-monospace,SFMono-Regular,Menlo,monospace" font-size="13.5" font-weight="600">
    <rect x="88" y="176" width="186" height="34" rx="17" fill="#1e293b" stroke="#38bdf8" stroke-opacity="0.55"/>
    <text x="181" y="198" text-anchor="middle" fill="#7dd3fc">XHTTP + Hysteria2</text>

    <rect x="288" y="176" width="132" height="34" rx="17" fill="#1e293b" stroke="#f87171" stroke-opacity="0.55"/>
    <text x="354" y="198" text-anchor="middle" fill="#fca5a5">No Reality</text>

    <rect x="434" y="176" width="188" height="34" rx="17" fill="#1e293b" stroke="#34d399" stroke-opacity="0.55"/>
    <text x="528" y="198" text-anchor="middle" fill="#6ee7b7">{n_themes} HTTP/3 Decoys</text>

    <rect x="636" y="176" width="182" height="34" rx="17" fill="#1e293b" stroke="#fbbf24" stroke-opacity="0.55"/>
    <text x="727" y="198" text-anchor="middle" fill="#fde68a">404 → 429 → 503</text>

    <rect x="88" y="222" width="170" height="34" rx="17" fill="#1e293b" stroke="#a78bfa" stroke-opacity="0.55"/>
    <text x="173" y="244" text-anchor="middle" fill="#c4b5fd">Cascade / Bridge</text>

    <rect x="272" y="222" width="188" height="34" rx="17" fill="#1e293b" stroke="#38bdf8" stroke-opacity="0.45"/>
    <text x="366" y="244" text-anchor="middle" fill="#bae6fd">Whitelist / Anti-DPI</text>

    <rect x="474" y="222" width="174" height="34" rx="17" fill="#1e293b" stroke="#34d399" stroke-opacity="0.45"/>
    <text x="561" y="244" text-anchor="middle" fill="#a7f3d0">MAX Block + RU</text>

    <rect x="662" y="222" width="156" height="34" rx="17" fill="#1e293b" stroke="#94a3b8" stroke-opacity="0.45"/>
    <text x="740" y="244" text-anchor="middle" fill="#e2e8f0">Auto-Randomize</text>
  </g>

  <!-- Right mini terminal preview -->
  <rect x="858" y="54" width="292" height="212" rx="12" fill="#060913" stroke="#334155" stroke-width="1.5"/>
  <circle cx="880" cy="76" r="5" fill="#ef4444"/><circle cx="898" cy="76" r="5" fill="#f59e0b"/><circle cx="916" cy="76" r="5" fill="#22c55e"/>
  <text x="938" y="80" font-family="ui-monospace,monospace" font-size="11" fill="#64748b">vps — sudo easy-remna</text>
  <line x1="858" y1="94" x2="1150" y2="94" stroke="#1e293b"/>
  <g font-family="ui-monospace,SFMono-Regular,Menlo,monospace" font-size="11.5">
    <text x="876" y="120" fill="#38bdf8">$ curl -fsSL .../install.sh |</text>
    <text x="892" y="138" fill="#38bdf8">sudo bash</text>
    <text x="876" y="166" fill="#94a3b8">[ 8/10] ████████████████░░░░</text>
    <text x="876" y="190" fill="#34d399">✓ SSL Let's Encrypt ECDSA</text>
    <text x="876" y="210" fill="#34d399">✓ XHTTP + Hy2 (HTTP/3 OK)</text>
    <text x="876" y="230" fill="#34d399">✓ UFW: 22, 80, 443 only</text>
    <text x="876" y="250" fill="#fbbf24">★ Готово за 2 мин 12 сек!</text>
  </g>
</svg>
"""
    (OUT_DIR / "banner.svg").write_text(svg, encoding="utf-8")


def write_architecture() -> None:
    svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1160 520" width="1160" height="520" role="img" aria-label="Port 443 TCP/UDP architecture and cascade diagram">
  <defs>
    <marker id="arr-b" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">
      <path d="M0,1 L10,5 L0,9 z" fill="#38bdf8"/>
    </marker>
    <marker id="arr-g" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">
      <path d="M0,1 L10,5 L0,9 z" fill="#34d399"/>
    </marker>
    <marker id="arr-p" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">
      <path d="M0,1 L10,5 L0,9 z" fill="#a78bfa"/>
    </marker>
    <marker id="arr-y" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">
      <path d="M0,1 L10,5 L0,9 z" fill="#fbbf24"/>
    </marker>
  </defs>

  <rect width="1160" height="520" rx="16" fill="#0d1117"/>
  <text x="36" y="42" font-family="system-ui,-apple-system,sans-serif" font-size="21" font-weight="700" fill="#f8fafc">Архитектура разделения порта 443 (TCP + UDP) и каскада</text>
  <text x="36" y="64" font-family="system-ui,-apple-system,sans-serif" font-size="13" fill="#94a3b8">Наружу открыты ТОЛЬКО 22/TCP (SSH), 80/TCP (ACME → 301), 443/TCP и 443/UDP · DOCKER-USER закрыт · Без Reality</text>

  <!-- Internet / Client Box -->
  <rect x="34" y="190" width="176" height="140" rx="12" fill="#161b22" stroke="#30363d" stroke-width="1.5"/>
  <text x="122" y="226" text-anchor="middle" font-family="system-ui,sans-serif" font-size="16" font-weight="700" fill="#f8fafc">Интернет</text>
  <text x="122" y="250" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11.5" fill="#7dd3fc">Браузеры / DPI</text>
  <text x="122" y="270" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11.5" fill="#6ee7b7">VPN-клиенты</text>
  <text x="122" y="294" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11" fill="#fbbf24">UFW + fail2ban</text>
  <text x="122" y="312" text-anchor="middle" font-family="ui-monospace,monospace" font-size="10.5" fill="#94a3b8">(80, 443 only)</text>

  <!-- TCP 443 Nginx -->
  <rect x="278" y="92" width="236" height="202" rx="12" fill="#111d2e" stroke="#38bdf8" stroke-width="1.8"/>
  <text x="396" y="122" text-anchor="middle" font-family="system-ui,sans-serif" font-size="16" font-weight="700" fill="#7dd3fc">Nginx · TCP 443</text>
  <text x="396" y="142" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11" fill="#94a3b8">TLS 1.2/1.3 · HTTP/2 · gzip</text>
  <text x="396" y="159" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11" fill="#94a3b8">Alt-Svc: h3=":443" · Real-IP</text>
  <line x1="296" y1="173" x2="496" y2="173" stroke="#1e3a5f"/>
  <g font-family="ui-monospace,monospace" font-size="11.5" fill="#e2e8f0">
    <text x="296" y="196">• /  → Сайт-заглушка (no auth)</text>
    <text x="296" y="217">• /xhttp → grpc_pass unix sock</text>
    <text x="296" y="238">• /cdn   → HTTP/1.1 packet-up</text>
    <text x="296" y="259">• &lt;rand1&gt; → Cookie-gate Panel</text>
    <text x="296" y="280">• &lt;rand2&gt; → Subscription Page</text>
  </g>

  <!-- UDP 443 Hysteria2 -->
  <rect x="278" y="324" width="236" height="152" rx="12" fill="#102520" stroke="#34d399" stroke-width="1.8"/>
  <text x="396" y="354" text-anchor="middle" font-family="system-ui,sans-serif" font-size="16" font-weight="700" fill="#6ee7b7">Hysteria2 · UDP 443</text>
  <text x="396" y="374" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11" fill="#94a3b8">Xray-core native QUIC / h3</text>
  <line x1="296" y1="388" x2="496" y2="388" stroke="#1b4332"/>
  <g font-family="ui-monospace,monospace" font-size="11.5" fill="#e2e8f0">
    <text x="296" y="412">• Авторизован → Прокси Xray</text>
    <text x="296" y="434">• Браузер/DPI → HTTP/3 masq</text>
    <text x="310" y="454" fill="#6ee7b7">→ 127.0.0.1:8088 (Decoy)</text>
  </g>

  <!-- Right Services Column (127.0.0.1) -->
  <!-- Decoy -->
  <rect x="590" y="92" width="246" height="72" rx="10" fill="#161b22" stroke="#64748b" stroke-width="1.4"/>
  <text x="713" y="119" text-anchor="middle" font-family="system-ui,sans-serif" font-size="14.5" font-weight="700" fill="#f8fafc">16 Сайтов-заглушек</text>
  <text x="713" y="140" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11" fill="#94a3b8">/var/www/decoy · HTTPS + HTTP/3</text>
  <text x="713" y="156" text-anchor="middle" font-family="ui-monospace,monospace" font-size="10.5" fill="#6ee7b7">6 стр. + 404/429/503 · 0 CDN</text>

  <!-- Remnawave Panel + Sub -->
  <rect x="590" y="182" width="246" height="92" rx="10" fill="#1a1730" stroke="#a78bfa" stroke-width="1.5"/>
  <text x="713" y="208" text-anchor="middle" font-family="system-ui,sans-serif" font-size="14.5" font-weight="700" fill="#c4b5fd">Remnawave v3 Stack</text>
  <text x="713" y="229" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11" fill="#e2e8f0">Panel :3000 · SubPage :3010</text>
  <text x="713" y="248" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11" fill="#94a3b8">PostgreSQL 18 · Valkey 9</text>
  <text x="713" y="264" text-anchor="middle" font-family="ui-monospace,monospace" font-size="10.5" fill="#fbbf24">Только 127.0.0.1 (закрыто UFW)</text>

  <!-- Remnanode Xray -->
  <rect x="590" y="294" width="246" height="108" rx="10" fill="#102520" stroke="#34d399" stroke-width="1.6"/>
  <text x="713" y="320" text-anchor="middle" font-family="system-ui,sans-serif" font-size="14.5" font-weight="700" fill="#6ee7b7">Remnanode (Xray-core)</text>
  <text x="713" y="341" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11" fill="#e2e8f0">XHTTP sock + Hy2 UDP 443</text>
  <text x="713" y="360" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11" fill="#fca5a5">BLOCK: MAX + РФ + Metadata</text>
  <text x="713" y="379" text-anchor="middle" font-family="ui-monospace,monospace" font-size="10.5" fill="#94a3b8">Автообновление + SHA256 откат</text>

  <!-- Loopback 8088 -->
  <rect x="590" y="420" width="246" height="56" rx="10" fill="#161b22" stroke="#38bdf8" stroke-dasharray="5 3"/>
  <text x="713" y="445" text-anchor="middle" font-family="ui-monospace,monospace" font-size="12" font-weight="700" fill="#7dd3fc">Nginx 127.0.0.1:8088</text>
  <text x="713" y="464" text-anchor="middle" font-family="ui-monospace,monospace" font-size="10.5" fill="#94a3b8">HTTP/3 masquerade → тот же Decoy</text>

  <!-- Far Right: Internet / Cascade Exit -->
  <rect x="908" y="286" width="218" height="124" rx="12" fill="#1d1829" stroke="#fbbf24" stroke-width="1.6"/>
  <text x="1017" y="315" text-anchor="middle" font-family="system-ui,sans-serif" font-size="15" font-weight="700" fill="#fde68a">Выход / Каскад</text>
  <text x="1017" y="338" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11" fill="#e2e8f0">Single: DIRECT → Интернет</text>
  <line x1="924" y1="350" x2="1110" y2="350" stroke="#3b334f"/>
  <text x="1017" y="370" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11" fill="#c4b5fd">Cascade: Entry → Exit</text>
  <text x="1017" y="388" text-anchor="middle" font-family="ui-monospace,monospace" font-size="10.5" fill="#94a3b8">XHTTP+TLS / Hy2 + fragment</text>
  <text x="1017" y="403" text-anchor="middle" font-family="ui-monospace,monospace" font-size="10.5" fill="#6ee7b7">leastPing / leastLoad</text>

  <!-- Arrows -->
  <path d="M210,232 L274,185" fill="none" stroke="#38bdf8" stroke-width="2.2" marker-end="url(#arr-b)"/>
  <text x="226" y="192" font-family="ui-monospace,monospace" font-size="11" font-weight="700" fill="#7dd3fc">TCP 443</text>

  <path d="M210,285 L274,385" fill="none" stroke="#34d399" stroke-width="2.2" marker-end="url(#arr-g)"/>
  <text x="218" y="355" font-family="ui-monospace,monospace" font-size="11" font-weight="700" fill="#6ee7b7">UDP 443</text>

  <path d="M514,132 L586,128" fill="none" stroke="#38bdf8" stroke-width="1.8" marker-end="url(#arr-b)"/>
  <path d="M514,228 L586,228" fill="none" stroke="#a78bfa" stroke-width="1.8" marker-end="url(#arr-p)"/>
  <path d="M514,274 L586,326" fill="none" stroke="#34d399" stroke-width="1.8" marker-end="url(#arr-g)"/>
  <path d="M514,376 L586,356" fill="none" stroke="#34d399" stroke-width="1.8" marker-end="url(#arr-g)"/>
  <path d="M514,448 L586,448" fill="none" stroke="#38bdf8" stroke-width="1.8" stroke-dasharray="5 3" marker-end="url(#arr-b)"/>
  <path d="M836,348 L904,348" fill="none" stroke="#fbbf24" stroke-width="2.2" marker-end="url(#arr-y)"/>
</svg>
"""
    (OUT_DIR / "architecture.svg").write_text(svg, encoding="utf-8")


def write_routing() -> None:
    svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1160 330" width="1160" height="330" role="img" aria-label="MAX and Russian services routing matrix">
  <rect width="1160" height="330" rx="16" fill="#0d1117"/>
  <text x="36" y="42" font-family="system-ui,-apple-system,sans-serif" font-size="20" font-weight="700" fill="#f8fafc">Маршрутизация трафика: Клиент vs Сервер</text>
  <text x="36" y="64" font-family="system-ui,-apple-system,sans-serif" font-size="13" fill="#94a3b8">Единый источник правил: config/routing-lists.json · Шаблоны: Xray JSON, Sing-box 1.12+, Mihomo YAML, Happ deep-link</text>

  <!-- Client Card -->
  <rect x="36" y="86" width="530" height="214" rx="12" fill="#161b22" stroke="#38bdf8" stroke-width="1.6"/>
  <text x="60" y="116" font-family="system-ui,sans-serif" font-size="16" font-weight="700" fill="#7dd3fc">На клиенте (подписка)</text>

  <rect x="58" y="132" width="486" height="34" rx="7" fill="#2a1215" stroke="#ef4444" stroke-opacity="0.7"/>
  <text x="72" y="154" font-family="ui-monospace,monospace" font-size="12.5" font-weight="700" fill="#fca5a5">#1  MAX (max.ru, oneme.ru, okcdn)</text>
  <text x="530" y="154" text-anchor="end" font-family="ui-monospace,monospace" font-size="12.5" font-weight="700" fill="#f87171">BLOCK + DNS 0.0.0.0</text>

  <rect x="58" y="174" width="486" height="34" rx="7" fill="#10261e" stroke="#34d399" stroke-opacity="0.55"/>
  <text x="72" y="196" font-family="ui-monospace,monospace" font-size="12.5" fill="#d1fae5">#2  LAN / Private (geoip:private)</text>
  <text x="530" y="196" text-anchor="end" font-family="ui-monospace,monospace" font-size="12.5" font-weight="700" fill="#34d399">DIRECT</text>

  <rect x="58" y="216" width="486" height="34" rx="7" fill="#10261e" stroke="#34d399" stroke-opacity="0.55"/>
  <text x="72" y="238" font-family="ui-monospace,monospace" font-size="12.5" fill="#d1fae5">#3  РФ (.ru/.рф, geosite-ru, geoip:ru)</text>
  <text x="530" y="238" text-anchor="end" font-family="ui-monospace,monospace" font-size="12.5" font-weight="700" fill="#34d399">DIRECT (минуя VPN)</text>

  <rect x="58" y="258" width="486" height="30" rx="7" fill="#122138" stroke="#38bdf8" stroke-opacity="0.55"/>
  <text x="72" y="278" font-family="ui-monospace,monospace" font-size="12.5" fill="#e0f2fe">#4  Весь остальной трафик</text>
  <text x="530" y="278" text-anchor="end" font-family="ui-monospace,monospace" font-size="12.5" font-weight="700" fill="#38bdf8">PROXY (XHTTP / Hy2)</text>

  <!-- Server Card -->
  <rect x="594" y="86" width="530" height="214" rx="12" fill="#161b22" stroke="#a78bfa" stroke-width="1.6"/>
  <text x="618" y="116" font-family="system-ui,sans-serif" font-size="16" font-weight="700" fill="#c4b5fd">На сервере (Xray-core / Remnanode)</text>

  <rect x="616" y="132" width="486" height="34" rx="7" fill="#2a1215" stroke="#ef4444" stroke-opacity="0.7"/>
  <text x="630" y="154" font-family="ui-monospace,monospace" font-size="12.5" font-weight="700" fill="#fca5a5">#1  MAX (max.ru, oneme.ru, okcdn)</text>
  <text x="1088" y="154" text-anchor="end" font-family="ui-monospace,monospace" font-size="12.5" font-weight="700" fill="#f87171">BLOCK (blackhole)</text>

  <rect x="616" y="174" width="486" height="34" rx="7" fill="#2b1b12" stroke="#f59e0b" stroke-opacity="0.65"/>
  <text x="630" y="196" font-family="ui-monospace,monospace" font-size="12.5" fill="#fde68a">#2  Private + Cloud Metadata + Torrent</text>
  <text x="1088" y="196" text-anchor="end" font-family="ui-monospace,monospace" font-size="12.5" font-weight="700" fill="#fbbf24">BLOCK (anti-SSRF)</text>

  <rect x="616" y="216" width="486" height="34" rx="7" fill="#2a1215" stroke="#ef4444" stroke-opacity="0.7"/>
  <text x="630" y="238" font-family="ui-monospace,monospace" font-size="12.5" fill="#fca5a5">#3  РФ (домены + ru-geosite + geoip:ru)</text>
  <text x="1088" y="238" text-anchor="end" font-family="ui-monospace,monospace" font-size="12.5" font-weight="700" fill="#f87171">BLOCK (blackhole)</text>

  <rect x="616" y="258" width="486" height="30" rx="7" fill="#1a1730" stroke="#a78bfa" stroke-opacity="0.6"/>
  <text x="630" y="278" font-family="ui-monospace,monospace" font-size="12.5" fill="#ede9fe">#4  Мировой трафик</text>
  <text x="1088" y="278" text-anchor="end" font-family="ui-monospace,monospace" font-size="12.5" font-weight="700" fill="#c4b5fd">DIRECT / Cascade Exit</text>
</svg>
"""
    (OUT_DIR / "routing.svg").write_text(svg, encoding="utf-8")


def write_fail2ban_flow() -> None:
    svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1160 220" width="1160" height="220" role="img" aria-label="Progressive fail2ban 404 to 429 to 503 ban escalation">
  <defs>
    <marker id="arr-w" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto">
      <path d="M0,1 L10,5 L0,9 z" fill="#94a3b8"/>
    </marker>
  </defs>
  <rect width="1160" height="220" rx="16" fill="#0d1117"/>
  <text x="36" y="40" font-family="system-ui,-apple-system,sans-serif" font-size="19" font-weight="700" fill="#f8fafc">Прогрессивная защита от перебора: 404 → 429 → 503 → Recidive (TCP + UDP)</text>

  <!-- Stage 1 -->
  <rect x="36" y="64" width="236" height="122" rx="10" fill="#172033" stroke="#38bdf8" stroke-width="1.5"/>
  <text x="54" y="92" font-family="ui-monospace,monospace" font-size="15" font-weight="800" fill="#7dd3fc">1 · HTTP 404</text>
  <text x="54" y="114" font-family="system-ui,sans-serif" font-size="12.5" fill="#e2e8f0">Перебор страниц / путей</text>
  <text x="54" y="136" font-family="ui-monospace,monospace" font-size="11.5" fill="#94a3b8">15 хитов / 1 мин</text>
  <text x="54" y="156" font-family="ui-monospace,monospace" font-size="12" font-weight="700" fill="#38bdf8">Бан: 15 мин (×2)</text>
  <text x="54" y="174" font-family="ui-monospace,monospace" font-size="10.5" fill="#64748b">+ эскалация 404 → 503</text>

  <!-- Stage 2 -->
  <rect x="318" y="64" width="236" height="122" rx="10" fill="#261f12" stroke="#f59e0b" stroke-width="1.5"/>
  <text x="336" y="92" font-family="ui-monospace,monospace" font-size="15" font-weight="800" fill="#fde68a">2 · HTTP 429</text>
  <text x="336" y="114" font-family="system-ui,sans-serif" font-size="12.5" fill="#e2e8f0">Срабатывание limit_req</text>
  <text x="336" y="136" font-family="ui-monospace,monospace" font-size="11.5" fill="#94a3b8">8 хитов / 1 мин</text>
  <text x="336" y="156" font-family="ui-monospace,monospace" font-size="12" font-weight="700" fill="#fbbf24">Бан: 1 час (×2)</text>
  <text x="336" y="174" font-family="ui-monospace,monospace" font-size="10.5" fill="#64748b">+ chain 404+429+503 (2ч)</text>

  <!-- Stage 3 -->
  <rect x="600" y="64" width="236" height="122" rx="10" fill="#2a1615" stroke="#f97316" stroke-width="1.5"/>
  <text x="618" y="92" font-family="ui-monospace,monospace" font-size="15" font-weight="800" fill="#fdba74">3 · HTTP 503</text>
  <text x="618" y="114" font-family="system-ui,sans-serif" font-size="12.5" fill="#e2e8f0">Флуд 404 / limit_conn</text>
  <text x="618" y="136" font-family="ui-monospace,monospace" font-size="11.5" fill="#94a3b8">5 хитов / 2 мин</text>
  <text x="618" y="156" font-family="ui-monospace,monospace" font-size="12" font-weight="700" fill="#fb923c">Бан: 6 часов (×2)</text>
  <text x="618" y="174" font-family="ui-monospace,monospace" font-size="10.5" fill="#64748b">Сканеры .env/.git → 24ч</text>

  <!-- Stage 4 -->
  <rect x="882" y="64" width="242" height="122" rx="10" fill="#2d1118" stroke="#ef4444" stroke-width="1.8"/>
  <text x="900" y="92" font-family="ui-monospace,monospace" font-size="15" font-weight="800" fill="#fca5a5">4 · RECIDIVE</text>
  <text x="900" y="114" font-family="system-ui,sans-serif" font-size="12.5" fill="#e2e8f0">Повторные баны в логе</text>
  <text x="900" y="136" font-family="ui-monospace,monospace" font-size="11.5" fill="#94a3b8">3 бана за 24 часа</text>
  <text x="900" y="156" font-family="ui-monospace,monospace" font-size="12" font-weight="700" fill="#f87171">Бан: 7 ДНЕЙ (DROP)</text>
  <text x="900" y="174" font-family="ui-monospace,monospace" font-size="10.5" fill="#94a3b8">Блокирует TCP + UDP 443</text>

  <line x1="272" y1="125" x2="314" y2="125" stroke="#94a3b8" stroke-width="2" marker-end="url(#arr-w)"/>
  <line x1="554" y1="125" x2="596" y2="125" stroke="#94a3b8" stroke-width="2" marker-end="url(#arr-w)"/>
  <line x1="836" y1="125" x2="878" y2="125" stroke="#94a3b8" stroke-width="2" marker-end="url(#arr-w)"/>
</svg>
"""
    (OUT_DIR / "fail2ban-flow.svg").write_text(svg, encoding="utf-8")


def write_decoys_gallery() -> None:
    themes = list(gd.THEMES.items())
    cols = 4
    rows = (len(themes) + cols - 1) // cols
    card_w, card_h = 266, 152
    gap_x, gap_y = 18, 18
    pad_x, pad_top, pad_bot = 28, 76, 26
    total_w = pad_x * 2 + cols * card_w + (cols - 1) * gap_x
    total_h = pad_top + rows * card_h + (rows - 1) * gap_y + pad_bot

    parts = [
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {total_w} {total_h}" width="{total_w}" height="{total_h}" role="img" aria-label="Gallery of {len(themes)} multi-page decoy websites">',
        f'  <rect width="{total_w}" height="{total_h}" rx="16" fill="#0d1117"/>',
        f'  <text x="{pad_x}" y="38" font-family="system-ui,-apple-system,sans-serif" font-size="20" font-weight="700" fill="#f8fafc">Галерея {len(themes)} многостраничных сайтов-заглушек (EN / RU · 0 внешних CDN)</text>',
        f'  <text x="{pad_x}" y="58" font-family="system-ui,-apple-system,sans-serif" font-size="12.5" fill="#94a3b8">Каждый вариант: 6 страниц + privacy + 404/429/503 + sitemap.xml + интерактивные фильтры / калькуляторы / FAQ / расписание</text>',
    ]

    for idx, (tid, t) in enumerate(themes):
        r, c = divmod(idx, cols)
        x = pad_x + c * (card_w + gap_x)
        y = pad_top + r * (card_h + gap_y)
        p = t["palette"]
        brand = html.escape(t["brand"])
        city = html.escape(t["city"]["en"])
        widget = t.get("widget", "filter")
        badge = {
            "coffee_calc": "Calc",
            "solar_calc": "Calc",
            "bike_calc": "Calc",
            "faq": "FAQ",
            "schedule": "Schedule",
            "filter": "Filter",
        }.get(widget, "Multi")

        parts.append(f'  <g transform="translate({x},{y})">')
        parts.append(f'    <rect width="{card_w}" height="{card_h}" rx="10" fill="{p["bg"]}" stroke="{p["border"]}" stroke-width="1.5"/>')
        # Mini browser topbar
        parts.append(f'    <path d="M0,10 Q0,0 10,0 L{card_w-10},0 Q{card_w},0 {card_w},10 L{card_w},24 L0,24 Z" fill="{p["surface_alt"]}"/>')
        parts.append(f'    <circle cx="14" cy="12" r="3" fill="{p["muted"]}" opacity="0.55"/><circle cx="25" cy="12" r="3" fill="{p["muted"]}" opacity="0.55"/><circle cx="36" cy="12" r="3" fill="{p["muted"]}" opacity="0.55"/>')
        parts.append(f'    <text x="{card_w-10}" y="15.5" text-anchor="end" font-family="ui-monospace,monospace" font-size="9.5" fill="{p["muted"]}">{html.escape(tid)}</text>')

        # Brand mark + headline
        parts.append(f'    <rect x="14" y="34" width="16" height="16" rx="3" fill="{p["accent"]}"/>')
        parts.append(f'    <text x="37" y="46" font-family="system-ui,sans-serif" font-size="13" font-weight="700" fill="{p["ink"]}">{brand}</text>')
        parts.append(f'    <text x="14" y="65" font-family="system-ui,sans-serif" font-size="10.5" fill="{p["muted"]}">{city}</text>')

        # Mini hero layout mock
        parts.append(f'    <rect x="14" y="76" width="128" height="8" rx="3" fill="{p["ink"]}" opacity="0.75"/>')
        parts.append(f'    <rect x="14" y="90" width="104" height="6" rx="3" fill="{p["muted"]}" opacity="0.45"/>')
        parts.append(f'    <rect x="14" y="106" width="54" height="16" rx="4" fill="{p["accent"]}"/>')
        parts.append(f'    <rect x="156" y="72" width="96" height="50" rx="6" fill="{p["surface_alt"]}" stroke="{p["border"]}"/>')
        parts.append(f'    <circle cx="182" cy="97" r="13" fill="{p["accent"]}" opacity="0.8"/>')
        parts.append(f'    <rect x="202" y="84" width="38" height="26" rx="3" fill="{p["accent"]}" opacity="0.28"/>')

        # Bottom mini cards + widget pill
        parts.append(f'    <text x="14" y="140" font-family="ui-monospace,monospace" font-size="9.5" fill="{p["muted"]}">#{idx+1:02d} · 6 pages + 404/429/503</text>')
        parts.append(f'    <rect x="{card_w-56}" y="128" width="44" height="16" rx="8" fill="{p["accent"]}" opacity="0.18"/>')
        parts.append(f'    <text x="{card_w-34}" y="139.5" text-anchor="middle" font-family="ui-monospace,monospace" font-size="9" font-weight="700" fill="{p["accent"]}">{badge}</text>')
        parts.append('  </g>')

    parts.append("</svg>\n")
    (OUT_DIR / "decoys-gallery.svg").write_text("\n".join(parts), encoding="utf-8")


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    write_banner()
    write_architecture()
    write_routing()
    write_fail2ban_flow()
    write_decoys_gallery()
    print(f"Generated 5 SVG assets in {OUT_DIR} (themes={len(gd.THEMES)})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
