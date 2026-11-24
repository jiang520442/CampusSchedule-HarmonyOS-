/**
 * 作业 / 考试事项实体（对应 RDB 表 campus_task）。
 */

/** 事项类型 */
export enum CampusTaskKind {
  HOMEWORK = 0,
  EXAM = 1
}

export interface CampusTaskItem {
  /** 业务唯一 ID，新建时为空串 */
  taskId: string;
  /** 事项标题 */
  taskTitle: string;
  /** 类型：作业 / 考试 */
  taskKind: CampusTaskKind;
  /** 关联课程 ID，空串表示不关联 */
  relatedCourseId: string;
  /** 关联课程名快照，便于列表直接展示而无需再查 */
  relatedCourseName: string;
  /** 截止时间戳（毫秒） */
  dueAtMs: number;
  /** 是否已完成 */
  isDone: boolean;
  /** 备注 */
  remarkText: string;
}

/** 生成空白事项 */
export function createEmptyTask(nowMs: number): CampusTaskItem {
  const empty: CampusTaskItem = {
    taskId: '',
    taskTitle: '',
    taskKind: CampusTaskKind.HOMEWORK,
    relatedCourseId: '',
    relatedCourseName: '',
    dueAtMs: nowMs + 24 * 60 * 60 * 1000,
    isDone: false,
    remarkText: ''
  };
  return empty;
}

export function cloneTask(source: CampusTaskItem): CampusTaskItem {
  const copied: CampusTaskItem = {
    taskId: source.taskId,
    taskTitle: source.taskTitle,
    taskKind: source.taskKind,
    relatedCourseId: source.relatedCourseId,
    relatedCourseName: source.relatedCourseName,
    dueAtMs: source.dueAtMs,
    isDone: source.isDone,
    remarkText: source.remarkText
  };
  return copied;
}
