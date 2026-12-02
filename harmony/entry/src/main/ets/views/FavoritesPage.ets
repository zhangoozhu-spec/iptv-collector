import { Theme } from '../common/Theme';
import { AppStore } from '../model/AppStore';
import { Channel } from '../model/Models';
import { ChannelCard } from '../components/ChannelCard';
import { EmptyState } from '../components/EmptyState';
import { AppIcon } from '../components/AppIcon';

@Component
export struct FavoritesPage {
  @StorageLink('favoritesVersion') @Watch('onFavoritesChanged') favoritesVersion: number = 0;
  @State favoriteCount: number = 0;
  onOpenPlayer: (channel: Channel, index: number) => void = () => {};
  onGoLive: () => void = () => {};

  private store: AppStore = AppStore.getInstance();

  aboutToAppear(): void {
    this.favoriteCount = this.store.favorites.length;
  }

  onFavoritesChanged(): void {
    this.favoriteCount = this.store.favorites.length;
  }

  build() {
    Column() {
      Row() {
        Column() {
          Text('我的收藏')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(Theme.TEXT)
          Text('点亮星标，常看常新')
            .fontSize(11)
            .fontColor(Theme.TEXT_SUB)
            .margin({ top: 3 })
        }
        .alignItems(HorizontalAlign.Start)
        Blank()
        Row() {
          AppIcon({ icon: $r('app.media.ic_star'), iconSize: 14, color: Theme.GOLD })
          Text(`${this.favoriteCount}`)
            .fontSize(12)
            .fontColor(Theme.GOLD)
            .margin({ left: 5 })
        }
        .padding({ left: 10, right: 12, top: 7, bottom: 7 })
        .backgroundColor('#18FFC857')
        .borderRadius(10)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 10 })

      if (this.favoriteCount === 0) {
        EmptyState({
          title: '还没有收藏',
          desc: '在直播频道卡片上点亮星标，收藏的频道会保存在本机',
          actionText: '去直播页看看',
          icon: $r('app.media.ic_star'),
          onAction: () => {
            this.onGoLive();
          }
        })
      } else {
        List({ space: 10 }) {
          ForEach(this.store.favorites, (channel: Channel) => {
            ListItem() {
              ChannelCard({
                channel: channel,
                onPlay: (item: Channel) => {
                  this.onOpenPlayer(item, 0);
                }
              })
            }
          }, (channel: Channel) => channel.id)
        }
        .listDirection(Axis.Vertical)
        .layoutWeight(1)
        .padding({ left: 16, right: 16, bottom: 10 })
        .scrollBar(BarState.Off)

        Row() {
          Text(`共 ${this.favoriteCount} 个收藏频道`)
            .fontSize(10)
            .fontColor(Theme.TEXT_DIM)
          Blank()
          Text('取消收藏请点击卡片星标')
            .fontSize(10)
            .fontColor(Theme.TEXT_DIM)
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 6 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
  }
}