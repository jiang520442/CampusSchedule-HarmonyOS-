/**
 * 成绩实体（对应 RDB 表 grade）。
 * 字段与统一备份 JSON 保持同名同义；
 * 数值字段用 -1 表示「无值」（JSON 中为 null），导出备份时再转换为 null。
 */

/** 成绩等级分类键 */
export class GradeLevel {
  static readonly EXCELLENT: string = 'excellent';
  static readonly GOOD: string = 'good';
  static readonly FAIL: string = 'fail';
  static readonly UNKNOWN: string = 'unknown';
}

export interface GradeRecord {
  gradeId: string;
  courseName: string;
  courseCode: string;
  /** 教务原始成绩文本，如 "92"、"优秀" */
  scoreText: string;
  /** 百分制数值；-1 表示无（等级制课程） */
  numericScore: number;
  /** 学分；-1 表示无 */
  credit: number;
  /** 绩点；-1 表示无 */
  gradePoint: number;
  /** 课程性质，如 必修 / 选修 */
  courseNature: string;
  /** 教学班名称 */
  teachingClass: string;
  /** 学年学期展示文本，如 "2026-2027 第一学期" */
  termLabel: string;
  /** 正方学年（如 2026）与学期码（3/12/16），用于按学期分组 */
  xnm: string;
  xqm: string;
  /** 补考成绩（原始文本与百分制数值）；无补考为空 / -1 */
  makeupScoreText: string;
  makeupNumericScore: number;
  /** 重修成绩（原始文本与百分制数值）；无重修为空 / -1 */
  retakeScoreText: string;
  retakeNumericScore: number;
  importedAt: number;
}

/** 生成一门空白成绩记录（测试或表单占位用） */
export function createEmptyGrade(): GradeRecord {
  const empty: GradeRecord = {
    gradeId: '',
    courseName: '',
    courseCode: '',
    scoreText: '',
    numericScore: -1,
    credit: -1,
    gradePoint: -1,
    courseNature: '',
    teachingClass: '',
    termLabel: '',
    xnm: '',
    xqm: '',
    makeupScoreText: '',
    makeupNumericScore: -1,
    retakeScoreText: '',
    retakeNumericScore: -1,
    importedAt: 0
  };
  return empty;
}
