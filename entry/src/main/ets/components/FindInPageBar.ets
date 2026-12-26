import { ToolbarPosition } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, popoverTransition, RADIUS_POPOVER } from '../theme/BrowserTheme';
import { GLASS_SPECULAR_ARC_DARK, GLASS_SPECULAR_ARC_LIGHT, GlassSurface, glassSurface } from '../theme/GlassMaterial';
import { I18n, trLang } from '../theme/I18n';
import { CircleIconBtn } from './OverlayPrimitives';

const FIND_INPUT_ID = 'molly_find_input';

@Component
export struct FindInPageBar {
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @StorageProp('reducedMotion') reducedMotion: boolean = false;
  @Prop palette: BrowserPalette;
  @Prop toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop safeLeft: number = 0;
  @Prop safeRight: number = 0;
  @Prop activeMatchOrdinal: number = 0;
  @Prop totalMatches: number = 0;
  @Prop searchDone: boolean = true;

  @State keyword: string = '';
  private focusRetryTimerId: number = -1;
  private searchDebounceTimerId: number = -1;
  private lastDispatchedQuery: string = '';

  onSearch: (keyword: string) => void = () => {};
  onPrev: () => void = () => {};
  onNext: () => void = () => {};
  onClose: () => void = () => {};

  aboutToDisappear(): void {
    if (this.focusRetryTimerId !== -1) {
      clearTimeout(this.focusRetryTimerId);
      this.focusRetryTimerId = -1;
    }
    if (this.searchDebounceTimerId !== -1) {
      clearTimeout(this.searchDebounceTimerId);
      this.searchDebounceTimerId = -1;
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

  private dispatchSearch(val: string, immediate: boolean): void {
    if (this.searchDebounceTimerId !== -1) {
      clearTimeout(this.searchDebounceTimerId);
      this.searchDebounceTimerId = -1;
    }
    if (val.trim().length === 0) {
      this.lastDispatchedQuery = '';
      this.onSearch('');
      return;
    }
    if (immediate) {
      this.lastDispatchedQuery = val;
      this.onSearch(val);
      return;
    }
    this.searchDebounceTimerId = setTimeout(() => {
      this.searchDebounceTimerId = -1;
      this.lastDispatchedQuery = val;
      this.onSearch(val);
    }, 120);
  }

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }

  private getMatchText(): string {
    if (this.keyword.trim().length === 0) { return ''; }
    if (this.totalMatches <= 0) { return this.searchDone ? '0/0' : '...'; }
    const clamped = Math.max(0, Math.min(this.totalMatches - 1, this.activeMatchOrdinal));
    return `${clamped + 1}/${this.totalMatches}`;
  }

  private resolvedWidthVp(): number {
    const availW = Math.max(240, Math.round(this.layout.widthVp - Math.max(12, this.safeLeft) - Math.max(12, this.safeRight)));
    return Math.min(Math.round(this.layout.widthVp * 0.94), this.layout.settingsMaxWidth, 560, availW);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        Row({ space: 6 }) {
          TextInput({ text: this.keyword, placeholder: this.t('在页面中查找...', 'Find in page...') })
            .id(FIND_INPUT_ID)
            .defaultFocus(true).enterKeyType(EnterKeyType.Search).fontSize(14).fontColor(this.palette.textPrimary)
            .placeholderColor(this.palette.textSecondary).caretColor(this.palette.accent)
            .backgroundColor(Color.Transparent).layoutWeight(1).height(38)
            .onAppear(() => this.scheduleFindFocus())
            .onChange((val: string) => {
              this.keyword = val;
              this.dispatchSearch(val, false);
            })
            .onSubmit(() => {
              if (this.keyword.trim().length === 0) { return; }
              if (this.searchDebounceTimerId !== -1 || this.lastDispatchedQuery !== this.keyword) {
                this.dispatchSearch(this.keyword, true);
              } else if (this.totalMatches > 0) {
                this.onNext();
              } else {
                this.dispatchSearch(this.keyword, true);
              }
            })

          if (this.keyword.trim().length > 0) {
            Text(this.getMatchText()).fontSize(12).margin({ right: 4 })
              .fontColor(this.totalMatches > 0 || !this.searchDone ? this.palette.textSecondary : this.palette.danger)
          }

          CircleIconBtn({
            symbol: $r('sys.symbol.chevron_up'),
            iconColor: (this.keyword.trim().length > 0 && this.totalMatches > 0) ? this.palette.iconPrimary : this.palette.iconDisabled,
            btnSize: 34, iconSize: 18, isEnabled: this.keyword.trim().length > 0 && this.totalMatches > 0,
            onTap: () => {
              if (this.searchDebounceTimerId !== -1 || this.lastDispatchedQuery !== this.keyword) {
                this.dispatchSearch(this.keyword, true);
              } else {
                this.onPrev();
              }
            }
          })
          CircleIconBtn({
            symbol: $r('sys.symbol.chevron_down'),
            iconColor: (this.keyword.trim().length > 0 && this.totalMatches > 0) ? this.palette.iconPrimary : this.palette.iconDisabled,
            btnSize: 34, iconSize: 18, isEnabled: this.keyword.trim().length > 0 && this.totalMatches > 0,
            onTap: () => {
              if (this.searchDebounceTimerId !== -1 || this.lastDispatchedQuery !== this.keyword) {
                this.dispatchSearch(this.keyword, true);
              } else {
                this.onNext();
              }
            }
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
    .width(this.resolvedWidthVp())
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
    .onClick(() => {})
    .transition(popoverTransition(this.reducedMotion))
  }
}
