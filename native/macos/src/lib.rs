//! Hades 2 Access macOS entry layer: the permanent loader.
//!
//! Injected into the native arm64 `Hades II` executable with
//! `DYLD_INSERT_LIBRARIES`; the game's entitlements allow DYLD environment
//! variables and disable library validation, so an ad-hoc signed dylib loads.
//! This crate holds only what is inherently macOS: the dylib constructor, the
//! Objective-C method replacements (frame tick, keyboard), dyld interposing
//! (gamepad), the C++ menu hook, and the Mach-O symbol reader. Each hook
//! forwards to the core through `hades2access-loader`, which loads the core
//! on the first frame tick. On other platforms the crate is empty, so the
//! whole workspace builds everywhere.

#![cfg(target_os = "macos")]

use hades2access_common::{log, paths};
use hades2access_loader::host;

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

/// The loader's installed file name.
const LOADER_FILE: &str = "libhades2access.dylib";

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
    host::init(host::Platform {
        symbol: symbols::lookup,
        ready: || true,
        loader_file: paths::mod_install_dir().map(|dir| dir.join(LOADER_FILE)),
    });
    swizzle::install();
    input::install();
    menus::install();
    #[cfg(feature = "devserver")]
    hades2access_loader::devsocket::start_if_enabled();
}
