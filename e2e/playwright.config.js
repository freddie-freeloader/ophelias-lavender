// Whole-app smoke tests. They serve the project folder (run `build` and `glue-build`
// first) with a throwaway garden, so the live app and its garden are never touched.
// Plain `require`: devenv's Playwright is found through NODE_PATH, which `import` ignores.
const { defineConfig } = require('@playwright/test');
const { mkdtempSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { join } = require('node:path');
const ports = require('./ports');

const garden = mkdtempSync(join(tmpdir(), 'mental-log-e2e-'));
const port = ports.garden;
// A stub of its own, so the tests never meet the one `devenv up` runs.
const jmap = `127.0.0.1:${ports.jmap}`;
const tasks = join(mkdtempSync(join(tmpdir(), 'mental-log-e2e-jmap-')), 'tasks.duckdb');

module.exports = defineConfig({
  testDir: '.',
  workers: 1,
  timeout: 60_000,
  expect: { timeout: 20_000 },
  use: { baseURL: `http://127.0.0.1:${port}` },
  webServer: [
    {
      command: `../jmap-stub/target/release/garden .. "${garden}" ${port} maildir`,
      url: `http://127.0.0.1:${port}`,
      reuseExistingServer: false,
    },
    {
      command: '../jmap-stub/target/release/jmap-stub',
      // Small requests, so that every sync test sends and reads in pieces.
      env: { JMAP_STUB_ADDRESS: jmap, JMAP_STUB_DATABASE: tasks, JMAP_STUB_MAX_OBJECTS: '2' },
      url: `http://${jmap}/.well-known/jmap`,
      reuseExistingServer: false,
    },
    // One that asks for a sign-in, with made-up test values.
    {
      command: '../jmap-stub/target/release/jmap-stub',
      env: {
        JMAP_STUB_ADDRESS: `127.0.0.1:${ports.signIn}`,
        JMAP_STUB_DATABASE: join(mkdtempSync(join(tmpdir(), 'mental-log-e2e-signin-')), 'tasks.duckdb'),
        JMAP_STUB_AUTHORIZATION: `Basic ${Buffer.from('tester@example.test:only-for-tests-ü').toString('base64')}`,
      },
      port: ports.signIn,
      reuseExistingServer: false,
    },
  ],
});
