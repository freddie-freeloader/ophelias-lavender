// Threads: tap a tag to see its thoughts from every page.
const { test, expect } = require('@playwright/test');
const { command, newFile, thoughts } = require('./helpers');

test.use({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });

// The `#tag` leaves the words and becomes a chip, so the usual helper cannot wait for the text.
async function addThought(page, text) {
  await page.getByRole('button', { name: '+ Add a thought' }).click();
  const field = page.getByRole('textbox', { name: 'New thought' });
  await field.fill(text);
  await field.press('Enter');
  await expect(field).toHaveCount(0);
  await expect(thoughts(page).filter({ hasText: text.split(' #')[0] })).toHaveText(text.split(' #')[0]);
}

const beads = (page, name) => page.getByRole('list', { name, exact: true }).getByRole('button');
const sheet = (page) => page.getByRole('dialog', { name: 'This thought' });

// Two pages that share a tag, ending on the second.
async function twoPages(page) {
  await newFile(page, 'thread-shelf');
  await addThought(page, 'The fern likes shade #balcony');
  await command(page, 'new thread-desk');
  await addThought(page, 'Tidy up #balcony');
  await addThought(page, 'Something else #sensory');
}

const open = (page) => page.getByRole('list', { name: 'Thoughts and tasks' }).getByRole('button', { name: '#balcony' }).tap();

test('a tapped tag shows its thoughts from every page', async ({ page }) => {
  await twoPages(page);
  await open(page);
  await expect(page.getByRole('heading', { name: '#balcony' })).toBeVisible();
  await expect(page.getByText('2 thoughts on 2 pages')).toBeVisible();
  await expect(beads(page, 'thread-desk')).toHaveText(['Tidy up']);
  await expect(beads(page, 'thread-shelf')).toHaveText(['The fern likes shade']);
  await page.getByRole('button', { name: 'Back', exact: true }).tap();
  await expect(thoughts(page)).toHaveText(['Tidy up', 'Something else']);
});

test('a thought on the thread leads to its page', async ({ page }) => {
  await twoPages(page);
  await open(page);
  await beads(page, 'thread-shelf').tap();
  await sheet(page).getByRole('button', { name: 'Go to its page' }).tap();
  await expect(thoughts(page)).toHaveText(['The fern likes shade']);
});

test('a thought is brought here, and Undo puts it back', async ({ page }) => {
  await twoPages(page);
  await open(page);
  await beads(page, 'thread-shelf').tap();
  await sheet(page).getByRole('button', { name: 'Bring it to thread-desk' }).tap();
  await expect(beads(page, 'thread-desk')).toHaveText(['Tidy up', 'The fern likes shade']);
  await page.getByRole('button', { name: 'Undo', exact: true }).tap();
  await expect(beads(page, 'thread-shelf')).toHaveText(['The fern likes shade']);

  await beads(page, 'thread-shelf').tap();
  await sheet(page).getByRole('button', { name: 'Bring it to thread-desk' }).tap();
  await page.getByRole('button', { name: 'Back', exact: true }).tap();
  await expect(thoughts(page)).toHaveText(['Tidy up', 'Something else', 'The fern likes shade']);
  // It really left the other page.
  await page.locator('.menu-door').tap();
  await page.getByRole('dialog', { name: 'Files and more' }).getByRole('button', { name: /thread-shelf/ }).tap();
  await expect(thoughts(page)).toHaveCount(0);
});

test('a dried thought rests at the end of its thread, and opens in the book', async ({ page }) => {
  await newFile(page, 'thread-dry');
  await addThought(page, 'A lemon tree one day #balcony');
  await addThought(page, 'Keep this one #balcony');
  await thoughts(page).getByText('A lemon tree one day').tap();
  await page.getByRole('navigation', { name: 'This thought' }).getByRole('button', { name: 'State' }).tap();
  await page.getByRole('dialog', { name: 'State' }).getByRole('button', { name: 'Done', exact: true }).tap();
  await command(page, 'clear');
  await expect(thoughts(page)).toHaveText(['Keep this one']);

  await open(page);
  await expect(beads(page, 'Pressed in the book')).toHaveText(['A lemon tree one day']);
  await beads(page, 'Pressed in the book').tap();
  await sheet(page).getByRole('button', { name: 'Open it in the book' }).tap();
  await expect(page.getByRole('heading', { name: '#balcony' })).toHaveCount(0);
  await expect(page.getByText('A lemon tree one day')).toBeVisible();
});
