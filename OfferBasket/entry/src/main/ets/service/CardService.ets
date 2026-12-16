/**
 * 服务卡片数据同步（Form Kit）：
 * - 记录/读取已添加的卡片 formId（Preferences，与卡片扩展共用）
 * - 把首页快照（本周场数 / 最近一场）推送给所有卡片
 * 应用数据变化（新增/改期/改阶段/删除）后由 ApplicationStore.persist 调用 pushCardUpdate。
 */
import { formProvider, formBindingData } from '@kit.FormKit';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { FORM_STORE_NAME, KEY_FORM_IDS } from '../common/Constants';

const DOMAIN: number = 0x0000;
const TAG: string = 'CardService';

export interface CardSnapshot {
  /** 本周（7 天内）安排场数 */
  weekCount: number;
  /** 投递总数 */
  totalCount: number;
  /** 是否有下一场 */
  hasNext: boolean;
  /** 「下一场」或「暂无安排」 */
  nextLabel: string;
  /** 最近一场文案，或引导语 */
  nextLine: string;
  /** 卡片右下角的更新提示 */
  updatedAt: string;
  /** 最近一场的投递 id（点击卡片直达详情；无安排时为空串） */
  nextId: string;
}

/** 组装卡片绑定数据（对象字段名与卡片 LocalStorageProp 一致） */
export function buildCardData(s: CardSnapshot): Record<string, Object> {
  const data: Record<string, Object> = {};
  data['weekCount'] = s.weekCount;
  data['totalCount'] = s.totalCount;
  data['hasNext'] = s.hasNext;
  data['nextLabel'] = s.nextLabel;
  data['nextLine'] = s.nextLine;
  data['updatedAt'] = s.updatedAt;
  data['nextId'] = s.nextId;
  return data;
}

/** 读取所有卡片 formId（失败返回空数组，不影响主流程） */
export async function readFormIds(context: common.Context): Promise<string[]> {
  try {
    const pref = await preferences.getPreferences(context, FORM_STORE_NAME);
    const raw = await pref.get(KEY_FORM_IDS, '[]');
    const text: string = typeof raw === 'string' ? raw : '[]';
    const arr = JSON.parse(text) as string[];
    if (!Array.isArray(arr)) {
      return [];
    }
    const out: string[] = [];
    for (let i = 0; i < arr.length; i++) {
      if (typeof arr[i] === 'string' && arr[i].length > 0) {
        out.push(arr[i]);
      }
    }
    return out;
  } catch (err) {
    hilog.warn(DOMAIN, TAG, 'readFormIds failed: %{public}s', JSON.stringify(err));
    return [];
  }
}

/** 新增/移除卡片 formId */
export async function saveFormId(context: common.Context, formId: string, add: boolean): Promise<void> {
  if (formId.length === 0) {
    return;
  }
  try {
    const pref = await preferences.getPreferences(context, FORM_STORE_NAME);
    const ids = await readFormIds(context);
    const next: string[] = [];
    for (let i = 0; i < ids.length; i++) {
      if (ids[i] !== formId) {
        next.push(ids[i]);
      }
    }
    if (add) {
      next.push(formId);
    }
    await pref.put(KEY_FORM_IDS, JSON.stringify(next));
    await pref.flush();
  } catch (err) {
    hilog.warn(DOMAIN, TAG, 'saveFormId failed: %{public}s', JSON.stringify(err));
  }
}

/** 把最新数据推送给所有卡片（单张失败不影响其它） */
export async function pushCardUpdate(context: common.Context, data: Record<string, Object>): Promise<void> {
  const ids = await readFormIds(context);
  for (let i = 0; i < ids.length; i++) {
    try {
      const binding: formBindingData.FormBindingData = formBindingData.createFormBindingData(data);
      await formProvider.updateForm(ids[i], binding);
    } catch (err) {
      // 卡片可能已被用户移除：忽略，下次 persist 会再尝试
      hilog.warn(DOMAIN, TAG, 'updateForm failed: %{public}s', JSON.stringify(err));
    }
  }
}
