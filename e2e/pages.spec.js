// The outline and its keys, checked through what `:w` writes.
const { test, expect } = require('@playwright/test');
const { command, addThought, filesWith, newFile, thoughts, saved } = require('./helpers');

// The headlines as they are saved, stars and states included.
const outline = async (page) => (await saved(page)).split('\n').filter((line) => /^\*+ /.test(line));

async function three(page, file) {
  await newFile(page, file);
  for (const thought of ['Kettle', 'Mug', 'Spoon']) await addThought(page, thought);
}

const press = async (page, ...keys) => {
  for (const key of keys) await page.keyboard.press(key);
};

test('j and k move, and Enter goes round the states', async ({ page }) => {
  await three(page, 'states');
  await press(page, 'g', 'g', 'Enter', 'j', 'Enter', 'Enter', 'j', 'Enter', 'Enter', 'Enter', 'k', 'k', 'Enter');
  expect(await outline(page)).toEqual(['* DOING Kettle', '* DOING Mug', '* DONE Spoon']);
});

test('indent and outdent', async ({ page }) => {
  await three(page, 'indent');
  await press(page, 'g', 'g', 'j', '>');
  expect(await outline(page)).toEqual(['* Kettle', '** Mug', '* Spoon']);
  await press(page, '<');
  expect(await outline(page)).toEqual(['* Kettle', '* Mug', '* Spoon']);
});

test('delete, paste, undo and redo', async ({ page }) => {
  await three(page, 'moving');
  await press(page, 'g', 'g', 'x');
  await expect(thoughts(page)).toHaveText(['Mug', 'Spoon']);
  await press(page, 'p');
  await expect(thoughts(page)).toHaveText(['Mug', 'Kettle', 'Spoon']);
  await press(page, 'u');
  await expect(thoughts(page)).toHaveText(['Mug', 'Spoon']);
  await press(page, 'u');
  await expect(thoughts(page)).toHaveText(['Kettle', 'Mug', 'Spoon']);
  await press(page, 'Control+r');
  await expect(thoughts(page)).toHaveText(['Mug', 'Spoon']);
});

test('o and s open a thought below and under', async ({ page }) => {
  await three(page, 'adding');
  const field = page.getByRole('textbox', { name: /thought|task|title/i });
  for (const [key, text] of [['o', 'Saucer'], ['s', 'Chipped']]) {
    await press(page, 'g', 'g', key);
    await field.fill(text);
    await field.press('Enter');
    await page.waitForTimeout(500);
    await page.keyboard.press('Escape');
    await page.keyboard.press('Escape');
    await expect(page.getByRole('textbox')).toHaveCount(0);
  }
  expect(await outline(page)).toEqual(['* Kettle', '** Chipped', '* Saucer', '* Mug', '* Spoon']);
});

test('a refiled thought leaves this file for the other', async ({ page }) => {
  await newFile(page, 'cellar');
  await addThought(page, 'Old jars');
  await command(page, 'new kitchen');
  await addThought(page, 'Descale the kettle');
  await command(page, 'refile cellar');
  await expect.poll(async () => (await filesWith(page, 'Descale the kettle')).join()).toBe('cellar.org');
});

test('a dried thought can be planted again', async ({ page }) => {
  await newFile(page, 'drying');
  await addThought(page, 'Too loud today');
  await press(page, 'Enter', 'Enter', 'Enter');
  await command(page, 'clear');
  await expect(thoughts(page)).toHaveCount(0);
  await command(page, 'book');
  await page.getByRole('button', { name: /Too loud today/ }).click();
  await page.getByRole('button', { name: /Plant it again/ }).click();
  await expect.poll(async () => (await filesWith(page, 'Too loud today')).join()).toBe('drying.org');
});
