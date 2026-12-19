import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { AdBlockSubscription } from '../model/BrowserTypes';
import {
  AdBlockRuleEngine, AdBlockScriptConfig, CompiledRuleSet, MOLLY_ADBLOCK_BRIDGE_NAME
} from './AdBlockRuleEngine';
import { AdBlockSubscriptionService } from '../services/AdBlockSubscriptionService';
import { StorageService } from '../services/StorageService';

export interface AdBlockBridgeProxy {
  report: (payloadJson: string) => void;
}

export interface AdBlockBridgeEvent {
  type: 'pickRule' | 'pickerClosed';
  host: string;
  selector: string;
}

export type NavBlockReason = '' | 'site_lock' | 'ad_popup' | 'untriggered_popup' | 'burst_popup';

export interface NavBlockDecision {
  blocked: boolean;
  reason: NavBlockReason;
}

export interface AddCustomRuleResult {
  status: 'added' | 'duplicate' | 'invalid';
  rule: string;
}

export interface AdBlockSummary {
  nativeEngineActive: boolean;
  builtinRuleCount: number;
  subscriptionRuleCount: number;
  customRuleCount: number;
  totalRuleCount: number;
  totalBlockedCount: number;
  whitelistCount: number;
}

const POPUP_BURST_WINDOW_MS: number = 300;

/**
 * Clean 3-Layer EasyList AdBlock Orchestrator for Molly Browser (ArkWeb).
 *
 * L1: ArkWeb Native C++ EasyList Engine (`webview.AdsBlockManager` + `enableAdsBlock` + `onAdsBlocked`)
 * L2: Pure EasyList ArkTS Fallback (only active when native engine unavailable or incognito ephemeral rules exist)
 *     + Standard Chromium UserActivation & EasyList `$popup` guard for `onWindowNew`
 * L3: Lightweight Document-Start Cosmetic CSS (`##` / `#@#`) + On-Demand Interactive Element Picker
 */
export class AdBlocker {
  private static enabled: boolean = true;
  private static popupGuardEnabled: boolean = true;
  private static nativeEngineActive: boolean = false;

  private static filesDir: string = '';
  private static builtinRawText: string = '';
  private static builtinRuleCount: number = 0;
  private static subscriptionRuleCount: number = 0;
  private static rebuildSeq: number = 0;

  private static totalBlockedCount: number = 0;
  private static readonly whitelist: Set<string> = new Set<string>();
  private static readonly tabBlockedCounts: Map<string, number> = new Map<string, number>();
  private static readonly tabLastPopupMs: Map<string, number> = new Map<string, number>();
  private static readonly tabLockedSites: Map<string, string> = new Map<string, string>();
  private static readonly tabUserAllowedSites: Map<string, Map<string, number>> = new Map<string, Map<string, number>>();

  private static customRules: string[] = [];
  private static subscriptions: AdBlockSubscription[] = [];
  private static compiled: CompiledRuleSet = AdBlockRuleEngine.createEmptyRuleSet();
  private static inlineCustomDomainCosmetic: Record<string, string[]> = {};
  private static inlineCustomDomainExceptions: Record<string, string[]> = {};

  // Incognito memory-only session isolation (never persisted to StorageService or combined_easylist.txt)
  private static ephemeralCustomRules: string[] = [];
  private static readonly ephemeralWhitelist: Set<string> = new Set<string>();
  private static ephemeralCompiled: CompiledRuleSet = AdBlockRuleEngine.createEmptyRuleSet();

  private static cachedWlKey: string = '';
  private static cachedWlHit: boolean = false;
  private static cachedDocStartNormal: Array<ScriptItem> | null = null;
  private static cachedDocStartIncognito: Array<ScriptItem> | null = null;

  public static resetForTest(): void {
    AdBlocker.enabled = true;
    AdBlocker.popupGuardEnabled = true;
    AdBlocker.nativeEngineActive = false;
    AdBlocker.filesDir = '';
    AdBlocker.builtinRawText = '';
    AdBlocker.builtinRuleCount = 0;
    AdBlocker.subscriptionRuleCount = 0;
    AdBlocker.rebuildSeq++;
    AdBlocker.totalBlockedCount = 0;
    AdBlocker.whitelist.clear();
    AdBlocker.tabBlockedCounts.clear();
    AdBlocker.tabLastPopupMs.clear();
    AdBlocker.tabLockedSites.clear();
    AdBlocker.tabUserAllowedSites.clear();
    AdBlocker.customRules = [];
    AdBlocker.subscriptions = [];
    AdBlocker.compiled = AdBlockRuleEngine.createEmptyRuleSet();
    AdBlocker.inlineCustomDomainCosmetic = {};
    AdBlocker.inlineCustomDomainExceptions = {};
    AdBlocker.ephemeralCustomRules = [];
    AdBlocker.ephemeralWhitelist.clear();
    AdBlocker.ephemeralCompiled = AdBlockRuleEngine.createEmptyRuleSet();
    AdBlocker.invalidateCaches();
    AdBlockSubscriptionService.clearMemoryCache();
  }

  private static invalidateCaches(): void {
    AdBlocker.cachedWlKey = '';
    AdBlocker.cachedWlHit = false;
    AdBlocker.cachedDocStartNormal = null;
    AdBlocker.cachedDocStartIncognito = null;
  }

