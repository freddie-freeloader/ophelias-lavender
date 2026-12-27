//! The Mac's side of the shared garden (OML0068). It serves the app from `site/`
//! and keeps one copy of the garden that devices read and replace.
//!
//!     garden <site folder> <data folder> [port] [maildir]
//!
//! With a Maildir it also offers that mail to the app, as JMAP and to read only
//! (OML0101, `mail.rs`). Without one it knows no mail.
//!
//! It listens on this Mac only; `tailscale serve` offers it to your own devices.
//! There is no login, so it answers only to its own address and, for the
//! garden and the mail, only to its own page. No CORS headers are sent.

#[path = "../mail.rs"]
mod mail;

use std::fs;
use std::io;
use std::path::{Component, Path, PathBuf};
use std::sync::{Arc, Mutex};

use axum::body::Body;
use axum::extract::{DefaultBodyLimit, Request, State};
use axum::http::{header, HeaderMap, HeaderValue, StatusCode, Uri};
use axum::middleware::{self, Next};
use axum::response::{IntoResponse, Response};
use axum::routing::{get, post};
use axum::{Json, Router};
use serde_json::{json, Value};

struct Garden {
    site: PathBuf,
    data: PathBuf,
    /// One write at a time.
    writing: Mutex<()>,
    mail: Option<mail::Maildir>,
}

/// What only the app's own page may ask for.
const PRIVATE: [&str; 3] = ["/garden", "/mail", "/.well-known/jmap"];

type Shared = Arc<Garden>;

/// The names this server answers to. Any other one is a page elsewhere that has
/// pointed its own name at this Mac.
fn known_host(host: &str) -> bool {
    let name = host.rsplit_once(':').map_or(host, |(name, port)| {
        if port.chars().all(|c| c.is_ascii_digit()) { name } else { host }
    });
    name == "127.0.0.1" || name == "localhost" || name.ends_with(".ts.net")
}

/// Whether a request for the garden comes from the app's own page. A program
/// that is not a browser sends neither header.
fn own_page(headers: &HeaderMap) -> bool {
    let text = |name: &str| headers.get(name).and_then(|value| value.to_str().ok());
    if let Some(site) = text("sec-fetch-site") {
        return site == "same-origin" || site == "none";
    }
    match text("origin") {
        None => true,
        Some(origin) => origin.split_once("://").map(|(_, host)| host) == text("host"),
    }
}

async fn guard(request: Request, next: Next) -> Response {
    let host = request.headers().get(header::HOST).and_then(|value| value.to_str().ok());
    if !host.is_some_and(known_host) {
        return (StatusCode::FORBIDDEN, "unknown address").into_response();
    }
    if PRIVATE.contains(&request.uri().path()) && !own_page(request.headers()) {
        return (StatusCode::FORBIDDEN, "not from this app").into_response();
    }
    next.run(request).await
}

/// The garden as kept, or an empty one before the first save. A file that cannot
/// be read is an error, never an empty garden that would be written over it.
fn kept(data: &Path) -> io::Result<Value> {
    match fs::read(data.join("garden.json")) {
        Ok(bytes) => serde_json::from_slice(&bytes).map_err(io::Error::other),
        Err(error) if error.kind() == io::ErrorKind::NotFound => {
            Ok(json!({ "version": 0, "files": [] }))
        }
        Err(error) => Err(error),
    }
}

enum Saved {
    Yes(u64),
    /// Someone else saved first; this is the version there is now.
    Stale(u64),
    NotAGarden,
}

/// Replace the garden, if `wanted` was made from the version that is kept. The
/// garden as it was at the start of each day is kept in `copies/`.
fn save(data: &Path, wanted: &Value, today: &str) -> io::Result<Saved> {
    let (Some(from), Some(files)) = (wanted["version"].as_u64(), wanted["files"].as_array()) else {
        return Ok(Saved::NotAGarden);
    };
    let now = kept(data)?["version"].as_u64().ok_or_else(|| io::Error::other("no version"))?;
    if from != now {
        return Ok(Saved::Stale(now));
    }
    fs::create_dir_all(data.join("copies"))?;
    let garden = data.join("garden.json");
    let copy = data.join("copies").join(format!("garden-{today}.json"));
    if garden.exists() && !copy.exists() {
        fs::copy(&garden, copy)?;
    }
    let next = data.join("garden.json.new");
    fs::write(&next, serde_json::to_vec(&json!({ "version": now + 1, "files": files }))?)?;
    fs::File::open(&next)?.sync_all()?;
    fs::rename(next, garden)?;
    Ok(Saved::Yes(now + 1))
}

fn failed(error: io::Error) -> Response {
    eprintln!("garden: {error}");
    (StatusCode::INTERNAL_SERVER_ERROR, "the garden could not be read or written").into_response()
}

