//! The JMAP side of tasks: how a stored task looks as JSON, and which
//! properties a client may set, with the checks that go with them.

use crate::store::{Task, PROGRESS_VALUES};
use serde_json::{json, Map, Value};

/// A task with nothing set yet: what a create starts from.
pub fn blank() -> Task {
    Task {
        id: String::new(),
        title: String::new(),
        description: String::new(),
        progress: "needs-action".to_string(),
        percent_complete: None,
        due: None,
        list: String::new(),
        uid: String::new(),
        updated: String::new(),
    }
}

/// A stored task as a JMAP object. Optional properties are left out when unset.
pub fn to_json(task: &Task) -> Value {
    let mut object = Map::new();
    object.insert("id".into(), json!(task.id));
    object.insert("title".into(), json!(task.title));
    object.insert("description".into(), json!(task.description));
    object.insert("progress".into(), json!(task.progress));
    if let Some(percent) = task.percent_complete {
        object.insert("percentComplete".into(), json!(percent));
    }
    if let Some(due) = &task.due {
        object.insert("due".into(), json!(due));
    }
    object.insert("uid".into(), json!(task.uid));
    let mut lists = Map::new();
    lists.insert(task.list.clone(), json!(true));
    object.insert("taskListIds".into(), Value::Object(lists));
    object.insert("updated".into(), json!(task.updated));
    Value::Object(object)
}

/// Apply the properties in `patch` to `task`. Returns the names that were
/// refused (unknown, or a bad value) when any were.
pub fn apply_patch(task: &mut Task, patch: &Map<String, Value>) -> Result<(), Vec<String>> {
    let mut refused = Vec::new();
    for (name, value) in patch {
        let accepted = match name.as_str() {
            "title" => match value.as_str() {
                Some(title) if !title.trim().is_empty() => {
                    task.title = title.to_string();
                    true
                }
                _ => false,
            },
            "description" => match value.as_str() {
                Some(text) => {
                    task.description = text.to_string();
                    true
                }
                None => false,
            },
            "progress" => match value.as_str() {
                Some(progress) if PROGRESS_VALUES.contains(&progress) => {
                    task.progress = progress.to_string();
                    true
                }
                _ => false,
            },
            "percentComplete" => {
                if value.is_null() {
                    task.percent_complete = None;
                    true
                } else {
                    match value.as_i64() {
                        Some(percent) if (0..=100).contains(&percent) => {
                            task.percent_complete = Some(percent as i32);
                            true
                        }
                        _ => false,
                    }
                }
            }
            "due" => {
                if value.is_null() {
                    task.due = None;
                    true
                } else {
                    match value.as_str() {
                        Some(due) if is_local_date_time(due) => {
                            task.due = Some(due.to_string());
                            true
                        }
                        _ => false,
                    }
                }
            }
            _ => false,
        };
        if !accepted {
            refused.push(name.clone());
        }
    }
    if refused.is_empty() {
        Ok(())
    } else {
        Err(refused)
    }
}

/// Whether `text` is a JMAP `LocalDateTime`, as kernoid asks of `due`.
fn is_local_date_time(text: &str) -> bool {
    let shape = "0000-00-00T00:00:00";
    text.len() == shape.len()
        && !text.starts_with("0000")
        && text.bytes().zip(shape.bytes()).all(|(found, wanted)| match wanted {
            b'0' => found.is_ascii_digit(),
            _ => found == wanted,
        })
}

/// The JMAP error for a set that was refused.
pub fn invalid_properties(properties: Vec<String>) -> Value {
    json!({ "type": "invalidProperties", "properties": properties })
}
