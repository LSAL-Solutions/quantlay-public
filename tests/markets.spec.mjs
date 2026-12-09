import {expect,test} from '@playwright/test';
test.use({actionTimeout:10000});
function errorsOf(page){const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});return errors;}
async function reveal(page,locator,{sheet=false}={}) {
  for(let i=0;i<65;i++) {
    const b=await locator.count()?await locator.first().boundingBox():null, v=page.viewportSize();
    if(b&&b.y>230&&b.y+b.height<v.height-65)return;
    await page.mouse.move(sheet?v.width-140:v.width*.35,v.height*.65);
    await page.mouse.wheel(0,b&&b.y<230?-160:160);await page.waitForTimeout(80);
  }
  throw new Error('Cannot reveal '+locator);
}
const views=page=>page.evaluate(()=>window.quantlayExplorer.diagnostics().views.filter(v=>v.active));
for(const phone of [false,true])test(`market draft, D3 readout, shared edge sheet and checkpoint ${phone?'phone':'desktop'}`,async({page})=>{
  const errors=errorsOf(page);await page.route('https://api.open-meteo.com/**',r=>r.abort());
  await page.emulateMedia({reducedMotion:phone?'reduce':'no-preference'});
  await page.setViewportSize({width:1600,height:1100});await page.goto('/');
  await page.getByRole('checkbox',{name:'Grid',exact:true}).waitFor({timeout:60000});
  await page.getByRole('button',{name:'Games',exact:true}).click();
  const filters=page.getByRole('button',{name:'Market filters',exact:true});await filters.waitFor();
  if(phone)await page.setViewportSize({width:390,height:844});
  await reveal(page,filters);await filters.click();
  const custom=page.getByRole('button',{name:'Build a custom question',exact:true});await custom.waitFor();await reveal(page,custom);await custom.click();
  const threshold=page.getByRole('textbox',{name:'Custom threshold',exact:true});await reveal(page,threshold);await threshold.click();await threshold.press('ControlOrMeta+A');await threshold.pressSequentially('47.5',{delay:45});await expect(threshold).toHaveValue('47.5');await threshold.press('Tab');
  const add=page.getByRole('button',{name:'Add condition',exact:true});await reveal(page,add);await add.click();
  expect((await views(page)).at(-1).matching).toBe(512);
  const apply=page.getByRole('button',{name:'Show matching games',exact:true});await reveal(page,apply);await apply.click();
  await expect(page.getByRole('group',{name:'market brief',exact:true})).toBeVisible();
  await expect.poll(async()=>(await views(page)).at(-1).matching).toBe(150);
  await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('2,398 of 8,192 eligible simulated games match.');
  await expect(page.locator('[data-quantlay-market-chart] svg').first()).toBeAttached();
  await page.screenshot({path:`test-results/market-readout-${phone?'phone':'desktop'}.png`});
  await page.getByRole('button',{name:'Charts',exact:true}).click();
  const curve=page.getByText('Across thresholds',{exact:true});await reveal(page,curve,{sheet:true});
  await expect(page.getByRole('button',{name:'Close brief',exact:true})).toBeVisible();
  expect(await page.locator('[data-kind="chance"] svg').count()).toBe(1);
  await page.getByRole('button',{name:'Paths',exact:true}).click();
  const row=page.getByRole('button',{name:/Path 0000 · DEN 54–10 KC/});
  await expect(row).toBeAttached();await reveal(page,row,{sheet:true});await row.click();
  await expect(page.getByRole('heading',{name:'One possible game',exact:true})).toBeVisible();
  await expect(page.getByRole('button',{name:'Back to market readout',exact:true})).toBeVisible();
  await page.getByRole('button',{name:'Back to market readout',exact:true}).click();
  await expect(page.getByRole('group',{name:'market brief',exact:true})).toBeVisible();
  await page.getByRole('button',{name:'Close brief',exact:true}).click();
  const reopen=page.getByRole('button',{name:'View matches',exact:true});await reveal(page,reopen);await reopen.click();
  await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Examples are the first 12');
  await page.mouse.move(phone?7:200,350);await page.mouse.wheel(0,90);
  await expect(page.getByRole('button',{name:'Close brief',exact:true})).toHaveCount(0);
  expect((await views(page)).at(-1).matching).toBe(150);
  const checkpoint=page.getByRole('button',{name:'Half',exact:true});await reveal(page,checkpoint);await checkpoint.click();
  await expect(page.getByRole('group',{name:'Simulated checkpoint detail',exact:true})).toBeVisible();
  await page.screenshot({path:`test-results/market-checkpoint-${phone?'phone':'desktop'}.png`});
  await page.getByRole('button',{name:'Close checkpoint detail',exact:true}).click();
  const open=page.getByRole('button',{name:'Open one of these games',exact:true});await reveal(page,open);await open.click();
  await expect(page.getByRole('heading',{name:'One possible game',exact:true})).toBeVisible();
  await page.keyboard.press('Escape');await expect(page.getByRole('button',{name:'Close brief',exact:true})).toHaveCount(0);
  expect(errors).toEqual([]);
});
