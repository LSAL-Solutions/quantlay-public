import {expect, test} from '@playwright/test';
test.use({actionTimeout: 12000});

function errorsOf(page) {
  const errors=[];
  page.on('pageerror', e=>errors.push(e.message));
  page.on('console', m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text())) errors.push(m.text());});
  return errors;
}

test('first scroll imprints the brand; the shared header survives resize and reload', async ({page})=>{
  const errors=errorsOf(page);
  await page.goto('/');
  await page.getByRole('checkbox',{name:'Grid',exact:true}).waitFor({timeout:60000});
  await expect(page.getByText('NFL game simulator',{exact:true})).toBeVisible();
  await page.mouse.move(1250,800);
  await page.mouse.wheel(0,340);
  await expect.poll(()=>page.evaluate(()=>localStorage.getItem('quantlay.brandImprinted.v1'))).toBe('yes');
  const brand=page.getByRole('button',{name:'Quantlay, back to the week',exact:true});
  await expect(brand).toBeVisible();
  await page.getByRole('button',{name:'Games',exact:true}).click();
  await page.getByLabel('Switch saved game',{exact:true}).waitFor();
  await expect(page.getByRole('button',{name:'Settings',exact:true})).toBeVisible();
  await expect(page.getByRole('button',{name:'User',exact:true})).toBeVisible();
  const feed=page.getByRole('group',{name:/^Latest updates/});
  const nav=page.getByLabel('Primary navigation',{exact:true});
  await expect(feed).toBeVisible();
  const a=await feed.boundingBox(), b=await nav.boundingBox();
  expect(Math.abs(a.x-b.x)).toBeLessThan(2);
  expect(Math.abs(a.width-b.width)).toBeLessThan(2);
  expect(a.y).toBeGreaterThan(b.y+b.height-1);
  await page.screenshot({path:'test-results/live-header-desktop.png'});
  await page.setViewportSize({width:390,height:844});
  await page.getByRole('button',{name:'Open navigation',exact:true}).click();
  await expect(page.getByText('What happened',{exact:true})).toBeVisible();
  await page.screenshot({path:'test-results/live-header-phone-menu.png'});
  await page.keyboard.press('Escape');
  await expect(page.getByText('What happened',{exact:true})).toHaveCount(0);
  await expect(page.getByRole('button',{name:'Open navigation',exact:true})).toBeFocused();
  await brand.click();
  await page.reload();
  await brand.waitFor({timeout:60000});
  await expect(page.getByText('NFL game simulator',{exact:true})).toHaveCount(0);
  await page.screenshot({path:'test-results/live-header-phone.png'});
  expect(errors).toEqual([]);
});

test('live preview is isolated and new reports wait for acknowledgement',async({page})=>{
  const errors=errorsOf(page);
  await page.goto('/');
  await page.getByRole('button',{name:'Live feed preview',exact:true}).click({timeout:60000});
  await expect(page.getByText('SAMPLE DATA · ISOLATED PREVIEW',{exact:true})).toBeVisible();
  await page.getByRole('button',{name:'Queue sample report',exact:true}).click();
  await expect(page.getByText('Sample update 1',{exact:true})).toHaveCount(0);
  // The preview includes both game and availability panels, sharing a feed.
  await page.getByRole('button',{name:'1 new update',exact:true}).first().click();
  await expect(page.getByText('Sample update 1',{exact:true}).first()).toBeVisible();
  await page.getByRole('button',{name:'Change sample score',exact:true}).click();
  await expect(page.getByRole('button',{name:/DEN 3, KC 14/})).toBeVisible();
  await page.getByRole('button',{name:'Toggle delayed source',exact:true}).click();
  await expect(page.getByRole('button',{name:/DEN 3, KC 14, Delayed/})).toBeVisible();
  await page.screenshot({path:'test-results/live-preview-desktop.png'});
  await page.setViewportSize({width:390,height:844});
  await page.screenshot({path:'test-results/live-preview-phone.png'});
  await page.getByRole('button',{name:'Back',exact:true}).click();
  await expect(page.getByRole('group',{name:/^Latest updates[\s\S]*News unavailable/})).toBeVisible();
  expect(errors).toEqual([]);
});
