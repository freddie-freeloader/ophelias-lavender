// Mails from a Maildir, beside a thought (OML0101). The mails are in e2e/maildir.
const { test, expect } = require('@playwright/test');
const { saved } = require('./helpers');

async function openThought(page, text) {
  await page.goto('/');
  const field = page.getByRole('textbox');
  await field.fill(text);
  await field.press('Enter');
  await expect(field).toHaveValue('');
  await page.getByRole('button', { name: 'Done for now' }).click();
  await page.getByRole('button', { name: text }).click();
}

test('a mail is found, linked, read, and written as mu4e writes it', async ({ page }) => {
  await openThought(page, 'Drink more tea');
  await page.getByRole('button', { name: 'Link a mail…' }).click();
  const field = page.getByRole('textbox', { name: 'Find a mail by its subject or sender' });
  // The newest first, and nothing from the trash.
  await expect(page.locator('.mail-find .card-words')).toHaveText(['The soft lamp', 'Your Grüner Tee [order 7] is on its way']);

  await field.fill('jörg');
  await expect(page.locator('.mail-find .card-words')).toHaveText(['Your Grüner Tee [order 7] is on its way']);
  await page.getByRole('button', { name: /Grüner Tee/ }).click();

  await expect(field).toHaveCount(0);
  await page.getByRole('button', { name: /Your Grüner Tee order 7 is on its way/ }).click();
  await expect(page.getByText('the Kännchen is packed too.')).toBeVisible();
  await expect(page.getByText('Jörg Teeladen · 2026-12-21')).toBeVisible();

  await page.keyboard.press('Escape');
  await expect(page.getByRole('heading', { name: 'Drink more tea' })).toBeVisible();
});

test('the link is kept in the org file, and through a reload', async ({ page }) => {
  await openThought(page, 'Choose a lamp');
  await page.getByRole('button', { name: 'Link a mail…' }).click();
  await page.getByRole('button', { name: /The soft lamp/ }).click();
  await expect(page.getByRole('heading', { name: 'Mails' })).toBeVisible();
  await page.waitForTimeout(500);
  await page.reload();
  await page.getByRole('button', { name: 'Look back' }).click();
  await page.getByRole('button', { name: 'Files', exact: true }).click();
  await page.getByRole('navigation', { name: 'Files' }).getByRole('listitem').getByRole('button').first().click();
  await expect(page.getByRole('list', { name: 'Thoughts and tasks' })).toContainText('Choose a lamp');
  expect(await saved(page)).toContain('[[mu4e:msgid:lamp-1@shop.example][The soft lamp]]');
});

test('a mail written only in HTML is read as plain words', async ({ page }) => {
  await openThought(page, 'Choose a lamp');
  await page.getByRole('button', { name: 'Link a mail…' }).click();
  await page.getByRole('button', { name: /The soft lamp/ }).click();
  await page.getByRole('button', { name: /The soft lamp/ }).click();
  await expect(page.locator('.note-body')).toHaveText('It glows warmly.');
});

test('nothing found, and no mail at all, are said softly', async ({ page }) => {
  await openThought(page, 'Drink more tea');
  await page.getByRole('button', { name: 'Link a mail…' }).click();
  await page.getByRole('textbox', { name: /Find a mail/ }).fill('zebra');
  await expect(page.getByText('No mail by those words.')).toBeVisible();
  await page.getByRole('button', { name: 'Cancel' }).click();

  await page.route('**/.well-known/jmap', (route) => route.fulfill({ status: 404 }));
  await page.reload();
  await openThought(page, 'Something else');
  await page.getByRole('button', { name: 'Link a mail…' }).click();
  await expect(page.getByText('No mail is offered here yet.')).toBeVisible();
});

test('another website cannot read the mail', async ({ request }) => {
  const asked = { methodCalls: [['Email/query', { accountId: 'maildir' }, '0']] };
  const own = await request.post('/mail', { data: asked });
  expect(own.status()).toBe(200);
  const elsewhere = { 'Sec-Fetch-Site': 'cross-site', Origin: 'https://elsewhere.example' };
  expect((await request.post('/mail', { data: asked, headers: elsewhere })).status()).toBe(403);
  expect((await request.get('/.well-known/jmap', { headers: elsewhere })).status()).toBe(403);
});
