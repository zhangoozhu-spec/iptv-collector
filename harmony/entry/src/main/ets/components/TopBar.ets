import { Layout, Theme } from '../common/Theme';
import { AppIcon } from './AppIcon';

@Component
export struct TopBar {
  @Prop title: string = '直播';
  @Prop subtitle: string = '';
  @Prop refreshing: boolean = false;
  onRefresh: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.CenterStart }) {
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 135,
          colors: [[Theme.TOP_START, 0.0], [Theme.TOP_END, 1.0]]
        })

      Row()
        .width(180)
        .height(180)
        .borderRadius(90)
        .backgroundColor('#3350C8')
        .opacity(0.14)
        .offset({ x: 245, y: -62 })

      Column() {
        Row() {
          Column() {
            Text('YQ')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
          }
          .width(42)
          .height(42)
          .borderRadius(14)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .linearGradient({
            angle: 135,
            colors: [[Theme.ACCENT, 0.0], [Theme.ACCENT_3, 1.0]]
          })

          Column() {
            Text('云栖直播')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(Theme.TEXT)
            Text('IPTV · 多线路直播')
              .fontSize(11)
              .fontColor(Theme.TEXT_SUB)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .margin({ left: 10 })

          Blank()

          Row() {
            if (this.refreshing) {
              LoadingProgress()
                .width(18)
                .height(18)
                .color(Theme.ACCENT_2)
            } else {
              AppIcon({ icon: $r('app.media.ic_refresh'), iconSize: 18, color: Theme.TEXT })
            }
          }
          .width(38)
          .height(38)
          .borderRadius(19)
          .justifyContent(FlexAlign.Center)
          .backgroundColor('#33FFFFFF')
          .onClick(() => {
            this.onRefresh();
          })
        }
        .width('100%')

        Row() {
          Text(this.title)
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor(Theme.TEXT)
          Blank()
          Text('API 12')
            .fontSize(10)
            .fontColor(Theme.ACCENT_2)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor('#1A33D6C4')
            .borderRadius(8)
            .border({ width: 1, color: '#3333D6C4' })
        }
        .width('100%')
        .margin({ top: 16 })

        Text(this.subtitle)
          .fontSize(12)
          .fontColor(Theme.TEXT_SUB)
          .margin({ top: 4 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .padding({
        left: 20,
        right: 20,
        top: Layout.SAFE_TOP,
        bottom: 14
      })
    }
    .width('100%')
    .height(162)
  }
}