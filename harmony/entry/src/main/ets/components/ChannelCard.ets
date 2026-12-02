import { Theme } from '../common/Theme';
import { AppStore } from '../model/AppStore';
import { Channel, ChannelUtil, RegionUtil } from '../model/Models';
import { AppIcon } from './AppIcon';
import { RegionChip } from './RegionChip';

@Component
export struct ChannelCard {
  @ObjectLink channel: Channel;
  @State logoFailed: boolean = false;
  private suppressPlay: boolean = false;
  onPlay: (channel: Channel) => void = () => {};

  build() {
    Column() {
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
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(RegionUtil.color(this.channel.region))
          }
        }
        .width(48)
        .height(48)
        .borderRadius(13)
        .backgroundColor(Theme.SURFACE_3)
        .border({ width: 1, color: Theme.BORDER })

        Column() {
          Text(this.channel.name)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(Theme.TEXT)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.channel.group.length > 0 ? this.channel.group : RegionUtil.label(this.channel.region))
            .fontSize(10)
            .fontColor(Theme.TEXT_SUB)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 5 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 10 })

        Row() {
          AppIcon({
            icon: $r('app.media.ic_star'),
            iconSize: 15,
            color: this.channel.isFavorite ? Theme.GOLD : Theme.TEXT_DIM
          })
        }
        .width(28)
        .height(28)
        .borderRadius(14)
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#14FFFFFF')
        .onClick(() => {
          this.suppressPlay = true;
          AppStore.getInstance().toggleFavorite(this.channel);
        })
      }
      .width('100%')

      Row() {
        RegionChip({
          label: RegionUtil.label(this.channel.region),
          color: RegionUtil.color(this.channel.region),
          compact: true
        })
        Text(`${this.channel.sources.length} 线路`)
          .fontSize(10)
          .fontColor(Theme.TEXT_SUB)
          .margin({ left: 8 })
        Blank()
        Row() {
          AppIcon({ icon: $r('app.media.ic_play'), iconSize: 11, color: '#FFFFFF' })
        }
        .width(24)
        .height(24)
        .borderRadius(12)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(Theme.ACCENT)
      }
      .width('100%')
      .margin({ top: 9 })
    }
    .width('100%')
    .height(108)
    .padding({ left: 12, right: 10, top: 12, bottom: 10 })
    .backgroundColor(Theme.SURFACE)
    .borderRadius(16)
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