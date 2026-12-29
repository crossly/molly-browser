import { webview } from '@kit.ArkWeb';
import { http } from '@kit.NetworkKit';
import { fileIo, fileUri, picker } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { StorageService } from './StorageService';
import { DownloadNotificationService } from './DownloadNotificationService';
import { AppConfig } from '../model/AppConfig';
import { tr } from '../theme/I18n';

export type DownloadState = 'downloading' | 'paused' | 'completed' | 'failed' | 'canceled';
export type DownloadStateListener = (records: DownloadRecord[]) => void;
export type DownloadTabStartedListener = (tabId: string, url: string, fileName: string) => void;

interface ActiveStreamTask {
  req: http.HttpRequest | null;
  file: fileIo.File | null;
  canceled: boolean;
  paused: boolean;
  supportsRange: boolean;
  receivedBytes: number;
  headerCandidates: Array<Record<string, string>>;
  idleTimerId: number;
  writeChain: Promise<void>;
  writeFailed: boolean;
  fileOpened: boolean;
  flushBeforePause: (() => void) | null;
  runEpoch: number;
}

interface RawDownloadRecord {
  guid?: string; fileName?: string; url?: string; mimeType?: string; savePath?: string;
  totalBytes?: number; receivedBytes?: number; percent?: number; speedBytesPerSec?: number;
  state?: DownloadState; createdAt?: number;
  referer?: string; userAgent?: string; failReason?: string;
}

@Observed
export class DownloadRecord {
  guid: string = ''; fileName: string = ''; url: string = ''; mimeType: string = ''; savePath: string = '';
  totalBytes: number = 0; receivedBytes: number = 0; percent: number = 0; speedBytesPerSec: number = 0;
  state: DownloadState = 'downloading'; createdAt: number = 0;
  referer: string = ''; userAgent: string = ''; failReason: string = '';

  constructor(
    guid: string = '', fileName: string = '', url: string = '', mimeType: string = '', savePath: string = '',
    totalBytes: number = 0, receivedBytes: number = 0, percent: number = 0, speedBytesPerSec: number = 0,
    state: DownloadState = 'downloading', createdAt: number = Date.now(),
    referer: string = '', userAgent: string = '', failReason: string = ''
  ) {
    this.guid = guid; this.fileName = fileName; this.url = url; this.mimeType = mimeType; this.savePath = savePath;
    this.totalBytes = totalBytes; this.receivedBytes = receivedBytes; this.percent = percent;
    this.speedBytesPerSec = speedBytesPerSec; this.state = state; this.createdAt = createdAt;
    this.referer = referer; this.userAgent = userAgent; this.failReason = failReason;
  }
}

