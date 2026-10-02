//! Spike S8: the engine's C++ menus (main menu, pause, settings).
//!
//! These screens are `sgg::MenuScreen`s built from `sgg::GUIComponent`
//! subclasses (buttons, sliders, number boxes, dropdowns), with no Lua
//! involved. When the highlight moves, the screen calls the component's
//! virtual `OnSelected`. Replacing that entry in each component class's
//! virtual table is a data write, so no code pages change.
//!
//! The hook calls the original, then hands the component to the core, which
//! reads its fields (`native/core/src/menus.rs`).

use std::ffi::c_void;
use std::sync::OnceLock;

use hades2access_common::log;
use hades2access_loader::host;

use crate::symbols;

/// A component class whose `OnSelected` entry is replaced, and whether its
/// objects are buttons (and so have a text box).
struct Class {
    vtable: &'static str,
    is_button: bool,
}

const CLASSES: &[Class] = &[
    Class { vtable: "__ZTVN3sgg18GUIComponentButtonE", is_button: true },
    Class { vtable: "__ZTVN3sgg16KeyMappingScreen25RemappableButtonComponentE", is_button: false },
    Class { vtable: "__ZTVN3sgg18GUIComponentSliderE", is_button: false },
    Class { vtable: "__ZTVN3sgg18GUIComponentNumBoxE", is_button: false },
    Class { vtable: "__ZTVN3sgg20GUIComponentDropdownE", is_button: false },
    Class { vtable: "__ZTVN3sgg12GUIComponentE", is_button: false },
];

/// The `OnSelected` implementations a hooked table entry may hold.
const ON_SELECTED: &[&str] = &[
    "__ZN3sgg12GUIComponent10OnSelectedEPS0_",
    "__ZN3sgg18GUIComponentButton10OnSelectedEPNS_12GUIComponentE",
    "__ZN3sgg18GUIComponentNumBox10OnSelectedEPNS_12GUIComponentE",
    "__ZN3sgg20GUIComponentDropdown10OnSelectedEPNS_12GUIComponentE",
];
/// Virtual table entries searched for `OnSelected` in the button table.
const VTABLE_SEARCH: usize = 128;

type OnSelectedFn = extern "C" fn(*mut c_void, *mut c_void);

/// A hooked table: its address point, the original entry, and whether its
/// objects are buttons.
struct Hooked {
    address_point: usize,
    original: OnSelectedFn,
    is_button: bool,
}

static HOOKED: OnceLock<Vec<Hooked>> = OnceLock::new();

const PROT_READ: i32 = 1;
const PROT_WRITE: i32 = 2;

unsafe extern "C" {
    fn mprotect(addr: *mut c_void, len: usize, prot: i32) -> i32;
    fn getpagesize() -> i32;
}

pub fn install() {
    let names: Vec<&str> = CLASSES.iter().map(|c| c.vtable).chain(ON_SELECTED.iter().copied()).collect();
    let found = symbols::find_in_executable(&names);
    let implementations: Vec<usize> = ON_SELECTED.iter().filter_map(|n| found.get(*n).copied()).collect();
    // The table's first two words are the offset to top and the type info;
    // objects point just past them.
    let address_point = |class: &Class| found.get(class.vtable).map(|&v| v + 2 * size_of::<usize>());
    let Some(slot) = address_point(&CLASSES[0]).and_then(|entries| {
        // SAFETY: reads words of the button's virtual table until a match.
        (0..VTABLE_SEARCH).find(|&i| implementations.contains(&unsafe { (entries as *const usize).add(i).read() }))
    }) else {
        log::log("menu hook not installed: OnSelected not in the GUIComponentButton table");
        return;
    };
    let mut hooked = Vec::new();
    for class in CLASSES {
        let Some(entries) = address_point(class) else {
            log::log(&format!("menu hook: {} not found", class.vtable));
            continue;
        };
        // SAFETY: every component class shares GUIComponent's table layout.
        let entry = unsafe { (entries as *const usize).add(slot).read() };
        if !implementations.contains(&entry) {
            log::log(&format!("menu hook: {} entry {slot} is not an OnSelected", class.vtable));
            continue;
        }
        // SAFETY: entry is one of the OnSelected implementations, all with
        // signature `void (GUIComponent *this, GUIComponent *previous)`.
        let original: OnSelectedFn = unsafe { std::mem::transmute(entry) };
        hooked.push(Hooked { address_point: entries, original, is_button: class.is_button });
    }
    let addresses: Vec<usize> = hooked.iter().map(|h| h.address_point).collect();
    let _ = HOOKED.set(hooked);
    let mut written = 0;
    for entries in addresses {
        // SAFETY: the entry is in __DATA_CONST, which the loader made
        // read-only after binding; its maximum protection allows writing.
        if unsafe { write_protected((entries as *mut usize).add(slot), on_selected_hook as OnSelectedFn as usize) } {
            written += 1;
        }
    }
    log::log(&format!("menu hook installed in {written} component tables, entry {slot}"));
}

/// Writes one word in a read-only data page.
unsafe fn write_protected(target: *mut usize, value: usize) -> bool {
    // SAFETY: getpagesize has no preconditions.
    let page_size = usize::try_from(unsafe { getpagesize() }).unwrap_or(16384);
    let page = (target as usize & !(page_size - 1)) as *mut c_void;
    // SAFETY: the page is mapped (target is in it); protection is restored.
    unsafe {
        if mprotect(page, page_size, PROT_READ | PROT_WRITE) != 0 {
            return false;
        }
        target.write(value);
        mprotect(page, page_size, PROT_READ);
    }
    true
}

extern "C" fn on_selected_hook(component: *mut c_void, previous: *mut c_void) {
    // SAFETY: the game called this with a live component, whose first word
    // is its virtual table pointer.
    let address_point = unsafe { component.cast::<usize>().read() };
    let Some(hooked) = HOOKED.get().and_then(|all| all.iter().find(|h| h.address_point == address_point)) else {
        return;
    };
    (hooked.original)(component, previous);
    // SAFETY: the component the game is selecting, live for its handler.
    unsafe { host::menu_selected(component, hooked.is_button) };
}
