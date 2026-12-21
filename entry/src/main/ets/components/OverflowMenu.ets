import { deviceInfo } from '@kit.BasicServicesKit';
import { isBottomToolbar, ThemeMode, ToolbarPosition } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, createDefaultWindowSafeInsets, LayoutMetrics, WindowSafeInsets } from '../model/LayoutMetrics';
import { BrowserPalette, fastMotion, MOTION_MICRO, RADIUS_POPOVER, resolvePalette } from '../theme/BrowserTheme';
import { applyNativeDialogMaterial } from '../theme/GlassMaterial';
import { CircleIconBtn } from './OverlayPrimitives';

interface OverflowMenuDialogState {
  palette: BrowserPalette;
  toolbarPosition: ToolbarPosition;
  isNewTab: boolean;
  isBookmarked: boolean;
  isDesktopMode: boolean;
  isReaderMode: boolean;
  sleepingTabCount: number;
  activeDownloadCount: number;
  offlineCount: number;
  totalBlockedCount: number;
  adBlockEnabled: boolean;
  isSiteWhitelisted: boolean;
  mediaSnifferEnabled: boolean;
  sniffedMediaCount: number;
  layout: LayoutMetrics;
  reducedMotion: boolean;
  maxHeightVp: number;
}

interface OverflowMenuDialogActions {
  onNewTab: () => void;
  onNewIncognitoTab: () => void;
  onToggleBookmark: () => void;
  onToggleToolbarPosition: () => void;
  onToggleDesktopMode: () => void;
  onToggleReaderMode: () => void;
  onAddToSpeedDial: () => void;
  onReload: () => void;
  onOpenBookmarks: () => void;
  onOpenHistory: () => void;
  onOpenDownloads: () => void;
  onOpenOfflinePages: () => void;
  onSaveOfflinePage: () => void;
  onOpenFindInPage: () => void;
  onCopyUrl: () => void;
  onSharePage: () => void;
  onOpenPerformanceCenter: () => void;
  onOpenMediaSniff: () => void;
  onStartElementPicker: () => void;
  onOpenSettings: () => void;
}

function createDefaultOverflowMenuState(): OverflowMenuDialogState {
  return {
    palette: resolvePalette(ThemeMode.LIGHT, false, false),
    toolbarPosition: ToolbarPosition.BOTTOM,
    isNewTab: true,
    isBookmarked: false,
    isDesktopMode: false,
    isReaderMode: false,
    sleepingTabCount: 0,
    activeDownloadCount: 0,
    offlineCount: 0,
    totalBlockedCount: 0,
    adBlockEnabled: true,
    isSiteWhitelisted: false,
    mediaSnifferEnabled: false,
    sniffedMediaCount: 0,
    layout: createDefaultLayoutMetrics(),
    reducedMotion: false,
    maxHeightVp: 0
  };
}

function createNoopOverflowActions(): OverflowMenuDialogActions {
  return {
    onNewTab: () => {},
    onNewIncognitoTab: () => {},
    onToggleBookmark: () => {},
    onToggleToolbarPosition: () => {},
    onToggleDesktopMode: () => {},
    onToggleReaderMode: () => {},
    onAddToSpeedDial: () => {},
    onReload: () => {},
    onOpenBookmarks: () => {},
    onOpenHistory: () => {},
    onOpenDownloads: () => {},
    onOpenOfflinePages: () => {},
    onSaveOfflinePage: () => {},
    onOpenFindInPage: () => {},
    onCopyUrl: () => {},
    onSharePage: () => {},
    onOpenPerformanceCenter: () => {},
    onOpenMediaSniff: () => {},
    onStartElementPicker: () => {},
    onOpenSettings: () => {}
  };
}

