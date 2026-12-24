import { webview } from '@kit.ArkWeb';
import { AppContainer } from '../common/AppContainer';
import { AppTheme } from '../common/AppTheme';
import { AppLogger } from '../common/AppLogger';
import { CourseInfo } from '../domain/CourseInfo';
import { CampusTaskItem, cloneTask } from '../domain/CampusTaskItem';
import { GradeRecord } from '../domain/GradeRecord';
import { describeZfFields, parseZfSchedule } from '../domain/ZfScheduleParser';
import { describeZfGradeFields, parseZfGrades } from '../domain/ZfGradeParser';
import { gradeScoreDisplay, gradeTermKey } from '../domain/GradeRules';
import { ReminderService } from '../common/ReminderService';
import { HmButton } from '../components/HmNative';

/** 教务系统入口：正方 jwglxt 的学生课表查询页 */
const ZF_ENTRY_URL: string =
  'https://jw.unn.edu.cn/kbcx/xskbcx_cxXskbcxIndex.html?gnmkdm=N253508&layout=default';
/** 课表查询功能模块代码，各校可能不同 */
const ZF_GNMKDM: string = 'N253508';
/** 成绩查询模块功能码 */
const ZF_GRADE_GNMKDM: string = 'N305005';

/** 单个学期的成绩抓取回传 */
interface ZfGradeBatch {
  xnm?: string;
  xqm?: string;
  data?: string;
  error?: string;
}

/** JS 回传的数据包 */
interface ZfPayload {
  kb?: string;
  rjc?: string;
  xnm?: string;
  xqm?: string;
  grades?: string;
  gradeError?: string;
  gradeBatches?: ZfGradeBatch[];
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

function textOf(value: string | undefined): string {
  return typeof value === 'string' ? value.trim() : '';
}

/**
 * 从教务系统导入课表与成绩（WebView 注入方案）。
 *
 * 流程：内嵌 Web 打开教务系统 → 用户用学号密码登录 → 登录后在课表页/成绩页
 * 注入脚本同时请求课表接口与账号下所有学年学期的成绩接口（页面下拉选项 +
 * 当前学年往前 6 个学年）→ 原生侧分别解析 → 预览 → 确认后分别整表替换。
 * 默认不记住账号密码（进入页面清理 Cookie 与缓存）；勾选才保留登录态。
 */
@Component
export struct ZfImportPage {
  navStack: NavPathStack = new NavPathStack();

  private webController: webview.WebviewController = new webview.WebviewController();
  private bridge: ZfBridge = new ZfBridge();

  @State statusText: string = '请在下方使用学号与密码登录教务系统';
  @State isParsed: boolean = false;
  @State parsedCount: number = 0;
  @State previewNames: string[] = [];
  @State hasGradeResult: boolean = false;
  @State parsedGradeCount: number = 0;
  @State gradePreviewLines: string[] = [];
  @State gradeErrorText: string = '';
  @State gradeFieldHint: string = '';
  @State isImporting: boolean = false;
  @State errorText: string = '';
  @State fieldHint: string = '';
  @State webReady: boolean = false;
  /** 是否记住本次导入的账号密码（默认不记住） */
  @State rememberAccount: boolean = false;

  private parsedCourses: CourseInfo[] = [];
  private parsedGrades: GradeRecord[] = [];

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

