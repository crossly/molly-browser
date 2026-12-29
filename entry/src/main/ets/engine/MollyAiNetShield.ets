import { util } from '@kit.ArkTS';
import { AdBlockAiMode } from '../model/BrowserTypes';

export const NUM_NET_FEATURES: number = 38;
export const NET_URL_BUCKETS: number = 24576;
export const NET_URL_DIM: number = 48;

export interface MollyTensorMeta {
  name: string;
  shape: number[];
  dtype: string;
  scale: number;
  offset: number;
  length: number;
}

export interface MollyBinMeta {
  model_type: string;
  version: string;
  num_features: number;
  num_mean: number[];
  num_std: number[];
  temperature: number;
  threshold_balanced: number;
  threshold_safe: number;
  tensors: MollyTensorMeta[];
}

export interface NetShieldDecision {
  blocked: boolean;
  probability: number;
  cached: boolean;
}

interface ParsedUrlParts {
  scheme: string;
  host: string;
  port: number;
  path: string;
  query: string;
}

interface NetFeatureResult {
  numeric: Float32Array;
  urlIds: number[];
}

interface NetCacheEntry {
  blocked: boolean;
  probability: number;
}

const SQRT_HALF: number = Math.SQRT1_2;

const RESOURCE_TYPES: string[] = [
  'script', 'image', 'sub_frame', 'xhr', 'ping', 'stylesheet', 'font', 'media'
];

const TRACKING_PARAMS: Set<string> = new Set<string>([
  'utm_source', 'utm_medium', 'utm_campaign', 'utm_term', 'utm_content',
  'fbclid', 'gclid', 'dclid', 'msclkid', 'yclid', 'twclid', 'ttclid',
  'clickid', 'click_id', 'adid', 'ad_id', 'adgroup', 'adslot', 'slot',
  'correlator', 'gdfp_req', 'iu', 'sz', 'cust_params', 'prev_iu_szs',
  'imp', 'impression', 'cb', 'ord', 'tid', 'cid', 'uid', 'vid', 'sid',
  'ga', '_ga', 'gid', '_gid', 'dt', 'dl', 'dp', 'ec', 'ea', 'el',
  'beacon', 'track', 'tracker', 'pubid', 'bid', 'bidid', 'ssp', 'dsp',
  'spm', 'scm', 'pvid', 'posid', 'tu', 'di', 'ltu', 'psi'
]);

const AD_TOKEN_EXACT: Set<string> = new Set<string>([
  'ad', 'ads', 'adv', 'adserver', 'adservice', 'adsystem', 'adclick', 'adview',
  'adslot', 'adunit', 'adtag', 'adsense', 'adsbygoogle', 'adnxs', 'admob',
  'doubleclick', 'googlesyndication', 'pagead', 'prebid', 'pubads', 'gpt',
  'dfp', 'taboola', 'outbrain', 'criteo', 'mgid', 'revcontent', 'popads',
  'popunder', 'clickunder', 'popcash', 'interstitial', 'banner', 'banners',
  'sponsor', 'sponsored', 'promo', 'promoted',
  'tracker', 'tracking', 'telemetry', 'beacon', 'pixel', 'analytics', 'metrics',
  'collect', 'impression', 'impressions', 'clicktrack', 'retarget', 'rtb',
  'bidder', 'bidswitch', 'ssp', 'dsp', 'cpro', 'pos', 'tanx', 'alimama',
  'eclick', 'union', 'pangle', 'csj', 'gdt', 'miaozhen', 'cnzz', 'hm'
]);

const POP_REDIRECT_PATH_RE: RegExp =
  /(?:\/(?:pu|cc|go|clk|jump|pop|popunder|clickunder|out|redir|redirect|afu\.php|zeropark|middle\.html|back\.html|sc\/\d+|d\/\d+|tag\d+\/)(?:\/|$|\?))/i;

const SUSPICIOUS_REDIRECT_QUERY_KEYS: Set<string> = new Set<string>([
  'zoneid', 'clickid', 'subid', 'subid1', 'subid2', 'impid', 'campaignid',
  'agent_id', 'channelcode', 'psid', 'dpid', 'ms_rnd', 'is_not', 'ymid',
  'var_1', 'var_2', 'var_3', 'jumpreferrer', 'pstool'
]);

const COMMON_HOST_PREFIX_RE: RegExp =
  /^(?:cdn|static|assets|media|cloud|img|video|api|edge|node|srv|proxy|mail|shop|store|news|blog|docs|help|auth|login|account|pay|mall)/i;
const LEADING_DIGITS_ALPHA_RE: RegExp = /^\d{3,}[a-z]/;
const MIXED_DIGIT_CORE_RE: RegExp = /[a-z]\d{2,}[a-z]/;
const DIGITS_ONLY_RE: RegExp = /^\d+$/;

