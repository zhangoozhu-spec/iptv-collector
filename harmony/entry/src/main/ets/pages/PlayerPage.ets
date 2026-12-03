import { common } from '@kit.AbilityKit';
import { promptAction, window } from '@kit.ArkUI';
import { media } from '@kit.MediaKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Theme } from '../common/Theme';
import { AppStore } from '../model/AppStore';
import { Channel, ChannelSource, PlayerParams, RegionUtil } from '../model/Models';
import { AppIcon } from '../components/AppIcon';


@Component
export struct PlayerPage {
  @Consume('pathStack') pathStack: NavPathStack;
  @State channel: Channel = new Channel();
  @State initialSourceIndex: number = 0;
  @State sourceIndex: number = 0;
  @State phase: string = 'loading';
  @State errorText: string = '';
  @State showSources: boolean = false;
  @State isLandscape: boolean = false;
  @State muted: boolean = false;
  @State showChannels: boolean = false;
  @State screenBrightness: number = 0.5;
  @State volume: number = 1.0;
  @State hudText: string = '';
  @State hudVisible: boolean = false;

  private player: media.AVPlayer | null = null;
  private startBrightness: number = 0.5;
  private startVolume: number = 1.0;
  private hudTimer: number = -1;
  private xController: XComponentController = new XComponentController();
  private surfaceId: string = '';
  private autoFailCount: number = 0;
  private switching: boolean = false;
  private disposed: boolean = false;
  private win: window.Window | null = null;

  aboutToAppear(): void {
    this.disposed = false;
    if (this.channel.sources.length > 0) {
      this.sourceIndex = Math.min(Math.max(this.initialSourceIndex, 0), this.channel.sources.length - 1);
    } else {
      this.sourceIndex = 0;
    }
    this.enterFullscreen().catch((err: Error) => {
      console.error(`enterFullscreen failed: ${err.message}`);
    });
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.releasePlayer().catch((err: Error) => {
      console.error(`release player failed: ${err.message}`);
    });
    this.restoreWindow().catch((err: Error) => {
      console.error(`restore window failed: ${err.message}`);
    });
  }

  private leave(): void {
    this.pathStack.pop();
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
    this.muted = next === 0;
    if (this.player !== null) {
      this.player.setVolume(next);
    }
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
    this.channel = target;
    this.sourceIndex = 0;
    this.autoFailCount = 0;
    this.switching = false;
    this.showChannels = false;
    this.playCurrent();
  }

  private async enterFullscreen(): Promise<void> {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const win: window.Window = await window.getLastWindow(context);
    this.win = win;
    if (this.disposed) {
      await this.restoreWindow();
      return;
    }
    await win.setWindowLayoutFullScreen(true);
    if (this.disposed) {
      await this.restoreWindow();
      return;
    }
    await win.setWindowSystemBarEnable([]);
    await win.setPreferredOrientation(window.Orientation.LANDSCAPE);
    if (this.disposed) {
      await this.restoreWindow();
    }
  }

  private async restoreWindow(): Promise<void> {
    if (this.win === null) {
      return;
    }
    await this.win.setWindowLayoutFullScreen(false);
    await this.win.setWindowSystemBarEnable(['status', 'navigation']);
    await this.win.setPreferredOrientation(window.Orientation.UNSPECIFIED);
  }

  private async toggleOrientation(): Promise<void> {
    if (this.win === null) {
      return;
    }
    const target: window.Orientation = this.isLandscape ? window.Orientation.PORTRAIT : window.Orientation.LANDSCAPE;
    await this.win.setPreferredOrientation(target);
    this.isLandscape = !this.isLandscape;
  }

  private async playCurrent(): Promise<void> {
    await this.releasePlayer();
    if (this.disposed) {
      return;
    }
    this.phase = 'loading';
    this.errorText = '';
    this.muted = false;

    if (this.channel.sources.length === 0) {
      this.fail('当前频道没有可播放地址');
      return;
    }
    if (this.sourceIndex < 0 || this.sourceIndex >= this.channel.sources.length) {
      this.sourceIndex = 0;
    }
    if (this.surfaceId.length === 0) {
      return;
    }

    const source: ChannelSource = this.channel.sources[this.sourceIndex];
    try {
      const player: media.AVPlayer = await media.createAVPlayer();
      if (this.disposed) {
        await player.release();
        return;
      }
      this.player = player;
      player.on('error', (err: BusinessError) => {
        if (this.player !== player || this.disposed) {
          return;
        }
        this.handlePlayError(err);
      });
      player.on('stateChange', (state: string) => {
        if (this.player !== player || this.disposed) {
          return;
        }
        this.handleStateChange(state);
      });
      player.url = source.url;
    } catch (err) {
      this.fail(this.describeError(err as Object));
    }
  }

