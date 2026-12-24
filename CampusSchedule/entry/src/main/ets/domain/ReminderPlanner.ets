import { CourseInfo, CourseWeekType } from './CourseInfo';
import { SemesterConfig } from './SemesterConfig';
import { AppConstants, PeriodSlot } from '../common/AppConstants';
import {
  expandCourseWeeks,
  isCourseActiveInWeek,
  rawTeachingWeek,
  startOfDayMs,
  weekStartMs
} from './ScheduleRules';

/**
 * 提醒规划纯逻辑（不依赖系统 API，供 ReminderService 与设置页共用）。
 * 逐日推算教学周，跳过开学前与学期结束后，只保留该周实际开课的课程。
 */

const MS_PER_DAY: number = 24 * 60 * 60 * 1000;
/** 一次性提醒的滚动覆盖天数（受代理提醒 30 条上限约束，每次启动/回前台重建） */
export const REMINDER_HORIZON_DAYS: number = 21;

export interface ReminderOccurrence {
  course: CourseInfo;
  /** 提醒触发时刻（上课时刻 - 提前分钟数） */
  remindAtMs: number;
  /** 上课开始时刻 */
  classStartMs: number;
}

/** 取 nowMs 所在自然日向后偏移 offsetDays 天的 00:00 */
function dayStartWithOffset(nowMs: number, offsetDays: number): number {
  const base: Date = new Date(nowMs);
  return new Date(base.getFullYear(), base.getMonth(), base.getDate() + offsetDays).getTime();
}

/** 星期一=1 ... 星期日=7 */
function dayOfWeekOf(dayStartMs: number): number {
  const jsDay: number = new Date(dayStartMs).getDay();
  return jsDay === 0 ? 7 : jsDay;
}

function periodStartMinute(course: CourseInfo): number {
  const periods: PeriodSlot[] = AppConstants.DEFAULT_PERIODS;
  for (let index: number = 0; index < periods.length; index++) {
    if (periods[index].periodIndex === course.startPeriod) {
      return periods[index].startMinute;
    }
  }
  return -1;
}

function buildOccurrence(course: CourseInfo, dayStartMs: number, conf: SemesterConfig): ReminderOccurrence | undefined {
  const startMinute: number = periodStartMinute(course);
  if (startMinute < 0) {
    return undefined;
  }
  const classStartMs: number = dayStartMs + startMinute * 60 * 1000;
  const remindAtMs: number = classStartMs - conf.remindAheadMinutes * 60 * 1000;
  const occurrence: ReminderOccurrence = {
    course: course,
    remindAtMs: remindAtMs,
    classStartMs: classStartMs
  };
  return occurrence;
}

/**
 * 从 nowMs 起向后 8 天内找最早的一条「上课前 N 分钟」。
 * 开学前与学期结束后都跳过，避免结课后还按最后一周的课表重复提醒。
 */
export function findNextOccurrence(courses: CourseInfo[], conf: SemesterConfig,
  nowMs: number): ReminderOccurrence | undefined {
  const semesterStartDay: number = startOfDayMs(conf.startDateMs);
  let best: ReminderOccurrence | undefined = undefined;
  for (let offset: number = 0; offset <= 7; offset++) {
    const dayStartMs: number = dayStartWithOffset(nowMs, offset);
    if (dayStartMs < semesterStartDay) {
      continue;
    }
    const week: number = rawTeachingWeek(conf, dayStartMs);
    if (week < 1 || week > conf.totalWeeks) {
      continue;
    }
    const dayOfWeek: number = dayOfWeekOf(dayStartMs);
    for (let index: number = 0; index < courses.length; index++) {
      const course: CourseInfo = courses[index];
      if (course.dayOfWeek !== dayOfWeek) {
        continue;
      }
      if (!isCourseActiveInWeek(course, week)) {
        continue;
      }
      const occurrence: ReminderOccurrence | undefined = buildOccurrence(course, dayStartMs, conf);
      if (occurrence === undefined) {
        continue;
      }
      if (occurrence.remindAtMs <= nowMs) {
        continue;
      }
      if (best === undefined || occurrence.remindAtMs < best.remindAtMs) {
        best = occurrence;
      }
    }
  }
  return best;
}

/**
 * 收集 nowMs 起未来 horizonDays 天内所有「提醒时刻晚于现在」的课程节次。
 * 用于单双周 / 离散周次课程的一次性提醒（每周重复的日历提醒无法表达奇偶周）。
 * 结果按提醒时刻升序。
 */
