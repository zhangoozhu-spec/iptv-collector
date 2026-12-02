import json
import queue
import re
import threading
import time
import unicodedata
from datetime import datetime
from pathlib import Path

from iptv.models import Channel
from iptv.utils import normalize_url

from .probe import measure_kbps, probe_line

QUALITY_RE = re.compile(r"(?i)(高清|超清|标清|蓝光|4k|8k|hd|fhd|uhd|sd)")
BRACKET_RE = re.compile(r"[\(（\[【].*?[\)）\]】]")
SEPARATOR_RE = re.compile(r"[\s\-_·•.,:：|/\\]+")


def run_parallel(items, func, workers=40, hard_timeout=30, on_done=None):
    total = len(items)
    results = [None] * total
    if not total:
        return results

    task_queue = queue.Queue()
    for index in range(total):
        task_queue.put(index)
    result_queue = queue.Queue()
    state = {index: {"started": None, "done": False} for index in range(total)}
    stop = threading.Event()

    def worker():
        while not stop.is_set():
            try:
                index = task_queue.get_nowait()
            except queue.Empty:
                return
            state[index]["started"] = time.time()
            try:
                result_queue.put((index, func(items[index]), None))
            except Exception as exc:
                result_queue.put((index, None, str(exc)[:100]))

    count = max(1, min(workers, total))
    for _ in range(count):
        threading.Thread(target=worker, daemon=True).start()

    done = 0

    def finalize(index, value, error):
        nonlocal done
        info = state[index]
        if info["done"]:
            return
        info["done"] = True
        results[index] = value
        done += 1
        if on_done:
            on_done(done, total)

    while done < total:
        try:
            index, value, error = result_queue.get(timeout=0.5)
            finalize(index, value, error)
            continue
        except queue.Empty:
            pass
        now = time.time()
        for index, info in state.items():
            if info["done"] or info["started"] is None:
                continue
            if now - info["started"] > hard_timeout:
                finalize(index, None, "timeout")
    stop.set()
    return results


def select_hkmo(streams, group_re, name_re):
    group_pattern = re.compile(group_re, re.I)
    name_pattern = re.compile(name_re, re.I)
    selected = []
    for stream in streams:
        if group_pattern.search(stream.category or "") or name_pattern.search(
            stream.name or ""
        ):
            selected.append(stream)
    return selected


def dedupe(streams):
    seen = set()
    result = []
    for stream in streams:
        key = normalize_url(stream.url)
        if not key or key in seen:
            continue
        seen.add(key)
        result.append(stream)
    return result


def probe_all(
    streams,
    timeout=7,
    referer=True,
    range_bytes=8192,
    workers=40,
    progress=None,
):
    def job(stream):
        return probe_line(stream.url, timeout, referer, range_bytes)

    infos = run_parallel(
        streams, job, workers=workers, hard_timeout=timeout + 8, on_done=progress
    )
    for stream, info in zip(streams, infos):
        if info is None:
            stream.status = "dead"
            stream.reason = "探测超时"
            continue
        stream.status = "ok" if info.ok else "dead"
        stream.reason = info.reason
        stream.latency_ms = info.latency_ms
        stream.media_key = info.media_key
        stream.segment_url = info.segment_url
        stream.probe_playlist = info.playlist
        stream.cors = info.cors
    return sum(1 for stream in streams if stream.status == "ok")


def base_name(name):
    text = unicodedata.normalize("NFKC", name or "")
    text = BRACKET_RE.sub("", text)
    text = QUALITY_RE.sub("", text)
    text = re.sub(r"(频道|综合|台)$", "", text)
    text = SEPARATOR_RE.sub("", text)
    return text.lower() or (name or "").lower()


def share_fragment(a, b):
    if not a or not b:
        return False
    if a in b or b in a:
        return True
    grams_a = {a[i : i + 2] for i in range(len(a) - 1)}
    grams_b = {b[i : i + 2] for i in range(len(b) - 1)}
    return bool(grams_a & grams_b)


def count_clusters(names):
    cleaned = [base_name(name) for name in names]
    cleaned = [name for name in cleaned if name]
    if not cleaned:
        return 0
    parent = list(range(len(cleaned)))

    def find(node):
        while parent[node] != node:
            parent[node] = parent[parent[node]]
            node = parent[node]
        return node

    def union(a, b):
        root_a, root_b = find(a), find(b)
        if root_a != root_b:
            parent[root_b] = root_a

    for i in range(len(cleaned)):
        for j in range(i + 1, len(cleaned)):
            if share_fragment(cleaned[i], cleaned[j]):
                union(i, j)
    return len({find(i) for i in range(len(cleaned))})


def mark_shared_placeholders(streams, threshold=4):
    groups = {}
    for stream in streams:
        if stream.status == "ok" and stream.media_key:
            groups.setdefault(stream.media_key, []).append(stream)
    hits = 0
    for items in groups.values():
        names = [stream.name for stream in items if stream.name]
        if count_clusters(names) >= threshold:
            for stream in items:
                if stream.status == "ok":
                    stream.status = "dead"
                    stream.reason = "占位流（多台共用同一素材）"
                    hits += 1
    return hits


