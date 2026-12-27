// Mail in a file: searches (OML0104), a mail beside the file (OML0105), and a mail put
// there with its words or as something to do (OML0106). The mails are in e2e/maildir.
const { test, expect } = require('@playwright/test');
const { addThought, command, newFile, saved, thoughts } = require('./helpers');

const ORG = `* Ask about the tea
[[mu4e:msgid:tea-1@shop.example][Your tea]]
* [[mu4e:query:from:shop.example][Mails from the shop]]
* [[mu4e:query:flag:unread][Not read yet]]
`;

async function openOrg(page) {
  await newFile(page, 'health');
  await page.locator('input[accept=".org"]').setInputFiles({ name: 'health.org', mimeType: 'text/plain', buffer: Buffer.from(ORG) });
  await expect(thoughts(page)).toHaveText(['Ask about the tea', 'Mails from the shop', 'Not read yet']);
}

test.describe('on a narrow screen', () => {
  test.use({ viewport: { width: 390, height: 844 } });

  test('a search finds its mails each time it is opened, and they unfold', async ({ page }) => {
    await openOrg(page);
    const search = page.getByRole('button', { name: 'Show these mails' }).first();
    await search.click();
    const found = page.locator('.is-search .mail-words > span:first-child');
    await expect(found).toHaveText(['The soft lamp', 'Your Grüner Tee [order 7] is on its way']);
    await page.getByRole('button', { name: /The soft lamp/ }).click();
    await expect(page.locator('.mail-letter')).toContainText('It glows warmly.');
    await search.click();
    await expect(found).toHaveCount(0);

    // One that only Emacs understands says so, and stays as it is.
    await page.getByRole('button', { name: 'Show these mails' }).last().click();
    await expect(page.getByText('This search says more than the app understands. Emacs can run it.')).toBeVisible();
    expect(await saved(page)).toContain('* [[mu4e:query:flag:unread][Not read yet]]');
  });
});

test('a search shows its newest three, and older ones when asked', async ({ page }) => {
  await page.route('**/mail', async (route) => {
    const [name, args] = route.request().postDataJSON().methodCalls[0];
    const said = name === 'Email/query'
      ? { ids: ['a', 'b', 'c', 'd', 'e'].slice(0, args.limit) }
      : { list: args.ids.map((id) => ({ id, messageId: [`${id}@x`], subject: `Mail ${id}`, from: [{ email: 'a@x' }], receivedAt: '2026-12-01T00:00:00Z' })) };
    await route.fulfill({ json: { methodResponses: [[name, said, '0']] } });
  });
  await openOrg(page);
  await page.getByRole('button', { name: 'Show these mails' }).first().click();
  await expect(page.locator('.mail-who')).toHaveCount(3);
  await page.getByRole('button', { name: 'Show older ones' }).click();
  await expect(page.locator('.mail-who')).toHaveCount(5);
  await expect(page.getByRole('button', { name: 'Show older ones' })).toHaveCount(0);
});

test('a search is linked from an opened thought', async ({ page }) => {
  await page.goto('/');
  await page.getByRole('textbox').fill('Choose a lamp');
  await page.getByRole('textbox').press('Enter');
  await page.getByRole('button', { name: 'Done for now' }).click();
  await page.getByRole('button', { name: 'Choose a lamp' }).click();
  await page.getByRole('button', { name: 'Link a mail…' }).click();
  await page.getByRole('textbox', { name: /Find a mail/ }).fill('subject:lamp from:shop');
  await expect(page.locator('.mail-find .card-words')).toHaveText(['The soft lamp']);
  await page.getByRole('button', { name: 'Link this search' }).click();
  await expect(page.getByRole('heading', { name: 'Searches in your mail' })).toBeVisible();
  await page.getByRole('button', { name: 'Mails: subject:lamp from:shop' }).click();
  await page.getByRole('button', { name: /The soft lamp/ }).click();
  await expect(page.getByText('It glows warmly.')).toBeVisible();
});

