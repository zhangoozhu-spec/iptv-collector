import { Theme } from '../common/Theme';
import { AppStore } from '../model/AppStore';
import { ChannelDataSource } from '../model/ChannelDataSource';
import { CATEGORY_FILTERS, CategoryOption, Channel, ChannelCategory, ChannelUtil, RegionUtil } from '../model/Models';
import { AppIcon } from '../components/AppIcon';
import { ChannelRow } from '../components/ChannelRow';
import { EmptyState } from '../components/EmptyState';


@Component
export struct LivePage {
  @StorageLink('channelsVersion') @Watch('onChannelsVersionChanged') channelsVersion: number = 0;
  @StorageLink('recentVersion') recentVersion: number = 0;
  @StorageLink('refreshing') refreshing: boolean = false;
  @StorageLink('refreshMessage') refreshMessage: string = '';
  @StorageLink('lastError') lastError: string = '';
  @State keyword: string = '';
  @State activeCategory: string = 'all';
  @State filteredCount: number = 0;
  onOpenPlayer: (channel: Channel, index: number) => void = () => {};
  onGoSubscription: () => void = () => {};
  onGoLive: () => void = () => {};
  mode: string = 'live';

  private store: AppStore = AppStore.getInstance();
  private dataSource: ChannelDataSource = new ChannelDataSource();

  aboutToAppear(): void {
    if (this.mode === 'aggregate') {
      this.activeCategory = 'all';
    }
    this.reload();
  }

  onChannelsVersionChanged(): void {
    this.reload();
  }

  private reload(): void {
    const keyword: string = this.keyword.trim().toLowerCase();
    const list: Channel[] = this.store.channels.filter((channel: Channel) => {
      const categoryMatched: boolean = this.activeCategory === 'all' ||
        ChannelCategory.key(channel) === this.activeCategory;
      const keywordMatched: boolean = keyword.length === 0 ||
        channel.name.toLowerCase().indexOf(keyword) >= 0 ||
        channel.group.toLowerCase().indexOf(keyword) >= 0;
      return categoryMatched && keywordMatched;
    });
    this.dataSource.setData(list);
    this.filteredCount = list.length;
  }

  private async refresh(): Promise<void> {
    try {
      await this.store.refreshAll();
    } catch (err) {
      this.lastError = '刷新失败';
    }
  }

  private emptyTitle(): string {
    if (this.keyword.length > 0) {
      return '没有匹配的频道';
    }
    if (this.store.subscriptions.length === 0) {
      return '还没有订阅源';
    }
    return '暂无频道数据';
  }

  private emptyDesc(): string {
    if (this.keyword.length > 0) {
      return '换个关键词，或清空搜索后重试';
    }
    if (this.lastError.length > 0) {
      return this.lastError;
    }
    return '请先在订阅页添加合法的 m3u / m3u8 订阅地址';
  }

  private emptyAction(): string {
    if (this.keyword.length > 0) {
      return '清空搜索';
    }
    if (this.store.subscriptions.length === 0) {
      return '去添加订阅';
    }
    return '重新刷新';
  }

  private onEmptyAction(): void {
    if (this.keyword.length > 0) {
      this.keyword = '';
      this.reload();
      return;
    }
    if (this.store.subscriptions.length === 0) {
      this.onGoSubscription();
      return;
    }
    this.refresh();
  }

