/**
 * 全局常量集中管理。
 * 命名约定：全部以业务前缀区分，避免与系统全局类型或链式属性名冲突。
 */

/** 单节课时间片（分钟偏移，从 00:00 起算） */
export interface PeriodSlot {
  /** 第几节（1 起） */
  periodIndex: number;
  /** 上课时刻，单位分钟 */
  startMinute: number;
  /** 下课时刻，单位分钟 */
  endMinute: number;
}

export class AppConstants {
  // ---------- 数据库 ----------
  static readonly DB_NAME: string = 'campus_schedule.db';
  static readonly DB_VERSION: number = 1;
  static readonly TABLE_COURSE: string = 'course';
  static readonly TABLE_TASK: string = 'campus_task';
  static readonly TABLE_GRADE: string = 'grade';

  // ---------- Preferences ----------
  static readonly PREF_NAME: string = 'campus_settings';
  static readonly KEY_SEMESTER_NAME: string = 'semesterName';
  static readonly KEY_START_DATE: string = 'semesterStartDate';
  static readonly KEY_TOTAL_WEEKS: string = 'totalWeeks';
  static readonly KEY_REMIND_ENABLED: string = 'remindEnabled';
  static readonly KEY_REMIND_AHEAD: string = 'remindAheadMinutes';
  static readonly KEY_SHOW_WEEKEND: string = 'showWeekend';
  static readonly KEY_SEEDED: string = 'seeded';
  static readonly KEY_REMINDER_MAP: string = 'reminderMap';
  /** 是否保留教务系统账号密码（勾选后不清 Cookie、允许自动填充） */
  static readonly KEY_REMEMBER_ACCOUNT: string = 'rememberZfAccount';

  // ---------- AppStorage 键（跨页面刷新信号） ----------
  static readonly AS_SCHEDULE_VERSION: string = 'scheduleVersion';

  // ---------- 默认学期 ----------
  static readonly DEFAULT_SEMESTER_NAME: string = '本学期';
  static readonly DEFAULT_TOTAL_WEEKS: number = 20;
  static readonly DEFAULT_REMIND_AHEAD: number = 15;
  static readonly MAX_TOTAL_WEEKS: number = 30;
  static readonly MIN_TOTAL_WEEKS: number = 1;

  // ---------- 课程表结构 ----------
  static readonly DAYS_PER_WEEK: number = 7;
  static readonly PERIODS_PER_DAY: number = 12;
  static readonly WEEKDAY_LABELS: string[] = ['一', '二', '三', '四', '五', '六', '日'];
  static readonly WEEKDAY_FULL_LABELS: string[] = [
    '周一', '周二', '周三', '周四', '周五', '周六', '周日'
  ];

  /** 课程色板（柔和、深色模式下仍可辨识） */
  static readonly COURSE_COLORS: string[] = [
    '#4E8DF5', '#5BC0A8', '#F2A65A', '#B07CE8',
    '#EB6E8A', '#3FA9F5', '#8FBF4D', '#E0864B'
  ];

  /**
   * 作息时间：对齐南宁学院 2026-2027 学年实际课表（每天 12 节）。
   * 说明：公共体育课 5-6 节会提前 10 分钟上课（14:20-15:40），此处按常规课表记录。
   */
  static readonly DEFAULT_PERIODS: PeriodSlot[] = [
    { periodIndex: 1, startMinute: 8 * 60 + 20, endMinute: 9 * 60 },
    { periodIndex: 2, startMinute: 9 * 60 + 10, endMinute: 9 * 60 + 50 },
    { periodIndex: 3, startMinute: 10 * 60 + 10, endMinute: 10 * 60 + 50 },
    { periodIndex: 4, startMinute: 11 * 60, endMinute: 11 * 60 + 40 },
    { periodIndex: 5, startMinute: 14 * 60 + 30, endMinute: 15 * 60 + 10 },
    { periodIndex: 6, startMinute: 15 * 60 + 20, endMinute: 16 * 60 },
    { periodIndex: 7, startMinute: 16 * 60 + 20, endMinute: 17 * 60 },
    { periodIndex: 8, startMinute: 17 * 60 + 10, endMinute: 17 * 60 + 50 },
    { periodIndex: 9, startMinute: 18 * 60 + 40, endMinute: 19 * 60 + 20 },
    { periodIndex: 10, startMinute: 19 * 60 + 25, endMinute: 20 * 60 + 5 },
    { periodIndex: 11, startMinute: 20 * 60 + 15, endMinute: 20 * 60 + 55 },
    { periodIndex: 12, startMinute: 21 * 60, endMinute: 21 * 60 + 40 }
  ];
}
