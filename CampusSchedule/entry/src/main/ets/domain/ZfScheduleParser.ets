import { CourseInfo, CourseWeekType, createEmptyCourse } from './CourseInfo';
import { AppConstants, PeriodSlot } from '../common/AppConstants';

/**
 * 正方教务（jwglxt）课表解析。
 *
 * 数据来源：
 * - POST /kbcx/xskbcx_cxXsgrkb.html  返回 {"kbList":[...],"sjkList":[...],"xsxx":{...}}
 * - POST /kbcx/xskbcx_cxRjc.html     返回 [{"jcmc":"1","qssj":"08:20","jssj":"09:00"},...]
 *
 * 各校字段名存在细微差异（教师 xm / jsxm、周次 zcd / zcds / oldzc / qsjsz），
 * 全部按可选字段处理、多别名兜底，解析不到就跳过该条而不是整体失败。
 * 周次解析支持 "1-16周"、"10-16周(双)"、"11-15周(单)"、"1-6周,8周"、
 * "第1-16周"、"1~16周" 等写法，单双周同时写入 weekSetText 与 weekType。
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
  zcds?: string;
  oldzc?: string | number;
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

/** 周次解析结果：精确周次列表 + 单双周类型（0 每周 / 1 单周 / 2 双周） */
interface ParsedZfWeeks {
  weeks: number[];
  weekType: number;
}

const WEEK_DAY_NAMES: string[] = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
const MAX_WEEK: number = 30;

function safeText(value: string | undefined): string {
  if (value === undefined || value === null) {
    return '';
  }
  return value.trim();
}

