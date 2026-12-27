// Mails from a Maildir, beside a thought (OML0101). The mails are in e2e/maildir.
const { test, expect } = require('@playwright/test');
const { command, newFile, saved, thoughts } = require('./helpers');

// Narrow enough that a mail unfolds under its line, and not beside the file.
test.use({ viewport: { width: 1000, height: 800 } });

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
  await expect(page.locator('.mail-find .card-words')).toHaveText(['The soft lamp', 'Your Grüner Tee [order 7] is on its way', 'Thank you for the tea']);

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

// Opens a file with links as mu4e would leave them.
async function openOrg(page, org) {
  await newFile(page, 'health');
  await page.locator('input[accept=".org"]').setInputFiles({ name: 'health.org', mimeType: 'text/plain', buffer: Buffer.from(org) });
}

const ORG = `* Ask about the tea
From the shop:
[[mu4e:msgid:tea-1@shop.example][Your tea]]
[[mu4e:msgid:lamp-1@shop.example][The soft lamp]]
* [[mu4e:msgid:gone-1@shop.example][A mail from long ago]]
* Sleep well
`;

test('a mail unfolds under its thought in a file, and folds again', async ({ page }) => {
  await openOrg(page, ORG);
  await expect(thoughts(page)).toHaveText(['Ask about the tea', 'A mail from long ago', 'Sleep well']);
  // The link has its own line, so the words under the thought do not say it twice.
  await expect(page.locator('.todo-description')).toHaveText('From the shop:');

  const tea = page.getByRole('button', { name: 'Your tea' });
  await expect(tea).toHaveAttribute('aria-expanded', 'false');
  await tea.click();
  await expect(tea).toHaveAttribute('aria-expanded', 'true');
  await expect(page.locator('.mail-letter')).toContainText('the Kännchen is packed too.');
  await expect(page.locator('.mail-letter')).toContainText('Jörg Teeladen, 21 December');
  await tea.click();
  await expect(page.locator('.mail-letter')).toHaveCount(0);

  // A mail that is gone is said softly, and its words are the thought's own.
  await page.getByRole('button', { name: 'Read this mail' }).click();
  await expect(page.getByText('This mail is not in your mailbox any more. The link stays as it is.')).toBeVisible();

  // Reading changes nothing in the file, and another file starts folded.
  const org = await saved(page);
  expect(org).toContain('[[mu4e:msgid:tea-1@shop.example][Your tea]]');
  expect(org).not.toContain('Kännchen');
  await command(page, 'new other');
  await expect(page.locator('.mail-letter')).toHaveCount(0);
});

test('m unfolds and folds the mails of the chosen thought', async ({ page }) => {
  await openOrg(page, ORG);
  await expect(thoughts(page)).toHaveCount(3);
  await page.keyboard.press('g');
  await page.keyboard.press('g');
  await page.keyboard.press('m');
  await expect(page.locator('.mail-letter')).toHaveCount(2);
  await expect(page.getByText('It glows warmly.')).toBeVisible();
  await page.keyboard.press('m');
  await expect(page.locator('.mail-letter')).toHaveCount(0);
  await page.keyboard.press('G');
  await page.keyboard.press('m');
  await expect(page.getByText('No mail is linked here')).toBeVisible();
});

test('a long mail shows its beginning first', async ({ page }) => {
  const words = Array.from({ length: 60 }, (_, n) => `Line ${n + 1}`).join('\n');
  await page.route('**/mail', async (route) => {
    const answer = await route.fetch();
    const body = await answer.json();
    for (const [name, found] of body.methodResponses) {
      if (name === 'Email/get') for (const mail of found.list) for (const part of Object.values(mail.bodyValues ?? {})) part.value = words;
    }
    await route.fulfill({ response: answer, json: body });
  });
  await openOrg(page, ORG);
  await page.getByRole('button', { name: 'Your tea' }).click();
  await expect(page.locator('.mail-letter')).toContainText('Line 12');
  await expect(page.locator('.mail-letter')).not.toContainText('Line 13');
  await page.getByRole('button', { name: 'Show all of it' }).click();
  await expect(page.locator('.mail-letter')).toContainText('Line 60');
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
