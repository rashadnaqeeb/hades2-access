//! Loading shared libraries the mod ships (Prism, its plugins) and finding
//! their exports: `dlopen` and `dlsym` on macOS, `LoadLibraryW` and
//! `GetProcAddress` on Windows.

use std::ffi::{CStr, c_void};
use std::path::Path;

/// The file extension of a shared library on this platform.
#[cfg(target_os = "macos")]
pub const EXTENSION: &str = "dylib";
#[cfg(windows)]
pub const EXTENSION: &str = "dll";

/// A loaded library. Never unloaded: the mod keeps what it loads for the
/// life of the process.
#[derive(Clone, Copy)]
pub struct Library(*mut c_void);

// SAFETY: a library handle is a process-wide value usable from any thread.
unsafe impl Send for Library {}
unsafe impl Sync for Library {}

impl Library {
    pub fn open(path: &Path) -> Result<Self, String> {
        // SAFETY: loads a library by path; failure returns null.
        let handle = unsafe { platform::open(path) }?;
        Ok(Self(handle))
    }

    /// The address of an export, or None if the library has no such name.
    pub fn symbol(&self, name: &CStr) -> Option<*const c_void> {
        // SAFETY: a live handle and a NUL-terminated name.
        let address = unsafe { platform::symbol(self.0, name) };
        (!address.is_null()).then_some(address.cast_const())
    }
}

#[cfg(unix)]
mod platform {
    use std::ffi::{CStr, CString, c_char, c_int, c_void};
    use std::path::Path;

    unsafe extern "C" {
        fn dlopen(path: *const c_char, mode: c_int) -> *mut c_void;
        fn dlsym(handle: *mut c_void, symbol: *const c_char) -> *mut c_void;
        fn dlerror() -> *const c_char;
    }
    const RTLD_NOW: c_int = 0x2;

    pub unsafe fn open(path: &Path) -> Result<*mut c_void, String> {
        let c_path = CString::new(path.to_string_lossy().as_bytes()).map_err(|e| e.to_string())?;
        // SAFETY: dlopen with a NUL-terminated path; dlerror's text is copied.
        unsafe {
            let handle = dlopen(c_path.as_ptr(), RTLD_NOW);
            if handle.is_null() {
                let err = dlerror();
                let err = if err.is_null() { "unknown".into() } else { CStr::from_ptr(err).to_string_lossy() };
                return Err(format!("cannot load {}: {err}", path.display()));
            }
            Ok(handle)
        }
    }

    pub unsafe fn symbol(handle: *mut c_void, name: &CStr) -> *mut c_void {
        // SAFETY: the caller passes a live handle.
        unsafe { dlsym(handle, name.as_ptr()) }
    }
}

#[cfg(windows)]
mod platform {
    use std::ffi::{CStr, c_char, c_void};
    use std::os::windows::ffi::OsStrExt;
    use std::path::Path;

    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn LoadLibraryW(name: *const u16) -> *mut c_void;
        fn GetProcAddress(module: *mut c_void, name: *const c_char) -> *mut c_void;
        fn GetLastError() -> u32;
    }

    pub unsafe fn open(path: &Path) -> Result<*mut c_void, String> {
        let wide: Vec<u16> = path.as_os_str().encode_wide().chain(Some(0)).collect();
        // SAFETY: LoadLibraryW with a NUL-terminated wide path.
        unsafe {
            let handle = LoadLibraryW(wide.as_ptr());
            if handle.is_null() {
                return Err(format!("cannot load {}: error {}", path.display(), GetLastError()));
            }
            Ok(handle)
        }
    }

    pub unsafe fn symbol(handle: *mut c_void, name: &CStr) -> *mut c_void {
        // SAFETY: the caller passes a live module handle.
        unsafe { GetProcAddress(handle, name.as_ptr()) }
    }
}
