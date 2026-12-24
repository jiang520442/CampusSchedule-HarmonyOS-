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
import { CampusTaskItem } from '../domain/CampusTaskItem';
import { GradeRecord } from '../domain/GradeRecord';
import { SemesterConfig } from '../domain/SemesterConfig';
import { formatDateMs } from '../domain/ScheduleRules';
import {
  gradeAttemptNote,
  gradeLevelLabel,
  gradeLevelOf,
  gradeScoreDisplay
} from '../domain/GradeRules';
import { AppLogger } from '../common/AppLogger';
import { ReminderService } from '../common/ReminderService';
import { EmptyRouteParam, RouteNames } from '../common/RouteNames';
import { HmButton, HmIcon } from '../components/HmNative';

const BACKUP_FILE_NAME: string = 'schedule-backup.json';

/**
 * 导入与导出（FR-04，统一备份）。
 * 导出：课表 + 事项 + 成绩 + 学期配置打包成一份 JSON，写入应用沙箱并复制到剪贴板。
 * 导入：文件选择器 / 剪贴板 → 自动识别完整备份、仅课表或仅成绩 JSON →
 * 预览包含的部分 → 二次确认 → 按文件实际包含的部分分别整表替换。
 */
@Component
export struct DataTransferPage {
  navStack: NavPathStack = new NavPathStack();

  @State exportPath: string = '';
  @State exportCourseCount: number = 0;
  @State exportTaskCount: number = 0;
  @State exportGradeCount: number = 0;
  @State isExporting: boolean = false;

