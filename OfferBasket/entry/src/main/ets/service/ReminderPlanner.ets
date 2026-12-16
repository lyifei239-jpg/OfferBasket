/**
 * 提醒规划（纯函数）：根据笔试/面试时间计算 3 个提醒时间点。
 * 规则（与需求文档 S1/功能清单一致）：
 *  1) 前一天 20:00
 *  2) 当天 18:00（仅当活动晚于 18:00）
 *  3) 活动前 1 小时
 * 仅保留晚于“现在”的时间点。
 */
import { ReminderPlanItem } from '../model/Agent';

export function planReminders(eventAt: number, now: number = Date.now()): ReminderPlanItem[] {
  const items: ReminderPlanItem[] = [];
  if (eventAt <= 0) {
    return items;
  }

  // 1) 前一天 20:00
  const dayBefore = new Date(eventAt);
  dayBefore.setDate(dayBefore.getDate() - 1);
  dayBefore.setHours(20, 0, 0, 0);
  if (dayBefore.getTime() > now) {
    items.push({ label: '前一天 20:00', triggerAt: dayBefore.getTime() });
  }

  // 2) 当天 18:00（必须早于活动时间）
  const sameDay = new Date(eventAt);
  sameDay.setHours(18, 0, 0, 0);
  if (sameDay.getTime() > now && sameDay.getTime() < eventAt) {
    items.push({ label: '当天 18:00', triggerAt: sameDay.getTime() });
  }

  // 3) 前 1 小时
  const before = eventAt - 60 * 60 * 1000;
  if (before > now) {
    items.push({ label: '前 1 小时', triggerAt: before });
  }

  items.sort((a: ReminderPlanItem, b: ReminderPlanItem) => a.triggerAt - b.triggerAt);
  return items;
}
