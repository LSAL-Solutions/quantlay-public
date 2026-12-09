import {test, expect} from '@playwright/test';
test.use({actionTimeout:12000});

async function reveal(page, locator) {
  for (let attempt = 0; attempt < 90; attempt++) {
    const box = await locator.first().boundingBox();
    const size = page.viewportSize();
    const bar = await page.getByRole('group', {name: 'Switch saved game', exact: true}).first().boundingBox();
    const top = (bar ? bar.y + bar.height : 72) + 4;
    if (box && box.y > top && box.y + box.height < size.height - 35) return;
    await page.mouse.move(size.width * .8, size.height * .7);
    await page.mouse.wheel(0, box && box.y < top ? -320 : 320);
    await page.waitForTimeout(70);
  }
  throw Error('Could not reveal ' + locator);
}

async function navigate(page, name) {
  const menu = page.getByRole('button', {name: 'Open navigation', exact: true});
  if (await menu.count()) await menu.click();
  const target = page.getByRole('button', {name, exact: true});
  if (await target.count()) await target.first().click();
  else await page.getByText(name, {exact: true}).first().click();
}

for (const [theme, width, height] of [
  ['light', 1440, 1000], ['dark', 1440, 1000],
  ['light', 390, 844], ['dark', 390, 844],
]) {
  test(`Guild register and public support — ${theme} ${width}`, async ({page}) => {
    await page.setViewportSize({width, height});
    await page.emulateMedia({reducedMotion: 'reduce'});
    const errors = [];
    page.on('pageerror', e => errors.push(e.message));
    page.on('console', m => {
      if (/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text())) errors.push(m.text());
    });
    await page.addInitScript(value => localStorage.setItem('quantlay.appearance.v1', value), theme);
    await page.goto('/');
    await page.getByRole('button', {name: 'Settings', exact: true}).waitFor({timeout:60000});
    await navigate(page, 'The guild');
    const questions = page.getByRole('button', {name: 'Read the open questions', exact: true});
    await questions.waitFor();
    await page.screenshot({path: `test-results/guild-register-${theme}-${width}.png`});
    await reveal(page, questions); await questions.click();
    const research = page.getByRole('button', {name:/Which claims survive a comparison/});
    await reveal(page, research);
    await page.screenshot({path:`test-results/guild-queue-${theme}-${width}.png`});
    await research.click();
    const geometry = page.getByRole('checkbox', {name:'Geometry', exact:true});
    await reveal(page, geometry); await geometry.click();
    const draft = page.getByRole('button', {name:'Draft a contribution', exact:true});
    await reveal(page, draft); await draft.click();
    const field = page.getByRole('textbox', {name:/^Your idea or offer/});
    await reveal(page, field); await field.click();
    await page.keyboard.type('I can review the representation with game examples.');
    const save = page.getByRole('button', {name:'Save on this device', exact:true});
    await reveal(page, save); await save.click();
    await expect.poll(() => page.evaluate(() => JSON.parse(localStorage.getItem('quantlay.guild.drafts.v1') || '{}').drafts?.[0]?.researchTopic)).toBe('Geometry');
    const back = page.getByRole('button', {name:'Back to the Guild', exact:true});
    await reveal(page, back); await back.click();
    await research.waitFor();
    await navigate(page, 'Support the work');
    await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('Donations aren’t open yet.');
    await expect(page.getByRole('textbox')).toHaveCount(0);
    await expect(page.getByRole('button', {name: /Donate|Checkout/})).toHaveCount(0);
    await page.screenshot({path:`test-results/support-work-${theme}-${width}.png`});
    // The support page uses the same team bar, and it must close the reader
    // when opening the chosen saved game rather than changing a hidden page.
    await page.getByRole('group', {name:/Week schedule/}).getByRole('button', {name:/Cleveland at Jacksonville/}).click();
    await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('ASK OF THESE GAMES');
    expect(errors).toEqual([]);
  });
}
