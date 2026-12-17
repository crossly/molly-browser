import { BrowserTab, RenderModeSetting } from '../model/BrowserTypes';

export interface PerformanceSnapshot {
  totalTabs: number; liveWebTabs: number; sleepingTabs: number; incognitoTabs: number;
  avgLoadMs: number; lastLoadMs: number; totalBlockedRequests: number;
  estimatedMemorySavedMb: number; renderModeLabel: string; bfCacheEnabled: boolean;
}

export function createEmptyPerformanceSnapshot(): PerformanceSnapshot {
  return {
    totalTabs: 0, liveWebTabs: 0, sleepingTabs: 0, incognitoTabs: 0,
    avgLoadMs: 0, lastLoadMs: 0, totalBlockedRequests: 0,
    estimatedMemorySavedMb: 0, renderModeLabel: '单进程省内存', bfCacheEnabled: true
  };
}

export class PerformanceMonitor {
  private static readonly MAX_RECENT_SAMPLES: number = 24;
  private static readonly MB_PER_SLEEPING_TAB: number = 42;
  private static readonly MB_PER_BLOCKED_REQUEST: number = 0.18;
  private static startTimestamps: Map<string, number> = new Map<string, number>();
  private static recentLoadTimes: number[] = [];
  private static recentLoadSum: number = 0;
  private static lastLoadMs: number = 0;

  public static recordPageStart(tabId: string, timestampMs?: number): void {
    if (!tabId || tabId.length === 0) { return; }
    PerformanceMonitor.startTimestamps.set(tabId, timestampMs !== undefined ? timestampMs : Date.now());
  }

  public static recordPageEnd(tabId: string, timestampMs?: number): number {
    if (!tabId || tabId.length === 0) { return 0; }
    const startedAt = PerformanceMonitor.startTimestamps.get(tabId);
    if (startedAt === undefined) { return 0; }
    PerformanceMonitor.startTimestamps.delete(tabId);
    const durationMs = Math.max(0, Math.round((timestampMs !== undefined ? timestampMs : Date.now()) - startedAt));
    PerformanceMonitor.recentLoadTimes.push(durationMs);
    PerformanceMonitor.recentLoadSum += durationMs;
    if (PerformanceMonitor.recentLoadTimes.length > PerformanceMonitor.MAX_RECENT_SAMPLES) {
      const evicted = PerformanceMonitor.recentLoadTimes.shift();
      if (evicted !== undefined) { PerformanceMonitor.recentLoadSum -= evicted; }
    }
    PerformanceMonitor.lastLoadMs = durationMs;
    return durationMs;
  }

  public static clearTabTiming(tabId: string): void { PerformanceMonitor.startTimestamps.delete(tabId); }
  public static getAverageLoadMs(): number {
    const count = PerformanceMonitor.recentLoadTimes.length;
    return count === 0 ? 0 : Math.round(PerformanceMonitor.recentLoadSum / count);
  }
  public static getLastLoadMs(): number { return PerformanceMonitor.lastLoadMs; }
  public static getRecentLoadTimes(): number[] { return PerformanceMonitor.recentLoadTimes.slice(); }
  public static reset(): void {
    PerformanceMonitor.startTimestamps.clear();
    PerformanceMonitor.recentLoadTimes = [];
    PerformanceMonitor.recentLoadSum = 0;
    PerformanceMonitor.lastLoadMs = 0;
  }
  public static estimateMemorySavedMb(sleepingTabs: number, totalBlockedRequests: number): number {
    const rawMb = Math.max(0, sleepingTabs) * PerformanceMonitor.MB_PER_SLEEPING_TAB +
      Math.max(0, totalBlockedRequests) * PerformanceMonitor.MB_PER_BLOCKED_REQUEST;
    return Math.round(rawMb * 10) / 10;
  }
  public static getRenderModeLabel(renderMode: RenderModeSetting): string {
    return renderMode === RenderModeSetting.ISOLATED_MULTI ? '多进程隔离' : '单进程省内存';
  }

  public static buildSnapshot(tabs: BrowserTab[], renderMode: RenderModeSetting, totalBlockedRequests: number): PerformanceSnapshot {
    let liveWebTabs = 0; let sleepingTabs = 0; let incognitoTabs = 0;
    for (let i = 0; i < tabs.length; i++) {
      const tab = tabs[i];
      if (tab.isIncognito) { incognitoTabs++; }
      if (tab.isSleeping) { sleepingTabs++; } else if (!tab.isNewTab) { liveWebTabs++; }
    }
    const safeBlocked = Math.max(0, totalBlockedRequests);
    return {
      totalTabs: tabs.length, liveWebTabs: liveWebTabs, sleepingTabs: sleepingTabs, incognitoTabs: incognitoTabs,
      avgLoadMs: PerformanceMonitor.getAverageLoadMs(), lastLoadMs: PerformanceMonitor.lastLoadMs,
      totalBlockedRequests: safeBlocked,
      estimatedMemorySavedMb: PerformanceMonitor.estimateMemorySavedMb(sleepingTabs, safeBlocked),
      renderModeLabel: PerformanceMonitor.getRenderModeLabel(renderMode), bfCacheEnabled: true
    };
  }
}
