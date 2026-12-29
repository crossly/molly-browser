import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import {
  AdBlockSubscription, BookmarkItem, BrowserSettings, cloneSettings, cloneWebDavConfig, createDefaultSettings,
  createDefaultWebDavConfig, FabPositionMode, HistoryItem, isValidCustomSearchTemplate, OfflinePageItem,
  OmniboxRecentEntry, PersistedSession, RenderModeSetting, SEARCH_ENGINES, SearchEngineId, SearchEngineOption,
  SIDE_DOCK_RATIO_MAX, SIDE_DOCK_RATIO_MIN, ThemeMode, ToolbarPosition, WebDavPresetId, WebDavSyncConfig,
  WebDavTombstone
} from '../model/BrowserTypes';
import { ENABLE_MEDIA_SNIFFER } from 'BuildProfile';
import { UserAgentManager, UserAgentPreset } from '../engine/UserAgentManager';
import { I18n } from '../theme/I18n';

export class PrefStore {
  private readonly storeName: string;
  private readonly debounceMs: number;
  private pref: preferences.Preferences | null = null;
  private flushTimer: number = -1;
  private dirty: boolean = false;
  private lazyProducers: Map<string, () => string> = new Map<string, () => string>();

  constructor(storeName: string, debounceMs: number = 350) { this.storeName = storeName; this.debounceMs = debounceMs; }
  public isReady(): boolean { return this.pref !== null; }
  public initSync(context: common.Context): void {
    if (this.pref !== null) { return; }
    try { this.pref = preferences.getPreferencesSync(context, { name: this.storeName }); } catch (_e) { this.pref = null; }
  }
  public readString(key: string): string {
    if (this.pref === null) { return ''; }
    try { return this.pref.getSync(key, '') as string; } catch (_e) { return ''; }
  }
  public readBool(key: string, fallback: boolean): boolean {
    if (this.pref === null) { return fallback; }
    try { return this.pref.getSync(key, fallback) as boolean; } catch (_e) { return fallback; }
  }
  public readJson<T>(key: string): T | null {
    const raw = this.readString(key);
    if (raw.length === 0) { return null; }
    try { return JSON.parse(raw) as T; } catch (_e) { return null; }
  }
  public writeImmediate(key: string, value: string | boolean): void {
    if (this.pref === null) { return; }
    this.lazyProducers.delete(key);
    try { this.pref.putSync(key, value); this.dirty = true; this.flushNow(); } catch (_e) {}
  }
  public writeLazyJson(key: string, producer: () => string): void {
    if (this.pref === null) { return; }
    this.lazyProducers.set(key, producer);
    this.dirty = true;
    this.scheduleFlush();
  }
  private scheduleFlush(): void {
    if (this.flushTimer !== -1) { clearTimeout(this.flushTimer); }
    this.flushTimer = setTimeout(() => { this.flushTimer = -1; this.flushNow(); }, this.debounceMs);
  }
  public flushNow(): void {
    if (this.flushTimer !== -1) { clearTimeout(this.flushTimer); this.flushTimer = -1; }
    if (this.pref === null) { return; }
    if (this.lazyProducers.size > 0) {
      this.lazyProducers.forEach((producer: () => string, key: string) => { try { this.pref?.putSync(key, producer()); } catch (_e) {} });
      this.lazyProducers.clear();
      this.dirty = true;
    }
    if (!this.dirty) { return; }
    this.dirty = false;
    try { this.pref.flush().catch(() => {}); } catch (_e) {}
  }
}

const K_SET = 'settings_v1'; const K_BM = 'bookmarks_v1'; const K_HIS = 'history_v1'; const K_WL = 'adblock_whitelist_v1';
const K_PRIVACY = 'privacy_accepted_v1'; const K_SESSION = 'session_tabs_v1'; const K_OFFLINE = 'offline_pages_v1';
const K_DL_DIR = 'system_download_dir_v1'; const K_DL_RECS = 'download_records_v1';
const K_AB_CUSTOM = 'adblock_custom_rules_v1'; const K_AB_SUBS = 'adblock_subscriptions_v1';
const K_AB_HASH = 'adblock_native_hash_v1'; const K_SITE_PERMS = 'site_permissions_v1';
const K_OMNIBOX_RECENT = 'omnibox_recent_v1';
const K_WEBDAV_CFG = 'webdav_sync_config_v1';
const K_BM_TOMBSTONES = 'bookmark_tombstones_v1';

export class StorageService {
  private static readonly store: PrefStore = new PrefStore('molly_browser_store', 350);
  private static cachedSettings: BrowserSettings | null = null;
  private static cachedPrivacy: boolean | null = null;
  private static cachedWhitelist: string[] | null = null;