test('on a wide screen a mail opens beside the file', async ({ page }) => {
  await openOrg(page);
  const beside = page.getByRole('region', { name: 'The mail' });
  await page.getByRole('button', { name: 'Your tea' }).click();
  await expect(beside).toContainText('the Kännchen is packed too.');
  await expect(beside).toContainText('Jörg Teeladen, 21 December');
  await expect(page.locator('.mail-letter')).toHaveCount(0);

  await beside.getByRole('button', { name: 'Make it something to do' }).click();
  await expect(beside.getByRole('button', { name: 'Make it something to do' })).toHaveCount(0);
  await beside.getByRole('button', { name: 'Write a thought under it' }).click();
  const field = page.getByRole('textbox', { name: 'New thought' });
  await expect(field).toBeFocused();
  await page.waitForTimeout(300);
  await page.keyboard.type('Buy a strainer');
  await expect(beside).toContainText('the Kännchen is packed too.');
  await page.getByRole('button', { name: 'Stop typing' }).click();
  await expect(thoughts(page)).toHaveText(['Ask about the tea', 'Buy a strainer', 'Mails from the shop', 'Not read yet']);

  // One from a search takes its place, and offers nothing for a thought that is not its own.
  await page.getByRole('button', { name: 'Show these mails' }).first().click();
  await page.getByRole('button', { name: /The soft lamp/ }).click();
  await expect(beside).toContainText('It glows warmly.');
  await expect(beside.getByRole('button')).toHaveText(['Close']);
  await page.keyboard.press('Escape');
  await expect(beside).toHaveCount(0);

  // A narrower window unfolds it under its line, and the side comes back when asked for.
  await page.getByRole('button', { name: 'Your tea' }).click();
  await page.getByRole('button', { name: 'Show the files' }).click();
  await expect(beside).toHaveCount(0);
  await page.getByRole('button', { name: 'Your tea' }).click();
  await page.setViewportSize({ width: 900, height: 800 });
  await expect(page.locator('.mail-letter')).toContainText('the Kännchen is packed too.');
  await expect(beside).toHaveCount(0);

  const org = await saved(page);
  expect(org).toMatch(/^\* TODO Ask about the tea$/m);
  expect(org).toMatch(/^\*\* Buy a strainer$/m);
});

test('a mail is put in a file as something to do, with its words', async ({ page }) => {
  await newFile(page, 'health');
  await addThought(page, 'Drink more tea');
  await command(page, 'mail');
  await page.getByRole('button', { name: /Grüner Tee/ }).click();
  await page.getByRole('button', { name: 'Put it in a file' }).click();
  await page.getByRole('checkbox', { name: 'Make it something to do' }).check();
  await page.getByRole('checkbox', { name: 'Keep its words too' }).check();
  await page.locator('.place-files').getByRole('button', { name: 'health' }).click();
  await expect(page.getByText('It is in health now.')).toBeVisible();
  await page.getByRole('button', { name: 'Back' }).click();
  // The marks of the quote are for org, and not shown.
  await expect(page.locator('.todo-description')).toHaveText('Hello,\n\nthe Kännchen is packed too.');
  expect(await saved(page)).toMatch(/\* TODO \[\[mu4e:msgid:tea-1@shop\.example\]\[Your Grüner Tee order 7 is on its way\]\]\n(:.*\n)+#\+begin_quote\nHello,\n\nthe Kännchen is packed too\.\n#\+end_quote\n/);
});

test("a mail is put on today's page", async ({ page }) => {
  await newFile(page, 'health');
  await command(page, 'mail');
  await page.getByRole('button', { name: /The soft lamp/ }).click();
  await page.getByRole('button', { name: 'Put it in a file' }).click();
  await page.getByRole('button', { name: "Today's page" }).click();
  await expect(page.getByText("It is on today's page now.")).toBeVisible();
  await page.getByRole('button', { name: 'Back' }).click();
  await page.getByRole('navigation', { name: 'Files' }).getByRole('button', { name: /^\d+ [A-Z][a-z]+$/ }).click();
  await expect(thoughts(page)).toHaveText(['The soft lamp']);
});
