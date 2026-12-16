import { execute } from '../service/AgentService';

@Entry
@ComponentV2
struct Index {
  @Local message: string = 'Offer 鱼篓';

  build() {
    Column({ space: 12 }) {
      Text(this.message)
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor('#12314F')
      Text('秋招投递进度管家 · 工程骨架已就绪')
        .fontSize(14)
        .fontColor('#666666')
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}
