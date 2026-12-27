// The outline's persistent store: DuckDB-WASM, kept in the browser's OPFS.
//
// Two tables, both keyed by file name:
//   outlines: the tasks of each file, in list order (`pos`).
//   drafts:   the thought being typed on each page (file name, or "" for the
//             capture page), so a reload does not lose it. Empty text removes the row.
//   files:    one row per file name, with the time it was last saved, in
//             milliseconds since the epoch, and the file's text before its first
//             headline (`preamble`). It is kept even when the outline is empty,
//             so the time is never lost.
//
// Saving a file replaces its rows in one transaction. Saves run one after
// another, so they never interleave. Earlier versions kept one outline in an
// `items` table; it is no longer read or written, and is left as it was.

import * as duckdb from "@duckdb/duckdb-wasm";

/** One task, as the app stores it. */
export interface StoredItem {
  readonly id: number;
  readonly title: string;
  readonly description: string;
  readonly keyword: string;
  readonly level: number;
  /** Tags of the headline, without the colons (`work:home`), or "". */
  readonly tags: string;
  /** Raw lines under the headline that are not description (planning, drawers), each ending in a newline. */
  readonly keep: string;
  /** The keyword as written when it is not TODO, DOING or DONE, or "". */
  readonly word: string;
  /** The thought's lasting org id (`:ID:`), unique across files, or "" until one is given. */
  readonly orgId: string;
}

/** One row of the `outlines` table, as stored, with its position and file. */
export interface TableRow extends StoredItem {
  readonly file: string;
  readonly pos: number;
}

/** How one item is linked to a server task. `remoteId` is null until it is created there. */
export interface StoredLink {
  readonly id: number;
  readonly modified: string;
  readonly remoteId: string | null;
  readonly remoteUpdated: string;
}

/** A file's saved outline. `savedAt` is null when the file has never been saved. */
export interface StoredOutline {
  readonly file: string;
  readonly savedAt: number | null;
  readonly items: StoredItem[];
  readonly links: StoredLink[];
  readonly preamble: string;
  /** Ids of the items whose branches are folded (closed). */
  readonly folded: number[];
  /** The thoughts dried in this file, each batch a branch in order. */
  readonly dried: StoredDried[];
}

/** A branch dried out of the file, kept with its drying time (`batch`, in milliseconds). */
export interface StoredDried {
  readonly batch: number;
  readonly folded: boolean;
  readonly items: StoredItem[];
}

/** The store's state, for the debug panel. `debugInfo` never throws. */
export interface DebugInfo {
  readonly opened: boolean;
  readonly path: string;
  readonly duckdbVersion: string | null;
  readonly bundle: string | null;
  readonly rows: number | null;
  readonly columns: readonly string[];
  readonly table: readonly TableRow[];
  readonly saves: number;
  readonly lastSaveAt: string | null;
  readonly lastError: string | null;
  readonly files: readonly { readonly name: string; readonly size: number }[];
}

const DATABASE_PATH = "opfs://mental-log.duckdb";

let connection: duckdb.AsyncDuckDBConnection | undefined;
let writes: Promise<void> = Promise.resolve();

/** Facts the debug panel shows, counted from this page load. */
const stats: {
  bundle: string | null;
  duckdbVersion: string | null;
  saves: number;
  lastSaveAt: string | null;
  lastError: string | null;
} = { bundle: null, duckdbVersion: null, saves: 0, lastSaveAt: null, lastError: null };

/** Fetch a wasm module, telling how far along it is, and give it a local address. */
async function fetchCounted(url: string, onProgress?: (received: number, total: number) => void): Promise<string> {
  const answer = await fetch(url);
  if (!answer.ok || answer.body === null) {
    throw new Error(`could not fetch ${url}: ${answer.status}`);
  }
  // A packed answer gives the unpacked length in its own header.
  const total = Number(answer.headers.get("x-full-length") ?? answer.headers.get("content-length") ?? 0);
  const reader = answer.body.getReader();
  const parts: BlobPart[] = [];
  let received = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    parts.push(value);
    received += value.length;
    onProgress?.(received, total);
  }
  return URL.createObjectURL(new Blob(parts, { type: "application/wasm" }));
}

