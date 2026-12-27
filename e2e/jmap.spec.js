// `:jmap` against a stub of its own (see playwright.config.js). The test plays the
// other program that changes tasks on the server.
//
// To run the sync tests against a real server instead, with a test account whose
// tasks may all be destroyed:
//   E2E_JMAP_SERVER=http://... E2E_JMAP_USER=... E2E_JMAP_PASSWORD=... e2e jmap
const { test, expect } = require('@playwright/test');
const { command, addThought, filesWith, newFile, thoughts, saved } = require('./helpers');

const server = process.env.E2E_JMAP_SERVER ?? 'http://127.0.0.1:8048';
const user = process.env.E2E_JMAP_USER ?? '';
const password = process.env.E2E_JMAP_PASSWORD ?? '';
const real = Boolean(process.env.E2E_JMAP_SERVER);
const headers = user ? { authorization: `Basic ${Buffer.from(`${user}:${password}`).toString('base64')}` } : {};

// Where the server takes method calls, and for which account.
let found;
async function session(request) {
  if (!found) {
    const body = await (await request.get(`${server}/.well-known/jmap`, { headers })).json();
    found = { apiUrl: body.apiUrl, accountId: body.primaryAccounts['urn:ietf:params:jmap:tasks'] };
  }
  return found;
}

// What a device needs to reach the server.
const reach = (page) =>
  page.addInitScript(
    ([url, name, secret]) => {
      localStorage.setItem('mentalLog.jmap', url);
      if (!name) return;
      localStorage.setItem('mentalLog.jmapUser', name);
      localStorage.setItem('mentalLog.jmapPassword', secret);
    },
    [server, user, password],
  );

// Every test starts with an empty server: it keeps its tasks for the whole run.
test.beforeEach(async ({ page, request }) => {
  const { list } = await call(request, 'Task/get', { ids: null });
  for (let i = 0; i < list.length; i += 2) {
    await call(request, 'Task/set', { destroy: list.slice(i, i + 2).map((task) => task.id) });
  }
  await reach(page);
});

async function call(request, method, args) {
  const { apiUrl, accountId } = await session(request);
  const using = ['urn:ietf:params:jmap:core', 'urn:ietf:params:jmap:tasks'];
  const answer = await request.post(apiUrl, { headers, data: { using, methodCalls: [[method, { accountId, ...args }, 'c1']] } });
  return (await answer.json()).methodResponses[0][1];
}
const tasksNamed = async (request, title) =>
  (await call(request, 'Task/get', { ids: null })).list.filter((task) => task.title === title);
const taskNamed = async (request, title) => (await tasksNamed(request, title))[0];

async function sync(page, result) {
  await command(page, 'jmap');
  await expect(page.getByText(`Synced: ${result}`)).toBeVisible();
}

// A new file with one task that the server already has.
async function synced(page, file, title) {
  await newFile(page, file);
  await addThought(page, title);
  // A new thought is a note; Enter makes it a TODO.
  await page.keyboard.press('Enter');
  await sync(page, '1 sent, 0 pulled, 0 removed');
}

// Server times are compared with local ones; keep the two changes apart.
const later = (page) => page.waitForTimeout(1100);

test('a thought becomes a task, and is not sent twice', async ({ page, request }) => {
  await synced(page, 'once', 'Rinse the teapot');
  await sync(page, '0 sent, 0 pulled, 0 removed');
  expect(await tasksNamed(request, 'Rinse the teapot')).toHaveLength(1);
});

test('a task whose answer was lost is not made twice', async ({ page, request }) => {
  const { apiUrl } = await session(request);
  await newFile(page, 'lost');
  await addThought(page, 'Post the parcel');
  await page.keyboard.press('Enter');
  // The server stores the task, and its answer never arrives.
  const lost = async (route) => {
    if (!route.request().postData()?.includes('Task/set')) return route.continue();
    await route.fetch();
    await route.abort();
  };
  await page.route(apiUrl, lost);
  await command(page, 'jmap');
  await expect(page.getByText('JMAP: no answer from the server')).toBeVisible();
  await page.unroute(apiUrl, lost);
  const [made] = await tasksNamed(request, 'Post the parcel');

  // The list has the task, but nothing here says it is this thought's.
  await command(page, 'jmap');
  await expect(page.getByText(/^Synced:/)).toBeVisible();
  expect((await tasksNamed(request, 'Post the parcel')).map((task) => task.id)).toEqual([made.id]);
  await expect(thoughts(page)).toHaveText(['Post the parcel']);
});

