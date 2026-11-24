import { AppContainer } from '../common/AppContainer';
import { AppConstants } from '../common/AppConstants';
import { AppTheme } from '../common/AppTheme';
import { CourseEditParam } from '../common/RouteNames';
import { CourseInfo, CourseWeekType, createEmptyCourse } from '../domain/CourseInfo';
import { findConflictCourse } from '../domain/ScheduleRules';
import { StepperControl } from '../components/StepperControl';
import { CampusLoadingView } from '../components/StateViews';
import { ReminderService } from '../common/ReminderService';
import { AppLogger } from '../common/AppLogger';

/**
 * 课程新增 / 编辑页（FR-03）。
 * 每个字段独立 @State，避免 @State 只代理第一层导致的「改了不刷新」。
 * 保存前做字段校验 + 时间冲突检测，冲突时阻断并提示。
 */
@Component
export struct CourseEditPage {
  navStack: NavPathStack = new NavPathStack();

  @State editCourseId: string = '';
  @State isNewCourse: boolean = true;
  @State isLoading: boolean = true;
  @State isSaving: boolean = false;
  @State totalWeeksLimit: number = AppConstants.DEFAULT_TOTAL_WEEKS;
  /** 编辑既有课程时保留其离散周次；一旦用户改动周次区间就视为改写为连续区间 */
  @State originalWeekSet: string = '';
  @State originalStartWeek: number = 1;
  @State originalEndWeek: number = 16;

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
      this.originalWeekSet = found.weekSetText;
      this.originalStartWeek = found.startWeek;
      this.originalEndWeek = found.endWeek;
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
    const weeksTouched: boolean = this.selectedStartWeek !== this.originalStartWeek
      || this.selectedEndWeek !== this.originalEndWeek;
    candidate.weekSetText = weeksTouched ? '' : this.originalWeekSet;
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
    if (this.selectedStartWeek > this.selectedEndWeek) {
      this.getUIContext().getPromptAction().showToast({ message: '起始周不能大于结束周' });
      return;
    }

