import { AppTheme } from '../common/AppTheme';

/**
 * 数值步进控件（节次 / 周次 / 小时 / 提醒分钟）。
 * 外观：浅灰胶囊轨道 + 白底减/加按钮 + 居中数值，带按下高亮与缩放反馈。
 * 用 @Prop 接收值以保证刷新，回调把新值交回父组件，避免父组件状态与显示脱节。
 */
@Component
export struct StepperControl {
  @State minusPressed: boolean = false
  @State plusPressed: boolean = false
  @Prop stepValue: number = 1;
  @Prop stepMin: number = 1;
  @Prop stepMax: number = 20;
  @Prop stepSuffix: string = '';
  onStepChange: (nextValue: number) => void = () => {
  };

  build() {
    Row({ space: 2 }) {
      Button() {
        Text('−')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.stepValue > this.stepMin
            ? $r('app.color.brand_primary')
            : $r('app.color.text_tertiary'))
      }
      .type(ButtonType.Circle)
      .width(28)
      .height(28)
      .padding(0)
      .backgroundColor($r('app.color.bg_card'))
      .enabled(this.stepValue > this.stepMin)
      .opacity(this.stepValue > this.stepMin ? 1 : 0.55)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.88 })
      .backgroundColor(this.minusPressed ? ($r('app.color.brand_soft_pressed')) : ($r('app.color.bg_card')))
    .onTouch((ev: TouchEvent): void => {
      if (ev.type === TouchType.Down) {
        this.minusPressed = true
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.minusPressed = false
      }
    })
      .onClick((): void => {
        if (this.stepValue > this.stepMin) {
          this.onStepChange(this.stepValue - 1);
        }
      })

      Text(`${this.stepValue}${this.stepSuffix}`)
        .fontSize(AppTheme.FONT_SMALL)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .height(28)
        .constraintSize({ minWidth: 44 })
        .padding({ left: 4, right: 4 })

      Button() {
        Text('+')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.stepValue < this.stepMax
            ? $r('app.color.brand_primary')
            : $r('app.color.text_tertiary'))
      }
      .type(ButtonType.Circle)
      .width(28)
      .height(28)
      .padding(0)
      .backgroundColor($r('app.color.bg_card'))
      .enabled(this.stepValue < this.stepMax)
      .opacity(this.stepValue < this.stepMax ? 1 : 0.55)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.88 })
      .backgroundColor(this.plusPressed ? ($r('app.color.brand_soft_pressed')) : ($r('app.color.bg_card')))
    .onTouch((ev: TouchEvent): void => {
      if (ev.type === TouchType.Down) {
        this.plusPressed = true
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.plusPressed = false
      }
    })
      .onClick((): void => {
        if (this.stepValue < this.stepMax) {
          this.onStepChange(this.stepValue + 1);
        }
      })
    }
    .padding(2)
    .backgroundColor($r('app.color.bg_subtle'))
    .borderRadius(AppTheme.RADIUS_PILL)
    .alignItems(VerticalAlign.Center)
  }
}
