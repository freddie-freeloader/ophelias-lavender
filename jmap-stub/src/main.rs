//! A small JMAP server for trying the app's task client, backed by DuckDB.
//!
//! It serves the session at `/.well-known/jmap`, and `Task/get` and `Task/set`
//! at `/jmap`. The tasks live in `data/tasks.duckdb`, which is created with
//! three example tasks on the first run only. Any other method is answered
//! with `unknownMethod`. It listens on 127.0.0.1:8090 (or JMAP_STUB_ADDRESS), with CORS open so the
//! app on another port can call it.

mod store;
mod tasks;

use axum::{
    extract::{Json, State},
    routing::{get, post},
    Router,
};
use serde_json::{json, Map, Value};
use std::sync::{Arc, Mutex};
use store::{Store, Task};
use tower_http::cors::CorsLayer;

const ACCOUNT_ID: &str = "A13824";
/// Where to listen. `JMAP_STUB_ADDRESS` overrides the default, for running a second copy.
fn address() -> String {
    std::env::var("JMAP_STUB_ADDRESS").unwrap_or_else(|_| "127.0.0.1:8090".to_string())
}
/// Where the tasks are kept. `JMAP_STUB_DATABASE` overrides the default, for tests.
fn database() -> String {
    std::env::var("JMAP_STUB_DATABASE")
        .unwrap_or_else(|_| concat!(env!("CARGO_MANIFEST_DIR"), "/data/tasks.duckdb").to_string())
}

type Shared = Arc<Mutex<Store>>;

async fn session() -> Json<Value> {
    let base = format!("http://{}", address());
    Json(json!({
        "capabilities": {
            "urn:ietf:params:jmap:core": {},
            "urn:ietf:params:jmap:tasks": {}
        },
        "accounts": {
            ACCOUNT_ID: {
                "name": "stub",
                "isPersonal": true,
                "isReadOnly": false,
                "accountCapabilities": { "urn:ietf:params:jmap:tasks": {} }
            }
        },
        "primaryAccounts": { "urn:ietf:params:jmap:tasks": ACCOUNT_ID },
        "username": "stub",
        "apiUrl": format!("{base}/jmap"),
        "downloadUrl": format!("{base}/download/{{accountId}}/{{blobId}}/{{name}}"),
        "uploadUrl": format!("{base}/upload/{{accountId}}"),
        "eventSourceUrl": format!("{base}/events"),
        "state": "s1"
    }))
}

/// A method-level error object, such as `unknownMethod`.
fn method_error(kind: &str, description: impl Into<String>) -> Value {
    json!({ "type": kind, "description": description.into() })
}

/// A database failure, reported to the client as `serverFail`.
fn fail(error: duckdb::Error) -> Value {
    method_error("serverFail", error.to_string())
}

fn check_account(args: &Value) -> Result<(), Value> {
    match args.get("accountId").and_then(Value::as_str) {
        Some(ACCOUNT_ID) => Ok(()),
        _ => Err(method_error("accountNotFound", "unknown accountId")),
    }
}

fn state_string(store: &Store) -> Result<String, Value> {
    Ok(format!("n{}", store.state().map_err(fail)?))
}

fn task_get(store: &Store, args: &Value) -> Result<Value, Value> {
    check_account(args)?;
    let wanted: Option<Vec<String>> = match args.get("ids") {
        None | Some(Value::Null) => None,
        Some(Value::Array(ids)) => Some(ids.iter().filter_map(|id| id.as_str().map(str::to_string)).collect()),
        Some(_) => return Err(method_error("invalidArguments", "ids must be a list or null")),
    };

    // A filter by taskListId keeps only the tasks of that list. Without one, every task is returned.
    let wanted_list: Option<String> = args
        .get("filter")
        .and_then(|filter| filter.get("taskListId"))
        .and_then(Value::as_str)
        .map(str::to_string);
    let all: Vec<Task> = store
        .list()
        .map_err(fail)?
        .into_iter()
        .filter(|task| wanted_list.as_ref().map_or(true, |list| &task.list == list))
        .collect();
    let (list, not_found): (Vec<Task>, Vec<String>) = match &wanted {
        None => (all, Vec::new()),
        Some(ids) => {
            let found: Vec<Task> = all.into_iter().filter(|task| ids.contains(&task.id)).collect();
            let missing: Vec<String> = ids
                .iter()
                .filter(|id| !found.iter().any(|task| &task.id == *id))
                .cloned()
                .collect();
            (found, missing)
        }
    };

    Ok(json!({
        "accountId": ACCOUNT_ID,
        "state": state_string(store)?,
        "list": list.iter().map(tasks::to_json).collect::<Vec<_>>(),
        "notFound": not_found
    }))
}

