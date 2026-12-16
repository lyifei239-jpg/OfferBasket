/**
 * 设置页：LLM 配置（可选，不填也能用本地规则）、通知权限与测试通知、演示数据工具、数据与隐私说明。
 * 状态管理 V2：配置项直接读写 settingsStore 的 @Trace 字段。
 */
import { common } from '@kit.AbilityKit';
import { appStore } from '../store/ApplicationStore';
import { settingsStore } from '../service/SettingsStore';
import { isNotificationEnabled, publishLocal, requestNotification } from '../service/NotificationService';
import { createManual } from '../service/AgentService';
import { cancelRemindersOf } from '../service/ReminderService';
import { ApplicationRecord, AppStage } from '../model/Application';
import { DEFAULT_LLM_BASE_URL, DEFAULT_LLM_MODEL, COLOR_ACCENT, COLOR_CARD, COLOR_DANGER, COLOR_OK, COLOR_PRIMARY, COLOR_SUB, COLOR_TEXT, COLOR_WARN } from '../common/Constants';

@ComponentV2
export struct SettingsPage {
  @Param pathStack: NavPathStack = new NavPathStack();

  @Local notifEnabled: boolean = false;
  @Local checkingNotif: boolean = false;
  @Local busyDemo: boolean = false;
  @Local apiKeyDraft: string = '';
  @Local baseUrlDraft: string = '';
  @Local modelDraft: string = '';
  @Local keyMasked: boolean = true;

  aboutToAppear(): void {
    this.apiKeyDraft = settingsStore.apiKey;
    this.baseUrlDraft = settingsStore.baseUrl;
    this.modelDraft = settingsStore.model;
    this.refreshNotif();
  }

  onPageShow(): void {
    this.refreshNotif();
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
  }

  private async refreshNotif(): Promise<void> {
    this.checkingNotif = true;
    this.notifEnabled = await isNotificationEnabled();
    this.checkingNotif = false;
  }

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private async enableNotif(): Promise<void> {
    const ok = await requestNotification(this.uiContext());
    this.notifEnabled = ok;
    this.toast(ok ? '通知已开启' : '未开启：可在系统设置里为本应用打开通知');
  }

  private async sendTestNotif(): Promise<void> {
    if (!this.notifEnabled) {
      this.toast('请先开启通知权限');
      return;
    }
    const ok = await publishLocal('Offer 鱼篓', '通知已开启，笔试/面试提醒会准时送达');
    this.toast(ok ? '测试通知已发送，下拉通知栏查看' : '发送失败');
  }

  private async saveLlm(): Promise<void> {
    settingsStore.baseUrl = this.baseUrlDraft.trim().length > 0 ? this.baseUrlDraft.trim() : DEFAULT_LLM_BASE_URL;
    settingsStore.model = this.modelDraft.trim().length > 0 ? this.modelDraft.trim() : DEFAULT_LLM_MODEL;
    settingsStore.apiKey = this.apiKeyDraft.trim();
    try {
      await settingsStore.save();
      this.toast(settingsStore.hasApiKey() ? '已保存：将优先用 AI 解析与生成' : '已清空 Key：将使用本地规则模式');
    } catch (err) {
      this.toast('保存失败，请重试');
    }
  }

  /** 写入 2 条相对当前时间的演示数据（方便答辩现场演示） */
  private async seedDemo(): Promise<void> {
    if (this.busyDemo) {
      return;
    }
    this.busyDemo = true;
    const now = new Date();
    const d1 = new Date(now.getTime());
    d1.setDate(d1.getDate() + 1);
    d1.setHours(15, 0, 0, 0);
    const d2 = new Date(now.getTime());
    d2.setDate(d2.getDate() + 2);
    d2.setHours(19, 0, 0, 0);
    try {
      await createManual('字节跳动', '前端开发实习', AppStage.FIRST, '一面', d1.getTime(), '内推 · 线上飞书视频面');
      await createManual('美团', '后端开发实习', AppStage.ASSESSMENT, '笔试', d2.getTime(), '牛客在线笔试 2 小时');
      this.toast('已写入 2 条演示投递');
    } catch (err) {
      this.toast('写入失败，请重试');
    }
    this.busyDemo = false;
  }

