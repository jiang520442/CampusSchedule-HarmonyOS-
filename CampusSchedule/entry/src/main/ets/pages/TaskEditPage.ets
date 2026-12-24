import { AppContainer } from '../common/AppContainer';
import { AppTheme } from '../common/AppTheme';
import { TaskEditParam } from '../common/RouteNames';
import { CampusTaskItem, CampusTaskKind, createEmptyTask, cloneTask } from '../domain/CampusTaskItem';
import { CourseInfo } from '../domain/CourseInfo';
import { formatDeadline } from '../domain/TaskFormatter';
import { StepperControl } from '../components/StepperControl';
import { CampusLoadingView } from '../components/StateViews';
import { AppLogger } from '../common/AppLogger';

const MINUTE_CHOICES: number[] = [0, 15, 30, 45];

/**
 * 作业 / 考试新增与编辑页。
 * 截止时间 = 选中日期 + 小时步进 + 分钟档位（0/15/30/45），避免引入 TimePickerDialog 的参数不确定性。
 */
@Component
export struct TaskEditPage {
  navStack: NavPathStack = new NavPathStack();

  @State editTaskId: string = '';
  @State isNewTask: boolean = true;
  @State isLoading: boolean = true;
  @State isSaving: boolean = false;
  @State isRemovingTask: boolean = false;

  @State titleText: string = '';
  @State selectedKind: number = CampusTaskKind.HOMEWORK;
  @State relatedCourseId: string = '';
  @State relatedCourseName: string = '';
  @State dueAtMs: number = Date.now();
  @State dueHour: number = 23;
  @State dueMinute: number = 0;
  @State remarkText: string = '';
  @State courseChoices: CourseInfo[] = [];

  private async prepare(): Promise<void> {
    this.isLoading = true;
    try {
      const courses: CourseInfo[] = await AppContainer.courseRepo.listAll();
      this.courseChoices = courses;

      if (this.editTaskId.length === 0) {
        this.isNewTask = true;
        const draft: CampusTaskItem = createEmptyTask(Date.now());
        this.dueAtMs = draft.dueAtMs;
        this.syncHourMinuteFromDue();
        this.isLoading = false;
        return;
      }

      this.isNewTask = false;
      const tasks: CampusTaskItem[] = await AppContainer.taskRepo.listAll();
      let found: CampusTaskItem | undefined = undefined;
      for (let index: number = 0; index < tasks.length; index++) {
        if (tasks[index].taskId === this.editTaskId) {
          found = tasks[index];
          break;
        }
      }
      if (found === undefined) {
        this.getUIContext().getPromptAction().showToast({ message: '事项已不存在' });
        this.navStack.pop();
        return;
      }
      this.titleText = found.taskTitle;
      this.selectedKind = found.taskKind as number;
      this.relatedCourseId = found.relatedCourseId;
      this.relatedCourseName = found.relatedCourseName;
      this.dueAtMs = found.dueAtMs;
      this.remarkText = found.remarkText;
      this.syncHourMinuteFromDue();
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '读取失败';
      this.getUIContext().getPromptAction().showToast({ message: `读取失败：${message}` });
      AppLogger.error(`事项编辑页初始化失败: ${message}`);
    } finally {
      this.isLoading = false;
    }
  }

  private syncHourMinuteFromDue(): void {
    const date: Date = new Date(this.dueAtMs);
    this.dueHour = date.getHours();
    this.dueMinute = date.getMinutes();
  }

  /** 用当前 日期 + 时分 重新合成时间戳 */
  private rebuildDueAt(): void {
    const base: Date = new Date(this.dueAtMs);
    const next: Date = new Date(base.getFullYear(), base.getMonth(), base.getDate(),
      this.dueHour, this.dueMinute, 0, 0);
    this.dueAtMs = next.getTime();
  }

  private pickDate(): void {
    this.getUIContext().showDatePickerDialog({
      selected: new Date(this.dueAtMs),
      onDateAccept: (value: Date): void => {
        const next: Date = new Date(value.getFullYear(), value.getMonth(), value.getDate(),
          this.dueHour, this.dueMinute, 0, 0);
        this.dueAtMs = next.getTime();
      }
    });
  }

