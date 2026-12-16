/**
 * 数据模型：投递记录（ApplicationRecord）及其子结构。
 * 说明：字段命名与「需求文档」一致；存储时 JSON 序列化到本机 Preferences。
 */

/** 投递阶段（状态流转） */
export enum AppStage {
  APPLIED = '投递',
  ASSESSMENT = '测评/笔试',
  FIRST = '一面',
  SECOND = '二面',
  HR = 'HR面',
  OFFER = 'Offer',
  ENDED = '结束'
}

/** 阶段顺序（用于时间轴与流转） */
export const STAGE_ORDER: AppStage[] = [
  AppStage.APPLIED,
  AppStage.ASSESSMENT,
  AppStage.FIRST,
  AppStage.SECOND,
  AppStage.HR,
  AppStage.OFFER,
  AppStage.ENDED
];

/** 阶段筛选项（「全部」另行处理） */
export function stageIndex(stage: AppStage): number {
  const idx = STAGE_ORDER.indexOf(stage);
  return idx < 0 ? 0 : idx;
}

/** 时间轴上的一个事件节点 */
export interface StageEvent {
  id: string;
  /** 投递 / 测评/笔试 / 一面 / 二面 / HR面 / Offer / 结束 / 备注 */
  type: string;
  at: number;
  note: string;
}

/** 一条已创建的系统提醒（用于改期/删除时撤销） */
export interface ReminderRef {
  id: number;
  /** 前一天 20:00 / 当天 18:00 / 前 1 小时 */
  label: string;
  triggerAt: number;
}

/** 面试准备包 */
export interface PrepPack {
  questions: string[];
  reverseQuestions: string[];
  selfIntro: string;
  generatedAt: number;
  /** true 表示由本地模板降级生成 */
  fallback: boolean;
}

/** 模拟面试单轮（一题一答一评） */
export interface MockTurn {
  question: string;
  answer: string;
  feedback: string;
  /** 1-10 分：结构 / 内容 / 表达 */
  structure: number;
  content: number;
  expression: number;
}

/** 一场模拟面试（固定 3 轮） */
export interface MockSession {
  id: string;
  createdAt: number;
  turns: MockTurn[];
  avgStructure: number;
  avgContent: number;
  avgExpression: number;
  summary: string;
  finished: boolean;
  fallback: boolean;
}

/** 一次完整投递记录 */
export interface ApplicationRecord {
  id: string;
  company: string;
  role: string;
  stage: AppStage;
  /** 投递时间 */
  appliedAt: number;
  /** 下一场笔试/面试时间；0 表示暂无 */
  nextEventAt: number;
  /** 下一场类型：笔试 / 一面 ... */
  nextEventType: string;
  notes: string;
  /** 阶段时间轴（时间正序） */
  events: StageEvent[];
  /** 已注册的系统提醒 */
  reminders: ReminderRef[];
  /** 面试准备包（null = 未生成） */
  prepPack: PrepPack | null;
  /** 历史模拟面试 */
  mockSessions: MockSession[];
  createdAt: number;
  updatedAt: number;
}

/** 本地生成短 ID（不依赖额外库） */
export function createId(prefix: string): string {
  const rand = Math.floor(Math.random() * 1000000).toString(36);
  return `${prefix}_${Date.now().toString(36)}_${rand}`;
}

/** 新建一条空白投递记录 */
export function newRecord(company: string, role: string, stage: AppStage = AppStage.APPLIED): ApplicationRecord {
  const now = Date.now();
  const record: ApplicationRecord = {
    id: createId('app'),
    company: company,
    role: role,
    stage: stage,
    appliedAt: now,
    nextEventAt: 0,
    nextEventType: '',
    notes: '',
    events: [{
      id: createId('ev'),
      type: AppStage.APPLIED as string,
      at: now,
      note: '投递'
    }],
    reminders: [],
    prepPack: null,
    mockSessions: [],
    createdAt: now,
    updatedAt: now
  };
  return record;
}

/** 深拷贝记录（避免直接改旧对象导致界面不刷新） */
export function cloneRecord(src: ApplicationRecord): ApplicationRecord {
  return JSON.parse(JSON.stringify(src)) as ApplicationRecord;
}

export interface StageCount {
  stage: AppStage;
  count: number;
}

/** 各阶段数量统计 */
export function countByStage(list: ApplicationRecord[]): StageCount[] {
  const result: StageCount[] = [];
  for (let i = 0; i < STAGE_ORDER.length; i++) {
    const s = STAGE_ORDER[i];
    let c = 0;
    for (let j = 0; j < list.length; j++) {
      if (list[j].stage === s) {
        c++;
      }
    }
    result.push({ stage: s, count: c });
  }
  return result;
}
