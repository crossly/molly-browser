import { http } from '@kit.NetworkKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { AdBlockSubscription } from '../model/BrowserTypes';
import { AdBlockRuleEngine } from '../engine/AdBlockRuleEngine';
import { tr } from '../theme/I18n';

export interface SubscriptionFetchResult {
  ok: boolean;
  ruleCount: number;
  titleHint: string;
  error: string;
  content: string;
}

const MAX_SUB_BYTES: number = 4 * 1024 * 1024;
const FETCH_TIMEOUT_MS: number = 15000;

export class AdBlockSubscriptionService {
  private static readonly activeRequests: Map<string, http.HttpRequest> = new Map<string, http.HttpRequest>();
  private static readonly memoryCache: Map<string, string> = new Map<string, string>();

  private static ensureDir(dir: string): void {
    try {
      if (!fileIo.accessSync(dir)) {
        fileIo.mkdirSync(dir, true);
      }
    } catch (_e) {}
  }

  public static getSubFilePath(baseDir: string, id: string): string {
    const safeId = id.replace(/[^a-zA-Z0-9_-]/g, '_');
    return `${baseDir}/adblock/subs/${safeId}.txt`;
  }

  public static clearMemoryCache(): void {
    AdBlockSubscriptionService.memoryCache.clear();
  }

  public static async readCachedTextAsync(baseDir: string, id: string): Promise<string> {
    const mem = AdBlockSubscriptionService.memoryCache.get(id);
    if (mem !== undefined) { return mem; }
    if (baseDir.length === 0) { return ''; }
    const path = AdBlockSubscriptionService.getSubFilePath(baseDir, id);
    try {
      const exists = await fileIo.access(path);
      if (!exists) { return ''; }
      const stat = await fileIo.stat(path);
      if (stat.size <= 0 || stat.size > MAX_SUB_BYTES) { return ''; }
      const f = await fileIo.open(path, fileIo.OpenMode.READ_ONLY);
      try {
        const buf = new ArrayBuffer(stat.size);
        const read = await fileIo.read(f.fd, buf);
        const dec = util.TextDecoder.create('utf-8', { ignoreBOM: true });
        const text = dec.decodeToString(new Uint8Array(buf, 0, read));
        AdBlockSubscriptionService.memoryCache.set(id, text);
        return text;
      } finally {
        try { await fileIo.close(f); } catch (_e) {}
      }
    } catch (_e) {
      return '';
    }
  }

