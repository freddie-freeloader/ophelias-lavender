// The store can be open in one tab at a time (OML0108). A second one says so, and opens
// by itself once the first has let go.
const { test, expect } = require('@playwright/test');
const { addThought, newFile, thoughts } = require('./helpers');

test('a second tab waits, and opens when the first is closed', async ({ page, context }) => {
  await newFile(page, 'home');
  await addThought(page, 'Water the fern');
  const second = await context.newPage();
  const errors = [];
  second.on('pageerror', (error) => errors.push(error.message));
  await second.goto('/');
  await expect(second.getByRole('heading', { name: 'Open in another tab' })).toBeVisible();
  // The first goes on as before.
  await addThought(page, 'Buy soil');
  await page.waitForTimeout(500);
  await page.close();
  await second.getByRole('button', { name: 'Look back' }).click();
  await second.getByRole('button', { name: 'Files', exact: true }).click();
  await second.getByRole('button', { name: /^home/ }).click();
  await expect(thoughts(second)).toHaveText(['Water the fern', 'Buy soil']);
  expect(errors).toEqual([]);
});

// A page that is just closing, or an older version of the app, may still hold one of the
// two files without having said so.
for (const file of ['mental-log.duckdb', 'mental-log.duckdb.wal']) {
  test(`${file} still held elsewhere is waited for`, async ({ page, context }) => {
    const other = await context.newPage();
    await other.goto('/app.css');
    await other.evaluate(async (name) => {
      const hold = `onmessage = async ({ data }) => {
        const root = await navigator.storage.getDirectory();
        const handle = await (await root.getFileHandle(data, { create: true })).createSyncAccessHandle();
        self.held = handle;
        postMessage('held');
      }`;
      window.holder = new Worker(URL.createObjectURL(new Blob([hold], { type: 'text/javascript' })));
      await new Promise((done, failed) => {
        window.holder.onmessage = done;
        window.holder.onerror = failed;
        window.holder.postMessage(name);
      });
    }, file);
    await page.goto('/');
    await expect(page.getByRole('heading', { name: 'Open in another tab' })).toBeVisible();
    await other.evaluate(() => window.holder.terminate());
    await expect(page.getByRole('button', { name: 'Look back' })).toBeVisible();
  });
}
