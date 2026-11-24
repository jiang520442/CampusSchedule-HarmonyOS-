import { webview } from '@kit.ArkWeb';
import { AppContainer } from '../common/AppContainer';
import { AppTheme } from '../common/AppTheme';
import { AppLogger } from '../common/AppLogger';
import { CourseInfo } from '../domain/CourseInfo';
import { describeZfFields, parseZfSchedule } from '../domain/ZfScheduleParser';
import { ReminderService } from '../common/ReminderService';

/** 教务系统入口：正方 jwglxt 的学生课表查询页 */
const ZF_ENTRY_URL: string =
  'https://jw.unn.edu.cn/kbcx/xskbcx_cxXskbcxIndex.html?gnmkdm=N253508&layout=default';
/** 功能模块代码，各校可能不同 */
const ZF_GNMKDM: string = 'N253508';

/** JS 回传的数据包 */
interface ZfPayload {
  kb: string;
  rjc: string;
  xnm: string;
  xqm: string;
}

/**
 * 注册给网页的原生桥。
 * 网页里通过 window.zfBridge.deliverSchedule(...) 把抓取结果交回 ArkTS。
 */
class ZfBridge {
  private dataHandler: (payload: string) => void = (payload: string): void => {};
  private errorHandler: (message: string) => void = (message: string): void => {};

  bind(dataHandler: (payload: string) => void, errorHandler: (message: string) => void): void {
    this.dataHandler = dataHandler;
    this.errorHandler = errorHandler;
  }

  deliverSchedule(payload: string): void {
    this.dataHandler(payload);
  }

  reportFailure(message: string): void {
    this.errorHandler(message);
  }
}

/**
 * 从教务系统导入课表（WebView 注入方案）。
 *
 * 流程：内嵌 Web 打开教务系统 → 用户用学号密码登录 → 页面停在课表页后注入脚本
 * 调用课表接口取 kbList → 原生侧解析 → 预览 → 事务整表替换。
 *
 * 说明：曾尝试接入微信扫码（统一身份认证平台），但教务系统未配置成 CAS 客户端
 * （authJwglxtLoginURL 为空），扫码登录后拿不到教务系统的登录态，故已移除，
 * 只保留账号密码一条路径。
 */
@Component
export struct ZfImportPage {
  navStack: NavPathStack = new NavPathStack();

  private webController: webview.WebviewController = new webview.WebviewController();
  private bridge: ZfBridge = new ZfBridge();

  @State statusText: string = '请在下方使用学号与密码登录教务系统';
  @State parsedCount: number = 0;
  @State previewNames: string[] = [];
  @State isParsed: boolean = false;
  @State isImporting: boolean = false;
  @State errorText: string = '';
  @State fieldHint: string = '';
  @State webReady: boolean = false;
  /** 是否记住本次导入的账号密码（默认不记住） */
  @State rememberAccount: boolean = false;

  private parsedCourses: CourseInfo[] = [];

  aboutToAppear(): void {
    // 按上次的勾选状态决定是否保留账号密码：
    // 勾选 → 保留 Cookie 与表单数据，下次进来自动带上；
    // 未勾选 → 清掉登录态与缓存，回到干净的登录页。
    this.rememberAccount = AppContainer.settingsRepo.loadRememberAccountSync();
    if (!this.rememberAccount) {
      try {
        webview.WebCookieManager.clearAllCookiesSync();
        webview.WebviewController.removeAllCache(true);
        AppLogger.info('未勾选记住账密，已清除登录态与表单数据');
      } catch (error) {
        AppLogger.warn(`清理登录态失败: ${JSON.stringify(error)}`);
      }
    } else {
      AppLogger.info('已勾选记住账密，保留登录态');
    }
    this.bridge.bind(
      (payload: string): void => {
        this.handlePayload(payload);
      },
      (message: string): void => {
        this.errorText = message;
        AppLogger.warn(`正方抓取失败: ${message}`);
      }
    );
  }

