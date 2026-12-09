import {test,expect} from '@playwright/test';
const button=(p,name)=>p.getByRole('button',{name,exact:true});
async function destination(p,name){
 const menu=button(p,'Open navigation');
 if(await menu.count())await menu.click();
 await button(p,name).click();
}
async function reveal(p,locator){
 for(let i=0;i<80;i++){
  const b=await locator.first().boundingBox(),v=p.viewportSize();
  if(b&&b.y>120&&b.y+b.height<v.height-40)return;
  await p.mouse.move(v.width*.6,v.height*.7);await p.mouse.wheel(0,b&&b.y<120?-200:200);await p.waitForTimeout(70);
 }
 throw Error('Could not reveal '+locator);
}
async function seed(page,theme){
 await page.addInitScript(theme=>{
  localStorage.setItem('quantlay.appearance.v1',theme);
  localStorage.setItem('quantlay.brandImprinted.v1','yes');
  for(const lesson of ['readTheGame','useGameControls','readRecordedField','readWhatHappened','useWhatIf','readTheGuild','readSupport']){
   localStorage.setItem(`quantlay.walkthrough.${lesson}.v1`,JSON.stringify({version:1,status:'complete',index:0}));
  }
 },theme);
 await page.route('https://api.open-meteo.com/**',r=>r.abort());
}
for(const [width,height,theme,reduced] of [[1440,900,'light',false],[1440,900,'dark',false],[390,844,'light',false],[390,844,'dark',true]]){
 test(`shared reading treatment ${width} ${theme}${reduced?' reduced':''}`,async({page},info)=>{
  test.setTimeout(180000);
  const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});
  await page.setViewportSize({width,height});await page.emulateMedia({reducedMotion:reduced?'reduce':'no-preference'});await seed(page,theme);
  await page.goto('/');await expect(button(page,'Quantlay, back to the week')).toBeVisible({timeout:60000});
  await expect(page.getByRole('button',{name:/How to read: The sky/})).toBeAttached();
  await page.screenshot({path:info.outputPath('week.png')});
  for(const [name,lesson,first] of [
   ['What if','useWhatIf','Your version is read against a saved baseline.'],
   ['What happened','readWhatHappened','The result goes back into its original forecast.'],
   ['The guild','readTheGuild','Start with the evidence already open to read.'],
  ]){
   await destination(page,name);
   const launch=page.getByRole('button',{name:/^Show me around/});await expect(launch).toBeAttached();await reveal(page,launch);
   await page.screenshot({path:info.outputPath(`${lesson}-page.png`)});
   await launch.click();const guide=page.getByRole('group',{name:`${lesson} guidance`,exact:true});
   await expect(guide).toBeVisible();await expect(guide).toContainText(first);
   await page.waitForTimeout(reduced?80:500);
   for(let i=0;i<4;i++){
    await expect(guide).toBeVisible();
    const b=await guide.boundingBox();expect(b.x).toBeGreaterThanOrEqual(8);expect(b.x+b.width).toBeLessThanOrEqual(width-8);expect(b.y+b.height).toBeLessThanOrEqual(height-8);
    await page.screenshot({path:info.outputPath(`${lesson}-step-${i+1}.png`)});
    await guide.getByRole('button',{name:i===3?'Done':'Next',exact:true}).click();
    if(i<3)await expect(guide).toContainText(`${i+2} OF 4`,{timeout:15000});
   }
   await expect(guide).toHaveCount(0);
   expect(await page.evaluate(lesson=>JSON.parse(localStorage.getItem(`quantlay.walkthrough.${lesson}.v1`)).status,lesson)).toBe('complete');
  }
  expect(errors).toEqual([]);
 });
}
for(const width of [1440,390])test(`the actual page stays mounted while cards arrive ${width}`,async({page},info)=>{
 await page.setViewportSize({width,height:900});await seed(page,'light');await page.emulateMedia({reducedMotion:'reduce'});
 let release;const gate=new Promise(resolve=>release=resolve);
 await page.route('**/assets/explorer/2026_01_DEN_KC.json',async r=>{await gate;await r.continue();});
 let documents=0;page.on('request',r=>{if(r.isNavigationRequest()&&r.frame()===page.mainFrame())documents++;});
 await page.goto('/');const title=page.getByRole('heading',{name:'Game of the week',exact:true});
 await expect(title).toBeVisible({timeout:60000});
 await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Loading Saved game');
 await expect(page.locator('#loading')).toHaveCount(0);
 const nav=button(page,'Quantlay, back to the week');const navNode=await nav.elementHandle();
 const before={title:await title.boundingBox(),nav:await nav.boundingBox()};
 await page.screenshot({path:info.outputPath('actual-shell-waiting.png')});
 release();await expect(page.getByRole('button',{name:/How to read: The sky/})).toBeAttached();
 await page.waitForTimeout(250);
 const after={title:await title.boundingBox(),nav:await nav.boundingBox()};
 expect(await navNode.evaluate(e=>e.isConnected)).toBe(true);
 expect(after.title).toEqual(before.title);expect(after.nav).toEqual(before.nav);
 expect(documents).toBe(1);
 await page.screenshot({path:info.outputPath('same-shell-with-data.png')});
});
for(const width of [1440,390])test(`game page keeps its real header and navigation while its field arrives ${width}`,async({page},info)=>{
 await page.setViewportSize({width,height:900});await seed(page,'light');await page.emulateMedia({reducedMotion:'reduce'});
 let release;const gate=new Promise(resolve=>release=resolve);
 await page.route('**/assets/explorer/2026_01_DEN_KC.json',async r=>{await gate;await r.continue();});
 let documents=0;page.on('request',r=>{if(r.isNavigationRequest()&&r.frame()===page.mainFrame())documents++;});
 await page.goto('/');await expect(button(page,'Quantlay, back to the week')).toBeVisible({timeout:60000});await destination(page,'Games');
 await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Loading Game header');
 const nav=button(page,'Quantlay, back to the week'),node=await nav.elementHandle(),before=await nav.boundingBox();
 const rail=page.getByRole('group',{name:'Switch saved game',exact:true});const railBefore=await rail.boundingBox();
 await page.screenshot({path:info.outputPath('game-waiting.png')});
 release();await expect(page.getByRole('button',{name:/How to read: The sky/})).toBeAttached();
 await expect(page.getByRole('group',{name:/^FINAL MARGIN .*8,192 DRAWN/})).toBeAttached();
 expect(await node.evaluate(e=>e.isConnected)).toBe(true);expect(await nav.boundingBox()).toEqual(before);expect(await rail.boundingBox()).toEqual(railBefore);expect(documents).toBe(1);
 await page.screenshot({path:info.outputPath('game-ready.png')});
});
