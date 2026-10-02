//! Development server: lets Claude drive and inspect the running game.
//!
//! Loopback-only HTTP. It starts only when the marker file
//! `devserver.enable` exists in the mod install directory, because Steam
//! relaunches do not pass environment variables. Request threads queue jobs;
//! the main-thread tick runs them through the Lua gate and replies.
//!
//! Routes:
//! - `GET /health`: answers without touching the game.
//! - `GET /log`: the mod's log file.
//! - `POST /eval`: the body is Lua source, run in the game; the reply is its
//!   printed output and results.
//! - `GET /input`: recent key and gamepad events as the game would see them.
//! - `POST /input/swallow-keys`, `/input/swallow-buttons`, `/input/swallow-axes`:
//!   the body lists key codes, buttons, or axes to hide from the game (empty
//!   to clear).
//! - `POST /input/press-key`, `/input/press-button`: the body is one key code
//!   or button to press for the game, optionally followed by how many
//!   milliseconds to hold it.
//!
//! Compiled only with the `devserver` feature, which player builds leave out.

use std::collections::VecDeque;
use std::io::{BufRead, BufReader, Read, Write};
use std::net::{TcpListener, TcpStream};
use std::sync::mpsc::{self, Sender};
use std::sync::Mutex;
use std::time::{Duration, Instant};

use crate::{input, log, lua, paths};

pub const PORT: u16 = 8790;
pub const MARKER: &str = "devserver.enable";

/// How long a queued job waits for the Lua gate before giving up.
const JOB_TIMEOUT: Duration = Duration::from_secs(10);
const MAX_BODY: usize = 1 << 20;

struct Job {
    source: String,
    queued: Instant,
    reply: Sender<String>,
}

static JOBS: Mutex<VecDeque<Job>> = Mutex::new(VecDeque::new());

/// Starts the server if the marker file exists.
pub fn start_if_enabled() {
    let Some(dir) = paths::mod_install_dir() else { return };
    if !dir.join(MARKER).exists() {
        return;
    }
    let listener = match TcpListener::bind(("127.0.0.1", PORT)) {
        Ok(listener) => listener,
        Err(err) => {
            log::log(&format!("dev server: cannot listen on port {PORT}: {err}"));
            return;
        }
    };
    log::log(&format!("dev server listening on 127.0.0.1:{PORT}"));
    let spawned = std::thread::Builder::new()
        .name("devserver".into())
        .spawn(move || {
            for stream in listener.incoming().flatten() {
                let _ = std::thread::Builder::new()
                    .name("devserver-request".into())
                    .spawn(move || handle(stream));
            }
        });
    if let Err(err) = spawned {
        log::log(&format!("dev server: cannot start thread: {err}"));
    }
}

/// Runs queued jobs. Called every frame from the tick, on the main thread.
pub fn pump() {
    let Ok(mut jobs) = JOBS.lock() else { return };
    while let Some(job) = jobs.front() {
        match lua::with_state(|lua| lua.eval(&job.source)) {
            Ok(output) => {
                let _ = job.reply.send(output);
                jobs.pop_front();
            }
            Err(why) if job.queued.elapsed() >= JOB_TIMEOUT => {
                let _ = job.reply.send(format!("unavailable: {}", why.describe()));
                jobs.pop_front();
            }
            Err(_) => return,
        }
    }
}

fn handle(mut stream: TcpStream) {
    let _ = stream.set_read_timeout(Some(Duration::from_secs(5)));
    let (status, body) = match read_request(&stream) {
        Ok((method, path, body)) => route(&method, &path, body),
        Err(err) => ("400 Bad Request", format!("bad request: {err}\n")),
    };
    let response = format!(
        "HTTP/1.1 {status}\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}",
        body.len()
    );
    let _ = stream.write_all(response.as_bytes());
}

fn route(method: &str, path: &str, body: String) -> (&'static str, String) {
    match (method, path) {
        ("GET", "/health") => ("200 OK", format!("ok, frame {}\n", crate::tick::frames())),
        ("GET", "/log") => match paths::mod_data_dir().map(|dir| std::fs::read_to_string(dir.join(log::FILE_NAME))) {
            Some(Ok(text)) => ("200 OK", text),
            _ => ("500 Internal Server Error", "cannot read the log\n".into()),
        },
        ("POST", "/eval") => ("200 OK", eval(body) + "\n"),
        ("GET", "/input") => ("200 OK", input::recent()),
        ("POST", "/input/swallow-keys") => {
            input::set_swallowed_keys(numbers(&body));
            ("200 OK", "ok\n".into())
        }
        ("POST", "/input/swallow-buttons") => {
            input::set_swallowed_buttons(numbers(&body));
            ("200 OK", "ok\n".into())
        }
        ("POST", "/input/swallow-axes") => {
            input::set_swallowed_axes(numbers(&body));
            ("200 OK", "ok\n".into())
        }
        ("POST", "/input/press-key") => match press(&body) {
            Some((code, hold)) => {
                input::press_key(code, hold);
                ("200 OK", "ok\n".into())
            }
            None => ("400 Bad Request", "body must be a key code and optional milliseconds\n".into()),
        },
        ("POST", "/input/press-button") => match press(&body) {
            Some((button, hold)) => {
                input::press_button(button, hold);
                ("200 OK", "ok\n".into())
            }
            None => ("400 Bad Request", "body must be a button and optional milliseconds\n".into()),
        },
        _ => ("404 Not Found", "routes: GET /health, GET /log, POST /eval, GET /input, POST /input/{swallow-keys,swallow-buttons,swallow-axes,press-key,press-button}\n".into()),
    }
}

/// Parses whitespace- or comma-separated numbers, skipping anything else.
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

fn numbers<T: std::str::FromStr>(body: &str) -> Vec<T> {
    body.split(|c: char| c.is_whitespace() || c == ',')
        .filter_map(|part| part.parse().ok())
        .collect()
}

fn eval(source: String) -> String {
    let (reply, wait) = mpsc::channel();
    match JOBS.lock() {
        Ok(mut jobs) => jobs.push_back(Job { source, queued: Instant::now(), reply }),
        Err(_) => return "dev server queue unavailable".into(),
    }
    wait.recv_timeout(JOB_TIMEOUT + Duration::from_secs(5))
        .unwrap_or_else(|_| "no reply: the game's main loop is not running".into())
}

/// Reads the request line, headers, and a Content-Length body.
fn read_request(stream: &TcpStream) -> std::io::Result<(String, String, String)> {
    let mut reader = BufReader::new(stream);
    let mut line = String::new();
    reader.read_line(&mut line)?;
    let mut parts = line.split_whitespace();
    let method = parts.next().unwrap_or_default().to_owned();
    let path = parts.next().unwrap_or_default().to_owned();
    let mut length = 0usize;
    loop {
        let mut header = String::new();
        if reader.read_line(&mut header)? == 0 || header.trim().is_empty() {
            break;
        }
        if let Some((name, value)) = header.split_once(':')
            && name.trim().eq_ignore_ascii_case("content-length")
        {
            length = value.trim().parse().unwrap_or(0);
        }
    }
    if length > MAX_BODY {
        return Err(std::io::Error::other("body too large"));
    }
    let mut body = vec![0; length];
    reader.read_exact(&mut body)?;
    Ok((method, path, String::from_utf8_lossy(&body).into_owned()))
}
