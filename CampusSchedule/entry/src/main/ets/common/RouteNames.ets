/**
 * 路由名称与路由参数约定。
 * 规则要求：pushPath 的 param 必须先声明 interface 再传变量，禁止内联字面量（10605038）。
 */

export class RouteNames {
  static readonly COURSE_DETAIL: string = 'CourseDetail';
  static readonly COURSE_EDIT: string = 'CourseEdit';
  static readonly TASK_CENTER: string = 'TaskCenter';
  static readonly TASK_EDIT: string = 'TaskEdit';
  static readonly SETTINGS: string = 'Settings';
  static readonly DATA_TRANSFER: string = 'DataTransfer';
  static readonly ZF_IMPORT: string = 'ZfImport';
  static readonly GRADES: string = 'Grades';
  static readonly ABOUT: string = 'About';
}

/** 课程详情页入参 */
export interface CourseDetailParam {
  courseId: string;
}

/** 课程编辑页入参；courseId 为空串表示新增 */
export interface CourseEditParam {
  courseId: string;
}

/** 事项中心入参；tabIndex 0=作业 1=考试 */
export interface TaskCenterParam {
  tabIndex: number;
}

/** 事项编辑页入参；taskId 为空串表示新增 */
export interface TaskEditParam {
  taskId: string;
}

/** 设置页无入参，统一用空对象避免分支过多 */
export interface EmptyRouteParam {
  from: string;
}
