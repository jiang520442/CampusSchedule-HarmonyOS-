import { AppContainer } from '../common/AppContainer';
import { AppTheme } from '../common/AppTheme';
import { TaskEditParam } from '../common/RouteNames';
import { CampusTaskItem, CampusTaskKind, createEmptyTask, cloneTask } from '../domain/CampusTaskItem';
import { CourseInfo } from '../domain/CourseInfo';
import { formatDeadline } from '../domain/TaskFormatter';
import { StepperControl } from '../components/StepperControl';
import { CampusLoadingView } from '../components/StateViews';
import { HmButton, HmChip, HmIcon, HmSectionTitle, HmSegmentBar } from '../components/HmNative';
import { AppLogger } from '../common/AppLogger';

const MINUTE_CHOICES: number[] = [0, 15, 30, 45];

/**
 * 作业 / 考试新增与编辑页。
 * 截止时间 = 选中日期 + 小时步进 + 分钟档位（0/15/30/45），避免引入 TimePickerDialog 的参数不确定性。
 */
@Component
export struct TaskEditPage {
  @State datePillPressed: boolean = false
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
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width(64)
        TextInput({ placeholder: '如：高数第三章习题', text: this.titleText })
          .layoutWeight(1)
          .height(AppTheme.INPUT_HEIGHT)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .backgroundColor($r('app.color.bg_subtle'))
          .borderRadius(AppTheme.RADIUS_MD)
          .onChange((value: string): void => {
            this.titleText = value;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Divider().color($r('app.color.divider'))

      Row() {
        Text('类型')
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width(64)
        Row() {
          HmSegmentBar({
            segmentLabels: ['作业', '考试'],
            selectedIndex: this.selectedKind === 1 ? 1 : 0,
            segmentHeight: 32,
            onSelectIndex: (index: number): void => {
              this.selectedKind = index;
            }
          })
        }
        .layoutWeight(1)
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
  DeadlineSection() {
    Column({ space: AppTheme.SPACE_MD }) {
      Row() {
        Text('截止日期')
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width(76)
        Row({ space: 4 }) {
          Text(formatDeadline(this.dueAtMs))
            .fontSize(AppTheme.FONT_SMALL)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.brand_primary'))
          HmIcon({
            iconKind: 'right',
            iconSizeValue: 14,
            iconColorValue: $r('app.color.brand_primary')
          })
        }
        .height(34)
        .padding({ left: 12, right: 10 })
        .backgroundColor($r('app.color.brand_soft'))
        .borderRadius(AppTheme.RADIUS_PILL)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: AppTheme.PRESS_SCALE_CHIP })
        .backgroundColor(this.datePillPressed ? ($r('app.color.brand_soft_pressed')) : ($r('app.color.brand_soft')))
    .onTouch((ev: TouchEvent): void => {
      if (ev.type === TouchType.Down) {
        this.datePillPressed = true
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.datePillPressed = false
      }
    })
        .onClick((): void => {
          this.pickDate();
        })
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)

      Divider().color($r('app.color.divider'))

      Row() {
        Text('小时')
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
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
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width(60)
        Row({ space: 8 }) {
          ForEach(MINUTE_CHOICES, (minuteValue: number) => {
            HmChip({
              labelText: minuteValue < 10 ? `0${minuteValue}` : `${minuteValue}`,
              isSelected: this.dueMinute === minuteValue,
              chipStyle: 'pill',
              chipHeight: 32,
              chipPaddingH: 12,
              onAction: (): void => {
                this.dueMinute = minuteValue;
                this.rebuildDueAt();
              }
            })
          }, (minuteValue: number): string =>
            `m_${minuteValue}_${this.dueMinute === minuteValue ? 1 : 0}`)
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
  RelatedSection() {
    Column({ space: AppTheme.SPACE_MD }) {
      Row() {
        Text('关联课程')
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width(64)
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
          Row({ space: 8 }) {
            ForEach(this.courseChoices, (courseItem: CourseInfo) => {
              HmChip({
                labelText: courseItem.courseName,
                isSelected: this.relatedCourseId === courseItem.courseId,
                chipStyle: 'pill',
                chipHeight: 34,
                chipPaddingH: 13,
                onAction: (): void => {
                  this.pickCourse(courseItem);
                }
              })
            }, (courseItem: CourseInfo): string =>
              `rc_${courseItem.courseId}_${this.relatedCourseId === courseItem.courseId ? 1 : 0}`)
          }
        }
        .width('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
      }

      Divider().color($r('app.color.divider'))

      Column({ space: AppTheme.SPACE_SM }) {
        Text('备注')
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
        TextArea({ placeholder: '选填', text: this.remarkText })
          .width('100%')
          .height(80)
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
              HmSectionTitle({ sectionTitle: '事项内容' })
              this.TitleSection()
              HmSectionTitle({ sectionTitle: '截止时间' })
                .margin({ top: AppTheme.SPACE_SM })
              this.DeadlineSection()
              HmSectionTitle({ sectionTitle: '关联与备注' })
                .margin({ top: AppTheme.SPACE_SM })
              this.RelatedSection()
              if (!this.isNewTask) {
                Row() {
                  HmButton({
                    labelText: this.isRemovingTask ? '删除中…' : '删除事项',
                    btnVariant: 'dangerOutline',
                    leadingIcon: 'trash',
                    btnEnabled: !this.isRemovingTask,
                    onAction: (): void => {
                      this.confirmDelete();
                    }
                  })
                }
                .width('100%')
                .margin({ top: AppTheme.SPACE_MD })
              }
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
              labelText: this.isSaving ? '保存中…' : (this.isNewTask ? '添加事项' : '保存修改'),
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
    .title(this.isNewTask ? '添加事项' : '编辑事项', { backgroundColor: $r('app.color.bg_page') })
    .backgroundColor($r('app.color.bg_page'))
    .onReady((context: NavDestinationContext): void => {
      this.editTaskId = (context.pathInfo.param as TaskEditParam).taskId;
      this.prepare();
    })
  }
}