async fn read_garden(State(garden): State<Shared>) -> Response {
    match kept(&garden.data) {
        Ok(value) => ([(header::CACHE_CONTROL, "no-store")], Json(value)).into_response(),
        Err(error) => failed(error),
    }
}

async fn write_garden(State(garden): State<Shared>, Json(wanted): Json<Value>) -> Response {
    let _one = garden.writing.lock().unwrap_or_else(|poisoned| poisoned.into_inner());
    let today = chrono::Local::now().format("%Y-%m-%d").to_string();
    match save(&garden.data, &wanted, &today) {
        Ok(Saved::Yes(version)) => Json(json!({ "version": version })).into_response(),
        Ok(Saved::Stale(version)) => {
            (StatusCode::CONFLICT, Json(json!({ "version": version }))).into_response()
        }
        Ok(Saved::NotAGarden) => (StatusCode::BAD_REQUEST, "not a garden").into_response(),
        Err(error) => failed(error),
    }
}

/// Where the mail is, for a device that asks. Not found when none is offered.
async fn mail_session(State(garden): State<Shared>) -> Response {
    match garden.mail {
        Some(_) => ([(header::CACHE_CONTROL, "no-store")], Json(mail::session())).into_response(),
        None => StatusCode::NOT_FOUND.into_response(),
    }
}

async fn read_mail(State(garden): State<Shared>, Json(request): Json<Value>) -> Response {
    // Reading many files would hold up everything else.
    let answered = tokio::task::spawn_blocking(move || garden.mail.as_ref().map(|mail| mail::answer(mail, &request)));
    match answered.await {
        Ok(Some(answer)) => ([(header::CACHE_CONTROL, "no-store")], Json(answer)).into_response(),
        Ok(None) => StatusCode::NOT_FOUND.into_response(),
        Err(error) => failed(io::Error::other(error)),
    }
}

/// The file in `site` a path asks for. Nothing outside it, and nothing hidden.
fn file_for(site: &Path, path: &str) -> Option<PathBuf> {
    let path = path.trim_start_matches('/');
    let path = Path::new(if path.is_empty() { "index.html" } else { path });
    let plain = path.components().all(|part| match part {
        Component::Normal(name) => !name.to_string_lossy().starts_with('.'),
        _ => false,
    });
    plain.then(|| site.join(path))
}

fn content_type(path: &Path) -> &'static str {
    match path.extension().and_then(|extension| extension.to_str()) {
        Some("html") => "text/html; charset=utf-8",
        Some("js") => "text/javascript; charset=utf-8",
        Some("css") => "text/css; charset=utf-8",
        Some("wasm") => "application/wasm",
        Some("woff2") => "font/woff2",
        _ => "text/plain; charset=utf-8",
    }
}

/// A mark that changes when the file does, so a device can ask "still the same?".
fn mark(about: &std::fs::Metadata, packed: bool) -> String {
    let when = about.modified().ok().and_then(|time| time.duration_since(std::time::UNIX_EPOCH).ok());
    format!("\"{:x}-{:x}{}\"", about.len(), when.map_or(0, |time| time.as_nanos()), if packed { "-gz" } else { "" })
}

/// The packed copy `release` leaves beside a large file, when the device takes
/// gzip and the copy is not older than the file.
async fn packed_copy(path: &Path, about: &std::fs::Metadata, headers: &HeaderMap) -> Option<PathBuf> {
    let takes = headers.get(header::ACCEPT_ENCODING)?.to_str().ok()?;
    if !takes.split(',').any(|one| one.trim().split(';').next() == Some("gzip")) {
        return None;
    }
    let mut name = path.as_os_str().to_owned();
    name.push(".gz");
    let copy = PathBuf::from(name);
    let made = tokio::fs::metadata(&copy).await.ok()?.modified().ok()?;
    (made >= about.modified().ok()?).then_some(copy)
}

async fn page(State(garden): State<Shared>, uri: Uri, headers: HeaderMap) -> Response {
    let Some(path) = file_for(&garden.site, uri.path()) else {
        return StatusCode::NOT_FOUND.into_response();
    };
    let Ok(about) = tokio::fs::metadata(&path).await else {
        return StatusCode::NOT_FOUND.into_response();
    };
    if !about.is_file() {
        return StatusCode::NOT_FOUND.into_response();
    }
    let copy = packed_copy(&path, &about, &headers).await;
    let tag = mark(&about, copy.is_some());
    // `no-cache` asks again each time, so a new release is seen at once. The
    // answer is short when the device already has this very file.
    let mut answer = HeaderMap::new();
    answer.insert(header::CACHE_CONTROL, HeaderValue::from_static("no-cache"));
    answer.insert(header::VARY, HeaderValue::from_static("accept-encoding"));
    if let Ok(value) = HeaderValue::from_str(&tag) {
        answer.insert(header::ETAG, value);
    }
    if headers.get(header::IF_NONE_MATCH).and_then(|value| value.to_str().ok()) == Some(tag.as_str()) {
        return (StatusCode::NOT_MODIFIED, answer).into_response();
    }
    let Ok(bytes) = tokio::fs::read(copy.as_deref().unwrap_or(&path)).await else {
        return StatusCode::NOT_FOUND.into_response();
    };
    answer.insert(header::CONTENT_TYPE, HeaderValue::from_static(content_type(&path)));
    if copy.is_some() {
        answer.insert(header::CONTENT_ENCODING, HeaderValue::from_static("gzip"));
        // How long the file is once unpacked, for the progress bar.
        answer.insert("x-full-length", HeaderValue::from(about.len()));
    }
    (answer, Body::from(bytes)).into_response()
}

