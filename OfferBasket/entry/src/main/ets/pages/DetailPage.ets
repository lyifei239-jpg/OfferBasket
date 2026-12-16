/**
 * 投递详情页（占位，后续任务实现时间轴 / 改阶段 / 准备包 / 模拟面试入口）。
 */
import { COLOR_SUB } from '../common/Constants';

@ComponentV2
export struct DetailPage {
  @Param pathStack: NavPathStack = new NavPathStack();
  @Param applicationId: string = '';

  build() {
    NavDestination() {
      Column({ space: 8 }) {
        Text('详情页建设中')
          .fontSize(16)
        Text(`记录 id：${this.applicationId}`)
          .fontSize(12)
          .fontColor(COLOR_SUB)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('投递详情')
  }
}
