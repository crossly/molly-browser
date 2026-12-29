import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { taskpool, util } from '@kit.ArkTS';
import { resourceManager } from '@kit.LocalizationKit';
import { AdBlockAiMode, AdBlockSubscription } from '../model/BrowserTypes';
import {
  AdBlockRuleEngine, AdBlockScriptConfig, AdBlockWorkerCompileResult,
  CompiledRuleSet, compileAdBlockRulesWorker, MOLLY_ADBLOCK_BRIDGE_NAME
} from './AdBlockRuleEngine';
import { inferResourceTypeFromRequest, MollyAiNetShield } from './MollyAiNetShield';
import { AdBlockSubscriptionService } from '../services/AdBlockSubscriptionService';
import { StorageService } from '../services/StorageService';

export interface AdBlockBridgeProxy {
  report: (payloadJson: string) => void;
}

export interface AdBlockBridgeEvent {
  type: 'pickRule' | 'pickerClosed' | 'aiHit' | 'aiStats';
  host: string;
  selector: string;
  uid: string;
  probability: number;
  suggestedSelector: string;
  previewText: string;
  hiddenCount: number;
  scannedCount: number;
  lastPassMs: number;
}

export type NavBlockReason = '' | 'ad_popup' | 'ai_popup' | 'untriggered_popup' | 'burst_popup' | 'ad_document' | 'ai_redirect';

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
  aiEnabled: boolean;
  aiMode: AdBlockAiMode;
  aiNetReady: boolean;
  aiDomReady: boolean;
  totalAiBlockedCount: number;
}