  /** 注入抓取脚本：课表两个接口 + 多学期成绩批次；重复注入由 window 标记拦截 */
  private injectFetch(): void {
    if (!this.webReady) {
      return;
    }
    const script: string = `(function(){
  var href=location.href;
  if(href.indexOf('login_slogin')>=0){return 'zf-login';}
  var isKb=href.indexOf('/kbcx/')>=0;
  var isCj=href.indexOf('/cjcx/')>=0;
  if(!isKb && !isCj){return 'not-kb-page';}
  if(window.__zfStarted){return 'skip';}
  window.__zfStarted=true;
  function findSelect(sels){for(var i=0;i<sels.length;i++){var e=document.querySelector(sels[i]);if(e&&e.tagName==='SELECT'){return e;}}return null;}
  function optionValues(sel){var out=[];if(!sel||!sel.options){return out;}for(var i=0;i<sel.options.length;i++){var v=String(sel.options[i].value==null?'':sel.options[i].value).trim();if(v&&out.indexOf(v)<0){out.push(v);}}return out;}
  var xnmEl=findSelect(['#xnm_id','#xnm','select[name=xnm]']);
  var xqmEl=findSelect(['#xqm_id','#xqm','select[name=xqm]']);
  var domXnm=xnmEl&&xnmEl.value?String(xnmEl.value).trim():'';
  var domXqm=xqmEl&&xqmEl.value?String(xqmEl.value).trim():'';
  var d=new Date();var y=d.getFullYear();var m=d.getMonth()+1;
  var cur=(m>=8)?{xnm:String(y),xqm:'3'}:(m<=1?{xnm:String(y-1),xqm:'3'}:{xnm:String(y-1),xqm:'12'});
  function yearNum(v){var n=parseInt(v,10);return isNaN(n)?0:n;}
  var kbXnm,kbXqm;
  if(isCj){kbXnm=cur.xnm;kbXqm=cur.xqm;} else {kbXnm=domXnm||cur.xnm;kbXqm=domXqm||cur.xqm;}
  var xnmSet={};
  var domYears=optionValues(xnmEl).filter(function(v){return /^[0-9]{4}/.test(v);});
  for(var i=0;i<domYears.length;i++){xnmSet[domYears[i]]=1;}
  var curYear=yearNum(cur.xnm)||y;
  for(var i=0;i<6;i++){xnmSet[String(curYear-i)]=1;}
  var xnmList=Object.keys(xnmSet).sort(function(a,b){return yearNum(b)-yearNum(a);}).slice(0,8);
  var xqmSet={};
  var domTerms=optionValues(xqmEl).filter(function(v){return /^[0-9]+$/.test(v);});
  for(var i=0;i<domTerms.length;i++){xqmSet[domTerms[i]]=1;}
  if(domTerms.length===0){xqmSet['3']=1;xqmSet['12']=1;}
  if(cur.xqm){xqmSet[cur.xqm]=1;}
  var xqmList=Object.keys(xqmSet).sort(function(a,b){return Number(a)-Number(b);});
  var seen={};var pairs=[];
  function addPair(a,b){if(!a||!b){return;}var k=a+'|'+b;if(seen[k]){return;}seen[k]=1;pairs.push({xnm:a,xqm:b});}
  addPair(domXnm||cur.xnm,domXqm||cur.xqm);
  addPair(cur.xnm,cur.xqm);
  for(var i=0;i<xnmList.length;i++){for(var j=0;j<xqmList.length;j++){addPair(xnmList[i],xqmList[j]);}}
  function post(u,b){return fetch(u,{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded;charset=UTF-8','X-Requested-With':'XMLHttpRequest'},body:b,credentials:'include'}).then(function(r){return r.text();});}
  var gradeUrl='/cjcx/cjcx_cxXsgrcj.html?doType=query&gnmkdm=${ZF_GRADE_GNMKDM}';
  function gradeBody(a,b){return 'xnm='+encodeURIComponent(a)+'&xqm='+encodeURIComponent(b)+'&_search=false&nd='+Date.now()+'&queryModel.showCount=100&queryModel.currentPage=1&queryModel.sortName=&queryModel.sortOrder=asc&time=0';}
  var gradePromises=pairs.map(function(p){
    return post(gradeUrl,gradeBody(p.xnm,p.xqm)).then(function(t){return {xnm:p.xnm,xqm:p.xqm,data:t};}).catch(function(e){return {xnm:p.xnm,xqm:p.xqm,data:'',error:String(e)};});
  });
  Promise.all([
    post('/kbcx/xskbcx_cxXsgrkb.html?gnmkdm=${ZF_GNMKDM}','xnm='+encodeURIComponent(kbXnm)+'&xqm='+encodeURIComponent(kbXqm)+'&kzlx=ck&xsdm='),
    post('/kbcx/xskbcx_cxRjc.html?gnmkdm=${ZF_GNMKDM}','xnm='+encodeURIComponent(kbXnm)+'&xqm='+encodeURIComponent(kbXqm)+'&kzlx=ck'),
    Promise.all(gradePromises)
  ]).then(function(r){
    if(typeof zfBridge!=='undefined'){zfBridge.deliverSchedule(JSON.stringify({kb:r[0],rjc:r[1],gradeBatches:r[2],xnm:domXnm||cur.xnm,xqm:domXqm||cur.xqm}));}
  }).catch(function(e){
    if(typeof zfBridge!=='undefined'){zfBridge.reportFailure(String(e));}
  });
  return 'started';
})();`;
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
          this.statusText = '正在读取课表与各学期成绩…';
          this.errorText = '';
          this.gradeErrorText = '';
        } else if (value === 'not-kb-page') {
          this.statusText = '登录后请进入「信息查询 → 学生课表查询」或「成绩查询」页面';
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
    const kbText: string = textOf(wrapper.kb);
    const fallbackXnm: string = textOf(wrapper.xnm);
    const fallbackXqm: string = textOf(wrapper.xqm);
    AppLogger.info(`正方回传 kb=${kbText.length} 字节 学期=${fallbackXnm}-${fallbackXqm}`);

    // ---------- 课表 ----------
    const courses: CourseInfo[] | undefined = parseZfSchedule(kbText);
    if (courses === undefined) {
      this.fieldHint = describeZfFields(kbText);
      this.errorText = '未解析到课程：可能未登录，或学期参数不匹配';
      this.isParsed = false;
      this.parsedCourses = [];
      this.parsedCount = 0;
      this.previewNames = [];
      AppLogger.warn(`课表解析失败，kbList 字段: ${this.fieldHint}`);
    } else {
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
    }

    // ---------- 成绩（多学期批次） ----------
    let grades: GradeRecord[] | undefined = undefined;
    let gradeError: string = '';
    let gradeHint: string = '';
    const batches: ZfGradeBatch[] | undefined = wrapper.gradeBatches;
    if (Array.isArray(batches)) {
      const all: GradeRecord[] = [];
      let okCount: number = 0;
      let failCount: number = 0;
      let firstFailRaw: string = '';
      let firstFailReason: string = '';
      for (let index: number = 0; index < batches.length; index++) {
        const batch: ZfGradeBatch = batches[index];
        if (batch === undefined || batch === null) {
          continue;
        }
        const bXnm: string = textOf(batch.xnm).length > 0 ? textOf(batch.xnm) : fallbackXnm;
        const bXqm: string = textOf(batch.xqm).length > 0 ? textOf(batch.xqm) : fallbackXqm;
        const data: string = textOf(batch.data);
        const err: string = textOf(batch.error);
        if (err.length > 0) {
          failCount += 1;
          if (firstFailReason.length === 0) {
            firstFailReason = err;
          }
          continue;
        }
        const parsed: GradeRecord[] | undefined = parseZfGrades(data, bXnm, bXqm);
        if (parsed === undefined) {
          failCount += 1;
          if (firstFailRaw.length === 0) {
            firstFailRaw = data;
          }
          continue;
        }
        okCount += 1;
        for (let g: number = 0; g < parsed.length; g++) {
          all.push(parsed[g]);
        }
      }
      if (okCount === 0 && failCount > 0) {
        grades = undefined;
        if (firstFailRaw.length > 0) {
          gradeHint = describeZfGradeFields(firstFailRaw);
          gradeError = '成绩未解析：成绩接口字段可能与预期不同';
        } else {
          gradeError = `成绩请求失败：${firstFailReason.length > 0 ? firstFailReason : '网络异常'}`;
        }
      } else {
        grades = all;
        if (failCount > 0) {
          gradeError = `部分学期成绩获取失败（${failCount} 个学期），已获取 ${all.length} 条`;
          if (firstFailRaw.length > 0) {
            gradeHint = describeZfGradeFields(firstFailRaw);
          }
        }
      }
    } else {
      const gradeRaw: string = textOf(wrapper.grades);
      const gradeFetchError: string = textOf(wrapper.gradeError);
      if (gradeFetchError.length > 0) {
        gradeError = `成绩请求失败：${gradeFetchError}`;
        grades = undefined;
      } else if (gradeRaw.length === 0) {
        gradeError = '成绩未返回内容（可能登录态失效）';
        grades = undefined;
      } else {
        const parsedSingle: GradeRecord[] | undefined = parseZfGrades(gradeRaw, fallbackXnm, fallbackXqm);
        if (parsedSingle === undefined) {
          gradeHint = describeZfGradeFields(gradeRaw);
          gradeError = '成绩未解析：成绩接口字段可能与预期不同';
          grades = undefined;
        } else {
          grades = parsedSingle;
          gradeError = '';
        }
      }
    }

    this.gradeErrorText = gradeError;
    this.gradeFieldHint = gradeHint;
    if (grades !== undefined) {
      this.parsedGrades = grades;
      this.hasGradeResult = true;
      this.parsedGradeCount = grades.length;
      const previews: string[] = [];
      for (let index: number = 0; index < grades.length && index < 4; index++) {
        previews.push(`${grades[index].courseName} ${gradeScoreDisplay(grades[index])}`);
      }
      this.gradePreviewLines = previews;
    } else {
      this.parsedGrades = [];
      this.hasGradeResult = false;
      this.parsedGradeCount = 0;
      this.gradePreviewLines = [];
    }

    // ---------- 状态文案 ----------
    const parts: string[] = [];
    if (courses !== undefined) {
      parts.push(`课表 ${courses.length} 条`);
    }
    if (grades !== undefined) {
      if (grades.length === 0) {
        parts.push('暂无成绩记录');
      } else {
        const termKeys: string[] = [];
        for (let index: number = 0; index < grades.length; index++) {
          const key: string = gradeTermKey(grades[index]);
          let exists: boolean = false;
          for (let k: number = 0; k < termKeys.length; k++) {
            if (termKeys[k] === key) {
              exists = true;
              break;
            }
          }
          if (!exists) {
            termKeys.push(key);
          }
        }
        parts.push(`成绩 ${grades.length} 条（${termKeys.length} 个学期）`);
      }
    }
    this.statusText = parts.length === 0
      ? '未识别到数据，请确认已登录并处于课表或成绩查询页'
      : `识别到 ${parts.join('、')}`;
  }

