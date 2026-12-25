// The org-roam folder (OML0059). A day is saved as daily/YYYY-MM-DD.org and a
// named file under its own name. Elm writes the text; this file reads and writes
// the folder. A file this app did not write is held back and never written over.
// One that changed since it did is read back in (OML0061), with a copy kept
// beside it as .org.bak; if the two do not match it is held back too.

const DATED = /^(\d{4}-\d\d-\d\d) thoughts(?: (\d+))?\.org$/;

function database() {
  return new Promise((resolve, reject) => {
    const open = indexedDB.open("mentalLog-folder", 1);
    open.onupgradeneeded = () => open.result.createObjectStore("kv");
    open.onsuccess = () => resolve(open.result);
    open.onerror = () => reject(open.error);
  });
}

async function kv(mode, run) {
  const db = await database();
  return new Promise((resolve, reject) => {
    const transaction = db.transaction("kv", mode);
    const request = run(transaction.objectStore("kv"));
    transaction.oncomplete = () => resolve(request.result);
    transaction.onerror = () => reject(transaction.error);
  });
}

const get = (key) => kv("readonly", (store) => store.get(key));
const put = (key, value) => kv("readwrite", (store) => store.put(value, key));
const remove = (key) => kv("readwrite", (store) => store.delete(key));
const forgetWritten = () => kv("readwrite", (store) => store.delete(IDBKeyRange.bound("written:", "written:\uffff")));

async function locate(root, path, create) {
  const parts = path.split("/");
  const name = parts.pop();
  let directory = root;
  for (const part of parts) directory = await directory.getDirectoryHandle(part, { create });
  return directory.getFileHandle(name, { create });
}

async function read(root, path) {
  try {
    const handle = await locate(root, path, false);
    return await (await handle.getFile()).text();
  } catch (error) {
    if (error.name === "NotFoundError") return "";
    throw error;
  }
}

async function write(root, path, text) {
  const writable = await (await locate(root, path, true)).createWritable();
  await writable.write(text);
  await writable.close();
}