test('a note without a state stays on this device', async ({ page, request }) => {
  await newFile(page, 'notes');
  await addThought(page, 'Only a feeling');
  await sync(page, '0 sent, 0 pulled, 0 removed');
  expect(await tasksNamed(request, 'Only a feeling')).toHaveLength(0);
});

test('a state and a title changed here reach the server', async ({ page, request }) => {
  await synced(page, 'changes', 'Fold the blanket');
  await later(page);
  await page.keyboard.press('Enter');
  await sync(page, '1 sent, 0 pulled, 0 removed');
  expect((await taskNamed(request, 'Fold the blanket')).progress).toBe('in-process');

  await later(page);
  await page.keyboard.press('e');
  const field = page.getByRole('textbox');
  await field.fill('Fold both blankets');
  await field.press('Enter');
  await sync(page, '1 sent, 0 pulled, 0 removed');
  expect(await tasksNamed(request, 'Fold both blankets')).toHaveLength(1);
  expect(await tasksNamed(request, 'Fold the blanket')).toHaveLength(0);
});

test('a thought deleted here is destroyed on the server', async ({ page, request }) => {
  await synced(page, 'gone', 'Old receipt');
  await later(page);
  await page.keyboard.press('x');
  await sync(page, '1 sent, 0 pulled, 0 removed');
  expect(await tasksNamed(request, 'Old receipt')).toHaveLength(0);
});

test('what the server changes, adds and removes arrives here', async ({ page, request }) => {
  await synced(page, 'incoming', 'Call the plumber');
  const task = await taskNamed(request, 'Call the plumber');

  await later(page);
  await call(request, 'Task/set', { update: { [task.id]: { title: 'Call the plumber on Monday', progress: 'completed' } } });
  await sync(page, '0 sent, 1 pulled, 0 removed');
  await expect(thoughts(page)).toHaveText(['Call the plumber on Monday']);
  expect(await saved(page)).toContain('* DONE Call the plumber on Monday');

  await call(request, 'Task/set', { create: { theirs: { taskListIds: task.taskListIds, title: 'Added elsewhere' } } });
  await sync(page, '0 sent, 1 pulled, 0 removed');
  await expect(thoughts(page)).toHaveText(['Call the plumber on Monday', 'Added elsewhere']);

  await call(request, 'Task/set', { destroy: [task.id] });
  await sync(page, '0 sent, 0 pulled, 1 removed');
  await expect(thoughts(page)).toHaveText(['Added elsewhere']);
});

async function retitle(page, title) {
  await page.keyboard.press('e');
  const field = page.getByRole('textbox');
  await field.fill(title);
  await field.press('Enter');
  await expect(thoughts(page)).toHaveText([title]);
}

test('changed on both sides, the later change from the server wins', async ({ page, request }) => {
  await synced(page, 'theirs', 'Paint the gate');
  const task = await taskNamed(request, 'Paint the gate');
  await later(page);
  await retitle(page, 'Paint the gate blue');
  await later(page);
  await call(request, 'Task/set', { update: { [task.id]: { title: 'Paint the gate green' } } });
  await sync(page, '0 sent, 1 pulled, 0 removed');
  await expect(thoughts(page)).toHaveText(['Paint the gate green']);
});

test('changed on both sides, the later change from here wins', async ({ page, request }) => {
  await synced(page, 'ours', 'Oil the hinge');
  const task = await taskNamed(request, 'Oil the hinge');
  await later(page);
  await call(request, 'Task/set', { update: { [task.id]: { title: 'Oil the front hinge' } } });
  await later(page);
  await retitle(page, 'Oil the back hinge');
  await sync(page, '1 sent, 0 pulled, 0 removed');
  expect((await tasksNamed(request, 'Oil the back hinge')).map((t) => t.id)).toEqual([task.id]);
});

