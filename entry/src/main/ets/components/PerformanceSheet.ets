import { createEmptyPerformanceSnapshot, PerformanceSnapshot } from '../engine/PerformanceMonitor';
import { UserAgentManager } from '../engine/UserAgentManager';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, RADIUS_SUBCARD } from '../theme/BrowserTheme';
import { BottomSheetShell } from './OverlayPrimitives';

@Component
struct PerfMetricCard {
  @Prop palette: BrowserPalette;
  @Prop icon: Resource;
  @Prop label: string = '';
  @Prop value: string = '';
  @Prop sub: string = '';
  @Prop accent: boolean = false;

  build() {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Image(this.icon).width(15).height(15).fillColor(this.accent ? this.palette.accent : this.palette.iconPrimary)
        Text(this.label).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textSecondary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      }.width('100%').alignItems(VerticalAlign.Center)
      Text(this.value).fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.accent ? this.palette.accent : this.palette.textPrimary)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      Text(this.sub).fontSize(11).fontColor(this.palette.textSecondary)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
    }
    .width('100%').padding(14).borderRadius(RADIUS_SUBCARD).backgroundColor(this.palette.cardBg)
    .border({ width: 0.5, color: this.palette.cardBorder }).alignItems(HorizontalAlign.Start)
  }
}

@Component
struct PerfEnginePill {
  @Prop palette: BrowserPalette;
  @Prop icon: Resource;
  @Prop text: string = '';
  @Prop active: boolean = false;

  build() {
    Row({ space: 5 }) {
      Image(this.icon).width(13).height(13).fillColor(this.active ? this.palette.accent : this.palette.textSecondary)
      Text(this.text).fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.active ? this.palette.accent : this.palette.textPrimary).maxLines(1)
    }
    .padding({ left: 10, right: 10, top: 6, bottom: 6 }).borderRadius(999).margin({ right: 8, bottom: 8 })
    .backgroundColor(this.active ? this.palette.accentSoftBg : this.palette.chipBg)
    .border({ width: 0.5, color: this.active ? this.palette.accent : this.palette.divider })
  }
}

@Component
struct PerfActionBtn {
  @Prop palette: BrowserPalette;
  @Prop icon: Resource;
  @Prop label: string = '';
  @Prop primary: boolean = false;
  onTap: () => void = () => {};

  build() {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Row({ space: 6 }) {
        Image(this.icon).width(16).height(16).fillColor(this.primary ? this.palette.onAccent : this.palette.textPrimary)
        Text(this.label).fontSize(13).fontWeight(FontWeight.Medium)
          .fontColor(this.primary ? this.palette.onAccent : this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
      }.justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
    }
    .width('100%').height(42).padding({ left: 10, right: 10 }).borderRadius(21)
    .backgroundColor(this.primary ? this.palette.accent : this.palette.chipBg)
    .border({ width: this.primary ? 0 : 0.5, color: this.primary ? Color.Transparent : this.palette.cardBorder, radius: 21 })
    .onClick(() => this.onTap())
  }
}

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
              PerfMetricCard({
                palette: this.palette, icon: $r('app.media.ic_desktop'), label: '活跃 / 休眠标签',
                value: `${this.snapshot.liveWebTabs} / ${this.snapshot.sleepingTabs}`,
                sub: this.snapshot.incognitoTabs > 0 ? `共 ${this.snapshot.totalTabs} 个标签 · ${this.snapshot.incognitoTabs} 个无痕` : `共 ${this.snapshot.totalTabs} 个标签页`
              })
            }.layoutWeight(1)
            Column() {
              PerfMetricCard({
                palette: this.palette, icon: $r('app.media.ic_bolt'), label: '估算节省内存',
                value: this.fmtMem(), sub: '休眠释放 + 追踪防护', accent: true
              })
            }.layoutWeight(1)
          }.width('100%')

          Row({ space: 10 }) {
            Column() {
              PerfMetricCard({
                palette: this.palette, icon: $r('app.media.ic_shield'), label: '网页净化与追踪防护',
                value: `${this.snapshot.totalBlockedRequests}`,
                sub: this.snapshot.totalBlockedRequests > 0 ? '已自动过滤追踪请求' : '实时规则防护运行中'
              })
            }.layoutWeight(1)
            Column() {
              PerfMetricCard({
                palette: this.palette, icon: $r('app.media.ic_speed'), label: '平均加载耗时',
                value: this.fmtMs(this.snapshot.avgLoadMs),
                sub: this.snapshot.lastLoadMs > 0 ? `最近加载 ${this.fmtMs(this.snapshot.lastLoadMs)}` : '浏览网页后自动统计'
              })
            }.layoutWeight(1)
          }.width('100%')
        }.width('100%').padding({ left: 16, right: 16, top: 14 })

        Column({ space: 8 }) {
          Text('内核运行状态').fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textSecondary).width('100%')
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            PerfEnginePill({ palette: this.palette, icon: $r('app.media.ic_speed'), text: 'ArkWeb Blink+V8', active: true })
            PerfEnginePill({ palette: this.palette, icon: $r('app.media.ic_bolt'), text: this.snapshot.bfCacheEnabled ? 'BFCache 已启用' : 'BFCache 已关闭', active: this.snapshot.bfCacheEnabled })
            PerfEnginePill({ palette: this.palette, icon: $r('app.media.ic_desktop'), text: this.snapshot.renderModeLabel, active: false })
            PerfEnginePill({ palette: this.palette, icon: $r('app.media.ic_globe'), text: `${UserAgentManager.getActiveDisplayName(false)}`, active: false })
          }.width('100%')
        }.width('100%').padding({ left: 16, right: 16 })

        Divider().strokeWidth(0.5).color(this.palette.divider)

        Row({ space: 10 }) {
          Column() {
            PerfActionBtn({ palette: this.palette, icon: $r('app.media.ic_bolt'), label: '立即休眠后台标签', primary: true, onTap: () => this.onOptimizeMemory() })
          }.layoutWeight(1)
          Column() {
            PerfActionBtn({ palette: this.palette, icon: $r('app.media.ic_refresh'), label: '预热常用站点连接', primary: false, onTap: () => this.onPreconnectTopSites() })
          }.layoutWeight(1)
        }.width('100%').padding({ left: 16, right: 16 })
      }.width('100%')
    }
  }
}
