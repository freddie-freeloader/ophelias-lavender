//! The tasks, kept in a DuckDB file.
//!
//! Three tables: `tasks`, `tasklists`, and `meta` for the state counter. A new file
//! starts with no task and the one list "Tasks", as a new kernoid account does.
//! The state counter goes up on every write. The JMAP state string is `n<counter>`.

use duckdb::{params, Connection, Row};
use std::path::Path;

/// The progress values the JMAP Tasks draft sorts first, in the draft's order.
pub const PROGRESS_VALUES: [&str; 5] = ["needs-action", "in-process", "completed", "failed", "cancelled"];

/// One stored task. `seq` is the state at which it was created; lists are kept in that order.
#[derive(Clone, Debug, PartialEq)]
pub struct Task {
    pub id: String,
    pub title: String,
    pub description: String,
    pub progress: String,
    pub percent_complete: Option<i32>,
    pub due: Option<String>,
    /// The task list the task belongs to (JMAP `taskListIds`, which holds one).
    pub list: String,
    /// The task's lasting name, never changed and never shared by two tasks.
    pub uid: String,
    /// When the task last changed, as a UTC timestamp. The server sets it on every write.
    pub updated: String,
}

pub struct Store {
    conn: Connection,
}

impl Store {
    /// Open the file, and create the tables if they are not there yet.
    pub fn open(path: &Path) -> duckdb::Result<Store> {
        let conn = Connection::open(path)?;
        conn.execute_batch(
            "CREATE TABLE IF NOT EXISTS meta (key VARCHAR PRIMARY KEY, value BIGINT NOT NULL);
             CREATE TABLE IF NOT EXISTS tasks (
                 id VARCHAR PRIMARY KEY,
                 title VARCHAR NOT NULL,
                 description VARCHAR NOT NULL,
                 progress VARCHAR NOT NULL,
                 percent_complete INTEGER,
                 due VARCHAR,
                 seq BIGINT NOT NULL,
                 updated VARCHAR
             );
             ALTER TABLE tasks ADD COLUMN IF NOT EXISTS updated VARCHAR;
             ALTER TABLE tasks ADD COLUMN IF NOT EXISTS list VARCHAR DEFAULT '';
             ALTER TABLE tasks ADD COLUMN IF NOT EXISTS uid VARCHAR;
             CREATE TABLE IF NOT EXISTS tasklists (id VARCHAR PRIMARY KEY, name VARCHAR NOT NULL, seq BIGINT NOT NULL);",
        )?;
        let mut store = Store { conn };
        if !store.meta_exists("state")? {
            store.conn.execute("INSERT INTO meta VALUES ('state', 1)", params![])?;
        }
        if store.lists()?.is_empty() {
            store.create_list("Tasks")?;
        }
        Ok(store)
    }

    /// The current state counter.
    pub fn state(&self) -> duckdb::Result<i64> {
        self.conn
            .query_row("SELECT value FROM meta WHERE key = 'state'", params![], |row| row.get(0))
    }

    /// Every task, in creation order.
    pub fn list(&self) -> duckdb::Result<Vec<Task>> {
        let mut statement = self.conn.prepare(
            "SELECT id, title, description, progress, percent_complete, due, COALESCE(updated, '1970-01-01T00:00:00.000Z'), COALESCE(list, ''), COALESCE(uid, id) FROM tasks ORDER BY seq",
        )?;
        let rows = statement.query_map(params![], read_task)?;
        rows.collect()
    }

    /// One task by id, or None.
    pub fn get(&self, id: &str) -> duckdb::Result<Option<Task>> {
        match self.conn.query_row(
            "SELECT id, title, description, progress, percent_complete, due, COALESCE(updated, '1970-01-01T00:00:00.000Z'), COALESCE(list, ''), COALESCE(uid, id) FROM tasks WHERE id = ?",
            params![id],
            read_task,
        ) {
            Ok(task) => Ok(Some(task)),
            Err(duckdb::Error::QueryReturnedNoRows) => Ok(None),
            Err(error) => Err(error),
        }
    }

