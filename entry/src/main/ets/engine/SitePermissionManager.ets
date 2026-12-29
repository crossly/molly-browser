import { webview } from '@kit.ArkWeb';
import { StorageService } from '../services/StorageService';
import { NavBlockReason } from './AdBlocker';
import { tr } from '../theme/I18n';

export type SitePermissionType =
  'location' |
  'camera' |
  'microphone' |
  'sensor' |
  'screen_capture' |
  'midi' |
  'popups' |
  'autoplay' |
  'app_launch';

export type SitePermissionDecision = 'ask' | 'allow' | 'block';

export interface SitePermissionMeta {
  type: SitePermissionType;
  label: string;
  description: string;
  defaultDecision: SitePermissionDecision;
  globalOptions: SitePermissionDecision[];
  siteOptions: SitePermissionDecision[];
  requiresSecureContext: boolean;
  allowPersistentGrant: boolean;
  needsSystemGrant: boolean;
}

export interface SitePermissionEntry {
  origin: string;
  type: SitePermissionType;
  decision: SitePermissionDecision;
  updatedAt: number;
}

export interface PersistedSitePermissions {
  defaults: Record<string, SitePermissionDecision>;
  overrides: SitePermissionEntry[];
}

export interface BlockedPopupRecord {
  id: string;
  sourceOrigin: string;
  targetUrl: string;
  targetHost: string;
  reason: NavBlockReason | 'site_popup_block';
  isAlert: boolean;
  isUserTrigger: boolean;
  timestamp: number;
}

export interface SiteSummaryItem {
  origin: string;
  host: string;
  entries: SitePermissionEntry[];
}

export interface BlockedPopupRecordResult {
  count: number;
  shouldNotifyBanner: boolean;
}

export interface JsDialogFloodStatus {
  count: number;
  canSuppress: boolean;
}

export const ALL_SITE_PERMISSION_TYPES: SitePermissionType[] = [
  'location',
  'camera',
  'microphone',
  'sensor',
  'screen_capture',
  'popups',
  'autoplay',
  'app_launch',
  'midi'
];

export const SITE_PERMISSION_METAS: SitePermissionMeta[] = [
  {
    type: 'location',
    label: '位置信息',
    description: '允许网站获取您所在的大致或精确地理位置',
    defaultDecision: 'ask',
    globalOptions: ['ask', 'block'],
    siteOptions: ['ask', 'allow', 'block'],
    requiresSecureContext: true,
    allowPersistentGrant: true,
    needsSystemGrant: true
  },
  {
    type: 'camera',
    label: '摄像头',
    description: '用于视频通话、扫码或网页拍照上传',
    defaultDecision: 'ask',
    globalOptions: ['ask', 'block'],
    siteOptions: ['ask', 'allow', 'block'],
    requiresSecureContext: true,
    allowPersistentGrant: true,
    needsSystemGrant: true
  },
  {
    type: 'microphone',
    label: '麦克风',
    description: '用于语音输入、在线会议或网页录音',
    defaultDecision: 'ask',
    globalOptions: ['ask', 'block'],
    siteOptions: ['ask', 'allow', 'block'],
    requiresSecureContext: true,
    allowPersistentGrant: true,
    needsSystemGrant: true
  },
  {
    type: 'sensor',
    label: '运动传感器',
    description: '加速度与陀螺仪感应，部分广告页可能滥用',
    defaultDecision: 'ask',
    globalOptions: ['ask', 'block'],
    siteOptions: ['ask', 'allow', 'block'],
    requiresSecureContext: true,
    allowPersistentGrant: true,
    needsSystemGrant: false
  },
  {
    type: 'screen_capture',
    label: '屏幕共享',
    description: '共享屏幕画面，出于安全考虑仅支持单次授权',
    defaultDecision: 'ask',
    globalOptions: ['ask', 'block'],
    siteOptions: ['ask', 'block'],
    requiresSecureContext: true,
    allowPersistentGrant: false,
    needsSystemGrant: false
  },
  {
    type: 'popups',
    label: '弹出式窗口和重定向',
    description: '默认拦截无手势强弹与广告弹窗，可为常用站点放行',
    defaultDecision: 'block',
    globalOptions: ['block', 'allow'],
    siteOptions: ['allow', 'block'],
    requiresSecureContext: false,
    allowPersistentGrant: true,
    needsSystemGrant: false
  },
  {
    type: 'autoplay',
    label: '媒体有声自动播放',
    description: '控制网页视频/音频未经点击是否可直接有声播放',
    defaultDecision: 'block',
    globalOptions: ['block', 'allow'],
    siteOptions: ['allow', 'block'],
    requiresSecureContext: false,
    allowPersistentGrant: true,
    needsSystemGrant: false
  },
  {
    type: 'app_launch',
    label: '唤起外部应用',
    description: '控制网页是否可通过私有协议跳转打开其他 App',
    defaultDecision: 'block',
    globalOptions: ['block', 'allow'],
    siteOptions: ['allow', 'block'],
    requiresSecureContext: false,
    allowPersistentGrant: true,
    needsSystemGrant: false
  },
  {
    type: 'midi',
    label: 'MIDI 音频设备',
    description: '连接外部 MIDI 音乐控制器或合成器设备',
    defaultDecision: 'ask',
    globalOptions: ['ask', 'block'],
    siteOptions: ['ask', 'allow', 'block'],
    requiresSecureContext: true,
    allowPersistentGrant: true,
    needsSystemGrant: false
  }
];

