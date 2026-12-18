import { http } from '@kit.NetworkKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { AdBlockSubscription } from '../model/BrowserTypes';
import { AdBlockRuleEngine } from '../engine/AdBlockRuleEngine';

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

  public static getMemoryCachedText(id: string): string | undefined {
    return AdBlockSubscriptionService.memoryCache.get(id);
  }

  public static clearMemoryCache(): void {
    AdBlockSubscriptionService.memoryCache.clear();
  }

  public static readCachedText(baseDir: string, id: string): string {
    const mem = AdBlockSubscriptionService.memoryCache.get(id);
    if (mem !== undefined) { return mem; }
    if (baseDir.length === 0) { return ''; }
    const path = AdBlockSubscriptionService.getSubFilePath(baseDir, id);
    try {
      if (!fileIo.accessSync(path)) { return ''; }
      const stat = fileIo.statSync(path);
      if (stat.size <= 0 || stat.size > MAX_SUB_BYTES) { return ''; }
      const f = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      try {
        const buf = new ArrayBuffer(stat.size);
        const read = fileIo.readSync(f.fd, buf);
        const dec = util.TextDecoder.create('utf-8', { ignoreBOM: true });
        const text = dec.decodeToString(new Uint8Array(buf, 0, read));
        AdBlockSubscriptionService.memoryCache.set(id, text);
        return text;
      } finally {
        try { fileIo.closeSync(f); } catch (_e) {}
      }
    } catch (_e) {
      return '';
    }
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
    return host.length > 0 ? host : '自定义规则订阅';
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
      return { ok: false, ruleCount: 0, titleHint: '', error: '订阅地址格式无效，仅支持 HTTP/HTTPS 链接', content: '' };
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
        return { ok: false, ruleCount: 0, titleHint: '', error: `服务器返回 HTTP ${resp.responseCode}`, content: '' };
      }
      const text = typeof resp.result === 'string' ? resp.result : '';
      if (text.length === 0) {
        return { ok: false, ruleCount: 0, titleHint: '', error: '订阅内容为空', content: '' };
      }
      if (text.length > MAX_SUB_BYTES) {
        return { ok: false, ruleCount: 0, titleHint: '', error: '规则文件超过 4MB 上限', content: '' };
      }
      const headLow = text.substring(0, Math.min(text.length, 256)).trim().toLowerCase();
      if (headLow.startsWith('<!doctype html') || headLow.startsWith('<html')) {
        return { ok: false, ruleCount: 0, titleHint: '', error: '链接返回了网页 HTML，非有效规则文件', content: '' };
      }
      const tempSet = AdBlockRuleEngine.createEmptyRuleSet();
      const stats = AdBlockRuleEngine.parseRulesInto(text, tempSet);
      if (stats.totalCount === 0) {
        return { ok: false, ruleCount: 0, titleHint: '', error: '未解析到有效的 EasyList/AdGuard 规则', content: '' };
      }
      return {
        ok: true,
        ruleCount: stats.totalCount,
        titleHint: AdBlockSubscriptionService.extractTitleHint(text, sub.url),
        error: '',
        content: text
      };
    } catch (_err) {
      return { ok: false, ruleCount: 0, titleHint: '', error: '网络请求失败或超时', content: '' };
    } finally {
      if (AdBlockSubscriptionService.activeRequests.get(sub.id) === req) {
        AdBlockSubscriptionService.activeRequests.delete(sub.id);
      }
      try { req.destroy(); } catch (_e) {}
    }
  }
}
