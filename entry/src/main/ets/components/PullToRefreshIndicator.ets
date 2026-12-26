import { BrowserPalette, fastMotion, MOTION_MICRO } from '../theme/BrowserTheme';
import { GLASS_SPECULAR_ARC_DARK, GLASS_SPECULAR_ARC_LIGHT, GlassSurface, glassSurface } from '../theme/GlassMaterial';
import { I18n, trLang } from '../theme/I18n';

@Component
export struct PullToRefreshIndicator {
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @Prop palette: BrowserPalette;
  @Prop pullDistanceVp: number = 0;
  @Prop thresholdVp: number = 152;
  @Prop isRefreshing: boolean = false;
  @Prop topBaseOffset: number = 12;

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }
  private isReached(): boolean { return this.pullDistanceVp >= this.thresholdVp; }
  private getPuckScale(): number { return this.isReached() ? 1.08 : (this.pullDistanceVp > 16 || this.isRefreshing ? 1.0 : 0.72); }

  private getVisualDropY(): number {
    if (this.isRefreshing) { return this.topBaseOffset + 42; }
    return this.pullDistanceVp <= 0 ? -56 : this.topBaseOffset + Math.round((this.pullDistanceVp / (this.pullDistanceVp + 135)) * 112);
  }

  private getIconAngle(): number {
    const progress = this.thresholdVp <= 0 ? 0 : Math.max(0, Math.min(1.2, this.pullDistanceVp / this.thresholdVp));
    return Math.min(340, progress * 320);
  }

  build() {
    Column({ space: 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        Stack({ alignContent: Alignment.TopStart }) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.isRefreshing) {
              LoadingProgress()
                .width(24)
                .height(24)
                .color(this.palette.accent)
            } else {
              SymbolGlyph($r('sys.symbol.arrow_clockwise')).fontSize(20).fontWeight(FontWeight.Medium)
                .fontColor([this.isReached() ? this.palette.accent : this.palette.iconPrimary])
                .rotate({ angle: this.getIconAngle() })
            }
          }.width('100%').height('100%')

          Column()
            .width('100%').height('42%')
            .linearGradient({
              direction: GradientDirection.Bottom,
              colors: this.palette.isDark ? GLASS_SPECULAR_ARC_DARK : GLASS_SPECULAR_ARC_LIGHT
            })
            .hitTestBehavior(HitTestMode.None)
        }
        .width('100%').height('100%').borderRadius(22).clip(true)
      }
      .width(44).height(44).borderRadius(22)
      .attributeModifier(glassSurface(GlassSurface.FLOATING_PILL, this.palette, {
        tintColor: this.isReached()
          ? (this.palette.isIncognito ? '#42C58AF9' : (this.palette.isDark ? '#4266B8FF' : '#33185EA8'))
          : undefined,
        shadowRadius: 18
      }))
      .scale({ x: this.getPuckScale(), y: this.getPuckScale() })
      .animation(fastMotion(MOTION_MICRO))

      if (this.pullDistanceVp > 48 || this.isRefreshing) {
        Text(this.isRefreshing ? this.t('正在刷新...', 'Refreshing...') : (this.isReached() ? this.t('松手刷新页面', 'Release to reload') : this.t('继续下拉刷新', 'Pull to reload')))
          .fontSize(11).fontWeight(FontWeight.Medium)
          .fontColor(this.isReached() || this.isRefreshing ? this.palette.accent : this.palette.textSecondary)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 }).borderRadius(12)
          .attributeModifier(glassSurface(GlassSurface.FLOATING_PILL, this.palette, {
            shadowRadius: 10
          }))
          .transition(TransitionEffect.OPACITY.animation(fastMotion(MOTION_MICRO)))
      }
    }
    .alignItems(HorizontalAlign.Center).translate({ y: this.getVisualDropY() })
    .opacity(this.pullDistanceVp > 10 || this.isRefreshing ? Math.min(1, this.isRefreshing ? 1 : this.pullDistanceVp / 56) : 0)
    .hitTestBehavior(HitTestMode.None)
    .animation(this.pullDistanceVp > 0 && !this.isRefreshing ? { duration: 0 } : fastMotion(MOTION_MICRO))
  }
}
