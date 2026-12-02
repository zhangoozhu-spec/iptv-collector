import argparse
import os
import sys
import time
from pathlib import Path

import yaml

from hkmo import discover, library, pipeline
from iptv import fetcher, parser
from iptv.models import Stream


def _progress(label):
    def report(done, total):
        sys.stderr.write(f"\r{label}: {done}/{total}")
        if done == total:
            sys.stderr.write("\n")
        sys.stderr.flush()

    return report


def _collect_official_live(config):
    from hkmo import youtube

    resolved = []
    if not youtube.is_available():
        print("[YouTube] 未安装 yt-dlp，跳过官方直播解析", file=sys.stderr)
        return resolved
    timeout = int(config.get("timeout", 30))
    for channel in config.get("channels") or []:
        if not channel.get("enabled", True):
            continue
        name = channel.get("name") or channel.get("url")
        url, error = youtube.resolve_live(channel.get("url", ""), timeout=timeout)
        if error:
            print(f"[YouTube] {name} 解析失败: {error}", file=sys.stderr)
            continue
        resolved.append(
            Stream(
                url=url,
                name=name,
                category="港澳台",
                source=f"youtube:{name}",
                region=channel.get("region", "hkmo"),
            )
        )
        print(f"[YouTube] {name} -> {url[:90]}")
    return resolved


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="港澳台直播源定时巡检")
    ap.add_argument("-c", "--config", default="config.hkmo.yaml")
    ap.add_argument("--no-probe", action="store_true", help="只采集与筛选")
    ap.add_argument("--no-speed", action="store_true", help="跳过测速")
    ap.add_argument("--no-write", action="store_true", help="不写输出文件")
    ap.add_argument("--output-dir")
    ap.add_argument("--limit", type=int, default=0, help="仅巡检前 N 条候选")
    args = ap.parse_args(argv)

    with open(args.config, "r", encoding="utf-8") as fh:
        config = yaml.safe_load(fh) or {}

    started = time.time()
    sources = [s for s in (config.get("sources") or []) if s.get("enabled", True)]
    if not sources:
        print("没有启用的源", file=sys.stderr)
        return 1

    fetch_cfg = config.get("fetch") or {}
    results = fetcher.fetch_many(
        sources,
        timeout=int(fetch_cfg.get("timeout", 20)),
        retries=int(fetch_cfg.get("retries", 1)),
        max_workers=int(fetch_cfg.get("workers", 6)),
    )

    streams = []
    for sub, result in zip(sources, results):
        label = sub.get("id") or sub.get("name") or sub.get("url")
        if result["error"]:
            print(f"[采集] {label} 失败 ({result['elapsed']:.1f}s): {result['error']}", file=sys.stderr)
            continue
        parsed = parser.parse_playlist(result["text"], source=label)
        streams.extend(parsed)
        print(f"[采集] {label}: {len(parsed)} 条 ({result['elapsed']:.1f}s)")

    filters = config.get("filters") or {}
    selected = pipeline.select_hkmo(
        streams,
        filters.get("group_re", ""),
        filters.get("name_re", ""),
    )
    selected = pipeline.dedupe(selected)

    discovery_cfg = config.get("discovery") or {}
    discovered = 0
    if discovery_cfg.get("iptv_org", False):
        try:
            extra = discover.discover_iptv_org(
                timeout=int(discovery_cfg.get("timeout", 30))
            )
            discovered += len(extra)
            print(f"[发现] iptv-org API: {len(extra)} 条")
            selected.extend(extra)
        except Exception as exc:
            print(f"[发现] iptv-org API 失败: {exc}", file=sys.stderr)

    github_cfg = discovery_cfg.get("github") or {}
    if github_cfg.get("enabled", False):
        try:
            extra = discover.discover_github(
                github_cfg.get("queries") or [],
                token=os.environ.get("GITHUB_TOKEN"),
                per_query=int(github_cfg.get("per_query", 5)),
                max_repos=int(github_cfg.get("max_repos", 8)),
                timeout=int(discovery_cfg.get("timeout", 30)),
            )
            extra = pipeline.select_hkmo(
                extra, filters.get("group_re", ""), filters.get("name_re", "")
            )
            discovered += len(extra)
            print(f"[发现] GitHub 搜索: {len(extra)} 条")
            selected.extend(extra)
        except Exception as exc:
            print(f"[发现] GitHub 搜索失败: {exc}", file=sys.stderr)

    selected = pipeline.dedupe(selected)
    if args.limit > 0:
        selected = selected[: args.limit]

    official = config.get("official_live") or {}
    if official.get("enabled", False):
        selected.extend(_collect_official_live(official))
        selected = pipeline.dedupe(selected)

    print(
        f"[筛选] 候选 {len(selected)} 条（抓取 {len(streams)} 条，发现 {discovered} 条）"
    )

    if args.no_probe:
        print(f"[完成] 仅采集筛选，耗时 {time.time() - started:.1f}s")
        return 0

    probe_cfg = config.get("probe") or {}
    timeout = int(probe_cfg.get("timeout", 7))
    referer = bool(probe_cfg.get("referer", True))
    range_bytes = int(probe_cfg.get("range_bytes", 8192))
    workers = int(probe_cfg.get("workers", 40))

    alive = pipeline.probe_all(
        selected,
        timeout=timeout,
        referer=referer,
        range_bytes=range_bytes,
        workers=workers,
        progress=_progress("探活"),
    )
    print(f"[探活] 通过 {alive}/{len(selected)}")

    shared_hit = pipeline.mark_shared_placeholders(
        selected, int(probe_cfg.get("shared_threshold", 4))
    )
    print(f"[判死L2] 多台共用占位 {shared_hit} 条")

    speed_hit = 0
    if not args.no_speed:
        speed_cfg = config.get("speed") or {}
        speed_hit = pipeline.measure_all(
            selected,
            workers=int(speed_cfg.get("workers", 12)),
            timeout=timeout,
            cap_ms=int(speed_cfg.get("cap_ms", 3000)),
            cap_bytes=int(speed_cfg.get("cap_bytes", 409600)),
            min_bytes=int(speed_cfg.get("min_bytes", 8192)),
            retry_below=int(speed_cfg.get("retry_below_kbps", 60)),
            min_kbps=int(speed_cfg.get("min_kbps", 40)),
            referer=referer,
            progress=_progress("测速"),
        )
        print(f"[判死L3] 带宽不足 {speed_hit} 条")

    library_cfg = config.get("library") or {}
    output_cfg = config.get("output") or {}
    output_dir = Path(args.output_dir or output_cfg.get("dir", "data"))
    library_path = Path(library_cfg.get("path") or (output_dir / "hkmo-library.json"))
    lib_max_fail = int(library_cfg.get("max_fail", 3))
    lib_ttl = float(library_cfg.get("ttl_hours", 24))
    lib = library.load(library_path)
    for stream in selected:
        library.observe(lib, stream, lib_max_fail)
    pruned = library.prune(lib, float(library_cfg.get("retire_days", 7)))
    cached = library.rebuild_streams(lib, lib_ttl, lib_max_fail)
    library.save(lib, library_path, lib_max_fail, lib_ttl)
    lib_summary = lib.get("summary") or {}
    print(
        f"[维护库] 总 {lib_summary.get('total', 0)}，健康 {lib_summary.get('healthy', 0)}，"
        f"退役 {lib_summary.get('retired', 0)}，清理 {pruned}，缓存可用 {len(cached)}"
    )

    merge_cfg = config.get("merge") or {}
    merged = pipeline.dedupe([s for s in selected if s.status == "ok"] + cached)
    channels = pipeline.build_channels(
        merged, max_lines=int(merge_cfg.get("max_lines", 3))
    )

    m3u_path = output_dir / output_cfg.get("m3u", "hkmo.m3u")
    health_path = output_dir / output_cfg.get("health", "hkmo-health.json")

    previous = pipeline.load_health(health_path)
    previous_best = int((previous.get("meta") or {}).get("bestCount", 0))
    explained = (shared_hit + speed_hit) > 0
    safety_cfg = config.get("safety") or {}
    safe, safety_meta = pipeline.safety_check(
        len(channels),
        previous_best,
        explained,
        min_channels=int(safety_cfg.get("min_channels", 3)),
        floor_ratio=float(safety_cfg.get("floor_ratio", 0.5)),
    )

    meta = {
        "ok": safe,
        "safeToPatch": safe,
        "bestCount": safety_meta["bestCount"],
        "floor": safety_meta["floor"],
        "previousBest": previous_best,
        "candidateCount": len(selected),
        "aliveCount": alive,
        "channelCount": len(channels),
        "lineCount": sum(len(channel.streams) for channel in channels),
        "sharedHit": shared_hit,
        "speedHit": speed_hit,
        "explained": explained,
        "elapsedMs": int((time.time() - started) * 1000),
        "discoveredCount": discovered,
        "cachedCount": len(cached),
        "library": lib_summary,
        "sources": [s.get("id") or s.get("name") for s in sources],
    }

    if not args.no_write:
        if safe:
            pipeline.write_m3u(channels, m3u_path)
            print(f"[写回] {m3u_path}")
        else:
            print("[安全阀] 本轮结果不达标，保留旧列表", file=sys.stderr)
        health_max_fail = int((config.get("health") or {}).get("max_fail", 3))
        pipeline.write_health(
            channels,
            selected,
            health_path,
            meta,
            previous=previous,
            max_fail=health_max_fail,
        )
        print(f"[报告] {health_path}")

    print(
        f"[完成] 候选 {len(selected)} → 可用 {alive} → 频道 {len(channels)} / "
        f"线路 {meta['lineCount']}，耗时 {meta['elapsedMs'] / 1000:.1f}s"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())