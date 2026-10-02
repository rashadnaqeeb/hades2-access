//! The game executable's image as Windows loaded it: its import table, where
//! imported functions are replaced, and its CodeView record, which names the
//! PDB built with it.
//!
//! Replacing an import table entry is the Windows counterpart of dyld
//! interposing: it changes which function the game's calls through that
//! entry reach, and no code page changes.

use std::ffi::CStr;
use std::sync::atomic::{AtomicUsize, Ordering};

use crate::win;

const IMAGE_DIRECTORY_ENTRY_IMPORT: usize = 1;
const IMAGE_DIRECTORY_ENTRY_DEBUG: usize = 6;
const IMAGE_DEBUG_TYPE_CODEVIEW: u32 = 2;
const IMPORT_BY_ORDINAL: u64 = 1 << 63;

/// The executable's load address.
pub fn exe_base() -> usize {
    // SAFETY: a null name asks for the executable's own module.
    unsafe { win::GetModuleHandleW(std::ptr::null()) as usize }
}

/// Reads a value from the loaded image.
///
/// # Safety
/// `address` must be inside the mapped image.
unsafe fn read<T: Copy>(address: usize) -> T {
    // SAFETY: the caller keeps the read inside the image.
    unsafe { (address as *const T).read_unaligned() }
}

/// The address and size of one of the image's data directories.
fn data_directory(base: usize, index: usize) -> Option<(usize, usize)> {
    // SAFETY: the DOS and NT headers of a loaded image; each field read is
    // checked before the next depends on it.
    unsafe {
        let nt = base + read::<u32>(base + 0x3c) as usize;
        if read::<u32>(nt) != 0x4550 {
            return None;
        }
        let optional = nt + 24;
        // PE32+ only: the game is x64.
        if read::<u16>(optional) != 0x20b || index >= read::<u32>(optional + 108) as usize {
            return None;
        }
        let entry = optional + 112 + index * 8;
        let (rva, size) = (read::<u32>(entry) as usize, read::<u32>(entry + 4) as usize);
        (rva != 0).then_some((base + rva, size))
    }
}

/// The import address table slot through which the executable calls
/// `function` from `dll`.
fn import_slot(dll: &str, function: &str) -> Option<*mut usize> {
    let base = exe_base();
    let (mut descriptor, _) = data_directory(base, IMAGE_DIRECTORY_ENTRY_IMPORT)?;
    // SAFETY: walks the import descriptors, ended by a zeroed one, and their
    // name and thunk tables, all inside the image.
    unsafe {
        loop {
            let names = read::<u32>(descriptor) as usize;
            let dll_name = read::<u32>(descriptor + 12) as usize;
            let slots = read::<u32>(descriptor + 16) as usize;
            if dll_name == 0 {
                return None;
            }
            let matches = CStr::from_ptr((base + dll_name) as *const _)
                .to_str()
                .is_ok_and(|name| name.eq_ignore_ascii_case(dll));
            // Without a name table the slots hold only addresses.
            if matches && names != 0 {
                for i in 0.. {
                    let thunk = read::<u64>(base + names + i * 8);
                    if thunk == 0 {
                        break;
                    }
                    if thunk & IMPORT_BY_ORDINAL != 0 {
                        continue;
                    }
                    // IMAGE_IMPORT_BY_NAME: a two-byte hint, then the name.
                    let name = CStr::from_ptr((base + thunk as usize + 2) as *const _);
                    if name.to_bytes() == function.as_bytes() {
                        return Some((base + slots + i * 8) as *mut usize);
                    }
                }
            }
            descriptor += 20;
        }
    }
}

/// Points the executable's import of `function` from `dll` at
/// `replacement`. Returns the function it called before, or None if the
/// executable does not import it.
pub fn hook_import(dll: &str, function: &str, replacement: usize) -> Option<usize> {
    let slot = import_slot(dll, function)?;
    // SAFETY: the slot is an import address table entry, a pointer-sized
    // word in the image's read-only data.
    unsafe { swap_protected(slot, replacement) }
}

/// Writes one word in a read-only page of the image, returning the old
/// value. The swap is atomic, so a thread calling through the word sees
/// either the old or the new value.
///
/// # Safety
/// `target` must be an aligned word in the mapped image.
pub unsafe fn swap_protected(target: *mut usize, value: usize) -> Option<usize> {
    let mut old_protect = 0;
    // SAFETY: the caller passes a mapped, aligned word; its page protection
    // is restored afterwards.
    unsafe {
        if win::VirtualProtect(target.cast(), size_of::<usize>(), win::PAGE_READWRITE, &mut old_protect) == 0 {
            return None;
        }
        let previous = AtomicUsize::from_ptr(target).swap(value, Ordering::SeqCst);
        win::VirtualProtect(target.cast(), size_of::<usize>(), old_protect, &mut old_protect);
        Some(previous)
    }
}

/// The GUID and age the executable's CodeView record gives for its PDB.
pub fn codeview() -> Option<([u8; 16], u32)> {
    let base = exe_base();
    let (directory, size) = data_directory(base, IMAGE_DIRECTORY_ENTRY_DEBUG)?;
    // SAFETY: IMAGE_DEBUG_DIRECTORY entries of 28 bytes inside the image,
    // and the RSDS record one of them points at.
    unsafe {
        (0..size / 28).map(|i| directory + i * 28).find_map(|entry| {
            let data = read::<u32>(entry + 20) as usize;
            if read::<u32>(entry + 12) != IMAGE_DEBUG_TYPE_CODEVIEW || data == 0 {
                return None;
            }
            let record = base + data;
            (read::<[u8; 4]>(record) == *b"RSDS").then(|| (read::<[u8; 16]>(record + 4), read::<u32>(record + 20)))
        })
    }
}
