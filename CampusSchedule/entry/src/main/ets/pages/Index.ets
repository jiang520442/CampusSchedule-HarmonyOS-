import { WeekSchedulePage } from './WeekSchedulePage';
import { CourseDetailPage } from './CourseDetailPage';
import { CourseEditPage } from './CourseEditPage';
import { TaskCenterPage } from './TaskCenterPage';
import { TaskEditPage } from './TaskEditPage';
import { SettingsPage } from './SettingsPage';
import { AboutPage } from './AboutPage';
import { DataTransferPage } from './DataTransferPage';
import { ZfImportPage } from './ZfImportPage';
import { GradesPage } from './GradesPage';
import { RouteNames } from '../common/RouteNames';

/**
 * 应用唯一 @Entry 宿主。
 * 页面统一通过 Navigation + NavDestination 管理，不使用 Router。
 * 路由表按 RouteNames 常量分发，新增页面时在此追加分支。
 */
@Entry
@Component
struct Index {
  @State navStack: NavPathStack = new NavPathStack();

  @Builder
  PageMap(name: string) {
    if (name === RouteNames.COURSE_DETAIL) {
      CourseDetailPage({ navStack: this.navStack })
    } else if (name === RouteNames.COURSE_EDIT) {
      CourseEditPage({ navStack: this.navStack })
    } else if (name === RouteNames.TASK_CENTER) {
      TaskCenterPage({ navStack: this.navStack })
    } else if (name === RouteNames.TASK_EDIT) {
      TaskEditPage({ navStack: this.navStack })
    } else if (name === RouteNames.SETTINGS) {
      SettingsPage({ navStack: this.navStack })
    } else if (name === RouteNames.ABOUT) {
      AboutPage({ navStack: this.navStack })
    } else if (name === RouteNames.DATA_TRANSFER) {
      DataTransferPage({ navStack: this.navStack })
    } else if (name === RouteNames.ZF_IMPORT) {
      ZfImportPage({ navStack: this.navStack })
    } else if (name === RouteNames.GRADES) {
      GradesPage({ navStack: this.navStack })
    }
  }

  build() {
    Navigation(this.navStack) {
      WeekSchedulePage({ navStack: this.navStack })
    }
    .hideTitleBar(true)
    .mode(NavigationMode.Stack)
    .navDestination(this.PageMap)
    .titleMode(NavigationTitleMode.Mini)
    .backgroundColor($r('app.color.bg_page'))
  }
}
