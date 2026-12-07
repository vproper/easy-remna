#!/usr/bin/env python3
"""
tools/cat_mascot.py — vector mascot & themed mini-cat generator (Remmy the Port-443 Cat)
for easy-remna SVG diagrams and standalone mascot avatar (stdlib-only, pure SVG).

Design language:
  - Moonlit ice-white / soft silver face & chest bib (#f1f5f9 / #cbd5e1) so the cat
    pops cleanly off #0b1020 / #0d1117 dark backgrounds.
  - Midnight-indigo slate ear backs, forehead cap & striped tail (#253147 / #1e293b)
    with crisp rim highlights (#64748b / #94a3b8).
  - Big expressive eyes with glowing cyan/emerald irises (#38bdf8 / #34d399) and
    double white specular glints, rosy blush cheeks, coral triangle nose, cute 'w' smile.
  - Signature neon scarf/collar with a golden :443 charm tag.
"""

from __future__ import annotations

import html


def _cat_head_core(
    mood: str = "happy",
    eye_color: str = "#38bdf8",
    ear_inner: str = "#fda4af",
    fur_main: str = "#eef2f7",
    fur_shade: str = "#cbd5e1",
    fur_dark: str = "#27344b",
    rim: str = "#64748b",
    blush: str = "#fb7185",
    head_tilt: float = 0.0,
) -> str:
    """Returns SVG markup for a cute cat head centered near (0, 0), approx width 64, height 56.
    Ear tips reach y ≈ -36; chin reaches y ≈ +23."""
    parts = []
    if head_tilt:
        parts.append(f'<g transform="rotate({head_tilt:.1f})">')
    else:
        parts.append("<g>")

    # Left & right pointed rounded ears
    parts.append(
        f'<path d="M-24,-8 L-28,-33 C-28,-37 -23,-38 -20,-35 L-5,-21 Z" '
        f'fill="{fur_dark}" stroke="{rim}" stroke-width="1.6" stroke-linejoin="round"/>'
    )
    parts.append(
        f'<path d="M24,-8 L28,-33 C28,-37 23,-38 20,-35 L5,-21 Z" '
        f'fill="{fur_dark}" stroke="{rim}" stroke-width="1.6" stroke-linejoin="round"/>'
    )
    # Inner ears
    parts.append(
        f'<path d="M-22,-13 L-24,-29 C-24,-31 -22,-31 -20,-29 L-10,-20 Z" '
        f'fill="{ear_inner}" opacity="0.88"/>'
    )
    parts.append(
        f'<path d="M22,-13 L24,-29 C24,-31 22,-31 20,-29 L10,-20 Z" '
        f'fill="{ear_inner}" opacity="0.88"/>'
    )

    # Plump rounded cat head (slightly wider soft cheeks)
    parts.append(
        f'<path d="M0,-23 C19,-23 31,-13 31,2 C31,15 20,23 0,23 '
        f'C-20,23 -31,15 -31,2 C-31,-13 -19,-23 0,-23 Z" '
        f'fill="{fur_main}" stroke="{rim}" stroke-width="1.6"/>'
    )
    # Soft bottom chin shadow
    parts.append(
        f'<path d="M-28,6 C-24,18 -13,22 0,22 C13,22 24,18 28,6 '
        f'C23,14 13,18 0,18 C-13,18 -23,14 -28,6 Z" '
        f'fill="{fur_shade}" opacity="0.65"/>'
    )
    # Cute dark tuxedo/tabby forehead cap stripes
    parts.append(
        f'<path d="M-19,-18 C-13,-22 -6,-23 0,-23 C6,-23 13,-22 19,-18 '
        f'C13,-13 7,-15 4,-19 C2,-13 -2,-13 -4,-19 C-7,-15 -13,-13 -19,-18 Z" '
        f'fill="{fur_dark}" opacity="0.92"/>'
    )
    parts.append(
        f'<path d="M0,-22 L0,-13 M-6,-21 L-5,-15 M6,-21 L5,-15" '
        f'stroke="{fur_dark}" stroke-width="2.1" stroke-linecap="round" opacity="0.85"/>'
    )

    # Cheek fluff tufts
    parts.append(
        f'<path d="M-30,2 L-34,4 L-29,7 M30,2 L34,4 L29,7" '
        f'fill="{fur_main}" stroke="{rim}" stroke-width="1.2" stroke-linejoin="round"/>'
    )

    # Rosy blush
    if mood not in ("angry", "bouncer"):
        parts.append(
            f'<ellipse cx="-18" cy="9" rx="5.2" ry="2.8" fill="{blush}" opacity="0.34"/>'
            f'<ellipse cx="18" cy="9" rx="5.2" ry="2.8" fill="{blush}" opacity="0.34"/>'
        )
    elif mood == "angry":
        parts.append(
            f'<ellipse cx="-18" cy="9" rx="5" ry="2.6" fill="#f97316" opacity="0.4"/>'
            f'<ellipse cx="18" cy="9" rx="5" ry="2.6" fill="#f97316" opacity="0.4"/>'
        )

    # Eyes by mood
    if mood in ("happy", "curious"):
        r_eye = 6.2 if mood == "curious" else 5.8
        for sx in (-12, 12):
            parts.append(f'<circle cx="{sx}" cy="0.5" r="{r_eye}" fill="#0b1020"/>')
            parts.append(f'<circle cx="{sx}" cy="1.1" r="{r_eye - 1.5}" fill="{eye_color}"/>')
            parts.append(f'<circle cx="{sx}" cy="0.5" r="{r_eye - 2.9}" fill="#060913"/>')
            # Double sparkle
            parts.append(f'<circle cx="{sx - 1.9}" cy="-1.7" r="1.9" fill="#ffffff"/>')
            parts.append(f'<circle cx="{sx + 1.8}" cy="2.1" r="0.95" fill="#e0f2fe"/>')
        if mood == "curious":
            parts.append(
                '<path d="M-16,-7.5 Q-12,-10 -8,-7.5" fill="none" stroke="#334155" stroke-width="1.4" stroke-linecap="round"/>'
            )
    elif mood == "wink":
        # Left big sparkly eye, right cheerful wink arc
        parts.append(
            f'<circle cx="-12" cy="0.5" r="5.8" fill="#0b1020"/>'
            f'<circle cx="-12" cy="1.1" r="4.3" fill="{eye_color}"/>'
            f'<circle cx="-12" cy="0.5" r="2.8" fill="#060913"/>'
            f'<circle cx="-13.9" cy="-1.7" r="1.9" fill="#ffffff"/>'
            f'<circle cx="-10.2" cy="2.1" r="0.95" fill="#e0f2fe"/>'
            f'<path d="M7,1.5 Q12,-4.5 17,1.5" fill="none" stroke="#0f172a" stroke-width="2.4" stroke-linecap="round"/>'
        )
    elif mood == "sleepy":
        parts.append(
            '<path d="M-17,1 Q-12,5.2 -7,1" fill="none" stroke="#1e293b" stroke-width="2.2" stroke-linecap="round"/>'
            '<path d="M7,1 Q12,5.2 17,1" fill="none" stroke="#1e293b" stroke-width="2.2" stroke-linecap="round"/>'
        )
    elif mood == "chill":
        parts.append(
            '<path d="M-17,1.5 Q-12,-3.5 -7,1.5" fill="none" stroke="#0f172a" stroke-width="2.2" stroke-linecap="round"/>'
            '<path d="M7,1.5 Q12,-3.5 17,1.5" fill="none" stroke="#0f172a" stroke-width="2.2" stroke-linecap="round"/>'
        )
    elif mood == "suspicious":
        for sx in (-12, 12):
            parts.append(f'<ellipse cx="{sx}" cy="1.5" rx="5.6" ry="3.2" fill="#0b1020"/>')
            parts.append(f'<ellipse cx="{sx}" cy="1.8" rx="4.0" ry="2.1" fill="{eye_color}"/>')
            parts.append(f'<circle cx="{sx}" cy="1.6" r="1.5" fill="#060913"/>')
            parts.append(f'<circle cx="{sx - 1.5}" cy="0.7" r="0.9" fill="#ffffff"/>')
            parts.append(
                f'<line x1="{sx - 6.5}" y1="-2.2" x2="{sx + 6.5}" y2="-2.2" '
                f'stroke="#1e293b" stroke-width="2.3" stroke-linecap="round"/>'
            )
    elif mood == "angry":
        for sx, sign in ((-12, 1), (12, -1)):
            parts.append(f'<circle cx="{sx}" cy="1.5" r="4.9" fill="#0b1020"/>')
            parts.append(f'<circle cx="{sx}" cy="1.9" r="3.4" fill="{eye_color}"/>')
            parts.append(f'<circle cx="{sx}" cy="1.5" r="1.8" fill="#060913"/>')
            parts.append(f'<circle cx="{sx - 1.4}" cy="0.3" r="1.1" fill="#ffffff"/>')
            parts.append(
                f'<line x1="{sx - 6.5}" y1="{-5.2 if sign == 1 else -1.6}" '
                f'x2="{sx + 6.5}" y2="{-1.6 if sign == 1 else -5.2}" '
                f'stroke="#0f172a" stroke-width="2.6" stroke-linecap="round"/>'
            )
    elif mood in ("shades", "bouncer"):
        visor_stroke = "#f87171" if mood == "bouncer" else "#38bdf8"
        visor_glint = "#fca5a5" if mood == "bouncer" else "#7dd3fc"
        parts.append(
            f'<rect x="-22" y="-5" width="19" height="11" rx="3.5" fill="#090d16" stroke="{visor_stroke}" stroke-width="1.6"/>'
            f'<rect x="3" y="-5" width="19" height="11" rx="3.5" fill="#090d16" stroke="{visor_stroke}" stroke-width="1.6"/>'
            f'<line x1="-3" y1="-0.5" x2="3" y2="-0.5" stroke="{visor_stroke}" stroke-width="1.8"/>'
            f'<line x1="-18" y1="-2.2" x2="-12" y2="3.2" stroke="{visor_glint}" stroke-width="1.5" opacity="0.7" stroke-linecap="round"/>'
            f'<line x1="7" y1="-2.2" x2="13" y2="3.2" stroke="{visor_glint}" stroke-width="1.5" opacity="0.7" stroke-linecap="round"/>'
        )
        if mood == "bouncer":
            parts.append(
                '<line x1="-20" y1="-8" x2="-7" y2="-6" stroke="#0f172a" stroke-width="2.1" stroke-linecap="round"/>'
                '<line x1="20" y1="-8" x2="7" y2="-6" stroke="#0f172a" stroke-width="2.1" stroke-linecap="round"/>'
            )

    # Cute nose
    parts.append(
        '<path d="M-2.8,5.8 L2.8,5.8 L0,9.0 Z" fill="#fb7185" stroke="#f43f5e" stroke-width="0.5" stroke-linejoin="round"/>'
    )

    # Mouth by mood
    if mood in ("happy", "wink", "chill", "shades"):
        parts.append(
            '<path d="M-6.2,11.2 Q-3.1,14.8 0,10.6 Q3.1,14.8 6.2,11.2" '
            'fill="none" stroke="#1e293b" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>'
        )
    elif mood == "curious":
        parts.append(
            '<ellipse cx="0" cy="12.8" rx="2.4" ry="2.9" fill="#fb7185" stroke="#1e293b" stroke-width="1.2"/>'
        )
    elif mood == "sleepy":
        parts.append(
            '<path d="M-4,12.2 Q0,14.2 4,12.2" fill="none" stroke="#334155" stroke-width="1.45" stroke-linecap="round"/>'
        )
    elif mood in ("suspicious", "bouncer"):
        parts.append(
            '<path d="M-5.5,12.8 L5.5,12.2" fill="none" stroke="#1e293b" stroke-width="1.75" stroke-linecap="round"/>'
        )
    elif mood == "angry":
        parts.append(
            '<path d="M-5.8,14.2 Q0,10.0 5.8,14.2" fill="none" stroke="#0f172a" stroke-width="1.8" stroke-linecap="round"/>'
            '<path d="M-3.2,12.4 L-2.4,14.2 L-1.6,12.2" fill="#ffffff"/>'
        )

    # Whiskers
    parts.append(
        '<g stroke="#64748b" stroke-width="1.15" stroke-linecap="round" opacity="0.82">'
        '<line x1="-24" y1="5" x2="-36" y2="3"/>'
        '<line x1="-24" y1="9" x2="-37" y2="9.5"/>'
        '<line x1="-23" y1="13" x2="-35" y2="15.5"/>'
        '<line x1="24" y1="5" x2="36" y2="3"/>'
        '<line x1="24" y1="9" x2="37" y2="9.5"/>'
        '<line x1="23" y1="13" x2="35" y2="15.5"/>'
        "</g>"
    )

    parts.append("</g>")
    return "".join(parts)


