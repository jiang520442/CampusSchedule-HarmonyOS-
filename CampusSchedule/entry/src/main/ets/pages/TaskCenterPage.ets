import { AppContainer } from '../common/AppContainer';
import { AppTheme } from '../common/AppTheme';
import { RouteNames, TaskEditParam } from '../common/RouteNames';
import { CampusTaskItem, CampusTaskKind, cloneTask } from '../domain/CampusTaskItem';
import { taskKindLabel, countdownLabel, formatDeadline, isUrgent } from '../domain/TaskFormatter';
import { CampusLoadingView, CampusEmptyView } from '../components/StateViews';
import { AppLogger } from '../common/AppLogger';

/**
 * 作业 / 考试中心（FR-06）。
 * 未完成与已完成分组展示，支持勾选完成、点击编辑、右上角新增。
 */
@Component
export struct TaskCenterPage {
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
    Row({ space: AppTheme.SPACE_SM }) {
      ForEach(['全部', '作业', '考试'], (filterText: string, filterIndex: number) => {
        Text(filterText)
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor(this.filterKind === filterIndex - 1
            ? Color.White
            : $r('app.color.text_secondary'))
          .padding({ left: 16, right: 16, top: 7, bottom: 7 })
          .backgroundColor(this.filterKind === filterIndex - 1
            ? $r('app.color.brand_primary')
            : $r('app.color.bg_subtle'))
          .borderRadius(AppTheme.RADIUS_PILL)
          .onClick((): void => {
            this.applyFilter(filterIndex - 1);
          })
      }, (filterText: string, filterIndex: number): string => `f_${filterIndex}`)

      Blank()
    }
    .width('100%')
    .padding({ left: AppTheme.SPACE_LG, right: AppTheme.SPACE_LG, top: AppTheme.SPACE_SM })
  }

  @Builder
  TaskCard(item: CampusTaskItem) {
    Row({ space: AppTheme.SPACE_MD }) {
      Column()
        .width(4)
        .height(38)
        .backgroundColor(item.taskKind === CampusTaskKind.EXAM
          ? $r('app.color.warning')
          : $r('app.color.brand_primary'))
        .borderRadius(2)

      Column({ space: 3 }) {
        Row({ space: 6 }) {
          Text(taskKindLabel(item.taskKind))
            .fontSize(9)
            .fontColor(item.taskKind === CampusTaskKind.EXAM
              ? $r('app.color.warning')
              : $r('app.color.brand_primary'))
            .backgroundColor($r('app.color.bg_subtle'))
            .borderRadius(4)
            .padding({ left: 5, right: 5, top: 1, bottom: 1 })
          Text(item.taskTitle)
            .fontSize(AppTheme.FONT_BODY)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: AppTheme.SPACE_SM }) {
          Text(formatDeadline(item.dueAtMs))
            .fontSize(AppTheme.FONT_CAPTION)
            .fontColor($r('app.color.text_tertiary'))
          if (item.relatedCourseName.length > 0) {
            Text(item.relatedCourseName)
              .fontSize(AppTheme.FONT_CAPTION)
              .fontColor($r('app.color.text_tertiary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 6 }) {
        Text(countdownLabel(item, this.nowMs))
          .fontSize(AppTheme.FONT_CAPTION)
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
    .padding(AppTheme.SPACE_MD)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_MD)
    .alignItems(VerticalAlign.Center)
    .opacity(item.isDone ? 0.55 : 1)
    .onClick((): void => {
      this.openEdit(item.taskId);
    })
  }

  @Builder
  SectionTitle(titleText: string) {
    Text(titleText)
      .fontSize(AppTheme.FONT_CAPTION)
      .fontColor($r('app.color.text_tertiary'))
      .width('100%')
      .padding({ top: AppTheme.SPACE_SM, bottom: 2 })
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
              emptyActionText: '添加事项',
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
              }, (item: CampusTaskItem): string => `pd_${item.taskId}`)
            }

            if (this.doneList.length > 0) {
              ListItem() {
                this.SectionTitle(`已完成 · ${this.doneList.length}`)
              }
              ForEach(this.doneList, (item: CampusTaskItem) => {
                ListItem() {
                  this.TaskCard(item)
                }
              }, (item: CampusTaskItem): string => `dn_${item.taskId}`)
            }
          }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: AppTheme.SPACE_LG, right: AppTheme.SPACE_LG })
          .scrollBar(BarState.Off)
        }

        Row() {
          Button('＋ 添加事项')
            .width('100%')
            .height(AppTheme.TOUCH_MIN)
            .fontSize(AppTheme.FONT_BODY)
            .fontColor(Color.White)
            .backgroundColor($r('app.color.brand_primary'))
            .borderRadius(AppTheme.RADIUS_MD)
            .onClick((): void => {
              this.openCreate();
            })
        }
        .width('100%')
        .padding(AppTheme.SPACE_LG)
      }
      .width('100%')
      .height('100%')
    }
    .title('作业与考试')
    .backgroundColor($r('app.color.bg_page'))
  }
}
