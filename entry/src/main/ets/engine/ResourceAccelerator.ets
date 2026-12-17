import { AdBlocker } from './AdBlocker';

export class ResourceAccelerator {
  public static createEmptyBlockedResponse(): WebResourceResponse {
    const response = new WebResourceResponse();
    response.setResponseCode(204);
    response.setReasonMessage('No Content');
    response.setResponseMimeType('text/plain');
    response.setResponseEncoding('utf-8');
    response.setResponseData('');
    response.setResponseIsReady(true);
    return response;
  }

  public static handleInterceptRequest(
    request: WebResourceRequest,
    tabId: string,
    pageUrl: string
  ): WebResourceResponse | null {
    if (!AdBlocker.isEnabled()) { return null; }
    let requestUrl = '';
    try {
      if (request.isMainFrame()) { return null; }
      requestUrl = request.getRequestUrl();
    } catch (_err) {
      return null;
    }
    if (requestUrl.length > 0 && AdBlocker.shouldBlockRequest(requestUrl, pageUrl, false)) {
      AdBlocker.recordBlocked(tabId);
      return ResourceAccelerator.createEmptyBlockedResponse();
    }
    return null;
  }

  public static isSafeNavigationScheme(url: string): boolean {
    if (!url || url.length === 0) { return false; }
    const lower = url.trim().toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://') ||
      lower.startsWith('about:') || lower.startsWith('data:') ||
      lower.startsWith('blob:') || lower.startsWith('file://');
  }

  public static extractHost(url: string): string {
    return AdBlocker.extractHost(url);
  }
}
