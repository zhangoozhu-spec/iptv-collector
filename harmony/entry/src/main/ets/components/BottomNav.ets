import { Theme } from '../common/Theme';
import { NavItem } from './NavItem';

@Component
export struct BottomNav {
  @Prop current: number = 0;
  onChange: (index: number) => void = () => {};

  build() {
    Row() {
      NavItem({
        selected: this.current === 0,
        label: '直播',
        icon: $r('app.media.ic_live'),
        onTap: () => {
          this.onChange(0);
        }
      })
      NavItem({
        selected: this.current === 1,
        label: '收藏',
        icon: $r('app.media.ic_star'),
        onTap: () => {
          this.onChange(1);
        }
      })
      NavItem({
        selected: this.current === 2,
        label: '订阅',
        icon: $r('app.media.ic_subscription'),
        onTap: () => {
          this.onChange(2);
        }
      })
      NavItem({
        selected: this.current === 3,
        label: '设置',
        icon: $r('app.media.ic_settings'),
        onTap: () => {
          this.onChange(3);
        }
      })
    }
    .width('100%')
    .height(66)
    .padding({ left: 8, right: 8, bottom: 6 })
    .backgroundColor('#0C1322')
    .border({ width: { top: 1 }, color: Theme.BORDER })
  }
}