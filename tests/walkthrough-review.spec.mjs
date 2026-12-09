import {test, expect} from '@playwright/test';
import {readFile, writeFile} from 'node:fs/promises';
test.use({actionTimeout: 12000, video: 'on'});
const catalog = JSON.parse(await readFile('assets/explorer/index.json', 'utf8'));
const lead = catalog.games.find(m => m.gameId === '2026_01_DEN_KC');
const views = page => page.evaluate(() => window.quantlayExplorer.diagnostics().views.filter(v => v.active));
const snapshot = page => page.locator('body').ariaSnapshot();
function errorsOf(page) {
  const errors = [];
  page.on('pageerror', e => errors.push(e.stack || e.message));
  page.on('console', m => { if (/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text())) errors.push(m.text()); });
  return errors;
}
async function reveal(page, locator, {tour = false, inside} = {}) {
  for (let i = 0; i < 70; i++) {
    const box = await locator.first().boundingBox(), v = page.viewportSize();
    const bottom = tour && v.width < 1100 ? v.height * .56 : v.height - 50;
    if (box && box.y > 170 && box.y + box.height < bottom) return;
    const area = inside ? await inside.boundingBox() : null;
    await page.mouse.move(area ? area.x + area.width / 2 : v.width * .3,
      area ? Math.min(bottom - 20, area.y + area.height / 2) : bottom - 50);
    await page.mouse.wheel(0, box && box.y < 170 ? -130 : 130);
    await page.waitForTimeout(75);
  }
  throw Error('Could not reveal ' + locator);
}

