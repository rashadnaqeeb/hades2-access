# Windows to-do

Work done and tested on the Mac that Windows still needs. Each item says where it can be done:

- VM: reading the Windows build. The game's `Hades2.exe` and its PDB dumps are copied into `recon/out/windows/`, and the Mac's `objdump` disassembles the executable, with function addresses from `hades2_publics.txt`; the Windows 11 VM (which has the game but cannot run it, with LLVM's tools in `C:\Program Files\LLVM\bin`) is needed only to make fresh dumps after a game update.
- Real machine: a Windows PC that runs the game, to see a change work in play.

Everything below is written, builds and lints for Windows, and has had its VM part done; what is left needs a real machine. One sitting can cover all of it.

## Settings menu: labels and shown values

The core reads each slider's, number box's and dropdown's label and shown value from its child text boxes (`native/core/src/menus.rs`). The offsets were confirmed in the Windows build's disassembly (2026-10-02) and the reads are on for Windows.

- Real machine: open Options; check each kind of control reads its label and the value it shows (God Mode Limit as "80%", Reticle Speed as a percentage, Default Display as the display's name).

## Settings menu: edit mode and value changes

The loader replaces `OnFocusOn`, `OnFocusOff` and `HandleInput` in the `GUIComponentNumBox` and `GUIComponentSlider` virtual tables (`native/windows/src/menus.rs`, `install_editing`). In the Windows build each table holds each function once (entries 30, 34 and 35), and `HandleInput` takes the float in `xmm2` and returns its bool in `al`, as the hook expects.

- Real machine: check the log says "edit hook installed in 6 entries"; select on a slider or choice speaks its value, and left and right speak each change once. Watch for a speech flood: `HandleInput` runs for every control on the screen every frame, and only the focused one may be read (a flood on the Mac crashed the screen reader before this was fixed; speech is now also capped at 40 messages a second).

## The game ignores the mouse

The Windows build reads the mouse from window messages (`sgg::HandleMessageMouse`, messages 0x200 to 0x20C, the position from a move's lParam), not from SDL as on the Mac. The loader's existing message hook now passes them through the core's mouse filter: a move's position is rewritten far off the window and button and wheel messages are dropped (`native/windows/src/input.rs`, `filter_mouse_message`).

- Real machine: open Options with the pointer over the middle of the screen and check it starts on the first category; switch away with Alt+Tab, move the mouse, switch back, and check focus has not moved. Check clicking does nothing.

## Keys the menus lack

Backspace goes back and the left and right arrows change a choice, given to the game as Escape, A and D through key injection (`lua/mod/ui/menus.lua`). Injection was tested on Windows in the spikes, but these keys were not.

- Real machine: in Options, check Backspace goes back, and left and right change a choice in edit mode; in play, check the arrows and Backspace are left to the game.

## Hot reload

The split between the loader and a reloadable core has not run on Windows.

- Real machine: change the core and run `scripts/dev.sh reload` with the game running; check speech, keys and the menus keep working.

## Key binding rows and control glyphs

The core reads the game's controls from `sgg::Controls::Scheme` (`native/core/src/controls.rs`) and calls `Controls::IsUsingGamepadGlyphs`; a key binding row (`RemappableButtonComponent`) names its control at + 0x5c0. The table's layout, the control's name, keys, mouse and gamepad fields (+ 0x70, + 0xa0, + 0xd8, + 0xd0, + 0xa) and the row's fields were confirmed in the Windows build's disassembly (2026-10-02); the glyph code at + 0x58 was seen only in the Mac build.

- The core opens the game's `SDL2.dll` beside `Hades2.exe` for `SDL_GameControllerTypeForIndex` (on the Mac it is found among the loaded images).
- Real machine: with a controller connected, check `scripts/dev.sh eval 'return Hades2AccessNative.gamepad_type()'` gives its SDL type (2 for an Xbox One or Series pad); run `scripts/dev.sh eval 'return Hades2AccessNative.controls()'` and check every control has a glyph code ("{I}") and its keys; open the Controls page and check rows read their action and binding, and rebinding reads the prompt and the new key; check Auto-Fire's help names its key.

## Save slots

A save slot button and its delete button are numbered by their place in the save slot screen's lists (`RemoteProfileScreen` + 0x2d0 and + 0x300, both seen in the Windows build's disassembly), found through the button's screen at + 0x5a0. A slot's God Mode is read from its label in the list at + 0x2e8 (the Windows build passes it from there to `AddSaveInfoText`, as the Mac build does).

- Real machine: choose Play and check each slot reads "Slot N", its summary and "God Mode: on" or "off" (nothing for an empty slot), and each delete button "Delete slot N".

## Menu screen text and dialogs

The core reads the focused menu screen's text boxes and, when a dialog closes, the screen beneath's selected component (`native/core/src/menus.rs`: `screen_texts`, `refocus`). The offsets (`GameScreen` + 0x48, the manager's screens at + 0x48, `MenuScreen` + 0xc8 and + 0x1b0) were confirmed in the Windows build's disassembly (2026-10-02).

- Real machine: at the main menu check no hidden text is read (the "Old Graphics Drivers" warning, unless the game shows it); open the pause menu and check "Paused" comes before the first button; press Quit and check the dialog's title and message are read; press Escape and check "Paused, Quit" is read at once; press Undo Night early in a night and check its message is read.

## The pathfinder: whether Melinoë could walk to a spot

The core calls the engine's `sgg::Pathfinder::CalcPath` (`native/core/src/path.rs`) for the teleport list's landing spots, and reads where the path ends (its first node: two 32-bit ints at the start of each 0x14-byte `PathfinderNode`), which is where Melinoë is put. Read from the Windows build's disassembly and PDB, not run: the Vector2 destination goes packed in one general register (as the engine's own call in `MoveAIPathfind::FindPath` passes it), the result comes back in `al`, the Unit's `pData` is at 0x668, and the `MoveAIData` is 0x70 bytes with its settings 4 bytes later than on the Mac. The node layout is assumed the same as the Mac's. The hero comes from `UnitManager::Get`, a public symbol. For a dash the core also sets `AlternateNodeDistance` (the settings' + 0x20, 4 bytes later on Windows like the rest), which adds long steps, and reads every node of the path to report the long ones; `CalcPath` reads it there and adds a step that far, costing 300 more, in both builds (Windows: `[r15 + 0x24]` after the first `AddNode` call, 2026-10-20).

- Real machine: in the Crossroads, `scripts/dev.sh eval` with `local h = GetLocation({ Id = CurrentRun.Hero.ObjectId }); return Hades2AccessNative.path(CurrentRun.Hero.ObjectId, h.X + 100, h.Y + 30, 72)` should give 1 and an end point within 72 units of that spot, on the hero's lattice (x a multiple of 64 from hers); a point 30000 units away should give 4. Then teleport with the list (M or d-pad down), check the log's "teleport: N stands and T on traps from M spots, K paths in X ms" lines appear with no crash, and choose the sun and moon sculpture (only reachable from one side) and check it is offered on landing. In an Oceanus room where Melinoë lands on an island (the rest room, G_Reprieve01), teleport to the fountain across the water: the log should say "dashing 320 units at a time", and `Hades2AccessNative.path(hero, x, y, 72, 320)` to a point across the water should give 1, the end point and a long step as text ("x1,y1,x2,y2").
