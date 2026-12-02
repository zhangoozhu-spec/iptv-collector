import re
import unicodedata

QUALITY_RE = re.compile(
    r"(?i)(\(?\b\d{3,4}p\b\)?|\[?\b(hd|fhd|uhd|sd|4k|8k)\b\]?|高清|超清|蓝光|标清|\[not 24/7\])"
)


def normalize_url(url: str) -> str:
    return (url or "").strip().split("#", 1)[0].strip()


def normalize_name(name: str) -> str:
    text = unicodedata.normalize("NFKC", name or "").lower()
    return re.sub(r"[\s\-_·•.,:：|/\\()（）\[\]【】]+", "", text)


def channel_key(name: str) -> str:
    text = QUALITY_RE.sub("", unicodedata.normalize("NFKC", name or ""))
    return normalize_name(text) or name