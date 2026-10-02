//! Speech output through Prism.
//!
//! Prism (`libprism.dylib` on macOS, `prism.dll` on Windows, installed beside
//! our library) picks the best running screen reader. Screen readers that ship their own Prism backend
//! plugin are supported by placing the plugin, or a link to it, in the
//! `prism-plugins` folder of the install directory; every shared library
//! there is registered before Prism chooses. Prism is loaded at run
//! time, so a missing or broken copy disables speech instead of stopping the
//! game from launching.
//!
//! One thread, the speech thread, loads Prism and makes every call into it.
//! Screen reader interfaces may only work on the thread that set them up:
//! calling the JAWS backend from the game's main thread after setting it up
//! on another crashed the game on Windows. Callers queue lines for the
//! speech thread, which also keeps a slow screen reader from stalling the
//! game. Lines queued before Prism is ready are dropped except the latest,
//! which is spoken once it is.
//!
//! On shutdown (before the loader replaces the core) the thread shuts Prism
//! down and ends, so the next core's speech thread is the only one. Every
//! line asked for is also kept in a short history for the `/speech` route.

use std::collections::VecDeque;
use std::ffi::{CStr, CString, c_char, c_int, c_void};
use std::path::{Path, PathBuf};
use std::sync::mpsc::{self, Receiver, Sender};
use std::sync::{LazyLock, Mutex};
use std::time::Duration;

use hades2access_common::dylib::{self, Library};
use hades2access_common::{log, paths};

#[repr(C)]
struct PrismConfig {
    version: u8,
    registry: *mut c_void,
    availability_callback: *mut c_void,
    availability_userdata: *mut c_void,
    availability_poll_interval_ms: u32,
    availability_debounce_samples: u32,
    availability_backoff_max_ms: u32,
    availability_auto_power_manage: bool,
}

type ConfigInit = unsafe extern "C" fn() -> PrismConfig;
type Init = unsafe extern "C" fn(*mut PrismConfig) -> *mut c_void;
type BuilderNew = unsafe extern "C" fn() -> *mut c_void;
type BuilderAddLibrary = unsafe extern "C" fn(*mut c_void, *const c_char, c_int, *mut usize) -> c_int;
type Freeze = unsafe extern "C" fn(*mut c_void) -> *mut c_void;
type BuilderFree = unsafe extern "C" fn(*mut c_void);
type RegistryRelease = unsafe extern "C" fn(*mut c_void);
type AcquireBest = unsafe extern "C" fn(*mut c_void) -> *mut c_void;
type BackendName = unsafe extern "C" fn(*mut c_void) -> *const c_char;
type BackendInitialize = unsafe extern "C" fn(*mut c_void) -> c_int;
type BackendOutput = unsafe extern "C" fn(*mut c_void, *const c_char, bool) -> c_int;
type BackendStop = unsafe extern "C" fn(*mut c_void) -> c_int;
type Shutdown = unsafe extern "C" fn(*mut c_void);

/// `PRISM_ERROR_ALREADY_INITIALIZED`: the backend was already up, which is fine.
const PRISM_ERROR_ALREADY_INITIALIZED: c_int = 15;

/// The Prism library file in the install directory.
#[cfg(target_os = "macos")]
const PRISM_FILE: &str = "libprism.dylib";
#[cfg(not(target_os = "macos"))]
const PRISM_FILE: &str = "prism.dll";
const PLUGIN_DIR: &str = "prism-plugins";

/// Lines kept for `/speech`.
const HISTORY: usize = 500;
/// How long shutdown waits for the speech thread to end.
const SHUTDOWN_WAIT: Duration = Duration::from_secs(3);

/// A Prism backend, used only on the speech thread.
struct Backend {
    context: *mut c_void,
    handle: *mut c_void,
    output: BackendOutput,
    stop: BackendStop,
    shutdown: Shutdown,
}

enum Command {
    Speak { text: String, interrupt: bool },
    Stop,
    Shutdown(Sender<()>),
}

/// Spoken lines, oldest first, and the index of the oldest.
struct History {
    first: u64,
    lines: VecDeque<String>,
}

static HISTORY_LINES: Mutex<History> = Mutex::new(History { first: 0, lines: VecDeque::new() });

