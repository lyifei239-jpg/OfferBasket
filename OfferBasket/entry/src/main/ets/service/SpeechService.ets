/**
 * 系统能力：语音识别（Core Speech Kit 离线识别 + 麦克风权限申请）。
 * - 仅用于模拟面试答题的语音输入（加分项），不授权或不支持时由页面回退到键盘输入
 * - 权限：ohos.permission.MICROPHONE（user_grant，运行时申请）
 */
import { speechRecognizer } from '@kit.CoreSpeechKit';
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0000;
const TAG: string = 'SpeechService';

export interface VoiceHandle {
  /** 提前结束收音（等待最终结果） */
  stop: () => void;
  /** 取消本次识别 */
  cancel: () => void;
}

function errText(err: Object): string {
  const e = err as Error;
  if (e && typeof e.message === 'string' && e.message.length > 0) {
    return e.message;
  }
  return '未知错误';
}

/** 申请麦克风权限（已授权则直接通过） */
export async function ensureMicPermission(context: common.UIAbilityContext): Promise<boolean> {
  try {
    const list: Permissions[] = ['ohos.permission.MICROPHONE'];
    const mgr = abilityAccessCtrl.createAtManager();
    const res = await mgr.requestPermissionsFromUser(context, list);
    return res.authResults.length > 0 && res.authResults[0] === 0;
  } catch (err) {
    hilog.warn(DOMAIN, TAG, 'request mic permission failed: %{public}s', errText(err as Object));
    return false;
  }
}

/**
 * 开始一次整句识别：持续收音直到检测到结束（或调用 stop）。
 * @param onPartial 中间结果
 * @param onFinal   最终结果
 * @param onError   失败原因（页面应 toast 并回到键盘输入）
 */
export async function startVoice(context: common.UIAbilityContext, onPartial: (text: string) => void,
  onFinal: (text: string) => void, onError: (msg: string) => void): Promise<VoiceHandle | null> {
  const granted = await ensureMicPermission(context);
  if (!granted) {
    onError('未授权麦克风，请直接在输入框作答');
    return null;
  }
  let engine: speechRecognizer.SpeechRecognitionEngine | null = null;
  try {
    const params: speechRecognizer.CreateEngineParams = {
      language: 'zh-CN',
      online: 1
    };
    engine = await speechRecognizer.createEngine(params);
    const sessionId = 'vb_' + Date.now().toString(36);
    let finished = false;
    const shutdown = (): void => {
      if (engine !== null) {
        try {
          engine.shutdown();
        } catch (err) {
          // 已释放则忽略
        }
        engine = null;
      }
    };

    engine.setListener({
      onStart: (sid: string, eventMessage: string) => {
        hilog.info(DOMAIN, TAG, 'asr start %{public}s', sid);
      },
      onEvent: (sid: string, eventCode: number, eventMessage: string) => {
      },
      onResult: (sid: string, result: speechRecognizer.SpeechRecognitionResult) => {
        if (result.isFinal) {
          finished = true;
          onFinal(result.result);
          shutdown();
        } else {
          onPartial(result.result);
        }
      },
      onComplete: (sid: string, eventMessage: string) => {
        shutdown();
      },
      onError: (sid: string, errorCode: number, errorMessage: string) => {
        finished = true;
        shutdown();
        onError('语音识别失败（' + errorCode.toString() + '），请直接用键盘作答');
      }
    });

    const startParams: speechRecognizer.StartParams = {
      sessionId: sessionId,
      audioInfo: {
        audioType: 'pcm',
        sampleRate: 16000,
        soundChannel: 1,
        sampleBit: 16
      }
    };
    engine.startListening(startParams);

    const handle: VoiceHandle = {
      stop: () => {
        if (!finished && engine !== null) {
          try {
            engine.finish(sessionId);
          } catch (err) {
            // 识别已自动结束
          }
        }
      },
      cancel: () => {
        finished = true;
        if (engine !== null) {
          try {
            engine.cancel(sessionId);
          } catch (err) {
            // 忽略
          }
          shutdown();
        }
      }
    };
    return handle;
  } catch (err) {
    hilog.warn(DOMAIN, TAG, 'startVoice failed: %{public}s', errText(err as Object));
    if (engine !== null) {
      try {
        engine.shutdown();
      } catch (e) {
        // 忽略
      }
    }
    onError('当前设备不支持语音识别，请直接用键盘作答');
    return null;
  }
}