const MAX_FILENAME_LENGTH = 120;
const PROGRESS_THROTTLE_MS = 200;
const WRITE_BUFFER_BYTES = 256 * 1024;
const DEFER_PROBE_BYTES = 64 * 1024;
const STREAM_IDLE_TIMEOUT_MS = 30000;
const MIME_EXTS: string[][] = [
  ['pdf', 'pdf'], ['zip', 'zip'], ['png', 'png'], ['jpeg', 'jpg'], ['jpg', 'jpg'], ['webp', 'webp'],
  ['video/mp4', 'mp4'], ['video/webm', 'webm'], ['video/quicktime', 'mov'], ['video/x-matroska', 'mkv'],
  ['video/x-flv', 'flv'], ['audio/mp4', 'm4a'], ['audio/aac', 'aac'], ['audio/ogg', 'ogg'],
  ['audio/opus', 'opus'], ['audio/flac', 'flac'], ['audio/wav', 'wav'],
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
  private activeStreams: Map<string, ActiveStreamTask> = new Map<string, ActiveStreamTask>();
  private lastNotifyAt: Map<string, number> = new Map<string, number>();
  private records: DownloadRecord[] = [];
  private sandboxDir: string = '';
  private systemDownloadDir: string = '';
  private hostContext: common.UIAbilityContext | undefined = undefined;
  private listener: DownloadStateListener | null = null;
  private dirListener: ((isSystem: boolean, dir: string) => void) | null = null;
  private tabStartedListener: DownloadTabStartedListener | null = null;
  private managerDelegateBound: boolean = false;
  private hydrated: boolean = false;
  private authInFlight: Promise<string> | null = null;

  public static extractFileName(suggestedFileName: string, url: string, mimeType: string = ''): string {
    const s = DownloadManager.sanitize(suggestedFileName); if (s.length > 0) return s;
    const u = DownloadManager.fromUrl(url); if (u.length > 0) return u;
    const ext = DownloadManager.extFromMime(mimeType);
    return ext.length > 0 ? `download_${Date.now()}.${ext}` : `download_${Date.now()}`;
  }

  public static parseContentDispositionFileName(headerValue: string): string {
    if (!headerValue || headerValue.trim().length === 0) { return ''; }
    // RFC 5987 filename*=UTF-8''... takes precedence over legacy filename="..."
    const extMatch = /filename\*\s*=\s*(?:UTF-8|utf-8)?''([^;\r\n]+)/i.exec(headerValue);
    if (extMatch && extMatch[1]) {
      let raw = extMatch[1].trim();
      if ((raw.startsWith('"') && raw.endsWith('"')) || (raw.startsWith('\'') && raw.endsWith('\''))) {
        raw = raw.substring(1, raw.length - 1);
      }
      try {
        const decoded = DownloadManager.sanitize(decodeURIComponent(raw));
        if (decoded.length > 0) { return decoded; }
      } catch (_e) {
        const fallback = DownloadManager.sanitize(raw);
        if (fallback.length > 0) { return fallback; }
      }
    }
    const quotedMatch = /filename\s*=\s*"([^"\r\n]+)"/i.exec(headerValue);
    if (quotedMatch && quotedMatch[1]) {
      const cleaned = DownloadManager.sanitize(quotedMatch[1]);
      if (cleaned.length > 0) { return cleaned; }
    }
    const plainMatch = /filename\s*=\s*([^;\r\n]+)/i.exec(headerValue);
    if (plainMatch && plainMatch[1]) {
      let val = plainMatch[1].trim();
      if ((val.startsWith('"') && val.endsWith('"')) || (val.startsWith('\'') && val.endsWith('\''))) {
        val = val.substring(1, val.length - 1);
      }
      const cleaned = DownloadManager.sanitize(val);
      if (cleaned.length > 0) { return cleaned; }
    }
    return '';
  }

  public static resolveUniquePathWithChecker(dir: string, name: string, isTaken: (candidate: string) => boolean): string {
    const base = dir.length > 0 ? dir : '/tmp';
    const first = `${base}/${name}`;
    if (!isTaken(first)) { return first; }
    const dot = name.lastIndexOf('.');
    const stem = dot > 0 ? name.substring(0, dot) : name;
    const ext = dot > 0 ? name.substring(dot) : '';
    for (let i = 1; i <= 99; i++) {
      const cand = `${base}/${stem} (${i})${ext}`;
      if (!isTaken(cand)) { return cand; }
    }
    return `${base}/${stem}_${Date.now()}${ext}`;
  }

  private static extractOrigin(url: string): string {
    if (!url || (!url.startsWith('http://') && !url.startsWith('https://'))) { return ''; }
    const schemeEnd = url.indexOf('://');
    if (schemeEnd < 0) { return ''; }
    const slash = url.indexOf('/', schemeEnd + 3);
    return slash >= 0 ? url.substring(0, slash + 1) : `${url}/`;
  }

  private static buildPersistedHeaderCandidates(url: string, referer: string, userAgent: string): Array<Record<string, string>> {
    const refs: string[] = [];
    const seen: Set<string> = new Set<string>();
    const addRef = (r: string): void => {
      if (!seen.has(r)) { seen.add(r); refs.push(r); }
    };
    if (referer.length > 0) { addRef(referer); }
    addRef('');
    if (referer.length > 0) {
      const refOrigin = DownloadManager.extractOrigin(referer);
      if (refOrigin.length > 0) { addRef(refOrigin); }
    }
    const mediaOrigin = DownloadManager.extractOrigin(url);
    if (mediaOrigin.length > 0) { addRef(mediaOrigin); }

    const out: Array<Record<string, string>> = [];
    for (let i = 0; i < refs.length; i++) {
      const h: Record<string, string> = {};
      if (userAgent.length > 0) { h['User-Agent'] = userAgent; }
      if (refs[i].length > 0) { h['Referer'] = refs[i]; }
      out.push(h);
    }
    return out;
  }

  private static isSuspiciousErrorMime(mime: string): boolean {
    if (!mime || mime.length === 0) { return false; }
    const lo = mime.toLowerCase();
    return lo.includes('text/html') || lo.includes('application/xml') || lo.includes('text/xml') || lo.includes('application/json');
  }

  private static isMediaMime(mime: string): boolean {
    const lo = (mime || '').toLowerCase();
    return lo.startsWith('video/') || lo.startsWith('audio/');
  }

  public setStateListener(onStateChange: DownloadStateListener | null): void {
    this.listener = onStateChange;
  }

  public setDirListener(onDirChange: ((isSystem: boolean, dir: string) => void) | null): void {
    this.dirListener = onDirChange;
  }

  public detachUiListeners(): void {
    this.listener = null;
    this.dirListener = null;
    this.tabStartedListener = null;
    this.hostContext = undefined;
  }

  public shutdown(): void {
    this.activeStreams.forEach((stream: ActiveStreamTask) => {
      stream.runEpoch++;
      stream.canceled = true;
      stream.paused = false;
      stream.flushBeforePause = null;
      this.clearIdleTimer(stream);
      if (stream.req !== null) {
        const req = stream.req;
        stream.req = null;
        this.destroyStreamRequest(req);
      }
      this.closeStreamFile(stream);
      stream.writeChain.then(() => { this.closeStreamFile(stream); }).catch(() => { this.closeStreamFile(stream); });
    });
    this.activeStreams.clear();
    this.activeItems.clear();
    this.lastNotifyAt.clear();
    this.detachUiListeners();
  }

  public initStorage(ctx: common.UIAbilityContext | undefined, fallbackSandboxDir: string, onDirChange?: (isSystem: boolean, dir: string) => void): void {
    this.hostContext = ctx; DownloadNotificationService.init(ctx); this.sandboxDir = this.trimDir(fallbackSandboxDir);
    if (onDirChange) { this.dirListener = onDirChange; }
    if (!this.hydrated) {
      this.hydrated = true;
      const savedDir = this.trimDir(StorageService.loadSystemDownloadDir());
      if (savedDir.length > 0 && this.exists(savedDir)) { this.systemDownloadDir = savedDir; }
      this.loadPersistedRecords();
    }
    this.notifyDirChange();
  }

  public isUsingSystemDownloadDir(): boolean { return this.systemDownloadDir.length > 0; }
  public getEffectiveDownloadDir(): string { return this.systemDownloadDir.length > 0 ? this.systemDownloadDir : this.sandboxDir; }
  public getDisplayDownloadDir(): string {
    return this.systemDownloadDir.length > 0
      ? tr(`系统「下载 / ${AppConfig.BUNDLE_NAME}」`, `System Downloads / ${AppConfig.BUNDLE_NAME}`)
      : tr('应用目录（点此授权保存至系统「下载」）', 'App folder (tap to grant System Downloads access)');
  }

  public async requestSystemDownloadDir(ctx?: common.UIAbilityContext): Promise<string> {
    const targetCtx = ctx ?? this.hostContext;
    if (this.systemDownloadDir.length > 0 && this.exists(this.systemDownloadDir)) { return this.systemDownloadDir; }
    if (this.authInFlight !== null) { return this.authInFlight; }
    this.authInFlight = new Promise<string>((resolve) => {
      try {
        const docPicker = targetCtx ? new picker.DocumentViewPicker(targetCtx) : new picker.DocumentViewPicker();
        const opts = new picker.DocumentSaveOptions();
        opts.pickerMode = picker.DocumentPickerMode.DOWNLOAD;
        docPicker.save(opts).then((uris: Array<string>) => {
          this.authInFlight = null;
          if (Array.isArray(uris) && uris.length > 0 && uris[0].length > 0) {
            try {
              const resolved = this.trimDir(new fileUri.FileUri(uris[0]).path);
              if (resolved.length > 0) {
                this.systemDownloadDir = resolved; StorageService.saveSystemDownloadDir(resolved);
                this.notifyDirChange(); resolve(resolved); return;
              }
            } catch (_e) {}
          }
          resolve('');
        }).catch(() => { this.authInFlight = null; resolve(''); });
      } catch (_e) { this.authInFlight = null; resolve(''); }
    });
    return this.authInFlight;
  }

  public attachToController(
    controller: webview.WebviewController,
    downloadDir: string,
    onStateChange: DownloadStateListener,
    tabId: string = '',
    onTabDownloadStarted?: DownloadTabStartedListener
  ): void {
    const dir = this.trimDir(downloadDir); if (dir.length > 0) { this.sandboxDir = dir; }
    this.listener = onStateChange;
    if (onTabDownloadStarted) { this.tabStartedListener = onTabDownloadStarted; }
    this.ensureDir(this.getEffectiveDownloadDir());
    if (this.delegate === null) {
      const d = new webview.WebDownloadDelegate();
      d.onBeforeDownload((item: webview.WebDownloadItem) => { this.onBefore(item, ''); });
      d.onDownloadUpdated((item: webview.WebDownloadItem) => { this.onUpdate(item); });
      d.onDownloadFinish((item: webview.WebDownloadItem) => { this.onFinish(item); });
      d.onDownloadFailed((item: webview.WebDownloadItem) => { this.onFailed(item); });
      this.delegate = d;
    }
    let controllerDelegate: webview.WebDownloadDelegate = this.delegate;
    if (tabId.length > 0) {
      const boundTabId = tabId;
      const td = new webview.WebDownloadDelegate();
      td.onBeforeDownload((item: webview.WebDownloadItem) => { this.onBefore(item, boundTabId); });
      td.onDownloadUpdated((item: webview.WebDownloadItem) => { this.onUpdate(item); });
      td.onDownloadFinish((item: webview.WebDownloadItem) => { this.onFinish(item); });
      td.onDownloadFailed((item: webview.WebDownloadItem) => { this.onFailed(item); });
      controllerDelegate = td;
    }
    try { controller.setDownloadDelegate(controllerDelegate); } catch (_err) {}
    if (!this.managerDelegateBound) { try { webview.WebDownloadManager.setDownloadDelegate(this.delegate); this.managerDelegateBound = true; } catch (_err) {} }
  }

  public getRecords(): DownloadRecord[] { return this.records.slice(); }
  public getActiveCount(): number {
    let n = 0; for (let i = 0; i < this.records.length; i++) { if (this.records[i].state === 'downloading') { n++; } } return n;
  }

  private destroyStreamRequest(req: http.HttpRequest | null): void {
    if (req === null) { return; }
    try { req.off('headersReceive'); } catch (_e) {}
    try { req.off('dataReceive'); } catch (_e) {}
    try { req.destroy(); } catch (_e) {}
  }

  private clearIdleTimer(task: ActiveStreamTask): void {
    if (task.idleTimerId !== -1) {
      clearTimeout(task.idleTimerId);
      task.idleTimerId = -1;
    }
  }

  public pause(guid: string): boolean {
    const stream = this.activeStreams.get(guid);
    if (stream !== undefined) {
      const rec = this.find(guid);
      if (rec === null || rec.state !== 'downloading') { return false; }
      const pauseEpoch = ++stream.runEpoch;
      stream.paused = true;
      this.clearIdleTimer(stream);
      if (stream.req !== null) {
        const req = stream.req;
        stream.req = null;
        this.destroyStreamRequest(req);
      }
      if (stream.flushBeforePause !== null) {
        const flusher = stream.flushBeforePause;
        stream.flushBeforePause = null;
        try { flusher(); } catch (_e) {}
      }
      rec.state = 'paused';
      rec.speedBytesPerSec = 0;
      rec.receivedBytes = Math.max(rec.receivedBytes, stream.receivedBytes);
      rec.percent = DownloadManager.pct(-1, rec.receivedBytes, rec.totalBytes);
      this.lastNotifyAt.delete(guid);
      stream.writeChain.then(() => {
        if (stream.runEpoch !== pauseEpoch || !stream.paused) { return; }
        this.closeStreamFile(stream);
        const diskSize = this.getFileSize(rec.savePath);
        if (diskSize > 0) {
          stream.receivedBytes = diskSize;
          rec.receivedBytes = diskSize;
          rec.percent = DownloadManager.pct(-1, diskSize, rec.totalBytes);
        }
        this.persistRecords();
        this.emit();
      }).catch(() => {
        if (stream.runEpoch !== pauseEpoch || !stream.paused) { return; }
        this.closeStreamFile(stream);
        this.persistRecords();
        this.emit();
      });
      this.persistRecords();
      this.emit();
      DownloadNotificationService.onDownloadPaused(rec, this.firstActive(), this.getActiveCount());
      return true;
    }
    const item = this.activeItems.get(guid); if (item === undefined) return false;
    try {
      item.pause(); this.patch(guid, 'paused', 0); this.emit();
      const rec = this.find(guid);
      if (rec !== null) { DownloadNotificationService.onDownloadPaused(rec, this.firstActive(), this.getActiveCount()); }
      return true;
    } catch (_err) { return false; }
  }

  public resume(guid: string): boolean {
    const rec = this.find(guid);
    if (rec === null) return false;
    const stream = this.activeStreams.get(guid);
    if (stream !== undefined) {
      if (rec.state !== 'paused' && rec.state !== 'failed' && rec.state !== 'canceled') { return false; }
      const wasPaused = rec.state === 'paused';
      const hadPartial = rec.receivedBytes > 0;
      const nextEpoch = ++stream.runEpoch;
      stream.canceled = false;
      stream.paused = false;
      stream.writeFailed = false;
      rec.failReason = '';
      rec.state = 'downloading';
      rec.speedBytesPerSec = 0;
      this.emit();
      DownloadNotificationService.onDownloadStarted(rec, this.getActiveCount());
      stream.writeChain.catch(() => {}).then(() => {
        if (stream.runEpoch !== nextEpoch || stream.canceled || stream.paused) { return; }
        this.closeStreamFile(stream);
        const diskSize = (wasPaused || hadPartial) ? this.getFileSize(rec.savePath) : 0;
        const resumeOffset = (wasPaused && diskSize > 0) ? diskSize : 0;
        this.runStreamAttempts(guid, rec, stream, 0, resumeOffset);
      });
      return true;
    }
    const item = this.activeItems.get(guid);
    if (item !== undefined) {
      try {
        if (rec.state === 'paused') item.resume();
        else if (rec.state === 'failed' || rec.state === 'canceled') webview.WebDownloadManager.resumeDownload(item);
        else return false;
        rec.failReason = '';
        this.patch(guid, 'downloading', rec.speedBytesPerSec); this.emit();
        DownloadNotificationService.onDownloadStarted(rec, this.getActiveCount());
        return true;
      } catch (_err) { return false; }
    }
    // Cross-session persisted retry/resume without needing an active WebviewController
    if ((rec.state === 'paused' || rec.state === 'failed' || rec.state === 'canceled') && rec.url.startsWith('http')) {
      const targetDir = this.parentDir(rec.savePath) || this.getEffectiveDownloadDir();
      this.ensureDir(targetDir);
      const diskSize = (rec.state === 'paused' && rec.receivedBytes > 0) ? this.getFileSize(rec.savePath) : 0;
      const resumeOffset = diskSize > 0 ? diskSize : 0;
      const rebuiltCandidates = DownloadManager.buildPersistedHeaderCandidates(rec.url, rec.referer, rec.userAgent);
      const task: ActiveStreamTask = {
        req: null,
        file: null,
        canceled: false,
        paused: false,
        supportsRange: resumeOffset > 0,
        receivedBytes: resumeOffset,
        headerCandidates: rebuiltCandidates,
        idleTimerId: -1,
        writeChain: Promise.resolve(),
        writeFailed: false,
        fileOpened: false,
        flushBeforePause: null,
        runEpoch: 0
      };
      rec.failReason = '';
      this.activeStreams.set(guid, task);
      DownloadNotificationService.onDownloadStarted(rec, this.getActiveCount());
      this.runStreamAttempts(guid, rec, task, 0, resumeOffset);
      return true;
    }
    return false;
  }

  public startCustomDownload(
    url: string,
    suggestedFileName: string,
    mimeType: string,
    headerCandidates: Array<Record<string, string>>,
    totalSizeHint: number = 0,
    isIncognito: boolean = false
  ): void {
    // Extract non-sensitive Referer & User-Agent for cross-session retry (NEVER persist Cookie or incognito Referer!)
    let persistedReferer = '';
    let persistedUa = '';
    for (let i = 0; i < headerCandidates.length; i++) {
      const h = headerCandidates[i];
      if (!h) { continue; }
      if (persistedUa.length === 0 && h['User-Agent'] && h['User-Agent'].length > 0) {
        persistedUa = h['User-Agent'];
      }
      if (!isIncognito && persistedReferer.length === 0 && h['Referer'] && h['Referer'].length > 0) {
        persistedReferer = h['Referer'];
      }
    }

    const beginInDir = (targetDir: string): void => {
      this.ensureDir(targetDir);
      const guid = `stream_${Date.now()}_${Math.floor(Math.random() * 10000)}`;
      const fileName = DownloadManager.extractFileName(suggestedFileName, url, mimeType);
      const savePath = this.uniquePath(targetDir, fileName);
      const rec = new DownloadRecord(
        guid, DownloadManager.basename(savePath), url, mimeType || 'video/mp4', savePath,
        totalSizeHint > 0 ? totalSizeHint : 0, 0, 0, 0, 'downloading', Date.now(),
        persistedReferer, persistedUa, ''
      );
      this.records.unshift(rec);
      const emptyHdr: Record<string, string> = {};
      const task: ActiveStreamTask = {
        req: null,
        file: null,
        canceled: false,
        paused: false,
        supportsRange: false,
        receivedBytes: 0,
        headerCandidates: headerCandidates.length > 0 ? headerCandidates : [emptyHdr],
        idleTimerId: -1,
        writeChain: Promise.resolve(),
        writeFailed: false,
        fileOpened: false,
        flushBeforePause: null,
        runEpoch: 0
      };
      this.activeStreams.set(guid, task);
      this.persistRecords();
      this.emit();
      DownloadNotificationService.onDownloadStarted(rec, this.getActiveCount());
      this.runStreamAttempts(guid, rec, task, 0, 0);
    };
    if (this.systemDownloadDir.length > 0 && this.exists(this.systemDownloadDir)) {
      beginInDir(this.systemDownloadDir);
      return;
    }
    this.requestSystemDownloadDir()
      .then((sysDir: string) => beginInDir(sysDir.length > 0 ? sysDir : this.sandboxDir))
      .catch(() => beginInDir(this.sandboxDir));
  }

  private closeStreamFile(task: ActiveStreamTask, unlinkPath: string = ''): void {
    if (task.file !== null) {
      try { fileIo.closeSync(task.file); } catch (_e) {}
      task.file = null;
    }
    task.fileOpened = false;
    if (unlinkPath.length > 0 && this.exists(unlinkPath)) {
      try { fileIo.unlinkSync(unlinkPath); } catch (_e) {}
    }
  }

  private cloneHeadersWithRange(src: Record<string, string>, resumeOffset: number): Record<string, string> {
    const out: Record<string, string> = {};
    const keys = Object.keys(src);
    for (let i = 0; i < keys.length; i++) {
      out[keys[i]] = src[keys[i]];
    }
    if (resumeOffset > 0) {
      out['Range'] = `bytes=${resumeOffset}-`;
    }
    return out;
  }

  private refineFileNameFromHeaders(rec: DownloadRecord, contentDisposition: string, responseMime: string): void {
    const dir = this.parentDir(rec.savePath) || this.getEffectiveDownloadDir();
    const cdName = DownloadManager.parseContentDispositionFileName(contentDisposition);
    if (cdName.length > 0 && cdName !== rec.fileName) {
      const nextPath = this.uniquePath(dir, cdName, rec.guid);
      rec.savePath = nextPath;
      rec.fileName = DownloadManager.basename(nextPath);
      return;
    }
    if (responseMime.length > 0 && !DownloadManager.isSuspiciousErrorMime(responseMime)) {
      const extFromResp = DownloadManager.extFromMime(responseMime);
      if (extFromResp.length > 0) {
        const curName = rec.fileName;
        const dot = curName.lastIndexOf('.');
        const curExt = (dot > 0 && curName.length - dot <= 5) ? curName.substring(dot + 1).toLowerCase() : '';
        if (curExt.length === 0 || (curExt === 'mp4' && (extFromResp === 'webm' || extFromResp === 'm4a' || extFromResp === 'mp3'))) {
          const stem = curExt.length > 0 ? curName.substring(0, dot) : curName;
          const nextName = `${stem}.${extFromResp}`;
          const nextPath = this.uniquePath(dir, nextName, rec.guid);
          rec.savePath = nextPath;
          rec.fileName = DownloadManager.basename(nextPath);
        }
      }
    }
  }

  private runStreamAttempts(
    guid: string,
    rec: DownloadRecord,
    task: ActiveStreamTask,
    attemptIdx: number,
    resumeOffset: number
  ): void {
    if (task.canceled || task.paused) { return; }
    const candidates = task.headerCandidates;
    if (attemptIdx >= candidates.length) {
      this.clearIdleTimer(task);
      task.writeChain.then(() => {
        this.closeStreamFile(task, resumeOffset === 0 ? rec.savePath : '');
        rec.state = 'failed';
        rec.speedBytesPerSec = 0;
        if (rec.failReason.length === 0) {
          rec.failReason = tr('链接已过期或受防盗链限制，请回原网页刷新后重试', 'Link expired or blocked by hotlink protection; refresh the page and retry');
        }
        this.lastNotifyAt.delete(guid);
        this.persistRecords();
        this.emit();
        DownloadNotificationService.onDownloadFailed(rec, this.firstActive(), this.getActiveCount());
      }).catch(() => {});
      return;
    }

    const attemptEpoch = task.runEpoch;
    task.canceled = false;
    task.paused = false;
    task.writeFailed = false;
    task.writeChain = Promise.resolve();
    this.clearIdleTimer(task);
    this.closeStreamFile(task, resumeOffset === 0 ? rec.savePath : '');

    rec.state = 'downloading';
    rec.receivedBytes = resumeOffset;
    rec.percent = DownloadManager.pct(-1, resumeOffset, rec.totalBytes);
    rec.speedBytesPerSec = 0;
    task.receivedBytes = resumeOffset;

    const req = http.createHttp();
    task.req = req;

    let bytesReceivedTotal = resumeOffset;
    let attemptReceivedBytes = 0;
    let lastSpeedTime = Date.now();
    let lastSpeedBytes = resumeOffset;
    let responseMime = '';
    let contentDisposition = '';
    let isPartialResponse = false;
    let headersProcessed = false;
    let idleTimedOut = false;
    const expectedMedia = DownloadManager.isMediaMime(rec.mimeType);

    // 64KB deferred probe buffer (fresh downloads hold first <=64KB in memory before creating disk file)
    let probeBuf: Uint8Array = new Uint8Array(DEFER_PROBE_BYTES);
    let probeLen = 0;
    let probeFlushed = resumeOffset > 0;

    // 256KB aggregation buffer for async fileIo.write()
    let pendingBuf: Uint8Array = new Uint8Array(WRITE_BUFFER_BYTES);
    let pendingLen = 0;

    const armIdleWatchdog = (): void => {
      this.clearIdleTimer(task);
      task.idleTimerId = setTimeout(() => {
        task.idleTimerId = -1;
        if (!task.canceled && !task.paused && task.req === req) {
          idleTimedOut = true;
          this.destroyStreamRequest(req);
        }
      }, STREAM_IDLE_TIMEOUT_MS);
    };
    armIdleWatchdog();

    const enqueueWriteBuffer = (data: Uint8Array, len: number, appendMode: boolean): void => {
      if (len <= 0 || task.canceled || task.writeFailed) { return; }
      const ab = new ArrayBuffer(len);
      new Uint8Array(ab).set(data.subarray(0, len));
      task.writeChain = task.writeChain.then(async () => {
        if (task.canceled || task.writeFailed) { return; }
        if (task.file === null) {
          try {
            const flags = appendMode
              ? (fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.APPEND)
              : (fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
            task.file = fileIo.openSync(rec.savePath, flags);
            task.fileOpened = true;
          } catch (_e) {
            task.writeFailed = true;
            rec.failReason = tr('存储空间不足或写入失败', 'Insufficient storage or write failed');
            this.destroyStreamRequest(req);
            return;
          }
        }
        try {
          await fileIo.write(task.file.fd, ab);
        } catch (_e) {
          task.writeFailed = true;
          rec.failReason = tr('存储空间不足或写入失败', 'Insufficient storage or write failed');
          this.destroyStreamRequest(req);
        }
      });
    };

    const flushPending = (): void => {
      if (pendingLen <= 0) { return; }
      const useAppend = resumeOffset > 0 && isPartialResponse;
      enqueueWriteBuffer(pendingBuf, pendingLen, useAppend);
      pendingLen = 0;
    };

    const appendToPending = (chunkBytes: Uint8Array): void => {
      let off = 0;
      const total = chunkBytes.byteLength;
      while (off < total && !task.canceled && !task.writeFailed) {
        const space = WRITE_BUFFER_BYTES - pendingLen;
        const take = Math.min(space, total - off);
        pendingBuf.set(chunkBytes.subarray(off, off + take), pendingLen);
        pendingLen += take;
        off += take;
        if (pendingLen >= WRITE_BUFFER_BYTES) {
          flushPending();
        }
      }
    };

    const flushProbeToDisk = (): void => {
      if (probeFlushed) { return; }
      probeFlushed = true;
      if (probeLen > 0) {
        appendToPending(probeBuf.subarray(0, probeLen));
        probeLen = 0;
      }
    };

    task.flushBeforePause = (): void => {
      if (!DownloadManager.isSuspiciousErrorMime(responseMime) && attemptReceivedBytes > 0) {
        flushProbeToDisk();
        flushPending();
      }
    };

    req.on('headersReceive', (hdrs: Object) => {
      if (task.canceled || task.paused || !hdrs) { return; }
      headersProcessed = true;
      const obj = hdrs as Record<string, Object>;
      const keys = Object.keys(obj);
      let contentLenVal = 0;
      let contentRangeTotal = 0;
      for (let i = 0; i < keys.length; i++) {
        const k = keys[i].toLowerCase();
        const v = String(obj[keys[i]] || '');
        if (k === 'content-length') {
          const parsed = parseInt(v, 10);
          if (!isNaN(parsed) && parsed > 0) { contentLenVal = parsed; }
        } else if (k === 'content-type') {
          responseMime = v.toLowerCase();
          if (responseMime.length > 0 && !DownloadManager.isSuspiciousErrorMime(responseMime)) {
            rec.mimeType = responseMime.split(';')[0].trim();
          }
        } else if (k === 'content-disposition') {
          contentDisposition = v;
        } else if (k === 'accept-ranges') {
          if (v.toLowerCase().includes('bytes')) { task.supportsRange = true; }
        } else if (k === 'content-range') {
          isPartialResponse = true;
          task.supportsRange = true;
          const slashIdx = v.lastIndexOf('/');
          if (slashIdx >= 0) {
            const totalParsed = parseInt(v.substring(slashIdx + 1).trim(), 10);
            if (!isNaN(totalParsed) && totalParsed > 0) { contentRangeTotal = totalParsed; }
          }
        }
      }
      if (contentRangeTotal > 0) {
        rec.totalBytes = contentRangeTotal;
      } else if (contentLenVal > 0) {
        rec.totalBytes = (resumeOffset > 0 && isPartialResponse) ? (resumeOffset + contentLenVal) : contentLenVal;
      }
      if (resumeOffset > 0 && !isPartialResponse) {
        // Server ignored Range header and sent full 200 body; reset offsets and overwrite with TRUNC
        bytesReceivedTotal = 0;
        lastSpeedBytes = 0;
        task.receivedBytes = 0;
        rec.receivedBytes = 0;
      }
      if (resumeOffset === 0 && !task.fileOpened) {
        this.refineFileNameFromHeaders(rec, contentDisposition, responseMime);
      }
    });

    req.on('dataReceive', (chunk: ArrayBuffer) => {
      if (task.canceled || task.paused || task.writeFailed || !chunk || chunk.byteLength === 0) { return; }
      armIdleWatchdog();
      const bytes = new Uint8Array(chunk);
      attemptReceivedBytes += bytes.byteLength;
      bytesReceivedTotal += bytes.byteLength;
      task.receivedBytes = bytesReceivedTotal;

      if (!probeFlushed) {
        const suspiciousError = expectedMedia && DownloadManager.isSuspiciousErrorMime(responseMime);
        if (probeLen + bytes.byteLength <= DEFER_PROBE_BYTES) {
          probeBuf.set(bytes, probeLen);
          probeLen += bytes.byteLength;
        } else {
          if (suspiciousError) {
            // Unexpected HTML/XML/JSON body exceeding 64KB when expecting media -> abort
            this.destroyStreamRequest(req);
            return;
          }
          flushProbeToDisk();
          appendToPending(bytes);
        }
      } else {
        appendToPending(bytes);
      }

      const now = Date.now();
      if (now - (this.lastNotifyAt.get(guid) ?? 0) >= PROGRESS_THROTTLE_MS) {
        this.lastNotifyAt.set(guid, now);
        const dtSec = Math.max(0.1, (now - lastSpeedTime) / 1000);
        const speed = Math.round((bytesReceivedTotal - lastSpeedBytes) / dtSec);
        lastSpeedTime = now;
        lastSpeedBytes = bytesReceivedTotal;
        rec.receivedBytes = bytesReceivedTotal;
        rec.speedBytesPerSec = speed > 0 ? speed : 0;
        rec.percent = DownloadManager.pct(-1, bytesReceivedTotal, rec.totalBytes);
        DownloadNotificationService.onDownloadProgress(rec, this.getActiveCount());
      }
    });

    const reqHeaders = this.cloneHeadersWithRange(candidates[attemptIdx], resumeOffset);
    req.requestInStream(rec.url, {
      method: http.RequestMethod.GET,
      header: reqHeaders,
      connectTimeout: 15000,
      readTimeout: 0
    }).then((statusCode: number) => {
      this.clearIdleTimer(task);
      task.flushBeforePause = null;
      this.destroyStreamRequest(req);
      if (task.req === req) { task.req = null; }
      if (task.runEpoch !== attemptEpoch || task.paused) { return; }
      if (task.canceled) {
        task.writeChain.then(() => { this.closeStreamFile(task, rec.savePath); }).catch(() => {});
        return;
      }
      if (statusCode === 206) { isPartialResponse = true; task.supportsRange = true; }
      const isErrorPage = expectedMedia && DownloadManager.isSuspiciousErrorMime(responseMime) && attemptReceivedBytes <= DEFER_PROBE_BYTES;
      if (!task.writeFailed && !idleTimedOut && statusCode >= 200 && statusCode < 300 && bytesReceivedTotal > 0 && !isErrorPage) {
        flushProbeToDisk();
        flushPending();
        task.writeChain.then(() => {
          if (task.runEpoch !== attemptEpoch) { return; }
          if (task.canceled) { this.closeStreamFile(task, rec.savePath); return; }
          if (task.paused) { this.closeStreamFile(task); return; }
          if (task.writeFailed) {
            this.closeStreamFile(task, resumeOffset === 0 ? rec.savePath : '');
            rec.state = 'failed';
            rec.speedBytesPerSec = 0;
            rec.failReason = tr('存储空间不足或写入失败', 'Insufficient storage or write failed');
            this.lastNotifyAt.delete(guid);
            this.persistRecords();
            this.emit();
            DownloadNotificationService.onDownloadFailed(rec, this.firstActive(), this.getActiveCount());
            return;
          }
          this.closeStreamFile(task);
          if (rec.totalBytes <= 0 || bytesReceivedTotal > rec.totalBytes) { rec.totalBytes = bytesReceivedTotal; }
          rec.receivedBytes = bytesReceivedTotal;
          rec.percent = 100;
          rec.speedBytesPerSec = 0;
          rec.failReason = '';
          rec.state = 'completed';
          this.activeStreams.delete(guid);
          this.lastNotifyAt.delete(guid);
          this.persistRecords();
          this.emit();
          DownloadNotificationService.onDownloadCompleted(rec, this.firstActive(), this.getActiveCount());
        }).catch(() => {});
        return;
      }
      if (statusCode === 416 && resumeOffset > 0) {
        // Range not satisfiable: restart from byte 0
        this.runStreamAttempts(guid, rec, task, attemptIdx, 0);
        return;
      }
      // Retry next Referer strategy on 401/403/404 or unexpected HTML/XML/JSON error page
      if (!task.writeFailed && (statusCode === 401 || statusCode === 403 || statusCode === 404 || isErrorPage || (!headersProcessed && attemptReceivedBytes === 0)) && attemptIdx + 1 < candidates.length) {
        this.runStreamAttempts(guid, rec, task, attemptIdx + 1, resumeOffset);
        return;
      }
      task.writeChain.then(() => {
        if (task.runEpoch !== attemptEpoch || task.paused || task.canceled) { return; }
        const keepPartial = resumeOffset > 0 || (task.fileOpened && task.supportsRange && !isErrorPage && !task.writeFailed);
        this.closeStreamFile(task, keepPartial ? '' : rec.savePath);
        if (keepPartial) {
          const kept = this.getFileSize(rec.savePath);
          if (kept > 0) {
            task.receivedBytes = kept;
            rec.receivedBytes = kept;
            rec.percent = DownloadManager.pct(-1, kept, rec.totalBytes);
          }
        }
        rec.state = 'failed';
        rec.speedBytesPerSec = 0;
        if (task.writeFailed) {
          rec.failReason = tr('存储空间不足或写入失败', 'Insufficient storage or write failed');
        } else if (idleTimedOut) {
          rec.failReason = tr('下载连接超时，请检查网络后重试', 'Download timed out; check your network and retry');
        } else if (statusCode === 401 || statusCode === 403 || statusCode === 404 || isErrorPage) {
          rec.failReason = tr('链接已过期或受防盗链限制，请回原网页刷新后重试', 'Link expired or blocked by hotlink protection; refresh the page and retry');
        } else {
          rec.failReason = tr(`下载失败（状态码 ${statusCode}），点击可重试`, `Download failed (HTTP ${statusCode}); tap to retry`);
        }
        this.lastNotifyAt.delete(guid);
        this.persistRecords();
        this.emit();
        DownloadNotificationService.onDownloadFailed(rec, this.firstActive(), this.getActiveCount());
      }).catch(() => {});
    }).catch(() => {
      this.clearIdleTimer(task);
      task.flushBeforePause = null;
      this.destroyStreamRequest(req);
      if (task.req === req) { task.req = null; }
      if (task.runEpoch !== attemptEpoch || task.paused) { return; }
      if (task.canceled) {
        task.writeChain.then(() => { this.closeStreamFile(task, rec.savePath); }).catch(() => {});
        return;
      }
      if (!task.writeFailed && !idleTimedOut && attemptIdx + 1 < candidates.length && attemptReceivedBytes === 0) {
        this.runStreamAttempts(guid, rec, task, attemptIdx + 1, resumeOffset);
        return;
      }
      task.writeChain.then(() => {
        if (task.runEpoch !== attemptEpoch || task.paused || task.canceled) { return; }
        const keepPartial = resumeOffset > 0 || (task.fileOpened && task.supportsRange && !task.writeFailed);
        this.closeStreamFile(task, keepPartial ? '' : rec.savePath);
        if (keepPartial) {
          const kept = this.getFileSize(rec.savePath);
          if (kept > 0) {
            task.receivedBytes = kept;
            rec.receivedBytes = kept;
            rec.percent = DownloadManager.pct(-1, kept, rec.totalBytes);
          }
        }
        rec.state = 'failed';
        rec.speedBytesPerSec = 0;
        if (task.writeFailed) {
          rec.failReason = tr('存储空间不足或写入失败', 'Insufficient storage or write failed');
        } else if (idleTimedOut) {
          rec.failReason = tr('下载连接超时，请检查网络后重试', 'Download timed out; check your network and retry');
        } else if (expectedMedia && DownloadManager.isSuspiciousErrorMime(responseMime)) {
          rec.failReason = tr('链接已过期或受防盗链限制，请回原网页刷新后重试', 'Link expired or blocked by hotlink protection; refresh the page and retry');
        } else {
          rec.failReason = tr('网络异常导致下载中断，点击可重试', 'Network error interrupted download; tap to retry');
        }
        this.lastNotifyAt.delete(guid);
        this.persistRecords();
        this.emit();
        DownloadNotificationService.onDownloadFailed(rec, this.firstActive(), this.getActiveCount());
      }).catch(() => {});
    });
  }

  public getRecordByGuid(guid: string): DownloadRecord | null { return this.find(guid); }

  public cancel(guid: string): boolean {
    const stream = this.activeStreams.get(guid);
    if (stream !== undefined) {
      stream.runEpoch++;
      stream.canceled = true;
      stream.paused = false;
      stream.flushBeforePause = null;
      this.clearIdleTimer(stream);
      if (stream.req !== null) {
        const req = stream.req;
        stream.req = null;
        this.destroyStreamRequest(req);
      }
      const sRec = this.find(guid);
      stream.writeChain.then(() => {
        this.closeStreamFile(stream, sRec ? sRec.savePath : '');
      }).catch(() => {
        this.closeStreamFile(stream, sRec ? sRec.savePath : '');
      });
      this.activeStreams.delete(guid);
    }
    const item = this.activeItems.get(guid);
    if (item !== undefined) {
      try { item.cancel(); } catch (_err) {}
      this.activeItems.delete(guid);
    }
    if (this.find(guid) === null) return false;
    this.patch(guid, 'canceled', 0); this.lastNotifyAt.delete(guid); this.persistRecords(); this.emit();
    DownloadNotificationService.onDownloadCanceled(this.firstActive(), this.getActiveCount());
    return true;
  }

  public removeRecord(guid: string, deleteLocalFile: boolean = false): void {
    const rec = this.find(guid); const item = this.activeItems.get(guid);
    const stream = this.activeStreams.get(guid);
    if (stream !== undefined) {
      stream.runEpoch++;
      stream.canceled = true;
      stream.paused = false;
      stream.flushBeforePause = null;
      this.clearIdleTimer(stream);
      if (stream.req !== null) {
        const req = stream.req;
        stream.req = null;
        this.destroyStreamRequest(req);
      }
      stream.writeChain.then(() => {
        this.closeStreamFile(stream, deleteLocalFile && rec !== null ? rec.savePath : '');
      }).catch(() => {
        this.closeStreamFile(stream, deleteLocalFile && rec !== null ? rec.savePath : '');
      });
      this.activeStreams.delete(guid);
    }
    if (rec !== null && item !== undefined && (rec.state === 'downloading' || rec.state === 'paused')) { try { item.cancel(); } catch (_err) {} }
    if (deleteLocalFile && rec !== null && this.exists(rec.savePath)) { try { fileIo.unlinkSync(rec.savePath); } catch (_e) {} }
    this.activeItems.delete(guid); this.lastNotifyAt.delete(guid);
    this.records = this.records.filter((r: DownloadRecord): boolean => r.guid !== guid);
    this.persistRecords(); this.emit();
  }

  public clearCompleted(): void {
    this.records = this.records.filter((r: DownloadRecord): boolean => {
      if (r.state === 'downloading' || r.state === 'paused') return true;
      this.activeItems.delete(r.guid); this.activeStreams.delete(r.guid); this.lastNotifyAt.delete(r.guid); return false;
    });
    this.persistRecords(); this.emit();
  }

  private onBefore(item: webview.WebDownloadItem, sourceTabId: string = ''): void {
    const guid = item.getGuid(); this.activeItems.set(guid, item);
    const startInDir = (targetDir: string): void => {
      this.ensureDir(targetDir);
      const savePath = this.uniquePath(targetDir, DownloadManager.extractFileName(item.getSuggestedFileName(), item.getUrl(), item.getMimeType()));
      const rec = this.ensureRecord(item, 'downloading', savePath);
      rec.fileName = DownloadManager.basename(savePath); rec.savePath = savePath; rec.state = 'downloading'; rec.speedBytesPerSec = 0;
      rec.failReason = '';
      rec.percent = DownloadManager.pct(item.getPercentComplete(), rec.receivedBytes, rec.totalBytes);
      try { item.start(savePath); } catch (_err) { this.patch(guid, 'failed', 0); }
      this.persistRecords(); this.lastNotifyAt.set(guid, Date.now()); this.emit();
      if (rec.state === 'downloading') {
        DownloadNotificationService.onDownloadStarted(rec, this.getActiveCount());
        if (sourceTabId.length > 0 && this.tabStartedListener !== null) {
          this.tabStartedListener(sourceTabId, rec.url, rec.fileName);
        }
      } else {
        DownloadNotificationService.onDownloadFailed(rec, this.firstActive(), this.getActiveCount());
      }
    };
    if (this.systemDownloadDir.length > 0 && this.exists(this.systemDownloadDir)) { startInDir(this.systemDownloadDir); return; }
    this.requestSystemDownloadDir().then((sysDir: string) => startInDir(sysDir.length > 0 ? sysDir : this.sandboxDir)).catch(() => startInDir(this.sandboxDir));
  }

  private onUpdate(item: webview.WebDownloadItem): void {
    const guid = item.getGuid(); this.activeItems.set(guid, item);
    const existing = this.find(guid); const prev: DownloadState | null = existing !== null ? existing.state : null;
    const state = DownloadManager.mapState(item.getState(), prev ?? 'downloading');
    const rawPct = item.getPercentComplete(); const now = Date.now();
    if (existing !== null && prev === state && rawPct < 100 && now - (this.lastNotifyAt.get(guid) ?? 0) < PROGRESS_THROTTLE_MS) { return; }
    this.lastNotifyAt.set(guid, now);

    const fullPath = item.getFullPath();
    const rec = existing ?? this.ensureRecord(item, state, fullPath);
    const total = item.getTotalBytes(); const recv = item.getReceivedBytes();
    if (total > 0) rec.totalBytes = total;
    if (recv >= 0) rec.receivedBytes = recv;
    rec.percent = DownloadManager.pct(rawPct, recv, total);
    const speed = state === 'downloading' ? item.getCurrentSpeed() : 0;
    rec.speedBytesPerSec = speed > 0 ? speed : 0;
    rec.state = state;
    if (fullPath.length > 0) rec.savePath = fullPath;

    if (existing === null || prev !== state) { this.emit(); }
    if (state === 'downloading') { DownloadNotificationService.onDownloadProgress(rec, this.getActiveCount()); }
  }

  private onFinish(item: webview.WebDownloadItem): void {
    const guid = item.getGuid(); const rec = this.ensureRecord(item, 'completed', item.getFullPath());
    const size = item.getTotalBytes() > 0 ? item.getTotalBytes() : Math.max(0, item.getReceivedBytes());
    if (size > 0) { rec.totalBytes = size; rec.receivedBytes = size; }
    rec.percent = 100; rec.speedBytesPerSec = 0; rec.state = 'completed'; rec.failReason = '';
    if (item.getFullPath().length > 0) rec.savePath = item.getFullPath();
    this.activeItems.delete(guid); this.lastNotifyAt.delete(guid); this.persistRecords(); this.emit();
    DownloadNotificationService.onDownloadCompleted(rec, this.firstActive(), this.getActiveCount());
  }

  private onFailed(item: webview.WebDownloadItem): void {
    const guid = item.getGuid();
    const next: DownloadState = (item.getState() === webview.WebDownloadState.CANCELED || item.getLastErrorCode() === webview.WebDownloadErrorCode.USER_CANCELED) ? 'canceled' : 'failed';
    if (next === 'canceled') {
      this.activeItems.delete(guid);
    } else {
      this.activeItems.set(guid, item);
    }
    const rec = this.ensureRecord(item, next, item.getFullPath());
    rec.state = next; rec.speedBytesPerSec = 0;
    if (item.getReceivedBytes() >= 0) rec.receivedBytes = item.getReceivedBytes();
    this.lastNotifyAt.delete(guid); this.persistRecords(); this.emit();
    if (next === 'canceled') { DownloadNotificationService.onDownloadCanceled(this.firstActive(), this.getActiveCount()); }
    else { DownloadNotificationService.onDownloadFailed(rec, this.firstActive(), this.getActiveCount()); }
  }

  private ensureRecord(item: webview.WebDownloadItem, state: DownloadState, path: string): DownloadRecord {
    const guid = item.getGuid(); const found = this.find(guid); if (found !== null) return found;
    const name = path.length > 0 ? DownloadManager.basename(path) : DownloadManager.extractFileName(item.getSuggestedFileName(), item.getUrl(), item.getMimeType());
    const rec = new DownloadRecord(guid, name, item.getUrl(), item.getMimeType(), path, Math.max(0, item.getTotalBytes()), Math.max(0, item.getReceivedBytes()), 0, 0, state, Date.now());
    this.records.unshift(rec); return rec;
  }

  private loadPersistedRecords(): void {
    try {
      const raw = StorageService.loadDownloadRecordsRaw();
      if (!raw || raw.length === 0) { return; }
      const parsed = JSON.parse(raw) as RawDownloadRecord[];
      if (!Array.isArray(parsed)) { return; }
      const loaded: DownloadRecord[] = [];
      for (let i = 0; i < parsed.length && loaded.length < 120; i++) {
        const r = parsed[i]; if (!r || !r.guid || !r.fileName) { continue; }
        const savePath = r.savePath || '';
        const isResumablePausedStream = r.state === 'paused' && r.guid.startsWith('stream_') &&
          (r.receivedBytes || 0) > 0 && this.exists(savePath);
        const st: DownloadState = isResumablePausedStream
          ? 'paused'
          : ((!r.state || r.state === 'downloading' || r.state === 'paused') ? 'failed' : r.state);
        const failReason = st === 'failed'
          ? (r.failReason || (r.state === 'downloading' ? tr('应用退出中断，点击可重试', 'Interrupted when app closed; tap to retry') : ''))
          : '';
        loaded.push(new DownloadRecord(
          r.guid, r.fileName, r.url || '', r.mimeType || '', savePath,
          r.totalBytes || 0, r.receivedBytes || 0, st === 'completed' ? 100 : (r.percent || 0),
          0, st, r.createdAt || Date.now(), r.referer || '', r.userAgent || '', failReason
        ));
      }
      this.records = loaded;
    } catch (_e) {}
  }

  private persistRecords(): void { const snap = this.records.slice(0, 120); StorageService.saveDownloadRecordsLazy(() => JSON.stringify(snap)); }
  private notifyDirChange(): void { if (this.dirListener !== null) { this.dirListener(this.isUsingSystemDownloadDir(), this.getEffectiveDownloadDir()); } }
  private trimDir(raw: string): string { let dir = (raw || '').trim(); while (dir.length > 1 && dir.endsWith('/')) dir = dir.substring(0, dir.length - 1); return dir; }
  private parentDir(filePath: string): string {
    if (!filePath) { return ''; }
    const idx = filePath.lastIndexOf('/');
    return idx > 0 ? filePath.substring(0, idx) : '';
  }
  private firstActive(): DownloadRecord | null { return this.records.find((r: DownloadRecord): boolean => r.state === 'downloading') ?? null; }
  private find(guid: string): DownloadRecord | null { return this.records.find((r: DownloadRecord): boolean => r.guid === guid) ?? null; }
  private patch(guid: string, state: DownloadState, speed: number): void { const r = this.find(guid); if (r !== null) { r.state = state; r.speedBytesPerSec = speed; } }
  private emit(): void { if (this.listener !== null) this.listener(this.getRecords()); }
  private ensureDir(dir: string): void { if (dir.length > 0 && !this.exists(dir)) { try { fileIo.mkdirSync(dir, true); } catch (_e) {} } }

  private isPathTaken(candidate: string, excludeGuid: string = ''): boolean {
    if (this.exists(candidate)) { return true; }
    for (let i = 0; i < this.records.length; i++) {
      const r = this.records[i];
      if (r.guid !== excludeGuid && r.savePath === candidate && (r.state === 'downloading' || r.state === 'paused')) {
        return true;
      }
    }
    return false;
  }

  public uniquePath(dir: string, name: string, excludeGuid: string = ''): string {
    return DownloadManager.resolveUniquePathWithChecker(dir, name, (cand: string): boolean => this.isPathTaken(cand, excludeGuid));
  }

  private getFileSize(p: string): number {
    if (!p || p.length === 0) { return 0; }
    try {
      const st = fileIo.statSync(p);
      return st && st.size > 0 ? st.size : 0;
    } catch (_e) { return 0; }
  }
  private exists(p: string): boolean { if (!p || p.length === 0) { return false; } try { return fileIo.accessSync(p); } catch (_err) { return false; } }
  private static basename(p: string): string { const i = p.lastIndexOf('/'); return (i >= 0 && i < p.length - 1) ? p.substring(i + 1) : p; }
  private static pct(raw: number, recv: number, total: number): number { return (raw >= 0 && raw <= 100) ? Math.round(raw) : ((total > 0 && recv >= 0) ? Math.max(0, Math.min(100, Math.round((recv / total) * 100))) : 0); }
  private static mapState(s: webview.WebDownloadState, fb: DownloadState): DownloadState {
    if (s === webview.WebDownloadState.IN_PROGRESS || s === webview.WebDownloadState.PENDING) return 'downloading';
    return s === webview.WebDownloadState.PAUSED ? 'paused' : (s === webview.WebDownloadState.COMPLETED ? 'completed' : (s === webview.WebDownloadState.CANCELED ? 'canceled' : (s === webview.WebDownloadState.INTERRUPTED ? 'failed' : fb)));
  }
  private static sanitize(raw: string): string {
    if (!raw || raw.trim().length === 0) return '';
    let n = raw.trim(); const slash = Math.max(n.lastIndexOf('/'), n.lastIndexOf('\\')); if (slash >= 0) n = n.substring(slash + 1);
    n = n.replace(/[<>:"/\\|?*\x00-\x1F]/g, '_').trim(); while (n.startsWith('.')) n = n.substring(1);
    if (n.length > MAX_FILENAME_LENGTH) { const dot = n.lastIndexOf('.'); n = (dot > 0 && n.length - dot <= 12) ? n.substring(0, MAX_FILENAME_LENGTH - (n.length - dot)) + n.substring(dot) : n.substring(0, MAX_FILENAME_LENGTH); }
    return n;
  }
  private static fromUrl(url: string): string {
    if (!url || url.trim().length === 0) return '';
    let s = url.trim().split('#')[0].split('?')[0]; const scheme = s.indexOf('://'); if (scheme >= 0) s = s.substring(scheme + 3);
    if (s.indexOf('/') < 0) return '';
    const seg = s.substring(s.lastIndexOf('/') + 1); if (seg.length === 0) return '';
    try { return DownloadManager.sanitize(decodeURIComponent(seg)); } catch (_err) { return DownloadManager.sanitize(seg); }
  }
  private static extFromMime(mime: string): string {
    const low = mime.trim().toLowerCase(); for (let i = 0; i < MIME_EXTS.length; i++) if (low.indexOf(MIME_EXTS[i][0]) >= 0) return MIME_EXTS[i][1]; return '';
  }
}
