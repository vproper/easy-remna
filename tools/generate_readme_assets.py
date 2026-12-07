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
from cat_mascot import (  # noqa: E402
    build_standalone_mascot_svg,
    render_mini_accent_cat,
    render_mood_badge_cat,
    render_paw_prints,
    render_peeking_cat,
    render_sitting_cat,
    render_sleeping_cat,
)
from procedural_decoy import build_procedural_theme  # noqa: E402
from svg_i18n import TRANSLATIONS as SVG_I18N_LANGS, localize_svg  # noqa: E402

OUT_DIR = ROOT / "docs" / "images"


def write_mascot() -> None:
    (OUT_DIR / "mascot.svg").write_text(build_standalone_mascot_svg(), encoding="utf-8")


def write_banner() -> None:
    n_themes = len(gd.THEMES)
    banner_cat = render_sitting_cat(
        x=774,
        base_y=176,
        scale=1.18,
        mood="happy",
        eye_color="#38bdf8",
        scarf_color="#38bdf8",
        scarf_color2="#818cf8",
        wave=True,
        shield=True,
        signal_waves=True,
        glow_color="#38bdf8",
        tag_text="443",
        sparkles=True,
    )
    term_nap_cat = render_sleeping_cat(x=1100, base_y=54, scale=0.66, accent="#34d399")
    banner_paws = render_paw_prints(
        [(692, 52, 22), (714, 34, 38), (58, 286, -15), (86, 294, 8)],
        color="#7dd3fc",
        opacity=0.16,
    )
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
  <!-- Mascot Remmy perched on feature pills + napping kitty on terminal -->
  {banner_paws}
  {banner_cat}
  {term_nap_cat}
</svg>
"""
    (OUT_DIR / "banner.svg").write_text(svg, encoding="utf-8")


def write_architecture() -> None:
    arch_cat = render_sitting_cat(
        x=1017,
        base_y=286,
        scale=1.34,
        mood="wink",
        eye_color="#34d399",
        scarf_color="#fbbf24",
        scarf_color2="#818cf8",
        shield=True,
        glasses=True,
        signal_waves=True,
        glow_color="#fbbf24",
        tag_text="443",
        sparkles=True,
    )
    inet_cat = render_peeking_cat(
        x=122,
        edge_y=190,
        scale=0.68,
        mood="curious",
        eye_color="#38bdf8",
        prop="antenna",
        scarf_color="#38bdf8",
    )
    arch_paws = render_paw_prints(
        [(902, 130, -25), (924, 114, -8), (112, 368, 12), (132, 392, -10)],
        color="#38bdf8",
        opacity=0.14,
    )
    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1160 520" width="1160" height="520" role="img" aria-label="Port 443 TCP/UDP architecture and cascade diagram">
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

  <!-- Mascot cats: stealth kitty on Internet box + sysadmin Remmy on Cascade box -->
  {arch_paws}
  {inet_cat}
  {arch_cat}
</svg>
"""
    (OUT_DIR / "architecture.svg").write_text(svg, encoding="utf-8")


def write_routing() -> None:
    server_cat = render_peeking_cat(
        x=1070,
        edge_y=86,
        scale=0.72,
        mood="happy",
        eye_color="#a78bfa",
        prop="traffic",
        scarf_color="#a78bfa",
    )
    client_cat = render_mood_badge_cat(
        526,
        109,
        scale=0.39,
        mood="shades",
        eye_color="#38bdf8",
        badge_bg="#0c1524",
        badge_stroke="#38bdf8",
    )
    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1160 330" width="1160" height="330" role="img" aria-label="MAX and Russian services routing matrix">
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

  <!-- Traffic-cop & cool client cats -->
  {client_cat}
  {server_cat}
