import { common } from '@kit.AbilityKit';
import { relationalStore, ValuesBucket } from '@kit.ArkData';
import { CampusTaskItem, CampusTaskKind } from '../domain/CampusTaskItem';
import { TaskRepository } from './TaskRepository';
import { AppConstants } from '../common/AppConstants';
import { AppLogger } from '../common/AppLogger';

const SQL_CREATE_TASK: string = `CREATE TABLE IF NOT EXISTS ${AppConstants.TABLE_TASK} (
  task_id TEXT PRIMARY KEY,
  task_title TEXT NOT NULL,
  task_kind INTEGER NOT NULL DEFAULT 0,
  related_course_id TEXT NOT NULL DEFAULT '',
  related_course_name TEXT NOT NULL DEFAULT '',
  due_at_ms INTEGER NOT NULL DEFAULT 0,
  is_done INTEGER NOT NULL DEFAULT 0,
  remark_text TEXT NOT NULL DEFAULT ''
)`;

/**
 * 基于 RelationalStore 的事项仓储实现。
 * 复用与课程同一个数据库文件，共享 Store 实例。
 */
export class RdbTaskRepository implements TaskRepository {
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
    await opened.execute(SQL_CREATE_TASK);
    this.store = opened;
    AppLogger.info('RdbTaskRepository ready');
  }

  private requireStore(): relationalStore.RdbStore {
    const current: relationalStore.RdbStore | undefined = this.store;
    if (current === undefined) {
      throw new Error('事项存储尚未初始化');
    }
    return current;
  }

  async listAll(): Promise<CampusTaskItem[]> {
    const store: relationalStore.RdbStore = this.requireStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_TASK);
    predicates.orderByAsc('is_done');
    predicates.orderByAsc('due_at_ms');
    const resultSet: relationalStore.ResultSet = await store.query(predicates, [
      'task_id', 'task_title', 'task_kind', 'related_course_id',
      'related_course_name', 'due_at_ms', 'is_done', 'remark_text'
    ]);
    const list: CampusTaskItem[] = [];
    try {
      while (resultSet.goToNextRow()) {
        const kindValue: number = resultSet.getLong(resultSet.getColumnIndex('task_kind'));
        const doneValue: number = resultSet.getLong(resultSet.getColumnIndex('is_done'));
        const item: CampusTaskItem = {
          taskId: resultSet.getString(resultSet.getColumnIndex('task_id')),
          taskTitle: resultSet.getString(resultSet.getColumnIndex('task_title')),
          taskKind: kindValue === CampusTaskKind.EXAM ? CampusTaskKind.EXAM : CampusTaskKind.HOMEWORK,
          relatedCourseId: resultSet.getString(resultSet.getColumnIndex('related_course_id')),
          relatedCourseName: resultSet.getString(resultSet.getColumnIndex('related_course_name')),
          dueAtMs: resultSet.getLong(resultSet.getColumnIndex('due_at_ms')),
          isDone: doneValue === 1,
          remarkText: resultSet.getString(resultSet.getColumnIndex('remark_text'))
        };
        list.push(item);
      }
    } finally {
      resultSet.close();
    }
    return list;
  }

  async insert(item: CampusTaskItem): Promise<string> {
    const store: relationalStore.RdbStore = this.requireStore();
    const taskId: string = item.taskId.length > 0 ? item.taskId : this.newId();
    await store.insert(AppConstants.TABLE_TASK, this.toBucket(item, taskId));
    return taskId;
  }

  async update(item: CampusTaskItem): Promise<void> {
    const store: relationalStore.RdbStore = this.requireStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_TASK);
    predicates.equalTo('task_id', item.taskId);
    await store.update(this.toBucket(item, item.taskId), predicates);
  }

  async remove(taskId: string): Promise<void> {
    const store: relationalStore.RdbStore = this.requireStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_TASK);
    predicates.equalTo('task_id', taskId);
    await store.delete(predicates);
  }

  async clearAll(): Promise<void> {
    const store: relationalStore.RdbStore = this.requireStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_TASK);
    await store.delete(predicates);
  }

  /** 整表替换（备份导入场景），单事务提交，失败回滚 */
  async replaceAll(tasks: CampusTaskItem[]): Promise<void> {
    const store: relationalStore.RdbStore = this.requireStore();
    const transaction: relationalStore.Transaction = await store.createTransaction();
    try {
      const clearPredicates: relationalStore.RdbPredicates =
        new relationalStore.RdbPredicates(AppConstants.TABLE_TASK);
      await transaction.delete(clearPredicates);
      for (let index: number = 0; index < tasks.length; index++) {
        const item: CampusTaskItem = tasks[index];
        const taskId: string = item.taskId.length > 0 ? item.taskId : this.newId();
        await transaction.insert(AppConstants.TABLE_TASK, this.toBucket(item, taskId));
      }
      await transaction.commit();
    } catch (error) {
      await transaction.rollback();
      AppLogger.error(`事项 replaceAll 失败已回滚: ${JSON.stringify(error)}`);
      throw error as Error;
    }
  }

  private newId(): string {
    return `t_${Date.now()}_${Math.floor(Math.random() * 100000)}`;
  }

  private toBucket(item: CampusTaskItem, taskId: string): ValuesBucket {
    const bucket: ValuesBucket = {
      'task_id': taskId,
      'task_title': item.taskTitle,
      'task_kind': item.taskKind as number,
      'related_course_id': item.relatedCourseId,
      'related_course_name': item.relatedCourseName,
      'due_at_ms': item.dueAtMs,
      'is_done': item.isDone ? 1 : 0,
      'remark_text': item.remarkText
    };
    return bucket;
  }
}
