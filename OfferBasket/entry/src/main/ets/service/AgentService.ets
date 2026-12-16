/**
 * Agent 编排：意图识别 → 规划 → 工具调用 → 结果呈现。
 *
 * 一次 execute() 的链路：
 *   1. 意图识别：有 API Key 走 LLM 结构化抽取，失败/无 Key 走本地规则（LocalParser）
 *   2. 规划：根据解析出的时间点，计算提醒计划（ReminderPlanner）
 *   3. 工具调用：写档案（AppStore）→ 发布/重排系统提醒（ReminderService）
 *   4. 结果呈现：返回 AgentOutcome，由页面以「结果卡片」展示
 */
import { AgentOutcome, ParsedInput, ReminderPlanItem } from '../model/Agent';
import {
  ApplicationRecord,
  AppStage,
  STAGE_ORDER,
  cloneRecord,
  createId,
  newRecord,
  stageIndex
} from '../model/Application';
import { appStore } from '../store/ApplicationStore';
import { settingsStore } from './SettingsStore';
import { chatCompletion, ChatMessage, extractJsonObject } from './LlmClient';
import { parseLocalInput, stageForEvent } from './LocalParser';
import { planReminders } from './ReminderPlanner';
import { syncReminders } from './ReminderService';
import { formatFull } from '../common/DateUtil';

interface LlmRawParsed {
  action?: string;
  company?: string;
  role?: string;
  stage?: string;
  eventType?: string;
  eventTime?: string;
  note?: string;
}

function pad2(n: number): string {
  return n < 10 ? '0' + n.toString() : n.toString();
}

function errText(err: Object): string {
  const e = err as Error;
  if (e && typeof e.message === 'string' && e.message.length > 0) {
    return e.message;
  }
  return '未知错误';
}

function pushAll(target: string[], items: string[]): void {
  for (let i = 0; i < items.length; i++) {
    target.push(items[i]);
  }
}

/** 把 “YYYY-MM-DD HH:mm” 转时间戳；无时刻按 19:00 */
function parseDateTimeText(s: string): number {
  const m = s.match(/(\d{4})[-\/](\d{1,2})[-\/](\d{1,2})(?:[ T](\d{1,2})[:：](\d{1,2}))?/);
  if (!m) {
    return 0;
  }
  const year = Number(m[1]);
  const month = Number(m[2]);
  const day = Number(m[3]);
  const hour = m[4] ? Number(m[4]) : 19;
  const minute = m[5] ? Number(m[5]) : 0;
  if (month < 1 || month > 12 || day < 1 || day > 31 || hour > 23 || minute > 59) {
    return 0;
  }
  const d = new Date(year, month - 1, day, hour, minute, 0, 0);
  return d.getTime();
}

function normalizeAction(a: string): string {
  if (a === 'add' || a === 'modify' || a === 'query' || a === 'chat') {
    return a;
  }
  return '';
}

function normalizeStage(s: string): string {
  for (let i = 0; i < STAGE_ORDER.length; i++) {
    if ((STAGE_ORDER[i] as string) === s) {
      return s;
    }
  }
  return '';
}

function toStage(s: string): AppStage {
  for (let i = 0; i < STAGE_ORDER.length; i++) {
    if ((STAGE_ORDER[i] as string) === s) {
      return STAGE_ORDER[i];
    }
  }
  return AppStage.APPLIED;
}

