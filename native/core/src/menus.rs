//! The engine's C++ menus (main menu, pause, settings): focus events for
//! the Lua mod.
//!
//! The loader's virtual table hooks report each focus move on a C++ menu
//! component, inside the game's `OnSelected`, and each slider or number box
//! entering or leaving its edit mode (`OnFocusOn`, `OnFocusOff`: select
//! turns it on, and only then do left and right change the value) and
//! handling input (`HandleInput`, where its value changes, so the value it
//! shows is reported as it changes); the component's fields are
//! read here and queued as an event, and the Lua module drains the queue
//! each frame ([`take_events`]) and decides what to speak. A settings
//! control names the config option it edits, whose value Lua reads live
//! through the game's `GetConfigOptionValue`.
//!
//! The component's class is told by its virtual table, resolved at start
//! ([`resolve`]). Each class keeps its label and value in child text boxes
//! at its own offsets; a child is read only if its virtual table is the
//! text box's, so a wrong offset reads nothing rather than garbage.
//!
//! Field offsets (game version 1.143476):
//! - `GUIComponent` + 0x90: the component's data name (`ToString`'s
//!   "DataName").
//! - `GUIComponent` + 0x4a0: the config option a settings control edits
//!   (`MiscSettingsScreen::UpdateButtonStates` reads its value through
//!   `ConfigOptions::GetPropertyInfo`); empty elsewhere.
//! - `GUIComponentButton` + 0x580: the button's `GUIComponentTextBox`, which
//!   `SetText` and `HasText` forward to.
//! - `GUIComponentNumBox` + 0x5a8: its label text box (`SetDisplayName`);
//!   + 0x5b0: its value text box (`SetNumberValue`).
//! - `GUIComponentSlider` + 0x590 and + 0x598: its text boxes, the second
//!   showing the value (`SetFraction`, from `HandleInput`).
//! - `GUIComponentDropdown` + 0x578 and + 0x580: its text boxes.
//! - `GUIComponentTextBox` + 0x5a8: its text (`ToString`'s "Text"); + 0x5c0:
//!   the text id it was given (`GUIComponentNumBox::SetDisplayName` stores
//!   the id there before setting the translated text).
//! - `GUIComponentButton` + 0x5a0: the `MenuScreen` it belongs to (its
//!   constructor's argument).
//! - `RemoteProfileScreen` (the save slots) + 0x2d0: an `eastl::vector` of
//!   its slot buttons, in slot order (`PressProfileButton` finds the slot
//!   there); + 0x2e8: its God Mode labels (text boxes), one per slot; and at
//!   0x300 its delete buttons, one per slot (`CreateComponents`). A
//!   slot's label is shown when its save has God Mode on and hidden
//!   otherwise (`AddSaveInfoText`); an empty slot's label and delete button
//!   are faded out (`UpdateSyncingState`).
//! - `KeyMappingScreen::RemappableButtonComponent` (a key binding row, a
//!   button): + 0x5c0, the control it binds (`Update`, `OnClicked`); + 0x5d0,
//!   the text box showing a binding that has no picture (`Update`).
//!
//! All were found in the Mac binary and confirmed in the Windows one, the
//! child text boxes by reading the same functions in its disassembly; the
//! child text boxes have been seen working only on the Mac so far.

use std::collections::VecDeque;
use std::sync::{Mutex, OnceLock};

use hades2access_common::log;

use crate::eastl::{self, read_string};
use crate::{controls, symbols};

