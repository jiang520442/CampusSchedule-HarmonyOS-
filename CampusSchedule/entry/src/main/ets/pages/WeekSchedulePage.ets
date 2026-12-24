import { AppContainer } from '../common/AppContainer';
import { AppConstants, PeriodSlot } from '../common/AppConstants';
import { AppTheme } from '../common/AppTheme';
import { RouteNames, CourseDetailParam, CourseEditParam, TaskCenterParam, EmptyRouteParam } from '../common/RouteNames';
import { CourseInfo } from '../domain/CourseInfo';
import { SemesterConfig, createDefaultSemester } from '../domain/SemesterConfig';
import {
  resolveTeachingWeek,
  weekStartMs,
  formatMonthDay
} from '../domain/ScheduleRules';
import { buildDaySlots, DaySlotItem, periodTimeLabel } from '../domain/ScheduleLayout';
import { CampusLoadingView, CampusErrorView } from '../components/StateViews';
import { ReminderService } from '../common/ReminderService';
import { AppLogger } from '../common/AppLogger';

const VIEW_LOADING: number = 0;
const VIEW_READY: number = 1;
const VIEW_ERROR: number = 2;

const MS_PER_DAY: number = 24 * 60 * 60 * 1000;

/**
 * 周课表首页（FR-01）。
 * 布局：顶部周次栏 + 星期表头 + 节次网格 + 底部导航。
 * 所有网格计算在 rebuildGrid() 中完成，build() 只做渲染，不声明变量。
 */
@Component
export struct WeekSchedulePage {
  navStack: NavPathStack = new NavPathStack();

  @State courseList: CourseInfo[] = [];
  @State semesterConf: SemesterConfig = createDefaultSemester(Date.now(),
    AppConstants.DEFAULT_SEMESTER_NAME, AppConstants.DEFAULT_TOTAL_WEEKS,
    AppConstants.DEFAULT_REMIND_AHEAD);
  @State currentWeek: number = 1;
  @State viewState: number = VIEW_LOADING;
  @State errorMessage: string = '';
  @State daySlotsMatrix: DaySlotItem[][] = [];
  @State weekDayDates: string[] = [];
  @State todayDayIndex: number = 0;
  @State isCurrentWeek: boolean = true;
  @StorageLink('scheduleVersion') @Watch('onScheduleSignal') scheduleVersion: number = 0;
  /** 可见性自动刷新的节流时间戳，避免与 aboutToAppear 重复加载 */
  private lastAutoReloadMs: number = 0;
  /** 本次进程是否已按当前教学周重建过提醒（冷启动重建一次即可） */
  private hasBuiltReminders: boolean = false;

  aboutToAppear(): void {
    this.reload();
  }

  onScheduleSignal(): void {
    this.reload();
  }

  /** 手动刷新：重新读取课程与学期配置，给出即时反馈后异步重载 */
  private manualRefresh(): void {
    // toast 必须在同步流程里触发，放在 await 之后会因上下文失效而不显示
    this.getUIContext().getPromptAction().showToast({ message: '课表已刷新' });
    this.reload();
  }

  private async reload(): Promise<void> {    this.viewState = VIEW_LOADING;
    try {
      const nowMs: number = Date.now();
      const conf: SemesterConfig = await AppContainer.settingsRepo.load(nowMs);
      const list: CourseInfo[] = await AppContainer.courseRepo.listAll();
      AppLogger.info(`课表重载: 课程数=${list.length} 开学戳=${conf.startDateMs}`);
      this.semesterConf = conf;
      this.courseList = list;
      this.currentWeek = resolveTeachingWeek(conf, nowMs);
      this.rebuildGrid();
      this.viewState = VIEW_READY;

      // 冷启动时按「当前教学周」重建一次提醒：结课的、非本单双周的课自动淘汰。
      if (!this.hasBuiltReminders) {
        this.hasBuiltReminders = true;
        ReminderService.rebuildFromStorage();
      }
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '读取课表失败';
      this.errorMessage = message;
      this.viewState = VIEW_ERROR;
      AppLogger.error(`课表加载失败: ${message}`);
    }
  }

