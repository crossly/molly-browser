import { webview } from '@kit.ArkWeb';

export const READER_ROOT_ID: string = 'molly-reader-root';
export const READER_STYLE_ID: string = 'molly-reader-style';
export const MIN_READER_FONT_PX: number = 14;
export const MAX_READER_FONT_PX: number = 28;
export const DEFAULT_READER_FONT_PX: number = 18;
export const MIN_ZOOM_PERCENT: number = 75;
export const MAX_ZOOM_PERCENT: number = 175;
export const DEFAULT_ZOOM_PERCENT: number = 100;

type ReaderScriptMode = 'toggle' | 'enable' | 'disable';

function clampInt(value: number, min: number, max: number, fallback: number): number {
  return Number.isFinite(value) ? Math.max(min, Math.min(max, Math.round(value))) : fallback;
}
export function clampReaderFontSize(fontSizePx: number): number {
  return clampInt(fontSizePx, MIN_READER_FONT_PX, MAX_READER_FONT_PX, DEFAULT_READER_FONT_PX);
}
export function clampZoomPercent(zoomPercent: number): number {
  return clampInt(zoomPercent, MIN_ZOOM_PERCENT, MAX_ZOOM_PERCENT, DEFAULT_ZOOM_PERCENT);
}

function buildReaderScriptInternal(mode: ReaderScriptMode, isDark: boolean, fontSizePx: number): string {
  const safeFont = clampReaderFontSize(fontSizePx);
  const darkFlag = isDark ? 'true' : 'false';
  const lines: string[] = [
    `(function(){var R='${READER_ROOT_ID}',S='${READER_STYLE_ID}',M='${mode}',D=${darkFlag},F=${safeFont},MIN=14,MAX=28,doc=document;`,
    'function clean(){var e=doc.getElementById(R);if(e){var ph=e.getAttribute("data-prev-html-overflow"),pb=e.getAttribute("data-prev-body-overflow");if(doc.documentElement)doc.documentElement.style.overflow=ph!==null?ph:"";if(doc.body)doc.body.style.overflow=pb!==null?pb:"";e.remove();}var s=doc.getElementById(S);if(s)s.remove();if(typeof window.__mollyReaderKeyHandler==="function"){window.removeEventListener("keydown",window.__mollyReaderKeyHandler);window.__mollyReaderKeyHandler=null;}}',
    'var cur=doc.getElementById(R);if(M==="disable"||(M==="toggle"&&cur)){clean();return "disabled";}',
    'if(M==="enable"&&cur){cur.setAttribute("data-theme",D?"dark":"light");cur.style.setProperty("--mr-font-size",F+"px");cur.setAttribute("data-font-px",String(F));return "enabled";}',
    'var NEG=/comment|disqus|sidebar|widget|nav|menu|footer|header|breadcrumb|banner|advert|ad-|ads|promo|sponsor|related|recommend|share|social|popup|modal|cookie|newsletter|subscribe|toolbar|login|signup|pager|pagination/i,POS=/article|content|entry|post|story|main|body|text|detail|markdown|prose|rich_media|blog/i;',
    'var STRIP="script,style,noscript,iframe,object,embed,svg,canvas,form,input,button,select,textarea,nav,aside,footer,header,[role=\\"navigation\\"],[role=\\"banner\\"],[role=\\"complementary\\"],[role=\\"contentinfo\\"],[aria-hidden=\\"true\\"]";',
    'function tlen(el){return el&&el.textContent?el.textContent.replace(/\\s+/g," ").trim().length:0;}',
    'function hintOf(el){return (typeof el.className==="string"?el.className:"")+" "+(el.id||"");}',
    'function linkDensity(el){var l=tlen(el);if(!l)return 1;var a=el.querySelectorAll("a"),n=0;for(var i=0;i<a.length;i++)n+=tlen(a[i]);return n/l;}',
    'function score(el){if(!el||el===doc.body||el===doc.documentElement)return 0;var l=tlen(el);if(l<120)return 0;var sc=Math.min(l,12000)*0.25,ps=el.querySelectorAll("p"),dp=0;for(var i=0;i<ps.length;i++){var pl=tlen(ps[i]);if(pl>=25){dp++;sc+=Math.min(pl,400)*0.6;}}sc+=dp*28;var tag=el.tagName?el.tagName.toLowerCase():"";if(tag==="article")sc+=260;else if(tag==="main")sc+=160;var h=hintOf(el);if(POS.test(h))sc+=140;if(NEG.test(h))sc-=320;return sc*(1-Math.min(0.85,linkDensity(el)));}',
    'function findBest(){var list=[],seen=new Set();function add(n){if(n&&n!==doc.body&&n!==doc.documentElement&&!seen.has(n)){seen.add(n);list.push(n);}}var sem=doc.querySelectorAll("article,main,[role=\\"main\\"]");for(var i=0;i<sem.length;i++)add(sem[i]);var ps=doc.querySelectorAll("p");for(var j=0;j<ps.length;j++){if(tlen(ps[j])<25)continue;var p=ps[j].parentElement;if(p){add(p);if(p.parentElement)add(p.parentElement);}}var best=null,bs=0;for(var k=0;k<list.length;k++){var s=score(list[k]);if(s>bs){bs=s;best=list[k];}}return best||doc.body;}',
    'function getTitle(n){var h1=(n&&n.querySelector("h1"))||doc.querySelector("article h1,main h1,h1");if(h1){var t=h1.textContent?h1.textContent.replace(/\\s+/g," ").trim():"";if(t.length>=2&&t.length<=200)return t;}var og=doc.querySelector("meta[property=\\"og:title\\"]"),oc=og?og.getAttribute("content"):"";return (oc&&oc.trim())||(doc.title||"阅读模式").trim();}',
    'function sanitize(src,title){var c=src.cloneNode(true),rm=c.querySelectorAll(STRIP);for(var i=0;i<rm.length;i++)if(rm[i].parentNode)rm[i].parentNode.removeChild(rm[i]);var all=c.querySelectorAll("*"),drop=[];for(var j=0;j<all.length;j++){var n=all[j],h=hintOf(n);if(h.trim()&&NEG.test(h)&&!POS.test(h)&&tlen(n)<600){drop.push(n);continue;}if(n.tagName==="IMG"){var ls=n.getAttribute("data-src")||n.getAttribute("data-original")||n.getAttribute("data-actualsrc")||"",cs=n.getAttribute("src")||"";if(ls&&(!cs||cs.indexOf("data:image")===0))n.setAttribute("src",ls);var wa=parseInt(n.getAttribute("width")||"0",10),ha=parseInt(n.getAttribute("height")||"0",10);if((wa>0&&wa<=2)||(ha>0&&ha<=2)){drop.push(n);continue;}}var at=n.attributes;for(var a=at.length-1;a>=0;a--){var an=at[a].name.toLowerCase();if(an.indexOf("on")===0||an==="style"||an==="class"||an==="id"||an==="width"||an==="height")n.removeAttribute(at[a].name);else if(an==="href"&&(n.getAttribute("href")||"").trim().toLowerCase().indexOf("javascript:")===0)n.removeAttribute("href");}}for(var d=0;d<drop.length;d++)if(drop[d].parentNode)drop[d].parentNode.removeChild(drop[d]);var fh=c.querySelector("h1");if(fh&&fh.parentNode&&(fh.textContent||"").replace(/\\s+/g," ").trim()===title)fh.parentNode.removeChild(fh);return c;}',
    'var best=findBest(),title=getTitle(best),frag=sanitize(best,title);',
    'if(tlen(frag)<80&&doc.body){var fb=doc.createElement("div"),bl=doc.body.querySelectorAll("p,h2,h3,blockquote,pre");for(var i=0;i<bl.length;i++){var tx=(bl[i].textContent||"").trim();if(tx.length>=20){var pe=doc.createElement(bl[i].tagName.toLowerCase());pe.textContent=tx;fb.appendChild(pe);}}if(tlen(fb)>=40)frag=fb;}',
    'var txt=frag.textContent||"",cjk=(txt.match(/[\\u4e00-\\u9fff\\u3400-\\u4dbf]/g)||[]).length,lat=txt.replace(/[\\u4e00-\\u9fff\\u3400-\\u4dbf]/g," ").trim(),mins=Math.max(1,Math.ceil(cjk/360+(lat?lat.split(/\\s+/).length:0)/220)),host=(window.location&&window.location.hostname)?window.location.hostname.replace(/^www\\./,""):"";',
    'var css=["#"+R+"{position:fixed;inset:0;z-index:2147483647;overflow-y:auto;-webkit-overflow-scrolling:touch;background:var(--mr-bg);color:var(--mr-fg);font-family:var(--mr-font-sans);transition:background-color 180ms ease,color 180ms ease;animation:mollyReaderFadeIn 180ms cubic-bezier(0.2,0,0,1);--mr-font-sans:-apple-system,BlinkMacSystemFont,\\"HarmonyOS Sans\\",\\"PingFang SC\\",\\"Segoe UI\\",Roboto,system-ui,sans-serif;--mr-font-serif:Georgia,\\"Songti SC\\",\\"Noto Serif CJK SC\\",\\"Times New Roman\\",serif;}",',
    '"#"+R+"[data-theme=\\"light\\"]{--mr-bg:#FAF9F6;--mr-fg:#1F1F1F;--mr-muted:#6E6E73;--mr-surface:#EFECE6;--mr-border:rgba(31,31,31,0.10);--mr-accent:#1A73E8;--mr-code-bg:#F1EFE9;}#"+R+"[data-theme=\\"dark\\"]{--mr-bg:#1B1C1F;--mr-fg:#E6E8EB;--mr-muted:#9AA0A6;--mr-surface:#25272C;--mr-border:rgba(230,232,235,0.12);--mr-accent:#8AB4F8;--mr-code-bg:#26282E;}",',
    '"#"+R+"[data-font=\\"serif\\"] .mr-article{font-family:var(--mr-font-serif);}#"+R+"[data-font=\\"sans\\"] .mr-article{font-family:var(--mr-font-sans);}@keyframes mollyReaderFadeIn{from{opacity:0;transform:translateY(6px)}to{opacity:1;transform:translateY(0)}}@media(prefers-reduced-motion:reduce){#"+R+",#"+R+" *{animation:none!important;transition:none!important;}}",',
    '"#"+R+" .mr-progress-track{position:fixed;top:0;left:0;right:0;height:2.5px;z-index:2147483647;pointer-events:none;}#"+R+" .mr-progress-bar{height:100%;width:0%;background:var(--mr-accent);border-radius:0 2px 2px 0;transition:width 80ms linear;}#"+R+" .mr-shell{max-width:680px;margin:0 auto;padding:18px 22px 96px;box-sizing:border-box;}",',
    '"#"+R+" .mr-topbar{display:flex;align-items:center;justify-content:space-between;gap:12px;padding-bottom:14px;margin-bottom:22px;border-bottom:1px solid var(--mr-border);}#"+R+" .mr-meta{font-size:12.5px;color:var(--mr-muted);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;}#"+R+" .mr-controls{display:flex;align-items:center;gap:6px;flex-shrink:0;}",',
    '"#"+R+" .mr-btn{appearance:none;border:1px solid var(--mr-border);background:var(--mr-surface);color:var(--mr-fg);font-size:12.5px;font-weight:500;line-height:1;padding:7px 10px;border-radius:999px;cursor:pointer;}#"+R+" .mr-btn:active{opacity:0.72;}#"+R+" .mr-title{font-size:clamp(24px,4.8vw,32px);font-weight:700;line-height:1.3;letter-spacing:-0.015em;margin:0 0 22px;color:var(--mr-fg);}",',
    '"#"+R+" .mr-article{font-size:var(--mr-font-size,18px);line-height:1.85;letter-spacing:0.01em;color:var(--mr-fg);word-break:break-word;overflow-wrap:anywhere;}#"+R+" .mr-article p{margin:0 0 1.25em;}#"+R+" .mr-article h2{font-size:1.32em;line-height:1.4;margin:1.7em 0 0.7em;font-weight:650;}#"+R+" .mr-article h3,#"+R+" .mr-article h4{font-size:1.12em;line-height:1.45;margin:1.4em 0 0.55em;font-weight:600;}",',
    '"#"+R+" .mr-article a{color:var(--mr-accent);text-decoration:underline;text-underline-offset:3px;}#"+R+" .mr-article img{max-width:100%;height:auto;display:block;margin:1.3em auto;border-radius:10px;}#"+R+" .mr-article blockquote{margin:1.2em 0;padding:10px 16px;border-left:3px solid var(--mr-accent);background:var(--mr-surface);border-radius:0 8px 8px 0;color:var(--mr-muted);}",',
    '"#"+R+" .mr-article pre{overflow-x:auto;padding:14px 16px;border-radius:10px;background:var(--mr-code-bg);font-size:0.86em;line-height:1.6;margin:1.2em 0;}#"+R+" .mr-article code{font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;font-size:0.88em;background:var(--mr-code-bg);padding:2px 5px;border-radius:4px;}#"+R+" .mr-article pre code{background:transparent;padding:0;}",',
    '"#"+R+" .mr-article ul,#"+R+" .mr-article ol{padding-left:1.4em;margin:0 0 1.2em;}#"+R+" .mr-article li{margin:0.35em 0;}#"+R+" .mr-article hr{border:none;border-top:1px solid var(--mr-border);margin:1.8em 0;}#"+R+" .mr-article table{width:100%;border-collapse:collapse;margin:1.2em 0;font-size:0.9em;display:block;overflow-x:auto;}#"+R+" .mr-article th,#"+R+" .mr-article td{border:1px solid var(--mr-border);padding:8px 10px;text-align:left;}"].join("\\n");',
    'var os=doc.getElementById(S);if(os)os.remove();var sn=doc.createElement("style");sn.id=S;sn.textContent=css;(doc.head||doc.documentElement).appendChild(sn);',
    'function mk(tag,cls,txt){var el=doc.createElement(tag);if(cls)el.className=cls;if(txt)el.textContent=txt;return el;}',
    'var root=mk("div");root.id=R;root.setAttribute("role","dialog");root.setAttribute("aria-label","阅读模式");root.setAttribute("data-theme",D?"dark":"light");root.setAttribute("data-font","sans");root.setAttribute("data-font-px",String(F));root.style.setProperty("--mr-font-size",F+"px");root.setAttribute("data-prev-html-overflow",doc.documentElement?(doc.documentElement.style.overflow||""):"");root.setAttribute("data-prev-body-overflow",doc.body?(doc.body.style.overflow||""):"");',
    'var track=mk("div","mr-progress-track"),bar=mk("div","mr-progress-bar");track.appendChild(bar);root.appendChild(track);',
    'var shell=mk("div","mr-shell"),top=mk("div","mr-topbar"),meta=mk("div","mr-meta",(host?host+" · ":"")+"约 "+mins+" 分钟阅读"),ctrls=mk("div","mr-controls");',
    'function mkBtn(label,fn){var b=mk("button","mr-btn",label);b.type="button";b.addEventListener("click",fn);return b;}',
    'function stepFont(delta){var next=Math.max(MIN,Math.min(MAX,parseInt(root.getAttribute("data-font-px")||String(F),10)+delta));root.setAttribute("data-font-px",String(next));root.style.setProperty("--mr-font-size",next+"px");}',
    'var bFont=mkBtn("衬线",function(){var nf=root.getAttribute("data-font")==="serif"?"sans":"serif";root.setAttribute("data-font",nf);bFont.textContent=nf==="serif"?"无衬线":"衬线";});',
    'ctrls.appendChild(bFont);ctrls.appendChild(mkBtn("A-",function(){stepFont(-2);}));ctrls.appendChild(mkBtn("A+",function(){stepFont(2);}));ctrls.appendChild(mkBtn("退出",clean));',
    'top.appendChild(meta);top.appendChild(ctrls);shell.appendChild(top);shell.appendChild(mk("h1","mr-title",title));',
    'var art=mk("article","mr-article");while(frag.firstChild)art.appendChild(frag.firstChild);shell.appendChild(art);root.appendChild(shell);',
    'var raf=false;root.addEventListener("scroll",function(){if(raf)return;raf=true;window.requestAnimationFrame(function(){raf=false;var mx=root.scrollHeight-root.clientHeight;bar.style.width=((mx>0?Math.min(1,Math.max(0,root.scrollTop/mx)):0)*100).toFixed(2)+"%";});},{passive:true});',
    'window.__mollyReaderKeyHandler=function(ev){if(ev&&ev.key==="Escape")clean();};window.addEventListener("keydown",window.__mollyReaderKeyHandler);',
    'if(doc.documentElement)doc.documentElement.style.overflow="hidden";if(doc.body){doc.body.style.overflow="hidden";doc.body.appendChild(root);}else if(doc.documentElement){doc.documentElement.appendChild(root);}return "enabled";})();'
  ];
  return lines.join('\n');
}

