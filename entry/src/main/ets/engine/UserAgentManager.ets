import { webview } from '@kit.ArkWeb';
import { deviceInfo } from '@kit.BasicServicesKit';
import { UserAgentPresetId } from '../model/BrowserTypes';
import { AppVersion } from '../model/AppVersion';
import { tr } from '../theme/I18n';

export interface UserAgentPreset {
  id: UserAgentPresetId;
  name: string;
  tag: string;
  userAgent: string;
}

export class UserAgentManager {
  public static readonly CHROME_VERSION: string = '134.0.6998.135';
  public static readonly CHROME_MOBILE_UA: string =
    `Mozilla/5.0 (Linux; Android 14; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.6998.135 Mobile Safari/537.36 ${AppVersion.UA_TOKEN}`;
  public static readonly CHROME_DESKTOP_UA: string =
    `Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.6998.135 Safari/537.36 ${AppVersion.UA_TOKEN}`;
  private static readonly SAFARI_IPHONE_UA: string =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_3 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Mobile/15E148 Safari/604.1';
  private static readonly SAFARI_MAC_UA: string =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15';
  private static readonly EDGE_MOBILE_UA: string =
    'Mozilla/5.0 (Linux; Android 14; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.6998.135 Mobile Safari/537.36 EdgA/134.0.3124.72';
  private static readonly FIREFOX_MOBILE_UA: string =
    'Mozilla/5.0 (Android 14; Mobile; rv:136.0) Gecko/136.0 Firefox/136.0';
  private static readonly WECHAT_MOBILE_UA: string =
    'Mozilla/5.0 (Linux; Android 14; K) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/134.0.6998.135 Mobile Safari/537.36 MicroMessenger/8.0.56.2800 NetType/WIFI Language/zh_CN';
  private static readonly HARMONY_NATIVE_FALLBACK_UA: string =
    `Mozilla/5.0 (Phone; OpenHarmony 5.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/132.0.0.0 Safari/537.36 ArkWeb/5.0.0.0 Mobile ${AppVersion.UA_TOKEN}`;
  private static readonly HARMONY_COMPAT_FALLBACK_UA: string =
    `Mozilla/5.0 (Phone; OpenHarmony 5.0; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/132.0.0.0 Mobile Safari/537.36 ArkWeb/5.0.0.0 ${AppVersion.UA_TOKEN}`;
  private static cachedSystemHarmonyUa: string = '';
  private static cachedHarmonyCompatUa: string = '';

  // Neutral store-compliant display names with authentic UA strings underneath
  public static readonly PRESETS: UserAgentPreset[] = [
    { id: UserAgentPresetId.HARMONY_NATIVE, name: '鸿蒙原生模式', tag: '默认', userAgent: UserAgentManager.HARMONY_NATIVE_FALLBACK_UA },
    { id: UserAgentPresetId.HARMONY_COMPAT, name: '鸿蒙融合模式', tag: '融合', userAgent: UserAgentManager.HARMONY_COMPAT_FALLBACK_UA },
    { id: UserAgentPresetId.CHROME_DESKTOP, name: '桌面电脑模式', tag: '桌面', userAgent: UserAgentManager.CHROME_DESKTOP_UA },
    { id: UserAgentPresetId.CHROME_MOBILE, name: '标准移动模式', tag: '移动', userAgent: UserAgentManager.CHROME_MOBILE_UA },
    { id: UserAgentPresetId.SAFARI_IPHONE, name: '移动兼容 A', tag: 'WebKit', userAgent: UserAgentManager.SAFARI_IPHONE_UA },
    { id: UserAgentPresetId.SAFARI_MAC, name: '桌面兼容 B', tag: '桌面', userAgent: UserAgentManager.SAFARI_MAC_UA },
    { id: UserAgentPresetId.EDGE_MOBILE, name: '移动兼容 C', tag: '移动', userAgent: UserAgentManager.EDGE_MOBILE_UA },
    { id: UserAgentPresetId.FIREFOX_MOBILE, name: '移动兼容 D', tag: 'Gecko', userAgent: UserAgentManager.FIREFOX_MOBILE_UA },
    { id: UserAgentPresetId.WECHAT_MOBILE, name: '内置兼容模式', tag: '兼容', userAgent: UserAgentManager.WECHAT_MOBILE_UA },
    { id: UserAgentPresetId.CUSTOM, name: '自定义标识', tag: '高级', userAgent: '' }
  ];

