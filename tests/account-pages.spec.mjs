import {expect,test} from '@playwright/test';
test.setTimeout(150000);
const button=(p,name)=>p.getByRole('button',{name,exact:true});
async function seed(page,theme){
 await page.addInitScript(theme=>{
  localStorage.setItem('quantlay.brandImprinted.v1','yes');
  localStorage.setItem('quantlay.appearance.v1',theme);
  for(const l of ['readTheGame','useGameControls','readRecordedField','readSignIn','readAccount'])localStorage.setItem(`quantlay.walkthrough.${l}.v1`,JSON.stringify({version:1,status:'complete',index:0}));
 },theme);
 await page.route('https://api.open-meteo.com/**',r=>r.abort());
}
async function reveal(page,l){
 for(let i=0;i<65;i++){
  const r=await l.count()?await l.first().boundingBox():null,v=page.viewportSize();
  if(r&&r.y>110&&r.y+r.height<v.height-40)return;
  await page.mouse.move(v.width*.65,v.height*.7);await page.mouse.wheel(0,r&&r.y<110?-320:320);await page.waitForTimeout(100);
 }throw Error('Could not reveal '+l);
}
for(const [width,theme] of [[1440,'light'],[1440,'dark'],[390,'light'],[390,'dark']]){
 test(`sign-in and account layouts ${width} ${theme}`,async({page})=>{
  await page.setViewportSize({width,height:1100});await seed(page,theme);
  const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});
  await page.goto('/#/sign-in?from=%2Fgames%3Fgame%3D2026_01_DEN_KC');
  await page.getByRole('heading',{name:'Sign in',exact:true}).waitFor({timeout:60000});
  await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Sign-in isn’t connected yet.');
  await expect(button(page,'Continue with GitHub')).toBeDisabled();
  await page.screenshot({path:`test-results/sign-in-${width}-${theme}.png`});
  const origin=await page.evaluate(()=>performance.timeOrigin);
  await reveal(page,button(page,'Account & preferences'));await button(page,'Account & preferences').click();
  await page.getByRole('heading',{name:'Your account',exact:true}).waitFor();
  await expect(page).toHaveURL(/#\/account/);
  await page.screenshot({path:`test-results/account-${width}-${theme}.png`});
  await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('NOT ISSUED');
  // Preferences change presentation; no account is manufactured.
  const odds=page.getByRole('switch',{name:'Show equivalent odds',exact:true});
  await reveal(page,odds);await odds.click();await expect(odds).toBeChecked();
  expect(await page.evaluate(()=>JSON.parse(localStorage.getItem('quantlay.reader-preferences.v1')).equivalentOdds)).toBe(true);
  const motion=page.getByRole('switch',{name:'Reduced motion',exact:true});
  await reveal(page,motion);await motion.click();await expect(motion).toBeChecked();
  const bars=page.getByRole('checkbox',{name:'Bars',exact:true});await reveal(page,bars);await bars.click();
  expect(await page.evaluate(()=>localStorage.getItem('quantlay.mechanical-view'))).toBe('bars');
  await page.screenshot({path:`test-results/account-preferences-${width}-${theme}.png`});
  await reveal(page,button(page,'Back to Games'));await button(page,'Back to Games').click();
  await expect(page).toHaveURL(/#\/games\?game=2026_01_DEN_KC/);
  expect(await page.evaluate(()=>performance.timeOrigin)).toBe(origin);
  expect(errors).toEqual([]);
 });
}
test('header sign-in and browser history keep the nav and team rail mounted',async({page})=>{
 await page.setViewportSize({width:1440,height:1100});await seed(page,'light');
 await page.goto('/#/games?game=2026_01_DEN_KC');await button(page,'Sign in').waitFor({timeout:60000});
 const origin=await page.evaluate(()=>performance.timeOrigin);const nav=await button(page,'Games').elementHandle();
 await button(page,'Sign in').click();await expect(page).toHaveURL(/#\/sign-in/);
 await expect(button(page,'Games')).toBeVisible();expect(await nav.evaluate(e=>e.isConnected)).toBe(true);
 await reveal(page,button(page,'Account & preferences'));await button(page,'Account & preferences').click();await expect(page).toHaveURL(/#\/account/);
 await page.goBack();await expect(page).toHaveURL(/#\/sign-in/);await page.goBack();await expect(page).toHaveURL(/#\/games/);
 await page.goForward();await expect(page).toHaveURL(/#\/sign-in/);await page.goForward();await expect(page).toHaveURL(/#\/account/);
 expect(await page.evaluate(()=>performance.timeOrigin)).toBe(origin);expect(await nav.evaluate(e=>e.isConnected)).toBe(true);
});
