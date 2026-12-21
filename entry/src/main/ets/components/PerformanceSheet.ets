import { createEmptyPerformanceSnapshot, PerformanceSnapshot } from '../engine/PerformanceMonitor';
import { UserAgentManager } from '../engine/UserAgentManager';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, RADIUS_SUBCARD } from '../theme/BrowserTheme';
import { BottomSheetShell } from './OverlayPrimitives';

@Component
export struct PerformanceSheet {
  @Prop palette: BrowserPalette;
  @Prop snapshot: PerformanceSnapshot = createEmptyPerformanceSnapshot();
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  onDismiss: () => void = () => {};
  onOptimizeMemory: () => void = () => {};
  onPreconnectTopSites: () => void = () => {};

  private fmtMem(): string {
    const v = this.snapshot.estimatedMemorySavedMb;
    return v <= 0 ? '0 MB' : (Math.abs(v - Math.round(v)) < 0.05 ? `${Math.round(v)} MB` : `${v.toFixed(1)} MB`);
  }

  private fmtMs(ms: number): string {
    return ms <= 0 ? '--' : (ms >= 1000 ? `${(ms / 1000).toFixed(2)} s` : `${ms} ms`);
  }

  @Builder private MetricCard(icon: Resource, label: string, valueFn: () => string, subFn: () => string, accent: boolean = false) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Image(icon).width(15).height(15).fillColor(accent ? this.palette.accent : this.palette.iconPrimary)
        Text(label).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textSecondary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      }.width('100%').alignItems(VerticalAlign.Center)
      Text(valueFn()).fontSize(20).fontWeight(FontWeight.Bold).fontColor(accent ? this.palette.accent : this.palette.textPrimary)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      Text(subFn()).fontSize(11).fontColor(this.palette.textSecondary)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
    }
    .width('100%').padding(14).borderRadius(RADIUS_SUBCARD).backgroundColor(this.palette.cardBg)
    .border({ width: 0.5, color: this.palette.cardBorder }).alignItems(HorizontalAlign.Start)
  }

  @Builder private EnginePill(icon: Resource, textFn: () => string, activeFn: () => boolean) {
    Row({ space: 5 }) {
      Image(icon).width(13).height(13).fillColor(activeFn() ? this.palette.accent : this.palette.textSecondary)
      Text(textFn()).fontSize(11).fontWeight(FontWeight.Medium).fontColor(activeFn() ? this.palette.accent : this.palette.textPrimary).maxLines(1)
    }
    .padding({ left: 10, right: 10, top: 6, bottom: 6 }).borderRadius(999).margin({ right: 8, bottom: 8 })
    .backgroundColor(activeFn() ? this.palette.accentSoftBg : this.palette.chipBg)
    .border({ width: 0.5, color: activeFn() ? this.palette.accent : this.palette.divider })
  }

  @Builder private ActionBtn(icon: Resource, label: string, primary: boolean, onTap: () => void) {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Row({ space: 6 }) {
        Image(icon).width(16).height(16).fillColor(primary ? this.palette.onAccent : this.palette.textPrimary)
        Text(label).fontSize(13).fontWeight(FontWeight.Medium)
          .fontColor(primary ? this.palette.onAccent : this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
      }.justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
    }
    .width('100%').height(42).padding({ left: 10, right: 10 }).borderRadius(21)
    .backgroundColor(primary ? this.palette.accent : this.palette.chipBg)
    .border({ width: primary ? 0 : 0.5, color: primary ? Color.Transparent : this.palette.cardBorder, radius: 21 })
    .onClick(() => onTap())
  }

  build() {
    BottomSheetShell({
      palette: this.palette, maxWidth: this.layout.sheetMaxWidth,
      title: '内核性能与省电中心', subtitle: 'ArkWeb 实时内存回收、缓存与网络加速状态',
      showCloseButton: true, onDismiss: () => this.onDismiss()
    }) {
      Column({ space: 14 }) {
        Column({ space: 10 }) {
          Row({ space: 10 }) {
            Column() {
              this.MetricCard(
                $r('app.media.ic_desktop'), '活跃 / 休眠标签',
                () => `${this.snapshot.liveWebTabs} / ${this.snapshot.sleepingTabs}`,
                () => this.snapshot.incognitoTabs > 0
                  ? `共 ${this.snapshot.totalTabs} 个标签 · ${this.snapshot.incognitoTabs} 个无痕`
                  : `共 ${this.snapshot.totalTabs} 个标签页`
              )
            }.layoutWeight(1)
            Column() {
              this.MetricCard(
                $r('app.media.ic_bolt'), '估算节省内存',
                () => this.fmtMem(),
                () => '休眠释放 + 追踪防护',
                true
              )
            }.layoutWeight(1)
          }.width('100%')

          Row({ space: 10 }) {
            Column() {
              this.MetricCard(
                $r('app.media.ic_shield'), '网页净化与追踪防护',
                () => `${this.snapshot.totalBlockedRequests}`,
                () => this.snapshot.totalBlockedRequests > 0 ? '已自动过滤追踪请求' : '实时规则防护运行中'
              )
            }.layoutWeight(1)
            Column() {
              this.MetricCard(
                $r('app.media.ic_speed'), '平均加载耗时',
                () => this.fmtMs(this.snapshot.avgLoadMs),
                () => this.snapshot.lastLoadMs > 0 ? `最近加载 ${this.fmtMs(this.snapshot.lastLoadMs)}` : '浏览网页后自动统计'
              )
            }.layoutWeight(1)
          }.width('100%')
        }.width('100%').padding({ left: 16, right: 16, top: 14 })

        Column({ space: 8 }) {
          Text('内核运行状态').fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textSecondary).width('100%')
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            this.EnginePill($r('app.media.ic_speed'), () => 'ArkWeb Blink+V8', () => true)
            this.EnginePill($r('app.media.ic_bolt'), () => this.snapshot.bfCacheEnabled ? 'BFCache 已启用' : 'BFCache 已关闭', () => this.snapshot.bfCacheEnabled)
            this.EnginePill($r('app.media.ic_desktop'), () => this.snapshot.renderModeLabel, () => false)
            this.EnginePill($r('app.media.ic_globe'), () => `${UserAgentManager.getActiveDisplayName(false)}`, () => false)
          }.width('100%')
        }.width('100%').padding({ left: 16, right: 16 })

        Divider().strokeWidth(0.5).color(this.palette.divider)

        Row({ space: 10 }) {
          Column() {
            this.ActionBtn($r('app.media.ic_bolt'), '立即休眠后台标签', true, () => this.onOptimizeMemory())
          }.layoutWeight(1)
          Column() {
            this.ActionBtn($r('app.media.ic_refresh'), '预热常用站点连接', false, () => this.onPreconnectTopSites())
          }.layoutWeight(1)
        }.width('100%').padding({ left: 16, right: 16 })
      }.width('100%')
    }
  }
}