</svg>
"""
    (OUT_DIR / "routing.svg").write_text(svg, encoding="utf-8")


def write_fail2ban_flow() -> None:
    # 4-stage escalating cat moods inside top-right corner of each card
    cat_404 = render_mood_badge_cat(243, 88, scale=0.45, mood="curious", eye_color="#38bdf8", badge_bg="#0c1524", badge_stroke="#38bdf8", extra_mark="?")
    cat_429 = render_mood_badge_cat(525, 88, scale=0.45, mood="suspicious", eye_color="#fbbf24", badge_bg="#1c160b", badge_stroke="#f59e0b", extra_mark="dots")
    cat_503 = render_mood_badge_cat(807, 88, scale=0.45, mood="angry", eye_color="#fb923c", badge_bg="#1f100f", badge_stroke="#f97316", extra_mark="puff")
    cat_rec = render_mood_badge_cat(1094, 88, scale=0.45, mood="bouncer", eye_color="#f87171", badge_bg="#210c11", badge_stroke="#ef4444", extra_mark="ban")
    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1160 220" width="1160" height="220" role="img" aria-label="Progressive fail2ban 404 to 429 to 503 ban escalation">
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

  <!-- Progressive mood cats (curious -> suspicious -> angry -> bouncer) -->
  {cat_404}
  {cat_429}
  {cat_503}
  {cat_rec}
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

    # Detective / disguise cat peeking on top of card #4 + tiny paw accents
    parts.append(
        "  "
        + render_paw_prints([(984, 30, -18), (1006, 44, 12)], color="#34d399", opacity=0.22)
    )
    parts.append(
        "  "
        + render_peeking_cat(
            x=total_w - pad_x - 98,
            edge_y=pad_top,
            scale=0.80,
            mood="wink",
            eye_color="#34d399",
            prop="detective",
            scarf_color="#34d399",
        )
    )
    parts.append("</svg>\n")
    (OUT_DIR / "decoys-gallery.svg").write_text("\n".join(parts), encoding="utf-8")


def write_wizard_preview() -> None:
    wizard_cat = render_peeking_cat(
        x=1066,
        edge_y=80,
        scale=0.76,
        mood="happy",
        eye_color="#818cf8",
        prop="wizard_hat",
        scarf_color="#818cf8",
    )
    chill_cat = render_sitting_cat(
        x=504,
        base_y=298,
        scale=0.58,
        mood="chill",
        eye_color="#34d399",
        scarf_color="#34d399",
        scarf_color2="#38bdf8",
        coffee=True,
        tag_text="",
    )
    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1160 360" width="1160" height="360" role="img" aria-label="Interactive wizard and reconfigure terminal preview">
  <rect width="1160" height="360" rx="16" fill="#0d1117"/>
  <text x="36" y="40" font-family="system-ui,-apple-system,sans-serif" font-size="20" font-weight="700" fill="#f8fafc">Интерактивный режим: первичная установка (wizard) и донастройка (reconfigure)</text>
  <text x="36" y="61" font-family="system-ui,-apple-system,sans-serif" font-size="12.5" fill="#94a3b8">Одна команда sudo easy-remna — на чистом сервере запускает мастер, на установленном открывает донастройку с diff</text>

  <!-- Left terminal: Wizard -->
  <rect x="36" y="80" width="534" height="252" rx="12" fill="#060913" stroke="#38bdf8" stroke-opacity="0.5" stroke-width="1.5"/>
  <rect x="36" y="80" width="534" height="30" rx="12" fill="#111827"/>
  <circle cx="56" cy="95" r="5" fill="#ef4444"/><circle cx="74" cy="95" r="5" fill="#f59e0b"/><circle cx="92" cy="95" r="5" fill="#22c55e"/>
  <text x="114" y="99" font-family="ui-monospace,monospace" font-size="11" fill="#94a3b8">Чистый VPS — sudo ./easy-remna.sh (wizard)</text>
  <g font-family="ui-monospace,SFMono-Regular,Menlo,monospace" font-size="11.5">
    <text x="54" y="132" fill="#7dd3fc">[Шаг 1] Роль: 1) single · 2) entry · 3) exit</text>
    <text x="54" y="152" fill="#cbd5e1">[Шаг 2] Домен: mybrand.com → поддомены рандомизированы</text>
    <text x="54" y="172" fill="#cbd5e1">[Шаг 8] Заглушка: p (procedural, seed=a7f3c91b2e04)</text>
    <line x1="54" y1="186" x2="552" y2="186" stroke="#1e293b"/>
    <text x="54" y="206" fill="#c4b5fd">Всё собрано! Можно откинуться на спинку кресла...</text>
    <text x="54" y="228" fill="#38bdf8">[ 7/10] ██████████████░░░░░░  70% · Nginx + HTTP/3</text>
    <text x="54" y="250" fill="#34d399">  ✓ SSL Let's Encrypt ECDSA P-256 (11s)</text>
    <text x="54" y="270" fill="#34d399">  ✓ Remnawave v3 + XHTTP + Hysteria2 (38s)</text>
    <text x="54" y="290" fill="#34d399">  ✓ doctor: 12/12 проверок пройдено</text>
    <text x="54" y="314" font-weight="700" fill="#fbbf24">✅ ВСЁ ГОТОВО за 2 мин 14 сек! → credentials.txt</text>
  </g>

  <!-- Right terminal: Reconfigure -->
  <rect x="590" y="80" width="534" height="252" rx="12" fill="#060913" stroke="#34d399" stroke-opacity="0.5" stroke-width="1.5"/>
  <rect x="590" y="80" width="534" height="30" rx="12" fill="#111827"/>
  <circle cx="610" cy="95" r="5" fill="#ef4444"/><circle cx="628" cy="95" r="5" fill="#f59e0b"/><circle cx="646" cy="95" r="5" fill="#22c55e"/>
  <text x="668" y="99" font-family="ui-monospace,monospace" font-size="11" fill="#94a3b8">Установленный VPS — sudo easy-remna (reconfigure)</text>
  <g font-family="ui-monospace,SFMono-Regular,Menlo,monospace" font-size="11.5">
    <text x="608" y="132" fill="#6ee7b7">Что донастроить? (напр. 3 5 7): <tspan fill="#f8fafc" font-weight="700">3 5 7</tspan></text>
    <text x="608" y="156" fill="#fbbf24">=== ИЗМЕНЕНИЯ ДЛЯ ПРИМЕНЕНИЯ (DIFF) ===</text>
    <text x="608" y="178" fill="#cbd5e1">• WL_MODE         off        → <tspan fill="#34d399">cdn (Cloudflare)</tspan></text>
    <text x="608" y="198" fill="#cbd5e1">• DECOY_THEME     nordic     → <tspan fill="#34d399">procedural (new)</tspan></text>
    <text x="608" y="218" fill="#cbd5e1">• Ротация cookie-gate и редиректов (подписки OK)</text>
    <line x1="608" y1="232" x2="1106" y2="232" stroke="#1e293b"/>
    <text x="608" y="252" fill="#94a3b8">Обновятся ТОЛЬКО: Real-IP · Decoy · Nginx · f2b · Xray</text>
    <text x="608" y="272" fill="#64748b">(БД PostgreSQL, клиенты и SSL не затрагиваются)</text>
    <text x="608" y="294" fill="#38bdf8">[ 6/6 ] ████████████████████ 100% · doctor OK</text>
    <text x="608" y="314" font-weight="700" fill="#34d399">✅ Донастройка завершена за 9 сек!</text>
  </g>

  <!-- Wizard cat on right terminal + cozy coffee cat in left terminal -->
  {chill_cat}
  {wizard_cat}
</svg>
"""
    (OUT_DIR / "wizard-preview.svg").write_text(svg, encoding="utf-8")


