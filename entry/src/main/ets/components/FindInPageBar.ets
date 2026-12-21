import { ToolbarPosition } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, popoverTransition, RADIUS_POPOVER } from '../theme/BrowserTheme';
import { GLASS_SPECULAR_ARC_DARK, GLASS_SPECULAR_ARC_LIGHT, GlassSurface, glassSurface } from '../theme/GlassMaterial';
import { CircleIconBtn } from './OverlayPrimitives';

const FIND_INPUT_ID = 'molly_find_input';

@Component
export struct FindInPageBar {
  @Prop palette: BrowserPalette;
  @Prop toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop safeLeft: number = 0;
  @Prop safeRight: number = 0;
  @Prop activeMatchOrdinal: number = 0;
  @Prop totalMatches: number = 0;

  @State keyword: string = '';
  private focusRetryTimerId: number = -1;

  onSearch: (keyword: string) => void = () => {};
  onPrev: () => void = () => {};
  onNext: () => void = () => {};
  onClose: () => void = () => {};

  aboutToDisappear(): void {
    if (this.focusRetryTimerId !== -1) {
      clearTimeout(this.focusRetryTimerId);
      this.focusRetryTimerId = -1;
    }
  }

  private requestFindInputFocus(): void {
    try {
      this.getUIContext().getFocusController().requestFocus(FIND_INPUT_ID);
    } catch (_e) {}
  }

  private scheduleFindFocus(): void {
    this.requestFindInputFocus();
    if (this.focusRetryTimerId !== -1) { clearTimeout(this.focusRetryTimerId); }
    this.focusRetryTimerId = setTimeout(() => {
      this.focusRetryTimerId = -1;
      this.requestFindInputFocus();
    }, 180);
  }

  private getMatchText(): string {
    if (this.keyword.trim().length === 0) { return ''; }
    return this.totalMatches === 0 ? '0/0' : `${this.activeMatchOrdinal + 1}/${this.totalMatches}`;
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        Row({ space: 6 }) {
          TextInput({ text: this.keyword, placeholder: '在页面中查找...' })
            .id(FIND_INPUT_ID)
            .defaultFocus(true).fontSize(14).fontColor(this.palette.textPrimary)
            .placeholderColor(this.palette.textSecondary).caretColor(this.palette.accent)
            .backgroundColor(Color.Transparent).layoutWeight(1).height(38)
            .onAppear(() => this.scheduleFindFocus())
            .onChange((val: string) => {
              this.keyword = val;
              this.onSearch(val);
            })
            .onSubmit(() => {
              if (this.totalMatches > 0) { this.onNext(); }
            })

          if (this.keyword.trim().length > 0) {
            Text(this.getMatchText()).fontSize(12).margin({ right: 4 })
              .fontColor(this.totalMatches > 0 ? this.palette.textSecondary : this.palette.danger)
          }

          CircleIconBtn({
            symbol: $r('sys.symbol.chevron_up'), iconColor: this.totalMatches > 0 ? this.palette.iconPrimary : this.palette.iconDisabled,
            btnSize: 34, iconSize: 18, isEnabled: this.totalMatches > 0, onTap: () => this.onPrev()
          })
          CircleIconBtn({
            symbol: $r('sys.symbol.chevron_down'), iconColor: this.totalMatches > 0 ? this.palette.iconPrimary : this.palette.iconDisabled,
            btnSize: 34, iconSize: 18, isEnabled: this.totalMatches > 0, onTap: () => this.onNext()
          })
          CircleIconBtn({ symbol: $r('sys.symbol.xmark'), iconColor: this.palette.iconPrimary, btnSize: 34, iconSize: 16, onTap: () => this.onClose() })
        }
        .width('100%').height('100%').padding({ left: 12, right: 8 })
        .alignItems(VerticalAlign.Center)

        Column()
          .width('100%').height('40%')
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: this.palette.isDark ? GLASS_SPECULAR_ARC_DARK : GLASS_SPECULAR_ARC_LIGHT
          })
          .hitTestBehavior(HitTestMode.None)
      }
      .width('100%').height('100%').borderRadius(RADIUS_POPOVER).clip(true)
    }
    .width('94%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
    .height(50)
    .borderRadius(RADIUS_POPOVER)
    .attributeModifier(glassSurface(GlassSurface.FLOATING_PILL, this.palette, {
      shadowRadius: 20
    }))
    .margin({
      top: this.toolbarPosition === ToolbarPosition.TOP ? 6 : 0,
      bottom: this.toolbarPosition !== ToolbarPosition.TOP ? 8 : 0,
      left: this.safeLeft,
      right: this.safeRight
    })
    .transition(popoverTransition())
  }
}
