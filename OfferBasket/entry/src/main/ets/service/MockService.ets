/**
 * 轻量模拟面试（3 题）：题目来源（准备包）、逐题点评（LLM 优先 / 本地规则兜底）、综合报告。
 */
import { ApplicationRecord, MockSession, MockTurn } from '../model/Application';
import { chatCompletion, ChatMessage, extractJsonObject } from './LlmClient';
import { settingsStore } from './SettingsStore';
import { buildLocalPack } from './PrepPackService';

export interface MockEval {
  feedback: string;
  /** 1-10 分：结构清晰度 */
  structure: number;
  /** 1-10 分：内容切题与含金量 */
  content: number;
  /** 1-10 分：表达与节奏 */
  expression: number;
  fallback: boolean;
}

interface RawEval {
  feedback?: string;
  structure?: number;
  content?: number;
  expression?: number;
}

/** 三题来源：优先准备包前 3 题，否则用本地模板题（保证至少 3 题） */
export function questionsFor(rec: ApplicationRecord): string[] {
  const out: string[] = [];
  if (rec.prepPack !== null) {
    for (let i = 0; i < rec.prepPack.questions.length && out.length < 3; i++) {
      out.push(rec.prepPack.questions[i]);
    }
  }
  if (out.length < 3) {
    const local = buildLocalPack(rec).questions;
    for (let i = 0; i < local.length && out.length < 3; i++) {
      if (out.indexOf(local[i]) < 0) {
        out.push(local[i]);
      }
    }
  }
  return out;
}

function clampScore(n: number): number {
  if (isNaN(n)) {
    return 5;
  }
  const v = Math.round(n);
  return v < 1 ? 1 : (v > 10 ? 10 : v);
}

function countMatches(text: string, re: RegExp): number {
  const m = text.match(re);
  return m ? m.length : 0;
}

/** 本地规则点评（无 Key / LLM 失败时保底，仍按三个维度打分并给出可改建议） */
export function localEvaluate(question: string, answer: string): MockEval {
  const text = answer.trim();
  const len = text.length;

  const structWords = countMatches(text, /(首先|其次|然后|最后|第一|第二|第三|一是|二是|背景|负责|结果)/g);
  const numbers = countMatches(text, /(\d+%|\d+ 倍|\d+ 个|\d+ 人|\d+ 天|\d+ 小时|\d+\+)/g);
  const actionWords = countMatches(text, /(我负责|我设计|我实现|我优化|我推动|排查|拆解|上线|复盘)/g);
  const filler = countMatches(text, /(嗯|那个|然后就是|差不多吧|就这样|不知道)/g);

  let structure: number = 5;
  structure += structWords >= 3 ? 3 : (structWords >= 1 ? 2 : 0);
  structure += len >= 120 ? 1 : 0;
  structure += len >= 240 ? 1 : 0;
  structure += numbers > 0 ? 1 : 0;
  structure -= filler > 0 ? 1 : 0;
  structure = clampScore(structure);

  let content: number = 5;
  content += len >= 60 ? 1 : 0;
  content += len >= 140 ? 1 : 0;
  content += actionWords > 0 ? 1 : 0;
  content += numbers > 0 ? 1 : 0;
  content += filler > 0 ? -1 : 0;
  if (len < 20) {
    content = 2;
  }
  content = clampScore(content);

  let expression: number = 5;
  expression += len >= 40 ? 1 : 0;
  expression += len >= 100 ? 1 : 0;
  expression += len <= 500 ? 1 : 0;
  expression += filler > 0 ? -2 : 0;
  if (len < 15) {
    expression = 2;
  }
  expression = clampScore(expression);

  const good: string[] = [];
  const improve: string[] = [];
  if (len < 40) {
    improve.push('回答太短，至少补充「背景 + 你做了什么 + 结果」三层信息');
  }
  if (structWords >= 2) {
    good.push('有分点的结构感');
  } else {
    improve.push('用“第一/第二/最后”把回答分成 2–3 层，听起来更稳');
  }
  if (numbers > 0) {
    good.push('给出了可量化的结果');
  } else {
    improve.push('补一个数字（耗时下降 %、覆盖人数、通过率等），可信度会明显提升');
  }
  if (actionWords > 0) {
    good.push('讲清了自己的动作');
  } else {
    improve.push('多说“我负责/我实现/我优化”，避免只用“我们”');
  }
  if (filler > 0) {
    improve.push('减少“嗯、那个、差不多”这类口头词，卡住就停半秒再答');
  }
  const headline = `针对这道题（${question.substring(0, 14)}…）：`;
  const feedback = headline + (good.length > 0 ? `亮点：${good.join('；')}。` : '') +
    (improve.length > 0 ? `改进：${improve.join('；')}。` : '整体已比较完整，保持节奏即可。');
  return {
    feedback: feedback,
    structure: structure,
    content: content,
    expression: expression,
    fallback: true
  };
}

