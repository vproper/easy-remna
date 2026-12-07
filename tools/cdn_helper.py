#!/usr/bin/env python3
"""
tools/cdn_helper.py — управление пресетами CDN-фронтов для обхода «белых списков»
                      с единственного зарубежного VPS (VK Cloud CDN, Yandex Cloud CDN,
                      EdgeCenter, Selectel, Gcore, Cloudflare, Fastly, AWS CloudFront, custom).

Функции:
  - list-providers   : таблица поддерживаемых CDN с рейтингом для БС
  - get-preset       : JSON-пресет провайдера (для bash)
  - fetch-cidrs      : загрузка, валидация и схлопывание IPv4/IPv6 CIDR (ipaddress.collapse_addresses)
  - add-front        : добавить/обновить CDN-фронт в /etc/easy-remna/cdn-fronts.json
  - remove-front     : удалить CDN-фронт по tag или domain
  - list-fronts      : показать активные CDN-фронты
  - server-names     : вывести уникальные валидные домены для Nginx server_name
  - active-providers : вывести список уникальных id провайдеров из cdn-fronts.json
  - generate-guide   : сгенерировать пошаговую шпаргалку настройки ЛК CDN с точными значениями

Использует ТОЛЬКО стандартную библиотеку Python 3 (без pip-зависимостей).
"""

from __future__ import annotations

import argparse
import ipaddress
import json
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional, Tuple


DOMAIN_RE = re.compile(
    r"^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,63}$"
)
DEFAULT_PROVIDERS_FILE = Path(__file__).resolve().parent.parent / "config" / "cdn-providers.json"


def load_catalog(path: Path = DEFAULT_PROVIDERS_FILE) -> Dict[str, Dict[str, Any]]:
    raw = json.loads(path.read_text(encoding="utf-8"))
    return {p["id"]: p for p in raw.get("providers", [])}


def load_catalog_list(path: Path = DEFAULT_PROVIDERS_FILE) -> List[Dict[str, Any]]:
    raw = json.loads(path.read_text(encoding="utf-8"))
    return list(raw.get("providers", []))


def is_valid_domain(value: str) -> bool:
    return bool(value and DOMAIN_RE.match(value.strip()))


def parse_cidrs_from_payload(source_type: str, raw_text: str) -> List[str]:
    """Извлекает список IP/CIDR строк из поддерживаемых форматов публичных фидов."""
    out: List[str] = []
    if source_type == "text_lines":
        for line in raw_text.splitlines():
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            out.append(line.split()[0])
        return out

    data = json.loads(raw_text)
    if source_type == "gcore_json":
        if isinstance(data, dict):
            out.extend(data.get("addresses") or [])
            out.extend(data.get("addresses_v6") or [])
    elif source_type == "fastly_json":
        if isinstance(data, dict):
            out.extend(data.get("addresses") or [])
            out.extend(data.get("ipv6_addresses") or [])
    elif source_type == "aws_cloudfront":
        if isinstance(data, dict):
            for item in data.get("prefixes") or []:
                if str(item.get("service", "")).upper() == "CLOUDFRONT" and item.get("ip_prefix"):
                    out.append(item["ip_prefix"])
            for item in data.get("ipv6_prefixes") or []:
                if str(item.get("service", "")).upper() == "CLOUDFRONT" and item.get("ipv6_prefix"):
                    out.append(item["ipv6_prefix"])
    elif source_type == "ripestat_asn":
        prefixes = (data.get("data") or {}).get("prefixes") if isinstance(data, dict) else []
        for item in prefixes or []:
            if isinstance(item, dict) and item.get("prefix"):
                out.append(str(item["prefix"]))
    elif source_type == "json_prefixes":
        if isinstance(data, list):
            for item in data:
                if isinstance(item, str):
                    out.append(item)
                elif isinstance(item, dict):
                    p = item.get("prefix") or item.get("cidr") or item.get("ip_prefix") or item.get("ipv6_prefix")
                    if p:
                        out.append(str(p))
        elif isinstance(data, dict):
            for key in ("prefixes", "ipv4_prefixes", "ipv6_prefixes", "cidrs", "addresses", "addresses_v6"):
                for item in data.get(key) or []:
                    if isinstance(item, str):
                        out.append(item)
                    elif isinstance(item, dict):
                        p = item.get("prefix") or item.get("cidr") or item.get("ip_prefix") or item.get("ipv6_prefix")
                        if p:
                            out.append(str(p))
    return out