    this.isSaving = true;
    const candidate: CourseInfo = this.buildCandidate();
    try {
      const list: CourseInfo[] = await AppContainer.courseRepo.listAll();
      const conflict: CourseInfo | undefined = findConflictCourse(candidate, list);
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
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        TextInput({ placeholder: '如：高等数学 A', text: this.courseNameText })
          .layoutWeight(1)
          .height(40)
          .backgroundColor($r('app.color.bg_subtle'))
          .borderRadius(AppTheme.RADIUS_SM)
          .onChange((value: string): void => {
            this.courseNameText = value;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row() {
        Text('教师')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        TextInput({ placeholder: '选填', text: this.teacherText })
          .layoutWeight(1)
          .height(40)
          .backgroundColor($r('app.color.bg_subtle'))
          .borderRadius(AppTheme.RADIUS_SM)
          .onChange((value: string): void => {
            this.teacherText = value;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row() {
        Text('地点')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        TextInput({ placeholder: '如：教学楼 A301', text: this.locationText })
          .layoutWeight(1)
          .height(40)
          .backgroundColor($r('app.color.bg_subtle'))
          .borderRadius(AppTheme.RADIUS_SM)
          .onChange((value: string): void => {
            this.locationText = value;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(AppTheme.SPACE_LG)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_LG)
  }

  @Builder
  ScheduleSection() {
    Column({ space: AppTheme.SPACE_MD }) {
      Row() {
        Text('星期')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        Row({ space: 4 }) {
          ForEach(AppConstants.WEEKDAY_LABELS, (dayText: string, dayOffset: number) => {
            Text(dayText)
              .fontSize(AppTheme.FONT_SMALL)
              .fontColor(this.selectedDay === dayOffset + 1
                ? Color.White
                : $r('app.color.text_primary'))
              .width(32)
              .height(32)
              .textAlign(TextAlign.Center)
              .backgroundColor(this.selectedDay === dayOffset + 1
                ? $r('app.color.brand_primary')
                : $r('app.color.bg_subtle'))
              .borderRadius(16)
              .onClick((): void => {
                this.selectedDay = dayOffset + 1;
              })
          }, (dayText: string, dayOffset: number): string => `ed_${dayOffset}`)
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row() {
        Text('节次')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        Row({ space: 6 }) {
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

      Row() {
        Text('周次')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        Row({ space: 6 }) {
          StepperControl({
            stepValue: this.selectedStartWeek,
            stepMin: 1,
            stepMax: this.selectedEndWeek,
            stepSuffix: '周',
            onStepChange: (nextValue: number): void => {
              this.selectedStartWeek = nextValue;
            }
          })
          Text('至')
            .fontSize(AppTheme.FONT_SMALL)
            .fontColor($r('app.color.text_tertiary'))
          StepperControl({
            stepValue: this.selectedEndWeek,
            stepMin: this.selectedStartWeek,
            stepMax: this.totalWeeksLimit,
            stepSuffix: '周',
            onStepChange: (nextValue: number): void => {
              this.selectedEndWeek = nextValue;
            }
          })
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row() {
        Text('周类型')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        Row({ space: 6 }) {
          ForEach(['每周', '单周', '双周'], (typeText: string, typeIndex: number) => {
            Text(typeText)
              .fontSize(AppTheme.FONT_SMALL)
              .fontColor(this.selectedWeekType === typeIndex
                ? Color.White
                : $r('app.color.text_primary'))
              .padding({ left: 14, right: 14, top: 6, bottom: 6 })
              .backgroundColor(this.selectedWeekType === typeIndex
                ? $r('app.color.brand_primary')
                : $r('app.color.bg_subtle'))
              .borderRadius(AppTheme.RADIUS_PILL)
              .onClick((): void => {
                this.selectedWeekType = typeIndex;
              })
          }, (typeText: string, typeIndex: number): string => `wt_${typeIndex}`)
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(AppTheme.SPACE_LG)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_LG)
  }

  @Builder
  ExtraSection() {
    Column({ space: AppTheme.SPACE_MD }) {
      Row() {
        Text('颜色')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        Row({ space: 5 }) {
          ForEach(AppConstants.COURSE_COLORS, (colorItem: string, colorIndex: number) => {
            Column()
              .width(24)
              .height(24)
              .backgroundColor(colorItem)
              .borderRadius(12)
              .border({
                width: this.selectedColor === colorItem ? 2 : 0,
                color: $r('app.color.text_primary')
              })
              .onClick((): void => {
                this.selectedColor = colorItem;
              })
          }, (colorItem: string, colorIndex: number): string => `cc_${colorIndex}`)
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row() {
        Text('备注')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        TextArea({ placeholder: '选填，如考试形式、注意事项', text: this.remarkText })
          .layoutWeight(1)
          .height(72)
          .backgroundColor($r('app.color.bg_subtle'))
          .borderRadius(AppTheme.RADIUS_SM)
          .onChange((value: string): void => {
            this.remarkText = value;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .padding(AppTheme.SPACE_LG)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_LG)
  }

  build() {
    NavDestination() {
      if (this.isLoading) {
        CampusLoadingView({ loadingHint: '正在准备表单…' })
      } else {
        Column() {
          Scroll() {
            Column({ space: AppTheme.SPACE_MD }) {
              this.BasicSection()
              this.ScheduleSection()
              this.ExtraSection()
            }
            .width('100%')
            .padding(AppTheme.SPACE_LG)
          }
          .layoutWeight(1)
          .width('100%')
          .align(Alignment.TopStart)
          .scrollBar(BarState.Off)

          Row() {
            Button(this.isSaving ? '保存中…' : (this.isNewCourse ? '添加课程' : '保存修改'))
              .width('100%')
              .height(AppTheme.TOUCH_MIN + 4)
              .fontSize(AppTheme.FONT_BODY)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.brand_primary'))
              .borderRadius(AppTheme.RADIUS_MD)
              .enabled(!this.isSaving)
              .onClick((): void => {
                this.save();
              })
          }
          .width('100%')
          .padding({
            left: AppTheme.SPACE_LG,
            right: AppTheme.SPACE_LG,
            top: AppTheme.SPACE_SM,
            bottom: AppTheme.SPACE_LG
          })
          .backgroundColor($r('app.color.bg_page'))
        }
        .width('100%')
        .height('100%')
      }
    }
    .title(this.isNewCourse ? '添加课程' : '编辑课程')
    .backgroundColor($r('app.color.bg_page'))
    .onReady((context: NavDestinationContext): void => {
      this.editCourseId = (context.pathInfo.param as CourseEditParam).courseId;
      this.prepare();
    })
  }
}
