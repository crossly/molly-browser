import { webview } from '@kit.ArkWeb';
import { http } from '@kit.NetworkKit';
import { formatBytes } from '../services/DownloadManager';
import { AdBlockRuleEngine } from './AdBlockRuleEngine';
import { UrlHelper } from './UrlHelper';
import { tr } from '../theme/I18n';

export type MediaKind = 'hls' | 'dash' | 'video' | 'audio' | 'probe';

export interface SniffedMediaItem {
  id: string;
  url: string;
  normalizedKey: string;
  kind: MediaKind;
  formatLabel: string;
  title: string;
  posterUrl: string;
  pageUrl: string;
  frameUrl: string;
  capturedReferer: string;
  hasCapturedReferer: boolean;
  via: string;
  mime: string;
  width: number;
  height: number;
  durationSec: number;
  sizeBytes: number;
  isMaster: boolean;
  audioOnly: boolean;
  isDrmProtected: boolean;
  firstSeenAt: number;
  lastSeenAt: number;
}

export interface MediaAnchorProbe {
  ok: boolean;
  x: number;
  y: number;
  w: number;
  h: number;
  vw: number;
  vh: number;
}

export interface MediaPlayerAnchor {
  x: number;
  y: number;
  width: number;
  height: number;
}

interface RawMediaReport {
  url?: string;
  kind?: string;
  mime?: string;
  via?: string;
  pageUrl?: string;
  title?: string;
  poster?: string;
  inFrame?: boolean;
  width?: number;
  height?: number;
  duration?: number;
  size?: number;
  drm?: boolean;
  isMaster?: boolean;
  audioOnly?: boolean;
  variants?: string[];
  audioVariants?: string[];
}

interface TabPageMeta {
  title: string;
  poster: string;
}

export interface MediaBridgeProxy {
  report: (payloadJson: string) => void;
}

export const MOLLY_MEDIA_BRIDGE_NAME: string = '__mollyMediaBridge';

const MAX_ITEMS_PER_TAB: number = 40;

const VIDEO_EXTS: string[] = ['.mp4', '.m4v', '.webm', '.mov', '.mkv', '.flv', '.3gp', '.ogv'];
const AUDIO_EXTS: string[] = ['.mp3', '.m4a', '.aac', '.ogg', '.opus', '.flac', '.wav'];
const KNOWN_MEDIA_EXTS: Set<string> = new Set<string>([
  'mp4', 'm4v', 'webm', 'mov', 'mkv', 'flv', 'mp3', 'm4a', 'aac', 'ogg', 'opus', 'flac', 'wav'
]);
const STATIC_ASSET_EXTS: string[] = [
  '.js', '.mjs', '.css', '.png', '.jpg', '.jpeg', '.gif', '.webp', '.svg', '.ico', '.bmp',
  '.woff', '.woff2', '.ttf', '.otf', '.eot', '.map', '.wasm'
];
const SEGMENT_EXTS: string[] = ['.ts', '.m4s', '.m4f', '.f4f', '.vtt', '.srt', '.ass'];
const NOISE_SUBSTRINGS: string[] = [
  '/beacon', '/telemetry', '/analytics', '/pixel', 'init.mp4'
];
const DRM_HINTS: string[] = [
  'widevine', 'fairplay', 'playready', 'clearkey', 'com.apple.fps', 'edef8ba9',
  '9a04f079', 'skd://', 'method=sample-aes', 'contentprotection'
];
const GENERIC_PLAYER_TITLES: string[] = [
  '正在播放', '播放', '播放器', '视频播放', '视频', 'player', 'video', 'play', 'embed', 'iframe', 'index'
];
const GENERIC_LEAF_NAMES: string[] = [
  'index.m3u8', 'master.m3u8', 'playlist.m3u8', 'manifest.mpd', 'index.mp4', 'video.mp4', 'play.mp4', 'media.mp4'
];

