import {expect,test} from '@playwright/test';
import fs from 'node:fs/promises';
const output='docs/evidence/adaptation';
test.use({hasTouch:true,actionTimeout:12000});
const button=(page,name)=>page.getByRole('button',{name,exact:true});
const fixtures=[[320,568],[568,320],[360,800],[800,360],[390,844],[844,390],[430,932],[932,430],[768,1024],[1024,768],[600,800],[540,900],[1280,800]];
function errorsOf(page){const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});return errors;}
async function boot(page){await page.addInitScript(()=>{localStorage.setItem('quantlay.brandImprinted.v1','yes');localStorage.setItem('quantlay.appearance.v1','light');});await page.route('https://api.open-meteo.com/**',r=>r.abort());await page.setViewportSize({width:1280,height:800});await page.goto('/');await button(page,'Games').waitFor({timeout:60000});}
async function reveal(page,target,{top=76}={}){for(let i=0;i<100;i++){const b=await target.count()?await target.first().boundingBox():null,v=page.viewportSize();if(b&&b.y>top&&b.y+b.height<v.height-12)return;await page.mouse.move(v.width*.65,v.height*.67);await page.mouse.wheel(0,b&&b.y<top?-120:120);await page.waitForTimeout(45);}throw Error('Cannot reach '+target);}
async function tap(page,name){const target=button(page,name);await reveal(page,target);await target.click();}
async function capture(page,name){await page.screenshot({path:`${output}/${name}.png`});}

test('release viewport matrix and compact destinations',async({page,browser})=>{
 test.setTimeout(180000);const errors=errorsOf(page);await boot(page);await fs.mkdir(output,{recursive:true});
 await page.setViewportSize({width:390,height:844});await capture(page,'after-week-390x844');
 await page.setViewportSize({width:844,height:390});await capture(page,'after-week-844x390');
 await page.setViewportSize({width:1280,height:800});await button(page,'Games').click();await page.getByRole('heading',{name:'Denver at Kansas City',exact:true}).waitFor();
 const records=[];
 for(const [width,height] of fixtures){await page.setViewportSize({width,height});await page.waitForTimeout(250);await capture(page,`after-game-${width}x${height}`);
  expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true);
  if(width<760||height<540) expect(await button(page,'Ask about this game').count()).toBe(1);
  if(height<540)expect(await button(page,'Pause updates carousel').count()).toBe(0);
  records.push({width,height,errors:[...errors],screenshot:`after-game-${width}x${height}.png`});
 }
 // Same top menu and all public destinations at a compact width.
 await page.setViewportSize({width:390,height:844});await button(page,'Open navigation').click();await button(page,'What if').click();await button(page,'Saved views').waitFor();await capture(page,'after-what-if-390x844');
 const composer=page.getByRole('textbox',{name:'Build your What-if view',exact:true});await reveal(page,composer);await composer.click();await composer.fill('Explore my saved game');await expect(composer).toHaveValue('Explore my saved game');
 await page.setViewportSize({width:844,height:390});await composer.click();await expect(composer).toHaveValue('Explore my saved game');await capture(page,'after-what-if-844x390');
 await button(page,'Open navigation').click();await button(page,'The guild').click();await page.getByText('QUANTLAY / THE GUILD',{exact:true}).waitFor();await capture(page,'after-guild-844x390');
 await page.setViewportSize({width:390,height:844});await capture(page,'after-guild-390x844');await button(page,'Open navigation').click();await button(page,'What happened').click();await page.getByRole('heading',{name:'What happened',exact:true}).waitFor();await capture(page,'after-review-390x844');
 await fs.writeFile(`${output}/browser-matrix.json`,JSON.stringify({date:new Date().toISOString(),browser:browser.version(),target:'Flutter web release on Linux headless Chromium; touch input enabled; no device/OS emulation claim',records,errors},null,2));expect(errors).toEqual([]);
});

