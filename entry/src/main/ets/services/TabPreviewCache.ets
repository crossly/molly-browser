import { image } from '@kit.ImageKit';
import { webview } from '@kit.ArkWeb';
import { UIContext } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

// Holds native image.PixelMap handles outside ArkUI @Prop trees so ArkUI deep-copying
// never strips or invalidates native PixelMap handles, while enforcing strict LRU cleanup.
export class TabPreviewCache {
  private static readonly MAX_PREVIEWS: number = 16;
  private static previews: Map<string, image.PixelMap> = new Map<string, image.PixelMap>();
  private static favicons: Map<string, image.PixelMap> = new Map<string, image.PixelMap>();
  private static revisions: Map<string, number> = new Map<string, number>();
  private static timestamps: Map<string, number> = new Map<string, number>();
  private static capturing: Set<string> = new Set<string>();

  private static safeRelease(pm: image.PixelMap | undefined, delayed: boolean = false): void {
    if (!pm) { return; }
    if (delayed) {
      setTimeout(() => { try { pm.release().catch(() => {}); } catch (_e) {} }, 300);
      return;
    }
    try { pm.release().catch(() => {}); } catch (_e) {}
  }

  public static getPreview(tabId: string): image.PixelMap | null {
    return TabPreviewCache.previews.get(tabId) ?? null;
  }

  public static hasPreview(tabId: string): boolean {
    return TabPreviewCache.previews.has(tabId);
  }

  public static setPreview(tabId: string, pm: image.PixelMap, activeTabId: string): void {
    const prev = TabPreviewCache.previews.get(tabId);
    TabPreviewCache.previews.set(tabId, pm);
    TabPreviewCache.timestamps.set(tabId, Date.now());
    TabPreviewCache.revisions.set(tabId, (TabPreviewCache.revisions.get(tabId) ?? 0) + 1);
    if (prev && prev !== pm) {
      TabPreviewCache.safeRelease(prev, true);
    }
    TabPreviewCache.prune(activeTabId);
  }

  public static getFavicon(tabId: string): image.PixelMap | null {
    return TabPreviewCache.favicons.get(tabId) ?? null;
  }

  public static setFavicon(tabId: string, pm: image.PixelMap): void {
    const prev = TabPreviewCache.favicons.get(tabId);
    TabPreviewCache.favicons.set(tabId, pm);
    TabPreviewCache.revisions.set(tabId, (TabPreviewCache.revisions.get(tabId) ?? 0) + 1);
    if (prev && prev !== pm) {
      TabPreviewCache.safeRelease(prev, true);
    }
  }

  public static getRevision(tabId: string): number {
    return TabPreviewCache.revisions.get(tabId) ?? 0;
  }

  public static touch(tabId: string): void {
    if (TabPreviewCache.previews.has(tabId)) {
      TabPreviewCache.timestamps.set(tabId, Date.now());
    }
  }

  public static removeTab(tabId: string): void {
    const prev = TabPreviewCache.previews.get(tabId);
    if (prev) {
      TabPreviewCache.previews.delete(tabId);
      TabPreviewCache.safeRelease(prev);
    }
    const fav = TabPreviewCache.favicons.get(tabId);
    if (fav) {
      TabPreviewCache.favicons.delete(tabId);
      TabPreviewCache.safeRelease(fav);
    }
    TabPreviewCache.revisions.delete(tabId);
    TabPreviewCache.timestamps.delete(tabId);
    TabPreviewCache.capturing.delete(tabId);
  }

  public static clearAll(): void {
    TabPreviewCache.previews.forEach((pm: image.PixelMap) => TabPreviewCache.safeRelease(pm));
    TabPreviewCache.favicons.forEach((pm: image.PixelMap) => TabPreviewCache.safeRelease(pm));
    TabPreviewCache.previews.clear();
    TabPreviewCache.favicons.clear();
    TabPreviewCache.revisions.clear();
    TabPreviewCache.timestamps.clear();
    TabPreviewCache.capturing.clear();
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
    TabPreviewCache.capturing.add(tabId);

    const commit = (pm: image.PixelMap): void => {
      if (!TabPreviewCache.capturing.has(tabId)) {
        TabPreviewCache.safeRelease(pm);
        return;
      }
      TabPreviewCache.capturing.delete(tabId);
      TabPreviewCache.setPreview(tabId, pm, activeTabId);
      hilog.info(0x0001, 'MollyPreview', 'Preview committed for %{public}s (rev=%{public}d)', tabId, TabPreviewCache.getRevision(tabId));
      onSaved();
    };

    const fallback = (): void => {
      if (uiContext === null || !TabPreviewCache.capturing.has(tabId)) {
        TabPreviewCache.capturing.delete(tabId);
        return;
      }
      try {
        uiContext.getComponentSnapshot().get(`molly_web_${tabId}`, { scale: 0.35, waitUntilRenderFinished: false })
          .then((pm: image.PixelMap) => { commit(pm); })
          .catch(() => { TabPreviewCache.capturing.delete(tabId); });
      } catch (_e) {
        TabPreviewCache.capturing.delete(tabId);
      }
    };

    const wVp = Math.max(320, Math.round(containerWidthVp));
    const hVp = Math.max(320, Math.round(containerHeightVp > 0 ? containerHeightVp : wVp * 1.15));
    try {
      webCtrl.webPageSnapshot(
        { id: `snap_${tabId}_${Date.now()}`, size: { width: wVp, height: hVp } },
        (err, res) => {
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
      TabPreviewCache.revisions.set(id, (TabPreviewCache.revisions.get(id) ?? 0) + 1);
      TabPreviewCache.safeRelease(old, true);
      excess--;
    }
  }
}
