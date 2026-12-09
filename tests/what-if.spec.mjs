import {test,expect} from '@playwright/test';
test.use({actionTimeout:12000});
async function reveal(page,locator){
 for(let i=0;i<70;i++){
  const b=await locator.count()?await locator.first().boundingBox():null,v=page.viewportSize();
  if(b&&b.y>170&&b.y+b.height<v.height-30)return;
  await page.mouse.move(v.width*.85,v.height*.68);await page.mouse.wheel(0,b&&b.y<170?-220:220);await page.waitForTimeout(80);
 }
 throw Error('Could not reveal '+locator);
}
for(const mobile of [false,true])test(`What-if page and actual Tool UI, saved results ${mobile?'phone':'desktop'}`,async({page})=>{
 const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});
 await page.route('https://api.open-meteo.com/**',r=>r.abort());
 await page.goto('/#/week');await page.getByRole('checkbox',{name:'Grid',exact:true}).waitFor({timeout:60000});
 await page.getByRole('button',{name:'What if',exact:true}).click();
 if(mobile)await page.setViewportSize({width:390,height:844});
 await expect(page.getByRole('textbox',{name:'Build your What-if view',exact:true})).toHaveCount(0);
 await expect(page.getByText('Only the baseline draws here',{exact:true})).toBeVisible();
 await expect(page.getByRole('button',{name:'Queue a run',exact:true})).toHaveCount(0);
 await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('PRO / MAX');
 await expect(page.locator('[data-slot=option-list]')).toHaveCount(0);
 await page.screenshot({path:`test-results/what-if-start-${mobile?'phone':'desktop'}.png`});
 await page.getByRole('button',{name:'Start with my team',exact:true}).click();
 const search=page.getByRole('textbox',{name:'Find your team',exact:true});await reveal(page,search);await search.click();await page.keyboard.type('KC');await expect(search).toHaveValue('KC');
 const options=page.locator('[data-slot=option-list]');await expect(options).toBeVisible();
 await options.getByText('Kansas City',{exact:true}).click();
 await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Choose a published matchup');
 const matchup=page.locator('[data-slot=option-list]').getByText('Denver at Kansas City',{exact:true});await reveal(page,matchup);await matchup.click();
 const open=page.getByRole('button',{name:'View saved paths',exact:true});await reveal(page,open);await open.click();
 const dist=page.getByRole('checkbox',{name:'Distribution',exact:true});await reveal(page,dist);await dist.click();
 await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Where these games finish');
 await page.screenshot({path:`test-results/what-if-result-${mobile?'phone':'desktop'}.png`});
 const save=page.getByRole('button',{name:'Save view',exact:true});await reveal(page,save);await save.click();
 const name=page.getByRole('textbox',{name:'View name',exact:true});await reveal(page,name);await name.click();await page.keyboard.press('ControlOrMeta+A');await page.keyboard.type('KC browser view');await expect(name).toHaveValue('KC browser view');
 const localSave=page.getByRole('button',{name:'Save on this device',exact:true});await reveal(page,localSave);await localSave.click();
 await expect.poll(()=>page.evaluate(()=>JSON.parse(localStorage.getItem('quantlay.conditionedViews.v2')||'{}').views?.[0]?.view?.name)).toBe('KC browser view');
 const bring=page.getByRole('button',{name:'Bring data',exact:true});await reveal(page,bring);await bring.click();
 const chooseFile=page.getByRole('button',{name:'Choose CSV or JSON',exact:true});await reveal(page,chooseFile);
 const filePromise=page.waitForEvent('filechooser');await chooseFile.click();
 await (await filePromise).setFiles({name:'usage.csv',mimeType:'text/csv',buffer:Buffer.from('team,metric,value,observed,available\nKC,targets,8,2026-09-01T12:00:00Z,2026-09-01T13:00:00Z')});
 await expect(page.locator('[data-slot=data-table]')).toHaveCount(1);
 await expect(page.locator('[data-slot=data-table]').getByText('targets',{exact:true}).filter({visible:true}).first()).toBeVisible();
 await page.screenshot({path:`test-results/what-if-byod-${mobile?'phone':'desktop'}.png`});
 expect(errors).toEqual([]);
});