/** How long to wait before saying that another tab has the store: a page that is just closing lets go sooner. */
const PATIENCE_MS = 1000;

/**
 * Wait until no other tab has the store, and keep it for this page. The browser gives
 * it back when the page closes, and the next tab in line goes on.
 */
function takeTurn(): Promise<void> {
  if (navigator.locks === undefined) {
    return Promise.resolve();
  }
  return new Promise((ready, failed) => {
    navigator.locks
      .request("mentalLog.store", () => {
        ready();
        return new Promise<void>(() => undefined);
      })
      .catch(failed);
  });
}

/** Whether opening failed only because something else has one of the store's files open. */
function isHeldElsewhere(error: unknown): boolean {
  return /access handle/i.test(messageOf(error));
}

/**
 * Start the engine and open the database. A page that is closing, or an older version
 * of the app that takes no turns, may still hold its files: then try again until they
 * are free. Each try has a new worker, since a failed one can keep one of the files.
 */
async function openDatabase(
  workerUrl: string,
  engine: string,
  pthreadWorker: string | null,
  onHeld: () => void,
): Promise<duckdb.AsyncDuckDB> {
  let heldSince: number | undefined;
  for (let pause = 250; ; pause = Math.min(pause * 2, 2000)) {
    const db = new duckdb.AsyncDuckDB(new duckdb.ConsoleLogger(), new Worker(workerUrl));
    try {
      await db.instantiate(engine, pthreadWorker);
      await db.open({ path: DATABASE_PATH, accessMode: duckdb.DuckDBAccessMode.READ_WRITE });
      return db;
    } catch (error) {
      await db.terminate();
      if (!isHeldElsewhere(error)) {
        throw error;
      }
      heldSince ??= Date.now();
      if (Date.now() - heldSince >= PATIENCE_MS) {
        onHeld();
      }
      await new Promise((resume) => setTimeout(resume, pause));
    }
  }
}

/**
 * Open the database, create its tables if needed, and keep it open.
 *
 * `bundleDir` is the URL of the folder holding duckdb-mvp.wasm, duckdb-eh.wasm
 * and the two worker scripts. Calling it again does nothing. Only one tab can have the
 * store open: `onWaiting` is told when this one has to wait for another, and when it no
 * longer does.
 */
