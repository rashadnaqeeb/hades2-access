//! Development socket: lets Claude drive and inspect the running game.
//!
//! Loopback-only HTTP. It starts only when the marker file
//! `devserver.enable` exists in the mod install directory, because Steam
//! relaunches do not pass environment variables. It lives in the loader so it
//! survives reloads; the loader answers `GET /health` and the native half of
//! `POST /reload` itself and passes every other request to the core's routes
//! (`native/core/src/routes.rs`), on the request's own thread.
//!
//! - `GET /health`: answers without touching the game or the core.
//! - `POST /reload`: replaces the native core if its file changed, then has
//!   the core reload the Lua host and module if they changed. The body
//!   `force` reloads the Lua module even if unchanged.
//!
//! Compiled only with the `devserver` feature, which player builds leave out.

use std::io::{BufRead, BufReader, Read, Write};
use std::net::{TcpListener, TcpStream};
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;

use hades2access_common::{log, paths};

use crate::host;

pub const PORT: u16 = 8790;
pub const MARKER: &str = "devserver.enable";

const MAX_BODY: usize = 1 << 20;
const RELOAD_TIMEOUT: Duration = Duration::from_secs(20);

/// Frame ticks seen by the loader, for `/health`.
static FRAMES: AtomicU64 = AtomicU64::new(0);

/// Counts a frame tick. Called by the platform layer's tick.
pub fn count_frame() {
    FRAMES.fetch_add(1, Ordering::Relaxed);
}

/// Whether the dev marker exists.
pub fn enabled() -> bool {
    paths::mod_install_dir().is_some_and(|dir| dir.join(MARKER).exists())
}

/// Starts the socket if the marker file exists.
pub fn start_if_enabled() {
    if !enabled() {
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
    let spawned = std::thread::Builder::new().name("devserver".into()).spawn(move || {
        for stream in listener.incoming().flatten() {
            let _ = std::thread::Builder::new().name("devserver-request".into()).spawn(move || handle(stream));
        }
    });
    if let Err(err) = spawned {
        log::log(&format!("dev server: cannot start thread: {err}"));
    }
}

fn handle(mut stream: TcpStream) {
    let _ = stream.set_read_timeout(Some(Duration::from_secs(5)));
    let (status, body) = match read_request(&stream) {
        Ok((method, path, body)) => route(&method, &path, &body),
        Err(err) => (400, format!("bad request: {err}\n")),
    };
    let reason = match status {
        200 => "OK",
        400 => "Bad Request",
        404 => "Not Found",
        503 => "Service Unavailable",
        _ => "Internal Server Error",
    };
    let response = format!(
        "HTTP/1.1 {status} {reason}\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}",
        body.len()
    );
    let _ = stream.write_all(response.as_bytes());
}

fn route(method: &str, path: &str, body: &str) -> (u16, String) {
    match (method, path) {
        ("GET", "/health") => (
            200,
            format!(
                "ok, frame {}, core {}\n",
                FRAMES.load(Ordering::Relaxed),
                if host::core().is_some() { "running" } else { "not loaded" }
            ),
        ),
        ("POST", "/reload") => {
            let mut report = host::request_reload(RELOAD_TIMEOUT);
            match host::request(method, path, body) {
                Some((_, lua)) => report.push_str(&lua),
                None => report.push_str("lua: no core to reload it\n"),
            }
            (200, report)
        }
        _ => host::request(method, path, body).unwrap_or((503, "the native core is not loaded\n".into())),
    }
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
