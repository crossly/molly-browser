import { webview } from '@kit.ArkWeb';
import { pasteboard } from '@kit.BasicServicesKit';
import { KeyboardAvoidMode, window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import {
  AdBlockSubscription, BookmarkItem, BrowserSettings, BrowserTab, cloneSettings, createDefaultSettings, DEFAULT_SHORTCUTS,
  FabPositionMode, getSearchEngineOption, HistoryItem, OfflinePageItem, PersistedTabSnapshot, QuickShortcut,
  RecentlyClosedTab, ToolbarPosition
} from '../model/BrowserTypes';
import {
  ChromeViewportMetrics, classifyFormFactor, createDefaultLayoutMetrics, createDefaultWindowSafeInsets,
  LayoutMetrics, layoutMetricsEqual, resolveChromeViewportMetrics, resolveLayoutMetrics, WindowSafeInsets
} from '../model/LayoutMetrics';
import {
  applySystemBarStyle, BrowserPalette, fireHaptic, fullPageTransition, getTodayStartMs,
  HAPTIC_LONG_PRESS, HAPTIC_THRESHOLD, HAPTIC_TICK, MOTION_MICRO, MOTION_SHEET, MOTION_STANDARD,
  resolvePalette, snackbarTransition
} from '../theme/BrowserTheme';
import { KernelOptimizer } from '../engine/KernelOptimizer';
import { UserAgentManager } from '../engine/UserAgentManager';
import { UrlHelper } from '../engine/UrlHelper';
import { AdBlockBridgeProxy, AdBlocker, AdBlockSummary } from '../engine/AdBlocker';
import { AdBlockRuleEngine, MOLLY_ADBLOCK_BRIDGE_NAME } from '../engine/AdBlockRuleEngine';
import { ResourceAccelerator } from '../engine/ResourceAccelerator';
import { DEFAULT_READER_FONT_PX, READER_EXIT_SIGNAL, ReaderModeEngine } from '../engine/ReaderModeEngine';
import { GestureController } from '../engine/GestureController';
import { PerformanceMonitor, PerformanceSnapshot } from '../engine/PerformanceMonitor';
import { MediaBridgeProxy, MediaSniffer, MOLLY_MEDIA_BRIDGE_NAME, SniffedMediaItem } from '../engine/MediaSniffer';
import { StorageService } from '../services/StorageService';
import { ShortcutService } from '../services/ShortcutService';
import { ShareService } from '../services/ShareService';
import { BookmarkPortabilityService } from '../services/BookmarkPortabilityService';
import { OfflineArchiveService } from '../services/OfflineArchiveService';
import { TabPreviewCache } from '../services/TabPreviewCache';
import { FaviconService } from '../services/FaviconService';
import { DownloadManager, DownloadRecord } from '../services/DownloadManager';
import { AdBlockSubscriptionService } from '../services/AdBlockSubscriptionService';
import { GripAwarenessService, GripDetectionSource, GripHand, GripState } from '../services/GripAwarenessService';
import { ChromeToolbar } from '../components/ChromeToolbar';
import { OmniboxOverlay } from '../components/OmniboxOverlay';
import { NewTabPage } from '../components/NewTabPage';
import { TabSwitcherOverlay } from '../components/TabSwitcherOverlay';
import { OverflowMenu } from '../components/OverflowMenu';
import { FindInPageBar } from '../components/FindInPageBar';
import { ActivePanelType, HistoryClearRange, PanelsOverlay } from '../components/PanelsOverlay';
import { DownloadsOverlay } from '../components/DownloadsOverlay';
import { SiteInfoSheet } from '../components/SiteInfoSheet';
import { PerformanceSheet } from '../components/PerformanceSheet';
import { AddShortcutSheet } from '../components/AddShortcutSheet';
import { MediaSniffSheet } from '../components/MediaSniffSheet';
import { LightweightMediaPlayer } from '../components/LightweightMediaPlayer';
import { AdBlockRulesSheet } from '../components/AdBlockRulesSheet';
import { PullToRefreshIndicator } from '../components/PullToRefreshIndicator';
import { PrivacyDialog } from '../components/PrivacyDialog';
import {
  TabHistoryEntry, TabHistorySheet, TabQuickActionSheet, WebContextMenuData, WebContextMenuSheet,
  WebJsDialogData, WebJsDialogOverlay, WebPermissionDialogData, WebPermissionOverlay
} from '../components/WebContextMenu';

interface UndoPayload { message: string; actionLabel: string; restore: () => void; isDestructive: boolean; }
interface NamedUrlItem { id: string; title: string; url: string; }
const DEEP_PULL_THRESHOLD_VP = 108;

@Component
struct PassThroughLayer {
  @Prop alignContent: Alignment = Alignment.Bottom;
  @Prop hitMode: HitTestMode = HitTestMode.None;
  @BuilderParam content: () => void;
  build() { Stack({ alignContent: this.alignContent }) { this.content() }.width('100%').height('100%').hitTestBehavior(this.hitMode) }
}

@Entry
@Component
struct Index {
  @StorageProp('systemDarkMode') @Watch('onThemeChange') systemDarkMode: boolean = false;
  @StorageProp('reducedMotion') reducedMotion: boolean = false;
  @StorageProp('appInForeground') @Watch('onForegroundChange') appInForeground: boolean = true;
  @StorageProp('windowSafeInsets') @Watch('syncViewport') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @StorageProp('windowWidthVp') @Watch('onWindowMetricsChange') windowWidthVp: number = 0;
  @StorageProp('windowHeightVp') @Watch('onWindowMetricsChange') windowHeightVp: number = 0;
  @StorageProp('isHalfFolded') @Watch('onWindowMetricsChange') isHalfFolded: boolean = false;
  @StorageProp('storageReady') @Watch('onStorageReady') storageReady: boolean = false;
  @StorageLink('incomingUrl') @Watch('onIncomingUrl') incomingUrl: string = '';
  @StorageProp('openDownloadsRequest') @Watch('onOpenDownloadsRequest') openDownloadsRequest: number = 0;

  @State @Watch('syncViewport') settings: BrowserSettings = createDefaultSettings();
  @State palette: BrowserPalette = resolvePalette(createDefaultSettings().themeMode, false, false);
  @State tabs: BrowserTab[] = [];
  @State mountedWebTabs: BrowserTab[] = [];
  @State activeTabId: string = '';
  @State uiRevision: number = 0;

  @State @Watch('syncViewport') activeIsNewTab: boolean = true; @State activeUrl: string = ''; @State activeTitle: string = '新标签页';
  @State activeIsIncognito: boolean = false; @State activeIsLoading: boolean = false; @State activeProgress: number = 0;
  @State activeCanGoBack: boolean = false; @State activeCanGoForward: boolean = false; @State activeIsDesktopMode: boolean = false;
  @State activeIsReaderMode: boolean = false; @State activeIsMuted: boolean = false; @State activeBlockedCount: number = 0;
  @State activeSiteLocked: boolean = false; @State activeLockedSiteName: string = '';
  @State activeLoadError: string = ''; @State activeGroupTabCount: number = 1; @State sleepingTabCount: number = 0;

  @State @Watch('syncViewport') isToolbarVisible: boolean = true; @State showOmnibox: boolean = false; @State showTabSwitcher: boolean = false;
  @State tabSwitcherIncognito: boolean = false; @State showOverflowMenu: boolean = false; @State @Watch('syncViewport') showFindBar: boolean = false;
  @State showSiteInfo: boolean = false; @State showDownloads: boolean = false; @State showPerformanceSheet: boolean = false;
  @State showAddShortcutSheet: boolean = false;
  @State showAdBlockRulesSheet: boolean = false;
  @State adBlockRevision: number = 0;
  @State adBlockSummary: AdBlockSummary = AdBlocker.getSummary();
  @State adBlockCustomRules: string[] = [];
  @State adBlockSubscriptions: AdBlockSubscription[] = [];
  @State adBlockWhitelist: string[] = [];
  @State updatingSubIds: string[] = [];
  @State isElementPickerActive: boolean = false;
  @State showMediaSniffSheet: boolean = false;
  @State activeSniffedMediaCount: number = 0;
  @State activeSniffedItems: SniffedMediaItem[] = [];
  @State activePlayingMedia: SniffedMediaItem | null = null;
  @State activePlayingHeaderCandidates: Array<Record<string, string>> = [];
  @State isMediaPlayerMini: boolean = false;
  @State isMediaPlayerFullscreen: boolean = false;
  @State showPrivacySheet: boolean = false; @State privacyAccepted: boolean = false; @State activePanel: ActivePanelType = ActivePanelType.NONE;
  @State showContextMenu: boolean = false; @State contextMenuData: WebContextMenuData = { linkUrl: '', imageUrl: '', linkText: '' };
  @State showJsDialog: boolean = false; @State jsDialogData: WebJsDialogData = { kind: 'alert', url: '', message: '', defaultValue: '' };
  @State showTabHistorySheet: boolean = false; @State tabHistoryTitle: string = '返回历史'; @State tabHistoryEntries: TabHistoryEntry[] = [];
  @State showTabQuickActions: boolean = false; @State showPermissionDialog: boolean = false;
  @State permissionDialogData: WebPermissionDialogData = { origin: '', resourceDesc: '' }; @State undoBannerText: string = ''; @State undoActionLabel: string = '撤销';

  @State findActiveOrdinal: number = 0; @State findTotalMatches: number = 0;
  @State bookmarks: BookmarkItem[] = []; @State history: HistoryItem[] = []; @State offlinePages: OfflinePageItem[] = [];
  @State bookmarkPortingMode: '' | 'import' | 'export' = '';
  @State recentlyClosedTabs: RecentlyClosedTab[] = []; @State shortcuts: QuickShortcut[] = DEFAULT_SHORTCUTS;
  @State downloads: DownloadRecord[] = []; @State activeDownloadCount: number = 0;
  @State usingSystemDownloadDir: boolean = false; @State downloadDirLabel: string = '系统「下载」目录';
  @State totalBlockedRequests: number = 0; @State @Watch('syncViewport') isFullScreenVideo: boolean = false;
  @State detectedHand: GripHand = 'right'; @State gripSource: GripDetectionSource = 'default';
  @State @Watch('syncViewport') layout: LayoutMetrics = createDefaultLayoutMetrics();
  @State viewport: ChromeViewportMetrics = resolveChromeViewportMetrics(
    createDefaultLayoutMetrics(), createDefaultWindowSafeInsets(), ToolbarPosition.BOTTOM, true, true, true, false, false
  );
  @State isPageScrolled: boolean = false;
  @State pullDistanceVp: number = 0; @State isPullRefreshing: boolean = false; @State showScrollTopFab: boolean = false;
  @State tabAddedPulseSeq: number = 0;

  private fullScreenHandler: FullScreenExitHandler | null = null;
  private contextMenuResult: WebContextMenuResult | null = null;
  private jsDialogResult: JsResult | null = null;
  private pendingPermReq: PermissionRequest | null = null;
  private pendingUndo: UndoPayload | null = null;
  private downloadManager: DownloadManager = new DownloadManager();
  private gripService: GripAwarenessService = new GripAwarenessService();
  private backHandlers: Map<string, () => boolean> = new Map<string, () => boolean>();
  private cachedWin: window.Window | null = null;
  private lastSystemBarDark: boolean | null = null;
  private pullEligible: boolean = false; private pullHapticFired: boolean = false;
  private undoTimerId: number = -1; private pullTimerId: number = -1; private blockedTimerId: number = -1;
  private previewTimerId: number = -1; private hydrateTimerId: number = -1; private mediaSyncTimerId: number = -1;
  private activePlayingTabId: string = ''; private activePlayingIsIncognito: boolean = false;
  private boundMediaControllers: WeakSet<webview.WebviewController> = new WeakSet<webview.WebviewController>();
  private boundAdBlockControllers: WeakSet<webview.WebviewController> = new WeakSet<webview.WebviewController>();
  private cachedDocStartNormal: Array<ScriptItem> = [];
  private cachedDocStartNormalKey: string = '';
  private cachedDocStartIncognito: Array<ScriptItem> = [];
  private cachedDocStartIncognitoKey: string = '';
  private streamDownloadStates: Map<string, string> = new Map<string, string>();
  private vpW: number = 380; private vpH: number = 800; private touchAreaW: number = 380; private touchAreaH: number = 800;
  private lastScrollY: number = 0; private scrollAccum: number = 0;
  private scrollFreezeUntil: number = 0;
  private tabSeq: number = 1; private loaded: boolean = false; private secondaryHydrated: boolean = false;

  aboutToAppear(): void {
    try { this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE); } catch (_ke) {}
    this.onWindowMetricsChange();
    this.loadData();
    if (this.tabs.length === 0) { this.createTab('', false, true); }
    this.consumeIncoming();
    if (this.openDownloadsRequest > 0) { this.openDownloads(); }
    this.syncGripRunning(); this.refreshPalette(); this.syncViewport();
  }

  aboutToDisappear(): void {
    if (this.isFullScreenVideo || this.isMediaPlayerFullscreen) { this.setFullScreenWindowMode(false); }
    this.gripService.stop(); this.clearTimers(); this.dismissContextMenu();
    this.resolveJsDialog(false, ''); this.resolvePermissionRequest(false); this.persistSession();
    TabPreviewCache.clearAll(); StorageService.flushNow(); ShortcutService.flushNow();
  }

  onStorageReady(): void { this.loadData(); }
  onThemeChange(): void { this.refreshPalette(); }
  onIncomingUrl(): void { this.consumeIncoming(); }
  onOpenDownloadsRequest(): void { if (this.openDownloadsRequest > 0) { this.openDownloads(); } }
  onForegroundChange(): void {
    if (this.appInForeground) { this.syncGripRunning(); }
    else { this.gripService.stop(); this.persistSession(); StorageService.flushNow(); ShortcutService.flushNow(); }
  }

  private registerBack(key: string, handler: (() => boolean) | undefined): void {
    if (handler) { this.backHandlers.set(key, handler); } else { this.backHandlers.delete(key); }
  }
  private runBack(key: string): boolean { const h = this.backHandlers.get(key); return h !== undefined && h(); }

  onBackPress(): boolean {
    if (!this.privacyAccepted) { return true; }
    if (this.showPrivacySheet) { this.showPrivacySheet = false; return true; }
    if (this.showPermissionDialog) { this.resolvePermissionRequest(false); return true; }
    if (this.showJsDialog) { this.resolveJsDialog(false, ''); return true; }
    if (this.showContextMenu) { this.dismissContextMenu(); return true; }
    if (this.showTabQuickActions) { this.showTabQuickActions = false; return true; }
    if (this.showTabHistorySheet) { this.showTabHistorySheet = false; return true; }
    if (this.showAddShortcutSheet) { this.showAddShortcutSheet = false; return true; }
    if (this.activePlayingMedia !== null && this.runBack('mediaPlayer')) { return true; }
    if (this.showMediaSniffSheet) { this.showMediaSniffSheet = false; return true; }
    if (this.showPerformanceSheet) { this.showPerformanceSheet = false; return true; }
    if (this.showAdBlockRulesSheet) { if (this.runBack('adBlockRules')) { return true; } this.showAdBlockRulesSheet = false; return true; }
    if (this.activePanel !== ActivePanelType.NONE) { if (this.runBack('panels')) { return true; } this.activePanel = ActivePanelType.NONE; return true; }
    if (this.showDownloads) { if (this.runBack('downloads')) { return true; } this.showDownloads = false; return true; }
    if (this.showTabSwitcher) { if (this.runBack('tabSwitcher')) { return true; } this.showTabSwitcher = false; return true; }
    if (this.showOmnibox) { this.showOmnibox = false; return true; }
    if (this.showOverflowMenu) { this.showOverflowMenu = false; return true; }
    if (this.showSiteInfo) { if (this.runBack('siteInfo')) { return true; } this.showSiteInfo = false; return true; }
    if (this.isElementPickerActive) { this.closeElementPicker(); return true; }
    if (this.showFindBar) { this.closeFind(); return true; }
    if (this.isFullScreenVideo && this.fullScreenHandler !== null) { this.fullScreenHandler.exitFullScreen(); return true; }
    if (this.activeIsNewTab && this.runBack('ntp')) { return true; }
    const active = this.activeTab();
    if (active !== null && !active.isNewTab && active.isReaderMode && active.isControllerAttached) { this.toggleReader(); return true; }
    if (active !== null && !active.isNewTab && active.canGoBack && active.isControllerAttached) {
      this.withCtrl((c: webview.WebviewController) => { c.backward(); this.isToolbarVisible = true; }); return true;
    }
    return false;
  }

  private hasBlockingOverlay(): boolean {
    return this.showOmnibox || this.showOverflowMenu || this.showSiteInfo ||
      this.showTabSwitcher || this.showDownloads || this.activePanel !== ActivePanelType.NONE ||
      this.showPerformanceSheet || this.showAdBlockRulesSheet || this.showAddShortcutSheet || this.showMediaSniffSheet ||
      (this.activePlayingMedia !== null && !this.isMediaPlayerMini) ||
      this.showContextMenu || this.showJsDialog || this.showTabHistorySheet ||
      this.showTabQuickActions || this.showPermissionDialog || this.showPrivacySheet || !this.privacyAccepted;
  }
  private hostContext(): common.UIAbilityContext | undefined {
    try { return this.getUIContext().getHostContext() as common.UIAbilityContext | undefined; } catch (_e) { return undefined; }
  }
  private withMainWindow(fn: (win: window.Window) => void): void {
    if (this.cachedWin !== null) { fn(this.cachedWin); return; }
    const ctx = this.hostContext(); if (!ctx) { return; }
    window.getLastWindow(ctx).then((win: window.Window) => { this.cachedWin = win; fn(win); }).catch(() => {});
  }
  private appSubDir(sub: string): string {
    const ctx = this.hostContext(); return ctx?.filesDir ? `${ctx.filesDir}/${sub}` : `/data/storage/el2/base/haps/entry/files/${sub}`;
  }
  private patchSettings(mutator: (draft: BrowserSettings) => void): void {
    const next = cloneSettings(this.settings); mutator(next); this.updateSettings(next);
  }
  private makeTab(url: string, incognito: boolean, desktop: boolean, title: string = ''): BrowserTab {
    const tab = new BrowserTab(`tab_${Date.now()}_${this.tabSeq++}`, url, incognito, desktop);
    if (title.length > 0) { tab.title = title; }
    return tab;
  }
  private syncViewport(): void {
    this.viewport = resolveChromeViewportMetrics(
      this.layout, this.windowSafeInsets, this.settings.toolbarPosition, this.settings.autoHideToolbar,
      this.isToolbarVisible, this.activeIsNewTab, this.isFullScreenVideo, this.showFindBar
    );
  }
  private recomputeLayout(w: number, h: number): void {
    if (w <= 0 || h <= 0) { return; }
    this.vpW = w; this.vpH = h;
    const ff = classifyFormFactor(w, h, this.isHalfFolded);
    this.gripService.setFormFactor(ff);
    this.updateLayoutIfChanged(resolveLayoutMetrics(w, h, ff));
  }
  private onWindowMetricsChange(): void {
    const w = this.windowWidthVp > 0 ? this.windowWidthVp : this.vpW;
    const h = this.windowHeightVp > 0 ? this.windowHeightVp : this.vpH;
    this.recomputeLayout(w, h);
  }
  private updateLayoutIfChanged(next: LayoutMetrics): void { if (!layoutMetricsEqual(this.layout, next)) { this.layout = next; } }
  private applyGripState(s: GripState): void {
    if (this.detectedHand !== s.hand) { this.detectedHand = s.hand; }
    if (this.gripSource !== s.source) { this.gripSource = s.source; }
  }
  private clearTimers(): void {
    if (this.pullTimerId !== -1) { clearTimeout(this.pullTimerId); this.pullTimerId = -1; }
    if (this.blockedTimerId !== -1) { clearTimeout(this.blockedTimerId); this.blockedTimerId = -1; }
    if (this.undoTimerId !== -1) { clearTimeout(this.undoTimerId); this.undoTimerId = -1; }
    if (this.previewTimerId !== -1) { clearTimeout(this.previewTimerId); this.previewTimerId = -1; }
    if (this.hydrateTimerId !== -1) { clearTimeout(this.hydrateTimerId); this.hydrateTimerId = -1; }
    if (this.mediaSyncTimerId !== -1) { clearTimeout(this.mediaSyncTimerId); this.mediaSyncTimerId = -1; }
  }
  private showUndo(
    message: string,
    restore: () => void,
    actionLabel: string = '撤销',
    durationMs: number = 4500,
    isDestructive: boolean = true
  ): void {
    // Never let non-destructive notices overwrite an active destructive undo (tab close / deletion)
    if (!isDestructive && this.pendingUndo !== null && this.pendingUndo.isDestructive) {
      return;
    }
    this.pendingUndo = { message, actionLabel, restore, isDestructive };
    this.undoBannerText = message;
    this.undoActionLabel = actionLabel;
    if (this.undoTimerId !== -1) { clearTimeout(this.undoTimerId); }
    this.undoTimerId = setTimeout(() => { this.undoTimerId = -1; this.undoBannerText = ''; this.undoActionLabel = '撤销'; this.pendingUndo = null; }, durationMs);
  }
  private triggerUndo(): void {
    const action = this.pendingUndo; this.pendingUndo = null; this.undoBannerText = ''; this.undoActionLabel = '撤销';
    if (this.undoTimerId !== -1) { clearTimeout(this.undoTimerId); this.undoTimerId = -1; }
    if (action !== null) { action.restore(); }
  }
  private bumpUiRevisionIfNeeded(): void { if (this.showTabSwitcher || this.showPerformanceSheet) { this.uiRevision++; } }

  private captureTabPreview(target: BrowserTab | null, allowBackground: boolean = false): void {
    if (target === null || target.isNewTab || target.isIncognito || target.isSleeping || !target.isControllerAttached) { return; }
    if (!allowBackground && target.id !== this.activeTabId) { return; }
    TabPreviewCache.captureFromWeb(
      target.id, target.url, target.controller, target.id === this.activeTabId ? this.getUIContext() : null,
      Math.max(320, Math.round(this.vpW)), Math.max(320, Math.round(this.vpW * 1.15)),
      () => { this.bumpUiRevisionIfNeeded(); }, this.activeTabId
    );
  }
  private scheduleActivePreviewCapture(delayMs: number): void {
    if (this.previewTimerId !== -1) { clearTimeout(this.previewTimerId); }
    this.previewTimerId = setTimeout(() => { this.previewTimerId = -1; this.captureTabPreview(this.activeTab(), false); }, delayMs);
  }
  private openOmnibox(): void { this.ensureSecondaryHydrated(); this.showOmnibox = true; }
  private openDownloads(): void { this.ensureSecondaryHydrated(); this.showDownloads = true; }
  private openPanel(panel: ActivePanelType): void { this.ensureSecondaryHydrated(); this.activePanel = panel; }
  private openPerformanceCenter(): void { this.uiRevision++; this.showPerformanceSheet = true; }
  private openTabSwitcher(): void {
    this.captureTabPreview(this.activeTab(), false);
    for (let i = 0; i < this.mountedWebTabs.length; i++) {
      const t = this.mountedWebTabs[i];
      if (t.id !== this.activeTabId && !t.isIncognito && !TabPreviewCache.hasPreview(t.id)) { this.captureTabPreview(t, true); }
    }
    this.tabSwitcherIncognito = this.activeIsIncognito; this.uiRevision++; this.showTabSwitcher = true;
  }

  private openPermissionRequest(req: PermissionRequest | undefined): void {
    if (!req) { return; }
    if (this.pendingPermReq !== null) { try { this.pendingPermReq.deny(); } catch (_e) {} this.pendingPermReq = null; }
    this.pendingPermReq = req;
    const origin = req.getOrigin ? (req.getOrigin() || this.activeUrl) : this.activeUrl;
    const res = req.getAccessibleResource ? req.getAccessibleResource() : [];
    this.permissionDialogData = { origin, resourceDesc: OfflineArchiveService.describeWebResources(res) };
    this.showPermissionDialog = true;
  }
  private resolvePermissionRequest(allow: boolean): void {
    const req = this.pendingPermReq; this.pendingPermReq = null; this.showPermissionDialog = false;
    if (req === null) { return; }
    try { if (allow) { req.grant(req.getAccessibleResource()); } else { req.deny(); } } catch (_e) {}
  }

  private saveCurrentPageOffline(): void {
    this.ensureSecondaryHydrated();
    const a = this.activeTab();
    if (a === null || a.isNewTab || !a.isControllerAttached || !a.url.startsWith('http')) { this.toast('当前页面暂不支持离线归档'); return; }
    this.toast('正在保存离线网页...');
    OfflineArchiveService.savePage(a.controller, this.appSubDir('offline'), a.title, a.url).then((item: OfflinePageItem | null) => {
      if (item === null) { this.toast('离线网页保存失败'); return; }
      this.offlinePages = [item, ...this.offlinePages.filter((x: OfflinePageItem) => x.url !== item.url)].slice(0, 60);
      StorageService.saveOfflinePages(this.offlinePages); this.toast('已保存到离线网页，无网也能随时阅读');
    });
  }
  private pushRecentlyClosed(t: BrowserTab): void {
    if (t.isIncognito || t.isNewTab || !t.url.startsWith('http')) { return; }
    const entry: RecentlyClosedTab = { id: `rc_${Date.now()}_${Math.floor(Math.random() * 999)}`, title: UrlHelper.displayTitle(t.title, t.url), url: t.url, isDesktopMode: t.isDesktopMode, closedAt: Date.now() };
    this.recentlyClosedTabs = [entry, ...this.recentlyClosedTabs.filter((x: RecentlyClosedTab) => x.url !== entry.url)].slice(0, 12);
  }
  private restoreRecentlyClosed(item: RecentlyClosedTab): void {
    this.recentlyClosedTabs = this.recentlyClosedTabs.filter((x: RecentlyClosedTab) => x.id !== item.id);
    const restored = this.makeTab(item.url, false, item.isDesktopMode, item.title);
    this.tabs = [...this.tabs, restored]; this.activateTab(restored.id);
  }
  private dismissContextMenu(): void {
    if (this.contextMenuResult !== null) { try { this.contextMenuResult.closeContextMenu(); } catch (_e) {} this.contextMenuResult = null; }
    this.showContextMenu = false;
  }
  private openJsDialog(kind: 'alert' | 'confirm' | 'prompt', url: string, msg: string, defVal: string, res: JsResult | undefined): void {
    if (this.jsDialogResult !== null) { try { this.jsDialogResult.handleCancel(); } catch (_e) {} this.jsDialogResult = null; }
    this.jsDialogResult = res ? res : null; this.jsDialogData = { kind, url, message: msg, defaultValue: defVal }; this.showJsDialog = true;
  }
  private resolveJsDialog(confirmed: boolean, promptVal: string): void {
    const res = this.jsDialogResult; const kind = this.jsDialogData.kind; this.jsDialogResult = null; this.showJsDialog = false;
    if (res === null) { return; }
    try {
      if (kind === 'prompt') { if (confirmed) { res.handlePromptConfirm(promptVal); } else { res.handleCancel(); } }
      else if (confirmed || kind === 'alert') { res.handleConfirm(); } else { res.handleCancel(); }
    } catch (_e) {}
  }
  private setFullScreenWindowMode(enter: boolean, preferLandscape: boolean = true): void {
    this.withMainWindow((win: window.Window) => {
      win.setWindowSystemBarEnable(enter ? [] : ['status', 'navigation']).catch(() => {});
      const orient = enter
        ? (preferLandscape ? window.Orientation.AUTO_ROTATION_LANDSCAPE_RESTRICTED : window.Orientation.UNSPECIFIED)
        : window.Orientation.UNSPECIFIED;
      win.setPreferredOrientation(orient).catch(() => {});
    });
  }
  private openFileSelector(param: FileSelectorParam | undefined, result: FileSelectorResult | undefined): boolean {
    if (!result) { return false; }
    try {
      const ctx = this.hostContext(); const docPicker = ctx ? new picker.DocumentViewPicker(ctx) : new picker.DocumentViewPicker();
      const opts = new picker.DocumentSelectOptions();
      opts.maxSelectNumber = (param && param.getMode() === FileSelectorMode.FileOpenMultipleMode) ? 9 : 1;
      docPicker.select(opts).then((uris: Array<string>) => { try { result.handleFileList(Array.isArray(uris) ? uris : []); } catch (_e) {} })
        .catch(() => { try { result.handleFileList([]); } catch (_e) {} });
      return true;
    } catch (_e) { try { result.handleFileList([]); } catch (_err) {} return false; }
  }
  private openTabHistory(forward: boolean): void {
    this.withCtrl((c: webview.WebviewController) => {
      const list = c.getBackForwardEntries(); const cur = list.currentIndex; const items: TabHistoryEntry[] = []; const dir = forward ? 1 : -1;
      for (let i = cur + dir; i >= 0 && i < list.size && items.length < 15; i += dir) {
        const h = list.getItemAtIndex(i); items.push({ title: h.title || '', url: h.historyUrl || h.historyRawUrl || '', step: i - cur });
      }
      if (items.length === 0) { return; }
      this.tabHistoryTitle = forward ? '前进历史' : '返回历史'; this.tabHistoryEntries = items; this.showTabHistorySheet = true;
    });
  }
  private persistSession(): void {
    if (!this.loaded || !this.privacyAccepted) { return; }
    const snaps: PersistedTabSnapshot[] = []; let activeIdx = 0;
    for (let i = 0; i < this.tabs.length; i++) {
      const t = this.tabs[i]; if (t.isIncognito) { continue; }
      if (t.id === this.activeTabId) { activeIdx = snaps.length; }
      snaps.push({ url: t.isNewTab ? '' : t.url, title: t.title, isDesktopMode: t.isDesktopMode });
    }
    if (snaps.length === 0) { snaps.push({ url: '', title: '新标签页', isDesktopMode: false }); }
    StorageService.saveSession({ activeIndex: Math.min(activeIdx, snaps.length - 1), tabs: snaps });
  }
  private restoreSession(): void {
    if (!this.privacyAccepted) { return; }
    const session = StorageService.loadSession(); if (session === null || session.tabs.length === 0) { return; }
    const restored: BrowserTab[] = [];
    for (let i = 0; i < session.tabs.length; i++) {
      const s = session.tabs[i]; const tab = this.makeTab(s.url, false, s.isDesktopMode, s.title);
      if (!tab.isNewTab && i !== session.activeIndex) { tab.isSleeping = true; }
      restored.push(tab);
    }
    if (restored.length > 0) { this.tabs = restored; this.activeTabId = restored[Math.min(session.activeIndex, restored.length - 1)].id; this.syncState(); }
  }

  private shouldRunGrip(): boolean {
    return this.privacyAccepted && this.appInForeground && (this.settings.smartAdaptiveLayout || this.settings.fabPositionMode === FabPositionMode.AUTO_GRIP);
  }
  private syncGripRunning(): void {
    if (this.shouldRunGrip()) { this.gripService.start((s: GripState) => this.applyGripState(s)); } else { this.gripService.stop(); }
  }
  private ensureSecondaryHydrated(): void {
    if (this.secondaryHydrated || !this.storageReady) { return; }
    this.secondaryHydrated = true;
    this.bookmarks = StorageService.loadBookmarks(); this.history = StorageService.loadHistory(); this.offlinePages = StorageService.loadOfflinePages();
    this.downloadManager.initStorage(this.hostContext(), this.appSubDir('downloads'), (isSys: boolean) => {
      this.usingSystemDownloadDir = isSys; this.downloadDirLabel = this.downloadManager.getDisplayDownloadDir();
    });
    this.downloadManager.setStateListener((recs: DownloadRecord[]) => this.handleDownloadsUpdated(recs));
    this.downloads = this.downloadManager.getRecords(); this.activeDownloadCount = this.downloadManager.getActiveCount();
    this.streamDownloadStates.clear();
    for (let i = 0; i < this.downloads.length; i++) {
      if (this.downloads[i].guid.startsWith('stream_')) {
        this.streamDownloadStates.set(this.downloads[i].guid, this.downloads[i].state);
      }
    }
  }
  private loadData(): void {
    if (this.loaded || !this.storageReady) { return; }
    this.loaded = true; this.privacyAccepted = StorageService.isPrivacyAccepted();
    AppStorage.setOrCreate<boolean>('privacyAccepted', this.privacyAccepted);
    FaviconService.init(this.hostContext()?.filesDir || '/data/storage/el2/base/haps/entry/files');
    this.settings = StorageService.loadSettings(); this.shortcuts = ShortcutService.loadShortcuts();
    UserAgentManager.setGlobalPreset(this.settings.userAgentPreset, this.settings.customUserAgent);
    AdBlocker.setEnabled(this.settings.adBlockEnabled);
    AdBlocker.setPopupGuardEnabled(this.settings.adBlockBlockPopups);
    AdBlocker.init(
      this.hostContext(),
      StorageService.loadAdBlockWhitelist(),
      StorageService.loadAdBlockCustomRules(),
      StorageService.loadAdBlockSubscriptions(),
      () => { this.syncAdBlockUiState(); }
    );
    this.syncAdBlockUiState();
    MediaSniffer.setEnabled(this.settings.mediaSnifferEnabled);
    this.totalBlockedRequests = AdBlocker.getTotalBlockedCount();
    if (this.privacyAccepted) {
      KernelOptimizer.preconnectUrl(getSearchEngineOption(this.settings.searchEngine).origin);
      this.restoreSession(); this.syncGripRunning();
    }
    this.refreshPalette();
    this.hydrateTimerId = setTimeout(() => { this.hydrateTimerId = -1; this.ensureSecondaryHydrated(); }, 0);
  }
  private acceptPrivacyPolicy(): void {
    this.privacyAccepted = true; AppStorage.setOrCreate<boolean>('privacyAccepted', true); StorageService.setPrivacyAccepted(true);
    KernelOptimizer.preconnectDefaultOrigins(); KernelOptimizer.preconnectUrl(getSearchEngineOption(this.settings.searchEngine).origin);
    this.syncGripRunning();
  }
  private exitOnDisagree(): void { try { this.hostContext()?.terminateSelf().catch(() => {}); } catch (_e) {} }
  private consumeIncoming(): void {
    if (this.incomingUrl && this.incomingUrl.length > 0) { const target = this.incomingUrl; this.incomingUrl = ''; this.createTab(target, false, true); }
  }
  private refreshPalette(): void {
    const next = resolvePalette(this.settings.themeMode, this.systemDarkMode, this.activeIsIncognito);
    if (next !== this.palette) { this.palette = next; }
    const darkStatusBar = next.isDark || (this.activePlayingMedia !== null && !this.isMediaPlayerMini);
    if (this.lastSystemBarDark === darkStatusBar) { return; }
    this.lastSystemBarDark = darkStatusBar;
    this.withMainWindow((win: window.Window) => { applySystemBarStyle(win, darkStatusBar, darkStatusBar ? '#FFFFFF' : next.textPrimary); });
  }
  private activeTab(): BrowserTab | null {
    for (let i = 0; i < this.tabs.length; i++) { if (this.tabs[i].id === this.activeTabId) { return this.tabs[i]; } }
    return this.tabs.length > 0 ? this.tabs[0] : null;
  }
  private withCtrl(fn: (c: webview.WebviewController, t: BrowserTab) => void): void {
    const t = this.activeTab(); if (t === null || t.isNewTab || t.isSleeping || !t.isControllerAttached) { return; }
    try { fn(t.controller, t); } catch (_e) {}
  }

  private syncState(): void {
    const active = this.activeTab(); const incognito = active !== null ? active.isIncognito : false;
    let groupCount = 0; let sleeping = 0; const mounted: BrowserTab[] = [];
    for (let i = 0; i < this.tabs.length; i++) {
      const t = this.tabs[i];
      if (t.isIncognito === incognito) { groupCount++; }
      if (t.isSleeping) { sleeping++; }
      if (!t.isNewTab && !t.isSleeping) { mounted.push(t); }
    }
    if (active === null) {
      this.activeIsNewTab = true; this.activeUrl = ''; this.activeTitle = '新标签页'; this.activeIsIncognito = false;
      this.activeIsLoading = false; this.activeProgress = 0; this.activeCanGoBack = false; this.activeCanGoForward = false;
      this.activeIsDesktopMode = false; this.activeIsReaderMode = false; this.activeIsMuted = false; this.activeBlockedCount = 0; this.activeLoadError = '';
      this.activeSiteLocked = false; this.activeLockedSiteName = '';
    } else {
      this.activeIsNewTab = active.isNewTab; this.activeUrl = active.url; this.activeTitle = active.title; this.activeIsIncognito = active.isIncognito;
      this.activeIsLoading = active.isLoading; this.activeProgress = active.progress; this.activeCanGoBack = active.canGoBack; this.activeCanGoForward = active.canGoForward;
      this.activeIsDesktopMode = active.isDesktopMode; this.activeIsReaderMode = active.isReaderMode; this.activeIsMuted = active.isMuted;
      this.activeBlockedCount = active.blockedCount; this.activeLoadError = active.loadError;
      this.activeLockedSiteName = AdBlocker.getTabLockedSite(active.id);
      this.activeSiteLocked = this.activeLockedSiteName.length > 0;
    }
    this.activeGroupTabCount = Math.max(1, groupCount); this.sleepingTabCount = sleeping;
    if (this.mountedChanged(this.mountedWebTabs, mounted)) { this.mountedWebTabs = mounted; }
    this.refreshPalette(); this.bumpUiRevisionIfNeeded();
  }
  private mountedChanged(a: BrowserTab[], b: BrowserTab[]): boolean {
    if (a.length !== b.length) { return true; }
    for (let i = 0; i < a.length; i++) { if (a[i].id !== b[i].id) { return true; } }
    return false;
  }
  private scheduleBlockedSync(): void {
    if (this.blockedTimerId !== -1) { return; }
    this.blockedTimerId = setTimeout(() => {
      this.blockedTimerId = -1; this.totalBlockedRequests = AdBlocker.getTotalBlockedCount();
      const a = this.activeTab(); if (a !== null) { this.activeBlockedCount = a.blockedCount; }
      if (this.showAdBlockRulesSheet) { this.adBlockSummary = AdBlocker.getSummary(); }
    }, 250);
  }
  private toast(msg: string): void { try { this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1600 }); } catch (_e) {} }
  private effectiveHand(): GripHand {
    return this.settings.fabPositionMode === FabPositionMode.LEFT ? 'left' : (this.settings.fabPositionMode === FabPositionMode.RIGHT ? 'right' : this.detectedHand);
  }

  private closeNewTabAndReturn(newTabId: string, originTabId: string): void {
    const target = this.tabs.find((t: BrowserTab) => t.id === newTabId);
    if (this.activePlayingMedia !== null && this.activePlayingTabId === newTabId) {
      this.closeMediaPlayer();
    }
    if (target) { this.disposeTab(target); }
    this.tabs = this.tabs.filter((t: BrowserTab) => t.id !== newTabId);
    if (target?.isIncognito && !this.tabs.some((t: BrowserTab) => t.isIncognito)) {
      if (this.activePlayingMedia !== null && this.activePlayingIsIncognito) {
        this.closeMediaPlayer();
      }
      KernelOptimizer.clearIncognitoSession();
      AdBlocker.clearIncognitoSession();
      this.syncAdBlockUiState();
    }
    if (this.tabs.length === 0) { this.createTab('', false, true); return; }
    if (originTabId.length > 0 && this.tabs.some((t: BrowserTab) => t.id === originTabId)) {
      this.activateTab(originTabId);
    } else {
      this.activateTab(this.tabs[this.tabs.length - 1].id);
    }
  }

  private notifyNewTabOpened(newTab: BrowserTab, originTabId: string, inBackground: boolean): void {
    const host = UrlHelper.formatDisplayHost(newTab.url) || '新网页';
    fireHaptic(HAPTIC_TICK);
    if (inBackground) {
      const targetId = newTab.id;
      this.showUndo(`已在后台打开新标签（${host}）`, () => {
        if (this.tabs.some((t: BrowserTab) => t.id === targetId)) {
          this.activateTab(targetId);
        }
      }, '切换查看', 3200, false);
      return;
    }
    if (originTabId.length > 0 && originTabId !== newTab.id && newTab.url.length > 0) {
      const targetId = newTab.id;
      const backId = originTabId;
      this.showUndo(`已在新标签页打开（${host}）`, () => {
        this.closeNewTabAndReturn(targetId, backId);
      }, '返回原页', 3200, false);
    }
  }

  private createTab(url: string, incognito: boolean, activate: boolean, showBanner: boolean = false): BrowserTab {
    const prevTabId = this.activeTabId;
    const hadTabs = this.tabs.length > 0;
    const tab = this.makeTab(url, incognito, this.settings.desktopModeDefault);
    this.tabs = [...this.tabs, tab];
    if (hadTabs) { this.tabAddedPulseSeq++; }
    if (url.length > 0) { KernelOptimizer.preconnectUrl(url); }
    if (activate) {
      this.activateTab(tab.id);
      if (hadTabs && showBanner && url.length > 0) {
        this.notifyNewTabOpened(tab, prevTabId, false);
      } else if (hadTabs) {
        fireHaptic(HAPTIC_TICK);
      }
    } else {
      this.applyMemory(); this.syncState(); this.persistSession();
      if (hadTabs && showBanner && url.length > 0) {
        this.notifyNewTabOpened(tab, prevTabId, true);
      }
    }
    return tab;
  }
  private activateTab(id: string): void {
    const target = this.tabs.find((t: BrowserTab) => t.id === id); if (!target) { return; }
    if (this.isElementPickerActive && this.activeTabId !== id) { this.closeElementPicker(); }
    if (this.activeTabId.length > 0 && this.activeTabId !== id) { this.captureTabPreview(this.activeTab(), false); }
    TabPreviewCache.touch(id); KernelOptimizer.wakeTab(target);
    this.activeTabId = id; this.tabSwitcherIncognito = target.isIncognito; this.isToolbarVisible = true;
    this.showScrollTopFab = false; this.isPullRefreshing = false; this.pullDistanceVp = 0; this.lastScrollY = target.lastScrollY;
    this.isPageScrolled = target.lastScrollY > 16; this.scrollFreezeUntil = 0;
    this.scrollAccum = 0; this.showTabSwitcher = false; this.showFindBar = false; this.showSiteInfo = false; this.showMediaSniffSheet = false;
    this.applyMemory(); KernelOptimizer.syncTabActivity(this.tabs, id); this.syncState(); this.syncActiveSniffedMedia(); this.persistSession();
  }
  private swipeTab(delta: number): void {
    const nextId = GestureController.findAdjacentTabId(this.tabs, this.activeTabId, delta); if (nextId.length === 0) { return; }
    this.activateTab(nextId);
    const a = this.activeTab(); if (a !== null) { this.toast(`切换到：${a.isNewTab ? '新标签页' : UrlHelper.displayTitle(a.title, a.url)}`); }
  }
  private disposeTab(t: BrowserTab): void {
    if (t.isControllerAttached) { try { t.controller.onInactive(); t.controller.stopAllMedia(); } catch (_e) {} }
    t.isWebActive = null; TabPreviewCache.removeTab(t.id); AdBlocker.removeTab(t.id);
    MediaSniffer.removeTab(t.id); this.boundMediaControllers.delete(t.controller); this.boundAdBlockControllers.delete(t.controller);
    PerformanceMonitor.clearTabTiming(t.id);
  }
  private closeTab(id: string): void {
    const closedIdx = this.tabs.findIndex((t: BrowserTab) => t.id === id);
    const closed = closedIdx >= 0 ? this.tabs[closedIdx] : undefined;
    if (closed) {
      if (!closed.isIncognito && !closed.isNewTab && closed.url.length > 0) {
        this.pushRecentlyClosed(closed);
        const snapUrl = closed.url; const snapTitle = UrlHelper.displayTitle(closed.title, closed.url); const snapDesktop = closed.isDesktopMode;
        this.showUndo(`已关闭「${snapTitle}」`, () => {
          const restored = this.makeTab(snapUrl, false, snapDesktop, snapTitle);
          const idx = Math.max(0, Math.min(this.tabs.length, closedIdx));
          this.tabs = [...this.tabs.slice(0, idx), restored, ...this.tabs.slice(idx)]; this.activateTab(restored.id);
        });
      }
      if (this.activePlayingMedia !== null && this.activePlayingTabId === closed.id && closed.isIncognito) {
        this.closeMediaPlayer();
      }
      this.disposeTab(closed);
    }
    this.tabs = this.tabs.filter((t: BrowserTab) => t.id !== id);
    if (closed?.isIncognito && !this.tabs.some((t: BrowserTab) => t.isIncognito)) {
      if (this.activePlayingMedia !== null && this.activePlayingIsIncognito) {
        this.closeMediaPlayer();
      }
      KernelOptimizer.clearIncognitoSession();
      AdBlocker.clearIncognitoSession();
      this.syncAdBlockUiState();
    }
    if (this.tabs.length === 0) { this.createTab('', false, true); return; }
    if (this.activeTabId === id) { this.activateTab(this.tabs[this.tabs.length - 1].id); } else { this.syncState(); this.persistSession(); }
  }
  private closeGroup(incognito: boolean): void {
    const keep: BrowserTab[] = [];
    for (let i = 0; i < this.tabs.length; i++) {
      if (this.tabs[i].isIncognito === incognito) { if (!incognito) { this.pushRecentlyClosed(this.tabs[i]); } this.disposeTab(this.tabs[i]); }
      else { keep.push(this.tabs[i]); }
    }
    if (incognito) {
      if (this.activePlayingMedia !== null && this.activePlayingIsIncognito) {
        this.closeMediaPlayer();
      }
      KernelOptimizer.clearIncognitoSession();
      AdBlocker.clearIncognitoSession();
      this.syncAdBlockUiState();
    }
    this.tabs = keep;
    if (keep.length === 0) { this.createTab('', false, true); }
    else if (!keep.some((t: BrowserTab) => t.id === this.activeTabId)) { this.activateTab(keep[keep.length - 1].id); }
    else { this.syncState(); this.persistSession(); }
    this.toast(incognito ? '已关闭全部无痕标签页' : '已关闭全部标签页');
  }
  private applyMemory(): number { return KernelOptimizer.applyMemorySaver(this.tabs, this.activeTabId, this.settings.memorySaverEnabled, this.settings.maxLiveTabs); }

  private navigate(raw: string): void {
    const url = UrlHelper.resolveInput(raw, this.settings.searchEngine); if (url.length === 0) { return; }
    const active = this.activeTab(); if (active === null) { this.createTab(url, false, true); return; }
    this.showOmnibox = false; this.isToolbarVisible = true; this.showScrollTopFab = false; this.lastScrollY = 0; this.scrollAccum = 0;
    active.isReaderMode = false; active.url = url; active.title = UrlHelper.formatDisplayHost(url);
    active.isLoading = true; active.progress = 12; active.loadError = ''; active.lastActiveTime = Date.now();
    // Explicit omnibox/bookmark/shortcut navigation unlocks any previous site-lock if navigating to a different site
    const prevLocked = AdBlocker.getTabLockedSite(active.id);
    if (prevLocked.length > 0) {
      const nextHost = AdBlockRuleEngine.extractHost(url);
      if (nextHost.length > 0 && !AdBlockRuleEngine.isSameSite(nextHost, prevLocked)) {
        AdBlocker.unlockTabSite(active.id);
      }
    }
    KernelOptimizer.preconnectUrl(url);
    if (active.isNewTab || active.isSleeping) { active.isNewTab = false; active.isSleeping = false; this.applyMemory(); }
    else if (active.isControllerAttached) { try { active.controller.loadUrl(url); } catch (_e) {} }
    this.syncState(); this.persistSession();
  }
  private reloadOrStop(): void {
    this.withCtrl((c: webview.WebviewController, t: BrowserTab) => {
      if (t.isLoading) { c.stop(); t.isLoading = false; }
      else { t.loadError = ''; t.isLoading = true; t.isReaderMode = false; t.progress = 15; c.refresh(); }
      this.syncState();
    });
  }
  private triggerPullRefresh(): void {
    const a = this.activeTab();
    if (a === null || a.isNewTab || !a.isControllerAttached) { this.isPullRefreshing = false; return; }
    try { a.loadError = ''; a.isLoading = true; a.isReaderMode = false; a.progress = 15; a.controller.refresh(); this.syncState(); }
    catch (_e) { this.isPullRefreshing = false; return; }
    if (this.pullTimerId !== -1) { clearTimeout(this.pullTimerId); }
    this.pullTimerId = setTimeout(() => { this.pullTimerId = -1; this.isPullRefreshing = false; }, 1200);
  }
  private toggleToolbarPos(): void {
    const cur = this.settings.toolbarPosition;
    const nextPos = cur === ToolbarPosition.BOTTOM
      ? ToolbarPosition.BOTTOM_FIXED
      : (cur === ToolbarPosition.BOTTOM_FIXED ? ToolbarPosition.TOP : ToolbarPosition.BOTTOM);
    this.patchSettings((d: BrowserSettings) => { d.toolbarPosition = nextPos; }); this.isToolbarVisible = true;
    const msg = nextPos === ToolbarPosition.BOTTOM
      ? '已切换至底部悬浮工具栏'
      : (nextPos === ToolbarPosition.BOTTOM_FIXED ? '已切换至底部固定工具栏' : '已切换至顶部固定工具栏');
    this.toast(msg);
  }
  private toggleDesktop(): void {
    const a = this.activeTab(); if (a === null || a.isNewTab) { return; }
    a.isDesktopMode = !a.isDesktopMode;
    if (a.isControllerAttached) { UserAgentManager.applyToController(a.controller, a.isDesktopMode); try { a.controller.refresh(); } catch (_e) {} }
    this.syncState(); this.toast(a.isDesktopMode ? '已切换至桌面版网站' : '已切换回移动版网页');
  }
  private toggleReader(): void {
    this.withCtrl((c: webview.WebviewController, t: BrowserTab) => {
      ReaderModeEngine.toggleReaderMode(c, this.palette.isDark, DEFAULT_READER_FONT_PX).then((on: boolean) => {
        t.isReaderMode = on; this.syncState(); this.toast(on ? '已开启阅读模式' : '已退出阅读模式');
      });
    });
  }
  private toggleTabMute(): void {
    const a = this.activeTab(); if (a === null || a.isNewTab) { return; }
    a.isMuted = !a.isMuted;
    if (a.isControllerAttached) { try { a.controller.setAudioMuted(a.isMuted); } catch (_e) {} }
    this.syncState(); this.toast(a.isMuted ? '已静音当前标签页' : '已取消标签页静音');
  }
  private sharePage(title: string, url: string): void {
    if (url && url.length > 0 && !ShareService.shareWebPage(this.hostContext(), title, url)) { this.copyText(url); }
  }
  private clearHistoryByRange(range: HistoryClearRange): void {
    this.ensureSecondaryHydrated();
    if (range === 'all') { this.history = []; StorageService.saveHistory([]); this.toast('已清空全部历史记录'); return; }
    const cutoff = range === 'hour' ? Date.now() - 3600000 : getTodayStartMs();
    const before = this.history.length; this.history = this.history.filter((h: HistoryItem) => h.visitedAt < cutoff);
    StorageService.saveHistory(this.history); const removed = before - this.history.length;
    this.toast(removed > 0 ? `已清除 ${removed} 条历史记录` : '该时间段内无历史记录');
  }
  private authorizeSystemDownloadDir(): void {
    this.ensureSecondaryHydrated();
    this.downloadManager.requestSystemDownloadDir(this.hostContext()).then((dir: string) => {
      this.usingSystemDownloadDir = this.downloadManager.isUsingSystemDownloadDir();
      this.downloadDirLabel = this.downloadManager.getDisplayDownloadDir();
      this.toast(dir.length > 0 ? '已授权：下载文件将默认保存至系统「下载」文件夹' : '未授予系统下载目录权限，暂使用应用目录');
    });
  }
  private resumeOrRetryDownload(guid: string): void {
    if (this.downloadManager.resume(guid)) { return; }
    const rec = this.downloadManager.getRecordByGuid(guid);
    if (rec !== null && rec.url.startsWith('http')) {
      this.withCtrl((c: webview.WebviewController) => { c.startDownload(rec.url); }); this.toast(`正在重新下载：${rec.fileName}`);
    }
  }
  private toggleActiveTabSiteLock(): void {
    const a = this.activeTab();
    if (a === null || a.isNewTab || a.url.length === 0) { return; }
    const lockedSite = AdBlocker.toggleTabSiteLock(a.id, a.url);
    this.syncState();
    fireHaptic(HAPTIC_TICK);
    this.toast(lockedSite.length > 0 ? `已锁定本站（${lockedSite}），禁止跳往外部网站` : '已解除当前站点锁定');
  }

  private toggleWhitelist(): void {
    const a = this.activeTab(); if (a === null || a.isNewTab || a.url.length === 0) { return; }
    if (a.isIncognito) {
      const wl = AdBlocker.toggleIncognitoWhitelist(a.url);
      this.syncAdBlockUiState();
      if (a.isControllerAttached) {
        AdBlocker.applyControllerAdsBlock(a.controller, a.url, true);
        this.syncTabCosmetic(a);
        try { a.controller.refresh(); } catch (_e) {}
      }
      this.syncState();
      this.toast(wl ? '已在当前无痕会话生效，关闭无痕标签后自动清除' : '已恢复当前无痕会话的网页净化防护');
      return;
    }
    const targetHost = AdBlockRuleEngine.normalizeHost(a.url);
    const wl = AdBlocker.toggleWhitelist(a.url); StorageService.saveAdBlockWhitelist(AdBlocker.getWhitelistArray());
    this.syncAdBlockUiState();
    this.syncMountedTabsForHost(targetHost);
    if (a.isControllerAttached) {
      try { a.controller.refresh(); } catch (_e) {}
    }
    this.syncState();
    this.toast(wl ? '已将此站点加入防护白名单' : '已恢复此站点的网页净化与广告拦截');
  }
  private toggleBookmark(): void {
    this.ensureSecondaryHydrated();
    if (this.activeIsNewTab || this.activeUrl.length === 0) { return; }
    const exists = this.bookmarks.some((b: BookmarkItem) => b.url === this.activeUrl);
    this.bookmarks = exists ? this.bookmarks.filter((b: BookmarkItem) => b.url !== this.activeUrl)
      : [{ id: `bm_${Date.now()}`, title: UrlHelper.displayTitle(this.activeTitle, this.activeUrl), url: this.activeUrl, createdAt: Date.now() }, ...this.bookmarks];
    StorageService.saveBookmarks(this.bookmarks); this.toast(exists ? '已取消收藏书签' : '已添加到书签');
  }
  private importBookmarks(): void {
    this.ensureSecondaryHydrated();
    if (this.bookmarkPortingMode.length > 0) { return; }
    this.bookmarkPortingMode = 'import';
    BookmarkPortabilityService.importWithPicker(this.hostContext()).then((res) => {
      this.bookmarkPortingMode = '';
      if (res.status === 'cancelled') { return; }
      if (res.status !== 'ok') { this.toast(res.message || '导入书签失败'); return; }
      const before = this.bookmarks.slice();
      const merged = BookmarkPortabilityService.mergeImportedBookmarks(before, res.items);
      if (merged.addedCount === 0 && merged.updatedFolderCount === 0) {
        this.toast(`所选文件中的 ${res.items.length} 条书签均已存在`);
        return;
      }
      this.bookmarks = merged.merged;
      StorageService.saveBookmarks(merged.merged);
      fireHaptic(HAPTIC_TICK);
      let summary = '';
      if (merged.addedCount > 0 && merged.updatedFolderCount > 0) {
        summary = `已导入 ${merged.addedCount} 条书签，并恢复 ${merged.updatedFolderCount} 条文件夹分类`;
      } else if (merged.addedCount === 0 && merged.updatedFolderCount > 0) {
        summary = `已为 ${merged.updatedFolderCount} 条已有书签恢复文件夹结构`;
      } else if (merged.skippedCount > 0) {
        summary = `已导入 ${merged.addedCount} 条书签（跳过 ${merged.skippedCount} 条重复）`;
      } else {
        summary = `已导入 ${merged.addedCount} 条书签`;
      }
      this.showUndo(summary, () => {
        this.bookmarks = before;
        StorageService.saveBookmarks(before);
      });
    }).catch(() => {
      this.bookmarkPortingMode = '';
      this.toast('导入书签失败');
    });
  }
  private exportBookmarks(): void {
    this.ensureSecondaryHydrated();
    if (this.bookmarkPortingMode.length > 0) { return; }
    if (this.bookmarks.length === 0) { this.toast('暂无可导出的书签'); return; }
    this.bookmarkPortingMode = 'export';
    BookmarkPortabilityService.exportWithPicker(this.hostContext(), this.bookmarks).then((res) => {
      this.bookmarkPortingMode = '';
      if (res.status === 'cancelled') { return; }
      if (res.status !== 'ok') { this.toast(res.message || '导出书签失败'); return; }
      fireHaptic(HAPTIC_TICK);
      this.toast(`已导出 ${res.count} 条书签（${res.fileName}）`);
    }).catch(() => {
      this.bookmarkPortingMode = '';
      this.toast('导出书签失败');
    });
  }
  private deleteItemWithUndo<T extends NamedUrlItem>(items: T[], id: string, label: string, apply: (next: T[]) => void, getLatest: () => T[]): void {
    const idx = items.findIndex((x: T) => x.id === id); if (idx < 0) { return; }
    const removed = items[idx]; apply(items.filter((x: T) => x.id !== id));
    this.showUndo(`已删除${label}「${UrlHelper.displayTitle(removed.title, removed.url)}」`, () => {
      const cur = getLatest(); const pos = Math.max(0, Math.min(cur.length, idx));
      apply([...cur.slice(0, pos), removed, ...cur.slice(pos)]);
    });
  }
  private removeShortcutWithUndo(id: string): void {
    const removed = this.shortcuts.find((s: QuickShortcut) => s.id === id);
    this.shortcuts = ShortcutService.removeShortcut(this.shortcuts, id);
    if (!removed) { return; }
    this.showUndo(`已移除快捷方式「${removed.title}」`, () => { this.shortcuts = ShortcutService.addShortcut(this.shortcuts, removed.title, removed.url); });
  }
  private recordHistory(t: BrowserTab): void {
    this.ensureSecondaryHydrated();
    if (t.isIncognito || t.isNewTab || !t.url.startsWith('http')) { return; }
    const title = UrlHelper.displayTitle(t.title, t.url);
    if (this.history.length > 0 && this.history[0].url === t.url) {
      this.history = [{ id: this.history[0].id, title, url: t.url, visitedAt: Date.now() }, ...this.history.slice(1)];
    } else {
      const combined: HistoryItem[] = [{ id: `his_${Date.now()}_${Math.floor(Math.random() * 999)}`, title, url: t.url, visitedAt: Date.now() }, ...this.history];
      this.history = combined.length > 300 ? combined.slice(0, 300) : combined;
    }
    StorageService.saveHistory(this.history);
  }
  private copyText(text: string): void {
    if (!text) { return; }
    try { pasteboard.getSystemPasteboard().setDataSync(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text)); this.toast('已复制到剪贴板'); }
    catch (_e) { this.toast('复制失败'); }
  }
  private updateSettings(next: BrowserSettings): void {
    const uaChanged = next.userAgentPreset !== this.settings.userAgentPreset || next.customUserAgent !== this.settings.customUserAgent;
    const engineChanged = next.searchEngine !== this.settings.searchEngine;
    const renderChanged = next.renderMode !== this.settings.renderMode;
    const snifferChanged = next.mediaSnifferEnabled !== this.settings.mediaSnifferEnabled;
    const adBlockChanged = next.adBlockEnabled !== this.settings.adBlockEnabled ||
      next.adBlockBlockPopups !== this.settings.adBlockBlockPopups;
    this.settings = next;
    UserAgentManager.setGlobalPreset(next.userAgentPreset, next.customUserAgent);
    AdBlocker.setEnabled(next.adBlockEnabled);
    AdBlocker.setPopupGuardEnabled(next.adBlockBlockPopups);
    MediaSniffer.setEnabled(next.mediaSnifferEnabled);
    StorageService.saveSettings(next); this.syncGripRunning();
    if (!next.autoHideToolbar) { this.isToolbarVisible = true; }
    if (adBlockChanged) {
      this.applyAdBlockSettings(next.adBlockEnabled);
    }
    if (snifferChanged) {
      this.applyMediaSnifferSetting(next.mediaSnifferEnabled);
    }
    if (engineChanged && this.privacyAccepted) {
      KernelOptimizer.preconnectUrl(getSearchEngineOption(next.searchEngine).origin);
      this.toast(`默认搜索引擎已切换为 ${getSearchEngineOption(next.searchEngine).name}`);
    }
    if (renderChanged) { this.toast('渲染进程模式已保存，重启 Molly 后生效'); }
    if (uaChanged) {
      for (let i = 0; i < this.tabs.length; i++) {
        if (this.tabs[i].isControllerAttached && !this.tabs[i].isSleeping) { UserAgentManager.applyToController(this.tabs[i].controller, this.tabs[i].isDesktopMode); }
      }
      this.withCtrl((c: webview.WebviewController) => c.refresh());
      this.toast(`已切换 UA：${UserAgentManager.getPresetById(next.userAgentPreset).name}`);
    }
    this.applyMemory(); this.syncState();
  }

  private handleDownloadsUpdated(recs: DownloadRecord[]): void {
    const prevLen = this.downloads.length;
    this.downloads = recs;
    this.activeDownloadCount = this.downloadManager.getActiveCount();
    if (recs.length > prevLen && recs.length > 0) {
      this.toast(`开始下载：${recs[0].fileName}`);
    }
    const nextStates: Map<string, string> = new Map<string, string>();
    for (let i = 0; i < recs.length; i++) {
      const r = recs[i];
      if (!r.guid.startsWith('stream_')) { continue; }
      const prevState = this.streamDownloadStates.get(r.guid);
      nextStates.set(r.guid, r.state);
      if (prevState === 'downloading' && r.state === 'failed') {
        this.toast(r.failReason.length > 0 ? `下载失败：${r.failReason}` : `下载失败：${r.fileName}`);
      }
    }
    this.streamDownloadStates = nextStates;
  }

  private syncAdBlockUiState(): void {
    this.adBlockSummary = AdBlocker.getSummary();
    this.adBlockCustomRules = this.activeIsIncognito ? AdBlocker.getIncognitoCustomRules() : AdBlocker.getCustomRules();
    this.adBlockSubscriptions = AdBlocker.getSubscriptions();
    this.adBlockWhitelist = this.activeIsIncognito ? AdBlocker.getIncognitoWhitelistArray() : AdBlocker.getWhitelistArray();
    this.adBlockRevision++;
  }

  private getDocumentStartScripts(isIncognito: boolean): Array<ScriptItem> {
    const key = `${isIncognito ? '1' : '0'}_${this.settings.adBlockEnabled}_${this.adBlockRevision}_${this.settings.mediaSnifferEnabled}`;
    if (!isIncognito && key === this.cachedDocStartNormalKey) {
      return this.cachedDocStartNormal;
    }
    if (isIncognito && key === this.cachedDocStartIncognitoKey) {
      return this.cachedDocStartIncognito;
    }
    const list: Array<ScriptItem> = [];
    if (this.settings.adBlockEnabled) {
      const abScripts = AdBlocker.getDocumentStartScripts(isIncognito);
      for (let i = 0; i < abScripts.length; i++) { list.push(abScripts[i]); }
    }
    if (this.settings.mediaSnifferEnabled) {
      const msScripts = MediaSniffer.getDocumentStartScripts();
      for (let i = 0; i < msScripts.length; i++) { list.push(msScripts[i]); }
    }
    if (isIncognito) {
      this.cachedDocStartIncognitoKey = key;
      this.cachedDocStartIncognito = list;
    } else {
      this.cachedDocStartNormalKey = key;
      this.cachedDocStartNormal = list;
    }
    return list;
  }

  private syncTabCosmetic(tab: BrowserTab): void {
    if (!tab.isControllerAttached || tab.isSleeping || tab.isNewTab) { return; }
    const script = AdBlocker.getSyncPageCosmeticScript(tab.url, tab.isIncognito);
    if (script.length > 0) {
      try { tab.controller.runJavaScript(script).catch(() => {}); } catch (_e) {}
    }
  }

  private syncMountedTabsForHost(targetHost: string = ''): void {
    const normTarget = targetHost.length > 0 ? AdBlockRuleEngine.normalizeHost(targetHost) : '';
    for (let i = 0; i < this.tabs.length; i++) {
      const t = this.tabs[i];
      if (!t.isControllerAttached || t.isSleeping || t.isNewTab) { continue; }
      if (normTarget.length > 0) {
        const tabHost = AdBlockRuleEngine.normalizeHost(t.url);
        if (!AdBlockRuleEngine.isDomainMatch(tabHost, normTarget) && !AdBlockRuleEngine.isDomainMatch(normTarget, tabHost)) {
          continue;
        }
      }
      AdBlocker.applyControllerAdsBlock(t.controller, t.url, t.isIncognito);
      this.syncTabCosmetic(t);
    }
  }

  private closeElementPicker(): void {
    this.isElementPickerActive = false;
    const active = this.activeTab();
    if (active !== null && active.isControllerAttached && !active.isNewTab) {
      try {
        active.controller.runJavaScript('(function(){if(window.__mollyPickerCleanup)window.__mollyPickerCleanup();})();').catch(() => {});
      } catch (_e) {}
    }
  }

  private setSubUpdating(id: string, active: boolean): void {
    const exists = this.updatingSubIds.indexOf(id) >= 0;
    if (active && !exists) {
      this.updatingSubIds = [...this.updatingSubIds, id];
    } else if (!active && exists) {
      this.updatingSubIds = this.updatingSubIds.filter((x: string) => x !== id);
    }
  }

  private attachAdBlockBridge(tab: BrowserTab): void {
    if (!this.settings.adBlockEnabled || !tab.isControllerAttached || this.boundAdBlockControllers.has(tab.controller)) { return; }
    const proxy: AdBlockBridgeProxy = {
      report: (payloadJson: string): void => {
        const evt = AdBlocker.parseBridgePayload(payloadJson);
        if (evt === null) { return; }
        if (evt.type === 'pickerClosed') {
          if (tab.id === this.activeTabId) { this.isElementPickerActive = false; }
          return;
        }
        if (evt.type === 'pickRule') {
          if (tab.id === this.activeTabId) { this.isElementPickerActive = false; }
          const rawRule = `${evt.host}##${evt.selector}`;
          const targetTab = tab;
          if (tab.isIncognito) {
            const res = AdBlocker.addIncognitoCustomRule(rawRule);
            if (res.status === 'added') {
              tab.blockedCount = AdBlocker.recordBlocked(tab.id, 1);
              this.scheduleBlockedSync();
              this.syncAdBlockUiState();
              this.syncMountedTabsForHost(evt.host);
              fireHaptic(HAPTIC_TICK);
              this.showUndo('已隐藏元素（仅本次无痕会话生效，关闭无痕标签后自动清除）', () => {
                AdBlocker.removeIncognitoCustomRule(res.rule);
                this.syncAdBlockUiState();
                this.syncMountedTabsForHost(evt.host);
              });
            } else if (res.status === 'duplicate') {
              this.syncTabCosmetic(targetTab);
              this.toast('该规则已在当前无痕会话生效');
            }
            return;
          }
          const res = AdBlocker.addCustomRule(rawRule);
          if (res.status === 'added') {
            tab.blockedCount = AdBlocker.recordBlocked(tab.id, 1);
            this.scheduleBlockedSync();
            this.syncAdBlockUiState();
            this.syncMountedTabsForHost(evt.host);
            fireHaptic(HAPTIC_TICK);
            this.showUndo(`已隐藏页面元素（${res.rule}）`, () => {
              AdBlocker.removeCustomRule(res.rule);
              this.syncAdBlockUiState();
              this.syncMountedTabsForHost(evt.host);
            });
          } else if (res.status === 'duplicate') {
            this.syncTabCosmetic(targetTab);
            this.toast('该规则已存在');
          }
        }
      }
    };
    try {
      tab.controller.registerJavaScriptProxy(proxy, MOLLY_ADBLOCK_BRIDGE_NAME, [], ['report']);
      this.boundAdBlockControllers.add(tab.controller);
    } catch (_e) {}
  }

  private detachAdBlockBridge(tab: BrowserTab): void {
    if (tab.isControllerAttached) {
      try { tab.controller.runJavaScript(AdBlocker.getStopScript()).catch(() => {}); } catch (_e) {}
      if (this.boundAdBlockControllers.has(tab.controller)) {
        try { tab.controller.deleteJavaScriptRegister(MOLLY_ADBLOCK_BRIDGE_NAME); } catch (_e) {}
      }
    }
    this.boundAdBlockControllers.delete(tab.controller);
  }

  private applyAdBlockSettings(enabled: boolean): void {
    if (!enabled) { this.isElementPickerActive = false; }
    for (let i = 0; i < this.tabs.length; i++) {
      const t = this.tabs[i];
      if (!t.isControllerAttached || t.isSleeping || t.isNewTab) { continue; }
      AdBlocker.applyControllerAdsBlock(t.controller, t.url, t.isIncognito);
      if (enabled) {
        this.attachAdBlockBridge(t);
        if (!AdBlocker.isWhitelisted(t.url, t.isIncognito)) {
          this.syncTabCosmetic(t);
        }
      } else {
        this.detachAdBlockBridge(t);
      }
    }
    this.syncAdBlockUiState();
  }

  private startElementPicker(): void {
    const active = this.activeTab();
    if (active === null || active.isNewTab || !active.isControllerAttached) { return; }
    if (!this.settings.adBlockEnabled) {
      this.toast('请先在设置中开启网页净化与广告拦截');
      return;
    }
    if (AdBlocker.isWhitelisted(active.url, active.isIncognito)) {
      this.toast('当前站点在白名单中，请先恢复防护');
      return;
    }
    this.attachAdBlockBridge(active);
    this.isElementPickerActive = true;
    try {
      active.controller.runJavaScript(AdBlocker.getElementPickerScript()).catch(() => {
        this.isElementPickerActive = false;
      });
    } catch (_e) {
      this.isElementPickerActive = false;
    }
  }

  private openAdBlockRulesSheet(): void {
    this.syncAdBlockUiState();
    this.showAdBlockRulesSheet = true;
  }

  private addAdBlockCustomRule(raw: string): boolean {
    if (this.activeIsIncognito) {
      const res = AdBlocker.addIncognitoCustomRule(raw);
      if (res.status === 'invalid') {
        this.toast('规则格式无效，请输入域名、||domain^、/path$popup 或 host##.selector');
        return false;
      }
      if (res.status === 'duplicate') {
        this.toast('该规则已在当前无痕会话生效');
        return false;
      }
      this.syncAdBlockUiState();
      this.syncMountedTabsForHost();
      this.toast(`已添加无痕临时规则：${res.rule}`);
      return true;
    }
    const res = AdBlocker.addCustomRule(raw, () => { this.syncAdBlockUiState(); });
    if (res.status === 'invalid') {
      this.toast('规则格式无效，请输入域名、||domain^、/path$popup 或 host##.selector');
      return false;
    }
    if (res.status === 'duplicate') {
      this.toast('该规则已存在');
      return false;
    }
    this.syncAdBlockUiState();
    this.syncMountedTabsForHost();
    this.toast(`已添加规则：${res.rule}`);
    return true;
  }

  private removeAdBlockCustomRule(rule: string): void {
    if (this.activeIsIncognito) {
      if (!AdBlocker.removeIncognitoCustomRule(rule)) { return; }
      this.syncAdBlockUiState();
      this.syncMountedTabsForHost();
      this.showUndo(`已移除无痕规则（${rule}）`, () => {
        AdBlocker.addIncognitoCustomRule(rule);
        this.syncAdBlockUiState();
        this.syncMountedTabsForHost();
      });
      return;
    }
    if (!AdBlocker.removeCustomRule(rule, () => { this.syncAdBlockUiState(); this.syncMountedTabsForHost(); })) { return; }
    this.syncAdBlockUiState();
    this.syncMountedTabsForHost();
    this.showUndo(`已移除规则（${rule}）`, () => {
      AdBlocker.addCustomRule(rule, () => { this.syncAdBlockUiState(); });
      this.syncAdBlockUiState();
      this.syncMountedTabsForHost();
    });
  }

  private addAdBlockSubscription(name: string, url: string): void {
    if (!AdBlockSubscriptionService.isValidSubscriptionUrl(url)) {
      this.toast('订阅地址无效，请输入合法的 HTTP/HTTPS 链接');
      return;
    }
    const existing = AdBlocker.getSubscriptions();
    if (existing.some((s: AdBlockSubscription) => s.url === url)) {
      this.toast('该规则订阅已存在');
      return;
    }
    if (AdBlockSubscriptionService.isInsecureHttpUrl(url)) {
      this.toast('提示：建议优先使用 HTTPS 规则订阅链接');
    }
    const host = AdBlockRuleEngine.extractHost(url);
    const sub: AdBlockSubscription = {
      id: `sub_${Date.now()}_${Math.floor(Math.random() * 999)}`,
      name: name.length > 0 ? name : (host.length > 0 ? host : '自定义规则订阅'),
      url,
      enabled: true,
      ruleCount: 0,
      updatedAt: 0,
      lastError: ''
    };
    const next = [sub, ...existing];
    AdBlocker.setSubscriptions(next, false);
    this.syncAdBlockUiState();
    this.refreshAdBlockSubscription(sub.id);
  }

  private toggleAdBlockSubscription(id: string, enabled: boolean): void {
    const next = AdBlocker.getSubscriptions().map((s: AdBlockSubscription): AdBlockSubscription =>
      s.id === id ? { id: s.id, name: s.name, url: s.url, enabled, ruleCount: s.ruleCount, updatedAt: s.updatedAt, lastError: s.lastError } : s
    );
    AdBlocker.setSubscriptions(next, true, () => {
      this.syncAdBlockUiState();
      this.syncMountedTabsForHost();
    });
    this.syncAdBlockUiState();
  }

  private refreshAdBlockSubscription(id: string): void {
    if (this.updatingSubIds.indexOf(id) >= 0) { return; }
    const list = AdBlocker.getSubscriptions();
    const target = list.find((s: AdBlockSubscription) => s.id === id);
    if (!target) { return; }
    const baseDir = this.hostContext()?.filesDir || '/data/storage/el2/base/haps/entry/files';
    this.setSubUpdating(id, true);
    AdBlockSubscriptionService.fetchSubscription(target).then((res) => {
      this.setSubUpdating(id, false);
      const current = AdBlocker.getSubscriptions();
      if (!current.some((s: AdBlockSubscription) => s.id === id)) {
        // Subscription was removed while in flight — discard silently without writing orphan cache
        return;
      }
      if (res.ok) {
        AdBlockSubscriptionService.writeCachedText(baseDir, id, res.content);
      }
      const latest = current.map((s: AdBlockSubscription): AdBlockSubscription => {
        if (s.id !== id) { return s; }
        if (res.ok) {
          const finalName = s.name === AdBlockRuleEngine.extractHost(s.url) && res.titleHint.length > 0 ? res.titleHint : s.name;
          return { id: s.id, name: finalName, url: s.url, enabled: s.enabled, ruleCount: res.ruleCount, updatedAt: Date.now(), lastError: '' };
        }
        return { id: s.id, name: s.name, url: s.url, enabled: s.enabled, ruleCount: s.ruleCount, updatedAt: s.updatedAt, lastError: res.error };
      });
      AdBlocker.setSubscriptions(latest, res.ok, () => {
        this.syncAdBlockUiState();
        this.syncMountedTabsForHost();
      });
      this.syncAdBlockUiState();
      this.toast(res.ok ? `已更新订阅，解析 ${res.ruleCount} 条规则` : `更新失败：${res.error}`);
    }).catch(() => {
      this.setSubUpdating(id, false);
      if (AdBlocker.getSubscriptions().some((s: AdBlockSubscription) => s.id === id)) {
        this.toast('更新规则订阅失败');
      }
    });
  }

  private refreshAllAdBlockSubscriptions(): void {
    const subs = AdBlocker.getSubscriptions().filter((s: AdBlockSubscription) => s.enabled && this.updatingSubIds.indexOf(s.id) < 0);
    if (subs.length === 0) {
      this.toast('暂无需要更新的已启用订阅');
      return;
    }
    const baseDir = this.hostContext()?.filesDir || '/data/storage/el2/base/haps/entry/files';
    for (let i = 0; i < subs.length; i++) {
      this.setSubUpdating(subs[i].id, true);
    }
    let okCount = 0;
    let remaining = subs.length;
    const onOneDone = (): void => {
      remaining--;
      if (remaining > 0) { return; }
      AdBlocker.rebuildAllRulesAsync(true, () => {
        this.syncAdBlockUiState();
        this.syncMountedTabsForHost();
      });
      this.toast(`订阅更新完成：成功 ${okCount}/${subs.length} 个`);
    };
    for (let i = 0; i < subs.length; i++) {
      const sub = subs[i];
      AdBlockSubscriptionService.fetchSubscription(sub).then((res) => {
        this.setSubUpdating(sub.id, false);
        const current = AdBlocker.getSubscriptions();
        if (current.some((s: AdBlockSubscription) => s.id === sub.id)) {
          if (res.ok) {
            okCount++;
            AdBlockSubscriptionService.writeCachedText(baseDir, sub.id, res.content);
          }
          const latest = current.map((s: AdBlockSubscription): AdBlockSubscription => {
            if (s.id !== sub.id) { return s; }
            if (res.ok) {
              const finalName = s.name === AdBlockRuleEngine.extractHost(s.url) && res.titleHint.length > 0 ? res.titleHint : s.name;
              return { id: s.id, name: finalName, url: s.url, enabled: s.enabled, ruleCount: res.ruleCount, updatedAt: Date.now(), lastError: '' };
            }
            return { id: s.id, name: s.name, url: s.url, enabled: s.enabled, ruleCount: s.ruleCount, updatedAt: s.updatedAt, lastError: res.error };
          });
          AdBlocker.setSubscriptions(latest, false);
          this.syncAdBlockUiState();
        }
        onOneDone();
      }).catch(() => {
        this.setSubUpdating(sub.id, false);
        onOneDone();
      });
    }
  }

  private removeAdBlockSubscription(id: string): void {
    const baseDir = this.hostContext()?.filesDir || '/data/storage/el2/base/haps/entry/files';
    AdBlockSubscriptionService.cancelFetch(id);
    this.setSubUpdating(id, false);
    AdBlockSubscriptionService.deleteCachedFile(baseDir, id);
    const next = AdBlocker.getSubscriptions().filter((s: AdBlockSubscription) => s.id !== id);
    AdBlocker.setSubscriptions(next, true, () => {
      this.syncAdBlockUiState();
      this.syncMountedTabsForHost();
    });
    this.syncAdBlockUiState();
    this.toast('已移除规则订阅');
  }

  private removeAdBlockWhitelistHost(host: string): void {
    if (this.activeIsIncognito) {
      if (!AdBlocker.removeIncognitoWhitelistHost(host)) { return; }
      this.syncAdBlockUiState();
      this.syncMountedTabsForHost(host);
      this.toast(`已恢复当前无痕会话对 ${host} 的防护`);
      return;
    }
    if (!AdBlocker.removeWhitelistHost(host)) { return; }
    StorageService.saveAdBlockWhitelist(AdBlocker.getWhitelistArray());
    this.syncAdBlockUiState();
    this.syncMountedTabsForHost(host);
    this.showUndo(`已恢复 ${host} 的广告拦截防护`, () => {
      if (AdBlocker.addWhitelistHost(host)) {
        StorageService.saveAdBlockWhitelist(AdBlocker.getWhitelistArray());
        this.syncAdBlockUiState();
        this.syncMountedTabsForHost(host);
      }
    });
  }

  private attachMediaBridge(tab: BrowserTab): void {
    if (!this.settings.mediaSnifferEnabled || !tab.isControllerAttached || this.boundMediaControllers.has(tab.controller)) { return; }
    const proxy: MediaBridgeProxy = {
      report: (payloadJson: string): void => {
        if (MediaSniffer.ingestBridgePayload(tab.id, payloadJson, tab.url, tab.title)) {
          this.scheduleMediaSync(tab.id);
        }
      }
    };
    try {
      tab.controller.registerJavaScriptProxy(proxy, MOLLY_MEDIA_BRIDGE_NAME, [], ['report']);
      this.boundMediaControllers.add(tab.controller);
    } catch (_e) {}
  }

  private detachMediaBridge(tab: BrowserTab): void {
    if (tab.isControllerAttached) {
      try { tab.controller.runJavaScript(MediaSniffer.getStopScript()).catch(() => {}); } catch (_e) {}
      if (this.boundMediaControllers.has(tab.controller)) {
        try { tab.controller.deleteJavaScriptRegister(MOLLY_MEDIA_BRIDGE_NAME); } catch (_e) {}
      }
    }
    this.boundMediaControllers.delete(tab.controller);
  }

  private applyMediaSnifferSetting(enabled: boolean): void {
    if (enabled) {
      for (let i = 0; i < this.tabs.length; i++) {
        const t = this.tabs[i];
        if (t.isControllerAttached && !t.isSleeping && !t.isNewTab) {
          this.attachMediaBridge(t);
          try { t.controller.runJavaScript(MediaSniffer.getInjectScript()).catch(() => {}); } catch (_e) {}
        }
      }
      const active = this.activeTab();
      if (active !== null && active.isControllerAttached && !active.isNewTab) {
        this.pullTabMediaNow(active);
        try {
          active.controller.runJavaScript(`typeof window.${MOLLY_MEDIA_BRIDGE_NAME}==="object"?"1":"0"`).then((res: string) => {
            const mounted = res.includes('1');
            this.toast(mounted ? '已开启网页媒体嗅探，检测到视频时自动提示' : '已开启网页媒体嗅探，可刷新页面以激活全帧嗅探');
          }).catch(() => {
            this.toast('已开启网页媒体嗅探，可刷新页面以激活全帧嗅探');
          });
          return;
        } catch (_e) {}
      }
      this.toast('已开启网页媒体嗅探，检测到视频时自动提示');
    } else {
      for (let i = 0; i < this.tabs.length; i++) { this.detachMediaBridge(this.tabs[i]); }
      this.showMediaSniffSheet = false;
      this.activeSniffedMediaCount = 0;
      this.activeSniffedItems = [];
      this.toast('已关闭网页媒体嗅探');
    }
  }

  private pullTabMediaNow(tab: BrowserTab): void {
    if (!this.settings.mediaSnifferEnabled || !tab.isControllerAttached || tab.isNewTab) { return; }
    try {
      tab.controller.runJavaScript(MediaSniffer.getImmediatePullScript()).then((raw: string) => {
        if (MediaSniffer.ingestImmediatePullResult(tab.id, raw, tab.url, tab.title)) {
          this.scheduleMediaSync(tab.id);
        }
      }).catch(() => {});
    } catch (_e) {}
  }

  private scheduleMediaSync(tabId: string): void {
    if (tabId !== this.activeTabId) { return; }
    if (this.mediaSyncTimerId !== -1) { return; }
    this.mediaSyncTimerId = setTimeout(() => {
      this.mediaSyncTimerId = -1;
      this.syncActiveSniffedMedia();
    }, 120);
  }

  private probeActiveTabDirectSizes(active: BrowserTab, items: SniffedMediaItem[]): void {
    const ua = UserAgentManager.resolveUserAgent(this.settings.userAgentPreset, this.settings.customUserAgent, active.isDesktopMode);
    const tabId = active.id;
    for (let i = 0; i < items.length && i < 6; i++) {
      if (items[i].sizeBytes === 0 && MediaSniffer.isDirectDownloadable(items[i])) {
        MediaSniffer.probeDirectMediaSize(tabId, items[i], active.url, ua, active.isIncognito, () => {
          this.scheduleMediaSync(tabId);
        });
      }
    }
  }

  private syncActiveSniffedMedia(): void {
    if (!this.settings.mediaSnifferEnabled || this.activeTabId.length === 0 || this.activeIsNewTab) {
      if (this.activeSniffedMediaCount !== 0) { this.activeSniffedMediaCount = 0; }
      if (this.activeSniffedItems.length !== 0) { this.activeSniffedItems = []; }
      return;
    }
    const nextCount = MediaSniffer.getCountForTab(this.activeTabId);
    if (this.activeSniffedMediaCount !== nextCount) { this.activeSniffedMediaCount = nextCount; }
    if (this.showMediaSniffSheet) {
      const items = MediaSniffer.getItemsForTab(this.activeTabId);
      this.activeSniffedItems = items;
      const active = this.activeTab();
      if (active !== null && !active.isNewTab) {
        this.probeActiveTabDirectSizes(active, items);
      }
    }
  }

  private openMediaSniffSheet(): void {
    if (!this.settings.mediaSnifferEnabled) { return; }
    const items = MediaSniffer.getItemsForTab(this.activeTabId);
    this.activeSniffedItems = items;
    this.showMediaSniffSheet = true;
    const active = this.activeTab();
    if (active !== null && active.isControllerAttached && !active.isNewTab) {
      this.pullTabMediaNow(active);
      this.probeActiveTabDirectSizes(active, items);
    }
  }

  private rescanActiveTabMedia(): void {
    const active = this.activeTab();
    if (active === null || active.isNewTab || !active.isControllerAttached) { return; }
    MediaSniffer.clearProbedSizesForTab(active.id);
    this.attachMediaBridge(active);
    try {
      active.controller.runJavaScript(MediaSniffer.getInjectScript()).catch(() => {});
      active.controller.runJavaScript(MediaSniffer.getRescanScript()).catch(() => {});
    } catch (_e) {}
    this.pullTabMediaNow(active);
    this.probeActiveTabDirectSizes(active, MediaSniffer.getItemsForTab(active.id));
    this.toast('正在重新扫描当前网页媒体...');
  }

  private downloadSniffedMedia(item: SniffedMediaItem): void {
    if (item.isDrmProtected) { this.toast('该资源受版权保护，无法下载'); return; }
    this.ensureSecondaryHydrated();
    this.showMediaSniffSheet = false;
    const active = this.activeTab();
    const pageUrl = item.pageUrl.length > 0 ? item.pageUrl : (active ? active.url : '');
    const ua = UserAgentManager.resolveUserAgent(this.settings.userAgentPreset, this.settings.customUserAgent, active ? active.isDesktopMode : false);
    const incognito = active ? active.isIncognito : false;
    const headerCandidates = MediaSniffer.buildPlaybackHeaderCandidates(item, pageUrl, ua, incognito);
    let disambiguateTag = '';
    const tabItems = active ? MediaSniffer.getItemsForTab(active.id) : [];
    if (tabItems.length > 1) {
      let dupCount = 0;
      for (let i = 0; i < tabItems.length; i++) {
        if (tabItems[i].title === item.title) { dupCount++; }
      }
      if (dupCount > 1) {
        const res = MediaSniffer.formatResolution(item.width, item.height);
        const leaf = MediaSniffer.extractUrlLeafTag(item.url);
        disambiguateTag = res.length > 0 ? res : (leaf.length >= 2 ? leaf : `${Date.now() % 10000}`);
      }
    }
    const fileName = MediaSniffer.suggestFileName(item, disambiguateTag);
    const mime = item.mime.length > 0 ? item.mime : (item.kind === 'audio' ? 'audio/mpeg' : 'video/mp4');
    this.downloadManager.startCustomDownload(item.url, fileName, mime, headerCandidates, item.sizeBytes, incognito);
  }

  private refreshMediaSourcePage(): void {
    this.closeMediaPlayer();
    this.withCtrl((c: webview.WebviewController, t: BrowserTab) => {
      t.loadError = '';
      t.isLoading = true;
      t.isReaderMode = false;
      t.progress = 15;
      c.refresh();
      this.syncState();
    });
    this.toast('已刷新网页，请点播视频重新获取最新链接');
  }

  private playSniffedMedia(item: SniffedMediaItem): void {
    if (item.isDrmProtected) { this.toast('该资源受版权保护，暂不支持内置播放'); return; }
    const active = this.activeTab();
    if (active !== null && active.isControllerAttached && !active.isNewTab) {
      MediaSniffer.pauseWebMedia(active.controller);
    }
    const pageUrl = item.pageUrl.length > 0 ? item.pageUrl : (active ? active.url : '');
    const ua = UserAgentManager.resolveUserAgent(this.settings.userAgentPreset, this.settings.customUserAgent, active ? active.isDesktopMode : false);
    const incognito = active ? active.isIncognito : false;
    this.showMediaSniffSheet = false;
    this.activePlayingTabId = active ? active.id : '';
    this.activePlayingIsIncognito = incognito;
    this.activePlayingHeaderCandidates = MediaSniffer.buildPlaybackHeaderCandidates(item, pageUrl, ua, incognito);
    this.activePlayingMedia = item;
    this.isMediaPlayerMini = false;
    this.refreshPalette();
  }

  private closeMediaPlayer(): void {
    if (this.isMediaPlayerFullscreen) {
      this.isMediaPlayerFullscreen = false;
      this.setFullScreenWindowMode(false);
    }
    this.activePlayingMedia = null;
    this.activePlayingTabId = '';
    this.activePlayingIsIncognito = false;
    this.isMediaPlayerMini = false;
    this.refreshPalette();
  }
  private onWebScroll(t: BrowserTab, y: number): void {
    if (t.id !== this.activeTabId) { return; }
    t.lastScrollY = y; const delta = y - this.lastScrollY; const blocked = this.hasBlockingOverlay();
    const scrolled = y > 16;
    if (this.isPageScrolled !== scrolled) { this.isPageScrolled = scrolled; }
    if (y <= 180 || blocked) { if (this.showScrollTopFab) { this.showScrollTopFab = false; } }
    else if (y > 680 && delta < -6 && !this.showScrollTopFab) { this.showScrollTopFab = true; }
    else if (delta > 16 && this.showScrollTopFab) { this.showScrollTopFab = false; }
    if (!this.settings.autoHideToolbar || blocked || this.showFindBar || y <= 4) {
      if (!this.isToolbarVisible) { this.isToolbarVisible = true; }
      this.lastScrollY = y; this.scrollAccum = 0; return;
    }
    this.lastScrollY = y;
    const now = Date.now();
    if (now < this.scrollFreezeUntil) { this.scrollAccum = 0; return; }
    if ((delta > 0 && this.scrollAccum < 0) || (delta < 0 && this.scrollAccum > 0)) { this.scrollAccum = 0; }
    this.scrollAccum += delta;
    if (this.scrollAccum > 28 && y > 48 && this.isToolbarVisible) {
      this.isToolbarVisible = false; this.scrollAccum = 0; this.scrollFreezeUntil = now + MOTION_SHEET + 60;
    } else if (this.scrollAccum < -16 && !this.isToolbarVisible) {
      this.isToolbarVisible = true; this.scrollAccum = 0; this.scrollFreezeUntil = now + MOTION_SHEET + 60;
    }
  }
  private closeFind(): void {
    this.showFindBar = false; this.findActiveOrdinal = 0; this.findTotalMatches = 0;
    this.withCtrl((c: webview.WebviewController) => c.clearMatches());
  }
  private perfSnapshot(): PerformanceSnapshot {
    const _r = this.uiRevision;
    return _r >= 0 ? PerformanceMonitor.buildSnapshot(this.tabs, this.settings.renderMode, this.totalBlockedRequests)
      : PerformanceMonitor.buildSnapshot(this.tabs, this.settings.renderMode, this.totalBlockedRequests);
  }

  build() {
    Stack({ alignContent: this.settings.toolbarPosition === ToolbarPosition.TOP ? Alignment.Top : Alignment.Bottom }) {
      // 1. Web Viewport + New Tab Page + Network Error
      Stack({ alignContent: Alignment.Center }) {
        Stack() {
          ForEach(this.mountedWebTabs, (tab: BrowserTab) => {
            Web({ src: tab.url, controller: tab.controller, incognitoMode: tab.isIncognito })
              .id(`molly_web_${tab.id}`).width('100%').height('100%').backgroundColor(this.palette.pageBg)
              .expandSafeArea([SafeAreaType.SYSTEM], this.viewport.webSafeAreaEdges)
              .visibility(tab.id === this.activeTabId ? Visibility.Visible : Visibility.Hidden)
              .javaScriptAccess(true).domStorageAccess(true).fileAccess(true)
              .multiWindowAccess(true).allowWindowOpenMethod(true)
              .imageAccess(!this.settings.noImageMode).onlineImageAccess(!this.settings.noImageMode)
              .zoomAccess(true).overviewModeAccess(true).mixedMode(MixedMode.None).textZoomRatio(this.settings.textZoom)
              .cacheMode(CacheMode.Default).mediaPlayGestureAccess(true)
              .javaScriptOnDocumentStart(this.getDocumentStartScripts(tab.isIncognito))
              .darkMode(this.palette.isDark ? WebDarkMode.On : WebDarkMode.Off).forceDarkAccess(this.palette.isDark && this.settings.forceWebDark)
              .onControllerAttached(() => {
                this.ensureSecondaryHydrated(); tab.isControllerAttached = true; tab.isWebActive = null;
                KernelOptimizer.configureTabController(tab.controller, tab.isDesktopMode);
                AdBlocker.applyControllerAdsBlock(tab.controller, tab.url, tab.isIncognito);
                if (tab.isMuted) { try { tab.controller.setAudioMuted(true); } catch (_e) {} }
                if (this.settings.adBlockEnabled) { this.attachAdBlockBridge(tab); }
                if (this.settings.mediaSnifferEnabled) { this.attachMediaBridge(tab); }
                this.downloadManager.attachToController(tab.controller, this.appSubDir('downloads'), (recs: DownloadRecord[]) => {
                  this.handleDownloadsUpdated(recs);
                });
                KernelOptimizer.syncTabActivity(this.tabs, this.activeTabId);
              })
              .onAdsBlocked((e) => {
                if (e && Array.isArray(e.adsBlocked) && e.adsBlocked.length > 0) {
                  if (AdBlocker.isWhitelisted(tab.url, tab.isIncognito)) { return; }
                  const eventHost = e.url ? AdBlockRuleEngine.normalizeHost(e.url) : '';
                  const tabHost = AdBlockRuleEngine.normalizeHost(tab.url);
                  if (eventHost.length > 0 && tabHost.length > 0 && eventHost !== tabHost) { return; }
                  tab.blockedCount = AdBlocker.recordBlocked(tab.id, e.adsBlocked.length);
                  this.scheduleBlockedSync();
                }
              })
              .onRenderExited(() => {
                tab.isControllerAttached = false; tab.isWebActive = null; tab.isLoading = false;
                this.boundMediaControllers.delete(tab.controller);
                this.boundAdBlockControllers.delete(tab.controller);
                if (tab.id === this.activeTabId && tab.url.length > 0) {
                  tab.controller = new webview.WebviewController();
                  this.mountedWebTabs = this.mountedWebTabs.filter((x: BrowserTab) => x.id !== tab.id);
                  setTimeout(() => { this.syncState(); }, 60);
                }
              })
              .onLoadIntercept((e) => {
                const req = e?.data;
                const u = req ? req.getRequestUrl() : '';
                if (!u || u.length === 0) { return false; }
                if (this.settings.blockAppSchemes && !ResourceAccelerator.isSafeNavigationScheme(u)) {
                  this.toast('已拦截外部应用唤起');
                  return true;
                }
                if (req && req.isMainFrame()) {
                  const decision = AdBlocker.evaluateMainFrameRedirect(tab.id, u);
                  if (decision.blocked) {
                    tab.blockedCount = AdBlocker.recordBlocked(tab.id, 1);
                    this.scheduleBlockedSync();
                    const blockedUrl = u;
                    const targetTab = tab;
                    const host = UrlHelper.formatDisplayHost(blockedUrl) || '外部网站';
                    this.showUndo(`已锁定本站（拦截跳往 ${host}）`, () => {
                      AdBlocker.allowSiteTemporarily(targetTab.id, blockedUrl);
                      if (targetTab.isControllerAttached) {
                        try { targetTab.controller.loadUrl(blockedUrl); } catch (_err) {}
                      }
                    }, '放行一次', 4500, false);
                    return true;
                  }
                } else if (req && !req.isMainFrame()) {
                  if (AdBlocker.shouldBlockSubframeNavigation(u, tab.url, tab.isIncognito)) {
                    tab.blockedCount = AdBlocker.recordBlocked(tab.id, 1);
                    this.scheduleBlockedSync();
                    return true;
                  }
                }
                return false;
              })
              .onInterceptRequest((e) => {
                if (!e?.request) { return null; }
                const res = ResourceAccelerator.handleInterceptRequest(e.request, tab.id, tab.url, tab.isIncognito);
                if (res !== null) { tab.blockedCount = AdBlocker.getTabBlockedCount(tab.id); this.scheduleBlockedSync(); return res; }
                if (this.settings.mediaSnifferEnabled) {
                  try {
                    if (!e.request.isMainFrame() && MediaSniffer.captureNativeRequest(
                      tab.id, e.request.getRequestUrl(), tab.url, tab.title, e.request.getRequestHeader()
                    )) {
                      this.scheduleMediaSync(tab.id);
                    }
                  } catch (_err) {}
                }
                return null;
              })
              .onConsole((e) => {
                if (!tab.isReaderMode) { return false; }
                if ((e?.message ? e.message.getMessage() : '') === READER_EXIT_SIGNAL) { tab.isReaderMode = false; this.syncState(); return true; }
                return false;
              })
              .onPageBegin((e) => {
                if (e?.url) { tab.url = e.url; }
                tab.isLoading = true; tab.isReaderMode = false; tab.progress = 15; tab.loadError = ''; tab.blockedCount = 0;
                if (tab.id === this.activeTabId) { this.isElementPickerActive = false; }
                if (tab.isControllerAttached) {
                  AdBlocker.applyControllerAdsBlock(tab.controller, tab.url, tab.isIncognito);
                  const hostCss = AdBlocker.getHostCosmeticInjectScript(tab.url, tab.isIncognito);
                  if (hostCss.length > 0) { try { tab.controller.runJavaScript(hostCss).catch(() => {}); } catch (_err) {} }
                }
                if (this.settings.mediaSnifferEnabled) {
                  MediaSniffer.resetTab(tab.id, tab.url);
                  if (tab.id === this.activeTabId) { this.activeSniffedMediaCount = 0; this.activeSniffedItems = []; }
                }
                if (tab.id === this.activeTabId) { this.isPageScrolled = false; this.lastScrollY = 0; this.scrollAccum = 0; }
                AdBlocker.resetTabCount(tab.id); PerformanceMonitor.recordPageStart(tab.id); this.syncState();
              })
              .onProgressChange((e) => {
                if (!e) { return; }
                tab.progress = e.newProgress;
                if (e.newProgress >= 100) { tab.isLoading = false; if (tab.id === this.activeTabId) { this.isPullRefreshing = false; } }
                if (tab.id === this.activeTabId) { this.activeProgress = tab.progress; this.activeIsLoading = tab.isLoading; }
              })
              .onTitleReceive((e) => {
                if (e?.title) {
                  tab.title = e.title;
                  if (tab.id === this.activeTabId) { this.activeTitle = tab.title; }
                  if (this.settings.mediaSnifferEnabled && MediaSniffer.onTopTitleChanged(tab.id, e.title)) {
                    this.scheduleMediaSync(tab.id);
                  }
                }
              })
              .onFaviconReceived((e) => {
                if (e?.favicon) {
                  TabPreviewCache.setFavicon(tab.id, e.favicon);
                  if (!tab.isIncognito) { FaviconService.saveFromPixelMap(tab.url, e.favicon); }
                  this.bumpUiRevisionIfNeeded();
                }
              })
              .onPageEnd((e) => {
                if (e?.url) { tab.url = e.url; }
                tab.isLoading = false; tab.progress = 100; if (tab.id === this.activeTabId) { this.isPullRefreshing = false; }
                PerformanceMonitor.recordPageEnd(tab.id);
                if (tab.isControllerAttached) {
                  const hostCss = AdBlocker.getHostCosmeticInjectScript(tab.url, tab.isIncognito);
                  if (hostCss.length > 0) { try { tab.controller.runJavaScript(hostCss).catch(() => {}); } catch (_err) {} }
                }
                try {
                  tab.canGoBack = tab.controller.accessBackward(); tab.canGoForward = tab.controller.accessForward();
                  const t = tab.controller.getTitle(); if (t) { tab.title = t; }
                } catch (_e) {}
                this.totalBlockedRequests = AdBlocker.getTotalBlockedCount(); this.recordHistory(tab); this.syncState(); this.persistSession();
                if (tab.id === this.activeTabId) { this.scheduleActivePreviewCapture(320); }
              })
              .onRefreshAccessedHistory(() => {
                try {
                  tab.canGoBack = tab.controller.accessBackward(); tab.canGoForward = tab.controller.accessForward();
                  const prevHost = AdBlockRuleEngine.extractHost(tab.url);
                  const prevNav = this.settings.mediaSnifferEnabled ? MediaSniffer.normalizeNavigationUrl(tab.url) : '';
                  const u = tab.controller.getUrl();
                  if (u) { tab.url = u; }
                  const nextHost = AdBlockRuleEngine.extractHost(tab.url);
                  if (u && nextHost.length > 0 && nextHost !== prevHost) {
                    AdBlocker.applyControllerAdsBlock(tab.controller, tab.url, tab.isIncognito);
                    const hostCss = AdBlocker.getHostCosmeticInjectScript(tab.url, tab.isIncognito);
                    if (hostCss.length > 0) { try { tab.controller.runJavaScript(hostCss).catch(() => {}); } catch (_err) {} }
                  }
                  if (this.settings.mediaSnifferEnabled && u) {
                    const nextNav = MediaSniffer.normalizeNavigationUrl(tab.url);
                    if (prevNav.length > 0 && nextNav !== prevNav) {
                      MediaSniffer.onSpaNavigation(tab.id, tab.url, tab.title);
                      if (tab.id === this.activeTabId) { this.syncActiveSniffedMedia(); }
                    }
                  }
                  this.syncState();
                } catch (_e) {}
              })
              .onScroll((e) => { if (e) { this.onWebScroll(tab, e.yOffset); } })
              .onOverScroll((e) => {
                if (e && tab.id === this.activeTabId && !this.isToolbarVisible && !this.hasBlockingOverlay() && Math.abs(e.yOffset) > 0) {
                  this.isToolbarVisible = true; this.scrollAccum = 0; this.scrollFreezeUntil = Date.now() + MOTION_SHEET;
                }
              })
              .onWindowNew((e) => {
                if (e?.handler) { e.handler.setWebController(null); }
                const rawTarget = (e?.targetUrl || '').trim();
                const lowTarget = rawTarget.toLowerCase();
                if (rawTarget.length === 0 || lowTarget === 'about:blank' || lowTarget.startsWith('javascript:')) {
                  return;
                }
                if (this.settings.blockAppSchemes && !ResourceAccelerator.isSafeNavigationScheme(rawTarget)) {
                  this.toast('已拦截外部应用唤起');
                  return;
                }
                const popDecision = AdBlocker.evaluatePopup(tab.id, rawTarget, tab.url, e.isUserTrigger, tab.isIncognito);
                if (popDecision.blocked) {
                  tab.blockedCount = AdBlocker.recordBlocked(tab.id, 1);
                  this.scheduleBlockedSync();
                  // Only show actionable notice for explicit user-enabled Site Lock;
                  // ad/untriggered popups increment shield count silently without clobbering user Undo bars.
                  if (popDecision.reason === 'site_lock') {
                    const popUrl = rawTarget;
                    const inc = tab.isIncognito;
                    const sourceTab = tab;
                    const popHost = UrlHelper.formatDisplayHost(popUrl) || '新窗口';
                    this.showUndo(`已锁定本站（拦截新窗口 ${popHost}）`, () => {
                      AdBlocker.allowSiteTemporarily(sourceTab.id, popUrl);
                      const allowedTab = this.makeTab(popUrl, inc, this.settings.desktopModeDefault);
                      AdBlocker.allowSiteTemporarily(allowedTab.id, popUrl);
                      this.tabs = [...this.tabs, allowedTab];
                      this.tabAddedPulseSeq++;
                      this.activateTab(allowedTab.id);
                    }, '放行一次', 4500, false);
                  }
                  return;
                }
                const spawned = this.makeTab(rawTarget, tab.isIncognito, this.settings.desktopModeDefault);
                this.tabs = [...this.tabs, spawned];
                this.tabAddedPulseSeq++;
                this.activateTab(spawned.id);
                this.notifyNewTabOpened(spawned, tab.id, false);
              })
              .onSearchResultReceive((e) => { if (e && tab.id === this.activeTabId) { this.findActiveOrdinal = e.activeMatchOrdinal; this.findTotalMatches = e.numberOfMatches; } })
              .onFullScreenEnter((e) => { this.isFullScreenVideo = true; this.fullScreenHandler = e ? e.handler : null; this.setFullScreenWindowMode(true); })
              .onFullScreenExit(() => { this.isFullScreenVideo = false; this.fullScreenHandler = null; this.setFullScreenWindowMode(false); })
              .onShowFileSelector((e) => e ? this.openFileSelector(e.fileSelector, e.result) : false)
              .onPermissionRequest((e) => { if (e?.request) { this.openPermissionRequest(e.request); } })
              .onSslErrorEventReceive((e) => {
                if (e?.handler) { e.handler.handleCancel(); }
                tab.isLoading = false; tab.loadError = '此网站安全证书校验未通过，Molly 已阻止连接以保护您的隐私安全。'; this.syncState();
              })
              .onContextMenuShow((e) => {
                if (!e) { return false; }
                const linkUrl = e.param ? (e.param.getLinkUrl() || '') : '';
                const srcUrl = e.param ? (e.param.getSourceUrl() || '') : '';
                const imageUrl = (e.param && e.param.existsImageContents() && srcUrl.length > 0) ? srcUrl : '';
                if (linkUrl.length === 0 && imageUrl.length === 0) { return false; }
                this.contextMenuResult = e.result ? e.result : null;
                this.contextMenuData = { linkUrl, imageUrl, linkText: e.param ? (e.param.getSelectionText() || '') : '' };
                fireHaptic(HAPTIC_LONG_PRESS); this.showContextMenu = true; return true;
              })
              .onAlert((e) => { if (!e) { return false; } this.openJsDialog('alert', e.url || tab.url, e.message || '', '', e.result); return true; })
              .onConfirm((e) => { if (!e) { return false; } this.openJsDialog('confirm', e.url || tab.url, e.message || '', '', e.result); return true; })
              .onPrompt((e) => { if (!e) { return false; } this.openJsDialog('prompt', e.url || tab.url, e.message || '', e.value || '', e.result); return true; })
              .onErrorReceive((e) => {
                if (!e?.request?.isMainFrame()) { return; }
                const code = e.error ? e.error.getErrorCode() : 0; const info = e.error ? e.error.getErrorInfo() : '网页加载失败';
                if (code === -3 || info.includes('ERR_ABORTED')) { return; }
                tab.isLoading = false; tab.loadError = info; this.syncState();
              })
          }, (tab: BrowserTab) => tab.id)
        }.width('100%').height('100%').backgroundColor(this.palette.pageBg)
          .expandSafeArea([SafeAreaType.SYSTEM], this.viewport.webSafeAreaEdges)

        if (this.activeIsNewTab) {
          Column() {
            NewTabPage({
              palette: this.palette, isIncognito: this.activeIsIncognito, searchEngine: this.settings.searchEngine,
              toolbarPosition: this.settings.toolbarPosition, autoHideToolbar: this.settings.autoHideToolbar,
              shortcuts: this.shortcuts, totalBlockedRequests: this.totalBlockedRequests,
              estimatedMemorySavedMb: PerformanceMonitor.estimateMemorySavedMb(this.sleepingTabCount, this.totalBlockedRequests),
              bottomClearance: this.viewport.chromeBottomAboveSafe,
              safeLeft: this.windowSafeInsets.safeLeft, safeRight: this.windowSafeInsets.safeRight,
              layout: this.layout,
              onSearchBarTap: () => this.openOmnibox(), onOpenUrl: (u: string) => this.navigate(u),
              onToggleToolbarPosition: () => this.toggleToolbarPos(), onOpenPerformanceCenter: () => this.openPerformanceCenter(),
              onRequestAddShortcut: () => { this.ensureSecondaryHydrated(); this.showAddShortcutSheet = true; },
              onRemoveShortcut: (id: string) => this.removeShortcutWithUndo(id),
              onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('ntp', h)
            })
          }.width('100%').height('100%')
            .transition(
              TransitionEffect.OPACITY.animation({ duration: MOTION_STANDARD, curve: Curve.FastOutSlowIn })
                .combine(TransitionEffect.scale({ x: 0.96, y: 0.96 }).animation({ duration: MOTION_STANDARD, curve: Curve.FastOutSlowIn }))
            )
        }

        if (!this.activeIsNewTab && this.activeLoadError.length > 0 && !this.activeIsLoading) {
          Column({ space: 14 }) {
            Stack({ alignContent: Alignment.Center }) { Image($r('app.media.ic_globe')).width(28).height(28).fillColor(this.palette.textSecondary) }.width(64).height(64).borderRadius(32).backgroundColor(this.palette.chipBg)
            Text('无法访问此网站').fontSize(18).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            Text(this.activeLoadError).fontSize(13).fontColor(this.palette.textSecondary).textAlign(TextAlign.Center).lineHeight(19)
            Button('重新加载').height(40).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.onAccent).backgroundColor(this.palette.accent).borderRadius(20).padding({ left: 24, right: 24 }).onClick(() => this.reloadOrStop())
          }.width('100%').height('100%').padding(28).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center).backgroundColor(this.palette.pageBg).transition(fullPageTransition())
        }
      }.width('100%').height('100%').padding({ top: this.viewport.webPadTop, bottom: this.viewport.webPadBottom }).clip(true)
        .animation({ duration: MOTION_SHEET, curve: Curve.FastOutSlowIn })
        .backgroundColor(this.palette.pageBg).expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .parallelGesture(
          PanGesture({ direction: PanDirection.Down, distance: 14 })
            .onActionStart(() => {
              this.pullHapticFired = false;
              this.pullEligible = this.settings.pullToRefreshEnabled && !this.activeIsNewTab && !this.activeIsLoading && !this.isFullScreenVideo && !this.hasBlockingOverlay() && this.lastScrollY <= 2;
            })
            .onActionUpdate((e: GestureEvent) => {
              if (!this.pullEligible || !e) { return; }
              if (this.lastScrollY > 2) { this.pullEligible = false; if (this.pullDistanceVp !== 0) { this.pullDistanceVp = 0; } return; }
              const dy = e.offsetY;
              if (dy > 0) {
                const quantized = Math.round(Math.min(220, dy) * 2) / 2;
                if (this.pullDistanceVp !== quantized) { this.pullDistanceVp = quantized; }
                if (dy >= DEEP_PULL_THRESHOLD_VP && !this.pullHapticFired) { this.pullHapticFired = true; fireHaptic(HAPTIC_THRESHOLD); }
                else if (dy < DEEP_PULL_THRESHOLD_VP - 12 && this.pullHapticFired) { this.pullHapticFired = false; }
              } else if (this.pullDistanceVp !== 0) { this.pullDistanceVp = 0; }
            })
            .onActionEnd(() => {
              if (this.pullEligible && this.pullDistanceVp >= DEEP_PULL_THRESHOLD_VP) { this.isPullRefreshing = true; this.pullDistanceVp = 0; this.triggerPullRefresh(); }
              else if (this.pullDistanceVp !== 0) { this.pullDistanceVp = 0; }
              this.pullEligible = false; this.pullHapticFired = false;
            })
            .onActionCancel(() => { this.pullEligible = false; this.pullHapticFired = false; this.pullDistanceVp = 0; })
        )

      // 1.5 Subtle Top Status-Bar Readability Scrim for Scrolled Immersive Modes (wide phone / square / landscape)
      if (this.viewport.showImmersiveTopScrim && this.isPageScrolled) {
        PassThroughLayer({ alignContent: Alignment.Top, hitMode: HitTestMode.None }) {
          Row()
            .width('100%').height(this.windowSafeInsets.safeTop)
            .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
            .linearGradient({
              direction: GradientDirection.Bottom,
              colors: [[this.palette.isDark ? '#61202124' : '#61FFFFFF', 0.0], ['#00000000', 1.0]]
            })
            .hitTestBehavior(HitTestMode.None)
            .transition(TransitionEffect.OPACITY.animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn }))
        }
      }

      // 2. Deep Pull-to-Refresh Puck
      if (!this.isFullScreenVideo && !this.activeIsNewTab && (this.pullDistanceVp > 0 || this.isPullRefreshing)) {
        PassThroughLayer({ alignContent: Alignment.Top, hitMode: HitTestMode.None }) {
          PullToRefreshIndicator({
            palette: this.palette, pullDistanceVp: this.pullDistanceVp, thresholdVp: DEEP_PULL_THRESHOLD_VP, isRefreshing: this.isPullRefreshing,
            topBaseOffset: this.viewport.pullRefreshTopOffset
          })
        }
      }

      // 3. Scroll-to-Top Micro FAB
      if (this.showScrollTopFab && !this.isFullScreenVideo && !this.activeIsNewTab && !this.hasBlockingOverlay()) {
        PassThroughLayer({ alignContent: this.settings.smartAdaptiveLayout && this.effectiveHand() === 'left' ? Alignment.BottomStart : Alignment.BottomEnd }) {
          Button({ type: ButtonType.Circle, stateEffect: true }) { Image($r('app.media.ic_chevron_up')).width(20).height(20).fillColor(this.palette.iconPrimary) }
            .width(42).height(42).backgroundColor(this.palette.floatingBarBg).backgroundBlurStyle(BlurStyle.Thin).border({ width: 0.7, color: this.palette.floatingBorder })
            .shadow({ radius: 16, color: this.palette.shadowColor, offsetX: 0, offsetY: 4 })
            .margin({
              left: Math.max(16, this.windowSafeInsets.safeLeft + 8),
              right: Math.max(16, this.windowSafeInsets.safeRight + 8),
              bottom: this.viewport.scrollFabBottomMargin
            })
            .onClick(() => { this.showScrollTopFab = false; this.withCtrl((c: webview.WebviewController) => { ReaderModeEngine.scrollToTop(c); }); })
            .transition(TransitionEffect.OPACITY.animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn }).combine(TransitionEffect.scale({ x: 0.86, y: 0.86 }).animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn })))
        }
      }

      // 4. Chrome Single-Row Toolbar (direct sibling in root Stack — zero .position() so expandSafeArea & sibling hit-blocking both work 100% natively)
      if (!this.isFullScreenVideo) {
        ChromeToolbar({
          palette: this.palette, toolbarPosition: this.settings.toolbarPosition, isVisible: this.viewport.effectiveToolbarVisible,
          viewport: this.viewport, reducedMotion: this.reducedMotion, currentUrl: this.activeUrl, isNewTab: this.activeIsNewTab,
          isLoading: this.activeIsLoading, progress: this.activeProgress, canGoBack: this.activeCanGoBack, canGoForward: this.activeCanGoForward,
          tabCount: this.activeGroupTabCount, tabAddedPulseSeq: this.tabAddedPulseSeq, isIncognito: this.activeIsIncognito, isDesktopMode: this.activeIsDesktopMode, isReaderMode: this.activeIsReaderMode,
          isMuted: this.activeIsMuted, blockedCount: this.activeBlockedCount,
          sniffedMediaCount: this.settings.mediaSnifferEnabled ? this.activeSniffedMediaCount : 0,
          activeDownloadCount: this.activeDownloadCount,
          effectiveHand: this.effectiveHand(), smartAdaptiveLayout: this.settings.smartAdaptiveLayout, layout: this.layout,
          onBack: () => this.withCtrl((c: webview.WebviewController) => { if (c.accessBackward()) { c.backward(); this.isToolbarVisible = true; } }),
          onForward: () => this.withCtrl((c: webview.WebviewController) => { if (c.accessForward()) { c.forward(); this.isToolbarVisible = true; } }),
          onBackLongPress: () => this.openTabHistory(false), onForwardLongPress: () => this.openTabHistory(true),
          onReloadOrStop: () => this.reloadOrStop(), onOmniboxTap: () => this.openOmnibox(), onSiteInfoTap: () => { this.showSiteInfo = true; },
          onMediaSniffTap: () => this.openMediaSniffSheet(),
          onTabSwitcherTap: () => this.openTabSwitcher(), onTabCounterLongPress: () => { this.showTabQuickActions = true; },
          onSwipeSwitchTab: (d: number) => this.swipeTab(d), onMenuTap: () => { this.ensureSecondaryHydrated(); this.showOverflowMenu = true; }
        })
      }

      // 5. Find-in-Page Bar (direct sibling at same anchor edge as ChromeToolbar)
      if (this.showFindBar) {
        FindInPageBar({
          palette: this.palette, toolbarPosition: this.settings.toolbarPosition, layout: this.layout,
          safeLeft: this.windowSafeInsets.safeLeft, safeRight: this.windowSafeInsets.safeRight,
          activeMatchOrdinal: this.findActiveOrdinal, totalMatches: this.findTotalMatches,
          onSearch: (kw: string) => this.withCtrl((c: webview.WebviewController) => { if (kw.trim().length === 0) { c.clearMatches(); this.findActiveOrdinal = 0; this.findTotalMatches = 0; } else { c.searchAllAsync(kw); } }),
          onPrev: () => this.withCtrl((c: webview.WebviewController) => c.searchNext(false)), onNext: () => this.withCtrl((c: webview.WebviewController) => c.searchNext(true)), onClose: () => this.closeFind()
        })
      }

      // 6. Site Info Sheet
      if (this.showSiteInfo && !this.activeIsNewTab) {
        SiteInfoSheet({
          palette: this.palette, toolbarPosition: this.settings.toolbarPosition,
          topMargin: this.viewport.menuTopMargin, bottomMargin: this.viewport.menuBottomMargin,
          safeLeft: this.windowSafeInsets.safeLeft, safeRight: this.windowSafeInsets.safeRight,
          currentUrl: this.activeUrl, pageTitle: this.activeTitle,
          blockedCount: this.activeBlockedCount, adBlockEnabled: this.settings.adBlockEnabled,
          isSiteWhitelisted: AdBlocker.isWhitelisted(this.activeUrl, this.activeIsIncognito),
          isSiteLocked: this.activeSiteLocked, lockedSiteName: this.activeLockedSiteName,
          isReaderModeActive: this.activeIsReaderMode,
          isDesktopMode: this.activeIsDesktopMode, isMuted: this.activeIsMuted, isIncognito: this.activeIsIncognito, textZoom: this.settings.textZoom, layout: this.layout,
          onDismiss: () => { this.showSiteInfo = false; }, onToggleSiteWhitelist: () => this.toggleWhitelist(),
          onToggleSiteLock: () => this.toggleActiveTabSiteLock(),
          onStartElementPicker: () => this.startElementPicker(), onOpenAdBlockRules: () => this.openAdBlockRulesSheet(),
          onToggleReaderMode: () => { this.showSiteInfo = false; this.toggleReader(); }, onToggleDesktopMode: () => { this.showSiteInfo = false; this.toggleDesktop(); },
          onToggleMute: () => this.toggleTabMute(), onChangeTextZoom: (z: number) => this.patchSettings((d: BrowserSettings) => { d.textZoom = z; }),
          onClearSiteData: () => { const a = this.activeTab(); if (a !== null) { KernelOptimizer.clearBrowsingCache([a], false); this.toast('已清除当前页面缓存'); } },
          onCopyUrl: () => this.copyText(this.activeUrl), onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('siteInfo', h)
        })
      }

      // 7. Chrome 3-Dot Overflow Menu
      if (this.showOverflowMenu) {
        OverflowMenu({
          palette: this.palette, toolbarPosition: this.settings.toolbarPosition,
          topMargin: this.viewport.menuTopMargin, bottomMargin: this.viewport.menuBottomMargin,
          startPad: this.viewport.menuStartPad, endPad: this.viewport.menuEndPad,
          isNewTab: this.activeIsNewTab,
          isBookmarked: !this.activeIsNewTab && this.bookmarks.some((b: BookmarkItem) => b.url === this.activeUrl),
          isDesktopMode: this.activeIsDesktopMode, isReaderMode: this.activeIsReaderMode, sleepingTabCount: this.sleepingTabCount,
          activeDownloadCount: this.activeDownloadCount, offlineCount: this.offlinePages.length,
          totalBlockedCount: this.totalBlockedRequests,
          adBlockEnabled: this.settings.adBlockEnabled,
          isSiteWhitelisted: !this.activeIsNewTab && AdBlocker.isWhitelisted(this.activeUrl, this.activeIsIncognito),
          mediaSnifferEnabled: this.settings.mediaSnifferEnabled,
          sniffedMediaCount: this.settings.mediaSnifferEnabled ? this.activeSniffedMediaCount : 0,
          anchorLeft: this.settings.smartAdaptiveLayout && this.effectiveHand() === 'left', layout: this.layout,
          onDismiss: () => { this.showOverflowMenu = false; }, onNewTab: () => this.createTab('', false, true), onNewIncognitoTab: () => this.createTab('', true, true),
          onToggleBookmark: () => this.toggleBookmark(), onToggleToolbarPosition: () => this.toggleToolbarPos(),
          onToggleDesktopMode: () => this.toggleDesktop(), onToggleReaderMode: () => this.toggleReader(),
          onAddToSpeedDial: () => { if (!this.activeIsNewTab && this.activeUrl.length > 0) { this.shortcuts = ShortcutService.addShortcut(this.shortcuts, UrlHelper.displayTitle(this.activeTitle, this.activeUrl), this.activeUrl); this.toast('已添加到主页快捷方式'); } },
          onReload: () => this.reloadOrStop(), onOpenBookmarks: () => this.openPanel(ActivePanelType.BOOKMARKS), onOpenHistory: () => this.openPanel(ActivePanelType.HISTORY),
          onOpenDownloads: () => this.openDownloads(), onOpenOfflinePages: () => this.openPanel(ActivePanelType.OFFLINE), onSaveOfflinePage: () => this.saveCurrentPageOffline(),
          onOpenFindInPage: () => { this.showFindBar = true; }, onCopyUrl: () => this.copyText(this.activeUrl),
          onSharePage: () => this.sharePage(this.activeTitle, this.activeUrl), onOpenPerformanceCenter: () => this.openPerformanceCenter(),
          onOpenMediaSniff: () => this.openMediaSniffSheet(), onStartElementPicker: () => this.startElementPicker(), onOpenSettings: () => this.openPanel(ActivePanelType.SETTINGS)
        })
      }

      // 8. Omnibox Editor
      if (this.showOmnibox) {
        OmniboxOverlay({
          palette: this.palette, toolbarPosition: this.settings.toolbarPosition, layout: this.layout,
          initialUrl: this.activeIsNewTab ? '' : this.activeUrl, currentTitle: this.activeIsNewTab ? '' : this.activeTitle,
          isIncognito: this.activeIsIncognito, searchEngine: this.settings.searchEngine, bookmarks: this.bookmarks, history: this.history,
          onSubmit: (raw: string) => this.navigate(raw), onCopyUrl: (u: string) => this.copyText(u),
          onShareUrl: (title: string, u: string) => this.sharePage(title, u), onDismiss: () => { this.showOmnibox = false; }
        })
      }

      // 9. Tab Switcher Grid
      if (this.showTabSwitcher) {
        TabSwitcherOverlay({
          palette: this.palette, tabs: this.tabs, recentlyClosedTabs: this.recentlyClosedTabs,
          activeTabId: this.activeTabId, showingIncognito: this.tabSwitcherIncognito, fabPositionMode: this.settings.fabPositionMode,
          effectiveHand: this.effectiveHand(), smartAdaptiveLayout: this.settings.smartAdaptiveLayout, detectionSource: this.gripSource, layout: this.layout, uiRevision: this.uiRevision,
          onSelectTab: (id: string) => this.activateTab(id), onCloseTab: (id: string) => this.closeTab(id), onNewTab: (inc: boolean) => this.createTab('', inc, true),
          onCloseAllInGroup: (inc: boolean) => this.closeGroup(inc), onSwitchGroup: (inc: boolean) => { this.tabSwitcherIncognito = inc; },
          onChangeFabMode: (m: FabPositionMode) => {
            this.patchSettings((d: BrowserSettings) => { d.fabPositionMode = m; });
            this.toast(`新建按钮位置：${m === FabPositionMode.AUTO_GRIP ? '智能握持自适应' : (m === FabPositionMode.LEFT ? '固定左下角' : '固定右下角')}`);
          },
          onRestoreClosedTab: (item: RecentlyClosedTab) => this.restoreRecentlyClosed(item),
          onClearRecentlyClosed: () => { this.recentlyClosedTabs = []; this.toast('已清空最近关闭记录'); },
          onDismiss: () => { this.showTabSwitcher = false; }, onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('tabSwitcher', h)
        })
      }

      // 10. Downloads Overlay
      if (this.showDownloads) {
        DownloadsOverlay({
          palette: this.palette, layout: this.layout,
          downloads: this.downloads, usingSystemDownloadDir: this.usingSystemDownloadDir, downloadDirLabel: this.downloadDirLabel,
          onDismiss: () => { this.showDownloads = false; }, onAuthorizeSystemDownloadDir: () => this.authorizeSystemDownloadDir(),
          onOpenFile: (rec: DownloadRecord, done: () => void) => {
            ShareService.openLocalFile(this.hostContext(), rec.savePath, rec.fileName, rec.mimeType).then((ok: boolean) => {
              done(); if (!ok) { this.toast('文件不存在或系统暂无可打开此类型的应用'); }
            }).catch(() => { done(); });
          },
          onShareFile: (rec: DownloadRecord) => { if (!ShareService.shareLocalFile(this.hostContext(), rec.savePath, rec.fileName)) { this.toast('文件不存在，无法分享'); } },
          onCopyUrl: (u: string) => this.copyText(u), onPause: (g: string) => { this.downloadManager.pause(g); }, onResume: (g: string) => this.resumeOrRetryDownload(g),
          onCancel: (g: string) => { this.downloadManager.cancel(g); this.toast('已取消下载'); },
          onDelete: (g: string, delFile: boolean) => { this.downloadManager.removeRecord(g, delFile); this.toast(delFile ? '已删除记录与本地文件' : '已移除下载记录'); },
          onClearCompleted: () => { this.downloadManager.clearCompleted(); this.toast('已清除已完成的下载记录'); },
          onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('downloads', h)
        })
      }

      // 11. Bookmarks / History / Offline / Settings Sheets
      if (this.activePanel !== ActivePanelType.NONE) {
        PanelsOverlay({
          palette: this.palette, panelType: this.activePanel,
          bookmarks: this.bookmarks, history: this.history, offlinePages: this.offlinePages, settings: this.settings,
          detectedHand: this.detectedHand, gripSource: this.gripSource, layout: this.layout, bookmarkPortingMode: this.bookmarkPortingMode,
          adBlockRuleCount: this.adBlockSummary.totalRuleCount,
          onDismiss: () => { this.activePanel = ActivePanelType.NONE; }, onOpenUrl: (u: string) => this.navigate(u),
          onOpenUrlInNewTab: (u: string) => this.createTab(u, false, true), onCopyUrl: (u: string) => this.copyText(u),
          onEditBookmark: (id: string, title: string, url: string) => {
            const resolved = UrlHelper.resolveInput(url, this.settings.searchEngine);
            this.bookmarks = this.bookmarks.map((b: BookmarkItem): BookmarkItem => b.id === id ? { id: b.id, title, url: resolved.length > 0 ? resolved : url, createdAt: b.createdAt, folder: b.folder } : b);
            StorageService.saveBookmarks(this.bookmarks); this.toast('书签已更新');
          },
          onDeleteBookmark: (id: string) => this.deleteItemWithUndo<BookmarkItem>(this.bookmarks, id, '书签', (n: BookmarkItem[]) => { this.bookmarks = n; StorageService.saveBookmarks(n); }, () => this.bookmarks),
          onImportBookmarks: () => this.importBookmarks(),
          onExportBookmarks: () => this.exportBookmarks(),
          onDeleteHistoryItem: (id: string) => this.deleteItemWithUndo<HistoryItem>(this.history, id, '历史', (n: HistoryItem[]) => { this.history = n; StorageService.saveHistory(n); }, () => this.history),
          onClearHistory: (range: HistoryClearRange) => this.clearHistoryByRange(range),
          onOpenOfflinePage: (item: OfflinePageItem) => { this.createTab(`file://${item.filePath}`, false, true); },
          onDeleteOfflinePage: (id: string) => {
            const target = this.offlinePages.find((o: OfflinePageItem) => o.id === id); if (target) { OfflineArchiveService.deleteArchiveFile(target.filePath); }
            this.offlinePages = this.offlinePages.filter((o: OfflinePageItem) => o.id !== id); StorageService.saveOfflinePages(this.offlinePages); this.toast('已删除离线网页');
          },
          onClearCacheAndCookies: () => { KernelOptimizer.clearBrowsingCache(this.tabs, true); this.toast('已清除浏览缓存与 Cookie'); },
          onCopyUserAgent: (ua: string) => this.copyText(ua), onOpenPerformanceCenter: () => this.openPerformanceCenter(),
          onOpenAdBlockRules: () => this.openAdBlockRulesSheet(),
          onOpenPrivacyPolicy: () => { this.showPrivacySheet = true; }, onUpdateSettings: (next: BrowserSettings) => this.updateSettings(next),
          onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('panels', h)
        })
      }

      // 11.5 AdBlock Rules & Advanced Protection Management
      if (this.showAdBlockRulesSheet) {
        AdBlockRulesSheet({
          palette: this.palette,
          settings: this.settings,
          layout: this.layout,
          isIncognito: this.activeIsIncognito,
          summary: this.adBlockSummary,
          customRules: this.adBlockCustomRules,
          subscriptions: this.adBlockSubscriptions,
          whitelistHosts: this.adBlockWhitelist,
          updatingSubIds: this.updatingSubIds,
          onDismiss: () => { this.showAdBlockRulesSheet = false; },
          onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('adBlockRules', h),
          onUpdateSettings: (next: BrowserSettings) => this.updateSettings(next),
          onAddCustomRule: (raw: string) => this.addAdBlockCustomRule(raw),
          onRemoveCustomRule: (rule: string) => this.removeAdBlockCustomRule(rule),
          onAddSubscription: (name: string, url: string) => this.addAdBlockSubscription(name, url),
          onToggleSubscription: (id: string, enabled: boolean) => this.toggleAdBlockSubscription(id, enabled),
          onRefreshSubscription: (id: string) => this.refreshAdBlockSubscription(id),
          onRefreshAllSubscriptions: () => this.refreshAllAdBlockSubscriptions(),
          onRemoveSubscription: (id: string) => this.removeAdBlockSubscription(id),
          onRemoveWhitelistHost: (host: string) => this.removeAdBlockWhitelistHost(host)
        })
      }

      // 12. Performance Center
      if (this.showPerformanceSheet) {
        PerformanceSheet({
          palette: this.palette, snapshot: this.perfSnapshot(), layout: this.layout,
          onDismiss: () => { this.showPerformanceSheet = false; },
          onOptimizeMemory: () => {
            const n = KernelOptimizer.applyMemorySaver(this.tabs, this.activeTabId, true, 1);
            KernelOptimizer.syncTabActivity(this.tabs, this.activeTabId); this.syncState();
            this.toast(n > 0 ? `已休眠 ${n} 个后台标签释放内存` : '当前内存已处于最优');
          },
          onPreconnectTopSites: () => {
            const lim = Math.min(4, this.shortcuts.length);
            for (let i = 0; i < lim; i++) { KernelOptimizer.preconnectUrl(this.shortcuts[i].url); }
            KernelOptimizer.preconnectUrl(getSearchEngineOption(this.settings.searchEngine).origin);
            this.toast(`已预热 ${lim + 1} 个常用站点连接`);
          }
        })
      }

      // 12.5 Add Homepage Shortcut Sheet (Bookmark Picker + Manual)
      if (this.showAddShortcutSheet) {
        AddShortcutSheet({
          palette: this.palette, layout: this.layout,
          bookmarks: this.bookmarks, shortcuts: this.shortcuts,
          onAddShortcut: (t: string, u: string) => {
            this.shortcuts = ShortcutService.addShortcut(this.shortcuts, t, u);
            this.toast(`已添加「${t}」到主页快捷方式`);
          },
          onRemoveShortcutByUrl: (u: string) => {
            const key = ShortcutService.canonicalKey(u);
            const target = this.shortcuts.find((s: QuickShortcut) => ShortcutService.canonicalKey(s.url) === key);
            if (target) {
              this.shortcuts = ShortcutService.removeShortcut(this.shortcuts, target.id);
              this.toast(`已从主页移除「${target.title}」`);
            }
          },
          onDismiss: () => { this.showAddShortcutSheet = false; }
        })
      }

      // 12.6 Media Sniff Sheet
      if (this.showMediaSniffSheet && this.settings.mediaSnifferEnabled) {
        MediaSniffSheet({
          palette: this.palette, layout: this.layout,
          items: this.activeSniffedItems,
          currentPageHost: UrlHelper.formatDisplayHost(this.activeUrl),
          reducedMotion: this.reducedMotion,
          onPlay: (item: SniffedMediaItem) => this.playSniffedMedia(item),
          onDownload: (item: SniffedMediaItem) => this.downloadSniffedMedia(item),
          onCopyUrl: (u: string) => this.copyText(u),
          onRescan: () => this.rescanActiveTabMedia(),
          onDismiss: () => { this.showMediaSniffSheet = false; }
        })
      }

      // 12.7 Lightweight Native Media Player (Immersive Overlay <-> Draggable Floating Mini-Window)
      if (this.activePlayingMedia !== null) {
        LightweightMediaPlayer({
          palette: this.palette,
          headerCandidates: this.activePlayingHeaderCandidates,
          mediaItem: this.activePlayingMedia,
          layout: this.layout,
          reducedMotion: this.reducedMotion,
          onClose: () => this.closeMediaPlayer(),
          onCopyUrl: (u: string) => this.copyText(u),
          onDownload: (item: SniffedMediaItem) => this.downloadSniffedMedia(item),
          onRefreshSource: () => this.refreshMediaSourcePage(),
          onFullscreenChange: (fs: boolean, preferLandscape: boolean) => { this.isMediaPlayerFullscreen = fs; this.setFullScreenWindowMode(fs, preferLandscape); },
          onMiniModeChange: (mini: boolean) => { this.isMediaPlayerMini = mini; this.refreshPalette(); },
          onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('mediaPlayer', h)
        })
      }

      // 13. Unified Undo Snackbar
      if (this.undoBannerText.length > 0) {
        PassThroughLayer({ alignContent: Alignment.Bottom }) {
          Row({ space: 10 }) {
            Text(this.undoBannerText).fontSize(13).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            Button(this.undoActionLabel).height(32).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.accent).backgroundColor(this.palette.accentSoftBg).borderRadius(16).padding({ left: 14, right: 14 }).onClick(() => this.triggerUndo())
          }.width('92%').constraintSize({ maxWidth: Math.min(this.layout.sheetMaxWidth, 440) }).height(48).padding({ left: 16, right: 10 })
            .borderRadius(24).backgroundColor(this.palette.surfaceElevated).border({ width: 0.6, color: this.palette.divider }).shadow({ radius: 24, color: this.palette.shadowColor, offsetX: 0, offsetY: 6 })
            .margin({
              left: this.windowSafeInsets.safeLeft,
              right: this.windowSafeInsets.safeRight,
              bottom: this.showTabSwitcher ? 68 : ((this.activePanel !== ActivePanelType.NONE || this.showDownloads || this.showAdBlockRulesSheet) ? 16 : this.viewport.snackbarBottomMargin)
            })
            .onClick(() => {})
            .transition(snackbarTransition())
        }
      }

      // 14-18. Modals & Sheets
      if (this.showContextMenu) {
        WebContextMenuSheet({
          palette: this.palette, data: this.contextMenuData, layout: this.layout, onDismiss: () => this.dismissContextMenu(),
          onOpenForeground: (u: string) => { this.createTab(u, this.activeIsIncognito, true, true); },
          onOpenBackground: (u: string) => { this.createTab(u, this.activeIsIncognito, false, true); },
          onOpenIncognito: (u: string) => { this.createTab(u, true, true, true); }, onCopyUrl: (u: string) => this.copyText(u),
          onDownloadImage: (u: string) => { this.ensureSecondaryHydrated(); this.withCtrl((c: webview.WebviewController) => { c.startDownload(u); }); }
        })
      }
      if (this.showJsDialog) {
        WebJsDialogOverlay({ palette: this.palette, data: this.jsDialogData, layout: this.layout, onConfirm: (v: string) => this.resolveJsDialog(true, v), onCancel: () => this.resolveJsDialog(false, '') })
      }
      if (this.showTabHistorySheet) {
        TabHistorySheet({
          palette: this.palette, title: this.tabHistoryTitle, entries: this.tabHistoryEntries, isIncognito: this.activeIsIncognito, layout: this.layout,
          onSelectStep: (step: number) => this.withCtrl((c: webview.WebviewController) => { c.backOrForward(step); this.isToolbarVisible = true; }), onDismiss: () => { this.showTabHistorySheet = false; }
        })
      }
      if (this.showTabQuickActions) {
        TabQuickActionSheet({
          palette: this.palette, layout: this.layout,
          onNewTab: () => this.createTab('', false, true), onNewIncognitoTab: () => this.createTab('', true, true),
          onCloseCurrentTab: () => { if (this.activeTabId.length > 0) { this.closeTab(this.activeTabId); } }, onDismiss: () => { this.showTabQuickActions = false; }
        })
      }
      if (this.showPermissionDialog) {
        WebPermissionOverlay({ palette: this.palette, data: this.permissionDialogData, layout: this.layout, onAllow: () => this.resolvePermissionRequest(true), onDeny: () => this.resolvePermissionRequest(false) })
      }
      if (!this.privacyAccepted || this.showPrivacySheet) {
        PrivacyDialog({ palette: this.palette, isFirstLaunch: !this.privacyAccepted, onAgree: () => this.acceptPrivacyPolicy(), onDisagree: () => this.exitOnDisagree(), onDismiss: () => { this.showPrivacySheet = false; } })
      }
    }
    .width('100%').height('100%').backgroundColor(this.palette.pageBg)
    .onAreaChange((_o: Area, n: Area) => {
      const w = Number(n.width); const h = Number(n.height);
      if (!isNaN(w) && !isNaN(h) && w > 0 && h > 0) {
        this.touchAreaW = w; this.touchAreaH = h;
        // Only fall back to root Area before EntryAbility publishes real windowRect;
        // prevents KeyboardAvoidMode.RESIZE shrink from misclassifying formFactor.
        if (this.windowWidthVp <= 0 || this.windowHeightVp <= 0) {
          this.recomputeLayout(w, h);
        }
      }
    })
    .onTouch((e: TouchEvent) => {
      if (this.shouldRunGrip() && e?.type === TouchType.Down && e.touches.length > 0 && this.touchAreaW > 0 && this.touchAreaH > 0) {
        this.gripService.recordTouchPoint(e.touches[0].x / this.touchAreaW, e.touches[0].y / this.touchAreaH);
      }
    })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
