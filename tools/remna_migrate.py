#!/usr/bin/env python3
"""
tools/remna_migrate.py — экспорт, импорт и перенос клиентов:
  - Remnawave -> JSON / CSV (export-remnawave)
  - JSON -> Remnawave (import-remnawave, с сохранением UUID/shortUuid/паролей)
  - Remnawave -> Remnawave напрямую по API (sync-remnawave)
  - 3x-ui (x-ui.db SQLite или JSON) -> Remnawave (import-3xui)
  - Marzban (JSON или live API) -> Remnawave (import-marzban)

Поддерживает Remnawave v3 (числовой id/userId) и v2.x (uuid).
Только стандартная библиотека Python 3.
"""

from __future__ import annotations

import argparse
import csv
import datetime as dt
import json
import re
import sqlite3
import ssl
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any, Dict, List, Optional

sys.path.insert(0, str(Path(__file__).resolve().parent))
from remna_api import RemnaAPIError, RemnaClient  # noqa: E402


def _sanitize_username(raw: str, fallback_idx: int = 1) -> str:
    cleaned = re.sub(r"[^a-zA-Z0-9_-]", "_", raw.strip())
    cleaned = re.sub(r"_+", "_", cleaned).strip("_-")
    if len(cleaned) < 3:
        cleaned = f"user_{cleaned or fallback_idx}_{fallback_idx}"
    return cleaned[:36]


def _iso_from_unix_ms_or_s(val: Any) -> str:
    if not val:
        return "2099-12-31T23:59:59.000Z"
    try:
        num = float(val)
        if num <= 0:
            return "2099-12-31T23:59:59.000Z"
        if num > 1e12:
            num /= 1000.0
        return dt.datetime.fromtimestamp(num, tz=dt.timezone.utc).strftime(
            "%Y-%m-%dT%H:%M:%S.000Z"
        )
    except Exception:
        return "2099-12-31T23:59:59.000Z"


def fetch_all_remna_users(client: RemnaClient, page_size: int = 100) -> List[Dict[str, Any]]:
    users: List[Dict[str, Any]] = []
    start = 0
    seen_keys = set()
    while True:
        resp = client.unwrap(client.request("GET", f"/api/users?size={page_size}&start={start}"))
        batch = resp if isinstance(resp, list) else (resp.get("users") or resp.get("items") or [])
        if not batch:
            break
        added = 0
        for u in batch:
            key = u.get("uuid") or u.get("id") or u.get("username")
            if key not in seen_keys:
                seen_keys.add(key)
                users.append(u)
                added += 1
        total = resp.get("total") if isinstance(resp, dict) else None
        if added == 0 or len(batch) < page_size:
            break
        if isinstance(total, int) and len(users) >= total:
            break
        start += page_size
    return users


def normalize_remna_user(u: Dict[str, Any]) -> Dict[str, Any]:
    squads = u.get("activeInternalSquads") or []
    squad_uuids = [s["uuid"] if isinstance(s, dict) else s for s in squads if s]
    return {
        "username": u.get("username", ""),
        "status": u.get("status", "ACTIVE"),
        "vlessUuid": u.get("vlessUuid") or "",
        "trojanPassword": u.get("trojanPassword") or "",
        "ssPassword": u.get("ssPassword") or "",
        "shortUuid": u.get("shortUuid") or "",
        "trafficLimitBytes": int(u.get("trafficLimitBytes") or 0),
        "trafficLimitStrategy": u.get("trafficLimitStrategy") or "NO_RESET",
        "expireAt": u.get("expireAt") or "2099-12-31T23:59:59.000Z",
        "description": u.get("description") or "",
        "email": u.get("email") or None,
        "telegramId": u.get("telegramId") if u.get("telegramId") is not None else None,
        "hwidDeviceLimit": u.get("hwidDeviceLimit") if u.get("hwidDeviceLimit") is not None else None,
        "tag": u.get("tag") or None,
        "sourceSquads": squad_uuids,
    }


def _resolve_target_squads(client: RemnaClient, explicit: List[str]) -> List[str]:
    if explicit:
        return explicit
    try:
        r = client.unwrap(client.request("GET", "/api/internal-squads"))
        squads = r if isinstance(r, list) else (r.get("internalSquads") or r.get("squads") or [])
        if squads and squads[0].get("uuid"):
            return [squads[0]["uuid"]]
    except RemnaAPIError:
        pass
    return []


