//! The mail in a Maildir, offered as JMAP Mail (RFC 8621), to read only (OML0101).
//!
//! It answers `Mailbox/get`, `Thread/get`, `Email/get`, and `Email/query` with the
//! filters `text`, `from`, `to`, `subject`, `header` and `inMailbox`, or several at once.
//! Nothing here writes: no mail is moved, marked as read or sent. `text` looks in
//! the subject and the sender, not in the body.

use std::collections::{BTreeMap, HashMap, HashSet};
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
    /// The first receiver: a name, and an address.
    to: (Option<String>, String),
    /// The Message-ID this mail answers, and the first one of its conversation.
    answers: Option<String>,
    first: Option<String>,
    /// The JMAP id of the folder it lies in.
    folder: String,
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

    /// Every mail, once for each folder it lies in, the newest first.
    fn copies(&self) -> io::Result<Vec<Arc<Head>>> {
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
        found.sort_by(|a, b| (-a.date, &a.id).cmp(&(-b.date, &b.id)));
        Ok(found)
    }
}

/// Every mail once, by its copy outside the trash, the newest first.
fn once(copies: &[Arc<Head>]) -> Vec<Arc<Head>> {
    let kept: HashSet<&str> = copies.iter().filter(|head| !head.aside).map(|head| &*head.id).collect();
    let mut seen = HashSet::new();
    copies
        .iter()
        .filter(|head| !(head.aside && kept.contains(&*head.id)) && seen.insert(&head.id))
        .cloned()
        .collect()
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
        id: jmap_id('m', message_id),
        message_id: message_id.to_string(),
        subject: message.subject().unwrap_or_default().to_string(),
        name: from.as_ref().and_then(|from| from.name()).map(str::to_string),
        email: from.as_ref().and_then(|from| from.address()).unwrap_or_default().to_string(),
        to: message.to().and_then(|list| list.first()).map_or((None, String::new()), |to| {
            (to.name().map(str::to_string), to.address().unwrap_or_default().to_string())
        }),
        answers: message
            .in_reply_to()
            .and_then(|ids| ids.first().map(|id| id.to_string()))
            .or_else(|| message.references().and_then(|ids| ids.last().map(|id| id.to_string()))),
        first: message.references().and_then(|ids| ids.first().map(|id| id.to_string())),
        folder: jmap_id('f', &folder_of(root, path)),
        date: message.date().map_or_else(arrived, |date| date.to_timestamp()),
        aside: is_aside(root, path),
        path: path.to_path_buf(),
    }))
}

/// The folder a mail lies in, as a path below the Maildir: `work/INBOX`. The Maildir
/// itself is empty.
fn folder_of(root: &Path, mail: &Path) -> String {
    let folder = mail.parent().and_then(Path::parent).unwrap_or(root);
    folder.strip_prefix(root).unwrap_or(folder).to_string_lossy().into_owned()
}

/// A JMAP id may hold only a few characters, so a Message-ID or a path cannot be one.
fn jmap_id(kind: char, text: &str) -> String {
    let mut hasher = DefaultHasher::new();
    text.hash(&mut hasher);
    format!("{kind}{:016x}", hasher.finish())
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
                    "Mailbox/get" => mailboxes(mail, args),
                    "Thread/get" => threads(mail, args),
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
    mail.copies().map_err(|problem| {
        eprintln!("mail: {problem}");
        error("serverFail", "the mail could not be read")
    })
}

/// What a folder's own name says it is for.
fn role(name: &str) -> Value {
    let name = name.to_lowercase();
    let is = |words: &[&str]| words.iter().any(|word| name.contains(word));
    match name.as_str() {
        "" | "inbox" => json!("inbox"),
        "archive" | "archiv" => json!("archive"),
        _ if is(&["trash", "deleted", "papierkorb"]) => json!("trash"),
        _ if is(&["junk", "spam"]) => json!("junk"),
        _ if is(&["draft", "entwürfe"]) => json!("drafts"),
        _ if is(&["sent", "gesendet"]) => json!("sent"),
        _ => Value::Null,
    }
}

