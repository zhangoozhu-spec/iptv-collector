import { Theme } from '../common/Theme';
import { AppStore } from '../model/AppStore';
import { VodSource } from '../model/Models';

@Component
export struct VodPage {
  @StorageLink('vodVersion') vodVersion: number = 0;
  @State showForm: boolean = false;
  @State formName: string = '';
  @State formUrl: string = '';
  @State formType: string = 'tvbox';
  @State errorText: string = '';

  private store: AppStore = AppStore.getInstance();

  private submit(): void {
    const name: string = this.formName.trim();
    const url: string = this.formUrl.trim();
    if (name.length === 0 || url.length === 0) {
      this.errorText = '请填写名称和地址';
      return;
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      this.errorText = '地址需以 http:// 或 https:// 开头';
      return;
    }
    this.store.addVodSource(name, url, this.formType);
    this.formName = '';
    this.formUrl = '';
    this.errorText = '';
    this.showForm = false;
  }

  @Builder
  formPanel() {
    Column({ space: 10 }) {
      TextInput({ placeholder: '源名称', text: this.formName })
        .height(40)
        .fontSize(13)
        .fontColor(Theme.TEXT)
        .backgroundColor(Theme.BG_2)
        .borderRadius(10)
        .onChange((value: string) => {
          this.formName = value;
        })
      TextInput({ placeholder: '接口地址（http/https）', text: this.formUrl })
        .height(40)
        .fontSize(13)
        .fontColor(Theme.TEXT)
        .backgroundColor(Theme.BG_2)
        .borderRadius(10)
        .onChange((value: string) => {
          this.formUrl = value;
        })
      Row({ space: 8 }) {
        Text('TVBox JSON')
          .fontSize(11)
          .fontColor(this.formType === 'tvbox' ? '#FFFFFF' : Theme.TEXT_SUB)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(this.formType === 'tvbox' ? Theme.ACCENT : Theme.BG_2)
          .borderRadius(8)
          .onClick(() => {
            this.formType = 'tvbox';
          })
        Text('M3U 点播')
          .fontSize(11)
          .fontColor(this.formType === 'm3u' ? '#FFFFFF' : Theme.TEXT_SUB)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(this.formType === 'm3u' ? Theme.ACCENT : Theme.BG_2)
          .borderRadius(8)
          .onClick(() => {
            this.formType = 'm3u';
          })
      }
      .width('100%')

      if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(10)
          .fontColor(Theme.DANGER)
          .width('100%')
      }

      Row({ space: 10 }) {
        Text('取消')
          .fontSize(12)
          .fontColor(Theme.TEXT_SUB)
          .layoutWeight(1)
          .height(38)
          .textAlign(TextAlign.Center)
          .backgroundColor(Theme.BG_2)
          .borderRadius(10)
          .onClick(() => {
            this.showForm = false;
            this.errorText = '';
          })
        Text('保存')
          .fontSize(12)
          .fontColor('#FFFFFF')
          .layoutWeight(1)
          .height(38)
          .textAlign(TextAlign.Center)
          .backgroundColor(Theme.ACCENT)
          .borderRadius(10)
          .onClick(() => {
            this.submit();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Theme.SURFACE)
    .borderRadius(14)
    .border({ width: 1, color: Theme.BORDER })
    .margin({ top: 10 })
  }

  @Builder
  emptyPanel() {
    Column() {
      Text('还没有点播源')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(Theme.TEXT)
      Text('应用不提供、不内置任何影视内容。请导入你自己拥有合法使用权的点播接口（TVBox JSON 或 M3U）。')
        .fontSize(11)
        .fontColor(Theme.TEXT_SUB)
        .textAlign(TextAlign.Center)
        .margin({ top: 8, left: 20, right: 20 })
        .lineHeight(18)
      Text('导入点播源')
        .fontSize(12)
        .fontColor('#FFFFFF')
        .padding({ left: 18, right: 18, top: 9, bottom: 9 })
        .backgroundColor(Theme.ACCENT)
        .borderRadius(10)
        .margin({ top: 16 })
        .onClick(() => {
          this.showForm = true;
        })
    }
    .width('100%')
    .padding({ top: 60, bottom: 40 })
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Column() {
      Row() {
        Column() {
          Text('点播源')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(Theme.TEXT)
          Text('仅管理你有权使用的合法接口')
            .fontSize(10)
            .fontColor(Theme.TEXT_SUB)
            .margin({ top: 3 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text(this.showForm ? '收起' : '+ 导入')
          .fontSize(11)
          .fontColor(Theme.ACCENT)
          .padding({ left: 12, right: 12, top: 7, bottom: 7 })
          .backgroundColor('#1A5B7CFA')
          .borderRadius(9)
          .onClick(() => {
            this.showForm = !this.showForm;
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 4 })

      if (this.showForm) {
        Column() {
          this.formPanel()
        }
        .padding({ left: 16, right: 16 })
      }

      if (this.store.vodSources.length === 0) {
        this.emptyPanel()
      } else {
        List({ space: 8 }) {
          ForEach(this.store.vodSources, (item: VodSource) => {
            ListItem() {
              Column() {
                Row() {
                  Text(item.name)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Theme.TEXT)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                  Text(item.type === 'tvbox' ? 'TVBox' : 'M3U')
                    .fontSize(9)
                    .fontColor(Theme.ACCENT)
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .backgroundColor('#1A5B7CFA')
                    .borderRadius(5)
                }
                .width('100%')

                Text(item.url)
                  .fontSize(9)
                  .fontColor(Theme.TEXT_DIM)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .margin({ top: 4 })

                Row() {
                  Toggle({ type: ToggleType.Switch, isOn: item.enabled })
                    .selectedColor(Theme.ACCENT)
                    .onChange((isOn: boolean) => {
                      this.store.toggleVodSource(item.id);
                    })
                  Blank()
                  Text('删除')
                    .fontSize(11)
                    .fontColor(Theme.DANGER)
                    .onClick(() => {
                      this.store.removeVodSource(item.id);
                    })
                }
                .width('100%')
                .margin({ top: 8 })
              }
              .width('100%')
              .padding(12)
              .backgroundColor(Theme.SURFACE)
              .borderRadius(12)
              .border({ width: 1, color: Theme.BORDER })
            }
          }, (item: VodSource) => item.id)
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 8 })
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
  }
}