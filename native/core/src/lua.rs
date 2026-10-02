//! Access to the game's Lua 5.2 state.
//!
//! The engine keeps its `lua_State*` in the global
//! `sgg::ScriptManager::LuaInterface`. The state stays at one address for the
//! whole session but is reset in place on every save load, after which the
//! loader thread re-runs every game script (see docs/devlog.md, S3).
//!
//! Calling into Lua while another engine thread is inside it corrupts the
//! game, so every call goes through [`with_state`], which runs only on the
//! main thread and only while the gate is open:
//! - `sIsParsingScripts` is 0 (the loader thread is not running scripts),
//! - the frame rate is normal (the engine is not in its loading loop, during
//!   which the loader thread deserializes saves into Lua),
//! - `nCcalls` is 0 (nothing is executing inside the state).

use std::ffi::{CStr, c_char, c_int, c_void};
use std::sync::OnceLock;
use std::sync::atomic::{AtomicU8, AtomicU64, Ordering};

use crate::log;

type LuaState = c_void;
type LoadBufferX =
    unsafe extern "C" fn(*mut LuaState, *const c_char, usize, *const c_char, *const c_char) -> c_int;
type PcallK = unsafe extern "C" fn(*mut LuaState, c_int, c_int, c_int, c_int, *const c_void) -> c_int;
type ToLString = unsafe extern "C" fn(*mut LuaState, c_int, *mut usize) -> *const c_char;
type PushLString = unsafe extern "C" fn(*mut LuaState, *const c_char, usize) -> *const c_char;
type GetTop = unsafe extern "C" fn(*mut LuaState) -> c_int;
type SetTop = unsafe extern "C" fn(*mut LuaState, c_int);
type GetGlobal = unsafe extern "C" fn(*mut LuaState, *const c_char);
type SetGlobal = unsafe extern "C" fn(*mut LuaState, *const c_char);
type SetField = unsafe extern "C" fn(*mut LuaState, c_int, *const c_char);
type CreateTable = unsafe extern "C" fn(*mut LuaState, c_int, c_int);
type PushCClosure = unsafe extern "C" fn(*mut LuaState, CFunction, c_int);
type Type = unsafe extern "C" fn(*mut LuaState, c_int) -> c_int;
type ToBoolean = unsafe extern "C" fn(*mut LuaState, c_int) -> c_int;

/// A C function callable from Lua.
pub type CFunction = unsafe extern "C" fn(*mut c_void) -> c_int;

const LUA_TTABLE: c_int = 5;

/// Byte offset of `unsigned short nCcalls` in Lua 5.2's `struct lua_State`
/// (lstate.h): next 8, tt 1, marked 1, status 1, then pointers top, l_G, ci,
/// oldpc, stack_last, stack from 16, `int stacksize` at 64, `nny` at 68.
const NCCALLS_OFFSET: usize = 70;
/// Byte offset of `global_State *l_G`; zero until the state is set up.
const L_G_OFFSET: usize = 24;

/// Above this many frames per second the engine is in its loading loop.
const LOADING_RATE: u64 = 1000;

struct Api {
    lua_interface: usize,
    is_parsing_scripts: usize,
    loadbufferx: LoadBufferX,
    pcallk: PcallK,
    tolstring: ToLString,
    pushlstring: PushLString,
    gettop: GetTop,
    settop: SetTop,
    getglobal: GetGlobal,
    setglobal: SetGlobal,
    setfield: SetField,
    createtable: CreateTable,
    pushcclosure: PushCClosure,
    type_of: Type,
    toboolean: ToBoolean,
}

// SAFETY: the table holds addresses of functions and globals in the game
// image, which never move.
unsafe impl Send for Api {}
unsafe impl Sync for Api {}

static API: OnceLock<Api> = OnceLock::new();

/// Counts fresh Lua environments: bumped each time the engine finishes
/// re-running its scripts. Our Lua must be installed again in each one.
static GENERATION: AtomicU64 = AtomicU64::new(0);
static LAST_PARSING: AtomicU8 = AtomicU8::new(0);

