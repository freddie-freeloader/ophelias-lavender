// A release, served and then switched off, as when the Mac sleeps (OML0076).
const { test, expect } = require('@playwright/test');
const { execFileSync, spawn } = require('node:child_process');
const { mkdtempSync, readFileSync, rmSync, writeFileSync } = require('node:fs');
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

// The kept copy opens first after a release. A page that could not open yet has nothing
// to lose, so it goes on with the new version by itself (OML0109).
test('a waiting tab changes to a new release by itself', async ({ page, context }) => {
  test.setTimeout(90_000);
  const site = join(mkdtempSync(join(tmpdir(), 'mental-log-e2e-site-')), 'site');
  execFileSync(join(root, 'release.sh'), [site], { stdio: 'ignore' });
  const garden = mkdtempSync(join(tmpdir(), 'mental-log-e2e-release-'));
  const server = spawn(join(root, 'jmap-stub/target/release/garden'), [site, garden, String(port)], { stdio: 'ignore' });
  const rewrite = (name, from, to) => {
    const text = readFileSync(join(site, name), 'utf8');
    expect(text).toContain(from);
    writeFileSync(join(site, name), text.replace(from, to));
    rmSync(join(site, `${name}.gz`), { force: true });
  };
  try {
    await expect.poll(() => fetch(url).then((r) => r.status).catch(() => 0)).toBe(200);
    await page.goto(url);
    await page.getByRole('textbox').fill('Still typing this');
    await page.evaluate(() => navigator.serviceWorker.ready);
    await expect.poll(() => page.evaluate(() => navigator.serviceWorker.controller !== null)).toBe(true);

    rewrite('index.html', '<h1>Opening your garden…</h1>', '<h1 data-release="new">Opening your garden…</h1>');
    rewrite('sw.js', 'const CACHE = "mental-log-', 'const CACHE = "mental-log-new-');
    const second = await context.newPage();
    await second.goto(url);
    await expect(second.locator('[data-release="new"]')).toHaveText('Open in another tab', { timeout: 30_000 });
    // The tab in use is left alone.
    await expect(page.getByRole('textbox')).toHaveValue('Still typing this');
    await expect(page.locator('#opening')).toHaveCount(0);
  } finally {
    server.kill();
  }
});
