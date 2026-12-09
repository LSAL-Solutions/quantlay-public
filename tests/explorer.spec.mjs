import { expect, test } from '@playwright/test';
import { readFile } from 'node:fs/promises';

const catalog = JSON.parse(await readFile('assets/explorer/index.json', 'utf8'));
const lead = catalog.games.find(m => m.gameId === '2026_01_DEN_KC');
const diagnostics = page => page.evaluate(() => window.quantlayExplorer.diagnostics());
async function scrollTo(page, locator, direction = 1) {
  // Flutter scrolls its canvas; DOM scrollIntoView cannot move that viewport.
  for (let step = 0; step < 32; step++) {
    const viewport = page.viewportSize();
    const box = await locator.count() ? await locator.boundingBox() : null;
    if (box) {
      const center = box.y + box.height / 2;
      if (center > 195 && center < viewport.height - 100) {
        await expect(locator).toBeVisible();
        return;
      }
      direction = center < 195 ? -1 : 1;
    }
    await page.mouse.move(viewport.width * .5, viewport.height * .6);
    await page.mouse.wheel(0, direction * 260);
    await page.waitForTimeout(350);
  }
  throw new Error('Flutter control did not enter the usable viewport: ' + locator);
}
function errorsOf(page) {
  const errors = [];
  page.on('pageerror', e => errors.push(e.message));
  page.on('console', m => { if (/RenderFlex overflowed|EXCEPTION CAUGHT/.test(m.text())) errors.push(m.text()); });
  return errors;
}
async function open(page) {
  await page.goto('/#/week');
  await expect(page.getByRole('button', { name: 'Try the game explorer', exact: true })).toBeVisible({timeout:60000});
  await expect.poll(async () => (await diagnostics(page)).views.length).toBe(1);
}
for (const mobile of [false, true]) {
  test(`real trajectories, linked reads, path detail and pin on ${mobile ? 'mobile' : 'desktop'}`, async ({page}) => {
    if (mobile) await page.setViewportSize({width:390,height:844});
    const errors = errorsOf(page);
    await page.emulateMedia({reducedMotion: 'reduce'});
    await open(page);
    const initial = (await diagnostics(page)).views[0];
    expect(initial.paths).toBe(512);
    expect(initial.segments).toBe(2560);
    expect(initial.snapshotKey).toContain(lead.sha256);
    const over = page.getByRole('checkbox', {name:'Total over 47.5',exact:true});
    await scrollTo(page, over);
    await over.click();
    await expect.poll(async () => (await diagnostics(page)).views[0].rendered?.matching).toBe(150);
    const count = page.locator('flt-semantics').getByText('2,398 of 8,192 retained paths match Total over 47.5', {exact:true});
    await scrollTo(page, count);
    const next = page.getByRole('button',{name:'Next matching path',exact:true});
    await scrollTo(page, next);
    await next.click();
    await page.getByRole('button',{name:'Pin path',exact:true}).click();
    await expect.poll(async () => (await diagnostics(page)).views[0].rendered?.pinned).toBe(0);
    let view = (await diagnostics(page)).views[0];
    expect(view.id).toBe(initial.id);
    expect(view.selected).toBe(0);
    expect(view.pinned).toBe(0);
    await scrollTo(page, page.getByRole('button',{name:'Open one of these games',exact:true}), -1);
    await page.getByRole('button',{name:'Open one of these games',exact:true}).click();
    await expect(page.getByRole('heading',{name:'One possible game',exact:true})).toBeVisible();
    await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('Path 0000');
    expect((await diagnostics(page)).views[0].active).toBe(false);
    await page.getByRole('button',{name:'Close path summary',exact:true}).click();
    await scrollTo(page, over);
    await page.getByRole('checkbox',{name:'KC by 7+',exact:true}).click();
    await expect(page.getByRole('checkbox',{name:'KC by 7+',exact:true})).toBeChecked();
    await expect.poll(async () => (await diagnostics(page)).views[0].rendered?.metric).toBe('margin');
    view = (await diagnostics(page)).views[0];
    expect(view.pinned).toBe(0);
    expect(view.selected).toBeNull();
    expect(view.snapshotKey).toBe(initial.snapshotKey);
    const frames = view.frames;
    await page.waitForTimeout(500);
    expect((await diagnostics(page)).views[0].frames).toBeLessThanOrEqual(frames + 1);
    expect(errors).toEqual([]);
    await page.screenshot({path:`test-results/explorer-${mobile ? 'mobile' : 'desktop'}.png`});
  });
}

