#!/usr/bin/env python3
"""
tools/remna_api.py — клиент REST API Remnawave (v3+ с обратной совместимостью v2.7+),
                     генератор серверных Xray Config Profile (XHTTP + Hysteria2, БЕЗ Reality,
                     блокировка MAX + РФ, поддержка каскадов/мульти-хопа/балансировки)
                     и клиентских шаблонов маршрутизации (Xray JSON, Sing-box 1.12+,
                     Mihomo YAML, Happ deep-link).

Использует ТОЛЬКО стандартную библиотеку Python 3 (без pip-зависимостей).
"""

from __future__ import annotations

import argparse
import base64
import json
import secrets
import ssl
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple


class RemnaAPIError(RuntimeError):
    def __init__(self, status: int, message: str, body: Any = None):
        super().__init__(f"HTTP {status}: {message}")
        self.status = status
        self.body = body


class RemnaClient:
    """Адаптивный REST-клиент Remnawave Panel (поддерживает v3 и v2.7)."""

    def __init__(self, base_url: str, token: Optional[str] = None, insecure: bool = False):
        self.base_url = base_url.rstrip("/")
        self.token = token
        self.ssl_ctx = ssl._create_unverified_context() if insecure else None

    def request(
        self,
        method: str,
        path: str,
        payload: Optional[Dict[str, Any]] = None,
        token: Optional[str] = None,
        timeout: int = 20,
    ) -> Any:
        url = f"{self.base_url}/{path.lstrip('/')}"
        headers = {
            "Accept": "application/json",
            "User-Agent": "easy-remna/1.0",
        }
        use_token = token if token is not None else self.token
        if use_token:
            headers["Authorization"] = f"Bearer {use_token}"

        data: Optional[bytes] = None
        if payload is not None:
            headers["Content-Type"] = "application/json"
            data = json.dumps(payload, ensure_ascii=False).encode("utf-8")

        req = urllib.request.Request(url, data=data, headers=headers, method=method.upper())
        try:
            with urllib.request.urlopen(req, timeout=timeout, context=self.ssl_ctx) as resp:
                raw = resp.read().decode("utf-8", errors="replace").strip()
                if not raw:
                    return {}
                return json.loads(raw)
        except urllib.error.HTTPError as e:
            raw = e.read().decode("utf-8", errors="replace").strip()
            body: Any = raw
            try:
                body = json.loads(raw)
            except Exception:
                pass
            raise RemnaAPIError(e.code, raw[:400], body) from e
        except urllib.error.URLError as e:
            raise RemnaAPIError(0, f"Connection error: {e.reason}") from e

    @staticmethod
    def unwrap(resp: Any) -> Any:
        if isinstance(resp, dict) and "response" in resp:
            return resp["response"]
        return resp

    def try_variants(
        self,
        attempts: List[Tuple[str, str, Optional[Dict[str, Any]]]],
        token: Optional[str] = None,
    ) -> Any:
        last_err: Optional[Exception] = None
        for method, path, body in attempts:
            try:
                return self.unwrap(self.request(method, path, body, token=token))
            except RemnaAPIError as e:
                last_err = e
                if e.status in (401, 403):
                    raise
        if last_err:
            raise last_err
        raise RuntimeError("No API attempts provided")


def load_routing_lists(path: Path) -> Dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def build_xray_max_domains(lists: Dict[str, Any]) -> List[str]:
    mb = lists["max_block"]
    out: List[str] = []
    for d in mb.get("domain_suffix", []):
        out.append(f"domain:{d}")
    for d in mb.get("domain_full", []):
        item = f"full:{d}"
        # Не дублируем full-поддомены, если уже покрыто domain:<suffix>
        if not any(d == s or d.endswith("." + s) for s in mb.get("domain_suffix", [])):
            out.append(item)
    return list(dict.fromkeys(out))


def build_xray_ru_domains(
    lists: Dict[str, Any],
    use_default_geosite: bool = True,
    use_ext_ru_geo: bool = False,
) -> List[str]:
    ru = lists["ru_services"]
    out: List[str] = []
    out.extend(ru.get("tld_regexp_xray", []))
    for d in ru.get("extra_domain_suffix", []):
        out.append(f"domain:{d}")
    if use_default_geosite:
        out.extend(ru.get("xray_default_geosite_tags", []))
    if use_ext_ru_geo:
        out.extend(ru.get("xray_ext_ru_geosite_tags", []))
    return list(dict.fromkeys(out))


def build_xray_ru_ips(lists: Dict[str, Any], use_ext_ru_geo: bool = False) -> List[str]:
    ru = lists["ru_services"]
    out: List[str] = list(ru.get("xray_geoip_tags", ["geoip:ru"]))
    if use_ext_ru_geo:
        out.extend(ru.get("xray_ext_ru_geoip_tags", []))
    return list(dict.fromkeys(out))


CLOUD_METADATA_CIDRS: List[str] = [
    "169.254.0.0/16",      # AWS / GCP / Azure / Yandex Cloud / VK Cloud / Selectel metadata
    "100.64.0.0/10",       # CGNAT & cloud internal metadata (включая 100.100.100.200)
    "fd00:ec2::254/128",   # IPv6 IMDS
]


def _build_xhttp_client_extra(
    xpadding: str = "100-1000",
    sc_max_post: int = 1000000,
    sc_min_interval_ms: int = 30,
    download_domain: str = "",
    download_path: str = "",
) -> Dict[str, Any]:
    """Параметры XHTTP extra для обхода DPI / 16-20 КБ заморозки и асимметричного split."""
    extra: Dict[str, Any] = {
        "xPaddingBytes": xpadding,
        "scMaxEachPostBytes": int(sc_max_post),
        "scMinPostsIntervalMs": int(sc_min_interval_ms),
        "scMaxBufferedPosts": 30,
        "noGRPCHeader": False,
        "xmux": {
            "maxConcurrency": "8-16",
            "maxConnections": 0,
            "cMaxReuseTimes": "16-32",
            "hMaxRequestTimes": "300-600",
            "hMaxReusableSecs": "180-300",
            "hKeepAlivePeriod": 0,
        },
    }
    if download_domain:
        extra["downloadSettings"] = {
            "address": download_domain,
            "port": 443,
            "network": "xhttp",
            "security": "tls",
            "tlsSettings": {
                "serverName": download_domain,
                "alpn": ["h2", "http/1.1"],
                "fingerprint": "chrome",
                "allowInsecure": False,
            },
            "xhttpSettings": {
                "host": download_domain,
                "path": "/" + download_path.strip("/") if download_path else "/",
                "xPaddingBytes": xpadding,
            },
        }
    return extra


