/**
 * 轻量模拟面试页（占位，后续任务实现 3 题状态机）。
 */
import { COLOR_SUB } from '../common/Constants';

@ComponentV2
export struct MockPage {
  @Param pathStack: NavPathStack = new NavPathStack();
  @Param applicationId: string = '';

  build() {
    NavDestination() {
      Column({ space: 8 }) {
        Text('模拟面试建设中')
          .fontSize(16)
        Text('固定 3 题：提问 → 作答 → 点评 → 评分卡')
          .fontSize(12)
          .fontColor(COLOR_SUB)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('模拟面试')
  }
}
