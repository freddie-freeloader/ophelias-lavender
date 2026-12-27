// Your mailbox as an outline (OML0103). The mails are in e2e/maildir.
const { test, expect } = require('@playwright/test');
const { addThought, command, newFile, saved, thoughts } = require('./helpers');

const folder = (page, name) => page.getByRole('button', { name, exact: true });

async function openMail(page) {
  await newFile(page, 'health');
  await addThought(page, 'Drink more tea');
  await command(page, 'mail');
  await expect(page.getByRole('heading', { name: 'Mail', exact: true })).toBeVisible();
}

test('folders, mails and answers unfold in place', async ({ page }) => {
  await openMail(page);
  // The inbox is open, the newest first. The trash is not offered.
  await expect(page.locator('.mailbox-folder')).toHaveText(['Inbox', 'Sent']);
  await expect(page.locator('.mailbox-words > span:first-child')).toHaveText(['The soft lamp', 'Your Grüner Tee [order 7] is on its way']);
  await expect(page.getByText('Jörg Teeladen, 21 December')).toBeVisible();

  const tea = page.getByRole('button', { name: /Grüner Tee/ });
  await tea.click();
  await expect(tea).toHaveAttribute('aria-expanded', 'true');
  await expect(page.locator('.mail-letter')).toContainText('the Kännchen is packed too.');
  const answer = page.getByRole('list', { name: 'Answers' }).getByRole('button', { name: /Thank you for the tea/ });
  await expect(answer).toContainText('your answer, 20 December');
  await answer.click();
  await expect(page.getByText('How lovely, I will brew it tonight.')).toBeVisible();

  // Shutting the mail shuts what was open under it.
  await tea.click();
  await expect(page.locator('.mail-letter')).toHaveCount(0);
  await tea.click();
  await expect(page.locator('.mail-letter')).toHaveCount(1);

  await folder(page, 'Sent').click();
  await expect(page.getByText('to Jörg Teeladen, 20 December')).toBeVisible();
  await folder(page, 'Inbox').click();
  await expect(tea).toHaveCount(0);

  await page.keyboard.press('Escape');
  await expect(thoughts(page)).toHaveText(['Drink more tea']);
});

test('a mail is put in the open file, and taken out again', async ({ page }) => {
  await openMail(page);
  await page.getByRole('button', { name: /The soft lamp/ }).click();
  await page.getByRole('button', { name: 'Put it in a file' }).click();
  // Esc leaves only the choice.
  await page.keyboard.press('Escape');
  await page.getByRole('button', { name: 'Put it in a file' }).click();
  await page.locator('.place-files').getByRole('button', { name: 'health' }).click();
  await expect(page.getByText('It is in health now.')).toBeVisible();
  await page.getByRole('button', { name: 'Back' }).click();
  await expect(thoughts(page)).toHaveText(['Drink more tea', 'The soft lamp']);
  expect(await saved(page)).toMatch(/^\* \[\[mu4e:msgid:lamp-1@shop\.example\]\[The soft lamp\]\]$/m);

  await command(page, 'mail');
  await page.getByRole('button', { name: /The soft lamp/ }).click();
  await page.getByRole('button', { name: 'Put it in a file' }).click();
  await page.locator('.place-files').getByRole('button', { name: 'health' }).click();
  await page.getByRole('button', { name: 'Undo' }).click();
  await expect(page.getByRole('button', { name: 'Put it in a file' })).toBeVisible();
  await page.getByRole('button', { name: 'Back' }).click();
  await expect(thoughts(page)).toHaveText(['Drink more tea', 'The soft lamp']);
});

