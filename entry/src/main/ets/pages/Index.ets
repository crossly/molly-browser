import { webview } from '@kit.ArkWeb';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { vibrator } from '@kit.SensorServiceKit';
import { window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import {
  BookmarkItem, BrowserSettings, BrowserTab, cloneSettings, createDefaultSettings, DEFAULT_SHORTCUTS,
  FabPositionMode, getSearchEngineOption, HistoryItem, OfflinePageItem, PersistedTabSnapshot, QuickShortcut,
  RecentlyClosedTab, ToolbarPosition
} from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, LayoutMetrics, resolveLayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, resolvePalette } from '../theme/BrowserTheme';
import { KernelOptimizer } from '../engine/KernelOptimizer';
import { UserAgentManager } from '../engine/UserAgentManager';
import { UrlHelper } from '../engine/UrlHelper';
import { AdBlocker } from '../engine/AdBlocker';
import { ResourceAccelerator } from '../engine/ResourceAccelerator';
import { DEFAULT_READER_FONT_PX, ReaderModeEngine } from '../engine/ReaderModeEngine';
import { GestureController } from '../engine/GestureController';
import { PerformanceMonitor, PerformanceSnapshot } from '../engine/PerformanceMonitor';
import { StorageService } from '../services/StorageService';
import { ShortcutService } from '../services/ShortcutService';
import { ShareService } from '../services/ShareService';
import { OfflineArchiveService } from '../services/OfflineArchiveService';
import { TabPreviewCache } from '../services/TabPreviewCache';
import { DownloadManager, DownloadRecord } from '../services/DownloadManager';
import { GripAwarenessService, GripDetectionSource, GripHand, GripState, ScreenFormFactor } from '../services/GripAwarenessService';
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
import { PullToRefreshIndicator } from '../components/PullToRefreshIndicator';
import { PrivacyDialog } from '../components/PrivacyDialog';
import {
  TabHistoryEntry, TabHistorySheet, TabQuickActionSheet, WebContextMenuData, WebContextMenuSheet,
  WebJsDialogData, WebJsDialogOverlay, WebPermissionDialogData, WebPermissionOverlay
} from '../components/WebContextMenu';

interface ClosedTabUndo {
  url: string;
  title: string;
  isDesktopMode: boolean;
  index: number;
}

const DEEP_PULL_THRESHOLD_VP = 108;

@Entry
@Component
struct Index {
  @StorageProp('systemDarkMode') @Watch('onThemeChange') systemDarkMode: boolean = false;
  @StorageProp('appInForeground') @Watch('onForegroundChange') appInForeground: boolean = true;
  @StorageProp('topAvoidHeight') topAvoidHeight: number = 36;
  @StorageProp('bottomAvoidHeight') bottomAvoidHeight: number = 16;
  @StorageProp('storageReady') @Watch('onStorageReady') storageReady: boolean = false;
  @StorageLink('incomingUrl') @Watch('onIncomingUrl') incomingUrl: string = '';

  @State settings: BrowserSettings = createDefaultSettings();
  @State palette: BrowserPalette = resolvePalette(createDefaultSettings().themeMode, false, false);
  @State tabs: BrowserTab[] = [];
  @State mountedWebTabs: BrowserTab[] = [];
  @State activeTabId: string = '';
  @State uiRevision: number = 0;

  @State activeIsNewTab: boolean = true;
  @State activeUrl: string = '';
  @State activeTitle: string = '新标签页';
  @State activeIsIncognito: boolean = false;
  @State activeIsLoading: boolean = false;
  @State activeProgress: number = 0;
  @State activeCanGoBack: boolean = false;
  @State activeCanGoForward: boolean = false;
  @State activeIsDesktopMode: boolean = false;
  @State activeIsReaderMode: boolean = false;
  @State activeIsMuted: boolean = false;
  @State activeBlockedCount: number = 0;
  @State activeLoadError: string = '';
  @State activeGroupTabCount: number = 1;
  @State sleepingTabCount: number = 0;

  @State isToolbarVisible: boolean = true;
  @State showOmnibox: boolean = false;
  @State showTabSwitcher: boolean = false;
  @State tabSwitcherIncognito: boolean = false;
  @State showOverflowMenu: boolean = false;
  @State showFindBar: boolean = false;
  @State showSiteInfo: boolean = false;
  @State showDownloads: boolean = false;
  @State showPerformanceSheet: boolean = false;
  @State showPrivacySheet: boolean = false;
  @State privacyAccepted: boolean = false;
  @State activePanel: ActivePanelType = ActivePanelType.NONE;
  @State showContextMenu: boolean = false;
  @State contextMenuData: WebContextMenuData = { linkUrl: '', imageUrl: '', linkText: '' };
  @State showJsDialog: boolean = false;
  @State jsDialogData: WebJsDialogData = { kind: 'alert', url: '', message: '', defaultValue: '' };
  @State showTabHistorySheet: boolean = false;
  @State tabHistoryTitle: string = '返回历史';
  @State tabHistoryEntries: TabHistoryEntry[] = [];
  @State showTabQuickActions: boolean = false;
  @State showPermissionDialog: boolean = false;
  @State permissionDialogData: WebPermissionDialogData = { origin: '', resourceDesc: '' };
  @State undoTabTitle: string = '';

  @State findActiveOrdinal: number = 0;
  @State findTotalMatches: number = 0;
  @State bookmarks: BookmarkItem[] = [];
  @State history: HistoryItem[] = [];
  @State offlinePages: OfflinePageItem[] = [];
  @State recentlyClosedTabs: RecentlyClosedTab[] = [];
  @State shortcuts: QuickShortcut[] = DEFAULT_SHORTCUTS;
  @State downloads: DownloadRecord[] = [];
  @State activeDownloadCount: number = 0;
  @State usingSystemDownloadDir: boolean = false;
  @State downloadDirLabel: string = '系统「下载」目录';
  @State totalBlockedRequests: number = 0;
  @State isFullScreenVideo: boolean = false;

  @State detectedHand: GripHand = 'right';
  @State gripSource: GripDetectionSource = 'default';
  @State screenFormFactor: ScreenFormFactor = 'wide_phone';
  @State isFoldExpanded: boolean = false;
  @State layout: LayoutMetrics = createDefaultLayoutMetrics();
  @State pullDistanceVp: number = 0;
  @State isPullRefreshing: boolean = false;
  @State showScrollTopFab: boolean = false;

  private fullScreenHandler: FullScreenExitHandler | null = null;
  private contextMenuResult: WebContextMenuResult | null = null;
  private jsDialogResult: JsResult | null = null;
  private pendingPermReq: PermissionRequest | null = null;
  private lastClosedTab: ClosedTabUndo | null = null;
  private undoTimerId: number = -1;
  private downloadManager: DownloadManager = new DownloadManager();
  private gripService: GripAwarenessService = new GripAwarenessService();
  private pullEligible: boolean = false;
  private pullHapticFired: boolean = false;
  private pullTimerId: number = -1;
  private blockedTimerId: number = -1;
  private previewTimerId: number = -1;
  private capturingTabIds: Set<string> = new Set<string>();
  private vpW: number = 400;
  private vpH: number = 700;
  private lastScrollY: number = 0;
  private scrollAccum: number = 0;
  private tabSeq: number = 1;
  private loaded: boolean = false;

  aboutToAppear(): void {
    this.loadData();
    if (this.tabs.length === 0) { this.createTab('', false, true); }
    this.consumeIncoming();
    if (this.privacyAccepted) { this.startGrip(); }
    this.refreshPalette();
  }

  aboutToDisappear(): void {
    if (this.isFullScreenVideo) { this.setFullScreenWindowMode(false); }
    this.gripService.stop();
    this.clearTimers();
    this.dismissContextMenu();
    this.resolveJsDialog(false, '');
    this.resolvePermissionRequest(false);
    this.persistSession();
    TabPreviewCache.clearAll();
    StorageService.flushNow();
  }

  onStorageReady(): void { this.loadData(); }
  onThemeChange(): void { this.refreshPalette(); }
  onIncomingUrl(): void { this.consumeIncoming(); }

  onForegroundChange(): void {
    if (this.appInForeground && this.privacyAccepted) { this.startGrip(); }
    else { this.gripService.stop(); this.persistSession(); StorageService.flushNow(); }
  }

  onBackPress(): boolean {
    if (!this.privacyAccepted) { return true; }
    if (this.showJsDialog) { this.resolveJsDialog(false, ''); return true; }
    if (this.showPermissionDialog) { this.resolvePermissionRequest(false); return true; }
    if (this.showContextMenu) { this.dismissContextMenu(); return true; }
    if (this.showTabHistorySheet) { this.showTabHistorySheet = false; return true; }
    if (this.showTabQuickActions) { this.showTabQuickActions = false; return true; }
    if (this.showPrivacySheet) { this.showPrivacySheet = false; return true; }
    if (this.isFullScreenVideo && this.fullScreenHandler !== null) { this.fullScreenHandler.exitFullScreen(); return true; }
    if (this.showSiteInfo) { this.showSiteInfo = false; return true; }
    if (this.showPerformanceSheet) { this.showPerformanceSheet = false; return true; }
    if (this.showOverflowMenu) { this.showOverflowMenu = false; return true; }
    if (this.showOmnibox) { this.showOmnibox = false; return true; }
    if (this.showFindBar) { this.closeFind(); return true; }
    if (this.showDownloads) { this.showDownloads = false; return true; }
    if (this.activePanel !== ActivePanelType.NONE) { this.activePanel = ActivePanelType.NONE; return true; }
    if (this.showTabSwitcher) { this.showTabSwitcher = false; return true; }
    const active = this.activeTab();
    if (active !== null && !active.isNewTab && active.isReaderMode && active.isControllerAttached) {
      this.toggleReader(); return true;
    }
    if (active !== null && !active.isNewTab && active.canGoBack && active.isControllerAttached) {
      this.withCtrl((c: webview.WebviewController) => { c.backward(); this.isToolbarVisible = true; });
      return true;
    }
    return false;
  }

  private clearTimers(): void {
    if (this.pullTimerId !== -1) { clearTimeout(this.pullTimerId); this.pullTimerId = -1; }
    if (this.blockedTimerId !== -1) { clearTimeout(this.blockedTimerId); this.blockedTimerId = -1; }
    if (this.undoTimerId !== -1) { clearTimeout(this.undoTimerId); this.undoTimerId = -1; }
    if (this.previewTimerId !== -1) { clearTimeout(this.previewTimerId); this.previewTimerId = -1; }
  }