const COMPONENT_DATA_NAME: usize = 0x90;
const COMPONENT_OPTION: usize = 0x4a0;
const TEXT_BOX_TEXT: usize = 0x5a8;
const TEXT_BOX_TEXT_ID: usize = 0x5c0;
const REMAP_CONTROL: usize = 0x5c0;
const BUTTON_SCREEN: usize = 0x5a0;
/// `GameScreen` + 0x48: its `ScreenManager` (`ScreenManager::AddScreen`
/// stores it); `ScreenManager` + 0x48: the open screens, an
/// `eastl::vector<GameScreen*>`.
const SCREEN_MANAGER: usize = 0x48;
const MANAGER_SCREENS: usize = 0x48;
/// `MenuScreen` + 0xc8: its components, an `eastl::vector<GUIComponent*>`
/// (each screen's `CreateComponents` adds to it).
const SCREEN_COMPONENTS: usize = 0xc8;
/// `MenuScreen` + 0x1b0: its selected component (`SelectComponent`).
const SCREEN_SELECTED: usize = 0x1b0;
/// `GUIComponent` fields `IsPhysicallyVisibleIgnoreGraphic` checks: a
/// hidden flag, three factors that must be above zero (its scale and
/// alpha), and its parent component, checked the same way.
const COMPONENT_HIDDEN: usize = 0xc;
const COMPONENT_FACTORS: [usize; 3] = [0x2c, 0x38, 0x44];
const COMPONENT_PARENT: usize = 0x398;
const MAX_PARENTS: usize = 16;
/// Screens remembered for [`refocus`].
const MAX_SEEN_SCREENS: usize = 8;
const MAX_SCREENS: usize = 64;
const MAX_COMPONENTS: usize = 1024;
/// The save slot screen's lists of buttons, each in slot order.
const PROFILE_SLOT_LISTS: [usize; 2] = [0x2d0, PROFILE_DELETE_BUTTONS];
const PROFILE_GOD_MODE_LABELS: usize = 0x2e8;
const PROFILE_DELETE_BUTTONS: usize = 0x300;
const MAX_SLOTS: usize = 64;

/// Events kept for Lua between drains; older ones are dropped.
const MAX_EVENTS: usize = 64;

/// What kind of control a component is, as Lua is told.
#[derive(Clone, Copy, Debug, PartialEq)]
enum Kind {
    Button,
    Slider,
    NumBox,
    Dropdown,
    Remap,
    Other,
}

impl Kind {
    fn name(self) -> &'static str {
        match self {
            Kind::Button => "button",
            Kind::Slider => "slider",
            Kind::NumBox => "numbox",
            Kind::Dropdown => "dropdown",
            Kind::Remap => "remap",
            Kind::Other => "other",
        }
    }

    /// The offsets of the text boxes holding the label and the value.
    fn text_boxes(self) -> (Option<usize>, Option<usize>) {
        match self {
            Kind::Button => (Some(0x580), None),
            Kind::NumBox => (Some(0x5a8), Some(0x5b0)),
            Kind::Slider => (Some(0x590), Some(0x598)),
            Kind::Dropdown => (Some(0x578), Some(0x580)),
            Kind::Remap => (Some(0x580), Some(0x5d0)),
            Kind::Other => (None, None),
        }
    }
}

#[cfg(target_os = "macos")]
mod names {
    pub const BUTTON: &str = "__ZTVN3sgg18GUIComponentButtonE";
    pub const SLIDER: &str = "__ZTVN3sgg18GUIComponentSliderE";
    pub const NUM_BOX: &str = "__ZTVN3sgg18GUIComponentNumBoxE";
    pub const DROPDOWN: &str = "__ZTVN3sgg20GUIComponentDropdownE";
    pub const REMAP: &str = "__ZTVN3sgg16KeyMappingScreen25RemappableButtonComponentE";
    pub const TEXT_BOX: &str = "__ZTVN3sgg19GUIComponentTextBoxE";
    pub const PROFILE_SCREEN: &str = "__ZTVN3sgg19RemoteProfileScreenE";
    /// An Itanium table symbol starts with the offset to top and the type
    /// info; objects point just past them.
    pub const ADDRESS_POINT: usize = 2 * size_of::<usize>();
}

#[cfg(not(target_os = "macos"))]
mod names {
    pub const BUTTON: &str = "??_7GUIComponentButton@sgg@@6B@";
    pub const SLIDER: &str = "??_7GUIComponentSlider@sgg@@6B@";
    pub const NUM_BOX: &str = "??_7GUIComponentNumBox@sgg@@6B@";
    pub const DROPDOWN: &str = "??_7GUIComponentDropdown@sgg@@6B@";
    pub const REMAP: &str = "??_7RemappableButtonComponent@KeyMappingScreen@sgg@@6B@";
    pub const TEXT_BOX: &str = "??_7GUIComponentTextBox@sgg@@6B@";
    pub const PROFILE_SCREEN: &str = "??_7RemoteProfileScreen@sgg@@6BGameScreen@1@@";
    /// An MSVC table symbol is the address objects point at.
    pub const ADDRESS_POINT: usize = 0;
}

/// The virtual table address points of the component classes.
struct Tables {
    kinds: Vec<(usize, Kind)>,
    text_box: Option<usize>,
    profile_screen: Option<usize>,
}

