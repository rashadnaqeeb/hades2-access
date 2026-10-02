//! Hades 2 Access Windows entry layer: the permanent loader.
//!
//! A proxy `winmm.dll` in the game's `Ship` folder. The game imports
//! WINMM.dll and Windows looks in the executable's folder first, so ours
//! loads at process start, on the main thread, before the game's own code
//! runs; every winmm export is forwarded to the real DLL (see `build.rs`), so
//! the game and SDL keep their timer functions. Other programs in `Ship` load
//! it too, and in them it only forwards. This crate holds only what is
//! inherently Windows: the DLL entry point, import table hooks (message pump,
//! key state, gamepad, command line), the C++ menu hook, and PDB symbol
//! resolution. Each hook forwards to the core through `hades2access-loader`,
//! which loads the core on the first frame tick after the PDB is read. On
//! other platforms the crate is empty, so the whole workspace builds
//! everywhere.
//!
//! Each native piece can be turned off on its own with a file named
//! `disable-<piece>` in the install directory (`tick`, `input`, `menus`),
//! and logs a line before and after it installs, so after a crash the last
//! log line names the piece to turn off.

#![cfg(windows)]

use std::ffi::c_void;
use std::sync::OnceLock;

use hades2access_common::{log, paths};
use hades2access_loader::host;

#[cfg(feature = "devserver")]
mod cmdline;
mod input;
mod menus;
mod messages;
mod pe;
mod symbols;
mod win;

const DLL_PROCESS_ATTACH: u32 = 1;

/// Every public symbol in the PDB, once the init thread has read it.
static SYMBOLS: OnceLock<symbols::Symbols> = OnceLock::new();

#[unsafe(no_mangle)]
extern "system" fn DllMain(module: *mut c_void, reason: u32, _reserved: *mut c_void) -> i32 {
    if reason == DLL_PROCESS_ATTACH {
        // SAFETY: our own module handle; we need no per-thread calls.
        unsafe { win::DisableThreadLibraryCalls(module) };
        if is_game() {
            attach();
        }
    }
    1
}

/// Whether this process is the game. Other programs in the Ship folder that
/// import WINMM.dll load us too (the crash reporter, `crashpad_handler.exe`,
/// does); in them we only forward winmm and do nothing else, not even log.
fn is_game() -> bool {
    std::env::current_exe()
        .ok()
        .and_then(|exe| exe.file_name().map(|name| name.eq_ignore_ascii_case("Hades2.exe")))
        .unwrap_or(false)
}

/// Runs inside the loader lock, as the executable's imports are loaded, on
/// the thread that goes on to run the game. Only cheap work that loads
/// nothing happens here: the import table hooks, which must be in place
/// before the game's code runs. The rest starts on its own thread once the
/// loader lock is released.
fn attach() {
    log::set_main_thread();
    log::log("loaded into the game process");
    log::log(&format!("pid {}", std::process::id()));
    match std::env::current_exe() {
        Ok(exe) => log::log(&format!("executable {}", exe.display())),
        Err(err) => log::log(&format!("executable unknown: {err}")),
    }
    match paths::mod_install_dir() {
        Some(dir) => log::log(&format!("install directory {}", dir.display())),
        None => log::log("no install directory"),
    }
    host::init(host::Platform {
        symbol: |name| SYMBOLS.get()?.get(name),
        ready: || SYMBOLS.get().is_some(),
        loader_file: std::env::current_exe().ok().map(|exe| exe.with_file_name("winmm.dll")),
    });
    #[cfg(feature = "devserver")]
    cmdline::install();
    install("tick", messages::enable_tick);
    install("input", || {
        messages::enable_input();
        input::install();
    });
    let spawned = std::thread::Builder::new().name("init".into()).spawn(start);
    if let Err(err) = spawned {
        log::log(&format!("cannot start the init thread: {err}"));
    }
}

/// Everything that loads files, off the loader lock: the PDB and the menu
/// hook that needs its addresses. Until it finishes, the tick runs without
/// a core.
fn start() {
    match symbols::load() {
        Ok(symbols) => {
            log::log(&format!("PDB read: {} symbols", symbols.len()));
            install("menus", || menus::install(&symbols));
            let _ = SYMBOLS.set(symbols);
        }
        Err(err) => log::log(&format!("the core and menus are disabled: {err}")),
    }
    #[cfg(feature = "devserver")]
    hades2access_loader::devsocket::start_if_enabled();
}

/// Whether a piece may install: false if its `disable-<piece>` file exists.
fn enabled(piece: &str) -> bool {
    let marker = format!("disable-{piece}");
    let disabled = paths::mod_install_dir().is_some_and(|dir| dir.join(&marker).exists());
    if disabled {
        log::log(&format!("{piece}: turned off by {marker}"));
    }
    !disabled
}

/// Installs a piece unless it is turned off, logging before and after.
fn install(piece: &str, f: impl FnOnce()) {
    if !enabled(piece) {
        return;
    }
    log::log(&format!("{piece}: installing"));
    f();
    log::log(&format!("{piece}: installed"));
}