for (const mode of ['desktop', 'phone', 'reduced']) {
  test(`real controls walkthrough, renderer and dismissal — ${mode}`, async ({page}, info) => {
    const errors = errorsOf(page);
    await page.route('https://api.open-meteo.com/**', r => r.abort());
    await page.emulateMedia({reducedMotion: mode === 'reduced' ? 'reduce' : 'no-preference'});
    await page.setViewportSize({width: 1600, height: 1100});
    await page.goto('/');
    await page.getByRole('checkbox', {name: 'Grid', exact: true}).waitFor({timeout: 60000});
    await page.getByRole('button', {name: 'Games', exact: true}).click();
    if (mode !== 'desktop') await page.setViewportSize({width: 390, height: 900});
    const launch = page.getByRole('button', {name: /^Show me around/});
    await reveal(page, launch); await launch.click();
    await expect.poll(() => snapshot(page)).toContain('Start with a question.');
    if (mode !== 'phone') await page.getByRole('button', {name: 'Use spotlight guidance', exact: true}).click();
    if (mode === 'desktop') {
      // A painted mask alone does not intercept web semantics-button clicks.
      // Click a real, dimmed outcome and verify there is no fall-through.
      await page.waitForTimeout(420);
      const outside = await page.getByRole('checkbox', {name: 'KC by 7+', exact: true}).boundingBox();
      expect(outside.y).toBeGreaterThan(245);
      await page.mouse.click(outside.x + outside.width / 2, outside.y + outside.height / 2);
      await expect.poll(() => page.evaluate(() => JSON.parse(localStorage.getItem('quantlay.walkthrough.useGameControls.v1')).status)).toBe('skipped');
      expect((await views(page)).at(-1).matching).toBe(512);
      await reveal(page, launch); await launch.click();
    }
    const original = (await views(page)).at(-1);
    await page.screenshot({path: `test-results/walkthrough-${mode}-filters.png`});
    await page.getByRole('button', {name: 'Market filters', exact: true}).click();
    const custom = page.getByRole('button', {name: 'Build a custom question', exact: true});
    await custom.click();
    const threshold = page.getByRole('textbox', {name: 'Custom threshold', exact: true});
    await reveal(page, threshold, {tour: true, inside: threshold});
    await threshold.click(); await threshold.press('ControlOrMeta+A'); await threshold.pressSequentially('47.5');
    const add = page.getByRole('button', {name: 'Add condition', exact: true});
    await reveal(page, add, {tour: true, inside: add}); await add.click();
    expect((await views(page)).at(-1).matching).toBe(original.matching);
    const apply = page.getByRole('button', {name: 'Show matching games', exact: true});
    await reveal(page, apply, {tour: true, inside: apply}); await apply.click();
    await expect.poll(async () => (await views(page)).at(-1).matching).toBe(150);
    await expect.poll(() => snapshot(page)).toContain('2,398 of 8,192 eligible simulated games match.');
    await expect(page.locator('[data-quantlay-market-chart] svg').first()).toBeAttached();
    // The owned brief is real and consumes Escape before the guide does.
    await page.keyboard.press('Escape');
    await expect(page.getByRole('button', {name: 'Close brief', exact: true})).toHaveCount(0);
    await expect(page.getByRole('button', {name: 'Next', exact: true})).toBeVisible();
    await page.getByRole('button', {name: 'Next', exact: true}).click();
    await expect.poll(() => snapshot(page)).toContain('Read the whole population.');
    await page.getByRole('button', {name: 'Next', exact: true}).click();
    await expect.poll(() => snapshot(page)).toContain('Follow one of these games.');
    const before = (await views(page)).at(-1);
    expect(before.selected).toBeNull();
    // Real cross-renderer pointer bridge: click overlapping paths at their origin.
    const canvas = page.locator(`[data-quantlay-explorer="${before.id}"]`);
    await page.waitForTimeout(mode === 'reduced' ? 100 : 420);
    // The semantics image belongs to Flutter's positioned chart, while the
    // HTML element can report its untransformed platform slot at (0, 0).
    const graph = page.getByRole('img', {name: /retained paths at quarter checkpoints/}).last();
    const graphBox = await graph.boundingBox();
    const box = await canvas.boundingBox();
    const y = box.y + before.domain[1] / (before.domain[1] - before.domain[0]) * box.height;
    await info.attach('pointer-geometry', {body: JSON.stringify({box, graphBox, html: await canvas.boundingBox(), y, before, elements: await page.evaluate(({x,y}) => document.elementsFromPoint(x,y).map(e => ({tag:e.tagName, role:e.getAttribute('role'), label:e.getAttribute('aria-label'), rect:e.getBoundingClientRect().toJSON()})), {x:box.x+box.width*.028,y})}), contentType: 'application/json'});
    expect(y).toBeGreaterThan(145);
    expect(y).toBeLessThan(page.viewportSize().height - 150);
    await page.screenshot({path: `test-results/walkthrough-${mode}-before-pick.png`});
    await page.mouse.click(box.x + box.width * .028, y);
    await info.attach('after-pointer-semantics', {body: await snapshot(page), contentType:'text/plain'});
    await expect(page.getByRole('menuitem', {name: /Path \d+/}).first()).toBeVisible();
    await page.getByRole('menuitem', {name: /Path \d+/}).first().click();
    await expect.poll(async () => (await views(page)).at(-1).selected).not.toBeNull();
    await page.screenshot({path: `test-results/walkthrough-${mode}-path.png`});
    const settled = (await views(page)).at(-1);
    await page.waitForTimeout(550);
    const later = (await views(page)).at(-1);
    expect(later.id).toBe(original.id);
    expect(later.geometries).toBe(original.geometries);
    expect(later.frames).toBeLessThanOrEqual(settled.frames + 1);
    await info.attach('renderer-frame-audit', {body: JSON.stringify({original, settled, later}, null, 2), contentType: 'application/json'});
    await writeFile(`test-results/walkthrough-${mode}-renderer.json`, JSON.stringify({original, settled, later}, null, 2));
    const quarter = page.getByRole('button', {name: 'Q1', exact: true});
    await reveal(page, quarter, {tour: true, inside: quarter}); await quarter.click();
    await expect.poll(() => snapshot(page)).toContain('Simulated scores · play details unavailable.');
    await page.getByRole('button', {name: 'Close checkpoint detail', exact: true}).click();
    await page.getByRole('button', {name: 'Next', exact: true}).click();
    await expect.poll(() => snapshot(page)).toContain('Read the matchup study.');
    const run = page.getByRole('button', {name: 'Explore the run', exact: true});
    await reveal(page, run, {tour: true, inside: run}); await run.click();
    await expect.poll(() => snapshot(page)).toContain('Where the run goes');
    await expect(page.getByRole('button', {name: 'Close brief', exact: true})).toHaveCount(1);
    await page.keyboard.press('Escape');
    await expect(page.getByRole('button', {name: 'Close brief', exact: true})).toHaveCount(0);
    await page.getByRole('button', {name: 'Next', exact: true}).click();
    await expect.poll(() => snapshot(page)).toContain('Keep the context. Ask a question.');
    await page.screenshot({path: `test-results/walkthrough-${mode}-ask.png`});
    if (mode === 'phone') {
      // Outside scrolling pauses; it must not clear the selected outcome/path.
      await page.mouse.move(page.viewportSize().width - 5, 170); await page.mouse.wheel(0, 110);
      await expect(page.getByRole('button', {name: 'Close walkthrough', exact: true})).toHaveCount(0);
      expect(await page.evaluate(() => JSON.parse(localStorage.getItem('quantlay.walkthrough.useGameControls.v1')).status)).toBe('paused');
      expect((await views(page)).at(-1).selected).toBe(later.selected);
      expect((await views(page)).at(-1).matching).toBe(150);
    } else {
      await page.getByRole('button', {name: 'Ask a question', exact: true}).click();
      await expect(page.getByRole('button', {name: 'Close walkthrough', exact: true})).toHaveCount(0);
      const composer = page.getByRole('textbox', {name: /Ask about this game/});
      await expect(composer).toBeVisible();
      await composer.click(); await expect(composer).toBeFocused();
      await composer.pressSequentially('Path?', {delay: 40});
      expect(await composer.inputValue()).toBe('Path?');
      expect(await page.evaluate(() => JSON.parse(localStorage.getItem('quantlay.walkthrough.useGameControls.v1')).status)).toBe('complete');
    }
    expect(errors).toEqual([]);
  });
}

