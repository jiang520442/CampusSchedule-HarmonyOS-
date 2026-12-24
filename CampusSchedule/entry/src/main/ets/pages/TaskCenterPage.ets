import { AppContainer } from '../common/AppContainer';
import { AppTheme } from '../common/AppTheme';
import { RouteNames, TaskEditParam } from '../common/RouteNames';
import { CampusTaskItem, CampusTaskKind, cloneTask } from '../domain/CampusTaskItem';
import { taskKindLabel, countdownLabel, formatDeadline, isUrgent } from '../domain/TaskFormatter';
import { CampusLoadingView, CampusEmptyView } from '../components/StateViews';
import { HmButton, HmSegmentBar } from '../components/HmNative';
import { AppLogger } from '../common/AppLogger';

/**
 * 作业 / 考试中心（FR-06）。
 * 未完成与已完成分组展示，支持勾选完成、点击编辑、右上角新增。
 */
@Component
export struct TaskCenterPage {
  @State pressedTaskKey: string = ''
  navStack: NavPathStack = new NavPathStack();

  @State allTasks: CampusTaskItem[] = [];
  @State pendingList: CampusTaskItem[] = [];
  @State doneList: CampusTaskItem[] = [];
  @State isLoading: boolean = true;
  @State filterKind: number = -1;
  @State nowMs: number = Date.now();
  @State errorMessage: string = '';
  @StorageLink('scheduleVersion') @Watch('onSignal') scheduleVersion: number = 0;

  aboutToAppear(): void {
    this.reload();
  }

  onSignal(): void {
    this.reload();
  }

  private async reload(): Promise<void> {
    this.isLoading = true;
    try {
      this.nowMs = Date.now();
      const list: CampusTaskItem[] = await AppContainer.taskRepo.listAll();
      this.allTasks = list;
      this.rebuildGroups();
      this.errorMessage = '';
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '读取事项失败';
      this.errorMessage = message;
      AppLogger.error(`事项列表加载失败: ${message}`);
    } finally {
      this.isLoading = false;
    }
  }

  private rebuildGroups(): void {
    const pending: CampusTaskItem[] = [];
    const done: CampusTaskItem[] = [];
    for (let index: number = 0; index < this.allTasks.length; index++) {
      const item: CampusTaskItem = this.allTasks[index];
      if (this.filterKind >= 0 && item.taskKind !== this.filterKind) {
        continue;
      }
      if (item.isDone) {
        done.push(item);
      } else {
        pending.push(item);
      }
    }
    this.pendingList = pending;
    this.doneList = done;
  }

  private applyFilter(nextFilter: number): void {
    this.filterKind = nextFilter;
    this.rebuildGroups();
  }

  private openCreate(): void {
    const param: TaskEditParam = { taskId: '' };
    this.navStack.pushPath({ name: RouteNames.TASK_EDIT, param: param });
  }

  private openEdit(taskId: string): void {
    const param: TaskEditParam = { taskId: taskId };
    this.navStack.pushPath({ name: RouteNames.TASK_EDIT, param: param });
  }

  private async toggleDone(item: CampusTaskItem): Promise<void> {
    try {
      const updated: CampusTaskItem = cloneTask(item);
      updated.isDone = !item.isDone;
      await AppContainer.taskRepo.update(updated);
      AppContainer.notifyScheduleChanged();
      this.reload();
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '更新失败';
      this.getUIContext().getPromptAction().showToast({ message: `更新失败：${message}` });
      AppLogger.error(`切换完成状态失败: ${message}`);
    }
  }

  @Builder
  FilterBar() {
    Column() {
      HmSegmentBar({
        segmentLabels: ['全部', '作业', '考试'],
        selectedIndex: this.filterKind + 1,
        segmentHeight: 34,
        onSelectIndex: (index: number): void => {
          this.applyFilter(index - 1);
        }
      })
    }
    .width('100%')
    .padding({
      left: AppTheme.PAGE_HORIZONTAL,
      right: AppTheme.PAGE_HORIZONTAL,
      top: AppTheme.SPACE_MD,
      bottom: AppTheme.SPACE_SM
    })
    .backgroundColor($r('app.color.bg_page'))
  }