  public static getStore(): PrefStore { return StorageService.store; }
  public static initSync(context: common.Context): void { StorageService.store.initSync(context); }
  public static flushNow(): void { StorageService.store.flushNow(); }
  public static isPrivacyAccepted(): boolean {
    if (StorageService.cachedPrivacy !== null) { return StorageService.cachedPrivacy; }
    if (!StorageService.store.isReady()) { return false; }
    StorageService.cachedPrivacy = StorageService.store.readBool(K_PRIVACY, false);
    return StorageService.cachedPrivacy;
  }
  public static setPrivacyAccepted(accepted: boolean): void {
    StorageService.cachedPrivacy = accepted; StorageService.store.writeImmediate(K_PRIVACY, accepted);
  }
  private static pickBool(v: boolean, fb: boolean): boolean { return typeof v === 'boolean' ? v : fb; }

  public static loadSettings(): BrowserSettings {
    if (StorageService.cachedSettings !== null) { return cloneSettings(StorageService.cachedSettings); }
    const d = createDefaultSettings();
    if (!StorageService.store.isReady()) { return d; }
    const p = StorageService.store.readJson<BrowserSettings>(K_SET);
    const loaded: BrowserSettings = p === null ? d : {
      toolbarPosition: (p.toolbarPosition === ToolbarPosition.TOP || p.toolbarPosition === ToolbarPosition.BOTTOM_FIXED)
        ? p.toolbarPosition : ToolbarPosition.BOTTOM,
      sideFloatingToolbar: StorageService.pickBool(p.sideFloatingToolbar, p.toolbarPosition === ToolbarPosition.SIDE_FLOATING ? true : d.sideFloatingToolbar),
      sideDockRatioY: typeof p.sideDockRatioY === 'number' && !isNaN(p.sideDockRatioY)
        ? Math.max(SIDE_DOCK_RATIO_MIN, Math.min(SIDE_DOCK_RATIO_MAX, p.sideDockRatioY))
        : d.sideDockRatioY,
      autoHideToolbar: StorageService.pickBool(p.autoHideToolbar, d.autoHideToolbar),
      pullToRefreshEnabled: StorageService.pickBool(p.pullToRefreshEnabled, d.pullToRefreshEnabled),
      themeMode: p.themeMode === ThemeMode.LIGHT || p.themeMode === ThemeMode.DARK ? p.themeMode : ThemeMode.SYSTEM,
      searchEngine: (SEARCH_ENGINES.some((e: SearchEngineOption) => e.id === p.searchEngine) ||
        (p.searchEngine === SearchEngineId.CUSTOM && isValidCustomSearchTemplate(typeof p.customSearchEngineTemplate === 'string' ? p.customSearchEngineTemplate : '')))
        ? p.searchEngine : d.searchEngine,
      customSearchEngineName: typeof p.customSearchEngineName === 'string' ? p.customSearchEngineName : '',
      customSearchEngineTemplate: typeof p.customSearchEngineTemplate === 'string' ? p.customSearchEngineTemplate : '',
      renderMode: p.renderMode === RenderModeSetting.ISOLATED_MULTI ? RenderModeSetting.ISOLATED_MULTI : RenderModeSetting.BALANCED_SINGLE,
      memorySaverEnabled: StorageService.pickBool(p.memorySaverEnabled, d.memorySaverEnabled),
      maxLiveTabs: typeof p.maxLiveTabs === 'number' ? Math.max(2, Math.min(8, p.maxLiveTabs)) : d.maxLiveTabs,
      desktopModeDefault: StorageService.pickBool(p.desktopModeDefault, d.desktopModeDefault),
      adBlockEnabled: StorageService.pickBool(p.adBlockEnabled, d.adBlockEnabled),
      adBlockBlockPopups: StorageService.pickBool(p.adBlockBlockPopups, d.adBlockBlockPopups),
      adBlockAiEnabled: StorageService.pickBool(p.adBlockAiEnabled, d.adBlockAiEnabled),
      adBlockAiMode: (p.adBlockAiMode === 'balanced' || p.adBlockAiMode === 'aggressive') ? p.adBlockAiMode : 'safe',
      blockAppSchemes: StorageService.pickBool(p.blockAppSchemes, d.blockAppSchemes),
      userAgentPreset: UserAgentManager.PRESETS.some((u: UserAgentPreset) => u.id === p.userAgentPreset) ? p.userAgentPreset : d.userAgentPreset,
      customUserAgent: typeof p.customUserAgent === 'string' ? UserAgentManager.sanitizeUserAgent(p.customUserAgent) : '',
      fabPositionMode: p.fabPositionMode === FabPositionMode.LEFT || p.fabPositionMode === FabPositionMode.RIGHT ? p.fabPositionMode : FabPositionMode.AUTO_GRIP,
      smartAdaptiveLayout: StorageService.pickBool(p.smartAdaptiveLayout, d.smartAdaptiveLayout),
      textZoom: typeof p.textZoom === 'number' ? Math.max(75, Math.min(150, Math.round(p.textZoom))) : d.textZoom,
      forceWebDark: StorageService.pickBool(p.forceWebDark, d.forceWebDark),
      noImageMode: StorageService.pickBool(p.noImageMode, d.noImageMode),
      mediaSnifferEnabled: ENABLE_MEDIA_SNIFFER ? StorageService.pickBool(p.mediaSnifferEnabled, d.mediaSnifferEnabled) : false
    };
    StorageService.cachedSettings = cloneSettings(loaded);
    return loaded;
  }

