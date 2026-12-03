import { webview } from '@kit.ArkWeb';
import { promptAction, window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Theme } from '../common/Theme';
import { AppStore } from '../model/AppStore';
import { Channel, ChannelSource, RegionUtil } from '../model/Models';
import { AppIcon } from '../components/AppIcon';
import { ProxyManager } from '../services/ProxyManager';

class WebBridge {
  onState: (state: string) => void = (state: string): void => {};

  postState(state: string): void {
    this.onState(state);
  }
}

@Component
export struct WebPlayerPage {
  @Consume('pathStack') pathStack: NavPathStack;
  @State channel: Channel = new Channel();
  @State initialSourceIndex: number = 0;
  @State sourceIndex: number = 0;
  @State phase: string = 'loading';
  @State errorText: string = '';
  @State showSources: boolean = false;
  @State proxyReady: boolean = false;
  @State showChannels: boolean = false;
  @State screenBrightness: number = 0.5;
  @State volume: number = 1.0;
  @State hudText: string = '';
  @State hudVisible: boolean = false;

  private controller: webview.WebviewController = new webview.WebviewController();
  private bridge: WebBridge = new WebBridge();
  private store: AppStore = AppStore.getInstance();
  private pageReady: boolean = false;
  private autoFail: number = 0;
  private disposed: boolean = false;
  private win: window.Window | null = null;
  private startBrightness: number = 0.5;
  private startVolume: number = 1.0;
  private hudTimer: number = -1;

  aboutToAppear(): void {
    this.disposed = false;
    if (this.channel.sources.length > 0) {
      this.sourceIndex = Math.min(Math.max(this.initialSourceIndex, 0), this.channel.sources.length - 1);
    } else {
      this.sourceIndex = 0;
    }
    this.bridge.onState = (state: string): void => {
      this.handleState(state);
    };
    ProxyManager.apply(this.store.proxy)
      .then(() => {
        this.proxyReady = true;
        if (this.pageReady && this.phase === 'loading') {
          this.startPlay();
        }
      })
      .catch((err: Error) => {
        this.proxyReady = true;
        promptAction.showToast({ message: err.message });
        if (this.pageReady && this.phase === 'loading') {
          this.startPlay();
        }
      });

    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    window.getLastWindow(context).then((win: window.Window) => {
      this.win = win;
      win.setWindowLayoutFullScreen(true).then(() => {
        win.setWindowSystemBarEnable([]);
        win.setPreferredOrientation(window.Orientation.LANDSCAPE);
      }).catch((err: BusinessError) => {
        console.info('fullscreen ignored');
      });
    }).catch((err: Error) => {
      console.error(`get window failed: ${err.message}`);
    });
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.controller.runJavaScript('window.stopPlay && window.stopPlay()').catch((err: BusinessError) => {
      console.info('stop web player ignored');
    });
    ProxyManager.clear().catch((err: Error) => {
      console.info('clear proxy ignored');
    });
    if (this.win !== null) {
      this.win.setWindowLayoutFullScreen(false).catch((err: BusinessError) => {
        console.info('restore fullscreen ignored');
      });
      this.win.setWindowSystemBarEnable(['status', 'navigation']).catch((err: BusinessError) => {
        console.info('restore system bar ignored');
      });
      this.win.setPreferredOrientation(window.Orientation.UNSPECIFIED).catch((err: BusinessError) => {
        console.info('restore orientation ignored');
      });
    }
  }

  private leave(): void {
    this.pathStack.pop();
  }

  private handleState(state: string): void {
    if (this.disposed) {
      return;
    }
    if (state === 'playing') {
      this.phase = 'playing';
      this.errorText = '';
      this.autoFail = 0;
      AppStore.getInstance().addRecent(this.channel);
      return;
    }
    if (state.indexOf('error:') === 0) {
      this.handlePlayError(state.substring(6));
    }
  }

