import { AppContainer } from '../common/AppContainer';
import { AppTheme } from '../common/AppTheme';
import { AppLogger } from '../common/AppLogger';
import { RouteNames, EmptyRouteParam } from '../common/RouteNames';
import { GradeLevel, GradeRecord } from '../domain/GradeRecord';
import {
  buildGradeTermTabs,
  buildGradeYearSections,
  filterGradesByLevel,
  formatGradeNumber,
  gradeAttemptNote,
  gradeAverageScore,
  gradeEffectiveOf,
  gradeLevelLabel,
  gradeLevelOf,
  gradeScoreDisplay,
  gradeTotalCredits,
  GradeTermTab,
  GradeYearSection,
  resolveGradeCurrentTerm
} from '../domain/GradeRules';
import { SemesterConfig, createDefaultSemester } from '../domain/SemesterConfig';
import { AppConstants } from '../common/AppConstants';
import { CampusLoadingView, CampusErrorView } from '../components/StateViews';

const GRADE_FILTER_LABELS: string[] = ['全部', '优秀', '良好', '不及格', '未评定'];
const GRADE_FILTER_LEVELS: string[] = [
  '', GradeLevel.EXCELLENT, GradeLevel.GOOD, GradeLevel.FAIL, GradeLevel.UNKNOWN
];

/**
 * 成绩页。
 * 学年折叠面板（新到旧，折叠单行 + 展开学期胶囊）+ 学期汇总 + 等级筛选 + 成绩卡片。
 * 当前学期即使没有成绩也始终显示在最前，便于查看空态并跳转导入。
 */
@Component
export struct GradesPage {
  navStack: NavPathStack = new NavPathStack();

  @State isLoading: boolean = true;
  @State errorMessage: string = '';
  @State gradeList: GradeRecord[] = [];
  @State semesterConf: SemesterConfig = createDefaultSemester(Date.now(),
    AppConstants.DEFAULT_SEMESTER_NAME, AppConstants.DEFAULT_TOTAL_WEEKS,
    AppConstants.DEFAULT_REMIND_AHEAD);
  @State termTabs: GradeTermTab[] = [];
  @State yearSections: GradeYearSection[] = [];
  @State selectedTermKey: string = '';
  @State expandedYear: string = '';
  @State filterIndex: number = 0;
  @State activeTermLabel: string = '';
  @State activeTermShortLabel: string = '';
  @State activeTermIsCurrent: boolean = false;
  @State activeTermGrades: GradeRecord[] = [];
  @State filteredGrades: GradeRecord[] = [];
  @State totalTermCount: number = 0;

  private hasLoaded: boolean = false;

  private async loadGrades(): Promise<void> {
    if (!this.hasLoaded) {
      this.isLoading = true;
    }
    try {
      const nowMs: number = Date.now();
      const conf: SemesterConfig = await AppContainer.settingsRepo.load(nowMs);
      const list: GradeRecord[] = await AppContainer.gradeRepo.listAll();
      this.semesterConf = conf;
      this.gradeList = list;
      this.errorMessage = '';
      this.hasLoaded = true;
      this.rebuildDerived();
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '读取成绩失败';
      this.errorMessage = message;
      AppLogger.error(`成绩页加载失败: ${message}`);
    } finally {
      this.isLoading = false;
    }
  }

  /** 重新计算学期列表、学年分组、当前选中学期与等级筛选结果 */
  private rebuildDerived(): void {
    const current = resolveGradeCurrentTerm(this.semesterConf.startDateMs, Date.now());
    const tabs: GradeTermTab[] = buildGradeTermTabs(this.gradeList, current);
    this.termTabs = tabs;
    this.totalTermCount = tabs.length;

    let active: GradeTermTab | undefined = undefined;
    for (let index: number = 0; index < tabs.length; index++) {
      if (tabs[index].key === this.selectedTermKey) {
        active = tabs[index];
        break;
      }
    }
    if (active === undefined) {
      for (let index: number = 0; index < tabs.length; index++) {
        if (tabs[index].isCurrent) {
          active = tabs[index];
          break;
        }
      }
    }
    if (active === undefined) {
      active = tabs[0];
    }
    const activeTerm: GradeTermTab = active;
    this.selectedTermKey = activeTerm.key;
    this.activeTermLabel = activeTerm.label;
    this.activeTermShortLabel = activeTerm.shortLabel;
    this.activeTermIsCurrent = activeTerm.isCurrent;
    this.activeTermGrades = activeTerm.grades;

    const sections: GradeYearSection[] = buildGradeYearSections(tabs);
    this.yearSections = sections;
    let yearStillExists: boolean = false;
    for (let index: number = 0; index < sections.length; index++) {
      if (sections[index].yearLabel === this.expandedYear) {
        yearStillExists = true;
        break;
      }
    }
    if (!yearStillExists) {
      this.expandedYear = activeTerm.yearLabel;
    }

    const levelKey: string = GRADE_FILTER_LEVELS[this.filterIndex];
    this.filteredGrades = filterGradesByLevel(this.activeTermGrades, levelKey);
  }

