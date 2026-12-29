import { AdBlocker } from './AdBlocker';

export class ResourceAccelerator {
  public static isSpeculativePrerenderRequest(headers: Array<Header> | undefined): boolean {
    if (!headers || headers.length === 0) { return false; }
    for (let i = 0; i < headers.length; i++) {
      const h = headers[i];
      if (!h || !h.headerKey || !h.headerValue) { continue; }
      const k = h.headerKey.trim().toLowerCase();
      if (k === 'sec-purpose' || k === 'purpose') {
        const v = h.headerValue.trim().toLowerCase();
        if (v.indexOf('prerender') >= 0 || v.indexOf('prefetch') >= 0) {
          return true;
        }
      }
    }
    return false;
  }

  public static createEmptyCancelledPrerenderResponse(): WebResourceResponse {
    const response = new WebResourceResponse();
    response.setResponseCode(503);
    response.setReasonMessage('Service Unavailable');
    response.setResponseMimeType('text/plain');
    response.setResponseEncoding('utf-8');
    response.setResponseData('');
    response.setResponseIsReady(true);
    return response;
  }

  private static createEmptyBlockedResponse(): WebResourceResponse {
    const response = new WebResourceResponse();
    response.setResponseCode(403);
    response.setReasonMessage('Blocked');
    response.setResponseMimeType('text/plain');
    response.setResponseEncoding('utf-8');
    response.setResponseData('');
    response.setResponseIsReady(true);
    return response;
  }

  public static handleInterceptRequest(
    request: WebResourceRequest,
    tabId: string,
    pageUrl: string,
    isIncognito: boolean = false
  ): WebResourceResponse | null {
    if (!AdBlocker.isEnabled()) { return null; }
    let requestUrl = '';
    try {
      if (request.isMainFrame()) { return null; }
      requestUrl = request.getRequestUrl();
    } catch (_err) {
      return null;
    }
    if (requestUrl.length >= 8 && AdBlocker.shouldBlockRequest(requestUrl, pageUrl, false, isIncognito)) {
      AdBlocker.recordBlocked(tabId);
      return ResourceAccelerator.createEmptyBlockedResponse();
    }
    if (requestUrl.length >= 10 && AdBlocker.isAiEnabled()) {
      let headers: Array<Header> | undefined = undefined;
      try {
        headers = request.getRequestHeader();
      } catch (_e) {}
      if (AdBlocker.shouldBlockByAiNet(requestUrl, pageUrl, headers, isIncognito)) {
        AdBlocker.recordAiNetHit(tabId);
        return ResourceAccelerator.createEmptyBlockedResponse();
      }
    }
    return null;
  }

  private static readonly BLOCKED_EXTERNAL_SCHEMES: ReadonlySet<string> = new Set<string>([
    'javascript', 'vbscript', 'data', 'blob', 'file', 'about',
    'content', 'datashare', 'internal', 'resource', 'arkweb',
    'chrome', 'devtools', 'view-source'
  ]);

  public static isBlockedExternalLaunchScheme(url: string): boolean {
    if (!url || url.length === 0) { return true; }
    const low = url.trim().toLowerCase();
    const colon = low.indexOf(':');
    if (colon <= 0) { return false; }
    return ResourceAccelerator.BLOCKED_EXTERNAL_SCHEMES.has(low.slice(0, colon));
  }

  public static isSafeNavigationScheme(url: string): boolean {
    if (!url || url.length === 0) { return false; }
    if (url.startsWith('https://') || url.startsWith('http://')) { return true; }
    const lower = url.trim().toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://') ||
      lower.startsWith('about:') || lower.startsWith('data:') ||
      lower.startsWith('blob:') || lower.startsWith('file:');
  }

  /**
   * True for custom app deep-link schemes such as tg://, weixin://, mailto: or tel:.
   * ArkWeb cannot render these URLs itself — when allowed they must be handed to the system
   * (startAbility viewData) instead of being loaded in the webview (which would show an error page).
   */
  public static isExternalAppScheme(url: string): boolean {
    if (!url || url.length === 0) { return false; }
    const t = url.trim();
    if (t.length === 0 || ResourceAccelerator.isSafeNavigationScheme(t)) { return false; }
    const low = t.toLowerCase();
    const colon = low.indexOf(':');
    if (colon <= 0) { return false; }
    const scheme = low.slice(0, colon);
    if (ResourceAccelerator.BLOCKED_EXTERNAL_SCHEMES.has(scheme)) { return false; }
    const first = scheme.charAt(0);
    if (!(first >= 'a' && first <= 'z')) { return false; }
    for (let i = 1; i < scheme.length; i++) {
      const c = scheme.charAt(i);
      const ok = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c === '+' || c === '-' || c === '.';
      if (!ok) { return false; }
    }
    return true;
  }

  /**
   * True for official Huawei AppGallery / AppTest HarmonyOS App Linking HTTPS URLs
   * (e.g. https://appgallery.huawei.com/apptest/<id> or /app/<id>).
   * Their web pages only render an install-guide fallback and rely on HarmonyOS App Linking
   * (`openLink(url, { appLinkingOnly: true })`) to launch AppTest / AppGallery natively.
   */
  public static isOfficialHarmonyAppLink(url: string): boolean {
    if (!url || url.length < 16) { return false; }
    const low = url.trim().toLowerCase();
    if (!low.startsWith('https://')) { return false; }
    const afterScheme = low.slice(8);
    const slashIdx = afterScheme.indexOf('/');
    if (slashIdx <= 0) { return false; }
    const authority = afterScheme.slice(0, slashIdx);
    if (authority.indexOf('@') >= 0) { return false; }
    const colonIdx = authority.indexOf(':');
    const host = colonIdx >= 0 ? authority.slice(0, colonIdx) : authority;
    if (colonIdx >= 0 && authority.slice(colonIdx + 1) !== '443') { return false; }
    if (
      host !== 'appgallery.huawei.com' &&
      host !== 'appgallery.cloud.huawei.com' &&
      host !== 'appgallery1.huawei.com'
    ) {
      return false;
    }
    const pathAndQuery = afterScheme.slice(slashIdx);
    const qIdx = pathAndQuery.indexOf('?');
    const hIdx = pathAndQuery.indexOf('#');
    let pathEnd = pathAndQuery.length;
    if (qIdx >= 0 && qIdx < pathEnd) { pathEnd = qIdx; }
    if (hIdx >= 0 && hIdx < pathEnd) { pathEnd = hIdx; }
    const path = pathAndQuery.slice(0, pathEnd);
    return (
      (path.startsWith('/apptest/') && path.length > '/apptest/'.length) ||
      (path.startsWith('/app/') && path.length > '/app/'.length) ||
      (path.startsWith('/ag/') && path.length > '/ag/'.length)
    );
  }
}