  private static activePresetId: UserAgentPresetId = UserAgentPresetId.HARMONY_NATIVE;
  private static customUserAgent: string = '';
  private static lastAppliedGlobalUa: string = '';

  private static isWebKitPreset(id: UserAgentPresetId): boolean {
    return id === UserAgentPresetId.SAFARI_IPHONE || id === UserAgentPresetId.SAFARI_MAC;
  }

  private static resolveDeviceTypeToken(hint?: string): string {
    let raw = (hint || '').trim().toLowerCase();
    if (raw.length === 0) {
      try { raw = (deviceInfo.deviceType || '').trim().toLowerCase(); } catch (_e) {}
    }
    if (raw === 'tablet') { return 'Tablet'; }
    if (raw === 'pc' || raw === '2in1') { return 'PC'; }
    return 'Phone';
  }

  /**
   * Returns the official HarmonyOS ArkWeb native User-Agent for this device
   * (`Mozilla/5.0 ({DeviceType}; OpenHarmony {OSVer}) ... Chrome/{Ver} Safari/537.36 ArkWeb/{Ver} [Mobile ]Molly/{Ver}`),
   * querying `WebviewController.getDefaultUserAgent()` on API 14+ with a device-aware API 12–13 fallback.
   */
  public static getHarmonyNativeUa(): string {
    if (UserAgentManager.cachedSystemHarmonyUa.length > 0) {
      return UserAgentManager.cachedSystemHarmonyUa;
    }
    try {
      if (deviceInfo.sdkApiVersion >= 14) {
        const raw = (webview.WebviewController.getDefaultUserAgent() || '').trim().replace(/\s+/g, ' ');
        if (raw.length > 0 && raw.indexOf('AppleWebKit') >= 0 &&
          (raw.indexOf('OpenHarmony') >= 0 || raw.indexOf('ArkWeb') >= 0)) {
          const full = raw.indexOf(AppVersion.UA_TOKEN) >= 0 ? raw : `${raw} ${AppVersion.UA_TOKEN}`;
          UserAgentManager.cachedSystemHarmonyUa = full;
          return full;
        }
      }
    } catch (_e) {}
    const deviceType = UserAgentManager.resolveDeviceTypeToken();
    if (deviceType === 'Phone') {
      return UserAgentManager.HARMONY_NATIVE_FALLBACK_UA;
    }
    return `Mozilla/5.0 (${deviceType}; OpenHarmony 5.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/132.0.0.0 Safari/537.36 ArkWeb/5.0.0.0 ${AppVersion.UA_TOKEN}`;
  }

  /**
   * Enforces visible US-ASCII (RFC 9110 / HTTP/2 safe) by normalizing Unicode spaces, removing
   * zero-width characters, replacing C0/C1/DEL control bytes, and stripping non-ASCII code points.
   */
  public static sanitizeUserAgent(raw: string): string {
    return (raw || '')
      .replace(/[\u00a0\u1680\u2000-\u200a\u202f\u205f\u3000]+/g, ' ')
      .replace(/[\u200b-\u200d\ufeff]+/g, '')
      .replace(/[\x00-\x1f\x7f-\x9f]+/g, ' ')
      .replace(/[^\x20-\x7e]+/g, '')
      .replace(/\s+/g, ' ')
      .trim();
  }

