/**
 * 设置页（占位，后续任务实现 LLM 配置 + 通知权限 + 演示入口）。
 */
import { COLOR_SUB } from '../common/Constants';

@ComponentV2
export struct SettingsPage {
  @Param pathStack: NavPathStack = new NavPathStack();

  build() {
    NavDestination() {
      Column({ space: 8 }) {
        Text('设置页建设中')
          .fontSize(16)
        Text('LLM 配置 / 通知权限 / 演示工具')
          .fontSize(12)
          .fontColor(COLOR_SUB)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('设置')
  }
}