/// The queue to the speech thread. The receiver waits here until [`start`]
/// hands it to the thread, so lines spoken earlier are not lost.
struct Queue {
    sender: Sender<Command>,
    receiver: Option<Receiver<Command>>,
}

static QUEUE: LazyLock<Mutex<Queue>> = LazyLock::new(|| {
    let (sender, receiver) = mpsc::channel();
    Mutex::new(Queue { sender, receiver: Some(receiver) })
});

/// Starts the speech thread, which loads Prism from the install directory,
/// registering every backend plugin in its `prism-plugins` folder, then
/// speaks queued lines.
pub fn start() {
    let Some(dir) = paths::mod_install_dir() else {
        log::log("speech disabled: no install directory");
        return;
    };
    let (prism, plugin_dir) = (dir.join(PRISM_FILE), dir.join(PLUGIN_DIR));
    let Some(receiver) = QUEUE.lock().ok().and_then(|mut queue| queue.receiver.take()) else {
        log::log("speech already started");
        return;
    };
    let spawned = std::thread::Builder::new().name("speech".into()).spawn(move || {
        let plugins = plugins_in(&plugin_dir);
        // When loading fails the receiver is dropped here, and later lines
        // are discarded as they are queued.
        let backend = match unsafe { load(&prism, &plugins) } {
            Ok(backend) => backend,
            Err(err) => {
                log::log(&format!("speech disabled: {err}"));
                return;
            }
        };
        // Of what was queued while Prism loaded, keep the latest line, and a
        // shutdown if one came.
        let mut pending: Vec<Command> = Vec::new();
        for command in receiver.try_iter() {
            match command {
                Command::Speak { .. } => {
                    pending.retain(|c| !matches!(c, Command::Speak { .. }));
                    pending.insert(0, command);
                }
                Command::Shutdown(_) => pending.push(command),
                Command::Stop => {}
            }
        }
        for command in pending.into_iter().chain(receiver) {
            match command {
                Command::Speak { text, interrupt } => output(&backend, &text, interrupt),
                // SAFETY: a live backend handle from Prism.
                Command::Stop => unsafe {
                    (backend.stop)(backend.handle);
                },
                Command::Shutdown(done) => {
                    // SAFETY: the context Prism made; its backend goes with it.
                    unsafe { (backend.shutdown)(backend.context) };
                    log::log("speech: Prism shut down");
                    let _ = done.send(());
                    return;
                }
            }
        }
    });
    if let Err(err) = spawned {
        log::log(&format!("speech disabled: cannot start thread: {err}"));
    }
}

/// Speaks text through the screen reader. `interrupt` cuts off speech in
/// progress; otherwise the screen reader queues it.
pub fn speak(text: &str, interrupt: bool) {
    if let Ok(mut history) = HISTORY_LINES.lock() {
        if history.lines.len() == HISTORY {
            history.lines.pop_front();
            history.first += 1;
        }
        history.lines.push_back(if interrupt { format!("! {text}") } else { text.to_owned() });
    }
    send(Command::Speak { text: text.to_owned(), interrupt });
}

/// Ends the speech thread, shutting Prism down, and waits briefly for it.
pub fn shutdown() {
    let (done, wait) = mpsc::channel();
    send(Command::Shutdown(done));
    // If the thread never started or already ended, the command is dropped
    // with the channel and the wait ends at once.
    if let Err(mpsc::RecvTimeoutError::Timeout) = wait.recv_timeout(SHUTDOWN_WAIT) {
        log::log("speech: the thread did not end in time");
    }
}

/// The lines spoken from index `since` on, each as `index: text` (a leading
/// `!` marks an interrupting line), after a `cursor:` line giving the index
/// to ask from next time.
pub fn history(since: u64) -> String {
    let Ok(history) = HISTORY_LINES.lock() else { return String::new() };
    let start = since.max(history.first);
    let next = history.first + history.lines.len() as u64;
    let mut text = format!("cursor: {next}\n");
    for (offset, line) in history.lines.iter().enumerate().skip((start - history.first) as usize) {
        text.push_str(&format!("{}: {line}\n", history.first + offset as u64));
    }
    text
}

/// Silences speech in progress.
pub fn stop() {
    send(Command::Stop);
}

fn send(command: Command) {
    if let Ok(queue) = QUEUE.lock() {
        let _ = queue.sender.send(command);
    }
}