def write_procedural_showcase() -> None:
    seeds = ["a1b2c3d4e5f6", "ff00ee11dd22", "7c9e2a4b1f08", "3d8b5e109a44"]
    card_w, card_h, gap, pad_x = 266, 210, 18, 28
    total_w = pad_x * 2 + 4 * card_w + 3 * gap
    total_h = 310

    parts = [
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {total_w} {total_h}" width="{total_w}" height="{total_h}" role="img" aria-label="Procedural decoy websites showcase">',
        f'  <rect width="{total_w}" height="{total_h}" rx="16" fill="#0d1117"/>',
        f'  <text x="{pad_x}" y="38" font-family="system-ui,-apple-system,sans-serif" font-size="20" font-weight="700" fill="#f8fafc">Процедурная генерация заглушек: 4 разных seed → 4 уникальных сайта</text>',
        f'  <text x="{pad_x}" y="59" font-family="system-ui,-apple-system,sans-serif" font-size="12.5" fill="#94a3b8">Уникальные бренд, отрасль, город, команда, HSL-палитра (светлая/тёмная), SVG-композиция и расположение блоков</text>',
    ]

    for idx, sd in enumerate(seeds):
        t = build_procedural_theme(sd)
        p = t["palette"]
        x = pad_x + idx * (card_w + gap)
        y = 78
        brand = html.escape(t["brand"])
        city = html.escape(t["city"]["en"])
        flip = t.get("hero_flip", False)
        wgt = t.get("widget", "filter").upper()
        h1_short = html.escape(t["copy"]["en"]["h1"][:34] + "…")

        parts.append(f'  <g transform="translate({x},{y})">')
        parts.append(f'    <rect width="{card_w}" height="{card_h}" rx="11" fill="{p["bg"]}" stroke="{p["border"]}" stroke-width="1.6"/>')
        # Header bar
        parts.append(f'    <path d="M0,11 Q0,0 11,0 L{card_w-11},0 Q{card_w},0 {card_w},11 L{card_w},26 L0,26 Z" fill="{p["surface_alt"]}"/>')
        parts.append(f'    <text x="12" y="16.5" font-family="ui-monospace,monospace" font-size="9.5" font-weight="700" fill="{p["accent"]}">seed={sd}</text>')
        parts.append(f'    <text x="{card_w-10}" y="16.5" text-anchor="end" font-family="ui-monospace,monospace" font-size="9" fill="{p["muted"]}">{wgt}</text>')

        # Brand
        parts.append(f'    <rect x="14" y="38" width="18" height="18" rx="4" fill="{p["accent"]}"/>')
        parts.append(f'    <text x="39" y="51" font-family="system-ui,sans-serif" font-size="13.5" font-weight="800" fill="{p["ink"]}">{brand}</text>')
        parts.append(f'    <text x="14" y="69" font-family="system-ui,sans-serif" font-size="10" fill="{p["muted"]}">{city}</text>')

        # Hero preview (mirrors if hero_flip!)
        tx, ax = (122, 14) if flip else (14, 148)
        parts.append(f'    <rect x="{tx}" y="82" width="122" height="8" rx="3" fill="{p["ink"]}" opacity="0.8"/>')
        parts.append(f'    <rect x="{tx}" y="96" width="96" height="6" rx="3" fill="{p["muted"]}" opacity="0.45"/>')
        parts.append(f'    <rect x="{tx}" y="110" width="54" height="16" rx="4" fill="{p["accent"]}"/>')
        parts.append(f'    <rect x="{ax}" y="78" width="100" height="58" rx="6" fill="{p["surface_alt"]}" stroke="{p["border"]}"/>')
        parts.append(f'    <circle cx="{ax+30}" cy="107" r="15" fill="{p["accent"]}" opacity="0.8"/>')
        parts.append(f'    <rect x="{ax+52}" y="90" width="36" height="32" rx="4" fill="{p["accent"]}" opacity="0.28"/>')

        # Mini palette swatches + snippet
        parts.append(f'    <text x="14" y="154" font-family="system-ui,sans-serif" font-size="9.5" fill="{p["muted"]}">{h1_short}</text>')
        for si, col in enumerate([p["bg"], p["surface_alt"], p["accent"], p["ink"]]):
            parts.append(f'    <rect x="{14 + si*24}" y="168" width="18" height="12" rx="3" fill="{col}" stroke="{p["border"]}"/>')
        parts.append(f'    <text x="{card_w-12}" y="178" text-anchor="end" font-family="ui-monospace,monospace" font-size="9" fill="{p["muted"]}">{"FLIP" if flip else "STD"} · r={p["radius"]}</text>')
        parts.append(f'    <text x="14" y="198" font-family="ui-monospace,monospace" font-size="9" fill="{p["accent"]}">easy-remna decoy reroll</text>')
        # Tiny procedural-colored mini cat tinted with this seed's unique accent
        parts.append("    " + render_mini_accent_cat(card_w - 22, 48, p["accent"], p["bg"], scale=0.29))
        parts.append('  </g>')

    # Painter / artist cat perched on top-right card
    parts.append(
        "  "
        + render_peeking_cat(
            x=total_w - pad_x - 62,
            edge_y=78,
            scale=0.80,
            mood="happy",
            eye_color="#a78bfa",
            prop="artist",
            scarf_color="#a78bfa",
        )
    )
    parts.append("</svg>\n")
    (OUT_DIR / "procedural-showcase.svg").write_text("\n".join(parts), encoding="utf-8")


