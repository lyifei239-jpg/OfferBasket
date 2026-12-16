/**
 * 提醒规划（纯函数）：根据笔试/面试时间计算提醒时间点。
 * 规则（与需求文档 S1/功能清单一致）：
 *  1) 前一天 20:00
 *  2) 当天 18:00（仅当活动晚于 18:00）
 *  3) 活动前 1 小时
 * 仅保留晚于“现在”的时间点；同一时刻只保留一条（例如 19:00 的活动，「当天 18:00」与「前 1 小时」重合）。
 */
import { ReminderPlanItem } from '../model/Agent';

export function planReminders(eventAt: number, now: number = Date.now()): ReminderPlanItem[] {
  const items: ReminderPlanItem[] = [];
  if (eventAt <= 0) {
    return items;
  }
  const used: number[] = [];

  const tryAdd = (label: string, at: number): void => {
    if (at <= now) {
      return;
    }
    for (let i = 0; i < used.length; i++) {
      if (used[i] === at) {
        return;
      }
    }
    used.push(at);
    items.push({ label: label, triggerAt: at });
  };

  // 1) 前一天 20:00
  const dayBefore = new Date(eventAt);
  dayBefore.setDate(dayBefore.getDate() - 1);
  dayBefore.setHours(20, 0, 0, 0);
  tryAdd('前一天 20:00', dayBefore.getTime());

  // 2) 当天 18:00（必须早于活动时间）
  const sameDay = new Date(eventAt);
  sameDay.setHours(18, 0, 0, 0);
  if (sameDay.getTime() < eventAt) {
    tryAdd('当天 18:00', sameDay.getTime());
  }

  // 3) 前 1 小时
  tryAdd('前 1 小时', eventAt - 60 * 60 * 1000);

  items.sort((a: ReminderPlanItem, b: ReminderPlanItem) => a.triggerAt - b.triggerAt);
  return items;
}
