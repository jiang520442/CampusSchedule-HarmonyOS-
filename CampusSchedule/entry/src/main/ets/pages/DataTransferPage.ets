import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { picker } from '@kit.CoreFileKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { AppContainer } from '../common/AppContainer';
import { AppConstants } from '../common/AppConstants';
import { AppTheme } from '../common/AppTheme';
import { BackupPayload, buildBackupJson, parseBackupJson } from '../common/BackupService';
import { CourseInfo } from '../domain/CourseInfo';
import { SemesterConfig } from '../domain/SemesterConfig';
import { AppLogger } from '../common/AppLogger';
import { ReminderService } from '../common/ReminderService';
import { EmptyRouteParam, RouteNames } from '../common/RouteNames';

const BACKUP_FILE_NAME: string = 'schedule-backup.json';

/**
 * 课表导入导出（FR-04）。
 * 导出：生成 JSON → 写入应用沙箱 → 同时复制到剪贴板，便于粘贴到电脑或其他应用。
 * 导入：从剪贴板读取 → 解析校验 → 预览条数 → 二次确认后整表替换（走事务）。
 */
@Component
export struct DataTransferPage {
  navStack: NavPathStack = new NavPathStack();

  @State exportPath: string = '';
  @State exportCourseCount: number = 0;
  @State isExporting: boolean = false;

  @State importRawText: string = '';
  @State importCourseCount: number = 0;
  @State hasParsed: boolean = false;
  @State importPreviewNames: string[] = [];
  @State isImporting: boolean = false;

