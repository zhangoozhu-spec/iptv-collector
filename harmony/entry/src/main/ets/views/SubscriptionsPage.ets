import { promptAction } from '@kit.ArkUI';
import { Theme } from '../common/Theme';
import { AppStore } from '../model/AppStore';
import { Region, RegionOption, RegionUtil, SUB_REGION_OPTIONS, Subscription } from '../model/Models';
import { AppIcon } from '../components/AppIcon';
import { EmptyState } from '../components/EmptyState';
import { SubscriptionCard } from '../components/SubscriptionCard';

@Component
export struct SubscriptionsPage {
  @StorageLink('subscriptionsVersion') @Watch('onSubscriptionsChanged') subscriptionsVersion: number = 0;
  @StorageLink('refreshing') refreshing: boolean = false;
  @State showAdd: boolean = false;
  @State formName: string = '';
  @State formUrl: string = '';
  @State formRegion: string = Region.DOMESTIC;
  @State subscriptionCount: number = 0;

  private store: AppStore = AppStore.getInstance();

  aboutToAppear(): void {
    this.subscriptionCount = this.store.subscriptions.length;
  }

  onSubscriptionsChanged(): void {
    this.subscriptionCount = this.store.subscriptions.length;
  }

  private async refreshAll(): Promise<void> {
    try {
      await this.store.refreshAll();
      promptAction.showToast({ message: this.store.refreshMessage });
    } catch (err) {
      promptAction.showToast({ message: '刷新失败，请检查代理或网络' });
    }
  }

  private async refreshOne(sub: Subscription): Promise<void> {
    await this.store.refreshSubscription(sub);
    promptAction.showToast({ message: this.store.refreshMessage });
  }

  private addSubscription(): void {
    const url: string = this.formUrl.trim();
    if (url.length === 0 || (!url.startsWith('http://') && !url.startsWith('https://'))) {
      promptAction.showToast({ message: '请填写有效的 http/https m3u 地址' });
      return;
    }
    const name: string = this.formName.trim().length > 0 ? this.formName.trim() : '自定义订阅';
    const sub: Subscription = new Subscription(`sub-${Date.now()}`, name, url,
      RegionUtil.fromKey(this.formRegion), true);
    this.store.addSubscription(sub);
    this.showAdd = false;
    this.formName = '';
    this.formUrl = '';
    this.formRegion = Region.DOMESTIC;
    promptAction.showToast({ message: '订阅已添加，正在刷新' });
    this.store.refreshSubscription(sub).catch((err: Error) => {
      console.error(`refresh new subscription failed: ${err.message}`);
    });
  }

  @Builder
  addSheet() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
        .onClick(() => {
          this.showAdd = false;
        })

