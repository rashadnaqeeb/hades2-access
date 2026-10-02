# Proofs of concept (spikes)

Each spike answers one question with a pass test anyone can check. Results are recorded here, pass or fail, with the date and what was learned, so the architecture rests on recorded facts.

Ground rules:

- Native code from a spike that passes is the first version of the real thing, written in its final place under `native/`. It is not rebuilt later.
- Exploratory Lua is sent to the running game through the dev server (from S4 on) and is not committed. What it teaches goes into the real Lua code in its phase.
- Mac first. Windows work of any kind, including read-only inspection and any use of the Windows VM, waits until every Mac spike has passed (user decision, 2026-10-01).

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

## Windows: only after every Mac spike passes

- W0: read-only inspection of the Windows build: whether it ships `Hades2.pdb`, which imported DLL to proxy, whether input goes through SDL.
- W1: our DLL loads in the game.
- W2: reach Lua and run the tick.
- W3: speech through NVDA.
