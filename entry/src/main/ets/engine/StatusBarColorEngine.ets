import { BrowserPalette } from '../theme/BrowserTheme';

export const MOLLY_THEME_COLOR_BRIDGE = '__mollyThemeColorBridge';

export interface SampledThemeColor {
  hex: string;
  pageNativeDark: boolean;
  valid: boolean;
}

/**
 * Universal W3C status-bar color fusion engine (Visual-Edge-First + 7-Point Consensus).
 * Strictly zero domain, URL, or site-specific selector hardcoding:
 *  1) 7-point top-edge rendered background consensus via document.elementsFromPoint
 *     (WeakMap-memoized ancestor opacity up to 16 levels, linear/radial gradient direction
 *      handling, and 1x1 offscreen Canvas fallback for CSS Color 4 & named colors)
 *  2) W3C <meta name="theme-color"> (respecting media queries) when top edge is a full-bleed
 *     hero media surface or lacks solid majority consensus (>= 4/7)
 *  3) document.body / document.documentElement background fallback
 *  4) Dual-channel delivery: document_start observer/scroll/transition push + O(1) runJavaScript pull
 *  5) Exact WCAG 2.1 contrast-maximizing icon inversion + Chromium-aligned force-dark mapping
 */
export class StatusBarColorEngine {
  private static readonly CORE_SAMPLER_JS: string = `function toHex2(n){var s=Math.max(0,Math.min(255,Math.round(n))).toString(16).toUpperCase();return s.length<2?'0'+s:s;}
function rgbToHex(r,g,b){return '#'+toHex2(r)+toHex2(g)+toHex2(b);}
function parseViaCanvas(str){
  try{
    var cv=window.__mollyThemeCanvas;
    if(!cv){cv=document.createElement('canvas');cv.width=1;cv.height=1;window.__mollyThemeCanvas=cv;}
    var ctx=cv.getContext('2d',{willReadFrequently:true});
    if(!ctx)return null;
    ctx.clearRect(0,0,1,1);
    ctx.fillStyle='rgba(0,0,0,0)';
    ctx.fillStyle=str;
    ctx.fillRect(0,0,1,1);
    var d=ctx.getImageData(0,0,1,1).data;
    return d&&d[3]>=10?[d[0],d[1],d[2],d[3]/255]:null;
  }catch(_){return null;}
}
function parseCssColor(str){
  if(!str||typeof str!=='string')return null;
  var s=str.trim();
  if(!s||s==='transparent'||s==='none'||s==='initial'||s==='inherit')return null;
  var hm=s.match(/^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/);
  if(hm){
    var h=hm[1];
    if(h.length===3)return [parseInt(h[0]+h[0],16),parseInt(h[1]+h[1],16),parseInt(h[2]+h[2],16),1];
    var a=h.length===8?parseInt(h.slice(6,8),16)/255:1;
    return a<0.04?null:[parseInt(h.slice(0,2),16),parseInt(h.slice(2,4),16),parseInt(h.slice(4,6),16),a];
  }
  var m=s.match(/^rgba?\\(\\s*([\\d.]+)\\s*[,\\s]\\s*([\\d.]+)\\s*[,\\s]\\s*([\\d.]+)(?:\\s*[,\\/]\\s*([\\d.]+%?))?\\s*\\)$/i);
  if(m){
    var al=m[4]!==undefined?(m[4].indexOf('%')>=0?parseFloat(m[4])/100:parseFloat(m[4])):1;
    return isNaN(al)||al<0.04?null:[parseFloat(m[1]),parseFloat(m[2]),parseFloat(m[3]),Math.min(1,al)];
  }
  return /^(color|oklch|oklab|lab|lch|hsla?|hwb|color-mix)\\(/i.test(s)?parseViaCanvas(s):null;
}
function parseGradientColor(bgImg){
  if(!bgImg||bgImg==='none'||(bgImg.indexOf('linear-gradient(')<0&&bgImg.indexOf('radial-gradient(')<0))return null;
  var isLinear=bgImg.indexOf('linear-gradient(')>=0;
  var stops=bgImg.match(/(rgba?\\([^)]+\\)|#[0-9a-fA-F]{3,8}|(?:oklch|oklab|lab|lch|hsla?|hwb|color)\\([^)]+\\))/gi);
  if(!stops||!stops.length)return null;
  var pickIdx=0;
  if(isLinear){
    var head=bgImg.slice(0,bgImg.indexOf(',')>0?bgImg.indexOf(','):48).toLowerCase();
    if(head.indexOf('to top')>=0||/\\b(?:0|360)deg\\b/.test(head))pickIdx=stops.length-1;
  }
  var c=parseCssColor(stops[pickIdx]);
  if(!c)return null;
  return isLinear?c:[c[0],c[1],c[2],Math.min(0.65,c[3]*0.65)];
}
function resolveAnyColor(raw){
  if(!raw||typeof raw!=='string')return null;
  var s=raw.trim();
  return !s||s==='transparent'||s==='none'?null:(parseCssColor(s)||parseViaCanvas(s));
}
function blend(fg,bg){
  var a=fg[3];
  return a>=0.98||!bg?[fg[0],fg[1],fg[2],1]:[fg[0]*a+bg[0]*(1-a),fg[1]*a+bg[1]*(1-a),fg[2]*a+bg[2]*(1-a),1];
}
function isDarkRgb(rgb){
  return !!(rgb&&(0.2126*rgb[0]+0.7152*rgb[1]+0.0722*rgb[2])/255<0.32);
}
function sampleRootRgb(bcs,hcs){
  try{
    if(!bcs&&document.body)bcs=window.getComputedStyle(document.body);
    if(bcs){
      var bc=parseCssColor(bcs.backgroundColor)||parseGradientColor(bcs.backgroundImage);
      if(bc&&bc[3]>=0.5)return bc;
    }
    if(!hcs&&document.documentElement)hcs=window.getComputedStyle(document.documentElement);
    if(hcs){
      var hc=parseCssColor(hcs.backgroundColor)||parseGradientColor(hcs.backgroundImage);
      if(hc&&hc[3]>=0.5)return hc;
    }
  }catch(_){}
  return null;
}
function schemeActiveDark(raw){
  if(!raw)return false;
  var low=String(raw).toLowerCase();
  if(low.indexOf('dark')<0)return false;
  if(low.indexOf('light')<0)return true;
  try{return !!(window.matchMedia&&window.matchMedia('(prefers-color-scheme: dark)').matches);}catch(_){return false;}
}
function readRootInfo(){
  var nativeDark=false,bcs=null,hcs=null,rootRgb=null;
  try{
    var mcs=document.querySelector('meta[name="color-scheme" i]');
    if(mcs&&schemeActiveDark(mcs.content))nativeDark=true;
    if(document.documentElement){
      hcs=window.getComputedStyle(document.documentElement);
      if(!nativeDark&&hcs&&schemeActiveDark(hcs.colorScheme))nativeDark=true;
    }
    if(document.body){
      bcs=window.getComputedStyle(document.body);
      if(!nativeDark&&bcs&&schemeActiveDark(bcs.colorScheme))nativeDark=true;
    }
    rootRgb=sampleRootRgb(bcs,hcs);
    if(!nativeDark&&rootRgb&&isDarkRgb(rootRgb))nativeDark=true;
  }catch(_){}
  return {nativeDark:nativeDark,rootRgb:rootRgb};
}
function readMetaThemeColor(){
  try{
    var metas=document.querySelectorAll('meta[name="theme-color" i]');
    if(!metas||!metas.length)return null;
    var fallback=null;
    for(var i=0;i<metas.length;i++){
      var content=(metas[i].getAttribute('content')||'').trim();
      if(!content)continue;
      var media=(metas[i].getAttribute('media')||'').trim();
      if(media){
        try{
          if(window.matchMedia&&window.matchMedia(media).matches){
            var c=resolveAnyColor(content);
            if(c)return {rgb:c,fromDarkMedia:media.toLowerCase().indexOf('dark')>=0};
          }
        }catch(_){}
      }else if(!fallback){
        var fc=resolveAnyColor(content);
        if(fc)fallback={rgb:fc,fromDarkMedia:false};
      }
    }
    return fallback;
  }catch(_){return null;}
}
function isHeroMediaElement(el,vw){
  if(!el||el.nodeType!==1)return false;
  var tag=el.tagName;
  if(tag==='IMG'||tag==='VIDEO'||tag==='CANVAS'||tag==='PICTURE'){
    try{var r=el.getBoundingClientRect();return !!(r&&r.width>=vw*0.55&&r.height>=36);}catch(_){return false;}
  }
  return false;
}
function effectiveOpacity(el,opCache,firstCs){
  if(opCache&&opCache.has(el))return opCache.get(el);
  var op=1,cur=el,hops=0;
  while(cur&&cur.nodeType===1&&hops<16){
    if(hops>0&&opCache&&opCache.has(cur)){op*=opCache.get(cur);break;}
    var cs=(hops===0&&firstCs)?firstCs:window.getComputedStyle(cur);
    if(cs){
      if(cs.visibility==='hidden'||cs.display==='none'){op=0;break;}
      var v=parseFloat(cs.opacity);
      if(!isNaN(v))op*=Math.max(0,Math.min(1,v));
      if(op<0.05){op=0;break;}
    }
    cur=cur.parentElement;
    hops++;
  }
  if(opCache)opCache.set(el,op);
  return op;
}
function samplePoint(x,y,vw,opCache,rootRgb,darkBackdrop){
  try{
    if(!document.elementsFromPoint)return {rgb:null,hero:false};
    var els=document.elementsFromPoint(x,y);
    if(!els||!els.length)return {rgb:null,hero:false};
    var layers=[],hero=false;
    for(var i=0;i<els.length&&i<32&&layers.length<6;i++){
      var el=els[i];
      if(!el||el.nodeType!==1)continue;
      var cs=window.getComputedStyle(el);
      if(!cs||cs.visibility==='hidden'||cs.display==='none')continue;
      var effOp=effectiveOpacity(el,opCache,cs);
      if(effOp<0.05)continue;
      if(cs.position==='fixed'&&cs.pointerEvents==='none'&&effOp<0.95){
        try{
          var fr=el.getBoundingClientRect();
          if(fr&&fr.height>=(window.innerHeight||600)*0.85&&fr.width>=vw*0.85)continue;
        }catch(_){}
      }
      if(!layers.length&&isHeroMediaElement(el,vw))hero=true;
      var tag=el.tagName;
      if(tag==='IMG'||tag==='VIDEO'||tag==='CANVAS'||tag==='SVG'||tag==='PICTURE')continue;
      if(!layers.length&&cs.backgroundImage&&cs.backgroundImage.indexOf('url(')>=0){
        try{
          var br=el.getBoundingClientRect();
          if(br&&br.width>=vw*0.55&&br.height>=48&&!parseCssColor(cs.backgroundColor))hero=true;
        }catch(_){}
      }
      var bg=parseCssColor(cs.backgroundColor)||parseGradientColor(cs.backgroundImage);
      if(!bg)continue;
      var finalAlpha=bg[3]*effOp;
      if(finalAlpha<0.04)continue;
      layers.push([bg[0],bg[1],bg[2],Math.min(1,finalAlpha)]);
      if(finalAlpha>=0.96)break;
    }
    if(!layers.length)return {rgb:null,hero:hero};
    var acc=layers[layers.length-1];
    if(acc[3]<0.96)acc=blend(acc,rootRgb||(darkBackdrop?[11,11,13,1]:[247,245,244,1]));
    for(var j=layers.length-2;j>=0;j--){acc=blend(layers[j],acc);}
    return {rgb:acc,hero:hero};
  }catch(_){return {rgb:null,hero:false};}
}
function sampleTopEdge(rootRgb,darkBackdrop){
  try{
    var w=window.innerWidth||0;
    if(w<40)return {hex:'',count:0,heroHits:0};
    var fracs=[0.08,0.22,0.36,0.50,0.64,0.78,0.92],counts={},bestHex='',bestCount=0,firstHex='',heroHits=0;
    var opCache=typeof WeakMap==='function'?new WeakMap():null;
    for(var i=0;i<fracs.length;i++){
      var pt=samplePoint(Math.max(1,Math.round(w*fracs[i])),6,w,opCache,rootRgb,darkBackdrop);
      if(pt.hero)heroHits++;
      if(!pt.rgb)continue;
      var hex=rgbToHex(pt.rgb[0],pt.rgb[1],pt.rgb[2]);
      if(!firstHex)firstHex=hex;
      counts[hex]=(counts[hex]||0)+1;
      if(counts[hex]>bestCount){bestCount=counts[hex];bestHex=hex;}
    }
    return {hex:bestCount>=2?bestHex:(firstHex||''),count:bestCount,heroHits:heroHits};
  }catch(_){return {hex:'',count:0,heroHits:0};}
}
function computePayload(){
  try{
    var root=readRootInfo(),nativeDark=root.nativeDark,hex='';
    var darkBackdrop=nativeDark;
    if(!darkBackdrop){try{darkBackdrop=!!(window.matchMedia&&window.matchMedia('(prefers-color-scheme: dark)').matches);}catch(_){}}
    var edge=sampleTopEdge(root.rootRgb,darkBackdrop);
    var meta=readMetaThemeColor();
    // Visual-Edge-First: when an explicit theme-color exists, require majority top-edge consensus (>=4/7)
    // to override it; without theme-color, accept any solid top-edge consensus (>=2/7).
    // When both top-edge and root canvas are transparent, emit empty hex so host fuses with actual <Web> pageBg.
    if(meta){
      if(edge.hex&&edge.heroHits<4&&edge.count>=4){
        hex=edge.hex;
      }else{
        hex=rgbToHex(meta.rgb[0],meta.rgb[1],meta.rgb[2]);
        if(meta.fromDarkMedia)nativeDark=true;
      }
    }else if(edge.hex&&edge.heroHits<4&&edge.count>=2){
      hex=edge.hex;
    }else if(edge.hex){
      hex=edge.hex;
    }else if(root.rootRgb){
      hex=rgbToHex(root.rootRgb[0],root.rootRgb[1],root.rootRgb[2]);
    }
    if(hex){
      var c=parseCssColor(hex);
      if(c&&isDarkRgb(c))nativeDark=true;
    }
    return (hex||'')+'|'+(nativeDark?'1':'0');
  }catch(_){return '|0';}
}`;

