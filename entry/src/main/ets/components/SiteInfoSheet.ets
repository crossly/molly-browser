import { ToolbarPosition } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { UserAgentManager } from '../engine/UserAgentManager';

@Component
struct SiteTogglePillRow {
  @Prop palette: BrowserPalette;
  @Prop icon: Resource;
  @Prop title: string = '';
  @Prop sub: string = '';
  @Prop pill: string = '';
  @Prop active: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image(this.icon).width(18).height(18).fillColor(this.active ? this.palette.accent : this.palette.iconPrimary)
      }.width(36).height(36).borderRadius(18).backgroundColor(this.active ? this.palette.accentSoftBg : this.palette.chipBg)

      Column({ space: 2 }) {
        Text(this.title).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
        Text(this.sub).fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Text(this.pill).fontSize(12).fontWeight(FontWeight.Medium)
        .fontColor(this.active ? this.palette.accent : this.palette.textPrimary)
        .padding({ left: 12, right: 12, top: 6, bottom: 6 }).borderRadius(14)
        .backgroundColor(this.active ? this.palette.accentSoftBg : this.palette.chipBg)
    }
    .width('100%').padding({ left: 16, right: 14, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
    .onClick(() => this.onTap())
  }
}

@Component
export struct SiteInfoSheet {
  @Prop palette: BrowserPalette;
  @Prop toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop topAvoidHeight: number = 36;
  @Prop bottomAvoidHeight: number = 16;
  @Prop currentUrl: string = '';
  @Prop pageTitle: string = '';
  @Prop blockedCount: number = 0;
  @Prop isSiteWhitelisted: boolean = false;
  @Prop isReaderModeActive: boolean = false;
  @Prop isDesktopMode: boolean = false;
  @Prop isMuted: boolean = false;
  @Prop textZoom: number = 100;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  @State confirmingClear: boolean = false;
  @State clearedFeedback: boolean = false;
  @State copiedFeedback: boolean = false;

  onDismiss: () => void = () => {};
  onToggleSiteWhitelist: () => void = () => {};
  onToggleReaderMode: () => void = () => {};
  onToggleDesktopMode: () => void = () => {};
  onToggleMute: () => void = () => {};
  onChangeTextZoom: (nextZoom: number) => void = () => {};
  onClearSiteData: () => void = () => {};
  onCopyUrl: () => void = () => {};

  private isSecure(): boolean { return UrlHelper.isSecureUrl(this.currentUrl); }

  private getHost(): string {
    const h = UrlHelper.formatDisplayHost(this.currentUrl);
    return h.length > 0 ? h : (this.pageTitle.trim().length > 0 ? this.pageTitle.trim() : '当前页面');
  }

  private getShieldSub(): string {
    if (this.isSiteWhitelisted) return '已将此站点加入白名单 · 暂停防护';
    return this.blockedCount > 0 ? `本页已过滤 ${this.blockedCount} 个追踪脚本请求` : '已开启防护 · 本地过滤追踪脚本';
  }

