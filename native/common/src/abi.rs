//! The C interface between the loader and the core.
//!
//! The loader finds [`CORE_ABI`] and [`CORE_START`] in the core library,
//! refuses a core built for another interface version, and calls start with
//! the host's table; the core returns its own. Both tables live as long as
//! the library that made them: the loader never unloads a core, so a call
//! that was already inside an old core when it was replaced finishes safely.
//!
//! Change [`ABI_VERSION`] whenever a table or a type here changes; a loader
//! and core of different versions refuse each other, and the game must be
//! relaunched for the new loader.

use std::ffi::{CStr, c_void};

pub const ABI_VERSION: u32 = 4;

/// `extern "C" fn() -> u32`: the interface version the core was built for.
pub const CORE_ABI: &CStr = c"hades2access_core_abi";
/// [`CoreStart`]: starts the core.
pub const CORE_START: &CStr = c"hades2access_core_start";

pub type CoreAbi = unsafe extern "C" fn() -> u32;
pub type CoreStart = unsafe extern "C" fn(host: *const HostApi) -> *const CoreApi;

/// Borrowed UTF-8 text passed across the interface.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct Str {
    pub ptr: *const u8,
    pub len: usize,
}

impl Str {
    pub fn new(text: &str) -> Self {
        Self { ptr: text.as_ptr(), len: text.len() }
    }

    /// The text, or empty if it is not UTF-8.
    ///
    /// # Safety
    /// The pointer and length must describe live bytes for `'a`.
    pub unsafe fn get<'a>(self) -> &'a str {
        if self.ptr.is_null() {
            return "";
        }
        // SAFETY: the caller guarantees the bytes are live.
        let bytes = unsafe { std::slice::from_raw_parts(self.ptr, self.len) };
        std::str::from_utf8(bytes).unwrap_or_default()
    }
}

/// What the loader gives the core.
#[repr(C)]
pub struct HostApi {
    pub abi_version: u32,
    /// The game's main thread id on Windows, where it has no direct test;
    /// zero on macOS.
    pub main_thread_id: u64,
    /// Writes one log line: the thread tag, then the message.
    pub log: unsafe extern "C" fn(tag: Str, message: Str),
    /// The address of a symbol in the game: an engine function or global by
    /// its platform's mangled name, or a C function such as the Lua API.
    /// Zero if it is not found.
    pub symbol: unsafe extern "C" fn(name: Str) -> usize,
    /// Seconds since the loader started: a clock that keeps running across
    /// core reloads.
    pub clock: unsafe extern "C" fn() -> f64,
}

/// What a key event is.
pub mod key_action {
    pub const DOWN: u8 = 0;
    pub const UP: u8 = 1;
    /// A modifier key changed (Shift, Control, Option or Alt, Command).
    pub const MODIFIERS: u8 = 2;
}

/// Bits of the modifier mask that comes with each key event.
pub mod modifiers {
    pub const SHIFT: u8 = 1;
    pub const CONTROL: u8 = 2;
    /// Option on macOS, Alt on Windows.
    pub const ALT: u8 = 4;
    /// Command on macOS, the Windows key on Windows.
    pub const COMMAND: u8 = 8;
}

/// An injected key event for the platform layer to deliver to the game.
#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct InjectedKey {
    pub code: u16,
    pub action: u8,
    pub repeat: bool,
}

/// A dev server reply made by the core; given back to the core to free.
#[repr(C)]
pub struct Reply {
    pub status: u16,
    pub body: *mut u8,
    pub len: usize,
}

/// What the core gives the loader. The loader calls these from its hooks.
#[repr(C)]
pub struct CoreApi {
    pub abi_version: u32,
    /// Once per game frame, on the main thread.
    pub frame: unsafe extern "C" fn(),
    /// Before the core is replaced: stop its threads and release what it
    /// holds. Main thread.
    pub shutdown: unsafe extern "C" fn(),
    /// A key event before the game sees it; true to hide it from the game.
    pub key_event: unsafe extern "C" fn(code: u16, action: u8, modifiers: u8, repeat: bool, injected: bool) -> bool,
    /// The next injected key that is due, written to `out`; false if none.
    pub next_injected_key: unsafe extern "C" fn(out: *mut InjectedKey) -> bool,
    /// For a game that polls key state: 1 to report the key held, 0 to
    /// report it up, -1 for its real state.
    pub key_held_override: unsafe extern "C" fn(code: u16) -> i8,
    /// A gamepad button as the game reads it; returns what it must see.
    pub filter_button: unsafe extern "C" fn(button: i32, pressed: bool) -> bool,
    /// A gamepad axis as the game reads it; returns what it must see.
    pub filter_axis: unsafe extern "C" fn(axis: i32, value: i16) -> i16,
    /// The mouse as the game reads it (`SDL_GetMouseState`: position in
    /// points, button mask); rewrites the position and returns the buttons
    /// the game must see.
    pub filter_mouse: unsafe extern "C" fn(x: *mut i32, y: *mut i32, buttons: u32) -> u32,
    /// A C++ menu component gained focus. Called inside the game's handler,
    /// so the component is live for the call.
    pub menu_selected: unsafe extern "C" fn(component: *const c_void, is_button: bool),
    /// A C++ menu slider or number box entered (`editing`) or left its edit
    /// mode, in which left and right change its value. Called inside the
    /// game's handler, so the component is live for the call.
    pub menu_editing: unsafe extern "C" fn(component: *const c_void, editing: bool),
    /// A C++ menu slider or number box handled input (every frame while it
    /// is selected), so its value may have changed. Called inside the
    /// game's handler, so the component is live for the call.
    pub menu_input: unsafe extern "C" fn(component: *const c_void),
    /// A dev server request, on the request's own thread.
    pub request: unsafe extern "C" fn(method: Str, path: Str, body: Str) -> Reply,
    pub free_reply: unsafe extern "C" fn(reply: Reply),
}