  private async doExport(): Promise<void> {
    if (this.isExporting) {
      return;
    }
    this.isExporting = true;
    try {
      const context: common.UIAbilityContext =
        this.getUIContext().getHostContext() as common.UIAbilityContext;
      const courses: CourseInfo[] = await AppContainer.courseRepo.listAll();
      const conf: SemesterConfig = await AppContainer.settingsRepo.load(Date.now());
      const json: string = buildBackupJson(courses, conf);

      const targetPath: string = `${context.filesDir}/${BACKUP_FILE_NAME}`;
      const file: fileIo.File = fileIo.openSync(targetPath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, json);
      fileIo.closeSync(file);

      const data: pasteboard.PasteData =
        pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, json);
      await pasteboard.getSystemPasteboard().setData(data);

      this.exportPath = targetPath;
      this.exportCourseCount = courses.length;
      this.getUIContext().getPromptAction().showToast({ message: '已导出并复制到剪贴板' });
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '导出失败';
      this.getUIContext().getPromptAction().showToast({ message: `导出失败：${message}` });
      AppLogger.error(`导出失败: ${message}`);
    } finally {
      this.isExporting = false;
    }
  }

  /**
   * 解析文本并填充预览态；剪贴板与文件两个入口共用。
   */
  private applyParsedText(text: string): void {
    this.importRawText = text;
    const parsed: BackupPayload | undefined = parseBackupJson(text, AppConstants.COURSE_COLORS[0]);
    if (parsed === undefined) {
      this.hasParsed = false;
      this.importCourseCount = 0;
      this.importPreviewNames = [];
      this.getUIContext().getPromptAction().showToast({ message: '不是有效的课表备份格式' });
      return;
    }
    this.hasParsed = true;
    this.importCourseCount = parsed.courses.length;
    const names: string[] = [];
    for (let index: number = 0; index < parsed.courses.length && index < 5; index++) {
      names.push(parsed.courses[index].courseName);
    }
    this.importPreviewNames = names;
  }

  /**
   * 从文件导入：系统文件选择器挑 JSON 文件后读取。
   * 这是端侧唯一可行的「文件导入」方式——PDF 需要先在 PC 端转成 JSON，
   * 端侧解析 PDF 表格不现实（无原生 PDF 文本提取能力）。
   */
  private async pickFileAndParse(): Promise<void> {
    if (this.isImporting) {
      return;
    }
    try {
      const context: common.UIAbilityContext =
        this.getUIContext().getHostContext() as common.UIAbilityContext;
      const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const options: picker.DocumentSelectOptions = {
        maxSelectNumber: 1
      };
      const uris: string[] = await documentPicker.select(options);
      const uriCount: number = uris === undefined ? -1 : uris.length;
      AppLogger.info(`文件选择器返回 uri 数量: ${uriCount}`);
      if (uris === undefined || uris.length === 0) {
        this.getUIContext().getPromptAction().showToast({ message: '未选择文件' });
        return;
      }
      AppLogger.info(`选中文件: ${uris[0]}`);
      // picker 返回的是 file://docs/... URI，readTextSync 不支持直接读 URI，
      // 必须走 openSync 拿 fd 再 readSync。
      const pickedFile: fileIo.File = fileIo.openSync(uris[0], fileIo.OpenMode.READ_ONLY);
      const fileStat: fileIo.Stat = fileIo.statSync(pickedFile.fd);
      const rawBuffer: ArrayBuffer = new ArrayBuffer(fileStat.size);
      const readLength: number = fileIo.readSync(pickedFile.fd, rawBuffer);
      fileIo.closeSync(pickedFile);
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      const text: string = decoder.decodeToString(new Uint8Array(rawBuffer.slice(0, readLength)));
      AppLogger.info(`读取到字符数: ${text.length}`);
      this.applyParsedText(text);
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '读取文件失败';
      this.getUIContext().getPromptAction().showToast({ message: `读取失败：${message}` });
      AppLogger.error(`文件导入失败: ${message}`);
    }
  }

  private async readFromClipboard(): Promise<void> {
    try {
      const data: pasteboard.PasteData = await pasteboard.getSystemPasteboard().getData();
      // getPrimaryText 在剪贴板内容不是纯文本时可能返回 undefined，
      // 类型声明不体现这一点，必须显式兜底，否则 length 会抛错。
      const rawText: string | undefined = data.getPrimaryText() as string | undefined;
      const text: string = rawText === undefined ? '' : rawText;
      if (text.length === 0) {
        this.getUIContext().getPromptAction().showToast({ message: '剪贴板里没有文本' });
        return;
      }
      this.applyParsedText(text);
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '读取剪贴板失败';
      this.getUIContext().getPromptAction().showToast({ message: `读取失败：${message}` });
      AppLogger.error(`读取剪贴板失败: ${message}`);
    }
  }

  private confirmImport(): void {
    if (!this.hasParsed) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: '确认导入',
      message: `将用备份中的 ${this.importCourseCount} 门课程替换当前全部课程，且不可撤销。`,
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '确定导入',
        fontColor: $r('app.color.brand_primary'),
        action: (): void => {
          this.performImport();
        }
      }
    });
  }

  private async performImport(): Promise<void> {
    if (this.isImporting) {
      return;
    }
    this.isImporting = true;
    try {
      const parsed: BackupPayload | undefined =
        parseBackupJson(this.importRawText, AppConstants.COURSE_COLORS[0]);
      if (parsed === undefined) {
        this.getUIContext().getPromptAction().showToast({ message: '备份内容已失效，请重新读取' });
        return;
      }
      // 导入会整表替换课程，先清掉旧课表遗留的提醒，避免残留占满配额
      await ReminderService.purgeBeforeImport();
      await AppContainer.courseRepo.replaceAll(parsed.courses);

      const nextConf: SemesterConfig = await AppContainer.settingsRepo.load(Date.now());
      nextConf.semesterName = parsed.semesterName;
      nextConf.startDateMs = parsed.startDateMs;
      nextConf.totalWeeks = parsed.totalWeeks;
      await AppContainer.settingsRepo.save(nextConf);

      AppContainer.notifyAfterPop();
      ReminderService.rebuildFromStorage();
      this.getUIContext().getPromptAction().showToast({
        message: `已导入 ${parsed.courses.length} 门课程`
      });
      this.hasParsed = false;
      this.importPreviewNames = [];
      this.importCourseCount = 0;
      this.navStack.pop();
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '导入失败';
      this.getUIContext().getPromptAction().showToast({ message: `导入失败，已回滚：${message}` });
      AppLogger.error(`导入失败: ${message}`);
    } finally {
      this.isImporting = false;
    }
  }

  @Builder
  ExportSection() {
    Column({ space: AppTheme.SPACE_MD }) {
      Text('导出课表')
        .fontSize(AppTheme.FONT_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
      Text('把当前课程与学期配置打包成 JSON，写入应用目录并复制到剪贴板，可粘贴保存到电脑做备份。')
        .fontSize(AppTheme.FONT_CAPTION)
        .fontColor($r('app.color.text_secondary'))
        .lineHeight(18)
        .width('100%')

      Button(this.isExporting ? '导出中…' : '导出并复制')
        .width('100%')
        .height(AppTheme.TOUCH_MIN)
        .fontSize(AppTheme.FONT_SMALL)
        .fontColor(Color.White)
        .backgroundColor($r('app.color.brand_primary'))
        .borderRadius(AppTheme.RADIUS_MD)
        .enabled(!this.isExporting)
        .onClick((): void => {
          this.doExport();
        })

      if (this.exportPath.length > 0) {
        Column({ space: 4 }) {
          Text(`已导出 ${this.exportCourseCount} 门课程`)
            .fontSize(AppTheme.FONT_CAPTION)
            .fontColor($r('app.color.success'))
          Text(`文件：${this.exportPath}`)
            .fontSize(10)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
        }
        .width('100%')
        .padding(AppTheme.SPACE_SM)
        .backgroundColor($r('app.color.bg_subtle'))
        .borderRadius(AppTheme.RADIUS_SM)
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .padding(AppTheme.SPACE_LG)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_LG)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ImportSection() {
    Column({ space: AppTheme.SPACE_MD }) {
      Text('导入课表')
        .fontSize(AppTheme.FONT_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
      Text('可直接登录教务系统自动抓取，也可选择 JSON 备份文件或读取剪贴板。导入会替换当前全部课程，确认前不会写入。')
        .fontSize(AppTheme.FONT_CAPTION)
        .fontColor($r('app.color.text_secondary'))
        .lineHeight(18)
        .width('100%')

      Button('从教务系统导入')
        .width('100%')
        .height(AppTheme.TOUCH_MIN)
        .fontSize(AppTheme.FONT_SMALL)
        .fontColor($r('app.color.brand_primary'))
        .backgroundColor($r('app.color.brand_soft'))
        .borderRadius(AppTheme.RADIUS_MD)
        .onClick((): void => {
          const param: EmptyRouteParam = { from: 'data-transfer' };
          this.navStack.pushPath({ name: RouteNames.ZF_IMPORT, param: param });
        })

      Button('选择 JSON 文件')
        .width('100%')
        .height(AppTheme.TOUCH_MIN)
        .fontSize(AppTheme.FONT_SMALL)
        .fontColor(Color.White)
        .backgroundColor($r('app.color.brand_primary'))
        .borderRadius(AppTheme.RADIUS_MD)
        .onClick((): void => {
          this.pickFileAndParse();
        })

      Button('读取剪贴板')
        .width('100%')
        .height(AppTheme.TOUCH_MIN)
        .fontSize(AppTheme.FONT_SMALL)
        .fontColor($r('app.color.text_primary'))
        .backgroundColor($r('app.color.bg_subtle'))
        .borderRadius(AppTheme.RADIUS_MD)
        .onClick((): void => {
          this.readFromClipboard();
        })

      if (this.hasParsed) {
        Column({ space: 4 }) {
          Text(`识别到 ${this.importCourseCount} 门课程`)
            .fontSize(AppTheme.FONT_SMALL)
            .fontColor($r('app.color.success'))
          ForEach(this.importPreviewNames, (nameItem: string, nameIndex: number) => {
            Text(`· ${nameItem}`)
              .fontSize(AppTheme.FONT_CAPTION)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }, (nameItem: string, nameIndex: number): string => `pv_${nameIndex}`)
          if (this.importCourseCount > this.importPreviewNames.length) {
            Text(`…等共 ${this.importCourseCount} 门`)
              .fontSize(AppTheme.FONT_CAPTION)
              .fontColor($r('app.color.text_tertiary'))
          }
        }
        .width('100%')
        .padding(AppTheme.SPACE_SM)
        .backgroundColor($r('app.color.bg_subtle'))
        .borderRadius(AppTheme.RADIUS_SM)
        .alignItems(HorizontalAlign.Start)

        Button(this.isImporting ? '导入中…' : '确认导入')
          .width('100%')
          .height(AppTheme.TOUCH_MIN)
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor(Color.White)
          .backgroundColor($r('app.color.brand_primary'))
          .borderRadius(AppTheme.RADIUS_MD)
          .enabled(!this.isImporting)
          .onClick((): void => {
            this.confirmImport();
          })
      }
    }
    .width('100%')
    .padding(AppTheme.SPACE_LG)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_LG)
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    NavDestination() {
      Scroll() {
        Column({ space: AppTheme.SPACE_MD }) {
          this.ExportSection()
          this.ImportSection()

          Text('说明：本应用不解析 xlsx 文件，备份格式为 JSON，字段与导出结构一一对应。')
            .fontSize(AppTheme.FONT_CAPTION)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .padding({ top: AppTheme.SPACE_SM })
        }
        .width('100%')
        .padding(AppTheme.SPACE_LG)
      }
      .width('100%')
      .height('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .title('导入与导出')
    .backgroundColor($r('app.color.bg_page'))
    // 离开本页时再补一次通知：此时课表页即将重新可见，能可靠收到并重载
    .onDisAppear((): void => {
      AppContainer.notifyScheduleChanged();
    })
  }
}
