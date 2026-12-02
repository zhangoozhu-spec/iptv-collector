import argparse
import sys
import time

import yaml

from iptv import exporter, fetcher, health, net, organize, parser, prober

REGIONS = ("domestic", "hkmo", "overseas", "other")
GLOBAL_CATEGORIES = {
    "港澳台": "hkmo",
    "国际频道": "overseas",
    "国外": "overseas",
    "海外": "overseas",
    "央视频道": "domestic",
    "卫视频道": "domestic",
    "地方频道": "domestic",
    "广播电台": "domestic",
}


def load_config(path):
    with open(path, "r", encoding="utf-8") as fh:
        return yaml.safe_load(fh) or {}


def _progress(done, total):
    percent = int(done * 100 / total) if total else 100
    sys.stderr.write(f"\r探活进度: {done}/{total} ({percent}%)")
    if done == total:
        sys.stderr.write("\n")
    sys.stderr.flush()


def resolve_region(stream, declared):
    if declared in REGIONS:
        return declared
    return GLOBAL_CATEGORIES.get(stream.category or "", "other")


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="公开 IPTV 直播源采集与整理工具")
    ap.add_argument("-c", "--config", default="config.yaml")
    ap.add_argument("--no-probe", action="store_true", help="跳过探活，直接导出")
    ap.add_argument("--probe-mode", choices=["http", "ffprobe"])
    ap.add_argument("--workers", type=int)
    ap.add_argument("--output-dir")
    ap.add_argument("--timeout", type=int)
    ap.add_argument("--proxy", help="HTTP/SOCKS 代理，如 http://127.0.0.1:7890")
    args = ap.parse_args(argv)

    config = load_config(args.config)
    net.set_proxy(args.proxy or config.get("proxy"))

    probe_cfg = config.get("probe") or {}
    output_cfg = config.get("output") or {}
    filters = config.get("filters") or {}
    health_cfg = config.get("health") or {}

    probe_enabled = bool(probe_cfg.get("enabled", True)) and not args.no_probe
    probe_mode = args.probe_mode or probe_cfg.get("mode", "http")
    workers = args.workers or int(probe_cfg.get("workers", 50))
    timeout = args.timeout or int(probe_cfg.get("timeout", 8))
    ffprobe_path = probe_cfg.get("ffprobe_path", "ffprobe")
    require_video = bool(probe_cfg.get("require_video", False))

    subscriptions = [s for s in (config.get("subscriptions") or []) if s.get("enabled", True)]
    if not subscriptions:
        print("没有启用的订阅源，请在 config.yaml 中配置 subscriptions", file=sys.stderr)
        return 1

    fetch_cfg = config.get("fetch") or {}
    fetch_results = fetcher.fetch_many(
        subscriptions,
        timeout=int(fetch_cfg.get("timeout", 25)),
        retries=int(fetch_cfg.get("retries", 1)),
        max_workers=int(fetch_cfg.get("workers", 1)),
    )

    streams = []
    for sub, result in zip(subscriptions, fetch_results):
        name = sub.get("name") or sub.get("url")
        if result["error"]:
            print(
                f"[采集] {name} 失败 ({result['elapsed']:.1f}s): {result['error']}",
                file=sys.stderr,
            )
            continue
        try:
            parsed = parser.parse_playlist(result["text"], source=name)
        except Exception as exc:
            print(f"[采集] {name} 解析失败: {exc}", file=sys.stderr)
            continue
        declared = sub.get("region")
        for stream in parsed:
            stream.region = resolve_region(stream, declared)
        streams.extend(parsed)
        print(f"[采集] {name}: {len(parsed)} 条 ({result['elapsed']:.1f}s)")

    if not streams:
        print("未采集到任何源", file=sys.stderr)
        return 1

    streams = organize.dedupe_streams(streams)
    print(f"[去重] 剩余 {len(streams)} 条")

    if probe_enabled:
        print(f"[探活] 模式={probe_mode} 并发={workers} 超时={timeout}s")
        started = time.time()
        prober.probe_many(
            streams,
            workers=workers,
            mode=probe_mode,
            timeout=timeout,
            ffprobe_path=ffprobe_path,
            require_video=require_video,
            progress=_progress,
        )
        alive = sum(1 for stream in streams if stream.status == "ok")
        print(f"[探活] 可用 {alive} 条，耗时 {time.time() - started:.1f}s")

        health_path = health_cfg.get("path", "data/health.json")
        max_fail = int(health_cfg.get("max_fail", 3))
        store = health.load(health_path)
        for stream in streams:
            health.update(store, stream, max_fail)
        health.save(store, health_path, max_fail)
        summary = store.get("summary") or {}
        print(
            f"[健康库] 记录 {summary.get('total', 0)} 条，"
            f"可用 {summary.get('ok', 0)} 条，退役 {summary.get('retired', 0)} 条"
        )
        streams = [stream for stream in streams if stream.status == "ok"]
    else:
        print("[探活] 已跳过")

    region_channels = {}
    for region in REGIONS:
        subset = [stream for stream in streams if stream.region == region]
        if not subset:
            continue
        region_channels[region] = organize.build_channels(
            subset,
            classify_rules=config.get("classify_rules") or [],
            block_keywords=filters.get("block_keywords") or [],
            keep_categories=filters.get("keep_categories") or [],
            category_order=config.get("category_order") or [],
            max_sources=output_cfg.get("max_sources_per_channel", 3),
        )

    allowed_regions = output_cfg.get("regions") or list(REGIONS)
    if allowed_regions:
        region_channels = {
            region: channels
            for region, channels in region_channels.items()
            if region in allowed_regions
        }

    output_dir = args.output_dir or output_cfg.get("dir", "output")
    formats = output_cfg.get("formats") or ["m3u", "txt", "json"]
    meta = {
        "subscriptions": [s.get("name") or s.get("url") for s in subscriptions],
        "probe": probe_mode if probe_enabled else "skipped",
        "proxy": bool(net.get_proxy()),
    }
    written = exporter.export_regions(
        region_channels,
        output_dir,
        formats,
        meta=meta,
        include_all=bool(output_cfg.get("include_all", False)),
    )

    total_channels = sum(len(channels) for channels in region_channels.values())
    total_lines = sum(
        len(channel.streams) for channels in region_channels.values() for channel in channels
    )
    print(f"[完成] 频道 {total_channels} 个，播放线路 {total_lines} 条")
    for region in REGIONS:
        channels = region_channels.get(region)
        if not channels:
            continue
        lines = sum(len(channel.streams) for channel in channels)
        print(f"  {region}: {len(channels)} 频道 / {lines} 线路")
    for path in written:
        print(f"  -> {path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())