def collapse_valid_cidrs(raw_items: Iterable[str]) -> List[str]:
    """Валидирует, отбрасывает мусор/мультикаст/unspecified и схлопывает смежные подсети."""
    v4: List[ipaddress.IPv4Network] = []
    v6: List[ipaddress.IPv6Network] = []
    for token in raw_items:
        t = str(token).strip()
        if not t:
            continue
        try:
            net = ipaddress.ip_network(t, strict=False)
        except ValueError:
            continue
        # Защита от случайного 0.0.0.0/0 или ::/0 в фиде (нельзя доверять всему интернету!)
        if net.prefixlen == 0:
            continue
        if isinstance(net, ipaddress.IPv4Network):
            if net.prefixlen < 8:
                continue
            v4.append(net)
        else:
            if net.prefixlen < 19:
                continue
            v6.append(net)

    collapsed_v4 = [str(n) for n in ipaddress.collapse_addresses(v4)]
    collapsed_v6 = [str(n) for n in ipaddress.collapse_addresses(v6)]
    return collapsed_v4 + collapsed_v6


def _http_get_text(url: str, timeout: int = 12) -> str:
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": "easy-remna/1.0 (+https://github.com/vproper/easy-remna)",
            "Accept": "application/json, text/plain, */*",
        },
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read().decode("utf-8", errors="replace")


def load_fronts(path: Path) -> Dict[str, Any]:
    if not path.exists():
        return {"schema_version": 1, "fronts": []}
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        return {"schema_version": 1, "fronts": []}
    data.setdefault("schema_version", 1)
    data.setdefault("fronts", [])
    return data


