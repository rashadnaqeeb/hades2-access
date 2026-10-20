//! The native functions the mod's Lua calls, as the global table
//! `Hades2AccessNative`.
//!
//! Every fresh Lua environment (startup and each save load) starts without
//! the table, so the tick checks for it through the Lua gate and installs it
//! again when it is missing. The check is one global lookup, done when a new
//! environment appears and then every half second or so. A newly loaded core
//! replaces the table at its first chance, since the old table's functions
//! belong to the core it replaced; Lua must therefore look functions up in
//! the table at each call rather than keep them.
//!
//! Functions report failure Lua's way: `nil` and an error message.

use std::ffi::{CStr, c_int, c_void};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::time::Duration;

use hades2access_common::log;

use crate::{audio, controls, files, gametext, input, lua, menus, path, speech};

pub const TABLE: &CStr = c"Hades2AccessNative";

/// Frames between presence checks once the table is installed.
const CHECK_EVERY: u64 = 60;

static CHECKED_GENERATION: AtomicU64 = AtomicU64::new(u64::MAX);
static NEXT_CHECK_FRAME: AtomicU64 = AtomicU64::new(0);
/// Whether this core has put its own table in place yet.
static REPLACED: AtomicBool = AtomicBool::new(false);

const FUNCTIONS: &[(&CStr, lua::CFunction)] = &[
    (c"speak", speak),
    (c"stop", stop),
    (c"log", log_line),
    (c"platform", platform),
    (c"clock", clock),
    (c"generation", generation),
    (c"read", read),
    (c"list", list),
    (c"hash", hash),
    (c"read_data", read_data),
    (c"write_data", write_data),
    (c"input_events", input_events),
    (c"set_swallowed", set_swallowed),
    (c"press_key", press_key),
    (c"press_button", press_button),
    (c"play_chime", play_chime),
    (c"listener", listener),
    (c"game_text", game_text),
    (c"game_text_status", game_text_status),
    (c"menu_events", menu_events),
    (c"controls", controls_list),
    (c"menu_texts", menu_texts),
    (c"menu_refocus", menu_refocus),
    (c"save_slot", save_slot),
    (c"gamepad_glyphs", gamepad_glyphs),
    (c"gamepad_type", gamepad_type),
    (c"path", walk_path),
];

/// Whether the table is in place in the current environment, as far as the
/// last check knows.
pub fn installed() -> bool {
    REPLACED.load(Ordering::Relaxed) && CHECKED_GENERATION.load(Ordering::Relaxed) == lua::generation()
}

/// Checks for the table at the next frame instead of waiting.
pub fn recheck() {
    NEXT_CHECK_FRAME.store(0, Ordering::Relaxed);
}

/// Called every frame from the tick, on the main thread.
pub fn on_frame() {
    let frame = crate::tick::frames();
    let generation = lua::generation();
    let new_environment = CHECKED_GENERATION.load(Ordering::Relaxed) != generation;
    if !new_environment && frame < NEXT_CHECK_FRAME.load(Ordering::Relaxed) {
        return;
    }
    let replace = !REPLACED.load(Ordering::Relaxed);
    let installed = lua::with_state(|lua| {
        if !replace && lua.global_is_table(TABLE) {
            return false;
        }
        lua.set_function_table(TABLE, FUNCTIONS);
        true
    });
    match installed {
        Ok(true) => {
            REPLACED.store(true, Ordering::Relaxed);
            log::log(&format!("installed {} in Lua environment generation {generation}", TABLE.to_string_lossy()));
        }
        Ok(false) => {}
        Err(_) => return,
    }
    CHECKED_GENERATION.store(generation, Ordering::Relaxed);
    NEXT_CHECK_FRAME.store(frame + CHECK_EVERY, Ordering::Relaxed);
}

/// Runs a bridge function body with its arguments; the body returns how
/// many values it pushed.
fn with_args(state: *mut c_void, body: impl FnOnce(&lua::Args) -> c_int) -> c_int {
    // SAFETY: Lua calls bridge functions with its own state.
    match unsafe { lua::Args::of(state) } {
        Some(args) => body(&args),
        None => 0,
    }
}

/// Pushes `nil, message` for a failure.
fn fail(args: &lua::Args, message: &str) -> c_int {
    args.push_nil();
    args.push_string(message);
    2
}

/// `speak(text, interrupt)`: speaks through the screen reader; queued unless
/// `interrupt` is true.
unsafe extern "C" fn speak(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        if let Some(text) = args.string(1) {
            speech::speak(&text, args.boolean(2));
        }
        0
    })
}

/// `stop()`: silences speech in progress.
unsafe extern "C" fn stop(_state: *mut c_void) -> c_int {
    speech::stop();
    0
}

/// `log(text)`: writes a line to the mod's log.
unsafe extern "C" fn log_line(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        if let Some(text) = args.string(1) {
            log::log(&format!("lua: {text}"));
        }
        0
    })
}

