import { webview } from '@kit.ArkWeb';
import { pasteboard } from '@kit.BasicServicesKit';
import { KeyboardAvoidMode, window } from '@kit.ArkUI';
import { common, OpenLinkOptions, Want } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import {
  AdBlockSubscription, BookmarkItem, BrowserSettings, BrowserTab, canCloseTab, cloneSettings, cloneWebDavConfig,
  createDefaultSettings, createDefaultWebDavConfig, evaluateRenderExitAction, getDefaultShortcuts,
  getSearchEngineLabel, HistoryItem, OfflinePageItem, OmniboxRecentEntry, partitionTabsForGroupClear,
  PersistedTabSnapshot, QuickShortcut, RecentlyClosedTab, RENDER_EXIT_LOOP_WINDOW_MS, RenderModeSetting,
  resolveSearchEngineOption, SearchEngineOption, shouldAutoCloseDownloadTab, tabMountKey, tabNeedsWebRecovery,
  ToolbarPosition, WebDavSyncConfig, WebDavTombstone
} from '../model/BrowserTypes';
import { ENABLE_MEDIA_SNIFFER } from 'BuildProfile';
import { AppConfig } from '../model/AppConfig';
import {
  BrowserViewportMetrics, classifyFormFactor, createDefaultLayoutMetrics, createDefaultWindowSafeInsets,
  LayoutMetrics, layoutMetricsEqual, resolveBrowserViewportMetrics, resolveLayoutMetrics,
  resolveSnackbarLayout, SnackbarLayoutMetrics, WindowSafeInsets
} from '../model/LayoutMetrics';
import {
  applySystemBarStyle, BrowserPalette, fastMotion, fireHaptic, fullPageTransition, getTodayStartMs,
  HAPTIC_LONG_PRESS, HAPTIC_THRESHOLD, HAPTIC_TICK, MOTION_MICRO, MOTION_SHEET, MOTION_STANDARD,
  resolvePalette, snackbarTransition, syncAppColorMode
} from '../theme/BrowserTheme';
import { I18n, tr, trLang } from '../theme/I18n';
import { GlassSurface, glassSurface } from '../theme/GlassMaterial';
import { KernelOptimizer } from '../engine/KernelOptimizer';
import { UserAgentManager } from '../engine/UserAgentManager';
import { UrlHelper } from '../engine/UrlHelper';
import { AdBlocker, AdBlockSummary, NavBlockReason } from '../engine/AdBlocker';
import { AdBlockRuleEngine, MOLLY_ADBLOCK_BRIDGE_NAME } from '../engine/AdBlockRuleEngine';
import { ResourceAccelerator } from '../engine/ResourceAccelerator';
import { DEFAULT_READER_FONT_PX, READER_EXIT_SIGNAL, ReaderModeEngine } from '../engine/ReaderModeEngine';
import { GestureController } from '../engine/GestureController';
import {
  LightweightMediaPlayer, MediaAnchorProbe, MediaPlayerAnchor, MediaSniffer, MediaSniffSheet, mediaSnifferText,
  MOLLY_MEDIA_BRIDGE_NAME, SniffedMediaItem
} from 'entry/ets/channel/MediaChannel';
import {
  BlockedPopupRecord, SitePermissionDecision, SitePermissionEntry, SitePermissionManager, SitePermissionType
} from '../engine/SitePermissionManager';
import { SystemPermissionCheckResult, SystemPermissionService } from '../services/SystemPermissionService';
import { StorageService } from '../services/StorageService';
import { ShortcutService } from '../services/ShortcutService';
import { ShareService } from '../services/ShareService';
import { BookmarkPortabilityService } from '../services/BookmarkPortabilityService';
import { WebDavSyncMode, WebDavSyncResult, WebDavSyncService } from '../services/WebDavSyncService';
import { OfflineArchiveService } from '../services/OfflineArchiveService';
import { TabPreviewCache } from '../services/TabPreviewCache';
import { FaviconService } from '../services/FaviconService';
import { DownloadManager, DownloadRecord } from '../services/DownloadManager';
import { AdBlockSubscriptionService, SubscriptionFetchResult } from '../services/AdBlockSubscriptionService';
import { GripAwarenessService, GripHand, GripState } from '../services/GripAwarenessService';
import { BrowserToolbar } from '../components/BrowserToolbar';
import { OmniboxOverlay } from '../components/OmniboxOverlay';
import { NewTabPage } from '../components/NewTabPage';
import { TabSwitcherOverlay } from '../components/TabSwitcherOverlay';
import { OverflowMenu } from '../components/OverflowMenu';
import { FindInPageBar } from '../components/FindInPageBar';
import { ActivePanelType, HistoryClearRange, PanelsOverlay } from '../components/PanelsOverlay';
import { DownloadsOverlay } from '../components/DownloadsOverlay';
import { SiteInfoSheet } from '../components/SiteInfoSheet';
import { AddShortcutSheet } from '../components/AddShortcutSheet';
import { AdBlockRulesSheet } from '../components/AdBlockRulesSheet';
import { BlockedPopupsSheet, SiteSettingsOverlay } from '../components/SiteSettingsOverlay';
import { WebDavSyncSheet } from '../components/WebDavSyncSheet';
import { PullToRefreshIndicator } from '../components/PullToRefreshIndicator';
import { MOLLY_PTR_BRIDGE_NAME, PullRefreshGuard } from '../engine/PullRefreshGuard';
import { MOLLY_THEME_COLOR_BRIDGE, StatusBarColorEngine } from '../engine/StatusBarColorEngine';
import { PrivacyDialog } from '../components/PrivacyDialog';
import { EmptyStateView } from '../components/OverlayPrimitives';
import {
  TabHistoryEntry, TabHistorySheet, TabQuickActionSheet, WebContextMenuData, WebContextMenuSheet,
  WebJsDialogData, WebJsDialogOverlay, WebPermissionDialogData, WebPermissionOverlay
} from '../components/WebContextMenu';

interface UndoPayload { message: string; actionLabel: string; restore: () => void; isDestructive: boolean; }
interface NamedUrlItem { id: string; title: string; url: string; }
interface PendingWebPermission {
  kind: 'resource' | 'geolocation' | 'screen_capture';
  tabId: string;
  isIncognito: boolean;
  origin: string;
  types: SitePermissionType[];
  rawResources: string[];
  permReq?: PermissionRequest;
  geoHandler?: JsGeolocation;
  geoOrigin?: string;
  screenHandler?: ScreenCaptureHandler;
}
interface WebReportBridgeProxy { report: (payload: string) => void; }
const DEEP_PULL_DEADZONE_VP = 28;
const DEEP_PULL_THRESHOLD_VP = 152;
const DEEP_PULL_MAX_VP = 260;

@Component
struct PassThroughLayer {
  @Prop alignContent: Alignment = Alignment.Bottom;
  @Prop hitMode: HitTestMode = HitTestMode.None;
  @BuilderParam content: () => void;
  build() { Stack({ alignContent: this.alignContent }) { this.content() }.width('100%').height('100%').hitTestBehavior(this.hitMode) }
}

interface AppLinkFallbackRecord {
  host: string;
  url: string;
  expiresAt: number;
}

@Entry
@Component
struct Index {
  @StorageProp('systemDarkMode') @Watch('onThemeChange') systemDarkMode: boolean = false;
  @StorageProp('reducedMotion') reducedMotion: boolean = false;
  @StorageProp('appInForeground') @Watch('onForegroundChange') appInForeground: boolean = true;
  @StorageProp('appIsZh') @Watch('onLocaleChanged') isZh: boolean = I18n.isZh();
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

  @State @Watch('syncViewport') activeIsNewTab: boolean = true; @State activeUrl: string = ''; @State activeTitle: string = tr('新标签页', 'New Tab');
  @State activeIsIncognito: boolean = false; @State activeIsLoading: boolean = false; @State activeProgress: number = 0;
  @State activeCanGoBack: boolean = false; @State activeCanGoForward: boolean = false; @State activeIsDesktopMode: boolean = false;
  @State activeIsReaderMode: boolean = false; @State activeIsMuted: boolean = false; @State activeIsLocked: boolean = false; @State activeBlockedCount: number = 0; @State activeAiHiddenCount: number = 0;
  @State activeBlockedPopupCount: number = 0;
  @State activeBlockedPopups: BlockedPopupRecord[] = [];
  @State activeSitePermissions: SitePermissionEntry[] = [];
  @State activeSiteOverrideCount: number = 0;
  @State activeSitePopupDecision: SitePermissionDecision | null = null;
  @State sitePermissionRevision: number = 0;
  @State totalSitePermissionOverrides: number = 0;
  @State @Watch('syncSystemStatusBar') showSiteSettingsOverlay: boolean = false;
  @State siteSettingsInitialOrigin: string = '';
  @State siteSettingsInitialPerm: SitePermissionType | '' = '';
  @State showBlockedPopupsSheet: boolean = false;
  @State activeLoadError: string = ''; @State activeGroupTabCount: number = 1;

  @State @Watch('syncViewport') isToolbarVisible: boolean = true; @State isToolbarCollapsed: boolean = false; @State @Watch('syncSystemStatusBar') showOmnibox: boolean = false; @State @Watch('syncSystemStatusBar') showTabSwitcher: boolean = false;
  @State tabSwitcherIncognito: boolean = false; @State showOverflowMenu: boolean = false; @State @Watch('syncViewport') showFindBar: boolean = false;
  @State showSiteInfo: boolean = false; @State @Watch('syncSystemStatusBar') showDownloads: boolean = false;
  @State showAddShortcutSheet: boolean = false;
  @State @Watch('syncSystemStatusBar') showAdBlockRulesSheet: boolean = false;
  @State @Watch('syncSystemStatusBar') showWebDavSyncSheet: boolean = false;
  @State webDavConfig: WebDavSyncConfig = createDefaultWebDavConfig();
  @State webDavSyncing: boolean = false;
  @State adBlockRevision: number = 0;
  @State adBlockSummary: AdBlockSummary = AdBlocker.getSummary();
  @State adBlockCustomRules: string[] = [];
  @State adBlockSubscriptions: AdBlockSubscription[] = [];
  @State adBlockWhitelist: string[] = [];
  @State updatingSubIds: string[] = [];
  @State @Watch('syncViewport') isElementPickerActive: boolean = false;
  @State showMediaSniffSheet: boolean = false;
  @State activeSniffedMediaCount: number = 0;
  @State activeSniffedItems: SniffedMediaItem[] = [];
  @State @Watch('syncSystemStatusBar') activePlayingMedia: SniffedMediaItem | null = null;
  @State activePlayingHeaderCandidates: Array<Record<string, string>> = [];
  @State @Watch('syncSystemStatusBar') isMediaPlayerMini: boolean = false;
  @State isMediaPlayerFullscreen: boolean = false;
  @State @Watch('syncSystemStatusBar') mediaPlayerAnchor: MediaPlayerAnchor | null = null;
  @State @Watch('syncSystemStatusBar') showPrivacySheet: boolean = false; @State @Watch('syncSystemStatusBar') privacyAccepted: boolean = false; @State @Watch('syncSystemStatusBar') activePanel: ActivePanelType = ActivePanelType.NONE;
  @State showContextMenu: boolean = false; @State contextMenuData: WebContextMenuData = { linkUrl: '', imageUrl: '', linkText: '' };
  @State showJsDialog: boolean = false; @State jsDialogSeq: number = 0; @State jsDialogData: WebJsDialogData = { kind: 'alert', url: '', message: '', defaultValue: '' };
  @State showTabHistorySheet: boolean = false; @State tabHistoryTitle: string = tr('返回历史', 'Back History'); @State tabHistoryEntries: TabHistoryEntry[] = [];
  @State showTabQuickActions: boolean = false; @State showPermissionDialog: boolean = false; @State permissionDialogSeq: number = 0;
  @State permissionDialogData: WebPermissionDialogData = {
    origin: '', resourceDesc: '', canRememberAllow: true, isIncognito: false, isSecure: true, queueTotal: 1
  }; @State undoBannerText: string = ''; @State undoActionLabel: string = tr('撤销', 'Undo'); @State undoLockedHand: GripHand = 'right';

  @State findActiveOrdinal: number = 0; @State findTotalMatches: number = 0; @State findSearchDone: boolean = true;
  @State bookmarks: BookmarkItem[] = []; @State history: HistoryItem[] = []; @State offlinePages: OfflinePageItem[] = [];
  @State omniboxRecent: OmniboxRecentEntry[] = [];
  @State bookmarkPortingMode: '' | 'import' | 'export' = '';
  @State recentlyClosedTabs: RecentlyClosedTab[] = []; @State shortcuts: QuickShortcut[] = getDefaultShortcuts();
  @State downloads: DownloadRecord[] = []; @State activeDownloadCount: number = 0;
  @State usingSystemDownloadDir: boolean = false; @State downloadDirLabel: string = tr('系统「下载」目录', 'System Downloads');
  @State @Watch('syncViewport') isFullScreenVideo: boolean = false;
  @State detectedHand: GripHand = 'right';
  @State @Watch('syncViewport') layout: LayoutMetrics = createDefaultLayoutMetrics();
  @State viewport: BrowserViewportMetrics = resolveBrowserViewportMetrics(
    createDefaultLayoutMetrics(), createDefaultWindowSafeInsets(), ToolbarPosition.BOTTOM, true, true, true, false, false
  );
  @State isPageScrolled: boolean = false;
  @State activePageThemeColor: string = '';
  @State activePageThemeNativeDark: boolean = false;
  @State pullDistanceVp: number = 0; @State isPullRefreshing: boolean = false; @State showScrollTopFab: boolean = false;
  @State tabAddedPulseSeq: number = 0;

  private fullScreenHandler: FullScreenExitHandler | null = null;
  private contextMenuResult: WebContextMenuResult | null = null;
  private jsDialogResult: JsResult | null = null;
  private jsDialogTabId: string = '';
  private activePermItem: PendingWebPermission | null = null;
  private permissionQueue: PendingWebPermission[] = [];
  private pendingUndo: UndoPayload | null = null;
  private downloadManager: DownloadManager = new DownloadManager();
  private gripService: GripAwarenessService = new GripAwarenessService();
  private backHandlers: Map<string, () => boolean> = new Map<string, () => boolean>();
  private cachedWin: window.Window | null = null;
  private lastSystemBarKey: string = '';
  private pullEligible: boolean = false; private pullHapticFired: boolean = false;
  private webPtrTouchDecision: 'pending' | 'allow' | 'deny' = 'pending';
  private undoTimerId: number = -1; private pullTimerId: number = -1; private blockedTimerId: number = -1;
  private previewTimerId: number = -1; private hydrateTimerId: number = -1; private mediaSyncTimerId: number = -1;
  private webSelectionPulseTimerId: number = -1; private refreshWatchdogTimerId: number = -1;
  private webDavDebounceTimerId: number = -1;
  private bookmarkTombstones: WebDavTombstone[] = [];
  private bookmarkMutationSeq: number = 0;
  private webDavLocalDirty: boolean = false;
  private webDavPendingResync: boolean = false;
  private webDavGeneration: number = 0;
  private refreshWatchdogTabId: string = '';
  private findTabId: string = '';
  private findKeyword: string = '';
  private mountedWebKeys: string[] = [];
  private tabMountTimestamps: Map<string, number> = new Map<string, number>();
  private themeColorTimerId: number = -1; private themeLateTimerId: number = -1; private themeScrollTimerId: number = -1;
  private activePlayingTabId: string = ''; private activePlayingIsIncognito: boolean = false;
  private hasPageAnchor: boolean = false;
  private mediaAnchorSyncTimerId: number = -1;
  private webAreaX: number = 0; private webAreaY: number = 0; private webAreaW: number = 0; private webAreaH: number = 0;
  private boundMediaControllers: WeakSet<webview.WebviewController> = new WeakSet<webview.WebviewController>();
  private boundAdBlockControllers: WeakSet<webview.WebviewController> = new WeakSet<webview.WebviewController>();
  private boundPtrControllers: WeakSet<webview.WebviewController> = new WeakSet<webview.WebviewController>();
  private boundThemeColorControllers: WeakSet<webview.WebviewController> = new WeakSet<webview.WebviewController>();
  private aiDomInjectSeq: Map<string, number> = new Map<string, number>();
  private aiDomInjectInFlightKey: Map<string, string> = new Map<string, string>();
  private appLinkFallbackByTab: Map<string, AppLinkFallbackRecord> = new Map<string, AppLinkFallbackRecord>();
  private appLinkOpenSeq: number = 0;
  private livePtrBridgeTabs: Set<string> = new Set<string>();
  private liveThemeBridgeTabs: Set<string> = new Set<string>();
  private lastThemeScrollSampleAt: number = 0;
  private ptrPullGestureSeq: number = 0;
  private cachedDocStartNormal: Array<ScriptItem> = [];
  private cachedDocStartNormalKey: string = '';
  private cachedDocStartNormalAbRef: Array<ScriptItem> | null = null;
  private cachedDocStartIncognito: Array<ScriptItem> = [];
  private cachedDocStartIncognitoKey: string = '';
  private cachedDocStartIncognitoAbRef: Array<ScriptItem> | null = null;
  private streamDownloadStates: Map<string, string> = new Map<string, string>();
  private vpW: number = 380; private vpH: number = 800; private touchAreaW: number = 380; private touchAreaH: number = 800;
  private isToolbarManuallyCollapsed: boolean = false;
  private lastScrollY: number = 0; private scrollAccum: number = 0; private scrollTopAccum: number = 0; private scrollTopSuppressUntil: number = 0;
  private scrollFreezeUntil: number = 0;
  private tabSeq: number = 1; private loaded: boolean = false; private secondaryHydrated: boolean = false;
  private adBlockerReady: boolean = false; private webMountReady: boolean = false; private firstAppearDone: boolean = false;
  private isPageDisposed: boolean = false;

