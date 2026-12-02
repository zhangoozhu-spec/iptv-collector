import json
from datetime import datetime
from pathlib import Path


def _clean(value: str) -> str:
    return (value or "").replace('"', "'").replace("\n", " ").strip()


def write_m3u(channels, path) -> None:
    lines = ["#EXTM3U"]
    for channel in channels:
        attrs = []
        if channel.tvg_id:
            attrs.append(f'tvg-id="{_clean(channel.tvg_id)}"')
        attrs.append(f'tvg-name="{_clean(channel.tvg_name or channel.name)}"')
        if channel.logo:
            attrs.append(f'tvg-logo="{_clean(channel.logo)}"')
        attrs.append(f'group-title="{_clean(channel.category)}"')
        for stream in channel.streams:
            lines.append(f"#EXTINF:-1 {' '.join(attrs)},{channel.name}")
            lines.append(stream.url)
    Path(path).write_text("\n".join(lines) + "\n", encoding="utf-8")


def write_txt(channels, path) -> None:
    lines = []
    last_category = None
    for channel in channels:
        if channel.category != last_category:
            lines.append(f"{channel.category},#genre#")
            last_category = channel.category
        for stream in channel.streams:
            lines.append(f"{channel.name},{stream.url}")
    Path(path).write_text("\n".join(lines) + "\n", encoding="utf-8")


def write_json(channels, path, meta=None) -> None:
    payload = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "channel_count": len(channels),
        "stream_count": sum(len(channel.streams) for channel in channels),
        "channels": [
            {
                "name": channel.name,
                "category": channel.category,
                "logo": channel.logo,
                "tvg_id": channel.tvg_id,
                "tvg_name": channel.tvg_name,
                "streams": [
                    {
                        "url": stream.url,
                        "latency_ms": stream.latency_ms,
                        "resolution": stream.resolution,
                        "source": stream.source,
                    }
                    for stream in channel.streams
                ],
            }
            for channel in channels
        ],
    }
    if meta:
        payload["meta"] = meta
    Path(path).write_text(
        json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8"
    )


REGION_ORDER = ("domestic", "hkmo", "overseas", "other")


def _write_by_format(channels, fmt, target, meta=None):
    if fmt in ("m3u", "m3u8"):
        write_m3u(channels, target)
    elif fmt == "txt":
        write_txt(channels, target)
    elif fmt == "json":
        write_json(channels, target, meta)
    else:
        return False
    return True


def export_all(channels, output_dir, basename, formats, meta=None) -> list[Path]:
    directory = Path(output_dir)
    directory.mkdir(parents=True, exist_ok=True)
    written = []
    for fmt in formats:
        fmt = fmt.lower().strip()
        target = directory / f"{basename}.{fmt}"
        if _write_by_format(channels, fmt, target, meta):
            written.append(target)
    return written


def export_regions(
    region_channels, output_dir, formats, meta=None, include_all=False
) -> list[Path]:
    directory = Path(output_dir)
    directory.mkdir(parents=True, exist_ok=True)
    written = []
    for region in REGION_ORDER:
        channels = region_channels.get(region) or []
        if not channels:
            continue
        region_meta = dict(meta or {})
        region_meta["region"] = region
        for fmt in formats:
            fmt = fmt.lower().strip()
            target = directory / f"{region}.{fmt}"
            if _write_by_format(channels, fmt, target, region_meta):
                written.append(target)
    if include_all:
        merged = []
        for region in REGION_ORDER:
            merged.extend(region_channels.get(region) or [])
        if merged:
            for fmt in formats:
                fmt = fmt.lower().strip()
                target = directory / f"all.{fmt}"
                if _write_by_format(merged, fmt, target, meta):
                    written.append(target)
    return written