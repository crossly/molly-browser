import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { fileIo } from '@kit.CoreFileKit';
import { getDefaultShortcuts, QuickShortcut, SearchEngineId } from '../model/BrowserTypes';
import { UrlHelper } from '../engine/UrlHelper';
import { StorageService } from './StorageService';

const LEGACY_SHORTCUTS_STORE_NAME = 'molly_shortcuts_store';
const KEY_SHORTCUTS = 'shortcuts_v1';
const KEY_SHORTCUTS_MIGRATED = 'shortcuts_migrated_v1';
const MAX_SHORTCUTS = 24;

export class ShortcutService {
  private static idCounter: number = 0;
  private static pendingMigrationCtx: common.Context | null = null;

  public static initSync(context: common.Context): void {
    StorageService.initSync(context);
    const store = StorageService.getStore();
    if (!store.isReady() || store.readString(KEY_SHORTCUTS_MIGRATED) === '1' || store.readString(KEY_SHORTCUTS).length > 0) {
      ShortcutService.pendingMigrationCtx = null;
      return;
    }
    // Check whether a legacy molly_shortcuts_store file exists without opening a second Preferences XML on cold start.
    let hasLegacyFile = false;
    try {
      const prefDir = context.preferencesDir || '';
      if (prefDir.length > 0) {
        hasLegacyFile = fileIo.accessSync(`${prefDir}/${LEGACY_SHORTCUTS_STORE_NAME}`);
      }
    } catch (_e) {
      hasLegacyFile = false;
    }
    if (hasLegacyFile) {
      ShortcutService.pendingMigrationCtx = context;
    } else {
      ShortcutService.pendingMigrationCtx = null;
      store.writeLazyJson(KEY_SHORTCUTS_MIGRATED, () => '1');
    }
  }

  public static detachContext(): void {
    ShortcutService.pendingMigrationCtx = null;
  }

  public static flushNow(): void { StorageService.flushNow(); }

  private static migrateLegacyIfNeeded(): void {
    const ctx = ShortcutService.pendingMigrationCtx;
    if (ctx === null) { return; }
    ShortcutService.pendingMigrationCtx = null;
    const store = StorageService.getStore();
    if (!store.isReady()) { return; }
    try {
      if (store.readString(KEY_SHORTCUTS).length === 0) {
        const legacy = preferences.getPreferencesSync(ctx, { name: LEGACY_SHORTCUTS_STORE_NAME });
        const raw = legacy.getSync(KEY_SHORTCUTS, '') as string;
        if (raw.length > 0) {
          store.writeImmediate(KEY_SHORTCUTS, raw);
        }
      }
    } catch (_e) {}
    store.writeLazyJson(KEY_SHORTCUTS_MIGRATED, () => '1');
  }

  public static loadShortcuts(): QuickShortcut[] {
    ShortcutService.migrateLegacyIfNeeded();
    const parsed = StorageService.getStore().readJson<QuickShortcut[]>(KEY_SHORTCUTS);
    if (!Array.isArray(parsed)) return ShortcutService.cloneList(getDefaultShortcuts());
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
  }

  private static saveShortcuts(list: QuickShortcut[]): void {
    const snap = list.length > MAX_SHORTCUTS ? list.slice(0, MAX_SHORTCUTS) : list.slice();
    const store = StorageService.getStore();
    store.writeLazyJson(KEY_SHORTCUTS, () => JSON.stringify(snap));
    if (store.readString(KEY_SHORTCUTS_MIGRATED) !== '1') {
      store.writeLazyJson(KEY_SHORTCUTS_MIGRATED, () => '1');
    }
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

  private static build(id: string, title: string, url: string): QuickShortcut {
    return { id: id, title: title, url: url, monogram: UrlHelper.getMonogram(title, url), accentColor: UrlHelper.getAccentForHost(url) };
  }
  private static pick(v: string): string | null { return typeof v === 'string' && v.trim().length > 0 ? v.trim() : null; }
  private static normalizeUrl(raw: string): string {
    const t = raw.trim();
    return t.length === 0 ? '' : ((t.startsWith('https://') || t.startsWith('http://')) ? t : (UrlHelper.looksLikeUrl(t) ? UrlHelper.resolveInput(t, SearchEngineId.BING) : `https://${t}`));
  }
  public static canonicalKey(url: string): string { let k = url.trim().toLowerCase(); while (k.endsWith('/')) k = k.substring(0, k.length - 1); return k; }
  private static nextId(): string { return `sc_custom_${Date.now()}_${++ShortcutService.idCounter}`; }
  private static clone(i: QuickShortcut): QuickShortcut { return { id: i.id, title: i.title, url: i.url, monogram: i.monogram, accentColor: i.accentColor }; }
  private static cloneList(list: QuickShortcut[]): QuickShortcut[] { return list.map((it: QuickShortcut): QuickShortcut => ShortcutService.clone(it)); }
}