def _cat_body_sitting(
    scarf_color: str = "#38bdf8",
    scarf_color2: str = "#818cf8",
    wave: bool = False,
    shield: bool = False,
    coffee: bool = False,
    tag_text: str = "443",
) -> str:
    """Sitting body centered horizontally at x=0, neck at y=19, bottom/paws at y=68."""
    parts = ["<g>"]

    # Fluffy curling tail sweeping to the right
    parts.append(
        '<path d="M18,58 C38,58 49,44 45,27 C43,19 36,19 36,26 C36,33 38,44 20,49" '
        'fill="none" stroke="#27344b" stroke-width="9.5" stroke-linecap="round"/>'
        '<path d="M18,58 C38,58 49,44 45,27 C43,19 36,19 36,26" '
        'fill="none" stroke="#64748b" stroke-width="1.3" stroke-linecap="round" opacity="0.65"/>'
        '<circle cx="40.5" cy="22.5" r="4.8" fill="#eef2f7"/>'
    )

    # Plump tuxedo body (dark slate back + snowy chest bib)
    parts.append(
        '<path d="M-21,24 C-27,36 -28,55 -20,64 C-14,68 14,68 20,64 '
        'C28,55 27,36 21,24 Z" fill="#27344b" stroke="#64748b" stroke-width="1.5"/>'
    )
    parts.append(
        '<path d="M-13,24 C-16,38 -15,55 -10,64 L10,64 C15,55 16,38 13,24 Z" fill="#eef2f7"/>'
    )

    # Signature cyber scarf + trailing ribbon
    parts.append(
        f'<path d="M10,27 L21,41 L14,44 L5,31 Z" fill="{scarf_color2}" stroke="#0f172a" stroke-width="0.9"/>'
        f'<rect x="-22" y="18" width="44" height="10.5" rx="5.2" fill="{scarf_color}" stroke="#0f172a" stroke-width="1.1"/>'
        f'<rect x="-18" y="20" width="36" height="3" rx="1.5" fill="#ffffff" opacity="0.28"/>'
    )
    # Gold :443 collar bell/tag
    parts.append(
        '<circle cx="0" cy="30.5" r="5.6" fill="#fbbf24" stroke="#92400e" stroke-width="1.1"/>'
        '<circle cx="-1.6" cy="28.7" r="1.4" fill="#fef3c7" opacity="0.9"/>'
    )
    if tag_text:
        parts.append(
            f'<text x="0" y="32.4" text-anchor="middle" font-family="ui-monospace,monospace" '
            f'font-size="4.4" font-weight="800" fill="#451a03">{html.escape(tag_text)}</text>'
        )

    # Resting bottom paws (sitting directly on y=68!)
    if not wave:
        parts.append(
            '<ellipse cx="-11" cy="64.5" rx="7.6" ry="5.0" fill="#eef2f7" stroke="#64748b" stroke-width="1.2"/>'
            '<path d="M-13.5,64 L-13.5,67.5 M-8.5,64 L-8.5,67.5" stroke="#94a3b8" stroke-width="0.9" stroke-linecap="round"/>'
        )
    else:
        # Left foot resting + left arm waving cheerfully up!
        parts.append(
            '<ellipse cx="-11" cy="65" rx="7.2" ry="4.5" fill="#eef2f7" stroke="#64748b" stroke-width="1.1"/>'
            '<g transform="translate(-28,28) rotate(-28)">'
            '<rect x="-5.8" y="-12" width="11.6" height="22" rx="5.8" fill="#eef2f7" stroke="#64748b" stroke-width="1.3"/>'
            '<circle cx="0" cy="-6" r="2.1" fill="#fda4af"/>'
            '<circle cx="-2.8" cy="-9.2" r="1.05" fill="#fda4af"/>'
            '<circle cx="0" cy="-10.2" r="1.05" fill="#fda4af"/>'
            '<circle cx="2.8" cy="-9.2" r="1.05" fill="#fda4af"/>'
            "</g>"
        )

    parts.append(
        '<ellipse cx="11" cy="64.5" rx="7.6" ry="5.0" fill="#eef2f7" stroke="#64748b" stroke-width="1.2"/>'
        '<path d="M8.5,64 L8.5,67.5 M13.5,64 L13.5,67.5" stroke="#94a3b8" stroke-width="0.9" stroke-linecap="round"/>'
    )

    # Optional glowing mini shield w/ lock held on right side
    if shield:
        parts.append(
            '<g transform="translate(26,48)">'
            '<path d="M0,-14 L12,-9 L12,2 C12,10 6,15 0,18 C-6,15 -12,10 -12,2 L-12,-9 Z" '
            'fill="#0f2937" stroke="#34d399" stroke-width="1.8" stroke-linejoin="round"/>'
            '<path d="M0,-10 L8,-6.5 L8,1.5 C8,7 4,11 0,13.5 C-4,11 -8,7 -8,1.5 L-8,-6.5 Z" '
            'fill="#34d399" opacity="0.16"/>'
            '<rect x="-4.5" y="0" width="9" height="7" rx="1.6" fill="#6ee7b7"/>'
            '<path d="M-2.8,0 L-2.8,-3.2 C-2.8,-5 2.8,-5 2.8,-3.2 L2.8,0" '
            'fill="none" stroke="#6ee7b7" stroke-width="1.7" stroke-linecap="round"/>'
            '<circle cx="0" cy="3.4" r="1.1" fill="#064e3b"/>'
            "</g>"
        )

    # Optional cozy steaming coffee mug held in front
    if coffee:
        parts.append(
            '<g transform="translate(18,50)">'
            '<path d="M6,-2 C11,-2 11,6 6,6" fill="none" stroke="#e2e8f0" stroke-width="2"/>'
            '<rect x="-7" y="-5" width="14" height="14" rx="2.8" fill="#f8fafc" stroke="#64748b" stroke-width="1.2"/>'
            '<rect x="-5" y="-3" width="10" height="4" rx="1" fill="#92400e"/>'
            '<path d="M-3,-8 Q-5,-12 -2,-15 M2,-8 Q0,-12 3,-15" '
            'fill="none" stroke="#7dd3fc" stroke-width="1.2" stroke-linecap="round" opacity="0.75"/>'
            "</g>"
        )

    parts.append("</g>")
    return "".join(parts)


