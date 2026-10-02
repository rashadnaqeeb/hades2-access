//! Keyboard and gamepad input hooks.
//!
//! Keyboard: every AppKit event leaves the queue through
//! `-[NSApplication nextEventMatchingMask:untilDate:inMode:dequeue:]` before
//! anyone (the game, or SDL wrapping its window) sees it. The game never reads
//! a key code from an event itself, so this upstream point is where we report
//! key events, drop the ones the mod owns, and hand out injected ones.
//!
//! Gamepad: the engine polls `SDL_GameControllerGetButton` and `GetAxis`,
//! imported from SDL2, so dyld interposing filters what it reads without
//! changing code. The mouse the same way: `SDL_GetMouseState`, read once a
//! frame.

use std::ffi::{CStr, c_void};
use std::sync::OnceLock;

use hades2access_common::abi::{key_action, modifiers};
use hades2access_common::log;
use hades2access_loader::host;

use crate::objc::{self, Id, Imp, Sel};

const NS_EVENT_TYPE_KEY_DOWN: u64 = 10;
const NS_EVENT_TYPE_KEY_UP: u64 = 11;
const NS_EVENT_TYPE_FLAGS_CHANGED: u64 = 12;
/// `NSEventMaskKeyDown | NSEventMaskKeyUp`.
const KEY_EVENTS_MASK: u64 = (1 << NS_EVENT_TYPE_KEY_DOWN) | (1 << NS_EVENT_TYPE_KEY_UP);
/// Most queued events dropped in one call before giving the game control back.
const MAX_SWALLOWED_PER_CALL: usize = 32;
/// `NSEventModifierFlags` bits.
const NS_SHIFT: u64 = 1 << 17;
const NS_CONTROL: u64 = 1 << 18;
const NS_OPTION: u64 = 1 << 19;
const NS_COMMAND: u64 = 1 << 20;

type NextEventFn = extern "C" fn(Id, Sel, u64, Id, Id, bool) -> Id;

static ORIGINAL_NEXT_EVENT: OnceLock<NextEventFn> = OnceLock::new();

pub fn install() {
    let replaced = objc::replace(
        c"NSApplication",
        c"nextEventMatchingMask:untilDate:inMode:dequeue:",
        next_event as Imp,
    );
    match replaced {
        Some(original) => {
            // SAFETY: the method's previous implementation has the signature
            // `NSEvent *(id, SEL, NSEventMask, NSDate *, NSRunLoopMode, BOOL)`.
            let original: NextEventFn = unsafe { std::mem::transmute(original) };
            let _ = ORIGINAL_NEXT_EVENT.set(original);
            log::log("keyboard hook installed on -[NSApplication nextEventMatchingMask:...]");
        }
        None => log::log("keyboard hook not installed: nextEventMatchingMask not found"),
    }
}

extern "C" fn next_event(this: Id, sel: Sel, mask: u64, until: Id, mode: Id, dequeue: bool) -> Id {
    let Some(original) = ORIGINAL_NEXT_EVENT.get() else {
        return std::ptr::null_mut();
    };
    if dequeue
        && mask & KEY_EVENTS_MASK == KEY_EVENTS_MASK
        && let Some(key) = host::next_injected_key()
    {
        let event = make_key_event(this, key.code, key.action, key.repeat);
        if !event.is_null() {
            host::key_event(key.code, key.action, 0, key.repeat, true);
            return event;
        }
    }
    let mut event = original(this, sel, mask, until, mode, dequeue);
    // Peeking (dequeue false) cannot drop an event, so only dequeued ones are
    // filtered; the game dequeues when it acts on input.
    for _ in 0..MAX_SWALLOWED_PER_CALL {
        if event.is_null() || !dequeue || !report_key_event(event) {
            break;
        }
        event = original(this, sel, mask, until, mode, dequeue);
    }
    event
}

/// Reports a key event to the core; returns true if it must be dropped.
fn report_key_event(event: Id) -> bool {
    // SAFETY: messages to a live NSEvent with their documented signatures.
    unsafe {
        let event_type = objc::msg_send::<extern "C" fn(Id, Sel) -> u64>()(event, objc::sel(c"type"));
        let action = match event_type {
            NS_EVENT_TYPE_KEY_DOWN => key_action::DOWN,
            NS_EVENT_TYPE_KEY_UP => key_action::UP,
            NS_EVENT_TYPE_FLAGS_CHANGED => key_action::MODIFIERS,
            _ => return false,
        };
        let code = objc::msg_send::<extern "C" fn(Id, Sel) -> u16>()(event, objc::sel(c"keyCode"));
        let repeat = action == key_action::DOWN
            && objc::msg_send::<extern "C" fn(Id, Sel) -> bool>()(event, objc::sel(c"isARepeat"));
        let flags = objc::msg_send::<extern "C" fn(Id, Sel) -> u64>()(event, objc::sel(c"modifierFlags"));
        let mut mods = 0;
        for (bit, modifier) in [
            (NS_SHIFT, modifiers::SHIFT),
            (NS_CONTROL, modifiers::CONTROL),
            (NS_OPTION, modifiers::ALT),
            (NS_COMMAND, modifiers::COMMAND),
        ] {
            if flags & bit != 0 {
                mods |= modifier;
            }
        }
        host::key_event(code, action, mods, repeat, false)
    }
}

#[repr(C)]
#[derive(Clone, Copy)]
struct NsPoint {
    x: f64,
    y: f64,
}

type KeyEventFn =
    extern "C" fn(Id, Sel, u64, NsPoint, u64, f64, i64, Id, Id, Id, bool, u16) -> Id;