  private hasImportableData(): boolean {
    return this.isParsed || this.parsedGradeCount > 0;
  }

  private importButtonLabel(): string {
    if (this.isParsed && this.parsedGradeCount > 0) {
      return '确认导入课表与成绩';
    }
    if (this.isParsed) {
      return '确认导入课表';
    }
    return '确认导入成绩';
  }

  /** 课表整表替换后，按课程名把作业/考试的关联课程 ID 重新挂到新课程上 */
  private async relinkTasks(): Promise<void> {
    try {
      const tasks: CampusTaskItem[] = await AppContainer.taskRepo.listAll();
      for (let index: number = 0; index < tasks.length; index++) {
        const task: CampusTaskItem = tasks[index];
        const relatedName: string = task.relatedCourseName.trim();
        if (relatedName.length === 0) {
          continue;
        }
        let newId: string = '';
        for (let c: number = 0; c < this.parsedCourses.length; c++) {
          if (this.parsedCourses[c].courseName === relatedName) {
            newId = this.parsedCourses[c].courseId;
            break;
          }
        }
        if (newId !== task.relatedCourseId) {
          const updated: CampusTaskItem = cloneTask(task);
          updated.relatedCourseId = newId;
          await AppContainer.taskRepo.update(updated);
        }
      }
    } catch (error) {
      AppLogger.warn(`导入后重连事项课程关联失败（不阻断主流程）: ${JSON.stringify(error)}`);
    }
  }

