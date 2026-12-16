/**
 * 本地规则解析（降级保底 / 无 API Key 也能跑完整演示）。
 * 支持：
 *  - 新增：“今天投了美团后端，周五 19 点笔试”
 *  - 修改：“笔试改到周六 10 点”
 *  - 查询：“这周有什么安排”
 * 时间解析支持：今天/明天/后天、周X/下周X、X月X日/号、X天后、HH点[半]/HH:MM、上午/下午/晚上。
 */
import { ParsedInput } from '../model/Agent';
import { AppStage, ApplicationRecord } from '../model/Application';

const COMPANY_KEYS: string[] = [
  '字节跳动', '哔哩哔哩', 'SHEIN', 'Shein', 'Shopee', '携程', '小红书', '拼多多', '蚂蚁', '阿里巴巴', '阿里',
  '腾讯', '美团', '百度', '京东', '网易', '快手', '小米', '华为', '滴滴', '得物', '米哈游', '蔚来', '理想',
  '大疆', '中兴', '荣耀', 'OPPO', 'vivo', '微软', '谷歌', '亚马逊', '字节'
];

/** 岗位关键词（长词在前，避免“测试开发”被识别成“测试”） */
const ROLE_KEYS: string[] = [
  '测试开发', '产品经理', '数据分析', '交互设计', '游戏策划', '管培生', '全栈', '嵌入式', '客户端',
  '后端', '前端', '算法', '测试', '开发', '研发', '硬件', '产品', '运营', '设计', '数据', '管培',
  '销售', '市场', '策划', '安卓', 'iOS', '鸿蒙', '安全', '运维', '实施', '商务', '内容'
];

/** [关键词, 规范事件类型]，顺序即优先级 */
const EVENT_RULES: [string, string][] = [
  ['HR面', 'HR面'], ['hr面', 'HR面'], ['HR 面', 'HR面'], ['hr 面', 'HR面'], ['终面', 'HR面'], ['三面', 'HR面'],
  ['二面', '二面'], ['复面', '二面'], ['群面', '一面'], ['一面', '一面'], ['初面', '一面'],
  ['笔试', '笔试'], ['机试', '笔试'], ['测评', '测评'], ['面试', '面试'],
  ['Offer', 'Offer'], ['offer', 'Offer'], ['OC', 'Offer'], ['oc', 'Offer'],
  ['挂了', '结束'], ['凉了', '结束'], ['感谢信', '结束']
];

export function extractCompany(text: string): string {
  for (let i = 0; i < COMPANY_KEYS.length; i++) {
    if (text.indexOf(COMPANY_KEYS[i]) >= 0) {
      return COMPANY_KEYS[i];
    }
  }
  const m = text.match(/(?:投了|投递了|投的|投递|面了|面试了|拿到|收到)\s*([A-Za-z\u4e00-\u9fa5]{2,14})/);
  if (m && m[1]) {
    const seg = m[1];
    const role = extractRole(seg);
    if (role.length > 0) {
      const idx = seg.indexOf(role);
      if (idx >= 2) {
        return seg.substring(0, idx);
      }
    }
    const cutWords: string[] = ['明天', '今天', '后天', '周', '星期', '礼拜', '上午', '下午', '晚上', '笔试', '面试', '测评', '一面', '二面', 'offer', 'Offer'];
    let cutAt = seg.length;
    for (let i = 0; i < cutWords.length; i++) {
      const p = seg.indexOf(cutWords[i]);
      if (p > 0 && p < cutAt) {
        cutAt = p;
      }
    }
    const name = seg.substring(0, cutAt).trim();
    if (name.length >= 2) {
      return name;
    }
  }
  return '';
}

export function extractRole(text: string): string {
  for (let i = 0; i < ROLE_KEYS.length; i++) {
    const k = ROLE_KEYS[i];
    if (text.indexOf(k) >= 0) {
      if (text.indexOf('实习') >= 0) {
        return k + '实习';
      }
      return k;
    }
  }
  return '';
}

