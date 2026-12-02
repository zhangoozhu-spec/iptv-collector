from dataclasses import dataclass, field


@dataclass
class Stream:
    url: str
    name: str = ""
    category: str = "未分类"
    logo: str = ""
    tvg_id: str = ""
    tvg_name: str = ""
    source: str = ""
    region: str = "other"
    status: str = "unknown"
    latency_ms: int = -1
    resolution: str = ""
    error: str = ""
    kbps: float = 0.0
    reason: str = ""
    cors: bool = False
    media_key: str = ""
    segment_url: str = ""
    probe_playlist: str = ""


@dataclass
class Channel:
    name: str
    category: str = "未分类"
    logo: str = ""
    tvg_id: str = ""
    tvg_name: str = ""
    streams: list[Stream] = field(default_factory=list)