@Component
struct OverflowMenuRow {
  @Prop palette: BrowserPalette;
  @Prop icon?: Resource = undefined;
  @Prop symbol?: Resource = undefined;
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop accentIcon: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row({ space: 14 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.symbol !== undefined) {
          SymbolGlyph(this.symbol)
            .fontSize(18)
            .fontColor([this.accentIcon ? this.palette.accent : this.palette.iconPrimary])
        } else if (this.icon !== undefined) {
          Image(this.icon)
            .width(20)
            .height(20)
            .fillColor(this.accentIcon ? this.palette.accent : this.palette.iconPrimary)
        }
      }.width(20).height(20)
      Column({ space: 2 }) {
        Text(this.title).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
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
  @Prop icon?: Resource = undefined;
  @Prop symbol?: Resource = undefined;
  @Prop active: boolean = false;
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  build() {
    CircleIconBtn({
      icon: this.icon,
      symbol: this.symbol,
      iconColor: !this.isEnabled ? this.palette.iconDisabled : (this.active ? this.palette.accent : this.palette.iconPrimary),
      btnBg: this.active && this.isEnabled ? this.palette.accentSoftBg : 'transparent',
      btnSize: 38, iconSize: 19, isEnabled: this.isEnabled,
      onTap: () => this.onTap()
    })
  }
}

@CustomDialog
struct OverflowMenuDialogHost {
  controller?: CustomDialogController;
  @State state: OverflowMenuDialogState = createDefaultOverflowMenuState();
  actions: OverflowMenuDialogActions = createNoopOverflowActions();
  registerStateSync: (fn: ((next: OverflowMenuDialogState) => void) | null) => void = () => {};
  onDialogClosed: () => void = () => {};

  private closing: boolean = false;

  aboutToAppear(): void {
    this.registerStateSync((next: OverflowMenuDialogState) => {
      this.state = next;
    });
  }

  aboutToDisappear(): void {
    this.registerStateSync(null);
    this.onDialogClosed();
  }

  private runAction(action: () => void): void {
    if (this.closing) { return; }
    this.closing = true;
    this.controller?.close();
    this.onDialogClosed();
    action();
  }

  private nextToolbarIcon(): Resource {
    return this.state.toolbarPosition === ToolbarPosition.BOTTOM_FIXED ? $r('app.media.ic_dock_top') : $r('app.media.ic_dock_bottom');
  }

  private nextToolbarTitle(): string {
    if (this.state.toolbarPosition === ToolbarPosition.SIDE_FLOATING) { return '切回常规工具栏'; }
    if (this.state.toolbarPosition === ToolbarPosition.BOTTOM) { return '切换至底部固定'; }
    if (this.state.toolbarPosition === ToolbarPosition.BOTTOM_FIXED) { return '工具栏移至顶部'; }
    return '工具栏移至底部悬浮';
  }

  private nextToolbarSub(): string {
    if (this.state.toolbarPosition === ToolbarPosition.SIDE_FLOATING) { return '关闭侧边悬浮并恢复常规工具栏布局'; }
    if (this.state.toolbarPosition === ToolbarPosition.BOTTOM) { return '全宽贴底布局，与网页清晰分隔'; }
    if (this.state.toolbarPosition === ToolbarPosition.BOTTOM_FIXED) { return '固定贴顶，下滑自动隐藏'; }
    return '底部悬浮胶囊，单手易触达';
  }

