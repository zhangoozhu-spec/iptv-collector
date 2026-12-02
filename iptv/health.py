import json
from datetime import datetime
from pathlib import Path

from .utils import normalize_url


def load(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            data = json.load(fh)
    except Exception:
        data = {}
    if not isinstance(data.get("entries"), dict):
        data["entries"] = {}
    return data


def update(store, stream, max_fail=3):
    url = normalize_url(stream.url)
    if not url:
        return None
    entries = store.setdefault("entries", {})
    entry = entries.get(url) or {"ok_streak": 0, "fail_streak": 0, "last_ok": "", "retired": False}
    now = datetime.now().isoformat(timespec="seconds")
    if stream.status == "ok":
        entry["ok_streak"] = int(entry.get("ok_streak", 0)) + 1
        entry["fail_streak"] = 0
        entry["last_ok"] = now
        entry["retired"] = False
    else:
        entry["ok_streak"] = 0
        entry["fail_streak"] = int(entry.get("fail_streak", 0)) + 1
        if entry["fail_streak"] >= max_fail:
            entry["retired"] = True
    entry.update(
        {
            "name": stream.name or "",
            "category": stream.category or "",
            "region": stream.region or "other",
            "source": stream.source or "",
            "status": stream.status,
            "kbps": stream.kbps,
            "latency_ms": stream.latency_ms,
            "reason": stream.reason or "",
            "last_check": now,
        }
    )
    entries[url] = entry
    return entry


def save(store, path, max_fail=3):
    entries = store.get("entries") or {}
    store["max_fail"] = max_fail
    store["updated_at"] = datetime.now().isoformat(timespec="seconds")
    store["summary"] = {
        "total": len(entries),
        "ok": sum(1 for entry in entries.values() if entry.get("status") == "ok"),
        "retired": sum(1 for entry in entries.values() if entry.get("retired")),
    }
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(
        json.dumps(store, ensure_ascii=False, indent=2), encoding="utf-8"
    )