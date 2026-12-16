/**
 * 应用全局状态（V2）：投递记录的唯一数据源 + 本地持久化。
 * - @ObservedV2 + @Trace：applications 整体替换时触发界面刷新
 * - 存储：Preferences（JSON），键名与卡片 FormExtensionAbility 共用
 */
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ApplicationRecord, AppStage, cloneRecord } from '../model/Application';
import { KEY_APPLICATIONS, STORE_NAME } from '../common/Constants';
import { formatDateTime, isWithinDays } from '../common/DateUtil';
import { buildCardData, CardSnapshot, pushCardUpdate } from '../service/CardService';

const DOMAIN: number = 0x0000;
const TAG: string = 'AppStore';

@ObservedV2
export class AppStore {
  /** 全部投递记录（界面只读此字段） */
  @Trace applications: ApplicationRecord[] = [];

  private pref: preferences.Preferences | null = null;
  private initPromise: Promise<void> | null = null;
  private ctx: common.Context | null = null;

  /** 初始化：只执行一次；并发调用共享同一个 Promise */
  init(context: common.Context): Promise<void> {
    if (this.initPromise !== null) {
      return this.initPromise;
    }
    this.initPromise = this.doInit(context);
    return this.initPromise;
  }

  private async doInit(context: common.Context): Promise<void> {
    this.ctx = context;
    try {
      this.pref = await preferences.getPreferences(context, STORE_NAME);
      const raw = await this.pref.get(KEY_APPLICATIONS, '[]');
      const text: string = typeof raw === 'string' ? raw : '[]';
      const parsed = JSON.parse(text) as ApplicationRecord[];
      this.applications = this.normalize(parsed);
      this.sortDefault();
      this.syncCard();
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'init store failed: %{public}s', JSON.stringify(err));
      this.applications = [];
    }
  }

  /** 兼容旧数据 / 异常数据：补齐缺失字段，过滤非法项 */
  private normalize(list: ApplicationRecord[]): ApplicationRecord[] {
    if (!Array.isArray(list)) {
      return [];
    }
    const out: ApplicationRecord[] = [];
    for (let i = 0; i < list.length; i++) {
      const it = list[i];
      if (!it || typeof it.id !== 'string' || typeof it.company !== 'string') {
        continue;
      }
      if (!it.events) {
        it.events = [];
      }
      if (!it.reminders) {
        it.reminders = [];
      }
      if (!it.mockSessions) {
        it.mockSessions = [];
      }
      if (it.prepPack === undefined) {
        it.prepPack = null;
      }
      if (!it.stage) {
        it.stage = AppStage.APPLIED;
      }
      out.push(it);
    }
    return out;
  }

  private sortDefault(): void {
    const arr = this.applications.slice();
    arr.sort((a: ApplicationRecord, b: ApplicationRecord) => b.updatedAt - a.updatedAt);
    this.applications = arr;
  }

  async persist(): Promise<void> {
    if (this.pref === null) {
      return;
    }
    try {
      await this.pref.put(KEY_APPLICATIONS, JSON.stringify(this.applications));
      await this.pref.flush();
      this.syncCard();
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'persist failed: %{public}s', JSON.stringify(err));
      throw new Error('保存失败，请重试');
    }
  }

  /** 桌面服务卡片快照（本周场数 + 最近一场） */
  cardSnapshot(): CardSnapshot {
    const next = this.nextOne();
    if (next === undefined) {
      return {
        weekCount: this.weekCount(),
        totalCount: this.applications.length,
        hasNext: false,
        nextLabel: '暂无待办',
        nextLine: '说一句就记下一条投递',
        updatedAt: '桌面卡片',
        nextId: ''
      };
    }
    return {
      weekCount: this.weekCount(),
      totalCount: this.applications.length,
      hasNext: true,
      nextLabel: '下一场 · ' + next.nextEventType,
      nextLine: `${formatDateTime(next.nextEventAt)} · ${next.company}`,
      updatedAt: '已同步',
      nextId: next.id
    };
  }

  /** 数据变化后刷新所有桌面卡片（失败不影响存储） */
  private syncCard(): void {
    if (this.ctx === null) {
      return;
    }
    const ctx = this.ctx;
    pushCardUpdate(ctx, buildCardData(this.cardSnapshot())).catch((err: Object) => {
      hilog.warn(DOMAIN, TAG, 'push card update failed: %{public}s', JSON.stringify(err));
    });
  }

  getById(id: string): ApplicationRecord | undefined {
    for (let i = 0; i < this.applications.length; i++) {
      if (this.applications[i].id === id) {
        return this.applications[i];
      }
    }
    return undefined;
  }

  async add(record: ApplicationRecord): Promise<void> {
    const next = this.applications.filter((x: ApplicationRecord) => x.id !== record.id);
    next.unshift(record);
    this.applications = next;
    await this.persist();
  }

  /** 用新对象替换同 id 记录（调用方先 clone 再改字段） */
  async update(record: ApplicationRecord): Promise<void> {
    record.updatedAt = Date.now();
    this.applications = this.applications.map((x: ApplicationRecord) => x.id === record.id ? record : x);
    await this.persist();
  }

  async remove(id: string): Promise<void> {
    this.applications = this.applications.filter((x: ApplicationRecord) => x.id !== id);
    await this.persist();
  }

  /** 更新「下一场笔试/面试」并同步更新阶段事件（不落库，调用方随后 update） */
  applyEvent(record: ApplicationRecord, eventType: string, at: number, note: string): ApplicationRecord {
    const rec = cloneRecord(record);
    rec.nextEventType = eventType;
    rec.nextEventAt = at;
    rec.events.push({
      id: 'ev_' + Date.now().toString(36) + '_' + Math.floor(Math.random() * 100000).toString(36),
      type: eventType,
      at: at,
      note: note
    });
    return rec;
  }

  /** 即将到来的安排（按时间升序）：nextEventAt > 0 且未结束 */
  upcoming(limit: number = 0): ApplicationRecord[] {
    const now = Date.now();
    const arr = this.applications.filter((a: ApplicationRecord) =>
      a.nextEventAt > 0 && a.stage !== AppStage.ENDED && a.nextEventAt >= now - 2 * 60 * 60 * 1000);
    arr.sort((a: ApplicationRecord, b: ApplicationRecord) => a.nextEventAt - b.nextEventAt);
    return limit > 0 ? arr.slice(0, limit) : arr;
  }

  /** 最近一场安排（卡片 / 卡片提示用） */
  nextOne(): ApplicationRecord | undefined {
    const list = this.upcoming(1);
    return list.length > 0 ? list[0] : undefined;
  }

  /** 本周（7 天内）安排数量 */
  weekCount(): number {
    const now = Date.now();
    let n = 0;
    for (let i = 0; i < this.applications.length; i++) {
      const a = this.applications[i];
      if (a.nextEventAt > 0 && a.stage !== AppStage.ENDED && isWithinDays(a.nextEventAt, 7, now)) {
        n++;
      }
    }
    return n;
  }

  /** 本周安排列表 */
  weekList(): ApplicationRecord[] {
    const now = Date.now();
    return this.upcoming().filter((a: ApplicationRecord) => isWithinDays(a.nextEventAt, 7, now));
  }
}

/** 全局单例 */
export const appStore: AppStore = new AppStore();