      Scroll() {
      Column() {
        Row() {
          Column() {
            Text('添加订阅源')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(Theme.TEXT)
            Text('支持 m3u / m3u8 频道列表')
              .fontSize(11)
              .fontColor(Theme.TEXT_SUB)
              .margin({ top: 3 })
          }
          .alignItems(HorizontalAlign.Start)
          Blank()
          Text('×')
            .fontSize(22)
            .fontColor(Theme.TEXT_SUB)
            .padding({ left: 8, right: 4 })
            .onClick(() => {
              this.showAdd = false;
            })
        }
        .width('100%')

        Text('名称')
          .fontSize(11)
          .fontColor(Theme.TEXT_SUB)
          .width('100%')
          .margin({ top: 18, bottom: 6 })
        TextInput({ placeholder: '例如：我的国内源', text: this.formName })
          .width('100%')
          .height(44)
          .fontSize(13)
          .fontColor(Theme.TEXT)
          .placeholderColor(Theme.TEXT_DIM)
          .backgroundColor(Theme.BG_2)
          .borderRadius(10)
          .border({ width: 1, color: Theme.BORDER })
          .onChange((value: string) => {
            this.formName = value;
          })

        Text('订阅地址')
          .fontSize(11)
          .fontColor(Theme.TEXT_SUB)
          .width('100%')
          .margin({ top: 14, bottom: 6 })
        TextInput({ placeholder: 'https://example.com/list.m3u', text: this.formUrl })
          .width('100%')
          .height(44)
          .fontSize(12)
          .fontColor(Theme.TEXT)
          .placeholderColor(Theme.TEXT_DIM)
          .backgroundColor(Theme.BG_2)
          .borderRadius(10)
          .border({ width: 1, color: Theme.BORDER })
          .onChange((value: string) => {
            this.formUrl = value;
          })

        Text('地区标签')
          .fontSize(11)
          .fontColor(Theme.TEXT_SUB)
          .width('100%')
          .margin({ top: 14, bottom: 8 })
        Row({ space: 8 }) {
          ForEach(SUB_REGION_OPTIONS, (option: RegionOption) => {
            Text(option.label)
              .fontSize(12)
              .fontColor(this.formRegion === option.key ? '#FFFFFF' : Theme.TEXT_SUB)
              .padding({ left: 14, right: 14, top: 8, bottom: 8 })
              .backgroundColor(this.formRegion === option.key ? RegionUtil.color(RegionUtil.fromKey(option.key)) :
                Theme.SURFACE_2)
              .borderRadius(16)
              .onClick(() => {
                this.formRegion = option.key;
              })
          }, (option: RegionOption) => option.key)
        }
        .width('100%')

        Text('“聚合”表示该订阅同时包含国内、港澳台、国外频道，将按频道名与分组关键词自动归档。')
          .fontSize(10)
          .fontColor(Theme.TEXT_DIM)
          .width('100%')
          .margin({ top: 10 })

        Row({ space: 10 }) {
          Text('取消')
            .fontSize(13)
            .fontColor(Theme.TEXT_SUB)
            .layoutWeight(1)
            .height(42)
            .textAlign(TextAlign.Center)
            .backgroundColor(Theme.SURFACE_2)
            .borderRadius(10)
            .onClick(() => {
              this.showAdd = false;
            })
          Text('添加并刷新')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .layoutWeight(2)
            .height(42)
            .textAlign(TextAlign.Center)
            .backgroundColor(Theme.ACCENT)
            .borderRadius(10)
            .onClick(() => {
              this.addSubscription();
            })
        }
        .width('100%')
        .margin({ top: 22 })
      }
      .width('100%')
      .padding(20)
    }
    .width('90%')
    .constraintSize({ maxHeight: '82%' })
    .backgroundColor(Theme.SURFACE)
    .borderRadius(20)
    .border({ width: 1, color: Theme.BORDER })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        Row() {
          Column() {
            Text('订阅管理')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(Theme.TEXT)
            Text(`${this.subscriptionCount} 个订阅源 · 支持代理拉取`)
              .fontSize(11)
              .fontColor(Theme.TEXT_SUB)
              .margin({ top: 3 })
          }
          .alignItems(HorizontalAlign.Start)
          Blank()
          Row() {
            AppIcon({ icon: $r('app.media.ic_add'), iconSize: 14, color: '#FFFFFF' })
            Text('添加')
              .fontSize(12)
              .fontColor('#FFFFFF')
              .margin({ left: 5 })
          }
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .backgroundColor(Theme.ACCENT)
          .borderRadius(10)
          .onClick(() => {
            this.showAdd = true;
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 10 })

        Row() {
          Text(this.refreshing ? '正在刷新订阅...' : '订阅刷新会使用 App 内 HTTP 代理')
            .fontSize(10)
            .fontColor(this.refreshing ? Theme.ACCENT_2 : Theme.TEXT_SUB)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Blank()
          Row() {
            AppIcon({ icon: $r('app.media.ic_refresh'), iconSize: 13, color: Theme.ACCENT })
            Text('全部刷新')
              .fontSize(11)
              .fontColor(Theme.ACCENT)
              .margin({ left: 4 })
          }
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor('#1A5B7CFA')
          .borderRadius(8)
          .onClick(() => {
            this.refreshAll();
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 8 })

        if (this.subscriptionCount === 0) {
          EmptyState({
            title: '还没有订阅源',
            desc: '添加 m3u/m3u8 地址，选择国内、港澳台、国外或聚合标签',
            actionText: '添加订阅',
            icon: $r('app.media.ic_subscription'),
            onAction: () => {
              this.showAdd = true;
            }
          })
        } else {
          List({ space: 10 }) {
            ForEach(this.store.subscriptions, (sub: Subscription) => {
              ListItem() {
                SubscriptionCard({
                  sub: sub,
                  onToggle: (item: Subscription, enabled: boolean) => {
                    this.store.setSubscriptionEnabled(item, enabled);
                  },
                  onRefresh: (item: Subscription) => {
                    this.refreshOne(item);
                  },
                  onDelete: (item: Subscription) => {
                    this.store.removeSubscription(item.id);
                    promptAction.showToast({ message: '订阅已删除，正在重新聚合' });
                  }
                })
              }
            }, (sub: Subscription) => sub.id)
          }
          .listDirection(Axis.Vertical)
          .layoutWeight(1)
          .padding({ left: 16, right: 16, bottom: 10 })
          .scrollBar(BarState.Off)
        }

        Row() {
          AppIcon({ icon: $r('app.media.ic_warning'), iconSize: 13, color: Theme.WARN })
          Text('视频播放不走 App 内代理，详见设置页说明')
            .fontSize(10)
            .fontColor(Theme.TEXT_SUB)
            .margin({ left: 5 })
          Blank()
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 8 })
      }
      .width('100%')
      .height('100%')

      if (this.showAdd) {
        this.addSheet()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
  }
}