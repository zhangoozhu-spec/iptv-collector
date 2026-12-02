# 港澳台直播源定时巡检

在现有采集工具之外，单独对**港澳台频道**做定时巡检：只保留实测可播的线路，生成可直接订阅的 `data/hkmo.m3u`，并记录每条线路的状态、延迟、速率。默认每 8 小时自动跑一次。

## 本地运行

```bash
pip install -r requirements.txt
python scan_hkmo.py --config config.hkmo.yaml          # 完整巡检
python scan_hkmo.py --no-probe                          # 只采集+筛选
python scan_hkmo.py --no-speed --limit 20               # 小样本快速验证
python scan_hkmo.py --proxy http://127.0.0.1:7890       # 走 VPN / 代理
```

产物：`data/hkmo.m3u`（成品列表）、`data/hkmo-health.json`（巡检报告）。

## 判活逻辑（三层判死）

1. **探活**：带 Chrome UA、源站 Referer、`Range: bytes=0-8191`，7 秒超时。HTTP 200 且内容像播放列表才算通过。
2. **直接判死**：HTTP ≥ 400、返回网页、指向视频网站、空播放列表、分片指向内网、超时。
3. **L1 占位流**：播放列表/URL 含 `nosignal`、`no signal`、`test card`、`black screen` 等关键词。
4. **L2 多台共用**：同一媒体地址被 ≥4 个**聚类后**的不同台共用，判为占位素材。
5. **L3 带宽不足**：下钻到真实分片测速，`>0 且 <40KB/s` 判死；测不出（0）**不判死**，避免地区限制误杀。

测速最多采样两次取最大值，单次限时 3 秒 / 400KB，少于 8KB 不下结论。

## 合并与安全阀

- 按频道名归一化合并（去括号、去空格连字符、去高清/HD/4K 后缀），每台最多保留 3 条线路。
- 线路排序：速率降序 → 延迟升序；频道之间也按速率排序。
- 安全阀：本轮频道数需 ≥3，且不少于历史最好成绩的 50%，或被解释了（剔除了占位/限速台）。不达标则保留上一轮列表，只更新报告。

## 数据来源与官网入口

默认启用 8 个源：iptv-org 的 `hk` / `tw` / `mo` / `zho`、Dazui 港澳台合集与国内合集、BurningC4 中文 IPv4、Guovin `gd` 优选输出。

- Guovin `gd` 输出实测有港澳台增量（凤凰资讯、TVBS 亚洲等），已默认启用。
- 其他社区 fork（TV1 / JunTV / 3377 / alexyanghx）产物同质化严重，抽样 80 条港澳台线路 0 可用，未纳入源池。
- 港澳台各台官网入口见 [docs/hkmo-official.md](docs/hkmo-official.md)，共 302 个带官网的频道。官网直播多需登录、DRM 或受地区限制，且常以内嵌 YouTube 提供，地址会频繁变化，因此未直接写入 m3u 源池；如需可从官网入口自行获取。

实测（2026-12-02，本地出口）：8 源采集 3233 条 → 港澳台候选 161 条 → 可用 10 条 → 8 个台 / 10 条线路，约 51 秒。可用率受出口线路影响明显，GitHub Actions 的海外出口结果会不同。

## 全网发现与保活库

### 全网发现

每轮巡检除了固定源池，还会主动发现新源：

- `discovery.iptv_org`（默认开启）：读取 iptv-org 官方 `channels.json` + `streams.json`，汇总香港 / 台湾 / 澳门全部公开流。
- `discovery.github.enabled`（默认关闭）：用 GitHub 搜索关键词，抓取候选仓库里的 m3u / txt，再筛选港澳台。启用时建议提供 `GITHUB_TOKEN` 提高限额。

### 保活库

`data/hkmo-library.json` 是持久维护库，跨轮保存每条线路：

- `first_seen` / `last_seen` / `last_ok`：发现与可用时间。
- `ok_streak` / `fail_streak` / `retired`：连续成功/失败与退役状态。
- `ttl_hours`（默认 24）：最近成功的线路在有效期内即使本轮未采到，也继续保留。
- `max_fail`（默认 3）：连续失败达到阈值才退役；未达阈值仍保留作备用，避免临时抖动误删。
- `retire_days`（默认 7）：退役记录保留天数，之后物理清理。

成品列表 = 本轮实测可用 + 库中仍在有效期内的可用线路，自动去重。新发现的源通过探活后自动入库，死链自动退出输出。

## 健康跟踪

