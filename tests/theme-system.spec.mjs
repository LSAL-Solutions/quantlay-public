import {test,expect} from '@playwright/test';
const lessons=['readTheGame','useGameControls','readRecordedField','readWhatHappened','useWhatIf','readTheGuild','readSupport','readTheModel','readSignIn','readAccount'];
for(const [width,theme] of [[1440,'light'],[1440,'dark'],[390,'light'],[390,'dark']]){
 test(`shared theme across destinations ${width} ${theme}`,async({page},info)=>{
  test.setTimeout(180000);
  await page.setViewportSize({width,height:1100});
  await page.addInitScript(({theme,lessons})=>{
   localStorage.setItem('quantlay.brandImprinted.v1','yes');
   localStorage.setItem('quantlay.appearance.v1',theme);
   for(const l of lessons)localStorage.setItem(`quantlay.walkthrough.${l}.v1`,JSON.stringify({version:1,status:'complete',index:0}));
  },{theme,lessons});
  await page.route('https://api.open-meteo.com/**',r=>r.abort());
  const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});
  await page.goto('/#/games?game=2026_01_DEN_KC');
  const brand=page.getByRole('button',{name:'Quantlay, back to the week',exact:true});
  await brand.waitFor({timeout:60000});
  const shell=await brand.elementHandle(),origin=await page.evaluate(()=>performance.timeOrigin);
  const pages=[
   ['games','/games?game=2026_01_DEN_KC','8,192'],
   ['what-if','/what-if','Build around your team'],
   ['review','/what-happened','What happened'],
   ['guild','/guild','The house has infrastructure'],
   ['support','/support','Give the work more room'],
   ['model','/model','The model'],
   ['sign-in','/sign-in','Keep what you find'],
   ['account','/account','Your account'],
   ['week','/','8,192'],
  ];
  for(const [name,route,copy] of pages){
   await page.evaluate(route=>{location.hash=route;},route);
   await expect.poll(()=>page.locator('body').ariaSnapshot(),{timeout:30000}).toContain(copy);
   await page.waitForTimeout(650);
   expect(await shell.evaluate(e=>e.isConnected)).toBe(true);
   expect(await page.evaluate(()=>performance.timeOrigin)).toBe(origin);
   await page.screenshot({path:info.outputPath(`${name}-${theme}-${width}.png`)});
   expect(errors,`${name} must lay out without framework exceptions`).toEqual([]);
  }
 });
}