test('walkthrough uses explicit choices, preserves the saved world and replays on return', async ({page, context}) => {
  const errors = errorsOf(page);
  await open(page);
  const initial = (await diagnostics(page)).views[0];
  await page.getByRole('button', {name:'Try the game explorer', exact:true}).click();
  await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('Every line, a possibility.');
  await page.getByRole('button', {name:'Next', exact:true}).click();
  await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('Ask a supported question.');
  expect((await diagnostics(page)).views[0].matching).toBe(initial.matching);
  const question = page.getByRole('checkbox', {name:'KC by 7+', exact:true});
  await question.click();
  await expect.poll(async () => (await diagnostics(page)).views[0].rendered?.matching).toBe(143);
  await page.getByRole('button', {name:'Next', exact:true}).click();
  await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('Chance and price are different.');
  await expect(page.getByText('No matching sportsbook price. Quantlay’s estimate remains available.', {exact:true})).toBeAttached();
  await page.getByRole('button', {name:'Next', exact:true}).click();
  await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('Open one possible game.');
  expect((await diagnostics(page)).views[0].selected).toBeNull();
  await page.getByRole('button', {name:'Next matching path', exact:true}).click();
  await page.getByRole('button', {name:'Open one of these games', exact:true}).last().click();
  await expect(page.getByRole('heading', {name:'One possible game', exact:true})).toBeVisible();
  await page.getByRole('button', {name:'Close path summary', exact:true}).click();
  const resume = page.getByRole('button', {name:'Continue introduction', exact:true});
  await scrollTo(page, resume); await resume.click();
  await page.getByRole('button', {name:'Done', exact:true}).click();
  await expect(page.getByText('SAVED GAME', {exact:true})).toBeAttached();
  expect((await diagnostics(page)).views[0].snapshotKey).toBe(initial.snapshotKey);
  expect(await page.evaluate(() => JSON.parse(localStorage.getItem('quantlay.introduction.v1')).status)).toBe('completed');
  await page.reload();
  await expect(page.getByText('SAVED GAME', {exact:true})).toBeVisible({timeout:60000});
  await expect(page.getByRole('button', {name:'Try the game explorer', exact:true})).toHaveCount(0);
  const returning = await context.newPage(); await returning.goto('/#/week');
  await expect(returning.getByText('SAVED GAME', {exact:true})).toBeVisible({timeout:60000});
  const explore = returning.getByRole('button', {name:'Explore this game', exact:true});
  await scrollTo(returning, explore); await explore.click();
  await expect(returning.getByRole('heading', {name:'Denver at Kansas City', exact:true})).toBeVisible();
  await returning.getByRole('button', {name:'Quantlay, back to the week', exact:true}).click();
  const replay = returning.getByRole('button', {name:'How to read this', exact:true});
  await scrollTo(returning, replay); await replay.click();
  await expect.poll(() => returning.locator('body').ariaSnapshot()).toContain('Explorer introduction, step 1 of 4');
  await returning.getByRole('button', {name:'Close guide', exact:true}).click();
  await expect(returning.getByText('SAVED GAME', {exact:true})).toBeAttached();
  await expect.poll(async () => (await diagnostics(returning)).views.length).toBe(1);
  await returning.close(); expect(errors).toEqual([]);
});

