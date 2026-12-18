import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { BookmarkItem } from '../model/BrowserTypes';
import { UrlHelper } from '../engine/UrlHelper';

export interface ParsedBookmark {
  title: string;
  url: string;
  createdAt: number;
  folder: string;
}

export interface BookmarkMergeResult {
  merged: BookmarkItem[];
  addedCount: number;
  skippedCount: number;
}

export interface BookmarkExportResult {
  status: 'ok' | 'cancelled' | 'error';
  count: number;
  fileName: string;
  message: string;
}

export interface BookmarkImportResult {
  status: 'ok' | 'cancelled' | 'error';
  items: ParsedBookmark[];
  message: string;
}

interface ChromeJsonNode {
  type?: string;
  name?: string;
  url?: string;
  date_added?: string;
  children?: ChromeJsonNode[];
}

interface ChromeJsonRoot {
  roots?: Record<string, ChromeJsonNode>;
}

const MAX_IMPORT_BYTES: number = 16 * 1024 * 1024;
const MAX_IMPORT_ITEMS: number = 5000;
const CHROME_EPOCH_OFFSET_US: number = 11644473600000000;

export class BookmarkPortabilityService {
  public static defaultExportFileName(nowMs: number = Date.now()): string {
    const d = new Date(nowMs);
    const y = d.getFullYear();
    const m = `${d.getMonth() + 1}`.padStart(2, '0');
    const day = `${d.getDate()}`.padStart(2, '0');
    return `bookmarks_${y}_${m}_${day}.html`;
  }

