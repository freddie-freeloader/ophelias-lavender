// `:jmap` against a stub of its own (see playwright.config.js). The test plays the
// other program that changes tasks on the server.
const { test, expect } = require('@playwright/test');
const { command, addThought, filesWith, newFile, thoughts, saved } = require('./helpers');

const server = 'http://127.0.0.1:8048';

// Every test starts with an empty server: the stub keeps its tasks for the whole run.
test.beforeEach(async ({ page, request }) => {
  const { list } = await call(request, 'Task/get', { ids: null });
  await call(request, 'Task/set', { destroy: list.map((task) => task.id) });
  await page.addInitScript((url) => localStorage.setItem('mentalLog.jmap', url), server);
});

async function call(request, method, args) {
  const answer = await request.post(`${server}/jmap`, {
    data: { using: [], methodCalls: [[method, { accountId: 'A13824', ...args }, 'c1']] },
  });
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
  await newFile(page, 'lost');
  await addThought(page, 'Post the parcel');
  await page.keyboard.press('Enter');
  // The server stores the task, and its answer never arrives.
  const lost = async (route) => {
    if (!route.request().postData()?.includes('Task/set')) return route.continue();
    await route.fetch();
    await route.abort();
  };
  await page.route(`${server}/jmap`, lost);
  await command(page, 'jmap');
  await expect(page.getByText('JMAP: no answer from the server')).toBeVisible();
  await page.unroute(`${server}/jmap`, lost);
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
  await other.addInitScript((url) => localStorage.setItem('mentalLog.jmap', url), server);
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
