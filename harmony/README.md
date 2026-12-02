# 云栖直播 · HarmonyOS IPTV 播放器

一个纯原生 HarmonyOS NEXT IPTV 直播播放器示例工程，面向手机 / 平板，使用 ArkTS + ArkUI、Stage 模型、entry 模块。支持多 m3u/m3u8 订阅、地区标签、聚合源、频道搜索、收藏、最近播放、AVPlayer + XComponent 播放、多线路手动切换与主线路失败自动容灾，以及订阅拉取专用 HTTP/HTTPS 代理。

> 目标 SDK：API 12（DevEco Studio 5.0，HarmonyOS NEXT）。
> 工程根目录：`/workspace/harmony`，不修改 `/workspace` 下现有 Python 项目。

---

## 1. 环境要求

| 项目 | 版本 / 说明 |
| --- | --- |
| DevEco Studio | 5.0.0 Release 或 5.0.x（支持 HarmonyOS NEXT / API 12） |
| HarmonyOS SDK | 5.0.0(12)，compileSdkVersion / compatibleSdkVersion / targetSdkVersion 均为 5.0.0(12) |
| 开发语言 | ArkTS / ArkUI 声明式 UI |
| 模型 | Stage 模型 |
| 模块 | entry（HAP） |
| 三方依赖 | 无（未使用 npm / ohpm 三方包） |
| 设备 | 手机、平板（phone / tablet） |
| 网络权限 | `ohos.permission.INTERNET` |
| 本地 socket 监听 | 未使用，因此不声明额外 socket 权限 |

---

## 2. 构建运行步骤

1. 打开 DevEco Studio → **File → Open**，选择 `/workspace/harmony`。
2. 等待 IDE 自动执行 **Sync / ohpm install**（本工程无三方依赖，但会生成 `oh_modules` 与 `oh-package-lock.json5`）。
3. 配置签名：
   - **File → Project Structure → Project → Signing Configs**；
   - 勾选 **Automatically generate signature**，登录华为开发者账号；
   - 或配置已有 `.p12` / `.cer` / `.p7b`。
   - 当前 `build-profile.json5` 中 `signingConfigs` 为空，products 中保留 `signingConfig: "default"`。未配置签名时构建可能在签名阶段失败，这是正常现象，不要绕过签名校验。
4. 选择产品 `default`，构建模式 `debug`。
5. 选择 API 12 的手机 / 平板模拟器或真机（真机需开启开发者模式并授权调试）。
6. 点击 **Run**，或在 DevEco 的 Terminal 执行：
   ```bash
   # DevEco 5.0 工程通常在 IDE 内提供 hvigor 环境；如本机已安装 hvigor/ohpm：
   hvigorw assembleHap --mode module -p product=default -p module=entry@default
   ```
   > 本仓库未内置 `hvigorw` / `hvigor-wrapper.js`，请以 DevEco Studio 自带的 hvigor 工具链为准；IDE 首次 Sync 后会自动补齐本地构建环境。
7. 首次启动：
   - 自动读取内置的 3 个默认订阅并刷新；
   - 如果 GitHub raw 直连失败，先进入「设置」配置代理，回到「订阅」点击「全部刷新」；
   - 频道加载后点击卡片播放；同一频道的多线路会在播放页显示。

---

## 3. 代理实现最终方案与依据（重要）

### 3.1 结论

| 场景 | 最终实现 | 是否走 App 内代理 |
| --- | --- | --- |
| 订阅拉取（m3u/m3u8） | `@ohos.net.http` 的 `HttpRequestOptions.usingProxy` + `http.HttpProxy` | **是** |
| 视频播放（AVPlayer + XComponent） | 原生直连，依赖系统级 VPN / HTTP 代理 | **否**（AVPlayer 无公开代理接口） |

### 3.2 订阅拉取代理

实现位置：`entry/src/main/ets/services/HttpService.ets`

- 代理开启时：
  ```ts
  const proxyConfig: http.HttpProxy = {
    host: proxy.host,
    port: proxy.port,
    exclusionList: ['127.0.0.1', 'localhost']
  };
  options.usingProxy = proxyConfig;
  ```
  依据：官方 `@ohos.net.http` 文档中 `HttpRequestOptions.usingProxy` 从 API 10 开始支持；类型为 `HttpProxy`（`host` / `port` / `exclusionList`）。
- 代理关闭时：`options.usingProxy = false`，订阅请求直连，不使用系统代理。
- 代理认证：
  - 官方文档明确：**API 22 起** `HttpProxy` 才支持 `username` / `password` 字段。
  - API 12 工程不能向 `HttpProxy` 传这两个字段；否则会出现类型/参数错误。
  - 本工程会持久化用户名/密码，并在请求头中尽力附加 `Proxy-Authorization: Basic ...`。这只对部分 HTTP 代理有效；HTTPS 的 CONNECT 隧道认证不保证成功。README 与设置页均已明示。
