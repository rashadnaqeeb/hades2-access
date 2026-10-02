//! Diagnostic log: `hades2access.log` in the mod data directory.
//!
//! The loader owns the file: it is truncated on the first write of each
//! process and appended to afterwards. The core has its own copy of this
//! module and sends its lines to the loader through [`set_sink`], so one file
//! holds both. Each line carries milliseconds since the loader's first log
//! call and a tag for the thread it came from, because which thread code runs
//! on is the most common question when debugging an injected library.
//! Logging must never break the game, so every failure is swallowed.

use std::fs::{File, OpenOptions};
use std::io::Write;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{LazyLock, Mutex, OnceLock};
use std::time::Instant;

use crate::abi::Str;

pub const FILE_NAME: &str = "hades2access.log";

pub type Sink = unsafe extern "C" fn(tag: Str, message: Str);

static START: LazyLock<Instant> = LazyLock::new(Instant::now);
static SINK: OnceLock<Sink> = OnceLock::new();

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

/// Sends this copy's lines to another writer (the core sends them to the
/// loader).
pub fn set_sink(sink: Sink) {
    let _ = SINK.set(sink);
}

/// Writes one line to the log.
pub fn log(message: &str) {
    let tag = thread_tag();
    match SINK.get() {
        // SAFETY: the sink is the loader's writer, which copies the text.
        Some(sink) => unsafe { sink(Str::new(&tag), Str::new(message)) },
        None => write(&tag, message),
    }
}

/// Writes a line with the given thread tag. The loader's sink for the core.
pub fn write(tag: &str, message: &str) {
    let elapsed = START.elapsed().as_millis();
    let line = format!("{elapsed:>8} [{tag}] {message}\n");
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
/// layer records it with [`set_main_thread`], and the core is told it at
/// start. Zero until then.
static MAIN_THREAD: AtomicU64 = AtomicU64::new(0);

#[cfg(windows)]
#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetCurrentThreadId() -> u32;
}

/// Records the calling thread as the game's main thread.
#[cfg(windows)]
pub fn set_main_thread() {
    // SAFETY: GetCurrentThreadId takes no arguments.
    set_main_thread_id(u64::from(unsafe { GetCurrentThreadId() }));
}

/// Records the game's main thread by id (Windows; ignored on macOS).
pub fn set_main_thread_id(id: u64) {
    MAIN_THREAD.store(id, Ordering::Relaxed);
}

/// The recorded main thread id, zero if none.
pub fn main_thread_id() -> u64 {
    MAIN_THREAD.load(Ordering::Relaxed)
}

#[cfg(windows)]
pub fn is_main_thread() -> bool {
    let main = main_thread_id();
    // SAFETY: as above.
    main != 0 && main == u64::from(unsafe { GetCurrentThreadId() })
}

#[cfg(not(any(target_os = "macos", windows)))]
pub fn is_main_thread() -> bool {
    false
}
