//! The Win32 declarations the entry layer uses.

use std::ffi::c_void;

pub type Bool = i32;
pub type Hwnd = *mut c_void;

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct Point {
    pub x: i32,
    pub y: i32,
}

/// `MSG`.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct Msg {
    pub hwnd: Hwnd,
    pub message: u32,
    pub wparam: usize,
    pub lparam: isize,
    pub time: u32,
    pub pt: Point,
    pub private: u32,
}

pub const PM_REMOVE: u32 = 0x1;
pub const WM_KEYDOWN: u32 = 0x100;
pub const WM_KEYUP: u32 = 0x101;
pub const WM_SYSKEYDOWN: u32 = 0x104;
pub const WM_SYSKEYUP: u32 = 0x105;
pub const WM_MOUSEMOVE: u32 = 0x200;
/// The last mouse message the game reads (`WM_MOUSEHWHEEL`).
pub const WM_MOUSELAST: u32 = 0x20e;
/// The mouse buttons in a mouse message's wParam (`MK_LBUTTON`,
/// `MK_RBUTTON`, `MK_MBUTTON`, `MK_XBUTTON1`, `MK_XBUTTON2`).
pub const MK_BUTTONS: usize = 0x1 | 0x2 | 0x10 | 0x20 | 0x40;
pub const PAGE_READWRITE: u32 = 0x04;
pub const MAPVK_VK_TO_VSC: u32 = 0;
pub const VK_SHIFT: i32 = 0x10;
pub const VK_CONTROL: i32 = 0x11;
pub const VK_MENU: i32 = 0x12;
pub const VK_LWIN: i32 = 0x5b;
pub const VK_RWIN: i32 = 0x5c;

#[link(name = "kernel32")]
unsafe extern "system" {
    pub fn GetModuleHandleW(name: *const u16) -> *mut c_void;
    pub fn VirtualProtect(address: *mut c_void, size: usize, protect: u32, old: *mut u32) -> Bool;
    pub fn DisableThreadLibraryCalls(module: *mut c_void) -> Bool;
    pub fn GetCurrentThreadId() -> u32;
    pub fn GetTickCount() -> u32;
}

#[link(name = "user32")]
unsafe extern "system" {
    pub fn MapVirtualKeyW(code: u32, map_type: u32) -> u32;
    pub fn GetCursorPos(point: *mut Point) -> Bool;
    pub fn EnumThreadWindows(thread: u32, callback: extern "system" fn(Hwnd, isize) -> Bool, param: isize) -> Bool;
    pub fn IsWindowVisible(window: Hwnd) -> Bool;
    pub fn GetKeyState(key: i32) -> i16;
}