/** LLM 结构化解析（失败抛错，由 execute 捕获并降级） */
async function parseWithLlm(text: string, context: ApplicationRecord | null): Promise<ParsedInput> {
  const cfg = settingsStore.config();
  const now = new Date();
  const week = ['日', '一', '二', '三', '四', '五', '六'];
  const nowText = `${now.getFullYear()}-${pad2(now.getMonth() + 1)}-${pad2(now.getDate())} ${pad2(now.getHours())}:${pad2(now.getMinutes())} 星期${week[now.getDay()]}`;

  let ctxText = '无（这是新录入）';
  if (context !== null) {
    const ev = context.nextEventAt > 0 ? `${context.nextEventType} ${formatFull(context.nextEventAt)}` : '暂无';
    ctxText = `公司=${context.company}，岗位=${context.role}，阶段=${context.stage as string}，下一场=${ev}`;
  }

  const sys = '你是求职投递管家「Offer 鱼篓」里的信息抽取助手。把用户的一句话转成 JSON，只输出 JSON 对象本身，不要解释、不要 markdown 代码块。' +
    '字段固定为：{"action":"add|modify|query|chat","company":"","role":"","stage":"投递|测评/笔试|一面|二面|HR面|Offer|结束 或空串","eventType":"笔试|测评|一面|二面|HR面|Offer|结束|面试 或空串","eventTime":"YYYY-MM-DD HH:mm 或空串","note":""}。' +
    '规则：新增投递 action=add；调整已有投递的时间/阶段 action=modify；询问安排 action=query；闲聊或与求职无关 action=chat。' +
    '时间必须结合“当前时间”换算成绝对日期；用户没说明具体时刻时默认 19:00；完全没提到时间则 eventTime 留空。不要编造用户没说的公司或岗位，拿不准就留空串。';

  const user = `当前时间：${nowText}\n已有上下文：${ctxText}\n用户输入：${text}`;
  const messages: ChatMessage[] = [
    { role: 'system', content: sys },
    { role: 'user', content: user }
  ];
  const raw = await chatCompletion(cfg, messages);
  const jsonText = extractJsonObject(raw);
  if (jsonText.length === 0) {
    throw new Error('LLM 输出不是 JSON');
  }
  const data = JSON.parse(jsonText) as LlmRawParsed;
  const action = normalizeAction(typeof data.action === 'string' ? data.action.trim() : '');
  if (action.length === 0) {
    throw new Error('LLM 输出的 action 不合法');
  }
  const parsed: ParsedInput = {
    action: action,
    company: typeof data.company === 'string' ? data.company.trim() : '',
    role: typeof data.role === 'string' ? data.role.trim() : '',
    stage: normalizeStage(typeof data.stage === 'string' ? data.stage.trim() : ''),
    eventType: typeof data.eventType === 'string' ? data.eventType.trim() : '',
    eventAt: typeof data.eventTime === 'string' ? parseDateTimeText(data.eventTime) : 0,
    note: typeof data.note === 'string' ? data.note.trim() : ''
  };
  // 修改类补齐上下文
  if (parsed.action === 'modify' && context !== null) {
    if (parsed.company.length === 0) {
      parsed.company = context.company;
    }
    if (parsed.role.length === 0) {
      parsed.role = context.role;
    }
    if (parsed.eventType.length === 0) {
      parsed.eventType = context.nextEventType;
    }
  }
  return parsed;
}

/** 把提醒计划 + 同步结果描述成一句人话 */
function describePlan(planned: ReminderPlanItem[], createdCount: number, syncWarnings: string[]): string {
  if (planned.length === 0) {
    return '没有可用的未来时间点，未创建提醒。';
  }
  const labels: string[] = [];
  for (let i = 0; i < planned.length; i++) {
    labels.push(planned[i].label);
  }
  let s = `已排 ${createdCount}/${planned.length} 个系统提醒（${labels.join(' / ')}）`;
  if (syncWarnings.length > 0) {
    s += `；部分失败：${syncWarnings[0]}`;
  }
  return s;
}

function findTargetByCompany(company: string): ApplicationRecord | undefined {
  const key = company.trim();
  if (key.length === 0) {
    return undefined;
  }
  let hit: ApplicationRecord | undefined = undefined;
  for (let i = 0; i < appStore.applications.length; i++) {
    const a = appStore.applications[i];
    const matched = a.company === key || a.company.indexOf(key) >= 0 || key.indexOf(a.company) >= 0;
    if (matched) {
      if (hit === undefined || a.updatedAt > hit.updatedAt) {
        hit = a;
      }
    }
  }
  return hit;
}

function buildQueryOutcome(fallback: boolean, warnings: string[]): AgentOutcome {
  const total = appStore.applications.length;
  if (total === 0) {
    return {
      action: 'query',
      ok: true,
      fallback: fallback,
      message: '还没有投递记录',
      detail: '说一句“今天投了美团后端，周五 19 点笔试”就能建档并自动排提醒',
      record: null,
      planned: [],
      warnings: warnings
    };
  }
  const upcoming = appStore.upcoming(3);
  const week = appStore.weekCount();
  let detail = '暂无待办安排。';
  if (upcoming.length > 0) {
    const parts: string[] = [];
    for (let i = 0; i < upcoming.length; i++) {
      const a = upcoming[i];
      parts.push(`${formatFull(a.nextEventAt)} ${a.company} · ${a.nextEventType}`);
    }
    detail = parts.join('；');
  }
  return {
    action: 'query',
    ok: true,
    fallback: fallback,
    message: `本周 ${week} 场安排 · 共 ${total} 条投递`,
    detail: detail,
    record: null,
    planned: [],
    warnings: warnings
  };
}

