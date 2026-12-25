const { test, expect } = require('@playwright/test');

async function keep(page, thought) {
  await page.goto('/');
  const field = page.getByRole('textbox');
  await field.fill(thought);
  await field.press('Enter');
  await page.getByRole('button', { name: 'Done for now' }).click();
  await expect(page.getByRole('button', { name: thought })).toBeVisible();
}

test('a thought is still there after a reload', async ({ page }) => {
  await keep(page, 'Water the fern');
  await page.reload();
  await page.getByRole('button', { name: 'Look back' }).click();
  await expect(page.getByText('Water the fern')).toBeVisible();
});

test('a dried thought is kept in the book', async ({ page }) => {
  await keep(page, 'The light is too bright');
  await page.getByRole('button', { name: 'The light is too bright' }).click();
  await page.getByRole('button', { name: 'Dry this flower' }).click();
  await page.getByRole('button', { name: 'Book', exact: true }).click();
  await expect(page.getByText('The light is too bright')).toBeVisible();
});

// Each context is its own device, with its own storage, meeting at the throwaway garden.
async function joinHere(page) {
  await page.getByRole('button', { name: 'Join the garden' }).click();
  await expect(page.getByText('Together', { exact: true })).toBeVisible();
}

test('a second device joins and finds the thought', async ({ browser }) => {
  // The first device joins from Files: an empty garden is not offered on the writing page.
  const mac = await (await browser.newContext()).newPage();
  await keep(mac, 'Buy tulip bulbs');
  await mac.getByRole('button', { name: 'Files' }).click();
  await mac.getByRole('button', { name: 'Shared garden' }).click();
  await joinHere(mac);

  const phone = await (await browser.newContext()).newPage();
  await phone.goto('/');
  await phone.getByRole('button', { name: 'Look back' }).click();
  await phone.getByRole('button', { name: 'Files' }).click();
  await phone.getByRole('button', { name: 'Shared garden' }).click();
  await joinHere(phone);
  await phone.goto('/');
  await phone.getByRole('button', { name: 'Look back' }).click();
  await expect(phone.getByText('Buy tulip bulbs')).toBeVisible();
});

// Once an endless loop (OML0090): the empty page is still in its field when the button is tapped.
test('the writing page offers the garden to a new device', async ({ page }) => {
  await page.goto('/');
  await page.getByRole('button', { name: 'Join your garden' }).click();
  await expect(page.getByRole('button', { name: 'Join the garden' })).toBeVisible();
  await page.getByRole('button', { name: 'Back to writing' }).click();
  await expect(page.getByRole('textbox')).toBeFocused();
});
