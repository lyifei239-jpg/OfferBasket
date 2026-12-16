/**
 * 入口页：Navigation + NavPathStack 管理页面栈（现代 ArkUI 路由方式）。
 * 子页面：首页内容 HomeView / 录入 AddPage / 详情 DetailPage / 模拟面试 MockPage / 设置 SettingsPage / 统计 StatsPage
 */
import { HomeView } from '../view/HomeView';
import { AddPage } from './AddPage';
import { DetailPage } from './DetailPage';
import { MockPage } from './MockPage';
import { SettingsPage } from './SettingsPage';
import { StatsPage } from './StatsPage';
import { RouteParam } from '../model/Route';
import { COLOR_BG } from '../common/Constants';

@Entry
@ComponentV2
struct Index {
  @Local pathStack: NavPathStack = new NavPathStack();

  @Builder
  pageMap(name: string, param: Object) {
    if (name === 'add') {
      AddPage({ pathStack: this.pathStack, param: param as RouteParam })
    } else if (name === 'detail') {
      DetailPage({ pathStack: this.pathStack, applicationId: (param as RouteParam).id })
    } else if (name === 'mock') {
      MockPage({ pathStack: this.pathStack, applicationId: (param as RouteParam).id })
    } else if (name === 'settings') {
      SettingsPage({ pathStack: this.pathStack })
    } else if (name === 'stats') {
      StatsPage({ pathStack: this.pathStack })
    }
  }

  build() {
    Navigation(this.pathStack) {
      HomeView({ pathStack: this.pathStack })
    }
    .hideTitleBar(true)
    .mode(NavigationMode.Stack)
    .navDestination(this.pageMap)
    .backgroundColor(COLOR_BG)
  }
}
