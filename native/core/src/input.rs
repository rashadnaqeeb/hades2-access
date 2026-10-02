//! Keyboard and gamepad input, seen before the game sees it.
//!
//! Platform layers report every key event and every gamepad button or axis
//! read here, and ask whether to hide it from the game. The Lua mod drains
//! the events each frame ([`take_events`]) and decides, every frame, which
//! keys and buttons the game must not see ([`set_swallowed`]): those of its
//! live actions, and while it owns navigation, the navigation keys. A key is
//! swallowed by code alone or as a chord (code and exact modifiers), and a
//! key whose press was swallowed has its release swallowed too. Platform
//! layers also take injected input from here, so the mod (or the dev server)
//! can press game keys and buttons; injected keys are never swallowed.
//!
//! Key codes are platform virtual key codes (macOS `kVK_*`, Windows `VK_*`);
//! buttons and axes are SDL game controller enums. Modifiers are the bit
//! mask in [`hades2access_common::abi::modifiers`].

use std::collections::{HashSet, VecDeque};
use std::sync::{LazyLock, Mutex};
use std::time::{Duration, Instant};

use hades2access_common::abi::{InjectedKey, key_action};
use hades2access_common::log;

/// How long an injected key or button is held when no duration is given:
/// long enough that the game sees it down for several frames.
pub const DEFAULT_PRESS: Duration = Duration::from_millis(100);
/// Key repeat timing for injected held keys, near the system defaults.
const KEY_REPEAT_DELAY: Duration = Duration::from_millis(500);
const KEY_REPEAT_INTERVAL: Duration = Duration::from_millis(60);
/// Lines kept in the recent-input record.
const RECENT_LINES: usize = 64;
/// Events kept for Lua between drains; older ones are dropped.
const MAX_EVENTS: usize = 256;
const SDL_BUTTON_COUNT: usize = 21;
/// SDL game controller axes: two sticks (x and y each) and two triggers.
const SDL_AXIS_COUNT: usize = 6;
/// A stick or trigger counts as pushed past this, and as released below
/// [`AXIS_RELEASE`]; the gap keeps a stick resting near the edge from
/// flickering.
const AXIS_PRESS: i16 = 16_000;
const AXIS_RELEASE: i16 = 10_000;

/// What to hide from the game.
#[derive(Default, PartialEq, Eq)]
struct Swallow {
    /// Keys hidden whatever the modifiers.
    keys: HashSet<u16>,
    /// Keys hidden only with exactly these modifiers.
    chords: HashSet<(u16, u8)>,
    buttons: HashSet<i32>,
    axes: HashSet<i32>,
}

impl Swallow {
    fn key(&self, code: u16, modifiers: u8) -> bool {
        self.keys.contains(&code) || self.chords.contains(&(code, modifiers))
    }
}

/// Which layer sets a swallow set: the Lua mod every frame, or the dev
/// server for tests. The game sees neither layer's input.
#[derive(Clone, Copy)]
pub enum Layer {
    Lua,
    Dev,
}

struct State {
    lua: Swallow,
    /// The spec the Lua set was last built from, to skip unchanged updates.
    lua_spec: String,
    dev: Swallow,
    /// Keys whose press was swallowed, so their release is too.
    swallowed_down: HashSet<u16>,
    held_keys: Vec<HeldKey>,
    pressed_buttons: Vec<(i32, Instant)>,
    button_down: [bool; SDL_BUTTON_COUNT],
    /// Each axis's direction: -1, 0 or 1.
    axis_zone: [i8; SDL_AXIS_COUNT],
    recent: VecDeque<String>,
    events: VecDeque<String>,
}

/// An injected key being held down.
struct HeldKey {
    code: u16,
    down_sent: bool,
    next_repeat: Instant,
    release_at: Instant,
}

