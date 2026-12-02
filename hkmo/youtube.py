import shutil
import subprocess

from iptv import net


def is_available():
    return shutil.which("yt-dlp") is not None


def resolve_live(url, timeout=30):
    exe = shutil.which("yt-dlp")
    if not exe:
        return "", "未安装 yt-dlp"
    cmd = [
        exe,
        "--no-warnings",
        "--no-playlist",
        "--skip-download",
        "-g",
        "-f",
        "best[protocol^=m3u8]/best",
        url,
    ]
    cmd += net.ytdlp_proxy_args()
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return "", "yt-dlp 超时"
    except Exception as exc:
        return "", f"yt-dlp 调用失败: {str(exc)[:80]}"
    if proc.returncode != 0:
        stderr = (proc.stderr or "").strip().splitlines()
        return "", (stderr[-1][:140] if stderr else "yt-dlp 返回非零")
    lines = [line.strip() for line in (proc.stdout or "").splitlines() if line.strip()]
    for line in lines:
        if line.startswith("http") and ".m3u8" in line:
            return line, ""
    for line in lines:
        if line.startswith("http"):
            return line, ""
    return "", "未解析到播放地址"