async function handleAdd(parsed: ParsedInput, fallback: boolean, warnings: string[]): Promise<AgentOutcome> {
  if (parsed.company.length === 0) {
    return {
      action: 'add',
      ok: false,
      fallback: fallback,
      message: '没识别到公司名称',
      detail: '换种说法试试：“今天投了美团后端，周五 19 点笔试”',
      record: null,
      planned: [],
      warnings: warnings
    };
  }
  const stage: AppStage = parsed.stage.length > 0 ? toStage(parsed.stage) : AppStage.APPLIED;
  const rec: ApplicationRecord = newRecord(parsed.company, parsed.role, stage);
  if (parsed.note.length > 0) {
    rec.notes = parsed.note;
  }
  if (parsed.eventAt > 0 && parsed.eventType.length > 0) {
    rec.nextEventAt = parsed.eventAt;
    rec.nextEventType = parsed.eventType;
    rec.events.push({
      id: createId('ev'),
      type: parsed.eventType,
      at: parsed.eventAt,
      note: '约定' + parsed.eventType
    });
  }

  // 工具调用 1：写入本地档案
  await appStore.add(rec);

  // 工具调用 2：规划并发布系统提醒
  const sync = await syncReminders(rec);
  pushAll(warnings, sync.warnings);
  rec.reminders = sync.reminders;
  if (sync.reminders.length > 0 || sync.warnings.length > 0) {
    await appStore.update(rec);
  }

  const planned = planReminders(rec.nextEventAt);
  const roleText = rec.role.length > 0 ? rec.role : '岗位待补';
  const message = `已建档：${rec.company} · ${roleText}（${rec.stage as string}）`;
  let detail = '';
  if (rec.nextEventAt > 0) {
    detail = `下一场：${rec.nextEventType} ${formatFull(rec.nextEventAt)}。` + describePlan(planned, sync.reminders.length, sync.warnings);
  } else {
    detail = '未识别到具体时间，先建档；在详情页补上时间后可自动排提醒。';
  }
  return {
    action: 'add',
    ok: true,
    fallback: fallback,
    message: message,
    detail: detail,
    record: rec,
    planned: planned,
    warnings: warnings
  };
}

