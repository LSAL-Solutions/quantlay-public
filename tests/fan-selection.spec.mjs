import {test,expect} from '@playwright/test';
test.use({actionTimeout:10000});
const lessons=['readTheGame','useGameControls','readRecordedField'];
for(const [width,height,theme] of [[1440,790,'light'],[1512,780,'dark'],[390,844,'light']]){
 test(`fan range and market carousel ${width} ${theme}`,async({page},info)=>{
  test.setTimeout(150000);await page.setViewportSize({width,height});
  await page.emulateMedia({reducedMotion:'reduce'});
  await page.addInitScript(({theme,lessons})=>{localStorage.setItem('quantlay.brandImprinted.v1','yes');localStorage.setItem('quantlay.appearance.v1',theme);for(const l of lessons)localStorage.setItem(`quantlay.walkthrough.${l}.v1`,JSON.stringify({version:1,status:'complete',index:0}));},{theme,lessons});
  await page.route('https://api.open-meteo.com/**',r=>r.abort());
  const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});
  await page.goto('/#/games?game=2026_01_DEN_KC');
  const brand=page.getByRole('button',{name:'Quantlay, back to the week',exact:true});await brand.waitFor({timeout:60000});
  await expect.poll(()=>page.locator('body').ariaSnapshot(),{timeout:45000}).toContain('40 markets');
  await expect(page.getByRole('heading',{name:'Games',exact:true})).toBeVisible();
  const shell=await page.locator('flutter-view').elementHandle(),origin=await page.evaluate(()=>performance.timeOrigin);
  expect(await page.getByRole('button',{name:'Create view',exact:true}).count()).toBe(0);
  const distribution=page.getByRole('img',{name:/Final-margin distributions/});
  if(width>1000){
   const d=await distribution.boundingBox();expect(d.y+d.height).toBeLessThan(height-70);
   const filter=await page.getByRole('button',{name:/Filter markets/}).boundingBox();expect(filter.y+filter.height).toBeLessThan(height-70);
  }
  // The exact-value route is also the keyboard/touch equivalent of brushing.
  await page.getByRole('button',{name:'Selection controls',exact:true}).click();
  await page.getByRole('menuitem',{name:'Enter a checkpoint range',exact:true}).click();
  await page.getByRole('textbox',{name:'Lowest margin',exact:true}).fill('2');
  await page.getByRole('textbox',{name:'Highest margin',exact:true}).fill('12');
  await page.getByRole('button',{name:'Apply range',exact:true}).click();
  await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Kansas City leads by 2 to 12 at halftime');
  await page.screenshot({path:info.outputPath('fan-range.png')});
  if(width>1000){
   const fan=page.getByRole('group',{name:/^\d+ highlighted paths/}).first();const rect=await fan.boundingBox();
   // Drag a second checkpoint range; each drag snaps to an actual quarter.
   await page.mouse.move(rect.x+rect.width*.66,rect.y+rect.height*.35);await page.mouse.down();
   await page.mouse.move(rect.x+rect.width*.66,rect.y+rect.height*.65,{steps:12});await page.mouse.up();
   await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('after Q3');
  }
  await page.getByRole('button',{name:/Save this view/}).click();
  await page.getByRole('textbox',{name:'View name (optional)',exact:true}).fill('Halftime window');
  await page.getByRole('button',{name:'Save view',exact:true}).click();
  if(width<1000){await page.mouse.move(180,650);await page.mouse.wheel(0,540);}
  const filter=page.getByRole('button',{name:/Filter markets/});
  await filter.click();await page.getByRole('menuitem',{name:'Travis Kelce',exact:true}).click();
  await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Travis Kelce over 3.5 receptions. All games');
  const playerMarket=page.getByRole('button',{name:/Travis Kelce over 3.5 receptions\. All games/}).first();
  await playerMarket.focus();await page.keyboard.press('ArrowDown');
  await page.screenshot({path:info.outputPath('fan-player-markets.png')});
  expect(await shell.evaluate(e=>e.isConnected)).toBe(true);expect(await page.evaluate(()=>performance.timeOrigin)).toBe(origin);
  expect(errors).toEqual([]);
 });
}