  public static getDocumentStartScript(): string {
    return `(function(){
if(window!==window.top||window.__mollyThemeColorInit)return;
window.__mollyThemeColorInit=1;
var lastPayload='',mutTimer=0,scrollTimer=0,lastScrollY=0;
${StatusBarColorEngine.CORE_SAMPLER_JS}
window.__mollySampleThemeColor=computePayload;
function reportNow(){
  try{
    var bridge=window.${MOLLY_THEME_COLOR_BRIDGE};
    if(!bridge||typeof bridge.report!=='function')return;
    var payload=computePayload();
    if(payload&&payload!==lastPayload){lastPayload=payload;bridge.report(payload);}
  }catch(_){}
}
function scheduleMut(){if(!mutTimer)mutTimer=setTimeout(function(){mutTimer=0;reportNow();},150);}
function reportScrollNow(){try{var b=window.${MOLLY_THEME_COLOR_BRIDGE};if(b&&typeof b.report==='function')b.report('S|'+Math.round(lastScrollY||0));}catch(_){}}
function scheduleScroll(){if(!scrollTimer)scrollTimer=setTimeout(function(){scrollTimer=0;reportNow();reportScrollNow();},240);}
function startObservers(){
  reportNow();
  setTimeout(reportNow,350);
  setTimeout(reportNow,1400);
  try{
    var observed=typeof WeakSet==='function'?new WeakSet():null;
    var observeNode=function(mo,node){
      if(!node||node.nodeType!==1)return;
      if(observed){if(observed.has(node))return;observed.add(node);}
      mo.observe(node,{childList:true,attributes:true,attributeFilter:['class','style','data-theme','hidden']});
    };
    var mo=new MutationObserver(function(muts){
      if(muts){
        for(var m=0;m<muts.length;m++){
          var rec=muts[m];
          if(rec.type==='childList'&&rec.target===document.body&&rec.addedNodes){
            for(var a=0;a<rec.addedNodes.length&&a<4;a++)observeNode(mo,rec.addedNodes[a]);
          }
        }
      }
      scheduleMut();
    });
    if(document.head)mo.observe(document.head,{childList:true,subtree:true,attributes:true,attributeFilter:['content','media']});
    if(document.documentElement)mo.observe(document.documentElement,{attributes:true,attributeFilter:['class','style','data-theme','data-color-mode']});
    if(document.body){
      mo.observe(document.body,{childList:true,attributes:true,attributeFilter:['class','style','data-theme']});
      var kids=document.body.children;
      for(var k=0;k<kids.length&&k<4;k++)observeNode(mo,kids[k]);
    }
  }catch(_){}
  window.addEventListener('scroll',function(e){try{var t=e&&e.target;if(t&&t.nodeType===1&&t!==document.documentElement&&t!==document.body){lastScrollY=t.scrollTop||0;}else{lastScrollY=window.scrollY||document.documentElement.scrollTop||0;}}catch(_){}scheduleScroll();},{capture:true,passive:true});
  window.addEventListener('resize',scheduleMut,{passive:true});
  document.addEventListener('transitionend',scheduleMut,{capture:true,passive:true});
  if(window.matchMedia){
    try{window.matchMedia('(prefers-color-scheme: dark)').addEventListener('change',scheduleMut);}catch(_){}
  }
}
if(document.readyState==='loading'){
  document.addEventListener('DOMContentLoaded',startObservers,{once:true});
  window.addEventListener('load',reportNow,{once:true});
}else{startObservers();}
})();`;
  }

