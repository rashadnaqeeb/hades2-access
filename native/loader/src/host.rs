//! Loading the core, forwarding the hooks to it, and replacing it.
//!
//! The core library is installed beside the loader. Each load copies it to a
//! new file in a `loaded` folder and opens that copy: the platform loaders
//! cache a library by path, so only a new path gives new code, and the
//! installed file stays free to be replaced by the next deploy. Copies are
//! never unloaded; the folder is emptied at the next launch.
//!
//! The first core is loaded on the first frame tick once the platform layer
//! is ready (Windows reads the PDB first). A reload, asked for by the dev
//! socket, happens on the main thread at the start of a frame tick, between
//! game frames: the old core is shut down, then the new one is started and
//! takes over every hook.

use std::ffi::c_void;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, AtomicPtr, AtomicU64, Ordering};
use std::sync::{Mutex, OnceLock};

use hades2access_common::abi::{self, CoreAbi, CoreApi, CoreStart, HostApi, InjectedKey, Str};
use hades2access_common::dylib::{self, Library};
use hades2access_common::{hash, log, paths};

/// What the platform layer provides.
pub struct Platform {
    /// Looks up a game symbol (see [`HostApi::symbol`]).
    pub symbol: fn(&str) -> Option<usize>,
    /// Whether the core may be loaded yet.
    pub ready: fn() -> bool,
    /// The loader's own installed file, to notice when it changed on disk.
    pub loader_file: Option<PathBuf>,
}

static PLATFORM: OnceLock<Platform> = OnceLock::new();
static HOST: OnceLock<HostApi> = OnceLock::new();
static CORE: AtomicPtr<CoreApi> = AtomicPtr::new(std::ptr::null_mut());
/// Set when the first load fails, so it is not retried every frame.
static FIRST_LOAD_DONE: AtomicBool = AtomicBool::new(false);

struct Loaded {
    /// Hash of the core file the running core was copied from.
    core_hash: u64,
    /// Copies made so far in this process.
    copies: u64,
}

static LOADED: Mutex<Loaded> = Mutex::new(Loaded { core_hash: 0, copies: 0 });
/// Hash of the loader file when the process started.
static LOADER_HASH: AtomicU64 = AtomicU64::new(0);

/// Reloads asked for by the dev socket, each answered with a report.
#[cfg(feature = "devserver")]
static RELOADS: Mutex<Vec<std::sync::mpsc::Sender<String>>> = Mutex::new(Vec::new());

/// The core library's installed file name.
#[cfg(target_os = "macos")]
const CORE_FILE: &str = "libhades2access_core.dylib";
#[cfg(windows)]
const CORE_FILE: &str = "hades2access_core.dll";
#[cfg(not(any(target_os = "macos", windows)))]
const CORE_FILE: &str = "libhades2access_core.so";
const LOADED_DIR: &str = "loaded";

/// Called once by the platform layer before any hook can fire.
pub fn init(platform: Platform) {
    std::sync::LazyLock::force(&STARTED);
    if let Some(file) = &platform.loader_file
        && let Ok(bytes) = std::fs::read(file)
    {
        LOADER_HASH.store(hash::of(&bytes), Ordering::Relaxed);
    }
    let _ = PLATFORM.set(platform);
    let _ = HOST.set(HostApi {
        abi_version: abi::ABI_VERSION,
        main_thread_id: log::main_thread_id(),
        log: host_log,
        symbol: host_symbol,
        clock: host_clock,
    });
}

static STARTED: std::sync::LazyLock<std::time::Instant> = std::sync::LazyLock::new(std::time::Instant::now);

unsafe extern "C" fn host_clock() -> f64 {
    STARTED.elapsed().as_secs_f64()
}

unsafe extern "C" fn host_log(tag: Str, message: Str) {
    // SAFETY: the core passes live text for the call.
    unsafe { log::write(tag.get(), message.get()) };
}

unsafe extern "C" fn host_symbol(name: Str) -> usize {
    // SAFETY: the core passes live text for the call.
    let name = unsafe { name.get() };
    PLATFORM.get().and_then(|platform| (platform.symbol)(name)).unwrap_or(0)
}

/// The current core, if one is running.
pub fn core() -> Option<&'static CoreApi> {
    let core = CORE.load(Ordering::Acquire);
    // SAFETY: a published core table lives as long as the process.
    unsafe { core.as_ref() }
}

