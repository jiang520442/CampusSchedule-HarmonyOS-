/**
 * 全局视觉规范：HarmonyOS 原生风格（白色主体 + 鸿蒙蓝 #0A59F7 点缀）。
 * 颜色统一放在 resources/base|dark/element/color.json，通过 $r('app.color.xxx') 引用；
 * 这里只放尺寸、字号、圆角、按压参数与纯计算的颜色辅助函数。
 */
export class AppTheme {
  // ---------- 间距（4vp 网格） ----------
  static readonly SPACE_XS: number = 4;
  static readonly SPACE_SM: number = 8;
  static readonly SPACE_MD: number = 12;
  static readonly SPACE_LG: number = 16;
  static readonly SPACE_XL: number = 24;
  static readonly PAGE_HORIZONTAL: number = 16;

  // ---------- 圆角（原生卡片 16、胶囊按钮 999） ----------
  static readonly RADIUS_XS: number = 6;
  static readonly RADIUS_SM: number = 8;
  static readonly RADIUS_MD: number = 12;
  static readonly RADIUS_LG: number = 16;
  static readonly RADIUS_XL: number = 20;
  static readonly RADIUS_PILL: number = 999;

  // ---------- 字号 ----------
  static readonly FONT_MICRO: number = 10;
  static readonly FONT_CAPTION: number = 12;
  static readonly FONT_SMALL: number = 13;
  static readonly FONT_BODY: number = 15;
  static readonly FONT_LIST_TITLE: number = 16;
  static readonly FONT_TITLE: number = 18;
  static readonly FONT_HEADLINE: number = 22;
  static readonly FONT_LARGE_TITLE: number = 28;

  // ---------- 高度与触控 ----------
  static readonly TOUCH_MIN: number = 44;
  static readonly BUTTON_HEIGHT: number = 44;
  static readonly PRIMARY_BUTTON_HEIGHT: number = 46;
  static readonly INPUT_HEIGHT: number = 44;
  static readonly NAV_BOTTOM_HEIGHT: number = 58;
  static readonly CARD_PADDING: number = 16;

  // ---------- 按压反馈参数 ----------
  // clickEffect 由 ArkUI 弹簧曲线驱动（按下缩至 scale，松开平滑回弹），
  // stateStyles 负责按下瞬间的底色高亮。
  static readonly PRESS_SCALE_BUTTON: number = 0.96;
  static readonly PRESS_SCALE_ICON: number = 0.88;
  static readonly PRESS_SCALE_CARD: number = 0.98;
  static readonly PRESS_SCALE_CHIP: number = 0.94;

  // ---------- 课表网格 ----------
  static readonly TIME_COLUMN_WIDTH: number = 38;
  static readonly GRID_ROW_HEIGHT: number = 58;
  static readonly GRID_HEADER_HEIGHT: number = 52;
  static readonly CELL_GAP: number = 4;
}

/**
 * 把课程主色稀释成浅色底（与白色按 86%:14% 混合），
 * 用于课表课程块与详情头卡：保留课程色辨识度的同时，让页面整体以白色为主。
 */
export function courseSoftTint(colorHex: string, ratio: number = 0.14): string {
  const clean: string = colorHex.replace('#', '').trim();
  if (clean.length !== 6) {
    return '#EDF3FF';
  }
  const r: number = parseInt(clean.substring(0, 2), 16);
  const g: number = parseInt(clean.substring(2, 4), 16);
  const b: number = parseInt(clean.substring(4, 6), 16);
  if (isNaN(r) || isNaN(g) || isNaN(b)) {
    return '#EDF3FF';
  }
  const mix = (channel: number): string => {
    const value: number = Math.round(255 * (1 - ratio) + channel * ratio);
    const hex: string = value.toString(16);
    return hex.length === 1 ? `0${hex}` : hex;
  };
  return `#${mix(r)}${mix(g)}${mix(b)}`;
}

/** 课程色的加深文字色：小面积用于课程地点/标签，保证在浅色底上清晰可读 */
export function courseDeepInk(colorHex: string): string {
  const clean: string = colorHex.replace('#', '').trim();
  if (clean.length !== 6) {
    return '#0A59F7';
  }
  const r: number = parseInt(clean.substring(0, 2), 16);
  const g: number = parseInt(clean.substring(2, 4), 16);
  const b: number = parseInt(clean.substring(4, 6), 16);
  if (isNaN(r) || isNaN(g) || isNaN(b)) {
    return '#0A59F7';
  }
  const scale = (channel: number): string => {
    const value: number = Math.max(0, Math.round(channel * 0.72));
    const hex: string = value.toString(16);
    return hex.length === 1 ? `0${hex}` : hex;
  };
  return `#${scale(r)}${scale(g)}${scale(b)}`;
}