  public static saveSettings(s: BrowserSettings): void {
    const snap = cloneSettings(s);
    if (!ENABLE_MEDIA_SNIFFER) { snap.mediaSnifferEnabled = false; }
    StorageService.cachedSettings = snap;
    StorageService.store.writeLazyJson(K_SET, () => JSON.stringify(snap));
  }
  public static loadBookmarks(): BookmarkItem[] {
    const list = StorageService.store.readJson<BookmarkItem[]>(K_BM);
    if (Array.isArray(list)) { return list; }
    const now = Date.now();
    if (!I18n.isMainlandChina()) {
      return [
        { id: 'bm_1', title: 'HarmonyOS Developers', url: 'https://developer.huawei.com', createdAt: now - 3000 },
        { id: 'bm_2', title: 'MDN Web Docs', url: 'https://developer.mozilla.org', createdAt: now - 2000 },
        { id: 'bm_3', title: 'Google Search', url: 'https://www.google.com', createdAt: now - 1000 }
      ];
    }
    return [
      { id: 'bm_1', title: 'HarmonyOS 开发者官网', url: 'https://developer.huawei.com', createdAt: now - 3000 },
      { id: 'bm_2', title: 'MDN Web Docs', url: 'https://developer.mozilla.org', createdAt: now - 2000 },
      { id: 'bm_3', title: '百度搜索', url: 'https://www.baidu.com', createdAt: now - 1000 }
    ];
  }
  public static saveBookmarks(items: BookmarkItem[]): void { const snap = items.slice(); StorageService.store.writeLazyJson(K_BM, () => JSON.stringify(snap)); }
  public static loadHistory(): HistoryItem[] { const list = StorageService.store.readJson<HistoryItem[]>(K_HIS); return Array.isArray(list) ? list : []; }
  public static saveHistory(items: HistoryItem[]): void {
    const snap = items.length > 300 ? items.slice(0, 300) : items.slice();
    StorageService.store.writeLazyJson(K_HIS, () => JSON.stringify(snap));
  }
  public static loadAdBlockWhitelist(): string[] {
    if (StorageService.cachedWhitelist !== null) { return StorageService.cachedWhitelist.slice(); }
    if (!StorageService.store.isReady()) { return []; }
    const list = StorageService.store.readJson<string[]>(K_WL);
    const out = Array.isArray(list) ? list : [];
    StorageService.cachedWhitelist = out.slice();
    return out;
  }
  public static saveAdBlockWhitelist(hosts: string[]): void {
    const snap = hosts.slice(); StorageService.cachedWhitelist = snap;
    StorageService.store.writeLazyJson(K_WL, () => JSON.stringify(snap));
  }
  public static loadSession(): PersistedSession | null {
    const s = StorageService.store.readJson<PersistedSession>(K_SESSION);
    if (s === null || !Array.isArray(s.tabs) || s.tabs.length === 0) { return null; }
    return { activeIndex: typeof s.activeIndex === 'number' ? Math.max(0, Math.min(s.tabs.length - 1, s.activeIndex)) : 0, tabs: s.tabs.slice(0, 24) };
  }
  public static saveSession(session: PersistedSession): void { StorageService.store.writeLazyJson(K_SESSION, () => JSON.stringify(session)); }
  public static loadOfflinePages(): OfflinePageItem[] { const list = StorageService.store.readJson<OfflinePageItem[]>(K_OFFLINE); return Array.isArray(list) ? list : []; }
  public static saveOfflinePages(items: OfflinePageItem[]): void { const snap = items.slice(0, 60); StorageService.store.writeLazyJson(K_OFFLINE, () => JSON.stringify(snap)); }
  public static loadSystemDownloadDir(): string { return StorageService.store.readString(K_DL_DIR); }
  public static saveSystemDownloadDir(dir: string): void { StorageService.store.writeImmediate(K_DL_DIR, dir); }
  public static loadDownloadRecordsRaw(): string { return StorageService.store.readString(K_DL_RECS); }
  public static saveDownloadRecordsLazy(producer: () => string): void { StorageService.store.writeLazyJson(K_DL_RECS, producer); }
  public static loadAdBlockCustomRules(): string[] {
    const list = StorageService.store.readJson<string[]>(K_AB_CUSTOM);
    return Array.isArray(list) ? list : [];
  }
  public static saveAdBlockCustomRules(rules: string[]): void {
    const snap = rules.slice(0, 500);
    StorageService.store.writeLazyJson(K_AB_CUSTOM, () => JSON.stringify(snap));
  }
  public static loadAdBlockSubscriptions(): AdBlockSubscription[] {
    const list = StorageService.store.readJson<AdBlockSubscription[]>(K_AB_SUBS);
    return Array.isArray(list) ? list : [];
  }
  public static saveAdBlockSubscriptions(subs: AdBlockSubscription[]): void {
    const snap = subs.slice(0, 20);
    StorageService.store.writeLazyJson(K_AB_SUBS, () => JSON.stringify(snap));
  }
  public static loadAdBlockNativeHash(): string { return StorageService.store.readString(K_AB_HASH); }
  public static saveAdBlockNativeHash(hash: string): void { StorageService.store.writeImmediate(K_AB_HASH, hash); }
  public static loadSitePermissionsRaw(): string { return StorageService.store.readString(K_SITE_PERMS); }
  public static saveSitePermissionsLazy(producer: () => string): void { StorageService.store.writeLazyJson(K_SITE_PERMS, producer); }
  public static loadOmniboxRecent(): OmniboxRecentEntry[] {
    const list = StorageService.store.readJson<OmniboxRecentEntry[]>(K_OMNIBOX_RECENT);
    return Array.isArray(list) ? list : [];
  }
  public static saveOmniboxRecent(items: OmniboxRecentEntry[]): void {
    const snap = items.length > 30 ? items.slice(0, 30) : items.slice();
    StorageService.store.writeLazyJson(K_OMNIBOX_RECENT, () => JSON.stringify(snap));
  }
  public static loadWebDavConfig(): WebDavSyncConfig {
    const d = createDefaultWebDavConfig();
    if (!StorageService.store.isReady()) { return d; }
    const p = StorageService.store.readJson<WebDavSyncConfig>(K_WEBDAV_CFG);
    if (p === null) { return d; }
    const validPreset: WebDavPresetId =
      (p.preset === 'jianguoyun' || p.preset === 'nextcloud' || p.preset === 'alist' || p.preset === 'custom')
        ? p.preset : d.preset;
    return {
      enabled: StorageService.pickBool(p.enabled, d.enabled),
      preset: validPreset,
      serverUrl: typeof p.serverUrl === 'string' && p.serverUrl.trim().length > 0 ? p.serverUrl.trim() : d.serverUrl,
      remotePath: typeof p.remotePath === 'string' && p.remotePath.trim().length > 0 ? p.remotePath.trim() : d.remotePath,
      username: typeof p.username === 'string' ? p.username.trim() : '',
      autoSync: StorageService.pickBool(p.autoSync, d.autoSync),
      deviceId: typeof p.deviceId === 'string' ? p.deviceId : '',
      lastSyncAt: typeof p.lastSyncAt === 'number' && Number.isFinite(p.lastSyncAt) && p.lastSyncAt > 0 ? p.lastSyncAt : 0,
      lastEtag: typeof p.lastEtag === 'string' ? p.lastEtag : '',
      lastError: typeof p.lastError === 'string' ? p.lastError : '',
      lastSummary: typeof p.lastSummary === 'string' ? p.lastSummary : '',
      localDirty: StorageService.pickBool(p.localDirty, d.localDirty),
      lastSyncedFingerprint: typeof p.lastSyncedFingerprint === 'string' ? p.lastSyncedFingerprint : ''
    };
  }
  public static saveWebDavConfig(cfg: WebDavSyncConfig): void {
    const snap = cloneWebDavConfig(cfg);
    StorageService.store.writeLazyJson(K_WEBDAV_CFG, () => JSON.stringify(snap));
  }
  public static loadBookmarkTombstones(): WebDavTombstone[] {
    const list = StorageService.store.readJson<WebDavTombstone[]>(K_BM_TOMBSTONES);
    if (!Array.isArray(list)) { return []; }
    const out: WebDavTombstone[] = [];
    for (let i = 0; i < list.length && out.length < 1000; i++) {
      const it = list[i];
      if (it && typeof it.key === 'string' && it.key.length > 0 && typeof it.deletedAt === 'number' && Number.isFinite(it.deletedAt)) {
        out.push({ key: it.key, deletedAt: it.deletedAt });
      }
    }
    return out;
  }
  public static saveBookmarkTombstones(items: WebDavTombstone[]): void {
    const snap = items.length > 1000 ? items.slice(items.length - 1000) : items.slice();
    StorageService.store.writeLazyJson(K_BM_TOMBSTONES, () => JSON.stringify(snap));
  }
}