  build() {
    Column() {
      Scroll() {
        Column() {
          Row() {
            OverflowQuickStripButton({
              palette: this.state.palette,
              symbol: this.state.isBookmarked ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'),
              active: this.state.isBookmarked, isEnabled: !this.state.isNewTab,
              onTap: () => this.runAction(() => this.actions.onToggleBookmark())
            })
            OverflowQuickStripButton({
              palette: this.state.palette,
              icon: this.nextToolbarIcon(),
              active: true, isEnabled: true,
              onTap: () => this.runAction(() => this.actions.onToggleToolbarPosition())
            })
            OverflowQuickStripButton({
              palette: this.state.palette,
              symbol: $r('sys.symbol.book'),
              active: this.state.isReaderMode, isEnabled: !this.state.isNewTab,
              onTap: () => this.runAction(() => this.actions.onToggleReaderMode())
            })
            OverflowQuickStripButton({
              palette: this.state.palette,
              icon: $r('app.media.ic_desktop'),
              active: this.state.isDesktopMode, isEnabled: !this.state.isNewTab,
              onTap: () => this.runAction(() => this.actions.onToggleDesktopMode())
            })
            OverflowQuickStripButton({
              palette: this.state.palette,
              symbol: $r('sys.symbol.arrow_clockwise'),
              active: false, isEnabled: !this.state.isNewTab,
              onTap: () => this.runAction(() => this.actions.onReload())
            })
          }.width('100%').justifyContent(FlexAlign.SpaceAround)
            .padding({ left: 8, right: 8, top: 8, bottom: 8 }).backgroundColor(this.state.palette.glassOmniboxBg)
            .animation(fastMotion(MOTION_MICRO, this.state.reducedMotion))

          Divider().strokeWidth(0.5).color(this.state.palette.divider)
          OverflowMenuRow({
            palette: this.state.palette, symbol: $r('sys.symbol.plus'), title: '新标签页', subtitle: '', accentIcon: false,
            onTap: () => this.runAction(() => this.actions.onNewTab())
          })
          OverflowMenuRow({
            palette: this.state.palette, icon: $r('app.media.ic_incognito'), title: '新建无痕标签页', subtitle: '', accentIcon: false,
            onTap: () => this.runAction(() => this.actions.onNewIncognitoTab())
          })

          Divider().strokeWidth(0.5).color(this.state.palette.divider)
          OverflowMenuRow({
            palette: this.state.palette, icon: this.nextToolbarIcon(), title: this.nextToolbarTitle(),
            subtitle: this.nextToolbarSub(), accentIcon: true,
            onTap: () => this.runAction(() => this.actions.onToggleToolbarPosition())
          })

          Divider().strokeWidth(0.5).color(this.state.palette.divider)
          OverflowMenuRow({
            palette: this.state.palette, symbol: $r('sys.symbol.bookmark'), title: '书签', subtitle: '', accentIcon: false,
            onTap: () => this.runAction(() => this.actions.onOpenBookmarks())
          })
          OverflowMenuRow({
            palette: this.state.palette, symbol: $r('sys.symbol.clock'), title: '历史记录', subtitle: '', accentIcon: false,
            onTap: () => this.runAction(() => this.actions.onOpenHistory())
          })
          OverflowMenuRow({
            palette: this.state.palette, symbol: $r('sys.symbol.arrow_down_circle'), title: '下载内容',
            subtitle: this.state.activeDownloadCount > 0 ? `${this.state.activeDownloadCount} 个任务下载中` : '',
            accentIcon: this.state.activeDownloadCount > 0,
            onTap: () => this.runAction(() => this.actions.onOpenDownloads())
          })
          OverflowMenuRow({
            palette: this.state.palette, symbol: $r('sys.symbol.doc_text'), title: '离线网页',
            subtitle: this.state.offlineCount > 0 ? `已保存 ${this.state.offlineCount} 篇可无网阅读` : '',
            accentIcon: false,
            onTap: () => this.runAction(() => this.actions.onOpenOfflinePages())
          })

          if (!this.state.isNewTab) {
            Divider().strokeWidth(0.5).color(this.state.palette.divider)
            if (this.state.mediaSnifferEnabled) {
              OverflowMenuRow({
                palette: this.state.palette, symbol: $r('sys.symbol.play_fill'), title: '网页媒体嗅探',
                subtitle: this.state.sniffedMediaCount > 0 ? `已发现 ${this.state.sniffedMediaCount} 个可播放或下载资源` : '查看或重新扫描当前页视频资源',
                accentIcon: this.state.sniffedMediaCount > 0,
                onTap: () => this.runAction(() => this.actions.onOpenMediaSniff())
              })
            }
            if (this.state.adBlockEnabled && !this.state.isSiteWhitelisted) {
              OverflowMenuRow({
                palette: this.state.palette, symbol: $r('sys.symbol.checkmark_shield_fill'), title: '隐藏页面元素',
                subtitle: '点选页面中的顽固广告或浮层并永久屏蔽', accentIcon: false,
                onTap: () => this.runAction(() => this.actions.onStartElementPicker())
              })
            }
            OverflowMenuRow({
              palette: this.state.palette, symbol: $r('sys.symbol.book'),
              title: this.state.isReaderMode ? '退出阅读模式' : '进入阅读模式',
              subtitle: '提取正文，去除杂乱排版', accentIcon: this.state.isReaderMode,
              onTap: () => this.runAction(() => this.actions.onToggleReaderMode())
            })
            OverflowMenuRow({
              palette: this.state.palette, symbol: $r('sys.symbol.arrow_down_to_line'), title: '保存离线网页',
              subtitle: '归档本页内容，无网也能随时打开', accentIcon: false,
              onTap: () => this.runAction(() => this.actions.onSaveOfflinePage())
            })
            OverflowMenuRow({
              palette: this.state.palette, symbol: $r('sys.symbol.magnifyingglass'), title: '在页面中查找',
              subtitle: '', accentIcon: false,
              onTap: () => this.runAction(() => this.actions.onOpenFindInPage())
            })
            OverflowMenuRow({
              palette: this.state.palette, icon: $r('app.media.ic_share'), title: '分享当前网页',
              subtitle: '调起鸿蒙系统分享面板', accentIcon: false,
              onTap: () => this.runAction(() => this.actions.onSharePage())
            })
            OverflowMenuRow({
              palette: this.state.palette, symbol: $r('sys.symbol.rectangle_on_rectangle'), title: '复制当前网址',
              subtitle: '', accentIcon: false,
              onTap: () => this.runAction(() => this.actions.onCopyUrl())
            })
            OverflowMenuRow({
              palette: this.state.palette, symbol: $r('sys.symbol.plus_square'), title: '添加到主页快捷方式',
              subtitle: '', accentIcon: false,
              onTap: () => this.runAction(() => this.actions.onAddToSpeedDial())
            })
            OverflowMenuRow({
              palette: this.state.palette, icon: $r('app.media.ic_desktop'),
              title: this.state.isDesktopMode ? '切回移动版网页' : '请求桌面版网站',
              subtitle: this.state.isDesktopMode ? '当前：桌面电脑模式' : '当前：标准移动模式',
              accentIcon: this.state.isDesktopMode,
              onTap: () => this.runAction(() => this.actions.onToggleDesktopMode())
            })
          }

          Divider().strokeWidth(0.5).color(this.state.palette.divider)
          OverflowMenuRow({
            palette: this.state.palette, icon: $r('app.media.ic_speed'), title: '内核性能与省电中心',
            subtitle: `已防护 ${this.state.totalBlockedCount} 条 · 休眠 ${this.state.sleepingTabCount} 个标签`, accentIcon: false,
            onTap: () => this.runAction(() => this.actions.onOpenPerformanceCenter())
          })
          OverflowMenuRow({
            palette: this.state.palette, symbol: $r('sys.symbol.gearshape'), title: '设置',
            subtitle: '', accentIcon: false,
            onTap: () => this.runAction(() => this.actions.onOpenSettings())
          })
        }.width('100%')
      }
      .width('100%')
      .constraintSize({ maxHeight: this.state.maxHeightVp > 0 ? this.state.maxHeightVp : '72%' })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .borderRadius(RADIUS_POPOVER)
      .clip(true)
    }
    .width('100%')
    .borderRadius(RADIUS_POPOVER)
    .clip(true)
  }
}

@Component
export struct OverflowMenu {
  @StorageProp('windowWidthVp') @Watch('onGeometryChange') windowWidthVp: number = 0;
  @StorageProp('windowHeightVp') @Watch('syncDialogState') windowHeightVp: number = 0;
  @StorageProp('windowSafeInsets') @Watch('syncDialogState') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @StorageProp('reducedMotion') @Watch('syncDialogState') reducedMotion: boolean = false;
  @Prop @Watch('syncDialogState') palette: BrowserPalette;
  @Prop @Watch('onGeometryChange') toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop @Watch('syncDialogState') topMargin: number = 0;
  @Prop @Watch('syncDialogState') bottomMargin: number = 66;
  @Prop startPad: number = 10;
  @Prop endPad: number = 10;
  @Prop @Watch('syncDialogState') isNewTab: boolean = true;
  @Prop @Watch('syncDialogState') isBookmarked: boolean = false;
  @Prop @Watch('syncDialogState') isDesktopMode: boolean = false;
  @Prop @Watch('syncDialogState') isReaderMode: boolean = false;
  @Prop @Watch('syncDialogState') sleepingTabCount: number = 0;
  @Prop @Watch('syncDialogState') activeDownloadCount: number = 0;
  @Prop @Watch('syncDialogState') offlineCount: number = 0;
  @Prop @Watch('syncDialogState') totalBlockedCount: number = 0;
  @Prop @Watch('syncDialogState') adBlockEnabled: boolean = true;
  @Prop @Watch('syncDialogState') isSiteWhitelisted: boolean = false;
  @Prop @Watch('syncDialogState') mediaSnifferEnabled: boolean = false;
  @Prop @Watch('syncDialogState') sniffedMediaCount: number = 0;
  @Prop anchorLeft: boolean = false;
  @Prop @Watch('syncDialogState') layout: LayoutMetrics = createDefaultLayoutMetrics();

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

