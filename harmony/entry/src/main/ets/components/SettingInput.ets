import { Theme } from '../common/Theme';

@Component
export struct SettingInput {
  @Prop label: string = '';
  @Prop placeholder: string = '';
  @Prop value: string = '';
  @Prop disabled: boolean = false;
  @Prop isPassword: boolean = false;
  onChange: (value: string) => void = () => {};

  build() {
    Column() {
      Text(this.label)
        .fontSize(10)
        .fontColor(Theme.TEXT_SUB)
        .width('100%')
        .margin({ top: 12, bottom: 5 })

      TextInput({ placeholder: this.placeholder, text: this.value })
        .width('100%')
        .height(42)
        .fontSize(12)
        .fontColor(Theme.TEXT)
        .placeholderColor(Theme.TEXT_DIM)
        .backgroundColor(Theme.BG_2)
        .borderRadius(10)
        .border({ width: 1, color: Theme.BORDER })
        .enabled(!this.disabled)
        .type(this.isPassword ? InputType.Password : InputType.Normal)
        .showPasswordIcon(this.isPassword)
        .onChange((text: string) => {
          this.onChange(text);
        })
    }
    .width('100%')
  }
}