function safeRawText(value: string | number | undefined | null): string {
  if (value === undefined || value === null) {
    return '';
  }
  if (typeof value === 'number') {
    return `${value}`;
  }
  return value.trim();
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

/** 解析节次区间："1-2" / "1-2节" / "第3节" / "3" → [起, 止] */
function parsePeriodRange(raw: ZfCourseRaw): number[] {
  const jcsText: string = safeText(raw.jcs);
  const source: string = jcsText.length > 0 ? jcsText : safeText(raw.jc);
  const cleaned: string = source.split('节').join('').split('第').join('').trim();
  if (cleaned.length === 0) {
    return [];
  }
  if (cleaned.indexOf('-') >= 0) {
    const pair: string[] = cleaned.split('-');
    if (pair.length < 2) {
      return [];
    }
    const startValue: number = Number.parseInt(pair[0].trim(), 10);
    const endValue: number = Number.parseInt(pair[1].trim(), 10);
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

function keepByType(week: number, weekType: number): boolean {
  if (weekType === CourseWeekType.ODD_WEEK) {
    return week % 2 === 1;
  }
  if (weekType === CourseWeekType.EVEN_WEEK) {
    return week % 2 === 0;
  }
  return true;
}

function addUniqueWeek(weeks: number[], week: number): void {
  for (let index: number = 0; index < weeks.length; index++) {
    if (weeks[index] === week) {
      return;
    }
  }
  weeks.push(week);
}

function addSegmentWeeks(cleaned: string, segType: number, weeks: number[]): void {
  const dashIndex: number = cleaned.indexOf('-');
  if (dashIndex >= 0) {
    const startValue: number = Number.parseInt(cleaned.substring(0, dashIndex).trim(), 10);
    const endValue: number = Number.parseInt(cleaned.substring(dashIndex + 1).trim(), 10);
    if (Number.isNaN(startValue) || Number.isNaN(endValue) || endValue < startValue) {
      return;
    }
    const upper: number = endValue > MAX_WEEK ? MAX_WEEK : endValue;
    for (let week: number = startValue; week <= upper; week++) {
      if (week >= 1 && keepByType(week, segType)) {
        addUniqueWeek(weeks, week);
      }
    }
  } else {
    const single: number = Number.parseInt(cleaned, 10);
    if (!Number.isNaN(single) && single >= 1 && single <= MAX_WEEK && keepByType(single, segType)) {
      addUniqueWeek(weeks, single);
    }
  }
}

/**
 * 解析正方周次文案。
 * 关键点：单双周标记不能只从文本里删掉就完事，必须同时
 * 1) 按单/双过滤出精确周次（写入 weekSetText）；
 * 2) 把单双周类型写进 weekType，否则单周课/双周课会在所有周都显示并撞格。
 */
function parseWeekText(text: string): ParsedZfWeeks | undefined {
  if (text.trim().length === 0) {
    return undefined;
  }
  const normalized: string = text
    .split('，').join(',').split('、').join(',').split('；').join(',').split(';').join(',')
    .split('（').join('(').split('）').join(')');
  const weeks: number[] = [];
  // 0=未出现单双周标记；ODD/EVEN=带内容的段落标记一致；-1=混合或部分段落无标记
  let explicitType: number = 0;
  let standaloneType: number = CourseWeekType.EVERY_WEEK;
  const segments: string[] = normalized.split(',');
  for (let index: number = 0; index < segments.length; index++) {
    const seg: string = segments[index].trim();
    if (seg.length === 0) {
      continue;
    }
    const hasOdd: boolean = seg.indexOf('单') >= 0;
    const hasEven: boolean = seg.indexOf('双') >= 0;
    let segType: number = CourseWeekType.EVERY_WEEK;
    if (hasOdd && !hasEven) {
      segType = CourseWeekType.ODD_WEEK;
    } else if (hasEven && !hasOdd) {
      segType = CourseWeekType.EVEN_WEEK;
    }
    const cleaned: string = seg
      .split('第').join('').split('周').join('')
      .split('(').join('').split(')').join('')
      .split('单').join('').split('双').join('')
      .split('~').join('-').split('～').join('-')
      .split('—').join('-').split('－').join('-').split('至').join('-')
      .trim();
    if (cleaned.length === 0) {
      // 独立成段的“单周/双周”作用于整个表达式
      if (segType !== CourseWeekType.EVERY_WEEK) {
        standaloneType = segType;
      }
      continue;
    }
    if (segType === CourseWeekType.EVERY_WEEK) {
      explicitType = -1;
    } else if (explicitType === 0) {
      explicitType = segType;
    } else if (explicitType !== segType) {
      explicitType = -1;
    }
    addSegmentWeeks(cleaned, segType, weeks);
  }
  if (weeks.length === 0) {
    return undefined;
  }
  if (standaloneType !== CourseWeekType.EVERY_WEEK) {
    const kept: number[] = [];
    for (let index: number = 0; index < weeks.length; index++) {
      if (keepByType(weeks[index], standaloneType)) {
        kept.push(weeks[index]);
      }
    }
    if (kept.length === 0) {
      return undefined;
    }
    weeks.length = 0;
    for (let index: number = 0; index < kept.length; index++) {
      weeks.push(kept[index]);
    }
  }
  weeks.sort((left: number, right: number): number => left - right);
  let weekType: number = CourseWeekType.EVERY_WEEK;
  if (standaloneType !== CourseWeekType.EVERY_WEEK) {
    weekType = standaloneType;
  } else if (explicitType === CourseWeekType.ODD_WEEK || explicitType === CourseWeekType.EVEN_WEEK) {
    weekType = explicitType;
  }
  const parsed: ParsedZfWeeks = { weeks: weeks, weekType: weekType };
  return parsed;
}

/** 精确周次列表 zcds（如 "10,12,14,16"） */
function parsePlainWeekList(text: string): ParsedZfWeeks | undefined {
  if (text.trim().length === 0) {
    return undefined;
  }
  const weeks: number[] = [];
  const segments: string[] = text.split('，').join(',').split(',');
  for (let index: number = 0; index < segments.length; index++) {
    const part: string = segments[index].trim()
      .split('周').join('').split('(').join('').split(')').join('').trim();
    if (part.length === 0) {
      continue;
    }
    addSegmentWeeks(part, CourseWeekType.EVERY_WEEK, weeks);
  }
  if (weeks.length === 0) {
    return undefined;
  }
  weeks.sort((left: number, right: number): number => left - right);
  const parsed: ParsedZfWeeks = { weeks: weeks, weekType: CourseWeekType.EVERY_WEEK };
  return parsed;
}

/** 正方精确周次位掩码 oldzc：第 w 周 = 第 w-1 位（如 255→1-8 周，43520→10/12/14/16 周） */
function parseOldZcMask(text: string): ParsedZfWeeks | undefined {
  if (text.trim().length === 0) {
    return undefined;
  }
  const mask: number = Number(text.trim());
  if (!Number.isFinite(mask) || mask <= 0) {
    return undefined;
  }
  const weeks: number[] = [];
  for (let week: number = 1; week <= MAX_WEEK; week++) {
    const bit: number = Math.floor(mask / Math.pow(2, week - 1)) % 2;
    if (bit === 1) {
      weeks.push(week);
    }
  }
  if (weeks.length === 0) {
    return undefined;
  }
  let allOdd: boolean = true;
  let allEven: boolean = true;
  for (let index: number = 0; index < weeks.length; index++) {
    if (weeks[index] % 2 === 1) {
      allEven = false;
    } else {
      allOdd = false;
    }
  }
  let weekType: number = CourseWeekType.EVERY_WEEK;
  if (allOdd) {
    weekType = CourseWeekType.ODD_WEEK;
  } else if (allEven) {
    weekType = CourseWeekType.EVEN_WEEK;
  }
  const parsed: ParsedZfWeeks = { weeks: weeks, weekType: weekType };
  return parsed;
}

function parseZfWeeks(raw: ZfCourseRaw): ParsedZfWeeks | undefined {
  const byZcd: ParsedZfWeeks | undefined = parseWeekText(safeText(raw.zcd));
  if (byZcd !== undefined) {
    return byZcd;
  }
  const byZcds: ParsedZfWeeks | undefined = parsePlainWeekList(safeText(raw.zcds));
  if (byZcds !== undefined) {
    return byZcds;
  }
  const byMask: ParsedZfWeeks | undefined = parseOldZcMask(safeRawText(raw.oldzc));
  if (byMask !== undefined) {
    return byMask;
  }
  // qsjsz 仅作最后兜底（部分版本实践课字段）
  return parseWeekText(safeText(raw.qsjsz));
}

/** 同一门课用同一个颜色：按课程名做简单散列 */
function pickColor(courseName: string): string {
  const palette: string[] = AppConstants.COURSE_COLORS;
  let hash: number = 0;
  for (let index: number = 0; index < courseName.length; index++) {
    hash += courseName.charCodeAt(index);
  }
  return palette[hash % palette.length];
}

/**
 * 解析课表 JSON，返回可直接入库的课程列表。
 * 解析不到有效课程时返回 undefined，由调用方提示用户检查登录状态。
 */
export function parseZfSchedule(jsonText: string): CourseInfo[] | undefined {
  let cleaned: string = jsonText.trim();
  if (cleaned.length > 0 && cleaned.charCodeAt(0) === 0xFEFF) {
    cleaned = cleaned.substring(1).trim();
  }
  if (cleaned.length === 0) {
    return undefined;
  }
  let wrapper: ZfKbWrapper | undefined = undefined;
  try {
    wrapper = JSON.parse(cleaned) as ZfKbWrapper;
  } catch (error) {
    return undefined;
  }
  if (wrapper === undefined || wrapper === null || wrapper.kbList === undefined) {
    return undefined;
  }
  const rawList: ZfCourseRaw[] = wrapper.kbList;
  if (!Array.isArray(rawList)) {
    return undefined;
  }
  const result: CourseInfo[] = [];
  for (let index: number = 0; index < rawList.length; index++) {
    const raw: ZfCourseRaw = rawList[index];
    if (raw === undefined || raw === null) {
      continue;
    }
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
    const parsedWeeks: ParsedZfWeeks | undefined = parseZfWeeks(raw);

    const course: CourseInfo = createEmptyCourse(pickColor(courseName));
    course.courseId = `zf_${index}_${dayOfWeek}_${periodRange[0]}`;
    course.courseName = courseName;
    const teacher: string = safeText(raw.xm);
    course.teacherName = teacher.length > 0 ? teacher : safeText(raw.jsxm);
    course.locationName = safeText(raw.cdmc);
    course.dayOfWeek = dayOfWeek;
    course.startPeriod = periodRange[0];
    course.endPeriod = periodRange[1];
    if (parsedWeeks !== undefined && parsedWeeks.weeks.length > 0) {
      course.startWeek = parsedWeeks.weeks[0];
      course.endWeek = parsedWeeks.weeks[parsedWeeks.weeks.length - 1];
      course.weekSetText = parsedWeeks.weeks.join(',');
      course.weekType = parsedWeeks.weekType === CourseWeekType.ODD_WEEK
        ? CourseWeekType.ODD_WEEK
        : (parsedWeeks.weekType === CourseWeekType.EVEN_WEEK
          ? CourseWeekType.EVEN_WEEK : CourseWeekType.EVERY_WEEK);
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
