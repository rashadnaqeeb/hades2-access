//! Spike W6: the engine's C++ menus (main menu, pause, settings).
//!
//! As on Mac (`native/macos/src/menus.rs`), these screens are
//! `sgg::MenuScreen`s of `sgg::GUIComponent` subclasses, and a highlight move
//! calls the component's virtual `OnSelected`. Replacing that entry in each
//! component class's virtual table is a data write, so no code pages change.
//! The tables and implementations come from the PDB. An MSVC virtual table
//! symbol is the address objects point at, with no offset-to-top before it,
//! and the entry's index is found by matching the implementations, as on Mac.
//!
//! The field offsets are the Mac's, confirmed in the Windows build 1.143476:
//! `GUIComponent::ToString` takes the data name at + 0x90,
//! `MiscSettingsScreen::UpdateButtonStates` reads the option at + 0x4a0, and
//! Hell2Modding's `tolk.hpp` records the button's text box at + 0x580 and its
//! text at + 0x5a8. Strings are the same 24-byte `eastl::basic_string<char>`.

use std::ffi::c_void;
use std::sync::OnceLock;

use hades2access_core::log;
use hades2access_core::menus::{self, Focus};

use crate::pe;
use crate::symbols::Symbols;

/// A component class whose `OnSelected` entry is replaced, and whether its
/// objects are buttons (and so have a text box).
struct Class {
    vtable: &'static str,
    is_button: bool,
}

const CLASSES: &[Class] = &[
    Class { vtable: "??_7GUIComponentButton@sgg@@6B@", is_button: true },
    Class { vtable: "??_7RemappableButtonComponent@KeyMappingScreen@sgg@@6B@", is_button: false },
    Class { vtable: "??_7GUIComponentSlider@sgg@@6B@", is_button: false },
    Class { vtable: "??_7GUIComponentNumBox@sgg@@6B@", is_button: false },
    Class { vtable: "??_7GUIComponentDropdown@sgg@@6B@", is_button: false },
    Class { vtable: "??_7GUIComponent@sgg@@6B@", is_button: false },
];

/// The `OnSelected` implementations a hooked table entry may hold.
const ON_SELECTED: &[&str] = &[
    "?OnSelected@GUIComponent@sgg@@UEAAXPEAV12@@Z",
    "?OnSelected@GUIComponentButton@sgg@@UEAAXPEAVGUIComponent@2@@Z",
    "?OnSelected@GUIComponentNumBox@sgg@@UEAAXPEAVGUIComponent@2@@Z",
    "?OnSelected@GUIComponentDropdown@sgg@@UEAAXPEAVGUIComponent@2@@Z",
];
/// Virtual table entries searched for `OnSelected` in the button table.
const VTABLE_SEARCH: usize = 128;

const COMPONENT_DATA_NAME: usize = 0x90;
const COMPONENT_OPTION: usize = 0x4a0;
const BUTTON_TEXT_BOX: usize = 0x580;
const TEXT_BOX_TEXT: usize = 0x5a8;

type OnSelectedFn = unsafe extern "C" fn(*mut c_void, *mut c_void);

/// A hooked table: the address objects point at, the original entry, and
/// whether its objects are buttons.
struct Hooked {
    table: usize,
    original: OnSelectedFn,
    is_button: bool,
}

static HOOKED: OnceLock<Vec<Hooked>> = OnceLock::new();

/// The PDB names this module needs.
pub fn symbol_names() -> impl Iterator<Item = &'static str> {
    CLASSES.iter().map(|c| c.vtable).chain(ON_SELECTED.iter().copied())
}

pub fn install(symbols: &Symbols) {
    let implementations: Vec<usize> = ON_SELECTED.iter().filter_map(|n| symbols.get(n)).collect();
    let Some(slot) = symbols.get(CLASSES[0].vtable).and_then(|entries| {
        // SAFETY: reads words of the button's virtual table until a match.
        (0..VTABLE_SEARCH).find(|&i| implementations.contains(&unsafe { (entries as *const usize).add(i).read() }))
    }) else {
        log::log("menu hook not installed: OnSelected not in the GUIComponentButton table");
        return;
    };
    let mut hooked = Vec::new();
    for class in CLASSES {
        let Some(table) = symbols.get(class.vtable) else {
            log::log(&format!("menu hook: {} not found", class.vtable));
            continue;
        };
        // SAFETY: every component class shares GUIComponent's table layout.
        let entry = unsafe { (table as *const usize).add(slot).read() };
        if !implementations.contains(&entry) {
            log::log(&format!("menu hook: {} entry {slot} is not an OnSelected", class.vtable));
            continue;
        }
        // SAFETY: entry is one of the OnSelected implementations, all with
        // signature `void (GUIComponent *this, GUIComponent *previous)`.
        let original: OnSelectedFn = unsafe { std::mem::transmute::<usize, OnSelectedFn>(entry) };
        hooked.push(Hooked { table, original, is_button: class.is_button });
    }
    let tables: Vec<usize> = hooked.iter().map(|h| h.table).collect();
    let _ = HOOKED.set(hooked);
    let mut written = 0;
    for table in tables {
        // SAFETY: the entry is a word of a virtual table in the image's
        // read-only data.
        if unsafe { pe::swap_protected((table as *mut usize).add(slot), on_selected_hook as OnSelectedFn as usize) }
            .is_some()
        {
            written += 1;
        }
    }
    log::log(&format!("menu hook installed in {written} component tables, entry {slot}"));
}

unsafe extern "C" fn on_selected_hook(component: *mut c_void, previous: *mut c_void) {
    // SAFETY: the game called this with a live component, whose first word
    // is its virtual table pointer.
    let table = unsafe { component.cast::<usize>().read() };
    let Some(hooked) = HOOKED.get().and_then(|all| all.iter().find(|h| h.table == table)) else {
        return;
    };
    // SAFETY: the game's own arguments, passed to the original entry.
    unsafe { (hooked.original)(component, previous) };
    // SAFETY: as above.
    let focus = unsafe { describe(component.cast(), hooked.is_button) };
    menus::on_focus(focus);
}

unsafe fn describe(component: *const u8, is_button: bool) -> Focus {
    // SAFETY: offsets within a live component of the hooked class.
    unsafe {
        let text = if is_button {
            let text_box = component.add(BUTTON_TEXT_BOX).cast::<*const u8>().read();
            if text_box.is_null() { String::new() } else { read_string(text_box.add(TEXT_BOX_TEXT)) }
        } else {
            String::new()
        };
        Focus {
            name: read_string(component.add(COMPONENT_DATA_NAME)),
            text,
            option: read_string(component.add(COMPONENT_OPTION)),
        }
    }
}

/// Reads an `eastl::basic_string<char>`: 24 bytes, whose last byte is
/// negative when the text is on the heap (pointer, then length) and otherwise
/// holds 23 minus the length of text stored inline.
unsafe fn read_string(string: *const u8) -> String {
    // SAFETY: string points at a live eastl::basic_string<char>.
    unsafe {
        let last = string.add(23).cast::<i8>().read();
        let (data, len) = if last < 0 {
            (string.cast::<*const u8>().read(), string.add(8).cast::<usize>().read())
        } else {
            (string, 23 - last as usize)
        };
        if data.is_null() || len > 4096 {
            return String::new();
        }
        String::from_utf8_lossy(std::slice::from_raw_parts(data, len)).into_owned()
    }
}
