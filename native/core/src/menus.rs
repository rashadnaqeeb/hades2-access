//! The engine's C++ menus (main menu, pause, settings): focus events for
//! the Lua mod.
//!
//! The loader's virtual table hook reports each focus move on a C++ menu
//! component, inside the game's `OnSelected`; the component's fields are
//! read here and queued as an event, and the Lua module drains the queue
//! each frame ([`take_events`]) and decides what to speak. A settings
//! control names the config option it edits, whose value Lua reads live
//! through the game's `GetConfigOptionValue`.
//!
//! Field offsets, the same on both platforms (game version 1.143476):
//! - `GUIComponent` + 0x90: the component's data name (`ToString`'s
//!   "DataName").
//! - `GUIComponent` + 0x4a0: the config option a settings control edits
//!   (`MiscSettingsScreen::UpdateButtonStates` reads its value through
//!   `ConfigOptions::GetPropertyInfo`); empty elsewhere.
//! - `GUIComponentButton` + 0x580: the button's `GUIComponentTextBox`, which
//!   `SetText` and `HasText` forward to.
//! - `GUIComponentTextBox` + 0x5a8: its text (`ToString`'s "Text").

use std::collections::VecDeque;
use std::sync::Mutex;

use hades2access_common::log;

const COMPONENT_DATA_NAME: usize = 0x90;
const COMPONENT_OPTION: usize = 0x4a0;
const BUTTON_TEXT_BOX: usize = 0x580;
const TEXT_BOX_TEXT: usize = 0x5a8;

/// Events kept for Lua between drains; older ones are dropped.
const MAX_EVENTS: usize = 64;

/// What a focused menu component holds.
#[derive(Debug)]
struct Focus {
    /// The component's data name, such as `PlayGameButton`.
    name: String,
    /// The text it shows, for buttons.
    text: String,
    /// The config option it edits, for settings controls.
    option: String,
    is_button: bool,
}

static EVENTS: Mutex<VecDeque<String>> = Mutex::new(VecDeque::new());

/// Called by the loader's hook when a menu component gains focus.
///
/// # Safety
/// `component` must be a live component of the hooked classes, and a button
/// (with a text box) if `is_button`.
pub unsafe fn on_selected(component: *const u8, is_button: bool) {
    // SAFETY: as the caller guarantees.
    let focus = unsafe { describe(component, is_button) };
    log::log(&format!("menu focus: {:?} text {:?} option {:?}", focus.name, focus.text, focus.option));
    let event = format!(
        "focus\t{}\t{}\t{}\t{}",
        field(&focus.name),
        field(&focus.text),
        field(&focus.option),
        u8::from(focus.is_button)
    );
    if let Ok(mut events) = EVENTS.lock() {
        if events.len() == MAX_EVENTS {
            events.pop_front();
        }
        events.push_back(event);
    }
}

/// Menu events since the last call, oldest first, one per line, fields
/// separated by tabs:
/// `focus<TAB><data name><TAB><text><TAB><config option><TAB><button 1|0>`.
/// Any field but the first and last may be empty. Tabs and line breaks in
/// the fields are replaced with spaces.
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
            is_button,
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
