import { Theme } from '../common/Theme';
import { AppIcon } from './AppIcon';

@Component
export struct SectionHeader {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  icon: Resource = $r('app.media.ic_settings');

  build() {
    Row() {
      Column() {
        AppIcon({ icon: this.icon, iconSize: 18, color: Theme.ACCENT })
      }
      .width(36)
      .height(36)
      .borderRadius(12)
      .justifyContent(FlexAlign.Center)
      .backgroundColor('#1A5B7CFA')

      Column() {
        Text(this.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.TEXT)
        Text(this.subtitle)
          .fontSize(10)
          .fontColor(Theme.TEXT_SUB)
          .margin({ top: 2 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 10 })
      Blank()
    }
    .width('100%')
  }
}