// Self-contained, lightweight document-start sniffer script for ArkWeb.
// Activates ONLY when user turns on the global media sniffer switch.
const DOCUMENT_START_SNIFF_SCRIPT: string = [
  '(function(){',
  'if(window.__mollySniffInstalled){window.__mollySniffActive=true;return;}',
  'window.__mollySniffInstalled=1;window.__mollySniffActive=true;',
  'var sent=new Map();',
  'var po=null;',
  'var inFrame=false;try{inFrame=window.self!==window.top;}catch(e){inFrame=true;}',
  'var spaMoved=false;var lastTopHref=location.href||"";var initialOgTitle="";var initialOgPoster="";',
  'function norm(u){try{var p=new URL(u,location.href);if(p.protocol!=="http:"&&p.protocol!=="https:")return "";p.hash="";p.searchParams.delete("bytestart");p.searchParams.delete("byteend");p.searchParams.delete("range");return p.toString();}catch(e){return "";}}',
  'function normRel(u,base){try{var p=new URL(u,base||location.href);if(p.protocol!=="http:"&&p.protocol!=="https:")return "";p.hash="";return p.toString();}catch(e){return "";}}',
  'function pageMeta(){',
  '  var ogT="",ogP="";',
  '  try{',
  '    var ot=document.querySelector("meta[property=\\"og:title\\"]");',
  '    if(ot&&ot.content)ogT=ot.content.trim();',
  '    var oi=document.querySelector("meta[property=\\"og:image\\"]");',
  '    if(oi&&oi.content)ogP=norm(oi.content);',
  '  }catch(e){}',
  '  if(!inFrame&&!spaMoved){if(ogT&&!initialOgTitle){initialOgTitle=ogT;}if(ogP&&!initialOgPoster){initialOgPoster=ogP;}}',
  '  var docT=(document.title||"").trim();',
  '  var t=(!inFrame&&spaMoved)?((ogT&&ogT!==initialOgTitle)?ogT:(docT||ogT)):(ogT||docT);',
  '  var p=(!inFrame&&spaMoved)?((ogP&&ogP!==initialOgPoster)?ogP:""):ogP;',
  '  return {title:t||"",poster:p};',
  '}',
  'function reportTopMeta(){if(inFrame||!window.__mollySniffActive)return;var b=window.' + MOLLY_MEDIA_BRIDGE_NAME + ';if(!b||typeof b.report!=="function")return;var pm=pageMeta();if(pm.title||pm.poster){try{b.report(JSON.stringify({kind:"__meta",pageUrl:location.href||"",title:pm.title,poster:pm.poster,inFrame:false}));}catch(e){}}}',
  'function emit(info){',
  '  if(!window.__mollySniffActive)return;',
  '  var raw=info&&info.url?String(info.url):"";',
  '  if(!raw||raw.indexOf("http")!==0){raw=norm(raw);}',
  '  if(!raw||raw.indexOf("http")!==0)return;',
  '  var key=norm(raw)||raw;',
  '  var pm=pageMeta();',
  '  var poster=(info.poster&&info.poster.indexOf("http")===0)?info.poster:pm.poster;',
  '  var vLen=(info.variants&&info.variants.length)?info.variants.length:0;',
  '  var avLen=(info.audioVariants&&info.audioVariants.length)?info.audioVariants.length:0;',
  '  var sig=(info.kind||"")+"|"+(info.width||0)+"x"+(info.height||0)+"|"+Math.round(info.duration||0)+"|"+(info.size||0)+"|"+(info.drm?1:0)+"|"+(info.isMaster?1:0)+"|"+(info.audioOnly?1:0)+"|"+vLen+"|"+avLen+"|"+(poster?1:0);',
  '  if(sent.get(key)===sig)return;',
  '  sent.set(key,sig);if(sent.size>120){sent.clear();sent.set(key,sig);}',
  '  var b=window.' + MOLLY_MEDIA_BRIDGE_NAME + ';',
  '  if(b&&typeof b.report==="function"){',
  '    var payload={url:raw,kind:info.kind||"",mime:info.mime||"",via:info.via||"dom",pageUrl:location.href||"",title:pm.title,poster:poster||"",inFrame:inFrame,width:info.width||0,height:info.height||0,duration:info.duration||0,size:info.size||0,drm:!!info.drm,isMaster:!!info.isMaster,audioOnly:!!info.audioOnly};',
  '    if(vLen>0){payload.variants=info.variants;}',
  '    if(avLen>0){payload.audioVariants=info.audioVariants;}',
  '    try{b.report(JSON.stringify(payload));}catch(e){}',
  '  }',
  '}',
  'function reportMseMeta(w,h,d,vp){',
  '  if(!window.__mollySniffActive)return;',
  '  var sig="__mse|"+w+"x"+h+"|"+Math.round(d)+"|"+(vp?1:0);',
  '  if(sent.get("__mse_meta")===sig)return;',
  '  sent.set("__mse_meta",sig);',
  '  var b=window.' + MOLLY_MEDIA_BRIDGE_NAME + ';',
  '  if(b&&typeof b.report==="function"){',
  '    try{b.report(JSON.stringify({kind:"__mse_meta",width:w,height:h,duration:d,poster:vp||"",pageUrl:location.href||"",inFrame:inFrame}));}catch(e){}',
  '  }',
  '}',
  'function kindFromText(txt){',
  '  if(!txt)return "";',
  '  var s=txt.trim();',
  '  if(s.indexOf("#EXTM3U")===0)return "hls";',
  '  if(s.indexOf("<MPD")>=0||s.indexOf("<mpd")>=0)return "dash";',
  '  return "";',
  '}',
  'function hasDrmText(txt){',
  '  if(!txt)return false;',
  '  var lo=txt.slice(0,16384).toLowerCase();',
  '  return lo.indexOf("method=sample-aes")>=0||lo.indexOf("contentprotection")>=0||lo.indexOf("widevine")>=0||lo.indexOf("fairplay")>=0||lo.indexOf("playready")>=0||lo.indexOf("clearkey")>=0||lo.indexOf("com.apple.fps")>=0||lo.indexOf("edef8ba9")>=0||lo.indexOf("9a04f079")>=0||lo.indexOf("skd://")>=0;',
  '}',
  'function parseHlsMeta(txt,baseUrl){',
  '  var res={isMaster:false,w:0,h:0,variants:[],audioVariants:[],audioOnly:false};',
  '  if(!txt)return res;',
  '  var hasStreamInf=txt.indexOf("#EXT-X-STREAM-INF")>=0;',
  '  if(hasStreamInf){',
  '    res.isMaster=true;',
  '    var lines=txt.split(/\\r?\\n/);',
  '    var expectUri=false;',
  '    var seenV={};',
  '    for(var i=0;i<lines.length;i++){',
  '      var line=lines[i].trim();',
  '      if(!line)continue;',
  '      if(line.indexOf("#EXT-X-STREAM-INF")===0){',
  '        expectUri=true;',
  '        var rm=line.match(/RESOLUTION=(\\d+)x(\\d+)/i);',
  '        if(rm){var rw=parseInt(rm[1],10)||0,rh=parseInt(rm[2],10)||0;if(rw*rh>res.w*res.h){res.w=rw;res.h=rh;}}',
  '      }else if(line.indexOf("#EXT-X-MEDIA:")===0&&line.toUpperCase().indexOf("TYPE=AUDIO")>=0){',
  '        var um=line.match(/URI="([^"]+)"/i);',
  '        if(um&&um[1]){var au=normRel(um[1],baseUrl);if(au&&!seenV[au]&&res.variants.length<24){seenV[au]=1;res.variants.push(au);res.audioVariants.push(au);}}',
  '      }else if(line.charAt(0)==="#"){',
  '        continue;',
  '      }else if(expectUri){',
  '        expectUri=false;',
  '        var vu=normRel(line,baseUrl);',
  '        if(vu&&!seenV[vu]&&res.variants.length<24){seenV[vu]=1;res.variants.push(vu);}',
  '      }',
  '    }',
  '  }else{',
  '    var lo=txt.slice(0,4096).toLowerCase();',
  '    var uLo=(baseUrl||"").toLowerCase();',
  '    if((lo.indexOf("type=audio")>=0&&lo.indexOf("type=video")<0)||/[/_-]audio[_-]?only|\\baudio[_-]?track\\b/i.test(uLo)){res.audioOnly=true;}',
  '  }',
  '  return res;',
  '}',
  'function isJsonType(m){if(!m)return false;var lo=m.toLowerCase();return lo.indexOf("application/json")>=0||lo.indexOf("+json")>=0||lo.indexOf("text/json")>=0;}',
  'function scanJsonManifests(txt){',
  '  if(!txt||txt.length>=131072)return;',
  '  if(txt.indexOf(".m3u8")<0&&txt.indexOf(".mpd")<0&&txt.indexOf(".M3U8")<0&&txt.indexOf(".MPD")<0)return;',
  '  var unesc=txt.replace(/\\\\\\//g,"/");',
  '  var re=/https?:\\/\\/[^\\s"\'<>\\\\]+?\\.(?:m3u8|mpd)(?:[^\\s"\'<>\\\\]*)/gi;',
  '  var m,found=0,seen={};',
  '  while((m=re.exec(unesc))!==null&&found<3){',
  '    var u=norm(m[0]);',
  '    if(!u||seen[u])continue;',
  '    seen[u]=1;found++;',
  '    var pLo=u.toLowerCase().split("?")[0];',
  '    emit({url:u,kind:pLo.endsWith(".mpd")?"dash":"hls",via:"api"});',
  '  }',
  '}',
  'function kindFromMime(m){',
  '  if(!m)return "";',
  '  var lo=m.toLowerCase();',
  '  if(lo.indexOf("mpegurl")>=0)return "hls";',
  '  if(lo.indexOf("dash+xml")>=0)return "dash";',
  '  if(lo.indexOf("video/mp2t")>=0)return "";',
  '  if(lo.indexOf("video/")===0)return "video";',
  '  if(lo.indexOf("audio/")===0)return "audio";',
  '  return "";',
  '}',
  'function isTextManifestType(m){',
  '  if(!m)return false;',
  '  var lo=m.toLowerCase();',
  '  if(lo.indexOf("text/event-stream")>=0||lo.indexOf("text/html")>=0||lo.indexOf("text/css")>=0||lo.indexOf("javascript")>=0||lo.indexOf("octet-stream")>=0)return false;',
  '  return lo.indexOf("text/plain")===0||lo.indexOf("application/xml")===0||lo.indexOf("text/xml")===0||lo.indexOf("mpegurl")>=0||lo.indexOf("dash+xml")>=0;',
  '}',
  'function hasMediaUrlHint(u){',
  '  if(!u)return false;',
  '  return /(?:\\.m3u8|\\.mpd|playlist|manifest|hls|dash|m3u|stream|video|play|vod|episode)/i.test(u);',
  '}',
  'function readLimitedText(res,maxBytes,cl,cb){',
  '  try{',
  '    var clone=res.clone();',
  '    if(clone.body&&typeof clone.body.getReader==="function"&&typeof TextDecoder==="function"){',
  '      var reader=clone.body.getReader();',
  '      var dec=new TextDecoder("utf-8",{fatal:false});',
  '      var chunks=[],total=0;',
  '      var pump=function(){',
  '        reader.read().then(function(st){',
  '          if(st.done){chunks.push(dec.decode());cb(chunks.join(""));return;}',
  '          var v=st.value;',
  '          if(v&&v.byteLength){',
  '            var remain=maxBytes-total;',
  '            if(v.byteLength>=remain){',
  '              chunks.push(dec.decode(v.subarray(0,remain),{stream:false}));',
  '              try{reader.cancel().catch(function(){});}catch(ce){}',
  '              cb(chunks.join(""));return;',
  '            }',
  '            total+=v.byteLength;',
  '            chunks.push(dec.decode(v,{stream:true}));',
  '          }',
  '          pump();',
  '        }).catch(function(){try{reader.cancel().catch(function(){});}catch(ce){}});',
  '      };',
  '      pump();',
  '      return;',
  '    }',
  '    if(cl>0&&cl<=maxBytes){clone.text().then(cb).catch(function(){});}',
  '  }catch(e){}',
  '}',
  'function detectUrlHintKind(u){',
  '  if(!u||u.indexOf("http")!==0)return "";',
  '  var lo=u.toLowerCase().split("?")[0].split("#")[0];',
  '  if(lo.endsWith(".m3u8"))return "hls";',
  '  if(lo.endsWith(".mpd"))return "dash";',
  '  if(/\\.(mp4|m4v|webm|mov|mkv|flv|3gp|ogv)$/.test(lo))return "video";',
  '  if(/\\.(mp3|m4a|aac|ogg|opus|flac|wav)$/.test(lo))return "audio";',
  '  return "";',
  '}',
  'function checkUrlHint(u,via){',
  '  var k=detectUrlHintKind(u);',
  '  if(k)emit({url:u,kind:k,via:via});',
  '}',
  // Channel 1: PerformanceObserver (buffered network resources)
  'try{',
  '  if(typeof PerformanceObserver==="function"){',
  '    po=new PerformanceObserver(function(list){',
  '      if(!window.__mollySniffActive)return;',
  '      var entries=list.getEntries();',
  '      for(var i=0;i<entries.length;i++){if(entries[i]&&entries[i].name)checkUrlHint(entries[i].name,"perf");}',
  '    });',
  '    po.observe({type:"resource",buffered:true});',
  '  }',
  '}catch(e){}',
  // Channel 2: Transparent fetch wrapper (bounded prefix reader; never tees SSE or unknown-length business APIs)
  'try{',
  '  if(typeof window.fetch==="function"){',
  '    var origFetch=window.fetch;',
  '    window.fetch=function(input,init){',
  '      var p=origFetch.apply(this,arguments);',
  '      if(!window.__mollySniffActive)return p;',
  '      p.then(function(res){',
  '        try{',
  '          if(!res||!res.ok||!res.url)return;',
  '          var ct=res.headers?String(res.headers.get("content-type")||""):"";',
  '          var ctLo=ct.toLowerCase();',
  '          if(ctLo.indexOf("text/event-stream")>=0)return;',
  '          var cl=parseInt(res.headers?String(res.headers.get("content-length")||"0"):"0",10)||0;',
  '          var mk=kindFromMime(ct);',
  '          if(mk){',
  '            emit({url:res.url,kind:mk,mime:ct,size:cl,via:"fetch"});',
  '            if((mk==="hls"||mk==="dash")&&(cl===0||cl<524288)){',
  '              readLimitedText(res,131072,cl,function(t){',
  '                var drm=hasDrmText(t);',
  '                if(mk==="hls"){',
  '                  var hm=parseHlsMeta(t,res.url);',
  '                  if(drm||hm.isMaster||hm.w>0||hm.audioOnly){emit({url:res.url,kind:mk,mime:ct,size:cl,width:hm.w,height:hm.h,isMaster:hm.isMaster,variants:hm.variants,audioVariants:hm.audioVariants,audioOnly:hm.audioOnly,drm:drm,via:"fetch"});}',
  '                }else if(drm){emit({url:res.url,kind:mk,mime:ct,size:cl,drm:true,via:"fetch"});}',
  '              });',
  '            }',
  '            return;',
  '          }',
  '          var knownSmall=(cl>0&&cl<131072);',
  '          if(isTextManifestType(ct)&&(knownSmall||hasMediaUrlHint(res.url))){',
  '            readLimitedText(res,65536,cl,function(t){',
  '              var head=t?t.slice(0,1024):"";',
  '              var tk=kindFromText(head);',
  '              if(tk){',
  '                var hm=tk==="hls"?parseHlsMeta(t,res.url):{isMaster:false,w:0,h:0,variants:[],audioVariants:[],audioOnly:false};',
  '                emit({url:res.url,kind:tk,mime:ct,size:cl,width:hm.w,height:hm.h,isMaster:hm.isMaster,variants:hm.variants,audioVariants:hm.audioVariants,audioOnly:hm.audioOnly,drm:hasDrmText(t),via:"fetch"});',
  '              }',
  '            });',
  '          }else if(isJsonType(ct)&&(knownSmall||hasMediaUrlHint(res.url))){',
  '            readLimitedText(res,65536,cl,function(t){scanJsonManifests(t);});',
  '          }else{checkUrlHint(res.url,"fetch");}',
  '        }catch(e){}',
  '      }).catch(function(){});',
  '      return p;',
  '    };',
  '  }',
  '}catch(e){}',
  // Channel 3: Transparent XMLHttpRequest wrapper
  'try{',
  '  var origOpen=XMLHttpRequest.prototype.open;',
  '  XMLHttpRequest.prototype.open=function(method,url){',
  '    this.__mollyUrl=typeof url==="string"?url:"";',
  '    if(!this.__mollyHooked){',
  '      this.__mollyHooked=1;',
  '      this.addEventListener("load",function(){',
  '        if(!window.__mollySniffActive)return;',
  '        try{',
  '          var u=this.responseURL||this.__mollyUrl||"";',
  '          if(!u)return;',
  '          var ct=String(this.getResponseHeader("content-type")||"");',
  '          var cl=parseInt(String(this.getResponseHeader("content-length")||"0"),10)||0;',
  '          var mk=kindFromMime(ct);',
  '          var txt="";',
  '          if((this.responseType===""||this.responseType==="text")&&typeof this.responseText==="string"&&this.responseText.length<524288){txt=this.responseText;}',
  '          if(mk){',
  '            var hm=mk==="hls"?parseHlsMeta(txt,u):{isMaster:false,w:0,h:0,variants:[],audioVariants:[],audioOnly:false};',
  '            emit({url:u,kind:mk,mime:ct,size:cl,width:hm.w,height:hm.h,isMaster:hm.isMaster,variants:hm.variants,audioVariants:hm.audioVariants,audioOnly:hm.audioOnly,drm:hasDrmText(txt),via:"xhr"});',
  '            return;',
  '          }',
  '          if(txt&&isTextManifestType(ct)){',
  '            var tk=kindFromText(txt.slice(0,1024));',
  '            if(tk){',
  '              var hm2=tk==="hls"?parseHlsMeta(txt,u):{isMaster:false,w:0,h:0,variants:[],audioVariants:[],audioOnly:false};',
  '              emit({url:u,kind:tk,mime:ct,size:cl,width:hm2.w,height:hm2.h,isMaster:hm2.isMaster,variants:hm2.variants,audioVariants:hm2.audioVariants,audioOnly:hm2.audioOnly,drm:hasDrmText(txt),via:"xhr"});',
  '              return;',
  '            }',
  '          }',
  '          if(txt&&isJsonType(ct)&&txt.length<131072){scanJsonManifests(txt);return;}',
  '          checkUrlHint(u,"xhr");',
  '        }catch(e){}',
  '      });',
  '    }',
  '    return origOpen.apply(this,arguments);',
  '  };',
  '}catch(e){}',
  // Channel 4: Lightweight DOM + bounded Web Component shadowRoot scanner + MSE blob metadata
  'function collectMediaInRoot(root,selector,out,depth){',
  '  if(!root||depth>3)return;',
  '  try{',
  '    var matched=root.querySelectorAll(selector);',
  '    for(var i=0;i<matched.length;i++)out.push(matched[i]);',
  '    if(out.length>0||depth>=3)return;',
  '    var tw=document.createTreeWalker(root,1);',
  '    var checked=0,cur;',
  '    while((cur=tw.nextNode())&&checked<200){',
  '      var tn=cur.tagName||"";',
  '      if(tn.indexOf("-")>0){checked++;if(cur.shadowRoot)collectMediaInRoot(cur.shadowRoot,selector,out,depth+1);}',
  '    }',
  '  }catch(e){}',
  '}',
  'function pauseMediaInRoot(root){',
  '  var els=[];collectMediaInRoot(root,"video,audio",els,0);',
  '  for(var i=0;i<els.length;i++){try{if(!els[i].paused)els[i].pause();}catch(e){}}',
  '}',
  'function extractMediaEl(el,via,fallbackPoster){',
  '  if(!el)return null;',
  '  var tag=el.tagName?el.tagName.toLowerCase():"";',
  '  var mediaEl=(tag==="source"&&el.parentElement)?el.parentElement:el;',
  '  var raw=(tag==="source")?(el.getAttribute("src")||el.src||""):(el.currentSrc||el.getAttribute("src")||el.src||"");',
  '  if(!raw||raw.indexOf("data:")===0)return null;',
  '  var w=(mediaEl&&typeof mediaEl.videoWidth==="number")?mediaEl.videoWidth:0;',
  '  var h=(mediaEl&&typeof mediaEl.videoHeight==="number")?mediaEl.videoHeight:0;',
  '  var d=(mediaEl&&typeof mediaEl.duration==="number"&&isFinite(mediaEl.duration)&&mediaEl.duration>0)?mediaEl.duration:0;',
  '  var vp=(mediaEl&&typeof mediaEl.poster==="string"&&mediaEl.poster)?norm(mediaEl.poster):(fallbackPoster||"");',
  '  if(raw.indexOf("blob:")===0){',
  '    return (w>0||d>0)?{mse:true,width:w,height:h,duration:d,poster:vp}:null;',
  '  }',
  '  var u=norm(raw);if(!u)return null;',
  '  var mType=(tag==="source"&&el.getAttribute("type"))?String(el.getAttribute("type")):"";',
  '  var k=kindFromMime(mType);',
  '  if(!k){var lo=u.toLowerCase().split("?")[0];if(lo.endsWith(".m3u8"))k="hls";else if(lo.endsWith(".mpd"))k="dash";else if(tag==="audio"||(mediaEl&&mediaEl.tagName&&mediaEl.tagName.toLowerCase()==="audio"))k="audio";else if(via==="player"||w>0||d>0)k="probe";else k="video";}',
  '  return {mse:false,url:u,kind:k,mime:mType,poster:vp,width:w,height:h,duration:d,via:via};',
  '}',
  'function inspectEl(el,via){',
  '  if(!window.__mollySniffActive)return;',
  '  var info=extractMediaEl(el,via,"");',
  '  if(!info)return;',
  '  if(info.mse){reportMseMeta(info.width,info.height,info.duration,info.poster);return;}',
  '  emit(info);',
  '}',
  'function scanDom(){',
  '  if(!window.__mollySniffActive||document.hidden)return;',
  '  var nodes=[];collectMediaInRoot(document,"video,audio,source",nodes,0);',
  '  for(var i=0;i<nodes.length;i++)inspectEl(nodes[i],"dom");',
  '}',
  'function runRescanLocal(){',
  '  sent.clear();window.__mollySniffActive=true;reportTopMeta();scanDom();',
  '  try{var rs=performance.getEntriesByType("resource")||[];for(var i=0;i<rs.length;i++){if(rs[i]&&rs[i].name)checkUrlHint(rs[i].name,"perf");}}catch(e){}',
  '}',
  'function pullMediaNow(){',
  '  var out=[],seen={};',
  '  function add(o){if(!o||!o.url||o.url.indexOf("http")!==0||seen[o.url])return;seen[o.url]=1;out.push(o);}',
  '  var pm=pageMeta();',
  '  if(pm.title||pm.poster)out.push({kind:"__meta",pageUrl:location.href||"",title:pm.title,poster:pm.poster,inFrame:false});',
  '  try{',
  '    var nodes=[];collectMediaInRoot(document,"video,audio,source",nodes,0);',
  '    for(var i=0;i<nodes.length;i++){',
  '      var info=extractMediaEl(nodes[i],"dom",pm.poster);',
  '      if(!info)continue;',
  '      if(info.mse){out.push({kind:"__mse_meta",width:info.width,height:info.height,duration:info.duration,poster:info.poster,pageUrl:location.href||"",inFrame:false});continue;}',
  '      add({url:info.url,kind:info.kind,mime:info.mime,poster:info.poster,width:info.width,height:info.height,duration:info.duration,via:"dom",pageUrl:location.href||"",title:pm.title});',
  '    }',
  '  }catch(e){}',
  '  try{',
  '    var rs=performance.getEntriesByType("resource")||[];',
  '    for(var j=0;j<rs.length;j++){',
  '      var n=rs[j]&&rs[j].name?String(rs[j].name):"";',
  '      var rk=detectUrlHintKind(n);',
  '      if(rk)add({url:n,kind:rk,poster:pm.poster,via:"perf",pageUrl:location.href||"",title:pm.title});',
  '    }',
  '  }catch(e){}',
  '  return JSON.stringify(out);',
  '}',
  'window.__mollyRescanMedia=runRescanLocal;',
  'window.__mollyPullMedia=pullMediaNow;',
  // Cross-frame postMessage control bus (parent/self validated)
  'window.addEventListener("message",function(ev){',
  '  try{',
  '    if(!ev||(ev.source!==window.parent&&ev.source!==window))return;',
  '    var data=ev.data;',
  '    if(!data||typeof data!=="object"||typeof data.__mollyMediaCmd!=="string")return;',
  '    var cmd=data.__mollyMediaCmd;',
  '    if(cmd==="pause"){pauseMediaInRoot(document);}',
  '    else if(cmd==="rescan"){runRescanLocal();}',
  '    else if(cmd==="stop"){window.__mollySniffActive=false;if(po){try{po.disconnect();}catch(pe){}po=null;}}',
  '    else{return;}',
  '    for(var fi=0;fi<window.frames.length;fi++){try{window.frames[fi].postMessage(data,"*");}catch(fe){}}',
  '  }catch(e){}',
  '});',
  // Lightweight top-frame SPA navigation listener (debounced)
  'if(!inFrame){',
  '  var spaTimer=0;',
  '  var onSpaMove=function(){',
  '    var cur=location.href||"";',
  '    if(cur===lastTopHref)return;',
  '    if(!initialOgTitle||!initialOgPoster){pageMeta();}',
  '    lastTopHref=cur;spaMoved=true;sent.clear();',
  '    if(spaTimer){clearTimeout(spaTimer);}',
  '    spaTimer=setTimeout(function(){spaTimer=0;reportTopMeta();scanDom();},300);',
  '  };',
  '  window.addEventListener("popstate",onSpaMove);',
  '  window.addEventListener("hashchange",onSpaMove);',
  '  try{',
  '    if(history&&typeof history.pushState==="function"){',
  '      var origPush=history.pushState;',
  '      history.pushState=function(){var r=origPush.apply(this,arguments);onSpaMove();return r;};',
  '    }',
  '    if(history&&typeof history.replaceState==="function"){',
  '      var origRep=history.replaceState;',
  '      history.replaceState=function(){var r=origRep.apply(this,arguments);onSpaMove();return r;};',
  '    }',
  '  }catch(e){}',
  '}',
  'document.addEventListener("play",function(e){if(e&&e.target)inspectEl(e.target,"player");},true);',
  'document.addEventListener("loadedmetadata",function(e){if(e&&e.target)inspectEl(e.target,"player");},true);',
  'window.addEventListener("pageshow",function(e){if(e&&e.persisted){sent.clear();reportTopMeta();scanDom();}});',
  'if(document.readyState==="loading"){document.addEventListener("DOMContentLoaded",function(){reportTopMeta();scanDom();setTimeout(scanDom,1500);});}else{reportTopMeta();scanDom();setTimeout(scanDom,1200);}',
  // In-page player anchor: locate the page video element, report its viewport rect and hide it while the native overlay takes over.
  'function __mollyRawRect(el){try{var r=el.getBoundingClientRect();return {x:Math.round(r.left),y:Math.round(r.top),w:Math.round(r.width),h:Math.round(r.height),vw:window.innerWidth||0,vh:window.innerHeight||0};}catch(e){return null;}}',
  'function __mollyPickVideo(url){',
  '  var nodes=[];collectMediaInRoot(document,"video",nodes,0);',
  '  var vis=[];',
  '  for(var i=0;i<nodes.length;i++){',
  '    var el=nodes[i];',
  '    try{',
  '      if(!el.getClientRects||el.getClientRects().length===0)continue;',
  '      var cs=window.getComputedStyle(el);',
  '      if(cs&&(cs.display==="none"||cs.visibility==="hidden"))continue;',
  '      vis.push(el);',
  '    }catch(e){}',
  '  }',
  '  if(vis.length===0)return null;',
  '  if(url){',
  '    var t=norm(url);',
  '    for(var a=0;a<vis.length;a++){',
  '      var e1=vis[a];var s="";',
  '      try{s=e1.currentSrc||e1.src||"";}catch(x){}',
  '      if(s&&norm(s)===t)return e1;',
  '      try{var ss=e1.querySelectorAll?e1.querySelectorAll("source"):[];for(var b=0;b<ss.length;b++){var su=ss[b].getAttribute("src")||"";if(su&&norm(su)===t)return e1;}}catch(x){}',
  '    }',
  '  }',
  '  var best=null;var bestScore=-1;',
  '  for(var k=0;k<vis.length;k++){',
  '    var el2=vis[k];var rc=el2.getBoundingClientRect();',
  '    var sc=Math.max(0,rc.width)*Math.max(0,rc.height)+(el2.paused?0:1000000000000);',
  '    if(sc>bestScore){bestScore=sc;best=el2;}',
  '  }',
  '  return best;',
  '}',
  'function __mollyIframeHost(u){try{return (new URL(u)).hostname||"";}catch(e){return "";}}',
  'function __mollyPickIframe(frameUrl,referer){',
  '  var fs=[];collectMediaInRoot(document,"iframe",fs,0);',
  '  var best=null;var bestScore=-1;',
  '  var refHost=referer?__mollyIframeHost(referer):"";',
  '  for(var i=0;i<fs.length;i++){',
  '    var f=fs[i];',
  '    try{',
  '      if(!f.getClientRects||f.getClientRects().length===0)continue;',
  '      var r=f.getBoundingClientRect();',
  '      if(r.width<80||r.height<60)continue;',
  '      var sc=r.width*r.height;',
  '      if(frameUrl&&f.src&&norm(f.src)===norm(frameUrl))sc+=1000000000000;',
  '      else if(refHost&&f.src&&__mollyIframeHost(f.src)===refHost)sc+=100000000000;',
  '      if(sc>bestScore){bestScore=sc;best=f;}',
  '    }catch(e){}',
  '  }',
  '  return best;',
  '}',
  'window.__mollyAnchorVideo=function(url,frameUrl,referer){',
  '  try{',
  '    if(window.__mollyAnchoredEl){try{window.__mollyAnchoredEl.style.visibility=window.__mollyAnchoredVis||"";}catch(e){}window.__mollyAnchoredEl=null;}',
  '    var el=__mollyPickVideo(url);if(!el)el=__mollyPickIframe(frameUrl,referer);if(!el)return JSON.stringify({ok:false});',
  '    var rc=__mollyRawRect(el);if(!rc)return JSON.stringify({ok:false});',
  '    var vw=window.innerWidth||0,vh=window.innerHeight||0;',
  '    if(rc.x+rc.w<0||rc.y+rc.h<0||rc.x>vw||rc.y>vh){try{el.scrollIntoView({block:"center"});rc=__mollyRawRect(el)||rc;}catch(e){}}',
  '    window.__mollyAnchoredEl=el;window.__mollyAnchoredVis=el.style.visibility||"";',
  '    el.style.visibility="hidden";',
  '    return JSON.stringify({ok:true,x:rc.x,y:rc.y,w:rc.w,h:rc.h,vw:rc.vw,vh:rc.vh});',
  '  }catch(e){return JSON.stringify({ok:false});}',
  '};',
  'window.__mollyAnchorRect=function(){',
  '  try{var el=window.__mollyAnchoredEl;if(!el||!el.isConnected)return JSON.stringify({ok:false});try{el.style.visibility="hidden";}catch(e){}var rc=__mollyRawRect(el);if(!rc)return JSON.stringify({ok:false});return JSON.stringify({ok:true,x:rc.x,y:rc.y,w:rc.w,h:rc.h,vw:rc.vw,vh:rc.vh});}catch(e){return JSON.stringify({ok:false});}',
  '};',
  'window.__mollyReleaseAnchor=function(){try{if(window.__mollyAnchoredEl){window.__mollyAnchoredEl.style.visibility=window.__mollyAnchoredVis||"";}}catch(e){}window.__mollyAnchoredEl=null;};',
  '})();'
].join('\n');

