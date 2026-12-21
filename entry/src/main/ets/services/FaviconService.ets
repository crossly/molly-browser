import { image } from '@kit.ImageKit';
import { fileIo } from '@kit.CoreFileKit';
import { UrlHelper } from '../engine/UrlHelper';
import { TabPreviewCache } from './TabPreviewCache';

export class FaviconService {
  private static readonly MAX_FILES: number = 160;
  private static readonly REV_KEY: string = 'faviconRevision';
  private static cacheDir: string = '';
  private static diskKeys: Set<string> = new Set<string>();
  private static savingKeys: Set<string> = new Set<string>();
  private static failedUrls: Set<string> = new Set<string>();
  private static hydrated: boolean = false;

  public static init(baseFilesDir: string): void {
    if (FaviconService.hydrated || !baseFilesDir || baseFilesDir.length === 0) { return; }
    FaviconService.hydrated = true;
    FaviconService.cacheDir = `${baseFilesDir}/favicons`;
    AppStorage.setOrCreate<number>(FaviconService.REV_KEY, 0);
    fileIo.listFile(FaviconService.cacheDir).then((names: string[]) => {
      let added = 0;
      for (let i = 0; i < names.length; i++) {
        const n = names[i];
        if (n.endsWith('.png')) {
          const key = n.substring(0, n.length - 4);
          if (!FaviconService.diskKeys.has(key)) { FaviconService.diskKeys.add(key); added++; }
        }
      }
      if (added > 0) { FaviconService.bumpRevision(); }
    }).catch(() => { fileIo.mkdir(FaviconService.cacheDir, true).catch(() => {}); });
  }

  public static hostKey(url: string): string {
    const host = UrlHelper.formatDisplayHost(url).toLowerCase();
    if (host.length === 0) { return ''; }
    let hash = 2166136261;
    for (let i = 0; i < host.length; i++) { hash ^= host.charCodeAt(i); hash = (hash * 16777619) >>> 0; }
    return `${host.replace(/[^a-z0-9]/g, '_').substring(0, 24)}_${hash.toString(16)}`;
  }

  public static getDiskUri(url: string): string {
    if (FaviconService.cacheDir.length === 0) { return ''; }
    const key = FaviconService.hostKey(url);
    return (key.length > 0 && FaviconService.diskKeys.has(key)) ? `file://${FaviconService.cacheDir}/${key}.png` : '';
  }

  public static getRemoteCandidateUrls(url: string): string[] {
    if (!url || (!url.startsWith('http://') && !url.startsWith('https://'))) { return []; }
    const schemeEnd = url.indexOf('://'); if (schemeEnd < 0) { return []; }
    const scheme = url.substring(0, schemeEnd);
    const rest = url.substring(schemeEnd + 3);
    let end = rest.length;
    const s = rest.indexOf('/'); if (s >= 0 && s < end) { end = s; }
    const q = rest.indexOf('?'); if (q >= 0 && q < end) { end = q; }
    const h = rest.indexOf('#'); if (h >= 0 && h < end) { end = h; }
    const authority = end < rest.length ? rest.substring(0, end) : rest;
    if (authority.length === 0) { return []; }

    const candidates: string[] = [];
    const primary = `${scheme}://${authority}/favicon.ico`;
    if (!FaviconService.failedUrls.has(primary)) { candidates.push(primary); }
    if (authority.toLowerCase().startsWith('m.') && authority.length > 4) {
      const desktopFallback = `${scheme}://www.${authority.substring(2)}/favicon.ico`;
      if (!FaviconService.failedUrls.has(desktopFallback)) { candidates.push(desktopFallback); }
    }
    return candidates;
  }

  public static markRemoteFailed(remoteUrl: string): void {
    if (!remoteUrl || remoteUrl.length === 0) { return; }
    if (FaviconService.failedUrls.size > 256) { FaviconService.failedUrls.clear(); }
    FaviconService.failedUrls.add(remoteUrl);
  }

  public static saveFromPixelMap(url: string, pm: image.PixelMap | undefined): void {
    if (!pm || FaviconService.cacheDir.length === 0 || !url || (!url.startsWith('http://') && !url.startsWith('https://'))) { return; }
    const key = FaviconService.hostKey(url);
    if (key.length === 0 || FaviconService.diskKeys.has(key) || FaviconService.savingKeys.has(key)) { return; }
    FaviconService.savingKeys.add(key);
    TabPreviewCache.retainPixelMap(pm);

    const tmpPath = `${FaviconService.cacheDir}/${key}.tmp`;
    const finalPath = `${FaviconService.cacheDir}/${key}.png`;
    let file: fileIo.File | null = null;
    let packer: image.ImagePacker | null = null;
    let released = false;
    const cleanup = (): void => {
      if (packer !== null) { const p = packer; packer = null; try { p.release().catch(() => {}); } catch (_e) {} }
      if (file !== null) { try { fileIo.closeSync(file.fd); } catch (_e) {} file = null; }
      FaviconService.savingKeys.delete(key);
      if (!released) {
        released = true;
        TabPreviewCache.releasePixelMap(pm);
      }
    };
    try {
      if (!FaviconService.exists(FaviconService.cacheDir)) { fileIo.mkdirSync(FaviconService.cacheDir, true); }
      file = fileIo.openSync(tmpPath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      packer = image.createImagePacker();
      packer.packToFile(pm, file.fd, { format: 'image/png', quality: 90 }).then(() => {
        cleanup();
        try { fileIo.renameSync(tmpPath, finalPath); } catch (_e) {}
        const isNew = !FaviconService.diskKeys.has(key);
        FaviconService.diskKeys.add(key); FaviconService.pruneIfNeeded();
        if (isNew) { FaviconService.bumpRevision(); }
      }).catch(() => {
        cleanup();
        try { fileIo.unlinkSync(tmpPath); } catch (_e) {}
      }).finally(() => {
        cleanup();
      });
    } catch (_e) { cleanup(); }
  }

  private static bumpRevision(): void {
    AppStorage.setOrCreate<number>(FaviconService.REV_KEY, (AppStorage.get<number>(FaviconService.REV_KEY) ?? 0) + 1);
  }
  private static pruneIfNeeded(): void {
    if (FaviconService.diskKeys.size <= FaviconService.MAX_FILES) { return; }
    const iter = FaviconService.diskKeys.values();
    let excess = FaviconService.diskKeys.size - FaviconService.MAX_FILES;
    while (excess > 0) {
      const next = iter.next(); if (next.done) { break; }
      FaviconService.diskKeys.delete(next.value);
      try { fileIo.unlinkSync(`${FaviconService.cacheDir}/${next.value}.png`); } catch (_e) {}
      excess--;
    }
  }
  private static exists(path: string): boolean { try { return fileIo.accessSync(path); } catch (_e) { return false; } }
}