def measure_all(
    streams,
    workers=12,
    timeout=7,
    cap_ms=3000,
    cap_bytes=400 * 1024,
    min_bytes=8192,
    retry_below=60,
    min_kbps=40,
    referer=True,
    progress=None,
):
    alive = [stream for stream in streams if stream.status == "ok"]

    def job(stream):
        return measure_kbps(
            stream.segment_url or stream.url,
            timeout=timeout,
            cap_ms=cap_ms,
            cap_bytes=cap_bytes,
            min_bytes=min_bytes,
            retry_below=retry_below,
            referer=referer,
        )

    hard_timeout = max(20, timeout * 2 + cap_ms / 1000 * 2 + 10)
    rates = run_parallel(
        alive, job, workers=workers, hard_timeout=hard_timeout, on_done=progress
    )
    hits = 0
    for stream, rate in zip(alive, rates):
        rate = rate or 0.0
        stream.kbps = round(rate, 1)
        if 0 < rate < min_kbps:
            stream.status = "dead"
            stream.reason = f"带宽不足（{rate:.0f}KB/s）"
            hits += 1
    return hits


def norm_name(name):
    text = unicodedata.normalize("NFKC", name or "")
    text = BRACKET_RE.sub("", text)
    text = QUALITY_RE.sub("", text)
    text = SEPARATOR_RE.sub("", text)
    return text.lower() or name


def build_channels(streams, max_lines=3):
    groups = {}
    order = []
    for stream in streams:
        if stream.status != "ok":
            continue
        key = norm_name(stream.name) or stream.url
        if key not in groups:
            groups[key] = Channel(
                name=(stream.name or "").strip() or stream.url,
                category="港澳台",
                logo=stream.logo,
                tvg_id=stream.tvg_id,
                tvg_name=stream.tvg_name,
            )
            order.append(key)
        channel = groups[key]
        if not channel.logo and stream.logo:
            channel.logo = stream.logo
        if not channel.tvg_id and stream.tvg_id:
            channel.tvg_id = stream.tvg_id
        if not channel.tvg_name and stream.tvg_name:
            channel.tvg_name = stream.tvg_name
        channel.streams.append(stream)

    channels = [groups[key] for key in order]
    for channel in channels:
        channel.streams.sort(
            key=lambda item: (
                -(item.kbps or 0),
                item.latency_ms if item.latency_ms >= 0 else 10**9,
            )
        )
        channel.streams = channel.streams[: max(1, max_lines)]
    channels.sort(key=lambda item: (-(item.streams[0].kbps or 0), item.name))
    return channels


def safety_check(channel_count, previous_best, explained, min_channels=3, floor_ratio=0.5):
    best = max(int(previous_best or 0), 0)
    floor = best * floor_ratio if best >= 8 else 3
    safe = channel_count >= min_channels and (explained or channel_count >= floor)
    if safe:
        new_best = channel_count if explained else max(best, channel_count)
    else:
        new_best = best
    return safe, {"bestCount": new_best, "floor": round(floor, 1)}


def load_health(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            return json.load(fh)
    except Exception:
        return {}


def _clean(value):
    return (value or "").replace('"', "'").replace("\n", " ").strip()


def write_m3u(channels, path):
    lines = ["#EXTM3U"]
    for channel in channels:
        attrs = []
        if channel.tvg_id:
            attrs.append(f'tvg-id="{_clean(channel.tvg_id)}"')
        attrs.append(f'tvg-name="{_clean(channel.tvg_name or channel.name)}"')
        if channel.logo:
            attrs.append(f'tvg-logo="{_clean(channel.logo)}"')
        attrs.append('group-title="港澳台"')
        for stream in channel.streams:
            lines.append(f"#EXTINF:-1 {' '.join(attrs)},{channel.name}")
            lines.append(stream.url)
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text("\n".join(lines) + "\n", encoding="utf-8")


def write_health(channels, candidates, path, meta, previous=None, max_fail=3):
    prev_streak = {}
    for line in (previous or {}).get("candidateLines", []):
        prev_streak[normalize_url(line.get("url", ""))] = int(line.get("failStreak", 0))

    def streak(stream):
        if stream.status == "ok":
            return 0
        return prev_streak.get(normalize_url(stream.url), 0) + 1

    payload = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "meta": meta,
        "channels": [
            {
                "name": channel.name,
                "category": channel.category,
                "lines": [
                    {
                        "url": stream.url,
                        "status": stream.status,
                        "ms": stream.latency_ms,
                        "kbps": stream.kbps,
                        "reason": stream.reason,
                        "cors": stream.cors,
                        "source": stream.source,
                    }
                    for stream in channel.streams
                ],
            }
            for channel in channels
        ],
        "candidateLines": [
            {
                "name": stream.name,
                "url": stream.url,
                "status": stream.status,
                "ms": stream.latency_ms,
                "kbps": stream.kbps,
                "reason": stream.reason,
                "cors": stream.cors,
                "source": stream.source,
                "media": stream.media_key,
                "failStreak": streak(stream),
                "retired": stream.status != "ok" and streak(stream) >= max_fail,
            }
            for stream in candidates
        ],
    }
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(
        json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8"
    )