export async function openStore(
  bundleDir: string,
  onProgress?: (received: number, total: number) => void,
  onWaiting?: (waiting: boolean) => void,
): Promise<void> {
  if (connection !== undefined) {
    return;
  }

  const base = new URL(bundleDir, location.href).href;
  const bundles: duckdb.DuckDBBundles = {
    mvp: {
      mainModule: base + "duckdb-mvp.wasm",
      mainWorker: base + "duckdb-browser-mvp.worker.js",
    },
    eh: {
      mainModule: base + "duckdb-eh.wasm",
      mainWorker: base + "duckdb-browser-eh.worker.js",
    },
  };

  const bundle = await duckdb.selectBundle(bundles);
  if (bundle.mainWorker === null) {
    throw new Error("DuckDB bundle has no worker script");
  }
  stats.bundle = bundle.mainModule.includes("-eh") ? "eh" : "mvp";

  // The worker's script is fetched here, so it can come from the copy kept on the
  // device: a worker started from a blob may not be served from it.
  const script = await fetch(bundle.mainWorker);
  if (!script.ok) {
    throw new Error(`could not fetch ${bundle.mainWorker}: ${script.status}`);
  }
  const workerUrl = URL.createObjectURL(new Blob([await script.blob()], { type: "text/javascript" }));
  // The engine is by far the largest file, so it is fetched here, where it can be counted.
  const engine = await fetchCounted(bundle.mainModule, onProgress);
  const patience = setTimeout(() => onWaiting?.(true), PATIENCE_MS);
  await takeTurn().finally(() => clearTimeout(patience));
  const db = await openDatabase(workerUrl, engine, bundle.pthreadWorker, () => onWaiting?.(true));
  URL.revokeObjectURL(engine);
  onWaiting?.(false);
  stats.duckdbVersion = await db.getVersion();

  const conn = await db.connect();
  await conn.query(
    `CREATE TABLE IF NOT EXISTS outlines (
       file VARCHAR NOT NULL,
       pos INTEGER NOT NULL,
       id INTEGER NOT NULL,
       title VARCHAR NOT NULL,
       description VARCHAR,
       keyword VARCHAR NOT NULL,
       level INTEGER NOT NULL
     )`,
  );
  await conn.query("ALTER TABLE outlines ADD COLUMN IF NOT EXISTS tags VARCHAR DEFAULT ''");
  await conn.query("ALTER TABLE outlines ADD COLUMN IF NOT EXISTS keep VARCHAR DEFAULT ''");
  await conn.query("ALTER TABLE outlines ADD COLUMN IF NOT EXISTS word VARCHAR DEFAULT ''");
  await conn.query("ALTER TABLE outlines ADD COLUMN IF NOT EXISTS org_id VARCHAR DEFAULT ''");
  await conn.query(
    `CREATE TABLE IF NOT EXISTS dried (
       file VARCHAR NOT NULL,
       batch DOUBLE NOT NULL,
       folded BOOLEAN NOT NULL,
       pos INTEGER NOT NULL,
       id INTEGER NOT NULL,
       title VARCHAR NOT NULL,
       description VARCHAR,
       keyword VARCHAR NOT NULL,
       level INTEGER NOT NULL,
       tags VARCHAR DEFAULT '',
       keep VARCHAR DEFAULT '',
       word VARCHAR DEFAULT '',
       org_id VARCHAR DEFAULT ''
     )`,
  );
  await conn.query(
    `CREATE TABLE IF NOT EXISTS links (
       file VARCHAR NOT NULL,
       local_id INTEGER NOT NULL,
       modified VARCHAR NOT NULL,
       remote_id VARCHAR,
       remote_updated VARCHAR NOT NULL
     )`,
  );
  await conn.query(
    `CREATE TABLE IF NOT EXISTS files (
       name VARCHAR PRIMARY KEY,
       saved_at DOUBLE NOT NULL
     )`,
  );
  await conn.query("ALTER TABLE files ADD COLUMN IF NOT EXISTS preamble VARCHAR DEFAULT ''");
  await conn.query("ALTER TABLE files ADD COLUMN IF NOT EXISTS folded VARCHAR DEFAULT ''");
  await conn.query(
    `CREATE TABLE IF NOT EXISTS drafts (
       file VARCHAR PRIMARY KEY,
       text VARCHAR NOT NULL
     )`,
  );
  await rescueDried(conn);
  connection = conn;
}

/**
 * Dried thoughts whose file is gone, as older versions left them behind. A copy
 * that another file also has (from a rename) is removed; the rest move to
 * `name (deleted).org`, so that a new file with the old name cannot write over them.
 */
async function rescueDried(conn: duckdb.AsyncDuckDBConnection): Promise<void> {
  await conn.query(
    `DELETE FROM dried WHERE file NOT IN (SELECT name FROM files) AND EXISTS (
       SELECT 1 FROM dried AS kept
       WHERE kept.file IN (SELECT name FROM files)
         AND kept.batch = dried.batch AND kept.pos = dried.pos AND kept.org_id = dried.org_id AND kept.title = dried.title)`,
  );
  const orphans = (await conn.query("SELECT DISTINCT file FROM dried WHERE file NOT IN (SELECT name FROM files)")).toArray();
  for (const row of orphans) {
    const file = String(row.file);
    const stem = file.replace(/\.org$/, "");
    const taken = new Set(
      (await conn.query("SELECT name FROM files UNION SELECT file FROM dried")).toArray().map((found) => String(found.name)),
    );
    let name = `${stem} (deleted).org`;
    for (let number = 2; taken.has(name); number += 1) {
      name = `${stem} (deleted ${number}).org`;
    }
    const move = await conn.prepare("UPDATE dried SET file = ? WHERE file = ?");
    const add = await conn.prepare("INSERT INTO files (name, saved_at, preamble, folded) VALUES (?, ?, '', '')");
    try {
      await move.query(name, file);
      await add.query(name, Date.now());
    } finally {
      await move.close();
      await add.close();
    }
  }
  if (orphans.length > 0) {
    await conn.query("CHECKPOINT");
  }
}

