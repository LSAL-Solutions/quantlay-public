import {test, expect} from '@playwright/test';
import fs from 'node:fs/promises';
test.use({actionTimeout:12000});
const button=(page,name)=>page.getByRole('button',{name,exact:true});
async function reveal(page,target){for(let i=0;i<80;i++){const b=await target.count()?await target.first().boundingBox():null,v=page.viewportSize();if(b&&b.y>155&&b.y+b.height<v.height-16)return;await page.mouse.move(v.width*.35,v.height*.7);await page.mouse.wheel(0,b&&b.y<155?-160:160);await page.waitForTimeout(50);}throw Error('Cannot reveal '+target);}
async function destination(page,name){const menu=button(page,'Open navigation');await expect(menu.or(button(page,name)).first()).toBeVisible();if(await menu.count())await menu.click();await button(page,name).click();}
for(const [width,height,reduced] of [[1440,1100,false],[744,1133,false],[390,844,true]]){
 test(`Material navigation, lateral reader and edge sheet ${width} reduced=${reduced}`,async({page,browser},info)=>{
  test.setTimeout(150000);const errors=[];
  page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});
  await page.setViewportSize({width,height});await page.emulateMedia({reducedMotion:reduced?'reduce':'no-preference'});
  await page.addInitScript(()=>{localStorage.setItem('quantlay.brandImprinted.v1','yes');localStorage.setItem('quantlay.appearance.v1','dark');});
  await page.route('https://api.open-meteo.com/**',r=>r.abort());await page.goto('/');
  await expect.poll(()=>page.locator('body').ariaSnapshot(),{timeout:60000}).toContain('Quantlay');
  await destination(page,'Games');await page.getByRole('heading',{name:'Denver at Kansas City',exact:true}).waitFor();
  const next=button(page,'Next: How this game shapes up');await reveal(page,next);await next.click();
  await expect(page.getByRole('heading',{name:'How this game shapes up',exact:true})).toBeVisible();
  await page.waitForTimeout(400);await page.screenshot({path:info.outputPath('lateral-settled.png')});
  await destination(page,'What if');const draft=page.getByRole('textbox',{name:'Build your What-if view',exact:true});await reveal(page,draft);await draft.click();await draft.fill('Keep this motion audit draft');
  await destination(page,'The guild');await page.getByText('QUANTLAY / THE GUILD',{exact:true}).waitFor();
  await destination(page,'What if');await reveal(page,draft);await draft.click();await expect(draft).toHaveValue('Keep this motion audit draft');
  await destination(page,'Games');await expect(page.getByRole('heading',{name:'How this game shapes up',exact:true})).toBeVisible();
  const previous=button(page,'Previous: Every way this game can go');await reveal(page,previous);await previous.click();
  const outcome=page.getByRole('checkbox',{name:'KC by 7+',exact:true});await reveal(page,outcome);await outcome.click();
  const matches=button(page,'View matches');await reveal(page,matches);await matches.click();await button(page,'Close brief').waitFor();
  const sheet=page.getByRole('group',{name:'market brief',exact:true});await expect.poll(async()=> (await sheet.boundingBox())?.x+(await sheet.boundingBox())?.width).toBeCloseTo(width,0);
  await button(page,'Paths').click();await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Examples are the first 12');
  await button(page,'Charts').click();await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Within each population');
  await page.screenshot({path:info.outputPath('edge-sheet.png')});await button(page,'Close brief').click();await expect(sheet).toHaveCount(0);
  await reveal(page,matches);await matches.click();await button(page,'Close brief').waitFor();await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Within each population');
  await page.keyboard.press('Escape');await expect(sheet).toHaveCount(0);
  expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true);expect(errors).toEqual([]);
  await fs.writeFile(info.outputPath('receipt.json'),JSON.stringify({width,height,reduced,browser:browser.version(),errors,verified:['destination draft retained','explorer peer retained','sheet flush to edge','tab retained on reopen','Escape dismisses']},null,2));
 });
}
