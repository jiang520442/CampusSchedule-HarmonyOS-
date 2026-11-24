import { CourseInfo, CourseWeekType } from '../domain/CourseInfo';
import { SemesterConfig } from '../domain/SemesterConfig';

/**
 * 课表备份结构。
 * 端侧没有原生 Excel 解析能力，因此导入导出统一走 JSON（无损、可校验），
 * 不承诺 xlsx 支持，避免向上架材料里写无法实现的能力。
 */
export interface BackupPayload {
  schemaVersion: number;
  exportedAt: number;
  semesterName: string;
  startDateMs: number;
  totalWeeks: number;
  courses: CourseInfo[];
}

export const BACKUP_SCHEMA_VERSION: number = 1;

/** 组装备份 JSON 文本 */
export function buildBackupJson(courses: CourseInfo[], conf: SemesterConfig): string {
  const payload: BackupPayload = {
    schemaVersion: BACKUP_SCHEMA_VERSION,
    exportedAt: Date.now(),
    semesterName: conf.semesterName,
    startDateMs: conf.startDateMs,
    totalWeeks: conf.totalWeeks,
    courses: courses
  };
  return JSON.stringify(payload, null, 2);
}

function safeNumber(value: number, fallback: number): number {
  return Number.isFinite(value) ? value : fallback;
}

function normalizeCourse(raw: CourseInfo, fallbackColor: string): CourseInfo {
  const weekTypeRaw: number = raw.weekType as number;
  const normalized: CourseInfo = {
    courseId: raw.courseId.length > 0 ? raw.courseId : `imp_${Date.now()}_${Math.floor(Math.random() * 100000)}`,
    courseName: raw.courseName.length > 0 ? raw.courseName : '未命名课程',
    teacherName: raw.teacherName ?? '',
    locationName: raw.locationName ?? '',
    dayOfWeek: Math.min(7, Math.max(1, safeNumber(raw.dayOfWeek, 1))),
    startPeriod: Math.min(10, Math.max(1, safeNumber(raw.startPeriod, 1))),
    endPeriod: Math.min(10, Math.max(1, safeNumber(raw.endPeriod, 1))),
    startWeek: Math.max(1, safeNumber(raw.startWeek, 1)),
    endWeek: Math.max(1, safeNumber(raw.endWeek, 16)),
    weekSetText: raw.weekSetText !== undefined && raw.weekSetText !== null ? raw.weekSetText : '',
    weekType: weekTypeRaw === CourseWeekType.ODD_WEEK
      ? CourseWeekType.ODD_WEEK
      : (weekTypeRaw === CourseWeekType.EVEN_WEEK ? CourseWeekType.EVEN_WEEK : CourseWeekType.EVERY_WEEK),
    colorHex: raw.colorHex !== undefined && raw.colorHex.length > 0 ? raw.colorHex : fallbackColor,
    remarkText: raw.remarkText ?? ''
  };
  return normalized;
}

/**
 * 解析备份文本。
 * 返回 undefined 表示格式不合法；返回空数组表示格式合法但没有课程。
 * 单条课程字段越界会被夹紧，而不是整包拒绝——导入前仍有确认步骤。
 */
export function parseBackupJson(text: string, fallbackColor: string): BackupPayload | undefined {
  const trimmed: string = text.trim();
  if (trimmed.length === 0) {
    return undefined;
  }
  let payload: BackupPayload;
  try {
    payload = JSON.parse(trimmed) as BackupPayload;
  } catch (error) {
    return undefined;
  }
  if (payload === undefined || payload === null) {
    return undefined;
  }
  const rawCourses: CourseInfo[] = payload.courses;
  if (rawCourses === undefined || rawCourses === null) {
    return undefined;
  }
  const normalizedCourses: CourseInfo[] = [];
  for (let index: number = 0; index < rawCourses.length; index++) {
    const item: CourseInfo = rawCourses[index];
    if (item === undefined || item === null) {
      continue;
    }
    normalizedCourses.push(normalizeCourse(item, fallbackColor));
  }
  const normalized: BackupPayload = {
    schemaVersion: safeNumber(payload.schemaVersion, BACKUP_SCHEMA_VERSION),
    exportedAt: safeNumber(payload.exportedAt, Date.now()),
    semesterName: payload.semesterName !== undefined ? payload.semesterName : '导入学期',
    startDateMs: safeNumber(payload.startDateMs, Date.now()),
    totalWeeks: Math.max(1, safeNumber(payload.totalWeeks, 20)),
    courses: normalizedCourses
  };
  return normalized;
}