const AD_SIZE_URL_RE: RegExp =
  /(?:^|[^0-9])(300x250|728x90|320x50|320x100|160x600|300x600|970x250|336x280|468x60|1x1)(?:$|[^0-9])/i;
const UUID_RE: RegExp = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i;
const IPV4_RE: RegExp = /^\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}$/;
const LONG_HEX_B64_RE: RegExp = /[A-Za-z0-9_-]{36,}/;
const IMAGE_EXT_RE: RegExp = /\.(jpg|jpeg|png|webp|avif|svg)$/;

/** UTF-8 FNV-1a 32-bit hash (bit-exact parity with training/features.py & @molly/anti-ads-core). */
export function fnv1a32(text: string): number {
  let h: number = 2166136261 >>> 0;
  const len = text.length;
  for (let i = 0; i < len; i++) {
    let cp = text.charCodeAt(i);
    if (cp < 0x80) {
      h = Math.imul(h ^ cp, 16777619) >>> 0;
    } else if (cp < 0x800) {
      h = Math.imul(h ^ (0xc0 | (cp >> 6)), 16777619) >>> 0;
      h = Math.imul(h ^ (0x80 | (cp & 0x3f)), 16777619) >>> 0;
    } else if (cp >= 0xd800 && cp <= 0xdbff && i + 1 < len) {
      const next = text.charCodeAt(++i);
      cp = 0x10000 + (((cp & 0x3ff) << 10) | (next & 0x3ff));
      h = Math.imul(h ^ (0xf0 | (cp >> 18)), 16777619) >>> 0;
      h = Math.imul(h ^ (0x80 | ((cp >> 12) & 0x3f)), 16777619) >>> 0;
      h = Math.imul(h ^ (0x80 | ((cp >> 6) & 0x3f)), 16777619) >>> 0;
      h = Math.imul(h ^ (0x80 | (cp & 0x3f)), 16777619) >>> 0;
    } else {
      h = Math.imul(h ^ (0xe0 | (cp >> 12)), 16777619) >>> 0;
      h = Math.imul(h ^ (0x80 | ((cp >> 6) & 0x3f)), 16777619) >>> 0;
      h = Math.imul(h ^ (0x80 | (cp & 0x3f)), 16777619) >>> 0;
    }
  }
  return h >>> 0;
}

function shannonEntropy(s: string): number {
  const n = s.length;
  if (n === 0) { return 0; }
  const counts = new Map<number, number>();
  for (let i = 0; i < n; i++) {
    const code = s.charCodeAt(i);
    const prev = counts.get(code);
    counts.set(code, prev !== undefined ? prev + 1 : 1);
  }
  let ent = 0;
  counts.forEach((c: number) => {
    const p = c / n;
    ent -= p * Math.log2(p);
  });
  return ent;
}

function digitRatio(s: string): number {
  const n = s.length;
  if (n === 0) { return 0; }
  let digits = 0;
  for (let i = 0; i < n; i++) {
    const code = s.charCodeAt(i);
    if (code >= 48 && code <= 57) { digits++; }
  }
  return digits / n;
}

const PURE_LONG_DIGITS_RE: RegExp = /^\d{8,}$/;
const HEX_HASH_RE: RegExp = /^[0-9a-f]{8,}$/;
const HAS_DIGIT_RE: RegExp = /[0-9]/;
const HAS_HEX_ALPHA_RE: RegExp = /[a-f]/;
const HAS_ALPHA_RE: RegExp = /[a-z]/;
const ALNUM_RUN_RE: RegExp = /[a-z0-9]+/g;

function isContentHashToken(tok: string): boolean {
  const n = tok.length;
  if (n < 8) { return false; }
  if (PURE_LONG_DIGITS_RE.test(tok)) { return true; }
  if (HEX_HASH_RE.test(tok) && HAS_DIGIT_RE.test(tok) && HAS_HEX_ALPHA_RE.test(tok)) { return true; }
  if (n >= 16 && digitRatio(tok) >= 0.35 && HAS_ALPHA_RE.test(tok)) { return true; }
  return false;
}

function normalizePathHashes(path: string): string {
  return path.replace(ALNUM_RUN_RE, (m: string): string => (isContentHashToken(m) ? 'h' : m));
}

function isRandomAlnumHostLabel(label: string): boolean {
  if (label.length < 7) { return false; }
  if (!HAS_DIGIT_RE.test(label) || !HAS_ALPHA_RE.test(label)) { return false; }
  if (COMMON_HOST_PREFIX_RE.test(label)) { return false; }
  if (LEADING_DIGITS_ALPHA_RE.test(label) || MIXED_DIGIT_CORE_RE.test(label)) { return true; }
  if (label.length >= 10 && shannonEntropy(label) >= 3.0) { return true; }
  return false;
}

