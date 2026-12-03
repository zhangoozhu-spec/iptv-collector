import { common } from '@kit.AbilityKit';
import { Theme } from '../common/Theme';
import { AppStore } from '../model/AppStore';
import { Channel, PlayerParams } from '../model/Models';
import { BottomNav } from '../components/BottomNav';
import { TopBar } from '../components/TopBar';
import { LivePage } from '../views/LivePage';
import { SettingsPage } from '../views/SettingsPage';
import { SubscriptionsPage } from '../views/SubscriptionsPage';
import { VodPage } from '../views/VodPage';
import { PlayerPage } from './PlayerPage';
import { WebPlayerPage } from './WebPlayerPage';

@Entry
@Component
struct Index {
  @Provide('pathStack') pathStack: NavPathStack = new NavPathStack();
  @State currentTab: number = 0;
  @StorageLink('channelsVersion') @Watch('onSummaryChanged') channelsVersion: number = 0;
  @StorageLink('favoritesVersion') @Watch('onSummaryChanged') favoritesVersion: number = 0;
  @StorageLink('subscriptionsVersion') @Watch('onSummaryChanged') subscriptionsVersion: number = 0;
  @StorageLink('refreshing') refreshing: boolean = false;
  @StorageLink('refreshMessage') refreshMessage: string = '准备就绪';
  @State summaryStamp: number = 0;

  private store: AppStore = AppStore.getInstance();

  aboutToAppear(): void {
    this.bootstrap().catch((err: Error) => {
      console.error(`bootstrap failed: ${err.message}`);
    });
  }

  onSummaryChanged(): void {
    this.summaryStamp++;
  }

  private async bootstrap(): Promise<void> {
    if (!this.store.initialized) {
      const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await this.store.init(context);
    }
    if (this.store.channels.length === 0 && !this.store.refreshing) {
      await this.store.refreshAll();
    }
  }

  private async refresh(): Promise<void> {
    await this.store.refreshAll();
  }

  private openPlayer(channel: Channel, index: number): void {
    this.store.addRecent(channel);
    this.pathStack.pushPath({
      name: 'player',
      param: new PlayerParams(channel, index)
    });
  }

  private tabTitle(): string {
    if (this.currentTab === 0) {
      return '首页';
    }
    if (this.currentTab === 1) {
      return '直播';
    }
    if (this.currentTab === 2) {
      return '点播';
    }
    if (this.currentTab === 3) {
      return '订阅';
    }
    return '设置';
  }

  private tabSubtitle(): string {
    if (this.summaryStamp < 0) {
      return '';
    }
    if (this.currentTab === 0) {
      return `${this.store.channels.length} 个聚合频道 · ${this.refreshMessage}`;
    }
    if (this.currentTab === 1) {
      return `${this.store.channels.length} 个直播频道 · 按地区浏览`;
    }
    if (this.currentTab === 2) {
      return `${this.store.vodSources.length} 个点播源 · 自行导入`;
    }
    if (this.currentTab === 3) {
      return `${this.store.subscriptions.length} 个订阅源 · 手动导入`;
    }
    return '数据管理与应用信息';
  }

  @Builder
  pageMap(name: string, param: Object) {
    if (name === 'player' && param !== undefined) {
      PlayerPage({
        channel: (param as PlayerParams).channel,
        initialSourceIndex: (param as PlayerParams).sourceIndex
      })
    }
    if (name === 'webplayer' && param !== undefined) {
      WebPlayerPage({
        channel: (param as PlayerParams).channel,
        initialSourceIndex: (param as PlayerParams).sourceIndex
      })
    }
  }

  build() {
    Navigation(this.pathStack) {
      Column() {
        TopBar({
          title: this.tabTitle(),
          subtitle: this.tabSubtitle(),
          refreshing: this.refreshing,
          onRefresh: () => {
            this.refresh();
          }
        })

        Stack() {
          if (this.currentTab === 0) {
            LivePage({
              mode: 'aggregate',
              onOpenPlayer: (channel: Channel, index: number) => {
                this.openPlayer(channel, index);
              },
              onGoSubscription: () => {
                this.currentTab = 3;
              },
              onGoLive: () => {
                this.currentTab = 1;
              }
            })
          } else if (this.currentTab === 1) {
            LivePage({
              mode: 'live',
              onOpenPlayer: (channel: Channel, index: number) => {
                this.openPlayer(channel, index);
              },
              onGoSubscription: () => {
                this.currentTab = 3;
              }
            })
          } else if (this.currentTab === 2) {
            VodPage()
          } else if (this.currentTab === 3) {
            SubscriptionsPage()
          } else {
            SettingsPage()
          }
        }
        .layoutWeight(1)
        .width('100%')

        BottomNav({
          current: this.currentTab,
          onChange: (index: number) => {
            this.currentTab = index;
          }
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Theme.BG)
    }
    .navDestination(this.pageMap)
    .hideTitleBar(true)
    .mode(NavigationMode.Stack)
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
  }
}