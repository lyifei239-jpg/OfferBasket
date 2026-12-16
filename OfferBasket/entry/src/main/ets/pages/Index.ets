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
import { COLOR_BG, EVENT_PENDING_APP, PENDING_APP_ID_KEY } from '../common/Constants';
import { common } from '@kit.AbilityKit';
import { appStore } from '../store/ApplicationStore';

@Entry
@ComponentV2
struct Index {
  @Local pathStack: NavPathStack = new NavPathStack();
  private pendingHandler: (id: string) => void = (id: string) => {
    this.consumePending(id);
  };

  aboutToAppear(): void {
    this.consumePending();
    // 应用存活时：卡片/通知点击走 EntryAbility.onNewWant → eventHub 直达详情
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (ctx !== undefined) {
      ctx.eventHub.on(EVENT_PENDING_APP, this.pendingHandler);
    }
  }

  aboutToDisappear(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (ctx !== undefined) {
      ctx.eventHub.off(EVENT_PENDING_APP, this.pendingHandler);
    }
  }

  onPageShow(): void {
    this.consumePending();
  }

  /** 从卡片/通知点进来：直达对应投递详情（directId 为热启动时事件携带的 id） */
  private consumePending(directId?: string): void {
    let id: string = '';
    if (directId !== undefined) {
      id = directId;
    } else {
      const v = AppStorage.get<string>(PENDING_APP_ID_KEY);
      if (v !== undefined) {
        id = v;
      }
    }
    if (id.length === 0) {
      return;
    }
    AppStorage.setOrCreate(PENDING_APP_ID_KEY, '');
    if (appStore.getById(id) === undefined) {
      return;
    }
    this.pathStack.pushPathByName('detail', new RouteParam(id, ''));
  }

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