  public static init(
    context: common.Context | undefined,
    whitelistHosts: string[],
    customRules: string[],
    subscriptions: AdBlockSubscription[],
    onAsyncReady?: () => void
  ): void {
    AdBlocker.filesDir = context?.filesDir || '';
    AdBlocker.loadWhitelist(whitelistHosts);
    AdBlocker.customRules = customRules.slice();
    AdBlocker.subscriptions = subscriptions.slice();

    if (context && AdBlocker.builtinRawText.length === 0) {
      try {
        const bytes = context.resourceManager.getRawFileContentSync('adblock_rules.txt');
        const dec = util.TextDecoder.create('utf-8', { ignoreBOM: true });
        AdBlocker.builtinRawText = dec.decodeToString(bytes);
      } catch (_e) {
        AdBlocker.builtinRawText = '';
      }
    }

    // Cold-start first frame: compile ONLY custom rules + built-in rules synchronously (<2ms).
    // External subscriptions and combined_easylist.txt disk I/O run asynchronously off the first frame.
    const seq = ++AdBlocker.rebuildSeq;
    const baseNativeLines = AdBlocker.compileBaseRulesOnly();
    AdBlocker.syncNativeWhitelist();

    const hasEnabledSubs = AdBlocker.filesDir.length > 0 &&
      AdBlocker.subscriptions.some((s: AdBlockSubscription) => s.enabled);
    if (hasEnabledSubs) {
      AdBlocker.hydrateSubscriptionsAsync(seq, false, onAsyncReady);
    } else if (AdBlocker.filesDir.length > 0) {
      AdBlocker.pushNativeRulesetAsync(baseNativeLines, false, seq).then(() => {
        if (onAsyncReady && seq === AdBlocker.rebuildSeq) { onAsyncReady(); }
      }).catch(() => {});
    }
  }

  private static compileBaseRulesOnly(): string[] {
    const next = AdBlockRuleEngine.createEmptyRuleSet();
    const nativeLines: string[] = ['[Adblock Plus 2.0]', '! Molly Combined Rules'];

    // 1. User custom rules first (never evicted by subscription quotas)
    AdBlocker.applyCustomRulesInto(next, nativeLines);

    // 2. Built-in curated EasyList rules (from rawfile/adblock_rules.txt)
    if (AdBlocker.builtinRawText.length > 0) {
      const builtinStats = AdBlockRuleEngine.parseRulesInto(AdBlocker.builtinRawText, next, nativeLines);
      AdBlocker.builtinRuleCount = builtinStats.totalCount;
    } else {
      AdBlocker.builtinRuleCount = 0;
    }
    AdBlocker.subscriptionRuleCount = 0;
    AdBlocker.compiled = next;
    AdBlocker.cachedDocStartNormal = null;
    AdBlocker.cachedDocStartIncognito = null;
    return nativeLines;
  }

  private static hydrateSubscriptionsAsync(seq: number, forcePush: boolean, onAsyncReady?: () => void): void {
    const baseDir = AdBlocker.filesDir;
    const subsSnapshot = AdBlocker.subscriptions.slice();
    Promise.resolve().then(async (): Promise<void> => {
      if (seq !== AdBlocker.rebuildSeq) { return; }
      const subTexts: string[] = [];
      for (let i = 0; i < subsSnapshot.length; i++) {
        const sub = subsSnapshot[i];
        if (!sub.enabled) { continue; }
        const text = await AdBlockSubscriptionService.readCachedTextAsync(baseDir, sub.id);
        if (seq !== AdBlocker.rebuildSeq) { return; }
        if (text.length > 0) { subTexts.push(text); }
      }
      if (seq !== AdBlocker.rebuildSeq) { return; }

      const next = AdBlockRuleEngine.createEmptyRuleSet();
      const nativeLines: string[] = ['[Adblock Plus 2.0]', '! Molly Combined Rules'];

      // Priority order: 1. Custom rules -> 2. Built-in rules -> 3. External subscriptions
      AdBlocker.applyCustomRulesInto(next, nativeLines);
      if (AdBlocker.builtinRawText.length > 0) {
        const builtinStats = AdBlockRuleEngine.parseRulesInto(AdBlocker.builtinRawText, next, nativeLines);
        AdBlocker.builtinRuleCount = builtinStats.totalCount;
      } else {
        AdBlocker.builtinRuleCount = 0;
      }

      let subTotal = 0;
      for (let i = 0; i < subTexts.length; i++) {
        const st = AdBlockRuleEngine.parseRulesInto(subTexts[i], next, nativeLines);
        subTotal += st.totalCount;
      }
      AdBlocker.subscriptionRuleCount = subTotal;
      AdBlocker.compiled = next;
      AdBlocker.cachedDocStartNormal = null;
      AdBlocker.cachedDocStartIncognito = null;

      await AdBlocker.pushNativeRulesetAsync(nativeLines, forcePush, seq);
      if (onAsyncReady && seq === AdBlocker.rebuildSeq) {
        onAsyncReady();
      }
    }).catch(() => {});
  }

  private static extractInlineCosmetics(sourceSet: CompiledRuleSet): [Record<string, string[]>, Record<string, string[]>] {
    const inlineDom: Record<string, string[]> = {};
    sourceSet.domainCosmetic.forEach((entries, dom) => {
      const list: string[] = [];
      for (let i = 0; i < entries.length; i++) { list.push(entries[i].selector); }
      if (list.length > 0) { inlineDom[dom] = list; }
    });
    const inlineExc: Record<string, string[]> = {};
    sourceSet.domainCosmeticExceptions.forEach((set, dom) => {
      const list: string[] = [];
      set.forEach((s: string) => { list.push(s); });
      if (list.length > 0) { inlineExc[dom] = list; }
    });
    return [inlineDom, inlineExc];
  }

