import { AppTheme } from '../common/AppTheme';

/**
 * HarmonyOS 原生风格基础组件库。
 *
 * 按压反馈统一由两层组成：
 * 1. clickEffect：ArkUI 内置弹簧动画（按下轻微缩放，松开平滑回弹）；
 * 2. onTouch 按压态：按下瞬间切换为高亮底色，松开或取消触摸后平滑恢复常态底色。
 */

/** 系统符号图标（$r('sys.symbol.*') 全部使用字面量，保证资源编译期校验通过） */
@Component
export struct HmIcon {
  @Prop iconKind: string = 'doc';
  @Prop iconSizeValue: number = 20;
  @Prop iconColorValue: ResourceColor = $r('app.color.text_primary');

  private symbolRes(): Resource {
    if (this.iconKind === 'calendar') {
      return $r('sys.symbol.calendar');
    }
    if (this.iconKind === 'tasks') {
      return $r('sys.symbol.list_checkmark');
    }
    if (this.iconKind === 'grades') {
      return $r('sys.symbol.graduationcap');
    }
    if (this.iconKind === 'settings') {
      return $r('sys.symbol.gearshape');
    }
    if (this.iconKind === 'plus') {
      return $r('sys.symbol.plus');
    }
    if (this.iconKind === 'left') {
      return $r('sys.symbol.chevron_left');
    }
    if (this.iconKind === 'right') {
      return $r('sys.symbol.chevron_right');
    }
    if (this.iconKind === 'refresh') {
      return $r('sys.symbol.arrow_clockwise');
    }
    if (this.iconKind === 'clock') {
      return $r('sys.symbol.clock');
    }
    if (this.iconKind === 'bell') {
      return $r('sys.symbol.bell');
    }
    if (this.iconKind === 'edit') {
      return $r('sys.symbol.square_and_pencil');
    }
    if (this.iconKind === 'info') {
      return $r('sys.symbol.info_circle');
    }
    if (this.iconKind === 'trash') {
      return $r('sys.symbol.trash');
    }
    if (this.iconKind === 'check') {
      return $r('sys.symbol.checkmark');
    }
    if (this.iconKind === 'check_circle') {
      return $r('sys.symbol.checkmark_circle_fill');
    }
    if (this.iconKind === 'calendar_plus') {
      return $r('sys.symbol.calendar_badge_plus');
    }
    if (this.iconKind === 'calendar_clock') {
      return $r('sys.symbol.calendar_badge_clock');
    }
    return $r('sys.symbol.doc_text');
  }

  build() {
    SymbolGlyph(this.symbolRes())
      .fontSize(this.iconSizeValue)
      .fontColor([this.iconColorValue])
  }
}

/**
 * 胶囊主按钮：支持 primary（蓝底白字）/ tonal（浅蓝底蓝字）/ neutral（浅灰底深字）/
 * outline（白底蓝框蓝字）/ dangerOutline（白底红框红字）/ dangerSoft（浅红底红字）。
 */
@Component
export struct HmButton {
  @State isPressedNow: boolean = false
  @Prop labelText: string = '';
  @Prop btnVariant: string = 'primary';
  @Prop btnHeightValue: number = AppTheme.BUTTON_HEIGHT;
  @Prop btnFontSizeValue: number = AppTheme.FONT_BODY;
  @Prop btnEnabled: boolean = true;
  @Prop fullWidth: boolean = true;
  @Prop leadingIcon: string = '';

  onAction: () => void = () => {
  };

  private normalBg(): ResourceColor {
    if (this.btnVariant === 'tonal') {
      return $r('app.color.brand_soft');
    }
    if (this.btnVariant === 'neutral') {
      return $r('app.color.bg_subtle');
    }
    if (this.btnVariant === 'outline' || this.btnVariant === 'dangerOutline') {
      return $r('app.color.bg_card');
    }
    if (this.btnVariant === 'dangerSoft') {
      return $r('app.color.danger_soft');
    }
    return $r('app.color.brand_primary');
  }

  private pressedBg(): ResourceColor {
    if (this.btnVariant === 'tonal') {
      return $r('app.color.brand_soft_pressed');
    }
    if (this.btnVariant === 'neutral') {
      return $r('app.color.bg_pressed_neutral');
    }
    if (this.btnVariant === 'outline') {
      return $r('app.color.brand_soft');
    }
    if (this.btnVariant === 'dangerOutline' || this.btnVariant === 'dangerSoft') {
      return $r('app.color.danger_soft_pressed');
    }
    return $r('app.color.brand_primary_pressed');
  }