def render_peeking_cat(
    x: float,
    edge_y: float,
    scale: float = 0.62,
    mood: str = "happy",
    eye_color: str = "#38bdf8",
    ear_inner: str = "#fda4af",
    prop: str = "none",
    scarf_color: str = "#38bdf8",
) -> str:
    """Renders a cute cat head + two tiny paws gripping a horizontal border at y = edge_y."""
    extras = []
    behind = []
    if prop == "glasses":
        extras.append(
            '<circle cx="-12" cy="0.5" r="8" fill="none" stroke="#7dd3fc" stroke-width="1.6"/>'
            '<circle cx="12" cy="0.5" r="8" fill="none" stroke="#7dd3fc" stroke-width="1.6"/>'
            '<line x1="-4" y1="0.5" x2="4" y2="0.5" stroke="#7dd3fc" stroke-width="1.6"/>'
        )
    elif prop == "wizard_hat":
        extras.append(
            '<g transform="translate(0,-20) rotate(-6)">'
            '<ellipse cx="0" cy="4" rx="34" ry="7" fill="#312e81" stroke="#818cf8" stroke-width="1.5"/>'
            '<path d="M-20,3 L-4,-39 C-2,-43 4,-42 5,-38 L20,3 Z" fill="#1e1b4b" stroke="#818cf8" stroke-width="1.5" stroke-linejoin="round"/>'
            '<path d="M-17,-3 Q0,1 17,-3" fill="none" stroke="#fbbf24" stroke-width="3.2" stroke-linecap="round"/>'
            '<path d="M-2,-22 L0,-27 L2,-22 L7,-20 L2,-18 L0,-13 L-2,-18 L-7,-20 Z" fill="#fde68a"/>'
            '<circle cx="8" cy="-11" r="1.6" fill="#38bdf8"/>'
            '<circle cx="-9" cy="-10" r="1.3" fill="#34d399"/>'
            "</g>"
            # Tiny sparkling magic wand on the right
            '<g transform="translate(36,8) rotate(22)">'
            '<line x1="0" y1="16" x2="0" y2="-10" stroke="#a78bfa" stroke-width="2.6" stroke-linecap="round"/>'
            '<path d="M0,-19 L2.4,-12.6 L9,-10.5 L2.4,-8.4 L0,-2 L-2.4,-8.4 L-9,-10.5 L-2.4,-12.6 Z" fill="#fbbf24"/>'
            '<circle cx="-10" cy="-18" r="1.5" fill="#7dd3fc"/>'
            '<circle cx="10" cy="-16" r="1.3" fill="#6ee7b7"/>'
            "</g>"
        )
    elif prop == "detective":
        extras.append(
            # Stylish fedora hat
            '<g transform="translate(0,-20) rotate(5)">'
            '<ellipse cx="0" cy="3" rx="32" ry="6" fill="#334155" stroke="#94a3b8" stroke-width="1.3"/>'
            '<path d="M-18,2 L-13,-16 C-8,-20 -2,-15 0,-17 C2,-15 8,-20 13,-16 L18,2 Z" '
            'fill="#1e293b" stroke="#94a3b8" stroke-width="1.3" stroke-linejoin="round"/>'
            '<path d="M-16,-2 Q0,1.5 16,-2" fill="none" stroke="#34d399" stroke-width="2.8"/>'
            "</g>"
            # Golden monocle + cute tiny mustache
            '<circle cx="12" cy="0.5" r="8.2" fill="#38bdf8" fill-opacity="0.1" stroke="#fbbf24" stroke-width="1.8"/>'
            '<path d="M20,3 Q24,14 20,21" fill="none" stroke="#fbbf24" stroke-width="1.0" stroke-dasharray="2 1.5"/>'
            '<path d="M0,10 C-4,8 -9,8 -12,11.5 C-9,13.5 -3.5,12.8 0,10.8 C3.5,12.8 9,13.5 12,11.5 C9,8 4,8 0,10 Z" fill="#1e293b"/>'
        )
    elif prop == "artist":
        extras.append(
            # Cute painter beret
            '<g transform="translate(-2,-20) rotate(-12)">'
            '<path d="M-24,3 C-28,-12 -10,-21 8,-19 C24,-17 28,-4 22,4 C10,1 -10,1 -24,3 Z" '
            'fill="#6366f1" stroke="#c4b5fd" stroke-width="1.3"/>'
            '<path d="M-2,-19 L1,-25" stroke="#c4b5fd" stroke-width="2.4" stroke-linecap="round"/>'
            "</g>"
            # Mini HSL color palette on the right
            '<g transform="translate(36,10) rotate(-10)">'
            '<ellipse cx="0" cy="0" rx="13" ry="10" fill="#fde68a" stroke="#92400e" stroke-width="1.2"/>'
            '<circle cx="-6" cy="-3" r="2.4" fill="#ef4444"/>'
            '<circle cx="0" cy="-5" r="2.4" fill="#38bdf8"/>'
            '<circle cx="6" cy="-2" r="2.4" fill="#34d399"/>'
            '<circle cx="4" cy="4" r="2.4" fill="#a78bfa"/>'
            '<circle cx="-5" cy="4" r="2.1" fill="#0d1117"/>'
            "</g>"
        )
    elif prop == "ninja_cloud":
        behind.append(
            # Fluffy CDN cloud base around the peeking ninja kitty
            '<g transform="translate(0,14)">'
            '<circle cx="-26" cy="4" r="12" fill="#134e4a" stroke="#34d399" stroke-width="1.2"/>'
            '<circle cx="26" cy="4" r="12" fill="#134e4a" stroke="#34d399" stroke-width="1.2"/>'
            '<circle cx="-13" cy="6" r="13" fill="#0f2f2c"/>'
            '<circle cx="13" cy="6" r="13" fill="#0f2f2c"/>'
            "</g>"
        )
        extras.append(
            # Glowing cyan ninja headband + fluttering tails
            '<path d="M-28,-11 Q0,-16 28,-11 L29,-5 Q0,-10 -29,-5 Z" fill="#0284c7" stroke="#7dd3fc" stroke-width="1"/>'
            '<rect x="-8" y="-14" width="16" height="6.5" rx="2" fill="#e2e8f0" stroke="#38bdf8" stroke-width="0.9"/>'
            '<path d="M27,-9 Q39,-14 45,-8 M27,-6 Q38,-6 43,0" fill="none" stroke="#38bdf8" stroke-width="3.2" stroke-linecap="round"/>'
        )
    elif prop == "nightcap":
        extras.append(
            # Cozy starry nightcap + gold padlock + floating Zzz
            '<g transform="translate(2,-18) rotate(12)">'
            '<path d="M-22,2 C-18,-20 6,-28 24,-14 C31,-9 33,-1 30,4 C23,-4 10,-6 18,3 Z" '
            'fill="#1e3a8a" stroke="#7dd3fc" stroke-width="1.3" stroke-linejoin="round"/>'
            '<rect x="-24" y="-1" width="46" height="7" rx="3.5" fill="#f8fafc" stroke="#94a3b8" stroke-width="1"/>'
            '<circle cx="31" cy="5" r="5" fill="#fde68a"/>'
            "</g>"
            '<g transform="translate(-35,10)">'
            '<rect x="-7" y="-1" width="14" height="11" rx="2.4" fill="#fbbf24" stroke="#92400e" stroke-width="1.2"/>'
            '<path d="M-4,-1 L-4,-6 C-4,-9.5 4,-9.5 4,-6 L4,-1" fill="none" stroke="#fde68a" stroke-width="2.2"/>'
            '<circle cx="0" cy="4.5" r="1.6" fill="#451a03"/>'
            "</g>"
            '<text x="34" y="-20" font-family="ui-monospace,monospace" font-size="11" font-weight="800" fill="#fde68a" opacity="0.85">z</text>'
            '<text x="42" y="-29" font-family="ui-monospace,monospace" font-size="14" font-weight="800" fill="#7dd3fc" opacity="0.7">Z</text>'
        )
    elif prop == "traffic":
        # Mini green pass paddle (left) & red stop paddle (right)
        extras.append(
            '<g transform="translate(-38,4) rotate(-18)">'
            '<line x1="0" y1="14" x2="0" y2="0" stroke="#94a3b8" stroke-width="2.4" stroke-linecap="round"/>'
            '<circle cx="0" cy="-6" r="8.5" fill="#10b981" stroke="#d1fae5" stroke-width="1.4"/>'
            '<path d="M-3.5,-6 L-1,-3.5 L4,-8.5" fill="none" stroke="#ffffff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>'
            "</g>"
            '<g transform="translate(38,4) rotate(18)">'
            '<line x1="0" y1="14" x2="0" y2="0" stroke="#94a3b8" stroke-width="2.4" stroke-linecap="round"/>'
            '<circle cx="0" cy="-6" r="8.5" fill="#ef4444" stroke="#fecaca" stroke-width="1.4"/>'
            '<line x1="-3.5" y1="-9.5" x2="3.5" y2="-2.5" stroke="#ffffff" stroke-width="2" stroke-linecap="round"/>'
            '<line x1="3.5" y1="-9.5" x2="-3.5" y2="-2.5" stroke="#ffffff" stroke-width="2" stroke-linecap="round"/>'
            "</g>"
        )
    elif prop == "antenna":
        extras.append(
            '<path d="M26,-34 Q35,-36 37,-27 M29,-40 Q42,-42 45,-29" '
            'fill="none" stroke="#38bdf8" stroke-width="1.8" stroke-linecap="round" opacity="0.85"/>'
        )
    elif prop == "box_parcel":
        extras.append(
            '<g transform="translate(34,11)">'
            '<rect x="-8" y="-6" width="16" height="12" rx="2" fill="#0284c7" stroke="#bae6fd" stroke-width="1.1"/>'
            '<line x1="-8" y1="-1" x2="8" y2="-1" stroke="#bae6fd" stroke-width="1"/>'
            '<line x1="0" y1="-6" x2="0" y2="6" stroke="#fde68a" stroke-width="1.6"/>'
            "</g>"
        )

    # Head sits so chin is just on edge_y (y=-20 in local coords), paws rest right across y=0!
    head = _cat_head_core(mood=mood, eye_color=eye_color, ear_inner=ear_inner)
    collar = (
        f'<rect x="-20" y="-1" width="40" height="7" rx="3.5" fill="{scarf_color}" '
        f'stroke="#0f172a" stroke-width="0.9" opacity="0.95"/>'
        '<circle cx="0" cy="4.2" r="3.4" fill="#fbbf24" stroke="#92400e" stroke-width="0.8"/>'
    )
    paws = (
        '<ellipse cx="-19" cy="2" rx="8.2" ry="5.2" fill="#eef2f7" stroke="#64748b" stroke-width="1.3"/>'
        '<path d="M-21.5,0.5 L-21.5,5.5 M-16.5,0.5 L-16.5,5.5" stroke="#94a3b8" stroke-width="0.95" stroke-linecap="round"/>'
        '<ellipse cx="19" cy="2" rx="8.2" ry="5.2" fill="#eef2f7" stroke="#64748b" stroke-width="1.3"/>'
        '<path d="M16.5,0.5 L16.5,5.5 M21.5,0.5 L21.5,5.5" stroke="#94a3b8" stroke-width="0.95" stroke-linecap="round"/>'
    )
    return (
        f'<g transform="translate({x:.1f},{edge_y:.1f}) scale({scale:.3f})">'
        f'<g transform="translate(0,-20)">{"".join(behind)}{head}{"".join(extras)}</g>'
        f"{collar}{paws}</g>"
    )


