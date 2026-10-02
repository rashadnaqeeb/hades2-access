# Proofs of concept (spikes)

Each spike answers one question with a pass test anyone can check. Results are recorded here, pass or fail, with the date and what was learned, so the architecture rests on recorded facts.

Ground rules:

- Native code from a spike that passes is the first version of the real thing, written in its final place under `native/`. It is not rebuilt later.
- Exploratory Lua is sent to the running game through the dev server (from S4 on). What it teaches goes into the real Lua code in its phase. The snippets that set up and check a spike are kept in `scripts/spikes/`, so the spike can be repeated on another platform or game version.
- Mac first: every Mac spike passed before any Windows work began (user decision, 2026-10-01; all Mac spikes passed 2026-10-02). The Windows spikes run on a real Windows PC. The Windows VM on the Mac is an ARM virtual machine without DirectX 12, so the game is unlikely to run there.

## Stage A: gates Phase 1 (foundation). Run in order.

### S1, getting in

- Question: does our Rust dylib load inside the game when it is started from Steam?
- Approach: inject with `DYLD_INSERT_LIBRARIES` through Steam's launch options, leaving the game files untouched. If Steam does not pass the variable through, fall back to VoiceUnder's launcher wrapper, which modifies the app bundle; ask the user before touching the bundle.
- Pass: a line in our own log file, written from inside the game process.
- Code: `native/macos` (entry), `native/core` (logger), `scripts/macos` (install and run).
- Result: passed 2026-10-01. The dylib's constructor runs on the main thread before the game starts, and the game reaches the title screen normally. Steam tracks the game's own process ID, because the launcher execs the game in place. Learned:
  - Steam on macOS does not accept `NAME=value %command%`. It runs the first word of the launch options as the program, so the attempt failed with "OS Error 260" (file not found). Instead, the launch option is our launcher app followed by `%command%`: `/Users/<you>/Documents/hades2/scripts/macos/Hades2Access.app %command%`. Steam passes the game's .app path and arguments to `Contents/MacOS/launch`, which adds the dylib to `DYLD_INSERT_LIBRARIES` and execs the game binary. No game file is modified.
  - Nothing the game loads may live under `~/Documents`. macOS privacy protection blocks the game from reading there, and dyld aborts the launch ("file system sandbox blocked open()"). `scripts/macos/deploy.sh` builds and copies everything to `~/Library/Application Support/Hades2Access/`. The launcher itself may stay in `~/Documents`.
  - Steam passes the game `/steampowered /VerboseScriptLogging=false /DebugKeysEnabled=false /UnsafeDebugKeysEnabled=false /LiveCreateTextures=false /CheckNonExistingTextures=false /DirectLoadShell=true /UseDevSaves=false`. The launcher could override these later, for example verbose script logging during development.
  - The launcher log is `hades2access-launcher.log`, and the in-game log is `hades2access.log`, both in the game's data directory.

### S2, a heartbeat

- Question: can we run code on the game's main thread every frame without patching game code?
- Approach: interpose `SDL_PollEvent`, which the engine imports from SDL2.
- Pass: a frame counter in the log, confirmed to be on the main thread.
- Code: `native/core` (tick), `native/macos/src/swizzle.rs`.
- Result: passed 2026-10-01, after a change of approach. Learned:
  - The SDL approach failed. The interposed `SDL_PollEvent` ran once, at 1.8 seconds, and never again. A `sample` of the running game showed why. On macOS the main loop runs inside `-[AppDelegate applicationDidFinishLaunching:]`, which calls `-[MetalKitApplication update]` (then `sgg::IrisApp::Update`) once per frame and pumps AppKit events itself. SDL is used only for gamepads (the game imports `SDL_GameControllerGetButton` and `GetAxis` and polls them), and keyboard input comes from AppKit, not SDL.
  - Replacing the implementation of `-[MetalKitApplication update]` through the Objective-C runtime works, from the dylib constructor. This edits the runtime's method table, which is data, so no code pages change.
  - The tick runs on the main thread. During loading the game calls `update` in a tight loop, about 42,000 times a second for the first several seconds. At the title screen the rate is the display's refresh rate, 120 a second on this Mac. Per-frame native work must stay cheap.
  - Other Objective-C methods are available for later spikes: `-[MetalKitApplication onFocusChanged:]` (S4, pausing when unfocused), and `ForgeMTLView` and `ForgeNSWindow` event and window methods (S7, keyboard input).

### S3, reaching Lua