function parseReaderScriptResult(rawResult: string): boolean {
  let s = rawResult.trim();
  if (s.length >= 2 && s.startsWith('"') && s.endsWith('"')) { s = s.substring(1, s.length - 1); }
  return s === 'enabled' || s === 'true';
}

async function execReaderScript(controller: webview.WebviewController, script: string): Promise<boolean> {
  try { return parseReaderScriptResult(await controller.runJavaScript(script)); } catch (_err) { return false; }
}

export function buildToggleReaderScript(isDark: boolean, fontSizePx: number): string {
  return buildReaderScriptInternal('toggle', isDark, fontSizePx);
}
export function buildSetReaderScript(enable: boolean, isDark: boolean, fontSizePx: number): string {
  return buildReaderScriptInternal(enable ? 'enable' : 'disable', isDark, fontSizePx);
}
export async function applyReaderMode(
  controller: webview.WebviewController, enable: boolean, isDark: boolean, fontSizePx: number
): Promise<boolean> {
  return execReaderScript(controller, buildSetReaderScript(enable, isDark, fontSizePx));
}
export async function toggleReaderMode(
  controller: webview.WebviewController, isDark: boolean, fontSizePx: number
): Promise<boolean> {
  return execReaderScript(controller, buildToggleReaderScript(isDark, fontSizePx));
}

