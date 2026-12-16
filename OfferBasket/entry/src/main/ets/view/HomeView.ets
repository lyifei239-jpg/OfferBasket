/**
 * 首页：本周日程卡 + 一句话入口 + 阶段筛选/搜索 + 投递列表。
 * 状态：V2（@Param 接收路由栈，@Local 管理筛选/搜索）
 */
import { appStore } from '../store/ApplicationStore';
import { ApplicationRecord, STAGE_ORDER } from '../model/Application';
import { RouteParam } from '../model/Route';
import { formatFull, formatTime, relativeDay, timeAgo } from '../common/DateUtil';
import {
  COLOR_ACCENT,
  COLOR_CARD,
  COLOR_LINE,
  COLOR_PRIMARY,
  COLOR_SUB,
  COLOR_TEXT
} from '../common/Constants';
import { stageBg, stageColor } from '../common/StageStyle';

@ComponentV2
export struct HomeView {
  @Param pathStack: NavPathStack = new NavPathStack();
  @Local keyword: string = '';
  @Local filterStage: string = '全部';

  private goAdd(mode: string): void {
    this.pathStack.pushPathByName('add', new RouteParam('', mode));
  }

  private goDetail(id: string): void {
    this.pathStack.pushPathByName('detail', new RouteParam(id, ''));
  }

  private countFor(stage: string): number {
    if (stage === '全部') {
      return appStore.applications.length;
    }
    let n = 0;
    for (let i = 0; i < appStore.applications.length; i++) {
      if ((appStore.applications[i].stage as string) === stage) {
        n++;
      }
    }
    return n;
  }

  private filterOptions(): string[] {
    const opts: string[] = ['全部'];
    for (let i = 0; i < STAGE_ORDER.length; i++) {
      opts.push(STAGE_ORDER[i] as string);
    }
    return opts;
  }

  private visibleList(): ApplicationRecord[] {
    const kw = this.keyword.trim().toLowerCase();
    const list: ApplicationRecord[] = [];
    for (let i = 0; i < appStore.applications.length; i++) {
      const a = appStore.applications[i];
      if (this.filterStage !== '全部' && (a.stage as string) !== this.filterStage) {
        continue;
      }
      if (kw.length > 0) {
        const hay = (a.company + ' ' + a.role + ' ' + a.notes).toLowerCase();
        if (hay.indexOf(kw) < 0) {
          continue;
        }
      }
      list.push(a);
    }
    list.sort((a: ApplicationRecord, b: ApplicationRecord) => {
      const ta = a.nextEventAt > 0 ? a.nextEventAt : 4102444800000; // 2100-01-01
      const tb = b.nextEventAt > 0 ? b.nextEventAt : 4102444800000;
      if (ta !== tb) {
        return ta - tb;
      }
      return b.updatedAt - a.updatedAt;
    });
    return list;
  }

  private heroSubtitle(): string {
    const next = appStore.nextOne();
    if (next === undefined) {
      return '暂无待办安排，说一句就记一条投递';
    }
    return `最近一场：${relativeDay(next.nextEventAt)} ${formatFull(next.nextEventAt)} · ${next.company} ${next.nextEventType}`;
  }

  private eventLine(a: ApplicationRecord): string {
    if (a.nextEventAt > 0) {
      return `${a.nextEventType} · ${formatFull(a.nextEventAt)} · ${relativeDay(a.nextEventAt)}`;
    }
    return `暂无安排 · 更新于 ${timeAgo(a.updatedAt)}`;
  }

