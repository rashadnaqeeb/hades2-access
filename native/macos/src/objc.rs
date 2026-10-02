//! Minimal Objective-C runtime access: replacing method implementations and
//! sending messages.
//!
//! Replacing a method's implementation edits the runtime's method table,
//! which is data, so no code pages change. That matters because the game
//! runs natively on arm64 under the hardened runtime.

use std::ffi::{CStr, c_char, c_void};

pub type Id = *mut c_void;
pub type Sel = *const c_void;
pub type Class = *mut c_void;
pub type Imp = *const c_void;
type Method = *mut c_void;

#[link(name = "objc")]
unsafe extern "C" {
    fn objc_getClass(name: *const c_char) -> Class;
    fn sel_registerName(name: *const c_char) -> Sel;
    fn class_getInstanceMethod(class: Class, sel: Sel) -> Method;
    fn method_setImplementation(method: Method, imp: Imp) -> Imp;
    /// Called through a transmuted pointer with each message's real signature.
    pub fn objc_msgSend();
}

pub fn class(name: &CStr) -> Option<Class> {
    // SAFETY: a runtime lookup with a valid C string.
    let class = unsafe { objc_getClass(name.as_ptr()) };
    (!class.is_null()).then_some(class)
}

pub fn sel(name: &CStr) -> Sel {
    // SAFETY: a runtime lookup with a valid C string.
    unsafe { sel_registerName(name.as_ptr()) }
}

/// Sets a new implementation for an instance method and returns the old one,
/// or None if the class or method does not exist.
pub fn replace(class_name: &CStr, selector: &CStr, imp: Imp) -> Option<Imp> {
    let class = class(class_name)?;
    // SAFETY: runtime queries on a live class; the method is checked.
    unsafe {
        let method = class_getInstanceMethod(class, sel(selector));
        if method.is_null() {
            return None;
        }
        Some(method_setImplementation(method, imp))
    }
}

/// `objc_msgSend` as a function of the given signature.
///
/// # Safety
/// `F` must be an `extern "C"` function pointer type matching the method's
/// real signature, with receiver and selector first.
pub unsafe fn msg_send<F: Copy>() -> F {
    let send = objc_msgSend as unsafe extern "C" fn();
    // SAFETY: the caller guarantees F is a function pointer type; casting
    // objc_msgSend to the method's signature is how messages are sent.
    unsafe { std::mem::transmute_copy(&send) }
}
