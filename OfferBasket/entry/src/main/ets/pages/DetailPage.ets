/**
 * 投递详情页：阶段时间轴 + 改阶段 + 编辑/删除 + 多轮修改入口 + 面试准备包 + 模拟面试入口。
 * 状态管理 V2：@Param 路由参数，@Local 记录副本与各操作状态。
 */
import { pasteboard } from '@kit.BasicServicesKit';
import { appStore } from '../store/ApplicationStore';
import {
  ApplicationRecord,
  AppStage,
  PrepPack,
  STAGE_ORDER,
  cloneRecord,
  createId
} from '../model/Application';
import { RouteParam } from '../model/Route';
import { execute } from '../service/AgentService';
import { cancelRemindersOf, syncReminders } from '../service/ReminderService';
import { generatePrepPack, packToText } from '../service/PrepPackService';
import { formatFull, relativeDay, timeAgo } from '../common/DateUtil';
import {
  COLOR_ACCENT,
  COLOR_CARD,
  COLOR_DANGER,
  COLOR_LINE,
  COLOR_OK,
  COLOR_PRIMARY,
  COLOR_SUB,
  COLOR_TEXT,
  COLOR_WARN
} from '../common/Constants';
import { stageBg, stageColor } from '../common/StageStyle';

@ComponentV2
export struct DetailPage {
  @Param pathStack: NavPathStack = new NavPathStack();
  @Param applicationId: string = '';

  @Local record: ApplicationRecord | null = null;
  @Local editing: boolean = false;
  @Local editCompany: string = '';
  @Local editRole: string = '';
  @Local editNotes: string = '';
  @Local quickText: string = '';
  @Local modifying: boolean = false;
  @Local generating: boolean = false;
  @Local packWarning: string = '';
  @Local busyStage: boolean = false;

  aboutToAppear(): void {
    this.refresh();
  }

  private refresh(): void {
    const r = appStore.getById(this.applicationId);
    if (r !== undefined) {
      this.record = cloneRecord(r);
    } else {
      this.record = null;
    }
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
  }

  private sortedEvents(): StageEventView[] {
    const list: StageEventView[] = [];
    if (this.record === null) {
      return list;
    }
    for (let i = 0; i < this.record.events.length; i++) {
      const e = this.record.events[i];
      list.push({ id: e.id, type: e.type, at: e.at, note: e.note });
    }
    list.sort((a: StageEventView, b: StageEventView) => a.at - b.at);
    return list;
  }

  /** 修改阶段：追加时间轴事件；结束/Offer 时清空下一场并撤销提醒 */
  private async changeStage(target: string): Promise<void> {
    if (this.record === null || this.busyStage) {
      return;
    }
    if ((this.record.stage as string) === target) {
      return;
    }
    this.busyStage = true;
    const rec: ApplicationRecord = cloneRecord(this.record);
    rec.stage = target as AppStage;
    rec.events.push({
      id: createId('ev'),
      type: target,
      at: Date.now(),
      note: '手动更新阶段'
    });
    if (rec.stage === AppStage.OFFER || rec.stage === AppStage.ENDED) {
      rec.nextEventAt = 0;
      rec.nextEventType = '';
    }
    await appStore.update(rec);
    const sync = await syncReminders(rec);
    rec.reminders = sync.reminders;
    await appStore.update(rec);
    this.refresh();
    this.busyStage = false;
    let msg = `阶段已更新为「${target}」`;
    if (sync.warnings.length > 0) {
      msg += '；' + sync.warnings[0];
    }
    this.toast(msg);
  }

  /** 多轮修改：把当前记录作为上下文交给 Agent */
  private async submitQuickModify(): Promise<void> {
    const text = this.quickText.trim();
    if (text.length === 0) {
      this.toast('说说要改什么，例如“笔试改到周六 10 点”');
      return;
    }
    if (this.record === null || this.modifying) {
      return;
    }
    this.modifying = true;
    try {
      const outcome = await execute(text, this.record);
      if (outcome.ok) {
        this.quickText = '';
        this.refresh();
        let msg = outcome.message;
        if (outcome.warnings.length > 0) {
          msg += '；' + outcome.warnings[0];
        }
        this.toast(msg);
      } else {
        this.toast(outcome.message);
      }
    } catch (err) {
      this.toast('修改失败，请重试');
    }
    this.modifying = false;
  }

  private startEdit(): void {
    if (this.record === null) {
      return;
    }
    this.editCompany = this.record.company;
    this.editRole = this.record.role;
    this.editNotes = this.record.notes;
    this.editing = true;
  }

  private async saveEdit(): Promise<void> {
    if (this.record === null) {
      return;
    }
    const company = this.editCompany.trim();
    if (company.length === 0) {
      this.toast('公司名称不能为空');
      return;
    }
    const rec: ApplicationRecord = cloneRecord(this.record);
    rec.company = company;
    rec.role = this.editRole.trim();
    rec.notes = this.editNotes.trim();
    await appStore.update(rec);
    this.editing = false;
    this.refresh();
    this.toast('已保存');
  }

