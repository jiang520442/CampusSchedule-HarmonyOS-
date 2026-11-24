/**
 * 课程实体（对应 RDB 表 course）。
 * 成员名一律带业务前缀，避免与链式属性名（value/width/height 等）冲突导致的 10505001。
 */

/** 单双周类型 */
export enum CourseWeekType {
  /** 每周都上 */
  EVERY_WEEK = 0,
  /** 仅单周 */
  ODD_WEEK = 1,
  /** 仅双周 */
  EVEN_WEEK = 2
}

export interface CourseInfo {
  /** 业务唯一 ID，新建时为空串 */
  courseId: string;
  /** 课程名称 */
  courseName: string;
  /** 任课教师 */
  teacherName: string;
  /** 上课地点 */
  locationName: string;
  /** 星期，1-7 */
  dayOfWeek: number;
  /** 起始节次 */
  startPeriod: number;
  /** 结束节次 */
  endPeriod: number;
  /** 起始教学周 */
  startWeek: number;
  /** 结束教学周 */
  endWeek: number;
  /**
   * 离散周次集合，逗号分隔，如 "1,2,3,4,5,7,8,9"。
   * 非空时优先于 startWeek/endWeek 判定（真实课表常见「1-5周,7-18周」这种不连续区间）。
   * 空串表示按 startWeek~endWeek 连续周处理。
   */
  weekSetText: string;
  /** 单双周 */
  weekType: CourseWeekType;
  /** 显示色值 #RRGGBB */
  colorHex: string;
  /** 备注 */
  remarkText: string;
}

/** 生成一门空白课程，供表单页作为初始值 */
export function createEmptyCourse(defaultColor: string): CourseInfo {
  const empty: CourseInfo = {
    courseId: '',
    courseName: '',
    teacherName: '',
    locationName: '',
    dayOfWeek: 1,
    startPeriod: 1,
    endPeriod: 2,
    startWeek: 1,
    endWeek: 16,
    weekSetText: '',
    weekType: CourseWeekType.EVERY_WEEK,
    colorHex: defaultColor,
    remarkText: ''
  };
  return empty;
}

/** 深拷贝，避免表单编辑直接改动列表中的对象 */
export function cloneCourse(source: CourseInfo): CourseInfo {
  const copied: CourseInfo = {
    courseId: source.courseId,
    courseName: source.courseName,
    teacherName: source.teacherName,
    locationName: source.locationName,
    dayOfWeek: source.dayOfWeek,
    startPeriod: source.startPeriod,
    endPeriod: source.endPeriod,
    startWeek: source.startWeek,
    endWeek: source.endWeek,
    weekSetText: source.weekSetText,
    weekType: source.weekType,
    colorHex: source.colorHex,
    remarkText: source.remarkText
  };
  return copied;
}
