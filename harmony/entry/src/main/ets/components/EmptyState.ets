import { Theme } from '../common/Theme';
import { AppIcon } from './AppIcon';

@Component
export struct EmptyState {
  @Prop title: string = '暂无内容';
  @Prop desc: string = '';
  @Prop actionText: string = '';
  icon: Resource = $r('app.media.ic_tv');
  onAction: () => void = () => {};

  build() {
    Column() {
      Column() {
        AppIcon({ icon: this.icon, iconSize: 34, color: Theme.TEXT_SUB })
      }
      .width(72)
      .height(72)
      .borderRadius(24)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(Theme.SURFACE_2)
      .border({ width: 1, color: Theme.BORDER })

      Text(this.title)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(Theme.TEXT)
        .margin({ top: 18 })

      if (this.desc.length > 0) {
        Text(this.desc)
          .fontSize(12)
          .fontColor(Theme.TEXT_SUB)
          .textAlign(TextAlign.Center)
          .margin({ top: 8, left: 28, right: 28 })
          .maxLines(3)
      }

      if (this.actionText.length > 0) {
        Text(this.actionText)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .padding({ left: 22, right: 22, top: 10, bottom: 10 })
          .backgroundColor(Theme.ACCENT)
          .borderRadius(12)
          .margin({ top: 18 })
          .onClick(() => {
            this.onAction();
          })
      }
    }
    .width('100%')
    .padding({ top: 36, bottom: 36 })
    .justifyContent(FlexAlign.Center)
  }
}