/// `platform()`: "macos" or "windows".
unsafe extern "C" fn platform(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        args.push_string(if cfg!(target_os = "macos") { "macos" } else { "windows" });
        1
    })
}

/// `clock()`: seconds since the game started, from a clock that keeps
/// running across reloads.
unsafe extern "C" fn clock(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        // SAFETY: the loader's clock.
        let seconds = crate::host().map_or(0.0, |host| unsafe { (host.clock)() });
        args.push_number(seconds);
        1
    })
}

/// `generation()`: how many times the game has re-run its scripts since
/// this core started, which may replace game functions the mod wrapped.
unsafe extern "C" fn generation(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        args.push_number(lua::generation() as f64);
        1
    })
}

/// `read(path)`: an installed mod file's text, such as `lua/core/text.lua`.
unsafe extern "C" fn read(state: *mut c_void) -> c_int {
    with_args(state, |args| match files::read_installed(&args.string(1).unwrap_or_default()) {
        Ok(text) => {
            args.push_string(&text);
            1
        }
        Err(err) => fail(args, &err),
    })
}

/// `list(folder)`: the installed files below a folder, one relative path
/// per line, sorted.
unsafe extern "C" fn list(state: *mut c_void) -> c_int {
    with_args(state, |args| match files::list_installed(&args.string(1).unwrap_or_default()) {
        Ok(files) => {
            args.push_string(&files.join("\n"));
            1
        }
        Err(err) => fail(args, &err),
    })
}

/// `hash(folder)`: a hash of the installed files below a folder, which
/// changes when any of them does.
unsafe extern "C" fn hash(state: *mut c_void) -> c_int {
    with_args(state, |args| match files::installed_hash(&args.string(1).unwrap_or_default()) {
        Ok(hash) => {
            args.push_string(&hash);
            1
        }
        Err(err) => fail(args, &err),
    })
}

/// `read_data(name)`: a data file's text, or nil if it does not exist.
unsafe extern "C" fn read_data(state: *mut c_void) -> c_int {
    with_args(state, |args| match files::read_data(&args.string(1).unwrap_or_default()) {
        Ok(Some(text)) => {
            args.push_string(&text);
            1
        }
        Ok(None) => {
            args.push_nil();
            1
        }
        Err(err) => fail(args, &err),
    })
}

/// `write_data(name, text)`: replaces a data file; true when written.
unsafe extern "C" fn write_data(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        let name = args.string(1).unwrap_or_default();
        let Some(text) = args.string(2) else { return fail(args, "write_data needs text") };
        match files::write_data(&name, &text) {
            Ok(()) => {
                args.push_boolean(true);
                1
            }
            Err(err) => fail(args, &err),
        }
    })
}

/// `input_events()`: the key and gamepad events since the last call, one
/// per line (see `input::take_events`).
unsafe extern "C" fn input_events(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        args.push_string(&input::take_events());
        1
    })
}

/// `set_swallowed(spec)`: what the game must not see (see
/// `input::set_swallowed`). Called every frame; unchanged specs are cheap.
unsafe extern "C" fn set_swallowed(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        input::set_swallowed(input::Layer::Lua, &args.string(1).unwrap_or_default());
        0
    })
}

/// Milliseconds at argument 2, or the default press length.
fn hold(args: &lua::Args) -> Duration {
    args.number(2)
        .filter(|ms| *ms > 0.0)
        .map_or(input::DEFAULT_PRESS, |ms| Duration::from_millis(ms as u64))
}

/// `press_key(code, milliseconds)`: holds a key for the game to see.
unsafe extern "C" fn press_key(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        if let Some(code) = args.number(1) {
            input::press_key(code as u16, hold(args));
        }
        0
    })
}

/// `press_button(button, milliseconds)`: holds a gamepad button for the game.
unsafe extern "C" fn press_button(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        if let Some(button) = args.number(1) {
            input::press_button(button as i32, hold(args));
        }
        0
    })
}

/// `play_chime(x, y)`: plays the spike's chime at a world position through
/// the game's FMOD.
unsafe extern "C" fn play_chime(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        match (args.number(1), args.number(2)) {
            (Some(x), Some(y)) => {
                if let Err(err) = audio::play_chime(x as f32, y as f32) {
                    log::log(&format!("audio: {err}"));
                }
            }
            _ => log::log("audio: play_chime needs x and y"),
        }
        0
    })
}

/// `listener()`: the audio listener's world x, y and height, or nothing if
/// unknown.
unsafe extern "C" fn listener(state: *mut c_void) -> c_int {
    with_args(state, |args| match audio::listener() {
        Some((x, y, height)) => {
            args.push_number(f64::from(x));
            args.push_number(f64::from(y));
            args.push_number(f64::from(height));
            3
        }
        None => 0,
    })
}