export function detectEventType(text: string): string {
  for (let i = 0; i < EVENT_RULES.length; i++) {
    if (text.indexOf(EVENT_RULES[i][0]) >= 0) {
      return EVENT_RULES[i][1];
    }
  }
  return '';
}

/** 事件类型 → 对应阶段 */
export function stageForEvent(eventType: string): string {
  if (eventType === '笔试' || eventType === '测评') {
    return AppStage.ASSESSMENT as string;
  }
  if (eventType === '一面' || eventType === '面试') {
    return AppStage.FIRST as string;
  }
  if (eventType === '二面') {
    return AppStage.SECOND as string;
  }
  if (eventType === 'HR面') {
    return AppStage.HR as string;
  }
  if (eventType === 'Offer') {
    return AppStage.OFFER as string;
  }
  if (eventType === '结束') {
    return AppStage.ENDED as string;
  }
  return '';
}

function dowFromChar(ch: string): number {
  if (ch === '日' || ch === '天' || ch === '7') {
    return 0;
  }
  if (ch === '一' || ch === '1') {
    return 1;
  }
  if (ch === '二' || ch === '2') {
    return 2;
  }
  if (ch === '三' || ch === '3') {
    return 3;
  }
  if (ch === '四' || ch === '4') {
    return 4;
  }
  if (ch === '五' || ch === '5') {
    return 5;
  }
  return 6;
}

/** 解析中文时间表达，返回毫秒时间戳；识别不到返回 0 */
export function parseChineseTime(text: string, now: number = Date.now()): number {
  const t = text;
  const today = new Date(now);
  today.setHours(0, 0, 0, 0);

  let hasDate = false;
  let dayOffset = 0;
  let hasDow = false;
  let dowDelta = 0;
  let nextWeek = false;
  let hour = -1;
  let minute = 0;

  // 1) 时钟
  const colon = t.match(/(\d{1,2})\s*[:：]\s*(\d{2})/);
  if (colon) {
    hour = Number(colon[1]);
    minute = Number(colon[2]);
  } else {
    const hm = t.match(/(\d{1,2})\s*[点时]\s*(\d{1,2})?\s*(半|分)?/);
    if (hm) {
      hour = Number(hm[1]);
      minute = 0;
      if (hm[2]) {
        minute = Number(hm[2]);
      } else if (hm[3] === '半') {
        minute = 30;
      }
    }
  }
  if (hour >= 0) {
    const isPm = /(下午|晚上|今晚|明晚|夜里|傍晚)/.test(t);
    const isNoon = t.indexOf('中午') >= 0;
    if (isPm && hour < 12) {
      hour += 12;
    } else if (isNoon && hour < 11) {
      hour += 12;
    }
    if (hour > 23) {
      hour = hour % 24;
    }
  }

  // 2) 星期
  const dowMatch = t.match(/(下+周|这周|本周)?(?:周|星期|礼拜)([一二三四五六日天1-7])/);
  if (dowMatch) {
    const prefix = dowMatch[1] ? dowMatch[1] : '';
    nextWeek = prefix.indexOf('下') >= 0;
    const targetDow = dowFromChar(dowMatch[2]);
    dowDelta = (targetDow - today.getDay() + 7) % 7;
    if (nextWeek) {
      dowDelta += 7;
    }
    hasDow = true;
    hasDate = true;
  }

  // 3) 相对日
  if (!hasDow) {
    if (t.indexOf('大后天') >= 0) {
      dayOffset = 3;
      hasDate = true;
    } else if (t.indexOf('后天') >= 0) {
      dayOffset = 2;
      hasDate = true;
    } else if (t.indexOf('明天') >= 0 || t.indexOf('明晚') >= 0 || t.indexOf('明早') >= 0) {
      dayOffset = 1;
      hasDate = true;
    } else if (t.indexOf('今天') >= 0 || t.indexOf('今晚') >= 0 || t.indexOf('今早') >= 0) {
      dayOffset = 0;
      hasDate = true;
    }
  }

  // 4) X月X日 / X号
  if (!hasDow) {
    const md = t.match(/(\d{1,2})\s*月\s*(\d{1,2})\s*[日号]/);
    if (md) {
      const month = Number(md[1]);
      const day = Number(md[2]);
      if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
        const d = new Date(now);
        d.setHours(0, 0, 0, 0);
        d.setMonth(month - 1, day);
        if (d.getTime() < today.getTime()) {
          d.setFullYear(d.getFullYear() + 1);
        }
        dayOffset = Math.round((d.getTime() - today.getTime()) / (24 * 3600 * 1000));
        hasDate = true;
      }
    } else {
      const dm = t.match(/(\d{1,2})\s*天后/);
      if (dm) {
        dayOffset = Number(dm[1]);
        hasDate = true;
      }
    }
  }

  if (!hasDate && hour < 0) {
    return 0;
  }

  const result = new Date(today.getTime());
  if (hasDow) {
    result.setDate(result.getDate() + dowDelta);
  } else {
    result.setDate(result.getDate() + dayOffset);
  }
  const h = hour >= 0 ? hour : 19; // 无具体时刻时默认 19:00，回复里会明确写出，可再改
  result.setHours(h, minute, 0, 0);

  // 仅有时间没日期：今天已过则算明天
  if (!hasDate && hour >= 0 && result.getTime() <= now) {
    result.setDate(result.getDate() + 1);
  }
  // 说“周X”但该时刻已过且不是“下周X”：顺延到下周
  if (hasDow && !nextWeek && result.getTime() <= now) {
    result.setDate(result.getDate() + 7);
  }
  return result.getTime();
}