/** The saved outline of a file, in its saved order. Call after `openStore`. */
export async function loadItems(file: string): Promise<StoredOutline> {
  const conn = requireConnection();

  const saved = await conn.prepare("SELECT saved_at, preamble, folded FROM files WHERE name = ?");
  let savedAt: number | null = null;
  let preamble = "";
  let folded: number[] = [];
  try {
    const rows = (await saved.query(file)).toArray();
    if (rows.length > 0) {
      savedAt = Number(rows[0]?.saved_at);
      preamble = String(rows[0]?.preamble ?? "");
      folded = parseIds(String(rows[0]?.folded ?? ""));
    }
  } finally {
    await saved.close();
  }

  const outline = await conn.prepare(
    "SELECT id, title, description, keyword, level, tags, keep, word, org_id FROM outlines WHERE file = ? ORDER BY pos",
  );
  let items: StoredItem[];
  try {
    items = (await outline.query(file)).toArray().map(toStoredItem);
  } finally {
    await outline.close();
  }

  const linkRows = await conn.prepare(
    "SELECT local_id, modified, remote_id, remote_updated FROM links WHERE file = ?",
  );
  let links: StoredLink[];
  try {
    links = (await linkRows.query(file)).toArray().map(toStoredLink);
  } finally {
    await linkRows.close();
  }

  const driedRows = await conn.prepare(
    "SELECT batch, folded, id, title, description, keyword, level, tags, keep, word, org_id FROM dried WHERE file = ? ORDER BY batch, pos",
  );
  const dried: StoredDried[] = [];
  try {
    for (const row of (await driedRows.query(file)).toArray()) {
      const batch = Number(row.batch);
      let group = dried.find((known) => known.batch === batch);
      if (!group) {
        group = { batch, folded: Boolean(row.folded), items: [] };
        dried.push(group);
      }
      group.items.push(toStoredItem(row));
    }
  } finally {
    await driedRows.close();
  }

  return { file, savedAt, items, links, preamble, folded, dried };
}

/** Ids written as a comma-separated list, as the files table keeps them. */
function parseIds(text: string): number[] {
  return text
    .split(",")
    // Number("") is 0, which is no item's id: an empty list must stay empty.
    .filter((part) => part !== "")
    .map((part) => Number(part))
    .filter((id) => Number.isInteger(id));
}

function toStoredLink(row: Record<string, unknown>): StoredLink {
  return {
    id: Number(row.local_id),
    modified: String(row.modified),
    remoteId: row.remote_id === null || row.remote_id === undefined ? null : String(row.remote_id),
    remoteUpdated: String(row.remote_updated),
  };
}

function toStoredItem(row: Record<string, unknown>): StoredItem {
  return {
    id: Number(row.id),
    title: String(row.title),
    description: row.description === null || row.description === undefined ? "" : String(row.description),
    keyword: String(row.keyword ?? "TODO"),
    level: Number(row.level),
    tags: row.tags === null || row.tags === undefined ? "" : String(row.tags),
    keep: row.keep === null || row.keep === undefined ? "" : String(row.keep),
    word: row.word === null || row.word === undefined ? "" : String(row.word),
    orgId: row.org_id === null || row.org_id === undefined ? "" : String(row.org_id),
  };
}

// Drafts are kept back until typing pauses, so typing is never held up by a write.
// The latest text per page waits here; flushDrafts writes it out.
const DRAFT_PAUSE_MS = 400;
const pendingDrafts = new Map<string, string>();
let draftTimer: ReturnType<typeof setTimeout> | undefined;