static STATE: LazyLock<Mutex<State>> = LazyLock::new(|| {
    Mutex::new(State {
        lua: Swallow::default(),
        lua_spec: String::new(),
        dev: Swallow::default(),
        swallowed_down: HashSet::new(),
        held_keys: Vec::new(),
        pressed_buttons: Vec::new(),
        button_down: [false; SDL_BUTTON_COUNT],
        axis_zone: [0; SDL_AXIS_COUNT],
        recent: VecDeque::new(),
        events: VecDeque::new(),
    })
});

fn record(state: &mut State, line: String) {
    if state.recent.len() == RECENT_LINES {
        state.recent.pop_front();
    }
    state.recent.push_back(format!("frame {}: {line}", crate::tick::frames()));
}

fn push_event(state: &mut State, event: String) {
    if state.events.len() == MAX_EVENTS {
        state.events.pop_front();
    }
    state.events.push_back(event);
}

fn action_name(action: u8) -> &'static str {
    match action {
        key_action::DOWN => "down",
        key_action::UP => "up",
        _ => "modifiers",
    }
}

/// Reports a key event. Returns true if the game must not see it.
pub fn on_key(code: u16, action: u8, modifiers: u8, repeat: bool, injected: bool) -> bool {
    let Ok(mut state) = STATE.lock() else { return false };
    let swallow = match action {
        _ if injected => false,
        key_action::DOWN => {
            let swallow = state.lua.key(code, modifiers) || state.dev.key(code, modifiers);
            if swallow {
                state.swallowed_down.insert(code);
            }
            swallow
        }
        key_action::UP => {
            state.swallowed_down.remove(&code) || state.lua.keys.contains(&code) || state.dev.keys.contains(&code)
        }
        _ => false,
    };
    let name = action_name(action);
    let line = format!(
        "key {code} {name} mods {modifiers}{}{}{}",
        if repeat { " repeat" } else { "" },
        if injected { " injected" } else { "" },
        if swallow { " swallowed" } else { "" }
    );
    record(&mut state, line);
    if action != key_action::MODIFIERS {
        let event = format!(
            "key {code} {name} {modifiers} {}{}",
            u8::from(repeat),
            if injected { " injected" } else { "" }
        );
        push_event(&mut state, event);
    }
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
            return Some(InjectedKey { code, action: key_action::DOWN, repeat: false });
        }
        if now >= key.release_at {
            state.held_keys.remove(i);
            return Some(InjectedKey { code, action: key_action::UP, repeat: false });
        }
        if now >= key.next_repeat {
            key.next_repeat = now + KEY_REPEAT_INTERVAL;
            return Some(InjectedKey { code, action: key_action::DOWN, repeat: true });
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
    let swallowed = state.swallowed_down.contains(&code)
        || state.lua.keys.contains(&code)
        || state.dev.keys.contains(&code);
    swallowed.then_some(false)
}

/// Filters a gamepad button read by the game.
pub fn filter_button(button: i32, pressed: bool) -> bool {
    let Ok(mut state) = STATE.lock() else { return pressed };
    let now = Instant::now();
    state.pressed_buttons.retain(|(_, until)| *until > now);
    let injected = state.pressed_buttons.iter().any(|(b, _)| *b == button);
    let swallowed = state.lua.buttons.contains(&button) || state.dev.buttons.contains(&button);
    if let Some(slot) = usize::try_from(button).ok().filter(|&i| i < SDL_BUTTON_COUNT)
        && state.button_down[slot] != pressed
    {
        state.button_down[slot] = pressed;
        let name = if pressed { "down" } else { "up" };
        let line = format!("button {button} {name}{}", if swallowed { " swallowed" } else { "" });
        record(&mut state, line);
        push_event(&mut state, format!("button {button} {name}"));
    }
    if injected {
        return true;
    }
    pressed && !swallowed
}

/// Where the game is told the mouse is while it ignores the mouse: far off
/// its window, over nothing.
const MOUSE_AWAY: i32 = -10_000;

