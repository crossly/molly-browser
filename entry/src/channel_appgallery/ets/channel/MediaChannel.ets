import { webview } from '@kit.ArkWeb';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../../../main/ets/model/LayoutMetrics';
import { BrowserPalette } from '../../../main/ets/theme/BrowserTheme';

export type MediaKind = 'hls' | 'dash' | 'video' | 'audio' | 'probe';

export interface SniffedMediaItem {
  id: string;
  url: string;
  normalizedKey: string;
  kind: MediaKind;
  formatLabel: string;
  title: string;
  posterUrl: string;
  pageUrl: string;
  frameUrl: string;
  capturedReferer: string;
  hasCapturedReferer: boolean;
  via: string;
  mime: string;
  width: number;
  height: number;
  durationSec: number;
  sizeBytes: number;
  isMaster: boolean;
  audioOnly: boolean;
  isDrmProtected: boolean;
  firstSeenAt: number;
  lastSeenAt: number;
}

export interface MediaAnchorProbe {
  ok: boolean;
  x: number;
  y: number;
  w: number;
  h: number;
  vw: number;
  vh: number;
}

export interface MediaPlayerAnchor {
  x: number;
  y: number;
  width: number;
  height: number;
}

export const MOLLY_MEDIA_BRIDGE_NAME: string = '';

export function mediaSnifferText(_key: string, _count: number = 0, _isZh?: boolean): string {
  return '';
}

/**
 * AppGallery overseas build-time stub: zero media-capture scripts, hooks, or player code compiled into modules.abc.
 */
export class MediaSniffer {
  public static setEnabled(_enabled: boolean): void {}
  public static removeTab(_tabId: string): void {}
  public static resetTab(_tabId: string, _url: string): void {}
  public static clearProbedSizesForTab(_tabId: string): void {}
  public static getDocumentStartScripts(): Array<ScriptItem> { return []; }
  public static getInjectScript(): string { return ''; }
  public static getStopScript(): string { return ''; }
  public static getRescanScript(): string { return ''; }
  public static getImmediatePullScript(): string { return ''; }
  public static getAnchorRectScript(): string { return ''; }
  public static getReleaseAnchorScript(): string { return ''; }
  public static getAnchorVideoScript(_u: string, _f: string, _r: string): string { return ''; }
  public static parseAnchorResult(_raw: string): MediaAnchorProbe | null { return null; }
  public static ingestBridgePayload(_tabId: string, _payload: string, _url: string, _title: string): boolean { return false; }
  public static ingestImmediatePullResult(_tabId: string, _raw: string, _url: string, _title: string): boolean { return false; }
  public static isDirectDownloadable(_item: SniffedMediaItem): boolean { return false; }
  public static probeDirectMediaSize(_tabId: string, _item: SniffedMediaItem, _pageUrl: string, _ua: string, _incognito: boolean, _onDone: () => void): void {}
  public static getCountForTab(_tabId: string): number { return 0; }
  public static getItemsForTab(_tabId: string): SniffedMediaItem[] { return []; }
  public static buildPlaybackHeaderCandidates(_item: SniffedMediaItem, _pageUrl: string, _ua: string, _incognito: boolean): Array<Record<string, string>> { return []; }
  public static formatResolution(_w: number, _h: number): string { return ''; }
  public static extractUrlLeafTag(_url: string): string { return ''; }
  public static suggestFileName(_item: SniffedMediaItem, _tag: string = ''): string { return ''; }
  public static pauseWebMedia(_controller: webview.WebviewController): void {}
  public static detectKindFromUrl(_url: string): string { return ''; }
  public static captureNativeRequest(_tabId: string, _reqUrl: string, _pageUrl: string, _title: string, _headers: Array<Header>): boolean { return false; }
  public static onTopTitleChanged(_tabId: string, _title: string): boolean { return false; }
  public static normalizeNavigationUrl(_url: string): string { return ''; }
  public static onSpaNavigation(_tabId: string, _url: string, _title: string): void {}
}

@Component
export struct MediaSniffSheet {
  @Prop palette: BrowserPalette;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop items: SniffedMediaItem[] = [];
  @Prop currentPageHost: string = '';
  @Prop reducedMotion: boolean = false;
  onPlay: (item: SniffedMediaItem) => void = () => {};
  onDownload: (item: SniffedMediaItem) => void = () => {};
  onCopyUrl: (url: string) => void = () => {};
  onRescan: () => void = () => {};
  onDismiss: () => void = () => {};
  build() {}
}

@Component
export struct LightweightMediaPlayer {
  @Prop palette: BrowserPalette;
  @Prop headerCandidates: Array<Record<string, string>> = [];
  @Prop mediaItem: SniffedMediaItem;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop reducedMotion: boolean = false;
  @Prop anchorRect: MediaPlayerAnchor | null = null;
  onClose: () => void = () => {};
  onCopyUrl: (url: string) => void = () => {};
  onDownload: (item: SniffedMediaItem) => void = () => {};
  onRefreshSource: () => void = () => {};
  onFullscreenChange: (isFullscreen: boolean, preferLandscape: boolean) => void = () => {};
  onMiniModeChange: (isMini: boolean) => void = () => {};
  onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};
  build() {}
}

@Component
export struct MediaSnifferSettingRow {
  @Prop palette: BrowserPalette;
  @Prop isOn: boolean = false;
  onToggle: (v: boolean) => void = () => {};
  build() {}
}
