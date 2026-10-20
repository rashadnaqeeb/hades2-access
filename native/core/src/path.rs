//! Whether the hero could walk to a point, asked of the engine's own
//! pathfinder, `sgg::Pathfinder::CalcPath`, which the game's units walk by.
//!
//! `static Result CalcPath(Unit*, Vector2 destination, Thing* target, float
//! success_distance, float look_ahead_scale, MoveAIData&, vector<PathfinderNode>&)`
//! runs a weighted A* from the unit's location over a lattice of nodes,
//! testing the unit's collision polygon at each node, and returns a one-byte
//! `Pathfinder::Result`: 0 already there, 1 a complete path, 2 and 3 a
//! partial one (the search hit its budget), 4 no path at all. For the hero
//! the lattice is diamond-shaped, square on screen: nodes 64 units apart in
//! x and 32 in y, alternate rows offset by half, anchored where she stands,
//! so any point is within 40 units of a node. The path succeeds when it
//! reaches a node within the success distance of the point, and ends at
//! that node. It only reads the unit; it writes the output vector and
//! the pathfinder's static working memory, which it resets on each call,
//! so it must run on the main thread (bridge functions do).
//!
//! The settings are a copy of the hero's own `MoveAIData` (her UnitData's,
//! the defaults), changed so the search runs until it finds a path or
//! proves there is none: no camera limit, units not avoided, a look-ahead
//! budget far beyond any room and a node cap. Long steps are off for a
//! walk; for a dash they are on. `AlternateNodeDistance`, when above zero,
//! adds to each step of the lattice a step that far in the same direction,
//! costing 300 more. Like every step it tests only where it lands, never
//! the line between, so it crosses what a dash crosses (Oceanus's water
//! channels) and also what a dash does not (a railing, a thin wall): the
//! caller checks each long step's line itself, from the hops returned. The output
//! vector is ours, one reused for every call (`CalcPath` clears it first)
//! and never freed: the engine grows it with its own allocator.
//!
//! Offsets (game version 1.143476), read from both builds' disassembly and
//! the Windows PDB: the Unit's `pData` (its UnitData) at 0x660 on the Mac
//! and 0x668 on Windows; the UnitData's `MoveAIData*` at 0x28 on both; the
//! `MoveAIData` is 0x68 bytes on the Mac and 0x70 on Windows, whose
//! settings start 4 bytes later (MSVC keeps the base's tail padding).
//! `PathfinderNode` is 0x14 bytes, its position two 32-bit ints first; the
//! vector holds the path from its end back to the start.

use std::sync::{Mutex, OnceLock};

use hades2access_common::log;

use crate::symbols;

#[cfg(target_os = "macos")]
mod names {
    pub const CALC_PATH: &str = "__ZN3sgg10Pathfinder8CalcPathEPNS_4UnitEN10Vectormath7Vector2EPNS_5ThingEffRNS_10MoveAIDataERN5eastl6vectorINS_14PathfinderNodeENS9_15allocator_forgeEEE";
    pub const UNIT_GET: &str = "__ZN3sgg11UnitManager3GetEi";
}

#[cfg(not(target_os = "macos"))]
mod names {
    pub const CALC_PATH: &str = "?CalcPath@Pathfinder@sgg@@SA?AW4Result@12@PEAVUnit@2@VVector2@Vectormath@@PEAVThing@2@MMAEAVMoveAIData@2@AEAV?$vector@UPathfinderNode@sgg@@Vallocator_forge@eastl@@@eastl@@@Z";
    pub const UNIT_GET: &str = "?Get@UnitManager@sgg@@SAPEAVUnit@2@H@Z";
}

#[cfg(target_os = "macos")]
const UNIT_DATA: usize = 0x660;
#[cfg(not(target_os = "macos"))]
const UNIT_DATA: usize = 0x668;
const MOVE_AI_DATA: usize = 0x28;

#[cfg(target_os = "macos")]
const DATA_SIZE: usize = 0x68;
#[cfg(not(target_os = "macos"))]
const DATA_SIZE: usize = 0x70;
/// Where the settings start, past the base (vtable and names).
#[cfg(target_os = "macos")]
const SETTINGS: usize = 0;
#[cfg(not(target_os = "macos"))]
const SETTINGS: usize = 4;

// MoveAIData settings, by their Mac offsets.
const STAY_ON_CAMERA: usize = 0x17;
const REQUIRES_LOS: usize = 0x18;
const AVOID_UNITS: usize = 0x1a;
const ALTERNATE_NODE_DISTANCE: usize = 0x20;
const LOOK_AHEAD_DISTANCE: usize = 0x2c;
const LOOK_AHEAD_MULTIPLIER: usize = 0x54;
const NODE_COUNT_LIMIT: usize = 0x5c;

/// A look-ahead budget, in path length, beyond any room: the search ends by
/// finding a path or running out of ground, not by giving up.
const BUDGET: f32 = 100_000.0;
/// Nodes tried at most: a bound on the work if a room is vast.
const NODE_CAP: i32 = 20_000;
/// Consecutive nodes further apart than this are a long step: ordinary
/// steps on the lattice are at most 64 units.
const HOP: f32 = 100.0;

const NODE_SIZE: usize = 0x14;

/// A `Vectormath::Vector2` by value: two floats, which the C ABI passes in
/// s0 and s1 on the Mac and packed in one general register on Windows, as
/// the engine's own calls do.
#[repr(C)]
#[derive(Clone, Copy)]
struct Vector2 {
    x: f32,
    y: f32,
}

