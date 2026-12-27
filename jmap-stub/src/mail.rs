//! The mail in a Maildir, offered as JMAP Mail (RFC 8621), to read only (OML0101).
//!
//! It answers `Email/query` with the filters `text` and `header`, and `Email/get`.
//! Nothing here writes: no mail is moved, marked as read or sent. `text` looks in
//! the subject and the sender, not in the body.

use std::collections::{HashMap, HashSet};
use std::fs;
use std::hash::{DefaultHasher, Hash, Hasher};
use std::io::{self, BufRead, BufReader, Read};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};

use mail_parser::{DateTime, MessageParser};
use serde_json::{json, Map, Value};

pub const CAPABILITY: &str = "urn:ietf:params:jmap:mail";
const CORE: &str = "urn:ietf:params:jmap:core";
const ACCOUNT_ID: &str = "maildir";
/// How many mails one call may get.
const MAX_GET: usize = 100;
/// A header longer than this is cut.
const MAX_HEAD: u64 = 256 * 1024;
/// A mail longer than this is read as far as this.
const MAX_MAIL: u64 = 50 * 1024 * 1024;

pub struct Maildir {
    root: PathBuf,
    /// The headers read so far, by file. A mail never changes; its file's name does.
    heads: Mutex<HashMap<PathBuf, Option<Arc<Head>>>>,
}

/// What a mail's headers say.
struct Head {
    /// The JMAP id, made from the Message-ID, so it stays when the mail is moved.
    id: String,
    message_id: String,
    subject: String,
    name: Option<String>,
    email: String,
    /// Seconds since 1970.
    date: i64,
    /// In the trash or among the spam: a link still finds it, a search does not.
    aside: bool,
    path: PathBuf,
}

impl Maildir {
    pub fn new(root: PathBuf) -> Self {
        Maildir { root, heads: Mutex::new(HashMap::new()) }
    }

    /// Every mail once, the newest first.
    fn all(&self) -> io::Result<Vec<Arc<Head>>> {
        let mut files = Vec::new();
        mail_files(&self.root, &mut files)?;
        let mut heads = self.heads.lock().unwrap_or_else(|poisoned| poisoned.into_inner());
        let there: HashSet<&PathBuf> = files.iter().collect();
        heads.retain(|path, _| there.contains(path));
        let mut found: Vec<Arc<Head>> = Vec::new();
        for path in &files {
            let head = match heads.get(path) {
                Some(head) => head.clone(),
                None => match read_head(&self.root, path) {
                    Ok(head) => {
                        let head = head.map(Arc::new);
                        heads.insert(path.clone(), head.clone());
                        head
                    }
                    // `mbsync` may just have renamed it; the next question finds it again.
                    Err(_) => None,
                },
            };
            found.extend(head);
        }
        // A mail in several folders counts once, by its copy outside the trash.
        found.sort_by(|a, b| (a.aside, -a.date, &a.id).cmp(&(b.aside, -b.date, &b.id)));
        let mut seen = HashSet::new();
        found.retain(|head| seen.insert(head.id.clone()));
        found.sort_by(|a, b| (-a.date, &a.id).cmp(&(-b.date, &b.id)));
        Ok(found)
    }
}

/// The mails in every `cur` and `new` folder. Links to elsewhere are not followed.
fn mail_files(folder: &Path, files: &mut Vec<PathBuf>) -> io::Result<()> {
    for entry in fs::read_dir(folder)? {
        let entry = entry?;
        if !entry.file_type()?.is_dir() {
            continue;
        }
        let name = entry.file_name();
        if name == "cur" || name == "new" {
            for mail in fs::read_dir(entry.path())? {
                let mail = mail?;
                if mail.file_type()?.is_file() && !mail.file_name().to_string_lossy().starts_with('.') {
                    files.push(mail.path());
                }
            }
        } else if name != "tmp" {
            mail_files(&entry.path(), files)?;
        }
    }
    Ok(())
}

fn is_aside(root: &Path, path: &Path) -> bool {
    path.strip_prefix(root).unwrap_or(path).parent().is_some_and(|folder| {
        let folder = folder.to_string_lossy().to_lowercase();
        ["trash", "junk", "spam", "deleted", "papierkorb"].iter().any(|word| folder.contains(word))
    })
}

