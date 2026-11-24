import { AppTheme } from '../common/AppTheme';

/**
 * 数值步进控件（节次 / 周次选择）。
 * 用 @Prop 接收值以保证刷新，回调把新值交回父组件，避免父组件状态与显示脱节。
 */
@Component
export struct StepperControl {
  @Prop stepValue: number = 1;
  @Prop stepMin: number = 1;
  @Prop stepMax: number = 20;
  @Prop stepSuffix: string = '';
  onStepChange: (nextValue: number) => void = () => {
  };

  build() {
    Row({ space: 4 }) {
      Button() {
        Text('−')
          .fontSize(18)
          .fontColor(this.stepValue > this.stepMin
            ? $r('app.color.text_primary')
            : $r('app.color.text_tertiary'))
      }
      .type(ButtonType.Circle)
      .width(30)
      .height(30)
      .backgroundColor($r('app.color.bg_subtle'))
      .enabled(this.stepValue > this.stepMin)
      .onClick((): void => {
        if (this.stepValue > this.stepMin) {
          this.onStepChange(this.stepValue - 1);
        }
      })

      Text(`${this.stepValue}${this.stepSuffix}`)
        .fontSize(AppTheme.FONT_SMALL)
        .fontColor($r('app.color.text_primary'))
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .width(56)

      Button() {
        Text('+')
          .fontSize(18)
          .fontColor(this.stepValue < this.stepMax
            ? $r('app.color.text_primary')
            : $r('app.color.text_tertiary'))
      }
      .type(ButtonType.Circle)
      .width(30)
      .height(30)
      .backgroundColor($r('app.color.bg_subtle'))
      .enabled(this.stepValue < this.stepMax)
      .onClick((): void => {
        if (this.stepValue < this.stepMax) {
          this.onStepChange(this.stepValue + 1);
        }
      })
    }
    .alignItems(VerticalAlign.Center)
  }
}