  private selectTerm(section: GradeYearSection, term: GradeTermTab): void {
    this.selectedTermKey = term.key;
    this.filterIndex = 0;
    this.expandedYear = section.yearLabel;
    this.rebuildDerived();
  }

  private toggleYear(yearLabel: string): void {
    this.expandedYear = this.expandedYear === yearLabel ? '' : yearLabel;
  }

  private applyFilter(nextIndex: number): void {
    this.filterIndex = nextIndex;
    this.filteredGrades = filterGradesByLevel(this.activeTermGrades, GRADE_FILTER_LEVELS[nextIndex]);
  }

  private openImport(): void {
    const param: EmptyRouteParam = { from: 'grades' };
    this.navStack.pushPath({ name: RouteNames.DATA_TRANSFER, param: param });
  }

  // ---------- 展示辅助（避免在 build()/@Builder 内声明局部变量） ----------

  private sectionHasActive(section: GradeYearSection): boolean {
    for (let index: number = 0; index < section.terms.length; index++) {
      if (section.terms[index].key === this.selectedTermKey) {
        return true;
      }
    }
    return false;
  }

  private sectionSummaryText(): string {
    if (this.activeTermGrades.length === 0) {
      return '暂无成绩';
    }
    return `${this.activeTermGrades.length} 门`;
  }

  private averageText(): string {
    const average: number = gradeAverageScore(this.activeTermGrades);
    return average >= 0 ? formatGradeNumber(average) : '--';
  }

  private totalCreditsText(): string {
    return formatGradeNumber(gradeTotalCredits(this.activeTermGrades));
  }

  private countLevel(levelKey: string): number {
    let count: number = 0;
    for (let index: number = 0; index < this.activeTermGrades.length; index++) {
      if (gradeLevelOf(this.activeTermGrades[index]) === levelKey) {
        count += 1;
      }
    }
    return count;
  }

  private emptyTermTitle(): string {
    if (this.activeTermIsCurrent && this.gradeList.length === 0) {
      return '本学期成绩尚未公布';
    }
    if (this.activeTermIsCurrent) {
      return '本学期暂无成绩';
    }
    return '该学期暂无成绩记录';
  }

  private emptyTermDesc(): string {
    if (this.activeTermIsCurrent && this.gradeList.length === 0) {
      return '成绩发布后在「导入与导出」重新登录教务抓取即可；也可以展开上方往年学年查看历史成绩。';
    }
    if (this.activeTermIsCurrent) {
      return '可展开上方其他学年查看往期学期成绩，或重新抓取教务成绩。';
    }
    return '可展开上方其他学年查看其他学期成绩，或重新抓取教务成绩。';
  }

  // ---------- 成绩卡片字段 ----------

  private scoreOf(item: GradeRecord): string {
    return gradeScoreDisplay(item);
  }

  private levelOf(item: GradeRecord): string {
    return gradeEffectiveOf(item).level;
  }

  private levelNameOf(item: GradeRecord): string {
    return gradeLevelLabel(gradeEffectiveOf(item).level);
  }

  private sourceOf(item: GradeRecord): string {
    return gradeEffectiveOf(item).source;
  }

  private attemptNoteOf(item: GradeRecord): string {
    return gradeAttemptNote(item);
  }

  private levelBgOf(level: string): Resource {
    if (level === GradeLevel.EXCELLENT) {
      return $r('app.color.grade_excellent_bg');
    }
    if (level === GradeLevel.GOOD) {
      return $r('app.color.grade_good_bg');
    }
    if (level === GradeLevel.FAIL) {
      return $r('app.color.grade_fail_bg');
    }
    return $r('app.color.grade_unknown_bg');
  }