static TABLES: OnceLock<Tables> = OnceLock::new();

/// Resolves the component classes' virtual tables. Main thread, at start.
pub fn resolve() {
    let table = |name: &str| symbols::find(name).map(|address| address + names::ADDRESS_POINT);
    let mut kinds = Vec::new();
    for (name, kind) in [
        (names::BUTTON, Kind::Button),
        (names::SLIDER, Kind::Slider),
        (names::NUM_BOX, Kind::NumBox),
        (names::DROPDOWN, Kind::Dropdown),
        (names::REMAP, Kind::Remap),
    ] {
        match table(name) {
            Some(address) => kinds.push((address, kind)),
            None => log::log(&format!("menus: {name} not found")),
        }
    }
    let text_box = table(names::TEXT_BOX);
    if text_box.is_none() {
        log::log("menus: the text box table was not found; menu text is not read");
    }
    let profile_screen = table(names::PROFILE_SCREEN);
    let _ = TABLES.set(Tables { kinds, text_box, profile_screen });
}

/// What a focused menu component holds.
#[derive(Debug)]
struct Focus {
    kind: Kind,
    /// The component's data name, such as `PlayGameButton`.
    name: String,
    /// The config option it edits, for settings controls; the control it
    /// binds, for a key binding row.
    option: String,
    /// The label it shows, and the text id that label came from.
    label: String,
    label_id: String,
    /// The value it shows, for sliders and choices.
    value: String,
    /// Its place in its screen's list, from 1, where the screen keeps one
    /// (the save slots and their delete buttons); 0 otherwise.
    index: usize,
    /// The screen a button belongs to, as an address only compared; 0 for
    /// other components.
    screen: usize,
}

static EVENTS: Mutex<VecDeque<String>> = Mutex::new(VecDeque::new());

/// The screen of the last focused button and its screen manager, as
/// addresses. The screen is read only while the manager still lists it.
static SCREEN: Mutex<(usize, usize)> = Mutex::new((0, 0));

/// The screens focus has been on, newest last, with their manager.
static SEEN_SCREENS: Mutex<Vec<(usize, usize)>> = Mutex::new(Vec::new());

/// Called by the loader's hook when a menu component gains focus.
///
/// # Safety
/// `component` must be a live component of the hooked classes, and a button
/// (with a text box) if `is_button`.
pub unsafe fn on_selected(component: *const u8, is_button: bool) {
    // SAFETY: as the caller guarantees.
    unsafe { report("focus", component, is_button) };
}

/// Called by the loader's hook when a slider or number box enters or leaves
/// its edit mode.
///
/// # Safety
/// `component` must be a live slider or number box.
pub unsafe fn on_editing(component: *const u8, editing: bool) {
    // SAFETY: as the caller guarantees.
    unsafe { report(if editing { "edit" } else { "done" }, component, false) };
}

/// The component that last gained focus (or entered edit mode) and the
/// value it showed. Its address is only compared, never followed: the
/// component may be gone.
static SHOWN: Mutex<(usize, String)> = Mutex::new((0, String::new()));

/// Called by the loader's hook each frame a slider or number box handles
/// input. The game runs every control's input on the screen each frame, not
/// only the focused one's, so only the focused control is read: a `value`
/// event is queued when the value it shows changed.
///
/// # Safety
/// `component` must be a live slider or number box.
pub unsafe fn on_input(component: *const u8) {
    let focused = SHOWN.lock().is_ok_and(|shown| shown.0 == component as usize);
    if !focused {
        return;
    }
    // SAFETY: as the caller guarantees.
    let value = unsafe {
        let (_, value_box) = kind_of(component, false).text_boxes();
        value_box
            .and_then(|offset| text_box(component, offset))
            .map(|text_box| read_string(text_box.add(TEXT_BOX_TEXT)))
    };
    let Some(value) = value else { return };
    let changed = SHOWN.lock().is_ok_and(|shown| shown.1 != value);
    if changed {
        // SAFETY: as the caller guarantees.
        unsafe { report("value", component, false) };
    }
}