  private rebuildGrid(): void {
    const dayCount: number = this.semesterConf.showWeekend ? 7 : 5;
    const matrix: DaySlotItem[][] = [];
    for (let dayIndex: number = 1; dayIndex <= dayCount; dayIndex++) {
      matrix.push(buildDaySlots(this.courseList, this.currentWeek, dayIndex,
        AppConstants.PERIODS_PER_DAY));
    }
    this.daySlotsMatrix = matrix;

    const mondayMs: number = weekStartMs(this.semesterConf, this.currentWeek);
    const dates: string[] = [];
    for (let offset: number = 0; offset < dayCount; offset++) {
      dates.push(formatMonthDay(mondayMs + offset * MS_PER_DAY));
    }
    this.weekDayDates = dates;

    const todayDate: Date = new Date(Date.now());
    const jsDay: number = todayDate.getDay();
    this.todayDayIndex = jsDay === 0 ? 7 : jsDay;
    this.isCurrentWeek = resolveTeachingWeek(this.semesterConf, Date.now()) === this.currentWeek;
  }

  private shiftWeek(delta: number): void {
    const target: number = this.currentWeek + delta;
    if (target < 1 || target > this.semesterConf.totalWeeks) {
      return;
    }
    this.currentWeek = target;
    this.rebuildGrid();
  }

  private goCurrentWeek(): void {
    this.currentWeek = resolveTeachingWeek(this.semesterConf, Date.now());
    this.rebuildGrid();
  }

  private openCourseDetail(courseId: string): void {
    const param: CourseDetailParam = { courseId: courseId };
    this.navStack.pushPath({ name: RouteNames.COURSE_DETAIL, param: param });
  }

  private openCourseCreate(): void {
    const param: CourseEditParam = { courseId: '' };
    this.navStack.pushPath({ name: RouteNames.COURSE_EDIT, param: param });
  }

  private openTaskCenter(): void {
    const param: TaskCenterParam = { tabIndex: 0 };
    this.navStack.pushPath({ name: RouteNames.TASK_CENTER, param: param });
  }

  private openGrades(): void {
    const param: EmptyRouteParam = { from: 'week' };
    this.navStack.pushPath({ name: RouteNames.GRADES, param: param });
  }

  private openSettings(): void {
    const param: EmptyRouteParam = { from: 'week' };
    this.navStack.pushPath({ name: RouteNames.SETTINGS, param: param });
  }

  private isTodayColumn(dayOfWeek: number): boolean {
    return this.isCurrentWeek && this.todayDayIndex === dayOfWeek;
  }