export function startFolder({ app, listFiles, loadItems }) {
  const supported = typeof window.showDirectoryPicker === "function";
  const waiting = new Map();
  let nextKey = 0;
  let held = [];
  // A folder that was chosen and is being looked through, before it is connected.
  let pending;
  let message = "";
  let later = false;
  let queue = Promise.resolve();
  let timer;

  // What the last round brought in from Emacs, and the latest such news, which
  // stays on the screen until there is newer news.
  let cameIn = 0;
  let cameFrom = [];
  let news = "";

  const answered = (reply, value) => {
    waiting.get(reply.key)?.(value);
    waiting.delete(reply.key);
  };
  app.ports.composed.subscribe((reply) => answered(reply, reply.text));
  app.ports.incomingDone.subscribe((reply) => answered(reply, reply));

  async function readIn(root, target, base, existing) {
    // A thought that moved to another file in the folder is not a removed one.
    const others = [];
    for (const { path, file } of await notesIn(root, "", [])) {
      if (path !== target.path) others.push(await file.text());
    }
    const files = [];
    for (const file of target.files) files.push(await loadItems(file));
    // The app's other files that the folder reads, so a moved thought is followed.
    const homes = [];
    for (const other of await targets()) {
      const record = await get(`written:${other.path}`);
      if (!record) continue;
      for (const file of other.files) {
        const elsewhere = other.path !== target.path && (!record.addOnly || record.own?.includes(file));
        if (elsewhere) homes.push(await loadItems(file));
      }
    }
    return new Promise((resolve) => {
      const key = ++nextKey;
      waiting.set(key, resolve);
      app.ports.incomingWanted.send({ key, date: target.date, base, existing, others, files, homes });
    });
  }

  const compose = (request) =>
    new Promise((resolve) => {
      const key = ++nextKey;
      waiting.set(key, resolve);
      app.ports.composeWanted.send({ key, ...request });
    });

  // What goes in the folder: one entry for each day, and one for each named file.
  async function targets() {
    const days = new Map();
    const named = [];
    for (const file of await listFiles()) {
      const dated = DATED.exec(file);
      if (dated) {
        const [, date, number = "1"] = dated;
        if (!days.has(date)) days.set(date, []);
        days.get(date).push({ file, number: Number(number) });
      } else if (!/[/\\]/.test(file) && !file.startsWith(".")) {
        named.push({ path: file, date: "", files: [file] });
      }
    }
    const daily = [...days].map(([date, pages]) => ({
      path: `daily/${date}.org`,
      date,
      files: pages.sort((a, b) => a.number - b.number).map((page) => page.file),
    }));
    return [...daily, ...named];
  }

  async function textFor(target, existing, addOnly) {
    const pages = [];
    for (const file of target.files) {
      const { preamble, items } = await loadItems(file);
      pages.push({ name: file, preamble, items });
    }
    return compose({ date: target.date, existing, addOnly, pages });
  }

  // Any .org file may be a note (OML0060); Elm leaves out the days it saved.
  // Notes are read and never written, and only sent again when one changed.
  let notesSeen = "";

  async function notesIn(directory, prefix, found) {
    for await (const [name, handle] of directory.entries()) {
      if (name.startsWith(".")) continue;
      if (handle.kind === "directory") await notesIn(handle, `${prefix}${name}/`, found);
      else if (name.endsWith(".org")) {
        found.push({ path: prefix + name, file: await handle.getFile() });
      }
    }
    return found;
  }

  async function readNotes() {
    const root = await connection();
    // Until the browser allows the folder again, keep what was last read.
    if (root && !(await allowed(root))) return;
    const found = root ? await notesIn(root, "", []) : [];
    const seen = found.map(({ path, file }) => `${path} ${file.lastModified} ${file.size}`).sort().join("\n");
    if (seen === notesSeen) return;
    const notes = [];
    for (const { path, file } of found) notes.push({ path, text: await file.text() });
    app.ports.notesRead.send(notes);
    notesSeen = seen;
  }

  const connection = async () => ((await get("connected")) ? await get("handle") : undefined);
  const allowed = async (handle) =>
    !handle.queryPermission || (await handle.queryPermission({ mode: "readwrite" })) === "granted";

  async function report() {
    const handle = await connection();
    app.ports.folderState.send({
      supported,
      name: handle?.name ?? "",
      paused: !!handle && !(await allowed(handle)),
      held: handle ? held : [],
      message: handle ? [message, news].filter(Boolean).join(" ") : message,
      ...(pending ? { name: pending.handle.name, preview: pending.files } : {}),
    });
  }

  // The pages a day file holds, by the names in their `:ML_PAGE:` lines.
  const pagesIn = (text) => [...text.matchAll(/^[ \t]*:ML_PAGE:[ \t]*(.*?)[ \t]*$/gm)].map((found) => found[1]);

  // In a day that was already there ("add my new pages"), the app looks after the
  // pages it put there: those it remembers, any the file does not have yet, and any
  // that read exactly as they do here. Other pages are never written or read.
  async function ownPages(target, existing, record) {
    const there = pagesIn(existing);
    const own = [];
    for (const file of target.files) {
      const mine =
        record.own?.includes(file) ||
        !there.includes(file) ||
        (await textFor({ ...target, files: [file] }, existing, false)) === existing;
      if (mine) own.push(file);
    }
    return own;
  }

  async function saveOne(root, target) {
    const existing = await read(root, target.path);
    const record = await get(`written:${target.path}`);
    const addOnly = !!record?.addOnly;
    if (record && existing === "") {
      held.push({ path: target.path, why: "removed", canAdd: true });
      return;
    }
    const mine = addOnly ? { ...target, files: await ownPages(target, existing, record) } : target;
    const foreign = existing !== "" && existing !== record?.text;
    let text = await textFor(mine, existing, false);
    if (text === "") return false;
    const remember = (written) =>
      put(`written:${target.path}`, {
        text: written,
        addOnly,
        ...(addOnly ? { own: mine.files.filter((file) => pagesIn(written).includes(file)) } : {}),
      });
    if (foreign && record && text !== existing) {
      const reply = await readIn(root, mine, record.text, existing);
      cameIn += reply.count;
      if (reply.count > 0) cameFrom.push(target.path);
      if (reply.outcome === "later") {
        later = true;
        return false;
      }
      if (reply.outcome === "read") {
        await write(root, `${target.path}.bak`, existing);
        if (reply.text !== existing) await write(root, target.path, reply.text);
        await remember(reply.text);
        return true;
      }
    }
    if (text !== existing) {
      if (foreign) {
        held.push({ path: target.path, why: record ? "changed" : "there", canAdd: target.date !== "" });
        return;
      }
      await write(root, target.path, text);
    }
    await remember(text);
    // Say so when pages the app did not add differ from the ones kept here.
    if (addOnly && (await textFor(target, text, false)) !== text) {
      held.push({ path: target.path, why: "apart", canAdd: false });
    }
    return true;
  }

  async function saveAll() {
    const root = await connection();
    held = [];
    message = "";
    later = false;
    cameIn = 0;
    cameFrom = [];
    if (root && (await allowed(root))) {
      try {
        let saved = 0;
        const all = await targets();
        for (const target of all) if (await saveOne(root, target)) saved++;
        // A thought moved to a file read after its old one is settled on a second look.
        const stuck = new Set(held.filter((entry) => entry.why === "changed").map((entry) => entry.path));
        if (stuck.size > 0 && cameIn > 0) {
          held = held.filter((entry) => !stuck.has(entry.path));
          for (const target of all) if (stuck.has(target.path) && (await saveOne(root, target))) saved++;
        }
        if (saved > 0) message = "Saved to the folder.";
        else if (held.length === 0) message = "Nothing to save yet. Your next thought goes here.";
        if (cameIn > 0) {
          const at = new Date().toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" });
          news = `Read ${cameIn} change${cameIn === 1 ? "" : "s"} from Emacs in ${cameFrom.join(", ")} at ${at}.`;
        }
        if (later) message += " Edits from Emacs are waiting until you finish writing.";
      } catch (error) {
        console.error("could not save to the folder", error);
        message = "Could not write to the folder. Your pages are still safe here.";
      }
    }
    await readNotes().catch((error) => console.error("could not read the notes", error));
    await report();
  }

  // One thing at a time, so two saves never write the same file together.
  const enqueue = (run) => {
    queue = queue.then(run).catch((error) => console.error("folder", error));
    return queue;
  };

  async function choose() {
    let handle;
    try {
      handle = await window.showDirectoryPicker({ mode: "readwrite" });
    } catch (error) {
      if (error.name === "AbortError") return;
      throw error;
    }
    const before = await get("handle");
    if (before && (await before.isSameEntry(handle))) return connect(handle);
    // Show what is there first. Nothing is written until it is connected.
    const files = [];
    for (const { path, file } of await notesIn(handle, "", [])) files.push({ path, text: await file.text() });
    if (files.length === 0) return connect(handle);
    pending = { handle, files };
    message = "";
    await report();
  }

  async function connect(handle) {
    pending = undefined;
    const before = await get("handle");
    if (!before || !(await before.isSameEntry(handle))) {
      await forgetWritten();
      news = "";
    }
    await put("handle", handle);
    await put("connected", true);
    await enqueue(saveAll);
  }

  async function download() {
    const files = [];
    for (const target of await targets()) {
      const text = await textFor(target, "", false);
      if (text !== "") files.push({ name: `roam/${target.path}`, text });
    }
    const link = document.createElement("a");
    link.href = URL.createObjectURL(zip(files));
    link.download = "mental-log-roam.zip";
    link.click();
    URL.revokeObjectURL(link.href);
  }

  app.ports.folderDo.subscribe(async ({ action, path }) => {
    try {
      if (action === "choose") await choose();
      else if (action === "connect") {
        if (pending) await connect(pending.handle);
      } else if (action === "notnow") {
        pending = undefined;
        await report();
      } else if (action === "zip") await enqueue(download);
      else if (action === "allow") {
        await (await connection()).requestPermission({ mode: "readwrite" });
        await enqueue(saveAll);
      } else if (action === "disconnect") {
        await enqueue(async () => {
          await put("connected", false);
          await readNotes();
          message = "Disconnected. The files are still in your folder.";
          await report();
        });
      } else if (action === "add") {
        await enqueue(async () => {
          const root = await connection();
          const existing = await read(root, path);
          if (existing === "") await remove(`written:${path}`);
          else await put(`written:${path}`, { text: existing, addOnly: true });
          await saveAll();
        });
      } else await enqueue(saveAll);
    } catch (error) {
      console.error("folder", error);
      message = "That did not work. Nothing was changed.";
      await report();
    }
  });

  enqueue(saveAll);

  // Coming back from Emacs reads the folder, though nothing changed here. Both
  // events can arrive together, so wait a moment and look once.
  let returning;
  const cameBack = () => {
    if (document.visibilityState !== "visible") return;
    clearTimeout(returning);
    returning = setTimeout(() => enqueue(async () => (await connection()) && saveAll()), 300);
  };
  window.addEventListener("focus", cameBack);
  document.addEventListener("visibilitychange", cameBack);

  return {
    // Called after each change to the saved pages; waits for a pause in typing.
    changed() {
      clearTimeout(timer);
      timer = setTimeout(() => enqueue(saveAll), 1500);
    },
  };
}

