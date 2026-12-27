// Moving and deleting on one device, seen from another (OML0072).
const { test, expect } = require('@playwright/test');
const { command, addThought, filesWith } = require('./helpers');

async function device(browser) {
  const page = await (await browser.newContext()).newPage();
  await page.goto('/');
  await page.getByRole('button', { name: 'Look back' }).click();
  await page.getByRole('button', { name: 'Files', exact: true }).click();
  await page.getByRole('button', { name: 'Shared garden' }).click();
  await page.getByRole('button', { name: 'Join the garden' }).click();
  await expect(page.getByText('Together', { exact: true })).toBeVisible();
  await page.goto('/');
  await page.getByRole('button', { name: 'Look back' }).click();
  await page.getByRole('button', { name: 'Files', exact: true }).click();
  return page;
}

// Waits until the change is on the Mac.
const onTheMac = (page, has) =>
  expect.poll(async () => has(await (await page.request.get('/garden')).text()), { timeout: 45_000 }).toBe(true);

// Opens the app again, which starts a round with the Mac, and waits for the round to end.
// Reloading sooner would cut it off, again and again.
async function seen(page, text) {
  await page.reload();
  await page.getByRole('button', { name: 'Look back' }).click();
  await page.getByRole('button', { name: 'Files', exact: true }).click();
  await expect(page.getByText('Together', { exact: true })).toBeVisible();
  return (await filesWith(page, text)).join(' | ');
}

test('a thought moved on one device is moved on the other, not copied', async ({ browser }) => {
  const mac = await device(browser);
  await command(mac, 'new kitchen');
  await addThought(mac, 'Descale the kettle');
  await command(mac, 'new cellar');
  await addThought(mac, 'Old jars');
  await onTheMac(mac, (garden) => garden.includes('Descale the kettle') && garden.includes('Old jars'));
  const phone = await device(browser);
  await expect.poll(() => seen(phone, 'Descale the kettle')).toContain('kitchen');

  await mac.getByRole('button', { name: /^kitchen/ }).click();
  await expect(mac.getByRole('list', { name: 'Thoughts and tasks' })).toContainText('Descale the kettle');
  await command(mac, 'refile cellar');
  await expect.poll(async () => (await filesWith(mac, 'Descale the kettle')).join()).toContain('cellar');

  await expect.poll(() => seen(phone, 'Descale the kettle'), { timeout: 60_000 }).toBe('cellar.org');
});

test('a page deleted on one device does not come back from the other', async ({ browser }) => {
  const mac = await device(browser);
  await command(mac, 'new attic');
  await addThought(mac, 'Sort the postcards');
  await onTheMac(mac, (garden) => garden.includes('Sort the postcards'));
  const phone = await device(browser);
  await expect.poll(() => seen(phone, 'Sort the postcards')).toContain('attic');

  await mac.getByRole('button', { name: /^attic/ }).click();
  await command(mac, 'delete');
  await mac.keyboard.press('y');
  await expect.poll(async () => (await filesWith(mac, 'Sort the postcards')).length).toBe(0);

  await expect.poll(() => seen(phone, 'Sort the postcards'), { timeout: 60_000 }).not.toContain('attic');
  // The phone has had its turn: nothing it does brings the page back to the Mac.
  await expect.poll(() => seen(mac, 'Sort the postcards')).not.toContain('attic');
  await mac.getByRole('button', { name: 'Back to writing' }).click();
});
