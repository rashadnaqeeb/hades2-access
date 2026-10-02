//! The game's text database, read from the game's own files.
//!
//! Lua in the game reaches a text entry's `DisplayName` (`GetDisplayName`)
//! but never its `Description`, so the core reads the text files itself, on
//! the player's machine: `Content/Game/Text/<lang>/*.sjson`, one folder per
//! language, named as the game's `GetLanguage({})` names it (`en`, `de`,
//! `pt-BR`, `zh-CN`). Each file holds `Texts`, a list of entries with an
//! `Id` and optionally `InheritFrom`, `DisplayName` and `Description`.
//!
//! What the game version 1.143476 files show, and how lookups follow it:
//! - Ids are unique across a language's files (if one repeats, the later
//!   file in name order wins).
//! - Other languages lack the English entries marked
//!   `OverwriteLocalization = true` (texts every language shows in English)
//!   and a few more, and some of their entries lack a field the English one
//!   has. So a language is an overlay on English: at each entry, a field
//!   comes from the language's entry if it has it, else from the English one.
//! - A field an entry lacks comes from the entry named by its
//!   `InheritFrom`, recursively (base entries such as `BaseBoon` hold empty
//!   strings, which count as present). Cycles and chains deeper than
//!   [`MAX_CHAIN`] stop the walk.
//! - A language without a folder is English alone.
//!
//! English starts loading when the core starts, and any other language the
//! first time it is asked for, each on its own thread; lookups never wait
//! for one and report [`Lookup::Loading`] until both the language and
//! English are ready. Shutdown stops and joins the loading threads.

use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, LazyLock, Mutex};
use std::thread::JoinHandle;
use std::time::Instant;

use hades2access_common::log;

use crate::{files, sjson};

/// The language every other one falls back to.
pub const FALLBACK: &str = "en";
/// The deepest `InheritFrom` chain followed; the game's go 4 deep.
const MAX_CHAIN: usize = 16;

/// One text entry's fields, as written in its file.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct Entry {
    pub display_name: Option<String>,
    pub description: Option<String>,
    pub inherit_from: Option<String>,
}

/// One language's entries, by id.
#[derive(Debug, Default)]
pub struct Table {
    entries: HashMap<String, Entry>,
    files: usize,
    /// Files that could not be read or parsed, which are skipped.
    unreadable: usize,
    millis: u128,
}

enum Slot {
    Loading,
    Ready(Arc<Table>),
    /// No folder for the language; it is English alone.
    Missing,
    Failed(String),
}

struct State {
    slots: HashMap<String, Slot>,
    threads: Vec<JoinHandle<()>>,
}

static STATE: LazyLock<Mutex<State>> =
    LazyLock::new(|| Mutex::new(State { slots: HashMap::new(), threads: Vec::new() }));
/// Set at shutdown: loading threads stop at their next file.
static STOP: AtomicBool = AtomicBool::new(false);

/// A text lookup's outcome.
#[derive(Debug, PartialEq)]
pub enum Lookup {
    /// The language or English is still loading.
    Loading,
    /// Neither the language nor English has the id.
    Unknown,
    Found { display_name: Option<String>, description: Option<String> },
}

/// Starts loading English. Called once when the core starts.
pub fn start() {
    let _ = table(FALLBACK);
}

/// Stops the loading threads and waits for them: the core is being
/// replaced, and its threads must not outlive it.
pub fn shutdown() {
    STOP.store(true, Ordering::Relaxed);
    let threads = STATE.lock().map(|mut state| std::mem::take(&mut state.threads)).unwrap_or_default();
    for thread in threads {
        let _ = thread.join();
    }
}

/// An entry's display name and description in a language, with English
/// for whatever the language lacks and inheritance resolved. Never waits:
/// a language not loaded yet starts loading and reads as loading.
pub fn lookup(lang: &str, id: &str) -> Lookup {
    let fallback = table(FALLBACK);
    let primary = if lang == FALLBACK { Status::Absent } else { table(lang) };
    let mut tables = Vec::with_capacity(2);
    for status in [&primary, &fallback] {
        match status {
            Status::Loading => return Lookup::Loading,
            Status::Ready(table) => tables.push(table.as_ref()),
            Status::Absent => {}
        }
    }
    resolve(&tables, id)
}

/// One line per language asked for: its entry and file counts and load
/// time, or that it is loading, missing or failed.
pub fn status() -> String {
    let Ok(state) = STATE.lock() else { return String::new() };
    let mut langs: Vec<&String> = state.slots.keys().collect();
    langs.sort();
    let mut text = String::new();
    for lang in langs {
        let line = match &state.slots[lang] {
            Slot::Loading => "loading".to_owned(),
            Slot::Ready(table) => describe(table),
            Slot::Missing => "no text folder; English only".to_owned(),
            Slot::Failed(err) => format!("failed: {err}"),
        };
        text.push_str(&format!("{lang}: {line}\n"));
    }
    text
}

fn describe(table: &Table) -> String {
    let mut line = format!("{} entries from {} files in {} ms", table.entries.len(), table.files, table.millis);
    if table.unreadable > 0 {
        line.push_str(&format!(", {} files unreadable", table.unreadable));
    }
    line
}