/** Keep the thought being typed on `file`, once typing pauses. Empty text removes it. */
export function saveDraft(file: string, text: string): void {
  pendingDrafts.set(file, text);
  clearTimeout(draftTimer);
  draftTimer = setTimeout(() => void flushDrafts(), DRAFT_PAUSE_MS);
}

/**
 * Forget a file: its outline, links, saved row and any draft. Queued after pending writes,
 * so a save of the same file that is still waiting cannot bring it back.
 */
export function deleteFile(file: string): Promise<void> {
  pendingDrafts.delete(file);
  writes = writes.catch(() => undefined).then(() => removeFile(file));
  return writes;
}

async function removeFile(file: string): Promise<void> {
  const conn = requireConnection();
  for (const sql of [
    "DELETE FROM outlines WHERE file = ?",
    "DELETE FROM links WHERE file = ?",
    "DELETE FROM files WHERE name = ?",
    "DELETE FROM drafts WHERE file = ?",
    "DELETE FROM dried WHERE file = ?",
  ]) {
    const statement = await conn.prepare(sql);
    try {
      await statement.query(file);
    } finally {
      await statement.close();
    }
  }
  await conn.query("CHECKPOINT");
}

/** Write every waiting draft now. Call when the page is hidden or closing, so nothing typed is lost. */
export function flushDrafts(): Promise<void> {
  clearTimeout(draftTimer);
  draftTimer = undefined;
  const waiting = [...pendingDrafts];
  pendingDrafts.clear();
  for (const [file, text] of waiting) {
    writes = writes.catch(() => undefined).then(() => writeDraft(file, text));
  }
  return writes;
}

async function writeDraft(file: string, text: string): Promise<void> {
  const conn = requireConnection();
  const remove = await conn.prepare("DELETE FROM drafts WHERE file = ?");
  try {
    await remove.query(file);
  } finally {
    await remove.close();
  }
  if (text !== "") {
    const insert = await conn.prepare("INSERT INTO drafts (file, text) VALUES (?, ?)");
    try {
      await insert.query(file, text);
    } finally {
      await insert.close();
    }
  }
  // Flush the write-ahead log, as outlines do, so a reload right after keeps the change.
  await conn.query("CHECKPOINT");
}

/** The thought saved on `file`, or "" when there is none. Call after `openStore`. */
export async function loadDraft(file: string): Promise<string> {
  const conn = requireConnection();
  const rows = await conn.prepare("SELECT text FROM drafts WHERE file = ?");
  try {
    const found = (await rows.query(file)).toArray();
    return found.length > 0 ? String(found[0]?.text ?? "") : "";
  } finally {
    await rows.close();
  }
}

/**
 * Replace the saved outline of `file` with `items`, and stamp it with the
 * current time. Resolves once it is written. A failed save does not block later saves.
 */
export function saveItems(
  file: string,
  preamble: string,
  folded: readonly number[],
  dried: readonly StoredDried[],
  items: readonly StoredItem[],
  links: readonly StoredLink[],
): Promise<void> {
  writes = writes.catch(() => undefined).then(() => write(file, preamble, folded, dried, items, links));
  return writes;
}