/// The headers of one mail. A mail without a Message-ID cannot be linked to, so it is left out.
fn read_head(root: &Path, path: &Path) -> io::Result<Option<Head>> {
    let file = fs::File::open(path)?;
    let changed = file.metadata()?.modified()?;
    let mut reader = BufReader::new(file.take(MAX_HEAD));
    let mut raw = Vec::new();
    loop {
        let start = raw.len();
        let read = reader.read_until(b'\n', &mut raw)?;
        if read == 0 || matches!(&raw[start..], b"\n" | b"\r\n") {
            break;
        }
    }
    let Some(message) = MessageParser::default().parse_headers(&raw) else { return Ok(None) };
    let Some(message_id) = message.message_id().filter(|id| !id.is_empty()) else { return Ok(None) };
    let from = message.from().and_then(|list| list.first());
    let arrived = || changed.duration_since(std::time::UNIX_EPOCH).map_or(0, |time| time.as_secs() as i64);
    Ok(Some(Head {
        id: jmap_id(message_id),
        message_id: message_id.to_string(),
        subject: message.subject().unwrap_or_default().to_string(),
        name: from.as_ref().and_then(|from| from.name()).map(str::to_string),
        email: from.as_ref().and_then(|from| from.address()).unwrap_or_default().to_string(),
        date: message.date().map_or_else(arrived, |date| date.to_timestamp()),
        aside: is_aside(root, path),
        path: path.to_path_buf(),
    }))
}

/// A JMAP id may hold only a few characters, so the Message-ID itself cannot be one.
fn jmap_id(message_id: &str) -> String {
    let mut hasher = DefaultHasher::new();
    message_id.hash(&mut hasher);
    format!("m{:016x}", hasher.finish())
}

/// The words of a mail. One written only in HTML is turned into plain text.
fn words(path: &Path) -> io::Result<String> {
    let mut raw = Vec::new();
    fs::File::open(path)?.take(MAX_MAIL).read_to_end(&mut raw)?;
    let message = MessageParser::default().parse(&raw);
    let text = message.as_ref().and_then(|message| message.body_text(0));
    Ok(text.unwrap_or_default().replace("\r\n", "\n"))
}

/// The session, as a device asks for it first. `apiUrl` is on this same server.
pub fn session() -> Value {
    json!({
        "capabilities": { CORE: { "maxObjectsInGet": MAX_GET, "maxObjectsInSet": 0 }, CAPABILITY: {} },
        "accounts": {
            ACCOUNT_ID: {
                "name": "Maildir",
                "isPersonal": true,
                "isReadOnly": true,
                "accountCapabilities": { CAPABILITY: {} }
            }
        },
        "primaryAccounts": { CAPABILITY: ACCOUNT_ID },
        "username": "",
        "apiUrl": "/mail",
        "state": "1"
    })
}

fn error(kind: &str, description: impl Into<String>) -> Value {
    json!({ "type": kind, "description": description.into() })
}

/// The answer to one JMAP request.
pub fn answer(mail: &Maildir, request: &Value) -> Value {
    let calls = request["methodCalls"].as_array().map(Vec::as_slice).unwrap_or_default();
    let responses: Vec<Value> = calls
        .iter()
        .map(|call| {
            let name = call[0].as_str().unwrap_or_default();
            let args = &call[1];
            let result = if args["accountId"] != ACCOUNT_ID {
                Err(error("accountNotFound", "unknown accountId"))
            } else {
                match name {
                    "Email/query" => query(mail, args),
                    "Email/get" => get(mail, args),
                    _ => Err(error("unknownMethod", name)),
                }
            };
            match result {
                Ok(value) => json!([name, value, call[2]]),
                Err(value) => json!(["error", value, call[2]]),
            }
        })
        .collect();
    json!({ "methodResponses": responses, "sessionState": "1" })
}

fn read(mail: &Maildir) -> Result<Vec<Arc<Head>>, Value> {
    // The reason goes to the log; it could name folders.
    mail.all().map_err(|problem| {
        eprintln!("mail: {problem}");
        error("serverFail", "the mail could not be read")
    })
}

enum Wanted {
    Any,
    Words(Vec<String>),
    MessageId(String),
}

