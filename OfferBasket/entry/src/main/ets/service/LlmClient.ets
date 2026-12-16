/**
 * LLM 客户端：OpenAI 兼容 /chat/completions（默认 DeepSeek）。
 * 超时 20s（读）/ 10s（连接）；任何失败都抛出 Error，由上层降级到本地模板。
 */
import { http } from '@kit.NetworkKit';
import { LLM_CONNECT_TIMEOUT_MS, LLM_READ_TIMEOUT_MS } from '../common/Constants';
import { LlmConfig } from './SettingsStore';

export interface ChatMessage {
  role: string;
  content: string;
}

interface ChatRequestBody {
  model: string;
  messages: ChatMessage[];
  temperature: number;
  stream: boolean;
}

interface ChatRespMessage {
  content?: string;
}

interface ChatRespChoice {
  message?: ChatRespMessage;
}

interface ChatResp {
  choices?: ChatRespChoice[];
}

function buildUrl(baseUrl: string): string {
  let base = baseUrl.trim();
  while (base.endsWith('/')) {
    base = base.substring(0, base.length - 1);
  }
  if (base.endsWith('/chat/completions')) {
    return base;
  }
  if (base.endsWith('/v1')) {
    return base + '/chat/completions';
  }
  // DeepSeek / 通用 OpenAI 兼容：https://api.deepseek.com/chat/completions 可用（自动兼容 /v1）
  return base + '/chat/completions';
}

/** 发起一次对话补全，返回 assistant 文本内容 */
export async function chatCompletion(config: LlmConfig, messages: ChatMessage[]): Promise<string> {
  if (config.apiKey.length === 0) {
    throw new Error('未配置 API Key');
  }
  const url = buildUrl(config.baseUrl);
  const body: ChatRequestBody = {
    model: config.model,
    messages: messages,
    temperature: 0.3,
    stream: false
  };
  const req = http.createHttp();
  try {
    const header: Record<string, string> = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + config.apiKey
    };
    const resp = await req.request(url, {
      method: http.RequestMethod.POST,
      header: header,
      extraData: JSON.stringify(body),
      connectTimeout: LLM_CONNECT_TIMEOUT_MS,
      readTimeout: LLM_READ_TIMEOUT_MS,
      expectDataType: http.HttpDataType.STRING
    });
    const code = resp.responseCode;
    const text: string = typeof resp.result === 'string' ? resp.result : '';
    if (code !== 200) {
      throw new Error('LLM 返回 HTTP ' + code.toString());
    }
    if (text.length === 0) {
      throw new Error('LLM 返回为空');
    }
    const data = JSON.parse(text) as ChatResp;
    if (!data.choices || data.choices.length === 0) {
      throw new Error('LLM 响应缺少 choices');
    }
    const msg = data.choices[0].message;
    if (!msg || typeof msg.content !== 'string' || msg.content.trim().length === 0) {
      throw new Error('LLM 响应内容为空');
    }
    return msg.content.trim();
  } finally {
    req.destroy();
  }
}

/** 从模型输出中抠出 JSON 对象文本（容忍 ```json 代码块与前后废话） */
export function extractJsonObject(raw: string): string {
  const s = raw.trim();
  const start = s.indexOf('{');
  const end = s.lastIndexOf('}');
  if (start >= 0 && end > start) {
    return s.substring(start, end + 1);
  }
  return '';
}
