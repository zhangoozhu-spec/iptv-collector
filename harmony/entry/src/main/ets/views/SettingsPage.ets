import { promptAction } from '@kit.ArkUI';
import { Theme } from '../common/Theme';
import { AppStore } from '../model/AppStore';
import { FormatUtil, ProxySettings } from '../model/Models';
import { AppIcon } from '../components/AppIcon';
import { SectionHeader } from '../components/SectionHeader';
import { SettingInput } from '../components/SettingInput';

@Component
export struct SettingsPage {
  @StorageLink('lastRefreshTime') lastRefreshTime: number = 0;
  @StorageLink('refreshing') refreshing: boolean = false;
  @StorageLink('favoritesVersion') @Watch('onFavoritesChanged') favoritesVersion: number = 0;
  @StorageLink('recentVersion') @Watch('onRecentChanged') recentVersion: number = 0;
  @State favoriteCount: number = 0;
  @State recentCount: number = 0;
  @State proxyEnabled: boolean = false;
  @State proxyHost: string = '';
  @State proxyPort: string = '';
  @State proxyUser: string = '';
  @State proxyPass: string = '';
  @State testing: boolean = false;
  @State proxyHelpExpanded: boolean = false;

  private store: AppStore = AppStore.getInstance();

  aboutToAppear(): void {
    this.favoriteCount = this.store.favorites.length;
    this.recentCount = this.store.recent.length;
    this.proxyEnabled = this.store.proxy.enabled;
    this.proxyHost = this.store.proxy.host;
    this.proxyPort = this.store.proxy.port > 0 ? `${this.store.proxy.port}` : '';
    this.proxyUser = this.store.proxy.username;
    this.proxyPass = this.store.proxy.password;
  }

  onFavoritesChanged(): void {
    this.favoriteCount = this.store.favorites.length;
  }

  onRecentChanged(): void {
    this.recentCount = this.store.recent.length;
  }

  private currentProxy(): ProxySettings {
    const port: number = parseInt(this.proxyPort, 10);
    return new ProxySettings(
      this.proxyEnabled,
      this.proxyHost.trim(),
      isNaN(port) ? 0 : port,
      this.proxyUser.trim(),
      this.proxyPass
    );
  }

  private validateProxy(proxy: ProxySettings): boolean {
    if (proxy.enabled) {
      if (proxy.host.length === 0 || proxy.port <= 0 || proxy.port > 65535) {
        promptAction.showToast({ message: '请输入有效的代理 host 与 1-65535 端口' });
        return false;
      }
    }
    return true;
  }

  private saveProxy(): void {
    const proxy: ProxySettings = this.currentProxy();
    if (!this.validateProxy(proxy)) {
      return;
    }
    this.store.saveProxy(proxy);
    promptAction.showToast({ message: proxy.enabled ? '代理配置已保存' : '已关闭代理，订阅不使用 App 内代理' });
  }

  private async testProxy(): Promise<void> {
    if (this.testing) {
      return;
    }
    const proxy: ProxySettings = this.currentProxy();
    if (!this.validateProxy(proxy)) {
      return;
    }
    this.testing = true;
    try {
      const code: number = await this.store.probeProxy(proxy);
      promptAction.showToast({ message: `连通成功，HTTP ${code}` });
    } catch (err) {
      const message: string = err instanceof Error ? err.message : '未知错误';
      promptAction.showToast({ message: `测试失败：${message}` });
    }
    this.testing = false;
  }

  private async refreshAll(): Promise<void> {
    await this.store.refreshAll();
    promptAction.showToast({ message: this.store.refreshMessage });
  }

