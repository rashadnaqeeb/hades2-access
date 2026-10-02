//! Hades 2 Access shared native core.
//!
//! Native code provides capabilities (logging, speech, input, persistence,
//! audio, the dev server) and holds no game behavior; behavior lives in the
//! Lua mod. Platform entry crates (`native/macos`, later `native/windows`) are
//! thin layers that call into this crate.
//!
//! The `devserver` feature compiles in the development server; player builds
//! leave it out.

pub mod audio;
pub mod bridge;
#[cfg(feature = "devserver")]
pub mod devserver;
pub mod dylib;
pub mod input;
pub mod log;
pub mod lua;
pub mod menus;
pub mod paths;
pub mod speech;
pub mod tick;