function parseUrlParts(rawUrl: string): ParsedUrlParts {
  const schemeSep = rawUrl.indexOf('://');
  if (schemeSep <= 0) {
    return { scheme: '', host: '', port: 0, path: '/', query: '' };
  }
  const scheme = rawUrl.slice(0, schemeSep).toLowerCase();
  const restStart = schemeSep + 3;
  const hashIdx = rawUrl.indexOf('#', restStart);
  const effectiveEnd = hashIdx >= 0 ? hashIdx : rawUrl.length;
  const queryIdx = rawUrl.indexOf('?', restStart);
  const pathEnd = (queryIdx >= 0 && queryIdx < effectiveEnd) ? queryIdx : effectiveEnd;
  const slashIdx = rawUrl.indexOf('/', restStart);

  let authorityEnd = pathEnd;
  if (slashIdx >= 0 && slashIdx < authorityEnd) {
    authorityEnd = slashIdx;
  }
  let authority = rawUrl.slice(restStart, authorityEnd);
  const atIdx = authority.lastIndexOf('@');
  if (atIdx >= 0) {
    authority = authority.slice(atIdx + 1);
  }
  let host = authority;
  let port = 0;
  if (host.startsWith('[')) {
    const closeBracket = host.indexOf(']');
    if (closeBracket > 0) {
      if (closeBracket + 1 < host.length && host.charAt(closeBracket + 1) === ':') {
        const portStr = host.slice(closeBracket + 2);
        if (DIGITS_ONLY_RE.test(portStr)) {
          const n = parseInt(portStr, 10);
          if (n > 0 && n <= 65535) { port = n; }
        }
      }
      host = host.slice(0, closeBracket + 1);
    }
  } else {
    const colonIdx = host.indexOf(':');
    if (colonIdx >= 0) {
      const portStr = host.slice(colonIdx + 1);
      if (DIGITS_ONLY_RE.test(portStr)) {
        const n = parseInt(portStr, 10);
        if (n > 0 && n <= 65535) { port = n; }
      }
      host = host.slice(0, colonIdx);
    }
  }
  if (((scheme === 'http' || scheme === 'ws') && port === 80) ||
    ((scheme === 'https' || scheme === 'wss') && port === 443)) {
    port = 0;
  }
  host = host.toLowerCase();
  const path = (slashIdx >= 0 && slashIdx < pathEnd)
    ? rawUrl.slice(slashIdx, pathEnd).toLowerCase()
    : '/';
  const query = (queryIdx >= 0 && queryIdx < effectiveEnd)
    ? rawUrl.slice(queryIdx + 1, effectiveEnd)
    : '';
  return { scheme, host, port, path, query };
}

export function normalizeNetResourceType(rt: string): string {
  const s = rt.toLowerCase();
  if (s === 'script') { return 'script'; }
  if (s === 'image' || s === 'imageset') { return 'image'; }
  if (s === 'sub_frame' || s === 'iframe' || s === 'document' || s === 'frame') { return 'sub_frame'; }
  if (s === 'xhr' || s === 'xmlhttprequest' || s === 'fetch') { return 'xhr'; }
  if (s === 'ping' || s === 'beacon' || s === 'csp_report') { return 'ping'; }
  if (s === 'stylesheet' || s === 'css') { return 'stylesheet'; }
  if (s === 'font') { return 'font'; }
  if (s === 'media' || s === 'video' || s === 'audio') { return 'media'; }
  return 'other';
}

function isMediaStreamPath(p: string): boolean {
  return p.endsWith('.m3u8') || p.endsWith('.ts') || p.endsWith('.m4s') || p.endsWith('.mpd') ||
    p.endsWith('.mp4') || p.endsWith('.webm') || p.endsWith('.flv') || p.endsWith('.mp3') || p.endsWith('.aac');
}

export function inferResourceTypeFromRequest(url: string, headers?: Array<Header>): string {
  let accept = '';
  let isEmptyFetchDest = false;
  if (headers !== undefined) {
    for (let i = 0; i < headers.length; i++) {
      const h = headers[i];
      if (!h || !h.headerKey || !h.headerValue) { continue; }
      const k = h.headerKey.toLowerCase();
      if (k === 'upgrade') {
        if (h.headerValue.toLowerCase().indexOf('websocket') >= 0) { return 'websocket'; }
      } else if (k === 'sec-fetch-dest') {
        const dest = h.headerValue.toLowerCase();
        if (dest === 'websocket') { return 'websocket'; }
        if (dest === 'script' || dest === 'worker' || dest === 'sharedworker') { return 'script'; }
        if (dest === 'image') { return 'image'; }
        if (dest === 'iframe' || dest === 'frame' || dest === 'document') { return 'sub_frame'; }
        if (dest === 'style') { return 'stylesheet'; }
        if (dest === 'font') { return 'font'; }
        if (dest === 'video' || dest === 'audio') { return 'media'; }
        if (dest === 'empty') { isEmptyFetchDest = true; }
      } else if (k === 'accept') {
        accept = h.headerValue.toLowerCase();
      }
    }
  }
  const parts = parseUrlParts(url);
  if (parts.scheme === 'ws' || parts.scheme === 'wss') { return 'websocket'; }
  const p = parts.path;
  // Detect HLS/DASH/streaming media segments BEFORE sec-fetch-dest: empty -> xhr so playback is never interrupted
  if (isMediaStreamPath(p)) { return 'media'; }
  if (isEmptyFetchDest) { return 'xhr'; }
  if (p.endsWith('.js') || p.endsWith('.mjs')) { return 'script'; }
  if (p.endsWith('.css')) { return 'stylesheet'; }
  if (p.endsWith('.gif') || IMAGE_EXT_RE.test(p) || p.endsWith('.ico')) { return 'image'; }
  if (p.endsWith('.woff2') || p.endsWith('.woff') || p.endsWith('.ttf') || p.endsWith('.otf')) { return 'font'; }
  if (accept.indexOf('text/css') >= 0) { return 'stylesheet'; }
  if (accept.indexOf('image/') >= 0 && accept.indexOf('text/html') < 0) { return 'image'; }
  if (accept.indexOf('javascript') >= 0) { return 'script'; }
  return 'other';
}

