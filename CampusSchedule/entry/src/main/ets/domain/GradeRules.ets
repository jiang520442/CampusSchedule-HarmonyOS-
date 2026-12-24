import { GradeLevel, GradeRecord } from './GradeRecord';

/**
 * 成绩等级与统计规则（纯函数，零系统 API 依赖，可单测）。
 * - 百分制：< 60 不及格；[60, 80) 良好；[80, 100] 优秀
 * - 五级制/二级制文本：优秀→优秀；良好/中等/及格/合格/通过→良好；
 *   不及格/不合格/不通过→不及格；其余（缓考、缺考等）→未评定
 * - 同一门课有原成绩、补考、重修时，取等级最高的一次作为有效成绩（同等级取分数更高）
 * - 平均分只统计有效成绩中带百分制数值的记录；有学分时按学分加权，否则简单平均
 * - 数值字段 -1 表示无值（JSON 中为 null）
 */

/** 一次有效成绩（原成绩 / 补考 / 重修 中最好的一次） */
export interface GradeEffective {
  scoreText: string;
  numericScore: number;
  level: string;
  /** 空串=原成绩；"补考"=采用补考；"重修"=采用重修 */
  source: string;
}

export interface GradeCurrentTerm {
  key: string;
  label: string;
  shortLabel: string;
  yearLabel: string;
  order: number;
}

export interface GradeTermTab {
  key: string;
  label: string;
  shortLabel: string;
  yearLabel: string;
  order: number;
  isCurrent: boolean;
  grades: GradeRecord[];
}

export interface GradeYearSection {
  yearLabel: string;
  terms: GradeTermTab[];
}

export function gradeLevelLabel(level: string): string {
  if (level === GradeLevel.EXCELLENT) {
    return '优秀';
  }
  if (level === GradeLevel.GOOD) {
    return '良好';
  }
  if (level === GradeLevel.FAIL) {
    return '不及格';
  }
  return '未评定';
}

/** 是否为纯数字文本（可带一个小数点） */
function isPlainNumberText(text: string): boolean {
  if (text.length === 0) {
    return false;
  }
  let dotCount: number = 0;
  let digitCount: number = 0;
  for (let index: number = 0; index < text.length; index++) {
    const code: number = text.charCodeAt(index);
    if (code >= 48 && code <= 57) {
      digitCount += 1;
    } else if (code === 46) {
      dotCount += 1;
      if (dotCount > 1) {
        return false;
      }
    } else {
      return false;
    }
  }
  return digitCount > 0;
}

/** 从成绩文本解析百分制数值；"优秀"、"合格" 等文本返回 -1 */
export function parseNumericScore(text: string): number {
  const cleaned: string = text.trim().split(' ').join('').split('分').join('');
  if (!isPlainNumberText(cleaned)) {
    return -1;
  }
  const value: number = Number(cleaned);
  return Number.isFinite(value) ? value : -1;
}

/** 取记录的百分制数值：优先 numericScore，其次解析 scoreText */
export function gradeNumericOf(record: GradeRecord): number {
  if (record.numericScore >= 0) {
    return record.numericScore;
  }
  return parseNumericScore(record.scoreText);
}

function levelOfRaw(text: string, numeric: number): string {
  if (numeric >= 0) {
    if (numeric < 60) {
      return GradeLevel.FAIL;
    }
    if (numeric < 80) {
      return GradeLevel.GOOD;
    }
    return GradeLevel.EXCELLENT;
  }
  const cleaned: string = text.trim();
  if (cleaned.length === 0) {
    return GradeLevel.UNKNOWN;
  }
  if (cleaned === '优秀' || cleaned === '优') {
    return GradeLevel.EXCELLENT;
  }
  if (cleaned === '良好' || cleaned === '良' || cleaned === '中等' || cleaned === '中'
    || cleaned === '及格' || cleaned === '合格' || cleaned === '通过') {
    return GradeLevel.GOOD;
  }
  if (cleaned === '不及格' || cleaned === '不合格' || cleaned === '不通过') {
    return GradeLevel.FAIL;
  }
  return GradeLevel.UNKNOWN;
}

function levelRank(level: string): number {
  if (level === GradeLevel.EXCELLENT) {
    return 4;
  }
  if (level === GradeLevel.GOOD) {
    return 3;
  }
  if (level === GradeLevel.FAIL) {
    return 0;
  }
  // 缓考/旷考等未评定结果不覆盖已有的不及格或更高成绩
  return -1;
}

function toEffective(score: string, numericValue: number, source: string): GradeEffective {
  const cleaned: string = score.trim();
  const parsedNumeric: number = numericValue >= 0 ? numericValue : parseNumericScore(cleaned);
  const result: GradeEffective = {
    scoreText: cleaned,
    numericScore: parsedNumeric,
    level: levelOfRaw(cleaned, parsedNumeric),
    source: source
  };
  return result;
}

