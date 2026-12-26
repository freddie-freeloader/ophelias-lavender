// Editing by touch: tap a thought, then the thumb bar.
const { test, expect } = require('@playwright/test');
const { addThought, newFile, saved, thoughts } = require('./helpers');

test.use({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });

const bar = (page) => page.getByRole('navigation', { name: 'This thought' });
const writing = (page) => page.getByRole('navigation', { name: 'While writing' });
const press = (where, name) => where.getByRole('button', { name, exact: true }).tap();
const headlines = async (page) => (await saved(page)).split('\n').filter((line) => line.startsWith('*'));

async function twoThoughts(page, file) {
  await newFile(page, file);
  await addThought(page, 'Tidy the balcony');
  await addThought(page, 'Water the fern');
}

test('a tapped thought can be moved in and out, and undone', async ({ page }) => {
  await twoThoughts(page, 'thumb-indent');
  await expect(bar(page)).toBeHidden();
  await thoughts(page).getByText('Water the fern').tap();

  await press(bar(page), 'In');
  expect(await headlines(page)).toEqual(['* Tidy the balcony', '** Water the fern']);

  await thoughts(page).getByText('Water the fern').tap();
  await thoughts(page).getByText('Water the fern').tap();
  await press(bar(page), 'Out');
  expect(await headlines(page)).toEqual(['* Tidy the balcony', '* Water the fern']);

  await thoughts(page).getByText('Water the fern').tap();
  await thoughts(page).getByText('Water the fern').tap();
  await press(bar(page), 'In');
  await page.getByRole('button', { name: 'Undo', exact: true }).tap();
  expect(await headlines(page)).toEqual(['* Tidy the balcony', '* Water the fern']);
});

test('a state is picked directly', async ({ page }) => {
  await twoThoughts(page, 'thumb-state');
  await thoughts(page).getByText('Water the fern').tap();
  for (const [choice, line] of [
    ['Doing', '* DOING Water the fern'],
    ['Done', '* DONE Water the fern'],
    ['To do', '* TODO Water the fern'],
    ['Just a thought', '* Water the fern'],
  ]) {
    await press(bar(page), 'State');
    await press(page.getByRole('dialog', { name: 'State' }), choice);
    expect((await headlines(page))[1]).toBe(line);
    // Saving used the command line, so tap the thought afresh.
    await thoughts(page).getByText('Water the fern').tap();
    await thoughts(page).getByText('Water the fern').tap();
  }
});

test('writing keeps the same places above the keyboard', async ({ page }) => {
  await twoThoughts(page, 'thumb-write');
  await thoughts(page).getByText('Water the fern').tap();
  await press(bar(page), 'Write');

  const field = page.getByRole('textbox', { name: 'Title' });
  await expect(field).toBeFocused();
  await field.fill('Water the big fern');
  await press(writing(page), 'In');
  await expect(field).toBeFocused();
  await press(writing(page), 'Next');

  const next = page.getByRole('textbox', { name: 'New thought' });
  await expect(next).toBeFocused();
  await next.fill('Buy potting soil');
  await press(writing(page), 'Out');
  await press(writing(page), 'Done');
  await expect(next).toHaveCount(0);
  await expect(bar(page)).toBeVisible();
  expect(await headlines(page)).toEqual(['* Tidy the balcony', '** Water the big fern', '* Buy potting soil']);
});

test('More adds a step, writes a description and deletes', async ({ page }) => {
  await twoThoughts(page, 'thumb-more');
  const more = page.getByRole('dialog', { name: 'More' });

  await thoughts(page).getByText('Tidy the balcony').tap();
  await press(bar(page), 'More');
  await press(more, 'Add a step under it');
  await page.getByRole('textbox', { name: 'New thought' }).fill('Sweep');
  await press(writing(page), 'Done');

  await press(bar(page), 'More');
  await press(more, 'Write more about it');
  await page.getByRole('textbox', { name: 'Description' }).fill('With the small broom');
  await press(writing(page), 'Done');
  await expect(page.getByText('With the small broom')).toBeVisible();

  await press(bar(page), 'More');
  await press(more, 'Delete this thought');
  await expect(thoughts(page)).toHaveText(['Tidy the balcony', 'Water the fern']);
  await page.getByRole('button', { name: 'Undo', exact: true }).tap();
  await expect(thoughts(page)).toHaveText(['Tidy the balcony', 'Sweep', 'Water the fern']);
});

test.describe('with a mouse on a wide screen', () => {
  test.use({ viewport: { width: 1280, height: 800 }, hasTouch: false, isMobile: false });

  test('there is no thumb bar, and keys still follow a click', async ({ page }) => {
    await twoThoughts(page, 'thumb-desktop');
    await thoughts(page).getByText('Tidy the balcony').click();
    await expect(bar(page)).toBeHidden();
    await page.keyboard.press('Enter');
    expect((await headlines(page))[0]).toBe('* TODO Tidy the balcony');
  });
});
