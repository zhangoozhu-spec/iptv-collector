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
            Text('数据与播放说明')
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
          Text('Stage 模型 · ArkTS · API 20 · 纯原生无三方依赖')
            .fontSize(10)
            .fontColor(Theme.TEXT_DIM)
            .margin({ top: 4 })
          Text('订阅、代理、收藏、播放记录保存在本机 preferences')
            .fontSize(10)
            .fontColor(Theme.TEXT_DIM)
            .margin({ top: 4 })
          Text('首次启动无内置订阅，请在订阅页手动添加合法 m3u 地址')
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