def render_sitting_cat(
    x: float,
    base_y: float,
    scale: float = 1.0,
    mood: str = "happy",
    eye_color: str = "#38bdf8",
    scarf_color: str = "#38bdf8",
    scarf_color2: str = "#818cf8",
    wave: bool = False,
    shield: bool = False,
    coffee: bool = False,
    glasses: bool = False,
    signal_waves: bool = False,
    glow_color: str = "",
    tag_text: str = "443",
    sparkles: bool = False,
) -> str:
    """Renders full sitting Remmy mascot with paws resting at y = base_y (local y = +68 -> shifted -68)."""
    parts = [f'<g transform="translate({x:.1f},{base_y:.1f}) scale({scale:.3f}) translate(0,-68)">']
    if glow_color:
        parts.append(f'<ellipse cx="0" cy="24" rx="64" ry="58" fill="{glow_color}" opacity="0.035"/>')
        parts.append(f'<ellipse cx="0" cy="24" rx="50" ry="46" fill="{glow_color}" opacity="0.045"/>')
        parts.append(f'<ellipse cx="0" cy="24" rx="36" ry="34" fill="{glow_color}" opacity="0.055"/>')
    # Subtle contact shadow under paws
    parts.append('<ellipse cx="0" cy="68.5" rx="28" ry="4.2" fill="#020617" opacity="0.45"/>')

    parts.append(
        _cat_body_sitting(
            scarf_color=scarf_color,
            scarf_color2=scarf_color2,
            wave=wave,
            shield=shield,
            coffee=coffee,
            tag_text=tag_text,
        )
    )
    parts.append(_cat_head_core(mood=mood, eye_color=eye_color))

    if glasses:
        parts.append(
            '<circle cx="-12" cy="0.5" r="8.1" fill="#38bdf8" fill-opacity="0.10" stroke="#7dd3fc" stroke-width="1.6"/>'
            '<circle cx="12" cy="0.5" r="8.1" fill="#38bdf8" fill-opacity="0.10" stroke="#7dd3fc" stroke-width="1.6"/>'
            '<line x1="-3.9" y1="0.5" x2="3.9" y2="0.5" stroke="#7dd3fc" stroke-width="1.6"/>'
        )
    if signal_waves:
        parts.append(
            '<path d="M29,-31 Q39,-34 42,-23 M33,-38 Q48,-41 51,-25" '
            'fill="none" stroke="#34d399" stroke-width="2.1" stroke-linecap="round" opacity="0.9"/>'
        )
    if sparkles:
        parts.append(
            '<path d="M-40,-24 L-38.2,-19.2 L-33.5,-17.5 L-38.2,-15.8 L-40,-11 L-41.8,-15.8 L-46.5,-17.5 L-41.8,-19.2 Z" fill="#fde68a" opacity="0.92"/>'
            '<circle cx="-46" cy="4" r="2.2" fill="#38bdf8" opacity="0.8"/>'
            '<circle cx="44" cy="-6" r="2.4" fill="#34d399" opacity="0.85"/>'
        )
    parts.append("</g>")
    return "".join(parts)


