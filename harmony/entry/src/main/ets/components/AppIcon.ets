import { Theme } from '../common/Theme';

@Component
export struct AppIcon {
  icon: Resource = $r('app.media.ic_tv');
  @Prop iconSize: number = 22;
  @Prop color: string = Theme.TEXT_SUB;

  build() {
    Image(this.icon)
      .width(this.iconSize)
      .height(this.iconSize)
      .objectFit(ImageFit.Contain)
      .fillColor(this.color)
  }
}