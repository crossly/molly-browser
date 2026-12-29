/**
 * Pure-logic EasyList / AdGuard rule parser, matcher, cosmetic CSS compiler,
 * and on-demand interactive element picker script builder.
 * Zero HarmonyOS runtime dependencies — 100% deterministic & unit-testable.
 */
import { tr } from '../theme/I18n';

export interface DomainCosmeticEntry {
  selector: string;
  excludes: string[];
}

export interface PopupRule {
  domainAnchor: string;
  pattern: string;
  thirdParty: number; // 0 = any, 1 = third-party only, -1 = first-party only
  includeDomains: string[];
  excludeDomains: string[];
}

export interface CompiledRuleSet {
  blockedDomains: Set<string>;
  thirdPartyBlockedDomains: Set<string>;
  popupBlockedDomains: Set<string>;
  popupRules: PopupRule[];
  popupExceptions: PopupRule[];
  documentBlockedDomains: Set<string>;
  documentExceptionDomains: Set<string>;
  exceptionDomains: Set<string>;
  hostPathBlocks: Map<string, string[]>;
  hostPathExceptions: Map<string, string[]>;
  pathSubstrings: string[];
  exceptionPaths: string[];
  globalCosmetic: string[];
  globalCosmeticExceptions: Set<string>;
  domainCosmetic: Map<string, DomainCosmeticEntry[]>;
  domainCosmeticExceptions: Map<string, Set<string>>;
  networkRuleCount: number;
  cosmeticRuleCount: number;
  totalRuleCount: number;
}

export interface RuleParseStats {
  networkCount: number;
  cosmeticCount: number;
  totalCount: number;
}

export interface AdBlockScriptConfig {
  whitelistHosts: string[];
  globalSelectors: string[];
  globalExceptionSelectors: string[];
  inlineDomainSelectors: Record<string, string[]>;
  inlineDomainExceptions: Record<string, string[]>;
}

export interface AdBlockWorkerCompileResult {
  combinedText: string;
  hash: string;
  builtinRuleCount: number;
  subscriptionRuleCount: number;
  subscriptionNetworkCount: number;
  subEssentialText: string;
  subNetworkText: string;
}

interface NativeCosmeticBudget {
  count: number;
}

export const MOLLY_ADBLOCK_BRIDGE_NAME: string = '__mollyAdBlockBridge';

const MAX_ARKTS_BLOCKED_DOMAINS: number = 40000;
const MAX_ARKTS_POPUP_RULES: number = 2000;
const MAX_ARKTS_POPUP_EXCEPTIONS: number = 1000;
const MAX_ARKTS_PATH_RULES: number = 600;
const MAX_GLOBAL_COSMETIC: number = 500;
const MAX_DOMAIN_COSMETIC_HOSTS: number = 15000;
const MAX_INLINE_GLOBAL_COSMETIC: number = 120;
const MAX_NATIVE_COSMETIC_LINES: number = 25000;

const MULTI_PART_PUBLIC_SUFFIXES: Set<string> = new Set<string>([
  'com.cn', 'net.cn', 'org.cn', 'gov.cn', 'edu.cn', 'ac.cn', 'mil.cn',
  'co.uk', 'org.uk', 'ac.uk', 'gov.uk',
  'co.jp', 'ne.jp', 'or.jp', 'ac.jp', 'go.jp',
  'com.hk', 'org.hk', 'edu.hk', 'net.hk',
  'com.tw', 'org.tw', 'edu.tw', 'net.tw',
  'com.au', 'net.au', 'org.au', 'edu.au',
  'com.sg', 'org.sg', 'edu.sg',
  'co.kr', 'or.kr', 'ne.kr',
  'com.br', 'com.mx', 'co.nz', 'co.in', 'co.id', 'com.my', 'com.tr', 'com.vn', 'co.za', 'co.th'
]);

const ROOT_SELECTOR_RE: RegExp = /^(?:html|body|head|:root|\*)(?:\s*[,>+~]\s*(?:html|body|head|:root|\*))*$/i;
const EDGE_COMBINATOR_RE: RegExp = /^[>+~,]|[>+~,]$/;
const REGEX_META_RE: RegExp = /[\\*()[\]{}+?^$|]/;
const IPV4_RE: RegExp = /^\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}$/;

export class AdBlockRuleEngine {
  public static createEmptyRuleSet(): CompiledRuleSet {
    return {
      blockedDomains: new Set<string>(),
      thirdPartyBlockedDomains: new Set<string>(),
      popupBlockedDomains: new Set<string>(),
      popupRules: [],
      popupExceptions: [],
      documentBlockedDomains: new Set<string>(),
      documentExceptionDomains: new Set<string>(),
      exceptionDomains: new Set<string>(),
      hostPathBlocks: new Map<string, string[]>(),
      hostPathExceptions: new Map<string, string[]>(),
      pathSubstrings: [],
      exceptionPaths: [],
      globalCosmetic: [],
      globalCosmeticExceptions: new Set<string>(),
      domainCosmetic: new Map<string, DomainCosmeticEntry[]>(),
      domainCosmeticExceptions: new Map<string, Set<string>>(),
      networkRuleCount: 0,
      cosmeticRuleCount: 0,
      totalRuleCount: 0
    };
  }

  public static getHttpSchemeEnd(url: string): number {
    if (url.length < 8 || (url.charCodeAt(0) | 32) !== 104 || (url.charCodeAt(1) | 32) !== 116 ||
      (url.charCodeAt(2) | 32) !== 116 || (url.charCodeAt(3) | 32) !== 112) {
      return -1;
    }
    const c4 = url.charCodeAt(4);
    if (c4 === 58 && url.charCodeAt(5) === 47 && url.charCodeAt(6) === 47) { return 7; }
    return ((c4 | 32) === 115 && url.charCodeAt(5) === 58 && url.charCodeAt(6) === 47 && url.charCodeAt(7) === 47) ? 8 : -1;
  }

  public static getHttpOrWsSchemeEnd(url: string): number {
    const httpEnd = AdBlockRuleEngine.getHttpSchemeEnd(url);
    if (httpEnd >= 0) { return httpEnd; }
    if (url.length < 6 || (url.charCodeAt(0) | 32) !== 119 || (url.charCodeAt(1) | 32) !== 115) {
      return -1;
    }
    const c2 = url.charCodeAt(2);
    if (c2 === 58 && url.charCodeAt(3) === 47 && url.charCodeAt(4) === 47) { return 5; }
    return ((c2 | 32) === 115 && url.charCodeAt(3) === 58 && url.charCodeAt(4) === 47 && url.charCodeAt(5) === 47) ? 6 : -1;
  }

  public static extractHttpHostEnd(lowerUrl: string, schemeEnd: number): number {
    for (let i = schemeEnd; i < lowerUrl.length; i++) {
      const ch = lowerUrl.charCodeAt(i);
      if (ch === 47 || ch === 63 || ch === 35) { return i; }
    }
    return lowerUrl.length;
  }

  public static cleanHost(rawHost: string): string {
    let host = rawHost;
    const at = host.lastIndexOf('@');
    if (at >= 0) { host = host.substring(at + 1); }
    if (host.length === 0) { return ''; }
    if (host.charCodeAt(0) === 91) {
      const cb = host.indexOf(']');
      return cb > 0 ? host.substring(0, cb + 1) : '';
    }
    const port = host.indexOf(':');
    if (port >= 0) { host = host.substring(0, port); }
    let end = host.length;
    while (end > 0 && host.charCodeAt(end - 1) === 46) { end--; }
    return end === host.length ? host : host.substring(0, end);
  }

  public static extractHost(url: string): string {
    if (!url || url.length === 0) { return ''; }
    const low = url.trim().toLowerCase();
    if (low.length === 0 || low.startsWith('about:') || low.startsWith('data:') || low.startsWith('blob:') ||
      low.startsWith('javascript:') || low.startsWith('file:') || low.startsWith('mailto:') || low.startsWith('tel:')) {
      return '';
    }
    let start = 0;
    const si = low.indexOf('://');
    if (si >= 0) {
      start = si + 3;
    } else if (low.startsWith('//')) {
      start = 2;
    } else {
      const c = low.indexOf(':');
      const s = low.indexOf('/');
      const d = low.indexOf('.');
      if (c >= 0 && (s < 0 || c < s) && (d < 0 || c < d) && low.substring(0, c) !== 'localhost') { return ''; }
    }
    return AdBlockRuleEngine.cleanHost(low.substring(start, AdBlockRuleEngine.extractHttpHostEnd(low, start)));
  }

  public static normalizeHost(raw: string): string {
    const host = AdBlockRuleEngine.extractHost(raw);
    return host.startsWith('www.') && host.length > 4 ? host.substring(4) : host;
  }

  public static extractRegistrableDomain(rawHost: string): string {
    const host = AdBlockRuleEngine.cleanHost(rawHost.trim().toLowerCase());
    if (host.length === 0) { return ''; }
    if (host.charCodeAt(0) === 91 || host.indexOf('.') < 0 || IPV4_RE.test(host)) {
      return host;
    }
    const parts = host.split('.');
    if (parts.length <= 2) { return host; }
    const last2 = `${parts[parts.length - 2]}.${parts[parts.length - 1]}`;
    if (MULTI_PART_PUBLIC_SUFFIXES.has(last2) && parts.length >= 3) {
      return `${parts[parts.length - 3]}.${last2}`;
    }
    return last2;
  }

  public static findSuffixInSet(host: string, target: Set<string>): string {
    if (host.length === 0 || target.size === 0) { return ''; }
    if (target.has(host)) { return host; }
    for (let dot = host.indexOf('.'); dot >= 0 && dot < host.length - 1; dot = host.indexOf('.', dot + 1)) {
      const p = host.substring(dot + 1);
      if (p.indexOf('.') < 0) { break; }
      if (target.has(p)) { return p; }
    }
    return '';
  }

  public static isDomainMatch(host: string, pattern: string): boolean {
    if (host.length === 0 || pattern.length === 0) { return false; }
    if (host === pattern) { return true; }
    return host.length > pattern.length && host.endsWith(pattern) &&
      host.charCodeAt(host.length - pattern.length - 1) === 46;
  }

  public static isValidDomainToken(d: string): boolean {
    if (d.length < 3 || d.length > 253 || d.indexOf('.') < 0) { return false; }
    for (let i = 0; i < d.length; i++) {
      const ch = d.charCodeAt(i);
      const ok = (ch >= 97 && ch <= 122) || (ch >= 48 && ch <= 57) || ch === 45 || ch === 46 || ch === 95;
      if (!ok) { return false; }
    }
    return d.charCodeAt(0) !== 46 && d.charCodeAt(d.length - 1) !== 46 && d.indexOf('..') < 0;
  }

