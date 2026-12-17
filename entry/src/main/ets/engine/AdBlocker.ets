/**
 * High-performance ad & tracker blocker for Molly Browser (ArkWeb).
 * O(1) lazy-initialized domain Set with zero regex and zero array allocations on the hot path.
 */
export class AdBlocker {
  public static enabled: boolean = true;
  public static totalBlockedCount: number = 0;
  private static readonly whitelist: Set<string> = new Set<string>();
  private static readonly tabBlockedCounts: Map<string, number> = new Map<string, number>();
  private static blockedDomainsCache: Set<string> | null = null;

  private static readonly BLOCKED_DOMAIN_DATA: string =
    'doubleclick.net doubleclick.com googlesyndication.com googleadservices.com adservice.google.com google-analytics.com googletagmanager.com googletagservices.com 2mdn.net admob.com app-measurement.com taboola.com outbrain.com criteo.com criteo.net pubmatic.com rubiconproject.com openx.net adnxs.com ' +
    'amazon-adsystem.com adsystem.com adsrvr.org adform.net adroll.com adsafeprotected.com advertising.com bidswitch.net casalemedia.com doubleverify.com exoclick.com flashtalking.com indexww.com lijit.com media.net mediavine.com mgid.com moatads.com mookie1.com popads.net popcash.net propellerads.com ' +
    'revcontent.com serving-sys.com sharethrough.com smartadserver.com spotxchange.com springserve.com teads.tv triplelift.com 3lift.com yieldmo.com yieldlab.net zedo.com applovin.com inmobi.com ironsrc.com chartboost.com fyber.com smaato.net vungle.com unityads.unity3d.com moengage.com quantserve.com ' +
    'scorecardresearch.com omtrdc.net demdex.net bluekai.com krxd.net rlcdn.com everesttech.net mathtag.com tapad.com crwdcntrl.net eyeota.net exelator.com agkn.com intentiq.com id5-sync.com liveintent.com liadm.com permutive.com bounceexchange.com hotjar.com mixpanel.com segment.io amplitude.com ' +
    'appsflyer.com adjust.com chartbeat.com chartbeat.net nr-data.net clarity.ms bat.bing.com analytics.tiktok.com ads.tiktok.com pixel.facebook.com an.facebook.com ads-twitter.com analytics.twitter.com ads.linkedin.com snap.licdn.com ads.pinterest.com ct.pinterest.com ads.reddit.com events.reddit.com ' +
    'fullstory.com mouseflow.com crazyegg.com kissmetrics.com heapanalytics.com clevertap.com braze.com cpro.baidu.com pos.baidu.com hm.baidu.com eclick.baidu.com cbjs.baidu.com als.baidu.com nsclick.baidu.com mobads.baidu.com afd.baidu.com dup.baidustatic.com union.sogou.com inte.sogou.com pb.sogou.com ' +
    'theta.sogoucdn.com tanx.com alimama.cn alimama.com atanx.alicdn.com mmstat.com s.click.taobao.com simba.taobao.com re.taobao.com adash.man.aliyuncs.com adashx.m.taobao.com umeng.com cnzz.com gdt.qq.com e.qq.com pgdt.gtimg.cn pingjs.qq.com tajs.qq.com tcss.qq.com beacon.qq.com s.union.360.cn ' +
    'lianmeng.360.cn mv.360.cn mediav.com ad.toutiao.com pangolin-sdk-toutiao.com pglstatp-toutiao.com mon.snssdk.com log.snssdk.com ad.sina.com.cn sax.sina.com.cn beacon.sina.com.cn ad.163.com g.163.com nex.163.com analytics.163.com ad.sohu.com aty.sohu.com pv.sohu.com dsp.jd.com x.jd.com ' +
    'mercury.jd.com janapi.jd.com ad.xiaomi.com data.mistat.xiaomi.com tracking.miui.com adx.ads.oppomobile.com adsfs.oppomobile.com adreq.vivo.com.cn metrics.data.hicloud.com logservice.hicloud.com 51.la 51yes.com growingio.com sensorsdata.cn talkingdata.com miaozhen.com admaster.com.cn irs01.com ' +
    'allyes.com ipinyou.com baifendian.com agrantsem.com gridsumdissector.com wrating.com kejet.net';

