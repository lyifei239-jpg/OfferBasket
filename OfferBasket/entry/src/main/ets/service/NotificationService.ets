/**
 * 系统能力：通知（Notification Kit）。
 * - requestPermission：申请通知授权（弹出系统弹窗，用户拒绝不影响 App 其它功能）
 * - publishLocal：发一条本地通知，点击可拉起 EntryAbility 并带上 applicationId
 * 说明：提醒（后台代理提醒）也依赖通知能力，通知未授权时系统会拒绝创建提醒。
 */
import { notificationManager } from '@kit.NotificationKit';
import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { APP_NAME } from '../common/Constants';

const DOMAIN: number = 0x0000;
const TAG: string = 'NotificationService';
const BUNDLE_NAME: string = 'com.example.offerbasket';

function errMessage(err: Object): string {
  const e = err as BusinessError;
  if (e && e.message) {
    return e.message;
  }
  return '未知错误';
}

/** 当前是否已开启通知 */
export async function isNotificationEnabled(): Promise<boolean> {
  try {
    return await notificationManager.isNotificationEnabled();
  } catch (err) {
    hilog.warn(DOMAIN, TAG, 'isNotificationEnabled failed: %{public}s', errMessage(err as Object));
    return false;
  }
}

/**
 * 申请通知权限：已开启则直接返回 true；
 * 未开启时拉起系统弹窗，返回用户选择后的真实状态。
 */
export async function requestNotification(context: common.UIAbilityContext): Promise<boolean> {
  try {
    const enabled = await notificationManager.isNotificationEnabled();
    if (enabled) {
      return true;
    }
    await notificationManager.requestEnableNotification(context);
    return await notificationManager.isNotificationEnabled();
  } catch (err) {
    hilog.warn(DOMAIN, TAG, 'requestEnableNotification failed: %{public}s', errMessage(err as Object));
    return false;
  }
}

/** 发一条本地通知（点击可回到 App 对应投递） */
export async function publishLocal(title: string, text: string, applicationId: string = ''): Promise<boolean> {
  try {
    let agent: WantAgent | undefined = undefined;
    const parameters: Record<string, Object> = {};
    parameters['applicationId'] = applicationId;
    agent = await wantAgent.getWantAgent({
      wants: [{
        bundleName: BUNDLE_NAME,
        abilityName: 'EntryAbility',
        parameters: parameters
      }],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: 0,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    });
    const request: notificationManager.NotificationRequest = {
      id: Math.floor(Math.random() * 100000),
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: title,
          text: text,
          additionalText: APP_NAME
        }
      },
      wantAgent: agent,
      tapDismissed: true
    };
    await notificationManager.publish(request);
    return true;
  } catch (err) {
    hilog.warn(DOMAIN, TAG, 'publish notification failed: %{public}s', errMessage(err as Object));
    return false;
  }
}
