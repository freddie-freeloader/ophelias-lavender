const { expect } = require('@playwright/test');

// Types a `:` command in Files.
async function command(page, text) {
  await page.keyboard.press(':');
  const line = page.getByRole('textbox', { name: 'Command' });
  await line.fill(text);
  await line.press('Enter');
}

async function addThought(page, text) {
  await page.getByRole('button', { name: '+ Add a thought' }).click();
  const field = page.getByRole('textbox', { name: 'New thought' });
  await field.fill(text);
  await field.press('Enter');
  // A following field may or may not open; close it if it did.
  await expect(page.getByRole('list', { name: 'Thoughts and tasks' })).toContainText(text);
  const stop = page.getByRole('button', { name: 'Stop typing' });
  await page.waitForTimeout(500);
  if (await stop.isVisible()) await stop.click();
  await expect(field).toHaveCount(0);
}

// The files that `:find` lists this thought in.
async function filesWith(page, text) {
  await command(page, `find ${text}`);
  const list = page.getByRole('list', { name: 'Search results' });
  await expect(list.or(page.getByText('Nothing matches in any file.'))).toBeVisible();
  const files = await list.locator('.hit-file').allInnerTexts();
  await page.getByRole('button', { name: 'Close' }).click();
  return files;
}


// Opens the app in Files, on a new file of this name.
async function newFile(page, name) {
  await page.goto('/');
  await page.getByRole('button', { name: 'Look back' }).click();
  await page.getByRole('button', { name: 'Files', exact: true }).click();
  await command(page, `new ${name}`);
}

// The thoughts on screen, top to bottom.
const thoughts = (page) => page.getByRole('list', { name: 'Thoughts and tasks' }).locator('.todo-text');

// What `:w` downloads.
async function saved(page) {
  const [download] = await Promise.all([page.waitForEvent('download'), command(page, 'w')]);
  const chunks = [];
  for await (const chunk of await download.createReadStream()) chunks.push(chunk);
  return Buffer.concat(chunks).toString('utf8');
}

module.exports = { command, addThought, filesWith, newFile, thoughts, saved };