const STOP_SNIFF_SCRIPT: string =
  '(function(){window.__mollySniffActive=false;try{window.postMessage({__mollyMediaCmd:"stop"},"*");}catch(e){}})();';

const RESCAN_MEDIA_SCRIPT: string =
  '(function(){try{window.postMessage({__mollyMediaCmd:"rescan"},"*");}catch(e){}})();';

const PAUSE_PAGE_MEDIA_SCRIPT: string =
  '(function(){try{window.postMessage({__mollyMediaCmd:"pause"},"*");}catch(e){}try{var els=document.querySelectorAll("video,audio");for(var i=0;i<els.length;i++){if(!els[i].paused)els[i].pause();}}catch(e){}})();';

const IMMEDIATE_PULL_SCRIPT: string =
  '(function(){if(typeof window.__mollyPullMedia!=="function"){' + DOCUMENT_START_SNIFF_SCRIPT + '}if(typeof window.__mollyPullMedia==="function"){try{return window.__mollyPullMedia();}catch(e){}}return "[]";})();';

export class MediaSniffer {
  private static enabled: boolean = false;
  private static readonly tabMedia: Map<string, Map<string, SniffedMediaItem>> = new Map<string, Map<string, SniffedMediaItem>>();
  private static readonly tabPageUrl: Map<string, string> = new Map<string, string>();
  private static readonly tabPageMeta: Map<string, TabPageMeta> = new Map<string, TabPageMeta>();
  private static readonly tabVariantUrls: Map<string, Set<string>> = new Map<string, Set<string>>();
  private static readonly tabAudioVariantUrls: Map<string, Set<string>> = new Map<string, Set<string>>();
  private static readonly probedSizeKeys: Set<string> = new Set<string>();
  private static readonly tabProbeRequests: Map<string, Set<http.HttpRequest>> = new Map<string, Set<http.HttpRequest>>();
  private static readonly DOC_START_SCRIPTS: Array<ScriptItem> = [
    { script: DOCUMENT_START_SNIFF_SCRIPT, scriptRules: ['*'] }
  ];
  private static readonly EMPTY_SCRIPTS: Array<ScriptItem> = [];

  public static isEnabled(): boolean {
    return MediaSniffer.enabled;
  }

  public static setEnabled(on: boolean): void {
    MediaSniffer.enabled = on;
    if (!on) {
      MediaSniffer.tabProbeRequests.forEach((set: Set<http.HttpRequest>) => {
        set.forEach((req: http.HttpRequest) => { try { req.destroy(); } catch (_e) {} });
        set.clear();
      });
      MediaSniffer.tabProbeRequests.clear();
      MediaSniffer.tabMedia.clear();
      MediaSniffer.tabPageUrl.clear();
      MediaSniffer.tabPageMeta.clear();
      MediaSniffer.tabVariantUrls.clear();
      MediaSniffer.tabAudioVariantUrls.clear();
      MediaSniffer.probedSizeKeys.clear();
    }
  }

  public static getDocumentStartScripts(): Array<ScriptItem> {
    return MediaSniffer.enabled ? MediaSniffer.DOC_START_SCRIPTS : MediaSniffer.EMPTY_SCRIPTS;
  }

