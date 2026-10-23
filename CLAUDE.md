# Hades 2 Access

Screen-reader accessibility mod for Hades II, for blind players on macOS (native arm64) and Windows.

History, spike results, the framework plan and the reasons behind decisions are in `docs/devlog.md`. Append dated notes there; add to this file only a durable fact, rule or trap.

## Game facts (version 1.143476)

### Engine and Lua

- Mac: one arm64 binary, not stripped; `sgg::` symbols are local, found by walking the Mach-O symbol table. Windows: `Ship\Hades2.exe` with a matching `Ship\Hades2.pdb` naming the same symbols.
- Lua 5.2, statically linked. Mac exports the C API; Windows does not, so its addresses come from the PDB. Never use the shipped `lua52.dll`.
- The `lua_State*` is in `sgg::ScriptManager::LuaInterface`. It keeps one address but is reset in place at startup and on every save load, then the loader thread re-runs every script with `sgg::ScriptManager::sIsParsingScripts` = 1 and deserializes the save. Starting a run re-runs every script without resetting, so globals survive it. In normal play Lua runs on the main thread only.
- The sandbox has no `io`, `os` or `package`. Saves use whitelists, so mod globals never reach a save. Functions that wait must run inside the game's `thread(...)`.

### Frame loop and input

- Tick: `-[MetalKitApplication update]` on Mac; the empty `PeekMessageA` pump on Windows. During loading, and while unfocused unless `RequireFocusToUpdate` is false, the frame spins at tens to hundreds of thousands of calls a second.
- Keyboard: AppKit events on Mac, window messages on Windows. Gamepad: the engine polls `SDL_GameControllerGetButton` and `GetAxis` every frame; d-pad up and down are buttons 11 and 12, the left stick axes 0 and 1. Key codes are the platform's own (Mac virtual key codes, Windows `VK_*`). The game's menus move with W, A, S and D.
- The engine's `OnKeyPressed` is off in shipping builds; mod keys come from native capture.

### Lua screens

- Open screens are in `ActiveScreens`, ordered by `ActiveScreenOrder`; see `OnScreenOpened` (`UILogic.lua:599`), `GetTopScreen` (`:625`), `HandleScreenInput` (`:883`). Scrolling lists (Codex, bounties) create only their visible rows.
- Lua never holds the text a screen shows: it calls `CreateTextBox({ Id = component, Text = textId, UseDescription, LuaKey, LuaValue })` and later `ModifyTextBox` on the component's id, and the engine fills placeholders from `LuaValue`. Values can be rolled at creation (a boon's bonus level), so the mod records these calls (`mod/textboxes.lua`) instead of recomputing.
- `GetDisplayName` gives only an entry's display name; descriptions come from the native `game_text`, read from `Content/Game/Text`. Other languages lack the 782 `OverwriteLocalization` entries, shown in English.

### C++ menus

- Main menu, pause, settings, key mapping, save and load, and language are C++ `sgg::MenuScreen`s (`Content/Game/GUI/*.sjson`). Focus is caught by replacing virtual `OnSelected`, entry 22, in the tables of `GUIComponentButton`, `Slider`, `NumBox`, `Dropdown`, `KeyMappingScreen::RemappableButtonComponent` and `GUIComponent`.
- Their offsets, the same on both platforms, are in `native/core/src/menus.rs` and `controls.rs`.

### World

