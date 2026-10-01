//! Objective-C methods we stand in for.
//!
//! On macOS the engine's main loop runs inside the app delegate, calling
//! `-[MetalKitApplication update]` once per frame on the main thread (seen in
//! a `sample` of the running game). It pumps AppKit events itself and calls
//! `SDL_PollEvent` only once at startup, so SDL is no use as a frame tick.
//! Replacing a method's implementation edits the Objective-C runtime's method
//! table, which is data, so no code pages change. That matters because the
//! game runs natively on arm64 under the hardened runtime.

use std::ffi::{CStr, c_void};
use std::sync::OnceLock;

use hades2access_core::{log, tick};

type Id = *mut c_void;
type Sel = *const c_void;
type Class = *mut c_void;
type Method = *mut c_void;
type Imp = *const c_void;

#[link(name = "objc")]
unsafe extern "C" {
    fn objc_getClass(name: *const i8) -> Class;
    fn sel_registerName(name: *const i8) -> Sel;
    fn class_getInstanceMethod(class: Class, sel: Sel) -> Method;
    fn method_setImplementation(method: Method, imp: Imp) -> Imp;
}

type UpdateFn = extern "C" fn(Id, Sel);

static ORIGINAL_UPDATE: OnceLock<UpdateFn> = OnceLock::new();

/// Installs every method replacement. Called once from the dylib constructor;
/// the game's classes are already registered with the runtime by then.
pub fn install() {
    match replace(c"MetalKitApplication", c"update", update as Imp) {
        Some(original) => {
            // SAFETY: the runtime returned the method's previous
            // implementation, whose signature is `void (id, SEL)`.
            let original: UpdateFn = unsafe { std::mem::transmute(original) };
            let _ = ORIGINAL_UPDATE.set(original);
            log::log("frame tick installed on -[MetalKitApplication update]");
        }
        None => log::log("frame tick not installed: -[MetalKitApplication update] not found"),
    }
}

/// Sets a new implementation for an instance method and returns the old one,
/// or None if the class or method does not exist.
fn replace(class: &CStr, selector: &CStr, imp: Imp) -> Option<Imp> {
    // SAFETY: plain Objective-C runtime queries with valid C strings; the
    // method pointer is checked before use.
    unsafe {
        let class = objc_getClass(class.as_ptr());
        if class.is_null() {
            return None;
        }
        let method = class_getInstanceMethod(class, sel_registerName(selector.as_ptr()));
        if method.is_null() {
            return None;
        }
        Some(method_setImplementation(method, imp))
    }
}

extern "C" fn update(this: Id, sel: Sel) {
    if let Some(original) = ORIGINAL_UPDATE.get() {
        original(this, sel);
    }
    tick::frame();
}
