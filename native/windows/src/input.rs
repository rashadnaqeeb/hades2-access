//! Keyboard and gamepad input hooks.
//!
//! Keyboard: key messages reach the game through its `PeekMessageA` pump
//! (`messages.rs`), which removes them from the queue before
//! `TranslateMessage` and `DispatchMessageA` hand them to the window. There
//! they are reported to the core, swallowed ones are dropped (so no
//! `WM_CHAR` is made from them either), and injected ones are handed out.
//! The game also reads `GetKeyState`, so that import reports injected keys as
//! held and swallowed keys as up.
//!
//! Gamepad: the engine polls `SDL_GameControllerGetButton` and `GetAxis`,
//! imported from SDL2.dll, as on Mac; replacing their import entries is the
//! counterpart of the Mac's dyld interposing.

use std::ffi::c_void;
use std::sync::OnceLock;
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};

use hades2access_common::abi::{key_action, modifiers};
use hades2access_common::log;
use hades2access_loader::host;

use crate::pe;
use crate::win::{self, Bool, Hwnd, Msg, Point};

type GetKeyStateFn = unsafe extern "system" fn(i32) -> i16;
type GetButtonFn = unsafe extern "C" fn(*mut c_void, i32) -> u8;
type GetAxisFn = unsafe extern "C" fn(*mut c_void, i32) -> i16;

static ORIGINAL_GET_KEY_STATE: OnceLock<GetKeyStateFn> = OnceLock::new();
static ORIGINAL_GET_BUTTON: OnceLock<GetButtonFn> = OnceLock::new();
static ORIGINAL_GET_AXIS: OnceLock<GetAxisFn> = OnceLock::new();

/// The game window, learned from the key messages it receives; injected
/// keys are addressed to it.
static WINDOW: AtomicUsize = AtomicUsize::new(0);
static NO_WINDOW_LOGGED: AtomicBool = AtomicBool::new(false);
/// Keys the game has read with `GetKeyState`, each logged once, so the log
/// shows which keys it polls rather than takes as messages.
static POLLED: [AtomicBool; 256] = [const { AtomicBool::new(false) }; 256];

/// Installs the `GetKeyState` and gamepad hooks. The keyboard messages are
/// filtered by the pump hook.
pub fn install() {
    hook("USER32.dll", "GetKeyState", get_key_state as GetKeyStateFn as usize, &ORIGINAL_GET_KEY_STATE);
    hook("SDL2.dll", "SDL_GameControllerGetButton", get_button as GetButtonFn as usize, &ORIGINAL_GET_BUTTON);
    hook("SDL2.dll", "SDL_GameControllerGetAxis", get_axis as GetAxisFn as usize, &ORIGINAL_GET_AXIS);
}

fn hook<F: Copy>(dll: &str, function: &str, replacement: usize, original: &OnceLock<F>) {
    match pe::hook_import(dll, function, replacement) {
        Some(previous) => {
            // SAFETY: the replaced import is `function`, whose signature F
            // matches; F is a function pointer, the size of a word.
            let _ = original.set(unsafe { std::mem::transmute_copy::<usize, F>(&previous) });
            log::log(&format!("input hook installed on {function}"));
        }
        None => log::log(&format!("input hook not installed: {function} is not imported")),
    }
}

/// Reports a message the game removed from its queue to the core, which
/// may rewrite it. Returns true if it must be dropped.
pub fn report_message(msg: &mut Msg) -> bool {
    let action = match msg.message {
        win::WM_KEYDOWN | win::WM_SYSKEYDOWN => key_action::DOWN,
        win::WM_KEYUP | win::WM_SYSKEYUP => key_action::UP,
        win::WM_MOUSEMOVE..=win::WM_MOUSELAST => return filter_mouse_message(msg),
        _ => return false,
    };
    if !msg.hwnd.is_null() {
        WINDOW.store(msg.hwnd as usize, Ordering::Relaxed);
    }
    // Bit 30 of a key down's lParam: the key was already down, so a repeat.
    let repeat = action == key_action::DOWN && msg.lparam & (1 << 30) != 0;
    host::key_event(msg.wparam as u16, action, held_modifiers(), repeat, false)
}

/// The mouse as the game reads it: from its mouse messages
/// (`sgg::HandleMessageMouse`, which takes the position from a move's
/// lParam), not from SDL as on the Mac. The core filters it the same way: a
/// move's position is rewritten, and a button or wheel message is dropped
/// when the core lets no button through. Returns true to drop the message.
fn filter_mouse_message(msg: &mut Msg) -> bool {
    // The position is two signed 16-bit words of lParam.
    let x = i32::from(msg.lparam as u16 as i16);
    let y = i32::from((msg.lparam >> 16) as u16 as i16);
    if msg.message == win::WM_MOUSEMOVE {
        let pressed = u32::from(msg.wparam & win::MK_BUTTONS != 0);
        let (x, y, buttons) = host::filter_mouse(x, y, pressed);
        msg.lparam = ((x as u16 as u32) | (u32::from(y as u16) << 16)) as isize;
        if buttons == 0 {
            msg.wparam &= !win::MK_BUTTONS;
        }
        return false;
    }
    let (_, _, buttons) = host::filter_mouse(x, y, 1);
    buttons == 0
}

