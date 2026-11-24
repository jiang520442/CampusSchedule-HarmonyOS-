import { CourseInfo, CourseWeekType } from './CourseInfo';
import { AppConstants } from '../common/AppConstants';
import { courseTimeRangeText } from './ScheduleLayout';
import { expandCourseWeeks } from './ScheduleRules';

/** 展示层文本拼装，集中在这里避免各页面重复写判断。 */

/** 把周次数组压成 "1-5,7-18" 这类紧凑文本 */
export function compressWeekList(weeks: number[]): string {
  if (weeks.length === 0) {
    return '';
  }
  const sorted: number[] = weeks.slice().sort((left: number, right: number): number => left - right);
  const parts: string[] = [];
  let rangeStart: number = sorted[0];
  let rangeEnd: number = sorted[0];
  for (let index: number = 1; index < sorted.length; index++) {
    const current: number = sorted[index];
    if (current === rangeEnd + 1) {
      rangeEnd = current;
      continue;
    }
    parts.push(rangeStart === rangeEnd ? `${rangeStart}` : `${rangeStart}-${rangeEnd}`);
    rangeStart = current;
    rangeEnd = current;
  }
  parts.push(rangeStart === rangeEnd ? `${rangeStart}` : `${rangeStart}-${rangeEnd}`);
  return parts.join(',');
}

export function weekTypeLabel(weekType: CourseWeekType): string {
  if (weekType === CourseWeekType.ODD_WEEK) {
    return '单周';
  }
  if (weekType === CourseWeekType.EVEN_WEEK) {
    return '双周';
  }
  return '每周';
}

export function dayLabel(dayOfWeek: number): string {
  if (dayOfWeek < 1 || dayOfWeek > 7) {
    return '未知';
  }
  return AppConstants.WEEKDAY_FULL_LABELS[dayOfWeek - 1];
}

export function periodRangeLabel(course: CourseInfo): string {
  if (course.startPeriod === course.endPeriod) {
    return `第 ${course.startPeriod} 节`;
  }
  return `第 ${course.startPeriod} - ${course.endPeriod} 节`;
}

export function weekRangeLabel(course: CourseInfo): string {
  const typeText: string = weekTypeLabel(course.weekType);
  if (course.weekSetText.length > 0) {
    const packed: string = compressWeekList(expandCourseWeeks(course));
    return `第 ${packed} 周 · ${typeText}`;
  }
  if (course.startWeek === course.endWeek) {
    return `第 ${course.startWeek} 周 · ${typeText}`;
  }
  return `第 ${course.startWeek} - ${course.endWeek} 周 · ${typeText}`;
}

/** 组合出「周三 第3-4节 10:00-11:40」这类一行摘要 */
export function scheduleSummary(course: CourseInfo): string {
  const timeText: string = courseTimeRangeText(course);
  const base: string = `${dayLabel(course.dayOfWeek)} ${periodRangeLabel(course)}`;
  return timeText.length > 0 ? `${base} · ${timeText}` : base;
}
