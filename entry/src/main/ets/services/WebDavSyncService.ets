import { asset } from '@kit.AssetStoreKit';
import { rcp } from '@kit.RemoteCommunicationKit';
import { http } from '@kit.NetworkKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { BookmarkItem, WebDavPresetId, WebDavSyncConfig, WebDavTombstone } from '../model/BrowserTypes';
import { BookmarkPortabilityService } from './BookmarkPortabilityService';
import { UrlHelper } from '../engine/UrlHelper';
import { tr } from '../theme/I18n';

export const WEBDAV_SCHEMA_V1: string = 'molly.bookmarks.v1';
export const DEFAULT_WEBDAV_REMOTE_PATH: string = 'Molly/molly-bookmarks-v1.json';
const PASSWORD_ASSET_ALIAS: string = 'molly_webdav_password_v1';
const MAX_PAYLOAD_BYTES: number = 4 * 1024 * 1024;
const MAX_BOOKMARKS_SYNC: number = 5000;
const MAX_TOMBSTONES: number = 1000;
const TOMBSTONE_TTL_MS: number = 90 * 24 * 60 * 60 * 1000; // 90 days
const REQUEST_TIMEOUT_MS: number = 12000;

export type WebDavSyncMode = 'merge' | 'force_push' | 'force_pull';

export interface WebDavPresetMeta {
  id: WebDavPresetId;
  label: string;
  defaultUrl: string;
  urlPlaceholder: string;
  hint: string;
}

export const WEBDAV_PRESETS: WebDavPresetMeta[] = [
  {
    id: 'jianguoyun',
    label: '坚果云',
    defaultUrl: 'https://dav.jianguoyun.com/dav/',
    urlPlaceholder: 'https://dav.jianguoyun.com/dav/',
    hint: '账号填注册邮箱；密码请使用坚果云「安全选项 → 第三方应用管理」生成的 16 位应用密码'
  },
  {
    id: 'nextcloud',
    label: 'Nextcloud',
    defaultUrl: 'https://',
    urlPlaceholder: 'https://cloud.example.com/remote.php/dav/files/用户名/',
    hint: '建议在「安全 → 设备与会话」生成应用专用密码；路径以 /files/用户名/ 结尾'
  },
  {
    id: 'alist',
    label: 'Alist / NAS',
    defaultUrl: 'https://',
    urlPlaceholder: 'https://nas.example.com/dav/',
    hint: '支持 Alist / OpenList、群晖 / 飞牛 / 威联通 NAS 等标准 WebDAV 服务（支持局域网地址）'
  },
  {
    id: 'custom',
    label: '自定义',
    defaultUrl: 'https://',
    urlPlaceholder: 'https://dav.example.com/path/',
    hint: '任意兼容 RFC 4918 的标准 WebDAV 服务器（支持 HTTPS 及局域网 HTTP）'
  }
];

export interface WebDavBookmarkEntry {
  key: string;
  title: string;
  url: string;
  folder: string;
  createdAt: number;
  updatedAt: number;
}

export interface WebDavBookmarkPayload {
  schema: string;
  updatedAt: number;
  deviceId: string;
  bookmarks: WebDavBookmarkEntry[];
  tombstones: WebDavTombstone[];
}

export interface WebDavMergeOutput {
  bookmarks: BookmarkItem[];
  tombstones: WebDavTombstone[];
  localChanged: boolean;
  remoteChanged: boolean;
  addedToLocal: number;
  removedFromLocal: number;
  updatedInLocal: number;
  uploadedCount: number;
  fingerprint: string;
}

export interface WebDavTestResult {
  ok: boolean;
  message: string;
  statusCode: number;
}

export interface WebDavSyncResult {
  ok: boolean;
  notModified: boolean;
  bookmarks: BookmarkItem[];
  tombstones: WebDavTombstone[];
  localChanged: boolean;
  etag: string;
  fingerprint: string;
  syncedAt: number;
  summary: string;
  error: string;
}

interface DavHttpResponse {
  statusCode: number;
  body: string;
  etag: string;
  davHeader: string;
  allowHeader: string;
  networkError: string;
}

export class WebDavSyncService {
  private static readonly activeRcpSessions: Set<rcp.Session> = new Set<rcp.Session>();
  private static readonly activeHttpReqs: Set<http.HttpRequest> = new Set<http.HttpRequest>();
  private static memoryFallbackPassword: string = '';

  public static getPresetLabel(id: WebDavPresetId): string {
    if (id === 'jianguoyun') { return tr('坚果云', 'Jianguoyun'); }
    if (id === 'nextcloud') { return 'Nextcloud'; }
    if (id === 'alist') { return 'Alist / NAS'; }
    return tr('自定义', 'Custom');
  }

  public static getPresetUrlPlaceholder(id: WebDavPresetId): string {
    if (id === 'jianguoyun') { return 'https://dav.jianguoyun.com/dav/'; }
    if (id === 'nextcloud') {
      return tr('https://cloud.example.com/remote.php/dav/files/用户名/', 'https://cloud.example.com/remote.php/dav/files/username/');
    }
    if (id === 'alist') { return 'https://nas.example.com/dav/'; }
    return 'https://dav.example.com/path/';
  }

  public static getPresetHint(id: WebDavPresetId): string {
    if (id === 'jianguoyun') {
      return tr(
        '账号填注册邮箱；密码请使用坚果云「安全选项 → 第三方应用管理」生成的 16 位应用密码',
        'Use your registered email and a 16-char app password from Security → Third-Party Apps'
      );
    }
    if (id === 'nextcloud') {
      return tr(
        '建议在「安全 → 设备与会话」生成应用专用密码；路径以 /files/用户名/ 结尾',
        'Generate an app password in Security → Devices & Sessions; path ends with /files/username/'
      );
    }
    if (id === 'alist') {
      return tr(
        '支持 Alist / OpenList、群晖 / 飞牛 / 威联通 NAS 等标准 WebDAV 服务（支持局域网地址）',
        'Supports Alist / OpenList, Synology, QNAP, and other standard WebDAV / LAN NAS servers'
      );
    }
    return tr(
      '任意兼容 RFC 4918 的标准 WebDAV 服务器（支持 HTTPS 及局域网 HTTP）',
      'Any RFC 4918-compliant WebDAV server (supports HTTPS and LAN HTTP)'
    );
  }

  public static getPresetMeta(id: WebDavPresetId): WebDavPresetMeta {
    let base: WebDavPresetMeta = WEBDAV_PRESETS[0];
    for (let i = 0; i < WEBDAV_PRESETS.length; i++) {
      if (WEBDAV_PRESETS[i].id === id) { base = WEBDAV_PRESETS[i]; break; }
    }
    return {
      id: base.id,
      label: WebDavSyncService.getPresetLabel(base.id),
      defaultUrl: base.defaultUrl,
      urlPlaceholder: WebDavSyncService.getPresetUrlPlaceholder(base.id),
      hint: WebDavSyncService.getPresetHint(base.id)
    };
  }

  public static getPresets(): WebDavPresetMeta[] {
    const out: WebDavPresetMeta[] = [];
    for (let i = 0; i < WEBDAV_PRESETS.length; i++) {
      out.push(WebDavSyncService.getPresetMeta(WEBDAV_PRESETS[i].id));
    }
    return out;
  }

  public static getProviderDisplayName(cfg: WebDavSyncConfig): string {
    if (cfg.preset === 'jianguoyun') { return tr('坚果云', 'Jianguoyun'); }
    if (cfg.preset === 'nextcloud') { return 'Nextcloud'; }
    const host = UrlHelper.formatDisplayHost(cfg.serverUrl);
    if (host.length > 0) { return host; }
    return cfg.preset === 'alist' ? 'Alist / NAS' : 'WebDAV';
  }

  public static ensureDeviceId(existing: string): string {
    if (existing.trim().length >= 8) { return existing.trim(); }
    const rnd = Math.floor(Math.random() * 0xFFFFFF).toString(16).padStart(6, '0');
    return `molly_${Date.now().toString(36)}_${rnd}`;
  }