async function write(
  file: string,
  preamble: string,
  folded: readonly number[],
  dried: readonly StoredDried[],
  items: readonly StoredItem[],
  links: readonly StoredLink[],
): Promise<void> {
  const conn = requireConnection();
  await conn.query("BEGIN TRANSACTION");
  try {
    const removeRows = await conn.prepare("DELETE FROM outlines WHERE file = ?");
    try {
      await removeRows.query(file);
    } finally {
      await removeRows.close();
    }

    if (items.length > 0) {
      const insert = await conn.prepare(
        "INSERT INTO outlines (file, pos, id, title, description, keyword, level, tags, keep, word, org_id) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
      );
      try {
        for (const [pos, item] of items.entries()) {
          await insert.query(
            file,
            pos,
            item.id,
            item.title,
            item.description,
            item.keyword,
            item.level,
            item.tags,
            item.keep,
            item.word,
            item.orgId,
          );
        }
      } finally {
        await insert.close();
      }
    }

    const removeDried = await conn.prepare("DELETE FROM dried WHERE file = ?");
    try {
      await removeDried.query(file);
    } finally {
      await removeDried.close();
    }
    for (const batch of dried) {
      const insertDried = await conn.prepare(
        "INSERT INTO dried (file, batch, folded, pos, id, title, description, keyword, level, tags, keep, word, org_id) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
      );
      try {
        for (const [pos, item] of batch.items.entries()) {
          await insertDried.query(
            file,
            batch.batch,
            batch.folded,
            pos,
            item.id,
            item.title,
            item.description,
            item.keyword,
            item.level,
            item.tags,
            item.keep,
            item.word,
            item.orgId,
          );
        }
      } finally {
        await insertDried.close();
      }
    }

    const removeLinks = await conn.prepare("DELETE FROM links WHERE file = ?");
    try {
      await removeLinks.query(file);
    } finally {
      await removeLinks.close();
    }
    if (links.length > 0) {
      const insertLink = await conn.prepare(
        "INSERT INTO links (file, local_id, modified, remote_id, remote_updated) VALUES (?, ?, ?, ?, ?)",
      );
      try {
        for (const link of links) {
          await insertLink.query(file, link.id, link.modified, link.remoteId, link.remoteUpdated);
        }
      } finally {
        await insertLink.close();
      }
    }

    const removeTime = await conn.prepare("DELETE FROM files WHERE name = ?");
    try {
      await removeTime.query(file);
    } finally {
      await removeTime.close();
    }
    const addTime = await conn.prepare("INSERT INTO files (name, saved_at, preamble, folded) VALUES (?, ?, ?, ?)");
    try {
      await addTime.query(file, Date.now(), preamble, folded.join(","));
    } finally {
      await addTime.close();
    }

    await conn.query("COMMIT");
    // Flush the write-ahead log into the database file now, so the save survives
    // the page being closed or reloaded right after it.
    await conn.query("CHECKPOINT");
    stats.saves += 1;
    stats.lastSaveAt = new Date().toISOString();
    stats.lastError = null;
  } catch (error) {
    stats.lastError = messageOf(error);
    await conn.query("ROLLBACK");
    throw error;
  }
}

/** What the store holds right now, for the debug panel. Never throws. */
export async function debugInfo(): Promise<DebugInfo> {
  const files = await listOpfsFiles();
  const base = {
    path: DATABASE_PATH,
    duckdbVersion: stats.duckdbVersion,
    bundle: stats.bundle,
    saves: stats.saves,
    lastSaveAt: stats.lastSaveAt,
    lastError: stats.lastError,
    files,
  };
  if (connection === undefined) {
    return { ...base, opened: false, rows: null, columns: [], table: [] };
  }
  try {
    const count = await connection.query("SELECT count(*) AS n FROM outlines");
    const columns = await connection.query(
      "SELECT column_name AS name FROM information_schema.columns WHERE table_name = 'outlines' ORDER BY ordinal_position",
    );
    const table = await connection.query(
      "SELECT file, pos, id, title, description, keyword, level, tags, keep, word, org_id FROM outlines ORDER BY file, pos",
    );
    return {
      ...base,
      opened: true,
      rows: Number(count.toArray()[0]?.n ?? 0),
      columns: columns.toArray().map((row) => String(row.name)),
      table: table
        .toArray()
        .map((row) => ({ ...toStoredItem(row), file: String(row.file), pos: Number(row.pos) })),
    };
  } catch (error) {
    return { ...base, opened: true, rows: null, columns: [], table: [], lastError: messageOf(error) };
  }
}

async function listOpfsFiles(): Promise<{ name: string; size: number }[]> {
  const files: { name: string; size: number }[] = [];
  try {
    const root = await navigator.storage.getDirectory();
    for await (const [name, handle] of root.entries()) {
      if (handle.kind === "file") {
        const file = await handle.getFile();
        files.push({ name, size: file.size });
      }
    }
  } catch {
    // OPFS unavailable: the panel shows no files rather than failing.
  }
  return files;
}

function messageOf(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}

