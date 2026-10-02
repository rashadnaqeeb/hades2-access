//! Keyboard and gamepad input, seen before the game sees it.
//!
//! Platform layers report every key event and every gamepad button or axis
//! read here, and ask whether to hide it from the game. While the mod owns
//! navigation, the keys and buttons it uses are swallowed so the game does
//! not also act on them. Platform layers also take injected input from here,
//! so the mod (or the dev server) can press game keys and buttons.
//!
//! Key codes are platform virtual key codes (macOS `kVK_*`, Windows `VK_*`);
//! buttons and axes are SDL game controller enums.

use std::collections::{HashSet, VecDeque};
use std::sync::{LazyLock, Mutex};
use std::time::{Duration, Instant};

use crate::log;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum KeyAction {
    Down,
    Up,
    /// A modifier key changed (Shift, Control, Option, Command).
    Modifiers,
}

/// How long an injected key or button is held when no duration is given:
/// long enough that the game sees it down for several frames.
pub const DEFAULT_PRESS: Duration = Duration::from_millis(100);
/// Key repeat timing for injected held keys, near the system defaults.
const KEY_REPEAT_DELAY: Duration = Duration::from_millis(500);
const KEY_REPEAT_INTERVAL: Duration = Duration::from_millis(60);
/// Lines kept in the recent-input record.
const RECENT_LINES: usize = 64;
const SDL_BUTTON_COUNT: usize = 21;

struct State {
    swallowed_keys: HashSet<u16>,
    swallowed_buttons: HashSet<i32>,
    swallowed_axes: HashSet<i32>,
    held_keys: Vec<HeldKey>,
    pressed_buttons: Vec<(i32, Instant)>,
    button_down: [bool; SDL_BUTTON_COUNT],
    recent: VecDeque<String>,
}

/// An injected key being held down.
struct HeldKey {
    code: u16,
    down_sent: bool,
    next_repeat: Instant,
    release_at: Instant,
}

/// An injected key event for the platform layer to deliver.
#[derive(Debug, Clone, Copy)]
pub struct InjectedKey {
    pub code: u16,
    pub action: KeyAction,
    pub repeat: bool,
}

static STATE: LazyLock<Mutex<State>> = LazyLock::new(|| {
    Mutex::new(State {
        swallowed_keys: HashSet::new(),
        swallowed_buttons: HashSet::new(),
        swallowed_axes: HashSet::new(),
        held_keys: Vec::new(),
        pressed_buttons: Vec::new(),
        button_down: [false; SDL_BUTTON_COUNT],
        recent: VecDeque::new(),
    })
});

fn record(state: &mut State, line: String) {
    if state.recent.len() == RECENT_LINES {
        state.recent.pop_front();
    }
    state.recent.push_back(format!("frame {}: {line}", crate::tick::frames()));
}

/// Reports a key event. Returns true if the game must not see it.
pub fn on_key(code: u16, action: KeyAction, repeat: bool, injected: bool) -> bool {
    let Ok(mut state) = STATE.lock() else { return false };
    let swallow = !injected && action != KeyAction::Modifiers && state.swallowed_keys.contains(&code);
    let line = format!(
        "key {code} {action:?}{}{}{}",
        if repeat { " repeat" } else { "" },
        if injected { " injected" } else { "" },
        if swallow { " swallowed" } else { "" }
    );
    record(&mut state, line);
    swallow
}

/// The next injected key event that is due, if any: a held key's first
/// down, its repeats while held, then its up.
pub fn next_injected_key() -> Option<InjectedKey> {
    let mut state = STATE.lock().ok()?;
    let now = Instant::now();
    for i in 0..state.held_keys.len() {
        let key = &mut state.held_keys[i];
        let code = key.code;
        if !key.down_sent {
            key.down_sent = true;
            return Some(InjectedKey { code, action: KeyAction::Down, repeat: false });
        }
        if now >= key.release_at {
            state.held_keys.remove(i);
            return Some(InjectedKey { code, action: KeyAction::Up, repeat: false });
        }
        if now >= key.next_repeat {
            key.next_repeat = now + KEY_REPEAT_INTERVAL;
            return Some(InjectedKey { code, action: KeyAction::Down, repeat: true });
        }
    }
    None
}

