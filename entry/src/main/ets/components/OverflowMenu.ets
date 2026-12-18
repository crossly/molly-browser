import { ToolbarPosition } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, MOTION_MICRO, popoverTransition, RADIUS_POPOVER, scrimTransition } from '../theme/BrowserTheme';
import { CircleIconBtn } from './OverlayPrimitives';

@Component
export struct OverflowMenu {
  @Prop palette: BrowserPalette;
  @Prop toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop topMargin: number = 0;
  @Prop bottomMargin: number = 66;
  @Prop startPad: number = 10;
  @Prop endPad: number = 10;
  @Prop isNewTab: boolean = true;
  @Prop isBookmarked: boolean = false;
  @Prop isDesktopMode: boolean = false;
  @Prop isReaderMode: boolean = false;
  @Prop sleepingTabCount: number = 0;
  @Prop activeDownloadCount: number = 0;
  @Prop offlineCount: number = 0;
  @Prop totalBlockedCount: number = 0;
  @Prop adBlockEnabled: boolean = true;
  @Prop isSiteWhitelisted: boolean = false;
  @Prop mediaSnifferEnabled: boolean = false;
  @Prop sniffedMediaCount: number = 0;
  @Prop anchorLeft: boolean = false;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  onDismiss: () => void = () => {};
  onNewTab: () => void = () => {};
  onNewIncognitoTab: () => void = () => {};
  onToggleBookmark: () => void = () => {};
  onToggleToolbarPosition: () => void = () => {};
  onToggleDesktopMode: () => void = () => {};
  onToggleReaderMode: () => void = () => {};
  onAddToSpeedDial: () => void = () => {};
  onReload: () => void = () => {};
  onOpenBookmarks: () => void = () => {};
  onOpenHistory: () => void = () => {};
  onOpenDownloads: () => void = () => {};
  onOpenOfflinePages: () => void = () => {};
  onSaveOfflinePage: () => void = () => {};
  onOpenFindInPage: () => void = () => {};
  onCopyUrl: () => void = () => {};
  onSharePage: () => void = () => {};
  onOpenPerformanceCenter: () => void = () => {};
  onOpenMediaSniff: () => void = () => {};
  onStartElementPicker: () => void = () => {};
  onOpenSettings: () => void = () => {};

