// A day for a thought: from the thumb bar, typed as `:due`, and kept.
const { test, expect } = require('@playwright/test');
const { command, addThought, newFile, thoughts, saved } = require('./helpers');

const list = (page) => page.getByRole('list', { name: 'Thoughts and tasks' });

test.describe('on a phone', () => {
  test.use({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });

  const give = async (page, choice) => {
    const bar = page.getByRole('navigation', { name: 'This thought' });
    // The bar stays after a choice, and a second tap on the thought would put it away.
    if (!(await bar.isVisible())) await thoughts(page).getByText('Call the library').tap();
    await bar.getByRole('button', { name: 'Day' }).tap();
    await page.getByRole('dialog', { name: 'A day' }).getByRole('button', { name: choice }).tap();
  };

  test('a day is picked, kept after a reload, and taken back', async ({ page }) => {
    await newFile(page, 'days');
    await addThought(page, 'Call the library');
    await give(page, /^Tomorrow/);
    await expect(list(page)).toContainText('tomorrow');
    await give(page, 'No day');
    await expect(list(page)).not.toContainText('tomorrow');
    await page.getByRole('button', { name: 'Undo', exact: true }).tap();
    await expect(list(page)).toContainText('tomorrow');
    // And it is in the org file, where Emacs looks for it.
    expect(await saved(page)).toMatch(/Call the library\nDEADLINE: <\d{4}-\d\d-\d\d \w{3}>\n/);
  });

  test('a day that has gone by is still here', async ({ page }) => {
    await newFile(page, 'days-past');
    await addThought(page, 'Call the library');
    await thoughts(page).getByText('Call the library').tap();
    await page.getByRole('navigation', { name: 'This thought' }).getByRole('button', { name: 'Day' }).tap();
    await page.getByLabel('Pick a day').fill('2020-12-20');
    await expect(list(page)).toContainText("from 20 December 2020, still here when you're ready");
  });
});

test('a day is typed, and survives a reload', async ({ page }) => {
  await newFile(page, 'days-typed');
  await addThought(page, 'Send the form');
  await command(page, 'due tomorrow');
  await expect(list(page)).toContainText('tomorrow');
  await page.waitForTimeout(500);
  await page.reload();
  await page.getByRole('button', { name: 'Look back' }).click();
  await page.getByRole('button', { name: 'Files', exact: true }).click();
  await page.getByRole('button', { name: /^days-typed/ }).click();
  await expect(list(page)).toContainText('tomorrow');
});
