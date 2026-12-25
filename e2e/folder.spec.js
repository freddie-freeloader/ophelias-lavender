// The org-roam folder, stood in for by a private browser folder: what "Emacs" writes
// there is written by the test.
const { test, expect } = require('@playwright/test');

const pad = (n) => String(n).padStart(2, '0');
const now = new Date();
const today = `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`;
const day = `daily/${today}.org`;
// As `org-roam-dailies` leaves a new day.
const fromRoam = `:PROPERTIES:\n:ID:       from-org-roam\n:END:\n#+title: ${today}\n\n* Captured in Emacs\n`;

const emacs = (page, text) =>
  page.evaluate(async ([name, text]) => {
    const root = await (await navigator.storage.getDirectory()).getDirectoryHandle('roam', { create: true });
    const daily = await root.getDirectoryHandle('daily', { create: true });
    const writable = await (await daily.getFileHandle(name, { create: true })).createWritable();
    await writable.write(text);
    await writable.close();
  }, [`${today}.org`, text]);

const inFolder = (page) =>
  page.evaluate(async (name) => {
    const root = await (await navigator.storage.getDirectory()).getDirectoryHandle('roam');
    const daily = await root.getDirectoryHandle('daily');
    return (await (await daily.getFileHandle(name)).getFile()).text();
  }, `${today}.org`);

async function connectWithExistingDay(page) {
  await page.addInitScript(() => {
    window.showDirectoryPicker = async () =>
      (await navigator.storage.getDirectory()).getDirectoryHandle('roam', { create: true });
  });
  await page.goto('/');
  await emacs(page, fromRoam);
  const field = page.getByRole('textbox');
  await field.fill('Water the fern');
  await field.press('Enter');
  await page.getByRole('button', { name: 'Done for now' }).click();
  await page.getByRole('button', { name: 'Files', exact: true }).click();
  await page.getByRole('button', { name: 'Emacs folder' }).click();
  await page.getByRole('button', { name: 'Choose folder' }).click();
  await page.getByRole('button', { name: 'Connect the folder' }).click();
  await page.getByRole('button', { name: 'Add my new pages to it' }).click();
  await expect.poll(() => inFolder(page)).toContain('Water the fern');
}

test(`Emacs edits are read back from a day org-roam made first (${day})`, async ({ page }) => {
  await connectWithExistingDay(page);
  await emacs(page, (await inFolder(page)).replace('Water the fern', 'Water the fern gently'));
  await page.getByRole('button', { name: 'Sync now' }).click();
  await expect(page.getByRole('status').filter({ hasText: 'from Emacs' })).toBeVisible();
  await page.getByRole('button', { name: 'Back to Files' }).click();
  await expect(page.getByText('Water the fern gently')).toBeVisible();
  expect(await inFolder(page)).toContain('* Captured in Emacs');
});

test('changes in the app still reach a day org-roam made first', async ({ page }) => {
  await connectWithExistingDay(page);
  await page.getByRole('button', { name: 'Back to Files' }).click();
  await page.getByRole('button', { name: '+ Add a thought' }).click();
  const added = page.getByRole('textbox', { name: 'New thought' });
  await added.fill('Buy tulip bulbs');
  await added.press('Enter');
  await expect.poll(() => inFolder(page)).toContain('Buy tulip bulbs');
  const text = await inFolder(page);
  expect(text).toContain('* Captured in Emacs');
  expect(text).toContain(':ID:       from-org-roam');
});

test('a page the app did not add is never written over', async ({ page }) => {
  await connectWithExistingDay(page);
  const theirs = `* Elsewhere\n:PROPERTIES:\n:ML_PAGE: ${today} thoughts 9.org\n:END:\n** From another device\n`;
  await emacs(page, (await inFolder(page)) + theirs);
  await page.getByRole('button', { name: 'Sync now' }).click();
  await page.waitForTimeout(2000);
  expect(await inFolder(page)).toContain(theirs);
});
