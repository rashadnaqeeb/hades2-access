//! Installing the Lua host and calling its tick.
//!
//! The Lua host (`lua/host/host.lua`, global `Hades2AccessHost`) is small and
//! stays put: it keeps the wraps of game functions and loads, reloads and
//! disposes the Lua module, which holds the mod's behavior. Each fresh Lua
//! environment starts without it, so once the bridge is in place the host
//! file is run; then `Hades2AccessHost.tick(dt, generation)` is called every
//! frame. Running the host file again is safe (it keeps its state), which is
//! how `/reload` applies a changed host.
//!
//! A failing host is logged once per distinct error and retried at most every
//! [`RETRY_FRAMES`] frames, so a broken file cannot flood the log.

use std::ffi::CStr;
use std::sync::Mutex;
use std::time::Instant;

use hades2access_common::{hash, log};

use crate::{bridge, files, lua};

pub const TABLE: &CStr = c"Hades2AccessHost";
const FILE: &str = "lua/host/host.lua";
const CHUNK_NAME: &CStr = c"@lua/host/host.lua";
const RETRY_FRAMES: u64 = 120;
/// The longest frame time passed to Lua, so a long stall (a save load, a
/// breakpoint) does not look like one giant step.
const MAX_DT: f64 = 0.25;

struct State {
    last_frame: Option<Instant>,
    next_attempt: u64,
    last_error: String,
    repeats: u64,
}

static STATE: Mutex<State> =
    Mutex::new(State { last_frame: None, next_attempt: 0, last_error: String::new(), repeats: 0 });

/// Called every frame from the tick, on the main thread.
pub fn on_frame() {
    let Ok(mut state) = STATE.lock() else { return };
    let now = Instant::now();
    let dt = state.last_frame.map_or(0.0, |last| now.duration_since(last).as_secs_f64().min(MAX_DT));
    state.last_frame = Some(now);
    if !bridge::installed() {
        return;
    }
    let generation = lua::generation() as f64;
    let result = lua::with_state(|lua| match lua.call_field(TABLE, c"tick", &[dt, generation]) {
        Ok(true) => Ok(()),
        Ok(false) => {
            // A reset environment can be open before the bridge's next
            // check puts the native table back; the host needs it first.
            if !lua.global_is_table(bridge::TABLE) {
                bridge::recheck();
                return Ok(());
            }
            let frame = crate::tick::frames();
            if frame < state.next_attempt {
                return Ok(());
            }
            state.next_attempt = frame + RETRY_FRAMES;
            install(lua).map(|report| log::log(&report))
        }
        Err(err) => Err(format!("host tick failed: {err}")),
    });
    if let Ok(Err(err)) = result {
        report(&mut state, err);
    }
}

fn report(state: &mut State, error: String) {
    if error == state.last_error {
        state.repeats += 1;
        return;
    }
    if state.repeats > 0 {
        log::log(&format!("(the previous error repeated {} more times)", state.repeats));
    }
    log::log(&error);
    state.last_error = error;
    state.repeats = 0;
}

/// Runs the host file and records its hash in the host table.
fn install(lua: &lua::Lua) -> Result<String, String> {
    let source = files::read_installed(FILE).map_err(|e| format!("Lua host not loaded: {e}"))?;
    let digest = format!("{:016x}", hash::of(source.as_bytes()));
    lua.run(&source, CHUNK_NAME).map_err(|e| format!("Lua host failed to load: {e}"))?;
    lua.run(&format!("Hades2AccessHost.source_hash = '{digest}'"), c"=hades2access")
        .map_err(|e| format!("Lua host did not set up its table: {e}"))?;
    Ok(format!("Lua host loaded in environment generation {}", lua::generation()))
}

/// The Lua half of `/reload`: runs the host file again if it changed, then
/// has the host reload the module if it changed (always, if `force`).
/// Returns the report.
pub fn reload(lua: &lua::Lua, force: bool) -> String {
    let mut report = String::new();
    let current = lua.eval("return Hades2AccessHost and Hades2AccessHost.source_hash");
    match files::read_installed(FILE) {
        Ok(source) if format!("{:016x}", hash::of(source.as_bytes())) == current.trim() => {
            report.push_str("lua host: unchanged\n");
        }
        Ok(_) => match install(lua) {
            Ok(_) => report.push_str("lua host: reloaded\n"),
            Err(err) => {
                report.push_str(&format!("lua host: {err}\n"));
                return report;
            }
        },
        Err(err) => {
            report.push_str(&format!("lua host: {err}\n"));
            return report;
        }
    }
    let call = if force { "return Hades2AccessHost.reload(true)" } else { "return Hades2AccessHost.reload(false)" };
    report.push_str(&lua.eval(call));
    report.push('\n');
    report
}
