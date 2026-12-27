// The pressed-flower book: a dried thought keeps its links to thoughts in every file.
const { test, expect } = require('@playwright/test');
const { command, newFile, thoughts } = require('./helpers');

test.use({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });

// Tags and `[[links]]` change what is on screen, so the words to wait for are given.
async function addThought(page, text, shown) {
  await page.getByRole('button', { name: '+ Add a thought' }).click();
  const field = page.getByRole('textbox', { name: 'New thought' });
  await field.fill(text);
  await field.press('Enter');
  await expect(field).toHaveCount(0);
  await expect(thoughts(page).filter({ hasText: shown })).toHaveText(shown);
}

const chip = (page) => page.getByRole('list', { name: 'Thoughts and tasks' }).getByRole('button', { name: '#kitchen' }).first();
const sheet = (page) => page.getByRole('dialog', { name: 'This thought' });
const bead = (page, list, name) => page.getByRole('list', { name: list, exact: true }).getByRole('button', { name });

test('a dried thought in the book leads to what it links to, in another file', async ({ page }) => {
  await newFile(page, 'tea-home');
  await addThought(page, 'Tea shelf #kitchen', 'Tea shelf');
  await addThought(page, 'Sort the [[Tea shelf]] #kitchen', 'Sort the Tea shelf');
  await thoughts(page).getByText('Sort the').tap();
  await page.getByRole('navigation', { name: 'This thought' }).getByRole('button', { name: 'State' }).tap();
  await page.getByRole('dialog', { name: 'State' }).getByRole('button', { name: 'Done', exact: true }).tap();
  await command(page, 'clear');
  await expect(thoughts(page)).toHaveText(['Tea shelf']);

  await chip(page).tap();
  await expect(page.getByRole('list', { name: 'Pressed in the book', exact: true }).getByRole('button')).toHaveCount(1);
  await page.getByRole('button', { name: 'Back', exact: true }).tap();
  // Move the linked thought to another file.
  await command(page, 'new tea-other');
  await addThought(page, 'Kettle #kitchen', 'Kettle');
  await chip(page).tap();
  await bead(page, 'tea-home', 'Tea shelf').tap();
  await sheet(page).getByRole('button', { name: 'Bring it to tea-other' }).tap();

  await bead(page, 'Pressed in the book', 'Sort the Tea shelf').tap();
  await sheet(page).getByRole('button', { name: 'Open it in the book' }).tap();
  const card = page.getByRole('button', { name: /Tea shelf.*tea-other/ });
  await expect(card).toBeVisible();
  await card.tap();
  await expect(page.getByRole('heading', { name: 'Tea shelf' })).toBeVisible();
});