  public static isInsecureHttpUrl(rawUrl: string): boolean {
    return rawUrl.trim().toLowerCase().startsWith('http://');
  }

  public static isStrongEtag(etag: string): boolean {
    const t = etag.trim();
    return t.length > 0 && !t.startsWith('W/') && !t.startsWith('w/');
  }

  public static normalizePasswordForPreset(preset: WebDavPresetId, rawPassword: string): string {
    // Jianguoyun app-specific passwords are 16-char alphanumeric tokens; trim accidental paste whitespace.
    // Self-hosted NAS / Nextcloud passwords may intentionally include leading/trailing spaces.
    return preset === 'jianguoyun' ? rawPassword.trim() : rawPassword;
  }

  private static safeDecodeSegment(seg: string): string {
    try {
      return decodeURIComponent(seg);
    } catch (_e) {
      return seg;
    }
  }

  /**
   * Normalizes a WebDAV server URL by preserving `scheme://authority` and safely percent-encoding
   * every path segment (e.g., Nextcloud Chinese usernames) without double-encoding.
   */
  public static normalizeServerUrl(rawUrl: string): string {
    const trimmed = rawUrl.trim();
    const schemeIdx = trimmed.indexOf('://');
    if (schemeIdx <= 0) { return trimmed; }
    const authorityStart = schemeIdx + 3;
    const pathStart = trimmed.indexOf('/', authorityStart);
    if (pathStart < 0) { return trimmed; }
    const origin = trimmed.substring(0, pathStart);
    const rawPath = trimmed.substring(pathStart);
    const hasTrailingSlash = rawPath.endsWith('/');
    const segs = rawPath.split('/').filter((s: string) => s.length > 0);
    if (segs.length === 0) { return `${origin}/`; }
    const encoded = segs.map((s: string) => encodeURIComponent(WebDavSyncService.safeDecodeSegment(s))).join('/');
    return hasTrailingSlash ? `${origin}/${encoded}/` : `${origin}/${encoded}`;
  }

  public static validateConfig(serverUrl: string, remotePath: string, username: string): string {
    const u = serverUrl.trim();
    const lower = u.toLowerCase();
    if (u.length === 0) { return tr('请填写 WebDAV 服务器地址', 'Please enter a WebDAV server URL'); }
    if (!lower.startsWith('https://') && !lower.startsWith('http://')) {
      return tr('服务器地址必须以 https:// 或 http:// 开头', 'Server URL must start with https:// or http://');
    }
    if (u.indexOf('?') >= 0 || u.indexOf('#') >= 0 || u.indexOf(' ') >= 0) {
      return tr('服务器地址不能包含空格、? 或 # 参数', 'Server URL cannot contain spaces, ?, or #');
    }
    const hostStart = u.indexOf('://') + 3;
    const slashAfterHost = u.indexOf('/', hostStart);
    const hostPart = slashAfterHost < 0 ? u.substring(hostStart) : u.substring(hostStart, slashAfterHost);
    if (hostPart.trim().length < 2) {
      return tr('请输入有效的服务器地址', 'Please enter a valid server URL');
    }
    const rp = remotePath.trim();
    if (rp.indexOf('\\') >= 0 || rp.indexOf('?') >= 0 || rp.indexOf('#') >= 0) {
      return tr('远程文件路径不能包含反斜杠、? 或 #', 'Remote path cannot contain backslashes, ?, or #');
    }
    const rpSegs = rp.split('/');
    for (let i = 0; i < rpSegs.length; i++) {
      if (rpSegs[i].trim() === '..') {
        return tr('远程文件路径不能包含上级目录 ..', 'Remote path cannot contain parent directory (..)');
      }
    }
    if (username.trim().length === 0) {
      return tr('请填写账号（用户名或邮箱）', 'Please enter your username or email');
    }
    return '';
  }

  /**
   * Resolves the canonical WebDAV target file URL from `serverUrl` + `remotePath`.
   * If `serverUrl` already ends with `.json`, uses it directly; otherwise joins normalized `remotePath`.
   */
  public static resolveRemoteFileUrl(serverUrl: string, remotePath: string): string {
    const normServer = WebDavSyncService.normalizeServerUrl(serverUrl);
    if (normServer.toLowerCase().endsWith('.json')) { return normServer; }
    const cleanBase = normServer.replace(/\/+$/, '');
    const rawRel = remotePath.trim().length > 0 ? remotePath.trim() : DEFAULT_WEBDAV_REMOTE_PATH;
    const segs = rawRel.split('/').filter((s: string) => s.trim().length > 0 && s.trim() !== '.' && s.trim() !== '..');
    const finalSegs = segs.length > 0 ? segs : DEFAULT_WEBDAV_REMOTE_PATH.split('/');
    const encoded = finalSegs.map((s: string) => encodeURIComponent(WebDavSyncService.safeDecodeSegment(s.trim()))).join('/');
    return `${cleanBase}/${encoded}`;
  }

  /**
   * Resolves the base collection URL for connection probing (always a directory, never a `.json` leaf).
   */
  public static resolveBaseCollectionUrl(serverUrl: string): string {
    const norm = WebDavSyncService.normalizeServerUrl(serverUrl);
    if (norm.toLowerCase().endsWith('.json')) {
      const lastSlash = norm.lastIndexOf('/');
      const schemeEnd = norm.indexOf('://');
      if (lastSlash > schemeEnd + 3) {
        return norm.substring(0, lastSlash + 1);
      }
    }
    return norm.endsWith('/') ? norm : `${norm}/`;
  }

  /**
   * Computes ordered parent collection URLs (relative to `serverUrl`) that may need `MKCOL`
   * before `PUT` succeeds (e.g., `https://dav.jianguoyun.com/dav/Molly/`).
   */
  public static buildParentCollectionUrls(serverUrl: string, remotePath: string): string[] {
    const normServer = WebDavSyncService.normalizeServerUrl(serverUrl);
    if (normServer.toLowerCase().endsWith('.json')) { return []; }
    const cleanBase = normServer.replace(/\/+$/, '');
    const rawRel = remotePath.trim().length > 0 ? remotePath.trim() : DEFAULT_WEBDAV_REMOTE_PATH;
    const segs = rawRel.split('/').filter((s: string) => s.trim().length > 0 && s.trim() !== '.' && s.trim() !== '..');
    if (segs.length <= 1) { return []; }
    const urls: string[] = [];
    let acc = cleanBase;
    for (let i = 0; i < segs.length - 1; i++) {
      acc = `${acc}/${encodeURIComponent(WebDavSyncService.safeDecodeSegment(segs[i].trim()))}`;
      urls.push(`${acc}/`);
    }
    return urls;
  }

  // ---- Hardware-backed Password Storage (@kit.AssetStoreKit) ----

  private static utf8ToBytes(str: string): Uint8Array {
    if (str.length === 0) { return new Uint8Array(0); }
    const out = new util.TextEncoder().encodeInto(str);
    return out !== undefined ? out : new Uint8Array(0);
  }

  private static bytesToUtf8(bytes: Uint8Array): string {
    if (bytes.byteLength === 0) { return ''; }
    return util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(bytes);
  }

  private static isAssetStoreAvailable(): boolean {
    try {
      return canIUse('SystemCapability.Security.Asset');
    } catch (_e) {
      return false;
    }
  }

  public static savePassword(password: string): boolean {
    WebDavSyncService.memoryFallbackPassword = password;
    if (!WebDavSyncService.isAssetStoreAvailable()) { return true; }
    const buildAttrs = (): asset.AssetMap => {
      const attrs: asset.AssetMap = new Map();
      attrs.set(asset.Tag.ALIAS, WebDavSyncService.utf8ToBytes(PASSWORD_ASSET_ALIAS));
      attrs.set(asset.Tag.SECRET, WebDavSyncService.utf8ToBytes(password));
      attrs.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
      attrs.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
      return attrs;
    };
    try {
      asset.addSync(buildAttrs());
      return true;
    } catch (_firstErr) {
      // Recover from corrupted/conflicting keystore asset by removing then re-adding once
      try {
        const q: asset.AssetMap = new Map();
        q.set(asset.Tag.ALIAS, WebDavSyncService.utf8ToBytes(PASSWORD_ASSET_ALIAS));
        asset.removeSync(q);
      } catch (_rmErr) {}
      try {
        asset.addSync(buildAttrs());
        return true;
      } catch (_retryErr) {
        return false;
      }
    }
  }