  public static writeCachedText(baseDir: string, id: string, content: string): boolean {
    AdBlockSubscriptionService.memoryCache.set(id, content);
    if (baseDir.length === 0) { return false; }
    const subDir = `${baseDir}/adblock/subs`;
    AdBlockSubscriptionService.ensureDir(subDir);
    const path = AdBlockSubscriptionService.getSubFilePath(baseDir, id);
    try {
      const f = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.WRITE_ONLY);
      try {
        fileIo.writeSync(f.fd, content);
      } finally {
        try { fileIo.closeSync(f); } catch (_e) {}
      }
      return true;
    } catch (_e) {
      return false;
    }
  }

  public static deleteCachedFile(baseDir: string, id: string): void {
    AdBlockSubscriptionService.memoryCache.delete(id);
    if (baseDir.length === 0) { return; }
    const path = AdBlockSubscriptionService.getSubFilePath(baseDir, id);
    try {
      if (fileIo.accessSync(path)) { fileIo.unlinkSync(path); }
    } catch (_e) {}
  }

  public static isValidSubscriptionUrl(raw: string): boolean {
    const u = raw.trim().toLowerCase();
    return (u.startsWith('https://') || u.startsWith('http://')) && u.length >= 12 && u.length <= 512 && u.indexOf(' ') < 0;
  }

  public static isInsecureHttpUrl(raw: string): boolean {
    return raw.trim().toLowerCase().startsWith('http://');
  }

  public static extractTitleHint(content: string, fallbackUrl: string): string {
    const head = content.substring(0, Math.min(content.length, 1024));
    const lines = head.split('\n');
    for (let i = 0; i < lines.length && i < 20; i++) {
      const line = lines[i].trim();
      if (line.toLowerCase().startsWith('! title:')) {
        const t = line.substring(8).trim();
        if (t.length > 0 && t.length <= 48) { return t; }
      }
    }
    const host = AdBlockRuleEngine.extractHost(fallbackUrl);
    return host.length > 0 ? host : tr('自定义规则订阅', 'Custom Filter List');
  }

  private static countAndValidateRules(text: string): number {
    // Fast single-pass scan: collect up to 64 candidate lines to validate genuine EasyList/AdGuard syntax
    // via parseRulesInto, and count remaining non-comment rule lines in O(n) without building a throwaway
    // CompiledRuleSet for multi-megabyte subscriptions (avoids synchronous double parseRulesInto on refresh).
    const sampleLines: string[] = [];
    let remainingCandidates = 0;
    let lineStart = 0;
    const len = text.length;
    while (lineStart < len) {
      let lineEnd = text.indexOf('\n', lineStart);
      if (lineEnd < 0) { lineEnd = len; }
      const line = text.substring(lineStart, lineEnd).trim();
      lineStart = lineEnd + 1;
      if (line.length === 0) { continue; }
      const c0 = line.charCodeAt(0);
      if (c0 === 33 || c0 === 91) { continue; } // '!' or '['
      if (line.indexOf('#?#') >= 0 || line.indexOf('#$#') >= 0 || line.indexOf('#%#') >= 0 ||
        line.indexOf('#@?#') >= 0 || line.indexOf('#@$#') >= 0 || line.indexOf('#@%#') >= 0) {
        continue;
      }
      if (sampleLines.length < 64) {
        sampleLines.push(line);
      } else {
        remainingCandidates++;
      }
    }
    if (sampleLines.length === 0) { return 0; }
    const sampleSet = AdBlockRuleEngine.createEmptyRuleSet();
    const sampleStats = AdBlockRuleEngine.parseRulesInto(sampleLines.join('\n'), sampleSet);
    if (sampleStats.totalCount === 0) { return 0; }
    return sampleStats.totalCount + remainingCandidates;
  }

  public static cancelFetch(id: string): void {
    const req = AdBlockSubscriptionService.activeRequests.get(id);
    if (!req) { return; }
    AdBlockSubscriptionService.activeRequests.delete(id);
    try { req.destroy(); } catch (_e) {}
  }

  /**
   * Fetches and validates an external rule subscription without writing to disk.
   * Callers verify the subscription still exists before invoking `writeCachedText`.
   */
  public static async fetchSubscription(sub: AdBlockSubscription): Promise<SubscriptionFetchResult> {
    if (!AdBlockSubscriptionService.isValidSubscriptionUrl(sub.url)) {
      return { ok: false, ruleCount: 0, titleHint: '', error: tr('订阅地址格式无效，仅支持 HTTP/HTTPS 链接', 'Invalid subscription URL; only HTTP/HTTPS links are supported'), content: '' };
    }
    AdBlockSubscriptionService.cancelFetch(sub.id);
    const req = http.createHttp();
    AdBlockSubscriptionService.activeRequests.set(sub.id, req);
    try {
      const resp = await req.request(sub.url.trim(), {
        method: http.RequestMethod.GET,
        connectTimeout: FETCH_TIMEOUT_MS,
        readTimeout: FETCH_TIMEOUT_MS,
        expectDataType: http.HttpDataType.STRING,
        header: {
          'Accept': 'text/plain, */*;q=0.8',
          'User-Agent': 'MollyBrowser-RuleFetcher/1.0'
        }
      });
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        return { ok: false, ruleCount: 0, titleHint: '', error: tr(`服务器返回 HTTP ${resp.responseCode}`, `Server returned HTTP ${resp.responseCode}`), content: '' };
      }
      const text = typeof resp.result === 'string' ? resp.result : '';
      if (text.length === 0) {
        return { ok: false, ruleCount: 0, titleHint: '', error: tr('订阅内容为空', 'Subscription content is empty'), content: '' };
      }
      if (text.length > MAX_SUB_BYTES) {
        return { ok: false, ruleCount: 0, titleHint: '', error: tr('规则文件超过 4MB 上限', 'Filter list exceeds 4 MB limit'), content: '' };
      }
      const headLow = text.substring(0, Math.min(text.length, 256)).trim().toLowerCase();
      if (headLow.startsWith('<!doctype html') || headLow.startsWith('<html')) {
        return { ok: false, ruleCount: 0, titleHint: '', error: tr('链接返回了网页 HTML，非有效规则文件', 'URL returned an HTML page instead of a filter list'), content: '' };
      }
      const ruleCount = AdBlockSubscriptionService.countAndValidateRules(text);
      if (ruleCount === 0) {
        return { ok: false, ruleCount: 0, titleHint: '', error: tr('未解析到有效的 EasyList/AdGuard 规则', 'No valid EasyList/AdGuard rules found'), content: '' };
      }
      return {
        ok: true,
        ruleCount,
        titleHint: AdBlockSubscriptionService.extractTitleHint(text, sub.url),
        error: '',
        content: text
      };
    } catch (_err) {
      return { ok: false, ruleCount: 0, titleHint: '', error: tr('网络请求失败或超时', 'Network request failed or timed out'), content: '' };
    } finally {
      if (AdBlockSubscriptionService.activeRequests.get(sub.id) === req) {
        AdBlockSubscriptionService.activeRequests.delete(sub.id);
      }
      try { req.destroy(); } catch (_e) {}
    }
  }
}
