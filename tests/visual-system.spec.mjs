import { expect, test } from '@playwright/test';

function captureErrors(page) {
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  page.on('console', message => {
    if (/RenderFlex overflowed|EXCEPTION CAUGHT/.test(message.text())) errors.push(message.text());
  });
  return errors;
}

for (const mobile of [false, true]) {
  test(`Game reads, pin, appearance, and contextual guide work on ${mobile ? 'mobile' : 'desktop'}`, async ({ page }) => {
    const errors = captureErrors(page);
    if (mobile) await page.setViewportSize({ width: 390, height: 844 });
    await page.goto('/');
    await page.getByRole('button', { name: 'Game reference', exact: true }).click({ timeout: 60000 });
    await expect(page.getByRole('heading', { name: 'Denver at Kansas City', exact: true })).toBeVisible();
    await page.getByRole('checkbox', { name: 'Denver wins', exact: true }).click();
    await expect(page.getByRole('checkbox', { name: 'Denver wins', exact: true })).toBeChecked();
    await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('7 of 16 illustrative paths match this read.');
    await page.getByRole('button', { name: 'Pin path', exact: true }).click();
    await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('Pinned · path 0142');
    await page.getByRole('checkbox', { name: 'Both conditions', exact: true }).click();
    await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('4 of 16 illustrative paths match this read.');
    await expect(page.getByRole('button', { name: 'Unpin path', exact: true })).toBeAttached();

    await page.getByRole('button', { name: 'Appearance', exact: true }).click();
    await page.getByRole('menuitemcheckbox', { name: 'Light theme', exact: true }).click();
    await expect(page.getByRole('checkbox', { name: 'Both conditions', exact: true })).toBeChecked();
    await expect.poll(() => page.locator('body').ariaSnapshot()).toContain('Pinned · path 0142');
    await page.getByRole('button', { name: 'Appearance', exact: true }).click();
    await expect(page.getByRole('menuitemcheckbox', { name: 'Light theme', exact: true })).toBeChecked();
    await page.getByRole('menuitemcheckbox', { name: 'System theme', exact: true }).click();
    await page.getByRole('button', { name: 'Appearance', exact: true }).click();
    await expect(page.getByRole('menuitemcheckbox', { name: 'System theme', exact: true })).toBeChecked();
    await page.getByRole('menuitemcheckbox', { name: 'Dark theme', exact: true }).click();

    await page.getByRole('button', { name: 'Guide', exact: true }).click();
    for (let step = 1; step <= 5; step++) {
      await expect.poll(() => page.locator('body').ariaSnapshot()).toContain(`Game guide, step ${step} of 5`);
      await page.getByRole('button', { name: step === 5 ? 'Done' : 'Next', exact: true }).click();
    }
    await expect(page.getByRole('button', { name: 'Close guide', exact: true })).toHaveCount(0);
    expect(errors).toEqual([]);
  });
}

test('the review gallery keeps wordmark alternatives out of the production masthead', async ({ page }) => {
  const errors = captureErrors(page);
  await page.goto('/');
  await page.getByRole('button', { name: 'Visual system', exact: true }).click({ timeout: 60000 });
  await page.getByRole('tab', { name: /Wordmark/ }).click();
  await expect(page.getByRole('heading', { name: /Quantlay Sports$/ })).toHaveCount(4);
  await page.getByRole('button', { name: 'Back', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'Quantlay Sports', exact: true })).toHaveCount(1);
  expect(errors).toEqual([]);
});
