import { AppContainer } from '../common/AppContainer';
import { AppConstants } from '../common/AppConstants';
import { AppTheme } from '../common/AppTheme';
import { RouteNames, EmptyRouteParam, TaskCenterParam } from '../common/RouteNames';
import { SemesterConfig, createDefaultSemester } from '../domain/SemesterConfig';
import { resolveTeachingWeek, formatDateMs, formatMonthDay, formatClockMs, isBeforeSemesterStart, semesterFirstMondayMs } from '../domain/ScheduleRules';
import { dayLabel } from '../domain/CourseFormatter';
import { CourseInfo } from '../domain/CourseInfo';
import { ReminderOccurrence } from '../domain/ReminderPlanner';
import { StepperControl } from '../components/StepperControl';
import { CampusLoadingView } from '../components/StateViews';
import { HmButton, HmIcon, HmListRow, HmSectionTitle } from '../components/HmNative';
import { ReminderService } from '../common/ReminderService';
import { AppLogger } from '../common/AppLogger';

/**
 * 设置页（FR-08）。
 * 配置项：学期名称、开学日期、总周数、课前提醒、周末显示、数据管理。
 * 采用「改完点保存」而非即时写入，避免频繁触发 Preferences flush。
 */
@Component
export struct SettingsPage {
  @State dateRowPressed: boolean = false
  @State bottomNavPress: string = ''
  navStack: NavPathStack = new NavPathStack();

  @State isLoading: boolean = true;
  @State isSaving: boolean = false;

  @State semesterNameText: string = AppConstants.DEFAULT_SEMESTER_NAME;
  @State startDateMs: number = Date.now();
  @State totalWeeks: number = AppConstants.DEFAULT_TOTAL_WEEKS;
  @State remindEnabled: boolean = true;
  @State remindAheadMinutes: number = AppConstants.DEFAULT_REMIND_AHEAD;
  @State showWeekend: boolean = true;
  @State currentWeekPreview: number = 1;
  @State weekPreviewHint: string = '';
  /** 开学日的完整展示，含星期 */
  @State startDayLabelText: string = '';
  /** 第 1 周的自然周范围 */
  @State firstWeekRangeText: string = '';
  /** 下一条课前提醒预览（与提醒排程共用同一套判定） */
  @State nextReminderText: string = '';
  @State nextReminderHint: string = '';
  @State hasNextReminder: boolean = false;
  /** 是否保留教务账号密码（与导入页复选框同步） */
  @State rememberZfAccount: boolean = false;

  private applyNextReminder(courses: CourseInfo[], conf: SemesterConfig): void {
    if (!conf.remindEnabled) {
      this.hasNextReminder = false;
      this.nextReminderText = '';
      this.nextReminderHint = '课前提醒已关闭（保存后生效）';
      return;
    }
    const nowMs: number = Date.now();
    const next: ReminderOccurrence | undefined = ReminderService.findNextReminder(courses, conf, nowMs);
    if (next === undefined) {
      this.hasNextReminder = false;
      this.nextReminderText = '';
      this.nextReminderHint = '本周没有可提醒的课程，或学期已结束';
      return;
    }
    const remindDate: Date = new Date(next.remindAtMs);
    const jsDay: number = remindDate.getDay();
    const dayOfWeek: number = jsDay === 0 ? 7 : jsDay;
    this.hasNextReminder = true;
    this.nextReminderText =
      `${formatMonthDay(next.remindAtMs)} ${dayLabel(dayOfWeek)} ${formatClockMs(next.remindAtMs)} · ${next.course.courseName}`;
    this.nextReminderHint = `${formatClockMs(next.classStartMs)} 上课`;
  }

