import { image } from '@kit.ImageKit';
import { webview } from '@kit.ArkWeb';
import { UIContext } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

// Holds native image.PixelMap handles outside ArkUI @Prop trees so ArkUI deep-copying
// never strips or invalidates native PixelMap handles, while enforcing strict LRU cleanup.
export class TabPreviewCache {
  private static readonly MAX_PREVIEWS: number = 16;
  private static readonly MAX_FAVICONS: number = 24;
  private static readonly CAPTURE_TIMEOUT_MS: number = 3000;
  private static previews: Map<string, image.PixelMap> = new Map<string, image.PixelMap>();
  private static favicons: Map<string, image.PixelMap> = new Map<string, image.PixelMap>();
  private static revisions: Map<string, number> = new Map<string, number>();
  private static timestamps: Map<string, number> = new Map<string, number>();
  private static faviconTimestamps: Map<string, number> = new Map<string, number>();
  private static capturing: Set<string> = new Set<string>();
  private static capturingTimers: Map<string, number> = new Map<string, number>();
  private static capturingTokens: Map<string, number> = new Map<string, number>();
  private static captureSeq: number = 0;
  private static pixelMapRefs: Map<image.PixelMap, number> = new Map<image.PixelMap, number>();
  private static delayedReleases: Set<image.PixelMap> = new Set<image.PixelMap>();

  private static doNativeRelease(pm: image.PixelMap, delayed: boolean): void {
    if (delayed) {
      setTimeout(() => { try { pm.release().catch(() => {}); } catch (_e) {} }, 300);
      return;
    }
    try { pm.release().catch(() => {}); } catch (_e) {}
  }

  public static retainPixelMap(pm: image.PixelMap | undefined): void {
    if (!pm) { return; }
    TabPreviewCache.pixelMapRefs.set(pm, (TabPreviewCache.pixelMapRefs.get(pm) ?? 0) + 1);
  }

  public static releasePixelMap(pm: image.PixelMap | undefined, delayed: boolean = false): void {
    if (!pm) { return; }
    const cur = TabPreviewCache.pixelMapRefs.get(pm) ?? 0;
    if (cur > 1) {
      TabPreviewCache.pixelMapRefs.set(pm, cur - 1);
      if (delayed) {
        TabPreviewCache.delayedReleases.add(pm);
      }
      return;
    }
    TabPreviewCache.pixelMapRefs.delete(pm);
    const shouldDelay = delayed || TabPreviewCache.delayedReleases.has(pm);
    TabPreviewCache.delayedReleases.delete(pm);
    TabPreviewCache.doNativeRelease(pm, shouldDelay);
  }

  private static clearCapturing(tabId: string): void {
    TabPreviewCache.capturing.delete(tabId);
    TabPreviewCache.capturingTokens.delete(tabId);
    const tid = TabPreviewCache.capturingTimers.get(tabId);
    if (tid !== undefined) {
      clearTimeout(tid);
      TabPreviewCache.capturingTimers.delete(tabId);
    }
  }

  private static cleanupTabMetaIfEmpty(tabId: string): void {
    if (TabPreviewCache.previews.has(tabId) || TabPreviewCache.favicons.has(tabId)) {
      TabPreviewCache.revisions.set(tabId, (TabPreviewCache.revisions.get(tabId) ?? 0) + 1);
    } else {
      TabPreviewCache.revisions.delete(tabId);
      TabPreviewCache.timestamps.delete(tabId);
      TabPreviewCache.faviconTimestamps.delete(tabId);
    }
  }

  public static getPreview(tabId: string): image.PixelMap | null {
    return TabPreviewCache.previews.get(tabId) ?? null;
  }

  public static hasPreview(tabId: string): boolean {
    return TabPreviewCache.previews.has(tabId);
  }

  public static setPreview(tabId: string, pm: image.PixelMap, activeTabId: string): void {
    const prev = TabPreviewCache.previews.get(tabId);
    if (prev !== pm) {
      TabPreviewCache.retainPixelMap(pm);
    }
    TabPreviewCache.previews.set(tabId, pm);
    TabPreviewCache.timestamps.set(tabId, Date.now());
    TabPreviewCache.revisions.set(tabId, (TabPreviewCache.revisions.get(tabId) ?? 0) + 1);
    if (prev && prev !== pm) {
      TabPreviewCache.releasePixelMap(prev, true);
    }
    TabPreviewCache.prune(activeTabId);
  }

