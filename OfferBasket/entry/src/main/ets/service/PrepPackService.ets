/**
 * 面试准备包：5 个高频问题 + 3 个反问 + 自我介绍骨架。
 * - 有 API Key：调用 LLM 生成（结构化 JSON），失败/无 Key 用本地模板降级
 * - 结果写入 record.prepPack，由详情页展示与复制
 */
import { PrepPack, ApplicationRecord } from '../model/Application';
import { chatCompletion, ChatMessage, extractJsonObject } from './LlmClient';
import { settingsStore } from './SettingsStore';

interface RawPack {
  questions?: string[];
  reverseQuestions?: string[];
  selfIntro?: string;
}

function errText(err: Object): string {
  const e = err as Error;
  if (e && typeof e.message === 'string' && e.message.length > 0) {
    return e.message;
  }
  return '未知错误';
}

function cleanList(list: string[] | undefined, count: number): string[] {
  const out: string[] = [];
  if (!list) {
    return out;
  }
  for (let i = 0; i < list.length && out.length < count; i++) {
    const s = typeof list[i] === 'string' ? list[i].trim() : '';
    if (s.length > 0) {
      out.push(s);
    }
  }
  return out;
}

/** 按岗位关键词本地生成（无 LLM 时的保底内容，仍然针对该岗位） */
export function buildLocalPack(rec: ApplicationRecord): PrepPack {
  const role = rec.role.length > 0 ? rec.role : '该岗位';
  const company = rec.company;
  const questions: string[] = [];
  const reverse: string[] = [];

  if (role.indexOf('前端') >= 0 || role.indexOf('客户端') >= 0) {
    questions.push(
      `请做一个 1 分钟自我介绍，重点讲你做过的最像「${role}」的一个项目，以及你在里面的具体产出。`,
      '讲讲浏览器从输入 URL 到页面渲染完成的过程，你会在哪些环节做性能优化？',
      '状态管理（如 Redux / 状态机 / 鸿蒙 V2 状态管理）你怎么选型？遇到过什么坑？',
      '手写一道题：实现防抖 debounce，并说明为什么需要它。',
      '如果上线后用户反馈页面卡顿，你会怎么定位和排查？'
    );
  } else if (role.indexOf('测试') >= 0) {
    questions.push(
      `请做一个 1 分钟自我介绍，重点讲你为「${role}」做过的一次质量保障或测试实践。`,
      '给你一个登录功能，你会设计哪些测试用例？边界值怎么取？',
      '接口测试和 UI 自动化测试各自的适用场景是什么？',
      '发现一个偶现 Bug，开发说“我本地复现不了”，你会怎么推进？',
      '你怎么衡量一次测试是否充分？'
    );
  } else if (role.indexOf('产品') >= 0 || role.indexOf('运营') >= 0) {
    questions.push(
      `请做一个 1 分钟自我介绍，重点讲你为「${role}」做过的一个项目，以及你的具体贡献。`,
      '挑一个你常用的 App，说说它做得最好的一个功能和最该改的一个地方。',
      '如果给你一个新功能，你怎么判断它上线后是否成功？',
      '需求评审时研发说“做不了”，你会怎么处理？',
      '你怎么理解这份岗位的核心价值？'
    );
  } else if (role.indexOf('算法') >= 0 || role.indexOf('数据') >= 0) {
    questions.push(
      `请做一个 1 分钟自我介绍，重点讲你做过的最有代表性的一个数据/算法项目。`,
      '用一个具体例子说明过拟合是什么，以及你如何避免它。',
      '如果模型离线指标很好但线上效果差，你会从哪些方面排查？',
      '讲讲你熟悉的特征工程流程，以及你怎么判断特征是否有效。',
      '手撕一道基础题（如两数之和 / 反转链表），并说明复杂度。'
    );
  } else {
    questions.push(
      `请做一个 1 分钟自我介绍，重点讲你做过的最像「${role}」的一个项目，以及你在里面的具体产出。`,
      `为什么选择 ${company} 和${role}？你对这个岗位的日常工作是怎么理解的？`,
      '讲一次你在项目里遇到的最大困难，你当时怎么拆解并解决的？',
      '如果入职后第一周让你接手一个陌生模块，你会从哪里开始？',
      '你觉得自己目前最大的短板是什么？正在怎么补？'
    );
  }

  reverse.push(
    '这个岗位入职后前三个月，最希望新人先做成哪一件事？',
    '团队目前的研发/工作流程是怎样的？新人会配导师吗？',
    '这个岗位的考核标准是什么？做得好的同学通常有什么特点？'
  );

  const selfIntro = `【自我介绍骨架 · 60 秒】\n` +
    `1）我是谁：姓名 + 学校/专业 + 一句话定位（“我主要做 ${role} 方向”）。\n` +
    `2）做过什么：挑 1 个最相关的项目，用「背景 → 我负责什么 → 关键动作 → 结果数据」讲清楚。\n` +
    `3）为什么是${company}：说一个你关注的${company}产品或业务，再说明它和你的匹配点。\n` +
    `4）结尾：表达想加入的意愿，留一个愿意聊的钩子（“这段经历我可以再展开讲”）。\n` +
    `注意：控制在 60 秒内，多用数字，少用形容词。`;

  return {
    questions: questions,
    reverseQuestions: reverse,
    selfIntro: selfIntro,
    generatedAt: Date.now(),
    fallback: true
  };
}

