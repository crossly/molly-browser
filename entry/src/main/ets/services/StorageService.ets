import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import {
  BookmarkItem,
  BrowserSettings,
  createDefaultSettings,
  FabPositionMode,
  HistoryItem,
  OfflinePageItem,
  PersistedSession,
  RenderModeSetting,
  SEARCH_ENGINES,
  SearchEngineOption,
  ThemeMode,
  ToolbarPosition
} from '../model/BrowserTypes';
import { UserAgentManager, UserAgentPreset } from '../engine/UserAgentManager';

const STORE = 'molly_browser_store';
const K_SET = 'settings_v1';
const K_BM = 'bookmarks_v1';
const K_HIS = 'history_v1';
const K_WL = 'adblock_whitelist_v1';
const K_PRIVACY = 'privacy_accepted_v1';
const K_SESSION = 'session_tabs_v1';
const K_OFFLINE = 'offline_pages_v1';
const K_DL_DIR = 'system_download_dir_v1';
const K_DL_RECS = 'download_records_v1';

export class StorageService {
  private static pref: preferences.Preferences | null = null;
  private static flushTimer: number = -1;

  public static initSync(context: common.Context): void {
    if (StorageService.pref !== null) { return; }
    try { StorageService.pref = preferences.getPreferencesSync(context, { name: STORE }); } catch (_e) {}
  }

  public static isPrivacyAccepted(): boolean {
    if (StorageService.pref === null) { return false; }
    try { return StorageService.pref.getSync(K_PRIVACY, false) as boolean; } catch (_e) { return false; }
  }

  public static setPrivacyAccepted(accepted: boolean): void { StorageService.writeImmediate(K_PRIVACY, accepted); }

  private static readString(key: string): string {
    if (StorageService.pref === null) { return ''; }
    try { return StorageService.pref.getSync(key, '') as string; } catch (_e) { return ''; }
  }

  private static writeImmediate(key: string, value: string | boolean): void {
    if (StorageService.pref === null) { return; }
    try {
      StorageService.pref.putSync(key, value);
      StorageService.flushNow();
    } catch (_e) {}
  }

  private static writeDebounced(key: string, value: string): void {
    if (StorageService.pref === null) { return; }
    try {
      StorageService.pref.putSync(key, value);
      if (StorageService.flushTimer !== -1) { clearTimeout(StorageService.flushTimer); }
      StorageService.flushTimer = setTimeout(() => {
        StorageService.flushTimer = -1;
        StorageService.flushNow();
      }, 350);
    } catch (_e) {}
  }

  public static flushNow(): void {
    if (StorageService.flushTimer !== -1) { clearTimeout(StorageService.flushTimer); StorageService.flushTimer = -1; }
    if (StorageService.pref === null) { return; }
    try { StorageService.pref.flush().catch(() => {}); } catch (_e) {}
  }

  private static readJson<T>(key: string): T | null {
    const raw = StorageService.readString(key);
    if (raw.length === 0) { return null; }
    try { return JSON.parse(raw) as T; } catch (_e) { return null; }
  }

  private static pickBool(v: boolean, fallback: boolean): boolean {
    return typeof v === 'boolean' ? v : fallback;
  }

