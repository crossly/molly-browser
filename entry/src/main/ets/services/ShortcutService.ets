import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { DEFAULT_SHORTCUTS, QuickShortcut, SearchEngineId } from '../model/BrowserTypes';
import { UrlHelper } from '../engine/UrlHelper';

const SHORTCUTS_STORE_NAME = 'molly_shortcuts_store';
const KEY_SHORTCUTS = 'shortcuts_v1';
const MAX_SHORTCUTS = 24;
const FLUSH_DEBOUNCE_MS = 180;

export class ShortcutService {
  private static pref: preferences.Preferences | null = null;
  private static idCounter: number = 0;
  private static flushTimer: number = -1;

  public static initSync(context: common.Context): void {
    if (ShortcutService.pref !== null) return;
    try { ShortcutService.pref = preferences.getPreferencesSync(context, { name: SHORTCUTS_STORE_NAME }); } catch (_err) { ShortcutService.pref = null; }
  }
  public static async init(context: common.Context): Promise<void> {
    if (ShortcutService.pref !== null) return;
    try { ShortcutService.pref = await preferences.getPreferences(context, SHORTCUTS_STORE_NAME); } catch (_err) { ShortcutService.pref = null; }
  }
  public static loadShortcuts(): QuickShortcut[] {
    if (ShortcutService.pref === null) return ShortcutService.cloneList(DEFAULT_SHORTCUTS);
    try {
      const raw = ShortcutService.pref.getSync(KEY_SHORTCUTS, '') as string;
      const parsed = raw && raw.length > 0 ? JSON.parse(raw) as QuickShortcut[] : null;
      if (!Array.isArray(parsed)) return ShortcutService.cloneList(DEFAULT_SHORTCUTS);
      const out: QuickShortcut[] = [];
      for (let i = 0; i < parsed.length && out.length < MAX_SHORTCUTS; i++) {
        const it = parsed[i];
        if (!it || typeof it.url !== 'string' || it.url.trim().length === 0) continue;
        const url = it.url.trim(); const title = ShortcutService.pick(it.title) ?? UrlHelper.formatDisplayHost(url);
        out.push({ id: ShortcutService.pick(it.id) ?? ShortcutService.nextId(), title: title, url: url,
          monogram: ShortcutService.pick(it.monogram) ?? UrlHelper.getMonogram(title, url),
          accentColor: ShortcutService.pick(it.accentColor) ?? UrlHelper.getAccentForHost(url) });
      }
      return out;
    } catch (_err) { return ShortcutService.cloneList(DEFAULT_SHORTCUTS); }
  }
  public static saveShortcuts(list: QuickShortcut[]): void {
    if (ShortcutService.pref === null) return;
    try {
      ShortcutService.pref.putSync(KEY_SHORTCUTS, JSON.stringify(list.length > MAX_SHORTCUTS ? list.slice(0, MAX_SHORTCUTS) : list));
      if (ShortcutService.flushTimer !== -1) clearTimeout(ShortcutService.flushTimer);
      ShortcutService.flushTimer = setTimeout(() => {
        ShortcutService.flushTimer = -1;
        if (ShortcutService.pref !== null) ShortcutService.pref.flush().catch(() => {});
      }, FLUSH_DEBOUNCE_MS);
    } catch (_err) {}
  }
  public static addShortcut(list: QuickShortcut[], title: string, url: string): QuickShortcut[] {
    const norm = ShortcutService.normalizeUrl(url);
    if (norm.length === 0) return ShortcutService.cloneList(list);
    const cleanTitle = title.trim().length > 0 ? title.trim() : UrlHelper.formatDisplayHost(norm);
    const key = ShortcutService.canonicalKey(norm); let updated = false;
    const next: QuickShortcut[] = list.map((cur: QuickShortcut): QuickShortcut => {
      if (!updated && ShortcutService.canonicalKey(cur.url) === key) { updated = true; return ShortcutService.build(cur.id, cleanTitle, norm); }
      return ShortcutService.clone(cur);
    });
    if (!updated) {
      if (next.length >= MAX_SHORTCUTS) next.pop();
      next.push(ShortcutService.build(ShortcutService.nextId(), cleanTitle, norm));
    }
    ShortcutService.saveShortcuts(next); return next;
  }
  public static removeShortcut(list: QuickShortcut[], id: string): QuickShortcut[] {
    const next = list.filter((it: QuickShortcut): boolean => it.id !== id).map((it: QuickShortcut): QuickShortcut => ShortcutService.clone(it));
    ShortcutService.saveShortcuts(next); return next;
  }
  public static resetDefaults(): QuickShortcut[] {
    const defaults = ShortcutService.cloneList(DEFAULT_SHORTCUTS); ShortcutService.saveShortcuts(defaults); return defaults;
  }
  private static build(id: string, title: string, url: string): QuickShortcut {
    return { id: id, title: title, url: url, monogram: UrlHelper.getMonogram(title, url), accentColor: UrlHelper.getAccentForHost(url) };
  }
  private static pick(v: string): string | null { return typeof v === 'string' && v.trim().length > 0 ? v.trim() : null; }
  private static normalizeUrl(raw: string): string {
    const t = raw.trim();
    return t.length === 0 ? '' : ((t.startsWith('https://') || t.startsWith('http://')) ? t : (UrlHelper.looksLikeUrl(t) ? UrlHelper.resolveInput(t, SearchEngineId.BING) : `https://${t}`));
  }
  private static canonicalKey(url: string): string { let k = url.trim().toLowerCase(); while (k.endsWith('/')) k = k.substring(0, k.length - 1); return k; }
  private static nextId(): string { return `sc_custom_${Date.now()}_${++ShortcutService.idCounter}`; }
  private static clone(i: QuickShortcut): QuickShortcut { return { id: i.id, title: i.title, url: i.url, monogram: i.monogram, accentColor: i.accentColor }; }
  private static cloneList(list: QuickShortcut[]): QuickShortcut[] { return list.map((it: QuickShortcut): QuickShortcut => ShortcutService.clone(it)); }
}