test('compact market draft, full-screen readout, checkpoint and rotation retain identity',async({page})=>{
 test.setTimeout(180000);const errors=errorsOf(page);await boot(page);await button(page,'Games').click();await page.setViewportSize({width:390,height:844});
 await tap(page,'Market filters');await tap(page,'Build a custom question');
 const threshold=page.getByRole('textbox',{name:'Custom threshold',exact:true});await reveal(page,threshold);await threshold.fill('47.5');await tap(page,'Add condition');
 await page.setViewportSize({width:844,height:390});await button(page,'Close filters').click();await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Unapplied draft');
 await tap(page,'Market filters');await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Total over 47.5');await tap(page,'Show matching games');
 const sheet=page.getByRole('group',{name:'market brief',exact:true});await sheet.waitFor();await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('2,398 of 8,192 eligible simulated games match.');
 const bounds=await sheet.boundingBox();expect(bounds.x).toBe(0);expect(bounds.width).toBe(844);expect(bounds.y).toBe(0);
 await page.mouse.move(7,200);await page.mouse.wheel(0,300);await expect(button(page,'Close brief')).toBeVisible();
 await button(page,'Paths').click();const path=page.getByRole('button',{name:/Path 0000 · DEN 54–10 KC/});await reveal(page,path);await path.click();await button(page,'Back to market readout').waitFor();
 await page.setViewportSize({width:390,height:844});await expect(page.getByRole('heading',{name:'One possible game',exact:true})).toBeVisible();await capture(page,'after-path-390x844');
 await button(page,'Back to market readout').click();await button(page,'Close brief').click();
 await tap(page,'Half');await expect(page.getByRole('group',{name:'Simulated checkpoint detail',exact:true})).toBeVisible();const checkpoint=await page.getByRole('group',{name:'Simulated checkpoint detail',exact:true}).innerText();
 await page.setViewportSize({width:844,height:390});expect(await page.getByRole('group',{name:'Simulated checkpoint detail',exact:true}).innerText()).toBe(checkpoint);
 await button(page,'Close checkpoint detail').click();await tap(page,'Expand chart');await button(page,'Close chart').waitFor();await capture(page,'after-expanded-chart-844x390');
 const mounted=await page.evaluate(()=>window.quantlayExplorer.diagnostics());await page.waitForTimeout(500);const idle=await page.evaluate(()=>window.quantlayExplorer.diagnostics());
 expect(idle.views.reduce((n,v)=>n+v.frames,0)).toBe(mounted.views.reduce((n,v)=>n+v.frames,0));
 await fs.writeFile(`${output}/chart-runtime.json`,JSON.stringify({date:new Date().toISOString(),mounted,idle,checkpoint,errors},null,2));await button(page,'Close chart').click();expect(errors).toEqual([]);
});