def push_users_to_remnawave(
    client: RemnaClient,
    users: List[Dict[str, Any]],
    squad_uuids: List[str],
    on_conflict: str = "skip",
    preserve_secrets: bool = True,
    dry_run: bool = False,
) -> Dict[str, int]:
    target_squads = _resolve_target_squads(client, squad_uuids)
    existing_list = fetch_all_remna_users(client)
    existing_by_name = {u.get("username"): u for u in existing_list if u.get("username")}

    stats = {"created": 0, "updated": 0, "skipped": 0, "failed": 0}

    for idx, src in enumerate(users, 1):
        username = _sanitize_username(str(src.get("username", "")), idx)
        exists = existing_by_name.get(username)

        if exists:
            if on_conflict == "skip":
                stats["skipped"] += 1
                continue
            if on_conflict == "rename":
                suffix = 2
                while f"{username}_{suffix}" in existing_by_name:
                    suffix += 1
                username = f"{username}_{suffix}"[:36]
                exists = None

        payload: Dict[str, Any] = {
            "username": username,
            "status": src.get("status") if src.get("status") in ("ACTIVE", "DISABLED", "LIMITED", "EXPIRED") else "ACTIVE",
            "trafficLimitBytes": max(0, int(src.get("trafficLimitBytes") or 0)),
            "trafficLimitStrategy": src.get("trafficLimitStrategy") or "NO_RESET",
            "expireAt": src.get("expireAt") or "2099-12-31T23:59:59.000Z",
        }
        if src.get("description"):
            payload["description"] = str(src["description"])[:500]
        if src.get("email"):
            payload["email"] = str(src["email"])
        if src.get("telegramId") is not None:
            try:
                payload["telegramId"] = int(src["telegramId"])
            except Exception:
                pass
        if src.get("hwidDeviceLimit") is not None:
            try:
                payload["hwidDeviceLimit"] = int(src["hwidDeviceLimit"])
            except Exception:
                pass
        if src.get("tag"):
            payload["tag"] = str(src["tag"])[:16]

        if preserve_secrets and not exists:
            if src.get("vlessUuid"):
                payload["vlessUuid"] = src["vlessUuid"]
            if src.get("trojanPassword"):
                payload["trojanPassword"] = src["trojanPassword"]
            if src.get("ssPassword"):
                payload["ssPassword"] = src["ssPassword"]
            if src.get("shortUuid"):
                payload["shortUuid"] = src["shortUuid"]

        if target_squads:
            payload["activeInternalSquads"] = target_squads

        if dry_run:
            action = "UPDATE" if exists else "CREATE"
            print(f"[DRY-RUN] {action} {username} (limit={payload['trafficLimitBytes']}, expire={payload['expireAt']})")
            stats["updated" if exists else "created"] += 1
            continue

        try:
            if exists and on_conflict == "update":
                uid = exists.get("id")
                uu = exists.get("uuid")
                attempts = []
                if uid is not None:
                    attempts.append(("PATCH", "/api/users", {"id": uid, **payload}))
                    attempts.append(("PATCH", f"/api/users/{uid}", payload))
                if uu:
                    attempts.append(("PATCH", "/api/users", {"uuid": uu, **payload}))
                    attempts.append(("PATCH", f"/api/users/{uu}", payload))
                client.try_variants(attempts)
                stats["updated"] += 1
            else:
                v2_payload = {k: v for k, v in payload.items() if k != "activeInternalSquads"}
                if target_squads:
                    v2_payload["internalSquadUuids"] = target_squads
                minimal = {
                    k: v
                    for k, v in payload.items()
                    if k not in ("vlessUuid", "trojanPassword", "ssPassword", "shortUuid")
                }
                client.try_variants(
                    [
                        ("POST", "/api/users", payload),
                        ("POST", "/api/users", v2_payload),
                        ("POST", "/api/users", minimal),
                    ]
                )
                existing_by_name[username] = {"username": username}
                stats["created"] += 1
        except Exception as e:
            print(f"[ERR] {username}: {e}", file=sys.stderr)
            stats["failed"] += 1

    return stats