  public static getInjectScript(): string {
    return DOCUMENT_START_SNIFF_SCRIPT;
  }

  public static getStopScript(): string {
    return STOP_SNIFF_SCRIPT;
  }

  public static getRescanScript(): string {
    return RESCAN_MEDIA_SCRIPT;
  }

  public static getImmediatePullScript(): string {
    return IMMEDIATE_PULL_SCRIPT;
  }

  public static getAnchorVideoScript(url: string, frameUrl: string = '', referer: string = ''): string {
    const literal = JSON.stringify(url);
    const frameLiteral = JSON.stringify(frameUrl);
    const refererLiteral = JSON.stringify(referer);
    return '(function(){if(typeof window.__mollyAnchorVideo!=="function"){' + DOCUMENT_START_SNIFF_SCRIPT +
      '}try{return window.__mollyAnchorVideo(' + literal + ',' + frameLiteral + ',' + refererLiteral + ');}catch(e){return JSON.stringify({ok:false});}})();';
  }

  public static getAnchorRectScript(): string {
    return '(function(){try{if(typeof window.__mollyAnchorRect==="function")return window.__mollyAnchorRect();}catch(e){}return JSON.stringify({ok:false});})();';
  }

  public static getReleaseAnchorScript(): string {
    return '(function(){try{if(typeof window.__mollyReleaseAnchor==="function")window.__mollyReleaseAnchor();}catch(e){}})();';
  }

  public static parseAnchorResult(rawJsResult: string): MediaAnchorProbe | null {
    if (!rawJsResult) { return null; }
    let text = rawJsResult.trim();
    if (text.startsWith('"') && text.endsWith('"')) {
      try { text = JSON.parse(text) as string; } catch (_e) {}
    }
    try {
      const parsed = JSON.parse(text) as MediaAnchorProbe;
      if (parsed === null || parsed === undefined || !parsed.ok) { return null; }
      const x = Number(parsed.x); const y = Number(parsed.y);
      const w = Number(parsed.w); const h = Number(parsed.h);
      if (!(w > 0) || !(h > 0)) { return null; }
      return { ok: true, x: x, y: y, w: w, h: h, vw: Number(parsed.vw) || 0, vh: Number(parsed.vh) || 0 };
    } catch (_e) {
      return null;
    }
  }

  public static ingestImmediatePullResult(tabId: string, rawJsResult: string, fallbackPageUrl: string, fallbackTitle: string): boolean {
    if (!MediaSniffer.enabled || !rawJsResult || rawJsResult.length < 4) { return false; }
    let text = rawJsResult.trim();
    // ArkWeb runJavaScript returns JSON-encoded string literal for string returns
    if (text.startsWith('"') && text.endsWith('"')) {
      try { text = JSON.parse(text) as string; } catch (_e) {}
    }
    let arr: RawMediaReport[] = [];
    try {
      const parsed = JSON.parse(text) as RawMediaReport[];
      if (Array.isArray(parsed)) { arr = parsed; }
    } catch (_e) { return false; }
    let changed = false;
    for (let i = 0; i < arr.length; i++) {
      if (MediaSniffer.ingestBridgePayload(tabId, JSON.stringify(arr[i]), fallbackPageUrl, fallbackTitle)) {
        changed = true;
      }
    }
    return changed;
  }

  public static pauseWebMedia(controller: webview.WebviewController): void {
    try { controller.runJavaScript(PAUSE_PAGE_MEDIA_SCRIPT).catch(() => {}); } catch (_e) {}
  }

  public static isStreamKind(kind: MediaKind): boolean {
    return kind === 'hls' || kind === 'dash';
  }

  public static isDirectDownloadable(item: SniffedMediaItem): boolean {
    return !item.isDrmProtected && !MediaSniffer.isStreamKind(item.kind);
  }

  public static stripQueryAndHash(url: string): string {
    return UrlHelper.stripQueryAndHash(url);
  }

  private static readonly VOLATILE_MEDIA_PARAMS: Set<string> = new Set<string>([
    'bytestart', 'byteend', 'range', 'bytes', 'rn', 'rbuf', 'ump', 'srfvp',
    'auth_key', 'sign', 'sig', 'signature', 'token', 'access_token', 'wssecret', 'wstime',
    'txsecret', 'txtime', 'expires', 'expire', 'exp', 'deadline', 'e', 'k', 'hdnts',
    'hmac', 'verify', 'm_sign', 'st', 'et', 't', 'ts', 'timestamp', '_', '_t',
    'rnd', 'rand', 'random', 'cb', 'cachebuster', 'nocache', 'nonce'
  ]);
  private static readonly PURE_VOLATILE_TS_PARAMS: Set<string> = new Set<string>([
    'bytestart', 'byteend', 'range', 'bytes', 'rn', 'rbuf', 'ump', 'srfvp',
    '_', '_t', 'ts', 'timestamp', 'rnd', 'rand', 'random', 'cb', 'cachebuster', 'nocache', 'nonce'
  ]);
  private static readonly MULTI_TENANT_CDN_BASES: Set<string> = new Set<string>([
    'cloudfront.net', 'aliyuncs.com', 'myqcloud.com', 'amazonaws.com', 'bcebos.com',
    'myhuaweicloud.com', 'clouddn.com', 'r2.dev', 'pages.dev', 'workers.dev',
    'vercel.app', 'netlify.app', 'github.io'
  ]);

  private static isVolatileNavParam(keyLower: string): boolean {
    return keyLower.startsWith('utm_') || keyLower === 'fbclid' || keyLower === 'gclid' || keyLower === 'msclkid';
  }

  private static isRangeParam(keyLower: string): boolean {
    return keyLower === 'bytestart' || keyLower === 'byteend' || keyLower === 'range' || keyLower === 'bytes';
  }

  private static isVolatileMediaParam(keyLower: string): boolean {
    return MediaSniffer.VOLATILE_MEDIA_PARAMS.has(keyLower);
  }

  private static isPureRangeOrTsParam(keyLower: string): boolean {
    return MediaSniffer.PURE_VOLATILE_TS_PARAMS.has(keyLower);
  }

  private static splitHostAndPort(authorityLower: string): [string, string] {
    if (authorityLower.startsWith('[')) {
      const cb = authorityLower.indexOf(']');
      if (cb > 0) {
        const host = authorityLower.substring(0, cb + 1);
        const rest = authorityLower.substring(cb + 1);
        return [host, rest.startsWith(':') ? rest : ''];
      }
      return [authorityLower, ''];
    }
    const colonIdx = authorityLower.indexOf(':');
    if (colonIdx >= 0) {
      return [authorityLower.substring(0, colonIdx), authorityLower.substring(colonIdx)];
    }
    return [authorityLower, ''];
  }

  private static isRouterLikePath(pathLower: string, segCount: number): boolean {
    if (segCount <= 1) { return true; }
    return /\.(?:php|jsp|aspx|do|cgi)$/.test(pathLower) ||
      /\/(?:play|stream|video|get|watch|media|proxy)$/.test(pathLower);
  }

  private static hasContentIdSegment(segs: string[]): boolean {
    for (let i = 0; i < segs.length; i++) {
      const s = segs[i];
      if (s.length >= 6 && /\d/.test(s) && !/^(?:1080p?|720p?|480p?|360p?|intro-1080p|video-\d+p)$/i.test(s)) {
        return true;
      }
    }
    return false;
  }

  private static filterQueryString(mainPart: string, shouldDrop: (keyLower: string) => boolean): string {
    const qIdx = mainPart.indexOf('?');
    if (qIdx < 0) { return mainPart; }
    const base = mainPart.substring(0, qIdx);
    const parts = mainPart.substring(qIdx + 1).split('&');
    const kept: string[] = [];
    for (let i = 0; i < parts.length; i++) {
      const seg = parts[i];
      if (seg.length === 0) { continue; }
      const eq = seg.indexOf('=');
      const keyLower = (eq >= 0 ? seg.substring(0, eq) : seg).toLowerCase();
      if (!shouldDrop(keyLower)) { kept.push(seg); }
    }
    return kept.length > 0 ? `${base}?${kept.join('&')}` : base;
  }

  // Strip non-routing #anchor fragments & volatile tracking/playback-timestamp query params,
  // while preserving SPA hash routes (#/ or #!/) and episode/video query keys (v, p, ep, id, etc.).
  public static normalizeNavigationUrl(url: string): string {
    if (!url || url.length === 0) { return ''; }
    const trimmed = url.trim();
    const hashIdx = trimmed.indexOf('#');
    let mainPart = trimmed;
    let routeHash = '';
    if (hashIdx >= 0) {
      const frag = trimmed.substring(hashIdx);
      mainPart = trimmed.substring(0, hashIdx);
      if (frag.startsWith('#/') || frag.startsWith('#!/')) { routeHash = frag; }
    }
    return MediaSniffer.filterQueryString(mainPart, MediaSniffer.isVolatileNavParam) + routeHash;
  }

  private static canonicalizeQueryForDedupe(query: string): string {
    if (query.length === 0) { return query; }
    const parts = query.split('&');
    const pairs: string[] = [];
    for (let i = 0; i < parts.length; i++) {
      const seg = parts[i];
      if (seg.length === 0) { continue; }
      const eq = seg.indexOf('=');
      const rawK = eq >= 0 ? seg.substring(0, eq) : seg;
      const rawV = eq >= 0 ? seg.substring(eq + 1) : '';
      let k = rawK; let v = rawV;
      try { k = decodeURIComponent(rawK); } catch (_e) {}
      try { v = decodeURIComponent(rawV); } catch (_e) {}
      pairs.push(encodeURIComponent(k) + '=' + encodeURIComponent(v));
    }
    pairs.sort();
    return pairs.join('&');
  }

  private static normalizeUrlOriginAndPath(urlWithoutQuery: string, unifySchemeToHttps: boolean): string {
    const schemeSep = urlWithoutQuery.indexOf('://');
    if (schemeSep <= 0) { return urlWithoutQuery; }
    const rawScheme = urlWithoutQuery.substring(0, schemeSep).toLowerCase();
    const rest = urlWithoutQuery.substring(schemeSep + 3);
    const slashIdx = rest.indexOf('/');
    const authority = slashIdx >= 0 ? rest.substring(0, slashIdx) : rest;
    const rawPath = slashIdx >= 0 ? rest.substring(slashIdx) : '/';
    let host = authority.toLowerCase();
    if (!host.startsWith('[')) {
      const colonIdx = host.indexOf(':');
      if (colonIdx >= 0) {
        const port = host.substring(colonIdx + 1);
        if ((rawScheme === 'http' && port === '80') || (rawScheme === 'https' && port === '443')) {
          host = host.substring(0, colonIdx);
        }
      }
    }
    const cleanPath = rawPath.replace(/\/{2,}/g, '/');
    const scheme = unifySchemeToHttps && rawScheme === 'http' ? 'https' : rawScheme;
    return `${scheme}://${host}${cleanPath}`;
  }

  public static normalizeMediaUrl(raw: string): string {
    if (!raw || raw.length < 10) { return ''; }
    const trimmed = raw.trim();
    if (!UrlHelper.isHttpUrl(trimmed)) { return ''; }
    const hashIdx = trimmed.indexOf('#');
    const noHash = hashIdx >= 0 ? trimmed.substring(0, hashIdx) : trimmed;
    const filtered = MediaSniffer.filterQueryString(noHash, MediaSniffer.isRangeParam);
    const qIdx = filtered.indexOf('?');
    if (qIdx < 0) { return MediaSniffer.normalizeUrlOriginAndPath(filtered, false); }
    const base = MediaSniffer.normalizeUrlOriginAndPath(filtered.substring(0, qIdx), false);
    return base + '?' + MediaSniffer.canonicalizeQueryForDedupe(filtered.substring(qIdx + 1));
  }