  private dialogState: OverflowMenuDialogState = createDefaultOverflowMenuState();
  private pushHostState: ((next: OverflowMenuDialogState) => void) | null = null;
  private dialogController: CustomDialogController | null = null;
  private dismissed: boolean = false;
  private openToken: number = 0;
  private openedThemeKey: string = '';

  aboutToAppear(): void {
    this.dismissed = false;
    this.syncDialogState();
    this.openDialog();
  }

  aboutToDisappear(): void {
    this.dismissed = true;
    this.openToken++;
    this.pushHostState = null;
    const ctrl = this.dialogController;
    this.dialogController = null;
    if (ctrl !== null) {
      try { ctrl.close(); } catch (_e) {}
    }
  }

  private resolveMaxHeightVp(): number {
    if (this.windowHeightVp <= 0) { return 0; }
    return Math.max(180, Math.round(
      this.windowHeightVp - this.windowSafeInsets.safeTop - this.windowSafeInsets.safeBottom - this.topMargin - this.bottomMargin - 16
    ));
  }

  private onGeometryChange(): void {
    if (this.dismissed || this.dialogController === null) { return; }
    const token = this.openToken;
    const ctrl = this.dialogController;
    this.dialogController = null;
    try { ctrl.close(); } catch (_e) {}
    this.notifyDismissOnce(token);
  }