def save_fronts(path: Path, data: Dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    tmp.replace(path)
    try:
        path.chmod(0o600)
    except OSError:
        pass


def make_front_tag(provider: str, domain: str, existing_tags: set) -> str:
    base = re.sub(r"[^a-z0-9-]+", "-", f"{provider}-{domain.split('.')[0]}".lower()).strip("-")
    base = base[:24] or provider
    if base not in existing_tags:
        return base
    i = 2
    while f"{base}-{i}" in existing_tags:
        i += 1
    return f"{base}-{i}"


def resolve_realip_header(providers: List[str], catalog: Dict[str, Dict[str, Any]], explicit: str = "") -> str:
    if explicit:
        return explicit
    unique = [p for p in dict.fromkeys(providers) if p in catalog]
    if len(unique) == 1:
        return str(catalog[unique[0]].get("realip_header", "X-Forwarded-For"))
    # При нескольких разных CDN (напр. VK + Cloudflare) универсален X-Forwarded-For
    headers = {str(catalog[p].get("realip_header", "X-Forwarded-For")) for p in unique}
    if len(headers) == 1:
        return next(iter(headers))
    return "X-Forwarded-For"


def render_guide(
    preset: Dict[str, Any],
    origin_domain: str,
    cdn_domain: str,
    cdn_sni: str,
    cdn_path: str,
    host_header_to_origin: str = "",
    origin_header: str = "",
    origin_secret: str = "",
    proxy_sub: bool = False,
    sub_prefix: str = "",
    download_domain: str = "",
) -> str:
    norm_path = "/" + cdn_path.strip("/")
    host_origin = host_header_to_origin or origin_domain
    sp = sub_prefix.strip("/")

    if origin_header and origin_secret:
        origin_secret_step = (
            f"Защита origin от прямого сканирования (ВКЛ): в настройках заголовков запроса к источнику "
            f"(Origin Request Headers) добавьте заголовок:  {origin_header}: {origin_secret}"
        )
    else:
        origin_secret_step = (
            "Защита origin (опционально): можно включить секретный заголовок к источнику флагом "
            "'--origin-secret', чтобы прямые запросы мимо CDN получали 404."
        )

    if proxy_sub and sp:
        proxy_sub_step = (
            f"Зеркало подписок через CDN (ВКЛ): добавьте ВТОРОЕ правило кэша для пути «/{sp}/*» "
            f"с TTL = 0 (не кэшировать). Клиенты за БС смогут обновлять подписку по адресу: "
            f"https://{cdn_domain}/{sp}/<shortUuid>"
        )
    else:
        proxy_sub_step = (
            "Зеркало подписок через CDN: выключено (можно включить флагом '--proxy-sub', "
            "чтобы обновлять подписки прямо через белый CDN)."
        )

    lines: List[str] = [
        "=" * 78,
        f"easy-remna · Инструкция настройки CDN-фронта: {preset['name']} ({preset['id']})",
        f"Пригодность для БС (РФ): {preset.get('tier_label', '—')}",
        "=" * 78,
        "",
        "Схема работы (ОДИН зарубежный VPS, без второго РФ-сервера, БЕЗ Reality):",
        f"  Клиент (РФ) ─HTTPS:443 (SNI/Host: {cdn_sni})─▶ {preset['name']} ({cdn_domain})",
        f"              ─HTTPS:443 (SNI: {origin_domain}, XHTTP packet-up)─▶ Ваш VPS ({origin_domain})",
        "",
        "Ключевые параметры для копирования:",
        f"  • Origin (источник):          https://{origin_domain}:443",
        f"  • Origin SNI:                 {origin_domain}  (валидный Let's Encrypt ECDSA на VPS)",
        f"  • Origin Host header:         {host_origin}",
        f"  • Клиентский CDN-домен:       {cdn_domain}",
        f"  • Клиентский SNI / Host:      {cdn_sni} / {cdn_domain}",
        f"  • Путь XHTTP (packet-up):     {norm_path}  (правило без кэша: {norm_path}*)",
        f"  • Анти-кэш на VPS (Nginx):    Cache-Control: no-store, max-age=0 + gzip off (уже включено)",
        f"  • Real-IP заголовок:          {preset.get('realip_header', 'X-Forwarded-For')}",
        f"  • Рекомендуемый POST чанк:    scMaxEachPostBytes={preset.get('sc_max_post_bytes', 500000)}, "
        f"scMinPostsIntervalMs={preset.get('sc_min_interval_ms', 30)}",
    ]
    if origin_header and origin_secret:
        lines.append(f"  • Origin-Verify заголовок:    {origin_header}: {origin_secret}")
    if proxy_sub and sp:
        lines.append(f"  • URL подписки через CDN:     https://{cdn_domain}/{sp}/<shortUuid>  (правило без кэша: /{sp}/*)")
    if download_domain:
        lines.append(f"  • Split downloadSettings:     upload POST → {cdn_domain} | download GET → {download_domain}")
    if preset.get("dashboard_url"):
        lines.append(f"  • Личный кабинет CDN:         {preset['dashboard_url']}")

    lines.extend(["", "Пошаговая настройка в панели CDN:"])
    for idx, step in enumerate(preset.get("setup_steps", []), 1):
        rendered = step.format(
            origin_domain=origin_domain,
            cdn_domain=cdn_domain,
            cdn_sni=cdn_sni,
            cdn_path=norm_path,
            host_header_to_origin=host_origin,
            origin_secret_step=origin_secret_step,
            proxy_sub_step=proxy_sub_step,
        )
        lines.append(f"  {idx}. {rendered}")

    notes = preset.get("notes") or []
    if notes:
        lines.extend(["", "Важные замечания и ограничения:"])
        for n in notes:
            lines.append(f"  • {n}")

    lines.extend([
        "",
        "Проверка после настройки CDN (выполните на сервере):",
        "  sudo easy-remna whitelist cdn-test",
        "  sudo easy-remna whitelist update-cdn-ips",
        "",
        "Добавить второй резервный CDN (например Yandex или EdgeCenter для отказоустойчивости):",
        "  sudo easy-remna whitelist cdn-add --provider yandex --domain cdn2.example.com",
        "=" * 78,
    ])
    return "\n".join(lines) + "\n"


# ---------------------------------------------------------------------------
# CLI subcommands
# ---------------------------------------------------------------------------

def cmd_list_providers(args: argparse.Namespace) -> None:
    import os
    items = load_catalog_list(Path(args.catalog))
    if args.json:
        print(json.dumps(items, indent=2, ensure_ascii=False))
        return
    lang = (args.lang or os.environ.get("UI_LANG", "ru")).lower()
    if lang == "en":
        tier_en = {
            "high": "High (RU cloud / whitelist)",
            "medium": "Medium (global CDN)",
            "custom": "Depends on your proxy/CDN",
        }
        print("Supported CDN presets (single-VPS whitelist bypass, XHTTP packet-up):")
        print(f"  {'#':>2}  {'ID':<11} {'Provider':<27} {'Region':<6} {'Whitelist suitability'}")
        print("  " + "-" * 78)
        for i, p in enumerate(items, 1):
            tl = tier_en.get(p.get("ru_whitelist_tier", ""), p.get("tier_label", ""))
            print(f"  {i:>2}) {p['id']:<11} {p['name']:<27} {p['region']:<6} {tl}")
        print("\nNote: requires your own CDN account + a TTL=0 (no-cache) rule for the XHTTP path.")
        return
    print("Поддерживаемые CDN-пресеты (обход БС с одного зарубежного VPS, XHTTP packet-up):")
    print(f"  {'#':>2}  {'ID':<11} {'Провайдер':<27} {'Регион':<6} {'Пригодность для БС'}")
    print("  " + "-" * 78)
    for i, p in enumerate(items, 1):
        print(f"  {i:>2}) {p['id']:<11} {p['name']:<27} {p['region']:<6} {p['tier_label']}")
    print("\nПримечание: требуется собственный аккаунт выбранного CDN + правило TTL=0 (без кэша) на путь XHTTP.")


def cmd_get_preset(args: argparse.Namespace) -> None:
    cat = load_catalog(Path(args.catalog))
    pid = args.provider.lower().strip()
    if pid not in cat:
        raise SystemExit(f"Неизвестный CDN-провайдер: '{pid}'. Доступны: {', '.join(cat.keys())}")
    if args.field:
        val = cat[pid].get(args.field, "")
        print(val if not isinstance(val, (dict, list)) else json.dumps(val, ensure_ascii=False))
    else:
        print(json.dumps(cat[pid], indent=2, ensure_ascii=False))


def cmd_fetch_cidrs(args: argparse.Namespace) -> None:
    cat = load_catalog(Path(args.catalog))
    raw_providers = [p.strip().lower() for p in re.split(r"[\s,]+", args.providers or "") if p.strip()]
    collected: List[str] = []
    stats: Dict[str, int] = {}
    warnings: List[str] = []

    if not args.offline:
        for pid in dict.fromkeys(raw_providers):
            preset = cat.get(pid)
            if not preset:
                warnings.append(f"unknown provider '{pid}'")
                continue
            p_count = 0
            for src in preset.get("ip_sources") or []:
                url = src["url"]
                stype = src["type"]
                try:
                    body = _http_get_text(url, timeout=args.timeout)
                    parsed = parse_cidrs_from_payload(stype, body)
                    collected.extend(parsed)
                    p_count += len(parsed)
                except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, OSError) as exc:
                    warnings.append(f"{pid} ({url}): {exc}")
            stats[pid] = p_count

    if args.extra:
        for tok in re.split(r"[\s,;]+", args.extra):
            if tok.strip():
                collected.append(tok.strip())

    collapsed = collapse_valid_cidrs(collected)
    header = resolve_realip_header(raw_providers, cat, explicit=args.explicit_header or "")

    out_path = Path(args.output)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    # Если все онлайн-источники упали, не затираем ранее сохранённый непустой кэш!
    if not collapsed and raw_providers and not args.offline and out_path.exists() and out_path.stat().st_size > 0 and not args.extra:
        existing = [ln.strip() for ln in out_path.read_text(encoding="utf-8").splitlines() if ln.strip()]
        collapsed = collapse_valid_cidrs(existing)
        warnings.append("preserved previously cached CIDRs because remote feeds were unreachable")
    else:
        out_path.write_text(("\n".join(collapsed) + "\n") if collapsed else "", encoding="utf-8")
        try:
            out_path.chmod(0o644)
        except OSError:
            pass

    for w in warnings:
        print(f"[warn] cdn_helper: {w}", file=sys.stderr)

    print(
        json.dumps(
            {
                "count": len(collapsed),
                "realip_header": header,
                "providers": list(dict.fromkeys(raw_providers)),
                "raw_per_provider": stats,
                "warnings": len(warnings),
            },
            ensure_ascii=False,
        )
    )


