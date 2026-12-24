import { CourseInfo, CourseWeekType } from '../domain/CourseInfo';
import { CampusTaskItem, CampusTaskKind } from '../domain/CampusTaskItem';
import { GradeRecord } from '../domain/GradeRecord';
import { SemesterConfig } from '../domain/SemesterConfig';
import { parseWeekSetText } from '../domain/ScheduleRules';
import { formatGradeNumber, gradeTermLabel, parseNumericScore } from '../domain/GradeRules';
import { AppConstants } from './AppConstants';

/**
 * 统一备份编解码：
 * 一份 JSON 可同时包含课表(courses)、事项(tasks)、成绩(grades) 与学期配置
 * (semesterName / startDateMs / totalWeeks)。
 *
 * 导入时按「文件里实际包含的字段」自动识别并分别替换：
 * - 只有 grades → 只导入成绩，不影响课表/事项/配置；
 * - 只有 courses（可带 tasks/配置）→ 导入课表与配置（含 tasks 时一并导入），成绩保持不变；
 * - courses + grades 都有 → 全部导入；
 * - 缺省的字段对应本机数据保持不变；
 * - 兼容旧版鸿蒙课表备份（无 tasks / grades）与单独成绩 JSON。
 *
 * 相对旧版 BackupService 的修复：
 * 1) 节次上限从 10 改回 12（PERIODS_PER_DAY）；
 * 2) weekSetText 支持 "1-5,7-18" 区间写法并规范化为展开后的集合；
 * 3) 导出始终包含 tasks 与 grades（可能为空数组）；
 * 4) 导出成绩的缺失数值（内部 -1）转成 JSON null，便于跨设备迁移。
 */

export interface BackupPayload {
  schemaVersion: number;
  exportedAt: number;
  semesterName: string | null;
  startDateMs: number | null;
  totalWeeks: number | null;
  courses: CourseInfo[] | null;
  tasks: CampusTaskItem[] | null;
  grades: GradeRecord[] | null;
}

export const BACKUP_SCHEMA_VERSION: number = 1;
export const FULL_BACKUP_TYPE: string = 'full_backup';

interface GradeJsonItem {
  gradeId: string;
  courseName: string;
  courseCode: string;
  scoreText: string;
  numericScore: number | null;
  credit: number | null;
  gradePoint: number | null;
  courseNature: string;
  teachingClass: string;
  termLabel: string;
  xnm: string;
  xqm: string;
  makeupScoreText: string;
  makeupNumericScore: number | null;
  retakeScoreText: string;
  retakeNumericScore: number | null;
  importedAt: number;
}

interface BackupExport {
  schemaVersion: number;
  type: string;
  exportedAt: number;
  semesterName: string;
  startDateMs: number;
  totalWeeks: number;
  courses: CourseInfo[];
  tasks: CampusTaskItem[];
  grades: GradeJsonItem[];
}

interface RawCourse {
  courseId?: string | number | null;
  courseName?: string | number | null;
  teacherName?: string | number | null;
  locationName?: string | number | null;
  dayOfWeek?: number | string | null;
  startPeriod?: number | string | null;
  endPeriod?: number | string | null;
  startWeek?: number | string | null;
  endWeek?: number | string | null;
  weekSetText?: string | number | null;
  weekType?: number | string | null;
  colorHex?: string | number | null;
  remarkText?: string | number | null;
}

interface RawTask {
  taskId?: string | number | null;
  taskTitle?: string | number | null;
  taskKind?: number | string | null;
  relatedCourseId?: string | number | null;
  relatedCourseName?: string | number | null;
  dueAtMs?: number | string | null;
  isDone?: boolean | number | string | null;
  remarkText?: string | number | null;
}

interface RawGrade {
  gradeId?: string | number | null;
  courseName?: string | number | null;
  courseCode?: string | number | null;
  scoreText?: string | number | null;
  numericScore?: number | string | null;
  credit?: number | string | null;
  gradePoint?: number | string | null;
  courseNature?: string | number | null;
  teachingClass?: string | number | null;
  termLabel?: string | number | null;
  xnm?: string | number | null;
  xqm?: string | number | null;
  makeupScoreText?: string | number | null;
  makeupNumericScore?: number | string | null;
  retakeScoreText?: string | number | null;
  retakeNumericScore?: number | string | null;
  importedAt?: number | string | null;
}

