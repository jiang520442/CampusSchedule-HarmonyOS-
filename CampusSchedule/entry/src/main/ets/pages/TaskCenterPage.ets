import { AppContainer } from '../common/AppContainer';
import { AppTheme } from '../common/AppTheme';
import { RouteNames, TaskEditParam, TaskCenterParam, EmptyRouteParam } from '../common/RouteNames';
import { CampusTaskItem, CampusTaskKind, cloneTask } from '../domain/CampusTaskItem';
import { taskKindLabel, countdownLabel, formatDeadline, isUrgent } from '../domain/TaskFormatter';
import { CampusLoadingView, CampusEmptyView } from '../components/StateViews';
import { HmButton, HmSegmentBar, HmIcon } from '../components/HmNative';
import { AppLogger } from '../common/AppLogger';

/**
 * 作业 / 考试中心（FR-06）。
 * 新布局：顶部概览与新增工具卡 → 类型分段筛选 → 左勾选右倒计时的分组事项列表 → 底部保留四项导航栏。
 */
@Component
export struct TaskCenterPage {
  @State pressedTaskKey: string = ''
  @State bottomNavPress: string = ''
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

  /** 底部导航切换：回课表用 pop；主 Tab 间用 replacePath 替换栈顶，避免返回栈堆积 */
  private onBottomNavTap(targetKind: string): void {
    if (targetKind === 'tasks') {
      return;
    }
    if (targetKind === 'week') {
      if (this.navStack.size() > 0) {
        this.navStack.pop(false);
      }
    } else if (targetKind === 'grades') {
      const param: EmptyRouteParam = { from: 'task-bottom-nav' };
      this.navStack.replacePath({ name: RouteNames.GRADES, param: param }, { animated: false });
    } else if (targetKind === 'settings') {
      const param: EmptyRouteParam = { from: 'task-bottom-nav' };
      this.navStack.replacePath({ name: RouteNames.SETTINGS, param: param }, { animated: false });
    }
  }

  // ---------------- 顶部概览与筛选 ----------------

