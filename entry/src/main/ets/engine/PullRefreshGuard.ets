/**
 * Universal W3C-standard Pull-to-Refresh scroll-chaining guard.
 * Zero domain / selector / site hardcoding: strictly follows W3C CSS Overflow,
 * overscroll-behavior, touch-action, VisualViewport, and DOM touch event semantics.
 */
export const MOLLY_PTR_BRIDGE_NAME = '__mollyPtrBridge';

export class PullRefreshGuard {
  /**
   * Main-frame-only passive touchstart/touchmove scroll-chain evaluator.
   * Reports '1' when the touch is genuinely eligible to overscroll the root viewport,
   * or '0' when any W3C scroll-chaining boundary blocks browser pull-to-refresh:
   *  - Multi-touch (pinch-to-zoom)
   *  - Zoomed-in VisualViewport (offsetTop > 1)
   *  - Root scrollingElement already scrolled (scrollTop > 1)
   *  - Viewport-locked App-Shell or active scroll-locked modal (body/html overflow-y: hidden|clip & root non-scrollable)
   *  - Any ancestor (piercing open ShadowDOM) with overscroll-behavior-y: contain|none
   *  - Any scrollable ancestor with scrollTop > 1 (scrolling back up inside an inner container)
   *  - Any ancestor with touch-action disallowing vertical pan, or interactive drag/canvas/range controls
   *  - Any touchmove consumed via preventDefault() or that starts scrolling an inner container
   */
  public static getDocumentStartScript(): string {
    return `(function(){
if(window!==window.top)return;
if(window.__mollyPtrInit)return;
window.__mollyPtrInit=1;
var activeChain=[];
var allowed=false;
var sent=-1;
function send(v){
  window.__mollyPtrLast=v?'1':'0';
  if(sent===v)return;
  sent=v;
  try{
    var b=window.${MOLLY_PTR_BRIDGE_NAME};
    if(b&&typeof b.report==='function')b.report(v?'1':'0');
  }catch(_){}
}
function isScrollableOverflow(ov){
  return ov==='auto'||ov==='scroll'||ov==='overlay';
}
function isLockedOverflow(ov){
  return ov==='hidden'||ov==='clip';
}
function disallowsVerticalPan(ta){
  if(!ta||ta==='auto'||ta==='manipulation')return false;
  if(ta==='none')return true;
  return ta.indexOf('pan-y')<0&&ta.indexOf('pan-down')<0;
}
function evaluateTouch(e){
  activeChain=[];
  allowed=false;
  sent=-1;
  try{
    if(!e||!e.touches||e.touches.length!==1){send(0);return;}
    var vv=window.visualViewport;
    if(vv&&(vv.offsetTop>1||vv.scale>1.05)){send(0);return;}
    var docEl=document.documentElement;
    var body=document.body;
    var root=document.scrollingElement||docEl||body;
    if(!root){send(0);return;}
    if((root.scrollTop||0)>1||(window.scrollY||window.pageYOffset||0)>1){send(0);return;}
    var htmlCs=docEl?getComputedStyle(docEl):null;
    var bodyCs=body?getComputedStyle(body):null;
    if(htmlCs&&(htmlCs.overscrollBehaviorY==='contain'||htmlCs.overscrollBehaviorY==='none')){send(0);return;}
    if(bodyCs&&(bodyCs.overscrollBehaviorY==='contain'||bodyCs.overscrollBehaviorY==='none')){send(0);return;}
    var rootNotScrollable=(root.scrollHeight||0)<=(root.clientHeight||window.innerHeight||0)+1;
    var bodyLocked=bodyCs&&isLockedOverflow(bodyCs.overflowY);
    var htmlLocked=htmlCs&&isLockedOverflow(htmlCs.overflowY)&&!(bodyCs&&isScrollableOverflow(bodyCs.overflowY));
    if(rootNotScrollable&&(bodyLocked||htmlLocked)){send(0);return;}
    var cur=e.target;
    var depth=0;
    while(cur&&depth<256){
      depth++;
      if(cur.nodeType===1){
        var tag=cur.tagName;
        if(tag==='CANVAS'||tag==='IFRAME'){send(0);return;}
        if(tag==='INPUT'&&cur.type==='range'){send(0);return;}
        if(cur.getAttribute&&cur.getAttribute('draggable')==='true'&&cur!==body&&cur!==docEl){send(0);return;}
        var cs=getComputedStyle(cur);
        if(cs){
          if(disallowsVerticalPan(cs.touchAction)){send(0);return;}
          var isScrollBox=isScrollableOverflow(cs.overflowY);
          if(isScrollBox&&(cs.overscrollBehaviorY==='contain'||cs.overscrollBehaviorY==='none')){send(0);return;}
          var canScrollY=isScrollBox&&(cur.scrollHeight-cur.clientHeight>1);
          if(cur!==root&&canScrollY){
            if((cur.scrollTop||0)>1){send(0);return;}
            activeChain.push(cur);
          }
        }
      }
      var next=cur.parentNode;
      if(!next&&cur.host)next=cur.host;
      cur=next;
    }
    allowed=true;
    send(1);
  }catch(_){
    allowed=true;
    send(1);
  }
}
function onMove(e){
  if(!allowed)return;
  try{
    if(!e||e.defaultPrevented||(e.touches&&e.touches.length!==1)){allowed=false;send(0);return;}
    var root=document.scrollingElement||document.documentElement;
    if(root&&(root.scrollTop||0)>1){allowed=false;send(0);return;}
    for(var i=0;i<activeChain.length;i++){
      if((activeChain[i].scrollTop||0)>1){allowed=false;send(0);return;}
    }
  }catch(_){}
}
function onEnd(){activeChain=[];allowed=false;}
function onBlur(){activeChain=[];allowed=false;window.__mollyPtrLast='0';}
window.__mollyPtrLast='0';
window.__mollyPtrHandlers={s:evaluateTouch,m:onMove,e:onEnd,b:onBlur};
window.addEventListener('touchstart',evaluateTouch,{capture:true,passive:true});
window.addEventListener('touchmove',onMove,{capture:false,passive:true});
window.addEventListener('touchend',onEnd,{capture:true,passive:true});
window.addEventListener('touchcancel',onEnd,{capture:true,passive:true});
window.addEventListener('blur',onBlur,{capture:false,passive:true});
try{
  var rb=window.${MOLLY_PTR_BRIDGE_NAME};
  if(rb&&typeof rb.report==='function')rb.report('ready');
}catch(_){}
})();`;
  }

  public static getStopScript(): string {
    return `(function(){
if(!window.__mollyPtrInit)return;
window.__mollyPtrInit=0;
var h=window.__mollyPtrHandlers;
if(h){
  try{
    window.removeEventListener('touchstart',h.s,{capture:true});
    window.removeEventListener('touchmove',h.m,{capture:false});
    window.removeEventListener('touchend',h.e,{capture:true});
    window.removeEventListener('touchcancel',h.e,{capture:true});
    if(h.b)window.removeEventListener('blur',h.b,{capture:false});
  }catch(_){}
  window.__mollyPtrHandlers=null;
}
window.__mollyPtrLast='0';
})();`;
  }

  /**
   * Direct active-pull fallback when registerJavaScriptProxy has not yet activated on a newly
   * created tab's initial document load.
   */
  public static getLastDecisionExpression(): string {
    return `(function(){return window.__mollyPtrInit?(window.__mollyPtrLast||'0'):'1';})()`;
  }

  public static parseBridgeDecision(payload: string): boolean {
    if (!payload) { return false; }
    let clean = payload.trim();
    if (clean.length >= 2 && clean.startsWith('"') && clean.endsWith('"')) {
      clean = clean.slice(1, -1).trim();
    }
    return clean === '1';
  }
}
