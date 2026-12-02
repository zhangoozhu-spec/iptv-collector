import os
import queue
import threading
import time

import requests

from .net import get_proxies

USER_AGENT = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36"
)


def _decode_response(resp):
    content = resp.content
    charset = (resp.encoding or "").strip()
    if charset and charset.lower() not in ("iso-8859-1", "ascii"):
        try:
            return content.decode(charset)
        except Exception:
            pass
    try:
        return content.decode("utf-8")
    except UnicodeDecodeError:
        fallback = resp.apparent_encoding
        if fallback:
            try:
                return content.decode(fallback)
            except Exception:
                pass
    return content.decode("utf-8", "ignore")


def fetch_text(
    url: str,
    timeout: int = 20,
    retries: int = 2,
    session: requests.Session | None = None,
) -> str:
    if os.path.isfile(url):
        with open(url, "r", encoding="utf-8", errors="ignore") as fh:
            return fh.read()
    client = session or requests.Session()
    headers = {"User-Agent": USER_AGENT}
    last_error = None
    for _ in range(retries + 1):
        try:
            resp = client.get(
                url, headers=headers, timeout=timeout, proxies=get_proxies()
            )
            resp.raise_for_status()
            return _decode_response(resp)
        except Exception as exc:
            last_error = exc
    raise RuntimeError(f"下载失败: {url} ({last_error})")


def fetch_many(
    subscriptions,
    timeout: int = 25,
    retries: int = 1,
    hard_timeout: int | None = None,
    max_workers: int = 1,
):
    results = [{"text": None, "error": "未执行", "elapsed": 0.0} for _ in subscriptions]
    if not subscriptions:
        return results

    hard_timeout = hard_timeout or timeout * (retries + 1) + 8

    if max_workers <= 1:
        for index, sub in enumerate(subscriptions):
            holder = {}

            def runner(sub=sub, holder=holder):
                try:
                    holder["text"] = fetch_text(
                        sub.get("url", ""), timeout=timeout, retries=retries
                    )
                except Exception as exc:
                    holder["error"] = str(exc)[:160]

            start = time.time()
            thread = threading.Thread(target=runner, daemon=True)
            thread.start()
            thread.join(hard_timeout)
            elapsed = time.time() - start
            if thread.is_alive():
                results[index] = {"text": None, "error": "下载超时", "elapsed": elapsed}
            elif "error" in holder:
                results[index] = {"text": None, "error": holder["error"], "elapsed": elapsed}
            else:
                results[index] = {"text": holder.get("text"), "error": None, "elapsed": elapsed}
        return results

    task_queue = queue.Queue()
    for index in range(len(subscriptions)):
        task_queue.put(index)
    result_queue = queue.Queue()
    state = {index: {"started": None, "done": False} for index in range(len(subscriptions))}
    stop = threading.Event()

    def worker():
        while not stop.is_set():
            try:
                index = task_queue.get_nowait()
            except queue.Empty:
                return
            start = time.time()
            state[index]["started"] = start
            sub = subscriptions[index]
            try:
                text = fetch_text(sub.get("url", ""), timeout=timeout, retries=retries)
                result_queue.put((index, text, None, time.time() - start))
            except Exception as exc:
                result_queue.put((index, None, str(exc)[:160], time.time() - start))

    count = max(1, min(max_workers, len(subscriptions)))
    threads = [threading.Thread(target=worker, daemon=True) for _ in range(count)]
    for thread in threads:
        thread.start()

    done = 0

    def finalize(index, text, error, elapsed):
        nonlocal done
        info = state[index]
        if info["done"]:
            return
        info["done"] = True
        results[index] = {"text": text, "error": error, "elapsed": elapsed}
        done += 1

    while done < len(subscriptions):
        try:
            index, text, error, elapsed = result_queue.get(timeout=0.5)
            finalize(index, text, error, elapsed)
            continue
        except queue.Empty:
            pass
        now = time.time()
        for index, info in state.items():
            if info["done"] or info["started"] is None:
                continue
            if now - info["started"] > hard_timeout:
                finalize(index, None, "下载超时", now - info["started"])
    stop.set()
    return results