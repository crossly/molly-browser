import { ToolbarPosition } from '../model/BrowserTypes';
import { BrowserPalette } from '../theme/BrowserTheme';

@Component
export struct FindInPageBar {
  @Prop palette: BrowserPalette;
  @Prop toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop topAvoidHeight: number = 36;
  @Prop bottomAvoidHeight: number = 16;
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

      if (this.keyword.trim().length > 0) {
        Text(this.getMatchText()).fontSize(12).margin({ right: 4 })
          .fontColor(this.totalMatches > 0 ? this.palette.textSecondary : this.palette.danger)
      }

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Image($r('app.media.ic_chevron_up')).width(20).height(20)
          .fillColor(this.totalMatches > 0 ? this.palette.iconPrimary : this.palette.iconDisabled)
      }.width(34).height(34).backgroundColor(Color.Transparent).enabled(this.totalMatches > 0).onClick(() => this.onPrev())

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Image($r('app.media.ic_chevron_down')).width(20).height(20)
          .fillColor(this.totalMatches > 0 ? this.palette.iconPrimary : this.palette.iconDisabled)
      }.width(34).height(34).backgroundColor(Color.Transparent).enabled(this.totalMatches > 0).onClick(() => this.onNext())

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Image($r('app.media.ic_close')).width(18).height(18).fillColor(this.palette.iconPrimary)
      }.width(34).height(34).backgroundColor(Color.Transparent).onClick(() => this.onClose())
    }
    .width(this.toolbarPosition === ToolbarPosition.BOTTOM ? '94%' : '100%')
    .height(50).padding({ left: 12, right: 8 })
    .borderRadius(this.toolbarPosition === ToolbarPosition.BOTTOM ? 25 : 0)
    .backgroundColor(this.palette.surfaceElevated)
    .border({ width: this.toolbarPosition === ToolbarPosition.BOTTOM ? 0.8 : { bottom: 0.5 }, color: this.palette.divider })
    .shadow({ radius: 18, color: this.palette.shadowColor, offsetX: 0, offsetY: 4 })
    .margin({ top: 0, bottom: this.toolbarPosition === ToolbarPosition.BOTTOM ? 8 : 0 })
    .transition(TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.FastOutSlowIn }))
  }
}