  public static loadPassword(): string {
    if (WebDavSyncService.isAssetStoreAvailable()) {
      try {
        const query: asset.AssetMap = new Map();
        query.set(asset.Tag.ALIAS, WebDavSyncService.utf8ToBytes(PASSWORD_ASSET_ALIAS));
        query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
        const list = asset.querySync(query);
        if (list && list.length > 0) {
          const secret = list[0].get(asset.Tag.SECRET) as Uint8Array | undefined;
          if (secret && secret.byteLength > 0) {
            const decoded = WebDavSyncService.bytesToUtf8(secret);
            WebDavSyncService.memoryFallbackPassword = decoded;
            return decoded;
          }
        }
      } catch (_e) {}
    }
    return WebDavSyncService.memoryFallbackPassword;
  }

  public static hasSavedPassword(): boolean {
    return WebDavSyncService.loadPassword().length > 0;
  }

  public static deletePassword(): void {
    WebDavSyncService.memoryFallbackPassword = '';
    if (!WebDavSyncService.isAssetStoreAvailable()) { return; }
    try {
      const query: asset.AssetMap = new Map();
      query.set(asset.Tag.ALIAS, WebDavSyncService.utf8ToBytes(PASSWORD_ASSET_ALIAS));
      asset.removeSync(query);
    } catch (_e) {}
  }

  // ---- Pure O(N) 3-Way LWW + Tombstone Merge Engine ----

  public static pruneTombstones(tombstones: WebDavTombstone[], nowMs: number = Date.now()): WebDavTombstone[] {
    const cutoff = nowMs - TOMBSTONE_TTL_MS;
    const byKey: Map<string, number> = new Map<string, number>();
    for (let i = 0; i < tombstones.length; i++) {
      const t = tombstones[i];
      if (!t || typeof t.key !== 'string' || t.key.length === 0) { continue; }
      if (!Number.isFinite(t.deletedAt) || t.deletedAt < cutoff) { continue; }
      const prev = byKey.get(t.key);
      if (prev === undefined || t.deletedAt > prev) {
        byKey.set(t.key, t.deletedAt);
      }
    }
    const out: WebDavTombstone[] = [];
    byKey.forEach((deletedAt: number, key: string) => {
      out.push({ key, deletedAt });
    });
    out.sort((a: WebDavTombstone, b: WebDavTombstone) => b.deletedAt - a.deletedAt);
    return out.length > MAX_TOMBSTONES ? out.slice(0, MAX_TOMBSTONES) : out;
  }

  public static recordDeletionTombstone(
    tombstones: WebDavTombstone[],
    url: string,
    deletedAt: number = Date.now()
  ): WebDavTombstone[] {
    const key = BookmarkPortabilityService.normalizeDedupKey(url);
    if (key.length === 0) { return tombstones; }
    const next = tombstones.slice();
    next.push({ key, deletedAt });
    return WebDavSyncService.pruneTombstones(next, deletedAt);
  }

  /**
   * Computes a safe LWW `updatedAt` timestamp for a newly added, edited, or restored bookmark
   * that is strictly greater than any existing tombstone for the same normalized URL key
   * (resilient against NTP clock skew and same-millisecond delete/re-add races).
   */
  public static resolveEffectiveUpdatedAt(
    tombstones: WebDavTombstone[],
    url: string,
    nowMs: number = Date.now()
  ): number {
    const key = BookmarkPortabilityService.normalizeDedupKey(url);
    let maxDeleted = 0;
    for (let i = 0; i < tombstones.length; i++) {
      if (tombstones[i].key === key && tombstones[i].deletedAt > maxDeleted) {
        maxDeleted = tombstones[i].deletedAt;
      }
    }
    return maxDeleted >= nowMs ? maxDeleted + 1 : nowMs;
  }

  public static toEntries(bookmarks: BookmarkItem[]): WebDavBookmarkEntry[] {
    const byKey: Map<string, WebDavBookmarkEntry> = new Map<string, WebDavBookmarkEntry>();
    for (let i = 0; i < bookmarks.length && byKey.size < MAX_BOOKMARKS_SYNC; i++) {
      const bm = bookmarks[i];
      const url = (bm.url || '').trim();
      if (url.length === 0) { continue; }
      const key = BookmarkPortabilityService.normalizeDedupKey(url);
      if (key.length === 0) { continue; }
      const createdAt = Number.isFinite(bm.createdAt) && bm.createdAt > 0 ? Math.floor(bm.createdAt) : 0;
      const updatedAt = (typeof bm.updatedAt === 'number' && Number.isFinite(bm.updatedAt) && bm.updatedAt > 0)
        ? Math.floor(bm.updatedAt) : createdAt;
      const folder = BookmarkPortabilityService.normalizeFolderPath(bm.folder);
      const title = UrlHelper.displayTitle(bm.title, url, url);
      const candidate: WebDavBookmarkEntry = { key, title, url, folder, createdAt, updatedAt };
      const prev = byKey.get(key);
      if (prev === undefined || candidate.updatedAt > prev.updatedAt ||
        (candidate.updatedAt === prev.updatedAt && candidate.folder.length > prev.folder.length)) {
        byKey.set(key, candidate);
      }
    }
    const out: WebDavBookmarkEntry[] = [];
    byKey.forEach((entry: WebDavBookmarkEntry) => { out.push(entry); });
    out.sort((a: WebDavBookmarkEntry, b: WebDavBookmarkEntry) => {
      if (b.createdAt !== a.createdAt) { return b.createdAt - a.createdAt; }
      return a.key < b.key ? -1 : (a.key > b.key ? 1 : 0);
    });
    return out;
  }

  public static serializePayload(
    bookmarks: BookmarkItem[],
    tombstones: WebDavTombstone[],
    deviceId: string,
    nowMs: number = Date.now()
  ): string {
    const payload: WebDavBookmarkPayload = {
      schema: WEBDAV_SCHEMA_V1,
      updatedAt: nowMs,
      deviceId,
      bookmarks: WebDavSyncService.toEntries(bookmarks),
      tombstones: WebDavSyncService.pruneTombstones(tombstones, nowMs)
    };
    return JSON.stringify(payload);
  }

  public static parseRemotePayload(raw: string): WebDavBookmarkPayload | null {
    const trimmed = raw.trim();
    if (trimmed.length === 0 || trimmed.length > MAX_PAYLOAD_BYTES) { return null; }
    try {
      const obj = JSON.parse(trimmed) as WebDavBookmarkPayload;
      if (!obj || obj.schema !== WEBDAV_SCHEMA_V1 || !Array.isArray(obj.bookmarks)) {
        return null;
      }
      const bookmarks: WebDavBookmarkEntry[] = [];
      for (let i = 0; i < obj.bookmarks.length && bookmarks.length < MAX_BOOKMARKS_SYNC; i++) {
        const b = obj.bookmarks[i];
        if (!b || typeof b.url !== 'string' || b.url.trim().length === 0) { continue; }
        const url = b.url.trim();
        const key = (typeof b.key === 'string' && b.key.length > 0)
          ? b.key : BookmarkPortabilityService.normalizeDedupKey(url);
        const createdAt = typeof b.createdAt === 'number' && Number.isFinite(b.createdAt) ? Math.floor(b.createdAt) : 0;
        const updatedAt = typeof b.updatedAt === 'number' && Number.isFinite(b.updatedAt) ? Math.floor(b.updatedAt) : createdAt;
        const folder = typeof b.folder === 'string' ? BookmarkPortabilityService.normalizeFolderPath(b.folder) : '';
        const title = typeof b.title === 'string' && b.title.trim().length > 0 ? b.title.trim() : UrlHelper.displayTitle('', url, url);
        bookmarks.push({ key, title, url, folder, createdAt, updatedAt });
      }
      const rawTombs = Array.isArray(obj.tombstones) ? obj.tombstones : [];
      const tombstones: WebDavTombstone[] = [];
      for (let i = 0; i < rawTombs.length && tombstones.length < MAX_TOMBSTONES; i++) {
        const t = rawTombs[i];
        if (t && typeof t.key === 'string' && t.key.length > 0 && typeof t.deletedAt === 'number' && Number.isFinite(t.deletedAt)) {
          tombstones.push({ key: t.key, deletedAt: Math.floor(t.deletedAt) });
        }
      }
      return {
        schema: WEBDAV_SCHEMA_V1,
        updatedAt: typeof obj.updatedAt === 'number' && Number.isFinite(obj.updatedAt) ? obj.updatedAt : 0,
        deviceId: typeof obj.deviceId === 'string' ? obj.deviceId : '',
        bookmarks,
        tombstones
      };
    } catch (_e) {
      return null;
    }
  }