/// Records the engine globals and resolves the Lua C API through `resolve`,
/// which maps an exported C name to its address. Called once by the platform
/// layer; on failure Lua stays disabled.
pub fn init(
    lua_interface: usize,
    is_parsing_scripts: usize,
    resolve: impl Fn(&CStr) -> Option<*const c_void>,
) -> Result<(), String> {
    let get = |name: &CStr| resolve(name).ok_or_else(|| format!("{} not exported", name.to_string_lossy()));
    // SAFETY: each address is the named Lua 5.2 C API function, whose
    // signature matches the type it is converted to.
    let api = unsafe {
        use std::mem::transmute as cast;
        Api {
            lua_interface,
            is_parsing_scripts,
            loadbufferx: cast::<*const c_void, LoadBufferX>(get(c"luaL_loadbufferx")?),
            pcallk: cast::<*const c_void, PcallK>(get(c"lua_pcallk")?),
            tolstring: cast::<*const c_void, ToLString>(get(c"lua_tolstring")?),
            pushlstring: cast::<*const c_void, PushLString>(get(c"lua_pushlstring")?),
            gettop: cast::<*const c_void, GetTop>(get(c"lua_gettop")?),
            settop: cast::<*const c_void, SetTop>(get(c"lua_settop")?),
            getglobal: cast::<*const c_void, GetGlobal>(get(c"lua_getglobal")?),
            setglobal: cast::<*const c_void, SetGlobal>(get(c"lua_setglobal")?),
            setfield: cast::<*const c_void, SetField>(get(c"lua_setfield")?),
            createtable: cast::<*const c_void, CreateTable>(get(c"lua_createtable")?),
            pushcclosure: cast::<*const c_void, PushCClosure>(get(c"lua_pushcclosure")?),
            type_of: cast::<*const c_void, Type>(get(c"lua_type")?),
            toboolean: cast::<*const c_void, ToBoolean>(get(c"lua_toboolean")?),
        }
    };
    API.set(api).map_err(|_| "Lua already initialized".to_owned())
}

/// The current Lua environment generation (see [`GENERATION`]).
pub fn generation() -> u64 {
    GENERATION.load(Ordering::Relaxed)
}

/// Called every frame from the tick, on the main thread.
pub fn on_frame() {
    let Some(api) = API.get() else { return };
    let parsing = read_parsing(api);
    let before = LAST_PARSING.swap(parsing, Ordering::Relaxed);
    if before != 0 && parsing == 0 {
        let generation = GENERATION.fetch_add(1, Ordering::Relaxed) + 1;
        log::log(&format!("game scripts re-parsed; Lua environment generation {generation}"));
    }
}

fn read_parsing(api: &Api) -> u8 {
    // SAFETY: the flag is a byte-sized engine global.
    unsafe { std::ptr::read_volatile(api.is_parsing_scripts as *const u8) }
}

/// Why Lua cannot be entered right now.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Unavailable {
    NotResolved,
    NotMainThread,
    NoState,
    ParsingScripts,
    Loading,
    Busy,
}

impl Unavailable {
    pub fn describe(self) -> &'static str {
        match self {
            Self::NotResolved => "Lua symbols were not resolved",
            Self::NotMainThread => "not on the main thread",
            Self::NoState => "the game has no Lua state yet",
            Self::ParsingScripts => "the game is re-running its scripts",
            Self::Loading => "the game is loading",
            Self::Busy => "Lua is executing",
        }
    }
}

/// A handle to the game's Lua state, valid only inside [`with_state`].
pub struct Lua<'a> {
    api: &'a Api,
    state: *mut LuaState,
}

/// Runs `f` with the game's Lua state if the gate is open.
pub fn with_state<R>(f: impl FnOnce(&Lua) -> R) -> Result<R, Unavailable> {
    let api = API.get().ok_or(Unavailable::NotResolved)?;
    if !log::is_main_thread() {
        return Err(Unavailable::NotMainThread);
    }
    if read_parsing(api) != 0 {
        return Err(Unavailable::ParsingScripts);
    }
    if crate::tick::recent_rate() > LOADING_RATE {
        return Err(Unavailable::Loading);
    }
    // SAFETY: lua_interface is a pointer-sized global, and the field reads
    // stay inside the state struct.
    let state = unsafe { std::ptr::read_volatile(api.lua_interface as *const usize) };
    if state == 0 || unsafe { std::ptr::read_volatile((state + L_G_OFFSET) as *const usize) } == 0 {
        return Err(Unavailable::NoState);
    }
    if unsafe { std::ptr::read_volatile((state + NCCALLS_OFFSET) as *const u16) } != 0 {
        return Err(Unavailable::Busy);
    }
    Ok(f(&Lua { api, state: state as *mut LuaState }))
}