def render_sleeping_cat(x: float, base_y: float, scale: float = 0.55, accent: str = "#34d399") -> str:
    """Cute compact curled-up napping cat resting on top of a terminal/card bar at y = base_y."""
    return (
        f'<g transform="translate({x:.1f},{base_y:.1f}) scale({scale:.3f}) translate(0,-20)">'
        '<ellipse cx="0" cy="20" rx="34" ry="3.2" fill="#020617" opacity="0.4"/>'
        # Curled sleepy loaf body
        '<path d="M-30,19 C-32,1 -16,-8 4,-7 C22,-6 32,4 30,19 Z" '
        'fill="#27344b" stroke="#64748b" stroke-width="1.5"/>'
        # Cozy tail wrapped in front
        '<path d="M26,15 C16,22 -2,21 -10,16" fill="none" stroke="#eef2f7" stroke-width="6.5" stroke-linecap="round"/>'
        '<path d="M18,18 C11,21 2,20 -5,17" fill="none" stroke="#27344b" stroke-width="2" stroke-dasharray="4 4"/>'
        # Tucked sleeping head on the left
        '<g transform="translate(-14,6)">'
        '<path d="M-14,-4 L-16,-19 L-4,-11 Z" fill="#27344b" stroke="#64748b" stroke-width="1.3" stroke-linejoin="round"/>'
        '<path d="M10,-5 L13,-19 L2,-11 Z" fill="#27344b" stroke="#64748b" stroke-width="1.3" stroke-linejoin="round"/>'
        '<path d="M-13,-7 L-14,-15 L-7,-10 Z" fill="#fda4af" opacity="0.85"/>'
        '<path d="M9,-7 L11,-15 L4,-10 Z" fill="#fda4af" opacity="0.85"/>'
        '<ellipse cx="-2" cy="1" rx="17" ry="13" fill="#eef2f7" stroke="#64748b" stroke-width="1.3"/>'
        '<path d="M-11,1 Q-8,4.2 -5,1 M1,1 Q4,4.2 7,1" fill="none" stroke="#1e293b" stroke-width="1.8" stroke-linecap="round"/>'
        '<ellipse cx="-11" cy="5" rx="3.2" ry="1.7" fill="#fb7185" opacity="0.35"/>'
        '<ellipse cx="7" cy="5" rx="3.2" ry="1.7" fill="#fb7185" opacity="0.35"/>'
        '<path d="M-3.5,4.5 L-0.5,4.5 L-2,6.5 Z" fill="#fb7185"/>'
        "</g>"
        f'<text x="16" y="-12" font-family="ui-monospace,monospace" font-size="11" font-weight="700" fill="{accent}" opacity="0.85">z</text>'
        '<text x="25" y="-20" font-family="ui-monospace,monospace" font-size="13.5" font-weight="700" fill="#7dd3fc" opacity="0.65">z</text>'
        "</g>"
    )