- 代理连通性测试：向默认国内订阅地址发 `HEAD` 请求，返回 2xx / 3xx 时提示 HTTP 状态码；失败时展示可读错误码（2300005 / 2300006 / 2300007 / 2300028 等）。

### 3.3 视频播放代理：为何退化

AVPlayer（API 12）公开接口核对结果：

- 可用：`url`、`fdSrc`、`dataSrc`、`surfaceId`、`videoScaleType`、`loop`、`PlaybackStrategy`、`media.createMediaSourceWithUrl(url, headers)` 等；
- **没有** `proxy` / `setProxy` / `httpProxy` 一类属性或方法；
- `MediaSource` 仅支持自定义 HTTP 请求头，不能指定代理服务器。

因此“给 AVPlayer 直接配置代理”不可行。

本地 HTTP 转发代理方案（应用内 `TCPSocketServer` 监听 `127.0.0.1`，再用上游 HTTP 代理拉流并重写 m3u8）本次**未实现**，原因：

1. 需要实现完整的 HTTP/1.1 代理，而非简单 GET 转发；
2. HLS 需要处理 master playlist → media playlist 两级重写，还要重写 `EXT-X-KEY`、`EXT-X-MAP`、相对/绝对 URL；
3. 需要正确处理 TS/fMP4 二进制分片、Range、chunked、keep-alive、重定向和代理认证；
4. 当前环境没有 HarmonyOS SDK / 真机，无法对 `TCPSocketServer` + AVPlayer 做端到端验证，交付“看起来支持、实际不可用”的代理比明确退化风险更大。

最终按需求允许的退化方案交付：

- 订阅刷新走 App 内代理；
- 视频播放由 AVPlayer 原生直连，需要系统级 VPN / 全局 HTTP 代理才能让播放流量走代理（系统级 HTTP 代理是否被 AVPlayer 使用取决于设备网络栈，最稳妥是 VPN）；
- 播放页底部固定显示「播放代理：未走 App 内代理」；
- 设置页「播放代理能力边界」卡片明确说明；
- README 本节与「已知未验证项」同步说明。

### 3.4 为什么不用 ArkWeb

需求要求 AVPlayer + XComponent（Surface）播放 HLS。核对 ArkWeb 官方接口后：

- ArkWeb 的代理能力由 `webview.ProxyController.applyProxyOverride` 提供，**首批接口从 API 15 开始支持**，不满足本工程 API 12 的目标；
- 即使升级到 API 15+，`ProxyController` 也只作用于应用中的 Web 组件请求，不能作用于 AVPlayer/XComponent 的原生播放链路；
- 引入 ArkWeb 会改变播放架构（Web 播放 HLS 与 AVPlayer 的能力/兼容性不同），不符合需求指定的 AVPlayer + Surface 路线。

因此未采用 ArkWeb，播放代理按 3.3 退化处理。

### 3.5 官方文档依据

- AVPlayer 接口：<https://developer.huawei.com/consumer/cn/doc/harmonyos-references/arkts-apis-media-avplayer>
- 使用 AVPlayer 设置播放 URL：<https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/playback-url-setting-method>
- @ohos.net.http（usingProxy / HttpProxy）：<https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-http>
- ArkWeb ProxyController（API 15+，仅 Web 组件）：<https://developer.huawei.com/consumer/cn/doc/harmonyos-references/arkts-apis-webview-proxycontroller>

---

## 4. 关键页面说明

### 4.1 Index（主容器）

- `Navigation + NavPathStack` 管理播放页路由，不依赖旧 Router。
- 渐变顶部栏（深色主题、品牌区、刷新入口、API 12 标识）。
- 底部导航：直播 / 收藏 / 订阅 / 设置。
- 启动时 `AppStore.init()` + 自动 `refreshAll()`，形成“启动 → 订阅刷新 → 频道列表”的最小闭环。
- 通过 `@StorageLink` 订阅频道、收藏、订阅源、刷新状态版本号，跨页面同步 UI。

### 4.2 LivePage（直播）

- 搜索框：按频道名 / 分组过滤。
- 地区筛选：全部 / 国内 / 港澳台 / 国外，地区标签来自订阅配置或聚合源自动推断。
- 最近播放横向列表。
- 频道卡片网格：`Grid + LazyForEach + ChannelDataSource`，手机 2 列、平板 ≥720vp 3 列。
- 加载态、刷新进度、错误提示、空状态（无订阅 / 无频道 / 无搜索结果）。
- 卡片星标收藏、线路数量、地区标签、点击播放。