const MAX_PERSISTED_ENTRIES = 400;
const MAX_BLOCKED_POPUPS_PER_TAB = 10;

export class SitePermissionManager {
  private static initialized: boolean = false;
  private static globalDefaults: Map<SitePermissionType, SitePermissionDecision> = new Map<SitePermissionType, SitePermissionDecision>();
  private static persistentEntries: Map<string, SitePermissionEntry> = new Map<string, SitePermissionEntry>();
  private static incognitoEntries: Map<string, SitePermissionEntry> = new Map<string, SitePermissionEntry>();

  // Per-tab volatile runtime state (cleared on main-frame nav or tab close)
  private static tabObservedPerms: Map<string, Map<SitePermissionType, SitePermissionDecision>> =
    new Map<string, Map<SitePermissionType, SitePermissionDecision>>();
  private static tabBlockedPopups: Map<string, BlockedPopupRecord[]> = new Map<string, BlockedPopupRecord[]>();
  private static tabPopupNotified: Set<string> = new Set<string>();
  private static tabJsDialogCount: Map<string, number> = new Map<string, number>();
  private static tabJsDialogSuppressed: Set<string> = new Set<string>();
  private static popupSeq: number = 0;

  public static getLabel(type: SitePermissionType): string {
    if (type === 'location') { return tr('位置信息', 'Location'); }
    if (type === 'camera') { return tr('摄像头', 'Camera'); }
    if (type === 'microphone') { return tr('麦克风', 'Microphone'); }
    if (type === 'sensor') { return tr('运动传感器', 'Motion Sensors'); }
    if (type === 'screen_capture') { return tr('屏幕共享', 'Screen Sharing'); }
    if (type === 'popups') { return tr('弹出式窗口和重定向', 'Pop-ups & Redirects'); }
    if (type === 'autoplay') { return tr('媒体有声自动播放', 'Media Autoplay'); }
    if (type === 'app_launch') { return tr('唤起外部应用', 'Open External Apps'); }
    return tr('MIDI 音频设备', 'MIDI Devices');
  }

  public static getDescription(type: SitePermissionType): string {
    if (type === 'location') { return tr('允许网站获取您所在的大致或精确地理位置', 'Allow sites to access your approximate or precise location'); }
    if (type === 'camera') { return tr('用于视频通话、扫码或网页拍照上传', 'Used for video calls, QR scanning, or photo uploads'); }
    if (type === 'microphone') { return tr('用于语音输入、在线会议或网页录音', 'Used for voice input, online meetings, or recording'); }
    if (type === 'sensor') { return tr('加速度与陀螺仪感应，部分广告页可能滥用', 'Accelerometer and gyroscope data; some ad pages may misuse it'); }
    if (type === 'screen_capture') { return tr('共享屏幕画面，出于安全考虑仅支持单次授权', 'Share your screen; one-time approval only for security'); }
    if (type === 'popups') { return tr('默认拦截无手势强弹与广告弹窗，可为常用站点放行', 'Blocks unsolicited and ad pop-ups by default; allow trusted sites as needed'); }
    if (type === 'autoplay') { return tr('控制网页视频/音频未经点击是否可直接有声播放', 'Controls whether web video/audio can autoplay with sound'); }
    if (type === 'app_launch') { return tr('控制网页是否可通过私有协议跳转打开其他 App', 'Controls whether pages can open other apps via custom URL schemes'); }
    return tr('连接外部 MIDI 音乐控制器或合成器设备', 'Connect to external MIDI controllers or synthesizers');
  }