  /**
   * Deterministic canonical fingerprint of bookmark + tombstone contents (independent of `updatedAt` envelope timestamp),
   * used to skip redundant `PUT` uploads and detect unpushed local edits across app restarts.
   */
  public static computeContentFingerprint(entries: WebDavBookmarkEntry[], tombstones: WebDavTombstone[]): string {
    const sortedEntries = entries.slice().sort((a: WebDavBookmarkEntry, b: WebDavBookmarkEntry) =>
      a.key < b.key ? -1 : (a.key > b.key ? 1 : 0)
    );
    const sortedTombs = tombstones.slice().sort((a: WebDavTombstone, b: WebDavTombstone) =>
      a.key < b.key ? -1 : (a.key > b.key ? 1 : 0)
    );
    let h = 2166136261;
    const feed = (s: string): void => {
      for (let i = 0; i < s.length; i++) {
        h ^= s.charCodeAt(i);
        h = Math.imul(h, 16777619) >>> 0;
      }
    };
    feed(`B:${sortedEntries.length}|`);
    for (let i = 0; i < sortedEntries.length; i++) {
      const e = sortedEntries[i];
      feed(`${e.key}\u0001${e.title}\u0001${e.url}\u0001${e.folder}\u0001${e.createdAt}\u0001${e.updatedAt}\u0002`);
    }
    feed(`T:${sortedTombs.length}|`);
    for (let i = 0; i < sortedTombs.length; i++) {
      const t = sortedTombs[i];
      feed(`${t.key}\u0001${t.deletedAt}\u0002`);
    }
    return `${sortedEntries.length}_${sortedTombs.length}_${h.toString(16)}`;
  }

  public static computeLocalFingerprint(bookmarks: BookmarkItem[], tombstones: WebDavTombstone[], nowMs: number = Date.now()): string {
    return WebDavSyncService.computeContentFingerprint(
      WebDavSyncService.toEntries(bookmarks),
      WebDavSyncService.pruneTombstones(tombstones, nowMs)
    );
  }

  private static pickWinningEntry(local: WebDavBookmarkEntry | undefined, remote: WebDavBookmarkEntry | undefined): WebDavBookmarkEntry | undefined {
    if (local === undefined) { return remote; }
    if (remote === undefined) { return local; }
    if (remote.updatedAt > local.updatedAt) { return remote; }
    if (local.updatedAt > remote.updatedAt) { return local; }
    if (remote.folder.length > local.folder.length) { return remote; }
    if (local.folder.length > remote.folder.length) { return local; }
    return remote.title.length > local.title.length ? remote : local;
  }

  /**
   * Pure O(N) 3-way LWW + Tombstone bookmark merge.
   * Preserves local item IDs whenever possible so ArkUI LazyForEach keys remain rock-steady.
   */
  public static mergeBookmarks(
    localBookmarks: BookmarkItem[],
    localTombstones: WebDavTombstone[],
    remotePayload: WebDavBookmarkPayload | null,
    nowMs: number = Date.now()
  ): WebDavMergeOutput {
    const localEntries = WebDavSyncService.toEntries(localBookmarks);
    const localByKey: Map<string, WebDavBookmarkEntry> = new Map<string, WebDavBookmarkEntry>();
    const localIdByKey: Map<string, string> = new Map<string, string>();
    for (let i = 0; i < localBookmarks.length; i++) {
      const k = BookmarkPortabilityService.normalizeDedupKey(localBookmarks[i].url);
      if (k.length > 0 && !localIdByKey.has(k)) { localIdByKey.set(k, localBookmarks[i].id); }
    }
    for (let i = 0; i < localEntries.length; i++) { localByKey.set(localEntries[i].key, localEntries[i]); }

    const remoteEntries = remotePayload !== null ? remotePayload.bookmarks : [];
    const remoteByKey: Map<string, WebDavBookmarkEntry> = new Map<string, WebDavBookmarkEntry>();
    for (let i = 0; i < remoteEntries.length; i++) { remoteByKey.set(remoteEntries[i].key, remoteEntries[i]); }

    const combinedTombs: WebDavTombstone[] = localTombstones.slice();
    if (remotePayload !== null) {
      for (let i = 0; i < remotePayload.tombstones.length; i++) {
        combinedTombs.push(remotePayload.tombstones[i]);
      }
    }
    const mergedTombs = WebDavSyncService.pruneTombstones(combinedTombs, nowMs);
    const tombByKey: Map<string, number> = new Map<string, number>();
    for (let i = 0; i < mergedTombs.length; i++) { tombByKey.set(mergedTombs[i].key, mergedTombs[i].deletedAt); }

    const allKeys: Set<string> = new Set<string>();
    localByKey.forEach((_v: WebDavBookmarkEntry, k: string) => { allKeys.add(k); });
    remoteByKey.forEach((_v: WebDavBookmarkEntry, k: string) => { allKeys.add(k); });

    const winningEntries: WebDavBookmarkEntry[] = [];
    let addedToLocal = 0;
    let removedFromLocal = 0;
    let updatedInLocal = 0;

    allKeys.forEach((key: string) => {
      const loc = localByKey.get(key);
      const rem = remoteByKey.get(key);
      const winner = WebDavSyncService.pickWinningEntry(loc, rem);
      if (winner === undefined) { return; }
      const deletedAt = tombByKey.get(key);
      if (deletedAt !== undefined && deletedAt > winner.updatedAt) {
        if (loc !== undefined) { removedFromLocal++; }
        return;
      }
      winningEntries.push(winner);
      if (loc === undefined) {
        addedToLocal++;
      } else if (loc.title !== winner.title || loc.url !== winner.url || loc.folder !== winner.folder || loc.updatedAt !== winner.updatedAt) {
        updatedInLocal++;
      }
    });

    winningEntries.sort((a: WebDavBookmarkEntry, b: WebDavBookmarkEntry) => {
      if (b.createdAt !== a.createdAt) { return b.createdAt - a.createdAt; }
      return a.key < b.key ? -1 : (a.key > b.key ? 1 : 0);
    });

    const mergedBookmarks: BookmarkItem[] = [];
    for (let i = 0; i < winningEntries.length && mergedBookmarks.length < MAX_BOOKMARKS_SYNC; i++) {
      const e = winningEntries[i];
      const existingId = localIdByKey.get(e.key);
      const item: BookmarkItem = {
        id: existingId !== undefined ? existingId : `bm_dav_${nowMs}_${i}`,
        title: e.title,
        url: e.url,
        createdAt: e.createdAt > 0 ? e.createdAt : nowMs,
        updatedAt: e.updatedAt > 0 ? e.updatedAt : (e.createdAt > 0 ? e.createdAt : nowMs)
      };
      if (e.folder.length > 0) { item.folder = e.folder; }
      mergedBookmarks.push(item);
    }

    const localFp = WebDavSyncService.computeContentFingerprint(localEntries, WebDavSyncService.pruneTombstones(localTombstones, nowMs));
    const remoteFp = remotePayload !== null
      ? WebDavSyncService.computeContentFingerprint(remoteEntries, WebDavSyncService.pruneTombstones(remotePayload.tombstones, nowMs))
      : '';
    const mergedFp = WebDavSyncService.computeContentFingerprint(winningEntries, mergedTombs);

    return {
      bookmarks: mergedBookmarks,
      tombstones: mergedTombs,
      localChanged: localFp !== mergedFp,
      remoteChanged: remotePayload === null || remoteFp !== mergedFp,
      addedToLocal,
      removedFromLocal,
      updatedInLocal,
      uploadedCount: mergedBookmarks.length,
      fingerprint: mergedFp
    };
  }