  private static readonly PATH_SUBSTRING_RULES: string[] = [
    '/pagead/', '/adserver/', '/ads/js/', 'googlesyndication', 'popunder', 'doubleclick',
    '/adservice/', '/adsystem/', '/ad_iframe', '/adbanner', '/banner_ad', '/googleads',
    '/pagead2/', '/adsense/', '/adtrack', '/adclick', '/adpixel', '/popads', '/cpro/ui/'
  ];

  private static getBlockedDomains(): Set<string> {
    if (AdBlocker.blockedDomainsCache === null) {
      const set = new Set<string>();
      const data = AdBlocker.BLOCKED_DOMAIN_DATA;
      for (let start = 0; start < data.length; ) {
        const idx = data.indexOf(' ', start);
        const end = idx >= 0 ? idx : data.length;
        if (end > start) { set.add(data.substring(start, end)); }
        start = end + 1;
      }
      AdBlocker.blockedDomainsCache = set;
    }
    return AdBlocker.blockedDomainsCache;
  }

  public static isEnabled(): boolean { return AdBlocker.enabled; }
  public static setEnabled(enabled: boolean): void { AdBlocker.enabled = enabled; }
  public static toggleEnabled(): boolean { AdBlocker.enabled = !AdBlocker.enabled; return AdBlocker.enabled; }
  public static getRuleCount(): number { return AdBlocker.getBlockedDomains().size + AdBlocker.PATH_SUBSTRING_RULES.length; }

  public static extractHost(url: string): string {
    if (!url || url.length === 0) { return ''; }
    const lower = url.trim().toLowerCase();
    if (lower.length === 0 || lower.startsWith('about:') || lower.startsWith('data:') ||
      lower.startsWith('blob:') || lower.startsWith('javascript:') || lower.startsWith('file:') ||
      lower.startsWith('mailto:') || lower.startsWith('tel:')) { return ''; }
    let start = 0;
    const schemeIdx = lower.indexOf('://');
    if (schemeIdx >= 0) { start = schemeIdx + 3; }
    else if (lower.startsWith('//')) { start = 2; }
    else {
      const cIdx = lower.indexOf(':'); const sIdx = lower.indexOf('/'); const dIdx = lower.indexOf('.');
      if (cIdx >= 0 && (sIdx < 0 || cIdx < sIdx) && (dIdx < 0 || cIdx < dIdx) && lower.substring(0, cIdx) !== 'localhost') { return ''; }
    }
    let end = lower.length;
    const pIdx = lower.indexOf('/', start); if (pIdx >= 0 && pIdx < end) { end = pIdx; }
    const qIdx = lower.indexOf('?', start); if (qIdx >= 0 && qIdx < end) { end = qIdx; }
    const hIdx = lower.indexOf('#', start); if (hIdx >= 0 && hIdx < end) { end = hIdx; }
    let host = lower.substring(start, end);
    const atIdx = host.lastIndexOf('@'); if (atIdx >= 0) { host = host.substring(atIdx + 1); }
    if (host.length === 0) { return ''; }
    if (host.startsWith('[')) {
      const closeBracket = host.indexOf(']');
      return closeBracket > 0 ? host.substring(0, closeBracket + 1) : '';
    }
    const portIdx = host.indexOf(':'); if (portIdx >= 0) { host = host.substring(0, portIdx); }
    let trimEnd = host.length;
    while (trimEnd > 0 && host.charCodeAt(trimEnd - 1) === 46) { trimEnd--; }
    return trimEnd === host.length ? host : host.substring(0, trimEnd);
  }

  private static normalizeWhitelistHost(pageUrl: string): string {
    const host = AdBlocker.extractHost(pageUrl);
    return host.startsWith('www.') && host.length > 4 ? host.substring(4) : host;
  }