  public static getMeta(type: SitePermissionType): SitePermissionMeta {
    let base: SitePermissionMeta = SITE_PERMISSION_METAS[0];
    for (let i = 0; i < SITE_PERMISSION_METAS.length; i++) {
      if (SITE_PERMISSION_METAS[i].type === type) { base = SITE_PERMISSION_METAS[i]; break; }
    }
    return {
      type: base.type,
      label: SitePermissionManager.getLabel(base.type),
      description: SitePermissionManager.getDescription(base.type),
      defaultDecision: base.defaultDecision,
      globalOptions: base.globalOptions,
      siteOptions: base.siteOptions,
      requiresSecureContext: base.requiresSecureContext,
      allowPersistentGrant: base.allowPersistentGrant,
      needsSystemGrant: base.needsSystemGrant
    };
  }

  public static getMetas(): SitePermissionMeta[] {
    const out: SitePermissionMeta[] = [];
    for (let i = 0; i < SITE_PERMISSION_METAS.length; i++) {
      out.push(SitePermissionManager.getMeta(SITE_PERMISSION_METAS[i].type));
    }
    return out;
  }

  public static decisionLabel(type: SitePermissionType, decision: SitePermissionDecision): string {
    if (type === 'popups') {
      if (decision === 'allow') { return tr('始终允许', 'Always allow'); }
      return tr('默认拦截', 'Block by default');
    }
    if (type === 'autoplay') {
      return decision === 'allow' ? tr('允许自动播放', 'Allow autoplay') : tr('需点击播放', 'Tap to play');
    }
    if (type === 'app_launch') {
      return decision === 'allow' ? tr('允许唤起', 'Allow') : tr('拦截唤起', 'Block');
    }
    if (decision === 'allow') { return tr('始终允许', 'Always allow'); }
    if (decision === 'block') { return tr('禁止', 'Block'); }
    return tr('每次询问', 'Ask every time');
  }

  public static siteDecisionBadge(type: SitePermissionType, decision: SitePermissionDecision | null): string {
    if (decision === null) { return tr('默认', 'Default'); }
    if (type === 'popups') { return decision === 'allow' ? tr('始终允许', 'Always allow') : tr('严格禁止', 'Blocked'); }
    if (type === 'autoplay') { return decision === 'allow' ? tr('允许自动播放', 'Autoplay allowed') : tr('需点击播放', 'Tap to play'); }
    if (type === 'app_launch') { return decision === 'allow' ? tr('允许唤起', 'Allowed') : tr('禁止唤起', 'Blocked'); }
    if (decision === 'allow') { return tr('已允许', 'Allowed'); }
    if (decision === 'block') { return tr('已禁止', 'Blocked'); }
    return tr('每次询问', 'Ask');
  }

  public static blockedPopupReasonLabel(reason: NavBlockReason | 'site_popup_block'): string {
    if (reason === 'site_popup_block') { return tr('此站点禁止弹窗', 'Pop-ups blocked for this site'); }
    if (reason === 'ad_popup') { return tr('广告弹窗规则拦截', 'Blocked by ad pop-up filter'); }
    if (reason === 'ai_popup') { return tr('AI 拦截可疑弹窗', 'Blocked suspicious pop-up (AI)'); }
    if (reason === 'burst_popup') { return tr('连续爆发弹窗拦截', 'Blocked rapid pop-up burst'); }
    if (reason === 'untriggered_popup') { return tr('无用户手势脚本强弹', 'Blocked unsolicited script pop-up'); }
    if (reason === 'ad_document') { return tr('广告跳转规则拦截', 'Blocked by ad redirect filter'); }
    if (reason === 'ai_redirect') { return tr('AI 拦截可疑跳转', 'Blocked suspicious redirect (AI)'); }
    return tr('已拦截弹窗', 'Pop-up blocked');
  }

  public static resetForTest(): void {
    SitePermissionManager.initialized = false;
    SitePermissionManager.globalDefaults.clear();
    SitePermissionManager.persistentEntries.clear();
    SitePermissionManager.incognitoEntries.clear();
    SitePermissionManager.tabObservedPerms.clear();
    SitePermissionManager.tabBlockedPopups.clear();
    SitePermissionManager.tabPopupNotified.clear();
    SitePermissionManager.tabJsDialogCount.clear();
    SitePermissionManager.tabJsDialogSuppressed.clear();
    SitePermissionManager.seedDefaults();
    SitePermissionManager.initialized = true;
  }