  private handleStateChange(state: string): void {
    if (state === 'initialized') {
      const player: media.AVPlayer | null = this.player;
      if (player !== null && this.surfaceId.length > 0) {
        player.surfaceId = this.surfaceId;
        player.prepare().catch((err: BusinessError) => {
          this.fail(this.describeError(err));
        });
      }
    } else if (state === 'prepared') {
      const player: media.AVPlayer | null = this.player;
      if (player !== null) {
        player.play().catch((err: BusinessError) => {
          this.fail(this.describeError(err));
        });
      }
    } else if (state === 'playing') {
      this.phase = 'playing';
      this.errorText = '';
      this.autoFailCount = 0;
      AppStore.getInstance().addRecent(this.channel);
    } else if (state === 'paused') {
      this.phase = 'paused';
    } else if (state === 'completed') {
      this.phase = 'paused';
    } else if (state === 'error') {
      if (this.phase !== 'error') {
        this.phase = 'error';
        if (this.errorText.length === 0) {
          this.errorText = '播放器进入错误状态，请重试或切换线路';
        }
      }
    }
  }

  private handlePlayError(error: BusinessError): void {
    const message: string = this.describeError(error);
    if (this.switching) {
      return;
    }
    const hasNext: boolean = this.sourceIndex + 1 < this.channel.sources.length;
    const canAutoSwitch: boolean = this.autoFailCount < this.channel.sources.length;
    if (hasNext && canAutoSwitch) {
      this.switching = true;
      this.autoFailCount++;
      this.errorText = message;
      this.phase = 'loading';
      const nextIndex: number = this.sourceIndex + 1;
      promptAction.showToast({ message: `线路异常，自动切换至线路 ${nextIndex + 1}` });
      this.switchSource(nextIndex, true)
        .then(() => {
          this.switching = false;
        })
        .catch((err: Error) => {
          this.switching = false;
          this.fail(err.message);
        });
      return;
    }
    this.phase = 'error';
    this.errorText = message;
  }

  private describeError(err: Object): string {
    const be: BusinessError = err as BusinessError;
    if (typeof be.code === 'number') {
      switch (be.code) {
        case 201:
          return '缺少网络权限';
        case 5400102:
          return '当前播放状态不允许该操作';
        case 5400103:
          return '网络或数据流 I/O 异常，请切换线路';
        case 5400104:
          return '播放超时，请检查网络';
        case 5400106:
          return '不支持的媒体格式';
        case 5411001:
          return '无法找到播放主机';
        case 5411002:
          return '连接播放地址超时';
        case 5411003:
          return '网络异常，播放中断';
        case 5411004:
          return '网络不可用';
        case 5411005:
          return '没有网络访问权限';
        case 5411006:
          return '播放请求被拒绝';
        case 5411007:
          return '播放资源不存在';
        case 5411009:
          return 'SSL 连接失败';
        case 5411010:
          return 'SSL 证书不受信任';
        case 5411012:
          return '系统禁止明文 HTTP 播放';
        default:
          break;
      }
      const error: Error = err as Error;
      const detail: string = error.message !== undefined ? error.message : '';
      return `播放失败（${be.code}）${detail.length > 0 ? `：${detail}` : ''}`;
    }
    const error: Error = err as Error;
    if (error.message !== undefined && error.message.length > 0) {
      return error.message;
    }
    return '未知播放错误';
  }

  private fail(message: string): void {
    this.phase = 'error';
    this.errorText = message;
  }

  private async releasePlayer(): Promise<void> {
    const player: media.AVPlayer | null = this.player;
    this.player = null;
    if (player !== null) {
      try {
        await player.release();
      } catch (err) {
        console.info('release player ignored');
      }
    }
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
    this.channel = target;
    this.sourceIndex = 0;
    this.autoFailCount = 0;
    this.switching = false;
    this.showSources = false;
    this.playCurrent();
  }

  private async switchSource(index: number, auto: boolean): Promise<void> {
    if (index < 0 || index >= this.channel.sources.length) {
      return;
    }
    if (!auto) {
      this.autoFailCount = 0;
    }
    this.sourceIndex = index;
    this.showSources = false;
    await this.playCurrent();
  }

  private retry(): void {
    this.autoFailCount = 0;
    this.switching = false;
    this.playCurrent().catch((err: Error) => {
      this.fail(err.message);
    });
  }