export function collectUpcomingOccurrences(courses: CourseInfo[], conf: SemesterConfig,
  nowMs: number, horizonDays: number): ReminderOccurrence[] {
  const semesterStartDay: number = startOfDayMs(conf.startDateMs);
  const result: ReminderOccurrence[] = [];
  for (let offset: number = 0; offset <= horizonDays; offset++) {
    const dayStartMs: number = dayStartWithOffset(nowMs, offset);
    if (dayStartMs < semesterStartDay) {
      continue;
    }
    const week: number = rawTeachingWeek(conf, dayStartMs);
    if (week < 1 || week > conf.totalWeeks) {
      continue;
    }
    const dayOfWeek: number = dayOfWeekOf(dayStartMs);
    for (let index: number = 0; index < courses.length; index++) {
      const course: CourseInfo = courses[index];
      if (course.dayOfWeek !== dayOfWeek) {
        continue;
      }
      if (!isCourseActiveInWeek(course, week)) {
        continue;
      }
      const occurrence: ReminderOccurrence | undefined = buildOccurrence(course, dayStartMs, conf);
      if (occurrence === undefined || occurrence.remindAtMs <= nowMs) {
        continue;
      }
      result.push(occurrence);
    }
  }
  result.sort((left: ReminderOccurrence, right: ReminderOccurrence): number => {
    if (left.remindAtMs !== right.remindAtMs) {
      return left.remindAtMs - right.remindAtMs;
    }
    if (left.course.courseName === right.course.courseName) {
      return 0;
    }
    return left.course.courseName < right.course.courseName ? -1 : 1;
  });
  return result;
}

/**
 * 单门课程在 nowMs 之后 8 天内的第一条有效提醒（用于「每周重复」日历提醒的首次触发时刻）。
 */
export function findNextOccurrenceOfCourse(course: CourseInfo, conf: SemesterConfig,
  nowMs: number): ReminderOccurrence | undefined {
  const semesterStartDay: number = startOfDayMs(conf.startDateMs);
  for (let offset: number = 0; offset <= 7; offset++) {
    const dayStartMs: number = dayStartWithOffset(nowMs, offset);
    if (dayStartMs < semesterStartDay) {
      continue;
    }
    const week: number = rawTeachingWeek(conf, dayStartMs);
    if (week < 1 || week > conf.totalWeeks) {
      continue;
    }
    if (dayOfWeekOf(dayStartMs) !== course.dayOfWeek) {
      continue;
    }
    if (!isCourseActiveInWeek(course, week)) {
      continue;
    }
    const occurrence: ReminderOccurrence | undefined = buildOccurrence(course, dayStartMs, conf);
    if (occurrence !== undefined && occurrence.remindAtMs > nowMs) {
      return occurrence;
    }
  }
  return undefined;
}

/**
 * 是否可以用「每周重复 + 到期日」的日历提醒覆盖整学期：
 * 仅当课程为每周、且周次是连续区间（如 1-16 周）时成立；
 * 单双周或离散周次（如 1,2,3,5,7 或 1-5,7-18）必须走一次性提醒。
 */
export function hasWeeklyRepeatPattern(course: CourseInfo): boolean {
  if (course.weekType !== CourseWeekType.EVERY_WEEK) {
    return false;
  }
  const weeks: number[] = expandCourseWeeks(course);
  if (weeks.length === 0) {
    return false;
  }
  const first: number = weeks[0];
  const last: number = weeks[weeks.length - 1];
  return last - first + 1 === weeks.length;
}

/**
 * 课程在本学期内最后一个上课日的 23:59:59 时间戳；无有效周次返回 -1。
 * 作为每周重复日历提醒的 endDateTime，避免结课后继续响。
 */
export function lastCourseDayEndMs(course: CourseInfo, conf: SemesterConfig): number {
  const weeks: number[] = expandCourseWeeks(course);
  let lastWeek: number = -1;
  for (let index: number = 0; index < weeks.length; index++) {
    const week: number = weeks[index];
    if (week >= 1 && week <= conf.totalWeeks && week > lastWeek) {
      lastWeek = week;
    }
  }
  if (lastWeek < 1) {
    return -1;
  }
  const dayStartMs: number = weekStartMs(conf, lastWeek) + (course.dayOfWeek - 1) * MS_PER_DAY;
  const end: Date = new Date(dayStartMs);
  end.setHours(23, 59, 59, 0);
  return end.getTime();
}
