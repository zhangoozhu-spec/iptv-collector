import requests

from iptv import parser
from iptv.models import Stream
from iptv.net import get_proxies

CHANNELS_API = "https://iptv-org.github.io/api/channels.json"
STREAMS_API = "https://iptv-org.github.io/api/streams.json"
REGION_COUNTRIES = {"HK", "TW", "MO"}
GITHUB_SEARCH = "https://api.github.com/search/repositories"


def discover_iptv_org(timeout=30):
    channels_resp = requests.get(CHANNELS_API, timeout=timeout, proxies=get_proxies())
    channels_resp.raise_for_status()
    streams_resp = requests.get(STREAMS_API, timeout=timeout, proxies=get_proxies())
    streams_resp.raise_for_status()
    channels = channels_resp.json()
    streams = streams_resp.json()
    index = {c["id"]: c for c in channels if c.get("country") in REGION_COUNTRIES}
    result = []
    for stream in streams:
        channel = index.get(stream.get("channel"))
        url = stream.get("url")
        if not channel or not url:
            continue
        result.append(
            Stream(
                url=url,
                name=channel.get("name", ""),
                category="港澳台",
                logo=channel.get("logo", ""),
                tvg_id=channel.get("id", ""),
                tvg_name=channel.get("name", ""),
                source="iptv-org-api",
                region="hkmo",
            )
        )
    return result


def _github_headers(token=None):
    headers = {"Accept": "application/vnd.github+json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    return headers


def _repo_playlists(repo, headers, timeout, max_file_bytes):
    result = []
    for path in ("", "m3u", "txt", "output"):
        api = f"https://api.github.com/repos/{repo}/contents/{path}"
        try:
            resp = requests.get(api, headers=headers, timeout=timeout, proxies=get_proxies())
        except Exception:
            continue
        if resp.status_code != 200:
            continue
        items = resp.json()
        if not isinstance(items, list):
            continue
        for item in items:
            if item.get("type") != "file":
                continue
            name = item.get("name", "").lower()
            if not name.endswith((".m3u", ".m3u8", ".txt")):
                continue
            if item.get("size", 0) > max_file_bytes:
                continue
            download = item.get("download_url")
            if not download:
                continue
            try:
                text = requests.get(download, timeout=timeout, proxies=get_proxies()).text
            except Exception:
                continue
            result.extend(parser.parse_playlist(text, source=f"gh:{repo}"))
    return result


def discover_github(queries, token=None, per_query=5, max_repos=8, timeout=20, max_file_bytes=2_000_000):
    headers = _github_headers(token)
    repos = []
    for query in queries or []:
        try:
            resp = requests.get(
                GITHUB_SEARCH,
                params={
                    "q": query,
                    "sort": "stars",
                    "order": "desc",
                    "per_page": per_query,
                },
                headers=headers,
                timeout=timeout,
                proxies=get_proxies(),
            )
        except Exception:
            continue
        if resp.status_code != 200:
            continue
        for item in resp.json().get("items", []):
            full_name = item.get("full_name")
            if full_name and full_name not in repos:
                repos.append(full_name)
        if len(repos) >= max_repos:
            break
    streams = []
    for repo in repos[:max_repos]:
        streams.extend(_repo_playlists(repo, headers, timeout, max_file_bytes))
    return streams