  private static seedDefaults(): void {
    for (let i = 0; i < SITE_PERMISSION_METAS.length; i++) {
      const m = SITE_PERMISSION_METAS[i];
      if (!SitePermissionManager.globalDefaults.has(m.type)) {
        SitePermissionManager.globalDefaults.set(m.type, m.defaultDecision);
      }
    }
  }

  public static init(defaultBlockPopups: boolean = true, defaultBlockAppSchemes: boolean = true): void {
    if (SitePermissionManager.initialized) { return; }
    SitePermissionManager.seedDefaults();
    SitePermissionManager.globalDefaults.set('popups', defaultBlockPopups ? 'block' : 'allow');
    SitePermissionManager.globalDefaults.set('app_launch', defaultBlockAppSchemes ? 'block' : 'allow');

    const raw = StorageService.loadSitePermissionsRaw();
    let persisted: PersistedSitePermissions | null = null;
    if (raw.length > 0) {
      try { persisted = JSON.parse(raw) as PersistedSitePermissions; } catch (_e) { persisted = null; }
    }
    if (persisted !== null) {
      for (let i = 0; i < SITE_PERMISSION_METAS.length; i++) {
        const meta = SITE_PERMISSION_METAS[i];
        const saved = persisted.defaults ? persisted.defaults[meta.type] : undefined;
        if (saved && meta.globalOptions.indexOf(saved) >= 0) {
          SitePermissionManager.globalDefaults.set(meta.type, saved);
        }
      }
      if (Array.isArray(persisted.overrides)) {
        for (let i = 0; i < persisted.overrides.length && SitePermissionManager.persistentEntries.size < MAX_PERSISTED_ENTRIES; i++) {
          const item = persisted.overrides[i];
          if (!item || typeof item.origin !== 'string' || typeof item.type !== 'string') { continue; }
          const normOrigin = SitePermissionManager.normalizeOrigin(item.origin);
          if (normOrigin.length === 0) { continue; }
          const meta = SitePermissionManager.getMeta(item.type);
          if (meta.type !== item.type) { continue; }
          if (item.decision !== 'allow' && item.decision !== 'block' && item.decision !== 'ask') { continue; }
          if (item.decision === 'allow' && !meta.allowPersistentGrant) { continue; }
          SitePermissionManager.persistentEntries.set(
            SitePermissionManager.entryKey(normOrigin, item.type),
            { origin: normOrigin, type: item.type, decision: item.decision, updatedAt: item.updatedAt || Date.now() }
          );
        }
      }
    }
    SitePermissionManager.initialized = true;
  }

  public static normalizeOrigin(rawUrl: string): string {
    const trimmed = (rawUrl || '').trim();
    if (trimmed.length === 0) { return ''; }
    const schemeEnd = trimmed.indexOf('://');
    let scheme = 'https';
    let rest = trimmed;
    if (schemeEnd > 0) {
      scheme = trimmed.slice(0, schemeEnd).toLowerCase();
      rest = trimmed.slice(schemeEnd + 3);
    }
    if (scheme !== 'http' && scheme !== 'https') { return ''; }
    let end = rest.length;
    for (let i = 0; i < rest.length; i++) {
      const ch = rest.charAt(i);
      if (ch === '/' || ch === '?' || ch === '#') { end = i; break; }
    }
    let authority = rest.slice(0, end).toLowerCase();
    const atIdx = authority.lastIndexOf('@');
    if (atIdx >= 0) { authority = authority.slice(atIdx + 1); }
    if (authority.length === 0) { return ''; }
    if (scheme === 'https' && authority.endsWith(':443')) {
      authority = authority.slice(0, authority.length - 4);
    } else if (scheme === 'http' && authority.endsWith(':80')) {
      authority = authority.slice(0, authority.length - 3);
    }
    return `${scheme}://${authority}`;
  }

  public static extractDisplayHost(originOrUrl: string): string {
    const norm = SitePermissionManager.normalizeOrigin(originOrUrl);
    if (norm.length === 0) { return (originOrUrl || '').trim(); }
    const idx = norm.indexOf('://');
    return idx >= 0 ? norm.slice(idx + 3) : norm;
  }

  public static isSecureOrigin(originOrUrl: string): boolean {
    const norm = SitePermissionManager.normalizeOrigin(originOrUrl);
    if (norm.startsWith('https://')) { return true; }
    if (norm === 'http://localhost' || norm.startsWith('http://localhost:') ||
      norm === 'http://127.0.0.1' || norm.startsWith('http://127.0.0.1:')) {
      return true;
    }
    return false;
  }

