/**
 * 录入页：一句话记投递 + 手动补全 + 多轮修改（Agent 链路结果卡片）。
 * 状态管理 V2：@Param 路由栈/参数，@Local 表单与结果状态。
 */
import { AgentOutcome } from '../model/Agent';
import { AppStage } from '../model/Application';
import { RouteParam } from '../model/Route';
import { execute, createManual } from '../service/AgentService';
import { formatFull, relativeDay } from '../common/DateUtil';
import {
  COLOR_ACCENT,
  COLOR_CARD,
  COLOR_LINE,
  COLOR_OK,
  COLOR_PRIMARY,
  COLOR_SUB,
  COLOR_TEXT,
  COLOR_WARN
} from '../common/Constants';

@ComponentV2
export struct AddPage {
  @Param pathStack: NavPathStack = new NavPathStack();
  @Param param: RouteParam = new RouteParam();

  /** 'text' = 一句话录入；'manual' = 手动表单 */
  @Local mode: string = 'text';
  @Local inputText: string = '';
  @Local busy: boolean = false;
  @Local outcome: AgentOutcome | null = null;
  @Local followUp: string = '';

  // 手动表单字段
  @Local mCompany: string = '';
  @Local mRole: string = '';
  @Local mStage: string = AppStage.APPLIED as string;
  @Local mEventType: string = '笔试';
  @Local mAt: number = 0;
  @Local mNote: string = '';

  private readonly examples: string[] = [
    '今天投了美团后端，周五 19 点笔试',
    '周四下午 3 点字节前端一面',
    '投了华为软件测试，先做个测评'
  ];

  aboutToAppear(): void {
    if (this.param && this.param.mode === 'manual') {
      this.mode = 'manual';
    }
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
  }

  private stageOptions(): string[] {
    return ['投递', '测评/笔试', '一面', '二面', 'HR面', 'Offer'];
  }

  private eventTypeOptions(): string[] {
    return ['笔试', '测评', '一面', '二面', 'HR面'];
  }

  /** 一句话提交：意图识别 → 规划 → 工具调用 → 结果呈现 */
  private async submitText(): Promise<void> {
    const text = this.inputText.trim();
    if (text.length === 0) {
      this.toast('先说一句话，例如“今天投了美团后端，周五 19 点笔试”');
      return;
    }
    if (this.busy) {
      return;
    }
    this.busy = true;
    try {
      this.outcome = await execute(text, null);
    } catch (err) {
      this.outcome = {
        action: 'chat',
        ok: false,
        fallback: true,
        message: '处理失败',
        detail: '可以重试一次，或改用手动新建',
        record: null,
        planned: [],
        warnings: []
      };
    }
    this.busy = false;
  }

  /** 多轮修改：把当前结果里的记录作为上下文，继续执行 Agent 链路 */
  private async submitFollowUp(): Promise<void> {
    const text = this.followUp.trim();
    if (text.length === 0) {
      this.toast('说说要改什么，例如“笔试改到周六 10 点”');
      return;
    }
    if (this.busy || this.outcome === null || this.outcome.record === null) {
      return;
    }
    this.busy = true;
    try {
      const res = await execute(text, this.outcome.record);
      if (res.ok || res.action === 'query') {
        this.outcome = res;
        this.followUp = '';
      } else {
        this.toast(res.message);
      }
    } catch (err) {
      this.toast('修改失败，请重试');
    }
    this.busy = false;
  }

  private async submitManual(): Promise<void> {
    if (this.mCompany.trim().length === 0) {
      this.toast('公司名称必填');
      return;
    }
    if (this.busy) {
      return;
    }
    this.busy = true;
    try {
      const res = await createManual(this.mCompany, this.mRole, this.mStage as AppStage,
        this.mEventType, this.mAt, this.mNote);
      this.outcome = res;
    } catch (err) {
      this.toast('保存失败，请重试');
    }
    this.busy = false;
  }

  private pickDate(): void {
    const base = this.mAt > 0 ? new Date(this.mAt) : new Date();
    DatePickerDialog.show({
      selected: base,
      onDateAccept: (value: Date) => {
        const next = new Date(this.mAt > 0 ? this.mAt : value.getTime());
        next.setFullYear(value.getFullYear(), value.getMonth(), value.getDate());
        if (this.mAt <= 0) {
          next.setHours(19, 0, 0, 0);
        }
        this.mAt = next.getTime();
      }
    });
  }