  private static applyCustomRulesInto(target: CompiledRuleSet, nativeLines: string[]): void {
    const customSet = AdBlockRuleEngine.createEmptyRuleSet();
    if (AdBlocker.customRules.length > 0) {
      const customText = AdBlocker.customRules.join('\n');
      AdBlockRuleEngine.parseRulesInto(customText, target, nativeLines);
      AdBlockRuleEngine.parseRulesInto(customText, customSet);
    }
    const pair = AdBlocker.extractInlineCosmetics(customSet);
    AdBlocker.inlineCustomDomainCosmetic = pair[0];
    AdBlocker.inlineCustomDomainExceptions = pair[1];
  }

  public static isEnabled(): boolean { return AdBlocker.enabled; }
  public static setEnabled(enabled: boolean): void {
    if (AdBlocker.enabled !== enabled) {
      AdBlocker.enabled = enabled;
      AdBlocker.cachedDocStartNormal = null;
      AdBlocker.cachedDocStartIncognito = null;
    }
  }

  public static setPopupGuardEnabled(enabled: boolean): void {
    AdBlocker.popupGuardEnabled = enabled;
  }

  /**
   * Controls ArkWeb native AdsBlock strictly by global toggle for normal tabs.
   * Persistent site whitelists are enforced atomically via AdsBlockManager disallowed list.
   * For incognito tabs with an ephemeral session whitelist hit, pauses only that controller temporarily.
   */
  public static applyControllerAdsBlock(
    controller: webview.WebviewController,
    pageUrl: string = '',
    isIncognito: boolean = false
  ): void {
    let shouldEnable = AdBlocker.enabled;
    if (shouldEnable && isIncognito && pageUrl.length > 0 && AdBlocker.ephemeralWhitelist.size > 0) {
      if (AdBlockRuleEngine.findSuffixInSet(AdBlockRuleEngine.normalizeHost(pageUrl), AdBlocker.ephemeralWhitelist).length > 0) {
        shouldEnable = false;
      }
    }
    try {
      controller.enableAdsBlock(shouldEnable);
    } catch (_e) {
      // BusinessError 801 on devices without native AdsBlock support -> ArkTS L2 handles seamlessly
    }
  }

  private static syncNativeWhitelist(): void {
    try {
      webview.AdsBlockManager.clearAdsBlockDisallowedList();
      const wl = AdBlocker.getWhitelistArray();
      if (wl.length > 0) {
        webview.AdsBlockManager.addAdsBlockDisallowedList(wl);
      }
    } catch (_e) {}
  }

  /**
   * Rebuilds compiled rules asynchronously without blocking the UI thread on subscription file I/O.
   */
  public static rebuildAllRulesAsync(forceNativePush: boolean = true, onComplete?: () => void): void {
    const seq = ++AdBlocker.rebuildSeq;
    const hasEnabledSubs = AdBlocker.filesDir.length > 0 &&
      AdBlocker.subscriptions.some((s: AdBlockSubscription) => s.enabled);
    if (hasEnabledSubs) {
      AdBlocker.hydrateSubscriptionsAsync(seq, forceNativePush, onComplete);
      return;
    }
    const baseNativeLines = AdBlocker.compileBaseRulesOnly();
    if (AdBlocker.filesDir.length > 0) {
      AdBlocker.pushNativeRulesetAsync(baseNativeLines, forceNativePush, seq).then(() => {
        if (onComplete && seq === AdBlocker.rebuildSeq) { onComplete(); }
      }).catch(() => {});
    } else if (onComplete) {
      onComplete();
    }
  }

  private static async pushNativeRulesetAsync(nativeLines: string[], forcePush: boolean, seq: number): Promise<void> {
    if (AdBlocker.filesDir.length === 0 || seq !== AdBlocker.rebuildSeq) { return; }
    const payload = nativeLines.join('\n');
    const hash = `${nativeLines.length}_${AdBlockRuleEngine.fnv1aHash(payload)}`;
    const prevHash = StorageService.loadAdBlockNativeHash();
    const dir = `${AdBlocker.filesDir}/adblock`;
    const filePath = `${dir}/combined_easylist.txt`;

    if (!forcePush && prevHash === hash) {
      try {
        if (await fileIo.access(filePath)) {
          AdBlocker.nativeEngineActive = true;
          return;
        }
      } catch (_e) {}
    }

    try {
      try {
        await fileIo.mkdir(dir, true);
      } catch (_mkErr) {
        // Directory may already exist
      }
      if (seq !== AdBlocker.rebuildSeq) { return; }
      const f = await fileIo.open(filePath, fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.WRITE_ONLY);
      try {
        await fileIo.write(f.fd, payload);
      } finally {
        try { await fileIo.close(f); } catch (_e) {}
      }
      if (seq !== AdBlocker.rebuildSeq) { return; }
      webview.AdsBlockManager.setAdsBlockRules(filePath, true);
      AdBlocker.nativeEngineActive = true;
      StorageService.saveAdBlockNativeHash(hash);
    } catch (_e) {
      AdBlocker.nativeEngineActive = false;
    }
  }

  // --- Custom Rules & Subscriptions Management ---

  public static getCustomRules(): string[] { return AdBlocker.customRules.slice(); }

