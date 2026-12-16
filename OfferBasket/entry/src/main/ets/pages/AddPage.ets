/**
 * 录入页（占位，下一项任务实现一句话录入 + 手动补全）。
 */
import { RouteParam } from '../model/Route';
import { COLOR_SUB } from '../common/Constants';

@ComponentV2
export struct AddPage {
  @Param pathStack: NavPathStack = new NavPathStack();
  @Param param: RouteParam = new RouteParam();

  build() {
    NavDestination() {
      Column({ space: 8 }) {
        Text('录入页建设中')
          .fontSize(16)
        Text('一句话记投递 + 手动补全')
          .fontSize(12)
          .fontColor(COLOR_SUB)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('记一条投递')
  }
}
