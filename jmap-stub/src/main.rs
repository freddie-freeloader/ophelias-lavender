//! A small JMAP server for trying the app's task client, backed by DuckDB.
//!
//! It serves the session at `/.well-known/jmap`, and at `/jmap` the methods
//! `TaskList/get`, `TaskList/set` (create only), `Task/get`, `Task/query` and
//! `Task/set`, the way kernoid 0.10 answers them. The tasks live in
//! `data/tasks.duckdb`. Any other method is answered
//! with `unknownMethod`. It listens on 127.0.0.1:8090 (or JMAP_STUB_ADDRESS), with CORS open so the
//! app on another port can call it.

mod store;
mod tasks;

use axum::{
    extract::{Json, State},
    http::{HeaderMap, StatusCode},
    routing::{get, post},
    Router,
};
use serde_json::{json, Map, Value};
use std::sync::{Arc, Mutex};
use store::{Store, Task};
use tower_http::cors::{AllowHeaders, CorsLayer};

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

/// The `Authorization` header every request must carry, when one is set.
/// `JMAP_STUB_AUTHORIZATION` is for trying how the app signs in.
fn required_authorization() -> Option<String> {
    std::env::var("JMAP_STUB_AUTHORIZATION").ok()
}

/// How many objects one call may get or set. `JMAP_STUB_MAX_OBJECTS` lowers it for tests.
fn max_objects() -> usize {
    std::env::var("JMAP_STUB_MAX_OBJECTS")
        .ok()
        .and_then(|max| max.parse().ok())
        .unwrap_or(500)
}

fn signed_in(headers: &HeaderMap) -> bool {
    required_authorization().map_or(true, |wanted| {
        headers.get("authorization").is_some_and(|given| given.as_bytes() == wanted.as_bytes())
    })
}

type Shared = Arc<Mutex<Store>>;

