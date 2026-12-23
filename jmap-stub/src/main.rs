//! A stub JMAP server for trying the app's Task/get client.
//!
//! It serves fixed data only: the session at `/.well-known/jmap`, and
//! `Task/get` at `/jmap`. Any other method is answered with `unknownMethod`.
//! Listens on 127.0.0.1:8090, with CORS open so the app on another port can call it.

use axum::{
    extract::Json,
    routing::{get, post},
    Router,
};
use serde_json::{json, Value};
use tower_http::cors::CorsLayer;

const ACCOUNT_ID: &str = "A13824";
const ADDRESS: &str = "127.0.0.1:8090";

async fn session() -> Json<Value> {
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
        "apiUrl": format!("http://{ADDRESS}/jmap"),
        "downloadUrl": format!("http://{ADDRESS}/download/{{accountId}}/{{blobId}}/{{name}}"),
        "uploadUrl": format!("http://{ADDRESS}/upload/{{accountId}}"),
        "eventSourceUrl": format!("http://{ADDRESS}/events"),
        "state": "s1"
    }))
}

fn stub_tasks() -> Value {
    json!([
        {
            "id": "t1",
            "title": "Water the plants",
            "description": "the ferns too",
            "progress": "in-process",
            "percentComplete": 40,
            "due": "2026-12-24T09:00:00"
        },
        {
            "id": "t2",
            "title": "Renew passport",
            "progress": "needs-action"
        },
        {
            "id": "t3",
            "title": "File the tax return",
            "description": "receipts in the blue folder",
            "progress": "completed",
            "percentComplete": 100
        }
    ])
}

/// Answer each method call in the request, in order.
async fn api(Json(request): Json<Value>) -> Json<Value> {
    let calls = request
        .get("methodCalls")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();

    let responses: Vec<Value> = calls
        .iter()
        .map(|call| {
            let name = call.get(0).and_then(Value::as_str).unwrap_or("");
            let call_id = call.get(2).cloned().unwrap_or(Value::Null);
            match name {
                "Task/get" => json!(["Task/get", {
                    "accountId": ACCOUNT_ID,
                    "state": "n1",
                    "list": stub_tasks(),
                    "notFound": []
                }, call_id]),
                other => json!(["error", {
                    "type": "unknownMethod",
                    "description": format!("the stub does not implement {other}")
                }, call_id]),
            }
        })
        .collect();

    Json(json!({ "methodResponses": responses, "sessionState": "s1" }))
}

#[tokio::main]
async fn main() {
    let app = Router::new()
        .route("/.well-known/jmap", get(session))
        .route("/jmap", post(api))
        .layer(CorsLayer::permissive());

    let listener = tokio::net::TcpListener::bind(ADDRESS)
        .await
        .expect("could not bind 127.0.0.1:8090");
    println!("jmap stub listening on http://{ADDRESS}");
    axum::serve(listener, app).await.expect("server stopped");
}
