// Reproducible, opt-in browser audit. The test server keeps real saved assets
// and the configured feed endpoint; optional third-party weather/maps are
// blocked in both runs so provider availability cannot masquerade as UI work.
import { chromium } from '@playwright/test';
import fs from 'node:fs/promises';
import path from 'node:path';
const url=process.env.PERF_URL||'http://127.0.0.1:5271/';
const out=process.env.PERF_OUT||'/tmp/quantlay-perf-baseline';
const runs=Number(process.env.PERF_RUNS||30),coldRuns=Number(process.env.PERF_COLD_RUNS||3);
await fs.mkdir(out,{recursive:true});
const capture=process.env.PERF_CAPTURE==='true';
let cdp;
const browser=await chromium.launch({headless:true});
const receipt={url,browser:browser.version(),viewport:{width:1356,height:1000},deviceScaleFactor:1,runs,coldRuns,startedAt:new Date().toISOString(),flows:[],requests:[],errors:[],environment:{renderer:'headless Chromium; browser GPU support recorded separately',serverCache:'existing static test server reads local files; OS cache not flushed',browserCache:'new context for cold; existing context for warm, server Cache-Control preserved',optionalProviders:'weather and map tile requests blocked consistently'}};
const sys=await browser.newBrowserCDPSession();
const gpu=await sys.send('SystemInfo.getInfo');
receipt.environment.gpu={devices:gpu.gpu.devices,featureStatus:gpu.gpu.featureStatus};
await sys.detach();
const button=(p,n)=>p.getByRole('button',{name:n,exact:true});
async function setup(context){
 await context.addInitScript(()=>{
  localStorage.setItem('quantlay.brandImprinted.v1','yes');localStorage.setItem('quantlay.appearance.v1','dark');
  localStorage.setItem('quantlay.introduction.v1',JSON.stringify({version:1,status:'completed',step:3}));
  window.__audit={frames:[],longTasks:[],last:0};
  new PerformanceObserver(list=>window.__audit.longTasks.push(...list.getEntries().map(e=>({start:e.startTime,duration:e.duration})))).observe({type:'longtask',buffered:true});
  const frame=t=>{const a=window.__audit;if(a.last)a.frames.push({start:a.last,duration:t-a.last});a.last=t;requestAnimationFrame(frame);};requestAnimationFrame(frame);
 });
 await context.route(/https:\/\/(api\.open-meteo\.com|[^/]*tile\.openstreetmap\.org)\//,r=>r.abort());
}
function observe(page){
 page.on('pageerror',e=>receipt.errors.push(e.message));
 page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))receipt.errors.push(m.text());});
 page.on('response',async r=>{if(!r.url().startsWith(url)&&!r.url().includes(':8788'))return;const h=await r.allHeaders().catch(()=>null);if(!h)return;receipt.requests.push({url:r.url(),status:r.status(),requestId:h['x-request-id'],serverTiming:h['server-timing'],cacheControl:h['cache-control']});});
}
async function save(){await fs.writeFile(path.join(out,'measurements.json'),JSON.stringify(receipt,null,2));}
async function readyGame(page,id='2026_01_DEN_KC'){
 await page.waitForFunction(id=>window.quantlayExplorer?.diagnostics().views.some(v=>v.active&&v.gameId===id&&v.rendered),id,{timeout:60000,polling:'raf'});
}
async function reveal(page,locator){
 for(let i=0;i<80;i++){
  const b=await locator.count()?await locator.first().boundingBox():null;
  if(b&&b.y>260&&b.y+b.height<page.viewportSize().height-70)return;
  await page.mouse.move(390,700);await page.mouse.wheel(0,b&&b.y<260?-240:240);await page.waitForTimeout(65);
 }throw Error('Cannot reveal '+locator);
}
async function revealMatchup(page,locator){
 for(let i=0;i<12;i++){
  const b=await locator.count()?await locator.boundingBox():null;
  if(b&&b.x>12&&b.x+b.width<page.viewportSize().width-12)return;
  const rail=await page.getByRole('group',{name:'Switch saved game',exact:true}).boundingBox();
  await page.mouse.move(rail.x+rail.width/2,rail.y+rail.height/2);await page.mouse.wheel(b&&b.x>page.viewportSize().width?600:-600,0);await page.waitForTimeout(350);
 }throw Error('Cannot reveal matchup '+locator);
}
async function click(page,locator){const b=await locator.boundingBox();if(!b)throw Error('Missing '+locator);await page.mouse.click(b.x+b.width/2,b.y+b.height/2);}
async function measure(page,name,run,ready=async()=>{},extra={}){
 const start=await page.evaluate(()=>performance.now());await run();await ready();
 await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
 const result=await page.evaluate(start=>{
  const end=performance.now();return {start,end,duration:end-start,spans:performance.getEntriesByType('measure').filter(e=>e.name.startsWith('quantlay:')&&e.startTime>=start).map(e=>({name:e.name,start:e.startTime,duration:e.duration,detail:e.detail})),resources:performance.getEntriesByType('resource').filter(e=>e.startTime>=start).map(e=>({url:e.name,start:e.startTime,ttfb:e.responseStart-e.requestStart,duration:e.duration,transfer:e.transferSize,encoded:e.encodedBodySize,decoded:e.decodedBodySize,serverTiming:e.serverTiming.map(s=>({name:s.name,duration:s.duration}))})),frames:window.__audit.frames.filter(e=>e.start>=start&&e.start<=end),longTasks:window.__audit.longTasks.filter(e=>e.start>=start&&e.start<=end),views:window.quantlayExplorer?.diagnostics()};
 },start);
 receipt.flows.push({name,...extra,...result});await save();return result;
}
let context,page;
try{
 for(let i=0;i<coldRuns;i++){
  context=await browser.newContext({viewport:receipt.viewport,deviceScaleFactor:1,...(capture?{recordVideo:{dir:path.join(out,'video'),size:receipt.viewport}}:{})});await setup(context);page=await context.newPage();observe(page);
  if(capture){await context.tracing.start({screenshots:true,snapshots:false,sources:false});cdp=await context.newCDPSession(page);await cdp.send('Profiler.enable');await cdp.send('Profiler.setSamplingInterval',{interval:1000});await cdp.send('Profiler.start');}
  await page.goto(url);await readyGame(page);
  const initial=await page.evaluate(()=>({duration:performance.now(),spans:performance.getEntriesByType('measure').filter(e=>e.name.startsWith('quantlay:')).map(e=>({name:e.name,start:e.startTime,duration:e.duration,detail:e.detail})),resources:performance.getEntriesByType('resource').map(e=>({url:e.name,start:e.startTime,ttfb:e.responseStart-e.requestStart,duration:e.duration,transfer:e.transferSize,encoded:e.encodedBodySize,decoded:e.decodedBodySize,serverTiming:e.serverTiming.map(s=>({name:s.name,duration:s.duration}))})),frames:window.__audit.frames,longTasks:window.__audit.longTasks,views:window.quantlayExplorer.diagnostics()}));
  receipt.flows.push({name:'cold-first-useful',run:i,...initial});await save();
  if(i<coldRuns-1)await context.close();
 }
 // Warm reload preserves browser cache state; the server's cache headers are
 // recorded and never overridden by this script.
 for(let i=0;i<Math.min(runs,5);i++){
  await page.reload();await readyGame(page);const r=await page.evaluate(()=>({duration:performance.now(),resources:performance.getEntriesByType('resource').map(e=>({url:e.name,transfer:e.transferSize,encoded:e.encodedBodySize,duration:e.duration,ttfb:e.responseStart-e.requestStart})),spans:performance.getEntriesByType('measure').filter(e=>e.name.startsWith('quantlay:')).map(e=>({name:e.name,duration:e.duration,detail:e.detail}))}));receipt.flows.push({name:'warm-reload',run:i,...r});await save();
 }
 await measure(page,'open-games',()=>click(page,button(page,'Games')),()=>page.getByRole('heading',{name:'Denver at Kansas City',exact:true}).waitFor());
 const quick=page.getByRole('group',{name:'Quick outcome filters'}),question=quick.getByRole('checkbox',{name:'KC by 7+',exact:true}),all=quick.getByRole('checkbox',{name:'All paths',exact:true});
 await reveal(page,question);await click(page,all);await page.waitForTimeout(150);
 await measure(page,'condition-first',()=>click(page,question),()=>page.waitForFunction(()=>window.quantlayExplorer.diagnostics().views.some(v=>v.active&&v.matching===143),null,{polling:'raf'}));
 for(let i=0;i<runs;i++){
  await click(page,all);await page.waitForTimeout(80);
  await measure(page,'condition-repeat',()=>click(page,question),()=>page.waitForFunction(()=>window.quantlayExplorer.diagnostics().views.some(v=>v.active&&v.matching===143),null,{polling:'raf'}),{run:i});
 }
 const matches=button(page,'View matches');await reveal(page,matches);
 await measure(page,'market-first',()=>click(page,matches),()=>page.getByText('2,500 of 8,192 eligible simulated games match.',{exact:true}).waitFor({timeout:30000}));
 await page.waitForTimeout(500);await button(page,'Close brief').click();await page.waitForTimeout(240);
 for(let i=0;i<runs;i++){
  await measure(page,'market-repeat',()=>click(page,matches),()=>page.getByText('2,500 of 8,192 eligible simulated games match.',{exact:true}).waitFor({timeout:30000}),{run:i});
  await page.waitForTimeout(410);
  await measure(page,'market-close',()=>button(page,'Close brief').click(),()=>button(page,'Close brief').waitFor({state:'hidden'}),{run:i});await page.waitForTimeout(240);
 }
 const player=page.getByRole('button',{name:'View Courtland Sutton, 135 recorded targets in 2025',exact:true});await reveal(page,player);
 await measure(page,'player-first',()=>click(page,player),()=>page.getByText('Where the saved outcomes land',{exact:true}).waitFor({timeout:30000}));
 await page.waitForTimeout(430);await button(page,'Close player details').click();await page.waitForTimeout(240);
 for(let i=0;i<Math.min(runs,5);i++){
  await measure(page,'player-repeat',()=>click(page,player),()=>page.getByText('Where the saved outcomes land',{exact:true}).waitFor(),{run:i});
  await page.waitForTimeout(410);await button(page,'Close player details').click();await page.waitForTimeout(240);
 }
 const attack=button(page,'Explore Denver’s attack');await reveal(page,attack);
 await measure(page,'attack-first',()=>click(page,attack),()=>button(page,'Close brief').waitFor());
 await page.waitForTimeout(450);await button(page,'Close brief').click();await page.waitForTimeout(240);
 // The same published game on either side of each trip; clicks are explicit.
 const away=button(page,'Green Bay at Minnesota, week 1'),back=button(page,'Denver at Kansas City, week 1');
 for(let i=0;i<Math.min(runs,5);i++){
  await revealMatchup(page,away);
  await measure(page,'game-switch',()=>click(page,away),()=>page.getByRole('heading',{name:'Green Bay at Minnesota',exact:true}).waitFor(),{run:i});
  await revealMatchup(page,back);
  await measure(page,'game-return',()=>click(page,back),()=>page.getByRole('heading',{name:'Denver at Kansas City',exact:true}).waitFor(),{run:i});
 }
 const rail=await page.getByRole('group',{name:'Switch saved game',exact:true}).boundingBox();
 await measure(page,'carousel-browse',async()=>{await page.mouse.move(rail.x+rail.width/2,rail.y+rail.height/2);await page.mouse.wheel(500,0);},()=>page.waitForTimeout(450));
 await page.screenshot({path:path.join(out,'completed.png')});
 receipt.finishedAt=new Date().toISOString();await save();console.log('Saved '+receipt.flows.length+' flow measurements to '+out);
} catch(error){receipt.failure=error.stack;await save();if(page){await page.screenshot({path:path.join(out,'failure.png')}).catch(()=>{});await fs.writeFile(path.join(out,'failure-aria.txt'),await page.locator('body').ariaSnapshot()).catch(()=>{});}throw error;}
finally{if(capture&&page){await fs.writeFile(path.join(out,'frame-timeline.json'),JSON.stringify(await page.evaluate(()=>window.__audit).catch(()=>null)));}if(capture&&cdp){const p=await cdp.send('Profiler.stop').catch(()=>null);if(p)await fs.writeFile(path.join(out,'browser.cpuprofile'),JSON.stringify(p.profile));await context.tracing.stop({path:path.join(out,'interaction-trace.zip')}).catch(()=>{});}await browser.close();}