test('corrupt retained asset is refused without a fabricated graph or substitute run', async ({page}) => {
  await page.route('**/assets/assets/explorer/2026_01_DEN_KC.json', async route => {
    const original = await route.fetch();
    await route.fulfill({response:original,body:(await original.text()) + ' '});
  });
  await page.goto('/#/week');
  await expect(page.getByText('The saved game did not pass its source check.',{exact:true})).toBeVisible({timeout:60000});
  expect((await diagnostics(page)).views).toHaveLength(0);
  await page.getByRole('button',{name:'Retry saved game',exact:true}).click();
  await expect(page.getByText('The saved game did not pass its source check.',{exact:true})).toBeVisible();
  expect((await diagnostics(page)).views).toHaveLength(0);
});

test('WebGL loss disposes its scene and keeps the same real paths usable', async ({page}) => {
  const errors = errorsOf(page);
  await open(page);
  await page.evaluate(() => {
    const canvas = document.querySelector('[data-quantlay-explorer] canvas');
    canvas.dispatchEvent(new Event('webglcontextlost', {cancelable:true}));
  });
  await expect.poll(async () => (await diagnostics(page)).views.length).toBe(0);
  const over = page.getByRole('checkbox',{name:'Total over 47.5',exact:true});
  await scrollTo(page, over);
  await over.click();
  await scrollTo(page, page.locator('flt-semantics').getByText('2,398 of 8,192 retained paths match Total over 47.5',{exact:true}));
  expect(errors).toEqual([]);
});

test('attributed briefing keeps fact-level evidence and opens the exact referenced snapshot', async ({page, context}) => {
  const snapshot = {gameId:lead.gameId, digest:lead.sha256, worldRef:lead.worldRef, populationRef:lead.populationRef, generation:lead.generation};
  // Explicit test-only publisher and facts; no invented reporting enters production assets.
  const feed = {object:'QuantlayBriefingFeedV1',items:[{
    id:'browser-fixture',developmentId:'test-development',headline:'Test-only roster update',
    summary:'Reporting fixture for exact-version routing.',publisher:'Test publisher',
    url:'https://example.test/fixture',publishedAt:'2026-09-01T12:00:00Z',snapshot,
    facts:[{id:'test-fact',label:'Recorded availability',receipt:{...snapshot,factId:'test-fact',snapshotDigest:lead.sha256,receiptRef:'test-receipt',inputRef:'test-input',inputDigest:lead.sourceSha256,inputCutoff:'2026-09-01T15:00:00Z',verdict:'CONFIRMED_USED'}},{id:'unknown',label:'Unverified claim',receipt:null}],
  }]};
  await page.addInitScript(() => localStorage.setItem('quantlay.introduction.v1',JSON.stringify({version:1,status:'completed',step:3})));
  await page.route('**/assets/assets/briefing/index.json',route=>route.fulfill({json:feed}));
  await context.route('https://example.test/**',route=>route.fulfill({body:'Test-only publisher fixture',contentType:'text/plain'}));
  await page.goto('/#/week');
  await expect(page.getByText('Test-only roster update',{exact:true})).toBeVisible({timeout:60000});
  await expect(page.getByText('Recorded availability included in this saved outlook',{exact:true})).toBeVisible();
  await expect(page.getByText(/Unverified claim included/)).toHaveCount(0);
  const popup = page.waitForEvent('popup');
  await page.getByRole('button',{name:'Source: Test publisher',exact:true}).click();
  const source = await popup;
  await source.waitForURL('https://example.test/fixture');
  await source.close();
  await page.getByRole('button',{name:'Explore the update',exact:true}).click();
  await expect(page.getByRole('heading',{name:'Denver at Kansas City',exact:true})).toBeVisible();
  await expect(page.getByText('Test-only roster update',{exact:true})).toBeVisible();
  await expect.poll(async () => (await diagnostics(page)).views.find(v=>v.active)?.snapshotKey).toContain(lead.sha256);
});