  @Builder
  categoryFilters() {
    Row() {
      Scroll() {
        Row({ space: 8 }) {
          ForEach(CATEGORY_FILTERS, (option: CategoryOption) => {
            Text(option.label)
              .fontSize(12)
              .fontWeight(this.activeCategory === option.key ? FontWeight.Medium : FontWeight.Regular)
              .fontColor(this.activeCategory === option.key ? '#FFFFFF' : Theme.TEXT_SUB)
              .padding({ left: 14, right: 14, top: 7, bottom: 7 })
              .backgroundColor(this.activeCategory === option.key ? Theme.ACCENT : Theme.SURFACE)
              .borderRadius(18)
              .border({
                width: 1,
                color: this.activeCategory === option.key ? Theme.ACCENT : Theme.BORDER
              })
              .onClick(() => {
                this.activeCategory = option.key;
                this.reload();
              })
          }, (option: CategoryOption) => option.key)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .layoutWeight(1)

      if (this.mode === 'aggregate') {
        Row() {
          AppIcon({ icon: $r('app.media.ic_live'), iconSize: 14, color: '#FFFFFF' })
          Text('直播')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .margin({ left: 5 })
        }
        .padding({ left: 14, right: 14, top: 8, bottom: 8 })
        .backgroundColor(Theme.ACCENT)
        .borderRadius(18)
        .margin({ left: 8 })
        .onClick(() => {
          this.onGoLive();
        })
      }
    }
    .width('100%')
  }

  @Builder
  recentStrip() {
    if (this.store.recent.length > 0) {
      Column() {
        Row() {
          Text('最近播放')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(Theme.TEXT)
          Text(`${this.store.recent.length}`)
            .fontSize(10)
            .fontColor(Theme.TEXT_DIM)
            .margin({ left: 6 })
          Blank()
        }
        .width('100%')

        List({ space: 10 }) {
          ForEach(this.store.recent, (item: Channel) => {
            ListItem() {
              Row() {
                Column() {
                  Text(ChannelUtil.initial(item.name))
                    .fontSize(11)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(RegionUtil.color(item.region))
                }
                .width(32)
                .height(32)
                .borderRadius(10)
                .justifyContent(FlexAlign.Center)
                .backgroundColor(Theme.SURFACE_3)

                Column() {
                  Text(item.name)
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Theme.TEXT)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(RegionUtil.label(item.region))
                    .fontSize(9)
                    .fontColor(Theme.TEXT_SUB)
                    .margin({ top: 2 })
                }
                .alignItems(HorizontalAlign.Start)
                .margin({ left: 8 })
              }
              .width(164)
              .height(54)
              .padding({ left: 10, right: 10 })
              .borderRadius(12)
              .backgroundColor(Theme.SURFACE)
              .border({ width: 1, color: Theme.BORDER })
              .onClick(() => {
                this.onOpenPlayer(item, 0);
              })
            }
          }, (item: Channel) => item.id)
        }
        .listDirection(Axis.Horizontal)
        .height(58)
        .width('100%')
        .scrollBar(BarState.Off)
        .margin({ top: 8 })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .margin({ top: 2, bottom: 8 })
    }
  }

  build() {
    Column() {
      Column() {
        Row() {
          AppIcon({ icon: $r('app.media.ic_search'), iconSize: 17, color: Theme.TEXT_SUB })
          TextInput({ placeholder: '搜索频道或分组', text: this.keyword })
            .layoutWeight(1)
            .height(40)
            .fontSize(13)
            .fontColor(Theme.TEXT)
            .placeholderColor(Theme.TEXT_DIM)
            .caretColor(Theme.ACCENT)
            .backgroundColor(Color.Transparent)
            .padding({ left: 6, right: 6 })
            .onChange((value: string) => {
              this.keyword = value;
              this.reload();
            })
          if (this.keyword.length > 0) {
            Text('×')
              .fontSize(18)
              .fontColor(Theme.TEXT_SUB)
              .padding({ left: 6, right: 8 })
              .onClick(() => {
                this.keyword = '';
                this.reload();
              })
          }
        }
        .width('100%')
        .height(44)
        .padding({ left: 12, right: 6 })
        .backgroundColor(Theme.SURFACE)
        .borderRadius(12)
        .border({ width: 1, color: Theme.BORDER })

        this.categoryFilters()
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 8 })

      this.recentStrip()

      if (this.refreshing) {
        Row() {
          LoadingProgress()
            .width(15)
            .height(15)
            .color(Theme.ACCENT_2)
          Text(this.refreshMessage)
            .fontSize(11)
            .fontColor(Theme.ACCENT_2)
            .margin({ left: 7 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 2 })
      }

      if (this.lastError.length > 0 && !this.refreshing) {
        Row() {
          AppIcon({ icon: $r('app.media.ic_warning'), iconSize: 14, color: Theme.WARN })
          Text(this.lastError)
            .fontSize(10)
            .fontColor(Theme.WARN)
            .margin({ left: 6 })
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .padding(10)
        .backgroundColor('#18FFB84D')
        .borderRadius(10)
        .margin({ left: 16, right: 16, top: 4, bottom: 4 })
      }

      Row() {
        Text(this.mode === 'aggregate' ? '聚合频道' : '直播频道')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.TEXT)
        Text(`${this.filteredCount}`)
          .fontSize(11)
          .fontColor(Theme.TEXT_SUB)
          .margin({ left: 6 })
        Blank()
        Row() {
          AppIcon({ icon: $r('app.media.ic_refresh'), iconSize: 13, color: Theme.ACCENT })
          Text('刷新')
            .fontSize(11)
            .fontColor(Theme.ACCENT)
            .margin({ left: 4 })
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor('#1A5B7CFA')
        .borderRadius(8)
        .onClick(() => {
          this.refresh();
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 6 })

      if (this.filteredCount === 0 && !this.refreshing) {
        EmptyState({
          title: this.emptyTitle(),
          desc: this.emptyDesc(),
          actionText: this.emptyAction(),
          icon: $r('app.media.ic_tv'),
          onAction: () => {
            this.onEmptyAction();
          }
        })
      } else {
        List({ space: 8 }) {
          LazyForEach(this.dataSource, (item: Channel) => {
            ListItem() {
              ChannelRow({
                channel: item,
                onPlay: (channel: Channel) => {
                  this.onOpenPlayer(channel, 0);
                }
              })
            }
          }, (item: Channel) => item.id)
        }
        .cachedCount(10)
        .layoutWeight(1)
        .padding({ left: 16, right: 16, bottom: 8 })
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
  }
}