  public static getSampleOnceExpression(): string {
    return `(function(){if(typeof window.__mollySampleThemeColor==='function'){try{return window.__mollySampleThemeColor();}catch(_){}}function computePayload(){try{var ms=document.querySelectorAll('meta[name="theme-color" i]'),hex='',fb='',dark=false;for(var i=0;i<ms.length;i++){var c=(ms[i].getAttribute('content')||'').trim(),md=(ms[i].getAttribute('media')||'').trim();if(!/^#[0-9a-fA-F]{3,6}$/.test(c))continue;if(md){try{if(window.matchMedia&&window.matchMedia(md).matches){hex=c;if(md.toLowerCase().indexOf('dark')>=0)dark=true;break;}}catch(_){}}else if(!fb){fb=c;}}hex=hex||fb;var d=document.documentElement,cs=d?window.getComputedStyle(d):null;if(cs&&cs.colorScheme&&/dark/i.test(cs.colorScheme)&&!/light/i.test(cs.colorScheme))dark=true;if(!hex&&document.body){var bc=window.getComputedStyle(document.body).backgroundColor,rm=bc?bc.match(/^rgba?\\(\\s*([\\d.]+)[,\\s]+([\\d.]+)[,\\s]+([\\d.]+)(?:[,\\s\\/]+([\\d.]+%?))?\\s*\\)$/i):null;if(rm){var al=rm[4]!==undefined?(rm[4].indexOf('%')>=0?parseFloat(rm[4])/100:parseFloat(rm[4])):1;if(al>=0.5){var h2=function(n){var s=Math.max(0,Math.min(255,Math.round(parseFloat(n)))).toString(16).toUpperCase();return s.length<2?'0'+s:s;};hex='#'+h2(rm[1])+h2(rm[2])+h2(rm[3]);if((0.2126*parseFloat(rm[1])+0.7152*parseFloat(rm[2])+0.0722*parseFloat(rm[3]))/255<0.32)dark=true;}}}return hex+'|'+(dark?'1':'0');}catch(_){return '';}}return computePayload();})()`;
  }