def parse_3xui_source(path: Path) -> List[Dict[str, Any]]:
    """Парсит клиентов из 3x-ui SQLite (x-ui.db) или JSON-экспорта."""
    result: List[Dict[str, Any]] = []
    seen = set()

    def consume_settings(settings_obj: Any, inbound_remark: str = "") -> None:
        if isinstance(settings_obj, str):
            try:
                settings_obj = json.loads(settings_obj)
            except Exception:
                return
        if not isinstance(settings_obj, dict):
            return
        for c in settings_obj.get("clients") or []:
            email_name = c.get("email") or c.get("id") or f"xui_{len(result)+1}"
            if email_name in seen:
                continue
            seen.add(email_name)
            enabled = c.get("enable", True)
            vless_id = c.get("id") if re.match(r"^[0-9a-fA-F-]{36}$", str(c.get("id", ""))) else ""
            result.append(
                {
                    "username": _sanitize_username(str(email_name), len(result) + 1),
                    "status": "ACTIVE" if enabled else "DISABLED",
                    "vlessUuid": vless_id,
                    "trojanPassword": c.get("password") or "",
                    "shortUuid": c.get("subId") or "",
                    "trafficLimitBytes": max(0, int(c.get("totalGB") or 0)),
                    "trafficLimitStrategy": "NO_RESET",
                    "expireAt": _iso_from_unix_ms_or_s(c.get("expiryTime")),
                    "telegramId": int(c["tgId"]) if str(c.get("tgId", "")).isdigit() else None,
                    "description": f"migrated from 3x-ui ({inbound_remark})" if inbound_remark else "migrated from 3x-ui",
                    "hwidDeviceLimit": int(c["limitIp"]) if int(c.get("limitIp") or 0) > 0 else None,
                }
            )

    if path.suffix.lower() in (".db", ".sqlite", ".sqlite3"):
        conn = sqlite3.connect(str(path))
        try:
            cur = conn.cursor()
            for remark, settings in cur.execute("SELECT remark, settings FROM inbounds"):
                consume_settings(settings, str(remark or ""))
        finally:
            conn.close()
    else:
        raw = json.loads(path.read_text(encoding="utf-8"))
        if isinstance(raw, list):
            for item in raw:
                if "settings" in item:
                    consume_settings(item["settings"], str(item.get("remark", "")))
                elif "clients" in item:
                    consume_settings(item, str(item.get("remark", "")))
                elif "id" in item or "email" in item:
                    consume_settings({"clients": [item]})
        elif isinstance(raw, dict):
            if "inbounds" in raw:
                for ib in raw["inbounds"]:
                    consume_settings(ib.get("settings", ib), str(ib.get("remark", "")))
            elif "obj" in raw and isinstance(raw["obj"], list):
                for ib in raw["obj"]:
                    consume_settings(ib.get("settings", ib), str(ib.get("remark", "")))
            else:
                consume_settings(raw)
    return result


