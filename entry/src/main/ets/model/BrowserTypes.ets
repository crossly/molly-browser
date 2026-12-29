import { webview } from '@kit.ArkWeb';
import { I18n, tr } from '../theme/I18n';

export enum ToolbarPosition { TOP = 'top', BOTTOM = 'bottom', BOTTOM_FIXED = 'bottom_fixed', SIDE_FLOATING = 'side_floating' }
export function isBottomToolbar(pos: ToolbarPosition): boolean {
  return pos === ToolbarPosition.BOTTOM || pos === ToolbarPosition.BOTTOM_FIXED;
}
export enum ThemeMode { SYSTEM = 'system', LIGHT = 'light', DARK = 'dark' }
export enum SearchEngineId {
  BAIDU = 'baidu',
  BING = 'bing',
  SOGOU = 'sogou',
  SO360 = 'so360',
  QUARK = 'quark',
  GOOGLE = 'google',
  GOOGLE_HK = 'google_hk',
  DUCKDUCKGO = 'duckduckgo',
  YAHOO = 'yahoo',
  CUSTOM = 'custom'
}
export enum RenderModeSetting { BALANCED_SINGLE = 'single', ISOLATED_MULTI = 'multi' }
export enum FabPositionMode { AUTO_GRIP = 'auto', LEFT = 'left', RIGHT = 'right' }

export enum UserAgentPresetId {
  CHROME_MOBILE = 'chrome_mobile',
  CHROME_DESKTOP = 'chrome_desktop',
  SAFARI_IPHONE = 'safari_iphone',
  SAFARI_MAC = 'safari_mac',
  EDGE_MOBILE = 'edge_mobile',
  FIREFOX_MOBILE = 'firefox_mobile',
  WECHAT_MOBILE = 'wechat_mobile',
  HARMONY_NATIVE = 'harmony_native',
  HARMONY_COMPAT = 'harmony_compat',
  CUSTOM = 'custom'
}

export interface SearchEngineOption {
  id: SearchEngineId;
  name: string;
  nameEn: string;
  queryPrefix: string;
  origin: string;
  region: 'cn' | 'global';
  queryTemplate?: string;
}

export const SEARCH_ENGINES: SearchEngineOption[] = [
  { id: SearchEngineId.BAIDU, name: '百度', nameEn: 'Baidu', queryPrefix: 'https://www.baidu.com/s?wd=', origin: 'https://www.baidu.com', region: 'cn' },
  { id: SearchEngineId.BING, name: '必应', nameEn: 'Bing', queryPrefix: 'https://cn.bing.com/search?q=', origin: 'https://cn.bing.com', region: 'cn' },
  { id: SearchEngineId.SOGOU, name: '搜狗', nameEn: 'Sogou', queryPrefix: 'https://m.sogou.com/web/searchList.jsp?keyword=', origin: 'https://m.sogou.com', region: 'cn' },
  { id: SearchEngineId.SO360, name: '360', nameEn: '360', queryPrefix: 'https://m.so.com/s?q=', origin: 'https://m.so.com', region: 'cn' },
  { id: SearchEngineId.QUARK, name: '夸克', nameEn: 'Quark', queryPrefix: 'https://quark.sm.cn/s?q=', origin: 'https://quark.sm.cn', region: 'cn' },
  { id: SearchEngineId.GOOGLE, name: 'Google', nameEn: 'Google', queryPrefix: 'https://www.google.com/search?q=', origin: 'https://www.google.com', region: 'global' },
  { id: SearchEngineId.GOOGLE_HK, name: 'Google 香港', nameEn: 'Google HK', queryPrefix: 'https://www.google.com.hk/search?q=', origin: 'https://www.google.com.hk', region: 'global' },
  { id: SearchEngineId.DUCKDUCKGO, name: 'DuckDuckGo', nameEn: 'DuckDuckGo', queryPrefix: 'https://duckduckgo.com/?q=', origin: 'https://duckduckgo.com', region: 'global' },
  { id: SearchEngineId.YAHOO, name: 'Yahoo', nameEn: 'Yahoo', queryPrefix: 'https://search.yahoo.com/search?p=', origin: 'https://search.yahoo.com', region: 'global' }
];
export const BING_GLOBAL_OPTION: SearchEngineOption = {
  id: SearchEngineId.BING,
  name: '必应',
  nameEn: 'Bing',
  queryPrefix: 'https://www.bing.com/search?q=',
  origin: 'https://www.bing.com',
  region: 'global'
};
export const CN_SEARCH_ENGINES: SearchEngineOption[] = SEARCH_ENGINES.filter((e: SearchEngineOption) => e.region === 'cn');
export const GLOBAL_SEARCH_ENGINES: SearchEngineOption[] = SEARCH_ENGINES.filter((e: SearchEngineOption) => e.region === 'global');

