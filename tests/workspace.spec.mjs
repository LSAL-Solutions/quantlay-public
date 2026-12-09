import {switchSavedGame} from './support/workspace.mjs';
import {expect,test} from '@playwright/test';
import {readFile} from 'node:fs/promises';
test.use({actionTimeout:12000});
const catalog=JSON.parse(await readFile('assets/explorer/index.json','utf8'));
const ne=catalog.games.find(g=>g.gameId==='2026_01_NE_SEA');
const world=JSON.parse(await readFile('assets/explorer/'+ne.path,'utf8'));
const matching=world.paths.filter(p=>p.margin.at(-1)>0).length;
function errorsOf(page){const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});return errors;}
async function reveal(page,locator){for(let i=0;i<70;i++){const box=await locator.count()?await locator.boundingBox():null;const v=page.viewportSize();if(box&&box.y+box.height/2>180&&box.y+box.height/2<v.height-180)return;await page.mouse.move(v.width*.7,v.height*.68);await page.mouse.wheel(0,box&&box.y<180?-260:260);await page.waitForTimeout(150);}throw Error('Outside viewport '+locator);}
async function open(page){await page.goto('/');await page.getByRole('button',{name:'Skip introduction',exact:true}).waitFor({timeout:60000});await page.getByRole('button',{name:'Skip introduction',exact:true}).click();const launch=page.getByRole('button',{name:'Explore this game',exact:true});await reveal(page,launch);await launch.click();await page.getByLabel('Switch saved game',{exact:true}).waitFor();await switchSavedGame(page,'New England at Seattle');await expect(page.getByRole('heading',{name:'New England at Seattle',exact:true})).toBeVisible();}
async function scrollThread(page, delta) {
 const head=await page.getByRole('button',{name:'Close chat',exact:true}).boundingBox();
 const input=await page.getByRole('textbox').boundingBox();
 await page.mouse.move(page.viewportSize().width/2,(head.y+head.height+input.y)/2);
 await page.mouse.wheel(0,delta);await page.waitForTimeout(140);
}
async function revealInThread(page, locator) {
 for(let i=0;i<24;i++) {
  const box=await locator.boundingBox(), head=await page.getByRole('button',{name:'Close chat',exact:true}).boundingBox(),input=await page.getByRole('textbox').boundingBox();
  if(box&&box.y>head.y+head.height+12&&box.y+box.height<input.y-12)return;
  await scrollThread(page,box&&box.y<head.y+head.height+12?-130:130);
 }
 throw Error('Cannot reveal chat action');
}
for(const mobile of [false,true])test(`selected workspace: chat sheet, scroll dismissal and player details on ${mobile?'phone':'desktop'}`,async({page})=>{
 if(mobile)await page.setViewportSize({width:390,height:844});else await page.setViewportSize({width:1600,height:1200});
 await page.emulateMedia({reducedMotion:'reduce'});const errors=errorsOf(page);await open(page);
 const chat=page.getByRole('button',{name:'Chat',exact:true}),input=page.getByRole('textbox');
 await expect(input).toHaveCount(0);
 await page.screenshot({path:`test-results/workspace-${mobile?'phone':'desktop'}-top.png`});
 await chat.click();await expect(input).toHaveCount(1);await expect(input).not.toBeFocused();
 await expect(page.getByText('What would you like to explore?',{exact:true})).toHaveCount(0);
 await input.click();await expect(input).toBeFocused();await expect(input).toHaveAttribute('autocorrect','on');await input.pressSequentially('Show the games Seattle wins.',{delay:20});await input.press('Enter');
 const pin=page.getByRole('button',{name:'Pin answer',exact:true});await expect(pin).toBeAttached();await revealInThread(page,pin);
 await pin.click();
 const show=page.getByRole('button',{name:'Show on main chart',exact:true});await revealInThread(page,show);await show.click();await expect(input).toHaveCount(0);
 await expect.poll(()=>page.evaluate(()=>window.quantlayExplorer.diagnostics().views.find(v=>v.gameId==='2026_01_NE_SEA'&&v.active)?.matching)).toBe(matching);
 await chat.click();await input.click();await input.fill('How does that compare with the book?');await page.getByRole('button',{name:'Send question',exact:true}).click();await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('No matching sportsbook price');
 await page.screenshot({path:`test-results/workspace-${mobile?'phone':'desktop'}-answer.png`});
 await page.getByRole('button',{name:/^Saved answers and history/}).click();await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('Show the games Seattle wins.');await page.getByRole('button',{name:'Close answer history',exact:true}).click();
 await input.click();await input.fill('Unsent follow-up');await scrollThread(page,-180);await expect(input).toHaveCount(1);
 await page.mouse.move(8,220);await page.mouse.wheel(0,8);await page.waitForTimeout(180);await expect(input).toHaveCount(1);
 await page.mouse.wheel(0,120);await expect(input).toHaveCount(0);
 await chat.click();await input.click();await expect(input).toHaveValue('Unsent follow-up');await input.press('Escape');await expect(input).toHaveCount(0);
 const player=page.getByRole('button',{name:'View Jaxon Smith-Njigba, 185 recorded targets in 2025',exact:true});await reveal(page,player);await player.click();
 await expect(page.getByRole('button',{name:'Close player details',exact:true})).toBeVisible();await expect(input).toHaveCount(0);await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('185 charted targets · 2025 · observed for SEA');
 await page.screenshot({path:`test-results/workspace-player-${mobile?'phone':'desktop'}.png`});
 await page.getByRole('button',{name:'Close player details',exact:true}).click();await chat.click();await input.click();await expect(input).toHaveValue('Unsent follow-up');
 await page.getByRole('button',{name:'Close chat',exact:true}).click();expect(errors).toEqual([]);
});