  private labelColor(): ResourceColor {
    if (this.btnVariant === 'tonal' || this.btnVariant === 'outline') {
      return $r('app.color.brand_primary');
    }
    if (this.btnVariant === 'neutral') {
      return $r('app.color.text_primary');
    }
    if (this.btnVariant === 'dangerOutline' || this.btnVariant === 'dangerSoft') {
      return $r('app.color.danger');
    }
    return Color.White;
  }

  private borderColorValue(): ResourceColor {
    if (this.btnVariant === 'outline') {
      return $r('app.color.brand_primary');
    }
    if (this.btnVariant === 'dangerOutline') {
      return $r('app.color.danger');
    }
    return Color.Transparent;
  }

  private hasBorder(): boolean {
    return this.btnVariant === 'outline' || this.btnVariant === 'dangerOutline';
  }

  private iconColorOfLabel(): ResourceColor {
    return this.labelColor();
  }

  build() {
    Button() {
      Row({ space: AppTheme.SPACE_XS + 2 }) {
        if (this.leadingIcon.length > 0) {
          HmIcon({
            iconKind: this.leadingIcon,
            iconSizeValue: 17,
            iconColorValue: this.iconColorOfLabel()
          })
        }
        Text(this.labelText)
          .fontSize(this.btnFontSizeValue)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.labelColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
    }
    .type(ButtonType.Capsule)
    .height(this.btnHeightValue)
    .width(this.fullWidth ? '100%' : 'auto')
    .constraintSize({ minWidth: this.fullWidth ? 0 : 88 })
    .padding(this.fullWidth ? { left: 12, right: 12 } : { left: 20, right: 20 })
    .borderRadius(AppTheme.RADIUS_PILL)
    .border({ width: this.hasBorder() ? 1 : 0, color: this.borderColorValue() })
    .backgroundColor(this.normalBg())
    .enabled(this.btnEnabled)
    .opacity(this.btnEnabled ? 1 : 0.45)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: AppTheme.PRESS_SCALE_BUTTON })
    .backgroundColor(this.isPressedNow ? (this.pressedBg()) : (this.normalBg()))
    .onTouch((ev: TouchEvent): void => {
      if (ev.type === TouchType.Down) {
        this.isPressedNow = true
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.isPressedNow = false
      }
    })
    .onClick((): void => {
      if (this.btnEnabled) {
        this.onAction();
      }
    })
  }
}

/** 圆形图标按钮（softGray / tonal / plain / primary 四种配色） */
@Component
export struct HmIconButton {
  @State isPressedNow: boolean = false
  @Prop iconKind: string = 'plus';
  @Prop iconSizeValue: number = 19;
  @Prop buttonSize: number = 36;
  @Prop btnVariant: string = 'softGray';
  @Prop btnEnabled: boolean = true;

  onAction: () => void = () => {
  };

  private normalBg(): ResourceColor {
    if (this.btnVariant === 'tonal') {
      return $r('app.color.brand_soft');
    }
    if (this.btnVariant === 'plain') {
      return Color.Transparent;
    }
    if (this.btnVariant === 'primary') {
      return $r('app.color.brand_primary');
    }
    return $r('app.color.bg_subtle');
  }

  private pressedBg(): ResourceColor {
    if (this.btnVariant === 'tonal') {
      return $r('app.color.brand_soft_pressed');
    }
    if (this.btnVariant === 'primary') {
      return $r('app.color.brand_primary_pressed');
    }
    return $r('app.color.bg_pressed_neutral');
  }

  private iconColor(): ResourceColor {
    if (this.btnVariant === 'primary') {
      return Color.White;
    }
    if (this.btnVariant === 'tonal') {
      return $r('app.color.brand_primary');
    }
    return $r('app.color.text_primary');
  }

  build() {
    Button() {
      HmIcon({ iconKind: this.iconKind, iconSizeValue: this.iconSizeValue, iconColorValue: this.iconColor() })
    }
    .type(ButtonType.Circle)
    .width(this.buttonSize)
    .height(this.buttonSize)
    .padding(0)
    .backgroundColor(this.normalBg())
    .enabled(this.btnEnabled)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: AppTheme.PRESS_SCALE_ICON })
    .backgroundColor(this.isPressedNow ? (this.pressedBg()) : (this.normalBg()))
    .onTouch((ev: TouchEvent): void => {
      if (ev.type === TouchType.Down) {
        this.isPressedNow = true
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.isPressedNow = false
      }
    })
    .onClick((): void => {
      if (this.btnEnabled) {
        this.onAction();
      }
    })
  }
}