/** 本地意图识别 + 字段抽取 */
export function parseLocalInput(text: string, context: ApplicationRecord | null): ParsedInput {
  const t = text.trim();
  const parsed: ParsedInput = {
    action: 'chat',
    company: '',
    role: '',
    stage: '',
    eventType: '',
    eventAt: 0,
    note: ''
  };

  const isModify = /(改到|改成|改为|推迟到|推迟|提前到|提前|换到|调整到|调到|改期)/.test(t);
  const isQuery = /(这周|本周|最近|有什么|有哪些|进度|安排吗|多少场|待办|提醒我)/.test(t);
  const hasRecordWord = /(投了|投递|投的|笔试|测评|面试|offer|Offer|OC|挂了|凉了|感谢信|拿到|一面|二面|三面|HR面|hr面|终面|群面|初面)/.test(t);

  if (isModify) {
    parsed.action = 'modify';
  } else if (hasRecordWord) {
    parsed.action = 'add';
  } else if (isQuery) {
    parsed.action = 'query';
  }

  const ev = detectEventType(t);
  if (ev.length > 0) {
    parsed.eventType = ev;
  }

  if (parsed.action === 'add') {
    parsed.company = extractCompany(t);
    parsed.role = extractRole(t);
    parsed.eventAt = ev.length > 0 ? parseChineseTime(t) : 0;
    parsed.stage = ev.length > 0 ? stageForEvent(ev) : (AppStage.APPLIED as string);
    if (parsed.company.length === 0 && context !== null) {
      parsed.company = context.company;
      parsed.role = parsed.role.length > 0 ? parsed.role : context.role;
    }
  } else if (parsed.action === 'modify') {
    parsed.company = extractCompany(t);
    parsed.role = extractRole(t);
    parsed.eventAt = parseChineseTime(t);
    if (context !== null) {
      parsed.company = parsed.company.length > 0 ? parsed.company : context.company;
      parsed.role = parsed.role.length > 0 ? parsed.role : context.role;
      if (parsed.eventType.length === 0) {
        parsed.eventType = context.nextEventType;
      }
      parsed.stage = parsed.eventType.length > 0 ? stageForEvent(parsed.eventType) : (context.stage as string);
    } else if (parsed.eventType.length > 0) {
      parsed.stage = stageForEvent(parsed.eventType);
    }
  }
  return parsed;
}
