/**
 * Offer 鱼篓 · 桌面服务卡片（2*2 / 2*4）
 * 数据由 FormBindingData 注入（LocalStorageProp），点击卡片直接拉起应用。
 * 说明：卡片是 Form Kit 的独立入口，受卡片框架约束使用 LocalStorageProp 接收数据；
 * 应用内页面统一使用状态管理 V2。
 */
let storage = new LocalStorage();

@Entry(storage)
@Component
struct OfferCard {
  @LocalStorageProp('weekCount') weekCount: number = 0;
  @LocalStorageProp('totalCount') totalCount: number = 0;
  @LocalStorageProp('hasNext') hasNext: boolean = false;
  @LocalStorageProp('nextLabel') nextLabel: string = '暂无待办';
  @LocalStorageProp('nextLine') nextLine: string = '说一句就记下一条投递';
  @LocalStorageProp('updatedAt') updatedAt: string = '桌面卡片';
  @LocalStorageProp('nextId') nextId: string = '';

  build() {
    Column() {
      Row() {
        Text('Offer 鱼篓')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor('#A9C4E4')
        Blank()
        Text(`${this.weekCount} 场 · ${this.totalCount} 条`)
          .fontSize(11)
          .fontColor('#8FB0D4')
      }
      .width('100%')

      Row() {
        Text(`${this.weekCount}`)
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
        Text('场本周安排')
          .fontSize(11)
          .fontColor('#D3E2F4')
          .margin({ left: 6, top: 10 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .margin({ top: 2 })

      Blank()

      Column({ space: 2 }) {
        Text(this.nextLabel)
          .fontSize(11)
          .fontColor('#A9C4E4')
          .width('100%')
        Text(this.nextLine)
          .fontSize(12)
          .fontColor('#FFFFFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding({ left: 12, right: 12, top: 12, bottom: 12 })
    .backgroundColor('#12314F')
    .onClick(() => {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: { applicationId: this.nextId }
      });
    })
  }
}