def cmd_add_front(args: argparse.Namespace) -> None:
    cat = load_catalog(Path(args.catalog))
    pid = args.provider.lower().strip()
    if pid not in cat:
        raise SystemExit(f"Неизвестный провайдер: '{pid}'. Доступны: {', '.join(cat.keys())}")
    domain = args.domain.strip().lower().removeprefix("https://").removeprefix("http://").split("/")[0]
    if not domain:
        raise SystemExit("Укажите --domain CDN-фронта.")
    sni = (args.sni or domain).strip().lower()
    host_hdr = (args.host_header or domain).strip().lower()
    dl_dom = (args.download_domain or "").strip().lower()
    dl_path = (args.download_path or "").strip()

    fpath = Path(args.file)
    data = load_fronts(fpath)
    fronts: List[Dict[str, Any]] = data["fronts"]
    existing_tags = {f.get("tag") for f in fronts if f.get("tag")}

    preset = cat[pid]
    match_idx: Optional[int] = None
    for idx, f in enumerate(fronts):
        if (args.tag and f.get("tag") == args.tag) or f.get("domain") == domain:
            match_idx = idx
            break

    tag = args.tag or (fronts[match_idx]["tag"] if match_idx is not None else make_front_tag(pid, domain, existing_tags))
    entry: Dict[str, Any] = {
        "tag": tag,
        "provider": pid,
        "provider_name": preset["name"],
        "short_label": preset.get("short_label", pid.upper()),
        "domain": domain,
        "sni": sni,
        "host_header": host_hdr,
        "origin_host": (args.origin_host or "").strip().lower(),
        "sc_max_post_bytes": int(args.sc_max_post or preset.get("sc_max_post_bytes", 500000)),
        "sc_min_interval_ms": int(preset.get("sc_min_interval_ms", 30)),
        "xpadding_bytes": str(preset.get("xpadding_bytes", "100-1000")),
        "download_domain": dl_dom,
        "download_path": dl_path,
        "remark": (args.remark or "").strip()[:35],
        "note": args.note or "",
    }
    if match_idx is not None:
        fronts[match_idx] = entry
        action = "updated"
    else:
        fronts.append(entry)
        action = "added"

    save_fronts(fpath, data)
    print(json.dumps({"action": action, "front": entry, "total": len(fronts)}, ensure_ascii=False))


