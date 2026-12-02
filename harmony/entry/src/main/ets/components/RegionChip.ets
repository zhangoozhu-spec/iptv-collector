import { Theme } from '../common/Theme';

@Component
export struct RegionChip {
  @Prop label: string = '';
  @Prop color: string = Theme.ACCENT;
  @Prop compact: boolean = true;

  build() {
    Text(this.label)
      .fontSize(this.compact ? 10 : 12)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.color)
      .padding({
        left: this.compact ? 7 : 10,
        right: this.compact ? 7 : 10,
        top: this.compact ? 3 : 4,
        bottom: this.compact ? 3 : 4
      })
      .backgroundColor('#14FFFFFF')
      .borderRadius(6)
      .border({ width: 1, color: '#26FFFFFF' })
  }
}