/// A language's table as far as lookups are concerned.
enum Status {
    Loading,
    Ready(Arc<Table>),
    /// No table: missing, failed, or not a language name.
    Absent,
}

/// A language's table, starting to load it the first time it is asked for.
fn table(lang: &str) -> Status {
    let Ok(mut state) = STATE.lock() else { return Status::Absent };
    match state.slots.get(lang) {
        Some(Slot::Ready(table)) => return Status::Ready(Arc::clone(table)),
        Some(Slot::Loading) => return Status::Loading,
        Some(Slot::Missing | Slot::Failed(_)) => return Status::Absent,
        None => {}
    }
    let plain = !lang.is_empty()
        && lang.len() <= 16
        && lang.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_');
    if !plain || STOP.load(Ordering::Relaxed) {
        return Status::Absent;
    }
    let Some(dir) = text_dir().map(|dir| dir.join(lang)).filter(|dir| dir.is_dir()) else {
        log::log(&format!("game text: no text folder for language {lang:?}; using English alone"));
        state.slots.insert(lang.to_owned(), Slot::Missing);
        return Status::Absent;
    };
    let name = lang.to_owned();
    let spawned = std::thread::Builder::new().name(format!("text-{lang}")).spawn(move || {
        let start = Instant::now();
        let slot = match load_folder(&dir) {
            Ok(mut table) => {
                table.millis = start.elapsed().as_millis();
                log::log(&format!("game text: {name} loaded, {}", describe(&table)));
                Slot::Ready(Arc::new(table))
            }
            Err(err) => {
                log::log(&format!("game text: {name} failed: {err}"));
                Slot::Failed(err)
            }
        };
        if let Ok(mut state) = STATE.lock() {
            state.slots.insert(name, slot);
        }
    });
    match spawned {
        Ok(thread) => {
            state.threads.push(thread);
            state.slots.insert(lang.to_owned(), Slot::Loading);
            Status::Loading
        }
        Err(err) => {
            log::log(&format!("game text: cannot start loading {lang}: {err}"));
            state.slots.insert(lang.to_owned(), Slot::Failed(err.to_string()));
            Status::Absent
        }
    }
}

fn text_dir() -> Option<PathBuf> {
    files::game_content_dir().map(|dir| dir.join("Game").join("Text"))
}

/// Reads every `.sjson` file in a language folder, in name order. A file
/// that cannot be read or parsed is logged and skipped.
fn load_folder(dir: &Path) -> Result<Table, String> {
    let mut paths: Vec<PathBuf> = std::fs::read_dir(dir)
        .map_err(|e| format!("{}: {e}", dir.display()))?
        .flatten()
        .map(|entry| entry.path())
        .filter(|path| path.extension().is_some_and(|ext| ext == "sjson"))
        .collect();
    paths.sort();
    let mut table = Table::default();
    for path in paths {
        if STOP.load(Ordering::Relaxed) {
            return Err("stopped by shutdown".into());
        }
        let parsed = std::fs::read(&path)
            .map_err(|e| e.to_string())
            .and_then(|bytes| sjson::parse(&String::from_utf8_lossy(&bytes)));
        match parsed {
            Ok(doc) => {
                add_entries(&mut table, &doc);
                table.files += 1;
            }
            Err(err) => {
                log::log(&format!("game text: skipping {}: {err}", path.display()));
                table.unreadable += 1;
            }
        }
    }
    Ok(table)
}

/// Adds a parsed file's `Texts` entries to a table.
fn add_entries(table: &mut Table, doc: &sjson::Value) {
    let Some(sjson::Value::Array(texts)) = doc.get("Texts") else { return };
    for text in texts {
        let Some(id) = text.get("Id").and_then(sjson::Value::as_str) else { continue };
        let field = |key: &str| text.get(key).and_then(sjson::Value::as_str).map(str::to_owned);
        let entry = Entry {
            display_name: field("DisplayName"),
            description: field("Description"),
            inherit_from: field("InheritFrom").filter(|parent| !parent.is_empty()),
        };
        table.entries.insert(id.to_owned(), entry);
    }
}

