import {test, expect} from '@playwright/test';
async function reveal(page, target) {
  for(let i=0;i<90;i++) {
    const v=page.viewportSize(),b=await target.count()?await target.first().boundingBox():null;
    if(b&&b.y>120&&b.y+b.height<v.height-90)return;
    await page.mouse.move(v.width-12,v.height*.66);
    await page.mouse.wheel(0,b&&b.y<120?-180:350);
    await page.waitForTimeout(90);
  }
  throw Error('Target did not enter view: '+target);
}
for(const width of [1440,390]) test(`default theme, path sheet and global market expansion ${width}`,async({page},info)=>{
  test.setTimeout(150000);await page.setViewportSize({width,height:1000});
  await page.emulateMedia({colorScheme:'dark',reducedMotion:'reduce'});
  await page.addInitScript(()=>{
    localStorage.removeItem('quantlay.appearance.v1');
    localStorage.setItem('quantlay.brandImprinted.v1','yes');
    for(const id of ['readTheGame','useGameControls','readRecordedField']) localStorage.setItem(`quantlay.walkthrough.${id}.v1`,JSON.stringify({version:1,status:'complete',index:0}));
  });
  await page.route('https://api.open-meteo.com/**',r=>r.abort());
  const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});
  await page.goto('/#/games?game=2026_01_DEN_KC');
  await page.getByRole('heading',{name:'Games',exact:true}).waitFor({timeout:60000});
  await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('40 markets');
  expect(await page.evaluate(()=>document.documentElement.dataset.appearance)).toBe('light');
  const origin=await page.evaluate(()=>performance.timeOrigin);
  const fan=page.getByRole('group',{name:/highlighted paths/}).first();
  await fan.waitFor();await reveal(page,fan);
  const box=await fan.boundingBox();
  for(const fraction of [.47,.5,.43]) {
    await page.mouse.click(box.x+box.width*.5,box.y+box.height*fraction);
    await page.waitForTimeout(200);
    if(await page.getByRole('heading',{name:'One possible game',exact:true}).count()) break;
  }
  await expect(page.getByRole('heading',{name:'One possible game',exact:true})).toBeVisible();
  await expect(page.getByRole('group',{name:'Simulated checkpoint detail',exact:true})).toHaveCount(0);
  await expect(page.getByRole('button',{name:'Close checkpoint detail',exact:true})).toHaveCount(0);
  await page.screenshot({path:info.outputPath('one-path-sheet.png')});
  await page.getByRole('button',{name:'Close brief',exact:true}).click();
  const rail=page.getByText('Market & model',{exact:true});await reveal(page,rail);
  // The full-population rail has expandable rows independently of the fan table.
  const row=page.getByRole('button',{name:/Kenneth Walker III over 61.5 rushing yards/}).last();
  await reveal(page,row);await row.click();
  const curve=page.getByRole('slider');
  await expect(curve).toBeVisible();await page.waitForTimeout(450);
  if(width>=760) await reveal(page,curve);
  const bounds=await curve.boundingBox();
  expect(bounds.y).toBeGreaterThan(100);expect(bounds.y+bounds.height).toBeLessThan(920);
  await page.screenshot({path:info.outputPath('market-expansion.png')});
  expect(await page.evaluate(()=>performance.timeOrigin)).toBe(origin);
  expect(errors).toEqual([]);
});