def render_mood_badge_cat(
    cx: float,
    cy: float,
    scale: float = 0.44,
    mood: str = "curious",
    eye_color: str = "#38bdf8",
    badge_bg: str = "#0f172a",
    badge_stroke: str = "#38bdf8",
    extra_mark: str = "",
) -> str:
    """Compact circular cat-head avatar badge (ideal for inside card corners, e.g. fail2ban stages)."""
    head = _cat_head_core(mood=mood, eye_color=eye_color)
    mark_svg = ""
    if extra_mark == "?":
        mark_svg = '<text x="27" y="-21" font-family="system-ui,sans-serif" font-size="22" font-weight="800" fill="#7dd3fc">?</text>'
    elif extra_mark == "puff":
        mark_svg = (
            '<path d="M22,-27 L27,-22 M29,-29 L27,-22 M34,-23 L27,-22 M28,-15 L27,-22" '
            'stroke="#fb923c" stroke-width="3" stroke-linecap="round"/>'
        )
    elif extra_mark == "ban":
        mark_svg = (
            '<g transform="translate(26,-22)">'
            '<circle cx="0" cy="0" r="10" fill="#dc2626" stroke="#fecaca" stroke-width="2"/>'
            '<line x1="-5" y1="-5" x2="5" y2="5" stroke="#ffffff" stroke-width="2.6" stroke-linecap="round"/>'
            "</g>"
        )
    elif extra_mark == "dots":
        mark_svg = '<text x="21" y="-22" font-family="ui-monospace,monospace" font-size="16" font-weight="800" fill="#fde68a">…</text>'

    return (
        f'<g transform="translate({cx:.1f},{cy:.1f}) scale({scale:.3f})">'
        f'<circle cx="0" cy="-2" r="41" fill="{badge_bg}" stroke="{badge_stroke}" stroke-width="2.4" stroke-opacity="0.7"/>'
        f'<g transform="translate(0,4) scale(0.92)">{head}</g>'
        f"{mark_svg}</g>"
    )


