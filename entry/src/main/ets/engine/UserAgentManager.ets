import { webview } from '@kit.ArkWeb';
import { UserAgentPresetId } from '../model/BrowserTypes';
import { AppVersion } from '../model/AppVersion';

export interface UserAgentPreset {
  id: UserAgentPresetId;
  name: string;
  shortLabel: string;
  tag: string;
  isDesktop: boolean;
  userAgent: string;
}

export class UserAgentManager {
  public static readonly CHROME_VERSION: string = '134.0.6998.135';
  public static readonly CHROME_MOBILE_UA: string =
    `Mozilla/5.0 (Linux; Android 14; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.6998.135 Mobile Safari/537.36 ${AppVersion.UA_TOKEN}`;
  public static readonly CHROME_DESKTOP_UA: string =
    `Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.6998.135 Safari/537.36 ${AppVersion.UA_TOKEN}`;
  public static readonly SAFARI_IPHONE_UA: string =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_3 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Mobile/15E148 Safari/604.1';
  public static readonly SAFARI_MAC_UA: string =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15';
  public static readonly EDGE_MOBILE_UA: string =
    'Mozilla/5.0 (Linux; Android 14; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.6998.135 Mobile Safari/537.36 EdgA/134.0.3124.72';
  public static readonly FIREFOX_MOBILE_UA: string =
    'Mozilla/5.0 (Android 14; Mobile; rv:136.0) Gecko/136.0 Firefox/136.0';
  public static readonly WECHAT_MOBILE_UA: string =
    'Mozilla/5.0 (Linux; Android 14; K) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/134.0.6998.135 Mobile Safari/537.36 MicroMessenger/8.0.56.2800 NetType/WIFI Language/zh_CN';
  public static readonly HARMONY_NATIVE_UA: string =
    'Mozilla/5.0 (Phone; OpenHarmony 5.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/132.0.0.0 Safari/537.36 ArkWeb/5.0.0.1 Mobile';

  // Neutral store-compliant display names with authentic UA strings underneath
  public static readonly PRESETS: UserAgentPreset[] = [
    { id: UserAgentPresetId.CHROME_MOBILE, name: '标准移动模式', shortLabel: '标准移动', tag: '默认', isDesktop: false, userAgent: UserAgentManager.CHROME_MOBILE_UA },
    { id: UserAgentPresetId.CHROME_DESKTOP, name: '桌面电脑模式', shortLabel: '桌面版', tag: '桌面', isDesktop: true, userAgent: UserAgentManager.CHROME_DESKTOP_UA },
    { id: UserAgentPresetId.SAFARI_IPHONE, name: '移动兼容 A', shortLabel: '移动 A', tag: 'WebKit', isDesktop: false, userAgent: UserAgentManager.SAFARI_IPHONE_UA },
    { id: UserAgentPresetId.SAFARI_MAC, name: '桌面兼容 B', shortLabel: '桌面 B', tag: '桌面', isDesktop: true, userAgent: UserAgentManager.SAFARI_MAC_UA },
    { id: UserAgentPresetId.EDGE_MOBILE, name: '移动兼容 C', shortLabel: '移动 C', tag: '移动', isDesktop: false, userAgent: UserAgentManager.EDGE_MOBILE_UA },
    { id: UserAgentPresetId.FIREFOX_MOBILE, name: '移动兼容 D', shortLabel: '移动 D', tag: 'Gecko', isDesktop: false, userAgent: UserAgentManager.FIREFOX_MOBILE_UA },
    { id: UserAgentPresetId.WECHAT_MOBILE, name: '内置兼容模式', shortLabel: '内置兼容', tag: '兼容', isDesktop: false, userAgent: UserAgentManager.WECHAT_MOBILE_UA },
    { id: UserAgentPresetId.HARMONY_NATIVE, name: '鸿蒙原生模式', shortLabel: 'ArkWeb', tag: '原生', isDesktop: false, userAgent: UserAgentManager.HARMONY_NATIVE_UA },
    { id: UserAgentPresetId.CUSTOM, name: '自定义标识', shortLabel: '自定义', tag: '高级', isDesktop: false, userAgent: '' }
  ];

  private static activePresetId: UserAgentPresetId = UserAgentPresetId.CHROME_MOBILE;
  private static customUserAgent: string = '';

  private static isWebKitPreset(id: UserAgentPresetId): boolean {
    return id === UserAgentPresetId.SAFARI_IPHONE || id === UserAgentPresetId.SAFARI_MAC;
  }

  public static setGlobalPreset(presetId: UserAgentPresetId, customUa: string): void {
    UserAgentManager.activePresetId = presetId;
    UserAgentManager.customUserAgent = customUa.trim();
    UserAgentManager.applyGlobalChromeUserAgent();
  }

  public static getActivePresetId(): UserAgentPresetId { return UserAgentManager.activePresetId; }

  public static getPresetById(id: UserAgentPresetId): UserAgentPreset {
    return UserAgentManager.PRESETS.find((p: UserAgentPreset) => p.id === id) ?? UserAgentManager.PRESETS[0];
  }

  public static resolveUserAgent(presetId: UserAgentPresetId, customUa: string, tabDesktopOverride: boolean): string {
    if (tabDesktopOverride) {
      return UserAgentManager.isWebKitPreset(presetId) ? UserAgentManager.SAFARI_MAC_UA : UserAgentManager.CHROME_DESKTOP_UA;
    }
    if (presetId === UserAgentPresetId.CUSTOM) {
      const trimmed = customUa.trim();
      return trimmed.length > 0 ? trimmed : UserAgentManager.CHROME_MOBILE_UA;
    }
    return UserAgentManager.getPresetById(presetId).userAgent;
  }

  public static getUserAgent(isDesktopMode: boolean): string {
    return UserAgentManager.resolveUserAgent(UserAgentManager.activePresetId, UserAgentManager.customUserAgent, isDesktopMode);
  }

  public static getActiveDisplayName(isDesktopOverride: boolean): string {
    if (isDesktopOverride) {
      return UserAgentManager.isWebKitPreset(UserAgentManager.activePresetId) ? '桌面兼容 B' : '桌面电脑模式';
    }
    return UserAgentManager.getPresetById(UserAgentManager.activePresetId).name;
  }

  public static applyGlobalChromeUserAgent(): void {
    try {
      webview.WebviewController.setAppCustomUserAgent(
        UserAgentManager.resolveUserAgent(UserAgentManager.activePresetId, UserAgentManager.customUserAgent, false)
      );
    } catch (_e) {}
  }

  public static applyToController(controller: webview.WebviewController, isDesktopMode: boolean): void {
    try { controller.setCustomUserAgent(UserAgentManager.getUserAgent(isDesktopMode)); } catch (_e) {}
  }
}
