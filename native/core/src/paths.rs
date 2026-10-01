//! Locations on disk the mod writes to.

use std::path::PathBuf;

/// The game's own save and log directory, where it keeps its saves and
/// `Hades II.log`. The mod's log and settings live beside them so players
/// find every file in one place. Returned only if it exists: the game
/// creates it on first launch, before any mod code matters.
pub fn game_data_dir() -> Option<PathBuf> {
    #[cfg(target_os = "macos")]
    let dir = home_dir()?.join("Library/Application Support/Supergiant Games/Hades II");
    #[cfg(not(target_os = "macos"))]
    let dir: PathBuf = return None;
    dir.is_dir().then_some(dir)
}

/// The directory for the mod's own files: the game's data directory, or the
/// user's home directory as a fallback so a log is always written somewhere.
pub fn mod_data_dir() -> Option<PathBuf> {
    game_data_dir().or_else(home_dir)
}

/// Where the mod's own files are installed: the native library, its Lua and
/// assets, and the dev server marker. Not under ~/Documents, which the game is
/// not allowed to read.
pub fn mod_install_dir() -> Option<PathBuf> {
    #[cfg(target_os = "macos")]
    return Some(home_dir()?.join("Library/Application Support/Hades2Access"));
    #[cfg(not(target_os = "macos"))]
    return None;
}

pub fn home_dir() -> Option<PathBuf> {
    std::env::var_os("HOME").map(PathBuf::from)
}
