import json
import queue
import subprocess
import threading
import time
from dataclasses import dataclass
from urllib.parse import urljoin

import requests

from .fetcher import USER_AGENT
from .net import get_proxies

VIDEO_HINTS = ("mpegurl", "mp2t", "mp4", "video", "octet-stream")


@dataclass
class ProbeResult:
    ok: bool
    latency_ms: int = -1
    resolution: str = ""
    error: str = ""


def _media_lines(text: str, limit: int = 5) -> list[str]:
    lines: list[str] = []
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        lines.append(line)
        if len(lines) >= limit:
            break
    return lines


def probe_http(url: str, timeout: int = 8, depth: int = 0) -> ProbeResult:
    start = time.time()
    try:
        resp = requests.get(
            url,
            headers={"User-Agent": USER_AGENT},
            timeout=(min(timeout, 6), timeout),
            stream=True,
            allow_redirects=True,
            proxies=get_proxies(),
        )
        with resp:
            if resp.status_code >= 400:
                return ProbeResult(False, error=f"HTTP {resp.status_code}")
            content_type = resp.headers.get("Content-Type", "").lower()
            head = b""
            deadline = time.time() + min(timeout, 4)
            for chunk in resp.iter_content(2048):
                head += chunk
                if len(head) >= 4096 or time.time() >= deadline:
                    break
            elapsed = int((time.time() - start) * 1000)
            text = head.decode("utf-8", "ignore")
            if "#EXTM3U" in text:
                if "#EXT-X-STREAM-INF" in text and depth < 2:
                    for child in _media_lines(text):
                        child_url = urljoin(url, child)
                        result = probe_http(child_url, timeout, depth + 1)
                        if result.ok:
                            return ProbeResult(True, elapsed, result.resolution, "")
                    return ProbeResult(False, elapsed, "", "子播放列表不可用")
                return ProbeResult(True, elapsed, "", "")
            if head:
                return ProbeResult(True, elapsed, "", "")
            if content_type and not content_type.startswith("text"):
                if any(hint in content_type for hint in VIDEO_HINTS):
                    return ProbeResult(True, elapsed, "", "")
            return ProbeResult(False, elapsed, "", "空响应")
    except Exception as exc:
        return ProbeResult(False, error=str(exc)[:120])


def probe_ffprobe(url: str, ffprobe_path: str = "ffprobe", timeout: int = 10) -> ProbeResult:
    start = time.time()
    cmd = [
        ffprobe_path,
        "-v",
        "error",
        "-rw_timeout",
        str(int(timeout * 1_000_000)),
        "-select_streams",
        "v:0",
        "-show_entries",
        "stream=width,height,codec_name",
        "-of",
        "json",
        url,
    ]
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout + 5)
    except FileNotFoundError:
        return ProbeResult(False, error="未找到 ffprobe")
    except subprocess.TimeoutExpired:
        return ProbeResult(False, error="ffprobe 超时")
    elapsed = int((time.time() - start) * 1000)
    if proc.returncode != 0:
        return ProbeResult(False, elapsed, "", (proc.stderr or "").strip()[:120])
    try:
        data = json.loads(proc.stdout or "{}")
    except json.JSONDecodeError:
        return ProbeResult(False, elapsed, "", "ffprobe 输出无法解析")
    streams = data.get("streams") or []
    if not streams:
        return ProbeResult(False, elapsed, "", "无视频流")
    info = streams[0]
    width, height = info.get("width"), info.get("height")
    resolution = f"{width}x{height}" if width and height else ""
    return ProbeResult(True, elapsed, resolution, "")


def probe_url(
    url: str,
    mode: str = "http",
    timeout: int = 8,
    ffprobe_path: str = "ffprobe",
    require_video: bool = False,
) -> ProbeResult:
    if mode == "ffprobe":
        return probe_ffprobe(url, ffprobe_path, timeout)
    result = probe_http(url, timeout)
    if result.ok and require_video:
        check = probe_ffprobe(url, ffprobe_path, timeout)
        if not check.ok:
            return check
        result.resolution = check.resolution
    return result


def probe_many(
    streams,
    workers: int = 50,
    mode: str = "http",
    timeout: int = 8,
    ffprobe_path: str = "ffprobe",
    require_video: bool = False,
    progress=None,
    hard_timeout: int | None = None,
) -> None:
    total = len(streams)
    if not total:
        return

    hard_timeout = hard_timeout or max(timeout + 5, 10)
    task_queue = queue.Queue()
    for stream in streams:
        task_queue.put(stream)
    result_queue = queue.Queue()
    state = {id(stream): {"started": None, "done": False} for stream in streams}
    stop = threading.Event()

    def worker():
        while not stop.is_set():
            try:
                stream = task_queue.get_nowait()
            except queue.Empty:
                return
            state[id(stream)]["started"] = time.time()
            try:
                result = probe_url(stream.url, mode, timeout, ffprobe_path, require_video)
            except Exception as exc:
                result = ProbeResult(False, error=str(exc)[:120])
            result_queue.put((stream, result))

    threads = [
        threading.Thread(target=worker, daemon=True)
        for _ in range(max(1, min(workers, total)))
    ]
    for thread in threads:
        thread.start()

    done = 0

    def finalize(stream, result):
        nonlocal done
        info = state[id(stream)]
        if info["done"]:
            return
        info["done"] = True
        stream.status = "ok" if result.ok else "fail"
        stream.latency_ms = result.latency_ms
        stream.resolution = result.resolution
        stream.error = result.error
        done += 1
        if progress:
            progress(done, total)

    while done < total:
        try:
            stream, result = result_queue.get(timeout=0.5)
            finalize(stream, result)
            continue
        except queue.Empty:
            pass
        now = time.time()
        for stream in streams:
            info = state[id(stream)]
            if info["done"] or info["started"] is None:
                continue
            if now - info["started"] > hard_timeout:
                finalize(stream, ProbeResult(False, error="探测超时"))
    stop.set()