  public static loadSettings(): BrowserSettings {
    const d = createDefaultSettings();
    const p = StorageService.readJson<BrowserSettings>(K_SET);
    if (p === null) { return d; }
    return {
      toolbarPosition: p.toolbarPosition === ToolbarPosition.TOP ? ToolbarPosition.TOP : ToolbarPosition.BOTTOM,
      autoHideToolbar: StorageService.pickBool(p.autoHideToolbar, d.autoHideToolbar),
      pullToRefreshEnabled: StorageService.pickBool(p.pullToRefreshEnabled, d.pullToRefreshEnabled),
      themeMode: p.themeMode === ThemeMode.LIGHT || p.themeMode === ThemeMode.DARK ? p.themeMode : ThemeMode.SYSTEM,
      searchEngine: SEARCH_ENGINES.some((e: SearchEngineOption) => e.id === p.searchEngine) ? p.searchEngine : d.searchEngine,
      renderMode: p.renderMode === RenderModeSetting.ISOLATED_MULTI ? RenderModeSetting.ISOLATED_MULTI : RenderModeSetting.BALANCED_SINGLE,
      memorySaverEnabled: StorageService.pickBool(p.memorySaverEnabled, d.memorySaverEnabled),
      maxLiveTabs: typeof p.maxLiveTabs === 'number' ? Math.max(2, Math.min(8, p.maxLiveTabs)) : d.maxLiveTabs,
      desktopModeDefault: StorageService.pickBool(p.desktopModeDefault, d.desktopModeDefault),
      adBlockEnabled: StorageService.pickBool(p.adBlockEnabled, d.adBlockEnabled),
      blockAppSchemes: StorageService.pickBool(p.blockAppSchemes, d.blockAppSchemes),
      userAgentPreset: UserAgentManager.PRESETS.some((u: UserAgentPreset) => u.id === p.userAgentPreset) ? p.userAgentPreset : d.userAgentPreset,
      customUserAgent: typeof p.customUserAgent === 'string' ? p.customUserAgent : '',
      fabPositionMode: p.fabPositionMode === FabPositionMode.LEFT || p.fabPositionMode === FabPositionMode.RIGHT ? p.fabPositionMode : FabPositionMode.AUTO_GRIP,
      smartAdaptiveLayout: StorageService.pickBool(p.smartAdaptiveLayout, d.smartAdaptiveLayout),
      textZoom: typeof p.textZoom === 'number' ? Math.max(75, Math.min(150, Math.round(p.textZoom))) : d.textZoom,
      forceWebDark: StorageService.pickBool(p.forceWebDark, d.forceWebDark),
      noImageMode: StorageService.pickBool(p.noImageMode, d.noImageMode)
    };
  }

  public static saveSettings(s: BrowserSettings): void { StorageService.writeDebounced(K_SET, JSON.stringify(s)); }

  public static loadBookmarks(): BookmarkItem[] {
    const list = StorageService.readJson<BookmarkItem[]>(K_BM);
    if (Array.isArray(list)) { return list; }
    const now = Date.now();
    return [
      { id: 'bm_1', title: 'HarmonyOS 开发者官网', url: 'https://developer.huawei.com', createdAt: now - 3000 },
      { id: 'bm_2', title: 'MDN Web Docs', url: 'https://developer.mozilla.org', createdAt: now - 2000 },
      { id: 'bm_3', title: '百度搜索', url: 'https://www.baidu.com', createdAt: now - 1000 }
    ];
  }

  public static saveBookmarks(items: BookmarkItem[]): void { StorageService.writeDebounced(K_BM, JSON.stringify(items)); }

  public static loadHistory(): HistoryItem[] {
    const list = StorageService.readJson<HistoryItem[]>(K_HIS);
    return Array.isArray(list) ? list : [];
  }

  public static saveHistory(items: HistoryItem[]): void {
    StorageService.writeDebounced(K_HIS, JSON.stringify(items.length > 300 ? items.slice(0, 300) : items));
  }

  public static loadAdBlockWhitelist(): string[] {
    const list = StorageService.readJson<string[]>(K_WL);
    return Array.isArray(list) ? list : [];
  }

  public static saveAdBlockWhitelist(hosts: string[]): void { StorageService.writeDebounced(K_WL, JSON.stringify(hosts)); }

  public static loadSession(): PersistedSession | null {
    const s = StorageService.readJson<PersistedSession>(K_SESSION);
    if (s === null || !Array.isArray(s.tabs) || s.tabs.length === 0) { return null; }
    return {
      activeIndex: typeof s.activeIndex === 'number' ? Math.max(0, Math.min(s.tabs.length - 1, s.activeIndex)) : 0,
      tabs: s.tabs.slice(0, 24)
    };
  }

  public static saveSession(session: PersistedSession): void {
    StorageService.writeDebounced(K_SESSION, JSON.stringify(session));
  }

  public static loadOfflinePages(): OfflinePageItem[] {
    const list = StorageService.readJson<OfflinePageItem[]>(K_OFFLINE);
    return Array.isArray(list) ? list : [];
  }

  public static saveOfflinePages(items: OfflinePageItem[]): void {
    StorageService.writeDebounced(K_OFFLINE, JSON.stringify(items.slice(0, 60)));
  }

  public static loadSystemDownloadDir(): string { return StorageService.readString(K_DL_DIR); }
  public static saveSystemDownloadDir(dir: string): void { StorageService.writeImmediate(K_DL_DIR, dir); }
  public static loadDownloadRecordsRaw(): string { return StorageService.readString(K_DL_RECS); }
  public static saveDownloadRecordsRaw(json: string): void { StorageService.writeDebounced(K_DL_RECS, json); }
}
