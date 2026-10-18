# Devlog

Dated history, newest last. Durable facts, rules and traps are in `CLAUDE.md`; this file keeps how we got there, including every spike's question, pass test and result. Append; do not rewrite old entries except to mark them superseded. The one exception is the list of live announcements to add, just below: a living list, an item leaving it when a dated entry records it done.

## Live announcements to add

Things the game shows as they happen, outside any screen the cursor is on, that the mod should speak as they happen: each needs a wrap after (or before) the game function that shows it, reading live game state.

- Voice lines outside conversations, such as Melinoë's "see you" after one. They are subtitled through `PlaySpeech` with `UseSubtitles` (`PlayVoiceLines`, `AudioLogic.lua`), not the Dialog screen; speak them only with the game's Subtitles option on, as conversations do. Song lyrics have their own option (`MusicSubtitles`).
- Saving: the game shows a saving symbol whenever it saves (`RequestSave` in `RunLogic.lua`, calling the engine's `SaveCheckpoint`); the save slot screen tells players to watch for it.
- The end of a fight: the room cleared, and the reward that appears.
- Enemies arriving.

## 2026-10-01

- Project laid out. Decisions: no Hell2Modding, our own native host on both platforms (reasons in `CLAUDE.md`); working name Hades 2 Access; Mac first, with no Windows work until every Mac spike passed.
- Spikes were run as proofs of concept, each answering one question with a pass test anyone can check. Native code from a passing spike is the first version of the real thing, in its final place under `native/`. Exploratory Lua went through the dev server; the setups are kept in `scripts/spikes/`.

### S1, getting in: passed

- Question: does our Rust dylib load inside the game started from Steam? Pass: a line in our log from inside the game process.
- `NAME=value %command%` in Steam's launch options failed with "OS Error 260": Steam runs the first word as the program. The launch option became our launcher app plus `%command%`; `Contents/MacOS/launch` adds the dylib to `DYLD_INSERT_LIBRARIES` and execs the game. The constructor runs on the main thread before the game starts, and the game reaches the title normally.
- dyld aborted the launch while the dylib was under `~/Documents` ("file system sandbox blocked open()"); `scripts/macos/deploy.sh` now installs to `~/Library/Application Support/Hades2Access/`.
- Steam passes `/steampowered /VerboseScriptLogging=false /DebugKeysEnabled=false /UnsafeDebugKeysEnabled=false /LiveCreateTextures=false /CheckNonExistingTextures=false /DirectLoadShell=true /UseDevSaves=false`; the launcher could override these, such as verbose script logging during development.

### S2, a heartbeat: passed

- Question: can we run code on the main thread every frame without patching game code? Pass: a frame counter in the log, on the main thread.
- Interposing `SDL_PollEvent` failed: it ran once, at 1.8 seconds. A `sample` of the running game showed the AppKit loop inside `-[AppDelegate applicationDidFinishLaunching:]` calling `-[MetalKitApplication update]` (then `sgg::IrisApp::Update`) each frame; SDL serves only gamepads.
- Replacing `-[MetalKitApplication update]` through the Objective-C runtime from the constructor works and changes no code pages. During loading it runs about 42,000 times a second for several seconds; at the title, 120 a second (the display's rate).
- Other methods noted for later: `-[MetalKitApplication onFocusChanged:]`, and `ForgeMTLView` and `ForgeNSWindow` event and window methods.

### S3, reaching Lua: passed

- Question: can we find the live `lua_State`, run Lua in it, and notice each rebuild? Pass: a logged Lua result after each rebuild from the title through loading a save.
- Probes at the title and after two save loads returned `Lua 5.2, game scripts loaded: true`, with `save loaded: true` after each load.
- The four-step save load was mapped (see `CLAUDE.md`). At the start of a load the main thread's frame rate dropped to 3 to 41 a second while it blocked, then jumped to 60,000 to 100,000 a second during the loading loop. That gave the gate's three conditions.

### S4, the dev server: passed

- Question: can Claude send Lua into the running game and read the result, with the window in the background? Pass: Lua evaluated from the terminal while the user is in the game.
- Unfocused, the game spun `update` at about 260,000 calls a second doing nothing, which the gate cannot tell from loading. The launcher now adds `/RequireFocusToUpdate=false` when the dev server marker exists; the game then ran at about 180 frames a second in the background and eval worked.
- First facts read live: `CurrentHubRoom.Name` `Hub_PreRun`, `CurrentRun.CurrentRoom` still `F_Boss02`, hero id 40000, `GetLocation` returns a table, `GetLanguage({})` returns `en`, `GetMapName` does not exist.

### S5, speech: passed

- Question: can Lua inside the game speak through VoiceOver? Pass: the user hears a line spoken on command.
- `Hades2AccessNative.speak("...", true)` spoke through the user's screen reader. Prism 0.18.2 (universal) was ready 15 ms after the dylib loaded. The bridge table went into the first Lua environment 2 seconds after launch, and back 0.7 seconds after a save load rebuilt Lua. Readers with their own Prism plugin are supported through the `prism-plugins` folder.

### S6, reading focus on Lua screens: passed

- Question: does wrapping the central `OnMouseOver` handler report every focus move? Pass: moving through the boon choice and a shop speaks each item.
- Passed on the boon choice and the inventory (no shop was reachable in the first room). An extra `OnMouseOver` handler fired exactly once per move: down and back through three boons twice, eight moves around the inventory grid, and the automatic focus on opening. The user heard all three boon names.
- The generic reading spoke the inventory's template name `ButtonInventoryItem`: each screen needs an adapter saying where its items keep their identity.
- Test setups that worked: `thread(UseEscapeDoor, MapState.ActiveObstacles[420947], { StartingBiome = "F", DashTarget = 588632, AltarId = 589766 })` starts an Underworld run from the Crossroads; `CreateLoot({ Name = "ZeusUpgrade", SpawnPoint = CurrentRun.Hero.ObjectId, OffsetX = 60, DoesNotBlockExit = true })` drops a boon; `thread(OpenInventoryScreen, {})` opens the inventory.
- Starting a run re-ran every script without resetting the environment: `Hades2AccessNative` survived. So a generation bump does not always mean a fresh environment.
- Decision: testing uses the user's own save in slot 1; a copy in another slot did not work out. Backed up once.

## 2026-10-02

### S7, owning input: passed

- Question: can we see keyboard and gamepad input before the game, swallow only menu input, and synthesize game input? Pass: the game's menu stops moving for swallowed keys, and reacts to a synthesized confirm.
- Tested at the main menu by ear, with the menu's move sound as the signal. The menus move with W, A, S and D, so those were used. A synthesized Return activated the highlighted option; holding S for four seconds scrolled for four seconds.
- Keyboard through the `nextEventMatchingMask` replacement; dropping a dequeued event (asking the original again) hides it completely. Synthesized `NSEvent`s from `keyEventWithType:...keyCode:` are acted on like real keys, held 100 ms and repeated (first repeat at 500 ms, then every 60 ms) because a down and up in one frame may be missed.
- Gamepad through dyld interposing `SDL_GameControllerGetButton` and `GetAxis`: swallowed buttons read as released and axes as centered; injected buttons read as held. Swallowing buttons 11 and 12 and axes 0 and 1 silenced the menu; an injected d-pad down held three seconds scrolled it.
- The game's music drowned the menu sounds; `MusicVolume = 0.0` written to the settings file with the game closed silences it.

### S8, the C++ menus: passed

- Question: can we hook main-menu and pause-menu buttons and read their text? Pass: focus moves at the main menu logged with each label.
- Virtual-table patching of `OnSelected` (entry 22) was enough, at the main menu and in Options, by ear, so inline code patching was not tested. Offsets came from each component's `ToString`; the settings control's option offset from `MiscSettingsScreen::UpdateButtonStates`. Values come from `GetConfigOptionValue`, re-read every few frames while focused to speak changes made with left and right.
- Gaps left for the UI phase: slider percentages, markup in button text, labels for sliders and number boxes (they name only the option, like `MusicVolume`), named choices in number boxes, key-binding rows, one focus move that named no component, and the save slot string, read as spoken garbage: `region: \n {#NameHighlightFormat}The CROSSROADS \break 30 ... kudos: \n {#NameHighlightFormat}55,567@Items/Resources/Alchemy/CosmeticsPointsPrestige_Text ...`.

### S9, teleport: passed

- Question: can we teleport the player beside a door or reward safely, with the game's guards still applying? Pass: several teleports in ordinary rooms and the hub land safely.
- Every teleport to a usable target landed beside it with that target active for interact. Crossroads: the Pitch-Black Stone, Skelly, Dora, the weapon shop, the mana fountain, the shrine, the gift rack, the incantation cauldron, the Zagreus statue, the run exit. In a run: a hex, a mana fountain, a resource reward, three exit doors. The player pressed interact each time and the game acted as usual: the run exit started a run, the hex opened its choice, a locked exit stayed locked until the reward was taken. The first candidate spot worked for every target.
- Landing procedure (`scripts/spikes/teleport.lua`): candidate spots at 80, 110 and 140 units from the target toward the player, then rings of 16 at 60 to 150 units, each tested by spawning an `InvisibleTarget` at the point (`LocationX`, `LocationY`), asking `IsLocationBlocked`, and destroying it. After moving, wait 0.05 seconds and check the active use target; if it is not the target, try the next spot, and if none works return the hero. A free spot can sit closer to a neighbor, which then becomes the use target (a chair beside the Ephyra bugs).
- Not tested, because the dev server is not a key press: deferring the teleport off the key's frame, and hazard floors (the first rooms have none). Also to apply in the real teleport (VoiceUnder's lessons): never treat a failed position read as (0, 0), never query engine objects during a room transition, respect doors the game keeps closed.

### S10, our own sound: passed

- Question: can we reach the game's FMOD and play our own positioned sound, and how far do the game's positioned events go without it? Pass: the user hears a sound move as the player walks past.
- Part one: `PlaySound` of `/SFX/GoldCoinRewardDrop` on an exit door every 1.5 seconds moved correctly as the player walked past. Several loops returned 0 (`/SFX/BatGroupLoop`, `/Leftovers/SFX/MagicBarrierLoop`, `/Leftovers/SFX/FireAmbientLoopMATCH`), and `ZeusDropLoop` returned an id but was silent.
- Part two: a chime synthesized in memory as a WAV image (`FMOD_OPENMEMORY | FMOD_CREATESAMPLE | FMOD_3D`, `FMOD_CREATESOUNDEXINFO` size 224) played at a door through the game's core system and panned as the player walked past.
- Played alternately with the coin at the same door, the chime panned and faded by different rules: ours was a core channel with FMOD's default inverse rolloff (minimum 250, maximum 4000) on the master group; the game's are Studio events with their own panner, curves and buses (so the game's volume settings do not apply to ours either). Superseded later the same day by the decision to use our own mixer.
- The listener, sampled every half second while walking in `F_Combat19`, was 105 units right of the hero while the camera was held near the room's edge, then 14 to 31 units away while it followed.

### Native hot reload planned

- User requirement: `/reload` must reload the Lua module, locale and data, and the native core; nothing short of a change to the native loader may need a relaunch. The loader and core split in `CLAUDE.md` came from this.

### Windows spikes

- Decision: the Windows spikes gate the foundation phase, so it is built knowing both platforms. They answer each Mac question for the Windows build, checking only what differs. All Windows native code was written first and tested in two sittings on a Windows PC, so the player relaunched as little as possible: sitting 1 at the main menu (W1, W2, W3, W5, W6), sitting 2 with the save loaded (the rest of W2, then W8). Each native piece can be switched off with a `disable-<piece>` file so one crash cannot block the rest. The save was backed up once before sitting 2.
- Narrowed during sitting 2 (user decision): the Windows PC proves only the Windows-specific native pieces, once; development continues on the Mac. W4 and W7, which run only the game's own Lua, were skipped.

### W0, inspection: passed

- In the Windows 11 ARM VM with LLVM's `llvm-readobj` and `llvm-pdbutil`; the game cannot run there ("No available D3D12 adapter found"). Dumps are in `recon/out/windows/`.
- Steam's public branch launches `Ship\Hades2.exe` with `/c ../ /steampowered ...`, linked 2026-09-23. `Ship\Hades2.pdb` matches (GUID {0D00D05B-E796-4B16-B44C-A131535CACAB}, age 1) and names every engine symbol the Mac uses, for example `?LuaInterface@ScriptManager@sgg@@2ULua@@A`, `?sIsParsingScripts@ScriptManager@sgg@@0IC`, `?mFmodCoreSystemPtr@AudioManager@sgg@@3PEAVSystem@FMOD@@EA`, the six component virtual tables, `OnSelected` and `ToString`.
- Imports: `d3d12.dll`, `dxgi.dll`, `fmod.dll`, `fmodstudio.dll`, `SDL2.dll` (2.32.6), `steam_api64.dll` and EOS (delay-loaded), and system DLLs; from `WINMM.dll` only `timeBeginPeriod`, `timeEndPeriod`, `timeGetTime` and `timeGetDevCaps`. No raw input and no XInput.

### W1, getting in: passed

- Proxy `winmm.dll`: not a KnownDLL, only four timer imports, nothing to do with graphics. All 180 exports forwarded by full path; `rust-lld` because `link.exe` refuses forwarders on the command line. The updated `Hades2.exe` has a `.bind` section (Steam's DRM wrapper), which did not disturb the import hooks.
- First launch found the crash reporter (`Ship\crashpad_handler.exe`) loading our DLL after a crash: it truncated our log, started speech and tried to open the dev port. Fixed by forwarding only outside `Hades2.exe`. Then the game played normally through the main menu, Options, a save load and a run room.

### W2, heartbeat, Lua and dev server: passed

- First tick 3.3 seconds after loading, on the main thread; the bridge went into the first environment. Empty pumps ran at 676 a second during startup, then a steady 60 at the menu; `SDL_GameControllerUpdate` was never called even with a gamepad connected. With the game in the background, eval answered at the menu; the save load was seen as generation 1 and the bridge reinstalled at once; eval then read the run (`F_Combat19`).
- Hooking `GetCommandLineA` to add `/RequireFocusToUpdate=false` did nothing and the game froze in the background; the `__p___argc` and `__p___argv` imports now return the real arguments plus ours.

### W3, speech: passed with JAWS

- First launch crashed inside `prism_backend_output` when the menu hook first spoke "Play": the JAWS backend (COM) was set up on Prism's loading thread and called from the main thread. Fixed by one speech thread that loads Prism and makes every call. Then every main menu and Options focus move was spoken. Prism 0.18.1 from another project. NVDA and the Windows voice were not tried.
- Rechecked on the Mac afterwards, since output moved off the main thread there too: the reader was ready 5 ms after the plugin was added, and main menu focus moves were spoken as before.

### W4 and W7: skipped (Lua-only, the same on both platforms)

### W5, owning input: passed

- Every key arrived as messages; the game never called `GetKeyState`. Injected S and W each moved the menu once; a held S for three seconds repeated like a real key (22 moves); an injected Return on Options opened it. With S and W swallowed, the player's presses moved nothing. Injected keys only act while the game window is active.
- Gamepad as on Mac: buttons 11 and 12 for the d-pad; swallowing them and axes 0 and 1 silenced the player's d-pad and stick; an injected d-pad down held three seconds scrolled the menu seven times.

### W6, the C++ menus: passed

- The hook went into all six tables at entry 22, as on Mac, with the Mac's field offsets. Main menu buttons spoke their text (`PlayGameButton` "Play", `SettingsButton` "Options", `WebsiteButton` "Website", `ExitButton` "Quit"); Options read as on Mac, with the same gaps as S8.

### W8, our own sound: passed

- The FMOD exports resolved from `Ship\fmod.dll`; four chimes 700 units to the hero's left and right in turn were heard alternating sides; `listener()` read the hero's position and a height of 500.

### Project structure decided

- After studying wotr-access's graph navigator and gdaccess's audio in depth, the framework plan and spike record (`docs/architecture.md`, `docs/spikes.md`) were retired; their durable content moved into `CLAUDE.md` (rewritten in gdaccess's shape) and this devlog.
- The mod owns the UI entirely; the game's stops are nodes in our graph and we never insert stops into the game's navigation. C++ menus follow the game's focus only until their components can be enumerated. Reasons: the game's cursor is spatial (nearest button in a direction), so a synthetic stop would have to be a real invisible component placed on screen, ordered by geometry and carrying hover effects and a mouse target; scrolling lists (Codex, bounties) only instantiate visible rows; C++ menus cannot take extra stops at all. wotr-access (which runs its game in mouse mode and never touches the console navigation) and gdaccess ("we own the UI state") reached the same rule.
- No player-facing focus mode (gdaccess's rule): each screen declares whether it owns the keyboard, decided every frame from the screen stack.
- Reasons recorded for the 2026-10-01 Hell2Modding decision: the Mac forces our own host anyway and a second host on Windows would double what we maintain; Hell2Modding blocks `package.loadlib` except an allowlist and speaks only through Tolk, ruling out Prism and our own audio; the dev server and hot reload stay identical on both platforms. Cost: tracking Windows game updates ourselves through the PDB.
- Our own mixer beside the game's FMOD, ported from gdaccess, replaces playing cues through the game's FMOD. Reason (user): the game applies its own effects on its buses, so even a value passed exactly, such as a full left pan, is not heard as given.
- Localization follows wotr-access: string tables per language, looked up by key, English always loaded as the fallback.

### The plan for the framework

Recorded once here; from now on the code is the record.

- Layers. Native host (Rust) provides capabilities: entry, symbols, tick, the Lua gate, the bridge, speech, input capture and injection, C++ menu reading, the mixer, the dev server; hot reload through a small permanent loader (constructor, interposes, method replacements, table entries, dev socket) forwarding through a function-pointer table into a core library `dlopen`ed from a fresh copy each time. Lua host (permanent, small): installs every game-function wrap once, each forwarding to the current module; loads, reloads (refusing an unchanged hash) and disposes the module; runs `module.tick(dt)` under `xpcall`. Lua module (hot-reloadable): everything else, ticking one ordered pipeline: language poll, input, screen manager, status watchers, world model, cursor and audio, event flush.
- Layout: `native/`; `lua/host/`; `lua/core/` (pure Lua, no game references, unit-tested with stock Lua 5.2: graph, navigator, announcer, message, text cleaner, settings, input registry, typeahead, directions, sonar scheduler); `lua/mod/` (`screens/`, `world/`, `audio/`, `input/`, `settings/`, `dev/`, `wraps/` with one file per wrap group); `locale/<lang>/`; `assets/audio/`; `tests/`.
- UI, from wotr-access: immediate-mode graph rebuilt from live state on every operation, only cursor state persisting (per screen while covered, dropped on close); two-tier identity (reference, then structural key) with tiered reconcile (suggested move, same reference, same key, nearest survivor in the land group, nearest in previous order, start node preferring the selected member); tab stops and regions as metadata; pull-based announcements with path-diff composition; node behavior as data with typed announcement parts and live parts; control types as registry values; typeahead scoped to the stop; synthetic nodes kept out of land groups; idle rebuilds throttled to about every six frames with live parts watched every frame. Landing on a game-backed node calls `TeleportCursor({ DestinationId = id, ForceUseCheck = true })`. A generic fallback screen reads any Lua screen's components in reading order, trying known identity fields (`Data`, `ResourceData`) before text boxes.
- Audio, from gdaccess: one mixer on its own output device (tones, loops with a stale watchdog, cached one-shots, groups with replace, predelay, rear high-shelf cut, equal-power pan, PCM input for positional voices); Lua computes pan and gain relative to Melinoë; the sonar scheduler (log-distance period, id-hash phase, same-kind collision push, grace, catch-up) in pure Lua; cue systems as lenses with scope, modes and settings; one audio gate for menus, dialogue and cutscenes; a sound glossary. Hades needs things gdaccess lacks: projectile tracking and exit and reward beacons; its ranges and periods need retuning for smaller rooms and faster combat; the Mac needs its own PCM speech path for positional voices.
- World: proxies diffed from live tables, one per object for life; one taxonomy (exits with their rewards, rewards and loot, NPCs, shops and wells and fountains, gathering points, consumables, interactables and story points, enemies, hazards) driving the scanner, cue sounds and settings; the scanner steps categories and distance-sorted items; directions with screen-up as north.
- Settings: a typed tree in one flat file of dotted keys, saved on every set, unknown keys preserved, rendered generically.
- Build order: (1) foundation: hot reload of both layers, Lua host, logger, speech facade, `Message`, locale, first text cleaner, input pipeline end to end, settings persistence, unit test harness, `/reload`, `/speech`, `/input`, `/module`, an audit command adapted from wotr-access; (2) UI core: graph, screen manager, fallback screen, C++ menus following focus, main menu into a run, boon choice, mod settings, `/gui`; (3) world: world model, taxonomy, scanner, teleport, directions; (4) audio: mixer, ear frame, sonar, beacons, glossary, then cue design with the player; (5) combat: status watchers, health and damage feedback, telegraphs, projectiles, positional voices; (6) breadth: remaining screens, owned C++ menus, languages, installers, manual.

### Foundation phase: the first pieces, tested on the Mac

- Native host split into a permanent loader (`native/loader` with the platform layers: hooks, symbol lookup, the dev socket) and a core library holding every capability, meeting only through `native/common/src/abi.rs`. The loader loads the core on the first frame tick from a fresh copy in the install directory's `loaded/` folder; `/reload` shuts the old core down (its speech thread shuts Prism down and ends) and starts the new one between frames. Old copies are never unloaded, so a call still inside one finishes safely. The C++ menu field reading moved from both platform layers into the core.
- Tested in the game: a changed core was swapped while at the main menu; Prism was set up again in under a millisecond and the bridge table was replaced half a second later, when the gate reopened (the gate stays closed until the new core has measured the frame rate). Unchanged native, host and module files were each refused; a changed string table reloaded the module; a changed host file was rerun; a changed loader was reported as needing a relaunch.
- The first core start took about 450 ms on the main thread resolving the Lua API, probably the first walk of the symbol table; the swap took about 1 ms.
- Lua host (`lua/host/host.lua`) and module (`lua/mod/`) in place, with pure modules under `lua/core/` (json, text cleaner, locale, Message, settings, keys, input actions). Module files load through a `require` that reads them via the native layer, each in its own environment over `_G`.
- Input end to end: native key events (now with modifiers) are drained by Lua every frame, matched to actions by exact chord, and every live chord is swallowed, its release and held repeats too. Tested by the player: Control+Shift+R spoke "Nothing to repeat" once per press, its repeats and release never reached the game, and S still moved the menu.
- Settings persist in `hades2access-settings.json`; rebinding through the dev server changed the live chord and the swallowed keys at once and survived a forced module reload.
- Unit tests run under official Lua 5.2.4 (`scripts/test.sh`). The game's Lua fork cannot run standalone: it points its nil object and dummy node at addresses the host fills in. 51 tests, including the host and module together in a simulated game.
- The game has no Lua function that reports its key bindings; the mod's chords are kept from the game whole, so they cannot collide with its own uses of the same keys.
- Save load: the environment reset, the scripts re-ran (generation 1), and the native table, host and module came back with no errors; Control+Shift+R still worked. The host file had run in the reset environment about a second before the native table was back, between the reset and the scripts re-running; now the core waits for the native table before running the host (and checks for it at once), and the host does nothing without it. Applied with a live reload in the run.
- The C++ menu read the save slot as one marked-up string; the text cleaner turns it into "region: EREBUS nights: 128 kudos: 55,567 updated: 02 Oct 2026 09:05AM" (a unit test now), ready for the UI phase to route menu text through Lua.
- A reloaded core counts generations from 0 again; the host sees a change and reinstalls its wraps, which is harmless.
- Not yet tested: the split on Windows (it builds and lints), a run start (wraps reinstalled on a generation change are unit-tested only), and the markup resolver against real game text.

### UI core phase: first pieces, not yet tested in the game

- Studied before building: wotr-access's graph navigator (to port), voiceunder's Hades 1 screens, and how Hades II's screens store their items (boons, keepsakes, arcana, aspects, shops, codex, quests, vows). The finding that shaped the design: Lua never sees finished text, and some values are rolled when a button is made, so screens are read from the text the game hands the engine, not rebuilt from data.
- `lua/core/graph/`: wotr-access's immediate-mode graph ported to Lua (builder with rows, raw nodes, stops, regions, contexts and groups; the tiered reconcile; the path-diff announcer with typed parts and control types as values; a navigator with one cursor per screen, pull-based announcements, live parts, and idle rebuilds every six frames).
- `lua/core/gametext.lua`: fills placeholders as the engine does: namespaces from the box's data, else globals; array indexes in both forms; text ids and markup found in values expanded recursively (so `{$Keywords.Echo}` reads "Blitz"); keywords collected for their definitions. `:P` is taken as a signed percentage and `:F` as a percentage (values are already in percent units); unverified against the screen.
- Native: the game's text files parsed in the core (an SJSON parser; English, 38,086 entries in 181 files, about 40 ms on a background thread; other languages about 20 ms, loaded when first asked for, English filling gaps per field); C++ menu focus now reaches Lua as events (`menu_events`) and Lua speaks it.
- Items (`mod/ui/info.lua`): any game thing becomes name, kind, value, state, description, lines, notes, flavor and keywords, giving both its control and a details document; the details key (Space) opens the document as a child screen read line by line, keywords explained; Escape closes it.
- Screens: an adapter per game screen, with a fallback for any screen with usable buttons (in reading order, labelled by recorded text; landing hovers the game's cursor so info panels fill, and details reads the panel). Boon choice has its own adapter. While `SessionMapState.IsPaused`, the keys go back to the game.
- Keys while a screen has the cursor: arrows, Home and End, Tab and Shift+Tab between sections, Ctrl+Up and Down between regions, Enter to activate, Space for details, Ctrl+Shift+Space to read the current item again. Escape stays with the game except in the details reader.
- Unit tests: 78, including a simulated boon screen driven with key events. Not yet run in the game.
- Changed before the first test, at the player's direction: no details key or details reader. The game is played with a controller, so an item's whole readout follows the control on focus: name, kind, state, position, description, then stat lines, notes, keyword definitions and flavor; moving on interrupts it. The fallback speaks the text that changed since landing (the info panel its hover filled) as a live part, so a panel filled a frame later is still heard. Space and Escape stay with the game.
- Also changed before the first test: the keyboard-first parts of the wotr-access port are gone (tab stops, regions, Home and End, a read-again chord). Every control is reached with the four directions alone, as on a d-pad, and Enter activates; a boon screen's other buttons sit below the boons. Positions are counted within a land group, so those buttons do not count as boons.

### UI core: first tests in the game

- The main menu, now spoken from Lua through the native focus events, read as before. The save slot's delete button reads as its data name, "DeleteButton" (a known C++ menu gap).
- Boon choice, from a spawned Zeus boon: the full readout (name, rarity, position, description, stat lines, keyword definitions, flavor) read correctly; Enter took the boon through the game's handler. Laid out as two side-by-side lists at the player's suggestion: boons on the left, the buttons the game shows (offerings, rarify, reroll, boon info) on the right; left and right return to where the cursor was in each list.
- Rarify acts on the boon the game's cursor last hovered (`screen.MouseOverButton`) and is shown only while that boon qualifies; the game hides such buttons by fading them (`SetAlpha`), so fades are recorded too and faded buttons are left out. Landing on the right-hand buttons leaves the game's cursor on the boon.
- The screen was first taken while still being built, so focus landed on the one button made before the boons, and the title was read before it was set. Screens are now taken only once `HandleScreenInput` has started (`KeepOpen`).
- A module reload had dropped the recorded text of an open screen; the records now live on the Lua host.
- The `:P` format (signed percentage) checked against a Chaos boon's blessings: correct.
- The boon list (Offerings, and the Codex's boon info) lists every boon, turning its pages as the cursor moves; the game keeps every page's destroyed entries in TraitContainers, so only the newest are live. Duos name their partner god from their requirement sets. Keyword definitions are spoken apart, 3 seconds after the readout, cancelled by a move (the delay and whether to read them become settings, with role words and positions).
- Moving the game's cursor (TeleportCursor) did not run hover handlers with the mouse in use, so info panels stayed empty; landing now also runs the screen's mouse-off and mouse-over handlers itself, in a game thread (which runs at once up to its first wait).
- Open: boon requirements are read as the game draws them, with "owned" added per boon. A satisfied requirement is shown only by colour and is not said, and a duo's two lists run together with no break or god named. Both need the mod's own wording; to revisit with the readout settings.


### 2026-10-02: UI structure review

Reviewed the UI code before adding more screens, so new screens build on shared pieces and a bug is fixed in one place. Changes:

- Errors stay where they happen. Each stage of the module's tick (language, C++ menus, screens, input) runs under the host's guard on its own; before, a failing screen stopped the input stage too, so every key went dead. An adapter that fails while building is reported once and its screen is read by the fallback until it closes. A failing part of a readout is silent and reported, and the rest is read. Repeated errors are logged once (`log.report`).
- Adapters share their plumbing: `game.component` finds a component afresh, `game.bind` gives a control the hover on landing and the press on activate, and `fallback.buttons` gives the plain buttons beside what an adapter reads itself. Boon choice and the boon list now state only what is particular to them.
- One stat-line rule (`textboxes.stat_pair`), used by both the fallback's lines and the boon reader.
- A control can read one snapshot per readout (`source`), so a boon is read from its text boxes once per readout rather than once per part (about ten times a frame on the boon list before). The mapping from item fields to spoken parts is one table in `info.lua`. The item field `kind` is now `rarity`, and an info panel is its own part kind, `panel`.
- Readout wiring is in `mod/ui/presentation.lua`: the tooltip delay is a hook the navigator asks each time, ready to become a setting with role words and positions.
- Removed what nothing used, from the wotr-access port: table columns (which shared a name with side-by-side columns), `land_here`, `speaks_expansion`, suggested moves and focus by key. Rows, raw nodes and groups stay, for grids such as the arcana and for the Codex.
- Keywords are found at any depth of a composed text (`message.leaves`), such as inside a duo's "with" wording.
- The navigator keeps only keys between frames, not nodes. The C++ menus tick from the module's tick rather than the screen manager's.
- The screen tests are split per adapter, with fixtures in `tests/ui.lua`. 96 tests pass. Not yet run in the game.

### 2026-10-02: the game's settings screen

- The C++ settings menu now reads each control's label and the value it shows, from the control's own child text boxes, found by disassembling `GUIComponentNumBox::SetDisplayName` and `SetNumberValue`, `GUIComponentSlider::HandleInput` and the dropdown's `Update`. The core tells the classes apart by virtual table. Values are spoken as shown because the game shows stored values its own way (a God Mode limit stored as 0.8 shows as "80%", a reticle speed of 1800 as "20%"). Each option's description comes from the game's text, keyed by the option name; a choice's own help (only Auto-Fire's three choices have any) is read with it.
- Sliders and number boxes change only in an edit mode that select turns on and off (`OnFocusOn`, `OnFocusOff`, which set a flag `HandleInput` checks). The loader hooks both and `HandleInput`; entering edit mode rereads the value and each change to the shown value is spoken.
- A flood: `HandleInput` runs for every control on the screen every frame, not only the focused one, and the first version compared each with the last control read, reporting a change every frame. It spoke about 600 messages a second and crashed the player's screen reader. Fixed by reading only the focused control, dropping value reports that are for another control or change nothing, speaking at most once a frame, and capping all speech at 40 messages a second.
- Backspace goes back and the left and right arrows change a choice (the game's menus use only Escape, A and D), injected as those keys while a C++ menu has the keys: the pause menu is up, or no save is loaded (the main menu).
- The game selects whatever the mouse pointer is over, even untouched: Options opened on its fourth category, and focus jumped after switching apps. The Mac build reads the mouse once a frame through `SDL_GetMouseState` (`sgg::App::Update`); the loader interposes it and the core reports the mouse far off the window and unpressed. Confirmed by the player: Options opens on its first category and focus stays put across an app switch.
- Windows, read from the Mac with `objdump` and the PDB dumps rather than in the VM: every settings offset matches the Mac; the hooked functions sit once in each class's table (entries 30, 34, 35); the Windows build reads the mouse from window messages (`sgg::HandleMessageMouse`), so its loader filters those instead. All of it builds for Windows and waits for a real machine (`docs/windows-todo.md`).
- Known gaps: key binding rows (`RemappableButtonComponent`, in Options' Controls page and the Controls screen) have no label read; the Default Display value is the game's own truncated text.

### 2026-10-02: phase 2 widened to every game screen

Decision (player): phase 2 covers every screen the game has, not only those the plan named, and all of them come before the mod's own settings screen. Order: (1) the main menu into a run (save slots, their delete button); (2) key binding rows; (3) every game screen, in the order a player meets them: in a run, conversations (Dialog), the boon tray (TraitTrayScreen), inventory, Selene's hex and path of stars (SpellScreen, TalentScreen), Charon's shop and wells (WellShop), the Pool of Purging (SellTraits), the end of a run (RunClear), the element prompts; at the Crossroads, the Arcana (MetaUpgradeCard and its upgrade screen and prompts), keepsakes (KeepsakeRack), weapons and aspects (WeaponShop, WeaponUpgradeScreen), the Oath of the Unseen and its vows (Shrine), the cauldron (GhostAdmin), the Fated List (QuestLog), the Broker (MarketScreen), chaos trials (BountyBoard), the Codex, run history and stats (RunHistory, GameStats), familiars and their costumes, cosmetics, the surface shop, the mailbox, the music player, the trade screen; (4) the mod's settings screen (tooltip delay and on or off, role words, positions).

### 2026-10-02: key binding rows, control glyphs and save slots

- The game's controls are `sgg::RemappableControl`s listed in `sgg::Controls::Scheme` (a vector of hash and pointer pairs). Each has a name that is a text id ("Use", shown as "Interact"), the glyph code its text draws it with (`{I}`), a vector of keys (the engine's `KeyboardButtonId`s), a mouse button and a gamepad button; offsets in `native/core/src/controls.rs`. The core lists them for Lua (`native.controls()`) and calls `Controls::IsUsingGamepadGlyphs()`. Gamepad button ids, from the glyph tables `Controls::InitializeControls` builds: 44 Start, 45 Back, 46 to 49 the d-pad (left, right, up, down), 50 to 53 the face buttons (A, B, X, Y), 54 and 55 the bumpers, 56 and 57 the triggers, 58 and 59 the stick presses, 61 the touchpad, 65 and 66 the sticks. They are spoken with Xbox names for now; the game picks pictures by controller model, untested without a controller.
- Glyph codes in game text (`{I}`, `{TB}`) were dropped; they are now spoken as what the game draws for the control: the gamepad button with gamepad glyphs, else the mouse button when the control has one and the mouse is in use or it has no keys, else its first key (`RemappableControl::GetTexturePath`). Auto-Fire's help reads "Hold Left Control to strike repeatedly". Key, mouse and button words are the mod's "input" string table.
- Key binding rows (`RemappableButtonComponent`) name their control at + 0x5c0 and their label in the button's text box. A row reads its action and everything bound to it on the device in use ("Dash, button, Space, Left Shift"). Selecting a row reads the game's "Press Any Key or Button", followed by the new binding; while the game waits for the key, the mod takes no keys at all, so any key can be bound (`KeyMappingScreen::mControlToRemap`). Confirmed by the player, rebinding Book of Shadows to N and back.
- Save slots: a button's screen is at `GUIComponentButton + 0x5a0`; the save slot screen (`RemoteProfileScreen`) keeps its slot buttons at + 0x2d0 and their delete buttons at + 0x300, in slot order. Native reports the slot, and a slot reads "Slot 1, region: The CROSSROADS. nights: 127. kudos: 55,567. updated: ...", an empty one "Slot 3, ( Empty Save Slot )", a delete button "Delete slot 1". The text cleaner now treats the layout code `\break 30` as a line break. Confirmed by the player.
- Transient focus: as a screen opens the game can pass focus through another component (opening the save slots focused the exit dialog's hidden OK for about 50 ms; opening the Controls page, a button with no name or label). A focus that names nothing is silent, and the first focus on a new screen (the button's screen) is spoken only after it holds for 0.1 s. Confirmed by the player.
- Windows: every offset above was read in the Windows build's disassembly except the glyph code at + 0x58; it waits for a real machine (`docs/windows-todo.md`).

### 2026-10-02: menu screen text and dialogs

- The player found menu text that was never read: a dialog's title and message (Quit), the error under the pause menu when Undo Night is refused, the "progress saved" hint under Quit.
- Native now reads the focused screen's text boxes (`menu_texts`): the screen of the last focused button, read only while the screen manager still lists it as open, its components from the `MenuScreen`'s list, each text box with its data name (the element's name in the screen's layout file), text id and text.
- Lua speaks a new screen's own text before its first focus, and text about the focused item after it; which is which comes from the layout name (`FOCUS_TEXTS`: `DescriptionBox`, `LastSaveTimeHint`, `EasyModeLabel`; everything else, such as `TitleText` or `PromptText`, belongs to the screen). Text that changes while the screen is open is spoken as it changes, without interrupting, unless the focus readout already said it.
- Two timing traps: the pause screen is the same object each time it opens, so a reopened screen is told by the screen having closed in between (native returns nil for a closed screen); and when a dialog closes the game puts focus back on the screen beneath without `OnSelected`, so native reports that screen's selected component (`MenuScreen` + 0x1b0) as a focus event (`menu_refocus`). Confirmed by the player: "Paused, Continue" on opening, "Quit for Now?, You will return to the Main Menu..., OK" for the dialog, "Paused, Quit, button, progress saved 31 minutes ago." after backing out of it, and Undo Night's "the night is young and cannot be undone."
- The main menu read hidden text: an update date, "Note: Playing with a controller recommended." and "Old Graphics Drivers detected!", which its layout fills in whether or not they are shown. Native now skips text boxes that are not shown, by the fields the engine's `GUIComponent::IsPhysicallyVisibleIgnoreGraphic` checks (a hidden flag at + 0xc, scale and alpha factors at + 0x2c, + 0x38 and + 0x44, the parent at + 0x398; the same on Windows). Confirmed by the player.

Milestone (player): the main menu and the options menus (pause, settings, controls, save slots, their dialogs) are done. Confirmed by the player with an Xbox controller: binding rows, glyphs and the remap prompt read correctly in gamepad mode.

### 2026-10-02: controller button names follow the game's pictures

- The game picks its controller pictures in `Controls::GetPlatformGraphic` from the Button Labels setting (`ConfigOptions::ControlsStyle`, readable with `GetConfigOptionValue`): Type A draws Xbox One pictures, Type B PlayStation, Type C Switch; Auto and KB&M go by the connected controller's model (`GamePadModelId`: PlayStation 4 and 5 the PlayStation set, Xbox 360 its own, Xbox One and Series the Xbox One set, Switch Pro the Switch set).
- The mod mirrors it: the setting, else the type SDL gives the first connected controller (`SDL_GameControllerTypeForIndex`, called from the core through the game's own SDL), and names each button as its picture: Menu and View on Xbox One, Start and Back on Xbox 360, Cross, Circle, Square, Triangle, L1 to R3 and Options and Share on PlayStation, Plus, Minus, L, R, ZL, ZR on Switch.
- With the player's Xbox controller, SDL reports type 2 (Xbox One) and Auto; Auto-Fire's help reads "Hold Left Trigger". The PlayStation and Switch names are untested.


### 2026-10-02: ready for more languages and more screens

From a review of how the UI and localization will scale. Not yet heard in the game.

- Speech is joined with punctuation names, not literal separators: `message.join("list", ...)` and `"words"`, resolved per language from the new `punctuation` table (English `", "`, `" "`, `". "`). Chinese and Japanese list with "，" or "、" and put no space between words; before this, every join and the announcer's own were fixed English.
- The text cleaner's line breaks: a line ending in full-width punctuation (。！？：；，、．) or an ellipsis now gets no extra period (it read "恢复生命。. 下一次使用"), and the sentence break itself comes from the language's `sentence` punctuation (。 for Chinese).
- Plurals: a mod template writes `{n} {n|boon|boons}`, with each language's forms from `core.plural` (CLDR's whole-number rules: one and other; French and Portuguese counting 0 as one; Russian, Ukrainian and Polish one, few and many; Chinese, Japanese and Korean one form). A template that came from English keeps English rules under another language.
- Translation checks: `tests/translations_test.lua` fails on a table file that does not parse, a key or table English lacks, a placeholder set that differs from English, a plural with the wrong number of forms, a folder that is not a game language code, and a key the code names (`message.t("...")`) that English lacks. Checked by planting each mistake. `scripts/locale-status.sh [lang]` reports the same and the English keys each language lacks. `docs/translating.md` is how Claude translates every string.
- Icons follow the game's own words where it has them, in every language: Health, HealthUp, HealthRestore, Mana, ManaUp and ArmorTotal by the text ids of the same names (PlayerArmor for armor), Currency by Money_Short. The game calls health "Life" and the mod had said "health". These entries show their own icon, so an icon met while its own words are read is dropped. Only RightArrow ("to") is still the mod's word.
- The screen manager logs a screen that is open but still not ready after 3 seconds, once by name: such a screen holds the cursor back from the screens beneath it and is silent. Dialog never starts the game's input loop, so it will need an adapter with its own ready.
- Left for later, on purpose: reading screens that have nothing to press (a text-only screen taking the cursor would also take the arrow keys, possibly during play; it belongs with the Dialog adapter, tested in the game); a shared item reader beyond boons and a shared paged-list helper (each waits for a second example); adapter discovery and several adapters per screen name (no need yet).

### 2026-10-02: conversations

- The Dialog screen (`PlayTextLines`, `DisplayTextLine`) shows one line at a time as text boxes on components made per line: `NameplateId` (the speaker's name, and their title as its description) and `BackgroundId` (the line; `Append` changes it in place). Its choices (at most two) are in `screen.ChoiceIds`, not `Components`, and the game takes a choice only by a click or its hotkey control: the first choice `Cancel` (Escape, controller B), the second `Confirm` (Enter, controller X). Each choice's text shows that glyph (`{CN}`, `{CF}`). Lines advance with `Confirm`, `Select` or `ContinueText` (Space, Enter, the mouse, A). The screen never starts the game's input loop.
- The game shows the conversation's text whatever the Subtitles setting (`GetConfigOptionValue({ Name = "Subtitles" })`, a boolean); the setting governs the voice-line subtitles outside conversations. Decision (player): the mod respects it, so a line is spoken only with Subtitles on. A line with no voice (no cue, or `/EmptyCue`; known from a `before` wrap of `DisplayTextLine`) is spoken regardless, since such lines often ask the question the choices answer.
- New screen manager pieces: an adapter's `watch` runs every frame while its screen is open, before the cursor is placed (speech that follows the screen, not the cursor); `covers` keeps the cursor from the screens beneath while it is open with nothing to read; `load(host)` installs its wraps. Text boxes now keep `RawText`, written-out text with no text id.
- A line is spoken as it appears, "speaker: line", interrupting the line before; the mod takes no keys while a line is shown, so the game's own keys move it on. With choices, they are a list of buttons; Enter presses the choice's control the player's way (`mod.controls.press`: the gamepad button while the game shows gamepad buttons, else the first key), so the game's pictures do not flip to the keyboard.
- Confirmed by the player: Dora's chat read with Subtitles on; a made-up conversation (played through `PlayTextLines` with `SkipRecords`, the counters it changes put back) read its voiced line, its unvoiced question, both choices with their keys, and Enter on "Go to her" took that choice (Dora's matching answer followed). With Subtitles off, only the question and the choices were spoken.
- Gap, for later: voice lines outside conversations (Melinoë's "see you" after one) are subtitled through `PlaySpeech` with `UseSubtitles`, not the Dialog screen, and are not yet spoken.

### 2026-10-02: CLAUDE.md trimmed

Facts that matter to one module and are recorded in its code (how a button is pressed, `game.lua`; silent tooltips and stat lines, `textboxes.lua`; `SessionMapState.IsPaused`, `game.paused`; the C++ menu and controls offsets, `menus.rs` and `controls.rs`) left CLAUDE.md. Its claim that `TeleportCursor` runs the hover handler was wrong with the mouse in use (see the UI core's first tests). The rest, recorded nowhere else, are kept here:

- An extra `OnMouseOver{ function(triggerArgs) ... end }` fires once per focus move on a Lua screen; `triggerArgs.TriggeredByTable` is the component table. Unused by the mod. Dialog fires no mouse-over events.
- The inventory (`InventoryScreen`) keeps an item's identity in its button's `ResourceData.Name`, with the count in `GameState.Resources[name]`; the button's `Name` is only a template. Boon choice buttons keep theirs in `Data` (the trait: `Data.Name`, `Data.Rarity`), `Index`, `Type` and `UpgradeName`.

### 2026-10-02: a save slot's God Mode

- The save slot screen read "God Mode, God Mode" after every slot, empty ones too: it has a God Mode label under each slot (`EasyModeLabel`, all one name), and the mod read every shown label as text about the focus.
- The labels are a list in slot order at `RemoteProfileScreen` + 0x2e8, beside the slot buttons (+ 0x2d0) and delete buttons (+ 0x300). `AddSaveInfoText` shows a slot's label when its save has God Mode on and hides it otherwise; for an empty slot `UpdateSyncingState` fades out its label and its delete button. Native `save_slot(index)` reports whether the slot holds a save (its delete button is shown), whether its label is shown, and the label's text.
- A slot now reads its God Mode after its summary, "God Mode: on" or "off", and nothing for an empty slot; the labels are no longer read as screen text. Confirmed by the player: "Slot 1, region: The CROSSROADS. nights: 127. kudos: 55,567. updated: 11 Jan 2026 08:05PM, God Mode: on, button". The Windows build passes the label from the same list (read in its disassembly); untested there.

### 2026-10-02: inline images

- Game text draws pictures inline as `@` and a path (`@GUI\Icons\LoadingSymbol_01`), and the mod dropped them all, so the save slot screen's title read "progress saves whenever appears". Of the game's English text, nearly all inline images are decoration: 330 patch note bullets (`GhostPack`), dividers, logos, an icon beside the word naming it (kudos).
- The text cleaner now asks the resolver for each image by its file name (kind `image`), looked up in the same "icons" string table as `{!Icons.X}`; unnamed ones are still dropped. Only the loading symbol is named: "the saving symbol". Confirmed by the player: "choose a save slot — progress saves whenever the saving symbol appears".

### 2026-10-02: punctuation between parts

- Reading the boon tray, the player heard "upgrades., From SeleneHer light": a list join put a comma after a part that already ended in a full stop, and the separator icon the game draws between a keepsake's signoff and its flavor line (`{!Icons.ObjectiveSeparatorDark}`; `ObjectiveSeparator` in control hints, "Attack{sep}Press X") was dropped, running the two lines together.
- A join now puts only the space between words after a part that ends a clause (the text cleaner's marks, full-width ones included): "upgrades. From Selene", "One of the following: Bolt B". Both separator icons are named in the icons table as a line break, which the cleaner turns into a sentence break.

### 2026-10-02: the boon tray, the first screen with tabs

- The boon tray (`TraitTrayScreen`, the game's Boon Info) has tabs in `screen.ItemCategories`, the locked ones not shown: Boons, Boons Extra (only past 28 boons not on the HUD), Arcana, Vows. The game switches them with its `MenuLeft` and `MenuRight` controls (left and right arrows, the bumpers), through prev and next buttons in the action bar; many screens use the same pair for tabs (Codex, inventory, Arcana's, market, run history, stats, cauldron, weapon shop), though the Oath screen uses `MenuLeft` to reset.
- Tabs in the screen manager (decision, player): an adapter's `tab(screen)` names the tab shown, and each tab is a fresh navigator screen, announced as "Arcana, tab, 3 of 4" (the screen's own title only when it first opens), its cursor starting at the top every time it is shown. The bumpers stay the game's; Tab and Shift+Tab press `MenuRight` and `MenuLeft` the player's way, and are taken only while a screen with tabs has the cursor. The prev and next buttons and the tab buttons are left out.
- A tab switch (`TraitTrayScreenShowCategory`) fades the old items, waits about 0.2 seconds and makes the new ones; a wrap holds the screen (not ready) until it returns, so nothing is read from the half-built tab.
- Items are components with `TraitData`. On the Boons tabs the HUD's own components come first (`screen.Components.ActiveTrait<name>`: the slotted ones in `HUDScreen.SlottedTraitOrder`, Aspect, Familiar, Melee, Secondary, Ranged, Rush, Mana, then the rest by `ActiveOffsetIndex`, such as the keepsake and hex), then the tray's icons (`screen.Icons`, by id, the game's order); elsewhere only the icons. Hovering one (`TraitTrayIconButtonMouseOver`) fills a pin (`screen.Pins[button.PinIndex]`) through `SetTraitTrayDetails`: title, rank or rarity, description, two stat lines, flavor; the item's own text boxes are transparent copies plus its silent tooltips. The mod reads the pin's boxes by name, the silent tooltips as notes.
- Trap: hovering the item the game already hovers takes its pin down (`PinTraitDetails` toggles a hover pin off). The game hovers an item when a tab opens, so the first item read only its name until landing there skipped the hover (`game.hovered` records it instead).
- Ranks the game draws only as icons are named: arcana `MetaRank<n>_Icon` and keepsake `AwardRank<n>` speak the game's "Rank I" to "Rank IV" (`ShrineLevel<n>`). Every arcana card has two upgrades, so Rank III is its highest. A boon shows a level only from 2 (title "Name Lv.2"); a familiar's level is 1 plus its upgrades bought, so Toula with 9 read "Lv.10", as the game shows. The element panel's text only spaces its counts out, so it is read from `CurrentRun.Hero.Elements` as a list.
- Pinning (confirm on an item) only keeps details on screen for comparing; items are not pressed. Info (a hex's Path of Stars, a familiar's upgrades) is a button only while the game shows it, for the item the game's cursor is on.
- Confirmed by the player in a run: the Boons, Arcana and Vows tabs read correctly, switching tabs included, and after the fix the first item read in full on opening.
- Left for later: the Testament panel on the Vows tab, and the uses and counters the HUD draws under some items (`TraitUICreateText`).
- For the end of phase 2 (decision, player): the labels the game draws under some items' icons (`TraitUICreateText`: uses or encounters left, rooms until a trait grows, running totals). Audited against each item's tray description and stat lines:
  - Not in the text, so worth reading: Ghost Onion (healing in reserve, `DoorHealReserve`), Mist Veil (magick recovered, `TotalManaRecovered`), Mean Streak (current bonus, a `CustomLabel` from `SessionMapState.TimedBuff`), Moon Water (heals left), Steady Growth, Supply Chain, Transcendent Embryo and Traces of Spirit (encounters until the next trigger, `RoomsPerUpgrade` less `CurrentRoom`), the god keepsakes such as Cloud Bangle (whether the night's upgrade is left, `RarityUpgradeData.Uses`), Fig Leaf in its one-region form (whether used here, `ActivatedThisBiome`).
  - Already in the text as a live number: the Chaos curses, Charon's timed items through their Duration stat line, Breath of Eros, Special Order, Life Tax, Time Piece, Plasma, boon levels (the "Lv." title).
  - A count of one where the text already says "the next" or "once": Gorgon Amulet, Crystal Figurine, Knuckle Bones, White Antler, Concave Stone, Aromatic Phial, the two Coatings, Old Grudge, Sacrificial Hymn, Yarn of Ariadne, Spark of Ixion, Gold Gold Gold.
  - To verify before building, in a run: give each item with the game's own functions, spend or advance it (clear encounters, use a fountain, take an upgrade), and compare the tray's description with the label. Open: whether spent keepsakes all switch to an `_Expired` description (Ghost Onion and Time Piece have one), whether Calling Card's printed uses are the remaining or the maximum, and whether Fig Leaf's multi-region count (`ReportedUses`) counts down.
- The hex screen (`SpellScreen`, offered by Selene) is silent: it was open but never ready, so the screens beneath went silent too. It is next in the screen order with the Path of Stars.

### 2026-10-03: the hex choice and the Path of Stars

- The hex choice (`SpellScreen`) draws its hexes as boon choice draws boons, but with each name on a component of its own (`PurchaseButtonTitle<i>`, the button's `TitleId`). It shares boon choice's list (`upgrade_choice.choices`), its silent tooltips (the moon icon's bonus Path of Stars point, a duo star, a Fated List item) spoken with the hex. Why it was open and never ready on 2026-10-02 is not known: `OpenSpellScreen` sets `KeepOpen` after a 0.5 s wait like any screen. To catch in the game.
- The Path of Stars (`TalentScreen`) is `CurrentRun.Hero.SlottedSpell.Talents`: tiers (the game's columns, 6 or 7) of stars keyed by sparse rows (Nacelle's start at 0), in one of four layouts (`SpellTalentData.TalentTreeStructures`: Lung, and once a Path of Stars has been used, Pyramid, Maze and Nacelle). A star links forward (`LinkTo`) and back (`LinkFrom`). Tier 1 is open from the start, any other star once any star linking into it is learned, and Nacelle's tier 2 stars (`Bidirectional`) also once a star they link to is learned. Several ways in: Lung's middle tier 4 star and its Legendary; Pyramid's whole tier 2, its tier 3 Keystone and the star before its Legendary; four of Nacelle's; none in Maze, a true tree. Some stars lead nowhere. Pressing a star spends a point for good.
- Decision (player): every star has a coordinate, its tier then its place in the tier from the top, and reads its name, coordinate, rarity, state (learned, chosen on this visit, available, locked), the coordinates it leads to, then its description and stat lines (from the details the game shows on hover). Arrows move in a grid of tiers. The hex itself stands before tier 1 with its description and the points left.
- Tried and dropped (player): an optional tree layout, the stars unfolded along their links with a node per route (right to the first star the current one leads to, up and down among its siblings, left to the parent the route chose). It worked as designed but was not liked; only the grid remains. A trap met on the way: the cursor finds its place again by `ref` before key, so several controls sharing one component's ref sent it to the first.
- Heard in the game (Summon, Nacelle): the hex choice read right and was ready this time. Decision (player): a star names only the coordinates it leads to; the stars it is reached from ("from") were dropped. Star rarity words: none for a basic star, Bright (Rare) for a Keystone, Sublime (Epic) for a Legendary; SpellTalentData.RarityChances is empty, so basic stars are always Common. Decision (player): right goes to the first star the current one leads to (a star leading nowhere keeps the same place in the next tier); left keeps the place. It becomes a setting with the settings screen (`presentation.star_links`, listed in `presentation.lua`'s header), off giving a plain grid. A duo star the game adds mid-run (CheckAndAddOlympianDuo, after a god's boon, a keepsake change or Echo's choice, once its god is met) can shift the coordinates below it in its tier; that is fine (player): coordinates follow the tree as it stands.

### 2026-10-18: world navigation before the remaining screens

Decision (player): world navigation (the plan's phase 3: world model, taxonomy, scanner, teleport, directions) comes next, ahead of the rest of phase 2's screens, so the player can walk a run and reach each screen in play instead of having it opened through the dev server. The remaining screens (the inventory, which was passed over, then Charon's shop and wells onward) follow in the order the player meets them. Audio and combat (the plan's phases 4 and 5) come last: the player has finished the game without them using God Mode, so they turn play from button mashing into skill rather than make it possible. The mod's settings screen stays at the end of phase 2.

### 2026-10-18: the teleport list, designed

Decision (player), designed by the player rather than taken from another mod. D-pad down (the game binds only menu and movement down to it; Codex is up, Boon Info left, Inventory right, in the player's controls file) or M opens a list of what is in the room, as columns left to right; T is the game's Salute (`SpecialInteract`). Both to confirm against the live bindings (`native.controls()`) before use. Choosing an item teleports beside it, with no wait after the press. An item says its name and state (no distance or direction); each column lists the nearest first; the list opens in combat too. Moving left or right speaks the column's heading, then the item; a heading is never a stop, and empty columns are skipped. Columns, in order:

1. Interactables: fountains, Ephyra's curing pools (Polyphemus's Vow of Rivals fight), Olympus's god statues, ritual circles (`CapturePointSwitch`), Revenant eggs, the Withered Bough and Ephyra's overlook, the story objects after the Tartarus boss, flavor-only objects (benches, statues to admire, hot springs, Charon's crow); at the Crossroads the altar, keepsake rack, Pitch-Black Stone, Oath, mailbox, Fated List, Fountain of the Dead, aquarium, sculptures, portrait, Star Jar, Dream Certificate.
2. Rewards: everything conceivably a reward: loot (`LootObjects`), consumables and resource drops, gathering points, Crossroads litter, urns only when they hold gold (`HighValueBreakableIds`; ordinary urns never drop money) and Arachne's cocoons, the challenge objects (Infernal Trove, Unseen Sigil, Moon Monument, the Fear reward stand), the Fields' sealed cages.
3. NPCs: every character, including the shades with a salute (the Broker, the Record Keeper, the run history keeper, the bard, the Taverna shades, the bartender, the die-hard fan, the eavesdropping groups), Hecuba, Frinos, familiars met in runs before they are owned, lore points (the narrator is another NPC), and one Dora entry taking the player to the nearest Dora.
4. Services: Charon's well, the Pool of Purging, the Shrine of Hermes, Charon's wares on the floor, his contract; at the Crossroads the cauldron, the Broker and the bartender (badge ranks), the last two also under NPCs.
5. Cosmetics (the Crossroads): each Dora, labelled with the area her shop covers there (`ScreenData.CosmeticsShop.ItemCategories`: Melinoë's tent, the main grounds, the Taverna, the training grounds).
6. Garden: the plots (`GameState.GardenPlots`), numbered, each with its state (empty, growing, ready).
7. Weapons (the Crossroads' weapon stands, `MapState.WeaponKits`).
8. Familiars (`MapState.FamiliarKits` and the familiars themselves).
9. Exits, last: every door and Chaos gate, the Rift's ship wheels, Tartarus's chamber mover, the Crossroads' run doors and the passage between its areas.

Enemies are not listed. Things the player can salute but not use are listed where they belong; T acts on them once beside them.

### 2026-10-18: the teleport list, first version in the game

- Built as designed (`lua/mod/world/`: `things.lua` sorts the room into columns, `teleport.lua` lands beside a thing, `list.lua` is the list), a screen of the mod's own: the screen manager now opens one mod screen at a time over the world (`screens.open`), closed by Escape, Backspace or B. Columns have headings (`Builder:columns` with a column `label`), a context spoken on entering and never a stop. `scripts/dev.sh world` prints the room's list.
- Live bindings (`native.controls()`): nothing in the game uses M (key 77) or d-pad down (button 49); Codex is d-pad up, Boon Info left, Inventory right.
- Heard in the game, and changed at the player's direction: no distance order (a fixed order the player can learn: a rank per kind of thing, then object id; weapons and familiars in the game's own order, the garden by plot); no "out of reach" (a landing where the thing did not become the use target is logged and spoken as a landing) and "Teleport failed" when there is nowhere to stand; the game's Boon Info sounds on opening and closing and the Codex's tick on each move. Ranks, never depending on the player's state: interactables combat objects (curing pools, Olympus statues, ritual circles, Revenant eggs), the health fountain, the magick fountain, the rest, story objects, flavor; rewards healing, the room's required reward, loot, drops, challenges, gathering, urns and litter; NPCs those with new lines (`NextInteractLines`), characters, shades, lore points; services the room's, Charon's wares, the Crossroads'; exits the room's doors, the Chaos gate, and at the Crossroads the run doors, the Dream, the passages, the tent.
- A dash on choosing: the game polls the controller's state each frame, so the A that chose, freed while still held as the list closed, reached the game as a press. The input pipeline now keeps a controller input it took swallowed until it is released.
- Names: the game names many Crossroads things nowhere under their own ids. The shades are named in keyword tooltips (`Broker` Wretched Broker, `Statistican` Record Keeper, `Historian` Learned Sage, `Bartender` Spirit Mixer, `MusicPlayer` Music Maker), stations by their screen titles (`QuestLogScreen_Title`, `GhostAdminScreen_Title`), the altar by `CardTable`, Skelly's Fear trophies by the banners shown when each is erected (`SkellyStatue_Unlocked_Subtitle_0N`), and objects a Dora cosmetic places by that cosmetic (`WorldUpgradeData`'s `ActivateIds`: "Statue, Abandoned", "Bust, Hypnos"). The rest (benches, the mailbox, the keepsake rack, the hot springs, the Fountain of the Dead, the eavesdropping shades) have mod names. Skelly is an enemy to the game (the training target) and a character; the Dream door is open in a save that has entered a dream run (`DreamRunsUnlocked`).
- Dora moves between fixed spots in the main grounds (`DoraTeleportHub`: the tent 583650, the main grounds 560665, the Taverna 742268 once restored), each opening her shop on that area's section; the Cosmetics column lists the spots.
- Gateways: teleporting to Dora's Taverna spot did not move her. The game tracks a few areas by the player crossing a gateway (a repeating distance trigger on a group of points) rather than by position: the main grounds' west and east sides, the tent's doorway, the altar, the overlooks, the floors after the Tartarus boss; nothing else in the game uses such pairs. The engine watches the player's position, so a teleport does fire triggers at the landing (checked: a teleport onto a west-side gateway point set `OnWestSide` and moved Dora to the Taverna at once); it only jumps over a gateway between. A teleport from one side of a pair to the other now stops on the far side's nearest gateway point for 0.1 seconds first. Not yet heard in the game.
- Not yet: hazards at the landing spot (lava, traps) are not checked; the run's rooms are untested.
