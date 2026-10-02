//! Hades 2 Access Windows entry layer.
//!
//! A proxy `winmm.dll` in the game's `Ship` folder. The game imports
//! WINMM.dll and Windows looks in the executable's folder first, so ours
//! loads at process start, on the main thread, before the game's own code
//! runs; every winmm export is forwarded to the real DLL (see `build.rs`), so
//! the game and SDL keep their timer functions. Other programs in `Ship` load
//! it too, and in them it only forwards. This crate holds only what is
//! inherently Windows: the DLL entry point, import table hooks (message pump,
//! key state, gamepad, command line), the C++ menu hook, and PDB symbol
//! resolution. Everything else lives in `hades2access-core`. On other
//! platforms the crate is empty, so the whole workspace builds everywhere.
//!
//! Each native piece can be turned off on its own with a file named
//! `disable-<piece>` in the install directory (`tick`, `input`, `menus`,
//! `audio`, `speech`), and logs a line before and after it installs, so after
//! a crash the last log line names the piece to turn off.

#![cfg(windows)]

use std::ffi::c_void;

use hades2access_core::{audio, dylib, log, lua, paths, speech};

#[cfg(feature = "devserver")]
mod cmdline;
mod input;
mod menus;
mod messages;
mod pe;
mod symbols;
mod win;

const DLL_PROCESS_ATTACH: u32 = 1;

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

/// Everything that loads files or libraries, off the loader lock: speech,
/// the PDB, and what needs engine addresses from it. Until it finishes, the
/// tick runs without Lua.
fn start() {
    install("speech", start_speech);
    let names: Vec<&str> = [LUA_INTERFACE, IS_PARSING_SCRIPTS, FMOD_CORE_SYSTEM, LISTENER_LOCATION, AUDIO_DATA]
        .into_iter()
        .chain(menus::symbol_names())
        .collect();
    match symbols::load(&names, LUA_API_PREFIXES) {
        Ok(symbols) => {
            log::log(&format!("PDB read: {} symbols kept", symbols.len()));
            resolve_lua(&symbols);
            install("audio", || resolve_audio(&symbols));
            install("menus", || menus::install(&symbols));
        }
        Err(err) => log::log(&format!("Lua, audio and menus disabled: {err}")),
    }
    #[cfg(feature = "devserver")]
    hades2access_core::devserver::start_if_enabled();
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

/// The engine global that holds the live `lua_State*`.
const LUA_INTERFACE: &str = "?LuaInterface@ScriptManager@sgg@@2ULua@@A";
/// `sgg::ScriptManager::sIsParsingScripts`, a volatile unsigned int.
const IS_PARSING_SCRIPTS: &str = "?sIsParsingScripts@ScriptManager@sgg@@0IC";
/// The Lua C API is linked in with C names but not exported.
const LUA_API_PREFIXES: &[&str] = &["lua_", "luaL_"];

fn resolve_lua(symbols: &symbols::Symbols) {
    let (Some(lua_interface), Some(is_parsing_scripts)) = (symbols.get(LUA_INTERFACE), symbols.get(IS_PARSING_SCRIPTS))
    else {
        log::log("Lua disabled: ScriptManager globals not found");
        return;
    };
    let resolve = |name: &std::ffi::CStr| symbols.get(name.to_str().ok()?).map(|address| address as *const c_void);
    match lua::init(lua_interface, is_parsing_scripts, resolve) {
        Ok(()) => log::log(&format!("Lua API resolved; LuaInterface at {lua_interface:#x}")),
        Err(err) => log::log(&format!("Lua disabled: {err}")),
    }
}

const FMOD_CORE_SYSTEM: &str = "?mFmodCoreSystemPtr@AudioManager@sgg@@3PEAVSystem@FMOD@@EA";
const LISTENER_LOCATION: &str = "?mListenerLocation@AudioManager@sgg@@3VVector2@Vectormath@@A";
/// `sgg::AudioData::Data`; the listener height is the float at offset 0x10,
/// read there by `AudioManager::SetListenerLocation`, as on Mac.
const AUDIO_DATA: &str = "?Data@AudioData@sgg@@2UAudioDataDef@2@A";
const LISTENER_HEIGHT_OFFSET: usize = 0x10;

fn resolve_audio(symbols: &symbols::Symbols) {
    let (Some(system), Some(listener), Some(audio_data)) =
        (symbols.get(FMOD_CORE_SYSTEM), symbols.get(LISTENER_LOCATION), symbols.get(AUDIO_DATA))
    else {
        log::log("audio disabled: AudioManager globals not found");
        return;
    };
    // The game has already loaded its fmod.dll; this finds that copy.
    let fmod = match std::env::current_exe().map(|exe| exe.with_file_name("fmod.dll")) {
        Ok(path) => dylib::Library::open(&path),
        Err(err) => Err(err.to_string()),
    };
    let fmod = match fmod {
        Ok(fmod) => fmod,
        Err(err) => {
            log::log(&format!("audio disabled: {err}"));
            return;
        }
    };
    let globals = audio::Globals { system, listener, listener_height: audio_data + LISTENER_HEIGHT_OFFSET };
    match audio::init(globals, |name| fmod.symbol(name)) {
        Ok(()) => log::log("audio: FMOD exports resolved"),
        Err(err) => log::log(&format!("audio disabled: {err}")),
    }
}

fn start_speech() {
    let Some(dir) = paths::mod_install_dir() else {
        log::log("speech disabled: no install directory");
        return;
    };
    speech::start(dir.join("prism.dll"), dir.join("prism-plugins"));
}