  private togglePlay(): void {
    if (this.phase === 'loading') {
      return;
    }
    const player: media.AVPlayer | null = this.player;
    if (player === null) {
      this.retry();
      return;
    }
    if (this.phase === 'playing') {
      player.pause().catch((err: BusinessError) => {
        promptAction.showToast({ message: this.describeError(err) });
      });
    } else if (this.phase === 'paused' || this.phase === 'completed') {
      player.play().catch((err: BusinessError) => {
        promptAction.showToast({ message: this.describeError(err) });
      });
    } else if (this.phase === 'error') {
      this.retry();
    }
  }

  private toggleMute(): void {
    const player: media.AVPlayer | null = this.player;
    if (player === null) {
      return;
    }
    if (this.phase !== 'playing' && this.phase !== 'paused' && this.phase !== 'completed') {
      return;
    }
    const target: boolean = !this.muted;
    player.setMediaMuted(media.MediaType.MEDIA_TYPE_AUD, target)
      .then(() => {
        this.muted = target;
      })
      .catch((err: BusinessError) => {
        promptAction.showToast({ message: this.describeError(err) });
      });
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
          Text(` · ${this.sourceIndex + 1}/${this.channel.sources.length} 线路`)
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
          .backgroundColor('#FF5E6C')
        Text('LIVE')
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
        Row() {
          AppIcon({
            icon: this.phase === 'playing' ? $r('app.media.ic_pause') : $r('app.media.ic_play'),
            iconSize: 18,
            color: '#FFFFFF'
          })
        }
        .width(44)
        .height(44)
        .borderRadius(22)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(Theme.ACCENT)
        .onClick(() => {
          this.togglePlay();
        })

        Row() {
          AppIcon({
            icon: $r('app.media.ic_volume'),
            iconSize: 18,
            color: this.muted ? Theme.TEXT_DIM : '#FFFFFF'
          })
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#4D000000')
        .margin({ left: 10 })
        .onClick(() => {
          this.toggleMute();
        })

        Column() {
          Text(this.currentSourceLabel())
            .fontSize(11)
            .fontColor('#FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text('点击切换线路')
            .fontSize(9)
            .fontColor('#99FFFFFF')
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 12 })
        .onClick(() => {
          this.showSources = true;
        })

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
          AppIcon({ icon: $r('app.media.ic_fullscreen'), iconSize: 16, color: '#FFFFFF' })
          Text(this.isLandscape ? '竖屏' : '横屏')
            .fontSize(10)
            .fontColor('#FFFFFF')
            .margin({ left: 4 })
        }
        .padding({ left: 10, right: 10, top: 7, bottom: 7 })
        .backgroundColor('#4D000000')
        .borderRadius(9)
        .margin({ left: 8 })
        .onClick(() => {
          this.toggleOrientation().catch((err: Error) => {
            promptAction.showToast({ message: `旋转失败：${err.message}` });
          });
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
        Blank()
        Text('网页播放')
          .fontSize(9)
          .fontColor(Theme.ACCENT_2)
          .padding({ left: 9, right: 9, top: 6, bottom: 6 })
          .backgroundColor('#1A33D6C4')
          .borderRadius(8)
          .onClick(() => {
            this.pathStack.pushPath({
              name: 'webplayer',
              param: new PlayerParams(this.channel, this.sourceIndex)
            });
          })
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
      Text(this.currentSourceLabel())
        .fontSize(9)
        .fontColor('#99FFFFFF')
        .margin({ top: 4 })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width(220)
    .height(126)
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#CC0B1222')
    .borderRadius(18)
    .border({ width: 1, color: Theme.BORDER })
  }

  @Builder
  errorOverlay() {
    Column() {
      AppIcon({ icon: $r('app.media.ic_warning'), iconSize: 30, color: Theme.DANGER })
      Text('播放失败')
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
        Column() {
          Text('选择线路')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(Theme.TEXT)
          Text(this.channel.name)
            .fontSize(10)
            .fontColor(Theme.TEXT_SUB)
            .margin({ top: 3 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text('关闭')
          .fontSize(11)
          .fontColor(Theme.TEXT_SUB)
          .padding({ left: 8, right: 4 })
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
                  .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                  .backgroundColor('#1A33D6C4')
                  .borderRadius(6)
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
            .border({
              width: 1,
              color: this.sourceIndex === index ? '#665B7CFA' : Theme.BORDER
            })
            .onClick(() => {
              this.switchSource(index, false).catch((err: Error) => {
                this.fail(err.message);
              });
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
        XComponent({
          id: 'iptv_surface',
          type: XComponentType.SURFACE,
          controller: this.xController
        })
          .width('100%')
          .height('100%')
          .onLoad(() => {
            this.surfaceId = this.xController.getXComponentSurfaceId();
            if (this.disposed) {
              return;
            }
            this.playCurrent().catch((err: Error) => {
              this.fail(err.message);
            });
          })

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