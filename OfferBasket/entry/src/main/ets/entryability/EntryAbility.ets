import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { appStore } from '../store/ApplicationStore';
import { settingsStore } from '../service/SettingsStore';
import { requestNotification } from '../service/NotificationService';
import { EVENT_PENDING_APP, PENDING_APP_ID_KEY } from '../common/Constants';

const DOMAIN: number = 0x0000;
const TAG: string = 'OfferBasket';

function readAppId(want: Want): string {
  if (want && want.parameters) {
    const v = want.parameters['applicationId'];
    if (typeof v === 'string' && v.length > 0) {
      return v;
    }
  }
  return '';
}

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onCreate');
    // 从通知/提醒点击进入：记下要直达的投递 id，由首页消费后跳详情
    const id = readAppId(want);
    if (id.length > 0) {
      AppStorage.setOrCreate(PENDING_APP_ID_KEY, id);
    }
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    const id = readAppId(want);
    if (id.length > 0) {
      // 冷启动路径由 Index 消费 AppStorage；热启动（应用仍存活）再通过 eventHub 直接通知 Index
      AppStorage.setOrCreate(PENDING_APP_ID_KEY, id);
      this.context.eventHub.emit(EVENT_PENDING_APP, id);
    }
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // 先加载本地数据，再挂载首页，避免首页闪烁空态
    appStore.init(this.context)
      .then(() => settingsStore.init(this.context))
      .then(() => {
        windowStage.loadContent('pages/Index', (err) => {
          if (err.code) {
            hilog.error(DOMAIN, TAG, 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
            return;
          }
          hilog.info(DOMAIN, TAG, '%{public}s', 'Succeeded in loading the content.');
          // 首次进入申请通知权限（后台代理提醒也依赖通知能力）；拒绝不影响其它功能
          requestNotification(this.context).then((ok: boolean) => {
            hilog.info(DOMAIN, TAG, 'notification enabled after request: %{public}s', ok.toString());
          });
        });
      });
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onBackground');
  }
}
