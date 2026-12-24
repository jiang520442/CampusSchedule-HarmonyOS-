import { AppContainer } from '../common/AppContainer';
import { AppConstants } from '../common/AppConstants';
import { AppTheme } from '../common/AppTheme';
import { CourseEditParam } from '../common/RouteNames';
import { CourseInfo, CourseWeekType, createEmptyCourse } from '../domain/CourseInfo';
import { findConflictCourse, parseWeekSetText, resolveTeachingWeek } from '../domain/ScheduleRules';
import { StepperControl } from '../components/StepperControl';
import { CampusLoadingView } from '../components/StateViews';
import { HmButton, HmChip, HmSectionTitle } from '../components/HmNative';
import { ReminderService } from '../common/ReminderService';
import { AppLogger } from '../common/AppLogger';

/**
 * 课程新增 / 编辑页（FR-03）。
 * 每个字段独立 @State，避免 @State 只代理第一层导致的「改了不刷新」。
 * 保存前做字段校验 + 时间冲突检测，冲突时阻断并提示。
 */
@Component
export struct CourseEditPage {
  @State pressedDayKey: string = ''
  navStack: NavPathStack = new NavPathStack();

  @State editCourseId: string = '';
  @State isNewCourse: boolean = true;
  @State isLoading: boolean = true;
  @State isSaving: boolean = false;
  @State totalWeeksLimit: number = AppConstants.DEFAULT_TOTAL_WEEKS;
  /** 当前教学周：冲突检测只比较本周及以后，已结课旧周次不再误报 */
  @State currentTeachingWeek: number = 1;
  /** 离散周次文本（可选），支持 "1-5,7-18"；非空时优先于起止周 */
  @State weekSetTextInput: string = '';

  @State courseNameText: string = '';
  @State teacherText: string = '';
  @State locationText: string = '';
  @State selectedDay: number = 1;
  @State selectedStartPeriod: number = 1;
  @State selectedEndPeriod: number = 2;
  @State selectedStartWeek: number = 1;
  @State selectedEndWeek: number = 16;
  @State selectedWeekType: number = CourseWeekType.EVERY_WEEK;
  @State selectedColor: string = AppConstants.COURSE_COLORS[0];
  @State remarkText: string = '';

  private async prepare(): Promise<void> {
    this.isLoading = true;
    try {
      const conf = await AppContainer.settingsRepo.load(Date.now());
      this.totalWeeksLimit = conf.totalWeeks;
      this.currentTeachingWeek = resolveTeachingWeek(conf, Date.now());

      if (this.editCourseId.length === 0) {
        this.isNewCourse = true;
        this.selectedEndWeek = conf.totalWeeks;
        this.isLoading = false;
        return;
      }

      this.isNewCourse = false;
      const list: CourseInfo[] = await AppContainer.courseRepo.listAll();
      let found: CourseInfo | undefined = undefined;
      for (let index: number = 0; index < list.length; index++) {
        if (list[index].courseId === this.editCourseId) {
          found = list[index];
          break;
        }
      }
      if (found === undefined) {
        this.getUIContext().getPromptAction().showToast({ message: '课程已不存在' });
        this.navStack.pop();
        return;
      }
      this.courseNameText = found.courseName;
      this.teacherText = found.teacherName;
      this.locationText = found.locationName;
      this.selectedDay = found.dayOfWeek;
      this.selectedStartPeriod = found.startPeriod;
      this.selectedEndPeriod = found.endPeriod;
      this.selectedStartWeek = found.startWeek;
      this.selectedEndWeek = found.endWeek;
      this.selectedWeekType = found.weekType as number;
      this.selectedColor = found.colorHex;
      this.remarkText = found.remarkText;
      this.weekSetTextInput = found.weekSetText;
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '读取失败';
      this.getUIContext().getPromptAction().showToast({ message: `读取失败：${message}` });
      AppLogger.error(`课程编辑页初始化失败: ${message}`);
    } finally {
      this.isLoading = false;
    }
  }