async function generateWithLlm(rec: ApplicationRecord): Promise<PrepPack> {
  const cfg = settingsStore.config();
  const sys = '你是求职面试辅导教练。根据投递信息生成面试准备包，只输出 JSON 对象本身，不要解释、不要 markdown。' +
    '格式：{"questions":["5 个针对该岗位的高频面试题"],"reverseQuestions":["3 个适合反问面试官的问题"],"selfIntro":"一段 6 行以内的自我介绍骨架"}。' +
    '要求：问题要贴合岗位方向，口语化、不要太长；反问不要涉及薪资；自我介绍用“1）…2）…”分点，留占位符让求职者自己填。';
  const ctx = `公司：${rec.company}\n岗位：${rec.role.length > 0 ? rec.role : '未填写'}\n当前阶段：${rec.stage as string}\n` +
    `下一场：${rec.nextEventAt > 0 ? rec.nextEventType : '暂无'}\n备注：${rec.notes.length > 0 ? rec.notes : '无'}`;
  const messages: ChatMessage[] = [
    { role: 'system', content: sys },
    { role: 'user', content: ctx }
  ];
  const raw = await chatCompletion(cfg, messages);
  const jsonText = extractJsonObject(raw);
  if (jsonText.length === 0) {
    throw new Error('LLM 输出不是 JSON');
  }
  const data = JSON.parse(jsonText) as RawPack;
  const questions = cleanList(data.questions, 5);
  const reverse = cleanList(data.reverseQuestions, 3);
  const selfIntro = typeof data.selfIntro === 'string' ? data.selfIntro.trim() : '';
  if (questions.length === 0 || reverse.length === 0 || selfIntro.length === 0) {
    throw new Error('LLM 输出字段不完整');
  }
  return {
    questions: questions,
    reverseQuestions: reverse,
    selfIntro: selfIntro,
    generatedAt: Date.now(),
    fallback: false
  };
}

/**
 * 生成准备包：优先 LLM，失败自动降级本地模板。
 * 返回 { pack, warning }（warning 为空表示未降级）
 */
export async function generatePrepPack(rec: ApplicationRecord): Promise<PrepPackResult> {
  if (settingsStore.hasApiKey()) {
    try {
      const pack = await generateWithLlm(rec);
      return { pack: pack, warning: '' };
    } catch (err) {
      const pack = buildLocalPack(rec);
      return { pack: pack, warning: 'AI 生成失败（' + errText(err as Object) + '），已用本地模板' };
    }
  }
  const local = buildLocalPack(rec);
  return { pack: local, warning: '' };
}

export interface PrepPackResult {
  pack: PrepPack;
  warning: string;
}

/** 拼成可复制的纯文本 */
export function packToText(rec: ApplicationRecord, pack: PrepPack): string {
  const lines: string[] = [];
  lines.push(`【面试准备包】${rec.company} · ${rec.role.length > 0 ? rec.role : '岗位待补'}`);
  lines.push('');
  lines.push('一、高频问题');
  for (let i = 0; i < pack.questions.length; i++) {
    lines.push(`${i + 1}. ${pack.questions[i]}`);
  }
  lines.push('');
  lines.push('二、反问面试官');
  for (let i = 0; i < pack.reverseQuestions.length; i++) {
    lines.push(`${i + 1}. ${pack.reverseQuestions[i]}`);
  }
  lines.push('');
  lines.push('三、自我介绍骨架');
  lines.push(pack.selfIntro);
  return lines.join('\n');
}
