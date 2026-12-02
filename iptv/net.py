import os

_PROXY = None


def set_proxy(proxy):
    global _PROXY
    _PROXY = (proxy or "").strip() or None


def get_proxy():
    if _PROXY:
        return _PROXY
    return (
        os.environ.get("IPTV_PROXY")
        or os.environ.get("HTTPS_PROXY")
        or os.environ.get("HTTP_PROXY")
        or None
    )


def get_proxies():
    proxy = get_proxy()
    if not proxy:
        return None
    return {"http": proxy, "https": proxy}


def ytdlp_proxy_args():
    proxy = get_proxy()
    return ["--proxy", proxy] if proxy else []