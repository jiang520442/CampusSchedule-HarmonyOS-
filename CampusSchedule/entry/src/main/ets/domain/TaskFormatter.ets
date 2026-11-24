import { CampusTaskKind, CampusTaskItem } from './CampusTaskItem';
import { dayGap, formatMonthDay } from './ScheduleRules';

/** 事项展示文本拼装 */

export function taskKindLabel(taskKind: CampusTaskKind): string {
  return taskKind === CampusTaskKind.EXAM ? '考试' : '作业';
}

function padTwo(raw: number): string {
  return raw < 10 ? `0${raw}` : `${raw}`;
}

/** 时间戳 → HH:mm */
export function formatClock(ms: number): string {
  const date: Date = new Date(ms);
  return `${padTwo(date.getHours())}:${padTwo(date.getMinutes())}`;
}

/** 时间戳 → MM-DD HH:mm */
export function formatDeadline(ms: number): string {
  return `${formatMonthDay(ms)} ${formatClock(ms)}`;
}

/**
 * 倒计时文案。
 * 已完成的优先显示完成态；未完成按自然日差给出「今天/明天/剩 N 天/已截止」。
 */
export function countdownLabel(item: CampusTaskItem, nowMs: number): string {
  if (item.isDone) {
    return '已完成';
  }
  const gap: number = dayGap(nowMs, item.dueAtMs);
  if (item.dueAtMs < nowMs) {
    return '已截止';
  }
  if (gap === 0) {
    return '今天截止';
  }
  if (gap === 1) {
    return '明天截止';
  }
  return `剩 ${gap} 天`;
}

/** 是否临近（3 天内未完成），用于强调色 */
export function isUrgent(item: CampusTaskItem, nowMs: number): boolean {
  if (item.isDone || item.dueAtMs < nowMs) {
    return false;
  }
  return dayGap(nowMs, item.dueAtMs) <= 3;
}
