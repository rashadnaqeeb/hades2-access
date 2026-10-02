//! The engine symbols the core uses, by each platform's mangled name, and
//! resolving the Lua and audio modules through the loader's lookup.

use std::ffi::{CStr, c_void};

use hades2access_common::abi::Str;
use hades2access_common::log;

use crate::{audio, lua};

#[cfg(target_os = "macos")]
mod names {
    /// The engine global that holds the live `lua_State*`.
    pub const LUA_INTERFACE: &str = "__ZN3sgg13ScriptManager12LuaInterfaceE";
    /// `sgg::ScriptManager::sIsParsingScripts`.
    pub const IS_PARSING_SCRIPTS: &str = "__ZN3sgg13ScriptManager17sIsParsingScriptsE";
    pub const FMOD_CORE_SYSTEM: &str = "__ZN3sgg12AudioManager18mFmodCoreSystemPtrE";
    pub const LISTENER_LOCATION: &str = "__ZN3sgg12AudioManager17mListenerLocationE";
    /// `sgg::AudioData::Data`.
    pub const AUDIO_DATA: &str = "__ZN3sgg9AudioData4DataE";
}

#[cfg(not(target_os = "macos"))]
mod names {
    pub const LUA_INTERFACE: &str = "?LuaInterface@ScriptManager@sgg@@2ULua@@A";
    /// A volatile unsigned int.
    pub const IS_PARSING_SCRIPTS: &str = "?sIsParsingScripts@ScriptManager@sgg@@0IC";
    pub const FMOD_CORE_SYSTEM: &str = "?mFmodCoreSystemPtr@AudioManager@sgg@@3PEAVSystem@FMOD@@EA";
    pub const LISTENER_LOCATION: &str = "?mListenerLocation@AudioManager@sgg@@3VVector2@Vectormath@@A";
    pub const AUDIO_DATA: &str = "?Data@AudioData@sgg@@2UAudioDataDef@2@A";
}

/// The listener height is the float at this offset in `sgg::AudioData::Data`,
/// read there by `AudioManager::SetListenerLocation` on both platforms.
const LISTENER_HEIGHT_OFFSET: usize = 0x10;

/// A game symbol's address through the loader, or None.
pub fn find(name: &str) -> Option<usize> {
    let host = crate::host()?;
    // SAFETY: the loader's lookup, with text live for the call.
    let address = unsafe { (host.symbol)(Str::new(name)) };
    (address != 0).then_some(address)
}

fn find_c(name: &CStr) -> Option<*const c_void> {
    find(name.to_str().ok()?).map(|address| address as *const c_void)
}

pub fn resolve_lua() {
    let (Some(lua_interface), Some(is_parsing_scripts)) = (find(names::LUA_INTERFACE), find(names::IS_PARSING_SCRIPTS))
    else {
        log::log("Lua disabled: ScriptManager globals not found");
        return;
    };
    match lua::init(lua_interface, is_parsing_scripts, find_c) {
        Ok(()) => log::log(&format!("Lua API resolved; LuaInterface at {lua_interface:#x}")),
        Err(err) => log::log(&format!("Lua disabled: {err}")),
    }
}

pub fn resolve_audio() {
    let (Some(system), Some(listener), Some(audio_data)) =
        (find(names::FMOD_CORE_SYSTEM), find(names::LISTENER_LOCATION), find(names::AUDIO_DATA))
    else {
        log::log("audio disabled: AudioManager globals not found");
        return;
    };
    let globals = audio::Globals { system, listener, listener_height: audio_data + LISTENER_HEIGHT_OFFSET };
    #[cfg(target_os = "macos")]
    let result = audio::init(globals, find_c);
    // The game has already loaded its fmod.dll; this finds that copy.
    #[cfg(not(target_os = "macos"))]
    let result = std::env::current_exe()
        .map_err(|e| e.to_string())
        .and_then(|exe| hades2access_common::dylib::Library::open(&exe.with_file_name("fmod.dll")))
        .and_then(|fmod| audio::init(globals, |name| fmod.symbol(name)));
    match result {
        Ok(()) => log::log("audio: FMOD exports resolved"),
        Err(err) => log::log(&format!("audio disabled: {err}")),
    }
}
