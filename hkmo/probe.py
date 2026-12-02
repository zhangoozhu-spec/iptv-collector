import re
import time
from dataclasses import dataclass
from urllib.parse import urljoin, urlparse

import requests

from iptv.net import get_proxies

USER_AGENT = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
)

PLACEHOLDER_WORDS = (
    "nosignal",
    "no signal",
    "no program",
    "signal lost",
    "test card",
    "black screen",
    "offline loop",
    "temporarily unavailable",
    "not available",
)

VIDEO_SITES = (
    "youtube.com",
    "youtu.be",
    "bilibili.com",
    "v.qq.com",
    "douyin.com",
    "iqiyi.com",
    "youku.com",
)

PLAYLIST_SUFFIXES = (".m3u8", ".m3u")


@dataclass
class ProbeInfo:
    ok: bool = False
    reason: str = ""
    latency_ms: int = -1
    playlist: str = ""
    segment_url: str = ""
    media_key: str = ""
    cors: bool = False
    status_code: int = 0


def _origin(url):
    parsed = urlparse(url)
    if not parsed.scheme or not parsed.hostname:
        return ""
    port = f":{parsed.port}" if parsed.port else ""
    return f"{parsed.scheme}://{parsed.hostname}{port}"


def is_private_host(host):
    if not host:
        return False
    if host in ("localhost",) or host.endswith(".local"):
        return True
    parts = host.split(".")
    if parts[0] == "10":
        return True
    if parts[0] == "127":
        return True
    if parts[0] == "192" and len(parts) > 1 and parts[1] == "168":
        return True
    if parts[0] == "172" and len(parts) > 1:
        try:
            second = int(parts[1])
        except ValueError:
            return False
        return 16 <= second <= 31
    return False


def media_key_of(url):
    parsed = urlparse(url)
    return f"{parsed.scheme}://{parsed.netloc}{parsed.path}".lower()


def first_media_line(text):
    for raw in text.splitlines():
        line = raw.strip()
        if line and not line.startswith("#"):
            return line
    return ""


def _looks_html(head, content_type):
    if "text/html" in (content_type or "").lower():
        return True
    snippet = head[:512].lstrip().lower()
    return snippet.startswith(b"<!doctype") or snippet.startswith(b"<html")


def _headers(url, referer, range_bytes):
    headers = {"User-Agent": USER_AGENT, "Range": f"bytes=0-{range_bytes}"}
    if referer:
        origin = _origin(url)
        if origin:
            headers["Referer"] = origin
    return headers


