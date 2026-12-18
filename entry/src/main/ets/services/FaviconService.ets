import { image } from '@kit.ImageKit';
import { fileIo } from '@kit.CoreFileKit';
import { UrlHelper } from '../engine/UrlHelper';

// Persistent per-host Favicon cache:
// 1) Saves real ArkWeb onFaviconReceived PixelMaps to `<filesDir>/favicons/<key>.png` (atomic write, works offline)
// 2) Keeps an O(1) in-memory Set of cached keys so list scrolling does zero synchronous disk I/O
// 3) Provides clean origin `/favicon.ico` fallback + `m.` -> `www.` secondary fallback + negative cache for failed hosts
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
    try {
      if (!FaviconService.exists(FaviconService.cacheDir)) {
        fileIo.mkdirSync(FaviconService.cacheDir, true);
      }
      const names = fileIo.listFileSync(FaviconService.cacheDir);
      for (let i = 0; i < names.length; i++) {
        const n = names[i];
        if (n.endsWith('.png')) {
          FaviconService.diskKeys.add(n.substring(0, n.length - 4));
        }
      }
    } catch (_e) {}
  }

  public static hostKey(url: string): string {
    const host = UrlHelper.formatDisplayHost(url).toLowerCase();
    if (host.length === 0) { return ''; }
    let hash = 2166136261;
    for (let i = 0; i < host.length; i++) {
      hash ^= host.charCodeAt(i);
      hash = (hash * 16777619) >>> 0;
    }
    const clean = host.replace(/[^a-z0-9]/g, '_').substring(0, 24);
    return `${clean}_${hash.toString(16)}`;
  }

  public static getDiskUri(url: string): string {
    if (FaviconService.cacheDir.length === 0) { return ''; }
    const key = FaviconService.hostKey(url);
    if (key.length === 0 || !FaviconService.diskKeys.has(key)) { return ''; }
    return `file://${FaviconService.cacheDir}/${key}.png`;
  }

  public static getRemoteCandidateUrls(url: string): string[] {
    if (!url || (!url.startsWith('http://') && !url.startsWith('https://'))) { return []; }
    const schemeEnd = url.indexOf('://');
    if (schemeEnd < 0) { return []; }
    const scheme = url.substring(0, schemeEnd);
    const rest = url.substring(schemeEnd + 3);
    const slash = rest.indexOf('/');
    const authority = slash > 0 ? rest.substring(0, slash) : rest;
    if (authority.length === 0) { return []; }

    const candidates: string[] = [];
    const primary = `${scheme}://${authority}/favicon.ico`;
    if (!FaviconService.failedUrls.has(primary)) { candidates.push(primary); }
    const lowerAuth = authority.toLowerCase();
    if (lowerAuth.startsWith('m.') && lowerAuth.length > 4) {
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
    if (!pm || FaviconService.cacheDir.length === 0) { return; }
    if (!url || (!url.startsWith('http://') && !url.startsWith('https://'))) { return; }
    const key = FaviconService.hostKey(url);
    if (key.length === 0 || FaviconService.savingKeys.has(key)) { return; }
    FaviconService.savingKeys.add(key);

    const tmpPath = `${FaviconService.cacheDir}/${key}.tmp`;
    const finalPath = `${FaviconService.cacheDir}/${key}.png`;
    let file: fileIo.File | null = null;
    try {
      if (!FaviconService.exists(FaviconService.cacheDir)) { fileIo.mkdirSync(FaviconService.cacheDir, true); }
      file = fileIo.openSync(tmpPath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      const packer = image.createImagePacker();
      packer.packToFile(pm, file.fd, { format: 'image/png', quality: 90 }).then(() => {
        try { if (file !== null) { fileIo.closeSync(file.fd); file = null; } } catch (_e) {}
        try { fileIo.renameSync(tmpPath, finalPath); } catch (_e) {}
        FaviconService.savingKeys.delete(key);
        const isNew = !FaviconService.diskKeys.has(key);
        FaviconService.diskKeys.add(key);
        FaviconService.pruneIfNeeded();
        if (isNew) { FaviconService.bumpRevision(); }
      }).catch(() => {
        try { if (file !== null) { fileIo.closeSync(file.fd); } } catch (_e) {}
        try { fileIo.unlinkSync(tmpPath); } catch (_e) {}
        FaviconService.savingKeys.delete(key);
      });
    } catch (_e) {
      try { if (file !== null) { fileIo.closeSync(file.fd); } } catch (_err) {}
      FaviconService.savingKeys.delete(key);
    }
  }

  private static bumpRevision(): void {
    const cur = AppStorage.get<number>(FaviconService.REV_KEY) ?? 0;
    AppStorage.setOrCreate<number>(FaviconService.REV_KEY, cur + 1);
  }

  private static pruneIfNeeded(): void {
    if (FaviconService.diskKeys.size <= FaviconService.MAX_FILES) { return; }
    const iter = FaviconService.diskKeys.values();
    let excess = FaviconService.diskKeys.size - FaviconService.MAX_FILES;
    while (excess > 0) {
      const next = iter.next();
      if (next.done) { break; }
      const k = next.value;
      FaviconService.diskKeys.delete(k);
      try { fileIo.unlinkSync(`${FaviconService.cacheDir}/${k}.png`); } catch (_e) {}
      excess--;
    }
  }

  private static exists(path: string): boolean {
    try { return fileIo.accessSync(path); } catch (_e) { return false; }
  }
}
