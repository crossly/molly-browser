import { getSearchEngineOption, SearchEngineId } from '../model/BrowserTypes';

export class UrlHelper {
  private static readonly SCHEME_REGEX: RegExp = /^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//;
  private static readonly IP_REGEX: RegExp = /^(\d{1,3}\.){3}\d{1,3}(:\d+)?(\/.*)?$/;
  private static readonly LOCALHOST_REGEX: RegExp = /^localhost(:\d+)?(\/.*)?$/i;
  private static readonly DOMAIN_REGEX: RegExp = /^([a-zA-Z0-9-]+\.)+[a-zA-Z]{2,}(:\d+)?(\/.*)?$/;
  private static readonly ACCENT_PALETTE: string[] = [
    '#1A73E8', '#0F9D58', '#EA4335', '#E37400', '#9334E6', '#008373', '#3949AB', '#D81B60'
  ];

  public static resolveInput(rawInput: string, searchEngineId: SearchEngineId): string {
    const trimmed = rawInput.trim();
    if (trimmed.length === 0) { return ''; }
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
    return `${getSearchEngineOption(searchEngineId).queryPrefix}${encodeURIComponent(trimmed)}`;
  }

  public static looksLikeUrl(rawInput: string): boolean {
    const trimmed = rawInput.trim();
    if (trimmed.length === 0 || trimmed.indexOf(' ') >= 0) { return false; }
    return UrlHelper.SCHEME_REGEX.test(trimmed) || UrlHelper.LOCALHOST_REGEX.test(trimmed) ||
      UrlHelper.IP_REGEX.test(trimmed) || UrlHelper.DOMAIN_REGEX.test(trimmed);
  }

  public static formatDisplayHost(url: string): string {
    if (!url || url.length === 0) { return ''; }
    let cleaned = url;
    if (cleaned.startsWith('https://')) { cleaned = cleaned.substring(8); }
    else if (cleaned.startsWith('http://')) { cleaned = cleaned.substring(7); }
    if (cleaned.startsWith('www.')) { cleaned = cleaned.substring(4); }
    const slashIdx = cleaned.indexOf('/');
    return slashIdx > 0 ? cleaned.substring(0, slashIdx) : cleaned;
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

  public static getAccentForHost(url: string): string {
    const host = UrlHelper.formatDisplayHost(url);
    let hash = 0;
    for (let i = 0; i < host.length; i++) {
      hash = (hash * 31 + host.charCodeAt(i)) % 10000;
    }
    return UrlHelper.ACCENT_PALETTE[Math.abs(hash) % UrlHelper.ACCENT_PALETTE.length];
  }
}
