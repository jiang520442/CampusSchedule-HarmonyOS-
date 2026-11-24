import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { CourseInfo } from '../domain/CourseInfo';
import { SemesterConfig } from '../domain/SemesterConfig';
import { AppConstants, PeriodSlot } from './AppConstants';
import { AppLogger } from './AppLogger';
import { AppContainer } from './AppContainer';
import { resolveTeachingWeek, isCourseActiveInWeek } from '../domain/ScheduleRules';

/** 已发布提醒的映射条目，用于下次重建时精确取消 */
interface ReminderEntry {
  courseId: string;
  reminderId: number;
}

/** 提醒时刻（时分） */
interface RemindClockPoint {
  hourValue: number;
  minuteValue: number;
}

/**
 * 单个应用可注册的代理提醒数量上限。
 * 大一课程多时可能超过，超出部分按「周一→周日、第 1→12 节」顺序截断，
 * 优先保证本周靠前的课程能提醒。
 */
const MAX_REMINDERS: number = 30;

/**
 * 课前提醒服务（FR-05）。
 * 使用后台代理提醒 reminderAgentManager（系统闹钟调度，应用未运行也能触发），
 * 而不是受白名单限制的后台长时任务。
 *
 * 发布策略：
 * 1. 先取消上一轮全部提醒（含旧课表残留），避免累积占满配额；
 * 2. 只发布「当前教学周内会实际发生」的课程——已结课的、非本单双周的都不发；
 * 3. 按星期与节次排序，最多 30 条。
 * 结课与单双周的淘汰靠「每次应用启动 + 每次数据变更」重建来滚动生效。
 */
export class ReminderService {
  private static isBusy: boolean = false;
  /** 只在首次失败时做一次配额诊断，避免刷日志 */
  private static hasDiagnosed: boolean = false;

  /** 首次发布失败时读取当前已注册提醒数，用于区分「配额耗尽」与「设备不支持」 */
  private static async diagnoseQuota(): Promise<void> {
    if (ReminderService.hasDiagnosed) {
      return;
    }
    ReminderService.hasDiagnosed = true;
    try {
      const valid: reminderAgentManager.ReminderRequest[] =
        await reminderAgentManager.getValidReminders();
      AppLogger.warn(`提醒诊断：当前设备已注册 ${valid.length} 条代理提醒`);
    } catch (error) {
      AppLogger.warn(`提醒诊断失败: ${JSON.stringify(error)}`);
    }
  }

  /** 从存储读取数据后整体重建，供各写操作成功后调用 */
  static async rebuildFromStorage(): Promise<void> {
    try {
      const courses: CourseInfo[] = await AppContainer.courseRepo.listAll();
      const conf: SemesterConfig = await AppContainer.settingsRepo.load(Date.now());
      await ReminderService.apply(courses, conf);
    } catch (error) {
      AppLogger.warn(`重建提醒失败（不阻断主流程）: ${JSON.stringify(error)}`);
    }
  }

  /**
   * 导入课表前调用：清空旧课表遗留的全部提醒。
   * 导入会整表替换课程，旧的 courseId 全部失效；若不先清空，
   * 残留提醒会一直占着配额，直到被系统回收或用户手动清理。
   */
  static async purgeBeforeImport(): Promise<void> {
    const cancelled: number = await ReminderService.cancelAll();
    AppLogger.info(`导入前清理旧提醒: ${cancelled} 条`);
  }