  /** 注入抓取脚本；重复注入由脚本内的 window 标记自行拦截 */
  private injectFetch(): void {
    if (!this.webReady) {
      return;
    }
    const script: string =
      "(function(){" +
      "var href=location.href;" +
      "if(href.indexOf('login_slogin')>=0){return 'zf-login';}" +
      "if(href.indexOf('/kbcx/')<0){return 'not-kb-page';}" +
      "if(window.__zfStarted){return 'skip';}" +
      "window.__zfStarted=true;" +
      "function val(s){var e=document.querySelector(s);return e&&e.value?e.value:'';}" +
      "var xnm=val('#xnm_id')||val('select[name=xnm]')||val('#xnm');" +
      "var xqm=val('#xqm_id')||val('select[name=xqm]')||val('#xqm');" +
      "if(!xnm){xnm=String(new Date().getFullYear());}" +
      "if(!xqm){xqm='3';}" +
      "function post(u,b){return fetch(u,{method:'POST',headers:" +
      "{'Content-Type':'application/x-www-form-urlencoded;charset=UTF-8'," +
      "'X-Requested-With':'XMLHttpRequest'},body:b,credentials:'include'})" +
      ".then(function(r){return r.text();});}" +
      "Promise.all([" +
      "post('/kbcx/xskbcx_cxXsgrkb.html?gnmkdm=" + ZF_GNMKDM +
      "','xnm='+xnm+'&xqm='+xqm+'&kzlx=ck&xsdm=')," +
      "post('/kbcx/xskbcx_cxRjc.html?gnmkdm=" + ZF_GNMKDM +
      "','xnm='+xnm+'&xqm='+xqm+'&kzlx=ck')])" +
      ".then(function(r){zfBridge.deliverSchedule(JSON.stringify(" +
      "{kb:r[0],rjc:r[1],xnm:xnm,xqm:xqm}));})" +
      ".catch(function(e){zfBridge.reportFailure('请求失败: '+String(e));});" +
      "return 'started';" +
      "})();";
    try {
      const result: Promise<string> = this.webController.runJavaScript(script);
      result.then((rawValue: string) => {
        // runJavaScript 返回的是 JSON 序列化结果，字符串值会带引号
        const value: string = rawValue.split('"').join('');
        AppLogger.info(`注入结果: ${value}`);
        if (value === 'zf-login') {
          this.statusText = '请在下方使用学号与密码登录教务系统';
          this.errorText = '';
        } else if (value === 'started') {
          this.statusText = '正在读取课表…';
          this.errorText = '';
        }
      }).catch((error: Error) => {
        AppLogger.warn(`注入脚本执行异常: ${error.message}`);
      });
    } catch (error) {
      AppLogger.warn(`注入调用失败: ${JSON.stringify(error)}`);
    }
  }

  private handlePayload(payload: string): void {
    let wrapper: ZfPayload | undefined = undefined;
    try {
      wrapper = JSON.parse(payload) as ZfPayload;
    } catch (error) {
      this.errorText = '回传数据格式异常';
      return;
    }
    if (wrapper === undefined || wrapper === null) {
      this.errorText = '回传数据为空';
      return;
    }
    AppLogger.info(`正方课表回传 kb=${wrapper.kb.length} 字节 学期=${wrapper.xnm}-${wrapper.xqm}`);

    const courses: CourseInfo[] | undefined = parseZfSchedule(wrapper.kb);
    if (courses === undefined) {
      this.fieldHint = describeZfFields(wrapper.kb);
      this.errorText = '未解析到课程：可能未登录，或学期参数不匹配';
      AppLogger.warn(`解析失败，kbList 字段: ${this.fieldHint}`);
      return;
    }

    this.parsedCourses = courses;
    this.parsedCount = courses.length;
    const names: string[] = [];
    for (let index: number = 0; index < courses.length && index < 5; index++) {
      names.push(courses[index].courseName);
    }
    this.previewNames = names;
    this.isParsed = true;
    this.errorText = '';
    this.fieldHint = '';
    this.statusText = `识别到 ${courses.length} 门课程`;
  }

  private async performImport(): Promise<void> {
    if (this.isImporting || !this.isParsed) {
      return;
    }
    this.isImporting = true;
    try {
      await ReminderService.purgeBeforeImport();
      await AppContainer.courseRepo.replaceAll(this.parsedCourses);
      AppContainer.notifyAfterPop();
      ReminderService.rebuildFromStorage();
      this.getUIContext().getPromptAction().showToast({
        message: `已导入 ${this.parsedCourses.length} 门课程`
      });
      this.isParsed = false;
      this.previewNames = [];
      this.parsedCount = 0;
      this.navStack.pop();
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '导入失败';
      this.getUIContext().getPromptAction().showToast({ message: `导入失败，已回滚：${message}` });
      AppLogger.error(`教务导入失败: ${message}`);
    } finally {
      this.isImporting = false;
    }
  }