function requireConnection(): duckdb.AsyncDuckDBConnection {
  if (connection === undefined) {
    throw new Error("store is not open: call openStore first");
  }
  return connection;
}

/** A thought found by a search: the file it is in, its id there, and its title. */
export interface SearchHit {
  file: string;
  id: number;
  title: string;
}

/**
 * Thoughts in every saved file whose title or description contains the text, ignoring case.
 * Call after `openStore`.
 */
export async function searchAll(text: string): Promise<SearchHit[]> {
  const conn = requireConnection();
  const pattern = `%${text.toLowerCase().replace(/[\\%_]/g, "\\$&")}%`;
  const statement = await conn.prepare(
    "SELECT file, id, title FROM outlines WHERE lower(title) LIKE ? ESCAPE '\\' OR lower(description) LIKE ? ESCAPE '\\' ORDER BY file, pos LIMIT 200",
  );
  try {
    const rows = (await statement.query(pattern, pattern)).toArray();
    return rows.map((row) => ({ file: String(row.file), id: Number(row.id), title: String(row.title) }));
  } finally {
    await statement.close();
  }
}

/**
 * Thoughts, in every file and in the books, that carry a tag. Call after `openStore`.
 * Tags are kept as `work:home`, so a tag matches as a whole word of that list.
 */
export async function taggedAcross(tag: string): Promise<SearchHit[]> {
  await writes;
  const conn = requireConnection();
  const pattern = `%:${tag.replace(/[\\%_]/g, "\\$&")}:%`;
  const statement = await conn.prepare(
    "SELECT file, id, title FROM outlines WHERE (':' || tags || ':') LIKE ? ESCAPE '\\' ORDER BY file, pos LIMIT 200",
  );
  try {
    const rows = (await statement.query(pattern)).toArray();
    return rows.map((row) => ({ file: String(row.file), id: Number(row.id), title: String(row.title) }));
  } finally {
    await statement.close();
  }
}

/** A thought on a tag's thread. */
export interface ThreadHit {
  file: string;
  id: number;
  title: string;
  keyword: string;
  dried: boolean;
}

/**
 * The thread of a tag: its thoughts in every file, the dried ones too, in the order
 * they are kept. Waits for the saves already queued. Call after `openStore`.
 */
export async function threadOf(tag: string): Promise<ThreadHit[]> {
  await writes;
  const conn = requireConnection();
  const pattern = `%:${tag.replace(/[\\%_]/g, "\\$&")}:%`;
  const statement = await conn.prepare(
    `SELECT file, id, title, keyword, false AS dried, pos FROM outlines
       WHERE (':' || tags || ':') LIKE ? ESCAPE '\\'
     UNION ALL
     SELECT file, id, title, keyword, true AS dried, pos FROM dried
       WHERE (':' || tags || ':') LIKE ? ESCAPE '\\'
     ORDER BY file, pos LIMIT 200`,
  );
  try {
    const rows = (await statement.query(pattern, pattern)).toArray();
    return rows.map((row) => ({
      file: String(row.file),
      id: Number(row.id),
      title: String(row.title),
      keyword: String(row.keyword),
      dried: Boolean(row.dried),
    }));
  } finally {
    await statement.close();
  }
}

/** A thought that may have a day, as `soonThoughts` finds them. */
export interface SoonHit {
  file: string;
  id: number;
  title: string;
  keyword: string;
  keep: string;
}

/**
 * The thoughts of every file that have a planning deadline; the app reads the day.
 * Waits for the saves already queued. Call after `openStore`.
 */
export async function soonThoughts(): Promise<SoonHit[]> {
  await writes;
  const conn = requireConnection();
  const rows = (
    await conn.query(
      "SELECT file, id, title, keyword, keep FROM outlines WHERE contains(keep, 'DEADLINE: <') ORDER BY file, pos",
    )
  ).toArray();
  return rows.map((row) => ({
    file: String(row.file),
    id: Number(row.id),
    title: String(row.title),
    keyword: String(row.keyword),
    keep: String(row.keep),
  }));
}