- Question: can we find the live `lua_State`, run Lua in it, and notice each time the game rebuilds it? When have the game's scripts finished loading, so we can install ourselves?
- Approach: walk the Mach-O symbol table (VoiceUnder's reader) for `sgg::ScriptManager::LuaInterface`; call the exported Lua C API.
- Pass: a logged Lua result after each rebuild, from the title screen through loading a save.
- Code: `native/macos/src/symbols.rs` (symbol reader), `native/core/src/lua.rs` (Lua access).
- Result: passed 2026-10-01. Probes ran at the title screen and after each of two save loads, returning `Lua 5.2, game scripts loaded: true`, with `save loaded: true` after each load. Learned:
  - `sgg::ScriptManager::LuaInterface` (a local symbol, found by walking the Mach-O symbol table in `__LINKEDIT`) holds the `lua_State*`. The Lua C API is exported and found with `dlsym`.
  - The state lives at the same address for the whole session, and so does its `global_State`. The game's log says "Lua interface destroyed" at startup and on every save load, but the state is reset or recreated in place, so pointer comparison cannot detect a rebuild.
  - A save load runs in four steps:
    1. The main thread destroys or resets Lua.
    2. The loader thread (`LoadTaskScheduler`) re-runs every game script, with `sgg::ScriptManager::sIsParsingScripts` set to 1 for exactly this period.
    3. The loader thread deserializes the save into Lua (`ProgressManager::LoadLua`), while the main thread spins its fast loading loop.
    4. Normal frames resume.
  - Seen from the main-thread tick, Lua was busy (`nCcalls` at offset 70 non-zero) only while `sIsParsingScripts` was 1. It was never busy during normal frames, so in normal play the engine runs Lua on the main thread only.
  - At the start of each load, the main thread's frame rate drops to between 3 and 41 a second while it blocks. Then it jumps to 60,000 to 100,000 a second during the loading loop.
  - The safe gate for calling into Lua from the tick:
    - `sIsParsingScripts` is 0
    - the frame rate over the last quarter second is normal (below 1,000 a second)
    - `nCcalls` is 0

    A drop of `sIsParsingScripts` from 1 to 0 means a fresh Lua environment that needs our Lua installed again. A sentinel global, checked through the same gate, catches anything else.
  - The stack pointer (offset 56) is not a rebuild signal. It changes when the stack grows.
  - The observation code in `lua.rs` is reworked into this gate as part of S4.

### S4, the dev server

- Question: can Claude send Lua into the running game and read the result? Does the game keep running while its window is in the background?
- Pass: Lua evaluated from the terminal while the user is in the game.
- Code: `native/core/src/devserver.rs`, `native/core/src/lua.rs` (the gate and `eval`).
- Result: passed 2026-10-01. `curl -X POST --data '<lua>' http://127.0.0.1:8790/eval` returns the printed output and results, or the error with a traceback. `GET /health` and `GET /log` work without touching Lua. Learned:
  - The server runs only when `~/Library/Application Support/Hades2Access/devserver.enable` exists.
  - By default the game does not update while unfocused. It spins `update` at about 260,000 calls a second doing nothing, which the Lua gate cannot tell apart from loading, so eval was refused. The engine config option `RequireFocusToUpdate` controls this. Steam passes config options as `/Name=value` arguments, and the launcher adds `/RequireFocusToUpdate=false` only when the dev server marker exists. With it, the game runs at about 180 frames a second in the background and eval works.
  - First facts read live: `CurrentHubRoom.Name` is `Hub_PreRun` in the Crossroads. `CurrentRun.CurrentRoom` still names the last run's room (`F_Boss02`). The hero is `CurrentRun.Hero.ObjectId`, which is 40000. `GetLocation` returns a table. `GetLanguage({})` returns `en`. `GetMapName` does not exist in Hades II.

### S5, speech

- Question: can Lua inside the game speak through VoiceOver?
- Approach: Prism; a universal (x86_64 and arm64) `libprism.dylib` already exists on this machine.
- Pass: the user hears a line spoken on command from the dev server.
- Code: `native/core/src/speech.rs`, `native/core/src/bridge.rs`, and the Lua helpers in `native/core/src/lua.rs`.
- Result: passed 2026-10-01. Evaluating `Hades2AccessNative.speak("...", true)` in the game spoke the line through the user's screen reader. Learned:
  - Prism 0.18.2 (universal build) is loaded at run time from `~/Library/Application Support/Hades2Access/libprism.dylib`, on its own thread. It was ready 15 ms after the dylib loaded. Speech requested before it is ready is held, latest line wins. For now `libprism.dylib` is copied there by hand; `deploy.sh` does not yet install it.
  - Screen readers that ship their own Prism backend plugin are supported by putting the plugin, or a link to it, in the install directory's `prism-plugins` folder. Every `.dylib` there is registered before `prism_registry_acquire_best` picks the best running reader. Plugin backends rank above Prism's built-in ones.
  - The native table `Hades2AccessNative` (`speak(text, interrupt)`, `stop()`) is installed through the Lua gate. It went into the first Lua environment 2 seconds after launch, and back in automatically 0.7 seconds after a save load rebuilt Lua. A presence check through the gate runs about every 60 frames, plus immediately when the environment generation changes.
  - The Lua C API resolver is passed from the platform layer to `lua::init`, so the core decides which functions it needs.
- Rechecked 2026-10-02 after W3 moved every Prism call onto one dedicated `speech` thread (the game crashed when JAWS was called from the main thread after being set up on another): the user's screen reader came up ready 5 ms after the plugin was added, and main menu focus moves were spoken as before.

## Stage B: gates Phase 2 (UI). Any order after Stage A.

### S6, reading focus on Lua screens

- Question: does wrapping the game's central `OnMouseOver` handler (`UILogic.lua:1454`) report every focus move on in-game screens?
- Pass: moving through the boon choice and a shop speaks each item.
- Code: exploratory Lua through the dev server; findings shape `lua/mod/screens`.
- Result: passed 2026-10-01, on the boon choice and the inventory; no shop was reachable in the first room, and the inventory is the same kind of Lua screen. An extra handler registered with `OnMouseOver{ function(triggerArgs) ... end }` runs beside the game's own. It fired exactly once per focus move: down and back through all three boons twice, and eight moves around the inventory grid, including the automatic focus when each screen opened. The user heard all three boon names correctly. Learned:
  - The event carries `triggerArgs.triggeredById` and `triggerArgs.TriggeredByTable`, the component table the game attached with `AttachLua`. That table has `OnMouseOverFunctionName`, `OnPressedFunctionName`, `Screen`, `X`, `Y`, and screen-specific data.
  - The boon screen (`ActiveScreens.UpgradeChoice`): its buttons have `Data` (the trait table, so `Data.Name` gives the display name through `GetDisplayName`, and `Data.Rarity`), `Index`, `Type`, and `UpgradeName`. The screen holds `UpgradeButtons` plus fields for the description, stat lines, flavor and rarity text.
  - The inventory (`ActiveScreens.InventoryScreen`): its item buttons have `ResourceData` (`ResourceData.Name` gives the display name, and `GameState.Resources[name]` the count). Their `Name` is only the template, `ButtonInventoryItem`, which is what a generic reading wrongly spoke.
  - Each screen therefore needs a small adapter saying where its items keep their identity. A generic fallback can try the known fields (`Data`, `ResourceData`, and others to be found) before falling back to text boxes.
  - Dialogue (`ActiveScreens.Dialog`) fires no mouse-over events and needs its own handling.
  - Test setup through the dev server worked. Calling `thread(UseEscapeDoor, MapState.ActiveObstacles[420947], { StartingBiome = "F", DashTarget = 588632, AltarId = 589766 })` from the Crossroads starts an Underworld run as the door does. `CreateLoot({ Name = "ZeusUpgrade", SpawnPoint = CurrentRun.Hero.ObjectId, OffsetX = 60, DoesNotBlockExit = true })` drops a boon beside the player. `thread(OpenInventoryScreen, {})` opens the inventory. Functions that wait must run inside `thread`.
  - Starting a run makes the loader thread re-run every script (`sIsParsingScripts` goes to 1, then back to 0) without resetting the Lua environment: `Hades2AccessNative` survived it. So a generation bump does not always mean a fresh environment, and the Lua host's install must check for its own sentinel global, as the bridge does, not assume a reset.

### S7, owning input

- Question: can we see keyboard and gamepad input before the game, swallow only menu input, and synthesize game input? Does the game read the gamepad as SDL events or by polling button state?
- Pass: arrows stop moving the game's menu cursor but still reach us, and the game reacts to a synthesized confirm.
- Code: `native/core/src/input.rs` and `native/macos/src/input.rs`; dev routes under `/input`.
- Result: passed 2026-10-02, at the main menu, by ear: the menu's move sound told whether the game acted. The game's menus move with W, A, S and D, so those keys were used instead of arrows. A synthesized Return activated the highlighted menu option. Learned:
  - Keyboard: replacing `-[NSApplication nextEventMatchingMask:untilDate:inMode:dequeue:]` sees every key event before the game, including the system's auto-repeats and modifier changes. Dropping a dequeued event (by asking the original again) hides it from the game completely.
  - Synthesized keys: an `NSEvent` built with `keyEventWithType:...keyCode:` and returned from that method is acted on like a real key. A press whose down and up arrive in the same frame may be missed, so injected keys are held (100 ms by default) and repeated while held, as the system does (first repeat after 500 ms, then every 60 ms). Holding S for four seconds scrolled the menu for four seconds.
  - Gamepad: the engine polls SDL every frame from `sgg::App::Update` (`SDL_GameControllerGetButton` and `GetAxis`, after `SDL_GameControllerUpdate`); it does not use SDL events. Dyld interposing both functions sees every press and stick read, hides swallowed buttons (as released) and axes (as centered), and makes injected buttons read as held. Swallowing d-pad up and down (buttons 11 and 12) and the left stick (axes 0 and 1) silenced the menu; an injected d-pad down held for three seconds scrolled it.
  - The mod also sees the player's own Command, Control and Escape presses while the game is in front, such as when switching windows, so mod keys must ignore modifier combinations it does not use.
  - Testing with sound: the game's music drowns out the menu sounds. `MusicVolume = 0.0` in `GlobalSettingsmacOS.sjson`, written while the game is closed, silences it; `SetConfigOption` at runtime changes the stored value but not the playing volume.

### S8, the C++ menus

- Question: can we hook main-menu and pause-menu buttons and read their text?
- Approach: patch virtual tables first (data, not code). In the same spike, test whether inline code patching survives the hardened runtime, and if not, whether re-signing the game without it works. Inline patching needs an arm64 frida-gum devkit; the one in `~/Documents/frida-gum-devkit` is x86_64 only.
- Pass: focus moves on the main menu are logged with each button's label.
- Code: `native/macos/src/menus.rs` (the hook and field reads) and `native/core/src/menus.rs` (speaking focus and values).
- Result: passed 2026-10-02, at the main menu and in Options, by ear. Virtual-table patching was enough, so inline code patching was not tested; it stays untested until something needs it. Learned:
  - The C++ menus are `sgg::MenuScreen`s of `sgg::GUIComponent` subclasses. A highlight move calls the component's virtual `OnSelected(GUIComponent *previous)`, entry 22 of every component table. Replacing that entry in the tables of `GUIComponentButton`, `GUIComponentSlider`, `GUIComponentNumBox`, `GUIComponentDropdown`, `KeyMappingScreen::RemappableButtonComponent` and `GUIComponent` catches every move. The tables are in `__DATA_CONST`, read-only after loading but with a maximum protection that allows writing, so `mprotect` opens the page, the word is written, and the page is closed again. No code page changes. The game is plain arm64, so table pointers carry no pointer authentication.
  - Each component's `ToString` gave the field offsets: the data name at `GUIComponent + 0x90` (such as `PlayGameButton`), the button's text box at `GUIComponentButton + 0x580`, and the text box's text at `GUIComponentTextBox + 0x5a8`. Strings are `eastl::basic_string<char>`, 24 bytes with a short-string form flagged by the sign of the last byte. The text is already localized display text ("Play", "Options", "Quit").
  - Settings controls hold the config option they edit at `GUIComponent + 0x4a0` (`MiscSettingsScreen::UpdateButtonStates` reads it). The game's Lua function `GetConfigOptionValue({ Name = option })` gives its live value, so a control's state is read from the game, not from the screen: toggles are booleans and sliders numbers. Reading the value every few frames while the control is focused speaks changes made with left and right.
  - Found while testing, left for Phase 2: slider values are 0 to 1 and should be spoken as percentages; button text can contain markup such as `{!Icons.EasyModeIcon}`, which must go through the same text cleaning as Lua screens; sliders and number boxes have no text of their own, so their label must be found (likely a neighboring text box) instead of the option name; number boxes show named choices, not numbers; key-binding rows (`ControlButton`, a `RemappableButtonComponent`) need their own reading; one focus move named no component at all. Save slots (`ProfileButton`, option `Profile1`) carry the whole slot summary as one marked-up string, read as spoken garbage: `region: \n {#NameHighlightFormat}The CROSSROADS \break 30 ... kudos: \n {#NameHighlightFormat}55,567@Items/Resources/Alchemy/CosmeticsPointsPrestige_Text ...`. It needs the markup grammar (`\n`, `\break`, `{#Format}`, `@` icon paths) parsed into fields.

## Stage C: gates Phase 3 (world)

### S9, teleport

- Question: can we teleport the player beside a door or reward safely, with the game's own guards still applying?
- Pass: several teleports in ordinary rooms and in the hub land safely.
- Code: exploratory Lua through the dev server. Cheap; may run any time after S4.
- Result: passed 2026-10-02, in the Crossroads and the first two rooms of an Underworld run. Every teleport to a usable target landed beside it with that target active for interact: in the Crossroads, the Pitch-Black Stone, Skelly, Dora, the weapon shop, the mana fountain, the shrine, the gift rack, the incantation cauldron, the Zagreus statue and the run exit; in the run, a hex, a mana fountain, a resource reward, and three exit doors. The player then pressed interact to check, and the game acted as usual: the run exit started a run, the hex opened its choice, and a locked exit stayed locked until the reward was taken, then led on. Learned:
  - The oracle for "can the player use this from here" is the game's own use target. `OnActiveUseTarget{ function(triggerArgs) ... end }` gives `triggerArgs.triggeredById` (skip `AutoActivate`), and `OnActiveUseTargetLost` clears it; `SessionMapState.ActiveUseTarget` holds the same table. `GetUseTargetId({})` is the UI cursor's target, not the world's.
  - Landing: candidate spots at 80, 110 and 140 units from the target toward the player, then rings of 16 at 60 to 150 units, each tested by spawning an `InvisibleTarget` obstacle at the exact point with `LocationX` and `LocationY` and asking `IsLocationBlocked`, then destroying it. The hero is moved with `Teleport({ Id = hero, OffsetX = x, OffsetY = y })`, which takes absolute coordinates when no destination is given. Then the teleport waits 0.05 seconds and checks the active use target; if it is not the target, it tries the next spot, and if none works it returns the hero to the starting point. The first spot worked for every usable target.
  - A spot can be unblocked yet closer to a neighbor, which then becomes the use target (a chair beside the Ephyra bugs); the use-target check catches this, as VoiceUnder's ownership test did.
  - `IsUseable({ Id = id })` separates real targets from scenery that still carries `UseText`: 39 of the Crossroads' 52 obstacles with `UseText` are not usable, among them the idle shades, chairs, training dummies, the Ephyra bugs, and the Hypnos statue, which is not set up yet. The scanner must filter with it.
  - Finding things: `MapState.ActiveObstacles` with `IsUseable` found every target, including doors, the hex (`SpellDrop`), and resource rewards (`MetaCardPointsCommonDrop`); `LootObjects` and the `Loot` and `ConsumableItems` groups were empty in these rooms. `MapState.OfferedExitDoors` lists the exits; a door's `ReadyToUse` turns true when it unlocks, its `UseText` does not change, and `door.Room.ChosenRewardType` names the reward behind it. NPCs are in `ActiveEnemies`.
  - Globals and event listeners added through the dev server survived starting a run.
  - Not tested here, because the dev server is not a key press: deferring the teleport off the frame of the key press, and hazard floors (the first rooms have none). Both are part of Phase 3.

## Stage D: gates Phase 4 (audio)

### S10, our own sound

- Question: can we reach the game's FMOD Studio system and play our own positioned sound? How far do the game's own positioned `PlaySound` events go without it?
- Pass: the user hears a sound move as the player walks past it.
- Code: `native/core/src/audio.rs` (the chime and the FMOD calls), `Hades2AccessNative.play_chime(x, y)` in `native/core/src/bridge.rs`, and the system lookup in `native/macos/src/lib.rs`.
- Result: passed 2026-10-02, in the second room of a run, by ear, in two parts. Learned:
  - The game's own positioned sounds: `PlaySound({ Name = event, Id = objectId })` plays an FMOD Studio event attached to a world object, panned and attenuated by the game. A coin sound (`/SFX/GoldCoinRewardDrop`) repeated on an exit door every 1.5 seconds moved correctly as the player walked past. This alone can make beacons out of game sounds.
  - `PlaySound` returns a sound id when it starts an event and 0 when it does not. A returned id is not proof of sound: `/SFX/Player Sounds/ZeusDropLoop` returned an id but was silent, because its sample data is only loaded where Zeus loot can appear. Several other loops (`/SFX/BatGroupLoop`, `/Leftovers/SFX/MagicBarrierLoop`, `/Leftovers/SFX/FireAmbientLoopMATCH`) returned 0. A cue built on game sounds must use events that are loaded everywhere it plays.
  - The mod's own sounds: the engine keeps its FMOD core system in `sgg::AudioManager::mFmodCoreSystemPtr` (local symbol, found by name). The C exports of the game's `libfmod.dylib` (`FMOD_System_CreateSound`, `FMOD_System_PlaySound`, `FMOD_Channel_Set3DAttributes`, `FMOD_Channel_Set3DMinMaxDistance`, `FMOD_Channel_SetPaused`) work on it from the main thread. A chime synthesized in memory as a WAV file image (`FMOD_OPENMEMORY | FMOD_CREATESAMPLE | FMOD_3D`, `FMOD_CREATESOUNDEXINFO` size 224) played at a door's world position and panned as the player walked past.
  - Coordinates: the engine's listener update (inlined `AudioManager::SetListenerLocation`, calling `Studio::System::setListenerAttributes`) puts the listener at (x, height, -y) for world (x, y), as Hades 1 did, so a sound at (x, 0, -y) is heard at world (x, y).
  - The listener is the camera, not the player. `sgg::AudioManager::mListenerLocation` holds the camera's world position, and the listener sits 500 units above the play plane (the float at `sgg::AudioData::Data + 0x10`); `Hades2AccessNative.listener()` returns both. Sampled every half second while the player moved in `F_Combat19`, the listener was 105 units right of the hero while the camera was held (likely clamped near the room's edge), then 14 to 31 units away while it followed. So the game's own sounds pan relative to the screen's center. Phase 4 moves the listener onto the hero (see the audio section of `docs/architecture.md`).
  - Not yet matched: played alternately with the coin sound at the same door, the chime pans and fades by different rules from the game's sounds. Ours is a core channel with FMOD's default inverse rolloff (minimum 250, maximum 4000 units) on the master channel group; the game's are Studio events with their own panner and attenuation curves, on its buses (so the game's volume settings also do not apply to ours). Phase 4 must make mod sounds follow the game's spatial vocabulary, most likely by playing them through a Studio event (a programmer sound, as VoiceUnder did) or by measuring the game's curves and copying them.