async function llmEvaluate(rec: ApplicationRecord, question: string, answer: string): Promise<MockEval> {
  const cfg = settingsStore.config();
  const sys = '你是严格但友善的模拟面试官。对候选人的单题回答做点评，只输出 JSON 对象本身，不要解释、不要 markdown。' +
    '格式：{"feedback":"80 字以内点评：一个亮点 + 一个最关键改进 + 一句示范说法","structure":1-10整数,"content":1-10整数,"expression":1-10整数}。' +
    '评分标准：structure=结构清晰度（是否分点、有头有尾）；content=内容切题与含金量（是否有具体动作、数字、技术细节）；expression=表达与节奏（是否精炼、有无口头词）。' +
    '不要因为回答短就一律给低分，但要真实；不要编造候选人没说过的经历。';
  const user = `岗位：${rec.role.length > 0 ? rec.role : '未填写'}（${rec.company}）\n面试题：${question}\n候选人回答：${answer}`;
  const messages: ChatMessage[] = [
    { role: 'system', content: sys },
    { role: 'user', content: user }
  ];
  const raw = await chatCompletion(cfg, messages);
  const jsonText = extractJsonObject(raw);
  if (jsonText.length === 0) {
    throw new Error('LLM 输出不是 JSON');
  }
  const data = JSON.parse(jsonText) as RawEval;
  const feedback = typeof data.feedback === 'string' ? data.feedback.trim() : '';
  if (feedback.length === 0) {
    throw new Error('LLM 点评为空');
  }
  return {
    feedback: feedback,
    structure: clampScore(typeof data.structure === 'number' ? data.structure : 5),
    content: clampScore(typeof data.content === 'number' ? data.content : 5),
    expression: clampScore(typeof data.expression === 'number' ? data.expression : 5),
    fallback: false
  };
}

/** 单题点评：优先 LLM，失败降级本地规则 */
export async function evaluateAnswer(rec: ApplicationRecord, question: string, answer: string): Promise<MockEval> {
  if (settingsStore.hasApiKey()) {
    try {
      return await llmEvaluate(rec, question, answer);
    } catch (err) {
      return localEvaluate(question, answer);
    }
  }
  return localEvaluate(question, answer);
}

function avg(value: number[]): number {
  if (value.length === 0) {
    return 0;
  }
  let s = 0;
  for (let i = 0; i < value.length; i++) {
    s += value[i];
  }
  return Math.round((s / value.length) * 10) / 10;
}

/** 根据 3 题得分汇总综合报告 */
export function summarize(turns: MockTurn[]): MockSession {
  const st: number[] = [];
  const ct: number[] = [];
  const ex: number[] = [];
  for (let i = 0; i < turns.length; i++) {
    st.push(turns[i].structure);
    ct.push(turns[i].content);
    ex.push(turns[i].expression);
  }
  const aS = avg(st);
  const aC = avg(ct);
  const aE = avg(ex);
  const overall = Math.round(((aS + aC + aE) / 3) * 10) / 10;
  let advice = '保持现在的答题结构，面试前把自我介绍再压缩到 60 秒内。';
  if (aS <= aC && aS <= aE) {
    advice = '最该补的是结构：每题先说结论，再用“第一/第二/最后”展开，控制在 90 秒内。';
  } else if (aC <= aS && aC <= aE) {
    advice = '最该补的是内容：每个回答至少放一个具体动作 + 一个数字结果（规模/耗时/提升）。';
  } else {
    advice = '最该补的是表达：先录音自己听一遍，去掉口头词，把句子说短。';
  }
  const summary = `综合 ${overall.toFixed(1)} 分（结构 ${aS.toFixed(1)} / 内容 ${aC.toFixed(1)} / 表达 ${aE.toFixed(1)}）。${advice}`;
  const session: MockSession = {
    id: 'mock_' + Date.now().toString(36) + '_' + Math.floor(Math.random() * 100000).toString(36),
    createdAt: Date.now(),
    turns: turns,
    avgStructure: aS,
    avgContent: aC,
    avgExpression: aE,
    summary: summary,
    finished: true,
    fallback: true
  };
  let anyLlm = false;
  for (let i = 0; i < turns.length; i++) {
    if (turns[i].feedback.length > 0 && turns[i].feedback.indexOf('针对这道题') < 0) {
      anyLlm = true;
    }
  }
  session.fallback = !anyLlm;
  return session;
}
