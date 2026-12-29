import { webview } from '@kit.ArkWeb';
import { BrowserTab, RenderModeSetting } from '../model/BrowserTypes';
import { UserAgentManager } from './UserAgentManager';
import { I18n } from '../theme/I18n';

export class KernelOptimizer {
  private static initialized: boolean = false;
  private static readonly PRECONNECT_TTL_MS: number = 30000;
  private static readonly preconnectedOrigins: Map<string, number> = new Map<string, number>();
  private static readonly DEFAULT_ORIGINS_ZH: string[] = ['https://www.baidu.com', 'https://cn.bing.com'];
  private static readonly DEFAULT_ORIGINS_GLOBAL: string[] = ['https://www.google.com', 'https://duckduckgo.com'];

  private static runSafe(fn: () => void): void { try { fn(); } catch (_e) {} }

  public static isInitialized(): boolean {
    return KernelOptimizer.initialized;
  }

  public static bootKernel(renderMode: RenderModeSetting = RenderModeSetting.BALANCED_SINGLE, allowNetworkPreconnect: boolean = false): void {
    if (KernelOptimizer.initialized) { return; }
    KernelOptimizer.runSafe(() => {
      webview.WebviewController.setRenderProcessMode(
        renderMode === RenderModeSetting.ISOLATED_MULTI ? webview.RenderProcessMode.MULTIPLE : webview.RenderProcessMode.SINGLE
      );
    });
    KernelOptimizer.runSafe(() => { webview.WebviewController.enableWholeWebPageDrawing(); });
    KernelOptimizer.runSafe(() => { webview.WebviewController.initializeWebEngine(); KernelOptimizer.initialized = true; });
    UserAgentManager.applyGlobalChromeUserAgent();
    KernelOptimizer.runSafe(() => {
      const f = new webview.BackForwardCacheSupportedFeatures();
      f.nativeEmbed = false; f.mediaTakeOver = false;
      webview.WebviewController.enableBackForwardCache(f);
    });
    if (allowNetworkPreconnect) { KernelOptimizer.preconnectDefaultOrigins(); }
  }

  public static preconnectDefaultOrigins(): void {
    const origins = I18n.isMainlandChina() ? KernelOptimizer.DEFAULT_ORIGINS_ZH : KernelOptimizer.DEFAULT_ORIGINS_GLOBAL;
    for (let i = 0; i < origins.length; i++) { KernelOptimizer.preconnectUrl(origins[i]); }
  }

  public static configureTabController(controller: webview.WebviewController, isDesktopMode: boolean): void {
    UserAgentManager.applyToController(controller, isDesktopMode);
    KernelOptimizer.runSafe(() => {
      const opts = new webview.BackForwardCacheOptions(); opts.size = 6; opts.timeToLive = 300;
      controller.setBackForwardCacheOptions(opts);
    });
  }

  private static extractOrigin(url: string): string {
    const se = url.indexOf('://'); if (se < 0) { return ''; }
    const start = se + 3; let end = url.length;
    for (let i = start; i < url.length; i++) { const ch = url.charCodeAt(i); if (ch === 47 || ch === 63 || ch === 35) { end = i; break; } }
    return end > start ? url.substring(0, end) : '';
  }

  public static preconnectUrl(url: string): void {
    if (!KernelOptimizer.initialized) { return; }
    if (!url || (!url.startsWith('https://') && !url.startsWith('http://'))) { return; }
    const origin = KernelOptimizer.extractOrigin(url); if (origin.length === 0) { return; }
    const now = Date.now(); const last = KernelOptimizer.preconnectedOrigins.get(origin);
    if (last !== undefined && now - last < KernelOptimizer.PRECONNECT_TTL_MS) { return; }
    if (KernelOptimizer.preconnectedOrigins.size >= 48) { KernelOptimizer.preconnectedOrigins.clear(); }
    KernelOptimizer.preconnectedOrigins.set(origin, now);
    KernelOptimizer.runSafe(() => { webview.WebviewController.prepareForPageLoad(origin, true, 2); });
  }

  public static syncTabActivity(tabs: BrowserTab[], activeTabId: string, forceActive: boolean = false): void {
    for (let i = 0; i < tabs.length; i++) {
      const t = tabs[i];
      if (!t.isControllerAttached || t.isSleeping || t.isNewTab) { continue; }
      const shouldBeActive = t.id === activeTabId;
      if (t.isWebActive === shouldBeActive && !(forceActive && shouldBeActive)) { continue; }
      KernelOptimizer.runSafe(() => {
        if (shouldBeActive) { t.controller.onActive(); } else { t.controller.onInactive(); }
        t.isWebActive = shouldBeActive;
      });
    }
  }