test('a saved file opened on another device knows its tasks', async ({ page, request, browser }) => {
  await synced(page, 'travel', 'Water the olive');
  const text = await saved(page);
  expect(text).toContain(':JMAP_ID:');

  const other = await (await browser.newContext()).newPage();
  await reach(other);
  await newFile(other, 'elsewhere');
  await other.locator('input[accept=".org"]').setInputFiles({ name: 'travel.org', mimeType: 'text/plain', buffer: Buffer.from(text) });
  await expect(thoughts(other)).toHaveText(['Water the olive']);
  await sync(other, '0 sent, 0 pulled, 0 removed');
  expect(await tasksNamed(request, 'Water the olive')).toHaveLength(1);
});

test('a server that does not answer changes nothing', async ({ page }) => {
  await page.addInitScript(() => localStorage.setItem('mentalLog.jmap', 'http://127.0.0.1:1'));
  await newFile(page, 'alone');
  await addThought(page, 'Still here');
  await command(page, 'jmap');
  await expect(page.getByText('JMAP: no answer from the server')).toBeVisible();
  await expect(thoughts(page)).toHaveText(['Still here']);
});

// OML0095. The server's clock being ahead is the same as this device's being behind.
test('a change is sent even when the server clock is ahead', async ({ page, request }) => {
  await page.addInitScript(() => {
    const now = Date.now;
    Date.now = () => now() - 60_000;
  });
  await synced(page, 'skew', 'Air the duvet');
  await page.keyboard.press('Enter');
  await sync(page, '1 sent, 0 pulled, 0 removed');
});

// OML0086.
test('an appended thought keeps its task', async ({ page, request }) => {
  await newFile(page, 'camping');
  await addThought(page, 'Air the tent');
  await synced(page, 'packing', 'Pack the lantern');
  const [before] = await tasksNamed(request, 'Pack the lantern');
  await later(page);
  await command(page, 'append camping');
  await expect(thoughts(page)).toHaveText(['Air the tent', 'Pack the lantern']);
  await command(page, 'jmap');
  await expect(page.getByText(/^Synced:/)).toBeVisible();
  expect((await tasksNamed(request, 'Pack the lantern')).map((task) => task.id)).toEqual([before.id]);
});

test('a refiled thought keeps its task, which moves to the other list', async ({ page, request }) => {
  await newFile(page, 'shed');
  await addThought(page, 'Hang the rake');
  await synced(page, 'porch', 'Sweep the porch');
  const [before] = await tasksNamed(request, 'Sweep the porch');
  await later(page);
  await command(page, 'refile shed');
  await expect.poll(async () => (await filesWith(page, 'Sweep the porch')).join()).toBe('shed.org');
  await page.getByRole('button', { name: 'shed', exact: true }).click();
  await expect(thoughts(page)).toHaveText(['Hang the rake', 'Sweep the porch']);
  await sync(page, '1 sent, 0 pulled, 0 removed');
  const after = await tasksNamed(request, 'Sweep the porch');
  expect(after.map((task) => task.id)).toEqual([before.id]);
  expect(after[0].taskListIds).not.toEqual(before.taskListIds);
});

test('more tasks than one request holds all travel', async ({ page, request }) => {
  await newFile(page, 'many');
  const titles = ['One', 'Two', 'Three', 'Four', 'Five'];
  for (const title of titles) {
    await addThought(page, title);
    await page.keyboard.press('Enter');
  }
  await sync(page, '5 sent, 0 pulled, 0 removed');
  await sync(page, '0 sent, 0 pulled, 0 removed');
  for (const title of titles) expect(await tasksNamed(request, title)).toHaveLength(1);
});