  private async loadConfig(): Promise<void> {
    this.isLoading = true;
    try {
      const nowMs: number = Date.now();
      const conf: SemesterConfig = await AppContainer.settingsRepo.load(nowMs);
      this.semesterNameText = conf.semesterName;
      this.startDateMs = conf.startDateMs;
      this.totalWeeks = conf.totalWeeks;
      this.remindEnabled = conf.remindEnabled;
      this.remindAheadMinutes = conf.remindAheadMinutes;
      this.showWeekend = conf.showWeekend;
      this.rememberZfAccount = AppContainer.settingsRepo.loadRememberAccountSync();
      this.refreshPreview();
      const courses: CourseInfo[] = await AppContainer.courseRepo.listAll();
      this.applyNextReminder(courses, conf);
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '读取配置失败';
      this.getUIContext().getPromptAction().showToast({ message: `读取配置失败：${message}` });
      AppLogger.error(`设置页加载失败: ${message}`);
    } finally {
      this.isLoading = false;
    }
  }

  private refreshPreview(): void {
    const draft: SemesterConfig = createDefaultSemester(Date.now(), this.semesterNameText,
      this.totalWeeks, this.remindAheadMinutes);
    draft.startDateMs = this.startDateMs;

    const jsDay: number = new Date(this.startDateMs).getDay();
    const dayIndex: number = jsDay === 0 ? 7 : jsDay;
    this.startDayLabelText = `${formatDateMs(this.startDateMs)}（${AppConstants.WEEKDAY_FULL_LABELS[dayIndex - 1]}）`;

    const firstMonday: number = semesterFirstMondayMs(draft);
    const lastDayMs: number = firstMonday + 6 * 24 * 60 * 60 * 1000;
    this.firstWeekRangeText = `第 1 周：${formatMonthDay(firstMonday)} ~ ${formatMonthDay(lastDayMs)}`;

    this.currentWeekPreview = resolveTeachingWeek(draft, Date.now());
    if (isBeforeSemesterStart(draft, Date.now())) {
      this.weekPreviewHint = '开学日期在未来，当前按第 1 周显示';
    } else {
      this.weekPreviewHint = `今天是第 ${this.currentWeekPreview} 周`;
    }
  }

  private pickStartDate(): void {
    this.getUIContext().showDatePickerDialog({
      selected: new Date(this.startDateMs),
      onDateAccept: (value: Date): void => {
        const next: Date = new Date(value.getFullYear(), value.getMonth(), value.getDate(), 0, 0, 0, 0);
        this.startDateMs = next.getTime();
        this.refreshPreview();
      }
    });
  }

  private async save(): Promise<void> {
    if (this.isSaving) {
      return;
    }
    this.isSaving = true;
    try {
      const conf: SemesterConfig = createDefaultSemester(Date.now(), this.semesterNameText.trim(),
        this.totalWeeks, this.remindAheadMinutes);
      conf.startDateMs = this.startDateMs;
      conf.remindEnabled = this.remindEnabled;
      conf.showWeekend = this.showWeekend;
      conf.semesterName = this.semesterNameText.trim().length > 0
        ? this.semesterNameText.trim() : AppConstants.DEFAULT_SEMESTER_NAME;
      await AppContainer.settingsRepo.save(conf);
      AppContainer.notifyAfterPop();
      ReminderService.rebuildFromStorage();
      this.getUIContext().getPromptAction().showToast({ message: '设置已保存' });
      this.navStack.pop();
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '保存失败';
      this.getUIContext().getPromptAction().showToast({ message: `保存失败：${message}` });
      AppLogger.error(`保存设置失败: ${message}`);
    } finally {
      this.isSaving = false;
    }
  }

