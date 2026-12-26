import { buildSearchUrl, resolveSearchEngineOption, SearchEngineId } from '../model/BrowserTypes';
import { tr } from '../theme/I18n';

export class UrlHelper {
  private static readonly SCHEME_REGEX: RegExp = /^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//;
  private static readonly IP_REGEX: RegExp = /^(\d{1,3}\.){3}\d{1,3}(:\d+)?(\/.*)?$/;
  private static readonly LOCALHOST_REGEX: RegExp = /^localhost(:\d+)?(\/.*)?$/i;
  private static readonly DOMAIN_REGEX: RegExp = /^([a-zA-Z0-9-]+\.)+[a-zA-Z]{2,}(:\d+)?(\/.*)?$/;
  private static readonly ACCENT_PALETTE: string[] = [
    '#1A73E8', '#0F9D58', '#EA4335', '#E37400', '#9334E6', '#008373', '#3949AB', '#D81B60'
  ];

  private static isExecutableScriptScheme(trimmed: string): boolean {
    const low = trimmed.toLowerCase();
    return low.startsWith('javascript:') || low.startsWith('vbscript:');
  }

  public static resolveInput(rawInput: string, searchEngineId: SearchEngineId, customName: string = '', customTemplate: string = ''): string {
    const trimmed = rawInput.trim();
    if (trimmed.length === 0) { return ''; }
    if (UrlHelper.isExecutableScriptScheme(trimmed)) {
      return buildSearchUrl(resolveSearchEngineOption(searchEngineId, customName, customTemplate), trimmed);
    }
    if (trimmed.startsWith('about:') || trimmed.startsWith('file://') || trimmed.startsWith('data:') ||
      UrlHelper.SCHEME_REGEX.test(trimmed)) {
      return trimmed;
    }
    if (trimmed.indexOf(' ') < 0) {
      if (UrlHelper.LOCALHOST_REGEX.test(trimmed) || UrlHelper.IP_REGEX.test(trimmed)) {
        return `http://${trimmed}`;
      }
      if (UrlHelper.DOMAIN_REGEX.test(trimmed)) {
        return `https://${trimmed}`;
      }
    }
    return buildSearchUrl(resolveSearchEngineOption(searchEngineId, customName, customTemplate), trimmed);
  }

  public static looksLikeUrl(rawInput: string): boolean {
    const trimmed = rawInput.trim();
    if (trimmed.length === 0 || trimmed.indexOf(' ') >= 0 || UrlHelper.isExecutableScriptScheme(trimmed)) { return false; }
    return UrlHelper.SCHEME_REGEX.test(trimmed) || UrlHelper.LOCALHOST_REGEX.test(trimmed) ||
      UrlHelper.IP_REGEX.test(trimmed) || UrlHelper.DOMAIN_REGEX.test(trimmed);
  }

  public static isHttpUrl(url: string): boolean {
    if (!url || url.length < 7) { return false; }
    const prefix = url.substring(0, 8).toLowerCase();
    return prefix.startsWith('http://') || prefix.startsWith('https://');
  }

  public static stripQueryAndHash(url: string): string {
    if (!url || url.length === 0) { return ''; }
    let end = url.length;
    const q = url.indexOf('?');
    if (q >= 0 && q < end) { end = q; }
    const h = url.indexOf('#');
    if (h >= 0 && h < end) { end = h; }
    return end < url.length ? url.substring(0, end) : url;
  }

  public static extractOrigin(url: string): string {
    if (!UrlHelper.isHttpUrl(url)) { return ''; }
    const schemeEnd = url.indexOf('://');
    if (schemeEnd < 0) { return ''; }
    const clean = UrlHelper.stripQueryAndHash(url);
    const slash = clean.indexOf('/', schemeEnd + 3);
    return slash >= 0 ? clean.substring(0, slash + 1) : `${clean}/`;
  }

  public static formatDisplayHost(url: string): string {
    if (!url || url.length === 0) { return ''; }
    if (url.startsWith('file://')) { return tr('离线网页', 'Offline Page'); }
    let cleaned = url;
    if (cleaned.startsWith('https://')) { cleaned = cleaned.substring(8); }
    else if (cleaned.startsWith('http://')) { cleaned = cleaned.substring(7); }
    if (cleaned.startsWith('www.')) { cleaned = cleaned.substring(4); }
    cleaned = UrlHelper.stripQueryAndHash(cleaned);
    const slashIdx = cleaned.indexOf('/');
    return slashIdx >= 0 ? cleaned.substring(0, slashIdx) : cleaned;
  }

  public static displayTitle(title: string, url: string, fallback: string = ''): string {
    const trimmed = title ? title.trim() : '';
    if (trimmed.length > 0) { return trimmed; }
    const host = UrlHelper.formatDisplayHost(url);
    return host.length > 0 ? host : fallback;
  }

  public static isSecureUrl(url: string): boolean {
    return url.startsWith('https://');
  }

  public static getMonogram(title: string, url: string): string {
    const host = UrlHelper.formatDisplayHost(url);
    const source = host.length > 0 ? host : title.trim();
    return source.length === 0 ? 'M' : source.substring(0, 1).toUpperCase();
  }

  public static pickPaletteByHost(url: string, palette: string[]): string {
    const host = UrlHelper.formatDisplayHost(url);
    let hash = 0;
    for (let i = 0; i < host.length; i++) {
      hash = (hash * 31 + host.charCodeAt(i)) % 10000;
    }
    return palette[Math.abs(hash) % palette.length];
  }

  public static getAccentForHost(url: string): string {
    return UrlHelper.pickPaletteByHost(url, UrlHelper.ACCENT_PALETTE);
  }
}
