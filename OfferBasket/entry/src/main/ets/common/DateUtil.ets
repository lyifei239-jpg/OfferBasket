/**
 * 日期工具：把毫秒时间戳格式化为界面文案。
 */
const DAY_MS: number = 24 * 60 * 60 * 1000;

function pad2(n: number): string {
  return n < 10 ? '0' + n.toString() : n.toString();
}

/** 12-19 19:00 */
export function formatDateTime(ts: number): string {
  if (ts <= 0) {
    return '未定';
  }
  const d = new Date(ts);
  return `${pad2(d.getMonth() + 1)}-${pad2(d.getDate())} ${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
}

/** 19:00 */
export function formatTime(ts: number): string {
  if (ts <= 0) {
    return '--:--';
  }
  const d = new Date(ts);
  return `${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
}

/** 12 月 19 日 周五 19:00 */
export function formatFull(ts: number): string {
  if (ts <= 0) {
    return '未定';
  }
  const d = new Date(ts);
  const week = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
  return `${d.getMonth() + 1} 月 ${d.getDate()} 日 ${week[d.getDay()]} ${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
}

export function startOfDay(ts: number): number {
  const d = new Date(ts);
  d.setHours(0, 0, 0, 0);
  return d.getTime();
}

/** 距离日期还有几天（按自然日）：今天 0，明天 1，后天 2 ... */
export function daysFromToday(ts: number, now: number = Date.now()): number {
  return Math.round((startOfDay(ts) - startOfDay(now)) / DAY_MS);
}

/** 今天 / 明天 / 后天 / 3 天后 / 昨天 / 12-19 */
export function relativeDay(ts: number, now: number = Date.now()): string {
  if (ts <= 0) {
    return '未定';
  }
  const diff = daysFromToday(ts, now);
  if (diff === 0) {
    return '今天';
  }
  if (diff === 1) {
    return '明天';
  }
  if (diff === 2) {
    return '后天';
  }
  if (diff === -1) {
    return '昨天';
  }
  if (diff > 2 && diff <= 14) {
    return `${diff} 天后`;
  }
  const d = new Date(ts);
  return `${d.getMonth() + 1} 月 ${d.getDate()} 日`;
}

/** 本周（从现在起 7 天内）是否命中 */
export function isWithinDays(ts: number, days: number, now: number = Date.now()): boolean {
  if (ts <= 0) {
    return false;
  }
  return ts >= startOfDay(now) && ts < startOfDay(now) + (days + 1) * DAY_MS;
}

/** 相对时间：刚刚 / 5 分钟前 / 2 小时前 / 昨天 */
export function timeAgo(ts: number, now: number = Date.now()): string {
  const diff = now - ts;
  if (diff < 60 * 1000) {
    return '刚刚';
  }
  if (diff < 60 * 60 * 1000) {
    return `${Math.floor(diff / 60000)} 分钟前`;
  }
  if (diff < 24 * 60 * 60 * 1000) {
    return `${Math.floor(diff / 3600000)} 小时前`;
  }
  const days = Math.floor(diff / DAY_MS);
  if (days === 1) {
    return '昨天';
  }
  return `${days} 天前`;
}