fn filter(value: &Value) -> Result<Wanted, Value> {
    let unsupported = || error("unsupportedFilter", "only text, or header with Message-ID");
    let Some(conditions) = value.as_object() else {
        return if value.is_null() { Ok(Wanted::Any) } else { Err(unsupported()) };
    };
    match conditions.iter().collect::<Vec<_>>()[..] {
        [] => Ok(Wanted::Any),
        [(name, Value::String(text))] if name == "text" => {
            Ok(Wanted::Words(text.to_lowercase().split_whitespace().map(str::to_string).collect()))
        }
        [(name, Value::Array(header))] if name == "header" => match &header[..] {
            [Value::String(field), Value::String(id)] if field.eq_ignore_ascii_case("message-id") => {
                Ok(Wanted::MessageId(id.trim_matches(['<', '>']).to_string()))
            }
            _ => Err(unsupported()),
        },
        _ => Err(unsupported()),
    }
}

fn query(mail: &Maildir, args: &Value) -> Result<Value, Value> {
    let wanted = filter(&args["filter"])?;
    let limit = args["limit"].as_u64().map_or(MAX_GET, |limit| (limit as usize).min(MAX_GET));
    let ids: Vec<String> = read(mail)?
        .iter()
        .filter(|head| match &wanted {
            Wanted::Any => !head.aside,
            Wanted::Words(words) => {
                let text = format!("{} {} {}", head.subject, head.name.as_deref().unwrap_or_default(), head.email);
                let text = text.to_lowercase();
                !head.aside && words.iter().all(|word| text.contains(word))
            }
            Wanted::MessageId(id) => head.message_id == *id,
        })
        .take(limit)
        .map(|head| head.id.clone())
        .collect();
    Ok(json!({
        "accountId": ACCOUNT_ID, "queryState": "1", "canCalculateChanges": false, "position": 0,
        "limit": limit, "ids": ids
    }))
}

fn get(mail: &Maildir, args: &Value) -> Result<Value, Value> {
    let Some(ids) = args["ids"].as_array() else {
        return Err(error("invalidArguments", "ids must be a list"));
    };
    if ids.len() > MAX_GET {
        return Err(error("requestTooLarge", "too many ids"));
    }
    let with_words = args["fetchTextBodyValues"] == true;
    let max = args["maxBodyValueBytes"].as_u64().unwrap_or(0) as usize;
    let all = read(mail)?;
    let (mut list, mut not_found) = (Vec::new(), Vec::new());
    for id in ids {
        match all.iter().find(|head| *id == *head.id) {
            Some(head) => list.push(email(head, with_words, max)?),
            None => not_found.push(id.clone()),
        }
    }
    Ok(json!({ "accountId": ACCOUNT_ID, "state": "1", "list": list, "notFound": not_found }))
}

