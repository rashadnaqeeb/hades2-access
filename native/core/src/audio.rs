//! Spike S10: the mod's own sounds, played through the game's FMOD.
//!
//! The engine keeps its FMOD core system in a global
//! (`sgg::AudioManager::mFmodCoreSystemPtr` on macOS). Sounds made on that
//! system share the engine's listener, which it places each frame at
//! (x, height, -y) above the player's world position (x, y); a sound placed
//! at (x, 0, -y) is therefore panned and attenuated like a game sound at
//! world (x, y). The listener follows the camera, which can lead or lag the
//! player, not the player. Our sounds go to the master channel group, outside the
//! game's Studio buses, so the game's volume settings do not apply to them.
//!
//! The FMOD functions are the C exports of the game's own FMOD library.
//! For the spike the only sound is a short chime synthesized in memory.

use std::ffi::{CStr, c_int, c_uint, c_void};
use std::sync::{Mutex, OnceLock};

use hades2access_common::log;

#[repr(C)]
struct Vector {
    x: f32,
    y: f32,
    z: f32,
}

type CreateSoundFn = unsafe extern "C" fn(*mut c_void, *const u8, c_uint, *mut u8, *mut *mut c_void) -> c_int;
type PlaySoundFn = unsafe extern "C" fn(*mut c_void, *mut c_void, *mut c_void, c_int, *mut *mut c_void) -> c_int;
type Set3DAttributesFn = unsafe extern "C" fn(*mut c_void, *const Vector, *const Vector) -> c_int;
type Set3DMinMaxDistanceFn = unsafe extern "C" fn(*mut c_void, f32, f32) -> c_int;
type SetPausedFn = unsafe extern "C" fn(*mut c_void, c_int) -> c_int;

/// Addresses of the engine globals the audio module reads.
pub struct Globals {
    /// The FMOD core system pointer.
    pub system: usize,
    /// The listener's world position, two floats: the camera's position
    /// (`sgg::AudioManager::mListenerLocation`), not the player's.
    pub listener: usize,
    /// The listener's height above the play plane, a float.
    pub listener_height: usize,
}

struct Api {
    globals: Globals,
    create_sound: CreateSoundFn,
    play_sound: PlaySoundFn,
    set_3d_attributes: Set3DAttributesFn,
    set_3d_min_max_distance: Set3DMinMaxDistanceFn,
    set_paused: SetPausedFn,
}

static API: OnceLock<Api> = OnceLock::new();

/// The chime, created on first use. Stored as an address: FMOD sound
/// handles are only used from the main thread.
static CHIME: Mutex<Option<usize>> = Mutex::new(None);

const FMOD_OK: c_int = 0;
const FMOD_ERR_INVALID_PARAM: c_int = 31;
const FMOD_LOOP_OFF: c_uint = 0x1;
const FMOD_3D: c_uint = 0x10;
const FMOD_CREATESAMPLE: c_uint = 0x100;
const FMOD_OPENMEMORY: c_uint = 0x800;
/// Sizes of `FMOD_CREATESOUNDEXINFO` tried in turn: FMOD rejects any but its
/// own with an invalid-parameter error, and the size varies by version.
const EXINFO_SIZES: &[u32] = &[224, 232, 240, 216, 248, 256];

/// Within this distance a sound plays at full volume; beyond the maximum it
/// stops getting quieter. World units: a room is a few thousand across.
const MIN_DISTANCE: f32 = 250.0;
const MAX_DISTANCE: f32 = 4000.0;

/// Resolves the FMOD exports. The core system pointer is null until the
/// engine starts its audio.
pub fn init(globals: Globals, resolve: impl Fn(&CStr) -> Option<*const c_void>) -> Result<(), String> {
    let get = |name: &CStr| resolve(name).ok_or_else(|| format!("{} not found", name.to_string_lossy()));
    // SAFETY: each export is transmuted to its documented C signature.
    let api = unsafe {
        Api {
            globals,
            create_sound: std::mem::transmute::<*const c_void, CreateSoundFn>(get(c"FMOD_System_CreateSound")?),
            play_sound: std::mem::transmute::<*const c_void, PlaySoundFn>(get(c"FMOD_System_PlaySound")?),
            set_3d_attributes: std::mem::transmute::<*const c_void, Set3DAttributesFn>(get(
                c"FMOD_Channel_Set3DAttributes",
            )?),
            set_3d_min_max_distance: std::mem::transmute::<*const c_void, Set3DMinMaxDistanceFn>(get(
                c"FMOD_Channel_Set3DMinMaxDistance",
            )?),
            set_paused: std::mem::transmute::<*const c_void, SetPausedFn>(get(c"FMOD_Channel_SetPaused")?),
        }
    };
    let _ = API.set(api);
    Ok(())
}

