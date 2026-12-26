import { i18n } from '@kit.LocalizationKit';

/**
 * Lightweight zero-dependency runtime bilingual helper (Simplified/Traditional Chinese vs English).
 * Follows system language dynamically via EntryAbility.onCreate / onConfigurationUpdate and AppStorage('appIsZh').
 */
export class I18n {
  private static zhLocale: boolean = true;
  private static initialized: boolean = false;

  private static detectFromString(raw: string | undefined): boolean | null {
    if (!raw || raw.length === 0) { return null; }
    const lower = raw.trim().toLowerCase();
    if (lower.length === 0 || lower === 'default' || lower === 'und') { return null; }
    if (!/^[a-z]{2,3}([-_]|$)/.test(lower)) { return null; }
    return lower.startsWith('zh') || lower.indexOf('hans') >= 0 || lower.indexOf('hant') >= 0;
  }

  private static resolveSystemZh(hintLang?: string): boolean {
    const fromHint = I18n.detectFromString(hintLang);
    if (fromHint !== null) { return fromHint; }
    try {
      const pref = i18n.System.getAppPreferredLanguage();
      const fromPref = I18n.detectFromString(pref);
      if (fromPref !== null) { return fromPref; }
    } catch (_e) {}
    try {
      const sys = i18n.System.getSystemLanguage();
      const fromSys = I18n.detectFromString(sys);
      if (fromSys !== null) { return fromSys; }
    } catch (_e) {}
    return true;
  }

  public static init(hintLang?: string): boolean {
    I18n.zhLocale = I18n.resolveSystemZh(hintLang);
    I18n.initialized = true;
    try { AppStorage.setOrCreate<boolean>('appIsZh', I18n.zhLocale); } catch (_e) {}
    return I18n.zhLocale;
  }

  public static updateFromLanguage(hintLang?: string): boolean {
    const next = I18n.resolveSystemZh(hintLang);
    I18n.zhLocale = next;
    I18n.initialized = true;
    try { AppStorage.setOrCreate<boolean>('appIsZh', next); } catch (_e) {}
    return next;
  }

  public static isZh(): boolean {
    if (!I18n.initialized) {
      I18n.init();
    }
    return I18n.zhLocale;
  }

  public static setLocaleForTest(lang: 'zh' | 'en'): void {
    I18n.zhLocale = lang === 'zh';
    I18n.initialized = true;
    try { AppStorage.setOrCreate<boolean>('appIsZh', I18n.zhLocale); } catch (_e) {}
  }
}

export function tr(zh: string, en: string): string {
  return I18n.isZh() ? zh : en;
}

export function trLang(isZh: boolean, zh: string, en: string): string {
  return isZh ? zh : en;
}
