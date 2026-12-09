import {test,expect} from '@playwright/test';
const button=(page,name)=>page.getByRole('button',{name,exact:true});
async function reveal(page,target,x=190){
  for(let i=0;i<35;i++){
    const box=await target.boundingBox(),height=page.viewportSize().height;
    if(box&&box.y>55&&box.y+box.height<height-35)return;
    await page.mouse.move(x,height*.62);
    await page.mouse.wheel(0,box&&box.y<55?-260:260);await page.waitForTimeout(130);
  }
  throw new Error('Cannot reveal '+target);
}
test('Builds edits, evaluates, restores and adapts without changing the open game',async({page})=>{
  test.setTimeout(180000);
  const errors=[];
  page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});
  await page.addInitScript(()=>{localStorage.setItem('quantlay.brandImprinted.v1','yes');localStorage.setItem('quantlay.appearance.v1','dark');});
  await page.route('https://api.open-meteo.com/**',r=>r.abort());
  await page.route('https://quantlay-feed.test/**',r=>r.fulfill({contentType:'application/json',body:JSON.stringify({object:'QuantlayLiveFeedV1',lastSuccessAt:new Date().toISOString(),healthy:true,freshForSeconds:120,reports:[],scores:[],prices:[]})}));
  await page.setViewportSize({width:1440,height:1100});await page.goto('/');
  await button(page,'Games').waitFor({timeout:60000});await button(page,'Games').click();
  await page.getByRole('heading',{name:'Denver at Kansas City',exact:true}).waitFor();
  await expect.poll(()=>page.getByRole('group',{name:/^Game updates/}).ariaSnapshot()).toContain('Sample updates · Preview');
  await button(page,'Builds').click();await expect(page.getByText('Bring your research together.',{exact:true})).toBeVisible();
  await button(page,'New').click();const buildName=page.getByRole('textbox',{name:'Build name',exact:true});await buildName.click();await buildName.press('ControlOrMeta+A');await buildName.pressSequentially('KC & total study',{delay:15});
  await expect.poll(()=>page.evaluate(()=>{const x=JSON.parse(localStorage.getItem('quantlay.research-builds.v1.guest'));return x.builds.find(b=>b.id===x.activeId).name;})).toBe('KC & total study');
  await button(page,'Add outcome').click();
  const line=page.getByRole('textbox',{name:'Custom threshold',exact:true});await line.waitFor();await line.fill('47.5');
  await reveal(page,button(page,'Add condition'),720);await button(page,'Add condition').click();
  await reveal(page,button(page,'Use in build'),720);await button(page,'Use in build').click();
  await reveal(page,button(page,'Evaluate'));await button(page,'Evaluate').click();
  await expect(page.getByText(/Evaluated · revision/).first()).toBeAttached();
  await page.screenshot({path:'docs/evidence/builds/desktop-editor.png'});
  const data=await page.evaluate(()=>JSON.parse(localStorage.getItem('quantlay.research-builds.v1.guest')));
  const draft=data.builds.find(b=>b.id===data.activeId);expect(draft.name).toBe('KC & total study');expect(draft.clauses[0].definition.line).toBe(47.5);expect(draft.evaluation.denominator).toBe(8192);
  await page.mouse.move(1200,750);await page.mouse.wheel(0,300);await expect(button(page,'Close builds')).toBeVisible();
  await page.setViewportSize({width:834,height:1112});await expect(button(page,'Close builds')).toBeVisible();
  await page.screenshot({path:'docs/evidence/builds/tablet-editor.png'});
  await page.setViewportSize({width:390,height:844});await expect(button(page,'Close builds')).toBeVisible();
  await page.screenshot({path:'docs/evidence/builds/phone-editor.png'});
  await page.keyboard.press('Escape');await expect(button(page,'Close builds')).toHaveCount(0);
  const builds=button(page,'Builds');await reveal(page,builds,200);await builds.click();
  await page.getByRole('textbox',{name:'Build name',exact:true}).click();
  await expect(page.getByRole('textbox',{name:'Build name',exact:true})).toHaveValue('KC & total study');
  await page.setViewportSize({width:1440,height:1100});
  await reveal(page,button(page,'Readout, charts & paths'));await button(page,'Readout, charts & paths').click();
  await expect(page.getByText('Build readout',{exact:true})).toBeVisible();
  await page.screenshot({path:'docs/evidence/builds/readout.png'});
  await page.getByRole('checkbox',{name:'Charts',exact:true}).click();await expect(page.getByText('Where these games finish',{exact:true})).toBeAttached();
  await page.getByRole('checkbox',{name:'Paths',exact:true}).click();await expect(page.getByText(/First matching paths in saved order/)).toBeVisible();
  await button(page,'Back').click();await expect(button(page,'Close builds')).toBeVisible();
  await reveal(page,button(page,'Ask Quantlay'));await button(page,'Ask Quantlay').click();
  await expect(page.getByRole('checkbox',{name:`KC & total study · r${draft.revision}`,exact:true})).toBeVisible();
  await button(page,'Close chat').click();await expect(button(page,'Close builds')).toBeVisible();
  await page.reload();await button(page,'Games').waitFor({timeout:60000});await button(page,'Games').click();await button(page,'Builds').click();
  await page.getByRole('textbox',{name:'Build name',exact:true}).click();
  await expect(page.getByRole('textbox',{name:'Build name',exact:true})).toHaveValue('KC & total study');
  expect(errors).toEqual([]);
});