export function getOverseasGlobalSearchEngines(isZh: boolean = I18n.isZh()): SearchEngineOption[] {
  const google = SEARCH_ENGINES.find((e: SearchEngineOption) => e.id === SearchEngineId.GOOGLE)!;
  const googleHk = SEARCH_ENGINES.find((e: SearchEngineOption) => e.id === SearchEngineId.GOOGLE_HK)!;
  const ddg = SEARCH_ENGINES.find((e: SearchEngineOption) => e.id === SearchEngineId.DUCKDUCKGO)!;
  const yahoo = SEARCH_ENGINES.find((e: SearchEngineOption) => e.id === SearchEngineId.YAHOO)!;
  return isZh ? [google, googleHk, BING_GLOBAL_OPTION, ddg, yahoo] : [google, BING_GLOBAL_OPTION, ddg, yahoo];
}

export function getSearchEngineLabel(opt: SearchEngineOption, isZh: boolean = I18n.isZh()): string {
  return isZh ? opt.name : opt.nameEn;
}

export interface QuickShortcut {
  id: string;
  title: string;
  url: string;
  monogram: string;
  accentColor: string;
}

export const DEFAULT_SHORTCUTS: QuickShortcut[] = [
  { id: 'sc_baidu', title: '百度', url: 'https://www.baidu.com', monogram: '百', accentColor: '#2932E1' },
  { id: 'sc_bing', title: '必应', url: 'https://cn.bing.com', monogram: 'B', accentColor: '#008373' },
  { id: 'sc_zhihu', title: '知乎', url: 'https://www.zhihu.com', monogram: '知', accentColor: '#0066FF' },
  { id: 'sc_bilibili', title: 'B站', url: 'https://m.bilibili.com', monogram: 'B站', accentColor: '#FB7299' },
  { id: 'sc_douban', title: '豆瓣', url: 'https://m.douban.com', monogram: '豆', accentColor: '#00B51D' },
  { id: 'sc_juejin', title: '掘金', url: 'https://juejin.cn', monogram: '掘', accentColor: '#1E80FF' },
  { id: 'sc_mdn', title: 'MDN', url: 'https://developer.mozilla.org', monogram: 'M', accentColor: '#1B1B1B' },
  { id: 'sc_ohos', title: 'HarmonyOS', url: 'https://developer.huawei.com', monogram: 'H', accentColor: '#0A59F7' }
];

export const DEFAULT_SHORTCUTS_GLOBAL: QuickShortcut[] = [
  { id: 'sc_google', title: 'Google', url: 'https://www.google.com', monogram: 'G', accentColor: '#4285F4' },
  { id: 'sc_wiki', title: 'Wikipedia', url: 'https://en.wikipedia.org', monogram: 'W', accentColor: '#3366CC' },
  { id: 'sc_github', title: 'GitHub', url: 'https://github.com', monogram: 'GH', accentColor: '#24292F' },
  { id: 'sc_mdn', title: 'MDN', url: 'https://developer.mozilla.org', monogram: 'M', accentColor: '#1B1B1B' },
  { id: 'sc_reddit', title: 'Reddit', url: 'https://www.reddit.com', monogram: 'R', accentColor: '#FF4500' },
  { id: 'sc_youtube', title: 'YouTube', url: 'https://m.youtube.com', monogram: 'YT', accentColor: '#FF0000' },
  { id: 'sc_hn', title: 'Hacker News', url: 'https://news.ycombinator.com', monogram: 'Y', accentColor: '#FF6600' },
  { id: 'sc_ohos', title: 'HarmonyOS', url: 'https://developer.huawei.com', monogram: 'H', accentColor: '#0A59F7' }
];

