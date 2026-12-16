/**
 * 轻量模拟面试页：固定 3 题（提问 → 作答 → 逐题点评 → 综合报告）。
 * 作答支持键盘与语音（Core Speech Kit，失败回退键盘）；历史报告可回看。
 */
import { common } from '@kit.AbilityKit';
import { appStore } from '../store/ApplicationStore';
import { ApplicationRecord, MockSession, MockTurn, cloneRecord } from '../model/Application';
import { evaluateAnswer, questionsFor, summarize } from '../service/MockService';
import { startVoice, VoiceHandle } from '../service/SpeechService';
import { formatDateTime } from '../common/DateUtil';
import {
  COLOR_ACCENT,
  COLOR_CARD,
  COLOR_OK,
  COLOR_PRIMARY,
  COLOR_SUB,
  COLOR_TEXT,
  COLOR_WARN
} from '../common/Constants';
import { stageBg, stageColor } from '../common/StageStyle';

const QUESTION_COUNT: number = 3;

@ComponentV2
export struct MockPage {
  @Param pathStack: NavPathStack = new NavPathStack();
  @Param applicationId: string = '';

  @Local record: ApplicationRecord | null = null;
  @Local session: MockSession | null = null;
  @Local answerText: string = '';
  @Local evaluating: boolean = false;
  @Local showFeedback: boolean = false;
  @Local recording: boolean = false;
  @Local history: MockSession[] = [];
  @Local questions: string[] = [];
  @Local finishing: boolean = false;

  private voice: VoiceHandle | null = null;

  aboutToAppear(): void {
    this.loadRecord();
  }

  aboutToDisappear(): void {
    if (this.voice !== null) {
      this.voice.cancel();
      this.voice = null;
    }
  }

  private loadRecord(): void {
    const r = appStore.getById(this.applicationId);
    if (r === undefined) {
      this.record = null;
      return;
    }
    this.record = cloneRecord(r);
    this.questions = questionsFor(this.record);
    const hs: MockSession[] = [];
    for (let i = this.record.mockSessions.length - 1; i >= 0; i--) {
      if (this.record.mockSessions[i].finished) {
        hs.push(this.record.mockSessions[i]);
      }
    }
    this.history = hs;
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
  }

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private currentQuestion(): string {
    if (this.session === null) {
      return '';
    }
    const idx = this.session.turns.length;
    if (idx >= this.questions.length) {
      return '';
    }
    return this.questions[idx];
  }

  private startSession(): void {
    if (this.questions.length < QUESTION_COUNT) {
      this.toast('准备题不足 3 道，请返回详情页重新生成准备包');
      return;
    }
    this.session = {
      id: 'mock_' + Date.now().toString(36),
      createdAt: Date.now(),
      turns: [],
      avgStructure: 0,
      avgContent: 0,
      avgExpression: 0,
      summary: '',
      finished: false,
      fallback: false
    };
    this.answerText = '';
    this.showFeedback = false;
    this.recording = false;
  }

  private async submitAnswer(): Promise<void> {
    if (this.session === null || this.record === null || this.evaluating || this.showFeedback) {
      return;
    }
    const answer = this.answerText.trim();
    if (answer.length < 2) {
      this.toast('先说说你的回答，哪怕只讲要点');
      return;
    }
    if (this.recording) {
      if (this.voice !== null) {
        this.voice.stop();
      }
      this.recording = false;
    }
    const question = this.currentQuestion();
    this.evaluating = true;
    try {
      const ev = await evaluateAnswer(this.record, question, answer);
      const turn: MockTurn = {
        question: question,
        answer: answer,
        feedback: ev.feedback,
        structure: ev.structure,
        content: ev.content,
        expression: ev.expression
      };
      this.session.turns.push(turn);
      // 重新赋值触发 @Local 刷新（题号、进度依赖 turns.length）
      this.session = JSON.parse(JSON.stringify(this.session)) as MockSession;
      this.showFeedback = true;
    } catch (err) {
      this.toast('点评失败，请重试');
    }
    this.evaluating = false;
  }