  public static sanitizeCssSelector(raw: string): string {
    const sel = raw.trim();
    if (sel.length === 0 || sel.length > 240) { return ''; }
    if (ROOT_SELECTOR_RE.test(sel) || EDGE_COMBINATOR_RE.test(sel)) { return ''; }
    if (sel.indexOf('/*') >= 0 || sel.indexOf('*/') >= 0) { return ''; }
    if (sel.indexOf('{') >= 0 || sel.indexOf('}') >= 0 || sel.indexOf(';') >= 0 ||
      sel.indexOf('<') >= 0 || sel.indexOf('\r') >= 0 || sel.indexOf('\n') >= 0 || sel.indexOf('\0') >= 0) {
      return '';
    }
    const low = sel.toLowerCase();
    if (low.indexOf('@import') >= 0 || low.indexOf('expression(') >= 0 || low.indexOf('javascript:') >= 0 ||
      low.indexOf('url(') >= 0 || low.indexOf(':has-text(') >= 0 || low.indexOf(':-abp-') >= 0 ||
      low.indexOf(':xpath(') >= 0 || low.indexOf(':style(') >= 0 || low.indexOf(':matches-css(') >= 0 ||
      low.indexOf(':upward(') >= 0 || low.indexOf(':remove(') >= 0) {
      return '';
    }
    return sel;
  }

  /**
   * Normalizes and validates a single user-entered rule before persisting.
   * Accepts standard EasyList / AdGuard network, $popup & cosmetic rules,
   * bare hostnames (||host^), or full URLs with non-root paths (||host/path).
   */
  public static normalizeUserRule(raw: string): string {
    const trimmed = raw.trim();
    if (trimmed.length === 0 || trimmed.startsWith('!') || trimmed.startsWith('[')) { return ''; }
    if (trimmed.indexOf('\r') >= 0 || trimmed.indexOf('\n') >= 0 || trimmed.length > 300) { return ''; }
    const cosIdx = AdBlockRuleEngine.findCosmeticDelimiter(trimmed);
    if (cosIdx >= 0) {
      const isExc = trimmed.startsWith('#@#', cosIdx);
      const delimLen = isExc ? 3 : 2;
      const prefix = trimmed.substring(0, cosIdx).trim().toLowerCase();
      const sel = AdBlockRuleEngine.sanitizeCssSelector(trimmed.substring(cosIdx + delimLen));
      if (sel.length === 0) { return ''; }
      return prefix.length > 0 ? `${prefix}${isExc ? '#@#' : '##'}${sel}` : `${isExc ? '#@#' : '##'}${sel}`;
    }
    if (trimmed.startsWith('@@||') || trimmed.startsWith('||') || trimmed.startsWith('/') || trimmed.startsWith('@@/')) {
      return trimmed.indexOf(' ') < 0 ? trimmed : '';
    }
    const schemeEnd = AdBlockRuleEngine.getHttpSchemeEnd(trimmed);
    if (schemeEnd > 0) {
      const hostEnd = AdBlockRuleEngine.extractHttpHostEnd(trimmed, schemeEnd);
      const host = AdBlockRuleEngine.cleanHost(trimmed.substring(schemeEnd, hostEnd).toLowerCase());
      if (host.length > 0 && AdBlockRuleEngine.isValidDomainToken(host)) {
        const pathPart = AdBlockRuleEngine.extractPathBeforeQuery(trimmed, hostEnd);
        if (pathPart.length > 1 && pathPart.startsWith('/')) {
          return `||${host}${pathPart}`;
        }
        return `||${host}^`;
      }
      return '';
    }
    if (trimmed.indexOf(' ') < 0 && trimmed.indexOf('://') < 0) {
      const slashIdx = trimmed.indexOf('/');
      if (slashIdx > 0) {
        const host = AdBlockRuleEngine.cleanHost(trimmed.substring(0, slashIdx).toLowerCase());
        if (host.length > 0 && AdBlockRuleEngine.isValidDomainToken(host)) {
          const pathPart = AdBlockRuleEngine.extractPathBeforeQuery(trimmed, slashIdx);
          if (pathPart.length > 1 && pathPart.startsWith('/')) {
            return `||${host}${pathPart}`;
          }
          return `||${host}^`;
        }
      }
    }
    const host = AdBlockRuleEngine.extractHost(trimmed);
    if (host.length > 0 && AdBlockRuleEngine.isValidDomainToken(host)) {
      return `||${host}^`;
    }
    return '';
  }

  private static extractPathBeforeQuery(url: string, startIdx: number): string {
    if (startIdx >= url.length) { return ''; }
    let endIdx = url.indexOf('?', startIdx);
    const hashIdx = url.indexOf('#', startIdx);
    if (hashIdx >= 0 && (endIdx < 0 || hashIdx < endIdx)) {
      endIdx = hashIdx;
    }
    return endIdx >= 0 ? url.substring(startIdx, endIdx) : url.substring(startIdx);
  }

  private static extractPathAndQuery(lowerUrl: string, hostEnd: number): string {
    if (hostEnd >= lowerUrl.length) { return '/'; }
    const hashIdx = lowerUrl.indexOf('#', hostEnd);
    const tail = hashIdx >= 0 ? lowerUrl.substring(hostEnd, hashIdx) : lowerUrl.substring(hostEnd);
    return tail.length > 0 ? tail : '/';
  }

  private static isEasyListSeparator(ch: number): boolean {
    const isAlphaNum = (ch >= 97 && ch <= 122) || (ch >= 48 && ch <= 57);
    return !isAlphaNum && ch !== 95 && ch !== 45 && ch !== 46 && ch !== 37; // _ - . %
  }

  /**
   * Non-backtracking O(N+M) EasyList pattern matcher supporting '*' wildcard
   * and '^' separator token (including end-of-string).
   */
  public static matchEasyListPattern(text: string, pattern: string, anchoredStart: boolean): boolean {
    if (pattern.length === 0) { return true; }
    const matchFrom = (startIdx: number): boolean => {
      let t = startIdx;
      let p = 0;
      let starPat = -1;
      let starTxt = -1;
      while (p < pattern.length) {
        const pc = pattern.charCodeAt(p);
        if (pc === 42) { // '*'
          starPat = p;
          starTxt = t;
          p++;
          continue;
        }
        if (t < text.length) {
          if (pc === 94) { // '^'
            if (AdBlockRuleEngine.isEasyListSeparator(text.charCodeAt(t))) {
              p++;
              t++;
              continue;
            }
          } else if (pc === text.charCodeAt(t)) {
            p++;
            t++;
            continue;
          }
        } else if (pc === 94) {
          // '^' also matches end-of-URL
          p++;
          continue;
        }
        if (starPat >= 0 && starTxt < text.length) {
          starTxt++;
          t = starTxt;
          p = starPat + 1;
          continue;
        }
        return false;
      }
      return true;
    };

    if (anchoredStart) {
      return matchFrom(0);
    }
    const firstCh = pattern.charCodeAt(0);
    const literalFirst = firstCh !== 42 && firstCh !== 94;
    for (let i = 0; i <= text.length; i++) {
      if (literalFirst && (i >= text.length || text.charCodeAt(i) !== firstCh)) { continue; }
      if (matchFrom(i)) { return true; }
    }
    return false;
  }

  private static findCosmeticDelimiter(line: string): number {
    const hash = line.indexOf('#');
    if (hash < 0 || hash + 1 >= line.length) { return -1; }
    const next = line.charCodeAt(hash + 1);
    if (next === 35) { return hash; } // ##
    if (next === 64 && hash + 2 < line.length && line.charCodeAt(hash + 2) === 35) { return hash; } // #@#
    return -1;
  }

  private static isRegexFilterBody(body: string): boolean {
    if (body.length > 2 && body.startsWith('/') && body.endsWith('/')) {
      return REGEX_META_RE.test(body.substring(1, body.length - 1));
    }
    return false;
  }

  /**
   * Parses raw EasyList/AdGuard text into an existing CompiledRuleSet.
   * When `skipNetworkRules` is true (e.g. ArkWeb C++ AdsBlockManager is active for
   * external subscriptions), skips populating ArkTS L2 network block structures
   * (`blockedDomains`, `thirdPartyBlockedDomains`, `hostPathBlocks`, `pathSubstrings`)
   * while preserving ALL `$popup` rules, `@@` exceptions, cosmetic rules, and native lines.
   * Returns statistics for the newly parsed source.
   */
  public static parseRulesInto(
    rawText: string,
    target: CompiledRuleSet,
    nativeNetworkLines?: string[],
    skipNetworkRules: boolean = false
  ): RuleParseStats {
    const stats: RuleParseStats = { networkCount: 0, cosmeticCount: 0, totalCount: 0 };
    if (!rawText || rawText.length === 0) { return stats; }

    const globalSeen = new Set<string>(target.globalCosmetic);
    const pathSeen = new Set<string>(target.pathSubstrings);
    const excPathSeen = new Set<string>(target.exceptionPaths);
    const nativeCosmeticBudget: NativeCosmeticBudget = { count: 0 };

    let lineStart = 0;
    const len = rawText.length;
    while (lineStart < len) {
      let lineEnd = rawText.indexOf('\n', lineStart);
      if (lineEnd < 0) { lineEnd = len; }
      const line = rawText.substring(lineStart, lineEnd).trim();
      lineStart = lineEnd + 1;

      if (line.length === 0) { continue; }
      const c0 = line.charCodeAt(0);
      if (c0 === 33 || c0 === 91) { continue; } // '!' or '['

      // Skip extended AdGuard/uBO syntax (#?#, #$#, #%#, #@?#, #@$#, #@%#)
      if (line.indexOf('#?#') >= 0 || line.indexOf('#$#') >= 0 || line.indexOf('#%#') >= 0 ||
        line.indexOf('#@?#') >= 0 || line.indexOf('#@$#') >= 0 || line.indexOf('#@%#') >= 0) {
        continue;
      }

      const cosIdx = AdBlockRuleEngine.findCosmeticDelimiter(line);
      if (cosIdx >= 0) {
        if (AdBlockRuleEngine.parseCosmeticLine(line, cosIdx, target, globalSeen, nativeNetworkLines, nativeCosmeticBudget)) {
          stats.cosmeticCount++;
          stats.totalCount++;
          target.cosmeticRuleCount++;
          target.totalRuleCount++;
        }
        continue;
      }

      if (AdBlockRuleEngine.parseNetworkLine(line, target, pathSeen, excPathSeen, nativeNetworkLines, skipNetworkRules)) {
        stats.networkCount++;
        stats.totalCount++;
        target.networkRuleCount++;
        target.totalRuleCount++;
      }
    }
    return stats;
  }