/// `game_text(lang, id)`: a game text entry's display name and description
/// (each a string, or nil if the entry has none) in a language, as named by
/// the game's `GetLanguage({})`, read from the game's text files: English
/// fills in whatever the language lacks, and `InheritFrom` is resolved, so a
/// boon's empty base strings count as present. Nothing (nil) when neither
/// the language nor English has the id. `nil, nil, "loading"` while the
/// language or English is still loading; the first call for a language
/// starts it loading. A language the game has no folder for is English.
/// Text is as written in the files, markup and all.
unsafe extern "C" fn game_text(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        let (Some(lang), Some(id)) = (args.string(1), args.string(2)) else {
            return fail(args, "game_text needs a language and an id");
        };
        let push = |text: Option<String>| match text {
            Some(text) => args.push_string(&text),
            None => args.push_nil(),
        };
        match gametext::lookup(&lang, &id) {
            gametext::Lookup::Found { display_name, description } => {
                push(display_name);
                push(description);
                2
            }
            gametext::Lookup::Unknown => 0,
            gametext::Lookup::Loading => {
                args.push_nil();
                args.push_nil();
                args.push_string("loading");
                3
            }
        }
    })
}

/// `game_text_status()`: one line per language asked for, with its entry
/// count and load time, or that it is loading, missing or failed.
unsafe extern "C" fn game_text_status(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        args.push_string(&gametext::status());
        1
    })
}

/// `menu_events()`: the C++ menu focus events since the last call, one per
/// line (see `menus::take_events`).
unsafe extern "C" fn menu_events(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        args.push_string(&menus::take_events());
        1
    })
}

/// `controls()`: the game's controls and their bindings, one per line (see
/// `controls::describe`).
unsafe extern "C" fn controls_list(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        args.push_string(&controls::describe());
        1
    })
}

/// `gamepad_glyphs()`: whether the game shows gamepad buttons rather than
/// keys for its controls, or nil if that is unknown.
unsafe extern "C" fn gamepad_glyphs(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        match controls::gamepad_glyphs() {
            Some(gamepad) => args.push_boolean(gamepad),
            None => args.push_nil(),
        }
        1
    })
}

/// `menu_texts()`: the text boxes of the C++ menu screen in focus, one per
/// line (see `menus::screen_texts`), or nil when it has closed.
unsafe extern "C" fn menu_texts(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        match menus::screen_texts() {
            Some(text) => args.push_string(&text),
            None => args.push_nil(),
        }
        1
    })
}

/// `menu_refocus()`: reports the focus of the newest open C++ menu screen
/// as a focus event, for when a dialog over it has closed; returns whether
/// there was one (see `menus::refocus`).
unsafe extern "C" fn menu_refocus(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        args.push_boolean(menus::refocus());
        1
    })
}

/// `save_slot(index)`: whether the open save slot screen's slot `index`
/// (from 1) holds a save, whether its God Mode label is shown, and the
/// label's text; nothing when no save slot screen is open (see
/// `menus::save_slot`).
unsafe extern "C" fn save_slot(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        let slot = args.number(1).filter(|index| *index >= 1.0).and_then(|index| menus::save_slot(index as usize));
        let Some(slot) = slot else { return 0 };
        args.push_boolean(slot.saved);
        args.push_boolean(slot.god_mode);
        args.push_string(&slot.god_mode_label);
        3
    })
}

/// `gamepad_type()`: SDL's type number for the first connected game
/// controller, or nil when there is none (see `controls::gamepad_type`).
unsafe extern "C" fn gamepad_type(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        match controls::gamepad_type() {
            Some(kind) => args.push_number(f64::from(kind)),
            None => args.push_nil(),
        }
        1
    })
}

/// `path(id, x, y, success_distance[, hop])`: whether the unit with this
/// object id could walk from where it stands to (x, y), arriving within
/// `success_distance`, by the engine's own pathfinder, also stepping `hop`
/// units at a time when given (a dash): its result (0 already there, 1 a
/// path, 2 or 3 it gave up partway, 4 no path), then, when it has nodes,
/// where the path ends, x and y, and its long steps as text, each
/// "x1,y1,x2,y2" and separated by ";" (empty when there are none). Nothing
/// when the pathfinder or the unit is not there (see `path::walk`).
unsafe extern "C" fn walk_path(state: *mut c_void) -> c_int {
    with_args(state, |args| {
        let numbers: Vec<Option<f64>> = (1..=4).map(|i| args.number(i)).collect();
        let [Some(id), Some(x), Some(y), Some(success)] = numbers[..] else {
            return fail(args, "path needs an id, a point and a success distance");
        };
        let hop = args.number(5).unwrap_or(0.0);
        let Some(walk) = path::walk(id as i32, x as f32, y as f32, success as f32, hop as f32) else {
            return 0;
        };
        args.push_number(f64::from(walk.result));
        match walk.end {
            Some((end_x, end_y)) => {
                args.push_number(f64::from(end_x));
                args.push_number(f64::from(end_y));
                let hops: Vec<String> =
                    walk.hops.iter().map(|((ax, ay), (bx, by))| format!("{ax},{ay},{bx},{by}")).collect();
                args.push_string(&hops.join(";"));
                4
            }
            None => 1,
        }
    })
}
