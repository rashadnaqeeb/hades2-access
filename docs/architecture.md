# Hades 2 Access: architecture and roadmap

Status (2026-10-02): framework plan. Every Mac proof of concept has passed (S1 to S10: injection, the frame tick, safe Lua access, the dev server, speech, reading focus on Lua screens, owning input, reading the C++ menus, teleport, and the mod's own positioned sound); their results are in `docs/spikes.md`. The Windows spikes (W0 to W8) passed on a Windows PC the same day. Anything not yet proven by a spike is a design intention, not a fact.

## Goals

The mod targets completely blind players on macOS (native Apple Silicon build) and Windows. It must:

1. Read everything under the game's focus. When focus moves, read the newly focused control in full.
2. Read things the game's focus cannot reach: status information, mod-inserted options, and anything else a sighted player sees but cannot select. To do this the mod owns navigation. The game supplies the reachable elements; the mod decides the order and what lies between them.
3. Provide teleportation inside the world, so a player can reach rewards, doors, and other points of interest.
4. Provide audio cues that make the world navigable by ear, ideally to the point where teleporting is optional.

## Reference projects and what we take from each

- wotr-access (`~/Documents/wotr-access`) is the structural model. We take its speech pipeline, its screen manager, its immediate-mode graph navigator, its world model and scanner, its settings tree, its input layer, its host and module split for hot reload, and its dev server. Its CLAUDE.md and `.claude/commands/audit.md` are the model for this repo's rules.
- VoiceUnder (`~/Documents/voiceunder`) is the engine model. It solved the same engine family for Hades 1: injecting into the game on both platforms, finding engine functions by symbol name, the Lua bridge rules, Prism speech on both platforms, the FMOD audio path, safe teleporting, and dozens of crash lessons. We reuse its native techniques and its lessons, but not its structure. In VoiceUnder a lot of behavior lives in native code; here behavior lives in Lua and native code only provides capabilities.
- FlatArther's HadesIIAccess (MIT, not yet downloaded, https://github.com/flat-arther/FlatArther-HadesIIAccess-Public) is a Windows-only Hades II mod built on Hell2Modding that plays audio beacons through the game's FMOD. It may be a knowledge source for Hades II specifics.
- Hell2Modding (`reference/Hell2Modding`, MIT) is the community Windows loader. We do not use it (see Decisions), but its `src/lua_extensions/bindings/tolk/tolk.cpp` and `hades_ida.hpp` hold Windows struct offsets for text boxes and things, and its `main.cpp` lists the roughly 97 engine symbols it resolves from the Windows PDB. Both are a head start for our own native work.

## Facts about Hades II that shape the design

These were verified on the installed macOS build, version 1.143476, from 2026-10-01, first by reading the binary and scripts and then live in the game during the spikes (`docs/spikes.md`). The Windows build of the same version was inspected in spike W0. Raw dumps are in `recon/out/` and `recon/out/windows/` (gitignored).

- The engine is one thin arm64 binary, `Hades II.app/Contents/MacOS/Hades II`. It is not stripped: about 3,700 `sgg::` functions survive as local symbols, so they must be found by walking the Mach-O symbol table, not with dlsym. There is no PDB or DWARF on Mac, so struct offsets must be reverse engineered. The Windows build is x64 and ships a matching `Hades2.pdb`, which names every engine symbol the Mac build uses (spike W0).
- Lua is a statically linked Lua 5.2. On Mac the whole Lua C API is exported, so dlsym finds it; on Windows it is not exported, and its addresses come from the PDB (the shipped `lua52.dll` belongs to a tool, not the game). The pointer to the live `lua_State` sits in the global `sgg::ScriptManager::LuaInterface`. The state stays at one address for the whole session, but it is reset in place at startup and on every save load. The loader thread then re-runs every game script while `sgg::ScriptManager::sIsParsingScripts` is 1, and afterwards deserializes the save into Lua during the loading loop. Anything held in Lua is lost at each reset. In normal play the engine runs Lua on the main thread only.
- The vanilla Lua sandbox has no `io`, `os`, or `package`. Lua alone cannot speak, read files, or open sockets, so a native component is required.
- The code signature is ad-hoc with hardened runtime on, but the entitlements allow DYLD environment variables, disable library validation, and allow unsigned executable memory. A dylib injected with `DYLD_INSERT_LIBRARIES` loads. Steam on macOS cannot set environment variables from launch options, so a launcher app sets it and execs the game. Nothing the game loads may live under `~/Documents`, which macOS privacy protection blocks it from reading. Whether we can patch code pages in place is untested: S8 found virtual-table patching enough for the C++ menus, so nothing needs it yet. Hades 1 avoided the question by running under Rosetta.
- The main loop runs inside the app delegate, which calls `-[MetalKitApplication update]` once per frame on the main thread and pumps AppKit events itself. Keyboard and mouse input arrive through AppKit on Mac and as window messages pumped with `PeekMessageA` on Windows. On both, SDL is used only for gamepads, which the engine polls with `SDL_GameControllerGetButton` and `GetAxis`. During loading, and while unfocused unless the config option `RequireFocusToUpdate` is false, `update` runs in a tight loop of tens to hundreds of thousands of calls a second.
- Almost all in-game UI is Lua. Each screen has an open function that copies its entry in `ScreenData`, calls `OnScreenOpened` (`UILogic.lua:599`), builds components, and enters `HandleScreenInput` (`UILogic.lua:883`). Open screens are tracked in the `ActiveScreens` table, and `GetTopScreen` is at `UILogic.lua:625`. A single global `OnMouseOver` handler (`UILogic.lua:1454`) dispatches the focused button's `OnMouseOverFunctionName`, so wrapping it gives a universal "focus moved" event for Lua screens.
- The main menu, pause menu, settings, key mapping, save and load, and language screens are C++ screens defined in `Content/Game/GUI/*.sjson`. Lua cannot see their focus. Replacing the virtual `OnSelected` entry in each component class's table catches every highlight move without changing code, and the component's fields give its text and the config option it edits (spike S8).
- The world is queryable from Lua. Exits are in `MapState.OfferedExitDoors`, enemies and NPCs in `ActiveEnemies`, and obstacles, including rewards, in `MapState.ActiveObstacles`; `IsUseable` separates usable objects from scenery, and `OnActiveUseTarget` reports what interact would use (spike S9). Groups such as `ExitDoors`, `Loot`, `NPCs`, and `ConsumableItems` work with `GetClosest`. `Teleport`, `GetLocation`, `GetDistance`, `HasLineOfSight`, and `IsLocationBlocked` are all callable from Lua.
- Text lives in `Content/Game/Text/<lang>/*.sjson` in 15 languages, with heavy inline markup (`{#Format}`, `{$Keywords.X}`, `{!Icons.X}`, control glyphs like `{I}`). `GetDisplayName{Text=key}` returns localized text.
- Saving uses whitelists (`SaveLogic.lua:1`), so mod globals are not written into saves. This removes VoiceUnder's save-corruption hazard and its `SaveIgnores` bookkeeping.
- Audio is FMOD Studio. `PlaySound{Name=..., Id=objectId}` plays a game event positioned at an object. `Content/Audio/GUIDs.txt` lists 4,247 events. The engine keeps its FMOD core system pointer in the global `sgg::AudioManager::mFmodCoreSystemPtr`, so the mod reaches the game's FMOD by reading it and calling the C exports of the game's `libfmod.dylib` (`fmod.dll` on Windows, which exports the same functions), with no hooks (spike S10). The listener follows the camera, not the player.
- The engine's `OnKeyPressed` trigger only serves debug keys and is disabled in shipping builds. Mod hotkeys need native key capture.

## Overall shape

Three layers, each with a narrow interface to the next.

### 1. Native host (Rust)

There is one shared core crate plus a thin entry crate per platform, as in VoiceUnder. It provides capabilities and holds no game behavior. Its responsibilities:

- Get into the process: a dylib on Mac, a proxy DLL on Windows (`winmm.dll` in the game's `Ship` folder, forwarding every winmm export to the real DLL).
- Find engine addresses: the Mach-O symbol table on Mac, the PDB on Windows. A missing symbol disables one feature and is logged; it never crashes.
- Run a per-frame tick on the game's main thread. On Mac this replaces the implementation of `-[MetalKitApplication update]` through the Objective-C runtime, which changes no code pages.
- Gate every call into Lua. Native code enters Lua only from the tick, and only while `sIsParsingScripts` is 0, the frame rate is normal (the engine is not in its loading loop), and the state's `nCcalls` is 0. Each drop of `sIsParsingScripts` from 1 to 0 marks a fresh Lua environment.
- In each fresh environment, install the native bridge table `Hades2AccessNative` and, from Phase 1, the Lua host.
- Provide the bridge functions Lua calls:
  - speech: speak, stop, list backends, select a backend
  - input: key and button events for mod actions, swallowing game input while the mod owns navigation, synthesizing game input
  - persistence: settings and other files in the save directory
  - text: reading C++ menu text and focus, reading rendered text of a game text box as a fallback
  - audio: an engine for positioned cues
  - dev server plumbing
- Host the dev server socket.
- Reload itself in the running game (from Phase 1). The native host is two libraries. The injected loader is small and permanent: it holds everything that can only be set up once or must stay at a fixed address, which is the constructor, the dyld interpose entries, the Objective-C method replacements, the virtual-table entries, and the dev server socket. Each of those forwards through a table of function pointers into the core library, which holds all the behavior and is loaded with `dlopen` from a fresh copy (a new file name each time, since dyld caches by path). A reload asks the old core to shut down (stop its threads and release its FMOD sounds), swaps the table on the main thread between frames, closes the old core, and opens the new one. The loader changes rarely; when it does, the game must be relaunched.

The gate exists because calling into Lua while another engine thread is inside it corrupts the game; VoiceUnder's cloud-save crash on Hades 1 was exactly that. Calls from Lua into the bridge arrive on whichever thread runs Lua, which in normal play is the main thread.

### 2. Lua host (permanent, small)

This is the first Lua file the native side loads. It:

- Installs every wrap of a game function exactly once. Each wrap forwards to the current module's handler, so a reloaded module never stacks a second wrap.
- Owns the module loader. Hot reload means loading the module files into a fresh environment, calling the old module's `dispose`, then the new module's `load`, and counting generations. A reload whose files hash the same as last time is refused, as in wotr-access.
- Calls `module.tick(dt)` each frame inside `xpcall` with a traceback, so one bad frame is logged and never kills the loop.

### 3. Lua module (everything else, hot-reloadable)

The module holds all behavior: speech composition, screens, navigation, world model, scanner, teleport, cue logic, settings, and localization. Its `tick` is one explicit, ordered pipeline in the wotr-access style:

1. language poll
2. input
3. screen manager
4. status watchers
5. world model diff
6. cursor and audio systems
7. event flush, last

No feature starts its own game threads or timers unless the game's own API requires it.

## Speech

We follow wotr-access, adapted to Hades text.

- The one call-site API is `Speech.say(message, interrupt)`. It does not interrupt by default. It interrupts only for focus moves, so held arrow keys always read where you landed, and for immediate feedback to a key the player just pressed.
- A `Message` is raw text, a localized key with variables, or a join of parts. It resolves to text only at the output boundary, so a mid-session language change re-translates everything.
- `Text.clean` strips Hades markup at that boundary:
  - format switches are dropped inline, without inserting a space
  - keywords resolve to their localized words
  - icons become spoken names, or are dropped
  - control glyphs become the bound key or button
  - whitespace is collapsed

  VoiceUnder's `Compose.sanitize` and its icon-name generation are the starting point, re-checked against Hades II's token set in `recon/out/text_brace_codes.txt`.
- Native speech backends:
  - on both platforms, Prism picks the running screen reader (VoiceOver, NVDA, JAWS, and others)
  - fallbacks are the system voice (AVSpeech or NSSpeech on Mac, SAPI or OneCore on Windows), then a log-only sink
  - a global panic key resets speech to automatic selection

  VoiceUnder's Prism integration ports nearly unchanged.
- Repeats are suppressed by identity, not by text. The navigator speaks a landing once per change of focused identity. Values that change while focused are spoken on their own as "live" parts. If this works as in wotr-access, we do not need VoiceUnder's 60 ms native coalescer, which existed because Hades 1 fired several text events per focus change.
- Every spoken line is tapped into a ring buffer that the dev server exposes.

## UI: reading and owning navigation

This covers goals 1 and 2.

### Screen manager

We port wotr-access's model:

- Each screen is a Lua table with these fields:
  - `key`, `name`, and `layer`
  - `isActive()`
  - `build(b)`
  - the lifecycle hooks `onPush`, `onFocus`, `onPop`, and `onUpdate`
  - the actions it handles, such as back
  - its input categories
- One explicit registration list holds every screen.
- Each tick polls `isActive` for every registered screen under `pcall`, sorts the active ones by layer, diffs against the stack, and moves focus when the top screen changes.
- For Lua game screens, `isActive` reads the game's own `ActiveScreens` table. Polling survives events we miss; hooks are added only where timing matters.
- Mod-owned screens, such as the scanner menu or mod settings, use an open flag.

### Graph navigator

We port wotr-access's immediate-mode graph engine to pure Lua, with no game references, so it is unit-testable outside the game. It covers:

- tab stops and regions
- non-focusable context levels, announced once on entry
- expandable groups
- rows and columns
- "n of m" positions
- a typed announcement per node: label, role, value, state, tooltip, position
- path-diff composition: a full read on entry, then only the new levels and the leaf on each move
- live parts that are re-spoken when their value changes
- focus reconciliation when the game rebuilds a screen
- typeahead

A screen's `build` declares nodes from live game state each time it is rendered; nothing about the game is cached between renders.

### Two kinds of nodes

- Game-backed nodes stand for a real game component, such as a boon button or a shop slot. When the mod's focus lands on one, the mod moves the game's cursor there with `TeleportCursor`. This keeps the game's own hover presentation, sounds, and pricing in step. Activating the node runs the game's own pressed handler by the same path `HandleScreenInput` uses, so guards and sounds behave as in vanilla.
- Synthetic nodes exist only in the mod's graph: status lines, totals, descriptions the game shows but does not make selectable, and mod-inserted options. They are ordinary nodes, usually text, sometimes buttons that call mod code.

### Input ownership

While a mod screen owns navigation, the native layer swallows the game's menu-navigation input and gives it to the mod's input layer. Confirm, cancel, and the arrow and stick directions are then the mod's. Whether we can filter the game's input cleanly at the SDL event level, for both keyboard and gamepad, is spike S5.

### Generic fallback screen

Any Lua game screen with no bespoke screen class still gets a generic one. It builds nodes from the open screen's `Components`: pressable components become buttons in reading order (by Y, then X), and text boxes become text nodes. Every screen is therefore usable from day one, and bespoke classes are added where the generic reading falls short. This mirrors VoiceUnder's harvest fallback, but runs through the same navigator.

### C++ menus

The main menu, pause, settings, controls, and save screens come in two steps:

1. Follow the game's own focus. Native hooks report focus and label text, which is enough for goal 1.
2. Own the navigation. The native layer enumerates the menu's components so Lua can build a graph over them, which needs the component list and struct offsets.

On Mac, the preferred hook method is patching virtual tables, which are data, not code (see spike S6).

### Text sources, in order of preference

1. Compose from game data and localization keys: `GetDisplayName`, trait and boon data, keyword tables.
2. Data generated at first launch from the player's own text files, such as descriptions with no Lua getter. As in VoiceUnder, nothing derived from Supergiant content ships in the repo or the release.
3. As a last resort, the live rendered text of a game text box, read natively.

## World: scanner and teleport

This covers goal 3.

### World model

Each tick, `World.tick` diffs the game's live tables into stable proxy objects. The sources are `MapState.OfferedExitDoors`, `LootObjects`, `ActiveEnemies`, `MapState.ActiveObstacles`, NPC and consumable groups, shops and wells, and gathering points. A proxy has a name, a position, taxonomy categories, a describe function, and an interact function. Its identity is stable, so cues can attach to it.

### Taxonomy

One taxonomy table drives scanner categories, cue sounds, and settings. A first cut for Hades II:

- exits, with the reward behind each door
- rewards and loot
- NPCs
- shops, wells, and fountains
- gathering points: pickaxe, shovel, fishing, exorcism, and herbs and seeds
- consumables and pickups
- interactables and story points
- enemies
- hazards

### Scanner

Keys step through categories and items sorted by distance, rebuilt on every keypress. The selected item is the review target: describe it, teleport to it, or point a cue at it.

### Teleport

Teleport goes through one function that applies VoiceUnder's lessons:

- choose a safe landing spot near the target, not on top of it or inside a hazard
- defer the teleport off the frame on which the key was pressed, so a held interact key does not trigger the destination
- never treat a failed position read as the origin (0, 0)
- never query engine objects during a room transition
- respect game-state guards, such as doors the game is deliberately keeping closed

### Bearings

The camera is a fixed isometric view, so screen-up is north. One `Directions` module turns angles into words in the player's chosen style: compass, relative, or clock face.

## Audio cues

This covers goal 4. It is designed fresh for Hades II, not ported.

The mechanism is separate from cue design, so cue ideas can be tried and discarded without touching plumbing.

### Mechanism

- The listener is moved onto Melinoë. The engine places it at the camera (`mListenerLocation`, read in its inlined `AudioManager::SetListenerLocation`), which can lead or lag the player, so even game sounds are panned relative to the screen's center. The engine sets it through the imported C++ method `FMOD::Studio::System::setListenerAttributes`, which dyld interposing can catch to substitute the hero's position, keeping the engine's height above the play plane. Every sound, the game's and ours, then pans relative to the player. This is a mod setting.
- Simple positioned cues use the game's own `PlaySound` on an object id, with game events chosen from `GUIDs.txt`.
- Cues that need control the game does not give us (continuous loops, per-frame pitch and volume, synthesized tones, our own samples, rear filtering) go through a native audio engine on the game's FMOD system, reached through the engine's AudioManager global. Its sounds must follow the game's spatial vocabulary; S10 found that a plain core channel pans and fades by different rules from the game's events. VoiceUnder's FMOD path is the starting point, including its loudness normalization and distance curves.
- Cue systems are composable, toggleable "lenses" in the wotr-access overlay style. Each declares its scope, modes (off, while moving, continuous), and settings.
- One audio gate silences ambient cues in menus, dialogue, and cutscenes, and logs which condition is holding it.

### Candidate cue needs specific to Hades II

These are a list to design against with the player, not decisions:

- exits and their rewards
- reward locations in rooms with several rewards
- gathering points
- large open hub areas such as the Crossroads and the surface regions
- telegraphed area attacks and ground hazards
- the Cast circle and where enemies stand relative to it
- charge timing for Omega moves
- walls and obstacles during dashes and sprints. `HasLineOfSight` and `IsLocationBlocked` exist in Lua as collision oracles.

## Input

- Every mod action is registered in one file with a key, a localized label, a category, and default bindings for both keyboard and gamepad. All actions are rebindable, and the bindings persist.
- Categories decide which actions are live in the current context. The live set is the union of the active screens' categories, with shadowing, as in wotr-access.
- Raw keys and buttons come from the native layer. The game's own key trigger is not available in shipping builds.

## Settings, localization, logging, errors

- Settings are a tree of typed settings, persisted through native code as one flat file in the save directory. Unknown keys are preserved, and the tree is rendered generically as a mod screen.
- Mod text lives in per-language locale tables, with English always loaded as the fallback. No literal English is passed to `Speech.say`. Game text is passed through and never re-translated. English ships first; the structure allows the other 14 game languages later.
- One logger prefixes each line with its subsystem tag. Native code writes a log file next to the game's own `Hades II.log`.
- Errors are isolated at every external entry point with `xpcall` and a logged traceback: the tick, each screen hook, `isActive`, each wrap body, each event, each dispose step. Failures in sound and speech are swallowed. Wraps return to vanilla behavior when the mod is disabled or errors.

## Dev server

The dev server is the highest-leverage tool, so it comes up first. It lets Claude test the mod without a sighted person.

- The native side runs loopback-only HTTP on port 8790. Request threads queue jobs, and the tick runs them through the Lua gate with a timeout. It is compiled in only with the `devserver` cargo feature, which development deploys enable and player builds leave out. At run time it starts only when the marker file `devserver.enable` exists in the install directory, because Steam relaunches do not pass environment variables.
- `scripts/dev.sh` wraps the routes for the terminal.
- Routes, the first three working since spike S4:
  - `/health` and `/log` answer without touching Lua.
  - `/eval` runs a Lua chunk in the game and returns its prints and results, or the error with a traceback. Once the Lua host exists, it should run in the module environment, with the game's globals reachable.
  - `/reload` reloads any part of the mod in the running game: the Lua module, locale and data, and the native core library. Nothing short of a change to the native loader needs a relaunch (user requirement, 2026-10-02).
  - `/speech?since=N` returns the speech ring.
  - `/gui` dumps the current screen's graph as it would be announced, with the focused node marked.
  - `/input` fires a mod action, or synthesizes a game key or button.
  - `/module` reports the loaded module's and native core's identity and generation.
  - `/assets` refreshes locale and data.
  - Later, `/screenshot` and memory or symbol inspection routes from VoiceUnder.
- A run script launches the game with dev mode on and blocks until it exits, so a crash shows up as the background task ending.
- By default the game stops updating while unfocused. When the marker exists, the launcher passes `/RequireFocusToUpdate=false`, so the game keeps running while Claude drives it from the terminal.

## Testing

- The pure-Lua core has unit tests run with a stock Lua 5.2 outside the game: the graph engine, the announcer, `Message`, the text cleaner, the settings tree, and the taxonomy.
- Everything that touches the game is tested live through the dev server.
- We will not build VoiceUnder's large stubbed-engine suite up front. It was costly, and it could not run in CI because it needed generated game data.

## Repository layout

Parts marked "later" do not exist yet.

- `native/` holds the Rust workspace:
  - `core`, the shared crate, compiled for both platforms: log, paths, tick, the Lua gate and API, the native bridge, speech and library loading, input filtering and injection, menu focus reading, audio, and the dev server
  - `macos`, the Mac entry crate: the dylib constructor, the Objective-C method replacements (frame tick, keyboard), dyld interposing (gamepad), the virtual-table menu hook, and the Mach-O symbol reader
  - `windows`, the Windows entry crate (from spike W1): the proxy DLL, import-table hooks, the virtual-table menu hook, and PDB symbol resolution
  - first-launch data generation (later)
- `lua/host/` holds the permanent bootstrap and loader (later, Phase 1).
- `lua/core/` holds the pure-Lua libraries: graph, announcer, message, text, settings, input registry. It never references the game.
- `lua/mod/` holds the module:
  - `speech`, `screens/`, `world/`, `audio/`, `input/`, `settings/`, `dev/`
  - `wraps/`, with one file per group of game-function wraps, each documenting why it exists
- `locale/<lang>/` holds the mod's own strings.
- `assets/audio/` holds the mod's own sound files.
- `tests/` holds the Lua unit tests.
- `scripts/` holds development scripts:
  - `macos/deploy.sh` builds and installs into `~/Library/Application Support/Hades2Access/`
  - `macos/Hades2Access.app` is the launcher Steam's launch option points at
  - `macos/backup-saves.sh` backs up the save folder
  - `windows/deploy.sh` builds and installs `Ship\winmm.dll` and the `Hades2Access` folder beside `Ship`; `windows/backup-saves.sh` backs up the save folder
  - `dev.sh` talks to the dev server
  - `spikes/` holds the Lua that sets up and checks each spike, for repeating them on Windows
  - `fetch-reference.sh` recreates `reference/`

  Packaging scripts come later.
- `docs/` holds this file and later design notes. A user manual with a changelog comes once there is something to use.
- `recon/out/` holds reverse-engineering dumps (gitignored): the Mac binary's at the top, the Windows build's in `windows/`. They are regenerated from the game files, never committed.
- `reference/` holds other projects' code for study. It is gitignored.

## Roadmap

Proofs of concept come in stages, each gating the phase that needs it. Their questions, pass criteria, code locations, and results are tracked in `docs/spikes.md`.

- Stage A (spikes S1 to S5, Mac) gates Phase 1.
- Stage B (S6 to S8, Mac) gates Phase 2.
- Stage C (S9, Mac) gates Phase 3.
- Stage D (S10, Mac) gates Phase 4.
- Every Mac spike passed by 2026-10-02, and the Windows spikes (W0 to W8) the same day. They gated Phase 1 (user decision, 2026-10-02), so the foundation is built knowing both platforms. Windows work waited until then (user decision, 2026-10-01).

### Phase 1: foundation

- first, the dev server hardened so Claude can work without relaunches: `/eval` running anything in the game, and `/reload` reloading the Lua module, locale and data, and the native core (the loader and core split above)
- the native host with the bridge, speech, input, persistence, logging, and the dev server
- the Lua host and module loader with hot reload
- speech, `Message`, the text cleaner, locale, logger, settings tree, and input registry
- the unit test harness
- the repo's CLAUDE.md rules and an audit command

### Phase 2: UI core

- the graph navigator and screen manager
- the generic fallback screen
- reading focus in C++ menus
- the first bespoke screens: the main menu path into a run, and boon choice
- mod settings as a screen

### Phase 3: world

- the world model, taxonomy, and scanner
- the teleport function with its safety rules
- descriptions of rooms and objects

### Phase 4: audio cues

Designed together with the player, starting from the candidate list above.

### Windows port

Done before Phase 1: the W spikes in `docs/spikes.md` proved the Windows entry layer (`native/windows`: a proxy `winmm.dll`, PDB symbol resolution, import-table hooks for the tick, keyboard and gamepad, the menu hook, speech and audio) on a Windows PC. Development continues on the Mac (user decision, 2026-10-02). Native changes are linted for both targets on every commit; testing them in the game on Windows needs a Windows PC, which is not currently planned, so Windows-specific native code should change as little as possible.

### Phase 5: breadth

- bespoke screens for everything the generic screen reads poorly
- owned navigation for the C++ menus
- more languages
- installers for each platform and a user manual

## Decisions

- No Hell2Modding (user decision, 2026-10-01). The mod uses its own native host on both platforms and neither depends on Hell2Modding nor designs around coexisting with it. We would revisit this only if something proves impossible without it. The reasons:
  - Mac forces us to write the host anyway, and a second host on Windows would double the surface we maintain.
  - Hell2Modding blocks `package.loadlib` except for an allowlist, and its only speech path is Tolk. That rules out Prism and our own audio engine.
  - The dev server and hot reload stay identical on both platforms.

  The cost is tracking Windows game updates ourselves, which VoiceUnder already does through the PDB. Hell2Modding's source stays in `reference/` only as a record of Windows offsets and symbol names.

- Working name: Hades 2 Access (user decision, 2026-10-01). Identifiers: the Lua global is `Hades2Access`, native crates are prefixed `hades2access`, and the Mac library is `libhades2access.dylib`.