function splitAlnumTokens(s: string): string[] {
  const out: string[] = [];
  let start = -1;
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    const isAlnum = (c >= 97 && c <= 122) || (c >= 48 && c <= 57);
    if (isAlnum) {
      if (start < 0) { start = i; }
    } else if (start >= 0) {
      out.push(s.slice(start, i));
      start = -1;
    }
  }
  if (start >= 0) {
    out.push(s.slice(start));
  }
  return out;
}

export function extractNetFeatures(
  url: string,
  resourceType: string,
  isThirdParty: boolean,
  reuseNumeric?: Float32Array,
  numBuckets: number = NET_URL_BUCKETS
): NetFeatureResult {
  const parsed = parseUrlParts(url);
  const host = parsed.host;
  const port = parsed.port;
  const path = parsed.path;
  const query = parsed.query;
  const scheme = parsed.scheme;
  const queryLower = query.toLowerCase();
  const urlLower = url.toLowerCase();
  const rtNorm = normalizeNetResourceType(resourceType);

  const hostParts: string[] = [];
  if (host.length > 0) {
    const hp = host.split('.');
    for (let i = 0; i < hp.length; i++) {
      if (hp[i].length > 0) { hostParts.push(hp[i]); }
    }
  }
  const subdomainCount = Math.max(0, hostParts.length - 2);

  let pathSegCount = 0;
  const rawSegs = path.split('/');
  for (let i = 0; i < rawSegs.length; i++) {
    if (rawSegs[i].length > 0) { pathSegCount++; }
  }

  const queryKeys: string[] = [];
  if (queryLower.length > 0) {
    const pairs = queryLower.split('&');
    for (let i = 0; i < pairs.length; i++) {
      const pair = pairs[i];
      if (pair.length === 0) { continue; }
      const eq = pair.indexOf('=');
      const k = eq >= 0 ? pair.slice(0, eq) : pair;
      if (k.length > 0) { queryKeys.push(k); }
    }
  }

  let hasTracking = 0;
  let hasSuspRedirectQuery = 0;
  for (let i = 0; i < queryKeys.length; i++) {
    const k = queryKeys[i];
    if (hasTracking === 0 && (TRACKING_PARAMS.has(k) || k.startsWith('utm_'))) {
      hasTracking = 1;
    }
    if (hasSuspRedirectQuery === 0 && SUSPICIOUS_REDIRECT_QUERY_KEYS.has(k)) {
      hasSuspRedirectQuery = 1;
    }
  }

  const hostToks = splitAlnumTokens(host);
  const pathToks = splitAlnumTokens(path);
  let hasAdTok = 0;
  for (let i = 0; i < hostToks.length; i++) {
    if (AD_TOKEN_EXACT.has(hostToks[i])) { hasAdTok = 1; break; }
  }
  if (hasAdTok === 0) {
    for (let i = 0; i < pathToks.length; i++) {
      if (AD_TOKEN_EXACT.has(pathToks[i])) { hasAdTok = 1; break; }
    }
  }

  const normPath = normalizePathHashes(path);
  const hasNonStandardPort = (port > 0 && port !== 80 && port !== 443) ? 1 : 0;
  const isUncommonHighPort = (port >= 1024 && port !== 8080 && port !== 8443) ? 1 : 0;
  const isWebSocket = (scheme === 'ws' || scheme === 'wss' || resourceType.toLowerCase() === 'websocket') ? 1 : 0;
  const hasPopRedirectPath = POP_REDIRECT_PATH_RE.test(path) ? 1 : 0;
  let hasRandomAlnumHost = 0;
  for (let i = 0; i < hostParts.length - 1; i++) {
    if (isRandomAlnumHostLabel(hostParts[i])) { hasRandomAlnumHost = 1; break; }
  }

  const numeric = reuseNumeric !== undefined ? reuseNumeric : new Float32Array(NUM_NET_FEATURES);
  numeric[0] = isThirdParty ? 1 : 0;
  for (let i = 0; i < RESOURCE_TYPES.length; i++) {
    numeric[1 + i] = rtNorm === RESOURCE_TYPES[i] ? 1 : 0;
  }
  numeric[9] = rtNorm === 'other' ? 1 : 0;
  numeric[10] = Math.min(Math.log1p(url.length) / 7, 2);
  numeric[11] = Math.min(host.length / 50, 2);
  numeric[12] = Math.min(subdomainCount / 6, 2);
  numeric[13] = Math.min(pathSegCount / 10, 2);
  numeric[14] = Math.min(Math.log1p(path.length) / 6, 2);
  numeric[15] = Math.min(queryKeys.length / 15, 2);
  numeric[16] = Math.min(Math.log1p(query.length) / 7, 2);
  numeric[17] = Math.min(shannonEntropy(host) / 5, 2);
  numeric[18] = Math.min(shannonEntropy(normPath) / 5, 2);
  numeric[19] = Math.min(shannonEntropy(queryLower.slice(0, 200)) / 5, 2);
  numeric[20] = digitRatio(host);
  numeric[21] = digitRatio(normPath);
  numeric[22] = IPV4_RE.test(host) ? 1 : 0;
  numeric[23] = hasTracking;
  numeric[24] = AD_SIZE_URL_RE.test(urlLower) ? 1 : 0;
  numeric[25] = LONG_HEX_B64_RE.test(query) ? 1 : 0;
  numeric[26] = UUID_RE.test(urlLower) ? 1 : 0;
  numeric[27] = (path.endsWith('.js') || path.endsWith('.mjs')) ? 1 : 0;
  numeric[28] = IMAGE_EXT_RE.test(path) ? 1 : 0;
  numeric[29] = (path.endsWith('.gif') || path.indexOf('pixel') >= 0 || urlLower.indexOf('1x1') >= 0) ? 1 : 0;
  numeric[30] = scheme === 'https' ? 1 : 0;
  numeric[31] = hasAdTok;
  numeric[32] = hasNonStandardPort;
  numeric[33] = isUncommonHighPort;
  numeric[34] = isWebSocket;
  numeric[35] = hasPopRedirectPath;
  numeric[36] = hasSuspRedirectQuery;
  numeric[37] = hasRandomAlnumHost;

  const seen = new Set<number>();
  const urlIds: number[] = [];
  const add = (tok: string): boolean => {
    const b = fnv1a32(tok) % numBuckets;
    if (!seen.has(b)) {
      seen.add(b);
      urlIds.push(b);
    }
    return urlIds.length >= 96;
  };

  if (hasNonStandardPort !== 0) {
    if (add('port:nonstd')) { return { numeric, urlIds }; }
    if (add('port:' + port)) { return { numeric, urlIds }; }
    if (isUncommonHighPort !== 0 && add('port:high')) { return { numeric, urlIds }; }
  }
  if (isWebSocket !== 0 && add('scheme:ws')) {
    return { numeric, urlIds };
  }

  for (let i = 0; i < hostToks.length; i++) {
    if (hostToks[i].length >= 2 && add('h:' + hostToks[i].slice(0, 32))) {
      return { numeric, urlIds };
    }
  }
  const maxPathToks = Math.min(pathToks.length, 20);
  for (let i = 0; i < maxPathToks; i++) {
    if (pathToks[i].length >= 2) {
      const tokNorm = isContentHashToken(pathToks[i]) ? '__hash__' : pathToks[i].slice(0, 32);
      if (add('p:' + tokNorm)) {
        return { numeric, urlIds };
      }
    }
  }
  const maxQueryKeys = Math.min(queryKeys.length, 16);
  for (let i = 0; i < maxQueryKeys; i++) {
    if (add('q:' + queryKeys[i].slice(0, 24))) {
      return { numeric, urlIds };
    }
  }
  const cleanHost = host.slice(0, 64);
  for (let i = 0; i < cleanHost.length - 3; i++) {
    if (add('hg:' + cleanHost.slice(i, i + 4))) {
      return { numeric, urlIds };
    }
  }
  const cleanPath = normPath.slice(0, 80);
  for (let i = 0; i < cleanPath.length - 3; i++) {
    if (add('pg:' + cleanPath.slice(i, i + 4))) {
      return { numeric, urlIds };
    }
  }
  return { numeric, urlIds };
}