  // ---- HTTP / RCP WebDAV Transport ----

  private static encodeBasicAuth(username: string, password: string): string {
    const helper = new util.Base64Helper();
    const bytes = WebDavSyncService.utf8ToBytes(`${username}:${password}`);
    return `Basic ${helper.encodeToStringSync(bytes)}`;
  }

  private static extractHeader(headers: Object | undefined, targetName: string): string {
    if (!headers) { return ''; }
    const lowerTarget = targetName.toLowerCase();
    const rec = headers as Record<string, Object>;
    const keys = Object.keys(rec);
    for (let i = 0; i < keys.length; i++) {
      if (keys[i].toLowerCase() === lowerTarget) {
        const val = rec[keys[i]];
        if (typeof val === 'string') { return val.trim(); }
        if (Array.isArray(val) && val.length > 0 && typeof val[0] === 'string') { return (val[0] as string).trim(); }
      }
    }
    return '';
  }

  private static isRcpAvailable(): boolean {
    try {
      return canIUse('SystemCapability.Collaboration.RemoteCommunication');
    } catch (_e) {
      return false;
    }
  }

  public static cancelActive(): void {
    const sessions: rcp.Session[] = [];
    WebDavSyncService.activeRcpSessions.forEach((s: rcp.Session) => { sessions.push(s); });
    WebDavSyncService.activeRcpSessions.clear();
    for (let i = 0; i < sessions.length; i++) {
      try { sessions[i].cancel(); } catch (_e) {}
      try { sessions[i].close(); } catch (_e) {}
    }

    const reqs: http.HttpRequest[] = [];
    WebDavSyncService.activeHttpReqs.forEach((r: http.HttpRequest) => { reqs.push(r); });
    WebDavSyncService.activeHttpReqs.clear();
    for (let i = 0; i < reqs.length; i++) {
      try { reqs[i].destroy(); } catch (_e) {}
    }
  }

  private static async sendRequest(
    method: string,
    targetUrl: string,
    headers: Record<string, string>,
    body?: string
  ): Promise<DavHttpResponse> {
    if (WebDavSyncService.isRcpAvailable()) {
      return WebDavSyncService.sendViaRcp(method, targetUrl, headers, body);
    }
    return WebDavSyncService.sendViaHttp(method, targetUrl, headers, body);
  }

  private static async sendViaRcp(
    method: string,
    targetUrl: string,
    headers: Record<string, string>,
    body?: string
  ): Promise<DavHttpResponse> {
    let session: rcp.Session | null = null;
    let req: rcp.Request | null = null;
    let exceededSizeLimit = false;
    try {
      session = rcp.createSession({
        requestConfiguration: {
          transfer: {
            timeout: {
              connectMs: REQUEST_TIMEOUT_MS,
              transferMs: REQUEST_TIMEOUT_MS
            }
          },
          tracing: {
            httpEventsHandler: {
              onHeaderReceive: (respHeaders: rcp.ResponseHeaders) => {
                const lenStr = WebDavSyncService.extractHeader(respHeaders, 'content-length');
                const contentLen = lenStr.length > 0 ? Number(lenStr) : 0;
                if (Number.isFinite(contentLen) && contentLen > MAX_PAYLOAD_BYTES) {
                  exceededSizeLimit = true;
                  try { session?.cancel(req !== null ? req : undefined); } catch (_e) {}
                }
              },
              onDownloadProgress: (totalSize: number, transferredSize: number) => {
                if (totalSize > MAX_PAYLOAD_BYTES || transferredSize > MAX_PAYLOAD_BYTES) {
                  exceededSizeLimit = true;
                  try { session?.cancel(req !== null ? req : undefined); } catch (_e) {}
                }
              }
            }
          }
        }
      });
      WebDavSyncService.activeRcpSessions.add(session);
      const reqHeaders: rcp.RequestHeaders = {};
      const hKeys = Object.keys(headers);
      for (let i = 0; i < hKeys.length; i++) {
        reqHeaders[hKeys[i]] = headers[hKeys[i]];
      }
      req = new rcp.Request(targetUrl, method as rcp.HttpMethod, reqHeaders, body);
      const resp = await session.fetch(req);
      let text = '';
      try {
        const s = resp.toString();
        if (s !== null) { text = s; }
      } catch (_e) {}
      if (exceededSizeLimit || text.length > MAX_PAYLOAD_BYTES) {
        return {
          statusCode: 0, body: '', etag: '', davHeader: '', allowHeader: '',
          networkError: tr('云端文件超过 4 MB 限制，已中止同步以保护内存', 'Remote file exceeds 4 MB limit; sync aborted to protect memory')
        };
      }
      return {
        statusCode: resp.statusCode,
        body: text,
        etag: WebDavSyncService.extractHeader(resp.headers, 'etag'),
        davHeader: WebDavSyncService.extractHeader(resp.headers, 'dav'),
        allowHeader: WebDavSyncService.extractHeader(resp.headers, 'allow'),
        networkError: ''
      };
    } catch (err) {
      return {
        statusCode: 0,
        body: '',
        etag: '',
        davHeader: '',
        allowHeader: '',
        networkError: exceededSizeLimit
          ? tr('云端文件超过 4 MB 限制，已中止同步以保护内存', 'Remote file exceeds 4 MB limit; sync aborted to protect memory')
          : WebDavSyncService.formatNetworkError(err)
      };
    } finally {
      if (session !== null) {
        WebDavSyncService.activeRcpSessions.delete(session);
        try { session.close(); } catch (_e) {}
      }
    }
  }

  private static async sendViaHttp(
    method: string,
    targetUrl: string,
    headers: Record<string, string>,
    body?: string
  ): Promise<DavHttpResponse> {
    let httpMethod: http.RequestMethod = http.RequestMethod.GET;
    let customMethodName = '';
    if (method === 'PUT') { httpMethod = http.RequestMethod.PUT; }
    else if (method === 'OPTIONS') { httpMethod = http.RequestMethod.OPTIONS; }
    else if (method === 'HEAD') { httpMethod = http.RequestMethod.HEAD; }
    else if (method === 'DELETE') { httpMethod = http.RequestMethod.DELETE; }
    else if (method === 'MKCOL' || method === 'PROPFIND') {
      if (deviceInfo.sdkApiVersion >= 23) {
        customMethodName = method;
      } else {
        return { statusCode: 405, body: '', etag: '', davHeader: '', allowHeader: '', networkError: '' };
      }
    } else if (method !== 'GET') {
      return { statusCode: 405, body: '', etag: '', davHeader: '', allowHeader: '', networkError: '' };
    }

    const req = http.createHttp();
    WebDavSyncService.activeHttpReqs.add(req);
    try {
      const opts: http.HttpRequestOptions = {
        method: httpMethod,
        header: headers,
        extraData: body,
        expectDataType: http.HttpDataType.STRING,
        usingCache: false,
        connectTimeout: REQUEST_TIMEOUT_MS,
        readTimeout: REQUEST_TIMEOUT_MS,
        maxLimit: MAX_PAYLOAD_BYTES
      };
      if (customMethodName.length > 0 && deviceInfo.sdkApiVersion >= 23) {
        if (deviceInfo.apiAvailable(23)) {
          opts.customMethod = customMethodName;
        }
      }
      const resp = await req.request(targetUrl, opts);
      return {
        statusCode: resp.responseCode,
        body: typeof resp.result === 'string' ? resp.result : '',
        etag: WebDavSyncService.extractHeader(resp.header, 'etag'),
        davHeader: WebDavSyncService.extractHeader(resp.header, 'dav'),
        allowHeader: WebDavSyncService.extractHeader(resp.header, 'allow'),
        networkError: ''
      };
    } catch (err) {
      return {
        statusCode: 0,
        body: '',
        etag: '',
        davHeader: '',
        allowHeader: '',
        networkError: WebDavSyncService.formatNetworkError(err)
      };
    } finally {
      WebDavSyncService.activeHttpReqs.delete(req);
      try { req.destroy(); } catch (_e) {}
    }
  }

