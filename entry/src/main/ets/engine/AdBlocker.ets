/**
 * High-performance ad & tracker blocker for Molly Browser (ArkWeb).
 * O(1) lazy domain Set, zero-alloc HTTP(S) fast-path, 1-slot whitelist cache, and 'ad'-gated path scan.
 */
export class AdBlocker {
  private static enabled: boolean = true;
  private static totalBlockedCount: number = 0;
  private static readonly whitelist: Set<string> = new Set<string>();
  private static readonly tabBlockedCounts: Map<string, number> = new Map<string, number>();
  private static blockedDomainsCache: Set<string> | null = null;
  private static cachedWlUrl: string = '';
  private static cachedWlHit: boolean = false;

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

  private static readonly PATH_AD_RULES: string[] = [
    '/pagead/', '/adserver/', '/ads/js/', '/adservice/', '/adsystem/', '/ad_iframe', '/adbanner',
    '/banner_ad', '/googleads', '/pagead2/', '/adsense/', '/adtrack', '/adclick', '/adpixel', '/popads'
  ];

  private static getBlockedDomains(): Set<string> {
    if (AdBlocker.blockedDomainsCache === null) {
      const set = new Set<string>();
      const data = AdBlocker.BLOCKED_DOMAIN_DATA;
      for (let s = 0; s < data.length; ) {
        const idx = data.indexOf(' ', s);
        const e = idx >= 0 ? idx : data.length;
        if (e > s) { set.add(data.substring(s, e)); }
        s = e + 1;
      }
      AdBlocker.blockedDomainsCache = set;
    }
    return AdBlocker.blockedDomainsCache;
  }

  public static isEnabled(): boolean { return AdBlocker.enabled; }
  public static setEnabled(enabled: boolean): void { AdBlocker.enabled = enabled; }

  private static getHttpSchemeEnd(url: string): number {
    if (url.length < 8 || (url.charCodeAt(0) | 32) !== 104 || (url.charCodeAt(1) | 32) !== 116 ||
      (url.charCodeAt(2) | 32) !== 116 || (url.charCodeAt(3) | 32) !== 112) { return -1; }
    const c4 = url.charCodeAt(4);
    if (c4 === 58 && url.charCodeAt(5) === 47 && url.charCodeAt(6) === 47) { return 7; }
    return ((c4 | 32) === 115 && url.charCodeAt(5) === 58 && url.charCodeAt(6) === 47 && url.charCodeAt(7) === 47) ? 8 : -1;
  }

  private static extractHttpHostEnd(lowerUrl: string, schemeEnd: number): number {
    for (let i = schemeEnd; i < lowerUrl.length; i++) {
      const ch = lowerUrl.charCodeAt(i);
      if (ch === 47 || ch === 63 || ch === 35) { return i; }
    }
    return lowerUrl.length;
  }

  private static cleanHost(rawHost: string): string {
    let host = rawHost;
    const at = host.lastIndexOf('@'); if (at >= 0) { host = host.substring(at + 1); }
    if (host.length === 0) { return ''; }
    if (host.charCodeAt(0) === 91) { const cb = host.indexOf(']'); return cb > 0 ? host.substring(0, cb + 1) : ''; }
    const port = host.indexOf(':'); if (port >= 0) { host = host.substring(0, port); }
    let end = host.length;
    while (end > 0 && host.charCodeAt(end - 1) === 46) { end--; }
    return end === host.length ? host : host.substring(0, end);
  }

  private static extractHost(url: string): string {
    if (!url || url.length === 0) { return ''; }
    const low = url.trim().toLowerCase();
    if (low.length === 0 || low.startsWith('about:') || low.startsWith('data:') || low.startsWith('blob:') ||
      low.startsWith('javascript:') || low.startsWith('file:') || low.startsWith('mailto:') || low.startsWith('tel:')) { return ''; }
    let start = 0;
    const si = low.indexOf('://');
    if (si >= 0) { start = si + 3; }
    else if (low.startsWith('//')) { start = 2; }
    else {
      const c = low.indexOf(':'); const s = low.indexOf('/'); const d = low.indexOf('.');
      if (c >= 0 && (s < 0 || c < s) && (d < 0 || c < d) && low.substring(0, c) !== 'localhost') { return ''; }
    }
    return AdBlocker.cleanHost(low.substring(start, AdBlocker.extractHttpHostEnd(low, start)));
  }

  private static normalizeWhitelistHost(pageUrl: string): string {
    const host = AdBlocker.extractHost(pageUrl);
    return host.startsWith('www.') && host.length > 4 ? host.substring(4) : host;
  }