/// Create one task from a `create` entry. A title is required. A create whose client id
/// was used before changes the task made then instead, so a retry never makes a second one.
fn create_one(store: &mut Store, client_id: &str, object: &Value) -> Result<Task, Value> {
    let patch = object
        .as_object()
        .ok_or_else(|| tasks::invalid_properties(Vec::new()))?;
    if !patch.contains_key("title") {
        return Err(tasks::invalid_properties(vec!["title".to_string()]));
    }
    let mut fields = patch.clone();
    let mut draft = tasks::blank();
    if let Some(list) = fields.remove("taskListId") {
        draft.list = list
            .as_str()
            .ok_or_else(|| tasks::invalid_properties(vec!["taskListId".to_string()]))?
            .to_string();
    }
    tasks::apply_patch(&mut draft, &fields).map_err(tasks::invalid_properties)?;
    if let Some(existing) = store.find_by_client_id(client_id).map_err(fail)? {
        draft.id = existing.id.clone();
        store.replace(&draft).map_err(fail)?;
        return stored(store, &existing.id);
    }
    let id = store.create(&draft, client_id).map_err(fail)?.id;
    stored(store, &id)
}

/// The task as it is now stored, with the timestamp the server gave it.
fn stored(store: &Store, id: &str) -> Result<Task, Value> {
    store
        .get(id)
        .map_err(fail)?
        .ok_or_else(|| method_error("serverFail", "the task was not stored"))
}

/// Change one task from an `update` entry.
fn update_one(store: &mut Store, id: &str, patch: &Value) -> Result<Task, Value> {
    let patch = patch
        .as_object()
        .ok_or_else(|| tasks::invalid_properties(Vec::new()))?;
    let mut task = store
        .get(id)
        .map_err(fail)?
        .ok_or_else(|| method_error("notFound", "no such task"))?;
    // An update may move the task to another list.
    let mut fields = patch.clone();
    if let Some(list) = fields.remove("taskListId") {
        task.list = list
            .as_str()
            .ok_or_else(|| tasks::invalid_properties(vec!["taskListId".to_string()]))?
            .to_string();
    }
    tasks::apply_patch(&mut task, &fields).map_err(tasks::invalid_properties)?;
    store.replace(&task).map_err(fail)?;
    stored(store, id)
}

fn task_set(store: &mut Store, args: &Value) -> Result<Value, Value> {
    check_account(args)?;
    let old_state = state_string(store)?;
    if let Some(expected) = args.get("ifInState").and_then(Value::as_str) {
        if expected != old_state {
            return Err(method_error("stateMismatch", "the tasks changed since that state"));
        }
    }

    let mut created = Map::new();
    let mut not_created = Map::new();
    let mut updated = Map::new();
    let mut not_updated = Map::new();
    let mut destroyed: Vec<Value> = Vec::new();
    let mut not_destroyed = Map::new();

    if let Some(creates) = args.get("create").and_then(Value::as_object) {
        for (client_id, object) in creates {
            match create_one(store, client_id, object) {
                Ok(task) => {
                    created.insert(client_id.clone(), json!({ "id": task.id, "updated": task.updated }));
                }
                Err(error) => {
                    not_created.insert(client_id.clone(), error);
                }
            }
        }
    }

    if let Some(changes) = args.get("update").and_then(Value::as_object) {
        for (id, patch) in changes {
            match update_one(store, id, patch) {
                Ok(task) => {
                    updated.insert(id.clone(), json!({ "updated": task.updated }));
                }
                Err(error) => {
                    not_updated.insert(id.clone(), error);
                }
            }
        }
    }

    if let Some(ids) = args.get("destroy").and_then(Value::as_array) {
        for id in ids.iter().filter_map(Value::as_str) {
            if store.delete(id).map_err(fail)? {
                destroyed.push(json!(id));
            } else {
                not_destroyed.insert(id.to_string(), method_error("notFound", "no such task"));
            }
        }
    }

    Ok(json!({
        "accountId": ACCOUNT_ID,
        "oldState": old_state,
        "newState": state_string(store)?,
        "created": created,
        "notCreated": not_created,
        "updated": updated,
        "notUpdated": not_updated,
        "destroyed": destroyed,
        "notDestroyed": not_destroyed
    }))
}