/// The frame tick, on the main thread: loads the first core, makes any
/// reload that was asked for, then runs the core's frame.
pub fn frame() {
    #[cfg(feature = "devserver")]
    crate::devsocket::count_frame();
    if !FIRST_LOAD_DONE.load(Ordering::Relaxed)
        && PLATFORM.get().is_some_and(|platform| (platform.ready)())
    {
        FIRST_LOAD_DONE.store(true, Ordering::Relaxed);
        clear_old_copies();
        match load() {
            Ok(report) => log::log(report.trim_end()),
            Err(err) => log::log(&format!("core not loaded: {}", err.trim_end())),
        }
    }
    #[cfg(feature = "devserver")]
    {
        let waiting: Vec<_> = RELOADS.lock().map(|mut list| std::mem::take(&mut *list)).unwrap_or_default();
        if !waiting.is_empty() {
            let report = match load() {
                Ok(report) => report,
                Err(err) => err,
            };
            log::log(report.trim_end());
            let report = report + &loader_note();
            for reply in waiting {
                let _ = reply.send(report.clone());
            }
        }
    }
    if let Some(core) = core() {
        // SAFETY: the core's own frame function, on the main thread.
        unsafe { (core.frame)() };
    }
}

/// Asks the main thread to reload the core and waits for its report.
#[cfg(feature = "devserver")]
pub fn request_reload(timeout: std::time::Duration) -> String {
    let (reply, wait) = std::sync::mpsc::channel();
    if let Ok(mut list) = RELOADS.lock() {
        list.push(reply);
    }
    wait.recv_timeout(timeout)
        .unwrap_or_else(|_| "native: no reply; the game's main loop is not running\n".into())
}

/// A note when the loader on disk differs from the running one.
#[cfg(feature = "devserver")]
fn loader_note() -> String {
    let Some(file) = PLATFORM.get().and_then(|platform| platform.loader_file.as_ref()) else {
        return String::new();
    };
    match std::fs::read(file) {
        Ok(bytes) if hash::of(&bytes) != LOADER_HASH.load(Ordering::Relaxed) => {
            "native: the loader changed on disk; relaunch the game to use it\n".into()
        }
        _ => String::new(),
    }
}

/// Loads the installed core if it differs from the running one, shutting
/// the running one down first. Returns a one-line report, or why not.
fn load() -> Result<String, String> {
    let dir = paths::mod_install_dir().ok_or("native: no install directory\n")?;
    let source = dir.join(CORE_FILE);
    let bytes = std::fs::read(&source).map_err(|e| format!("native: cannot read {}: {e}\n", source.display()))?;
    let core_hash = hash::of(&bytes);
    let mut loaded = LOADED.lock().map_err(|_| "native: loader state poisoned\n")?;
    if core().is_some() && loaded.core_hash == core_hash {
        return Ok("native: core unchanged\n".into());
    }
    loaded.copies += 1;
    let copies_dir = dir.join(LOADED_DIR);
    let _ = std::fs::create_dir_all(&copies_dir);
    let copy = copies_dir.join(format!(
        "hades2access_core-{}-{}.{}",
        std::process::id(),
        loaded.copies,
        dylib::EXTENSION
    ));
    std::fs::write(&copy, &bytes).map_err(|e| format!("native: cannot copy the core: {e}\n"))?;
    let library = Library::open(&copy).map_err(|e| format!("native: {e}\n"))?;
    let (Some(abi_fn), Some(start_fn)) = (library.symbol(abi::CORE_ABI), library.symbol(abi::CORE_START)) else {
        return Err("native: the core library has no entry points\n".into());
    };
    // SAFETY: the core's exported entry points have these signatures.
    let (abi_fn, start_fn) = unsafe {
        (
            std::mem::transmute::<*const c_void, CoreAbi>(abi_fn),
            std::mem::transmute::<*const c_void, CoreStart>(start_fn),
        )
    };
    // SAFETY: a plain function of the core.
    let version = unsafe { abi_fn() };
    if version != abi::ABI_VERSION {
        return Err(format!(
            "native: the core is built for interface {version}, the loader for {}; relaunch the game\n",
            abi::ABI_VERSION
        ));
    }
    if let Some(old) = core() {
        CORE.store(std::ptr::null_mut(), Ordering::Release);
        // SAFETY: the old core's own shutdown, on the main thread.
        unsafe { (old.shutdown)() };
    }
    let host = HOST.get().ok_or("native: loader not initialized\n")?;
    // SAFETY: starts the core with the host table, which lives for the process.
    let api = unsafe { start_fn(host) };
    if api.is_null() {
        return Err("native: the core failed to start\n".into());
    }
    loaded.core_hash = core_hash;
    CORE.store(api.cast_mut(), Ordering::Release);
    Ok(format!("native: core loaded ({})\n", copy.file_name().unwrap_or_default().to_string_lossy()))
}

