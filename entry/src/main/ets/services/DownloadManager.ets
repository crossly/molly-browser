import { webview } from '@kit.ArkWeb';
import { fileIo } from '@kit.CoreFileKit';

export type DownloadState = 'downloading' | 'paused' | 'completed' | 'failed' | 'canceled';
export type DownloadStateListener = (records: DownloadRecord[]) => void;

export interface DownloadRecord {
  id: string; guid: string; fileName: string; url: string; mimeType: string; savePath: string;
  totalBytes: number; receivedBytes: number; percent: number; speedBytesPerSec: number; state: DownloadState; createdAt: number;
}

const MAX_FILENAME_LENGTH = 120;
const PROGRESS_THROTTLE_MS = 200;
const MIME_EXTS: string[][] = [
  ['pdf', 'pdf'], ['zip', 'zip'], ['png', 'png'], ['jpeg', 'jpg'], ['jpg', 'jpg'], ['webp', 'webp'],
  ['mp4', 'mp4'], ['mpeg', 'mp3'], ['mp3', 'mp3'], ['json', 'json'], ['html', 'html'], ['text/plain', 'txt']
];

export function formatBytes(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes < 0) return '0 B';
  if (bytes < 1024) return `${Math.round(bytes)} B`;
  const kb = bytes / 1024;
  if (kb < 1024) return `${kb < 10 ? kb.toFixed(1) : Math.round(kb)} KB`;
  const mb = kb / 1024;
  return mb < 1024 ? `${mb < 100 ? mb.toFixed(1) : Math.round(mb)} MB` : `${(mb / 1024).toFixed(2)} GB`;
}
export function formatSpeed(bytesPerSec: number): string {
  if (!Number.isFinite(bytesPerSec) || bytesPerSec <= 0) return '0 KB/s';
  if (bytesPerSec < 1024) return `${Math.round(bytesPerSec)} B/s`;
  const kb = bytesPerSec / 1024;
  return kb < 1024 ? `${kb < 10 ? kb.toFixed(1) : Math.round(kb)} KB/s` : `${(kb / 1024).toFixed(1)} MB/s`;
}
export function getFileExtension(fileName: string): string {
  const t = fileName.trim(); const dot = t.lastIndexOf('.');
  if (dot <= 0 || dot >= t.length - 1) return 'FILE';
  const ext = t.substring(dot + 1).toUpperCase();
  return ext.length > 5 ? ext.substring(0, 5) : ext;
}

export class DownloadManager {
  private delegate: webview.WebDownloadDelegate | null = null;
  private activeItems: Map<string, webview.WebDownloadItem> = new Map<string, webview.WebDownloadItem>();
  private lastNotifyAt: Map<string, number> = new Map<string, number>();
  private records: DownloadRecord[] = [];
  private downloadDir: string = '';
  private listener: DownloadStateListener | null = null;
  private managerDelegateBound: boolean = false;

  public static formatBytes(bytes: number): string { return formatBytes(bytes); }
  public static formatSpeed(bytesPerSec: number): string { return formatSpeed(bytesPerSec); }
  public static extractFileName(suggestedFileName: string, url: string, mimeType: string = ''): string {
    const s = DownloadManager.sanitize(suggestedFileName);
    if (s.length > 0) return s;
    const u = DownloadManager.fromUrl(url);
    if (u.length > 0) return u;
    const ext = DownloadManager.extFromMime(mimeType);
    return ext.length > 0 ? `download_${Date.now()}.${ext}` : `download_${Date.now()}`;
  }

  public attachToController(controller: webview.WebviewController, downloadDir: string, onStateChange: DownloadStateListener): void {
    let dir = downloadDir.trim();
    while (dir.length > 1 && dir.endsWith('/')) dir = dir.substring(0, dir.length - 1);
    this.downloadDir = dir; this.listener = onStateChange; this.ensureDir(dir);
    if (this.delegate === null) {
      const d = new webview.WebDownloadDelegate();
      d.onBeforeDownload((item: webview.WebDownloadItem) => { this.onBefore(item); });
      d.onDownloadUpdated((item: webview.WebDownloadItem) => { this.onUpdate(item); });
      d.onDownloadFinish((item: webview.WebDownloadItem) => { this.onFinish(item); });
      d.onDownloadFailed((item: webview.WebDownloadItem) => { this.onFailed(item); });
      this.delegate = d;
    }
    try { controller.setDownloadDelegate(this.delegate); } catch (_err) {}
    if (!this.managerDelegateBound) { try { webview.WebDownloadManager.setDownloadDelegate(this.delegate); this.managerDelegateBound = true; } catch (_err) {} }
  }