`data/hkmo-health.json` 记录每条候选线路的 `status`、延迟、速率、死因，以及 `failStreak`（连续失败次数）和 `retired`（是否达到退役阈值）。成品列表只包含本轮实测可用的线路，新通过的线路自动进入，死链自动剔除。

## 代理 / VPN 与官方 YouTube 直播

### 代理

- 系统全局 VPN（TUN 模式）会直接生效；若用本地代理端口，填 `proxy: http://127.0.0.1:7890`，或运行时 `--proxy`，或环境变量 `IPTV_PROXY`。
- VPN 解决的是“境外站点连不上”；港澳台官网直播仍可能受登录、DRM、地区版权限制，并非换出口就一定可播。

### 官方 YouTube 直播（可选）

港澳台不少官方频道以 YouTube 直播提供。开启 `official_live` 后，每轮巡检会用 `yt-dlp` 重新解析当前直播地址为 m3u8，再走同一套探活 / 测速：

```yaml
official_live:
  enabled: true
  timeout: 30
  channels:
    - name: 公视主频
      url: https://www.youtube.com/@PTS_Taiwan/live
      enabled: true
```

- 需要安装 `yt-dlp`（已列入 requirements）并能访问 YouTube，通常需要代理/VPN。
- 每轮巡检都重新解析，地址自动更新；但 YouTube 的 m3u8 带签名，**时效通常只有数小时**，成品列表需定期重新拉取。
- 示例频道地址请替换为你确认的官方 `/live` 地址；解析失败会自动跳过，不影响其他源。

## 部署到免费服务器（GitHub Actions）

GitHub Actions 对公开仓库免费，每 8 小时跑一次巡检并自动提交结果，无需自建服务器。

1. 把整个项目推送到 GitHub 仓库（公开或私有均可，公开仓库 Actions 免费额度更充足）。
2. 确认已包含 `.github/workflows/hkmo.yml`，GitHub 的 **Actions** 页面会自动出现 `HKMO Live Scan`。
3. 在 **Settings → Actions → General → Workflow permissions** 选择 **Read and write permissions**，否则无法提交结果。
4. 到 **Actions → HKMO Live Scan → Run workflow** 手动跑一次，确认生成 `data/hkmo.m3u`。
5. 之后每 8 小时自动运行；订阅地址为：

```
https://raw.githubusercontent.com/<你的用户名>/<仓库名>/<分支>/data/hkmo.m3u
```

巡检报告直链：

```
https://raw.githubusercontent.com/<你的用户名>/<仓库名>/<分支>/data/hkmo-health.json
```

> 若想改为 GitHub Pages 发布，可在 workflow 末尾增加 `actions/deploy-pages`，把 `data/` 作为站点目录发布。

### 不想用 GitHub Actions

任意一台能跑 Python 的机器（含免费容器/云函数）加 cron 即可：

```cron
0 */8 * * * cd /path/to/project && python scan_hkmo.py --config config.hkmo.yaml
```

## 配置项（config.hkmo.yaml）

| 项 | 说明 |
| --- | --- |
| `sources` | 源池，`enabled` 控制启用；默认启用 8 个含港澳台的源 |
| `filters.group_re` / `filters.name_re` | 港澳台分组与台名正则 |
| `probe.timeout` / `probe.workers` / `probe.referer` | 探活超时、并发、是否带 Referer |
| `probe.shared_threshold` | L2 多台共用判定阈值（默认 4） |
| `speed.min_kbps` / `speed.cap_ms` | L3 限速阈值与单次采样上限 |
| `merge.max_lines` | 每个台最多保留线路数 |
| `safety.min_channels` / `safety.floor_ratio` | 安全阀下限 |
| `proxy` | HTTP/SOCKS 代理，留空则用系统 VPN 或 `IPTV_PROXY` |
| `official_live` | 官方 YouTube 直播动态解析（见上文） |
| `health.max_fail` | 连续失败退役阈值（默认 3） |
| `discovery.iptv_org` | 是否用 iptv-org 全量 API 发现港澳台新源 |
| `discovery.github` | GitHub 搜索发现（默认关闭，可配 queries） |
| `library.*` | 保活库路径、TTL、退役阈值 |
| `output.dir` | 产物目录（默认 `data`） |

## 说明

- 巡检结果受出口线路影响很大：海外 runner 访问海外 CDN 快、访问部分境内源慢，反之亦然。测速为 0 时不判死，正是为了避免这类误杀。
- 本工具只做采集与可用性校验，请仅用于可合法公开访问的内容。