export function getDefaultShortcuts(isMainlandCn: boolean = I18n.isMainlandChina()): QuickShortcut[] {
  return isMainlandCn ? DEFAULT_SHORTCUTS : DEFAULT_SHORTCUTS_GLOBAL;
}

export type AdBlockAiMode = 'safe' | 'balanced' | 'aggressive';

export interface BrowserSettings {
  toolbarPosition: ToolbarPosition;
  sideFloatingToolbar: boolean;
  sideDockRatioY: number;
  autoHideToolbar: boolean;
  pullToRefreshEnabled: boolean;
  themeMode: ThemeMode;
  searchEngine: SearchEngineId;
  customSearchEngineName: string;
  customSearchEngineTemplate: string;
  renderMode: RenderModeSetting;
  memorySaverEnabled: boolean;
  maxLiveTabs: number;
  desktopModeDefault: boolean;
  adBlockEnabled: boolean;
  adBlockBlockPopups: boolean;
  adBlockAiEnabled: boolean;
  adBlockAiMode: AdBlockAiMode;
  blockAppSchemes: boolean;
  userAgentPreset: UserAgentPresetId;
  customUserAgent: string;
  fabPositionMode: FabPositionMode;
  smartAdaptiveLayout: boolean;
  textZoom: number;
  forceWebDark: boolean;
  noImageMode: boolean;
  mediaSnifferEnabled: boolean;
}

export interface PersistedTabSnapshot {
  url: string;
  title: string;
  isDesktopMode: boolean;
  isLocked?: boolean;
}

export interface PersistedSession {
  activeIndex: number;
  tabs: PersistedTabSnapshot[];
}

export function createDefaultSettings(): BrowserSettings {
  return {
    toolbarPosition: ToolbarPosition.BOTTOM,
    sideFloatingToolbar: false,
    sideDockRatioY: 0.72,
    autoHideToolbar: true,
    pullToRefreshEnabled: true,
    themeMode: ThemeMode.SYSTEM,
    searchEngine: I18n.isMainlandChina() ? SearchEngineId.BAIDU : SearchEngineId.GOOGLE,
    customSearchEngineName: '',
    customSearchEngineTemplate: '',
    renderMode: RenderModeSetting.BALANCED_SINGLE,
    memorySaverEnabled: true,
    maxLiveTabs: 4,
    desktopModeDefault: false,
    adBlockEnabled: true,
    adBlockBlockPopups: true,
    adBlockAiEnabled: true,
    adBlockAiMode: 'safe',
    blockAppSchemes: true,
    userAgentPreset: UserAgentPresetId.HARMONY_NATIVE,
    customUserAgent: '',
    fabPositionMode: FabPositionMode.AUTO_GRIP,
    smartAdaptiveLayout: true,
    textZoom: 100,
    forceWebDark: false,
    noImageMode: false,
    mediaSnifferEnabled: false
  };
}

export const SIDE_DOCK_RATIO_MIN = 0.15;
export const SIDE_DOCK_RATIO_MAX = 0.92;

