import { expect, test } from '@playwright/test';

// Flutter's slivers expose the current semantic viewport. Scroll the actual
// canvas to inspect later rows instead of expecting offscreen DOM nodes.
async function scrollUntilPresent(page, locator, direction = 1) {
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

async function expectAllGames(page) {
  const games = new Set();
  for (let step = 0; step < 40 && games.size < 16; step++) {
    const snapshot = await page.locator('body').ariaSnapshot();
    for (const match of snapshot.matchAll(/- button "Explore ([^"\n]+)"/g)) {
      const away = match[1].split(' at ')[0];
      // Flutter may merge a visible card's caption into its accessible name.
      games.add(match[1].split(` ${away} · `)[0]);
    }
    if (games.size < 16) {
      const viewport = page.viewportSize();
      let point = {x: viewport.width / 2, y: viewport.height * .7};
      if (viewport.width < 600) {
        // Compact uses an independently scrolling carousel. Aim inside a
        // visible row; retained offscreen semantic nodes can have negative y.
        for (const card of await page.getByRole('button', {name: /^Explore /}).all()) {
          const box = await card.boundingBox();
          if (box && box.y + box.height / 2 > 195 &&
              box.y + box.height / 2 < viewport.height - 100) {
            point = {x: box.x + box.width / 2, y: box.y + box.height / 2};
            break;
          }
        }
      }
      await page.mouse.move(point.x, point.y);
      await page.mouse.wheel(0, viewport.width < 600 ? 400 : 700);
      await page.waitForTimeout(600);
    }
  }
  expect([...games].sort()).toHaveLength(16);
}

test('desktop Flutter interactions use the editorial theme and retained simulation', async ({ page }) => {
  const errors = [];
  page.on('pageerror', (error) => errors.push(error.message));
  page.on('console', (message) => {
    if (/RenderFlex overflowed|EXCEPTION CAUGHT/.test(message.text())) errors.push(message.text());
  });
  await page.goto('/#/week');
  await expect(page.getByRole('checkbox', { name: 'Grid', exact: true })).toBeVisible({ timeout: 60000 });
  await expect(page.getByRole('heading', { name: 'Every way Sunday can go.' })).toBeVisible();
  await scrollUntilPresent(page, page.getByRole('checkbox', { name: 'Total over 47.5', exact: true }));
  await page.getByRole('checkbox', { name: 'Total over 47.5', exact: true }).click();
  await expect(page.locator('flt-semantics').getByText('2,398 of 8,192 retained paths match Total over 47.5', { exact: true })).toBeAttached();
  await scrollUntilPresent(page, page.getByRole('button', { name: 'Open one of these games', exact: true }));
  await page.getByRole('button', { name: 'Open one of these games', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'One possible game' })).toBeVisible();
  await page.getByRole('button', { name: 'Close path summary', exact: true }).click();
  const expand = page.getByRole('button', { name: 'SEE ALL 16', exact: true });
  await scrollUntilPresent(page, expand);
  await expand.click();
  const buffalo=page.getByRole('button', { name: /^Explore Buffalo at Houston/ });
  await scrollUntilPresent(page,buffalo,-1);await buffalo.click();
  await expect(page.getByRole('heading', { name: 'Buffalo at Houston', exact: true })).toBeVisible();
  await expect.poll(()=>page.evaluate(()=>window.quantlayExplorer.diagnostics().views.filter(v=>v.active).length)).toBe(1);
  await page.getByRole('button', {name: 'Quantlay, back to the week', exact:true}).click();
  await page.getByRole('button', { name: 'Games', exact: true }).click();
  await expect(page.getByLabel('Switch saved game', {exact:true})).toBeVisible();
  await page.getByRole('button', {name: 'Quantlay, back to the week', exact:true}).click();
  expect(errors).toEqual([]);
});