test('touch scroll, lazy chart work and measured release performance',async({page,browser})=>{
 test.setTimeout(180000);const errors=errorsOf(page);await boot(page);
 await page.evaluate(()=>{
   const q=window.quantlayExplorer,original=q.mount;
   window.adaptationProbe={mountMs:[],updateMs:[],longTasks:[],inputToPaintMs:[]};
   for(const name of ['pointerup','click'])document.addEventListener(name,event=>{const p=window.adaptationProbe.pending;if(p&&p.at==null)p.at=event.timeStamp;},{capture:true});
   q.mount=(...args)=>{const start=performance.now(),api=original(...args);window.adaptationProbe.mountMs.push(performance.now()-start);
     const update=api.update;api.update=(...input)=>{const t=performance.now();const result=update(...input);window.adaptationProbe.updateMs.push(performance.now()-t);
       const check=()=>{const probe=window.adaptationProbe,p=probe.pending;if(!p||p.at==null)return;const rendered=api.diagnostic().rendered;if(rendered?.matching!=null&&rendered.matching!==p.from){probe.inputToPaintMs.push({action:p.action,ms:performance.now()-p.at});probe.pending=null;}else requestAnimationFrame(check);};requestAnimationFrame(check);return result;};return api;};
   new PerformanceObserver(list=>window.adaptationProbe.longTasks.push(...list.getEntries().map(e=>({start:e.startTime,ms:e.duration})))).observe({type:'longtask',buffered:false});
 });
 await button(page,'Games').click();await page.setViewportSize({width:390,height:844});
 const plot=page.getByRole('img',{name:/512 retained paths at quarter checkpoints/}).first();await reveal(page,plot);
 const before=await button(page,'Expand chart').boundingBox(),bounds=await plot.boundingBox();
 const selected=await page.evaluate(()=>window.quantlayExplorer.diagnostics().views.at(-1)?.selected);
 const cdp=await page.context().newCDPSession(page),x=bounds.x+bounds.width*.6,y=bounds.y+bounds.height*.7;
 await cdp.send('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:[{x,y}]});
 for(let i=1;i<=8;i++){await cdp.send('Input.dispatchTouchEvent',{type:'touchMove',touchPoints:[{x,y:y-i*14}]});await page.waitForTimeout(16);}
 await cdp.send('Input.dispatchTouchEvent',{type:'touchEnd',touchPoints:[]});await page.waitForTimeout(250);
 const after=await button(page,'Expand chart').boundingBox();expect(after.y).toBeLessThan(before.y-40);
 expect(await page.evaluate(()=>window.quantlayExplorer.diagnostics().views.at(-1)?.selected)).toBe(selected);
 const scrollEvidence={beforeY:before.y,afterY:after.y,selected,gesture:'Chromium CDP touch swipe on plot interior; no OS edge gesture claim'};
 const responses=[];
 for(const name of ['KC by 7+','All paths','KC by 7+','All paths']){
   const target=page.getByRole('checkbox',{name,exact:true});await reveal(page,target);
   const beforeState=await page.evaluate(()=>window.quantlayExplorer.diagnostics().views.at(-1)?.rendered?.matching);
   const start=await page.evaluate(({from,action})=>{window.adaptationProbe.pending={from,action};return performance.now();},{from:beforeState,action:name});await target.click();
   await page.waitForFunction(old=>{const v=window.quantlayExplorer.diagnostics().views.at(-1);return v?.rendered?.matching!==old&&v?.rendered?.matching!=null;},beforeState,{polling:'raf'});
   responses.push({action:name,ms:await page.evaluate(start=>performance.now()-start,start)});
 }
 await tap(page,'Expand chart');await button(page,'Close chart').waitFor();await page.waitForTimeout(500);
 const mounted=await page.evaluate(()=>window.quantlayExplorer.diagnostics());expect(mounted.views.length).toBe(1);
 const frames=await page.evaluate(()=>new Promise(resolve=>{const intervals=[];let last;const tick=now=>{if(last)intervals.push(now-last);last=now;if(intervals.length<90)requestAnimationFrame(tick);else resolve(intervals);};requestAnimationFrame(tick);}));
 const idle=await page.evaluate(()=>window.quantlayExplorer.diagnostics());expect(idle.views[0].frames).toBe(mounted.views[0].frames);
 const probe=await page.evaluate(()=>({...window.adaptationProbe,jsHeap:performance.memory?{used:performance.memory.usedJSHeapSize,total:performance.memory.totalJSHeapSize}:null,devicePixelRatio,historyLength:history.length,url:location.href}));
 await fs.writeFile(`${output}/performance-release.json`,JSON.stringify({date:new Date().toISOString(),browser:browser.version(),target:'Linux headless Chromium, Flutter web release, software browser rendering',budget:'performance-budget.md',scrollEvidence,responses,rafIntervalsMs:frames,probe,mounted,idle,errors},null,2));
 // Browser Back must dismiss the focused chart before the underlying game.
 await page.goBack();await expect(button(page,'Close chart')).toHaveCount(0);await expect(button(page,'Expand chart')).toHaveCount(1);await page.waitForTimeout(400);
 // Explicitly reach the player entry after the route's closing transition.
 await reveal(page,page.getByText('Players',{exact:true}));
 // Move into the player section, past the chart's deliberate 64 px overscan.
 await page.mouse.move(270,600);await page.mouse.wheel(0,400);await page.waitForTimeout(300);
 const offscreen=await page.evaluate(()=>window.quantlayExplorer.diagnostics());
 await fs.writeFile(`${output}/chart-input-and-lifecycle.json`,JSON.stringify({date:new Date().toISOString(),scrollEvidence,browserBack:'Focused chart returns to the same game',offscreen,errors},null,2));
 expect(offscreen.views.length).toBe(0);
 expect(errors).toEqual([]);
});