  private async performImport(): Promise<void> {
    if (this.isImporting || !this.hasImportableData()) {
      return;
    }
    const importCourses: boolean = this.isParsed;
    const importGrades: boolean = this.parsedGradeCount > 0;
    const courseCount: number = this.parsedCourses.length;
    const gradeCount: number = this.parsedGrades.length;
    const prompt = this.getUIContext().getPromptAction();
    this.isImporting = true;
    try {
      if (importCourses) {
        await ReminderService.purgeBeforeImport();
        await AppContainer.courseRepo.replaceAll(this.parsedCourses);
        await this.relinkTasks();
      }
      if (importGrades) {
        await AppContainer.gradeRepo.replaceAll(this.parsedGrades);
      }
      AppContainer.notifyAfterPop();
      if (importCourses) {
        ReminderService.rebuildFromStorage();
      }
      let message: string = '已导入';
      if (importCourses) {
        message += ` ${courseCount} 门课程`;
      }
      if (importGrades) {
        message += `${importCourses ? '、' : ' '}${gradeCount} 条成绩`;
      }
      prompt.showToast({ message: message });
      this.isParsed = false;
      this.previewNames = [];
      this.parsedCount = 0;
      this.hasGradeResult = false;
      this.parsedGradeCount = 0;
      this.gradePreviewLines = [];
      this.parsedCourses = [];
      this.parsedGrades = [];
      this.navStack.pop();
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '导入失败';
      prompt.showToast({ message: `导入失败：${message}` });
      AppLogger.error(`教务导入失败: ${message}`);
    } finally {
      this.isImporting = false;
    }
  }

