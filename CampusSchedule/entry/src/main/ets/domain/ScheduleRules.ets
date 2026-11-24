import { CourseInfo, CourseWeekType } from './CourseInfo';
import { SemesterConfig, mondayStartOfWeek } from './SemesterConfig';

const MS_PER_DAY: number = 24 * 60 * 60 * 1000;

/** 取当天 00:00 的时间戳 */
export function startOfDayMs(ms: number): number {
  const date: Date = new Date(ms);
  date.setHours(0, 0, 0, 0);
  return date.getTime();
}

/** 个位数补零 */
function padTwo(raw: number): string {
  return raw < 10 ? `0${raw}` : `${raw}`;
}

/** 分钟偏移 → HH:mm */
export function formatMinuteOfDay(minuteOfDay: number): string {
  const hour: number = Math.floor(minuteOfDay / 60);
  const minute: number = minuteOfDay % 60;
  return `${padTwo(hour)}:${padTwo(minute)}`;
}

/** 时间戳 → YYYY-MM-DD */
export function formatDateMs(ms: number): string {
  const date: Date = new Date(ms);
  return `${date.getFullYear()}-${padTwo(date.getMonth() + 1)}-${padTwo(date.getDate())}`;
}

/** 时间戳 → MM-DD */
export function formatMonthDay(ms: number): string {
  const date: Date = new Date(ms);
  return `${padTwo(date.getMonth() + 1)}-${padTwo(date.getDate())}`;
}

/** 整日差（b - a），按自然日计算 */
export function dayGap(aMs: number, bMs: number): number {
  const a: number = startOfDayMs(aMs);
  const b: number = startOfDayMs(bMs);
  return Math.round((b - a) / MS_PER_DAY);
}

/**
 * 学期第 1 周的周一。
 * 开学第一天未必是周一（例如 2026-09-02 是周三），课表以自然周（周一~周日）为单位展示，
 * 因此统一把第 1 周对齐到「开学日所在自然周的周一」，否则表头日期与星期会错位。
 */
export function semesterFirstMondayMs(config: SemesterConfig): number {
  return mondayStartOfWeek(config.startDateMs);
}

/**
 * 由开学日期推算给定时刻处于第几教学周。
 * 结果夹紧到 [1, totalWeeks]：未开学返回 1，超出学期返回总周数。
 */
export function resolveTeachingWeek(config: SemesterConfig, nowMs: number): number {
  const gapDays: number = dayGap(semesterFirstMondayMs(config), nowMs);
  const rawWeek: number = Math.floor(gapDays / 7) + 1;
  if (rawWeek < 1) {
    return 1;
  }
  if (rawWeek > config.totalWeeks) {
    return config.totalWeeks;
  }
  return rawWeek;
}

/** 该时刻是否已开学（用于「未开学」提示） */
export function isBeforeSemesterStart(config: SemesterConfig, nowMs: number): boolean {
  return startOfDayMs(nowMs) < startOfDayMs(config.startDateMs);
}

/** 某教学周对应周的周一 00:00 时间戳 */
export function weekStartMs(config: SemesterConfig, week: number): number {
  return semesterFirstMondayMs(config) + (week - 1) * 7 * MS_PER_DAY;
}

/** 单双周是否匹配指定教学周 */
export function matchWeekType(weekType: CourseWeekType, week: number): boolean {
  if (weekType === CourseWeekType.EVERY_WEEK) {
    return true;
  }
  const isOddWeek: boolean = week % 2 === 1;
  if (weekType === CourseWeekType.ODD_WEEK) {
    return isOddWeek;
  }
  return !isOddWeek;
}

/**
 * 把课程展开成实际的上课周次数组。
 * 有 weekSetText（离散周次）时按其解析，否则按 startWeek~endWeek 连续展开。
 */
export function expandCourseWeeks(course: CourseInfo): number[] {
  const weeks: number[] = [];
  if (course.weekSetText.length > 0) {
    const parts: string[] = course.weekSetText.split(',');
    for (let index: number = 0; index < parts.length; index++) {
      const parsed: number = Number.parseInt(parts[index].trim(), 10);
      if (!Number.isNaN(parsed) && parsed > 0) {
        weeks.push(parsed);
      }
    }
    return weeks;
  }
  const start: number = course.startWeek < 1 ? 1 : course.startWeek;
  const end: number = course.endWeek < start ? start : course.endWeek;
  for (let week: number = start; week <= end; week++) {
    weeks.push(week);
  }
  return weeks;
}

/** 课程在指定教学周是否上课 */
export function isCourseActiveInWeek(course: CourseInfo, week: number): boolean {
  const weeks: number[] = expandCourseWeeks(course);
  let matched: boolean = false;
  for (let index: number = 0; index < weeks.length; index++) {
    if (weeks[index] === week) {
      matched = true;
      break;
    }
  }
  if (!matched) {
    return false;
  }
  return matchWeekType(course.weekType, week);
}

/** 单双周相容性：每周年/同类周型不冲突，单周与双周互斥 */
function isWeekTypeCompatible(a: CourseWeekType, b: CourseWeekType): boolean {
  if (a === CourseWeekType.EVERY_WEEK || b === CourseWeekType.EVERY_WEEK) {
    return true;
  }
  return a === b;
}

/** 两门课周次集合是否存在交集（含单双周判定） */
function isWeekRangeOverlapped(a: CourseInfo, b: CourseInfo): boolean {
  if (!isWeekTypeCompatible(a.weekType, b.weekType)) {
    return false;
  }
  const aWeeks: number[] = expandCourseWeeks(a);
  const bWeeks: number[] = expandCourseWeeks(b);
  for (let i: number = 0; i < aWeeks.length; i++) {
    for (let j: number = 0; j < bWeeks.length; j++) {
      if (aWeeks[i] === bWeeks[j]) {
        return true;
      }
    }
  }
  return false;
}

/**
 * 时间冲突检测：同一天 + 节次区间重叠 + 周次区间重叠。
 * 用于保存课程前的校验，返回冲突对象便于界面提示。
 */
export function findConflictCourse(candidate: CourseInfo, existing: CourseInfo[]): CourseInfo | undefined {
  for (let index: number = 0; index < existing.length; index++) {
    const other: CourseInfo = existing[index];
    if (other.courseId === candidate.courseId) {
      continue;
    }
    if (other.dayOfWeek !== candidate.dayOfWeek) {
      continue;
    }
    const periodOverlap: boolean = candidate.startPeriod <= other.endPeriod
      && other.startPeriod <= candidate.endPeriod;
    if (!periodOverlap) {
      continue;
    }
    if (isWeekRangeOverlapped(candidate, other)) {
      return other;
    }
  }
  return undefined;
}

/**
 * 取某教学周某天的课程，按起始节次升序。
 * 供周课表渲染直接使用。
 */
export function pickCoursesOfDay(courses: CourseInfo[], week: number, dayOfWeek: number): CourseInfo[] {
  const picked: CourseInfo[] = [];
  for (let index: number = 0; index < courses.length; index++) {
    const item: CourseInfo = courses[index];
    if (item.dayOfWeek !== dayOfWeek) {
      continue;
    }
    if (isCourseActiveInWeek(item, week)) {
      picked.push(item);
    }
  }
  picked.sort((left: CourseInfo, right: CourseInfo): number => left.startPeriod - right.startPeriod);
  return picked;
}
