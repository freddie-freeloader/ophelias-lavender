// The writing field and its caret.
const { test, expect } = require('@playwright/test');
const { addThought, newFile } = require('./helpers');

// OML0087: after arrows, Esc should leave the cursor where it was moved to, as
// Vim does when typing ended there.
test('Esc after the arrows leaves the cursor where it was moved', async ({ page }) => {
  test.fail();
  await newFile(page, 'caret');
  await addThought(page, 'abcdef');
  await page.keyboard.press('e');
  const field = page.getByRole('textbox');
  await expect(field).toHaveValue('abcdef');
  await page.waitForTimeout(500);
  for (let i = 0; i < 3; i++) await field.press('ArrowLeft', { delay: 30 });
  await field.press('Escape');
  await page.keyboard.press('x');
  await expect(field).toHaveValue('abdef');
});

// OML0092: no pause at all after Enter.
test('what is typed right after Enter arrives in the new field', async ({ page }) => {
  test.fail();
  await page.goto('/');
  const field = page.getByRole('textbox');
  for (const thought of ['First', 'Second', 'Third', 'Fourth', 'Fifth']) {
    await field.pressSequentially(thought);
    await expect(field).toHaveValue(thought);
    await field.press('Enter');
  }
});
