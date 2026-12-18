import { BrowserPalette, MOTION_MICRO } from '../theme/BrowserTheme';

@Component
export struct PullToRefreshIndicator {
  @Prop palette: BrowserPalette;
  @Prop pullDistanceVp: number = 0;
  @Prop thresholdVp: number = 108;
  @Prop isRefreshing: boolean = false;
  @Prop topBaseOffset: number = 12;

  private isReached(): boolean { return this.pullDistanceVp >= this.thresholdVp; }
  private getPuckScale(): number { return this.isReached() ? 1.08 : (this.pullDistanceVp > 10 || this.isRefreshing ? 1.0 : 0.72); }

  private getVisualDropY(): number {
    if (this.isRefreshing) { return this.topBaseOffset + 42; }
    return this.pullDistanceVp <= 0 ? -56 : this.topBaseOffset + Math.round((this.pullDistanceVp / (this.pullDistanceVp + 95)) * 108);
  }

  private getIconAngle(): number {
    if (this.isRefreshing) { return 360; }
    const progress = this.thresholdVp <= 0 ? 0 : Math.max(0, Math.min(1.25, this.pullDistanceVp / this.thresholdVp));
    return Math.min(340, progress * 310);
  }

  build() {
    Column({ space: 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image($r('app.media.ic_refresh')).width(22).height(22)
          .fillColor(this.isReached() || this.isRefreshing ? this.palette.accent : this.palette.iconPrimary)
          .rotate({ angle: this.getIconAngle() })
          .animation(this.isRefreshing ? { duration: 720, curve: Curve.Linear, iterations: -1 } : { duration: 60, curve: Curve.Linear })
      }
      .width(44).height(44).borderRadius(22).backgroundColor(this.palette.surfaceElevated)
      .border({ width: this.isReached() ? 1.5 : 0.6, color: this.isReached() ? this.palette.accent : this.palette.divider })
      .shadow({ radius: 18, color: this.palette.shadowColor, offsetX: 0, offsetY: 4 })
      .scale({ x: this.getPuckScale(), y: this.getPuckScale() })
      .animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn })

      if (this.pullDistanceVp > 28 || this.isRefreshing) {
        Text(this.isRefreshing ? '正在刷新...' : (this.isReached() ? '松手刷新页面' : '继续下拉刷新'))
          .fontSize(11).fontWeight(FontWeight.Medium)
          .fontColor(this.isReached() || this.isRefreshing ? this.palette.accent : this.palette.textSecondary)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 }).borderRadius(12)
          .backgroundColor(this.palette.surfaceElevated).border({ width: 0.5, color: this.palette.divider })
          .shadow({ radius: 10, color: this.palette.shadowColor, offsetX: 0, offsetY: 2 })
          .transition(TransitionEffect.OPACITY.animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn }))
      }
    }
    .alignItems(HorizontalAlign.Center).translate({ y: this.getVisualDropY() })
    .opacity(this.pullDistanceVp > 8 || this.isRefreshing ? Math.min(1, this.isRefreshing ? 1 : this.pullDistanceVp / 42) : 0)
    .hitTestBehavior(HitTestMode.None)
    .animation(this.pullDistanceVp > 0 && !this.isRefreshing ? { duration: 40, curve: Curve.Linear } : { duration: MOTION_MICRO, curve: Curve.FastOutSlowIn })
  }
}