  public static putTabToSleep(tab: BrowserTab, onBeforeSleep?: (t: BrowserTab) => void): void {
    if (onBeforeSleep) {
      KernelOptimizer.runSafe(() => { onBeforeSleep(tab); });
    }
    if (tab.isControllerAttached && tab.hasController()) {
      KernelOptimizer.runSafe(() => { tab.controller.onInactive(); tab.controller.stopAllMedia(); });
    }
    tab.isSleeping = true;
    tab.isControllerAttached = false;
    tab.isWebActive = null;
    tab.isRenderUnresponsive = false;
    tab.isLoading = false;
    tab.webGeneration++;
    tab.controller = new webview.WebviewController();
  }

  public static prepareTabForRecreate(
    tab: BrowserTab,
    onBeforeReset?: (t: BrowserTab) => void,
    terminateHungProcess: boolean = false
  ): void {
    if (onBeforeReset) {
      KernelOptimizer.runSafe(() => { onBeforeReset(tab); });
    }
    if (tab.isControllerAttached && tab.hasController()) {
      KernelOptimizer.runSafe(() => { tab.controller.stop(); tab.controller.onInactive(); tab.controller.stopAllMedia(); });
      if (terminateHungProcess) {
        KernelOptimizer.runSafe(() => { tab.controller.terminateRenderProcess(); });
      }
    }
    tab.isSleeping = false;
    tab.isControllerAttached = false;
    tab.isWebActive = null;
    tab.isRenderUnresponsive = false;
    tab.isReaderMode = false;
    tab.loadError = '';
    tab.isLoading = !tab.isNewTab && tab.url.length > 0;
    tab.progress = tab.isLoading ? 15 : 0;
    tab.webGeneration++;
    tab.lastActiveTime = Date.now();
    tab.controller = new webview.WebviewController();
  }

  public static applyMemorySaver(
    tabs: BrowserTab[],
    activeTabId: string,
    enabled: boolean,
    maxLiveTabs: number,
    onBeforeSleep?: (tab: BrowserTab) => void
  ): number {
    if (!enabled) { return 0; }
    const limit = Math.max(2, Math.min(8, maxLiveTabs));
    const live: BrowserTab[] = [];
    for (let i = 0; i < tabs.length; i++) { if (!tabs[i].isNewTab && !tabs[i].isSleeping) { live.push(tabs[i]); } }
    if (live.length <= limit) { return 0; }
    live.sort((a: BrowserTab, b: BrowserTab) => a.lastActiveTime - b.lastActiveTime);
    let hibernated = 0; let remaining = live.length;
    for (let i = 0; i < live.length && remaining > limit; i++) {
      const c = live[i]; if (c.id === activeTabId) { continue; }
      KernelOptimizer.putTabToSleep(c, onBeforeSleep);
      hibernated++; remaining--;
    }
    return hibernated;
  }

  public static wakeTab(tab: BrowserTab): boolean {
    let woke = false;
    if (tab.isSleeping) {
      woke = true;
      tab.isSleeping = false;
      tab.isRenderUnresponsive = false;
      tab.loadError = '';
      if (tab.isControllerAttached) {
        tab.webGeneration++;
        tab.controller = new webview.WebviewController();
      }
      tab.isControllerAttached = false;
      tab.isWebActive = null;
      if (!tab.isNewTab && tab.url.length > 0) {
        tab.isLoading = true;
        tab.progress = 15;
      }
    }
    tab.lastActiveTime = Date.now();
    return woke;
  }
  public static onAppBackground(): void {
    if (!KernelOptimizer.initialized) { return; }
    KernelOptimizer.runSafe(() => { webview.WebviewController.pauseAllTimers(); });
  }
  public static onAppForeground(): void {
    if (!KernelOptimizer.initialized) { return; }
    KernelOptimizer.runSafe(() => { webview.WebviewController.resumeAllTimers(); });
  }
  public static clearBrowsingCache(tabs: BrowserTab[], clearCookies: boolean): void {
    for (let i = 0; i < tabs.length; i++) {
      if (tabs[i].isControllerAttached && !tabs[i].isSleeping) { KernelOptimizer.runSafe(() => { tabs[i].controller.removeCache(true); }); }
    }
    if (clearCookies) { KernelOptimizer.runSafe(() => { webview.WebCookieManager.clearAllCookiesSync(false); }); }
  }
  public static clearIncognitoSession(): void { KernelOptimizer.runSafe(() => { webview.WebCookieManager.clearAllCookiesSync(true); }); }
}
