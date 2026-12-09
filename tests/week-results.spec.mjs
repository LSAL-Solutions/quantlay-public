import { test, expect } from '@playwright/test';
import { readFile } from 'node:fs/promises';

const catalog = JSON.parse(await readFile('assets/explorer/index.json', 'utf8'));
const lead = catalog.games.find(m => m.gameId === '2026_01_DEN_KC');
const linkedIds = new Set([lead.gameId, '2026_01_ARI_LAC', '2026_01_NE_SEA']);
const times = [
  '2026-09-10T00:20:00Z', '2026-09-11T00:35:00Z',
  '2026-09-13T17:00:00Z', '2026-09-13T20:25:00Z',
  '2026-09-14T00:20:00Z', '2026-09-15T00:15:00Z',
];
function identity(m, i) {
  return { provider: 'Explicit browser fixture', eventId: `fixture-${m.gameId}`,
    league: 'NFL', season: m.season, seasonType: 2, week: m.week,
    home: m.home.code, away: m.away.code,
    kickoff: times[i < 2 ? i : i < 8 ? 2 : i < 12 ? 3 : i < 14 ? 4 : 5] };
}

test.use({ actionTimeout: 10000 });
async function reveal(page, locator) {
  for (let i = 0; i < 55; i++) {
    const v = page.viewportSize();
    const b = await locator.count() ? await locator.first().boundingBox() : null;
    if (b && b.y > 85 && b.y + b.height < v.height - 55) return;
    await page.mouse.move(v.width - 6, v.height * .65);
    await page.mouse.wheel(0, b && b.y < 85 ? -180 : 220);
    await page.waitForTimeout(120);
  }
  throw Error('Could not reveal ' + locator);
}

for (const [width, theme] of [[1440, 'light'], [1440, 'dark'], [390, 'light'], [390, 'dark']]) {
  test(`result accordion and settlement navigation ${width} ${theme}`, async ({ page }, info) => {
    test.setTimeout(120000);
    await page.setViewportSize({ width, height: 950 });
    // Exercise the animated desktop layout as well as reduced motion on phones.
    await page.emulateMedia({ reducedMotion: width > 1000 ? 'no-preference' : 'reduce' });
    await page.addInitScript(theme => {
      localStorage.setItem('quantlay.brandImprinted.v1', 'yes');
      localStorage.setItem('quantlay.appearance.v1', theme);
      for (const lesson of ['readTheGame', 'useGameControls', 'readRecordedField', 'readWhatHappened']) {
        localStorage.setItem(`quantlay.walkthrough.${lesson}.v1`, JSON.stringify({ version: 1, status: 'complete', index: 0 }));
      }
    }, theme);
    await page.route('https://api.open-meteo.com/**', r => r.abort());
    const now = new Date().toISOString();
    const scores = catalog.games.map((m, i) => ({
      gameId: m.gameId, season: m.season, home: m.home.code, away: m.away.code,
      homeScore: i >= 14 ? null : m.gameId === lead.gameId ? 31 : linkedIds.has(m.gameId) ? 18 : i % 2 ? 27 : 17,
      awayScore: i >= 14 ? null : 20,
      phase: i >= 14 ? 'pregame' : 'finalScore', status: i >= 14 ? 'Scheduled' : 'Final',
      source: 'Explicit browser fixture', url: 'https://example.org/final-fixture', updatedAt: now,
      resultDetails: { ...identity(m, i), includesOvertime: true, revision: 'fixture-v1' },
    }));
    await page.route(/(?:\/api\/results-test-feed|quantlay\.world\/feed\/)(?:\?.*)?$/, r => r.fulfill({ json: {
      object: 'QuantlayLiveFeedV1', lastSuccessAt: now, healthy: true, freshForSeconds: 300,
      reports: [], prices: [], scores,
    } }));
    await page.route('**/assets/briefing/review_receipts.json', r => r.fulfill({ json: {
      object: 'QuantlayReviewReceiptsV1',
      receipts: catalog.games.flatMap((m, i) => linkedIds.has(m.gameId) ? [{
        id: `browser-fixture-${m.gameId}`, digest: m.sha256, gameId: m.gameId, event: identity(m, i),
        publishedAt: '2026-09-02T12:00:00Z', informationCutoff: '2026-09-01T12:00:00Z',
        publicationEvidence: 'https://example.org/publication-fixture', official: true,
        events: [{ id: 'total', label: 'Total over 47.5', kind: 'totalOver', line: 47.5, chance: .293,
          basis: 'Explicit fixture', fullGameIncludingOvertime: true }],
      }] : []),
    } }));
    const errors = [];
    page.on('pageerror', e => errors.push(e.message));
    page.on('console', m => { if (/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text())) errors.push(m.text()); });
    await page.goto('/');
    await page.getByRole('button', { name: 'Quantlay, back to the week', exact: true }).waitFor({ timeout: 60000 });
    const origin = await page.evaluate(() => performance.timeOrigin);
    const card = page.getByRole('button', { name: /^Open settlement: Kansas City by 11/ }).first();
    await reveal(page, card);
    await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('1 kept claim settled · 1 came true');
    if (width > 1000) {
      const spine = page.getByRole('button', { name: /^Expand Arizona by 2/ }).first();
      await spine.hover();
      await page.waitForTimeout(250);
      expect((await spine.boundingBox()).width).toBeCloseTo(150, 0);
      await page.mouse.move(width - 5, 120);
      await page.waitForTimeout(250);
      // The default stays linked even though its chronological position is seventh.
      expect((await card.boundingBox()).x).toBeGreaterThan((await spine.boundingBox()).x);
    }
    await page.screenshot({ path: info.outputPath('week-results.png') });
    await page.getByRole('button', { name: 'Surprises first', exact: true }).click();
    await page.waitForTimeout(250);
    await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('Farthest from the middle first. Only linked finals');
    if (width > 1000) {
      expect((await card.boundingBox()).x).toBeLessThan((await page.getByRole('button', { name: /^Expand Arizona by 2/ }).first().boundingBox()).x);
    }
    await page.screenshot({ path: info.outputPath('surprises-first.png') });
    await page.getByRole('button', { name: 'By kickoff', exact: true }).click();
    await page.waitForTimeout(250);
    await reveal(page, card);
    await card.click();
    await expect(page).toHaveURL(/#\/what-happened\?game=2026_01_DEN_KC/);
    await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('What happened');
    expect(await page.evaluate(() => performance.timeOrigin)).toBe(origin);
    expect(errors).toEqual([]);
  });
}