  private static parseCosmeticLine(
    line: string,
    cosIdx: number,
    target: CompiledRuleSet,
    globalSeen: Set<string>,
    nativeLines?: string[],
    nativeBudget?: NativeCosmeticBudget
  ): boolean {
    const isException = line.startsWith('#@#', cosIdx);
    const selRaw = line.substring(cosIdx + (isException ? 3 : 2));
    const selector = AdBlockRuleEngine.sanitizeCssSelector(selRaw);
    if (selector.length === 0) { return false; }

    const pushNativeCosmetic = (): void => {
      if (nativeLines && nativeBudget && nativeBudget.count < MAX_NATIVE_COSMETIC_LINES) {
        nativeLines.push(line);
        nativeBudget.count++;
      }
    };

    if (cosIdx === 0) {
      if (isException) {
        target.globalCosmeticExceptions.add(selector);
        pushNativeCosmetic();
        return true;
      }
      if (target.globalCosmetic.length < MAX_GLOBAL_COSMETIC && !globalSeen.has(selector)) {
        globalSeen.add(selector);
        target.globalCosmetic.push(selector);
        pushNativeCosmetic();
        return true;
      }
      pushNativeCosmetic();
      return false;
    }

    const domainPart = line.substring(0, cosIdx).trim().toLowerCase();
    const tokens = domainPart.split(',');
    const positives: string[] = [];
    const excludes: string[] = [];
    for (let i = 0; i < tokens.length; i++) {
      let tok = tokens[i].trim();
      if (tok.length === 0) { continue; }
      const neg = tok.charCodeAt(0) === 126; // '~'
      if (neg) { tok = tok.substring(1).trim(); }
      if (tok.startsWith('www.') && tok.length > 4) { tok = tok.substring(4); }
      if (!AdBlockRuleEngine.isValidDomainToken(tok)) { continue; }
      if (neg) { excludes.push(tok); } else { positives.push(tok); }
    }

    if (isException) {
      if (positives.length === 0) {
        target.globalCosmeticExceptions.add(selector);
        pushNativeCosmetic();
        return true;
      }
      for (let i = 0; i < positives.length; i++) {
        const d = positives[i];
        let set = target.domainCosmeticExceptions.get(d);
        if (!set) {
          if (target.domainCosmeticExceptions.size >= MAX_DOMAIN_COSMETIC_HOSTS) { continue; }
          set = new Set<string>();
          target.domainCosmeticExceptions.set(d, set);
        }
        set.add(selector);
      }
      pushNativeCosmetic();
      return true;
    }

    if (positives.length === 0) {
      if (target.globalCosmetic.length < MAX_GLOBAL_COSMETIC && !globalSeen.has(selector)) {
        globalSeen.add(selector);
        target.globalCosmetic.push(selector);
      }
      for (let i = 0; i < excludes.length; i++) {
        let set = target.domainCosmeticExceptions.get(excludes[i]);
        if (!set) {
          set = new Set<string>();
          target.domainCosmeticExceptions.set(excludes[i], set);
        }
        set.add(selector);
      }
      pushNativeCosmetic();
      return true;
    }

    let added = false;
    for (let i = 0; i < positives.length; i++) {
      const d = positives[i];
      let list = target.domainCosmetic.get(d);
      if (!list) {
        if (target.domainCosmetic.size >= MAX_DOMAIN_COSMETIC_HOSTS) { continue; }
        list = [];
        target.domainCosmetic.set(d, list);
      }
      if (list.length >= 60) { continue; }
      let exists = false;
      for (let j = 0; j < list.length; j++) {
        if (list[j].selector === selector) { exists = true; break; }
      }
      if (!exists) {
        list.push({ selector, excludes });
        added = true;
      }
    }
    if (added) { pushNativeCosmetic(); }
    return added;
  }

  private static extractPureAnchorDomain(body: string): string {
    if (!body.startsWith('||')) { return ''; }
    let rest = body.substring(2);
    if (rest.endsWith('^')) { rest = rest.substring(0, rest.length - 1); }
    if (rest.indexOf('/') >= 0 || rest.indexOf('^') >= 0 || rest.indexOf('*') >= 0 || rest.indexOf('?') >= 0) { return ''; }
    return AdBlockRuleEngine.isValidDomainToken(rest) ? rest : '';
  }

  private static parseDomainOptionList(rawDomainVal: string, includeDomains: string[], excludeDomains: string[]): boolean {
    const parts = rawDomainVal.split('|');
    let parsedAny = false;
    for (let i = 0; i < parts.length; i++) {
      let tok = parts[i].trim().toLowerCase();
      if (tok.length === 0) { continue; }
      const neg = tok.charCodeAt(0) === 126;
      if (neg) { tok = tok.substring(1).trim(); }
      if (tok.startsWith('www.') && tok.length > 4) { tok = tok.substring(4); }
      if (!AdBlockRuleEngine.isValidDomainToken(tok)) { continue; }
      parsedAny = true;
      if (neg) { excludeDomains.push(tok); } else { includeDomains.push(tok); }
    }
    return parsedAny;
  }

  private static parsePopupRuleInto(
    preBody: string,
    isException: boolean,
    thirdParty: number,
    includeDomains: string[],
    excludeDomains: string[],
    target: CompiledRuleSet
  ): boolean {
    // Fast O(1) path for pure ||domain^$popup without modifiers
    if (!isException && thirdParty === 0 && includeDomains.length === 0 && excludeDomains.length === 0) {
      const pureDomain = AdBlockRuleEngine.extractPureAnchorDomain(preBody);
      if (pureDomain.length > 0) {
        if (target.popupBlockedDomains.size < MAX_ARKTS_BLOCKED_DOMAINS) {
          target.popupBlockedDomains.add(pureDomain);
        }
        return true;
      }
    }

    let domainAnchor = '';
    let pattern = '';

    if (preBody.startsWith('||')) {
      const rest = preBody.substring(2);
      let delimIdx = -1;
      for (let i = 0; i < rest.length; i++) {
        const ch = rest.charCodeAt(i);
        if (ch === 47 || ch === 94 || ch === 63 || ch === 42) { // / ^ ? *
          delimIdx = i;
          break;
        }
      }
      if (delimIdx < 0) {
        if (!AdBlockRuleEngine.isValidDomainToken(rest)) { return false; }
        domainAnchor = rest;
      } else {
        const host = rest.substring(0, delimIdx);
        if (!AdBlockRuleEngine.isValidDomainToken(host)) { return false; }
        domainAnchor = host;
        let tail = rest.substring(delimIdx);
        if (tail.startsWith('^')) { tail = tail.substring(1); }
        pattern = tail;
      }
    } else if (preBody.startsWith('/')) {
      if (preBody.length < 4) { return false; }
      pattern = preBody;
    } else {
      return false;
    }

    const rule: PopupRule = { domainAnchor, pattern, thirdParty, includeDomains, excludeDomains };
    if (isException) {
      if (target.popupExceptions.length < MAX_ARKTS_POPUP_EXCEPTIONS) {
        target.popupExceptions.push(rule);
      }
      return true;
    }
    if (target.popupRules.length < MAX_ARKTS_POPUP_RULES) {
      target.popupRules.push(rule);
    }
    return true;
  }

