import {test,expect} from '@playwright/test';
import fs from 'node:fs/promises';
const button=(p,n)=>p.getByRole('button',{name:n,exact:true});
const views=p=>p.evaluate(()=>window.quantlayExplorer.diagnostics().views.filter(v=>v.active));
async function reveal(p,t){for(let i=0;i<80;i++){const b=await t.count()?await t.first().boundingBox():null,v=p.viewportSize(),top=v.width<760?100:255;if(b&&b.y>top&&b.y+b.height<v.height-90)return;await p.mouse.move(v.width*.35,v.height*.72);await p.mouse.wheel(0,b&&b.y<top?-160:160);await p.waitForTimeout(60);}throw Error('Cannot reveal '+t);}
async function destination(p,name){const menu=button(p,'Open navigation');await expect(menu.or(button(p,name)).first()).toBeVisible();if(await menu.count())await menu.click();await button(p,name).click();}
const intersects=(a,b)=>a.x<b.x+b.width&&a.x+a.width>b.x&&a.y<b.y+b.height&&a.y+a.height>b.y;
for(const [width,height,reduced] of [[1356,820,false],[744,1133,false],[390,844,true]]){
 test.describe(`${width} anchored tour`,()=>{
  test.use({deviceScaleFactor:width===1356?2:1});
  test('tooltips follow the target, sheets keep ownership and game state stays put',async({page},info)=>{
   test.setTimeout(150000);const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});
   await page.setViewportSize({width,height});await page.emulateMedia({reducedMotion:reduced?'reduce':'no-preference'});
   await page.addInitScript(()=>{localStorage.setItem('quantlay.brandImprinted.v1','yes');localStorage.setItem('quantlay.appearance.v1','dark');});
   await page.route('https://api.open-meteo.com/**',r=>r.abort());
   await page.route('https://quantlay-feed.test/**',r=>r.fulfill({json:{object:'QuantlayLiveFeedV1',lastSuccessAt:new Date().toISOString(),freshForSeconds:300,healthy:true,reports:[],prices:[],scores:[]}}));
   await page.goto('/');await expect.poll(()=>page.locator('body').ariaSnapshot(),{timeout:60000}).toContain('Quantlay');
   await destination(page,'Games');await page.getByRole('heading',{name:'Denver at Kansas City',exact:true}).waitFor();
   const outcome=page.getByRole('checkbox',{name:'KC by 7+',exact:true});await reveal(page,outcome);await outcome.click();
   const original=(await views(page)).at(-1);
   const launch=page.getByRole('button',{name:/^Show me around/});await reveal(page,launch);await page.screenshot({path:info.outputPath('before-guide.png')});await launch.click();
   const guide=page.getByRole('group',{name:'useGameControls guidance',exact:true});
   await expect(guide).toBeVisible();await expect(guide).toContainText('Choose an outcome');
   await page.waitForTimeout(500);
   const first=await guide.boundingBox(), filters=await button(page,'Market filters').boundingBox();
   expect(intersects(first,filters)).toBe(false);expect(first.x).toBeGreaterThanOrEqual(15);expect(first.x+first.width).toBeLessThanOrEqual(width-15);expect(first.y+first.height).toBeLessThanOrEqual(height-15);
   await page.screenshot({path:info.outputPath('guide-first.png')});
   await button(page,'Market filters').screenshot({path:info.outputPath('target-active.png')});
   await button(page,'View matches').click();await button(page,'Close brief').waitFor();await expect(guide).toHaveCount(0);
   await page.screenshot({path:info.outputPath('owned-sheet.png')});
   await page.keyboard.press('Escape');await expect(button(page,'Close brief')).toHaveCount(0);await expect(guide).toBeVisible();
   await guide.getByRole('button',{name:'Next',exact:true}).click();await expect(guide).toContainText('Read the result');await page.waitForTimeout(500);
   const result=await guide.boundingBox();await page.screenshot({path:info.outputPath('guide-result.png')});
   expect(Math.abs(result.y-first.y)+Math.abs(result.x-first.x)).toBeGreaterThanOrEqual(8);
   await guide.getByRole('button',{name:'Next',exact:true}).click();await expect(guide).toContainText('Follow a game');await page.waitForTimeout(500);
   const chart=await page.getByRole('img',{name:/retained paths at quarter checkpoints/}).last().boundingBox();const tip=await guide.boundingBox();expect(intersects(tip,chart)).toBe(false);
   await page.screenshot({path:info.outputPath('guide-chart.png')});
   const after=(await views(page)).at(-1);expect(after.matching).toBe(original.matching);expect(after.selected).toBe(original.selected);
   await page.keyboard.press('Escape');await expect(guide).toHaveCount(0);await expect(outcome).toBeChecked();
   const plainFilters=page.getByRole('button',{name:/^Market filters/});await reveal(page,plainFilters);await plainFilters.screenshot({path:info.outputPath('target-plain.png')});
   if(width===1356){
    const quiet=page.getByRole('group',{name:/^Game updates/});await reveal(page,quiet);await expect(quiet).toHaveAccessibleName(/No recent reports about DEN or KC\./);await expect(page.getByText('What could this change?',{exact:true})).toHaveCount(0);await page.screenshot({path:info.outputPath('macbook-quiet-context.png')});
    await page.setViewportSize({width:1280,height:800});await reveal(page,quiet);await page.screenshot({path:info.outputPath('macbook-1280-context.png')});
   }
   expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true);expect(errors).toEqual([]);
   await fs.writeFile(info.outputPath('receipt.json'),JSON.stringify({width,height,reduced,first,result,tip,chart,errors,matchingPreserved:after.matching===original.matching,selectedPreserved:after.selected===original.selected},null,2));
  });
 });
}
