import { common } from '@kit.AbilityKit';
import { GradeRecord } from '../domain/GradeRecord';

/**
 * 成绩仓储抽象。
 */
export interface GradeRepository {
  /** 初始化存储（建库建表），重复调用安全 */
  init(context: common.UIAbilityContext): Promise<void>;

  /** 读取全部成绩 */
  listAll(): Promise<GradeRecord[]>;

  /** 整表替换（教务导入 / 备份导入场景），内部走事务，任一失败整体回滚 */
  replaceAll(grades: GradeRecord[]): Promise<void>;

  /** 清空成绩表 */
  clearAll(): Promise<void>;
}