  private commitPreview(tabId: string, pm: image.PixelMap): void {
    const liveTab = this.tabs.find((x: BrowserTab) => x.id === tabId);
    if (!liveTab || liveTab.isNewTab || liveTab.isIncognito) {
      try { pm.release().catch(() => {}); } catch (_e) {}
      return;
    }
    TabPreviewCache.setPreview(tabId, pm, this.activeTabId);
    this.uiRevision++;
    hilog.info(0x0001, 'MollyPreview', 'Preview committed for %{public}s (rev=%{public}d)', tabId, TabPreviewCache.getRevision(tabId));
  }

  private captureFallbackComponentSnapshot(tabId: string): void {
    if (tabId !== this.activeTabId) {
      this.capturingTabIds.delete(tabId);
      return;
    }
    try {
      this.getUIContext().getComponentSnapshot().get(`molly_web_${tabId}`, { scale: 0.35, waitUntilRenderFinished: false })
        .then((pm: image.PixelMap) => {
          this.capturingTabIds.delete(tabId);
          this.commitPreview(tabId, pm);
        })
        .catch(() => {
          this.capturingTabIds.delete(tabId);
        });
    } catch (_e) {
      this.capturingTabIds.delete(tabId);
    }
  }

  private captureTabPreview(target: BrowserTab | null, allowBackground: boolean = false): void {
    if (target === null || target.isNewTab || target.isIncognito || target.isSleeping || !target.isControllerAttached) { return; }
    if (!allowBackground && target.id !== this.activeTabId) { return; }
    const tabId = target.id;
    if (this.capturingTabIds.has(tabId)) { return; }
    this.capturingTabIds.add(tabId);

    const wVp = Math.max(320, Math.round(this.vpW));
    const hVp = Math.max(320, Math.round(this.vpW * 1.15));
    try {
      target.controller.webPageSnapshot(
        { id: `snap_${tabId}_${Date.now()}`, size: { width: wVp, height: hVp } },
        (err, res) => {
          if (!err && res && res.status && res.imagePixelMap) {
            const pm = res.imagePixelMap;
            pm.scale(0.45, 0.45)
              .then(() => {
                this.capturingTabIds.delete(tabId);
                this.commitPreview(tabId, pm);
              })
              .catch(() => {
                this.capturingTabIds.delete(tabId);
                this.commitPreview(tabId, pm);
              });
          } else {
            hilog.warn(0x0001, 'MollyPreview', 'webPageSnapshot fallback for %{public}s: %{public}s', tabId, err ? String(err.code) : 'status=false');
            this.captureFallbackComponentSnapshot(tabId);
          }
        }
      );
    } catch (_e) {
      this.captureFallbackComponentSnapshot(tabId);
    }
  }

  private scheduleActivePreviewCapture(delayMs: number): void {
    if (this.previewTimerId !== -1) { clearTimeout(this.previewTimerId); }
    this.previewTimerId = setTimeout(() => {
      this.previewTimerId = -1;
      this.captureTabPreview(this.activeTab(), false);
    }, delayMs);
  }

  private openTabSwitcher(): void {
    this.captureTabPreview(this.activeTab(), false);
    for (let i = 0; i < this.mountedWebTabs.length; i++) {
      const t = this.mountedWebTabs[i];
      if (t.id !== this.activeTabId && !t.isIncognito && !TabPreviewCache.hasPreview(t.id)) {
        this.captureTabPreview(t, true);
      }
    }
    this.tabSwitcherIncognito = this.activeIsIncognito;
    this.showTabSwitcher = true;
  }

  private openPermissionRequest(req: PermissionRequest | undefined): void {
    if (!req) { return; }
    if (this.pendingPermReq !== null) {
      try { this.pendingPermReq.deny(); } catch (_e) {}
      this.pendingPermReq = null;
    }
    this.pendingPermReq = req;
    const origin = req.getOrigin ? (req.getOrigin() || this.activeUrl) : this.activeUrl;
    const res = req.getAccessibleResource ? req.getAccessibleResource() : [];
    this.permissionDialogData = { origin: origin, resourceDesc: OfflineArchiveService.describeWebResources(res) };
    this.showPermissionDialog = true;
  }

  private resolvePermissionRequest(allow: boolean): void {
    const req = this.pendingPermReq;
    this.pendingPermReq = null;
    this.showPermissionDialog = false;
    if (req === null) { return; }
    try {
      if (allow) { req.grant(req.getAccessibleResource()); } else { req.deny(); }
    } catch (_e) {}
  }

