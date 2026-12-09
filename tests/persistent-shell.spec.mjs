import {test,expect} from '@playwright/test';
const button=(page,name)=>page.getByRole('button',{name,exact:true});
async function go(page,name){
 const menu=button(page,'Open navigation');if(await menu.count())await menu.click();
 await button(page,name).click();
}
for(const width of [1440,390])test(`section URLs, stable nav and restored game research ${width}`,async({page},info)=>{
 test.setTimeout(150000);
 await page.setViewportSize({width,height:1000});
 await page.addInitScript(()=>{
  localStorage.setItem('quantlay.appearance.v1','light');localStorage.setItem('quantlay.brandImprinted.v1','yes');
  for(const lesson of ['readTheGame','useGameControls','readRecordedField','readWhatHappened','useWhatIf','readTheGuild','readSupport'])localStorage.setItem(`quantlay.walkthrough.${lesson}.v1`,JSON.stringify({version:1,status:'complete',index:0}));
 });
 await page.route('https://api.open-meteo.com/**',r=>r.abort());
 const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});
 let documents=0;page.on('request',r=>{if(r.isNavigationRequest()&&r.frame()===page.mainFrame())documents++;});
 await page.goto('/');const nav=button(page,'Quantlay, back to the week');await expect(nav).toBeVisible({timeout:60000});
 const node=await nav.elementHandle();const before=await nav.boundingBox();
 await go(page,'Games');await expect(page).toHaveURL(/#\/games/);
 const question=page.getByRole('button',{name:/^Total over 47\.5,/}).first();await expect(question).toBeAttached({timeout:60000});
 // Flutter scrolls canvas content; wheel the page until the real target is visible.
 for(let i=0;i<60;i++){const b=await question.boundingBox();if(b&&b.y>130&&b.y+b.height<900)break;await page.mouse.move(width*.5,760);await page.mouse.wheel(0,b&&b.y<130?-140:140);await page.waitForTimeout(70);}
 await question.click();await expect(question).toHaveAttribute('aria-current','true');
 const rail=page.getByRole('group',{name:'Switch saved game',exact:true}),railNode=await rail.elementHandle(),railBounds=await rail.boundingBox();
 await page.mouse.move(width*.65,800);await page.mouse.wheel(0,240);await page.waitForTimeout(300);
 const field=question;const fieldBefore=await field.boundingBox();
 await go(page,'What if');await expect(page).toHaveURL(/#\/what-if/);
 await expect(page.getByRole('heading',{name:'What if',exact:true})).toBeVisible();
 await expect(rail).toHaveCount(1);expect(await rail.boundingBox()).toEqual(railBounds);
 if(width>=900)expect(await railNode.evaluate(e=>e.isConnected)).toBe(true);
 // A modal mobile drawer temporarily removes the underlying accessibility nodes.
 if(width>=900)expect(await node.evaluate(e=>e.isConnected)).toBe(true);expect(await nav.boundingBox()).toEqual(before);
 await go(page,'Games');await expect(page).toHaveURL(/#\/games/);await expect(question).toHaveAttribute('aria-current','true');
 await page.waitForTimeout(300);expect(await field.boundingBox()).toEqual(fieldBefore);
 await page.goBack();await expect(page).toHaveURL(/#\/what-if/);await expect(page.getByRole('heading',{name:'What if',exact:true})).toBeVisible();
 await page.goForward();await expect(page).toHaveURL(/#\/games/);await expect(question).toHaveAttribute('aria-current','true');
 await go(page,'Support the work');await expect(page).toHaveURL(/#\/support/);await expect(page.getByRole('heading',{name:'Support the work',exact:true})).toBeVisible();
 // A modal mobile drawer temporarily removes the underlying accessibility nodes.
 if(width>=900)expect(await node.evaluate(e=>e.isConnected)).toBe(true);expect(await nav.boundingBox()).toEqual(before);expect(documents).toBe(1);expect(errors).toEqual([]);
 await page.screenshot({path:info.outputPath('persistent-support.png')});
});