  @Builder
  OverviewBar() {
    Row() {
      Column({ space: 4 }) {
        Row({ space: 6 }) {
          Text(`${this.pendingList.length}`)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.brand_primary'))
          Text('项待完成')
            .fontSize(AppTheme.FONT_CAPTION)
            .fontColor($r('app.color.text_primary'))
            .fontWeight(FontWeight.Medium)
          Text(`· 已完成 ${this.doneList.length}`)
            .fontSize(AppTheme.FONT_CAPTION)
            .fontColor($r('app.color.text_secondary'))
        }
        .alignItems(VerticalAlign.Center)
        Text('勾选完成事项，点击卡片编辑详情')
          .fontSize(AppTheme.FONT_MICRO)
          .fontColor($r('app.color.text_tertiary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      HmButton({
        labelText: '添加事项',
        leadingIcon: 'plus',
        btnVariant: 'primary',
        fullWidth: false,
        btnHeightValue: 36,
        btnFontSizeValue: AppTheme.FONT_SMALL,
        onAction: (): void => {
          this.openCreate();
        }
      })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({
      left: AppTheme.CARD_PADDING,
      right: AppTheme.CARD_PADDING,
      top: 13,
      bottom: 13
    })
    .margin({ top: AppTheme.SPACE_MD })
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_LG)
    .border({ width: 1, color: $r('app.color.border_subtle') })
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
      top: AppTheme.SPACE_XS,
      bottom: AppTheme.SPACE_SM
    })
    .backgroundColor($r('app.color.bg_page'))
  }

  // ---------------- 事项卡片与分组 ----------------

  @Builder
  TaskCard(item: CampusTaskItem) {
    Row({ space: AppTheme.SPACE_MD }) {
      Checkbox({ name: item.taskId })
        .select(item.isDone)
        .selectedColor($r('app.color.brand_primary'))
        .width(24)
        .height(24)
        .onChange((): void => {
          this.toggleDone(item);
        })

      Column({ space: 6 }) {
        Text(item.taskTitle)
          .fontSize(AppTheme.FONT_LIST_TITLE)
          .fontWeight(FontWeight.Medium)
          .fontColor(item.isDone ? $r('app.color.text_tertiary') : $r('app.color.text_primary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Row({ space: 8 }) {
          Text(taskKindLabel(item.taskKind))
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(item.taskKind === CampusTaskKind.EXAM
              ? $r('app.color.warning') : $r('app.color.brand_primary'))
            .backgroundColor(item.taskKind === CampusTaskKind.EXAM
              ? $r('app.color.warning_soft') : $r('app.color.brand_soft'))
            .borderRadius(5)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          Text(formatDeadline(item.dueAtMs))
            .fontSize(AppTheme.FONT_CAPTION)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (item.relatedCourseName.length > 0) {
          Row({ space: 4 }) {
            HmIcon({
              iconKind: 'calendar',
              iconSizeValue: 12,
              iconColorValue: $r('app.color.text_tertiary')
            })
            Text(item.relatedCourseName)
              .fontSize(AppTheme.FONT_CAPTION)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 4 }) {
        Text(countdownLabel(item, this.nowMs))
          .fontSize(11)
          .fontWeight(isUrgent(item, this.nowMs) && !item.isDone ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(item.isDone
            ? $r('app.color.text_tertiary')
            : (isUrgent(item, this.nowMs) ? $r('app.color.danger') : $r('app.color.brand_primary')))
          .maxLines(1)
          .padding({ left: 7, right: 7, top: 3, bottom: 3 })
          .backgroundColor(item.isDone
            ? $r('app.color.bg_subtle')
            : (isUrgent(item, this.nowMs) ? $r('app.color.danger_soft') : $r('app.color.brand_soft')))
          .borderRadius(AppTheme.RADIUS_PILL)
      }
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .padding({ left: AppTheme.SPACE_LG, right: AppTheme.SPACE_MD, top: 14, bottom: 14 })
    .backgroundColor(this.pressedTaskKey === `task_${item.taskId}`
      ? $r('app.color.bg_subtle') : $r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_LG)
    .border({ width: 1, color: $r('app.color.border_subtle') })
    .clip(true)
    .alignItems(VerticalAlign.Center)
    .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: AppTheme.PRESS_SCALE_CARD })
    .onTouch((ev: TouchEvent): void => {
      if (ev.type === TouchType.Down) {
        this.pressedTaskKey = `task_${item.taskId}`;
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.pressedTaskKey = '';
      }
    })
    .onClick((): void => {
      this.openEdit(item.taskId);
    })
  }

  @Builder
  SectionTitle(titleText: string) {
    Row({ space: 6 }) {
      Column()
        .width(3)
        .height(12)
        .borderRadius(2)
        .backgroundColor($r('app.color.brand_primary'))
      Text(titleText)
        .fontSize(AppTheme.FONT_SMALL)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ top: AppTheme.SPACE_MD, bottom: AppTheme.SPACE_XS })
  }

  // ---------------- 底部导航（保留课表页四项内容与样式） ----------------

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
      this.BottomNavCell('tasks', '作业', true, 'tasks')
      this.BottomNavCell('grades', '成绩', false, 'grades')
      this.BottomNavCell('settings', '设置', false, 'settings')
    }
    .width('100%')
    .height(AppTheme.NAV_BOTTOM_HEIGHT)
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: { top: 1 }, color: $r('app.color.divider') })
  }

  build() {
    NavDestination() {
      Column() {
        Column() {
          this.OverviewBar()
        }
        .width('100%')
        .padding({
          left: AppTheme.PAGE_HORIZONTAL,
          right: AppTheme.PAGE_HORIZONTAL,
          bottom: AppTheme.SPACE_SM
        })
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
            bottom: AppTheme.SPACE_MD
          })
          .scrollBar(BarState.Off)
        }

        this.BottomBar()
      }
      .width('100%')
      .height('100%')
    }
    .title('作业与考试', { backgroundColor: $r('app.color.bg_page') })
    .backgroundColor($r('app.color.bg_page'))
  }
}