  public static escapeHtml(raw: string): string {
    return raw
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  public static unescapeHtml(raw: string): string {
    if (raw.indexOf('&') < 0) { return raw; }
    return raw.replace(/&(#x[0-9a-fA-F]+|#\d+|amp|lt|gt|quot|apos|nbsp);/g, (_m: string, ent: string): string => {
      if (ent === 'amp') { return '&'; }
      if (ent === 'lt') { return '<'; }
      if (ent === 'gt') { return '>'; }
      if (ent === 'quot') { return '"'; }
      if (ent === 'apos') { return '\''; }
      if (ent === 'nbsp') { return ' '; }
      if (ent.startsWith('#x') || ent.startsWith('#X')) {
        const cp = parseInt(ent.substring(2), 16);
        return Number.isFinite(cp) && cp > 0 && cp <= 0x10FFFF ? String.fromCodePoint(cp) : '';
      }
      if (ent.startsWith('#')) {
        const cp = parseInt(ent.substring(1), 10);
        return Number.isFinite(cp) && cp > 0 && cp <= 0x10FFFF ? String.fromCodePoint(cp) : '';
      }
      return '';
    });
  }

  public static normalizeDedupKey(url: string): string {
    const trimmed = url.trim();
    const schemeEnd = trimmed.indexOf('://');
    if (schemeEnd <= 0) { return trimmed.toLowerCase(); }
    const scheme = trimmed.substring(0, schemeEnd).toLowerCase();
    const rest = trimmed.substring(schemeEnd + 3);
    const slashIdx = rest.indexOf('/');
    if (slashIdx < 0) { return `${scheme}://${rest.toLowerCase()}`; }
    const host = rest.substring(0, slashIdx).toLowerCase();
    const path = rest.substring(slashIdx);
    return path === '/' ? `${scheme}://${host}` : `${scheme}://${host}${path}`;
  }

  private static isValidHttpUrl(url: string): boolean {
    const lower = url.trim().toLowerCase();
    return (lower.startsWith('http://') || lower.startsWith('https://')) && lower.length > 10;
  }

  private static toUnixSeconds(ms: number, fallbackSec: number): number {
    if (!Number.isFinite(ms) || ms <= 0) { return fallbackSec; }
    return Math.floor(ms / 1000);
  }

  /**
   * Exports bookmarks to Chrome / Edge / Firefox / Safari standard
   * Netscape Bookmark File Format 1 (UTF-8 HTML).
   */
  public static serializeToNetscapeHtml(bookmarks: BookmarkItem[], nowMs: number = Date.now()): string {
    const nowSec = Math.floor(nowMs / 1000);
    const lines: string[] = [
      '<!DOCTYPE NETSCAPE-Bookmark-file-1>',
      '<!-- This is an automatically generated file.',
      '     It will be read and overwritten.',
      '     DO NOT EDIT! -->',
      '<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">',
      '<TITLE>Bookmarks</TITLE>',
      '<H1>Bookmarks</H1>',
      '<DL><p>',
      `    <DT><H3 ADD_DATE="${nowSec}" LAST_MODIFIED="${nowSec}" PERSONAL_TOOLBAR_FOLDER="true">书签栏</H3>`,
      '    <DL><p>'
    ];

    const rootItems: BookmarkItem[] = [];
    const folderOrder: string[] = [];
    const folderMap: Map<string, BookmarkItem[]> = new Map<string, BookmarkItem[]>();

    for (let i = 0; i < bookmarks.length; i++) {
      const bm = bookmarks[i];
      if (!BookmarkPortabilityService.isValidHttpUrl(bm.url)) { continue; }
      const folder = (bm.folder || '').trim();
      if (folder.length === 0 || folder === '书签栏' || folder === 'Bookmarks bar' || folder === 'Bookmarks Bar') {
        rootItems.push(bm);
      } else {
        let bucket = folderMap.get(folder);
        if (!bucket) {
          bucket = [];
          folderMap.set(folder, bucket);
          folderOrder.push(folder);
        }
        bucket.push(bm);
      }
    }

    for (let i = 0; i < rootItems.length; i++) {
      const bm = rootItems[i];
      const title = BookmarkPortabilityService.escapeHtml(UrlHelper.displayTitle(bm.title, bm.url, bm.url));
      const href = BookmarkPortabilityService.escapeHtml(bm.url.trim());
      const addDate = BookmarkPortabilityService.toUnixSeconds(bm.createdAt, nowSec);
      lines.push(`        <DT><A HREF="${href}" ADD_DATE="${addDate}">${title}</A>`);
    }

    for (let f = 0; f < folderOrder.length; f++) {
      const folderName = folderOrder[f];
      const items = folderMap.get(folderName) || [];
      if (items.length === 0) { continue; }
      lines.push(`        <DT><H3 ADD_DATE="${nowSec}" LAST_MODIFIED="${nowSec}">${BookmarkPortabilityService.escapeHtml(folderName)}</H3>`);
      lines.push('        <DL><p>');
      for (let i = 0; i < items.length; i++) {
        const bm = items[i];
        const title = BookmarkPortabilityService.escapeHtml(UrlHelper.displayTitle(bm.title, bm.url, bm.url));
        const href = BookmarkPortabilityService.escapeHtml(bm.url.trim());
        const addDate = BookmarkPortabilityService.toUnixSeconds(bm.createdAt, nowSec);
        lines.push(`            <DT><A HREF="${href}" ADD_DATE="${addDate}">${title}</A>`);
      }
      lines.push('        </DL><p>');
    }

    lines.push('    </DL><p>');
    lines.push('</DL><p>');
    return lines.join('\n') + '\n';
  }

  /**
   * Parses bookmarks from Chrome/Edge/Firefox/Safari Netscape HTML,
   * Chromium JSON Bookmarks file, or Molly JSON bookmark array.
   * Uses a linear O(N) tag scanner to avoid regex backtracking on multi-KB ICON attributes.
   */
  public static parseBookmarks(rawContent: string, nowMs: number = Date.now()): ParsedBookmark[] {
    if (!rawContent || rawContent.length === 0) { return []; }
    const content = rawContent.charCodeAt(0) === 0xFEFF ? rawContent.substring(1) : rawContent;
    const trimmed = content.trim();
    if (trimmed.length === 0) { return []; }
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      const jsonItems = BookmarkPortabilityService.parseJsonBookmarks(trimmed, nowMs);
      if (jsonItems.length > 0) { return jsonItems; }
    }
    return BookmarkPortabilityService.parseNetscapeHtml(content, nowMs);
  }

