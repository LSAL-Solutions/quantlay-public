import {expect,test} from '@playwright/test';
test.use({actionTimeout:12000});
function errorsOf(page){const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});return errors;}
async function reveal(page,locator){for(let i=0;i<80;i++){const box=await locator.count()?await locator.boundingBox():null;const v=page.viewportSize();if(box&&box.y>190&&box.y+box.height<v.height-110)return;const inSheet=await page.getByRole('button',{name:'Close brief',exact:true}).count();await page.mouse.move(inSheet?v.width-200:v.width*.70,v.height*.65);await page.mouse.wheel(0,box&&box.y<190?-220:220);await page.waitForTimeout(100);}throw Error('Could not reveal '+locator);}
for(const mobile of [false,true])test(`attack brief, player rows, evidence chat and return ${mobile?'phone':'desktop'}`,async({page})=>{
 const errors=errorsOf(page);
 await page.route('https://api.open-meteo.com/**',r=>r.abort());
 await page.goto('/');await page.getByRole('checkbox',{name:'Grid',exact:true}).waitFor({timeout:60000});
 await page.getByRole('button',{name:'Games',exact:true}).click();await page.getByLabel('Switch saved game',{exact:true}).waitFor();
 if(mobile)await page.setViewportSize({width:390,height:844});
 await page.emulateMedia({reducedMotion:mobile?'reduce':'no-preference'});
 const lane=page.getByRole('button',{name:/^Left tackle\. Denver/});await reveal(page,lane);await lane.focus();await page.keyboard.press('Enter');
 await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('52/444');
 const open=page.getByRole('button',{name:'Explore Denver’s attack',exact:true});await reveal(page,open);
 const original=(await open.boundingBox()).y;
 await page.screenshot({path:`test-results/attack-cards-${mobile?'phone':'desktop'}.png`});
 await open.click();await expect(page.getByRole('button',{name:'Close brief',exact:true})).toBeVisible();
 await page.getByRole('button',{name:'Close brief',exact:true}).click();
 await expect(open).toBeVisible();expect(Math.abs((await open.boundingBox()).y-original)).toBeLessThan(3);
 const pass=page.getByRole('button',{name:'Explore the pass',exact:true});await reveal(page,pass);await pass.click();
 await expect(page.getByRole('button',{name:'Close brief',exact:true})).toBeVisible();
 await page.screenshot({path:`test-results/attack-brief-${mobile?'phone':'desktop'}.png`});
 const deep=page.getByRole('group',{name:'attack brief',exact:true}).getByRole('button',{name:/^Deep · 79/});await reveal(page,deep);await deep.click();
 await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('79/642');
 const ask=page.getByRole('button',{name:'Ask about this',exact:true});await reveal(page,ask);await ask.click();
 const input=page.getByRole('textbox',{name:'Ask about this game',exact:true});await expect(input).toBeVisible();
 await input.click();await expect(input).toHaveAttribute('autocorrect','on');await expect(input).toHaveValue('Explain this attack');
 await page.getByRole('button',{name:'Send question',exact:true}).click();
 await expect.poll(()=>page.locator('body').ariaSnapshot()).toContain('79/642');
 await page.screenshot({path:`test-results/attack-chat-${mobile?'phone':'desktop'}.png`});
 await page.getByRole('button',{name:'Close chat',exact:true}).click();
 expect(errors).toEqual([]);
});