/// Run one method call and build its response triple: name, result, call id.
fn dispatch(store: &mut Store, call: &Value) -> Value {
    let name = call.get(0).and_then(Value::as_str).unwrap_or("");
    let args = call.get(1).cloned().unwrap_or(Value::Null);
    let call_id = call.get(2).cloned().unwrap_or(Value::Null);
    let outcome = match name {
        "Task/get" => task_get(store, &args),
        "Task/set" => task_set(store, &args),
        other => Err(method_error("unknownMethod", format!("the stub does not implement {other}"))),
    };
    match outcome {
        Ok(body) => json!([name, body, call_id]),
        Err(error) => json!(["error", error, call_id]),
    }
}

async fn api(State(shared): State<Shared>, Json(request): Json<Value>) -> Json<Value> {
    let calls = request
        .get("methodCalls")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let mut store = shared.lock().expect("the store lock was poisoned");
    let responses: Vec<Value> = calls.iter().map(|call| dispatch(&mut store, call)).collect();
    Json(json!({ "methodResponses": responses, "sessionState": "s1" }))
}

#[tokio::main]
async fn main() {
    let database = database();
    let path = std::path::Path::new(&database);
    if let Some(folder) = path.parent() {
        std::fs::create_dir_all(folder).expect("could not create the data folder");
    }
    let store = Store::open(path).expect("could not open the DuckDB database");
    let shared: Shared = Arc::new(Mutex::new(store));

    let app = Router::new()
        .route("/.well-known/jmap", get(session))
        .route("/jmap", post(api))
        .layer(CorsLayer::permissive())
        .with_state(shared);

    let address = address();
    let listener = tokio::net::TcpListener::bind(&address)
        .await
        .unwrap_or_else(|error| panic!("could not bind {address}: {error}"));
    println!("jmap stub listening on http://{address}, tasks in {database}");
    axum::serve(listener, app).await.expect("server stopped");
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    /// A database file of its own, so tests never share tasks.
    fn scratch_store(name: &str) -> Store {
        let path = std::env::temp_dir().join(format!("jmap-stub-{}-{name}.duckdb", std::process::id()));
        let _ = std::fs::remove_file(&path);
        Store::open(&path).expect("open a scratch database")
    }

    #[test]
    fn a_repeated_create_with_the_same_id_makes_one_task() {
        let mut store = scratch_store("repeat");
        let first = create_one(&mut store, "create-1", &json!({"title": "Once", "taskListId": "list-x"})).unwrap();
        let second = create_one(&mut store, "create-1", &json!({"title": "Edited", "taskListId": "list-x"})).unwrap();

        assert_eq!(first.id, second.id);
        assert_eq!(second.title, "Edited");
        assert_eq!(store.list().unwrap().len(), 1);
    }

    #[test]
    fn an_update_can_move_a_task_to_another_list() {
        let mut store = scratch_store("move");
        let made = create_one(&mut store, "create-1", &json!({"title": "A", "taskListId": "list-x"})).unwrap();
        let moved = update_one(&mut store, &made.id, &json!({"taskListId": "list-y"})).unwrap();

        assert_eq!(moved.list, "list-y");
        assert_eq!(moved.title, "A");
    }

    #[test]
    fn creates_with_different_ids_make_different_tasks() {
        let mut store = scratch_store("different");
        let a = create_one(&mut store, "create-1", &json!({"title": "A", "taskListId": "list-x"})).unwrap();
        let b = create_one(&mut store, "create-2", &json!({"title": "B", "taskListId": "list-x"})).unwrap();

        assert_ne!(a.id, b.id);
        assert_eq!(store.list().unwrap().len(), 2);
    }
}