  public static addCustomRule(rawRule: string, onRebuildDone?: () => void): AddCustomRuleResult {
    const normalized = AdBlockRuleEngine.normalizeUserRule(rawRule);
    if (normalized.length === 0) { return { status: 'invalid', rule: '' }; }
    if (AdBlocker.customRules.indexOf(normalized) >= 0) {
      return { status: 'duplicate', rule: normalized };
    }
    AdBlocker.customRules = [normalized, ...AdBlocker.customRules].slice(0, 500);
    StorageService.saveAdBlockCustomRules(AdBlocker.customRules);
    // Incremental in-memory parse for immediate zero-latency effect on the current frame
    AdBlockRuleEngine.parseRulesInto(normalized, AdBlocker.compiled);
    const customSet = AdBlockRuleEngine.createEmptyRuleSet();
    AdBlockRuleEngine.parseRulesInto(AdBlocker.customRules.join('\n'), customSet);
    const pair = AdBlocker.extractInlineCosmetics(customSet);
    AdBlocker.inlineCustomDomainCosmetic = pair[0];
    AdBlocker.inlineCustomDomainExceptions = pair[1];
    AdBlocker.cachedDocStartNormal = null;
    AdBlocker.cachedDocStartIncognito = null;
    // Sync combined_easylist.txt and full priority order asynchronously
    AdBlocker.rebuildAllRulesAsync(true, onRebuildDone);
    return { status: 'added', rule: normalized };
  }

  public static removeCustomRule(rule: string, onRebuildDone?: () => void): boolean {
    const before = AdBlocker.customRules.length;
    AdBlocker.customRules = AdBlocker.customRules.filter((r: string) => r !== rule);
    if (AdBlocker.customRules.length === before) { return false; }
    StorageService.saveAdBlockCustomRules(AdBlocker.customRules);
    AdBlocker.rebuildAllRulesAsync(true, onRebuildDone);
    return true;
  }

  public static getSubscriptions(): AdBlockSubscription[] { return AdBlocker.subscriptions.slice(); }

  public static setSubscriptions(subs: AdBlockSubscription[], rebuild: boolean = true, onRebuildDone?: () => void): void {
    AdBlocker.subscriptions = subs.slice(0, 20);
    StorageService.saveAdBlockSubscriptions(AdBlocker.subscriptions);
    if (rebuild) { AdBlocker.rebuildAllRulesAsync(true, onRebuildDone); }
  }

  public static getSummary(): AdBlockSummary {
    return {
      nativeEngineActive: AdBlocker.nativeEngineActive,
      builtinRuleCount: AdBlocker.builtinRuleCount,
      subscriptionRuleCount: AdBlocker.subscriptionRuleCount,
      customRuleCount: AdBlocker.customRules.length,
      totalRuleCount: AdBlocker.compiled.totalRuleCount,
      totalBlockedCount: AdBlocker.totalBlockedCount,
      whitelistCount: AdBlocker.whitelist.size
    };
  }

  // --- Incognito Memory-Only Session Isolation ---

  private static rebuildEphemeralRules(): void {
    const next = AdBlockRuleEngine.createEmptyRuleSet();
    if (AdBlocker.ephemeralCustomRules.length > 0) {
      AdBlockRuleEngine.parseRulesInto(AdBlocker.ephemeralCustomRules.join('\n'), next);
    }
    AdBlocker.ephemeralCompiled = next;
    AdBlocker.cachedDocStartIncognito = null;
  }

  public static clearIncognitoSession(): void {
    AdBlocker.ephemeralCustomRules = [];
    AdBlocker.ephemeralWhitelist.clear();
    AdBlocker.ephemeralCompiled = AdBlockRuleEngine.createEmptyRuleSet();
    AdBlocker.invalidateCaches();
  }

  public static getIncognitoCustomRules(): string[] {
    return AdBlocker.ephemeralCustomRules.slice();
  }

  public static getIncognitoWhitelistArray(): string[] {
    const hosts: string[] = [];
    AdBlocker.ephemeralWhitelist.forEach((h: string) => { hosts.push(h); });
    return hosts;
  }

  public static addIncognitoCustomRule(rawRule: string): AddCustomRuleResult {
    const normalized = AdBlockRuleEngine.normalizeUserRule(rawRule);
    if (normalized.length === 0) { return { status: 'invalid', rule: '' }; }
    if (AdBlocker.ephemeralCustomRules.indexOf(normalized) >= 0) {
      return { status: 'duplicate', rule: normalized };
    }
    AdBlocker.ephemeralCustomRules = [normalized, ...AdBlocker.ephemeralCustomRules].slice(0, 200);
    AdBlocker.rebuildEphemeralRules();
    return { status: 'added', rule: normalized };
  }

  public static removeIncognitoCustomRule(rule: string): boolean {
    const before = AdBlocker.ephemeralCustomRules.length;
    AdBlocker.ephemeralCustomRules = AdBlocker.ephemeralCustomRules.filter((r: string) => r !== rule);
    if (AdBlocker.ephemeralCustomRules.length === before) { return false; }
    AdBlocker.rebuildEphemeralRules();
    return true;
  }

  public static removeIncognitoWhitelistHost(host: string): boolean {
    const norm = AdBlockRuleEngine.normalizeHost(host);
    if (!AdBlocker.ephemeralWhitelist.has(norm)) { return false; }
    AdBlocker.ephemeralWhitelist.delete(norm);
    AdBlocker.invalidateCaches();
    return true;
  }

  public static toggleIncognitoWhitelist(pageUrl: string): boolean {
    const host = AdBlockRuleEngine.normalizeHost(pageUrl);
    if (host.length === 0) { return false; }
    AdBlocker.invalidateCaches();
    const existing = AdBlockRuleEngine.findSuffixInSet(host, AdBlocker.ephemeralWhitelist);
    if (existing.length > 0) {
      AdBlocker.ephemeralWhitelist.delete(existing);
      return false;
    }
    AdBlocker.ephemeralWhitelist.add(host);
    return true;
  }

  // --- Whitelist ---