/** 悬浮按钮：支持按下缩放 + 阴影收缩，松开后随弹簧动画平滑恢复 */
@Component
export struct HmFabButton {
  @Prop isPrimaryFab: boolean = true;
  @Prop iconKind: string = 'plus';
  @State isTouchDown: boolean = false;

  onAction: () => void = () => {
  };

  build() {
    Button() {
      HmIcon({
        iconKind: this.iconKind,
        iconSizeValue: this.isPrimaryFab ? 26 : 20,
        iconColorValue: this.isPrimaryFab ? Color.White : $r('app.color.brand_primary')
      })
    }
    .type(ButtonType.Circle)
    .width(this.isPrimaryFab ? 56 : 44)
    .height(this.isPrimaryFab ? 56 : 44)
    .padding(0)
    .backgroundColor(this.isPrimaryFab
      ? (this.isTouchDown ? $r('app.color.brand_primary_pressed') : $r('app.color.brand_primary'))
      : $r('app.color.bg_card'))
    .border({ width: this.isPrimaryFab ? 0 : 1, color: $r('app.color.border_subtle') })
    .shadow({
      radius: this.isTouchDown ? 5 : (this.isPrimaryFab ? 16 : 10),
      color: this.isPrimaryFab ? '#330A59F7' : $r('app.color.shadow_card'),
      offsetX: 0,
      offsetY: this.isTouchDown ? 2 : 5
    })
    .animation({ duration: 180, curve: Curve.EaseOut })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .onTouch((event: TouchEvent): void => {
      if (event.type === TouchType.Down) {
        this.isTouchDown = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.isTouchDown = false;
      }
    })
    .onClick((): void => {
      this.onAction();
    })
  }
}

/** 选择胶囊（pill：选中蓝底白字；outline：选中浅蓝底蓝字蓝边；soft：选中浅蓝底蓝字无边框） */
@Component
export struct HmChip {
  @State isPressedNow: boolean = false
  @Prop labelText: string = '';
  @Prop isSelected: boolean = false;
  @Prop chipStyle: string = 'pill';
  @Prop chipHeight: number = 32;
  @Prop chipPaddingH: number = 13;
  @Prop chipFontSize: number = AppTheme.FONT_SMALL;

  onAction: () => void = () => {
  };

  private normalBg(): ResourceColor {
    if (!this.isSelected) {
      if (this.chipStyle === 'outline') {
        return $r('app.color.bg_card');
      }
      return $r('app.color.bg_subtle');
    }
    if (this.chipStyle === 'outline' || this.chipStyle === 'soft') {
      return $r('app.color.brand_soft');
    }
    return $r('app.color.brand_primary');
  }

  private pressedBg(): ResourceColor {
    if (this.isSelected) {
      if (this.chipStyle === 'outline' || this.chipStyle === 'soft') {
        return $r('app.color.brand_soft_pressed');
      }
      return $r('app.color.brand_primary_pressed');
    }
    return this.chipStyle === 'outline'
      ? $r('app.color.brand_soft')
      : $r('app.color.bg_pressed_neutral');
  }

  private textColor(): ResourceColor {
    if (this.isSelected) {
      return (this.chipStyle === 'outline' || this.chipStyle === 'soft')
        ? $r('app.color.brand_primary') : Color.White;
    }
    return $r('app.color.text_primary');
  }

  private borderColorValue(): ResourceColor {
    if (!this.isSelected && this.chipStyle === 'outline') {
      return $r('app.color.border_subtle');
    }
    if (this.isSelected && this.chipStyle === 'outline') {
      return $r('app.color.brand_primary');
    }
    return Color.Transparent;
  }

  build() {
    Text(this.labelText)
      .fontSize(this.chipFontSize)
      .fontWeight(this.isSelected ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.textColor())
      .textAlign(TextAlign.Center)
      .height(this.chipHeight)
      .padding({ left: this.chipPaddingH, right: this.chipPaddingH })
      .backgroundColor(this.normalBg())
      .border({ width: 1, color: this.borderColorValue() })
      .borderRadius(AppTheme.RADIUS_PILL)
      .maxLines(1)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: AppTheme.PRESS_SCALE_CHIP })
      .backgroundColor(this.isPressedNow ? (this.pressedBg()) : (this.normalBg()))
    .onTouch((ev: TouchEvent): void => {
      if (ev.type === TouchType.Down) {
        this.isPressedNow = true
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.isPressedNow = false
      }
    })
      .onClick((): void => {
        this.onAction();
      })
  }
}