  private confirmClear(): void {
    AlertDialog.show({
      title: '清空所有投递？',
      message: '所有投递档案、准备包、模拟面试记录都会被删除，相关系统提醒会一并撤销，且无法恢复。',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '清空',
        fontColor: COLOR_DANGER,
        action: () => {
          this.clearAll();
        }
      }
    });
  }

  private async clearAll(): Promise<void> {
    const list: ApplicationRecord[] = appStore.applications.slice();
    for (let i = 0; i < list.length; i++) {
      await cancelRemindersOf(list[i]);
      await appStore.remove(list[i].id);
    }
    this.toast('已清空所有记录');
  }

  @Builder
  sectionTitle(title: string, hint: string) {
    Column({ space: 2 }) {
      Text(title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_TEXT)
        .width('100%')
      if (hint.length > 0) {
        Text(hint)
          .fontSize(12)
          .fontColor(COLOR_SUB)
          .width('100%')
      }
    }
    .width('100%')
  }

  build() {
    NavDestination() {
      Scroll() {
        Column({ space: 12 }) {
          // 通知权限
          Column({ space: 10 }) {
            this.sectionTitle('通知权限', '笔试/面试提醒依赖通知能力；未开启时系统会拒绝创建提醒')
            Row({ space: 8 }) {
              Text(this.checkingNotif ? '检查中…' : (this.notifEnabled ? '已开启' : '未开启'))
                .fontSize(13)
                .fontColor(this.notifEnabled ? COLOR_OK : COLOR_WARN)
              Blank()
              Button('开启通知')
                .fontSize(13)
                .fontColor('#FFFFFF')
                .backgroundColor(COLOR_ACCENT)
                .height(34)
                .borderRadius(10)
                .onClick(() => {
                  this.enableNotif();
                })
              Button('发送测试通知')
                .fontSize(13)
                .fontColor(COLOR_PRIMARY)
                .backgroundColor('#EDF1F7')
                .height(34)
                .borderRadius(10)
                .onClick(() => {
                  this.sendTestNotif();
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(COLOR_CARD)
          .borderRadius(16)

          // AI 配置
          Column({ space: 10 }) {
            this.sectionTitle('AI 解析配置（可选）', '不填也能用：自动走本地规则；填了则优先用大模型做意图识别与准备包生成')
            TextInput({ placeholder: 'Base URL，默认 ' + DEFAULT_LLM_BASE_URL, text: this.baseUrlDraft })
              .fontSize(13)
              .height(42)
              .width('100%')
              .backgroundColor('#F3F5F9')
              .borderRadius(10)
              .onChange((v: string) => {
                this.baseUrlDraft = v;
              })
            TextInput({ placeholder: '模型名，默认 ' + DEFAULT_LLM_MODEL, text: this.modelDraft })
              .fontSize(13)
              .height(42)
              .width('100%')
              .backgroundColor('#F3F5F9')
              .borderRadius(10)
              .onChange((v: string) => {
                this.modelDraft = v;
              })
            Row({ space: 8 }) {
              TextInput({ placeholder: 'API Key（仅存本机）', text: this.apiKeyDraft })
                .type(this.keyMasked ? InputType.Password : InputType.Normal)
                .fontSize(13)
                .height(42)
                .layoutWeight(1)
                .backgroundColor('#F3F5F9')
                .borderRadius(10)
                .onChange((v: string) => {
                  this.apiKeyDraft = v;
                })
              Button(this.keyMasked ? '显示' : '隐藏')
                .fontSize(12)
                .fontColor(COLOR_SUB)
                .backgroundColor('#EDF1F7')
                .height(42)
                .width(60)
                .borderRadius(10)
                .onClick(() => {
                  this.keyMasked = !this.keyMasked;
                })
            }
            .width('100%')
            Button('保存配置')
              .fontSize(14)
              .fontColor('#FFFFFF')
              .backgroundColor(COLOR_PRIMARY)
              .height(42)
              .width('100%')
              .borderRadius(12)
              .onClick(() => {
                this.saveLlm();
              })
          }
          .width('100%')
          .padding(16)
          .backgroundColor(COLOR_CARD)
          .borderRadius(16)

          // 演示工具
          Column({ space: 10 }) {
            this.sectionTitle('演示数据', '答辩前可一键写入两条贴近当下的演示投递（字节一面、美团笔试）')
            Row({ space: 10 }) {
              Button(this.busyDemo ? '写入中…' : '写入演示数据')
                .fontSize(14)
                .fontColor('#FFFFFF')
                .backgroundColor(COLOR_ACCENT)
                .height(42)
                .layoutWeight(1)
                .borderRadius(12)
                .enabled(!this.busyDemo)
                .onClick(() => {
                  this.seedDemo();
                })
              Button('清空全部')
                .fontSize(14)
                .fontColor(COLOR_DANGER)
                .backgroundColor('#EDF1F7')
                .height(42)
                .width(96)
                .borderRadius(12)
                .onClick(() => {
                  this.confirmClear();
                })
            }
            .width('100%')
            Text(`当前共 ${appStore.applications.length} 条投递记录`)
              .fontSize(12)
              .fontColor(COLOR_SUB)
              .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(COLOR_CARD)
          .borderRadius(16)

          // 隐私与边界
          Column({ space: 6 }) {
            this.sectionTitle('数据与隐私', '')
            Text('· 所有投递记录、准备包、模拟面试记录只存在本机，不设账号、不上传云端。\n' +
              '· API Key 只保存在本机应用沙箱内，仅用于向你填写的模型服务发请求；不填则全程本地规则运行。\n' +
              '· 「面试准备包」与「模拟面试点评」由 AI 生成，仅供参考，不代表招聘方观点。')
              .fontSize(12)
              .fontColor(COLOR_SUB)
              .lineHeight(19)
              .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(COLOR_CARD)
          .borderRadius(16)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 32 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .title('设置')
    .backgroundColor('#F3F5F9')
  }
}