  public static isWhitelisted(pageUrl: string, isIncognito: boolean = false): boolean {
    if (pageUrl.length === 0) { return false; }
    if (AdBlocker.whitelist.size === 0 && (!isIncognito || AdBlocker.ephemeralWhitelist.size === 0)) {
      return false;
    }
    const cacheKey = `${isIncognito ? '1' : '0'}:${pageUrl}`;
    if (cacheKey === AdBlocker.cachedWlKey) { return AdBlocker.cachedWlHit; }
    const normHost = AdBlockRuleEngine.normalizeHost(pageUrl);
    let hit = AdBlocker.whitelist.size > 0 && AdBlockRuleEngine.findSuffixInSet(normHost, AdBlocker.whitelist).length > 0;
    if (!hit && isIncognito && AdBlocker.ephemeralWhitelist.size > 0) {
      hit = AdBlockRuleEngine.findSuffixInSet(normHost, AdBlocker.ephemeralWhitelist).length > 0;
    }
    AdBlocker.cachedWlKey = cacheKey;
    AdBlocker.cachedWlHit = hit;
    return hit;
  }

  public static toggleWhitelist(pageUrl: string): boolean {
    const host = AdBlockRuleEngine.normalizeHost(pageUrl);
    if (host.length === 0) { return false; }
    AdBlocker.invalidateCaches();
    const existing = AdBlockRuleEngine.findSuffixInSet(host, AdBlocker.whitelist);
    if (existing.length > 0) {
      AdBlocker.whitelist.delete(existing);
      AdBlocker.syncNativeWhitelist();
      return false;
    }
    AdBlocker.whitelist.add(host);
    AdBlocker.syncNativeWhitelist();
    return true;
  }

  public static addWhitelistHost(host: string): boolean {
    const norm = AdBlockRuleEngine.normalizeHost(host);
    if (norm.length === 0 || AdBlocker.whitelist.has(norm)) { return false; }
    AdBlocker.whitelist.add(norm);
    AdBlocker.invalidateCaches();
    AdBlocker.syncNativeWhitelist();
    return true;
  }

  public static removeWhitelistHost(host: string): boolean {
    const norm = AdBlockRuleEngine.normalizeHost(host);
    if (!AdBlocker.whitelist.has(norm)) { return false; }
    AdBlocker.whitelist.delete(norm);
    AdBlocker.invalidateCaches();
    AdBlocker.syncNativeWhitelist();
    return true;
  }

  public static getWhitelistArray(): string[] {
    const hosts: string[] = [];
    AdBlocker.whitelist.forEach((h: string) => { hosts.push(h); });
    return hosts;
  }

  public static loadWhitelist(hosts: string[]): void {
    AdBlocker.whitelist.clear();
    AdBlocker.invalidateCaches();
    for (let i = 0; i < hosts.length; i++) {
      const h = AdBlockRuleEngine.normalizeHost(hosts[i]);
      if (h.length > 0) { AdBlocker.whitelist.add(h); }
    }
  }

  // --- Statistics & Per-Tab Explicit Site Lock ---

  public static getTotalBlockedCount(): number { return AdBlocker.totalBlockedCount; }
  public static getTabBlockedCount(tabId: string): number { return AdBlocker.tabBlockedCounts.get(tabId) ?? 0; }
  public static resetTabCount(tabId: string): void {
    AdBlocker.tabBlockedCounts.set(tabId, 0);
    AdBlocker.tabLastPopupMs.delete(tabId);
  }
  public static removeTab(tabId: string): void {
    AdBlocker.tabBlockedCounts.delete(tabId);
    AdBlocker.tabLastPopupMs.delete(tabId);
    AdBlocker.tabLockedSites.delete(tabId);
    AdBlocker.tabUserAllowedSites.delete(tabId);
  }

  public static isTabSiteLocked(tabId: string): boolean {
    return tabId.length > 0 && AdBlocker.tabLockedSites.has(tabId);
  }

  public static getTabLockedSite(tabId: string): string {
    return AdBlocker.tabLockedSites.get(tabId) ?? '';
  }

  public static toggleTabSiteLock(tabId: string, currentUrl: string): string {
    if (tabId.length === 0) { return ''; }
    if (AdBlocker.tabLockedSites.has(tabId)) {
      AdBlocker.tabLockedSites.delete(tabId);
      return '';
    }
    const host = AdBlockRuleEngine.extractHost(currentUrl);
    if (host.length === 0) { return ''; }
    const site = AdBlockRuleEngine.extractRegistrableDomain(host);
    if (site.length === 0) { return ''; }
    AdBlocker.tabLockedSites.set(tabId, site);
    return site;
  }

  public static unlockTabSite(tabId: string): void {
    if (tabId.length > 0) { AdBlocker.tabLockedSites.delete(tabId); }
  }

  public static allowSiteTemporarily(tabId: string, urlOrHost: string, durationMs: number = 15000): void {
    if (tabId.length === 0 || !urlOrHost) { return; }
    const host = AdBlockRuleEngine.extractHost(urlOrHost);
    if (host.length === 0) { return; }
    const site = AdBlockRuleEngine.extractRegistrableDomain(host);
    let map = AdBlocker.tabUserAllowedSites.get(tabId);
    if (!map) {
      map = new Map<string, number>();
      AdBlocker.tabUserAllowedSites.set(tabId, map);
    }
    map.set(site, Date.now() + durationMs);
  }

  private static isSiteTemporarilyAllowed(tabId: string, host: string, now: number): boolean {
    const map = AdBlocker.tabUserAllowedSites.get(tabId);
    if (!map || map.size === 0) { return false; }
    const site = AdBlockRuleEngine.extractRegistrableDomain(host);
    const exp = map.get(site);
    if (exp === undefined) { return false; }
    if (exp > now) { return true; }
    map.delete(site);
    return false;
  }