interface RawBackup {
  schemaVersion?: number | string | null;
  exportedAt?: number | string | null;
  semesterName?: string | number | null;
  startDateMs?: number | string | null;
  totalWeeks?: number | string | null;
  courses?: RawCourse[] | null;
  tasks?: RawTask[] | null;
  grades?: RawGrade[] | null;
}

function toText(value: string | number | boolean | null | undefined): string {
  if (value === undefined || value === null) {
    return '';
  }
  if (typeof value === 'string') {
    return value.trim();
  }
  if (typeof value === 'number' || typeof value === 'boolean') {
    return `${value}`.trim();
  }
  return '';
}

function toNumber(value: string | number | boolean | null | undefined, fallback: number): number {
  if (value === undefined || value === null) {
    return fallback;
  }
  if (typeof value === 'number') {
    return Number.isFinite(value) ? value : fallback;
  }
  if (typeof value === 'string') {
    const text: string = value.trim();
    if (text.length === 0) {
      return fallback;
    }
    const parsed: number = Number(text);
    return Number.isFinite(parsed) ? parsed : fallback;
  }
  return fallback;
}

function toBool(value: boolean | number | string | null | undefined): boolean {
  if (value === true || value === 1) {
    return true;
  }
  if (value === 'true' || value === '1') {
    return true;
  }
  return false;
}

/** 内部 -1（无值）→ 备份 JSON 的 null */
function nullableNumber(value: number): number | null {
  return value >= 0 ? value : null;
}

function randomSuffix(): number {
  return Math.floor(Math.random() * 100000);
}

/** 组装备份 JSON 文本：课表 + 事项 + 成绩 + 学期配置 */
export function buildBackupJson(courses: CourseInfo[], tasks: CampusTaskItem[],
  grades: GradeRecord[], conf: SemesterConfig): string {
  const gradeItems: GradeJsonItem[] = [];
  for (let index: number = 0; index < grades.length; index++) {
    const item: GradeRecord = grades[index];
    const exported: GradeJsonItem = {
      gradeId: item.gradeId,
      courseName: item.courseName,
      courseCode: item.courseCode,
      scoreText: item.scoreText,
      numericScore: nullableNumber(item.numericScore),
      credit: nullableNumber(item.credit),
      gradePoint: nullableNumber(item.gradePoint),
      courseNature: item.courseNature,
      teachingClass: item.teachingClass,
      termLabel: item.termLabel,
      xnm: item.xnm,
      xqm: item.xqm,
      makeupScoreText: item.makeupScoreText,
      makeupNumericScore: nullableNumber(item.makeupNumericScore),
      retakeScoreText: item.retakeScoreText,
      retakeNumericScore: nullableNumber(item.retakeNumericScore),
      importedAt: item.importedAt
    };
    gradeItems.push(exported);
  }
  const payload: BackupExport = {
    schemaVersion: BACKUP_SCHEMA_VERSION,
    type: FULL_BACKUP_TYPE,
    exportedAt: Date.now(),
    semesterName: conf.semesterName,
    startDateMs: conf.startDateMs,
    totalWeeks: conf.totalWeeks,
    courses: courses,
    tasks: tasks,
    grades: gradeItems
  };
  return JSON.stringify(payload, null, 2);
}

