// The Soon page: every thought with a day, from every file.
const { test, expect } = require('@playwright/test');
const { command, addThought, newFile, thoughts, saved } = require('./helpers');

test('thoughts with a day are gathered from every file, and lead back', async ({ page }) => {
  await newFile(page, 'kitchen');
  await addThought(page, 'Water the fern');
  await command(page, 'due today');
  await saved(page);
  await command(page, 'new garden');
  await addThought(page, 'Plant the bulbs');
  await command(page, 'due 2099-03-01');
  await saved(page);

  await command(page, 'soon');
  await expect(page.getByRole('list', { name: 'Today' })).toContainText('Water the fern');
  await expect(page.getByRole('list', { name: 'Later' })).toContainText('by 1 March 2099 · garden');
  await page.getByRole('button', { name: /Water the fern/ }).click();
  await expect(thoughts(page)).toHaveText(['Water the fern']);
});