  public static recordBlocked(tabId: string, delta: number = 1): number {
    const inc = delta > 0 ? Math.min(delta, 50) : 1;
    AdBlocker.totalBlockedCount += inc;
    if (tabId.length === 0) { return 0; }
    const next = AdBlocker.getTabBlockedCount(tabId) + inc;
    AdBlocker.tabBlockedCounts.set(tabId, next);
    return next;
  }

  // --- L2 Pure-Rule Network Fallback & Standard Popup Guard ---

  public static shouldBlockRequest(
    requestUrl: string,
    pageUrl: string,
    isMainFrame: boolean,
    isIncognito: boolean = false
  ): boolean {
    if (!AdBlocker.enabled || isMainFrame || !requestUrl) { return false; }
    if (pageUrl.length > 0 && AdBlocker.isWhitelisted(pageUrl, isIncognito)) { return false; }

    if (isIncognito && AdBlocker.ephemeralCustomRules.length > 0) {
      if (AdBlockRuleEngine.isRequestExplicitlyAllowed(AdBlocker.ephemeralCompiled, requestUrl)) {
        return false;
      }
      if (AdBlockRuleEngine.shouldBlockNetworkRequest(AdBlocker.ephemeralCompiled, requestUrl, pageUrl)) {
        return true;
      }
    }

    // When ArkWeb C++ AdsBlockManager is active, avoid duplicate ArkTS subresource matching
    if (AdBlocker.nativeEngineActive) {
      return false;
    }
    return AdBlockRuleEngine.shouldBlockNetworkRequest(AdBlocker.compiled, requestUrl, pageUrl);
  }

  /**
   * Standard popup evaluation for Web.onWindowNew:
   * 0. Explicit per-tab Site Lock (if user enabled)
   * 1. Chromium/Blink native UserActivation (`!isUserTrigger`)
   * 2. Pure EasyList `$popup` & network rules (with incognito session isolation)
   * 3. Short burst throttle (<300ms) preventing duplicate windows from one click
   */
  public static evaluatePopup(
    tabId: string,
    targetUrl: string,
    sourcePageUrl: string,
    isUserTrigger: boolean,
    isIncognito: boolean = false
  ): NavBlockDecision {
    const allow: NavBlockDecision = { blocked: false, reason: '' };
    if (!AdBlocker.enabled || !AdBlocker.popupGuardEnabled) { return allow; }
    if (!targetUrl || targetUrl.length === 0) { return allow; }

    const now = Date.now();
    const targetHost = AdBlockRuleEngine.extractHost(targetUrl);
    if (targetHost.length > 0 && AdBlocker.isSiteTemporarilyAllowed(tabId, targetHost, now)) {
      return allow;
    }

    // 0. Per-tab explicit Site Lock blocks leaving the locked site
    const lockedSite = AdBlocker.tabLockedSites.get(tabId);
    if (lockedSite && lockedSite.length > 0 && targetHost.length > 0 &&
      AdBlockRuleEngine.extractRegistrableDomain(targetHost) !== lockedSite) {
      return { blocked: true, reason: 'site_lock' };
    }

    if (sourcePageUrl.length > 0 && AdBlocker.isWhitelisted(sourcePageUrl, isIncognito)) { return allow; }

    // 1. Rely on Chromium/Blink authoritative UserActivation for script-triggered popups
    if (!isUserTrigger) { return { blocked: true, reason: 'untriggered_popup' }; }

    // 2. Match EasyList $popup & ad network rules (ephemeral incognito rules take precedence in incognito)
    if (isIncognito && AdBlocker.ephemeralCustomRules.length > 0) {
      if (AdBlockRuleEngine.isRequestExplicitlyAllowed(AdBlocker.ephemeralCompiled, targetUrl)) {
        return allow;
      }
      if (AdBlockRuleEngine.shouldBlockPopupByRules(AdBlocker.ephemeralCompiled, targetUrl, sourcePageUrl)) {
        return { blocked: true, reason: 'ad_popup' };
      }
    }
    if (AdBlockRuleEngine.shouldBlockPopupByRules(AdBlocker.compiled, targetUrl, sourcePageUrl)) {
      return { blocked: true, reason: 'ad_popup' };
    }

    // 3. Burst throttle (<300ms) prevents a single click from spawning multiple popups at once
    const lastMs = AdBlocker.tabLastPopupMs.get(tabId) ?? 0;
    if (lastMs > 0 && now - lastMs < POPUP_BURST_WINDOW_MS) {
      return { blocked: true, reason: 'burst_popup' };
    }
    AdBlocker.tabLastPopupMs.set(tabId, now);
    return allow;
  }

  public static shouldBlockPopup(
    tabId: string,
    targetUrl: string,
    sourcePageUrl: string,
    isUserTrigger: boolean,
    isIncognito: boolean = false
  ): boolean {
    return AdBlocker.evaluatePopup(tabId, targetUrl, sourcePageUrl, isUserTrigger, isIncognito).blocked;
  }

  public static isPopupTemporarilyAllowed(tabId: string, targetUrl: string): boolean {
    const targetHost = AdBlockRuleEngine.extractHost(targetUrl);
    if (targetHost.length === 0) { return false; }
    return AdBlocker.isSiteTemporarilyAllowed(tabId, targetHost, Date.now());
  }