export function cloneSettings(s: BrowserSettings): BrowserSettings {
  return {
    toolbarPosition: s.toolbarPosition,
    sideFloatingToolbar: s.sideFloatingToolbar,
    sideDockRatioY: s.sideDockRatioY,
    autoHideToolbar: s.autoHideToolbar,
    pullToRefreshEnabled: s.pullToRefreshEnabled,
    themeMode: s.themeMode,
    searchEngine: s.searchEngine,
    customSearchEngineName: s.customSearchEngineName,
    customSearchEngineTemplate: s.customSearchEngineTemplate,
    renderMode: s.renderMode,
    memorySaverEnabled: s.memorySaverEnabled,
    maxLiveTabs: s.maxLiveTabs,
    desktopModeDefault: s.desktopModeDefault,
    adBlockEnabled: s.adBlockEnabled,
    adBlockBlockPopups: s.adBlockBlockPopups,
    adBlockAiEnabled: s.adBlockAiEnabled,
    adBlockAiMode: s.adBlockAiMode,
    blockAppSchemes: s.blockAppSchemes,
    userAgentPreset: s.userAgentPreset,
    customUserAgent: s.customUserAgent,
    fabPositionMode: s.fabPositionMode,
    smartAdaptiveLayout: s.smartAdaptiveLayout,
    textZoom: s.textZoom,
    forceWebDark: s.forceWebDark,
    noImageMode: s.noImageMode,
    mediaSnifferEnabled: s.mediaSnifferEnabled
  };
}

export interface BookmarkItem { id: string; title: string; url: string; createdAt: number; updatedAt?: number; folder?: string; }
export type WebDavPresetId = 'jianguoyun' | 'nextcloud' | 'alist' | 'custom';
export interface WebDavTombstone {
  key: string;
  deletedAt: number;
}
export interface WebDavSyncConfig {
  enabled: boolean;
  preset: WebDavPresetId;
  serverUrl: string;
  remotePath: string;
  username: string;
  autoSync: boolean;
  deviceId: string;
  lastSyncAt: number;
  lastEtag: string;
  lastError: string;
  lastSummary: string;
  localDirty: boolean;
  lastSyncedFingerprint: string;
}
export function createDefaultWebDavConfig(): WebDavSyncConfig {
  const cn = I18n.isMainlandChina();
  return {
    enabled: false,
    preset: cn ? 'jianguoyun' : 'nextcloud',
    serverUrl: cn ? 'https://dav.jianguoyun.com/dav/' : 'https://',
    remotePath: 'Molly/molly-bookmarks-v1.json',
    username: '',
    autoSync: true,
    deviceId: '',
    lastSyncAt: 0,
    lastEtag: '',
    lastError: '',
    lastSummary: '',
    localDirty: false,
    lastSyncedFingerprint: ''
  };
}
export function cloneWebDavConfig(c: WebDavSyncConfig): WebDavSyncConfig {
  return {
    enabled: c.enabled,
    preset: c.preset,
    serverUrl: c.serverUrl,
    remotePath: c.remotePath,
    username: c.username,
    autoSync: c.autoSync,
    deviceId: c.deviceId,
    lastSyncAt: c.lastSyncAt,
    lastEtag: c.lastEtag,
    lastError: c.lastError,
    lastSummary: c.lastSummary,
    localDirty: c.localDirty,
    lastSyncedFingerprint: c.lastSyncedFingerprint
  };
}
export interface HistoryItem { id: string; title: string; url: string; visitedAt: number; }
export interface OfflinePageItem { id: string; title: string; url: string; filePath: string; }
export interface AdBlockSubscription {
  id: string;
  name: string;
  url: string;
  enabled: boolean;
  ruleCount: number;
  updatedAt: number;
  lastError: string;
}
export interface RecentlyClosedTab { id: string; title: string; url: string; isDesktopMode: boolean; closedAt: number; }
export interface OmniboxRecentEntry { id: string; kind: 'search' | 'url'; query: string; targetUrl: string; visitedAt: number; }
export interface OmniboxSuggestion {
  id?: string;
  kind: 'url' | 'search' | 'recent_search' | 'recent_url' | 'history';
  title: string;
  subtitle: string;
  targetUrl: string;
  fillText?: string;
}