  /**
   * Builds a canonical deduplication key for a media URL:
   * - Normalizes scheme (`http` -> `https`), lowercase host, default ports (`:80`/`:443`), duplicate slashes
   * - Strips ephemeral auth/signature/timestamp/cache-buster/range params while keeping content IDs (`id`, `itag`, `qn`, `vid`, etc.)
   * - Collapses same-site CDN edge-node mirrors sharing an identical deep pathname (`>= 20` chars & `>= 2` segments)
   * Note: Playable/downloadable `item.url` is NEVER stripped of auth params — it always preserves the freshest valid URL.
   */
  public static buildDedupeKey(raw: string): string {
    if (!raw || raw.length < 10) { return ''; }
    const trimmed = raw.trim();
    if (!UrlHelper.isHttpUrl(trimmed)) { return ''; }
    const hashIdx = trimmed.indexOf('#');
    const noHash = hashIdx >= 0 ? trimmed.substring(0, hashIdx) : trimmed;
    const rawQIdx = noHash.indexOf('?');
    const baseRaw = rawQIdx >= 0 ? noHash.substring(0, rawQIdx) : noHash;
    const canonBase = MediaSniffer.normalizeUrlOriginAndPath(baseRaw, true);

    const filtered = MediaSniffer.filterQueryString(noHash, MediaSniffer.isVolatileMediaParam);
    const qIdx = filtered.indexOf('?');
    let canonQuery = qIdx >= 0 ? MediaSniffer.canonicalizeQueryForDedupe(filtered.substring(qIdx + 1)) : '';

    // Collapse same-site CDN edge mirrors for deep content-ID media paths (excluding multi-tenant CDNs & quality subdomains)
    let dedupeBase = canonBase;
    const schemeSep = canonBase.indexOf('://');
    if (schemeSep > 0) {
      const rest = canonBase.substring(schemeSep + 3);
      const slashIdx = rest.indexOf('/');
      if (slashIdx > 0) {
        const hostWithPort = rest.substring(0, slashIdx);
        const path = rest.substring(slashIdx);
        const hp = MediaSniffer.splitHostAndPort(hostWithPort);
        const hostOnly = hp[0];
        const portSuffix = hp[1];
        const segs: string[] = [];
        const rawSegs = path.split('/');
        for (let i = 0; i < rawSegs.length; i++) {
          if (rawSegs[i].length > 0) { segs.push(rawSegs[i]); }
        }
        // On shallow/router endpoints (e.g. /play.php?t=... or /stream?k=...), avoid stripping all distinguishing params
        if (rawQIdx >= 0 && canonQuery.length === 0 && MediaSniffer.isRouterLikePath(path.toLowerCase(), segs.length)) {
          const tsFiltered = MediaSniffer.filterQueryString(noHash, MediaSniffer.isPureRangeOrTsParam);
          const tsQIdx = tsFiltered.indexOf('?');
          if (tsQIdx >= 0) {
            canonQuery = MediaSniffer.canonicalizeQueryForDedupe(tsFiltered.substring(tsQIdx + 1));
          }
        }
        const isIpHost = hostOnly.startsWith('[') || /^\d{1,3}(?:\.\d{1,3}){3}$/.test(hostOnly);
        if (!isIpHost && path.length >= 20 && (segs.length >= 3 || (segs.length >= 2 && MediaSniffer.hasContentIdSegment(segs)))) {
          const site = AdBlockRuleEngine.extractRegistrableDomain(hostOnly);
          if (site.length > 0 && site !== hostOnly && !MediaSniffer.MULTI_TENANT_CDN_BASES.has(site)) {
            const sub = hostOnly.substring(0, Math.max(0, hostOnly.length - site.length - 1));
            const hasQualitySub = /(?:^|[._-])(?:1080p?|720p?|480p?|360p?|4k|2k|uhd|hd\d+|sd\d+|audio)(?:$|[._-])/i.test(sub);
            if (!hasQualitySub) {
              dedupeBase = `https://${site}${portSuffix}${path}`;
            }
          }
        }
      }
    }
    return canonQuery.length > 0 ? `${dedupeBase}?${canonQuery}` : dedupeBase;
  }

  private static hasRangeQueryParams(url: string): boolean {
    const qIdx = url.indexOf('?');
    if (qIdx < 0) { return false; }
    const hIdx = url.indexOf('#', qIdx);
    const query = (hIdx >= 0 ? url.substring(qIdx + 1, hIdx) : url.substring(qIdx + 1)).toLowerCase();
    const parts = query.split('&');
    for (let i = 0; i < parts.length; i++) {
      const seg = parts[i];
      const eq = seg.indexOf('=');
      if (MediaSniffer.isRangeParam(eq >= 0 ? seg.substring(0, eq) : seg)) { return true; }
    }
    return false;
  }

  public static detectKindFromUrl(url: string): MediaKind | '' {
    if (!url || url.length < 10) { return ''; }
    const pathLower = UrlHelper.stripQueryAndHash(url).toLowerCase();
    if (pathLower.endsWith('.m3u8')) { return 'hls'; }
    if (pathLower.endsWith('.mpd')) { return 'dash'; }
    for (let i = 0; i < VIDEO_EXTS.length; i++) {
      if (pathLower.endsWith(VIDEO_EXTS[i])) { return 'video'; }
    }
    for (let i = 0; i < AUDIO_EXTS.length; i++) {
      if (pathLower.endsWith(AUDIO_EXTS[i])) { return 'audio'; }
    }
    const lowerAll = url.toLowerCase();
    if (lowerAll.includes('.m3u8?') || lowerAll.includes('format=m3u8') || lowerAll.includes('type=m3u8')) { return 'hls'; }
    if (lowerAll.includes('.mpd?') || lowerAll.includes('format=mpd')) { return 'dash'; }
    if (lowerAll.includes('mime=video%2f') || lowerAll.includes('mime=video/')) { return 'video'; }
    if (lowerAll.includes('mime=audio%2f') || lowerAll.includes('mime=audio/')) { return 'audio'; }
    return '';
  }

  public static detectKindFromMime(mime: string): MediaKind | '' {
    if (!mime || mime.length === 0) { return ''; }
    const lo = mime.toLowerCase();
    if (lo.includes('mpegurl')) { return 'hls'; }
    if (lo.includes('dash+xml')) { return 'dash'; }
    if (lo.includes('video/mp2t')) { return ''; }
    if (lo.startsWith('video/')) { return 'video'; }
    if (lo.startsWith('audio/')) { return 'audio'; }
    return '';
  }

  public static isIgnoredUrl(url: string, resolvedKind: MediaKind | ''): boolean {
    if (!url || url.length < 10 || !UrlHelper.isHttpUrl(url)) { return true; }
    const lo = url.toLowerCase();
    const pathLower = UrlHelper.stripQueryAndHash(lo);
    for (let i = 0; i < STATIC_ASSET_EXTS.length; i++) {
      if (pathLower.endsWith(STATIC_ASSET_EXTS[i])) { return true; }
    }
    // Always exempt confirmed HLS / DASH manifests from segment/noise keyword filtering
    if (resolvedKind !== 'hls' && resolvedKind !== 'dash') {
      for (let i = 0; i < SEGMENT_EXTS.length; i++) {
        if (pathLower.endsWith(SEGMENT_EXTS[i])) { return true; }
      }
      for (let i = 0; i < NOISE_SUBSTRINGS.length; i++) {
        if (lo.includes(NOISE_SUBSTRINGS[i])) { return true; }
      }
    }
    return false;
  }

  public static detectDrmFromUrl(url: string): boolean {
    const lo = url.toLowerCase();
    for (let i = 0; i < DRM_HINTS.length; i++) {
      if (lo.includes(DRM_HINTS[i])) { return true; }
    }
    return false;
  }

  // Detect standard expiry timestamp parameters (10-digit sec, 13-digit ms, 8-char hex sec).
  public static isPossiblyExpired(item: SniffedMediaItem, nowMs: number = Date.now()): boolean {
    const url = item.url;
    if (!url || url.length < 12) { return false; }
    const qIdx = url.indexOf('?');
    if (qIdx < 0) { return false; }
    const hIdx = url.indexOf('#', qIdx);
    const query = hIdx >= 0 ? url.substring(qIdx + 1, hIdx) : url.substring(qIdx + 1);
    if (query.length === 0) { return false; }
    const MIN_TS_MS = 1577836800000; // 2020-01-01
    const MAX_TS_MS = 4102444800000; // 2100-01-01
    const parts = query.split('&');
    for (let i = 0; i < parts.length; i++) {
      const seg = parts[i];
      const eq = seg.indexOf('=');
      if (eq <= 0 || eq >= seg.length - 1) { continue; }
      const key = seg.substring(0, eq).toLowerCase();
      const rawVal = seg.substring(eq + 1).trim();
      if (key !== 'expires' && key !== 'expire' && key !== 'exp' && key !== 'wstime' && key !== 'txtime' && key !== 'deadline' && key !== 'e') {
        continue;
      }
      let tsMs = 0;
      if (/^\d{10}$/.test(rawVal)) {
        tsMs = parseInt(rawVal, 10) * 1000;
      } else if (/^\d{13}$/.test(rawVal)) {
        tsMs = parseInt(rawVal, 10);
      } else if ((key === 'wstime' || key === 'txtime' || key === 'expires' || key === 'exp') && /^[0-9a-fA-F]{8}$/.test(rawVal)) {
        tsMs = parseInt(rawVal, 16) * 1000;
      }
      if (tsMs >= MIN_TS_MS && tsMs <= MAX_TS_MS && tsMs < nowMs) {
        return true;
      }
    }
    return false;
  }

  private static extractKnownMediaExt(url: string): string {
    const pathLower = UrlHelper.stripQueryAndHash(url).toLowerCase();
    const dot = pathLower.lastIndexOf('.');
    if (dot >= 0 && pathLower.length - dot <= 5) {
      const ext = pathLower.substring(dot + 1);
      if (KNOWN_MEDIA_EXTS.has(ext)) { return ext; }
    }
    return '';
  }

  private static cleanValidPageTitle(raw: string): string {
    const clean = raw ? raw.trim() : '';
    if (clean.length === 0 || MediaSniffer.isGenericPlayerTitle(clean) || UrlHelper.isHttpUrl(clean)) { return ''; }
    return clean;
  }

  public static resolveFormatLabel(kind: MediaKind, url: string, mime: string): string {
    if (kind === 'hls') { return tr('HLS 流媒体', 'HLS Stream'); }
    if (kind === 'dash') { return tr('DASH 流媒体', 'DASH Stream'); }
    const ext = MediaSniffer.extractKnownMediaExt(url);
    if (ext.length > 0) { return ext.toUpperCase(); }
    const m = mime.toLowerCase();
    if (m.includes('mp4')) { return 'MP4'; }
    if (m.includes('webm')) { return 'WEBM'; }
    if (m.includes('mpeg')) { return 'MP3'; }
    if (kind === 'audio') { return tr('音频', 'Audio'); }
    return tr('视频直链', 'Direct Video');
  }

  public static isGenericPlayerTitle(title: string): boolean {
    const t = (title || '').trim().toLowerCase();
    if (t.length === 0 || t === '新标签页' || t === 'new tab') { return true; }
    for (let i = 0; i < GENERIC_PLAYER_TITLES.length; i++) {
      if (t === GENERIC_PLAYER_TITLES[i]) { return true; }
    }
    return false;
  }

  public static extractDisplayTitle(pageTitle: string, url: string, kind: MediaKind): string {
    const cleanPage = MediaSniffer.cleanValidPageTitle(pageTitle);
    if (cleanPage.length > 0) { return cleanPage; }
    const path = UrlHelper.stripQueryAndHash(url);
    const slash = path.lastIndexOf('/');
    const tail = slash >= 0 ? path.substring(slash + 1) : '';
    if (tail.length >= 3 && tail.length <= 64) {
      try { return decodeURIComponent(tail); } catch (_e) { return tail; }
    }
    return kind === 'audio'
      ? tr('网页音频资源', 'Web Audio')
      : (MediaSniffer.isStreamKind(kind) ? tr('网页流媒体视频', 'Web Stream Video') : tr('网页视频资源', 'Web Video'));
  }

  public static extractUrlLeafTag(url: string): string {
    const path = UrlHelper.stripQueryAndHash(url);
    const segs = path.split('/').filter((s: string) => s.length > 0);
    if (segs.length <= 2) { return ''; } // only scheme/host
    const last = segs[segs.length - 1];
    let decoded = last;
    try { decoded = decodeURIComponent(last); } catch (_e) {}
    const low = decoded.toLowerCase();
    let isGeneric = false;
    for (let i = 0; i < GENERIC_LEAF_NAMES.length; i++) {
      if (low === GENERIC_LEAF_NAMES[i]) { isGeneric = true; break; }
    }
    let tag = isGeneric && segs.length > 3 ? segs[segs.length - 2] : decoded;
    try { tag = decodeURIComponent(tag); } catch (_e) {}
    const dot = tag.lastIndexOf('.');
    if (dot > 0 && tag.length - dot <= 5) { tag = tag.substring(0, dot); }
    tag = tag.trim();
    if (tag.length > 22) { tag = tag.substring(0, 22); }
    return tag;
  }

  public static resolveDisambiguatedTitle(item: SniffedMediaItem, allItems: SniffedMediaItem[], indexInList: number): string {
    if (allItems.length <= 1) { return item.title; }
    let dupCount = 0;
    let dupOrdinal = 0;
    for (let i = 0; i < allItems.length; i++) {
      if (allItems[i].title === item.title) {
        dupCount++;
        if (allItems[i].normalizedKey === item.normalizedKey) { dupOrdinal = dupCount; }
      }
    }
    if (dupCount <= 1) { return item.title; }
    const res = MediaSniffer.formatResolution(item.width, item.height);
    if (res.length > 0) {
      let sameResCount = 0;
      for (let i = 0; i < allItems.length; i++) {
        if (allItems[i].title === item.title && MediaSniffer.formatResolution(allItems[i].width, allItems[i].height) === res) {
          sameResCount++;
        }
      }
      if (sameResCount === 1) { return `${item.title} · ${res}`; }
    }
    const leaf = MediaSniffer.extractUrlLeafTag(item.url);
    if (leaf.length >= 2 && leaf.toLowerCase() !== item.title.toLowerCase()) {
      let sameLeafCount = 0;
      for (let i = 0; i < allItems.length; i++) {
        if (allItems[i].title === item.title && MediaSniffer.extractUrlLeafTag(allItems[i].url) === leaf) {
          sameLeafCount++;
        }
      }
      if (sameLeafCount === 1) { return `${item.title} · ${leaf}`; }
    }
    const ord = dupOrdinal > 0 ? dupOrdinal : (indexInList + 1);
    return `${item.title} #${ord}`;
  }