def write_cascade_whitelist() -> None:
    ninja_cat = render_peeking_cat(
        x=1066,
        edge_y=80,
        scale=0.76,
        mood="wink",
        eye_color="#34d399",
        prop="ninja_cloud",
        scarf_color="#34d399",
    )
    failover_cat = render_sleeping_cat(x=1066, base_y=318, scale=0.52, accent="#a78bfa")
    cascade_paws = render_paw_prints(
        [(986, 32, 16), (1008, 24, -10)],
        color="#34d399",
        opacity=0.20,
    )
    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1160 390" width="1160" height="390" role="img" aria-label="Whitelist bypass and cascade topologies">
  <defs>
    <marker id="ar-c" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto">
      <path d="M0,1 L10,5 L0,9 z" fill="#38bdf8"/>
    </marker>
    <marker id="ar-g" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto">
      <path d="M0,1 L10,5 L0,9 z" fill="#34d399"/>
    </marker>
    <marker id="ar-p" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto">
      <path d="M0,1 L10,5 L0,9 z" fill="#a78bfa"/>
    </marker>
  </defs>
  <rect width="1160" height="390" rx="16" fill="#0d1117"/>
  <text x="36" y="40" font-family="system-ui,-apple-system,sans-serif" font-size="20" font-weight="700" fill="#f8fafc">Топологии каскадов и обхода «белых списков» (строго без Reality)</text>
  <text x="36" y="61" font-family="system-ui,-apple-system,sans-serif" font-size="12.5" fill="#94a3b8">Все межнодовые соединения идут по TCP 443 (XHTTP+TLS) или UDP 443 (Hysteria2) с авто-созданием сервисного пользователя</text>

  <!-- Row A: RU Bridge -->
  <rect x="36" y="80" width="1088" height="86" rx="10" fill="#111a26" stroke="#38bdf8" stroke-opacity="0.45"/>
  <text x="54" y="102" font-family="ui-monospace,monospace" font-size="12" font-weight="700" fill="#7dd3fc">A · RU-мост (wl mode: ru-bridge) — для жёстких L3/L4 IP-белых списков</text>
  <rect x="54" y="114" width="150" height="38" rx="7" fill="#161b22" stroke="#475569"/>
  <text x="129" y="137" text-anchor="middle" font-family="system-ui,sans-serif" font-size="12.5" font-weight="600" fill="#f8fafc">Клиент (РФ)</text>
  <rect x="278" y="114" width="290" height="38" rx="7" fill="#12273d" stroke="#38bdf8"/>
  <text x="423" y="137" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11.5" fill="#e0f2fe">Entry в РФ-облаке (packet-up + frag)</text>
  <rect x="646" y="114" width="260" height="38" rx="7" fill="#132a23" stroke="#34d399"/>
  <text x="776" y="137" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11.5" fill="#d1fae5">Exit за рубежом (XHTTP / Hy2)</text>
  <rect x="978" y="114" width="128" height="38" rx="7" fill="#161b22" stroke="#475569"/>
  <text x="1042" y="137" text-anchor="middle" font-family="system-ui,sans-serif" font-size="12.5" font-weight="600" fill="#f8fafc">Интернет</text>
  <line x1="204" y1="133" x2="274" y2="133" stroke="#38bdf8" stroke-width="2" marker-end="url(#ar-c)"/>
  <line x1="568" y1="133" x2="642" y2="133" stroke="#38bdf8" stroke-width="2" marker-end="url(#ar-c)"/>
  <line x1="906" y1="133" x2="974" y2="133" stroke="#34d399" stroke-width="2" marker-end="url(#ar-g)"/>

  <!-- Row B: Single-VPS CDN front -->
  <rect x="36" y="182" width="1088" height="86" rx="10" fill="#10211c" stroke="#34d399" stroke-opacity="0.5"/>
  <text x="54" y="204" font-family="ui-monospace,monospace" font-size="12" font-weight="700" fill="#6ee7b7">B · Один зарубежный VPS за белым CDN (wl mode: cdn / single-cdn) — БЕЗ второго РФ-сервера · XHTTP packet-up · TTL=0</text>
  <rect x="54" y="216" width="150" height="38" rx="7" fill="#161b22" stroke="#475569"/>
  <text x="129" y="233" text-anchor="middle" font-family="system-ui,sans-serif" font-size="12" font-weight="600" fill="#f8fafc">Клиент (+xmux)</text>
  <text x="129" y="247" text-anchor="middle" font-family="ui-monospace,monospace" font-size="9.5" fill="#94a3b8">GET/POST + sub</text>
  <rect x="274" y="216" width="302" height="38" rx="7" fill="#143026" stroke="#34d399"/>
  <text x="425" y="233" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11" font-weight="700" fill="#d1fae5">VK / Yandex / EdgeCenter / Selectel</text>
  <text x="425" y="247" text-anchor="middle" font-family="ui-monospace,monospace" font-size="9.5" fill="#86efac">+ Gcore / CF / Fastly / CloudFront · split DL</text>
  <rect x="646" y="216" width="260" height="38" rx="7" fill="#12273d" stroke="#38bdf8"/>
  <text x="776" y="233" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11" fill="#e0f2fe">Nginx (no-store, gzip off)</text>
  <text x="776" y="247" text-anchor="middle" font-family="ui-monospace,monospace" font-size="9.5" fill="#7dd3fc">Real-IP + Origin-Verify → XHTTP sock</text>
  <rect x="978" y="216" width="128" height="38" rx="7" fill="#161b22" stroke="#475569"/>
  <text x="1042" y="239" text-anchor="middle" font-family="system-ui,sans-serif" font-size="12.5" font-weight="600" fill="#f8fafc">Интернет</text>
  <line x1="204" y1="235" x2="270" y2="235" stroke="#34d399" stroke-width="2" marker-end="url(#ar-g)"/>
  <line x1="576" y1="235" x2="642" y2="235" stroke="#34d399" stroke-width="2" marker-end="url(#ar-g)"/>
  <line x1="906" y1="235" x2="974" y2="235" stroke="#38bdf8" stroke-width="2" marker-end="url(#ar-c)"/>

  <!-- Row C: Multi-hop & Failover -->
  <rect x="36" y="284" width="1088" height="86" rx="10" fill="#181427" stroke="#a78bfa" stroke-opacity="0.45"/>
  <text x="54" y="306" font-family="ui-monospace,monospace" font-size="12" font-weight="700" fill="#c4b5fd">C · Мульти-хоп и авто-failover (easy-remna cascade strategy leastPing / leastLoad)</text>
  <rect x="54" y="318" width="180" height="38" rx="7" fill="#1f1a33" stroke="#a78bfa"/>
  <text x="144" y="341" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11.5" fill="#ede9fe">Entry (+observatory)</text>
  <rect x="308" y="318" width="210" height="38" rx="7" fill="#1f1a33" stroke="#a78bfa"/>
  <text x="413" y="341" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11.5" fill="#ede9fe">Mid (--via dialerProxy)</text>
  <rect x="594" y="318" width="210" height="38" rx="7" fill="#132a23" stroke="#34d399"/>
  <text x="699" y="341" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11.5" fill="#d1fae5">Exit #1 (DE · XHTTP)</text>
  <rect x="860" y="318" width="246" height="38" rx="7" fill="#132a23" stroke="#34d399" stroke-dasharray="4 3"/>
  <text x="983" y="341" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11.5" fill="#d1fae5">Exit #2 (NL · Hy2 failover)</text>
  <line x1="234" y1="337" x2="304" y2="337" stroke="#a78bfa" stroke-width="2" marker-end="url(#ar-p)"/>
  <line x1="518" y1="337" x2="590" y2="337" stroke="#a78bfa" stroke-width="2" marker-end="url(#ar-p)"/>
  <line x1="804" y1="337" x2="856" y2="337" stroke="#34d399" stroke-width="2" stroke-dasharray="4 3" marker-end="url(#ar-g)"/>

  <!-- Cloud-hopper ninja cat + standby failover sleeping kitty -->
  {cascade_paws}
  {failover_cat}
  {ninja_cat}