  private async doDelete(): Promise<void> {
    if (this.record === null) {
      return;
    }
    await cancelRemindersOf(this.record);
    try {
      await appStore.remove(this.applicationId);
    } catch (err) {
      this.toast('删除失败，请重试');
      return;
    }
    this.pathStack.pop();
  }

  private confirmDelete(): void {
    if (this.record === null) {
      return;
    }
    AlertDialog.show({
      title: '删除这条投递？',
      message: `「${this.record.company}」的档案、准备包与模拟面试记录会一起删除，相关提醒会被撤销，且无法恢复。`,
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: COLOR_DANGER,
        action: () => {
          this.doDelete();
        }
      }
    });
  }

  private async generatePack(): Promise<void> {
    if (this.record === null || this.generating) {
      return;
    }
    this.generating = true;
    this.packWarning = '';
    try {
      const res = await generatePrepPack(this.record);
      const rec: ApplicationRecord = cloneRecord(this.record);
      rec.prepPack = res.pack;
      await appStore.update(rec);
      this.packWarning = res.warning;
      this.refresh();
      if (res.warning.length === 0) {
        this.toast('准备包已生成');
      }
    } catch (err) {
      this.toast('生成失败，请重试');
    }
    this.generating = false;
  }

  private async copyPack(): Promise<void> {
    if (this.record === null || this.record.prepPack === null) {
      return;
    }
    const text = packToText(this.record, this.record.prepPack);
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      await pasteboard.getSystemPasteboard().setData(data);
      this.toast('准备包已复制到剪贴板');
    } catch (err) {
      this.toast('复制失败');
    }
  }

  private goMock(): void {
    if (this.record === null) {
      return;
    }
    this.pathStack.pushPathByName('mock', new RouteParam(this.record.id, ''));
  }

  @Builder
  stageChips() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(STAGE_ORDER, (s: AppStage) => {
          Text(s as string)
            .fontSize(13)
            .fontColor((this.record !== null && (this.record.stage as string) === (s as string)) ? '#FFFFFF' : COLOR_TEXT)
            .fontWeight((this.record !== null && (this.record.stage as string) === (s as string)) ? FontWeight.Medium : FontWeight.Regular)
            .padding({ left: 12, right: 12, top: 7, bottom: 7 })
            .backgroundColor((this.record !== null && (this.record.stage as string) === (s as string)) ? COLOR_PRIMARY : '#EDF1F7')
            .borderRadius(16)
            .onClick(() => {
              this.changeStage(s as string);
            })
        }, (s: AppStage) => s as string)
      }
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
  }

  @Builder
  packBlock(pack: PrepPack) {
    Column({ space: 10 }) {
      Row() {
        Text('高频问题')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_PRIMARY)
        Blank()
        Text(pack.fallback ? '本地模板' : 'AI 生成')
          .fontSize(11)
          .fontColor(pack.fallback ? COLOR_WARN : COLOR_OK)
          .backgroundColor(pack.fallback ? '#FEF3C7' : '#DDF3E6')
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .borderRadius(10)
      }
      .width('100%')

      ForEach(pack.questions, (q: string, i: number) => {
        Row({ space: 8 }) {
          Text(`${i + 1}`)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_ACCENT)
            .width(18)
          Text(q)
            .fontSize(13)
            .fontColor(COLOR_TEXT)
            .lineHeight(20)
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }, (q: string, i: number) => i + '_' + q)

      Text('反问面试官')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_PRIMARY)
        .width('100%')
        .margin({ top: 4 })
      ForEach(pack.reverseQuestions, (q: string, i: number) => {
        Row({ space: 8 }) {
          Text(`${i + 1}`)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_ACCENT)
            .width(18)
          Text(q)
            .fontSize(13)
            .fontColor(COLOR_TEXT)
            .lineHeight(20)
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }, (q: string, i: number) => 'r' + i + '_' + q)

      Text('自我介绍骨架')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_PRIMARY)
        .width('100%')
        .margin({ top: 4 })
      Text(pack.selfIntro)
        .fontSize(13)
        .fontColor(COLOR_TEXT)
        .lineHeight(21)
        .width('100%')
        .padding(12)
        .backgroundColor('#F7F9FC')
        .borderRadius(10)
    }
    .width('100%')
  }

  build() {
    NavDestination() {
      if (this.record === null) {
        Column({ space: 10 }) {
          Text('这条投递不存在或已被删除')
            .fontSize(15)
            .fontColor(COLOR_TEXT)
          Button('返回')
            .fontSize(14)
            .onClick(() => {
              this.pathStack.pop();
            })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column({ space: 12 }) {
            // 头部：公司 / 岗位 / 阶段
            Column({ space: 10 }) {
              if (!this.editing) {
                Row({ space: 8 }) {
                  Text(this.record.company)
                    .fontSize(22)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(COLOR_TEXT)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                  Text(this.record.stage as string)
                    .fontSize(12)
                    .fontColor(stageColor(this.record.stage as string))
                    .backgroundColor(stageBg(this.record.stage as string))
                    .padding({ left: 10, right: 10, top: 3, bottom: 3 })
                    .borderRadius(12)
                  Text('编辑')
                    .fontSize(13)
                    .fontColor(COLOR_ACCENT)
                    .onClick(() => {
                      this.startEdit();
                    })
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)

                Text(this.record.role.length > 0 ? this.record.role : '岗位待补')
                  .fontSize(14)
                  .fontColor(COLOR_SUB)
                  .width('100%')
                if (this.record.notes.length > 0) {
                  Text('备注：' + this.record.notes)
                    .fontSize(13)
                    .fontColor(COLOR_SUB)
                    .width('100%')
                }
                Text(`建档于 ${timeAgo(this.record.createdAt)} · 更新于 ${timeAgo(this.record.updatedAt)}`)
                  .fontSize(12)
                  .fontColor('#9AA4B2')
                  .width('100%')
              } else {
                Text('公司')
                  .fontSize(12)
                  .fontColor(COLOR_SUB)
                  .width('100%')
                TextInput({ text: this.editCompany })
                  .fontSize(15)
                  .height(42)
                  .width('100%')
                  .backgroundColor('#F3F5F9')
                  .borderRadius(10)
                  .onChange((v: string) => {
                    this.editCompany = v;
                  })
                Text('岗位')
                  .fontSize(12)
                  .fontColor(COLOR_SUB)
                  .width('100%')
                TextInput({ text: this.editRole })
                  .fontSize(15)
                  .height(42)
                  .width('100%')
                  .backgroundColor('#F3F5F9')
                  .borderRadius(10)
                  .onChange((v: string) => {
                    this.editRole = v;
                  })
                Text('备注')
                  .fontSize(12)
                  .fontColor(COLOR_SUB)
                  .width('100%')
                TextInput({ text: this.editNotes })
                  .fontSize(15)
                  .height(42)
                  .width('100%')
                  .backgroundColor('#F3F5F9')
                  .borderRadius(10)
                  .onChange((v: string) => {
                    this.editNotes = v;
                  })
                Row({ space: 10 }) {
                  Button('保存')
                    .fontSize(14)
                    .fontColor('#FFFFFF')
                    .backgroundColor(COLOR_ACCENT)
                    .height(40)
                    .layoutWeight(1)
                    .borderRadius(12)
                    .onClick(() => {
                      this.saveEdit();
                    })
                  Button('取消')
                    .fontSize(14)
                    .fontColor(COLOR_PRIMARY)
                    .backgroundColor('#EDF1F7')
                    .height(40)
                    .width(90)
                    .borderRadius(12)
                    .onClick(() => {
                      this.editing = false;
                    })
                }
                .width('100%')
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor(COLOR_CARD)
            .borderRadius(16)

            // 下一场安排 + 一句话修改
            Column({ space: 10 }) {
              Text('下一场安排')
                .fontSize(12)
                .fontColor(COLOR_SUB)
                .width('100%')
              if (this.record.nextEventAt > 0) {
                Row() {
                  Text(this.record.nextEventType)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(COLOR_PRIMARY)
                  Text(`${relativeDay(this.record.nextEventAt)} ${formatFull(this.record.nextEventAt)}`)
                    .fontSize(14)
                    .fontColor(COLOR_TEXT)
                    .margin({ left: 10 })
                    .layoutWeight(1)
                }
                .width('100%')
              } else {
                Text('暂无待办安排（可在下方说一句补上时间，或改阶段）')
                  .fontSize(13)
                  .fontColor(COLOR_SUB)
                  .width('100%')
              }

              Row({ space: 8 }) {
                TextInput({ placeholder: '直接说改动，如：笔试改到周六 10 点', text: this.quickText })
                  .fontSize(13)
                  .fontColor(COLOR_TEXT)
                  .placeholderColor('#9AA4B2')
                  .backgroundColor('#F3F5F9')
                  .borderRadius(10)
                  .height(40)
                  .layoutWeight(1)
                  .onChange((v: string) => {
                    this.quickText = v;
                  })
                  .onSubmit(() => {
                    this.submitQuickModify();
                  })
                Button(this.modifying ? '…' : '改')
                  .fontSize(13)
                  .fontColor('#FFFFFF')
                  .backgroundColor(COLOR_PRIMARY)
                  .height(40)
                  .width(56)
                  .borderRadius(10)
                  .enabled(!this.modifying)
                  .onClick(() => {
                    this.submitQuickModify();
                  })
              }
              .width('100%')
            }
            .width('100%')
            .padding(16)
            .backgroundColor(COLOR_CARD)
            .borderRadius(16)

            // 阶段（点一下改阶段）
            Column({ space: 8 }) {
              Text('推进阶段')
                .fontSize(12)
                .fontColor(COLOR_SUB)
                .width('100%')
              this.stageChips()
            }
            .width('100%')
            .padding(16)
            .backgroundColor(COLOR_CARD)
            .borderRadius(16)

            // 时间轴
            Column({ space: 10 }) {
              Text('投递时间轴')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_PRIMARY)
                .width('100%')
              ForEach(this.sortedEvents(), (e: StageEventView) => {
                Row({ space: 10 }) {
                  Column() {
                    Circle()
                      .width(8)
                      .height(8)
                      .fill(COLOR_ACCENT)
                      .margin({ top: 5 })
                  }
                  .width(12)

                  Column({ space: 2 }) {
                    Row({ space: 8 }) {
                      Text(e.type)
                        .fontSize(14)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(COLOR_TEXT)
                      Text(formatFull(e.at))
                        .fontSize(12)
                        .fontColor(COLOR_SUB)
                        .layoutWeight(1)
                    }
                    .width('100%')
                    if (e.note.length > 0) {
                      Text(e.note)
                        .fontSize(12)
                        .fontColor(COLOR_SUB)
                        .width('100%')
                    }
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  .padding({ bottom: 10 })
                }
                .width('100%')
                .alignItems(VerticalAlign.Top)
              }, (e: StageEventView) => e.id + '_' + e.at)
            }
            .width('100%')
            .padding(16)
            .backgroundColor(COLOR_CARD)
            .borderRadius(16)

            // 面试准备包
            Column({ space: 10 }) {
              Row() {
                Text('面试准备包')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(COLOR_TEXT)
                Text('5 个高频问题 + 3 个反问 + 自我介绍骨架')
                  .fontSize(11)
                  .fontColor(COLOR_SUB)
                  .margin({ left: 8 })
                  .layoutWeight(1)
                Blank()
                Button(this.generating ? '生成中…' : (this.record.prepPack !== null ? '重新生成' : '生成'))
                  .fontSize(13)
                  .fontColor('#FFFFFF')
                  .backgroundColor(COLOR_ACCENT)
                  .height(34)
                  .borderRadius(10)
                  .enabled(!this.generating)
                  .onClick(() => {
                    this.generatePack();
                  })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              if (this.packWarning.length > 0) {
                Text(this.packWarning)
                  .fontSize(12)
                  .fontColor(COLOR_WARN)
                  .width('100%')
              }

              if (this.record.prepPack === null) {
                Text('还没生成。点右上角「生成」，Agent 会结合公司和岗位给出针对性准备清单；断网或接口失败时自动用本地模板。')
                  .fontSize(13)
                  .fontColor(COLOR_SUB)
                  .lineHeight(20)
                  .width('100%')
                Text('也可以先不生成准备包，直接开始模拟面试（题目会用本地模板题）。')
                  .fontSize(12)
                  .fontColor(COLOR_SUB)
                  .width('100%')
                Button('模拟面试（3 题）')
                  .fontSize(14)
                  .fontColor('#FFFFFF')
                  .backgroundColor(COLOR_PRIMARY)
                  .height(42)
                  .width('100%')
                  .borderRadius(12)
                  .onClick(() => {
                    this.goMock();
                  })
              } else {
                this.packBlock(this.record.prepPack)
                Row({ space: 10 }) {
                  Button('复制准备包')
                    .fontSize(14)
                    .fontColor(COLOR_PRIMARY)
                    .backgroundColor('#EDF1F7')
                    .height(42)
                    .layoutWeight(1)
                    .borderRadius(12)
                    .onClick(() => {
                      this.copyPack();
                    })
                  Button('模拟面试（3 题）')
                    .fontSize(14)
                    .fontColor('#FFFFFF')
                    .backgroundColor(COLOR_PRIMARY)
                    .height(42)
                    .layoutWeight(1)
                    .borderRadius(12)
                    .onClick(() => {
                      this.goMock();
                    })
                }
                .width('100%')
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor(COLOR_CARD)
            .borderRadius(16)

            // 删除
            Button('删除这条投递')
              .fontSize(14)
              .fontColor(COLOR_DANGER)
              .backgroundColor(COLOR_CARD)
              .height(44)
              .width('100%')
              .borderRadius(14)
              .onClick(() => {
                this.confirmDelete();
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 32 })
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      }
    }
    .title('投递详情')
    .backgroundColor('#F3F5F9')
  }
}

interface StageEventView {
  id: string;
  type: string;
  at: number;
  note: string;
}
