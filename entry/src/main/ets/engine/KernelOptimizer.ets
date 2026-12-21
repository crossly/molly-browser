import { webview } from '@kit.ArkWeb';
import { BrowserTab, RenderModeSetting } from '../model/BrowserTypes';
import { UserAgentManager } from './UserAgentManager';
import { PerformanceMonitor } from './PerformanceMonitor';

export class KernelOptimizer {
  private static initialized: boolean = false;
  private static readonly PRECONNECT_TTL_MS: number = 30000;
  private static readonly preconnectedOrigins: Map<string, number> = new Map<string, number>();
  private static readonly DEFAULT_ORIGINS: string[] = ['https://www.baidu.com', 'https://cn.bing.com'];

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
    for (let i = 0; i < KernelOptimizer.DEFAULT_ORIGINS.length; i++) { KernelOptimizer.preconnectUrl(KernelOptimizer.DEFAULT_ORIGINS[i]); }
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

  public static syncTabActivity(tabs: BrowserTab[], activeTabId: string): void {
    for (let i = 0; i < tabs.length; i++) {
      const t = tabs[i];
      if (!t.isControllerAttached || t.isSleeping || t.isNewTab) { continue; }
      const shouldBeActive = t.id === activeTabId;
      if (t.isWebActive === shouldBeActive) { continue; }
      KernelOptimizer.runSafe(() => {
        if (shouldBeActive) { t.controller.onActive(); } else { t.controller.onInactive(); }
        t.isWebActive = shouldBeActive;
      });
    }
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
      if (onBeforeSleep) {
        KernelOptimizer.runSafe(() => { onBeforeSleep(c); });
      }
      if (c.isControllerAttached) { KernelOptimizer.runSafe(() => { c.controller.onInactive(); c.controller.stopAllMedia(); }); }
      c.isSleeping = true; c.isControllerAttached = false; c.isWebActive = null; c.isLoading = false;
      PerformanceMonitor.clearTabTiming(c.id);
      c.controller = new webview.WebviewController(); hibernated++; remaining--;
    }
    return hibernated;
  }

  public static wakeTab(tab: BrowserTab): void {
    if (tab.isSleeping) {
      tab.isSleeping = false;
      if (tab.isControllerAttached) {
        tab.controller = new webview.WebviewController();
      }
      tab.isControllerAttached = false;
      tab.isWebActive = null;
    }
    tab.lastActiveTime = Date.now();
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