/** 取原成绩 / 补考 / 重修中等级最高的一次；同等级优先更高分数，仍相同保留原成绩 */
export function gradeEffectiveOf(record: GradeRecord): GradeEffective {
  const primary: GradeEffective = toEffective(record.scoreText, record.numericScore, '');
  const attempts: GradeEffective[] = [primary];
  if (record.makeupScoreText.trim().length > 0) {
    attempts.push(toEffective(record.makeupScoreText, record.makeupNumericScore, '补考'));
  }
  if (record.retakeScoreText.trim().length > 0) {
    attempts.push(toEffective(record.retakeScoreText, record.retakeNumericScore, '重修'));
  }
  let best: GradeEffective = primary;
  let bestRank: number = levelRank(primary.level);
  for (let index: number = 1; index < attempts.length; index++) {
    const attempt: GradeEffective = attempts[index];
    const rank: number = levelRank(attempt.level);
    let better: boolean = false;
    if (rank > bestRank) {
      better = true;
    } else if (rank === bestRank) {
      if (attempt.numericScore >= 0 && best.numericScore >= 0) {
        better = attempt.numericScore > best.numericScore;
      }
    }
    if (better) {
      best = attempt;
      bestRank = rank;
    }
  }
  return best;
}

export function gradeLevelOf(record: GradeRecord): string {
  return gradeEffectiveOf(record).level;
}

/** 展示用成绩文本（有效成绩） */
export function gradeScoreDisplay(record: GradeRecord): string {
  const effective: GradeEffective = gradeEffectiveOf(record);
  if (effective.scoreText.length > 0) {
    return effective.scoreText;
  }
  if (effective.numericScore >= 0) {
    return formatGradeNumber(effective.numericScore);
  }
  return '—';
}

/** 原成绩 + 补考/重修记录说明；无补考/重修时返回空串 */
export function gradeAttemptNote(record: GradeRecord): string {
  if (record.makeupScoreText.trim().length === 0 && record.retakeScoreText.trim().length === 0) {
    return '';
  }
  const parts: string[] = [];
  let primaryText: string = record.scoreText.trim();
  if (primaryText.length === 0) {
    const numeric: number = gradeNumericOf(record);
    primaryText = numeric >= 0 ? formatGradeNumber(numeric) : '';
  }
  if (primaryText.length > 0) {
    parts.push(`初修 ${primaryText}`);
  }
  if (record.makeupScoreText.trim().length > 0) {
    parts.push(`补考 ${record.makeupScoreText.trim()}`);
  }
  if (record.retakeScoreText.trim().length > 0) {
    parts.push(`重修 ${record.retakeScoreText.trim()}`);
  }
  return parts.join(' · ');
}

/** 数字展示：最多两位小数，去掉多余的 0 */
export function formatGradeNumber(value: number): string {
  const rounded: number = Math.round(value * 100) / 100;
  if (Math.floor(rounded) === rounded) {
    return `${rounded}`;
  }
  let text: string = rounded.toFixed(2);
  while (text.length > 0 && text.charAt(text.length - 1) === '0') {
    text = text.substring(0, text.length - 1);
  }
  if (text.length > 0 && text.charAt(text.length - 1) === '.') {
    text = text.substring(0, text.length - 1);
  }
  return text;
}

export function gradeTotalCredits(grades: GradeRecord[]): number {
  let total: number = 0;
  for (let index: number = 0; index < grades.length; index++) {
    if (grades[index].credit >= 0) {
      total += grades[index].credit;
    }
  }
  return total;
}

/** 平均分：按有效成绩统计，仅统计有百分制数值的成绩；有学分时学分加权，否则简单平均 */
export function gradeAverageScore(grades: GradeRecord[]): number {
  let numericCount: number = 0;
  let weightedCount: number = 0;
  let creditSum: number = 0;
  let weightedSum: number = 0;
  let simpleSum: number = 0;
  for (let index: number = 0; index < grades.length; index++) {
    const record: GradeRecord = grades[index];
    const score: number = gradeEffectiveOf(record).numericScore;
    if (score < 0) {
      continue;
    }
    numericCount += 1;
    simpleSum += score;
    if (record.credit > 0) {
      weightedCount += 1;
      creditSum += record.credit;
      weightedSum += score * record.credit;
    }
  }
  if (numericCount === 0) {
    return -1;
  }
  if (weightedCount === numericCount && creditSum > 0) {
    return weightedSum / creditSum;
  }
  return simpleSum / numericCount;
}