def cmd_remove_front(args: argparse.Namespace) -> None:
    fpath = Path(args.file)
    data = load_fronts(fpath)
    key = args.target.strip().lower()
    before = len(data["fronts"])
    data["fronts"] = [
        f for f in data["fronts"]
        if str(f.get("tag", "")).lower() != key and str(f.get("domain", "")).lower() != key
    ]
    removed = before - len(data["fronts"])
    save_fronts(fpath, data)
    print(json.dumps({"removed": removed, "total": len(data["fronts"])}, ensure_ascii=False))
    if removed == 0:
        raise SystemExit(f"CDN-фронт '{args.target}' не найден.")


def cmd_list_fronts(args: argparse.Namespace) -> None:
    fpath = Path(args.file)
    data = load_fronts(fpath)
    fronts = data.get("fronts") or []
    if args.json:
        print(json.dumps(fronts, indent=2, ensure_ascii=False))
        return
    if not fronts:
        print("  (CDN-фронты ещё не добавлены; используйте 'easy-remna whitelist cdn-add --provider vk --domain <cdn-domain>')")
        return
    print(f"  {'TAG':<20} {'CDN':<10} {'ДОМЕН (клиент)':<26} {'ПОДКЛЮЧЕНИЕ В ПОДПИСКЕ':<28} {'SPLIT DL'}")
    print("  " + "-" * 106)
    for f in fronts:
        lbl = f.get("short_label") or str(f.get("provider", "CDN")).upper()
        rmk = f.get("remark") or f"Обход БС · {lbl}"
        print(
            f"  {str(f.get('tag','')):<20} "
            f"{str(f.get('provider','')):<10} "
            f"{str(f.get('domain','')):<26} "
            f"{str(rmk):<28} "
            f"{f.get('download_domain') or '—'}"
        )


def cmd_server_names(args: argparse.Namespace) -> None:
    fpath = Path(args.file)
    names: List[str] = []
    if fpath.exists():
        for f in load_fronts(fpath).get("fronts") or []:
            for k in ("domain", "host_header", "origin_host", "download_domain"):
                v = str(f.get(k) or "").strip().lower()
                if is_valid_domain(v):
                    names.append(v)
    for extra in args.extra:
        v = extra.strip().lower()
        if is_valid_domain(v):
            names.append(v)
    print(" ".join(dict.fromkeys(names)))


def cmd_active_providers(args: argparse.Namespace) -> None:
    fpath = Path(args.file)
    provs: List[str] = []
    if fpath.exists():
        for f in load_fronts(fpath).get("fronts") or []:
            p = str(f.get("provider") or "").strip().lower()
            if p:
                provs.append(p)
    if args.primary:
        p = args.primary.strip().lower()
        if p:
            provs.append(p)
    print(",".join(dict.fromkeys(provs)))


