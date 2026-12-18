import { webview } from '@kit.ArkWeb';
import { pasteboard } from '@kit.BasicServicesKit';
import { KeyboardAvoidMode, window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import {
  BookmarkItem, BrowserSettings, BrowserTab, cloneSettings, createDefaultSettings, DEFAULT_SHORTCUTS,
  FabPositionMode, getSearchEngineOption, HistoryItem, OfflinePageItem, PersistedTabSnapshot, QuickShortcut,
  RecentlyClosedTab, ToolbarPosition
} from '../model/BrowserTypes';
import {
  ChromeViewportMetrics, classifyFormFactor, createDefaultLayoutMetrics, createDefaultWindowSafeInsets,
  LayoutMetrics, layoutMetricsEqual, resolveChromeViewportMetrics, resolveLayoutMetrics, WindowSafeInsets
} from '../model/LayoutMetrics';
import {
  applySystemBarStyle, BrowserPalette, fireHaptic, fullPageTransition, getTodayStartMs,
  HAPTIC_LONG_PRESS, HAPTIC_THRESHOLD, HAPTIC_TICK, MOTION_MICRO, MOTION_SHEET, resolvePalette, snackbarTransition
} from '../theme/BrowserTheme';
import { KernelOptimizer } from '../engine/KernelOptimizer';
import { UserAgentManager } from '../engine/UserAgentManager';
import { UrlHelper } from '../engine/UrlHelper';
import { AdBlocker } from '../engine/AdBlocker';
import { ResourceAccelerator } from '../engine/ResourceAccelerator';
import { DEFAULT_READER_FONT_PX, READER_EXIT_SIGNAL, ReaderModeEngine } from '../engine/ReaderModeEngine';
import { GestureController } from '../engine/GestureController';
import { PerformanceMonitor, PerformanceSnapshot } from '../engine/PerformanceMonitor';
import { StorageService } from '../services/StorageService';
import { ShortcutService } from '../services/ShortcutService';
import { ShareService } from '../services/ShareService';
import { BookmarkPortabilityService } from '../services/BookmarkPortabilityService';
import { OfflineArchiveService } from '../services/OfflineArchiveService';
import { TabPreviewCache } from '../services/TabPreviewCache';
import { FaviconService } from '../services/FaviconService';
import { DownloadManager, DownloadRecord } from '../services/DownloadManager';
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
import { PullToRefreshIndicator } from '../components/PullToRefreshIndicator';
import { PrivacyDialog } from '../components/PrivacyDialog';
import {
  TabHistoryEntry, TabHistorySheet, TabQuickActionSheet, WebContextMenuData, WebContextMenuSheet,
  WebJsDialogData, WebJsDialogOverlay, WebPermissionDialogData, WebPermissionOverlay
} from '../components/WebContextMenu';

interface UndoPayload { message: string; restore: () => void; }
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
  @State activeLoadError: string = ''; @State activeGroupTabCount: number = 1; @State sleepingTabCount: number = 0;

  @State @Watch('syncViewport') isToolbarVisible: boolean = true; @State showOmnibox: boolean = false; @State showTabSwitcher: boolean = false;
  @State tabSwitcherIncognito: boolean = false; @State showOverflowMenu: boolean = false; @State @Watch('syncViewport') showFindBar: boolean = false;
  @State showSiteInfo: boolean = false; @State showDownloads: boolean = false; @State showPerformanceSheet: boolean = false;
  @State showAddShortcutSheet: boolean = false;
  @State showPrivacySheet: boolean = false; @State privacyAccepted: boolean = false; @State activePanel: ActivePanelType = ActivePanelType.NONE;
  @State showContextMenu: boolean = false; @State contextMenuData: WebContextMenuData = { linkUrl: '', imageUrl: '', linkText: '' };
  @State showJsDialog: boolean = false; @State jsDialogData: WebJsDialogData = { kind: 'alert', url: '', message: '', defaultValue: '' };
  @State showTabHistorySheet: boolean = false; @State tabHistoryTitle: string = '返回历史'; @State tabHistoryEntries: TabHistoryEntry[] = [];
  @State showTabQuickActions: boolean = false; @State showPermissionDialog: boolean = false;
  @State permissionDialogData: WebPermissionDialogData = { origin: '', resourceDesc: '' }; @State undoBannerText: string = '';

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
  private previewTimerId: number = -1; private hydrateTimerId: number = -1;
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
    if (this.isFullScreenVideo) { this.setFullScreenWindowMode(false); }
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
    if (this.showPerformanceSheet) { this.showPerformanceSheet = false; return true; }
    if (this.activePanel !== ActivePanelType.NONE) { if (this.runBack('panels')) { return true; } this.activePanel = ActivePanelType.NONE; return true; }
    if (this.showDownloads) { if (this.runBack('downloads')) { return true; } this.showDownloads = false; return true; }
    if (this.showTabSwitcher) { if (this.runBack('tabSwitcher')) { return true; } this.showTabSwitcher = false; return true; }
    if (this.showOmnibox) { this.showOmnibox = false; return true; }
    if (this.showOverflowMenu) { this.showOverflowMenu = false; return true; }
    if (this.showSiteInfo) { if (this.runBack('siteInfo')) { return true; } this.showSiteInfo = false; return true; }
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
      this.showPerformanceSheet || this.showAddShortcutSheet || this.showContextMenu || this.showJsDialog || this.showTabHistorySheet ||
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
  }
  private showUndo(message: string, restore: () => void): void {
    this.pendingUndo = { message, restore }; this.undoBannerText = message;
    if (this.undoTimerId !== -1) { clearTimeout(this.undoTimerId); }
    this.undoTimerId = setTimeout(() => { this.undoTimerId = -1; this.undoBannerText = ''; this.pendingUndo = null; }, 4500);
  }
  private triggerUndo(): void {
    const action = this.pendingUndo; this.pendingUndo = null; this.undoBannerText = '';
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
  private setFullScreenWindowMode(enter: boolean): void {
    this.withMainWindow((win: window.Window) => {
      win.setWindowSystemBarEnable(enter ? [] : ['status', 'navigation']).catch(() => {});
      win.setPreferredOrientation(enter ? window.Orientation.AUTO_ROTATION_LANDSCAPE_RESTRICTED : window.Orientation.UNSPECIFIED).catch(() => {});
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
    this.downloads = this.downloadManager.getRecords(); this.activeDownloadCount = this.downloadManager.getActiveCount();
  }
  private loadData(): void {
    if (this.loaded || !this.storageReady) { return; }
    this.loaded = true; this.privacyAccepted = StorageService.isPrivacyAccepted();
    AppStorage.setOrCreate<boolean>('privacyAccepted', this.privacyAccepted);
    FaviconService.init(this.hostContext()?.filesDir || '/data/storage/el2/base/haps/entry/files');
    this.settings = StorageService.loadSettings(); this.shortcuts = ShortcutService.loadShortcuts();
    UserAgentManager.setGlobalPreset(this.settings.userAgentPreset, this.settings.customUserAgent);
    AdBlocker.setEnabled(this.settings.adBlockEnabled); AdBlocker.loadWhitelist(StorageService.loadAdBlockWhitelist());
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
    if (this.lastSystemBarDark === next.isDark) { return; }
    this.lastSystemBarDark = next.isDark;
    this.withMainWindow((win: window.Window) => { applySystemBarStyle(win, next.isDark, next.textPrimary); });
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
    } else {
      this.activeIsNewTab = active.isNewTab; this.activeUrl = active.url; this.activeTitle = active.title; this.activeIsIncognito = active.isIncognito;
      this.activeIsLoading = active.isLoading; this.activeProgress = active.progress; this.activeCanGoBack = active.canGoBack; this.activeCanGoForward = active.canGoForward;
      this.activeIsDesktopMode = active.isDesktopMode; this.activeIsReaderMode = active.isReaderMode; this.activeIsMuted = active.isMuted;
      this.activeBlockedCount = active.blockedCount; this.activeLoadError = active.loadError;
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
    }, 250);
  }
  private toast(msg: string): void { try { this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1600 }); } catch (_e) {} }
  private effectiveHand(): GripHand {
    return this.settings.fabPositionMode === FabPositionMode.LEFT ? 'left' : (this.settings.fabPositionMode === FabPositionMode.RIGHT ? 'right' : this.detectedHand);
  }

  private createTab(url: string, incognito: boolean, activate: boolean): void {
    const tab = this.makeTab(url, incognito, this.settings.desktopModeDefault);
    this.tabs = [...this.tabs, tab];
    if (url.length > 0) { KernelOptimizer.preconnectUrl(url); }
    if (activate) { this.activateTab(tab.id); } else { this.applyMemory(); this.syncState(); this.persistSession(); }
  }
  private activateTab(id: string): void {
    const target = this.tabs.find((t: BrowserTab) => t.id === id); if (!target) { return; }
    if (this.activeTabId.length > 0 && this.activeTabId !== id) { this.captureTabPreview(this.activeTab(), false); }
    TabPreviewCache.touch(id); KernelOptimizer.wakeTab(target);
    this.activeTabId = id; this.tabSwitcherIncognito = target.isIncognito; this.isToolbarVisible = true;
    this.showScrollTopFab = false; this.isPullRefreshing = false; this.pullDistanceVp = 0; this.lastScrollY = target.lastScrollY;
    this.isPageScrolled = target.lastScrollY > 16; this.scrollFreezeUntil = 0;
    this.scrollAccum = 0; this.showTabSwitcher = false; this.showFindBar = false; this.showSiteInfo = false;
    this.applyMemory(); KernelOptimizer.syncTabActivity(this.tabs, id); this.syncState(); this.persistSession();
  }
  private swipeTab(delta: number): void {
    const nextId = GestureController.findAdjacentTabId(this.tabs, this.activeTabId, delta); if (nextId.length === 0) { return; }
    this.activateTab(nextId);
    const a = this.activeTab(); if (a !== null) { this.toast(`切换到：${a.isNewTab ? '新标签页' : UrlHelper.displayTitle(a.title, a.url)}`); }
  }
  private disposeTab(t: BrowserTab): void {
    if (t.isControllerAttached) { try { t.controller.onInactive(); t.controller.stopAllMedia(); } catch (_e) {} }
    t.isWebActive = null; TabPreviewCache.removeTab(t.id); AdBlocker.removeTab(t.id); PerformanceMonitor.clearTabTiming(t.id);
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
      this.disposeTab(closed);
    }
    this.tabs = this.tabs.filter((t: BrowserTab) => t.id !== id);
    if (closed?.isIncognito && !this.tabs.some((t: BrowserTab) => t.isIncognito)) { KernelOptimizer.clearIncognitoSession(); }
    if (this.tabs.length === 0) { this.createTab('', false, true); return; }
    if (this.activeTabId === id) { this.activateTab(this.tabs[this.tabs.length - 1].id); } else { this.syncState(); this.persistSession(); }
  }
  private closeGroup(incognito: boolean): void {
    const keep: BrowserTab[] = [];
    for (let i = 0; i < this.tabs.length; i++) {
      if (this.tabs[i].isIncognito === incognito) { if (!incognito) { this.pushRecentlyClosed(this.tabs[i]); } this.disposeTab(this.tabs[i]); }
      else { keep.push(this.tabs[i]); }
    }
    if (incognito) { KernelOptimizer.clearIncognitoSession(); }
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
  private toggleWhitelist(): void {
    const a = this.activeTab(); if (a === null || a.isNewTab || a.url.length === 0) { return; }
    const wl = AdBlocker.toggleWhitelist(a.url); StorageService.saveAdBlockWhitelist(AdBlocker.getWhitelistArray()); this.syncState();
    if (a.isControllerAttached) { try { a.controller.refresh(); } catch (_e) {} }
    this.toast(wl ? '已将此站点加入防护白名单' : '已恢复此站点的网页净化与追踪防护');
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
    this.settings = next;
    UserAgentManager.setGlobalPreset(next.userAgentPreset, next.customUserAgent);
    AdBlocker.setEnabled(next.adBlockEnabled); StorageService.saveSettings(next); this.syncGripRunning();
    if (!next.autoHideToolbar) { this.isToolbarVisible = true; }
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
              .imageAccess(!this.settings.noImageMode).onlineImageAccess(!this.settings.noImageMode)
              .zoomAccess(true).overviewModeAccess(true).mixedMode(MixedMode.None).textZoomRatio(this.settings.textZoom)
              .cacheMode(CacheMode.Default).mediaPlayGestureAccess(true)
              .darkMode(this.palette.isDark ? WebDarkMode.On : WebDarkMode.Off).forceDarkAccess(this.palette.isDark && this.settings.forceWebDark)
              .onControllerAttached(() => {
                this.ensureSecondaryHydrated(); tab.isControllerAttached = true; tab.isWebActive = null;
                KernelOptimizer.configureTabController(tab.controller, tab.isDesktopMode);
                if (tab.isMuted) { try { tab.controller.setAudioMuted(true); } catch (_e) {} }
                this.downloadManager.attachToController(tab.controller, this.appSubDir('downloads'), (recs: DownloadRecord[]) => {
                  const prev = this.downloads.length; this.downloads = recs; this.activeDownloadCount = this.downloadManager.getActiveCount();
                  if (recs.length > prev && recs.length > 0) { this.toast(`开始下载：${recs[0].fileName}`); }
                });
                KernelOptimizer.syncTabActivity(this.tabs, this.activeTabId);
              })
              .onRenderExited(() => {
                tab.isControllerAttached = false; tab.isWebActive = null; tab.isLoading = false;
                if (tab.id === this.activeTabId && tab.url.length > 0) {
                  tab.controller = new webview.WebviewController();
                  this.mountedWebTabs = this.mountedWebTabs.filter((x: BrowserTab) => x.id !== tab.id);
                  setTimeout(() => { this.syncState(); }, 60);
                }
              })
              .onLoadIntercept((e) => {
                const u = e?.data ? e.data.getRequestUrl() : '';
                if (this.settings.blockAppSchemes && u && !ResourceAccelerator.isSafeNavigationScheme(u)) { this.toast('已拦截外部应用唤起'); return true; }
                return false;
              })
              .onInterceptRequest((e) => {
                if (!e?.request) { return null; }
                const res = ResourceAccelerator.handleInterceptRequest(e.request, tab.id, tab.url);
                if (res !== null) { tab.blockedCount = AdBlocker.getTabBlockedCount(tab.id); this.scheduleBlockedSync(); }
                return res;
              })
              .onConsole((e) => {
                if (!tab.isReaderMode) { return false; }
                if ((e?.message ? e.message.getMessage() : '') === READER_EXIT_SIGNAL) { tab.isReaderMode = false; this.syncState(); return true; }
                return false;
              })
              .onPageBegin((e) => {
                if (e?.url) { tab.url = e.url; }
                tab.isLoading = true; tab.isReaderMode = false; tab.progress = 15; tab.loadError = ''; tab.blockedCount = 0;
                if (tab.id === this.activeTabId) { this.isPageScrolled = false; this.lastScrollY = 0; this.scrollAccum = 0; }
                AdBlocker.resetTabCount(tab.id); PerformanceMonitor.recordPageStart(tab.id); this.syncState();
              })
              .onProgressChange((e) => {
                if (!e) { return; }
                tab.progress = e.newProgress;
                if (e.newProgress >= 100) { tab.isLoading = false; if (tab.id === this.activeTabId) { this.isPullRefreshing = false; } }
                if (tab.id === this.activeTabId) { this.activeProgress = tab.progress; this.activeIsLoading = tab.isLoading; }
              })
              .onTitleReceive((e) => { if (e?.title) { tab.title = e.title; if (tab.id === this.activeTabId) { this.activeTitle = tab.title; } } })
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
                  const u = tab.controller.getUrl(); if (u) { tab.url = u; }
                  this.syncState();
                } catch (_e) {}
              })
              .onScroll((e) => { if (e) { this.onWebScroll(tab, e.yOffset); } })
              .onOverScroll((e) => {
                if (e && tab.id === this.activeTabId && !this.isToolbarVisible && !this.hasBlockingOverlay() && Math.abs(e.yOffset) > 0) {
                  this.isToolbarVisible = true; this.scrollAccum = 0; this.scrollFreezeUntil = Date.now() + MOTION_SHEET;
                }
              })
              .onWindowNew((e) => { if (e?.targetUrl) { this.createTab(e.targetUrl, tab.isIncognito, true); } if (e?.handler) { e.handler.setWebController(null); } })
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
          viewport: this.viewport, currentUrl: this.activeUrl, isNewTab: this.activeIsNewTab,
          isLoading: this.activeIsLoading, progress: this.activeProgress, canGoBack: this.activeCanGoBack, canGoForward: this.activeCanGoForward,
          tabCount: this.activeGroupTabCount, isIncognito: this.activeIsIncognito, isDesktopMode: this.activeIsDesktopMode, isReaderMode: this.activeIsReaderMode,
          isMuted: this.activeIsMuted, blockedCount: this.activeBlockedCount, activeDownloadCount: this.activeDownloadCount,
          effectiveHand: this.effectiveHand(), smartAdaptiveLayout: this.settings.smartAdaptiveLayout, layout: this.layout,
          onBack: () => this.withCtrl((c: webview.WebviewController) => { if (c.accessBackward()) { c.backward(); this.isToolbarVisible = true; } }),
          onForward: () => this.withCtrl((c: webview.WebviewController) => { if (c.accessForward()) { c.forward(); this.isToolbarVisible = true; } }),
          onBackLongPress: () => this.openTabHistory(false), onForwardLongPress: () => this.openTabHistory(true),
          onReloadOrStop: () => this.reloadOrStop(), onOmniboxTap: () => this.openOmnibox(), onSiteInfoTap: () => { this.showSiteInfo = true; },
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
          blockedCount: this.activeBlockedCount, isSiteWhitelisted: AdBlocker.isWhitelisted(this.activeUrl), isReaderModeActive: this.activeIsReaderMode,
          isDesktopMode: this.activeIsDesktopMode, isMuted: this.activeIsMuted, isIncognito: this.activeIsIncognito, textZoom: this.settings.textZoom, layout: this.layout,
          onDismiss: () => { this.showSiteInfo = false; }, onToggleSiteWhitelist: () => this.toggleWhitelist(),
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
          anchorLeft: this.settings.smartAdaptiveLayout && this.effectiveHand() === 'left', layout: this.layout,
          onDismiss: () => { this.showOverflowMenu = false; }, onNewTab: () => this.createTab('', false, true), onNewIncognitoTab: () => this.createTab('', true, true),
          onToggleBookmark: () => this.toggleBookmark(), onToggleToolbarPosition: () => this.toggleToolbarPos(),
          onToggleDesktopMode: () => this.toggleDesktop(), onToggleReaderMode: () => this.toggleReader(),
          onAddToSpeedDial: () => { if (!this.activeIsNewTab && this.activeUrl.length > 0) { this.shortcuts = ShortcutService.addShortcut(this.shortcuts, UrlHelper.displayTitle(this.activeTitle, this.activeUrl), this.activeUrl); this.toast('已添加到主页快捷方式'); } },
          onReload: () => this.reloadOrStop(), onOpenBookmarks: () => this.openPanel(ActivePanelType.BOOKMARKS), onOpenHistory: () => this.openPanel(ActivePanelType.HISTORY),
          onOpenDownloads: () => this.openDownloads(), onOpenOfflinePages: () => this.openPanel(ActivePanelType.OFFLINE), onSaveOfflinePage: () => this.saveCurrentPageOffline(),
          onOpenFindInPage: () => { this.showFindBar = true; }, onCopyUrl: () => this.copyText(this.activeUrl),
          onSharePage: () => this.sharePage(this.activeTitle, this.activeUrl), onOpenPerformanceCenter: () => this.openPerformanceCenter(), onOpenSettings: () => this.openPanel(ActivePanelType.SETTINGS)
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
          onOpenPrivacyPolicy: () => { this.showPrivacySheet = true; }, onUpdateSettings: (next: BrowserSettings) => this.updateSettings(next),
          onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('panels', h)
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

      // 13. Unified Undo Snackbar
      if (this.undoBannerText.length > 0) {
        PassThroughLayer({ alignContent: Alignment.Bottom }) {
          Row({ space: 10 }) {
            Text(this.undoBannerText).fontSize(13).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            Button('撤销').height(32).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.accent).backgroundColor(this.palette.accentSoftBg).borderRadius(16).padding({ left: 14, right: 14 }).onClick(() => this.triggerUndo())
          }.width('92%').constraintSize({ maxWidth: Math.min(this.layout.sheetMaxWidth, 440) }).height(48).padding({ left: 16, right: 10 })
            .borderRadius(24).backgroundColor(this.palette.surfaceElevated).border({ width: 0.6, color: this.palette.divider }).shadow({ radius: 24, color: this.palette.shadowColor, offsetX: 0, offsetY: 6 })
            .margin({
              left: this.windowSafeInsets.safeLeft,
              right: this.windowSafeInsets.safeRight,
              bottom: this.showTabSwitcher ? 68 : ((this.activePanel !== ActivePanelType.NONE || this.showDownloads) ? 16 : this.viewport.snackbarBottomMargin)
            })
            .onClick(() => {})
            .transition(snackbarTransition())
        }
      }

      // 14-18. Modals & Sheets
      if (this.showContextMenu) {
        WebContextMenuSheet({
          palette: this.palette, data: this.contextMenuData, layout: this.layout, onDismiss: () => this.dismissContextMenu(),
          onOpenForeground: (u: string) => this.createTab(u, this.activeIsIncognito, true),
          onOpenBackground: (u: string) => { this.createTab(u, this.activeIsIncognito, false); this.toast('已在后台新标签页打开'); },
          onOpenIncognito: (u: string) => this.createTab(u, true, true), onCopyUrl: (u: string) => this.copyText(u),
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
