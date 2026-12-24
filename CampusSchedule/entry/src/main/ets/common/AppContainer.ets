import { common } from '@kit.AbilityKit';
import { CourseRepository } from '../repository/CourseRepository';
import { TaskRepository } from '../repository/TaskRepository';
import { GradeRepository } from '../repository/GradeRepository';
import { SettingsRepository } from '../repository/SettingsRepository';
import { RdbCourseRepository } from '../repository/RdbCourseRepository';
import { RdbTaskRepository } from '../repository/RdbTaskRepository';
import { RdbGradeRepository } from '../repository/RdbGradeRepository';
import { AppLogger } from './AppLogger';
import { AppConstants } from './AppConstants';

/**
 * 全局服务容器（应用级单例）。
 * 页面与 ViewModel 通过它取仓储，不在组件内部 new 数据源。
 *
 * 数据源可替换：把 courseRepo 换成内存实现即可做单元测试或故障注入。
 */
export class AppContainer {
  static courseRepo: CourseRepository = new RdbCourseRepository();
  static taskRepo: TaskRepository = new RdbTaskRepository();
  static gradeRepo: GradeRepository = new RdbGradeRepository();
  static settingsRepo: SettingsRepository = new SettingsRepository();

  private static ready: boolean = false;

  /** 在 EntryAbility.onCreate 中调用一次；重复调用安全 */
  static async initAll(context: common.UIAbilityContext): Promise<void> {
    if (AppContainer.ready) {
      return;
    }
    try {
      await AppContainer.courseRepo.init(context);
      await AppContainer.taskRepo.init(context);
      await AppContainer.gradeRepo.init(context);
      await AppContainer.settingsRepo.init(context);
      AppContainer.ready = true;
      AppLogger.info('AppContainer 初始化完成');
    } catch (error) {
      AppLogger.error(`AppContainer 初始化失败: ${JSON.stringify(error)}`);
      throw error as Error;
    }
  }

  static isReady(): boolean {
    return AppContainer.ready;
  }

  /**
   * 课表数据变更信号。
   * 任何页面写入课程/事项后调用一次，周课表通过 @StorageLink 监听并自动重载，
   * 避免子页面 pop 回首页时依赖不确定的可见性回调。
   */
  static notifyScheduleChanged(): void {
    const current: number = AppStorage.get<number>(AppConstants.AS_SCHEDULE_VERSION) ?? 0;
    AppStorage.setOrCreate(AppConstants.AS_SCHEDULE_VERSION, current + 1);
  }

  /**
   * 延迟通知：用于「当前页面即将 pop 回课表」的场景。
   * 与同步通知配合使用——同步那次可能撞上页面转场，延迟这次保证课表已就绪。
   */
  static notifyAfterPop(): void {
    AppContainer.notifyScheduleChanged();
    setTimeout((): void => {
      AppContainer.notifyScheduleChanged();
    }, 600);
  }
}