  @Builder
  StatusBar() {
    Column({ space: 4 }) {
      Text(this.statusText)
        .fontSize(AppTheme.FONT_CAPTION)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
      if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(AppTheme.FONT_CAPTION)
          .fontColor($r('app.color.danger'))
          .width('100%')
      }
      if (this.fieldHint.length > 0) {
        Text(`字段: ${this.fieldHint}`)
          .fontSize(10)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
    }
    .width('100%')
    .padding({ left: AppTheme.SPACE_MD, right: AppTheme.SPACE_MD, top: AppTheme.SPACE_SM })
  }

  @Builder
  BottomBar() {
    Column({ space: AppTheme.SPACE_SM }) {
      if (this.isParsed) {
        Text(`识别到 ${this.parsedCount} 门课程`)
          .fontSize(AppTheme.FONT_BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.brand_primary'))
          .width('100%')
        Text(`${this.previewNames.join('、')}${this.parsedCount > 5 ? ' 等' : ''}`)
          .fontSize(AppTheme.FONT_CAPTION)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Button(this.isImporting ? '导入中…' : '确认导入')
          .width('100%')
          .height(AppTheme.TOUCH_MIN)
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor(Color.White)
          .backgroundColor($r('app.color.brand_primary'))
          .borderRadius(AppTheme.RADIUS_MD)
          .enabled(!this.isImporting)
          .onClick((): void => {
            this.performImport();
          })
      } else {
        Column({ space: AppTheme.SPACE_SM }) {
          // 勾选才保留账号密码；不勾选则离开页面后不残留
          Row({ space: 6 }) {
            Checkbox({ name: 'rememberAccount', group: 'zfImport' })
              .select(this.rememberAccount)
              .selectedColor($r('app.color.brand_primary'))
              .width(20)
              .height(20)
              .onChange((value: boolean) => {
                this.rememberAccount = value;
                AppContainer.settingsRepo.saveRememberAccount(value);
                if (!value) {
                  // 取消勾选时立即清掉本次会话的登录态，避免残留
                  try {
                    webview.WebCookieManager.clearAllCookiesSync();
                    AppLogger.info('已取消记住账密，登录态已清除');
                  } catch (error) {
                    AppLogger.warn(`清除登录态失败: ${JSON.stringify(error)}`);
                  }
                }
              })
            Text('记住本次导入的账号和密码')
              .fontSize(AppTheme.FONT_CAPTION)
              .fontColor($r('app.color.text_secondary'))
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row({ space: AppTheme.SPACE_SM }) {
            Button('重新识别')
              .layoutWeight(1)
              .height(AppTheme.TOUCH_MIN - 8)
              .fontSize(AppTheme.FONT_SMALL)
              .fontColor($r('app.color.brand_primary'))
              .backgroundColor($r('app.color.brand_soft'))
              .borderRadius(AppTheme.RADIUS_MD)
              .onClick((): void => {
                this.webController.runJavaScript('window.__zfStarted=false;');
                this.injectFetch();
              })
            Button('重新加载')
              .layoutWeight(1)
              .height(AppTheme.TOUCH_MIN - 8)
              .fontSize(AppTheme.FONT_SMALL)
              .fontColor($r('app.color.text_primary'))
              .backgroundColor($r('app.color.bg_subtle'))
              .borderRadius(AppTheme.RADIUS_MD)
              .onClick((): void => {
                this.webController.refresh();
                this.statusText = '已刷新';
              })
          }
          .width('100%')
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(AppTheme.SPACE_MD)
    .backgroundColor($r('app.color.bg_card'))
  }

  build() {
    NavDestination() {
      Column() {
        this.StatusBar()

        Web({ src: ZF_ENTRY_URL, controller: this.webController })
          .javaScriptAccess(true)
          .domStorageAccess(true)
          // 自动填充跟随勾选状态：勾选才允许 Web 记住并回填账号密码
          .enableAutoFill(this.rememberAccount)
          .javaScriptProxy({
            object: this.bridge,
            name: 'zfBridge',
            methodList: ['deliverSchedule', 'reportFailure'],
            controller: this.webController
          })
          .onPageEnd((): void => {
            this.webReady = true;
            this.injectFetch();
          })
          .onConsole((event) => {
            AppLogger.info(`[web] ${event.message.getMessage()}`);
            return false;
          })
          .width('100%')
          .layoutWeight(1)

        this.BottomBar()
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.bg_page'))
    }
    .title('从教务系统导入')
    .backgroundColor($r('app.color.bg_page'))
  }
}
