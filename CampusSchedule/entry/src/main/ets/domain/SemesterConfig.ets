/**
 * 学期与偏好配置（Persist 到 Preferences）。
 */

export interface SemesterConfig {
  /** 学期名称，如「2026-2027 秋季」 */
  semesterName: string;
  /** 开学第一天 00:00 的时间戳（毫秒） */
  startDateMs: number;
  /** 总教学周数 */
  totalWeeks: number;
  /** 是否启用课前提醒 */
  remindEnabled: boolean;
  /** 提前多少分钟提醒 */
  remindAheadMinutes: number;
  /** 课表是否显示周末 */
  showWeekend: boolean;
}

/** 以「本周一 00:00」作为默认开学日，保证新装应用立刻有合理周次 */
export function createDefaultSemester(nowMs: number, semesterName: string,
  totalWeeks: number, remindAhead: number): SemesterConfig {
  const monday: number = mondayStartOfWeek(nowMs);
  const config: SemesterConfig = {
    semesterName: semesterName,
    startDateMs: monday,
    totalWeeks: totalWeeks,
    remindEnabled: true,
    remindAheadMinutes: remindAhead,
    showWeekend: true
  };
  return config;
}

/** 求给定时间所在自然周的周一 00:00 */
export function mondayStartOfWeek(nowMs: number): number {
  const date: Date = new Date(nowMs);
  date.setHours(0, 0, 0, 0);
  // getDay(): 周日 0，周一 1 ... 周六 6
  const dayIndex: number = date.getDay();
  const offsetToMonday: number = dayIndex === 0 ? 6 : dayIndex - 1;
  const mondayMs: number = date.getTime() - offsetToMonday * 24 * 60 * 60 * 1000;
  return mondayMs;
}
