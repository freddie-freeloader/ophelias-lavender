// Editing by touch: tap a thought, then the thumb bar.
const { test, expect } = require('@playwright/test');
const { addThought, command, newFile, saved, thoughts } = require('./helpers');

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

test('More moves a thought up and down, with what is under it', async ({ page }) => {
  await twoThoughts(page, 'thumb-reorder');
  const more = page.getByRole('dialog', { name: 'More' });
  await thoughts(page).getByText('Water the fern').tap();
  await press(bar(page), 'More');
  await press(more, 'Move up');
  await expect(thoughts(page)).toHaveText(['Water the fern', 'Tidy the balcony']);

  await press(bar(page), 'More');
  await press(more, 'Move down');
  await expect(thoughts(page)).toHaveText(['Tidy the balcony', 'Water the fern']);
  await page.getByRole('button', { name: 'Undo', exact: true }).tap();
  await expect(thoughts(page)).toHaveText(['Water the fern', 'Tidy the balcony']);
});

test('More moves a thought to another file, and Undo brings it back', async ({ page }) => {
  await newFile(page, 'thumb-shelf');
  await addThought(page, 'Already on the shelf');
  await command(page, 'new thumb-desk');
  await addThought(page, 'Tidy the balcony');
  await addThought(page, 'Water the fern');

  await thoughts(page).getByText('Water the fern').tap();
  await press(bar(page), 'More');
  await press(page.getByRole('dialog', { name: 'More' }), 'Move to a file');
  await press(page.getByRole('dialog', { name: 'Move to a file' }), 'thumb-shelf.org');
  await expect(thoughts(page)).toHaveText(['Tidy the balcony']);
  await page.getByRole('button', { name: 'Undo', exact: true }).tap();
  await expect(thoughts(page)).toHaveText(['Tidy the balcony', 'Water the fern']);
  await page.locator('.menu-door').tap();
  await page.getByRole('dialog', { name: 'Files and more' }).getByRole('button', { name: /thumb-shelf/ }).tap();
  await expect(thoughts(page)).toHaveText(['Already on the shelf']);
});

// A real finger, so that scrolling and the tap after it behave as on a phone.
async function finger(page) {
  const cdp = await page.context().newCDPSession(page);
  const send = (type, x, y) =>
    cdp.send('Input.dispatchTouchEvent', { type, touchPoints: type === 'touchEnd' ? [] : [{ x, y }] });
  return async (row, { dx = 0, dy = 0, hold = 600 }) => {
    const box = await row.boundingBox();
    const [x, y] = [box.x + 20, box.y + box.height / 2];
    await send('touchStart', x, y);
    await page.waitForTimeout(hold);
    for (let step = 1; step <= 5; step++) await send('touchMove', x + (dx * step) / 5, y + (dy * step) / 5);
    await send('touchEnd');
  };
}

test('a held thought is dragged: sideways under another, and up', async ({ page }) => {
  await twoThoughts(page, 'thumb-drag');
  await addThought(page, 'Buy potting soil');
  const drag = await finger(page);
  const row = (name) => thoughts(page).getByText(name);

  await drag(row('Water the fern'), { dx: 30 });
  await expect(page.getByRole('button', { name: 'Undo', exact: true })).toBeVisible();
  expect(await headlines(page)).toEqual(['* Tidy the balcony', '** Water the fern', '* Buy potting soil']);

  const top = await row('Tidy the balcony').boundingBox();
  const soil = await row('Buy potting soil').boundingBox();
  await drag(row('Buy potting soil'), { dy: top.y - soil.y - 20 });
  await expect(thoughts(page)).toHaveText(['Buy potting soil', 'Tidy the balcony', 'Water the fern']);
  await expect(page.locator('.drag-gap, .drag-hint')).toHaveCount(0);
});

test('a swipe without holding moves nothing', async ({ page }) => {
  await twoThoughts(page, 'thumb-swipe');
  const drag = await finger(page);
  await drag(thoughts(page).getByText('Water the fern'), { dy: -120, hold: 0 });
  await expect(thoughts(page)).toHaveText(['Tidy the balcony', 'Water the fern']);
  await expect(page.locator('.drag-gap')).toHaveCount(0);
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
