import { ToolbarPosition } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, fastMotion, MOTION_MICRO, popoverTransition, RADIUS_POPOVER, scrimTransition } from '../theme/BrowserTheme';
import { GlassSurface, glassSurface } from '../theme/GlassMaterial';
import { CircleIconBtn } from './OverlayPrimitives';

@Component
struct OverflowMenuRow {
  @Prop palette: BrowserPalette;
  @Prop icon: Resource;
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop accentIcon: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row({ space: 14 }) {
      Image(this.icon).width(20).height(20).fillColor(this.accentIcon ? this.palette.accent : this.palette.iconPrimary)
      Column({ space: 1 }) {
        Text(this.title).fontSize(15).fontColor(this.palette.textPrimary)
        if (this.subtitle.length > 0) {
          Text(this.subtitle).fontSize(11).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
    }.width('100%').padding({ left: 16, right: 16, top: 11, bottom: 11 }).alignItems(VerticalAlign.Center)
      .onClick(() => this.onTap())
  }
}

@Component
struct OverflowQuickStripButton {
  @Prop palette: BrowserPalette;
  @Prop icon: Resource;
  @Prop active: boolean = false;
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  build() {
    CircleIconBtn({
      icon: this.icon,
      iconColor: !this.isEnabled ? this.palette.iconDisabled : (this.active ? this.palette.accent : this.palette.iconPrimary),
      btnBg: this.active && this.isEnabled ? this.palette.accentSoftBg : 'transparent',
      btnSize: 38, iconSize: 19, isEnabled: this.isEnabled,
      onTap: () => this.onTap()
    })
  }
}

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

  private getMenuAlignment(): Alignment {
    return this.toolbarPosition === ToolbarPosition.TOP
      ? (this.anchorLeft ? Alignment.TopStart : Alignment.TopEnd)
      : (this.anchorLeft ? Alignment.BottomStart : Alignment.BottomEnd);
  }