/// Queues an event describing the component.
///
/// # Safety
/// As for [`on_selected`].
unsafe fn report(event: &str, component: *const u8, is_button: bool) {
    // SAFETY: as the caller guarantees.
    let focus = unsafe { describe(component, is_button) };
    if let Ok(mut shown) = SHOWN.lock() {
        // Every event is about the focused control.
        *shown = (component as usize, focus.value.clone());
    }
    if focus.screen != 0 {
        // SAFETY: the focused button's screen is live during its hook.
        let manager = unsafe { (focus.screen as *const u8).add(SCREEN_MANAGER).cast::<usize>().read() };
        if manager != 0
            && manager.is_multiple_of(align_of::<usize>())
            && let Ok(mut screen) = SCREEN.lock()
        {
            *screen = (focus.screen, manager);
            if let Ok(mut seen) = SEEN_SCREENS.lock() {
                seen.retain(|entry| entry.0 != focus.screen);
                seen.push((focus.screen, manager));
                if seen.len() > MAX_SEEN_SCREENS {
                    seen.remove(0);
                }
            }
        }
    }
    log::log(&format!(
        "menu {event}: {} {:?} option {:?} label {:?} ({:?}) value {:?} index {}",
        focus.kind.name(),
        focus.name,
        focus.option,
        focus.label,
        focus.label_id,
        focus.value,
        focus.index
    ));
    let line = [
        event,
        focus.kind.name(),
        &field(&focus.name),
        &field(&focus.option),
        &field(&focus.label),
        &field(&focus.label_id),
        &field(&focus.value),
        &focus.index.to_string(),
        &if focus.screen == 0 { String::new() } else { format!("{:x}", focus.screen) },
    ]
    .join("\t");
    if let Ok(mut events) = EVENTS.lock() {
        if events.len() == MAX_EVENTS {
            events.pop_front();
        }
        events.push_back(line);
    }
}

/// Menu events since the last call, oldest first, one per line, fields
/// separated by tabs: the event (`focus` when a component gains focus,
/// `edit` and `done` when a slider or number box enters and leaves its edit
/// mode, `value` when the value it shows changed), the kind (`button`,
/// `slider`, `numbox`, `dropdown`, `remap` or `other`), the data name, the
/// config option (for `remap`, the name of the control it binds), the
/// label, the label's text id, the value shown, its place in its screen's
/// list (from 1; 0 when it has none), and for a button the screen it
/// belongs to (an address in hexadecimal, only to compare). Any field after
/// the kind may be empty. Tabs and line breaks in the fields are replaced with spaces.
pub fn take_events() -> String {
    let Ok(mut events) = EVENTS.lock() else { return String::new() };
    let mut text = String::new();
    for event in events.drain(..) {
        text.push_str(&event);
        text.push('\n');
    }
    text
}

/// A field without the tabs and line breaks that separate events.
fn field(text: &str) -> String {
    text.replace(['\t', '\n', '\r'], " ")
}

/// The component's kind, from its virtual table.
///
/// # Safety
/// `component` must be a live component.
unsafe fn kind_of(component: *const u8, is_button: bool) -> Kind {
    // SAFETY: a live component's first word is its virtual table pointer.
    let table = unsafe { component.cast::<usize>().read() };
    let known = TABLES.get().and_then(|tables| tables.kinds.iter().find(|(address, _)| *address == table));
    match known {
        Some((_, kind)) => *kind,
        None if is_button => Kind::Button,
        None => Kind::Other,
    }
}

/// The text box at `offset` in a component, if that field holds one.
///
/// # Safety
/// `component` must be a live component of a class with a pointer field at
/// `offset`.
unsafe fn text_box(component: *const u8, offset: usize) -> Option<*const u8> {
    let expected = TABLES.get()?.text_box?;
    // SAFETY: as the caller guarantees.
    let child = unsafe { component.add(offset).cast::<*const u8>().read() };
    if child.is_null() || !(child as usize).is_multiple_of(align_of::<usize>()) {
        return None;
    }
    // SAFETY: a non-null, aligned child component pointer; its first word
    // is its virtual table pointer.
    let table = unsafe { child.cast::<usize>().read() };
    (table == expected).then_some(child)
}

/// The screen a button belongs to, or null.
///
/// # Safety
/// `component` must be a live button.
unsafe fn button_screen(component: *const u8) -> *const u8 {
    // SAFETY: as the caller guarantees.
    let screen = unsafe { component.add(BUTTON_SCREEN).cast::<*const u8>().read() };
    if (screen as usize).is_multiple_of(align_of::<usize>()) { screen } else { std::ptr::null() }
}

