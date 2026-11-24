import { common } from '@kit.AbilityKit';
import { CourseInfo } from '../domain/CourseInfo';

/**
 * 课程仓储抽象。
 * 页面与 ViewModel 只依赖此接口，便于替换数据源与注入可控失败源做测试。
 */
export interface CourseRepository {
  /** 初始化存储（建库建表），重复调用安全 */
  init(context: common.UIAbilityContext): Promise<void>;

  /** 读取全部课程 */
  listAll(): Promise<CourseInfo[]>;

  /** 新增，返回生成的 courseId */
  insert(course: CourseInfo): Promise<string>;

  /** 更新已存在课程 */
  update(course: CourseInfo): Promise<void>;

  /** 按 ID 删除 */
  remove(courseId: string): Promise<void>;

  /** 整表替换（导入场景），内部走事务，任一失败整体回滚 */
  replaceAll(courses: CourseInfo[]): Promise<void>;

  /** 清空课程表 */
  clearAll(): Promise<void>;
}
