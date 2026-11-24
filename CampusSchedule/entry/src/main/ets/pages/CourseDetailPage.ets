import { AppContainer } from '../common/AppContainer';
import { AppConstants } from '../common/AppConstants';
import { AppTheme } from '../common/AppTheme';
import { RouteNames, CourseDetailParam, CourseEditParam } from '../common/RouteNames';
import { CourseInfo, createEmptyCourse } from '../domain/CourseInfo';
import { scheduleSummary, periodRangeLabel, weekRangeLabel, dayLabel } from '../domain/CourseFormatter';
import { courseTimeRangeText } from '../domain/ScheduleLayout';
import { CampusLoadingView, CampusErrorView } from '../components/StateViews';
import { ReminderService } from '../common/ReminderService';
import { AppLogger } from '../common/AppLogger';

/**
 * 课程详情页（FR-02）。
 * 只读展示 + 编辑/删除入口；数据按 courseId 从仓储重新读取，避免依赖上个页面的内存对象。
 */
@Component
export struct CourseDetailPage {
  navStack: NavPathStack = new NavPathStack();

  @State courseIdValue: string = '';
  @State detailCourse: CourseInfo = createEmptyCourse(AppConstants.COURSE_COLORS[0]);
  @State hasCourse: boolean = false;
  @State isLoading: boolean = true;
  @State errorMessage: string = '';

  private async loadCourse(): Promise<void> {
    this.isLoading = true;
    try {
      const list: CourseInfo[] = await AppContainer.courseRepo.listAll();
      let found: CourseInfo | undefined = undefined;
      for (let index: number = 0; index < list.length; index++) {
        if (list[index].courseId === this.courseIdValue) {
          found = list[index];
          break;
        }
      }
      if (found !== undefined) {
        this.detailCourse = found;
        this.hasCourse = true;
        this.errorMessage = '';
      } else {
        this.hasCourse = false;
        this.errorMessage = '这门课已经不存在了';
      }
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '读取课程失败';
      this.hasCourse = false;
      this.errorMessage = message;
      AppLogger.error(`课程详情加载失败: ${message}`);
    } finally {
      this.isLoading = false;
    }
  }

  private openEdit(): void {
    const param: CourseEditParam = { courseId: this.courseIdValue };
    this.navStack.pushPath({ name: RouteNames.COURSE_EDIT, param: param });
  }

  private confirmDelete(): void {
    this.getUIContext().showAlertDialog({
      title: '删除课程',
      message: `确定删除「${this.detailCourse.courseName}」吗？该操作不可撤销。`,
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: $r('app.color.danger'),
        action: (): void => {
          this.performDelete();
        }
      }
    });
  }

  private async performDelete(): Promise<void> {
    try {
      await AppContainer.courseRepo.remove(this.courseIdValue);
      AppContainer.notifyScheduleChanged();
      ReminderService.rebuildFromStorage();
      this.getUIContext().getPromptAction().showToast({ message: '已删除' });
      this.navStack.pop();
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '删除失败';
      this.getUIContext().getPromptAction().showToast({ message: `删除失败：${message}` });
      AppLogger.error(`删除课程失败: ${message}`);
    }
  }

  @Builder
  InfoRow(rowLabel: string, rowContent: string) {
    Row() {
      Text(rowLabel)
        .fontSize(AppTheme.FONT_SMALL)
        .fontColor($r('app.color.text_secondary'))
        .width(72)
      Text(rowContent.length > 0 ? rowContent : '未填写')
        .fontSize(AppTheme.FONT_BODY)
        .fontColor(rowContent.length > 0 ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))
        .layoutWeight(1)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .padding({ top: AppTheme.SPACE_MD, bottom: AppTheme.SPACE_MD })
    .alignItems(VerticalAlign.Top)
  }

  build() {
    NavDestination() {
      if (this.isLoading) {
        CampusLoadingView({ loadingHint: '正在读取课程…' })
      } else if (!this.hasCourse) {
        CampusErrorView({
          errorMessage: this.errorMessage,
          retryText: '返回课表',
          onRetryAction: (): void => {
            this.navStack.pop();
          }
        })
      } else {
        Scroll() {
          Column({ space: AppTheme.SPACE_MD }) {
            Column({ space: AppTheme.SPACE_SM }) {
              Text(this.detailCourse.courseName)
                .fontSize(AppTheme.FONT_HEADLINE)
                .fontWeight(FontWeight.Bold)
                .fontColor(Color.White)
                .width('100%')
              Text(scheduleSummary(this.detailCourse))
                .fontSize(AppTheme.FONT_SMALL)
                .fontColor(Color.White)
                .opacity(0.92)
                .width('100%')
            }
            .width('100%')
            .padding(AppTheme.SPACE_LG + 2)
            .backgroundColor(this.detailCourse.colorHex)
            .borderRadius(AppTheme.RADIUS_LG)
            .alignItems(HorizontalAlign.Start)

            Column() {
              this.InfoRow('课程名称', this.detailCourse.courseName)
              Divider().color($r('app.color.divider'))
              this.InfoRow('任课教师', this.detailCourse.teacherName)
              Divider().color($r('app.color.divider'))
              this.InfoRow('上课地点', this.detailCourse.locationName)
              Divider().color($r('app.color.divider'))
              this.InfoRow('星期', dayLabel(this.detailCourse.dayOfWeek))
              Divider().color($r('app.color.divider'))
              this.InfoRow('节次', periodRangeLabel(this.detailCourse))
              Divider().color($r('app.color.divider'))
              this.InfoRow('时间', courseTimeRangeText(this.detailCourse))
              Divider().color($r('app.color.divider'))
              this.InfoRow('周次', weekRangeLabel(this.detailCourse))
              Divider().color($r('app.color.divider'))
              this.InfoRow('备注', this.detailCourse.remarkText)
            }
            .width('100%')
            .padding({ left: AppTheme.SPACE_LG, right: AppTheme.SPACE_LG })
            .backgroundColor($r('app.color.bg_card'))
            .borderRadius(AppTheme.RADIUS_LG)

            Row({ space: AppTheme.SPACE_MD }) {
              Button('编辑课程')
                .layoutWeight(1)
                .height(AppTheme.TOUCH_MIN)
                .fontSize(AppTheme.FONT_BODY)
                .fontColor(Color.White)
                .backgroundColor($r('app.color.brand_primary'))
                .borderRadius(AppTheme.RADIUS_MD)
                .onClick((): void => {
                  this.openEdit();
                })

              Button('删除')
                .width(96)
                .height(AppTheme.TOUCH_MIN)
                .fontSize(AppTheme.FONT_BODY)
                .fontColor($r('app.color.danger'))
                .backgroundColor($r('app.color.bg_card'))
                .borderRadius(AppTheme.RADIUS_MD)
                .onClick((): void => {
                  this.confirmDelete();
                })
            }
            .width('100%')
            .margin({ top: AppTheme.SPACE_SM })
          }
          .width('100%')
          .padding(AppTheme.SPACE_LG)
        }
        .width('100%')
        .height('100%')
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
      }
    }
    .title('课程详情')
    .backgroundColor($r('app.color.bg_page'))
    .onReady((context: NavDestinationContext): void => {
      this.courseIdValue = (context.pathInfo.param as CourseDetailParam).courseId;
      this.loadCourse();
    })
    .onShown((): void => {
      if (this.courseIdValue.length > 0) {
        this.loadCourse();
      }
    })
  }
}