type CalcPath = unsafe extern "C" fn(*mut u8, Vector2, *mut u8, f32, f32, *mut u8, *mut u8) -> u8;
type UnitGet = unsafe extern "C" fn(i32) -> *mut u8;

struct Functions {
    calc_path: CalcPath,
    unit_get: UnitGet,
}

static FUNCTIONS: OnceLock<Functions> = OnceLock::new();

/// The reused output vector: begin, end, capacity.
static PATH: Mutex<[usize; 3]> = Mutex::new([0; 3]);

/// Finds the pathfinder. Main thread, at start.
pub fn resolve() {
    let (Some(calc_path), Some(unit_get)) = (symbols::find(names::CALC_PATH), symbols::find(names::UNIT_GET)) else {
        log::log("path: the pathfinder was not found; paths are not checked");
        return;
    };
    // SAFETY: the engine's functions, by the signatures in this module's
    // header, read from both builds.
    let functions = unsafe {
        Functions {
            calc_path: std::mem::transmute::<usize, CalcPath>(calc_path),
            unit_get: std::mem::transmute::<usize, UnitGet>(unit_get),
        }
    };
    let _ = FUNCTIONS.set(functions);
}

/// The pathfinder's answer for a walk from a unit to a point.
pub struct Walk {
    /// `Pathfinder::Result`: 0 already there, 1 a complete path, 2 or 3
    /// gave up partway, 4 no path.
    pub result: u8,
    /// Where the path ends: the node within the success distance of the
    /// point, which the unit was tested to fit at. None when the path is
    /// empty (already there, or no path).
    pub end: Option<(f32, f32)>,
    /// The path's long steps, each from one node to the next.
    pub hops: Vec<((f32, f32), (f32, f32))>,
}

/// Asks whether the unit with this object id could walk from where it stands
/// to (x, y), arriving within `success_distance`, also stepping `hop` units
/// at a time when it is above zero (a dash). None if the pathfinder or the
/// unit is not there. Main thread only.
pub fn walk(id: i32, x: f32, y: f32, success_distance: f32, hop: f32) -> Option<Walk> {
    let functions = FUNCTIONS.get()?;
    // SAFETY: UnitManager::Get returns null for an unknown id.
    let unit = unsafe { (functions.unit_get)(id) };
    if unit.is_null() {
        return None;
    }
    // SAFETY: a live unit: its UnitData, then the UnitData's MoveAIData
    // (offsets in this module's header), each checked for null; the copy is
    // ours, so the shared settings are never written.
    let mut data = [0u64; DATA_SIZE / 8];
    unsafe {
        let unit_data = unit.add(UNIT_DATA).cast::<*const u8>().read();
        if unit_data.is_null() {
            return None;
        }
        let shared = unit_data.add(MOVE_AI_DATA).cast::<*const u8>().read();
        if shared.is_null() {
            return None;
        }
        std::ptr::copy_nonoverlapping(shared, data.as_mut_ptr().cast::<u8>(), DATA_SIZE);
        let bytes = data.as_mut_ptr().cast::<u8>().add(SETTINGS);
        bytes.add(STAY_ON_CAMERA).write(0);
        bytes.add(REQUIRES_LOS).write(0);
        bytes.add(AVOID_UNITS).write(0);
        bytes.add(ALTERNATE_NODE_DISTANCE).cast::<f32>().write_unaligned(hop.max(0.0));
        bytes.add(LOOK_AHEAD_DISTANCE).cast::<f32>().write_unaligned(BUDGET);
        bytes.add(LOOK_AHEAD_MULTIPLIER).cast::<f32>().write_unaligned(1.0);
        bytes.add(NODE_COUNT_LIMIT).cast::<i32>().write_unaligned(NODE_CAP);
    }
    let mut path = PATH.lock().unwrap_or_else(|poisoned| poisoned.into_inner());
    // SAFETY: CalcPath on the main thread, with a live unit, settings it only
    // reads and our vector, which it clears and fills.
    let result = unsafe {
        (functions.calc_path)(
            unit,
            Vector2 { x, y },
            std::ptr::null_mut(),
            success_distance,
            1.0,
            data.as_mut_ptr().cast::<u8>(),
            path.as_mut_ptr().cast::<u8>(),
        )
    };
    // SAFETY: the nodes are the engine's, between begin and end.
    let nodes = unsafe { nodes(&path) };
    let hops = nodes
        .windows(2)
        .filter(|pair| {
            let ((ax, ay), (bx, by)) = (pair[0], pair[1]);
            (ax - bx).hypot(ay - by) > HOP
        })
        .map(|pair| (pair[0], pair[1]))
        .collect();
    Some(Walk { result, end: nodes.first().copied(), hops })
}

/// The path's nodes, from its end (the vector runs from the goal back to
/// the start).
///
/// # Safety
/// The vector must hold the nodes CalcPath just wrote.
unsafe fn nodes(path: &[usize; 3]) -> Vec<(f32, f32)> {
    let (begin, end) = (path[0], path[1]);
    if begin == 0 || end <= begin || (end - begin) % NODE_SIZE != 0 {
        return Vec::new();
    }
    (begin..end)
        .step_by(NODE_SIZE)
        .map(|node| {
            // SAFETY: a node within the vector, as the caller guarantees.
            let at = node as *const i32;
            let (x, y) = unsafe { (at.read_unaligned(), at.add(1).read_unaligned()) };
            (x as f32, y as f32)
        })
        .collect()
}