/** 原生分段控件（浅灰轨道 + 白色选中滑块 + 蓝色强调文字） */
@Component
export struct HmSegmentBar {
  @Prop segmentLabels: string[] = [];
  @Prop selectedIndex: number = 0;
  @Prop segmentHeight: number = 34;
  @Prop selectedTextColor: ResourceColor = $r('app.color.brand_primary');

  onSelectIndex: (index: number) => void = (index: number): void => {
  };

  build() {
    Row({ space: 2 }) {
      ForEach(this.segmentLabels, (labelText: string, index: number) => {
        Text(labelText)
          .fontSize(AppTheme.FONT_SMALL)
          .fontWeight(this.selectedIndex === index ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.selectedIndex === index
            ? this.selectedTextColor : $r('app.color.text_secondary'))
          .textAlign(TextAlign.Center)
          .height(this.segmentHeight)
          .layoutWeight(1)
          .backgroundColor(this.selectedIndex === index
            ? $r('app.color.bg_card') : Color.Transparent)
          .borderRadius(AppTheme.RADIUS_SM)
          .shadow(this.selectedIndex === index
            ? { radius: 4, color: $r('app.color.shadow_card'), offsetX: 0, offsetY: 1 }
            : { radius: 0, color: Color.Transparent })
          .maxLines(1)
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.97 })
          .onClick((): void => {
            this.onSelectIndex(index);
          })
      }, (labelText: string, index: number): string =>
        `seg_${index}_${labelText}_${this.selectedIndex === index ? 1 : 0}`)
    }
    .width('100%')
    .padding(3)
    .backgroundColor($r('app.color.bg_subtle'))
    .borderRadius(AppTheme.RADIUS_MD)
  }
}

/** 原生设置式列表行（左侧图标可选 + 标题/副标题 + 右侧值/箭头） */
@Component
export struct HmListRow {
  @State isPressedNow: boolean = false
  @Prop rowTitle: string = '';
  @Prop rowSubtitle: string = '';
  @Prop trailingText: string = '';
  @Prop leadingIcon: string = '';
  @Prop showChevron: boolean = true;
  @Prop isDanger: boolean = false;

  onAction: () => void = () => {
  };

  build() {
    Row({ space: AppTheme.SPACE_MD }) {
      if (this.leadingIcon.length > 0) {
        HmIcon({
          iconKind: this.leadingIcon,
          iconSizeValue: 20,
          iconColorValue: this.isDanger ? $r('app.color.danger') : $r('app.color.brand_primary')
        })
      }
      Column({ space: 3 }) {
        Text(this.rowTitle)
          .fontSize(AppTheme.FONT_LIST_TITLE)
          .fontWeight(FontWeight.Normal)
          .fontColor(this.isDanger ? $r('app.color.danger') : $r('app.color.text_primary'))
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.rowSubtitle.length > 0) {
          Text(this.rowSubtitle)
            .fontSize(AppTheme.FONT_CAPTION)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (this.trailingText.length > 0) {
        Text(this.trailingText)
          .fontSize(AppTheme.FONT_SMALL)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (this.showChevron) {
        HmIcon({
          iconKind: 'right',
          iconSizeValue: 16,
          iconColorValue: $r('app.color.text_tertiary')
        })
      }
    }
    .width('100%')
    .padding({
      left: AppTheme.SPACE_LG,
      right: AppTheme.SPACE_LG,
      top: 13,
      bottom: 13
    })
    .alignItems(VerticalAlign.Center)
        .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.985 })
    .backgroundColor(this.isPressedNow ? ($r('app.color.bg_subtle')) : ($r('app.color.bg_card')))
    .onTouch((ev: TouchEvent): void => {
      if (ev.type === TouchType.Down) {
        this.isPressedNow = true
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.isPressedNow = false
      }
    })
    .onClick((): void => {
      this.onAction();
    })
  }
}

/** 分组标题（放在白色卡片上方，原生 13 号次级灰） */
@Component
export struct HmSectionTitle {
  @Prop sectionTitle: string = '';
  @Prop sectionHint: string = '';

  build() {
    Row() {
      Text(this.sectionTitle)
        .fontSize(AppTheme.FONT_SMALL)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
      if (this.sectionHint.length > 0) {
        Blank()
        Text(this.sectionHint)
          .fontSize(AppTheme.FONT_CAPTION)
          .fontColor($r('app.color.text_tertiary'))
      }
    }
    .width('100%')
    .padding({ left: AppTheme.SPACE_XS, right: AppTheme.SPACE_XS, bottom: AppTheme.SPACE_SM })
    .alignItems(VerticalAlign.Center)
  }
}