  private static findSuffixInSet(host: string, target: Set<string>): string {
    if (host.length === 0 || target.size === 0) { return ''; }
    if (target.has(host)) { return host; }
    for (let dotIdx = host.indexOf('.'); dotIdx >= 0 && dotIdx < host.length - 1; dotIdx = host.indexOf('.', dotIdx + 1)) {
      const parent = host.substring(dotIdx + 1);
      if (parent.indexOf('.') < 0) { break; }
      if (target.has(parent)) { return parent; }
    }
    return '';
  }

  public static isWhitelisted(pageUrl: string): boolean {
    return AdBlocker.whitelist.size > 0 && AdBlocker.findSuffixInSet(AdBlocker.normalizeWhitelistHost(pageUrl), AdBlocker.whitelist).length > 0;
  }
  public static toggleWhitelist(pageUrl: string): boolean {
    const host = AdBlocker.normalizeWhitelistHost(pageUrl);
    if (host.length === 0) { return false; }
    const existing = AdBlocker.findSuffixInSet(host, AdBlocker.whitelist);
    if (existing.length > 0) { AdBlocker.whitelist.delete(existing); return false; }
    AdBlocker.whitelist.add(host);
    return true;
  }
  public static addToWhitelist(pageUrl: string): void {
    const host = AdBlocker.normalizeWhitelistHost(pageUrl);
    if (host.length > 0) { AdBlocker.whitelist.add(host); }
  }
  public static removeFromWhitelist(pageUrl: string): void {
    const existing = AdBlocker.findSuffixInSet(AdBlocker.normalizeWhitelistHost(pageUrl), AdBlocker.whitelist);
    if (existing.length > 0) { AdBlocker.whitelist.delete(existing); }
  }
  public static getWhitelistArray(): string[] {
    const hosts: string[] = [];
    AdBlocker.whitelist.forEach((host: string) => { hosts.push(host); });
    return hosts;
  }
  public static loadWhitelist(hosts: string[]): void {
    AdBlocker.whitelist.clear();
    for (let i = 0; i < hosts.length; i++) { AdBlocker.addToWhitelist(hosts[i]); }
  }
  public static getTotalBlockedCount(): number { return AdBlocker.totalBlockedCount; }
  public static setTotalBlockedCount(count: number): void { AdBlocker.totalBlockedCount = count > 0 ? Math.floor(count) : 0; }
  public static getTabBlockedCount(tabId: string): number { const c = AdBlocker.tabBlockedCounts.get(tabId); return c !== undefined ? c : 0; }
  public static resetTabCount(tabId: string): void { AdBlocker.tabBlockedCounts.set(tabId, 0); }
  public static removeTab(tabId: string): void { AdBlocker.tabBlockedCounts.delete(tabId); }
  public static recordBlocked(tabId: string): number {
    AdBlocker.totalBlockedCount += 1;
    if (tabId.length === 0) { return 0; }
    const next = AdBlocker.getTabBlockedCount(tabId) + 1;
    AdBlocker.tabBlockedCounts.set(tabId, next);
    return next;
  }
  public static resetStats(): void { AdBlocker.totalBlockedCount = 0; AdBlocker.tabBlockedCounts.clear(); }

  public static shouldBlockRequest(requestUrl: string, pageUrl: string, isMainFrame: boolean): boolean {
    if (!AdBlocker.enabled || isMainFrame || !requestUrl || requestUrl.length === 0) { return false; }
    const lowerUrl = requestUrl.toLowerCase();
    if (!lowerUrl.startsWith('http://') && !lowerUrl.startsWith('https://')) { return false; }
    if (AdBlocker.whitelist.size > 0 && pageUrl.length > 0 && AdBlocker.isWhitelisted(pageUrl)) { return false; }
    const host = AdBlocker.extractHost(lowerUrl);
    if (host.length > 0 && AdBlocker.findSuffixInSet(host, AdBlocker.getBlockedDomains()).length > 0) { return true; }
    for (let i = 0; i < AdBlocker.PATH_SUBSTRING_RULES.length; i++) {
      if (lowerUrl.indexOf(AdBlocker.PATH_SUBSTRING_RULES[i]) >= 0) { return true; }
    }
    return false;
  }
}
