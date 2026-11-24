import { CourseInfo, createEmptyCourse } from './CourseInfo';
import { AppConstants, PeriodSlot } from '../common/AppConstants';

/**
 * 正方教务（jwglxt）课表解析。
 *
 * 数据来源：
 * - POST /kbcx/xskbcx_cxXsgrkb.html  返回 {"kbList":[...],"sjkList":[...],"xsxx":{...}}
 * - POST /kbcx/xskbcx_cxRjc.html     返回 [{"jcmc":"1","qssj":"08:20","jssj":"09:00"},...]
 *
 * 各校的字段名存在细微差异（例如教师字段有 xm / jsxm 两种、周次有 zcd / qsjsz），
 * 因此这里全部按可选字段处理，取值时做多别名兜底，解析不到就跳过该条而不是整体失败。
 */

/** kbList 元素（宽松定义，缺字段时按空处理） */
export interface ZfCourseRaw {
  kcmc?: string;
  xm?: string;
  jsxm?: string;
  cdmc?: string;
  xqj?: string;
  xqjmc?: string;
  jcs?: string;
  jc?: string;
  zcd?: string;
  qsjsz?: string;
}

/** cxRjc 元素 */
export interface ZfPeriodRaw {
  jcmc?: string;
  qssj?: string;
  jssj?: string;
  rsdmc?: string;
}

/** 课表接口外层结构 */
interface ZfKbWrapper {
  kbList?: ZfCourseRaw[];
  sjkList?: ZfCourseRaw[];
}

const WEEK_DAY_NAMES: string[] = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
const MAX_WEEK: number = 30;

function safeText(value: string | undefined): string {
  if (value === undefined || value === null) {
    return '';
  }
  return value.trim();
}

/** 去掉中文括号与单双周标记，便于按数字解析 */
function stripDecorations(text: string): string {
  return text
    .replace('(', '')
    .replace(')', '')
    .replace('（', '')
    .replace('）', '')
    .replace('单周', '')
    .replace('双周', '')
    .replace('单', '')
    .replace('双', '')
    .replace('周', '')
    .trim();
}

/** 解析星期：优先 xqj 数字，退化到 xqjmc 中文 */
function parseDayOfWeek(raw: ZfCourseRaw): number {
  const digitText: string = safeText(raw.xqj);
  if (digitText.length > 0) {
    const parsed: number = Number.parseInt(digitText, 10);
    if (!Number.isNaN(parsed) && parsed >= 1 && parsed <= 7) {
      return parsed;
    }
  }
  const nameText: string = safeText(raw.xqjmc);
  for (let index: number = 0; index < WEEK_DAY_NAMES.length; index++) {
    if (nameText === WEEK_DAY_NAMES[index]) {
      return index + 1;
    }
  }
  return 0;
}

/** 解析节次区间："1-2" / "1-2节" / "3" → [起, 止] */
function parsePeriodRange(raw: ZfCourseRaw): number[] {
  const jcsText: string = safeText(raw.jcs);
  const source: string = jcsText.length > 0 ? jcsText : safeText(raw.jc);
  const cleaned: string = source.replace('节', '').trim();
  if (cleaned.length === 0) {
    return [];
  }
  if (cleaned.indexOf('-') >= 0) {
    const pair: string[] = cleaned.split('-');
    const startValue: number = Number.parseInt(pair[0], 10);
    const endValue: number = Number.parseInt(pair[1], 10);
    if (!Number.isNaN(startValue) && !Number.isNaN(endValue) && endValue >= startValue) {
      return [startValue, endValue];
    }
    return [];
  }
  const single: number = Number.parseInt(cleaned, 10);
  if (Number.isNaN(single)) {
    return [];
  }
  return [single, single];
}

/** 解析周次："1-16" / "1-5,7-18" → 展开后的周次数组 */
function parseWeeks(detail: string): number[] {
  const cleaned: string = stripDecorations(detail);
  if (cleaned.length === 0) {
    return [];
  }
  const result: number[] = [];
  const segments: string[] = cleaned.split(',');
  for (let index: number = 0; index < segments.length; index++) {
    const segment: string = segments[index].trim();
    if (segment.length === 0) {
      continue;
    }
    if (segment.indexOf('-') >= 0) {
      const pair: string[] = segment.split('-');
      const startValue: number = Number.parseInt(pair[0], 10);
      const endValue: number = Number.parseInt(pair[1], 10);
      if (!Number.isNaN(startValue) && !Number.isNaN(endValue)) {
        for (let week: number = startValue; week <= endValue && week <= MAX_WEEK; week++) {
          result.push(week);
        }
      }
    } else {
      const single: number = Number.parseInt(segment, 10);
      if (!Number.isNaN(single) && single <= MAX_WEEK) {
        result.push(single);
      }
    }
  }
  result.sort((left: number, right: number): number => left - right);
  const unique: number[] = [];
  for (let index: number = 0; index < result.length; index++) {
    if (unique.length === 0 || unique[unique.length - 1] !== result[index]) {
      unique.push(result[index]);
    }
  }
  return unique;
}

