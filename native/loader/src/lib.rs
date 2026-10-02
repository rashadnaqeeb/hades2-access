//! Hades 2 Access loader: the permanent part of the native host.
//!
//! The platform entry layers install every hook the game calls into (the
//! frame tick, keyboard, gamepad, C++ menus) and route them here; this crate
//! forwards each to the current core, which it loads from a fresh copy of the
//! core library and replaces on `/reload` (see [`host`]). Before a core is
//! loaded, and if loading fails, every hook passes the game's input through
//! untouched. The development socket lives here too, so it survives reloads.

pub mod host;
#[cfg(feature = "devserver")]
pub mod devsocket;