  build() {
    Scroll() {
      Column() {
        Row() {
          Column() {
            Text('偏好设置')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(Theme.TEXT)
            Text('代理、数据与播放能力说明')
              .fontSize(11)
              .fontColor(Theme.TEXT_SUB)
              .margin({ top: 3 })
          }
          .alignItems(HorizontalAlign.Start)
          Blank()
          Row() {
            AppIcon({ icon: $r('app.media.ic_settings'), iconSize: 16, color: Theme.TEXT_SUB })
          }
          .width(36)
          .height(36)
          .borderRadius(12)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(Theme.SURFACE)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 10 })

        Column() {
          Row() {
            Column() {
              SectionHeader({
                icon: $r('app.media.ic_settings'),
                title: 'HTTP / HTTPS 代理',
                subtitle: '仅用于订阅拉取，配置持久化在本机'
              })
            }
            .layoutWeight(1)

            Toggle({ type: ToggleType.Switch, isOn: this.proxyEnabled })
              .selectedColor(Theme.ACCENT)
              .onChange((isOn: boolean) => {
                this.proxyEnabled = isOn;
              })
          }
          .width('100%')

          Row() {
            Text(this.proxyEnabled ? '已开启 · 订阅请求走代理' : '已关闭 · 订阅不走 App 内代理')
              .fontSize(10)
              .fontColor(this.proxyEnabled ? Theme.ACCENT_2 : Theme.TEXT_DIM)
            Blank()
          }
          .width('100%')
          .margin({ top: 8 })

          SettingInput({
            label: '代理 Host',
            placeholder: '127.0.0.1',
            value: this.proxyHost,
            disabled: !this.proxyEnabled,
            isPassword: false,
            onChange: (value: string) => {
              this.proxyHost = value;
            }
          })

          SettingInput({
            label: '代理端口',
            placeholder: '7890',
            value: this.proxyPort,
            disabled: !this.proxyEnabled,
            isPassword: false,
            onChange: (value: string) => {
              this.proxyPort = value;
            }
          })

          Row() {
            Column() {
              SettingInput({
                label: '用户名（可选）',
                placeholder: '代理认证用户名',
                value: this.proxyUser,
                disabled: !this.proxyEnabled,
                isPassword: false,
                onChange: (value: string) => {
                  this.proxyUser = value;
                }
              })
            }
            .layoutWeight(1)

            Column() {
              SettingInput({
                label: '密码（可选）',
                placeholder: '代理认证密码',
                value: this.proxyPass,
                disabled: !this.proxyEnabled,
                isPassword: true,
                onChange: (value: string) => {
                  this.proxyPass = value;
                }
              })
            }
            .layoutWeight(1)
            .margin({ left: 10 })
          }
          .width('100%')

          Text('限制：@ohos.net.http 的 HttpProxy 在 API 20 仍不支持 username/password（API 22 起提供）；' +
            '网页内核代理认证取决于 ProxyConfig 对 URL 凭据的支持。')
            .fontSize(9)
            .fontColor(Theme.TEXT_DIM)
            .width('100%')
            .margin({ top: 10 })
            .lineHeight(14)

          Row() {
            Text('代理使用帮助')
              .fontSize(11)
              .fontColor(Theme.ACCENT)
            Blank()
            Text(this.proxyHelpExpanded ? '收起' : '展开')
              .fontSize(10)
              .fontColor(Theme.TEXT_SUB)
          }
          .width('100%')
          .margin({ top: 12 })
          .onClick(() => {
            this.proxyHelpExpanded = !this.proxyHelpExpanded;
          })

          if (this.proxyHelpExpanded) {
            Text('1. 手机已开启全局 VPN / TUN：所有 App 流量（含播放）自动走 VPN，App 内代理可以关闭，避免双重代理变慢。\n' +
              '2. 手机只开了系统 HTTP 代理（非全局）：部分 App 不走系统代理，此时需要在 App 内填同一代理的 host/端口。\n' +
              '3. App 内代理作用范围：订阅刷新 + 网页播放内核；原生播放内核依赖系统 VPN。\n' +
              '4. raw.githubusercontent.com 在国内可能被墙，填代理后订阅刷新更稳定。\n' +
              '5. 代理认证支持有限，优先使用免认证代理或全局 VPN。')
              .fontSize(10)
              .fontColor(Theme.TEXT_SUB)
              .lineHeight(17)
              .width('100%')
              .margin({ top: 8 })
              .padding(10)
              .backgroundColor(Theme.BG_2)
              .borderRadius(10)
          }

          Row({ space: 10 }) {
            Row() {
              if (this.testing) {
                LoadingProgress()
                  .width(14)
                  .height(14)
                  .color(Theme.ACCENT)
              } else {
                AppIcon({ icon: $r('app.media.ic_refresh'), iconSize: 13, color: Theme.ACCENT })
              }
              Text(this.testing ? '测试中' : '测试连通')
                .fontSize(12)
                .fontColor(Theme.ACCENT)
                .margin({ left: 5 })
            }
            .layoutWeight(1)
            .height(40)
            .justifyContent(FlexAlign.Center)
            .backgroundColor('#1A5B7CFA')
            .borderRadius(10)
            .onClick(() => {
              this.testProxy();
            })

            Text('保存代理')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .layoutWeight(1)
              .height(40)
              .textAlign(TextAlign.Center)
              .backgroundColor(Theme.ACCENT)
              .borderRadius(10)
              .onClick(() => {
                this.saveProxy();
              })
          }
          .width('100%')
          .margin({ top: 14 })
        }
        .width('100%')
        .padding(14)
        .backgroundColor(Theme.SURFACE)
        .borderRadius(16)
        .border({ width: 1, color: Theme.BORDER })
        .margin({ left: 16, right: 16 })

        Column() {
          SectionHeader({
            icon: $r('app.media.ic_warning'),
            title: '播放代理能力边界',
            subtitle: 'AVPlayer 不走 App 内代理，必须知悉'
          })

          Row() {
            Text('订阅拉取')
              .fontSize(11)
              .fontColor(Theme.TEXT)
            Blank()
            Text('App 内代理已支持')
              .fontSize(10)
              .fontColor(Theme.ACCENT_2)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .backgroundColor('#1A33D6C4')
              .borderRadius(6)
          }
          .width('100%')
          .margin({ top: 12 })

          Row() {
            Text('视频播放')
              .fontSize(11)
              .fontColor(Theme.TEXT)
            Blank()
            Text('依赖系统 VPN / 代理')
              .fontSize(10)
              .fontColor(Theme.WARN)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .backgroundColor('#18FFB84D')
              .borderRadius(6)
          }
          .width('100%')
          .margin({ top: 8 })

          Text('AVPlayer（API 12）公开接口只提供 url / fdSrc / MediaSource 请求头 / PlaybackStrategy，未提供代理配置。' +
            '因此视频播放无法使用本 App 的代理配置，需要系统级 VPN/代理。' +
            '本工程未实现本地 TCP 转发，理由与风险见 README。')
            .fontSize(10)
            .fontColor(Theme.TEXT_SUB)
            .width('100%')
            .margin({ top: 12 })
            .lineHeight(16)
        }
        .width('100%')
        .padding(14)
        .backgroundColor(Theme.SURFACE)
        .borderRadius(16)
        .border({ width: 1, color: '#33FFB84D' })
        .margin({ left: 16, right: 16, top: 12 })

        Column() {
          SectionHeader({
            icon: $r('app.media.ic_tv'),
            title: '数据与订阅',
            subtitle: `上次刷新 ${FormatUtil.time(this.lastRefreshTime)}`
          })

          Row() {
            Text('刷新全部订阅')
              .fontSize(12)
              .fontColor(Theme.TEXT)
            Blank()
            Text(this.refreshing ? '刷新中...' : '立即刷新')
              .fontSize(11)
              .fontColor(Theme.ACCENT)
          }
          .width('100%')
          .height(44)
          .border({ width: { bottom: 1 }, color: Theme.BORDER })
          .onClick(() => {
            this.refreshAll();
          })

          Row() {
            Text('收藏')
              .fontSize(12)
              .fontColor(Theme.TEXT)
            Blank()
            Text(`${this.favoriteCount} 个`)
              .fontSize(11)
              .fontColor(Theme.TEXT_SUB)
            Text('清除')
              .fontSize(11)
              .fontColor(Theme.DANGER)
              .margin({ left: 10 })
              .onClick(() => {
                this.store.clearFavorites();
                promptAction.showToast({ message: '收藏已清除' });
              })
          }
          .width('100%')
          .height(44)
          .border({ width: { bottom: 1 }, color: Theme.BORDER })

          Row() {
            Text('播放记录')
              .fontSize(12)
              .fontColor(Theme.TEXT)
            Blank()
            Text(`${this.recentCount} 条`)
              .fontSize(11)
              .fontColor(Theme.TEXT_SUB)
            Text('清除')
              .fontSize(11)
              .fontColor(Theme.DANGER)
              .margin({ left: 10 })
              .onClick(() => {
                this.store.clearRecent();
                promptAction.showToast({ message: '播放记录已清除' });
              })
          }
          .width('100%')
          .height(44)
        }
        .width('100%')
        .padding(14)
        .backgroundColor(Theme.SURFACE)
        .borderRadius(16)
        .border({ width: 1, color: Theme.BORDER })
        .margin({ left: 16, right: 16, top: 12 })

        Column() {
          Text('云栖直播 · HarmonyOS NEXT')
            .fontSize(11)
            .fontColor(Theme.TEXT_SUB)
          Text('Stage 模型 · ArkTS · API 12 · 纯原生无三方依赖')
            .fontSize(10)
            .fontColor(Theme.TEXT_DIM)
            .margin({ top: 4 })
          Text('订阅、代理、收藏、播放记录保存在本机 preferences')
            .fontSize(10)
            .fontColor(Theme.TEXT_DIM)
            .margin({ top: 4 })
          Text('默认订阅：国内 / 港澳台 / 国外三个 GitHub 源')
            .fontSize(9)
            .fontColor(Theme.TEXT_DIM)
            .margin({ top: 4 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .padding({ top: 20, bottom: 24 })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor(Theme.BG)
  }
}