/// Every folder, and the folders around them. An account's folder is one of those.
fn mailboxes(mail: &Maildir, args: &Value) -> Result<Value, Value> {
    if !args["ids"].is_null() {
        return Err(error("invalidArguments", "only all mailboxes at once"));
    }
    let mut folders: BTreeMap<String, HashSet<&str>> = BTreeMap::new();
    let copies = read(mail)?;
    for head in &copies {
        let path = folder_of(&mail.root, &head.path);
        for (slash, _) in path.match_indices('/') {
            folders.entry(path[..slash].to_string()).or_default();
        }
        folders.entry(path).or_default().insert(&head.id);
    }
    let list: Vec<Value> = folders
        .iter()
        .map(|(path, mails)| {
            let (parent, name) = path.rsplit_once('/').map_or((None, path.as_str()), |(up, name)| (Some(up), name));
            json!({
                "id": jmap_id('f', path),
                "name": if path.is_empty() { "Inbox" } else { name },
                "parentId": parent.map(|parent| jmap_id('f', parent)),
                "role": role(name),
                "sortOrder": 0,
                "totalEmails": mails.len()
            })
        })
        .collect();
    Ok(json!({ "accountId": ACCOUNT_ID, "state": "1", "list": list, "notFound": [] }))
}

/// The conversation each of these mails belongs to, by JMAP id. It is followed up from
/// answer to answer as far as the mails are here, and then named by the first mail of all.
fn thread_ids<'a>(all: &'a [Arc<Head>], of: impl Iterator<Item = &'a Arc<Head>>) -> Vec<String> {
    let by_id: HashMap<&str, &Arc<Head>> = all.iter().map(|head| (&*head.message_id, head)).collect();
    of.map(|head| {
        let mut top = head;
        let mut seen = HashSet::from([&*head.message_id]);
        while let Some(above) = top.answers.as_deref().and_then(|id| by_id.get(id)) {
            // Two mails can claim to answer each other.
            if !seen.insert(&above.message_id) {
                break;
            }
            top = above;
        }
        let first = top.first.as_ref().or(top.answers.as_ref()).unwrap_or(&top.message_id);
        jmap_id('t', first)
    })
    .collect()
}

/// The mails of a conversation, the oldest first.
fn threads(mail: &Maildir, args: &Value) -> Result<Value, Value> {
    let wanted = wanted_ids(args)?;
    let all = once(&read(mail)?);
    let threads = thread_ids(&all, all.iter());
    let (mut list, mut not_found) = (Vec::new(), Vec::new());
    for id in wanted {
        let mails: Vec<&str> =
            all.iter().zip(&threads).rev().filter(|(_, thread)| *id == ***thread).map(|(head, _)| &*head.id).collect();
        if mails.is_empty() {
            not_found.push(id.clone());
        } else {
            list.push(json!({ "id": id, "emailIds": mails }));
        }
    }
    Ok(json!({ "accountId": ACCOUNT_ID, "state": "1", "list": list, "notFound": not_found }))
}

fn wanted_ids(args: &Value) -> Result<&Vec<Value>, Value> {
    let ids = args["ids"].as_array().ok_or_else(|| error("invalidArguments", "ids must be a list"))?;
    if ids.len() > MAX_GET {
        return Err(error("requestTooLarge", "too many ids"));
    }
    Ok(ids)
}

enum Wanted {
    Any,
    Words(Vec<String>),
    From(String),
    To(String),
    Subject(String),
    MessageId(String),
    Folder(String),
    All(Vec<Wanted>),
}

impl Wanted {
    fn fits(&self, head: &Head) -> bool {
        let person = |(name, email): (Option<&str>, &str)| format!("{} {email}", name.unwrap_or_default()).to_lowercase();
        let from = || person((head.name.as_deref(), &head.email));
        match self {
            Wanted::Any => true,
            Wanted::Words(words) => {
                let text = format!("{} {}", head.subject.to_lowercase(), from());
                words.iter().all(|word| text.contains(word))
            }
            Wanted::From(text) => from().contains(text),
            Wanted::To(text) => person((head.to.0.as_deref(), &head.to.1)).contains(text),
            Wanted::Subject(text) => head.subject.to_lowercase().contains(text),
            Wanted::MessageId(id) => head.message_id == *id,
            Wanted::Folder(folder) => head.folder == *folder,
            Wanted::All(all) => all.iter().all(|one| one.fits(head)),
        }
    }

    /// Whether it may find mails in the trash: only by their very id, or in that folder.
    fn looks_aside(&self) -> bool {
        match self {
            Wanted::MessageId(_) | Wanted::Folder(_) => true,
            Wanted::All(all) => all.iter().any(Wanted::looks_aside),
            _ => false,
        }
    }
}

