import re

from .models import Stream

ATTR_RE = re.compile(r'([\w-]+)="([^"]*)"')
VALID_SCHEMES = ("http://", "https://", "rtmp://", "rtsp://", "udp://", "rtp://")


def _parse_extinf(line: str) -> dict:
    attrs = {key.lower(): value for key, value in ATTR_RE.findall(line)}
    quote = line.rfind('"')
    tail = line[quote + 1 :] if quote != -1 else line
    display_name = tail.split(",", 1)[1].strip() if "," in tail else ""
    name = display_name or attrs.get("tvg-name", "")
    return {
        "name": name,
        "category": attrs.get("group-title") or "未分类",
        "logo": attrs.get("tvg-logo", ""),
        "tvg_id": attrs.get("tvg-id", ""),
        "tvg_name": attrs.get("tvg-name", ""),
    }


def _valid_url(url: str) -> bool:
    return url.lower().startswith(VALID_SCHEMES)


def parse_m3u(text: str, source: str = "") -> list[Stream]:
    streams: list[Stream] = []
    pending = None
    for raw in text.splitlines():
        line = raw.strip()
        if not line:
            continue
        if line.startswith("#EXTINF"):
            pending = _parse_extinf(line)
        elif line.startswith("#"):
            continue
        elif _valid_url(line):
            info = pending or {}
            streams.append(
                Stream(
                    url=line,
                    name=info.get("name", ""),
                    category=info.get("category", "未分类"),
                    logo=info.get("logo", ""),
                    tvg_id=info.get("tvg_id", ""),
                    tvg_name=info.get("tvg_name", ""),
                    source=source,
                )
            )
            pending = None
    return streams


def parse_txt(text: str, source: str = "") -> list[Stream]:
    streams: list[Stream] = []
    category = "未分类"
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if ",#genre#" in line:
            category = line.split(",#genre#", 1)[0].strip() or "未分类"
            continue
        if "," not in line:
            continue
        name, url = line.split(",", 1)
        url = url.strip()
        if not _valid_url(url):
            continue
        streams.append(
            Stream(url=url, name=name.strip(), category=category, source=source)
        )
    return streams


def parse_playlist(text: str, source: str = "") -> list[Stream]:
    stripped = text.lstrip("\ufeff \t\r\n")
    if "#EXTM3U" in stripped[:512] or "#EXTINF" in stripped:
        return parse_m3u(stripped, source)
    return parse_txt(stripped, source)