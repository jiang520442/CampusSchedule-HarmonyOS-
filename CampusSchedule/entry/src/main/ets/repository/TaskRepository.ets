import { common } from '@kit.AbilityKit';
import { CampusTaskItem } from '../domain/CampusTaskItem';

/**
 * 作业 / 考试事项仓储抽象。
 */
export interface TaskRepository {
  init(context: common.UIAbilityContext): Promise<void>;

  listAll(): Promise<CampusTaskItem[]>;

  insert(item: CampusTaskItem): Promise<string>;

  update(item: CampusTaskItem): Promise<void>;

  remove(taskId: string): Promise<void>;

  clearAll(): Promise<void>;
}
