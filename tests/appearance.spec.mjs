import {switchSavedGame} from './support/workspace.mjs';
import {expect, test} from '@playwright/test';

async function appearance(page, label, inGame = false) {
  await page.getByRole('button', {name: inGame ? 'Settings' : 'Appearance', exact: true}).first().click();
  await page.getByRole('menuitemcheckbox', {name: label, exact: true}).click();
}
async function reveal(page, locator) {
  for (let i = 0; i < 70; i++) {
    const box = await locator.count() ? await locator.boundingBox() : null;
    const v = page.viewportSize();
    if (box && box.y + box.height / 2 > 180 && box.y + box.height / 2 < v.height - 180) return;
    await page.mouse.move(v.width * .7, v.height * .68);
    await page.mouse.wheel(0, box && box.y < 180 ? -260 : 260);
    await page.waitForTimeout(150);
  }
  throw Error('Outside viewport: ' + locator);
}

for (const phone of [false, true]) {
  test(`smooth appearances preserve game and draft, and survive reload on ${phone ? 'phone' : 'desktop'}`, async ({page}) => {
    test.setTimeout(120000);
    const errors = [];
    page.on('pageerror', e => errors.push(e.message));
    page.on('console', m => { if (/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text())) errors.push(m.text()); });
    await page.setViewportSize(phone ? {width:390,height:844} : {width:1440,height:1100});
    await page.emulateMedia({reducedMotion:'reduce'});
    await page.addInitScript(() => {
      if (!localStorage.getItem('quantlay.appearance.v1')) localStorage.setItem('quantlay.appearance.v1','plasterLight');
    });
    await page.goto('/');
    const menu = page.getByRole('button', {name:'Appearance',exact:true}).first();
    await menu.waitFor({timeout:60000});
    await expect.poll(() => page.evaluate(() => localStorage.getItem('quantlay.appearance.v1'))).toBe('light');
    await menu.click();
    await expect(page.getByRole('menuitemcheckbox')).toHaveCount(3);
    for (const name of ['System theme','Light theme','Dark theme']) {
      await expect(page.getByRole('menuitemcheckbox',{name,exact:true})).toBeAttached();
    }
    await page.getByRole('menuitemcheckbox',{name:'Light theme',exact:true}).click();
    await expect.poll(() => page.evaluate(() => localStorage.getItem('quantlay.appearance.v1'))).toBe('light');
    await page.screenshot({path:`test-results/appearance-light-${phone?'phone':'desktop'}.png`});
    await appearance(page,'Dark theme');
    await page.screenshot({path:`test-results/appearance-dark-${phone?'phone':'desktop'}.png`});
    await page.getByRole('button',{name:'Skip introduction',exact:true}).click();
    const launch = page.getByRole('button',{name:'Explore this game',exact:true});
    await reveal(page,launch);
    await launch.click();
    await page.getByLabel('Switch saved game',{exact:true}).waitFor();
    await switchSavedGame(page, 'Arizona at Los Angeles Chargers', -1);
    await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('Arizona at Los Angeles Chargers');
    // On a game the appearance menu is the header's settings control; the
    // title carries only what the snapshot itself can say.
    await expect(page.getByRole('button',{name:'Appearance',exact:true})).toHaveCount(0);
    await page.getByRole('button',{name:'Settings',exact:true}).click();
    await expect(page.getByRole('menuitemcheckbox',{name:'Dark theme',exact:true})).toBeChecked();
    await page.getByRole('menuitemcheckbox',{name:'Light theme',exact:true}).click();
    await page.getByRole('button',{name:'Chat',exact:true}).click();
    const input = page.getByRole('textbox');
    await input.click();
    await expect(input).toBeFocused();
    // Native focus precedes Flutter's editing connection. The engine applies
    // input configuration when that connection activates; wait for that step.
    await expect(input).toHaveAttribute('autocorrect', 'on');
    await input.pressSequentially('Explain Arizona', {delay:20});
    await expect(input).toHaveValue('Explain Arizona');
    await appearance(page,'Dark theme', true);
    // Flutter's editable DOM proxy is populated again when the field focuses.
    await input.click();
    await expect(input).toBeFocused();
    await expect(input).toHaveValue('Explain Arizona');
    await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('Arizona at Los Angeles Chargers');
    await page.getByRole('button',{name:'Close chat',exact:true}).click();
    await page.screenshot({path:`test-results/appearance-workspace-${phone?'phone':'desktop'}.png`});
    await page.reload();
    await menu.waitFor({timeout:60000});
    await menu.click();
    await expect(page.getByRole('menuitemcheckbox',{name:'Dark theme',exact:true})).toBeChecked();
    await page.getByRole('menuitemcheckbox',{name:'Dark theme',exact:true}).click();
    await expect.poll(() => page.evaluate(() => localStorage.getItem('quantlay.appearance.v1'))).toBe('dark');
    expect(errors).toEqual([]);
  });
}
