import { Theme } from '../common/Theme';
import { AppStore } from '../model/AppStore';
import { Channel, ChannelCategory, ChannelUtil, RegionUtil } from '../model/Models';
import { AppIcon } from './AppIcon';

@Component
export struct ChannelRow {
  @ObjectLink channel: Channel;
  @StorageLink('favoritesVersion') favoritesVersion: number = 0;
  @State logoFailed: boolean = false;
  private suppressPlay: boolean = false;
  onPlay: (channel: Channel) => void = () => {};

  build() {
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        if (this.channel.logo.length > 0 && !this.logoFailed) {
          Image(this.channel.logo)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .onError(() => {
              this.logoFailed = true;
            })
        } else {
          Text(ChannelUtil.initial(this.channel.name))
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(RegionUtil.color(this.channel.region))
        }
      }
      .width(44)
      .height(44)
      .borderRadius(12)
      .backgroundColor(Theme.SURFACE_3)
      .border({ width: 1, color: Theme.BORDER })

      Column() {
        Text(this.channel.name)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.TEXT)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row() {
          Text(ChannelCategory.label(ChannelCategory.key(this.channel)))
            .fontSize(9)
            .fontColor(RegionUtil.color(this.channel.region))
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor('#1A5B7CFA')
            .borderRadius(5)
          Text(`${this.channel.sources.length} 线路`)
            .fontSize(9)
            .fontColor(Theme.TEXT_DIM)
            .margin({ left: 6 })
          if (this.channel.group.length > 0) {
            Text(this.channel.group)
              .fontSize(9)
              .fontColor(Theme.TEXT_DIM)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ left: 6 })
              .layoutWeight(1)
          }
        }
        .width('100%')
        .margin({ top: 4 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 10 })

      Text(this.channel.isFavorite ? '★' : '☆')
        .fontSize(16)
        .fontColor(this.channel.isFavorite ? '#FFB84D' : Theme.TEXT_DIM)
        .padding({ left: 6, right: 6 })
        .onClick(() => {
          this.suppressPlay = true;
          AppStore.getInstance().toggleFavorite(this.channel);
        })

      Row() {
        AppIcon({ icon: $r('app.media.ic_play'), iconSize: 12, color: '#FFFFFF' })
      }
      .width(28)
      .height(28)
      .borderRadius(14)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(Theme.ACCENT)
    }
    .width('100%')
    .height(64)
    .padding({ left: 12, right: 10, top: 8, bottom: 8 })
    .backgroundColor(Theme.SURFACE)
    .borderRadius(12)
    .border({ width: 1, color: Theme.BORDER })
    .onClick(() => {
      if (this.suppressPlay) {
        this.suppressPlay = false;
        return;
      }
      this.onPlay(this.channel);
    })
  }
}