  public static canRememberAllow(originOrUrl: string, type: SitePermissionType, isIncognito: boolean): boolean {
    if (isIncognito) { return false; }
    const meta = SitePermissionManager.getMeta(type);
    if (!meta.allowPersistentGrant) { return false; }
    if (meta.requiresSecureContext && !SitePermissionManager.isSecureOrigin(originOrUrl)) { return false; }
    return SitePermissionManager.normalizeOrigin(originOrUrl).length > 0;
  }

  public static mapArkWebResources(resources: Array<string>): SitePermissionType[] {
    const out: SitePermissionType[] = [];
    if (!resources || resources.length === 0) { return out; }
    for (let i = 0; i < resources.length; i++) {
      const r = (resources[i] || '').toUpperCase();
      let mapped: SitePermissionType | null = null;
      if (r.indexOf('VIDEO') >= 0 || r.indexOf('CAMERA') >= 0) { mapped = 'camera'; }
      else if (r.indexOf('AUDIO') >= 0 || r.indexOf('MICROPHONE') >= 0) { mapped = 'microphone'; }
      else if (r.indexOf('SENSOR') >= 0) { mapped = 'sensor'; }
      else if (r.indexOf('MIDI') >= 0) { mapped = 'midi'; }
      if (mapped !== null && out.indexOf(mapped) < 0) { out.push(mapped); }
    }
    return out;
  }

  public static describePermissionTypes(types: SitePermissionType[]): string {
    if (!types || types.length === 0) { return tr('网页设备能力', 'site permissions'); }
    const labels: string[] = [];
    for (let i = 0; i < types.length; i++) {
      labels.push(SitePermissionManager.getLabel(types[i]));
    }
    return labels.join(tr('、', ', '));
  }

  private static entryKey(origin: string, type: SitePermissionType): string {
    return `${origin}|${type}`;
  }

  private static persist(): void {
    const defaultsObj: Record<string, SitePermissionDecision> = {};
    SitePermissionManager.globalDefaults.forEach((val: SitePermissionDecision, key: SitePermissionType) => {
      defaultsObj[key] = val;
    });
    const list: SitePermissionEntry[] = [];
    SitePermissionManager.persistentEntries.forEach((entry: SitePermissionEntry) => {
      list.push({ origin: entry.origin, type: entry.type, decision: entry.decision, updatedAt: entry.updatedAt });
    });
    list.sort((a: SitePermissionEntry, b: SitePermissionEntry) => b.updatedAt - a.updatedAt);
    const snap: PersistedSitePermissions = { defaults: defaultsObj, overrides: list.slice(0, MAX_PERSISTED_ENTRIES) };
    StorageService.saveSitePermissionsLazy(() => JSON.stringify(snap));
  }

  public static getGlobalDefault(type: SitePermissionType): SitePermissionDecision {
    SitePermissionManager.seedDefaults();
    return SitePermissionManager.globalDefaults.get(type) ?? SitePermissionManager.getMeta(type).defaultDecision;
  }

  public static setGlobalDefault(type: SitePermissionType, decision: SitePermissionDecision): void {
    const meta = SitePermissionManager.getMeta(type);
    if (meta.globalOptions.indexOf(decision) < 0) { return; }
    SitePermissionManager.globalDefaults.set(type, decision);
    SitePermissionManager.persist();
  }

  public static getSiteOverride(
    originOrUrl: string,
    type: SitePermissionType,
    isIncognito: boolean = false
  ): SitePermissionDecision | null {
    const origin = SitePermissionManager.normalizeOrigin(originOrUrl);
    if (origin.length === 0) { return null; }
    const key = SitePermissionManager.entryKey(origin, type);
    if (isIncognito) {
      const inc = SitePermissionManager.incognitoEntries.get(key);
      if (inc !== undefined) { return inc.decision; }
      return null;
    }
    const per = SitePermissionManager.persistentEntries.get(key);
    return per !== undefined ? per.decision : null;
  }

  public static resolveDecision(
    originOrUrl: string,
    type: SitePermissionType,
    isIncognito: boolean = false
  ): SitePermissionDecision {
    const override = SitePermissionManager.getSiteOverride(originOrUrl, type, isIncognito);
    if (override !== null) { return override; }
    return SitePermissionManager.getGlobalDefault(type);
  }