  @Builder
  private MenuRow(icon: Resource, title: string, subtitle: string, accentIcon: boolean, action: () => void) {
    Row({ space: 14 }) {
      Image(icon).width(20).height(20).fillColor(accentIcon ? this.palette.accent : this.palette.iconPrimary)
      Column({ space: 1 }) {
        Text(title).fontSize(15).fontColor(this.palette.textPrimary)
        if (subtitle.length > 0) {
          Text(subtitle).fontSize(11).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
    }.width('100%').padding({ left: 16, right: 16, top: 11, bottom: 11 }).alignItems(VerticalAlign.Center)
      .onClick(() => { this.onDismiss(); action(); })
  }

  @Builder
  private QuickStripButton(icon: Resource, active: boolean, enabled: boolean, action: () => void) {
    CircleIconBtn({
      icon: icon,
      iconColor: !enabled ? this.palette.iconDisabled : (active ? this.palette.accent : this.palette.iconPrimary),
      btnBg: active && enabled ? this.palette.accentSoftBg : 'transparent',
      btnSize: 38, iconSize: 19, isEnabled: enabled,
      onTap: () => { this.onDismiss(); action(); }
    })
  }

  private getMenuAlignment(): Alignment {
    return this.toolbarPosition === ToolbarPosition.TOP
      ? (this.anchorLeft ? Alignment.TopStart : Alignment.TopEnd)
      : (this.anchorLeft ? Alignment.BottomStart : Alignment.BottomEnd);
  }

  private nextToolbarIcon(): Resource {
    return this.toolbarPosition === ToolbarPosition.BOTTOM_FIXED ? $r('app.media.ic_dock_top') : $r('app.media.ic_dock_bottom');
  }
  private nextToolbarTitle(): string {
    if (this.toolbarPosition === ToolbarPosition.BOTTOM) { return '切换至底部固定'; }
    if (this.toolbarPosition === ToolbarPosition.BOTTOM_FIXED) { return '工具栏移至顶部'; }
    return '工具栏移至底部悬浮';
  }
  private nextToolbarSub(): string {
    if (this.toolbarPosition === ToolbarPosition.BOTTOM) { return '全宽贴底布局，与网页清晰分隔'; }
    if (this.toolbarPosition === ToolbarPosition.BOTTOM_FIXED) { return '固定贴顶，下滑自动隐藏'; }
    return '底部悬浮胶囊，单手易触达';
  }

  build() {
    Stack({ alignContent: this.getMenuAlignment() }) {
      Column()
        .width('100%').height('100%').backgroundColor(this.palette.scrim)
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .transition(scrimTransition()).onClick(() => this.onDismiss())

      Scroll() {
        Column() {
          Row() {
            this.QuickStripButton(this.isBookmarked ? $r('app.media.ic_star_filled') : $r('app.media.ic_star'), this.isBookmarked, !this.isNewTab, () => this.onToggleBookmark())
            this.QuickStripButton(this.nextToolbarIcon(), true, true, () => this.onToggleToolbarPosition())
            this.QuickStripButton($r('app.media.ic_reader'), this.isReaderMode, !this.isNewTab, () => this.onToggleReaderMode())
            this.QuickStripButton($r('app.media.ic_desktop'), this.isDesktopMode, !this.isNewTab, () => this.onToggleDesktopMode())
            this.QuickStripButton($r('app.media.ic_refresh'), false, !this.isNewTab, () => this.onReload())
          }.width('100%').justifyContent(FlexAlign.SpaceAround)
            .padding({ left: 8, right: 8, top: 8, bottom: 8 }).backgroundColor(this.palette.cardBg)
            .animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn })

          Divider().strokeWidth(0.5).color(this.palette.divider)
          this.MenuRow($r('app.media.ic_add'), '新标签页', '', false, () => this.onNewTab())
          this.MenuRow($r('app.media.ic_incognito'), '新建无痕标签页', '', false, () => this.onNewIncognitoTab())

          Divider().strokeWidth(0.5).color(this.palette.divider)
          this.MenuRow(
            this.nextToolbarIcon(),
            this.nextToolbarTitle(),
            this.nextToolbarSub(),
            true, () => this.onToggleToolbarPosition()
          )

          Divider().strokeWidth(0.5).color(this.palette.divider)
          this.MenuRow($r('app.media.ic_bookmarks'), '书签', '', false, () => this.onOpenBookmarks())
          this.MenuRow($r('app.media.ic_history'), '历史记录', '', false, () => this.onOpenHistory())
          this.MenuRow($r('app.media.ic_download'), '下载内容',
            this.activeDownloadCount > 0 ? `${this.activeDownloadCount} 个任务下载中` : '',
            this.activeDownloadCount > 0, () => this.onOpenDownloads())
          this.MenuRow($r('app.media.ic_reader'), '离线网页',
            this.offlineCount > 0 ? `已保存 ${this.offlineCount} 篇可无网阅读` : '',
            false, () => this.onOpenOfflinePages())

          if (!this.isNewTab) {
            Divider().strokeWidth(0.5).color(this.palette.divider)
            if (this.mediaSnifferEnabled) {
              this.MenuRow(
                $r('app.media.ic_video'),
                '网页媒体嗅探',
                this.sniffedMediaCount > 0 ? `已发现 ${this.sniffedMediaCount} 个可播放或下载资源` : '查看或重新扫描当前页视频资源',
                this.sniffedMediaCount > 0,
                () => this.onOpenMediaSniff()
              )
            }
            if (this.adBlockEnabled && !this.isSiteWhitelisted) {
              this.MenuRow(
                $r('app.media.ic_shield'),
                '隐藏页面元素',
                '点选页面中的顽固广告或浮层并永久屏蔽',
                false,
                () => this.onStartElementPicker()
              )
            }
            this.MenuRow($r('app.media.ic_reader'), this.isReaderMode ? '退出阅读模式' : '进入阅读模式', '提取正文，去除杂乱排版', this.isReaderMode, () => this.onToggleReaderMode())
            this.MenuRow($r('app.media.ic_download'), '保存离线网页', '归档本页内容，无网也能随时打开', false, () => this.onSaveOfflinePage())
            this.MenuRow($r('app.media.ic_find'), '在页面中查找', '', false, () => this.onOpenFindInPage())
            this.MenuRow($r('app.media.ic_share'), '分享当前网页', '调起鸿蒙系统分享面板', false, () => this.onSharePage())
            this.MenuRow($r('app.media.ic_copy'), '复制当前网址', '', false, () => this.onCopyUrl())
            this.MenuRow($r('app.media.ic_home'), '添加到主页快捷方式', '', false, () => this.onAddToSpeedDial())
            this.MenuRow($r('app.media.ic_desktop'), this.isDesktopMode ? '切回移动版网页' : '请求桌面版网站',
              this.isDesktopMode ? '当前：桌面电脑模式' : '当前：标准移动模式', this.isDesktopMode, () => this.onToggleDesktopMode())
          }

          Divider().strokeWidth(0.5).color(this.palette.divider)
          this.MenuRow($r('app.media.ic_speed'), '内核性能与省电中心',
            `已防护 ${this.totalBlockedCount} 条 · 休眠 ${this.sleepingTabCount} 个标签`, false, () => this.onOpenPerformanceCenter())
          this.MenuRow($r('app.media.ic_settings'), '设置', '', false, () => this.onOpenSettings())
        }.width('100%')
      }
      .width(this.layout.overflowMenuWidth).constraintSize({ maxHeight: this.layout.isCompactHeight ? '84%' : '78%' }).scrollBar(BarState.Off)
      .borderRadius(RADIUS_POPOVER).clip(true).backgroundColor(this.palette.surfaceElevated)
      .border({ width: 0.6, color: this.palette.divider })
      .shadow({ radius: 28, color: this.palette.shadowColor, offsetX: 0, offsetY: 8 })
      .margin({
        top: this.topMargin,
        bottom: this.bottomMargin,
        left: this.anchorLeft ? this.startPad : 0, right: this.anchorLeft ? 0 : this.endPad
      })
      .transition(popoverTransition()).onClick(() => {})
    }.width('100%').height('100%').expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