def parse_marzban_users(raw_users: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    status_map = {
        "active": "ACTIVE",
        "disabled": "DISABLED",
        "limited": "LIMITED",
        "expired": "EXPIRED",
        "on_hold": "DISABLED",
    }
    strat_map = {
        "no_reset": "NO_RESET",
        "day": "DAY",
        "week": "WEEK",
        "month": "MONTH",
        "year": "NO_RESET",
    }
    out: List[Dict[str, Any]] = []
    for i, u in enumerate(raw_users, 1):
        proxies = u.get("proxies") or {}
        vless_id = (proxies.get("vless") or {}).get("id") or ""
        trojan_pw = (proxies.get("trojan") or {}).get("password") or ""
        ss_pw = (proxies.get("shadowsocks") or {}).get("password") or ""
        st = status_map.get(str(u.get("status", "active")).lower(), "ACTIVE")
        rs = strat_map.get(str(u.get("data_limit_reset_strategy", "no_reset")).lower(), "NO_RESET")
        out.append(
            {
                "username": _sanitize_username(str(u.get("username", f"mzb_{i}")), i),
                "status": st,
                "vlessUuid": vless_id,
                "trojanPassword": trojan_pw,
                "ssPassword": ss_pw,
                "trafficLimitBytes": max(0, int(u.get("data_limit") or 0)),
                "trafficLimitStrategy": rs,
                "expireAt": _iso_from_unix_ms_or_s(u.get("expire")),
                "description": (u.get("note") or "migrated from Marzban"),
            }
        )
    return out


def fetch_marzban_api(url: str, username: str, password: str, insecure: bool = False) -> List[Dict[str, Any]]:
    base = url.rstrip("/")
    ctx = ssl._create_unverified_context() if insecure else None
    form = urllib.parse.urlencode({"username": username, "password": password}).encode("utf-8")
    req = urllib.request.Request(
        f"{base}/api/admin/token",
        data=form,
        headers={"Content-Type": "application/x-www-form-urlencoded"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=20, context=ctx) as resp:
        tok = json.loads(resp.read().decode("utf-8"))["access_token"]

    req2 = urllib.request.Request(
        f"{base}/api/users",
        headers={"Authorization": f"Bearer {tok}", "Accept": "application/json"},
    )
    with urllib.request.urlopen(req2, timeout=30, context=ctx) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    return data.get("users", data) if isinstance(data, dict) else data


# ---------------------------------------------------------------------------
# Commands
# ---------------------------------------------------------------------------

def cmd_export_remnawave(args: argparse.Namespace) -> None:
    client = RemnaClient(args.url, token=args.token, insecure=args.insecure)
    raw = fetch_all_remna_users(client)
    normalized = [normalize_remna_user(u) for u in raw]

    out = Path(args.output)
    out.parent.mkdir(parents=True, exist_ok=True)
    if args.format == "csv" or out.suffix.lower() == ".csv":
        fields = [
            "username", "status", "vlessUuid", "trojanPassword", "ssPassword",
            "shortUuid", "trafficLimitBytes", "trafficLimitStrategy", "expireAt",
            "email", "telegramId", "hwidDeviceLimit", "description",
        ]
        with out.open("w", newline="", encoding="utf-8") as fh:
            writer = csv.DictWriter(fh, fieldnames=fields)
            writer.writeheader()
            for row in normalized:
                writer.writerow({k: row.get(k, "") for k in fields})
    else:
        bundle = {
            "tool": "easy-remna-migrate",
            "format_version": 1,
            "exported_at_utc": dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "source_url": args.url,
            "count": len(normalized),
            "users": normalized,
        }
        out.write_text(json.dumps(bundle, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    print(json.dumps({"exported": len(normalized), "output": str(out)}, ensure_ascii=False))


def cmd_import_remnawave(args: argparse.Namespace) -> None:
    src_path = Path(args.input)
    data = json.loads(src_path.read_text(encoding="utf-8"))
    users = data["users"] if isinstance(data, dict) and "users" in data else data
    client = RemnaClient(args.url, token=args.token, insecure=args.insecure)
    stats = push_users_to_remnawave(
        client,
        users,
        squad_uuids=args.squad_uuid or [],
        on_conflict=args.on_conflict,
        preserve_secrets=not args.regenerate_secrets,
        dry_run=args.dry_run,
    )
    print(json.dumps(stats, ensure_ascii=False))


def cmd_sync_remnawave(args: argparse.Namespace) -> None:
    src = RemnaClient(args.source_url, token=args.source_token, insecure=args.insecure)
    dst = RemnaClient(args.target_url, token=args.target_token, insecure=args.insecure)
    users = [normalize_remna_user(u) for u in fetch_all_remna_users(src)]
    stats = push_users_to_remnawave(
        dst,
        users,
        squad_uuids=args.squad_uuid or [],
        on_conflict=args.on_conflict,
        preserve_secrets=not args.regenerate_secrets,
        dry_run=args.dry_run,
    )
    print(json.dumps({"source_count": len(users), **stats}, ensure_ascii=False))


def cmd_import_3xui(args: argparse.Namespace) -> None:
    users = parse_3xui_source(Path(args.input))
    if args.to_json:
        out = Path(args.to_json)
        out.write_text(json.dumps({"count": len(users), "users": users}, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(json.dumps({"parsed": len(users), "output": str(out)}, ensure_ascii=False))
        return
    client = RemnaClient(args.url, token=args.token, insecure=args.insecure)
    stats = push_users_to_remnawave(
        client,
        users,
        squad_uuids=args.squad_uuid or [],
        on_conflict=args.on_conflict,
        preserve_secrets=not args.regenerate_secrets,
        dry_run=args.dry_run,
    )
    print(json.dumps({"parsed": len(users), **stats}, ensure_ascii=False))


def cmd_import_marzban(args: argparse.Namespace) -> None:
    if args.input:
        raw = json.loads(Path(args.input).read_text(encoding="utf-8"))
        raw_users = raw["users"] if isinstance(raw, dict) and "users" in raw else raw
    else:
        if not (args.marzban_url and args.marzban_user and args.marzban_pass):
            raise ValueError("Укажите --input <file.json> или (--marzban-url, --marzban-user, --marzban-pass).")
        raw_users = fetch_marzban_api(args.marzban_url, args.marzban_user, args.marzban_pass, args.insecure)

    users = parse_marzban_users(raw_users)
    if args.to_json:
        out = Path(args.to_json)
        out.write_text(json.dumps({"count": len(users), "users": users}, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(json.dumps({"parsed": len(users), "output": str(out)}, ensure_ascii=False))
        return
    client = RemnaClient(args.url, token=args.token, insecure=args.insecure)
    stats = push_users_to_remnawave(
        client,
        users,
        squad_uuids=args.squad_uuid or [],
        on_conflict=args.on_conflict,
        preserve_secrets=not args.regenerate_secrets,
        dry_run=args.dry_run,
    )
    print(json.dumps({"parsed": len(users), **stats}, ensure_ascii=False))


def _add_import_flags(sp: argparse.ArgumentParser) -> None:
    sp.add_argument("--squad-uuid", action="append", default=[])
    sp.add_argument("--on-conflict", choices=["skip", "update", "rename"], default="skip")
    sp.add_argument("--regenerate-secrets", action="store_true")
    sp.add_argument("--dry-run", action="store_true")
    sp.add_argument("--insecure", action="store_true")


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description="easy-remna client migration tool")
    sub = p.add_subparsers(dest="cmd", required=True)

    pe = sub.add_parser("export-remnawave")
    pe.add_argument("--url", required=True)
    pe.add_argument("--token", required=True)
    pe.add_argument("--output", required=True)
    pe.add_argument("--format", choices=["json", "csv"], default="json")
    pe.add_argument("--insecure", action="store_true")
    pe.set_defaults(func=cmd_export_remnawave)

    pi = sub.add_parser("import-remnawave")
    pi.add_argument("--url", required=True)
    pi.add_argument("--token", required=True)
    pi.add_argument("--input", required=True)
    _add_import_flags(pi)
    pi.set_defaults(func=cmd_import_remnawave)

    ps = sub.add_parser("sync-remnawave")
    ps.add_argument("--source-url", required=True)
    ps.add_argument("--source-token", required=True)
    ps.add_argument("--target-url", required=True)
    ps.add_argument("--target-token", required=True)
    _add_import_flags(ps)
    ps.set_defaults(func=cmd_sync_remnawave)

    px = sub.add_parser("import-3xui")
    px.add_argument("--input", required=True, help="Путь к x-ui.db или JSON экспорту")
    px.add_argument("--url", default="")
    px.add_argument("--token", default="")
    px.add_argument("--to-json", default="", help="Только конвертировать в JSON без импорта в API")
    _add_import_flags(px)
    px.set_defaults(func=cmd_import_3xui)

    pm = sub.add_parser("import-marzban")
    pm.add_argument("--input", default="", help="Путь к JSON экспорту Marzban")
    pm.add_argument("--marzban-url", default="")
    pm.add_argument("--marzban-user", default="")
    pm.add_argument("--marzban-pass", default="")
    pm.add_argument("--url", default="")
    pm.add_argument("--token", default="")
    pm.add_argument("--to-json", default="", help="Только конвертировать в JSON без импорта в API")
    _add_import_flags(pm)
    pm.set_defaults(func=cmd_import_marzban)

    return p


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    try:
        args.func(args)
        return 0
    except Exception as e:
        print(f"ERROR: {e}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
