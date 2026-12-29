import { i18n } from '@kit.LocalizationKit';

/**
 * Lightweight zero-dependency runtime bilingual helper (Simplified/Traditional Chinese vs English).
 * Follows system language dynamically via EntryAbility.onCreate / onConfigurationUpdate and AppStorage('appIsZh').
 */
export class I18n {
  private static zhLocale: boolean = false;
  private static mainlandChinaLocale: boolean = false;
  private static initialized: boolean = false;

  private static detectFromString(raw: string | undefined): boolean | null {
    if (!raw || raw.length === 0) { return null; }
    const lower = raw.trim().toLowerCase();
    if (lower.length === 0 || lower === 'default' || lower === 'und') { return null; }
    if (!/^[a-z]{2,3}([-_]|$)/.test(lower)) { return null; }
    return lower.startsWith('zh') || lower.indexOf('hans') >= 0 || lower.indexOf('hant') >= 0;
  }

  private static readSystemRegion(): string {
    try {
      const region = i18n.System.getSystemRegion();
      return region ? region.trim().toUpperCase() : '';
    } catch (_e) {
      return '';
    }
  }

  private static resolveLanguageTag(hintLang?: string): string {
    if (I18n.detectFromString(hintLang) !== null && hintLang) {
      return hintLang.trim();
    }
    try {
      const pref = i18n.System.getAppPreferredLanguage();
      if (I18n.detectFromString(pref) !== null) { return pref.trim(); }
    } catch (_e) {}
    try {
      const sys = i18n.System.getSystemLanguage();
      if (I18n.detectFromString(sys) !== null) { return sys.trim(); }
    } catch (_e) {}
    return '';
  }

  private static resolveSystemZh(hintLang?: string): boolean {
    const tag = I18n.resolveLanguageTag(hintLang);
    const detected = I18n.detectFromString(tag);
    // Default fallback for unknown/unrecognized locales is English for global store compliance.
    return detected !== null ? detected : false;
  }

  private static resolveMainlandChina(isZh: boolean, hintLang?: string): boolean {
    if (!isZh) { return false; }
    const lower = I18n.resolveLanguageTag(hintLang).toLowerCase();
    if (lower.indexOf('hant') >= 0 || /(?:^|[-_])(hk|mo|tw|sg|my)(?:$|[-_])/.test(lower)) {
      return false;
    }
    const region = I18n.readSystemRegion();
    if (region.length > 0 && region !== 'CN') {
      return false;
    }
    return true;
  }

  public static init(hintLang?: string): boolean {
    I18n.zhLocale = I18n.resolveSystemZh(hintLang);
    I18n.mainlandChinaLocale = I18n.resolveMainlandChina(I18n.zhLocale, hintLang);
    I18n.initialized = true;
    try {
      AppStorage.setOrCreate<boolean>('appIsZh', I18n.zhLocale);
      AppStorage.setOrCreate<boolean>('appIsMainlandCn', I18n.mainlandChinaLocale);
    } catch (_e) {}
    return I18n.zhLocale;
  }

  public static updateFromLanguage(hintLang?: string): boolean {
    const next = I18n.resolveSystemZh(hintLang);
    const nextMainland = I18n.resolveMainlandChina(next, hintLang);
    I18n.zhLocale = next;
    I18n.mainlandChinaLocale = nextMainland;
    I18n.initialized = true;
    try {
      AppStorage.setOrCreate<boolean>('appIsZh', next);
      AppStorage.setOrCreate<boolean>('appIsMainlandCn', nextMainland);
    } catch (_e) {}
    return next;
  }

  public static isZh(): boolean {
    if (!I18n.initialized) {
      I18n.init();
    }
    return I18n.zhLocale;
  }

  /**
   * True only for Simplified Chinese in Mainland China; false for English, other global locales,
   * and Traditional Chinese / overseas regions (HK, MO, TW, SG, etc.) so overseas users get global defaults.
   */
  public static isMainlandChina(): boolean {
    if (!I18n.initialized) {
      I18n.init();
    }
    return I18n.mainlandChinaLocale;
  }

  public static setLocaleForTest(lang: 'zh' | 'en' | 'zh-hant'): void {
    I18n.zhLocale = lang !== 'en';
    I18n.mainlandChinaLocale = lang === 'zh';
    I18n.initialized = true;
    try {
      AppStorage.setOrCreate<boolean>('appIsZh', I18n.zhLocale);
      AppStorage.setOrCreate<boolean>('appIsMainlandCn', I18n.mainlandChinaLocale);
    } catch (_e) {}
  }
}

export function tr(zh: string, en: string): string {
  return I18n.isZh() ? zh : en;
}

export function trLang(isZh: boolean, zh: string, en: string): string {
  return isZh ? zh : en;
}