  private static formatNetworkError(err: Object): string {
    const raw = `${err}`.toLowerCase();
    if (raw.indexOf('1007900201') >= 0 || raw.indexOf('plaintext') >= 0 || raw.indexOf('cleartext') >= 0) {
      return tr('系统拦截了明文 HTTP 传输，请改用 HTTPS 地址或检查局域网安全策略', 'Cleartext HTTP blocked by system; use HTTPS or check LAN security policy');
    }
    if (raw.indexOf('timeout') >= 0 || raw.indexOf('timed out') >= 0 || raw.indexOf('1007900028') >= 0) {
      return tr('连接超时，请检查网络或服务器地址', 'Connection timed out; check your network or server URL');
    }
    if (raw.indexOf('ssl') >= 0 || raw.indexOf('tls') >= 0 || raw.indexOf('cert') >= 0) {
      return tr('HTTPS 证书校验失败，请检查服务器证书', 'HTTPS certificate verification failed; check the server certificate');
    }
    if (raw.indexOf('dns') >= 0 || raw.indexOf('resolve') >= 0 || raw.indexOf('host') >= 0) {
      return tr('无法解析服务器域名，请检查地址与网络连接', 'Could not resolve server host; check URL and network');
    }
    return tr('网络连接失败，请检查服务器地址与网络状态', 'Network connection failed; check server URL and connection');
  }

  public static describeHttpFailure(statusCode: number, preset: WebDavPresetId, networkError: string): string {
    if (networkError.length > 0) { return networkError; }
    if (statusCode === 401) {
      return preset === 'jianguoyun'
        ? tr('鉴权失败（401）：坚果云请使用「第三方应用密码」而非登录密码', 'Authentication failed (401): use a Jianguoyun app password instead of your login password')
        : tr('账号或密码错误（401），请核对凭据', 'Invalid username or password (401)');
    }
    if (statusCode === 403) { return tr('没有目录读写权限（403），请检查账户权限或远程路径', 'Access denied (403); check account permissions or remote path'); }
    if (statusCode === 404) { return tr('服务器路径不存在（404），请检查 WebDAV 地址是否正确', 'Server path not found (404); check the WebDAV URL'); }
    if (statusCode === 405) { return tr('服务器不支持 WebDAV 写入（405），请确认地址指向 WebDAV 目录', 'WebDAV write not supported (405); ensure the URL points to a WebDAV folder'); }
    if (statusCode === 409) { return tr('远程父目录不存在且无法自动创建（409），请先在网盘中创建目录', 'Remote parent folder missing and could not be created (409); create it first'); }
    if (statusCode === 412) { return tr('云端书签已被其他设备更新（412），请重试同步', 'Cloud bookmarks were updated by another device (412); please retry'); }
    if (statusCode === 423) { return tr('云端文件被锁定（423），请稍后再试', 'Cloud file is locked (423); please try again later'); }
    if (statusCode === 507) { return tr('云端网盘存储空间不足（507）', 'Insufficient cloud storage space (507)'); }
    if (statusCode >= 500) { return tr(`WebDAV 服务器异常（${statusCode}），请稍后重试`, `WebDAV server error (${statusCode}); please try again later`); }
    return tr(`请求失败（HTTP ${statusCode}）`, `Request failed (HTTP ${statusCode})`);
  }

  private static async ensureParentCollections(
    cfg: WebDavSyncConfig,
    authHeader: string
  ): Promise<void> {
    const parents = WebDavSyncService.buildParentCollectionUrls(cfg.serverUrl, cfg.remotePath);
    for (let i = 0; i < parents.length; i++) {
      const headers: Record<string, string> = {
        'Authorization': authHeader,
        'User-Agent': 'MollyBrowser/WebDAV'
      };
      await WebDavSyncService.sendRequest('MKCOL', parents[i], headers);
    }
  }

  /**
   * Tests WebDAV server reachability and authentication without mutating remote data.
   */
  public static async testConnection(cfg: WebDavSyncConfig, password: string): Promise<WebDavTestResult> {
    const validationErr = WebDavSyncService.validateConfig(cfg.serverUrl, cfg.remotePath, cfg.username);
    if (validationErr.length > 0) { return { ok: false, message: validationErr, statusCode: 0 }; }
    if (password.length === 0) { return { ok: false, message: tr('请输入 WebDAV 密码或应用专用密码', 'Please enter your WebDAV or app password'), statusCode: 0 }; }

    const authHeader = WebDavSyncService.encodeBasicAuth(cfg.username.trim(), password);
    const fileUrl = WebDavSyncService.resolveRemoteFileUrl(cfg.serverUrl, cfg.remotePath);
    const baseUrl = WebDavSyncService.resolveBaseCollectionUrl(cfg.serverUrl);
    const headers: Record<string, string> = {
      'Authorization': authHeader,
      'User-Agent': 'MollyBrowser/WebDAV'
    };

    const probe = await WebDavSyncService.sendRequest('HEAD', fileUrl, headers);
    if (probe.networkError.length > 0) {
      return { ok: false, message: probe.networkError, statusCode: 0 };
    }
    if (probe.statusCode === 200 || probe.statusCode === 204) {
      return { ok: true, message: tr('连接成功，已检测到云端书签文件，可随时同步', 'Connected; cloud bookmark file found and ready to sync'), statusCode: probe.statusCode };
    }
    if (probe.statusCode === 404 || probe.statusCode === 405) {
      const baseProbe = await WebDavSyncService.sendRequest('OPTIONS', baseUrl, headers);
      if (baseProbe.networkError.length > 0) {
        return { ok: false, message: baseProbe.networkError, statusCode: 0 };
      }
      let needPropfindVerify = baseProbe.statusCode === 405;
      if (baseProbe.statusCode >= 200 && baseProbe.statusCode < 300) {
        const allowUpper = baseProbe.allowHeader.toUpperCase();
        const looksWebDav = baseProbe.davHeader.length > 0 ||
          allowUpper.indexOf('PUT') >= 0 || allowUpper.indexOf('MKCOL') >= 0 || allowUpper.indexOf('PROPFIND') >= 0;
        if (looksWebDav) {
          return {
            ok: true,
            message: probe.statusCode === 404
              ? tr('连接成功，首次同步将自动在云端创建书签文件', 'Connected; bookmark file will be created on first sync')
              : tr('连接成功，可正常执行书签同步', 'Connected and ready to sync bookmarks'),
            statusCode: baseProbe.statusCode
          };
        }
        if (baseProbe.allowHeader.length > 0) {
          return { ok: false, message: tr('目标地址似乎不是 WebDAV 目录（未声明 PUT/WebDAV 能力）', 'URL does not appear to be a WebDAV folder (PUT/WebDAV not advertised)'), statusCode: baseProbe.statusCode };
        }
        // 2xx OPTIONS with neither DAV nor Allow headers (e.g. generic CORS endpoint): verify via PROPFIND Depth:0
        needPropfindVerify = true;
      }
      // Strict WebDAV servers that disallow OPTIONS (405) or strip DAV/Allow headers: confirm with PROPFIND Depth:0
      if (needPropfindVerify) {
        const propHeaders: Record<string, string> = {
          'Authorization': authHeader,
          'Depth': '0',
          'User-Agent': 'MollyBrowser/WebDAV'
        };
        const prop = await WebDavSyncService.sendRequest('PROPFIND', baseUrl, propHeaders);
        if (prop.networkError.length === 0 && (prop.statusCode === 207 || (prop.statusCode >= 200 && prop.statusCode < 300))) {
          return {
            ok: true,
            message: probe.statusCode === 404
              ? tr('连接成功，首次同步将自动在云端创建书签文件', 'Connected; bookmark file will be created on first sync')
              : tr('连接成功，可正常执行书签同步', 'Connected and ready to sync bookmarks'),
            statusCode: prop.statusCode
          };
        }
        if (prop.networkError.length === 0 && (prop.statusCode === 405 || prop.statusCode === 501)) {
          return { ok: false, message: tr('目标地址似乎不是 WebDAV 目录（服务器不支持 PROPFIND）', 'URL does not appear to be a WebDAV folder (PROPFIND unsupported)'), statusCode: prop.statusCode };
        }
        return {
          ok: false,
          message: WebDavSyncService.describeHttpFailure(prop.statusCode, cfg.preset, prop.networkError),
          statusCode: prop.statusCode
        };
      }
      return {
        ok: false,
        message: WebDavSyncService.describeHttpFailure(baseProbe.statusCode, cfg.preset, ''),
        statusCode: baseProbe.statusCode
      };
    }
    return {
      ok: false,
      message: WebDavSyncService.describeHttpFailure(probe.statusCode, cfg.preset, ''),
      statusCode: probe.statusCode
    };
  }

