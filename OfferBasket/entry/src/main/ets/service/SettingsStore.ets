/**
 * LLM 配置本地存储（API Key 仅存本机，不上传、不写死在代码里）。
 */
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { DEFAULT_LLM_BASE_URL, DEFAULT_LLM_MODEL, KEY_SETTINGS, STORE_NAME } from '../common/Constants';

export interface LlmConfig {
  baseUrl: string;
  apiKey: string;
  model: string;
}

@ObservedV2
export class SettingsStore {
  @Trace baseUrl: string = DEFAULT_LLM_BASE_URL;
  @Trace apiKey: string = '';
  @Trace model: string = DEFAULT_LLM_MODEL;

  private pref: preferences.Preferences | null = null;

  async init(context: common.Context): Promise<void> {
    if (this.pref !== null) {
      return;
    }
    try {
      this.pref = await preferences.getPreferences(context, STORE_NAME);
      const raw = await this.pref.get(KEY_SETTINGS, '');
      if (typeof raw === 'string' && raw.length > 0) {
        const data = JSON.parse(raw) as LlmConfig;
        if (data && typeof data.baseUrl === 'string' && data.baseUrl.length > 0) {
          this.baseUrl = data.baseUrl;
        }
        if (data && typeof data.apiKey === 'string') {
          this.apiKey = data.apiKey;
        }
        if (data && typeof data.model === 'string' && data.model.length > 0) {
          this.model = data.model;
        }
      }
    } catch (e) {
      // 配置读取失败不影响主流程，走默认值（本地规则模式）
      this.baseUrl = DEFAULT_LLM_BASE_URL;
      this.apiKey = '';
      this.model = DEFAULT_LLM_MODEL;
    }
  }

  hasApiKey(): boolean {
    return this.apiKey.trim().length > 0;
  }

  config(): LlmConfig {
    const cfg: LlmConfig = {
      baseUrl: this.baseUrl.trim().length > 0 ? this.baseUrl.trim() : DEFAULT_LLM_BASE_URL,
      apiKey: this.apiKey.trim(),
      model: this.model.trim().length > 0 ? this.model.trim() : DEFAULT_LLM_MODEL
    };
    return cfg;
  }

  async save(): Promise<void> {
    if (this.pref === null) {
      return;
    }
    await this.pref.put(KEY_SETTINGS, JSON.stringify(this.config()));
    await this.pref.flush();
  }
}

export const settingsStore: SettingsStore = new SettingsStore();