## Windows: the same questions on Windows

The Mac spikes are done. Each Windows spike answers the matching Mac question for the Windows build, reusing what the Mac taught: read the Mac spike's result first, then check only what differs. The Lua-side findings (S6, S9, and the Lua half of S10) should hold unchanged, because the game's scripts are the same on both platforms; their spikes are short confirmations using `scripts/spikes/`. Record each result here and each new Windows fact in `CLAUDE.md` and `docs/architecture.md`.

### How the Windows spikes are run (user decision, 2026-10-02)

W1 to W8 are tested together in two sittings rather than one at a time, so the player relaunches as little as possible.

- Before the first sitting, write all the Windows native code: the proxy DLL (W1), the tick and Lua (W2), speech (W3), input (W5), the menu hook (W6), and audio (W8). The Lua-side spikes (W4, W7) need no new code.
- Every native piece can be turned off on its own, so one crash cannot block the rest: each checks for a file `disable-<piece>` in the install directory (`disable-tick`, `disable-input`, `disable-menus`, `disable-audio`, `disable-speech`) and logs a line before and after it installs. After a crash, the last log line names the piece; turn it off, relaunch, and carry on with the others while it is fixed.
- Sitting 1, at the main menu, no save needed: W1 (the log appears and the game plays), W2 (the tick runs and `/eval` answers at the menu), W3 (speech through NVDA), W5 (keyboard and gamepad: seeing, swallowing, pressing, and a synthesized Return), W6 (the main menu and Options).
- Sitting 2, with the player's save loaded, in one run: the rest of W2 (the bridge is reinstalled after the save loads), then `start-run.lua`; the first room's reward covers W4 (reading the boon choice) and W7 (teleporting to it); teleporting to the exit doors completes W7; then `beacon.lua` on a door for W8.
- Later, not blocking: W3 with NVDA and with Windows' built-in voice, which each need a relaunch because Prism chooses the screen reader at startup.
- Narrowed during sitting 2 (user decision, 2026-10-02): this Windows PC is used only to prove the Windows-specific native pieces, once, and development continues on the Mac. W4 and W7, which run only the game's own Lua, the same on both platforms, were skipped, and W8 was tested in the run room the save was in, without `beacon.lua`.
- Back up the player's save once before sitting 2, and record where in `CLAUDE.md`.