/// A save slot screen button's slot, from 1, or 0.
///
/// # Safety
/// `component` must be a live button.
unsafe fn slot_index(component: *const u8) -> usize {
    let Some(expected) = TABLES.get().and_then(|tables| tables.profile_screen) else { return 0 };
    // SAFETY: a button's screen pointer, then that screen's first word (its
    // virtual table) and, for the save slot screen, its lists.
    unsafe {
        let screen = button_screen(component);
        if screen.is_null() {
            return 0;
        }
        if screen.cast::<usize>().read() != expected {
            return 0;
        }
        for offset in PROFILE_SLOT_LISTS {
            let (begin, end) = eastl::vector_bounds(screen.add(offset));
            if begin == 0 || end < begin || (end - begin) % 8 != 0 || (end - begin) / 8 > MAX_SLOTS {
                continue;
            }
            let found = (0..(end - begin) / 8).find(|i| ((begin + 8 * i) as *const usize).read() == component as usize);
            if let Some(i) = found {
                return i + 1;
            }
        }
        0
    }
}

unsafe fn describe(component: *const u8, is_button: bool) -> Focus {
    // SAFETY: offsets within a live component of the hooked classes, and of
    // the text boxes it holds.
    unsafe {
        let kind = kind_of(component, is_button);
        let (label_box, value_box) = kind.text_boxes();
        let label_box = label_box.and_then(|offset| text_box(component, offset));
        let value_box = value_box.and_then(|offset| text_box(component, offset));
        let read = |text_box: Option<*const u8>, offset: usize| {
            text_box.map(|text_box| read_string(text_box.add(offset))).unwrap_or_default()
        };
        let option = if kind == Kind::Remap {
            let control = component.add(REMAP_CONTROL).cast::<*const u8>().read();
            if controls::is_control(control) { controls::name(control) } else { String::new() }
        } else {
            read_string(component.add(COMPONENT_OPTION))
        };
        Focus {
            kind,
            name: read_string(component.add(COMPONENT_DATA_NAME)),
            option,
            label: read(label_box, TEXT_BOX_TEXT),
            label_id: read(label_box, TEXT_BOX_TEXT_ID),
            value: read(value_box, TEXT_BOX_TEXT),
            index: if kind == Kind::Button { slot_index(component) } else { 0 },
            screen: if matches!(kind, Kind::Button | Kind::Remap) { button_screen(component) as usize } else { 0 },
        }
    }
}

/// The shown text boxes of the screen the last focused button belongs to, in the
/// screen's order, one per line: its data name (as the screen's layout
/// names it, such as `TitleText`), the text id, the text, separated by
/// tabs. None when that screen has closed.
pub fn screen_texts() -> Option<String> {
    let expected = TABLES.get().and_then(|tables| tables.text_box)?;
    let (screen, manager) = SCREEN.lock().map(|screen| *screen).ok()?;
    if screen == 0 {
        return None;
    }
    // SAFETY: the manager lives as long as the game; the screen is read
    // only while the manager lists it as open, and its components while
    // they are in its list.
    unsafe {
        if !is_open(screen, manager) {
            return None;
        }
        let mut text = String::new();
        for component in pointers((screen as *const u8).add(SCREEN_COMPONENTS), MAX_COMPONENTS) {
            if component == 0 || !component.is_multiple_of(align_of::<usize>()) {
                continue;
            }
            let component = component as *const u8;
            if component.cast::<usize>().read() != expected || !is_visible(component) {
                continue;
            }
            text.push_str(&field(&read_string(component.add(COMPONENT_DATA_NAME))));
            text.push('\t');
            text.push_str(&field(&read_string(component.add(TEXT_BOX_TEXT_ID))));
            text.push('\t');
            text.push_str(&field(&read_string(component.add(TEXT_BOX_TEXT))));
            text.push('\n');
        }
        Some(text)
    }
}

/// A save slot as its screen shows it.
pub struct SaveSlot {
    /// Whether the slot holds a save (its delete button is shown).
    pub saved: bool,
    /// Whether its God Mode label is shown.
    pub god_mode: bool,
    /// The label's text, shown or not.
    pub god_mode_label: String,
}

