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
            this.InfoRow('数据存储', 'RelationalStore（课程 / 事项 / 成绩）+ Preferences')
            Divider().color($r('app.color.divider'))
            this.InfoRow('兼容版本', 'HarmonyOS 5.0.0 及以上')
          }
          .width('100%')
          .padding({ left: AppTheme.SPACE_LG, right: AppTheme.SPACE_LG })
          .backgroundColor($r('app.color.bg_card'))
          .borderRadius(AppTheme.RADIUS_LG)

          this.ParagraphBlock('能做什么',
            '以周为单位浏览课表，支持单双周与离散/区间周次过滤；课程支持手动录入、编辑与删除，并在保存前做时间冲突检测；'
              + '作业与考试可登记截止时间并显示倒计时；教务系统账号密码登录后可同时抓取课表与各学期成绩（含补考、重修），'
              + '成绩页按学年学期查看、统计与筛选；一份 JSON 可导出课表、事项、成绩与学期配置，导入自动识别并只替换文件包含的部分；'
              + '学期起止日期可配置，自动推算当前教学周。')

          this.ParagraphBlock('数据与隐私',
            '全部课程、事项、成绩与学期配置仅保存在本机应用沙箱内，不上传服务器、不采集个人信息。'
              + '教务系统导入在应用内 WebView 中完成，学号与密码只提交给你所访问的学校教务系统；'
              + '默认不保存登录态（进入导入页会清除 Cookie 与缓存），只有勾选「记住账号密码」后才保留。'
              + '应用仅申请联网（教务导入）与代理提醒（课前提醒）权限。')

          this.ParagraphBlock('当前版本边界',
            `课表数据默认按 ${AppConstants.DEFAULT_PERIODS.length} 节/天展示，作息时间使用内置默认值（南宁学院 2026-2027 学年）；`
              + '桌面服务卡片尚未实现。课前提醒使用系统代理提醒，已按当前教学周过滤单双周、离散周次与结课课程，'
              + '但受模拟器提醒配额限制，真机效果仍待验证。')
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