  private nextStep(): void {
    if (this.session === null) {
      return;
    }
    if (this.session.turns.length >= QUESTION_COUNT) {
      this.finishSession();
    } else {
      this.showFeedback = false;
      this.answerText = '';
    }
  }

  private async finishSession(): Promise<void> {
    if (this.session === null || this.record === null || this.finishing) {
      return;
    }
    this.finishing = true;
    const report = summarize(this.session.turns);
    try {
      const rec: ApplicationRecord = cloneRecord(this.record);
      rec.mockSessions.push(report);
      await appStore.update(rec);
      this.session = report;
      this.loadRecord();
    } catch (err) {
      this.session = report;
      this.toast('报告已生成，但保存本机失败');
    }
    this.finishing = false;
  }

  private toggleVoice(): void {
    if (this.evaluating || this.showFeedback) {
      return;
    }
    if (this.recording) {
      if (this.voice !== null) {
        this.voice.stop();
      }
      this.recording = false;
      return;
    }
    this.recording = true;
    startVoice(this.uiContext(),
      (partial: string) => {
        this.answerText = partial;
      },
      (finalText: string) => {
        this.answerText = finalText;
        this.recording = false;
        this.voice = null;
      },
      (msg: string) => {
        this.recording = false;
        this.voice = null;
        this.toast(msg);
      }).then((handle: VoiceHandle | null) => {
      if (handle === null) {
        this.recording = false;
        this.voice = null;
      } else if (!this.recording) {
        handle.cancel();
      } else {
        this.voice = handle;
      }
    });
  }

  private resetAndRetry(): void {
    this.session = null;
    this.showFeedback = false;
    this.answerText = '';
  }

  @Builder
  scorePill(label: string, value: number) {
    Column({ space: 2 }) {
      Text(value.toFixed(1))
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(COLOR_PRIMARY)
      Text(label)
        .fontSize(11)
        .fontColor(COLOR_SUB)
    }
    .layoutWeight(1)
    .padding({ top: 10, bottom: 10 })
    .backgroundColor('#F7F9FC')
    .borderRadius(12)
  }

  @Builder
  reportCard(s: MockSession) {
    Column({ space: 12 }) {
      Row() {
        Text('模拟面试报告')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_TEXT)
        Blank()
        Text(s.fallback ? '本地规则点评' : 'AI 点评')
          .fontSize(11)
          .fontColor(s.fallback ? COLOR_WARN : COLOR_OK)
          .backgroundColor(s.fallback ? '#FEF3C7' : '#DDF3E6')
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .borderRadius(10)
      }
      .width('100%')

      Text(s.summary)
        .fontSize(13)
        .fontColor(COLOR_TEXT)
        .lineHeight(21)
        .width('100%')

      Row({ space: 8 }) {
        this.scorePill('结构', s.avgStructure)
        this.scorePill('内容', s.avgContent)
        this.scorePill('表达', s.avgExpression)
      }
      .width('100%')

      ForEach(s.turns, (t: MockTurn, i: number) => {
        Column({ space: 6 }) {
          Text(`第 ${i + 1} 题 · ${t.question}`)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_PRIMARY)
            .width('100%')
          Text('我的回答：' + t.answer)
            .fontSize(12)
            .fontColor(COLOR_SUB)
            .lineHeight(19)
            .width('100%')
          Text(t.feedback)
            .fontSize(13)
            .fontColor(COLOR_TEXT)
            .lineHeight(20)
            .width('100%')
            .padding(10)
            .backgroundColor('#F7F9FC')
            .borderRadius(10)
          Text(`结构 ${t.structure} · 内容 ${t.content} · 表达 ${t.expression}`)
            .fontSize(11)
            .fontColor(COLOR_SUB)
            .width('100%')
        }
        .width('100%')
        .padding({ top: 8 })
        .border({ width: { top: 1 }, color: '#EEF1F6' })
      }, (t: MockTurn, i: number) => i + '_' + t.question)

