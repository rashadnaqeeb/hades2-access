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

/// The game's main thread on Windows, which has no direct test; the entry
/// layer records it with [`set_main_thread`]. Zero until then.
#[cfg(windows)]
static MAIN_THREAD: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(0);

#[cfg(windows)]
#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetCurrentThreadId() -> u32;
}

/// Records the calling thread as the game's main thread.
#[cfg(windows)]
pub fn set_main_thread() {
    // SAFETY: GetCurrentThreadId takes no arguments.
    MAIN_THREAD.store(unsafe { GetCurrentThreadId() }, std::sync::atomic::Ordering::Relaxed);
}

#[cfg(windows)]
pub fn is_main_thread() -> bool {
    let main = MAIN_THREAD.load(std::sync::atomic::Ordering::Relaxed);
    // SAFETY: as above.
    main != 0 && main == unsafe { GetCurrentThreadId() }
}

#[cfg(not(any(target_os = "macos", windows)))]
pub fn is_main_thread() -> bool {
    false
}