/// For a game that also polls key state (Windows' `GetKeyState`): whether
/// it must see the key as held. Some(true) while an injected press holds it,
/// Some(false) while it is swallowed, None to report the real state.
pub fn key_held_override(code: u16) -> Option<bool> {
    let state = STATE.lock().ok()?;
    if state.held_keys.iter().any(|key| key.code == code && key.down_sent) {
        return Some(true);
    }
    state.swallowed_keys.contains(&code).then_some(false)
}

/// Filters a gamepad button read by the game.
pub fn filter_button(button: i32, pressed: bool) -> bool {
    let Ok(mut state) = STATE.lock() else { return pressed };
    let now = Instant::now();
    state.pressed_buttons.retain(|(_, until)| *until > now);
    let injected = state.pressed_buttons.iter().any(|(b, _)| *b == button);
    if let Some(slot) = usize::try_from(button).ok().filter(|&i| i < SDL_BUTTON_COUNT)
        && state.button_down[slot] != pressed
    {
        state.button_down[slot] = pressed;
        let swallowed = state.swallowed_buttons.contains(&button);
        let line = format!(
            "button {button} {}{}",
            if pressed { "down" } else { "up" },
            if swallowed { " swallowed" } else { "" }
        );
        record(&mut state, line);
    }
    if injected {
        return true;
    }
    pressed && !state.swallowed_buttons.contains(&button)
}

/// Filters a gamepad axis read by the game: a swallowed axis reads as centered.
pub fn filter_axis(axis: i32, value: i16) -> i16 {
    match STATE.lock() {
        Ok(state) if state.swallowed_axes.contains(&axis) => 0,
        _ => value,
    }
}

/// Sets the gamepad axes hidden from the game.
pub fn set_swallowed_axes(axes: impl IntoIterator<Item = i32>) {
    if let Ok(mut state) = STATE.lock() {
        state.swallowed_axes = axes.into_iter().collect();
        log::log(&format!("input: swallowing axes {:?}", state.swallowed_axes));
    }
}

/// Sets the keys hidden from the game.
pub fn set_swallowed_keys(keys: impl IntoIterator<Item = u16>) {
    if let Ok(mut state) = STATE.lock() {
        state.swallowed_keys = keys.into_iter().collect();
        log::log(&format!("input: swallowing keys {:?}", state.swallowed_keys));
    }
}

/// Sets the gamepad buttons hidden from the game.
pub fn set_swallowed_buttons(buttons: impl IntoIterator<Item = i32>) {
    if let Ok(mut state) = STATE.lock() {
        state.swallowed_buttons = buttons.into_iter().collect();
        log::log(&format!("input: swallowing buttons {:?}", state.swallowed_buttons));
    }
}

/// Holds a key down for the game to see, with key repeats as a held key
/// gets, then releases it.
pub fn press_key(code: u16, hold: Duration) {
    if let Ok(mut state) = STATE.lock() {
        let now = Instant::now();
        state.held_keys.push(HeldKey {
            code,
            down_sent: false,
            next_repeat: now + KEY_REPEAT_DELAY,
            release_at: now + hold,
        });
    }
}

/// Holds a gamepad button down for the game to see.
pub fn press_button(button: i32, hold: Duration) {
    if let Ok(mut state) = STATE.lock() {
        state.pressed_buttons.push((button, Instant::now() + hold));
    }
}

/// The recent input record, oldest first.
pub fn recent() -> String {
    STATE
        .lock()
        .map(|state| state.recent.iter().map(|line| format!("{line}\n")).collect())
        .unwrap_or_default()
}
