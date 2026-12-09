import {expect,test} from '@playwright/test';
test.use({actionTimeout:12000});
function errorsOf(page){const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});return errors;}
async function reveal(page,locator,{sheet=false,top=215}={}){
 for(let i=0;i<75;i++){
  const b=await locator.count()?await locator.first().boundingBox():null,v=page.viewportSize();
  if(b&&b.y>top&&b.y+b.height<v.height-90)return;
  await page.mouse.move(sheet?v.width-100:v.width*.35,v.height*.65);
  await page.mouse.wheel(0,b&&b.y<top?-160:160);await page.waitForTimeout(100);
 }throw Error('Cannot reveal '+locator);
}
const diagnostics=page=>page.evaluate(()=>window.quantlayExplorer.diagnostics());
const next=page=>page.getByRole('button',{name:'Next: How this game shapes up',exact:true});
const prev=page=>page.getByRole('button',{name:'Previous: Every way this game can go',exact:true});
async function savedInputs(page){
 const mode=page.getByRole('checkbox',{name:'Saved inputs',exact:true});
 await mode.waitFor();await reveal(page,mode);await mode.click();await expect(mode).toBeChecked();
}
async function open(page,phone=false){
 await page.route('https://api.open-meteo.com/**',r=>r.abort());
 await page.setViewportSize({width:1600,height:1200});await page.goto('/');
 await page.getByRole('checkbox',{name:'Grid',exact:true}).waitFor({timeout:60000});
 await page.getByRole('button',{name:'Games',exact:true}).click();
 await page.getByRole('button',{name:'Market filters',exact:true}).waitFor();
 if(phone)await page.setViewportSize({width:320,height:1000});
}
for(const phone of [false,true])test(`matchup explorer retains real renderer and selections on ${phone?'320px phone':'desktop'}`,async({page})=>{
 const errors=errorsOf(page);if(!phone)await page.addInitScript(()=>localStorage.setItem('quantlay.appearance.v1','light'));await page.emulateMedia({reducedMotion:phone?'reduce':'no-preference'});await open(page,phone);
 const win=page.getByRole('checkbox',{name:'Kansas City wins',exact:true});await reveal(page,win);await win.click();
 const choose=page.getByRole('button',{name:'Next matching path',exact:true});
 // Use the existing path arrows, not a test-only renderer mutation.
 const arrow=await choose.count()?choose:page.getByRole('button',{name:/Next.*path/i}).first();
 await reveal(page,arrow);await arrow.click();
 await expect.poll(async()=> (await diagnostics(page)).views.find(v=>v.active)?.selected??null).not.toBeNull();
 const initialDiagnostics=await diagnostics(page);
 const before=initialDiagnostics.views.find(v=>v.active);
 expect(before.selected).not.toBeNull();expect(before.matching).toBeLessThan(512);
 await reveal(page,next(page));await next(page).click();await savedInputs(page);
 await expect(page.getByText('Kansas City’s attack',{exact:true})).toBeAttached();
 await expect(page.getByRole('button',{name:'Market filters',exact:true})).toHaveCount(0);
 await expect(next(page)).toBeDisabled();await expect(prev(page)).toBeEnabled();
 const hidden=(await diagnostics(page)).views.find(v=>v.id===before.id);expect(hidden).toBeTruthy();expect(hidden.active).toBe(false);
 await page.waitForTimeout(550);expect((await diagnostics(page)).views.find(v=>v.id===before.id).frames).toBe(hidden.frames);
 await reveal(page,page.getByRole('heading',{name:'How this game shapes up',exact:true}));
 await page.screenshot({path:`test-results/matchup-${phone?'phone':'desktop'}-top.png`});
 const reverse=page.getByRole('radio',{name:'DEN offense vs KC defense',exact:true});await reveal(page,reverse);await reverse.click();
 await expect(page.getByText('Denver’s attack',{exact:true})).toBeAttached();
 const inspect=page.getByRole('button',{name:'Inspect matchup',exact:true});await reveal(page,inspect);await inspect.click();
 await expect(page.getByRole('group',{name:'matchup brief',exact:true})).toBeVisible();
 await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('League drive-ending composition');
 const prepare=page.getByRole('button',{name:'Prepare a question',exact:true});await reveal(page,prepare,{sheet:true});await prepare.click();
 const input=page.getByRole('textbox');await input.click();await expect(input).toHaveValue('Explain this matchup signature');
 await expect(page.getByRole('button',{name:'Send question',exact:true})).toBeEnabled();
 await page.getByRole('button',{name:'Close chat',exact:true}).click();
 await reveal(page,prev(page));await prev(page).click();await expect(page.getByRole('button',{name:'Market filters',exact:true})).toBeAttached();
 const restored=(await diagnostics(page)).views.find(v=>v.active);
 expect(restored.id).toBe(before.id);expect(restored.snapshotKey).toBe(before.snapshotKey);expect(restored.selected).toBe(before.selected);expect(restored.matching).toBe(before.matching);expect(restored.domain).toEqual(before.domain);
 await expect(prev(page)).toBeDisabled();
 // A drag on the actual chart remains a chart gesture.
 const chart=page.locator(`[data-selected-ordinal="${before.selected}"]`).last();
 const box=await chart.boundingBox();
 if(box){await reveal(page,chart);const b=await chart.boundingBox();await page.mouse.move(b.x+b.width*.75,b.y+b.height*.5);await page.mouse.down();await page.mouse.move(b.x+b.width*.3,b.y+b.height*.5,{steps:12});await page.mouse.up();}
 await expect(page.getByRole('button',{name:'Market filters',exact:true})).toBeAttached();
 await reveal(page,next(page));await next(page).click();await savedInputs(page);await expect(page.getByText('Denver’s attack',{exact:true})).toBeAttached();
 const after=await diagnostics(page);expect(after.created).toBe(initialDiagnostics.created);expect(after.views.map(v=>v.id)).toEqual(initialDiagnostics.views.map(v=>v.id));
 await page.screenshot({path:`test-results/matchup-${phone?'phone':'desktop'}-return.png`});expect(errors).toEqual([]);
});