- Exits `MapState.OfferedExitDoors` (`ReadyToUse` when unlocked; `door.Room.ChosenRewardType`); enemies and NPCs `ActiveEnemies`; obstacles and rewards `MapState.ActiveObstacles`. Filter with `IsUseable({ Id = id })`: most obstacles with `UseText` are scenery. The hero is `CurrentRun.Hero.ObjectId`.
- "Can the player use this from here": `OnActiveUseTarget` / `OnActiveUseTargetLost`, or `SessionMapState.ActiveUseTarget`. `GetUseTargetId({})` is the UI cursor's target, not the world's.
- Text in the world: the use prompt is drawn by `ShowUseButton` (from `GetUseText`) on `ScreenAnchors.UsePrompts[id]`, and not while a screen is open; floating pop-ups go through `InCombatTextArgs`, `FlyTextToUI` (resources gained) and `PopOverheadText` (resources spent, Life restored); a lasting label (the mailbox's timer, a chat bubble) is text on a `BlankObstacle` spawned with `DestinationId` = its thing.
- `Teleport({ Id = hero, OffsetX = x, OffsetY = y })` with no destination is absolute. `GetLocation`, `GetDistance`, `HasLineOfSight`, `IsLocationBlocked` work from Lua. `GetMapName` does not exist.

### Text and audio

- Text: `Content/Game/Text/<lang>/*.sjson`, 15 languages, markup `{#Format}`, `{$Keywords.X}`, `{!Icons.X}`, glyphs like `{I}` (counts in `recon/out/text_brace_codes.txt`). `GetDisplayName{ Text = key }`, `GetLanguage({})`.
- FMOD Studio. `PlaySound({ Name = event, Id = objectId })` returns an id or 0, and an id is not proof of sound: an event may load only where it can appear. Events are listed in `Content/Audio/GUIDs.txt`. The core system is `sgg::AudioManager::mFmodCoreSystemPtr`. The listener is the camera (`mListenerLocation`, 500 units up), placed at (x, height, -y) for world (x, y).

## Code layout

- `native/`: Rust. `loader` (shared) with `macos` and `windows` is the permanent loader: every hook, symbol lookup, the dev socket, and loading the core. `core` is a separate library holding every capability, loaded from a fresh copy (in the install directory's `loaded/` folder) and replaced by `/reload`. They meet only through `common/src/abi.rs`; change `ABI_VERSION` with any change there. Only loader changes need a relaunch.
- `lua/host/host.lua`: the Lua host, permanent in each Lua environment: keeps wraps of game functions (each installed once, forwarding to the current module's handlers, reinstalled when the game re-runs its scripts) and loads, reloads and disposes the module.
- `lua/core/`: pure Lua with no game or native references (json, text cleaner, game text filling, locale and plural rules, Message, settings, keys, input actions, and `graph/`: the navigation graph, cursor, announcer and control types), unit-tested. `lua/mod/`: the module, entered at `mod/main.lua` (`load`, `tick`, `dispose`). Module files load with `require("core.text")`, each in its own environment over `_G`.
- `lua/mod/ui/`: `screens.lua` picks the screen with the cursor and owns the navigator; `screens/` holds one adapter per game screen, with `fallback.lua` for the rest (and `fallback.buttons` for an adapter's plain buttons); `game.lua` finds, hovers and presses components (`game.bind` ties a control to one); `info.lua` turns any game thing (boon, keepsake, card) into an item whose control speaks all of it; `run_status.lua` reads the run's HUD (Life, Magick, Gold and the rest) for the boon tray's Status tab; `trait.lua` reads a boon from its text boxes; `presentation.lua` holds how the UI speaks, where the readout settings go; `menus.lua` follows the C++ menus. `lua/mod/controls.lua` names the game's controls and what they are bound to, for key binding rows and glyphs in text.
- `locale/<lang>/<table>.json`: the mod's strings; `docs/translating.md` is how Claude translates them, `scripts/locale-status.sh` reports problems and missing keys per language, and `tests/translations_test.lua` fails on any problem. `tests/`: Lua unit tests; `tests/sim.lua` simulates the game and `tests/ui.lua` holds the screen fixtures, with one test file per screen adapter.

## Paths

- `recon/out/` (gitignored): dumps from the Mac binary; `recon/out/windows/`: the Windows binaries, PDB and dumps. Regenerate from game files; never commit.
- `reference/` (gitignored, `scripts/fetch-reference.sh`): Hell2Modding (only as a record of Windows offsets and symbols), the Hades II Lua fork, ModUtil, ENVY, the mod template, two other mods.

### Mac

- Game (default Steam library): `~/Library/Application Support/Steam/steamapps/common/Hades II/Hades II.app/Contents`; Lua in `Resources/Content/Scripts`, text in `Resources/Content/Game/Text`.
- Game log, saves, settings and the mod's logs (`hades2access.log`, `hades2access-launcher.log`): `~/Library/Application Support/Supergiant Games/Hades II/`.
- Mod install directory: `~/Library/Application Support/Hades2Access/` (`libhades2access.dylib` the loader, `libhades2access_core.dylib`, `lua`, `locale`, `libprism.dylib`, `prism-plugins`, `devserver.enable`). Nothing the game loads may live under `~/Documents` (macOS privacy protection blocks it).
- Mod settings: `hades2access-settings.json` beside the game's saves (flat dotted keys).

### Windows

- Game (default Steam library): `C:\Program Files (x86)\Steam\steamapps\common\Hades II`, running `Ship\Hades2.exe`.
- Game log, saves, settings: `%USERPROFILE%\Saved Games\Hades II`.
- Mod: `Ship\winmm.dll`, the loader (delete it to uninstall), and `Hades2Access` beside `Ship` (`hades2access_core.dll`, `lua`, `locale`, `prism.dll`, `prism-plugins`, `devserver.enable`, `disable-tick`, `disable-input` and `disable-menus` switches, `save-backups`).

## Build and run

### Mac

- Setup: `.env` from `.env.example` with `PRISM_DYLIB`; Steam launch options `<repo>/scripts/macos/Hades2Access.app %command%` (absolute path).
- `scripts/macos/deploy.sh` builds with the dev server and installs native code, Lua and string tables; safe while the game runs. `scripts/dev.sh reload` deploys and applies it to the running game.
- `scripts/macos/backup-saves.sh` backs up the save folder.

### Windows

- Setup: Rust with `x86_64-pc-windows-msvc` and the VS build tools; linking uses `rust-lld` from `native/.cargo/config.toml` (cargo must run inside `native/`). `prism.dll` 0.18.1+ in the install directory or `PRISM_DLL` in `.env`.
- `scripts/windows/deploy.sh` from Git Bash; safe while the game runs. Launch from Steam with no options.
- Work done on the Mac that Windows still needs, and whether the VM or a real Windows machine can do each part, is in `docs/windows-todo.md`; add to it whenever a change is Mac-only or untested on Windows.
- The Windows build can be read from the Mac: `objdump` disassembles `recon/out/windows/Hades2.exe`, with function addresses from `hades2_publics.txt` (section 1 starts at 0x140001000).
- `scripts/windows/backup-saves.sh` backs up the save folder, with the game closed.

### Both

- Lint in `native/`: `cargo clippy --release --features devserver`, warning-free with and without the feature, and also for the other platform's target (`--target x86_64-pc-windows-msvc` on Mac, `--target aarch64-apple-darwin` on Windows).
- `scripts/test.sh [files]`: the Lua unit tests under stock Lua 5.2.4, built once into `target/lua52` (the game's Lua fork cannot run outside the game). Test files are `tests/*_test.lua`, calling `test(name, fn)` with `eq`, `ok`, `fails`; modules load as in the game, without `io`, `os` or `package`.
- `/audit` (`.claude/commands/audit.md`) audits the whole codebase.

## The dev loop

- The user launches the game from Steam. Claude does not launch or quit it.
- `scripts/dev.sh health | log | eval 'lua' | eval - | reload [force] | module | speech [N] | input | action ID | setting [PATH [JSON]] | gui | world | teleport ID | swallow SPEC | press-key | press-button | screenshot [FILE]` (each described in the script; `screenshot` captures the game's window on the Mac, to look at where the player stands). The server is loopback port 8790, in builds with the `devserver` feature and only when `devserver.enable` exists. Eval waits for the Lua gate.
- `reload` replaces whatever changed: the native core, the Lua host, the module (with its string tables). It refuses unchanged files; `reload force` reloads the module anyway. A changed loader is reported and needs a relaunch.
- Set up test situations with the game's own functions (open screens, spawn loot, start runs; see `scripts/spikes/`), then tell the user what is on screen and which keys to press.
- Injected keys act only while the game window is active.

## Rules

- Native code provides capabilities; Lua owns behavior.
- Native code enters Lua only through the gate in `native/core/src/lua.rs`, from the main-thread tick. The only other Lua C API use is inside bridge functions, on the state Lua called them with. Every Prism call goes through the speech thread.
- Hook as lightly as possible: Lua wraps, then method or import replacement, then virtual-table patches. Inline code patching is a last resort.
- Activate game elements through the game's own handlers, with their sounds and guards.
- Read game state live; never cache it. Never hold a game object or a graph node across frames: hold an id or key and resolve it when used.
- Speech does not interrupt by default; focus moves and immediate key feedback interrupt.
- Every string the mod speaks comes from the locale string tables (`locale/<lang>/<table>.json`, looked up by key, English always the fallback). Game text is passed through, never re-translated. Debug output is the only exception.
- Never ship content derived from Supergiant's files; generate it on the player's machine.
- Isolate errors at every entry point with `xpcall` and a logged traceback.
- Lua looks native functions up in `Hades2AccessNative` at each call (`mod/native.lua`); a reloaded core replaces the table.
- Mod strings are as short as they can be while staying clear: "1 point left", not "1 point to spend"; no filler words.
- Compose speech with `core.message` (join, variables); call `resolve()` only where text is spoken or logged.
- Join speech with a punctuation name (`message.join("list", ...)` or `"words"`), never a literal separator: each language's `punctuation.json` says how it joins (Chinese lists with "，" and puts no space between words). A count in a mod string is a plural template, `{n} {n|boon|boons}`, with the forms `core.plural` gives each language.
- In Lua patterns over text, never use `%s`, `%a`, `%w`, `%c`, `%p`, `%u` or `%l`: they depend on the C locale, and `%s` matched byte 0xA0 inside UTF-8 letters on macOS. Use explicit byte classes.
- Match audio levels by ear, not by meter.
- Record every spike's result, pass or fail, in `docs/devlog.md`.

## Traps

- A missed `dispose` step shows up as doubled speech or audio after a reload. In the native core, that means a thread or effect its `shutdown` leaves running.
- Game sound events must be loaded everywhere they play.
- A script error while a room loads shows as "Corrupted Save Data", offering to restore a backup (which can roll the save back days). The save file is usually fine: dismiss it with Cancel, never OK. Forcing a room out of its route (`scripts/spikes/goto-room.lua`) can cause one.
