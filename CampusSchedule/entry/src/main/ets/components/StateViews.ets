import { AppTheme } from '../common/AppTheme';
import { HmButton, HmIcon } from './HmNative';

/**
 * 通用三态视图：加载态 / 空态 / 错误态。
 * 采用原生 Symbol 图标替代 emoji，保持白底蓝点的统一视觉。
 */
@Component
export struct CampusLoadingView {
  @Prop loadingHint: string = '正在加载…';

  build() {
    Column({ space: AppTheme.SPACE_MD }) {
      LoadingProgress()
        .width(38)
        .height(38)
        .color($r('app.color.brand_primary'))
      Text(this.loadingHint)
        .fontSize(AppTheme.FONT_SMALL)
        .fontColor($r('app.color.text_secondary'))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }
}

@Component
export struct CampusEmptyView {
  @Prop emptyTitle: string = '这里还什么都没有';
  @Prop emptyHint: string = '';
  @Prop emptyActionText: string = '';
  onEmptyAction: () => void = () => {
  };

  build() {
    Column({ space: AppTheme.SPACE_MD }) {
      Column() {
        HmIcon({
          iconKind: 'calendar',
          iconSizeValue: 34,
          iconColorValue: $r('app.color.brand_primary')
        })
      }
      .width(72)
      .height(72)
      .borderRadius(36)
      .backgroundColor($r('app.color.brand_soft'))
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .margin({ bottom: AppTheme.SPACE_XS })

      Text(this.emptyTitle)
        .fontSize(AppTheme.FONT_LIST_TITLE)
        .fontColor($r('app.color.text_primary'))
        .fontWeight(FontWeight.Medium)
      if (this.emptyHint.length > 0) {
        Text(this.emptyHint)
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .lineHeight(20)
          .textAlign(TextAlign.Center)
          .padding({ left: AppTheme.SPACE_XL, right: AppTheme.SPACE_XL })
      }
      if (this.emptyActionText.length > 0) {
        Column() {
          HmButton({
            labelText: this.emptyActionText,
            btnVariant: 'primary',
            fullWidth: false,
            leadingIcon: 'plus',
            onAction: (): void => {
              this.onEmptyAction();
            }
          })
        }
        .margin({ top: AppTheme.SPACE_SM })
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }
}

@Component
export struct CampusErrorView {
  @Prop errorMessage: string = '出了点问题';
  @Prop retryText: string = '重试';
  onRetryAction: () => void = () => {
  };

  build() {
    Column({ space: AppTheme.SPACE_MD }) {
      Column() {
        HmIcon({
          iconKind: 'info',
          iconSizeValue: 32,
          iconColorValue: $r('app.color.danger')
        })
      }
      .width(72)
      .height(72)
      .borderRadius(36)
      .backgroundColor($r('app.color.danger_soft'))
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Text(this.errorMessage)
        .fontSize(AppTheme.FONT_SMALL)
        .fontColor($r('app.color.text_secondary'))
        .lineHeight(20)
        .textAlign(TextAlign.Center)
        .padding({ left: AppTheme.SPACE_XL, right: AppTheme.SPACE_XL })
      Column() {
        HmButton({
          labelText: this.retryText,
          btnVariant: 'tonal',
          fullWidth: false,
          onAction: (): void => {
            this.onRetryAction();
          }
        })
      }
      .margin({ top: AppTheme.SPACE_XS })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }
}
