/**
 * Agent 相关数据结构：解析结果、规划结果、执行结果。
 */
import { ApplicationRecord } from './Application';

/** 意图解析结果（LLM 或本地规则产出，结构一致） */
export interface ParsedInput {
  /** add = 新增投递；modify = 修改已有投递；query = 查询安排；chat = 闲聊/未识别 */
  action: string;
  company: string;
  role: string;
  /** 阶段（AppStage 的值，空串 = 未提及） */
  stage: string;
  /** 事件类型：笔试 / 测评 / 一面 / 二面 / HR面 / Offer / 结束 / 面试（空串 = 未提及） */
  eventType: string;
  /** 事件时间戳（毫秒），0 = 未识别到时间 */
  eventAt: number;
  note: string;
}

/** 一条计划中的提醒 */
export interface ReminderPlanItem {
  /** 前一天 20:00 / 当天 18:00 / 前 1 小时 */
  label: string;
  triggerAt: number;
}

/** Agent 一次执行的产出（供结果卡片展示） */
export interface AgentOutcome {
  /** add / modify / query / unknown */
  action: string;
  /** 是否成功完成（查询也算成功） */
  ok: boolean;
  /** 是否降级到本地模板 */
  fallback: boolean;
  /** 卡片主标题（已执行的操作） */
  message: string;
  /** 次级说明（提醒计划 / 提示） */
  detail: string;
  /** 关联的投递记录（新增/修改后），查询类为 null */
  record: ApplicationRecord | null;
  /** 计划中的提醒（用于展示） */
  planned: ReminderPlanItem[];
  /** 软告警（例如提醒创建失败原因） */
  warnings: string[];
}