/// Builds an NSEvent for an injected key, addressed to the key window.
fn make_key_event(app: Id, code: u16, action: u8, repeat: bool) -> Id {
    let event_type = match action {
        key_action::DOWN => NS_EVENT_TYPE_KEY_DOWN,
        key_action::UP => NS_EVENT_TYPE_KEY_UP,
        _ => return std::ptr::null_mut(),
    };
    let (Some(event_class), Some(string_class), Some(process_info_class)) =
        (objc::class(c"NSEvent"), objc::class(c"NSString"), objc::class(c"NSProcessInfo"))
    else {
        return std::ptr::null_mut();
    };
    // SAFETY: class and instance messages with their documented signatures;
    // the strings and event are autoreleased objects owned by the run loop.
    unsafe {
        let window: Id = objc::msg_send::<extern "C" fn(Id, Sel) -> Id>()(app, objc::sel(c"keyWindow"));
        let window_number = if window.is_null() {
            0
        } else {
            objc::msg_send::<extern "C" fn(Id, Sel) -> i64>()(window, objc::sel(c"windowNumber"))
        };
        let process_info: Id =
            objc::msg_send::<extern "C" fn(Id, Sel) -> Id>()(process_info_class, objc::sel(c"processInfo"));
        let uptime = objc::msg_send::<extern "C" fn(Id, Sel) -> f64>()(process_info, objc::sel(c"systemUptime"));
        let characters: Id = objc::msg_send::<extern "C" fn(Id, Sel, *const i8) -> Id>()(
            string_class,
            objc::sel(c"stringWithUTF8String:"),
            characters_for(code).as_ptr(),
        );
        objc::msg_send::<KeyEventFn>()(
            event_class,
            objc::sel(c"keyEventWithType:location:modifierFlags:timestamp:windowNumber:context:characters:charactersIgnoringModifiers:isARepeat:keyCode:"),
            event_type,
            NsPoint { x: 0.0, y: 0.0 },
            0,
            uptime,
            window_number,
            std::ptr::null_mut(),
            characters,
            characters,
            repeat,
            code,
        )
    }
}

/// The characters AppKit attaches to a key's events, for the keys the mod
/// injects. Arrow keys carry Unicode private-use function key characters.
fn characters_for(code: u16) -> &'static CStr {
    match code {
        123 => c"\u{F702}", // left arrow
        124 => c"\u{F703}", // right arrow
        125 => c"\u{F701}", // down arrow
        126 => c"\u{F700}", // up arrow
        36 => c"\r",        // return
        53 => c"\x1b",      // escape
        49 => c" ",         // space
        48 => c"\t",        // tab
        13 => c"w",
        0 => c"a",
        1 => c"s",
        2 => c"d",
        14 => c"e",
        12 => c"q",
        _ => c"",
    }
}

// Gamepad: dyld interposing of the SDL functions the engine polls.

#[repr(C)]
struct Interpose {
    replacement: *const c_void,
    original: *const c_void,
}

// SAFETY: the table holds only function addresses, which are never written.
unsafe impl Sync for Interpose {}

unsafe extern "C" {
    fn SDL_GameControllerGetButton(controller: *mut c_void, button: i32) -> u8;
    fn SDL_GameControllerGetAxis(controller: *mut c_void, axis: i32) -> i16;
    fn SDL_GetMouseState(x: *mut i32, y: *mut i32) -> u32;
}

#[used]
#[unsafe(link_section = "__DATA,__interpose")]
static INTERPOSE_GET_BUTTON: Interpose = Interpose {
    replacement: get_button as *const c_void,
    original: SDL_GameControllerGetButton as *const c_void,
};

#[used]
#[unsafe(link_section = "__DATA,__interpose")]
static INTERPOSE_GET_AXIS: Interpose = Interpose {
    replacement: get_axis as *const c_void,
    original: SDL_GameControllerGetAxis as *const c_void,
};

#[used]
#[unsafe(link_section = "__DATA,__interpose")]
static INTERPOSE_GET_MOUSE_STATE: Interpose = Interpose {
    replacement: get_mouse_state as *const c_void,
    original: SDL_GetMouseState as *const c_void,
};

/// The mouse as the game reads it each frame (`sgg::App::Update`), filtered
/// by the core.
extern "C" fn get_mouse_state(x: *mut i32, y: *mut i32) -> u32 {
    let (mut real_x, mut real_y) = (0, 0);
    // SAFETY: forwards to the real function with live locals.
    let buttons = unsafe { SDL_GetMouseState(&mut real_x, &mut real_y) };
    let (new_x, new_y, buttons) = host::filter_mouse(real_x, real_y, buttons);
    // SAFETY: the game's out pointers, each null or writable.
    unsafe {
        if let Some(x) = x.as_mut() {
            *x = new_x;
        }
        if let Some(y) = y.as_mut() {
            *y = new_y;
        }
    }
    buttons
}

extern "C" fn get_button(controller: *mut c_void, button: i32) -> u8 {
    // SAFETY: forwards the game's own arguments to the real function; calls
    // from this dylib are not interposed.
    let pressed = unsafe { SDL_GameControllerGetButton(controller, button) } != 0;
    u8::from(host::filter_button(button, pressed))
}

extern "C" fn get_axis(controller: *mut c_void, axis: i32) -> i16 {
    // SAFETY: as above.
    let value = unsafe { SDL_GameControllerGetAxis(controller, axis) };
    host::filter_axis(axis, value)
}