  aboutToAppear(): void {
    try { this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE); } catch (_ke) {}
    this.onWindowMetricsChange();
    this.loadData();
    if (this.tabs.length === 0) { this.createTab('', false, true); }
    this.consumeIncoming();
    if (this.openDownloadsRequest > 0) { this.openDownloads(); }
    this.syncGripRunning(); this.refreshPalette(); this.syncViewport();
    this.firstAppearDone = true;
  }

  aboutToDisappear(): void {
    this.isPageDisposed = true;
    if (this.isFullScreenVideo || this.isMediaPlayerFullscreen) { this.setFullScreenWindowMode(false); }
    this.gripService.stop(); this.clearTimers(); this.dismissContextMenu();
    this.resolveJsDialog(false, '', false); this.clearAllPendingPermissions(); this.persistSession();
    for (let i = 0; i < this.tabs.length; i++) { this.detachAllWebBridges(this.tabs[i]); }
    this.downloadManager.shutdown();
    WebDavSyncService.cancelActive();
    this.cachedWin = null;
    this.backHandlers.clear();
    this.aiDomInjectSeq.clear();
    this.aiDomInjectInFlightKey.clear();
    this.appLinkOpenSeq++;
    this.appLinkFallbackByTab.clear();
    TabPreviewCache.clearAll(); StorageService.flushNow();
  }

  onPageShow(): void {
    if (this.firstAppearDone && this.privacyAccepted) {
      KernelOptimizer.onAppForeground();
      this.recoverActiveTabOnForeground();
    }
  }

  onStorageReady(): void { this.loadData(); }
  onThemeChange(): void { this.refreshPalette(); }
  onIncomingUrl(): void { this.consumeIncoming(); }
  onOpenDownloadsRequest(): void { if (this.openDownloadsRequest > 0) { this.openDownloads(); } }
  onForegroundChange(): void {
    if (this.appInForeground) {
      if (!this.privacyAccepted) { return; }
      this.syncGripRunning();
      KernelOptimizer.onAppForeground();
      this.recoverActiveTabOnForeground();
      this.maybeTriggerSilentWebDavCheck();
    } else {
      this.clearRefreshWatchdog();
      this.gripService.stop(); this.persistSession(); StorageService.flushNow();
    }
  }

  private registerBack(key: string, handler: (() => boolean) | undefined): void {
    if (handler) { this.backHandlers.set(key, handler); } else { this.backHandlers.delete(key); }
  }
  private runBack(key: string): boolean { const h = this.backHandlers.get(key); return h !== undefined && h(); }

  onBackPress(): boolean {
    if (!this.privacyAccepted) { return true; }
    if (this.showPrivacySheet) { this.showPrivacySheet = false; return true; }
    if (this.showPermissionDialog) { this.resolveActivePermission('deny'); return true; }
    if (this.showJsDialog) { this.resolveJsDialog(false, '', false); return true; }
    if (this.showContextMenu) { this.dismissContextMenu(); return true; }
    if (this.showBlockedPopupsSheet) { this.showBlockedPopupsSheet = false; return true; }
    if (this.showTabQuickActions) { this.showTabQuickActions = false; return true; }
    if (this.showTabHistorySheet) { this.showTabHistorySheet = false; return true; }
    if (this.showAddShortcutSheet) { this.showAddShortcutSheet = false; return true; }
    if (this.activePlayingMedia !== null && this.runBack('mediaPlayer')) { return true; }
    if (this.showMediaSniffSheet) { this.showMediaSniffSheet = false; return true; }
    if (this.showWebDavSyncSheet) { if (this.runBack('webDavSync')) { return true; } this.dismissWebDavSyncSheet(); return true; }
    if (this.showSiteSettingsOverlay) { if (this.runBack('siteSettings')) { return true; } this.showSiteSettingsOverlay = false; return true; }
    if (this.showAdBlockRulesSheet) { if (this.runBack('adBlockRules')) { return true; } this.showAdBlockRulesSheet = false; return true; }
    if (this.activePanel !== ActivePanelType.NONE) { if (this.runBack('panels')) { return true; } this.activePanel = ActivePanelType.NONE; return true; }
    if (this.showDownloads) { if (this.runBack('downloads')) { return true; } this.showDownloads = false; return true; }
    if (this.showTabSwitcher) { if (this.runBack('tabSwitcher')) { return true; } this.showTabSwitcher = false; return true; }
    if (this.showOmnibox) { if (this.runBack('omnibox')) { return true; } this.dismissOmnibox(); return true; }
    if (this.showOverflowMenu) { this.showOverflowMenu = false; return true; }
    if (this.showSiteInfo) { if (this.runBack('siteInfo')) { return true; } this.showSiteInfo = false; return true; }
    if (this.isElementPickerActive) { this.closeElementPicker(); return true; }
    if (this.showFindBar) { this.closeFind(); return true; }
    if (this.isFullScreenVideo && this.fullScreenHandler !== null) { this.fullScreenHandler.exitFullScreen(); return true; }
    if (this.activeIsNewTab && this.runBack('ntp')) { return true; }
    const active = this.activeTab();
    if (active !== null && !active.isNewTab && active.isReaderMode && active.isControllerAttached) { this.toggleReader(); return true; }
    if (active !== null && !active.isNewTab && active.canGoBack && active.isControllerAttached) {
      active.lastBrowserNavAt = Date.now();
      this.withCtrl((c: webview.WebviewController) => { c.backward(); this.isToolbarVisible = true; this.isToolbarCollapsed = false; this.isToolbarManuallyCollapsed = false; }); return true;
    }
    return false;
  }

  private isMediaPlayerAnchored(): boolean { return this.mediaPlayerAnchor !== null && !this.isMediaPlayerFullscreen; }
  private hasBlockingOverlay(): boolean {
    return this.hasFullScreenOverlay() || this.showOverflowMenu || this.showSiteInfo ||
      this.showBlockedPopupsSheet || this.showAddShortcutSheet ||
      this.showWebDavSyncSheet ||
      this.showMediaSniffSheet || (this.activePlayingMedia !== null && !this.isMediaPlayerMini && !this.isMediaPlayerAnchored()) ||
      this.showContextMenu || this.showJsDialog || this.showTabHistorySheet ||
      this.showTabQuickActions || this.showPermissionDialog;
  }
  private hostContext(): common.UIAbilityContext | undefined {
    try { return this.getUIContext().getHostContext() as common.UIAbilityContext | undefined; } catch (_e) { return undefined; }
  }
  private withMainWindow(fn: (win: window.Window) => void): void {
    if (this.cachedWin !== null) { fn(this.cachedWin); return; }
    const ctx = this.hostContext(); if (!ctx) { return; }
    window.getLastWindow(ctx).then((win: window.Window) => { this.cachedWin = win; fn(win); }).catch(() => {});
  }
  private filesBaseDir(): string {
    return this.hostContext()?.filesDir || '/data/storage/el2/base/haps/entry/files';
  }
  private appSubDir(sub: string): string { return `${this.filesBaseDir()}/${sub}`; }
  private patchSettings(mutator: (draft: BrowserSettings) => void): void {
    const next = cloneSettings(this.settings); mutator(next); this.updateSettings(next);
  }
  private makeTab(url: string, incognito: boolean, desktop: boolean, title: string = '', isLocked: boolean = false): BrowserTab {
    const tab = new BrowserTab(`tab_${Date.now()}_${this.tabSeq++}`, url, incognito, desktop);
    if (title.length > 0) { tab.title = title; }
    tab.isLocked = isLocked;
    return tab;
  }
  private syncViewport(): void {
    this.viewport = resolveBrowserViewportMetrics(
      this.layout, this.windowSafeInsets, this.settings.toolbarPosition, this.settings.autoHideToolbar,
      this.isToolbarVisible, this.activeIsNewTab, this.isFullScreenVideo, this.showFindBar,
      this.settings.sideFloatingToolbar, this.isElementPickerActive
    );
    if ((this.viewport.effectiveToolbarPosition !== ToolbarPosition.BOTTOM || this.activeIsNewTab || this.showFindBar || this.isElementPickerActive)
      && (this.isToolbarCollapsed || this.isToolbarManuallyCollapsed)) {
      this.isToolbarCollapsed = false;
      this.isToolbarManuallyCollapsed = false;
    }
    this.syncSystemStatusBar();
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
  }
  private clearThemeSampleTimers(): void {
    if (this.themeColorTimerId !== -1) { clearTimeout(this.themeColorTimerId); this.themeColorTimerId = -1; }
    if (this.themeLateTimerId !== -1) { clearTimeout(this.themeLateTimerId); this.themeLateTimerId = -1; }
    if (this.themeScrollTimerId !== -1) { clearTimeout(this.themeScrollTimerId); this.themeScrollTimerId = -1; }
  }
  private clearTimers(): void {
    if (this.pullTimerId !== -1) { clearTimeout(this.pullTimerId); this.pullTimerId = -1; }
    if (this.blockedTimerId !== -1) { clearTimeout(this.blockedTimerId); this.blockedTimerId = -1; }
    if (this.undoTimerId !== -1) { clearTimeout(this.undoTimerId); this.undoTimerId = -1; }
    if (this.previewTimerId !== -1) { clearTimeout(this.previewTimerId); this.previewTimerId = -1; }
    if (this.hydrateTimerId !== -1) { clearTimeout(this.hydrateTimerId); this.hydrateTimerId = -1; }
    if (this.mediaSyncTimerId !== -1) { clearTimeout(this.mediaSyncTimerId); this.mediaSyncTimerId = -1; }
    if (this.mediaAnchorSyncTimerId !== -1) { clearTimeout(this.mediaAnchorSyncTimerId); this.mediaAnchorSyncTimerId = -1; }
    if (this.webSelectionPulseTimerId !== -1) { clearTimeout(this.webSelectionPulseTimerId); this.webSelectionPulseTimerId = -1; }
    if (this.webDavDebounceTimerId !== -1) { clearTimeout(this.webDavDebounceTimerId); this.webDavDebounceTimerId = -1; }
    this.clearRefreshWatchdog();
    this.clearThemeSampleTimers();
  }
  private showUndo(
    message: string,
    restore: () => void,
    actionLabel: string = tr('撤销', 'Undo'),
    durationMs: number = 4500,
    isDestructive: boolean = true
  ): void {
    // Never let non-destructive notices overwrite an active destructive undo (tab close / deletion)
    if (!isDestructive && this.pendingUndo !== null && this.pendingUndo.isDestructive) {
      return;
    }
    this.pendingUndo = { message, actionLabel, restore, isDestructive };
    this.undoLockedHand = this.effectiveHand();
    this.undoBannerText = message;
    this.undoActionLabel = actionLabel;
    if (this.undoTimerId !== -1) { clearTimeout(this.undoTimerId); }
    this.undoTimerId = setTimeout(() => { this.undoTimerId = -1; this.undoBannerText = ''; this.undoActionLabel = tr('撤销', 'Undo'); this.pendingUndo = null; }, durationMs);
  }
  private triggerUndo(): void {
    const action = this.pendingUndo; this.pendingUndo = null; this.undoBannerText = ''; this.undoActionLabel = tr('撤销', 'Undo');
    if (this.undoTimerId !== -1) { clearTimeout(this.undoTimerId); this.undoTimerId = -1; }
    if (action !== null) { action.restore(); }
  }
  private bumpUiRevisionIfNeeded(): void { if (this.showTabSwitcher) { this.uiRevision++; } }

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
  /**
   * Dismisses ArkWeb's native text-selection handles & floating system menu (复制/全选/翻译/问问小艺)
   * so they never bleed through above menus, settings, or overlays.
   */
  private restoreActiveWebIfNeeded(): void {
    const active = this.activeTab();
    if (active !== null && !active.isNewTab && !active.isSleeping && active.isControllerAttached && active.isWebActive === false) {
      try { active.controller.onActive(); active.isWebActive = true; } catch (_e) {}
    }
  }

  private clearActiveWebSelection(deferReactivate: boolean = false): void {
    try { this.getUIContext().getFocusController().clearFocus(); } catch (_e) {}
    const active = this.activeTab();
    if (active === null || active.isNewTab || active.isSleeping || !active.isControllerAttached) { return; }
    try {
      active.controller.runJavaScript(
        '(function(){try{var s=window.getSelection&&window.getSelection();if(s&&s.removeAllRanges){s.removeAllRanges();}var ae=document.activeElement;if(ae&&ae.blur){ae.blur();}var fs=document.querySelectorAll("iframe");for(var i=0;i<fs.length;i++){try{var w=fs[i].contentWindow;var fsel=w&&w.getSelection&&w.getSelection();if(fsel&&fsel.removeAllRanges){fsel.removeAllRanges();}}catch(_e){}}}catch(_e){}})()'
      ).catch(() => {});
    } catch (_e) {}
    // Pulse onInactive to tear down Chromium's native TouchSelectionController & floating handles immediately
    try {
      const targetTab = active;
      targetTab.controller.onInactive();
      targetTab.isWebActive = false;
      if (this.webSelectionPulseTimerId !== -1) { clearTimeout(this.webSelectionPulseTimerId); this.webSelectionPulseTimerId = -1; }
      if (!deferReactivate) {
        this.webSelectionPulseTimerId = setTimeout(() => {
          this.webSelectionPulseTimerId = -1;
          if (!this.showOmnibox && targetTab.id === this.activeTabId &&
            !targetTab.isNewTab && !targetTab.isSleeping && targetTab.isControllerAttached) {
            try { targetTab.controller.onActive(); targetTab.isWebActive = true; } catch (_err) {}
          }
        }, 45);
      }
    } catch (_e) {}
  }

  private prepareOverlay(hydrateSecondary: boolean = false, deferReactivate: boolean = false): void {
    if (this.isToolbarCollapsed || this.isToolbarManuallyCollapsed) {
      this.isToolbarCollapsed = false;
      this.isToolbarManuallyCollapsed = false;
    }
    if (hydrateSecondary) { this.ensureSecondaryHydrated(); }
    this.clearActiveWebSelection(deferReactivate);
  }
  private dismissTabScopedOverlays(keepTabSwitcher: boolean = false, keepBlockedPopupsSheet: boolean = false): void {
    if (!keepTabSwitcher) { this.showTabSwitcher = false; }
    if (this.showFindBar) { this.closeFind(); }
    this.showSiteInfo = false; this.showMediaSniffSheet = false;
    if (!keepBlockedPopupsSheet) { this.showBlockedPopupsSheet = false; }
  }
  private cancelPullGesture(): void {
    this.pullEligible = false; this.pullHapticFired = false;
    if (this.pullDistanceVp !== 0) { this.pullDistanceVp = 0; }
  }
  private openOmnibox(): void { this.prepareOverlay(true, true); this.showOmnibox = true; }
  private dismissOmnibox(): void { this.showOmnibox = false; this.restoreActiveWebIfNeeded(); }
  private openDownloads(): void { this.prepareOverlay(true); this.showDownloads = true; }
  private openPanel(panel: ActivePanelType): void {
    this.prepareOverlay(true);
    this.activePanel = panel;
    if (panel === ActivePanelType.BOOKMARKS) { this.maybeTriggerSilentWebDavCheck(); }
  }
  private openWebDavSyncSheet(): void {
    this.ensureSecondaryHydrated();
    this.clearActiveWebSelection();
    try { this.getUIContext().getFocusController().clearFocus(); } catch (_e) {}
    this.showWebDavSyncSheet = true;
  }
  private openTabSwitcher(): void {
    this.prepareOverlay();
    this.captureTabPreview(this.activeTab(), false);
    this.tabSwitcherIncognito = this.activeIsIncognito; this.uiRevision++; this.showTabSwitcher = true;
    // Defer background tab snapshots until after the tab-switcher entrance animation settles
    if (this.previewTimerId !== -1) { clearTimeout(this.previewTimerId); }
    this.previewTimerId = setTimeout(() => {
      this.previewTimerId = -1;
      if (!this.showTabSwitcher) { return; }
      for (let i = 0; i < this.mountedWebTabs.length; i++) {
        const t = this.mountedWebTabs[i];
        if (t.id !== this.activeTabId && !t.isIncognito && !TabPreviewCache.hasPreview(t.id)) { this.captureTabPreview(t, true); }
      }
    }, 220);
  }

  private syncSitePermissionUiState(bumpRevision: boolean = true, forceHydrateLists: boolean = false): void {
    if (bumpRevision) { this.sitePermissionRevision++; }
    this.totalSitePermissionOverrides = SitePermissionManager.getTotalOverrideCount();
    const active = this.activeTab();
    if (active === null || active.isNewTab || active.url.length === 0) {
      this.activeBlockedPopupCount = 0;
      if (this.activeBlockedPopups.length > 0) { this.activeBlockedPopups = []; }
      if (this.activeSitePermissions.length > 0) { this.activeSitePermissions = []; }
      this.activeSiteOverrideCount = 0;
      this.activeSitePopupDecision = null;
      return;
    }
    const popupCount = SitePermissionManager.getBlockedPopupCount(active.id);
    active.blockedPopupCount = popupCount;
    this.activeBlockedPopupCount = popupCount;
    this.activeSiteOverrideCount = SitePermissionManager.getOriginOverrideCount(active.url, active.isIncognito);
    this.activeSitePopupDecision = SitePermissionManager.getSiteOverride(active.url, 'popups', active.isIncognito);
    if (forceHydrateLists || this.showSiteInfo || this.showBlockedPopupsSheet) {
      this.activeBlockedPopups = SitePermissionManager.getBlockedPopups(active.id);
      this.activeSitePermissions = SitePermissionManager.getRelevantPermissionsForTab(active.id, active.url, active.isIncognito);
    }
  }

  private denyPendingPermission(item: PendingWebPermission): void {
    try {
      if (item.kind === 'resource' && item.permReq) { item.permReq.deny(); }
      else if (item.kind === 'geolocation' && item.geoHandler) { item.geoHandler.invoke(item.geoOrigin || item.origin, false, false); }
      else if (item.kind === 'screen_capture' && item.screenHandler) { item.screenHandler.deny(); }
    } catch (_e) {}
  }

  private grantPendingPermission(item: PendingWebPermission): void {
    try {
      if (item.kind === 'resource' && item.permReq) { item.permReq.grant(item.rawResources); }
      else if (item.kind === 'geolocation' && item.geoHandler) { item.geoHandler.invoke(item.geoOrigin || item.origin, true, false); }
      else if (item.kind === 'screen_capture' && item.screenHandler) {
        item.screenHandler.grant({ captureMode: WebCaptureMode.HOME_SCREEN });
      }
    } catch (_e) {}
  }

  private clearAllPendingPermissions(): void {
    if (this.activePermItem !== null) {
      this.denyPendingPermission(this.activePermItem);
      this.activePermItem = null;
    }
    while (this.permissionQueue.length > 0) {
      const next = this.permissionQueue.shift();
      if (next) { this.denyPendingPermission(next); }
    }
    this.showPermissionDialog = false;
  }

  private cancelPendingPermissionsForTab(tabId: string): void {
    if (!tabId) { return; }
    const remaining: PendingWebPermission[] = [];
    for (let i = 0; i < this.permissionQueue.length; i++) {
      const q = this.permissionQueue[i];
      if (q.tabId === tabId) { this.denyPendingPermission(q); }
      else { remaining.push(q); }
    }
    this.permissionQueue = remaining;
    if (this.activePermItem !== null && this.activePermItem.tabId === tabId) {
      this.denyPendingPermission(this.activePermItem);
      this.activePermItem = null;
      this.showPermissionDialog = false;
      this.presentNextPermission();
    }
  }

  private handleSystemPermissionDenied(item: PendingWebPermission, res: SystemPermissionCheckResult, fallbackToast: string): void {
    this.denyPendingPermission(item);
    const desc = SitePermissionManager.describePermissionTypes(item.types);
    if (res.permanentlyDenied && res.deniedPermissions.length > 0) {
      const perms = res.deniedPermissions.slice();
      this.showUndo(tr(`系统未授予${desc}权限`, `System ${desc} permission not granted`), () => {
        SystemPermissionService.requestPermissionInSettings(this.hostContext() ?? null, perms);
      }, tr('去开启', 'Settings'), 4500, false);
    } else {
      this.toast(fallbackToast.replace('{desc}', desc));
    }
  }

  private enqueuePermissionRequest(item: PendingWebPermission): void {
    const decision = item.kind === 'screen_capture'
      ? (SitePermissionManager.resolveDecision(item.origin, 'screen_capture', item.isIncognito) === 'block' ? 'block' : 'ask')
      : SitePermissionManager.resolveMultiDecision(item.origin, item.types, item.isIncognito);

    if (decision === 'block') {
      for (let i = 0; i < item.types.length; i++) { SitePermissionManager.markTabPermissionObserved(item.tabId, item.types[i], 'block'); }
      this.denyPendingPermission(item);
      if (item.tabId === this.activeTabId) { this.syncSitePermissionUiState(false); }
      return;
    }

    if (decision === 'allow' && item.kind !== 'screen_capture') {
      SystemPermissionService.ensureSystemPermissions(this.hostContext() ?? null, item.types).then((res: SystemPermissionCheckResult) => {
        if (res.granted) {
          for (let i = 0; i < item.types.length; i++) { SitePermissionManager.markTabPermissionObserved(item.tabId, item.types[i], 'allow'); }
          this.grantPendingPermission(item);
        } else {
          this.handleSystemPermissionDenied(item, res, tr('需要系统{desc}权限才能使用此功能', 'System {desc} permission is required'));
        }
        if (item.tabId === this.activeTabId) { this.syncSitePermissionUiState(false); }
      });
      return;
    }

    // Only prompt interactively for active tab (background tabs denied safely)
    if (item.tabId !== this.activeTabId) { this.denyPendingPermission(item); return; }
    this.permissionQueue.push(item);
    if (this.activePermItem === null) {
      this.presentNextPermission();
    } else {
      const d = this.permissionDialogData;
      this.permissionDialogData = {
        origin: d.origin, resourceDesc: d.resourceDesc, canRememberAllow: d.canRememberAllow,
        isIncognito: d.isIncognito, isSecure: d.isSecure, queueTotal: this.permissionQueue.length + 1
      };
    }
  }

  private presentNextPermission(): void {
    while (this.permissionQueue.length > 0) {
      const next = this.permissionQueue.shift();
      if (!next) { continue; }
      if (next.tabId !== this.activeTabId) {
        this.denyPendingPermission(next);
        continue;
      }
      this.activePermItem = next;
      let canRemember = !next.isIncognito && next.kind !== 'screen_capture' && next.types.length > 0;
      if (canRemember) {
        for (let i = 0; i < next.types.length; i++) {
          if (!SitePermissionManager.canRememberAllow(next.origin, next.types[i], next.isIncognito)) {
            canRemember = false;
            break;
          }
        }
      }
      const desc = next.types.length > 0
        ? SitePermissionManager.describePermissionTypes(next.types)
        : OfflineArchiveService.describeWebResources(next.rawResources);
      this.permissionDialogData = {
        origin: next.origin,
        resourceDesc: desc,
        canRememberAllow: canRemember,
        isIncognito: next.isIncognito,
        isSecure: SitePermissionManager.isSecureOrigin(next.origin),
        queueTotal: this.permissionQueue.length + 1
      };
      this.permissionDialogSeq++;
      this.showPermissionDialog = true;
      return;
    }
    this.activePermItem = null;
    this.showPermissionDialog = false;
  }

  private handleWebPermissionRequest(tab: BrowserTab, req: PermissionRequest): void {
    const rawOrigin = req.getOrigin ? (req.getOrigin() || tab.url) : tab.url;
    const origin = SitePermissionManager.normalizeOrigin(rawOrigin) || SitePermissionManager.normalizeOrigin(tab.url) || rawOrigin;
    const res = req.getAccessibleResource ? req.getAccessibleResource() : [];
    const types = SitePermissionManager.mapArkWebResources(res);
    this.enqueuePermissionRequest({
      kind: 'resource', tabId: tab.id, isIncognito: tab.isIncognito, origin, types, rawResources: res, permReq: req
    });
  }

  private handleWebGeolocationRequest(tab: BrowserTab, rawOrigin: string, geo: JsGeolocation): void {
    const origin = SitePermissionManager.normalizeOrigin(rawOrigin) || SitePermissionManager.normalizeOrigin(tab.url) || rawOrigin;
    this.enqueuePermissionRequest({
      kind: 'geolocation', tabId: tab.id, isIncognito: tab.isIncognito, origin, types: ['location'],
      rawResources: [], geoHandler: geo, geoOrigin: rawOrigin || origin
    });
  }

  private handleWebScreenCaptureRequest(tab: BrowserTab, handler: ScreenCaptureHandler): void {
    const rawOrigin = handler.getOrigin ? (handler.getOrigin() || tab.url) : tab.url;
    const origin = SitePermissionManager.normalizeOrigin(rawOrigin) || SitePermissionManager.normalizeOrigin(tab.url) || rawOrigin;
    this.enqueuePermissionRequest({
      kind: 'screen_capture', tabId: tab.id, isIncognito: tab.isIncognito, origin, types: ['screen_capture'],
      rawResources: [], screenHandler: handler
    });
  }

  private resolveActivePermission(mode: 'allow_always' | 'allow_once' | 'deny'): void {
    const item = this.activePermItem;
    this.activePermItem = null;
    this.showPermissionDialog = false;
    if (item === null) {
      this.presentNextPermission();
      return;
    }

    if (mode === 'deny') {
      for (let i = 0; i < item.types.length; i++) {
        SitePermissionManager.setSiteOverride(item.origin, item.types[i], 'block', item.isIncognito);
        SitePermissionManager.markTabPermissionObserved(item.tabId, item.types[i], 'block');
      }
      this.denyPendingPermission(item);
      this.syncSitePermissionUiState();
      this.presentNextPermission();
      return;
    }

    SystemPermissionService.ensureSystemPermissions(this.hostContext() ?? null, item.types).then((res: SystemPermissionCheckResult) => {
      if (res.granted) {
        for (let i = 0; i < item.types.length; i++) {
          if (mode === 'allow_always' && SitePermissionManager.canRememberAllow(item.origin, item.types[i], item.isIncognito)) {
            SitePermissionManager.setSiteOverride(item.origin, item.types[i], 'allow', item.isIncognito);
          }
          SitePermissionManager.markTabPermissionObserved(item.tabId, item.types[i], 'allow');
        }
        this.grantPendingPermission(item);
      } else {
        this.handleSystemPermissionDenied(item, res, tr('系统未授予{desc}权限', 'System {desc} permission not granted'));
      }
      this.syncSitePermissionUiState();
      this.presentNextPermission();
    });
  }

  private openSiteSettings(initialOrigin: string = '', initialPerm: SitePermissionType | '' = ''): void {
    this.clearActiveWebSelection();
    this.siteSettingsInitialOrigin = initialOrigin; this.siteSettingsInitialPerm = initialPerm;
    this.syncSitePermissionUiState(false); this.showSiteSettingsOverlay = true;
  }

  private openBlockedPopupsSheet(): void {
    this.prepareOverlay();
    this.syncSitePermissionUiState(false, true); this.showBlockedPopupsSheet = true;
  }

  private resetSitePermissionsWithUndo(origin: string, isIncognito: boolean = false, emptyToast: string = ''): void {
    const norm = SitePermissionManager.normalizeOrigin(origin);
    if (norm.length === 0) { return; }
    const snap = SitePermissionManager.getEntriesForOrigin(norm, isIncognito);
    const host = SitePermissionManager.extractDisplayHost(norm);
    SitePermissionManager.resetOriginOverrides(norm, isIncognito);
    this.syncSitePermissionUiState(true);
    if (snap.length > 0) {
      this.showUndo(tr(`已重置 ${host} 的权限`, `Reset permissions for ${host}`), () => {
        for (let i = 0; i < snap.length; i++) {
          const e = snap[i];
          SitePermissionManager.setSiteOverride(e.origin, e.type, e.decision, isIncognito);
        }
        this.syncSitePermissionUiState(true);
      });
    } else {
      this.toast(emptyToast.length > 0 ? emptyToast : tr(`已重置 ${host} 的所有权限`, `Reset all permissions for ${host}`));
    }
  }

  private handleGlobalPermissionDefaultChanged(type: SitePermissionType, decision: SitePermissionDecision): void {
    SitePermissionManager.setGlobalDefault(type, decision);
    const nextBlock = decision === 'block';
    if (type === 'popups' && this.settings.adBlockBlockPopups !== nextBlock) {
      const d = cloneSettings(this.settings); d.adBlockBlockPopups = nextBlock; this.settings = d;
      AdBlocker.setPopupGuardEnabled(nextBlock); StorageService.saveSettings(d);
    } else if (type === 'app_launch' && this.settings.blockAppSchemes !== nextBlock) {
      const d = cloneSettings(this.settings); d.blockAppSchemes = nextBlock; this.settings = d;
      StorageService.saveSettings(d);
    }
    this.syncSitePermissionUiState();
    this.toast(tr(`${SitePermissionManager.getMeta(type).label}默认策略：${SitePermissionManager.decisionLabel(type, decision)}`, `${SitePermissionManager.getMeta(type).label} default: ${SitePermissionManager.decisionLabel(type, decision)}`));
  }

  private handleSitePermissionOverrideChanged(
    origin: string,
    type: SitePermissionType,
    decision: SitePermissionDecision | null,
    isIncognito: boolean = false
  ): void {
    SitePermissionManager.setSiteOverride(origin, type, decision, isIncognito);
    this.syncSitePermissionUiState();
    const label = SitePermissionManager.getMeta(type).label;
    if (decision === null) {
      this.toast(tr(`已恢复 ${SitePermissionManager.extractDisplayHost(origin)} 的${label}为默认`, `Reset ${label} for ${SitePermissionManager.extractDisplayHost(origin)} to default`));
    } else {
      this.toast(`${SitePermissionManager.extractDisplayHost(origin)} · ${label}：${SitePermissionManager.siteDecisionBadge(type, decision)}`);
    }
  }

  private cycleActiveSitePermission(type: SitePermissionType): void {
    const active = this.activeTab();
    if (active === null || active.url.length === 0) { return; }
    const origin = SitePermissionManager.normalizeOrigin(active.url);
    if (origin.length === 0) { return; }
    const meta = SitePermissionManager.getMeta(type);
    const cur = SitePermissionManager.getSiteOverride(origin, type, active.isIncognito);
    const cycle: Array<SitePermissionDecision | null> = [null];
    for (let i = 0; i < meta.siteOptions.length; i++) {
      const opt = meta.siteOptions[i];
      if (opt === 'allow' && !SitePermissionManager.canRememberAllow(origin, type, active.isIncognito)) {
        if (!active.isIncognito || !meta.allowPersistentGrant) { continue; }
      }
      cycle.push(opt);
    }
    const idx = cycle.indexOf(cur);
    const next = cycle[(idx + 1) % cycle.length];
    this.handleSitePermissionOverrideChanged(origin, type, next, active.isIncognito);
  }

  private openBlockedPopupOnce(rec: BlockedPopupRecord): void {
    const active = this.activeTab();
    if (active !== null) {
      SitePermissionManager.removeBlockedPopup(active.id, rec.id);
      AdBlocker.allowSiteTemporarily(active.id, rec.targetUrl);
    }
    const inc = active !== null ? active.isIncognito : this.activeIsIncognito;
    const originTabId = active !== null ? active.id : this.activeTabId;
    const spawned = this.makeTab(rec.targetUrl, inc, this.settings.desktopModeDefault);
    spawned.originTabId = originTabId;
    AdBlocker.allowSiteTemporarily(spawned.id, rec.targetUrl);
    this.tabs = [...this.tabs, spawned];
    this.tabAddedPulseSeq++;
    this.activateTab(spawned.id, false, true);
    this.notifyNewTabOpened(spawned, originTabId, false);
    this.syncSitePermissionUiState(false);
  }

  private saveCurrentPageOffline(): void {
    this.ensureSecondaryHydrated();
    const a = this.activeTab();
    if (a === null || a.isNewTab || !a.isControllerAttached || !a.url.startsWith('http')) { this.toast(tr('当前页面暂不支持离线归档', 'Offline saving is not supported on this page')); return; }
    this.toast(tr('正在保存离线网页...', 'Saving offline page...'));
    OfflineArchiveService.savePage(a.controller, this.appSubDir('offline'), a.title, a.url).then((item: OfflinePageItem | null) => {
      if (item === null) { this.toast(tr('离线网页保存失败', 'Failed to save offline page')); return; }
      this.offlinePages = [item, ...this.offlinePages.filter((x: OfflinePageItem) => x.url !== item.url)].slice(0, 60);
      StorageService.saveOfflinePages(this.offlinePages); this.toast(tr('已保存到离线网页，无网也能随时阅读', 'Saved for offline reading'));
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
  private openJsDialog(
    tabId: string,
    kind: 'alert' | 'confirm' | 'prompt',
    url: string,
    msg: string,
    defVal: string,
    res: JsResult | undefined
  ): void {
    if (SitePermissionManager.isJsDialogsSuppressed(tabId)) {
      if (res) { try { res.handleCancel(); } catch (_e) {} }
      return;
    }
    if (this.jsDialogResult !== null) { try { this.jsDialogResult.handleCancel(); } catch (_e) {} this.jsDialogResult = null; }
    const stats = SitePermissionManager.recordJsDialogShown(tabId);
    this.jsDialogTabId = tabId;
    this.jsDialogResult = res ? res : null;
    this.jsDialogData = { kind, url, message: msg, defaultValue: defVal, canSuppress: stats.canSuppress };
    this.jsDialogSeq++;
    this.showJsDialog = true;
  }
  private resolveJsDialog(confirmed: boolean, promptVal: string, suppress: boolean = false): void {
    const res = this.jsDialogResult; const kind = this.jsDialogData.kind; const tabId = this.jsDialogTabId;
    this.jsDialogResult = null; this.jsDialogTabId = ''; this.showJsDialog = false;
    if (suppress && tabId.length > 0) {
      SitePermissionManager.suppressJsDialogsForTab(tabId);
      this.toast(tr('已阻止此页面继续弹出对话框', 'Additional dialogs from this page blocked'));
    }
    if (res === null) { return; }
    try {
      if (kind === 'prompt') { if (confirmed) { res.handlePromptConfirm(promptVal); } else { res.handleCancel(); } }
      else if (confirmed || kind === 'alert') { res.handleConfirm(); } else { res.handleCancel(); }
    } catch (_e) {}
  }
  private setFullScreenWindowMode(enter: boolean, preferLandscape: boolean = true): void {
    this.withMainWindow((win: window.Window) => {
      win.setWindowSystemBarEnable(enter ? [] : ['status', 'navigation']).then(() => {
        if (!enter) {
          this.lastSystemBarKey = '';
          this.syncSystemStatusBar();
        }
      }).catch(() => {});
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
      this.tabHistoryTitle = forward ? tr('前进历史', 'Forward History') : tr('返回历史', 'Back History'); this.tabHistoryEntries = items; this.showTabHistorySheet = true;
    });
  }
  private persistSession(): void {
    if (!this.loaded || !this.privacyAccepted) { return; }
    const snaps: PersistedTabSnapshot[] = []; let activeIdx = 0;
    for (let i = 0; i < this.tabs.length; i++) {
      const t = this.tabs[i]; if (t.isIncognito) { continue; }
      if (t.id === this.activeTabId) { activeIdx = snaps.length; }
      snaps.push({ url: t.isNewTab ? '' : t.url, title: t.title, isDesktopMode: t.isDesktopMode, isLocked: t.isLocked });
    }
    if (snaps.length === 0) { snaps.push({ url: '', title: tr('新标签页', 'New Tab'), isDesktopMode: false, isLocked: false }); }
    StorageService.saveSession({ activeIndex: Math.min(activeIdx, snaps.length - 1), tabs: snaps });
  }
  private restoreSession(): void {
    if (!this.privacyAccepted) { return; }
    const session = StorageService.loadSession(); if (session === null || session.tabs.length === 0) { return; }
    const restored: BrowserTab[] = [];
    for (let i = 0; i < session.tabs.length; i++) {
      const s = session.tabs[i]; const tab = this.makeTab(s.url, false, s.isDesktopMode, s.title, s.isLocked === true);
      tab.hasCommittedPage = !tab.isNewTab && tab.url.length > 0;
      if (!tab.isNewTab && i !== session.activeIndex) { tab.isSleeping = true; }
      restored.push(tab);
    }
    if (restored.length > 0) { this.tabs = restored; this.activeTabId = restored[Math.min(session.activeIndex, restored.length - 1)].id; this.syncState(); }
  }

  private shouldRunGrip(): boolean {
    return this.privacyAccepted && this.appInForeground && this.settings.smartAdaptiveLayout;
  }
  private syncGripRunning(): void {
    if (this.shouldRunGrip()) { this.gripService.start((s: GripState) => this.applyGripState(s)); } else { this.gripService.stop(); }
  }
  private ensureSecondaryHydrated(): void {
    if (this.secondaryHydrated || !this.storageReady) { return; }
    this.secondaryHydrated = true;
    this.bookmarks = StorageService.loadBookmarks(); this.history = StorageService.loadHistory(); this.offlinePages = StorageService.loadOfflinePages();
    this.omniboxRecent = StorageService.loadOmniboxRecent();
    this.webDavConfig = StorageService.loadWebDavConfig();
    this.webDavLocalDirty = this.webDavConfig.localDirty;
    this.bookmarkTombstones = StorageService.loadBookmarkTombstones();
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
  private ensureWebKernelReady(): void {
    if (KernelOptimizer.isInitialized()) { return; }
    KernelOptimizer.bootKernel(RenderModeSetting.BALANCED_SINGLE, this.privacyAccepted);
    if (this.privacyAccepted) {
      KernelOptimizer.preconnectUrl(this.searchEngineOption(this.settings).origin);
    }
  }
  private ensureAdBlockerReady(): void {
    if (this.adBlockerReady || !this.storageReady) { return; }
    this.adBlockerReady = true;
    AdBlocker.init(
      this.hostContext(),
      StorageService.loadAdBlockWhitelist(),
      StorageService.loadAdBlockCustomRules(),
      StorageService.loadAdBlockSubscriptions(),
      () => { this.syncAdBlockUiState(); }
    );
    AdBlocker.setAiConfig(this.settings.adBlockAiEnabled, this.settings.adBlockAiMode, () => {
      this.syncAdBlockUiState();
    });
    this.syncAdBlockUiState();
  }
  private hydrateAfterFirstFrame(): void {
    if (!this.webMountReady) {
      this.webMountReady = true;
    }
    // Strictly respect first-launch Privacy Policy gate: never boot ArkWeb or mount <Web> before consent.
    if (this.privacyAccepted) {
      this.ensureWebKernelReady();
      this.ensureAdBlockerReady();
    }
    this.syncState();
  }
  private onLocaleChanged(): void {
    this.downloadDirLabel = this.downloadManager.getDisplayDownloadDir();
    this.tabHistoryTitle = tr('返回历史', 'Back History');
    if (this.undoBannerText.length === 0) {
      this.undoActionLabel = tr('撤销', 'Undo');
    }
    let activeUpdated = false;
    for (let i = 0; i < this.tabs.length; i++) {
      const tab = this.tabs[i];
      if (tab.isNewTab) {
        tab.title = tab.isIncognito ? tr('无痕标签页', 'Incognito Tab') : tr('新标签页', 'New Tab');
        if (tab.id === this.activeTabId) { activeUpdated = true; }
      }
    }
    if (activeUpdated) {
      const a = this.activeTab();
      if (a !== null) { this.activeTitle = a.title; }
    }
    this.uiRevision++;
    this.syncState();
  }
  private isAllowedOfflineArchiveUrl(url: string): boolean {
    return OfflineArchiveService.isAllowedArchiveUrl(url, this.appSubDir('offline'));
  }
  private loadData(): void {
    if (this.loaded || !this.storageReady) { return; }
    this.loaded = true; this.privacyAccepted = StorageService.isPrivacyAccepted();
    AppStorage.setOrCreate<boolean>('privacyAccepted', this.privacyAccepted);
    FaviconService.init(this.filesBaseDir());
    this.settings = StorageService.loadSettings(); this.shortcuts = ShortcutService.loadShortcuts();
    UserAgentManager.setGlobalPreset(this.settings.userAgentPreset, this.settings.customUserAgent, false);
    AdBlocker.setEnabled(this.settings.adBlockEnabled);
    AdBlocker.setPopupGuardEnabled(this.settings.adBlockBlockPopups);
    AdBlocker.setAiConfig(this.settings.adBlockAiEnabled, this.settings.adBlockAiMode);
    SitePermissionManager.init(this.settings.adBlockBlockPopups, this.settings.blockAppSchemes);
    this.syncSitePermissionUiState();
    if (ENABLE_MEDIA_SNIFFER) { MediaSniffer.setEnabled(this.settings.mediaSnifferEnabled); }
    if (this.privacyAccepted) {
      this.restoreSession(); this.syncGripRunning();
    }
    this.refreshPalette();
    // Defer ArkWeb engine boot & AdBlock compilation past the first VSync frame so the Start Window dismisses immediately
    this.hydrateTimerId = setTimeout(() => { this.hydrateTimerId = -1; this.hydrateAfterFirstFrame(); }, 16);
  }
  private acceptPrivacyPolicy(): void {
    this.privacyAccepted = true; AppStorage.setOrCreate<boolean>('privacyAccepted', true); StorageService.setPrivacyAccepted(true);
    this.webMountReady = true;
    this.ensureWebKernelReady();
    this.ensureAdBlockerReady();
    if (this.appInForeground) { KernelOptimizer.onAppForeground(); }
    if (ENABLE_MEDIA_SNIFFER) { MediaSniffer.setEnabled(this.settings.mediaSnifferEnabled); }
    const active = this.activeTab();
    if (active !== null && !active.isNewTab && active.isSleeping) {
      KernelOptimizer.wakeTab(active);
      this.applyMemory();
    }
    KernelOptimizer.preconnectDefaultOrigins(); KernelOptimizer.preconnectUrl(this.searchEngineOption(this.settings).origin);
    this.syncState();
    this.syncGripRunning();
  }
  private withdrawPrivacyConsent(clearLocalData: boolean = true): void {
    this.privacyAccepted = false;
    this.showPrivacySheet = false;
    this.activePanel = ActivePanelType.NONE;
    this.showSiteSettingsOverlay = false;
    this.showAdBlockRulesSheet = false;
    this.showWebDavSyncSheet = false;
    this.showTabSwitcher = false;
    this.showDownloads = false;
    this.showOverflowMenu = false;
    this.showSiteInfo = false;
    this.showOmnibox = false;
    if (this.showFindBar) { this.closeFind(); }
    this.showBlockedPopupsSheet = false;
    this.showAddShortcutSheet = false;
    this.showTabHistorySheet = false;
    this.showTabQuickActions = false;
    this.isElementPickerActive = false;
    this.showMediaSniffSheet = false;
    if (this.isFullScreenVideo) {
      this.isFullScreenVideo = false;
      this.setFullScreenWindowMode(false);
    }
    if (ENABLE_MEDIA_SNIFFER) {
      if (this.activePlayingMedia !== null) { this.closeMediaPlayer(); }
      MediaSniffer.setEnabled(false);
    }
    this.dismissContextMenu();
    this.resolveJsDialog(false, '', false);
    this.clearAllPendingPermissions();
    AppStorage.setOrCreate<boolean>('privacyAccepted', false);
    StorageService.setPrivacyAccepted(false);
    this.gripService.stop();
    this.clearTimers();
    this.webDavGeneration++;
    this.webDavSyncing = false;
    this.webDavPendingResync = false;
    WebDavSyncService.cancelActive();
    for (let i = 0; i < this.updatingSubIds.length; i++) {
      AdBlockSubscriptionService.cancelFetch(this.updatingSubIds[i]);
    }
    if (this.updatingSubIds.length > 0) { this.updatingSubIds = []; }
    const dlRecs = this.downloadManager.getRecords();
    for (let i = 0; i < dlRecs.length; i++) {
      if (dlRecs[i].state === 'downloading') {
        this.downloadManager.pause(dlRecs[i].guid);
      }
    }
    if (clearLocalData) {
      KernelOptimizer.clearBrowsingCache(this.tabs, true);
      this.history = [];
      StorageService.saveHistory([]);
      this.omniboxRecent = [];
      StorageService.saveOmniboxRecent([]);
      this.recentlyClosedTabs = [];
      this.activeBlockedPopups = [];
      SitePermissionManager.resetAllPersistentOverrides();
      this.syncSitePermissionUiState();
      WebDavSyncService.deletePassword();
      const cleanWebDav = createDefaultWebDavConfig();
      this.webDavConfig = cleanWebDav;
      this.webDavLocalDirty = false;
      StorageService.saveWebDavConfig(cleanWebDav);
    }
    for (let i = 0; i < this.tabs.length; i++) {
      const t = this.tabs[i];
      this.cancelAiDomInject(t.id);
      if (!t.isNewTab) {
        KernelOptimizer.putTabToSleep(t, (tab: BrowserTab) => { this.prepareTabForSleep(tab); });
      } else {
        this.detachAllWebBridges(t);
      }
    }
    if (clearLocalData) {
      const fresh = this.makeTab('', false, this.settings.desktopModeDefault);
      this.tabs = [fresh];
      this.activeTabId = fresh.id;
      StorageService.saveSession({ activeIndex: 0, tabs: [] });
      StorageService.flushNow();
    }
    this.appLinkOpenSeq++;
    this.appLinkFallbackByTab.clear();
    KernelOptimizer.onAppBackground();
    this.syncState();
  }
  private openOnlinePrivacyPolicy(): void {
    if (!this.privacyAccepted) {
      this.copyText(AppConfig.PRIVACY_POLICY_URL, tr('已复制隐私政策链接（同意前不会访问网络）', 'Privacy policy URL copied (no network access before consent)'));
      return;
    }
    this.showPrivacySheet = false;
    this.activePanel = ActivePanelType.NONE;
    this.createTab(AppConfig.PRIVACY_POLICY_URL, false, true);
  }
  private exitOnDisagree(): void { try { this.hostContext()?.terminateSelf().catch(() => {}); } catch (_e) {} }
  private consumeIncoming(): void {
    if (this.incomingUrl && this.incomingUrl.length > 0) {
      const target = this.incomingUrl;
      this.incomingUrl = '';
      if (ResourceAccelerator.isOfficialHarmonyAppLink(target)) {
        this.tryOpenHarmonyAppLink(target, () => {
          const created = this.createTab(target, false, true);
          this.markAppLinkFallback(created.id, target);
        });
        return;
      }
      this.createTab(target, false, true);
    }
  }
  private hasFullScreenOverlay(): boolean {
    return !this.privacyAccepted || this.showPrivacySheet || this.showOmnibox || this.showTabSwitcher ||
      this.showDownloads || this.activePanel !== ActivePanelType.NONE ||
      this.showAdBlockRulesSheet || this.showSiteSettingsOverlay || this.showWebDavSyncSheet;
  }

  private isShellStatusBarMode(): boolean {
    const isTop = this.viewport.effectiveToolbarPosition === ToolbarPosition.TOP;
    return this.activeIsNewTab || this.activeLoadError.length > 0 || this.hasFullScreenOverlay() ||
      (isTop && this.viewport.effectiveToolbarVisible);
  }

  private effectiveStatusBarBg(): string {
    if (this.isFullScreenVideo) { return '#000000'; }
    if (this.isShellStatusBarMode()) { return this.palette.pageBg; }
    return StatusBarColorEngine.resolveEffectiveStatusBarColor(
      this.activePageThemeColor, this.activePageThemeNativeDark, this.palette, this.settings.forceWebDark
    );
  }

  private syncSystemStatusBar(): void {
    const mediaOverlayActive = this.activePlayingMedia !== null && !this.isMediaPlayerMini && !this.isMediaPlayerAnchored();
    const immersiveDark = mediaOverlayActive || this.isFullScreenVideo;
    let darkStatusBar: boolean;
    let contentColor: string;
    if (immersiveDark) {
      darkStatusBar = true; contentColor = '#FFFFFF';
    } else if (this.isShellStatusBarMode()) {
      darkStatusBar = this.palette.isDark; contentColor = this.palette.textPrimary;
    } else {
      const light = StatusBarColorEngine.isLightColor(this.effectiveStatusBarBg());
      darkStatusBar = !light; contentColor = light ? '#1F1F1F' : '#FFFFFF';
    }
    const navDark = immersiveDark ? true : this.palette.isDark;
    const navFg = immersiveDark ? '#FFFFFF' : this.palette.textPrimary;
    const barKey = `${darkStatusBar ? '1' : '0'}_${contentColor}_${navDark ? '1' : '0'}_${navFg}`;
    if (this.lastSystemBarKey === barKey) { return; }
    this.lastSystemBarKey = barKey;
    this.withMainWindow((win: window.Window) => { applySystemBarStyle(win, darkStatusBar, contentColor, navDark, navFg); });
  }

  private refreshPalette(): void {
    const next = resolvePalette(this.settings.themeMode, this.systemDarkMode, this.activeIsIncognito);
    if (next !== this.palette) { this.palette = next; }
    this.syncSystemStatusBar();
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
    if (this.firstAppearDone && !this.webMountReady) {
      this.webMountReady = true;
    }
    const active = this.activeTab(); const incognito = active !== null ? active.isIncognito : false;
    let groupCount = 0; const mounted: BrowserTab[] = []; const nextKeys: string[] = [];
    for (let i = 0; i < this.tabs.length; i++) {
      const t = this.tabs[i];
      if (t.isIncognito === incognito) { groupCount++; }
      if (this.privacyAccepted && this.webMountReady && !t.isNewTab && !t.isSleeping) {
        mounted.push(t);
        nextKeys.push(tabMountKey(t));
      }
    }
    if (active === null) {
      this.activeIsNewTab = true; this.activeUrl = ''; this.activeTitle = tr('新标签页', 'New Tab'); this.activeIsIncognito = false;
      this.activeIsLoading = false; this.activeProgress = 0; this.activeCanGoBack = false; this.activeCanGoForward = false;
      this.activeIsDesktopMode = false; this.activeIsReaderMode = false; this.activeIsMuted = false; this.activeIsLocked = false; this.activeBlockedCount = 0; this.activeAiHiddenCount = 0; this.activeLoadError = '';
      this.activePageThemeColor = ''; this.activePageThemeNativeDark = false;
    } else {
      this.activeIsNewTab = active.isNewTab; this.activeUrl = active.url; this.activeTitle = active.title; this.activeIsIncognito = active.isIncognito;
      this.activeIsLoading = active.isLoading; this.activeProgress = active.progress; this.activeCanGoBack = active.canGoBack; this.activeCanGoForward = active.canGoForward;
      this.activeIsDesktopMode = active.isDesktopMode; this.activeIsReaderMode = active.isReaderMode; this.activeIsMuted = active.isMuted; this.activeIsLocked = active.isLocked;
      this.activeBlockedCount = active.blockedCount; this.activeAiHiddenCount = AdBlocker.getTabAiHiddenCount(active.id); this.activeLoadError = active.loadError;
      this.activePageThemeColor = active.isNewTab ? '' : active.themeColor;
      this.activePageThemeNativeDark = active.isNewTab ? false : active.themeColorNativeDark;
    }
    this.activeGroupTabCount = Math.max(1, groupCount);
    if (mounted.length > 0) {
      this.ensureWebKernelReady();
      this.ensureAdBlockerReady();
    }
    if (this.mountedKeysChanged(this.mountedWebKeys, nextKeys)) {
      const now = Date.now();
      const nextKeySet: Set<string> = new Set<string>(nextKeys);
      this.tabMountTimestamps.forEach((_ts: number, k: string) => {
        if (!nextKeySet.has(k)) { this.tabMountTimestamps.delete(k); }
      });
      for (let i = 0; i < nextKeys.length; i++) {
        if (!this.tabMountTimestamps.has(nextKeys[i])) {
          this.tabMountTimestamps.set(nextKeys[i], now);
        }
      }
      this.mountedWebKeys = nextKeys;
      this.mountedWebTabs = mounted;
    }
    this.syncSitePermissionUiState(false);
    this.refreshPalette(); this.bumpUiRevisionIfNeeded();
  }
  private mountedKeysChanged(a: string[], b: string[]): boolean {
    if (a.length !== b.length) { return true; }
    for (let i = 0; i < a.length; i++) { if (a[i] !== b[i]) { return true; } }
    return false;
  }
  private isMountedTabStuckDetached(tab: BrowserTab, minMountAgeMs: number = 1500): boolean {
    if (tab.isNewTab || tab.isSleeping || tab.url.length === 0 || tab.isControllerAttached) { return false; }
    const mountedAt = this.tabMountTimestamps.get(tabMountKey(tab));
    return mountedAt !== undefined && (Date.now() - mountedAt) >= minMountAgeMs;
  }
  private clearRefreshWatchdog(): void {
    if (this.refreshWatchdogTimerId !== -1) {
      clearTimeout(this.refreshWatchdogTimerId);
      this.refreshWatchdogTimerId = -1;
    }
    this.refreshWatchdogTabId = '';
  }
  private clearRefreshWatchdogForTab(tabId: string): void {
    if (this.refreshWatchdogTabId === tabId) { this.clearRefreshWatchdog(); }
  }
  private armRefreshWatchdog(tab: BrowserTab): void {
    this.clearRefreshWatchdog();
    const watchTabId = tab.id;
    const watchGen = tab.webGeneration;
    const expectedNavSeq = tab.navSeq;
    this.refreshWatchdogTabId = watchTabId;
    this.refreshWatchdogTimerId = setTimeout(() => {
      this.refreshWatchdogTimerId = -1;
      this.refreshWatchdogTabId = '';
      if (this.isPageDisposed || !this.appInForeground) { return; }
      const current = this.tabs.find((x: BrowserTab) => x.id === watchTabId);
      if (!current || current.id !== this.activeTabId || current.isNewTab || current.url.length === 0) { return; }
      if (current.webGeneration !== watchGen || current.navSeq !== expectedNavSeq) { return; }
      if (!current.isLoading || current.progress > 15) { return; }
      this.reviveTab(current, true, current.isRenderUnresponsive);
    }, 2800);
  }
  private reviveTab(tab: BrowserTab, resetCrashCounter: boolean = true, terminateHung: boolean = false): void {
    if (this.isPageDisposed || tab.isNewTab || tab.url.length === 0) { return; }
    this.clearRefreshWatchdogForTab(tab.id);
    if (resetCrashCounter) {
      tab.renderExitRecoveryCount = 0;
      tab.lastRenderExitAt = 0;
    }
    KernelOptimizer.prepareTabForRecreate(tab, (t: BrowserTab) => this.detachAllWebBridges(t), terminateHung);
    this.applyMemory();
    this.syncState();
  }
  private recoverActiveTabOnForeground(): void {
    if (this.isPageDisposed) { return; }
    const active = this.activeTab();
    if (active === null || active.isNewTab || active.url.length === 0) { return; }
    if (active.isSleeping) {
      KernelOptimizer.wakeTab(active);
      this.applyMemory();
      this.syncState();
      return;
    }
    if (active.isRenderUnresponsive || this.isMountedTabStuckDetached(active, 1200)) {
      this.reviveTab(active, false, active.isRenderUnresponsive);
      return;
    }
    KernelOptimizer.syncTabActivity(this.tabs, this.activeTabId, true);
  }
  private handleTabRenderExited(tab: BrowserTab, boundGen: number): void {
    if (this.isPageDisposed || tab.webGeneration !== boundGen) { return; }
    this.clearRefreshWatchdogForTab(tab.id);
    tab.isControllerAttached = false;
    tab.isWebActive = null;
    tab.isRenderUnresponsive = false;
    tab.isLoading = false;
    this.detachAllWebBridges(tab);
    if (this.showFindBar && tab.id === this.activeTabId) {
      this.findActiveOrdinal = 0; this.findTotalMatches = 0; this.findSearchDone = true;
    }
    const now = Date.now();
    const action = evaluateRenderExitAction(
      tab.id === this.activeTabId,
      this.appInForeground,
      !tab.isNewTab && tab.url.length > 0,
      tab.renderExitRecoveryCount,
      tab.lastRenderExitAt,
      now
    );
    if (action === 'sleep') {
      KernelOptimizer.putTabToSleep(tab, (t: BrowserTab) => this.prepareTabForSleep(t));
      this.syncState();
      return;
    }
    const withinWindow = tab.lastRenderExitAt > 0 && (now - tab.lastRenderExitAt) >= 0 &&
      (now - tab.lastRenderExitAt) <= RENDER_EXIT_LOOP_WINDOW_MS;
    tab.renderExitRecoveryCount = (withinWindow ? tab.renderExitRecoveryCount : 0) + 1;
    tab.lastRenderExitAt = now;
    if (action === 'recreate') {
      KernelOptimizer.prepareTabForRecreate(tab, undefined, false);
      this.syncState();
      return;
    }
    KernelOptimizer.putTabToSleep(tab, (t: BrowserTab) => this.prepareTabForSleep(t));
    tab.loadError = tr('网页渲染进程意外终止，请点击重新加载恢复', 'Web renderer exited unexpectedly. Tap Reload to recover.');
    this.syncState();
  }
  private handleTabRenderNotResponding(tab: BrowserTab, boundGen: number): void {
    if (this.isPageDisposed || tab.webGeneration !== boundGen) { return; }
    tab.isRenderUnresponsive = true;
    if (tab.id !== this.activeTabId || !this.appInForeground) {
      KernelOptimizer.putTabToSleep(tab, (t: BrowserTab) => this.prepareTabForSleep(t));
      this.syncState();
      return;
    }
    const now = Date.now();
    const action = evaluateRenderExitAction(
      true, true, !tab.isNewTab && tab.url.length > 0,
      tab.renderExitRecoveryCount, tab.lastRenderExitAt, now
    );
    if (action === 'recreate') {
      const withinWindow = tab.lastRenderExitAt > 0 && (now - tab.lastRenderExitAt) >= 0 &&
        (now - tab.lastRenderExitAt) <= RENDER_EXIT_LOOP_WINDOW_MS;
      tab.renderExitRecoveryCount = (withinWindow ? tab.renderExitRecoveryCount : 0) + 1;
      tab.lastRenderExitAt = now;
      this.reviveTab(tab, false, true);
      this.toast(tr('页面长时间无响应，已自动重新激活', 'Page became unresponsive and was reloaded'));
    }
  }
  private scheduleBlockedSync(): void {
    if (this.blockedTimerId !== -1) { return; }
    this.blockedTimerId = setTimeout(() => {
      this.blockedTimerId = -1;
      const a = this.activeTab();
      if (a !== null) {
        this.activeBlockedCount = a.blockedCount;
        this.activeAiHiddenCount = AdBlocker.getTabAiHiddenCount(a.id);
      }
      if (this.showAdBlockRulesSheet) { this.adBlockSummary = AdBlocker.getSummary(); }
    }, 250);
  }
  private toast(msg: string): void { try { this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1600 }); } catch (_e) {} }
  private effectiveHand(): GripHand {
    return this.detectedHand;
  }

  private clearIncognitoSessionIfEmpty(remainingTabs: BrowserTab[]): boolean {
    if (remainingTabs.some((t: BrowserTab) => t.isIncognito)) { return false; }
    if (this.activePlayingMedia !== null && this.activePlayingIsIncognito) { this.closeMediaPlayer(); }
    KernelOptimizer.clearIncognitoSession();
    AdBlocker.clearIncognitoSession();
    SitePermissionManager.clearIncognitoSession();
    this.syncAdBlockUiState(true);
    this.syncSitePermissionUiState();
    return true;
  }

  private closeNewTabAndReturn(newTabId: string, originTabId: string): void {
    const target = this.tabs.find((t: BrowserTab) => t.id === newTabId);
    if (target && !canCloseTab(target)) {
      fireHaptic(HAPTIC_TICK); this.toast(tr('该标签页已锁定，请先解锁后再关闭', 'This tab is locked. Unlock it before closing.')); return;
    }
    if (this.activePlayingMedia !== null && this.activePlayingTabId === newTabId) { this.closeMediaPlayer(); }
    if (target) { this.disposeTab(target); }
    this.tabs = this.tabs.filter((t: BrowserTab) => t.id !== newTabId);
    if (target?.isIncognito) { this.clearIncognitoSessionIfEmpty(this.tabs); }
    if (this.tabs.length === 0) { this.createTab('', false, true); return; }
    const nextId = (originTabId.length > 0 && this.tabs.some((t: BrowserTab) => t.id === originTabId))
      ? originTabId : this.tabs[this.tabs.length - 1].id;
    this.activateTab(nextId);
  }

  private notifyNewTabOpened(newTab: BrowserTab, originTabId: string, inBackground: boolean): void {
    const host = UrlHelper.formatDisplayHost(newTab.url) || tr('新网页', 'New Page');
    fireHaptic(HAPTIC_TICK);
    if (inBackground) {
      const targetId = newTab.id;
      this.showUndo(tr(`已在后台打开新标签（${host}）`, `Opened in background (${host})`), () => {
        if (this.tabs.some((t: BrowserTab) => t.id === targetId)) {
          this.activateTab(targetId);
        }
      }, tr('切换查看', 'Switch'), 3200, false);
      return;
    }
    if (originTabId.length > 0 && originTabId !== newTab.id && newTab.url.length > 0) {
      const targetId = newTab.id;
      const backId = originTabId;
      this.showUndo(tr(`已在新标签页打开（${host}）`, `Opened in new tab (${host})`), () => {
        this.closeNewTabAndReturn(targetId, backId);
      }, tr('返回原页', 'Go Back'), 3200, false);
    }
  }

  private createTab(url: string, incognito: boolean, activate: boolean, showBanner: boolean = false): BrowserTab {
    let safeUrl = url;
    if (safeUrl.trim().toLowerCase().startsWith('file:') && !this.isAllowedOfflineArchiveUrl(safeUrl)) {
      this.toast(tr('已阻止访问非离线归档的本地文件', 'Blocked access to non-archive local file'));
      safeUrl = '';
    }
    const prevTabId = this.activeTabId;
    const hadTabs = this.tabs.length > 0;
    const tab = this.makeTab(safeUrl, incognito, this.settings.desktopModeDefault);
    if (hadTabs && prevTabId.length > 0 && prevTabId !== tab.id) { tab.originTabId = prevTabId; }
    this.tabs = [...this.tabs, tab];
    if (hadTabs) { this.tabAddedPulseSeq++; }
    if (safeUrl.length > 0 && this.privacyAccepted) { KernelOptimizer.preconnectUrl(safeUrl); }
    if (activate) {
      this.activateTab(tab.id);
      if (hadTabs && showBanner && safeUrl.length > 0) {
        this.notifyNewTabOpened(tab, prevTabId, false);
      } else if (hadTabs) {
        fireHaptic(HAPTIC_TICK);
      }
    } else {
      this.applyMemory(); this.syncState(); this.persistSession();
      if (hadTabs && showBanner && safeUrl.length > 0) {
        this.notifyNewTabOpened(tab, prevTabId, true);
      }
    }
    return tab;
  }
  private activateTab(id: string, keepTabSwitcher: boolean = false, keepBlockedPopupsSheet: boolean = false): void {
    const target = this.tabs.find((t: BrowserTab) => t.id === id); if (!target) { return; }
    if (this.mediaPlayerAnchor !== null && this.activePlayingTabId !== id) { this.closeMediaPlayer(); }
    if (this.isElementPickerActive && this.activeTabId !== id) { this.closeElementPicker(); }
    if (this.showFindBar && this.activeTabId !== id) { this.closeFind(); }
    if (this.activeTabId.length > 0 && this.activeTabId !== id) {
      this.captureTabPreview(this.activeTab(), false);
      this.cancelPendingPermissionsForTab(this.activeTabId);
    }
    this.clearRefreshWatchdog();
    TabPreviewCache.touch(id);
    const wokeFromSleep = KernelOptimizer.wakeTab(target);
    if (!wokeFromSleep && !target.isNewTab && target.url.length > 0 &&
      (target.isRenderUnresponsive || this.isMountedTabStuckDetached(target, 1500))) {
      KernelOptimizer.prepareTabForRecreate(target, (t: BrowserTab) => this.detachAllWebBridges(t), target.isRenderUnresponsive);
    }
    this.activeTabId = id;
    if (!keepTabSwitcher) { this.tabSwitcherIncognito = target.isIncognito; }
    this.isToolbarVisible = true; this.isToolbarCollapsed = false; this.isToolbarManuallyCollapsed = false; this.showScrollTopFab = false; this.isPullRefreshing = false;
    this.cancelPullGesture(); this.webPtrTouchDecision = 'pending';
    this.lastScrollY = target.lastScrollY; this.isPageScrolled = target.lastScrollY > 16;
    this.scrollFreezeUntil = 0; this.scrollAccum = 0; this.scrollTopAccum = 0; this.scrollTopSuppressUntil = 0;
    this.dismissTabScopedOverlays(keepTabSwitcher, keepBlockedPopupsSheet);
    this.applyMemory(); KernelOptimizer.syncTabActivity(this.tabs, id); this.syncState(); this.syncActiveSniffedMedia(); this.persistSession();
    if (!target.isNewTab && !target.isSleeping && target.isControllerAttached && target.themeColor.length === 0) {
      this.scheduleThemeColorSample(target, 60);
    }
  }
  private swipeTab(delta: number): void {
    const nextId = GestureController.findAdjacentTabId(this.tabs, this.activeTabId, delta); if (nextId.length === 0) { return; }
    this.activateTab(nextId);
    const a = this.activeTab(); if (a !== null) { this.toast(tr(`切换到：${a.isNewTab ? '新标签页' : UrlHelper.displayTitle(a.title, a.url)}`, `Switched to: ${a.isNewTab ? 'New Tab' : UrlHelper.displayTitle(a.title, a.url)}`)); }
  }
  private registerTabBridge(
    tab: BrowserTab,
    boundSet: WeakSet<webview.WebviewController>,
    bridgeName: string,
    handler: (payload: string) => void
  ): void {
    if (!tab.isControllerAttached || boundSet.has(tab.controller)) { return; }
    const proxy: WebReportBridgeProxy = { report: handler };
    try {
      tab.controller.registerJavaScriptProxy(proxy, bridgeName, [], ['report']);
      boundSet.add(tab.controller);
    } catch (_e) {}
  }
  private unregisterTabBridge(
    tab: BrowserTab,
    boundSet: WeakSet<webview.WebviewController>,
    bridgeName: string,
    stopScript: string = ''
  ): void {
    if (!tab.hasController()) { return; }
    const ctrl = tab.controller;
    if (tab.isControllerAttached) {
      if (stopScript.length > 0) { try { ctrl.runJavaScript(stopScript).catch(() => {}); } catch (_e) {} }
      if (boundSet.has(ctrl)) { try { ctrl.deleteJavaScriptRegister(bridgeName); } catch (_e) {} }
    }
    boundSet.delete(ctrl);
  }
  private detachAllWebBridges(t: BrowserTab): void {
    this.unregisterTabBridge(t, this.boundAdBlockControllers, MOLLY_ADBLOCK_BRIDGE_NAME);
    this.unregisterTabBridge(t, this.boundThemeColorControllers, MOLLY_THEME_COLOR_BRIDGE);
    this.unregisterTabBridge(t, this.boundPtrControllers, MOLLY_PTR_BRIDGE_NAME);
    this.unregisterTabBridge(t, this.boundMediaControllers, MOLLY_MEDIA_BRIDGE_NAME);
    this.livePtrBridgeTabs.delete(t.id);
    this.liveThemeBridgeTabs.delete(t.id);
  }
  private forEachActiveControllerTab(fn: (t: BrowserTab) => void): void {
    for (let i = 0; i < this.tabs.length; i++) {
      const t = this.tabs[i];
      if (t.isControllerAttached && !t.isSleeping && !t.isNewTab) { fn(t); }
    }
  }
  private injectHostCosmetic(tab: BrowserTab): void {
    if (!tab.isControllerAttached) { return; }
    const hostCss = AdBlocker.getHostCosmeticInjectScript(tab.url, tab.isIncognito);
    if (hostCss.length > 0) { try { tab.controller.runJavaScript(hostCss).catch(() => {}); } catch (_err) {} }
  }
  private markAppLinkFallback(tabId: string, url: string): void {
    if (tabId.length === 0 || url.length === 0) { return; }
    this.appLinkFallbackByTab.set(tabId, {
      host: UrlHelper.formatDisplayHost(url),
      url,
      expiresAt: Date.now() + 10000
    });
  }
  private isAppLinkFallbackActive(tabId: string, url: string): boolean {
    const rec = this.appLinkFallbackByTab.get(tabId);
    if (!rec) { return false; }
    if (Date.now() > rec.expiresAt) {
      this.appLinkFallbackByTab.delete(tabId);
      return false;
    }
    return rec.url === url || (rec.host.length > 0 && rec.host === UrlHelper.formatDisplayHost(url));
  }
  private tryOpenHarmonyAppLink(url: string, onFallback: () => void): void {
    if (!this.privacyAccepted || this.isPageDisposed) {
      onFallback();
      return;
    }
    const ctx = this.hostContext();
    if (!ctx) {
      onFallback();
      return;
    }
    const seq = ++this.appLinkOpenSeq;
    try {
      const options: OpenLinkOptions = { appLinkingOnly: true };
      ctx.openLink(url, options).then(() => {
        if (this.isPageDisposed) { return; }
        this.showOmnibox = false;
        this.toast(tr('正在打开外部应用', 'Opening external app'));
      }).catch(() => {
        if (this.isPageDisposed || !this.privacyAccepted || seq !== this.appLinkOpenSeq) { return; }
        onFallback();
      });
    } catch (_e) {
      if (this.isPageDisposed || !this.privacyAccepted || seq !== this.appLinkOpenSeq) { return; }
      onFallback();
    }
  }
  private handleExternalScheme(tab: BrowserTab, url: string): boolean {
    if (!ResourceAccelerator.isExternalAppScheme(url)) { return false; }
    const decision = SitePermissionManager.resolveDecision(tab.url, 'app_launch', tab.isIncognito);
    SitePermissionManager.markTabPermissionObserved(tab.id, 'app_launch', decision);
    if (decision === 'block') {
      if (tab.id === this.activeTabId) { this.syncSitePermissionUiState(false); }
      this.showUndo(
        tr('已拦截外部应用唤起', 'Blocked external app launch'),
        () => this.launchExternalApp(url),
        tr('仍要打开', 'Open Anyway'),
        6000,
        false
      );
      return true;
    }
    this.requestExternalApp(tab, url);
    return true;
  }
  private requestExternalApp(tab: BrowserTab, url: string): void {
    this.showUndo(tr('此网站请求打开 App', 'This site wants to open an app'), () => this.launchExternalApp(url), tr('打开', 'Open'), 8000, false);
    if (!tab.isControllerAttached || !tab.hasController()) { return; }
    try {
      tab.controller.runJavaScript(
        '(function(){try{var m=document.querySelector(\'meta[property="al:android:app_name"]\')||document.querySelector(\'meta[property="al:ios:app_name"]\')||document.querySelector(\'meta[name="twitter:app:name:iphone"]\');return m?(m.getAttribute("content")||""):"";}catch(e){return "";}})()'
      ).then((raw: string) => {
        let name = (raw || '').trim();
        if (name.startsWith('"') && name.endsWith('"')) { try { name = JSON.parse(name) as string; } catch (_e) {} }
        name = name.trim();
        if (name.length === 0) { return; }
        this.showUndo(tr(`此网站请求打开 App：${name}`, `Open app: ${name}`), () => this.launchExternalApp(url), tr('打开', 'Open'), 8000, false);
      }).catch(() => {});
    } catch (_e) {}
  }
  private launchExternalApp(url: string): void {
    const trimmed = (url || '').trim();
    if (trimmed.length === 0 || ResourceAccelerator.isBlockedExternalLaunchScheme(trimmed) ||
      (!UrlHelper.isHttpUrl(trimmed) && !ResourceAccelerator.isExternalAppScheme(trimmed))) {
      return;
    }
    const ctx = this.hostContext();
    if (!ctx) { this.toast(tr('未找到可打开该链接的应用', 'No app found to open this link')); return; }
    const low = trimmed.toLowerCase();
    if (low.startsWith('http://') || low.startsWith('https://')) {
      try {
        const options: OpenLinkOptions = { appLinkingOnly: true };
        ctx.openLink(trimmed, options).then(() => {
          this.toast(tr('正在打开外部应用', 'Opening external app'));
        }).catch(() => {
          this.toast(tr('未找到可打开该链接的应用', 'No app found to open this link'));
        });
      } catch (_e) {
        this.toast(tr('未找到可打开该链接的应用', 'No app found to open this link'));
      }
      return;
    }
    this.launchExternalAppByWant(ctx, trimmed);
  }
  private launchExternalAppByWant(ctx: common.UIAbilityContext, url: string): void {
    try {
      const params: Record<string, Object> = { 'requestThawing': 1 };
      const want: Want = { action: 'ohos.want.action.viewData', uri: url, parameters: params };
      ctx.startAbility(want).then(() => {
        this.toast(tr('正在打开外部应用', 'Opening external app'));
      }).catch(() => {
        this.launchExternalAppByOpenLink(ctx, url);
      });
    } catch (_e) {
      this.launchExternalAppByOpenLink(ctx, url);
    }
  }
  private launchExternalAppByOpenLink(ctx: common.UIAbilityContext, url: string): void {
    try {
      const options: OpenLinkOptions = { appLinkingOnly: false, hideFailureTipDialog: true };
      ctx.openLink(url, options).then(() => {
        this.toast(tr('正在打开外部应用', 'Opening external app'));
      }).catch(() => {
        this.launchExternalAppWithPicker(ctx, url);
      });
    } catch (_e) {
      this.launchExternalAppWithPicker(ctx, url);
    }
  }
  private launchExternalAppWithPicker(ctx: common.UIAbilityContext, url: string): void {
    try {
      const want: Want = {
        action: 'ohos.want.action.viewData', entities: ['entity.system.browsable'], uri: url,
        parameters: { 'ohos.ability.params.showDefaultPicker': true, 'ability.params.showDefaultPicker': true }
      };
      ctx.startAbility(want).then(() => {
        this.toast(tr('正在打开外部应用', 'Opening external app'));
      }).catch(() => {
        this.toast(tr('未找到可打开该链接的应用', 'No app found to open this link'));
      });
    } catch (_e) {
      this.toast(tr('未找到可打开该链接的应用', 'No app found to open this link'));
    }
  }
  private startTabRefresh(t: BrowserTab, c: webview.WebviewController): boolean {
    try {
      t.loadError = ''; t.isLoading = true; t.isReaderMode = false; t.progress = 15;
      c.refresh();
      this.armRefreshWatchdog(t);
      this.syncState();
      return true;
    } catch (_e) { return false; }
  }
  private prepareTabForSleep(t: BrowserTab): void {
    this.cancelAiDomInject(t.id);
    this.detachAllWebBridges(t);
    TabPreviewCache.clearFavicon(t.id);
  }
  private disposeTab(t: BrowserTab): void {
    this.cancelAiDomInject(t.id, true);
    this.appLinkFallbackByTab.delete(t.id);
    if (t.isControllerAttached && t.hasController()) { try { t.controller.onInactive(); t.controller.stopAllMedia(); } catch (_e) {} }
    this.detachAllWebBridges(t);
    t.isWebActive = null; TabPreviewCache.removeTab(t.id); AdBlocker.removeTab(t.id);
    SitePermissionManager.clearTabVolatileState(t.id); this.cancelPendingPermissionsForTab(t.id);
    if (ENABLE_MEDIA_SNIFFER) { MediaSniffer.removeTab(t.id); }
  }
  private pickFallbackTabIdAfterClose(closedIdx: number, closedIncognito: boolean): string {
    if (this.tabs.length === 0) { return ''; }
    // Prefer the previous tab in the same group (normal/incognito), then next in the same group, else last remaining tab.
    for (let i = Math.min(closedIdx - 1, this.tabs.length - 1); i >= 0; i--) {
      if (this.tabs[i].isIncognito === closedIncognito) { return this.tabs[i].id; }
    }
    for (let i = Math.max(0, closedIdx); i < this.tabs.length; i++) {
      if (this.tabs[i].isIncognito === closedIncognito) { return this.tabs[i].id; }
    }
    return this.tabs[this.tabs.length - 1].id;
  }
  private toggleTabLock(id: string): void {
    const target = this.tabs.find((t: BrowserTab) => t.id === id);
    if (!target) { return; }
    target.isLocked = !target.isLocked;
    fireHaptic(HAPTIC_TICK);
    this.syncState();
    this.persistSession();
    this.toast(target.isLocked ? tr('已锁定标签页，防止误关', 'Tab locked') : tr('已解锁标签页', 'Tab unlocked'));
  }
  private closeTab(id: string): void {
    const wasInSwitcher = this.showTabSwitcher;
    const closedIdx = this.tabs.findIndex((t: BrowserTab) => t.id === id);
    const closed = closedIdx >= 0 ? this.tabs[closedIdx] : undefined;
    if (closed && !canCloseTab(closed)) {
      fireHaptic(HAPTIC_TICK);
      this.toast(tr('该标签页已锁定，请先解锁后再关闭', 'This tab is locked. Unlock it before closing.'));
      return;
    }
    if (closed) {
      if (!closed.isIncognito && !closed.isNewTab && closed.url.length > 0) {
        this.pushRecentlyClosed(closed);
        const snapUrl = closed.url; const snapTitle = UrlHelper.displayTitle(closed.title, closed.url); const snapDesktop = closed.isDesktopMode;
        this.showUndo(tr(`已关闭「${snapTitle}」`, `Closed "${snapTitle}"`), () => {
          const restored = this.makeTab(snapUrl, false, snapDesktop, snapTitle);
          const idx = Math.max(0, Math.min(this.tabs.length, closedIdx));
          this.tabs = [...this.tabs.slice(0, idx), restored, ...this.tabs.slice(idx)];
          this.activateTab(restored.id, this.showTabSwitcher);
        });
      }
      if (this.activePlayingMedia !== null && this.activePlayingTabId === closed.id && closed.isIncognito) {
        this.closeMediaPlayer();
      }
      this.disposeTab(closed);
    }
    this.tabs = this.tabs.filter((t: BrowserTab) => t.id !== id);
    if (closed?.isIncognito) { this.clearIncognitoSessionIfEmpty(this.tabs); }
    if (this.tabs.length === 0) { this.createTab('', false, true); return; }
    if (this.activeTabId === id) {
      const nextId = this.pickFallbackTabIdAfterClose(closedIdx, closed ? closed.isIncognito : false);
      this.activateTab(nextId, wasInSwitcher);
    } else {
      this.syncState(); this.persistSession();
    }
  }
  private closeGroup(incognito: boolean): void {
    const part = partitionTabsForGroupClear(this.tabs, incognito);
    if (part.closedTabs.length === 0) {
      if (part.lockedKeptCount > 0) {
        fireHaptic(HAPTIC_TICK);
        this.toast(tr(`当前全部 ${part.lockedKeptCount} 个标签页均已锁定，请先解锁后再清空`, `All ${part.lockedKeptCount} tabs are locked. Unlock them first.`));
      }
      return;
    }
    const closedIds: Set<string> = new Set<string>();
    for (let i = 0; i < part.closedTabs.length; i++) {
      const t = part.closedTabs[i]; closedIds.add(t.id);
      if (!incognito) { this.pushRecentlyClosed(t); }
      this.disposeTab(t);
    }
    const keep = part.keptTabs;
    if (incognito && !this.clearIncognitoSessionIfEmpty(keep) &&
      this.activePlayingMedia !== null && closedIds.has(this.activePlayingTabId)) {
      this.closeMediaPlayer();
    }
    this.tabs = keep;
    if (keep.length === 0) { this.createTab('', false, true); }
    else if (!keep.some((t: BrowserTab) => t.id === this.activeTabId)) {
      const sameGroup = keep.filter((t: BrowserTab) => t.isIncognito === incognito);
      const nextTab = sameGroup.length > 0 ? sameGroup[sameGroup.length - 1] : keep[keep.length - 1];
      this.activateTab(nextTab.id, this.showTabSwitcher);
    } else { this.syncState(); this.persistSession(); }
    if (part.lockedKeptCount > 0) {
      this.toast(tr(`已关闭 ${part.closedTabs.length} 个标签页，保留 ${part.lockedKeptCount} 个已锁定标签`, `Closed ${part.closedTabs.length} tabs, kept ${part.lockedKeptCount} locked`));
    } else {
      this.toast(incognito ? tr('已关闭全部无痕标签页', 'Closed all incognito tabs') : tr('已关闭全部标签页', 'Closed all tabs'));
    }
  }
  private applyMemory(): number {
    const autoMaxLive = (this.layout.formFactor === 'fold_expanded' ||
      this.layout.formFactor === 'fold_half' ||
      this.layout.formFactor === 'tablet_wide') ? 6 : 4;
    return KernelOptimizer.applyMemorySaver(
      this.tabs, this.activeTabId, true, autoMaxLive,
      (tab: BrowserTab) => this.prepareTabForSleep(tab)
    );
  }

  private recordOmniboxRecent(rawInput: string, resolvedUrl: string, queryHint?: string): void {
    this.ensureSecondaryHydrated();
    const active = this.activeTab();
    if (active !== null && active.isIncognito) { return; }
    const trimmed = (rawInput || '').trim();
    if (trimmed.length === 0 || resolvedUrl.length === 0) { return; }
    const hasSearchHint = typeof queryHint === 'string' && queryHint.trim().length > 0;
    const isUrl = !hasSearchHint && UrlHelper.looksLikeUrl(trimmed);
    const kind: 'search' | 'url' = isUrl ? 'url' : 'search';
    const label = hasSearchHint ? queryHint!.trim() : (isUrl ? (UrlHelper.formatDisplayHost(resolvedUrl) || trimmed) : trimmed);
    const dedupeKey = kind === 'search' ? label.toLowerCase() : resolvedUrl;
    const filtered = this.omniboxRecent.filter((item: OmniboxRecentEntry) => {
      if (item.kind !== kind) { return true; }
      return (kind === 'search' ? item.query.toLowerCase() : item.targetUrl) !== dedupeKey;
    });
    const entry: OmniboxRecentEntry = {
      id: `ob_${Date.now()}_${Math.floor(Math.random() * 999)}`,
      kind,
      query: label,
      targetUrl: resolvedUrl,
      visitedAt: Date.now()
    };
    this.omniboxRecent = [entry, ...filtered].slice(0, 30);
    StorageService.saveOmniboxRecent(this.omniboxRecent);
  }

  private deleteOmniboxRecent(id: string): void {
    this.omniboxRecent = this.omniboxRecent.filter((e: OmniboxRecentEntry) => e.id !== id);
    StorageService.saveOmniboxRecent(this.omniboxRecent);
  }

  private clearOmniboxRecent(): void {
    if (this.omniboxRecent.length === 0) { return; }
    const prev = this.omniboxRecent.slice();
    this.omniboxRecent = [];
    StorageService.saveOmniboxRecent([]);
    this.showUndo(tr('已清空最近搜索与访问记录', 'Cleared recent searches & visits'), () => {
      this.omniboxRecent = prev;
      StorageService.saveOmniboxRecent(prev);
    });
  }

  private navigateFromOmnibox(raw: string, queryHint?: string): void {
    const url = UrlHelper.resolveInput(raw, this.settings.searchEngine, this.settings.customSearchEngineName, this.settings.customSearchEngineTemplate);
    if (url.length === 0) { return; }
    this.recordOmniboxRecent(raw, url, queryHint);
    this.navigate(raw);
  }

  private navigate(raw: string, skipAppLink: boolean = false): void {
    const url = UrlHelper.resolveInput(raw, this.settings.searchEngine, this.settings.customSearchEngineName, this.settings.customSearchEngineTemplate); if (url.length === 0) { return; }
    if (url.trim().toLowerCase().startsWith('file:') && !this.isAllowedOfflineArchiveUrl(url)) {
      this.toast(tr('已阻止访问非离线归档的本地文件', 'Blocked access to non-archive local file'));
      return;
    }
    if (!skipAppLink && ResourceAccelerator.isOfficialHarmonyAppLink(url)) {
      this.showOmnibox = false;
      this.tryOpenHarmonyAppLink(url, () => this.navigate(url, true));
      return;
    }
    const active = this.activeTab();
    if (active === null) {
      const created = this.createTab(url, false, true);
      if (skipAppLink) { this.markAppLinkFallback(created.id, url); }
      return;
    }
    if (skipAppLink) { this.markAppLinkFallback(active.id, url); }
    if (this.showFindBar) { this.closeFind(); }
    this.showOmnibox = false; this.restoreActiveWebIfNeeded(); this.isToolbarVisible = true; this.isToolbarCollapsed = false; this.isToolbarManuallyCollapsed = false; this.showScrollTopFab = false; this.lastScrollY = 0; this.scrollAccum = 0; this.scrollTopAccum = 0; this.scrollTopSuppressUntil = 0;
    const wasArchive = this.isAllowedOfflineArchiveUrl(active.url);
    const nextArchive = this.isAllowedOfflineArchiveUrl(url);
    const fileAccessBoundaryChanged = !active.isNewTab && (wasArchive !== nextArchive);
    const prevHost = active.committedHost.length > 0 ? active.committedHost : UrlHelper.formatDisplayHost(active.url);
    const nextDisplayHost = UrlHelper.formatDisplayHost(url);
    active.navSeq++;
    active.lastBrowserNavAt = Date.now();
    if (prevHost !== nextDisplayHost) {
      active.themeColor = '';
      active.themeColorNativeDark = false;
      this.clearThemeSampleTimers();
    }
    active.committedHost = nextDisplayHost;
    active.isReaderMode = false; active.url = url; active.title = nextDisplayHost;
    active.isLoading = true; active.progress = 12; active.loadError = ''; active.lastActiveTime = Date.now();
    if (this.privacyAccepted) { KernelOptimizer.preconnectUrl(url); }
    if (active.isNewTab) {
      active.isNewTab = false; active.isSleeping = false;
      this.applyMemory();
    } else if (fileAccessBoundaryChanged || tabNeedsWebRecovery(active)) {
      KernelOptimizer.prepareTabForRecreate(active, (t: BrowserTab) => this.detachAllWebBridges(t), active.isRenderUnresponsive);
      this.applyMemory();
    } else {
      try { active.controller.loadUrl(url); } catch (_e) {
        KernelOptimizer.prepareTabForRecreate(active, (t: BrowserTab) => this.detachAllWebBridges(t), false);
        this.applyMemory();
      }
    }
    this.syncState(); this.persistSession();
  }
  private scrollActivePageToTop(): void {
    this.showScrollTopFab = false;
    this.scrollTopAccum = 0;
    this.scrollTopSuppressUntil = Date.now() + 950;
    this.withCtrl((c: webview.WebviewController) => { ReaderModeEngine.scrollToTop(c); });
  }
  private reloadOrStop(): void {
    const t = this.activeTab();
    if (t === null || t.isNewTab || t.url.length === 0) { return; }
    if (tabNeedsWebRecovery(t) || t.loadError.length > 0) {
      this.reviveTab(t, true, t.isRenderUnresponsive);
      return;
    }
    if (t.isLoading) {
      this.clearRefreshWatchdogForTab(t.id);
      try { t.controller.stop(); } catch (_e) {}
      t.isLoading = false;
      this.syncState();
      return;
    }
    if (!this.startTabRefresh(t, t.controller)) {
      this.reviveTab(t, true, false);
    }
  }
  private triggerPullRefresh(): void {
    const a = this.activeTab();
    if (a === null || a.isNewTab || a.url.length === 0) {
      this.isPullRefreshing = false; return;
    }
    if (tabNeedsWebRecovery(a) || a.loadError.length > 0) {
      this.reviveTab(a, true, a.isRenderUnresponsive);
    } else if (!this.startTabRefresh(a, a.controller)) {
      this.reviveTab(a, true, false);
    }
    if (this.pullTimerId !== -1) { clearTimeout(this.pullTimerId); }
    this.pullTimerId = setTimeout(() => { this.pullTimerId = -1; this.isPullRefreshing = false; }, 1200);
  }
  private toggleDesktop(): void {
    const a = this.activeTab(); if (a === null || a.isNewTab) { return; }
    a.isDesktopMode = !a.isDesktopMode;
    if (tabNeedsWebRecovery(a)) {
      this.reviveTab(a, true, a.isRenderUnresponsive);
    } else if (a.isControllerAttached) {
      UserAgentManager.applyToController(a.controller, a.isDesktopMode);
      if (!this.startTabRefresh(a, a.controller)) { this.reviveTab(a, true, false); }
    }
    this.syncState(); this.toast(a.isDesktopMode ? tr('已切换至桌面版网站', 'Switched to desktop site') : tr('已切换回移动版网页', 'Switched to mobile site'));
  }
  private toggleReader(): void {
    this.withCtrl((c: webview.WebviewController, t: BrowserTab) => {
      ReaderModeEngine.toggleReaderMode(c, this.palette.isDark, DEFAULT_READER_FONT_PX).then((on: boolean) => {
        t.isReaderMode = on;
        if (t.id === this.activeTabId) {
          this.showScrollTopFab = false; this.scrollTopAccum = 0; this.scrollTopSuppressUntil = 0;
          this.scrollAccum = 0; this.lastScrollY = 0; this.isPageScrolled = false;
          if (this.showFindBar && this.findKeyword.trim().length > 0) {
            this.performFindInPage(this.findKeyword);
          }
        }
        this.syncState(); this.toast(on ? tr('已开启阅读模式', 'Reader mode enabled') : tr('已退出阅读模式', 'Exited reader mode'));
        this.scheduleThemeColorSample(t, 80);
      });
    });
  }
  private toggleTabMute(): void {
    const a = this.activeTab(); if (a === null || a.isNewTab) { return; }
    a.isMuted = !a.isMuted;
    if (a.isControllerAttached) { try { a.controller.setAudioMuted(a.isMuted); } catch (_e) {} }
    this.syncState(); this.toast(a.isMuted ? tr('已静音当前标签页', 'Tab muted') : tr('已取消标签页静音', 'Tab unmuted'));
  }
  private sharePage(title: string, url: string): void {
    if (url && url.length > 0 && !ShareService.shareWebPage(this.hostContext(), title, url)) { this.copyText(url); }
  }
  private clearHistoryByRange(range: HistoryClearRange): void {
    this.ensureSecondaryHydrated();
    if (range === 'all') { this.history = []; StorageService.saveHistory([]); this.toast(tr('已清空全部历史记录', 'Cleared all history')); return; }
    const cutoff = range === 'hour' ? Date.now() - 3600000 : getTodayStartMs();
    const before = this.history.length; this.history = this.history.filter((h: HistoryItem) => h.visitedAt < cutoff);
    StorageService.saveHistory(this.history); const removed = before - this.history.length;
    this.toast(removed > 0 ? tr(`已清除 ${removed} 条历史记录`, `Cleared ${removed} history entries`) : tr('该时间段内无历史记录', 'No history in this time range'));
  }
  private authorizeSystemDownloadDir(): void {
    this.ensureSecondaryHydrated();
    this.downloadManager.requestSystemDownloadDir(this.hostContext()).then((dir: string) => {
      this.usingSystemDownloadDir = this.downloadManager.isUsingSystemDownloadDir();
      this.downloadDirLabel = this.downloadManager.getDisplayDownloadDir();
      this.toast(dir.length > 0 ? tr('已授权：下载文件将默认保存至系统「下载」文件夹', 'Authorized: Downloads will save to system Downloads folder') : tr('未授予系统下载目录权限，暂使用应用目录', 'System Downloads permission not granted; using app storage'));
    });
  }
  private resumeOrRetryDownload(guid: string): void {
    if (this.downloadManager.resume(guid)) { return; }
    const rec = this.downloadManager.getRecordByGuid(guid);
    if (rec !== null && rec.url.startsWith('http')) {
      this.withCtrl((c: webview.WebviewController) => { c.startDownload(rec.url); }); this.toast(tr(`正在重新下载：${rec.fileName}`, `Redownloading: ${rec.fileName}`));
    }
  }
  private toggleWhitelist(): void {
    const a = this.activeTab(); if (a === null || a.isNewTab || a.url.length === 0) { return; }
    if (a.isIncognito) {
      const wl = AdBlocker.toggleIncognitoWhitelist(a.url);
      if (wl) {
        this.cancelAiDomInject(a.id);
        AdBlocker.clearTabAiHiddenCount(a.id);
        if (a.id === this.activeTabId) { this.activeAiHiddenCount = 0; }
      }
      this.syncAdBlockUiState();
      if (tabNeedsWebRecovery(a)) {
        this.reviveTab(a, true, a.isRenderUnresponsive);
      } else if (a.isControllerAttached) {
        AdBlocker.applyControllerAdsBlock(a.controller, a.url, true);
        this.syncTabCosmetic(a);
        if (wl) { try { a.controller.runJavaScript(AdBlocker.getAiStopAndRestoreScript()).catch(() => {}); } catch (_e) {} }
        if (!this.startTabRefresh(a, a.controller)) { this.reviveTab(a, true, false); }
      }
      this.syncState();
      this.toast(wl ? tr('已在当前无痕会话生效，关闭无痕标签后自动清除', 'Paused protection for this site in Incognito') : tr('已恢复当前无痕会话的网页净化防护', 'Restored protection in Incognito'));
      return;
    }
    const targetHost = AdBlockRuleEngine.normalizeHost(a.url);
    const wl = AdBlocker.toggleWhitelist(a.url); StorageService.saveAdBlockWhitelist(AdBlocker.getWhitelistArray());
    this.syncAdBlockUiState();
    this.syncMountedTabsForHost(targetHost);
    if (tabNeedsWebRecovery(a)) {
      this.reviveTab(a, true, a.isRenderUnresponsive);
    } else if (a.isControllerAttached) {
      if (!this.startTabRefresh(a, a.controller)) { this.reviveTab(a, true, false); }
    }
    this.syncState();
    this.toast(wl ? tr('已将此站点加入防护白名单', 'Site added to allowlist') : tr('已恢复此站点的网页净化与广告拦截', 'Restored ad protection for this site'));
  }
  private markBookmarksMutated(deletedUrl: string = ''): void {
    this.bookmarkMutationSeq++;
    if (deletedUrl.length > 0) {
      this.bookmarkTombstones = WebDavSyncService.recordDeletionTombstone(this.bookmarkTombstones, deletedUrl);
      StorageService.saveBookmarkTombstones(this.bookmarkTombstones);
    }
    this.webDavLocalDirty = true;
    if (this.webDavConfig.enabled && !this.webDavConfig.localDirty) {
      const dirtyCfg = cloneWebDavConfig(this.webDavConfig);
      dirtyCfg.localDirty = true;
      this.webDavConfig = dirtyCfg;
      StorageService.saveWebDavConfig(dirtyCfg);
    }
    if (this.privacyAccepted && this.webDavConfig.enabled && this.webDavConfig.autoSync) {
      if (this.showWebDavSyncSheet) {
        this.webDavPendingResync = true;
      } else {
        this.scheduleDebouncedWebDavSync(3500);
      }
    }
  }
  private scheduleDebouncedWebDavSync(delayMs: number): void {
    if (this.webDavDebounceTimerId !== -1) { clearTimeout(this.webDavDebounceTimerId); }
    this.webDavDebounceTimerId = setTimeout(() => {
      this.webDavDebounceTimerId = -1;
      if (this.isPageDisposed || !this.privacyAccepted || !this.webDavConfig.enabled || !this.webDavConfig.autoSync) { return; }
      if (this.showWebDavSyncSheet) {
        this.webDavPendingResync = true;
        return;
      }
      this.runWebDavSync('merge', true);
    }, delayMs);
  }
  private maybeTriggerSilentWebDavCheck(): void {
    if (!this.privacyAccepted || !this.secondaryHydrated || this.isPageDisposed) { return; }
    if (!this.webDavConfig.enabled || !this.webDavConfig.autoSync || this.webDavSyncing) { return; }
    if (this.showWebDavSyncSheet) {
      if (this.webDavLocalDirty || this.webDavConfig.localDirty) { this.webDavPendingResync = true; }
      return;
    }
    const isDirty = this.webDavLocalDirty || this.webDavConfig.localDirty;
    if (!isDirty && Date.now() - this.webDavConfig.lastSyncAt < 60000) { return; }
    this.runWebDavSync('merge', true);
  }
  private toggleWebDavAutoSync(enabled: boolean): void {
    const next = cloneWebDavConfig(this.webDavConfig);
    next.autoSync = enabled;
    this.webDavConfig = next;
    StorageService.saveWebDavConfig(next);
    if (!enabled) {
      if (this.webDavDebounceTimerId !== -1) { clearTimeout(this.webDavDebounceTimerId); this.webDavDebounceTimerId = -1; }
      this.webDavPendingResync = false;
    }
  }
  private dismissWebDavSyncSheet(): void {
    try { this.getUIContext().getFocusController().clearFocus(); } catch (_e) {}
    this.showWebDavSyncSheet = false;
    if (this.webDavPendingResync && !this.webDavSyncing && this.webDavConfig.enabled && this.webDavConfig.autoSync) {
      this.webDavPendingResync = false;
      this.scheduleDebouncedWebDavSync(1200);
    }
  }
  private runWebDavSync(mode: WebDavSyncMode, silent: boolean, overrideCfg?: WebDavSyncConfig, newPassword: string = ''): void {
    if (!this.privacyAccepted || this.isPageDisposed) { return; }
    this.ensureSecondaryHydrated();
    if (this.webDavSyncing) {
      if (silent) { this.webDavPendingResync = true; }
      else { this.toast(tr('正在同步中，请稍候', 'Syncing, please wait...')); }
      return;
    }
    let activeCfg = cloneWebDavConfig(overrideCfg !== undefined ? overrideCfg : this.webDavConfig);
    activeCfg.deviceId = WebDavSyncService.ensureDeviceId(activeCfg.deviceId);
    if (overrideCfg !== undefined) {
      if (this.webDavDebounceTimerId !== -1) { clearTimeout(this.webDavDebounceTimerId); this.webDavDebounceTimerId = -1; }
      if (newPassword.length > 0 && !WebDavSyncService.savePassword(newPassword)) {
        if (!silent) { this.toast(tr('密码未能写入系统安全库，重启后可能需要重新输入', 'Could not save password to Asset Store; re-entry may be needed after restart')); }
      }
      this.webDavConfig = activeCfg;
      StorageService.saveWebDavConfig(activeCfg);
    }
    const pwd = newPassword.length > 0 ? newPassword : WebDavSyncService.loadPassword();
    if (pwd.length === 0) {
      const errCfg = cloneWebDavConfig(this.webDavConfig);
      errCfg.lastError = tr('未找到已保存的 WebDAV 密码，请重新输入', 'Saved WebDAV password not found. Please re-enter it.');
      this.webDavConfig = errCfg;
      StorageService.saveWebDavConfig(errCfg);
      if (!silent) { this.toast(errCfg.lastError); }
      return;
    }
    this.webDavSyncing = true;
    const gen = ++this.webDavGeneration;
    const startMutationSeq = this.bookmarkMutationSeq;
    const dirtySnapshot = this.webDavLocalDirty || activeCfg.localDirty || overrideCfg !== undefined;
    const bookmarksSnap = this.bookmarks.slice();
    const tombstonesSnap = this.bookmarkTombstones.slice();

    WebDavSyncService.syncBookmarks(activeCfg, pwd, bookmarksSnap, tombstonesSnap, dirtySnapshot, mode)
      .then((res: WebDavSyncResult) => {
        if (this.isPageDisposed || gen !== this.webDavGeneration) { return; }
        this.webDavSyncing = false;
        const nextCfg = cloneWebDavConfig(this.webDavConfig);
        if (res.ok) {
          const mutatedDuringSync = this.bookmarkMutationSeq !== startMutationSeq;
          if (res.localChanged) {
            if (mutatedDuringSync && mode === 'merge') {
              const remoteShadow = WebDavSyncService.parseRemotePayload(
                WebDavSyncService.serializePayload(res.bookmarks, res.tombstones, nextCfg.deviceId, res.syncedAt)
              );
              const remerged = WebDavSyncService.mergeBookmarks(this.bookmarks, this.bookmarkTombstones, remoteShadow, Date.now());
              this.bookmarks = remerged.bookmarks;
              this.bookmarkTombstones = remerged.tombstones;
            } else {
              this.bookmarks = res.bookmarks;
              this.bookmarkTombstones = res.tombstones;
            }
            StorageService.saveBookmarks(this.bookmarks);
            StorageService.saveBookmarkTombstones(this.bookmarkTombstones);
          } else if (!mutatedDuringSync && res.tombstones.length !== this.bookmarkTombstones.length) {
            this.bookmarkTombstones = res.tombstones;
            StorageService.saveBookmarkTombstones(this.bookmarkTombstones);
          }
          nextCfg.lastSyncAt = res.syncedAt;
          nextCfg.lastEtag = res.etag;
          nextCfg.lastError = '';
          nextCfg.lastSummary = res.summary;
          if (mode === 'force_pull') {
            this.webDavLocalDirty = false;
            this.webDavPendingResync = false;
            nextCfg.localDirty = false;
            nextCfg.lastSyncedFingerprint = res.fingerprint;
          } else if (mutatedDuringSync) {
            this.webDavLocalDirty = true;
            this.webDavPendingResync = true;
            nextCfg.localDirty = true;
            nextCfg.lastSyncedFingerprint = res.fingerprint;
          } else {
            this.webDavLocalDirty = false;
            nextCfg.localDirty = false;
            nextCfg.lastSyncedFingerprint = res.fingerprint;
          }
          this.webDavConfig = nextCfg;
          StorageService.saveWebDavConfig(nextCfg);
          if (!silent) {
            fireHaptic(HAPTIC_TICK);
            this.toast(res.summary);
          }
        } else {
          nextCfg.lastError = res.error;
          this.webDavConfig = nextCfg;
          StorageService.saveWebDavConfig(nextCfg);
          if (!silent) { this.toast(res.error); }
        }
        if (this.webDavPendingResync && !this.showWebDavSyncSheet && this.webDavConfig.enabled && this.webDavConfig.autoSync) {
          this.webDavPendingResync = false;
          this.scheduleDebouncedWebDavSync(1200);
        }
      })
      .catch(() => {
        if (this.isPageDisposed || gen !== this.webDavGeneration) { return; }
        this.webDavSyncing = false;
        const nextCfg = cloneWebDavConfig(this.webDavConfig);
        nextCfg.lastError = tr('同步异常，请稍后重试', 'Sync failed. Please try again later.');
        this.webDavConfig = nextCfg;
        StorageService.saveWebDavConfig(nextCfg);
        if (!silent) { this.toast(nextCfg.lastError); }
      });
  }
  private disconnectWebDav(): void {
    this.webDavGeneration++;
    if (this.webDavDebounceTimerId !== -1) { clearTimeout(this.webDavDebounceTimerId); this.webDavDebounceTimerId = -1; }
    WebDavSyncService.cancelActive();
    WebDavSyncService.deletePassword();
    this.webDavSyncing = false;
    this.webDavLocalDirty = false;
    this.webDavPendingResync = false;
    const next = cloneWebDavConfig(this.webDavConfig);
    next.enabled = false;
    next.lastEtag = '';
    next.lastError = '';
    next.lastSummary = '';
    next.lastSyncAt = 0;
    next.localDirty = false;
    next.lastSyncedFingerprint = '';
    this.webDavConfig = next;
    StorageService.saveWebDavConfig(next);
    this.toast(tr('已断开 WebDAV 并清除本地凭证', 'Disconnected WebDAV & cleared credentials'));
  }

  private toggleBookmark(): void {
    this.ensureSecondaryHydrated();
    if (this.activeIsNewTab || this.activeUrl.length === 0) { return; }
    const activeKey = BookmarkPortabilityService.normalizeDedupKey(this.activeUrl);
    const exists = this.bookmarks.some((b: BookmarkItem) => BookmarkPortabilityService.normalizeDedupKey(b.url) === activeKey);
    const now = Date.now();
    const effUpdatedAt = WebDavSyncService.resolveEffectiveUpdatedAt(this.bookmarkTombstones, this.activeUrl, now);
    this.bookmarks = exists
      ? this.bookmarks.filter((b: BookmarkItem) => BookmarkPortabilityService.normalizeDedupKey(b.url) !== activeKey)
      : [{ id: `bm_${now}`, title: UrlHelper.displayTitle(this.activeTitle, this.activeUrl), url: this.activeUrl, createdAt: now, updatedAt: effUpdatedAt }, ...this.bookmarks];
    StorageService.saveBookmarks(this.bookmarks);
    this.markBookmarksMutated(exists ? this.activeUrl : '');
    this.toast(exists ? tr('已取消收藏书签', 'Removed bookmark') : tr('已添加到书签', 'Bookmarked'));
  }
  private deleteBookmarkWithUndo(id: string): void {
    const idx = this.bookmarks.findIndex((b: BookmarkItem) => b.id === id);
    if (idx < 0) { return; }
    const removed = this.bookmarks[idx];
    const beforeTombs = this.bookmarkTombstones.slice();
    this.bookmarks = this.bookmarks.filter((b: BookmarkItem) => b.id !== id);
    StorageService.saveBookmarks(this.bookmarks);
    this.markBookmarksMutated(removed.url);
    this.showUndo(tr(`已删除书签「${UrlHelper.displayTitle(removed.title, removed.url)}」`, `Deleted bookmark "${UrlHelper.displayTitle(removed.title, removed.url)}"`), () => {
      const cur = this.bookmarks;
      const pos = Math.max(0, Math.min(cur.length, idx));
      const effUpdatedAt = WebDavSyncService.resolveEffectiveUpdatedAt(this.bookmarkTombstones, removed.url, Date.now());
      const restored: BookmarkItem = {
        id: removed.id, title: removed.title, url: removed.url,
        createdAt: removed.createdAt, updatedAt: effUpdatedAt, folder: removed.folder
      };
      this.bookmarks = [...cur.slice(0, pos), restored, ...cur.slice(pos)];
      StorageService.saveBookmarks(this.bookmarks);
      this.bookmarkTombstones = beforeTombs;
      StorageService.saveBookmarkTombstones(beforeTombs);
      this.markBookmarksMutated();
    });
  }
  private importBookmarks(): void {
    this.ensureSecondaryHydrated();
    if (this.bookmarkPortingMode.length > 0) { return; }
    this.bookmarkPortingMode = 'import';
    BookmarkPortabilityService.importWithPicker(this.hostContext()).then((res) => {
      this.bookmarkPortingMode = '';
      if (res.status === 'cancelled') { return; }
      if (res.status !== 'ok') { this.toast(res.message || tr('导入书签失败', 'Bookmark import failed')); return; }
      const before = this.bookmarks.slice();
      const beforeKeys: Set<string> = new Set<string>();
      for (let i = 0; i < before.length; i++) {
        beforeKeys.add(BookmarkPortabilityService.normalizeDedupKey(before[i].url));
      }
      const now = Date.now();
      const merged = BookmarkPortabilityService.mergeImportedBookmarks(before, res.items, now);
      if (merged.addedCount === 0 && merged.updatedFolderCount === 0) {
        this.toast(tr(`所选文件中的 ${res.items.length} 条书签均已存在`, `All ${res.items.length} bookmarks in file already exist`));
        return;
      }
      // Ensure imported bookmarks strictly outrank any pre-existing deletion tombstones for those URLs
      const stampedMerged: BookmarkItem[] = merged.merged.map((bm: BookmarkItem): BookmarkItem => {
        const eff = WebDavSyncService.resolveEffectiveUpdatedAt(this.bookmarkTombstones, bm.url, bm.updatedAt ?? now);
        return eff !== bm.updatedAt
          ? { id: bm.id, title: bm.title, url: bm.url, createdAt: bm.createdAt, updatedAt: eff, folder: bm.folder }
          : bm;
      });
      const addedUrls: string[] = [];
      for (let i = 0; i < stampedMerged.length; i++) {
        const k = BookmarkPortabilityService.normalizeDedupKey(stampedMerged[i].url);
        if (!beforeKeys.has(k)) { addedUrls.push(stampedMerged[i].url); }
      }
      this.bookmarks = stampedMerged;
      StorageService.saveBookmarks(stampedMerged);
      this.markBookmarksMutated();
      fireHaptic(HAPTIC_TICK);
      let summary = '';
      if (merged.addedCount > 0 && merged.updatedFolderCount > 0) {
        summary = tr(`已导入 ${merged.addedCount} 条书签，并恢复 ${merged.updatedFolderCount} 条文件夹分类`, `Imported ${merged.addedCount} bookmarks & restored ${merged.updatedFolderCount} folders`);
      } else if (merged.addedCount === 0 && merged.updatedFolderCount > 0) {
        summary = tr(`已为 ${merged.updatedFolderCount} 条已有书签恢复文件夹结构`, `Restored folder structure for ${merged.updatedFolderCount} bookmarks`);
      } else if (merged.skippedCount > 0) {
        summary = tr(`已导入 ${merged.addedCount} 条书签（跳过 ${merged.skippedCount} 条重复）`, `Imported ${merged.addedCount} bookmarks (${merged.skippedCount} duplicates skipped)`);
      } else {
        summary = tr(`已导入 ${merged.addedCount} 条书签`, `Imported ${merged.addedCount} bookmarks`);
      }
      this.showUndo(summary, () => {
        const undoNow = Date.now();
        let nextTombs = this.bookmarkTombstones;
        for (let i = 0; i < addedUrls.length; i++) {
          nextTombs = WebDavSyncService.recordDeletionTombstone(nextTombs, addedUrls[i], undoNow);
        }
        this.bookmarkTombstones = nextTombs;
        StorageService.saveBookmarkTombstones(nextTombs);
        const restoredBefore: BookmarkItem[] = before.map((bm: BookmarkItem): BookmarkItem => ({
          id: bm.id, title: bm.title, url: bm.url, createdAt: bm.createdAt, updatedAt: undoNow, folder: bm.folder
        }));
        this.bookmarks = restoredBefore;
        StorageService.saveBookmarks(restoredBefore);
        this.markBookmarksMutated();
      });
    }).catch(() => {
      this.bookmarkPortingMode = '';
      this.toast(tr('导入书签失败', 'Bookmark import failed'));
    });
  }
  private exportBookmarks(): void {
    this.ensureSecondaryHydrated();
    if (this.bookmarkPortingMode.length > 0) { return; }
    if (this.bookmarks.length === 0) { this.toast(tr('暂无可导出的书签', 'No bookmarks to export')); return; }
    this.bookmarkPortingMode = 'export';
    BookmarkPortabilityService.exportWithPicker(this.hostContext(), this.bookmarks).then((res) => {
      this.bookmarkPortingMode = '';
      if (res.status === 'cancelled') { return; }
      if (res.status !== 'ok') { this.toast(res.message || tr('导出书签失败', 'Bookmark export failed')); return; }
      fireHaptic(HAPTIC_TICK);
      this.toast(tr(`已导出 ${res.count} 条书签（${res.fileName}）`, `Exported ${res.count} bookmarks (${res.fileName})`));
    }).catch(() => {
      this.bookmarkPortingMode = '';
      this.toast(tr('导出书签失败', 'Bookmark export failed'));
    });
  }
  private deleteItemWithUndo<T extends NamedUrlItem>(items: T[], id: string, label: string, apply: (next: T[]) => void, getLatest: () => T[]): void {
    const idx = items.findIndex((x: T) => x.id === id); if (idx < 0) { return; }
    const removed = items[idx]; apply(items.filter((x: T) => x.id !== id));
    this.showUndo(tr(`已删除${label}「${UrlHelper.displayTitle(removed.title, removed.url)}」`, `Deleted ${label} "${UrlHelper.displayTitle(removed.title, removed.url)}"`), () => {
      const cur = getLatest(); const pos = Math.max(0, Math.min(cur.length, idx));
      apply([...cur.slice(0, pos), removed, ...cur.slice(pos)]);
    });
  }
  private removeShortcutWithUndo(id: string): void {
    const removed = this.shortcuts.find((s: QuickShortcut) => s.id === id);
    this.shortcuts = ShortcutService.removeShortcut(this.shortcuts, id);
    if (!removed) { return; }
    this.showUndo(tr(`已移除快捷方式「${removed.title}」`, `Removed shortcut "${removed.title}"`), () => { this.shortcuts = ShortcutService.addShortcut(this.shortcuts, removed.title, removed.url); });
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
  private searchEngineOption(settings: BrowserSettings): SearchEngineOption {
    return resolveSearchEngineOption(settings.searchEngine, settings.customSearchEngineName, settings.customSearchEngineTemplate);
  }

  private copyText(text: string, customToast: string = ''): void {
    if (!text) { return; }
    try {
      pasteboard.getSystemPasteboard().setDataSync(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text));
      this.toast(customToast.length > 0 ? customToast : tr('已复制到剪贴板', 'Copied to clipboard'));
    }
    catch (_e) { this.toast(tr('复制失败', 'Copy failed')); }
  }
  private updateSettings(next: BrowserSettings): void {
    const uaChanged = next.userAgentPreset !== this.settings.userAgentPreset || next.customUserAgent !== this.settings.customUserAgent;
    const engineChanged = next.searchEngine !== this.settings.searchEngine ||
      next.customSearchEngineName !== this.settings.customSearchEngineName ||
      next.customSearchEngineTemplate !== this.settings.customSearchEngineTemplate;
    const snifferChanged = ENABLE_MEDIA_SNIFFER ? (next.mediaSnifferEnabled !== this.settings.mediaSnifferEnabled) : false;
    const ptrChanged = next.pullToRefreshEnabled !== this.settings.pullToRefreshEnabled;
    const adBlockChanged = next.adBlockEnabled !== this.settings.adBlockEnabled ||
      next.adBlockBlockPopups !== this.settings.adBlockBlockPopups;
    const aiEnabledChanged = next.adBlockAiEnabled !== this.settings.adBlockAiEnabled;
    const aiModeChanged = next.adBlockAiMode !== this.settings.adBlockAiMode;
    const popupsChanged = next.adBlockBlockPopups !== this.settings.adBlockBlockPopups;
    const appLaunchChanged = next.blockAppSchemes !== this.settings.blockAppSchemes;
    this.settings = next;
    StorageService.saveSettings(next);
    syncAppColorMode(this.hostContext(), next.themeMode);
    UserAgentManager.setGlobalPreset(next.userAgentPreset, next.customUserAgent);
    AdBlocker.setEnabled(next.adBlockEnabled);
    AdBlocker.setPopupGuardEnabled(next.adBlockBlockPopups);
    AdBlocker.setAiConfig(next.adBlockAiEnabled, next.adBlockAiMode, () => { this.syncAdBlockUiState(); });
    if (popupsChanged) { SitePermissionManager.setGlobalDefault('popups', next.adBlockBlockPopups ? 'block' : 'allow'); }
    if (appLaunchChanged) { SitePermissionManager.setGlobalDefault('app_launch', next.blockAppSchemes ? 'block' : 'allow'); }
    if (popupsChanged || appLaunchChanged) { this.syncSitePermissionUiState(); }
    if (ENABLE_MEDIA_SNIFFER) { MediaSniffer.setEnabled(next.mediaSnifferEnabled); }
    this.syncGripRunning();
    if (!next.autoHideToolbar) {
      this.isToolbarVisible = true;
      if (!this.isToolbarManuallyCollapsed) { this.isToolbarCollapsed = false; }
    }
    if (adBlockChanged) {
      this.applyAdBlockSettings(next.adBlockEnabled);
    } else if (aiEnabledChanged || aiModeChanged) {
      this.applyAiAdBlockSettings(next.adBlockEnabled && next.adBlockAiEnabled, aiModeChanged);
    }
    if (ENABLE_MEDIA_SNIFFER) {
      if (snifferChanged) {
        this.applyMediaSnifferSetting(next.mediaSnifferEnabled);
      }
    }
    if (ptrChanged) {
      this.applyPullToRefreshSetting(next.pullToRefreshEnabled);
    }
    if (engineChanged && this.privacyAccepted) {
      KernelOptimizer.preconnectUrl(this.searchEngineOption(next).origin);
      this.toast(tr(`默认搜索引擎已切换为 ${getSearchEngineLabel(this.searchEngineOption(next), true)}`, `Default search engine set to ${getSearchEngineLabel(this.searchEngineOption(next), false)}`));
    }
    if (uaChanged) {
      this.forEachActiveControllerTab((t: BrowserTab) => UserAgentManager.applyToController(t.controller, t.isDesktopMode));
      this.withCtrl((c: webview.WebviewController) => c.refresh());
      this.toast(tr(`已切换 UA：${UserAgentManager.getPresetById(next.userAgentPreset).name}`, `User-Agent: ${UserAgentManager.getPresetById(next.userAgentPreset).name}`));
    }
    this.applyMemory(); this.syncState();
  }

  private handleTabDownloadStarted(tabId: string, _url: string, _fileName: string): void {
    setTimeout(() => {
      if (this.isPageDisposed) { return; }
      const tab = this.tabs.find((t: BrowserTab) => t.id === tabId);
      if (!tab) { return; }
      if (shouldAutoCloseDownloadTab(tab)) {
        const sameGroup = this.tabs.filter((t: BrowserTab) => t.isIncognito === tab.isIncognito);
        if (sameGroup.length > 1) {
          const originOk = tab.originTabId.length > 0 && tab.originTabId !== tab.id &&
            sameGroup.some((t: BrowserTab) => t.id === tab.originTabId);
          let nextId = '';
          if (originOk) {
            nextId = tab.originTabId;
          } else {
            for (let i = sameGroup.length - 1; i >= 0; i--) {
              if (sameGroup[i].id !== tab.id) { nextId = sameGroup[i].id; break; }
            }
          }
          const wasActive = tab.id === this.activeTabId;
          this.disposeTab(tab);
          this.tabs = this.tabs.filter((t: BrowserTab) => t.id !== tab.id);
          if (this.pendingUndo !== null && !this.pendingUndo.isDestructive) {
            this.pendingUndo = null; this.undoBannerText = ''; this.undoActionLabel = tr('撤销', 'Undo');
            if (this.undoTimerId !== -1) { clearTimeout(this.undoTimerId); this.undoTimerId = -1; }
          }
          if (wasActive && nextId.length > 0) {
            this.activateTab(nextId);
          } else {
            this.applyMemory(); this.syncState(); this.persistSession();
          }
        } else {
          // Sole tab in its group: return cleanly to New Tab Page instead of hanging as a blank screen
          if (this.showFindBar && tab.id === this.activeTabId) { this.closeFind(); }
          this.disposeTab(tab);
          tab.isNewTab = true; tab.url = ''; tab.title = tab.isIncognito ? tr('无痕标签页', 'Incognito Tab') : tr('新标签页', 'New Tab');
          tab.isLoading = false; tab.progress = 0; tab.loadError = '';
          tab.themeColor = ''; tab.themeColorNativeDark = false; tab.committedHost = '';
          tab.hasCommittedPage = false; tab.originTabId = '';
          this.applyMemory(); this.syncState(); this.persistSession();
        }
        return;
      }
      // Existing webpage triggered a direct download in-place: keep page open and clear any stuck loading/URL state
      tab.isLoading = false; tab.progress = 100;
      if (tab.isControllerAttached) {
        try {
          const liveUrl = tab.controller.getUrl();
          if (liveUrl && liveUrl.length > 0 && liveUrl !== 'about:blank') { tab.url = liveUrl; }
          const liveTitle = tab.controller.getTitle();
          if (liveTitle && liveTitle.length > 0) { tab.title = liveTitle; }
        } catch (_e) {}
      }
      if (this.showFindBar && tab.id === this.activeTabId && this.findKeyword.trim().length > 0) {
        this.performFindInPage(this.findKeyword);
      }
      this.syncState();
    }, 120);
  }

  private handleDownloadsUpdated(recs: DownloadRecord[]): void {
    const prevLen = this.downloads.length;
    this.downloads = recs;
    this.activeDownloadCount = this.downloadManager.getActiveCount();
    if (recs.length > prevLen && recs.length > 0) {
      this.toast(tr(`开始下载：${recs[0].fileName}`, `Downloading: ${recs[0].fileName}`));
    }
    const nextStates: Map<string, string> = new Map<string, string>();
    for (let i = 0; i < recs.length; i++) {
      const r = recs[i];
      if (!r.guid.startsWith('stream_')) { continue; }
      const prevState = this.streamDownloadStates.get(r.guid);
      nextStates.set(r.guid, r.state);
      if (prevState === 'downloading' && r.state === 'failed') {
        this.toast(r.failReason.length > 0 ? tr(`下载失败：${r.failReason}`, `Download failed: ${r.failReason}`) : tr(`下载失败：${r.fileName}`, `Download failed: ${r.fileName}`));
      }
    }
    this.streamDownloadStates = nextStates;
  }

  private syncAdBlockUiState(rulesChanged: boolean = true): void {
    this.adBlockSummary = AdBlocker.getSummary();
    this.adBlockCustomRules = this.activeIsIncognito ? AdBlocker.getIncognitoCustomRules() : AdBlocker.getCustomRules();
    this.adBlockSubscriptions = AdBlocker.getSubscriptions();
    this.adBlockWhitelist = this.activeIsIncognito ? AdBlocker.getIncognitoWhitelistArray() : AdBlocker.getWhitelistArray();
    if (rulesChanged) { this.adBlockRevision++; }
  }

  private getDocumentStartScripts(isIncognito: boolean): Array<ScriptItem> {
    if (this.adBlockRevision < 0) { return []; }
    const abScripts: Array<ScriptItem> | null = this.settings.adBlockEnabled ? AdBlocker.getDocumentStartScripts(isIncognito) : null;
    const msActive = ENABLE_MEDIA_SNIFFER ? this.settings.mediaSnifferEnabled : false;
    const key = `${this.settings.adBlockEnabled ? 1 : 0}_${msActive ? 1 : 0}_${this.settings.pullToRefreshEnabled ? 1 : 0}`;
    if (!isIncognito && key === this.cachedDocStartNormalKey && abScripts === this.cachedDocStartNormalAbRef) {
      return this.cachedDocStartNormal;
    }
    if (isIncognito && key === this.cachedDocStartIncognitoKey && abScripts === this.cachedDocStartIncognitoAbRef) {
      return this.cachedDocStartIncognito;
    }
    const list: Array<ScriptItem> = [];
    if (abScripts !== null) {
      for (let i = 0; i < abScripts.length; i++) { list.push(abScripts[i]); }
    }
    if (ENABLE_MEDIA_SNIFFER) {
      if (this.settings.mediaSnifferEnabled) {
        const msScripts = MediaSniffer.getDocumentStartScripts();
        for (let i = 0; i < msScripts.length; i++) { list.push(msScripts[i]); }
      }
    }
    if (this.settings.pullToRefreshEnabled) {
      list.push({ script: PullRefreshGuard.getDocumentStartScript(), scriptRules: ['*'] });
    }
    list.push({ script: StatusBarColorEngine.getDocumentStartScript(), scriptRules: ['*'] });
    if (isIncognito) {
      this.cachedDocStartIncognitoKey = key; this.cachedDocStartIncognitoAbRef = abScripts; this.cachedDocStartIncognito = list;
    } else {
      this.cachedDocStartNormalKey = key; this.cachedDocStartNormalAbRef = abScripts; this.cachedDocStartNormal = list;
    }
    return list;
  }

  private syncTabCosmetic(tab: BrowserTab): void {
    if (!tab.isControllerAttached || tab.isSleeping || tab.isNewTab) { return; }
    const script = AdBlocker.getSyncPageCosmeticScript(tab.url, tab.isIncognito);
    if (script.length > 0) { try { tab.controller.runJavaScript(script).catch(() => {}); } catch (_e) {} }
  }

  private syncMountedTabsForHost(targetHost: string = ''): void {
    const normTarget = targetHost.length > 0 ? AdBlockRuleEngine.normalizeHost(targetHost) : '';
    this.forEachActiveControllerTab((t: BrowserTab) => {
      if (normTarget.length > 0) {
        const tabHost = AdBlockRuleEngine.normalizeHost(t.url);
        if (!AdBlockRuleEngine.isDomainMatch(tabHost, normTarget) && !AdBlockRuleEngine.isDomainMatch(normTarget, tabHost)) { return; }
      }
      AdBlocker.applyControllerAdsBlock(t.controller, t.url, t.isIncognito);
      this.syncTabCosmetic(t);
      if (AdBlocker.isWhitelisted(t.url, t.isIncognito)) {
        this.cancelAiDomInject(t.id);
        AdBlocker.clearTabAiHiddenCount(t.id);
        if (t.id === this.activeTabId) { this.activeAiHiddenCount = 0; }
        try { t.controller.runJavaScript(AdBlocker.getAiStopAndRestoreScript()).catch(() => {}); } catch (_e) {}
      }
    });
  }

  private closeElementPicker(): void {
    this.isElementPickerActive = false;
    this.withCtrl((c: webview.WebviewController) => {
      c.runJavaScript('(function(){if(window.__mollyPickerCleanup)window.__mollyPickerCleanup();})();').catch(() => {});
    });
  }

  private setSubUpdating(id: string, active: boolean): void {
    const exists = this.updatingSubIds.indexOf(id) >= 0;
    if (active && !exists) { this.updatingSubIds = [...this.updatingSubIds, id]; }
    else if (!active && exists) { this.updatingSubIds = this.updatingSubIds.filter((x: string) => x !== id); }
  }

  private attachAdBlockBridge(tab: BrowserTab): void {
    if (!this.settings.adBlockEnabled) { return; }
    this.registerTabBridge(tab, this.boundAdBlockControllers, MOLLY_ADBLOCK_BRIDGE_NAME, (payloadJson: string) => {
      const evt = AdBlocker.parseBridgePayload(payloadJson);
      if (evt === null) { return; }
      if (evt.type === 'aiHit') {
        if (!this.settings.adBlockEnabled || !this.settings.adBlockAiEnabled ||
          tab.isNewTab || !tab.url.startsWith('http') || AdBlocker.isWhitelisted(tab.url, tab.isIncognito)) {
          return;
        }
        tab.blockedCount = AdBlocker.recordAiDomHit(tab.id, 1);
        if (tab.id === this.activeTabId) {
          this.activeAiHiddenCount = AdBlocker.getTabAiHiddenCount(tab.id);
        }
        this.scheduleBlockedSync();
        if (this.showAdBlockRulesSheet) { this.syncAdBlockUiState(); }
        return;
      }
      if (evt.type === 'aiStats') {
        if (!this.settings.adBlockEnabled || !this.settings.adBlockAiEnabled ||
          tab.isNewTab || !tab.url.startsWith('http') || AdBlocker.isWhitelisted(tab.url, tab.isIncognito)) {
          return;
        }
        AdBlocker.syncTabAiHiddenCount(tab.id, evt.hiddenCount);
        if (tab.id === this.activeTabId) {
          this.activeAiHiddenCount = AdBlocker.getTabAiHiddenCount(tab.id);
        }
        return;
      }
      // Strictly gate element-picker callbacks to active picker session on the foreground tab
      if (!this.isElementPickerActive || tab.id !== this.activeTabId) { return; }
      this.isElementPickerActive = false;
      if (evt.type !== 'pickRule') { return; }
      const tabHost = AdBlockRuleEngine.normalizeHost(tab.url);
      if (tabHost.length === 0) { return; }
      const rawRule = `${tabHost}##${evt.selector}`;
      const inc = tab.isIncognito;
      const res = inc ? AdBlocker.addIncognitoCustomRule(rawRule) : AdBlocker.addCustomRule(rawRule);
      if (res.status === 'added') {
        tab.blockedCount = AdBlocker.recordBlocked(tab.id, 1);
        this.scheduleBlockedSync(); this.syncAdBlockUiState(); this.syncMountedTabsForHost(tabHost);
        fireHaptic(HAPTIC_TICK);
        const undoMsg = inc ? tr('已隐藏元素（仅本次无痕会话生效，关闭无痕标签后自动清除）', 'Element hidden for this Incognito session') : tr(`已隐藏页面元素（${res.rule}）`, `Hidden page element (${res.rule})`);
        this.showUndo(undoMsg, () => {
          if (inc) { AdBlocker.removeIncognitoCustomRule(res.rule); } else { AdBlocker.removeCustomRule(res.rule); }
          this.syncAdBlockUiState(); this.syncMountedTabsForHost(tabHost);
        });
      } else if (res.status === 'duplicate') {
        this.syncTabCosmetic(tab);
        this.toast(inc ? tr('该规则已在当前无痕会话生效', 'Rule already active in Incognito') : tr('该规则已存在', 'Rule already exists'));
      }
    });
  }

  private detachAdBlockBridge(tab: BrowserTab): void {
    this.unregisterTabBridge(tab, this.boundAdBlockControllers, MOLLY_ADBLOCK_BRIDGE_NAME, AdBlocker.getStopScript());
  }

  private cancelAiDomInject(tabId: string, deleteEntry: boolean = false): void {
    if (tabId.length === 0) { return; }
    const next = (this.aiDomInjectSeq.get(tabId) ?? 0) + 1;
    if (deleteEntry) {
      this.aiDomInjectSeq.delete(tabId);
    } else {
      this.aiDomInjectSeq.set(tabId, next);
    }
    this.aiDomInjectInFlightKey.delete(tabId);
  }

  private canContinueAiInject(tab: BrowserTab, expectedGen: number, expectedNav: number, seq: number): boolean {
    return !this.isPageDisposed &&
      tab.isControllerAttached &&
      !tab.isSleeping &&
      !tab.isNewTab &&
      tab.url.startsWith('http') &&
      tab.webGeneration === expectedGen &&
      tab.navSeq === expectedNav &&
      this.aiDomInjectSeq.get(tab.id) === seq &&
      this.settings.adBlockEnabled &&
      this.settings.adBlockAiEnabled &&
      !AdBlocker.isWhitelisted(tab.url, tab.isIncognito);
  }

  private applyAdBlockSettings(enabled: boolean): void {
    if (!enabled) {
      this.isElementPickerActive = false;
      for (let i = 0; i < this.tabs.length; i++) {
        this.cancelAiDomInject(this.tabs[i].id);
      }
    }
    this.forEachActiveControllerTab((t: BrowserTab) => {
      AdBlocker.applyControllerAdsBlock(t.controller, t.url, t.isIncognito);
      if (enabled) {
        this.attachAdBlockBridge(t);
        if (!AdBlocker.isWhitelisted(t.url, t.isIncognito)) {
          this.syncTabCosmetic(t);
          if (this.settings.adBlockAiEnabled) { this.injectAiDomShield(t); }
        }
      } else {
        AdBlocker.clearTabAiHiddenCount(t.id);
        this.detachAdBlockBridge(t);
      }
    });
    if (!enabled) { this.activeAiHiddenCount = 0; }
    this.syncAdBlockUiState();
  }

  private applyAiAdBlockSettings(activeAi: boolean, modeChanged: boolean): void {
    if (!activeAi) {
      for (let i = 0; i < this.tabs.length; i++) {
        this.cancelAiDomInject(this.tabs[i].id);
      }
    }
    this.forEachActiveControllerTab((t: BrowserTab) => {
      if (t.isNewTab || !t.url.startsWith('http')) { return; }
      if (!activeAi) {
        AdBlocker.clearTabAiHiddenCount(t.id);
        try { t.controller.runJavaScript(AdBlocker.getAiStopAndRestoreScript()).catch(() => {}); } catch (_e) {}
      } else if (!AdBlocker.isWhitelisted(t.url, t.isIncognito)) {
        if (modeChanged) {
          // If chunk transfer is currently in flight, it reads live settings.adBlockAiMode at initFromBase64 & re-checks post-await.
          if (this.aiDomInjectInFlightKey.has(t.id)) { return; }
          const updateScript = AdBlocker.getAiModeUpdateScript();
          try {
            t.controller.runJavaScript(`(function(){if(window.__mollyAiShield&&window.__mollyAiReady){${updateScript}return 'ok';}return 'need';})()`).then((res: string) => {
              if (res.indexOf('need') >= 0) { this.injectAiDomShield(t); }
            }).catch(() => {});
          } catch (_e) {}
        } else {
          this.injectAiDomShield(t);
        }
      }
    });
    if (!activeAi) { this.activeAiHiddenCount = 0; }
    this.syncAdBlockUiState();
  }

  private injectAiDomShield(tab: BrowserTab): void {
    if (this.isPageDisposed || !this.settings.adBlockEnabled || !this.settings.adBlockAiEnabled) { return; }
    if (!tab.isControllerAttached || tab.isSleeping || tab.isNewTab || !tab.url.startsWith('http')) { return; }
    if (AdBlocker.isWhitelisted(tab.url, tab.isIncognito)) { return; }
    const expectedGen = tab.webGeneration;
    const expectedNav = tab.navSeq;
    const navKey = `${expectedGen}:${expectedNav}`;
    // Prevent duplicate concurrent transfers (e.g. multi-frame onPageEnd) from clobbering window.__mollyAiBuf
    if (this.aiDomInjectInFlightKey.get(tab.id) === navKey) { return; }
    const seq = (this.aiDomInjectSeq.get(tab.id) ?? 0) + 1;
    this.aiDomInjectSeq.set(tab.id, seq);
    this.aiDomInjectInFlightKey.set(tab.id, navKey);
    this.attachAdBlockBridge(tab);

    AdBlocker.ensureAiDomAssetsReadyAsync().then(async (ok: boolean): Promise<void> => {
      let bufAllocated = false;
      try {
        if (!ok || !this.canContinueAiInject(tab, expectedGen, expectedNav, seq)) { return; }
        const scriptText = AdBlocker.getAiDomScriptText();
        const chunks = AdBlocker.getAiDomModelChunks();
        if (scriptText.length === 0 || chunks.length === 0) { return; }

        const probe = await tab.controller.runJavaScript(
          '(function(){if(!window.__mollyAiShield)return "0";return window.__mollyAiReady?"2":"1";})()'
        );
        if (!this.canContinueAiInject(tab, expectedGen, expectedNav, seq)) { return; }

        // Fast path: model is already resident in this document — just (re)start with live sensitivity mode
        if (probe.indexOf('2') >= 0) {
          let appliedMode = this.settings.adBlockAiMode;
          await tab.controller.runJavaScript(
            `(function(){try{if(window.__mollyAiShield&&window.__mollyAiReady){window.__mollyAiShield.setMode(${JSON.stringify(appliedMode)});}}catch(e){}})();`
          );
          if (!this.canContinueAiInject(tab, expectedGen, expectedNav, seq)) {
            if (!this.isPageDisposed && tab.isControllerAttached && tab.webGeneration === expectedGen && tab.navSeq === expectedNav) {
              tab.controller.runJavaScript(AdBlocker.getAiStopAndRestoreScript()).catch(() => {});
            }
            AdBlocker.clearTabAiHiddenCount(tab.id);
            if (tab.id === this.activeTabId) { this.activeAiHiddenCount = 0; }
            return;
          }
          if (this.settings.adBlockAiMode !== appliedMode) {
            appliedMode = this.settings.adBlockAiMode;
            await tab.controller.runJavaScript(
              `(function(){try{if(window.__mollyAiShield&&window.__mollyAiReady){window.__mollyAiShield.setMode(${JSON.stringify(appliedMode)});}}catch(e){}})();`
            );
            if (!this.canContinueAiInject(tab, expectedGen, expectedNav, seq)) {
              if (!this.isPageDisposed && tab.isControllerAttached && tab.webGeneration === expectedGen && tab.navSeq === expectedNav) {
                tab.controller.runJavaScript(AdBlocker.getAiStopAndRestoreScript()).catch(() => {});
              }
              AdBlocker.clearTabAiHiddenCount(tab.id);
              if (tab.id === this.activeTabId) { this.activeAiHiddenCount = 0; }
              return;
            }
          }
          if (this.showAdBlockRulesSheet) { this.syncAdBlockUiState(); }
          return;
        }

        if (probe.indexOf('1') < 0) {
          await tab.controller.runJavaScript(scriptText);
          if (!this.canContinueAiInject(tab, expectedGen, expectedNav, seq)) { return; }
        }

        await tab.controller.runJavaScript('window.__mollyAiBuf=[];');
        bufAllocated = true;
        for (let i = 0; i < chunks.length; i++) {
          if (!this.canContinueAiInject(tab, expectedGen, expectedNav, seq)) { return; }
          await tab.controller.runJavaScript(`window.__mollyAiBuf.push(${JSON.stringify(chunks[i])});`);
        }
        if (!this.canContinueAiInject(tab, expectedGen, expectedNav, seq)) { return; }

        let appliedMode = this.settings.adBlockAiMode;
        bufAllocated = false;
        await tab.controller.runJavaScript(
          `(function(){try{var b=(window.__mollyAiBuf||[]).join('');window.__mollyAiBuf=null;if(window.__mollyAiShield&&b.length>0){window.__mollyAiShield.initFromBase64(b,${JSON.stringify(appliedMode)});window.__mollyAiReady=true;}}catch(e){window.__mollyAiBuf=null;}})();`
        );
        if (!this.canContinueAiInject(tab, expectedGen, expectedNav, seq)) {
          if (!this.isPageDisposed && tab.isControllerAttached && tab.webGeneration === expectedGen && tab.navSeq === expectedNav) {
            tab.controller.runJavaScript(AdBlocker.getAiStopAndRestoreScript()).catch(() => {});
          }
          AdBlocker.clearTabAiHiddenCount(tab.id);
          if (tab.id === this.activeTabId) { this.activeAiHiddenCount = 0; }
          return;
        }
        if (this.settings.adBlockAiMode !== appliedMode) {
          appliedMode = this.settings.adBlockAiMode;
          await tab.controller.runJavaScript(
            `(function(){try{if(window.__mollyAiShield&&window.__mollyAiReady){window.__mollyAiShield.setMode(${JSON.stringify(appliedMode)});}}catch(e){}})();`
          );
          if (!this.canContinueAiInject(tab, expectedGen, expectedNav, seq)) {
            if (!this.isPageDisposed && tab.isControllerAttached && tab.webGeneration === expectedGen && tab.navSeq === expectedNav) {
              tab.controller.runJavaScript(AdBlocker.getAiStopAndRestoreScript()).catch(() => {});
            }
            AdBlocker.clearTabAiHiddenCount(tab.id);
            if (tab.id === this.activeTabId) { this.activeAiHiddenCount = 0; }
            return;
          }
        }
        if (this.showAdBlockRulesSheet) { this.syncAdBlockUiState(); }
      } catch (_e) {
      } finally {
        if (bufAllocated && !this.isPageDisposed && tab.isControllerAttached && tab.webGeneration === expectedGen) {
          try { tab.controller.runJavaScript('window.__mollyAiBuf=null;').catch(() => {}); } catch (_e) {}
        }
        if (this.aiDomInjectSeq.get(tab.id) === seq) {
          this.aiDomInjectInFlightKey.delete(tab.id);
        }
      }
    }).catch(() => {
      if (this.aiDomInjectSeq.get(tab.id) === seq) {
        this.aiDomInjectInFlightKey.delete(tab.id);
      }
    });
  }

  private restoreActiveTabAiHidden(): void {
    const active = this.activeTab();
    if (active === null || active.isNewTab || !active.isControllerAttached) { return; }
    const expectedCount = AdBlocker.getTabAiHiddenCount(active.id);
    fireHaptic(HAPTIC_TICK);
    try {
      active.controller.runJavaScript(AdBlocker.getAiRestoreScript()).then((raw: string) => {
        const parsed = parseInt(raw, 10);
        const restored = (!isNaN(parsed) && parsed > 0) ? parsed : expectedCount;
        AdBlocker.clearTabAiHiddenCount(active.id);
        if (active.id === this.activeTabId) { this.activeAiHiddenCount = 0; }
        this.toast(restored > 0 ? tr(`已撤销本页 ${restored} 处 AI 隐藏内容`, `Restored ${restored} AI-hidden element(s)`) : tr('已恢复本页 AI 隐藏内容', 'Restored AI-hidden elements'));
      }).catch(() => {
        AdBlocker.clearTabAiHiddenCount(active.id);
        if (active.id === this.activeTabId) { this.activeAiHiddenCount = 0; }
        this.toast(tr('已恢复本页 AI 隐藏内容', 'Restored AI-hidden elements'));
      });
    } catch (_e) {
      AdBlocker.clearTabAiHiddenCount(active.id);
      if (active.id === this.activeTabId) { this.activeAiHiddenCount = 0; }
      this.toast(tr('已恢复本页 AI 隐藏内容', 'Restored AI-hidden elements'));
    }
  }

  private startElementPicker(): void {
    const active = this.activeTab();
    if (active === null || active.isNewTab || !active.isControllerAttached) { return; }
    if (!this.settings.adBlockEnabled) { this.toast(tr('请先在设置中开启网页净化与广告拦截', 'Enable Ad Blocking in Settings first')); return; }
    if (AdBlocker.isWhitelisted(active.url, active.isIncognito)) { this.toast(tr('当前站点在白名单中，请先恢复防护', 'Site is allowlisted. Re-enable protection first.')); return; }
    this.attachAdBlockBridge(active);
    this.isElementPickerActive = true;
    try {
      active.controller.runJavaScript(AdBlocker.getElementPickerScript()).catch(() => { this.isElementPickerActive = false; });
    } catch (_e) { this.isElementPickerActive = false; }
  }

  private openAdBlockRulesSheet(): void {
    this.ensureAdBlockerReady(); this.clearActiveWebSelection();
    this.syncAdBlockUiState(false); this.showAdBlockRulesSheet = true;
  }

  private addAdBlockCustomRule(raw: string): boolean {
    const inc = this.activeIsIncognito;
    const res = inc ? AdBlocker.addIncognitoCustomRule(raw) : AdBlocker.addCustomRule(raw, () => { this.syncAdBlockUiState(); });
    if (res.status === 'invalid') {
      this.toast(tr('规则格式无效，请输入域名、||domain^、/path$popup 或 host##.selector', 'Invalid rule. Enter a domain, ||domain^, /path$popup, or host##.selector'));
      return false;
    }
    if (res.status === 'duplicate') {
      this.toast(inc ? tr('该规则已在当前无痕会话生效', 'Rule already active in Incognito') : tr('该规则已存在', 'Rule already exists'));
      return false;
    }
    this.syncAdBlockUiState(); this.syncMountedTabsForHost();
    this.toast(inc ? tr(`已添加无痕临时规则：${res.rule}`, `Added Incognito rule: ${res.rule}`) : tr(`已添加规则：${res.rule}`, `Added rule: ${res.rule}`));
    return true;
  }

  private removeAdBlockCustomRule(rule: string): void {
    const inc = this.activeIsIncognito;
    const removed = inc
      ? AdBlocker.removeIncognitoCustomRule(rule)
      : AdBlocker.removeCustomRule(rule, () => { this.syncAdBlockUiState(); this.syncMountedTabsForHost(); });
    if (!removed) { return; }
    this.syncAdBlockUiState(); this.syncMountedTabsForHost();
    this.showUndo(inc ? tr(`已移除无痕规则（${rule}）`, `Removed Incognito rule (${rule})`) : tr(`已移除规则（${rule}）`, `Removed rule (${rule})`), () => {
      if (inc) { AdBlocker.addIncognitoCustomRule(rule); }
      else { AdBlocker.addCustomRule(rule, () => { this.syncAdBlockUiState(); }); }
      this.syncAdBlockUiState(); this.syncMountedTabsForHost();
    });
  }

  private addAdBlockSubscription(name: string, url: string): void {
    if (!AdBlockSubscriptionService.isValidSubscriptionUrl(url)) { this.toast(tr('订阅地址无效，请输入合法的 HTTP/HTTPS 链接', 'Invalid subscription URL. Enter a valid HTTP/HTTPS link.')); return; }
    const existing = AdBlocker.getSubscriptions();
    if (existing.some((s: AdBlockSubscription) => s.url === url)) { this.toast(tr('该规则订阅已存在', 'Subscription already exists')); return; }
    if (AdBlockSubscriptionService.isInsecureHttpUrl(url)) { this.toast(tr('提示：建议优先使用 HTTPS 规则订阅链接', 'Tip: HTTPS filter list URLs are recommended')); }
    const host = AdBlockRuleEngine.extractHost(url);
    const sub: AdBlockSubscription = {
      id: `sub_${Date.now()}_${Math.floor(Math.random() * 999)}`,
      name: name.length > 0 ? name : (host.length > 0 ? host : tr('自定义规则订阅', 'Custom Filter List')),
      url, enabled: true, ruleCount: 0, updatedAt: 0, lastError: ''
    };
    AdBlocker.setSubscriptions([sub, ...existing], false);
    this.syncAdBlockUiState(false);
    this.refreshAdBlockSubscription(sub.id);
  }

  private toggleAdBlockSubscription(id: string, enabled: boolean): void {
    const next = AdBlocker.getSubscriptions().map((s: AdBlockSubscription): AdBlockSubscription =>
      s.id === id ? { id: s.id, name: s.name, url: s.url, enabled, ruleCount: s.ruleCount, updatedAt: s.updatedAt, lastError: s.lastError } : s
    );
    AdBlocker.setSubscriptions(next, true, () => { this.syncAdBlockUiState(); this.syncMountedTabsForHost(); });
    this.syncAdBlockUiState(false);
  }

  private applySubscriptionFetchResult(id: string, baseDir: string, res: SubscriptionFetchResult, rebuildNow: boolean): boolean {
    const current = AdBlocker.getSubscriptions();
    if (!current.some((s: AdBlockSubscription) => s.id === id)) {
      // Subscription was removed while in flight — discard silently without writing orphan cache
      return false;
    }
    if (res.ok) { AdBlockSubscriptionService.writeCachedText(baseDir, id, res.content); }
    const latest = current.map((s: AdBlockSubscription): AdBlockSubscription => {
      if (s.id !== id) { return s; }
      if (res.ok) {
        const finalName = s.name === AdBlockRuleEngine.extractHost(s.url) && res.titleHint.length > 0 ? res.titleHint : s.name;
        return { id: s.id, name: finalName, url: s.url, enabled: s.enabled, ruleCount: res.ruleCount, updatedAt: Date.now(), lastError: '' };
      }
      return { id: s.id, name: s.name, url: s.url, enabled: s.enabled, ruleCount: s.ruleCount, updatedAt: s.updatedAt, lastError: res.error };
    });
    if (rebuildNow) {
      AdBlocker.setSubscriptions(latest, res.ok, () => { this.syncAdBlockUiState(); this.syncMountedTabsForHost(); });
    } else {
      AdBlocker.setSubscriptions(latest, false);
    }
    this.syncAdBlockUiState(false);
    return true;
  }

  private refreshAdBlockSubscription(id: string): void {
    if (this.updatingSubIds.indexOf(id) >= 0) { return; }
    const target = AdBlocker.getSubscriptions().find((s: AdBlockSubscription) => s.id === id);
    if (!target) { return; }
    const baseDir = this.filesBaseDir();
    this.setSubUpdating(id, true);
    AdBlockSubscriptionService.fetchSubscription(target).then((res: SubscriptionFetchResult) => {
      this.setSubUpdating(id, false);
      if (this.applySubscriptionFetchResult(id, baseDir, res, true)) {
        this.toast(res.ok ? tr(`已更新订阅，解析 ${res.ruleCount} 条规则`, `Updated subscription (${res.ruleCount} rules)`) : tr(`更新失败：${res.error}`, `Update failed: ${res.error}`));
      }
    }).catch(() => {
      this.setSubUpdating(id, false);
      if (AdBlocker.getSubscriptions().some((s: AdBlockSubscription) => s.id === id)) { this.toast(tr('更新规则订阅失败', 'Failed to update subscription')); }
    });
  }

  private refreshAllAdBlockSubscriptions(): void {
    const subs = AdBlocker.getSubscriptions().filter((s: AdBlockSubscription) => s.enabled && this.updatingSubIds.indexOf(s.id) < 0);
    if (subs.length === 0) { this.toast(tr('暂无需要更新的已启用订阅', 'No enabled subscriptions to update')); return; }
    const baseDir = this.filesBaseDir();
    for (let i = 0; i < subs.length; i++) { this.setSubUpdating(subs[i].id, true); }
    let okCount = 0;
    let remaining = subs.length;
    const onOneDone = (): void => {
      remaining--;
      if (remaining > 0) { return; }
      AdBlocker.rebuildAllRulesAsync(true, () => { this.syncAdBlockUiState(); this.syncMountedTabsForHost(); });
      this.toast(tr(`订阅更新完成：成功 ${okCount}/${subs.length} 个`, `Updated ${okCount}/${subs.length} subscriptions`));
    };
    for (let i = 0; i < subs.length; i++) {
      const sub = subs[i];
      AdBlockSubscriptionService.fetchSubscription(sub).then((res: SubscriptionFetchResult) => {
        this.setSubUpdating(sub.id, false);
        if (this.applySubscriptionFetchResult(sub.id, baseDir, res, false) && res.ok) { okCount++; }
        onOneDone();
      }).catch(() => { this.setSubUpdating(sub.id, false); onOneDone(); });
    }
  }

  private removeAdBlockSubscription(id: string): void {
    AdBlockSubscriptionService.cancelFetch(id);
    this.setSubUpdating(id, false);
    AdBlockSubscriptionService.deleteCachedFile(this.filesBaseDir(), id);
    const next = AdBlocker.getSubscriptions().filter((s: AdBlockSubscription) => s.id !== id);
    AdBlocker.setSubscriptions(next, true, () => { this.syncAdBlockUiState(); this.syncMountedTabsForHost(); });
    this.syncAdBlockUiState(false);
    this.toast(tr('已移除规则订阅', 'Subscription removed'));
  }

  private removeAdBlockWhitelistHost(host: string): void {
    if (this.activeIsIncognito) {
      if (!AdBlocker.removeIncognitoWhitelistHost(host)) { return; }
      this.syncAdBlockUiState(); this.syncMountedTabsForHost(host);
      this.toast(tr(`已恢复当前无痕会话对 ${host} 的防护`, `Restored Incognito protection for ${host}`));
      return;
    }
    if (!AdBlocker.removeWhitelistHost(host)) { return; }
    StorageService.saveAdBlockWhitelist(AdBlocker.getWhitelistArray());
    this.syncAdBlockUiState(); this.syncMountedTabsForHost(host);
    this.showUndo(tr(`已恢复 ${host} 的广告拦截防护`, `Restored protection for ${host}`), () => {
      if (AdBlocker.addWhitelistHost(host)) {
        StorageService.saveAdBlockWhitelist(AdBlocker.getWhitelistArray());
        this.syncAdBlockUiState(); this.syncMountedTabsForHost(host);
      }
    });
  }

  private applySampledThemeColor(tab: BrowserTab, payload: string): void {
    const parsed = StatusBarColorEngine.parseBridgePayload(payload);
    if (!parsed.valid) { return; }
    tab.themeColor = parsed.hex;
    tab.themeColorNativeDark = parsed.pageNativeDark;
    if (tab.id === this.activeTabId) {
      if (this.activePageThemeColor !== parsed.hex || this.activePageThemeNativeDark !== parsed.pageNativeDark) {
        this.activePageThemeColor = parsed.hex;
        this.activePageThemeNativeDark = parsed.pageNativeDark;
        this.syncSystemStatusBar();
      }
    }
  }

  private shouldSkipThemeColorSampling(): boolean {
    return this.viewport.effectiveToolbarPosition === ToolbarPosition.TOP && !this.settings.autoHideToolbar;
  }

  private sampleTabThemeColor(tab: BrowserTab): void {
    if (!tab.isControllerAttached || tab.isNewTab || tab.isSleeping || this.shouldSkipThemeColorSampling()) { return; }
    const seq = tab.navSeq;
    try {
      tab.controller.runJavaScript(StatusBarColorEngine.getSampleOnceExpression()).then((res: string) => {
        if (tab.navSeq !== seq) { return; }
        this.applySampledThemeColor(tab, res);
      }).catch(() => {});
    } catch (_e) {}
  }

  private scheduleThemeColorSample(tab: BrowserTab, delayMs: number, lateDelayMs: number = 0): void {
    if (tab.id !== this.activeTabId || this.shouldSkipThemeColorSampling()) { return; }
    if (this.themeColorTimerId !== -1) { clearTimeout(this.themeColorTimerId); this.themeColorTimerId = -1; }
    const tabId = tab.id;
    const seq = tab.navSeq;
    this.themeColorTimerId = setTimeout(() => {
      this.themeColorTimerId = -1;
      const target = this.tabs.find((x: BrowserTab) => x.id === tabId);
      if (target && target.navSeq === seq) { this.sampleTabThemeColor(target); }
    }, delayMs);
    if (lateDelayMs > delayMs) {
      if (this.themeLateTimerId !== -1) { clearTimeout(this.themeLateTimerId); this.themeLateTimerId = -1; }
      this.themeLateTimerId = setTimeout(() => {
        this.themeLateTimerId = -1;
        const target = this.tabs.find((x: BrowserTab) => x.id === tabId);
        if (target && target.navSeq === seq) { this.sampleTabThemeColor(target); }
      }, lateDelayMs);
    }
  }

  private attachThemeColorBridge(tab: BrowserTab): void {
    this.registerTabBridge(tab, this.boundThemeColorControllers, MOLLY_THEME_COLOR_BRIDGE, (payload: string) => {
      if (payload.length > 2 && payload.charAt(0) === 'S' && payload.charAt(1) === '|') {
        const sy = parseFloat(payload.substring(2));
        if (!isNaN(sy)) { this.onWebScroll(tab, sy); }
        return;
      }
      this.liveThemeBridgeTabs.add(tab.id);
      this.applySampledThemeColor(tab, payload);
    });
  }

  private attachPtrBridge(tab: BrowserTab): void {
    if (!this.settings.pullToRefreshEnabled) { return; }
    this.registerTabBridge(tab, this.boundPtrControllers, MOLLY_PTR_BRIDGE_NAME, (payload: string) => {
      this.livePtrBridgeTabs.add(tab.id);
      if (payload === 'ready' || tab.id !== this.activeTabId) { return; }
      const allowed = PullRefreshGuard.parseBridgeDecision(payload);
      this.webPtrTouchDecision = allowed ? 'allow' : 'deny';
      if (!allowed) { this.cancelPullGesture(); }
    });
  }

  private detachPtrBridge(tab: BrowserTab): void {
    this.unregisterTabBridge(tab, this.boundPtrControllers, MOLLY_PTR_BRIDGE_NAME, PullRefreshGuard.getStopScript());
    this.livePtrBridgeTabs.delete(tab.id);
  }

  private applyPullToRefreshSetting(enabled: boolean): void {
    this.cancelPullGesture();
    this.webPtrTouchDecision = 'pending';
    this.forEachActiveControllerTab((t: BrowserTab) => {
      if (enabled) {
        this.attachPtrBridge(t);
        try { t.controller.runJavaScript(PullRefreshGuard.getDocumentStartScript()).catch(() => {}); } catch (_e) {}
      } else {
        this.detachPtrBridge(t);
      }
    });
  }

  private attachMediaBridge(tab: BrowserTab): void {
    if (ENABLE_MEDIA_SNIFFER) {
      if (!this.settings.mediaSnifferEnabled) { return; }
      this.registerTabBridge(tab, this.boundMediaControllers, MOLLY_MEDIA_BRIDGE_NAME, (payloadJson: string) => {
        if (MediaSniffer.ingestBridgePayload(tab.id, payloadJson, tab.url, tab.title)) {
          this.scheduleMediaSync(tab.id);
        }
      });
    }
  }

  private detachMediaBridge(tab: BrowserTab): void {
    if (ENABLE_MEDIA_SNIFFER) {
      this.unregisterTabBridge(tab, this.boundMediaControllers, MOLLY_MEDIA_BRIDGE_NAME, MediaSniffer.getStopScript());
    }
  }

  private applyMediaSnifferSetting(enabled: boolean): void {
    if (ENABLE_MEDIA_SNIFFER) {
      if (enabled) {
        this.forEachActiveControllerTab((t: BrowserTab) => {
          this.attachMediaBridge(t);
          try { t.controller.runJavaScript(MediaSniffer.getInjectScript()).catch(() => {}); } catch (_e) {}
        });
        const active = this.activeTab();
        if (active !== null && active.isControllerAttached && !active.isNewTab) {
          this.pullTabMediaNow(active);
          try {
            active.controller.runJavaScript(`typeof window.${MOLLY_MEDIA_BRIDGE_NAME}==="object"?"1":"0"`).then((res: string) => {
              this.toast(res.includes('1') ? mediaSnifferText('toast_enabled') : mediaSnifferText('toast_enabled_reload'));
            }).catch(() => { this.toast(mediaSnifferText('toast_enabled_reload')); });
            return;
          } catch (_e) {}
        }
        this.toast(mediaSnifferText('toast_enabled'));
      } else {
        for (let i = 0; i < this.tabs.length; i++) { this.detachMediaBridge(this.tabs[i]); }
        this.showMediaSniffSheet = false; this.activeSniffedMediaCount = 0; this.activeSniffedItems = [];
        this.toast(mediaSnifferText('toast_disabled'));
      }
    }
  }

  private pullTabMediaNow(tab: BrowserTab): void {
    if (ENABLE_MEDIA_SNIFFER) {
      if (!this.settings.mediaSnifferEnabled || !tab.isControllerAttached || tab.isNewTab) { return; }
      try {
        tab.controller.runJavaScript(MediaSniffer.getImmediatePullScript()).then((raw: string) => {
          if (MediaSniffer.ingestImmediatePullResult(tab.id, raw, tab.url, tab.title)) {
            this.scheduleMediaSync(tab.id);
          }
        }).catch(() => {});
      } catch (_e) {}
    }
  }

  private scheduleMediaSync(tabId: string): void {
    if (ENABLE_MEDIA_SNIFFER) {
      if (tabId !== this.activeTabId) { return; }
      if (this.mediaSyncTimerId !== -1) { return; }
      this.mediaSyncTimerId = setTimeout(() => {
        this.mediaSyncTimerId = -1;
        this.syncActiveSniffedMedia();
      }, 120);
    }
  }

  private probeActiveTabDirectSizes(active: BrowserTab, items: SniffedMediaItem[]): void {
    if (ENABLE_MEDIA_SNIFFER) {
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
  }

  private syncActiveSniffedMedia(): void {
    if (ENABLE_MEDIA_SNIFFER) {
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
  }

  private openMediaSniffSheet(): void {
    if (ENABLE_MEDIA_SNIFFER) {
      if (!this.settings.mediaSnifferEnabled) { return; }
      this.prepareOverlay();
      const items = MediaSniffer.getItemsForTab(this.activeTabId);
      this.activeSniffedItems = items; this.showMediaSniffSheet = true;
      const active = this.activeTab();
      if (active !== null && active.isControllerAttached && !active.isNewTab) {
        this.pullTabMediaNow(active);
        this.probeActiveTabDirectSizes(active, items);
      }
    }
  }

  private rescanActiveTabMedia(): void {
    if (ENABLE_MEDIA_SNIFFER) {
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
      this.toast(mediaSnifferText('toast_rescan'));
    }
  }

  private buildActiveMediaHeaders(item: SniffedMediaItem, active: BrowserTab | null): Array<Record<string, string>> {
    if (ENABLE_MEDIA_SNIFFER) {
      const pageUrl = item.pageUrl.length > 0 ? item.pageUrl : (active ? active.url : '');
      const ua = UserAgentManager.resolveUserAgent(this.settings.userAgentPreset, this.settings.customUserAgent, active ? active.isDesktopMode : false);
      return MediaSniffer.buildPlaybackHeaderCandidates(item, pageUrl, ua, active ? active.isIncognito : false);
    }
    return [];
  }

  private downloadSniffedMedia(item: SniffedMediaItem): void {
    if (ENABLE_MEDIA_SNIFFER) {
      if (item.isDrmProtected) { this.toast(mediaSnifferText('toast_drm_download')); return; }
      this.ensureSecondaryHydrated();
      const active = this.activeTab();
      const incognito = active ? active.isIncognito : false;
      const headerCandidates = this.buildActiveMediaHeaders(item, active);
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
  }

  private refreshMediaSourcePage(): void {
    if (ENABLE_MEDIA_SNIFFER) {
      this.closeMediaPlayer();
      this.withCtrl((c: webview.WebviewController, t: BrowserTab) => this.startTabRefresh(t, c));
      this.toast(mediaSnifferText('toast_refresh_source'));
    }
  }

  private playSniffedMedia(item: SniffedMediaItem): void {
    if (ENABLE_MEDIA_SNIFFER) {
      if (item.isDrmProtected) { this.toast(mediaSnifferText('toast_drm_play')); return; }
      const active = this.activeTab();
      if (active !== null && active.isControllerAttached && !active.isNewTab) { MediaSniffer.pauseWebMedia(active.controller); }
      this.activePlayingTabId = active ? active.id : '';
      this.activePlayingIsIncognito = active ? active.isIncognito : false;
      this.activePlayingHeaderCandidates = this.buildActiveMediaHeaders(item, active);
      this.mediaPlayerAnchor = null;
      this.hasPageAnchor = false;
      this.activePlayingMedia = item; this.isMediaPlayerMini = false;
      this.refreshPalette();
    }
  }

  private mediaAnchorFromProbe(probe: MediaAnchorProbe): MediaPlayerAnchor {
    const areaW = this.webAreaW > 0 ? this.webAreaW : this.layout.widthVp;
    const areaH = this.webAreaH > 0 ? this.webAreaH : this.layout.heightVp;
    const sx = probe.vw > 0 ? areaW / probe.vw : 1;
    const sy = probe.vh > 0 ? areaH / probe.vh : 1;
    return {
      x: this.webAreaX + probe.x * sx - this.windowSafeInsets.safeLeft,
      y: this.webAreaY + probe.y * sy - this.windowSafeInsets.safeTop,
      width: Math.max(1, probe.w * sx),
      height: Math.max(1, probe.h * sy)
    };
  }

  private scheduleMediaAnchorSync(): void {
    if (ENABLE_MEDIA_SNIFFER) {
      if (this.mediaPlayerAnchor === null || this.mediaAnchorSyncTimerId !== -1) { return; }
      this.mediaAnchorSyncTimerId = setTimeout(() => {
        this.mediaAnchorSyncTimerId = -1;
        this.syncMediaAnchorRect();
        if (this.mediaPlayerAnchor !== null) { this.scheduleMediaAnchorSync(); }
      }, 80);
    }
  }

  private syncMediaAnchorRect(): void {
    if (ENABLE_MEDIA_SNIFFER) {
      if (this.mediaPlayerAnchor === null || this.isMediaPlayerFullscreen) { return; }
      const tab = this.tabs.find((t: BrowserTab) => t.id === this.activePlayingTabId);
      if (tab === undefined || !tab.isControllerAttached || tab.isNewTab) { return; }
      try {
        tab.controller.runJavaScript(MediaSniffer.getAnchorRectScript()).then((raw: string) => {
          if (this.mediaPlayerAnchor === null) { return; }
          const probe = MediaSniffer.parseAnchorResult(raw);
          if (probe === null) { this.closeMediaPlayer(); return; }
          const next = this.mediaAnchorFromProbe(probe);
          const cur = this.mediaPlayerAnchor;
          if (Math.abs(cur.x - next.x) < 0.5 && Math.abs(cur.y - next.y) < 0.5 &&
            Math.abs(cur.width - next.width) < 0.5 && Math.abs(cur.height - next.height) < 0.5) { return; }
          this.mediaPlayerAnchor = next;
        }).catch(() => {});
      } catch (_e) {}
    }
  }

  private releasePageAnchor(): void {
    if (ENABLE_MEDIA_SNIFFER) {
      if (!this.hasPageAnchor) { return; }
      this.hasPageAnchor = false;
      const tab = this.tabs.find((t: BrowserTab) => t.id === this.activePlayingTabId);
      if (tab === undefined || !tab.isControllerAttached || tab.isNewTab) { return; }
      try { tab.controller.runJavaScript(MediaSniffer.getReleaseAnchorScript()).catch(() => {}); } catch (_e) {}
    }
  }

  private playSniffedMediaInPage(item: SniffedMediaItem): void {
    if (ENABLE_MEDIA_SNIFFER) {
      if (item.isDrmProtected) { this.toast(mediaSnifferText('toast_drm_play')); return; }
      const active = this.activeTab();
      if (active === null || active.isNewTab || !active.isControllerAttached || item.kind === 'audio') {
        this.playSniffedMedia(item); return;
      }
      const tabId = active.id;
      try {
        active.controller.runJavaScript(MediaSniffer.getAnchorVideoScript(item.url, item.frameUrl, item.capturedReferer)).then((raw: string) => {
          if (this.activeTabId !== tabId) {
            try { active.controller.runJavaScript(MediaSniffer.getReleaseAnchorScript()).catch(() => {}); } catch (_e) {}
            return;
          }
          const probe = MediaSniffer.parseAnchorResult(raw);
          if (probe === null) { this.toast(mediaSnifferText('toast_no_inline')); this.playSniffedMedia(item); return; }
          this.playSniffedMedia(item);
          this.mediaPlayerAnchor = this.mediaAnchorFromProbe(probe);
          this.hasPageAnchor = true;
          this.scheduleMediaAnchorSync();
        }).catch(() => { if (this.activeTabId === tabId) { this.playSniffedMedia(item); } });
      } catch (_e) { this.playSniffedMedia(item); }
    }
  }

  private closeMediaPlayer(): void {
    if (this.isMediaPlayerFullscreen) {
      this.isMediaPlayerFullscreen = false;
      this.setFullScreenWindowMode(false);
    }
    if (this.mediaAnchorSyncTimerId !== -1) { clearTimeout(this.mediaAnchorSyncTimerId); this.mediaAnchorSyncTimerId = -1; }
    this.releasePageAnchor();
    this.mediaPlayerAnchor = null;
    this.activePlayingMedia = null;
    this.activePlayingTabId = '';
    this.activePlayingIsIncognito = false;
    this.isMediaPlayerMini = false;
    this.refreshPalette();
  }
  private onWebScroll(t: BrowserTab, y: number): void {
    if (t.id !== this.activeTabId) { return; }
    if (this.mediaPlayerAnchor !== null) { this.scheduleMediaAnchorSync(); }
    t.lastScrollY = y; const delta = y - this.lastScrollY; const blocked = this.hasBlockingOverlay();
    const scrolled = y > 16;
    if (this.isPageScrolled !== scrolled) { this.isPageScrolled = scrolled; }
    // When JS bridge is already active, in-page passive scroll listener reports color changes with zero host IPC churn
    if (!this.liveThemeBridgeTabs.has(t.id) && this.themeScrollTimerId === -1) {
      const nowScroll = Date.now();
      const delay = nowScroll - this.lastThemeScrollSampleAt >= 280 ? 180 : 320;
      const scrollTabId = t.id;
      const scrollSeq = t.navSeq;
      this.themeScrollTimerId = setTimeout(() => {
        this.themeScrollTimerId = -1;
        this.lastThemeScrollSampleAt = Date.now();
        const active = this.activeTab();
        if (active !== null && active.id === scrollTabId && active.navSeq === scrollSeq) {
          this.sampleTabThemeColor(active);
        }
      }, delay);
    }
    if (y <= 180 || blocked) {
      if (this.showScrollTopFab) { this.showScrollTopFab = false; }
      this.scrollTopAccum = 0;
      this.scrollTopSuppressUntil = 0;
    } else {
      const nowScroll = Date.now();
      if (nowScroll < this.scrollTopSuppressUntil) {
        if (delta > 4) {
          this.scrollTopSuppressUntil = 0;
          this.scrollTopAccum = delta;
        } else {
          this.scrollTopAccum = 0;
        }
      } else {
        if ((delta > 0 && this.scrollTopAccum < 0) || (delta < 0 && this.scrollTopAccum > 0)) {
          this.scrollTopAccum = 0;
        }
        this.scrollTopAccum += delta;
        if (y > 480 && (delta < -6 || this.scrollTopAccum <= -18) && !this.showScrollTopFab) {
          this.showScrollTopFab = true;
        } else if ((delta > 16 || this.scrollTopAccum >= 28) && this.showScrollTopFab) {
          this.showScrollTopFab = false;
        }
      }
    }
    if (!this.settings.autoHideToolbar || blocked || this.showFindBar || y <= 4) {
      if (!this.isToolbarVisible) { this.isToolbarVisible = true; }
      if (this.isToolbarCollapsed && (blocked || this.showFindBar || !this.isToolbarManuallyCollapsed)) {
        this.isToolbarCollapsed = false;
        if (blocked || this.showFindBar) { this.isToolbarManuallyCollapsed = false; }
      }
      this.lastScrollY = y; this.scrollAccum = 0; return;
    }
    this.lastScrollY = y;
    if (this.isToolbarManuallyCollapsed && this.isToolbarCollapsed) { this.scrollAccum = 0; return; }
    const now = Date.now();
    if (now < this.scrollFreezeUntil) { this.scrollAccum = 0; return; }
    if ((delta > 0 && this.scrollAccum < 0) || (delta < 0 && this.scrollAccum > 0)) { this.scrollAccum = 0; }
    this.scrollAccum += delta;
    const bottomFloating = this.viewport.effectiveToolbarPosition === ToolbarPosition.BOTTOM;
    if (this.scrollAccum > 28 && y > 48) {
      if (bottomFloating) {
        if (!this.isToolbarCollapsed) { this.isToolbarCollapsed = true; }
      } else if (this.isToolbarVisible) {
        this.isToolbarVisible = false;
      }
      this.scrollAccum = 0; this.scrollFreezeUntil = now + MOTION_SHEET + 60;
    } else if (this.scrollAccum < -16) {
      if (bottomFloating) {
        this.isToolbarCollapsed = false;
      } else if (!this.isToolbarVisible) {
        this.isToolbarVisible = true; this.isToolbarCollapsed = false;
      }
      this.scrollAccum = 0; this.scrollFreezeUntil = now + MOTION_SHEET + 60;
    }
  }
  private collapseToolbarToCapsule(): void {
    if (this.viewport.effectiveToolbarPosition !== ToolbarPosition.BOTTOM) { return; }
    this.isToolbarVisible = true;
    this.isToolbarCollapsed = true;
    this.isToolbarManuallyCollapsed = true;
    this.scrollAccum = 0;
    this.scrollFreezeUntil = Date.now() + MOTION_SHEET + 60;
  }
  private expandToolbarFromCapsule(): void {
    this.isToolbarVisible = true; this.isToolbarCollapsed = false; this.isToolbarManuallyCollapsed = false;
    this.scrollAccum = 0;
    this.scrollFreezeUntil = Date.now() + MOTION_SHEET + 60;
  }
  private openFindInPage(): void {
    if (this.webSelectionPulseTimerId !== -1) {
      clearTimeout(this.webSelectionPulseTimerId);
      this.webSelectionPulseTimerId = -1;
    }
    this.restoreActiveWebIfNeeded();
    if (this.showFindBar) { return; }
    const active = this.activeTab();
    if (active === null || active.isNewTab) { return; }
    if (!active.isSleeping && active.isControllerAttached) {
      try {
        active.controller.runJavaScript(
          '(function(){try{var s=window.getSelection&&window.getSelection();if(s&&s.removeAllRanges){s.removeAllRanges();}}catch(_e){}})()'
        ).catch(() => {});
      } catch (_e) {}
    }
    this.findTabId = active.id;
    this.findKeyword = '';
    this.findActiveOrdinal = 0;
    this.findTotalMatches = 0;
    this.findSearchDone = true;
    this.showFindBar = true;
  }

  private performFindInPage(kw: string): void {
    this.restoreActiveWebIfNeeded();
    this.findKeyword = kw;
    if (kw.trim().length === 0) {
      this.findActiveOrdinal = 0;
      this.findTotalMatches = 0;
      this.findSearchDone = true;
      this.withCtrl((c: webview.WebviewController) => c.clearMatches());
      return;
    }
    const active = this.activeTab();
    if (active === null || active.isNewTab || active.isSleeping || !active.isControllerAttached || active.loadError.length > 0) {
      this.findActiveOrdinal = 0;
      this.findTotalMatches = 0;
      this.findSearchDone = true;
      return;
    }
    this.findTabId = active.id;
    try {
      this.findSearchDone = false;
      active.controller.searchAllAsync(kw);
    } catch (_e) {
      this.findActiveOrdinal = 0;
      this.findTotalMatches = 0;
      this.findSearchDone = true;
    }
  }

  private stepFindInPage(forward: boolean): void {
    this.restoreActiveWebIfNeeded();
    if (this.findKeyword.trim().length === 0) { return; }
    this.withCtrl((c: webview.WebviewController) => c.searchNext(forward));
  }

  private closeFind(): void {
    const ownerId = this.findTabId.length > 0 ? this.findTabId : this.activeTabId;
    this.showFindBar = false;
    this.findTabId = '';
    this.findKeyword = '';
    this.findActiveOrdinal = 0;
    this.findTotalMatches = 0;
    this.findSearchDone = true;
    this.restoreActiveWebIfNeeded();
    if (ownerId.length > 0) {
      const owner = this.tabs.find((t: BrowserTab) => t.id === ownerId);
      if (owner !== undefined && !owner.isNewTab && !owner.isSleeping && owner.isControllerAttached) {
        try { owner.controller.clearMatches(); } catch (_e) {}
      }
    }
  }

  private resolveUndoSnackbarLayout(): SnackbarLayoutMetrics {
    const hasBlockingOverlay = this.showTabSwitcher || this.activePanel !== ActivePanelType.NONE ||
      this.showDownloads || this.showAdBlockRulesSheet || this.showSiteSettingsOverlay || this.showWebDavSyncSheet;
    const bottomMargin = this.showTabSwitcher ? 68 : (hasBlockingOverlay ? 16 : this.viewport.snackbarBottomMargin);
    const sideDockVisible = !this.isFullScreenVideo && !this.isElementPickerActive && !this.showFindBar;
    const sideDockBtnCount = 3 + (!this.activeIsNewTab ? 2 : 0) +
      (!this.activeIsNewTab && ENABLE_MEDIA_SNIFFER && this.settings.mediaSnifferEnabled && this.activeSniffedMediaCount > 0 ? 1 : 0);
    return resolveSnackbarLayout(
      this.layout, this.windowSafeInsets, this.viewport,
      this.settings.smartAdaptiveLayout, this.undoLockedHand,
      this.settings.sideDockRatioY, bottomMargin,
      hasBlockingOverlay, sideDockVisible, 6 + sideDockBtnCount * 40
    );
  }

  @Builder
  private buildUndoSnackbar(sb: SnackbarLayoutMetrics) {
    PassThroughLayer({ alignContent: sb.alignContent }) {
      Row({ space: 10 }) {
        if (sb.mirrorActionLeft) {
          Button(this.undoActionLabel).height(32).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.accent).backgroundColor(this.palette.accentSoftBg).borderRadius(16).padding({ left: 14, right: 14 }).onClick(() => this.triggerUndo())
        }
        Text(this.undoBannerText).fontSize(13).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        if (!sb.mirrorActionLeft) {
          Button(this.undoActionLabel).height(32).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.accent).backgroundColor(this.palette.accentSoftBg).borderRadius(16).padding({ left: 14, right: 14 }).onClick(() => this.triggerUndo())
        }
      }.width(sb.widthVp).height(48).padding({ left: sb.padLeft, right: sb.padRight })
        .borderRadius(24)
        .attributeModifier(glassSurface(GlassSurface.FLOATING_PILL, this.palette, {
          shadowRadius: 24
        }))
        .margin({
          left: sb.marginLeft,
          right: sb.marginRight,
          bottom: sb.bottomMargin
        })
        .onClick(() => {})
        .transition(snackbarTransition(this.reducedMotion))
    }
  }

  @Builder
  private buildMountedWebTab(tab: BrowserTab, boundGen: number) {
    Web({ src: tab.url, controller: tab.controller, incognitoMode: tab.isIncognito })
      .id(`molly_web_${tab.id}`).width('100%').height('100%').backgroundColor(this.palette.pageBg)
      .expandSafeArea([SafeAreaType.SYSTEM], this.viewport.webSafeAreaEdges)
      .visibility(tab.id === this.activeTabId ? Visibility.Visible : Visibility.Hidden)
      .javaScriptAccess(true).domStorageAccess(true).fileAccess(this.isAllowedOfflineArchiveUrl(tab.url))
      .multiWindowAccess(true).allowWindowOpenMethod(true)
      .imageAccess(!this.settings.noImageMode).onlineImageAccess(!this.settings.noImageMode)
      .zoomAccess(true).overviewModeAccess(true).mixedMode(MixedMode.None).textZoomRatio(this.settings.textZoom)
      .geolocationAccess(true)
      .cacheMode(CacheMode.Default)
      .mediaPlayGestureAccess(this.sitePermissionRevision >= 0 &&
        SitePermissionManager.resolveDecision(tab.url, 'autoplay', tab.isIncognito) !== 'allow')
      .javaScriptOnDocumentStart(this.getDocumentStartScripts(tab.isIncognito))
      .darkMode(this.palette.isDark ? WebDarkMode.On : WebDarkMode.Off).forceDarkAccess(this.palette.isDark && this.settings.forceWebDark)
      .onControllerAttached(() => {
        if (tab.webGeneration !== boundGen) { return; }
        this.clearRefreshWatchdogForTab(tab.id);
        this.ensureSecondaryHydrated();
        tab.isControllerAttached = true; tab.isWebActive = null; tab.isRenderUnresponsive = false;
        KernelOptimizer.configureTabController(tab.controller, tab.isDesktopMode);
        AdBlocker.applyControllerAdsBlock(tab.controller, tab.url, tab.isIncognito);
        if (tab.isMuted) { try { tab.controller.setAudioMuted(true); } catch (_e) {} }
        if (this.settings.adBlockEnabled) { this.attachAdBlockBridge(tab); }
        if (ENABLE_MEDIA_SNIFFER) {
          if (this.settings.mediaSnifferEnabled) { this.attachMediaBridge(tab); }
        }
        if (this.settings.pullToRefreshEnabled) { this.attachPtrBridge(tab); }
        this.attachThemeColorBridge(tab);
        this.downloadManager.attachToController(
          tab.controller,
          this.appSubDir('downloads'),
          (recs: DownloadRecord[]) => { this.handleDownloadsUpdated(recs); },
          tab.id,
          (tid: string, u: string, f: string) => { this.handleTabDownloadStarted(tid, u, f); }
        );
        KernelOptimizer.syncTabActivity(this.tabs, this.activeTabId, tab.id === this.activeTabId);
      })
      .onAdsBlocked((e) => {
        if (tab.webGeneration !== boundGen) { return; }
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
        this.handleTabRenderExited(tab, boundGen);
      })
      .onRenderProcessNotResponding(() => {
        this.handleTabRenderNotResponding(tab, boundGen);
      })
      .onRenderProcessResponding(() => {
        if (tab.webGeneration === boundGen) { tab.isRenderUnresponsive = false; }
      })
      .onLoadIntercept((e) => {
        if (tab.webGeneration !== boundGen) { return false; }
        const req = e?.data;
        const u = req ? req.getRequestUrl() : '';
        if (!u || u.length === 0) { return false; }
        if (req && req.isMainFrame()) {
          let headers: Array<Header> | undefined = undefined;
          try { headers = req.getRequestHeader(); } catch (_he) {}
          if (ResourceAccelerator.isSpeculativePrerenderRequest(headers)) {
            return true;
          }
        }
        if (u.trim().toLowerCase().startsWith('file:') && !this.isAllowedOfflineArchiveUrl(u)) {
          return true;
        }
        if (ResourceAccelerator.isExternalAppScheme(u)) {
          let isMain = true;
          let isGesture = true;
          if (req) {
            try { isMain = req.isMainFrame(); } catch (_me) {}
            try { isGesture = req.isRequestGesture(); } catch (_ge) {}
          }
          if (!isMain && !isGesture) {
            return true;
          }
          if (this.handleExternalScheme(tab, u)) { return true; }
        }
        if (req && req.isMainFrame()) {
          const wasArchive = this.isAllowedOfflineArchiveUrl(tab.url);
          const nextArchive = this.isAllowedOfflineArchiveUrl(u);
          if (wasArchive !== nextArchive) {
            tab.navSeq++;
            tab.url = u;
            tab.title = UrlHelper.formatDisplayHost(u);
            tab.isLoading = true;
            tab.progress = 12;
            tab.loadError = '';
            KernelOptimizer.prepareTabForRecreate(tab, (t: BrowserTab) => this.detachAllWebBridges(t), false);
            this.applyMemory();
            this.syncState();
            this.persistSession();
            return true;
          }
          let isNavGesture = false;
          try { isNavGesture = req.isRequestGesture(); } catch (_ge) {}
          const isRecentBrowserNav = tab.lastBrowserNavAt > 0 && (Date.now() - tab.lastBrowserNavAt) < 4000;
          const sitePopupDecision = SitePermissionManager.resolveDecision(tab.url, 'popups', tab.isIncognito);
          const allowAiRedirect = tab.hasCommittedPage && !isNavGesture && !isRecentBrowserNav && sitePopupDecision !== 'allow';
          const decision = AdBlocker.evaluateMainFrameRedirect(tab.id, u, tab.url, tab.isIncognito, allowAiRedirect);
          if (decision.blocked) {
            tab.blockedCount = decision.reason === 'ai_redirect'
              ? AdBlocker.recordAiNetHit(tab.id)
              : AdBlocker.recordBlocked(tab.id, 1);
            this.scheduleBlockedSync();
            const blockedUrl = u;
            const targetTab = tab;
            const host = UrlHelper.formatDisplayHost(blockedUrl) || tr('外部网站', 'External site');
            const msg = decision.reason === 'ai_redirect'
              ? tr(`已拦截可疑自动跳转（${host}）`, `Blocked suspicious redirect (${host})`)
              : tr(`已拦截广告跳转（${host}）`, `Blocked ad redirect (${host})`);
            this.showUndo(msg, () => {
              AdBlocker.allowSiteTemporarily(targetTab.id, blockedUrl);
              targetTab.lastBrowserNavAt = Date.now();
              if (targetTab.isControllerAttached) {
                try { targetTab.controller.loadUrl(blockedUrl); } catch (_err) {}
              }
            }, tr('放行一次', 'Allow Once'), 4500, false);
            return true;
          }
          if (ResourceAccelerator.isOfficialHarmonyAppLink(u) && !this.isAppLinkFallbackActive(tab.id, u)) {
            const appDecision = SitePermissionManager.resolveDecision(tab.url.length > 0 ? tab.url : u, 'app_launch', tab.isIncognito);
            let isUserGesture = false;
            try { isUserGesture = req.isRequestGesture(); } catch (_ge) {}
            if (isUserGesture || appDecision !== 'block') {
              const targetTab = tab;
              const targetGen = boundGen;
              const targetUrl = u;
              this.tryOpenHarmonyAppLink(targetUrl, () => {
                this.markAppLinkFallback(targetTab.id, targetUrl);
                if (targetTab.webGeneration === targetGen && targetTab.isControllerAttached && targetTab.hasController()) {
                  try { targetTab.controller.loadUrl(targetUrl); } catch (_le) {}
                }
              });
              return true;
            }
            this.markAppLinkFallback(tab.id, u);
            this.showUndo(
              tr('此页面可用本机应用打开', 'Open this link in its app'),
              () => this.launchExternalApp(u),
              tr('打开', 'Open'),
              6000,
              false
            );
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
        if (tab.webGeneration !== boundGen || !e?.request) { return null; }
        try {
          if (e.request.isMainFrame() && ResourceAccelerator.isSpeculativePrerenderRequest(e.request.getRequestHeader())) {
            return ResourceAccelerator.createEmptyCancelledPrerenderResponse();
          }
        } catch (_pe) {}
        const res = ResourceAccelerator.handleInterceptRequest(e.request, tab.id, tab.url, tab.isIncognito);
        if (res !== null) { tab.blockedCount = AdBlocker.getTabBlockedCount(tab.id); this.scheduleBlockedSync(); return res; }
        if (ENABLE_MEDIA_SNIFFER) {
          if (this.settings.mediaSnifferEnabled) {
            try {
              if (!e.request.isMainFrame()) {
                const reqUrl = e.request.getRequestUrl();
                if (MediaSniffer.detectKindFromUrl(reqUrl).length > 0 && MediaSniffer.captureNativeRequest(
                  tab.id, reqUrl, tab.url, tab.title, e.request.getRequestHeader()
                )) {
                  this.scheduleMediaSync(tab.id);
                }
              }
            } catch (_err) {}
          }
        }
        return null;
      })
      .onConsole((e) => {
        if (tab.webGeneration !== boundGen || !tab.isReaderMode) { return false; }
        if ((e?.message ? e.message.getMessage() : '') === READER_EXIT_SIGNAL) {
          tab.isReaderMode = false;
          if (tab.id === this.activeTabId) {
            this.showScrollTopFab = false; this.scrollTopAccum = 0; this.scrollTopSuppressUntil = 0;
            this.scrollAccum = 0; this.lastScrollY = 0; this.isPageScrolled = false;
            if (this.showFindBar && this.findKeyword.trim().length > 0) {
              this.performFindInPage(this.findKeyword);
            }
          }
          this.syncState(); this.scheduleThemeColorSample(tab, 80); return true;
        }
        return false;
      })
      .onPageBegin((e) => {
        if (tab.webGeneration !== boundGen) { return; }
        if (this.mediaPlayerAnchor !== null && tab.id === this.activePlayingTabId) { this.closeMediaPlayer(); }
        this.clearRefreshWatchdogForTab(tab.id);
        tab.isRenderUnresponsive = false;
        const prevHost = tab.committedHost.length > 0 ? tab.committedHost : UrlHelper.formatDisplayHost(tab.url);
        if (e?.url) { tab.url = e.url; }
        const nextHost = UrlHelper.formatDisplayHost(tab.url);
        tab.navSeq++;
        this.cancelAiDomInject(tab.id);
        this.liveThemeBridgeTabs.delete(tab.id);
        if (prevHost !== nextHost) {
          tab.themeColor = '';
          tab.themeColorNativeDark = false;
          if (tab.id === this.activeTabId) { this.clearThemeSampleTimers(); }
        }
        tab.committedHost = nextHost;
        tab.isLoading = true; tab.isReaderMode = false; tab.progress = 15; tab.loadError = ''; tab.blockedCount = 0; tab.blockedPopupCount = 0;
        SitePermissionManager.clearTabVolatileState(tab.id);
        this.cancelPendingPermissionsForTab(tab.id);
        if (tab.id === this.activeTabId) {
          this.isElementPickerActive = false;
          if (this.showFindBar) {
            this.findActiveOrdinal = 0;
            this.findTotalMatches = 0;
            this.findSearchDone = this.findKeyword.trim().length === 0;
          }
        }
        if (tab.isControllerAttached) {
          AdBlocker.applyControllerAdsBlock(tab.controller, tab.url, tab.isIncognito);
          this.injectHostCosmetic(tab);
        }
        if (ENABLE_MEDIA_SNIFFER) {
          if (this.settings.mediaSnifferEnabled) {
            MediaSniffer.resetTab(tab.id, tab.url);
            if (tab.id === this.activeTabId) { this.activeSniffedMediaCount = 0; this.activeSniffedItems = []; }
          }
        }
        this.livePtrBridgeTabs.delete(tab.id);
        if (tab.id === this.activeTabId) { this.isPageScrolled = false; this.lastScrollY = 0; this.scrollAccum = 0; this.showScrollTopFab = false; this.scrollTopAccum = 0; this.scrollTopSuppressUntil = 0; this.webPtrTouchDecision = 'pending'; }
        AdBlocker.resetTabCount(tab.id); this.syncState();
      })
      .onProgressChange((e) => {
        if (!e || tab.webGeneration !== boundGen) { return; }
        if (e.newProgress > 15) { this.clearRefreshWatchdogForTab(tab.id); }
        tab.progress = e.newProgress;
        if (e.newProgress >= 100) { tab.isLoading = false; if (tab.id === this.activeTabId) { this.isPullRefreshing = false; } }
        if (tab.id === this.activeTabId) { this.activeProgress = tab.progress; this.activeIsLoading = tab.isLoading; }
      })
      .onTitleReceive((e) => {
        if (tab.webGeneration !== boundGen) { return; }
        if (e?.title) {
          tab.title = e.title;
          if (tab.id === this.activeTabId) { this.activeTitle = tab.title; }
          if (ENABLE_MEDIA_SNIFFER) {
            if (this.settings.mediaSnifferEnabled && MediaSniffer.onTopTitleChanged(tab.id, e.title)) {
              this.scheduleMediaSync(tab.id);
            }
          }
        }
      })
      .onFaviconReceived((e) => {
        if (tab.webGeneration !== boundGen) { return; }
        if (e?.favicon) {
          TabPreviewCache.setFavicon(tab.id, e.favicon, this.activeTabId);
          if (!tab.isIncognito) { FaviconService.saveFromPixelMap(tab.url, e.favicon); }
          this.bumpUiRevisionIfNeeded();
        }
      })
      .onPageVisible(() => {
        if (tab.webGeneration !== boundGen) { return; }
        this.clearRefreshWatchdogForTab(tab.id);
        tab.isRenderUnresponsive = false;
        if (!tab.isNewTab && tab.url.length > 0 && tab.url !== 'about:blank') {
          tab.hasCommittedPage = true;
          tab.renderExitRecoveryCount = 0;
        }
        this.sampleTabThemeColor(tab);
      })
      .onPageEnd((e) => {
        if (tab.webGeneration !== boundGen) { return; }
        this.clearRefreshWatchdogForTab(tab.id);
        tab.isRenderUnresponsive = false;
        if (tab.loadError.length === 0) {
          let committedUrl = '';
          if (tab.isControllerAttached && tab.hasController()) {
            try { committedUrl = tab.controller.getUrl() || ''; } catch (_gu) {}
          }
          const isSyntheticBlank = (u: string): boolean =>
            u === 'about:blank' || u.startsWith('chrome-error://');
          if (committedUrl.length > 0 && (!isSyntheticBlank(committedUrl) || tab.url === 'about:blank')) {
            tab.url = committedUrl;
          } else if (e?.url && (!isSyntheticBlank(e.url) || tab.url === 'about:blank')) {
            tab.url = e.url;
          }
        }
        if (!tab.isNewTab && tab.url.length > 0 && tab.url !== 'about:blank' && tab.loadError.length === 0) {
          tab.hasCommittedPage = true;
          tab.renderExitRecoveryCount = 0;
        }
        tab.isLoading = false; tab.progress = 100; if (tab.id === this.activeTabId) { this.isPullRefreshing = false; }
        if (tab.isControllerAttached && tab.loadError.length === 0) {
          this.injectHostCosmetic(tab);
          this.sampleTabThemeColor(tab);
          this.scheduleThemeColorSample(tab, 450, 3200);
          if (this.settings.adBlockEnabled && this.settings.adBlockAiEnabled) {
            this.injectAiDomShield(tab);
          }
        }
        try {
          tab.canGoBack = tab.controller.accessBackward(); tab.canGoForward = tab.controller.accessForward();
          if (tab.loadError.length === 0) {
            const t = tab.controller.getTitle(); if (t) { tab.title = t; }
          }
        } catch (_e) {}
        if (tab.loadError.length === 0) { this.recordHistory(tab); }
        this.syncState(); this.persistSession();
        if (tab.id === this.activeTabId) {
          if (this.showFindBar && this.findKeyword.trim().length > 0) {
            this.performFindInPage(this.findKeyword);
          }
          this.scheduleActivePreviewCapture(320);
        }
      })
      .onRefreshAccessedHistory(() => {
        if (tab.webGeneration !== boundGen) { return; }
        try {
          tab.canGoBack = tab.controller.accessBackward(); tab.canGoForward = tab.controller.accessForward();
          const prevHost = AdBlockRuleEngine.extractHost(tab.url);
          let prevNav = '';
          if (ENABLE_MEDIA_SNIFFER) {
            if (this.settings.mediaSnifferEnabled) { prevNav = MediaSniffer.normalizeNavigationUrl(tab.url); }
          }
          const u = tab.controller.getUrl();
          if (u) { tab.url = u; }
          const nextHost = AdBlockRuleEngine.extractHost(tab.url);
          if (u && nextHost.length > 0 && nextHost !== prevHost) {
            AdBlocker.applyControllerAdsBlock(tab.controller, tab.url, tab.isIncognito);
            this.injectHostCosmetic(tab);
          }
          if (ENABLE_MEDIA_SNIFFER) {
            if (this.settings.mediaSnifferEnabled && u) {
              const nextNav = MediaSniffer.normalizeNavigationUrl(tab.url);
              if (prevNav.length > 0 && nextNav !== prevNav) {
                MediaSniffer.onSpaNavigation(tab.id, tab.url, tab.title);
                if (tab.id === this.activeTabId) { this.syncActiveSniffedMedia(); }
              }
            }
          }
          if (tab.id === this.activeTabId) { this.scheduleThemeColorSample(tab, 200); }
          this.syncState();
        } catch (_e) {}
      })
      .onScroll((e) => { if (e && tab.webGeneration === boundGen) { this.onWebScroll(tab, e.yOffset); } })
      .onOverScroll((e) => {
        if (e && tab.webGeneration === boundGen && tab.id === this.activeTabId && !this.isToolbarVisible && !this.hasBlockingOverlay() && Math.abs(e.yOffset) > 0) {
          this.isToolbarVisible = true; this.isToolbarCollapsed = false; this.isToolbarManuallyCollapsed = false; this.scrollAccum = 0; this.scrollFreezeUntil = Date.now() + MOTION_SHEET;
        }
      })
      .onWindowNew((e) => {
        if (tab.webGeneration !== boundGen) { if (e?.handler) { e.handler.setWebController(null); } return; }
        if (e?.handler) { e.handler.setWebController(null); }
        const rawTarget = (e?.targetUrl || '').trim();
        const lowTarget = rawTarget.toLowerCase();
        if (rawTarget.length === 0 || lowTarget === 'about:blank' || lowTarget.startsWith('javascript:')) {
          return;
        }
        if (this.handleExternalScheme(tab, rawTarget)) { return; }

        // Layered popup evaluation: Per-site popup override -> Global popups + EasyList $popup
        const sitePopupOverride = SitePermissionManager.getSiteOverride(tab.url, 'popups', tab.isIncognito);
        const globalPopupDefault = SitePermissionManager.getGlobalDefault('popups');
        const tempAllowed = AdBlocker.isPopupTemporarilyAllowed(tab.id, rawTarget);
        let blocked = false;
        let blockReason: NavBlockReason | 'site_popup_block' = '';

        if (!tempAllowed) {
          if (sitePopupOverride === 'block') {
            // 1. User explicitly set this site to strictly block all popups
            blocked = true; blockReason = 'site_popup_block';
          } else if (sitePopupOverride === 'allow' || globalPopupDefault === 'allow') {
            // 2. Popups allowed by site override or global default: only block explicit EasyList $popup ads
            if (AdBlocker.shouldBlockPopupByAdRulesOnly(rawTarget, tab.url, tab.isIncognito)) {
              blocked = true; blockReason = 'ad_popup';
            }
          } else {
            const popDecision = AdBlocker.evaluatePopup(tab.id, rawTarget, tab.url, e.isUserTrigger, tab.isIncognito);
            if (popDecision.blocked) { blocked = true; blockReason = popDecision.reason; }
          }
        }

        if (blocked) {
          tab.blockedCount = blockReason === 'ai_popup'
            ? AdBlocker.recordAiNetHit(tab.id)
            : AdBlocker.recordBlocked(tab.id, 1);
          this.scheduleBlockedSync();
          const popHost = UrlHelper.formatDisplayHost(rawTarget) || tr('新窗口', 'Popup');
          const ledger = SitePermissionManager.recordBlockedPopup(
            tab.id, tab.url, rawTarget, popHost, blockReason, !!e.isAlert, !!e.isUserTrigger
          );
          tab.blockedPopupCount = ledger.count;
          if (tab.id === this.activeTabId) { this.syncSitePermissionUiState(false); }

          if (ledger.shouldNotifyBanner && tab.id === this.activeTabId) {
            // 3A policy: non-ad-rule popups show one restrained banner per page load; ad_popup stays silent in badge/list
            this.showUndo(tr(`已拦截弹出式窗口（${popHost}）`, `Blocked popup (${popHost})`), () => {
              this.openBlockedPopupsSheet();
            }, tr('查看', 'View'), 4200, false);
          }
          return;
        }

        const spawned = this.makeTab(rawTarget, tab.isIncognito, this.settings.desktopModeDefault);
        spawned.originTabId = tab.id;
        this.tabs = [...this.tabs, spawned];
        this.tabAddedPulseSeq++;
        this.activateTab(spawned.id);
        this.notifyNewTabOpened(spawned, tab.id, false);
      })
      .onSearchResultReceive((e) => {
        if (e && this.showFindBar && this.findKeyword.trim().length > 0 && tab.webGeneration === boundGen &&
          tab.id === this.activeTabId && (this.findTabId.length === 0 || tab.id === this.findTabId)) {
          this.findActiveOrdinal = e.activeMatchOrdinal;
          this.findTotalMatches = e.numberOfMatches;
          this.findSearchDone = e.isDoneCounting !== false;
        }
      })
      .onFullScreenEnter((e) => { if (tab.webGeneration !== boundGen) { return; } this.isFullScreenVideo = true; this.fullScreenHandler = e ? e.handler : null; this.setFullScreenWindowMode(true); })
      .onFullScreenExit(() => { if (tab.webGeneration !== boundGen) { return; } this.isFullScreenVideo = false; this.fullScreenHandler = null; this.setFullScreenWindowMode(false); })
      .onShowFileSelector((e) => (e && tab.webGeneration === boundGen) ? this.openFileSelector(e.fileSelector, e.result) : false)
      .onPermissionRequest((e) => { if (tab.webGeneration === boundGen && e?.request) { this.handleWebPermissionRequest(tab, e.request); } })
      .onGeolocationShow((e) => { if (tab.webGeneration === boundGen && e?.geolocation) { this.handleWebGeolocationRequest(tab, e.origin || tab.url, e.geolocation); } })
      .onScreenCaptureRequest((e) => { if (tab.webGeneration === boundGen && e?.handler) { this.handleWebScreenCaptureRequest(tab, e.handler); } })
      .onSslErrorEvent((e) => {
        if (tab.webGeneration !== boundGen) { return; }
        if (e?.handler) { e.handler.handleCancel(); }
        if (!e?.isMainFrame) { return; }
        this.clearRefreshWatchdogForTab(tab.id);
        tab.isLoading = false; tab.loadError = tr('此网站安全证书校验未通过，Molly 已阻止连接以保护您的隐私安全。', 'Certificate verification failed. Molly blocked this connection to protect your privacy.');
        if (this.showFindBar && tab.id === this.activeTabId) {
          this.findActiveOrdinal = 0; this.findTotalMatches = 0; this.findSearchDone = true;
        }
        this.syncState();
      })
      .onContextMenuShow((e) => {
        if (!e || tab.webGeneration !== boundGen) { return false; }
        const linkUrl = e.param ? (e.param.getLinkUrl() || '') : '';
        const srcUrl = e.param ? (e.param.getSourceUrl() || '') : '';
        const imageUrl = (e.param && e.param.existsImageContents() && srcUrl.length > 0) ? srcUrl : '';
        if (linkUrl.length === 0 && imageUrl.length === 0) { return false; }
        this.contextMenuResult = e.result ? e.result : null;
        this.contextMenuData = { linkUrl, imageUrl, linkText: e.param ? (e.param.getSelectionText() || '') : '' };
        fireHaptic(HAPTIC_LONG_PRESS); this.showContextMenu = true; return true;
      })
      .onAlert((e) => { if (!e || tab.webGeneration !== boundGen) { return false; } this.openJsDialog(tab.id, 'alert', e.url || tab.url, e.message || '', '', e.result); return true; })
      .onConfirm((e) => { if (!e || tab.webGeneration !== boundGen) { return false; } this.openJsDialog(tab.id, 'confirm', e.url || tab.url, e.message || '', '', e.result); return true; })
      .onPrompt((e) => { if (!e || tab.webGeneration !== boundGen) { return false; } this.openJsDialog(tab.id, 'prompt', e.url || tab.url, e.message || '', e.value || '', e.result); return true; })
      .onErrorReceive((e) => {
        if (tab.webGeneration !== boundGen || !e?.request?.isMainFrame()) { return; }
        let errHeaders: Array<Header> | undefined = undefined;
        try { errHeaders = e.request.getRequestHeader(); } catch (_eh) {}
        if (ResourceAccelerator.isSpeculativePrerenderRequest(errHeaders)) { return; }
        this.clearRefreshWatchdogForTab(tab.id);
        const code = e.error ? e.error.getErrorCode() : 0; const info = e.error ? e.error.getErrorInfo() : tr('网页加载失败', 'Failed to load webpage');
        if (code === -3 || info.includes('ERR_ABORTED')) { return; }
        tab.isLoading = false; tab.loadError = info;
        if (this.showFindBar && tab.id === this.activeTabId) {
          this.findActiveOrdinal = 0; this.findTotalMatches = 0; this.findSearchDone = true;
        }
        this.syncState();
      })
  }

  build() {
    Stack({ alignContent: this.viewport.effectiveToolbarPosition === ToolbarPosition.TOP ? Alignment.Top : Alignment.Bottom }) {
      // 0. Dedicated Top Status-Bar Color Fusion Backdrop (direct leaf child of root Stack; expands TOP only, zero WebView relayout, zero bottom 3-button nav bleed)
      Column()
        .width('100%').height('100%')
        .backgroundColor(this.effectiveStatusBarBg())
        .animation(fastMotion(MOTION_SHEET, this.reducedMotion))
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
        .hitTestBehavior(HitTestMode.None)

      // 1. Web Viewport + New Tab Page + Network Error
      Stack({ alignContent: Alignment.Center }) {
        Stack() {
          ForEach(this.mountedWebTabs, (tab: BrowserTab) => {
            this.buildMountedWebTab(tab, tab.webGeneration);
          }, (tab: BrowserTab) => tabMountKey(tab))
        }.width('100%').height('100%').backgroundColor(this.palette.pageBg)
          .expandSafeArea([SafeAreaType.SYSTEM], this.viewport.webSafeAreaEdges)
          .onAreaChange((_o: Area, n: Area) => {
            this.webAreaX = Number(n.globalPosition.x); this.webAreaY = Number(n.globalPosition.y);
            this.webAreaW = Number(n.width); this.webAreaH = Number(n.height);
            if (this.mediaPlayerAnchor !== null) { this.scheduleMediaAnchorSync(); }
          })

        if (this.activeIsNewTab) {
          Column() {
            NewTabPage({
              palette: this.palette, isIncognito: this.activeIsIncognito, searchEngine: this.settings.searchEngine,
              customSearchEngineName: this.settings.customSearchEngineName, customSearchEngineTemplate: this.settings.customSearchEngineTemplate,
              toolbarPosition: this.viewport.effectiveToolbarPosition,
              shortcuts: this.shortcuts,
              bottomClearance: this.viewport.toolbarBottomAboveSafe,
              safeLeft: this.windowSafeInsets.safeLeft, safeRight: this.windowSafeInsets.safeRight,
              layout: this.layout,
              onSearchBarTap: () => this.openOmnibox(), onOpenUrl: (u: string) => this.navigate(u),
              onRequestAddShortcut: () => { this.ensureSecondaryHydrated(); this.showAddShortcutSheet = true; },
              onRemoveShortcut: (id: string) => this.removeShortcutWithUndo(id),
              onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('ntp', h)
            })
          }.width('100%').height('100%')
            .transition(
              TransitionEffect.OPACITY.animation(fastMotion(MOTION_STANDARD, this.reducedMotion))
                .combine(TransitionEffect.scale({ x: 0.96, y: 0.96 }).animation(fastMotion(MOTION_STANDARD, this.reducedMotion)))
            )
        }

        if (!this.activeIsNewTab && this.activeLoadError.length > 0 && !this.activeIsLoading) {
          Column() {
            EmptyStateView({
              palette: this.palette,
              icon: $r('app.media.ic_globe'),
              title: trLang(this.isZh, '无法访问此网页', 'Unable to Reach This Page'),
              subtitle: this.activeLoadError,
              actionLabel: trLang(this.isZh, '重新加载', 'Reload'),
              onAction: () => this.reloadOrStop()
            })
          }.width('100%').height('100%').backgroundColor(this.palette.pageBg)
            .expandSafeArea([SafeAreaType.SYSTEM], this.viewport.webSafeAreaEdges)
            .transition(fullPageTransition(this.reducedMotion))
        }
      }.width('100%').height('100%').padding({ top: this.viewport.webPadTop, bottom: this.viewport.webPadBottom }).clip(true)
        .backgroundColor(this.palette.pageBg)
        .expandSafeArea([SafeAreaType.SYSTEM], this.viewport.webSafeAreaEdges)
        .parallelGesture(
          PanGesture({ direction: PanDirection.Down, distance: 18 })
            .onActionStart(() => {
              this.pullHapticFired = false;
              this.pullEligible = this.settings.pullToRefreshEnabled && !this.activeIsNewTab && !this.activeIsLoading &&
                !this.isFullScreenVideo && !this.hasBlockingOverlay() && this.lastScrollY <= 2 &&
                this.webPtrTouchDecision !== 'deny';
              if (this.pullEligible && !this.livePtrBridgeTabs.has(this.activeTabId) && this.webPtrTouchDecision === 'pending') {
                const active = this.activeTab();
                if (active !== null && active.isControllerAttached && !active.isNewTab) {
                  const gSeq = ++this.ptrPullGestureSeq;
                  const tabId = active.id;
                  try {
                    active.controller.runJavaScript(PullRefreshGuard.getLastDecisionExpression()).then((res: string) => {
                      if (this.ptrPullGestureSeq !== gSeq || this.activeTabId !== tabId) { return; }
                      const allowed = PullRefreshGuard.parseBridgeDecision(res);
                      this.webPtrTouchDecision = allowed ? 'allow' : 'deny';
                      if (!allowed) { this.cancelPullGesture(); }
                    }).catch(() => {});
                  } catch (_err) {}
                }
              }
            })
            .onActionUpdate((e: GestureEvent) => {
              if (!this.pullEligible || !e) { return; }
              if (this.lastScrollY > 2 || this.webPtrTouchDecision === 'deny') { this.cancelPullGesture(); return; }
              if (this.webPtrTouchDecision !== 'allow') { return; }
              const dy = e.offsetY;
              const absX = Math.abs(e.offsetX);
              if (this.pullDistanceVp === 0 && absX > Math.max(24, dy * 0.55)) { this.pullEligible = false; return; }
              const effectivePull = dy - DEEP_PULL_DEADZONE_VP;
              if (effectivePull > 0) {
                const quantized = Math.round(Math.min(DEEP_PULL_MAX_VP, effectivePull) * 2) / 2;
                if (this.pullDistanceVp !== quantized) { this.pullDistanceVp = quantized; }
                if (effectivePull >= DEEP_PULL_THRESHOLD_VP && !this.pullHapticFired) { this.pullHapticFired = true; fireHaptic(HAPTIC_THRESHOLD); }
                else if (effectivePull < DEEP_PULL_THRESHOLD_VP - 16 && this.pullHapticFired) { this.pullHapticFired = false; }
              } else if (this.pullDistanceVp !== 0) { this.pullDistanceVp = 0; }
            })
            .onActionEnd(() => {
              if (this.pullEligible && this.webPtrTouchDecision !== 'deny' && this.pullDistanceVp >= DEEP_PULL_THRESHOLD_VP) {
                this.isPullRefreshing = true; this.pullDistanceVp = 0; this.triggerPullRefresh();
              } else if (this.pullDistanceVp !== 0) { this.pullDistanceVp = 0; }
              this.pullEligible = false; this.pullHapticFired = false;
            })
            .onActionCancel(() => this.cancelPullGesture())
        )

      // 2. Deep Pull-to-Refresh Puck
      if (!this.isFullScreenVideo && !this.activeIsNewTab && (this.pullDistanceVp > 0 || this.isPullRefreshing)) {
        PassThroughLayer({ alignContent: Alignment.Top, hitMode: HitTestMode.None }) {
          PullToRefreshIndicator({
            palette: this.palette, pullDistanceVp: this.pullDistanceVp, thresholdVp: DEEP_PULL_THRESHOLD_VP, isRefreshing: this.isPullRefreshing,
            topBaseOffset: this.viewport.pullRefreshTopOffset
          })
        }
      }

      // 3. Molly Single-Row Toolbar (direct sibling in root Stack — zero .position() so expandSafeArea & sibling hit-blocking both work 100% natively)
      if (!this.isFullScreenVideo && !this.isElementPickerActive && !(this.showFindBar && this.viewport.effectiveToolbarPosition === ToolbarPosition.SIDE_FLOATING)) {
        BrowserToolbar({
          palette: this.palette, toolbarPosition: this.viewport.effectiveToolbarPosition, isVisible: this.viewport.effectiveToolbarVisible,
          viewport: this.viewport, reducedMotion: this.reducedMotion, currentUrl: this.activeUrl, isNewTab: this.activeIsNewTab,
          isLoading: this.activeIsLoading, progress: this.activeProgress, canGoBack: this.activeCanGoBack, canGoForward: this.activeCanGoForward,
          tabCount: this.activeGroupTabCount, tabAddedPulseSeq: this.tabAddedPulseSeq, isIncognito: this.activeIsIncognito, isDesktopMode: this.activeIsDesktopMode, isReaderMode: this.activeIsReaderMode,
          isMuted: this.activeIsMuted, blockedCount: this.activeBlockedCount,
          blockedPopupCount: this.activeBlockedPopupCount,
          sniffedMediaCount: ENABLE_MEDIA_SNIFFER ? (this.settings.mediaSnifferEnabled ? this.activeSniffedMediaCount : 0) : 0,
          activeDownloadCount: this.activeDownloadCount,
          effectiveHand: this.effectiveHand(),
          smartAdaptiveLayout: this.settings.smartAdaptiveLayout, layout: this.layout,
          sideDockRatioY: this.settings.sideDockRatioY, collapsed: this.isToolbarCollapsed,
          showScrollTopAction: this.showScrollTopFab && !this.isFullScreenVideo && !this.activeIsNewTab && !this.hasBlockingOverlay(),
          onSideDockRatioYChange: (ratioY: number) => this.patchSettings((d: BrowserSettings) => { d.sideDockRatioY = ratioY; }),
          onCollapseToCapsule: () => this.collapseToolbarToCapsule(),
          onCollapsedTap: () => this.expandToolbarFromCapsule(),
          onScrollToTop: () => this.scrollActivePageToTop(),
          onBack: () => this.withCtrl((c: webview.WebviewController) => { if (c.accessBackward()) { const a = this.activeTab(); if (a !== null) { a.lastBrowserNavAt = Date.now(); } c.backward(); this.isToolbarVisible = true; this.isToolbarCollapsed = false; this.isToolbarManuallyCollapsed = false; } }),
          onForward: () => this.withCtrl((c: webview.WebviewController) => { if (c.accessForward()) { const a = this.activeTab(); if (a !== null) { a.lastBrowserNavAt = Date.now(); } c.forward(); this.isToolbarVisible = true; this.isToolbarCollapsed = false; this.isToolbarManuallyCollapsed = false; } }),
          onBackLongPress: () => this.openTabHistory(false), onForwardLongPress: () => this.openTabHistory(true),
          onReloadOrStop: () => this.reloadOrStop(), onOmniboxTap: () => this.openOmnibox(),
          onSiteInfoTap: () => { this.prepareOverlay(); this.syncSitePermissionUiState(false, true); this.showSiteInfo = true; },
          onBlockedPopupTap: () => this.openBlockedPopupsSheet(), onMediaSniffTap: () => this.openMediaSniffSheet(),
          onTabSwitcherTap: () => this.openTabSwitcher(),
          onTabCounterLongPress: () => { this.prepareOverlay(); this.showTabQuickActions = true; },
          onSwipeSwitchTab: (d: number) => this.swipeTab(d),
          onMenuTap: () => { this.prepareOverlay(true); this.showOverflowMenu = true; }
        })
      }

      // 5. Find-in-Page Bar (direct sibling at same anchor edge as BrowserToolbar)
      if (this.showFindBar) {
        FindInPageBar({
          palette: this.palette, toolbarPosition: this.viewport.effectiveToolbarPosition, layout: this.layout,
          safeLeft: this.windowSafeInsets.safeLeft, safeRight: this.windowSafeInsets.safeRight,
          activeMatchOrdinal: this.findActiveOrdinal, totalMatches: this.findTotalMatches, searchDone: this.findSearchDone,
          onSearch: (kw: string) => this.performFindInPage(kw),
          onPrev: () => this.stepFindInPage(false), onNext: () => this.stepFindInPage(true), onClose: () => this.closeFind()
        })
      }

      // 6. Site Info Sheet
      if (this.showSiteInfo && !this.activeIsNewTab) {
        SiteInfoSheet({
          palette: this.palette, toolbarPosition: this.viewport.effectiveToolbarPosition,
          topMargin: this.viewport.menuTopMargin, bottomMargin: this.viewport.menuBottomMargin,
          safeLeft: this.windowSafeInsets.safeLeft, safeRight: this.windowSafeInsets.safeRight,
          currentUrl: this.activeUrl, pageTitle: this.activeTitle,
          blockedCount: this.activeBlockedCount, aiHiddenCount: this.activeAiHiddenCount, adBlockEnabled: this.settings.adBlockEnabled,
          isSiteWhitelisted: AdBlocker.isWhitelisted(this.activeUrl, this.activeIsIncognito),
          isReaderModeActive: this.activeIsReaderMode,
          isDesktopMode: this.activeIsDesktopMode, isMuted: this.activeIsMuted, isIncognito: this.activeIsIncognito, textZoom: this.settings.textZoom,
          blockedPopupCount: this.activeBlockedPopupCount,
          sitePopupDecision: this.activeSitePopupDecision,
          sitePermissions: this.activeSitePermissions,
          siteOverrideCount: this.activeSiteOverrideCount,
          layout: this.layout,
          sideAnchor: this.viewport.effectiveToolbarPosition === ToolbarPosition.SIDE_FLOATING
            ? ((this.settings.smartAdaptiveLayout && this.effectiveHand() === 'left') ? 'left' : 'right')
            : ((this.layout.floatingBarSideAnchor && this.settings.smartAdaptiveLayout)
              ? (this.effectiveHand() === 'left' ? 'left' : 'right') : 'center'),
          onDismiss: () => { this.showSiteInfo = false; }, onToggleSiteWhitelist: () => this.toggleWhitelist(),
          onStartElementPicker: () => this.startElementPicker(), onRestoreAiHidden: () => this.restoreActiveTabAiHidden(), onOpenAdBlockRules: () => this.openAdBlockRulesSheet(),
          onOpenBlockedPopups: () => this.openBlockedPopupsSheet(),
          onOpenSitePermissions: () => this.openSiteSettings(this.activeIsIncognito ? '' : this.activeUrl, ''),
          onCycleSitePermission: (t: SitePermissionType) => this.cycleActiveSitePermission(t),
          onResetSitePermissions: () => this.resetSitePermissionsWithUndo(this.activeUrl, this.activeIsIncognito, tr('已重置此站点的全部权限', 'Reset all permissions for this site')),
          onToggleReaderMode: () => { this.showSiteInfo = false; this.toggleReader(); }, onToggleDesktopMode: () => { this.showSiteInfo = false; this.toggleDesktop(); },
          onToggleMute: () => this.toggleTabMute(), onChangeTextZoom: (z: number) => this.patchSettings((d: BrowserSettings) => { d.textZoom = z; }),
          onClearSiteData: () => { const a = this.activeTab(); if (a !== null) { KernelOptimizer.clearBrowsingCache([a], false); this.toast(tr('已清除当前页面缓存', 'Cleared site cache')); } },
          onCopyUrl: () => this.copyText(this.activeUrl), onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('siteInfo', h)
        })
      }

      // 7. Molly Overflow Menu
      if (this.showOverflowMenu) {
        OverflowMenu({
          palette: this.palette, toolbarPosition: this.viewport.effectiveToolbarPosition,
          topMargin: this.viewport.menuTopMargin, bottomMargin: this.viewport.menuBottomMargin,
          startPad: this.viewport.menuStartPad, endPad: this.viewport.menuEndPad,
          isNewTab: this.activeIsNewTab,
          isBookmarked: !this.activeIsNewTab && this.bookmarks.some((b: BookmarkItem) =>
            BookmarkPortabilityService.normalizeDedupKey(b.url) === BookmarkPortabilityService.normalizeDedupKey(this.activeUrl)
          ),
          isDesktopMode: this.activeIsDesktopMode, isReaderMode: this.activeIsReaderMode,
          activeDownloadCount: this.activeDownloadCount, offlineCount: this.offlinePages.length,
          mediaSnifferEnabled: ENABLE_MEDIA_SNIFFER ? this.settings.mediaSnifferEnabled : false,
          sniffedMediaCount: ENABLE_MEDIA_SNIFFER ? (this.settings.mediaSnifferEnabled ? this.activeSniffedMediaCount : 0) : 0,
          anchorLeft: this.settings.smartAdaptiveLayout && this.effectiveHand() === 'left', layout: this.layout,
          onDismiss: () => { this.showOverflowMenu = false; }, onNewTab: () => this.createTab('', false, true), onNewIncognitoTab: () => this.createTab('', true, true),
          onToggleBookmark: () => this.toggleBookmark(),
          onToggleDesktopMode: () => this.toggleDesktop(), onToggleReaderMode: () => this.toggleReader(),
          onAddToSpeedDial: () => { if (!this.activeIsNewTab && this.activeUrl.length > 0) { this.shortcuts = ShortcutService.addShortcut(this.shortcuts, UrlHelper.displayTitle(this.activeTitle, this.activeUrl), this.activeUrl); this.toast(tr('已添加到主页快捷方式', 'Added to homepage shortcuts')); } },
          onReload: () => this.reloadOrStop(), onOpenBookmarks: () => this.openPanel(ActivePanelType.BOOKMARKS), onOpenHistory: () => this.openPanel(ActivePanelType.HISTORY),
          onOpenDownloads: () => this.openDownloads(), onOpenOfflinePages: () => this.openPanel(ActivePanelType.OFFLINE), onSaveOfflinePage: () => this.saveCurrentPageOffline(),
          onOpenFindInPage: () => this.openFindInPage(), onCopyUrl: () => this.copyText(this.activeUrl),
          onSharePage: () => this.sharePage(this.activeTitle, this.activeUrl),
          onOpenMediaSniff: () => this.openMediaSniffSheet(), onOpenSettings: () => this.openPanel(ActivePanelType.SETTINGS)
        })
      }

      // 8. Omnibox Editor
      if (this.showOmnibox) {
        OmniboxOverlay({
          palette: this.palette, toolbarPosition: this.viewport.effectiveToolbarPosition, layout: this.layout,
          initialUrl: this.activeIsNewTab ? '' : this.activeUrl, currentTitle: this.activeIsNewTab ? '' : this.activeTitle,
          isIncognito: this.activeIsIncognito, searchEngine: this.settings.searchEngine,
          customSearchEngineName: this.settings.customSearchEngineName, customSearchEngineTemplate: this.settings.customSearchEngineTemplate,
          omniboxRecent: this.omniboxRecent, history: this.history,
          onSubmit: (raw: string, queryHint?: string) => this.navigateFromOmnibox(raw, queryHint),
          onCopyUrl: (u: string) => this.copyText(u),
          onShareUrl: (title: string, u: string) => this.sharePage(title, u),
          onDeleteRecent: (id: string) => this.deleteOmniboxRecent(id),
          onClearRecent: () => this.clearOmniboxRecent(),
          onDismiss: () => this.dismissOmnibox(),
          onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('omnibox', h)
        })
      }

      // 9. Tab Switcher Grid
      if (this.showTabSwitcher) {
        TabSwitcherOverlay({
          palette: this.palette, tabs: this.tabs, recentlyClosedTabs: this.recentlyClosedTabs,
          activeTabId: this.activeTabId, showingIncognito: this.tabSwitcherIncognito,
          effectiveHand: this.effectiveHand(), smartAdaptiveLayout: this.settings.smartAdaptiveLayout, layout: this.layout, uiRevision: this.uiRevision,
          onSelectTab: (id: string) => this.activateTab(id), onCloseTab: (id: string) => this.closeTab(id),
          onToggleLockTab: (id: string) => this.toggleTabLock(id),
          onLockedCloseAttempt: () => { this.toast(tr('已锁定，点锁图标解锁后可关闭', 'Tab is locked. Tap the lock icon to unlock.')); },
          onNewTab: (inc: boolean) => this.createTab('', inc, true),
          onCloseAllInGroup: (inc: boolean) => this.closeGroup(inc), onSwitchGroup: (inc: boolean) => { this.tabSwitcherIncognito = inc; },
          onRestoreClosedTab: (item: RecentlyClosedTab) => this.restoreRecentlyClosed(item),
          onClearRecentlyClosed: () => { this.recentlyClosedTabs = []; this.toast(tr('已清空最近关闭记录', 'Cleared recently closed tabs')); },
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
              done(); if (!ok) { this.toast(tr('文件不存在或系统暂无可打开此类型的应用', 'File not found or no app available to open it')); }
            }).catch(() => { done(); });
          },
          onShareFile: (rec: DownloadRecord) => { if (!ShareService.shareLocalFile(this.hostContext(), rec.savePath, rec.fileName)) { this.toast(tr('文件不存在，无法分享', 'File not found')); } },
          onCopyUrl: (u: string) => this.copyText(u), onPause: (g: string) => { this.downloadManager.pause(g); }, onResume: (g: string) => this.resumeOrRetryDownload(g),
          onCancel: (g: string) => { this.downloadManager.cancel(g); this.toast(tr('已取消下载', 'Download canceled')); },
          onDelete: (g: string, delFile: boolean) => { this.downloadManager.removeRecord(g, delFile); this.toast(delFile ? tr('已删除记录与本地文件', 'Deleted record & local file') : tr('已移除下载记录', 'Removed download record')); },
          onClearCompleted: () => { this.downloadManager.clearCompleted(); this.toast(tr('已清除已完成的下载记录', 'Cleared completed downloads')); },
          onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('downloads', h)
        })
      }

      // 11. Bookmarks / History / Offline / Settings Sheets
      if (this.activePanel !== ActivePanelType.NONE) {
        PanelsOverlay({
          palette: this.palette, panelType: this.activePanel,
          bookmarks: this.bookmarks, history: this.history, offlinePages: this.offlinePages, settings: this.settings,
          layout: this.layout, bookmarkPortingMode: this.bookmarkPortingMode,
          adBlockRuleCount: this.adBlockSummary.totalRuleCount,
          sitePermissionOverrideCount: this.totalSitePermissionOverrides,
          webDavConfig: this.webDavConfig,
          webDavSyncing: this.webDavSyncing,
          onDismiss: () => { this.activePanel = ActivePanelType.NONE; }, onOpenUrl: (u: string) => this.navigate(u),
          onOpenUrlInNewTab: (u: string) => this.createTab(u, false, true), onCopyUrl: (u: string) => this.copyText(u),
          onEditBookmark: (id: string, title: string, url: string) => {
            const resolved = UrlHelper.resolveInput(url, this.settings.searchEngine, this.settings.customSearchEngineName, this.settings.customSearchEngineTemplate);
            const nextUrl = resolved.length > 0 ? resolved : url;
            const prevItem = this.bookmarks.find((b: BookmarkItem) => b.id === id);
            const prevKey = prevItem !== undefined ? BookmarkPortabilityService.normalizeDedupKey(prevItem.url) : '';
            const nextKey = BookmarkPortabilityService.normalizeDedupKey(nextUrl);
            const oldUrlChanged = prevItem !== undefined && prevKey !== nextKey ? prevItem.url : '';
            const effUpdatedAt = WebDavSyncService.resolveEffectiveUpdatedAt(this.bookmarkTombstones, nextUrl, Date.now());
            this.bookmarks = this.bookmarks.map((b: BookmarkItem): BookmarkItem => b.id === id ? { id: b.id, title, url: nextUrl, createdAt: b.createdAt, updatedAt: effUpdatedAt, folder: b.folder } : b);
            StorageService.saveBookmarks(this.bookmarks);
            this.markBookmarksMutated(oldUrlChanged);
            this.toast(tr('书签已更新', 'Bookmark updated'));
          },
          onDeleteBookmark: (id: string) => this.deleteBookmarkWithUndo(id),
          onImportBookmarks: () => this.importBookmarks(),
          onExportBookmarks: () => this.exportBookmarks(),
          onDeleteHistoryItem: (id: string) => this.deleteItemWithUndo<HistoryItem>(this.history, id, tr('历史', 'history item'), (n: HistoryItem[]) => { this.history = n; StorageService.saveHistory(n); }, () => this.history),
          onClearHistory: (range: HistoryClearRange) => this.clearHistoryByRange(range),
          onOpenOfflinePage: (item: OfflinePageItem) => { this.createTab(`file://${item.filePath}`, false, true); },
          onDeleteOfflinePage: (id: string) => {
            const target = this.offlinePages.find((o: OfflinePageItem) => o.id === id); if (target) { OfflineArchiveService.deleteArchiveFile(target.filePath); }
            this.offlinePages = this.offlinePages.filter((o: OfflinePageItem) => o.id !== id); StorageService.saveOfflinePages(this.offlinePages); this.toast(tr('已删除离线网页', 'Deleted offline page'));
          },
          onClearCacheAndCookies: () => { KernelOptimizer.clearBrowsingCache(this.tabs, true); this.toast(tr('已清除浏览缓存与 Cookie', 'Cleared browsing cache & cookies')); },
          onCopyUserAgent: (ua: string) => this.copyText(ua),
          onOpenAdBlockRules: () => this.openAdBlockRulesSheet(),
          onOpenSiteSettings: () => this.openSiteSettings('', ''),
          onOpenWebDavSync: () => this.openWebDavSyncSheet(),
          onTriggerWebDavSync: () => this.runWebDavSync('merge', false),
          onOpenPrivacyPolicy: () => { this.showPrivacySheet = true; }, onUpdateSettings: (next: BrowserSettings) => this.updateSettings(next),
          onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('panels', h)
        })
      }

      // 11.5 AdBlock Rules & Advanced Protection Management
      if (this.showAdBlockRulesSheet) {
        AdBlockRulesSheet({
          palette: this.palette, settings: this.settings, layout: this.layout, isIncognito: this.activeIsIncognito,
          summary: this.adBlockSummary, customRules: this.adBlockCustomRules, subscriptions: this.adBlockSubscriptions,
          whitelistHosts: this.adBlockWhitelist, updatingSubIds: this.updatingSubIds,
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

      // 11.6 Site Settings & Permissions Center
      if (this.showSiteSettingsOverlay) {
        SiteSettingsOverlay({
          palette: this.palette, layout: this.layout, reducedMotion: this.reducedMotion,
          initialOrigin: this.siteSettingsInitialOrigin, initialPermissionType: this.siteSettingsInitialPerm,
          revision: this.sitePermissionRevision,
          onDismiss: () => { this.showSiteSettingsOverlay = false; },
          onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('siteSettings', h),
          onGlobalDefaultChanged: (t: SitePermissionType, d: SitePermissionDecision) => this.handleGlobalPermissionDefaultChanged(t, d),
          onSiteOverrideChanged: (origin: string, t: SitePermissionType, d: SitePermissionDecision | null) =>
            this.handleSitePermissionOverrideChanged(origin, t, d, false),
          onResetOrigin: (origin: string) => this.resetSitePermissionsWithUndo(origin, false),
          onResetAll: () => {
            SitePermissionManager.resetAllPersistentOverrides();
            this.syncSitePermissionUiState();
            this.toast(tr('已重置所有网站权限为默认设置', 'Reset all site permissions to defaults'));
          }
        })
      }

      // 11.7 Blocked Popups Sheet
      if (this.showBlockedPopupsSheet) {
        BlockedPopupsSheet({
          palette: this.palette, layout: this.layout, sourceUrl: this.activeUrl, isIncognito: this.activeIsIncognito,
          sitePopupDecision: this.activeSitePopupDecision, records: this.activeBlockedPopups,
          onDismiss: () => { this.showBlockedPopupsSheet = false; },
          onOpenPopupOnce: (rec: BlockedPopupRecord) => this.openBlockedPopupOnce(rec),
          onSetSitePopupPolicy: (decision: SitePermissionDecision | null) => {
            const origin = SitePermissionManager.normalizeOrigin(this.activeUrl);
            if (origin.length > 0) { this.handleSitePermissionOverrideChanged(origin, 'popups', decision, this.activeIsIncognito); }
          },
          onOpenSiteSettings: () => this.openSiteSettings('', 'popups')
        })
      }

      // 11.8 WebDAV Bookmark Sync Sheet
      if (this.showWebDavSyncSheet) {
        WebDavSyncSheet({
          palette: this.palette,
          layout: this.layout,
          config: this.webDavConfig,
          isSyncing: this.webDavSyncing,
          bookmarkCount: this.bookmarks.length,
          reducedMotion: this.reducedMotion,
          onSaveAndSync: (nextCfg: WebDavSyncConfig, newPwd: string, mode: WebDavSyncMode) =>
            this.runWebDavSync(mode, false, nextCfg, newPwd),
          onToggleAutoSync: (enabled: boolean) => this.toggleWebDavAutoSync(enabled),
          onDisconnect: () => this.disconnectWebDav(),
          onDismiss: () => this.dismissWebDavSyncSheet(),
          onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('webDavSync', h)
        })
      }

      // 12.5 Add Homepage Shortcut Sheet (Bookmark Picker + Manual)
      if (this.showAddShortcutSheet) {
        AddShortcutSheet({
          palette: this.palette, layout: this.layout,
          bookmarks: this.bookmarks, shortcuts: this.shortcuts,
          onAddShortcut: (t: string, u: string) => {
            this.shortcuts = ShortcutService.addShortcut(this.shortcuts, t, u);
            this.toast(tr(`已添加「${t}」到主页快捷方式`, `Added "${t}" to shortcuts`));
          },
          onRemoveShortcutByUrl: (u: string) => {
            const key = ShortcutService.canonicalKey(u);
            const target = this.shortcuts.find((s: QuickShortcut) => ShortcutService.canonicalKey(s.url) === key);
            if (target) {
              this.shortcuts = ShortcutService.removeShortcut(this.shortcuts, target.id);
              this.toast(tr(`已从主页移除「${target.title}」`, `Removed "${target.title}" from shortcuts`));
            }
          },
          onDismiss: () => { this.showAddShortcutSheet = false; }
        })
      }

      // 12.6 Media Sniff Sheet
      if (ENABLE_MEDIA_SNIFFER) {
        if (this.showMediaSniffSheet && this.settings.mediaSnifferEnabled) {
          MediaSniffSheet({
            palette: this.palette, layout: this.layout, items: this.activeSniffedItems,
            currentPageHost: UrlHelper.formatDisplayHost(this.activeUrl), reducedMotion: this.reducedMotion,
            onPlay: (item: SniffedMediaItem) => this.playSniffedMediaInPage(item),
            onDownload: (item: SniffedMediaItem) => this.downloadSniffedMedia(item),
            onCopyUrl: (u: string) => this.copyText(u), onRescan: () => this.rescanActiveTabMedia(),
            onDismiss: () => { this.showMediaSniffSheet = false; }
          })
        }
      }

      // 12.7 Lightweight Native Media Player (Immersive Overlay <-> Draggable Floating Mini-Window)
      if (ENABLE_MEDIA_SNIFFER) {
        if (this.activePlayingMedia !== null) {
          LightweightMediaPlayer({
            palette: this.palette, headerCandidates: this.activePlayingHeaderCandidates,
            mediaItem: this.activePlayingMedia, layout: this.layout, reducedMotion: this.reducedMotion,
            anchorRect: this.mediaPlayerAnchor,
            onClose: () => this.closeMediaPlayer(), onCopyUrl: (u: string) => this.copyText(u),
            onDownload: (item: SniffedMediaItem) => this.downloadSniffedMedia(item),
            onRefreshSource: () => this.refreshMediaSourcePage(),
            onFullscreenChange: (fs: boolean, preferLandscape: boolean) => {
              this.isMediaPlayerFullscreen = fs; this.setFullScreenWindowMode(fs, preferLandscape);
              if (this.mediaPlayerAnchor !== null) { this.scheduleMediaAnchorSync(); }
            },
            onMiniModeChange: (mini: boolean) => { this.isMediaPlayerMini = mini; this.refreshPalette(); },
            onRegisterBack: (h: (() => boolean) | undefined) => this.registerBack('mediaPlayer', h)
          })
        }
      }

      // 13. Unified Undo Snackbar
      if (this.undoBannerText.length > 0) {
        this.buildUndoSnackbar(this.resolveUndoSnackbarLayout())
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
        ForEach([this.jsDialogSeq], (_seq: number) => {
          WebJsDialogOverlay({
            palette: this.palette, data: this.jsDialogData, layout: this.layout,
            onConfirm: (v: string, suppress: boolean) => this.resolveJsDialog(true, v, suppress),
            onCancel: (suppress: boolean) => this.resolveJsDialog(false, '', suppress)
          })
        }, (seq: number) => `js_${seq}`)
      }
      if (this.showTabHistorySheet) {
        TabHistorySheet({
          palette: this.palette, title: this.tabHistoryTitle, entries: this.tabHistoryEntries, isIncognito: this.activeIsIncognito, layout: this.layout,
          onSelectStep: (step: number) => this.withCtrl((c: webview.WebviewController) => { const a = this.activeTab(); if (a !== null) { a.lastBrowserNavAt = Date.now(); } c.backOrForward(step); this.isToolbarVisible = true; this.isToolbarCollapsed = false; this.isToolbarManuallyCollapsed = false; }), onDismiss: () => { this.showTabHistorySheet = false; }
        })
      }
      if (this.showTabQuickActions) {
        TabQuickActionSheet({
          palette: this.palette, layout: this.layout, isCurrentTabLocked: this.activeIsLocked,
          onNewTab: () => this.createTab('', false, true), onNewIncognitoTab: () => this.createTab('', true, true),
          onToggleLockCurrentTab: () => { if (this.activeTabId.length > 0) { this.toggleTabLock(this.activeTabId); } },
          onCloseCurrentTab: () => { if (this.activeTabId.length > 0) { this.closeTab(this.activeTabId); } }, onDismiss: () => { this.showTabQuickActions = false; }
        })
      }
      if (this.showPermissionDialog) {
        ForEach([this.permissionDialogSeq], (_seq: number) => {
          WebPermissionOverlay({
            palette: this.palette, data: this.permissionDialogData, layout: this.layout,
            onAllowAlways: () => this.resolveActivePermission('allow_always'),
            onAllowOnce: () => this.resolveActivePermission('allow_once'),
            onDeny: () => this.resolveActivePermission('deny')
          })
        }, (seq: number) => `perm_${seq}`)
      }
      if (!this.privacyAccepted || this.showPrivacySheet) {
        PrivacyDialog({
          palette: this.palette,
          isFirstLaunch: !this.privacyAccepted,
          onAgree: () => this.acceptPrivacyPolicy(),
          onDisagree: () => this.exitOnDisagree(),
          onWithdrawConsent: (clearLocalData: boolean) => this.withdrawPrivacyConsent(clearLocalData),
          onOpenOnlinePolicy: () => this.openOnlinePrivacyPolicy(),
          onDismiss: () => { this.showPrivacySheet = false; }
        })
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
      if (e?.type === TouchType.Down) {
        if (e.touches.length > 1) {
          this.webPtrTouchDecision = 'deny';
          this.cancelPullGesture();
        } else {
          this.webPtrTouchDecision = 'pending';
        }
        if (this.shouldRunGrip() && e.touches.length > 0 && this.touchAreaW > 0 && this.touchAreaH > 0) {
          this.gripService.recordTouchPoint(e.touches[0].x / this.touchAreaW, e.touches[0].y / this.touchAreaH);
        }
      }
    })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