/** 同一门课用同一个颜色：按课程名做简单散列 */
function pickColor(courseName: string): string {
  const palette: string[] = AppConstants.COURSE_COLORS;
  let hash: number = 0;
  for (let index: number = 0; index < courseName.length; index++) {
    hash += courseName.charCodeAt(index);
  }
  const slot: number = hash % palette.length;
  return palette[slot];
}

/**
 * 解析课表 JSON，返回可直接入库的课程列表。
 * 解析不到有效课程时返回 undefined，由调用方提示用户检查登录状态。
 */
export function parseZfSchedule(jsonText: string): CourseInfo[] | undefined {
  if (jsonText.length === 0) {
    return undefined;
  }
  let wrapper: ZfKbWrapper | undefined = undefined;
  try {
    wrapper = JSON.parse(jsonText) as ZfKbWrapper;
  } catch (error) {
    return undefined;
  }
  if (wrapper === undefined || wrapper === null || wrapper.kbList === undefined) {
    return undefined;
  }
  const rawList: ZfCourseRaw[] = wrapper.kbList;
  const result: CourseInfo[] = [];
  for (let index: number = 0; index < rawList.length; index++) {
    const raw: ZfCourseRaw = rawList[index];
    const courseName: string = safeText(raw.kcmc);
    if (courseName.length === 0) {
      continue;
    }
    const dayOfWeek: number = parseDayOfWeek(raw);
    if (dayOfWeek === 0) {
      continue;
    }
    const periodRange: number[] = parsePeriodRange(raw);
    if (periodRange.length < 2) {
      continue;
    }
    const zcdText: string = safeText(raw.zcd);
    const weeks: number[] = parseWeeks(zcdText.length > 0 ? zcdText : safeText(raw.qsjsz));

    const course: CourseInfo = createEmptyCourse(pickColor(courseName));
    course.courseId = `zf_${index}_${dayOfWeek}_${periodRange[0]}`;
    course.courseName = courseName;
    const teacher: string = safeText(raw.xm);
    course.teacherName = teacher.length > 0 ? teacher : safeText(raw.jsxm);
    course.locationName = safeText(raw.cdmc);
    course.dayOfWeek = dayOfWeek;
    course.startPeriod = periodRange[0];
    course.endPeriod = periodRange[1];
    if (weeks.length > 0) {
      course.startWeek = weeks[0];
      course.endWeek = weeks[weeks.length - 1];
      course.weekSetText = weeks.join(',');
    }
    result.push(course);
  }
  return result.length > 0 ? result : undefined;
}

/** "08:20" → 500 */
function toMinuteOfDay(text: string): number {
  const parts: string[] = text.trim().split(':');
  if (parts.length < 2) {
    return -1;
  }
  const hour: number = Number.parseInt(parts[0], 10);
  const minute: number = Number.parseInt(parts[1], 10);
  if (Number.isNaN(hour) || Number.isNaN(minute)) {
    return -1;
  }
  return hour * 60 + minute;
}

/**
 * 解析节次时间表，返回作息槽位。
 * 目前仅解析不落库——接入渲染前先用默认作息，避免影响既有课表布局。
 */
export function parseZfPeriods(jsonText: string): PeriodSlot[] | undefined {
  if (jsonText.length === 0) {
    return undefined;
  }
  let rawList: ZfPeriodRaw[] | undefined = undefined;
  try {
    rawList = JSON.parse(jsonText) as ZfPeriodRaw[];
  } catch (error) {
    return undefined;
  }
  if (rawList === undefined || rawList === null || rawList.length === 0) {
    return undefined;
  }
  const result: PeriodSlot[] = [];
  for (let index: number = 0; index < rawList.length; index++) {
    const raw: ZfPeriodRaw = rawList[index];
    const periodIndex: number = Number.parseInt(safeText(raw.jcmc), 10);
    const startMinute: number = toMinuteOfDay(safeText(raw.qssj));
    const endMinute: number = toMinuteOfDay(safeText(raw.jssj));
    if (Number.isNaN(periodIndex) || startMinute < 0 || endMinute < 0) {
      continue;
    }
    result.push({
      periodIndex: periodIndex,
      startMinute: startMinute,
      endMinute: endMinute
    });
  }
  return result.length > 0 ? result : undefined;
}

/** 诊断用：取课表 JSON 里第一条记录的字段名列表，字段名不符时用来定位 */
export function describeZfFields(jsonText: string): string {
  try {
    const wrapper: ZfKbWrapper = JSON.parse(jsonText) as ZfKbWrapper;
    if (wrapper.kbList === undefined || wrapper.kbList.length === 0) {
      return 'kbList 为空';
    }
    const first: ZfCourseRaw = wrapper.kbList[0];
    return Object.keys(first).join(',');
  } catch (error) {
    return '无法解析 JSON';
  }
}
