import { GradeRecord } from './GradeRecord';
import { formatGradeNumber, parseNumericScore } from './GradeRules';

/**
 * 正方教务（jwglxt）成绩解析。
 *
 * 接口：POST /cjcx/cjcx_cxXsgrcj.html?doType=query&gnmkdm=N305005
 * 返回：{"items":[{"kcmc":"课程名","kch":"课号","xf":"3.0","cj":"92","bfzcj":"92",
 *        "jd":"3.8","kcxzmc":"必修","jxbmc":"教学班","xnm":"2026","xqm":"3",
 *        "bkcj":"补考成绩","cxcj":"重修成绩",...}]}
 * 字段全部按可选处理、多别名兜底；单条解析失败只跳过该条。
 */

interface ZfGradeRaw {
  kcmc?: string;
  kcname?: string;
  kch?: string;
  courseCode?: string;
  cj?: string | number;
  bfzcj?: string | number;
  xmcj?: string | number;
  numericScore?: string | number;
  xf?: string | number;
  credit?: string | number;
  jd?: string | number;
  gradePoint?: string | number;
  kcxzmc?: string;
  kcxzmc_mc?: string;
  jxbmc?: string;
  jxb_id?: string;
  xnm?: string | number;
  xqm?: string | number;
  xnmmc?: string;
  xqmmc?: string;
  // 补考字段别名（正方常见 bkcj，部分版本为 bcj / bkzcj 等）
  bkcj?: string | number;
  bcj?: string | number;
  bkzcj?: string | number;
  bkcjStr?: string | number;
  makeupScore?: string | number;
  makeupCj?: string | number;
  cj_bk?: string | number;
  // 重修字段别名（正方常见 cxcj，部分版本为 xccj / cxzcj 等）
  cxcj?: string | number;
  xccj?: string | number;
  cxzcj?: string | number;
  cxcjStr?: string | number;
  retakeScore?: string | number;
  retakeCj?: string | number;
  cj_cx?: string | number;
}

interface ZfGradeWrapper {
  items?: ZfGradeRaw[];
  totalResult?: Object;
  queryModel?: Object;
}

function textOf(value: string | number | undefined | null): string {
  if (value === undefined || value === null) {
    return '';
  }
  let text: string;
  if (typeof value === 'number') {
    text = `${value}`;
  } else {
    text = value;
  }
  text = text.trim();
  return text.toLowerCase() === 'null' ? '' : text;
}

/** 数字字段：缺省 / 无法解析返回 -1（调用方用 >= 0 判断有效） */
function numberOf(value: string | number | undefined | null): number {
  if (value === undefined || value === null) {
    return -1;
  }
  if (typeof value === 'number') {
    return Number.isFinite(value) ? value : -1;
  }
  const text: string = value.trim();
  if (text.length === 0 || text.toLowerCase() === 'null') {
    return -1;
  }
  const parsed: number = Number(text);
  return Number.isFinite(parsed) ? parsed : -1;
}

function firstValidNumber(values: number[]): number {
  for (let index: number = 0; index < values.length; index++) {
    if (values[index] >= 0) {
      return values[index];
    }
  }
  return -1;
}

/** 补考/重修等附加成绩：空值、占位符、默认 0 视为没有 */
function firstScoreFrom(values: string[]): string {
  for (let index: number = 0; index < values.length; index++) {
    const text: string = values[index];
    if (text.length === 0) {
      continue;
    }
    if (text === '-' || text === '--' || text === '—' || text === '无') {
      continue;
    }
    const numeric: number = parseNumericScore(text);
    if (numeric === 0) {
      continue;
    }
    return text;
  }
  return '';
}

/** 简单字符串散列，用于课号缺失时生成稳定的成绩 ID */
function simpleHash(text: string): string {
  let hash: number = 0;
  for (let index: number = 0; index < text.length; index++) {
    hash = (hash * 31 + text.charCodeAt(index)) % 1000000007;
  }
  return `${hash}`;
}

