//! The game's controls: each one's name, the glyph code its text uses for
//! it, and what it is bound to, for Lua.
//!
//! The engine keeps every control (Interact, Cast, Move Up...) as a
//! `sgg::RemappableControl`, listed in `sgg::Controls::Scheme`, a
//! `vector_map<HashGuid, RemappableControl*>`: a vector of 16-byte pairs,
//! the hash then the pointer. Game text names a control by its glyph code
//! ("{I}"), drawn as the picture of what it is bound to, and the key mapping
//! screen's rows each point at one control.
//!
//! `RemappableControl` fields (game version 1.143476, both platforms):
//! - At 0xa: set when the control has a gamepad binding (`SetupScheme` with
//!   a gamepad button sets it; `GetTexturePath` shows the button only then).
//! - At 0x58: its glyph code, such as "{I}" (`Controls::SetupControlScheme`;
//!   seen on the Mac only).
//! - At 0x70: its name, a text id ("Use", shown as "Interact").
//! - At 0xa0: its keys, an `eastl::vector` of 32-bit `KeyboardButtonId`s.
//! - At 0xd0: its gamepad button, a `GamepadButtonId`.
//! - At 0xd8: its mouse button, a `MouseButtonId`, -1 for none.
//!
//! `KeyMappingScreen::mControlToRemap` is the control waiting for a new
//! binding, while the key mapping screen asks for one.

use std::sync::OnceLock;

use hades2access_common::log;

use crate::eastl;
use crate::symbols;

const HAS_GAMEPAD: usize = 0xa;
const GLYPH: usize = 0x58;
const NAME: usize = 0x70;
const KEYS: usize = 0xa0;
const GAMEPAD: usize = 0xd0;
const MOUSE: usize = 0xd8;

/// More entries than this means the table was misread.
const MAX_CONTROLS: usize = 256;
const MAX_KEYS: usize = 16;

#[cfg(target_os = "macos")]
mod names {
    pub const SCHEME: &str = "__ZN3sgg8Controls6SchemeE";
    pub const CONTROL_TO_REMAP: &str = "__ZN3sgg16KeyMappingScreen15mControlToRemapE";
    pub const IS_USING_GAMEPAD_GLYPHS: &str = "__ZN3sgg8Controls20IsUsingGamepadGlyphsEv";
}

#[cfg(not(target_os = "macos"))]
mod names {
    pub const SCHEME: &str = "?Scheme@Controls@sgg@@2V?$vector_map@UHashGuid@sgg@@PEAVRemappableControl@2@U?$less@UHashGuid@sgg@@@eastl@@Vallocator_forge@5@V?$vector@U?$pair@UHashGuid@sgg@@PEAVRemappableControl@2@@eastl@@Vallocator_forge@2@@5@@eastl@@A";
    pub const CONTROL_TO_REMAP: &str = "?mControlToRemap@KeyMappingScreen@sgg@@2PEAVRemappableControl@2@EA";
    pub const IS_USING_GAMEPAD_GLYPHS: &str = "?IsUsingGamepadGlyphs@Controls@sgg@@SA_NXZ";
}

struct Globals {
    scheme: usize,
    control_to_remap: Option<usize>,
    is_using_gamepad_glyphs: Option<extern "C" fn() -> bool>,
}

static GLOBALS: OnceLock<Globals> = OnceLock::new();

/// Finds the engine's controls. Main thread, at start.
pub fn resolve() {
    let Some(scheme) = symbols::find(names::SCHEME) else {
        log::log("controls: the control scheme was not found; bindings are not read");
        return;
    };
    let control_to_remap = symbols::find(names::CONTROL_TO_REMAP);
    // SAFETY: the engine's `static bool Controls::IsUsingGamepadGlyphs()`,
    // which takes nothing and only reads settings.
    let is_using_gamepad_glyphs = symbols::find(names::IS_USING_GAMEPAD_GLYPHS)
        .map(|address| unsafe { std::mem::transmute::<usize, extern "C" fn() -> bool>(address) });
    let _ = GLOBALS.set(Globals { scheme, control_to_remap, is_using_gamepad_glyphs });
}

/// The controls in the scheme, or none if it looks wrong.
fn controls() -> Vec<*const u8> {
    let Some(globals) = GLOBALS.get() else { return Vec::new() };
    // SAFETY: the scheme is a live engine global, starting with its vector.
    let (begin, end) = unsafe { eastl::vector_bounds(globals.scheme as *const u8) };
    if begin == 0 || end < begin || (end - begin) % 16 != 0 || (end - begin) / 16 > MAX_CONTROLS {
        return Vec::new();
    }
    (begin..end)
        .step_by(16)
        // SAFETY: each pair's pointer, within the vector's bounds.
        .map(|pair| unsafe { ((pair + 8) as *const *const u8).read() })
        .filter(|control| !control.is_null() && (*control as usize).is_multiple_of(align_of::<usize>()))
        .collect()
}

/// Whether `control` is one of the scheme's controls, so its fields can be
/// read.
pub fn is_control(control: *const u8) -> bool {
    !control.is_null() && controls().contains(&control)
}

/// A control's name, its text id.
///
/// # Safety
/// `control` must be a live control ([`is_control`]).
pub unsafe fn name(control: *const u8) -> String {
    // SAFETY: as the caller guarantees.
    unsafe { eastl::read_string(control.add(NAME)) }
}

/// One line per control, fields separated by tabs: its name, its glyph
/// code, its keys (`KeyboardButtonId`s, separated by commas), its mouse
/// button (`MouseButtonId`, empty for none), its gamepad button
/// (`GamepadButtonId`, empty for none), and "remap" if the key mapping
/// screen is waiting for its new binding.
pub fn describe() -> String {
    let remapping = GLOBALS
        .get()
        .and_then(|globals| globals.control_to_remap)
        // SAFETY: a live engine global holding a pointer.
        .map(|address| unsafe { (address as *const usize).read() })
        .unwrap_or(0);
    let mut text = String::new();
    for control in controls() {
        // SAFETY: a control from the scheme, read at the fields above.
        let line = unsafe {
            let (begin, end) = eastl::vector_bounds(control.add(KEYS));
            let count = if begin != 0 && end >= begin && (end - begin) % 4 == 0 { (end - begin) / 4 } else { 0 };
            let keys: Vec<String> =
                (0..count.min(MAX_KEYS)).map(|i| ((begin + 4 * i) as *const u32).read().to_string()).collect();
            let mouse = control.add(MOUSE).cast::<i32>().read();
            let has_gamepad = control.add(HAS_GAMEPAD).read() & 1 != 0;
            let gamepad = control.add(GAMEPAD).cast::<i32>().read();
            [
                field(&name(control)),
                field(&eastl::read_string(control.add(GLYPH))),
                keys.join(","),
                if mouse >= 0 { mouse.to_string() } else { String::new() },
                if has_gamepad && gamepad > 0 { gamepad.to_string() } else { String::new() },
                if control as usize == remapping { "remap".to_string() } else { String::new() },
            ]
            .join("\t")
        };
        text.push_str(&line);
        text.push('\n');
    }
    text
}

/// Whether the game draws gamepad buttons rather than keys for controls.
pub fn gamepad_glyphs() -> Option<bool> {
    GLOBALS.get()?.is_using_gamepad_glyphs.map(|is_using| is_using())
}

fn field(text: &str) -> String {
    text.replace(['\t', '\n', '\r'], " ")
}