  private pickTime(): void {
    const base = this.mAt > 0 ? new Date(this.mAt) : new Date();
    if (this.mAt <= 0) {
      base.setHours(19, 0, 0, 0);
    }
    TimePickerDialog.show({
      selected: base,
      useMilitaryTime: true,
      onAccept: (value: TimePickerResult) => {
        const next = new Date(this.mAt > 0 ? this.mAt : base.getTime());
        next.setHours(value.hour, value.minute, 0, 0);
        this.mAt = next.getTime();
      }
    });
  }

  private resetAll(): void {
    this.inputText = '';
    this.followUp = '';
    this.outcome = null;
    this.mCompany = '';
    this.mRole = '';
    this.mStage = AppStage.APPLIED as string;
    this.mEventType = '笔试';
    this.mAt = 0;
    this.mNote = '';
  }

  private goDetail(id: string): void {
    this.pathStack.pushPathByName('detail', new RouteParam(id, ''));
  }

  @Builder
  optionChip(label: string, active: boolean, onTap: () => void) {
    Text(label)
      .fontSize(13)
      .fontColor(active ? '#FFFFFF' : COLOR_TEXT)
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .backgroundColor(active ? COLOR_PRIMARY : '#EDF1F7')
      .borderRadius(16)
      .onClick(() => {
        onTap();
      })
  }