function indexKeyOf(index: number): string {
  if (index < 10) {
    return `00${index}`;
  }
  if (index < 100) {
    return `0${index}`;
  }
  return `${index}`;
}

/**
 * 解析单个学期的成绩 JSON。
 * 结构不对（如未登录返回 HTML / 缺少 items 且无 DataTables 空结构）返回 undefined；
 * 该学期无成绩返回空数组。
 */
export function parseZfGrades(jsonText: string, xnm: string = '', xqm: string = ''): GradeRecord[] | undefined {
  let cleaned: string = jsonText.trim();
  if (cleaned.length > 0 && cleaned.charCodeAt(0) === 0xFEFF) {
    cleaned = cleaned.substring(1).trim();
  }
  if (cleaned.length === 0) {
    return undefined;
  }
  let wrapper: ZfGradeWrapper;
  try {
    wrapper = JSON.parse(cleaned) as ZfGradeWrapper;
  } catch (error) {
    return undefined;
  }
  if (wrapper === undefined || wrapper === null) {
    return undefined;
  }
  const items: ZfGradeRaw[] | undefined = wrapper.items;
  let itemsAvailable: boolean = false;
  if (Array.isArray(items)) {
    itemsAvailable = true;
  } else if (wrapper.totalResult !== undefined || wrapper.queryModel !== undefined) {
    // 正方无成绩时可能返回仅含 totalResult/queryModel 的空 DataTables 结构，视为 0 条
    return [];
  }
  if (!itemsAvailable) {
    return undefined;
  }
  if (items === undefined || items.length === 0) {
    return [];
  }

  const nowMs: number = Date.now();
  const result: GradeRecord[] = [];
  for (let index: number = 0; index < items.length; index++) {
    const raw: ZfGradeRaw = items[index];
    if (raw === undefined || raw === null) {
      continue;
    }
    const nameA: string = textOf(raw.kcmc);
    const courseName: string = nameA.length > 0 ? nameA : textOf(raw.kcname);
    if (courseName.length === 0) {
      continue;
    }

    const cjText: string = textOf(raw.cj);
    const bfzcjText: string = textOf(raw.bfzcj);
    const xmcjText: string = textOf(raw.xmcj);
    let rawScore: string = cjText;
    if (rawScore.length === 0) {
      rawScore = bfzcjText;
    }
    if (rawScore.length === 0) {
      rawScore = xmcjText;
    }
    const parsedFromText: number = parseNumericScore(rawScore);
    // 文本制成绩（优秀/良好/合格…）按文本分类，不拿 bfzcj 里折算的 95/85 当百分制
    let numeric: number = -1;
    if (!(rawScore.length > 0 && parsedFromText < 0)) {
      numeric = firstValidNumber([numberOf(raw.bfzcj), numberOf(raw.numericScore), parsedFromText]);
    }
    let scoreText: string = rawScore;
    if (scoreText.length === 0 && numeric >= 0) {
      scoreText = formatGradeNumber(numeric);
    }

    const makeupText: string = firstScoreFrom([
      textOf(raw.bkcj), textOf(raw.bcj), textOf(raw.bkzcj), textOf(raw.bkcjStr),
      textOf(raw.makeupScore), textOf(raw.makeupCj), textOf(raw.cj_bk)
    ]);
    const retakeText: string = firstScoreFrom([
      textOf(raw.cxcj), textOf(raw.xccj), textOf(raw.cxzcj), textOf(raw.cxcjStr),
      textOf(raw.retakeScore), textOf(raw.retakeCj), textOf(raw.cj_cx)
    ]);
    const makeupNumeric: number = parseNumericScore(makeupText);
    const retakeNumeric: number = parseNumericScore(retakeText);

    const codeA: string = textOf(raw.kch);
    const courseCode: string = codeA.length > 0 ? codeA : textOf(raw.courseCode);
    let itemXnm: string = textOf(raw.xnm);
    if (itemXnm.length === 0) {
      itemXnm = xnm.trim();
    }
    let itemXqm: string = textOf(raw.xqm);
    if (itemXqm.length === 0) {
      itemXqm = xqm.trim();
    }
    const derivedLabel: string = gradeTermLabelText(itemXnm, itemXqm);
    let termLabel: string = derivedLabel;
    if (termLabel.length === 0) {
      const yearName: string = textOf(raw.xnmmc);
      const termName: string = textOf(raw.xqmmc);
      if (yearName.length > 0 && termName.length > 0) {
        termLabel = `${yearName} ${termName}`;
      } else if (yearName.length > 0) {
        termLabel = yearName;
      } else {
        termLabel = termName;
      }
    }
    let teachingClass: string = textOf(raw.jxbmc);
    if (teachingClass.length === 0) {
      teachingClass = textOf(raw.jxb_id);
    }
    const idSuffix: string = courseCode.length > 0 ? courseCode : simpleHash(courseName);
    const record: GradeRecord = {
      gradeId: `zf_${itemXnm}_${itemXqm}_${indexKeyOf(index)}_${idSuffix}`,
      courseName: courseName,
      courseCode: courseCode,
      scoreText: scoreText,
      numericScore: numeric,
      credit: firstValidNumber([numberOf(raw.xf), numberOf(raw.credit)]),
      gradePoint: firstValidNumber([numberOf(raw.jd), numberOf(raw.gradePoint)]),
      courseNature: textOf(raw.kcxzmc).length > 0 ? textOf(raw.kcxzmc) : textOf(raw.kcxzmc_mc),
      teachingClass: teachingClass,
      termLabel: termLabel,
      xnm: itemXnm,
      xqm: itemXqm,
      makeupScoreText: makeupText,
      makeupNumericScore: makeupNumeric,
      retakeScoreText: retakeText,
      retakeNumericScore: retakeNumeric,
      importedAt: nowMs
    };
    result.push(record);
  }
  return result;
}

