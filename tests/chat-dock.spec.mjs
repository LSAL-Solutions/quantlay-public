import {test,expect} from '@playwright/test';
import {mkdir} from 'node:fs/promises';
test.setTimeout(120000);
test.use({actionTimeout:12000});
async function destination(page,name) {
 const menu=page.getByRole('button',{name:'Open navigation',exact:true});
 if(await menu.count())await menu.click();
 await page.getByRole('button',{name,exact:true}).click();
 await page.waitForTimeout(350);
}

for(const spec of [
 {width:1512,height:1000,theme:'dark'},
 {width:1032,height:1000,theme:'light'},
 {width:390,height:844,theme:'dark'},
 {width:320,height:740,theme:'light'},
]) test(`shared chat across pages · ${spec.theme} ${spec.width}`,async({page},testInfo)=>{
  const errors=[];
  const out=testInfo.outputPath('states');
  await mkdir(out,{recursive:true});
  await page.setViewportSize({width:spec.width,height:spec.height});
  page.on('pageerror',e=>errors.push(`${spec.width}: ${e.message}`));
  page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(`${spec.width}: ${m.text()}`)});
  await page.emulateMedia({reducedMotion:spec.width===1512?'no-preference':'reduce'});
  await page.addInitScript(({theme})=>{localStorage.setItem('quantlay.appearance.v1',theme);localStorage.setItem('quantlay.brandImprinted.v1','yes');},spec);
  await page.goto('/');
  await page.getByRole('heading',{name:'Game of the week',exact:true}).waitFor({timeout:60000});
  const ask=page.getByRole('button',{name:/Ask$/});
  const input=page.getByRole('textbox',{name:'Ask about this game',exact:true});
  const title=await page.getByRole('heading',{name:'Game of the week',exact:true}).boundingBox();
  await expect(ask).toHaveCount(1);
  await page.screenshot({path:`${out}/${spec.theme}-${spec.width}-rest.png`});
  await ask.click();await expect(input).toBeVisible();
  expect(await page.getByRole('heading',{name:'Game of the week',exact:true}).boundingBox()).toEqual(title);
  await page.screenshot({path:`${out}/${spec.theme}-${spec.width}-focused.png`});
  await input.click();await input.pressSequentially('Explain this matchup',{delay:15});await input.press('Enter');
  await page.getByRole('button',{name:'Copy answer',exact:true}).waitFor({state:'attached'});
  await page.waitForTimeout(400);
  await expect(input).toHaveValue('');
  await page.screenshot({path:`${out}/${spec.theme}-${spec.width}-answer.png`});
  await input.click();await input.pressSequentially('Keep this draft',{delay:15});await page.waitForTimeout(200);await input.press('Escape');
  await expect(input).toHaveCount(0);await expect(ask).toHaveCount(1);
  await page.screenshot({path:`${out}/${spec.theme}-${spec.width}-trace.png`});
  await destination(page,'Games');
  await page.getByLabel('Switch saved game',{exact:true}).waitFor();
  await expect(ask).toHaveCount(1);
  await ask.click();await input.click();await expect(input).toHaveValue('Keep this draft');
  await page.getByRole('button',{name:'Close chat',exact:true}).click();
  await destination(page,'What if');
  await expect(ask).toHaveCount(1);await ask.click();
  const whatif=page.getByRole('textbox',{name:'Build your What-if view',exact:true});
  await expect(whatif).toBeVisible();await whatif.click();await whatif.pressSequentially('NE',{delay:15});await whatif.press('Enter');
  await expect(page.getByRole('button',{name:'View in page',exact:true})).toBeVisible();
  await page.screenshot({path:`${out}/${spec.theme}-${spec.width}-what-if.png`});
  await page.getByRole('button',{name:'View in page',exact:true}).click();
  await expect(whatif).toHaveCount(0);
  await destination(page,'What happened');
  await expect(ask).toHaveCount(1);await ask.click();await expect(input).toBeVisible();
  await page.getByRole('button',{name:'Close chat',exact:true}).click();
  await destination(page,'The guild');
  await expect(ask).toHaveCount(1);await ask.click();await input.click();await expect(input).toHaveValue('Keep this draft');
  await page.getByRole('button',{name:'Close chat',exact:true}).click();
  expect(errors).toEqual([]);

});
