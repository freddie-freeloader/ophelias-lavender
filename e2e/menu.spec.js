// The phone menu: everything beside the list is behind the file's name.
const { test, expect } = require('@playwright/test');
const { addThought, newFile, thoughts } = require('./helpers');

test.use({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });

const menu = (page) => page.getByRole('dialog', { name: 'Files and more' });
const door = (page, name) => page.getByRole('button', { name, exact: true });

test('the file name opens the menu, and another file is picked there', async ({ page }) => {
  await newFile(page, 'balcony');
  await addThought(page, 'Water the fern');
  await newFile(page, 'ideas');
  await addThought(page, 'A smaller lamp');

  // Nothing of the menu is under the list.
  await expect(page.getByRole('button', { name: 'Task server' })).toBeHidden();
  await expect(menu(page)).toHaveCount(0);

  await door(page, 'ideas').tap();
  await expect(menu(page).getByRole('button', { name: 'ideas' })).toHaveAttribute('aria-current', 'true');
  await menu(page).getByRole('button', { name: 'balcony' }).tap();
  await expect(menu(page)).toHaveCount(0);
  await expect(thoughts(page)).toHaveText(['Water the fern']);
});

test('the menu closes with Close and Escape, and keys wait while it is open', async ({ page }) => {
  await newFile(page, 'quiet');
  await addThought(page, 'Water the fern');
  await door(page, 'quiet').tap();
  await page.keyboard.press('x');
  await menu(page).getByRole('button', { name: 'Close' }).tap();
  await expect(menu(page)).toHaveCount(0);
  await door(page, 'quiet').tap();
  await page.keyboard.press('Escape');
  await expect(menu(page)).toHaveCount(0);
  await expect(thoughts(page)).toHaveText(['Water the fern']);
});

test('the rooms open from the menu, and the pencil goes back to writing', async ({ page }) => {
  await newFile(page, 'rooms');
  await door(page, 'rooms').tap();
  await expect(menu(page).getByRole('button', { name: /Task server/ })).toContainText('not set up');
  await menu(page).getByRole('button', { name: /Task server/ }).tap();
  await expect(page.getByRole('heading', { name: 'Your task server' })).toBeVisible();
  await page.getByRole('button', { name: /Back/ }).first().tap();
  await expect(menu(page)).toHaveCount(0);

  await page.getByRole('button', { name: 'Back to writing' }).tap();
  await expect(page.getByRole('button', { name: 'Look back' })).toBeVisible();
});

test.describe('on a wide screen', () => {
  test.use({ viewport: { width: 1280, height: 800 }, hasTouch: false, isMobile: false });

  test('the side stays, and the name is only a name', async ({ page }) => {
    await newFile(page, 'wide');
    await expect(page.getByRole('button', { name: 'Task server' })).toBeVisible();
    await expect(page.locator('.menu-door')).toBeHidden();
    await expect(page.getByRole('heading', { name: 'wide' })).toBeVisible();
  });
});