def cmd_generate_guide(args: argparse.Namespace) -> None:
    cat = load_catalog(Path(args.catalog))
    pid = args.provider.lower().strip()
    if pid not in cat:
        raise SystemExit(f"Неизвестный провайдер: '{pid}'")
    text = render_guide(
        preset=cat[pid],
        origin_domain=args.origin_domain,
        cdn_domain=args.cdn_domain or args.origin_domain,
        cdn_sni=args.cdn_sni or args.cdn_domain or args.origin_domain,
        cdn_path=args.cdn_path,
        host_header_to_origin=args.host_header_to_origin or args.origin_domain,
        origin_header=args.origin_header or "",
        origin_secret=args.origin_secret or "",
        proxy_sub=args.proxy_sub,
        sub_prefix=args.sub_prefix or "",
        download_domain=args.download_domain or "",
    )
    if args.output:
        out = Path(args.output)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(text, encoding="utf-8")
        try:
            out.chmod(0o600)
        except OSError:
            pass
    if not args.quiet:
        print(text, end="")


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description="easy-remna CDN whitelist bypass helper")
    p.add_argument("--catalog", default=str(DEFAULT_PROVIDERS_FILE))
    sub = p.add_subparsers(dest="cmd", required=True)

    pl = sub.add_parser("list-providers")
    pl.add_argument("--json", action="store_true")
    pl.add_argument("--lang", default="")
    pl.set_defaults(func=cmd_list_providers)

    pg = sub.add_parser("get-preset")
    pg.add_argument("provider")
    pg.add_argument("--field", default="")
    pg.set_defaults(func=cmd_get_preset)

    pf = sub.add_parser("fetch-cidrs")
    pf.add_argument("--providers", default="")
    pf.add_argument("--extra", default="")
    pf.add_argument("--explicit-header", default="")
    pf.add_argument("--timeout", type=int, default=12)
    pf.add_argument("--offline", action="store_true")
    pf.add_argument("--output", required=True)
    pf.set_defaults(func=cmd_fetch_cidrs)

    pa = sub.add_parser("add-front")
    pa.add_argument("--file", required=True)
    pa.add_argument("--provider", required=True)
    pa.add_argument("--domain", required=True)
    pa.add_argument("--sni", default="")
    pa.add_argument("--host-header", default="")
    pa.add_argument("--origin-host", default="")
    pa.add_argument("--tag", default="")
    pa.add_argument("--sc-max-post", type=int, default=0)
    pa.add_argument("--download-domain", default="")
    pa.add_argument("--download-path", default="")
    pa.add_argument("--remark", default="")
    pa.add_argument("--note", default="")
    pa.set_defaults(func=cmd_add_front)

    pr = sub.add_parser("remove-front")
    pr.add_argument("--file", required=True)
    pr.add_argument("target")
    pr.set_defaults(func=cmd_remove_front)

    plf = sub.add_parser("list-fronts")
    plf.add_argument("--file", required=True)
    plf.add_argument("--json", action="store_true")
    plf.set_defaults(func=cmd_list_fronts)

    psn = sub.add_parser("server-names")
    psn.add_argument("--file", required=True)
    psn.add_argument("extra", nargs="*")
    psn.set_defaults(func=cmd_server_names)

    pap = sub.add_parser("active-providers")
    pap.add_argument("--file", required=True)
    pap.add_argument("--primary", default="")
    pap.set_defaults(func=cmd_active_providers)

    pgg = sub.add_parser("generate-guide")
    pgg.add_argument("--provider", required=True)
    pgg.add_argument("--origin-domain", required=True)
    pgg.add_argument("--cdn-domain", default="")
    pgg.add_argument("--cdn-sni", default="")
    pgg.add_argument("--cdn-path", required=True)
    pgg.add_argument("--host-header-to-origin", default="")
    pgg.add_argument("--origin-header", default="")
    pgg.add_argument("--origin-secret", default="")
    pgg.add_argument("--proxy-sub", action="store_true")
    pgg.add_argument("--sub-prefix", default="")
    pgg.add_argument("--download-domain", default="")
    pgg.add_argument("--output", default="")
    pgg.add_argument("--quiet", action="store_true")
    pgg.set_defaults(func=cmd_generate_guide)

    return p


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    args.func(args)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