// A .zip without compression, for browsers that cannot open a folder.
function zip(files) {
  const table = Array.from({ length: 256 }, (_, n) => {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    return c >>> 0;
  });
  const crc = (bytes) => (bytes.reduce((c, b) => table[(c ^ b) & 255] ^ (c >>> 8), 0xffffffff) ^ 0xffffffff) >>> 0;
  const record = (size, fields) => {
    const view = new DataView(new ArrayBuffer(size));
    for (const [offset, value, width] of fields) view[width === 2 ? "setUint16" : "setUint32"](offset, value, true);
    return new Uint8Array(view.buffer);
  };
  const encoder = new TextEncoder();
  const parts = [];
  const central = [];
  let offset = 0;
  for (const file of files) {
    const name = encoder.encode(file.name);
    const data = encoder.encode(file.text);
    const sum = crc(data);
    // Bit 11 says the names are UTF-8.
    const local = record(30, [[0, 0x04034b50, 4], [4, 20, 2], [6, 0x800, 2], [14, sum, 4], [18, data.length, 4], [22, data.length, 4], [26, name.length, 2]]);
    central.push(record(46, [[0, 0x02014b50, 4], [4, 20, 2], [6, 20, 2], [8, 0x800, 2], [16, sum, 4], [20, data.length, 4], [24, data.length, 4], [28, name.length, 2], [42, offset, 4]]), name);
    parts.push(local, name, data);
    offset += local.length + name.length + data.length;
  }
  const size = central.reduce((total, part) => total + part.length, 0);
  const end = record(22, [[0, 0x06054b50, 4], [8, files.length, 2], [10, files.length, 2], [12, size, 4], [16, offset, 4]]);
  return new Blob([...parts, ...central, end], { type: "application/zip" });
}
