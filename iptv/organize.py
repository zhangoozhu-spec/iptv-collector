from .models import Channel
from .utils import channel_key, normalize_url


def apply_classify(stream, rules) -> str:
    name = (stream.name or "").lower()
    for rule in rules:
        category = rule.get("category") or ""
        for keyword in rule.get("keywords") or []:
            if keyword and keyword.lower() in name:
                return category
    return stream.category or "未分类"


def dedupe_streams(streams):
    seen = set()
    result = []
    for stream in streams:
        key = normalize_url(stream.url)
        if not key or key in seen:
            continue
        seen.add(key)
        result.append(stream)
    return result


def build_channels(
    streams,
    classify_rules=None,
    block_keywords=None,
    keep_categories=None,
    category_order=None,
    max_sources=3,
):
    classify_rules = classify_rules or []
    block_keywords = [word.lower() for word in (block_keywords or [])]
    keep = set(keep_categories or [])
    order = list(category_order or [])
    groups = {}
    keys = []
    for stream in streams:
        name = (stream.name or "").strip()
        if not name:
            continue
        lowered = name.lower()
        if any(word in lowered for word in block_keywords):
            continue
        category = apply_classify(stream, classify_rules)
        stream.category = category
        if keep and category not in keep:
            continue
        key = channel_key(name) or name
        if key not in groups:
            groups[key] = Channel(
                name=name,
                category=category,
                logo=stream.logo,
                tvg_id=stream.tvg_id,
                tvg_name=stream.tvg_name,
            )
            keys.append(key)
        channel = groups[key]
        if not channel.logo and stream.logo:
            channel.logo = stream.logo
        if not channel.tvg_id and stream.tvg_id:
            channel.tvg_id = stream.tvg_id
        if not channel.tvg_name and stream.tvg_name:
            channel.tvg_name = stream.tvg_name
        channel.streams.append(stream)

    channels = [groups[key] for key in keys]
    for channel in channels:
        channel.streams.sort(
            key=lambda item: (item.latency_ms if item.latency_ms >= 0 else 10**9)
        )
        channel.streams = channel.streams[: max(1, max_sources)]

    def category_rank(value):
        return order.index(value) if value in order else len(order)

    channels.sort(key=lambda item: (category_rank(item.category), channel_key(item.name)))
    return channels