test('a mail is put in another file, which keeps its thoughts', async ({ page }) => {
  await openMail(page);
  await page.keyboard.press('Escape');
  await command(page, 'new home');
  await addThought(page, 'Buy potting soil');
  await command(page, 'mail');
  await page.getByRole('button', { name: /Grüner Tee/ }).click();
  await page.getByRole('button', { name: 'Put it in a file' }).click();
  await page.locator('.place-files').getByRole('button', { name: 'health' }).click();
  await page.getByRole('button', { name: 'Undo' }).click();
  await page.getByRole('button', { name: 'Put it in a file' }).click();
  await page.locator('.place-files').getByRole('button', { name: 'health' }).click();
  await expect(page.getByText('It is in health now.')).toBeVisible();
  await page.keyboard.press('Escape');

  // This page is as it was, and its last change can still be undone.
  await expect(thoughts(page)).toHaveText(['Buy potting soil']);
  await page.getByRole('navigation', { name: 'Files' }).getByRole('button', { name: 'health' }).click();
  await expect(thoughts(page)).toHaveText(['Drink more tea', 'Your Grüner Tee order 7 is on its way']);
  await page.getByRole('button', { name: 'Read this mail' }).click();
  await expect(page.getByText('the Kännchen is packed too.')).toBeVisible();
});

test('a mail put in a new file makes it, and undo still works on this page', async ({ page }) => {
  await openMail(page);
  await page.getByRole('button', { name: /The soft lamp/ }).click();
  await page.getByRole('button', { name: 'Put it in a file' }).click();
  await page.getByRole('textbox', { name: "New file's name" }).fill('lamps');
  await page.getByRole('button', { name: 'Put it there' }).click();
  await expect(page.getByText('It is in lamps now.')).toBeVisible();
  await page.getByRole('button', { name: 'Back' }).click();
  await page.keyboard.press('u');
  await expect(thoughts(page)).toHaveCount(0);
  await page.getByRole('navigation', { name: 'Files' }).getByRole('button', { name: 'lamps' }).click();
  await expect(thoughts(page)).toHaveText(['The soft lamp']);
});

test('older mails come when asked for', async ({ page }) => {
  const all = Array.from({ length: 27 }, (_, n) => `x${n + 1}`);
  await page.route('**/mail', async (route) => {
    const [name, args] = route.request().postDataJSON().methodCalls[0];
    const from = args.position ?? 0;
    const said = {
      'Mailbox/get': { list: [{ id: 'a', name: 'work', totalEmails: 0 }, { id: 'f', parentId: 'a', name: 'INBOX', role: 'inbox', totalEmails: 27 }] },
      'Email/query': { ids: all.slice(from, from + args.limit) },
      'Email/get': { list: (args.ids ?? []).map((id) => ({ id, messageId: [`${id}@x`], subject: `Mail ${id}`, from: [{ email: 'a@x' }], receivedAt: '2026-12-01T00:00:00Z' })).reverse() },
    }[name];
    await route.fulfill({ json: { methodResponses: [[name, said, '0']] } });
  });
  await openMail(page);
  await expect(page.getByRole('heading', { name: 'work' })).toBeVisible();
  const mails = page.locator('.mailbox-words');
  await expect(mails).toHaveCount(20);
  await expect(mails.first()).toContainText('Mail x1');
  await page.getByRole('button', { name: 'Show older ones' }).click();
  await expect(mails).toHaveCount(27);
  await expect(mails.last()).toContainText('Mail x27');
  await expect(page.getByRole('button', { name: 'Show older ones' })).toHaveCount(0);
});

test('no mail offered is said softly', async ({ page }) => {
  await page.route('**/.well-known/jmap', (route) => route.fulfill({ status: 404 }));
  await openMail(page);
  await expect(page.getByText('No mail is offered here yet.')).toBeVisible();
});

test('the outline can be walked with the keyboard', async ({ page }) => {
  await openMail(page);
  await expect(page.getByRole('button', { name: /The soft lamp/ })).toBeVisible();
  await page.getByRole('button', { name: 'Back' }).focus();
  await page.keyboard.press('Tab');
  await expect(folder(page, 'Inbox')).toBeFocused();
  await page.keyboard.press('Tab');
  await page.keyboard.press('Enter');
  await expect(page.getByText('It glows warmly.')).toBeVisible();
});