/// The shared libraries (or links to them) in the plugin folder, sorted.
fn plugins_in(dir: &Path) -> Vec<PathBuf> {
    let mut plugins: Vec<PathBuf> = std::fs::read_dir(dir)
        .map(|entries| {
            entries
                .flatten()
                .map(|entry| entry.path())
                .filter(|path| path.extension().is_some_and(|ext| ext == dylib::EXTENSION))
                .collect()
        })
        .unwrap_or_default();
    plugins.sort();
    plugins
}

fn output(backend: &Backend, text: &str, interrupt: bool) {
    let Ok(text) = CString::new(text.replace('\0', " ")) else { return };
    // SAFETY: a live backend handle and a NUL-terminated string.
    let err = unsafe { (backend.output)(backend.handle, text.as_ptr(), interrupt) };
    if err != 0 {
        log::log(&format!("speech: prism_backend_output returned {err}"));
    }
}

unsafe fn symbol<T: Copy>(library: &Library, name: &CStr) -> Result<T, String> {
    let address = library.symbol(name).ok_or_else(|| format!("{} missing from Prism", name.to_string_lossy()))?;
    // SAFETY: the caller names a Prism export whose signature is T.
    Ok(unsafe { std::mem::transmute_copy(&address) })
}

unsafe fn load(prism: &Path, plugins: &[PathBuf]) -> Result<Backend, String> {
    // SAFETY: Prism's C API, called with the signatures in prism.h 0.18.2.
    unsafe {
        let library = &Library::open(prism)?;
        let config_init: ConfigInit = symbol(library, c"prism_config_init")?;
        let init: Init = symbol(library, c"prism_init")?;
        let builder_new: BuilderNew = symbol(library, c"prism_registry_builder_new")?;
        let add_library: BuilderAddLibrary = symbol(library, c"prism_registry_builder_add_library")?;
        let freeze: Freeze = symbol(library, c"prism_registry_freeze")?;
        let builder_free: BuilderFree = symbol(library, c"prism_registry_builder_free")?;
        let release: RegistryRelease = symbol(library, c"prism_registry_release")?;
        let acquire_best: AcquireBest = symbol(library, c"prism_registry_acquire_best")?;
        let backend_name: BackendName = symbol(library, c"prism_backend_name")?;
        let initialize: BackendInitialize = symbol(library, c"prism_backend_initialize")?;
        let output: BackendOutput = symbol(library, c"prism_backend_output")?;
        let stop: BackendStop = symbol(library, c"prism_backend_stop")?;
        let shutdown: Shutdown = symbol(library, c"prism_shutdown")?;

        let builder = builder_new();
        if builder.is_null() {
            return Err("prism_registry_builder_new failed".into());
        }
        // A plugin whose reader is not installed fails to load, which leaves
        // the builder unchanged.
        for plugin in plugins.iter().filter(|p| p.exists()) {
            let Ok(c_path) = CString::new(plugin.to_string_lossy().as_bytes()) else { continue };
            let mut count = 0usize;
            let err = add_library(builder, c_path.as_ptr(), -1, &mut count);
            log::log(&format!(
                "speech: plugin {} {}",
                plugin.display(),
                if err == 0 { format!("added {count} backend(s)") } else { format!("not loaded (error {err})") }
            ));
        }
        let registry = freeze(builder);
        builder_free(builder);
        let mut config = config_init();
        config.registry = registry;
        let context = init(&mut config);
        if !registry.is_null() {
            release(registry);
        }
        if context.is_null() {
            return Err("prism_init failed".into());
        }
        // The context owns an acquired backend; plugin backends register
        // above Prism's built-in ones, so a running plugin reader wins.
        let handle = acquire_best(context);
        if handle.is_null() {
            shutdown(context);
            return Err("no speech backend available".into());
        }
        let err = initialize(handle);
        if err != 0 && err != PRISM_ERROR_ALREADY_INITIALIZED {
            shutdown(context);
            return Err(format!("prism_backend_initialize returned {err}"));
        }
        let name = backend_name(handle);
        let name = if name.is_null() { "unknown".into() } else { CStr::from_ptr(name).to_string_lossy() };
        log::log(&format!("speech ready: {name}"));
        Ok(Backend { context, handle, output, stop, shutdown })
    }
}
