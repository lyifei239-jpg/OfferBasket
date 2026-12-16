/**
 * 统计页（占位，后续任务实现阶段分布 / 投递数统计）。
 */
import { COLOR_SUB } from '../common/Constants';

@ComponentV2
export struct StatsPage {
  @Param pathStack: NavPathStack = new NavPathStack();

  build() {
    NavDestination() {
      Column({ space: 8 }) {
        Text('统计页建设中')
          .fontSize(16)
        Text('投递数 / 阶段分布 / 本周安排')
          .fontSize(12)
          .fontColor(COLOR_SUB)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('统计')
  }
}