  public static suggestFileName(item: SniffedMediaItem, disambiguateTag: string = ''): string {
    let ext = MediaSniffer.extractKnownMediaExt(item.url);
    if (ext.length === 0) {
      const m = item.mime.toLowerCase();
      if (m.includes('webm')) { ext = 'webm'; }
      else if (m.includes('mpeg')) { ext = 'mp3'; }
      else if (item.kind === 'audio') { ext = 'm4a'; }
      else { ext = 'mp4'; }
    }
    let base = (item.title || '').replace(/[<>:"/\\|?*\x00-\x1F]/g, '_').trim();
    if (base.length === 0) { return `molly_media_${Date.now()}.${ext}`; }
    const suffix = disambiguateTag ? disambiguateTag.replace(/[<>:"/\\|?*\x00-\x1F]/g, '_').trim() : '';
    const lowerBase = base.toLowerCase();
    if (lowerBase.endsWith(`.${ext}`)) {
      if (suffix.length === 0) { return base; }
      base = base.substring(0, base.length - ext.length - 1).trim();
    }
    const clipped = base.length > 72 ? base.substring(0, 72).trim() : base;
    return suffix.length > 0 ? `${clipped}_${suffix}.${ext}` : `${clipped}.${ext}`;
  }

  public static formatDuration(sec: number): string {
    if (!Number.isFinite(sec) || sec <= 0) { return ''; }
    const total = Math.floor(sec);
    const hrs = Math.floor(total / 3600);
    const mins = Math.floor((total % 3600) / 60);
    const secs = total % 60;
    const pad = (n: number): string => n < 10 ? `0${n}` : `${n}`;
    return hrs > 0 ? `${hrs}:${pad(mins)}:${pad(secs)}` : `${pad(mins)}:${pad(secs)}`;
  }

  public static formatSize(bytes: number): string {
    if (!Number.isFinite(bytes) || bytes <= 0) { return ''; }
    return formatBytes(bytes);
  }

  public static formatResolution(w: number, h: number): string {
    if (w <= 0 || h <= 0) { return ''; }
    const shortSide = Math.min(w, h);
    if (shortSide >= 2100) { return '4K'; }
    if (shortSide >= 1400) { return '2K'; }
    if (shortSide >= 1000) { return '1080p'; }
    if (shortSide >= 700) { return '720p'; }
    if (shortSide >= 460) { return '480p'; }
    return `${w}×${h}`;
  }

  public static formatMetaLine(item: SniffedMediaItem): string {
    const parts: string[] = [MediaSniffer.resolveFormatLabel(item.kind, item.url, item.mime)];
    const res = MediaSniffer.formatResolution(item.width, item.height);
    if (res.length > 0) { parts.push(res); }
    const dur = MediaSniffer.formatDuration(item.durationSec);
    if (dur.length > 0) { parts.push(dur); }
    if (!MediaSniffer.isStreamKind(item.kind)) {
      const sz = MediaSniffer.formatSize(item.sizeBytes);
      if (sz.length > 0) { parts.push(sz); }
    }
    return parts.join(' · ');
  }

  private static kindRank(k: MediaKind): number {
    if (k === 'hls') { return 5; }
    if (k === 'dash') { return 4; }
    if (k === 'video') { return 3; }
    if (k === 'audio') { return 2; }
    return 1;
  }

  private static itemPriority(item: SniffedMediaItem, variantSet?: Set<string>): number {
    let score = MediaSniffer.kindRank(item.kind) * 100;
    if (item.isDrmProtected) { score -= 500; }
    if (item.isMaster) { score += 120; }
    if (!item.isMaster && variantSet !== undefined && variantSet.has(item.normalizedKey)) { score -= 150; }
    if (item.audioOnly) { score -= 100; }
    if (item.via === 'api') { score -= 60; }
    if (item.width > 0 && item.height > 0) { score += Math.min(300, Math.round((item.width * item.height) / 10000)); }
    if (item.durationSec > 5) { score += 80; }
    if (item.sizeBytes > 1024 * 1024) { score += 50; }
    if (item.via === 'player') { score += 40; }
    return score;
  }

  private static abortProbesForTab(tabId: string): void {
    const set = MediaSniffer.tabProbeRequests.get(tabId);
    if (!set) { return; }
    MediaSniffer.tabProbeRequests.delete(tabId);
    set.forEach((req: http.HttpRequest) => {
      try { req.destroy(); } catch (_e) {}
    });
    set.clear();
  }

  public static resetTab(tabId: string, newPageUrl: string = ''): void {
    MediaSniffer.abortProbesForTab(tabId);
    MediaSniffer.clearProbedSizesForTab(tabId);
    MediaSniffer.tabMedia.delete(tabId);
    MediaSniffer.tabPageMeta.delete(tabId);
    MediaSniffer.tabVariantUrls.delete(tabId);
    MediaSniffer.tabAudioVariantUrls.delete(tabId);
    if (newPageUrl.length > 0) { MediaSniffer.tabPageUrl.set(tabId, newPageUrl); }
    else { MediaSniffer.tabPageUrl.delete(tabId); }
  }

  public static onSpaNavigation(tabId: string, newUrl: string, newTitle: string = ''): void {
    if (!MediaSniffer.enabled || tabId.length === 0) { return; }
    MediaSniffer.resetTab(tabId, newUrl);
    const cleanTitle = MediaSniffer.cleanValidPageTitle(newTitle);
    if (cleanTitle.length > 0) {
      MediaSniffer.tabPageMeta.set(tabId, { title: cleanTitle, poster: '' });
    }
  }

  public static onTopTitleChanged(tabId: string, title: string): boolean {
    if (!MediaSniffer.enabled || tabId.length === 0 || !title) { return false; }
    const clean = MediaSniffer.cleanValidPageTitle(title);
    if (clean.length === 0) { return false; }
    const prev = MediaSniffer.tabPageMeta.get(tabId);
    const metaChanged = !prev || prev.title !== clean;
    MediaSniffer.tabPageMeta.set(tabId, { title: clean, poster: prev ? prev.poster : '' });

    const bucket = MediaSniffer.tabMedia.get(tabId);
    if (!bucket || bucket.size === 0) { return metaChanged; }
    let changed = metaChanged;
    bucket.forEach((item: SniffedMediaItem) => {
      if (item.title !== clean) {
        item.title = clean;
        changed = true;
      }
    });
    return changed;
  }

  public static removeTab(tabId: string): void {
    MediaSniffer.resetTab(tabId);
  }

  private static isCollapsedVariant(item: SniffedMediaItem, variantSet: Set<string> | undefined, audioSet: Set<string> | undefined): boolean {
    if (item.isMaster) { return false; }
    if (variantSet !== undefined && variantSet.has(item.normalizedKey)) { return true; }
    if (audioSet !== undefined && audioSet.has(item.normalizedKey)) { return true; }
    return false;
  }

  private static extractSitePathAndQuery(url: string): [string, string, string] {
    const hashIdx = url.indexOf('#');
    const noHash = hashIdx >= 0 ? url.substring(0, hashIdx) : url;
    const filtered = MediaSniffer.filterQueryString(noHash, MediaSniffer.isVolatileMediaParam);
    const qIdx = filtered.indexOf('?');
    const clean = MediaSniffer.normalizeUrlOriginAndPath(qIdx >= 0 ? filtered.substring(0, qIdx) : filtered, true);
    const canonQuery = qIdx >= 0 ? MediaSniffer.canonicalizeQueryForDedupe(filtered.substring(qIdx + 1)) : '';
    const sep = clean.indexOf('://');
    if (sep <= 0) { return ['', '', '']; }
    const rest = clean.substring(sep + 3);
    const slash = rest.indexOf('/');
    if (slash <= 0) { return ['', '', '']; }
    const hp = MediaSniffer.splitHostAndPort(rest.substring(0, slash));
    const host = hp[0];
    const isIpHost = host.startsWith('[') || /^\d{1,3}(?:\.\d{1,3}){3}$/.test(host);
    const reg = isIpHost ? host : (AdBlockRuleEngine.extractRegistrableDomain(host) || host);
    const site = MediaSniffer.MULTI_TENANT_CDN_BASES.has(reg) ? host : reg;
    const path = rest.substring(slash).toLowerCase();
    return [site, path, canonQuery];
  }

  private static isGenericMasterLeaf(leafLower: string): boolean {
    return leafLower === 'index.m3u8' || leafLower === 'master.m3u8' || leafLower === 'playlist.m3u8' || leafLower === 'manifest.m3u8';
  }

  private static isLikelyVariantLeaf(leafLower: string): boolean {
    return /(?:^|[._-])(?:chunklist|mixed|variant|stream|video|audio|hd|sd|ld|\d{3,4}p|\d{3,5}k)/i.test(leafLower);
  }

  private static isLikelyVariantRelSubdir(relSubdir: string): boolean {
    return /^(?:\d{3,5}[pk]|hls|hd|sd|ld|video|audio|stream|chunklist|media|sub|variant)(?:\/|$)/i.test(relSubdir);
  }

  private static countDirSegments(dir: string): number {
    let count = 0;
    const parts = dir.split('/');
    for (let i = 0; i < parts.length; i++) {
      if (parts[i].length > 0) { count++; }
    }
    return count;
  }

  private static cloneItemWithRollup(base: SniffedMediaItem, extra: SniffedMediaItem): SniffedMediaItem {
    return {
      id: base.id,
      url: base.url,
      normalizedKey: base.normalizedKey,
      kind: base.kind,
      formatLabel: base.formatLabel,
      title: base.title,
      posterUrl: base.posterUrl.length > 0 ? base.posterUrl : extra.posterUrl,
      pageUrl: base.pageUrl,
      frameUrl: base.frameUrl,
      capturedReferer: base.capturedReferer,
      hasCapturedReferer: base.hasCapturedReferer,
      via: base.via,
      mime: base.mime,
      width: Math.max(base.width, extra.width),
      height: Math.max(base.height, extra.height),
      durationSec: Math.max(base.durationSec, extra.durationSec),
      sizeBytes: base.sizeBytes,
      isMaster: base.isMaster,
      audioOnly: base.audioOnly,
      isDrmProtected: base.isDrmProtected,
      firstSeenAt: base.firstSeenAt,
      lastSeenAt: base.lastSeenAt
    };
  }

  private static getVisibleItemsForTab(tabId: string, withRollupCopies: boolean): SniffedMediaItem[] {
    if (!MediaSniffer.enabled || tabId.length === 0) { return []; }
    const bucket = MediaSniffer.tabMedia.get(tabId);
    if (!bucket || bucket.size === 0) { return []; }
    const variants = MediaSniffer.tabVariantUrls.get(tabId);
    const audioVariants = MediaSniffer.tabAudioVariantUrls.get(tabId);
    let hasMaster = false;
    const hlsEntries: Array<[string, string, string, string, number, SniffedMediaItem]> = [];
    bucket.forEach((item: SniffedMediaItem) => {
      if (item.isMaster) { hasMaster = true; }
      if (item.kind === 'hls' && !item.isDrmProtected) {
        const spq = MediaSniffer.extractSitePathAndQuery(item.url);
        if (spq[0].length > 0 && spq[1].length > 1) {
          const lastSlash = spq[1].lastIndexOf('/');
          if (lastSlash > 0) {
            const dir = spq[1].substring(0, lastSlash + 1);
            const leaf = spq[1].substring(lastSlash + 1);
            const dirSegs = MediaSniffer.countDirSegments(dir);
            if (dirSegs >= 1) {
              hlsEntries.push([spq[0], dir, leaf, spq[2], dirSegs, item]);
            }
          }
        }
      }
    });

    // Sort outermost directory first (master manifests first on ties) so 3-level chains always roll up to the root
    if (hlsEntries.length >= 2) {
      hlsEntries.sort((a, b) => {
        if (a[1].length !== b[1].length) { return a[1].length - b[1].length; }
        const am = a[5].isMaster ? 0 : 1;
        const bm = b[5].isMaster ? 0 : 1;
        return am - bm;
      });
    }

    const collapsedKeys: Set<string> = new Set<string>();
    const rolledUpByParentKey: Map<string, SniffedMediaItem> = new Map<string, SniffedMediaItem>();
    if (hlsEntries.length >= 2) {
      for (let i = 0; i < hlsEntries.length; i++) {
        const childSite = hlsEntries[i][0];
        const childDir = hlsEntries[i][1];
        const childLeaf = hlsEntries[i][2];
        const childQuery = hlsEntries[i][3];
        const childItem = hlsEntries[i][5];
        if (childItem.isMaster) { continue; }
        for (let j = 0; j < hlsEntries.length; j++) {
          if (i === j) { continue; }
          const parentSite = hlsEntries[j][0];
          const parentDir = hlsEntries[j][1];
          const parentLeaf = hlsEntries[j][2];
          const parentQuery = hlsEntries[j][3];
          const parentDirSegs = hlsEntries[j][4];
          const parentItem = hlsEntries[j][5];
          if (collapsedKeys.has(parentItem.normalizedKey)) { continue; }
          if (childSite !== parentSite || childQuery !== parentQuery) { continue; }
          if (parentItem.audioOnly) { continue; }
          const parentLooksMaster = parentItem.isMaster || MediaSniffer.isGenericMasterLeaf(parentLeaf);
          if (!parentLooksMaster) { continue; }
          const isStrictSubdir = childDir.length > parentDir.length && childDir.startsWith(parentDir) &&
            (parentDirSegs >= 2 || MediaSniffer.isLikelyVariantRelSubdir(childDir.substring(parentDir.length)));
          const isSameDirSubVariant = childDir === parentDir &&
            !MediaSniffer.isGenericMasterLeaf(childLeaf) &&
            MediaSniffer.isLikelyVariantLeaf(childLeaf);
          if (isStrictSubdir || isSameDirSubVariant) {
            collapsedKeys.add(childItem.normalizedKey);
            if (withRollupCopies) {
              const cur = rolledUpByParentKey.get(parentItem.normalizedKey) ?? parentItem;
              rolledUpByParentKey.set(parentItem.normalizedKey, MediaSniffer.cloneItemWithRollup(cur, childItem));
            }
            break;
          }
        }
      }
    }

    const out: SniffedMediaItem[] = [];
    bucket.forEach((item: SniffedMediaItem) => {
      if (hasMaster && MediaSniffer.isCollapsedVariant(item, variants, audioVariants)) { return; }
      if (collapsedKeys.has(item.normalizedKey)) { return; }
      const merged = withRollupCopies ? rolledUpByParentKey.get(item.normalizedKey) : undefined;
      out.push(merged !== undefined ? merged : item);
    });
    return out;
  }

  public static getCountForTab(tabId: string): number {
    return MediaSniffer.getVisibleItemsForTab(tabId, false).length;
  }

  public static getItemsForTab(tabId: string): SniffedMediaItem[] {
    const out = MediaSniffer.getVisibleItemsForTab(tabId, true);
    if (out.length <= 1) { return out; }
    const variants = MediaSniffer.tabVariantUrls.get(tabId);
    out.sort((a: SniffedMediaItem, b: SniffedMediaItem) => {
      const diff = MediaSniffer.itemPriority(b, variants) - MediaSniffer.itemPriority(a, variants);
      return diff !== 0 ? diff : (b.lastSeenAt - a.lastSeenAt);
    });
    return out;
  }

  public static extractRefererFromHeaders(headers: Array<Header> | undefined): string {
    if (!headers || headers.length === 0) { return ''; }
    for (let i = 0; i < headers.length; i++) {
      const h = headers[i];
      if (h && h.headerKey && h.headerKey.toLowerCase() === 'referer') {
        return h.headerValue ? h.headerValue.trim() : '';
      }
    }
    return '';
  }

  // Zero-allocation fast path called from Web.onInterceptRequest (covers cross-origin iframes).
  public static captureNativeRequest(
    tabId: string,
    requestUrl: string,
    pageUrl: string,
    pageTitle: string,
    requestHeaders?: Array<Header>
  ): boolean {
    if (!MediaSniffer.enabled || requestUrl.length < 12) { return false; }
    const kind = MediaSniffer.detectKindFromUrl(requestUrl);
    if (kind === '') { return false; }
    const hasHeaders = requestHeaders !== undefined;
    const capturedRef = hasHeaders ? MediaSniffer.extractRefererFromHeaders(requestHeaders) : '';
    return MediaSniffer.recordCandidate(
      tabId, requestUrl, kind, '', 'native', pageUrl, pageTitle, '', 0, 0, 0, 0, false, capturedRef, hasHeaders
    );
  }

  private static applyTopMeta(tabId: string, title: string, poster: string): boolean {
    const cleanTitle = (title && !MediaSniffer.isGenericPlayerTitle(title)) ? title.trim() : '';
    const cleanPoster = (poster && UrlHelper.isHttpUrl(poster)) ? poster.trim() : '';
    if (cleanTitle.length === 0 && cleanPoster.length === 0) { return false; }
    const prev = MediaSniffer.tabPageMeta.get(tabId);
    const nextMeta: TabPageMeta = {
      title: cleanTitle.length > 0 ? cleanTitle : (prev ? prev.title : ''),
      poster: cleanPoster.length > 0 ? cleanPoster : (prev ? prev.poster : '')
    };
    MediaSniffer.tabPageMeta.set(tabId, nextMeta);

    const bucket = MediaSniffer.tabMedia.get(tabId);
    if (!bucket || bucket.size === 0) { return false; }
    let changed = false;
    bucket.forEach((item: SniffedMediaItem) => {
      if (nextMeta.title.length > 0 && item.title !== nextMeta.title) {
        item.title = nextMeta.title;
        changed = true;
      }
      if (nextMeta.poster.length > 0 && item.posterUrl.length === 0) {
        item.posterUrl = nextMeta.poster;
        changed = true;
      }
    });
    return changed;
  }

  private static applyMseMeta(tabId: string, frameUrl: string, width: number, height: number, duration: number, poster: string): boolean {
    const bucket = MediaSniffer.tabMedia.get(tabId);
    if (!bucket || bucket.size === 0) { return false; }
    const streamItems: SniffedMediaItem[] = [];
    const sameFrameItems: SniffedMediaItem[] = [];
    bucket.forEach((item: SniffedMediaItem) => {
      if (MediaSniffer.isStreamKind(item.kind)) {
        streamItems.push(item);
        const matchFrame = frameUrl.length > 0 ? item.frameUrl === frameUrl : item.frameUrl.length === 0;
        if (matchFrame) { sameFrameItems.push(item); }
      }
    });
    const targets = sameFrameItems.length > 0 ? sameFrameItems : streamItems;
    if (targets.length === 0) { return false; }
    let changed = false;
    for (let i = 0; i < targets.length; i++) {
      const it = targets[i];
      if (width > it.width) { it.width = width; changed = true; }
      if (height > it.height) { it.height = height; changed = true; }
      if (duration > it.durationSec && Math.abs(duration - it.durationSec) >= 1) { it.durationSec = duration; changed = true; }
      if (poster.length > 0 && it.posterUrl.length === 0) { it.posterUrl = poster; changed = true; }
    }
    return changed;
  }

  private static recordVariantUrls(tabId: string, variants: string[], audioOnlyVariants: boolean = false): void {
    if (!variants || variants.length === 0) { return; }
    let set = MediaSniffer.tabVariantUrls.get(tabId);
    if (!set) {
      set = new Set<string>();
      MediaSniffer.tabVariantUrls.set(tabId, set);
    }
    let audioSet = MediaSniffer.tabAudioVariantUrls.get(tabId);
    if (audioOnlyVariants && !audioSet) {
      audioSet = new Set<string>();
      MediaSniffer.tabAudioVariantUrls.set(tabId, audioSet);
    }
    const bucket = MediaSniffer.tabMedia.get(tabId);
    for (let i = 0; i < variants.length; i++) {
      const normV = MediaSniffer.buildDedupeKey(variants[i]);
      if (normV.length > 0) {
        set.add(normV);
        if (audioOnlyVariants && audioSet) {
          audioSet.add(normV);
          const existing = bucket?.get(normV);
          if (existing) { existing.audioOnly = true; }
        }
      }
    }
  }

  public static ingestBridgePayload(tabId: string, payloadJson: string, fallbackPageUrl: string, fallbackTitle: string): boolean {
    if (!MediaSniffer.enabled || !payloadJson || payloadJson.length === 0) { return false; }
    let parsed: RawMediaReport | null = null;
    try { parsed = JSON.parse(payloadJson) as RawMediaReport; } catch (_e) { return false; }
    if (parsed === null) { return false; }
    if (parsed.kind === '__meta') {
      const mt = typeof parsed.title === 'string' ? parsed.title : '';
      const mp = typeof parsed.poster === 'string' ? parsed.poster : '';
      return MediaSniffer.applyTopMeta(tabId, mt, mp);
    }
    if (parsed.kind === '__mse_meta') {
      const inFrameMse = parsed.inFrame === true;
      const fUrl = (inFrameMse && typeof parsed.pageUrl === 'string' && UrlHelper.isHttpUrl(parsed.pageUrl)) ? parsed.pageUrl : '';
      const mw = typeof parsed.width === 'number' && parsed.width > 0 ? Math.round(parsed.width) : 0;
      const mh = typeof parsed.height === 'number' && parsed.height > 0 ? Math.round(parsed.height) : 0;
      const md = typeof parsed.duration === 'number' && Number.isFinite(parsed.duration) && parsed.duration > 0 ? parsed.duration : 0;
      const mp = (typeof parsed.poster === 'string' && UrlHelper.isHttpUrl(parsed.poster)) ? parsed.poster : '';
      return MediaSniffer.applyMseMeta(tabId, fUrl, mw, mh, md, mp);
    }
    if (typeof parsed.url !== 'string' || parsed.url.length < 10) { return false; }
    const url = parsed.url;
    const mime = typeof parsed.mime === 'string' ? parsed.mime : '';
    const via = typeof parsed.via === 'string' && parsed.via.length > 0 ? parsed.via : 'dom';
    const inFrame = parsed.inFrame === true;
    const rawKind = typeof parsed.kind === 'string' ? parsed.kind : '';
    let kind: MediaKind | '' = '';
    if (rawKind === 'hls' || rawKind === 'dash' || rawKind === 'video' || rawKind === 'audio' || rawKind === 'probe') {
      kind = rawKind;
    }
    if (kind === '' || kind === 'probe') {
      const byMime = MediaSniffer.detectKindFromMime(mime);
      const byUrl = MediaSniffer.detectKindFromUrl(url);
      if (byMime !== '') { kind = byMime; }
      else if (byUrl !== '') { kind = byUrl; }
    }
    if (kind === '') { return false; }
    const topMeta = MediaSniffer.tabPageMeta.get(tabId);
    const parsedPageUrl = (typeof parsed.pageUrl === 'string' && UrlHelper.isHttpUrl(parsed.pageUrl)) ? parsed.pageUrl : '';
    const frameUrl = inFrame ? parsedPageUrl : '';
    const pageUrl = (!inFrame && parsedPageUrl.length > 0) ? parsedPageUrl : fallbackPageUrl;
    const reportedTitle = typeof parsed.title === 'string' ? parsed.title.trim() : '';
    // Never let a cross-origin iframe's generic title (e.g. "正在播放") override the top-frame page title!
    let title = fallbackTitle;
    if (topMeta && topMeta.title.length > 0) {
      title = topMeta.title;
    } else if (!inFrame && reportedTitle.length > 0 && !MediaSniffer.isGenericPlayerTitle(reportedTitle)) {
      title = reportedTitle;
    }
    const reportedPoster = (typeof parsed.poster === 'string' && UrlHelper.isHttpUrl(parsed.poster)) ? parsed.poster : '';
    const poster = reportedPoster.length > 0 ? reportedPoster : (topMeta ? topMeta.poster : '');
    const width = typeof parsed.width === 'number' && parsed.width > 0 ? Math.round(parsed.width) : 0;
    const height = typeof parsed.height === 'number' && parsed.height > 0 ? Math.round(parsed.height) : 0;
    const duration = typeof parsed.duration === 'number' && Number.isFinite(parsed.duration) && parsed.duration > 0 ? parsed.duration : 0;
    const size = typeof parsed.size === 'number' && parsed.size > 0 ? Math.round(parsed.size) : 0;
    const drm = parsed.drm === true;
    const isMaster = parsed.isMaster === true;
    const audioOnly = parsed.audioOnly === true;
    if (Array.isArray(parsed.variants) && parsed.variants.length > 0) {
      MediaSniffer.recordVariantUrls(tabId, parsed.variants, false);
    }
    if (Array.isArray(parsed.audioVariants) && parsed.audioVariants.length > 0) {
      MediaSniffer.recordVariantUrls(tabId, parsed.audioVariants, true);
    }
    return MediaSniffer.recordCandidate(
      tabId, url, kind, mime, via, pageUrl, title, poster, width, height, duration, size, drm, '', false,
      frameUrl, isMaster, audioOnly
    );
  }

  public static recordCandidate(
    tabId: string,
    url: string,
    kind: MediaKind,
    mime: string,
    via: string,
    pageUrl: string,
    pageTitle: string,
    posterUrl: string,
    width: number,
    height: number,
    durationSec: number,
    sizeBytes: number,
    drmHint: boolean,
    capturedReferer: string = '',
    hasCapturedReferer: boolean = false,
    frameUrl: string = '',
    isMaster: boolean = false,
    audioOnly: boolean = false
  ): boolean {
    if (!MediaSniffer.enabled || tabId.length === 0) { return false; }
    if (MediaSniffer.isIgnoredUrl(url, kind)) { return false; }
    const normKey = MediaSniffer.buildDedupeKey(url);
    if (normKey.length === 0) { return false; }
    // Strip only range query params from the playable URL so signed auth/token params remain intact
    const hashIdx = url.indexOf('#');
    const noHash = hashIdx >= 0 ? url.substring(0, hashIdx) : url;
    const effectiveUrl = MediaSniffer.hasRangeQueryParams(noHash)
      ? MediaSniffer.filterQueryString(noHash, MediaSniffer.isRangeParam)
      : url;

    let bucket = MediaSniffer.tabMedia.get(tabId);
    if (!bucket) {
      bucket = new Map<string, SniffedMediaItem>();
      MediaSniffer.tabMedia.set(tabId, bucket);
    }
    const now = Date.now();
    const isDrm = drmHint || MediaSniffer.detectDrmFromUrl(effectiveUrl);
    const topMeta = MediaSniffer.tabPageMeta.get(tabId);
    const effectiveTitleInput = (topMeta && topMeta.title.length > 0) ? topMeta.title : pageTitle;
    const effectivePoster = posterUrl.length > 0 ? posterUrl : (topMeta ? topMeta.poster : '');
    const resolvedTitle = MediaSniffer.extractDisplayTitle(effectiveTitleInput, effectiveUrl, kind);
    const audioVariantSet = MediaSniffer.tabAudioVariantUrls.get(tabId);
    const resolvedAudioOnly = audioOnly || (audioVariantSet !== undefined && audioVariantSet.has(normKey));
    const existing = bucket.get(normKey);
    if (existing) {
      const upgradedKind: MediaKind = MediaSniffer.kindRank(kind) > MediaSniffer.kindRank(existing.kind) ? kind : existing.kind;
      const mergedMime = mime.length > 0 ? mime : existing.mime;
      const nextPoster = (effectivePoster.length > 0 && existing.posterUrl.length === 0) ? effectivePoster : existing.posterUrl;
      const nextTitle = (topMeta && topMeta.title.length > 0)
        ? topMeta.title
        : ((MediaSniffer.isGenericPlayerTitle(existing.title) && !MediaSniffer.isGenericPlayerTitle(resolvedTitle)) ? resolvedTitle : existing.title);
      const nextWidth = width > existing.width ? width : existing.width;
      const nextHeight = height > existing.height ? height : existing.height;
      const nextDuration = durationSec > existing.durationSec ? durationSec : existing.durationSec;
      const nextSize = sizeBytes > existing.sizeBytes ? sizeBytes : existing.sizeBytes;
      const nextDrm = existing.isDrmProtected || isDrm;
      const nextMaster = existing.isMaster || isMaster;
      const nextAudioOnly = existing.audioOnly || resolvedAudioOnly;
      const nextFrameUrl = existing.frameUrl.length > 0 ? existing.frameUrl : frameUrl;
      const nextHasRef = existing.hasCapturedReferer || hasCapturedReferer;
      const nextRef = hasCapturedReferer ? capturedReferer : existing.capturedReferer;
      const shouldKeepExistingUrl = existing.url.toLowerCase().startsWith('https://') &&
        effectiveUrl.toLowerCase().startsWith('http://') && via === 'api';
      const nextUrl = shouldKeepExistingUrl ? existing.url : effectiveUrl;
      const changed = nextUrl !== existing.url || upgradedKind !== existing.kind || mergedMime !== existing.mime ||
        nextPoster !== existing.posterUrl || nextTitle !== existing.title ||
        nextWidth !== existing.width || nextHeight !== existing.height ||
        Math.abs(nextDuration - existing.durationSec) >= 1 || nextSize !== existing.sizeBytes ||
        nextDrm !== existing.isDrmProtected || nextMaster !== existing.isMaster ||
        nextAudioOnly !== existing.audioOnly || nextFrameUrl !== existing.frameUrl;
      existing.url = nextUrl;
      existing.kind = upgradedKind;
      existing.mime = mergedMime;
      existing.formatLabel = MediaSniffer.resolveFormatLabel(upgradedKind, existing.url, mergedMime);
      existing.posterUrl = nextPoster;
      existing.title = nextTitle;
      existing.width = nextWidth;
      existing.height = nextHeight;
      existing.durationSec = nextDuration;
      existing.sizeBytes = nextSize;
      existing.isDrmProtected = nextDrm;
      existing.isMaster = nextMaster;
      existing.audioOnly = nextAudioOnly;
      existing.frameUrl = nextFrameUrl;
      existing.hasCapturedReferer = nextHasRef;
      existing.capturedReferer = nextRef;
      if (via === 'player') { existing.via = 'player'; }
      existing.lastSeenAt = now;
      return changed;
    }

    if (bucket.size >= MAX_ITEMS_PER_TAB) {
      let oldestKey = '';
      let oldestTime = Number.MAX_SAFE_INTEGER;
      bucket.forEach((v: SniffedMediaItem, k: string) => {
        if (v.lastSeenAt < oldestTime) { oldestTime = v.lastSeenAt; oldestKey = k; }
      });
      if (oldestKey.length > 0) {
        bucket.delete(oldestKey);
        MediaSniffer.probedSizeKeys.delete(MediaSniffer.buildProbeSizeKey(tabId, oldestKey));
      }
    }

    const item: SniffedMediaItem = {
      id: `media_${now}_${bucket.size}`,
      url: effectiveUrl,
      normalizedKey: normKey,
      kind: kind,
      formatLabel: MediaSniffer.resolveFormatLabel(kind, effectiveUrl, mime),
      title: resolvedTitle,
      posterUrl: effectivePoster,
      pageUrl: pageUrl || (MediaSniffer.tabPageUrl.get(tabId) ?? ''),
      frameUrl: frameUrl,
      capturedReferer: capturedReferer,
      hasCapturedReferer: hasCapturedReferer,
      via: via,
      mime: mime,
      width: width,
      height: height,
      durationSec: durationSec,
      sizeBytes: sizeBytes,
      isMaster: isMaster,
      audioOnly: resolvedAudioOnly,
      isDrmProtected: isDrm,
      firstSeenAt: now,
      lastSeenAt: now
    };
    bucket.set(normKey, item);
    return true;
  }

  public static extractOrigin(url: string): string {
    return UrlHelper.extractOrigin(url);
  }

  private static makeHeaders(userAgent: string, cookie: string, referer: string): Record<string, string> {
    const h: Record<string, string> = {};
    if (userAgent.length > 0) { h['User-Agent'] = userAgent; }
    if (cookie.length > 0) { h['Cookie'] = cookie; }
    if (referer.length > 0) { h['Referer'] = referer; }
    return h;
  }

  // Ordered, deduplicated header cascade with privacy-preserving Cookie policy:
  // 1) Exact Referer captured from Blink's own request (including explicit empty/no-referrer)
  // 2) No Referer (passes CDNs that reject third-party Referers with 403/404)
  // 3) Cross-origin iframe origin (Chromium strict-origin-when-cross-origin)
  // 4) Full iframe URL
  // 5) Top-level page origin & full pageUrl
  // 6) Media's own origin fallback
  // Cookie policy: early attempts omit Cookie to prevent cross-origin 302 Cookie leaks;
  // if fetchCookieSync returns a non-empty Cookie, append a Cookie-bearing round after cookieless attempts.
  public static buildPlaybackHeaderCandidates(
    item: SniffedMediaItem,
    fallbackPageUrl: string,
    userAgent: string,
    isIncognito: boolean
  ): Array<Record<string, string>> {
    let cookie = '';
    try {
      const c = webview.WebCookieManager.fetchCookieSync(item.url, isIncognito);
      if (c && c.length > 0) { cookie = c; }
    } catch (_e) {}

    const referers: string[] = [];
    const seen: Set<string> = new Set<string>();
    const pushRef = (r: string): void => {
      if (!seen.has(r)) { seen.add(r); referers.push(r); }
    };

    if (item.hasCapturedReferer) { pushRef(item.capturedReferer); }
    pushRef('');
    if (item.frameUrl && UrlHelper.isHttpUrl(item.frameUrl)) {
      const frameOrigin = UrlHelper.extractOrigin(item.frameUrl);
      if (frameOrigin.length > 0) { pushRef(frameOrigin); }
      pushRef(item.frameUrl);
    }
    const pageRef = (item.pageUrl && UrlHelper.isHttpUrl(item.pageUrl)) ? item.pageUrl :
      ((fallbackPageUrl && UrlHelper.isHttpUrl(fallbackPageUrl)) ? fallbackPageUrl : '');
    if (pageRef.length > 0) {
      const pageOrigin = UrlHelper.extractOrigin(pageRef);
      if (pageOrigin.length > 0) { pushRef(pageOrigin); }
      pushRef(pageRef);
    }
    const mediaOrigin = UrlHelper.extractOrigin(item.url);
    if (mediaOrigin.length > 0) { pushRef(mediaOrigin); }

    const out: Array<Record<string, string>> = [];
    for (let i = 0; i < referers.length; i++) {
      out.push(MediaSniffer.makeHeaders(userAgent, '', referers[i]));
    }
    if (cookie.length > 0) {
      const cookieRef = item.hasCapturedReferer ? item.capturedReferer : (pageRef.length > 0 ? pageRef : '');
      out.push(MediaSniffer.makeHeaders(userAgent, cookie, cookieRef));
      if (item.hasCapturedReferer && pageRef.length > 0 && item.capturedReferer !== pageRef) {
        out.push(MediaSniffer.makeHeaders(userAgent, cookie, pageRef));
      }
    }
    return out;
  }

  public static buildProbeSizeKey(tabId: string, normalizedKey: string): string {
    return `${tabId}|${normalizedKey}`;
  }

  public static hasProbedSize(tabId: string, normalizedKey: string): boolean {
    if (!tabId || tabId.length === 0 || !normalizedKey || normalizedKey.length === 0) { return false; }
    return MediaSniffer.probedSizeKeys.has(MediaSniffer.buildProbeSizeKey(tabId, normalizedKey));
  }

  public static clearProbedSizesForTab(tabId: string): void {
    if (!tabId || tabId.length === 0) { return; }
    const prefix = `${tabId}|`;
    const toDelete: string[] = [];
    MediaSniffer.probedSizeKeys.forEach((k: string) => {
      if (k.startsWith(prefix)) { toDelete.push(k); }
    });
    for (let i = 0; i < toDelete.length; i++) {
      MediaSniffer.probedSizeKeys.delete(toDelete[i]);
    }
  }

  public static probeDirectMediaSize(
    tabId: string,
    item: SniffedMediaItem,
    fallbackPageUrl: string,
    userAgent: string,
    isIncognito: boolean,
    onUpdated: () => void
  ): void {
    if (!MediaSniffer.enabled || item.sizeBytes > 0 || !MediaSniffer.isDirectDownloadable(item)) { return; }
    const probeKey = MediaSniffer.buildProbeSizeKey(tabId, item.normalizedKey);
    if (MediaSniffer.probedSizeKeys.has(probeKey)) { return; }
    MediaSniffer.probedSizeKeys.add(probeKey);

    const candidates = MediaSniffer.buildPlaybackHeaderCandidates(item, fallbackPageUrl, userAgent, isIncognito);
    const maxAttempts = Math.min(3, candidates.length);
    const registerReq = (req: http.HttpRequest): void => {
      let set = MediaSniffer.tabProbeRequests.get(tabId);
      if (!set) {
        set = new Set<http.HttpRequest>();
        MediaSniffer.tabProbeRequests.set(tabId, set);
      }
      set.add(req);
    };
    const unregisterReq = (req: http.HttpRequest): void => {
      const set = MediaSniffer.tabProbeRequests.get(tabId);
      if (set) {
        set.delete(req);
        if (set.size === 0) { MediaSniffer.tabProbeRequests.delete(tabId); }
      }
      try { req.destroy(); } catch (_e) {}
    };
    const tryIdx = (idx: number): void => {
      if (idx >= maxAttempts || !MediaSniffer.enabled || !MediaSniffer.probedSizeKeys.has(probeKey)) {
        return;
      }
      const req = http.createHttp();
      registerReq(req);
      req.request(item.url, {
        method: http.RequestMethod.HEAD,
        header: candidates[idx],
        connectTimeout: 3000,
        readTimeout: 3000
      }).then((resp: http.HttpResponse) => {
        const code = resp.responseCode;
        let len = 0;
        if (code >= 200 && code < 400 && resp.header) {
          const hdrObj = resp.header as Record<string, Object>;
          const keys = Object.keys(hdrObj);
          for (let k = 0; k < keys.length; k++) {
            if (keys[k].toLowerCase() === 'content-length') {
              const parsed = parseInt(String(hdrObj[keys[k]]), 10);
              if (!isNaN(parsed) && parsed > 0) { len = parsed; }
              break;
            }
          }
        }
        unregisterReq(req);
        if (!MediaSniffer.enabled || !MediaSniffer.probedSizeKeys.has(probeKey)) {
          return;
        }
        if (len > 0) {
          const bucket = MediaSniffer.tabMedia.get(tabId);
          const cur = bucket?.get(item.normalizedKey);
          if (cur && cur.sizeBytes === 0) {
            cur.sizeBytes = len;
            onUpdated();
          }
        } else if (code === 403 || code === 404) {
          tryIdx(idx + 1);
        }
      }).catch(() => {
        unregisterReq(req);
      });
    };
    tryIdx(0);
  }
}