/// Slot `index` (from 1) of the save slot screen the last focused button
/// belongs to, or None when that is not an open save slot screen.
pub fn save_slot(index: usize) -> Option<SaveSlot> {
    let tables = TABLES.get()?;
    let (screen, manager) = SCREEN.lock().map(|screen| *screen).ok()?;
    if screen == 0 || index == 0 {
        return None;
    }
    // SAFETY: the screen is read only while the manager lists it as open,
    // its lists' entries only after checking their classes.
    unsafe {
        if !is_open(screen, manager) {
            return None;
        }
        let screen = screen as *const u8;
        if Some(screen.cast::<usize>().read()) != tables.profile_screen {
            return None;
        }
        let at = |offset: usize| {
            pointers(screen.add(offset), MAX_SLOTS)
                .get(index - 1)
                .copied()
                .filter(|&component| component != 0 && component.is_multiple_of(align_of::<usize>()))
                .map(|component| component as *const u8)
        };
        let delete = at(PROFILE_DELETE_BUTTONS)?;
        let label = at(PROFILE_GOD_MODE_LABELS)?;
        if Some(label.cast::<usize>().read()) != tables.text_box {
            return None;
        }
        Some(SaveSlot {
            saved: is_visible(delete),
            god_mode: is_visible(label),
            god_mode_label: read_string(label.add(TEXT_BOX_TEXT)),
        })
    }
}

/// The pointers in an `eastl::vector` of pointers, or none if it looks
/// wrong.
///
/// # Safety
/// `vector` must point at a live `eastl::vector` of pointers.
unsafe fn pointers(vector: *const u8, max: usize) -> Vec<usize> {
    // SAFETY: as the caller guarantees.
    unsafe {
        let (begin, end) = eastl::vector_bounds(vector);
        if begin == 0 || end < begin || (end - begin) % 8 != 0 || (end - begin) / 8 > max {
            return Vec::new();
        }
        (begin..end).step_by(8).map(|at| (at as *const usize).read()).collect()
    }
}

/// Whether a component is shown, as the engine's
/// `GUIComponent::IsPhysicallyVisibleIgnoreGraphic` decides: neither it nor
/// any parent hidden or scaled or faded to nothing.
///
/// # Safety
/// `component` must be a live component.
unsafe fn is_visible(component: *const u8) -> bool {
    let mut current = component;
    for _ in 0..MAX_PARENTS {
        // SAFETY: a live component and its live parents, at their fields.
        unsafe {
            if current.add(COMPONENT_HIDDEN).read() & 1 != 0 {
                return false;
            }
            if COMPONENT_FACTORS.iter().any(|&offset| current.add(offset).cast::<f32>().read() <= 0.0) {
                return false;
            }
            current = current.add(COMPONENT_PARENT).cast::<*const u8>().read();
        }
        if current.is_null() {
            return true;
        }
        if !(current as usize).is_multiple_of(align_of::<usize>()) {
            return false;
        }
    }
    true
}

/// Whether the screen manager lists `screen` as open.
///
/// # Safety
/// `manager` must be the game's screen manager.
unsafe fn is_open(screen: usize, manager: usize) -> bool {
    // SAFETY: as the caller guarantees.
    unsafe { pointers((manager as *const u8).add(MANAGER_SCREENS), MAX_SCREENS).contains(&screen) }
}

/// Reports the selected component of the newest screen focus has been on
/// that is still open, as a focus event: the game moves focus back without
/// selecting anything when a dialog over a screen closes. Returns whether
/// it found one.
pub fn refocus() -> bool {
    let Some(tables) = TABLES.get() else { return false };
    let seen = SEEN_SCREENS.lock().map(|seen| seen.clone()).unwrap_or_default();
    for (screen, manager) in seen.into_iter().rev() {
        // SAFETY: a screen is read only while the manager lists it; its
        // selected component only once its virtual table is a known
        // component's, and a button only when it names this screen.
        unsafe {
            if !is_open(screen, manager) {
                continue;
            }
            let selected = (screen as *const u8).add(SCREEN_SELECTED).cast::<*const u8>().read();
            if selected.is_null() || !(selected as usize).is_multiple_of(align_of::<usize>()) {
                continue;
            }
            let table = selected.cast::<usize>().read();
            let Some(&(_, kind)) = tables.kinds.iter().find(|(address, _)| *address == table) else { continue };
            if matches!(kind, Kind::Button | Kind::Remap) && button_screen(selected) as usize != screen {
                continue;
            }
            report("focus", selected, matches!(kind, Kind::Button | Kind::Remap));
            return true;
        }
    }
    false
}

