//! Diagnostic log: `hades2access.log` in the mod data directory.
//!
//! The file is truncated on the first write of each process and appended to
//! afterwards. Each line carries milliseconds since the first log call and a
//! tag for the thread it came from, because which thread code runs on is the
//! most common question when debugging an injected library. Logging must never
//! break the game, so every failure is swallowed.

use std::fs::{File, OpenOptions};
use std::io::Write;
use std::sync::{LazyLock, Mutex};
use std::time::Instant;

pub const FILE_NAME: &str = "hades2access.log";

static START: LazyLock<Instant> = LazyLock::new(Instant::now);

static FILE: LazyLock<Mutex<Option<File>>> = LazyLock::new(|| {
    let file = crate::paths::mod_data_dir().and_then(|dir| {
        OpenOptions::new()
            .create(true)
            .write(true)
            .truncate(true)
            .open(dir.join(FILE_NAME))
            .ok()
    });
    Mutex::new(file)
});

/// Writes one line to the log.
pub fn log(message: &str) {
    let elapsed = START.elapsed().as_millis();
    let line = format!("{elapsed:>8} [{}] {message}\n", thread_tag());
    if let Ok(mut guard) = FILE.lock()
        && let Some(file) = guard.as_mut()
    {
        let _ = file.write_all(line.as_bytes());
        let _ = file.flush();
    }
}

/// `main` for the process's main thread, otherwise the thread's name or id.
fn thread_tag() -> String {
    if is_main_thread() {
        return "main".to_owned();
    }
    let current = std::thread::current();
    match current.name() {
        Some(name) => name.to_owned(),
        None => format!("{:?}", current.id()),
    }
}

#[cfg(target_os = "macos")]
pub fn is_main_thread() -> bool {
    unsafe extern "C" {
        fn pthread_main_np() -> i32;
    }
    // SAFETY: pthread_main_np takes no arguments and only reads thread state.
    unsafe { pthread_main_np() == 1 }
}

/// Windows has no direct test; spike W2 records the game's main thread.
#[cfg(not(target_os = "macos"))]
pub fn is_main_thread() -> bool {
    false
}