/// Deletes copies left by earlier launches. Copies in use cannot be deleted
/// on Windows, and none of this process's exist yet.
fn clear_old_copies() {
    let Some(dir) = paths::mod_install_dir().map(|dir| dir.join(LOADED_DIR)) else { return };
    if let Ok(entries) = std::fs::read_dir(&dir) {
        for entry in entries.flatten() {
            let _ = std::fs::remove_file(entry.path());
        }
    }
}

// Forwarding for the platform hooks. With no core, input passes through.

pub fn key_event(code: u16, action: u8, modifiers: u8, repeat: bool, injected: bool) -> bool {
    // SAFETY: the core's own function, called as the interface says.
    core().is_some_and(|core| unsafe { (core.key_event)(code, action, modifiers, repeat, injected) })
}

pub fn next_injected_key() -> Option<InjectedKey> {
    let core = core()?;
    let mut key = InjectedKey::default();
    // SAFETY: as above, with a writable key.
    unsafe { (core.next_injected_key)(&mut key) }.then_some(key)
}

pub fn key_held_override(code: u16) -> Option<bool> {
    // SAFETY: as above.
    match core().map(|core| unsafe { (core.key_held_override)(code) }) {
        Some(1) => Some(true),
        Some(0) => Some(false),
        _ => None,
    }
}

pub fn filter_button(button: i32, pressed: bool) -> bool {
    // SAFETY: as above.
    core().map_or(pressed, |core| unsafe { (core.filter_button)(button, pressed) })
}

/// The mouse position and buttons the game must see.
pub fn filter_mouse(x: i32, y: i32, buttons: u32) -> (i32, i32, u32) {
    let (mut x, mut y) = (x, y);
    // SAFETY: as above; the position is passed as live locals.
    let buttons = core().map_or(buttons, |core| unsafe { (core.filter_mouse)(&mut x, &mut y, buttons) });
    (x, y, buttons)
}

pub fn filter_axis(axis: i32, value: i16) -> i16 {
    // SAFETY: as above.
    core().map_or(value, |core| unsafe { (core.filter_axis)(axis, value) })
}

/// # Safety
/// `component` must be a live component of the hooked menu classes, for
/// the duration of the call.
pub unsafe fn menu_selected(component: *const c_void, is_button: bool) {
    if let Some(core) = core() {
        // SAFETY: as above; the caller guarantees the component is live.
        unsafe { (core.menu_selected)(component, is_button) };
    }
}

/// # Safety
/// `component` must be a live slider or number box, for the duration of
/// the call.
pub unsafe fn menu_editing(component: *const c_void, editing: bool) {
    if let Some(core) = core() {
        // SAFETY: as above; the caller guarantees the component is live.
        unsafe { (core.menu_editing)(component, editing) };
    }
}

/// # Safety
/// `component` must be a live slider or number box, for the duration of
/// the call.
pub unsafe fn menu_input(component: *const c_void) {
    if let Some(core) = core() {
        // SAFETY: as above; the caller guarantees the component is live.
        unsafe { (core.menu_input)(component) };
    }
}

/// A dev request for the core: its status and body.
#[cfg(feature = "devserver")]
pub fn request(method: &str, path: &str, body: &str) -> Option<(u16, String)> {
    let core = core()?;
    // SAFETY: the core's own request function; the reply is copied, then
    // given back to the core to free.
    unsafe {
        let reply: abi::Reply = (core.request)(Str::new(method), Str::new(path), Str::new(body));
        let text = if reply.body.is_null() {
            String::new()
        } else {
            String::from_utf8_lossy(std::slice::from_raw_parts(reply.body, reply.len)).into_owned()
        };
        let status = reply.status;
        (core.free_reply)(reply);
        Some((status, text))
    }
}