def render_mini_accent_cat(cx: float, cy: float, accent: str, bg: str, scale: float = 0.27) -> str:
    """Tiny stylized cat head tinted with a theme's procedural accent color (for showcase cards)."""
    return (
        f'<g transform="translate({cx:.1f},{cy:.1f}) scale({scale:.3f})">'
        f'<circle cx="0" cy="0" r="40" fill="{accent}" opacity="0.14"/>'
        f'<path d="M-21,-7 L-25,-30 C-25,-33 -20,-34 -18,-31 L-4,-19 Z" fill="{accent}"/>'
        f'<path d="M21,-7 L25,-30 C25,-33 20,-34 18,-31 L4,-19 Z" fill="{accent}"/>'
        f'<path d="M0,-21 C18,-21 29,-12 29,2 C29,14 19,22 0,22 C-19,22 -29,14 -29,2 C-29,-12 -18,-21 0,-21 Z" fill="{accent}"/>'
        f'<circle cx="-11" cy="1" r="4.6" fill="{bg}"/>'
        f'<circle cx="11" cy="1" r="4.6" fill="{bg}"/>'
        f'<circle cx="-12.4" cy="-0.4" r="1.5" fill="{accent}"/>'
        f'<circle cx="9.6" cy="-0.4" r="1.5" fill="{accent}"/>'
        f'<path d="M-2.8,6.5 L2.8,6.5 L0,9.5 Z" fill="{bg}" opacity="0.9"/>'
        f'<path d="M-5.5,11.5 Q-2.6,14.5 0,11 Q2.6,14.5 5.5,11.5" fill="none" stroke="{bg}" stroke-width="2.2" stroke-linecap="round"/>'
        "</g>"
    )