  public getRecords(): DownloadRecord[] { return this.records.map((r: DownloadRecord): DownloadRecord => DownloadManager.clone(r)); }
  public getActiveCount(): number { return this.records.filter((r: DownloadRecord): boolean => r.state === 'downloading').length; }
  public pause(guid: string): boolean {
    const item = this.activeItems.get(guid);
    if (item === undefined) return false;
    try { item.pause(); this.patch(guid, 'paused', 0); this.notify(guid, true); return true; } catch (_err) { return false; }
  }
  public resume(guid: string): boolean {
    const item = this.activeItems.get(guid); const rec = this.find(guid);
    if (item === undefined || rec === null) return false;
    try {
      if (rec.state === 'paused') item.resume();
      else if (rec.state === 'failed' || rec.state === 'canceled') webview.WebDownloadManager.resumeDownload(item);
      else return false;
      this.patch(guid, 'downloading', rec.speedBytesPerSec); this.notify(guid, true); return true;
    } catch (_err) { return false; }
  }
  public cancel(guid: string): boolean {
    const item = this.activeItems.get(guid);
    if (item !== undefined) { try { item.cancel(); } catch (_err) {} }
    if (this.find(guid) === null) return false;
    this.patch(guid, 'canceled', 0); this.lastNotifyAt.delete(guid); this.emit(); return true;
  }
  public removeRecord(guid: string): void {
    const rec = this.find(guid); const item = this.activeItems.get(guid);
    if (rec !== null && item !== undefined && (rec.state === 'downloading' || rec.state === 'paused')) { try { item.cancel(); } catch (_err) {} }
    this.activeItems.delete(guid); this.lastNotifyAt.delete(guid);
    this.records = this.records.filter((r: DownloadRecord): boolean => r.guid !== guid); this.emit();
  }
  public clearCompleted(): void {
    this.records = this.records.filter((r: DownloadRecord): boolean => {
      if (r.state === 'downloading' || r.state === 'paused') return true;
      this.activeItems.delete(r.guid); this.lastNotifyAt.delete(r.guid); return false;
    });
    this.emit();
  }

  private onBefore(item: webview.WebDownloadItem): void {
    const guid = item.getGuid(); this.ensureDir(this.downloadDir);
    const savePath = this.uniquePath(this.downloadDir, DownloadManager.extractFileName(item.getSuggestedFileName(), item.getUrl(), item.getMimeType()));
    this.activeItems.set(guid, item);
    const rec = this.ensureRecord(item, 'downloading', savePath);
    rec.fileName = DownloadManager.basename(savePath); rec.savePath = savePath; rec.state = 'downloading'; rec.speedBytesPerSec = 0;
    rec.percent = DownloadManager.pct(item.getPercentComplete(), rec.receivedBytes, rec.totalBytes);
    try { item.start(savePath); } catch (_err) { this.patch(guid, 'failed', 0); }
    this.notify(guid, true);
  }
  private onUpdate(item: webview.WebDownloadItem): void {
    const guid = item.getGuid(); this.activeItems.set(guid, item);
    const existing = this.find(guid); const prev: DownloadState | null = existing !== null ? existing.state : null;
    const state = DownloadManager.mapState(item.getState(), prev ?? 'downloading');
    const rec = existing ?? this.ensureRecord(item, state, item.getFullPath());
    const total = item.getTotalBytes(); const recv = item.getReceivedBytes();
    if (total > 0) rec.totalBytes = total;
    if (recv >= 0) rec.receivedBytes = recv;
    rec.percent = DownloadManager.pct(item.getPercentComplete(), recv, total);
    rec.speedBytesPerSec = state === 'downloading' && item.getCurrentSpeed() > 0 ? item.getCurrentSpeed() : 0;
    rec.state = state; if (item.getFullPath().length > 0) rec.savePath = item.getFullPath();
    this.notify(guid, prev !== state || rec.percent === 100);
  }
  private onFinish(item: webview.WebDownloadItem): void {
    const guid = item.getGuid(); const rec = this.ensureRecord(item, 'completed', item.getFullPath());
    const size = item.getTotalBytes() > 0 ? item.getTotalBytes() : Math.max(0, item.getReceivedBytes());
    if (size > 0) { rec.totalBytes = size; rec.receivedBytes = size; }
    rec.percent = 100; rec.speedBytesPerSec = 0; rec.state = 'completed';
    if (item.getFullPath().length > 0) rec.savePath = item.getFullPath();
    this.activeItems.delete(guid); this.lastNotifyAt.delete(guid); this.emit();
  }
  private onFailed(item: webview.WebDownloadItem): void {
    const guid = item.getGuid();
    const next: DownloadState = (item.getState() === webview.WebDownloadState.CANCELED || item.getLastErrorCode() === webview.WebDownloadErrorCode.USER_CANCELED) ? 'canceled' : 'failed';
    this.activeItems.set(guid, item);
    const rec = this.ensureRecord(item, next, item.getFullPath());
    rec.state = next; rec.speedBytesPerSec = 0;
    if (item.getReceivedBytes() >= 0) rec.receivedBytes = item.getReceivedBytes();
    this.lastNotifyAt.delete(guid); this.emit();
  }
  private ensureRecord(item: webview.WebDownloadItem, state: DownloadState, path: string): DownloadRecord {
    const guid = item.getGuid(); const found = this.find(guid);
    if (found !== null) return found;
    const name = path.length > 0 ? DownloadManager.basename(path) : DownloadManager.extractFileName(item.getSuggestedFileName(), item.getUrl(), item.getMimeType());
    const rec: DownloadRecord = { id: guid, guid: guid, fileName: name, url: item.getUrl(), mimeType: item.getMimeType(), savePath: path,
      totalBytes: Math.max(0, item.getTotalBytes()), receivedBytes: Math.max(0, item.getReceivedBytes()), percent: 0, speedBytesPerSec: 0, state: state, createdAt: Date.now() };
    this.records.unshift(rec); return rec;
  }