  build() {
    Stack({ alignContent: this.toolbarPosition === ToolbarPosition.TOP ? Alignment.Top : Alignment.Bottom }) {
      Column().width('100%').height('100%').backgroundColor(this.palette.scrim).onClick(() => { this.onDismiss(); })

      Column() {
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            Image(this.isSecure() ? $r('app.media.ic_lock') : $r('app.media.ic_globe'))
              .width(20).height(20).fillColor(this.isSecure() ? this.palette.success : this.palette.danger)
          }.width(40).height(40).borderRadius(20).backgroundColor(this.palette.chipBg)

          Column({ space: 3 }) {
            Row({ space: 6 }) {
              Text(this.isSecure() ? '连接安全' : '连接未加密')
                .fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.isSecure() ? this.palette.success : this.palette.danger)
              Text(this.isSecure() ? 'HTTPS' : 'HTTP')
                .fontSize(10).fontWeight(FontWeight.Bold).fontColor(this.isSecure() ? this.palette.success : this.palette.danger)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(8).backgroundColor(this.palette.chipBg)
            }.alignItems(VerticalAlign.Center)
            Text(this.getHost()).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)

          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Image($r('app.media.ic_close')).width(18).height(18).fillColor(this.palette.textSecondary)
          }.width(34).height(34).backgroundColor(Color.Transparent).onClick(() => { this.onDismiss(); })
        }.width('100%').padding({ left: 16, right: 12, top: 14, bottom: 10 }).alignItems(VerticalAlign.Center)

        if (this.currentUrl.length > 0) {
          Row({ space: 8 }) {
            Text(this.currentUrl).fontSize(11).lineHeight(16).fontColor(this.palette.textSecondary)
              .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            Row({ space: 4 }) {
              Image($r('app.media.ic_copy')).width(13).height(13).fillColor(this.copiedFeedback ? this.palette.success : this.palette.accent)
              Text(this.copiedFeedback ? '已复制' : '复制').fontSize(11).fontWeight(FontWeight.Medium)
                .fontColor(this.copiedFeedback ? this.palette.success : this.palette.accent)
            }
            .padding({ left: 8, right: 8, top: 5, bottom: 5 }).borderRadius(12).backgroundColor(this.palette.accentSoftBg)
            .onClick(() => { this.copiedFeedback = true; this.onCopyUrl(); })
          }.width('100%').padding({ left: 16, right: 14, top: 0, bottom: 12 }).alignItems(VerticalAlign.Center)
        }

        Divider().strokeWidth(0.5).color(this.palette.divider)

        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            Image($r('app.media.ic_bolt')).width(19).height(19)
              .fillColor(this.isSiteWhitelisted ? this.palette.textSecondary : this.palette.accent)
          }.width(36).height(36).borderRadius(18).backgroundColor(this.isSiteWhitelisted ? this.palette.chipBg : this.palette.accentSoftBg)

          Column({ space: 2 }) {
            Row({ space: 6 }) {
              Text('网页净化与追踪防护').fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
              if (!this.isSiteWhitelisted && this.blockedCount > 0) {
                Text(`${this.blockedCount}`).fontSize(11).fontWeight(FontWeight.Bold).fontColor(this.palette.accent)
                  .padding({ left: 6, right: 6, top: 1, bottom: 1 }).borderRadius(9).backgroundColor(this.palette.accentSoftBg)
              }
            }.alignItems(VerticalAlign.Center)
            Text(this.getShieldSub()).fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)

          Toggle({ type: ToggleType.Switch, isOn: !this.isSiteWhitelisted }).selectedColor(this.palette.accent)
            .onChange((enabled: boolean) => { if (!enabled !== this.isSiteWhitelisted) this.onToggleSiteWhitelist(); })
        }.width('100%').padding({ left: 16, right: 14, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)

        Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 64, right: 16 })

        SiteTogglePillRow({
          palette: this.palette, icon: $r('app.media.ic_find'), title: '阅读模式',
          sub: this.isReaderModeActive ? '已开启纯净阅读排版，点击可退出' : '一键净化正文，屏蔽多余排版干扰',
          pill: this.isReaderModeActive ? '已开启' : '开启', active: this.isReaderModeActive,
          onTap: () => this.onToggleReaderMode()
        })

        Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 64, right: 16 })

        SiteTogglePillRow({
          palette: this.palette, icon: $r('app.media.ic_desktop'), title: '浏览器 User-Agent',
          sub: `当前：${UserAgentManager.getActiveDisplayName(this.isDesktopMode)}`,
          pill: this.isDesktopMode ? '切回移动版' : '切至桌面版', active: this.isDesktopMode,
          onTap: () => this.onToggleDesktopMode()
        })

        Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 64, right: 16 })

        SiteTogglePillRow({
          palette: this.palette, icon: $r('app.media.ic_volume_off'), title: '标签页静音',
          sub: this.isMuted ? '已静音此标签页的所有音频与视频声音' : '点击可屏蔽此页面自动播放的声音',
          pill: this.isMuted ? '已静音' : '静音', active: this.isMuted,
          onTap: () => this.onToggleMute()
        })

        Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 64, right: 16 })

        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            Image($r('app.media.ic_reader')).width(18).height(18)
              .fillColor(this.textZoom !== 100 ? this.palette.accent : this.palette.iconPrimary)
          }.width(36).height(36).borderRadius(18).backgroundColor(this.textZoom !== 100 ? this.palette.accentSoftBg : this.palette.chipBg)

          Column({ space: 2 }) {
            Text('网页文字缩放').fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            Text('点击百分比可一键还原 100%').fontSize(12).fontColor(this.palette.textSecondary)
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)

          Row({ space: 6 }) {
            Button('-').width(30).height(30).fontSize(16).fontColor(this.palette.textPrimary)
              .backgroundColor(this.palette.chipBg).borderRadius(15).enabled(this.textZoom > 75)
              .onClick(() => this.onChangeTextZoom(Math.max(75, this.textZoom - 10)))
            Text(`${this.textZoom}%`).fontSize(12).fontWeight(FontWeight.Medium)
              .fontColor(this.textZoom !== 100 ? this.palette.accent : this.palette.textPrimary)
              .width(42).textAlign(TextAlign.Center)
              .onClick(() => this.onChangeTextZoom(100))
            Button('+').width(30).height(30).fontSize(16).fontColor(this.palette.textPrimary)
              .backgroundColor(this.palette.chipBg).borderRadius(15).enabled(this.textZoom < 150)
              .onClick(() => this.onChangeTextZoom(Math.min(150, this.textZoom + 10)))
          }.alignItems(VerticalAlign.Center)
        }.width('100%').padding({ left: 16, right: 14, top: 11, bottom: 11 }).alignItems(VerticalAlign.Center)

        Divider().strokeWidth(0.5).color(this.palette.divider)

        if (this.confirmingClear) {
          Column({ space: 10 }) {
            Text(`确认清除 ${this.getHost()} 的缓存与 Cookie？这可能会退出当前登录状态。`)
              .fontSize(12).lineHeight(18).fontColor(this.palette.textSecondary).width('100%')
            Row({ space: 8 }) {
              Blank()
              Button('取消').height(32).fontSize(13).fontColor(this.palette.textSecondary)
                .backgroundColor(this.palette.chipBg).borderRadius(16).padding({ left: 14, right: 14 })
                .onClick(() => { this.confirmingClear = false; })
              Button('确认清除').height(32).fontSize(13).fontColor('#FFFFFF')
                .backgroundColor(this.palette.danger).borderRadius(16).padding({ left: 14, right: 14 })
                .onClick(() => { this.confirmingClear = false; this.clearedFeedback = true; this.onClearSiteData(); })
            }.width('100%')
          }.width('100%').padding({ left: 16, right: 14, top: 12, bottom: 14 }).backgroundColor(this.palette.cardBg)
        } else {
          Row({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              Image($r('app.media.ic_delete')).width(18).height(18)
                .fillColor(this.clearedFeedback ? this.palette.success : this.palette.danger)
            }.width(36).height(36).borderRadius(18).backgroundColor(this.palette.chipBg)
            Column({ space: 2 }) {
              Text(this.clearedFeedback ? '已清除此站点缓存与 Cookie' : '清除此站点缓存 / Cookie')
                .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.clearedFeedback ? this.palette.success : this.palette.danger)
              Text(this.clearedFeedback ? '刷新页面后将以全新会话加载' : '仅清理站点数据，解决加载异常或退出登录')
                .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          }
          .width('100%').padding({ left: 16, right: 14, top: 12, bottom: 14 }).alignItems(VerticalAlign.Center)
          .onClick(() => { if (!this.clearedFeedback) this.confirmingClear = true; })
        }
      }
      .width('92%').constraintSize({ maxWidth: this.layout.sheetMaxWidth }).borderRadius(20).clip(true)
      .backgroundColor(this.palette.surfaceElevated).border({ width: 0.6, color: this.palette.divider })
      .shadow({ radius: 28, color: this.palette.shadowColor, offsetX: 0, offsetY: 8 })
      .margin({ top: this.toolbarPosition === ToolbarPosition.TOP ? 58 : 0, bottom: this.toolbarPosition === ToolbarPosition.BOTTOM ? 68 : 0 })
      .transition(TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.scale({ x: 0.94, y: 0.94 }).animation({ duration: 180, curve: Curve.FastOutSlowIn })))
    }
    .width('100%').height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
