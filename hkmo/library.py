import json
import time
from datetime import datetime
from pathlib import Path

from iptv.models import Stream
from iptv.utils import normalize_url


def _iso(ts=None):
    return datetime.fromtimestamp(ts if ts is not None else time.time()).isoformat(
        timespec="seconds"
    )


def load(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            data = json.load(fh)
    except Exception:
        data = {}
    if not isinstance(data.get("entries"), dict):
        data["entries"] = {}
    return data


def observe(lib, stream, max_fail=3):
    url = normalize_url(stream.url)
    if not url:
        return None
    entries = lib.setdefault("entries", {})
    entry = entries.get(url) or {
        "first_seen": _iso(),
        "status": "unknown",
        "ok_streak": 0,
        "fail_streak": 0,
        "retired": False,
        "last_ok_ts": 0,
    }
    now_ts = time.time()
    if stream.status == "ok":
        entry["status"] = "ok"
        entry["last_ok_ts"] = now_ts
        entry["last_ok"] = _iso(now_ts)
        entry["ok_streak"] = int(entry.get("ok_streak", 0)) + 1
        entry["fail_streak"] = 0
        entry["retired"] = False
    elif stream.status == "dead":
        entry["status"] = "dead"
        entry["ok_streak"] = 0
        entry["fail_streak"] = int(entry.get("fail_streak", 0)) + 1
        if entry["fail_streak"] >= max_fail:
            entry["retired"] = True
    entry.update(
        {
            "name": stream.name or entry.get("name", ""),
            "category": stream.category or entry.get("category", "港澳台"),
            "logo": stream.logo or entry.get("logo", ""),
            "tvg_id": stream.tvg_id or entry.get("tvg_id", ""),
            "tvg_name": stream.tvg_name or entry.get("tvg_name", ""),
            "region": stream.region or "hkmo",
            "source": stream.source or entry.get("source", ""),
            "kbps": stream.kbps,
            "latency_ms": stream.latency_ms,
            "reason": stream.reason or "",
            "last_seen": _iso(now_ts),
            "last_seen_ts": now_ts,
        }
    )
    entries[url] = entry
    return entry


def prune(lib, retire_days=7):
    cutoff = time.time() - retire_days * 86400
    entries = lib.get("entries") or {}
    removed = 0
    for url, entry in list(entries.items()):
        if entry.get("retired") and entry.get("last_seen_ts", 0) < cutoff:
            del entries[url]
            removed += 1
    return removed


def rebuild_streams(lib, ttl_hours=24, max_fail=3):
    cutoff = time.time() - ttl_hours * 3600
    streams = []
    for url, entry in (lib.get("entries") or {}).items():
        if entry.get("retired"):
            continue
        if entry.get("last_ok_ts", 0) < cutoff:
            continue
        if int(entry.get("fail_streak", 0)) >= max_fail:
            continue
        streams.append(
            Stream(
                url=url,
                name=entry.get("name", ""),
                category=entry.get("category", "港澳台"),
                logo=entry.get("logo", ""),
                tvg_id=entry.get("tvg_id", ""),
                tvg_name=entry.get("tvg_name", ""),
                source=entry.get("source", ""),
                region=entry.get("region", "hkmo"),
                status="ok",
                latency_ms=entry.get("latency_ms", -1),
                kbps=entry.get("kbps", 0.0),
                reason=entry.get("reason", ""),
            )
        )
    return streams


def save(lib, path, max_fail=3, ttl_hours=24):
    entries = lib.get("entries") or {}
    cutoff = time.time() - ttl_hours * 3600
    healthy = [
        url
        for url, entry in entries.items()
        if entry.get("status") == "ok"
        and not entry.get("retired")
        and entry.get("last_ok_ts", 0) >= cutoff
    ]
    lib["updated_at"] = _iso()
    lib["max_fail"] = max_fail
    lib["ttl_hours"] = ttl_hours
    lib["summary"] = {
        "total": len(entries),
        "healthy": len(healthy),
        "retired": sum(1 for entry in entries.values() if entry.get("retired")),
    }
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(
        json.dumps(lib, ensure_ascii=False, indent=2), encoding="utf-8"
    )