  private static parseNetworkLine(
    line: string,
    target: CompiledRuleSet,
    pathSeen: Set<string>,
    excPathSeen: Set<string>,
    nativeNetworkLines?: string[],
    skipNetworkRules: boolean = false
  ): boolean {
    const isException = line.startsWith('@@');
    let body = (isException ? line.substring(2) : line).trim();
    if (body.length < 3) { return false; }

    // Detect raw regex filters BEFORE '$' option parsing (handles escaped '\/' and trailing '$' anchors)
    if (body.startsWith('/')) {
      if (AdBlockRuleEngine.isRegexFilterBody(body)) { return false; }
      const lastSlash = body.lastIndexOf('/');
      if (lastSlash > 0 && lastSlash + 1 < body.length && body.charCodeAt(lastSlash + 1) === 36) {
        const maybeRegex = body.substring(0, lastSlash + 1);
        if (AdBlockRuleEngine.isRegexFilterBody(maybeRegex)) { return false; }
      }
    }

    // Parse '$' modifier options carefully — never strip modifiers and promote to blanket L2 blocks
    const dollarIdx = body.lastIndexOf('$');
    if (dollarIdx >= 0) {
      const rawOpts = body.substring(dollarIdx + 1).toLowerCase();
      const optTokens = rawOpts.split(',');
      let hasPopup = false;
      let hasDocument = false;
      let hasDomain = false;
      let thirdParty = 0; // 1 = 3p, -1 = 1p
      let hasTypeOpt = false;
      let hasUnsupported = false;
      const includeDomains: string[] = [];
      const excludeDomains: string[] = [];

      for (let i = 0; i < optTokens.length; i++) {
        const opt = optTokens[i].trim();
        if (opt.length === 0) { continue; }
        if (opt.startsWith('redirect=') || opt.startsWith('redirect-rule=') ||
          opt.startsWith('csp=') || opt.startsWith('removeparam=') ||
          opt.startsWith('replace=') || opt.startsWith('header=') ||
          opt === 'badfilter' || opt === 'generichide' || opt === 'ghide' ||
          opt === 'elemhide' || opt === 'ehide') {
          hasUnsupported = true;
          break;
        }
        if (opt === 'popup') {
          hasPopup = true;
        } else if (opt === 'document' || opt === 'doc') {
          hasDocument = true;
        } else if (opt.startsWith('domain=')) {
          hasDomain = true;
          AdBlockRuleEngine.parseDomainOptionList(opt.substring(7), includeDomains, excludeDomains);
        } else if (opt === 'third-party' || opt === '3p') {
          thirdParty = 1;
        } else if (opt === '~third-party' || opt === '~3p' || opt === 'first-party' || opt === '1p') {
          thirdParty = -1;
        } else if (opt === 'important' || opt === 'match-case') {
          // Neutral flags that do not alter matching scope on their own
        } else {
          // Resource types (script, image, stylesheet, xmlhttprequest, subdocument, media, etc.)
          hasTypeOpt = true;
        }
      }

      if (hasUnsupported) {
        return false;
      }

      const preBody = body.substring(0, dollarIdx).trim().toLowerCase();
      if (preBody.length < 4 || AdBlockRuleEngine.isRegexFilterBody(preBody)) {
        return false;
      }

      // $document rules: block or explicitly allow top-level navigation to matching domains (main-frame only)
      if (hasDocument && !hasPopup) {
        if (hasDomain || hasTypeOpt || thirdParty !== 0) { return false; }
        const docDomain = AdBlockRuleEngine.extractPureAnchorDomain(preBody);
        if (docDomain.length === 0) { return false; }
        if (isException) {
          if (target.documentExceptionDomains.size < MAX_ARKTS_BLOCKED_DOMAINS) {
            target.documentExceptionDomains.add(docDomain);
          }
        } else if (target.documentBlockedDomains.size < MAX_ARKTS_BLOCKED_DOMAINS) {
          target.documentBlockedDomains.add(docDomain);
        }
        return true;
      }

      // $popup rules: NEVER insert into blockedDomains or nativeLines (prevents whole-site breakage);
      // fully supports ||domain^$popup, ||domain/path*$popup, /path*$popup, @@...$popup, 3p/1p & domain=
      if (hasPopup) {
        if (hasTypeOpt) { return false; }
        if (hasDomain && includeDomains.length === 0 && excludeDomains.length === 0) { return false; }
        return AdBlockRuleEngine.parsePopupRuleInto(
          preBody, isException, thirdParty, includeDomains, excludeDomains, target
        );
      }

      // Rules with domain=, resource types, or first-party/~third-party: keep intact for C++ native engine ONLY
      if (hasDomain || hasTypeOpt || thirdParty === -1) {
        if (line.indexOf(' ') < 0) {
          if (nativeNetworkLines) { nativeNetworkLines.push(line); }
          return true;
        }
        return false;
      }

      // Pure $third-party / $3p rule (no domain= or resource-type restriction)
      if (thirdParty === 1) {
        if (!isException && !skipNetworkRules) {
          const tpDomain = AdBlockRuleEngine.extractPureAnchorDomain(preBody);
          if (tpDomain.length > 0 && target.thirdPartyBlockedDomains.size < MAX_ARKTS_BLOCKED_DOMAINS) {
            target.thirdPartyBlockedDomains.add(tpDomain);
          }
        }
        if (nativeNetworkLines && line.indexOf(' ') < 0) { nativeNetworkLines.push(line); }
        return true;
      }

      // Only neutral flags (e.g. $important) -> forward intact to native engine safely
      if (line.indexOf(' ') < 0) {
        if (nativeNetworkLines) { nativeNetworkLines.push(line); }
        return true;
      }
      return false;
    }

    body = body.toLowerCase();
    if (body.length < 4) { return false; }

    // Domain-anchored rule: ||domain^ or ||domain/path
    if (body.startsWith('||')) {
      let rest = body.substring(2);
      if (rest.endsWith('^')) { rest = rest.substring(0, rest.length - 1); }
      const slashIdx = rest.indexOf('/');
      const caretIdx = rest.indexOf('^');
      const starIdx = rest.indexOf('*');

      if (slashIdx < 0 && caretIdx < 0 && starIdx < 0) {
        if (!AdBlockRuleEngine.isValidDomainToken(rest)) { return false; }
        if (isException) {
          target.exceptionDomains.add(rest);
          if (nativeNetworkLines) { nativeNetworkLines.push(`@@||${rest}^`); }
          return true;
        }
        if (!skipNetworkRules && target.blockedDomains.size < MAX_ARKTS_BLOCKED_DOMAINS) {
          target.blockedDomains.add(rest);
        }
        if (nativeNetworkLines) { nativeNetworkLines.push(`||${rest}^`); }
        return true;
      }

      if (slashIdx > 0 && starIdx < 0) {
        const host = rest.substring(0, slashIdx);
        let pathPart = rest.substring(slashIdx);
        if (pathPart.endsWith('^')) { pathPart = pathPart.substring(0, pathPart.length - 1); }
        if (!AdBlockRuleEngine.isValidDomainToken(host) || pathPart.length < 2) { return false; }
        if (isException) {
          let list = target.hostPathExceptions.get(host);
          if (!list) { list = []; target.hostPathExceptions.set(host, list); }
          if (list.indexOf(pathPart) < 0 && list.length < 32) { list.push(pathPart); }
          if (nativeNetworkLines) { nativeNetworkLines.push(`@@||${host}${pathPart}`); }
          return true;
        }
        if (!skipNetworkRules) {
          let list = target.hostPathBlocks.get(host);
          if (!list) { list = []; target.hostPathBlocks.set(host, list); }
          if (list.indexOf(pathPart) < 0 && list.length < 32) { list.push(pathPart); }
        }
        if (nativeNetworkLines) { nativeNetworkLines.push(`||${host}${pathPart}`); }
        return true;
      }

      // Wildcard domain rule: forward to native C++ EasyList engine safely
      if (nativeNetworkLines) { nativeNetworkLines.push(line); }
      return true;
    }

    // Path substring rule (e.g. /pagead/, /adserver/, /cpro/ui/)
    if (body.startsWith('/') && body.indexOf('*') < 0 && body.indexOf('^') < 0 && body.indexOf('|') < 0) {
      if (isException) {
        if (!excPathSeen.has(body) && target.exceptionPaths.length < 200) {
          excPathSeen.add(body);
          target.exceptionPaths.push(body);
        }
        if (nativeNetworkLines) { nativeNetworkLines.push(`@@${body}`); }
        return true;
      }
      if (!skipNetworkRules && !pathSeen.has(body) && target.pathSubstrings.length < MAX_ARKTS_PATH_RULES) {
        pathSeen.add(body);
        target.pathSubstrings.push(body);
      }
      if (nativeNetworkLines) { nativeNetworkLines.push(body); }
      return true;
    }

    // Other valid EasyList network lines: delegate to ArkWeb C++ engine
    if (nativeNetworkLines && body.indexOf(' ') < 0) {
      nativeNetworkLines.push(line);
      return true;
    }
    return false;
  }

  /**
   * Pure deterministic ArkTS L2 request matcher: strictly follows CompiledRuleSet
   * (zero hardcoded port/IP/keyword heuristics).
   */
  public static shouldBlockNetworkRequest(
    ruleSet: CompiledRuleSet,
    requestUrl: string,
    pageUrl: string
  ): boolean {
    const schemeEnd = AdBlockRuleEngine.getHttpSchemeEnd(requestUrl);
    if (schemeEnd < 0) { return false; }

    const lowerUrl = requestUrl.toLowerCase();
    const hostEnd = AdBlockRuleEngine.extractHttpHostEnd(lowerUrl, schemeEnd);
    const host = AdBlockRuleEngine.cleanHost(lowerUrl.substring(schemeEnd, hostEnd));
    if (host.length === 0) { return false; }

    const pathPart = AdBlockRuleEngine.extractPathBeforeQuery(lowerUrl, hostEnd);

    // 1. Check network exceptions (@@||domain^, @@||host/path, @@/path)
    if (ruleSet.exceptionDomains.size > 0 && AdBlockRuleEngine.findSuffixInSet(host, ruleSet.exceptionDomains).length > 0) {
      return false;
    }
    if (pathPart.length > 0 && ruleSet.hostPathExceptions.size > 0) {
      const matchedExcHost = AdBlockRuleEngine.findMatchingMapKey(host, ruleSet.hostPathExceptions);
      if (matchedExcHost.length > 0) {
        const excPaths = ruleSet.hostPathExceptions.get(matchedExcHost);
        if (excPaths) {
          for (let i = 0; i < excPaths.length; i++) {
            if (pathPart.indexOf(excPaths[i]) >= 0) { return false; }
          }
        }
      }
    }
    if (pathPart.length > 0 && ruleSet.exceptionPaths.length > 0) {
      for (let i = 0; i < ruleSet.exceptionPaths.length; i++) {
        if (pathPart.indexOf(ruleSet.exceptionPaths[i]) >= 0) { return false; }
      }
    }

    // 2. O(1) blocked domain suffix match
    if (AdBlockRuleEngine.findSuffixInSet(host, ruleSet.blockedDomains).length > 0) {
      return true;
    }

    // 3. O(1) $third-party blocked domain match (only when cross-eTLD+1)
    if (pageUrl.length > 0 && ruleSet.thirdPartyBlockedDomains.size > 0) {
      const pageHost = AdBlockRuleEngine.extractHost(pageUrl);
      if (pageHost.length > 0 && !AdBlockRuleEngine.isSameSite(host, pageHost) &&
        AdBlockRuleEngine.findSuffixInSet(host, ruleSet.thirdPartyBlockedDomains).length > 0) {
        return true;
      }
    }

    // 4. Host + path block match (strictly on path segment before '?' / '#')
    if (pathPart.length > 0 && ruleSet.hostPathBlocks.size > 0) {
      const matchedHost = AdBlockRuleEngine.findMatchingMapKey(host, ruleSet.hostPathBlocks);
      if (matchedHost.length > 0) {
        const paths = ruleSet.hostPathBlocks.get(matchedHost);
        if (paths) {
          for (let i = 0; i < paths.length; i++) {
            if (pathPart.indexOf(paths[i]) >= 0) { return true; }
          }
        }
      }
    }

    // 5. Path substring rules (strictly on path segment, never matching query params)
    if (pathPart.length > 0 && ruleSet.pathSubstrings.length > 0) {
      for (let i = 0; i < ruleSet.pathSubstrings.length; i++) {
        if (pathPart.indexOf(ruleSet.pathSubstrings[i]) >= 0) { return true; }
      }
    }

    return false;
  }

  public static isDocumentExplicitlyAllowed(ruleSet: CompiledRuleSet, targetUrl: string): boolean {
    const host = AdBlockRuleEngine.extractHost(targetUrl);
    if (host.length === 0) { return false; }
    if (ruleSet.documentExceptionDomains.size > 0 && AdBlockRuleEngine.findSuffixInSet(host, ruleSet.documentExceptionDomains).length > 0) {
      return true;
    }
    return AdBlockRuleEngine.isRequestExplicitlyAllowed(ruleSet, targetUrl);
  }

  /**
   * Pure $document rule matcher for top-level navigations (onLoadIntercept main frame).
   * Tackles click-hijack ads that set window.location.href = adUrl (no window.open, so $popup can't see it).
   */
  public static shouldBlockDocumentNavigation(ruleSet: CompiledRuleSet, targetUrl: string): boolean {
    if (ruleSet.documentBlockedDomains.size === 0) { return false; }
    const host = AdBlockRuleEngine.extractHost(targetUrl);
    if (host.length === 0) { return false; }
    if (AdBlockRuleEngine.isDocumentExplicitlyAllowed(ruleSet, targetUrl)) {
      return false;
    }
    return AdBlockRuleEngine.findSuffixInSet(host, ruleSet.documentBlockedDomains).length > 0;
  }

  private static matchesPopupRule(
    rule: PopupRule,
    targetHost: string,
    targetPathAndQuery: string,
    sourceHost: string
  ): boolean {
    if (rule.thirdParty !== 0) {
      if (sourceHost.length === 0) { return false; }
      const sameSite = AdBlockRuleEngine.isSameSite(targetHost, sourceHost);
      if (rule.thirdParty === 1 && sameSite) { return false; }
      if (rule.thirdParty === -1 && !sameSite) { return false; }
    }
    if (rule.includeDomains.length > 0 || rule.excludeDomains.length > 0) {
      const normSource = sourceHost.startsWith('www.') && sourceHost.length > 4 ? sourceHost.substring(4) : sourceHost;
      if (rule.includeDomains.length > 0) {
        let hit = false;
        for (let i = 0; i < rule.includeDomains.length; i++) {
          if (AdBlockRuleEngine.isDomainMatch(normSource, rule.includeDomains[i])) { hit = true; break; }
        }
        if (!hit) { return false; }
      }
      for (let i = 0; i < rule.excludeDomains.length; i++) {
        if (AdBlockRuleEngine.isDomainMatch(normSource, rule.excludeDomains[i])) { return false; }
      }
    }
    if (rule.domainAnchor.length > 0) {
      if (!AdBlockRuleEngine.isDomainMatch(targetHost, rule.domainAnchor)) { return false; }
      if (rule.pattern.length === 0) { return true; }
      return AdBlockRuleEngine.matchEasyListPattern(targetPathAndQuery, rule.pattern, true);
    }
    return AdBlockRuleEngine.matchEasyListPattern(targetPathAndQuery, rule.pattern, false);
  }