def probe_line(url, timeout=7, referer=True, range_bytes=8192, depth=0):
    start = time.time()
    try:
        resp = requests.get(
            url,
            headers=_headers(url, referer, range_bytes),
            timeout=(5, timeout),
            stream=True,
            allow_redirects=True,
            proxies=get_proxies(),
        )
        with resp:
            status = resp.status_code
            elapsed = int((time.time() - start) * 1000)
            if status >= 400:
                return ProbeInfo(
                    ok=False,
                    reason=f"HTTP {status}",
                    latency_ms=elapsed,
                    status_code=status,
                )
            content_type = resp.headers.get("Content-Type", "")
            cors = bool(resp.headers.get("Access-Control-Allow-Origin"))
            head = b""
            deadline = time.time() + min(timeout, 3)
            for chunk in resp.iter_content(2048):
                head += chunk
                if len(head) >= range_bytes * 2 or time.time() >= deadline:
                    break
            if _looks_html(head, content_type):
                return ProbeInfo(ok=False, reason="返回了网页", latency_ms=elapsed)
            text = head.decode("utf-8", "ignore")
            low_url = url.lower()
            low_text = text.lower()
            if any(site in low_url for site in VIDEO_SITES):
                return ProbeInfo(ok=False, reason="指向视频网站页面", latency_ms=elapsed)
            for word in PLACEHOLDER_WORDS:
                if word in low_text or word in low_url:
                    return ProbeInfo(ok=False, reason=f"占位流（{word}）", latency_ms=elapsed)
            if "#EXTM3U" in text:
                if "#EXT-X-STREAM-INF" in text:
                    if depth >= 2:
                        return ProbeInfo(ok=False, reason="主列表嵌套过深", latency_ms=elapsed)
                    child = first_media_line(text)
                    if not child:
                        return ProbeInfo(ok=False, reason="空播放列表", latency_ms=elapsed)
                    sub = probe_line(
                        urljoin(url, child), timeout, referer, range_bytes, depth + 1
                    )
                    if sub.ok:
                        sub.latency_ms = elapsed
                        sub.cors = sub.cors or cors
                    return sub
                if "#EXTINF" not in text:
                    return ProbeInfo(ok=False, reason="空播放列表", latency_ms=elapsed)
                segment = first_media_line(text)
                segment_url = urljoin(url, segment) if segment else ""
                if segment_url:
                    if any(site in segment_url.lower() for site in VIDEO_SITES):
                        return ProbeInfo(ok=False, reason="指向视频网站页面", latency_ms=elapsed)
                    if is_private_host(urlparse(segment_url).hostname or ""):
                        return ProbeInfo(ok=False, reason="分片指向内网", latency_ms=elapsed)
                return ProbeInfo(
                    ok=True,
                    latency_ms=elapsed,
                    playlist=text,
                    segment_url=segment_url,
                    media_key=media_key_of(url),
                    cors=cors,
                    status_code=status,
                )
            if head:
                if is_private_host(urlparse(url).hostname or ""):
                    return ProbeInfo(ok=False, reason="指向内网", latency_ms=elapsed)
                return ProbeInfo(
                    ok=True,
                    latency_ms=elapsed,
                    segment_url=url,
                    media_key=media_key_of(url),
                    cors=cors,
                    status_code=status,
                )
            return ProbeInfo(ok=False, reason="空响应", latency_ms=elapsed)
    except requests.Timeout:
        return ProbeInfo(ok=False, reason="超时")
    except Exception as exc:
        if "timed out" in str(exc).lower():
            return ProbeInfo(ok=False, reason="超时")
        return ProbeInfo(ok=False, reason=f"请求失败: {str(exc)[:60]}")


def _is_playlist_target(target):
    path = urlparse(target).path.lower()
    return path.endswith(PLAYLIST_SUFFIXES)


def _resolve_segment(target, timeout, referer, max_depth=2):
    current = target
    for _ in range(max_depth):
        if not _is_playlist_target(current):
            return current
        try:
            resp = requests.get(
                current,
                headers=_headers(current, referer, 8192),
                timeout=(5, timeout),
                stream=True,
                proxies=get_proxies(),
            )
            with resp:
                if resp.status_code >= 400:
                    return ""
                if "text/html" in resp.headers.get("Content-Type", "").lower():
                    return ""
                text = resp.content.decode("utf-8", "ignore")
        except Exception:
            return ""
        if "#EXTM3U" not in text:
            return current
        segment = first_media_line(text)
        if not segment:
            return ""
        current = urljoin(current, segment)
    return current


def _download_rate(target, timeout, cap_ms, cap_bytes, min_bytes, referer):
    headers = _headers(target, referer, cap_bytes - 1)
    start = time.time()
    total = 0
    try:
        resp = requests.get(
            target,
            headers=headers,
            timeout=(5, timeout),
            stream=True,
            proxies=get_proxies(),
        )
        with resp:
            if resp.status_code >= 400:
                return 0.0
            content_type = resp.headers.get("Content-Type", "").lower()
            if "text/html" in content_type or "mpegurl" in content_type:
                return 0.0
            for chunk in resp.iter_content(8192):
                total += len(chunk)
                if total >= cap_bytes or (time.time() - start) * 1000 >= cap_ms:
                    break
    except Exception:
        return 0.0
    elapsed = time.time() - start
    if total < min_bytes or elapsed <= 0:
        return 0.0
    return total / 1024 / elapsed


def measure_kbps(
    target,
    timeout=7,
    cap_ms=3000,
    cap_bytes=400 * 1024,
    min_bytes=8192,
    retry_below=60,
    referer=True,
):
    if not target:
        return 0.0
    segment = _resolve_segment(target, timeout, referer)
    if not segment:
        return 0.0
    first = _download_rate(segment, timeout, cap_ms, cap_bytes, min_bytes, referer)
    if first >= retry_below:
        return round(first, 1)
    second = _download_rate(segment, timeout, cap_ms, cap_bytes, min_bytes, referer)
    return round(max(first, second), 1)