def render_paw_prints(points: list[tuple[float, float, float]], color: str = "#38bdf8", opacity: float = 0.22) -> str:
    """Subtle decorative tiny cat paw prints at [(x, y, angle_deg), ...]."""
    out = [f'<g fill="{color}" opacity="{opacity:.2f}">']
    for x, y, ang in points:
        out.append(
            f'<g transform="translate({x:.1f},{y:.1f}) rotate({ang:.1f})">'
            '<ellipse cx="0" cy="2.2" rx="3.4" ry="2.6"/>'
            '<circle cx="-3.6" cy="-1.6" r="1.35"/>'
            '<circle cx="-1.3" cy="-3.2" r="1.35"/>'
            '<circle cx="1.3" cy="-3.2" r="1.35"/>'
            '<circle cx="3.6" cy="-1.6" r="1.35"/>'
            "</g>"
        )
    out.append("</g>")
    return "".join(out)


def build_standalone_mascot_svg() -> str:
    """Builds the standalone 380x380 vector mascot emblem (Remmy · Страж порта 443)."""
    hero = render_sitting_cat(
        x=188,
        base_y=282,
        scale=2.05,
        mood="happy",
        eye_color="#38bdf8",
        scarf_color="#38bdf8",
        scarf_color2="#818cf8",
        wave=True,
        shield=True,
        signal_waves=True,
        tag_text="443",
        sparkles=False,
    )
    paws = render_paw_prints(
        [(56, 78, -24), (326, 94, 28), (58, 280, -35), (326, 272, 22)],
        color="#7dd3fc",
        opacity=0.22,
    )
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 380 380" width="380" height="380" role="img" aria-label="Remmy — easy-remna cat mascot">
  <defs>
    <linearGradient id="m-bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#0b1020"/>
      <stop offset="55%" stop-color="#111a38"/>
      <stop offset="100%" stop-color="#0c2536"/>
    </linearGradient>
    <linearGradient id="m-ring" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#38bdf8"/>
      <stop offset="50%" stop-color="#818cf8"/>
      <stop offset="100%" stop-color="#34d399"/>
    </linearGradient>
    <radialGradient id="m-glow" cx="50%" cy="46%" r="48%">
      <stop offset="0%" stop-color="#38bdf8" stop-opacity="0.26"/>
      <stop offset="55%" stop-color="#818cf8" stop-opacity="0.10"/>
      <stop offset="100%" stop-color="#0b1020" stop-opacity="0"/>
    </radialGradient>
    <pattern id="m-dots" width="22" height="22" patternUnits="userSpaceOnUse">
      <circle cx="2" cy="2" r="1.1" fill="#94a3b8" opacity="0.16"/>
    </pattern>
  </defs>

  <!-- Outer rounded emblem -->
  <rect x="6" y="6" width="368" height="368" rx="48" fill="url(#m-bg)" stroke="url(#m-ring)" stroke-width="3.5"/>
  <rect x="8" y="8" width="364" height="364" rx="46" fill="url(#m-dots)"/>
  <circle cx="190" cy="176" r="150" fill="url(#m-glow)"/>

  <!-- Subtle orbital ring -->
  <circle cx="190" cy="176" r="126" fill="none" stroke="url(#m-ring)" stroke-width="1.4" stroke-dasharray="6 6" opacity="0.45"/>
  {paws}

  <!-- Sparkles -->
  <path d="M84,116 L87,124 L95,127 L87,130 L84,138 L81,130 L73,127 L81,124 Z" fill="#fde68a" opacity="0.92"/>
  <path d="M298,136 L300.2,141.8 L306,144 L300.2,146.2 L298,152 L295.8,146.2 L290,144 L295.8,141.8 Z" fill="#6ee7b7" opacity="0.9"/>
  <circle cx="78" cy="186" r="3.4" fill="#38bdf8" opacity="0.75"/>
  <circle cx="308" cy="208" r="3.0" fill="#a78bfa" opacity="0.75"/>
  <circle cx="122" cy="64" r="2.6" fill="#34d399" opacity="0.7"/>

  <!-- Platform bar under mascot -->
  <rect x="64" y="280" width="252" height="6" rx="3" fill="url(#m-ring)" opacity="0.75"/>

  <!-- Hero Remmy cat -->
  {hero}

  <!-- Nameplate -->
  <text x="190" y="318" text-anchor="middle" font-family="system-ui,-apple-system,Segoe UI,Roboto,sans-serif" font-size="25" font-weight="800" fill="#f8fafc" letter-spacing="1.2">REMMY</text>
  <rect x="92" y="329" width="196" height="27" rx="13.5" fill="#162137" stroke="#38bdf8" stroke-opacity="0.55"/>
  <text x="190" y="347" text-anchor="middle" font-family="ui-monospace,SFMono-Regular,Menlo,monospace" font-size="12" font-weight="700" fill="#7dd3fc">Страж порта 443</text>
</svg>
"""