  /**
   * Pure rule-driven popup matcher for onWindowNew:
   * Evaluates @@ exceptions -> @@...$popup exceptions -> ||domain^$popup -> general $popup rules
   * -> general EasyList network rules.
   */
  public static shouldBlockPopupByRules(
    ruleSet: CompiledRuleSet,
    targetUrl: string,
    sourcePageUrl: string
  ): boolean {
    const schemeEnd = AdBlockRuleEngine.getHttpSchemeEnd(targetUrl);
    if (schemeEnd < 0) { return false; }
    const lowerUrl = targetUrl.toLowerCase();
    const hostEnd = AdBlockRuleEngine.extractHttpHostEnd(lowerUrl, schemeEnd);
    const targetHost = AdBlockRuleEngine.cleanHost(lowerUrl.substring(schemeEnd, hostEnd));
    if (targetHost.length === 0) { return false; }

    const sourceHost = sourcePageUrl.length > 0 ? AdBlockRuleEngine.extractHost(sourcePageUrl) : '';
    const pathAndQuery = AdBlockRuleEngine.extractPathAndQuery(lowerUrl, hostEnd);

    // 1. Check general & $popup exceptions first
    if (ruleSet.exceptionDomains.size > 0 && AdBlockRuleEngine.findSuffixInSet(targetHost, ruleSet.exceptionDomains).length > 0) {
      return false;
    }
    for (let i = 0; i < ruleSet.popupExceptions.length; i++) {
      if (AdBlockRuleEngine.matchesPopupRule(ruleSet.popupExceptions[i], targetHost, pathAndQuery, sourceHost)) {
        return false;
      }
    }
    if (AdBlockRuleEngine.isRequestExplicitlyAllowed(ruleSet, targetUrl)) {
      return false;
    }

    // 2. O(1) ||domain^$popup match
    if (ruleSet.popupBlockedDomains.size > 0 && AdBlockRuleEngine.findSuffixInSet(targetHost, ruleSet.popupBlockedDomains).length > 0) {
      return true;
    }

    // 3. Structured EasyList $popup rules (domain/path/wildcard/3p/1p/domain=)
    for (let i = 0; i < ruleSet.popupRules.length; i++) {
      if (AdBlockRuleEngine.matchesPopupRule(ruleSet.popupRules[i], targetHost, pathAndQuery, sourceHost)) {
        return true;
      }
    }

    // 4. General network ad rules (e.g. popup directly targeting ||popads.net^ or ||doubleclick.net^)
    return AdBlockRuleEngine.shouldBlockNetworkRequest(ruleSet, targetUrl, sourcePageUrl);
  }

  public static isPopupExplicitlyAllowed(ruleSet: CompiledRuleSet, targetUrl: string, sourcePageUrl: string): boolean {
    const schemeEnd = AdBlockRuleEngine.getHttpSchemeEnd(targetUrl);
    if (schemeEnd < 0) { return false; }
    const lowerUrl = targetUrl.toLowerCase();
    const hostEnd = AdBlockRuleEngine.extractHttpHostEnd(lowerUrl, schemeEnd);
    const targetHost = AdBlockRuleEngine.cleanHost(lowerUrl.substring(schemeEnd, hostEnd));
    if (targetHost.length === 0) { return false; }
    if (ruleSet.exceptionDomains.size > 0 && AdBlockRuleEngine.findSuffixInSet(targetHost, ruleSet.exceptionDomains).length > 0) {
      return true;
    }
    if (ruleSet.popupExceptions.length > 0) {
      const sourceHost = sourcePageUrl.length > 0 ? AdBlockRuleEngine.extractHost(sourcePageUrl) : '';
      const pathAndQuery = AdBlockRuleEngine.extractPathAndQuery(lowerUrl, hostEnd);
      for (let i = 0; i < ruleSet.popupExceptions.length; i++) {
        if (AdBlockRuleEngine.matchesPopupRule(ruleSet.popupExceptions[i], targetHost, pathAndQuery, sourceHost)) {
          return true;
        }
      }
    }
    return AdBlockRuleEngine.isRequestExplicitlyAllowed(ruleSet, targetUrl);
  }

  public static isRequestExplicitlyAllowed(ruleSet: CompiledRuleSet, requestUrl: string): boolean {
    const schemeEnd = AdBlockRuleEngine.getHttpOrWsSchemeEnd(requestUrl);
    if (schemeEnd < 0) { return false; }
    const lowerUrl = requestUrl.toLowerCase();
    const hostEnd = AdBlockRuleEngine.extractHttpHostEnd(lowerUrl, schemeEnd);
    const host = AdBlockRuleEngine.cleanHost(lowerUrl.substring(schemeEnd, hostEnd));
    if (host.length === 0) { return false; }
    if (ruleSet.exceptionDomains.size > 0 && AdBlockRuleEngine.findSuffixInSet(host, ruleSet.exceptionDomains).length > 0) {
      return true;
    }
    const pathPart = AdBlockRuleEngine.extractPathBeforeQuery(lowerUrl, hostEnd);
    if (pathPart.length > 0 && ruleSet.hostPathExceptions.size > 0) {
      const matchedExcHost = AdBlockRuleEngine.findMatchingMapKey(host, ruleSet.hostPathExceptions);
      if (matchedExcHost.length > 0) {
        const excPaths = ruleSet.hostPathExceptions.get(matchedExcHost);
        if (excPaths) {
          for (let i = 0; i < excPaths.length; i++) {
            if (pathPart.indexOf(excPaths[i]) >= 0) { return true; }
          }
        }
      }
    }
    if (pathPart.length > 0 && ruleSet.exceptionPaths.length > 0) {
      for (let i = 0; i < ruleSet.exceptionPaths.length; i++) {
        if (pathPart.indexOf(ruleSet.exceptionPaths[i]) >= 0) { return true; }
      }
    }
    return false;
  }

  private static findMatchingMapKey<V>(host: string, map: Map<string, V>): string {
    if (map.has(host)) { return host; }
    for (let dot = host.indexOf('.'); dot >= 0 && dot < host.length - 1; dot = host.indexOf('.', dot + 1)) {
      const p = host.substring(dot + 1);
      if (p.indexOf('.') < 0) { break; }
      if (map.has(p)) { return p; }
    }
    return '';
  }

  public static isSameSite(hostA: string, hostB: string): boolean {
    const a = AdBlockRuleEngine.cleanHost(hostA.trim().toLowerCase());
    const b = AdBlockRuleEngine.cleanHost(hostB.trim().toLowerCase());
    if (a.length === 0 || b.length === 0) { return false; }
    if (a === b) { return true; }
    return AdBlockRuleEngine.extractRegistrableDomain(a) === AdBlockRuleEngine.extractRegistrableDomain(b);
  }

  /**
   * Collects all cosmetic CSS selectors active for a specific page host,
   * applying both global and domain-scoped exceptions (#@#).
   */
  public static getCosmeticSelectorsForHost(
    ruleSet: CompiledRuleSet,
    rawHost: string,
    includeGlobal: boolean = true
  ): string[] {
    const host = AdBlockRuleEngine.normalizeHost(rawHost);
    if (host.length === 0) { return []; }

    const excluded = new Set<string>(ruleSet.globalCosmeticExceptions);
    const collectExceptions = (d: string): void => {
      const set = ruleSet.domainCosmeticExceptions.get(d);
      if (set) { set.forEach((s: string) => { excluded.add(s); }); }
    };
    collectExceptions(host);
    for (let dot = host.indexOf('.'); dot >= 0 && dot < host.length - 1; dot = host.indexOf('.', dot + 1)) {
      const p = host.substring(dot + 1);
      if (p.indexOf('.') < 0) { break; }
      collectExceptions(p);
    }

    const out: string[] = [];
    const seen = new Set<string>();
    if (includeGlobal) {
      for (let i = 0; i < ruleSet.globalCosmetic.length; i++) {
        const sel = ruleSet.globalCosmetic[i];
        if (!excluded.has(sel) && !seen.has(sel)) {
          seen.add(sel);
          out.push(sel);
        }
      }
    } else if (ruleSet.globalCosmetic.length > MAX_INLINE_GLOBAL_COSMETIC) {
      for (let i = MAX_INLINE_GLOBAL_COSMETIC; i < ruleSet.globalCosmetic.length; i++) {
        const sel = ruleSet.globalCosmetic[i];
        if (!excluded.has(sel) && !seen.has(sel)) {
          seen.add(sel);
          out.push(sel);
        }
      }
    }

    const collectDomain = (d: string): void => {
      const entries = ruleSet.domainCosmetic.get(d);
      if (!entries) { return; }
      for (let i = 0; i < entries.length; i++) {
        const ent = entries[i];
        if (excluded.has(ent.selector) || seen.has(ent.selector)) { continue; }
        let blockedByNeg = false;
        for (let j = 0; j < ent.excludes.length; j++) {
          if (AdBlockRuleEngine.isDomainMatch(host, ent.excludes[j])) { blockedByNeg = true; break; }
        }
        if (!blockedByNeg) {
          seen.add(ent.selector);
          out.push(ent.selector);
        }
      }
    };
    collectDomain(host);
    for (let dot = host.indexOf('.'); dot >= 0 && dot < host.length - 1; dot = host.indexOf('.', dot + 1)) {
      const p = host.substring(dot + 1);
      if (p.indexOf('.') < 0) { break; }
      collectDomain(p);
    }

    return out;
  }

  /**
   * Formats selectors into resilient CSS where each rule is isolated so
   * one unsupported pseudo-class never invalidates valid rules.
   */
  public static compileSelectorsToCss(selectors: string[]): string {
    if (selectors.length === 0) { return ''; }
    const chunks: string[] = [];
    for (let i = 0; i < selectors.length; i++) {
      const sel = AdBlockRuleEngine.sanitizeCssSelector(selectors[i]);
      if (sel.length > 0) {
        chunks.push(`${sel}{display:none!important;visibility:hidden!important;pointer-events:none!important;}`);
      }
    }
    return chunks.join('\n');
  }

  /**
   * Computes fast 32-bit FNV-1a hex digest to avoid redundant ArkWeb setAdsBlockRules calls.
   */
  public static fnv1aHash(input: string): string {
    let h = 0x811c9dc5;
    for (let i = 0; i < input.length; i++) {
      h ^= input.charCodeAt(i);
      h = Math.imul(h, 0x01000193) >>> 0;
    }
    return h.toString(16);
  }