export function scrollToTop(controller: webview.WebviewController): void {
  const script = `(function(){var r=document.getElementById('${READER_ROOT_ID}');if(r)r.scrollTo({top:0,behavior:'smooth'});window.scrollTo({top:0,behavior:'smooth'});})();`;
  try { controller.runJavaScript(script).catch(() => {}); } catch (_err) {}
}

export function applyPageZoom(controller: webview.WebviewController, zoomPercent: number): void {
  const clamped = clampZoomPercent(zoomPercent);
  const ratio = clamped / 100;
  const cssZoom = clamped === DEFAULT_ZOOM_PERCENT ? '' : `${clamped}%`;
  const readerPx = clampReaderFontSize(DEFAULT_READER_FONT_PX * ratio);
  const script = `(function(){if(document.documentElement){document.documentElement.style.zoom='${cssZoom}';document.documentElement.style.webkitTextSizeAdjust='${clamped}%';}var r=document.getElementById('${READER_ROOT_ID}');if(r){r.style.setProperty('--mr-font-size','${readerPx}px');r.setAttribute('data-font-px','${readerPx}');}})();`;
  const fallbackZoom = (): void => { try { controller.zoom(ratio); } catch (_err) {} };
  try { controller.runJavaScript(script).catch(fallbackZoom); } catch (_err) { fallbackZoom(); }
}