  public static shouldBlockPopupByAdRulesOnly(
    targetUrl: string,
    sourcePageUrl: string,
    isIncognito: boolean = false
  ): boolean {
    if (!AdBlocker.enabled || !targetUrl || targetUrl.length === 0) { return false; }
    if (sourcePageUrl.length > 0 && AdBlocker.isWhitelisted(sourcePageUrl, isIncognito)) { return false; }
    if (isIncognito && AdBlocker.ephemeralCustomRules.length > 0) {
      if (AdBlockRuleEngine.isRequestExplicitlyAllowed(AdBlocker.ephemeralCompiled, targetUrl)) {
        return false;
      }
      if (AdBlockRuleEngine.shouldBlockPopupByRules(AdBlocker.ephemeralCompiled, targetUrl, sourcePageUrl)) {
        return true;
      }
    }
    return AdBlockRuleEngine.shouldBlockPopupByRules(AdBlocker.compiled, targetUrl, sourcePageUrl);
  }

  /**
   * Non-invasive main-frame navigation guard for Web.onLoadIntercept:
   * Enforces ONLY user-explicitly-enabled per-tab Site Lock.
   * Never guesses or interrupts OAuth/SSO multi-hop redirects or async payment flows.
   */
  public static evaluateMainFrameRedirect(
    tabId: string,
    targetUrl: string
  ): NavBlockDecision {
    const allow: NavBlockDecision = { blocked: false, reason: '' };
    const lockedSite = AdBlocker.tabLockedSites.get(tabId);
    if (!lockedSite || lockedSite.length === 0) { return allow; }
    if (!targetUrl || AdBlockRuleEngine.getHttpSchemeEnd(targetUrl) < 0) { return allow; }
    const targetHost = AdBlockRuleEngine.extractHost(targetUrl);
    if (targetHost.length === 0) { return allow; }
    if (AdBlocker.isSiteTemporarilyAllowed(tabId, targetHost, Date.now())) { return allow; }
    if (AdBlockRuleEngine.extractRegistrableDomain(targetHost) !== lockedSite) {
      return { blocked: true, reason: 'site_lock' };
    }
    return allow;
  }

  public static shouldBlockSubframeNavigation(
    targetUrl: string,
    currentPageUrl: string,
    isIncognito: boolean = false
  ): boolean {
    if (!AdBlocker.enabled || !targetUrl || AdBlockRuleEngine.getHttpSchemeEnd(targetUrl) < 0) { return false; }
    return AdBlocker.shouldBlockRequest(targetUrl, currentPageUrl, false, isIncognito);
  }

  // --- L3 Cosmetic CSS Script Generators & Element Picker Bridge ---

  public static getDocumentStartScripts(isIncognito: boolean = false): Array<ScriptItem> {
    if (!AdBlocker.enabled) { return []; }
    if (!isIncognito && AdBlocker.cachedDocStartNormal !== null) {
      return AdBlocker.cachedDocStartNormal;
    }
    if (isIncognito && AdBlocker.cachedDocStartIncognito !== null) {
      return AdBlocker.cachedDocStartIncognito;
    }

    const whitelistHosts = AdBlocker.getWhitelistArray();
    const globalSelectors = AdBlocker.compiled.globalCosmetic.slice();
    const globalExcs: string[] = [];
    AdBlocker.compiled.globalCosmeticExceptions.forEach((s: string) => { globalExcs.push(s); });

    const inlineDom: Record<string, string[]> = {};
    const domKeys = Object.keys(AdBlocker.inlineCustomDomainCosmetic);
    for (let i = 0; i < domKeys.length; i++) {
      inlineDom[domKeys[i]] = AdBlocker.inlineCustomDomainCosmetic[domKeys[i]].slice();
    }
    const inlineExc: Record<string, string[]> = {};
    const excKeys = Object.keys(AdBlocker.inlineCustomDomainExceptions);
    for (let i = 0; i < excKeys.length; i++) {
      inlineExc[excKeys[i]] = AdBlocker.inlineCustomDomainExceptions[excKeys[i]].slice();
    }

    if (isIncognito) {
      AdBlocker.ephemeralWhitelist.forEach((h: string) => {
        if (whitelistHosts.indexOf(h) < 0) { whitelistHosts.push(h); }
      });
      if (AdBlocker.ephemeralCustomRules.length > 0) {
        for (let i = 0; i < AdBlocker.ephemeralCompiled.globalCosmetic.length; i++) {
          const s = AdBlocker.ephemeralCompiled.globalCosmetic[i];
          if (globalSelectors.indexOf(s) < 0) { globalSelectors.push(s); }
        }
        AdBlocker.ephemeralCompiled.globalCosmeticExceptions.forEach((s: string) => {
          if (globalExcs.indexOf(s) < 0) { globalExcs.push(s); }
        });
        const ephPair = AdBlocker.extractInlineCosmetics(AdBlocker.ephemeralCompiled);
        const eDomKeys = Object.keys(ephPair[0]);
        for (let i = 0; i < eDomKeys.length; i++) {
          const k = eDomKeys[i];
          const existing = inlineDom[k] ? inlineDom[k].slice() : [];
          const incoming = ephPair[0][k];
          for (let j = 0; j < incoming.length; j++) {
            if (existing.indexOf(incoming[j]) < 0) { existing.push(incoming[j]); }
          }
          inlineDom[k] = existing;
        }
        const eExcKeys = Object.keys(ephPair[1]);
        for (let i = 0; i < eExcKeys.length; i++) {
          const k = eExcKeys[i];
          const existing = inlineExc[k] ? inlineExc[k].slice() : [];
          const incoming = ephPair[1][k];
          for (let j = 0; j < incoming.length; j++) {
            if (existing.indexOf(incoming[j]) < 0) { existing.push(incoming[j]); }
          }
          inlineExc[k] = existing;
        }
      }
    }

    const cfg: AdBlockScriptConfig = {
      whitelistHosts,
      globalSelectors,
      globalExceptionSelectors: globalExcs,
      inlineDomainSelectors: inlineDom,
      inlineDomainExceptions: inlineExc
    };
    const list: Array<ScriptItem> = [{
      script: AdBlockRuleEngine.buildDocumentStartScript(cfg),
      scriptRules: ['*']
    }];
    if (isIncognito) {
      AdBlocker.cachedDocStartIncognito = list;
    } else {
      AdBlocker.cachedDocStartNormal = list;
    }
    return list;
  }

