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
//! Sliders and number boxes also have an edit mode, entered and left
//! through their virtual `OnFocusOn` and `OnFocusOff`; those entries are
//! replaced in the two classes' tables too, each found by searching the
//! table for the class's own implementation (the base class's are empty,
//! and the linker may fold empty functions into one address). Not yet run
//! on Windows.
//!
//! The hooks call the original, then hand the component to the core, which
//! reads its fields (`native/core/src/menus.rs`). The field offsets are the
//! Mac's, confirmed in the Windows build 1.143476:
//! `GUIComponent::ToString` takes the data name at + 0x90,
//! `MiscSettingsScreen::UpdateButtonStates` reads the option at + 0x4a0, and
//! Hell2Modding's `tolk.hpp` records the button's text box at + 0x580 and its
//! text at + 0x5a8. Strings are the same 24-byte `eastl::basic_string<char>`.

use std::ffi::c_void;
use std::sync::OnceLock;

use hades2access_common::log;
use hades2access_loader::host;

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
/// Virtual table entries searched for an implementation.
const VTABLE_SEARCH: usize = 128;

/// A class whose edit mode is hooked, with its own `OnFocusOn` and
/// `OnFocusOff`.
struct EditClass {
    vtable: &'static str,
    on: &'static str,
    off: &'static str,
    /// `HandleInput`, run every frame while the control is selected: where
    /// its value changes.
    input: &'static str,
}

const EDIT_CLASSES: &[EditClass] = &[
    EditClass {
        vtable: "??_7GUIComponentNumBox@sgg@@6B@",
        on: "?OnFocusOn@GUIComponentNumBox@sgg@@UEAAXXZ",
        off: "?OnFocusOff@GUIComponentNumBox@sgg@@UEAAXXZ",
        input: "?HandleInput@GUIComponentNumBox@sgg@@UEAA_NPEAVInputHandler@2@M@Z",
    },
    EditClass {
        vtable: "??_7GUIComponentSlider@sgg@@6B@",
        on: "?OnFocusOn@GUIComponentSlider@sgg@@UEAAXXZ",
        off: "?OnFocusOff@GUIComponentSlider@sgg@@UEAAXXZ",
        input: "?HandleInput@GUIComponentSlider@sgg@@UEAA_NPEAVInputHandler@2@M@Z",
    },
];

type FocusFn = unsafe extern "C" fn(*mut c_void);
/// `bool HandleInput(InputHandler *, float)`; the bool is passed through as
/// a byte, so no value is assumed of it.
type InputFn = unsafe extern "C" fn(*mut c_void, *mut c_void, f32) -> u8;

/// A table whose edit entries are hooked: the address objects point at and
/// the original `OnFocusOn` and `OnFocusOff`.
struct EditHooked {
    table: usize,
    on: FocusFn,
    off: FocusFn,
    input: InputFn,
}

static EDIT_HOOKED: OnceLock<Vec<EditHooked>> = OnceLock::new();

type OnSelectedFn = unsafe extern "C" fn(*mut c_void, *mut c_void);

/// A hooked table: the address objects point at, the original entry, and
/// whether its objects are buttons.
struct Hooked {
    table: usize,
    original: OnSelectedFn,
    is_button: bool,
}

static HOOKED: OnceLock<Vec<Hooked>> = OnceLock::new();

pub fn install(symbols: &Symbols) {
    install_selected(symbols);
    install_editing(symbols);
}

/// The index of `implementation` in the table at `table`, if present.
fn slot_of(table: usize, implementation: usize) -> Option<usize> {
    // SAFETY: reads words of a virtual table, which is longer than the
    // search (every component class has GUIComponent's entries and more).
    (0..VTABLE_SEARCH).find(|&i| unsafe { (table as *const usize).add(i).read() } == implementation)
}

fn install_editing(symbols: &Symbols) {
    let mut hooked = Vec::new();
    let mut writes = Vec::new();
    for class in EDIT_CLASSES {
        let (Some(table), Some(on), Some(off), Some(input)) =
            (symbols.get(class.vtable), symbols.get(class.on), symbols.get(class.off), symbols.get(class.input))
        else {
            log::log(&format!("edit hook: {} or its focus functions not found", class.vtable));
            continue;
        };
        let (Some(on_slot), Some(off_slot), Some(input_slot)) =
            (slot_of(table, on), slot_of(table, off), slot_of(table, input))
        else {
            log::log(&format!("edit hook: {} does not hold its focus functions", class.vtable));
            continue;
        };
        // SAFETY: both are the class's own implementations, with signature
        // `void (GUIComponent *this)`.
        let (on, off) = unsafe {
            (std::mem::transmute::<usize, FocusFn>(on), std::mem::transmute::<usize, FocusFn>(off))
        };
        // SAFETY: the class's own `bool HandleInput(InputHandler *, float)`.
        let input = unsafe { std::mem::transmute::<usize, InputFn>(input) };
        hooked.push(EditHooked { table, on, off, input });
        writes.push((table, on_slot, on_focus_on_hook as FocusFn as usize));
        writes.push((table, off_slot, on_focus_off_hook as FocusFn as usize));
        writes.push((table, input_slot, handle_input_hook as InputFn as usize));
    }
    let _ = EDIT_HOOKED.set(hooked);
    let mut written = 0;
    for (table, slot, hook) in writes {
        // SAFETY: as in install_selected.
        if unsafe { pe::swap_protected((table as *mut usize).add(slot), hook) }.is_some() {
            written += 1;
        }
    }
    log::log(&format!("edit hook installed in {written} entries"));
}

fn install_selected(symbols: &Symbols) {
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
    // SAFETY: the component the game is selecting, live for its handler.
    unsafe { host::menu_selected(component, hooked.is_button) };
}

fn edit_hooked(component: *mut c_void) -> Option<&'static EditHooked> {
    // SAFETY: the game called a hook with a live component, whose first
    // word is its virtual table pointer.
    let table = unsafe { component.cast::<usize>().read() };
    EDIT_HOOKED.get()?.iter().find(|h| h.table == table)
}

unsafe extern "C" fn on_focus_on_hook(component: *mut c_void) {
    let Some(hooked) = edit_hooked(component) else { return };
    // SAFETY: the game's own argument, passed to the original entry.
    unsafe { (hooked.on)(component) };
    // SAFETY: the component the game is editing, live for its handler.
    unsafe { host::menu_editing(component, true) };
}

unsafe extern "C" fn on_focus_off_hook(component: *mut c_void) {
    let Some(hooked) = edit_hooked(component) else { return };
    // SAFETY: as above.
    unsafe { (hooked.off)(component) };
    // SAFETY: as above.
    unsafe { host::menu_editing(component, false) };
}

unsafe extern "C" fn handle_input_hook(component: *mut c_void, handler: *mut c_void, dt: f32) -> u8 {
    let Some(hooked) = edit_hooked(component) else { return 0 };
    // SAFETY: the game's own arguments, passed to the original entry.
    let handled = unsafe { (hooked.input)(component, handler, dt) };
    // SAFETY: the component handling input, live for its handler.
    unsafe { host::menu_input(component) };
    handled
}