/// The modifiers held as the message is handled, from the real key state
/// (our own call to user32 is not the game's hooked import).
fn held_modifiers() -> u8 {
    let mut mods = 0;
    for (keys, modifier) in [
        (&[win::VK_SHIFT][..], modifiers::SHIFT),
        (&[win::VK_CONTROL][..], modifiers::CONTROL),
        (&[win::VK_MENU][..], modifiers::ALT),
        (&[win::VK_LWIN, win::VK_RWIN][..], modifiers::COMMAND),
    ] {
        // SAFETY: GetKeyState reads the calling thread's key state.
        if keys.iter().any(|&key| unsafe { win::GetKeyState(key) } < 0) {
            mods |= modifier;
        }
    }
    mods
}

/// The next injected key, as the message the game's pump returns, if one is
/// due and the game's call accepts key messages.
pub fn injected_message(window: Hwnd, first: u32, last: u32) -> Option<Msg> {
    let accepts_keys = (first == 0 && last == 0) || (first <= win::WM_KEYDOWN && last >= win::WM_KEYUP);
    // A window of -1 asks for thread messages only.
    if !accepts_keys || window as isize == -1 {
        return None;
    }
    let target = if window.is_null() { game_window() } else { window };
    let key = host::next_injected_key()?;
    let (message, up) = match key.action {
        key_action::DOWN => (win::WM_KEYDOWN, false),
        key_action::UP => (win::WM_KEYUP, true),
        _ => return None,
    };
    if target.is_null() && !NO_WINDOW_LOGGED.swap(true, Ordering::Relaxed) {
        log::log("input: no game window known yet; injected keys go nowhere");
    }
    host::key_event(key.code, key.action, 0, key.repeat, true);
    let mut cursor = Point::default();
    // SAFETY: plain Win32 queries with valid out-pointers.
    let (scan, time) = unsafe {
        win::GetCursorPos(&mut cursor);
        (win::MapVirtualKeyW(u32::from(key.code), win::MAPVK_VK_TO_VSC), win::GetTickCount())
    };
    Some(Msg {
        hwnd: target,
        message,
        wparam: usize::from(key.code),
        lparam: key_lparam(key.code, scan, key.repeat, up) as isize,
        time,
        pt: cursor,
        private: 0,
    })
}

/// A key message's lParam: repeat count 1, the scan code, the extended-key
/// flag, whether the key was already down, and whether it is being released.
fn key_lparam(code: u16, scan: u32, repeat: bool, up: bool) -> u32 {
    // Page up and down, end, home, the arrows, insert and delete sit on the
    // extended part of the keyboard.
    let extended = matches!(code, 0x21..=0x28 | 0x2d | 0x2e);
    1 | (scan & 0xff) << 16 | u32::from(extended) << 24 | u32::from(repeat || up) << 30 | u32::from(up) << 31
}

/// The game window: the last one that received a key, or else the main
/// thread's first visible window.
fn game_window() -> Hwnd {
    let known = WINDOW.load(Ordering::Relaxed);
    if known != 0 {
        return known as Hwnd;
    }
    extern "system" fn first_visible(window: Hwnd, found: isize) -> Bool {
        // SAFETY: EnumThreadWindows passes a live window and our pointer.
        unsafe {
            if win::IsWindowVisible(window) == 0 {
                return 1;
            }
            *(found as *mut Hwnd) = window;
        }
        0
    }
    let mut found: Hwnd = std::ptr::null_mut();
    // SAFETY: enumerates the calling (main) thread's windows into `found`.
    unsafe { win::EnumThreadWindows(win::GetCurrentThreadId(), first_visible, &mut found as *mut Hwnd as isize) };
    if !found.is_null() {
        WINDOW.store(found as usize, Ordering::Relaxed);
    }
    found
}

unsafe extern "system" fn get_key_state(key: i32) -> i16 {
    // SAFETY: the game's own argument, passed to the real function.
    let real = ORIGINAL_GET_KEY_STATE.get().map_or(0, |original| unsafe { original(key) });
    let Ok(code) = u16::try_from(key) else { return real };
    if let Some(seen) = POLLED.get(usize::from(code))
        && !seen.swap(true, Ordering::Relaxed)
    {
        log::log(&format!("input: the game reads GetKeyState for key {code:#04x}"));
    }
    match host::key_held_override(code) {
        Some(true) => real | i16::MIN,
        Some(false) => real & i16::MAX,
        None => real,
    }
}

unsafe extern "C" fn get_button(controller: *mut c_void, button: i32) -> u8 {
    // SAFETY: the game's own arguments, passed to the real function.
    let pressed = ORIGINAL_GET_BUTTON.get().is_some_and(|original| unsafe { original(controller, button) } != 0);
    u8::from(host::filter_button(button, pressed))
}

unsafe extern "C" fn get_axis(controller: *mut c_void, axis: i32) -> i16 {
    // SAFETY: as above.
    let value = ORIGINAL_GET_AXIS.get().map_or(0, |original| unsafe { original(controller, axis) });
    host::filter_axis(axis, value)
}