  /**
   * Pure builder for the hybrid HarmonyOS + Android compatibility UA: preserves authentic device type
   * (`Phone`/`Tablet`/`PC`, mapping `2in1` -> `PC`) and `OpenHarmony` FIRST without `Linux`,
   * appending `Android 14` after `OpenHarmony` plus real Chrome/ArkWeb tokens.
   */
  public static buildHarmonyCompatUa(nativeUa: string, fallbackDeviceType?: string): string {
    const deviceMatch = nativeUa.match(/\((Phone|Tablet|PC|2in1)\s*;/i);
    const osMatch = nativeUa.match(/OpenHarmony\s+[0-9.]+/i);
    const chromeMatch = nativeUa.match(/Chrome\/[0-9.]+/i);
    const arkWebMatch = nativeUa.match(/ArkWeb\/[0-9.]+/i);
    const deviceType = deviceMatch
      ? UserAgentManager.resolveDeviceTypeToken(deviceMatch[1])
      : UserAgentManager.resolveDeviceTypeToken(fallbackDeviceType);
    const osToken = osMatch ? osMatch[0] : 'OpenHarmony 5.0';
    const chromeToken = chromeMatch ? chromeMatch[0] : 'Chrome/132.0.0.0';
    const arkWebToken = arkWebMatch ? arkWebMatch[0] : 'ArkWeb/5.0.0.0';
    const isMobile = deviceType === 'Phone' || (deviceType !== 'Tablet' && deviceType !== 'PC' && /\bMobile\b/i.test(nativeUa));
    const mobileSegment = isMobile ? ' Mobile' : '';
    return `Mozilla/5.0 (${deviceType}; ${osToken}; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) ${chromeToken}${mobileSegment} Safari/537.36 ${arkWebToken} ${AppVersion.UA_TOKEN}`;
  }

  /**
   * Hybrid HarmonyOS + Android compatibility User-Agent for the current device.
   */
  public static getHarmonyCompatUa(): string {
    if (UserAgentManager.cachedHarmonyCompatUa.length > 0) {
      return UserAgentManager.cachedHarmonyCompatUa;
    }
    const nativeUa = UserAgentManager.getHarmonyNativeUa();
    const hybrid = UserAgentManager.buildHarmonyCompatUa(nativeUa);
    if (UserAgentManager.cachedSystemHarmonyUa.length > 0) {
      UserAgentManager.cachedHarmonyCompatUa = hybrid;
    }
    return hybrid;
  }

  public static setGlobalPreset(presetId: UserAgentPresetId, customUa: string, applyToEngine: boolean = true): void {
    UserAgentManager.activePresetId = presetId;
    UserAgentManager.customUserAgent = UserAgentManager.sanitizeUserAgent(customUa);
    if (applyToEngine) {
      UserAgentManager.applyGlobalChromeUserAgent();
    }
  }

  public static getPresetName(id: UserAgentPresetId): string {
    if (id === UserAgentPresetId.CHROME_MOBILE) { return tr('标准移动模式', 'Standard Mobile'); }
    if (id === UserAgentPresetId.CHROME_DESKTOP) { return tr('桌面电脑模式', 'Desktop Mode'); }
    if (id === UserAgentPresetId.SAFARI_IPHONE) { return tr('移动兼容 A', 'Mobile Compat A'); }
    if (id === UserAgentPresetId.SAFARI_MAC) { return tr('桌面兼容 B', 'Desktop Compat B'); }
    if (id === UserAgentPresetId.EDGE_MOBILE) { return tr('移动兼容 C', 'Mobile Compat C'); }
    if (id === UserAgentPresetId.FIREFOX_MOBILE) { return tr('移动兼容 D', 'Mobile Compat D'); }
    if (id === UserAgentPresetId.WECHAT_MOBILE) { return tr('内置兼容模式', 'In-App Compat'); }
    if (id === UserAgentPresetId.HARMONY_NATIVE) { return tr('鸿蒙原生模式', 'HarmonyOS Native'); }
    if (id === UserAgentPresetId.HARMONY_COMPAT) { return tr('鸿蒙融合模式', 'HarmonyOS Hybrid'); }
    return tr('自定义标识', 'Custom UA');
  }

  public static getPresetTag(id: UserAgentPresetId): string {
    if (id === UserAgentPresetId.HARMONY_NATIVE) { return tr('默认', 'Default'); }
    if (id === UserAgentPresetId.HARMONY_COMPAT) { return tr('融合', 'Hybrid'); }
    if (id === UserAgentPresetId.CHROME_MOBILE) { return tr('移动', 'Mobile'); }
    if (id === UserAgentPresetId.CHROME_DESKTOP) { return tr('桌面', 'Desktop'); }
    if (id === UserAgentPresetId.SAFARI_IPHONE) { return 'WebKit'; }
    if (id === UserAgentPresetId.SAFARI_MAC) { return tr('桌面', 'Desktop'); }
    if (id === UserAgentPresetId.EDGE_MOBILE) { return tr('移动', 'Mobile'); }
    if (id === UserAgentPresetId.FIREFOX_MOBILE) { return 'Gecko'; }
    if (id === UserAgentPresetId.WECHAT_MOBILE) { return tr('兼容', 'Compat'); }
    return tr('高级', 'Advanced');
  }

  public static getPresetById(id: UserAgentPresetId): UserAgentPreset {
    const found = UserAgentManager.PRESETS.find((p: UserAgentPreset) => p.id === id) ?? UserAgentManager.PRESETS[0];
    return {
      id: found.id,
      name: UserAgentManager.getPresetName(found.id),
      tag: UserAgentManager.getPresetTag(found.id),
      userAgent: found.id === UserAgentPresetId.HARMONY_NATIVE
        ? UserAgentManager.getHarmonyNativeUa()
        : (found.id === UserAgentPresetId.HARMONY_COMPAT ? UserAgentManager.getHarmonyCompatUa() : found.userAgent)
    };
  }

  public static getPresets(): UserAgentPreset[] {
    const out: UserAgentPreset[] = [];
    for (let i = 0; i < UserAgentManager.PRESETS.length; i++) {
      out.push(UserAgentManager.getPresetById(UserAgentManager.PRESETS[i].id));
    }
    return out;
  }

  public static resolveUserAgent(
    presetId: UserAgentPresetId,
    customUa: string,
    tabDesktopOverride: boolean
  ): string {
    if (tabDesktopOverride) {
      return UserAgentManager.isWebKitPreset(presetId) ? UserAgentManager.SAFARI_MAC_UA : UserAgentManager.CHROME_DESKTOP_UA;
    }
    if (presetId === UserAgentPresetId.CUSTOM) {
      const trimmed = UserAgentManager.sanitizeUserAgent(customUa);
      return trimmed.length > 0 ? trimmed : UserAgentManager.getHarmonyNativeUa();
    }
    if (presetId === UserAgentPresetId.HARMONY_NATIVE) {
      return UserAgentManager.getHarmonyNativeUa();
    }
    if (presetId === UserAgentPresetId.HARMONY_COMPAT) {
      return UserAgentManager.getHarmonyCompatUa();
    }
    return UserAgentManager.getPresetById(presetId).userAgent;
  }

  public static getUserAgent(isDesktopMode: boolean): string {
    return UserAgentManager.resolveUserAgent(UserAgentManager.activePresetId, UserAgentManager.customUserAgent, isDesktopMode);
  }

  public static getActiveDisplayName(isDesktopOverride: boolean): string {
    if (isDesktopOverride) {
      return UserAgentManager.isWebKitPreset(UserAgentManager.activePresetId)
        ? UserAgentManager.getPresetName(UserAgentPresetId.SAFARI_MAC)
        : UserAgentManager.getPresetName(UserAgentPresetId.CHROME_DESKTOP);
    }
    return UserAgentManager.getPresetName(UserAgentManager.activePresetId);
  }

  public static applyGlobalChromeUserAgent(): void {
    const nextUa = UserAgentManager.resolveUserAgent(UserAgentManager.activePresetId, UserAgentManager.customUserAgent, false);
    if (nextUa === UserAgentManager.lastAppliedGlobalUa) { return; }
    try {
      webview.WebviewController.setAppCustomUserAgent(nextUa);
      UserAgentManager.lastAppliedGlobalUa = nextUa;
    } catch (_e) {}
  }

  public static applyToController(controller: webview.WebviewController, isDesktopMode: boolean): void {
    try { controller.setCustomUserAgent(UserAgentManager.getUserAgent(isDesktopMode)); } catch (_e) {}
  }
}