fn filter(value: &Value) -> Result<Wanted, Value> {
    let unsupported =
        || error("unsupportedFilter", "only text, from, to, subject, inMailbox, header with Message-ID, or AND of these");
    let Some(conditions) = value.as_object() else {
        return if value.is_null() { Ok(Wanted::Any) } else { Err(unsupported()) };
    };
    if let Some(operator) = conditions.get("operator") {
        let all = conditions.get("conditions").and_then(Value::as_array).filter(|_| operator == "AND" && conditions.len() == 2);
        return Ok(Wanted::All(all.ok_or_else(unsupported)?.iter().map(filter).collect::<Result<_, _>>()?));
    }
    // Several conditions in one filter must all fit.
    let one = |(name, value): (&String, &Value)| match (name.as_str(), value) {
        ("text", Value::String(text)) => {
            Ok(Wanted::Words(text.to_lowercase().split_whitespace().map(str::to_string).collect()))
        }
        ("from", Value::String(text)) => Ok(Wanted::From(text.to_lowercase())),
        ("to", Value::String(text)) => Ok(Wanted::To(text.to_lowercase())),
        ("subject", Value::String(text)) => Ok(Wanted::Subject(text.to_lowercase())),
        ("inMailbox", Value::String(folder)) => Ok(Wanted::Folder(folder.clone())),
        ("header", Value::Array(header)) => match &header[..] {
            [Value::String(field), Value::String(id)] if field.eq_ignore_ascii_case("message-id") => {
                Ok(Wanted::MessageId(id.trim_matches(['<', '>']).to_string()))
            }
            _ => Err(unsupported()),
        },
        _ => Err(unsupported()),
    };
    Ok(Wanted::All(conditions.iter().map(one).collect::<Result<_, _>>()?))
}

fn query(mail: &Maildir, args: &Value) -> Result<Value, Value> {
    let wanted = filter(&args["filter"])?;
    let limit = args["limit"].as_u64().map_or(MAX_GET, |limit| (limit as usize).min(MAX_GET));
    let position = args["position"].as_u64().unwrap_or(0) as usize;
    let mut mails = read(mail)?;
    // A mail in several folders is in each of them, so it is counted once only after this.
    mails.retain(|head| (!head.aside || wanted.looks_aside()) && wanted.fits(head));
    let ids: Vec<String> = once(&mails).iter().skip(position).take(limit).map(|head| head.id.clone()).collect();
    Ok(json!({
        "accountId": ACCOUNT_ID, "queryState": "1", "canCalculateChanges": false, "position": position,
        "limit": limit, "ids": ids
    }))
}

fn get(mail: &Maildir, args: &Value) -> Result<Value, Value> {
    let ids = wanted_ids(args)?;
    let with_words = args["fetchTextBodyValues"] == true;
    let max = args["maxBodyValueBytes"].as_u64().unwrap_or(0) as usize;
    let copies = read(mail)?;
    let all = once(&copies);
    let found: Vec<&Arc<Head>> = ids.iter().filter_map(|id| all.iter().find(|head| *id == *head.id)).collect();
    let threads = thread_ids(&all, found.iter().copied());
    let (mut list, mut not_found) = (Vec::new(), Vec::new());
    for (head, thread) in found.iter().zip(threads) {
        let folders: Map<String, Value> =
            copies.iter().filter(|copy| copy.id == head.id).map(|copy| (copy.folder.clone(), json!(true))).collect();
        let mut out = email(head, with_words, max)?;
        out.insert("threadId".into(), json!(thread));
        out.insert("mailboxIds".into(), Value::Object(folders));
        list.push(Value::Object(out));
    }
    not_found.extend(ids.iter().filter(|id| !found.iter().any(|head| **id == *head.id)).cloned());
    Ok(json!({ "accountId": ACCOUNT_ID, "state": "1", "list": list, "notFound": not_found }))
}

