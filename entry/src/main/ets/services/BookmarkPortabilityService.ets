import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { BookmarkItem } from '../model/BrowserTypes';
import { UrlHelper } from '../engine/UrlHelper';
import { tr } from '../theme/I18n';

export interface ParsedBookmark {
  title: string;
  url: string;
  createdAt: number;
  folder: string;
}

export interface BookmarkFolderSummary {
  name: string;
  path: string;
  bookmarkCount: number;
  subfolderCount: number;
}

export interface FolderViewContents {
  folders: BookmarkFolderSummary[];
  bookmarks: BookmarkItem[];
}

export interface BookmarkMergeResult {
  merged: BookmarkItem[];
  addedCount: number;
  updatedFolderCount: number;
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

interface ChromiumBookmarkNode {
  type?: string;
  name?: string;
  url?: string;
  date_added?: string;
  children?: ChromiumBookmarkNode[];
}

interface ChromiumBookmarkRoot {
  roots?: Record<string, ChromiumBookmarkNode>;
}

interface ExportFolderNode {
  name: string;
  items: BookmarkItem[];
  childOrder: string[];
  children: Map<string, ExportFolderNode>;
}

const MAX_IMPORT_BYTES: number = 16 * 1024 * 1024;
const MAX_IMPORT_ITEMS: number = 5000;
const WEBKIT_EPOCH_OFFSET_US: number = 11644473600000000;

export class BookmarkPortabilityService {
  public static defaultExportFileName(nowMs: number = Date.now()): string {
    const d = new Date(nowMs);
    const y = d.getFullYear();
    const m = `${d.getMonth() + 1}`.padStart(2, '0');
    const day = `${d.getDate()}`.padStart(2, '0');
    return `bookmarks_${y}_${m}_${day}.html`;
  }

  public static isRootContainerFolder(rawName: string): boolean {
    const lower = rawName.trim().toLowerCase();
    return lower.length === 0 ||
      lower === '书签栏' ||
      lower === '其他书签' ||
      lower === '移动设备书签' ||
      lower === 'bookmarks bar' ||
      lower === 'bookmarks menu' ||
      lower === 'favorites bar' ||
      lower === 'other bookmarks' ||
      lower === 'mobile bookmarks';
  }

