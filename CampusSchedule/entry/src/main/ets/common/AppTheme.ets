/**
 * 尺寸与排版常量。
 * 颜色统一放在 resources/base|dark/element/color.json，代码里用 $r('app.color.xxx') 取，
 * 保证深浅色自动切换，不在 .ets 里硬编码 #RRGGBB。
 */
export class AppTheme {
  // 间距
  static readonly SPACE_XS: number = 4;
  static readonly SPACE_SM: number = 8;
  static readonly SPACE_MD: number = 12;
  static readonly SPACE_LG: number = 16;
  static readonly SPACE_XL: number = 24;

  // 圆角
  static readonly RADIUS_SM: number = 8;
  static readonly RADIUS_MD: number = 12;
  static readonly RADIUS_LG: number = 18;
  static readonly RADIUS_PILL: number = 999;

  // 字号
  static readonly FONT_CAPTION: number = 11;
  static readonly FONT_SMALL: number = 13;
  static readonly FONT_BODY: number = 15;
  static readonly FONT_TITLE: number = 18;
  static readonly FONT_HEADLINE: number = 22;

  // 课表网格
  static readonly TIME_COLUMN_WIDTH: number = 34;
  static readonly GRID_ROW_HEIGHT: number = 56;
  static readonly GRID_HEADER_HEIGHT: number = 44;
  static readonly CELL_GAP: number = 3;

  // 交互
  static readonly TOUCH_MIN: number = 44;
}