fn email(head: &Head, with_words: bool, max: usize) -> Result<Map<String, Value>, Value> {
    let mut out = Map::new();
    out.insert("id".into(), json!(head.id));
    out.insert("messageId".into(), json!([head.message_id]));
    out.insert("subject".into(), json!(head.subject));
    out.insert("from".into(), json!([{ "name": head.name, "email": head.email }]));
    out.insert("to".into(), json!([{ "name": head.to.0, "email": head.to.1 }]));
    out.insert("inReplyTo".into(), json!(head.answers.as_ref().map(|id| [id])));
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
    Ok(out)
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
            let args = json!({ "ids": [jmap_id('m', id)], "fetchTextBodyValues": true });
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
        let args = json!({ "ids": [jmap_id('m', "tea@x.example")], "fetchTextBodyValues": true, "maxBodyValueBytes": 2 });
        let value = call(&mail, "Email/get", args)[1]["list"][0]["bodyValues"]["1"].clone();
        assert_eq!((&value["value"], &value["isTruncated"]), (&json!("K"), &json!(true)));
    }

    const THANKS: &str = "Message-ID: <thanks@me.example>\nIn-Reply-To: <tea@x.example>\nReferences: <first@x.example> <tea@x.example>\nFrom: me@me.example\nTo: Joerg <j@x.example>\nSubject: Re: Tee\nDate: Wed, 23 Dec 2026 10:00:00 +0000\n\nThank you\n";

    #[test]
    fn folders_have_a_role_and_the_account_around_them() {
        let mail = maildir("folders", &[("work/INBOX/cur/1", TEA), ("work/INBOX/cur/2", LAMP), ("work/Sent/cur/3", THANKS)]);
        let list = call(&mail, "Mailbox/get", json!({ "ids": null }))[1]["list"].clone();
        let said: Vec<_> =
            list.as_array().unwrap().iter().map(|one| (one["name"].clone(), one["role"].clone(), one["totalEmails"].clone())).collect();
        assert_eq!(
            said,
            [
                (json!("work"), Value::Null, json!(0)),
                (json!("INBOX"), json!("inbox"), json!(2)),
                (json!("Sent"), json!("sent"), json!(1))
            ]
        );
        assert_eq!(list[1]["parentId"], list[0]["id"]);
        assert_eq!(subjects(&mail, json!({ "inMailbox": list[1]["id"] })), ["Your lamp", "Grüner Tee"]);
        let older = json!({ "filter": { "inMailbox": list[1]["id"] }, "position": 1, "limit": 5 });
        assert_eq!(call(&mail, "Email/query", older)[1]["ids"], json!([jmap_id('m', "tea@x.example")]));
    }

    #[test]
    fn a_mail_in_two_folders_is_in_both() {
        let mail = maildir("both", &[("INBOX/cur/1", TEA), ("Trash/cur/2", TEA)]);
        for folder in ["INBOX", "Trash"] {
            assert_eq!(subjects(&mail, json!({ "inMailbox": jmap_id('f', folder) })), ["Grüner Tee"]);
        }
        let got = call(&mail, "Email/get", json!({ "ids": [jmap_id('m', "tea@x.example")] }));
        assert_eq!(got[1]["list"][0]["mailboxIds"].as_object().unwrap().len(), 2);
        assert_eq!(subjects(&mail, json!({ "text": "tee" })), ["Grüner Tee"]);
    }

    #[test]
    fn a_conversation_holds_the_mail_and_its_answers_oldest_first() {
        // This one names only the mail it answers, and two claim to answer each other.
        let again = "Message-ID: <again@x.example>\nIn-Reply-To: <thanks@me.example>\nDate: Thu, 24 Dec 2026 10:00:00 +0000\n\nMore\n";
        let odd = "Message-ID: <odd@x.example>\nIn-Reply-To: <even@x.example>\n\n";
        let even = "Message-ID: <even@x.example>\nIn-Reply-To: <odd@x.example>\n\n";
        let mail = maildir(
            "thread",
            &[("I/cur/1", TEA), ("I/cur/2", LAMP), ("S/cur/3", THANKS), ("I/cur/4", again), ("I/cur/5", odd), ("I/cur/6", even)],
        );
        let ids: Vec<String> =
            ["tea@x.example", "thanks@me.example", "again@x.example"].iter().map(|id| jmap_id('m', id)).collect();
        let got = call(&mail, "Email/get", json!({ "ids": [ids[2]] }))[1]["list"][0].clone();
        assert_eq!(got["inReplyTo"], json!(["thanks@me.example"]));
        let thread = call(&mail, "Thread/get", json!({ "ids": [got["threadId"]] }))[1]["list"][0].clone();
        assert_eq!(thread["emailIds"], json!(ids));
    }

    #[test]
    fn several_conditions_must_all_fit() {
        let mail = maildir("all", &[("I/cur/1", TEA), ("I/cur/2", LAMP), ("S/cur/3", THANKS), ("Trash/cur/4", LAMP)]);
        assert_eq!(subjects(&mail, json!({ "from": "X.example" })), ["Your lamp", "Grüner Tee"]);
        assert_eq!(subjects(&mail, json!({ "to": "joerg" })), ["Re: Tee"]);
        let both = json!({ "operator": "AND", "conditions": [{ "from": "x.example" }, { "subject": "grüner tee" }] });
        assert_eq!(subjects(&mail, both), ["Grüner Tee"]);
        assert_eq!(subjects(&mail, json!({ "from": "x.example", "text": "lamp" })), ["Your lamp"]);
        let either = json!({ "filter": { "operator": "OR", "conditions": [{ "from": "x" }] } });
        assert_eq!(call(&mail, "Email/query", either)[1]["type"], "unsupportedFilter");
    }
}
