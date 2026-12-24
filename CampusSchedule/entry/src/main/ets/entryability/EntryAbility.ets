import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { window } from '@kit.ArkUI';
import { AppContainer } from '../common/AppContainer';
import { AppLogger } from '../common/AppLogger';
import { ReminderService } from '../common/ReminderService';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    AppLogger.info('EntryAbility onCreate');
  }

  onDestroy(): void {
    AppLogger.info('EntryAbility onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    AppLogger.info('EntryAbility onWindowStageCreate');

    // 先完成存储与配置初始化，再加载首页，避免页面读到未就绪的数据源。
    AppContainer.initAll(this.context)
      .then((): void => {
        this.loadMainPage(windowStage);
      })
      .catch((error: BusinessError): void => {
        // 初始化失败仍然进入首页，由页面呈现可重试的错误态，不伪装成成功。
        AppLogger.error(`初始化失败，以降级方式进入首页: ${error.message}`);
        this.loadMainPage(windowStage);
      });
  }

  private loadMainPage(windowStage: window.WindowStage): void {
    this.applySystemBars(windowStage);
    windowStage.loadContent('pages/Index', (err: BusinessError): void => {
      if (err.code) {
        AppLogger.error(`加载首页失败: ${JSON.stringify(err)}`);
        return;
      }
      AppLogger.info('首页加载完成');
    });
  }

  /** 白色主体下让状态栏/导航栏与页面底色融为一体，文字保持深色可读 */
  private applySystemBars(windowStage: window.WindowStage): void {
    try {
      const mainWindow: window.Window = windowStage.getMainWindowSync();
      const isDark: boolean = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      mainWindow.setWindowSystemBarProperties({
        statusBarColor: isDark ? '#121417' : '#FFFFFF',
        navigationBarColor: isDark ? '#121417' : '#FFFFFF',
        statusBarContentColor: isDark ? '#F2F4F8' : '#182431',
        navigationBarContentColor: isDark ? '#F2F4F8' : '#182431'
      }).catch((err: BusinessError): void => {
        AppLogger.warn(`系统栏样式设置失败: ${err.message}`);
      });
    } catch (error) {
      AppLogger.warn('系统栏样式调用异常');
    }
  }

  onWindowStageDestroy(): void {
    AppLogger.info('EntryAbility onWindowStageDestroy');
  }

  onForeground(): void {
    AppLogger.info('EntryAbility onForeground');
    // 回到前台时按当前时间重排提醒
    if (AppContainer.isReady()) {
      ReminderService.rebuildFromStorage();
    }
  }

  onBackground(): void {
    AppLogger.info('EntryAbility onBackground');
  }
}
