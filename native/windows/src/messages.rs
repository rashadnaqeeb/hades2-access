//! The game's message pump: `PeekMessageA`, replaced in the executable's
//! import table.
//!
//! The engine pumps window messages on its main thread with `PeekMessageA`,
//! `TranslateMessage` and `DispatchMessageA` (spike W0). Its pump removes
//! messages until the queue is empty, once per frame, so the call that finds
//! the queue empty is the frame tick: it runs on the main thread, outside
//! any Lua call, at the frame rate. Keyboard messages pass through the same
//! call before the game sees them (see `input.rs`).
//!
//! Which call is really once per frame is spike W2's question, so the rates
//! of the candidates (empty pumps, all `PeekMessageA` calls, and
//! `SDL_GameControllerUpdate`, which the engine calls from `sgg::App::Update`)
//! are logged for comparison.

use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Mutex, OnceLock};
use std::time::{Duration, Instant};

use hades2access_common::log;
use hades2access_loader::host;

use crate::input;
use crate::pe;
use crate::win::{self, Bool, Hwnd, Msg};

type PeekMessageFn = unsafe extern "system" fn(*mut Msg, Hwnd, u32, u32, u32) -> Bool;
type ControllerUpdateFn = unsafe extern "C" fn();

/// Most queued key messages dropped in one call before giving the game
/// control back.
const MAX_SWALLOWED_PER_CALL: usize = 32;
/// How often the tick candidates' rates are logged: often at first, while
/// the game starts and the player reaches the menu, then rarely.
const STATS_EARLY: Duration = Duration::from_secs(10);
const STATS_LATE: Duration = Duration::from_secs(60);
const STATS_EARLY_FOR: Duration = Duration::from_secs(120);

static ORIGINAL_PEEK: OnceLock<PeekMessageFn> = OnceLock::new();
static ORIGINAL_CONTROLLER_UPDATE: OnceLock<ControllerUpdateFn> = OnceLock::new();
static TICK: AtomicBool = AtomicBool::new(false);
static INPUT: AtomicBool = AtomicBool::new(false);
static OFF_MAIN_LOGGED: AtomicBool = AtomicBool::new(false);

static PEEK_CALLS: AtomicU64 = AtomicU64::new(0);
static EMPTY_PEEKS: AtomicU64 = AtomicU64::new(0);
static CONTROLLER_UPDATES: AtomicU64 = AtomicU64::new(0);

struct Stats {
    started: Instant,
    window_start: Instant,
    peeks: u64,
    empties: u64,
    updates: u64,
}

static STATS: Mutex<Option<Stats>> = Mutex::new(None);

/// Turns on the frame tick.
pub fn enable_tick() {
    if hook_pump() {
        TICK.store(true, Ordering::Relaxed);
    }
    match pe::hook_import("SDL2.dll", "SDL_GameControllerUpdate", controller_update as ControllerUpdateFn as usize) {
        Some(original) => {
            // SAFETY: the replaced import is SDL_GameControllerUpdate, `void (void)`.
            let _ = ORIGINAL_CONTROLLER_UPDATE.set(unsafe { std::mem::transmute::<usize, ControllerUpdateFn>(original) });
            log::log("counting SDL_GameControllerUpdate calls for comparison");
        }
        None => log::log("SDL_GameControllerUpdate is not imported; not counted"),
    }
}

/// Turns on keyboard filtering and injection.
pub fn enable_input() {
    if hook_pump() {
        INPUT.store(true, Ordering::Relaxed);
    }
}

/// Replaces the `PeekMessageA` import once; true if it is in place.
fn hook_pump() -> bool {
    if ORIGINAL_PEEK.get().is_some() {
        return true;
    }
    match pe::hook_import("USER32.dll", "PeekMessageA", peek_message as PeekMessageFn as usize) {
        Some(original) => {
            // SAFETY: the replaced import is PeekMessageA, whose signature
            // PeekMessageFn matches.
            let _ = ORIGINAL_PEEK.set(unsafe { std::mem::transmute::<usize, PeekMessageFn>(original) });
            log::log("message pump hook installed on PeekMessageA");
            true
        }
        None => {
            log::log("message pump hook not installed: PeekMessageA is not imported");
            false
        }
    }
}

unsafe extern "system" fn peek_message(msg: *mut Msg, window: Hwnd, first: u32, last: u32, remove: u32) -> Bool {
    let Some(original) = ORIGINAL_PEEK.get() else { return 0 };
    PEEK_CALLS.fetch_add(1, Ordering::Relaxed);
    let main = log::is_main_thread();
    if !main && !OFF_MAIN_LOGGED.swap(true, Ordering::Relaxed) {
        log::log("PeekMessageA called off the main thread; those calls are passed through");
    }
    let removing = remove & win::PM_REMOVE != 0;
    let filtering = main && removing && INPUT.load(Ordering::Relaxed);
    if filtering && let Some(injected) = input::injected_message(window, first, last) {
        // SAFETY: the game passes a writable MSG.
        unsafe { msg.write(injected) };
        return 1;
    }
    // SAFETY: the game's own arguments, passed to the real function.
    let mut result = unsafe { original(msg, window, first, last, remove) };
    if filtering {
        for _ in 0..MAX_SWALLOWED_PER_CALL {
            // SAFETY: PeekMessageA filled the MSG when it returned nonzero.
            if result == 0 || !input::report_message(unsafe { &mut *msg }) {
                break;
            }
            // SAFETY: as above.
            result = unsafe { original(msg, window, first, last, remove) };
        }
    }
    if result == 0 && main && removing && TICK.load(Ordering::Relaxed) {
        EMPTY_PEEKS.fetch_add(1, Ordering::Relaxed);
        host::frame();
        log_stats();
    }
    result
}

unsafe extern "C" fn controller_update() {
    CONTROLLER_UPDATES.fetch_add(1, Ordering::Relaxed);
    if let Some(original) = ORIGINAL_CONTROLLER_UPDATE.get() {
        // SAFETY: the real SDL_GameControllerUpdate takes no arguments.
        unsafe { original() };
    }
}

/// Logs the tick candidates' rates per second since the last report.
fn log_stats() {
    let Ok(mut stats) = STATS.lock() else { return };
    let now = Instant::now();
    let peeks = PEEK_CALLS.load(Ordering::Relaxed);
    let empties = EMPTY_PEEKS.load(Ordering::Relaxed);
    let updates = CONTROLLER_UPDATES.load(Ordering::Relaxed);
    let Some(s) = stats.as_mut() else {
        *stats = Some(Stats { started: now, window_start: now, peeks, empties, updates });
        return;
    };
    let interval = if now.duration_since(s.started) < STATS_EARLY_FOR { STATS_EARLY } else { STATS_LATE };
    let elapsed = now.duration_since(s.window_start);
    if elapsed < interval {
        return;
    }
    let rate = |count: u64, since: u64| ((count - since) as f64 / elapsed.as_secs_f64()).round();
    log::log(&format!(
        "tick candidates per second: empty pumps {}, PeekMessageA calls {}, SDL_GameControllerUpdate {}",
        rate(empties, s.empties),
        rate(peeks, s.peeks),
        rate(updates, s.updates)
    ));
    s.window_start = now;
    s.peeks = peeks;
    s.empties = empties;
    s.updates = updates;
}
