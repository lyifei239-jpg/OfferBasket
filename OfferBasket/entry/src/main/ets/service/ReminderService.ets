/**
 * 系统能力：后台代理提醒（reminderAgentManager）。
 * - 需要权限 ohos.permission.PUBLISH_AGENT_REMINDER（module.json5 已声明）
 * - 提醒由系统代理：应用退后台/被清理后仍会到点触发
 * - 点击提醒通知通过 wantAgent 拉起 EntryAbility，并携带 applicationId 直达详情
 * - 生命周期：建档/改期/删除时成对取消旧提醒、创建新提醒，避免残留
 */
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ApplicationRecord, AppStage, ReminderRef } from '../model/Application';
import { planReminders } from './ReminderPlanner';
import { formatFull } from '../common/DateUtil';

const DOMAIN: number = 0x0000;
const TAG: string = 'ReminderService';
const BUNDLE_NAME: string = 'com.example.offerbasket';

export interface ReminderSyncResult {
  reminders: ReminderRef[];
  warnings: string[];
}

function errMessage(err: Object): string {
  const e = err as BusinessError;
  if (e && e.message) {
    return e.message;
  }
  return '未知错误';
}

/** 取消一组提醒（单条失败不影响其它） */
async function cancelList(list: ReminderRef[]): Promise<void> {
  for (let i = 0; i < list.length; i++) {
    try {
      await reminderAgentManager.cancelReminder(list[i].id);
    } catch (err) {
      // 提醒可能已触发或已被系统清理，忽略即可
      hilog.warn(DOMAIN, TAG, 'cancel reminder %{public}d failed: %{public}s', list[i].id, errMessage(err as Object));
    }
  }
}

/** 删除/改期前主动取消记录的旧提醒 */
export async function cancelRemindersOf(record: ApplicationRecord): Promise<void> {
  await cancelList(record.reminders);
}

/**
 * 同步一条记录的提醒：先撤销旧提醒，再按 nextEventAt 重新规划并创建。
 * 返回新创建的提醒引用与软告警（失败不会抛出，保证主流程可用）。
 */
export async function syncReminders(record: ApplicationRecord): Promise<ReminderSyncResult> {
  const result: ReminderSyncResult = { reminders: [], warnings: [] };
  await cancelList(record.reminders);

  if (record.nextEventAt <= 0 || record.stage === AppStage.ENDED) {
    return result;
  }
  const items = planReminders(record.nextEventAt);
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    const trigger = new Date(item.triggerAt);
    const roleText = record.role.length > 0 ? record.role : record.company;
    const request: reminderAgentManager.ReminderRequestCalendar = {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
      dateTime: {
        year: trigger.getFullYear(),
        month: trigger.getMonth() + 1,
        day: trigger.getDate(),
        hour: trigger.getHours(),
        minute: trigger.getMinutes(),
        second: 0
      },
      title: `${record.company} · ${record.nextEventType}`,
      content: `${item.label}｜${record.nextEventType} ${formatFull(record.nextEventAt)}，记得提前准备（${roleText}）`,
      ringDuration: 5,
      snoozeTimes: 0,
      actionButton: [
        {
          title: '知道了',
          type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CLOSE
        }
      ],
      wantAgent: {
        pkgName: BUNDLE_NAME,
        abilityName: 'EntryAbility',
        parameters: {
          'applicationId': record.id
        }
      }
    };
    try {
      const id = await reminderAgentManager.publishReminder(request);
      result.reminders.push({ id: id, label: item.label, triggerAt: item.triggerAt });
    } catch (err) {
      const msg = errMessage(err as Object);
      hilog.error(DOMAIN, TAG, 'publish reminder failed: %{public}s', msg);
      // 系统拒绝（最常见：未开启通知权限 / 条数上限）：后续条数必然同样失败，合并成一条提示
      const denied = msg.indexOf('exceeds the limit') >= 0 || msg.indexOf('not allowed') >= 0 ||
        msg.indexOf('permission') >= 0 || msg.indexOf('Permission') >= 0;
      if (denied) {
        result.warnings.push('系统不允许创建提醒：请在「设置」页开启本应用通知权限后重试');
        break;
      }
      result.warnings.push(`提醒「${item.label}」创建失败：${msg}`);
    }
  }
  return result;
}