  private buildCandidate(): CourseInfo {
    const candidate: CourseInfo = createEmptyCourse(this.selectedColor);
    candidate.courseId = this.editCourseId;
    candidate.courseName = this.courseNameText.trim();
    candidate.teacherName = this.teacherText.trim();
    candidate.locationName = this.locationText.trim();
    candidate.dayOfWeek = this.selectedDay;
    candidate.startPeriod = this.selectedStartPeriod;
    candidate.endPeriod = this.selectedEndPeriod;
    candidate.startWeek = this.selectedStartWeek;
    candidate.endWeek = this.selectedEndWeek;
    candidate.weekSetText = this.weekSetTextInput.trim();
    candidate.weekType = this.selectedWeekType === CourseWeekType.ODD_WEEK
      ? CourseWeekType.ODD_WEEK
      : (this.selectedWeekType === CourseWeekType.EVEN_WEEK
        ? CourseWeekType.EVEN_WEEK : CourseWeekType.EVERY_WEEK);
    candidate.remarkText = this.remarkText.trim();
    return candidate;
  }

  private async save(): Promise<void> {
    if (this.isSaving) {
      return;
    }
    if (this.courseNameText.trim().length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '请填写课程名称' });
      return;
    }
    if (this.selectedStartPeriod > this.selectedEndPeriod) {
      this.getUIContext().getPromptAction().showToast({ message: '起始节次不能大于结束节次' });
      return;
    }
    // 离散周次（支持 "1-5,7-18" 区间写法）优先，统一展开成集合后入库；
    // 留空时按起止周连续区间处理。
    const discreteText: string = this.weekSetTextInput.trim();
    if (discreteText.length === 0 && this.selectedStartWeek > this.selectedEndWeek) {
      this.getUIContext().getPromptAction().showToast({ message: '起始周不能大于结束周' });
      return;
    }
    if (discreteText.length > 0 && parseWeekSetText(discreteText).length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '周次格式不正确，示例：1-5,7-18' });
      return;
    }

    this.isSaving = true;
    const candidate: CourseInfo = this.buildCandidate();
    if (candidate.weekSetText.length > 0) {
      const parsedWeeks: number[] = parseWeekSetText(candidate.weekSetText);
      candidate.weekSetText = parsedWeeks.join(',');
      candidate.startWeek = parsedWeeks[0];
      candidate.endWeek = parsedWeeks[parsedWeeks.length - 1];
    }
    try {
      const list: CourseInfo[] = await AppContainer.courseRepo.listAll();
      const conflict: CourseInfo | undefined =
        findConflictCourse(candidate, list, this.currentTeachingWeek);
      if (conflict !== undefined) {
        this.getUIContext().getPromptAction().showToast({
          message: `与「${conflict.courseName}」时间冲突，请调整后再保存`
        });
        this.isSaving = false;
        return;
      }

      if (this.isNewCourse) {
        await AppContainer.courseRepo.insert(candidate);
      } else {
        await AppContainer.courseRepo.update(candidate);
      }
      AppContainer.notifyScheduleChanged();
      ReminderService.rebuildFromStorage();
      this.getUIContext().getPromptAction().showToast({
        message: this.isNewCourse ? '课程已添加' : '修改已保存'
      });
      this.navStack.pop();
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '保存失败';
      this.getUIContext().getPromptAction().showToast({ message: `保存失败：${message}` });
      AppLogger.error(`保存课程失败: ${message}`);
    } finally {
      this.isSaving = false;
    }
  }

  @Builder
  BasicSection() {
    Column({ space: AppTheme.SPACE_MD }) {
      Row() {
        Text('课程名')
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width(64)
        TextInput({ placeholder: '如：高等数学 A', text: this.courseNameText })
          .layoutWeight(1)
          .height(AppTheme.INPUT_HEIGHT)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .backgroundColor($r('app.color.bg_subtle'))
          .borderRadius(AppTheme.RADIUS_MD)
          .onChange((value: string): void => {
            this.courseNameText = value;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Divider().color($r('app.color.divider'))

      Row() {
        Text('教师')
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width(64)
        TextInput({ placeholder: '选填', text: this.teacherText })
          .layoutWeight(1)
          .height(AppTheme.INPUT_HEIGHT)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .backgroundColor($r('app.color.bg_subtle'))
          .borderRadius(AppTheme.RADIUS_MD)
          .onChange((value: string): void => {
            this.teacherText = value;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Divider().color($r('app.color.divider'))

      Row() {
        Text('地点')
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width(64)
        TextInput({ placeholder: '如：教学楼 A301', text: this.locationText })
          .layoutWeight(1)
          .height(AppTheme.INPUT_HEIGHT)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .backgroundColor($r('app.color.bg_subtle'))
          .borderRadius(AppTheme.RADIUS_MD)
          .onChange((value: string): void => {
            this.locationText = value;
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
  ScheduleSection() {
    Column({ space: AppTheme.SPACE_MD }) {
      Row() {
        Text('星期')
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width(44)
        Row({ space: 4 }) {
          ForEach(AppConstants.WEEKDAY_LABELS, (dayText: string, dayOffset: number) => {
            Text(dayText)
              .fontSize(AppTheme.FONT_SMALL)
              .fontWeight(this.selectedDay === dayOffset + 1 ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.selectedDay === dayOffset + 1
                ? Color.White : $r('app.color.text_primary'))
              .textAlign(TextAlign.Center)
              .height(32)
              .layoutWeight(1)
              .backgroundColor(this.selectedDay === dayOffset + 1
                ? $r('app.color.brand_primary') : $r('app.color.bg_subtle'))
              .borderRadius(16)
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: AppTheme.PRESS_SCALE_CHIP })
              .backgroundColor(this.pressedDayKey === (`wd_${dayOffset + 1}`) ? (this.selectedDay === dayOffset + 1
                    ? $r('app.color.brand_primary_pressed') : $r('app.color.bg_pressed_neutral')) : (this.selectedDay === dayOffset + 1
                    ? $r('app.color.brand_primary') : $r('app.color.bg_subtle')))
    .onTouch((ev: TouchEvent): void => {
      if (ev.type === TouchType.Down) {
        this.pressedDayKey = `wd_${dayOffset + 1}`
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.pressedDayKey = ''
      }
    })
              .onClick((): void => {
                this.selectedDay = dayOffset + 1;
              })
          }, (dayText: string, dayOffset: number): string =>
            `ed_${dayOffset}_${this.selectedDay === dayOffset + 1 ? 1 : 0}`)
        }
        .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Divider().color($r('app.color.divider'))

      Row() {
        Text('节次')
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width(56)
        Row({ space: 4 }) {
          StepperControl({
            stepValue: this.selectedStartPeriod,
            stepMin: 1,
            stepMax: this.selectedEndPeriod,
            stepSuffix: '',
            onStepChange: (nextValue: number): void => {
              this.selectedStartPeriod = nextValue;
            }
          })
          Text('至')
            .fontSize(AppTheme.FONT_SMALL)
            .fontColor($r('app.color.text_tertiary'))
          StepperControl({
            stepValue: this.selectedEndPeriod,
            stepMin: this.selectedStartPeriod,
            stepMax: AppConstants.PERIODS_PER_DAY,
            stepSuffix: '',
            onStepChange: (nextValue: number): void => {
              this.selectedEndPeriod = nextValue;
            }
          })
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Divider().color($r('app.color.divider'))

      Row() {
        Text('周次')
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width(56)
        Row({ space: 4 }) {
          StepperControl({
            stepValue: this.selectedStartWeek,
            stepMin: 1,
            stepMax: this.selectedEndWeek,
            stepSuffix: '',
            onStepChange: (nextValue: number): void => {
              this.selectedStartWeek = nextValue;
              this.weekSetTextInput = '';
            }
          })
          Text('至')
            .fontSize(AppTheme.FONT_SMALL)
            .fontColor($r('app.color.text_tertiary'))
          StepperControl({
            stepValue: this.selectedEndWeek,
            stepMin: this.selectedStartWeek,
            stepMax: this.totalWeeksLimit,
            stepSuffix: '',
            onStepChange: (nextValue: number): void => {
              this.selectedEndWeek = nextValue;
              this.weekSetTextInput = '';
            }
          })
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text('周次单位：周；连续区间与离散周次二选一，填写离散周次时优先生效')
        .fontSize(AppTheme.FONT_CAPTION)
        .fontColor($r('app.color.text_tertiary'))
        .width('100%')

      Column({ space: AppTheme.SPACE_SM }) {
        Text('离散周次')
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
        TextInput({ placeholder: '可选，如 1-5,7-18；留空按起止周', text: this.weekSetTextInput })
          .width('100%')
          .height(AppTheme.INPUT_HEIGHT)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .backgroundColor($r('app.color.bg_subtle'))
          .borderRadius(AppTheme.RADIUS_MD)
          .onChange((value: string): void => {
            this.weekSetTextInput = value;
          })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Divider().color($r('app.color.divider'))

      Row() {
        Text('周类型')
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width(56)
        Row({ space: 8 }) {
          ForEach(['每周', '单周', '双周'], (typeText: string, typeIndex: number) => {
            HmChip({
              labelText: typeText,
              isSelected: this.selectedWeekType === typeIndex,
              chipStyle: 'pill',
              chipHeight: 32,
              chipPaddingH: 12,
              onAction: (): void => {
                this.selectedWeekType = typeIndex;
              }
            })
          }, (typeText: string, typeIndex: number): string =>
            `wt_${typeIndex}_${this.selectedWeekType === typeIndex ? 1 : 0}`)
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.End)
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
  ExtraSection() {
    Column({ space: AppTheme.SPACE_LG }) {
      Row() {
        Text('颜色')
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width(44)
        Row({ space: 4 }) {
          ForEach(AppConstants.COURSE_COLORS, (colorItem: string, colorIndex: number) => {
            Column() {
              Column()
                .width(20)
                .height(20)
                .backgroundColor(colorItem)
                .borderRadius(10)
            }
            .width(28)
            .height(28)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .borderRadius(14)
            .border({
              width: this.selectedColor === colorItem ? 2 : 0,
              color: $r('app.color.brand_primary')
            })
            .backgroundColor(Color.Transparent)
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.86 })
            .onClick((): void => {
              this.selectedColor = colorItem;
            })
          }, (colorItem: string, colorIndex: number): string =>
            `cc_${colorIndex}_${this.selectedColor === colorItem ? 1 : 0}`)
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Divider().color($r('app.color.divider'))

      Column({ space: AppTheme.SPACE_SM }) {
        Text('备注')
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
        TextArea({ placeholder: '选填，如考试形式、注意事项', text: this.remarkText })
          .width('100%')
          .height(84)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .padding(AppTheme.SPACE_MD)
          .backgroundColor($r('app.color.bg_subtle'))
          .borderRadius(AppTheme.RADIUS_MD)
          .onChange((value: string): void => {
            this.remarkText = value;
          })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(AppTheme.CARD_PADDING)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_LG)
    .border({ width: 1, color: $r('app.color.border_subtle') })
  }

  build() {
    NavDestination() {
      if (this.isLoading) {
        CampusLoadingView({ loadingHint: '正在准备表单…' })
      } else {
        Column() {
          Scroll() {
            Column({ space: AppTheme.SPACE_SM }) {
              HmSectionTitle({ sectionTitle: '基本信息' })
              this.BasicSection()
              HmSectionTitle({ sectionTitle: '上课时间' })
                .margin({ top: AppTheme.SPACE_SM })
              this.ScheduleSection()
              HmSectionTitle({ sectionTitle: '外观与备注' })
                .margin({ top: AppTheme.SPACE_SM })
              this.ExtraSection()
            }
            .width('100%')
            .padding(AppTheme.PAGE_HORIZONTAL)
          }
          .layoutWeight(1)
          .width('100%')
          .align(Alignment.TopStart)
          .scrollBar(BarState.Off)

          Row() {
            HmButton({
              labelText: this.isSaving ? '保存中…' : (this.isNewCourse ? '添加课程' : '保存修改'),
              btnVariant: 'primary',
              btnHeightValue: AppTheme.PRIMARY_BUTTON_HEIGHT,
              btnEnabled: !this.isSaving,
              onAction: (): void => {
                this.save();
              }
            })
          }
          .width('100%')
          .padding({
            left: AppTheme.PAGE_HORIZONTAL,
            right: AppTheme.PAGE_HORIZONTAL,
            top: AppTheme.SPACE_MD,
            bottom: AppTheme.SPACE_LG
          })
          .backgroundColor($r('app.color.bg_card'))
          .border({ width: { top: 1 }, color: $r('app.color.divider') })
        }
        .width('100%')
        .height('100%')
      }
    }
    .title(this.isNewCourse ? '添加课程' : '编辑课程', { backgroundColor: $r('app.color.bg_page') })
    .backgroundColor($r('app.color.bg_page'))
    .onReady((context: NavDestinationContext): void => {
      this.editCourseId = (context.pathInfo.param as CourseEditParam).courseId;
      this.prepare();
    })
  }
}