  private confirmClearData(): void {
    this.getUIContext().showAlertDialog({
      title: '清空全部数据',
      message: '将删除所有课程、成绩与作业考试记录，并取消已排的课前提醒，且不可恢复。学期设置会保留。确定继续吗？',
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '确定清空',
        fontColor: $r('app.color.danger'),
        action: (): void => {
          this.performClearData();
        }
      }
    });
  }

  private async performClearData(): Promise<void> {
    try {
      await AppContainer.courseRepo.clearAll();
      await AppContainer.taskRepo.clearAll();
      await AppContainer.gradeRepo.clearAll();
      // 清空课程后重建提醒：cancelAll 会取消旧提醒，没有课程则不再发布新提醒
      await ReminderService.rebuildFromStorage();
      AppContainer.notifyScheduleChanged();
      this.hasNextReminder = false;
      this.nextReminderText = '';
      this.nextReminderHint = '已清空课程并取消提醒';
      this.getUIContext().getPromptAction().showToast({ message: '数据已清空，提醒已取消' });
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '清空失败';
      this.getUIContext().getPromptAction().showToast({ message: `清空失败：${message}` });
      AppLogger.error(`清空数据失败: ${message}`);
    }
  }

  private openDataTransfer(): void {
    const param: EmptyRouteParam = { from: 'settings-data' };
    this.navStack.pushPath({ name: RouteNames.DATA_TRANSFER, param: param });
  }

  private openAbout(): void {
    const param: EmptyRouteParam = { from: 'settings' };
    this.navStack.pushPath({ name: RouteNames.ABOUT, param: param });
  }

  @Builder
  SemesterSection() {
    Column({ space: AppTheme.SPACE_MD }) {
      Column({ space: 8 }) {
        Text('学期名称')
          .fontSize(AppTheme.FONT_CAPTION)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
        TextInput({ placeholder: '如：2026-2027 秋季', text: this.semesterNameText })
          .width('100%')
          .height(AppTheme.INPUT_HEIGHT)
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .backgroundColor($r('app.color.bg_subtle'))
          .borderRadius(AppTheme.RADIUS_MD)
          .onChange((value: string): void => {
            this.semesterNameText = value;
          })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Divider().color($r('app.color.divider'))

      Row() {
        Column({ space: 4 }) {
          Text('开学第一天')
            .fontSize(AppTheme.FONT_SMALL)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
          Text(this.firstWeekRangeText)
            .fontSize(AppTheme.FONT_MICRO)
            .fontColor($r('app.color.text_tertiary'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Row({ space: 4 }) {
          Text(this.startDayLabelText)
            .fontSize(AppTheme.FONT_CAPTION)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.brand_primary'))
          HmIcon({
            iconKind: 'right',
            iconSizeValue: 12,
            iconColorValue: $r('app.color.brand_primary')
          })
        }
        .height(34)
        .padding({ left: 11, right: 9 })
        .backgroundColor($r('app.color.brand_soft'))
        .borderRadius(AppTheme.RADIUS_PILL)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)
      .padding({ top: 4, bottom: 4 })
      .borderRadius(AppTheme.RADIUS_MD)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
      .backgroundColor(this.dateRowPressed ? $r('app.color.bg_subtle') : Color.Transparent)
      .onTouch((ev: TouchEvent): void => {
        if (ev.type === TouchType.Down) {
          this.dateRowPressed = true;
        } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
          this.dateRowPressed = false;
        }
      })
      .onClick((): void => {
        this.pickStartDate();
      })

      Divider().color($r('app.color.divider'))

      Row() {
        Text('总周数')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_primary'))
          .width(64)
        Row() {
          StepperControl({
            stepValue: this.totalWeeks,
            stepMin: AppConstants.MIN_TOTAL_WEEKS,
            stepMax: AppConstants.MAX_TOTAL_WEEKS,
            stepSuffix: ' 周',
            onStepChange: (nextValue: number): void => {
              this.totalWeeks = nextValue;
              this.refreshPreview();
            }
          })
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.weekPreviewHint)
        .fontSize(AppTheme.FONT_CAPTION)
        .fontColor($r('app.color.brand_primary'))
        .width('100%')
        .padding({ left: 10, right: 10, top: 7, bottom: 7 })
        .backgroundColor($r('app.color.brand_soft'))
        .borderRadius(AppTheme.RADIUS_SM)
    }
    .width('100%')
    .padding(AppTheme.CARD_PADDING)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_LG)
    .border({ width: 1, color: $r('app.color.border_subtle') })
  }

  @Builder
  PreferenceSection() {
    Column({ space: AppTheme.SPACE_MD }) {
      Row() {
        Column({ space: 3 }) {
          Text('课前提醒')
            .fontSize(AppTheme.FONT_BODY)
            .fontColor($r('app.color.text_primary'))
          Text('按课程时间提前通知')
            .fontSize(AppTheme.FONT_CAPTION)
            .fontColor($r('app.color.text_tertiary'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.remindEnabled })
          .selectedColor($r('app.color.brand_primary'))
          .onChange((isOn: boolean): void => {
            this.remindEnabled = isOn;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.remindEnabled) {
        Row() {
          Text('提前')
            .fontSize(AppTheme.FONT_SMALL)
            .fontColor($r('app.color.text_secondary'))
            .layoutWeight(1)
          StepperControl({
            stepValue: this.remindAheadMinutes,
            stepMin: 5,
            stepMax: 60,
            stepSuffix: ' 分钟',
            onStepChange: (nextValue: number): void => {
              this.remindAheadMinutes = nextValue;
            }
          })
        }
        .width('100%')
        .padding({ left: AppTheme.SPACE_MD, right: AppTheme.SPACE_MD, top: 8, bottom: 8 })
        .backgroundColor($r('app.color.bg_grouped'))
        .borderRadius(AppTheme.RADIUS_MD)
        .alignItems(VerticalAlign.Center)
      }

      if (this.remindEnabled) {
        Row({ space: AppTheme.SPACE_MD }) {
          HmIcon({
            iconKind: 'bell',
            iconSizeValue: 20,
            iconColorValue: this.hasNextReminder
              ? $r('app.color.brand_primary') : $r('app.color.text_tertiary')
          })
          Column({ space: 3 }) {
            if (this.hasNextReminder) {
              Text('下一条提醒')
                .fontSize(AppTheme.FONT_CAPTION)
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
              Text(this.nextReminderText)
                .fontSize(AppTheme.FONT_SMALL)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.brand_primary'))
                .width('100%')
              Text(this.nextReminderHint)
                .fontSize(AppTheme.FONT_CAPTION)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
            } else {
              Text('暂无待提醒课程')
                .fontSize(AppTheme.FONT_SMALL)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
              Text(this.nextReminderHint)
                .fontSize(AppTheme.FONT_CAPTION)
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding(AppTheme.SPACE_MD)
        .backgroundColor(this.hasNextReminder
          ? $r('app.color.brand_soft') : $r('app.color.bg_subtle'))
        .borderRadius(AppTheme.RADIUS_MD)
        .alignItems(VerticalAlign.Center)
      }

      Divider().color($r('app.color.divider'))

      Row() {
        Column({ space: 3 }) {
          Text('显示周末')
            .fontSize(AppTheme.FONT_BODY)
            .fontColor($r('app.color.text_primary'))
          Text('关闭后课表只显示周一到周五')
            .fontSize(AppTheme.FONT_CAPTION)
            .fontColor($r('app.color.text_tertiary'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.showWeekend })
          .selectedColor($r('app.color.brand_primary'))
          .onChange((isOn: boolean): void => {
            this.showWeekend = isOn;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Divider().color($r('app.color.divider'))

      Row() {
        Column({ space: 4 }) {
          Text('记住教务账号密码')
            .fontSize(AppTheme.FONT_BODY)
            .fontColor($r('app.color.text_primary'))
          Text('默认不记住：进入导入页会清除登录态与缓存；勾选后保留 Cookie 便于下次免登录')
            .fontSize(AppTheme.FONT_CAPTION)
            .fontColor($r('app.color.text_tertiary'))
            .lineHeight(18)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .margin({ right: AppTheme.SPACE_SM })

        Toggle({ type: ToggleType.Switch, isOn: this.rememberZfAccount })
          .selectedColor($r('app.color.brand_primary'))
          .onChange((isOn: boolean): void => {
            this.rememberZfAccount = isOn;
            AppContainer.settingsRepo.saveRememberAccount(isOn);
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(AppTheme.CARD_PADDING)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_LG)
    .border({ width: 1, color: $r('app.color.border_subtle') })
  }

  @Builder
  DataSection() {
    Column() {
      HmListRow({
        rowTitle: '导入与导出',
        leadingIcon: 'doc',
        onAction: (): void => {
          this.openDataTransfer();
        }
      })
      Divider().color($r('app.color.divider')).margin({ left: 52 })
      HmListRow({
        rowTitle: '关于课程表',
        leadingIcon: 'info',
        onAction: (): void => {
          this.openAbout();
        }
      })
      Divider().color($r('app.color.divider')).margin({ left: 52 })
      HmListRow({
        rowTitle: '清空全部数据',
        leadingIcon: 'trash',
        isDanger: true,
        showChevron: false,
        onAction: (): void => {
          this.confirmClearData();
        }
      })
    }
    .width('100%')
    .clip(true)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_LG)
    .border({ width: 1, color: $r('app.color.border_subtle') })
  }

  @Builder
  SaveToolbar() {
    Row() {
      Column({ space: 3 }) {
        Text('偏好配置')
          .fontSize(AppTheme.FONT_SMALL)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Text('修改后点击保存同步到课表与提醒')
          .fontSize(AppTheme.FONT_MICRO)
          .fontColor($r('app.color.text_tertiary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      HmButton({
        labelText: this.isSaving ? '保存中…' : '保存设置',
        btnVariant: 'primary',
        fullWidth: false,
        btnHeightValue: 36,
        btnFontSizeValue: AppTheme.FONT_SMALL,
        btnEnabled: !this.isSaving,
        onAction: (): void => {
          this.save();
        }
      })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({
      left: AppTheme.PAGE_HORIZONTAL,
      right: AppTheme.PAGE_HORIZONTAL,
      top: AppTheme.SPACE_MD,
      bottom: AppTheme.SPACE_XS
    })
  }

  private onBottomNavTap(targetKind: string): void {
    if (targetKind === 'settings') {
      return;
    }
    if (targetKind === 'week') {
      if (this.navStack.size() > 0) {
        this.navStack.pop(false);
      }
    } else if (targetKind === 'tasks') {
      const param: TaskCenterParam = { tabIndex: 0 };
      this.navStack.replacePath({ name: RouteNames.TASK_CENTER, param: param }, { animated: false });
    } else if (targetKind === 'grades') {
      const param: EmptyRouteParam = { from: 'setting-bottom-nav' };
      this.navStack.replacePath({ name: RouteNames.GRADES, param: param }, { animated: false });
    }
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
      this.onBottomNavTap(targetKind);
    })
  }

  @Builder
  BottomBar() {
    Row() {
      this.BottomNavCell('calendar', '课表', false, 'week')
      this.BottomNavCell('tasks', '作业', false, 'tasks')
      this.BottomNavCell('grades', '成绩', false, 'grades')
      this.BottomNavCell('settings', '设置', true, 'settings')
    }
    .width('100%')
    .height(AppTheme.NAV_BOTTOM_HEIGHT)
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: { top: 1 }, color: $r('app.color.divider') })
  }

  build() {
    NavDestination() {
      Column() {
        if (this.isLoading) {
          Column() {
            CampusLoadingView({ loadingHint: '正在读取设置…' })
          }
          .layoutWeight(1)
          .width('100%')
        } else {
          Column() {
            this.SaveToolbar()
            Scroll() {
              Column({ space: AppTheme.SPACE_SM }) {
                HmSectionTitle({ sectionTitle: '学期与周次' })
                this.SemesterSection()
                HmSectionTitle({ sectionTitle: '偏好与提醒' })
                  .margin({ top: AppTheme.SPACE_SM })
                this.PreferenceSection()
                HmSectionTitle({ sectionTitle: '数据与关于' })
                  .margin({ top: AppTheme.SPACE_SM })
                this.DataSection()
              }
              .width('100%')
              .padding({
                left: AppTheme.PAGE_HORIZONTAL,
                right: AppTheme.PAGE_HORIZONTAL,
                bottom: AppTheme.SPACE_LG
              })
            }
            .layoutWeight(1)
            .width('100%')
            .align(Alignment.TopStart)
            .scrollBar(BarState.Off)
          }
          .layoutWeight(1)
          .width('100%')
        }

        this.BottomBar()
      }
      .width('100%')
      .height('100%')
    }
    .title('设置', { backgroundColor: $r('app.color.bg_page') })
    .backgroundColor($r('app.color.bg_page'))
    .onReady((context: NavDestinationContext): void => {
      this.loadConfig();
    })
  }
}
