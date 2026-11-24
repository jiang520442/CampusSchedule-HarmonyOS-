import { common } from '@kit.AbilityKit';
import { relationalStore, ValuesBucket } from '@kit.ArkData';
import { CourseInfo, CourseWeekType } from '../domain/CourseInfo';
import { CourseRepository } from './CourseRepository';
import { AppConstants } from '../common/AppConstants';
import { AppLogger } from '../common/AppLogger';

const SQL_CREATE_COURSE: string = `CREATE TABLE IF NOT EXISTS ${AppConstants.TABLE_COURSE} (
  course_id TEXT PRIMARY KEY,
  course_name TEXT NOT NULL,
  teacher_name TEXT NOT NULL DEFAULT '',
  location_name TEXT NOT NULL DEFAULT '',
  day_of_week INTEGER NOT NULL DEFAULT 1,
  start_period INTEGER NOT NULL DEFAULT 1,
  end_period INTEGER NOT NULL DEFAULT 1,
  start_week INTEGER NOT NULL DEFAULT 1,
  end_week INTEGER NOT NULL DEFAULT 16,
  week_set TEXT NOT NULL DEFAULT '',
  week_type INTEGER NOT NULL DEFAULT 0,
  color_hex TEXT NOT NULL DEFAULT '#4E8DF5',
  remark_text TEXT NOT NULL DEFAULT ''
)`;

/**
 * 基于 RelationalStore 的课程仓储实现。
 * 批量写入一律走事务，避免导入中断导致半写入。
 */
export class RdbCourseRepository implements CourseRepository {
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
    await opened.execute(SQL_CREATE_COURSE);
    // 轻量迁移：老版本库没有 week_set 列，补上；已存在时 ALTER 会报错，忽略即可。
    try {
      await opened.execute(`ALTER TABLE ${AppConstants.TABLE_COURSE} ADD COLUMN week_set TEXT NOT NULL DEFAULT ''`);
      AppLogger.info('已为 course 表补充 week_set 列');
    } catch (error) {
      AppLogger.debug('week_set 列已存在，跳过迁移');
    }
    this.store = opened;
    AppLogger.info('RdbCourseRepository ready');
  }

  private requireStore(): relationalStore.RdbStore {
    const current: relationalStore.RdbStore | undefined = this.store;
    if (current === undefined) {
      throw new Error('课程存储尚未初始化');
    }
    return current;
  }

  async listAll(): Promise<CourseInfo[]> {
    const store: relationalStore.RdbStore = this.requireStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_COURSE);
    predicates.orderByAsc('day_of_week');
    predicates.orderByAsc('start_period');
    const resultSet: relationalStore.ResultSet = await store.query(predicates, [
      'course_id', 'course_name', 'teacher_name', 'location_name',
      'day_of_week', 'start_period', 'end_period', 'start_week', 'end_week',
      'week_set', 'week_type', 'color_hex', 'remark_text'
    ]);
    const list: CourseInfo[] = [];
    try {
      while (resultSet.goToNextRow()) {
        list.push(this.readRow(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return list;
  }

  async insert(course: CourseInfo): Promise<string> {
    const store: relationalStore.RdbStore = this.requireStore();
    const courseId: string = course.courseId.length > 0 ? course.courseId : this.newId();
    const bucket: ValuesBucket = this.toBucket(course, courseId);
    await store.insert(AppConstants.TABLE_COURSE, bucket);
    return courseId;
  }

  async update(course: CourseInfo): Promise<void> {
    const store: relationalStore.RdbStore = this.requireStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_COURSE);
    predicates.equalTo('course_id', course.courseId);
    const bucket: ValuesBucket = this.toBucket(course, course.courseId);
    await store.update(bucket, predicates);
  }

  async remove(courseId: string): Promise<void> {
    const store: relationalStore.RdbStore = this.requireStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_COURSE);
    predicates.equalTo('course_id', courseId);
    await store.delete(predicates);
  }

  async clearAll(): Promise<void> {
    const store: relationalStore.RdbStore = this.requireStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_COURSE);
    await store.delete(predicates);
  }

  async replaceAll(courses: CourseInfo[]): Promise<void> {
    const store: relationalStore.RdbStore = this.requireStore();
    const transaction: relationalStore.Transaction = await store.createTransaction();
    try {
      const clearPredicates: relationalStore.RdbPredicates =
        new relationalStore.RdbPredicates(AppConstants.TABLE_COURSE);
      await transaction.delete(clearPredicates);
      for (let index: number = 0; index < courses.length; index++) {
        const item: CourseInfo = courses[index];
        const courseId: string = item.courseId.length > 0 ? item.courseId : this.newId();
        await transaction.insert(AppConstants.TABLE_COURSE, this.toBucket(item, courseId));
      }
      await transaction.commit();
    } catch (error) {
      await transaction.rollback();
      AppLogger.error(`replaceAll 失败已回滚: ${JSON.stringify(error)}`);
      throw error as Error;
    }
  }

  private newId(): string {
    return `c_${Date.now()}_${Math.floor(Math.random() * 100000)}`;
  }

  private toBucket(course: CourseInfo, courseId: string): ValuesBucket {
    const bucket: ValuesBucket = {
      'course_id': courseId,
      'course_name': course.courseName,
      'teacher_name': course.teacherName,
      'location_name': course.locationName,
      'day_of_week': course.dayOfWeek,
      'start_period': course.startPeriod,
      'end_period': course.endPeriod,
      'start_week': course.startWeek,
      'end_week': course.endWeek,
      'week_set': course.weekSetText,
      'week_type': course.weekType as number,
      'color_hex': course.colorHex,
      'remark_text': course.remarkText
    };
    return bucket;
  }

  private readRow(resultSet: relationalStore.ResultSet): CourseInfo {
    const weekTypeValue: number = resultSet.getLong(resultSet.getColumnIndex('week_type'));
    const course: CourseInfo = {
      courseId: resultSet.getString(resultSet.getColumnIndex('course_id')),
      courseName: resultSet.getString(resultSet.getColumnIndex('course_name')),
      teacherName: resultSet.getString(resultSet.getColumnIndex('teacher_name')),
      locationName: resultSet.getString(resultSet.getColumnIndex('location_name')),
      dayOfWeek: resultSet.getLong(resultSet.getColumnIndex('day_of_week')),
      startPeriod: resultSet.getLong(resultSet.getColumnIndex('start_period')),
      endPeriod: resultSet.getLong(resultSet.getColumnIndex('end_period')),
      startWeek: resultSet.getLong(resultSet.getColumnIndex('start_week')),
      endWeek: resultSet.getLong(resultSet.getColumnIndex('end_week')),
      weekSetText: resultSet.getString(resultSet.getColumnIndex('week_set')),
      weekType: weekTypeValue === CourseWeekType.ODD_WEEK
        ? CourseWeekType.ODD_WEEK
        : (weekTypeValue === CourseWeekType.EVEN_WEEK ? CourseWeekType.EVEN_WEEK : CourseWeekType.EVERY_WEEK),
      colorHex: resultSet.getString(resultSet.getColumnIndex('color_hex')),
      remarkText: resultSet.getString(resultSet.getColumnIndex('remark_text'))
    };
    return course;
  }
}
