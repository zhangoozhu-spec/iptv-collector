# IPTV 直播源采集与整理

从公开 IPTV 订阅地址（m3u / txt）采集频道，自动去重、分类、并发探活，输出 m3u、txt、json 三种格式。

## 安装

```bash
pip install -r requirements.txt
```

## 运行

```bash
python main.py                 # 使用 config.yaml
python main.py --no-probe      # 跳过探活，快速导出
python main.py --probe-mode ffprobe   # 用 ffprobe 深度探测（需已安装 ffmpeg）
python main.py --workers 100 --timeout 6
python main.py --proxy http://127.0.0.1:7890   # 走 VPN / 代理访问境外源
```

产物默认写入 `output/`，**按地区拆分，不会混在一个文件**：`domestic.*`（国内）、`hkmo.*`（港澳台）、`overseas.*`（国外）、`other.*`（其他）。如需合并总表，可设 `output.include_all: true` 额外生成 `all.*`。

## 配置说明（config.yaml）

- `proxy`：HTTP/SOCKS 代理，如 `http://127.0.0.1:7890`；留空则使用系统 VPN 或 `IPTV_PROXY` / `HTTPS_PROXY` 环境变量。
- `subscriptions`：订阅列表，`url` 支持 http(s) 地址或本地文件路径，`enabled` 控制启用；`region` 指定地区（`domestic` / `hkmo` / `overseas`），决定输出到哪个文件。
- `health`：健康库路径与退役阈值，`max_fail` 连续失败达到该次数即标记退役。
- `probe.mode`：`http` 仅校验 HTTP 状态与播放列表内容；`ffprobe` 额外校验真实视频流并读取分辨率。
- `probe.require_video`：为 true 时在 http 模式下再用 ffprobe 复核视频流。
- `output.formats`：输出格式，可含 `m3u`、`txt`、`json`。
- `output.max_sources_per_channel`：同一频道最多保留几条可用线路（按延迟排序）。
- `filters.block_keywords`：频道名包含即丢弃。
- `filters.keep_categories`：只保留指定分类，留空为全部。
- `classify_rules` / `category_order`：按关键词重新归类并决定排序。

## 输出格式

每个地区各自生成 `m3u` / `txt` / `json`：

- **m3u**：标准播放列表，含 `tvg-id`、`tvg-name`、`tvg-logo`、`group-title`，可直接导入 PotPlayer / VLC / TiviMate。
- **txt**：直立源格式，`分类,#genre#` + `频道名,url`，适配多数电视盒子 App。
- **json**：结构化数据，含每个频道多条线路、延迟、来源，便于二次开发或 API 输出。

`data/health.json` 是健康库：记录每条线路的成功/失败次数、最后可用时间；连续失败 `max_fail` 次的线路标记退役，输出只保留本轮实测可用线路，新通过的源自动加入。

## 定时任务与订阅地址

仓库内置两个 GitHub Actions 定时任务：

| workflow | 频率 | 产物 |
| --- | --- | --- |
| `HKMO Live Scan` | 每 8 小时 | `data/hkmo.m3u`（港澳台专门巡检，含全网发现与保活库） |
| `IPTV Full Scan` | 每 6 小时 | `data/full/domestic.m3u`、`data/full/overseas.m3u`、`data/full/other.m3u` |

订阅直链（把 `<user>/<repo>` 换成你的仓库）：

- 国内：`https://raw.githubusercontent.com/<user>/<repo>/main/data/full/domestic.m3u`
- 国外：`https://raw.githubusercontent.com/<user>/<repo>/main/data/full/overseas.m3u`
- 其他：`https://raw.githubusercontent.com/<user>/<repo>/main/data/full/other.m3u`
- 港澳台：`https://raw.githubusercontent.com/<user>/<repo>/main/data/hkmo.m3u`

`output.regions` 决定主工具生成哪些地区文件；默认不生成港澳台，交给专门的港澳台巡检维护，避免两套结果互相覆盖。

## 代理 / VPN

- 系统全局 VPN（TUN 模式）会自然生效；若使用本地代理端口，填 `proxy` 或运行时加 `--proxy`。
- VPN 能解决“境外站点连不上”，但港澳台官网直播仍可能受登录、DRM 或地区版权限制，并非换出口就一定可播。

## 港澳台定时巡检

单独的港澳台巡检模块见 [README-hkmo.md](README-hkmo.md)：三层判死、分片测速、安全阀，可通过 GitHub Actions 每 8 小时免费自动巡检并生成订阅直链。港澳台各台官网入口见 [docs/hkmo-official.md](docs/hkmo-official.md)。

## 内置数据源

`config.yaml` 已预置以下经实测可下载的公开源，默认启用前四个：

| 源 | 说明 | 实测 |
| --- | --- | --- |
| `best-fan/iptv-sources` `cn_cctv.m3u8` | 中国央视源，148 条 | 抽样 20/20 可用 |
| `best-fan/iptv-sources` `cn_province.m3u8` | 中国省级频道，249 条 | 抽样 20/20 可用 |
| `iptv-org/iptv` `countries/cn.m3u` | iptv-org 中国频道，158 条 | 探活约 40% 可用 |
| `imDazui/Tvlist-awesome-m3u-m3u8` `国内电视台202509.m3u` | 全国电视台汇总，1063 条 | 抽样约 40% 可用 |
| `best-fan` `cn_all.m3u8` | 央视+省台合集，404 条 | 抽样 20/20 可用（默认关闭，避免与上两项重复） |
| `imDazui` 港澳台/国外/广播/景区/移动 IPv6 | 分类源 | 可用率较低，默认关闭 |
| `hujingguang/ChinaIPTV`、`Free-TV/IPTV` | 国际与港澳台 | 可用率较低，默认关闭 |

> 默认四项源实测：采集 1594 条，探活可用 829 条，整理为 415 个频道 / 561 条线路（约 34 秒，视网络而定）。

运营商 IPTV 源（北京联通、上海电信等 160+ 个）多为内网/组播地址，公网无法直接播放，故未加入默认配置；如需使用可在 `config.yaml` 中自行添加 `raw.githubusercontent.com` 链接。

## 说明

- `fetch.timeout` / `fetch.retries` / `fetch.workers`：订阅下载的超时、重试与并发。默认串行（1）更稳定，对 `raw.githubusercontent.com` 并发过高易被限流。
- 探活采用线程池并发，`workers` 与 `timeout` 需按网络情况调整；过小易误判，过大易被限流。
- 对下载与探活均设置单条硬超时，避免个别源卡住整个流程。
- 工具仅负责采集与校验，请确保所采集源为可合法公开访问的内容，并遵守当地版权与相关规定。