fn email(head: &Head, with_words: bool, max: usize) -> Result<Value, Value> {
    let mut out = Map::new();
    out.insert("id".into(), json!(head.id));
    out.insert("messageId".into(), json!([head.message_id]));
    out.insert("subject".into(), json!(head.subject));
    out.insert("from".into(), json!([{ "name": head.name, "email": head.email }]));
    out.insert("receivedAt".into(), json!(DateTime::from_timestamp(head.date).to_rfc3339()));
    if with_words {
        let mut text = words(&head.path).map_err(|problem| {
            eprintln!("mail: {problem}");
            error("serverFail", "the mail could not be read")
        })?;
        let cut = max > 0 && text.len() > max;
        if cut {
            let end = (0..=max).rev().find(|end| text.is_char_boundary(*end)).unwrap_or(0);
            text.truncate(end);
        }
        out.insert("textBody".into(), json!([{ "partId": "1", "type": "text/plain" }]));
        out.insert(
            "bodyValues".into(),
            json!({ "1": { "value": text, "isTruncated": cut, "isEncodingProblem": false } }),
        );
    }
    Ok(Value::Object(out))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn maildir(name: &str, mails: &[(&str, &str)]) -> Maildir {
        let root = std::env::temp_dir().join(format!("mail-{name}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        for (path, text) in mails {
            let path = root.join(path);
            fs::create_dir_all(path.parent().unwrap()).unwrap();
            fs::write(path, text).unwrap();
        }
        Maildir::new(root)
    }

    fn call(mail: &Maildir, method: &str, mut args: Value) -> Value {
        args["accountId"] = json!(ACCOUNT_ID);
        answer(mail, &json!({ "methodCalls": [[method, args, "0"]] }))["methodResponses"][0].clone()
    }

    fn subjects(mail: &Maildir, filter: Value) -> Vec<String> {
        let ids = call(mail, "Email/query", json!({ "filter": filter }))[1]["ids"].clone();
        let got = call(mail, "Email/get", json!({ "ids": ids }))[1]["list"].clone();
        got.as_array().unwrap().iter().map(|one| one["subject"].as_str().unwrap().to_string()).collect()
    }

    const TEA: &str = "Message-ID: <tea@x.example>\r\nFrom: =?utf-8?q?J=C3=B6rg?= <j@x.example>\r\nSubject: =?utf-8?b?R3LDvG5lciBUZWU=?=\r\nDate: Mon, 21 Dec 2026 10:00:00 +0100\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: quoted-printable\r\n\r\nK=C3=A4nnchen\r\n";
    const LAMP: &str = "Message-ID: <lamp@x.example>\nFrom: shop@x.example\nSubject: Your lamp\nDate: Tue, 22 Dec 2026 10:00:00 +0000\nContent-Type: text/html\n\n<p>It is <b>soft</b></p>\n";

    #[test]
    fn words_find_mails_by_subject_and_sender_newest_first() {
        let mail = maildir("words", &[("INBOX/cur/1:2,S", TEA), ("INBOX/new/2", LAMP), ("INBOX/tmp/3", LAMP)]);
        assert_eq!(subjects(&mail, Value::Null), ["Your lamp", "Grüner Tee"]);
        assert_eq!(subjects(&mail, json!({ "text": "TEE jörg" })), ["Grüner Tee"]);
        assert!(subjects(&mail, json!({ "text": "lamp jörg" })).is_empty());
    }

    #[test]
    fn a_mail_is_read_as_plain_text() {
        let mail = maildir("read", &[("a/cur/1", TEA), ("a/cur/2", LAMP)]);
        let read = |id: &str| {
            let args = json!({ "ids": [jmap_id(id)], "fetchTextBodyValues": true });
            call(&mail, "Email/get", args)[1]["list"][0]["bodyValues"]["1"]["value"].as_str().unwrap().trim().to_string()
        };
        assert_eq!(read("tea@x.example"), "Kännchen");
        assert_eq!(read("lamp@x.example"), "It is soft");
    }

    #[test]
    fn a_link_still_finds_a_mail_that_was_moved_or_thrown_away() {
        let mail = maildir("moved", &[("INBOX/cur/1:2,", TEA), ("Archive/cur/9", TEA)]);
        let link = json!({ "header": ["Message-ID", "tea@x.example"] });
        assert_eq!(subjects(&mail, link.clone()).len(), 1);

        fs::remove_file(mail.root.join("Archive/cur/9")).unwrap();
        fs::create_dir_all(mail.root.join("Trash/cur")).unwrap();
        fs::rename(mail.root.join("INBOX/cur/1:2,"), mail.root.join("Trash/cur/1:2,S")).unwrap();
        assert_eq!(subjects(&mail, link), ["Grüner Tee"]);
        assert!(subjects(&mail, json!({ "text": "tee" })).is_empty());
    }

    #[test]
    fn what_it_cannot_do_is_refused() {
        let mail = maildir("refused", &[("a/cur/1", TEA)]);
        assert_eq!(call(&mail, "Email/set", json!({}))[1]["type"], "unknownMethod");
        assert_eq!(call(&mail, "Email/query", json!({ "filter": { "body": "x" } }))[1]["type"], "unsupportedFilter");
        let gone = Maildir::new(PathBuf::from("/nowhere/at/all"));
        assert_eq!(call(&gone, "Email/query", json!({}))[1]["type"], "serverFail");
    }

    #[test]
    fn long_words_are_cut_between_characters() {
        let mail = maildir("cut", &[("a/cur/1", TEA)]);
        let args = json!({ "ids": [jmap_id("tea@x.example")], "fetchTextBodyValues": true, "maxBodyValueBytes": 2 });
        let value = call(&mail, "Email/get", args)[1]["list"][0]["bodyValues"]["1"].clone();
        assert_eq!((&value["value"], &value["isTruncated"]), (&json!("K"), &json!(true)));
    }
}
