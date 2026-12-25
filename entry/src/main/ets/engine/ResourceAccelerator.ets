import { AdBlocker } from './AdBlocker';

export class ResourceAccelerator {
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

  public static isSafeNavigationScheme(url: string): boolean {
    if (!url || url.length === 0) { return false; }
    if (url.startsWith('https://') || url.startsWith('http://')) { return true; }
    const lower = url.trim().toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://') ||
      lower.startsWith('about:') || lower.startsWith('data:') ||
      lower.startsWith('blob:') || lower.startsWith('file://');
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
    if (low.startsWith('javascript:')) { return false; }
    const colon = low.indexOf(':');
    if (colon <= 0) { return false; }
    const first = low.charAt(0);
    if (!(first >= 'a' && first <= 'z')) { return false; }
    for (let i = 1; i < colon; i++) {
      const c = low.charAt(i);
      const ok = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c === '+' || c === '-' || c === '.';
      if (!ok) { return false; }
    }
    return true;
  }
}
