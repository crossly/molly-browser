import { describe, beforeEach, afterEach, it, expect } from '@ohos/hypium';
import {
  BookmarkItem, BrowserTab, buildSearchUrl, canCloseTab, countLockedTabsInGroup, createDefaultSettings,
  createDefaultWebDavConfig, DEFAULT_SHORTCUTS, DEFAULT_SHORTCUTS_GLOBAL, evaluateRenderExitAction, getDefaultShortcuts,
  getSearchEngineLabel, getSearchEngineOption, isValidCustomSearchTemplate, partitionTabsForGroupClear,
  RENDER_EXIT_LOOP_WINDOW_MS, RenderModeSetting, resolveSearchEngineOption, SearchEngineId, shouldAutoCloseDownloadTab,
  SIDE_DOCK_RATIO_MAX, SIDE_DOCK_RATIO_MIN, tabMountKey, tabNeedsWebRecovery, ThemeMode, ToolbarPosition,
  UserAgentPresetId, WebDavTombstone
} from '../main/ets/model/BrowserTypes';
import { I18n, tr, trLang } from '../main/ets/theme/I18n';
import { resolvePalette } from '../main/ets/theme/BrowserTheme';
import { GestureController } from '../main/ets/engine/GestureController';
import { UrlHelper } from '../main/ets/engine/UrlHelper';
import { ResourceAccelerator } from '../main/ets/engine/ResourceAccelerator';
import { UserAgentManager } from '../main/ets/engine/UserAgentManager';
import { AppVersion } from '../main/ets/model/AppVersion';
import {
  buildWindowSafeInsets, classifyFormFactor, isSideFloatingSupported, layoutMetricsEqual, resolveBrowserViewportMetrics,
  resolveLayoutMetrics, resolveSnackbarLayout, resolveWidthBreakpoint, shouldImmersiveTopForFormFactor
} from '../main/ets/model/LayoutMetrics';
import { AdBlocker } from '../main/ets/engine/AdBlocker';
import { AdBlockRuleEngine } from '../main/ets/engine/AdBlockRuleEngine';
import { extractNetFeatures, inferResourceTypeFromRequest, MollyAiNetShield, MollyNetModel, NUM_NET_FEATURES } from '../main/ets/engine/MollyAiNetShield';
import { FaviconService } from '../main/ets/services/FaviconService';
import { ShareService } from '../main/ets/services/ShareService';
import { BookmarkPortabilityService } from '../main/ets/services/BookmarkPortabilityService';
import { WEBDAV_SCHEMA_V1, WebDavBookmarkPayload, WebDavSyncService } from '../main/ets/services/WebDavSyncService';
import { MediaSniffer } from '../main/ets/engine/MediaSniffer';
import { SitePermissionManager } from '../main/ets/engine/SitePermissionManager';
import { DownloadManager } from '../main/ets/services/DownloadManager';
import { OfflineArchiveService } from '../main/ets/services/OfflineArchiveService';
import { MOLLY_PTR_BRIDGE_NAME, PullRefreshGuard } from '../main/ets/engine/PullRefreshGuard';
import { MOLLY_THEME_COLOR_BRIDGE, StatusBarColorEngine } from '../main/ets/engine/StatusBarColorEngine';

interface SynthTensorEntry {
  name: string;
  shape: number[];
  dtype: string;
  bytes: Uint8Array;
}

interface SynthTensorMeta {
  name: string;
  shape: number[];
  dtype: string;
  offset: number;
  length: number;
}

interface SynthMollyBinMeta {
  model_type: string;
  version: string;
  num_features: number;
  num_mean: number[];
  num_std: number[];
  temperature: number;
  threshold_balanced: number;
  threshold_safe: number;
  tensors: SynthTensorMeta[];
}

interface AiHitBridgeTestObj {
  type: string;
  host: string;
  uid: string;
  probability: number;
  suggestedSelector: string;
  previewText: string;
}

interface AiStatsBridgeTestObj {
  type: string;
  host: string;
  hiddenCount: number;
  scannedCount: number;
  lastPassMs: number;
}