  private static parseJsonBookmarks(raw: string, nowMs: number): ParsedBookmark[] {
    try {
      const parsed: Object = JSON.parse(raw) as Object;
      const out: ParsedBookmark[] = [];
      if (Array.isArray(parsed)) {
        const arr = parsed as BookmarkItem[];
        for (let i = 0; i < arr.length && out.length < MAX_IMPORT_ITEMS; i++) {
          const it = arr[i];
          if (it && typeof it.url === 'string' && BookmarkPortabilityService.isValidHttpUrl(it.url)) {
            const url = it.url.trim();
            const title = typeof it.title === 'string' && it.title.trim().length > 0 ? it.title.trim() : UrlHelper.displayTitle('', url, url);
            const ts = typeof it.createdAt === 'number' && it.createdAt > 0 ? it.createdAt : nowMs;
            out.push({ title, url, createdAt: ts, folder: typeof it.folder === 'string' ? it.folder.trim() : '' });
          }
        }
        return out;
      }
      const chromeRoot = parsed as ChromeJsonRoot;
      if (chromeRoot.roots) {
        const keys = Object.keys(chromeRoot.roots);
        for (let i = 0; i < keys.length && out.length < MAX_IMPORT_ITEMS; i++) {
          BookmarkPortabilityService.walkChromeJsonNode(chromeRoot.roots[keys[i]], '', out, nowMs);
        }
      }
      return out;
    } catch (_e) {
      return [];
    }
  }

  private static walkChromeJsonNode(node: ChromeJsonNode | undefined, currentFolder: string, out: ParsedBookmark[], nowMs: number): void {
    if (!node || out.length >= MAX_IMPORT_ITEMS) { return; }
    if (node.type === 'url' && typeof node.url === 'string' && BookmarkPortabilityService.isValidHttpUrl(node.url)) {
      const url = node.url.trim();
      const title = typeof node.name === 'string' && node.name.trim().length > 0 ? node.name.trim() : UrlHelper.displayTitle('', url, url);
      let createdAt = nowMs;
      if (typeof node.date_added === 'string') {
        const us = Number(node.date_added);
        if (Number.isFinite(us) && us > CHROME_EPOCH_OFFSET_US) {
          createdAt = Math.floor((us - CHROME_EPOCH_OFFSET_US) / 1000);
        }
      }
      out.push({ title, url, createdAt, folder: currentFolder });
      return;
    }
    if (Array.isArray(node.children)) {
      const rawName = typeof node.name === 'string' ? node.name.trim() : '';
      const isRootBar = rawName === 'Bookmarks bar' || rawName === 'Bookmarks Bar' || rawName === 'Other bookmarks' || rawName === 'Mobile bookmarks' || rawName === '书签栏' || rawName === '其他书签';
      const nextFolder = isRootBar ? '' : (rawName.length > 0 ? rawName : currentFolder);
      for (let i = 0; i < node.children.length && out.length < MAX_IMPORT_ITEMS; i++) {
        BookmarkPortabilityService.walkChromeJsonNode(node.children[i], nextFolder, out, nowMs);
      }
    }
  }

