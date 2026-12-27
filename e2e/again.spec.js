// Thoughts that come back after they are done (OML0107).
const { test, expect } = require('@playwright/test');
const { command, addThought, newFile, thoughts, saved } = require('./helpers');

const list = (page) => page.getByRole('list', { name: 'Thoughts and tasks' });

async function openOrg(page, org) {
  await newFile(page, 'home');
  await page.locator('input[accept=".org"]').setInputFiles({ name: 'home.org', mimeType: 'text/plain', buffer: Buffer.from(org) });
  await expect(thoughts(page).first()).toBeVisible();
}

test.describe('on a phone', () => {
  test.use({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });

  test('a thought is given a rhythm, done, and comes back', async ({ page }) => {
    await newFile(page, 'home');
    await addThought(page, 'Water the fern');
    await thoughts(page).getByText('Water the fern').tap();
    const bar = page.getByRole('navigation', { name: 'This thought' });
    await bar.getByRole('button', { name: 'Day' }).tap();
    await page.getByRole('button', { name: 'Should it come back?' }).tap();
    const sheet = page.getByRole('dialog', { name: 'Should it come back?' });
    await expect(sheet.getByRole('button', { name: 'Just this once' })).toHaveAttribute('aria-pressed', 'true');
    await sheet.getByRole('button', { name: 'A week after I do it' }).tap();
    await expect(list(page)).toContainText('today, then a week after you do it');

    await bar.getByRole('button', { name: 'State' }).tap();
    await page.getByRole('dialog', { name: 'State' }).getByRole('button', { name: 'Done' }).tap();
    await expect(page.getByText(/^Done\. It comes back on /)).toBeVisible();
    await expect(list(page)).not.toContainText('today');
    await expect(list(page)).toContainText('then a week after you do it');
    await page.getByRole('button', { name: 'Undo', exact: true }).tap();
    await expect(list(page)).toContainText('today, then a week after you do it');

    // Another rhythm, from the second sheet.
    await thoughts(page).getByText('Water the fern').tap();
    await bar.getByRole('button', { name: 'Day' }).tap();
    await page.getByRole('button', { name: 'Should it come back?' }).tap();
    await page.getByRole('button', { name: 'Another rhythm…' }).tap();
    await page.getByRole('button', { name: 'Every second week' }).tap();
    await expect(list(page)).toContainText('today, every second week');
    expect(await saved(page)).toMatch(/^\* TODO Water the fern\nDEADLINE: <\d{4}-\d\d-\d\d \w{3} \+\+2w>\n/m);
  });
});

test('a repeater from Emacs moves on when it is done with the keys', async ({ page }) => {
  await openOrg(page, '* DOING Change the sheets\nDEADLINE: <2020-01-04 Sat 10:00 +1w -2d>\n** DONE Wash them\n* TODO Buy soil\n');
  await expect(list(page)).toContainText('from 4 January 2020, still here, every week');
  await page.keyboard.press('g');
  await page.keyboard.press('g');
  await page.keyboard.press('Enter');
  await expect(page.getByText('Done. The next one is from 11 January 2020')).toBeVisible();
  const org = await saved(page);
  expect(org).toContain('* TODO Change the sheets\nDEADLINE: <2020-01-11 Sat 10:00 +1w -2d>\n');
  expect(org).toMatch(/^\*\* TODO Wash them$/m);
  await page.keyboard.press('u');
  expect(await saved(page)).toContain('* DOING Change the sheets\nDEADLINE: <2020-01-04 Sat 10:00 +1w -2d>\n');
});

test('a rhythm is typed, seen on the opened thought, and taken away there', async ({ page }) => {
  await newFile(page, 'home');
  await addThought(page, 'Call Sam');
  await command(page, 'again sunday');
  await expect(page.getByText('It comes back every Sunday')).toBeVisible();
  await expect(list(page)).toContainText(', every week');
  await command(page, 'again sometimes');
  await expect(page.getByText(/^How often\?/)).toBeVisible();
  await page.getByRole('button', { name: 'Done for now' }).click();
  await page.getByRole('button', { name: 'Call Sam' }).click();
  const pick = page.getByRole('combobox', { name: 'Should it come back?' });
  await expect(pick).toHaveValue('++1w');
  await pick.selectOption('Just this once');
  await expect(pick).toHaveValue('');
});