  private pickCourse(course: CourseInfo): void {
    if (this.relatedCourseId === course.courseId) {
      this.relatedCourseId = '';
      this.relatedCourseName = '';
      return;
    }
    this.relatedCourseId = course.courseId;
    this.relatedCourseName = course.courseName;
  }

  private async save(): Promise<void> {
    if (this.isSaving) {
      return;
    }
    if (this.titleText.trim().length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '请填写事项标题' });
      return;
    }

    this.isSaving = true;
    this.rebuildDueAt();
    try {
      const existing: CampusTaskItem = createEmptyTask(Date.now());
      const payload: CampusTaskItem = cloneTask(existing);
      payload.taskId = this.editTaskId;
      payload.taskTitle = this.titleText.trim();
      payload.taskKind = this.selectedKind === CampusTaskKind.EXAM
        ? CampusTaskKind.EXAM : CampusTaskKind.HOMEWORK;
      payload.relatedCourseId = this.relatedCourseId;
      payload.relatedCourseName = this.relatedCourseName;
      payload.dueAtMs = this.dueAtMs;
      payload.isDone = false;
      payload.remarkText = this.remarkText.trim();

      if (this.isNewTask) {
        await AppContainer.taskRepo.insert(payload);
      } else {
        const tasks: CampusTaskItem[] = await AppContainer.taskRepo.listAll();
        for (let index: number = 0; index < tasks.length; index++) {
          if (tasks[index].taskId === this.editTaskId) {
            payload.isDone = tasks[index].isDone;
            break;
          }
        }
        await AppContainer.taskRepo.update(payload);
      }
      AppContainer.notifyScheduleChanged();
      this.getUIContext().getPromptAction().showToast({
        message: this.isNewTask ? '事项已添加' : '修改已保存'
      });
      this.navStack.pop();
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '保存失败';
      this.getUIContext().getPromptAction().showToast({ message: `保存失败：${message}` });
      AppLogger.error(`保存事项失败: ${message}`);
    } finally {
      this.isSaving = false;
    }
  }

  private confirmDelete(): void {
    if (this.isRemovingTask) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: '删除事项',
      message: `确定删除「${this.titleText}」吗？删除后不可恢复。`,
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
    if (this.isRemovingTask || this.isNewTask) {
      return;
    }
    this.isRemovingTask = true;
    try {
      await AppContainer.taskRepo.remove(this.editTaskId);
      AppContainer.notifyScheduleChanged();
      this.getUIContext().getPromptAction().showToast({ message: '事项已删除' });
      this.navStack.pop();
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '删除失败';
      this.getUIContext().getPromptAction().showToast({ message: `删除失败：${message}` });
      AppLogger.error(`删除事项失败: ${message}`);
    } finally {
      this.isRemovingTask = false;
    }
  }

  @Builder
  TitleSection() {
    Column({ space: AppTheme.SPACE_MD }) {
      Row() {
        Text('标题')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        TextInput({ placeholder: '如：高数第三章习题', text: this.titleText })
          .layoutWeight(1)
          .height(40)
          .backgroundColor($r('app.color.bg_subtle'))
          .borderRadius(AppTheme.RADIUS_SM)
          .onChange((value: string): void => {
            this.titleText = value;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row() {
        Text('类型')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        Row({ space: 6 }) {
          ForEach(['作业', '考试'], (kindText: string, kindIndex: number) => {
            Text(kindText)
              .fontSize(AppTheme.FONT_SMALL)
              .fontColor(this.selectedKind === kindIndex
                ? Color.White
                : $r('app.color.text_primary'))
              .padding({ left: 16, right: 16, top: 6, bottom: 6 })
              .backgroundColor(this.selectedKind === kindIndex
                ? $r('app.color.brand_primary')
                : $r('app.color.bg_subtle'))
              .borderRadius(AppTheme.RADIUS_PILL)
              .onClick((): void => {
                this.selectedKind = kindIndex;
              })
          }, (kindText: string, kindIndex: number): string => `k_${kindIndex}`)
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
  DeadlineSection() {
    Column({ space: AppTheme.SPACE_MD }) {
      Row() {
        Text('截止')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        Text(formatDeadline(this.dueAtMs))
          .fontSize(AppTheme.FONT_BODY)
          .fontColor($r('app.color.brand_primary'))
          .layoutWeight(1)
          .textAlign(TextAlign.End)
          .onClick((): void => {
            this.pickDate();
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row() {
        Text('小时')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        Row() {
          StepperControl({
            stepValue: this.dueHour,
            stepMin: 0,
            stepMax: 23,
            stepSuffix: ' 时',
            onStepChange: (nextValue: number): void => {
              this.dueHour = nextValue;
              this.rebuildDueAt();
            }
          })
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row() {
        Text('分钟')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        Row({ space: 6 }) {
          ForEach(MINUTE_CHOICES, (minuteValue: number) => {
            Text(minuteValue < 10 ? `0${minuteValue}` : `${minuteValue}`)
              .fontSize(AppTheme.FONT_SMALL)
              .fontColor(this.dueMinute === minuteValue
                ? Color.White
                : $r('app.color.text_primary'))
              .width(40)
              .height(30)
              .textAlign(TextAlign.Center)
              .backgroundColor(this.dueMinute === minuteValue
                ? $r('app.color.brand_primary')
                : $r('app.color.bg_subtle'))
              .borderRadius(AppTheme.RADIUS_SM)
              .onClick((): void => {
                this.dueMinute = minuteValue;
                this.rebuildDueAt();
              })
          }, (minuteValue: number): string => `m_${minuteValue}`)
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
  RelatedSection() {
    Column({ space: AppTheme.SPACE_MD }) {
      Row() {
        Text('关联课程')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        Text('选填，点选可取消')
          .fontSize(AppTheme.FONT_CAPTION)
          .fontColor($r('app.color.text_tertiary'))
          .layoutWeight(1)
          .textAlign(TextAlign.End)
      }
      .width('100%')

      if (this.courseChoices.length === 0) {
        Text('还没有课程，可先返回课表添加')
          .fontSize(AppTheme.FONT_CAPTION)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
      } else {
        Scroll() {
          Row({ space: 6 }) {
            ForEach(this.courseChoices, (courseItem: CourseInfo) => {
              Text(courseItem.courseName)
                .fontSize(AppTheme.FONT_SMALL)
                .fontColor(this.relatedCourseId === courseItem.courseId
                  ? Color.White
                  : $r('app.color.text_primary'))
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .backgroundColor(this.relatedCourseId === courseItem.courseId
                  ? courseItem.colorHex
                  : $r('app.color.bg_subtle'))
                .borderRadius(AppTheme.RADIUS_PILL)
                .onClick((): void => {
                  this.pickCourse(courseItem);
                })
            }, (courseItem: CourseInfo): string => `rc_${courseItem.courseId}`)
          }
        }
        .width('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
      }

      Row() {
        Text('备注')
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .width(60)
        TextArea({ placeholder: '选填', text: this.remarkText })
          .layoutWeight(1)
          .height(64)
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
              this.TitleSection()
              this.DeadlineSection()
              this.RelatedSection()
              if (!this.isNewTask) {
                Button(this.isRemovingTask ? '删除中…' : '删除事项')
                  .width('100%')
                  .height(AppTheme.TOUCH_MIN)
                  .fontSize(AppTheme.FONT_SMALL)
                  .fontColor($r('app.color.danger'))
                  .backgroundColor($r('app.color.bg_card'))
                  .borderRadius(AppTheme.RADIUS_MD)
                  .border({ width: 1, color: $r('app.color.danger') })
                  .enabled(!this.isRemovingTask)
                  .onClick((): void => {
                    this.confirmDelete();
                  })
              }
            }
            .width('100%')
            .padding(AppTheme.SPACE_LG)
          }
          .layoutWeight(1)
          .width('100%')
          .align(Alignment.TopStart)
          .scrollBar(BarState.Off)

          Row() {
            Button(this.isSaving ? '保存中…' : (this.isNewTask ? '添加事项' : '保存修改'))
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
        }
        .width('100%')
        .height('100%')
      }
    }
    .title(this.isNewTask ? '添加事项' : '编辑事项')
    .backgroundColor($r('app.color.bg_page'))
    .onReady((context: NavDestinationContext): void => {
      this.editTaskId = (context.pathInfo.param as TaskEditParam).taskId;
      this.prepare();
    })
  }
}