def _build_cascade_outbound(
    u: Dict[str, Any],
    wl_anti_dpi: bool = False,
    wl_xpadding: str = "100-1000",
    wl_sc_max_post: int = 1000000,
    fragment_tag: str = "",
) -> Dict[str, Any]:
    """Собирает Xray outbound для каскада: только VLESS+XHTTP+TLS или Hysteria2 (БЕЗ Reality!)."""
    proto = u["protocol"].lower()
    if proto == "reality":
        raise ValueError("Reality запрещён конфигурацией easy-remna. Используйте xhttp или hysteria2.")

    tag = u["tag"]
    address = u["address"]
    port = int(u.get("port", 443))
    sni = u.get("sni") or address
    auth = u["auth"]
    dialer_proxy = u.get("dialer_proxy", "")

    if proto == "xhttp":
        xmode = u.get("mode", "auto")
        alpn_list = ["h2", "http/1.1"] if xmode == "packet-up" else ["h2"]
        xhttp_cfg: Dict[str, Any] = {
            "host": sni,
            "path": "/" + str(u.get("path", "/")).lstrip("/"),
            "mode": xmode,
        }
        if wl_anti_dpi:
            xhttp_cfg["extra"] = _build_xhttp_client_extra(
                xpadding=wl_xpadding,
                sc_max_post=wl_sc_max_post,
                download_domain=u.get("download_domain", ""),
                download_path=u.get("download_path") or xhttp_cfg["path"],
            )
        stream: Dict[str, Any] = {
            "network": "xhttp",
            "security": "tls",
            "tlsSettings": {
                "serverName": sni,
                "alpn": alpn_list,
                "fingerprint": "chrome",
                "allowInsecure": False,
            },
            "xhttpSettings": xhttp_cfg,
        }
        # Fragment применим только к TCP (XHTTP) и только для первого хопа (если не задан свой dialer_proxy)
        effective_dialer = dialer_proxy or fragment_tag
        if effective_dialer:
            stream["sockopt"] = {"dialerProxy": effective_dialer}
        return {
            "tag": tag,
            "protocol": "vless",
            "settings": {
                "vnext": [
                    {
                        "address": address,
                        "port": port,
                        "users": [
                            {
                                "id": auth,
                                "encryption": "none",
                            }
                        ],
                    }
                ]
            },
            "streamSettings": stream,
        }

    if proto == "hysteria2":
        stream = {
            "network": "hysteria",
            "security": "tls",
            "tlsSettings": {
                "serverName": sni,
                "alpn": ["h3"],
                "allowInsecure": False,
            },
            "hysteriaSettings": {
                "version": 2,
                "auth": auth,
                "udpIdleTimeout": 60,
            },
        }
        if u.get("salamander_password"):
            stream["finalmask"] = {
                "udp": [
                    {
                        "type": "salamander",
                        "settings": {"password": u["salamander_password"]},
                    }
                ]
            }
        if dialer_proxy:
            stream["sockopt"] = {"dialerProxy": dialer_proxy}
        return {
            "tag": tag,
            "protocol": "hysteria",
            "settings": {
                "version": 2,
                "address": address,
                "port": port,
            },
            "streamSettings": stream,
        }

    raise ValueError(f"Неподдерживаемый протокол каскада: {proto}. Разрешены: xhttp, hysteria2.")


def build_server_config(
    routing_lists: Dict[str, Any],
    domain: str,
    cert_path: str,
    key_path: str,
    enable_xhttp: bool = True,
    xhttp_socket: str = "/dev/shm/remnawave/xhttp.sock,0666",
    xhttp_path: str = "/api/v2/stream",
    xhttp_mode: str = "auto",
    enable_hysteria2: bool = True,
    hy2_port: int = 443,
    hy2_idle_timeout: int = 60,
    hy2_masq_type: str = "proxy",
    hy2_masq_url: str = "http://127.0.0.1:8088",
    hy2_masq_dir: str = "/var/www/decoy",
    block_ru: bool = True,
    block_torrent: bool = True,
    use_default_geosite: bool = True,
    use_ext_ru_geo: bool = False,
    cascade_data: Optional[Dict[str, Any]] = None,
    wl_anti_dpi: bool = False,
    wl_xpadding: str = "100-1000",
    wl_sc_max_post: int = 1000000,
    wl_cdn_xhttp_path: str = "",
    wl_cdn_xhttp_socket: str = "/dev/shm/remnawave/xhttp-cdn.sock,0666",
    wl_fragment: bool = False,
    wl_fragment_length: str = "50-100",
    wl_fragment_interval: str = "10-20",
    hy2_salamander_pass: str = "",
) -> Dict[str, Any]:
    """Генерирует серверный Xray JSON (Config Profile для Remnawave)."""
    if not enable_xhttp and not enable_hysteria2 and not wl_cdn_xhttp_path:
        raise ValueError("Нужно включить хотя бы один транспорт: XHTTP или Hysteria2.")

    inbounds: List[Dict[str, Any]] = []
    if enable_xhttp:
        norm_path = "/" + xhttp_path.strip("/")
        xhttp_in_settings: Dict[str, Any] = {
            "path": norm_path,
            "mode": xhttp_mode,
        }
        if wl_anti_dpi:
            xhttp_in_settings["xPaddingBytes"] = wl_xpadding
            xhttp_in_settings["scMaxEachPostBytes"] = int(wl_sc_max_post)
            xhttp_in_settings["scMaxBufferedPosts"] = 30
        inbounds.append(
            {
                "tag": "VLESS-XHTTP-IN",
                "listen": xhttp_socket,
                "protocol": "vless",
                "settings": {
                    "clients": [],
                    "decryption": "none",
                },
                "streamSettings": {
                    "network": "xhttp",
                    "security": "none",
                    "xhttpSettings": xhttp_in_settings,
                },
                "sniffing": {
                    "enabled": True,
                    "destOverride": ["http", "tls", "quic"],
                    "routeOnly": False,
                },
            }
        )

    # Второй выделенный инбаунд XHTTP packet-up для CDN / WAF / reverse-proxy (обход БС)
    if wl_cdn_xhttp_path:
        cdn_norm = "/" + wl_cdn_xhttp_path.strip("/")
        inbounds.append(
            {
                "tag": "VLESS-XHTTP-CDN-IN",
                "listen": wl_cdn_xhttp_socket,
                "protocol": "vless",
                "settings": {
                    "clients": [],
                    "decryption": "none",
                },
                "streamSettings": {
                    "network": "xhttp",
                    "security": "none",
                    "xhttpSettings": {
                        "path": cdn_norm,
                        "mode": "packet-up",
                        "xPaddingBytes": wl_xpadding,
                        "scMaxEachPostBytes": int(wl_sc_max_post),
                        "scMaxBufferedPosts": 30,
                    },
                },
                "sniffing": {
                    "enabled": True,
                    "destOverride": ["http", "tls", "quic"],
                    "routeOnly": False,
                },
            }
        )

    if enable_hysteria2:
        masq_obj: Dict[str, Any]
        if hy2_masq_type == "file":
            masq_obj = {
                "type": "file",
                "dir": hy2_masq_dir,
            }
        else:
            masq_obj = {
                "type": "proxy",
                "url": hy2_masq_url,
                "rewriteHost": False,
                "insecure": False,
            }
        hy2_stream: Dict[str, Any] = {
            "network": "hysteria",
            "security": "tls",
            "tlsSettings": {
                "serverName": domain,
                "alpn": ["h3"],
                "minVersion": "1.3",
                "certificates": [
                    {
                        "certificateFile": cert_path,
                        "keyFile": key_path,
                    }
                ],
            },
            "hysteriaSettings": {
                "version": 2,
                "udpIdleTimeout": max(2, min(600, int(hy2_idle_timeout))),
                "masquerade": masq_obj,
            },
        }
        # Опциональный Salamander (ВЫКЛ по умолчанию, чтобы сохранять HTTP/3 сайт-заглушку!)
        if hy2_salamander_pass:
            hy2_stream["finalmask"] = {
                "udp": [
                    {
                        "type": "salamander",
                        "settings": {"password": hy2_salamander_pass},
                    }
                ]
            }
        inbounds.append(
            {
                "tag": "HYSTERIA2-IN",
                "listen": "0.0.0.0",
                "port": int(hy2_port),
                "protocol": "hysteria",
                "settings": {
                    "version": 2,
                    "clients": [],
                },
                "streamSettings": hy2_stream,
                "sniffing": {
                    "enabled": True,
                    "destOverride": ["http", "tls", "quic"],
                    "routeOnly": False,
                },
            }
        )

    outbounds: List[Dict[str, Any]] = [
        {
            "tag": "DIRECT",
            "protocol": "freedom",
            "settings": {
                "domainStrategy": "UseIPv4",
            },
        },
        {
            "tag": "BLOCK",
            "protocol": "blackhole",
            "settings": {
                "response": {"type": "none"},
            },
        },
    ]

    rules: List[Dict[str, Any]] = []

    # 1. ВСЕГДА ПЕРВЫМ: жёсткая блокировка мессенджера MAX на сервере
    max_domains = build_xray_max_domains(routing_lists)
    if max_domains:
        rules.append(
            {
                "type": "field",
                "domain": max_domains,
                "outboundTag": "BLOCK",
            }
        )
    max_ips = routing_lists.get("max_block", {}).get("ip_cidr", [])
    if max_ips:
        rules.append(
            {
                "type": "field",
                "ip": max_ips,
                "outboundTag": "BLOCK",
            }
        )

    # 2. Защита от SSRF и утечки метаданных облака (критично для RU-облаков в режиме БС!)
    rules.append(
        {
            "type": "field",
            "ip": ["geoip:private"] + CLOUD_METADATA_CIDRS,
            "outboundTag": "BLOCK",
        }
    )

    # 3. Блокировка BitTorrent (если включена)
    if block_torrent:
        rules.append(
            {
                "type": "field",
                "protocol": ["bittorrent"],
                "outboundTag": "BLOCK",
            }
        )

    # 4. Блокировка российских сервисов по доменам и GeoIP на уровне сервера
    if block_ru:
        ru_domains = build_xray_ru_domains(
            routing_lists,
            use_default_geosite=use_default_geosite,
            use_ext_ru_geo=use_ext_ru_geo,
        )
        ru_ips = build_xray_ru_ips(routing_lists, use_ext_ru_geo=use_ext_ru_geo)
        if ru_domains:
            rules.append(
                {
                    "type": "field",
                    "domain": ru_domains,
                    "outboundTag": "BLOCK",
                }
            )
        if ru_ips:
            rules.append(
                {
                    "type": "field",
                    "ip": ru_ips,
                    "outboundTag": "BLOCK",
                }
            )

    # 5. Каскад (Entry -> [Mid] -> Exit) + автоматический балансировщик/failover + опц. TLS fragment
    balancers: List[Dict[str, Any]] = []
    observatory: Optional[Dict[str, Any]] = None
    upstreams = (cascade_data or {}).get("upstreams", [])
    if upstreams:
        frag_tag = ""
        has_top_xhttp = any(
            u.get("protocol", "").lower() == "xhttp" and not u.get("dialer_proxy")
            for u in upstreams
        )
        if wl_fragment and has_top_xhttp:
            frag_tag = "FRAGMENT-OUT"
            outbounds.append(
                {
                    "tag": frag_tag,
                    "protocol": "freedom",
                    "settings": {
                        "domainStrategy": "UseIPv4",
                        "fragment": {
                            "packets": "tlshello",
                            "length": wl_fragment_length,
                            "interval": wl_fragment_interval,
                        },
                    },
                }
            )

        for u in upstreams:
            outbounds.append(
                _build_cascade_outbound(
                    u,
                    wl_anti_dpi=wl_anti_dpi,
                    wl_xpadding=wl_xpadding,
                    wl_sc_max_post=wl_sc_max_post,
                    fragment_tag=frag_tag,
                )
            )

        referenced_as_hop = {
            u.get("dialer_proxy") for u in upstreams if u.get("dialer_proxy")
        }
        leaf_tags = [u["tag"] for u in upstreams if u["tag"] not in referenced_as_hop]
        if not leaf_tags:
            leaf_tags = [upstreams[-1]["tag"]]

        inbound_tags = [ib["tag"] for ib in inbounds]
        if len(leaf_tags) == 1:
            rules.append(
                {
                    "type": "field",
                    "inboundTag": inbound_tags,
                    "network": "tcp,udp",
                    "outboundTag": leaf_tags[0],
                }
            )
        else:
            strategy = (cascade_data or {}).get("strategy", "leastPing")
            balancers.append(
                {
                    "tag": "cascade-balancer",
                    "selector": leaf_tags,
                    "fallbackTag": leaf_tags[0],
                    "strategy": {"type": strategy},
                }
            )
            if strategy in ("leastPing", "leastLoad"):
                observatory = {
                    "subjectSelector": leaf_tags,
                    "probeUrl": (cascade_data or {}).get(
                        "probe_url", "https://www.gstatic.com/generate_204"
                    ),
                    "probeInterval": (cascade_data or {}).get("probe_interval", "60s"),
                    "enableConcurrency": True,
                }
            rules.append(
                {
                    "type": "field",
                    "inboundTag": inbound_tags,
                    "network": "tcp,udp",
                    "balancerTag": "cascade-balancer",
                }
            )

    cfg: Dict[str, Any] = {
        "log": {
            "loglevel": "warning",
        },
        "dns": {
            "servers": [
                "https+local://1.1.1.1/dns-query",
                "https+local://8.8.8.8/dns-query",
                "localhost",
            ],
            "queryStrategy": "UseIPv4",
        },
        "inbounds": inbounds,
        "outbounds": outbounds,
        "routing": {
            "domainStrategy": "IPIfNonMatch",
            "rules": rules,
        },
    }
    if balancers:
        cfg["routing"]["balancers"] = balancers
    if observatory:
        cfg["observatory"] = observatory

    # Жёсткий инвариант: никакого Reality в конфиге!
    if "reality" in json.dumps(cfg).lower():
        raise AssertionError("Обнаружен запрещённый параметр Reality в сгенерированном конфиге!")

    return cfg


