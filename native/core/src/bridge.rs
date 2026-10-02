//! The native functions the mod's Lua calls, as the global table
//! `Hades2AccessNative`.
//!
//! Every fresh Lua environment (startup and each save load) starts without
//! the table, so the tick checks for it through the Lua gate and installs it
//! again when it is missing. The check is one global lookup, done when a new
//! environment appears and then every half second or so.

use std::ffi::{CStr, c_int, c_void};
use std::sync::atomic::{AtomicU64, Ordering};

use crate::{audio, log, lua, speech};

pub const TABLE: &CStr = c"Hades2AccessNative";

/// Frames between presence checks once the table is installed.
const CHECK_EVERY: u64 = 60;

static CHECKED_GENERATION: AtomicU64 = AtomicU64::new(u64::MAX);
static NEXT_CHECK_FRAME: AtomicU64 = AtomicU64::new(0);

const FUNCTIONS: &[(&CStr, lua::CFunction)] = &[(c"speak", speak), (c"stop", stop), (c"play_chime", play_chime), (c"listener", listener)];

/// Called every frame from the tick, on the main thread.
pub fn on_frame() {
    let frame = crate::tick::frames();
    let generation = lua::generation();
    let new_environment = CHECKED_GENERATION.load(Ordering::Relaxed) != generation;
    if !new_environment && frame < NEXT_CHECK_FRAME.load(Ordering::Relaxed) {
        return;
    }
    let installed = lua::with_state(|lua| {
        if lua.global_is_table(TABLE) {
            return false;
        }
        lua.set_function_table(TABLE, FUNCTIONS);
        true
    });
    match installed {
        Ok(true) => log::log(&format!("installed {} in Lua environment generation {generation}", TABLE.to_string_lossy())),
        Ok(false) => {}
        Err(_) => return,
    }
    CHECKED_GENERATION.store(generation, Ordering::Relaxed);
    NEXT_CHECK_FRAME.store(frame + CHECK_EVERY, Ordering::Relaxed);
}

/// `Hades2AccessNative.speak(text, interrupt)`: speaks through the screen
/// reader; queued unless `interrupt` is true.
unsafe extern "C" fn speak(state: *mut c_void) -> c_int {
    // SAFETY: Lua calls this with its own state.
    let Some(args) = (unsafe { lua::Args::of(state) }) else { return 0 };
    if let Some(text) = args.string(1) {
        speech::speak(&text, args.boolean(2));
    }
    0
}

/// `Hades2AccessNative.stop()`: silences speech in progress.
unsafe extern "C" fn stop(_state: *mut c_void) -> c_int {
    speech::stop();
    0
}

/// `Hades2AccessNative.play_chime(x, y)`: plays the spike's chime at a world
/// position through the game's FMOD.
unsafe extern "C" fn play_chime(state: *mut c_void) -> c_int {
    // SAFETY: Lua calls this with its own state.
    let Some(args) = (unsafe { lua::Args::of(state) }) else { return 0 };
    let x = args.string(1).and_then(|s| s.parse::<f32>().ok());
    let y = args.string(2).and_then(|s| s.parse::<f32>().ok());
    match (x, y) {
        (Some(x), Some(y)) => {
            if let Err(err) = audio::play_chime(x, y) {
                log::log(&format!("audio: {err}"));
            }
        }
        _ => log::log("audio: play_chime needs x and y"),
    }
    0
}

/// `Hades2AccessNative.listener()`: the audio listener's world x, y and
/// height, as a string of three numbers, or nothing if unknown.
unsafe extern "C" fn listener(state: *mut c_void) -> c_int {
    // SAFETY: Lua calls this with its own state.
    let Some(args) = (unsafe { lua::Args::of(state) }) else { return 0 };
    match audio::listener() {
        Some((x, y, height)) => {
            args.push_string(&format!("{x} {y} {height}"));
            1
        }
        None => 0,
    }
}