  private static findSuffixInSet(host: string, target: Set<string>): string {
    if (host.length === 0 || target.size === 0) { return ''; }
    if (target.has(host)) { return host; }
    for (let dot = host.indexOf('.'); dot >= 0 && dot < host.length - 1; dot = host.indexOf('.', dot + 1)) {
      const p = host.substring(dot + 1);
      if (p.indexOf('.') < 0) { break; }
      if (target.has(p)) { return p; }
    }
    return '';
  }

  private static invalidateWhitelistCache(): void { AdBlocker.cachedWlUrl = ''; AdBlocker.cachedWlHit = false; }

  public static isWhitelisted(pageUrl: string): boolean {
    if (AdBlocker.whitelist.size === 0 || pageUrl.length === 0) { return false; }
    if (pageUrl === AdBlocker.cachedWlUrl) { return AdBlocker.cachedWlHit; }
    const hit = AdBlocker.findSuffixInSet(AdBlocker.normalizeWhitelistHost(pageUrl), AdBlocker.whitelist).length > 0;
    AdBlocker.cachedWlUrl = pageUrl; AdBlocker.cachedWlHit = hit;
    return hit;
  }
  public static toggleWhitelist(pageUrl: string): boolean {
    const host = AdBlocker.normalizeWhitelistHost(pageUrl);
    if (host.length === 0) { return false; }
    AdBlocker.invalidateWhitelistCache();
    const existing = AdBlocker.findSuffixInSet(host, AdBlocker.whitelist);
    if (existing.length > 0) { AdBlocker.whitelist.delete(existing); return false; }
    AdBlocker.whitelist.add(host);
    return true;
  }
  public static getWhitelistArray(): string[] {
    const hosts: string[] = []; AdBlocker.whitelist.forEach((h: string) => { hosts.push(h); }); return hosts;
  }
  public static loadWhitelist(hosts: string[]): void {
    AdBlocker.whitelist.clear(); AdBlocker.invalidateWhitelistCache();
    for (let i = 0; i < hosts.length; i++) {
      const h = AdBlocker.normalizeWhitelistHost(hosts[i]);
      if (h.length > 0) { AdBlocker.whitelist.add(h); }
    }
  }
  public static getTotalBlockedCount(): number { return AdBlocker.totalBlockedCount; }
  public static getTabBlockedCount(tabId: string): number { return AdBlocker.tabBlockedCounts.get(tabId) ?? 0; }
  public static resetTabCount(tabId: string): void { AdBlocker.tabBlockedCounts.set(tabId, 0); }
  public static removeTab(tabId: string): void { AdBlocker.tabBlockedCounts.delete(tabId); }
  public static recordBlocked(tabId: string): number {
    AdBlocker.totalBlockedCount += 1;
    if (tabId.length === 0) { return 0; }
    const next = AdBlocker.getTabBlockedCount(tabId) + 1;
    AdBlocker.tabBlockedCounts.set(tabId, next);
    return next;
  }

  public static shouldBlockRequest(requestUrl: string, pageUrl: string, isMainFrame: boolean): boolean {
    if (!AdBlocker.enabled || isMainFrame || !requestUrl) { return false; }
    const schemeEnd = AdBlocker.getHttpSchemeEnd(requestUrl);
    if (schemeEnd < 0) { return false; }
    if (AdBlocker.whitelist.size > 0 && pageUrl.length > 0 && AdBlocker.isWhitelisted(pageUrl)) { return false; }
    const lowerUrl = requestUrl.toLowerCase();
    const hostEnd = AdBlocker.extractHttpHostEnd(lowerUrl, schemeEnd);
    const host = AdBlocker.cleanHost(lowerUrl.substring(schemeEnd, hostEnd));
    if (host.length > 0 && AdBlocker.findSuffixInSet(host, AdBlocker.getBlockedDomains()).length > 0) { return true; }
    if (hostEnd < lowerUrl.length) {
      if (lowerUrl.indexOf('ad', hostEnd) >= 0) {
        for (let i = 0; i < AdBlocker.PATH_AD_RULES.length; i++) {
          if (lowerUrl.indexOf(AdBlocker.PATH_AD_RULES[i], hostEnd) >= 0) { return true; }
        }
      }
      if (lowerUrl.indexOf('/cpro/ui/', hostEnd) >= 0) { return true; }
    }
    return lowerUrl.indexOf('googlesyndication', schemeEnd) >= 0 || lowerUrl.indexOf('popunder', schemeEnd) >= 0 ||
      lowerUrl.indexOf('doubleclick', schemeEnd) >= 0;
  }
}