</svg>
"""
    (OUT_DIR / "cascade-whitelist.svg").write_text(svg, encoding="utf-8")


def write_backup_migrate() -> None:
    night_cat = render_peeking_cat(
        x=1066,
        edge_y=64,
        scale=0.68,
        mood="sleepy",
        eye_color="#fbbf24",
        prop="nightcap",
        scarf_color="#fbbf24",
    )
    courier_cat = render_peeking_cat(
        x=478,
        edge_y=132,
        scale=0.54,
        mood="happy",
        eye_color="#38bdf8",
        prop="box_parcel",
        scarf_color="#38bdf8",
    )
    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1160 280" width="1160" height="280" role="img" aria-label="Backup, auto-update with rollback, and client migration diagram">
  <defs>
    <marker id="ar-m" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto">
      <path d="M0,1 L10,5 L0,9 z" fill="#38bdf8"/>
    </marker>
    <marker id="ar-o" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto">
      <path d="M0,1 L10,5 L0,9 z" fill="#fbbf24"/>
    </marker>
  </defs>
  <rect width="1160" height="280" rx="16" fill="#0d1117"/>
  <text x="36" y="40" font-family="system-ui,-apple-system,sans-serif" font-size="20" font-weight="700" fill="#f8fafc">Перенос клиентов, зашифрованные бэкапы и автообновление с откатом</text>

  <!-- Left: Migration -->
  <rect x="36" y="64" width="530" height="186" rx="12" fill="#161b22" stroke="#38bdf8" stroke-opacity="0.55" stroke-width="1.5"/>
  <text x="58" y="92" font-family="system-ui,sans-serif" font-size="15.5" font-weight="700" fill="#7dd3fc">Миграция клиентов (easy-remna migrate)</text>
  <rect x="58" y="110" width="146" height="34" rx="7" fill="#1e293b" stroke="#475569"/>
  <text x="131" y="131" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11.5" fill="#e2e8f0">3x-ui (x-ui.db)</text>
  <rect x="58" y="152" width="146" height="34" rx="7" fill="#1e293b" stroke="#475569"/>
  <text x="131" y="173" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11.5" fill="#e2e8f0">Marzban JSON/API</text>
  <rect x="58" y="194" width="146" height="34" rx="7" fill="#1e293b" stroke="#475569"/>
  <text x="131" y="215" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11.5" fill="#e2e8f0">Remnawave Sync</text>

  <rect x="274" y="132" width="270" height="74" rx="10" fill="#10253a" stroke="#38bdf8"/>
  <text x="409" y="158" text-anchor="middle" font-family="system-ui,sans-serif" font-size="14" font-weight="700" fill="#f8fafc">Remnawave v3+ API</text>
  <text x="409" y="178" text-anchor="middle" font-family="ui-monospace,monospace" font-size="11" fill="#bae6fd">Сохраняет UUID / shortUuid / лимиты</text>
  <text x="409" y="196" text-anchor="middle" font-family="ui-monospace,monospace" font-size="10.5" fill="#94a3b8">--on-conflict skip|update|rename</text>

  <line x1="204" y1="127" x2="270" y2="155" stroke="#38bdf8" stroke-width="1.8" marker-end="url(#ar-m)"/>
  <line x1="204" y1="169" x2="270" y2="169" stroke="#38bdf8" stroke-width="1.8" marker-end="url(#ar-m)"/>
  <line x1="204" y1="211" x2="270" y2="183" stroke="#38bdf8" stroke-width="1.8" marker-end="url(#ar-m)"/>

  <!-- Right: Backup + Auto-update -->
  <rect x="594" y="64" width="530" height="186" rx="12" fill="#161b22" stroke="#fbbf24" stroke-opacity="0.55" stroke-width="1.5"/>
  <text x="616" y="92" font-family="system-ui,sans-serif" font-size="15.5" font-weight="700" fill="#fde68a">Автоматизация (systemd timers)</text>

  <rect x="616" y="108" width="486" height="58" rx="8" fill="#1f1b10" stroke="#fbbf24" stroke-opacity="0.5"/>
  <text x="632" y="131" font-family="ui-monospace,monospace" font-size="12" font-weight="700" fill="#fde68a">03:30 · Бэкапы (pg_dump + .env + SSL + Nginx + users.json)</text>
  <text x="632" y="152" font-family="ui-monospace,monospace" font-size="11" fill="#cbd5e1">→ AES-256-CBC (опц.) → Ротация N дн. → Telegram / S3 rclone</text>

  <rect x="616" y="178" width="486" height="58" rx="8" fill="#10261e" stroke="#34d399" stroke-opacity="0.5"/>
  <text x="632" y="201" font-family="ui-monospace,monospace" font-size="12" font-weight="700" fill="#6ee7b7">04:15 · Автообновление (Pre-backup → Docker + Xray-core + RU geo)</text>
  <text x="632" y="222" font-family="ui-monospace,monospace" font-size="11" fill="#cbd5e1">→ Проверка SHA256 (.dgst) + healthcheck → Автооткат при сбое</text>

  <!-- Courier cat on API migration box + sleepy night-watch backup cat -->
  {courier_cat}
  {night_cat}
</svg>
"""
    (OUT_DIR / "backup-migrate.svg").write_text(svg, encoding="utf-8")


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    write_mascot()
    write_banner()
    write_architecture()
    write_routing()
    write_fail2ban_flow()
    write_decoys_gallery()
    write_wizard_preview()
    write_procedural_showcase()
    write_cascade_whitelist()
    write_backup_migrate()

    base_svgs = sorted(OUT_DIR.glob("*.svg"))
    for lang in SVG_I18N_LANGS:
        lang_dir = OUT_DIR / lang
        lang_dir.mkdir(parents=True, exist_ok=True)
        for src_svg in base_svgs:
            localized = localize_svg(src_svg.read_text(encoding="utf-8"), lang, src_svg.name)
            (lang_dir / src_svg.name).write_text(localized, encoding="utf-8")

    total = len(base_svgs) * (1 + len(SVG_I18N_LANGS))
    print(
        f"Generated {len(base_svgs)} base (ru) + {len(SVG_I18N_LANGS)} locales "
        f"({', '.join(SVG_I18N_LANGS)}) = {total} SVG assets in {OUT_DIR} (themes={len(gd.THEMES)})"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