### W0, inspection

- Question: what does the Windows build give us? Read-only; the game need not run.
- Pass: the questions below answered and recorded.
- Result: passed 2026-10-02, on the Steam install in the Windows 11 ARM VM (build 25481925, version 143476, the same as the Mac build), with LLVM's `llvm-readobj` and `llvm-pdbutil` run in the VM. Dumps are in `recon/out/windows/` (gitignored). The game cannot run in that VM: its log ends with "No available D3D12 adapter found" on the Parallels display adapter. Learned:
  - Steam's public branch launches `Ship\Hades2.exe` with `/c ../ /steampowered ...`; the `Release` and `Debug` folders are for the nightly and localization branches. `Hades2.exe` is x64 MSVC, linked 2026-09-23.
  - `Ship\Hades2.pdb` ships beside it and matches it (GUID {0D00D05B-E796-4B16-B44C-A131535CACAB}, age 1). Every engine name the Mac build uses is a public symbol in it: `?LuaInterface@ScriptManager@sgg@@2ULua@@A`, `?sIsParsingScripts@ScriptManager@sgg@@0IC`, `?Update@App@sgg@@AEAAXM@Z`, the virtual tables `??_7GUIComponent@sgg@@6B@`, `??_7GUIComponentButton@sgg@@6B@`, `Slider`, `NumBox`, `Dropdown` and `??_7RemappableButtonComponent@KeyMappingScreen@sgg@@6B@`, the `OnSelected` and `ToString` methods, `?mFmodCoreSystemPtr@AudioManager@sgg@@3PEAVSystem@FMOD@@EA`, `?mListenerLocation@AudioManager@sgg@@3VVector2@Vectormath@@A`, and `?Data@AudioData@sgg@@2UAudioDataDef@2@A`. Addresses are given as section and offset, so the section table turns them into addresses. `sgg::IrisApp::Update` has no symbol.
  - `AudioManager::SetListenerLocation` is a real function on Windows (inlined on Mac): one place to move the listener onto the hero.
  - Lua is linked into `Hades2.exe` statically, as on Mac, but its C API is not exported: `luaL_loadbufferx`, `lua_pcallk` and the rest are PDB public symbols only. The shipped `lua52.dll` exports the API but the game does not import it; it belongs to the `F10.exe` tool. Native code must take Lua's addresses from the PDB, never from `lua52.dll`.
  - Imports: `d3d12.dll`, `dxgi.dll`, `fmod.dll`, `fmodstudio.dll`, `SDL2.dll`, `steam_api64.dll` and EOS (both delay-loaded), and system DLLs. Proxy candidates beside the executable: `d3d12.dll` (Hell2Modding's choice), `dxgi.dll`, or a small system DLL the game imports such as `WINMM.dll` (only `timeBeginPeriod`, `timeEndPeriod`, `timeGetTime` and `timeGetDevCaps` are used). The choice is W1's.
  - Keyboard arrives as window messages: the game pumps with `PeekMessageA`, `TranslateMessage` and `DispatchMessageA`, subclasses with `SetWindowLongPtrA` and `CallWindowProcA`, and reads `GetKeyState`. No raw input and no XInput. Replacing the `PeekMessageA` import is the counterpart of the Mac's `nextEventMatchingMask` replacement: drop the mod's keys and hand out injected messages there.
  - Gamepads: the same SDL polling as on Mac (`SDL_GameControllerUpdate`, `SDL_GameControllerGetButton`, `SDL_GameControllerGetAxis`, SDL 2.32.6), imported from `SDL2.dll`, so replacing those import entries matches the Mac's dyld interposing.
  - `fmod.dll` exports the C functions `native/core/src/audio.rs` uses: `FMOD_System_CreateSound`, `FMOD_System_PlaySound`, `FMOD_Channel_Set3DAttributes`, `FMOD_Channel_Set3DMinMaxDistance`, `FMOD_Channel_SetPaused`.
  - Saves, the game log and settings are in `%USERPROFILE%\Saved Games\Hades II` (`Profile1.sav`, `Hades II.log`); the settings file is `GlobalSettingsWin.sjson`.

### W1, getting in (S1)

- Question: does a DLL of ours load into the game launched normally from Steam, and write a log?
- Approach: a proxy for one of the DLLs W0 lists, forwarding every export to the real one, in a new `native/windows` crate beside `native/macos`. Decide the install directory (likely the game's `Ship` folder for the proxy, with the rest of the mod's files in a folder beside it) and fill in `mod_install_dir` in `native/core/src/paths.rs`.
- Pass: `hades2access.log` appears with the process id and executable path, and the game plays normally.
- Code: `native/windows` (`lib.rs` entry, `pe.rs` import table, `build.rs` and `winmm.exports` forwarding), `scripts/windows/deploy.sh`.
- Decisions (2026-10-02, before testing):
  - The proxy is `winmm.dll`. It is not one of Windows' KnownDLLs, the game imports only four timer functions from it, and it has nothing to do with graphics, so a mistake cannot disturb Direct3D. All 180 named exports of the real DLL are forwarded to it by full path (`C:\Windows\System32\winmm.<name>`), so the game, SDL and FMOD keep the system's functions. The path is the build machine's; an installer needs a runtime answer. MSVC's `link.exe` refuses forwarders given on the command line (LNK2001 for each name), so Windows builds link with `rust-lld`, which makes them.
  - `DllMain` runs on the main thread, before the game's code, inside the loader lock. It records the main thread and replaces import table entries, which loads nothing; everything that loads files or libraries (Prism, the PDB, fmod lookups, the dev server) runs on an `init` thread afterwards.
  - Install directory: `Hades2Access` in the game folder, beside `Ship` (`paths::mod_install_dir`, from the executable's path).
  - Each piece checks its `disable-<piece>` file and logs before and after installing.
  - Found during W1's preparation: the updated `Hades2.exe` has a `.bind` section, Steam's DRM wrapper. Its code disassembles normally on disk. Whether the wrapper disturbs the import table hooks is for sitting 1 to show.
- Result: passed 2026-10-02 (build 25481925), after fixes found on the first launch. The log appeared with the process id and executable path, and the game played normally through the main menu, Options, a save load and a run room. Learned:
  - Steam's DRM wrapper did not disturb the import table hooks.
  - The game's crash reporter, `Ship\crashpad_handler.exe`, imports WINMM.dll too and loaded our DLL when the game crashed. It truncated our log, started speech and tried to open the dev server port. The DLL now does nothing but forward in any process other than `Hades2.exe`.

### W2, a heartbeat, Lua and the dev server (S2, S3, S4)

- Question: is there a once-per-frame call on the main thread to tick from, can we reach the live `lua_State` through the gate, and does the dev server work?
- Approach: as on Mac, prefer a light hook: replacing an imported function the engine calls every frame (an import table entry, the Windows counterpart of dyld interposing; `SDL_GameControllerUpdate` and `PeekMessageA` are candidates, called from or around `sgg::App::Update`), then a virtual-table entry. Lua's C API addresses come from the PDB (W0). Record the main thread's id at the first tick so `log::is_main_thread` works. The gate, bridge and dev server in `native/core` should then work as they are.
- Pass: the tick runs once per frame on the main thread; `scripts/dev.sh eval 'return CurrentRun ~= nil'` answers in the game and after loading a save; the native bridge table is reinstalled in each fresh Lua environment.
- Code: `native/windows/src/messages.rs` (tick), `symbols.rs` (PDB), `cmdline.rs` (background updating).
- Decisions (2026-10-02, before testing):
  - The tick is the main thread's `PeekMessageA` call (with `PM_REMOVE`) that finds the queue empty, which ends the frame's message pump. To check it is once per frame, the log reports, every 10 seconds for two minutes and then every minute, the rates of empty pumps, all `PeekMessageA` calls, and `SDL_GameControllerUpdate` calls.
  - Symbols come from `Ship\Hades2.pdb` with the `pdb` crate, used only if its GUID and age match the executable's CodeView record. The Lua C API is found under its plain C names (`lua_pcallk`, `luaL_loadbufferx`).
  - When the dev server marker exists, the game is given `/RequireFocusToUpdate=false`, so no Steam launch option is needed.
- Result: passed 2026-10-02. The first tick came 3.3 seconds after loading, on the main thread, and `Hades2AccessNative` was installed in the first Lua environment. Empty pumps ran at 676 a second while the game started, then a steady 60 at the menu (one per frame, matching the display), and `PeekMessageA` calls barely more. `SDL_GameControllerUpdate` was never called, even with a gamepad connected, so it could not have been the tick. With the game in the background, `scripts/dev.sh eval` answered at the menu. Loading the save was seen as a new Lua environment (generation 1), the bridge was installed again in it at once, and eval then read the run (`F_Combat19`). Learned:
  - The game logs every argument it parsed (`OptionSet.cpp`) in `Hades II.log`. Hooking `GetCommandLineA` to add `/RequireFocusToUpdate=false` did nothing, and the game froze in the background: the engine reads the C runtime's `argc` and `argv`, which its startup code fetches with `__p___argc` and `__p___argv`. Those imports now return the real arguments plus ours (`cmdline.rs`).

### W3, speech (S5)

- Question: does Prism on Windows speak through the running screen reader?
- Approach: `prism.dll` in the install directory; `native/core/src/speech.rs` already loads it through `native/core/src/dylib.rs`.
- Pass: the mod speaks through NVDA, and through JAWS or SAPI when NVDA is not running.
- Result: passed 2026-10-02 with JAWS, after a fix. Prism 0.18.1 (from another project; its C API matches what `speech.rs` calls, including error 15 for already initialized) is in the install directory. Every main menu and Options focus move was spoken. NVDA and Windows' built-in voice were not tried.
  - First launch, 2026-10-02: failed. Prism picked JAWS, but the game crashed inside `prism_backend_output` when the menu hook first spoke ("Play"). The backend was set up on Prism's loading thread and called from the game's main thread; the JAWS backend (a COM interface) must be called from the thread that set it up. Fixed by making one speech thread load Prism and make every call, with callers queueing lines (`core/src/speech.rs`). This also changes the Mac, where output used to run on the main thread; recheck S5 there.

### W4, reading focus on Lua screens (S6)

- Question: does S6's `OnMouseOver` listener behave the same on Windows?
- Approach: `scripts/spikes/focus-listener.lua`, `start-run.lua`, `spawn-boon.lua` and `open-inventory.lua`.
- Pass: boon names and inventory items are spoken as the player moves through them.
- Result: skipped (user decision, 2026-10-02): it runs only the game's Lua, which is the same on both platforms, so it tests nothing Windows-specific.

### W5, owning input (S7)

- Question: can we see the keyboard and gamepad before the game, hide what the mod uses, and press keys and buttons for the game?
- Approach: keyboard through the `PeekMessageA` import entry (W0): report `WM_KEYDOWN`, `WM_KEYUP` and `WM_CHAR` messages, drop swallowed ones, and return injected ones. Gamepads through the import entries for `SDL_GameControllerGetButton` and `GetAxis`, as on Mac. `native/core/src/input.rs` already holds the platform-independent part.
- Pass: as S7: presses reach the mod's log, swallowed keys and buttons do not move the menu, and injected keys (including a held key with repeats) and buttons move it and confirm.
- Code: `native/windows/src/input.rs` and the pump in `messages.rs`.
- Decisions (2026-10-02, before testing): key codes are Windows virtual keys (`VK_*`). Injected keys are returned from `PeekMessageA` as `WM_KEYDOWN` and `WM_KEYUP` messages addressed to the game window (learned from real key messages, or else the main thread's first visible window), with a real scan code and the repeat and release bits. Because the game also imports `GetKeyState`, that import is replaced too: injected held keys read as down, swallowed keys as up, and each key the game polls is logged once, to learn whether it polls keys as well as taking messages. `core::input::key_held_override` answers it.
- Result: passed 2026-10-02, at the main menu and Options, by ear and in the input record. Learned:
  - Keyboard: every key press reached the mod as messages. The game never called `GetKeyState` during the tests, so it takes keys only as messages. Injected S and W each moved the menu once, a held S (3 seconds) repeated like a real key (22 moves), and an injected Return on Options opened it. With S and W swallowed, the player's own presses were recorded as swallowed and moved nothing.
  - Injected keys only act while the game window is active: sent with the game in the background, they reached the pump but the menu ignored them. A player always has the game in front, so this matters only for testing from the terminal.
  - Gamepad: d-pad up and down arrived as buttons 11 and 12, as on Mac. With buttons 11 and 12 and axes 0 and 1 swallowed, the player's d-pad and stick moved nothing, and an injected d-pad down held for 3 seconds scrolled the menu 7 times. The game reads buttons without calling `SDL_GameControllerUpdate`.

### W6, the C++ menus (S8)

- Question: does replacing `OnSelected` in the component classes' virtual tables catch every highlight move on Windows, and what are the Windows field offsets?
- Approach: the table addresses from the PDB, the entry index found by matching the implementation addresses as on Mac, and the field offsets read from the Windows `ToString` methods. Virtual tables are in read-only data; `VirtualProtect` opens the page for the write.
- Pass: main menu buttons and settings controls are spoken with their values, as on Mac.
- Code: `native/windows/src/menus.rs`.
- Result: passed 2026-10-02. The hook went into all six tables at entry 22, the Mac's index too. The main menu buttons were spoken with their text (`PlayGameButton` "Play", `SettingsButton` "Options", `WebsiteButton` "Website", `ExitButton` "Quit"), and Options read the same way as on Mac, with the same gaps S8 lists for Phase 2 (sliders name only their option, such as `MusicVolume`).
- Found before testing (2026-10-02, build 25481925): the PDB names the same six tables and four `OnSelected` implementations as the Mac. The field offsets are the Mac's: `GUIComponent::ToString` takes the data name at + 0x90, `MiscSettingsScreen::UpdateButtonStates` reads + 0x4a0, and Hell2Modding's `tolk.hpp` records the button's text box at + 0x580 and the text at + 0x5a8. MSVC table symbols point at the first entry, with no offset-to-top before it.

### W7, teleport (S9)

- Question: does S9's teleport hold on Windows?
- Approach: `scripts/spikes/teleport.lua` and `usable.lua`.
- Pass: teleports in the Crossroads and a run land with the target active for interact.
- Result: skipped (user decision, 2026-10-02), as W4.

### W8, our own sound (S10)

- Question: can we reach the game's FMOD core system on Windows and play the chime positioned in the world?
- Approach: the core system pointer from the PDB global, the C exports of the game's `fmod.dll`; `native/core/src/audio.rs` should work as it is. Check the listener with `scripts/spikes/listener.lua`.
- Pass: the chime pans as the player walks past it, and `scripts/spikes/beacon.lua` plays the game's coin sound and the chime at the same object.
- Found before testing (2026-10-02, build 25481925): `AudioManager::SetListenerLocation` stores the listener at `mListenerLocation` and reads its height from `AudioData::Data + 0x10`, as on Mac; it then calls FMOD Studio's `setListenerAttributes` with (x, height, -y). The FMOD exports are looked up in the game's own `Ship\fmod.dll`.
- Result: passed 2026-10-02, in `F_Combat19`, by ear. The FMOD exports resolved from `Ship\fmod.dll`, the chime was created (exinfo size 224, as on Mac), and four chimes played 700 units to the hero's left and right in turn were heard alternating sides. `Hades2AccessNative.listener()` read the hero's position and a height of 500, as on Mac. Not repeated here, because they are not Windows-specific: walking past a sound, and comparing with the game's own sounds through `beacon.lua`.