  /**
   * Builds a minimal, zero-overhead document-start script strictly for standard
   * EasyList Cosmetic CSS hiding (## / #@#). Zero MutationObservers, zero event listeners.
   */
  public static buildDocumentStartScript(cfg: AdBlockScriptConfig): string {
    const safeCfg = JSON.stringify({
      wl: cfg.whitelistHosts,
      gs: cfg.globalSelectors.slice(0, MAX_INLINE_GLOBAL_COSMETIC),
      ge: cfg.globalExceptionSelectors.slice(0, 120),
      ds: cfg.inlineDomainSelectors,
      de: cfg.inlineDomainExceptions
    });

    return `(function(){
if(window.__mollyAbInit)return;window.__mollyAbInit=1;
var C=${safeCfg};
var host=(location.hostname||'').toLowerCase();
if(!host||location.protocol==='about:'||location.protocol==='data:'||location.protocol==='file:')return;
if(host.indexOf('www.')===0&&host.length>4)host=host.slice(4);
function matchDom(h,p){return h===p||(h.length>p.length&&h.slice(-p.length)===p&&h.charCodeAt(h.length-p.length-1)===46);}
for(var i=0;i<C.wl.length;i++){if(matchDom(host,C.wl[i]))return;}
var exc={};
for(var i=0;i<C.ge.length;i++)exc[C.ge[i]]=1;
function collectMap(map,fn){
  if(!map)return;
  if(map[host])fn(map[host]);
  for(var d=host.indexOf('.');d>=0&&d<host.length-1;d=host.indexOf('.',d+1)){
    var p=host.slice(d+1);if(p.indexOf('.')<0)break;
    if(map[p])fn(map[p]);
  }
}
collectMap(C.de,function(arr){for(var k=0;k<arr.length;k++)exc[arr[k]]=1;});
var sels=[];var seen={};
function addSels(arr){
  for(var k=0;k<arr.length;k++){
    var s=arr[k];if(!s||exc[s]||seen[s])continue;seen[s]=1;sels.push(s);
  }
}
addSels(C.gs);
collectMap(C.ds,addSels);
function applyCss(id,cssText){
  try{
    var el=document.getElementById(id);
    if(!cssText){if(el)el.remove();return;}
    var root=document.head||document.documentElement;
    if(!root)return;
    if(!el){
      el=document.createElement('style');
      el.id=id;
      el.type='text/css';
      root.appendChild(el);
    }
    el.textContent=cssText;
  }catch(e){}
}
if(sels.length>0){
  var blocks=[];
  for(var i=0;i<sels.length;i++)blocks.push(sels[i]+'{display:none!important;visibility:hidden!important;pointer-events:none!important;}');
  applyCss('__molly_ab_css',blocks.join('\\n'));
}
window.__mollyAbInjectHostCss=function(cssText){applyCss('__molly_ab_host_css',cssText);};
window.__mollyAbStop=function(){
  window.__mollyAbInit=0;
  try{var s1=document.getElementById('__molly_ab_css');if(s1)s1.remove();}catch(e){}
  try{var s2=document.getElementById('__molly_ab_host_css');if(s2)s2.remove();}catch(e){}
  try{var s3=document.getElementById('__molly_ab_picked_css');if(s3)s3.remove();}catch(e){}
};
})();`;
  }

  /**
   * Builds the interactive visual Element Picker script injected on-demand when the user
   * taps「隐藏页面元素」. Supports scroll-safe touch selection, viewport scroll/resize tracking,
   * safe CSS identifier escaping, and clean back-press teardown.
   */
  public static buildElementPickerScript(bridgeName: string): string {
    const safeBridge = JSON.stringify(bridgeName);
    const pickerTitle = JSON.stringify(tr('点按网页中要隐藏的广告或浮层', 'Tap an ad or overlay to hide'));
    const pickerHint = JSON.stringify(tr('可正常滑动滚屏，轻点目标后微调父级并确认隐藏', 'Scroll normally, tap an element, adjust parent, then hide'));
    const cancelLabel = JSON.stringify(tr('取消', 'Cancel'));
    const parentLabel = JSON.stringify(tr('选父级', 'Parent'));
    const confirmLabel = JSON.stringify(tr('隐藏此元素', 'Hide Element'));
    const rulePrefix = JSON.stringify(tr('规则：', 'Rule: '));
    const invalidRuleText = JSON.stringify(tr('无法生成有效规则', 'Cannot generate a valid rule'));
    return `(function(){
if(window.__mollyPickerCleanup){window.__mollyPickerCleanup();return;}
var BR=${safeBridge};
var host=(location.hostname||'').toLowerCase();
if(host.indexOf('www.')===0&&host.length>4)host=host.slice(4);
if(!host||!document.body)return;
var target=null;
var box=document.createElement('div');
box.id='__molly_picker_box';
box.style.cssText='position:fixed;z-index:2147483646;pointer-events:none;border:2px solid #1A73E8;background:rgba(26,115,232,0.18);border-radius:6px;transition:all 90ms ease-out;display:none;box-sizing:border-box;';
var hud=document.createElement('div');
hud.id='__molly_picker_hud';
hud.style.cssText='position:fixed;left:12px;right:12px;bottom:calc(env(safe-area-inset-bottom, 0px) + 28px);z-index:2147483647;background:rgba(28,30,36,0.94);color:#FFF;border-radius:16px;padding:12px 14px;font-family:-apple-system,BlinkMacSystemFont,sans-serif;font-size:13px;box-shadow:0 8px 28px rgba(0,0,0,0.38);backdrop-filter:blur(12px);display:flex;flex-direction:column;gap:10px;max-width:440px;margin:0 auto;';
var info=document.createElement('div');
info.style.cssText='display:flex;flex-direction:column;gap:2px;';
var title=document.createElement('div');
title.textContent=${pickerTitle};
title.style.cssText='font-weight:600;font-size:13.5px;color:#FFF;';
var selEl=document.createElement('div');
selEl.textContent=${pickerHint};
selEl.style.cssText='font-size:11.5px;color:rgba(255,255,255,0.72);overflow:hidden;text-overflow:ellipsis;white-space:nowrap;';
info.appendChild(title);info.appendChild(selEl);
var row=document.createElement('div');
row.style.cssText='display:flex;gap:8px;justify-content:flex-end;align-items:center;';
function mkBtn(txt,bg,fg){
  var b=document.createElement('button');
  b.type='button';b.textContent=txt;
  b.style.cssText='border:none;border-radius:14px;padding:7px 13px;font-size:12.5px;font-weight:500;background:'+bg+';color:'+fg+';cursor:pointer;';
  return b;
}
var btnCancel=mkBtn(${cancelLabel},'rgba(255,255,255,0.14)','#FFF');
var btnParent=mkBtn(${parentLabel},'rgba(255,255,255,0.14)','#FFF');
var btnConfirm=mkBtn(${confirmLabel},'#1A73E8','#FFF');
btnParent.disabled=true;btnParent.style.opacity='0.45';
btnConfirm.disabled=true;btnConfirm.style.opacity='0.45';
row.appendChild(btnCancel);row.appendChild(btnParent);row.appendChild(btnConfirm);
hud.appendChild(info);hud.appendChild(row);
document.documentElement.appendChild(box);
document.documentElement.appendChild(hud);
function report(obj){
  try{var b=window[BR];if(b&&typeof b.report==='function')b.report(JSON.stringify(obj));}catch(err){}
}
function escIdent(s){
  if(window.CSS&&typeof CSS.escape==='function')return CSS.escape(s);
  var out=s.replace(/([^a-zA-Z0-9_-])/g,'\\\\$1');
  if(/^\\d/.test(out))out='\\\\3'+out.charAt(0)+' '+out.slice(1);
  else if(/^-\\d/.test(out))out='-\\\\3'+out.charAt(1)+' '+out.slice(2);
  return out;
}
function isSafeId(id){return id&&id.length>=2&&id.length<=48&&!/^\\d+$/.test(id)&&id.indexOf('__molly_')!==0;}
var BAD_CLS={
  active:1,show:1,open:1,hide:1,hidden:1,visible:1,hover:1,focus:1,selected:1,current:1,on:1,off:1,
  fixed:1,sticky:1,absolute:1,relative:1,flex:1,grid:1,block:1,inline:1,'w-full':1,'h-full':1,
  'inset-0':1,'bottom-0':1,'top-0':1,'left-0':1,'right-0':1,container:1,wrapper:1,row:1,col:1
};
function isSafeCandidate(cand){
  try{
    var list=document.querySelectorAll(cand);
    if(list.length===0||list.length>4)return false;
    for(var i=0;i<list.length;i++){
      var m=list[i];
      var tn=(m.tagName||'').toLowerCase();
      if(tn==='nav'||tn==='header'||tn==='main'||tn==='footer'||tn==='body'||tn==='html')return false;
      if(m.querySelector&&m.querySelector('nav,header,main,footer'))return false;
    }
    return true;
  }catch(e){return false;}
}
function buildSel(el){
  if(!el||el===document.body||el===document.documentElement)return '';
  if(isSafeId(el.id)){
    var idCand='#'+escIdent(el.id);
    if(isSafeCandidate(idCand))return idCand;
  }
  var tag=(el.tagName||'div').toLowerCase();
  var cls=[];
  if(el.classList&&el.classList.length>0){
    for(var i=0;i<el.classList.length&&cls.length<2;i++){
      var c=el.classList[i];
      var cl=c?c.toLowerCase():'';
      if(c&&c.length>=2&&c.length<=40&&!BAD_CLS[cl]&&!/^z-\\d+$/i.test(c)&&c.indexOf('__molly_')!==0){
        cls.push('.'+escIdent(c));
      }
    }
  }
  if(cls.length>0){
    var cand=tag+cls.join('');
    if(isSafeCandidate(cand))return cand;
  }
  var parts=[];var cur=el;var depth=0;
  while(cur&&cur!==document.body&&cur!==document.documentElement&&depth<3){
    if(isSafeId(cur.id)){parts.unshift('#'+escIdent(cur.id));break;}
    var t=(cur.tagName||'div').toLowerCase();
    var p=cur.parentElement;
    if(p){
      var idx=1,sib=cur.previousElementSibling;
      while(sib){if(sib.tagName===cur.tagName)idx++;sib=sib.previousElementSibling;}
      parts.unshift(t+':nth-of-type('+idx+')');
    }else{parts.unshift(t);}
    cur=p;depth++;
  }
  return parts.join(' > ');
}
function updateBox(){
  if(!target||!target.isConnected){box.style.display='none';return;}
  var r=target.getBoundingClientRect();
  box.style.display='block';
  box.style.left=r.left+'px';
  box.style.top=r.top+'px';
  box.style.width=Math.max(8,r.width)+'px';
  box.style.height=Math.max(8,r.height)+'px';
}
function selectEl(el){
  if(!el||el===document.body||el===document.documentElement)return;
  target=el;
  updateBox();
  var s=buildSel(el);
  selEl.textContent=s?(${rulePrefix}+host+'##'+s):${invalidRuleText};
  btnConfirm.disabled=!s;btnConfirm.style.opacity=s?'1':'0.45';
  var hasParent=!!(el.parentElement&&el.parentElement!==document.body&&el.parentElement!==document.documentElement);
  btnParent.disabled=!hasParent;btnParent.style.opacity=hasParent?'1':'0.45';
}
function isPickerNode(n){return n&&(n===hud||hud.contains(n)||n===box);}
var touchStartX=0,touchStartY=0,touchMoved=false,suppressClickUntil=0;
function onTouchStart(e){
  if(isPickerNode(e.target))return;
  if(!e.touches||e.touches.length!==1){touchMoved=true;return;}
  touchMoved=false;
  touchStartX=e.touches[0].clientX;
  touchStartY=e.touches[0].clientY;
}
function onTouchMove(e){
  if(touchMoved||!e.touches||e.touches.length!==1)return;
  var dx=e.touches[0].clientX-touchStartX;
  var dy=e.touches[0].clientY-touchStartY;
  if(dx*dx+dy*dy>100)touchMoved=true;
}
function onTouchEnd(e){
  if(isPickerNode(e.target))return;
  if(touchMoved)return;
  if(!e.changedTouches||e.changedTouches.length===0)return;
  var t=e.changedTouches[0];
  var dx=t.clientX-touchStartX,dy=t.clientY-touchStartY;
  if(dx*dx+dy*dy>100)return;
  e.preventDefault();e.stopPropagation();
  suppressClickUntil=Date.now()+450;
  var el=document.elementFromPoint(t.clientX,t.clientY);
  if(el&&!isPickerNode(el))selectEl(el);
}
function onClick(e){
  if(isPickerNode(e.target))return;
  e.preventDefault();e.stopPropagation();
  if(Date.now()<suppressClickUntil)return;
  var el=document.elementFromPoint(e.clientX,e.clientY)||e.target;
  if(el&&!isPickerNode(el))selectEl(el);
}
function onViewportChange(){if(target)updateBox();}
function cleanup(notifyHost){
  document.removeEventListener('touchstart',onTouchStart,true);
  document.removeEventListener('touchmove',onTouchMove,true);
  document.removeEventListener('touchend',onTouchEnd,true);
  document.removeEventListener('click',onClick,true);
  window.removeEventListener('scroll',onViewportChange,true);
  window.removeEventListener('resize',onViewportChange);
  try{box.remove();}catch(e){}
  try{hud.remove();}catch(e){}
  window.__mollyPickerCleanup=null;
  if(notifyHost)report({type:'pickerClosed'});
}
window.__mollyPickerCleanup=function(){cleanup(false);};
btnCancel.addEventListener('click',function(){cleanup(true);});
btnParent.addEventListener('click',function(){if(target&&target.parentElement)selectEl(target.parentElement);});
btnConfirm.addEventListener('click',function(){
  if(!target)return;
  var s=buildSel(target);
  if(!s)return;
  try{
    var root=document.head||document.documentElement;
    if(root){
      var st=document.getElementById('__molly_ab_picked_css');
      if(!st){st=document.createElement('style');st.id='__molly_ab_picked_css';st.type='text/css';root.appendChild(st);}
      st.textContent+='\\n'+s+'{display:none!important;visibility:hidden!important;pointer-events:none!important;}';
    }
  }catch(e){}
  report({type:'pickRule',host:host,selector:s});
  cleanup(false);
});
document.addEventListener('touchstart',onTouchStart,{capture:true,passive:true});
document.addEventListener('touchmove',onTouchMove,{capture:true,passive:true});
document.addEventListener('touchend',onTouchEnd,{capture:true,passive:false});
document.addEventListener('click',onClick,true);
window.addEventListener('scroll',onViewportChange,{capture:true,passive:true});
window.addEventListener('resize',onViewportChange,{passive:true});
})();`;
  }
}

