import {expect,test} from '@playwright/test';
async function reveal(page,locator){
  for(let i=0;i<50;i++){
    const v=page.viewportSize(),b=await locator.count()?await locator.boundingBox():null;
    if(b&&b.y+b.height/2>195&&b.y+b.height/2<v.height-100)return;
    await page.mouse.move(v.width-4,v.height*.65);
    await page.mouse.wheel(0,b&&b.y+b.height/2<195?-280:280);await page.waitForTimeout(150);
  }
  throw Error('Control not in viewport: '+locator);
}
for(const mobile of [false,true])test(`independent first-use row, source-bound analyses and return on ${mobile?'phone':'desktop'}`,async({page})=>{
  if(mobile)await page.setViewportSize({width:390,height:844});
  await page.emulateMedia({reducedMotion:'reduce'});
  const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});
  await page.goto('/');
  const skip=page.getByRole('button',{name:'Skip introduction',exact:true});await skip.waitFor({timeout:60000});
  expect(await page.evaluate(()=>localStorage.getItem('quantlay.analysis-row.v1'))).toBeNull();
  await reveal(page,skip);await skip.click();
  await expect(page.getByText('SAVED GAME',{exact:true})).toBeAttached();
  expect(await page.evaluate(()=>localStorage.getItem('quantlay.analysis-row.v1'))).toBeNull();
  const question=page.getByRole('button',{name:'Try this question',exact:true});await reveal(page,question);
  await expect.poll(()=>page.evaluate(()=>localStorage.getItem('quantlay.analysis-row.v1'))).toBe('seen');
  // Hero dismissal did not replace the row being read.
  await expect(page.getByText('Three ways to explore',{exact:true})).toBeAttached();
  await question.click();
  await expect(page.getByRole('heading',{name:'Ask Quantlay',exact:true})).toBeVisible();
  await expect(page.getByText('2,500 of 8,192 simulated games match · 30.5%',{exact:true})).toBeVisible();
  await page.getByRole('button',{name:'See the matching games',exact:true}).click();
  await expect(page.getByRole('heading',{name:'Denver at Kansas City',exact:true})).toBeVisible();
  await expect.poll(()=>page.evaluate(()=>window.quantlayExplorer.diagnostics().views.find(v=>v.active)?.rendered?.matching)).toBe(143);
  await page.getByRole('button',{name:'Quantlay, back to the week',exact:true}).click();
  const latest=page.getByRole('button',{name:'Show latest',exact:true});await reveal(page,latest);await latest.click();
  const roles=page.getByRole('button',{name:'Compare recorded roles',exact:true});await reveal(page,roles);await roles.click();
  await expect(page.getByText('Who drew KC’s targets?',{exact:true}).last()).toBeVisible();
  await expect(page.getByText(/Historical targets among the listed charted receivers/)).toBeVisible();
  await page.getByRole('button',{name:'Close dialog',exact:true}).click();
  await page.screenshot({path:`test-results/homepage-${mobile?'phone':'desktop'}.png`});
  await page.reload();await expect(page.getByText('SAVED GAME',{exact:true})).toBeVisible({timeout:60000});
  const basics=page.getByRole('button',{name:'Explore the basics',exact:true});await reveal(page,basics);await basics.click();
  await expect(page.getByText('Three ways to explore',{exact:true})).toBeAttached();
  await expect(page.getByRole('button',{name:'Try the game explorer',exact:true})).toHaveCount(0);
  expect(errors).toEqual([]);
});
