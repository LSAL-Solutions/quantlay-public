import {expect,test} from '@playwright/test';
for(const theme of ['light','dark']) for(const viewport of [{width:390,height:844},{width:1440,height:900},{width:844,height:390}]) {
 test.describe(`engine bridge ${theme} ${viewport.width}`,()=>{
  test.use({viewport});
  test('keeps the page ground and transfers directly to the real shell',async({page})=>{
   await page.addInitScript(theme=>localStorage.setItem('quantlay.appearance.v1',theme),theme);
   await page.route('**/*.js',r=>r.fulfill({contentType:'application/javascript',body:''}));
   await page.goto('/');
   const bridge=page.getByRole('status',{name:'Opening Quantlay'});await expect(bridge).toBeVisible();
   // No separate ring around the mark (the wordmark's own Q ring is what
   // flexes), no page skeleton, and a readout rather than a fake counter.
   await expect(page.locator('.ring,.boot-card,.boot-feed,.boot-shimmer,.boot-load,.marks')).toHaveCount(0);
   await expect(page.locator('.boot-readout')).toContainText('/ 3');
   expect(await page.evaluate(()=>document.documentElement.scrollWidth)).toBe(viewport.width);
   expect(await page.evaluate(()=>document.documentElement.dataset.appearance)).toBe(theme);
   await page.evaluate(()=>dispatchEvent(new Event('flutter-first-frame')));
   await expect(bridge).toHaveCount(0);
  });
 });
}
// Boot has its own ceiling. The eight-second failure is for a block on a page;
// a start still going at eight seconds is normal and keeps its readout.
test('a slow engine start keeps its readout, then offers an explicit retry at its own ceiling without reloading',async({page})=>{
 let documents=0;page.on('request',r=>{if(r.isNavigationRequest()&&r.frame()===page.mainFrame())documents++;});
 await page.clock.install();await page.route('**/*.js',r=>r.fulfill({contentType:'application/javascript',body:''}));
 await page.goto('/');await page.clock.fastForward(8000);
 await expect(page.getByRole('button',{name:'Retry opening Quantlay'})).toBeHidden();
 await expect(page.locator('.boot-readout')).toBeVisible();
 await page.clock.fastForward(37000);
 await expect(page.getByRole('button',{name:'Retry opening Quantlay'})).toBeVisible();
 await expect(page.locator('.boot-readout')).toBeHidden();
 expect(documents).toBe(1);
});
