// Whole-app smoke tests. They serve the project folder (run `build` and `glue-build`
// first) with a throwaway garden, so the live app and its garden are never touched.
// Plain `require`: devenv's Playwright is found through NODE_PATH, which `import` ignores.
const { defineConfig } = require('@playwright/test');
const { mkdtempSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { join } = require('node:path');

const garden = mkdtempSync(join(tmpdir(), 'mental-log-e2e-'));
const port = 8047;

module.exports = defineConfig({
  testDir: '.',
  workers: 1,
  timeout: 60_000,
  expect: { timeout: 20_000 },
  use: { baseURL: `http://127.0.0.1:${port}` },
  webServer: {
    command: `../jmap-stub/target/release/garden .. "${garden}" ${port}`,
    url: `http://127.0.0.1:${port}`,
    reuseExistingServer: false,
  },
});