  /**
   * Executes an atomic, single-file WebDAV sync:
   * - `merge`: ETag 304 fast-path (with fingerprint dirty safeguard) -> 3-way LWW + Tombstone merge ->
   *   conditional strong-ETag `PUT` (with `MKCOL` auto-mkdir & `412` single re-merge retry).
   * - `force_push`: uploads current local snapshot directly to remote.
   * - `force_pull`: downloads remote snapshot and replaces local bookmarks cleanly.
   */
  public static async syncBookmarks(
    cfg: WebDavSyncConfig,
    password: string,
    localBookmarks: BookmarkItem[],
    localTombstones: WebDavTombstone[],
    localDirty: boolean,
    mode: WebDavSyncMode = 'merge'
  ): Promise<WebDavSyncResult> {
    const nowMs = Date.now();
    const fail = (err: string): WebDavSyncResult => ({
      ok: false, notModified: false, bookmarks: localBookmarks, tombstones: localTombstones,
      localChanged: false, etag: cfg.lastEtag, fingerprint: cfg.lastSyncedFingerprint,
      syncedAt: cfg.lastSyncAt, summary: '', error: err
    });

    const validationErr = WebDavSyncService.validateConfig(cfg.serverUrl, cfg.remotePath, cfg.username);
    if (validationErr.length > 0) { return fail(validationErr); }
    if (password.length === 0) { return fail(tr('未找到已保存的 WebDAV 密码，请重新输入', 'Saved WebDAV password not found; please enter it again')); }

    const authHeader = WebDavSyncService.encodeBasicAuth(cfg.username.trim(), password);
    const fileUrl = WebDavSyncService.resolveRemoteFileUrl(cfg.serverUrl, cfg.remotePath);
    const deviceId = WebDavSyncService.ensureDeviceId(cfg.deviceId);
    const currentLocalFp = WebDavSyncService.computeLocalFingerprint(localBookmarks, localTombstones, nowMs);
    const hasUnsyncedLocalChanges = localDirty || cfg.localDirty ||
      (cfg.lastSyncedFingerprint.length > 0 && currentLocalFp !== cfg.lastSyncedFingerprint);

    // 1. Force Push path
    if (mode === 'force_push') {
      const pruned = WebDavSyncService.pruneTombstones(localTombstones, nowMs);
      const body = WebDavSyncService.serializePayload(localBookmarks, pruned, deviceId, nowMs);
      const putRes = await WebDavSyncService.putWithAutoMkcol(cfg, fileUrl, authHeader, body, '');
      if (putRes.networkError.length > 0 || putRes.statusCode < 200 || putRes.statusCode >= 300) {
        return fail(WebDavSyncService.describeHttpFailure(putRes.statusCode, cfg.preset, putRes.networkError));
      }
      return {
        ok: true, notModified: false, bookmarks: localBookmarks, tombstones: pruned,
        localChanged: false, etag: putRes.etag, fingerprint: currentLocalFp, syncedAt: nowMs,
        summary: tr(`已上传覆盖云端（共 ${localBookmarks.length} 条书签）`, `Uploaded to cloud (${localBookmarks.length} bookmarks)`), error: ''
      };
    }

    // 2. Fetch remote (with If-None-Match ETag fast-path for regular merge)
    const getHeaders: Record<string, string> = {
      'Authorization': authHeader,
      'Accept': 'application/json',
      'User-Agent': 'MollyBrowser/WebDAV'
    };
    if (mode === 'merge' && cfg.lastEtag.length > 0) {
      getHeaders['If-None-Match'] = cfg.lastEtag;
    }

    let getRes = await WebDavSyncService.sendRequest('GET', fileUrl, getHeaders);
    if (getRes.networkError.length > 0) {
      return fail(getRes.networkError);
    }

    // 2a. 304 Not Modified fast-path!
    if (mode === 'merge' && getRes.statusCode === 304) {
      if (!hasUnsyncedLocalChanges) {
        return {
          ok: true, notModified: true, bookmarks: localBookmarks, tombstones: localTombstones,
          localChanged: false, etag: getRes.etag.length > 0 ? getRes.etag : cfg.lastEtag,
          fingerprint: currentLocalFp, syncedAt: nowMs,
          summary: tr(`已是最新（共 ${localBookmarks.length} 条书签）`, `Up to date (${localBookmarks.length} bookmarks)`), error: ''
        };
      }
      // Remote unchanged, local has pending edits -> upload with strong If-Match if available
      const pruned = WebDavSyncService.pruneTombstones(localTombstones, nowMs);
      const body = WebDavSyncService.serializePayload(localBookmarks, pruned, deviceId, nowMs);
      const strongEtag = WebDavSyncService.isStrongEtag(cfg.lastEtag) ? cfg.lastEtag : '';
      const putRes = await WebDavSyncService.putWithAutoMkcol(cfg, fileUrl, authHeader, body, strongEtag);
      if (putRes.networkError.length === 0 && putRes.statusCode >= 200 && putRes.statusCode < 300) {
        return {
          ok: true, notModified: false, bookmarks: localBookmarks, tombstones: pruned,
          localChanged: false, etag: putRes.etag, fingerprint: currentLocalFp, syncedAt: nowMs,
          summary: tr(`已同步至云端（共 ${localBookmarks.length} 条书签）`, `Synced to cloud (${localBookmarks.length} bookmarks)`), error: ''
        };
      }
      // If 412 Precondition Failed, another device updated concurrently -> re-GET without If-None-Match and merge
      if (putRes.statusCode === 412) {
        const freshHeaders: Record<string, string> = {
          'Authorization': authHeader, 'Accept': 'application/json', 'User-Agent': 'MollyBrowser/WebDAV'
        };
        getRes = await WebDavSyncService.sendRequest('GET', fileUrl, freshHeaders);
        if (getRes.networkError.length > 0) { return fail(getRes.networkError); }
      } else {
        return fail(WebDavSyncService.describeHttpFailure(putRes.statusCode, cfg.preset, putRes.networkError));
      }
    }

    // 2b. Parse remote payload (or handle 404 first-time init)
    let remotePayload: WebDavBookmarkPayload | null = null;
    let remoteEtag = getRes.etag;

    if (getRes.statusCode === 404) {
      if (mode === 'force_pull') {
        return fail(tr('云端尚未找到书签备份文件（404）', 'Cloud bookmark backup not found (404)'));
      }
      remotePayload = null;
      remoteEtag = '';
    } else if (getRes.statusCode >= 200 && getRes.statusCode < 300) {
      if (getRes.body.trim().length > 0) {
        remotePayload = WebDavSyncService.parseRemotePayload(getRes.body);
        if (remotePayload === null) {
          return fail(tr('云端文件格式不是 Molly 书签数据，已中止同步以保护该文件', 'Remote file is not Molly bookmark data; sync aborted to protect it'));
        }
      }
    } else {
      return fail(WebDavSyncService.describeHttpFailure(getRes.statusCode, cfg.preset, ''));
    }

    // 3. Force Pull path
    if (mode === 'force_pull') {
      if (remotePayload === null) { return fail(tr('云端书签文件为空', 'Cloud bookmark file is empty')); }
      const pulledBookmarks: BookmarkItem[] = [];
      for (let i = 0; i < remotePayload.bookmarks.length; i++) {
        const e = remotePayload.bookmarks[i];
        const it: BookmarkItem = {
          id: `bm_dav_${nowMs}_${i}`,
          title: e.title,
          url: e.url,
          createdAt: e.createdAt > 0 ? e.createdAt : nowMs,
          updatedAt: e.updatedAt > 0 ? e.updatedAt : nowMs
        };
        if (e.folder.length > 0) { it.folder = e.folder; }
        pulledBookmarks.push(it);
      }
      const pulledTombs = WebDavSyncService.pruneTombstones(remotePayload.tombstones, nowMs);
      const pulledFp = WebDavSyncService.computeLocalFingerprint(pulledBookmarks, pulledTombs, nowMs);
      return {
        ok: true, notModified: false, bookmarks: pulledBookmarks, tombstones: pulledTombs,
        localChanged: true, etag: remoteEtag, fingerprint: pulledFp, syncedAt: nowMs,
        summary: tr(`已从云端覆盖恢复（共 ${pulledBookmarks.length} 条书签）`, `Restored from cloud (${pulledBookmarks.length} bookmarks)`), error: ''
      };
    }

    // 4. Regular 3-way LWW + Tombstone merge (with strong-ETag If-Match + single 412 retry)
    let merged = WebDavSyncService.mergeBookmarks(localBookmarks, localTombstones, remotePayload, nowMs);
    let finalEtag = remoteEtag;

    if (merged.remoteChanged) {
      const strongRemoteEtag = WebDavSyncService.isStrongEtag(remoteEtag) ? remoteEtag : '';
      let uploadBody = WebDavSyncService.serializePayload(merged.bookmarks, merged.tombstones, deviceId, nowMs);
      let putRes = await WebDavSyncService.putWithAutoMkcol(cfg, fileUrl, authHeader, uploadBody, strongRemoteEtag);

      // Handle concurrent remote modification during our GET -> PUT window
      if (putRes.networkError.length === 0 && putRes.statusCode === 412) {
        const freshHeaders: Record<string, string> = {
          'Authorization': authHeader, 'Accept': 'application/json', 'User-Agent': 'MollyBrowser/WebDAV'
        };
        const retryGet = await WebDavSyncService.sendRequest('GET', fileUrl, freshHeaders);
        if (retryGet.networkError.length > 0 || retryGet.statusCode < 200 || retryGet.statusCode >= 300) {
          return fail(WebDavSyncService.describeHttpFailure(retryGet.statusCode, cfg.preset, retryGet.networkError));
        }
        const retryPayload = retryGet.body.trim().length > 0 ? WebDavSyncService.parseRemotePayload(retryGet.body) : null;
        if (retryGet.body.trim().length > 0 && retryPayload === null) {
          return fail(tr('云端文件格式不是 Molly 书签数据，已中止同步以保护该文件', 'Remote file is not Molly bookmark data; sync aborted to protect it'));
        }
        merged = WebDavSyncService.mergeBookmarks(localBookmarks, localTombstones, retryPayload, nowMs);
        if (merged.remoteChanged) {
          const retryStrongEtag = WebDavSyncService.isStrongEtag(retryGet.etag) ? retryGet.etag : '';
          uploadBody = WebDavSyncService.serializePayload(merged.bookmarks, merged.tombstones, deviceId, nowMs);
          putRes = await WebDavSyncService.putWithAutoMkcol(cfg, fileUrl, authHeader, uploadBody, retryStrongEtag);
        } else {
          finalEtag = retryGet.etag;
          putRes = { statusCode: 200, body: '', etag: retryGet.etag, davHeader: '', allowHeader: '', networkError: '' };
        }
      }

      if (putRes.networkError.length > 0 || putRes.statusCode < 200 || putRes.statusCode >= 300) {
        return fail(WebDavSyncService.describeHttpFailure(putRes.statusCode, cfg.preset, putRes.networkError));
      }
      finalEtag = putRes.etag.length > 0 ? putRes.etag : '';
    }

    const parts: string[] = [];
    if (merged.addedToLocal > 0) { parts.push(tr(`新增 ${merged.addedToLocal}`, `+${merged.addedToLocal} added`)); }
    if (merged.updatedInLocal > 0) { parts.push(tr(`更新 ${merged.updatedInLocal}`, `${merged.updatedInLocal} updated`)); }
    if (merged.removedFromLocal > 0) { parts.push(tr(`移除 ${merged.removedFromLocal}`, `-${merged.removedFromLocal} removed`)); }
    const summary = parts.length > 0
      ? tr(`同步完成（${parts.join('，')}，共 ${merged.bookmarks.length} 条）`, `Synced (${parts.join(', ')}; ${merged.bookmarks.length} total)`)
      : (merged.remoteChanged
        ? tr(`已同步至云端（共 ${merged.bookmarks.length} 条书签）`, `Synced to cloud (${merged.bookmarks.length} bookmarks)`)
        : tr(`已是最新（共 ${merged.bookmarks.length} 条书签）`, `Up to date (${merged.bookmarks.length} bookmarks)`));

    return {
      ok: true,
      notModified: !merged.localChanged && !merged.remoteChanged,
      bookmarks: merged.bookmarks,
      tombstones: merged.tombstones,
      localChanged: merged.localChanged,
      etag: finalEtag,
      fingerprint: merged.fingerprint,
      syncedAt: nowMs,
      summary,
      error: ''
    };
  }