async function handleModify(parsed: ParsedInput, contextRecord: ApplicationRecord | null,
  fallback: boolean, warnings: string[]): Promise<AgentOutcome> {
  let target: ApplicationRecord | undefined = undefined;
  if (contextRecord !== null) {
    const fresh = appStore.getById(contextRecord.id);
    target = fresh !== undefined ? fresh : contextRecord;
  } else {
    target = findTargetByCompany(parsed.company);
  }
  if (target === undefined) {
    return {
      action: 'modify',
      ok: false,
      fallback: fallback,
      message: '没找到要修改的投递',
      detail: '先打开对应投递的详情页再说“笔试改到周六 10 点”，或带上公司名：“美团的笔试改到周六 10 点”',
      record: null,
      planned: [],
      warnings: warnings
    };
  }

  const rec: ApplicationRecord = cloneRecord(target);
  let changed = false;

  // 1) 时间 / 事件类型变更
  if (parsed.eventAt > 0) {
    let newType = parsed.eventType;
    if (newType.length === 0) {
      newType = rec.nextEventType.length > 0 ? rec.nextEventType : '面试';
    }
    rec.nextEventAt = parsed.eventAt;
    rec.nextEventType = newType;
    rec.events.push({
      id: createId('ev'),
      type: newType,
      at: parsed.eventAt,
      note: '改期'
    });
    changed = true;
  }

  // 2) 阶段推进（只前进，不回退）
  let stageCandidate = parsed.stage;
  if (stageCandidate.length === 0 && parsed.eventType.length > 0) {
    stageCandidate = stageForEvent(parsed.eventType);
  }
  if (stageCandidate.length > 0) {
    const nextStage = toStage(stageCandidate);
    if (stageIndex(nextStage) > stageIndex(rec.stage)) {
      rec.stage = nextStage;
      changed = true;
    }
  }

  // 3) 公司 / 岗位纠正
  if (parsed.company.length > 0 && parsed.company !== rec.company) {
    rec.company = parsed.company;
    changed = true;
  }
  if (parsed.role.length > 0 && parsed.role !== rec.role) {
    rec.role = parsed.role;
    changed = true;
  }

  if (!changed) {
    return {
      action: 'modify',
      ok: false,
      fallback: fallback,
      message: '没听出要修改什么',
      detail: '试试：“笔试改到周六 10 点”或“一面改到明天下午 3 点”',
      record: null,
      planned: [],
      warnings: warnings
    };
  }

  // 工具调用 1：写回档案
  await appStore.update(rec);

  // 工具调用 2：撤销旧提醒并按新时间重排
  const sync = await syncReminders(rec);
  pushAll(warnings, sync.warnings);
  rec.reminders = sync.reminders;
  if (sync.reminders.length > 0 || sync.warnings.length > 0) {
    await appStore.update(rec);
  }

  const planned = planReminders(rec.nextEventAt);
  const message = `已修改：${rec.company} · ${rec.role.length > 0 ? rec.role : '岗位待补'}`;
  let detail = '';
  if (rec.nextEventAt > 0) {
    detail = `已改为：${rec.nextEventType} ${formatFull(rec.nextEventAt)}。` +
      describePlan(planned, sync.reminders.length, sync.warnings);
  } else {
    detail = `已更新，当前阶段：${rec.stage as string}`;
  }
  return {
    action: 'modify',
    ok: true,
    fallback: fallback,
    message: message,
    detail: detail,
    record: rec,
    planned: planned,
    warnings: warnings
  };
}

/**
 * 手动表单建档入口（不经 LLM）：与一句话录入共用同一条「写档案 → 排提醒 → 结果卡片」链路。
 */
export async function createManual(company: string, role: string, stage: AppStage,
  eventType: string, eventAt: number, note: string): Promise<AgentOutcome> {
  const parsed: ParsedInput = {
    action: 'add',
    company: company.trim(),
    role: role.trim(),
    stage: stage as string,
    eventType: eventAt > 0 ? eventType : '',
    eventAt: eventAt > 0 ? eventAt : 0,
    note: note.trim()
  };
  return await handleAdd(parsed, false, []);
}

/**
 * 主入口：对一句话执行完整的 Agent 链路。
 * @param text 用户输入
 * @param contextRecord 当前打开的投递（详情页内多轮修改时传入；首页录入传 null）
 */
export async function execute(text: string, contextRecord: ApplicationRecord | null = null): Promise<AgentOutcome> {
  const trimmed = text.trim();
  const warnings: string[] = [];
  let fallback = false;

  if (trimmed.length === 0) {
    return {
      action: 'chat',
      ok: false,
      fallback: false,
      message: '先输入一句话',
      detail: '例如：“今天投了美团后端，周五 19 点笔试”',
      record: null,
      planned: [],
      warnings: warnings
    };
  }

  let parsed: ParsedInput;
  if (settingsStore.hasApiKey()) {
    try {
      parsed = await parseWithLlm(trimmed, contextRecord);
    } catch (err) {
      fallback = true;
      warnings.push('AI 解析暂不可用（' + errText(err as Object) + '），已切换本地规则');
      parsed = parseLocalInput(trimmed, contextRecord);
    }
  } else {
    fallback = true;
    parsed = parseLocalInput(trimmed, contextRecord);
  }

  if (parsed.action === 'query') {
    return buildQueryOutcome(fallback, warnings);
  }
  if (parsed.action === 'add') {
    return await handleAdd(parsed, fallback, warnings);
  }
  if (parsed.action === 'modify') {
    return await handleModify(parsed, contextRecord, fallback, warnings);
  }
  return {
    action: 'chat',
    ok: false,
    fallback: fallback,
    message: '这句话我没太听懂',
    detail: '可以这样说：“今天投了美团后端，周五 19 点笔试”，或者“笔试改到周六 10 点”',
    record: null,
    planned: [],
    warnings: warnings
  };
}