export class BrowserTab {
  id: string;
  url: string;
  title: string;
  isNewTab: boolean;
  isIncognito: boolean;
  isDesktopMode: boolean;
  isLoading: boolean = false;
  progress: number = 0;
  canGoBack: boolean = false;
  canGoForward: boolean = false;
  isSleeping: boolean = false;
  isControllerAttached: boolean = false;
  isWebActive: boolean | null = null;
  webGeneration: number = 0;
  isRenderUnresponsive: boolean = false;
  renderExitRecoveryCount: number = 0;
  lastRenderExitAt: number = 0;
  lastActiveTime: number = Date.now();
  lastScrollY: number = 0;
  loadError: string = '';
  isReaderMode: boolean = false;
  isMuted: boolean = false;
  isLocked: boolean = false;
  blockedCount: number = 0;
  blockedPopupCount: number = 0;
  themeColor: string = '';
  themeColorNativeDark: boolean = false;
  navSeq: number = 0;
  committedHost: string = '';
  hasCommittedPage: boolean = false;
  lastChromeNavAt: number = 0;
  originTabId: string = '';
  private _controller: webview.WebviewController | null = null;

  public get controller(): webview.WebviewController {
    if (this._controller === null) {
      this._controller = new webview.WebviewController();
    }
    return this._controller;
  }

  public set controller(v: webview.WebviewController) {
    this._controller = v;
  }

  public hasController(): boolean {
    return this._controller !== null;
  }

  constructor(id: string, url: string, isIncognito: boolean, isDesktopMode: boolean) {
    this.id = id;
    this.url = url;
    this.isNewTab = url.length === 0;
    this.title = this.isNewTab ? (isIncognito ? tr('无痕标签页', 'Incognito Tab') : tr('新标签页', 'New Tab')) : url;
    this.isIncognito = isIncognito;
    this.isDesktopMode = isDesktopMode;
  }
}

export function getSearchEngineOption(id: SearchEngineId, isMainlandCn: boolean = I18n.isMainlandChina()): SearchEngineOption {
  if (id === SearchEngineId.BING && !isMainlandCn) {
    return BING_GLOBAL_OPTION;
  }
  return SEARCH_ENGINES.find((e: SearchEngineOption) => e.id === id) ?? SEARCH_ENGINES[0];
}

export const CUSTOM_SEARCH_TEMPLATE_TOKEN: string = '%s';

export function isValidCustomSearchTemplate(template: string): boolean {
  const t = template.trim();
  if (t.indexOf(CUSTOM_SEARCH_TEMPLATE_TOKEN) < 0) { return false; }
  const lower = t.toLowerCase();
  return lower.startsWith('https://') || lower.startsWith('http://');
}

function customSearchOrigin(template: string): string {
  const scheme = template.indexOf('://');
  if (scheme < 0) { return ''; }
  const slash = template.indexOf('/', scheme + 3);
  return slash < 0 ? template : template.substring(0, slash);
}

export function getCustomSearchEngineOption(name: string, template: string): SearchEngineOption {
  const t = template.trim();
  const n = name.trim();
  return {
    id: SearchEngineId.CUSTOM,
    name: n.length > 0 ? n : '自定义',
    nameEn: n.length > 0 ? n : 'Custom',
    queryPrefix: t,
    queryTemplate: t,
    origin: customSearchOrigin(t),
    region: 'global'
  };
}

export function resolveSearchEngineOption(id: SearchEngineId, customName: string = '', customTemplate: string = ''): SearchEngineOption {
  if (id === SearchEngineId.CUSTOM && isValidCustomSearchTemplate(customTemplate)) {
    return getCustomSearchEngineOption(customName, customTemplate);
  }
  return getSearchEngineOption(id);
}