/** 学期分组 key：优先 xnm-xqm，缺失时退化为 termLabel */
export function gradeTermKey(record: GradeRecord): string {
  const xnm: string = record.xnm.trim();
  const xqm: string = record.xqm.trim();
  if (xnm.length > 0 || xqm.length > 0) {
    return `${xnm}-${xqm}`;
  }
  const label: string = record.termLabel.trim();
  return `label-${label.length > 0 ? label : '未标学期'}`;
}

/** 学年学期展示文本，如 "2026-2027 第一学期" */
export function gradeTermLabel(xnm: string, xqm: string, xnmc: string = '', xqmmc: string = ''): string {
  let yearText: string = xnmc.trim();
  if (yearText.length === 0) {
    const yearNum: number = Number.parseInt(xnm.trim(), 10);
    yearText = Number.isNaN(yearNum) ? xnm.trim() : `${yearNum}-${yearNum + 1}`;
  }
  let termText: string = xqmmc.trim();
  if (termText.length === 0) {
    const termCode: string = xqm.trim();
    if (termCode === '3' || termCode === '1') {
      termText = '第一学期';
    } else if (termCode === '12' || termCode === '2') {
      termText = '第二学期';
    } else if (termCode === '16') {
      termText = '第三学期';
    } else if (termCode.length > 0) {
      termText = `第${termCode}学期`;
    }
  }
  if (yearText.length > 0 && termText.length > 0) {
    return `${yearText} ${termText}`;
  }
  return yearText.length > 0 ? yearText : termText;
}

export function gradeTermLabelOf(record: GradeRecord): string {
  const label: string = record.termLabel.trim();
  if (label.length > 0) {
    return label;
  }
  const derived: string = gradeTermLabel(record.xnm, record.xqm);
  return derived.length > 0 ? derived : '未标学期';
}

/** 从文本中提取第一个 4 位年份（无则返回 0） */
function extractFirstYear(text: string): number {
  for (let index: number = 0; index + 4 <= text.length; index++) {
    const candidate: string = text.substring(index, index + 4);
    if (isPlainNumberText(candidate) && candidate.length === 4) {
      const value: number = Number.parseInt(candidate, 10);
      if (!Number.isNaN(value)) {
        return value;
      }
    }
  }
  return 0;
}

/** 从 "2026-2027 ..." 中提取学年区间文本（无则返回空串） */
function extractYearRange(text: string): string {
  for (let index: number = 0; index + 9 <= text.length; index++) {
    if (text.charAt(index + 4) !== '-') {
      continue;
    }
    const left: string = text.substring(index, index + 4);
    const right: string = text.substring(index + 5, index + 9);
    if (isPlainNumberText(left) && isPlainNumberText(right) && left.length === 4 && right.length === 4) {
      return `${left}-${right}`;
    }
  }
  return '';
}

/** 学期排序权重：学年越大越新；同一学年内 第三学期 > 第二学期 > 第一学期 */
export function gradeTermSortOrder(record: GradeRecord): number {
  let year: number = Number.parseInt(record.xnm.trim(), 10);
  if (Number.isNaN(year)) {
    year = extractFirstYear(record.termLabel);
  }
  const xqm: string = record.xqm.trim();
  let termWeight: number = 0;
  if (xqm === '3' || xqm === '1') {
    termWeight = 1;
  } else if (xqm === '12' || xqm === '2') {
    termWeight = 2;
  } else if (xqm === '16') {
    termWeight = 3;
  } else if (record.termLabel.indexOf('第三') >= 0 || record.termLabel.indexOf('小学期') >= 0) {
    termWeight = 3;
  } else if (record.termLabel.indexOf('第二') >= 0 || record.termLabel.indexOf('2学期') >= 0) {
    termWeight = 2;
  } else if (record.termLabel.indexOf('第一') >= 0 || record.termLabel.indexOf('1学期') >= 0) {
    termWeight = 1;
  }
  return year * 10 + termWeight;
}

/** 学年展示文本，如 "2026-2027 学年" */
export function gradeYearLabelOf(xnm: string, termLabel: string): string {
  const year: number = Number.parseInt(xnm.trim(), 10);
  if (!Number.isNaN(year)) {
    return `${year}-${year + 1} 学年`;
  }
  const range: string = extractYearRange(termLabel);
  return range.length > 0 ? `${range} 学年` : '其他学年';
}

/** 取 "2026-2027 第一学期" 的最后一段作为短标签 */
export function gradeShortTermLabel(label: string): string {
  const cleaned: string = label.trim();
  const index: number = cleaned.lastIndexOf(' ');
  if (index >= 0 && index < cleaned.length - 1) {
    const tail: string = cleaned.substring(index + 1);
    if (tail.length > 0) {
      return tail;
    }
  }
  return cleaned;
}

/**
 * 当前学年学期：优先按学期配置的开学日期推算
 * （春季开学→上一学年第二学期，秋季→本学年第一学期），缺省按系统日期。
 */