  public static getFavicon(tabId: string): image.PixelMap | null {
    return TabPreviewCache.favicons.get(tabId) ?? null;
  }

  public static setFavicon(tabId: string, pm: image.PixelMap, activeTabId: string = ''): void {
    const prev = TabPreviewCache.favicons.get(tabId);
    if (prev !== pm) {
      TabPreviewCache.retainPixelMap(pm);
    }
    TabPreviewCache.favicons.set(tabId, pm);
    TabPreviewCache.faviconTimestamps.set(tabId, Date.now());
    TabPreviewCache.revisions.set(tabId, (TabPreviewCache.revisions.get(tabId) ?? 0) + 1);
    if (prev && prev !== pm) {
      TabPreviewCache.releasePixelMap(prev, true);
    }
    TabPreviewCache.pruneFavicons(activeTabId.length > 0 ? activeTabId : tabId);
  }

  public static clearFavicon(tabId: string): void {
    const fav = TabPreviewCache.favicons.get(tabId);
    TabPreviewCache.faviconTimestamps.delete(tabId);
    if (fav) {
      TabPreviewCache.favicons.delete(tabId);
      TabPreviewCache.releasePixelMap(fav, true);
      TabPreviewCache.cleanupTabMetaIfEmpty(tabId);
    }
  }

  public static getRevision(tabId: string): number {
    return TabPreviewCache.revisions.get(tabId) ?? 0;
  }

  public static touch(tabId: string): void {
    const now = Date.now();
    if (TabPreviewCache.previews.has(tabId)) {
      TabPreviewCache.timestamps.set(tabId, now);
    }
    if (TabPreviewCache.favicons.has(tabId)) {
      TabPreviewCache.faviconTimestamps.set(tabId, now);
    }
  }

  public static removeTab(tabId: string): void {
    const prev = TabPreviewCache.previews.get(tabId);
    if (prev) {
      TabPreviewCache.previews.delete(tabId);
      TabPreviewCache.releasePixelMap(prev);
    }
    const fav = TabPreviewCache.favicons.get(tabId);
    if (fav) {
      TabPreviewCache.favicons.delete(tabId);
      TabPreviewCache.releasePixelMap(fav);
    }
    TabPreviewCache.revisions.delete(tabId);
    TabPreviewCache.timestamps.delete(tabId);
    TabPreviewCache.faviconTimestamps.delete(tabId);
    TabPreviewCache.clearCapturing(tabId);
  }

  public static clearAll(): void {
    TabPreviewCache.previews.forEach((pm: image.PixelMap) => TabPreviewCache.releasePixelMap(pm));
    TabPreviewCache.favicons.forEach((pm: image.PixelMap) => TabPreviewCache.releasePixelMap(pm));
    TabPreviewCache.capturingTimers.forEach((tid: number) => { clearTimeout(tid); });
    TabPreviewCache.previews.clear();
    TabPreviewCache.favicons.clear();
    TabPreviewCache.revisions.clear();
    TabPreviewCache.timestamps.clear();
    TabPreviewCache.faviconTimestamps.clear();
    TabPreviewCache.capturing.clear();
    TabPreviewCache.capturingTimers.clear();
    TabPreviewCache.capturingTokens.clear();
  }