async fn session(headers: HeaderMap) -> (StatusCode, Json<Value>) {
    if !signed_in(&headers) {
        return (StatusCode::UNAUTHORIZED, Json(Value::Null));
    }
    let base = format!("http://{}", address());
    let session = json!({
        "capabilities": {
            "urn:ietf:params:jmap:core": {
                "maxObjectsInGet": max_objects(),
                "maxObjectsInSet": max_objects()
            },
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
    });
    (StatusCode::OK, Json(session))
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

/// Arguments a method does not take are refused, not ignored.
fn check_arguments(args: &Value, allowed: &[&str]) -> Result<(), Value> {
    check_account(args)?;
    match args.as_object().into_iter().flatten().find(|(name, _)| !allowed.contains(&name.as_str())) {
        Some((name, _)) => Err(method_error("invalidArguments", format!("unknown argument {name}"))),
        None => Ok(()),
    }
}

fn state_string(store: &Store) -> Result<String, Value> {
    Ok(format!("n{}", store.state().map_err(fail)?))
}

fn wanted_ids(args: &Value) -> Result<Option<Vec<String>>, Value> {
    match args.get("ids") {
        None | Some(Value::Null) => Ok(None),
        Some(Value::Array(ids)) => Ok(Some(ids.iter().filter_map(|id| id.as_str().map(str::to_string)).collect())),
        Some(_) => Err(method_error("invalidArguments", "ids must be a list or null")),
    }
}

fn task_list_get(store: &Store, args: &Value) -> Result<Value, Value> {
    check_arguments(args, &["accountId", "ids", "properties"])?;
    let wanted = wanted_ids(args)?;
    let lists = store.lists().map_err(fail)?;
    let not_found: Vec<&String> = wanted
        .iter()
        .flatten()
        .filter(|id| !lists.iter().any(|(known, _)| &known == id))
        .collect();
    let list: Vec<Value> = lists
        .iter()
        .filter(|(id, _)| wanted.as_ref().map_or(true, |ids| ids.contains(id)))
        .map(|(id, name)| json!({ "id": id, "name": name }))
        .collect();
    Ok(json!({ "accountId": ACCOUNT_ID, "state": state_string(store)?, "list": list, "notFound": not_found }))
}

/// Only making a list is implemented: the app does nothing else with lists.
fn task_list_set(store: &mut Store, args: &Value) -> Result<Value, Value> {
    check_arguments(args, &["accountId", "create"])?;
    let old_state = state_string(store)?;
    let mut created = Map::new();
    let mut not_created = Map::new();
    for (client_id, object) in args.get("create").and_then(Value::as_object).into_iter().flatten() {
        match object.get("name").and_then(Value::as_str).filter(|name| !name.trim().is_empty()) {
            Some(name) => {
                let id = store.create_list(name).map_err(fail)?;
                created.insert(client_id.clone(), json!({ "id": id }));
            }
            None => {
                not_created.insert(client_id.clone(), tasks::invalid_properties(vec!["name".to_string()]));
            }
        }
    }
    Ok(json!({
        "accountId": ACCOUNT_ID,
        "oldState": old_state,
        "newState": state_string(store)?,
        "created": created,
        "notCreated": not_created
    }))
}

fn task_get(store: &Store, args: &Value) -> Result<Value, Value> {
    check_arguments(args, &["accountId", "ids", "properties"])?;
    let wanted = wanted_ids(args)?;
    if wanted.as_ref().is_some_and(|ids| ids.len() > max_objects()) {
        return Err(method_error("requestTooLarge", "too many ids at once"));
    }
    let all = store.list().map_err(fail)?;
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

/// The ids of the tasks of a list (`inTaskList`), or with a `uid`, oldest first.
fn task_query(store: &Store, args: &Value) -> Result<Value, Value> {
    check_arguments(args, &["accountId", "filter"])?;
    let filter = args.get("filter").and_then(Value::as_object).cloned().unwrap_or_default();
    let mut tasks = store.list().map_err(fail)?;
    for (name, value) in &filter {
        let value = value
            .as_str()
            .ok_or_else(|| method_error("invalidArguments", format!("{name} is a string")))?;
        match name.as_str() {
            "inTaskList" => tasks.retain(|task| task.list == value),
            "uid" => tasks.retain(|task| task.uid == value),
            _ => return Err(method_error("unsupportedFilter", format!("the stub does not filter by {name}"))),
        }
    }
    Ok(json!({
        "accountId": ACCOUNT_ID,
        "queryState": state_string(store)?,
        "canCalculateChanges": false,
        "position": 0,
        "ids": tasks.iter().map(|task| task.id.clone()).collect::<Vec<_>>()
    }))
}

/// `taskListIds` names exactly one list that exists.
fn one_list(store: &Store, lists: &Value) -> Result<String, Value> {
    let refused = || tasks::invalid_properties(vec!["taskListIds".to_string()]);
    let lists = lists.as_object().filter(|lists| lists.len() == 1).ok_or_else(refused)?;
    let (id, on) = lists.iter().next().ok_or_else(refused)?;
    let known = store.lists().map_err(fail)?.iter().any(|(known, _)| known == id);
    if *on == json!(true) && known {
        Ok(id.clone())
    } else {
        Err(refused())
    }
}

/// Create one task from a `create` entry. A title is required. Without `taskListIds`
/// it goes in the first list. A `uid` that another task has is refused.
fn create_one(store: &mut Store, object: &Value) -> Result<Task, Value> {
    let patch = object
        .as_object()
        .ok_or_else(|| tasks::invalid_properties(Vec::new()))?;
    if !patch.contains_key("title") {
        return Err(tasks::invalid_properties(vec!["title".to_string()]));
    }
    let mut fields = patch.clone();
    let mut draft = tasks::blank();
    draft.list = match fields.remove("taskListIds") {
        Some(lists) => one_list(store, &lists)?,
        None => store.lists().map_err(fail)?.first().map(|(id, _)| id.clone()).unwrap_or_default(),
    };
    let uid = fields.remove("uid");
    tasks::apply_patch(&mut draft, &fields).map_err(tasks::invalid_properties)?;
    let refused = || tasks::invalid_properties(vec!["uid".to_string()]);
    draft.uid = match uid {
        Some(uid) => uid.as_str().filter(|uid| !uid.is_empty()).ok_or_else(refused)?.to_string(),
        None => format!("stub-{}", state_string(store)?),
    };
    if store.list().map_err(fail)?.iter().any(|task| task.uid == draft.uid) {
        return Err(refused());
    }
    let id = store.create(&draft).map_err(fail)?.id;
    stored(store, &id)
}

/// The task as it is now stored, with the timestamp the server gave it.
fn stored(store: &Store, id: &str) -> Result<Task, Value> {
    store
        .get(id)
        .map_err(fail)?
        .ok_or_else(|| method_error("serverFail", "the task was not stored"))
}

/// Change one task from an `update` entry. None when the change leaves it as it was.
fn update_one(store: &mut Store, id: &str, patch: &Value) -> Result<Option<Task>, Value> {
    let patch = patch
        .as_object()
        .ok_or_else(|| tasks::invalid_properties(Vec::new()))?;
    let before = store
        .get(id)
        .map_err(fail)?
        .ok_or_else(|| method_error("notFound", "no such task"))?;
    let mut task = before.clone();
    let mut fields = patch.clone();
    // An update may move the task to another list.
    if let Some(lists) = fields.remove("taskListIds") {
        task.list = one_list(store, &lists)?;
    }
    if let Some(uid) = fields.remove("uid") {
        if uid != json!(task.uid) {
            return Err(tasks::invalid_properties(vec!["uid".to_string()]));
        }
    }
    tasks::apply_patch(&mut task, &fields).map_err(tasks::invalid_properties)?;
    if task == before {
        return Ok(None);
    }
    // A move alone is not a change of the task, so its time stays.
    let moved_only = Task { list: before.list.clone(), ..task.clone() } == before;
    if moved_only {
        store.move_to(id, &task.list).map_err(fail)?;
        return Ok(None);
    }
    store.replace(&task).map_err(fail)?;
    stored(store, id).map(Some)
}

fn task_set(store: &mut Store, args: &Value) -> Result<Value, Value> {
    check_account(args)?;
    let old_state = state_string(store)?;
    if let Some(expected) = args.get("ifInState").and_then(Value::as_str) {
        if expected != old_state {
            return Err(method_error("stateMismatch", "the tasks changed since that state"));
        }
    }

    let asked = ["create", "update", "destroy"]
        .iter()
        .filter_map(|name| args.get(*name))
        .map(|value| value.as_object().map_or_else(|| value.as_array().map_or(0, Vec::len), Map::len))
        .sum::<usize>();
    if asked > max_objects() {
        return Err(method_error("requestTooLarge", "too many objects at once"));
    }

    let mut created = Map::new();
    let mut not_created = Map::new();
    let mut updated = Map::new();
    let mut not_updated = Map::new();
    let mut destroyed: Vec<Value> = Vec::new();
    let mut not_destroyed = Map::new();

    if let Some(creates) = args.get("create").and_then(Value::as_object) {
        for (client_id, object) in creates {
            match create_one(store, object) {
                Ok(task) => {
                    let made = json!({ "id": task.id, "uid": task.uid, "updated": task.updated });
                    created.insert(client_id.clone(), made);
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
                    let answer = task.map_or(Value::Null, |task| json!({ "updated": task.updated }));
                    updated.insert(id.clone(), answer);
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
        "TaskList/get" => task_list_get(store, &args),
        "TaskList/set" => task_list_set(store, &args),
        "Task/get" => task_get(store, &args),
        "Task/query" => task_query(store, &args),
        "Task/set" => task_set(store, &args),
        other => Err(method_error("unknownMethod", format!("the stub does not implement {other}"))),
    };
    match outcome {
        Ok(body) => json!([name, body, call_id]),
        Err(error) => json!(["error", error, call_id]),
    }
}

const CAPABILITIES: [&str; 2] = ["urn:ietf:params:jmap:core", "urn:ietf:params:jmap:tasks"];

async fn api(State(shared): State<Shared>, headers: HeaderMap, Json(request): Json<Value>) -> (StatusCode, Json<Value>) {
    if !signed_in(&headers) {
        return (StatusCode::UNAUTHORIZED, Json(Value::Null));
    }
    let unknown = request
        .get("using")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .find(|used| !CAPABILITIES.iter().any(|known| used.as_str() == Some(known)));
    if let Some(capability) = unknown {
        let problem = json!({ "type": "urn:ietf:params:jmap:error:unknownCapability", "detail": capability });
        return (StatusCode::BAD_REQUEST, Json(problem));
    }
    let calls = request
        .get("methodCalls")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let mut store = shared.lock().expect("the store lock was poisoned");
    let responses: Vec<Value> = calls.iter().map(|call| dispatch(&mut store, call)).collect();
    (StatusCode::OK, Json(json!({ "methodResponses": responses, "sessionState": "s1" })))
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
        // `*` does not allow `Authorization`, so the asked headers are named back.
        .layer(CorsLayer::permissive().allow_headers(AllowHeaders::mirror_request()))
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

    fn new_list(store: &mut Store, name: &str) -> Value {
        json!({ store.create_list(name).unwrap(): true })
    }

    #[test]
    fn a_uid_that_is_taken_is_refused_and_found_by_query() {
        let mut store = scratch_store("uid");
        let first = create_one(&mut store, &json!({"title": "Once", "uid": "u1"})).unwrap();
        let again = create_one(&mut store, &json!({"title": "Once more", "uid": "u1"}));

        assert_eq!(again.unwrap_err(), tasks::invalid_properties(vec!["uid".to_string()]));
        let found = task_query(&store, &json!({"accountId": ACCOUNT_ID, "filter": {"uid": "u1"}})).unwrap();
        assert_eq!(found["ids"], json!([first.id]));
    }

    #[test]
    fn a_move_keeps_the_time_and_a_query_follows_it() {
        let mut store = scratch_store("move");
        let (x, y) = (new_list(&mut store, "x"), new_list(&mut store, "y"));
        let made = create_one(&mut store, &json!({"title": "A", "taskListIds": x})).unwrap();

        assert_eq!(update_one(&mut store, &made.id, &json!({"taskListIds": y})).unwrap(), None);
        let moved = store.get(&made.id).unwrap().unwrap();
        assert_eq!(moved.updated, made.updated);
        let in_y = y.as_object().unwrap().keys().next().unwrap();
        assert_eq!(&moved.list, in_y);
    }

    #[test]
    fn an_update_that_changes_nothing_answers_nothing() {
        let mut store = scratch_store("same");
        let made = create_one(&mut store, &json!({"title": "A"})).unwrap();

        assert_eq!(update_one(&mut store, &made.id, &json!({"title": "A"})).unwrap(), None);
    }

    #[test]
    fn a_list_that_is_not_there_is_refused() {
        let mut store = scratch_store("nolist");
        let made = create_one(&mut store, &json!({"title": "A", "taskListIds": {"list-old": true}}));

        assert_eq!(made.unwrap_err(), tasks::invalid_properties(vec!["taskListIds".to_string()]));
    }

    #[test]
    fn a_task_from_an_older_stub_can_move_to_a_list() {
        let path = std::env::temp_dir().join(format!("jmap-stub-{}-older.duckdb", std::process::id()));
        let _ = std::fs::remove_file(&path);
        duckdb::Connection::open(&path)
            .unwrap()
            .execute_batch(
                "CREATE TABLE tasks (id VARCHAR PRIMARY KEY, title VARCHAR NOT NULL, description VARCHAR NOT NULL,
                     progress VARCHAR NOT NULL, percent_complete INTEGER, due VARCHAR, seq BIGINT NOT NULL,
                     updated VARCHAR, list VARCHAR, client_id VARCHAR);
                 INSERT INTO tasks VALUES ('t5', 'Old', '', 'needs-action', NULL, NULL, 5, NULL, 'list-home', 'c');",
            )
            .unwrap();
        let mut store = Store::open(&path).unwrap();
        let list = new_list(&mut store, "home");

        update_one(&mut store, "t5", &json!({ "taskListIds": list })).unwrap();
        let moved = store.get("t5").unwrap().unwrap();
        assert_eq!(moved.uid, "t5");
        assert_ne!(moved.list, "list-home");
    }

    #[test]
    fn unknown_arguments_and_filters_are_refused() {
        let store = scratch_store("unknown");

        assert!(task_get(&store, &json!({"accountId": ACCOUNT_ID, "filter": {}})).is_err());
        assert!(task_query(&store, &json!({"accountId": ACCOUNT_ID, "filter": {"taskListId": "x"}})).is_err());
    }
}
