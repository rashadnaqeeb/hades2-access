//! Hades 2 Access macOS entry layer.
//!
//! Injected into the native arm64 `Hades II` executable with
//! `DYLD_INSERT_LIBRARIES`; the game's entitlements allow DYLD environment
//! variables and disable library validation, so an ad-hoc signed dylib loads.
//! This crate holds only what is inherently macOS: the dylib constructor, the
//! Objective-C method replacements (frame tick, keyboard), dyld interposing
//! (gamepad), the C++ menu hook, and the Mach-O symbol reader.
//! Everything else lives in `hades2access-core`.

use hades2access_core::{audio, log, lua, paths, speech};

mod input;
mod menus;
mod objc;
mod swizzle;
mod symbols;

// Registered in __mod_init_func so dyld runs it when the dylib is injected,
// before the game's main() starts. #[used] keeps the linker from dropping it,
// since nothing else references this static.
#[used]
#[unsafe(link_section = "__DATA,__mod_init_func")]
static INIT: extern "C" fn() = init;

extern "C" fn init() {
    log::log("loaded into the game process");
    log::log(&format!("pid {}", std::process::id()));
    match std::env::current_exe() {
        Ok(exe) => log::log(&format!("executable {}", exe.display())),
        Err(err) => log::log(&format!("executable unknown: {err}")),
    }
    log::log(&format!(
        "architecture {}, constructor on main thread: {}",
        std::env::consts::ARCH,
        log::is_main_thread()
    ));
    start_speech();
    resolve_lua();
    resolve_audio();
    swizzle::install();
    input::install();
    menus::install();
    #[cfg(feature = "devserver")]
    hades2access_core::devserver::start_if_enabled();
}

/// Mach-O name of the engine global that holds the live `lua_State*`.
const LUA_INTERFACE: &str = "__ZN3sgg13ScriptManager12LuaInterfaceE";
/// Mach-O name of `sgg::ScriptManager::sIsParsingScripts`.
const IS_PARSING_SCRIPTS: &str = "__ZN3sgg13ScriptManager17sIsParsingScriptsE";

fn resolve_lua() {
    let engine = symbols::find_in_executable(&[LUA_INTERFACE, IS_PARSING_SCRIPTS]);
    let (Some(&lua_interface), Some(&is_parsing_scripts)) =
        (engine.get(LUA_INTERFACE), engine.get(IS_PARSING_SCRIPTS))
    else {
        log::log("Lua disabled: ScriptManager globals not found");
        return;
    };
    match lua::init(lua_interface, is_parsing_scripts, symbols::exported) {
        Ok(()) => log::log(&format!("Lua API resolved; LuaInterface at {lua_interface:#x}")),
        Err(err) => log::log(&format!("Lua disabled: {err}")),
    }
}

/// Mach-O name of the engine global holding the FMOD core system pointer.
const FMOD_CORE_SYSTEM: &str = "__ZN3sgg12AudioManager18mFmodCoreSystemPtrE";

fn resolve_audio() {
    let engine = symbols::find_in_executable(&[FMOD_CORE_SYSTEM]);
    let Some(&slot) = engine.get(FMOD_CORE_SYSTEM) else {
        log::log("audio disabled: AudioManager::mFmodCoreSystemPtr not found");
        return;
    };
    match audio::init(slot, symbols::exported) {
        Ok(()) => log::log("audio: FMOD exports resolved"),
        Err(err) => log::log(&format!("audio disabled: {err}")),
    }
}

fn start_speech() {
    let Some(dir) = paths::mod_install_dir() else {
        log::log("speech disabled: no install directory");
        return;
    };
    speech::start(dir.join("libprism.dylib"), dir.join("prism-plugins"));
}