  @Builder
  stageChips() {
    Column({ space: 6 }) {
      Text('当前阶段')
        .fontSize(12)
        .fontColor(COLOR_SUB)
        .width('100%')
      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.stageOptions(), (opt: string) => {
            this.optionChip(opt, this.mStage === opt, () => {
              this.mStage = opt;
              this.mEventType = opt === '投递' ? '笔试' : opt;
            })
          }, (opt: string) => opt)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  eventChips() {
    Column({ space: 6 }) {
      Text('下一场类型')
        .fontSize(12)
        .fontColor(COLOR_SUB)
        .width('100%')
      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.eventTypeOptions(), (opt: string) => {
            this.optionChip(opt, this.mEventType === opt, () => {
              this.mEventType = opt;
            })
          }, (opt: string) => opt)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  outcomeCard() {
    if (this.outcome !== null) {
      Column({ space: 10 }) {
        Row({ space: 6 }) {
          Text(this.outcome.ok ? '已完成' : (this.outcome.action === 'query' ? '查询结果' : '未完成'))
            .fontSize(11)
            .fontColor(this.outcome.ok ? COLOR_OK : COLOR_WARN)
            .backgroundColor(this.outcome.ok ? '#DDF3E6' : '#FEF3C7')
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            .borderRadius(10)
          if (this.outcome.fallback) {
            Text('本地规则兜底')
              .fontSize(11)
              .fontColor(COLOR_WARN)
              .backgroundColor('#FEF3C7')
              .padding({ left: 8, right: 8, top: 2, bottom: 2 })
              .borderRadius(10)
          }
          Blank()
          Text(this.outcome.action === 'modify' ? '多轮修改' : '')
            .fontSize(11)
            .fontColor(COLOR_SUB)
        }
        .width('100%')

        Text(this.outcome.message)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT)
          .width('100%')

        Text(this.outcome.detail)
          .fontSize(13)
          .fontColor(COLOR_SUB)
          .lineHeight(20)
          .width('100%')

        if (this.outcome.planned.length > 0) {
          Column({ space: 4 }) {
            Text('提醒计划')
              .fontSize(12)
              .fontColor(COLOR_SUB)
              .width('100%')
            ForEach(this.outcome.planned, (p: ReminderPlanView) => {
              Row() {
                Text(p.label)
                  .fontSize(13)
                  .fontColor(COLOR_TEXT)
                Blank()
                Text(`${relativeDay(p.triggerAt)} ${formatFull(p.triggerAt)}`)
                  .fontSize(12)
                  .fontColor(COLOR_SUB)
              }
              .width('100%')
            }, (p: ReminderPlanView) => p.label + '_' + p.triggerAt)
          }
          .width('100%')
          .padding(10)
          .backgroundColor('#F7F9FC')
          .borderRadius(10)
        }

        if (this.outcome.warnings.length > 0) {
          Column({ space: 3 }) {
            ForEach(this.outcome.warnings, (w: string) => {
              Text('· ' + w)
                .fontSize(12)
                .fontColor(COLOR_WARN)
                .width('100%')
            }, (w: string, i: number) => i + '_' + w)
          }
          .width('100%')
        }

        if (this.outcome.record !== null) {
          Row({ space: 10 }) {
            Button('查看详情')
              .fontSize(14)
              .fontColor('#FFFFFF')
              .backgroundColor(COLOR_ACCENT)
              .height(40)
              .layoutWeight(1)
              .borderRadius(12)
              .onClick(() => {
                if (this.outcome !== null && this.outcome.record !== null) {
                  this.goDetail(this.outcome.record.id);
                }
              })
            Button('再记一条')
              .fontSize(14)
              .fontColor(COLOR_PRIMARY)
              .backgroundColor('#EDF1F7')
              .height(40)
              .width(104)
              .borderRadius(12)
              .onClick(() => {
                this.resetAll();
              })
          }
          .width('100%')
        } else {
          Button('再记一条')
            .fontSize(14)
            .fontColor(COLOR_PRIMARY)
            .backgroundColor('#EDF1F7')
            .height(40)
            .width(120)
            .borderRadius(12)
            .onClick(() => {
              this.resetAll();
            })
        }
      }
      .width('100%')
      .padding(16)
      .backgroundColor(COLOR_CARD)
      .borderRadius(16)

      // 多轮修改：接着改刚才这条
      if (this.outcome.record !== null) {
        Column({ space: 8 }) {
          Text('接着改这条')
            .fontSize(12)
            .fontColor(COLOR_SUB)
            .width('100%')
          Row({ space: 8 }) {
            TextInput({ placeholder: '如：笔试改到周六 10 点', text: this.followUp })
              .fontSize(14)
              .fontColor(COLOR_TEXT)
              .placeholderColor('#9AA4B2')
              .backgroundColor('#F3F5F9')
              .borderRadius(12)
              .height(42)
              .layoutWeight(1)
              .onChange((v: string) => {
                this.followUp = v;
              })
              .onSubmit(() => {
                this.submitFollowUp();
              })
            Button('改')
              .fontSize(14)
              .fontColor('#FFFFFF')
              .backgroundColor(COLOR_PRIMARY)
              .height(42)
              .width(60)
              .borderRadius(12)
              .enabled(!this.busy)
              .onClick(() => {
                this.submitFollowUp();
              })
          }
          .width('100%')
        }
        .width('100%')
        .padding(14)
        .backgroundColor(COLOR_CARD)
        .borderRadius(16)
      }
    }
  }

  @Builder
  textForm() {
    Column({ space: 10 }) {
      Text('一句话说清楚：投了哪家、什么岗位、下一场什么时候')
        .fontSize(13)
        .fontColor(COLOR_SUB)
        .width('100%')

      TextArea({ placeholder: '例如：今天投了美团后端，周五 19 点笔试', text: this.inputText })
        .fontSize(15)
        .fontColor(COLOR_TEXT)
        .placeholderColor('#9AA4B2')
        .height(110)
        .width('100%')
        .backgroundColor('#F3F5F9')
        .borderRadius(12)
        .padding(12)
        .onChange((v: string) => {
          this.inputText = v;
        })

      Column({ space: 6 }) {
        Text('试试这些例子')
          .fontSize(12)
          .fontColor(COLOR_SUB)
          .width('100%')
        ForEach(this.examples, (ex: string) => {
          Text('“' + ex + '”')
            .fontSize(13)
            .fontColor(COLOR_PRIMARY)
            .padding({ left: 10, right: 10, top: 7, bottom: 7 })
            .backgroundColor('#F3F5F9')
            .borderRadius(10)
            .width('100%')
            .onClick(() => {
              this.inputText = ex;
            })
        }, (ex: string) => ex)
      }
      .width('100%')

      Button(this.busy ? '正在识别…' : '交给 Agent 处理')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(COLOR_ACCENT)
        .height(46)
        .width('100%')
        .borderRadius(14)
        .enabled(!this.busy)
        .onClick(() => {
          this.submitText();
        })

      Row({ space: 6 }) {
        Text('不想说话？')
          .fontSize(13)
          .fontColor(COLOR_SUB)
        Text('改用手动新建')
          .fontSize(13)
          .fontColor(COLOR_ACCENT)
          .onClick(() => {
            this.outcome = null;
            this.mode = 'manual';
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ top: 4 })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(COLOR_CARD)
    .borderRadius(16)
  }

  @Builder
  manualForm() {
    Column({ space: 12 }) {
      Text('公司名称 *')
        .fontSize(12)
        .fontColor(COLOR_SUB)
        .width('100%')
      TextInput({ placeholder: '如：美团', text: this.mCompany })
        .fontSize(15)
        .height(44)
        .width('100%')
        .backgroundColor('#F3F5F9')
        .borderRadius(12)
        .padding({ left: 12, right: 12 })
        .onChange((v: string) => {
          this.mCompany = v;
        })

      Text('岗位')
        .fontSize(12)
        .fontColor(COLOR_SUB)
        .width('100%')
      TextInput({ placeholder: '如：后端开发实习', text: this.mRole })
        .fontSize(15)
        .height(44)
        .width('100%')
        .backgroundColor('#F3F5F9')
        .borderRadius(12)
        .padding({ left: 12, right: 12 })
        .onChange((v: string) => {
          this.mRole = v;
        })

      this.stageChips()

      this.eventChips()

      Row({ space: 8 }) {
        Text('下一场时间')
          .fontSize(12)
          .fontColor(COLOR_SUB)
          .width(84)
        Text(this.mAt > 0 ? formatFull(this.mAt) : '未设置（可不填）')
          .fontSize(13)
          .fontColor(this.mAt > 0 ? COLOR_TEXT : '#9AA4B2')
          .layoutWeight(1)
        Text('选日期')
          .fontSize(12)
          .fontColor(COLOR_PRIMARY)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor('#EDF1F7')
          .borderRadius(10)
          .onClick(() => {
            this.pickDate();
          })
        Text('选时间')
          .fontSize(12)
          .fontColor(COLOR_PRIMARY)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor('#EDF1F7')
          .borderRadius(10)
          .onClick(() => {
            this.pickTime();
          })
        if (this.mAt > 0) {
          Text('清除')
            .fontSize(12)
            .fontColor(COLOR_SUB)
            .onClick(() => {
              this.mAt = 0;
            })
        }
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })
      .alignItems(VerticalAlign.Center)

      Text('备注')
        .fontSize(12)
        .fontColor(COLOR_SUB)
        .width('100%')
      TextInput({ placeholder: '如：内推、base 北京', text: this.mNote })
        .fontSize(15)
        .height(44)
        .width('100%')
        .backgroundColor('#F3F5F9')
        .borderRadius(12)
        .padding({ left: 12, right: 12 })
        .onChange((v: string) => {
          this.mNote = v;
        })

      Button(this.busy ? '保存中…' : '保存建档')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(COLOR_ACCENT)
        .height(46)
        .width('100%')
        .borderRadius(14)
        .enabled(!this.busy)
        .onClick(() => {
          this.submitManual();
        })

      Row({ space: 6 }) {
        Text('还是想说一句话？')
          .fontSize(13)
          .fontColor(COLOR_SUB)
        Text('切回一句话录入')
          .fontSize(13)
          .fontColor(COLOR_ACCENT)
          .onClick(() => {
            this.outcome = null;
            this.mode = 'text';
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
    }
    .width('100%')
    .padding(16)
    .backgroundColor(COLOR_CARD)
    .borderRadius(16)
  }

  build() {
    NavDestination() {
      Scroll() {
        Column({ space: 12 }) {
          if (this.outcome === null && this.mode === 'text') {
            this.textForm()
          } else if (this.outcome === null && this.mode === 'manual') {
            this.manualForm()
          }
          if (this.outcome !== null) {
            this.outcomeCard()
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 32 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .title('记一条投递')
    .backgroundColor('#F3F5F9')
  }
}

/** ForEach 用的提醒计划视图项（与 Agent.ReminderPlanItem 同结构） */
interface ReminderPlanView {
  label: string;
  triggerAt: number;
}
