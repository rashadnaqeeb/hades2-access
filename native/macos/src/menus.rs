//! Spike S8: the engine's C++ menus (main menu, pause, settings).
//!
//! These screens are `sgg::MenuScreen`s built from `sgg::GUIComponent`
//! subclasses (buttons, sliders, number boxes, dropdowns), with no Lua
//! involved. When the highlight moves, the screen calls the component's
//! virtual `OnSelected`. Replacing that entry in each component class's
//! virtual table is a data write, so no code pages change.
//!
//! Sliders and number boxes also have an edit mode, entered and left
//! through their virtual `OnFocusOn` and `OnFocusOff` (select turns it on;
//! only then do left and right change the value); those entries are
//! replaced in the two classes' tables too.
//!
//! The hooks call the original, then hand the component to the core, which
//! reads its fields (`native/core/src/menus.rs`).

use std::collections::HashMap;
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
/// Virtual table entries searched for an implementation.
const VTABLE_SEARCH: usize = 128;

/// A class whose edit mode is hooked, with its own `OnFocusOn` and
/// `OnFocusOff`. Each entry is found by searching the class's table for its
/// own implementation, which is unique (the base class's are empty).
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
        vtable: "__ZTVN3sgg18GUIComponentNumBoxE",
        on: "__ZN3sgg18GUIComponentNumBox9OnFocusOnEv",
        off: "__ZN3sgg18GUIComponentNumBox10OnFocusOffEv",
        input: "__ZN3sgg18GUIComponentNumBox11HandleInputEPNS_12InputHandlerEf",
    },
    EditClass {
        vtable: "__ZTVN3sgg18GUIComponentSliderE",
        on: "__ZN3sgg18GUIComponentSlider9OnFocusOnEv",
        off: "__ZN3sgg18GUIComponentSlider10OnFocusOffEv",
        input: "__ZN3sgg18GUIComponentSlider11HandleInputEPNS_12InputHandlerEf",
    },
];

type FocusFn = extern "C" fn(*mut c_void);
/// `bool HandleInput(InputHandler *, float)`; the bool is passed through as
/// a byte, so no value is assumed of it.
type InputFn = extern "C" fn(*mut c_void, *mut c_void, f32) -> u8;

/// A table whose edit entries are hooked: its address point and the
/// original `OnFocusOn` and `OnFocusOff`.
struct EditHooked {
    address_point: usize,
    on: FocusFn,
    off: FocusFn,
    input: InputFn,
}

static EDIT_HOOKED: OnceLock<Vec<EditHooked>> = OnceLock::new();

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
    let names: Vec<&str> = CLASSES
        .iter()
        .map(|c| c.vtable)
        .chain(ON_SELECTED.iter().copied())
        .chain(EDIT_CLASSES.iter().flat_map(|c| [c.vtable, c.on, c.off, c.input]))
        .collect();
    let found = symbols::find_in_executable(&names);
    install_selected(&found);
    install_editing(&found);
}

/// The index of `implementation` in the table at `entries`, if present.
fn slot_of(entries: usize, implementation: usize) -> Option<usize> {
    // SAFETY: reads words of a virtual table, which is longer than the
    // search (every component class has GUIComponent's entries and more).
    (0..VTABLE_SEARCH).find(|&i| unsafe { (entries as *const usize).add(i).read() } == implementation)
}

fn install_editing(found: &HashMap<String, usize>) {
    let mut hooked = Vec::new();
    let mut writes = Vec::new();
    for class in EDIT_CLASSES {
        let (Some(table), Some(&on), Some(&off), Some(&input)) =
            (found.get(class.vtable), found.get(class.on), found.get(class.off), found.get(class.input))
        else {
            log::log(&format!("edit hook: {} or its focus functions not found", class.vtable));
            continue;
        };
        let entries = table + 2 * size_of::<usize>();
        let (Some(on_slot), Some(off_slot), Some(input_slot)) =
            (slot_of(entries, on), slot_of(entries, off), slot_of(entries, input))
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
        hooked.push(EditHooked { address_point: entries, on, off, input });
        writes.push((entries, on_slot, on_focus_on_hook as FocusFn as usize));
        writes.push((entries, off_slot, on_focus_off_hook as FocusFn as usize));
        writes.push((entries, input_slot, handle_input_hook as InputFn as usize));
    }
    let _ = EDIT_HOOKED.set(hooked);
    let mut written = 0;
    for (entries, slot, hook) in writes {
        // SAFETY: as in install_selected.
        if unsafe { write_protected((entries as *mut usize).add(slot), hook) } {
            written += 1;
        }
    }
    log::log(&format!("edit hook installed in {written} entries"));
}

fn install_selected(found: &HashMap<String, usize>) {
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

fn edit_hooked(component: *mut c_void) -> Option<&'static EditHooked> {
    // SAFETY: the game called a hook with a live component, whose first
    // word is its virtual table pointer.
    let address_point = unsafe { component.cast::<usize>().read() };
    EDIT_HOOKED.get()?.iter().find(|h| h.address_point == address_point)
}

extern "C" fn on_focus_on_hook(component: *mut c_void) {
    let Some(hooked) = edit_hooked(component) else { return };
    (hooked.on)(component);
    // SAFETY: the component the game is editing, live for its handler.
    unsafe { host::menu_editing(component, true) };
}

extern "C" fn on_focus_off_hook(component: *mut c_void) {
    let Some(hooked) = edit_hooked(component) else { return };
    (hooked.off)(component);
    // SAFETY: as above.
    unsafe { host::menu_editing(component, false) };
}

extern "C" fn handle_input_hook(component: *mut c_void, handler: *mut c_void, dt: f32) -> u8 {
    let Some(hooked) = edit_hooked(component) else { return 0 };
    let handled = (hooked.input)(component, handler, dt);
    // SAFETY: the component handling input, live for its handler.
    unsafe { host::menu_input(component) };
    handled
}