/// Looks an id up in tables ordered from the language to its fallback (see
/// the module comment).
fn resolve(tables: &[&Table], id: &str) -> Lookup {
    fn entries<'a>(tables: &'a [&'a Table], id: &str) -> impl Iterator<Item = &'a Entry> {
        tables.iter().filter_map(move |table| table.entries.get(id))
    }
    if entries(tables, id).next().is_none() {
        return Lookup::Unknown;
    }
    let (mut display_name, mut description) = (None, None);
    let mut seen: Vec<&str> = Vec::new();
    let mut current = id;
    while seen.len() < MAX_CHAIN {
        seen.push(current);
        let mut parent = None;
        for entry in entries(tables, current) {
            if display_name.is_none() {
                display_name.clone_from(&entry.display_name);
            }
            if description.is_none() {
                description.clone_from(&entry.description);
            }
            if parent.is_none() {
                parent = entry.inherit_from.as_deref();
            }
        }
        if display_name.is_some() && description.is_some() {
            break;
        }
        match parent {
            Some(parent) if !seen.contains(&parent) => current = parent,
            _ => break,
        }
    }
    Lookup::Found { display_name, description }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn table(text: &str) -> Table {
        let mut table = Table::default();
        add_entries(&mut table, &sjson::parse(text).unwrap());
        table
    }

    fn found(name: Option<&str>, description: Option<&str>) -> Lookup {
        Lookup::Found { display_name: name.map(str::to_owned), description: description.map(str::to_owned) }
    }

    const EN: &str = r#"{ lang = "en" Texts = [
        { Id = "BaseBoon" DisplayName = "" Description = "" }
        { Id = "BaseBoonMultiline" InheritFrom = "BaseBoon" Description = "" }
        { Id = "Boon" InheritFrom = "BaseBoonMultiline" DisplayName = "Strike" Description = "Hit {$TooltipData.X}." }
        { Id = "NameOnly" InheritFrom = "BaseBoon" DisplayName = "Named" }
        { Id = "EnglishOnly" DisplayName = "English" OverwriteLocalization = true }
        { Id = "Loop1" InheritFrom = "Loop2" }
        { Id = "Loop2" InheritFrom = "Loop1" DisplayName = "Loop" }
        { Id = "Bare" }
    ] }"#;

    const DE: &str = r#"{ lang = "de" Texts = [
        { Id = "BaseBoon" DisplayName = "" Description = "" }
        { Id = "Boon" InheritFrom = "BaseBoonMultiline" DisplayName = "Schlag" }
        { Id = "NameOnly" DisplayName = "Benannt" }
    ] }"#;

    #[test]
    fn inheritance_and_empty_bases() {
        let en = table(EN);
        assert_eq!(resolve(&[&en], "Boon"), found(Some("Strike"), Some("Hit {$TooltipData.X}.")));
        assert_eq!(resolve(&[&en], "NameOnly"), found(Some("Named"), Some("")));
        assert_eq!(resolve(&[&en], "BaseBoonMultiline"), found(Some(""), Some("")));
        assert_eq!(resolve(&[&en], "Bare"), found(None, None));
        assert_eq!(resolve(&[&en], "Nothing"), Lookup::Unknown);
    }

    #[test]
    fn cycles_stop() {
        let en = table(EN);
        assert_eq!(resolve(&[&en], "Loop1"), found(Some("Loop"), None));
    }

    #[test]
    fn language_overlays_english() {
        let (de, en) = (table(DE), table(EN));
        // The German entry lacks the description; the English one has it.
        assert_eq!(resolve(&[&de, &en], "Boon"), found(Some("Schlag"), Some("Hit {$TooltipData.X}.")));
        // Missing from German entirely.
        assert_eq!(resolve(&[&de, &en], "EnglishOnly"), found(Some("English"), None));
        // Inherits through English's chain when German omits InheritFrom.
        assert_eq!(resolve(&[&de, &en], "NameOnly"), found(Some("Benannt"), Some("")));
        assert_eq!(resolve(&[&de, &en], "Nothing"), Lookup::Unknown);
    }

    /// The game's English folder on this Mac, if installed.
    fn installed_text(lang: &str) -> Option<PathBuf> {
        let dir = hades2access_common::paths::home_dir()?.join(format!(
            "Library/Application Support/Steam/steamapps/common/Hades II/Hades II.app/Contents/Resources/Content/Game/Text/{lang}"
        ));
        dir.is_dir().then_some(dir)
    }

    #[test]
    fn installed_english() {
        let Some(dir) = installed_text("en") else {
            eprintln!("game text not installed here; skipped");
            return;
        };
        let start = Instant::now();
        let en = load_folder(&dir).unwrap();
        eprintln!("English: {} entries from {} files in {:?}", en.entries.len(), en.files, start.elapsed());
        assert_eq!(en.unreadable, 0);
        assert!(en.entries.len() > 30_000);
        let Lookup::Found { display_name: Some(name), description: Some(description) } = resolve(&[&en], "BaseBoon")
        else {
            panic!("BaseBoon")
        };
        assert!(name.is_empty() && description.is_empty());
    }

    /// Every installed language parses, and its ids are English's.
    #[test]
    #[ignore = "reads every language folder; run with --ignored"]
    fn installed_languages() {
        let Some(en) = installed_text("en").map(|dir| load_folder(&dir).unwrap()) else { return };
        for lang in ["de", "el", "es", "fr", "it", "ja", "ko", "pl", "pt-BR", "ru", "tr", "uk", "zh-CN", "zh-TW"] {
            let Some(dir) = installed_text(lang) else { continue };
            let start = Instant::now();
            let table = load_folder(&dir).unwrap();
            let missing = en.entries.keys().filter(|id| !table.entries.contains_key(*id)).count();
            let extra = table.entries.keys().filter(|id| !en.entries.contains_key(*id)).count();
            eprintln!(
                "{lang}: {} entries in {:?}, {missing} English ids missing, {extra} extra",
                table.entries.len(),
                start.elapsed()
            );
            assert_eq!(table.unreadable, 0, "{lang}");
        }
    }
}
