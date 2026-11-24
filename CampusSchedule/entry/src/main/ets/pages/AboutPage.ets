import { AppTheme } from '../common/AppTheme';
import { AppConstants } from '../common/AppConstants';

/**
 * 关于页（FR-10）。
 * 同时承担隐私说明与使用说明的入口，符合上架准备的合规最低要求。
 */
@Component
export struct AboutPage {
  navStack: NavPathStack = new NavPathStack();

  @State appVersion: string = '1.0.0';

  @Builder
  InfoRow(rowLabel: string, rowContent: string) {
    Row() {
      Text(rowLabel)
        .fontSize(AppTheme.FONT_SMALL)
        .fontColor($r('app.color.text_secondary'))
        .width(88)
      Text(rowContent)
        .fontSize(AppTheme.FONT_SMALL)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .padding({ top: AppTheme.SPACE_MD, bottom: AppTheme.SPACE_MD })
  }

  @Builder
  ParagraphBlock(titleText: string, bodyText: string) {
    Column({ space: AppTheme.SPACE_SM }) {
      Text(titleText)
        .fontSize(AppTheme.FONT_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
      Text(bodyText)
        .fontSize(AppTheme.FONT_SMALL)
        .fontColor($r('app.color.text_secondary'))
        .lineHeight(21)
        .width('100%')
    }
    .width('100%')
    .padding(AppTheme.SPACE_LG)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_LG)
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    NavDestination() {
      Scroll() {
        Column({ space: AppTheme.SPACE_MD }) {
          Column({ space: AppTheme.SPACE_SM }) {
            Text('课程表')
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text('面向大学生校园生活的鸿蒙原生课程表')
              .fontSize(AppTheme.FONT_SMALL)
              .fontColor($r('app.color.text_secondary'))
            Text(`版本 ${this.appVersion}`)
              .fontSize(AppTheme.FONT_CAPTION)
              .fontColor($r('app.color.text_tertiary'))
          }
          .width('100%')
          .padding({ top: AppTheme.SPACE_XL, bottom: AppTheme.SPACE_MD })
          .alignItems(HorizontalAlign.Start)

          Column() {
            this.InfoRow('应用模型', 'Stage 模型')
            Divider().color($r('app.color.divider'))
            this.InfoRow('开发语言', 'ArkTS / ArkUI 声明式')
            Divider().color($r('app.color.divider'))
            this.InfoRow('状态管理', 'V1（@State / @Prop / @Link）')
            Divider().color($r('app.color.divider'))
            this.InfoRow('数据存储', 'RelationalStore + Preferences')
            Divider().color($r('app.color.divider'))
            this.InfoRow('兼容版本', 'HarmonyOS 5.0.0 及以上')
          }
          .width('100%')
          .padding({ left: AppTheme.SPACE_LG, right: AppTheme.SPACE_LG })
          .backgroundColor($r('app.color.bg_card'))
          .borderRadius(AppTheme.RADIUS_LG)

          this.ParagraphBlock('能做什么',
            '以周为单位浏览课表，支持单双周与教学周过滤；课程支持手动录入、编辑与删除，并在保存前做时间冲突检测；'
              + '作业与考试可登记截止时间并显示倒计时；学期起止日期可配置，自动推算当前教学周。')

          this.ParagraphBlock('数据与隐私',
            '全部课程与事项数据仅保存在本机应用沙箱内，不上传服务器、不采集个人信息、不申请与功能无关的权限。'
              + '卸载应用或在设置页清空数据后，本地记录会被彻底删除。')

          this.ParagraphBlock('当前版本边界',
            `课表数据默认按 ${AppConstants.DEFAULT_PERIODS.length} 节/天展示，作息时间使用内置默认值；`
              + '桌面服务卡片与课前提醒将在后续版本接入。当前构建成果以编译验证为准，未做真机实测。')
        }
        .width('100%')
        .padding({ left: AppTheme.SPACE_LG, right: AppTheme.SPACE_LG, bottom: AppTheme.SPACE_XL })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .title('关于')
    .backgroundColor($r('app.color.bg_page'))
  }
}