  @Builder
  StatusBar() {
    Column({ space: 4 }) {
      Row({ space: AppTheme.SPACE_SM }) {
        Column()
          .width(8)
          .height(8)
          .borderRadius(4)
          .backgroundColor(this.errorText.length > 0
            ? $r('app.color.danger')
            : (this.hasImportableData() ? $r('app.color.success') : $r('app.color.brand_primary')))
        Text(this.statusText)
          .fontSize(AppTheme.FONT_SMALL)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(AppTheme.FONT_CAPTION)
          .fontColor($r('app.color.danger'))
          .width('100%')
      }
      if (this.fieldHint.length > 0) {
        Text(`课表字段: ${this.fieldHint}`)
          .fontSize(10)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      if (this.gradeErrorText.length > 0) {
        Text(this.gradeErrorText)
          .fontSize(AppTheme.FONT_CAPTION)
          .fontColor($r('app.color.warning'))
          .width('100%')
      }
      if (this.gradeFieldHint.length > 0) {
        Text(`成绩字段: ${this.gradeFieldHint}`)
          .fontSize(10)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
    }
    .width('100%')
    .padding({
      left: AppTheme.PAGE_HORIZONTAL,
      right: AppTheme.PAGE_HORIZONTAL,
      top: 10,
      bottom: 10
    })
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: { bottom: 1 }, color: $r('app.color.divider') })
  }

  @Builder
  BottomBar() {
    Column({ space: AppTheme.SPACE_MD }) {
      if (this.hasImportableData()) {
        Column({ space: 6 }) {
          Text('导入预览')
            .fontSize(AppTheme.FONT_SMALL)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.brand_primary'))
            .width('100%')
          if (this.isParsed) {
            Text(`课程：${this.previewNames.join('、')}${this.parsedCount > 5 ? ' 等' : ''}`)
              .fontSize(AppTheme.FONT_CAPTION)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
          if (this.parsedGradeCount > 0) {
            Text(`成绩：${this.gradePreviewLines.join('、')}${this.parsedGradeCount > 4 ? ' 等' : ''}`)
              .fontSize(AppTheme.FONT_CAPTION)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
          if (this.gradeErrorText.length > 0) {
            Text(this.gradeErrorText)
              .fontSize(AppTheme.FONT_CAPTION)
              .fontColor($r('app.color.warning'))
              .width('100%')
          }
          Text('确认后将同时替换当前课表与成绩（分别入库）；暂无成绩记录时不会清空已有成绩。')
            .fontSize(10)
            .fontColor($r('app.color.text_tertiary'))
            .lineHeight(15)
            .width('100%')
        }
        .width('100%')
        .padding(AppTheme.SPACE_MD)
        .backgroundColor($r('app.color.brand_soft'))
        .borderRadius(AppTheme.RADIUS_MD)
        .alignItems(HorizontalAlign.Start)

        HmButton({
          labelText: this.isImporting ? '导入中…' : this.importButtonLabel(),
          btnVariant: 'primary',
          btnEnabled: !this.isImporting,
          onAction: (): void => {
            this.performImport();
          }
        })
      } else {
        // 勾选才保留账号密码；不勾选则离开页面后不残留
        Row({ space: 8 }) {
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
            .fontSize(AppTheme.FONT_SMALL)
            .fontColor($r('app.color.text_secondary'))
            .layoutWeight(1)
        }
        .width('100%')
        .height(32)
        .alignItems(VerticalAlign.Center)

        Row({ space: AppTheme.SPACE_MD }) {
          Row() {
            HmButton({
              labelText: '重新识别',
              btnVariant: 'tonal',
              btnHeightValue: 40,
              onAction: (): void => {
                this.webController.runJavaScript('window.__zfStarted=false;');
                this.injectFetch();
              }
            })
          }
          .layoutWeight(1)

          Row() {
            HmButton({
              labelText: '重新加载',
              btnVariant: 'neutral',
              btnHeightValue: 40,
              onAction: (): void => {
                this.webController.refresh();
                this.statusText = '已刷新';
              }
            })
          }
          .layoutWeight(1)
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({
      left: AppTheme.PAGE_HORIZONTAL,
      right: AppTheme.PAGE_HORIZONTAL,
      top: 10,
      bottom: 12
    })
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: { top: 1 }, color: $r('app.color.divider') })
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
    .title('从教务系统导入', { backgroundColor: $r('app.color.bg_page') })
    .backgroundColor($r('app.color.bg_page'))
  }
}