  private initialOf(company: string): string {
    const name = company.trim();
    return name.length > 0 ? name.substring(0, 1) : '?';
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        // 顶部标题
        Row() {
          Column({ space: 2 }) {
            Text('Offer 鱼篓')
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor(COLOR_PRIMARY)
            Text('秋招投递进度管家')
              .fontSize(12)
              .fontColor(COLOR_SUB)
          }
          .alignItems(HorizontalAlign.Start)

          Blank()

          Row({ space: 8 }) {
            Text('统计')
              .fontSize(13)
              .fontColor(COLOR_PRIMARY)
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .backgroundColor(COLOR_CARD)
              .borderRadius(16)
              .onClick(() => {
                this.pathStack.pushPathByName('stats', new RouteParam('', ''));
              })
            Text('设置')
              .fontSize(13)
              .fontColor(COLOR_PRIMARY)
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .backgroundColor(COLOR_CARD)
              .borderRadius(16)
              .onClick(() => {
                this.pathStack.pushPathByName('settings', new RouteParam('', ''));
              })
          }
        }
        .width('100%')
        .padding({ top: 8 })

        // 本周日程卡（数据口径与桌面卡片一致）
        Column({ space: 8 }) {
          Row() {
            Text('本周日程')
              .fontSize(13)
              .fontColor('#A9C4E4')
            Blank()
            Text(`共 ${appStore.applications.length} 条投递`)
              .fontSize(12)
              .fontColor('#8FB0D4')
          }
          .width('100%')

          Row() {
            Text(`${appStore.weekCount()}`)
              .fontSize(38)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
            Text('场安排')
              .fontSize(14)
              .fontColor('#D3E2F4')
              .margin({ left: 6, top: 12 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)

          Text(this.heroSubtitle())
            .fontSize(13)
            .fontColor('#D3E2F4')
            .width('100%')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          ForEach(appStore.upcoming(2), (a: ApplicationRecord) => {
            Row() {
              Text(`${relativeDay(a.nextEventAt)} ${formatTime(a.nextEventAt)}`)
                .fontSize(13)
                .fontColor('#FFFFFF')
                .fontWeight(FontWeight.Medium)
              Text(`${a.company} · ${a.nextEventType}`)
                .fontSize(13)
                .fontColor('#C9D8EC')
                .margin({ left: 10 })
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              Text('查看')
                .fontSize(12)
                .fontColor('#A9C4E4')
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 7, bottom: 7 })
            .backgroundColor('#1E3A5F')
            .borderRadius(10)
            .onClick(() => {
              this.goDetail(a.id);
            })
          }, (a: ApplicationRecord) => a.id + '_' + a.nextEventAt)
        }
        .width('100%')
        .padding(16)
        .backgroundColor(COLOR_PRIMARY)
        .borderRadius(20)

        // 录入入口
        Row({ space: 10 }) {
          Button('一句话记投递')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor(COLOR_ACCENT)
            .height(46)
            .layoutWeight(1)
            .borderRadius(14)
            .onClick(() => {
              this.goAdd('');
            })
          Button('手动新建')
            .fontSize(14)
            .fontColor(COLOR_PRIMARY)
            .backgroundColor(COLOR_CARD)
            .height(46)
            .width(96)
            .borderRadius(14)
            .onClick(() => {
              this.goAdd('manual');
            })
        }
        .width('100%')

        // 搜索
        TextInput({ placeholder: '搜索公司 / 岗位 / 备注', text: this.keyword })
          .placeholderColor('#9AA4B2')
          .fontSize(14)
          .fontColor(COLOR_TEXT)
          .height(42)
          .width('100%')
          .backgroundColor(COLOR_CARD)
          .borderRadius(12)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.keyword = value;
          })

        // 阶段筛选
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.filterOptions(), (opt: string) => {
              Text(`${opt} ${this.countFor(opt)}`)
                .fontSize(13)
                .fontColor(this.filterStage === opt ? '#FFFFFF' : COLOR_SUB)
                .fontWeight(this.filterStage === opt ? FontWeight.Medium : FontWeight.Regular)
                .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                .backgroundColor(this.filterStage === opt ? COLOR_PRIMARY : COLOR_CARD)
                .borderRadius(18)
                .onClick(() => {
                  this.filterStage = opt;
                })
            }, (opt: string) => opt + '_' + this.countFor(opt))
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .align(Alignment.Start)

        // 列表标题
        Row() {
          Text('投递列表')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT)
          Blank()
          Text(`${this.visibleList().length} 条`)
            .fontSize(12)
            .fontColor(COLOR_SUB)
        }
        .width('100%')
        .padding({ top: 4 })

        // 列表 / 空态
        if (this.visibleList().length === 0) {
          Column({ space: 8 }) {
            Text('还没有投递记录，说一句记下第一条')
              .fontSize(14)
              .fontColor(COLOR_TEXT)
            Text('例如：“今天投了美团后端，周五 19 点笔试”')
              .fontSize(12)
              .fontColor(COLOR_SUB)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding({ top: 36, bottom: 36, left: 16, right: 16 })
          .backgroundColor(COLOR_CARD)
          .borderRadius(16)
          .alignItems(HorizontalAlign.Center)
        } else {
          ForEach(this.visibleList(), (a: ApplicationRecord) => {
            Column({ space: 10 }) {
              Row() {
                Text(this.initialOf(a.company))
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(COLOR_PRIMARY)
                  .width(40)
                  .height(40)
                  .lineHeight(40)
                  .textAlign(TextAlign.Center)
                  .backgroundColor('#EAF0F8')
                  .borderRadius(12)

                Column({ space: 4 }) {
                  Row({ space: 6 }) {
                    Text(a.company)
                      .fontSize(16)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(COLOR_TEXT)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(a.stage as string)
                      .fontSize(11)
                      .fontColor(stageColor(a.stage as string))
                      .backgroundColor(stageBg(a.stage as string))
                      .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                      .borderRadius(10)
                  }
                  .width('100%')

                  Text(a.role.length > 0 ? a.role : '岗位待补')
                    .fontSize(13)
                    .fontColor(COLOR_SUB)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .margin({ left: 10 })
                .layoutWeight(1)

                Text('›')
                  .fontSize(22)
                  .fontColor('#B0BAC8')
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Row() {
                Text(this.eventLine(a))
                  .fontSize(13)
                  .fontColor(a.nextEventAt > 0 ? COLOR_ACCENT : COLOR_SUB)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .width('100%')
              .padding({ top: 8 })
              .border({ width: { top: 1 }, color: COLOR_LINE })
            }
            .width('100%')
            .padding(14)
            .backgroundColor(COLOR_CARD)
            .borderRadius(16)
            .onClick(() => {
              this.goDetail(a.id);
            })
          }, (a: ApplicationRecord) => a.id + '_' + a.updatedAt + '_' + (a.nextEventAt as number) + '_' + (a.stage as string))
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 28 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
  }
}