  public static parseHexColor(raw: string): string {
    if (!raw || typeof raw !== 'string') { return ''; }
    const s = raw.trim().toUpperCase();
    if (/^#[0-9A-F]{6}$/.test(s)) { return s; }
    return /^#[0-9A-F]{3}$/.test(s) ? `#${s[1]}${s[1]}${s[2]}${s[2]}${s[3]}${s[3]}` : '';
  }

  public static parseBridgePayload(payload: string): SampledThemeColor {
    if (!payload || typeof payload !== 'string') { return { hex: '', pageNativeDark: false, valid: false }; }
    let clean = payload.trim();
    if (clean.length >= 2 && clean.startsWith('"') && clean.endsWith('"')) {
      clean = clean.slice(1, -1).trim();
    }
    const idx = clean.indexOf('|');
    if (idx < 0) {
      const onlyHex = StatusBarColorEngine.parseHexColor(clean);
      return { hex: onlyHex, pageNativeDark: false, valid: onlyHex.length > 0 };
    }
    const rawHex = clean.slice(0, idx);
    const flagStr = clean.slice(idx + 1).trim();
    const parsedHex = StatusBarColorEngine.parseHexColor(rawHex);
    return {
      hex: parsedHex,
      pageNativeDark: flagStr === '1',
      valid: parsedHex.length > 0 || (rawHex.trim().length === 0 && (flagStr === '0' || flagStr === '1'))
    };
  }

  private static srgbToLinear(c255: number): number {
    const c = c255 / 255.0;
    return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
  }

  public static relativeLuminance(hex: string): number {
    const clean = StatusBarColorEngine.parseHexColor(hex);
    if (clean.length !== 7) { return 0.5; }
    return 0.2126 * StatusBarColorEngine.srgbToLinear(parseInt(clean.slice(1, 3), 16))
      + 0.7152 * StatusBarColorEngine.srgbToLinear(parseInt(clean.slice(3, 5), 16))
      + 0.0722 * StatusBarColorEngine.srgbToLinear(parseInt(clean.slice(5, 7), 16));
  }

  /**
   * Exact WCAG 2.1 dual-endpoint contrast comparison between #1F1F1F (L=0.0137) and #FFFFFF (L=1.0).
   */
  public static isLightColor(hex: string): boolean {
    const l = StatusBarColorEngine.relativeLuminance(hex);
    return ((l + 0.05) / (0.0137 + 0.05)) > (1.05 / (l + 0.05));
  }

  private static toHex2(n: number): string {
    const s = Math.max(0, Math.min(255, Math.round(n))).toString(16).toUpperCase();
    return s.length < 2 ? `0${s}` : s;
  }

  /**
   * Mirrors Chromium/ArkWeb's Lab force-dark lightness inversion for light-only webpages.
   */
  public static invertLightColorForForceDark(hex: string): string {
    const clean = StatusBarColorEngine.parseHexColor(hex);
    if (clean.length !== 7) { return '#121212'; }
    const r = parseInt(clean.slice(1, 3), 16);
    const g = parseInt(clean.slice(3, 5), 16);
    const b = parseInt(clean.slice(5, 7), 16);
    const y = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0;
    const targetY = 18.0 + Math.max(0, 1.0 - y) * 52.0;
    const origY255 = y * 255.0;
    const chromaScale = 0.22;
    return `#${StatusBarColorEngine.toHex2(targetY + (r - origY255) * chromaScale)}`
      + `${StatusBarColorEngine.toHex2(targetY + (g - origY255) * chromaScale)}`
      + `${StatusBarColorEngine.toHex2(targetY + (b - origY255) * chromaScale)}`;
  }

  public static resolveEffectiveStatusBarColor(
    sampledHex: string,
    pageNativeDark: boolean,
    palette: BrowserPalette,
    forceWebDark: boolean
  ): string {
    const clean = StatusBarColorEngine.parseHexColor(sampledHex);
    if (clean.length === 0) {
      return pageNativeDark ? '#121212' : palette.pageBg;
    }
    if (palette.isDark && forceWebDark && !pageNativeDark && StatusBarColorEngine.relativeLuminance(clean) > 0.24) {
      return StatusBarColorEngine.invertLightColorForForceDark(clean);
    }
    return clean;
  }
}