#[tokio::main]
async fn main() {
    let mut args = std::env::args().skip(1);
    let (Some(site), Some(data)) = (args.next(), args.next()) else {
        eprintln!("usage: garden <site folder> <data folder> [port] [maildir]");
        std::process::exit(2);
    };
    let port: u16 = args.next().and_then(|port| port.parse().ok()).unwrap_or(8010);
    let mail = args.next().filter(|folder| !folder.is_empty()).map(|folder| mail::Maildir::new(folder.into()));
    let shared = Arc::new(Garden { site: site.into(), data: data.into(), writing: Mutex::new(()), mail });
    let app = Router::new()
        .route("/garden", get(read_garden).put(write_garden))
        .route("/.well-known/jmap", get(mail_session))
        .route("/mail", post(read_mail))
        .fallback(get(page))
        .layer(DefaultBodyLimit::max(32 * 1024 * 1024))
        .layer(middleware::from_fn(guard))
        .with_state(shared);
    let listener = tokio::net::TcpListener::bind(("127.0.0.1", port))
        .await
        .unwrap_or_else(|error| panic!("could not listen on port {port}: {error}"));
    axum::serve(listener, app).await.expect("the server stopped");
}

#[cfg(test)]
mod tests {
    use super::*;

    fn scratch(name: &str) -> PathBuf {
        let folder = std::env::temp_dir().join(format!("garden-{name}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&folder);
        folder
    }

    fn headers(pairs: &[(&'static str, &'static str)]) -> HeaderMap {
        pairs.iter().map(|(name, value)| (header::HeaderName::from_static(name), value.parse().unwrap())).collect()
    }

    #[test]
    fn a_save_made_from_an_old_version_is_refused() {
        let data = scratch("stale");
        let first = json!({ "version": 0, "files": [1] });
        assert!(matches!(save(&data, &first, "2026-12-24"), Ok(Saved::Yes(1))));
        assert!(matches!(save(&data, &first, "2026-12-24"), Ok(Saved::Stale(1))));
        assert_eq!(kept(&data).unwrap()["files"], json!([1]));
    }

    #[test]
    fn the_garden_from_before_today_is_kept() {
        let data = scratch("copies");
        for (version, day) in [(0, "2026-12-23"), (1, "2026-12-24"), (2, "2026-12-24")] {
            save(&data, &json!({ "version": version, "files": [version] }), day).unwrap();
        }
        let copy: Value = serde_json::from_slice(&fs::read(data.join("copies/garden-2026-12-24.json")).unwrap()).unwrap();
        assert_eq!(copy["files"], json!([0]));
    }

    #[test]
    fn a_damaged_garden_is_not_written_over() {
        let data = scratch("damaged");
        fs::create_dir_all(&data).unwrap();
        fs::write(data.join("garden.json"), "half a gar").unwrap();
        assert!(save(&data, &json!({ "version": 0, "files": [] }), "2026-12-24").is_err());
        assert_eq!(fs::read_to_string(data.join("garden.json")).unwrap(), "half a gar");
    }

    #[test]
    fn only_the_apps_own_page_reaches_the_garden() {
        assert!(own_page(&headers(&[("sec-fetch-site", "same-origin")])));
        assert!(!own_page(&headers(&[("sec-fetch-site", "cross-site")])));
        assert!(!own_page(&headers(&[("origin", "https://elsewhere.example"), ("host", "mac.tail.ts.net")])));
        assert!(known_host("mac.tail.ts.net") && known_host("127.0.0.1:8010"));
        assert!(!known_host("elsewhere.example"));
    }

    #[test]
    fn nothing_outside_the_site_is_served() {
        let site = Path::new("/site");
        assert_eq!(file_for(site, "/"), Some(site.join("index.html")));
        assert_eq!(file_for(site, "/../secret"), None);
        assert_eq!(file_for(site, "/.git/config"), None);
        assert_eq!(file_for(site, "//etc/passwd"), Some(site.join("etc/passwd")));
    }
}
