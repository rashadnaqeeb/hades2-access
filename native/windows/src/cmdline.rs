//! Development only: keeps the game updating while its window is in the
//! background.
//!
//! By default the game stops updating while unfocused and spins its loop,
//! which the Lua gate cannot tell apart from loading, so the dev server's
//! eval is refused (spike S4). The engine takes config options as
//! `/Name=value` arguments, read from the C runtime's `argc` and `argv`,
//! which the executable's startup code fetches with `__p___argc` and
//! `__p___argv` before calling `main`. When the dev server marker exists,
//! those imports return the real arguments with `/RequireFocusToUpdate=false`
//! added, as the Mac launcher does.

use std::ffi::{CString, c_char, c_int};
use std::sync::OnceLock;

use hades2access_core::{devserver, log, paths};

use crate::pe;

const ARGUMENT: &str = "/RequireFocusToUpdate=false";
const CRT: &str = "api-ms-win-crt-runtime-l1-1-0.dll";

type ArgcFn = unsafe extern "C" fn() -> *mut c_int;
type ArgvFn = unsafe extern "C" fn() -> *mut *mut *mut c_char;

static ORIGINAL_ARGC: OnceLock<ArgcFn> = OnceLock::new();
static ORIGINAL_ARGV: OnceLock<ArgvFn> = OnceLock::new();

/// The extended `argc` and `argv`, built at the first call, once the C
/// runtime has parsed the real ones. Leaked: they live as long as the game.
struct Extended {
    argc: *mut c_int,
    argv: *mut *mut *mut c_char,
}

// SAFETY: built once and only read afterwards; the C runtime's own globals
// are shared the same way.
unsafe impl Send for Extended {}
unsafe impl Sync for Extended {}

static EXTENDED: OnceLock<Option<Extended>> = OnceLock::new();

pub fn install() {
    if !paths::mod_install_dir().is_some_and(|dir| dir.join(devserver::MARKER).exists()) {
        return;
    }
    // argv first: argc alone would count an argument argv does not have.
    let Some(argv) = pe::hook_import(CRT, "__p___argv", argv_hook as ArgvFn as usize) else {
        log::log("dev server: __p___argv is not imported; the game pauses in the background");
        return;
    };
    // SAFETY: the replaced import is __p___argv, whose signature ArgvFn matches.
    let _ = ORIGINAL_ARGV.set(unsafe { std::mem::transmute::<usize, ArgvFn>(argv) });
    match pe::hook_import(CRT, "__p___argc", argc_hook as ArgcFn as usize) {
        Some(argc) => {
            // SAFETY: the replaced import is __p___argc, whose signature ArgcFn matches.
            let _ = ORIGINAL_ARGC.set(unsafe { std::mem::transmute::<usize, ArgcFn>(argc) });
            log::log(&format!("dev server: adding {ARGUMENT} so the game keeps updating in the background"));
        }
        None => {
            pe::hook_import(CRT, "__p___argv", argv);
            log::log("dev server: __p___argc is not imported; the game pauses in the background");
        }
    }
}

fn extended() -> Option<&'static Extended> {
    EXTENDED
        .get_or_init(|| {
            let (argc, argv) = (ORIGINAL_ARGC.get()?, ORIGINAL_ARGV.get()?);
            // SAFETY: the C runtime's argc and argv, parsed before startup
            // code asks for them: argc pointers to strings, then a null.
            unsafe {
                let count = usize::try_from(*argc()).ok()?;
                let real = *argv();
                let mut list: Vec<*mut c_char> = (0..count).map(|i| *real.add(i)).collect();
                list.push(CString::new(ARGUMENT).ok()?.into_raw());
                list.push(std::ptr::null_mut());
                let argv = Box::leak(Box::new(Box::leak(list.into_boxed_slice()).as_mut_ptr()));
                let argc = Box::leak(Box::new(c_int::try_from(count + 1).ok()?));
                Some(Extended { argc, argv })
            }
        })
        .as_ref()
}

unsafe extern "C" fn argc_hook() -> *mut c_int {
    match extended() {
        Some(extended) => extended.argc,
        // SAFETY: the real function takes no arguments.
        None => ORIGINAL_ARGC.get().map_or(std::ptr::null_mut(), |original| unsafe { original() }),
    }
}

unsafe extern "C" fn argv_hook() -> *mut *mut *mut c_char {
    match extended() {
        Some(extended) => extended.argv,
        // SAFETY: as above.
        None => ORIGINAL_ARGV.get().map_or(std::ptr::null_mut(), |original| unsafe { original() }),
    }
}