### 4.3 FavoritesPage（收藏）

- 收藏频道与本机持久化同步。
- 空状态引导去直播页。
- 卡片取消星标后即时移出列表。
- 点击直接进入播放页。

### 4.4 SubscriptionsPage（订阅）

- 添加多个 m3u/m3u8 地址，支持地区标签：国内 / 港澳台 / 国外 / 聚合。
- 聚合标签：解析后按频道名 + `group-title` 关键词自动归档地区。
- 每个订阅展示：启用开关、URL、频道数、上次刷新时间、错误信息。
- 支持单源刷新、全部刷新、启用/停用、删除。
- 内置 3 个默认 GitHub 订阅，可在界面删除/替换。
- 代理提示：订阅刷新走 App 内代理；播放不走。

### 4.5 SettingsPage（设置）

- HTTP/HTTPS 代理开关、host、port、username、password，保存到 preferences。
- 测试连通（HEAD 默认国内订阅地址）。
- 播放代理能力边界卡片：订阅支持 / 播放不支持，明确依赖系统 VPN/代理。
- 数据管理：刷新全部、清除收藏、清除播放记录、上次刷新时间。
- API 12 代理认证限制说明。

### 4.6 PlayerPage（播放）

- `XComponent(SURFACE)` + `AVPlayer` 播放 HLS / m3u8 / http(s) 流。
- 生命周期：`initialized` 时设置 `surfaceId` 并 `prepare()`；`prepared` 后 `play()`。
- 播放 / 暂停、静音、横竖屏切换、返回。
- 沉浸式全屏：`setWindowLayoutFullScreen(true)` + 隐藏系统栏；退出恢复。
- 线路列表：显示每条线路标签与 URL，手动切换。
- 自动容灾：当前线路 `on('error')` 时自动切到下一条，并 Toast 提示；最后一条仍失败则展示错误卡片。
- 错误提示：主机不存在、超时、网络异常、SSL、明文 HTTP 限制、格式不支持、权限不足等。
- 错误态提供「重试 / 选择线路 / 返回」。

---

## 5. 工程结构

```text
harmony/
├── AppScope/
│   ├── app.json5
│   └── resources/base/
│       ├── element/string.json
│       └── media/app_icon.png
├── entry/
│   ├── build-profile.json5
│   ├── hvigorfile.ts
│   ├── oh-package.json5
│   └── src/main/
│       ├── module.json5
│       ├── ets/
│       │   ├── entryability/EntryAbility.ets
│       │   ├── common/Theme.ets
│       │   ├── model/
│       │   │   ├── Models.ets
│       │   │   ├── AppStore.ets
│       │   │   └── ChannelDataSource.ets
│       │   ├── services/
│       │   │   ├── PreferenceService.ets
│       │   │   ├── HttpService.ets
│       │   │   ├── M3uParser.ets
│       │   │   └── ChannelMerger.ets
│       │   ├── components/
│       │   │   ├── AppIcon.ets
│       │   │   ├── RegionChip.ets
│       │   │   ├── TopBar.ets
│       │   │   ├── BottomNav.ets
│       │   │   ├── NavItem.ets
│       │   │   ├── SectionHeader.ets
│       │   │   ├── SettingInput.ets
│       │   │   ├── EmptyState.ets
│       │   │   ├── ChannelCard.ets
│       │   │   └── SubscriptionCard.ets
│       │   ├── views/
│       │   │   ├── LivePage.ets
│       │   │   ├── FavoritesPage.ets
│       │   │   ├── SubscriptionsPage.ets
│       │   │   └── SettingsPage.ets
│       │   └── pages/
│       │       ├── Index.ets
│       │       └── PlayerPage.ets
│       └── resources/
│           ├── base/element/string.json
│           ├── base/element/color.json
│           ├── base/media/*.svg / icon.png / startIcon.png
│           ├── base/profile/main_pages.json
│           ├── zh_CN/element/string.json
│           └── en_US/element/string.json
├── hvigor/hvigor-config.json5
├── build-profile.json5
├── hvigorfile.ts
├── oh-package.json5
└── README.md
```

---

## 6. 默认订阅与持久化

### 6.1 默认订阅

| 名称 | 地区 | 地址 |
| --- | --- | --- |
| 国内高清源 | 国内 | `https://raw.githubusercontent.com/zhangoozhu-spec/iptv-collector/main/data/full/domestic.m3u` |
| 国外频道源 | 国外 | `https://raw.githubusercontent.com/zhangoozhu-spec/iptv-collector/main/data/full/overseas.m3u` |
| 港澳台精选 | 港澳台 | `https://raw.githubusercontent.com/zhangoozhu-spec/iptv-collector/main/data/hkmo.m3u` |

