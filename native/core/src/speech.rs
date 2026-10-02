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

use std::ffi::{CStr, CString, c_char, c_int, c_void};
use std::path::{Path, PathBuf};
use std::sync::mpsc::{self, Receiver, Sender};
use std::sync::{LazyLock, Mutex};

use crate::dylib::{self, Library};
use crate::log;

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

/// `PRISM_ERROR_ALREADY_INITIALIZED`: the backend was already up, which is fine.
const PRISM_ERROR_ALREADY_INITIALIZED: c_int = 15;

/// A Prism backend, used only on the speech thread.
struct Backend {
    handle: *mut c_void,
    output: BackendOutput,
    stop: BackendStop,
}

enum Command {
    Speak { text: String, interrupt: bool },
    Stop,
}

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

/// Starts the speech thread, which loads Prism, registering every backend
/// plugin in `plugin_dir`, then speaks queued lines.
pub fn start(prism: PathBuf, plugin_dir: PathBuf) {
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
        let latest = receiver.try_iter().filter(|command| matches!(command, Command::Speak { .. })).last();
        for command in latest.into_iter().chain(receiver) {
            match command {
                Command::Speak { text, interrupt } => output(&backend, &text, interrupt),
                // SAFETY: a live backend handle from Prism.
                Command::Stop => unsafe {
                    (backend.stop)(backend.handle);
                },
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
    send(Command::Speak { text: text.to_owned(), interrupt });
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
            return Err("no speech backend available".into());
        }
        let err = initialize(handle);
        if err != 0 && err != PRISM_ERROR_ALREADY_INITIALIZED {
            return Err(format!("prism_backend_initialize returned {err}"));
        }
        let name = backend_name(handle);
        let name = if name.is_null() { "unknown".into() } else { CStr::from_ptr(name).to_string_lossy() };
        log::log(&format!("speech ready: {name}"));
        Ok(Backend { handle, output, stop })
    }
}
