// The outline's persistent store: DuckDB-WASM, kept in the browser's OPFS.
//
// The whole outline lives in one table, `items`, in list order (`pos`).
// Each save replaces the table in one transaction, which is simple and fine
// for a personal list. Saves run one after another, so they never interleave.

import * as duckdb from "@duckdb/duckdb-wasm";

/** One outline row, as the app stores it. */
export interface StoredItem {
  readonly id: number;
  readonly text: string;
  readonly done: boolean;
  readonly level: number;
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

/** One row of the `items` table, as stored, with its position. */
export interface TableRow {
  readonly pos: number;
  readonly id: number;
  readonly text: string;
  readonly done: boolean;
  readonly level: number;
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

/**
 * Open the database and make sure the table exists.
 *
 * `bundleDir` is the URL of the folder holding duckdb-mvp.wasm, duckdb-eh.wasm
 * and the two worker scripts. Calling it again does nothing.
 */
export async function openStore(bundleDir: string): Promise<void> {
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

  // The worker is started from a blob, which then imports the real script.
  const workerUrl = URL.createObjectURL(
    new Blob([`importScripts("${bundle.mainWorker}");`], { type: "text/javascript" }),
  );
  const db = new duckdb.AsyncDuckDB(new duckdb.ConsoleLogger(), new Worker(workerUrl));
  await db.instantiate(bundle.mainModule, bundle.pthreadWorker);
  await db.open({ path: DATABASE_PATH, accessMode: duckdb.DuckDBAccessMode.READ_WRITE });
  stats.duckdbVersion = await db.getVersion();

  const conn = await db.connect();
  await conn.query(
    `CREATE TABLE IF NOT EXISTS items (
       id INTEGER NOT NULL,
       text VARCHAR NOT NULL,
       done BOOLEAN NOT NULL,
       level INTEGER NOT NULL,
       pos INTEGER NOT NULL
     )`,
  );
  connection = conn;
}

/** Read the outline back, in its saved order. Call after `openStore`. */
export async function loadItems(): Promise<StoredItem[]> {
  const conn = requireConnection();
  const table = await conn.query("SELECT id, text, done, level FROM items ORDER BY pos");
  return table.toArray().map((row) => ({
    id: Number(row.id),
    text: String(row.text),
    done: Boolean(row.done),
    level: Number(row.level),
  }));
}

/**
 * Replace the stored outline with `items`. Resolves once it is written.
 * A failed save does not block later saves.
 */
export function saveItems(items: readonly StoredItem[]): Promise<void> {
  writes = writes.catch(() => undefined).then(() => write(items));
  return writes;
}

async function write(items: readonly StoredItem[]): Promise<void> {
  const conn = requireConnection();
  await conn.query("BEGIN TRANSACTION");
  try {
    await conn.query("DELETE FROM items");
    if (items.length > 0) {
      const insert = await conn.prepare("INSERT INTO items VALUES (?, ?, ?, ?, ?)");
      try {
        for (const [pos, item] of items.entries()) {
          await insert.query(item.id, item.text, item.done, item.level, pos);
        }
      } finally {
        await insert.close();
      }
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
    const count = await connection.query("SELECT count(*) AS n FROM items");
    const columns = await connection.query(
      "SELECT column_name AS name FROM information_schema.columns WHERE table_name = 'items' ORDER BY ordinal_position",
    );
    const table = await connection.query("SELECT pos, id, text, done, level FROM items ORDER BY pos");
    return {
      ...base,
      opened: true,
      rows: Number(count.toArray()[0]?.n ?? 0),
      columns: columns.toArray().map((row) => String(row.name)),
      table: table.toArray().map((row) => ({
        pos: Number(row.pos),
        id: Number(row.id),
        text: String(row.text),
        done: Boolean(row.done),
        level: Number(row.level),
      })),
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