function normalizeCourse(raw: RawCourse, fallbackColor: string, index: number): CourseInfo {
  const rawId: string = toText(raw.courseId);
  const courseId: string = rawId.length > 0 ? rawId : `imp_${Date.now()}_${index}_${randomSuffix()}`;
  const dayRaw: number = Math.floor(toNumber(raw.dayOfWeek, 1));
  const dayOfWeek: number = Math.min(7, Math.max(1, dayRaw));
  const startRaw: number = Math.floor(toNumber(raw.startPeriod, 1));
  const startPeriod: number = Math.min(AppConstants.PERIODS_PER_DAY, Math.max(1, startRaw));
  const endRaw: number = Math.floor(toNumber(raw.endPeriod, startPeriod));
  let endPeriod: number = Math.min(AppConstants.PERIODS_PER_DAY, Math.max(1, endRaw));
  if (endPeriod < startPeriod) {
    endPeriod = startPeriod;
  }
  let startWeek: number = Math.max(1, Math.floor(toNumber(raw.startWeek, 1)));
  let endWeek: number = Math.max(startWeek, Math.floor(toNumber(raw.endWeek, 16)));
  let weekSetText: string = toText(raw.weekSetText);
  if (weekSetText.length > 0) {
    const weeks: number[] = parseWeekSetText(weekSetText);
    if (weeks.length > 0) {
      startWeek = weeks[0];
      endWeek = weeks[weeks.length - 1];
      weekSetText = weeks.join(',');
    } else {
      weekSetText = '';
    }
  }
  const weekTypeRaw: number = toNumber(raw.weekType, CourseWeekType.EVERY_WEEK);
  const weekType: CourseWeekType = weekTypeRaw === CourseWeekType.ODD_WEEK
    ? CourseWeekType.ODD_WEEK
    : (weekTypeRaw === CourseWeekType.EVEN_WEEK ? CourseWeekType.EVEN_WEEK : CourseWeekType.EVERY_WEEK);
  const rawColor: string = toText(raw.colorHex);
  const rawName: string = toText(raw.courseName);
  const course: CourseInfo = {
    courseId: courseId,
    courseName: rawName.length > 0 ? rawName : '未命名课程',
    teacherName: toText(raw.teacherName),
    locationName: toText(raw.locationName),
    dayOfWeek: dayOfWeek,
    startPeriod: startPeriod,
    endPeriod: endPeriod,
    startWeek: startWeek,
    endWeek: endWeek,
    weekSetText: weekSetText,
    weekType: weekType,
    colorHex: rawColor.length > 0 ? rawColor : fallbackColor,
    remarkText: toText(raw.remarkText)
  };
  return course;
}

function normalizeTask(raw: RawTask, index: number): CampusTaskItem {
  const rawId: string = toText(raw.taskId);
  const taskId: string = rawId.length > 0 ? rawId : `task_imp_${Date.now()}_${index}_${randomSuffix()}`;
  const rawTitle: string = toText(raw.taskTitle);
  const kindRaw: number = toNumber(raw.taskKind, CampusTaskKind.HOMEWORK);
  const task: CampusTaskItem = {
    taskId: taskId,
    taskTitle: rawTitle.length > 0 ? rawTitle : '未命名事项',
    taskKind: kindRaw === CampusTaskKind.EXAM ? CampusTaskKind.EXAM : CampusTaskKind.HOMEWORK,
    relatedCourseId: toText(raw.relatedCourseId),
    relatedCourseName: toText(raw.relatedCourseName),
    dueAtMs: toNumber(raw.dueAtMs, Date.now()),
    isDone: toBool(raw.isDone),
    remarkText: toText(raw.remarkText)
  };
  return task;
}

function normalizeGrade(raw: RawGrade, index: number): GradeRecord | undefined {
  const courseName: string = toText(raw.courseName);
  if (courseName.length === 0) {
    return undefined;
  }
  const rawScoreText: string = toText(raw.scoreText);
  const givenNumeric: number = toNumber(raw.numericScore, -1);
  const parsedNumeric: number = parseNumericScore(rawScoreText);
  const numericScore: number = givenNumeric >= 0 ? givenNumeric : parsedNumeric;
  const scoreText: string = rawScoreText.length > 0
    ? rawScoreText
    : (numericScore >= 0 ? formatGradeNumber(numericScore) : '');
  const rawId: string = toText(raw.gradeId);
  const gradeId: string = rawId.length > 0 ? rawId : `grade_imp_${Date.now()}_${index}_${randomSuffix()}`;
  const xnm: string = toText(raw.xnm);
  const xqm: string = toText(raw.xqm);
  let termLabel: string = toText(raw.termLabel);
  if (termLabel.length === 0) {
    termLabel = gradeTermLabel(xnm, xqm);
  }
  const makeupText: string = toText(raw.makeupScoreText);
  const retakeText: string = toText(raw.retakeScoreText);
  const makeupGiven: number = toNumber(raw.makeupNumericScore, -1);
  const retakeGiven: number = toNumber(raw.retakeNumericScore, -1);
  const record: GradeRecord = {
    gradeId: gradeId,
    courseName: courseName,
    courseCode: toText(raw.courseCode),
    scoreText: scoreText,
    numericScore: numericScore,
    credit: toNumber(raw.credit, -1),
    gradePoint: toNumber(raw.gradePoint, -1),
    courseNature: toText(raw.courseNature),
    teachingClass: toText(raw.teachingClass),
    termLabel: termLabel,
    xnm: xnm,
    xqm: xqm,
    makeupScoreText: makeupText,
    makeupNumericScore: makeupGiven >= 0 ? makeupGiven : parseNumericScore(makeupText),
    retakeScoreText: retakeText,
    retakeNumericScore: retakeGiven >= 0 ? retakeGiven : parseNumericScore(retakeText),
    importedAt: toNumber(raw.importedAt, Date.now())
  };
  return record;
}

