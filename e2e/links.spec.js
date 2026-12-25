// Typing `[[` offers the page's thoughts.
const { test, expect } = require('@playwright/test');

async function twoThoughts(page) {
  await page.goto('/');
  const field = page.getByRole('textbox');
  for (const thought of ['Tea shelf', 'Teapot lid']) {
    await field.fill(thought);
    await field.press('Enter');
    await expect(field).toHaveValue('');
    // The new field places its caret a moment after it opens.
    await page.waitForTimeout(300);
  }
  await field.pressSequentially('Sort the [[tea', { delay: 30 });
  await expect(page.getByRole('option')).toHaveText(['Tea shelf', 'Teapot lid']);
  return field;
}

async function linked(page, field, name) {
  await expect(field).toHaveValue(`Sort the [[${name}]]`);
  await expect(page.getByRole('listbox')).toHaveCount(0);
  await field.pressSequentially(' today', { delay: 30 });
  await expect(field).toHaveValue(`Sort the [[${name}]] today`);
  await field.press('Enter');
  await page.getByRole('button', { name: 'Done for now' }).click();
  await expect(page.getByRole('button', { name: `Sort the ${name} today` })).toBeVisible();
}

test('the keys choose a name, and writing carries on', async ({ page }) => {
  const field = await twoThoughts(page);
  await field.press('ArrowDown');
  await field.press('Enter');
  await linked(page, field, 'Teapot lid');
});

test('a tap chooses a name, and the field keeps the focus', async ({ page }) => {
  const field = await twoThoughts(page);
  await page.getByRole('option', { name: 'Tea shelf' }).click();
  await expect(field).toBeFocused();
  await linked(page, field, 'Tea shelf');
});

test('a name can be chosen in the middle of a line', async ({ page }) => {
  const field = await twoThoughts(page);
  await field.press('Escape');
  await field.fill('Sort  today');
  await field.press('Home');
  for (let i = 0; i < 5; i++) await field.press('ArrowRight');
  await field.pressSequentially('[[tea', { delay: 30 });
  await field.press('Enter');
  await expect(field).toHaveValue('Sort [[Tea shelf]] today');
  await page.waitForTimeout(300);
  await field.pressSequentially('!', { delay: 30 });
  await expect(field).toHaveValue('Sort [[Tea shelf]]! today');
});