  /**
   * Resolves a combined multi-resource request (e.g. camera + microphone together):
   * - If ANY resource is explicitly 'block' -> 'block'
   * - If ALL resources are 'allow' -> 'allow'
   * - Otherwise -> 'ask'
   */
  public static resolveMultiDecision(
    originOrUrl: string,
    types: SitePermissionType[],
    isIncognito: boolean = false
  ): SitePermissionDecision {
    if (types.length === 0) { return 'ask'; }
    let allAllow = true;
    for (let i = 0; i < types.length; i++) {
      const d = SitePermissionManager.resolveDecision(originOrUrl, types[i], isIncognito);
      if (d === 'block') { return 'block'; }
      if (d !== 'allow') { allAllow = false; }
    }
    return allAllow ? 'allow' : 'ask';
  }

  public static setSiteOverride(
    originOrUrl: string,
    type: SitePermissionType,
    decision: SitePermissionDecision | null,
    isIncognito: boolean = false
  ): boolean {
    const origin = SitePermissionManager.normalizeOrigin(originOrUrl);
    if (origin.length === 0) { return false; }
    const meta = SitePermissionManager.getMeta(type);
    if (decision === 'allow' && !meta.allowPersistentGrant) { return false; }
    if (decision === 'allow' && !isIncognito && meta.requiresSecureContext && !SitePermissionManager.isSecureOrigin(origin)) {
      return false;
    }

    const key = SitePermissionManager.entryKey(origin, type);
    const targetMap = isIncognito ? SitePermissionManager.incognitoEntries : SitePermissionManager.persistentEntries;

    if (decision === null) {
      targetMap.delete(key);
    } else {
      if (targetMap.size >= MAX_PERSISTED_ENTRIES && !targetMap.has(key)) {
        let oldestKey = '';
        let oldestTime = Number.MAX_SAFE_INTEGER;
        targetMap.forEach((v: SitePermissionEntry, k: string) => {
          if (v.updatedAt < oldestTime) { oldestTime = v.updatedAt; oldestKey = k; }
        });
        if (oldestKey.length > 0) { targetMap.delete(oldestKey); }
      }
      targetMap.set(key, { origin, type, decision, updatedAt: Date.now() });
    }

    if (type === 'location') {
      SitePermissionManager.syncNativeGeolocation(origin, isIncognito);
    }
    if (!isIncognito) {
      SitePermissionManager.persist();
    }
    return true;
  }

  private static syncNativeGeolocation(origin: string, isIncognito: boolean): void {
    try {
      // Keep Molly SitePermissionManager as single source of truth by clearing ArkWeb's retained cache
      webview.GeolocationPermissions.deleteGeolocation(origin, isIncognito);
    } catch (_e) {}
  }

  public static resetOriginOverrides(originOrUrl: string, isIncognito: boolean = false): number {
    const origin = SitePermissionManager.normalizeOrigin(originOrUrl);
    if (origin.length === 0) { return 0; }
    const targetMap = isIncognito ? SitePermissionManager.incognitoEntries : SitePermissionManager.persistentEntries;
    const toDelete: string[] = [];
    targetMap.forEach((entry: SitePermissionEntry, key: string) => {
      if (entry.origin === origin) { toDelete.push(key); }
    });
    for (let i = 0; i < toDelete.length; i++) { targetMap.delete(toDelete[i]); }
    SitePermissionManager.syncNativeGeolocation(origin, isIncognito);
    if (!isIncognito && toDelete.length > 0) { SitePermissionManager.persist(); }
    return toDelete.length;
  }

  public static resetAllPersistentOverrides(): void {
    SitePermissionManager.persistentEntries.clear();
    try { webview.GeolocationPermissions.deleteAllGeolocation(false); } catch (_e) {}
    SitePermissionManager.persist();
  }

  public static clearIncognitoSession(): void {
    SitePermissionManager.incognitoEntries.clear();
    try { webview.GeolocationPermissions.deleteAllGeolocation(true); } catch (_e) {}
  }

  public static getEntriesForType(type: SitePermissionType, isIncognito: boolean = false): SitePermissionEntry[] {
    const map = isIncognito ? SitePermissionManager.incognitoEntries : SitePermissionManager.persistentEntries;
    const out: SitePermissionEntry[] = [];
    map.forEach((entry: SitePermissionEntry) => {
      if (entry.type === type) {
        out.push({ origin: entry.origin, type: entry.type, decision: entry.decision, updatedAt: entry.updatedAt });
      }
    });
    out.sort((a: SitePermissionEntry, b: SitePermissionEntry) => b.updatedAt - a.updatedAt);
    return out;
  }