  private static async putWithAutoMkcol(
    cfg: WebDavSyncConfig,
    fileUrl: string,
    authHeader: string,
    body: string,
    ifMatchEtag: string
  ): Promise<DavHttpResponse> {
    const putHeaders: Record<string, string> = {
      'Authorization': authHeader,
      'Content-Type': 'application/json; charset=utf-8',
      'User-Agent': 'MollyBrowser/WebDAV'
    };
    if (ifMatchEtag.length > 0) {
      putHeaders['If-Match'] = ifMatchEtag;
    }

    let res = await WebDavSyncService.sendRequest('PUT', fileUrl, putHeaders, body);
    if (res.networkError.length === 0 && (res.statusCode === 409 || res.statusCode === 404)) {
      await WebDavSyncService.ensureParentCollections(cfg, authHeader);
      res = await WebDavSyncService.sendRequest('PUT', fileUrl, putHeaders, body);
    }
    return res;
  }

  public static formatRelativeSyncTime(ts: number, nowMs: number = Date.now()): string {
    if (!Number.isFinite(ts) || ts <= 0) { return tr('尚未同步', 'Never synced'); }
    const diffSec = Math.max(0, Math.floor((nowMs - ts) / 1000));
    if (diffSec < 45) { return tr('刚刚', 'Just now'); }
    const diffMin = Math.floor(diffSec / 60);
    if (diffMin < 60) { return tr(`${diffMin} 分钟前`, `${diffMin}m ago`); }
    const diffHour = Math.floor(diffMin / 60);
    if (diffHour < 24) { return tr(`${diffHour} 小时前`, `${diffHour}h ago`); }
    const diffDay = Math.floor(diffHour / 24);
    if (diffDay < 30) { return tr(`${diffDay} 天前`, `${diffDay}d ago`); }
    const d = new Date(ts);
    return `${d.getMonth() + 1}/${d.getDate()}`;
  }
}