const POPUP_BURST_WINDOW_MS: number = 300;
const AI_DOM_B64_CHUNK_CHARS: number = 480 * 1024;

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
  private static aiEnabled: boolean = true;
  private static aiMode: AdBlockAiMode = 'safe';
  private static aiNetShield: MollyAiNetShield | null = null;
  private static aiNetLoading: boolean = false;
  private static aiDomScriptText: string = '';
  private static aiDomModelChunks: string[] = [];
  private static aiDomLoadPromise: Promise<boolean> | null = null;
  private static aiDomLoadSeq: number = 0;

  private static filesDir: string = '';
  private static appResourceManager: resourceManager.ResourceManager | null = null;
  private static builtinRawText: string = '';
  private static builtinRuleCount: number = 0;
  private static subscriptionRuleCount: number = 0;
  private static rebuildSeq: number = 0;

  private static readonly MAX_TAB_AI_DOM_HITS: number = 200;
  private static totalBlockedCount: number = 0;
  private static totalAiBlockedCount: number = 0;
  private static readonly whitelist: Set<string> = new Set<string>();
  private static readonly tabBlockedCounts: Map<string, number> = new Map<string, number>();
  private static readonly tabAiHiddenCounts: Map<string, number> = new Map<string, number>();
  private static readonly tabAiDomHitCounts: Map<string, number> = new Map<string, number>();
  private static readonly tabAiNetCounts: Map<string, number> = new Map<string, number>();
  private static readonly tabLastPopupMs: Map<string, number> = new Map<string, number>();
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
    AdBlocker.aiEnabled = true;
    AdBlocker.aiMode = 'safe';
    AdBlocker.aiNetShield = null;
    AdBlocker.aiNetLoading = false;
    AdBlocker.aiDomScriptText = '';
    AdBlocker.aiDomModelChunks = [];
    AdBlocker.aiDomLoadPromise = null;
    AdBlocker.aiDomLoadSeq++;
    AdBlocker.filesDir = '';
    AdBlocker.appResourceManager = null;
    AdBlocker.builtinRawText = '';
    AdBlocker.builtinRuleCount = 0;
    AdBlocker.subscriptionRuleCount = 0;
    AdBlocker.rebuildSeq++;
    AdBlocker.totalBlockedCount = 0;
    AdBlocker.totalAiBlockedCount = 0;
    AdBlocker.whitelist.clear();
    AdBlocker.tabBlockedCounts.clear();
    AdBlocker.tabAiHiddenCounts.clear();
    AdBlocker.tabAiDomHitCounts.clear();
    AdBlocker.tabAiNetCounts.clear();
    AdBlocker.tabLastPopupMs.clear();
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

  private static ensureBuiltinRawText(): string {
    if (AdBlocker.builtinRawText.length > 0) { return AdBlocker.builtinRawText; }
    if (AdBlocker.appResourceManager !== null) {
      try {
        const bytes = AdBlocker.appResourceManager.getRawFileContentSync('adblock_rules.txt');
        const dec = util.TextDecoder.create('utf-8', { ignoreBOM: true });
        AdBlocker.builtinRawText = dec.decodeToString(bytes);
      } catch (_e) {
        AdBlocker.builtinRawText = '';
      }
    }
    return AdBlocker.builtinRawText;
  }

  private static releaseRawRuleBuffers(): void {
    AdBlocker.builtinRawText = '';
    AdBlockSubscriptionService.clearMemoryCache();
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

    if (context) {
      try {
        AdBlocker.appResourceManager = context.getApplicationContext().resourceManager;
      } catch (_e) {
        AdBlocker.appResourceManager = context.resourceManager;
      }
    }

    // Cold-start first frame: compile ONLY custom rules + built-in rules synchronously (<2ms).
    // External subscriptions and combined_easylist.txt disk I/O run asynchronously off the first frame.
    const seq = ++AdBlocker.rebuildSeq;
    const hasEnabledSubs = AdBlocker.filesDir.length > 0 &&
      AdBlocker.subscriptions.some((s: AdBlockSubscription) => s.enabled);
    const baseNativeLines = AdBlocker.compileBaseRulesOnly(!hasEnabledSubs);
    AdBlocker.syncNativeWhitelist();

    if (hasEnabledSubs) {
      AdBlocker.hydrateSubscriptionsAsync(seq, false, onAsyncReady);
    } else if (AdBlocker.filesDir.length > 0) {
      AdBlocker.pushNativeLinesAsync(baseNativeLines, false, seq).then(() => {
        if (seq === AdBlocker.rebuildSeq) {
          AdBlocker.releaseRawRuleBuffers();
          if (onAsyncReady) { onAsyncReady(); }
        }
      }).catch(() => {
        if (seq === AdBlocker.rebuildSeq) { AdBlocker.releaseRawRuleBuffers(); }
      });
    } else {
      AdBlocker.releaseRawRuleBuffers();
    }
  }

  private static compileBaseRulesOnly(collectNativeLines: boolean = true): string[] {
    const next = AdBlockRuleEngine.createEmptyRuleSet();
    const nativeLines: string[] | undefined = collectNativeLines
      ? ['[Adblock Plus 2.0]', '! Molly Combined Rules']
      : undefined;

    // 1. User custom rules first (never evicted by subscription quotas)
    AdBlocker.applyCustomRulesInto(next, nativeLines);

    // 2. Built-in curated EasyList rules (lazily loaded from rawfile/adblock_rules.txt)
    const builtinText = AdBlocker.ensureBuiltinRawText();
    if (builtinText.length > 0) {
      const builtinStats = AdBlockRuleEngine.parseRulesInto(builtinText, next, nativeLines);
      AdBlocker.builtinRuleCount = builtinStats.totalCount;
    } else {
      AdBlocker.builtinRuleCount = 0;
    }
    AdBlocker.subscriptionRuleCount = 0;
    AdBlocker.compiled = next;
    AdBlocker.cachedDocStartNormal = null;
    AdBlocker.cachedDocStartIncognito = null;
    return nativeLines ?? [];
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

      // Fast path when no enabled subscriptions have cached content yet
      if (subTexts.length === 0) {
        const baseNativeLines = AdBlocker.compileBaseRulesOnly(true);
        await AdBlocker.pushNativeLinesAsync(baseNativeLines, forcePush, seq);
        if (seq === AdBlocker.rebuildSeq) {
          AdBlocker.releaseRawRuleBuffers();
          if (onAsyncReady) { onAsyncReady(); }
        }
        return;
      }

      const builtinText = AdBlocker.ensureBuiltinRawText();
      const customSnapshot = AdBlocker.customRules.slice();
      const skipSubNetworkHint = AdBlocker.nativeEngineActive;

      // Offload multi-MB EasyList assembly, FNV-1a hashing & line filtering to a taskpool worker
      let workerRes: AdBlockWorkerCompileResult;
      try {
        workerRes = await taskpool.execute(
          compileAdBlockRulesWorker,
          builtinText,
          subTexts,
          customSnapshot,
          skipSubNetworkHint
        ) as AdBlockWorkerCompileResult;
      } catch (_e) {
        // Automatic synchronous fallback for unit tests or restricted runtimes
        workerRes = compileAdBlockRulesWorker(builtinText, subTexts, customSnapshot, skipSubNetworkHint);
      }
      if (seq !== AdBlocker.rebuildSeq) { return; }

      // Push combined_easylist.txt to ArkWeb C++ AdsBlockManager first so nativeEngineActive is authoritative
      await AdBlocker.pushNativeRulesetAsync(workerRes.combinedText, workerRes.hash, forcePush, seq);
      if (seq !== AdBlocker.rebuildSeq) { return; }

      // Build main-thread CompiledRuleSet using only compact pre-filtered subscription rules:
      // 1. Custom rules -> 2. Built-in rules -> 3. Subscription $popup + @@ exceptions + cosmetic rules
      // (+ subscription L2 network rules ONLY when native C++ engine is inactive)
      const next = AdBlockRuleEngine.createEmptyRuleSet();
      AdBlocker.applyCustomRulesInto(next);
      if (builtinText.length > 0) {
        const builtinStats = AdBlockRuleEngine.parseRulesInto(builtinText, next);
        const builtinDelta = Math.max(0, workerRes.builtinRuleCount - builtinStats.totalCount);
        next.networkRuleCount += builtinDelta;
        next.totalRuleCount += builtinDelta;
      }
      const baseNetCount = next.networkRuleCount;

      if (workerRes.subEssentialText.length > 0) {
        AdBlockRuleEngine.parseRulesInto(workerRes.subEssentialText, next);
      }
      if (!AdBlocker.nativeEngineActive) {
        if (!skipSubNetworkHint) {
          if (workerRes.subNetworkText.length > 0) {
            AdBlockRuleEngine.parseRulesInto(workerRes.subNetworkText, next);
          }
        } else {
          // Rare fallback: native engine was previously active but pushNativeRulesetAsync failed
          const fallbackRes = compileAdBlockRulesWorker('', subTexts, [], false);
          if (fallbackRes.subNetworkText.length > 0) {
            AdBlockRuleEngine.parseRulesInto(fallbackRes.subNetworkText, next);
          }
        }
      }

      const parsedSubNet = next.networkRuleCount - baseNetCount;
      const skippedSubNet = Math.max(0, workerRes.subscriptionNetworkCount - parsedSubNet);
      next.networkRuleCount += skippedSubNet;
      next.totalRuleCount += skippedSubNet;

      AdBlocker.builtinRuleCount = workerRes.builtinRuleCount;
      AdBlocker.subscriptionRuleCount = workerRes.subscriptionRuleCount;
      AdBlocker.compiled = next;
      AdBlocker.cachedDocStartNormal = null;
      AdBlocker.cachedDocStartIncognito = null;

      if (seq === AdBlocker.rebuildSeq) {
        AdBlocker.releaseRawRuleBuffers();
        if (onAsyncReady) { onAsyncReady(); }
      }
    }).catch(() => {
      if (seq === AdBlocker.rebuildSeq) { AdBlocker.releaseRawRuleBuffers(); }
    });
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

  private static mergeRecordLists(dst: Record<string, string[]>, src: Record<string, string[]>): void {
    const keys = Object.keys(src);
    for (let i = 0; i < keys.length; i++) {
      const k = keys[i];
      const existing = dst[k] ? dst[k].slice() : [];
      const incoming = src[k];
      for (let j = 0; j < incoming.length; j++) {
        if (existing.indexOf(incoming[j]) < 0) { existing.push(incoming[j]); }
      }
      dst[k] = existing;
    }
  }

  private static applyCustomRulesInto(target: CompiledRuleSet, nativeLines?: string[]): void {
    if (AdBlocker.customRules.length > 0) {
      // `target` is always freshly created & empty here, so extractInlineCosmetics(target) avoids double-parsing customRules.
      AdBlockRuleEngine.parseRulesInto(AdBlocker.customRules.join('\n'), target, nativeLines);
    }
    const pair = AdBlocker.extractInlineCosmetics(target);
    AdBlocker.inlineCustomDomainCosmetic = pair[0];
    AdBlocker.inlineCustomDomainExceptions = pair[1];
  }

  private static releaseAiMemoryCaches(): void {
    AdBlocker.aiDomLoadSeq++;
    AdBlocker.aiDomScriptText = '';
    AdBlocker.aiDomModelChunks = [];
    AdBlocker.aiDomLoadPromise = null;
    AdBlocker.aiNetShield?.clearCache();
  }

  public static isEnabled(): boolean { return AdBlocker.enabled; }
  public static setEnabled(enabled: boolean): void {
    if (AdBlocker.enabled !== enabled) {
      AdBlocker.enabled = enabled;
      AdBlocker.cachedDocStartNormal = null;
      AdBlocker.cachedDocStartIncognito = null;
    }
    if (!enabled) {
      AdBlocker.releaseAiMemoryCaches();
    }
  }

  public static setPopupGuardEnabled(enabled: boolean): void {
    AdBlocker.popupGuardEnabled = enabled;
  }

  // --- L4 Molly AI Shield (On-Device INT8 DOM & Network Classifier) ---

  public static isAiEnabled(): boolean {
    return AdBlocker.enabled && AdBlocker.aiEnabled;
  }

  public static getAiMode(): AdBlockAiMode {
    return AdBlocker.aiMode;
  }

  public static setAiConfig(enabled: boolean, mode: AdBlockAiMode, onNetReady?: () => void): void {
    AdBlocker.aiEnabled = enabled;
    AdBlocker.aiMode = mode;
    if (AdBlocker.aiNetShield !== null) {
      AdBlocker.aiNetShield.setMode(mode);
    }
    if (!enabled) {
      AdBlocker.releaseAiMemoryCaches();
      return;
    }
    if (AdBlocker.enabled) {
      AdBlocker.ensureAiNetReadyAsync(onNetReady);
    }
  }

  public static setAiNetShieldForTest(shield: MollyAiNetShield | null): void {
    AdBlocker.aiNetShield = shield;
  }

  public static ensureAiNetReadyAsync(onReady?: () => void): void {
    if (AdBlocker.aiNetShield !== null) {
      if (onReady !== undefined) { onReady(); }
      return;
    }
    if (AdBlocker.aiNetLoading || AdBlocker.appResourceManager === null) { return; }
    const rm = AdBlocker.appResourceManager;
    AdBlocker.aiNetLoading = true;
    rm.getRawFileContent('molly-net-v1.mollybin').then((bytes: Uint8Array) => {
      try {
        AdBlocker.aiNetShield = new MollyAiNetShield(bytes, AdBlocker.aiMode, 2048);
        if (onReady !== undefined) { onReady(); }
      } catch (_e) {
        AdBlocker.aiNetShield = null;
      } finally {
        AdBlocker.aiNetLoading = false;
      }
    }).catch(() => {
      AdBlocker.aiNetLoading = false;
    });
  }

  public static ensureAiDomAssetsReadyAsync(): Promise<boolean> {
    if (!AdBlocker.enabled || !AdBlocker.aiEnabled) {
      return Promise.resolve(false);
    }
    if (AdBlocker.aiDomScriptText.length > 0 && AdBlocker.aiDomModelChunks.length > 0) {
      return Promise.resolve(true);
    }
    if (AdBlocker.aiDomLoadPromise !== null) {
      return AdBlocker.aiDomLoadPromise;
    }
    if (AdBlocker.appResourceManager === null) {
      return Promise.resolve(false);
    }
    const rm = AdBlocker.appResourceManager;
    const loadSeq = AdBlocker.aiDomLoadSeq;
    const p: Promise<boolean> = Promise.all([
      rm.getRawFileContent('molly_ai_l4_dom.js'),
      rm.getRawFileContent('molly-dom-v1.mollybin')
    ]).then((pair: [Uint8Array, Uint8Array]): boolean => {
      try {
        if (loadSeq !== AdBlocker.aiDomLoadSeq || !AdBlocker.enabled || !AdBlocker.aiEnabled) {
          return false;
        }
        const dec = util.TextDecoder.create('utf-8', { ignoreBOM: true });
        const scriptStr = dec.decodeToString(pair[0]);
        const b64Helper = new util.Base64Helper();
        const b64 = b64Helper.encodeToStringSync(pair[1]);
        const chunks: string[] = [];
        for (let off = 0; off < b64.length; off += AI_DOM_B64_CHUNK_CHARS) {
          chunks.push(b64.slice(off, off + AI_DOM_B64_CHUNK_CHARS));
        }
        if (scriptStr.length === 0 || chunks.length === 0) { return false; }
        if (loadSeq !== AdBlocker.aiDomLoadSeq || !AdBlocker.enabled || !AdBlocker.aiEnabled) {
          return false;
        }
        AdBlocker.aiDomScriptText = scriptStr;
        AdBlocker.aiDomModelChunks = chunks;
        return true;
      } catch (_e) {
        return false;
      } finally {
        if (AdBlocker.aiDomLoadPromise === p) {
          AdBlocker.aiDomLoadPromise = null;
        }
      }
    }).catch((): boolean => {
      if (AdBlocker.aiDomLoadPromise === p) {
        AdBlocker.aiDomLoadPromise = null;
      }
      return false;
    });
    AdBlocker.aiDomLoadPromise = p;
    return p;
  }

  public static getAiDomScriptText(): string { return AdBlocker.aiDomScriptText; }
  public static getAiDomModelChunks(): string[] { return AdBlocker.aiDomModelChunks; }

  public static getAiModeUpdateScript(): string {
    return `(function(){try{if(window.__mollyAiShield)window.__mollyAiShield.setMode(${JSON.stringify(AdBlocker.aiMode)});}catch(e){}})();`;
  }

  public static getAiRestoreScript(): string {
    return '(function(){try{return window.__mollyAiShield?window.__mollyAiShield.restoreAll():0;}catch(e){return 0;}})();';
  }

  public static getAiStopAndRestoreScript(): string {
    return '(function(){try{if(window.__mollyAiShield){window.__mollyAiShield.restoreAll();window.__mollyAiShield.stop();}}catch(e){}})();';
  }

  public static shouldBlockByAiNet(
    requestUrl: string,
    pageUrl: string,
    headers?: Array<Header>,
    isIncognito: boolean = false
  ): boolean {
    if (!AdBlocker.enabled || !AdBlocker.aiEnabled || AdBlocker.aiNetShield === null) { return false; }
    if (requestUrl.length < 10 || pageUrl.length < 8) { return false; }
    if (AdBlocker.isWhitelisted(pageUrl, isIncognito)) { return false; }

    // Respect explicit @@ allow rules (both persistent and incognito ephemeral)
    if (isIncognito && AdBlocker.ephemeralCustomRules.length > 0 &&
      AdBlockRuleEngine.isRequestExplicitlyAllowed(AdBlocker.ephemeralCompiled, requestUrl)) {
      return false;
    }
    if (AdBlockRuleEngine.isRequestExplicitlyAllowed(AdBlocker.compiled, requestUrl)) {
      return false;
    }

    const reqHost = AdBlockRuleEngine.extractHost(requestUrl);
    const pageHost = AdBlockRuleEngine.extractHost(pageUrl);
    if (reqHost.length === 0 || pageHost.length === 0) { return false; }
    const reqSite = AdBlockRuleEngine.extractRegistrableDomain(reqHost);
    const pageSite = AdBlockRuleEngine.extractRegistrableDomain(pageHost);
    if (reqSite.length === 0 || reqSite === pageSite) {
      // Never block first-party requests with AI to guarantee 0% first-party breakage
      return false;
    }

    const resType = inferResourceTypeFromRequest(requestUrl, headers);
    // Never risk interrupting video/audio streaming playback
    if (resType === 'media') { return false; }

    if (resType === 'websocket') {
      return AdBlocker.aiNetShield.evaluateWebSocket(requestUrl, true).blocked;
    }
    return AdBlocker.aiNetShield.evaluate(requestUrl, resType, true).blocked;
  }

  private static isPrivateOrLocalHost(rawHost: string): boolean {
    const host = (rawHost || '').trim().toLowerCase();
    if (host.length === 0) { return true; }
    if (host === 'localhost' || host.endsWith('.localhost') || host === '::1' || host === '[::1]') {
      return true;
    }
    if (host.startsWith('[')) {
      const inner = host.slice(1, host.endsWith(']') ? host.length - 1 : host.length);
      return inner === '::1' || inner.startsWith('fe80:') || inner.startsWith('fc') || inner.startsWith('fd');
    }
    const m = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(host);
    if (m) {
      const a = parseInt(m[1], 10);
      const b = parseInt(m[2], 10);
      if (a === 127 || a === 10 || a === 0) { return true; }
      if (a === 192 && b === 168) { return true; }
      if (a === 172 && b >= 16 && b <= 31) { return true; }
      if (a === 100 && b >= 64 && b <= 127) { return true; } // CGNAT / Tailscale
      if (a === 169 && b === 254) { return true; }
    }
    return false;
  }

  /**
   * Evaluates a cross-site popup or script-triggered main-frame redirect with the L4 AI Net shield.
   * Respects site whitelists, explicit @@ / @@$document exceptions, private/local hosts, and first-party boundaries.
   */
  public static shouldBlockNavigationByAi(
    targetUrl: string,
    sourcePageUrl: string,
    isIncognito: boolean = false
  ): boolean {
    if (!AdBlocker.enabled || !AdBlocker.aiEnabled || AdBlocker.aiNetShield === null) { return false; }
    if (targetUrl.length < 10 || sourcePageUrl.length < 8) { return false; }
    if (AdBlocker.isWhitelisted(sourcePageUrl, isIncognito)) { return false; }

    if (isIncognito && AdBlocker.ephemeralCustomRules.length > 0 &&
      AdBlockRuleEngine.isDocumentExplicitlyAllowed(AdBlocker.ephemeralCompiled, targetUrl)) {
      return false;
    }
    if (AdBlockRuleEngine.isDocumentExplicitlyAllowed(AdBlocker.compiled, targetUrl)) {
      return false;
    }

    const targetHost = AdBlockRuleEngine.extractHost(targetUrl);
    const sourceHost = AdBlockRuleEngine.extractHost(sourcePageUrl);
    if (targetHost.length === 0 || sourceHost.length === 0) { return false; }
    if (AdBlocker.isPrivateOrLocalHost(targetHost)) { return false; }
    const targetSite = AdBlockRuleEngine.extractRegistrableDomain(targetHost);
    const sourceSite = AdBlockRuleEngine.extractRegistrableDomain(sourceHost);
    if (targetSite.length === 0 || targetSite === sourceSite) {
      return false;
    }
    return AdBlocker.aiNetShield.evaluateNavigation(targetUrl, true).blocked;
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
    const baseNativeLines = AdBlocker.compileBaseRulesOnly(AdBlocker.filesDir.length > 0);
    if (AdBlocker.filesDir.length > 0) {
      AdBlocker.pushNativeLinesAsync(baseNativeLines, forceNativePush, seq).then(() => {
        if (seq === AdBlocker.rebuildSeq) {
          AdBlocker.releaseRawRuleBuffers();
          if (onComplete) { onComplete(); }
        }
      }).catch(() => {
        if (seq === AdBlocker.rebuildSeq) { AdBlocker.releaseRawRuleBuffers(); }
      });
    } else {
      AdBlocker.releaseRawRuleBuffers();
      if (onComplete) { onComplete(); }
    }
  }

  private static async pushNativeLinesAsync(nativeLines: string[], forcePush: boolean, seq: number): Promise<void> {
    if (AdBlocker.filesDir.length === 0 || seq !== AdBlocker.rebuildSeq) { return; }
    const payload = nativeLines.join('\n');
    const hash = `${nativeLines.length}_${AdBlockRuleEngine.fnv1aHash(payload)}`;
    await AdBlocker.pushNativeRulesetAsync(payload, hash, forcePush, seq);
  }

  private static async pushNativeRulesetAsync(payload: string, hash: string, forcePush: boolean, seq: number): Promise<void> {
    if (AdBlocker.filesDir.length === 0 || seq !== AdBlocker.rebuildSeq) { return; }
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

  // --- Custom Rules & Subscriptions Management (Normal & Incognito unified internally) ---

  private static getCustomRulesInternal(isIncognito: boolean): string[] {
    return (isIncognito ? AdBlocker.ephemeralCustomRules : AdBlocker.customRules).slice();
  }

  private static addCustomRuleInternal(rawRule: string, isIncognito: boolean, onRebuildDone?: () => void): AddCustomRuleResult {
    const normalized = AdBlockRuleEngine.normalizeUserRule(rawRule);
    if (normalized.length === 0) { return { status: 'invalid', rule: '' }; }
    const current = isIncognito ? AdBlocker.ephemeralCustomRules : AdBlocker.customRules;
    if (current.indexOf(normalized) >= 0) {
      return { status: 'duplicate', rule: normalized };
    }
    if (isIncognito) {
      AdBlocker.ephemeralCustomRules = [normalized, ...AdBlocker.ephemeralCustomRules].slice(0, 200);
      AdBlocker.rebuildEphemeralRules();
      return { status: 'added', rule: normalized };
    }
    AdBlocker.customRules = [normalized, ...AdBlocker.customRules].slice(0, 500);
    StorageService.saveAdBlockCustomRules(AdBlocker.customRules);
    // Incremental in-memory parse for immediate zero-latency effect on the current frame
    AdBlockRuleEngine.parseRulesInto(normalized, AdBlocker.compiled);
    if (normalized.indexOf('##') >= 0 || normalized.indexOf('#@#') >= 0) {
      const singleSet = AdBlockRuleEngine.createEmptyRuleSet();
      AdBlockRuleEngine.parseRulesInto(normalized, singleSet);
      const pair = AdBlocker.extractInlineCosmetics(singleSet);
      AdBlocker.mergeRecordLists(AdBlocker.inlineCustomDomainCosmetic, pair[0]);
      AdBlocker.mergeRecordLists(AdBlocker.inlineCustomDomainExceptions, pair[1]);
    }
    AdBlocker.cachedDocStartNormal = null;
    AdBlocker.cachedDocStartIncognito = null;
    // Sync combined_easylist.txt and full priority order asynchronously
    AdBlocker.rebuildAllRulesAsync(true, onRebuildDone);
    return { status: 'added', rule: normalized };
  }

  private static removeCustomRuleInternal(rule: string, isIncognito: boolean, onRebuildDone?: () => void): boolean {
    const current = isIncognito ? AdBlocker.ephemeralCustomRules : AdBlocker.customRules;
    const next = current.filter((r: string) => r !== rule);
    if (next.length === current.length) { return false; }
    if (isIncognito) {
      AdBlocker.ephemeralCustomRules = next;
      AdBlocker.rebuildEphemeralRules();
      return true;
    }
    AdBlocker.customRules = next;
    StorageService.saveAdBlockCustomRules(AdBlocker.customRules);
    AdBlocker.rebuildAllRulesAsync(true, onRebuildDone);
    return true;
  }

  public static getCustomRules(): string[] { return AdBlocker.getCustomRulesInternal(false); }
  public static addCustomRule(rawRule: string, onRebuildDone?: () => void): AddCustomRuleResult {
    return AdBlocker.addCustomRuleInternal(rawRule, false, onRebuildDone);
  }
  public static removeCustomRule(rule: string, onRebuildDone?: () => void): boolean {
    return AdBlocker.removeCustomRuleInternal(rule, false, onRebuildDone);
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
      whitelistCount: AdBlocker.whitelist.size,
      aiEnabled: AdBlocker.aiEnabled,
      aiMode: AdBlocker.aiMode,
      aiNetReady: AdBlocker.aiNetShield !== null,
      aiDomReady: AdBlocker.aiDomScriptText.length > 0 && AdBlocker.aiDomModelChunks.length > 0,
      totalAiBlockedCount: AdBlocker.totalAiBlockedCount
    };
  }

  // --- Incognito Memory-Only Session Isolation (thin delegators to shared helpers) ---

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
    AdBlocker.aiNetShield?.clearCache();
    AdBlocker.invalidateCaches();
  }

  public static getIncognitoCustomRules(): string[] { return AdBlocker.getCustomRulesInternal(true); }
  public static getIncognitoWhitelistArray(): string[] { return AdBlocker.getWhitelistArrayInternal(true); }
  public static addIncognitoCustomRule(rawRule: string): AddCustomRuleResult { return AdBlocker.addCustomRuleInternal(rawRule, true); }
  public static removeIncognitoCustomRule(rule: string): boolean { return AdBlocker.removeCustomRuleInternal(rule, true); }
  public static removeIncognitoWhitelistHost(host: string): boolean { return AdBlocker.mutateWhitelistHostInternal(host, false, true); }
  public static toggleIncognitoWhitelist(pageUrl: string): boolean { return AdBlocker.toggleWhitelistInternal(pageUrl, true); }

  // --- Whitelist (Normal & Incognito unified internally) ---

  private static getWhitelistSet(isIncognito: boolean): Set<string> {
    return isIncognito ? AdBlocker.ephemeralWhitelist : AdBlocker.whitelist;
  }

  private static getWhitelistArrayInternal(isIncognito: boolean): string[] {
    const hosts: string[] = [];
    AdBlocker.getWhitelistSet(isIncognito).forEach((h: string) => { hosts.push(h); });
    return hosts;
  }

  private static toggleWhitelistInternal(pageUrl: string, isIncognito: boolean): boolean {
    const host = AdBlockRuleEngine.normalizeHost(pageUrl);
    if (host.length === 0) { return false; }
    const set = AdBlocker.getWhitelistSet(isIncognito);
    AdBlocker.invalidateCaches();
    const existing = AdBlockRuleEngine.findSuffixInSet(host, set);
    const added = existing.length === 0;
    if (added) { set.add(host); } else { set.delete(existing); }
    if (!isIncognito) { AdBlocker.syncNativeWhitelist(); }
    return added;
  }

  private static mutateWhitelistHostInternal(host: string, add: boolean, isIncognito: boolean): boolean {
    const norm = AdBlockRuleEngine.normalizeHost(host);
    const set = AdBlocker.getWhitelistSet(isIncognito);
    if (add) {
      if (norm.length === 0 || set.has(norm)) { return false; }
      set.add(norm);
    } else {
      if (!set.has(norm)) { return false; }
      set.delete(norm);
    }
    AdBlocker.invalidateCaches();
    if (!isIncognito) { AdBlocker.syncNativeWhitelist(); }
    return true;
  }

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

  public static toggleWhitelist(pageUrl: string): boolean { return AdBlocker.toggleWhitelistInternal(pageUrl, false); }
  public static addWhitelistHost(host: string): boolean { return AdBlocker.mutateWhitelistHostInternal(host, true, false); }
  public static removeWhitelistHost(host: string): boolean { return AdBlocker.mutateWhitelistHostInternal(host, false, false); }
  public static getWhitelistArray(): string[] { return AdBlocker.getWhitelistArrayInternal(false); }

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
  public static getTotalAiBlockedCount(): number { return AdBlocker.totalAiBlockedCount; }
  public static getTabBlockedCount(tabId: string): number { return AdBlocker.tabBlockedCounts.get(tabId) ?? 0; }
  public static getTabAiHiddenCount(tabId: string): number { return AdBlocker.tabAiHiddenCounts.get(tabId) ?? 0; }
  public static clearTabAiHiddenCount(tabId: string): void {
    if (tabId.length > 0) { AdBlocker.tabAiHiddenCounts.set(tabId, 0); }
  }
  public static syncTabAiHiddenCount(tabId: string, hiddenCount: number): void {
    if (tabId.length === 0) { return; }
    const clamped = (Number.isFinite(hiddenCount) && hiddenCount > 0)
      ? Math.min(Math.floor(hiddenCount), AdBlocker.MAX_TAB_AI_DOM_HITS)
      : 0;
    AdBlocker.tabAiHiddenCounts.set(tabId, clamped);
  }
  public static recordAiDomHit(tabId: string, delta: number = 1): number {
    if (tabId.length === 0) { return 0; }
    const prevHits = AdBlocker.tabAiDomHitCounts.get(tabId) ?? 0;
    if (prevHits >= AdBlocker.MAX_TAB_AI_DOM_HITS) {
      return AdBlocker.getTabBlockedCount(tabId);
    }
    const rawInc = (Number.isFinite(delta) && delta > 0) ? Math.min(Math.floor(delta), 20) : 1;
    const inc = Math.min(rawInc, AdBlocker.MAX_TAB_AI_DOM_HITS - prevHits);
    if (inc <= 0) { return AdBlocker.getTabBlockedCount(tabId); }
    AdBlocker.tabAiDomHitCounts.set(tabId, prevHits + inc);
    AdBlocker.totalAiBlockedCount += inc;
    const nextAi = (AdBlocker.tabAiHiddenCounts.get(tabId) ?? 0) + inc;
    AdBlocker.tabAiHiddenCounts.set(tabId, Math.min(nextAi, AdBlocker.MAX_TAB_AI_DOM_HITS));
    return AdBlocker.recordBlocked(tabId, inc);
  }
  public static recordAiNetHit(tabId: string): number {
    AdBlocker.totalAiBlockedCount += 1;
    if (tabId.length > 0) {
      AdBlocker.tabAiNetCounts.set(tabId, (AdBlocker.tabAiNetCounts.get(tabId) ?? 0) + 1);
    }
    return AdBlocker.recordBlocked(tabId, 1);
  }
  public static resetTabCount(tabId: string): void {
    AdBlocker.tabBlockedCounts.set(tabId, 0);
    AdBlocker.tabAiHiddenCounts.set(tabId, 0);
    AdBlocker.tabAiDomHitCounts.set(tabId, 0);
    AdBlocker.tabAiNetCounts.set(tabId, 0);
    AdBlocker.tabLastPopupMs.delete(tabId);
  }
  public static removeTab(tabId: string): void {
    AdBlocker.tabBlockedCounts.delete(tabId);
    AdBlocker.tabAiHiddenCounts.delete(tabId);
    AdBlocker.tabAiDomHitCounts.delete(tabId);
    AdBlocker.tabAiNetCounts.delete(tabId);
    AdBlocker.tabLastPopupMs.delete(tabId);
    AdBlocker.tabUserAllowedSites.delete(tabId);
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

    if (sourcePageUrl.length > 0 && AdBlocker.isWhitelisted(sourcePageUrl, isIncognito)) { return allow; }

    // 1. Rely on Chromium/Blink authoritative UserActivation for script-triggered popups
    if (!isUserTrigger) { return { blocked: true, reason: 'untriggered_popup' }; }

    // 2. Match EasyList $popup & ad network rules (ephemeral incognito rules take precedence in incognito)
    if (isIncognito && AdBlocker.ephemeralCustomRules.length > 0) {
      if (AdBlockRuleEngine.isPopupExplicitlyAllowed(AdBlocker.ephemeralCompiled, targetUrl, sourcePageUrl)) {
        return allow;
      }
      if (AdBlockRuleEngine.shouldBlockPopupByRules(AdBlocker.ephemeralCompiled, targetUrl, sourcePageUrl)) {
        return { blocked: true, reason: 'ad_popup' };
      }
    }
    if (AdBlockRuleEngine.isPopupExplicitlyAllowed(AdBlocker.compiled, targetUrl, sourcePageUrl)) {
      return allow;
    }
    if (AdBlockRuleEngine.shouldBlockPopupByRules(AdBlocker.compiled, targetUrl, sourcePageUrl)) {
      return { blocked: true, reason: 'ad_popup' };
    }

    // 2.5 L4 AI cross-site malicious popup landing guard
    if (AdBlocker.shouldBlockNavigationByAi(targetUrl, sourcePageUrl, isIncognito)) {
      return { blocked: true, reason: 'ai_popup' };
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
   * Enforces explicit EasyList $document rules (e.g. click-hijack ads that set
   * window.location.href to a known ad landing domain). Never guesses.
   */
  public static evaluateMainFrameRedirect(
    tabId: string,
    targetUrl: string,
    sourcePageUrl: string = '',
    isIncognito: boolean = false,
    allowAiRedirect: boolean = true
  ): NavBlockDecision {
    const allow: NavBlockDecision = { blocked: false, reason: '' };
    if (AdBlocker.enabled && AdBlockRuleEngine.getHttpSchemeEnd(targetUrl) >= 0) {
      if (sourcePageUrl.length > 0 && AdBlocker.isWhitelisted(sourcePageUrl, isIncognito)) { return allow; }
      const targetHost = AdBlockRuleEngine.extractHost(targetUrl);
      if (targetHost.length > 0 && AdBlocker.isSiteTemporarilyAllowed(tabId, targetHost, Date.now())) { return allow; }
      if (isIncognito && AdBlocker.ephemeralCustomRules.length > 0 &&
        AdBlockRuleEngine.isDocumentExplicitlyAllowed(AdBlocker.ephemeralCompiled, targetUrl)) {
        return allow;
      }
      if (AdBlockRuleEngine.isDocumentExplicitlyAllowed(AdBlocker.compiled, targetUrl)) {
        return allow;
      }
      const docSet = (isIncognito && AdBlocker.ephemeralCustomRules.length > 0) ? AdBlocker.ephemeralCompiled : AdBlocker.compiled;
      if (AdBlockRuleEngine.shouldBlockDocumentNavigation(docSet, targetUrl)) {
        return { blocked: true, reason: 'ad_document' };
      }
      if (allowAiRedirect && AdBlocker.popupGuardEnabled && AdBlocker.shouldBlockNavigationByAi(targetUrl, sourcePageUrl, isIncognito)) {
        return { blocked: true, reason: 'ai_redirect' };
      }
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
        AdBlocker.mergeRecordLists(inlineDom, ephPair[0]);
        AdBlocker.mergeRecordLists(inlineExc, ephPair[1]);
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
    return '(function(){try{if(window.__mollyAbStop)window.__mollyAbStop();if(window.__mollyPickerCleanup)window.__mollyPickerCleanup();if(window.__mollyAiShield){window.__mollyAiShield.restoreAll();window.__mollyAiShield.stop();}}catch(e){}})();';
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
        return {
          type: 'pickerClosed', host: '', selector: '', uid: '', probability: 0,
          suggestedSelector: '', previewText: '', hiddenCount: 0, scannedCount: 0, lastPassMs: 0
        };
      }
      if (type === 'pickRule') {
        const host = typeof obj['host'] === 'string' ? AdBlockRuleEngine.normalizeHost(obj['host'] as string) : '';
        const sel = typeof obj['selector'] === 'string' ? AdBlockRuleEngine.sanitizeCssSelector(obj['selector'] as string) : '';
        if (host.length === 0 || sel.length === 0) { return null; }
        return {
          type: 'pickRule', host, selector: sel, uid: '', probability: 0,
          suggestedSelector: '', previewText: '', hiddenCount: 0, scannedCount: 0, lastPassMs: 0
        };
      }
      if (type === 'aiHit') {
        const host = typeof obj['host'] === 'string' ? AdBlockRuleEngine.normalizeHost(obj['host'] as string) : '';
        const uid = typeof obj['uid'] === 'string' ? (obj['uid'] as string).slice(0, 64) : '';
        const rawProb = typeof obj['probability'] === 'number' ? obj['probability'] as number : 0;
        const probability = (Number.isFinite(rawProb) && rawProb >= 0 && rawProb <= 1) ? rawProb : 0;
        const rawSel = typeof obj['suggestedSelector'] === 'string' ? obj['suggestedSelector'] as string : '';
        const suggestedSelector = rawSel.length > 0 ? AdBlockRuleEngine.sanitizeCssSelector(rawSel) : '';
        const previewText = typeof obj['previewText'] === 'string' ? (obj['previewText'] as string).slice(0, 80) : '';
        return {
          type: 'aiHit', host, selector: '', uid, probability,
          suggestedSelector, previewText, hiddenCount: 0, scannedCount: 0, lastPassMs: 0
        };
      }
      if (type === 'aiStats') {
        const host = typeof obj['host'] === 'string' ? AdBlockRuleEngine.normalizeHost(obj['host'] as string) : '';
        const rawHidden = typeof obj['hiddenCount'] === 'number' ? obj['hiddenCount'] as number : 0;
        const rawScanned = typeof obj['scannedCount'] === 'number' ? obj['scannedCount'] as number : 0;
        const rawPassMs = typeof obj['lastPassMs'] === 'number' ? obj['lastPassMs'] as number : 0;
        const hiddenCount = (Number.isFinite(rawHidden) && rawHidden > 0)
          ? Math.min(Math.floor(rawHidden), AdBlocker.MAX_TAB_AI_DOM_HITS) : 0;
        const scannedCount = (Number.isFinite(rawScanned) && rawScanned > 0) ? Math.floor(rawScanned) : 0;
        const lastPassMs = (Number.isFinite(rawPassMs) && rawPassMs > 0) ? rawPassMs : 0;
        return {
          type: 'aiStats', host, selector: '', uid: '', probability: 0,
          suggestedSelector: '', previewText: '', hiddenCount, scannedCount, lastPassMs
        };
      }
    } catch (_e) {}
    return null;
  }
}