test('mobile compact navigation, composer, and independent size preview work', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/#/week');
  const games = page.getByRole('button', { name: 'Games', exact: true });
  await expect(games).toBeVisible({ timeout: 60000 });
  const nav = await games.boundingBox();
  expect(nav.height).toBeGreaterThanOrEqual(48);
  expect(nav.height).toBeLessThanOrEqual(80);
  expect(nav.y).toBeGreaterThan(0);
  expect(nav.y).toBeLessThan(500);
  expect(nav.y + nav.height).toBeLessThanOrEqual(844);
  await games.click();
  await expect(page.getByLabel('Switch saved game', {exact:true})).toBeVisible();
  await page.getByRole('button',{name:'Quantlay, back to the week',exact:true}).click();
  const row=page.getByRole('heading',{name:'Saved Week 1 games',exact:true});
  await scrollUntilPresent(page,row);await expectAllGames(page);
  await page.getByRole('button',{name:'Open navigation',exact:true}).click();
  await page.getByText('Games',{exact:true}).click();
  await page.getByRole('button',{name:'Chat',exact:true}).click();
  const question = page.getByRole('textbox', {name:'Ask about this game',exact:true});
  await question.click();
  await expect(question).toHaveAttribute('autocorrect','on');
  await question.fill('Total over 47.5');
  await page.getByRole('button', { name: 'Send question', exact: true }).click();
  await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('2,398');
  await page.getByRole('button', { name: 'Close chat', exact: true }).click();
  await page.getByRole('button', { name: 'Quantlay, back to the week', exact: true }).click();
  await page.getByRole('button', { name: 'Preview sizes', exact: true }).click();
  await expect(page.getByText('390 logical pixels · scroll inside the preview', { exact: true })).toBeVisible();
  await page.getByRole('checkbox', { name: 'Medium 768', exact: true }).click();
  await expect(page.getByText('768 logical pixels · scroll inside the preview', { exact: true })).toBeVisible();
  await page.getByRole('button', { name: 'Close preview', exact: true }).click();
  await expect(page.getByRole('button', { name: 'Open navigation', exact: true })).toBeVisible();
});

test('the identity stays still and the tensor lab replays retained model motion', async ({ page }) => {
  const errors = [];
  page.on('pageerror', (error) => errors.push(error.message));
  page.on('console', (message) => {
    if (/RenderFlex overflowed|EXCEPTION CAUGHT/.test(message.text())) errors.push(message.text());
  });
  await page.goto('/#/week');
  const mark = page.getByRole('img', { name: 'Quantlay tensor projection', exact: true });
  await expect(mark).toBeVisible({ timeout: 60000 });
  await expect(page.getByRole('heading', { name: 'Quantlay Sports', exact: true })).toBeVisible();
  await expect(page.getByText('NFL game simulator', { exact: true })).toBeVisible();
  await expect(page.getByText('2026 season · Saved Week 1 · 1 Sep 2026', { exact: true })).toBeVisible();
  await page.mouse.move(2, 2);
  await page.waitForTimeout(500);
  const still = await mark.screenshot();
  await page.waitForTimeout(1200);
  expect((await mark.screenshot()).equals(still)).toBe(true);
  await page.getByRole('button', { name: 'Masthead lab', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'The model in motion' })).toBeVisible();
  const motion = page.getByRole('img', { name: 'Retained Quantmodel motion', exact: true });
  const first = await motion.screenshot();
  await page.waitForTimeout(1200);
  expect((await motion.screenshot()).equals(first)).toBe(false);
  await page.getByRole('button', { name: 'Pause', exact: true }).click();
  await page.mouse.move(2, 2);
  await expect(page.getByRole('button', { name: 'Play', exact: true })).toBeVisible();
  const held = await motion.screenshot();
  await page.waitForTimeout(600);
  expect((await motion.screenshot()).equals(held)).toBe(true);
  await page.getByRole('button', { name: 'Next path', exact: true }).click();
  await expect(page.getByText('PATH 02 / 08', { exact: true })).toBeVisible();
  const timeline = page.getByRole('slider');
  const beforeSeek = parseFloat(await timeline.getAttribute('aria-valuetext'));
  // Real Tab traversal switches Flutter web semantics into keyboard mode,
  // then moves through the three playback speeds to the timeline.
  for (let tab = 0; tab < 4; tab++) {
    await page.keyboard.press('Tab');
    await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
  }
  await expect(timeline).toBeFocused();
  await expect(timeline).toBeEnabled();
  await page.keyboard.press('ArrowRight');
  await expect.poll(async () => parseFloat(await timeline.getAttribute('aria-valuetext'))).toBeGreaterThan(beforeSeek);
  await page.getByText('Source & tensors', { exact: true }).click();
  await expect(page.getByText(/Inertia M₀ · 8 × 8/)).toBeVisible();
  await expect(page.getByText(/World: mechanical-world:/)).toBeAttached();
  await page.getByRole('button', { name: 'Close masthead lab', exact: true }).click();
  expect(errors).toEqual([]);
});
