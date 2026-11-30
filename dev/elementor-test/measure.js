// node kkew-measure.js <url> <outdir> <width> [label]
const { spawn } = require('child_process'); const fs=require('fs'); const os=require('os'); const path=require('path');
const [url,out,w,label]=process.argv.slice(2); const W=+w; const sleep=ms=>new Promise(r=>setTimeout(r,ms));
(async()=>{ fs.mkdirSync(out,{recursive:true}); const port=9800+Math.floor(Math.random()*190); const prof=fs.mkdtempSync(path.join(os.tmpdir(),'mm-'));
const p=spawn('/usr/bin/google-chrome',['--headless=new','--no-sandbox','--hide-scrollbars',`--window-size=${W},900`,`--remote-debugging-port=${port}`,`--user-data-dir=${prof}`,'about:blank'],{stdio:'ignore'});
let t; for(let i=0;i<40&&!t;i++){await sleep(250);try{t=(await (await fetch(`http://127.0.0.1:${port}/json/list`)).json()).find(x=>x.type==='page')}catch(e){}}
const ws=new WebSocket(t.webSocketDebuggerUrl); await new Promise(r=>ws.onopen=r); let n=0; const pend={}; const errs=[];
ws.onmessage=m=>{const d=JSON.parse(m.data); if(d.id&&pend[d.id]){pend[d.id](d);delete pend[d.id];} if(d.method==='Runtime.exceptionThrown')errs.push(d.params.exceptionDetails.exception?.description||d.params.exceptionDetails.text); if(d.method==='Log.entryAdded'&&d.params.entry.level==='error')errs.push(d.params.entry.text+' '+(d.params.entry.url||''));};
const send=(method,params={})=>new Promise(r=>{const id=++n;pend[id]=r;ws.send(JSON.stringify({id,method,params}))});
await send('Page.enable'); await send('Runtime.enable'); await send('Log.enable');
await send('Emulation.setDeviceMetricsOverride',{width:W,height:900,deviceScaleFactor:1,mobile:W<500});
if(W<500) await send('Emulation.setTouchEmulationEnabled',{enabled:true,maxTouchPoints:5});
await send('Page.navigate',{url}); await sleep(4500);
const js = `(()=>{const vw=document.documentElement.clientWidth; const res={vw, docW:document.documentElement.scrollWidth, cases:[]};
for(const c of document.querySelectorAll('.kkew-case')){const wid=c.querySelector('.elementor-widget'); const r=wid.getBoundingClientRect(); const o={name:c.dataset.case, w:Math.round(r.width), h:Math.round(r.height), issues:[]};
 if(r.height<4) o.issues.push('EMPTY (height '+Math.round(r.height)+')');
 const seen=new Set();
 for(const el of wid.querySelectorAll('*')){const cs=getComputedStyle(el); if(cs.display==='none'||cs.visibility==='hidden') continue; const b=el.getBoundingClientRect(); if(!b.width&&!b.height) continue;
  // ancestors clip?
  let clipped=false; for(let a=el.parentElement;a&&a!==wid.parentElement;a=a.parentElement){const s=getComputedStyle(a); if(s.overflowX!=='visible'||s.overflow!=='visible'){clipped=true;break;}}
  const tag=el.tagName.toLowerCase()+(el.className&&typeof el.className==='string'?'.'+el.className.trim().split(/\\s+/).slice(0,2).join('.'):'');
  if(!clipped && (b.right>vw+1 || b.left< -1)) {const k='overflow '+tag; if(!seen.has(k)){seen.add(k); o.issues.push(k+' L'+Math.round(b.left)+' R'+Math.round(b.right)+' vw'+vw);} }
  if(!clipped && b.right>r.right+2 && b.width>4){const k='out-of-widget '+tag; if(!seen.has(k)){seen.add(k); o.issues.push(k+' by '+Math.round(b.right-r.right)+'px');}}
  const inter=el.matches('a,button,input:not([type=hidden]),select,textarea,[role=button],label.radio');
  const pa=getComputedStyle(el,'::after'); const pw=pa.content&&pa.content!=='none'&&pa.position==='absolute'?parseFloat(pa.width)||0:0, ph=pw?parseFloat(pa.height)||0:0; if(inter && b.width>0 && (Math.max(b.height,ph)<${W<500?40:32}||Math.max(b.width,pw)<${W<500?40:28}) && cs.position!=='absolute'){const k='small-target '+tag; if(!seen.has(k)){seen.add(k); o.issues.push(k+' '+Math.round(b.width)+'x'+Math.round(b.height));}}
  if(el.childNodes.length&&[...el.childNodes].some(x=>x.nodeType===3&&x.textContent.trim())){const fs=parseFloat(cs.fontSize); if(fs<12){const k='tiny-text '+tag; if(!seen.has(k)){seen.add(k); o.issues.push(k+' '+fs+'px');}}
   if(el.scrollWidth>el.clientWidth+1 && cs.overflow==='hidden' && cs.textOverflow!=='ellipsis' && cs.webkitLineClamp==='none'){const k='cut-text '+tag; if(!seen.has(k)){seen.add(k); o.issues.push(k);}}}
  if(el.tagName==='IMG' && el.complete && el.naturalWidth===0){o.issues.push('broken-img '+el.src.slice(-40));}
 }
 res.cases.push(o);}
return JSON.stringify(res);})()`;
const r=await send('Runtime.evaluate',{expression:js,returnByValue:true});
const res=JSON.parse(r.result.result.value); res.errors=errs;
const m=await send('Page.getLayoutMetrics'); const H=Math.min(Math.ceil(m.result.cssContentSize.height), 16000);
await send('Emulation.setDeviceMetricsOverride',{width:W,height:H,deviceScaleFactor:1,mobile:W<500}); await sleep(800);
const s=await send('Page.captureScreenshot',{format:'png',captureBeyondViewport:true}); fs.writeFileSync(path.join(out,(label||'shot')+'-'+W+'.png'),Buffer.from(s.result.data,'base64'));
fs.writeFileSync(path.join(out,(label||'shot')+'-'+W+'.json'),JSON.stringify(res,null,1)); console.log(JSON.stringify(res));
ws.close(); p.kill(); process.exit(0);})();