  public static getEntriesForOrigin(originOrUrl: string, isIncognito: boolean = false): SitePermissionEntry[] {
    const origin = SitePermissionManager.normalizeOrigin(originOrUrl);
    if (origin.length === 0) { return []; }
    const map = isIncognito ? SitePermissionManager.incognitoEntries : SitePermissionManager.persistentEntries;
    const out: SitePermissionEntry[] = [];
    map.forEach((entry: SitePermissionEntry) => {
      if (entry.origin === origin) {
        out.push({ origin: entry.origin, type: entry.type, decision: entry.decision, updatedAt: entry.updatedAt });
      }
    });
    out.sort((a: SitePermissionEntry, b: SitePermissionEntry) =>
      ALL_SITE_PERMISSION_TYPES.indexOf(a.type) - ALL_SITE_PERMISSION_TYPES.indexOf(b.type)
    );
    return out;
  }

  public static getAllSiteSummaries(isIncognito: boolean = false): SiteSummaryItem[] {
    const map = isIncognito ? SitePermissionManager.incognitoEntries : SitePermissionManager.persistentEntries;
    const grouped: Map<string, SitePermissionEntry[]> = new Map<string, SitePermissionEntry[]>();
    map.forEach((entry: SitePermissionEntry) => {
      const arr = grouped.get(entry.origin) ?? [];
      arr.push({ origin: entry.origin, type: entry.type, decision: entry.decision, updatedAt: entry.updatedAt });
      grouped.set(entry.origin, arr);
    });
    const out: SiteSummaryItem[] = [];
    grouped.forEach((entries: SitePermissionEntry[], origin: string) => {
      entries.sort((a: SitePermissionEntry, b: SitePermissionEntry) =>
        ALL_SITE_PERMISSION_TYPES.indexOf(a.type) - ALL_SITE_PERMISSION_TYPES.indexOf(b.type)
      );
      out.push({ origin, host: SitePermissionManager.extractDisplayHost(origin), entries });
    });
    out.sort((a: SiteSummaryItem, b: SiteSummaryItem) => a.host.localeCompare(b.host));
    return out;
  }

  public static getOverrideCountForType(type: SitePermissionType): number {
    let count = 0;
    SitePermissionManager.persistentEntries.forEach((entry: SitePermissionEntry) => {
      if (entry.type === type) { count++; }
    });
    return count;
  }

  public static getTotalOverrideCount(): number {
    return SitePermissionManager.persistentEntries.size;
  }

  public static getOriginOverrideCount(originOrUrl: string, isIncognito: boolean = false): number {
    const origin = SitePermissionManager.normalizeOrigin(originOrUrl);
    if (origin.length === 0) { return 0; }
    const map = isIncognito ? SitePermissionManager.incognitoEntries : SitePermissionManager.persistentEntries;
    let count = 0;
    map.forEach((entry: SitePermissionEntry) => {
      if (entry.origin === origin) { count++; }
    });
    return count;
  }

  // --- Per-tab observed permissions (so SiteInfoSheet shows permissions used on this page) ---

  public static markTabPermissionObserved(
    tabId: string,
    type: SitePermissionType,
    outcome: SitePermissionDecision
  ): void {
    if (!tabId) { return; }
    let map = SitePermissionManager.tabObservedPerms.get(tabId);
    if (!map) {
      map = new Map<SitePermissionType, SitePermissionDecision>();
      SitePermissionManager.tabObservedPerms.set(tabId, map);
    }
    map.set(type, outcome);
  }

  public static getRelevantPermissionsForTab(
    tabId: string,
    pageUrl: string,
    isIncognito: boolean
  ): SitePermissionEntry[] {
    const origin = SitePermissionManager.normalizeOrigin(pageUrl);
    if (origin.length === 0) { return []; }
    const result: Map<SitePermissionType, SitePermissionEntry> = new Map<SitePermissionType, SitePermissionEntry>();
    const saved = SitePermissionManager.getEntriesForOrigin(origin, isIncognito);
    for (let i = 0; i < saved.length; i++) {
      result.set(saved[i].type, saved[i]);
    }
    const observed = SitePermissionManager.tabObservedPerms.get(tabId);
    if (observed) {
      observed.forEach((outcome: SitePermissionDecision, type: SitePermissionType) => {
        if (!result.has(type)) {
          result.set(type, { origin, type, decision: outcome, updatedAt: Date.now() });
        }
      });
    }
    const out: SitePermissionEntry[] = [];
    result.forEach((v: SitePermissionEntry) => out.push(v));
    out.sort((a: SitePermissionEntry, b: SitePermissionEntry) =>
      ALL_SITE_PERMISSION_TYPES.indexOf(a.type) - ALL_SITE_PERMISSION_TYPES.indexOf(b.type)
    );
    return out;
  }