    /// Every task list as (id, name), oldest first.
    pub fn lists(&self) -> duckdb::Result<Vec<(String, String)>> {
        let mut statement = self.conn.prepare("SELECT id, name FROM tasklists ORDER BY seq")?;
        let rows = statement.query_map(params![], |row| Ok((row.get(0)?, row.get(1)?)))?;
        rows.collect()
    }

    /// Store a new task list, and return its id.
    pub fn create_list(&mut self, name: &str) -> duckdb::Result<String> {
        let seq = self.bump_state()?;
        let id = format!("L{seq}");
        self.conn
            .execute("INSERT INTO tasklists VALUES (?, ?, ?)", params![id, name, seq])?;
        Ok(id)
    }

    /// Store a new task. Its id is made from the new state, so ids are never reused.
    pub fn create(&mut self, task: &Task) -> duckdb::Result<Task> {
        let seq = self.bump_state()?;
        let stored = Task { id: format!("t{seq}"), ..task.clone() };
        self.insert_with_seq(&stored, seq)?;
        Ok(stored)
    }

    /// Replace the stored values of a task that exists. Returns false when it does not.
    pub fn replace(&mut self, task: &Task) -> duckdb::Result<bool> {
        let changed = self.conn.execute(
            "UPDATE tasks SET title = ?, description = ?, progress = ?, percent_complete = ?, due = ?, updated = ?, list = ? WHERE id = ?",
            params![task.title, task.description, task.progress, task.percent_complete, task.due, now_utc(), task.list, task.id],
        )?;
        if changed > 0 {
            self.bump_state()?;
        }
        Ok(changed > 0)
    }

    /// Put a task in another list. Its time of change stays.
    pub fn move_to(&mut self, id: &str, list: &str) -> duckdb::Result<()> {
        self.conn.execute("UPDATE tasks SET list = ? WHERE id = ?", params![list, id])?;
        self.bump_state()?;
        Ok(())
    }

    /// Delete a task by id. Returns false when there was no such task.
    pub fn delete(&mut self, id: &str) -> duckdb::Result<bool> {
        let removed = self.conn.execute("DELETE FROM tasks WHERE id = ?", params![id])?;
        if removed > 0 {
            self.bump_state()?;
        }
        Ok(removed > 0)
    }

    fn insert_with_seq(&self, task: &Task, seq: i64) -> duckdb::Result<()> {
        self.conn.execute(
            "INSERT INTO tasks (id, title, description, progress, percent_complete, due, seq, updated, list, uid) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            params![
                task.id,
                task.title,
                task.description,
                task.progress,
                task.percent_complete,
                task.due,
                seq,
                now_utc(),
                task.list,
                task.uid
            ],
        )?;
        Ok(())
    }

    /// Add one to the state counter, and return the new value.
    fn bump_state(&self) -> duckdb::Result<i64> {
        self.conn
            .execute("UPDATE meta SET value = value + 1 WHERE key = 'state'", params![])?;
        self.state()
    }

    fn meta_exists(&self, key: &str) -> duckdb::Result<bool> {
        let count: i64 = self
            .conn
            .query_row("SELECT count(*) FROM meta WHERE key = ?", params![key], |row| row.get(0))?;
        Ok(count > 0)
    }
}

fn read_task(row: &Row) -> duckdb::Result<Task> {
    Ok(Task {
        id: row.get(0)?,
        title: row.get(1)?,
        description: row.get(2)?,
        progress: row.get(3)?,
        percent_complete: row.get(4)?,
        due: row.get(5)?,
        updated: row.get(6)?,
        list: row.get(7)?,
        uid: row.get(8)?,
    })
}

/// The current time as a UTC timestamp with milliseconds, which sorts as text.
fn now_utc() -> String {
    chrono::Utc::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string()
}
