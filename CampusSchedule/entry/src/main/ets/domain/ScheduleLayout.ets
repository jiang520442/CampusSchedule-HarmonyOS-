import { CourseInfo } from './CourseInfo';
import { pickCoursesOfDay } from './ScheduleRules';
import { formatMinuteOfDay } from './ScheduleRules';
import { AppConstants, PeriodSlot } from '../common/AppConstants';

/**
 * 课表渲染单元。
 * 把「跨节次课程」拍平成「占 N 节的槽位序列」，页面层只做 ForEach，不在 build() 里算布局。
 */
export interface DaySlotItem {
  /** ForEach key，形如 3_5（第3天第5节起） */
  slotKey: string;
  /** 占几节高度 */
  slotSpan: number;
  /** 是否为空白占位 */
  isBlank: boolean;
  /** 以下仅在课程槽位有效 */
  courseId: string;
  courseName: string;
  locationName: string;
  colorHex: string;
  periodRangeText: string;
}

function makeBlankSlot(dayOfWeek: number, startPeriod: number, span: number): DaySlotItem {
  const blank: DaySlotItem = {
    slotKey: `b_${dayOfWeek}_${startPeriod}`,
    slotSpan: span,
    isBlank: true,
    courseId: '',
    courseName: '',
    locationName: '',
    colorHex: '',
    periodRangeText: ''
  };
  return blank;
}

function makeCourseSlot(course: CourseInfo, dayOfWeek: number, startPeriod: number,
  span: number): DaySlotItem {
  const periodLabel: string = course.startPeriod === course.endPeriod
    ? `第${course.startPeriod}节`
    : `第${course.startPeriod}-${course.endPeriod}节`;
  const slot: DaySlotItem = {
    // key 里带课程名：导入/改名后 courseId 不变但内容变了，若只用 id 做 key，
    // ArkUI 会复用旧组件导致界面显示旧课程名。
    slotKey: `c_${dayOfWeek}_${startPeriod}_${course.courseId}_${course.courseName}`,
    slotSpan: span,
    isBlank: false,
    courseId: course.courseId,
    courseName: course.courseName,
    locationName: course.locationName,
    colorHex: course.colorHex,
    periodRangeText: periodLabel
  };
  return slot;
}

/**
 * 生成某一天在指定教学周的槽位序列。
 * 对脏数据（节次越界、时间重叠）做夹紧与跳过处理，保证渲染不崩。
 */
export function buildDaySlots(courses: CourseInfo[], week: number, dayOfWeek: number,
  totalPeriods: number): DaySlotItem[] {
  const dayCourses: CourseInfo[] = pickCoursesOfDay(courses, week, dayOfWeek);
  const slots: DaySlotItem[] = [];
  let cursor: number = 1;

  for (let index: number = 0; index < dayCourses.length; index++) {
    const course: CourseInfo = dayCourses[index];
    const rawStart: number = course.startPeriod;
    const rawEnd: number = course.endPeriod;
    const effectiveStart: number = rawStart > cursor ? rawStart : cursor;
    if (effectiveStart > totalPeriods) {
      continue;
    }
    const effectiveEnd: number = rawEnd > totalPeriods ? totalPeriods : rawEnd;
    if (effectiveEnd < effectiveStart) {
      continue;
    }
    if (effectiveStart > cursor) {
      slots.push(makeBlankSlot(dayOfWeek, cursor, effectiveStart - cursor));
    }
    slots.push(makeCourseSlot(course, dayOfWeek, effectiveStart, effectiveEnd - effectiveStart + 1));
    cursor = effectiveEnd + 1;
  }

  if (cursor <= totalPeriods) {
    slots.push(makeBlankSlot(dayOfWeek, cursor, totalPeriods - cursor + 1));
  }
  return slots;
}

/** 第几节对应的起始时刻文本，用于左侧时间列 */
export function periodTimeLabel(periodIndex: number): string {
  const list: PeriodSlot[] = AppConstants.DEFAULT_PERIODS;
  for (let index: number = 0; index < list.length; index++) {
    if (list[index].periodIndex === periodIndex) {
      return formatMinuteOfDay(list[index].startMinute);
    }
  }
  return '';
}

/** 一门课当天的起止时刻，用于详情页展示 */
export function courseTimeRangeText(course: CourseInfo): string {
  const list: PeriodSlot[] = AppConstants.DEFAULT_PERIODS;
  let startText: string = '';
  let endText: string = '';
  for (let index: number = 0; index < list.length; index++) {
    const slot: PeriodSlot = list[index];
    if (slot.periodIndex === course.startPeriod) {
      startText = formatMinuteOfDay(slot.startMinute);
    }
    if (slot.periodIndex === course.endPeriod) {
      endText = formatMinuteOfDay(slot.endMinute);
    }
  }
  if (startText.length === 0 || endText.length === 0) {
    return '';
  }
  return `${startText} - ${endText}`;
}