  /**
   * Builds a lightweight per-host cosmetic CSS injection call for onPageBegin/onPageEnd,
   * delivering subscription & incognito domain-specific rules without bloating document-start scripts.
   */
  public static getHostCosmeticInjectScript(pageUrl: string, isIncognito: boolean = false): string {
    if (!AdBlocker.enabled || !pageUrl || !pageUrl.startsWith('http')) { return ''; }
    if (AdBlocker.isWhitelisted(pageUrl, isIncognito)) {
      return AdBlocker.getSyncPageCosmeticScript(pageUrl, isIncognito);
    }
    const selectors = AdBlockRuleEngine.getCosmeticSelectorsForHost(AdBlocker.compiled, pageUrl, false);
    if (isIncognito && AdBlocker.ephemeralCustomRules.length > 0) {
      const ephSels = AdBlockRuleEngine.getCosmeticSelectorsForHost(AdBlocker.ephemeralCompiled, pageUrl, true);
      for (let i = 0; i < ephSels.length; i++) {
        if (selectors.indexOf(ephSels[i]) < 0) { selectors.push(ephSels[i]); }
      }
    }
    if (selectors.length === 0) { return ''; }
    const css = AdBlockRuleEngine.compileSelectorsToCss(selectors);
    if (css.length === 0) { return ''; }
    return `(function(){try{if(window.__mollyAbInjectHostCss){window.__mollyAbInjectHostCss(${JSON.stringify(css)});return;}var root=document.head||document.documentElement;if(!root)return;var el=document.getElementById('__molly_ab_host_css');if(!el){el=document.createElement('style');el.id='__molly_ab_host_css';root.appendChild(el);}el.textContent=${JSON.stringify(css)};}catch(e){}})();`;
  }

  /**
   * Idempotently synchronizes ALL active cosmetic CSS for a live page (including clearing
   * #__molly_ab_css, #__molly_ab_host_css, and #__molly_ab_picked_css when 0 rules apply or whitelisted).
   */
  public static getSyncPageCosmeticScript(pageUrl: string, isIncognito: boolean = false): string {
    if (!pageUrl || !pageUrl.startsWith('http')) { return ''; }
    let css = '';
    if (AdBlocker.enabled && !AdBlocker.isWhitelisted(pageUrl, isIncognito)) {
      const allSelectors = AdBlockRuleEngine.getCosmeticSelectorsForHost(AdBlocker.compiled, pageUrl, true);
      if (isIncognito && AdBlocker.ephemeralCustomRules.length > 0) {
        const ephSels = AdBlockRuleEngine.getCosmeticSelectorsForHost(AdBlocker.ephemeralCompiled, pageUrl, true);
        for (let i = 0; i < ephSels.length; i++) {
          if (allSelectors.indexOf(ephSels[i]) < 0) { allSelectors.push(ephSels[i]); }
        }
      }
      if (allSelectors.length > 0) {
        css = AdBlockRuleEngine.compileSelectorsToCss(allSelectors);
      }
    }
    return `(function(){try{var p=document.getElementById('__molly_ab_picked_css');if(p)p.remove();var base=document.getElementById('__molly_ab_css');if(base)base.remove();var css=${JSON.stringify(css)};var hostEl=document.getElementById('__molly_ab_host_css');if(!css){if(hostEl)hostEl.remove();return;}var root=document.head||document.documentElement;if(!root)return;if(!hostEl){hostEl=document.createElement('style');hostEl.id='__molly_ab_host_css';hostEl.type='text/css';root.appendChild(hostEl);}hostEl.textContent=css;}catch(e){}})();`;
  }

  public static getStopScript(): string {
    return '(function(){try{if(window.__mollyAbStop)window.__mollyAbStop();if(window.__mollyPickerCleanup)window.__mollyPickerCleanup();}catch(e){}})();';
  }

  public static getElementPickerScript(): string {
    return AdBlockRuleEngine.buildElementPickerScript(MOLLY_ADBLOCK_BRIDGE_NAME);
  }

  public static parseBridgePayload(payloadJson: string): AdBlockBridgeEvent | null {
    if (!payloadJson || payloadJson.length === 0 || payloadJson.length > 4096) { return null; }
    try {
      const obj = JSON.parse(payloadJson) as Record<string, Object>;
      const type = typeof obj['type'] === 'string' ? obj['type'] as string : '';
      if (type === 'pickerClosed') {
        return { type: 'pickerClosed', host: '', selector: '' };
      }
      if (type === 'pickRule') {
        const host = typeof obj['host'] === 'string' ? AdBlockRuleEngine.normalizeHost(obj['host'] as string) : '';
        const sel = typeof obj['selector'] === 'string' ? AdBlockRuleEngine.sanitizeCssSelector(obj['selector'] as string) : '';
        if (host.length === 0 || sel.length === 0) { return null; }
        return { type: 'pickRule', host, selector: sel };
      }
    } catch (_e) {}
    return null;
  }
}