  private handlePlayError(detail: string): void {
    const hasNext: boolean = this.sourceIndex + 1 < this.channel.sources.length;
    if (hasNext && this.autoFail < this.channel.sources.length - 1) {
      this.autoFail++;
      this.sourceIndex++;
      this.phase = 'loading';
      this.errorText = '';
      promptAction.showToast({ message: `网页播放异常，切换至线路 ${this.sourceIndex + 1}` });
      this.startPlay();
      return;
    }
    this.phase = 'error';
    this.errorText = detail.length > 0 ? detail : '网页播放失败，请切换线路';
  }

  private startPlay(): void {
    if (this.channel.sources.length === 0) {
      this.phase = 'error';
      this.errorText = '当前频道没有可播放地址';
      return;
    }
    if (this.sourceIndex < 0 || this.sourceIndex >= this.channel.sources.length) {
      this.sourceIndex = 0;
    }
    const url: string = this.channel.sources[this.sourceIndex].url;
    this.phase = 'loading';
    this.errorText = '';
    const script: string = `window.startPlay(${JSON.stringify(url)})`;
    this.controller.runJavaScript(script).catch((err: BusinessError) => {
      this.phase = 'error';
      this.errorText = `下发播放地址失败：${err.message}`;
    });
  }

  private setBrightness(value: number): void {
    const next: number = Math.max(0.1, Math.min(1, value));
    this.screenBrightness = next;
    if (this.win !== null) {
      this.win.setWindowBrightness(next).catch((err: BusinessError) => {
        console.info('set brightness ignored');
      });
    }
    this.showHud(`亮度 ${Math.round(next * 100)}%`);
  }

  private setVolume(value: number): void {
    const next: number = Math.max(0, Math.min(1, value));
    this.volume = next;
    this.controller.runJavaScript(`window.setVolume && window.setVolume(${next})`).catch((err: BusinessError) => {
      console.info('set volume ignored');
    });
    this.showHud(`音量 ${Math.round(next * 100)}%`);
  }

  private showHud(text: string): void {
    this.hudText = text;
    this.hudVisible = true;
    if (this.hudTimer >= 0) {
      clearTimeout(this.hudTimer);
    }
    this.hudTimer = setTimeout(() => {
      this.hudVisible = false;
    }, 1200);
  }

  private overlayChannels(): Channel[] {
    const store: AppStore = AppStore.getInstance();
    const favored: Channel[] = store.favorites.slice();
    const ids: Set<string> = new Set<string>();
    favored.forEach((item: Channel) => {
      ids.add(item.id);
    });
    const rest: Channel[] = store.channels.filter((item: Channel) => !ids.has(item.id));
    return favored.concat(rest);
  }

  private switchToChannel(target: Channel): void {
    if (target.id === this.channel.id) {
      this.showChannels = false;
      return;
    }
    this.controller.runJavaScript('window.stopPlay && window.stopPlay()').catch((err: BusinessError) => {
      console.info('stop web player ignored');
    });
    this.channel = target;
    this.sourceIndex = 0;
    this.autoFail = 0;
    this.showChannels = false;
    this.phase = 'loading';
    this.errorText = '';
    this.startPlay();
  }

  private retry(): void {
    this.autoFail = 0;
    this.startPlay();
  }

