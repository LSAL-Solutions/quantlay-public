import {test,expect} from '@playwright/test';
const button=(p,name)=>p.getByRole('button',{name,exact:true});
async function go(p,name){if(p.viewportSize().width<900){await button(p,'Open navigation').waitFor({state:'visible'});await button(p,'Open navigation').click();}await button(p,name).click();}
async function reveal(p,l,{sheet=false}={}){
 for(let i=0;i<100;i++){
  const v=p.viewportSize(),b=await l.count()?await l.first().boundingBox():null;
  if(b&&b.y>155&&b.y+b.height<v.height-70)return;
  await p.mouse.move(sheet?v.width-55:v.width*.35,v.height*.7);await p.mouse.wheel(0,b&&b.y<155?-160:160);await p.waitForTimeout(65);
 }
 throw Error('Cannot reveal '+l);
}
for(const width of [1600,390])test(`research context and player readout survive navigation ${width}`,async({page},info)=>{
 test.setTimeout(150000);await page.setViewportSize({width,height:1000});
 await page.addInitScript(()=>{
  localStorage.setItem('quantlay.appearance.v1','light');localStorage.setItem('quantlay.brandImprinted.v1','yes');
  for(const l of ['readTheGame','useGameControls','readRecordedField','readWhatHappened','useWhatIf','readTheGuild','readSupport'])localStorage.setItem(`quantlay.walkthrough.${l}.v1`,JSON.stringify({version:1,status:'complete',index:0}));
 });
 await page.route('https://api.open-meteo.com/**',r=>r.abort());
 const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});
 let documents=0;page.on('request',r=>{if(r.isNavigationRequest()&&r.frame()===page.mainFrame())documents++;});
 await page.goto('/');await expect(button(page,'Quantlay, back to the week')).toBeVisible({timeout:60000});await go(page,'Games');
 const quick=page.getByRole('button',{name:/^Total over 47\.5,/}).first();await reveal(page,quick);await quick.click();await expect(quick).toHaveAttribute('aria-current','true');
 const sutton=page.getByRole('button',{name:/^View Courtland Sutton[.,]/});await reveal(page,sutton);await sutton.click();
 await expect(page.getByRole('heading',{name:'IN A TYPICAL SAVED GAME',exact:true})).toBeAttached();
 await expect(button(page,'Matchup')).toHaveCount(0);await expect(button(page,'Markets')).toHaveCount(0);
 await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('among games where Total over 47.5');
 await expect.poll(()=>page.locator('body').ariaSnapshot()).toMatch(/of 2,?398 eligible saved games/);

 await button(page,'Close player details').click();
 await go(page,'What if');await expect(page).toHaveURL(/#\/what-if/);await expect(page.getByRole('heading',{name:'What if',exact:true})).toBeVisible();
 await go(page,'Games');await expect(page).toHaveURL(/#\/games/);await reveal(page,sutton);await sutton.click();

 await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('among games where Total over 47.5');
 await page.keyboard.press('Escape');await expect(button(page,'Close player details')).toHaveCount(0);
 const franklin=page.getByRole('button',{name:/^View Troy Franklin[.,]/});await reveal(page,franklin);await franklin.click();
 await expect(button(page,'Close player details')).toBeVisible();
 await expect.poll(()=>page.locator('body').ariaSnapshot()).toMatch(/of 2,?398 eligible saved games/);
 await expect(page.getByText('Troy Franklin',{exact:true}).first()).toBeVisible();
 await page.screenshot({path:info.outputPath('player-current-context.png')});
 await button(page,'Close player details').click();
 expect(documents).toBe(1);expect(errors).toEqual([]);
});
