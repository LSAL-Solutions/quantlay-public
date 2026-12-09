import {expect,test} from '@playwright/test';
test.setTimeout(150000);
async function seed(page,theme){await page.addInitScript(theme=>{localStorage.setItem('quantlay.brandImprinted.v1','yes');localStorage.setItem('quantlay.appearance.v1',theme);for(const l of ['readTheGame','useGameControls','readRecordedField','readTheModel'])localStorage.setItem(`quantlay.walkthrough.${l}.v1`,JSON.stringify({version:1,status:'complete',index:0}));},theme);await page.route('https://api.open-meteo.com/**',r=>r.abort());}
async function reveal(page,l){for(let i=0;i<100;i++){const r=await l.count()?await l.first().boundingBox():null;const v=page.viewportSize();if(r&&r.y>145&&r.y+r.height<v.height-85)return;await page.mouse.move(v.width*.4,v.height*.7);await page.mouse.wheel(0,r&&r.y<145?-450:450);await page.waitForTimeout(80);}throw Error('Could not reveal '+l);}
const button=(p,name)=>p.getByRole('button',{name,exact:true});
for(const [width,theme] of [[1440,'light'],[1440,'dark'],[390,'light'],[390,'dark']]){
 test(`model layout and recorded instruments ${width} ${theme}`,async({page})=>{
  await page.setViewportSize({width,height:1100});await seed(page,theme);const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});
  await page.goto('/#/model?game=2026_01_DEN_KC');await page.getByRole('heading',{name:'The model',exact:true}).waitFor({timeout:60000});await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('223 sealed 2025 games');
  await page.screenshot({path:`test-results/model-${width}-${theme}.png`});
  const spread=page.getByRole('checkbox',{name:'Spread',exact:true});await reveal(page,spread);await spread.click();await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Every read becomes the same probability');
  const total=page.getByRole('checkbox',{name:'Total points',exact:true});await total.click();await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('224 sealed 2025 games');
  for(const room of ['World','Mechanics','Methodology','Backtest']){
   const tab=button(page,room).first();await reveal(page,tab);
   // On phones the final tab lives in the horizontally scrollable tab bar.
   if((await tab.boundingBox()).x>width){await page.mouse.move(width-40,(await tab.boundingBox()).y+20);await page.mouse.wheel(500,0);await page.waitForTimeout(300);}
   await tab.click();await expect(page).toHaveURL(new RegExp(`room=${room.toLowerCase()}`));
   if(room==='World')await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('512 of 8,192 saved games');
   if(room==='Mechanics')await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('HOW IT’S SHOWN');
   if(room==='Methodology')await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('NOT A NEURAL NETWORK');
   if(room==='Backtest')await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Week 4');
  }
  expect(errors).toEqual([]);
 });
}
test('footer opens Model without reloading and back restores the Games research view',async({page})=>{
 await seed(page,'light');await page.goto('/#/games?game=2026_01_DEN_KC');await button(page,'Games').waitFor({timeout:60000});
 const started=await page.evaluate(()=>performance.timeOrigin);const nav=await button(page,'Games').elementHandle();const rail=page.getByRole('button',{name:/Denver at Kansas City.*Selected/});
 const model=button(page,'Model').first();await reveal(page,model);const y=await model.boundingBox();await model.click();await page.getByRole('heading',{name:'The model',exact:true}).waitFor();
 await expect(page).toHaveURL(/#\/model\?/);expect(await page.evaluate(()=>performance.timeOrigin)).toBe(started);expect(await nav.evaluate(el=>el.isConnected)).toBe(true);
 await button(page,'Back to Games').first().click();await expect(page).toHaveURL(/#\/games\?game=2026_01_DEN_KC/);await expect(model).toBeVisible();expect((await model.boundingBox()).y).toBeCloseTo(y.y,0);
 await model.click();await page.getByRole('heading',{name:'The model',exact:true}).waitFor();await page.goBack();await expect(page).toHaveURL(/#\/games/);await page.goForward();await page.getByRole('heading',{name:'The model',exact:true}).waitFor();expect(await page.evaluate(()=>performance.timeOrigin)).toBe(started);
});