export class ReaderModeEngine {
  public static readonly ROOT_ID: string = READER_ROOT_ID;
  public static readonly MIN_FONT_PX: number = MIN_READER_FONT_PX;
  public static readonly MAX_FONT_PX: number = MAX_READER_FONT_PX;
  public static readonly DEFAULT_FONT_PX: number = DEFAULT_READER_FONT_PX;
  public static readonly MIN_ZOOM: number = MIN_ZOOM_PERCENT;
  public static readonly MAX_ZOOM: number = MAX_ZOOM_PERCENT;
  public static readonly DEFAULT_ZOOM: number = DEFAULT_ZOOM_PERCENT;

  public static clampFontSize(fontSizePx: number): number { return clampReaderFontSize(fontSizePx); }
  public static clampZoom(zoomPercent: number): number { return clampZoomPercent(zoomPercent); }
  public static buildToggleReaderScript(isDark: boolean, fontSizePx: number): string { return buildToggleReaderScript(isDark, fontSizePx); }
  public static buildSetReaderScript(enable: boolean, isDark: boolean, fontSizePx: number): string { return buildSetReaderScript(enable, isDark, fontSizePx); }
  public static applyReaderMode(c: webview.WebviewController, enable: boolean, isDark: boolean, fontSizePx: number): Promise<boolean> {
    return applyReaderMode(c, enable, isDark, fontSizePx);
  }
  public static toggleReaderMode(c: webview.WebviewController, isDark: boolean, fontSizePx: number): Promise<boolean> {
    return toggleReaderMode(c, isDark, fontSizePx);
  }
  public static scrollToTop(c: webview.WebviewController): void { scrollToTop(c); }
  public static applyPageZoom(c: webview.WebviewController, zoomPercent: number): void { applyPageZoom(c, zoomPercent); }
}