  private static parseNetscapeHtml(html: string, nowMs: number): ParsedBookmark[] {
    const out: ParsedBookmark[] = [];
    const folderStack: string[] = [];
    let pendingFolder: string = '';
    const len = html.length;
    let i = 0;

    while (i < len && out.length < MAX_IMPORT_ITEMS) {
      const lt = html.indexOf('<', i);
      if (lt < 0) { break; }
      if (html.startsWith('<!--', lt)) {
        const endComment = html.indexOf('-->', lt + 4);
        i = endComment < 0 ? len : endComment + 3;
        continue;
      }

      const gt = BookmarkPortabilityService.findTagEnd(html, lt + 1);
      if (gt < 0) { break; }

      const tagInner = html.substring(lt + 1, gt);
      const trimmedTag = tagInner.trim();
      if (trimmedTag.length === 0) { i = gt + 1; continue; }

      const isClosing = trimmedTag.charCodeAt(0) === 47; // '/'
      const nameStart = isClosing ? 1 : 0;
      let nameEnd = nameStart;
      while (nameEnd < trimmedTag.length) {
        const c = trimmedTag.charCodeAt(nameEnd);
        if (c === 32 || c === 9 || c === 10 || c === 13 || c === 47) { break; }
        nameEnd++;
      }
      const tagName = trimmedTag.substring(nameStart, nameEnd).toLowerCase();

      if (tagName === 'dl') {
        if (isClosing) {
          if (folderStack.length > 0) { folderStack.pop(); }
        } else {
          folderStack.push(pendingFolder);
          pendingFolder = '';
        }
        i = gt + 1;
        continue;
      }

      if (!isClosing && tagName === 'h3') {
        const closeIdx = BookmarkPortabilityService.findClosingTag(html, gt + 1, 'h3');
        const rawFolder = closeIdx >= 0 ? html.substring(gt + 1, closeIdx) : '';
        const folderText = BookmarkPortabilityService.unescapeHtml(rawFolder.replace(/<[^>]*>/g, '')).trim();
        const isDefaultBar = folderText === '书签栏' || folderText === 'Bookmarks bar' || folderText === 'Bookmarks Bar' || folderText === 'Bookmarks Menu' || folderText === 'Favorites bar';
        pendingFolder = isDefaultBar ? '' : folderText;
        i = closeIdx >= 0 ? closeIdx + 5 : gt + 1;
        continue;
      }

      if (!isClosing && tagName === 'a') {
        const attrs = trimmedTag.substring(nameEnd);
        const closeIdx = BookmarkPortabilityService.findClosingTag(html, gt + 1, 'a');
        const rawTitle = closeIdx >= 0 ? html.substring(gt + 1, closeIdx) : '';
        const href = BookmarkPortabilityService.unescapeHtml(BookmarkPortabilityService.extractAttr(attrs, 'href')).trim();

        if (BookmarkPortabilityService.isValidHttpUrl(href)) {
          const addDateStr = BookmarkPortabilityService.extractAttr(attrs, 'add_date');
          let createdAt = nowMs;
          if (addDateStr.length > 0) {
            const parsedSec = Number(addDateStr);
            if (Number.isFinite(parsedSec) && parsedSec > 946684800) { // > year 2000
              createdAt = parsedSec > 1e12 ? Math.floor(parsedSec) : Math.floor(parsedSec * 1000);
            }
          }
          const cleanTitle = BookmarkPortabilityService.unescapeHtml(rawTitle.replace(/<[^>]*>/g, '')).trim();
          const title = cleanTitle.length > 0 ? cleanTitle : UrlHelper.displayTitle('', href, href);
          let folder = '';
          for (let f = folderStack.length - 1; f >= 0; f--) {
            if (folderStack[f].length > 0) { folder = folderStack[f]; break; }
          }
          out.push({ title, url: href, createdAt, folder });
        }
        i = closeIdx >= 0 ? closeIdx + 4 : gt + 1;
        continue;
      }

      i = gt + 1;
    }

    return out;
  }

  private static findTagEnd(html: string, start: number): number {
    let quote: number = 0;
    for (let i = start; i < html.length; i++) {
      const c = html.charCodeAt(i);
      if (quote !== 0) {
        if (c === quote) { quote = 0; }
      } else if (c === 34 || c === 39) {
        quote = c;
      } else if (c === 62) { // '>'
        return i;
      }
    }
    return -1;
  }

  private static findClosingTag(html: string, start: number, tagName: string): number {
    const target = `</${tagName}`;
    const tLen = target.length;
    for (let i = start; i <= html.length - tLen; i++) {
      if (html.charCodeAt(i) === 60 && html.charCodeAt(i + 1) === 47) {
        if (html.substring(i, i + tLen).toLowerCase() === target) {
          return i;
        }
      }
    }
    return -1;
  }

  private static extractAttr(attrs: string, nameLower: string): string {
    const len = attrs.length;
    let i = 0;
    while (i < len) {
      while (i < len && attrs.charCodeAt(i) <= 32) { i++; }
      const keyStart = i;
      while (i < len) {
        const c = attrs.charCodeAt(i);
        if (c <= 32 || c === 61) { break; }
        i++;
      }
      const key = attrs.substring(keyStart, i).toLowerCase();
      while (i < len && attrs.charCodeAt(i) <= 32) { i++; }
      if (i >= len || attrs.charCodeAt(i) !== 61) { continue; }
      i++; // skip '='
      while (i < len && attrs.charCodeAt(i) <= 32) { i++; }
      if (i >= len) { break; }

      let val = '';
      const q = attrs.charCodeAt(i);
      if (q === 34 || q === 39) {
        i++;
        const valStart = i;
        while (i < len && attrs.charCodeAt(i) !== q) { i++; }
        val = attrs.substring(valStart, i);
        if (i < len) { i++; }
      } else {
        const valStart = i;
        while (i < len && attrs.charCodeAt(i) > 32) { i++; }
        val = attrs.substring(valStart, i);
      }
      if (key === nameLower) { return val; }
    }
    return '';
  }