export default function mollyCoreTest(): void {
  describe('UrlHelperTest', () => {
    beforeEach(() => {
      I18n.setLocaleForTest('zh');
    });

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
      expect(UrlHelper.resolveInput('javascript://comment%0Aalert(1)', SearchEngineId.BING))
        .assertContain('bing.com/search?q=');
      expect(UrlHelper.resolveInput('   ', SearchEngineId.BING))
        .assertEqual('');
    });

    it('resolvesSearchQueriesAcrossEngines', 0, () => {
      const bingUrl = UrlHelper.resolveInput('harmonyos arkweb', SearchEngineId.BING);
      expect(bingUrl).assertContain('bing.com/search?q=');
      expect(bingUrl).assertContain('harmonyos%20arkweb');

      const baiduUrl = UrlHelper.resolveInput('鸿蒙浏览器', SearchEngineId.BAIDU);
      expect(baiduUrl).assertContain('https://www.baidu.com/s?wd=');

      const sogouUrl = UrlHelper.resolveInput('molly browser', SearchEngineId.SOGOU);
      expect(sogouUrl).assertContain('https://m.sogou.com/web/searchList.jsp?keyword=');

      const quarkUrl = UrlHelper.resolveInput('arkweb', SearchEngineId.QUARK);
      expect(quarkUrl).assertContain('https://quark.sm.cn/s?q=');

      const googleUrl = UrlHelper.resolveInput('harmonyos next', SearchEngineId.GOOGLE);
      expect(googleUrl).assertContain('https://www.google.com/search?q=');

      const googleHkUrl = UrlHelper.resolveInput('harmonyos next', SearchEngineId.GOOGLE_HK);
      expect(googleHkUrl).assertContain('https://www.google.com.hk/search?q=');

      const ddgUrl = UrlHelper.resolveInput('molly browser', SearchEngineId.DUCKDUCKGO);
      expect(ddgUrl).assertContain('https://duckduckgo.com/?q=');

      const yahooUrl = UrlHelper.resolveInput('arkui', SearchEngineId.YAHOO);
      expect(yahooUrl).assertContain('https://search.yahoo.com/search?p=');
    });

    it('supportsCustomSearchEngineTemplate', 0, () => {
      expect(getSearchEngineOption(SearchEngineId.GOOGLE_HK).origin).assertEqual('https://www.google.com.hk');
      expect(isValidCustomSearchTemplate('https://www.google.com.hk/search?q=%s')).assertTrue();
      expect(isValidCustomSearchTemplate('http://search.example.com/?q=%s&lang=zh')).assertTrue();
      expect(isValidCustomSearchTemplate('https://www.google.com/search?q=')).assertFalse();
      expect(isValidCustomSearchTemplate('javascript:alert(%s)')).assertFalse();
      expect(isValidCustomSearchTemplate('')).assertFalse();

      const option = resolveSearchEngineOption(SearchEngineId.CUSTOM, 'Google 香港', 'https://www.google.com.hk/search?q=%s');
      expect(option.name).assertEqual('Google 香港');
      expect(option.origin).assertEqual('https://www.google.com.hk');
      expect(buildSearchUrl(option, 'harmony os')).assertEqual('https://www.google.com.hk/search?q=harmony%20os');

      const withSuffix = resolveSearchEngineOption(SearchEngineId.CUSTOM, '', 'https://search.example.com/find?q=%s&hl=zh-CN');
      expect(withSuffix.name).assertEqual('自定义');
      expect(buildSearchUrl(withSuffix, 'a b')).assertEqual('https://search.example.com/find?q=a%20b&hl=zh-CN');

      expect(UrlHelper.resolveInput('harmony os', SearchEngineId.CUSTOM, 'Google 香港', 'https://www.google.com.hk/search?q=%s'))
        .assertEqual('https://www.google.com.hk/search?q=harmony%20os');
      expect(UrlHelper.resolveInput('https://example.com', SearchEngineId.CUSTOM, '', 'https://www.google.com.hk/search?q=%s'))
        .assertEqual('https://example.com');

      expect(resolveSearchEngineOption(SearchEngineId.CUSTOM, 'X', 'not-a-template').id).assertEqual(SearchEngineId.BAIDU);
    });

    it('detectsExternalAppSchemes', 0, () => {
      expect(ResourceAccelerator.isExternalAppScheme('tg://resolve?domain=mollybroswer')).assertTrue();
      expect(ResourceAccelerator.isExternalAppScheme('weixin://dl/chat')).assertTrue();
      expect(ResourceAccelerator.isExternalAppScheme('mailto:hi@example.com')).assertTrue();
      expect(ResourceAccelerator.isExternalAppScheme('tel:10086')).assertTrue();
      expect(ResourceAccelerator.isExternalAppScheme('https://t.me/mollybroswer')).assertFalse();
      expect(ResourceAccelerator.isExternalAppScheme('about:blank')).assertFalse();
      expect(ResourceAccelerator.isExternalAppScheme('javascript:void(0)')).assertFalse();
      expect(ResourceAccelerator.isExternalAppScheme('file:/data/storage/el2/secret')).assertFalse();
      expect(ResourceAccelerator.isExternalAppScheme('file:///etc/hosts')).assertFalse();
      expect(ResourceAccelerator.isExternalAppScheme('content://media/external/file/1')).assertFalse();
      expect(ResourceAccelerator.isExternalAppScheme('datashare:///com.example.data')).assertFalse();
      expect(ResourceAccelerator.isExternalAppScheme('view-source:https://example.com')).assertFalse();
      expect(ResourceAccelerator.isBlockedExternalLaunchScheme('file:/data/storage/el2/secret')).assertTrue();
      expect(ResourceAccelerator.isBlockedExternalLaunchScheme('javascript://comment%0Aalert(1)')).assertTrue();
      expect(ResourceAccelerator.isBlockedExternalLaunchScheme('tg://resolve?domain=mollybroswer')).assertFalse();
      expect(ResourceAccelerator.isExternalAppScheme('not a url')).assertFalse();
      expect(ResourceAccelerator.isExternalAppScheme('')).assertFalse();

      expect(ResourceAccelerator.isSpeculativePrerenderRequest([
        { headerKey: 'Sec-Purpose', headerValue: 'prefetch;prerender' }
      ])).assertTrue();
      expect(ResourceAccelerator.isSpeculativePrerenderRequest([
        { headerKey: '  Sec-Purpose ', headerValue: ' PREFETCH ' }
      ])).assertTrue();
      expect(ResourceAccelerator.isSpeculativePrerenderRequest([
        { headerKey: 'purpose', headerValue: 'prefetch' }
      ])).assertTrue();
      expect(ResourceAccelerator.isSpeculativePrerenderRequest([
        { headerKey: 'Purpose', headerValue: 'navigate' }
      ])).assertFalse();
      expect(ResourceAccelerator.isSpeculativePrerenderRequest([
        { headerKey: 'Accept', headerValue: 'text/html' }
      ])).assertFalse();
      expect(ResourceAccelerator.isSpeculativePrerenderRequest([])).assertFalse();
      expect(ResourceAccelerator.isSpeculativePrerenderRequest(undefined)).assertFalse();
    });

    it('detectsOfficialHarmonyAppLinks', 0, () => {
      expect(ResourceAccelerator.isOfficialHarmonyAppLink('https://appgallery.huawei.com/apptest/4jtPjOjmZMi')).assertTrue();
      expect(ResourceAccelerator.isOfficialHarmonyAppLink('https://appgallery.huawei.com/apptest/invite?personalInviteCode=ABC')).assertTrue();
      expect(ResourceAccelerator.isOfficialHarmonyAppLink('https://appgallery.huawei.com/app/C100000001')).assertTrue();
      expect(ResourceAccelerator.isOfficialHarmonyAppLink('https://appgallery.cloud.huawei.com/ag/n/app/C12345')).assertTrue();
      expect(ResourceAccelerator.isOfficialHarmonyAppLink('https://APPGALLERY.HUAWEI.COM:443/apptest/4jtPjOjmZMi')).assertTrue();
      expect(ResourceAccelerator.isOfficialHarmonyAppLink('http://appgallery.huawei.com/apptest/4jtPjOjmZMi')).assertFalse();
      expect(ResourceAccelerator.isOfficialHarmonyAppLink('https://appgallery.huawei.com/apptest/')).assertFalse();
      expect(ResourceAccelerator.isOfficialHarmonyAppLink('https://appgallery.huawei.com/privacy')).assertFalse();
      expect(ResourceAccelerator.isOfficialHarmonyAppLink('https://appgallery.huawei.com.evil.com/apptest/4jtPjOjmZMi')).assertFalse();
      expect(ResourceAccelerator.isOfficialHarmonyAppLink('https://appgallery.huawei.com@evil.com/apptest/4jtPjOjmZMi')).assertFalse();
      expect(ResourceAccelerator.isOfficialHarmonyAppLink('https://example.com/apptest/4jtPjOjmZMi')).assertFalse();
      const hmUa = UserAgentManager.resolveUserAgent(UserAgentPresetId.HARMONY_NATIVE, '', false);
      expect(hmUa.indexOf('OpenHarmony') >= 0 && hmUa.indexOf('ArkWeb') >= 0 && hmUa.indexOf('Android') < 0).assertTrue();
    });

    it('detectsUrlLikeStringsAndFormatsHosts', 0, () => {
      expect(UrlHelper.looksLikeUrl('https://example.com')).assertTrue();
      expect(UrlHelper.looksLikeUrl('example.com/docs')).assertTrue();
      expect(UrlHelper.looksLikeUrl('localhost:5173')).assertTrue();
      expect(UrlHelper.looksLikeUrl('javascript://comment%0Aalert(1)')).assertFalse();
      expect(UrlHelper.looksLikeUrl('hello world')).assertFalse();
      expect(UrlHelper.looksLikeUrl('')).assertFalse();

      expect(UrlHelper.formatDisplayHost('https://www.github.com/trending')).assertEqual('github.com');
      expect(UrlHelper.formatDisplayHost('http://www.example.org/a/b')).assertEqual('example.org');
      expect(UrlHelper.formatDisplayHost('https://m.video.example.com/video/1')).assertEqual('m.video.example.com');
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
    it('providesValidHarmonyNativeAndStandardUserAgents', 0, () => {
      expect(UserAgentManager.BLINK_COMPAT_VERSION.startsWith('134.')).assertTrue();

      const defaultMobileUa = UserAgentManager.getUserAgent(false);
      expect(defaultMobileUa).assertEqual(UserAgentManager.getHarmonyNativeUa());
      expect(defaultMobileUa).assertContain('OpenHarmony');
      expect(defaultMobileUa).assertContain('ArkWeb/');
      expect(defaultMobileUa).assertContain('AppleWebKit/537.36');
      expect(defaultMobileUa).assertContain('Mobile');
      expect(defaultMobileUa).assertContain(AppVersion.UA_TOKEN);
      expect(defaultMobileUa.indexOf('Android') >= 0).assertFalse();

      const standardMobileUa = UserAgentManager.resolveUserAgent(UserAgentPresetId.STANDARD_MOBILE, '', false);
      expect(standardMobileUa).assertEqual(UserAgentManager.STANDARD_MOBILE_UA);
      expect(standardMobileUa).assertContain('Chrome/134.');
      expect(standardMobileUa).assertContain(AppVersion.UA_TOKEN);
      expect(standardMobileUa).assertContain('Mobile');
      expect(standardMobileUa).assertContain('Android');
      expect(standardMobileUa).assertContain('AppleWebKit/537.36');

      const desktopUa = UserAgentManager.getUserAgent(true);
      expect(desktopUa).assertEqual(UserAgentManager.DESKTOP_UA);
      expect(desktopUa).assertContain('Chrome/134.');
      expect(desktopUa).assertContain(AppVersion.UA_TOKEN);
      expect(desktopUa).assertContain('X11; Linux x86_64');
      expect(desktopUa.indexOf('Mobile') >= 0).assertFalse();

      const harmonyUa = UserAgentManager.resolveUserAgent(UserAgentPresetId.HARMONY_NATIVE, '', false);
      expect(harmonyUa).assertContain('OpenHarmony');
      expect(harmonyUa).assertContain('ArkWeb/');
      expect(harmonyUa).assertContain('AppleWebKit/537.36');
      expect(harmonyUa).assertContain(AppVersion.UA_TOKEN);
      expect(harmonyUa.indexOf('Android') >= 0).assertFalse();

      expect(UserAgentManager.PRESETS.some((p) => p.id === UserAgentPresetId.HARMONY_COMPAT)).assertTrue();
      const hybridUa = UserAgentManager.resolveUserAgent(UserAgentPresetId.HARMONY_COMPAT, '', false);
      expect(hybridUa).assertContain('OpenHarmony');
      expect(hybridUa).assertContain('; Android 14)');
      expect(hybridUa.indexOf('OpenHarmony') < hybridUa.indexOf('Android 14')).assertTrue();
      expect(hybridUa.indexOf('Linux') >= 0).assertFalse();
      expect(hybridUa).assertContain('ArkWeb/');
      expect(hybridUa).assertContain('Safari/537.36');
      expect(hybridUa).assertContain(AppVersion.UA_TOKEN);
      expect(UserAgentManager.resolveUserAgent(UserAgentPresetId.HARMONY_COMPAT, '', true)).assertEqual(UserAgentManager.DESKTOP_UA);

      const builtPhone = UserAgentManager.buildHarmonyCompatUa(
        'Mozilla/5.0 (Phone; OpenHarmony 7.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 ArkWeb/7.0.0.117 Mobile'
      );
      expect(builtPhone).assertContain('(Phone; OpenHarmony 7.0; Android 14)');
      expect(builtPhone).assertContain('Chrome/144.0.0.0 Mobile Safari/537.36 ArkWeb/7.0.0.117');
      expect(builtPhone.indexOf('Linux') >= 0).assertFalse();

      const builtTablet = UserAgentManager.buildHarmonyCompatUa(
        'Mozilla/5.0 (Tablet; OpenHarmony 6.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/132.0.0.0 Safari/537.36 ArkWeb/6.0.0.12'
      );
      expect(builtTablet).assertContain('(Tablet; OpenHarmony 6.0; Android 14)');
      expect(builtTablet.indexOf(' Mobile ') >= 0).assertFalse();

      const built2in1 = UserAgentManager.buildHarmonyCompatUa(
        'Mozilla/5.0 (2in1; OpenHarmony 6.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/132.0.0.0 Safari/537.36 ArkWeb/6.0.0.12'
      );
      expect(built2in1).assertContain('(PC; OpenHarmony 6.0; Android 14)');
      expect(built2in1.indexOf(' Mobile ') >= 0).assertFalse();

      const builtFallback = UserAgentManager.buildHarmonyCompatUa('AppleWebKit/537.36', 'tablet');
      expect(builtFallback).assertContain('(Tablet; OpenHarmony 5.0; Android 14)');
      expect(builtFallback.indexOf(' Mobile ') >= 0).assertFalse();

      const sanitized = UserAgentManager.resolveUserAgent(UserAgentPresetId.CUSTOM, 'Mozilla/5.0\r\nEvil\u200b\u00a0中文\x07\0Test', false);
      expect(sanitized).assertEqual('Mozilla/5.0 Evil Test');
      expect(UserAgentManager.resolveUserAgent(UserAgentPresetId.CUSTOM, '\r\n\0\t \u200b中文', false))
        .assertEqual(UserAgentManager.getHarmonyNativeUa());

      // CalVer (YYYY.0M.0D.MICRO) & monotonic 32-bit HarmonyOS versionCode invariants
      const cvMatch = /^(\d{4})\.(0[1-9]|1[0-2])\.(0[1-9]|[12]\d|3[01])\.(\d{1,2})$/.exec(AppVersion.VERSION_NAME);
      expect(cvMatch !== null).assertTrue();
      if (cvMatch !== null) {
        const expectedCode = Number(cvMatch[1]) * 1_000_000 + Number(cvMatch[2]) * 10_000 + Number(cvMatch[3]) * 100 + Number(cvMatch[4]);
        expect(AppVersion.VERSION_CODE).assertEqual(expectedCode);
        expect(AppVersion.BUILD_NUMBER).assertEqual(Number(cvMatch[4]));
        expect(AppVersion.VERSION_CODE <= 2147483647).assertTrue();
      }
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

      // Unified non-overlapping top safe area across all form factors (status bar color fusion instead of top invasion)
      expect(shouldImmersiveTopForFormFactor('wide_phone', false)).assertFalse();
      expect(shouldImmersiveTopForFormFactor('cover_square', false)).assertFalse();
      expect(shouldImmersiveTopForFormFactor('phone_landscape', false)).assertFalse();
      expect(shouldImmersiveTopForFormFactor('compact_phone', false)).assertFalse();
      expect(shouldImmersiveTopForFormFactor('fold_expanded', false)).assertFalse();
      expect(shouldImmersiveTopForFormFactor('fold_half', false)).assertFalse();
      expect(shouldImmersiveTopForFormFactor('tablet_wide', false)).assertFalse();
      expect(shouldImmersiveTopForFormFactor('wide_phone', true)).assertFalse();
    });

    it('resolvesBrowserViewportMetricsAcrossNavAndToolbarModes', 0, () => {
      const compactLayout = resolveLayoutMetrics(376, 809, 'compact_phone');
      const wideLayout = resolveLayoutMetrics(440, 744, 'wide_phone');
      const landLayout = resolveLayoutMetrics(809, 376, 'phone_landscape');

      // 1. Gesture nav + BOTTOM_FIXED visible vs hidden
      const gestureInsets = buildWindowSafeInsets(39, 0, 0, 0, 28, 39, 0, 0, false);
      expect(gestureInsets.navMode).assertEqual('gesture');
      expect(gestureInsets.isPortraitThreeButton).assertFalse();
      const bfVisible = resolveBrowserViewportMetrics(compactLayout, gestureInsets, ToolbarPosition.BOTTOM_FIXED, true, true, false, false, false);
      expect(bfVisible.toolbarExpandBottom).assertTrue();
      expect(bfVisible.fixedToolbarHeight).assertEqual(48);
      expect(bfVisible.webPadBottom).assertEqual(48);
      expect(bfVisible.shouldExpandWebBottom).assertFalse();
      expect(bfVisible.shouldExpandWebTop).assertFalse();
      expect(bfVisible.sheetExpandBottom).assertTrue();
      expect(bfVisible.sheetContentBottomPad).assertEqual(20);

      const bfHidden = resolveBrowserViewportMetrics(compactLayout, gestureInsets, ToolbarPosition.BOTTOM_FIXED, true, false, false, false, false);
      expect(bfHidden.webPadBottom).assertEqual(0);
      expect(bfHidden.shouldExpandWebBottom).assertTrue();

      // 2. Portrait 3-button nav + BOTTOM_FIXED
      const threeBtnInsets = buildWindowSafeInsets(39, 44, 0, 0, 0, 39, 0, 0, false);
      expect(threeBtnInsets.navMode).assertEqual('three_button');
      expect(threeBtnInsets.isPortraitThreeButton).assertTrue();
      const bfThree = resolveBrowserViewportMetrics(compactLayout, threeBtnInsets, ToolbarPosition.BOTTOM_FIXED, true, true, false, false, false);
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
      const landMetrics = resolveBrowserViewportMetrics(landLayout, landInsets, ToolbarPosition.BOTTOM, true, true, false, false, false);
      expect(landMetrics.toolbarLeftPad).assertEqual(40);
      expect(landMetrics.toolbarRightPad).assertEqual(10);
      expect(landMetrics.shouldExpandWebTop).assertFalse();

      // 4. TOP toolbar mode: visible clears top toolbar; hidden keeps top safe area for dynamic status-bar color fusion
      const topMetrics = resolveBrowserViewportMetrics(wideLayout, gestureInsets, ToolbarPosition.TOP, true, true, false, false, false);
      expect(topMetrics.shouldExpandWebTop).assertFalse();
      expect(topMetrics.webPadTop).assertEqual(52);
      expect(topMetrics.menuTopMargin).assertEqual(60);
      const topNtpMetrics = resolveBrowserViewportMetrics(wideLayout, gestureInsets, ToolbarPosition.TOP, true, true, true, false, false);
      expect(topNtpMetrics.webPadTop).assertEqual(52);
      const topWideHidden = resolveBrowserViewportMetrics(wideLayout, gestureInsets, ToolbarPosition.TOP, true, false, false, false, false);
      expect(topWideHidden.shouldExpandWebTop).assertFalse();
      expect(topWideHidden.shouldExpandWebBottom).assertTrue();
      expect(topWideHidden.webPadTop).assertEqual(0);
      expect(topWideHidden.showImmersiveTopScrim).assertFalse();
      const topCompactHidden = resolveBrowserViewportMetrics(compactLayout, gestureInsets, ToolbarPosition.TOP, true, false, false, false, false);
      expect(topCompactHidden.shouldExpandWebTop).assertFalse();
      expect(topCompactHidden.webPadTop).assertEqual(0);

      // 5. Wide phone bottom mode: top keeps safe area (color-fused) while bottom remains full immersive; fullscreen video expands top
      const wideBottom = resolveBrowserViewportMetrics(wideLayout, gestureInsets, ToolbarPosition.BOTTOM, true, true, false, false, false);
      expect(wideBottom.shouldExpandWebTop).assertFalse();
      expect(wideBottom.shouldExpandWebBottom).assertTrue();
      expect(wideBottom.showImmersiveTopScrim).assertFalse();
      expect(wideBottom.webPadBottom).assertEqual(0);
      const fullVideo = resolveBrowserViewportMetrics(wideLayout, gestureInsets, ToolbarPosition.BOTTOM, true, true, false, true, false);
      expect(fullVideo.shouldExpandWebTop).assertTrue();
    });
  });

  describe('AdBlockerFastPathTest', () => {
    beforeEach(() => {
      AdBlocker.resetForTest();
      AdBlocker.setEnabled(true);
      AdBlocker.loadWhitelist([]);
    });

    afterEach(() => {
      AdBlocker.resetForTest();
    });

    it('shortCircuitsNonHttpAndMatchesDomainsAndPathRules', 0, () => {
      AdBlocker.addCustomRule('||googlesyndication.com^');
      AdBlocker.addCustomRule('||doubleclick.net^');
      AdBlocker.addCustomRule('/adbanner');
      AdBlocker.addCustomRule('/cpro/ui/');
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

      // Pulling down in BOTTOM mode collapses the floating toolbar into a compact capsule
      bottomCtrl.onPanStart(ToolbarPosition.BOTTOM);
      bottomCtrl.onPanUpdate(0, 18, ToolbarPosition.BOTTOM);
      expect(bottomCtrl.getAxisLock()).assertEqual('vertical');
      expect(bottomCtrl.getVerticalIntent()).assertEqual('collapse_toolbar');
      expect(bottomCtrl.onPanEnd(0, 36, ToolbarPosition.BOTTOM).action).assertEqual('collapse_toolbar');

      // Brisk downward flick in BOTTOM mode also collapses into a compact capsule
      bottomCtrl.onPanStart(ToolbarPosition.BOTTOM);
      bottomCtrl.onPanUpdate(0, 16, ToolbarPosition.BOTTOM);
      expect(bottomCtrl.onPanEnd(0, 16, ToolbarPosition.BOTTOM, 420).action).assertEqual('collapse_toolbar');

      // Small downward wiggle below threshold should NOT collapse
      bottomCtrl.onPanStart(ToolbarPosition.BOTTOM);
      bottomCtrl.onPanUpdate(0, 10, ToolbarPosition.BOTTOM);
      expect(bottomCtrl.onPanEnd(0, 10, ToolbarPosition.BOTTOM, 50).action).assertEqual('none');

      // Horizontal swipe switches adjacent tabs
      bottomCtrl.onPanStart(ToolbarPosition.BOTTOM);
      bottomCtrl.onPanUpdate(62, 4, ToolbarPosition.BOTTOM);
      expect(bottomCtrl.onPanEnd(62, 4, ToolbarPosition.BOTTOM).action).assertEqual('switch_prev_tab');

      // Pulling up in BOTTOM_FIXED mode opens tab switcher, pulling down does NOT collapse, horizontal swipe switches tabs
      const bottomFixedCtrl = new GestureController(ToolbarPosition.BOTTOM_FIXED);
      bottomFixedCtrl.onPanStart(ToolbarPosition.BOTTOM_FIXED);
      bottomFixedCtrl.onPanUpdate(0, -20, ToolbarPosition.BOTTOM_FIXED);
      expect(bottomFixedCtrl.getAxisLock()).assertEqual('vertical');
      expect(bottomFixedCtrl.onPanEnd(0, -44, ToolbarPosition.BOTTOM_FIXED).action).assertEqual('open_tab_switcher');
      bottomFixedCtrl.onPanStart(ToolbarPosition.BOTTOM_FIXED);
      bottomFixedCtrl.onPanUpdate(0, 50, ToolbarPosition.BOTTOM_FIXED);
      expect(bottomFixedCtrl.getVerticalIntent()).assertEqual('none');
      expect(bottomFixedCtrl.onPanEnd(0, 50, ToolbarPosition.BOTTOM_FIXED).action).assertEqual('none');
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

      const mobileCands = FaviconService.getRemoteCandidateUrls('https://m.media.example.com/video/1');
      expect(mobileCands.length).assertEqual(2);
      expect(mobileCands[0]).assertEqual('https://m.media.example.com/favicon.ico');
      expect(mobileCands[1]).assertEqual('https://www.media.example.com/favicon.ico');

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

  describe('MediaSnifferTest', () => {
    beforeEach(() => {
      MediaSniffer.setEnabled(false);
    });

    afterEach(() => {
      MediaSniffer.setEnabled(false);
    });

    it('staysZeroOverheadAndEmptyWhenDisabled', 0, () => {
      expect(MediaSniffer.isEnabled()).assertFalse();
      expect(MediaSniffer.getDocumentStartScripts().length).assertEqual(0);
      expect(MediaSniffer.captureNativeRequest('t1', 'https://cdn.example.com/movie.mp4', 'https://example.com', 'Demo')).assertFalse();
      expect(MediaSniffer.getCountForTab('t1')).assertEqual(0);
    });

    it('classifiesDirectStreamsDrmAndExemptsManifestsFromNoiseFilter', 0, () => {
      MediaSniffer.setEnabled(true);
      expect(MediaSniffer.getDocumentStartScripts().length).assertEqual(1);

      expect(MediaSniffer.detectKindFromUrl('https://cdn.example.com/live/chunklist.m3u8?token=1')).assertEqual('hls');
      expect(MediaSniffer.detectKindFromUrl('https://cdn.example.com/vod/manifest.mpd')).assertEqual('dash');
      expect(MediaSniffer.detectKindFromUrl('https://cdn.example.com/v/clip.mp4?bytestart=0&byteend=999')).assertEqual('video');
      expect(MediaSniffer.detectKindFromUrl('https://cdn.example.com/a/song.m4a')).assertEqual('audio');
      expect(MediaSniffer.detectKindFromMime('application/vnd.apple.mpegurl')).assertEqual('hls');
      expect(MediaSniffer.detectKindFromMime('video/mp2t')).assertEqual('');

      // HLS/DASH manifests must never be dropped even if URL contains noise-like tokens
      expect(MediaSniffer.isIgnoredUrl('https://cdn.example.com/hls/bytestart=0/index.m3u8', 'hls')).assertFalse();
      expect(MediaSniffer.isIgnoredUrl('https://cdn.example.com/seg-001.ts', 'video')).assertTrue();
      expect(MediaSniffer.isIgnoredUrl('https://cdn.example.com/app.js', 'video')).assertTrue();

      // Deduplication strips bytestart/byteend and merges metadata without downgrading kind
      expect(MediaSniffer.captureNativeRequest('t1', 'https://cdn.example.com/v/demo.mp4?bytestart=0&byteend=1024', 'https://example.com', '示例视频')).assertTrue();
      expect(MediaSniffer.ingestBridgePayload('t1', JSON.stringify({
        url: 'https://cdn.example.com/v/demo.mp4',
        kind: 'probe',
        width: 1920,
        height: 1080,
        duration: 125,
        via: 'player',
        pageUrl: 'https://example.com',
        title: '示例视频'
      }), 'https://example.com', '示例视频')).assertTrue();
      expect(MediaSniffer.ingestBridgePayload('t1', JSON.stringify({
        url: 'https://cdn.example.com/hls/master.m3u8',
        kind: 'hls',
        via: 'fetch',
        pageUrl: 'https://example.com',
        title: '示例视频'
      }), 'https://example.com', '示例视频')).assertTrue();
      expect(MediaSniffer.ingestBridgePayload('t1', JSON.stringify({
        url: 'https://cdn.example.com/drm/widevine.m3u8',
        kind: 'hls',
        drm: true,
        via: 'fetch'
      }), 'https://example.com', '示例视频')).assertTrue();

      const items = MediaSniffer.getItemsForTab('t1');
      expect(items.length).assertEqual(3);
      // Non-DRM items come before DRM item; direct MP4 is downloadable while HLS is stream-only
      expect(items[items.length - 1].isDrmProtected).assertTrue();
      const mp4 = items.find((i) => i.kind === 'video');
      const hls = items.find((i) => i.kind === 'hls' && !i.isDrmProtected);
      expect(mp4 !== undefined && MediaSniffer.isDirectDownloadable(mp4)).assertTrue();
      expect(mp4?.url).assertEqual('https://cdn.example.com/v/demo.mp4');
      expect(mp4?.width).assertEqual(1920);
      expect(MediaSniffer.formatResolution(1920, 1080)).assertEqual('1080p');
      expect(MediaSniffer.formatDuration(125)).assertEqual('02:05');
      expect(hls !== undefined && MediaSniffer.isDirectDownloadable(hls)).assertFalse();

      // Header cascade: prioritizes captured exact Referer (including explicit no-referrer), then no-Referer, pageOrigin, pageUrl, mediaOrigin
      expect(MediaSniffer.captureNativeRequest(
        't2',
        'https://cdn.example.net/media/demo.mp4?token=abc',
        'https://video.example.com/watch/101.html',
        '示例纪录片',
        [{ headerKey: 'User-Agent', headerValue: 'Mozilla/5.0' }]
      )).assertTrue();
      const mediaItem = MediaSniffer.getItemsForTab('t2')[0];
      expect(mediaItem.hasCapturedReferer).assertTrue();
      expect(mediaItem.capturedReferer).assertEqual('');
      const candidates = MediaSniffer.buildPlaybackHeaderCandidates(mediaItem, 'https://video.example.com/watch/101.html', 'MollyUA', false);
      expect(candidates.length).assertEqual(4);
      expect(candidates[0]['Referer']).assertEqual(undefined);
      expect(candidates[1]['Referer']).assertEqual('https://video.example.com/');
      expect(candidates[2]['Referer']).assertEqual('https://video.example.com/watch/101.html');
      expect(candidates[3]['Referer']).assertEqual('https://cdn.example.net/');

      // Cross-origin iframe title ("正在播放") must NEVER override top-frame og:title/og:image
      expect(MediaSniffer.ingestBridgePayload('t2', JSON.stringify({
        url: 'https://cdn.example.net/media/demo.mp4?token=abc',
        kind: 'video',
        title: '正在播放',
        inFrame: true,
        via: 'dom'
      }), 'https://video.example.com/watch/101.html', '《示例纪录片》第1集-在线观看')).assertFalse();
      expect(MediaSniffer.ingestBridgePayload('t2', JSON.stringify({
        kind: '__meta',
        title: '《示例纪录片》第1集',
        poster: 'https://img.example.net/poster/demo/600.jpg',
        inFrame: false
      }), 'https://video.example.com/watch/101.html', '')).assertTrue();
      const refreshed = MediaSniffer.getItemsForTab('t2')[0];
      expect(refreshed.title).assertEqual('《示例纪录片》第1集');
      expect(refreshed.posterUrl).assertEqual('https://img.example.net/poster/demo/600.jpg');
      expect(MediaSniffer.suggestFileName(refreshed)).assertEqual('《示例纪录片》第1集.mp4');

      // Turning off clears all tracked state
      MediaSniffer.setEnabled(false);
      expect(MediaSniffer.getCountForTab('t1')).assertEqual(0);
      expect(MediaSniffer.getCountForTab('t2')).assertEqual(0);
    });

    it('preservesCrossOriginIframeUrlAndCascadesHeaders', 0, () => {
      MediaSniffer.setEnabled(true);
      expect(MediaSniffer.ingestBridgePayload('t_frame', JSON.stringify({
        url: 'https://cdn.stream-host.net/vod/ep1.m3u8',
        kind: 'hls',
        via: 'fetch',
        inFrame: true,
        pageUrl: 'https://player.embed-cdn.org/v/play.html?id=101',
        title: '正在播放'
      }), 'https://portal.example.com/watch/101', '示例剧集 第1集')).assertTrue();

      // Native capture with explicit Referer merges while preserving frameUrl
      expect(MediaSniffer.captureNativeRequest(
        't_frame',
        'https://cdn.stream-host.net/vod/ep1.m3u8',
        'https://portal.example.com/watch/101',
        '示例剧集 第1集',
        [{ headerKey: 'Referer', headerValue: 'https://player.embed-cdn.org/' }]
      )).assertFalse();

      const item = MediaSniffer.getItemsForTab('t_frame')[0];
      expect(item.frameUrl).assertEqual('https://player.embed-cdn.org/v/play.html?id=101');
      expect(item.pageUrl).assertEqual('https://portal.example.com/watch/101');
      expect(item.title).assertEqual('示例剧集 第1集');

      const hdrs = MediaSniffer.buildPlaybackHeaderCandidates(item, 'https://portal.example.com/watch/101', 'MollyUA', false);
      expect(hdrs.length).assertEqual(6);
      expect(hdrs[0]['Referer']).assertEqual('https://player.embed-cdn.org/');
      expect(hdrs[1]['Referer']).assertEqual(undefined);
      expect(hdrs[2]['Referer']).assertEqual('https://player.embed-cdn.org/v/play.html?id=101');
      expect(hdrs[3]['Referer']).assertEqual('https://portal.example.com/');
      expect(hdrs[4]['Referer']).assertEqual('https://portal.example.com/watch/101');
      expect(hdrs[5]['Referer']).assertEqual('https://cdn.stream-host.net/');
    });

    it('resetsBucketOnSpaNavigationAndUpdatesTopTitle', 0, () => {
      MediaSniffer.setEnabled(true);
      expect(MediaSniffer.normalizeNavigationUrl('https://spa.example.com/v/1#comments'))
        .assertEqual('https://spa.example.com/v/1');
      expect(MediaSniffer.normalizeNavigationUrl('https://spa.example.com/#/episode/2'))
        .assertEqual('https://spa.example.com/#/episode/2');
      expect(MediaSniffer.normalizeNavigationUrl('https://spa.example.com/#!/episode/3'))
        .assertEqual('https://spa.example.com/#!/episode/3');
      // Standard universal tracking params (utm_*, fbclid, gclid, msclkid) normalize equal while business params (?p=2, ?share_id=A, ?from=x) stay distinct
      expect(MediaSniffer.normalizeNavigationUrl('https://m.example.com/video/101?utm_source=web&fbclid=xyz&gclid=123'))
        .assertEqual('https://m.example.com/video/101');
      expect(MediaSniffer.normalizeNavigationUrl('https://m.example.com/video/101?p=2&share_id=A&utm_medium=social'))
        .assertEqual('https://m.example.com/video/101?p=2&share_id=A');

      expect(MediaSniffer.captureNativeRequest('t_spa', 'https://cdn.example.com/ep1.mp4', 'https://spa.example.com/v/1', '第1集')).assertTrue();
      expect(MediaSniffer.getCountForTab('t_spa')).assertEqual(1);

      // SPA episode switch clears previous episode media and stale metadata
      MediaSniffer.onSpaNavigation('t_spa', 'https://spa.example.com/v/2', '第2集');
      expect(MediaSniffer.getCountForTab('t_spa')).assertEqual(0);

      expect(MediaSniffer.captureNativeRequest('t_spa', 'https://cdn.example.com/ep2.mp4', 'https://spa.example.com/v/2', '正在播放')).assertTrue();
      expect(MediaSniffer.getItemsForTab('t_spa')[0].title).assertEqual('第2集');

      // Generic title is ignored while valid updated top title propagates live
      expect(MediaSniffer.onTopTitleChanged('t_spa', '播放器')).assertFalse();
      expect(MediaSniffer.onTopTitleChanged('t_spa', '第2集 完整版')).assertTrue();
      expect(MediaSniffer.getItemsForTab('t_spa')[0].title).assertEqual('第2集 完整版');
    });

    it('prioritizesHlsMasterDemotesVariantsAndBackfillsMseMeta', 0, () => {
      MediaSniffer.setEnabled(true);
      // Variant sub-playlist arrives first
      expect(MediaSniffer.ingestBridgePayload('t_hls', JSON.stringify({
        url: 'https://cdn.example.com/hls/720p.m3u8',
        kind: 'hls',
        via: 'fetch',
        pageUrl: 'https://video.example.com/watch',
        title: '测试直播'
      }), 'https://video.example.com/watch', '测试直播')).assertTrue();

      // Master playlist arrives with variants and audio-only track reference
      expect(MediaSniffer.ingestBridgePayload('t_hls', JSON.stringify({
        url: 'https://cdn.example.com/hls/master.m3u8',
        kind: 'hls',
        via: 'fetch',
        isMaster: true,
        width: 1920,
        height: 1080,
        variants: ['https://cdn.example.com/hls/720p.m3u8', 'https://cdn.example.com/hls/audio.m3u8'],
        audioVariants: ['https://cdn.example.com/hls/audio.m3u8'],
        pageUrl: 'https://video.example.com/watch',
        title: '测试直播'
      }), 'https://video.example.com/watch', '测试直播')).assertTrue();

      expect(MediaSniffer.ingestBridgePayload('t_hls', JSON.stringify({
        url: 'https://cdn.example.com/hls/audio.m3u8',
        kind: 'hls',
        via: 'fetch',
        pageUrl: 'https://video.example.com/watch',
        title: '测试直播'
      }), 'https://video.example.com/watch', '测试直播')).assertTrue();

      // MSE blob:<video> reports resolution, duration, and poster -> backfills HLS items
      expect(MediaSniffer.ingestBridgePayload('t_hls', JSON.stringify({
        kind: '__mse_meta',
        width: 1920,
        height: 1080,
        duration: 365,
        poster: 'https://cdn.example.com/poster.jpg',
        pageUrl: 'https://video.example.com/watch',
        inFrame: false
      }), 'https://video.example.com/watch', '测试直播')).assertTrue();

      const ranked = MediaSniffer.getItemsForTab('t_hls');
      // Master playlist present -> its variant/audio sub-playlists are collapsed into the master row
      expect(ranked.length).assertEqual(1);
      expect(ranked[0].url).assertEqual('https://cdn.example.com/hls/master.m3u8');
      expect(ranked[0].isMaster).assertTrue();
      expect(ranked[0].durationSec).assertEqual(365);
      expect(ranked[0].posterUrl).assertEqual('https://cdn.example.com/poster.jpg');
      expect(MediaSniffer.getCountForTab('t_hls')).assertEqual(1);
      expect(ranked.some((i) => i.audioOnly)).assertFalse();

      // Without a master playlist, variant sub-playlists still show up on their own
      expect(MediaSniffer.ingestBridgePayload('t_hls_only', JSON.stringify({
        url: 'https://cdn.example.com/hls/720p.m3u8',
        kind: 'hls',
        via: 'fetch',
        pageUrl: 'https://video.example.com/watch',
        title: '测试直播'
      }), 'https://video.example.com/watch', '测试直播')).assertTrue();
      expect(MediaSniffer.getItemsForTab('t_hls_only').length).assertEqual(1);

      // Expiry timestamp detection (10-digit sec & hex wsTime)
      const expiredSecItem = ranked[0];
      const origUrl = expiredSecItem.url;
      expiredSecItem.url = 'https://cdn.example.com/hls/master.m3u8?expires=1700000000';
      expect(MediaSniffer.isPossiblyExpired(expiredSecItem, 1700001000000)).assertTrue();
      expiredSecItem.url = 'https://cdn.example.com/hls/master.m3u8?expires=2000000000';
      expect(MediaSniffer.isPossiblyExpired(expiredSecItem, 1700001000000)).assertFalse();
      expiredSecItem.url = origUrl;

      // Tab-namespaced probe size dedupe key behavior
      expect(MediaSniffer.buildProbeSizeKey('tab_a', 'https://cdn.example.com/v/demo.mp4'))
        .assertEqual('tab_a|https://cdn.example.com/v/demo.mp4');
      expect(MediaSniffer.buildProbeSizeKey('tab_b', 'https://cdn.example.com/v/demo.mp4'))
        .assertEqual('tab_b|https://cdn.example.com/v/demo.mp4');
      expect(MediaSniffer.hasProbedSize('tab_a', 'https://cdn.example.com/v/demo.mp4')).assertFalse();
      MediaSniffer.clearProbedSizesForTab('tab_a');
      expect(MediaSniffer.hasProbedSize('tab_a', 'https://cdn.example.com/v/demo.mp4')).assertFalse();
    });

    it('dedupesPercentEncodingVariantsOfSameMediaUrl', 0, () => {
      MediaSniffer.setEnabled(true);
      const enc = 'https://cdn.example.com/v/demo.mp4?e=abc%3D&uparams=e%2Cog&orderid=0%2C1&deadline=1';
      const dec = 'https://cdn.example.com/v/demo.mp4?e=abc=&uparams=e,og&orderid=0,1&deadline=1';
      expect(MediaSniffer.normalizeMediaUrl(enc)).assertEqual(MediaSniffer.normalizeMediaUrl(dec));
      expect(MediaSniffer.ingestBridgePayload('t_enc', JSON.stringify({
        url: enc, kind: 'video', via: 'player', pageUrl: 'https://video.example.com/watch', title: '测试'
      }), 'https://video.example.com/watch', '测试')).assertTrue();
      expect(MediaSniffer.captureNativeRequest('t_enc', dec, 'https://video.example.com/watch', '测试')).assertTrue();
      expect(MediaSniffer.getCountForTab('t_enc')).assertEqual(1);
      expect(MediaSniffer.getItemsForTab('t_enc').length).assertEqual(1);

      // 1. Rotating signed auth/timestamp params dedupe into 1 row while preserving freshest signed URL
      const s1 = 'https://svip.tyghyj.com/wug/cloud/flv/2026/index.m3u8?auth_key=1766985000-0-0-aaa&t=1';
      const s2 = 'https://svip.tyghyj.com/wug/cloud/flv/2026/index.m3u8?auth_key=1766985060-0-0-bbb&t=2';
      expect(MediaSniffer.captureNativeRequest('t_auth', s1, 'https://dm84.top/p/1.html', '动漫第1集')).assertTrue();
      expect(MediaSniffer.captureNativeRequest('t_auth', s2, 'https://dm84.top/p/1.html', '动漫第1集')).assertTrue();
      expect(MediaSniffer.getCountForTab('t_auth')).assertEqual(1);
      expect(MediaSniffer.getItemsForTab('t_auth')[0].url).assertEqual(s2);

      // Content-identifying query params (itag/qn) stay distinct
      expect(MediaSniffer.captureNativeRequest('t_itag', 'https://cdn.example.com/videoplayback?itag=18&mime=video%2Fmp4&expire=100&sig=a', 'https://video.example.com', 'Demo')).assertTrue();
      expect(MediaSniffer.captureNativeRequest('t_itag', 'https://cdn.example.com/videoplayback?itag=22&mime=video%2Fmp4&expire=100&sig=b', 'https://video.example.com', 'Demo')).assertTrue();
      expect(MediaSniffer.getCountForTab('t_itag')).assertEqual(2);

      // 2. Cross-origin iframe HLS parent/child subdirectory playlists collapse without needing JS isMaster
      expect(MediaSniffer.captureNativeRequest('t_xframe', 'https://cdn.lzcdn2.com/20260401/abc123/index.m3u8', 'https://dm84.top/p/1.html', '动漫第1集')).assertTrue();
      expect(MediaSniffer.captureNativeRequest('t_xframe', 'https://cdn.lzcdn2.com/20260401/abc123/2000k/hls/mixed.m3u8', 'https://dm84.top/p/1.html', '动漫第1集')).assertTrue();
      expect(MediaSniffer.getCountForTab('t_xframe')).assertEqual(1);
      expect(MediaSniffer.getItemsForTab('t_xframe')[0].url).assertEqual('https://cdn.lzcdn2.com/20260401/abc123/index.m3u8');

      // Sibling episodes in different directories are NEVER merged
      expect(MediaSniffer.captureNativeRequest('t_eps', 'https://cdn.lzcdn2.com/20260401/ep1/index.m3u8', 'https://dm84.top/p/1.html', '动漫')).assertTrue();
      expect(MediaSniffer.captureNativeRequest('t_eps', 'https://cdn.lzcdn2.com/20260401/ep2/index.m3u8', 'https://dm84.top/p/1.html', '动漫')).assertTrue();
      expect(MediaSniffer.getCountForTab('t_eps')).assertEqual(2);

      // 3. Same-site CDN edge-node mirror with identical deep path & HTTP/HTTPS/default-port variants collapse
      expect(MediaSniffer.captureNativeRequest('t_mirror', 'http://node1.tyghyj.com:80/wug/cloud/flv/2026/abc123/index.m3u8?auth_key=aaa', 'https://dm84.top/p/1.html', '动漫')).assertTrue();
      expect(MediaSniffer.captureNativeRequest('t_mirror', 'https://node2.tyghyj.com:443/wug/cloud/flv/2026/abc123/index.m3u8?auth_key=bbb', 'https://dm84.top/p/1.html', '动漫')).assertTrue();
      expect(MediaSniffer.getCountForTab('t_mirror')).assertEqual(1);

      // 4. Negative non-collision guards: multi-tenant CDN, ?key= router, shallow preroll, query-differentiated HLS, IPv6, 3-level HLS rollup
      expect(MediaSniffer.captureNativeRequest('t_mtcdn', 'https://d111.cloudfront.net/assets/video/intro-1080p.mp4', 'https://example.com', 'Demo')).assertTrue();
      expect(MediaSniffer.captureNativeRequest('t_mtcdn', 'https://d222.cloudfront.net/assets/video/intro-1080p.mp4', 'https://example.com', 'Demo')).assertTrue();
      expect(MediaSniffer.getCountForTab('t_mtcdn')).assertEqual(2);

      expect(MediaSniffer.captureNativeRequest('t_key', 'https://vod.site.com/play.php?type=m3u8&key=ep01', 'https://vod.site.com', 'Demo')).assertTrue();
      expect(MediaSniffer.captureNativeRequest('t_key', 'https://vod.site.com/play.php?type=m3u8&key=ep02', 'https://vod.site.com', 'Demo')).assertTrue();
      expect(MediaSniffer.getCountForTab('t_key')).assertEqual(2);

      expect(MediaSniffer.captureNativeRequest('t_preroll', 'https://cdn.example.com/videos/preroll.m3u8', 'https://example.com', 'Demo')).assertTrue();
      expect(MediaSniffer.captureNativeRequest('t_preroll', 'https://cdn.example.com/videos/2026/ep01/index.m3u8', 'https://example.com', 'Demo')).assertTrue();
      expect(MediaSniffer.getCountForTab('t_preroll')).assertEqual(2);

      expect(MediaSniffer.captureNativeRequest('t_qdiff', 'https://cdn.example.com/live/index.m3u8?id=1', 'https://example.com', 'Live')).assertTrue();
      expect(MediaSniffer.captureNativeRequest('t_qdiff', 'https://cdn.example.com/live/stream.m3u8?id=2', 'https://example.com', 'Live')).assertTrue();
      expect(MediaSniffer.getCountForTab('t_qdiff')).assertEqual(2);

      expect(MediaSniffer.captureNativeRequest('t_ipv6', 'https://[2408:8000::1]/2026/ep1/index.m3u8', 'https://example.com', 'V6')).assertTrue();
      expect(MediaSniffer.captureNativeRequest('t_ipv6', 'https://[2408:9000::2]/2026/ep1/1080p/index.m3u8', 'https://example.com', 'V6')).assertTrue();
      expect(MediaSniffer.getCountForTab('t_ipv6')).assertEqual(2);

      // 3-level transitive HLS tree (inserted out of order) rolls up metadata onto root copy cleanly
      expect(MediaSniffer.ingestBridgePayload('t_3lvl', JSON.stringify({
        url: 'https://cdn.lzcdn2.com/20260401/abc123/1080p/index.m3u8', kind: 'hls', via: 'xhr', pageUrl: 'https://dm84.top/p/1.html', title: '动漫'
      }), 'https://dm84.top/p/1.html', '动漫')).assertTrue();
      expect(MediaSniffer.ingestBridgePayload('t_3lvl', JSON.stringify({
        url: 'https://cdn.lzcdn2.com/20260401/abc123/index.m3u8', kind: 'hls', via: 'xhr', pageUrl: 'https://dm84.top/p/1.html', title: '动漫'
      }), 'https://dm84.top/p/1.html', '动漫')).assertTrue();
      expect(MediaSniffer.ingestBridgePayload('t_3lvl', JSON.stringify({
        url: 'https://cdn.lzcdn2.com/20260401/abc123/1080p/hls/chunklist.m3u8', kind: 'hls', via: 'xhr', width: 1920, height: 1080, duration: 1420, pageUrl: 'https://dm84.top/p/1.html', title: '动漫'
      }), 'https://dm84.top/p/1.html', '动漫')).assertTrue();
      const lvlItems = MediaSniffer.getItemsForTab('t_3lvl');
      expect(lvlItems.length).assertEqual(1);
      expect(lvlItems[0].url).assertEqual('https://cdn.lzcdn2.com/20260401/abc123/index.m3u8');
      expect(lvlItems[0].width).assertEqual(1920);
      expect(lvlItems[0].durationSec).assertEqual(1420);
    });

    it('parsesInPageAnchorProbeResults', 0, () => {
      const raw = '{"ok":true,"x":10,"y":20,"w":640,"h":360,"vw":390,"vh":844}';
      const probe = MediaSniffer.parseAnchorResult(raw);
      expect(probe !== null).assertTrue();
      expect(probe?.x).assertEqual(10);
      expect(probe?.w).assertEqual(640);
      expect(probe?.vw).assertEqual(390);

      // ArkWeb runJavaScript wraps string returns in a JSON string literal
      const quoted = JSON.stringify(raw);
      const probe2 = MediaSniffer.parseAnchorResult(quoted);
      expect(probe2 !== null).assertTrue();
      expect(probe2?.h).assertEqual(360);

      expect(MediaSniffer.parseAnchorResult('{"ok":false}') === null).assertTrue();
      expect(MediaSniffer.parseAnchorResult('{"ok":true,"x":0,"y":0,"w":0,"h":0}') === null).assertTrue();
      expect(MediaSniffer.parseAnchorResult('not json') === null).assertTrue();
      expect(MediaSniffer.parseAnchorResult('') === null).assertTrue();

      const script = MediaSniffer.getAnchorVideoScript('https://cdn.example.com/v/demo.mp4?token=1');
      expect(script).assertContain('__mollyAnchorVideo');
      expect(script).assertContain('__mollyPickIframe');
      expect(script).assertContain('https://cdn.example.com/v/demo.mp4?token=1');
      const frameScript = MediaSniffer.getAnchorVideoScript('https://cdn.example.com/v/demo.mp4', 'https://player.example.com/embed', 'https://player.example.com/');
      expect(frameScript).assertContain('https://player.example.com/embed');
      expect(MediaSniffer.getAnchorRectScript()).assertContain('__mollyAnchorRect');
      expect(MediaSniffer.getReleaseAnchorScript()).assertContain('__mollyReleaseAnchor');
    });
  });

  describe('DownloadManagerTest', () => {
    it('parsesContentDispositionAndPreventsConcurrentPathCollision', 0, () => {
      expect(DownloadManager.parseContentDispositionFileName('attachment; filename*=UTF-8\'\'%E6%B5%8B%E8%AF%95%E8%A7%86%E9%A2%91.mp4; filename="fallback.mp4"'))
        .assertEqual('测试视频.mp4');
      expect(DownloadManager.parseContentDispositionFileName('attachment; filename="demo_clip_01.mp4"'))
        .assertEqual('demo_clip_01.mp4');
      expect(DownloadManager.parseContentDispositionFileName('inline; filename=sample.webm'))
        .assertEqual('sample.webm');
      expect(DownloadManager.parseContentDispositionFileName('')).assertEqual('');

      // In-memory reservation prevents two concurrent tasks from colliding on identical savePath
      const reserved: Set<string> = new Set<string>();
      const firstPath = DownloadManager.resolveUniquePathWithChecker('/downloads', 'episode.mp4', (p: string) => reserved.has(p));
      expect(firstPath).assertEqual('/downloads/episode.mp4');
      reserved.add(firstPath);

      const secondPath = DownloadManager.resolveUniquePathWithChecker('/downloads', 'episode.mp4', (p: string) => reserved.has(p));
      expect(secondPath).assertEqual('/downloads/episode (1).mp4');
      reserved.add(secondPath);

      const thirdPath = DownloadManager.resolveUniquePathWithChecker('/downloads', 'episode.mp4', (p: string) => reserved.has(p));
      expect(thirdPath).assertEqual('/downloads/episode (2).mp4');
    });
  });

  describe('AdBlockRuleEngineTest', () => {
    beforeEach(() => {
      AdBlocker.resetForTest();
    });

    afterEach(() => {
      AdBlocker.resetForTest();
    });

    it('parsesEasyListNetworkRulesDeterministicallyWithoutHardcodedHeuristics', 0, () => {
      const set = AdBlockRuleEngine.createEmptyRuleSet();
      const nativeLines: string[] = [];
      const rules = [
        '[Adblock Plus 2.0]',
        '! comment line',
        '||ads.example.net^',
        '@@||safe.ads.example.net^',
        '||cdn.partner.com/promo/^',
        '@@||cdn.partner.com/promo/ok.js',
        '/banner_ad',
        '@@/banner_ad_safe'
      ].join('\n');
      const stats = AdBlockRuleEngine.parseRulesInto(rules, set, nativeLines);
      expect(stats.networkCount).assertEqual(6);
      expect(nativeLines.length).assertEqual(6);

      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(set, 'https://sub.ads.example.net/js/a.js', 'https://news.site/')).assertTrue();
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(set, 'https://safe.ads.example.net/ok.js', 'https://news.site/')).assertFalse();
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(set, 'https://cdn.partner.com/promo/box.js', 'https://news.site/')).assertTrue();
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(set, 'https://cdn.partner.com/promo/ok.js', 'https://news.site/')).assertFalse();
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(set, 'https://other-partner.com/promo/ok.js', 'https://news.site/')).assertFalse();
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(set, 'https://cdn.partner.com/content/video.mp4', 'https://news.site/')).assertFalse();
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(set, 'https://site.com/banner_ad/1.png', 'https://site.com/')).assertTrue();
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(set, 'https://site.com/banner_ad_safe/1.png', 'https://site.com/')).assertFalse();

      // Query parameters must NEVER trigger path substring false positives
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(set, 'https://site.com/search?q=googlesyndication&ref=doubleclick&tag=popunder&from=/banner_ad', 'https://site.com/')).assertFalse();

      // Pure deterministic matcher: empty ruleset NEVER blocks arbitrary ports or public IPv4 scripts
      const emptySet = AdBlockRuleEngine.createEmptyRuleSet();
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(emptySet, 'https://service.example.org:9443/ui.js', 'https://app.example.com/')).assertFalse();
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(emptySet, 'http://203.0.113.10/sdk.js', 'https://app.example.com/')).assertFalse();
    });

    it('supportsExplicitDocumentRulesForMainFrameAdRedirects', 0, () => {
      const set = AdBlockRuleEngine.createEmptyRuleSet();
      const nativeLines: string[] = [];
      const rules = [
        '||adlanding.example^$document',
        '||pop.example^$popup',
        '||block.example^'
      ].join('\n');
      AdBlockRuleEngine.parseRulesInto(rules, set, nativeLines);

      expect(AdBlockRuleEngine.shouldBlockDocumentNavigation(set, 'https://adlanding.example/x')).assertTrue();
      expect(AdBlockRuleEngine.shouldBlockDocumentNavigation(set, 'https://sub.adlanding.example/y')).assertTrue();
      expect(AdBlockRuleEngine.shouldBlockDocumentNavigation(set, 'https://other.example/')).assertFalse();
      // $document rules must NOT blanket-block subresources or be treated as popup rules
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(set, 'https://adlanding.example/x', 'https://site.example/')).assertFalse();
      expect(AdBlockRuleEngine.shouldBlockPopupByRules(set, 'https://adlanding.example/x', 'https://site.example/')).assertFalse();
      // Normal domain rules still work as before
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(set, 'https://block.example/a.js', 'https://site.example/')).assertTrue();
      expect(AdBlockRuleEngine.shouldBlockPopupByRules(set, 'https://pop.example/p', 'https://site.example/')).assertTrue();
    });

    it('supportsStandardEasyListPopupRulesWildcardsExceptionsAndDomainScopes', 0, () => {
      const set = AdBlockRuleEngine.createEmptyRuleSet();
      const nativeLines: string[] = [];
      const rules = [
        '||pop-only.example.org^$popup',
        '||promo.example.net/pop?*$popup',
        '/popunder*$popup',
        '/pop?*$popup,domain=video.example.com|~safe.video.example.com',
        '@@||auth.example.com/popup?$popup',
        '||tp-pop.example.org^$popup,third-party',
        '||fp-pop.example.org^$popup,~third-party',
        '||tp-only.example.org^$third-party',
        '||script-only.example.org^$script',
        '@@||allow-on-news.example.org^$domain=news.site',
        '||first-party-only.example.org^$~third-party',
        '||skip-redirect.example.org^$redirect=noopjs',
        '||skip-doc.example.org^$document',
        '/https?:\\/\\/ads[0-9]+\\.example\\.org\\//',
        '/\\/pop[0-9]+\\.js$/'
      ].join('\n');
      const stats = AdBlockRuleEngine.parseRulesInto(rules, set, nativeLines);
      expect(stats.networkCount).assertEqual(12);

      // $popup rules MUST NOT enter blockedDomains or nativeLines (no whole-site/subresource breakage)
      expect(set.popupBlockedDomains.has('pop-only.example.org')).assertTrue();
      expect(set.blockedDomains.has('pop-only.example.org')).assertFalse();
      expect(nativeLines.some((l: string) => l.indexOf('pop-only.example.org') >= 0)).assertFalse();
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(set, 'https://pop-only.example.org/app.js', 'https://site.com/')).assertFalse();
      expect(AdBlockRuleEngine.shouldBlockPopupByRules(set, 'https://pop-only.example.org/promo', 'https://site.com/')).assertTrue();

      // Domain + path wildcard $popup rule
      expect(AdBlockRuleEngine.shouldBlockPopupByRules(set, 'https://promo.example.net/pop?zone=1', 'https://site.com/')).assertTrue();
      expect(AdBlockRuleEngine.shouldBlockPopupByRules(set, 'https://promo.example.net/article', 'https://site.com/')).assertFalse();

      // Generic path $popup rule blocks popups without hurting normal articles/subresources
      expect(AdBlockRuleEngine.shouldBlockPopupByRules(set, 'https://any.example.org/js/popunder.html', 'https://site.com/')).assertTrue();
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(set, 'https://blog.example.org/popunder-study.png', 'https://blog.example.org/')).assertFalse();

      // Domain-scoped $popup rule with ~exclusion
      expect(AdBlockRuleEngine.shouldBlockPopupByRules(set, 'https://video.example.com/pop?id=9', 'https://video.example.com/watch/1')).assertTrue();
      expect(AdBlockRuleEngine.shouldBlockPopupByRules(set, 'https://safe.video.example.com/pop?id=9', 'https://safe.video.example.com/watch/1')).assertFalse();
      expect(AdBlockRuleEngine.shouldBlockPopupByRules(set, 'https://other.example.com/pop?id=9', 'https://other.example.com/')).assertFalse();

      // OAuth / legitimate /popup? URLs are NEVER hardcoded-blocked; @@...$popup exceptions override
      expect(AdBlockRuleEngine.shouldBlockPopupByRules(set, 'https://auth.example.com/oauth/popup?client_id=1', 'https://app.example.com/')).assertFalse();
      expect(AdBlockRuleEngine.shouldBlockPopupByRules(set, 'https://auth.example.com/popup?state=xyz', 'https://app.example.com/')).assertFalse();

      // $popup,third-party and $popup,~third-party
      expect(AdBlockRuleEngine.shouldBlockPopupByRules(set, 'https://tp-pop.example.org/go', 'https://other.site/')).assertTrue();
      expect(AdBlockRuleEngine.shouldBlockPopupByRules(set, 'https://tp-pop.example.org/go', 'https://www.tp-pop.example.org/')).assertFalse();
      expect(AdBlockRuleEngine.shouldBlockPopupByRules(set, 'https://fp-pop.example.org/go', 'https://www.fp-pop.example.org/')).assertTrue();
      expect(AdBlockRuleEngine.shouldBlockPopupByRules(set, 'https://fp-pop.example.org/go', 'https://other.site/')).assertFalse();

      // $third-party blocks cross-site only, preserves same-site, and passes intact to nativeLines
      expect(set.thirdPartyBlockedDomains.has('tp-only.example.org')).assertTrue();
      expect(set.blockedDomains.has('tp-only.example.org')).assertFalse();
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(set, 'https://tp-only.example.org/sdk.js', 'https://other.site/')).assertTrue();
      expect(AdBlockRuleEngine.shouldBlockNetworkRequest(set, 'https://cdn.tp-only.example.org/sdk.js', 'https://www.tp-only.example.org/')).assertFalse();
      expect(nativeLines.indexOf('||tp-only.example.org^$third-party') >= 0).assertTrue();

      // $script / @@$domain= / $~third-party MUST NOT leak into L2 sets; forwarded intact to C++ nativeLines
      expect(set.blockedDomains.has('script-only.example.org')).assertFalse();
      expect(set.exceptionDomains.has('allow-on-news.example.org')).assertFalse();
      expect(set.blockedDomains.has('first-party-only.example.org')).assertFalse();
      expect(nativeLines.indexOf('||script-only.example.org^$script') >= 0).assertTrue();
      expect(nativeLines.indexOf('@@||allow-on-news.example.org^$domain=news.site') >= 0).assertTrue();
      expect(nativeLines.indexOf('||first-party-only.example.org^$~third-party') >= 0).assertTrue();
    });

    it('computesRegistrableDomainAndSameSiteWithMultiPartPublicSuffixes', 0, () => {
      expect(AdBlockRuleEngine.extractRegistrableDomain('m.stream.example.com')).assertEqual('example.com');
      expect(AdBlockRuleEngine.extractRegistrableDomain('passport.stream.example.com')).assertEqual('example.com');
      expect(AdBlockRuleEngine.isSameSite('m.stream.example.com', 'passport.stream.example.com')).assertTrue();

      expect(AdBlockRuleEngine.extractRegistrableDomain('a.com.cn')).assertEqual('a.com.cn');
      expect(AdBlockRuleEngine.extractRegistrableDomain('b.com.cn')).assertEqual('b.com.cn');
      expect(AdBlockRuleEngine.isSameSite('a.com.cn', 'b.com.cn')).assertFalse();
      expect(AdBlockRuleEngine.isSameSite('sub.a.co.uk', 'www.a.co.uk')).assertTrue();
      expect(AdBlockRuleEngine.isSameSite('192.168.1.1', '192.168.1.2')).assertFalse();
      expect(AdBlockRuleEngine.isSameSite('localhost', 'localhost')).assertTrue();
    });

    it('compilesCosmeticSelectorsWithDomainScopeExceptionsSanitizationAndNativeSync', 0, () => {
      const set = AdBlockRuleEngine.createEmptyRuleSet();
      const nativeLines: string[] = [];
      const rules = [
        '##.global-ad',
        '##body',
        '##html, body',
        '##:root',
        '##> .bad-start',
        '##.bad-end,',
        '##.ad/*comment*/',
        '##.evil{background:url(javascript:alert(1))}',
        'example.com##.float-mask',
        'example.com,~sub.example.com##.top-promo',
        'news.example.com#@#.global-ad',
        'example.com#?#div:has-text(Ad)'
      ].join('\n');
      AdBlockRuleEngine.parseRulesInto(rules, set, nativeLines);

      const onRoot = AdBlockRuleEngine.getCosmeticSelectorsForHost(set, 'https://www.example.com/page');
      expect(onRoot.indexOf('.global-ad') >= 0).assertTrue();
      expect(onRoot.indexOf('.float-mask') >= 0).assertTrue();
      expect(onRoot.indexOf('.top-promo') >= 0).assertTrue();
      expect(onRoot.indexOf('body') < 0).assertTrue();
      expect(onRoot.indexOf('html, body') < 0).assertTrue();
      expect(onRoot.indexOf(':root') < 0).assertTrue();
      expect(onRoot.indexOf('.ad/*comment*/') < 0).assertTrue();

      // Sanitized standard ## and #@# rules are mirrored to nativeLines for cross-origin iframe coverage
      expect(nativeLines.indexOf('##.global-ad') >= 0).assertTrue();
      expect(nativeLines.indexOf('example.com##.float-mask') >= 0).assertTrue();
      expect(nativeLines.indexOf('news.example.com#@#.global-ad') >= 0).assertTrue();
      expect(nativeLines.indexOf('##html, body') < 0).assertTrue();

      const onSub = AdBlockRuleEngine.getCosmeticSelectorsForHost(set, 'https://sub.example.com/page');
      expect(onSub.indexOf('.float-mask') >= 0).assertTrue();
      expect(onSub.indexOf('.top-promo') < 0).assertTrue();

      const onNews = AdBlockRuleEngine.getCosmeticSelectorsForHost(set, 'https://news.example.com/page');
      expect(onNews.indexOf('.global-ad') < 0).assertTrue();

      const css = AdBlockRuleEngine.compileSelectorsToCss(onRoot);
      expect(css).assertContain('.float-mask{display:none!important;');
      expect(css.indexOf('javascript:') < 0).assertTrue();
    });

    it('normalizesUserRulesValidatesBridgePopupGuardAndIncognitoIsolation', 0, () => {
      expect(AdBlockRuleEngine.normalizeUserRule('ads.test.com')).assertEqual('||ads.test.com^');
      expect(AdBlockRuleEngine.normalizeUserRule('https://example.com/')).assertEqual('||example.com^');
      expect(AdBlockRuleEngine.normalizeUserRule('https://example.com/ads/pop.js?v=1')).assertEqual('||example.com/ads/pop.js');
      expect(AdBlockRuleEngine.normalizeUserRule('example.com###notice')).assertEqual('example.com###notice');
      expect(AdBlockRuleEngine.normalizeUserRule('example.com##body')).assertEqual('');
      expect(AdBlockRuleEngine.normalizeUserRule('example.com##html, body')).assertEqual('');
      expect(AdBlockRuleEngine.normalizeUserRule('! comment')).assertEqual('');

      const pickEvt = AdBlocker.parseBridgePayload(JSON.stringify({ type: 'pickRule', host: 'www.demo.org', selector: '#float_box' }));
      expect(pickEvt !== null && pickEvt.host === 'demo.org' && pickEvt.selector === '#float_box').assertTrue();
      expect(AdBlocker.parseBridgePayload(JSON.stringify({ type: 'pickRule', host: 'demo.org', selector: 'body' }))).assertEqual(null);
      const closeEvt = AdBlocker.parseBridgePayload(JSON.stringify({ type: 'pickerClosed' }));
      expect(closeEvt !== null && closeEvt.type === 'pickerClosed').assertTrue();

      // addCustomRule status semantics (added / duplicate / invalid)
      const r1 = AdBlocker.addCustomRule('tracker.demo.org');
      expect(r1.status).assertEqual('added');
      expect(r1.rule).assertEqual('||tracker.demo.org^');
      const r2 = AdBlocker.addCustomRule('tracker.demo.org');
      expect(r2.status).assertEqual('duplicate');
      const r3 = AdBlocker.addCustomRule('example.com##html, body');
      expect(r3.status).assertEqual('invalid');

      // Popup guard (relying strictly on Blink UserActivation + EasyList $popup rules + explicit Site Lock)
      AdBlocker.setEnabled(true);
      AdBlocker.setPopupGuardEnabled(true);
      AdBlocker.loadWhitelist([]);
      AdBlocker.addCustomRule('||doubleclick.net^');
      AdBlocker.addCustomRule('||popads.net^$popup');
      expect(AdBlocker.shouldBlockPopup('tab_p', 'https://other.site/a', 'https://news.site/', false)).assertTrue();
      expect(AdBlocker.shouldBlockPopup('tab_p', 'https://popads.net/go', 'https://news.site/', true)).assertTrue();
      expect(AdBlocker.shouldBlockPopup('tab_p', 'https://auth.example.com/oauth/popup?id=1', 'https://app.example.com/', true)).assertFalse();

      // Incognito memory-only isolation: never leaks to normal mode, synced into incognito document-start script, clears cleanly
      expect(AdBlocker.toggleIncognitoWhitelist('https://private.example.com/read')).assertTrue();
      expect(AdBlocker.isWhitelisted('https://private.example.com/read', true)).assertTrue();
      expect(AdBlocker.isWhitelisted('https://private.example.com/read', false)).assertFalse();
      expect(AdBlocker.shouldBlockRequest('https://doubleclick.net/ad.js', 'https://private.example.com/read', false, true)).assertFalse();
      expect(AdBlocker.shouldBlockRequest('https://doubleclick.net/ad.js', 'https://private.example.com/read', false, false)).assertTrue();
      const normalScripts = AdBlocker.getDocumentStartScripts(false);
      const incScripts = AdBlocker.getDocumentStartScripts(true);
      expect(incScripts[0].script.indexOf('private.example.com') >= 0).assertTrue();
      expect(normalScripts[0].script.indexOf('private.example.com') < 0).assertTrue();

      const incRule = AdBlocker.addIncognitoCustomRule('||incognito-only.ads.test^');
      expect(incRule.status).assertEqual('added');
      expect(AdBlocker.getCustomRules().indexOf('||incognito-only.ads.test^') < 0).assertTrue();
      expect(AdBlocker.shouldBlockRequest('https://incognito-only.ads.test/x.js', 'https://news.site/', false, true)).assertTrue();
      expect(AdBlocker.shouldBlockRequest('https://incognito-only.ads.test/x.js', 'https://news.site/', false, false)).assertFalse();

      AdBlocker.clearIncognitoSession();
      expect(AdBlocker.isWhitelisted('https://private.example.com/read', true)).assertFalse();
      expect(AdBlocker.shouldBlockRequest('https://incognito-only.ads.test/x.js', 'https://news.site/', false, true)).assertFalse();
    });

    it('preservesMainstreamNavigationsAndOAuthPopupsByDefault', 0, () => {
      AdBlocker.setEnabled(true);
      AdBlocker.setPopupGuardEnabled(true);
      AdBlocker.resetTabCount('tab_m');

      // Main-frame navigation NEVER guesses/blocks OAuth/SSO multi-hop or async payment jumps
      expect(AdBlocker.evaluateMainFrameRedirect('tab_m', 'https://auth.example.org/authorize').blocked).assertFalse();
      expect(AdBlocker.evaluateMainFrameRedirect('tab_m', 'https://pay.example.net/checkout').blocked).assertFalse();

      // Explicit $document ad redirect rule blocks hijack jump, and temporary allowance lets user proceed once
      AdBlocker.addCustomRule('||hijack-ad.example.org^$document');
      const docBlock = AdBlocker.evaluateMainFrameRedirect('tab_m', 'https://hijack-ad.example.org/landing', 'https://m.video.example.com/p/1');
      expect(docBlock.blocked && docBlock.reason === 'ad_document').assertTrue();

      AdBlocker.allowSiteTemporarily('tab_m', 'https://hijack-ad.example.org/landing');
      expect(AdBlocker.evaluateMainFrameRedirect('tab_m', 'https://hijack-ad.example.org/landing', 'https://m.video.example.com/p/1').blocked).assertFalse();
    });
  });

  describe('SitePermissionManagerTest', () => {
    beforeEach(() => { SitePermissionManager.resetForTest(); });

    it('normalizesOriginsAndEnforcesSecureContextForPersistentGrants', 0, () => {
      expect(SitePermissionManager.normalizeOrigin('https://Example.COM:443/path?a=1')).assertEqual('https://example.com');
      expect(SitePermissionManager.normalizeOrigin('http://demo.org:80/test')).assertEqual('http://demo.org');
      expect(SitePermissionManager.normalizeOrigin('http://localhost:8080/app')).assertEqual('http://localhost:8080');
      expect(SitePermissionManager.normalizeOrigin('javascript:alert(1)')).assertEqual('');

      expect(SitePermissionManager.canRememberAllow('https://meet.example.com/room', 'camera', false)).assertTrue();
      expect(SitePermissionManager.canRememberAllow('http://insecure.example.com/room', 'camera', false)).assertFalse();
      expect(SitePermissionManager.canRememberAllow('https://meet.example.com/room', 'screen_capture', false)).assertFalse();
      expect(SitePermissionManager.canRememberAllow('https://meet.example.com/room', 'camera', true)).assertFalse();
      expect(SitePermissionManager.canRememberAllow('http://insecure.example.com/room', 'popups', false)).assertTrue();
    });

    it('resolvesGlobalDefaultsSiteOverridesMultiResourceAndIncognitoIsolation', 0, () => {
      // Defaults: sensor = ask (2A), popups = block, autoplay = block
      expect(SitePermissionManager.getGlobalDefault('sensor')).assertEqual('ask');
      expect(SitePermissionManager.getGlobalDefault('popups')).assertEqual('block');
      expect(SitePermissionManager.getGlobalDefault('autoplay')).assertEqual('block');

      // Persist block for sensor on an origin -> silent auto-block afterwards across same-origin paths
      expect(SitePermissionManager.setSiteOverride('https://sensor-demo.example.org/p/1', 'sensor', 'block', false)).assertTrue();
      expect(SitePermissionManager.resolveDecision('https://sensor-demo.example.org/p/2', 'sensor', false)).assertEqual('block');

      // Combined camera + microphone: if one is blocked -> whole request blocked; if both allow -> allow
      SitePermissionManager.setSiteOverride('https://meet.example.com', 'camera', 'allow', false);
      expect(SitePermissionManager.resolveMultiDecision('https://meet.example.com/1', ['camera', 'microphone'], false)).assertEqual('ask');
      SitePermissionManager.setSiteOverride('https://meet.example.com', 'microphone', 'allow', false);
      expect(SitePermissionManager.resolveMultiDecision('https://meet.example.com/1', ['camera', 'microphone'], false)).assertEqual('allow');
      SitePermissionManager.setSiteOverride('https://meet.example.com', 'microphone', 'block', false);
      expect(SitePermissionManager.resolveMultiDecision('https://meet.example.com/1', ['camera', 'microphone'], false)).assertEqual('block');

      // Incognito session isolation & zero-allocation origin override count
      expect(SitePermissionManager.getOriginOverrideCount('https://meet.example.com/1', false)).assertEqual(2);
      expect(SitePermissionManager.getOriginOverrideCount('https://meet.example.com/1', true)).assertEqual(0);
      expect(SitePermissionManager.getOriginOverrideCount('javascript:alert(1)', false)).assertEqual(0);

      SitePermissionManager.setSiteOverride('https://private.example.com', 'popups', 'allow', true);
      expect(SitePermissionManager.getSiteOverride('https://private.example.com', 'popups', true)).assertEqual('allow');
      expect(SitePermissionManager.getSiteOverride('https://private.example.com', 'popups', false)).assertEqual(null);
      expect(SitePermissionManager.getOriginOverrideCount('https://private.example.com', true)).assertEqual(1);
      expect(SitePermissionManager.getOriginOverrideCount('https://private.example.com', false)).assertEqual(0);
      SitePermissionManager.clearIncognitoSession();
      expect(SitePermissionManager.getSiteOverride('https://private.example.com', 'popups', true)).assertEqual(null);
      expect(SitePermissionManager.getOriginOverrideCount('https://private.example.com', true)).assertEqual(0);
    });

    it('tracksBlockedPopupsWith3ANotifyPolicyAndJsDialogAntiFlood', 0, () => {
      expect(SitePermissionManager.getBlockedPopupCount('tab_1')).assertEqual(0);
      // 3A policy: ad_popup stays silent (shouldNotifyBanner === false), untriggered_popup notifies once per page load
      const r1 = SitePermissionManager.recordBlockedPopup('tab_1', 'https://video.example.com/1', 'https://ad.example.net/pop?1', 'ad.example.net', 'ad_popup', true, true);
      expect(r1.count).assertEqual(1);
      expect(r1.shouldNotifyBanner).assertFalse();
      expect(SitePermissionManager.getBlockedPopupCount('tab_1')).assertEqual(1);

      const r2 = SitePermissionManager.recordBlockedPopup('tab_1', 'https://video.example.com/1', 'https://auth.bank.example.com/login', 'auth.bank.example.com', 'untriggered_popup', true, false);
      expect(r2.count).assertEqual(2);
      expect(r2.shouldNotifyBanner).assertTrue();

      const r3 = SitePermissionManager.recordBlockedPopup('tab_1', 'https://video.example.com/1', 'https://auth2.bank.example.com/login', 'auth2.bank.example.com', 'untriggered_popup', true, false);
      expect(r3.count).assertEqual(3);
      expect(r3.shouldNotifyBanner).assertFalse();
      expect(SitePermissionManager.getBlockedPopupCount('tab_1')).assertEqual(3);

      // JS dialog anti-flood: 1st dialog no suppress checkbox, 2nd+ shows suppress checkbox
      expect(SitePermissionManager.isJsDialogsSuppressed('tab_1')).assertFalse();
      expect(SitePermissionManager.recordJsDialogShown('tab_1').canSuppress).assertFalse();
      expect(SitePermissionManager.recordJsDialogShown('tab_1').canSuppress).assertTrue();
      SitePermissionManager.suppressJsDialogsForTab('tab_1');
      expect(SitePermissionManager.isJsDialogsSuppressed('tab_1')).assertTrue();

      // Clearing tab volatile state resets popups & JS dialog suppression
      SitePermissionManager.clearTabVolatileState('tab_1');
      expect(SitePermissionManager.getBlockedPopupCount('tab_1')).assertEqual(0);
      expect(SitePermissionManager.getBlockedPopups('tab_1').length).assertEqual(0);
      expect(SitePermissionManager.isJsDialogsSuppressed('tab_1')).assertFalse();
    });
  });

  describe('PullRefreshGuardTest', () => {
    it('parsesBridgeDecisionsAndBuildsUniversalW3cScript', 0, () => {
      expect(PullRefreshGuard.parseBridgeDecision('1')).assertTrue();
      expect(PullRefreshGuard.parseBridgeDecision('"1"')).assertTrue();
      expect(PullRefreshGuard.parseBridgeDecision('0')).assertFalse();
      expect(PullRefreshGuard.parseBridgeDecision('ready')).assertFalse();
      const script = PullRefreshGuard.getDocumentStartScript();
      expect(script.includes(MOLLY_PTR_BRIDGE_NAME)).assertTrue();
      expect(script.includes('overscrollBehaviorY')).assertTrue();
      expect(script.includes('touchAction')).assertTrue();
      expect(script.includes('visualViewport')).assertTrue();
      expect(script.includes('vv.scale>1.05')).assertTrue();
      expect(script.includes('depth<256')).assertTrue();
      expect(script.includes('__mollyPtrLast')).assertTrue();
      expect(script.includes('window!==window.top')).assertTrue();
      expect(PullRefreshGuard.getLastDecisionExpression().includes('__mollyPtrLast')).assertTrue();
      const stop = PullRefreshGuard.getStopScript();
      expect(stop.includes('removeEventListener')).assertTrue();
    });
  });

  describe('SideFloatingToolbarTest', () => {
    it('enablesSideFloatingOnlyOnWideFoldTabletAndFallsBackToUserChoice', 0, () => {
      const gestureInsets = buildWindowSafeInsets(36, 20, 0, 0, 20, 0, 0, 0, false);
      expect(SIDE_DOCK_RATIO_MIN).assertEqual(0.15);
      expect(SIDE_DOCK_RATIO_MAX).assertEqual(0.92);
      expect(isSideFloatingSupported('wide_phone')).assertTrue();
      expect(isSideFloatingSupported('fold_expanded')).assertTrue();
      expect(isSideFloatingSupported('tablet_wide')).assertTrue();
      expect(isSideFloatingSupported('compact_phone')).assertFalse();

      // Wide phone + sideFloatingToolbar=true -> SIDE_FLOATING with 0 top/bottom chrome padding, top safe color fusion, bottom full immersion
      const wideLayout = resolveLayoutMetrics(440, 744, 'wide_phone');
      const wideVp = resolveBrowserViewportMetrics(wideLayout, gestureInsets, ToolbarPosition.TOP, true, true, false, false, false, true);
      expect(wideVp.effectiveToolbarPosition).assertEqual(ToolbarPosition.SIDE_FLOATING);
      expect(wideVp.webPadTop).assertEqual(0);
      expect(wideVp.webPadBottom).assertEqual(0);
      expect(wideVp.shouldExpandWebTop).assertFalse();
      expect(wideVp.shouldExpandWebBottom).assertTrue();
      expect(wideVp.showImmersiveTopScrim).assertFalse();
      expect(wideVp.sideDockLeftMargin).assertEqual(14);
      expect(wideVp.sideDockRightMargin).assertEqual(14);

      // Cutout side margins propagate cleanly into sideDockLeftMargin / sideDockRightMargin
      const cutoutInsets = buildWindowSafeInsets(36, 0, 0, 0, 20, 0, 28, 0, false);
      const foldLayout = resolveLayoutMetrics(749, 776, 'fold_expanded');
      const foldVp = resolveBrowserViewportMetrics(foldLayout, cutoutInsets, ToolbarPosition.BOTTOM_FIXED, true, true, false, false, false, true);
      expect(foldVp.effectiveToolbarPosition).assertEqual(ToolbarPosition.SIDE_FLOATING);
      expect(foldVp.webPadTop).assertEqual(0);
      expect(foldVp.webPadBottom).assertEqual(0);
      expect(foldVp.shouldExpandWebTop).assertFalse();
      expect(foldVp.shouldExpandWebBottom).assertTrue();
      expect(foldVp.sideDockLeftMargin).assertEqual(42);
      expect(foldVp.sideDockRightMargin).assertEqual(14);

      // Narrow straight phone / folded outer screen -> seamlessly falls back to user's saved ToolbarPosition (TOP or BOTTOM_FIXED)
      const compactLayout = resolveLayoutMetrics(366, 809, 'compact_phone');
      const compactTop = resolveBrowserViewportMetrics(compactLayout, gestureInsets, ToolbarPosition.TOP, true, true, false, false, false, true);
      expect(compactTop.effectiveToolbarPosition).assertEqual(ToolbarPosition.TOP);
      expect(compactTop.webPadTop).assertLarger(0);
      const compactFixed = resolveBrowserViewportMetrics(compactLayout, gestureInsets, ToolbarPosition.BOTTOM_FIXED, true, true, false, false, false, true);
      expect(compactFixed.effectiveToolbarPosition).assertEqual(ToolbarPosition.BOTTOM_FIXED);
      expect(compactFixed.webPadBottom).assertLarger(0);

      // Adaptive grip snackbar positioning: mirrors button on left hand, anchors to holding edge on wide/side-dock, avoids low side dock
      const compactBottomVp = resolveBrowserViewportMetrics(compactLayout, gestureInsets, ToolbarPosition.BOTTOM, true, true, false, false, false, false);
      const compactLeftSb = resolveSnackbarLayout(compactLayout, gestureInsets, compactBottomVp, true, 'left', 0.72, compactBottomVp.snackbarBottomMargin, false, true, 206);
      expect(compactLeftSb.mirrorActionLeft).assertTrue();
      expect(compactLeftSb.alignContent).assertEqual(Alignment.Bottom);
      expect(compactLeftSb.padLeft).assertEqual(10);
      expect(compactLeftSb.padRight).assertEqual(16);

      const compactDisabledSb = resolveSnackbarLayout(compactLayout, gestureInsets, compactBottomVp, false, 'left', 0.72, compactBottomVp.snackbarBottomMargin, false, true, 206);
      expect(compactDisabledSb.mirrorActionLeft).assertFalse();
      expect(compactDisabledSb.padLeft).assertEqual(16);
      expect(compactDisabledSb.padRight).assertEqual(10);

      // Fold expanded in SIDE_FLOATING: normal dock ratio sits above snackbar (flush to holding edge); low dock ratio adds 56vp clearance
      const foldLeftNormal = resolveSnackbarLayout(foldLayout, cutoutInsets, foldVp, true, 'left', 0.72, foldVp.snackbarBottomMargin, false, true, 206);
      expect(foldLeftNormal.mirrorActionLeft).assertTrue();
      expect(foldLeftNormal.alignContent).assertEqual(Alignment.BottomStart);
      expect(foldLeftNormal.marginLeft).assertEqual(42);
      expect(foldLeftNormal.widthVp).assertEqual(440);

      const foldLeftLowDock = resolveSnackbarLayout(foldLayout, cutoutInsets, foldVp, true, 'left', 0.92, foldVp.snackbarBottomMargin, false, true, 206);
      expect(foldLeftLowDock.mirrorActionLeft).assertTrue();
      expect(foldLeftLowDock.alignContent).assertEqual(Alignment.BottomStart);
      expect(foldLeftLowDock.marginLeft).assertEqual(98); // 42 + 56 clearance
      expect(foldLeftLowDock.marginLeft + foldLeftLowDock.widthVp + foldLeftLowDock.marginRight <= foldLayout.widthVp).assertTrue();

      // Wide phone in SIDE_FLOATING with low right dock: shrinks width so snackbar never overflows left edge
      const wideRightLowDock = resolveSnackbarLayout(wideLayout, gestureInsets, wideVp, true, 'right', 0.92, wideVp.snackbarBottomMargin, false, true, 206);
      expect(wideRightLowDock.mirrorActionLeft).assertFalse();
      expect(wideRightLowDock.alignContent).assertEqual(Alignment.BottomEnd);
      expect(wideRightLowDock.marginRight).assertEqual(70); // 14 + 56 clearance
      expect(wideRightLowDock.marginLeft + wideRightLowDock.widthVp + wideRightLowDock.marginRight <= wideLayout.widthVp).assertTrue();

      // Find-in-page bar truly floats over the webpage without pushing up/down the web viewport in any toolbar mode
      const findBottomVp = resolveBrowserViewportMetrics(compactLayout, gestureInsets, ToolbarPosition.BOTTOM, true, true, false, false, true, false);
      expect(findBottomVp.webPadBottom).assertEqual(0);
      expect(findBottomVp.shouldExpandWebBottom).assertTrue();
      expect(findBottomVp.toolbarBottomAboveSafe).assertEqual(58);
      const findSideVp = resolveBrowserViewportMetrics(wideLayout, gestureInsets, ToolbarPosition.BOTTOM, true, true, false, false, true, true);
      expect(findSideVp.webPadBottom).assertEqual(0);
      expect(findSideVp.shouldExpandWebBottom).assertTrue();
      expect(findSideVp.toolbarBottomAboveSafe).assertEqual(58);
      const findTopVp = resolveBrowserViewportMetrics(compactLayout, gestureInsets, ToolbarPosition.TOP, true, true, false, false, true, false);
      expect(findTopVp.webPadTop).assertEqual(0);
      expect(findTopVp.toolbarTopBelowSafe).assertEqual(58);
    });
  });

  describe('StatusBarColorEngineTest', () => {
    it('parsesColorsComputesWcagLuminanceAndProtectsForceWebDark', 0, () => {
      expect(StatusBarColorEngine.parseHexColor('#fff')).assertEqual('#FFFFFF');
      expect(StatusBarColorEngine.parseHexColor('#1a73e8')).assertEqual('#1A73E8');
      expect(StatusBarColorEngine.parseHexColor('invalid')).assertEqual('');

      const parsed = StatusBarColorEngine.parseBridgePayload('#0d1117|1');
      expect(parsed.valid).assertTrue();
      expect(parsed.hex).assertEqual('#0D1117');
      expect(parsed.pageNativeDark).assertTrue();
      const lightParsed = StatusBarColorEngine.parseBridgePayload('"#ffffff|0"');
      expect(lightParsed.valid).assertTrue();
      expect(lightParsed.hex).assertEqual('#FFFFFF');
      expect(lightParsed.pageNativeDark).assertFalse();
      // Native-dark & transparent UA canvas ('|1' and '|0') are valid and must NOT be dropped
      const nativeDarkCanvas = StatusBarColorEngine.parseBridgePayload('|1');
      expect(nativeDarkCanvas.valid).assertTrue();
      expect(nativeDarkCanvas.hex).assertEqual('');
      expect(nativeDarkCanvas.pageNativeDark).assertTrue();
      const transparentCanvas = StatusBarColorEngine.parseBridgePayload('|0');
      expect(transparentCanvas.valid).assertTrue();
      expect(transparentCanvas.hex).assertEqual('');
      expect(transparentCanvas.pageNativeDark).assertFalse();
      expect(StatusBarColorEngine.getSampleOnceExpression().includes('computePayload')).assertTrue();

      // Exact WCAG 2.1 dual-endpoint contrast: mid-gray & pastels (#A0A0A0, #F28B82) choose dark icons;
      // saturated brand & dark headers (#1877F2, #1A73E8, #C81E1E, #0D1117) choose white icons.
      expect(StatusBarColorEngine.isLightColor('#FFFFFF')).assertTrue();
      expect(StatusBarColorEngine.isLightColor('#F4F4F6')).assertTrue();
      expect(StatusBarColorEngine.isLightColor('#A0A0A0')).assertTrue();
      expect(StatusBarColorEngine.isLightColor('#F28B82')).assertTrue();
      expect(StatusBarColorEngine.isLightColor('#0D1117')).assertFalse();
      expect(StatusBarColorEngine.isLightColor('#C81E1E')).assertFalse();
      expect(StatusBarColorEngine.isLightColor('#1A73E8')).assertFalse();
      expect(StatusBarColorEngine.isLightColor('#1877F2')).assertFalse();

      const lightPalette = resolvePalette(ThemeMode.LIGHT, false, false);
      const darkPalette = resolvePalette(ThemeMode.DARK, true, false);
      const incognitoPalette = resolvePalette(ThemeMode.LIGHT, false, true);
      expect(StatusBarColorEngine.resolveEffectiveStatusBarColor('#1A73E8', false, lightPalette, false)).assertEqual('#1A73E8');
      expect(StatusBarColorEngine.resolveEffectiveStatusBarColor('', false, lightPalette, false)).assertEqual(lightPalette.pageBg);
      expect(StatusBarColorEngine.resolveEffectiveStatusBarColor('', true, lightPalette, false)).assertEqual('#121212');
      // forceWebDark=true in dark & incognito modes maps light & mid-light (L > 0.24) headers via perceptual dark inversion
      expect(StatusBarColorEngine.resolveEffectiveStatusBarColor('#FFFFFF', false, darkPalette, true)).assertEqual('#121212');
      expect(StatusBarColorEngine.isLightColor(StatusBarColorEngine.resolveEffectiveStatusBarColor('#B0B0B0', false, darkPalette, true))).assertFalse();
      expect(StatusBarColorEngine.resolveEffectiveStatusBarColor('#FFFFFF', false, incognitoPalette, true)).assertEqual('#121212');
      // forceWebDark=false preserves actual light webpage color, and transparent roots fuse with <Web> pageBg
      expect(StatusBarColorEngine.resolveEffectiveStatusBarColor('#FFFFFF', false, darkPalette, false)).assertEqual('#FFFFFF');
      expect(StatusBarColorEngine.resolveEffectiveStatusBarColor('', false, darkPalette, false)).assertEqual(darkPalette.pageBg);
      // native-dark webpages keep their exact dark header tint even with forceWebDark enabled
      expect(StatusBarColorEngine.resolveEffectiveStatusBarColor('#0D1117', true, darkPalette, true)).assertEqual('#0D1117');

      const script = StatusBarColorEngine.getDocumentStartScript();
      expect(script.includes(MOLLY_THEME_COLOR_BRIDGE)).assertTrue();
      expect(script.includes('theme-color')).assertTrue();
      expect(script.includes('elementsFromPoint')).assertTrue();
      expect(script.includes('effectiveOpacity')).assertTrue();
      expect(script.includes('__mollyThemeProbeEl')).assertFalse();
    });
  });

  describe('TabLockPolicyTest', () => {
    it('preventsClosingLockedTabsAndPreservesThemOnGroupClear', 0, () => {
      const t1 = new BrowserTab('t1', 'https://a.example', false, false);
      const t2 = new BrowserTab('t2', 'https://b.example', false, false);
      const t3 = new BrowserTab('t3', 'https://c.example', true, false);
      const t4 = new BrowserTab('t4', 'https://d.example', true, false);
      t1.isLocked = true;
      t3.isLocked = true;

      expect(canCloseTab(t1)).assertFalse();
      expect(canCloseTab(t2)).assertTrue();
      expect(canCloseTab(undefined)).assertFalse();

      const all = [t1, t2, t3, t4];
      expect(countLockedTabsInGroup(all, false)).assertEqual(1);
      expect(countLockedTabsInGroup(all, true)).assertEqual(1);

      const clearNormal = partitionTabsForGroupClear(all, false);
      expect(clearNormal.closedTabs.length).assertEqual(1);
      expect(clearNormal.closedTabs[0].id).assertEqual('t2');
      expect(clearNormal.lockedKeptCount).assertEqual(1);
      expect(clearNormal.keptTabs.length).assertEqual(3);
      expect(clearNormal.keptTabs.some((t: BrowserTab) => t.id === 't1')).assertTrue();

      const clearIncog = partitionTabsForGroupClear(all, true);
      expect(clearIncog.closedTabs.length).assertEqual(1);
      expect(clearIncog.closedTabs[0].id).assertEqual('t4');
      expect(clearIncog.lockedKeptCount).assertEqual(1);
      expect(clearIncog.keptTabs.some((t: BrowserTab) => t.id === 't3')).assertTrue();

      // Unlocking allows closing again
      t1.isLocked = false;
      expect(canCloseTab(t1)).assertTrue();
      const clearAllNormal = partitionTabsForGroupClear([t1, t2], false);
      expect(clearAllNormal.closedTabs.length).assertEqual(2);
      expect(clearAllNormal.lockedKeptCount).assertEqual(0);

      // Direct-download transient blank tab auto-close policy
      const dlBlank = new BrowserTab('dl1', 'https://example.com/app.hap', false, false);
      expect(shouldAutoCloseDownloadTab(dlBlank)).assertTrue();
      dlBlank.isLocked = true;
      expect(shouldAutoCloseDownloadTab(dlBlank)).assertFalse();
      const dlCommitted = new BrowserTab('dl2', 'https://example.com/releases', false, false);
      dlCommitted.hasCommittedPage = true;
      expect(shouldAutoCloseDownloadTab(dlCommitted)).assertFalse();
      const dlWithHistory = new BrowserTab('dl3', 'https://example.com/file.zip', false, false);
      dlWithHistory.canGoBack = true;
      expect(shouldAutoCloseDownloadTab(dlWithHistory)).assertFalse();
      const dlNtp = new BrowserTab('dl4', '', false, false);
      expect(shouldAutoCloseDownloadTab(dlNtp)).assertFalse();
    });
  });

  describe('TabRecoveryPolicyTest', () => {
    it('tracksWebGenerationMountKeysAndRecoveryNeeds', 0, () => {
      const tab = new BrowserTab('tab_rec', 'https://example.com', false, false);
      expect(tabMountKey(tab)).assertEqual('tab_rec_0');
      // Detached web tab needs recovery so refresh/navigation revives it instead of silently dropping
      expect(tabNeedsWebRecovery(tab)).assertTrue();

      tab.isControllerAttached = true;
      expect(tabNeedsWebRecovery(tab)).assertFalse();

      tab.isRenderUnresponsive = true;
      expect(tabNeedsWebRecovery(tab)).assertTrue();
      tab.isRenderUnresponsive = false;

      tab.isSleeping = true;
      expect(tabNeedsWebRecovery(tab)).assertTrue();
      tab.webGeneration++;
      expect(tabMountKey(tab)).assertEqual('tab_rec_1');

      const ntp = new BrowserTab('tab_ntp_rec', '', false, false);
      expect(tabNeedsWebRecovery(ntp)).assertFalse();
      expect(tabNeedsWebRecovery(undefined)).assertFalse();
    });

    it('evaluatesRenderExitActionsWithoutZombieTabsOrCrashLoops', 0, () => {
      const t0 = 100000;
      // Background tab or app in background always hibernates cleanly instead of hanging in zombie state
      expect(evaluateRenderExitAction(false, true, true, 0, 0, t0)).assertEqual('sleep');
      expect(evaluateRenderExitAction(true, false, true, 0, 0, t0)).assertEqual('sleep');
      expect(evaluateRenderExitAction(true, true, false, 0, 0, t0)).assertEqual('sleep');

      // Foreground active tab auto-recreates up to max retries within the crash loop window
      expect(evaluateRenderExitAction(true, true, true, 0, 0, t0)).assertEqual('recreate');
      expect(evaluateRenderExitAction(true, true, true, 1, t0, t0 + 1500)).assertEqual('recreate');
      // Rapid 3rd exit within window falls back to recoverable error screen
      expect(evaluateRenderExitAction(true, true, true, 2, t0 + 1500, t0 + 3000)).assertEqual('show_error');
      // Once past the loop window, automatic recovery is allowed again
      expect(evaluateRenderExitAction(true, true, true, 2, t0 + 1500, t0 + 1500 + RENDER_EXIT_LOOP_WINDOW_MS + 1))
        .assertEqual('recreate');
    });
  });

  describe('WebDavSyncServiceTest', () => {
    it('resolvesUrlsParentCollectionsAndValidationCleanly', 0, () => {
      expect(WebDavSyncService.resolveRemoteFileUrl('https://dav.jianguoyun.com/dav/', 'Molly/molly-bookmarks-v1.json'))
        .assertEqual('https://dav.jianguoyun.com/dav/Molly/molly-bookmarks-v1.json');
      expect(WebDavSyncService.resolveRemoteFileUrl('https://cloud.example.com/remote.php/dav/files/张三/', 'Molly/bm.json'))
        .assertEqual('https://cloud.example.com/remote.php/dav/files/%E5%BC%A0%E4%B8%89/Molly/bm.json');
      expect(WebDavSyncService.resolveRemoteFileUrl('https://nas.local/dav/custom.json', 'ignored.json'))
        .assertEqual('https://nas.local/dav/custom.json');
      expect(WebDavSyncService.resolveBaseCollectionUrl('https://nas.local/dav/Molly/custom.json'))
        .assertEqual('https://nas.local/dav/Molly/');

      const parents = WebDavSyncService.buildParentCollectionUrls('https://dav.jianguoyun.com/dav/', 'Apps/Molly/bookmarks.json');
      expect(parents.length).assertEqual(2);
      expect(parents[0]).assertEqual('https://dav.jianguoyun.com/dav/Apps/');
      expect(parents[1]).assertEqual('https://dav.jianguoyun.com/dav/Apps/Molly/');

      expect(WebDavSyncService.validateConfig('https://dav.jianguoyun.com/dav/', 'Molly/bm.json', 'user@example.com')).assertEqual('');
      expect(WebDavSyncService.validateConfig('ftp://bad.host/dav', 'Molly/bm.json', 'u').length > 0).assertTrue();
      expect(WebDavSyncService.validateConfig('https://dav.jianguoyun.com/dav/?a=1', 'Molly/bm.json', 'u').length > 0).assertTrue();
      expect(WebDavSyncService.validateConfig('https://dav.jianguoyun.com/dav/', '../escape.json', 'u').length > 0).assertTrue();
      expect(WebDavSyncService.validateConfig('https://dav.jianguoyun.com/dav/', 'Molly/bm.json', '').length > 0).assertTrue();
      expect(WebDavSyncService.isStrongEtag('"abc123"')).assertTrue();
      expect(WebDavSyncService.isStrongEtag('W/"abc123"')).assertFalse();
      expect(WebDavSyncService.describeHttpFailure(401, 'jianguoyun', '').includes('第三方应用密码')).assertTrue();
      expect(WebDavSyncService.resolveEffectiveUpdatedAt([{ key: 'https://a.com', deletedAt: 5000 }], 'https://a.com/', 4000))
        .assertEqual(5001);
    });

    it('mergesBookmarksWithLwwAndTombstonesWithoutResurrection', 0, () => {
      const now = 1_750_000_000_000;
      const localBookmarks: BookmarkItem[] = [
        { id: 'bm_keep', title: 'Old Title', url: 'https://example.com', createdAt: now - 50000, updatedAt: now - 40000, folder: '工作' },
        { id: 'bm_del_remote', title: 'Deleted Elsewhere', url: 'https://stale.example.com', createdAt: now - 60000, updatedAt: now - 50000 },
        { id: 'bm_readded', title: 'Re-added Fresh', url: 'https://resurrect.example.com', createdAt: now - 1000, updatedAt: now - 1000 }
      ];
      const localTombs: WebDavTombstone[] = [
        { key: 'https://local-del.example.com', deletedAt: now - 2000 },
        { key: 'https://expired.example.com', deletedAt: now - 100 * 24 * 60 * 60 * 1000 }
      ];

      const remoteObj: WebDavBookmarkPayload = {
        schema: WEBDAV_SCHEMA_V1,
        updatedAt: now - 1000,
        deviceId: 'dev_b',
        bookmarks: [
          { key: 'https://example.com', title: 'New Remote Title', url: 'https://example.com', folder: '开发/文档', createdAt: now - 50000, updatedAt: now - 5000 },
          { key: 'https://local-del.example.com', title: 'Should Stay Deleted', url: 'https://local-del.example.com', folder: '', createdAt: now - 80000, updatedAt: now - 30000 },
          { key: 'https://remote-new.example.com', title: 'Remote New', url: 'https://remote-new.example.com', folder: '阅读', createdAt: now - 3000, updatedAt: now - 3000 }
        ],
        tombstones: [
          { key: 'https://stale.example.com', deletedAt: now - 10000 },
          { key: 'https://resurrect.example.com', deletedAt: now - 20000 }
        ]
      };
      const remoteRaw = JSON.stringify(remoteObj);
      const remotePayload = WebDavSyncService.parseRemotePayload(remoteRaw);
      expect(remotePayload !== null).assertTrue();

      const merged = WebDavSyncService.mergeBookmarks(localBookmarks, localTombs, remotePayload, now);
      expect(merged.localChanged).assertTrue();
      expect(merged.remoteChanged).assertTrue();
      expect(merged.addedToLocal).assertEqual(1);
      expect(merged.removedFromLocal).assertEqual(1);
      expect(merged.updatedInLocal).assertEqual(1);
      expect(merged.bookmarks.length).assertEqual(3);

      // Local ID preserved on updated bookmark, newer remote title & folder won LWW
      const updated = merged.bookmarks.find((b: BookmarkItem) => b.url === 'https://example.com');
      expect(updated !== undefined).assertTrue();
      expect(updated?.id).assertEqual('bm_keep');
      expect(updated?.title).assertEqual('New Remote Title');
      expect(updated?.folder).assertEqual('开发/文档');

      // Tombstoned items stayed deleted; re-added item with newer timestamp survived
      expect(merged.bookmarks.some((b: BookmarkItem) => b.url === 'https://stale.example.com')).assertFalse();
      expect(merged.bookmarks.some((b: BookmarkItem) => b.url === 'https://local-del.example.com')).assertFalse();
      expect(merged.bookmarks.some((b: BookmarkItem) => b.url === 'https://resurrect.example.com')).assertTrue();
      expect(merged.bookmarks.some((b: BookmarkItem) => b.url === 'https://remote-new.example.com')).assertTrue();

      // Expired 100-day tombstone pruned
      expect(merged.tombstones.some((t: WebDavTombstone) => t.key === 'https://expired.example.com')).assertFalse();

      // Re-merging converged state skips redundant upload & local write
      const convergedRaw = WebDavSyncService.serializePayload(merged.bookmarks, merged.tombstones, 'dev_a', now + 5000);
      const convergedPayload = WebDavSyncService.parseRemotePayload(convergedRaw);
      const second = WebDavSyncService.mergeBookmarks(merged.bookmarks, merged.tombstones, convergedPayload, now + 5000);
      expect(second.localChanged).assertFalse();
      expect(second.remoteChanged).assertFalse();

      // Non-Molly files are rejected safely to avoid clobbering unrelated cloud files
      expect(WebDavSyncService.parseRemotePayload('{"hello":"world"}')).assertNull();
      expect(WebDavSyncService.parseRemotePayload('<html>not json</html>')).assertNull();
    });
  });

  describe('MollyAiNetShieldTest', () => {
    const buildSyntheticNetMollyBin = (outBias: number, numFeatures: number = 38): Uint8Array => {
      const urlBuckets = 16;
      const urlDim = 4;
      const numHidden = 4;
      const h1Dim = 4;
      const h2Dim = 4;
      const concatDim = numHidden + urlDim * 2;
      const numMean: number[] = [];
      const numStd: number[] = [];
      for (let i = 0; i < numFeatures; i++) { numMean.push(0); numStd.push(1); }

      const f32Bytes = (arr: Float32Array): Uint8Array => new Uint8Array(arr.buffer, arr.byteOffset, arr.byteLength);
      const urlEmb = new Uint8Array(urlBuckets * urlDim);
      urlEmb.fill(10);
      const urlScale = new Float32Array(urlBuckets);
      urlScale.fill(0.01);
      const numW = new Float32Array(numHidden * numFeatures);
      const numB = new Float32Array(numHidden);
      const fc1W = new Float32Array(h1Dim * concatDim);
      const fc1B = new Float32Array(h1Dim);
      const ln1W = new Float32Array(h1Dim);
      ln1W.fill(1);
      const ln1B = new Float32Array(h1Dim);
      const fc2W = new Float32Array(h2Dim * h1Dim);
      const fc2B = new Float32Array(h2Dim);
      const ln2W = new Float32Array(h2Dim);
      ln2W.fill(1);
      const ln2B = new Float32Array(h2Dim);
      const outW = new Float32Array(h2Dim);
      const outB = new Float32Array([outBias]);

      const entries: SynthTensorEntry[] = [
        { name: 'url_emb.weight', shape: [urlBuckets, urlDim], dtype: 'int8', bytes: urlEmb },
        { name: 'url_emb.weight.scale', shape: [urlBuckets], dtype: 'float32', bytes: f32Bytes(urlScale) },
        { name: 'num_fc.weight', shape: [numHidden, numFeatures], dtype: 'float32', bytes: f32Bytes(numW) },
        { name: 'num_fc.bias', shape: [numHidden], dtype: 'float32', bytes: f32Bytes(numB) },
        { name: 'fc1.weight', shape: [h1Dim, concatDim], dtype: 'float32', bytes: f32Bytes(fc1W) },
        { name: 'fc1.bias', shape: [h1Dim], dtype: 'float32', bytes: f32Bytes(fc1B) },
        { name: 'ln1.weight', shape: [h1Dim], dtype: 'float32', bytes: f32Bytes(ln1W) },
        { name: 'ln1.bias', shape: [h1Dim], dtype: 'float32', bytes: f32Bytes(ln1B) },
        { name: 'fc2.weight', shape: [h2Dim, h1Dim], dtype: 'float32', bytes: f32Bytes(fc2W) },
        { name: 'fc2.bias', shape: [h2Dim], dtype: 'float32', bytes: f32Bytes(fc2B) },
        { name: 'ln2.weight', shape: [h2Dim], dtype: 'float32', bytes: f32Bytes(ln2W) },
        { name: 'ln2.bias', shape: [h2Dim], dtype: 'float32', bytes: f32Bytes(ln2B) },
        { name: 'out.weight', shape: [1, h2Dim], dtype: 'float32', bytes: f32Bytes(outW) },
        { name: 'out.bias', shape: [1], dtype: 'float32', bytes: f32Bytes(outB) }
      ];

      const tensorMetas: SynthTensorMeta[] = [];
      let offset = 0;
      for (let i = 0; i < entries.length; i++) {
        // 4-byte align each tensor
        while (offset % 4 !== 0) { offset++; }
        const e = entries[i];
        tensorMetas.push({ name: e.name, shape: e.shape, dtype: e.dtype, offset, length: e.bytes.byteLength });
        offset += e.bytes.byteLength;
      }

      const metaObj: SynthMollyBinMeta = {
        model_type: 'net',
        version: `test-synth-${numFeatures}`,
        num_features: numFeatures,
        num_mean: numMean,
        num_std: numStd,
        temperature: 1.0,
        threshold_balanced: 0.5,
        threshold_safe: 0.85,
        tensors: tensorMetas
      };
      const metaJson = JSON.stringify(metaObj);
      const metaBytes = new Uint8Array(metaJson.length);
      for (let i = 0; i < metaJson.length; i++) { metaBytes[i] = metaJson.charCodeAt(i) & 0xff; }

      const totalLen = 12 + metaBytes.byteLength + offset;
      const out = new Uint8Array(totalLen);
      // Magic "MLAD"
      out[0] = 0x4d; out[1] = 0x4c; out[2] = 0x41; out[3] = 0x44;
      const dv = new DataView(out.buffer);
      dv.setUint32(4, 1, true);
      dv.setUint32(8, metaBytes.byteLength, true);
      out.set(metaBytes, 12);
      const payloadStart = 12 + metaBytes.byteLength;
      for (let i = 0; i < entries.length; i++) {
        out.set(entries[i].bytes, payloadStart + tensorMetas[i].offset);
      }
      return out;
    };

    it('infersStreamingMediaBeforeSecFetchEmptyAndOtherResourceTypes', 0, () => {
      expect(inferResourceTypeFromRequest('https://cdn.example.com/hls/master.m3u8?token=1', [
        { headerKey: 'Sec-Fetch-Dest', headerValue: 'empty' }
      ])).assertEqual('media');
      expect(inferResourceTypeFromRequest('https://cdn.example.com/seg_001.ts', [
        { headerKey: 'sec-fetch-dest', headerValue: 'empty' }
      ])).assertEqual('media');
      expect(inferResourceTypeFromRequest('https://cdn.example.com/init.m4s', [
        { headerKey: 'Sec-Fetch-Dest', headerValue: 'empty' }
      ])).assertEqual('media');
      expect(inferResourceTypeFromRequest('https://cdn.example.com/app.js', [
        { headerKey: 'Sec-Fetch-Dest', headerValue: 'script' }
      ])).assertEqual('script');
      expect(inferResourceTypeFromRequest('https://wx1.sinaimg.cn/orj360/photo.jpg')).assertEqual('image');
      expect(inferResourceTypeFromRequest('https://api.example.com/v1/feed', [
        { headerKey: 'Sec-Fetch-Dest', headerValue: 'empty' }
      ])).assertEqual('xhr');
      expect(inferResourceTypeFromRequest('wss://6bccebb2f7edbd929gw.06k3zie.com:20095/8063')).assertEqual('websocket');
      expect(inferResourceTypeFromRequest('https://example.com/ws', [
        { headerKey: 'Upgrade', headerValue: 'websocket' }
      ])).assertEqual('websocket');
      expect(inferResourceTypeFromRequest('https://example.com/h2ws', [
        { headerKey: 'Sec-Fetch-Dest', headerValue: 'websocket' }
      ])).assertEqual('websocket');

      expect(NUM_NET_FEATURES).assertEqual(38);
      const hijackFeat = extractNetFeatures('wss://6bccebb2f7edbd929gw.06k3zie.com:20095/cc/8063?zoneid=123', 'websocket', true);
      expect(hijackFeat.numeric.length).assertEqual(38);
      expect(hijackFeat.numeric[32]).assertEqual(1);
      expect(hijackFeat.numeric[33]).assertEqual(1);
      expect(hijackFeat.numeric[34]).assertEqual(1);
      expect(hijackFeat.numeric[35]).assertEqual(1);
      expect(hijackFeat.numeric[36]).assertEqual(1);
      expect(hijackFeat.numeric[37]).assertEqual(1);

      const benignFeat = extractNetFeatures('https://cdn12345.example.com:443/assets/app.js', 'script', true);
      expect(benignFeat.numeric[32]).assertEqual(0);
      expect(benignFeat.numeric[33]).assertEqual(0);
      expect(benignFeat.numeric[34]).assertEqual(0);
      expect(benignFeat.numeric[35]).assertEqual(0);
      expect(benignFeat.numeric[36]).assertEqual(0);
      expect(benignFeat.numeric[37]).assertEqual(0);
    });

    it('parsesDynamicShapesEvaluatesCachesAndClearsCacheCleanly', 0, () => {
      // Verify backward compatibility with 32-dim legacy models AND native 38-dim v13 models
      const legacyBytes = buildSyntheticNetMollyBin(1.25, 32);
      const legacyModel = new MollyNetModel(legacyBytes);
      const legacyProb = legacyModel.predictProbability('https://ads.example.net/banner/300x250.js', 'script', true);
      expect(legacyProb > 0.76 && legacyProb < 0.80).assertTrue();

      // outBias = 1.25 -> sigmoid(1.25) ~= 0.7773: allowed in safe (0.85), blocked in balanced (0.75)
      const bytes = buildSyntheticNetMollyBin(1.25, 38);
      const model = new MollyNetModel(bytes);
      const prob = model.predictProbability('https://ads.example.net/banner/300x250.js', 'script', true);
      expect(prob > 0.76 && prob < 0.80).assertTrue();

      const shield = new MollyAiNetShield(bytes, 'safe', 64);
      expect(shield.getModelVersion()).assertEqual('test-synth-38');
      // First-party requests are never blocked
      const fp = shield.evaluate('https://example.com/banner.js', 'script', false);
      expect(fp.blocked).assertFalse();
      expect(fp.cached).assertFalse();

      // Safe threshold (0.85) allows p~=0.7773 and caches result
      const r1 = shield.evaluate('https://ads.example.net/banner/300x250.js', 'script', true);
      expect(r1.blocked).assertFalse();
      expect(r1.cached).assertFalse();
      const r2 = shield.evaluate('https://ads.example.net/banner/300x250.js', 'script', true);
      expect(r2.cached).assertTrue();

      // clearCache removes RAM entries (used on incognito teardown & AI disable)
      shield.clearCache();
      const r3 = shield.evaluate('https://ads.example.net/banner/300x250.js', 'script', true);
      expect(r3.cached).assertFalse();

      // Navigation and WebSocket semantic entrypoints respect first-party safety
      expect(shield.evaluateNavigation('https://hm9988t.vip:9527/', false).blocked).assertFalse();
      expect(shield.evaluateWebSocket('wss://6bccebb2f7edbd929gw.06k3zie.com:20095/8063', false).blocked).assertFalse();

      // Explicit @@ rules for ws://, wss://, $popup, $document and private-IP / navigation-intent gating
      const ruleSet = AdBlockRuleEngine.createEmptyRuleSet();
      AdBlockRuleEngine.parseRulesInto([
        '@@||ws-ok.example.com^',
        '@@||popup-ok.example.com^$popup',
        '@@||doc-ok.example.com^$document'
      ].join('\n'), ruleSet);
      expect(AdBlockRuleEngine.isRequestExplicitlyAllowed(ruleSet, 'wss://ws-ok.example.com:8443/live')).assertTrue();
      expect(AdBlockRuleEngine.isRequestExplicitlyAllowed(ruleSet, 'ws://ws-ok.example.com/live')).assertTrue();
      expect(AdBlockRuleEngine.isPopupExplicitlyAllowed(ruleSet, 'https://popup-ok.example.com/a', 'https://source.test')).assertTrue();
      expect(AdBlockRuleEngine.isDocumentExplicitlyAllowed(ruleSet, 'https://doc-ok.example.com/page')).assertTrue();

      const hotShield = new MollyAiNetShield(buildSyntheticNetMollyBin(5.0, 38), 'safe', 64);
      AdBlocker.setEnabled(true);
      AdBlocker.setAiConfig(true, 'safe');
      AdBlocker.setAiNetShieldForTest(hotShield);
      try {
        // Private / LAN hosts are never blocked by AI navigation guard
        expect(AdBlocker.shouldBlockNavigationByAi('http://192.168.1.100:8096/web/index.html', 'https://example.com')).assertFalse();
        expect(AdBlocker.shouldBlockNavigationByAi('http://localhost:3000/callback', 'https://example.com')).assertFalse();
        expect(AdBlocker.shouldBlockNavigationByAi('http://[::1]:8080/', 'https://example.com')).assertFalse();
        // Public cross-site redirect blocked ONLY when allowAiRedirect is true
        expect(AdBlocker.evaluateMainFrameRedirect('t_nav', 'https://hm9988t.vip:9527/go', 'https://dm84.top/p/1.html', false, false).blocked).assertFalse();
        expect(AdBlocker.evaluateMainFrameRedirect('t_nav', 'https://hm9988t.vip:9527/go', 'https://dm84.top/p/1.html', false, true).reason).assertEqual('ai_redirect');
      } finally {
        AdBlocker.setAiNetShieldForTest(null);
      }
      expect(SitePermissionManager.blockedPopupReasonLabel('ai_popup').length > 0).assertTrue();
      expect(SitePermissionManager.blockedPopupReasonLabel('ai_redirect').length > 0).assertTrue();

      // Switching mode to balanced (resolveThresholdForMode -> 0.75) blocks p~=0.7773
      shield.setMode('balanced');
      expect(shield.getThreshold()).assertEqual(0.75);
      const r4 = shield.evaluate('https://ads.example.net/banner/300x250.js', 'script', true);
      expect(r4.blocked).assertTrue();
      expect(r4.cached).assertFalse();
    });

    it('sanitizesAiBridgePayloadsAndCapsPerTabAiDomHits', 0, () => {
      AdBlocker.resetForTest();
      const hitPayload: AiHitBridgeTestObj = {
        type: 'aiHit', host: 'Example.COM', uid: 'u1', probability: 0.91, suggestedSelector: '.ad-box', previewText: 'promo'
      };
      const hitEvt = AdBlocker.parseBridgePayload(JSON.stringify(hitPayload));
      expect(hitEvt !== null).assertTrue();
      expect(hitEvt?.type).assertEqual('aiHit');
      expect(hitEvt?.host).assertEqual('example.com');
      expect(hitEvt?.probability).assertEqual(0.91);

      const badStatsPayload: AiStatsBridgeTestObj = {
        type: 'aiStats', host: 'example.com', hiddenCount: 99999, scannedCount: -5, lastPassMs: -1
      };
      const badStats = AdBlocker.parseBridgePayload(JSON.stringify(badStatsPayload));
      expect(badStats !== null).assertTrue();
      expect(badStats?.hiddenCount).assertEqual(200);
      expect(badStats?.scannedCount).assertEqual(0);
      expect(badStats?.lastPassMs).assertEqual(0);

      // Per-tab AI DOM hit ceiling prevents runaway spoofing of totalAiBlockedCount / totalBlockedCount
      for (let i = 0; i < 230; i++) {
        AdBlocker.recordAiDomHit('tab_ai_cap', 1);
      }
      expect(AdBlocker.getTabAiHiddenCount('tab_ai_cap')).assertEqual(200);
      expect(AdBlocker.getTotalAiBlockedCount()).assertEqual(200);
      expect(AdBlocker.getTotalBlockedCount()).assertEqual(200);

      // NaN / Infinity in syncTabAiHiddenCount safely clamp to 0
      AdBlocker.syncTabAiHiddenCount('tab_ai_cap', Number.NaN);
      expect(AdBlocker.getTabAiHiddenCount('tab_ai_cap')).assertEqual(0);

      // Resetting tab restores hit budget for next navigation
      AdBlocker.resetTabCount('tab_ai_cap');
      AdBlocker.recordAiDomHit('tab_ai_cap', 1);
      expect(AdBlocker.getTotalAiBlockedCount()).assertEqual(201);
      AdBlocker.resetForTest();
    });
  });

  describe('BilingualI18nAndOverseasDefaultsTest', () => {
    afterEach(() => {
      I18n.setLocaleForTest('zh');
    });

    it('switchesDefaultsAndLabelsBetweenEnglishAndChinese', 0, () => {
      I18n.setLocaleForTest('en');
      expect(I18n.isZh()).assertFalse();
      expect(I18n.isMainlandChina()).assertFalse();
      expect(tr('中文', 'English')).assertEqual('English');
      expect(trLang(false, '中文', 'English')).assertEqual('English');
      expect(getSearchEngineOption(SearchEngineId.BING).origin).assertEqual('https://www.bing.com');

      const enSettings = createDefaultSettings();
      expect(enSettings.searchEngine).assertEqual(SearchEngineId.GOOGLE);
      expect(createDefaultWebDavConfig().preset).assertEqual('nextcloud');

      const enShortcuts = getDefaultShortcuts();
      expect(enShortcuts.length).assertEqual(DEFAULT_SHORTCUTS_GLOBAL.length);
      expect(enShortcuts[0].url).assertEqual('https://www.google.com');

      // Traditional Chinese / HK/MO/TW stays Chinese UI but uses overseas global defaults
      I18n.setLocaleForTest('zh-hant');
      expect(I18n.isZh()).assertTrue();
      expect(I18n.isMainlandChina()).assertFalse();
      expect(createDefaultSettings().searchEngine).assertEqual(SearchEngineId.GOOGLE);
      expect(createDefaultWebDavConfig().preset).assertEqual('nextcloud');
      expect(getDefaultShortcuts()[0].url).assertEqual('https://www.google.com');
      expect(getSearchEngineOption(SearchEngineId.BING).origin).assertEqual('https://www.bing.com');

      I18n.setLocaleForTest('en');

      const baiduOpt = getSearchEngineOption(SearchEngineId.BAIDU);
      expect(getSearchEngineLabel(baiduOpt, false)).assertEqual('Baidu');
      expect(getSearchEngineLabel(baiduOpt, true)).assertEqual('百度');

      expect(SitePermissionManager.getLabel('location')).assertEqual('Location');
      expect(UserAgentManager.getPresetName(UserAgentPresetId.HARMONY_NATIVE)).assertEqual('HarmonyOS Native');
      expect(UserAgentManager.getPresetTag(UserAgentPresetId.HARMONY_NATIVE)).assertEqual('Default');
      expect(UserAgentManager.getPresetName(UserAgentPresetId.HARMONY_COMPAT)).assertEqual('HarmonyOS Hybrid');
      expect(UserAgentManager.getPresetTag(UserAgentPresetId.HARMONY_COMPAT)).assertEqual('Hybrid');
      expect(UserAgentManager.getPresetName(UserAgentPresetId.DESKTOP)).assertEqual('Desktop Mode');
      expect(WebDavSyncService.getPresetLabel('jianguoyun')).assertEqual('Jianguoyun');

      I18n.setLocaleForTest('zh');
      expect(I18n.isZh()).assertTrue();
      expect(createDefaultSettings().searchEngine).assertEqual(SearchEngineId.BAIDU);
      expect(createDefaultWebDavConfig().preset).assertEqual('jianguoyun');
      expect(getDefaultShortcuts().length).assertEqual(DEFAULT_SHORTCUTS.length);
      expect(getDefaultShortcuts()[0].url).assertEqual('https://www.baidu.com');
      expect(SitePermissionManager.getLabel('location')).assertEqual('位置信息');
      expect(UserAgentManager.getPresetName(UserAgentPresetId.HARMONY_NATIVE)).assertEqual('鸿蒙原生模式');
      expect(UserAgentManager.getPresetTag(UserAgentPresetId.HARMONY_NATIVE)).assertEqual('默认');
      expect(UserAgentManager.getPresetName(UserAgentPresetId.HARMONY_COMPAT)).assertEqual('鸿蒙融合模式');
      expect(UserAgentManager.getPresetTag(UserAgentPresetId.HARMONY_COMPAT)).assertEqual('融合');
      expect(UserAgentManager.getPresetName(UserAgentPresetId.DESKTOP)).assertEqual('桌面电脑模式');
      expect(WebDavSyncService.getPresetLabel('jianguoyun')).assertEqual('坚果云');

      // Scoped offline archive file:// URL validation
      const offlineDir = '/data/storage/el2/base/haps/entry/files/offline';
      expect(OfflineArchiveService.isAllowedArchiveUrl(`file://${offlineDir}/off_123.mht`, offlineDir)).assertTrue();
      expect(OfflineArchiveService.isAllowedArchiveUrl(`file://${offlineDir}/../preferences/molly_browser_store`, offlineDir)).assertFalse();
      expect(OfflineArchiveService.isAllowedArchiveUrl(`file://${offlineDir}/off_123.mht?x=1`, offlineDir)).assertFalse();
      expect(OfflineArchiveService.isAllowedArchiveUrl('file:///etc/hosts', offlineDir)).assertFalse();
      expect(OfflineArchiveService.isAllowedArchiveUrl('https://example.com', offlineDir)).assertFalse();
    });
  });
}
