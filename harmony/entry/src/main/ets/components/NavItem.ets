import { Theme } from '../common/Theme';
import { AppIcon } from './AppIcon';

@Component
export struct NavItem {
  @Prop selected: boolean = false;
  @Prop label: string = '';
  icon: Resource = $r('app.media.ic_tv');
  onTap: () => void = () => {};

  build() {
    Column() {
      Stack({ alignContent: Alignment.Center }) {
        if (this.selected) {
          Row()
            .width(42)
            .height(30)
            .borderRadius(15)
            .backgroundColor('#225B7CFA')
        }
        AppIcon({
          icon: this.icon,
          iconSize: 21,
          color: this.selected ? Theme.ACCENT : Theme.TEXT_DIM
        })
      }
      .width(42)
      .height(30)

      Text(this.label)
        .fontSize(10)
        .fontWeight(this.selected ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.selected ? Theme.TEXT : Theme.TEXT_DIM)
        .margin({ top: 2 })
    }
    .layoutWeight(1)
    .height(58)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.onTap();
    })
  }
}