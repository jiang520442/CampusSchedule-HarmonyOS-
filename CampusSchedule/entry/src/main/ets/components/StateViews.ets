import { AppTheme } from '../common/AppTheme';

/**
 * 五态 UI 通用视图：加载态 / 空态 / 错误态。
 * 成功态由各页面自身渲染，这里不封装，避免过度抽象。
 */

@Component
export struct CampusLoadingView {
  @Prop loadingHint: string = '正在加载…';

  build() {
    Column({ space: AppTheme.SPACE_MD }) {
      LoadingProgress()
        .width(40)
        .height(40)
        .color($r('app.color.brand_primary'))
      Text(this.loadingHint)
        .fontSize(AppTheme.FONT_SMALL)
        .fontColor($r('app.color.text_secondary'))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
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
      Text('📅')
        .fontSize(44)
      Text(this.emptyTitle)
        .fontSize(AppTheme.FONT_BODY)
        .fontColor($r('app.color.text_primary'))
        .fontWeight(FontWeight.Medium)
      if (this.emptyHint.length > 0) {
        Text(this.emptyHint)
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .textAlign(TextAlign.Center)
          .padding({ left: AppTheme.SPACE_XL, right: AppTheme.SPACE_XL })
      }
      if (this.emptyActionText.length > 0) {
        Button(this.emptyActionText)
          .fontSize(AppTheme.FONT_SMALL)
          .height(AppTheme.TOUCH_MIN)
          .padding({ left: AppTheme.SPACE_XL, right: AppTheme.SPACE_XL })
          .backgroundColor($r('app.color.brand_primary'))
          .fontColor(Color.White)
          .borderRadius(AppTheme.RADIUS_PILL)
          .onClick((): void => {
            this.onEmptyAction();
          })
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
      Text('⚠️')
        .fontSize(40)
      Text(this.errorMessage)
        .fontSize(AppTheme.FONT_SMALL)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.Center)
        .padding({ left: AppTheme.SPACE_XL, right: AppTheme.SPACE_XL })
      Button(this.retryText)
        .fontSize(AppTheme.FONT_SMALL)
        .height(AppTheme.TOUCH_MIN)
        .padding({ left: AppTheme.SPACE_XL, right: AppTheme.SPACE_XL })
        .backgroundColor($r('app.color.bg_subtle'))
        .fontColor($r('app.color.text_primary'))
        .borderRadius(AppTheme.RADIUS_PILL)
        .onClick((): void => {
          this.onRetryAction();
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }
}
