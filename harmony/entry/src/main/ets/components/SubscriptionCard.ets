import { Theme } from '../common/Theme';
import { FormatUtil, RegionUtil, Subscription } from '../model/Models';
import { AppIcon } from './AppIcon';
import { RegionChip } from './RegionChip';

@Component
export struct SubscriptionCard {
  @ObjectLink sub: Subscription;
  onToggle: (sub: Subscription, enabled: boolean) => void = () => {};
  onRefresh: (sub: Subscription) => void = () => {};
  onDelete: (sub: Subscription) => void = () => {};

  build() {
    Column() {
      Row() {
        Column() {
          Text(this.sub.name)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(Theme.TEXT)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Row() {
            RegionChip({
              label: RegionUtil.label(this.sub.region),
              color: RegionUtil.color(this.sub.region),
              compact: true
            })
            Text(this.sub.enabled ? '已启用' : '已停用')
              .fontSize(10)
              .fontColor(this.sub.enabled ? Theme.ACCENT_2 : Theme.TEXT_DIM)
              .margin({ left: 8 })
          }
          .margin({ top: 6 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Toggle({ type: ToggleType.Switch, isOn: this.sub.enabled })
          .selectedColor(Theme.ACCENT)
          .onChange((isOn: boolean) => {
            this.onToggle(this.sub, isOn);
          })
      }
      .width('100%')

      Text(this.sub.url)
        .fontSize(10)
        .fontColor(Theme.TEXT_SUB)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .margin({ top: 9 })

      Row() {
        Text(`频道 ${this.sub.channelCount}`)
          .fontSize(10)
          .fontColor(Theme.TEXT)
        Text(`上次刷新 ${FormatUtil.time(this.sub.lastRefresh)}`)
          .fontSize(10)
          .fontColor(Theme.TEXT_DIM)
          .margin({ left: 12 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Blank()
      }
      .width('100%')
      .margin({ top: 9 })

      if (this.sub.errorMessage.length > 0) {
        Row() {
          AppIcon({ icon: $r('app.media.ic_warning'), iconSize: 13, color: Theme.DANGER })
          Text(this.sub.errorMessage)
            .fontSize(10)
            .fontColor(Theme.DANGER)
            .margin({ left: 5 })
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .padding(8)
        .backgroundColor('#18FF6B7A')
        .borderRadius(8)
        .margin({ top: 8 })
      }

      Row() {
        Row() {
          AppIcon({ icon: $r('app.media.ic_refresh'), iconSize: 13, color: Theme.ACCENT })
          Text('刷新')
            .fontSize(11)
            .fontColor(Theme.ACCENT)
            .margin({ left: 5 })
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor('#1A5B7CFA')
        .borderRadius(8)
        .onClick(() => {
          this.onRefresh(this.sub);
        })

        Row() {
          AppIcon({ icon: $r('app.media.ic_delete'), iconSize: 13, color: Theme.DANGER })
          Text('删除')
            .fontSize(11)
            .fontColor(Theme.DANGER)
            .margin({ left: 5 })
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor('#18FF6B7A')
        .borderRadius(8)
        .margin({ left: 8 })
        .onClick(() => {
          this.onDelete(this.sub);
        })

        Blank()
      }
      .width('100%')
      .margin({ top: 10 })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Theme.SURFACE)
    .borderRadius(16)
    .border({ width: 1, color: Theme.BORDER })
  }
}