  private offlineDir(): string {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      if (ctx?.filesDir) { return `${ctx.filesDir}/offline`; }
    } catch (_e) {}
    return '/data/storage/el2/base/haps/entry/files/offline';
  }

  private saveCurrentPageOffline(): void {
    const a = this.activeTab();
    if (a === null || a.isNewTab || !a.isControllerAttached || !a.url.startsWith('http')) {
      this.toast('当前页面暂不支持离线归档');
      return;
    }
    this.toast('正在保存离线网页...');
    OfflineArchiveService.savePage(a.controller, this.offlineDir(), a.title, a.url).then((item: OfflinePageItem | null) => {
      if (item === null) { this.toast('离线网页保存失败'); return; }
      this.offlinePages = [item, ...this.offlinePages.filter((x: OfflinePageItem) => x.url !== item.url)].slice(0, 60);
      StorageService.saveOfflinePages(this.offlinePages);
      this.toast('已保存到离线网页，无网也能随时阅读');
    });
  }

  private translateCurrentPage(): void {
    if (this.activeIsNewTab || !this.activeUrl.startsWith('http')) { return; }
    const wasTranslated = OfflineArchiveService.isTranslatedUrl(this.activeUrl);
    const nextUrl = OfflineArchiveService.buildTranslateToggleUrl(this.activeUrl);
    if (nextUrl.length > 0) {
      this.navigate(nextUrl);
      this.toast(wasTranslated ? '正在返回原网页...' : '正在整页翻译为简体中文...');
    }
  }

  private pushRecentlyClosed(t: BrowserTab): void {
    if (t.isIncognito || t.isNewTab || !t.url.startsWith('http')) { return; }
    const entry: RecentlyClosedTab = {
      id: `rc_${Date.now()}_${Math.floor(Math.random() * 999)}`,
      title: t.title || UrlHelper.formatDisplayHost(t.url),
      url: t.url,
      isDesktopMode: t.isDesktopMode,
      closedAt: Date.now()
    };
    this.recentlyClosedTabs = [entry, ...this.recentlyClosedTabs.filter((x: RecentlyClosedTab) => x.url !== entry.url)].slice(0, 12);
  }

  private restoreRecentlyClosed(item: RecentlyClosedTab): void {
    this.recentlyClosedTabs = this.recentlyClosedTabs.filter((x: RecentlyClosedTab) => x.id !== item.id);
    const id = `tab_${Date.now()}_${this.tabSeq++}`;
    const restored = new BrowserTab(id, item.url, false, item.isDesktopMode);
    restored.title = item.title;
    this.tabs = [...this.tabs, restored];
    this.activateTab(id);
  }

  private dismissContextMenu(): void {
    if (this.contextMenuResult !== null) {
      try { this.contextMenuResult.closeContextMenu(); } catch (_e) {}
      this.contextMenuResult = null;
    }
    this.showContextMenu = false;
  }

  private openJsDialog(kind: 'alert' | 'confirm' | 'prompt', url: string, msg: string, defVal: string, res: JsResult | undefined): void {
    if (this.jsDialogResult !== null) {
      try { this.jsDialogResult.handleCancel(); } catch (_e) {}
      this.jsDialogResult = null;
    }
    this.jsDialogResult = res ? res : null;
    this.jsDialogData = { kind: kind, url: url, message: msg, defaultValue: defVal };
    this.showJsDialog = true;
  }

  private resolveJsDialog(confirmed: boolean, promptVal: string): void {
    const res = this.jsDialogResult;
    const kind = this.jsDialogData.kind;
    this.jsDialogResult = null;
    this.showJsDialog = false;
    if (res === null) { return; }
    try {
      if (kind === 'prompt') {
        if (confirmed) { res.handlePromptConfirm(promptVal); } else { res.handleCancel(); }
      } else if (confirmed || kind === 'alert') {
        res.handleConfirm();
      } else {
        res.handleCancel();
      }
    } catch (_e) {}
  }

  private setFullScreenWindowMode(enter: boolean): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      if (!ctx) { return; }
      window.getLastWindow(ctx).then((win: window.Window) => {
        if (enter) {
          win.setWindowSystemBarEnable([]).catch(() => {});
          win.setPreferredOrientation(window.Orientation.AUTO_ROTATION_LANDSCAPE_RESTRICTED).catch(() => {});
        } else {
          win.setWindowSystemBarEnable(['status', 'navigation']).catch(() => {});
          win.setPreferredOrientation(window.Orientation.UNSPECIFIED).catch(() => {});
        }
      }).catch(() => {});
    } catch (_e) {}
  }

  private openFileSelector(param: FileSelectorParam | undefined, result: FileSelectorResult | undefined): boolean {
    if (!result) { return false; }
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      const docPicker = ctx ? new picker.DocumentViewPicker(ctx) : new picker.DocumentViewPicker();
      const opts = new picker.DocumentSelectOptions();
      if (param && param.getMode() === FileSelectorMode.FileOpenMultipleMode) {
        opts.maxSelectNumber = 9;
      } else {
        opts.maxSelectNumber = 1;
      }
      docPicker.select(opts).then((uris: Array<string>) => {
        try { result.handleFileList(Array.isArray(uris) ? uris : []); } catch (_e) {}
      }).catch(() => {
        try { result.handleFileList([]); } catch (_e) {}
      });
      return true;
    } catch (_e) {
      try { result.handleFileList([]); } catch (_err) {}
      return false;
    }
  }

  private openTabHistory(forward: boolean): void {
    this.withCtrl((c: webview.WebviewController) => {
      const list = c.getBackForwardEntries();
      const cur = list.currentIndex;
      const items: TabHistoryEntry[] = [];
      if (forward) {
        for (let i = cur + 1; i < list.size && items.length < 15; i++) {
          const h = list.getItemAtIndex(i);
          items.push({ title: h.title || '', url: h.historyUrl || h.historyRawUrl || '', step: i - cur });
        }
      } else {
        for (let i = cur - 1; i >= 0 && items.length < 15; i--) {
          const h = list.getItemAtIndex(i);
          items.push({ title: h.title || '', url: h.historyUrl || h.historyRawUrl || '', step: i - cur });
        }
      }
      if (items.length === 0) { return; }
      this.tabHistoryTitle = forward ? '前进历史' : '返回历史';
      this.tabHistoryEntries = items;
      this.showTabHistorySheet = true;
    });
  }

  private persistSession(): void {
    if (!this.loaded || !this.privacyAccepted) { return; }
    const snaps: PersistedTabSnapshot[] = [];
    let activeIdx = 0;
    for (let i = 0; i < this.tabs.length; i++) {
      const t = this.tabs[i];
      if (t.isIncognito) { continue; }
      if (t.id === this.activeTabId) { activeIdx = snaps.length; }
      snaps.push({ url: t.isNewTab ? '' : t.url, title: t.title, isDesktopMode: t.isDesktopMode });
    }
    if (snaps.length === 0) { snaps.push({ url: '', title: '新标签页', isDesktopMode: false }); }
    StorageService.saveSession({ activeIndex: Math.min(activeIdx, snaps.length - 1), tabs: snaps });
  }

  private restoreSession(): void {
    if (!this.privacyAccepted) { return; }
    const session = StorageService.loadSession();
    if (session === null || session.tabs.length === 0) { return; }
    const restored: BrowserTab[] = [];
    for (let i = 0; i < session.tabs.length; i++) {
      const s = session.tabs[i];
      const id = `tab_${Date.now()}_${this.tabSeq++}`;
      const tab = new BrowserTab(id, s.url, false, s.isDesktopMode);
      if (s.title && s.title.length > 0) { tab.title = s.title; }
      if (!tab.isNewTab && i !== session.activeIndex) { tab.isSleeping = true; }
      restored.push(tab);
    }
    if (restored.length > 0) {
      this.tabs = restored;
      this.activeTabId = restored[Math.min(session.activeIndex, restored.length - 1)].id;
      this.syncState();
    }
  }

  private undoCloseTab(): void {
    const snap = this.lastClosedTab;
    this.lastClosedTab = null;
    this.undoTabTitle = '';
    if (this.undoTimerId !== -1) { clearTimeout(this.undoTimerId); this.undoTimerId = -1; }
    if (snap === null) { return; }
    const id = `tab_${Date.now()}_${this.tabSeq++}`;
    const restored = new BrowserTab(id, snap.url, false, snap.isDesktopMode);
    restored.title = snap.title;
    const idx = Math.max(0, Math.min(this.tabs.length, snap.index));
    const next: BrowserTab[] = [...this.tabs.slice(0, idx), restored, ...this.tabs.slice(idx)];
    this.tabs = next;
    this.activateTab(id);
  }

  private startGrip(): void {
    this.gripService.start((s: GripState) => {
      this.detectedHand = s.hand;
      this.gripSource = s.source;
      this.screenFormFactor = s.formFactor;
      this.isFoldExpanded = s.isFoldExpanded;
      this.layout = resolveLayoutMetrics(s.viewportWidthVp, s.viewportHeightVp, s.formFactor);
    });
  }

  private loadData(): void {
    if (this.loaded || !this.storageReady) { return; }
    this.loaded = true;
    this.privacyAccepted = StorageService.isPrivacyAccepted();
    this.settings = StorageService.loadSettings();
    this.bookmarks = StorageService.loadBookmarks();
    this.history = StorageService.loadHistory();
    this.offlinePages = StorageService.loadOfflinePages();
    this.shortcuts = ShortcutService.loadShortcuts();
    const hostCtx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    this.downloadManager.initStorage(hostCtx, this.downloadDir(), (isSys: boolean, _dir: string) => {
      this.usingSystemDownloadDir = isSys;
      this.downloadDirLabel = this.downloadManager.getDisplayDownloadDir();
    });
    this.downloads = this.downloadManager.getRecords();
    this.activeDownloadCount = this.downloadManager.getActiveCount();
    this.usingSystemDownloadDir = this.downloadManager.isUsingSystemDownloadDir();
    this.downloadDirLabel = this.downloadManager.getDisplayDownloadDir();
    UserAgentManager.setGlobalPreset(this.settings.userAgentPreset, this.settings.customUserAgent);
    AdBlocker.setEnabled(this.settings.adBlockEnabled);
    AdBlocker.loadWhitelist(StorageService.loadAdBlockWhitelist());
    this.totalBlockedRequests = AdBlocker.getTotalBlockedCount();
    if (this.privacyAccepted) {
      KernelOptimizer.preconnectUrl(getSearchEngineOption(this.settings.searchEngine).origin);
      this.restoreSession();
      this.startGrip();
    }
    this.refreshPalette();
  }

  private acceptPrivacyPolicy(): void {
    this.privacyAccepted = true;
    StorageService.setPrivacyAccepted(true);
    KernelOptimizer.preconnectDefaultOrigins();
    KernelOptimizer.preconnectUrl(getSearchEngineOption(this.settings.searchEngine).origin);
    this.startGrip();
  }

  private exitOnDisagree(): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      ctx?.terminateSelf().catch(() => {});
    } catch (_e) {}
  }

  private consumeIncoming(): void {
    if (this.incomingUrl && this.incomingUrl.length > 0) {
      const target = this.incomingUrl;
      this.incomingUrl = '';
      this.createTab(target, false, true);
    }
  }

  private refreshPalette(): void {
    const next = resolvePalette(this.settings.themeMode, this.systemDarkMode, this.activeIsIncognito);
    if (next !== this.palette) { this.palette = next; }
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      if (!ctx) { return; }
      window.getLastWindow(ctx).then((win: window.Window) => {
        win.setWindowSystemBarProperties({
          statusBarColor: '#00000000',
          statusBarContentColor: next.isDark ? '#E8EAED' : '#1F1F1F',
          navigationBarColor: '#00000000',
          navigationBarContentColor: next.isDark ? '#E8EAED' : '#1F1F1F',
          isStatusBarLightIcon: next.isDark,
          isNavigationBarLightIcon: next.isDark
        });
      });
    } catch (_e) {}
  }

  private activeTab(): BrowserTab | null {
    for (let i = 0; i < this.tabs.length; i++) {
      if (this.tabs[i].id === this.activeTabId) { return this.tabs[i]; }
    }
    return this.tabs.length > 0 ? this.tabs[0] : null;
  }

  private withCtrl(fn: (c: webview.WebviewController, t: BrowserTab) => void): void {
    const t = this.activeTab();
    if (t === null || t.isNewTab || t.isSleeping || !t.isControllerAttached) { return; }
    try { fn(t.controller, t); } catch (_e) {}
  }

  private syncState(): void {
    const active = this.activeTab();
    const incognito = active !== null ? active.isIncognito : false;
    let groupCount = 0;
    let sleeping = 0;
    const mounted: BrowserTab[] = [];
    for (let i = 0; i < this.tabs.length; i++) {
      const t = this.tabs[i];
      if (t.isIncognito === incognito) { groupCount++; }
      if (t.isSleeping) { sleeping++; }
      if (!t.isNewTab && !t.isSleeping) { mounted.push(t); }
    }

    if (active === null) {
      this.activeIsNewTab = true; this.activeUrl = ''; this.activeTitle = '新标签页';
      this.activeIsIncognito = false; this.activeIsLoading = false; this.activeProgress = 0;
      this.activeCanGoBack = false; this.activeCanGoForward = false; this.activeIsDesktopMode = false;
      this.activeIsReaderMode = false; this.activeIsMuted = false; this.activeBlockedCount = 0; this.activeLoadError = '';
    } else {
      this.activeIsNewTab = active.isNewTab; this.activeUrl = active.url; this.activeTitle = active.title;
      this.activeIsIncognito = active.isIncognito; this.activeIsLoading = active.isLoading; this.activeProgress = active.progress;
      this.activeCanGoBack = active.canGoBack; this.activeCanGoForward = active.canGoForward;
      this.activeIsDesktopMode = active.isDesktopMode; this.activeIsReaderMode = active.isReaderMode;
      this.activeIsMuted = active.isMuted;
      this.activeBlockedCount = active.blockedCount; this.activeLoadError = active.loadError;
    }

    this.activeGroupTabCount = Math.max(1, groupCount);
    this.sleepingTabCount = sleeping;
    if (this.mountedChanged(this.mountedWebTabs, mounted)) { this.mountedWebTabs = mounted; }
    this.refreshPalette();
    this.uiRevision++;
  }

  private mountedChanged(a: BrowserTab[], b: BrowserTab[]): boolean {
    if (a.length !== b.length) { return true; }
    for (let i = 0; i < a.length; i++) { if (a[i].id !== b[i].id) { return true; } }
    return false;
  }

  private scheduleBlockedSync(): void {
    if (this.blockedTimerId !== -1) { return; }
    this.blockedTimerId = setTimeout(() => {
      this.blockedTimerId = -1;
      this.totalBlockedRequests = AdBlocker.getTotalBlockedCount();
      const a = this.activeTab();
      if (a !== null) { this.activeBlockedCount = a.blockedCount; }
    }, 250);
  }

  private toast(msg: string): void {
    try { this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1600 }); } catch (_e) {}
  }

  private downloadDir(): string {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      if (ctx?.filesDir) { return `${ctx.filesDir}/downloads`; }
    } catch (_e) {}
    return '/data/storage/el2/base/haps/entry/files/downloads';
  }

  private effectiveHand(): GripHand {
    return this.settings.fabPositionMode === FabPositionMode.LEFT ? 'left'
      : (this.settings.fabPositionMode === FabPositionMode.RIGHT ? 'right' : this.detectedHand);
  }

  private createTab(url: string, incognito: boolean, activate: boolean): void {
    const id = `tab_${Date.now()}_${this.tabSeq++}`;
    this.tabs = [...this.tabs, new BrowserTab(id, url, incognito, this.settings.desktopModeDefault)];
    if (url.length > 0) { KernelOptimizer.preconnectUrl(url); }
    if (activate) { this.activateTab(id); } else { this.applyMemory(); this.syncState(); this.persistSession(); }
  }

  private activateTab(id: string): void {
    const target = this.tabs.find((t: BrowserTab) => t.id === id);
    if (!target) { return; }
    if (this.activeTabId.length > 0 && this.activeTabId !== id) {
      this.captureTabPreview(this.activeTab(), false);
    }
    TabPreviewCache.touch(id);
    KernelOptimizer.wakeTab(target);
    this.activeTabId = id;
    this.tabSwitcherIncognito = target.isIncognito;
    this.isToolbarVisible = true;
    this.showScrollTopFab = false;
    this.isPullRefreshing = false;
    this.pullDistanceVp = 0;
    this.lastScrollY = target.lastScrollY;
    this.scrollAccum = 0;
    this.showTabSwitcher = false;
    this.showFindBar = false;
    this.showSiteInfo = false;
    this.applyMemory();
    KernelOptimizer.syncTabActivity(this.tabs, id);
    this.syncState();
    this.persistSession();
  }

  private swipeTab(delta: number): void {
    const nextId = GestureController.findAdjacentTabId(this.tabs, this.activeTabId, delta);
    if (nextId.length === 0) { return; }
    this.activateTab(nextId);
    const a = this.activeTab();
    if (a !== null) { this.toast(`切换到：${a.isNewTab ? '新标签页' : (a.title || UrlHelper.formatDisplayHost(a.url))}`); }
  }

  private disposeTab(t: BrowserTab): void {
    if (t.isControllerAttached) { try { t.controller.onInactive(); t.controller.stopAllMedia(); } catch (_e) {} }
    TabPreviewCache.removeTab(t.id);
    AdBlocker.removeTab(t.id);
    PerformanceMonitor.clearTabTiming(t.id);
  }

  private closeTab(id: string): void {
    const closedIdx = this.tabs.findIndex((t: BrowserTab) => t.id === id);
    const closed = closedIdx >= 0 ? this.tabs[closedIdx] : undefined;
    if (closed) {
      if (!closed.isIncognito && !closed.isNewTab && closed.url.length > 0) {
        this.pushRecentlyClosed(closed);
        this.lastClosedTab = {
          url: closed.url,
          title: closed.title || UrlHelper.formatDisplayHost(closed.url),
          isDesktopMode: closed.isDesktopMode,
          index: closedIdx
        };
        this.undoTabTitle = this.lastClosedTab.title;
        if (this.undoTimerId !== -1) { clearTimeout(this.undoTimerId); }
        this.undoTimerId = setTimeout(() => {
          this.undoTimerId = -1;
          this.undoTabTitle = '';
          this.lastClosedTab = null;
        }, 4500);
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
      if (this.tabs[i].isIncognito === incognito) {
        if (!incognito) { this.pushRecentlyClosed(this.tabs[i]); }
        this.disposeTab(this.tabs[i]);
      } else { keep.push(this.tabs[i]); }
    }
    if (incognito) { KernelOptimizer.clearIncognitoSession(); }
    this.tabs = keep;
    if (keep.length === 0) { this.createTab('', false, true); }
    else if (!keep.some((t: BrowserTab) => t.id === this.activeTabId)) { this.activateTab(keep[keep.length - 1].id); }
    else { this.syncState(); this.persistSession(); }
    this.toast(incognito ? '已关闭全部无痕标签页' : '已关闭全部标签页');
  }

  private applyMemory(): number {
    return KernelOptimizer.applyMemorySaver(this.tabs, this.activeTabId, this.settings.memorySaverEnabled, this.settings.maxLiveTabs);
  }

  private navigate(raw: string): void {
    const url = UrlHelper.resolveInput(raw, this.settings.searchEngine);
    if (url.length === 0) { return; }
    const active = this.activeTab();
    if (active === null) { this.createTab(url, false, true); return; }
    this.showOmnibox = false; this.isToolbarVisible = true; this.showScrollTopFab = false; this.lastScrollY = 0; this.scrollAccum = 0;
    active.isReaderMode = false; active.url = url; active.title = UrlHelper.formatDisplayHost(url);
    active.isLoading = true; active.progress = 12; active.loadError = ''; active.lastActiveTime = Date.now();
    KernelOptimizer.preconnectUrl(url);
    if (active.isNewTab || active.isSleeping) {
      active.isNewTab = false; active.isSleeping = false;
      this.applyMemory();
    } else if (active.isControllerAttached) {
      try { active.controller.loadUrl(url); } catch (_e) {}
    }
    this.syncState();
    this.persistSession();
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
    try {
      a.loadError = ''; a.isLoading = true; a.isReaderMode = false; a.progress = 15; a.controller.refresh();
      this.syncState();
    } catch (_e) { this.isPullRefreshing = false; return; }
    if (this.pullTimerId !== -1) { clearTimeout(this.pullTimerId); }
    this.pullTimerId = setTimeout(() => { this.pullTimerId = -1; this.isPullRefreshing = false; }, 1200);
  }

  private toggleToolbarPos(): void {
    const next = cloneSettings(this.settings);
    next.toolbarPosition = this.settings.toolbarPosition === ToolbarPosition.BOTTOM ? ToolbarPosition.TOP : ToolbarPosition.BOTTOM;
    this.updateSettings(next);
    this.isToolbarVisible = true;
    this.toast(next.toolbarPosition === ToolbarPosition.BOTTOM ? '已切换至底部悬浮工具栏' : '已切换至顶部固定工具栏');
  }

  private toggleDesktop(): void {
    const a = this.activeTab();
    if (a === null || a.isNewTab) { return; }
    a.isDesktopMode = !a.isDesktopMode;
    if (a.isControllerAttached) {
      UserAgentManager.applyToController(a.controller, a.isDesktopMode);
      try { a.controller.refresh(); } catch (_e) {}
    }
    this.syncState();
    this.toast(a.isDesktopMode ? '已切换至桌面版 UA' : '已切换回移动版 UA');
  }

  private toggleReader(): void {
    this.withCtrl((c: webview.WebviewController, t: BrowserTab) => {
      ReaderModeEngine.toggleReaderMode(c, this.palette.isDark, DEFAULT_READER_FONT_PX).then((on: boolean) => {
        t.isReaderMode = on; this.syncState(); this.toast(on ? '已开启阅读模式' : '已退出阅读模式');
      });
    });
  }

  private toggleTabMute(): void {
    const a = this.activeTab();
    if (a === null || a.isNewTab) { return; }
    a.isMuted = !a.isMuted;
    if (a.isControllerAttached) {
      try { a.controller.setAudioMuted(a.isMuted); } catch (_e) {}
    }
    this.syncState();
    this.toast(a.isMuted ? '已静音当前标签页' : '已取消标签页静音');
  }

  private sharePage(title: string, url: string): void {
    if (!url || url.length === 0) { return; }
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (!ShareService.shareWebPage(ctx, title, url)) {
      this.copyText(url);
    }
  }

  private clearHistoryByRange(range: HistoryClearRange): void {
    if (range === 'all') {
      this.history = [];
      StorageService.saveHistory([]);
      this.toast('已清空全部历史记录');
      return;
    }
    const now = Date.now();
    const cutoff = range === 'hour'
      ? now - 3600000
      : new Date(new Date().getFullYear(), new Date().getMonth(), new Date().getDate()).getTime();
    const before = this.history.length;
    this.history = this.history.filter((h: HistoryItem) => h.visitedAt < cutoff);
    StorageService.saveHistory(this.history);
    const removed = before - this.history.length;
    this.toast(removed > 0 ? `已清除 ${removed} 条历史记录` : '该时间段内无历史记录');
  }

  private authorizeSystemDownloadDir(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    this.downloadManager.requestSystemDownloadDir(ctx).then((dir: string) => {
      this.usingSystemDownloadDir = this.downloadManager.isUsingSystemDownloadDir();
      this.downloadDirLabel = this.downloadManager.getDisplayDownloadDir();
      if (dir.length > 0) {
        this.toast('已授权：下载文件将默认保存至系统「下载」文件夹');
      } else {
        this.toast('未授予系统下载目录权限，暂使用应用目录');
      }
    });
  }

  private resumeOrRetryDownload(guid: string): void {
    if (this.downloadManager.resume(guid)) { return; }
    const rec = this.downloadManager.getRecordByGuid(guid);
    if (rec !== null && rec.url.startsWith('http')) {
      this.withCtrl((c: webview.WebviewController) => { c.startDownload(rec.url); });
      this.toast(`正在重新下载：${rec.fileName}`);
    }
  }

  private toggleWhitelist(): void {
    const a = this.activeTab();
    if (a === null || a.isNewTab || a.url.length === 0) { return; }
    const wl = AdBlocker.toggleWhitelist(a.url);
    StorageService.saveAdBlockWhitelist(AdBlocker.getWhitelistArray());
    this.syncState();
    if (a.isControllerAttached) { try { a.controller.refresh(); } catch (_e) {} }
    this.toast(wl ? '已将此站点加入拦截白名单' : '已恢复对此站点的广告拦截');
  }

  private toggleBookmark(): void {
    if (this.activeIsNewTab || this.activeUrl.length === 0) { return; }
    const exists = this.bookmarks.some((b: BookmarkItem) => b.url === this.activeUrl);
    if (exists) {
      this.bookmarks = this.bookmarks.filter((b: BookmarkItem) => b.url !== this.activeUrl);
    } else {
      const entry: BookmarkItem = {
        id: `bm_${Date.now()}`,
        title: this.activeTitle || UrlHelper.formatDisplayHost(this.activeUrl),
        url: this.activeUrl,
        createdAt: Date.now()
      };
      this.bookmarks = [entry, ...this.bookmarks];
    }
    StorageService.saveBookmarks(this.bookmarks);
    this.toast(exists ? '已取消收藏书签' : '已添加到书签');
  }

  private recordHistory(t: BrowserTab): void {
    if (t.isIncognito || t.isNewTab || !t.url.startsWith('http')) { return; }
    const title = t.title || UrlHelper.formatDisplayHost(t.url);
    if (this.history.length > 0 && this.history[0].url === t.url) {
      const updated: HistoryItem = { id: this.history[0].id, title: title, url: t.url, visitedAt: Date.now() };
      this.history = [updated, ...this.history.slice(1)];
    } else {
      const entry: HistoryItem = { id: `his_${Date.now()}_${Math.floor(Math.random() * 999)}`, title: title, url: t.url, visitedAt: Date.now() };
      const combined: HistoryItem[] = [entry, ...this.history];
      this.history = combined.length > 300 ? combined.slice(0, 300) : combined;
    }
    StorageService.saveHistory(this.history);
  }

  private copyText(text: string): void {
    if (!text) { return; }
    try {
      pasteboard.getSystemPasteboard().setDataSync(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text));
      this.toast('已复制到剪贴板');
    } catch (_e) { this.toast('复制失败'); }
  }

  private updateSettings(next: BrowserSettings): void {
    const uaChanged = next.userAgentPreset !== this.settings.userAgentPreset || next.customUserAgent !== this.settings.customUserAgent;
    const engineChanged = next.searchEngine !== this.settings.searchEngine;
    const renderChanged = next.renderMode !== this.settings.renderMode;
    this.settings = next;
    UserAgentManager.setGlobalPreset(next.userAgentPreset, next.customUserAgent);
    AdBlocker.setEnabled(next.adBlockEnabled);
    StorageService.saveSettings(next);
    if (!next.autoHideToolbar) { this.isToolbarVisible = true; }
    if (engineChanged && this.privacyAccepted) {
      KernelOptimizer.preconnectUrl(getSearchEngineOption(next.searchEngine).origin);
      this.toast(`默认搜索引擎已切换为 ${getSearchEngineOption(next.searchEngine).name}`);
    }
    if (renderChanged) {
      this.toast('渲染进程模式已保存，重启 Molly 后生效');
    }
    if (uaChanged) {
      for (let i = 0; i < this.tabs.length; i++) {
        if (this.tabs[i].isControllerAttached && !this.tabs[i].isSleeping) {
          UserAgentManager.applyToController(this.tabs[i].controller, this.tabs[i].isDesktopMode);
        }
      }
      this.withCtrl((c: webview.WebviewController) => c.refresh());
      this.toast(`已切换 UA：${UserAgentManager.getPresetById(next.userAgentPreset).name}`);
    }
    this.applyMemory();
    this.syncState();
  }

  private onWebScroll(t: BrowserTab, y: number): void {
    if (t.id !== this.activeTabId) { return; }
    t.lastScrollY = y;
    const prevY = this.lastScrollY;
    const delta = y - prevY;
    if (y <= 180 || this.showOmnibox || this.showFindBar || this.showOverflowMenu || this.showSiteInfo) {
      if (this.showScrollTopFab) { this.showScrollTopFab = false; }
    } else if (y > 680 && delta < -6 && !this.showScrollTopFab) {
      this.showScrollTopFab = true;
    } else if (delta > 16 && this.showScrollTopFab) {
      this.showScrollTopFab = false;
    }
    if (!this.settings.autoHideToolbar || this.showOmnibox || this.showFindBar || this.showOverflowMenu || this.showSiteInfo || y <= 4) {
      if (!this.isToolbarVisible) { this.isToolbarVisible = true; }
      this.lastScrollY = y; this.scrollAccum = 0; return;
    }
    this.lastScrollY = y;
    if ((delta > 0 && this.scrollAccum < 0) || (delta < 0 && this.scrollAccum > 0)) { this.scrollAccum = 0; }
    this.scrollAccum += delta;
    if (this.scrollAccum > 28 && y > 48 && this.isToolbarVisible) { this.isToolbarVisible = false; this.scrollAccum = 0; }
    else if (this.scrollAccum < -16 && !this.isToolbarVisible) { this.isToolbarVisible = true; this.scrollAccum = 0; }
  }

  private closeFind(): void {
    this.showFindBar = false; this.findActiveOrdinal = 0; this.findTotalMatches = 0;
    this.withCtrl((c: webview.WebviewController) => c.clearMatches());
  }

  private isStaticTopBar(): boolean {
    return !this.isFullScreenVideo && this.settings.toolbarPosition === ToolbarPosition.TOP && !this.settings.autoHideToolbar;
  }

  private webTranslateY(): number {
    if (this.isFullScreenVideo || this.activeIsNewTab) { return 0; }
    if (this.settings.toolbarPosition === ToolbarPosition.TOP && this.settings.autoHideToolbar && this.isToolbarVisible) {
      return this.topAvoidHeight + this.layout.toolbarHeight;
    }
    return 0;
  }

  private topPad(): number {
    if (this.isFullScreenVideo) { return 0; }
    return this.settings.toolbarPosition === ToolbarPosition.TOP && (this.isToolbarVisible || this.activeIsNewTab || !this.settings.autoHideToolbar)
      ? this.layout.toolbarHeight : 0;
  }

  private perfSnapshot(): PerformanceSnapshot {
    const _r = this.uiRevision;
    return PerformanceMonitor.buildSnapshot(this.tabs, this.settings.renderMode, this.totalBlockedRequests);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 1. Web Viewport + New Tab Page + Network Error
      Stack({ alignContent: Alignment.Center }) {
        Stack() {
          ForEach(this.mountedWebTabs, (tab: BrowserTab) => {
            Web({ src: tab.url, controller: tab.controller, incognitoMode: tab.isIncognito })
              .id(`molly_web_${tab.id}`)
              .width('100%').height('100%')
              .backgroundColor(this.palette.pageBg)
              .expandSafeArea([SafeAreaType.SYSTEM], this.isStaticTopBar() ? [SafeAreaEdge.BOTTOM] : [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
              .visibility(tab.id === this.activeTabId ? Visibility.Visible : Visibility.Hidden)
            .javaScriptAccess(true).domStorageAccess(true).fileAccess(true)
            .imageAccess(!this.settings.noImageMode).onlineImageAccess(!this.settings.noImageMode)
            .zoomAccess(true).overviewModeAccess(true).mixedMode(MixedMode.None)
            .textZoomRatio(this.settings.textZoom)
            .cacheMode(CacheMode.Default).mediaPlayGestureAccess(true)
            .darkMode(this.palette.isDark ? WebDarkMode.On : WebDarkMode.Off)
            .forceDarkAccess(this.palette.isDark && this.settings.forceWebDark)
            .onControllerAttached(() => {
              tab.isControllerAttached = true;
              KernelOptimizer.configureTabController(tab.controller, tab.isDesktopMode);
              if (tab.isMuted) { try { tab.controller.setAudioMuted(true); } catch (_e) {} }
              this.downloadManager.attachToController(tab.controller, this.downloadDir(), (recs: DownloadRecord[]) => {
                const prev = this.downloads.length;
                this.downloads = recs;
                this.activeDownloadCount = this.downloadManager.getActiveCount();
                if (recs.length > prev && recs.length > 0) { this.toast(`开始下载：${recs[0].fileName}`); }
              });
              KernelOptimizer.syncTabActivity(this.tabs, this.activeTabId);
            })
            .onRenderExited(() => {
              // Auto-heal if Chromium renderer process is reclaimed under extreme low memory
              tab.isControllerAttached = false;
              tab.isLoading = false;
              if (tab.id === this.activeTabId && tab.url.length > 0) {
                tab.controller = new webview.WebviewController();
                this.mountedWebTabs = this.mountedWebTabs.filter((x: BrowserTab) => x.id !== tab.id);
                setTimeout(() => { this.syncState(); }, 60);
              }
            })
            .onLoadIntercept((e) => {
              const u = e?.data ? e.data.getRequestUrl() : '';
              if (this.settings.blockAppSchemes && u && !ResourceAccelerator.isSafeNavigationScheme(u)) {
                this.toast('已拦截外部应用唤起'); return true;
              }
              return false;
            })
            .onInterceptRequest((e) => {
              if (!e?.request) { return null; }
              const res = ResourceAccelerator.handleInterceptRequest(e.request, tab.id, tab.url);
              if (res !== null) {
                tab.blockedCount = AdBlocker.getTabBlockedCount(tab.id);
                this.scheduleBlockedSync();
              }
              return res;
            })
            .onPageBegin((e) => {
              if (e?.url) { tab.url = e.url; }
              tab.isLoading = true; tab.isReaderMode = false; tab.progress = 15; tab.loadError = ''; tab.blockedCount = 0;
              AdBlocker.resetTabCount(tab.id);
              PerformanceMonitor.recordPageStart(tab.id);
              this.syncState();
            })
            .onProgressChange((e) => {
              if (!e) { return; }
              tab.progress = e.newProgress;
              if (e.newProgress >= 100) { tab.isLoading = false; if (tab.id === this.activeTabId) { this.isPullRefreshing = false; } }
              if (tab.id === this.activeTabId) { this.activeProgress = tab.progress; this.activeIsLoading = tab.isLoading; }
            })
            .onTitleReceive((e) => {
              if (e?.title) { tab.title = e.title; if (tab.id === this.activeTabId) { this.activeTitle = tab.title; } }
            })
            .onFaviconReceived((e) => {
              if (e?.favicon) {
                TabPreviewCache.setFavicon(tab.id, e.favicon);
                this.uiRevision++;
              }
            })
            .onPageEnd((e) => {
              if (e?.url) { tab.url = e.url; }
              tab.isLoading = false; tab.progress = 100;
              if (tab.id === this.activeTabId) { this.isPullRefreshing = false; }
              PerformanceMonitor.recordPageEnd(tab.id);
              try {
                tab.canGoBack = tab.controller.accessBackward();
                tab.canGoForward = tab.controller.accessForward();
                const t = tab.controller.getTitle();
                if (t) { tab.title = t; }
              } catch (_e) {}
              this.totalBlockedRequests = AdBlocker.getTotalBlockedCount();
              this.recordHistory(tab);
              this.syncState();
              this.persistSession();
              if (tab.id === this.activeTabId) { this.scheduleActivePreviewCapture(320); }
            })
            .onRefreshAccessedHistory(() => {
              try {
                tab.canGoBack = tab.controller.accessBackward();
                tab.canGoForward = tab.controller.accessForward();
                const u = tab.controller.getUrl();
                if (u) { tab.url = u; }
                this.syncState();
              } catch (_e) {}
            })
            .onScroll((e) => { if (e) { this.onWebScroll(tab, e.yOffset); } })
            .onWindowNew((e) => {
              if (e?.targetUrl) { this.createTab(e.targetUrl, tab.isIncognito, true); }
              if (e?.handler) { e.handler.setWebController(null); }
            })
            .onSearchResultReceive((e) => {
              if (e && tab.id === this.activeTabId) { this.findActiveOrdinal = e.activeMatchOrdinal; this.findTotalMatches = e.numberOfMatches; }
            })
            .onFullScreenEnter((e) => {
              this.isFullScreenVideo = true;
              this.fullScreenHandler = e ? e.handler : null;
              this.setFullScreenWindowMode(true);
            })
            .onFullScreenExit(() => {
              this.isFullScreenVideo = false;
              this.fullScreenHandler = null;
              this.setFullScreenWindowMode(false);
            })
            .onShowFileSelector((e) => {
              if (!e) { return false; }
              return this.openFileSelector(e.fileSelector, e.result);
            })
            .onPermissionRequest((e) => {
              if (e?.request) { this.openPermissionRequest(e.request); }
            })
            .onSslErrorEventReceive((e) => {
              if (e?.handler) { e.handler.handleCancel(); }
              tab.isLoading = false;
              tab.loadError = '此网站安全证书校验未通过，Molly 已阻止连接以保护您的隐私安全。';
              this.syncState();
            })
            .onContextMenuShow((e) => {
              if (!e) { return false; }
              const linkUrl = e.param ? (e.param.getLinkUrl() || '') : '';
              const srcUrl = e.param ? (e.param.getSourceUrl() || '') : '';
              const hasImg = e.param ? e.param.existsImageContents() : false;
              const imageUrl = hasImg && srcUrl.length > 0 ? srcUrl : '';
              if (linkUrl.length === 0 && imageUrl.length === 0) { return false; }
              this.contextMenuResult = e.result ? e.result : null;
              this.contextMenuData = {
                linkUrl: linkUrl,
                imageUrl: imageUrl,
                linkText: e.param ? (e.param.getSelectionText() || '') : ''
              };
              this.showContextMenu = true;
              return true;
            })
            .onAlert((e) => {
              if (!e) { return false; }
              this.openJsDialog('alert', e.url || tab.url, e.message || '', '', e.result);
              return true;
            })
            .onConfirm((e) => {
              if (!e) { return false; }
              this.openJsDialog('confirm', e.url || tab.url, e.message || '', '', e.result);
              return true;
            })
            .onPrompt((e) => {
              if (!e) { return false; }
              this.openJsDialog('prompt', e.url || tab.url, e.message || '', e.value || '', e.result);
              return true;
            })
            .onErrorReceive((e) => {
              if (!e?.request?.isMainFrame()) { return; }
              const code = e.error ? e.error.getErrorCode() : 0;
              const info = e.error ? e.error.getErrorInfo() : '网页加载失败';
              if (code === -3 || info.includes('ERR_ABORTED')) { return; }
              tab.isLoading = false; tab.loadError = info; this.syncState();
            })
        }, (tab: BrowserTab) => tab.id)
        }
        .width('100%').height('100%')
        .backgroundColor(this.palette.pageBg)
        .expandSafeArea([SafeAreaType.SYSTEM], this.isStaticTopBar() ? [SafeAreaEdge.BOTTOM] : [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .translate({ y: this.webTranslateY() })
        .animation({ duration: 220, curve: Curve.FastOutSlowIn })

        if (this.activeIsNewTab) {
          Column() {
            NewTabPage({
              palette: this.palette, isIncognito: this.activeIsIncognito, searchEngine: this.settings.searchEngine,
              toolbarPosition: this.settings.toolbarPosition, topAvoidHeight: this.topAvoidHeight, bottomAvoidHeight: this.bottomAvoidHeight,
              shortcuts: this.shortcuts, totalBlockedRequests: this.totalBlockedRequests,
              estimatedMemorySavedMb: PerformanceMonitor.estimateMemorySavedMb(this.sleepingTabCount, this.totalBlockedRequests),
              layout: this.layout,
              onSearchBarTap: () => { this.showOmnibox = true; },
              onOpenUrl: (u: string) => this.navigate(u),
              onToggleToolbarPosition: () => this.toggleToolbarPos(),
              onOpenPerformanceCenter: () => { this.showPerformanceSheet = true; },
              onAddShortcut: (t: string, u: string) => { this.shortcuts = ShortcutService.addShortcut(this.shortcuts, t, u); this.toast('已添加到主页快捷方式'); },
              onRemoveShortcut: (id: string) => { this.shortcuts = ShortcutService.removeShortcut(this.shortcuts, id); this.toast('已移除快捷方式'); }
            })
          }
          .width('100%').height('100%')
          .padding({ top: this.settings.toolbarPosition === ToolbarPosition.TOP && !this.isStaticTopBar() ? this.layout.toolbarHeight : 0 })
        }

        if (!this.activeIsNewTab && this.activeLoadError.length > 0 && !this.activeIsLoading) {
          Column({ space: 14 }) {
            Image($r('app.media.ic_globe')).width(44).height(44).fillColor(this.palette.textSecondary)
            Text('无法访问此网站').fontSize(18).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            Text(this.activeLoadError).fontSize(13).fontColor(this.palette.textSecondary).textAlign(TextAlign.Center)
            Button('重新加载').height(38).fontSize(14).fontColor('#FFFFFF').backgroundColor(this.palette.accent).borderRadius(19).padding({ left: 22, right: 22 })
              .onClick(() => this.reloadOrStop())
          }.width('100%').height('100%').padding(28).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center).backgroundColor(this.palette.pageBg)
        }
      }
      .width('100%').height('100%').padding({ top: this.isStaticTopBar() ? this.layout.toolbarHeight : 0 }).clip(true)
      .backgroundColor(this.palette.pageBg)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .parallelGesture(
        PanGesture({ direction: PanDirection.Down, distance: 14 })
          .onActionStart(() => {
            this.pullHapticFired = false;
            this.pullEligible = this.settings.pullToRefreshEnabled && !this.activeIsNewTab && !this.activeIsLoading &&
              !this.isFullScreenVideo && !this.showOmnibox && !this.showFindBar && !this.showOverflowMenu && !this.showSiteInfo && this.lastScrollY <= 2;
          })
          .onActionUpdate((e: GestureEvent) => {
            if (!this.pullEligible || !e) { return; }
            if (this.lastScrollY > 2) { this.pullEligible = false; this.pullDistanceVp = 0; return; }
            const dy = e.offsetY;
            if (dy > 0) {
              this.pullDistanceVp = Math.min(220, dy);
              if (dy >= DEEP_PULL_THRESHOLD_VP && !this.pullHapticFired) {
                this.pullHapticFired = true;
                try { vibrator.startVibration({ type: 'time', duration: 14 }, { id: 0, usage: 'touch' }).catch(() => {}); } catch (_e) {}
              } else if (dy < DEEP_PULL_THRESHOLD_VP - 12 && this.pullHapticFired) { this.pullHapticFired = false; }
            } else { this.pullDistanceVp = 0; }
          })
          .onActionEnd(() => {
            if (this.pullEligible && this.pullDistanceVp >= DEEP_PULL_THRESHOLD_VP) {
              this.isPullRefreshing = true; this.pullDistanceVp = 0; this.triggerPullRefresh();
            } else { this.pullDistanceVp = 0; }
            this.pullEligible = false; this.pullHapticFired = false;
          })
          .onActionCancel(() => { this.pullEligible = false; this.pullHapticFired = false; this.pullDistanceVp = 0; })
      )

      // 2. Chrome Deep Pull-to-Refresh Puck
      if (!this.isFullScreenVideo && !this.activeIsNewTab && (this.pullDistanceVp > 0 || this.isPullRefreshing)) {
        Stack({ alignContent: Alignment.Top }) {
          PullToRefreshIndicator({
            palette: this.palette, pullDistanceVp: this.pullDistanceVp, thresholdVp: DEEP_PULL_THRESHOLD_VP,
            isRefreshing: this.isPullRefreshing, topBaseOffset: this.topPad() > 0 ? 56 : 10
          })
        }.width('100%').height('100%').hitTestBehavior(HitTestMode.None)
      }

      // 3. Discreet Hidden-Toolbar Re-Summon Handle
      if (!this.isFullScreenVideo && !this.isToolbarVisible && !this.activeIsNewTab && !this.showFindBar && !this.showOmnibox) {
        Stack({ alignContent: this.settings.toolbarPosition === ToolbarPosition.TOP ? Alignment.Top : Alignment.Bottom }) {
          Row() { Row().width(44).height(4).borderRadius(2).backgroundColor(this.palette.textSecondary).opacity(0.45) }
            .width(120).height(22).justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
            .margin({ top: this.settings.toolbarPosition === ToolbarPosition.TOP ? 4 : 0, bottom: this.settings.toolbarPosition === ToolbarPosition.BOTTOM ? 4 : 0 })
            .onClick(() => { this.isToolbarVisible = true; })
        }.width('100%').height('100%').hitTestBehavior(HitTestMode.Transparent)
      }

      // 3.5 Grip-Aware Floating Scroll-to-Top Micro FAB (appears only on deep scroll-back)
      if (this.showScrollTopFab && !this.isFullScreenVideo && !this.activeIsNewTab && !this.showTabSwitcher &&
        !this.showOmnibox && !this.showOverflowMenu && !this.showSiteInfo && this.activePanel === ActivePanelType.NONE) {
        Stack({ alignContent: this.settings.smartAdaptiveLayout && this.effectiveHand() === 'left' ? Alignment.BottomStart : Alignment.BottomEnd }) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Image($r('app.media.ic_chevron_up')).width(20).height(20).fillColor(this.palette.iconPrimary)
          }
          .width(42).height(42).backgroundColor(this.palette.floatingBarBg).backgroundBlurStyle(BlurStyle.Thin)
          .border({ width: 0.7, color: this.palette.floatingBorder })
          .shadow({ radius: 16, color: this.palette.shadowColor, offsetX: 0, offsetY: 4 })
          .margin({
            left: 16, right: 16,
            bottom: this.settings.toolbarPosition === ToolbarPosition.BOTTOM && (this.isToolbarVisible || !this.settings.autoHideToolbar) ? 74 : 20
          })
          .onClick(() => {
            this.showScrollTopFab = false;
            this.withCtrl((c: webview.WebviewController) => { ReaderModeEngine.scrollToTop(c); });
          })
          .transition(TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.FastOutSlowIn })
            .combine(TransitionEffect.scale({ x: 0.84, y: 0.84 }).animation({ duration: 180, curve: Curve.FastOutSlowIn })))
        }.width('100%').height('100%').hitTestBehavior(HitTestMode.Transparent)
      }

      // 4. Chrome Single-Row Toolbar
      if (!this.isFullScreenVideo && !this.showFindBar) {
        Stack({ alignContent: this.settings.toolbarPosition === ToolbarPosition.TOP ? Alignment.Top : Alignment.Bottom }) {
          ChromeToolbar({
            palette: this.palette, toolbarPosition: this.settings.toolbarPosition,
            isVisible: this.isToolbarVisible || this.activeIsNewTab || !this.settings.autoHideToolbar,
            topAvoidHeight: this.topAvoidHeight, bottomAvoidHeight: this.bottomAvoidHeight,
            currentUrl: this.activeUrl, isNewTab: this.activeIsNewTab, isLoading: this.activeIsLoading,
            progress: this.activeProgress, canGoBack: this.activeCanGoBack, canGoForward: this.activeCanGoForward,
            tabCount: this.activeGroupTabCount, isIncognito: this.activeIsIncognito, isDesktopMode: this.activeIsDesktopMode,
            isReaderMode: this.activeIsReaderMode, isMuted: this.activeIsMuted, blockedCount: this.activeBlockedCount, activeDownloadCount: this.activeDownloadCount,
            effectiveHand: this.effectiveHand(), smartAdaptiveLayout: this.settings.smartAdaptiveLayout, isFoldExpanded: this.isFoldExpanded,
            layout: this.layout,
            onBack: () => this.withCtrl((c: webview.WebviewController) => { if (c.accessBackward()) { c.backward(); this.isToolbarVisible = true; } }),
            onForward: () => this.withCtrl((c: webview.WebviewController) => { if (c.accessForward()) { c.forward(); this.isToolbarVisible = true; } }),
            onBackLongPress: () => this.openTabHistory(false),
            onForwardLongPress: () => this.openTabHistory(true),
            onReloadOrStop: () => this.reloadOrStop(),
            onOmniboxTap: () => { this.showOmnibox = true; },
            onSiteInfoTap: () => { this.showSiteInfo = true; },
            onTabSwitcherTap: () => this.openTabSwitcher(),
            onTabCounterLongPress: () => { this.showTabQuickActions = true; },
            onSwipeSwitchTab: (d: number) => this.swipeTab(d),
            onMenuTap: () => { this.showOverflowMenu = true; }
          })
        }.width('100%').height('100%').hitTestBehavior(HitTestMode.Transparent)
      }

      // 5. Find-in-Page Bar
      if (this.showFindBar) {
        Stack({ alignContent: this.settings.toolbarPosition === ToolbarPosition.TOP ? Alignment.Top : Alignment.Bottom }) {
          FindInPageBar({
            palette: this.palette, toolbarPosition: this.settings.toolbarPosition, topAvoidHeight: this.topAvoidHeight, bottomAvoidHeight: this.bottomAvoidHeight,
            activeMatchOrdinal: this.findActiveOrdinal, totalMatches: this.findTotalMatches,
            onSearch: (kw: string) => this.withCtrl((c: webview.WebviewController) => {
              if (kw.trim().length === 0) { c.clearMatches(); this.findActiveOrdinal = 0; this.findTotalMatches = 0; } else { c.searchAllAsync(kw); }
            }),
            onPrev: () => this.withCtrl((c: webview.WebviewController) => c.searchNext(false)),
            onNext: () => this.withCtrl((c: webview.WebviewController) => c.searchNext(true)),
            onClose: () => this.closeFind()
          })
        }.width('100%').height('100%').hitTestBehavior(HitTestMode.Transparent)
      }

      // 6. Site Info Sheet
      if (this.showSiteInfo && !this.activeIsNewTab) {
        SiteInfoSheet({
          palette: this.palette, toolbarPosition: this.settings.toolbarPosition, topAvoidHeight: this.topAvoidHeight, bottomAvoidHeight: this.bottomAvoidHeight,
          currentUrl: this.activeUrl, pageTitle: this.activeTitle, blockedCount: this.activeBlockedCount,
          isSiteWhitelisted: AdBlocker.isWhitelisted(this.activeUrl), isReaderModeActive: this.activeIsReaderMode, isDesktopMode: this.activeIsDesktopMode,
          isMuted: this.activeIsMuted, textZoom: this.settings.textZoom, layout: this.layout,
          onDismiss: () => { this.showSiteInfo = false; },
          onToggleSiteWhitelist: () => this.toggleWhitelist(),
          onToggleReaderMode: () => { this.showSiteInfo = false; this.toggleReader(); },
          onToggleDesktopMode: () => { this.showSiteInfo = false; this.toggleDesktop(); },
          onToggleMute: () => this.toggleTabMute(),
          onChangeTextZoom: (nextZoom: number) => { const n = cloneSettings(this.settings); n.textZoom = nextZoom; this.updateSettings(n); },
          onClearSiteData: () => { const a = this.activeTab(); if (a !== null) { KernelOptimizer.clearBrowsingCache([a], false); this.toast('已清除当前页面缓存'); } },
          onCopyUrl: () => this.copyText(this.activeUrl)
        })
      }

      // 7. Chrome 3-Dot Overflow Menu
      if (this.showOverflowMenu) {
        OverflowMenu({
          palette: this.palette, toolbarPosition: this.settings.toolbarPosition, topAvoidHeight: this.topAvoidHeight, bottomAvoidHeight: this.bottomAvoidHeight,
          isNewTab: this.activeIsNewTab, isBookmarked: !this.activeIsNewTab && this.bookmarks.some((b: BookmarkItem) => b.url === this.activeUrl),
          isDesktopMode: this.activeIsDesktopMode, isReaderMode: this.activeIsReaderMode, sleepingTabCount: this.sleepingTabCount,
          activeDownloadCount: this.activeDownloadCount, offlineCount: this.offlinePages.length,
          isTranslated: OfflineArchiveService.isTranslatedUrl(this.activeUrl), totalBlockedCount: this.totalBlockedRequests,
          anchorLeft: this.settings.smartAdaptiveLayout && this.effectiveHand() === 'left', layout: this.layout,
          onDismiss: () => { this.showOverflowMenu = false; },
          onNewTab: () => this.createTab('', false, true),
          onNewIncognitoTab: () => this.createTab('', true, true),
          onToggleBookmark: () => this.toggleBookmark(),
          onToggleToolbarPosition: () => this.toggleToolbarPos(),
          onToggleDesktopMode: () => this.toggleDesktop(),
          onToggleReaderMode: () => this.toggleReader(),
          onAddToSpeedDial: () => {
            if (!this.activeIsNewTab && this.activeUrl.length > 0) {
              this.shortcuts = ShortcutService.addShortcut(this.shortcuts, this.activeTitle || UrlHelper.formatDisplayHost(this.activeUrl), this.activeUrl);
              this.toast('已添加到主页快捷方式');
            }
          },
          onReload: () => this.reloadOrStop(),
          onOpenBookmarks: () => { this.activePanel = ActivePanelType.BOOKMARKS; },
          onOpenHistory: () => { this.activePanel = ActivePanelType.HISTORY; },
          onOpenDownloads: () => { this.showDownloads = true; },
          onOpenOfflinePages: () => { this.activePanel = ActivePanelType.OFFLINE; },
          onSaveOfflinePage: () => this.saveCurrentPageOffline(),
          onTranslatePage: () => this.translateCurrentPage(),
          onOpenFindInPage: () => { this.showFindBar = true; },
          onCopyUrl: () => this.copyText(this.activeUrl),
          onSharePage: () => this.sharePage(this.activeTitle, this.activeUrl),
          onOpenPerformanceCenter: () => { this.showPerformanceSheet = true; },
          onOpenSettings: () => { this.activePanel = ActivePanelType.SETTINGS; }
        })
      }

      // 8. Omnibox Editor
      if (this.showOmnibox) {
        OmniboxOverlay({
          palette: this.palette, toolbarPosition: this.settings.toolbarPosition, topAvoidHeight: this.topAvoidHeight, bottomAvoidHeight: this.bottomAvoidHeight,
          initialUrl: this.activeIsNewTab ? '' : this.activeUrl, currentTitle: this.activeIsNewTab ? '' : this.activeTitle,
          searchEngine: this.settings.searchEngine, bookmarks: this.bookmarks, history: this.history,
          onSubmit: (raw: string) => this.navigate(raw),
          onCopyUrl: (u: string) => this.copyText(u),
          onShareUrl: (title: string, u: string) => this.sharePage(title, u),
          onDismiss: () => { this.showOmnibox = false; }
        })
      }

      // 9. Tab Switcher Grid
      if (this.showTabSwitcher) {
        TabSwitcherOverlay({
          palette: this.palette, topAvoidHeight: this.topAvoidHeight, bottomAvoidHeight: this.bottomAvoidHeight,
          tabs: this.tabs, recentlyClosedTabs: this.recentlyClosedTabs, activeTabId: this.activeTabId, showingIncognito: this.tabSwitcherIncognito,
          fabPositionMode: this.settings.fabPositionMode, detectedHand: this.detectedHand, detectionSource: this.gripSource,
          formFactor: this.screenFormFactor, isFoldExpanded: this.isFoldExpanded, layout: this.layout, uiRevision: this.uiRevision,
          onSelectTab: (id: string) => this.activateTab(id),
          onCloseTab: (id: string) => this.closeTab(id),
          onNewTab: (inc: boolean) => this.createTab('', inc, true),
          onCloseAllInGroup: (inc: boolean) => this.closeGroup(inc),
          onSwitchGroup: (inc: boolean) => { this.tabSwitcherIncognito = inc; },
          onChangeFabMode: (m: FabPositionMode) => {
            const n = cloneSettings(this.settings); n.fabPositionMode = m; this.updateSettings(n);
            this.toast(`新建按钮位置：${m === FabPositionMode.AUTO_GRIP ? '智能握持自适应' : (m === FabPositionMode.LEFT ? '固定左下角' : '固定右下角')}`);
          },
          onRestoreClosedTab: (item: RecentlyClosedTab) => this.restoreRecentlyClosed(item),
          onClearRecentlyClosed: () => { this.recentlyClosedTabs = []; this.toast('已清空最近关闭记录'); },
          onDismiss: () => { this.showTabSwitcher = false; }
        })
      }

      // 10. Downloads Overlay
      if (this.showDownloads) {
        DownloadsOverlay({
          palette: this.palette, topAvoidHeight: this.topAvoidHeight, bottomAvoidHeight: this.bottomAvoidHeight,
          downloads: this.downloads, usingSystemDownloadDir: this.usingSystemDownloadDir, downloadDirLabel: this.downloadDirLabel,
          onDismiss: () => { this.showDownloads = false; },
          onAuthorizeSystemDownloadDir: () => this.authorizeSystemDownloadDir(),
          onOpenFile: (rec: DownloadRecord) => {
            const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
            if (!ShareService.openLocalFile(ctx, rec.savePath, rec.mimeType)) {
              this.toast('文件不存在或系统暂无可打开此类型的应用');
            }
          },
          onShareFile: (rec: DownloadRecord) => {
            const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
            if (!ShareService.shareLocalFile(ctx, rec.savePath, rec.fileName)) {
              this.toast('文件不存在，无法分享');
            }
          },
          onCopyUrl: (u: string) => this.copyText(u),
          onPause: (g: string) => { this.downloadManager.pause(g); },
          onResume: (g: string) => this.resumeOrRetryDownload(g),
          onCancel: (g: string) => { this.downloadManager.cancel(g); },
          onDelete: (g: string, delFile: boolean) => {
            this.downloadManager.removeRecord(g, delFile);
            this.toast(delFile ? '已删除记录与本地文件' : '已移除下载记录');
          },
          onClearCompleted: () => { this.downloadManager.clearCompleted(); this.toast('已清除已完成的下载记录'); }
        })
      }

      // 11. Bookmarks / History / Offline / Settings Sheets
      if (this.activePanel !== ActivePanelType.NONE) {
        PanelsOverlay({
          palette: this.palette, panelType: this.activePanel, topAvoidHeight: this.topAvoidHeight, bottomAvoidHeight: this.bottomAvoidHeight,
          bookmarks: this.bookmarks, history: this.history, offlinePages: this.offlinePages, settings: this.settings,
          detectedHand: this.detectedHand, gripSource: this.gripSource, formFactor: this.screenFormFactor, layout: this.layout,
          onDismiss: () => { this.activePanel = ActivePanelType.NONE; },
          onOpenUrl: (u: string) => this.navigate(u),
          onOpenUrlInNewTab: (u: string) => this.createTab(u, false, true),
          onCopyUrl: (u: string) => this.copyText(u),
          onEditBookmark: (id: string, title: string, url: string) => {
            const resolved = UrlHelper.resolveInput(url, this.settings.searchEngine);
            const nextList: BookmarkItem[] = [];
            for (let i = 0; i < this.bookmarks.length; i++) {
              const b = this.bookmarks[i];
              nextList.push(b.id === id ? { id: b.id, title: title, url: resolved.length > 0 ? resolved : url, createdAt: b.createdAt } : b);
            }
            this.bookmarks = nextList;
            StorageService.saveBookmarks(this.bookmarks);
            this.toast('书签已更新');
          },
          onDeleteBookmark: (id: string) => { this.bookmarks = this.bookmarks.filter((b: BookmarkItem) => b.id !== id); StorageService.saveBookmarks(this.bookmarks); },
          onDeleteHistoryItem: (id: string) => { this.history = this.history.filter((h: HistoryItem) => h.id !== id); StorageService.saveHistory(this.history); },
          onClearHistory: (range: HistoryClearRange) => this.clearHistoryByRange(range),
          onOpenOfflinePage: (item: OfflinePageItem) => { this.createTab(`file://${item.filePath}`, false, true); },
          onDeleteOfflinePage: (id: string) => {
            const target = this.offlinePages.find((o: OfflinePageItem) => o.id === id);
            if (target) { OfflineArchiveService.deleteArchiveFile(target.filePath); }
            this.offlinePages = this.offlinePages.filter((o: OfflinePageItem) => o.id !== id);
            StorageService.saveOfflinePages(this.offlinePages);
            this.toast('已删除离线网页');
          },
          onClearCacheAndCookies: () => { KernelOptimizer.clearBrowsingCache(this.tabs, true); this.toast('已清除浏览缓存与 Cookie'); },
          onCopyUserAgent: (ua: string) => this.copyText(ua),
          onOpenPerformanceCenter: () => { this.showPerformanceSheet = true; },
          onOpenPrivacyPolicy: () => { this.showPrivacySheet = true; },
          onUpdateSettings: (next: BrowserSettings) => this.updateSettings(next)
        })
      }

      // 12. Performance Center
      if (this.showPerformanceSheet) {
        PerformanceSheet({
          palette: this.palette, snapshot: this.perfSnapshot(), bottomAvoidHeight: this.bottomAvoidHeight,
          onDismiss: () => { this.showPerformanceSheet = false; },
          onOptimizeMemory: () => {
            const n = KernelOptimizer.applyMemorySaver(this.tabs, this.activeTabId, true, 1);
            KernelOptimizer.syncTabActivity(this.tabs, this.activeTabId);
            this.syncState();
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
      // 13. Undo Close Tab Snackbar
      if (this.undoTabTitle.length > 0) {
        Stack({ alignContent: Alignment.Bottom }) {
          Row({ space: 10 }) {
            Text(`已关闭「${this.undoTabTitle}」`)
              .fontSize(13).fontColor(this.palette.textPrimary).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            Button('撤销').height(30).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
              .backgroundColor(this.palette.accentSoftBg).borderRadius(15).padding({ left: 14, right: 14 })
              .onClick(() => this.undoCloseTab())
          }
          .width('92%').constraintSize({ maxWidth: 440 }).height(46).padding({ left: 16, right: 10 })
          .borderRadius(23).backgroundColor(this.palette.surfaceElevated)
          .border({ width: 0.6, color: this.palette.divider })
          .shadow({ radius: 22, color: this.palette.shadowColor, offsetX: 0, offsetY: 6 })
          .margin({ bottom: this.showTabSwitcher ? 76 : (this.settings.toolbarPosition === ToolbarPosition.BOTTOM ? 72 : 16) })
          .transition(TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.FastOutSlowIn })
            .combine(TransitionEffect.translate({ y: 20 }).animation({ duration: 180, curve: Curve.FastOutSlowIn })))
        }.width('100%').height('100%').hitTestBehavior(HitTestMode.Transparent)
      }

      // 14. Chrome Long-Press Web Context Menu (Links & Images)
      if (this.showContextMenu) {
        WebContextMenuSheet({
          palette: this.palette, data: this.contextMenuData, bottomAvoidHeight: this.bottomAvoidHeight,
          onDismiss: () => this.dismissContextMenu(),
          onOpenForeground: (u: string) => this.createTab(u, this.activeIsIncognito, true),
          onOpenBackground: (u: string) => { this.createTab(u, this.activeIsIncognito, false); this.toast('已在后台新标签页打开'); },
          onOpenIncognito: (u: string) => this.createTab(u, true, true),
          onCopyUrl: (u: string) => this.copyText(u),
          onDownloadImage: (u: string) => {
            this.withCtrl((c: webview.WebviewController) => { c.startDownload(u); });
            this.toast('正在下载图片...');
          }
        })
      }

      // 15. Web JS Alert / Confirm / Prompt Dialog
      if (this.showJsDialog) {
        WebJsDialogOverlay({
          palette: this.palette, data: this.jsDialogData,
          onConfirm: (val: string) => this.resolveJsDialog(true, val),
          onCancel: () => this.resolveJsDialog(false, '')
        })
      }

      // 16. Chrome Long-Press Back/Forward History Stack Sheet
      if (this.showTabHistorySheet) {
        TabHistorySheet({
          palette: this.palette, title: this.tabHistoryTitle, entries: this.tabHistoryEntries, bottomAvoidHeight: this.bottomAvoidHeight,
          onSelectStep: (step: number) => this.withCtrl((c: webview.WebviewController) => { c.backOrForward(step); this.isToolbarVisible = true; }),
          onDismiss: () => { this.showTabHistorySheet = false; }
        })
      }

      // 17. Chrome Long-Press Tab Counter Quick Actions
      if (this.showTabQuickActions) {
        TabQuickActionSheet({
          palette: this.palette, bottomAvoidHeight: this.bottomAvoidHeight,
          onNewTab: () => this.createTab('', false, true),
          onNewIncognitoTab: () => this.createTab('', true, true),
          onCloseCurrentTab: () => { if (this.activeTabId.length > 0) { this.closeTab(this.activeTabId); } },
          onDismiss: () => { this.showTabQuickActions = false; }
        })
      }

      // 17.5 Web Permission Request Dialog (Transparent Grant / Deny)
      if (this.showPermissionDialog) {
        WebPermissionOverlay({
          palette: this.palette, data: this.permissionDialogData,
          onAllow: () => this.resolvePermissionRequest(true),
          onDeny: () => this.resolvePermissionRequest(false)
        })
      }

      // 18. Privacy Policy Consent (First Launch) & Viewable Policy Sheet
      if (!this.privacyAccepted || this.showPrivacySheet) {
        PrivacyDialog({
          palette: this.palette,
          isFirstLaunch: !this.privacyAccepted,
          onAgree: () => this.acceptPrivacyPolicy(),
          onDisagree: () => this.exitOnDisagree(),
          onDismiss: () => { this.showPrivacySheet = false; }
        })
      }
    }
    .width('100%').height('100%').backgroundColor(this.palette.pageBg)
    .onAreaChange((_o: Area, n: Area) => {
      const w = Number(n.width); const h = Number(n.height);
      if (!isNaN(w) && !isNaN(h) && w > 0 && h > 0) {
        this.vpW = w; this.vpH = h;
        this.gripService.updateViewportSize(w, h);
        const st = this.gripService.getState();
        this.screenFormFactor = st.formFactor;
        this.isFoldExpanded = st.isFoldExpanded;
        this.layout = resolveLayoutMetrics(w, h, st.formFactor);
      }
    })
    .onTouch((e: TouchEvent) => {
      if (e?.type === TouchType.Down && e.touches.length > 0 && this.vpW > 0 && this.vpH > 0) {
        this.gripService.recordTouchPoint(e.touches[0].x / this.vpW, e.touches[0].y / this.vpH);
      }
    })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