  @State importRawText: string = '';
  @State hasParsed: boolean = false;
  @State hasCourses: boolean = false;
  @State courseCount: number = 0;
  @State coursePreviewNames: string[] = [];
  @State hasTasks: boolean = false;
  @State taskCount: number = 0;
  @State hasGrades: boolean = false;
  @State gradeCount: number = 0;
  @State gradePreviewLines: string[] = [];
  @State configSummary: string = '';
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
      const tasks: CampusTaskItem[] = await AppContainer.taskRepo.listAll();
      const grades: GradeRecord[] = await AppContainer.gradeRepo.listAll();
      const conf: SemesterConfig = await AppContainer.settingsRepo.load(Date.now());
      const json: string = buildBackupJson(courses, tasks, grades, conf);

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
      this.exportTaskCount = tasks.length;
      this.exportGradeCount = grades.length;
      this.getUIContext().getPromptAction().showToast({ message: '已导出并复制到剪贴板' });
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '导出失败';
      this.getUIContext().getPromptAction().showToast({ message: `导出失败：${message}` });
      AppLogger.error(`导出失败: ${message}`);
    } finally {
      this.isExporting = false;
    }
  }

  private resetParsedState(): void {
    this.hasParsed = false;
    this.hasCourses = false;
    this.courseCount = 0;
    this.coursePreviewNames = [];
    this.hasTasks = false;
    this.taskCount = 0;
    this.hasGrades = false;
    this.gradeCount = 0;
    this.gradePreviewLines = [];
    this.configSummary = '';
  }

  /**
   * 解析文本并填充预览态；剪贴板与文件两个入口共用。
   * 解析结果按 JSON 实际包含的字段决定要替换的部分。
   */
  private applyParsedText(text: string): void {
    this.importRawText = text;
    const parsed: BackupPayload | undefined = parseBackupJson(text, AppConstants.COURSE_COLORS[0]);
    if (parsed === undefined) {
      this.resetParsedState();
      this.getUIContext().getPromptAction().showToast({
        message: '不是有效的备份格式：需包含 courses / tasks / grades 中至少一个字段'
      });
      return;
    }
    this.hasParsed = true;

    if (parsed.courses !== null) {
      this.hasCourses = true;
      this.courseCount = parsed.courses.length;
      const names: string[] = [];
      for (let index: number = 0; index < parsed.courses.length && index < 5; index++) {
        names.push(parsed.courses[index].courseName);
      }
      this.coursePreviewNames = names;
    } else {
      this.hasCourses = false;
      this.courseCount = 0;
      this.coursePreviewNames = [];
    }

    if (parsed.tasks !== null) {
      this.hasTasks = true;
      this.taskCount = parsed.tasks.length;
    } else {
      this.hasTasks = false;
      this.taskCount = 0;
    }

    if (parsed.grades !== null) {
      this.hasGrades = true;
      this.gradeCount = parsed.grades.length;
      const lines: string[] = [];
      for (let index: number = 0; index < parsed.grades.length && index < 5; index++) {
        const grade: GradeRecord = parsed.grades[index];
        const note: string = gradeAttemptNote(grade);
        const noteText: string = note.length > 0 ? `（${note}）` : '';
        lines.push(`${grade.courseName} ${gradeScoreDisplay(grade)}［${gradeLevelLabel(gradeLevelOf(grade))}］${noteText}`);
      }
      this.gradePreviewLines = lines;
    } else {
      this.hasGrades = false;
      this.gradeCount = 0;
      this.gradePreviewLines = [];
    }

    const configParts: string[] = [];
    if (parsed.semesterName !== null) {
      configParts.push(`学期：${parsed.semesterName}`);
    }
    if (parsed.startDateMs !== null) {
      configParts.push(`开学 ${formatDateMs(parsed.startDateMs)}`);
    }
    if (parsed.totalWeeks !== null) {
      configParts.push(`共 ${parsed.totalWeeks} 周`);
    }
    this.configSummary = configParts.join(' · ');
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

  // ---------- 预览文案 ----------

  private summaryPartsText(): string {
    const parts: string[] = [];
    if (this.hasCourses) {
      parts.push(`${this.courseCount} 门课程`);
    }
    if (this.hasTasks) {
      parts.push(`${this.taskCount} 个事项`);
    }
    if (this.hasGrades) {
      parts.push(`${this.gradeCount} 条成绩`);
    }
    return parts.join('、');
  }

  private importButtonLabel(): string {
    if (this.hasCourses && this.hasGrades) {
      return '确认导入课表与成绩';
    }
    if (this.hasCourses) {
      return '确认导入课表';
    }
    if (this.hasGrades) {
      return '确认导入成绩';
    }
    return '确认导入事项';
  }

  private buildConfirmMessage(): string {
    let message: string = `将用备份中的 ${this.summaryPartsText()} 替换本机对应数据`;
    if (this.hasCourses && this.configSummary.length > 0) {
      message += '，并覆盖学期配置（学期名称、开学日、总周数）';
    }
    if (this.hasCourses && !this.hasTasks) {
      message += '；本文件不含事项，现有事项保持不变';
    }
    if (this.hasGrades && !this.hasCourses) {
      message += '；不影响课程、事项与学期配置';
    }
    if (this.hasTasks && !this.hasCourses && !this.hasGrades) {
      message += '；不影响课程、成绩与学期配置';
    }
    message += '。此操作不可撤销。';
    return message;
  }

  private confirmImport(): void {
    if (!this.hasParsed) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: '确认导入',
      message: this.buildConfirmMessage(),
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
      if (parsed.courses === null && parsed.tasks === null && parsed.grades === null) {
        this.getUIContext().getPromptAction().showToast({ message: '备份中没有可导入的数据' });
        return;
      }

      // 只有包含课表部分时才清理旧提醒
      if (parsed.courses !== null) {
        await ReminderService.purgeBeforeImport();
        await AppContainer.courseRepo.replaceAll(parsed.courses);
      }
      if (parsed.tasks !== null) {
        await AppContainer.taskRepo.replaceAll(parsed.tasks);
      }
      if (parsed.grades !== null) {
        await AppContainer.gradeRepo.replaceAll(parsed.grades);
      }

      // 仅当导入内容包含课表时更新学期配置（纯成绩/纯事项 JSON 不改配置、不重排提醒）
      if (parsed.courses !== null) {
        const nextConf: SemesterConfig = await AppContainer.settingsRepo.load(Date.now());
        if (parsed.semesterName !== null) {
          nextConf.semesterName = parsed.semesterName;
        }
        if (parsed.startDateMs !== null) {
          nextConf.startDateMs = parsed.startDateMs;
        }
        if (parsed.totalWeeks !== null) {
          nextConf.totalWeeks = parsed.totalWeeks;
        }
        await AppContainer.settingsRepo.save(nextConf);
      }

      AppContainer.notifyAfterPop();
      if (parsed.courses !== null) {
        ReminderService.rebuildFromStorage();
      }
      this.getUIContext().getPromptAction().showToast({
        message: `已导入 ${this.summaryPartsText()}`
      });
      this.resetParsedState();
      this.navStack.pop();
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '导入失败';
      this.getUIContext().getPromptAction().showToast({ message: `导入失败：${message}` });
      AppLogger.error(`导入失败: ${message}`);
    } finally {
      this.isImporting = false;
    }
  }

  @Builder
  ExportSection() {
    Column({ space: AppTheme.SPACE_MD }) {
      Row({ space: AppTheme.SPACE_MD }) {
        Column() {
          HmIcon({
            iconKind: 'calendar',
            iconSizeValue: 22,
            iconColorValue: $r('app.color.brand_primary')
          })
        }
        .width(42)
        .height(42)
        .borderRadius(12)
        .backgroundColor($r('app.color.brand_soft'))
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)

        Column({ space: 4 }) {
          Text('导出全部数据')
            .fontSize(AppTheme.FONT_LIST_TITLE)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          Text('把课表、事项、成绩与学期配置打包成一份 JSON，写入应用目录并复制到剪贴板，可粘贴保存到电脑做备份。')
            .fontSize(AppTheme.FONT_CAPTION)
            .fontColor($r('app.color.text_secondary'))
            .lineHeight(18)
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      HmButton({
        labelText: this.isExporting ? '导出中…' : '导出并复制到剪贴板',
        btnVariant: 'primary',
        leadingIcon: 'check',
        btnEnabled: !this.isExporting,
        onAction: (): void => {
          this.doExport();
        }
      })

      if (this.exportPath.length > 0) {
        Row({ space: AppTheme.SPACE_SM }) {
          HmIcon({
            iconKind: 'check_circle',
            iconSizeValue: 20,
            iconColorValue: $r('app.color.success')
          })
          Column({ space: 4 }) {
            Text(`已导出 ${this.exportCourseCount} 门课程、${this.exportTaskCount} 个事项、${this.exportGradeCount} 条成绩`)
              .fontSize(AppTheme.FONT_SMALL)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.success'))
              .width('100%')
            Text(`文件：${this.exportPath}`)
              .fontSize(10)
              .fontColor($r('app.color.text_tertiary'))
              .maxLines(3)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding(AppTheme.SPACE_MD)
        .backgroundColor($r('app.color.success_soft'))
        .borderRadius(AppTheme.RADIUS_MD)
        .alignItems(VerticalAlign.Top)
      }
    }
    .width('100%')
    .padding(AppTheme.CARD_PADDING)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_LG)
    .border({ width: 1, color: $r('app.color.border_subtle') })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ImportSection() {
    Column({ space: AppTheme.SPACE_MD }) {
      Text('导入课表 / 成绩')
        .fontSize(AppTheme.FONT_LIST_TITLE)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
      Text('可直接登录教务系统自动抓取课表与各学期成绩，也可选择 JSON 备份文件或读取剪贴板。导入自动识别文件包含课表、事项或成绩，并按内容分别替换；确认前不会写入。')
        .fontSize(AppTheme.FONT_CAPTION)
        .fontColor($r('app.color.text_secondary'))
        .lineHeight(19)
        .width('100%')

      HmButton({
        labelText: '从教务系统导入',
        btnVariant: 'tonal',
        leadingIcon: 'calendar_plus',
        onAction: (): void => {
          const param: EmptyRouteParam = { from: 'data-transfer' };
          this.navStack.pushPath({ name: RouteNames.ZF_IMPORT, param: param });
        }
      })

      HmButton({
        labelText: '选择 JSON 文件',
        btnVariant: 'primary',
        leadingIcon: 'doc',
        onAction: (): void => {
          this.pickFileAndParse();
        }
      })

      HmButton({
        labelText: '读取剪贴板',
        btnVariant: 'neutral',
        onAction: (): void => {
          this.readFromClipboard();
        }
      })

      if (this.hasParsed) {
        Column({ space: 6 }) {
          Row({ space: 6 }) {
            HmIcon({
              iconKind: 'check_circle',
              iconSizeValue: 18,
              iconColorValue: $r('app.color.success')
            })
            Text(`识别到 ${this.summaryPartsText()}`)
              .fontSize(AppTheme.FONT_SMALL)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.success'))
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          if (this.configSummary.length > 0) {
            Text(this.configSummary)
              .fontSize(AppTheme.FONT_CAPTION)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
          }

          if (this.hasCourses) {
            if (this.courseCount === 0) {
              Text('· 课表为空（导入后将清空当前课程）')
                .fontSize(AppTheme.FONT_CAPTION)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
            } else {
              ForEach(this.coursePreviewNames, (nameItem: string, nameIndex: number) => {
                Text(`· ${nameItem}`)
                  .fontSize(AppTheme.FONT_CAPTION)
                  .fontColor($r('app.color.text_secondary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
              }, (nameItem: string, nameIndex: number): string => `pv_${nameIndex}_${nameItem}`)
              if (this.courseCount > this.coursePreviewNames.length) {
                Text(`…等共 ${this.courseCount} 门课程`)
                  .fontSize(AppTheme.FONT_CAPTION)
                  .fontColor($r('app.color.text_tertiary'))
                  .width('100%')
              }
            }
            if (!this.hasTasks) {
              Text('事项：本文件不含事项字段，导入时保留本机事项')
                .fontSize(10)
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
            }
          }

          if (this.hasTasks) {
            Text(`· ${this.taskCount} 个事项`)
              .fontSize(AppTheme.FONT_CAPTION)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
          }

          if (this.hasGrades) {
            if (this.gradeCount === 0) {
              Text('· 成绩为空（导入后将清空当前成绩）')
                .fontSize(AppTheme.FONT_CAPTION)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
            } else {
              ForEach(this.gradePreviewLines, (lineText: string, lineIndex: number) => {
                Text(`· ${lineText}`)
                  .fontSize(AppTheme.FONT_CAPTION)
                  .fontColor($r('app.color.text_secondary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
              }, (lineText: string, lineIndex: number): string => `gp_${lineIndex}_${lineText}`)
              if (this.gradeCount > this.gradePreviewLines.length) {
                Text(`…等共 ${this.gradeCount} 条成绩`)
                  .fontSize(AppTheme.FONT_CAPTION)
                  .fontColor($r('app.color.text_tertiary'))
                  .width('100%')
              }
            }
          }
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
            this.confirmImport();
          }
        })
      }
    }
    .width('100%')
    .padding(AppTheme.CARD_PADDING)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_LG)
    .border({ width: 1, color: $r('app.color.border_subtle') })
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    NavDestination() {
      Scroll() {
        Column({ space: AppTheme.SPACE_LG }) {
          this.ExportSection()
          this.ImportSection()

          Text('说明：导出的 JSON 是一份完整备份，包含 courses（课表）、tasks（事项）、grades（成绩）以及学期配置。导入时自动识别文件内容：只有课表 → 只导入课表与配置；只有成绩 → 只导入成绩；两者都有 → 全部导入；文件缺少的部分保持本机数据不变；兼容旧版课表备份与单独成绩 JSON。本应用不解析 xlsx，PDF 课表需先在电脑端转成 JSON 再导入。')
            .fontSize(AppTheme.FONT_CAPTION)
            .fontColor($r('app.color.text_secondary'))
            .lineHeight(19)
            .width('100%')
            .padding(AppTheme.SPACE_MD)
            .backgroundColor($r('app.color.bg_grouped'))
            .borderRadius(AppTheme.RADIUS_MD)
        }
        .width('100%')
        .padding(AppTheme.PAGE_HORIZONTAL)
      }
      .width('100%')
      .height('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .title('导入与导出', { backgroundColor: $r('app.color.bg_page') })
    .backgroundColor($r('app.color.bg_page'))
    // 离开本页时再补一次通知：此时课表页即将重新可见，能可靠收到并重载
    .onDisAppear((): void => {
      AppContainer.notifyScheduleChanged();
    })
  }
}
