import { isBottomToolbar, ToolbarPosition } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, popoverTransition, RADIUS_POPOVER } from '../theme/BrowserTheme';
import { CircleIconBtn } from './OverlayPrimitives';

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

  onSearch: (keyword: string) => void = () => {};
  onPrev: () => void = () => {};
  onNext: () => void = () => {};
  onClose: () => void = () => {};

  private getMatchText(): string {
    if (this.keyword.trim().length === 0) { return ''; }
    return this.totalMatches === 0 ? '0/0' : `${this.activeMatchOrdinal + 1}/${this.totalMatches}`;
  }

  build() {
    Row({ space: 6 }) {
      TextInput({ text: this.keyword, placeholder: '在页面中查找...' })
        .defaultFocus(true).fontSize(14).fontColor(this.palette.textPrimary)
        .placeholderColor(this.palette.textSecondary).caretColor(this.palette.accent)
        .backgroundColor(Color.Transparent).layoutWeight(1).height(38)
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
        icon: $r('app.media.ic_chevron_up'), iconColor: this.totalMatches > 0 ? this.palette.iconPrimary : this.palette.iconDisabled,
        btnSize: 34, iconSize: 20, isEnabled: this.totalMatches > 0, onTap: () => this.onPrev()
      })
      CircleIconBtn({
        icon: $r('app.media.ic_chevron_down'), iconColor: this.totalMatches > 0 ? this.palette.iconPrimary : this.palette.iconDisabled,
        btnSize: 34, iconSize: 20, isEnabled: this.totalMatches > 0, onTap: () => this.onNext()
      })
      CircleIconBtn({ icon: $r('app.media.ic_close'), iconColor: this.palette.iconPrimary, btnSize: 34, iconSize: 18, onTap: () => this.onClose() })
    }
    .width('94%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
    .height(50).padding({ left: 12, right: 8 })
    .borderRadius(RADIUS_POPOVER)
    .backgroundColor(this.palette.surfaceElevated)
    .border({ width: 0.6, color: this.palette.divider })
    .shadow({ radius: 20, color: this.palette.shadowColor, offsetX: 0, offsetY: 4 })
    .margin({
      top: this.toolbarPosition === ToolbarPosition.TOP ? 6 : 0,
      bottom: this.toolbarPosition !== ToolbarPosition.TOP ? 8 : 0,
      left: this.safeLeft,
      right: this.safeRight
    })
    .transition(popoverTransition())
  }
}
