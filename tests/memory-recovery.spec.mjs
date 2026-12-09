import {test, expect} from '@playwright/test';

test('recovery starts no Flutter engine or population before the reader chooses', async ({page}) => {
  const requests=[]; page.on('request',r=>requests.push(r.url()));
  await page.route('**/*.js*',r=>r.fulfill({contentType:'application/javascript',body:''}));
  await page.addInitScript(()=>localStorage.setItem('quantlay.session.v1',JSON.stringify({state:'open',at:Date.now()})));
  await page.goto('/#/games?game=2026_03_LA_DEN');
  await expect(page.locator('.boot-recovery')).toBeVisible();
  expect(requests.some(x=>/flutter_bootstrap|canvaskit|\/markets\//.test(x))).toBe(false);
  await page.getByRole('button',{name:'Reopen the last page'}).click();
  await expect.poll(()=>requests.filter(x=>x.includes('flutter_bootstrap')).length).toBe(1);
  expect(new URL(page.url()).hash).toBe('#/games?game=2026_03_LA_DEN');
});

test('a live tab answers the check so a second tab opens normally',async({context})=>{
  await context.route('**/*.js*',r=>r.fulfill({contentType:'application/javascript',body:''}));
  const first=await context.newPage();await first.goto('/');
  await expect(first.locator('script[src="flutter_bootstrap.js"]')).toHaveCount(1);
  const second=await context.newPage();await second.goto('/');
  await expect(second.locator('script[src="flutter_bootstrap.js"]')).toHaveCount(1);
  await expect(second.locator('.boot-recovery')).toBeHidden();
});

test('a stale marker opens normally',async({page})=>{
  await page.route('**/*.js*',r=>r.fulfill({contentType:'application/javascript',body:''}));
  await page.addInitScript(()=>localStorage.setItem('quantlay.session.v1',JSON.stringify({state:'open',at:Date.now()-13*3600000})));
  await page.goto('/');await expect(page.locator('script[src="flutter_bootstrap.js"]')).toHaveCount(1);
});