  private nextToolbarIcon(): Resource {
    return this.toolbarPosition === ToolbarPosition.BOTTOM_FIXED ? $r('app.media.ic_dock_top') : $r('app.media.ic_dock_bottom');
  }
  private nextToolbarTitle(): string {
    if (this.toolbarPosition === ToolbarPosition.SIDE_FLOATING) { return '切回常规工具栏'; }
    if (this.toolbarPosition === ToolbarPosition.BOTTOM) { return '切换至底部固定'; }
    if (this.toolbarPosition === ToolbarPosition.BOTTOM_FIXED) { return '工具栏移至顶部'; }
    return '工具栏移至底部悬浮';
  }
  private nextToolbarSub(): string {
    if (this.toolbarPosition === ToolbarPosition.SIDE_FLOATING) { return '关闭侧边悬浮并恢复常规工具栏布局'; }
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

      Column() {
        Scroll() {
          Column() {
          Row() {
            OverflowQuickStripButton({
              palette: this.palette,
              icon: this.isBookmarked ? $r('app.media.ic_star_filled') : $r('app.media.ic_star'),
              active: this.isBookmarked, isEnabled: !this.isNewTab,
              onTap: () => { this.onDismiss(); this.onToggleBookmark(); }
            })
            OverflowQuickStripButton({
              palette: this.palette,
              icon: this.nextToolbarIcon(),
              active: true, isEnabled: true,
              onTap: () => { this.onDismiss(); this.onToggleToolbarPosition(); }
            })
            OverflowQuickStripButton({
              palette: this.palette,
              icon: $r('app.media.ic_reader'),
              active: this.isReaderMode, isEnabled: !this.isNewTab,
              onTap: () => { this.onDismiss(); this.onToggleReaderMode(); }
            })
            OverflowQuickStripButton({
              palette: this.palette,
              icon: $r('app.media.ic_desktop'),
              active: this.isDesktopMode, isEnabled: !this.isNewTab,
              onTap: () => { this.onDismiss(); this.onToggleDesktopMode(); }
            })
            OverflowQuickStripButton({
              palette: this.palette,
              icon: $r('app.media.ic_refresh'),
              active: false, isEnabled: !this.isNewTab,
              onTap: () => { this.onDismiss(); this.onReload(); }
            })
          }.width('100%').justifyContent(FlexAlign.SpaceAround)
            .padding({ left: 8, right: 8, top: 8, bottom: 8 }).backgroundColor(this.palette.glassOmniboxBg)
            .animation(fastMotion(MOTION_MICRO))

          Divider().strokeWidth(0.5).color(this.palette.divider)
          OverflowMenuRow({
            palette: this.palette, icon: $r('app.media.ic_add'), title: '新标签页', subtitle: '', accentIcon: false,
            onTap: () => { this.onDismiss(); this.onNewTab(); }
          })
          OverflowMenuRow({
            palette: this.palette, icon: $r('app.media.ic_incognito'), title: '新建无痕标签页', subtitle: '', accentIcon: false,
            onTap: () => { this.onDismiss(); this.onNewIncognitoTab(); }
          })

          Divider().strokeWidth(0.5).color(this.palette.divider)
          OverflowMenuRow({
            palette: this.palette, icon: this.nextToolbarIcon(), title: this.nextToolbarTitle(),
            subtitle: this.nextToolbarSub(), accentIcon: true,
            onTap: () => { this.onDismiss(); this.onToggleToolbarPosition(); }
          })

          Divider().strokeWidth(0.5).color(this.palette.divider)
          OverflowMenuRow({
            palette: this.palette, icon: $r('app.media.ic_bookmarks'), title: '书签', subtitle: '', accentIcon: false,
            onTap: () => { this.onDismiss(); this.onOpenBookmarks(); }
          })
          OverflowMenuRow({
            palette: this.palette, icon: $r('app.media.ic_history'), title: '历史记录', subtitle: '', accentIcon: false,
            onTap: () => { this.onDismiss(); this.onOpenHistory(); }
          })
          OverflowMenuRow({
            palette: this.palette, icon: $r('app.media.ic_download'), title: '下载内容',
            subtitle: this.activeDownloadCount > 0 ? `${this.activeDownloadCount} 个任务下载中` : '',
            accentIcon: this.activeDownloadCount > 0,
            onTap: () => { this.onDismiss(); this.onOpenDownloads(); }
          })
          OverflowMenuRow({
            palette: this.palette, icon: $r('app.media.ic_reader'), title: '离线网页',
            subtitle: this.offlineCount > 0 ? `已保存 ${this.offlineCount} 篇可无网阅读` : '',
            accentIcon: false,
            onTap: () => { this.onDismiss(); this.onOpenOfflinePages(); }
          })

          if (!this.isNewTab) {
            Divider().strokeWidth(0.5).color(this.palette.divider)
            if (this.mediaSnifferEnabled) {
              OverflowMenuRow({
                palette: this.palette, icon: $r('app.media.ic_video'), title: '网页媒体嗅探',
                subtitle: this.sniffedMediaCount > 0 ? `已发现 ${this.sniffedMediaCount} 个可播放或下载资源` : '查看或重新扫描当前页视频资源',
                accentIcon: this.sniffedMediaCount > 0,
                onTap: () => { this.onDismiss(); this.onOpenMediaSniff(); }
              })
            }
            if (this.adBlockEnabled && !this.isSiteWhitelisted) {
              OverflowMenuRow({
                palette: this.palette, icon: $r('app.media.ic_shield'), title: '隐藏页面元素',
                subtitle: '点选页面中的顽固广告或浮层并永久屏蔽', accentIcon: false,
                onTap: () => { this.onDismiss(); this.onStartElementPicker(); }
              })
            }
            OverflowMenuRow({
              palette: this.palette, icon: $r('app.media.ic_reader'),
              title: this.isReaderMode ? '退出阅读模式' : '进入阅读模式',
              subtitle: '提取正文，去除杂乱排版', accentIcon: this.isReaderMode,
              onTap: () => { this.onDismiss(); this.onToggleReaderMode(); }
            })
            OverflowMenuRow({
              palette: this.palette, icon: $r('app.media.ic_download'), title: '保存离线网页',
              subtitle: '归档本页内容，无网也能随时打开', accentIcon: false,
              onTap: () => { this.onDismiss(); this.onSaveOfflinePage(); }
            })
            OverflowMenuRow({
              palette: this.palette, icon: $r('app.media.ic_find'), title: '在页面中查找',
              subtitle: '', accentIcon: false,
              onTap: () => { this.onDismiss(); this.onOpenFindInPage(); }
            })
            OverflowMenuRow({
              palette: this.palette, icon: $r('app.media.ic_share'), title: '分享当前网页',
              subtitle: '调起鸿蒙系统分享面板', accentIcon: false,
              onTap: () => { this.onDismiss(); this.onSharePage(); }
            })
            OverflowMenuRow({
              palette: this.palette, icon: $r('app.media.ic_copy'), title: '复制当前网址',
              subtitle: '', accentIcon: false,
              onTap: () => { this.onDismiss(); this.onCopyUrl(); }
            })
            OverflowMenuRow({
              palette: this.palette, icon: $r('app.media.ic_home'), title: '添加到主页快捷方式',
              subtitle: '', accentIcon: false,
              onTap: () => { this.onDismiss(); this.onAddToSpeedDial(); }
            })
            OverflowMenuRow({
              palette: this.palette, icon: $r('app.media.ic_desktop'),
              title: this.isDesktopMode ? '切回移动版网页' : '请求桌面版网站',
              subtitle: this.isDesktopMode ? '当前：桌面电脑模式' : '当前：标准移动模式',
              accentIcon: this.isDesktopMode,
              onTap: () => { this.onDismiss(); this.onToggleDesktopMode(); }
            })
          }

          Divider().strokeWidth(0.5).color(this.palette.divider)
          OverflowMenuRow({
            palette: this.palette, icon: $r('app.media.ic_speed'), title: '内核性能与省电中心',
            subtitle: `已防护 ${this.totalBlockedCount} 条 · 休眠 ${this.sleepingTabCount} 个标签`, accentIcon: false,
            onTap: () => { this.onDismiss(); this.onOpenPerformanceCenter(); }
          })
          OverflowMenuRow({
            palette: this.palette, icon: $r('app.media.ic_settings'), title: '设置',
            subtitle: '', accentIcon: false,
            onTap: () => { this.onDismiss(); this.onOpenSettings(); }
          })
        }.width('100%')
        }
        .width('100%').constraintSize({ maxHeight: this.layout.isCompactHeight ? '84%' : '78%' }).scrollBar(BarState.Off)
        .borderRadius(RADIUS_POPOVER).clip(true)
      }
      .width(this.layout.overflowMenuWidth)
      .borderRadius(RADIUS_POPOVER)
      .attributeModifier(glassSurface(GlassSurface.MENU_POPOVER, this.palette))
      .margin({
        top: this.topMargin,
        bottom: this.bottomMargin,
        left: this.anchorLeft ? this.startPad : 0, right: this.anchorLeft ? 0 : this.endPad
      })
      .transition(popoverTransition()).onClick(() => {})
    }.width('100%').height('100%').expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
