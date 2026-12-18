import { describe, beforeEach, afterEach, it, expect } from '@ohos/hypium';
import { BookmarkItem, BrowserTab, RenderModeSetting, SearchEngineId, ToolbarPosition, UserAgentPresetId } from '../main/ets/model/BrowserTypes';
import { GestureController } from '../main/ets/engine/GestureController';
import { UrlHelper } from '../main/ets/engine/UrlHelper';
import { UserAgentManager } from '../main/ets/engine/UserAgentManager';
import { AppVersion } from '../main/ets/model/AppVersion';
import {
  buildWindowSafeInsets, classifyFormFactor, layoutMetricsEqual, resolveChromeViewportMetrics,
  resolveLayoutMetrics, resolveWidthBreakpoint, shouldImmersiveTopForFormFactor
} from '../main/ets/model/LayoutMetrics';
import { AdBlocker } from '../main/ets/engine/AdBlocker';
import { PerformanceMonitor } from '../main/ets/engine/PerformanceMonitor';
import { FaviconService } from '../main/ets/services/FaviconService';
import { ShareService } from '../main/ets/services/ShareService';
import { BookmarkPortabilityService } from '../main/ets/services/BookmarkPortabilityService';

export default function mollyCoreTest(): void {
  describe('UrlHelperTest', () => {
    it('resolvesExplicitUrlsAndDomains', 0, () => {
      expect(UrlHelper.resolveInput('https://github.com/harmony', SearchEngineId.BING))
        .assertEqual('https://github.com/harmony');
      expect(UrlHelper.resolveInput('github.com', SearchEngineId.BING))
        .assertEqual('https://github.com');
      expect(UrlHelper.resolveInput('developer.huawei.com/consumer', SearchEngineId.BAIDU))
        .assertEqual('https://developer.huawei.com/consumer');
      expect(UrlHelper.resolveInput('localhost:8080/api', SearchEngineId.BING))
        .assertEqual('http://localhost:8080/api');
      expect(UrlHelper.resolveInput('192.168.1.1:3000', SearchEngineId.BING))
        .assertEqual('http://192.168.1.1:3000');
      expect(UrlHelper.resolveInput('about:blank', SearchEngineId.BING))
        .assertEqual('about:blank');
      expect(UrlHelper.resolveInput('   ', SearchEngineId.BING))
        .assertEqual('');
    });

    it('resolvesSearchQueriesAcrossEngines', 0, () => {
      const bingUrl = UrlHelper.resolveInput('harmonyos arkweb', SearchEngineId.BING);
      expect(bingUrl).assertContain('https://cn.bing.com/search?q=');
      expect(bingUrl).assertContain('harmonyos%20arkweb');

      const baiduUrl = UrlHelper.resolveInput('鸿蒙浏览器', SearchEngineId.BAIDU);
      expect(baiduUrl).assertContain('https://www.baidu.com/s?wd=');

      const sogouUrl = UrlHelper.resolveInput('molly browser', SearchEngineId.SOGOU);
      expect(sogouUrl).assertContain('https://m.sogou.com/web/searchList.jsp?keyword=');

      const quarkUrl = UrlHelper.resolveInput('arkweb', SearchEngineId.QUARK);
      expect(quarkUrl).assertContain('https://quark.sm.cn/s?q=');

      const googleUrl = UrlHelper.resolveInput('harmonyos next', SearchEngineId.GOOGLE);
      expect(googleUrl).assertContain('https://www.google.com/search?q=');

      const ddgUrl = UrlHelper.resolveInput('molly browser', SearchEngineId.DUCKDUCKGO);
      expect(ddgUrl).assertContain('https://duckduckgo.com/?q=');

      const yahooUrl = UrlHelper.resolveInput('arkui', SearchEngineId.YAHOO);
      expect(yahooUrl).assertContain('https://search.yahoo.com/search?p=');
    });

    it('detectsUrlLikeStringsAndFormatsHosts', 0, () => {
      expect(UrlHelper.looksLikeUrl('https://example.com')).assertTrue();
      expect(UrlHelper.looksLikeUrl('example.com/docs')).assertTrue();
      expect(UrlHelper.looksLikeUrl('localhost:5173')).assertTrue();
      expect(UrlHelper.looksLikeUrl('hello world')).assertFalse();
      expect(UrlHelper.looksLikeUrl('')).assertFalse();

      expect(UrlHelper.formatDisplayHost('https://www.github.com/trending')).assertEqual('github.com');
      expect(UrlHelper.formatDisplayHost('http://www.example.org/a/b')).assertEqual('example.org');
      expect(UrlHelper.formatDisplayHost('https://m.bilibili.com/video/1')).assertEqual('m.bilibili.com');
      expect(UrlHelper.formatDisplayHost('https://example.com?q=secret#frag')).assertEqual('example.com');
      expect(UrlHelper.formatDisplayHost('https://www.example.com#section')).assertEqual('example.com');
      expect(UrlHelper.formatDisplayHost('file:///data/storage/el2/offline/a.mht')).assertEqual('离线网页');
      expect(UrlHelper.formatDisplayHost('')).assertEqual('');
    });

    it('checksSecurityAndGeneratesMonograms', 0, () => {
      expect(UrlHelper.isSecureUrl('https://developer.mozilla.org')).assertTrue();
      expect(UrlHelper.isSecureUrl('http://example.com')).assertFalse();
      expect(UrlHelper.isSecureUrl('about:blank')).assertFalse();

      expect(UrlHelper.getMonogram('GitHub', 'https://github.com')).assertEqual('G');
      expect(UrlHelper.getMonogram('知乎', '')).assertEqual('知');
      expect(UrlHelper.getMonogram('', '')).assertEqual('M');

      const accent = UrlHelper.getAccentForHost('https://github.com');
      expect(accent.startsWith('#')).assertTrue();
      expect(accent.length).assertEqual(7);
    });
  });

  describe('UserAgentManagerTest', () => {
    it('providesValidChromeMobileAndDesktopUserAgents', 0, () => {
      expect(UserAgentManager.CHROME_VERSION.startsWith('134.')).assertTrue();

      const mobileUa = UserAgentManager.getUserAgent(false);
      expect(mobileUa).assertEqual(UserAgentManager.CHROME_MOBILE_UA);
      expect(mobileUa).assertContain('Chrome/134.');
      expect(mobileUa).assertContain(AppVersion.UA_TOKEN);
      expect(mobileUa).assertContain('Mobile');
      expect(mobileUa).assertContain('Android');
      expect(mobileUa).assertContain('AppleWebKit/537.36');

      const desktopUa = UserAgentManager.getUserAgent(true);
      expect(desktopUa).assertEqual(UserAgentManager.CHROME_DESKTOP_UA);
      expect(desktopUa).assertContain('Chrome/134.');
      expect(desktopUa).assertContain(AppVersion.UA_TOKEN);
      expect(desktopUa).assertContain('X11; Linux x86_64');
      expect(desktopUa.indexOf('Mobile') >= 0).assertFalse();

      const harmonyUa = UserAgentManager.resolveUserAgent(UserAgentPresetId.HARMONY_NATIVE, '', false);
      expect(harmonyUa).assertContain('OpenHarmony 6.0');
      expect(harmonyUa).assertContain('Android 14');
      expect(harmonyUa).assertContain('ArkWeb/');
      expect(harmonyUa).assertContain('Chrome/134.');
      expect(harmonyUa).assertContain('Mobile Safari/537.36');
      expect(harmonyUa).assertContain(AppVersion.UA_TOKEN);
    });
  });

  describe('PerformanceMonitorTest', () => {
    beforeEach(() => {
      PerformanceMonitor.reset();
    });

    afterEach(() => {
      PerformanceMonitor.reset();
    });

    it('recordsPageLoadDurationsAndRollingAverage', 0, () => {
      expect(PerformanceMonitor.getAverageLoadMs()).assertEqual(0);
      expect(PerformanceMonitor.getLastLoadMs()).assertEqual(0);
      expect(PerformanceMonitor.recordPageEnd('missing_tab', 2000)).assertEqual(0);

      PerformanceMonitor.recordPageStart('tab_1', 1000);
      const firstDuration = PerformanceMonitor.recordPageEnd('tab_1', 1420);
      expect(firstDuration).assertEqual(420);
      expect(PerformanceMonitor.getLastLoadMs()).assertEqual(420);
      expect(PerformanceMonitor.getAverageLoadMs()).assertEqual(420);

      PerformanceMonitor.recordPageStart('tab_2', 2000);
      const secondDuration = PerformanceMonitor.recordPageEnd('tab_2', 2180);
      expect(secondDuration).assertEqual(180);
      expect(PerformanceMonitor.getLastLoadMs()).assertEqual(180);
      expect(PerformanceMonitor.getAverageLoadMs()).assertEqual(300);

      // Re-ending the same tab without a new start should return 0.
      expect(PerformanceMonitor.recordPageEnd('tab_2', 2500)).assertEqual(0);
    });

    it('estimatesMemorySavedAccurately', 0, () => {
      expect(PerformanceMonitor.estimateMemorySavedMb(0, 0)).assertEqual(0);
      expect(PerformanceMonitor.estimateMemorySavedMb(2, 0)).assertEqual(84);
      expect(PerformanceMonitor.estimateMemorySavedMb(0, 10)).assertEqual(1.8);
      expect(PerformanceMonitor.estimateMemorySavedMb(3, 50)).assertEqual(135);
      expect(PerformanceMonitor.estimateMemorySavedMb(-2, -10)).assertEqual(0);
    });

    it('buildsPerformanceSnapshotFromTabsAndSettings', 0, () => {
      PerformanceMonitor.recordPageStart('tab_active', 1000);
      PerformanceMonitor.recordPageEnd('tab_active', 1350);

      const activeTab = new BrowserTab('tab_active', 'https://github.com', false, false);
      const sleepingTab = new BrowserTab('tab_sleep', 'https://developer.mozilla.org', false, false);
      sleepingTab.isSleeping = true;
      const incognitoTab = new BrowserTab('tab_incog', 'https://duckduckgo.com', true, false);
      const newTab = new BrowserTab('tab_ntp', '', false, false);

      const tabs: BrowserTab[] = [activeTab, sleepingTab, incognitoTab, newTab];
      const snapshot = PerformanceMonitor.buildSnapshot(tabs, RenderModeSetting.BALANCED_SINGLE, 20);

      expect(snapshot.totalTabs).assertEqual(4);
      expect(snapshot.liveWebTabs).assertEqual(2);
      expect(snapshot.sleepingTabs).assertEqual(1);
      expect(snapshot.incognitoTabs).assertEqual(1);
      expect(snapshot.avgLoadMs).assertEqual(350);
      expect(snapshot.lastLoadMs).assertEqual(350);
      expect(snapshot.totalBlockedRequests).assertEqual(20);
      expect(snapshot.estimatedMemorySavedMb).assertEqual(45.6);
      expect(snapshot.renderModeLabel).assertEqual('单进程省内存');
      expect(snapshot.bfCacheEnabled).assertTrue();

      const multiSnapshot = PerformanceMonitor.buildSnapshot(tabs, RenderModeSetting.ISOLATED_MULTI, 0);
      expect(multiSnapshot.renderModeLabel).assertEqual('多进程隔离');
      expect(multiSnapshot.estimatedMemorySavedMb).assertEqual(42);
    });
  });

  describe('LayoutMetricsTest', () => {
    it('classifiesDevEcoOfficialDeviceProfilesAccurately', 0, () => {
      // Huawei_WideFold 3.5" cover screen (980x980 @ 480dpi -> 327x327 vp) & phone vertical split window
      expect(classifyFormFactor(327, 327, false)).assertEqual('cover_square');
      expect(classifyFormFactor(376, 380, false)).assertEqual('cover_square');
      expect(resolveLayoutMetrics(327, 327, 'cover_square').tabGridColumns).assertEqual(1);

      // Tall candybar phones (376x809, large-DPI 412x915) & Foldable narrow outer screen (346x801)
      expect(classifyFormFactor(376, 809, false)).assertEqual('compact_phone');
      expect(classifyFormFactor(412, 915, false)).assertEqual('compact_phone');
      expect(classifyFormFactor(346, 801, false)).assertEqual('compact_phone');

      // Wide phones (16:9.5 440x744, 16:10 440x707, DPI-scaled 380x642) & small fold half-folded guard
      expect(classifyFormFactor(440, 744, false)).assertEqual('wide_phone');
      expect(classifyFormFactor(440, 707, false)).assertEqual('wide_phone');
      expect(classifyFormFactor(380, 642, false)).assertEqual('wide_phone');
      expect(classifyFormFactor(440, 707, true)).assertEqual('wide_phone');
      expect(resolveLayoutMetrics(440, 744, 'wide_phone').ntpColumns).assertEqual(4);

      // Phone / wide-phone landscape (809x376, 744x440, 707x440)
      expect(classifyFormFactor(809, 376, false)).assertEqual('phone_landscape');
      expect(classifyFormFactor(744, 440, false)).assertEqual('phone_landscape');
      expect(classifyFormFactor(707, 440, false)).assertEqual('phone_landscape');
      expect(resolveLayoutMetrics(809, 376, 'phone_landscape').ntpColumns).assertEqual(6);

      // Large foldable expanded (712x799) & half-folded (wVp >= 600)
      expect(classifyFormFactor(712, 799, false)).assertEqual('fold_expanded');
      expect(classifyFormFactor(712, 799, true)).assertEqual('fold_half');
      expect(classifyFormFactor(712, 776, false)).assertEqual('fold_expanded');
      expect(resolveWidthBreakpoint(712)).assertEqual('md');
      expect(resolveLayoutMetrics(712, 799, 'fold_expanded').tabGridColumns).assertEqual(3);

      // TripleFold full (1107x776) & Tablet (1138x711)
      expect(classifyFormFactor(1107, 776, false)).assertEqual('tablet_wide');
      expect(classifyFormFactor(1138, 711, false)).assertEqual('tablet_wide');
      expect(resolveWidthBreakpoint(1107)).assertEqual('lg');
      expect(resolveLayoutMetrics(1107, 776, 'tablet_wide').tabGridColumns).assertEqual(4);

      const m1 = resolveLayoutMetrics(440, 744, 'wide_phone');
      const m2 = resolveLayoutMetrics(440.2, 743.8, 'wide_phone');
      const m3 = resolveLayoutMetrics(712, 799, 'fold_expanded');
      expect(layoutMetricsEqual(m1, m2)).assertTrue();
      expect(layoutMetricsEqual(m1, m3)).assertFalse();

      // Pure window-geometry top immersion rule
      expect(shouldImmersiveTopForFormFactor('wide_phone', false)).assertTrue();
      expect(shouldImmersiveTopForFormFactor('cover_square', false)).assertTrue();
      expect(shouldImmersiveTopForFormFactor('phone_landscape', false)).assertTrue();
      expect(shouldImmersiveTopForFormFactor('compact_phone', false)).assertFalse();
      expect(shouldImmersiveTopForFormFactor('fold_expanded', false)).assertFalse();
      expect(shouldImmersiveTopForFormFactor('fold_half', false)).assertFalse();
      expect(shouldImmersiveTopForFormFactor('tablet_wide', false)).assertFalse();
      expect(shouldImmersiveTopForFormFactor('wide_phone', true)).assertFalse();
    });

    it('resolvesChromeViewportMetricsAcrossNavAndToolbarModes', 0, () => {
      const compactLayout = resolveLayoutMetrics(376, 809, 'compact_phone');
      const wideLayout = resolveLayoutMetrics(440, 744, 'wide_phone');
      const landLayout = resolveLayoutMetrics(809, 376, 'phone_landscape');

      // 1. Gesture nav + BOTTOM_FIXED visible vs hidden
      const gestureInsets = buildWindowSafeInsets(39, 0, 0, 0, 28, 39, 0, 0, false);
      expect(gestureInsets.navMode).assertEqual('gesture');
      expect(gestureInsets.isPortraitThreeButton).assertFalse();
      const bfVisible = resolveChromeViewportMetrics(compactLayout, gestureInsets, ToolbarPosition.BOTTOM_FIXED, true, true, false, false, false);
      expect(bfVisible.toolbarExpandBottom).assertTrue();
      expect(bfVisible.fixedToolbarHeight).assertEqual(48);
      expect(bfVisible.webPadBottom).assertEqual(48);
      expect(bfVisible.shouldExpandWebBottom).assertFalse();
      expect(bfVisible.shouldExpandWebTop).assertFalse();
      expect(bfVisible.sheetExpandBottom).assertTrue();
      expect(bfVisible.sheetContentBottomPad).assertEqual(20);

      const bfHidden = resolveChromeViewportMetrics(compactLayout, gestureInsets, ToolbarPosition.BOTTOM_FIXED, true, false, false, false, false);
      expect(bfHidden.webPadBottom).assertEqual(0);
      expect(bfHidden.shouldExpandWebBottom).assertTrue();

      // 2. Portrait 3-button nav + BOTTOM_FIXED
      const threeBtnInsets = buildWindowSafeInsets(39, 44, 0, 0, 0, 39, 0, 0, false);
      expect(threeBtnInsets.navMode).assertEqual('three_button');
      expect(threeBtnInsets.isPortraitThreeButton).assertTrue();
      const bfThree = resolveChromeViewportMetrics(compactLayout, threeBtnInsets, ToolbarPosition.BOTTOM_FIXED, true, true, false, false, false);
      expect(bfThree.toolbarExpandBottom).assertFalse();
      expect(bfThree.shouldExpandWebBottom).assertFalse();
      expect(bfThree.sheetExpandBottom).assertFalse();
      expect(bfThree.sheetContentBottomPad).assertEqual(20);
      expect(bfThree.tabDockBottomPad).assertEqual(12);

      // 3. Landscape with left camera cutout + right 3-button nav (system right natively avoided, only cutout overhang compensated)
      const landInsets = buildWindowSafeInsets(0, 0, 0, 44, 0, 0, 40, 0, false);
      expect(landInsets.navMode).assertEqual('three_button');
      expect(landInsets.isPortraitThreeButton).assertFalse();
      expect(landInsets.safeTop).assertEqual(0);
      expect(landInsets.safeLeft).assertEqual(40);
      expect(landInsets.safeRight).assertEqual(0);
      const landMetrics = resolveChromeViewportMetrics(landLayout, landInsets, ToolbarPosition.BOTTOM, true, true, false, false, false);
      expect(landMetrics.toolbarLeftPad).assertEqual(40);
      expect(landMetrics.toolbarRightPad).assertEqual(10);
      expect(landMetrics.shouldExpandWebTop).assertTrue();

      // 4. TOP toolbar mode: visible clears top toolbar; hidden enters full top immersion ONLY on wide/square/landscape
      const topMetrics = resolveChromeViewportMetrics(wideLayout, gestureInsets, ToolbarPosition.TOP, true, true, false, false, false);
      expect(topMetrics.shouldExpandWebTop).assertFalse();
      expect(topMetrics.webPadTop).assertEqual(52);
      expect(topMetrics.menuTopMargin).assertEqual(60);
      const topNtpMetrics = resolveChromeViewportMetrics(wideLayout, gestureInsets, ToolbarPosition.TOP, true, true, true, false, false);
      expect(topNtpMetrics.webPadTop).assertEqual(52);
      const topWideHidden = resolveChromeViewportMetrics(wideLayout, gestureInsets, ToolbarPosition.TOP, true, false, false, false, false);
      expect(topWideHidden.shouldExpandWebTop).assertTrue();
      expect(topWideHidden.shouldExpandWebBottom).assertTrue();
      expect(topWideHidden.webPadTop).assertEqual(0);
      expect(topWideHidden.showImmersiveTopScrim).assertTrue();
      const topCompactHidden = resolveChromeViewportMetrics(compactLayout, gestureInsets, ToolbarPosition.TOP, true, false, false, false, false);
      expect(topCompactHidden.shouldExpandWebTop).assertFalse();
      expect(topCompactHidden.webPadTop).assertEqual(0);

      // 5. Wide phone bottom mode: top-immersive + scroll readability scrim active
      const wideBottom = resolveChromeViewportMetrics(wideLayout, gestureInsets, ToolbarPosition.BOTTOM, true, true, false, false, false);
      expect(wideBottom.shouldExpandWebTop).assertTrue();
      expect(wideBottom.showImmersiveTopScrim).assertTrue();
    });
  });

  describe('AdBlockerFastPathTest', () => {
    beforeEach(() => {
      AdBlocker.setEnabled(true);
      AdBlocker.loadWhitelist([]);
    });

    it('shortCircuitsNonHttpAndMatchesDomainsAndPathRules', 0, () => {
      expect(AdBlocker.shouldBlockRequest('data:image/png;base64,AAAA', 'https://example.com', false)).assertFalse();
      expect(AdBlocker.shouldBlockRequest('blob:https://example.com/123', 'https://example.com', false)).assertFalse();
      expect(AdBlocker.shouldBlockRequest('https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js', 'https://example.com', false)).assertTrue();
      expect(AdBlocker.shouldBlockRequest('https://cdn.example.com/assets/adbanner/top.js', 'https://example.com', false)).assertTrue();
      expect(AdBlocker.shouldBlockRequest('https://cdn.example.com/cpro/ui/cm.js', 'https://example.com', false)).assertTrue();
      expect(AdBlocker.shouldBlockRequest('https://cdn.example.com/app/main.js', 'https://example.com', false)).assertFalse();

      AdBlocker.toggleWhitelist('https://www.example.com/article');
      expect(AdBlocker.isWhitelisted('https://example.com/other')).assertTrue();
      expect(AdBlocker.shouldBlockRequest('https://doubleclick.net/pixel.gif', 'https://example.com/other', false)).assertFalse();
      AdBlocker.toggleWhitelist('https://example.com/article');
      expect(AdBlocker.shouldBlockRequest('https://doubleclick.net/pixel.gif', 'https://example.com/other', false)).assertTrue();
    });
  });

  describe('GestureControllerTest', () => {
    it('opensTabSwitcherOnTopSwipeDownAndBottomSwipeUp', 0, () => {
      const topCtrl = new GestureController(ToolbarPosition.TOP);
      topCtrl.onPanStart(ToolbarPosition.TOP);
      topCtrl.onPanUpdate(2, 18, ToolbarPosition.TOP);
      expect(topCtrl.getAxisLock()).assertEqual('vertical');
      expect(topCtrl.onPanEnd(3, 44, ToolbarPosition.TOP).action).assertEqual('open_tab_switcher');

      // Brisk downward flick in TOP mode should also open tab switcher
      topCtrl.onPanStart(ToolbarPosition.TOP);
      topCtrl.onPanUpdate(0, 24, ToolbarPosition.TOP);
      expect(topCtrl.onPanEnd(0, 24, ToolbarPosition.TOP, 520).action).assertEqual('open_tab_switcher');

      // Pulling up in TOP mode should NOT open tab switcher
      topCtrl.onPanStart(ToolbarPosition.TOP);
      topCtrl.onPanUpdate(0, -50, ToolbarPosition.TOP);
      expect(topCtrl.onPanEnd(0, -50, ToolbarPosition.TOP).action).assertEqual('none');

      // Pulling up in BOTTOM mode opens tab switcher
      const bottomCtrl = new GestureController(ToolbarPosition.BOTTOM);
      bottomCtrl.onPanStart(ToolbarPosition.BOTTOM);
      bottomCtrl.onPanUpdate(-2, -20, ToolbarPosition.BOTTOM);
      expect(bottomCtrl.getAxisLock()).assertEqual('vertical');
      expect(bottomCtrl.onPanEnd(-2, -44, ToolbarPosition.BOTTOM).action).assertEqual('open_tab_switcher');

      // Brisk upward flick in BOTTOM mode opens tab switcher
      bottomCtrl.onPanStart(ToolbarPosition.BOTTOM);
      bottomCtrl.onPanUpdate(0, -24, ToolbarPosition.BOTTOM);
      expect(bottomCtrl.onPanEnd(0, -24, ToolbarPosition.BOTTOM, -520).action).assertEqual('open_tab_switcher');

      // Pulling down in BOTTOM mode should NOT open tab switcher
      bottomCtrl.onPanStart(ToolbarPosition.BOTTOM);
      bottomCtrl.onPanUpdate(0, 50, ToolbarPosition.BOTTOM);
      expect(bottomCtrl.onPanEnd(0, 50, ToolbarPosition.BOTTOM).action).assertEqual('none');

      // Horizontal swipe switches adjacent tabs
      bottomCtrl.onPanStart(ToolbarPosition.BOTTOM);
      bottomCtrl.onPanUpdate(62, 4, ToolbarPosition.BOTTOM);
      expect(bottomCtrl.onPanEnd(62, 4, ToolbarPosition.BOTTOM).action).assertEqual('switch_prev_tab');

      // Pulling up in BOTTOM_FIXED mode opens tab switcher, horizontal swipe switches tabs
      const bottomFixedCtrl = new GestureController(ToolbarPosition.BOTTOM_FIXED);
      bottomFixedCtrl.onPanStart(ToolbarPosition.BOTTOM_FIXED);
      bottomFixedCtrl.onPanUpdate(0, -20, ToolbarPosition.BOTTOM_FIXED);
      expect(bottomFixedCtrl.getAxisLock()).assertEqual('vertical');
      expect(bottomFixedCtrl.onPanEnd(0, -44, ToolbarPosition.BOTTOM_FIXED).action).assertEqual('open_tab_switcher');
      bottomFixedCtrl.onPanStart(ToolbarPosition.BOTTOM_FIXED);
      bottomFixedCtrl.onPanUpdate(-62, 2, ToolbarPosition.BOTTOM_FIXED);
      expect(bottomFixedCtrl.onPanEnd(-62, 2, ToolbarPosition.BOTTOM_FIXED).action).assertEqual('switch_next_tab');
    });
  });

  describe('FaviconServiceTest', () => {
    it('buildsDeterministicHostKeysAndRemoteFallbacks', 0, () => {
      const k1 = FaviconService.hostKey('https://www.github.com/trending');
      const k2 = FaviconService.hostKey('https://github.com/harmony');
      expect(k1.length > 0).assertTrue();
      expect(k1).assertEqual(k2);
      expect(FaviconService.hostKey('')).assertEqual('');

      const mobileCands = FaviconService.getRemoteCandidateUrls('https://m.bilibili.com/video/1');
      expect(mobileCands.length).assertEqual(2);
      expect(mobileCands[0]).assertEqual('https://m.bilibili.com/favicon.ico');
      expect(mobileCands[1]).assertEqual('https://www.bilibili.com/favicon.ico');

      expect(FaviconService.getRemoteCandidateUrls('https://example.com?foo=bar')[0]).assertEqual('https://example.com/favicon.ico');
      expect(FaviconService.getRemoteCandidateUrls('https://example.com#top')[0]).assertEqual('https://example.com/favicon.ico');
      expect(FaviconService.getRemoteCandidateUrls('about:blank').length).assertEqual(0);
      expect(FaviconService.getRemoteCandidateUrls('file:///data/a.mht').length).assertEqual(0);
    });
  });

  describe('ShareServiceMimeTest', () => {
    it('resolvesExactMimeFromExtensionWhenServerSendsOctetStream', 0, () => {
      expect(ShareService.resolveMimeType('report.pdf', 'application/octet-stream')).assertEqual('application/pdf');
      expect(ShareService.resolveMimeType('photo.JPG', '')).assertEqual('image/jpeg');
      expect(ShareService.resolveMimeType('archive.zip', 'binary/octet-stream')).assertEqual('application/zip');
      expect(ShareService.resolveMimeType('molly.hap', 'application/octet-stream')).assertEqual('application/octet-stream');
      expect(ShareService.resolveMimeType('note.txt', 'text/plain; charset=utf-8')).assertEqual('text/plain');
    });
  });

  describe('BookmarkPortabilityTest', () => {
    it('exportsAndReimportsNestedNetscapeHtmlAndListsFolderTree', 0, () => {
      const sample: BookmarkItem[] = [
        { id: '1', title: 'MDN & Web <Docs>', url: 'https://developer.mozilla.org/zh-CN/', createdAt: 1700000000000, folder: '大杂烩/JSON' },
        { id: '2', title: 'Regex101', url: 'https://regex101.com/', createdAt: 1700000030000, folder: '大杂烩/正则表达式' },
        { id: '3', title: 'Bridge', url: 'https://bridge.example.com/', createdAt: 1700000040000, folder: '领水/跨链桥' },
        { id: '4', title: 'Faucet', url: 'https://faucet.example.com/', createdAt: 1700000050000, folder: '领水' },
        { id: '5', title: '百度搜索', url: 'https://www.baidu.com/', createdAt: 1700000060000 }
      ];
      const html = BookmarkPortabilityService.serializeToNetscapeHtml(sample, 1700000100000);
      expect(html).assertContain('<!DOCTYPE NETSCAPE-Bookmark-file-1>');
      expect(html).assertContain('PERSONAL_TOOLBAR_FOLDER="true"');
      expect(html).assertContain('MDN &amp; Web &lt;Docs&gt;');
      expect(html).assertContain('>大杂烩</H3>');
      expect(html).assertContain('>JSON</H3>');
      expect(html).assertContain('>跨链桥</H3>');

      const parsed = BookmarkPortabilityService.parseBookmarks(html, 1700000200000);
      expect(parsed.length).assertEqual(5);
      const mdn = parsed.find((x) => x.url === 'https://developer.mozilla.org/zh-CN/');
      expect(mdn !== undefined).assertTrue();
      expect(mdn?.title).assertEqual('MDN & Web <Docs>');
      expect(mdn?.folder).assertEqual('大杂烩/JSON');
      expect(mdn?.createdAt).assertEqual(1700000000000);

      const bridge = parsed.find((x) => x.url === 'https://bridge.example.com/');
      expect(bridge?.folder).assertEqual('领水/跨链桥');

      // Verify folder tree listing at root, level-1, and level-2
      const rootView = BookmarkPortabilityService.listFolderContents(sample, '');
      expect(rootView.folders.length).assertEqual(2);
      expect(rootView.folders[0].name).assertEqual('大杂烩');
      expect(rootView.folders[0].subfolderCount).assertEqual(2);
      expect(rootView.folders[0].bookmarkCount).assertEqual(2);
      expect(rootView.folders[1].name).assertEqual('领水');
      expect(rootView.folders[1].subfolderCount).assertEqual(1);
      expect(rootView.folders[1].bookmarkCount).assertEqual(2);
      expect(rootView.bookmarks.length).assertEqual(1);

      const lvl1 = BookmarkPortabilityService.listFolderContents(sample, '大杂烩');
      expect(lvl1.folders.length).assertEqual(2);
      expect(lvl1.folders[0].path).assertEqual('大杂烩/JSON');
      expect(lvl1.bookmarks.length).assertEqual(0);

      const lvl2 = BookmarkPortabilityService.listFolderContents(sample, '大杂烩/JSON');
      expect(lvl2.folders.length).assertEqual(0);
      expect(lvl2.bookmarks.length).assertEqual(1);
      expect(BookmarkPortabilityService.parentFolderPath('大杂烩/JSON')).assertEqual('大杂烩');
      expect(BookmarkPortabilityService.parentFolderPath('大杂烩')).assertEqual('');
    });

    it('parsesChromeHtmlWithIconsAndBackfillsFoldersOnReimport', 0, () => {
      const bigIcon = 'data:image/png;base64,' + 'A'.repeat(2048);
      const chromeHtml = `\uFEFF<!DOCTYPE NETSCAPE-Bookmark-file-1>
<DL><p>
  <DT><H3 ADD_DATE="1700000000" PERSONAL_TOOLBAR_FOLDER="true">Bookmarks Bar</H3>
  <DL><p>
    <DT><A HREF="https://github.com/" ADD_DATE="1700000001" ICON="${bigIcon}">GitHub</A>
    <DT><A HREF="javascript:alert(1)">BadScript</A>
    <DT><A HREF="chrome-native://newtab/">打开新的标签页</A>
    <DT><H3>大杂烩</H3>
    <DL><p>
      <DT><H3>JSON</H3>
      <DL><p>
        <DT><A HREF="https://json.cn/" ADD_DATE="1700000002">JSON &#x2764;</A>
      </DL><p>
    </DL><p>
    <DT><H3>阅读</H3>
    <DL><p>
      <DT><A HREF="https://www.zhihu.com" ADD_DATE="1700000003">知乎</A>
      <DT><A HREF="https://github.com">Duplicate GitHub</A>
    </DL><p>
  </DL><p>
</DL><p>`;
      const parsed = BookmarkPortabilityService.parseBookmarks(chromeHtml, 1700000500000);
      expect(parsed.length).assertEqual(4); // GitHub + JSON + 知乎 + Duplicate GitHub; unsafe schemes dropped
      expect(parsed[0].title).assertEqual('GitHub');
      expect(parsed[0].folder).assertEqual('');
      expect(parsed[1].folder).assertEqual('大杂烩/JSON');
      expect(parsed[2].folder).assertEqual('阅读');

      // Simulate re-importing after an earlier flat/1-level import
      const existing: BookmarkItem[] = [
        { id: 'e1', title: 'Old GitHub', url: 'https://github.com', createdAt: 1690000000000 },
        { id: 'e2', title: 'Old JSON', url: 'https://json.cn', createdAt: 1690000001000, folder: 'JSON' }
      ];
      const merged = BookmarkPortabilityService.mergeImportedBookmarks(existing, parsed, 1700000600000);
      expect(merged.addedCount).assertEqual(1); // 知乎
      expect(merged.updatedFolderCount).assertEqual(2); // Old JSON -> 大杂烩/JSON, Old GitHub -> 阅读
      expect(merged.skippedCount).assertEqual(1); // root GitHub duplicate
      expect(merged.merged.length).assertEqual(3);
      const upgradedJson = merged.merged.find((x) => x.id === 'e2');
      expect(upgradedJson?.folder).assertEqual('大杂烩/JSON');
    });

    it('parsesNestedChromiumBookmarksJsonFormat', 0, () => {
      const json = '{"roots":{"bookmark_bar":{"name":"Bookmarks bar","type":"folder","children":[' +
        '{"type":"url","name":"HarmonyOS","url":"https://developer.huawei.com","date_added":"13350000000000000"},' +
        '{"type":"folder","name":"大杂烩","children":[{"type":"folder","name":"工具","children":[{"type":"url","name":"Example","url":"https://example.com"}]}]}' +
        ']}}}';
      const parsed = BookmarkPortabilityService.parseBookmarks(json, 1700000500000);
      expect(parsed.length).assertEqual(2);
      expect(parsed[0].folder).assertEqual('');
      expect(parsed[1].folder).assertEqual('大杂烩/工具');
    });
  });
}