  public static captureFromWeb(
    tabId: string,
    url: string,
    webCtrl: webview.WebviewController,
    uiContext: UIContext | null,
    containerWidthVp: number,
    containerHeightVp: number,
    onSaved: () => void,
    activeTabId: string = tabId
  ): void {
    if (!tabId || !url || url.length === 0 || TabPreviewCache.capturing.has(tabId)) { return; }
    const token = ++TabPreviewCache.captureSeq;
    TabPreviewCache.capturing.add(tabId);
    TabPreviewCache.capturingTokens.set(tabId, token);
    const tid = setTimeout(() => {
      if (TabPreviewCache.capturingTokens.get(tabId) === token) {
        TabPreviewCache.clearCapturing(tabId);
      }
    }, TabPreviewCache.CAPTURE_TIMEOUT_MS);
    TabPreviewCache.capturingTimers.set(tabId, tid);

    const commit = (pm: image.PixelMap): void => {
      if (TabPreviewCache.capturingTokens.get(tabId) !== token) {
        TabPreviewCache.releasePixelMap(pm);
        return;
      }
      TabPreviewCache.clearCapturing(tabId);
      TabPreviewCache.setPreview(tabId, pm, activeTabId);
      hilog.info(0x0001, 'MollyPreview', 'Preview committed for %{public}s (rev=%{public}d)', tabId, TabPreviewCache.getRevision(tabId));
      onSaved();
    };

    const fallback = (): void => {
      if (uiContext === null || TabPreviewCache.capturingTokens.get(tabId) !== token) {
        if (TabPreviewCache.capturingTokens.get(tabId) === token) {
          TabPreviewCache.clearCapturing(tabId);
        }
        return;
      }
      try {
        uiContext.getComponentSnapshot().get(`molly_web_${tabId}`, { scale: 0.35, waitUntilRenderFinished: false })
          .then((pm: image.PixelMap) => { commit(pm); })
          .catch(() => {
            if (TabPreviewCache.capturingTokens.get(tabId) === token) {
              TabPreviewCache.clearCapturing(tabId);
            }
          });
      } catch (_e) {
        if (TabPreviewCache.capturingTokens.get(tabId) === token) {
          TabPreviewCache.clearCapturing(tabId);
        }
      }
    };

    const wVp = Math.max(320, Math.round(containerWidthVp));
    const hVp = Math.max(320, Math.round(containerHeightVp > 0 ? containerHeightVp : wVp * 1.15));
    try {
      webCtrl.webPageSnapshot(
        { id: `snap_${tabId}_${Date.now()}`, size: { width: wVp, height: hVp } },
        (err, res) => {
          if (TabPreviewCache.capturingTokens.get(tabId) !== token) {
            if (res && res.imagePixelMap) { TabPreviewCache.releasePixelMap(res.imagePixelMap); }
            return;
          }
          if ((!err || !err.code) && res && res.status && res.imagePixelMap) {
            const pm = res.imagePixelMap;
            pm.scale(0.45, 0.45).then(() => { commit(pm); }).catch(() => { commit(pm); });
          } else {
            hilog.warn(0x0001, 'MollyPreview', 'webPageSnapshot fallback for %{public}s: %{public}s', tabId, err ? String(err.code) : 'status=false');
            fallback();
          }
        }
      );
    } catch (_e) {
      fallback();
    }
  }

  private static prune(activeTabId: string): void {
    if (TabPreviewCache.previews.size <= TabPreviewCache.MAX_PREVIEWS) { return; }
    const entries: Array<[string, number]> = [];
    TabPreviewCache.previews.forEach((_pm: image.PixelMap, id: string) => {
      entries.push([id, TabPreviewCache.timestamps.get(id) ?? 0]);
    });
    entries.sort((a: [string, number], b: [string, number]) => a[1] - b[1]);
    let excess = entries.length - TabPreviewCache.MAX_PREVIEWS;
    for (let i = 0; i < entries.length && excess > 0; i++) {
      const id = entries[i][0];
      if (id === activeTabId) { continue; }
      const old = TabPreviewCache.previews.get(id);
      TabPreviewCache.previews.delete(id);
      TabPreviewCache.timestamps.delete(id);
      TabPreviewCache.cleanupTabMetaIfEmpty(id);
      TabPreviewCache.releasePixelMap(old, true);
      excess--;
    }
  }

  private static pruneFavicons(activeTabId: string): void {
    if (TabPreviewCache.favicons.size <= TabPreviewCache.MAX_FAVICONS) { return; }
    const entries: Array<[string, number]> = [];
    TabPreviewCache.favicons.forEach((_pm: image.PixelMap, id: string) => {
      entries.push([id, TabPreviewCache.faviconTimestamps.get(id) ?? 0]);
    });
    entries.sort((a: [string, number], b: [string, number]) => a[1] - b[1]);
    let excess = entries.length - TabPreviewCache.MAX_FAVICONS;
    for (let i = 0; i < entries.length && excess > 0; i++) {
      const id = entries[i][0];
      if (id === activeTabId) { continue; }
      const old = TabPreviewCache.favicons.get(id);
      TabPreviewCache.favicons.delete(id);
      TabPreviewCache.faviconTimestamps.delete(id);
      TabPreviewCache.cleanupTabMetaIfEmpty(id);
      TabPreviewCache.releasePixelMap(old, true);
      excess--;
    }
  }
}
