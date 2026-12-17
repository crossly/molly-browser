import { createEmptyPerformanceSnapshot, PerformanceSnapshot } from '../engine/PerformanceMonitor';
import { UserAgentManager } from '../engine/UserAgentManager';
import { BrowserPalette } from '../theme/BrowserTheme';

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
    .width('100%').padding(14).borderRadius(14).backgroundColor(this.palette.cardBg)
    .border({ width: 0.5, color: this.palette.cardBorder }).alignItems(HorizontalAlign.Start)
  }
}

@Component
export struct PerformanceSheet {
  @Prop palette: BrowserPalette;
  @Prop snapshot: PerformanceSnapshot = createEmptyPerformanceSnapshot();
  @Prop bottomAvoidHeight: number = 16;
  @State statusFeedback: string = '';

  onDismiss: () => void = () => {};
  onOptimizeMemory: () => void = () => {};
  onPreconnectTopSites: () => void = () => {};

  private fmtMem(): string {
    const v = this.snapshot.estimatedMemorySavedMb;
    return v <= 0 ? '0 MB' : (Math.abs(v - Math.round(v)) < 0.05 ? `${Math.round(v)} MB` : `${v.toFixed(1)} MB`);
  }
  private fmtMs(ms: number): string { return ms <= 0 ? '--' : (ms >= 1000 ? `${(ms / 1000).toFixed(2)} s` : `${ms} ms`); }

  @Builder
  private EnginePill(icon: Resource, text: string, active: boolean) {
    Row({ space: 5 }) {
      Image(icon).width(13).height(13).fillColor(active ? this.palette.accent : this.palette.textSecondary)
      Text(text).fontSize(11).fontWeight(FontWeight.Medium).fontColor(active ? this.palette.accent : this.palette.textPrimary).maxLines(1)
    }
    .padding({ left: 10, right: 10, top: 6, bottom: 6 }).borderRadius(999).margin({ right: 8, bottom: 8 })
    .backgroundColor(active ? this.palette.accentSoftBg : this.palette.chipBg)
    .border({ width: 0.5, color: active ? this.palette.accent : this.palette.divider })
  }

