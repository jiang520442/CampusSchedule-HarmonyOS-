import { AppContainer } from '../common/AppContainer';
import { AppConstants, PeriodSlot } from '../common/AppConstants';
import { AppTheme, courseDeepInk, courseSoftTint } from '../common/AppTheme';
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
import { HmFabButton, HmIcon } from '../components/HmNative';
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
  @State topBarPressKey: string = ''
  @State pressedCourseKey: string = ''
  @State bottomNavPress: string = ''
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
  private lastSwipeFlipMs: number = 0;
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

  /** 左右滑动翻周：左滑下一周、右滑上一周；带节流与非阻塞周次浮标提示 */
  private handleWeekSwipe(event: GestureEvent): void {
    const offsetX: number = event.offsetX;
    if (Math.abs(offsetX) < 48) {
      return;
    }
    const nowMs: number = Date.now();
    if (nowMs - this.lastSwipeFlipMs < 350) {
      return;
    }
    this.lastSwipeFlipMs = nowMs;
    if (offsetX < 0) {
      if (this.currentWeek < this.semesterConf.totalWeeks) {
        this.shiftWeek(1);
      } else {
        this.getUIContext().getPromptAction().showToast({
          message: `已到最后一教学周（第 ${this.semesterConf.totalWeeks} 周）`
        });
      }
    } else {
      if (this.currentWeek > 1) {
        this.shiftWeek(-1);
      } else {
        this.getUIContext().getPromptAction().showToast({ message: '已经是第 1 周' });
      }
    }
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
    this.navStack.pushPath({ name: RouteNames.TASK_CENTER, param: param }, { animated: false });
  }

  private openGrades(): void {
    const param: EmptyRouteParam = { from: 'week' };
    this.navStack.pushPath({ name: RouteNames.GRADES, param: param }, { animated: false });
  }

  private openSettings(): void {
    const param: EmptyRouteParam = { from: 'week' };
    this.navStack.pushPath({ name: RouteNames.SETTINGS, param: param }, { animated: false });
  }

  private isTodayColumn(dayOfWeek: number): boolean {
    return this.isCurrentWeek && this.todayDayIndex === dayOfWeek;
  }

  @Builder
  TopBar() {
    Row() {
      Column({ space: 3 }) {
        Text(this.semesterConf.semesterName)
          .fontSize(AppTheme.FONT_CAPTION)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: AppTheme.SPACE_SM }) {
          Text(`第 ${this.currentWeek} 周`)
            .fontSize(AppTheme.FONT_HEADLINE)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          if (this.isCurrentWeek) {
            Text('本周')
              .fontSize(AppTheme.FONT_MICRO)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.brand_primary'))
              .backgroundColor($r('app.color.brand_soft'))
              .borderRadius(AppTheme.RADIUS_PILL)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          }
        }
        .alignItems(VerticalAlign.Center)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ right: AppTheme.SPACE_SM })

      // 原生胶囊分段周次切换器：上一周 / 回到本周 / 下一周
      Row({ space: 0 }) {
        Button() {
          HmIcon({
            iconKind: 'left',
            iconSizeValue: 16,
            iconColorValue: this.currentWeek > 1
              ? $r('app.color.brand_primary') : $r('app.color.text_tertiary')
          })
        }
        .type(ButtonType.Circle)
        .width(32)
        .height(32)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .enabled(this.currentWeek > 1)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.88 })
        .backgroundColor(this.topBarPressKey === ('prev') ? ($r('app.color.bg_pressed_neutral')) : (Color.Transparent))
    .onTouch((ev: TouchEvent): void => {
      if (ev.type === TouchType.Down) {
        this.topBarPressKey = 'prev'
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.topBarPressKey = ''
      }
    })
        .onClick((): void => {
          this.shiftWeek(-1);
        })

        Text('今天')
          .fontSize(AppTheme.FONT_SMALL)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.brand_primary'))
          .textAlign(TextAlign.Center)
          .height(32)
          .padding({ left: 10, right: 10 })
          .borderRadius(AppTheme.RADIUS_PILL)
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
          .backgroundColor(this.topBarPressKey === ('today') ? ($r('app.color.bg_pressed_neutral')) : (Color.Transparent))
    .onTouch((ev: TouchEvent): void => {
      if (ev.type === TouchType.Down) {
        this.topBarPressKey = 'today'
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.topBarPressKey = ''
      }
    })
          .onClick((): void => {
            this.goCurrentWeek();
          })

        Button() {
          HmIcon({
            iconKind: 'right',
            iconSizeValue: 16,
            iconColorValue: this.currentWeek < this.semesterConf.totalWeeks
              ? $r('app.color.brand_primary') : $r('app.color.text_tertiary')
          })
        }
        .type(ButtonType.Circle)
        .width(32)
        .height(32)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .enabled(this.currentWeek < this.semesterConf.totalWeeks)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.88 })
        .backgroundColor(this.topBarPressKey === ('next') ? ($r('app.color.bg_pressed_neutral')) : (Color.Transparent))
    .onTouch((ev: TouchEvent): void => {
      if (ev.type === TouchType.Down) {
        this.topBarPressKey = 'next'
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.topBarPressKey = ''
      }
    })
        .onClick((): void => {
          this.shiftWeek(1);
        })
      }
      .height(36)
      .alignItems(VerticalAlign.Center)
      .backgroundColor($r('app.color.bg_subtle'))
      .borderRadius(AppTheme.RADIUS_PILL)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({
      left: AppTheme.PAGE_HORIZONTAL,
      right: AppTheme.PAGE_HORIZONTAL,
      top: AppTheme.SPACE_MD,
      bottom: AppTheme.SPACE_SM
    })
    .backgroundColor($r('app.color.bg_page'))
  }

  @Builder
  WeekHeaderRow() {
    Row() {
      Column() {
        Text('节次')
          .fontSize(AppTheme.FONT_MICRO)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width(AppTheme.TIME_COLUMN_WIDTH)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      ForEach(this.weekDayDates, (dateText: string, dayOffset: number) => {
        Column({ space: 3 }) {
          Text(AppConstants.WEEKDAY_FULL_LABELS[dayOffset])
            .fontSize(AppTheme.FONT_CAPTION)
            .fontWeight(this.isTodayColumn(dayOffset + 1) ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.isTodayColumn(dayOffset + 1)
              ? $r('app.color.brand_primary')
              : $r('app.color.text_primary'))
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor(this.isTodayColumn(dayOffset + 1)
              ? $r('app.color.brand_soft') : Color.Transparent)
            .borderRadius(AppTheme.RADIUS_PILL)
          Text(dateText)
            .fontSize(10)
            .fontColor(this.isTodayColumn(dayOffset + 1)
              ? $r('app.color.brand_primary') : $r('app.color.text_tertiary'))
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }, (dateText: string, dayOffset: number): string =>
        `h_${dayOffset}_${dateText}_${this.isTodayColumn(dayOffset + 1) ? 1 : 0}`)
    }
    .width('100%')
    .height(AppTheme.GRID_HEADER_HEIGHT)
    .alignItems(VerticalAlign.Center)
    .padding({ left: 6, right: 6 })
    .backgroundColor($r('app.color.bg_page'))
    .border({ width: { bottom: 1 }, color: $r('app.color.divider') })
  }

  @Builder
  TimeColumn() {
    Column() {
      ForEach(AppConstants.DEFAULT_PERIODS, (slot: PeriodSlot) => {
        Column({ space: 2 }) {
          Text(`${slot.periodIndex}`)
            .fontSize(AppTheme.FONT_SMALL)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
          Text(periodTimeLabel(slot.periodIndex))
            .fontSize(9)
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
              // 外层严格占满 slotSpan 行高，内层卡片留底部缝隙，保证跨列节次线对齐
              Column() {
                Row() {
                  Column()
                    .width(3)
                    .height('100%')
                    .backgroundColor(slotItem.colorHex)

                  Column({ space: 3 }) {
                    Text(slotItem.courseName)
                      .fontSize(11)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text_primary'))
                      .lineHeight(15)
                      .maxLines(4)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                    if (slotItem.locationName.length > 0) {
                      Text(slotItem.locationName)
                        .fontSize(9)
                        .fontColor(courseDeepInk(slotItem.colorHex))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width('100%')
                    }
                  }
                  .layoutWeight(1)
                  .height('100%')
                  .padding({ left: 5, right: 3, top: 4, bottom: 4 })
                  .justifyContent(FlexAlign.Center)
                  .alignItems(HorizontalAlign.Start)
                }
                .width('100%')
                .height('100%')
                .clip(true)
                .backgroundColor(courseSoftTint(slotItem.colorHex, 0.15))
                .borderRadius(AppTheme.RADIUS_MD)
                .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
                .backgroundColor(this.pressedCourseKey === (`card_${slotItem.slotKey}`) ? (courseSoftTint(slotItem.colorHex, 0.28)) : (courseSoftTint(slotItem.colorHex, 0.15)))
    .onTouch((ev: TouchEvent): void => {
      if (ev.type === TouchType.Down) {
        this.pressedCourseKey = `card_${slotItem.slotKey}`
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.pressedCourseKey = ''
      }
    })
                .onClick((): void => {
                  this.openCourseDetail(slotItem.courseId);
                })
              }
              .width('100%')
              .height(slotItem.slotSpan * AppTheme.GRID_ROW_HEIGHT)
              .padding({ left: 2, right: 2, bottom: AppTheme.CELL_GAP })
            }
          }, (slotItem: DaySlotItem): string => `${slotItem.slotKey}_${slotItem.colorHex}`)
        }
        .layoutWeight(1)
        .backgroundColor(this.isTodayColumn(dayIndex + 1)
          ? $r('app.color.today_column_bg') : Color.Transparent)
      }, (slots: DaySlotItem[], dayIndex: number): string =>
        `d_${dayIndex}_${this.isTodayColumn(dayIndex + 1) ? 1 : 0}_${slots.map((slotItem: DaySlotItem): string =>
          `${slotItem.slotKey}_${slotItem.colorHex}`).join('|')}`)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 6, right: 6, top: 4, bottom: 12 })
  }

  @Builder
  BottomNavCell(iconKind: string, labelText: string, isActive: boolean, targetKind: string) {
    Column({ space: 3 }) {
      HmIcon({
        iconKind: iconKind,
        iconSizeValue: 22,
        iconColorValue: isActive ? $r('app.color.brand_primary') : $r('app.color.text_secondary')
      })
      Text(labelText)
        .fontSize(AppTheme.FONT_MICRO)
        .fontWeight(isActive ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(isActive ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
    }
    .layoutWeight(1)
    .height(AppTheme.NAV_BOTTOM_HEIGHT)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.bottomNavPress === targetKind ? $r('app.color.bg_subtle') : Color.Transparent)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .onTouch((ev: TouchEvent): void => {
      if (ev.type === TouchType.Down) {
        this.bottomNavPress = targetKind;
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.bottomNavPress = '';
      }
    })
    .onClick((): void => {
      if (targetKind === 'tasks') {
        this.openTaskCenter();
      } else if (targetKind === 'grades') {
        this.openGrades();
      } else if (targetKind === 'settings') {
        this.openSettings();
      }
    })
  }

  @Builder
  BottomBar() {
    Row() {
      this.BottomNavCell('calendar', '课表', true, 'week')
      this.BottomNavCell('tasks', '作业', false, 'tasks')
      this.BottomNavCell('grades', '成绩', false, 'grades')
      this.BottomNavCell('settings', '设置', false, 'settings')
    }
    .width('100%')
    .height(AppTheme.NAV_BOTTOM_HEIGHT)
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
          Stack({ alignContent: Alignment.Top }) {
            Scroll() {
              Column() {
                if (this.courseList.length === 0) {
                  Row({ space: AppTheme.SPACE_SM }) {
                    HmIcon({
                      iconKind: 'calendar_plus',
                      iconSizeValue: 18,
                      iconColorValue: $r('app.color.brand_primary')
                    })
                    Text('还没有课程')
                      .fontSize(AppTheme.FONT_SMALL)
                      .fontColor($r('app.color.text_primary'))
                      .fontWeight(FontWeight.Medium)
                    Text('点右下角 + 添加第一门课')
                      .fontSize(AppTheme.FONT_SMALL)
                      .fontColor($r('app.color.brand_primary'))
                      .layoutWeight(1)
                      .textAlign(TextAlign.End)
                  }
                  .width('100%')
                  .padding({ left: AppTheme.SPACE_MD, right: AppTheme.SPACE_MD, top: 10, bottom: 10 })
                  .backgroundColor($r('app.color.brand_soft'))
                  .borderRadius(AppTheme.RADIUS_MD)
                  .alignItems(VerticalAlign.Center)
                  .margin({ left: 6, right: 6, top: 10, bottom: 4 })
                }

                this.ScheduleGrid()
              }
              .width('100%')
            }
            .width('100%')
            .height('100%')
            .scrollBar(BarState.Off)
            .align(Alignment.TopStart)

          }
          .layoutWeight(1)
          .width('100%')
          // 横向滑动翻周与纵向滚动网格互不干扰：仅响应明确的左右手势
          .parallelGesture(
            PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 32 })
              .onActionEnd((event: GestureEvent): void => {
                this.handleWeekSwipe(event);
              })
          )
        }

        this.BottomBar()
      }
      .width('100%')
      .height('100%')

      // 悬浮刷新入口：直径 48vp，右边距 20vp，与下方 56vp 主按钮（右距 16vp）圆心同轴，间距 12vp
      HmFabButton({
        isPrimaryFab: false,
        iconKind: 'refresh',
        onAction: (): void => {
          this.manualRefresh();
        }
      })
        .margin({ right: 20, bottom: AppTheme.NAV_BOTTOM_HEIGHT + 14 + 56 + 12 })

      // 悬浮添加入口：空态文案指向此处，必须真实存在
      HmFabButton({
        isPrimaryFab: true,
        iconKind: 'plus',
        onAction: (): void => {
          this.openCourseCreate();
        }
      })
        .margin({ right: 16, bottom: AppTheme.NAV_BOTTOM_HEIGHT + 14 })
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