  private levelFgOf(level: string): Resource {
    if (level === GradeLevel.EXCELLENT) {
      return $r('app.color.grade_excellent_fg');
    }
    if (level === GradeLevel.GOOD) {
      return $r('app.color.grade_good_fg');
    }
    if (level === GradeLevel.FAIL) {
      return $r('app.color.grade_fail_fg');
    }
    return $r('app.color.grade_unknown_fg');
  }

  private metaTextOf(item: GradeRecord): string {
    const parts: string[] = [];
    if (item.credit >= 0) {
      parts.push(`学分 ${formatGradeNumber(item.credit)}`);
    }
    if (item.gradePoint >= 0) {
      parts.push(`绩点 ${formatGradeNumber(item.gradePoint)}`);
    }
    if (item.courseNature.trim().length > 0) {
      parts.push(item.courseNature.trim());
    }
    return parts.join(' · ');
  }

  private detailTextOf(item: GradeRecord): string {
    const parts: string[] = [];
    if (item.courseCode.trim().length > 0) {
      parts.push(item.courseCode.trim());
    }
    if (item.teachingClass.trim().length > 0) {
      parts.push(item.teachingClass.trim());
    }
    return parts.join(' · ');
  }

  private scoreFontSize(score: string): number {
    return score.length <= 4 ? 17 : 12;
  }

  // ---------- UI ----------

  @Builder
  YearPanel(section: GradeYearSection) {
    Column() {
      Row() {
        Row() {
          Text(section.yearLabel)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.sectionHasActive(section)
              ? $r('app.color.brand_primary')
              : $r('app.color.text_primary'))
            .maxLines(1)
          if (this.sectionHasActive(section)) {
            Text(`· ${this.activeTermShortLabel} · ${this.sectionSummaryText()}`)
              .fontSize(AppTheme.FONT_CAPTION)
              .fontColor($r('app.color.brand_primary'))
              .opacity(0.75)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ left: 6 })
              .layoutWeight(1)
          }
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)

