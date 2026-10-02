//! Spike S8: reading the engine's C++ menus.
//!
//! The loader's virtual table hook reports each focus move on a C++ menu
//! component, inside the game's `OnSelected`, and the fields are read here.
//! Field offsets, the same on both platforms (game version 1.143476):
//! - `GUIComponent` + 0x90: the component's data name (`ToString`'s
//!   "DataName").
//! - `GUIComponent` + 0x4a0: the config option a settings control edits
//!   (`MiscSettingsScreen::UpdateButtonStates` reads its value through
//!   `ConfigOptions::GetPropertyInfo`); empty elsewhere.
//! - `GUIComponentButton` + 0x580: the button's `GUIComponentTextBox`, which
//!   `SetText` and `HasText` forward to.
//! - `GUIComponentTextBox` + 0x5a8: its text (`ToString`'s "Text").
//!
//! A settings control also names the config option it edits; its value is read
//! live through the game's `GetConfigOptionValue`, when the control gains
//! focus and every few frames while it has it, so changes made with left and
//! right are heard.
//!
//! For the spike, reading is decided here and the words "on" and "off" are
//! not localized; both move to the Lua module in Phase 2.

use std::sync::Mutex;

use hades2access_common::log;

use crate::{lua, speech};

const COMPONENT_DATA_NAME: usize = 0x90;
const COMPONENT_OPTION: usize = 0x4a0;
const BUTTON_TEXT_BOX: usize = 0x580;
const TEXT_BOX_TEXT: usize = 0x5a8;

/// What a focused menu component holds.
#[derive(Debug, Clone)]
pub struct Focus {
    /// The component's data name, such as `PlayGameButton`.
    pub name: String,
    /// The text it shows, for buttons.
    pub text: String,
    /// The config option it edits, for settings controls.
    pub option: String,
}

/// Frames between reads of the focused option's value.
const POLL_FRAMES: u64 = 6;

struct State {
    focus: Option<Focus>,
    announced: bool,
    last_value: Option<String>,
}

static STATE: Mutex<State> = Mutex::new(State { focus: None, announced: false, last_value: None });

/// Called by the loader's hook when a menu component gains focus.
///
/// # Safety
/// `component` must be a live component of the hooked classes, and a button
/// (with a text box) if `is_button`.
pub unsafe fn on_selected(component: *const u8, is_button: bool) {
    // SAFETY: as the caller guarantees.
    on_focus(unsafe { describe(component, is_button) });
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

fn on_focus(focus: Focus) {
    log::log(&format!("menu focus: {:?} text {:?} option {:?}", focus.name, focus.text, focus.option));
    if let Ok(mut state) = STATE.lock() {
        state.focus = Some(focus);
        state.announced = false;
        state.last_value = None;
    }
}

/// Speaks new focus and value changes. Called from the frame tick.
pub fn on_frame() {
    let Ok(mut state) = STATE.lock() else { return };
    let Some(focus) = state.focus.clone() else { return };
    if state.announced && (focus.option.is_empty() || !crate::tick::frames().is_multiple_of(POLL_FRAMES)) {
        return;
    }
    let value = if focus.option.is_empty() { None } else { option_value(&focus.option) };
    if !state.announced {
        let label = [focus.text.as_str(), focus.option.as_str(), focus.name.as_str()]
            .into_iter()
            .find(|s| !s.is_empty())
            .unwrap_or_default();
        let line = match &value {
            Some(value) => format!("{label}, {value}"),
            None => label.to_string(),
        };
        speech::speak(&line, true);
        state.announced = true;
    } else if value.is_some() && value != state.last_value {
        speech::speak(value.as_deref().unwrap_or_default(), true);
    }
    state.last_value = value;
}

/// The option's current value, worded for speech.
fn option_value(option: &str) -> Option<String> {
    if !option.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_') {
        return None;
    }
    let source = format!("return GetConfigOptionValue({{ Name = \"{option}\" }})");
    let raw = lua::with_state(|lua| lua.eval(&source)).ok()?;
    match raw.trim() {
        "true" => Some("on".into()),
        "false" => Some("off".into()),
        number => {
            let value: f64 = number.parse().ok()?;
            Some(format!("{}", (value * 100.0).round() / 100.0))
        }
    }
}