  // --- Per-tab Blocked Popups Ledger ---

  public static recordBlockedPopup(
    tabId: string,
    sourcePageUrl: string,
    targetUrl: string,
    targetHost: string,
    reason: NavBlockReason | 'site_popup_block',
    isAlert: boolean,
    isUserTrigger: boolean
  ): BlockedPopupRecordResult {
    if (!tabId) { return { count: 0, shouldNotifyBanner: false }; }
    const now = Date.now();
    const list = SitePermissionManager.tabBlockedPopups.get(tabId) ?? [];
    // Deduplicate identical targetUrl within 1.2s
    const dupIdx = list.findIndex((r: BlockedPopupRecord) => r.targetUrl === targetUrl && now - r.timestamp < 1200);
    if (dupIdx >= 0) {
      list[dupIdx].timestamp = now;
      list[dupIdx].reason = reason;
    } else {
      SitePermissionManager.popupSeq++;
      const item: BlockedPopupRecord = {
        id: `pop_${now}_${SitePermissionManager.popupSeq}`,
        sourceOrigin: SitePermissionManager.normalizeOrigin(sourcePageUrl),
        targetUrl,
        targetHost: targetHost || targetUrl,
        reason,
        isAlert,
        isUserTrigger,
        timestamp: now
      };
      list.unshift(item);
      if (list.length > MAX_BLOCKED_POPUPS_PER_TAB) {
        list.length = MAX_BLOCKED_POPUPS_PER_TAB;
      }
      SitePermissionManager.tabBlockedPopups.set(tabId, list);
    }

    // 3A notice policy: only notify once per page load for non-ad-rule blocks
    // (ad_popup stays silent in address-bar badge + SiteInfoSheet list)
    const isNonAdPopup = reason === 'untriggered_popup' || reason === 'burst_popup' || reason === 'site_popup_block' || reason === 'ai_popup';
    let shouldNotifyBanner = false;
    if (isNonAdPopup && !SitePermissionManager.tabPopupNotified.has(tabId)) {
      SitePermissionManager.tabPopupNotified.add(tabId);
      shouldNotifyBanner = true;
    }
    return { count: list.length, shouldNotifyBanner };
  }

  public static getBlockedPopupCount(tabId: string): number {
    const list = SitePermissionManager.tabBlockedPopups.get(tabId);
    return list ? list.length : 0;
  }

  public static getBlockedPopups(tabId: string): BlockedPopupRecord[] {
    const list = SitePermissionManager.tabBlockedPopups.get(tabId);
    return list ? list.slice() : [];
  }

  public static removeBlockedPopup(tabId: string, popupId: string): number {
    const list = SitePermissionManager.tabBlockedPopups.get(tabId);
    if (!list) { return 0; }
    const next = list.filter((r: BlockedPopupRecord) => r.id !== popupId);
    SitePermissionManager.tabBlockedPopups.set(tabId, next);
    return next.length;
  }

  // --- Per-tab JS Dialog Anti-Flood ---

  public static isJsDialogsSuppressed(tabId: string): boolean {
    return SitePermissionManager.tabJsDialogSuppressed.has(tabId);
  }

  public static recordJsDialogShown(tabId: string): JsDialogFloodStatus {
    const next = (SitePermissionManager.tabJsDialogCount.get(tabId) ?? 0) + 1;
    SitePermissionManager.tabJsDialogCount.set(tabId, next);
    return { count: next, canSuppress: next >= 2 };
  }

  public static suppressJsDialogsForTab(tabId: string): void {
    if (tabId) { SitePermissionManager.tabJsDialogSuppressed.add(tabId); }
  }

  public static clearTabVolatileState(tabId: string): void {
    SitePermissionManager.tabObservedPerms.delete(tabId);
    SitePermissionManager.tabBlockedPopups.delete(tabId);
    SitePermissionManager.tabPopupNotified.delete(tabId);
    SitePermissionManager.tabJsDialogCount.delete(tabId);
    SitePermissionManager.tabJsDialogSuppressed.delete(tabId);
  }
}
