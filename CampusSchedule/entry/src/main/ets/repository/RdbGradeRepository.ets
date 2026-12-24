import { common } from '@kit.AbilityKit';
import { relationalStore, ValuesBucket } from '@kit.ArkData';
import { GradeRecord } from '../domain/GradeRecord';
import { GradeRepository } from './GradeRepository';
import { AppConstants } from '../common/AppConstants';
import { AppLogger } from '../common/AppLogger';

const SQL_CREATE_GRADE: string = `CREATE TABLE IF NOT EXISTS ${AppConstants.TABLE_GRADE} (
  grade_id TEXT PRIMARY KEY,
  course_name TEXT NOT NULL DEFAULT '',
  course_code TEXT NOT NULL DEFAULT '',
  score_text TEXT NOT NULL DEFAULT '',
  numeric_score REAL NOT NULL DEFAULT -1,
  credit REAL NOT NULL DEFAULT -1,
  grade_point REAL NOT NULL DEFAULT -1,
  course_nature TEXT NOT NULL DEFAULT '',
  teaching_class TEXT NOT NULL DEFAULT '',
  term_label TEXT NOT NULL DEFAULT '',
  xnm TEXT NOT NULL DEFAULT '',
  xqm TEXT NOT NULL DEFAULT '',
  makeup_score_text TEXT NOT NULL DEFAULT '',
  makeup_numeric_score REAL NOT NULL DEFAULT -1,
  retake_score_text TEXT NOT NULL DEFAULT '',
  retake_numeric_score REAL NOT NULL DEFAULT -1,
  imported_at INTEGER NOT NULL DEFAULT 0
)`;

/**
 * 基于 RelationalStore 的成绩仓储实现。
 * 与课程/事项共用同一数据库文件 campus_schedule.db；数值字段用 -1 表示无值。
 */
export class RdbGradeRepository implements GradeRepository {
  private store: relationalStore.RdbStore | undefined = undefined;

  async init(context: common.UIAbilityContext): Promise<void> {
    if (this.store !== undefined) {
      return;
    }
    const config: relationalStore.StoreConfig = {
      name: AppConstants.DB_NAME,
      securityLevel: relationalStore.SecurityLevel.S1
    };
    const opened: relationalStore.RdbStore = await relationalStore.getRdbStore(context, config);
    await opened.execute(SQL_CREATE_GRADE);
    this.store = opened;
    AppLogger.info('RdbGradeRepository ready');
  }

  private requireStore(): relationalStore.RdbStore {
    const current: relationalStore.RdbStore | undefined = this.store;
    if (current === undefined) {
      throw new Error('成绩存储尚未初始化');
    }
    return current;
  }

  async listAll(): Promise<GradeRecord[]> {
    const store: relationalStore.RdbStore = this.requireStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_GRADE);
    predicates.orderByAsc('grade_id');
    const resultSet: relationalStore.ResultSet = await store.query(predicates, [
      'grade_id', 'course_name', 'course_code', 'score_text', 'numeric_score', 'credit',
      'grade_point', 'course_nature', 'teaching_class', 'term_label', 'xnm', 'xqm',
      'makeup_score_text', 'makeup_numeric_score', 'retake_score_text', 'retake_numeric_score',
      'imported_at'
    ]);
    const list: GradeRecord[] = [];
    try {
      while (resultSet.goToNextRow()) {
        list.push(this.readRow(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return list;
  }

  async replaceAll(grades: GradeRecord[]): Promise<void> {
    const store: relationalStore.RdbStore = this.requireStore();
    const transaction: relationalStore.Transaction = await store.createTransaction();
    try {
      const clearPredicates: relationalStore.RdbPredicates =
        new relationalStore.RdbPredicates(AppConstants.TABLE_GRADE);
      await transaction.delete(clearPredicates);
      for (let index: number = 0; index < grades.length; index++) {
        const item: GradeRecord = grades[index];
        const gradeId: string = item.gradeId.length > 0 ? item.gradeId : this.newId();
        await transaction.insert(AppConstants.TABLE_GRADE, this.toBucket(item, gradeId));
      }
      await transaction.commit();
    } catch (error) {
      await transaction.rollback();
      AppLogger.error(`成绩 replaceAll 失败已回滚: ${JSON.stringify(error)}`);
      throw error as Error;
    }
  }

  async clearAll(): Promise<void> {
    const store: relationalStore.RdbStore = this.requireStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_GRADE);
    await store.delete(predicates);
  }

  private newId(): string {
    return `g_${Date.now()}_${Math.floor(Math.random() * 100000)}`;
  }

  private toBucket(item: GradeRecord, gradeId: string): ValuesBucket {
    const bucket: ValuesBucket = {
      'grade_id': gradeId,
      'course_name': item.courseName,
      'course_code': item.courseCode,
      'score_text': item.scoreText,
      'numeric_score': item.numericScore,
      'credit': item.credit,
      'grade_point': item.gradePoint,
      'course_nature': item.courseNature,
      'teaching_class': item.teachingClass,
      'term_label': item.termLabel,
      'xnm': item.xnm,
      'xqm': item.xqm,
      'makeup_score_text': item.makeupScoreText,
      'makeup_numeric_score': item.makeupNumericScore,
      'retake_score_text': item.retakeScoreText,
      'retake_numeric_score': item.retakeNumericScore,
      'imported_at': item.importedAt
    };
    return bucket;
  }

  private readRow(resultSet: relationalStore.ResultSet): GradeRecord {
    const record: GradeRecord = {
      gradeId: resultSet.getString(resultSet.getColumnIndex('grade_id')),
      courseName: resultSet.getString(resultSet.getColumnIndex('course_name')),
      courseCode: resultSet.getString(resultSet.getColumnIndex('course_code')),
      scoreText: resultSet.getString(resultSet.getColumnIndex('score_text')),
      numericScore: resultSet.getDouble(resultSet.getColumnIndex('numeric_score')),
      credit: resultSet.getDouble(resultSet.getColumnIndex('credit')),
      gradePoint: resultSet.getDouble(resultSet.getColumnIndex('grade_point')),
      courseNature: resultSet.getString(resultSet.getColumnIndex('course_nature')),
      teachingClass: resultSet.getString(resultSet.getColumnIndex('teaching_class')),
      termLabel: resultSet.getString(resultSet.getColumnIndex('term_label')),
      xnm: resultSet.getString(resultSet.getColumnIndex('xnm')),
      xqm: resultSet.getString(resultSet.getColumnIndex('xqm')),
      makeupScoreText: resultSet.getString(resultSet.getColumnIndex('makeup_score_text')),
      makeupNumericScore: resultSet.getDouble(resultSet.getColumnIndex('makeup_numeric_score')),
      retakeScoreText: resultSet.getString(resultSet.getColumnIndex('retake_score_text')),
      retakeNumericScore: resultSet.getDouble(resultSet.getColumnIndex('retake_numeric_score')),
      importedAt: resultSet.getLong(resultSet.getColumnIndex('imported_at'))
    };
    return record;
  }
}