      Row({ space: 10 }) {
        Button('再练一遍')
          .fontSize(14)
          .fontColor('#FFFFFF')
          .backgroundColor(COLOR_ACCENT)
          .height(42)
          .layoutWeight(1)
          .borderRadius(12)
          .onClick(() => {
            this.resetAndRetry();
          })
        Button('返回详情')
          .fontSize(14)
          .fontColor(COLOR_PRIMARY)
          .backgroundColor('#EDF1F7')
          .height(42)
          .layoutWeight(1)
          .borderRadius(12)
          .onClick(() => {
            this.pathStack.pop();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(COLOR_CARD)
    .borderRadius(16)
  }

  build() {
    NavDestination() {
      if (this.record === null) {
        Column({ space: 10 }) {
          Text('投递记录不存在')
            .fontSize(15)
            .fontColor(COLOR_TEXT)
          Button('返回')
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
            // 上下文
            Row({ space: 8 }) {
              Text(this.record.company)
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(COLOR_TEXT)
              Text(this.record.role.length > 0 ? this.record.role : '岗位待补')
                .fontSize(13)
                .fontColor(COLOR_SUB)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.record.stage as string)
                .fontSize(11)
                .fontColor(stageColor(this.record.stage as string))
                .backgroundColor(stageBg(this.record.stage as string))
                .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                .borderRadius(10)
            }
            .width('100%')
            .padding(14)
            .backgroundColor(COLOR_CARD)
            .borderRadius(14)
            .alignItems(VerticalAlign.Center)

            if (this.session === null) {
              // 开场说明
              Column({ space: 10 }) {
                Text('模拟面试 · 3 题')
                  .fontSize(17)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(COLOR_TEXT)
                  .width('100%')
                Text(`会根据「${this.record.company}」的岗位准备包出 3 道题：每题你打字或说话回答，Agent 立刻给点评（结构 / 内容 / 表达各 1–10 分），3 题结束后生成综合报告。`)
                  .fontSize(13)
                  .fontColor(COLOR_SUB)
                  .lineHeight(21)
                  .width('100%')
                ForEach(this.questions, (q: string, i: number) => {
                  Row({ space: 8 }) {
                    Text(`${i + 1}`)
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(COLOR_ACCENT)
                      .width(16)
                    Text(q)
                      .fontSize(13)
                      .fontColor(COLOR_TEXT)
                      .lineHeight(20)
                      .layoutWeight(1)
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Top)
                }, (q: string, i: number) => i + '_' + q)
                Button('开始模拟面试（3 题）')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF')
                  .backgroundColor(COLOR_ACCENT)
                  .height(46)
                  .width('100%')
                  .borderRadius(14)
                  .onClick(() => {
                    this.startSession();
                  })
              }
              .width('100%')
              .padding(16)
              .backgroundColor(COLOR_CARD)
              .borderRadius(16)

              // 历史报告
              if (this.history.length > 0) {
                Column({ space: 8 }) {
                  Text(`历史练习（${this.history.length}）`)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(COLOR_TEXT)
                    .width('100%')
                  ForEach(this.history, (h: MockSession) => {
                    Row({ space: 8 }) {
                      Column({ space: 2 }) {
                        Text(formatDateTime(h.createdAt))
                          .fontSize(13)
                          .fontColor(COLOR_TEXT)
                        Text(`结构 ${h.avgStructure} · 内容 ${h.avgContent} · 表达 ${h.avgExpression}`)
                          .fontSize(12)
                          .fontColor(COLOR_SUB)
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)
                      Text('查看 ›')
                        .fontSize(13)
                        .fontColor(COLOR_ACCENT)
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(COLOR_CARD)
                    .borderRadius(12)
                    .onClick(() => {
                      this.answerText = '';
                      this.showFeedback = false;
                      this.session = h;
                    })
                  }, (h: MockSession) => h.id)
                }
                .width('100%')
              }
            } else if (this.session.finished) {
              this.reportCard(this.session)
            } else {
              // 进行中
              Column({ space: 10 }) {
                Row() {
                  Text(`第 ${this.session.turns.length + 1} 题 / 共 ${QUESTION_COUNT} 题`)
                    .fontSize(13)
                    .fontColor(COLOR_ACCENT)
                    .fontWeight(FontWeight.Medium)
                  Blank()
                  if (!this.showFeedback) {
                    Text(this.recording ? '正在收音…' : '可打字或按麦克风语音作答')
                      .fontSize(11)
                      .fontColor(this.recording ? COLOR_WARN : COLOR_SUB)
                  }
                }
                .width('100%')

                Text(this.currentQuestion())
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(COLOR_TEXT)
                  .lineHeight(24)
                  .width('100%')

                if (!this.showFeedback) {
                  TextArea({ placeholder: '在这里作答：建议先说结论，再用第一/第二/最后展开，带一个数字结果', text: this.answerText })
                    .fontSize(14)
                    .fontColor(COLOR_TEXT)
                    .placeholderColor('#9AA4B2')
                    .height(120)
                    .width('100%')
                    .backgroundColor('#F3F5F9')
                    .borderRadius(12)
                    .padding(12)
                    .onChange((v: string) => {
                      this.answerText = v;
                    })
                  Row({ space: 10 }) {
                    Button(this.recording ? '停止收音' : '语音作答')
                      .fontSize(14)
                      .fontColor(this.recording ? '#FFFFFF' : COLOR_PRIMARY)
                      .backgroundColor(this.recording ? COLOR_WARN : '#EDF1F7')
                      .height(44)
                      .width(116)
                      .borderRadius(12)
                      .onClick(() => {
                        this.toggleVoice();
                      })
                    Button(this.evaluating ? '点评中…' : '提交回答')
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
                      .fontColor('#FFFFFF')
                      .backgroundColor(COLOR_ACCENT)
                      .height(44)
                      .layoutWeight(1)
                      .borderRadius(12)
                      .enabled(!this.evaluating)
                      .onClick(() => {
                        this.submitAnswer();
                      })
                  }
                  .width('100%')
                } else {
                  // 本题点评
                  Column({ space: 8 }) {
                    Row({ space: 8 }) {
                      Text('本题点评')
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(COLOR_PRIMARY)
                      Blank()
                      Text(`结构 ${this.session.turns[this.session.turns.length - 1].structure} · 内容 ${this.session.turns[this.session.turns.length - 1].content} · 表达 ${this.session.turns[this.session.turns.length - 1].expression}`)
                        .fontSize(12)
                        .fontColor(COLOR_SUB)
                    }
                    .width('100%')
                    Text(this.session.turns[this.session.turns.length - 1].feedback)
                      .fontSize(13)
                      .fontColor(COLOR_TEXT)
                      .lineHeight(21)
                      .width('100%')
                  }
                  .width('100%')
                  .padding(12)
                  .backgroundColor('#F7F9FC')
                  .borderRadius(12)

                  Button(this.session.turns.length >= QUESTION_COUNT ? (this.finishing ? '生成报告中…' : '查看综合报告') : '下一题')
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#FFFFFF')
                    .backgroundColor(COLOR_ACCENT)
                    .height(46)
                    .width('100%')
                    .borderRadius(14)
                    .enabled(!this.finishing)
                    .onClick(() => {
                      this.nextStep();
                    })
                }
              }
              .width('100%')
              .padding(16)
              .backgroundColor(COLOR_CARD)
              .borderRadius(16)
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
    }
    .title('模拟面试')
    .backgroundColor('#F3F5F9')
  }
}