test('shape study opens on second view, shows sample label, supports choices and finite keyboard navigation',async({page})=>{
 const errors=errorsOf(page);await page.setViewportSize({width:1200,height:1100});await page.goto('/');
 const launch=page.getByRole('button',{name:'Matchup shape study',exact:true});await launch.waitFor({timeout:60000});await launch.click();
 await expect(page.getByRole('img',{name:/Illustrative comparison: Kansas City offense and Denver defense/})).toBeAttached();await expect(next(page)).toBeDisabled();
 await expect(page.getByText('ILLUSTRATIVE SAMPLE · fictional geometry, mechanisms and trajectories',{exact:true})).toBeVisible();
 const replay=page.getByRole('button',{name:'Replay change',exact:true});await reveal(page,replay);await replay.click();await page.waitForTimeout(700);
 await page.screenshot({path:'test-results/matchup-study.png'});
 await reveal(page,prev(page),{top:120});await prev(page).focus();await page.keyboard.press('Enter');
 await expect(page.getByText('Twelve illustrative trajectories · placeholder study of the functioning path explorer',{exact:true})).toBeVisible();
 await expect(prev(page)).toBeFocused();await expect(prev(page)).toBeDisabled();await next(page).focus();await page.keyboard.press('Enter');
 await expect(page.getByRole('img',{name:/Illustrative comparison: Kansas City offense and Denver defense/})).toBeAttached();expect(errors).toEqual([]);
});

