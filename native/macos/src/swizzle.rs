//! The frame tick: `-[MetalKitApplication update]`.
//!
//! On macOS the engine's main loop runs inside the app delegate, calling
//! `-[MetalKitApplication update]` once per frame on the main thread (seen in
//! a `sample` of the running game). It pumps AppKit events itself and calls
//! `SDL_PollEvent` only once at startup, so SDL is no use as a frame tick.

use std::sync::OnceLock;

use hades2access_common::log;
use hades2access_loader::host;

use crate::objc::{self, Id, Imp, Sel};

type UpdateFn = extern "C" fn(Id, Sel);

static ORIGINAL_UPDATE: OnceLock<UpdateFn> = OnceLock::new();

/// Installs the frame tick. Called once from the dylib constructor; the
/// game's classes are already registered with the runtime by then.
pub fn install() {
    match objc::replace(c"MetalKitApplication", c"update", update as Imp) {
        Some(original) => {
            // SAFETY: the method's previous implementation has the signature
            // `void (id, SEL)`.
            let original: UpdateFn = unsafe { std::mem::transmute(original) };
            let _ = ORIGINAL_UPDATE.set(original);
            log::log("frame tick installed on -[MetalKitApplication update]");
        }
        None => log::log("frame tick not installed: -[MetalKitApplication update] not found"),
    }
}

extern "C" fn update(this: Id, sel: Sel) {
    if let Some(original) = ORIGINAL_UPDATE.get() {
        original(this, sel);
    }
    host::frame();
}