/**
 * Self-contained `@Concurrent` taskpool worker that compiles multi-MB EasyList
 * subscriptions off the UI main thread:
 * - Assembles `combined_easylist.txt` text + 32-bit FNV-1a digest for ArkWeb C++ AdsBlockManager
 * - Pre-filters subscription rules into compact `subEssentialText` ($popup + @@ exceptions +
 *   surviving ##/#@# cosmetic rules) and optional `subNetworkText` (omitted when
 *   `skipSubscriptionNetworkRules` is true), cutting main-thread parse work by 90%+ with
 *   zero Set/Map structured-clone overhead.
 *
 * Strictly zero module-scope references inside body to satisfy ArkTS `@Concurrent` verification.
 */
@Concurrent
export function compileAdBlockRulesWorker(
  builtinRawText: string,
  subRawTexts: string[],
  customRules: string[],
  skipSubscriptionNetworkRules: boolean
): AdBlockWorkerCompileResult {
  const MAX_BLOCKED_DOMAINS: number = 40000;
  const MAX_POPUP_RULES: number = 2000;
  const MAX_POPUP_EXCEPTIONS: number = 1000;
  const MAX_PATH_RULES: number = 600;
  const MAX_EXC_PATHS: number = 200;
  const MAX_GLOBAL_COS: number = 500;
  const MAX_DOMAIN_COS_HOSTS: number = 15000;
  const MAX_NATIVE_COS: number = 25000;
  const ROOT_RE: RegExp = /^(?:html|body|head|:root|\*)(?:\s*[,>+~]\s*(?:html|body|head|:root|\*))*$/i;
  const EDGE_RE: RegExp = /^[>+~,]|[>+~,]$/;
  const REGEX_META: RegExp = /[\\*()[\]{}+?^$|]/;

  const isValidDomain = (d: string): boolean => {
    if (d.length < 3 || d.length > 253 || d.indexOf('.') < 0) { return false; }
    for (let i = 0; i < d.length; i++) {
      const ch = d.charCodeAt(i);
      const ok = (ch >= 97 && ch <= 122) || (ch >= 48 && ch <= 57) || ch === 45 || ch === 46 || ch === 95;
      if (!ok) { return false; }
    }
    return d.charCodeAt(0) !== 46 && d.charCodeAt(d.length - 1) !== 46 && d.indexOf('..') < 0;
  };

  const sanitizeSel = (raw: string): string => {
    const sel = raw.trim();
    if (sel.length === 0 || sel.length > 240) { return ''; }
    if (ROOT_RE.test(sel) || EDGE_RE.test(sel)) { return ''; }
    if (sel.indexOf('/*') >= 0 || sel.indexOf('*/') >= 0) { return ''; }
    if (sel.indexOf('{') >= 0 || sel.indexOf('}') >= 0 || sel.indexOf(';') >= 0 ||
      sel.indexOf('<') >= 0 || sel.indexOf('\r') >= 0 || sel.indexOf('\n') >= 0 || sel.indexOf('\0') >= 0) {
      return '';
    }
    const low = sel.toLowerCase();
    if (low.indexOf('@import') >= 0 || low.indexOf('expression(') >= 0 || low.indexOf('javascript:') >= 0 ||
      low.indexOf('url(') >= 0 || low.indexOf(':has-text(') >= 0 || low.indexOf(':-abp-') >= 0 ||
      low.indexOf(':xpath(') >= 0 || low.indexOf(':style(') >= 0 || low.indexOf(':matches-css(') >= 0 ||
      low.indexOf(':upward(') >= 0 || low.indexOf(':remove(') >= 0) {
      return '';
    }
    return sel;
  };

  const findCosDelim = (line: string): number => {
    const hash = line.indexOf('#');
    if (hash < 0 || hash + 1 >= line.length) { return -1; }
    const next = line.charCodeAt(hash + 1);
    if (next === 35) { return hash; }
    if (next === 64 && hash + 2 < line.length && line.charCodeAt(hash + 2) === 35) { return hash; }
    return -1;
  };

  const isRegexBody = (body: string): boolean => {
    if (body.length > 2 && body.startsWith('/') && body.endsWith('/')) {
      return REGEX_META.test(body.substring(1, body.length - 1));
    }
    return false;
  };

  const extractPureDomain = (body: string): string => {
    if (!body.startsWith('||')) { return ''; }
    let rest = body.substring(2);
    if (rest.endsWith('^')) { rest = rest.substring(0, rest.length - 1); }
    if (rest.indexOf('/') >= 0 || rest.indexOf('^') >= 0 || rest.indexOf('*') >= 0 || rest.indexOf('?') >= 0) { return ''; }
    return isValidDomain(rest) ? rest : '';
  };

  const hasValidDomainOpt = (rawVal: string): boolean => {
    const parts = rawVal.split('|');
    for (let i = 0; i < parts.length; i++) {
      let tok = parts[i].trim().toLowerCase();
      if (tok.length === 0) { continue; }
      if (tok.charCodeAt(0) === 126) { tok = tok.substring(1).trim(); }
      if (tok.startsWith('www.') && tok.length > 4) { tok = tok.substring(4); }
      if (isValidDomain(tok)) { return true; }
    }
    return false;
  };

  const isValidPopupBody = (preBody: string): boolean => {
    if (preBody.startsWith('||')) {
      const rest = preBody.substring(2);
      let delimIdx = -1;
      for (let i = 0; i < rest.length; i++) {
        const ch = rest.charCodeAt(i);
        if (ch === 47 || ch === 94 || ch === 63 || ch === 42) {
          delimIdx = i;
          break;
        }
      }
      return isValidDomain(delimIdx < 0 ? rest : rest.substring(0, delimIdx));
    }
    return preBody.startsWith('/') && preBody.length >= 4;
  };

  const nativeLines: string[] = ['[Adblock Plus 2.0]', '! Molly Combined Rules'];
  const subEssentialLines: string[] = [];
  const subNetworkLines: string[] = [];

  const globalSeen = new Set<string>();
  const domainCosMap = new Map<string, Set<string>>();
  const blockedDomains = new Set<string>();
  const tpBlockedDomains = new Set<string>();
  const popupBlockedDomains = new Set<string>();
  const hostPathBlocks = new Map<string, Set<string>>();
  const pathSeen = new Set<string>();
  const excPathSeen = new Set<string>();
  let popupRuleCount = 0;
  let popupExcCount = 0;

  const scanSource = (rawText: string, isSub: boolean): number[] => {
    let totalCount = 0;
    let networkCount = 0;
    if (!rawText || rawText.length === 0) { return [0, 0]; }
    let nativeCosBudget = 0;
    const pushNativeCos = (ln: string): void => {
      if (nativeCosBudget < MAX_NATIVE_COS) {
        nativeLines.push(ln);
        nativeCosBudget++;
      }
    };

    let lineStart = 0;
    const len = rawText.length;
    while (lineStart < len) {
      let lineEnd = rawText.indexOf('\n', lineStart);
      if (lineEnd < 0) { lineEnd = len; }
      const line = rawText.substring(lineStart, lineEnd).trim();
      lineStart = lineEnd + 1;

      if (line.length === 0) { continue; }
      const c0 = line.charCodeAt(0);
      if (c0 === 33 || c0 === 91) { continue; }
      if (line.indexOf('#?#') >= 0 || line.indexOf('#$#') >= 0 || line.indexOf('#%#') >= 0 ||
        line.indexOf('#@?#') >= 0 || line.indexOf('#@$#') >= 0 || line.indexOf('#@%#') >= 0) {
        continue;
      }

      const cosIdx = findCosDelim(line);
      if (cosIdx >= 0) {
        const isExc = line.startsWith('#@#', cosIdx);
        const sel = sanitizeSel(line.substring(cosIdx + (isExc ? 3 : 2)));
        if (sel.length === 0) { continue; }

        if (cosIdx === 0) {
          if (isExc) {
            pushNativeCos(line);
            if (isSub) { subEssentialLines.push(line); }
            totalCount++;
          } else if (globalSeen.size < MAX_GLOBAL_COS && !globalSeen.has(sel)) {
            globalSeen.add(sel);
            pushNativeCos(line);
            if (isSub) { subEssentialLines.push(line); }
            totalCount++;
          } else {
            pushNativeCos(line);
          }
          continue;
        }

        const tokens = line.substring(0, cosIdx).trim().toLowerCase().split(',');
        const positives: string[] = [];
        for (let i = 0; i < tokens.length; i++) {
          let tok = tokens[i].trim();
          if (tok.length === 0) { continue; }
          const neg = tok.charCodeAt(0) === 126;
          if (neg) { tok = tok.substring(1).trim(); }
          if (tok.startsWith('www.') && tok.length > 4) { tok = tok.substring(4); }
          if (!isValidDomain(tok)) { continue; }
          if (!neg) { positives.push(tok); }
        }

        if (isExc) {
          pushNativeCos(line);
          if (isSub) { subEssentialLines.push(line); }
          totalCount++;
          continue;
        }
        if (positives.length === 0) {
          if (globalSeen.size < MAX_GLOBAL_COS && !globalSeen.has(sel)) {
            globalSeen.add(sel);
          }
          pushNativeCos(line);
          if (isSub) { subEssentialLines.push(line); }
          totalCount++;
          continue;
        }

        let added = false;
        for (let i = 0; i < positives.length; i++) {
          const d = positives[i];
          let set = domainCosMap.get(d);
          if (!set) {
            if (domainCosMap.size >= MAX_DOMAIN_COS_HOSTS) { continue; }
            set = new Set<string>();
            domainCosMap.set(d, set);
          }
          if (set.size < 60 && !set.has(sel)) {
            set.add(sel);
            added = true;
          }
        }
        if (added) {
          pushNativeCos(line);
          if (isSub) { subEssentialLines.push(line); }
          totalCount++;
        }
        continue;
      }

      // Network line
      const isExc = line.startsWith('@@');
      let body = (isExc ? line.substring(2) : line).trim();
      if (body.length < 3) { continue; }

      if (body.startsWith('/')) {
        if (isRegexBody(body)) { continue; }
        const lastSlash = body.lastIndexOf('/');
        if (lastSlash > 0 && lastSlash + 1 < body.length && body.charCodeAt(lastSlash + 1) === 36) {
          if (isRegexBody(body.substring(0, lastSlash + 1))) { continue; }
        }
      }

      const dollarIdx = body.lastIndexOf('$');
      if (dollarIdx >= 0) {
        const optTokens = body.substring(dollarIdx + 1).toLowerCase().split(',');
        let hasPopup = false;
        let hasDocument = false;
        let hasDomain = false;
        let parsedDomainAny = false;
        let thirdParty = 0;
        let hasTypeOpt = false;
        let hasUnsupported = false;

        for (let i = 0; i < optTokens.length; i++) {
          const opt = optTokens[i].trim();
          if (opt.length === 0) { continue; }
          if (opt.startsWith('redirect=') || opt.startsWith('redirect-rule=') ||
            opt.startsWith('csp=') || opt.startsWith('removeparam=') ||
            opt.startsWith('replace=') || opt.startsWith('header=') ||
            opt === 'badfilter' || opt === 'generichide' || opt === 'ghide' ||
            opt === 'elemhide' || opt === 'ehide') {
            hasUnsupported = true;
            break;
          }
          if (opt === 'popup') {
            hasPopup = true;
          } else if (opt === 'document' || opt === 'doc') {
            hasDocument = true;
          } else if (opt.startsWith('domain=')) {
            hasDomain = true;
            if (hasValidDomainOpt(opt.substring(7))) { parsedDomainAny = true; }
          } else if (opt === 'third-party' || opt === '3p') {
            thirdParty = 1;
          } else if (opt === '~third-party' || opt === '~3p' || opt === 'first-party' || opt === '1p') {
            thirdParty = -1;
          } else if (opt !== 'important' && opt !== 'match-case') {
            hasTypeOpt = true;
          }
        }

        if (hasUnsupported || (hasDocument && !hasPopup)) { continue; }
        const preBody = body.substring(0, dollarIdx).trim().toLowerCase();
        if (preBody.length < 4 || isRegexBody(preBody)) { continue; }

        if (hasPopup) {
          if (hasTypeOpt || (hasDomain && !parsedDomainAny)) { continue; }
          const purePopDom = (!isExc && thirdParty === 0 && !hasDomain) ? extractPureDomain(preBody) : '';
          if (purePopDom.length > 0) {
            if (popupBlockedDomains.size < MAX_BLOCKED_DOMAINS && !popupBlockedDomains.has(purePopDom)) {
              popupBlockedDomains.add(purePopDom);
              if (isSub) { subEssentialLines.push(line); }
            }
            networkCount++;
            totalCount++;
            continue;
          }
          if (!isValidPopupBody(preBody)) { continue; }
          if (isExc) {
            if (popupExcCount < MAX_POPUP_EXCEPTIONS) {
              popupExcCount++;
              if (isSub) { subEssentialLines.push(line); }
            }
          } else if (popupRuleCount < MAX_POPUP_RULES) {
            popupRuleCount++;
            if (isSub) { subEssentialLines.push(line); }
          }
          networkCount++;
          totalCount++;
          continue;
        }

        if (hasDomain || hasTypeOpt || thirdParty === -1) {
          if (line.indexOf(' ') < 0) {
            nativeLines.push(line);
            networkCount++;
            totalCount++;
          }
          continue;
        }

        if (thirdParty === 1) {
          if (!isExc && (!isSub || !skipSubscriptionNetworkRules)) {
            const tpDomain = extractPureDomain(preBody);
            if (tpDomain.length > 0 && tpBlockedDomains.size < MAX_BLOCKED_DOMAINS && !tpBlockedDomains.has(tpDomain)) {
              tpBlockedDomains.add(tpDomain);
              if (isSub) { subNetworkLines.push(line); }
            }
          }
          if (line.indexOf(' ') < 0) { nativeLines.push(line); }
          networkCount++;
          totalCount++;
          continue;
        }

        if (line.indexOf(' ') < 0) {
          nativeLines.push(line);
          networkCount++;
          totalCount++;
        }
        continue;
      }

      body = body.toLowerCase();
      if (body.length < 4) { continue; }

      if (body.startsWith('||')) {
        let rest = body.substring(2);
        if (rest.endsWith('^')) { rest = rest.substring(0, rest.length - 1); }
        const slashIdx = rest.indexOf('/');
        const caretIdx = rest.indexOf('^');
        const starIdx = rest.indexOf('*');

        if (slashIdx < 0 && caretIdx < 0 && starIdx < 0) {
          if (!isValidDomain(rest)) { continue; }
          if (isExc) {
            const normLine = `@@||${rest}^`;
            nativeLines.push(normLine);
            if (isSub) { subEssentialLines.push(normLine); }
          } else {
            const normLine = `||${rest}^`;
            nativeLines.push(normLine);
            if ((!isSub || !skipSubscriptionNetworkRules) && blockedDomains.size < MAX_BLOCKED_DOMAINS && !blockedDomains.has(rest)) {
              blockedDomains.add(rest);
              if (isSub) { subNetworkLines.push(normLine); }
            }
          }
          networkCount++;
          totalCount++;
          continue;
        }

        if (slashIdx > 0 && starIdx < 0) {
          const host = rest.substring(0, slashIdx);
          let pathPart = rest.substring(slashIdx);
          if (pathPart.endsWith('^')) { pathPart = pathPart.substring(0, pathPart.length - 1); }
          if (!isValidDomain(host) || pathPart.length < 2) { continue; }
          if (isExc) {
            const normLine = `@@||${host}${pathPart}`;
            nativeLines.push(normLine);
            if (isSub) { subEssentialLines.push(normLine); }
          } else {
            const normLine = `||${host}${pathPart}`;
            nativeLines.push(normLine);
            if (!isSub || !skipSubscriptionNetworkRules) {
              let set = hostPathBlocks.get(host);
              if (!set) {
                set = new Set<string>();
                hostPathBlocks.set(host, set);
              }
              if (set.size < 32 && !set.has(pathPart)) {
                set.add(pathPart);
                if (isSub) { subNetworkLines.push(normLine); }
              }
            }
          }
          networkCount++;
          totalCount++;
          continue;
        }

        nativeLines.push(line);
        networkCount++;
        totalCount++;
        continue;
      }

      if (body.startsWith('/') && body.indexOf('*') < 0 && body.indexOf('^') < 0 && body.indexOf('|') < 0) {
        if (isExc) {
          const normLine = `@@${body}`;
          nativeLines.push(normLine);
          if (!excPathSeen.has(body) && excPathSeen.size < MAX_EXC_PATHS) {
            excPathSeen.add(body);
            if (isSub) { subEssentialLines.push(normLine); }
          }
        } else {
          nativeLines.push(body);
          if ((!isSub || !skipSubscriptionNetworkRules) && !pathSeen.has(body) && pathSeen.size < MAX_PATH_RULES) {
            pathSeen.add(body);
            if (isSub) { subNetworkLines.push(body); }
          }
        }
        networkCount++;
        totalCount++;
        continue;
      }

      if (body.indexOf(' ') < 0) {
        nativeLines.push(line);
        networkCount++;
        totalCount++;
      }
    }
    return [totalCount, networkCount];
  };

  // Priority order matches AdBlocker: 1. Custom rules -> 2. Built-in rules -> 3. External subscriptions
  if (customRules.length > 0) {
    scanSource(customRules.join('\n'), false);
  }
  const builtinCounts = scanSource(builtinRawText, false);
  let subTotal = 0;
  let subNetTotal = 0;
  for (let i = 0; i < subRawTexts.length; i++) {
    const sc = scanSource(subRawTexts[i], true);
    subTotal += sc[0];
    subNetTotal += sc[1];
  }

  const combinedText = nativeLines.join('\n');
  let h = 0x811c9dc5;
  for (let i = 0; i < combinedText.length; i++) {
    h ^= combinedText.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  const hash = `${nativeLines.length}_${h.toString(16)}`;

  return {
    combinedText,
    hash,
    builtinRuleCount: builtinCounts[0],
    subscriptionRuleCount: subTotal,
    subscriptionNetworkCount: subNetTotal,
    subEssentialText: subEssentialLines.join('\n'),
    subNetworkText: subNetworkLines.join('\n')
  };
}