/**
 * 统一解析任意备份文本（完整备份 / 旧课表备份 / 仅成绩 JSON / 仅课表 JSON）。
 * 无法识别（非 JSON 或不含 courses/tasks/grades 任一数组）返回 undefined；
 * 字段越界会被夹紧而不是整包拒绝。
 */
export function parseBackupJson(text: string, fallbackColor: string): BackupPayload | undefined {
  let trimmed: string = text.trim();
  if (trimmed.length === 0) {
    return undefined;
  }
  if (trimmed.charCodeAt(0) === 0xFEFF) {
    trimmed = trimmed.substring(1).trim();
    if (trimmed.length === 0) {
      return undefined;
    }
  }
  let root: RawBackup;
  try {
    root = JSON.parse(trimmed) as RawBackup;
  } catch (error) {
    return undefined;
  }
  if (root === undefined || root === null) {
    return undefined;
  }

  let courses: CourseInfo[] | null = null;
  if (root.courses !== undefined && root.courses !== null) {
    if (!Array.isArray(root.courses)) {
      return undefined;
    }
    const rawCourses: RawCourse[] = root.courses;
    const list: CourseInfo[] = [];
    for (let index: number = 0; index < rawCourses.length; index++) {
      const item: RawCourse = rawCourses[index];
      if (item === undefined || item === null || typeof item !== 'object') {
        continue;
      }
      list.push(normalizeCourse(item, fallbackColor, index));
    }
    courses = list;
  }

  let tasks: CampusTaskItem[] | null = null;
  if (root.tasks !== undefined && root.tasks !== null) {
    if (!Array.isArray(root.tasks)) {
      return undefined;
    }
    const rawTasks: RawTask[] = root.tasks;
    const list: CampusTaskItem[] = [];
    for (let index: number = 0; index < rawTasks.length; index++) {
      const item: RawTask = rawTasks[index];
      if (item === undefined || item === null || typeof item !== 'object') {
        continue;
      }
      list.push(normalizeTask(item, index));
    }
    tasks = list;
  }

  let grades: GradeRecord[] | null = null;
  if (root.grades !== undefined && root.grades !== null) {
    if (!Array.isArray(root.grades)) {
      return undefined;
    }
    const rawGrades: RawGrade[] = root.grades;
    const list: GradeRecord[] = [];
    for (let index: number = 0; index < rawGrades.length; index++) {
      const item: RawGrade = rawGrades[index];
      if (item === undefined || item === null || typeof item !== 'object') {
        continue;
      }
      const normalized: GradeRecord | undefined = normalizeGrade(item, index);
      if (normalized !== undefined) {
        list.push(normalized);
      }
    }
    grades = list;
  }

  if (courses === null && tasks === null && grades === null) {
    return undefined;
  }

  let semesterName: string | null = null;
  if (root.semesterName !== undefined && root.semesterName !== null) {
    const nameValue: string = toText(root.semesterName);
    if (nameValue.length > 0) {
      semesterName = nameValue;
    }
  }
  let startDateMs: number | null = null;
  if (root.startDateMs !== undefined && root.startDateMs !== null) {
    const startValue: number = toNumber(root.startDateMs, 0);
    if (startValue > 0) {
      startDateMs = startValue;
    }
  }
  let totalWeeks: number | null = null;
  if (root.totalWeeks !== undefined && root.totalWeeks !== null) {
    const weeksValue: number = Math.floor(toNumber(root.totalWeeks, 0));
    if (weeksValue > 0) {
      totalWeeks = weeksValue > 30 ? 30 : weeksValue;
    }
  }

  const payload: BackupPayload = {
    schemaVersion: Math.floor(toNumber(root.schemaVersion, BACKUP_SCHEMA_VERSION)),
    exportedAt: toNumber(root.exportedAt, Date.now()),
    semesterName: semesterName,
    startDateMs: startDateMs,
    totalWeeks: totalWeeks,
    courses: courses,
    tasks: tasks,
    grades: grades
  };
  return payload;
}
