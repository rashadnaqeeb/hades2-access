//! Development server routes: lets Claude drive and inspect the running game.
//!
//! The loader's socket (`native/loader/src/devsocket.rs`) receives each
//! request and passes it here on the request's own thread. Work that needs
//! Lua is queued as a job; the main-thread tick runs it through the Lua gate
//! and the request thread waits for the reply.
//!
//! - `GET /log`: the mod's log file.
//! - `POST /eval`: the body is Lua source, run in the game; the reply is its
//!   printed output and results.
//! - `POST /reload`: the Lua half of a reload (the loader does the native
//!   half first): the host if its file changed, then the module if its files
//!   changed. The body `force` reloads the module even if unchanged.
//! - `GET /module`: the Lua host and module state, then the game text
//!   languages loaded (see `gametext::status`).
//! - `GET /speech?since=N`: what the mod spoke (see `speech::history`).
//! - `GET /input`: recent key and gamepad events as the game would see them.
//! - `POST /input`: the body is an action id, such as `speech.stop`; the mod
//!   performs it as if its key were pressed.
//! - `POST /input/swallow`: the body is a swallow spec (see
//!   `input::set_swallowed`) the game must not see, in addition to the mod's
//!   own; empty to clear.
//! - `POST /input/press-key`, `/input/press-button`: the body is one key code
//!   or button to press for the game, optionally followed by how many
//!   milliseconds to hold it.
//!
//! Compiled only with the `devserver` feature, which player builds leave out.

use std::collections::VecDeque;
use std::sync::Mutex;
use std::sync::mpsc::{self, Sender};
use std::time::{Duration, Instant};

use hades2access_common::{log, paths};

use crate::{gametext, input, lua, luahost, speech};

/// How long a queued job waits for the Lua gate before giving up.
const JOB_TIMEOUT: Duration = Duration::from_secs(10);

type Work = Box<dyn FnOnce(&lua::Lua) -> String + Send>;

struct Job {
    work: Work,
    queued: Instant,
    reply: Sender<String>,
}

static JOBS: Mutex<VecDeque<Job>> = Mutex::new(VecDeque::new());

/// Runs queued jobs. Called every frame from the tick, on the main thread.
pub fn pump() {
    loop {
        let Some(job) = JOBS.lock().ok().and_then(|mut jobs| jobs.pop_front()) else { return };
        let Job { work, queued, reply } = job;
        // The job is taken out of the queue so its work can run while the
        // queue stays free; one the gate refuses goes back to the front.
        let mut work = Some(work);
        match lua::with_state(|lua| work.take().map(|work| work(lua)).unwrap_or_default()) {
            Ok(output) => {
                let _ = reply.send(output);
            }
            Err(why) if queued.elapsed() >= JOB_TIMEOUT => {
                let _ = reply.send(format!("unavailable: {}\n", why.describe()));
            }
            Err(_) => {
                if let (Some(work), Ok(mut jobs)) = (work, JOBS.lock()) {
                    jobs.push_front(Job { work, queued, reply });
                }
                return;
            }
        }
    }
}

/// Answers every waiting job: the core is being replaced.
pub fn shutdown() {
    let jobs: Vec<Job> = JOBS.lock().map(|mut jobs| jobs.drain(..).collect()).unwrap_or_default();
    for job in jobs {
        let _ = job.reply.send("the native core was replaced before this ran; send it again\n".into());
    }
}

/// Queues work for the main thread and waits for its reply.
fn on_main(work: impl FnOnce(&lua::Lua) -> String + Send + 'static) -> String {
    let (reply, wait) = mpsc::channel();
    match JOBS.lock() {
        Ok(mut jobs) => jobs.push_back(Job { work: Box::new(work), queued: Instant::now(), reply }),
        Err(_) => return "dev server queue unavailable\n".into(),
    }
    wait.recv_timeout(JOB_TIMEOUT + Duration::from_secs(5))
        .unwrap_or_else(|_| "no reply: the game's main loop is not running\n".into())
}

/// Quotes text as a Lua long string, choosing a level the text does not close.
fn long_string(text: &str) -> String {
    let mut level = 0;
    while text.contains(&format!("]{}]", "=".repeat(level))) {
        level += 1;
    }
    let equals = "=".repeat(level);
    format!("[{equals}[\n{text}]{equals}]")
}

pub fn route(method: &str, path: &str, body: &str) -> (u16, String) {
    let (path, query) = path.split_once('?').unwrap_or((path, ""));
    match (method, path) {
        ("GET", "/log") => match paths::mod_data_dir().map(|dir| std::fs::read_to_string(dir.join(log::FILE_NAME))) {
            Some(Ok(text)) => (200, text),
            _ => (500, "cannot read the log\n".into()),
        },
        ("POST", "/eval") => {
            let source = body.to_owned();
            (200, on_main(move |lua| lua.eval(&source) + "\n"))
        }
        ("POST", "/reload") => {
            let force = body.trim() == "force";
            (200, on_main(move |lua| luahost::reload(lua, force)))
        }
        ("GET", "/module") => (
            200,
            on_main(|lua| lua.eval("return Hades2AccessHost and Hades2AccessHost.describe() or 'no Lua host'") + "\n")
                + "game text:\n"
                + &gametext::status(),
        ),
        ("GET", "/speech") => {
            let since = query
                .split('&')
                .find_map(|pair| pair.strip_prefix("since="))
                .and_then(|n| n.parse().ok())
                .unwrap_or(0);
            (200, speech::history(since))
        }
        ("GET", "/input") => (200, input::recent()),
        ("POST", "/input") => {
            let call = format!("return Hades2AccessHost.dev('action', {})", long_string(body.trim()));
            (200, on_main(move |lua| lua.eval(&call) + "\n"))
        }
        ("POST", "/input/swallow") => {
            input::set_swallowed(input::Layer::Dev, body);
            (200, "ok\n".into())
        }
        ("POST", "/input/press-key") => match press(body) {
            Some((code, hold)) => {
                input::press_key(code, hold);
                (200, "ok\n".into())
            }
            None => (400, "body must be a key code and optional milliseconds\n".into()),
        },
        ("POST", "/input/press-button") => match press(body) {
            Some((button, hold)) => {
                input::press_button(button, hold);
                (200, "ok\n".into())
            }
            None => (400, "body must be a button and optional milliseconds\n".into()),
        },
        _ => (
            404,
            "routes: GET /health, GET /log, POST /eval, POST /reload, GET /module, GET /speech?since=N, \
             GET /input, POST /input, POST /input/{swallow,press-key,press-button}\n"
                .into(),
        ),
    }
}

/// Parses a press body: a key code or button, then optional milliseconds.
fn press<T: std::str::FromStr>(body: &str) -> Option<(T, Duration)> {
    let mut parts = body.split(|c: char| c.is_whitespace() || c == ',').filter(|p| !p.is_empty());
    let target = parts.next()?.parse().ok()?;
    let hold = match parts.next() {
        Some(ms) => Duration::from_millis(ms.parse().ok()?),
        None => input::DEFAULT_PRESS,
    };
    Some((target, hold))
}