  @Builder
  TaskCard(item: CampusTaskItem) {
    Row({ space: AppTheme.SPACE_MD }) {
      Column({ space: 7 }) {
        Row({ space: 6 }) {
          Text(taskKindLabel(item.taskKind))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(item.taskKind === CampusTaskKind.EXAM
              ? $r('app.color.warning') : $r('app.color.brand_primary'))
            .backgroundColor(item.taskKind === CampusTaskKind.EXAM
              ? $r('app.color.warning_soft') : $r('app.color.brand_soft'))
            .borderRadius(6)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          Text(item.taskTitle)
            .fontSize(AppTheme.FONT_LIST_TITLE)
            .fontWeight(FontWeight.Medium)
            .fontColor(item.isDone ? $r('app.color.text_tertiary') : $r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 6 }) {
          Text(formatDeadline(item.dueAtMs))
            .fontSize(AppTheme.FONT_CAPTION)
            .fontColor($r('app.color.text_tertiary'))
          if (item.relatedCourseName.length > 0) {
            Text(`· ${item.relatedCourseName}`)
              .fontSize(AppTheme.FONT_CAPTION)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 8 }) {
        Text(countdownLabel(item, this.nowMs))
          .fontSize(AppTheme.FONT_CAPTION)
          .fontWeight(isUrgent(item, this.nowMs) && !item.isDone ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(item.isDone
            ? $r('app.color.text_tertiary')
            : (isUrgent(item, this.nowMs) ? $r('app.color.danger') : $r('app.color.text_secondary')))

        Checkbox({ name: item.taskId })
          .select(item.isDone)
          .selectedColor($r('app.color.brand_primary'))
          .width(22)
          .height(22)
          .onChange((): void => {
            this.toggleDone(item);
          })
      }
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .padding({ left: AppTheme.SPACE_LG, right: AppTheme.SPACE_MD, top: 14, bottom: 14 })
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_LG)
    .border({ width: 1, color: $r('app.color.border_subtle') })
    .clip(true)
    .alignItems(VerticalAlign.Center)
    .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: AppTheme.PRESS_SCALE_CARD })
    .backgroundColor(this.pressedTaskKey === (`task_${item.taskId}`) ? ($r('app.color.bg_subtle')) : ($r('app.color.bg_card')))
    .onTouch((ev: TouchEvent): void => {
      if (ev.type === TouchType.Down) {
        this.pressedTaskKey = `task_${item.taskId}`
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.pressedTaskKey = ''
      }
    })
    .onClick((): void => {
      this.openEdit(item.taskId);
    })
  }

  @Builder
  SectionTitle(titleText: string) {
    Text(titleText)
      .fontSize(AppTheme.FONT_SMALL)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_secondary'))
      .width('100%')
      .padding({ top: AppTheme.SPACE_MD, bottom: AppTheme.SPACE_XS })
  }

  build() {
    NavDestination() {
      Column() {
        this.FilterBar()

        if (this.isLoading) {
          Column() {
            CampusLoadingView({ loadingHint: '正在读取事项…' })
          }
          .layoutWeight(1)
          .width('100%')
        } else if (this.pendingList.length === 0 && this.doneList.length === 0) {
          Column() {
            CampusEmptyView({
              emptyTitle: '暂无作业与考试',
              emptyHint: '添加后可以在这里看到倒计时，避免错过截止时间',
              emptyActionText: '',
              onEmptyAction: (): void => {
                this.openCreate();
              }
            })
          }
          .layoutWeight(1)
          .width('100%')
        } else {
          List({ space: AppTheme.SPACE_SM }) {
            if (this.pendingList.length > 0) {
              ListItem() {
                this.SectionTitle(`待完成 · ${this.pendingList.length}`)
              }
              ForEach(this.pendingList, (item: CampusTaskItem) => {
                ListItem() {
                  this.TaskCard(item)
                }
              }, (item: CampusTaskItem): string =>
                `pd_${item.taskId}_${item.isDone}_${this.nowMs}`)
            }

            if (this.doneList.length > 0) {
              ListItem() {
                this.SectionTitle(`已完成 · ${this.doneList.length}`)
              }
              ForEach(this.doneList, (item: CampusTaskItem) => {
                ListItem() {
                  this.TaskCard(item)
                }
              }, (item: CampusTaskItem): string =>
                `dn_${item.taskId}_${item.isDone}_${this.nowMs}`)
            }
          }
          .layoutWeight(1)
          .width('100%')
          .padding({
            left: AppTheme.PAGE_HORIZONTAL,
            right: AppTheme.PAGE_HORIZONTAL,
            bottom: AppTheme.SPACE_LG
          })
          .scrollBar(BarState.Off)
        }

        Row() {
          HmButton({
            labelText: '添加事项',
            leadingIcon: 'plus',
            btnVariant: 'primary',
            btnHeightValue: AppTheme.PRIMARY_BUTTON_HEIGHT,
            onAction: (): void => {
              this.openCreate();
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
    .title('作业与考试', { backgroundColor: $r('app.color.bg_page') })
    .backgroundColor($r('app.color.bg_page'))
  }
}