/// Filters the mouse the game reads each frame. The game selects whatever
/// the mouse is over, even when the player never touches it: the pointer
/// sits wherever the system left it, over a menu as it opens or after a
/// switch back to the game. The mod's players do not use the mouse, so the
/// game is told it is away and unpressed. (To become a setting for a
/// sighted helper.) The macOS loader filters the game's `SDL_GetMouseState`
/// through here, the Windows loader its mouse messages.
pub fn filter_mouse(_x: i32, _y: i32, _buttons: u32) -> (i32, i32, u32) {
    (MOUSE_AWAY, MOUSE_AWAY, 0)
}

/// Filters a gamepad axis read by the game: a swallowed axis reads as
/// centered. Each time an axis is pushed into or let out of a direction, an
/// event is queued for Lua: `axis <axis> <-|+> <down|up>`, so a stick
/// direction can act as a button.
pub fn filter_axis(axis: i32, value: i16) -> i16 {
    let Ok(mut state) = STATE.lock() else { return value };
    if let Some(slot) = usize::try_from(axis).ok().filter(|&i| i < SDL_AXIS_COUNT) {
        let old = state.axis_zone[slot];
        let new = match old {
            0 if value >= AXIS_PRESS => 1,
            0 if value <= -AXIS_PRESS => -1,
            1 if value < AXIS_RELEASE => if value <= -AXIS_PRESS { -1 } else { 0 },
            -1 if value > -AXIS_RELEASE => if value >= AXIS_PRESS { 1 } else { 0 },
            zone => zone,
        };
        if new != old {
            state.axis_zone[slot] = new;
            let sign = |zone: i8| if zone > 0 { '+' } else { '-' };
            if old != 0 {
                push_event(&mut state, format!("axis {axis} {} up", sign(old)));
            }
            if new != 0 {
                push_event(&mut state, format!("axis {axis} {} down", sign(new)));
            }
            record(&mut state, format!("axis {axis} zone {new}"));
        }
    }
    if state.lua.axes.contains(&axis) || state.dev.axes.contains(&axis) { 0 } else { value }
}

/// Sets what one layer hides from the game, from a spec of space-separated
/// items: `k<code>` for a key whatever the modifiers, `k<code>:<mods>` for a
/// chord, `b<button>`, `a<axis>`. Unchanged specs cost one comparison.
pub fn set_swallowed(layer: Layer, spec: &str) {
    let Ok(mut state) = STATE.lock() else { return };
    if matches!(layer, Layer::Lua) && state.lua_spec == spec {
        return;
    }
    let mut swallow = Swallow::default();
    for item in spec.split_whitespace() {
        let (kind, rest) = item.split_at(1.min(item.len()));
        match kind {
            "k" => match rest.split_once(':') {
                Some((code, mods)) => {
                    if let (Ok(code), Ok(mods)) = (code.parse(), mods.parse()) {
                        swallow.chords.insert((code, mods));
                    }
                }
                None => {
                    if let Ok(code) = rest.parse() {
                        swallow.keys.insert(code);
                    }
                }
            },
            "b" => {
                if let Ok(button) = rest.parse() {
                    swallow.buttons.insert(button);
                }
            }
            "a" => {
                if let Ok(axis) = rest.parse() {
                    swallow.axes.insert(axis);
                }
            }
            _ => {}
        }
    }
    match layer {
        Layer::Lua => {
            state.lua = swallow;
            state.lua_spec = spec.to_owned();
        }
        Layer::Dev => {
            log::log(&format!("input: dev swallow set to {spec:?}"));
            state.dev = swallow;
        }
    }
}

/// Input events since the last call, oldest first, one per line:
/// `key <code> <down|up> <modifiers> <repeat 0|1>[ injected]`,
/// `button <button> <down|up>`, or `axis <axis> <-|+> <down|up>`.
pub fn take_events() -> String {
    let Ok(mut state) = STATE.lock() else { return String::new() };
    let mut text = String::new();
    for event in state.events.drain(..) {
        text.push_str(&event);
        text.push('\n');
    }
    text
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