test('unfinished market draft survives the carousel and a new game invalidates matchup detail',async({page})=>{
 const errors=errorsOf(page);await page.emulateMedia({reducedMotion:'reduce'});await open(page);
 const filters=page.getByRole('button',{name:'Market filters',exact:true});await reveal(page,filters);await filters.click();
 const custom=page.getByRole('button',{name:'Build a custom question',exact:true});await reveal(page,custom);await custom.click();
 const threshold=page.getByRole('textbox',{name:'Custom threshold',exact:true});await reveal(page,threshold);await threshold.click();await threshold.press('ControlOrMeta+A');await threshold.pressSequentially('53.5',{delay:35});await threshold.press('Tab');await expect(threshold).toHaveValue('53.5');
 const before=(await diagnostics(page)).views.find(v=>v.active);
 await reveal(page,next(page));await next(page).click();await savedInputs(page);await expect(threshold).toHaveCount(0);
 await prev(page).click();await reveal(page,threshold);await threshold.click();await expect(threshold).toHaveValue('53.5');
 const after=(await diagnostics(page)).views.find(v=>v.active);expect(after.id).toBe(before.id);expect(after.matching).toBe(before.matching);
 await reveal(page,next(page));await next(page).click();await savedInputs(page);
 const inspect=page.getByRole('button',{name:'Inspect matchup',exact:true});await reveal(page,inspect);await inspect.click();await expect(page.getByRole('group',{name:'matchup brief',exact:true})).toBeVisible();
 await page.getByRole('button',{name:'Close brief',exact:true}).click();
 const game=page.getByRole('button',{name:'Green Bay at Minnesota, week 1',exact:true});await game.click();
 await expect(page.getByRole('button',{name:'Market filters',exact:true})).toBeAttached();
 await reveal(page,next(page));await next(page).click();await savedInputs(page);await expect(page.getByText('Minnesota’s attack',{exact:true})).toBeAttached();
 await expect(page.getByText('Kansas City’s attack',{exact:true})).toHaveCount(0);expect(errors).toEqual([]);
});


test('reference preview opens in the explorer with both bodies, mechanisms, and independent saved-data mode',async({page})=>{
 const errors=errorsOf(page);await open(page);
 await reveal(page,next(page));await next(page).click();
 await expect(page.getByText('Illustrative preview · not a DEN–KC forecast',{exact:true})).toBeAttached();
 await expect(page.getByRole('img',{name:/Illustrative comparison: Kansas City offense and Denver defense/})).toBeAttached();
 await expect(page.getByText('Less room for the deep ball.',{exact:true})).toBeAttached();
 await reveal(page,page.getByRole('heading',{name:'How this game shapes up',exact:true}));
 await page.screenshot({path:'test-results/matchup-reference-preview-top.png'});
 const coverage=page.getByRole('button',{name:'Coverage Middle windows',exact:true});await reveal(page,coverage);await coverage.click();
 await expect(page.getByText('Tighter windows over the middle.',{exact:true})).toBeAttached();
 const front=page.getByRole('button',{name:'Run front Outside space',exact:true});await front.click();
 await expect(page.getByText('A different route to the outside.',{exact:true})).toBeAttached();
 await page.screenshot({path:'test-results/matchup-reference-preview-choices.png'});
 await reveal(page,prev(page));await prev(page).click();await next(page).click();
 await expect(page.getByText('A different route to the outside.',{exact:true})).toBeAttached();
 await savedInputs(page);await expect(page.getByText('Kansas City’s attack',{exact:true})).toBeAttached();
 await expect(page.getByRole('button',{name:'Coverage Middle windows',exact:true})).toHaveCount(0);
 const illustration=page.getByRole('checkbox',{name:'Illustrative preview',exact:true});await illustration.click();
 await page.setViewportSize({width:320,height:1100});await page.emulateMedia({reducedMotion:'reduce'});
 const reverse=page.getByRole('radio',{name:'DEN offense vs KC defense',exact:true});await reveal(page,reverse);await reverse.click();
 await expect(page.getByRole('img',{name:/Illustrative comparison: Denver offense and Kansas City defense/})).toBeAttached();
 await expect(page.getByText('Less room for the deep ball.',{exact:true})).toBeAttached();
 const replay=page.getByRole('button',{name:'Replay change',exact:true});await reveal(page,replay);await replay.click();
 await page.screenshot({path:'test-results/matchup-reference-preview-phone.png'});
 expect(errors).toEqual([]);
});