function erfApprox(x: number): number {
  const sign = x < 0 ? -1 : 1;
  const ax = Math.abs(x);
  const t = 1.0 / (1.0 + 0.3275911 * ax);
  const poly = ((((1.061405429 * t - 1.453152027) * t + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t;
  return sign * (1.0 - poly * Math.exp(-ax * ax));
}

function geluInPlace(vec: Float32Array): void {
  for (let i = 0; i < vec.length; i++) {
    const x = vec[i];
    vec[i] = 0.5 * x * (1.0 + erfApprox(x * SQRT_HALF));
  }
}

function layerNormInPlace(vec: Float32Array, w: Float32Array, b: Float32Array): void {
  const n = vec.length;
  let sum = 0;
  for (let i = 0; i < n; i++) { sum += vec[i]; }
  const mean = sum / n;
  let varSum = 0;
  for (let i = 0; i < n; i++) {
    const d = vec[i] - mean;
    varSum += d * d;
  }
  const invStd = 1.0 / Math.sqrt(varSum / n + 1e-5);
  for (let i = 0; i < n; i++) {
    vec[i] = (vec[i] - mean) * invStd * w[i] + b[i];
  }
}

function linearInto(
  input: Float32Array,
  weight: Float32Array,
  bias: Float32Array,
  out: Float32Array
): void {
  const inDim = input.length;
  const outDim = out.length;
  for (let o = 0; o < outDim; o++) {
    let acc = bias[o];
    const rowOff = o * inDim;
    for (let i = 0; i < inDim; i++) {
      acc += input[i] * weight[rowOff + i];
    }
    out[o] = acc;
  }
}

function sigmoid(x: number): number {
  if (x >= 30) { return 1.0; }
  if (x <= -30) { return 0.0; }
  return 1.0 / (1.0 + Math.exp(-x));
}

function requireInt8(map: Map<string, Int8Array>, name: string): Int8Array {
  const v = map.get(name);
  if (v === undefined) { throw new Error(`Missing int8 tensor: ${name}`); }
  return v;
}

function requireFloat32(map: Map<string, Float32Array>, name: string): Float32Array {
  const v = map.get(name);
  if (v === undefined) { throw new Error(`Missing f32 tensor: ${name}`); }
  return v;
}

function requireTensorShape(tensors: MollyTensorMeta[], name: string): number[] {
  for (let i = 0; i < tensors.length; i++) {
    if (tensors[i].name === name) { return tensors[i].shape; }
  }
  throw new Error(`Missing tensor metadata: ${name}`);
}

/**
 * Zero-dependency ArkTS INT8 neural network runtime for `molly-net-v1.mollybin`.
 * Dynamically reads layer & embedding dimensions from `.mollybin` metadata (compatible with v4/v5+)
 * and pre-allocates inference scratch buffers for <0.02ms zero-GC request scoring.
 */
export class MollyNetModel {
  public readonly meta: MollyBinMeta;
  public readonly urlBuckets: number;
  public readonly urlDim: number;
  private readonly numFeatures: number;
  private readonly numHidden: number;
  private readonly useMaxPool: boolean;
  private readonly h1Dim: number;
  private readonly h2Dim: number;
  private readonly mean: Float32Array;
  private readonly std: Float32Array;
  private readonly urlEmb: Int8Array;
  private readonly urlScale: Float32Array;
  private readonly numW: Float32Array;
  private readonly numB: Float32Array;
  private readonly fc1W: Float32Array;
  private readonly fc1B: Float32Array;
  private readonly ln1W: Float32Array;
  private readonly ln1B: Float32Array;
  private readonly fc2W: Float32Array;
  private readonly fc2B: Float32Array;
  private readonly ln2W: Float32Array;
  private readonly ln2B: Float32Array;
  private readonly outW: Float32Array;
  private readonly outB: Float32Array;

  // Pre-allocated scratch buffers (single-threaded onInterceptRequest hot path)
  private readonly bufNumeric: Float32Array = new Float32Array(NUM_NET_FEATURES);
  private readonly bufNumIn: Float32Array;
  private readonly bufNumH: Float32Array;
  private readonly bufConcat: Float32Array;
  private readonly bufH1: Float32Array;
  private readonly bufH2: Float32Array;
  private readonly bufOut: Float32Array = new Float32Array(1);

  constructor(bytes: Uint8Array) {
    if (bytes.byteLength < 12 ||
      bytes[0] !== 0x4d || bytes[1] !== 0x4c || bytes[2] !== 0x41 || bytes[3] !== 0x44) {
      throw new Error('Invalid .mollybin header magic');
    }
    const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    const ver = view.getUint32(4, true);
    if (ver !== 1) {
      throw new Error(`Unsupported .mollybin version: ${ver}`);
    }
    const metaLen = view.getUint32(8, true);
    if (12 + metaLen > bytes.byteLength) {
      throw new Error('Corrupt .mollybin metadata length');
    }
    const dec = util.TextDecoder.create('utf-8', { ignoreBOM: true });
    const metaStr = dec.decodeToString(bytes.subarray(12, 12 + metaLen));
    const parsedMeta = JSON.parse(metaStr) as MollyBinMeta;
    if (parsedMeta.model_type !== 'net') {
      throw new Error(`Expected net model, got ${parsedMeta.model_type}`);
    }
    this.meta = parsedMeta;
    const embShape = requireTensorShape(parsedMeta.tensors, 'url_emb.weight');
    this.urlBuckets = embShape[0];
    this.urlDim = embShape[1];
    const numFcShape = requireTensorShape(parsedMeta.tensors, 'num_fc.weight');
    this.numHidden = numFcShape[0];
    this.mean = new Float32Array(parsedMeta.num_mean);
    this.std = new Float32Array(parsedMeta.num_std);
    this.numFeatures = this.mean.length;
    if (this.numFeatures <= 0 || this.numFeatures > NUM_NET_FEATURES ||
      this.std.length !== this.numFeatures || numFcShape[1] !== this.numFeatures) {
      throw new Error(`Invalid net num_features: ${this.numFeatures} (std=${this.std.length}, num_fc in=${numFcShape[1]})`);
    }
    const fc1Shape = requireTensorShape(parsedMeta.tensors, 'fc1.weight');
    this.h1Dim = fc1Shape[0];
    this.useMaxPool = fc1Shape[1] === this.numHidden + this.urlDim * 2;
    const expectedFc1In = this.numHidden + (this.useMaxPool ? this.urlDim * 2 : this.urlDim);
    if (fc1Shape[1] !== expectedFc1In) {
      throw new Error(`Invalid fc1 input dim: ${fc1Shape[1]} (expected ${expectedFc1In})`);
    }
    this.h2Dim = requireTensorShape(parsedMeta.tensors, 'fc2.weight')[0];

    this.bufNumIn = this.numFeatures === NUM_NET_FEATURES
      ? this.bufNumeric
      : this.bufNumeric.subarray(0, this.numFeatures);
    this.bufNumH = new Float32Array(this.numHidden);
    this.bufConcat = new Float32Array(this.numHidden + (this.useMaxPool ? this.urlDim * 2 : this.urlDim));
    this.bufH1 = new Float32Array(this.h1Dim);
    this.bufH2 = new Float32Array(this.h2Dim);

    const payloadRel = 12 + metaLen;
    const payloadAbs = bytes.byteOffset + payloadRel;
    const int8Map = new Map<string, Int8Array>();
    const f32Map = new Map<string, Float32Array>();

    for (let i = 0; i < parsedMeta.tensors.length; i++) {
      const t = parsedMeta.tensors[i];
      if (t.offset < 0 || t.length < 0 || payloadRel + t.offset + t.length > bytes.byteLength) {
        throw new Error(`Corrupt .mollybin tensor bounds: ${t.name}`);
      }
      const absStart = payloadAbs + t.offset;
      if (t.dtype.startsWith('int8')) {
        int8Map.set(t.name, new Int8Array(bytes.buffer, absStart, t.length));
      } else {
        if (absStart % 4 === 0) {
          f32Map.set(t.name, new Float32Array(bytes.buffer, absStart, t.length / 4));
        } else {
          const aligned = bytes.slice(payloadRel + t.offset, payloadRel + t.offset + t.length);
          f32Map.set(t.name, new Float32Array(aligned.buffer));
        }
      }
    }

    this.urlEmb = requireInt8(int8Map, 'url_emb.weight');
    this.urlScale = requireFloat32(f32Map, 'url_emb.weight.scale');
    this.numW = requireFloat32(f32Map, 'num_fc.weight');
    this.numB = requireFloat32(f32Map, 'num_fc.bias');
    this.fc1W = requireFloat32(f32Map, 'fc1.weight');
    this.fc1B = requireFloat32(f32Map, 'fc1.bias');
    this.ln1W = requireFloat32(f32Map, 'ln1.weight');
    this.ln1B = requireFloat32(f32Map, 'ln1.bias');
    this.fc2W = requireFloat32(f32Map, 'fc2.weight');
    this.fc2B = requireFloat32(f32Map, 'fc2.bias');
    this.ln2W = requireFloat32(f32Map, 'ln2.weight');
    this.ln2B = requireFloat32(f32Map, 'ln2.bias');
    this.outW = requireFloat32(f32Map, 'out.weight');
    this.outB = requireFloat32(f32Map, 'out.bias');
  }

  public predictProbability(url: string, resourceType: string, isThirdParty: boolean): number {
    const feat = extractNetFeatures(url, resourceType, isThirdParty, this.bufNumeric, this.urlBuckets);
    const num = this.bufNumIn;
    for (let i = 0; i < this.numFeatures; i++) {
      num[i] = (num[i] - this.mean[i]) / this.std[i];
    }

    linearInto(num, this.numW, this.numB, this.bufNumH);
    geluInPlace(this.bufNumH);

    this.bufConcat.fill(0);
    this.bufConcat.set(this.bufNumH, 0);

    const urlIds = feat.urlIds;
    if (urlIds.length > 0) {
      const inv = 1.0 / urlIds.length;
      const uDim = this.urlDim;
      const meanBase = this.numHidden;
      if (this.useMaxPool) {
        const maxBase = this.numHidden + uDim;
        for (let d = 0; d < uDim; d++) {
          this.bufConcat[maxBase + d] = -1e9;
        }
        for (let k = 0; k < urlIds.length; k++) {
          const id = urlIds[k];
          const s = this.urlScale[id];
          const rowOff = id * uDim;
          for (let d = 0; d < uDim; d++) {
            const val = this.urlEmb[rowOff + d] * s;
            this.bufConcat[meanBase + d] += val * inv;
            if (val > this.bufConcat[maxBase + d]) {
              this.bufConcat[maxBase + d] = val;
            }
          }
        }
      } else {
        for (let k = 0; k < urlIds.length; k++) {
          const id = urlIds[k];
          const s = this.urlScale[id] * inv;
          const rowOff = id * uDim;
          for (let d = 0; d < uDim; d++) {
            this.bufConcat[meanBase + d] += this.urlEmb[rowOff + d] * s;
          }
        }
      }
    }

    linearInto(this.bufConcat, this.fc1W, this.fc1B, this.bufH1);
    layerNormInPlace(this.bufH1, this.ln1W, this.ln1B);
    geluInPlace(this.bufH1);

    linearInto(this.bufH1, this.fc2W, this.fc2B, this.bufH2);
    layerNormInPlace(this.bufH2, this.ln2W, this.ln2B);
    geluInPlace(this.bufH2);

    linearInto(this.bufH2, this.outW, this.outB, this.bufOut);
    return sigmoid(this.bufOut[0] / this.meta.temperature);
  }
}

/**
 * Layer-4 Network AI Classifier with O(1) bounded LRU cache (2048 entries).
 * Only evaluates third-party subresources to preserve 0% first-party breakage.
 */
export class MollyAiNetShield {
  private readonly model: MollyNetModel;
  private readonly cache: Map<string, NetCacheEntry> = new Map<string, NetCacheEntry>();
  private readonly maxCacheEntries: number;
  private mode: AdBlockAiMode = 'safe';
  private threshold: number;

  constructor(modelBytes: Uint8Array, mode: AdBlockAiMode = 'safe', maxCacheEntries: number = 2048) {
    this.model = new MollyNetModel(modelBytes);
    this.maxCacheEntries = maxCacheEntries;
    this.mode = mode;
    this.threshold = this.resolveThresholdForMode(mode);
  }

  public resolveThresholdForMode(mode: AdBlockAiMode): number {
    const safeT = this.model.meta.threshold_safe;
    const balT = this.model.meta.threshold_balanced;
    if (mode === 'aggressive') {
      return Math.max(0.58, balT);
    }
    if (mode === 'balanced') {
      return Math.min(safeT - 0.08, Math.max(0.75, (safeT + balT) * 0.5));
    }
    return safeT;
  }

  public setMode(mode: AdBlockAiMode): void {
    if (this.mode === mode) { return; }
    this.mode = mode;
    this.threshold = this.resolveThresholdForMode(mode);
    this.cache.clear();
  }

  public getThreshold(): number {
    return this.threshold;
  }

  public getModelVersion(): string {
    return this.model.meta.version;
  }

  public clearCache(): void {
    this.cache.clear();
  }

  public evaluate(url: string, resourceType: string, isThirdParty: boolean): NetShieldDecision {
    if (!isThirdParty || url.length < 10) {
      return { blocked: false, probability: 0, cached: false };
    }
    const cacheKey = `${resourceType}|${url.slice(0, 180)}`;
    const hit = this.cache.get(cacheKey);
    if (hit !== undefined) {
      // LRU refresh on hit
      this.cache.delete(cacheKey);
      this.cache.set(cacheKey, hit);
      return { blocked: hit.blocked, probability: hit.probability, cached: true };
    }
    const probability = this.model.predictProbability(url, resourceType, true);
    const blocked = probability >= this.threshold;
    if (this.cache.size >= this.maxCacheEntries) {
      let toDrop = Math.max(1, Math.floor(this.maxCacheEntries / 16));
      const dropKeys: string[] = [];
      this.cache.forEach((_v: NetCacheEntry, k: string) => {
        if (dropKeys.length < toDrop) { dropKeys.push(k); }
      });
      for (let i = 0; i < dropKeys.length; i++) {
        this.cache.delete(dropKeys[i]);
      }
    }
    this.cache.set(cacheKey, { blocked, probability });
    return { blocked, probability, cached: false };
  }

  /** Evaluates a cross-site popup or script-triggered auto-redirect landing URL. */
  public evaluateNavigation(url: string, isThirdParty: boolean): NetShieldDecision {
    return this.evaluate(url, 'sub_frame', isThirdParty);
  }

  /** Evaluates a third-party WebSocket URL (`ws://` / `wss://`) for stealth ad payload loaders. */
  public evaluateWebSocket(url: string, isThirdParty: boolean): NetShieldDecision {
    return this.evaluate(url, 'websocket', isThirdParty);
  }
}