test('a server of another account removes no thought', async ({ page }) => {
  await synced(page, 'moving', 'Keep me');
  const text = (await saved(page)).replace(/#\+JMAP_ACCOUNT: \S+/, '#+JMAP_ACCOUNT: elsewhere');
  await page.locator('input[accept=".org"]').setInputFiles({ name: 'moving.org', mimeType: 'text/plain', buffer: Buffer.from(text) });
  await expect(page.getByText(/Opened 1 item/)).toBeVisible();
  await command(page, 'jmap');
  await expect(page.getByText(/^Synced:.* 0 removed/)).toBeVisible();
  await expect(thoughts(page)).toHaveText(['Keep me']);
});

for (const [password, said] of [
  ['only-for-tests-ü', 'Synced: 1 sent'],
  ['wrong', 'JMAP: the server did not accept the mail address and password'],
]) {
  test(`signing in: ${said}`, async ({ page }) => {
    test.skip(real, 'made-up sign-in of the stub');
    await page.addInitScript((secret) => {
      localStorage.setItem('mentalLog.jmap', 'http://127.0.0.1:8051');
      localStorage.setItem('mentalLog.jmapUser', 'tester@example.test');
      localStorage.setItem('mentalLog.jmapPassword', secret);
    }, password);
    await newFile(page, 'signed');
    await addThought(page, 'Quiet secret');
    await page.keyboard.press('Enter');
    await command(page, 'jmap');
    await expect(page.getByText(said)).toBeVisible();
    await expect(thoughts(page)).toHaveText(['Quiet secret']);
    expect(await saved(page)).not.toContain(password);
  });
}

test('the task server is set up on its own screen', async ({ page }) => {
  test.skip(real, 'made-up sign-in of the stub');
  await newFile(page, 'screen');
  await addThought(page, 'Ring the dentist');
  await page.keyboard.press('Enter');
  await page.getByRole('button', { name: 'Task server' }).click();
  await page.getByLabel('Address', { exact: true }).fill('http://127.0.0.1:8051/');
  await page.getByLabel('Mail address').fill('tester@example.test');
  const password = page.getByLabel('App password');
  // Typed like a person, so that no key is also a key of the page.
  await password.pressSequentially('wrong x');
  await password.press('Enter');
  await expect(page.getByText('Not this time')).toBeVisible();
  await password.fill('only-for-tests-ü');
  await page.getByRole('button', { name: 'Save and sync' }).click();
  await expect(page.getByRole('heading', { name: 'Connected' })).toBeVisible();
  await expect(password).toHaveValue('');
  await expect(password).toHaveAttribute('placeholder', 'Kept. Type to change it');

  // Another address does not get the password.
  await page.getByLabel('Address', { exact: true }).fill(server);
  await page.getByRole('button', { name: 'Save and sync' }).click();
  await expect(page.getByRole('heading', { name: 'Connected' })).toBeVisible();
  expect(await page.evaluate(() => localStorage.getItem('mentalLog.jmapPassword'))).toBeNull();

  await page.getByRole('button', { name: 'Forget on this device' }).click();
  await expect(page.getByLabel('Mail address')).toHaveValue('');
  await page.getByRole('button', { name: 'Back to Files' }).click();
  await expect(thoughts(page)).toHaveText(['Ring the dentist']);
});

test('a day is the task’s due, both ways', async ({ page, request }) => {
  await synced(page, 'days', 'Post the letter');
  await command(page, 'due 2030-03-14');
  await sync(page, '1 sent, 0 pulled, 0 removed');
  let task = await taskNamed(request, 'Post the letter');
  expect(task.due).toBe('2030-03-14T00:00:00');

  // Moved on the server, with a time the app does not show but keeps.
  await later(page);
  await call(request, 'Task/set', { update: { [task.id]: { due: '2030-03-20T17:00:00' } } });
  await sync(page, '0 sent, 1 pulled, 0 removed');
  await expect(page.getByText('by 20 March 2030')).toBeVisible();

  await later(page);
  await command(page, 'due 2030-03-21');
  await sync(page, '1 sent, 0 pulled, 0 removed');
  task = await taskNamed(request, 'Post the letter');
  expect(task.due).toBe('2030-03-21T17:00:00');

  await later(page);
  await command(page, 'due none');
  await sync(page, '1 sent, 0 pulled, 0 removed');
  task = await taskNamed(request, 'Post the letter');
  expect(task.due ?? null).toBeNull();
  await sync(page, '0 sent, 0 pulled, 0 removed');
});