  public static mergeImportedBookmarks(existing: BookmarkItem[], incoming: ParsedBookmark[], nowMs: number = Date.now()): BookmarkMergeResult {
    const seen = new Set<string>();
    for (let i = 0; i < existing.length; i++) {
      seen.add(BookmarkPortabilityService.normalizeDedupKey(existing[i].url));
    }
    const added: BookmarkItem[] = [];
    let skippedCount = 0;
    for (let i = 0; i < incoming.length; i++) {
      const it = incoming[i];
      const key = BookmarkPortabilityService.normalizeDedupKey(it.url);
      if (seen.has(key)) {
        skippedCount++;
        continue;
      }
      seen.add(key);
      const item: BookmarkItem = it.folder.length > 0
        ? { id: `bm_imp_${nowMs}_${i}`, title: it.title, url: it.url, createdAt: it.createdAt, folder: it.folder }
        : { id: `bm_imp_${nowMs}_${i}`, title: it.title, url: it.url, createdAt: it.createdAt };
      added.push(item);
    }
    return {
      merged: added.length > 0 ? [...added, ...existing] : existing.slice(),
      addedCount: added.length,
      skippedCount
    };
  }

  public static async exportWithPicker(ctx: common.UIAbilityContext | undefined, bookmarks: BookmarkItem[]): Promise<BookmarkExportResult> {
    if (bookmarks.length === 0) {
      return { status: 'error', count: 0, fileName: '', message: '暂无可导出的书签' };
    }
    const fileName = BookmarkPortabilityService.defaultExportFileName();
    try {
      const docPicker = ctx ? new picker.DocumentViewPicker(ctx) : new picker.DocumentViewPicker();
      const opts = new picker.DocumentSaveOptions();
      opts.newFileNames = [fileName];
      opts.fileSuffixChoices = ['HTML 书签文件|.html'];
      const uris = await docPicker.save(opts);
      if (!uris || uris.length === 0 || !uris[0]) {
        return { status: 'cancelled', count: 0, fileName: '', message: '' };
      }
      const html = BookmarkPortabilityService.serializeToNetscapeHtml(bookmarks);
      const encoder = new util.TextEncoder();
      const bytes = encoder.encodeInto(html);
      const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, bytes.buffer, { length: bytes.byteLength });
      } finally {
        try { fileIo.closeSync(file); } catch (_ce) {}
      }
      return { status: 'ok', count: bookmarks.length, fileName, message: '' };
    } catch (_e) {
      return { status: 'error', count: 0, fileName: '', message: '导出失败，请检查文件保存权限' };
    }
  }

  public static async importWithPicker(ctx: common.UIAbilityContext | undefined): Promise<BookmarkImportResult> {
    try {
      const docPicker = ctx ? new picker.DocumentViewPicker(ctx) : new picker.DocumentViewPicker();
      const opts = new picker.DocumentSelectOptions();
      opts.maxSelectNumber = 1;
      opts.fileSuffixFilters = ['书签文件 (.html, .htm, .json)|.html,.htm,.json', 'HTML 文件|.html,.htm'];
      const uris = await docPicker.select(opts);
      if (!uris || uris.length === 0 || !uris[0]) {
        return { status: 'cancelled', items: [], message: '' };
      }
      const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_ONLY);
      let content = '';
      try {
        const stat = fileIo.statSync(file.fd);
        if (stat.size <= 0) {
          return { status: 'error', items: [], message: '所选文件为空' };
        }
        if (stat.size > MAX_IMPORT_BYTES) {
          return { status: 'error', items: [], message: '书签文件过大（超过 16 MB）' };
        }
        const buf = new ArrayBuffer(stat.size);
        const readLen = fileIo.readSync(file.fd, buf);
        const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
        content = decoder.decodeToString(new Uint8Array(buf, 0, readLen));
      } finally {
        try { fileIo.closeSync(file); } catch (_ce) {}
      }
      const items = BookmarkPortabilityService.parseBookmarks(content);
      if (items.length === 0) {
        return { status: 'error', items: [], message: '未识别到有效书签，请选择 Chrome / 通用 HTML 书签文件' };
      }
      return { status: 'ok', items, message: '' };
    } catch (_e) {
      return { status: 'error', items: [], message: '读取书签文件失败' };
    }
  }
}