  private find(guid: string): DownloadRecord | null { return this.records.find((r: DownloadRecord): boolean => r.guid === guid) ?? null; }
  private patch(guid: string, state: DownloadState, speed: number): void { const r = this.find(guid); if (r !== null) { r.state = state; r.speedBytesPerSec = speed; } }
  private emit(): void { if (this.listener !== null) this.listener(this.getRecords()); }
  private notify(guid: string, force: boolean): void {
    const now = Date.now(); if (force || now - (this.lastNotifyAt.get(guid) ?? 0) >= PROGRESS_THROTTLE_MS) { this.lastNotifyAt.set(guid, now); this.emit(); }
  }
  private ensureDir(dir: string): void { if (dir.length > 0) { try { if (!fileIo.accessSync(dir)) fileIo.mkdirSync(dir, true); } catch (_err) { try { fileIo.mkdirSync(dir, true); } catch (_e) {} } } }
  private uniquePath(dir: string, name: string): string {
    const base = dir.length > 0 ? dir : '/tmp';
    if (!this.exists(`${base}/${name}`)) return `${base}/${name}`;
    const dot = name.lastIndexOf('.'); const stem = dot > 0 ? name.substring(0, dot) : name; const ext = dot > 0 ? name.substring(dot) : '';
    for (let i = 1; i <= 99; i++) if (!this.exists(`${base}/${stem} (${i})${ext}`)) return `${base}/${stem} (${i})${ext}`;
    return `${base}/${stem}_${Date.now()}${ext}`;
  }
  private exists(p: string): boolean { try { return fileIo.accessSync(p); } catch (_err) { return false; } }
  private static basename(p: string): string { const i = p.lastIndexOf('/'); return (i >= 0 && i < p.length - 1) ? p.substring(i + 1) : p; }
  private static pct(raw: number, recv: number, total: number): number { return (raw >= 0 && raw <= 100) ? Math.round(raw) : ((total > 0 && recv >= 0) ? Math.max(0, Math.min(100, Math.round((recv / total) * 100))) : 0); }
  private static mapState(s: webview.WebDownloadState, fb: DownloadState): DownloadState {
    if (s === webview.WebDownloadState.IN_PROGRESS || s === webview.WebDownloadState.PENDING) return 'downloading';
    return s === webview.WebDownloadState.PAUSED ? 'paused' : (s === webview.WebDownloadState.COMPLETED ? 'completed' : (s === webview.WebDownloadState.CANCELED ? 'canceled' : (s === webview.WebDownloadState.INTERRUPTED ? 'failed' : fb)));
  }
  private static sanitize(raw: string): string {
    if (!raw || raw.trim().length === 0) return '';
    let n = raw.trim(); const slash = Math.max(n.lastIndexOf('/'), n.lastIndexOf('\\'));
    if (slash >= 0) n = n.substring(slash + 1);
    n = n.replace(/[<>:"/\\|?*\x00-\x1F]/g, '_').trim();
    while (n.startsWith('.')) n = n.substring(1);
    if (n.length > MAX_FILENAME_LENGTH) { const dot = n.lastIndexOf('.'); n = (dot > 0 && n.length - dot <= 12) ? n.substring(0, MAX_FILENAME_LENGTH - (n.length - dot)) + n.substring(dot) : n.substring(0, MAX_FILENAME_LENGTH); }
    return n;
  }
  private static fromUrl(url: string): string {
    if (!url || url.trim().length === 0) return '';
    let s = url.trim().split('#')[0].split('?')[0]; const scheme = s.indexOf('://');
    if (scheme >= 0) s = s.substring(scheme + 3);
    if (s.indexOf('/') < 0) return '';
    const seg = s.substring(s.lastIndexOf('/') + 1);
    if (seg.length === 0) return '';
    try { return DownloadManager.sanitize(decodeURIComponent(seg)); } catch (_err) { return DownloadManager.sanitize(seg); }
  }
  private static extFromMime(mime: string): string {
    const low = mime.trim().toLowerCase(); for (let i = 0; i < MIME_EXTS.length; i++) if (low.indexOf(MIME_EXTS[i][0]) >= 0) return MIME_EXTS[i][1]; return '';
  }
  private static clone(s: DownloadRecord): DownloadRecord {
    return { id: s.id, guid: s.guid, fileName: s.fileName, url: s.url, mimeType: s.mimeType, savePath: s.savePath,
      totalBytes: s.totalBytes, receivedBytes: s.receivedBytes, percent: s.percent, speedBytesPerSec: s.speedBytesPerSec, state: s.state, createdAt: s.createdAt };
  }
}
