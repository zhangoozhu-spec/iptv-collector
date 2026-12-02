from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"


def parse(path):
    if not path.exists():
        return []
    entries = []
    pending = []
    for raw in path.read_text(encoding="utf-8", errors="ignore").splitlines():
        line = raw.strip()
        if not line:
            continue
        if line.startswith("#EXTM3U"):
            continue
        if line.startswith("#"):
            pending.append(line)
            continue
        if pending:
            entries.append(("\n".join(pending), line))
            pending = []
    return entries


def merge(name, parts):
    seen = set()
    merged = []
    for part in parts:
        for extinf, url in parse(part):
            if url in seen:
                continue
            seen.add(url)
            merged.append((extinf, url))
    if not merged:
        print(f"{name}: 0 streams, skipped")
        return 0
    lines = ["#EXTM3U"]
    for extinf, url in merged:
        lines.append(extinf)
        lines.append(url)
    DATA.mkdir(parents=True, exist_ok=True)
    (DATA / f"{name}.m3u").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"{name}: {len(merged)} streams")
    return len(merged)


def main():
    domestic = DATA / "full" / "domestic.m3u"
    overseas = DATA / "full" / "overseas.m3u"
    other = DATA / "full" / "other.m3u"
    hkmo = DATA / "hkmo.m3u"
    merge("all", [domestic, hkmo, overseas, other])
    merge("cn-hkmo", [domestic, hkmo])
    merge("hkmo-overseas", [hkmo, overseas])
    merge("cn-overseas", [domestic, overseas])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())