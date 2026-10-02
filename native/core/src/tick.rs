//! The per-frame tick on the game's main thread.
//!
//! The loader calls [`frame`] once per game frame from a function the engine
//! calls on its main thread every frame (on macOS,
//! `-[MetalKitApplication update]`; on Windows, the end of the game's message
//! pump in `PeekMessageA`). It is the only place native code calls into Lua,
//! and it runs in a fixed order: watch the Lua environment, keep the native
//! bridge and the Lua host installed, tick the Lua host, then the C++ menu
//! reader and dev server jobs.
//!
//! During loading the engine calls its update in a tight loop, tens of
//! thousands of times a second, so everything here must stay cheap.

use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Mutex;
use std::time::{Duration, Instant};

use hades2access_common::log;

static FRAMES: AtomicU64 = AtomicU64::new(0);

/// Frames per second over the last completed window. A high rate means the
/// engine is in its loading loop. Unknown, and so treated as loading, until
/// the first window after this core started completes.
static RECENT_RATE: AtomicU64 = AtomicU64::new(u64::MAX);
const RATE_WINDOW: Duration = Duration::from_millis(250);

struct RateWindow {
    start: Instant,
    frames: u64,
}

static RATE: Mutex<Option<RateWindow>> = Mutex::new(None);

/// Runs one frame's worth of native work.
pub fn frame() {
    let frames = FRAMES.fetch_add(1, Ordering::Relaxed) + 1;
    if frames == 1 {
        log::log(&format!("first frame tick, on main thread: {}", log::is_main_thread()));
    }
    measure_rate(frames);
    crate::lua::on_frame();
    crate::bridge::on_frame();
    crate::luahost::on_frame();
    crate::menus::on_frame();
    #[cfg(feature = "devserver")]
    crate::routes::pump();
}

/// Number of frames ticked since the process started.
pub fn frames() -> u64 {
    FRAMES.load(Ordering::Relaxed)
}

/// Frames per second over the last completed quarter-second window.
pub fn recent_rate() -> u64 {
    RECENT_RATE.load(Ordering::Relaxed)
}

fn measure_rate(frames: u64) {
    let Ok(mut window) = RATE.lock() else { return };
    let now = Instant::now();
    match window.as_ref() {
        Some(w) if now.duration_since(w.start) >= RATE_WINDOW => {
            let rate = (frames - w.frames) as f64 / now.duration_since(w.start).as_secs_f64();
            RECENT_RATE.store(rate as u64, Ordering::Relaxed);
            *window = Some(RateWindow { start: now, frames });
        }
        Some(_) => {}
        None => *window = Some(RateWindow { start: now, frames }),
    }
}