  private syncDialogState(): void {
    if (!this.palette) { return; }
    const next: OverflowMenuDialogState = {
      palette: this.palette,
      toolbarPosition: this.toolbarPosition,
      isNewTab: this.isNewTab,
      isBookmarked: this.isBookmarked,
      isDesktopMode: this.isDesktopMode,
      isReaderMode: this.isReaderMode,
      sleepingTabCount: this.sleepingTabCount,
      activeDownloadCount: this.activeDownloadCount,
      offlineCount: this.offlineCount,
      totalBlockedCount: this.totalBlockedCount,
      adBlockEnabled: this.adBlockEnabled,
      isSiteWhitelisted: this.isSiteWhitelisted,
      mediaSnifferEnabled: this.mediaSnifferEnabled,
      sniffedMediaCount: this.sniffedMediaCount,
      layout: this.layout,
      reducedMotion: this.reducedMotion,
      maxHeightVp: this.resolveMaxHeightVp()
    };
    this.dialogState = next;
    const nextThemeKey = `${this.palette.isDark ? 1 : 0}_${this.palette.isIncognito ? 1 : 0}`;
    if (!this.dismissed && this.dialogController !== null && this.openedThemeKey.length > 0 && nextThemeKey !== this.openedThemeKey) {
      this.openToken++;
      const prev = this.dialogController;
      this.dialogController = null;
      this.pushHostState = null;
      try { prev.close(); } catch (_e) {}
      this.openDialog();
      return;
    }
    if (this.pushHostState !== null) {
      this.pushHostState(next);
    }
  }