/// Plays the chime at world position (x, y). Main thread only.
pub fn play_chime(x: f32, y: f32) -> Result<(), String> {
    let api = API.get().ok_or("audio not initialized")?;
    // SAFETY: the slot is an engine global holding a pointer.
    let system = unsafe { (api.globals.system as *const *mut c_void).read() };
    if system.is_null() {
        return Err("FMOD system not created yet".into());
    }
    let sound = chime(api, system)?;
    let mut channel: *mut c_void = std::ptr::null_mut();
    // SAFETY: FMOD C calls on the engine's live system with our own sound;
    // the channel is started paused so it is placed before it is heard.
    unsafe {
        check((api.play_sound)(system, sound, std::ptr::null_mut(), 1, &mut channel), "PlaySound")?;
        let position = Vector { x, y: 0.0, z: -y };
        let velocity = Vector { x: 0.0, y: 0.0, z: 0.0 };
        check((api.set_3d_attributes)(channel, &position, &velocity), "Set3DAttributes")?;
        check((api.set_3d_min_max_distance)(channel, MIN_DISTANCE, MAX_DISTANCE), "Set3DMinMaxDistance")?;
        check((api.set_paused)(channel, 0), "SetPaused")?;
    }
    Ok(())
}

/// The listener's world position and height, as the engine last set them.
pub fn listener() -> Option<(f32, f32, f32)> {
    let api = API.get()?;
    // SAFETY: engine globals holding floats, written on the main thread.
    unsafe {
        let location = api.globals.listener as *const f32;
        Some((location.read(), location.add(1).read(), (api.globals.listener_height as *const f32).read()))
    }
}

fn chime(api: &Api, system: *mut c_void) -> Result<*mut c_void, String> {
    let mut cached = CHIME.lock().map_err(|_| "chime lock poisoned")?;
    if let Some(sound) = *cached {
        return Ok(sound as *mut c_void);
    }
    let wav = chime_wav();
    let len = u32::try_from(wav.len()).map_err(|_| "chime too long")?;
    let mode = FMOD_OPENMEMORY | FMOD_CREATESAMPLE | FMOD_3D | FMOD_LOOP_OFF;
    for &size in EXINFO_SIZES {
        let mut exinfo = [0u8; 512];
        exinfo[0..4].copy_from_slice(&size.to_le_bytes());
        exinfo[4..8].copy_from_slice(&len.to_le_bytes());
        let mut sound: *mut c_void = std::ptr::null_mut();
        // SAFETY: FMOD copies the in-memory file (CREATESAMPLE) during the
        // call; exinfo is zeroed beyond the fields set.
        let result = unsafe { (api.create_sound)(system, wav.as_ptr(), mode, exinfo.as_mut_ptr(), &mut sound) };
        if result == FMOD_ERR_INVALID_PARAM {
            continue;
        }
        check(result, "CreateSound")?;
        log::log(&format!("audio: chime created (exinfo size {size})"));
        *cached = Some(sound as usize);
        return Ok(sound);
    }
    Err("CreateSound rejected every exinfo size".into())
}

fn check(result: c_int, what: &str) -> Result<(), String> {
    if result == FMOD_OK { Ok(()) } else { Err(format!("FMOD {what} failed: error {result}")) }
}

/// A 0.35 second two-note chime as a 16-bit mono WAV file image.
fn chime_wav() -> Vec<u8> {
    const RATE: u32 = 44_100;
    let samples = (RATE as f32 * 0.35) as usize;
    let mut pcm = Vec::with_capacity(samples * 2);
    for i in 0..samples {
        let t = i as f32 / RATE as f32;
        let frequency = if t < 0.12 { 880.0 } else { 1318.5 };
        let since_note = if t < 0.12 { t } else { t - 0.12 };
        let envelope = (since_note * 200.0).min(1.0) * (-since_note * 9.0).exp();
        let value = (t * frequency * std::f32::consts::TAU).sin() * envelope * 0.6;
        pcm.extend_from_slice(&((value * i16::MAX as f32) as i16).to_le_bytes());
    }
    let data_len = pcm.len() as u32;
    let mut wav = Vec::with_capacity(44 + pcm.len());
    wav.extend_from_slice(b"RIFF");
    wav.extend_from_slice(&(36 + data_len).to_le_bytes());
    wav.extend_from_slice(b"WAVEfmt ");
    wav.extend_from_slice(&16u32.to_le_bytes());
    wav.extend_from_slice(&1u16.to_le_bytes()); // PCM
    wav.extend_from_slice(&1u16.to_le_bytes()); // mono
    wav.extend_from_slice(&RATE.to_le_bytes());
    wav.extend_from_slice(&(RATE * 2).to_le_bytes());
    wav.extend_from_slice(&2u16.to_le_bytes());
    wav.extend_from_slice(&16u16.to_le_bytes());
    wav.extend_from_slice(b"data");
    wav.extend_from_slice(&data_len.to_le_bytes());
    wav.extend_from_slice(&pcm);
    wav
}
