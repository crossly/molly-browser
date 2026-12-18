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
}