可在「订阅」页删除、修改（删除后重新添加）或新增聚合源。

### 6.2 preferences 键

| 键 | 内容 |
| --- | --- |
| `subscriptions` | 订阅数组（名称、URL、地区、启用、上次刷新、频道数、错误） |
| `proxy` | 代理配置（开关、host、port、username、password） |
| `favorites` | 收藏频道快照 |
| `recent` | 最近播放频道快照（最多 12 条） |

频道列表不落盘，启动时自动刷新，避免 preferences 存储过大。收藏/最近播放使用频道快照，离线时也能展示。

---

## 7. 解析与地区规则

- 解析 `#EXTM3U` / `#EXTINF`：`tvg-id`、`tvg-name`、`tvg-logo`、`group-title`、逗号后的频道名、下一行 URL。
- 支持 `url|User-Agent=...` 形式，取 `|` 前的 URL。
- 支持相对 URL 简单解析（相对路径 / 根路径）。
- 同一频道合并：地区 + 标准化频道名（去空格、大小写、常见分隔符）作为稳定 ID；相同 ID 的 URL 去重后作为多线路。
- 非聚合订阅：频道地区直接继承订阅标签。
- 聚合订阅：按频道名 / 分组关键词推断：
  - 港澳台：香港、澳门、台湾、TVB、凤凰、翡翠、明珠、东森、中天、三立等；
  - 国外：美国、英国、日本、韩国、CNN、BBC、NHK、Discovery 等；
  - 其余默认国内。

---

## 8. 已知未验证项与风险

1. **本仓库所在环境没有 HarmonyOS SDK / hvigor / DevEco Studio，未执行真实编译和真机运行。** 所有代码按 API 12 官方接口书写，但仍需首次导入后在 DevEco Studio 中执行 Build 验证；若出现 API 小版本差异，以 IDE 编译错误为准修正。
2. **代理认证**：API 12 的 `http.HttpProxy` 不支持 username/password；`Proxy-Authorization` 头对 HTTP 代理可能有效，对 HTTPS CONNECT 隧道不保证。推荐使用免认证代理或系统级 VPN。
3. **播放代理**：AVPlayer 无 App 内代理接口，视频播放依赖系统级 VPN/代理。UI 与 README 已明确提示，不假装支持。
4. **本地转发代理未实现**：HLS 代理重写涉及 master/media playlist、key、fMP4 init、二进制分片、Range、chunked 等，风险高，当前版本不包含。
5. **明文 HTTP**：部分频道为 `http://`，API 12 默认通常允许，但不同设备/版本可能限制明文流量；错误码 5411012 / 2300997 已在 UI 中给出可读提示。
6. **防盗链 / Referer / User-Agent / DRM**：部分源需要额外请求头、Cookie、Referer 或 DRM，本工程未做逐源适配；这类频道会播放失败并显示错误。
7. **频道合并策略**：按“地区 + 标准化名称”合并，同名不同源可能被识别为同一频道的不同线路；如需严格按 `tvg-id`，可调整 `M3uParser`。
8. **收藏快照**：收藏频道保存的是点击收藏时的快照；刷新后若频道仍在当前列表，会自动替换为最新数据。
9. **模拟器差异**：XComponent Surface + AVPlayer 在模拟器与真机的解码能力、HLS 兼容性可能不同，最终以真机验证为准；播放页横竖屏切换依赖系统 Surface 重建，旋转后的画面恢复需真机确认。
10. **签名**：`signingConfigs` 为空，必须通过 DevEco Studio 配置自动签名后才能安装到设备。
11. **代理凭据存储**：代理用户名/密码按用户输入保存在应用私有 `preferences` 中，未做二次加密。生产环境如需更高安全性，应改用安全存储/加密存储，并避免在日志中输出凭据。

---

## 9. 建议的首次验证路径

1. 导入工程 → Sync → 配置自动签名 → Build。
2. 启动后确认 TopBar 出现刷新进度，LivePage 出现频道或错误提示。
3. 若默认 GitHub 源不可达：设置代理 → 测试连通 → 保存 → 订阅页全部刷新。
4. 点击频道 → 确认 XComponent 出现画面/声音 → 暂停/播放 → 切换线路 → 横屏 → 返回。
5. 收藏频道 → 收藏页确认 → 重启 App 确认收藏仍在。
6. 订阅页添加一个聚合 m3u，确认地区标签与频道数、刷新时间更新。
7. 播放页底部应始终显示「播放代理：未走 App 内代理」。

---

## 10. 说明

- 本工程仅用于技术示例，频道内容版权归原提供方所有。
- 默认订阅地址来自工程作者提供的 IPTV collector；如不可用，请在订阅页替换为自有地址。
- 不包含任何破解、绕过版权或 DRM 的能力。