export function buildSearchUrl(option: SearchEngineOption, query: string): string {
  const encoded = encodeURIComponent(query);
  const tpl = option.queryTemplate;
  if (tpl !== undefined && tpl.indexOf(CUSTOM_SEARCH_TEMPLATE_TOKEN) >= 0) {
    return tpl.split(CUSTOM_SEARCH_TEMPLATE_TOKEN).join(encoded);
  }
  return option.queryPrefix + encoded;
}

export interface GroupClearPartition {
  keptTabs: BrowserTab[];
  closedTabs: BrowserTab[];
  lockedKeptCount: number;
}

export function canCloseTab(tab: BrowserTab | undefined | null): boolean {
  return tab !== undefined && tab !== null && !tab.isLocked;
}

/**
 * Returns true when a direct-download navigation left a transient blank tab
 * that has never rendered a real webpage and can safely auto-close once DownloadManager takes over.
 */
export function shouldAutoCloseDownloadTab(tab: BrowserTab | undefined | null): boolean {
  return tab !== undefined && tab !== null && !tab.isNewTab && !tab.hasCommittedPage && !tab.canGoBack && canCloseTab(tab);
}

export type RenderExitAction = 'sleep' | 'recreate' | 'show_error';

export const RENDER_EXIT_LOOP_WINDOW_MS = 12000;
export const RENDER_EXIT_MAX_AUTO_RETRIES = 2;

export function tabMountKey(tab: BrowserTab): string {
  return `${tab.id}_${tab.webGeneration}`;
}

/**
 * Returns true when a web tab cannot handle an ordinary controller.refresh()/loadUrl()
 * and must be revived by mounting a fresh <Web> instance with a new WebviewController.
 */
export function tabNeedsWebRecovery(tab: BrowserTab | undefined | null): boolean {
  return tab !== undefined && tab !== null && !tab.isNewTab && tab.url.length > 0 &&
    (tab.isSleeping || !tab.isControllerAttached || tab.isRenderUnresponsive);
}

/**
 * Pure policy for handling ArkWeb onRenderExited without leaving zombie tabs or entering crash loops:
 * - Background tabs or exits while the app is backgrounded safely hibernate ('sleep') so they wake cleanly on focus.
 * - Foreground active tabs auto-recreate up to RENDER_EXIT_MAX_AUTO_RETRIES within RENDER_EXIT_LOOP_WINDOW_MS.
 * - Repeated rapid crashes fall back to 'show_error' so the user can manually reload without an infinite crash loop.
 */
export function evaluateRenderExitAction(
  isActiveTab: boolean,
  appInForeground: boolean,
  hasUrl: boolean,
  prevRecoveryCount: number,
  lastExitAt: number,
  nowMs: number
): RenderExitAction {
  if (!isActiveTab || !appInForeground || !hasUrl) {
    return 'sleep';
  }
  const withinWindow = lastExitAt > 0 && (nowMs - lastExitAt) >= 0 && (nowMs - lastExitAt) <= RENDER_EXIT_LOOP_WINDOW_MS;
  const recentCount = withinWindow ? prevRecoveryCount : 0;
  return recentCount < RENDER_EXIT_MAX_AUTO_RETRIES ? 'recreate' : 'show_error';
}

export function countLockedTabsInGroup(tabs: BrowserTab[], incognito: boolean): number {
  let count = 0;
  for (let i = 0; i < tabs.length; i++) {
    if (tabs[i].isIncognito === incognito && tabs[i].isLocked) { count++; }
  }
  return count;
}

export function partitionTabsForGroupClear(tabs: BrowserTab[], incognito: boolean): GroupClearPartition {
  const keptTabs: BrowserTab[] = [];
  const closedTabs: BrowserTab[] = [];
  let lockedKeptCount = 0;
  for (let i = 0; i < tabs.length; i++) {
    const t = tabs[i];
    if (t.isIncognito === incognito) {
      if (t.isLocked) {
        keptTabs.push(t);
        lockedKeptCount++;
      } else {
        closedTabs.push(t);
      }
    } else {
      keptTabs.push(t);
    }
  }
  return { keptTabs, closedTabs, lockedKeptCount };
}