  @Builder
  private ActionBtn(icon: Resource, label: string, primary: boolean, kind: string) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row({ space: 6 }) {
        Image(icon).width(16).height(16)
          .fillColor(primary ? (this.palette.isDark ? '#1F1F1F' : '#FFFFFF') : this.palette.textPrimary)
        Text(label).fontSize(13).fontWeight(FontWeight.Medium)
          .fontColor(primary ? (this.palette.isDark ? '#1F1F1F' : '#FFFFFF') : this.palette.textPrimary).maxLines(1)
      }.justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
    }
    .layoutWeight(1).height(44).borderRadius(12)
    .backgroundColor(primary ? this.palette.accent : this.palette.chipBg)
    .border({ width: primary ? 0 : 0.5, color: primary ? Color.Transparent : this.palette.cardBorder })
    .onClick(() => {
      if (kind === 'mem') { this.statusFeedback = '已触发后台非活跃标签休眠与内存回收'; this.onOptimizeMemory(); }
      else { this.statusFeedback = '已完成常用站点 DNS 与 TLS 连接预热'; this.onPreconnectTopSites(); }
    })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column().width('100%').height('100%').backgroundColor(this.palette.scrim).onClick(() => { this.onDismiss(); })
        .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.FastOutSlowIn }))

      Column({ space: 14 }) {
        Row() { Column().width(36).height(4).borderRadius(2).backgroundColor(this.palette.divider) }
          .width('100%').justifyContent(FlexAlign.Center).padding({ top: 10 })

        Row({ space: 10 }) {
          Row() { Image($r('app.media.ic_bolt')).width(20).height(20).fillColor(this.palette.accent) }
            .width(38).height(38).borderRadius(12).backgroundColor(this.palette.accentSoftBg)
            .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
          Column({ space: 2 }) {
            Text('Chromium 内核性能与省电中心').fontSize(16).fontWeight(FontWeight.Bold)
              .fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text('ArkWeb 实时内存回收、缓存与网络加速状态').fontSize(12)
              .fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Image($r('app.media.ic_close')).width(18).height(18).fillColor(this.palette.iconPrimary)
          }.width(34).height(34).backgroundColor(this.palette.chipBg).onClick(() => { this.onDismiss(); })
        }.width('100%').padding({ left: 18, right: 18 }).alignItems(VerticalAlign.Center)

        Column({ space: 10 }) {
          Row({ space: 10 }) {
            Column() {
              PerfMetricCard({
                palette: this.palette, icon: $r('app.media.ic_desktop'), label: '活跃 / 休眠标签',
                value: `${this.snapshot.liveWebTabs} / ${this.snapshot.sleepingTabs}`,
                sub: this.snapshot.incognitoTabs > 0 ? `共 ${this.snapshot.totalTabs} 个标签 · ${this.snapshot.incognitoTabs} 个无痕` : `共 ${this.snapshot.totalTabs} 个标签页`,
                accent: false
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
                palette: this.palette, icon: $r('app.media.ic_settings'), label: '追踪与脚本防护',
                value: `${this.snapshot.totalBlockedRequests}`,
                sub: this.snapshot.totalBlockedRequests > 0 ? '已自动过滤追踪请求' : '实时规则防护运行中', accent: false
              })
            }.layoutWeight(1)
            Column() {
              PerfMetricCard({
                palette: this.palette, icon: $r('app.media.ic_globe'), label: '平均加载耗时',
                value: this.fmtMs(this.snapshot.avgLoadMs),
                sub: this.snapshot.lastLoadMs > 0 ? `最近加载 ${this.fmtMs(this.snapshot.lastLoadMs)}` : '浏览网页后自动统计', accent: false
              })
            }.layoutWeight(1)
          }.width('100%')
        }.width('100%').padding({ left: 18, right: 18 })

        Column({ space: 8 }) {
          Text('内核运行状态').fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textSecondary).width('100%')
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            this.EnginePill($r('app.media.ic_settings'), 'ArkWeb Blink+V8', true)
            this.EnginePill($r('app.media.ic_bolt'), this.snapshot.bfCacheEnabled ? 'BFCache 已启用' : 'BFCache 已关闭', this.snapshot.bfCacheEnabled)
            this.EnginePill($r('app.media.ic_desktop'), this.snapshot.renderModeLabel, false)
            this.EnginePill($r('app.media.ic_globe'), `${UserAgentManager.getActiveDisplayName(false)}`, false)
          }.width('100%')
        }.width('100%').padding({ left: 18, right: 18 })

        if (this.statusFeedback.length > 0) {
          Row({ space: 8 }) {
            Image($r('app.media.ic_bolt')).width(14).height(14).fillColor(this.palette.success)
            Text(this.statusFeedback).fontSize(12).fontColor(this.palette.success).layoutWeight(1)
          }.width('100%').padding({ left: 18, right: 18 }).alignItems(VerticalAlign.Center)
            .transition(TransitionEffect.OPACITY.animation({ duration: 150, curve: Curve.FastOutSlowIn }))
        }

        Divider().strokeWidth(0.5).color(this.palette.divider)

        Row({ space: 10 }) {
          this.ActionBtn($r('app.media.ic_bolt'), '立即休眠后台标签', true, 'mem')
          this.ActionBtn($r('app.media.ic_refresh'), '预热常用站点连接', false, 'pre')
        }.width('100%').padding({ left: 18, right: 18, bottom: Math.max(16, this.bottomAvoidHeight + 8) })
      }
      .width('100%').constraintSize({ maxWidth: 520 }).backgroundColor(this.palette.surfaceElevated)
      .borderRadius({ topLeft: 24, topRight: 24, bottomLeft: 0, bottomRight: 0 })
      .border({ width: 0.5, color: this.palette.divider })
      .shadow({ radius: 32, color: this.palette.shadowColor, offsetX: 0, offsetY: -6 })
      .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.translate({ y: 48 }).animation({ duration: 220, curve: Curve.FastOutSlowIn })))
    }.width('100%').height('100%')
  }
}