/** 与 GradeRules.gradeTermLabel 相同规则（避免解析器依赖展示层，保留最小实现） */
function gradeTermLabelText(xnm: string, xqm: string): string {
  let yearText: string = '';
  const yearNum: number = Number.parseInt(xnm.trim(), 10);
  if (!Number.isNaN(yearNum)) {
    yearText = `${yearNum}-${yearNum + 1}`;
  } else {
    yearText = xnm.trim();
  }
  let termText: string = '';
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
  if (yearText.length > 0 && termText.length > 0) {
    return `${yearText} ${termText}`;
  }
  return yearText.length > 0 ? yearText : termText;
}

/** 诊断用：字段不符时展示 items 首条字段名 / 顶层字段 */
export function describeZfGradeFields(jsonText: string): string {
  let cleaned: string = jsonText.trim();
  if (cleaned.length > 0 && cleaned.charCodeAt(0) === 0xFEFF) {
    cleaned = cleaned.substring(1).trim();
  }
  try {
    const wrapper: ZfGradeWrapper = JSON.parse(cleaned) as ZfGradeWrapper;
    const items: ZfGradeRaw[] | undefined = wrapper.items;
    if (!Array.isArray(items)) {
      return `无 items；顶层字段: ${Object.keys(wrapper).join(',')}`;
    }
    if (items.length === 0) {
      return 'items 为空（该学期暂无成绩记录）';
    }
    const first: ZfGradeRaw = items[0];
    if (first === undefined || first === null) {
      return 'items[0] 为空';
    }
    return Object.keys(first).join(',');
  } catch (error) {
    let head: string = cleaned.substring(0, 40).split('\n').join(' ');
    if (head.startsWith('<')) {
      return `返回的不是 JSON（可能是登录页）: ${head}`;
    }
    return `无法解析 JSON: ${head}`;
  }
}
