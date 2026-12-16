/**
 * 全局常量：存储键、LLM 默认配置、提醒规则。
 * 说明：卡片（FormExtensionAbility）读取同一份 Preferences，所以键名必须一致。
 */
export const STORE_NAME: string = 'offer_basket_store';
export const KEY_APPLICATIONS: string = 'applications';
export const KEY_SETTINGS: string = 'settings';

/** 服务卡片：记录已添加的卡片 formId（与卡片 FormExtensionAbility 共用） */
export const FORM_STORE_NAME: string = 'offer_basket_forms';
export const KEY_FORM_IDS: string = 'form_ids';

/** 通知点击直达：待消费的投递 id（AppStorage 键） */
export const PENDING_APP_ID_KEY: string = 'pendingApplicationId';
/** eventHub 事件：卡片/通知点击后直达详情的投递 id（应用在前台时由 Index 直接接收） */
export const EVENT_PENDING_APP: string = 'pendingAppId';

export const APP_NAME: string = 'Offer 鱼篓';

/** LLM 配置默认值（API Key 由用户在「设置」页自行填写，仅存本机） */
export const DEFAULT_LLM_BASE_URL: string = 'https://api.deepseek.com';
export const DEFAULT_LLM_MODEL: string = 'deepseek-chat';
export const LLM_CONNECT_TIMEOUT_MS: number = 10000;
export const LLM_READ_TIMEOUT_MS: number = 20000;

/** 模拟面试固定题量 */
export const MOCK_QUESTION_COUNT: number = 3;

/** 提醒时间点：前一天 20:00、当天 18:00（若当天有安排）、前 1 小时 */
export const REMINDER_DAY_BEFORE_HOUR: number = 20;
export const REMINDER_SAME_DAY_HOUR: number = 18;
export const REMINDER_BEFORE_EVENT_MS: number = 60 * 60 * 1000;

/** 主题色（与需求文档/文档配色一致） */
export const COLOR_PRIMARY: string = '#12314F';
export const COLOR_ACCENT: string = '#2E6BE6';
export const COLOR_BG: string = '#F3F5F9';
export const COLOR_CARD: string = '#FFFFFF';
export const COLOR_TEXT: string = '#1A1A1A';
export const COLOR_SUB: string = '#6B7280';
export const COLOR_LINE: string = '#E2E8F0';
export const COLOR_OK: string = '#1F9D55';
export const COLOR_WARN: string = '#D97706';
export const COLOR_DANGER: string = '#D64545';