  public static sanitizeFolderSegment(raw: string): string {
    return raw.trim().replace(/\//g, '／').replace(/[\r\n\t]+/g, ' ').trim();
  }

  public static folderSegments(rawPath: string | undefined): string[] {
    if (!rawPath || rawPath.length === 0) { return []; }
    const parts = rawPath.split('/');
    const segs: string[] = [];
    for (let i = 0; i < parts.length; i++) {
      const seg = parts[i].trim();
      if (seg.length === 0 || BookmarkPortabilityService.isRootContainerFolder(seg)) { continue; }
      segs.push(seg);
    }
    return segs;
  }

  public static normalizeFolderPath(rawPath: string | undefined): string {
    const segs = BookmarkPortabilityService.folderSegments(rawPath);
    return segs.length > 0 ? segs.join('/') : '';
  }

  public static parentFolderPath(rawPath: string | undefined): string {
    const segs = BookmarkPortabilityService.folderSegments(rawPath);
    if (segs.length <= 1) { return ''; }
    return segs.slice(0, segs.length - 1).join('/');
  }

  public static formatFolderBreadcrumb(rawPath: string | undefined): string {
    const segs = BookmarkPortabilityService.folderSegments(rawPath);
    return segs.length > 0 ? segs.join(' / ') : '';
  }

  /**
   * Lists direct child folders (with recursive bookmark counts and direct subfolder counts)
   * and direct bookmarks under `currentPath` in a single O(N) pass.
   */
  public static listFolderContents(bookmarks: BookmarkItem[], currentPath: string): FolderViewContents {
    const normCur = BookmarkPortabilityService.normalizeFolderPath(currentPath);
    const prefix = normCur.length > 0 ? `${normCur}/` : '';

    const folderOrder: string[] = [];
    const folderNameByPath: Map<string, string> = new Map<string, string>();
    const folderBookmarkCount: Map<string, number> = new Map<string, number>();
    const folderSubfolders: Map<string, Set<string>> = new Map<string, Set<string>>();
    const directBookmarks: BookmarkItem[] = [];

    for (let i = 0; i < bookmarks.length; i++) {
      const bm = bookmarks[i];
      const f = BookmarkPortabilityService.normalizeFolderPath(bm.folder);
      if (f === normCur) {
        directBookmarks.push(bm);
        continue;
      }
      if (prefix.length > 0 && !f.startsWith(prefix)) {
        continue;
      }
      const rem = prefix.length === 0 ? f : f.substring(prefix.length);
      if (rem.length === 0) { continue; }
      const slashIdx = rem.indexOf('/');
      const childName = slashIdx < 0 ? rem : rem.substring(0, slashIdx);
      const childPath = prefix.length === 0 ? childName : `${prefix}${childName}`;

      if (!folderBookmarkCount.has(childPath)) {
        folderOrder.push(childPath);
        folderNameByPath.set(childPath, childName);
        folderBookmarkCount.set(childPath, 0);
        folderSubfolders.set(childPath, new Set<string>());
      }
      folderBookmarkCount.set(childPath, (folderBookmarkCount.get(childPath) || 0) + 1);

      if (slashIdx >= 0) {
        const subRem = rem.substring(slashIdx + 1);
        const subSlash = subRem.indexOf('/');
        const directSub = subSlash < 0 ? subRem : subRem.substring(0, subSlash);
        if (directSub.length > 0) {
          const set = folderSubfolders.get(childPath);
          if (set) { set.add(directSub); }
        }
      }
    }

    const folders: BookmarkFolderSummary[] = [];
    for (let i = 0; i < folderOrder.length; i++) {
      const path = folderOrder[i];
      const subs = folderSubfolders.get(path);
      folders.push({
        name: folderNameByPath.get(path) || path,
        path,
        bookmarkCount: folderBookmarkCount.get(path) || 0,
        subfolderCount: subs ? subs.size : 0
      });
    }
    return { folders, bookmarks: directBookmarks };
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

  private static createExportFolderNode(name: string): ExportFolderNode {
    return { name, items: [], childOrder: [], children: new Map<string, ExportFolderNode>() };
  }

  private static emitExportFolderNode(node: ExportFolderNode, depth: number, nowSec: number, lines: string[]): void {
    const indent = '    '.repeat(depth);
    for (let i = 0; i < node.items.length; i++) {
      const bm = node.items[i];
      const title = BookmarkPortabilityService.escapeHtml(UrlHelper.displayTitle(bm.title, bm.url, bm.url));
      const href = BookmarkPortabilityService.escapeHtml(bm.url.trim());
      const addDate = BookmarkPortabilityService.toUnixSeconds(bm.createdAt, nowSec);
      lines.push(`${indent}<DT><A HREF="${href}" ADD_DATE="${addDate}">${title}</A>`);
    }
    for (let c = 0; c < node.childOrder.length; c++) {
      const child = node.children.get(node.childOrder[c]);
      if (!child) { continue; }
      lines.push(`${indent}<DT><H3 ADD_DATE="${nowSec}" LAST_MODIFIED="${nowSec}">${BookmarkPortabilityService.escapeHtml(child.name)}</H3>`);
      lines.push(`${indent}<DL><p>`);
      BookmarkPortabilityService.emitExportFolderNode(child, depth + 1, nowSec, lines);
      lines.push(`${indent}</DL><p>`);
    }
  }

  /**
   * Exports bookmarks to Chrome / Edge / Firefox / Safari standard
   * Netscape Bookmark File Format 1 (UTF-8 HTML), preserving arbitrary folder nesting depth.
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
      `    <DT><H3 ADD_DATE="${nowSec}" LAST_MODIFIED="${nowSec}" PERSONAL_TOOLBAR_FOLDER="true">${tr('书签栏', 'Bookmarks Bar')}</H3>`,
      '    <DL><p>'
    ];

    const rootNode = BookmarkPortabilityService.createExportFolderNode('');
    for (let i = 0; i < bookmarks.length; i++) {
      const bm = bookmarks[i];
      if (!BookmarkPortabilityService.isValidHttpUrl(bm.url)) { continue; }
      const segs = BookmarkPortabilityService.folderSegments(bm.folder);
      let cursor = rootNode;
      for (let s = 0; s < segs.length; s++) {
        const seg = segs[s];
        let child = cursor.children.get(seg);
        if (!child) {
          child = BookmarkPortabilityService.createExportFolderNode(seg);
          cursor.children.set(seg, child);
          cursor.childOrder.push(seg);
        }
        cursor = child;
      }
      cursor.items.push(bm);
    }

    BookmarkPortabilityService.emitExportFolderNode(rootNode, 2, nowSec, lines);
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
            out.push({ title, url, createdAt: ts, folder: BookmarkPortabilityService.normalizeFolderPath(typeof it.folder === 'string' ? it.folder : '') });
          }
        }
        return out;
      }
      const rootObj = parsed as ChromiumBookmarkRoot;
      if (rootObj.roots) {
        const keys = Object.keys(rootObj.roots);
        for (let i = 0; i < keys.length && out.length < MAX_IMPORT_ITEMS; i++) {
          BookmarkPortabilityService.walkChromiumJsonNode(rootObj.roots[keys[i]], '', out, nowMs);
        }
      }
      return out;
    } catch (_e) {
      return [];
    }
  }

  private static walkChromiumJsonNode(node: ChromiumBookmarkNode | undefined, currentFolder: string, out: ParsedBookmark[], nowMs: number): void {
    if (!node || out.length >= MAX_IMPORT_ITEMS) { return; }
    if (node.type === 'url' && typeof node.url === 'string' && BookmarkPortabilityService.isValidHttpUrl(node.url)) {
      const url = node.url.trim();
      const title = typeof node.name === 'string' && node.name.trim().length > 0 ? node.name.trim() : UrlHelper.displayTitle('', url, url);
      let createdAt = nowMs;
      if (typeof node.date_added === 'string') {
        const us = Number(node.date_added);
        if (Number.isFinite(us) && us > WEBKIT_EPOCH_OFFSET_US) {
          createdAt = Math.floor((us - WEBKIT_EPOCH_OFFSET_US) / 1000);
        }
      }
      out.push({ title, url, createdAt, folder: currentFolder });
      return;
    }
    if (Array.isArray(node.children)) {
      const rawName = typeof node.name === 'string' ? node.name.trim() : '';
      const cleanName = BookmarkPortabilityService.isRootContainerFolder(rawName)
        ? ''
        : BookmarkPortabilityService.sanitizeFolderSegment(rawName);
      const nextFolder = cleanName.length > 0
        ? (currentFolder.length > 0 ? `${currentFolder}/${cleanName}` : cleanName)
        : currentFolder;
      for (let i = 0; i < node.children.length && out.length < MAX_IMPORT_ITEMS; i++) {
        BookmarkPortabilityService.walkChromiumJsonNode(node.children[i], nextFolder, out, nowMs);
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
        pendingFolder = BookmarkPortabilityService.isRootContainerFolder(folderText)
          ? ''
          : BookmarkPortabilityService.sanitizeFolderSegment(folderText);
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
          const segs: string[] = [];
          for (let f = 0; f < folderStack.length; f++) {
            if (folderStack[f].length > 0) { segs.push(folderStack[f]); }
          }
          const folder = segs.join('/');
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

  /**
   * Merges incoming bookmarks with existing ones, deduplicating by canonical URL.
   * If an existing bookmark has no folder or only a shallower leaf folder (e.g. `JSON` -> `大杂烩/JSON`),
   * upgrades its folder path in-place so re-importing restores nested Chrome folders cleanly.
   */
  public static mergeImportedBookmarks(existing: BookmarkItem[], incoming: ParsedBookmark[], nowMs: number = Date.now()): BookmarkMergeResult {
    const updatedExisting: BookmarkItem[] = existing.slice();
    const existingIndexByKey: Map<string, number> = new Map<string, number>();
    for (let i = 0; i < updatedExisting.length; i++) {
      const k = BookmarkPortabilityService.normalizeDedupKey(updatedExisting[i].url);
      if (!existingIndexByKey.has(k)) { existingIndexByKey.set(k, i); }
    }

    const addedKeys: Set<string> = new Set<string>();
    const upgradedExistingKeys: Set<string> = new Set<string>();
    const added: BookmarkItem[] = [];
    let updatedFolderCount = 0;
    let skippedCount = 0;

    for (let i = 0; i < incoming.length; i++) {
      const it = incoming[i];
      const key = BookmarkPortabilityService.normalizeDedupKey(it.url);
      const normFolder = BookmarkPortabilityService.normalizeFolderPath(it.folder);

      const existIdx = existingIndexByKey.get(key);
      if (existIdx !== undefined) {
        if (!upgradedExistingKeys.has(key) && normFolder.length > 0) {
          const cur = updatedExisting[existIdx];
          const oldFolder = BookmarkPortabilityService.normalizeFolderPath(cur.folder);
          const canUpgrade = oldFolder.length === 0 ||
            (normFolder.length > oldFolder.length && normFolder.endsWith(`/${oldFolder}`));
          if (canUpgrade && normFolder !== oldFolder) {
            updatedExisting[existIdx] = {
              id: cur.id, title: cur.title, url: cur.url, createdAt: cur.createdAt, updatedAt: nowMs, folder: normFolder
            };
            upgradedExistingKeys.add(key);
            updatedFolderCount++;
            continue;
          }
        }
        skippedCount++;
        continue;
      }

      if (addedKeys.has(key)) {
        skippedCount++;
        continue;
      }
      addedKeys.add(key);
      const item: BookmarkItem = normFolder.length > 0
        ? { id: `bm_imp_${nowMs}_${i}`, title: it.title, url: it.url, createdAt: it.createdAt, updatedAt: nowMs, folder: normFolder }
        : { id: `bm_imp_${nowMs}_${i}`, title: it.title, url: it.url, createdAt: it.createdAt, updatedAt: nowMs };
      added.push(item);
    }

    return {
      merged: added.length > 0 ? [...added, ...updatedExisting] : updatedExisting,
      addedCount: added.length,
      updatedFolderCount,
      skippedCount
    };
  }

  public static async exportWithPicker(ctx: common.UIAbilityContext | undefined, bookmarks: BookmarkItem[]): Promise<BookmarkExportResult> {
    if (bookmarks.length === 0) {
      return { status: 'error', count: 0, fileName: '', message: tr('暂无可导出的书签', 'No bookmarks to export') };
    }
    const fileName = BookmarkPortabilityService.defaultExportFileName();
    try {
      const docPicker = ctx ? new picker.DocumentViewPicker(ctx) : new picker.DocumentViewPicker();
      const opts = new picker.DocumentSaveOptions();
      opts.newFileNames = [fileName];
      opts.fileSuffixChoices = [tr('HTML 书签文件|.html', 'HTML Bookmarks|.html')];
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
      return { status: 'error', count: 0, fileName: '', message: tr('导出失败，请检查文件保存权限', 'Export failed; check file save permissions') };
    }
  }

  public static async importWithPicker(ctx: common.UIAbilityContext | undefined): Promise<BookmarkImportResult> {
    try {
      const docPicker = ctx ? new picker.DocumentViewPicker(ctx) : new picker.DocumentViewPicker();
      const opts = new picker.DocumentSelectOptions();
      opts.maxSelectNumber = 1;
      opts.fileSuffixFilters = [
        tr('书签文件 (.html, .htm, .json)|.html,.htm,.json', 'Bookmark Files (.html, .htm, .json)|.html,.htm,.json'),
        tr('HTML 文件|.html,.htm', 'HTML Files|.html,.htm')
      ];
      const uris = await docPicker.select(opts);
      if (!uris || uris.length === 0 || !uris[0]) {
        return { status: 'cancelled', items: [], message: '' };
      }
      const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_ONLY);
      let content = '';
      try {
        const stat = fileIo.statSync(file.fd);
        if (stat.size <= 0) {
          return { status: 'error', items: [], message: tr('所选文件为空', 'Selected file is empty') };
        }
        if (stat.size > MAX_IMPORT_BYTES) {
          return { status: 'error', items: [], message: tr('书签文件过大（超过 16 MB）', 'Bookmark file is too large (over 16 MB)') };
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
        return { status: 'error', items: [], message: tr('未识别到有效书签，请选择标准 HTML 或 JSON 书签文件', 'No valid bookmarks found; select a standard HTML or JSON file') };
      }
      return { status: 'ok', items, message: '' };
    } catch (_e) {
      return { status: 'error', items: [], message: tr('读取书签文件失败', 'Failed to read bookmark file') };
    }
  }
}
