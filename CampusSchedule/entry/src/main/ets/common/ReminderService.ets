import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { CourseInfo } from '../domain/CourseInfo';
import { SemesterConfig } from '../domain/SemesterConfig';
import {
  collectUpcomingOccurrences,
  findNextOccurrence,
  findNextOccurrenceOfCourse,
  hasWeeklyRepeatPattern,
  lastCourseDayEndMs,
  REMINDER_HORIZON_DAYS,
  ReminderOccurrence
} from '../domain/ReminderPlanner';
import { expandCourseWeeks, formatClockMs } from '../domain/ScheduleRules';
import { AppLogger } from './AppLogger';
import { AppContainer } from './AppContainer';

/** 已发布提醒的映射条目，用于下次重建时精确取消 */
interface ReminderEntry {
  courseId: string;
  reminderId: number;
}

/** 一条待发布的每周重复提醒（覆盖整学期） */
interface RepeatReminderPlan {
  occurrence: ReminderOccurrence;
  endAtMs: number;
}

/** 单个应用可注册的代理提醒数量上限 */
const MAX_REMINDERS: number = 30;

/**
 * 课前提醒服务（FR-05）。
 *
 * 与旧实现的区别：旧实现用 ReminderRequestAlarm + daysOfWeek 每周无限重复，
 * 单双周课程会在错误周响、课程结课后仍永不停止。现改为：
 * 1. 每周固定、周次连续（如 1-16 周）的课程：用 ReminderRequestCalendar
 *    按周重复 + endDateTime（最后一次课的当天 23:59:59），只会覆盖有效教学周与学期内；
 * 2. 单双周、离散/区间周次（如 1-5,7-18）的课程：无法用 weekly repeat 表达，
 *    改为一次性 Calendar 提醒，滚动排未来 REMINDER_HORIZON_DAYS 天内实际开课的节次；
 * 3. 每次数据变更、设置保存、应用回到前台/冷启动时整体重建，先取消旧提醒再发布；
 * 4. 所有课程都按 rawTeachingWeek 过滤，开学前与学期结束后不排提醒。
 * 5. 总数受 MAX_REMINDERS=30 限制：先保证每周重复课程，剩余配额给最近的一次性提醒。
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

  /** 供设置页展示「下一条提醒」，与排程共用同一套判定（纯函数，不读写系统提醒） */
  static findNextReminder(courses: CourseInfo[], conf: SemesterConfig,
    nowMs: number): ReminderOccurrence | undefined {
    if (!conf.remindEnabled) {
      return undefined;
    }
    return findNextOccurrence(courses, conf, nowMs);
  }

  private static toLocalDateTime(ms: number): reminderAgentManager.LocalDateTime {
    const date: Date = new Date(ms);
    const value: reminderAgentManager.LocalDateTime = {
      year: date.getFullYear(),
      month: date.getMonth() + 1,
      day: date.getDate(),
      hour: date.getHours(),
      minute: date.getMinutes(),
      second: 0
    };
    return value;
  }

  private static buildContent(occurrence: ReminderOccurrence): string {
    const course: CourseInfo = occurrence.course;
    const locationText: string = course.locationName.length > 0 ? ` 在 ${course.locationName}` : '';
    return `「${course.courseName}」将于 ${formatClockMs(occurrence.classStartMs)}${locationText} 开始`;
  }

  private static buildRequest(occurrence: ReminderOccurrence,
    endAtMs: number, weeklyRepeat: boolean): reminderAgentManager.ReminderRequestCalendar {
    const request: reminderAgentManager.ReminderRequestCalendar = {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
      dateTime: ReminderService.toLocalDateTime(occurrence.remindAtMs),
      title: '上课提醒',
      content: ReminderService.buildContent(occurrence)
    };
    if (weeklyRepeat) {
      request.daysOfWeek = [occurrence.course.dayOfWeek];
      request.endDateTime = ReminderService.toLocalDateTime(endAtMs);
    }
    return request;
  }

  private static async publishOne(request: reminderAgentManager.ReminderRequestCalendar,
    courseId: string, published: ReminderEntry[]): Promise<void> {
    try {
      const reminderId: number = await reminderAgentManager.publishReminder(request);
      const entry: ReminderEntry = { courseId: courseId, reminderId: reminderId };
      published.push(entry);
    } catch (error) {
      // 单条失败不阻断其余课程；常见原因是未授予提醒权限或配额耗尽
      ReminderService.diagnoseQuota();
      AppLogger.warn(`提醒发布失败(courseId=${courseId}): ${JSON.stringify(error)}`);
    }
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
      if (conf.totalWeeks < 1) {
        AppLogger.info('总周数无效，跳过提醒发布');
        return;
      }

      const nowMs: number = Date.now();
      // 只保留本学期内仍有课的课程；并为「每周重复」与「一次性窗口」分类
      const repeatPlans: RepeatReminderPlan[] = [];
      const irregularCourses: CourseInfo[] = [];
      for (let index: number = 0; index < courses.length; index++) {
        const course: CourseInfo = courses[index];
        const weeks: number[] = expandCourseWeeks(course);
        let hasWeekInSemester: boolean = false;
        for (let w: number = 0; w < weeks.length; w++) {
          if (weeks[w] >= 1 && weeks[w] <= conf.totalWeeks) {
            hasWeekInSemester = true;
            break;
          }
        }
        if (!hasWeekInSemester) {
          continue;
        }
        if (hasWeeklyRepeatPattern(course)) {
          const next: ReminderOccurrence | undefined =
            findNextOccurrenceOfCourse(course, conf, nowMs);
          const endAtMs: number = lastCourseDayEndMs(course, conf);
          if (next !== undefined && endAtMs > nowMs) {
            repeatPlans.push({ occurrence: next, endAtMs: endAtMs });
            continue;
          }
        }
        irregularCourses.push(course);
      }

      // 每周重复课程按星期、节次排序，保证配额紧张时优先保留靠前的课
      repeatPlans.sort((left: RepeatReminderPlan, right: RepeatReminderPlan): number => {
        const a: CourseInfo = left.occurrence.course;
        const b: CourseInfo = right.occurrence.course;
        if (a.dayOfWeek !== b.dayOfWeek) {
          return a.dayOfWeek - b.dayOfWeek;
        }
        return a.startPeriod - b.startPeriod;
      });

      const published: ReminderEntry[] = [];
      let skipped: number = 0;
      for (let index: number = 0; index < repeatPlans.length; index++) {
        if (published.length >= MAX_REMINDERS) {
          skipped += 1;
          continue;
        }
        const plan: RepeatReminderPlan = repeatPlans[index];
        const request: reminderAgentManager.ReminderRequestCalendar =
          ReminderService.buildRequest(plan.occurrence, plan.endAtMs, true);
        await ReminderService.publishOne(request, plan.occurrence.course.courseId, published);
      }

      const upcoming: ReminderOccurrence[] =
        collectUpcomingOccurrences(irregularCourses, conf, nowMs, REMINDER_HORIZON_DAYS);
      let oneOffPlanned: number = 0;
      for (let index: number = 0; index < upcoming.length; index++) {
        const occurrence: ReminderOccurrence = upcoming[index];
        if (published.length >= MAX_REMINDERS) {
          // 未发布的剩余一次性提醒都算被配额截断
          skipped += upcoming.length - index;
          break;
        }
        oneOffPlanned += 1;
        const request: reminderAgentManager.ReminderRequestCalendar =
          ReminderService.buildRequest(occurrence, 0, false);
        await ReminderService.publishOne(request, occurrence.course.courseId, published);
      }

      await AppContainer.settingsRepo.saveReminderMap(JSON.stringify(published));
      if (skipped > 0) {
        AppLogger.warn(`提醒超过上限 ${MAX_REMINDERS}，本次有 ${skipped} 条未发布`);
      }
      AppLogger.info(`提醒重建完成：每周重复课 ${repeatPlans.length} 门，一次性候选 ${upcoming.length} 条`
        + `（已排 ${oneOffPlanned} 条），清理 ${cancelled} 条，发布 ${published.length} 条`);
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
}
