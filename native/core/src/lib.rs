//! Hades 2 Access native core.
//!
//! Native code provides capabilities (logging, speech, input, files, audio,
//! the game's text, C++ menu events, the dev server routes) and holds no
//! game behavior; behavior lives in the Lua mod. The loader
//! (`native/loader`) loads this library from a fresh copy, starts it with
//! [`hades2access_core_start`], and calls it through the table it returns;
//! on `/reload` it shuts this copy down and starts a new one. So everything here must start from nothing and stop cleanly: a
//! thread or hook a shutdown misses keeps running beside the next core.
//!
//! The `devserver` feature compiles in the development routes; player
//! builds leave it out.

use std::ffi::c_void;
use std::sync::OnceLock;

use hades2access_common::abi::{self, CoreApi, HostApi, InjectedKey, Reply, Str};
use hades2access_common::log;

pub mod audio;
pub mod bridge;
pub mod controls;
pub mod eastl;
pub mod files;
pub mod gametext;
pub mod input;
pub mod lua;
pub mod luahost;
pub mod menus;
pub mod path;
#[cfg(feature = "devserver")]
pub mod routes;
pub mod sjson;
pub mod speech;
pub mod symbols;
pub mod tick;

static HOST: OnceLock<&'static HostApi> = OnceLock::new();

/// The loader's table.
pub fn host() -> Option<&'static HostApi> {
    HOST.get().copied()
}

static API: CoreApi = CoreApi {
    abi_version: abi::ABI_VERSION,
    frame,
    shutdown,
    key_event,
    next_injected_key,
    key_held_override,
    filter_button,
    filter_axis,
    filter_mouse,
    menu_selected,
    menu_editing,
    menu_input,
    request,
    free_reply,
};

#[unsafe(no_mangle)]
pub extern "C" fn hades2access_core_abi() -> u32 {
    abi::ABI_VERSION
}

/// Starts the core: called once per loaded copy, on the main thread.
///
/// # Safety
/// `host` must point at the loader's table, which outlives this library.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn hades2access_core_start(host: *const HostApi) -> *const CoreApi {
    // SAFETY: the loader passes its own table, which lives for the process.
    let Some(host) = (unsafe { host.as_ref() }) else { return std::ptr::null() };
    log::set_sink(host.log);
    log::set_main_thread_id(host.main_thread_id);
    let _ = HOST.set(host);
    log::log("core starting");
    speech::start();
    symbols::resolve_lua();
    symbols::resolve_audio();
    menus::resolve();
    controls::resolve();
    path::resolve();
    gametext::start();
    log::log("core started");
    &API
}

unsafe extern "C" fn frame() {
    tick::frame();
}

unsafe extern "C" fn shutdown() {
    log::log("core shutting down");
    #[cfg(feature = "devserver")]
    routes::shutdown();
    speech::shutdown();
    gametext::shutdown();
    log::log("core shut down");
}

unsafe extern "C" fn key_event(code: u16, action: u8, modifiers: u8, repeat: bool, injected: bool) -> bool {
    input::on_key(code, action, modifiers, repeat, injected)
}

unsafe extern "C" fn next_injected_key(out: *mut InjectedKey) -> bool {
    match input::next_injected_key() {
        Some(key) => {
            // SAFETY: the loader passes a writable key.
            unsafe { out.write(key) };
            true
        }
        None => false,
    }
}

unsafe extern "C" fn key_held_override(code: u16) -> i8 {
    match input::key_held_override(code) {
        Some(true) => 1,
        Some(false) => 0,
        None => -1,
    }
}

unsafe extern "C" fn filter_button(button: i32, pressed: bool) -> bool {
    input::filter_button(button, pressed)
}

unsafe extern "C" fn filter_axis(axis: i32, value: i16) -> i16 {
    input::filter_axis(axis, value)
}

unsafe extern "C" fn filter_mouse(x: *mut i32, y: *mut i32, buttons: u32) -> u32 {
    // SAFETY: the loader passes its own live locals.
    let (Some(x), Some(y)) = (unsafe { x.as_mut() }, unsafe { y.as_mut() }) else { return buttons };
    let (new_x, new_y, buttons) = input::filter_mouse(*x, *y, buttons);
    (*x, *y) = (new_x, new_y);
    buttons
}

unsafe extern "C" fn menu_selected(component: *const c_void, is_button: bool) {
    // SAFETY: the loader calls this inside the game's handler with a live
    // component of the hooked classes.
    unsafe { menus::on_selected(component.cast(), is_button) };
}

unsafe extern "C" fn menu_editing(component: *const c_void, editing: bool) {
    // SAFETY: the loader calls this inside the game's handler with a live
    // slider or number box.
    unsafe { menus::on_editing(component.cast(), editing) };
}

unsafe extern "C" fn menu_input(component: *const c_void) {
    // SAFETY: the loader calls this inside the game's handler with a live
    // slider or number box.
    unsafe { menus::on_input(component.cast()) };
}

unsafe extern "C" fn request(method: Str, path: Str, body: Str) -> Reply {
    #[cfg(feature = "devserver")]
    // SAFETY: the loader passes live text for the call.
    let (status, text) = unsafe { routes::route(method.get(), path.get(), body.get()) };
    #[cfg(not(feature = "devserver"))]
    let (status, text) = {
        let _ = (method, path, body);
        (404u16, String::from("this build has no dev server\n"))
    };
    let bytes = Box::leak(text.into_bytes().into_boxed_slice());
    Reply { status, body: bytes.as_mut_ptr(), len: bytes.len() }
}

unsafe extern "C" fn free_reply(reply: Reply) {
    if !reply.body.is_null() {
        // SAFETY: the body was leaked from a boxed slice of this length.
        drop(unsafe { Box::from_raw(std::ptr::slice_from_raw_parts_mut(reply.body, reply.len)) });
    }
}
