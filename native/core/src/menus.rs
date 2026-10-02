//! Spike S8: reading the engine's C++ menus.
//!
//! The platform layer reports each focus move on a C++ menu component. A
//! settings control also names the config option it edits; its value is read
//! live through the game's `GetConfigOptionValue`, when the control gains
//! focus and every few frames while it has it, so changes made with left and
//! right are heard.
//!
//! For the spike, reading is decided here and the words "on" and "off" are
//! not localized; both move to the Lua module in Phase 2.

use std::sync::Mutex;

use crate::{log, lua, speech};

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

/// Called by the platform layer when a menu component gains focus.
pub fn on_focus(focus: Focus) {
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