def build_client_templates(
    routing_lists: Dict[str, Any],
    server_domain: str,
    wl_anti_dpi: bool = False,
    wl_fragment: bool = False,
    wl_fragment_length: str = "50-100",
    wl_fragment_interval: str = "10-20",
    wl_xpadding: str = "100-1000",
    wl_sc_max_post: int = 1000000,
    wl_sc_min_interval: int = 30,
    wl_download_domain: str = "",
    wl_download_path: str = "",
) -> Dict[str, Any]:
    """
    Генерирует клиентские шаблоны маршрутизации:
      1. MAX -> BLOCK (+ DNS blackhole) — СТРОГО ПЕРВЫМ правилом!
      2. Private/LAN -> DIRECT
      3. RU домены + RU GeoIP -> DIRECT
      4. Всё остальное -> PROXY
    """
    mb = routing_lists["max_block"]
    ru = routing_lists["ru_services"]
    src = routing_lists["geodata_sources"]

    max_suffix = mb.get("domain_suffix", [])
    max_full_extra = [
        d for d in mb.get("domain_full", [])
        if not any(d == s or d.endswith("." + s) for s in max_suffix)
    ]
    ru_tlds = ru.get("tld_suffix", ["ru", "su", "xn--p1ai"])
    ru_extra = ru.get("extra_domain_suffix", [])

    xray_max_domains = build_xray_max_domains(routing_lists)
    xray_ru_domains = list(
        dict.fromkeys(
            ru.get("tld_regexp_xray", [])
            + [f"domain:{d}" for d in ru_extra]
            + ["geosite:category-gov-ru", "geosite:category-ru"]
        )
    )

    dns_hosts_max = {f"domain:{d}": "0.0.0.0" for d in max_suffix}
    for d in max_full_extra:
        dns_hosts_max[f"full:{d}"] = "0.0.0.0"

    # 1) XRAY_JSON (Happ / v2rayN / v2rayNG / INCY)
    xray_json = {
        "log": {"loglevel": "warning"},
        "dns": {
            "hosts": dns_hosts_max,
            "servers": [
                {
                    "address": "https://1.1.1.1/dns-query",
                    "expectIPs": ["!geoip:ru"],
                },
                {
                    "address": "77.88.8.8",
                    "port": 53,
                    "domains": xray_ru_domains,
                    "expectIPs": ["geoip:ru"],
                    "skipFallback": True,
                },
                "1.1.1.1",
            ],
            "queryStrategy": "UseIPv4",
        },
        "inbounds": [
            {
                "tag": "socks-in",
                "port": 10808,
                "listen": "127.0.0.1",
                "protocol": "socks",
                "settings": {"udp": True},
                "sniffing": {
                    "enabled": True,
                    "destOverride": ["http", "tls", "quic"],
                    "routeOnly": True,
                },
            }
        ],
        "outbounds": [
            # Remnawave автоматически подставляет прокси-узлы пользователя в начало outbounds
            {"tag": "direct", "protocol": "freedom"},
            {"tag": "block", "protocol": "blackhole", "settings": {"response": {"type": "none"}}},
        ]
        + (
            [
                {
                    "tag": "fragment",
                    "protocol": "freedom",
                    "settings": {
                        "domainStrategy": "UseIPv4",
                        "fragment": {
                            "packets": "tlshello",
                            "length": wl_fragment_length,
                            "interval": wl_fragment_interval,
                        },
                    },
                }
            ]
            if wl_fragment
            else []
        ),
        "routing": {
            "domainStrategy": "IPIfNonMatch",
            "rules": [
                # ПРАВИЛО #1: Блокировать MAX на клиенте (до любых direct-правил для РФ!)
                {
                    "type": "field",
                    "domain": xray_max_domains,
                    "outboundTag": "block",
                },
                # ПРАВИЛО #2: Локальные сети и loopback -> direct
                {
                    "type": "field",
                    "domain": ["geosite:private"],
                    "outboundTag": "direct",
                },
                {
                    "type": "field",
                    "ip": ["geoip:private"],
                    "outboundTag": "direct",
                },
                # ПРАВИЛО #3: Российские домены (кроме MAX!) -> direct
                {
                    "type": "field",
                    "domain": xray_ru_domains,
                    "outboundTag": "direct",
                },
                # ПРАВИЛО #4: Российские IP -> direct
                {
                    "type": "field",
                    "ip": ["geoip:ru"],
                    "outboundTag": "direct",
                },
            ],
        },
    }

    # 2) SINGBOX 1.12+ (Karing / SFI / SFA / Throne / Hiddify) — rule_set + action: reject
    singbox_json = {
        "log": {"level": "warn", "timestamp": True},
        "dns": {
            "servers": [
                {"tag": "dns-remote", "type": "https", "server": "1.1.1.1"},
                {"tag": "dns-direct", "type": "udp", "server": "77.88.8.8"},
            ],
            "rules": [
                # Блокировка DNS-запросов MAX (NXDOMAIN / reject)
                {
                    "domain_suffix": [f".{d}" for d in max_suffix] + list(max_suffix),
                    "domain": max_full_extra,
                    "action": "reject",
                },
                # Российские домены резолвим напрямую
                {
                    "domain_suffix": [f".{t}" for t in ru_tlds] + list(ru_extra),
                    "action": "route",
                    "server": "dns-direct",
                },
                {
                    "rule_set": ["geosite-category-ru", "geosite-category-gov-ru"],
                    "action": "route",
                    "server": "dns-direct",
                },
            ],
            "final": "dns-remote",
            "strategy": "prefer_ipv4",
        },
        "inbounds": [
            {
                "type": "tun",
                "tag": "tun-in",
                "address": ["172.19.0.1/30"],
                "auto_route": True,
                "strict_route": True,
            }
        ],
        "outbounds": [
            {"type": "selector", "tag": "proxy", "outbounds": ["auto"]},
            {
                "type": "urltest",
                "tag": "auto",
                "outbounds": [],
                "url": "https://www.gstatic.com/generate_204",
                "interval": "5m",
            },
            {"type": "direct", "tag": "direct"},
        ],
        "route": {
            "auto_detect_interface": True,
            "default_domain_resolver": "dns-direct",
            "final": "proxy",
            "rule_set": [
                {
                    "tag": "geoip-ru",
                    "type": "remote",
                    "format": "binary",
                    "url": src["singbox_geoip_ru_srs"],
                    "download_detour": "proxy",
                    "update_interval": "24h",
                },
                {
                    "tag": "geosite-category-ru",
                    "type": "remote",
                    "format": "binary",
                    "url": src["singbox_geosite_ru_srs"],
                    "download_detour": "proxy",
                    "update_interval": "24h",
                },
                {
                    "tag": "geosite-category-gov-ru",
                    "type": "remote",
                    "format": "binary",
                    "url": src["singbox_geosite_gov_ru_srs"],
                    "download_detour": "proxy",
                    "update_interval": "24h",
                },
            ],
            "rules": [
                {"action": "sniff"},
                {"protocol": "dns", "action": "hijack-dns"},
                # ПРАВИЛО #1: Блокировать MAX на клиенте (высший приоритет!)
                {
                    "domain_suffix": [f".{d}" for d in max_suffix] + list(max_suffix),
                    "domain": max_full_extra,
                    "action": "reject",
                },
                # ПРАВИЛО #2: Приватные IP -> direct
                {"ip_is_private": True, "action": "route", "outbound": "direct"},
                # ПРАВИЛО #3: РФ-домены -> direct (кроме MAX)
                {
                    "domain_suffix": [f".{t}" for t in ru_tlds] + list(ru_extra),
                    "action": "route",
                    "outbound": "direct",
                },
                {
                    "rule_set": ["geosite-category-ru", "geosite-category-gov-ru"],
                    "action": "route",
                    "outbound": "direct",
                },
                # ПРАВИЛО #4: РФ GeoIP -> direct
                {
                    "rule_set": ["geoip-ru"],
                    "action": "route",
                    "outbound": "direct",
                },
            ],
        },
    }

    # 3) MIHOMO / Clash Meta YAML
    mihomo_lines: List[str] = [
        f"# easy-remna Mihomo client template ({server_domain})",
        "# MAX -> REJECT (priority #1), RU -> DIRECT, Other -> PROXY",
        "mixed-port: 7890",
        "allow-lan: false",
        "mode: rule",
        "log-level: warning",
        "ipv6: false",
        "unified-delay: true",
        "tcp-concurrent: true",
        "",
        "sniffer:",
        "  enable: true",
        "  sniff:",
        "    HTTP: { ports: [80, 8080-8880], override-destination: true }",
        "    TLS: { ports: [443, 8443] }",
        "    QUIC: { ports: [443, 8443] }",
        "",
        "dns:",
        "  enable: true",
        "  ipv6: false",
        "  enhanced-mode: fake-ip",
        "  default-nameserver: [77.88.8.8, 1.1.1.1]",
        "  nameserver:",
        "    - https://1.1.1.1/dns-query",
        "    - https://8.8.8.8/dns-query",
        "  nameserver-policy:",
    ]
    for d in max_suffix:
        mihomo_lines.append(f"    '+.{d}': rcode://name_error")
    for d in max_full_extra:
        mihomo_lines.append(f"    '{d}': rcode://name_error")
    for t in ru_tlds:
        mihomo_lines.append(f"    '+.{t}': [77.88.8.8, 77.88.8.1]")
    mihomo_lines.extend(
        [
            "",
            "proxies: []",
            "",
            "proxy-groups:",
            "  - name: PROXY",
            "    type: select",
            "    proxies: [AUTO, DIRECT]",
            "    include-all: true",
            "  - name: AUTO",
            "    type: url-test",
            "    include-all: true",
            "    url: https://www.gstatic.com/generate_204",
            "    interval: 300",
            "    tolerance: 50",
            "",
            "rule-providers:",
            "  geoip-ru:",
            "    type: http",
            "    behavior: ipcidr",
            "    format: mrs",
            f"    url: {src['mihomo_geoip_ru_mrs']}",
            "    path: ./ruleset/geoip-ru.mrs",
            "    interval: 86400",
            "  geosite-ru:",
            "    type: http",
            "    behavior: domain",
            "    format: mrs",
            f"    url: {src['mihomo_geosite_ru_mrs']}",
            "    path: ./ruleset/geosite-ru.mrs",
            "    interval: 86400",
            "  geosite-gov-ru:",
            "    type: http",
            "    behavior: domain",
            "    format: mrs",
            f"    url: {src['mihomo_geosite_gov_ru_mrs']}",
            "    path: ./ruleset/geosite-gov-ru.mrs",
            "    interval: 86400",
            "",
            "rules:",
            "  # 1. БЛОКИРОВКА MAX (высший приоритет, до DIRECT для РФ!)",
        ]
    )
    for d in max_suffix:
        mihomo_lines.append(f"  - DOMAIN-SUFFIX,{d},REJECT")
    for d in max_full_extra:
        mihomo_lines.append(f"  - DOMAIN,{d},REJECT")
    mihomo_lines.extend(
        [
            "  # 2. Локальные сети -> DIRECT",
            "  - IP-CIDR,10.0.0.0/8,DIRECT,no-resolve",
            "  - IP-CIDR,172.16.0.0/12,DIRECT,no-resolve",
            "  - IP-CIDR,192.168.0.0/16,DIRECT,no-resolve",
            "  - IP-CIDR,127.0.0.0/8,DIRECT,no-resolve",
            "  # 3. Российские домены -> DIRECT (кроме MAX)",
        ]
    )
    for t in ru_tlds:
        mihomo_lines.append(f"  - DOMAIN-SUFFIX,{t},DIRECT")
    for d in ru_extra:
        mihomo_lines.append(f"  - DOMAIN-SUFFIX,{d},DIRECT")
    mihomo_lines.extend(
        [
            "  - RULE-SET,geosite-ru,DIRECT",
            "  - RULE-SET,geosite-gov-ru,DIRECT",
            "  # 4. Российский GeoIP -> DIRECT",
            "  - RULE-SET,geoip-ru,DIRECT",
            "  # 5. Всё остальное -> PROXY",
            "  - MATCH,PROXY",
            "",
        ]
    )
    mihomo_yaml = "\n".join(mihomo_lines)

    # 4) Happ deep-link (happ://routing/onadd/<base64>)
    happ_profile = {
        "Name": "RU-Direct (Block MAX)",
        "GlobalProxy": "false",
        "RouteOrder": "block-proxy-direct",
        "RemoteDNSType": "DoH",
        "RemoteDNSDomain": "cloudflare-dns.com",
        "RemoteDNSIP": "1.1.1.1",
        "DomesticDNSType": "DoU",
        "DomesticDNSDomain": "",
        "DomesticDNSIP": "77.88.8.8",
        "Geoipurl": src["xray_geoip_ru_url"],
        "Geositeurl": src["xray_geosite_ru_url"],
        "DnsHosts": dns_hosts_max,
        "BlockSites": xray_max_domains,
        "BlockIp": mb.get("ip_cidr", []),
        "DirectSites": list(
            dict.fromkeys(
                ["geosite:private", "geosite:ru-available-only-inside"] + xray_ru_domains
            )
        ),
        "DirectIp": [
            "geoip:private",
            "geoip:ru",
            "10.0.0.0/8",
            "172.16.0.0/12",
            "192.168.0.0/16",
        ],
        "ProxySites": [],
        "ProxyIp": [],
        "DomainStrategy": "IPIfNonMatch",
        "FakeDNS": "false",
        "UseChunkFiles": "true",
    }
    happ_b64 = base64.b64encode(
        json.dumps(happ_profile, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    ).decode("ascii")
    happ_deeplink = f"happ://routing/onadd/{happ_b64}"

    wl_xhttp_extra = _build_xhttp_client_extra(
        xpadding=wl_xpadding,
        sc_max_post=wl_sc_max_post,
        sc_min_interval_ms=wl_sc_min_interval,
        download_domain=wl_download_domain,
        download_path=wl_download_path,
    )

    return {
        "xray_json": xray_json,
        "singbox_json": singbox_json,
        "mihomo_yaml": mihomo_yaml,
        "happ_profile": happ_profile,
        "happ_deeplink": happ_deeplink,
        "whitelist_xhttp_extra": wl_xhttp_extra,
    }


# ---------------------------------------------------------------------------
# Subcommands
# ---------------------------------------------------------------------------

def cmd_bootstrap_auth(args: argparse.Namespace) -> None:
    client = RemnaClient(args.url, insecure=args.insecure)
    jwt_token: Optional[str] = None
    api_token: Optional[str] = args.existing_token or None

    # 1. Пробуем зарегистрировать первого супер-админа (если панель свежая)
    try:
        reg = client.unwrap(
            client.request(
                "POST",
                "/api/auth/register",
                {"username": args.username, "password": args.password},
            )
        )
        jwt_token = reg.get("accessToken") or reg.get("token")
    except RemnaAPIError:
        pass

    # 2. Если админ уже существует — логинимся
    if not jwt_token:
        try:
            login = client.unwrap(
                client.request(
                    "POST",
                    "/api/auth/login",
                    {"username": args.username, "password": args.password},
                )
            )
            jwt_token = login.get("accessToken") or login.get("token")
        except RemnaAPIError as e:
            if not api_token:
                raise RuntimeError(f"Не удалось авторизоваться в Remnawave: {e}") from e

    # 3. Если переданный api_token уже рабочий — оставляем, иначе создаём новый
    token_ok = False
    if api_token:
        try:
            client.request("GET", "/api/nodes", token=api_token)
            token_ok = True
        except RemnaAPIError:
            token_ok = False

    if not token_ok and jwt_token:
        created = client.try_variants(
            [
                ("POST", "/api/tokens", {"tokenName": args.token_name}),
                ("POST", "/api/tokens", {"name": args.token_name}),
            ],
            token=jwt_token,
        )
        api_token = (
            created.get("token")
            or created.get("accessToken")
            or (created.get("apiToken") if isinstance(created, dict) else None)
            or jwt_token
        )

    if not api_token:
        api_token = jwt_token

    # 4. Получаем SECRET_KEY для Remnanode (/api/keygen)
    node_secret_key = ""
    try:
        kg = client.unwrap(client.request("GET", "/api/keygen", token=api_token or jwt_token))
        if isinstance(kg, dict):
            node_secret_key = (
                kg.get("pubKey")
                or kg.get("secretKey")
                or kg.get("key")
                or ""
            )
    except RemnaAPIError:
        pass

    print(
        json.dumps(
            {
                "api_token": api_token,
                "node_secret_key": node_secret_key,
            },
            ensure_ascii=False,
        )
    )


def cmd_build_server_config(args: argparse.Namespace) -> None:
    lists = load_routing_lists(Path(args.routing_lists))
    cascade_data = None
    if args.cascade_upstreams:
        cp = Path(args.cascade_upstreams)
        if cp.exists():
            cascade_data = json.loads(cp.read_text(encoding="utf-8"))

    cfg = build_server_config(
        routing_lists=lists,
        domain=args.domain,
        cert_path=args.cert,
        key_path=args.key,
        enable_xhttp=args.enable_xhttp,
        xhttp_socket=args.xhttp_socket,
        xhttp_path=args.xhttp_path,
        xhttp_mode=args.xhttp_mode,
        enable_hysteria2=args.enable_hysteria2,
        hy2_port=args.hy2_port,
        hy2_idle_timeout=args.hy2_idle_timeout,
        hy2_masq_type=args.hy2_masq_type,
        hy2_masq_url=args.hy2_masq_url,
        hy2_masq_dir=args.hy2_masq_dir,
        block_ru=args.block_ru,
        block_torrent=args.block_torrent,
        use_default_geosite=args.use_default_geosite,
        use_ext_ru_geo=args.use_ext_ru_geo,
        cascade_data=cascade_data,
        wl_anti_dpi=args.wl_anti_dpi,
        wl_xpadding=args.wl_xpadding,
        wl_sc_max_post=args.wl_sc_max_post,
        wl_cdn_xhttp_path=args.wl_cdn_xhttp_path,
        wl_cdn_xhttp_socket=args.wl_cdn_xhttp_socket,
        wl_fragment=args.wl_fragment,
        wl_fragment_length=args.wl_fragment_length,
        wl_fragment_interval=args.wl_fragment_interval,
        hy2_salamander_pass=args.hy2_salamander_pass,
    )
    out = Path(args.output)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(cfg, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def _extract_profiles(resp: Any) -> List[Dict[str, Any]]:
    if isinstance(resp, list):
        return resp
    if isinstance(resp, dict):
        return resp.get("configProfiles") or resp.get("profiles") or resp.get("items") or []
    return []


def _create_or_update_profile(
    client: RemnaClient,
    name: str,
    cfg: Dict[str, Any],
    profile_uuid: Optional[str] = None,
) -> Dict[str, Any]:
    existing_list = _extract_profiles(client.unwrap(client.request("GET", "/api/config-profiles")))
    target = None
    for p in existing_list:
        if (profile_uuid and p.get("uuid") == profile_uuid) or p.get("name") == name:
            target = p
            break

    if target and target.get("uuid"):
        u = target["uuid"]
        return client.try_variants(
            [
                ("PATCH", "/api/config-profiles", {"uuid": u, "name": name, "config": cfg}),
                ("PATCH", f"/api/config-profiles/{u}", {"name": name, "config": cfg}),
                ("PUT", f"/api/config-profiles/{u}", {"name": name, "config": cfg}),
            ]
        )

    return client.unwrap(
        client.request("POST", "/api/config-profiles", {"name": name, "config": cfg})
    )


def cmd_update_or_create_profile(args: argparse.Namespace) -> None:
    client = RemnaClient(args.url, token=args.token, insecure=args.insecure)
    cfg = json.loads(Path(args.profile_file).read_text(encoding="utf-8"))
    prof = _create_or_update_profile(client, args.profile_name, cfg, args.profile_uuid)
    print(json.dumps({"profile_uuid": prof.get("uuid")}, ensure_ascii=False))


def cmd_provision(args: argparse.Namespace) -> None:
    client = RemnaClient(args.url, token=args.token, insecure=args.insecure)
    cfg = json.loads(Path(args.profile_file).read_text(encoding="utf-8"))

    # 1. Config Profile (имя 2..30 символов согласно DTO Remnawave)
    pname = args.profile_name[:30]
    prof = _create_or_update_profile(client, pname, cfg)
    profile_uuid = prof.get("uuid", "")
    inbounds = prof.get("inbounds") or []
    if not inbounds and profile_uuid:
        detail = client.unwrap(client.request("GET", f"/api/config-profiles/{profile_uuid}"))
        inbounds = detail.get("inbounds") or []

    xhttp_ib_uuid = ""
    xhttp_cdn_ib_uuid = ""
    hy2_ib_uuid = ""
    all_ib_uuids: List[str] = []
    for ib in inbounds:
        u = ib.get("uuid", "")
        tag = str(ib.get("tag", "")).upper()
        if not u:
            continue
        all_ib_uuids.append(u)
        if "CDN" in tag:
            xhttp_cdn_ib_uuid = u
        elif "XHTTP" in tag or ib.get("network") == "xhttp":
            xhttp_ib_uuid = u
        elif "HYSTERIA" in tag or ib.get("network") == "hysteria" or ib.get("type") == "hysteria":
            hy2_ib_uuid = u

    # 2. Регистрация локальной ноды (для роли single)
    if args.create_node and profile_uuid:
        nodes_resp = client.unwrap(client.request("GET", "/api/nodes"))
        nodes = nodes_resp if isinstance(nodes_resp, list) else (nodes_resp.get("nodes") or [])
        already = any(
            n.get("name") == args.node_name or n.get("address") == args.node_address
            for n in nodes
        )
        if not already:
            client.try_variants(
                [
                    (
                        "POST",
                        "/api/nodes",
                        {
                            "name": args.node_name,
                            "address": args.node_address,
                            "port": int(args.node_port),
                            "countryCode": args.node_country.upper()[:2],
                            "consumptionMultiplier": 1.0,
                            "isTrafficTrackingActive": True,
                            "configProfile": {
                                "activeConfigProfileUuid": profile_uuid,
                                "activeInbounds": all_ib_uuids,
                            },
                        },
                    ),
                    (
                        "POST",
                        "/api/nodes",
                        {
                            "name": args.node_name,
                            "address": args.node_address,
                            "port": int(args.node_port),
                            "countryCode": args.node_country.upper()[:2],
                            "configProfileUuid": profile_uuid,
                            "activeInbounds": all_ib_uuids,
                        },
                    ),
                ]
            )

    # 3. Создание Hosts (XHTTP и Hysteria2, БЕЗ Reality!)
    hosts_resp = client.unwrap(client.request("GET", "/api/hosts"))
    hosts = hosts_resp if isinstance(hosts_resp, list) else (hosts_resp.get("hosts") or [])
    existing_remarks = {h.get("remark") for h in hosts}

    def ensure_host(remark: str, ib_uuid: str, extra: Dict[str, Any]) -> None:
        if not ib_uuid or remark in existing_remarks:
            return
        v3_body = {
            "remark": remark,
            "address": args.domain,
            "port": 443,
            "sni": args.domain,
            "host": args.domain,
            "allowInsecure": False,
            "isDisabled": False,
            "inbound": {
                "configProfileUuid": profile_uuid,
                "configProfileInboundUuid": ib_uuid,
            },
            **extra,
        }
        v2_body = {
            "remark": remark,
            "address": args.domain,
            "port": 443,
            "sni": args.domain,
            "host": args.domain,
            "inboundUuid": ib_uuid,
            "configProfileInboundUuid": ib_uuid,
            "allowInsecure": False,
            **extra,
        }
        try:
            client.try_variants([("POST", "/api/hosts", v3_body), ("POST", "/api/hosts", v2_body)])
        except RemnaAPIError as e:
            print(f"[warn] host '{remark}': {e}", file=sys.stderr)

    if args.enable_xhttp and xhttp_ib_uuid:
        norm_path = "/" + args.xhttp_path.strip("/")
        ensure_host(
            f"{args.node_country.upper()} XHTTP",
            xhttp_ib_uuid,
            {
                "path": norm_path,
                "securityLayer": "TLS",
                "alpn": "h2",
                "fingerprint": "chrome",
            },
        )

    if args.wl_cdn_xhttp_path and xhttp_cdn_ib_uuid:
        cdn_norm = "/" + args.wl_cdn_xhttp_path.strip("/")
        cc = args.node_country.upper()
        fronts: List[Dict[str, Any]] = []
        if getattr(args, "wl_cdn_fronts", ""):
            fp = Path(args.wl_cdn_fronts)
            if fp.exists():
                raw_f = json.loads(fp.read_text(encoding="utf-8"))
                fronts = list(raw_f.get("fronts") or []) if isinstance(raw_f, dict) else []

        if fronts:
            label_counts: Dict[str, int] = {}
            for fr in fronts:
                lbl = str(fr.get("short_label") or fr.get("provider") or "CDN")
                label_counts[lbl] = label_counts.get(lbl, 0) + 1
            for fr in fronts:
                f_addr = str(fr.get("domain") or "").strip()
                if not f_addr:
                    continue
                f_sni = str(fr.get("sni") or f_addr).strip()
                # Клиент отправляет HTTP Host = домен CDN-ресурса (иначе VK/Yandex/EdgeCenter/CF вернут 403/404!)
                f_host = str(fr.get("host_header") or f_addr).strip()
                lbl = str(fr.get("short_label") or fr.get("provider") or "CDN")
                f_tag = str(fr.get("tag") or "")
                remark = f"{cc} XHTTP-{lbl} [BS]"
                if label_counts.get(lbl, 0) > 1 and f_tag:
                    remark = f"{cc} XHTTP-{lbl} ({f_tag}) [BS]"
                ensure_host(
                    remark,
                    xhttp_cdn_ib_uuid,
                    {
                        "address": f_addr,
                        "sni": f_sni,
                        "host": f_host,
                        "path": cdn_norm,
                        "securityLayer": "TLS",
                        "alpn": "h2",
                        "fingerprint": "chrome",
                    },
                )
        else:
            cdn_addr = args.wl_cdn_domain or args.domain
            cdn_sni = args.wl_cdn_sni or cdn_addr
            cdn_host = getattr(args, "wl_cdn_host_header", "") or cdn_addr
            prov_label = getattr(args, "wl_cdn_provider", "") or ""
            label_map = {
                "vk": "VK",
                "yandex": "Yandex",
                "edgecenter": "EdgeCenter",
                "selectel": "Selectel",
                "gcore": "Gcore",
                "cloudflare": "CF",
                "fastly": "Fastly",
                "cloudfront": "CloudFront",
            }
            remark = (
                f"{cc} XHTTP-{label_map[prov_label.lower()]} [BS]"
                if prov_label.lower() in label_map
                else f"{cc} XHTTP-CDN"
            )
            ensure_host(
                remark,
                xhttp_cdn_ib_uuid,
                {
                    "address": cdn_addr,
                    "sni": cdn_sni,
                    "host": cdn_host,
                    "path": cdn_norm,
                    "securityLayer": "TLS",
                    "alpn": "h2",
                    "fingerprint": "chrome",
                },
            )

    if args.enable_hysteria2 and hy2_ib_uuid:
        ensure_host(
            f"{args.node_country.upper()} Hysteria2",
            hy2_ib_uuid,
            {
                "securityLayer": "TLS",
                "alpn": "h3",
            },
        )

    # 4. Internal Squad (привязка всех активных инбаундов к скваду по умолчанию)
    squad_uuid = ""
    try:
        sq_resp = client.unwrap(client.request("GET", "/api/internal-squads"))
        squads = (
            sq_resp
            if isinstance(sq_resp, list)
            else (sq_resp.get("internalSquads") or sq_resp.get("squads") or [])
        )
        target_sq = None
        for s in squads:
            if s.get("name") in (args.squad_name, "Default-Squad", "Default"):
                target_sq = s
                break
        if not target_sq and squads:
            target_sq = squads[0]

        if target_sq:
            squad_uuid = target_sq.get("uuid", "")
            if squad_uuid and all_ib_uuids:
                client.try_variants(
                    [
                        (
                            "PATCH",
                            "/api/internal-squads",
                            {"uuid": squad_uuid, "inbounds": all_ib_uuids},
                        ),
                        (
                            "PATCH",
                            f"/api/internal-squads/{squad_uuid}",
                            {"inbounds": all_ib_uuids},
                        ),
                    ]
                )
        elif all_ib_uuids:
            created_sq = client.unwrap(
                client.request(
                    "POST",
                    "/api/internal-squads",
                    {"name": args.squad_name, "inbounds": all_ib_uuids},
                )
            )
            squad_uuid = created_sq.get("uuid", "")
    except RemnaAPIError as e:
        print(f"[warn] internal-squad: {e}", file=sys.stderr)

    print(
        json.dumps(
            {
                "profile_uuid": profile_uuid,
                "xhttp_inbound_uuid": xhttp_ib_uuid,
                "hy2_inbound_uuid": hy2_ib_uuid,
                "squad_uuid": squad_uuid,
            },
            ensure_ascii=False,
        )
    )


def cmd_push_client_templates(args: argparse.Namespace) -> None:
    lists = load_routing_lists(Path(args.routing_lists))
    tpls = build_client_templates(
        lists,
        args.server_domain,
        wl_anti_dpi=args.wl_anti_dpi,
        wl_fragment=args.wl_fragment,
        wl_fragment_length=args.wl_fragment_length,
        wl_fragment_interval=args.wl_fragment_interval,
        wl_xpadding=args.wl_xpadding,
        wl_sc_max_post=args.wl_sc_max_post,
        wl_sc_min_interval=args.wl_sc_min_interval,
        wl_download_domain=args.wl_download_domain,
        wl_download_path=args.wl_download_path or args.xhttp_path,
    )

    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "xray-client.json").write_text(
        json.dumps(tpls["xray_json"], indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    (out_dir / "singbox-client.json").write_text(
        json.dumps(tpls["singbox_json"], indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    (out_dir / "mihomo-client.yaml").write_text(tpls["mihomo_yaml"], encoding="utf-8")
    (out_dir / "happ-routing.json").write_text(
        json.dumps(tpls["happ_profile"], indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    (out_dir / "happ-routing-deeplink.txt").write_text(
        tpls["happ_deeplink"] + "\n", encoding="utf-8"
    )
    (out_dir / "whitelist-xhttp-extra.json").write_text(
        json.dumps(tpls["whitelist_xhttp_extra"], indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )

    if getattr(args, "wl_cdn_fronts", ""):
        fp = Path(args.wl_cdn_fronts)
        if fp.exists():
            raw_f = json.loads(fp.read_text(encoding="utf-8"))
            fronts = list(raw_f.get("fronts") or []) if isinstance(raw_f, dict) else []
            per_front: Dict[str, Any] = {}
            for fr in fronts:
                ftag = str(fr.get("tag") or fr.get("domain") or "cdn")
                dl_dom = str(fr.get("download_domain") or args.wl_download_domain or "")
                dl_path = str(fr.get("download_path") or args.wl_download_path or args.xhttp_path or "")
                per_front[ftag] = {
                    "provider": fr.get("provider", "custom"),
                    "domain": fr.get("domain", ""),
                    "sni": fr.get("sni") or fr.get("domain", ""),
                    "host": fr.get("host_header") or fr.get("domain", ""),
                    "mode": "packet-up",
                    "path": "/" + str(args.xhttp_path or "").strip("/"),
                    "extra": _build_xhttp_client_extra(
                        xpadding=str(fr.get("xpadding_bytes") or args.wl_xpadding),
                        sc_max_post=int(fr.get("sc_max_post_bytes") or args.wl_sc_max_post),
                        sc_min_interval_ms=int(fr.get("sc_min_interval_ms") or args.wl_sc_min_interval),
                        download_domain=dl_dom,
                        download_path=dl_path,
                    ),
                }
            if per_front:
                (out_dir / "whitelist-cdn-fronts-extra.json").write_text(
                    json.dumps(per_front, indent=2, ensure_ascii=False) + "\n",
                    encoding="utf-8",
                )

    if not args.url or not args.token:
        return

    client = RemnaClient(args.url, token=args.token, insecure=args.insecure)
    existing: List[Dict[str, Any]] = []
    try:
        r = client.unwrap(client.request("GET", "/api/subscription-templates"))
        existing = r if isinstance(r, list) else (r.get("templates") or [])
    except RemnaAPIError:
        pass

    def upsert_template(name: str, ttype: str, t_json: Any = None, t_yaml: str = "") -> None:
        encoded_yaml = base64.b64encode(t_yaml.encode("utf-8")).decode("ascii") if t_yaml else None
        match = next((e for e in existing if e.get("name") == name or e.get("templateType") == ttype), None)
        body: Dict[str, Any] = {"name": name, "templateType": ttype}
        if t_json is not None:
            body["templateJson"] = t_json
        if encoded_yaml is not None:
            body["encodedTemplateYaml"] = encoded_yaml

        try:
            if match and match.get("uuid"):
                u = match["uuid"]
                client.try_variants(
                    [
                        ("PATCH", "/api/subscription-templates", {"uuid": u, **body}),
                        ("PATCH", f"/api/subscription-templates/{u}", body),
                    ]
                )
            else:
                client.request("POST", "/api/subscription-templates", body)
        except RemnaAPIError as e:
            print(f"[warn] template {ttype}: {e}", file=sys.stderr)

    upsert_template("RU-Direct-Block-MAX (Xray)", "XRAY_JSON", t_json=tpls["xray_json"])
    upsert_template("RU-Direct-Block-MAX (Singbox)", "SINGBOX", t_json=tpls["singbox_json"])
    upsert_template("RU-Direct-Block-MAX (Mihomo)", "MIHOMO", t_yaml=tpls["mihomo_yaml"])

    # Пытаемся также прописать заголовок Happ routing в subscription-settings (v3 custom headers / v2 happRouting)
    try:
        cur = client.unwrap(client.request("GET", "/api/subscription-settings"))
        cur_uuid = cur.get("uuid") if isinstance(cur, dict) else None
        headers_map = dict(cur.get("customResponseHeaders") or {}) if isinstance(cur, dict) else {}
        headers_map["routing-enable"] = "1"
        headers_map["routing"] = tpls["happ_deeplink"]
        if cur_uuid:
            client.try_variants(
                [
                    (
                        "PATCH",
                        "/api/subscription-settings",
                        {"uuid": cur_uuid, "customResponseHeaders": headers_map},
                    ),
                    (
                        "PATCH",
                        "/api/subscription-settings",
                        {"uuid": cur_uuid, "happRouting": tpls["happ_deeplink"]},
                    ),
                ]
            )
    except RemnaAPIError:
        pass


def cmd_ensure_cascade_user(args: argparse.Namespace) -> None:
    """Создаёт или возвращает сервисного пользователя в Remnawave для межнодового каскада."""
    client = RemnaClient(args.url, token=args.token, insecure=args.insecure)
    username = args.username

    found: Optional[Dict[str, Any]] = None
    try:
        r = client.unwrap(client.request("GET", f"/api/users/by-username/{urllib.parse.quote(username)}"))
        if isinstance(r, dict) and r.get("username") == username:
            found = r
    except RemnaAPIError:
        pass

    if not found:
        try:
            r = client.unwrap(client.request("GET", "/api/users?size=200&start=0"))
            users = r if isinstance(r, list) else (r.get("users") or [])
            found = next((u for u in users if u.get("username") == username), None)
        except RemnaAPIError:
            pass

    if not found:
        body: Dict[str, Any] = {
            "username": username,
            "status": "ACTIVE",
            "trafficLimitBytes": 0,
            "trafficLimitStrategy": "NO_RESET",
            "expireAt": "2099-12-31T23:59:59.000Z",
            "description": "easy-remna cascade relay service user (do not delete)",
        }
        if args.squad_uuid:
            body["activeInternalSquads"] = [args.squad_uuid]
        found = client.try_variants(
            [
                ("POST", "/api/users", body),
                (
                    "POST",
                    "/api/users",
                    {
                        **{k: v for k, v in body.items() if k != "activeInternalSquads"},
                        **({"internalSquadUuids": [args.squad_uuid]} if args.squad_uuid else {}),
                    },
                ),
            ]
        )

    print(
        json.dumps(
            {
                "username": found.get("username", username),
                "vless_uuid": found.get("vlessUuid") or found.get("uuid") or "",
                "trojan_password": found.get("trojanPassword") or "",
                "hy2_auth": found.get("trojanPassword") or found.get("vlessUuid") or "",
            },
            ensure_ascii=False,
        )
    )


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description="easy-remna Remnawave API helper")
    sub = p.add_subparsers(dest="cmd", required=True)

    pa = sub.add_parser("bootstrap-auth")
    pa.add_argument("--url", required=True)
    pa.add_argument("--username", required=True)
    pa.add_argument("--password", required=True)
    pa.add_argument("--token-name", default="easy-remna-auto")
    pa.add_argument("--existing-token", default="")
    pa.add_argument("--insecure", action="store_true")
    pa.set_defaults(func=cmd_bootstrap_auth)

    pb = sub.add_parser("build-server-config")
    pb.add_argument("--routing-lists", required=True)
    pb.add_argument("--domain", required=True)
    pb.add_argument("--cert", required=True)
    pb.add_argument("--key", required=True)
    pb.add_argument("--enable-xhttp", action="store_true")
    pb.add_argument("--xhttp-socket", default="/dev/shm/remnawave/xhttp.sock,0666")
    pb.add_argument("--xhttp-path", default="/api/v2/stream")
    pb.add_argument("--xhttp-mode", default="auto")
    pb.add_argument("--enable-hysteria2", action="store_true")
    pb.add_argument("--hy2-port", type=int, default=443)
    pb.add_argument("--hy2-idle-timeout", type=int, default=60)
    pb.add_argument("--hy2-masq-type", default="proxy", choices=["proxy", "file"])
    pb.add_argument("--hy2-masq-url", default="http://127.0.0.1:8088")
    pb.add_argument("--hy2-masq-dir", default="/var/www/decoy")
    pb.add_argument("--block-ru", action="store_true")
    pb.add_argument("--block-torrent", action="store_true")
    pb.add_argument("--use-default-geosite", action="store_true")
    pb.add_argument("--use-ext-ru-geo", action="store_true")
    pb.add_argument("--cascade-upstreams", default="")
    pb.add_argument("--wl-anti-dpi", action="store_true")
    pb.add_argument("--wl-xpadding", default="100-1000")
    pb.add_argument("--wl-sc-max-post", type=int, default=1000000)
    pb.add_argument("--wl-cdn-xhttp-path", default="")
    pb.add_argument("--wl-cdn-xhttp-socket", default="/dev/shm/remnawave/xhttp-cdn.sock,0666")
    pb.add_argument("--wl-fragment", action="store_true")
    pb.add_argument("--wl-fragment-length", default="50-100")
    pb.add_argument("--wl-fragment-interval", default="10-20")
    pb.add_argument("--hy2-salamander-pass", default="")
    pb.add_argument("--output", required=True)
    pb.set_defaults(func=cmd_build_server_config)

    pu = sub.add_parser("update-or-create-profile")
    pu.add_argument("--url", required=True)
    pu.add_argument("--token", required=True)
    pu.add_argument("--profile-name", required=True)
    pu.add_argument("--profile-uuid", default="")
    pu.add_argument("--profile-file", required=True)
    pu.add_argument("--insecure", action="store_true")
    pu.set_defaults(func=cmd_update_or_create_profile)

    pp = sub.add_parser("provision")
    pp.add_argument("--url", required=True)
    pp.add_argument("--token", required=True)
    pp.add_argument("--profile-name", required=True)
    pp.add_argument("--profile-file", required=True)
    pp.add_argument("--domain", required=True)
    pp.add_argument("--xhttp-path", default="/api/v2/stream")
    pp.add_argument("--xhttp-mode", default="auto")
    pp.add_argument("--create-node", action="store_true")
    pp.add_argument("--node-name", default="Main-Node")
    pp.add_argument("--node-address", default="127.0.0.1")
    pp.add_argument("--node-port", type=int, default=2222)
    pp.add_argument("--node-country", default="DE")
    pp.add_argument("--squad-name", default="Default-Squad")
    pp.add_argument("--enable-xhttp", action="store_true")
    pp.add_argument("--enable-hysteria2", action="store_true")
    pp.add_argument("--wl-cdn-xhttp-path", default="")
    pp.add_argument("--wl-cdn-domain", default="")
    pp.add_argument("--wl-cdn-sni", default="")
    pp.add_argument("--wl-cdn-host-header", default="")
    pp.add_argument("--wl-cdn-provider", default="")
    pp.add_argument("--wl-cdn-fronts", default="")
    pp.add_argument("--insecure", action="store_true")
    pp.set_defaults(func=cmd_provision)

    pt = sub.add_parser("push-client-templates")
    pt.add_argument("--url", default="")
    pt.add_argument("--token", default="")
    pt.add_argument("--routing-lists", required=True)
    pt.add_argument("--server-domain", required=True)
    pt.add_argument("--out-dir", required=True)
    pt.add_argument("--xhttp-path", default="")
    pt.add_argument("--wl-anti-dpi", action="store_true")
    pt.add_argument("--wl-fragment", action="store_true")
    pt.add_argument("--wl-fragment-length", default="50-100")
    pt.add_argument("--wl-fragment-interval", default="10-20")
    pt.add_argument("--wl-xpadding", default="100-1000")
    pt.add_argument("--wl-sc-max-post", type=int, default=1000000)
    pt.add_argument("--wl-sc-min-interval", type=int, default=30)
    pt.add_argument("--wl-download-domain", default="")
    pt.add_argument("--wl-download-path", default="")
    pt.add_argument("--wl-cdn-fronts", default="")
    pt.add_argument("--insecure", action="store_true")
    pt.set_defaults(func=cmd_push_client_templates)

    pc = sub.add_parser("ensure-cascade-user")
    pc.add_argument("--url", required=True)
    pc.add_argument("--token", required=True)
    pc.add_argument("--username", required=True)
    pc.add_argument("--squad-uuid", default="")
    pc.add_argument("--insecure", action="store_true")
    pc.set_defaults(func=cmd_ensure_cascade_user)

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