test('What happened uses a receipt-bound fixture, independent of explorer selections', async ({page}) => {
  const errors = errorsOf(page);
  const now = new Date().toISOString();
  const identity = {provider: 'Explicit browser fixture', eventId: 'fixture-DEN-KC', league: 'NFL',
    season: 2026, seasonType: 2, week: 1, home: 'KC', away: 'DEN', kickoff: '2026-09-12T20:00:00Z'};
  await page.route('https://example.org/quantlay-test-feed', r => r.fulfill({json: {
    object: 'QuantlayLiveFeedV1', lastSuccessAt: now, healthy: true, freshForSeconds: 300,
    reports: [], prices: [], scores: [{gameId: lead.gameId, season: 2026, home: 'KC', away: 'DEN',
      homeScore: 31, awayScore: 20, phase: 'finalScore', status: 'Final', source: 'Explicit browser fixture',
      url: 'https://example.org/final-fixture', updatedAt: now, resultDetails: {...identity, includesOvertime: true,
        revision: 'fixture-v1', periodCount: 4, periodBasis: 'perPeriod',
        periods: [{number:1,home:7,away:3,complete:true},{number:2,home:7,away:7,complete:true},
          {number:3,home:3,away:0,complete:true},{number:4,home:14,away:10,complete:true}]}}],
  }}));
  await page.route('**/assets/briefing/review_receipts.json', r => r.fulfill({json: {
    object: 'QuantlayReviewReceiptsV1', receipts: [{id: 'browser-fixture', digest: lead.sha256,
      gameId: lead.gameId, event: identity, publishedAt: '2026-09-02T12:00:00Z', informationCutoff: '2026-09-01T12:00:00Z',
      publicationEvidence: 'https://example.org/publication-fixture', official: true,
      events: [{id:'fixture-event',label:'Total over 47.5',kind:'totalOver',line:47.5,chance:.293,basis:'Explicit fixture chance',fullGameIncludingOvertime:true}],
    }],
  }}));
  await page.goto('/');
  await page.getByRole('checkbox', {name: 'Grid', exact: true}).waitFor({timeout: 60000});
  await page.getByRole('button', {name: 'What happened', exact: true}).click();
  // Imported receipt settles on the same async revision; no substitute run.
  await expect.poll(() => snapshot(page)).toContain('Within P10–P90');
  await page.screenshot({path: 'test-results/review-desktop.png'});
  const margin = page.getByRole('checkbox', {name: 'Score margin', exact: true});
  await reveal(page, margin); await margin.click();
  await expect.poll(() => snapshot(page)).toContain('KC − DEN points');
  const quarters = page.getByRole('button', {name: 'View quarter details', exact: true});
  await reveal(page, quarters); await quarters.click();
  await expect.poll(() => snapshot(page)).toContain('Actual progression');
  await page.setViewportSize({width:390,height:900});
  await reveal(page, page.getByRole('button', {name: 'Hide quarter details', exact: true})); await page.screenshot({path:'test-results/review-phone.png'});
  expect(errors).toEqual([]);
});