  private static async apply(courses: CourseInfo[], conf: SemesterConfig): Promise<void> {
    if (ReminderService.isBusy) {
      return;
    }
    ReminderService.isBusy = true;
    try {
      const cancelled: number = await ReminderService.cancelAll();

      if (!conf.remindEnabled) {
        AppLogger.info(`提醒已关闭，清理 ${cancelled} 条后跳过发布`);
        return;
      }

      const nowMs: number = Date.now();
      const currentWeek: number = resolveTeachingWeek(conf, nowMs);

      // 只保留本周真正会上的课：排除已结课、非本单双周的课程
      const activeCourses: CourseInfo[] = [];
      for (let index: number = 0; index < courses.length; index++) {
        const course: CourseInfo = courses[index];
        if (isCourseActiveInWeek(course, currentWeek)) {
          activeCourses.push(course);
        }
      }

      // 按星期、节次排序，保证截断时优先保留本周靠前的课
      activeCourses.sort((left: CourseInfo, right: CourseInfo): number => {
        if (left.dayOfWeek !== right.dayOfWeek) {
          return left.dayOfWeek - right.dayOfWeek;
        }
        return left.startPeriod - right.startPeriod;
      });

      const publishCount: number = activeCourses.length > MAX_REMINDERS
        ? MAX_REMINDERS : activeCourses.length;
      if (activeCourses.length > MAX_REMINDERS) {
        AppLogger.warn(`本周课程 ${activeCourses.length} 门，超过提醒上限 ${MAX_REMINDERS}，仅发布前 ${MAX_REMINDERS} 条`);
      }

      const published: ReminderEntry[] = [];
      for (let index: number = 0; index < publishCount; index++) {
        const course: CourseInfo = activeCourses[index];
        const point: RemindClockPoint | undefined =
          ReminderService.resolveRemindPoint(course, conf.remindAheadMinutes);
        if (point === undefined) {
          continue;
        }
        try {
          const request: reminderAgentManager.ReminderRequestAlarm = {
            reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_ALARM,
            hour: point.hourValue,
            minute: point.minuteValue,
            daysOfWeek: [course.dayOfWeek],
            title: '上课提醒',
            content: `${course.courseName} 将于 ${course.locationName.length > 0
              ? course.locationName : '教室'} 开始`
          };
          const reminderId: number = await reminderAgentManager.publishReminder(request);
          const entry: ReminderEntry = { courseId: course.courseId, reminderId: reminderId };
          published.push(entry);
        } catch (error) {
          // 单条失败不阻断其余课程；常见原因是未授予提醒权限或配额耗尽
          ReminderService.diagnoseQuota();
          AppLogger.warn(`课程「${course.courseName}」提醒发布失败: ${JSON.stringify(error)}`);
        }
      }

      await AppContainer.settingsRepo.saveReminderMap(JSON.stringify(published));
      AppLogger.info(`提醒重建完成：本周 ${activeCourses.length} 门，清理 ${cancelled} 条，发布 ${published.length} 条`);
    } finally {
      ReminderService.isBusy = false;
    }
  }

  /** 取消上一轮保存的全部提醒，返回成功取消条数 */
  private static async cancelAll(): Promise<number> {
    const mapJson: string = await AppContainer.settingsRepo.loadReminderMap();
    if (mapJson.length === 0) {
      return 0;
    }
    let entries: ReminderEntry[];
    try {
      entries = JSON.parse(mapJson) as ReminderEntry[];
    } catch (error) {
      await AppContainer.settingsRepo.saveReminderMap('');
      AppLogger.warn('提醒映射解析失败，已重置映射表');
      return 0;
    }
    if (entries === undefined || entries === null) {
      await AppContainer.settingsRepo.saveReminderMap('');
      return 0;
    }
    let cancelled: number = 0;
    for (let index: number = 0; index < entries.length; index++) {
      const entry: ReminderEntry = entries[index];
      if (entry === undefined || entry === null) {
        continue;
      }
      try {
        await reminderAgentManager.cancelReminder(entry.reminderId);
        cancelled += 1;
      } catch (error) {
        AppLogger.warn(`取消提醒 ${entry.reminderId} 失败: ${JSON.stringify(error)}`);
      }
    }
    await AppContainer.settingsRepo.saveReminderMap('');
    return cancelled;
  }

  /**
   * 计算提醒时刻：上课时刻 - 提前分钟数。
   * 结果落在同一自然日内；若提前量导致跨日，按 00:00 处理，不做跨天拆分。
   */
  private static resolveRemindPoint(course: CourseInfo,
    aheadMinutes: number): RemindClockPoint | undefined {
    const periods: PeriodSlot[] = AppConstants.DEFAULT_PERIODS;
    let startMinute: number = -1;
    for (let index: number = 0; index < periods.length; index++) {
      if (periods[index].periodIndex === course.startPeriod) {
        startMinute = periods[index].startMinute;
        break;
      }
    }
    if (startMinute < 0) {
      return undefined;
    }
    const remindMinute: number = startMinute - aheadMinutes < 0 ? 0 : startMinute - aheadMinutes;
    const point: RemindClockPoint = {
      hourValue: Math.floor(remindMinute / 60),
      minuteValue: remindMinute % 60
    };
    return point;
  }
}
