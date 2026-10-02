//! Engine symbol lookup in the running game's Mach-O symbol table.
//!
//! The engine's own functions and globals (`sgg::...`) are local symbols:
//! present in the binary's symbol table but not exported, so `dlsym` cannot
//! find them. The symbol table sits in the `__LINKEDIT` segment, which dyld
//! maps into memory, so we read it in place. The Lua C API, by contrast, is
//! exported and found with `dlsym`.

use std::collections::HashMap;
use std::ffi::{CStr, c_void};

const MH_MAGIC_64: u32 = 0xfeed_facf;
const MH_EXECUTE: u32 = 0x2;
const LC_SEGMENT_64: u32 = 0x19;
const LC_SYMTAB: u32 = 0x2;
/// Symbol type bits that mark a debugging (stab) entry, which we skip.
const N_STAB: u8 = 0xe0;

#[repr(C)]
struct MachHeader64 {
    magic: u32,
    cputype: i32,
    cpusubtype: i32,
    filetype: u32,
    ncmds: u32,
    sizeofcmds: u32,
    flags: u32,
    reserved: u32,
}

#[repr(C)]
struct LoadCommand {
    cmd: u32,
    cmdsize: u32,
}

#[repr(C)]
struct SegmentCommand64 {
    cmd: u32,
    cmdsize: u32,
    segname: [u8; 16],
    vmaddr: u64,
    vmsize: u64,
    fileoff: u64,
    filesize: u64,
    maxprot: i32,
    initprot: i32,
    nsects: u32,
    flags: u32,
}

#[repr(C)]
struct SymtabCommand {
    cmd: u32,
    cmdsize: u32,
    symoff: u32,
    nsyms: u32,
    stroff: u32,
    strsize: u32,
}

#[repr(C)]
struct Nlist64 {
    n_strx: u32,
    n_type: u8,
    n_sect: u8,
    n_desc: u16,
    n_value: u64,
}

unsafe extern "C" {
    fn _dyld_image_count() -> u32;
    fn _dyld_get_image_header(index: u32) -> *const MachHeader64;
    fn _dyld_get_image_vmaddr_slide(index: u32) -> isize;
    fn dlsym(handle: *mut c_void, symbol: *const i8) -> *mut c_void;
}

/// `RTLD_DEFAULT`: search every loaded image.
const RTLD_DEFAULT: *mut c_void = -2isize as *mut c_void;

/// The loader's symbol lookup: a mangled engine name (starting `__Z`) in the
/// executable's symbol table, otherwise an exported C name (without the
/// leading underscore) such as the Lua API.
pub fn lookup(name: &str) -> Option<usize> {
    if name.starts_with("__Z") {
        return find_in_executable(&[name]).get(name).copied();
    }
    let name = std::ffi::CString::new(name).ok()?;
    exported(&name).map(|address| address as usize)
}

/// Looks up an exported symbol by its C name (without the leading underscore).
pub fn exported(name: &CStr) -> Option<*const c_void> {
    // SAFETY: dlsym with RTLD_DEFAULT and a valid C string.
    let addr = unsafe { dlsym(RTLD_DEFAULT, name.as_ptr()) };
    (!addr.is_null()).then_some(addr.cast_const())
}

/// Finds the given symbols (Mach-O names, with the leading underscore) in the
/// main executable's symbol table in one pass, returning their runtime
/// addresses. Names that are absent are missing from the result.
pub fn find_in_executable(names: &[&str]) -> HashMap<String, usize> {
    let mut found = HashMap::new();
    let Some((header, slide)) = main_executable() else {
        return found;
    };
    // SAFETY: header points at the mapped main executable; every offset used
    // below comes from its own load commands, whose segments dyld mapped.
    unsafe {
        let Some((symtab, linkedit_base)) = symtab_and_linkedit(header, slide) else {
            return found;
        };
        let symbols = std::slice::from_raw_parts(
            (linkedit_base + symtab.symoff as usize) as *const Nlist64,
            symtab.nsyms as usize,
        );
        let strings = (linkedit_base + symtab.stroff as usize) as *const i8;
        for symbol in symbols {
            if symbol.n_type & N_STAB != 0 || symbol.n_value == 0 {
                continue;
            }
            if symbol.n_strx >= symtab.strsize {
                continue;
            }
            let name = CStr::from_ptr(strings.add(symbol.n_strx as usize));
            let Ok(name) = name.to_str() else { continue };
            if names.contains(&name) {
                let address = (symbol.n_value as isize + slide) as usize;
                found.insert(name.to_owned(), address);
            }
        }
    }
    found
}

fn main_executable() -> Option<(*const MachHeader64, isize)> {
    // SAFETY: dyld image queries with indices below the reported count.
    unsafe {
        (0.._dyld_image_count()).find_map(|index| {
            let header = _dyld_get_image_header(index);
            if header.is_null() || (*header).magic != MH_MAGIC_64 || (*header).filetype != MH_EXECUTE {
                return None;
            }
            Some((header, _dyld_get_image_vmaddr_slide(index)))
        })
    }
}

/// Returns the symbol table command and the in-memory address that
/// corresponds to file offset 0 of `__LINKEDIT`.
unsafe fn symtab_and_linkedit(
    header: *const MachHeader64,
    slide: isize,
) -> Option<(&'static SymtabCommand, usize)> {
    let mut symtab = None;
    let mut linkedit_base = None;
    // SAFETY: the caller guarantees header is a mapped 64-bit Mach-O image;
    // load commands follow the header and each carries its own size.
    unsafe {
        let mut cursor = (header as usize) + std::mem::size_of::<MachHeader64>();
        for _ in 0..(*header).ncmds {
            let command = &*(cursor as *const LoadCommand);
            match command.cmd {
                LC_SYMTAB => symtab = Some(&*(cursor as *const SymtabCommand)),
                LC_SEGMENT_64 => {
                    let segment = &*(cursor as *const SegmentCommand64);
                    if segment.segname.starts_with(b"__LINKEDIT\0") {
                        let vmaddr = (segment.vmaddr as isize + slide) as usize;
                        linkedit_base = Some(vmaddr - segment.fileoff as usize);
                    }
                }
                _ => {}
            }
            cursor += command.cmdsize as usize;
        }
    }
    Some((symtab?, linkedit_base?))
}