  private notifyDismissOnce(token: number): void {
    if (this.dismissed || token !== this.openToken) { return; }
    this.dismissed = true;
    this.dialogController = null;
    this.onDismiss();
  }

  private resolveDialogWidth(): number {
    const preferred = this.layout.overflowMenuWidth;
    if (this.windowWidthVp > 24) {
      return Math.min(preferred, Math.round(this.windowWidthVp - 24));
    }
    return preferred;
  }

  private resolveDialogAlignment(): DialogAlignment {
    if (!isBottomToolbar(this.toolbarPosition) && this.toolbarPosition !== ToolbarPosition.SIDE_FLOATING) {
      return this.anchorLeft ? DialogAlignment.TopStart : DialogAlignment.TopEnd;
    }
    return this.anchorLeft ? DialogAlignment.BottomStart : DialogAlignment.BottomEnd;
  }

  private resolveDialogOffset(menuWidth: number): Offset {
    const basePad = this.anchorLeft ? this.startPad : this.endPad;
    let horizontalPad = basePad;
    if (this.toolbarPosition === ToolbarPosition.SIDE_FLOATING) {
      // Clear the 50vp collapsed side dock (14vp edge margin + 50vp dock + breathing room).
      const desired = basePad + 64;
      const maxPad = this.windowWidthVp > 0
        ? Math.max(basePad, Math.round(this.windowWidthVp - menuWidth - 12))
        : desired;
      horizontalPad = Math.min(desired, maxPad);
    }
    const dx = this.anchorLeft ? horizontalPad : -horizontalPad;
    const isTop = !isBottomToolbar(this.toolbarPosition) && this.toolbarPosition !== ToolbarPosition.SIDE_FLOATING;
    const dy = isTop ? this.topMargin : -this.bottomMargin;
    return { dx, dy };
  }

  private buildActions(): OverflowMenuDialogActions {
    return {
      onNewTab: () => this.onNewTab(),
      onNewIncognitoTab: () => this.onNewIncognitoTab(),
      onToggleBookmark: () => this.onToggleBookmark(),
      onToggleToolbarPosition: () => this.onToggleToolbarPosition(),
      onToggleDesktopMode: () => this.onToggleDesktopMode(),
      onToggleReaderMode: () => this.onToggleReaderMode(),
      onAddToSpeedDial: () => this.onAddToSpeedDial(),
      onReload: () => this.onReload(),
      onOpenBookmarks: () => this.onOpenBookmarks(),
      onOpenHistory: () => this.onOpenHistory(),
      onOpenDownloads: () => this.onOpenDownloads(),
      onOpenOfflinePages: () => this.onOpenOfflinePages(),
      onSaveOfflinePage: () => this.onSaveOfflinePage(),
      onOpenFindInPage: () => this.onOpenFindInPage(),
      onCopyUrl: () => this.onCopyUrl(),
      onSharePage: () => this.onSharePage(),
      onOpenPerformanceCenter: () => this.onOpenPerformanceCenter(),
      onOpenMediaSniff: () => this.onOpenMediaSniff(),
      onStartElementPicker: () => this.onStartElementPicker(),
      onOpenSettings: () => this.onOpenSettings()
    };
  }

