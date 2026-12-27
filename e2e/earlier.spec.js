// The earlier pages, opened a day at a time.
const { test, expect } = require('@playwright/test');
const { command, addThought, filesWith, newFile } = require('./helpers');

const heading = (page, name) => page.getByRole('heading', { name, exact: false });

// Three days with pages, far apart, and a second page on the last one.
async function days(page) {
  await newFile(page, '2020-01-03 thoughts');
  await addThought(page, 'Frost on the window');
  for (const [name, thought] of [
    ['2020-01-09 thoughts', 'Tea with Sam'],
    ['2020-01-20 thoughts', 'The first snowdrop'],
    ['2020-01-20 thoughts 2', 'Snowdrops in the dark'],
  ]) {
    await command(page, `new ${name}`);
    await addThought(page, thought);
  }
  // Searching waits for the saves, so the reload comes after them.
  await filesWith(page, 'Snowdrops in the dark');
  await page.goto('/');
  await page.getByRole('button', { name: 'Look back' }).click();
}

test('the days turn, and empty ones are skipped', async ({ page }) => {
  await days(page);
  await page.getByRole('button', { name: 'Monday 20 January' }).click();
  await expect(heading(page, 'Monday 20 January 2020')).toBeVisible();
  await expect(page.getByRole('list', { name: 'Page 1' })).toHaveText('The first snowdrop');
  await expect(page.getByRole('list', { name: 'Page 2' })).toHaveText('Snowdrops in the dark');
  await expect(page.getByRole('button', { name: 'Later day' })).toBeDisabled();

  await page.getByRole('button', { name: 'Earlier day' }).click();
  await expect(heading(page, 'Thursday 9 January 2020')).toBeVisible();
  await page.getByRole('button', { name: 'Earlier day' }).click();
  await expect(page.getByRole('list', { name: 'Page 1' })).toHaveText('Frost on the window');
  await expect(page.getByRole('button', { name: 'Earlier day' })).toBeDisabled();

  // Esc goes back a step at a time: the day, then the list of days.
  await page.keyboard.press('Escape');
  await expect(heading(page, 'Earlier pages')).toBeVisible();
});

test('a day can be written on, and its thoughts opened', async ({ page }) => {
  await days(page);
  await page.getByRole('button', { name: 'Thursday 9 January' }).click();
  await page.getByRole('button', { name: 'Keep writing here' }).click();
  const field = page.getByRole('textbox');
  await expect(field).toBeFocused();
  await field.fill('And with cake');
  await field.press('Enter');
  await page.getByRole('button', { name: 'Done for now' }).click();

  // The same page again, now the open one.
  await page.getByRole('button', { name: 'Earlier pages' }).click();
  await page.getByRole('button', { name: 'Thursday 9 January' }).click();
  await expect(page.getByRole('list', { name: 'Page 1' }).getByRole('listitem')).toHaveText(['Tea with Sam', 'And with cake']);
  await page.getByRole('button', { name: 'Keep writing here' }).click();
  await expect(field).toBeFocused();
  await page.getByRole('button', { name: 'Done for now' }).click();
  await page.getByRole('button', { name: 'Earlier pages' }).click();
  await page.getByRole('button', { name: 'Thursday 9 January' }).click();
  await page.getByRole('button', { name: 'And with cake' }).click();
  await expect(heading(page, 'And with cake')).toBeVisible();
});

test('a thought opened from Soon leaves the earlier pages', async ({ page }) => {
  await newFile(page, 'kitchen');
  await addThought(page, 'Water the fern');
  await command(page, 'due today');
  await filesWith(page, 'Water the fern');
  await page.goto('/');
  await page.getByRole('button', { name: 'Look back' }).click();
  await page.getByRole('button', { name: 'kitchen' }).click();
  await page.getByRole('button', { name: 'Earlier pages' }).click();
  await page.getByRole('button', { name: 'Soon' }).click();
  await page.getByRole('button', { name: /Water the fern/ }).click();
  await expect(heading(page, 'Water the fern')).toBeVisible();
});
