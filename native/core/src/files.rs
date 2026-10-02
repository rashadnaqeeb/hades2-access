//! Files for the Lua mod, whose sandbox has no `io`.
//!
//! - Installed files: read-only, below the folders in [`INSTALLED_ROOTS`] of
//!   the install directory (the Lua host and module, string tables). Paths
//!   are relative with `/` separators and may not leave their folder.
//! - Data files: read and written by plain name (no folders) in the mod
//!   data directory, beside the game's saves and the mod's log, with the
//!   `hades2access-` prefix added. Writes go to a temporary file renamed over
//!   the old one, so a crash mid-write leaves the old file whole.
//!
//! The game's own content folder ([`game_content_dir`]) is read by the core
//! itself (see `gametext`), never handed to Lua.

use std::path::{Path, PathBuf};

use hades2access_common::{hash, paths};

/// The installed folders Lua may read.
pub const INSTALLED_ROOTS: &[&str] = &["lua", "locale"];
const DATA_PREFIX: &str = "hades2access-";

/// The full path of an installed file, if `relative` is a safe path below
/// one of the readable folders.
fn installed_path(relative: &str) -> Option<PathBuf> {
    let mut parts = relative.split('/');
    let root = parts.next()?;
    if !INSTALLED_ROOTS.contains(&root) {
        return None;
    }
    let mut path = paths::mod_install_dir()?.join(root);
    for part in parts {
        if part.is_empty() || part == "." || part == ".." || part.contains('\\') || part.contains(':') {
            return None;
        }
        path.push(part);
    }
    Some(path)
}

pub fn read_installed(relative: &str) -> Result<String, String> {
    let path = installed_path(relative).ok_or_else(|| format!("not a readable mod path: {relative}"))?;
    std::fs::read_to_string(&path).map_err(|e| format!("{relative}: {e}"))
}

/// The files below an installed folder, as sorted relative paths.
pub fn list_installed(relative: &str) -> Result<Vec<String>, String> {
    let path = installed_path(relative).ok_or_else(|| format!("not a readable mod path: {relative}"))?;
    let mut found = Vec::new();
    collect(&path, relative, &mut found);
    found.sort();
    Ok(found)
}

fn collect(dir: &Path, prefix: &str, found: &mut Vec<String>) {
    let Ok(entries) = std::fs::read_dir(dir) else { return };
    for entry in entries.flatten() {
        let name = entry.file_name().to_string_lossy().into_owned();
        if name.starts_with('.') {
            continue;
        }
        let relative = format!("{prefix}/{name}");
        match entry.file_type() {
            Ok(kind) if kind.is_dir() => collect(&entry.path(), &relative, found),
            Ok(_) => found.push(relative),
            Err(_) => {}
        }
    }
}

/// A hash of every readable installed file's path and contents, as 16 hex
/// digits: it changes when any of them changes.
pub fn installed_hash(relative: &str) -> Result<String, String> {
    let mut hash = hash::Fnv::default();
    for file in list_installed(relative)? {
        hash.update(file.as_bytes());
        if let Some(path) = installed_path(&file)
            && let Ok(bytes) = std::fs::read(path)
        {
            hash.update(&bytes);
        }
    }
    Ok(format!("{:016x}", hash.finish()))
}

/// The game's `Content` folder, found from the running executable: on
/// macOS the binary is `<bundle>/Contents/MacOS/<exe>` and the content is in
/// `<bundle>/Contents/Resources/Content`; on Windows the executable is
/// `<game>\Ship\Hades2.exe` and the content is in `<game>\Content`.
pub fn game_content_dir() -> Option<PathBuf> {
    let exe = std::env::current_exe().ok()?;
    let parent = exe.parent()?.parent()?;
    #[cfg(target_os = "macos")]
    let dir = parent.join("Resources").join("Content");
    #[cfg(not(target_os = "macos"))]
    let dir = parent.join("Content");
    dir.is_dir().then_some(dir)
}

fn data_path(name: &str) -> Option<PathBuf> {
    let plain = !name.is_empty()
        && !name.starts_with('.')
        && name.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'.' || b == b'-' || b == b'_');
    plain.then(|| paths::mod_data_dir().map(|dir| dir.join(format!("{DATA_PREFIX}{name}"))))?
}

/// A data file's text; Ok(None) if it does not exist.
pub fn read_data(name: &str) -> Result<Option<String>, String> {
    let path = data_path(name).ok_or_else(|| format!("not a data file name: {name}"))?;
    match std::fs::read_to_string(&path) {
        Ok(text) => Ok(Some(text)),
        Err(err) if err.kind() == std::io::ErrorKind::NotFound => Ok(None),
        Err(err) => Err(format!("{name}: {err}")),
    }
}

pub fn write_data(name: &str, text: &str) -> Result<(), String> {
    let path = data_path(name).ok_or_else(|| format!("not a data file name: {name}"))?;
    let temporary = path.with_extension("tmp");
    std::fs::write(&temporary, text).map_err(|e| format!("{name}: {e}"))?;
    std::fs::rename(&temporary, &path).map_err(|e| format!("{name}: {e}"))
}
