import {expect,test} from '@playwright/test';
test.use({actionTimeout:15000});test.setTimeout(180000);
async function reveal(page,locator,{sheet=true}={}){
 for(let i=0;i<90;i++){
  const b=await locator.count()?await locator.first().boundingBox():null,v=page.viewportSize();
  const chat=await button(page,'Close chat').count()?await button(page,'Close chat').boundingBox():null;
  const input=chat?await page.getByRole('textbox').boundingBox():null;
  const top=chat?chat.y+chat.height+5:120,bottom=input?input.y-5:v.height-12;
  if(b&&b.y>top&&b.y+b.height<bottom)return;
  await page.mouse.move(chat?v.width*.5:sheet?v.width-65:v.width*.35,chat?(top+bottom)/2:v.height*.65);
  await page.mouse.wheel(0,b&&b.y<top?-160:160);await page.waitForTimeout(100);
 }throw Error('Cannot reveal '+locator);
}
async function open(page){
 await page.addInitScript(()=>{localStorage.setItem('quantlay.brandImprinted.v1','yes');for(const lesson of ['readTheGame','useGameControls','readRecordedField','readWhatHappened','useWhatIf','readTheGuild','readSupport'])localStorage.setItem(`quantlay.walkthrough.${lesson}.v1`,JSON.stringify({version:1,status:'complete',index:0}));});
 await page.route('https://api.open-meteo.com/**',r=>r.abort());
 await page.setViewportSize({width:1600,height:1100});await page.goto('/');
 await page.getByRole('button',{name:'Games',exact:true}).waitFor({timeout:60000});await page.getByRole('button',{name:'Games',exact:true}).click();
 const player=page.getByRole('button',{name:/^View Courtland Sutton[.,]/});
 await player.waitFor();await reveal(page,player,{sheet:false});await player.click();
 await page.getByRole('heading',{name:'IN A TYPICAL SAVED GAME',exact:true}).waitFor({timeout:30000});
}
function errors(page){const e=[];page.on('pageerror',x=>e.push(x.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))e.push(m.text());});return e;}
const button=(page,name)=>page.getByRole('button',{name,exact:true});
async function click(page,name){const l=button(page,name);await reveal(page,l);await l.click();}

test('player modal: real data, conditional comparison, expansion, chapters and returning from paths',async({page})=>{
 const e=errors(page);await page.addInitScript(()=>localStorage.setItem('quantlay.appearance.v1','light'));await open(page);
 await page.screenshot({path:'test-results/player-analysis-desktop.png'});
 // A modal player reader blocks outside scrolling and retains keyboard focus.
 await page.mouse.move(100,600);await page.mouse.wheel(0,500);await expect(button(page,'Close player details')).toBeVisible();
 await button(page,'Close player details').focus();await page.keyboard.press('Tab');
 expect(await page.evaluate(()=>document.activeElement.closest('flt-semantics')?.textContent??document.activeElement.getAttribute('aria-label')??'')).not.toMatch(/^Games$/);
 await click(page,'Conditions');
 const cohort=page.getByRole('button',{name:'Existing-game cohort All eligible saved games',exact:true});await reveal(page,cohort);await cohort.click();await page.getByRole('menuitem',{name:'Among KC wins',exact:true}).click();
 const historical=page.getByRole('button',{name:'One historical situation Full 2025 sample',exact:true});await reveal(page,historical);await historical.click();await page.getByRole('menuitem',{name:'Offense trailing',exact:true}).click();
 await click(page,'Apply conditions');
 await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('among games where KC −6.5 and KC wins');
 const zone=page.getByRole('checkbox',{name:'Zone',exact:true});await reveal(page,zone);await zone.click();
 await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Offense trailing');
 await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('46 targets');
 const gains=page.getByRole('heading',{name:'YARDS ON COMPLETED PASSES',exact:true});await reveal(page,gains);
 await click(page,'Expand analysis');
 await expect.poll(async()=> (await page.getByRole('group',{name:'player brief',exact:true}).boundingBox())?.width??0).toBeGreaterThan(1198);
 await reveal(page,gains);const bounds=await gains.boundingBox();expect(bounds.y).toBeGreaterThan(100);expect(bounds.y).toBeLessThan(page.viewportSize().height-40);
 await page.screenshot({path:'test-results/player-analysis-matchup-expanded.png'});

 await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('among games where KC −6.5 and KC wins');
 await click(page,'Show matching game paths');
 await expect(button(page,'Back to player analysis')).toBeVisible();
 await expect(page.getByRole('group',{name:'path brief',exact:true})).toHaveCount(1);
 await button(page,'Back to player analysis').click();
 await expect(button(page,'Collapse analysis')).toBeAttached();
 await click(page,'Inspect saved outcomes');await click(page,'Next outcome bin');await page.keyboard.press('Escape');
 await expect(button(page,'Close player details')).toBeVisible();await expect(button(page,'Clear inspection')).toHaveCount(0);
 await button(page,'Close player details').click();await expect(button(page,'Close player details')).toHaveCount(0);
 const player=page.getByRole('button',{name:/^View Courtland Sutton[.,]/});await reveal(page,player,{sheet:false});await player.click();
 await expect(button(page,'Collapse analysis')).toBeAttached();await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('among games where KC −6.5 and KC wins');
 expect(e).toEqual([]);
});

test('player analysis survives phone resize, exact custom editing, analyst handoff and What if navigation',async({page})=>{
 const e=errors(page);await page.emulateMedia({reducedMotion:'reduce'});await open(page);await click(page,'Expand analysis');await page.setViewportSize({width:390,height:844});
 await page.screenshot({path:'test-results/player-analysis-phone.png'});
 await click(page,'Edit player question');
 const threshold=page.getByRole('textbox',{name:/Exact custom threshold/});await reveal(page,threshold);await threshold.fill('4.5');
 await click(page,'Cancel');
 await click(page,'Ask about this player');
 const draft=page.getByRole('textbox');await draft.waitFor();await draft.click();await expect(draft).toHaveValue('Explain this player');
 await button(page,'Send question').click();await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Exact retained frequency; fixed personnel.');
 await click(page,'Open player analysis');await expect(button(page,'Close player details')).toBeVisible();
 await click(page,'Change inputs in What if →');
 const composer=page.getByRole('textbox',{name:'Build your What-if view',exact:true});await composer.click();await expect(composer).toHaveValue('Explore a change for Courtland Sutton in Denver at Kansas City.');
 await expect(button(page,'Close player details')).toHaveCount(0);expect(e).toEqual([]);
});