/// Compiles the evaluated source with `print` captured and returns a function
/// that runs it. The source is tried first as an expression, then as a
/// statement block. It runs with an environment that reads and writes the
/// game's globals.
const EVAL_HELPER: &str = r#"
return function(source)
    local lines = {}
    local function join(...)
        local parts = {}
        for i = 1, select('#', ...) do parts[#parts + 1] = tostring((select(i, ...))) end
        return table.concat(parts, '\t')
    end
    local env = setmetatable({ print = function(...) lines[#lines + 1] = join(...) end },
        { __index = _G, __newindex = _G })
    local chunk, err = load('return ' .. source, '=eval', 't', env)
    if not chunk then chunk, err = load(source, '=eval', 't', env) end
    if not chunk then return 'compile error: ' .. tostring(err) end
    local results = table.pack(xpcall(chunk, debug.traceback))
    if not results[1] then
        lines[#lines + 1] = 'runtime error: ' .. tostring(results[2])
    elseif results.n > 1 then
        lines[#lines + 1] = join(table.unpack(results, 2, results.n))
    end
    return table.concat(lines, '\n')
end
"#;

impl Lua<'_> {
    /// Whether a global of this name holds a table.
    pub fn global_is_table(&self, name: &CStr) -> bool {
        // SAFETY: inside with_state; the pushed value is popped.
        unsafe {
            (self.api.getglobal)(self.state, name.as_ptr());
            let is_table = (self.api.type_of)(self.state, -1) == LUA_TTABLE;
            (self.api.settop)(self.state, -2);
            is_table
        }
    }

    /// Sets a global to a new table of C functions.
    pub fn set_function_table(&self, name: &CStr, functions: &[(&CStr, CFunction)]) {
        // SAFETY: inside with_state; createtable pushes the table, each
        // closure is pushed and consumed by setfield, and setglobal pops it.
        unsafe {
            (self.api.createtable)(self.state, 0, functions.len() as c_int);
            for (field, function) in functions {
                (self.api.pushcclosure)(self.state, *function, 0);
                (self.api.setfield)(self.state, -2, field.as_ptr());
            }
            (self.api.setglobal)(self.state, name.as_ptr());
        }
    }

    /// Evaluates Lua source in the game and returns its printed output and
    /// results as text. Errors in the source are reported in the text.
    pub fn eval(&self, source: &str) -> String {
        let api = self.api;
        let lua = self.state;
        // SAFETY: we are inside with_state (main thread, gate open); the
        // stack is restored to its original height before returning.
        unsafe {
            let top = (api.gettop)(lua);
            let name = c"=hades2access";
            let mut status = (api.loadbufferx)(
                lua,
                EVAL_HELPER.as_ptr().cast(),
                EVAL_HELPER.len(),
                name.as_ptr(),
                std::ptr::null(),
            );
            if status == 0 {
                status = (api.pcallk)(lua, 0, 1, 0, 0, std::ptr::null());
            }
            if status == 0 {
                (api.pushlstring)(lua, source.as_ptr().cast(), source.len());
                status = (api.pcallk)(lua, 1, 1, 0, 0, std::ptr::null());
            }
            let text = (api.tolstring)(lua, -1, std::ptr::null_mut());
            let text = if text.is_null() {
                String::new()
            } else {
                CStr::from_ptr(text).to_string_lossy().into_owned()
            };
            (api.settop)(lua, top);
            if status == 0 { text } else { format!("internal error {status}: {text}") }
        }
    }
}

/// Arguments of a call from Lua into one of our C functions.
pub struct Args {
    api: &'static Api,
    state: *mut LuaState,
}

impl Args {
    /// Wraps the state a C function was called with. None if Lua access was
    /// never initialized, which cannot happen for a function we registered.
    ///
    /// # Safety
    /// `state` must be the state passed to the C function by Lua.
    pub unsafe fn of(state: *mut c_void) -> Option<Self> {
        Some(Self { api: API.get()?, state })
    }

    /// The argument at a 1-based index as text, if it is a string or number.
    pub fn string(&self, index: c_int) -> Option<String> {
        // SAFETY: a valid state inside a C function call.
        unsafe {
            let text = (self.api.tolstring)(self.state, index, std::ptr::null_mut());
            (!text.is_null()).then(|| CStr::from_ptr(text).to_string_lossy().into_owned())
        }
    }

    /// The argument at a 1-based index as a boolean (Lua truthiness).
    pub fn boolean(&self, index: c_int) -> bool {
        // SAFETY: a valid state inside a C function call.
        unsafe { (self.api.toboolean)(self.state, index) != 0 }
    }

    /// Pushes a string as a return value; the C function then returns how
    /// many values it pushed.
    pub fn push_string(&self, text: &str) {
        // SAFETY: a valid state inside a C function call; Lua copies the text.
        unsafe {
            (self.api.pushlstring)(self.state, text.as_ptr().cast(), text.len());
        }
    }
}