  private openDialog(): void {
    const token = ++this.openToken;
    this.openedThemeKey = `${this.palette.isDark ? 1 : 0}_${this.palette.isIncognito ? 1 : 0}`;
    const dialogWidth = this.resolveDialogWidth();
    const alignment = this.resolveDialogAlignment();
    const offset = this.resolveDialogOffset(dialogWidth);
    const actions = this.buildActions();
    const matOpts: CustomDialogControllerOptions = applyNativeDialogMaterial(
      { builder: (): void => {} },
      this.palette,
      'popover',
      this.reducedMotion
    );

    let createdNative = false;
    if (deviceInfo.sdkApiVersion >= 26) {
      if (deviceInfo.apiAvailable('26.0.0')) {
        if (matOpts.systemMaterial !== undefined) {
          this.dialogController = new CustomDialogController({
            builder: OverflowMenuDialogHost({
              state: this.dialogState,
              actions: actions,
              registerStateSync: (fn: ((next: OverflowMenuDialogState) => void) | null) => {
                if (token === this.openToken) { this.pushHostState = fn; }
              },
              onDialogClosed: () => this.notifyDismissOnce(token)
            }),
            customStyle: false,
            cornerRadius: RADIUS_POPOVER,
            maskColor: this.palette.scrim,
            autoCancel: true,
            alignment: alignment,
            offset: offset,
            width: dialogWidth,
            systemMaterial: matOpts.systemMaterial,
            onWillDismiss: (action: DismissDialogAction) => {
              action.dismiss();
            }
          });
          createdNative = true;
        }
      }
    }

    if (!createdNative && deviceInfo.sdkApiVersion >= 19) {
      if (deviceInfo.apiAvailable(19)) {
        if (matOpts.backgroundBlurStyleOptions !== undefined) {
          this.dialogController = new CustomDialogController({
            builder: OverflowMenuDialogHost({
              state: this.dialogState,
              actions: actions,
              registerStateSync: (fn: ((next: OverflowMenuDialogState) => void) | null) => {
                if (token === this.openToken) { this.pushHostState = fn; }
              },
              onDialogClosed: () => this.notifyDismissOnce(token)
            }),
            customStyle: false,
            cornerRadius: RADIUS_POPOVER,
            maskColor: this.palette.scrim,
            autoCancel: true,
            alignment: alignment,
            offset: offset,
            width: dialogWidth,
            backgroundColor: matOpts.backgroundColor,
            backgroundBlurStyle: matOpts.backgroundBlurStyle,
            backgroundBlurStyleOptions: matOpts.backgroundBlurStyleOptions,
            onWillDismiss: (action: DismissDialogAction) => {
              action.dismiss();
            }
          });
          createdNative = true;
        }
      }
    }

    if (!createdNative) {
      this.dialogController = new CustomDialogController({
        builder: OverflowMenuDialogHost({
          state: this.dialogState,
          actions: actions,
          registerStateSync: (fn: ((next: OverflowMenuDialogState) => void) | null) => {
            if (token === this.openToken) { this.pushHostState = fn; }
          },
          onDialogClosed: () => this.notifyDismissOnce(token)
        }),
        customStyle: false,
        cornerRadius: RADIUS_POPOVER,
        maskColor: this.palette.scrim,
        autoCancel: true,
        alignment: alignment,
        offset: offset,
        width: dialogWidth,
        backgroundColor: matOpts.backgroundColor,
        backgroundBlurStyle: matOpts.backgroundBlurStyle,
        onWillDismiss: (action: DismissDialogAction) => {
          action.dismiss();
        }
      });
    }

    try {
      this.dialogController?.open();
    } catch (_e) {
      this.notifyDismissOnce(token);
    }
  }

  build() {
    Column().width(0).height(0)
  }
}
