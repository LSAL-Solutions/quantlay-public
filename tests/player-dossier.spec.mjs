import {test,expect} from '@playwright/test';
const button=(page,name)=>page.getByRole('button',{name,exact:true});
async function reveal(page,locator,sheet=true){
 for(let i=0;i<100;i++){
  const v=page.viewportSize(),b=await locator.count()?await locator.first().boundingBox():null;
  if(b&&b.y>150&&b.y+b.height<v.height-50)return;
  await page.mouse.move(sheet?v.width-50:v.width*.4,v.height*.65);
  await page.mouse.wheel(0,b&&b.y<150?-190:190);await page.waitForTimeout(80);
 }throw Error('Cannot reveal '+locator);
}
for(const [width,appearance,reduced] of [[1440,'light',false],[1440,'dark',false],[390,'light',false],[390,'dark',true]]){
 test(`continuous player dossier ${width} ${appearance} reduced=${reduced}`,async({page},info)=>{
  test.setTimeout(160000);await page.setViewportSize({width,height:width===390?844:1000});
  await page.emulateMedia({reducedMotion:reduced?'reduce':'no-preference'});
  await page.addInitScript(({appearance})=>{
   localStorage.setItem('quantlay.appearance.v1',appearance);localStorage.setItem('quantlay.brandImprinted.v1','yes');
   for(const lesson of ['readTheGame','useGameControls','readRecordedField','readWhatHappened','useWhatIf','readTheGuild','readSupport'])localStorage.setItem(`quantlay.walkthrough.${lesson}.v1`,JSON.stringify({version:1,status:'complete',index:0}));
  },{appearance});
  await page.route('https://api.open-meteo.com/**',r=>r.abort());
  const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});
  await page.goto('/');await expect(button(page,'Quantlay, back to the week')).toBeVisible({timeout:60000});
  if(width<900)await button(page,'Open navigation').click();await button(page,'Games').click();
  const player=page.getByRole('button',{name:/^View Courtland Sutton[.,]/});await reveal(page,player,false);await player.click();
  await expect(button(page,'Close player details')).toBeVisible();
  await expect(page.getByRole('heading',{name:'IN A TYPICAL SAVED GAME',exact:true})).toBeVisible();
  await expect(button(page,'Readout')).toHaveCount(0);await expect(button(page,'Matchup')).toHaveCount(0);await expect(button(page,'Markets')).toHaveCount(0);
  await expect(page.getByRole('heading',{name:'Courtland Sutton',exact:true})).toBeVisible();
  if(width>900)expect((await page.getByRole('group',{name:'player brief',exact:true}).boundingBox()).width).toBeCloseTo(520,0);
  await page.screenshot({path:info.outputPath('player-opening.png')});
  const man=page.getByRole('checkbox',{name:'Man',exact:true});await reveal(page,man);await man.click();
  await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('YARDS ON COMPLETED PASSES');
  const all=page.getByRole('checkbox',{name:'All coverage',exact:true});await all.click();
  const markets=page.getByRole('heading',{name:'AGAINST THE SAVED LINES',exact:true});await reveal(page,markets);
  await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Catches, Over 4.5, Quantlay 39 in every 100');
  await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Receiving yards, Over 43.5, Quantlay 49 in every 100');
  await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('A touchdown, Anytime, Quantlay 36 in every 100');
  await page.screenshot({path:info.outputPath('player-markets.png')});
  const compare=page.getByRole('button',{name:'Market comparison',exact:true});await reveal(page,compare);await compare.click();
  await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Quantlay 48.7%');
  await button(page,'Close player details').click();
  await expect(button(page,'Close player details')).toHaveCount(0);
  expect(errors).toEqual([]);
 });
}
