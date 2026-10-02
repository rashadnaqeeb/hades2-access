//! Hades 2 Access: what the loader and the core share.
//!
//! The native host is two libraries. The loader is permanent: the platform
//! entry layer (`native/macos`, `native/windows`) with the shared loader
//! crate, holding every hook the game calls into. The core holds every
//! capability and is loaded from a fresh copy each time, so `/reload` can
//! replace it while the game runs. They meet only through the C interface in
//! [`abi`]. This crate is linked into both, so each has its own copy of its
//! statics.

pub mod abi;
pub mod dylib;
pub mod hash;
pub mod log;
pub mod paths;
