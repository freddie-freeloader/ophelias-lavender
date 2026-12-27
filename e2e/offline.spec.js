// A release, served and then switched off, as when the Mac sleeps (OML0076).
const { test, expect } = require('@playwright/test');
const { execFileSync, spawn } = require('node:child_process');
const { mkdtempSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { join, resolve } = require('node:path');

const root = resolve(__dirname, '..');
const port = require('./ports').offline;
const url = `http://127.0.0.1:${port}`;

test('the app opens and keeps a thought while the server sleeps', async ({ page }) => {
  test.setTimeout(180_000);
  const site = join(mkdtempSync(join(tmpdir(), 'mental-log-e2e-site-')), 'site');
  execFileSync(join(root, 'release.sh'), [site], { stdio: 'ignore' });
  const garden = mkdtempSync(join(tmpdir(), 'mental-log-e2e-offline-'));
  const server = spawn(join(root, 'jmap-stub/target/release/garden'), [site, garden, String(port)], { stdio: 'ignore' });
  try {
    await expect.poll(() => fetch(url).then((r) => r.status).catch(() => 0)).toBe(200);
    await page.goto(url);
    await expect(page.getByRole('textbox')).toBeVisible();
    // The worker has the whole copy once it is ready.
    await page.evaluate(() => navigator.serviceWorker.ready);
  } finally {
    server.kill();
  }
  await expect.poll(() => fetch(url).then(() => 'awake').catch(() => 'asleep')).toBe('asleep');

  await page.reload();
  const field = page.getByRole('textbox');
  await field.fill('Written while it slept');
  await field.press('Enter');
  await page.getByRole('button', { name: 'Done for now' }).click();
  // Kept, before the app is opened again.
  await expect(page.getByRole('button', { name: 'Written while it slept' })).toBeVisible();
  await page.reload();
  await page.getByRole('button', { name: 'Look back' }).click();
  await expect(page.getByText('Written while it slept')).toBeVisible();
});
