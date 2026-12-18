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
  SearchEngineId,
  ThemeMode,
  ToolbarPosition,
  UserAgentPresetId
} from '../model/BrowserTypes';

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

const VALID_ENGINES: SearchEngineId[] = [
  SearchEngineId.BAIDU, SearchEngineId.BING, SearchEngineId.SOGOU, SearchEngineId.SO360, SearchEngineId.QUARK,
  SearchEngineId.GOOGLE, SearchEngineId.DUCKDUCKGO, SearchEngineId.YAHOO
];
const VALID_UAS: UserAgentPresetId[] = [
  UserAgentPresetId.CHROME_MOBILE, UserAgentPresetId.CHROME_DESKTOP, UserAgentPresetId.SAFARI_IPHONE,
  UserAgentPresetId.SAFARI_MAC, UserAgentPresetId.EDGE_MOBILE, UserAgentPresetId.FIREFOX_MOBILE,
  UserAgentPresetId.WECHAT_MOBILE, UserAgentPresetId.HARMONY_NATIVE, UserAgentPresetId.CUSTOM
];
const VALID_FABS: FabPositionMode[] = [FabPositionMode.AUTO_GRIP, FabPositionMode.LEFT, FabPositionMode.RIGHT];

export class StorageService {
  private static pref: preferences.Preferences | null = null;
  private static flushTimer: number = -1;

  public static initSync(context: common.Context): void {
    if (StorageService.pref !== null) { return; }
    try { StorageService.pref = preferences.getPreferencesSync(context, { name: STORE }); } catch (_e) {}
  }

  public static async init(context: common.Context): Promise<void> {
    if (StorageService.pref !== null) { return; }
    try { StorageService.pref = await preferences.getPreferences(context, STORE); } catch (_e) {}
  }

  public static isPrivacyAccepted(): boolean {
    if (StorageService.pref === null) { return false; }
    try { return StorageService.pref.getSync(K_PRIVACY, false) as boolean; } catch (_e) { return false; }
  }

  public static setPrivacyAccepted(accepted: boolean): void {
    if (StorageService.pref === null) { return; }
    try {
      StorageService.pref.putSync(K_PRIVACY, accepted);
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
    if (StorageService.pref === null) { return; }
    try { StorageService.pref.flush().catch(() => {}); } catch (_e) {}
  }

  private static readJson<T>(key: string): T | null {
    if (StorageService.pref === null) { return null; }
    try {
      const raw = StorageService.pref.getSync(key, '') as string;
      return raw && raw.length > 0 ? JSON.parse(raw) as T : null;
    } catch (_e) { return null; }
  }

  public static loadSettings(): BrowserSettings {
    const d = createDefaultSettings();
    const p = StorageService.readJson<BrowserSettings>(K_SET);
    if (p === null) { return d; }
    return {
      toolbarPosition: p.toolbarPosition === ToolbarPosition.TOP ? ToolbarPosition.TOP : ToolbarPosition.BOTTOM,
      autoHideToolbar: typeof p.autoHideToolbar === 'boolean' ? p.autoHideToolbar : d.autoHideToolbar,
      pullToRefreshEnabled: typeof p.pullToRefreshEnabled === 'boolean' ? p.pullToRefreshEnabled : d.pullToRefreshEnabled,
      themeMode: p.themeMode === ThemeMode.LIGHT || p.themeMode === ThemeMode.DARK ? p.themeMode : ThemeMode.SYSTEM,
      searchEngine: VALID_ENGINES.includes(p.searchEngine) ? p.searchEngine : d.searchEngine,
      renderMode: p.renderMode === RenderModeSetting.ISOLATED_MULTI ? RenderModeSetting.ISOLATED_MULTI : RenderModeSetting.BALANCED_SINGLE,
      memorySaverEnabled: typeof p.memorySaverEnabled === 'boolean' ? p.memorySaverEnabled : d.memorySaverEnabled,
      maxLiveTabs: typeof p.maxLiveTabs === 'number' ? Math.max(2, Math.min(8, p.maxLiveTabs)) : d.maxLiveTabs,
      blockPopups: typeof p.blockPopups === 'boolean' ? p.blockPopups : d.blockPopups,
      desktopModeDefault: typeof p.desktopModeDefault === 'boolean' ? p.desktopModeDefault : d.desktopModeDefault,
      adBlockEnabled: typeof p.adBlockEnabled === 'boolean' ? p.adBlockEnabled : d.adBlockEnabled,
      blockAppSchemes: typeof p.blockAppSchemes === 'boolean' ? p.blockAppSchemes : d.blockAppSchemes,
      userAgentPreset: VALID_UAS.includes(p.userAgentPreset) ? p.userAgentPreset : d.userAgentPreset,
      customUserAgent: typeof p.customUserAgent === 'string' ? p.customUserAgent : '',
      fabPositionMode: VALID_FABS.includes(p.fabPositionMode) ? p.fabPositionMode : d.fabPositionMode,
      smartAdaptiveLayout: typeof p.smartAdaptiveLayout === 'boolean' ? p.smartAdaptiveLayout : d.smartAdaptiveLayout,
      textZoom: typeof p.textZoom === 'number' ? Math.max(75, Math.min(150, Math.round(p.textZoom))) : d.textZoom,
      forceWebDark: typeof p.forceWebDark === 'boolean' ? p.forceWebDark : d.forceWebDark,
      noImageMode: typeof p.noImageMode === 'boolean' ? p.noImageMode : d.noImageMode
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

  public static loadSystemDownloadDir(): string {
    if (StorageService.pref === null) { return ''; }
    try { return StorageService.pref.getSync(K_DL_DIR, '') as string; } catch (_e) { return ''; }
  }

  public static saveSystemDownloadDir(dir: string): void {
    if (StorageService.pref === null) { return; }
    try {
      StorageService.pref.putSync(K_DL_DIR, dir);
      StorageService.flushNow();
    } catch (_e) {}
  }

  public static loadDownloadRecordsRaw(): string {
    if (StorageService.pref === null) { return ''; }
    try { return StorageService.pref.getSync(K_DL_RECS, '') as string; } catch (_e) { return ''; }
  }

  public static saveDownloadRecordsRaw(json: string): void {
    StorageService.writeDebounced(K_DL_RECS, json);
  }
}