export function resolveGradeCurrentTerm(startDateMs: number, nowMs: number): GradeCurrentTerm {
  let year: number;
  let xqm: string;
  if (startDateMs > 0) {
    const date: Date = new Date(startDateMs);
    const month: number = date.getMonth() + 1;
    if (month <= 6) {
      year = date.getFullYear() - 1;
      xqm = '12';
    } else {
      year = date.getFullYear();
      xqm = '3';
    }
  } else {
    const now: Date = new Date(nowMs);
    const month: number = now.getMonth() + 1;
    if (month >= 8) {
      year = now.getFullYear();
      xqm = '3';
    } else if (month <= 1) {
      year = now.getFullYear() - 1;
      xqm = '3';
    } else {
      year = now.getFullYear() - 1;
      xqm = '12';
    }
  }
  const label: string = gradeTermLabel(`${year}`, xqm);
  const termWeight: number = xqm === '12' ? 2 : 1;
  const current: GradeCurrentTerm = {
    key: `${year}-${xqm}`,
    label: label,
    shortLabel: gradeShortTermLabel(label),
    yearLabel: `${year}-${year + 1} 学年`,
    order: year * 10 + termWeight
  };
  return current;
}

/**
 * 生成学期列表：成绩里出现过的学期 + 永远补上当前学期（即使本学期成绩未出/为 0 条）。
 * 按新到旧排序（学年越大越新；同一学年内 第二学期 > 第一学期）。
 */
export function buildGradeTermTabs(grades: GradeRecord[], current: GradeCurrentTerm): GradeTermTab[] {
  const keys: string[] = [];
  const groups: GradeRecord[][] = [];
  for (let index: number = 0; index < grades.length; index++) {
    const record: GradeRecord = grades[index];
    const key: string = gradeTermKey(record);
    let position: number = -1;
    for (let k: number = 0; k < keys.length; k++) {
      if (keys[k] === key) {
        position = k;
        break;
      }
    }
    if (position < 0) {
      keys.push(key);
      groups.push([record]);
    } else {
      groups[position].push(record);
    }
  }
  const tabs: GradeTermTab[] = [];
  for (let index: number = 0; index < keys.length; index++) {
    const sample: GradeRecord = groups[index][0];
    const label: string = gradeTermLabelOf(sample);
    const tab: GradeTermTab = {
      key: keys[index],
      label: label,
      shortLabel: gradeShortTermLabel(label),
      yearLabel: gradeYearLabelOf(sample.xnm, label),
      order: gradeTermSortOrder(sample),
      isCurrent: false,
      grades: groups[index]
    };
    tabs.push(tab);
  }
  let currentIndex: number = -1;
  for (let index: number = 0; index < tabs.length; index++) {
    if (tabs[index].key === current.key || tabs[index].label === current.label) {
      currentIndex = index;
      break;
    }
  }
  if (currentIndex >= 0) {
    tabs[currentIndex].isCurrent = true;
  } else {
    const currentTab: GradeTermTab = {
      key: current.key,
      label: current.label,
      shortLabel: current.shortLabel,
      yearLabel: current.yearLabel,
      order: current.order,
      isCurrent: true,
      grades: []
    };
    tabs.push(currentTab);
  }
  tabs.sort((left: GradeTermTab, right: GradeTermTab): number => {
    if (left.order !== right.order) {
      return right.order - left.order;
    }
    if (left.label === right.label) {
      return 0;
    }
    return left.label < right.label ? 1 : -1;
  });
  return tabs;
}

/** 把学期列表按学年分组（保持已排序顺序） */
export function buildGradeYearSections(tabs: GradeTermTab[]): GradeYearSection[] {
  const labels: string[] = [];
  const groups: GradeTermTab[][] = [];
  for (let index: number = 0; index < tabs.length; index++) {
    const tab: GradeTermTab = tabs[index];
    let position: number = -1;
    for (let k: number = 0; k < labels.length; k++) {
      if (labels[k] === tab.yearLabel) {
        position = k;
        break;
      }
    }
    if (position < 0) {
      labels.push(tab.yearLabel);
      groups.push([tab]);
    } else {
      groups[position].push(tab);
    }
  }
  const sections: GradeYearSection[] = [];
  for (let index: number = 0; index < labels.length; index++) {
    const section: GradeYearSection = { yearLabel: labels[index], terms: groups[index] };
    sections.push(section);
  }
  return sections;
}

/** 按等级筛选（空串表示全部） */
export function filterGradesByLevel(grades: GradeRecord[], levelKey: string): GradeRecord[] {
  if (levelKey.length === 0) {
    return grades;
  }
  const filtered: GradeRecord[] = [];
  for (let index: number = 0; index < grades.length; index++) {
    if (gradeLevelOf(grades[index]) === levelKey) {
      filtered.push(grades[index]);
    }
  }
  return filtered;
}