/** A thought that links to the one with this org id, and whether it is folded shut. */
export interface BacklinkHit {
  file: string;
  id: number;
  title: string;
  folded: boolean;
  dried: boolean;
}

/**
 * Thoughts that link to the thought with this org id, in every file and in the books.
 * Waits for the saves already queued, so a thought just edited is found. Call after `openStore`.
 */
export async function backlinksTo(orgId: string): Promise<BacklinkHit[]> {
  await writes;
  const conn = requireConnection();
  // Org ids are `ml-` and base-36 digits, so the pattern needs no escaping.
  const pattern = `%id:${orgId}]%`;
  const statement = await conn.prepare(
    `SELECT file, id, title, false AS folded, false AS dried FROM outlines
       WHERE title LIKE ? OR description LIKE ?
     UNION ALL
     SELECT file, id, title, folded, true AS dried FROM dried
       WHERE title LIKE ? OR description LIKE ?
     ORDER BY file, title LIMIT 200`,
  );
  try {
    const rows = (await statement.query(pattern, pattern, pattern, pattern)).toArray();
    return rows.map((row) => ({
      file: String(row.file),
      id: Number(row.id),
      title: String(row.title),
      folded: Boolean(row.folded),
      dried: Boolean(row.dried),
    }));
  } finally {
    await statement.close();
  }
}

/** A linked thought: where it is, and whether it is dried or folded shut. */
export type LinkedHit = BacklinkHit;

/**
 * The thoughts with these org ids, in every file and in the books. Call after `openStore`.
 */
export async function linkedTo(orgIds: string[]): Promise<LinkedHit[]> {
  await writes;
  if (orgIds.length === 0) return [];
  const marks = orgIds.map(() => "?").join(", ");
  const statement = await requireConnection().prepare(
    `SELECT file, id, title, false AS folded, false AS dried FROM outlines WHERE org_id IN (${marks})
     UNION ALL
     SELECT file, id, title, folded, true AS dried FROM dried WHERE org_id IN (${marks})
     ORDER BY file, title LIMIT 200`,
  );
  try {
    const rows = (await statement.query(...orgIds, ...orgIds)).toArray();
    return rows.map((row) => ({
      file: String(row.file),
      id: Number(row.id),
      title: String(row.title),
      folded: Boolean(row.folded),
      dried: Boolean(row.dried),
    }));
  } finally {
    await statement.close();
  }
}

/** The names of the files that have a saved outline, in name order. Call after `openStore`. */
type Preview = { id: number; title: string; orgId: string; tags: string; keyword: string };

/** The thoughts of every file, only as much as the quiet rooms draw. */
export async function pagePreviews(): Promise<{ file: string; thoughts: Preview[] }[]> {
  await writes;
  const rows = (await requireConnection().query("SELECT file, id, title, org_id, tags, keyword FROM outlines ORDER BY file, pos")).toArray();
  const pages: { file: string; thoughts: Preview[] }[] = [];
  for (const row of rows) {
    const file = String(row.file);
    let page = pages[pages.length - 1];
    if (page?.file !== file) {
      page = { file, thoughts: [] };
      pages.push(page);
    }
    page.thoughts.push({
      id: Number(row.id),
      title: String(row.title ?? ""),
      orgId: String(row.org_id ?? ""),
      tags: String(row.tags ?? ""),
      keyword: String(row.keyword ?? ""),
    });
  }
  return pages;
}

/** The dried thoughts of every file, for the book. */
export async function driedShelves(): Promise<{ file: string; dried: StoredDried[] }[]> {
  await writes;
  const shelves: { file: string; dried: StoredDried[] }[] = [];
  const rows = (await requireConnection().query("SELECT DISTINCT file FROM dried ORDER BY file")).toArray();
  for (const file of rows.map((row) => String(row.file))) {
    const { dried } = await loadItems(file);
    shelves.push({ file, dried });
  }
  return shelves;
}

export async function listFiles(): Promise<string[]> {
  const rows = (await requireConnection().query("SELECT name FROM files ORDER BY name")).toArray();
  return rows.map((row) => String(row.name));
}