  private switchChannel(step: number): void {
    const list: Channel[] = AppStore.getInstance().channels;
    if (list.length <= 1) {
      promptAction.showToast({ message: '没有其他频道' });
      return;
    }
    let index: number = -1;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === this.channel.id) {
        index = i;
        break;
      }
    }
    if (index < 0) {
      index = 0;
    }
    const nextIndex: number = (index + step + list.length) % list.length;
    const target: Channel = list[nextIndex];
    if (target.id === this.channel.id) {
      return;
    }
    this.controller.runJavaScript('window.stopPlay && window.stopPlay()').catch((err: BusinessError) => {
      console.info('stop web player ignored');
    });
    this.channel = target;
    this.sourceIndex = 0;
    this.autoFail = 0;
    this.showSources = false;
    this.phase = 'loading';
    this.errorText = '';
    this.startPlay();
  }

  private switchSource(index: number): void {
    if (index < 0 || index >= this.channel.sources.length) {
      return;
    }
    this.autoFail = 0;
    this.sourceIndex = index;
    this.showSources = false;
    this.startPlay();
  }

  private currentSourceLabel(): string {
    if (this.channel.sources.length === 0) {
      return '无可用线路';
    }
    if (this.sourceIndex < 0 || this.sourceIndex >= this.channel.sources.length) {
      return '线路异常';
    }
    return this.channel.sources[this.sourceIndex].label;
  }

  private proxyLabel(): string {
    return '网页内核 · 直连';
  }

  @Builder
  topBar() {
    Row() {
      Row() {
        AppIcon({ icon: $r('app.media.ic_back'), iconSize: 20, color: '#FFFFFF' })
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .justifyContent(FlexAlign.Center)
      .backgroundColor('#4D000000')
      .onClick(() => {
        this.leave();
      })

      Column() {
        Text(this.channel.name)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row() {
          Text(RegionUtil.label(this.channel.region))
            .fontSize(9)
            .fontColor(RegionUtil.color(this.channel.region))
          Text(` · 网页内核 · ${this.sourceIndex + 1}/${this.channel.sources.length} 线路`)
            .fontSize(9)
            .fontColor('#B3FFFFFF')
        }
        .margin({ top: 3 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 10 })

      Row() {
        Row()
          .width(6)
          .height(6)
          .borderRadius(3)
          .backgroundColor('#33D6C4')
        Text('WEB')
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .margin({ left: 5 })
      }
      .padding({ left: 9, right: 9, top: 5, bottom: 5 })
      .backgroundColor('#4D000000')
      .borderRadius(8)
    }
    .width('100%')
    .height(96)
    .padding({ left: 16, right: 16, top: 28 })
    .linearGradient({
      angle: 180,
      colors: [['#D9000000', 0.0], ['#00000000', 1.0]]
    })
  }

  @Builder
  bottomBar() {
    Column() {
      Row() {
        Text(this.currentSourceLabel())
          .fontSize(11)
          .fontColor('#FFFFFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Row() {
          AppIcon({ icon: $r('app.media.ic_source'), iconSize: 16, color: '#FFFFFF' })
          Text('换线')
            .fontSize(10)
            .fontColor('#FFFFFF')
            .margin({ left: 4 })
        }
        .padding({ left: 10, right: 10, top: 7, bottom: 7 })
        .backgroundColor('#4D000000')
        .borderRadius(9)
        .onClick(() => {
          this.showSources = true;
        })

        Row() {
          AppIcon({ icon: $r('app.media.ic_back'), iconSize: 14, color: '#FFFFFF' })
          Text('原生')
            .fontSize(10)
            .fontColor('#FFFFFF')
            .margin({ left: 4 })
        }
        .padding({ left: 10, right: 10, top: 7, bottom: 7 })
        .backgroundColor('#4D000000')
        .borderRadius(9)
        .margin({ left: 8 })
        .onClick(() => {
          this.leave();
        })
      }
      .width('100%')

      Row() {
        Text('◀ 上一台')
          .fontSize(9)
          .fontColor('#FFFFFF')
          .padding({ left: 9, right: 9, top: 6, bottom: 6 })
          .backgroundColor('#4D000000')
          .borderRadius(8)
          .onClick(() => {
            this.switchChannel(-1);
          })
        Text('下一台 ▶')
          .fontSize(9)
          .fontColor('#FFFFFF')
          .padding({ left: 9, right: 9, top: 6, bottom: 6 })
          .backgroundColor('#4D000000')
          .borderRadius(8)
          .margin({ left: 8 })
          .onClick(() => {
            this.switchChannel(1);
          })
        Text(this.proxyLabel())
          .fontSize(9)
          .fontColor(this.store.proxy.enabled ? Theme.ACCENT_2 : Theme.WARN)
          .layoutWeight(1)
          .textAlign(TextAlign.End)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .margin({ top: 10 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 24, bottom: 24 })
    .linearGradient({
      angle: 180,
      colors: [['#00000000', 0.0], ['#D9000000', 1.0]]
    })
  }

  @Builder
  loadingOverlay() {
    Column() {
      LoadingProgress()
        .width(44)
        .height(44)
        .color(Theme.ACCENT_2)
      Text('正在连接线路...')
        .fontSize(12)
        .fontColor('#FFFFFF')
        .margin({ top: 10 })
    }
    .width(200)
    .height(110)
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#CC0B1222')
    .borderRadius(18)
    .border({ width: 1, color: Theme.BORDER })
  }

  @Builder
  errorOverlay() {
    Column() {
      AppIcon({ icon: $r('app.media.ic_warning'), iconSize: 30, color: Theme.DANGER })
      Text('网页播放失败')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .margin({ top: 10 })
      Text(this.errorText)
        .fontSize(10)
        .fontColor('#B3FFFFFF')
        .textAlign(TextAlign.Center)
        .maxLines(4)
        .margin({ top: 7, left: 18, right: 18 })

      Row({ space: 8 }) {
        Text('重试')
          .fontSize(11)
          .fontColor('#FFFFFF')
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .backgroundColor(Theme.ACCENT)
          .borderRadius(9)
          .onClick(() => {
            this.retry();
          })
        Text('选择线路')
          .fontSize(11)
          .fontColor(Theme.ACCENT)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .backgroundColor('#1A5B7CFA')
          .borderRadius(9)
          .onClick(() => {
            this.showSources = true;
          })
        Text('返回')
          .fontSize(11)
          .fontColor('#FFFFFF')
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .backgroundColor('#26FFFFFF')
          .borderRadius(9)
          .onClick(() => {
            this.leave();
          })
      }
      .margin({ top: 14 })
    }
    .width(300)
    .padding({ left: 12, right: 12, top: 18, bottom: 18 })
    .backgroundColor('#F20B1222')
    .borderRadius(18)
    .border({ width: 1, color: Theme.BORDER })
  }

  @Builder
  sourceOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#B3000000')
        .onClick(() => {
          this.showSources = false;
        })

      Column() {
        Row() {
          Text('选择线路')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(Theme.TEXT)
          Blank()
          Text('关闭')
            .fontSize(11)
            .fontColor(Theme.TEXT_SUB)
            .onClick(() => {
              this.showSources = false;
            })
        }
        .width('100%')

        List({ space: 8 }) {
          ForEach(this.channel.sources, (source: ChannelSource, index: number) => {
            ListItem() {
              Row() {
                Column() {
                  Text(source.label)
                    .fontSize(12)
                    .fontColor(this.sourceIndex === index ? Theme.ACCENT : Theme.TEXT)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(source.url)
                    .fontSize(9)
                    .fontColor(Theme.TEXT_DIM)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .margin({ top: 3 })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                if (this.sourceIndex === index) {
                  Text('播放中')
                    .fontSize(9)
                    .fontColor(Theme.ACCENT_2)
                } else {
                  Text(`${index + 1}`)
                    .fontSize(10)
                    .fontColor(Theme.TEXT_SUB)
                }
              }
              .width('100%')
              .padding(11)
              .backgroundColor(this.sourceIndex === index ? '#1A5B7CFA' : Theme.BG_2)
              .borderRadius(10)
              .onClick(() => {
                this.switchSource(index);
              })
            }
          }, (source: ChannelSource) => source.url)
        }
        .height(300)
        .width('100%')
        .scrollBar(BarState.Off)
        .margin({ top: 12 })
      }
      .width('88%')
      .constraintSize({ maxHeight: '76%' })
      .padding(16)
      .backgroundColor(Theme.SURFACE)
      .borderRadius(20)
      .border({ width: 1, color: Theme.BORDER })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  channelOverlay() {
    Stack({ alignContent: Alignment.Start }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#B3000000')
        .onClick(() => {
          this.showChannels = false;
        })

      Column() {
        Row() {
          Text('选择频道')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(Theme.TEXT)
          Blank()
          Text('关闭')
            .fontSize(11)
            .fontColor(Theme.TEXT_SUB)
            .onClick(() => {
              this.showChannels = false;
            })
        }
        .width('100%')

        List({ space: 6 }) {
          ForEach(this.overlayChannels(), (item: Channel) => {
            ListItem() {
              Row() {
                Column() {
                  Text(item.name)
                    .fontSize(13)
                    .fontColor(item.id === this.channel.id ? Theme.ACCENT : Theme.TEXT)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(`${RegionUtil.label(item.region)} · ${item.sources.length} 线路`)
                    .fontSize(9)
                    .fontColor(Theme.TEXT_DIM)
                    .margin({ top: 3 })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                if (item.id === this.channel.id) {
                  Text('播放中')
                    .fontSize(9)
                    .fontColor(Theme.ACCENT_2)
                }
              }
              .width('100%')
              .padding(10)
              .backgroundColor(item.id === this.channel.id ? '#1A5B7CFA' : Theme.BG_2)
              .borderRadius(10)
              .onClick(() => {
                this.switchToChannel(item);
              })
            }
          }, (item: Channel) => item.id)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .margin({ top: 10 })
      }
      .width('62%')
      .height('76%')
      .padding(14)
      .backgroundColor(Theme.SURFACE)
      .borderRadius(18)
      .border({ width: 1, color: Theme.BORDER })
      .margin({ left: 10 })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Center }) {
        Web({ src: $rawfile('player.html'), controller: this.controller })
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .mediaPlayGestureAccess(false)
          .javaScriptProxy({
            object: this.bridge,
            name: 'arkBridge',
            methodList: ['postState'],
            controller: this.controller
          })
          .onPageEnd(() => {
            this.pageReady = true;
            if (this.proxyReady && this.phase === 'loading') {
              this.startPlay();
            }
          })
          .width('100%')
          .height('100%')

        Column() {
          this.topBar()
          Stack({ alignContent: Alignment.Center }) {
            Row() {
              Column()
                .layoutWeight(1)
                .height('100%')
                .gesture(
                  GestureGroup(GestureMode.Exclusive,
                    TapGesture({ count: 1 })
                      .onAction(() => {
                        this.showChannels = true;
                      }),
                    PanGesture({ direction: PanDirection.Vertical })
                      .onActionStart(() => {
                        this.startBrightness = this.screenBrightness;
                      })
                      .onActionUpdate((event: GestureEvent) => {
                        this.setBrightness(this.startBrightness - event.offsetY / 400);
                      })
                  )
                )
              Column()
                .layoutWeight(1)
                .height('100%')
                .gesture(
                  PanGesture({ direction: PanDirection.Vertical })
                    .onActionStart(() => {
                      this.startVolume = this.volume;
                    })
                    .onActionUpdate((event: GestureEvent) => {
                      this.setVolume(this.startVolume - event.offsetY / 400);
                    })
                )
            }
            .width('100%')
            .height('100%')
          }
          .layoutWeight(1)
          .width('100%')
          this.bottomBar()
        }
        .width('100%')
        .height('100%')

        if (this.phase === 'loading') {
          this.loadingOverlay()
        }

        if (this.phase === 'error') {
          this.errorOverlay()
        }

        if (this.showSources) {
          this.sourceOverlay()
        }

        if (this.showChannels) {
          this.channelOverlay()
        }

        if (this.hudVisible) {
          Text(this.hudText)
            .fontSize(13)
            .fontColor('#FFFFFF')
            .padding({ left: 16, right: 16, top: 9, bottom: 9 })
            .backgroundColor('#CC0B1222')
            .borderRadius(10)
            .border({ width: 1, color: Theme.BORDER })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Black)
    }
    .hideTitleBar(true)
    .backgroundColor(Color.Black)
    .onBackPressed(() => {
      if (this.showChannels) {
        this.showChannels = false;
        return true;
      }
      if (this.showSources) {
        this.showSources = false;
        return true;
      }
      this.leave();
      return true;
    })
  }
}