        Text(this.expandedYear === section.yearLabel ? '收起 ▴' : '展开 ▾')
          .fontSize(AppTheme.FONT_CAPTION)
          .fontColor(this.sectionHasActive(section)
            ? $r('app.color.brand_primary')
            : $r('app.color.text_secondary'))
      }
      .width('100%')
      .padding({ left: AppTheme.SPACE_MD, right: AppTheme.SPACE_MD, top: 7, bottom: 7 })
      .alignItems(VerticalAlign.Center)
      .onClick((): void => {
        this.toggleYear(section.yearLabel);
      })

      if (this.expandedYear === section.yearLabel) {
        Scroll() {
          Row({ space: 6 }) {
            ForEach(section.terms, (term: GradeTermTab) => {
              Text(term.grades.length === 0 ? `${term.shortLabel} · 暂无` : `${term.shortLabel} · ${term.grades.length}`)
                .fontSize(12)
                .fontWeight(term.key === this.selectedTermKey ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(term.key === this.selectedTermKey
                  ? Color.White
                  : $r('app.color.text_secondary'))
                .backgroundColor(term.key === this.selectedTermKey
                  ? $r('app.color.brand_primary')
                  : $r('app.color.bg_card'))
                .border({
                  width: 1,
                  color: term.key === this.selectedTermKey
                    ? $r('app.color.brand_primary')
                    : $r('app.color.divider')
                })
                .borderRadius(AppTheme.RADIUS_PILL)
                .padding({ left: 12, right: 12, top: 5, bottom: 5 })
                .maxLines(1)
                .onClick((): void => {
                  this.selectTerm(section, term);
                })
            }, (term: GradeTermTab): string =>
              `term_${section.yearLabel}_${term.key}_${term.grades.length}_${term.key === this.selectedTermKey ? 1 : 0}`)
          }
          .padding({ left: 6, right: 6, top: 3, bottom: 6 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
      }
    }
    .width('100%')
    .backgroundColor(this.sectionHasActive(section)
      ? $r('app.color.brand_soft')
      : $r('app.color.bg_card'))
    .borderRadius(AppTheme.RADIUS_MD)
    .border({
      width: 1,
      color: this.sectionHasActive(section)
        ? $r('app.color.brand_primary')
        : $r('app.color.divider')
    })
    .margin({ bottom: 4 })
  }

  @Builder
  SummaryCard() {
    Column() {
      Row() {
        Column() {
          Text('平均分')
            .fontSize(12)
            .fontColor(Color.White)
            .opacity(0.86)
          Row() {
            Text(this.averageText())
              .fontSize(38)
              .fontWeight(FontWeight.Bold)
              .fontColor(Color.White)
            if (this.averageText() !== '--') {
              Text('分')
                .fontSize(13)
                .fontColor(Color.White)
                .opacity(0.88)
                .margin({ left: 4, bottom: 6 })
            }
          }
          .alignItems(VerticalAlign.Bottom)
          Text(this.activeTermLabel)
            .fontSize(12)
            .fontColor(Color.White)
            .opacity(0.86)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Column() {
          Text(`${this.activeTermGrades.length} 门课程`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .backgroundColor('#33FFFFFF')
            .borderRadius(AppTheme.RADIUS_PILL)
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          Text(`总学分 ${this.totalCreditsText()}`)
            .fontSize(12)
            .fontColor(Color.White)
            .opacity(0.88)
            .margin({ top: 8 })
        }
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Row() {
        Column() {
          Text(`${this.countLevel(GradeLevel.EXCELLENT)}`)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
          Text('优秀')
            .fontSize(11)
            .fontColor(Color.White)
            .opacity(0.85)
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        Column() {
          Text(`${this.countLevel(GradeLevel.GOOD)}`)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
          Text('良好')
            .fontSize(11)
            .fontColor(Color.White)
            .opacity(0.85)
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        Column() {
          Text(`${this.countLevel(GradeLevel.FAIL)}`)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
          Text('不及格')
            .fontSize(11)
            .fontColor(Color.White)
            .opacity(0.85)
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        Column() {
          Text(`${this.countLevel(GradeLevel.UNKNOWN)}`)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
          Text('未评定')
            .fontSize(11)
            .fontColor(Color.White)
            .opacity(0.85)
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .margin({ top: 14 })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 18, bottom: 18 })
    .backgroundColor($r('app.color.brand_primary'))
    .borderRadius(22)
  }

  @Builder
  FilterBar() {
    Row({ space: 6 }) {
      ForEach(GRADE_FILTER_LABELS, (filterLabel: string, filterPos: number) => {
        Text(filterLabel)
          .fontSize(12)
          .fontWeight(this.filterIndex === filterPos ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.filterIndex === filterPos
            ? Color.White
            : $r('app.color.text_secondary'))
          .backgroundColor(this.filterIndex === filterPos
            ? $r('app.color.brand_primary')
            : $r('app.color.bg_subtle'))
          .borderRadius(AppTheme.RADIUS_PILL)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .onClick((): void => {
            this.applyFilter(filterPos);
          })
      }, (filterLabel: string, filterPos: number): string =>
        `gf_${filterPos}_${this.filterIndex === filterPos ? 1 : 0}`)
    }
    .width('100%')
  }

  @Builder
  GradeCard(item: GradeRecord) {
    Row() {
      Column() {
        Text(this.scoreOf(item))
          .fontSize(this.scoreFontSize(this.scoreOf(item)))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.levelFgOf(this.levelOf(item)))
          .maxLines(1)
      }
      .width(58)
      .height(52)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.levelBgOf(this.levelOf(item)))
      .borderRadius(16)

      Column() {
        Text(item.courseName)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        if (this.scoreOf(item) !== this.levelNameOf(item) || this.sourceOf(item).length > 0
          || this.metaTextOf(item).length > 0) {
          Row({ space: 6 }) {
            if (this.scoreOf(item) !== this.levelNameOf(item)) {
              Text(this.levelNameOf(item))
                .fontSize(11)
                .fontColor(this.levelFgOf(this.levelOf(item)))
                .backgroundColor(this.levelBgOf(this.levelOf(item)))
                .borderRadius(6)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            }
            if (this.sourceOf(item).length > 0) {
              Text(this.sourceOf(item))
                .fontSize(11)
                .fontColor($r('app.color.warning'))
                .backgroundColor($r('app.color.bg_subtle'))
                .borderRadius(6)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            }
            if (this.metaTextOf(item).length > 0) {
              Text(this.metaTextOf(item))
                .fontSize(11)
                .fontColor($r('app.color.text_secondary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .margin({ top: 5 })
        }

        if (this.attemptNoteOf(item).length > 0) {
          Text(this.attemptNoteOf(item))
            .fontSize(11)
            .fontColor(this.sourceOf(item).length > 0
              ? $r('app.color.warning')
              : $r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .margin({ top: 4 })
        }

        if (this.detailTextOf(item).length > 0) {
          Text(this.detailTextOf(item))
            .fontSize(10)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .margin({ top: 4 })
        }
      }
      .layoutWeight(1)
      .margin({ left: 12 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 13, bottom: 13 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(18)
    .border({ width: 1, color: $r('app.color.divider') })
  }

  @Builder
  EmptyTermCard() {
    Column() {
      Text('学期成绩')
        .fontSize(12)
        .fontColor(Color.White)
        .opacity(0.86)
        .width('100%')
      Text(this.activeTermLabel)
        .fontSize(21)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
        .width('100%')
        .margin({ top: 6 })
      Text(this.emptyTermTitle())
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(Color.White)
        .width('100%')
        .margin({ top: 12 })
      Text(this.emptyTermDesc())
        .fontSize(12)
        .fontColor(Color.White)
        .opacity(0.9)
        .lineHeight(18)
        .width('100%')
        .margin({ top: 6 })
      if (this.gradeList.length === 0 || this.activeTermIsCurrent) {
        Button('去导入成绩')
          .height(38)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.brand_primary'))
          .backgroundColor($r('app.color.bg_card'))
          .borderRadius(AppTheme.RADIUS_PILL)
          .padding({ left: 18, right: 18 })
          .margin({ top: 14 })
          .onClick((): void => {
            this.openImport();
          })
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 20, bottom: 20 })
    .backgroundColor($r('app.color.brand_primary'))
    .borderRadius(22)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  GradeContent() {
    Column({ space: AppTheme.SPACE_MD }) {
      Text(`各学期成绩 · ${this.totalTermCount} 个学期 · ${this.gradeList.length} 条成绩`)
        .fontSize(AppTheme.FONT_CAPTION)
        .fontColor($r('app.color.text_tertiary'))
        .width('100%')

      Column() {
        ForEach(this.yearSections, (section: GradeYearSection) => {
          this.YearPanel(section)
        }, (section: GradeYearSection): string =>
          `ys_${section.yearLabel}_${section.terms.map((term: GradeTermTab): string =>
            `${term.key}:${term.grades.length}`).join(',')}`)
      }
      .width('100%')

      if (this.activeTermGrades.length === 0) {
        this.EmptyTermCard()
      } else {
        this.SummaryCard()
        this.FilterBar()
        if (this.filteredGrades.length === 0) {
          Text(`「${GRADE_FILTER_LABELS[this.filterIndex]}」分类下暂无成绩`)
            .fontSize(AppTheme.FONT_SMALL)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
            .padding(AppTheme.SPACE_LG)
            .backgroundColor($r('app.color.bg_card'))
            .borderRadius(AppTheme.RADIUS_LG)
        } else {
          Column({ space: 10 }) {
            ForEach(this.filteredGrades, (item: GradeRecord) => {
              this.GradeCard(item)
            }, (item: GradeRecord): string =>
              `g_${item.gradeId}_${item.scoreText}_${item.makeupScoreText}_${item.retakeScoreText}_${item.numericScore}_${this.filterIndex}`)
          }
          .width('100%')
        }
      }

      Text('等级规则：百分制 < 60 不及格，60–79 良好，80–100 优秀；五级制“优秀”计优秀，“良好 / 中等 / 及格 / 合格 / 通过”计良好。同一门课有补考/重修成绩时取最高一次作为有效成绩，并保留初修与补考/重修记录；平均分只统计百分制有效成绩，有学分时按学分加权。')
        .fontSize(AppTheme.FONT_CAPTION)
        .fontColor($r('app.color.text_tertiary'))
        .lineHeight(17)
        .width('100%')
    }
    .width('100%')
  }

  build() {
    NavDestination() {
      if (this.isLoading) {
        CampusLoadingView({ loadingHint: '正在读取成绩…' })
      } else if (this.errorMessage.length > 0 && this.gradeList.length === 0) {
        CampusErrorView({
          errorMessage: this.errorMessage,
          retryText: '重新加载',
          onRetryAction: (): void => {
            this.loadGrades();
          }
        })
      } else {
        Scroll() {
          Column() {
            this.GradeContent()
          }
          .width('100%')
          .padding({ left: AppTheme.SPACE_LG, right: AppTheme.SPACE_LG, top: AppTheme.SPACE_SM, bottom: AppTheme.SPACE_XL })
        }
        .width('100%')
        .height('100%')
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
      }
    }
    .title('成绩')
    .backgroundColor($r('app.color.bg_page'))
    .onShown((): void => {
      this.loadGrades();
    })
  }
}