  @Builder
  TopBar() {
    Row() {
      Column({ space: 2 }) {
        Text(this.semesterConf.semesterName)
          .fontSize(AppTheme.FONT_CAPTION)
          .fontColor($r('app.color.text_secondary'))
        Row({ space: AppTheme.SPACE_SM }) {
          Text(`第 ${this.currentWeek} 周`)
            .fontSize(AppTheme.FONT_HEADLINE)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          if (this.isCurrentWeek) {
            Text('本周')
              .fontSize(10)
              .fontColor($r('app.color.brand_primary'))
              .backgroundColor($r('app.color.brand_soft'))
              .borderRadius(AppTheme.RADIUS_PILL)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          }
        }
        .alignItems(VerticalAlign.Center)
      }
      .alignItems(HorizontalAlign.Start)

      Blank()

      Row({ space: 6 }) {
        Button() {
          Text('‹')
            .fontSize(20)
            .fontColor($r('app.color.text_primary'))
        }
        .type(ButtonType.Circle)
        .width(34)
        .height(34)
        .backgroundColor($r('app.color.bg_subtle'))
        .onClick((): void => {
          this.shiftWeek(-1);
        })

        Button() {
          Text('今天')
            .fontSize(AppTheme.FONT_SMALL)
            .fontColor($r('app.color.text_primary'))
        }
        .type(ButtonType.Capsule)
        .height(34)
        .padding({ left: AppTheme.SPACE_MD, right: AppTheme.SPACE_MD })
        .backgroundColor($r('app.color.bg_subtle'))
        .onClick((): void => {
          this.goCurrentWeek();
        })

        Button() {
          Text('›')
            .fontSize(20)
            .fontColor($r('app.color.text_primary'))
        }
        .type(ButtonType.Circle)
        .width(34)
        .height(34)
        .backgroundColor($r('app.color.bg_subtle'))
        .onClick((): void => {
          this.shiftWeek(1);
        })
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({
      left: AppTheme.SPACE_LG,
      right: AppTheme.SPACE_LG,
      top: AppTheme.SPACE_MD,
      bottom: AppTheme.SPACE_SM
    })
  }

  @Builder
  WeekHeaderRow() {
    Row() {
      Column() {
        Text('节次')
          .fontSize(10)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width(AppTheme.TIME_COLUMN_WIDTH)
      .justifyContent(FlexAlign.Center)

      ForEach(this.weekDayDates, (dateText: string, dayOffset: number) => {
        Column({ space: 2 }) {
          Text(AppConstants.WEEKDAY_LABELS[dayOffset])
            .fontSize(AppTheme.FONT_SMALL)
            .fontWeight(this.isTodayColumn(dayOffset + 1) ? FontWeight.Bold : FontWeight.Normal)
            .fontColor(this.isTodayColumn(dayOffset + 1)
              ? $r('app.color.brand_primary')
              : $r('app.color.text_primary'))
          Text(dateText)
            .fontSize(9)
            .fontColor($r('app.color.text_tertiary'))
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }, (dateText: string, dayOffset: number): string => `h_${dayOffset}_${dateText}`)
    }
    .width('100%')
    .height(AppTheme.GRID_HEADER_HEIGHT)
    .alignItems(VerticalAlign.Center)
    .padding({ left: 4, right: 4 })
  }

  @Builder
  TimeColumn() {
    Column() {
      ForEach(AppConstants.DEFAULT_PERIODS, (slot: PeriodSlot) => {
        Column({ space: 1 }) {
          Text(`${slot.periodIndex}`)
            .fontSize(AppTheme.FONT_SMALL)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
          Text(periodTimeLabel(slot.periodIndex))
            .fontSize(8)
            .fontColor($r('app.color.text_tertiary'))
        }
        .width('100%')
        .height(AppTheme.GRID_ROW_HEIGHT)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }, (slot: PeriodSlot): string => `p_${slot.periodIndex}`)
    }
    .width(AppTheme.TIME_COLUMN_WIDTH)
  }

  @Builder
  ScheduleGrid() {
    Row() {
      this.TimeColumn()

      ForEach(this.daySlotsMatrix, (slots: DaySlotItem[], dayIndex: number) => {
        Column() {
          ForEach(slots, (slotItem: DaySlotItem) => {
            if (slotItem.isBlank) {
              Column()
                .width('100%')
                .height(slotItem.slotSpan * AppTheme.GRID_ROW_HEIGHT)
            } else {
              Column({ space: 1 }) {
                Text(slotItem.courseName)
                  .fontSize(10)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Color.White)
                  .maxLines(4)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
                if (slotItem.locationName.length > 0) {
                  Text(slotItem.locationName)
                    .fontSize(8)
                    .fontColor(Color.White)
                    .opacity(0.9)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                }
              }
              .width('100%')
              .height(slotItem.slotSpan * AppTheme.GRID_ROW_HEIGHT - AppTheme.CELL_GAP)
              .padding(3)
              .backgroundColor(slotItem.colorHex)
              .borderRadius(AppTheme.RADIUS_SM)
              .alignItems(HorizontalAlign.Start)
              .justifyContent(FlexAlign.Center)
              .onClick((): void => {
                this.openCourseDetail(slotItem.courseId);
              })
            }
          }, (slotItem: DaySlotItem): string => slotItem.slotKey)
        }
        .layoutWeight(1)
        .padding({ left: 2, right: 2 })
      }, (slots: DaySlotItem[], dayIndex: number): string =>
        `d_${dayIndex}_${slots.map((slotItem: DaySlotItem): string => slotItem.slotKey).join('|')}`)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 4, right: 4 })
  }

  @Builder
  BottomBar() {
    Row() {
      Column({ space: 2 }) {
        Text('课表')
          .fontSize(AppTheme.FONT_SMALL)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.brand_primary'))
        Text('●')
          .fontSize(6)
          .fontColor($r('app.color.brand_primary'))
      }
      .layoutWeight(1)
      .height(AppTheme.TOUCH_MIN)
      .justifyContent(FlexAlign.Center)

      Column({ space: 2 }) {
        Text('作业')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
      }
      .layoutWeight(1)
      .height(AppTheme.TOUCH_MIN)
      .justifyContent(FlexAlign.Center)
      .onClick((): void => {
        this.openTaskCenter();
      })

      Column({ space: 2 }) {
        Text('成绩')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
      }
      .layoutWeight(1)
      .height(AppTheme.TOUCH_MIN)
      .justifyContent(FlexAlign.Center)
      .onClick((): void => {
        this.openGrades();
      })

      Column({ space: 2 }) {
        Text('设置')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
      }
      .layoutWeight(1)
      .height(AppTheme.TOUCH_MIN)
      .justifyContent(FlexAlign.Center)
      .onClick((): void => {
        this.openSettings();
      })
    }
    .width('100%')
    .height(56)
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: { top: 1 }, color: $r('app.color.divider') })
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        this.TopBar()
        this.WeekHeaderRow()

        if (this.viewState === VIEW_LOADING) {
          Column() {
            CampusLoadingView({ loadingHint: '正在读取课表…' })
          }
          .layoutWeight(1)
          .width('100%')
        } else if (this.viewState === VIEW_ERROR) {
          Column() {
            CampusErrorView({
              errorMessage: this.errorMessage,
              retryText: '重新加载',
              onRetryAction: (): void => {
                this.reload();
              }
            })
          }
          .layoutWeight(1)
          .width('100%')
        } else {
          Scroll() {
            Column() {
              if (this.courseList.length === 0) {
                Row({ space: AppTheme.SPACE_SM }) {
                  Text('还没有课程')
                    .fontSize(AppTheme.FONT_SMALL)
                    .fontColor($r('app.color.text_secondary'))
                  Text('点右下角 + 添加第一门课')
                    .fontSize(AppTheme.FONT_SMALL)
                    .fontColor($r('app.color.brand_primary'))
                }
                .width('100%')
                .padding(AppTheme.SPACE_MD)
                .backgroundColor($r('app.color.brand_soft'))
                .borderRadius(AppTheme.RADIUS_MD)
                .justifyContent(FlexAlign.Center)
                .margin({ bottom: AppTheme.SPACE_SM })
              }

              this.ScheduleGrid()
            }
            .width('100%')
            .padding({ left: AppTheme.SPACE_SM, right: AppTheme.SPACE_SM })
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          .align(Alignment.TopStart)
        }

        this.BottomBar()
      }
      .width('100%')
      .height('100%')

      // 悬浮刷新入口：放在添加按钮上方，手动拉取最新数据，省去重启应用
      Button() {
        Text('↻')
          .fontSize(22)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.brand_primary'))
      }
      .type(ButtonType.Circle)
      .width(44)
      .height(44)
      .backgroundColor($r('app.color.bg_card'))
      .shadow({ radius: 10, color: '#22000000', offsetX: 0, offsetY: 3 })
      // 与下方 54vp 的添加按钮右边缘对齐（而非中心对齐）：直径不同时，
      // 只有右边缘齐平，视觉上才像同一组悬浮按钮
      .margin({ right: 18, bottom: 142 })
      .onClick((): void => {
        this.manualRefresh();
      })

      // 悬浮添加入口：空态文案指向此处，必须真实存在
      Button() {
        Text('+')
          .fontSize(30)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
      }
      .type(ButtonType.Circle)
      .width(54)
      .height(54)
      .backgroundColor($r('app.color.brand_primary'))
      .shadow({ radius: 14, color: '#33000000', offsetX: 0, offsetY: 4 })
      .margin({ right: 18, bottom: 76 })
      .onClick((): void => {
        this.openCourseCreate();
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_page'))
    // 从子页面返回时课表重新可见：此处主动重载，避免依赖跨页面通知的时序。
    .onVisibleAreaChange([0.0, 1.0], (isVisible: boolean, currentRatio: number): void => {
      if (!isVisible || currentRatio < 0.9) {
        return;
      }
      const nowMs: number = Date.now();
      if (nowMs - this.lastAutoReloadMs < 800) {
        return;
      }
      this.lastAutoReloadMs = nowMs;
      this.reload();
    })
  }
}
