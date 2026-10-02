-- The C++ menus: each focus event the native layer reports is spoken as a
-- control, its value read live from the game's config.

local ui = dofile("tests/ui.lua")

ui.TEXT.MusicVolume = { "Music Volume" }
ui.TEXT.AttackTurbo = { "Auto-Fire" }
ui.TEXT.TurboStyle_Hold = { "Hold", "Hold {TB} to strike repeatedly." }
ui.TEXT.TurboStyle_Off = { "Off" }
ui.TEXT.MonoSound = { "Mono Sound", "Audio plays back in one audio channel." }
ui.TEXT.PauseScreen_Resume = { "Continue", "close this screen and proceed." }
ui.TEXT.Menu_PressAnyKey = { "Press Any Key or Button" }

local function setup()
    local sim = ui.setup()
    sim.config = { MusicVolume = 0.30000001192093, AttackTurbo = "TurboStyle_Hold", MonoSound = false }
    sim.controls = "AttackTurbo\t{TB}\t130\t\t56\t\n"
    sim.G.GetConfigOptionValue = function(args)
        return sim.config[args.Name]
    end
    sim.menu = {}
    sim.G.Hades2AccessNative.menu_events = function()
        local text = table.concat(sim.menu, "\n")
        sim.menu = {}
        return text
    end
    return sim
end

local function focus(sim, ...)
    sim.menu = { table.concat({ "focus", ... }, "\t") }
    sim.spoken = {}
    sim.host.tick(0.016, 0)
end

test("a value is read as the control shows it, not as it is stored", function()
    local sim = setup()
    sim.config.EasyModeResistanceCap = 0.80000001192093
    focus(sim, "numbox", "OptionNumBox", "EasyModeResistanceCap", "God Mode Limit", "EasyModeResistanceCap", "80%")
    eq(sim.spoken, { "! God Mode Limit, choice, 80%" })
end)

test("a slider whose text native could not read is named by its option and read as a percentage", function()
    local sim = setup()
    focus(sim, "slider", "MusicVolumeSlider", "MusicVolume", "", "", "")
    eq(sim.spoken, { "! Music Volume, slider, 30%" })
end)

test("a toggle reads on or off and its option's description", function()
    local sim = setup()
    focus(sim, "button", "MonoSoundButton", "MonoSound", "Mono Sound", "MonoSound", "")
    eq(sim.spoken, { "! Mono Sound, toggle, off, Audio plays back in one audio channel." })
end)

test("a change to a choice reads the new choice, with its help when it has one", function()
    local sim = setup()
    focus(sim, "numbox", "AttackTurboBox", "AttackTurbo", "Auto-Fire", "AttackTurbo", "Hold")
    sim.config.AttackTurbo = "TurboStyle_Off"
    sim.menu = { "value\tnumbox\tAttackTurboBox\tAttackTurbo\tAuto-Fire\tAttackTurbo\tOff" }
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken], "! Off")
    sim.config.AttackTurbo = "TurboStyle_Hold"
    sim.menu = { "value\tnumbox\tAttackTurboBox\tAttackTurbo\tAuto-Fire\tAttackTurbo\tHold" }
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken], "! Hold, Hold Left Control to strike repeatedly.")
end)

test("entering edit mode rereads the value, with a choice's help; leaving it is silent", function()
    local sim = setup()
    focus(sim, "numbox", "AttackTurboBox", "AttackTurbo", "Auto-Fire", "AttackTurbo", "Hold")
    sim.menu = { "edit\tnumbox\tAttackTurboBox\tAttackTurbo\tAuto-Fire\tAttackTurbo\tHold" }
    sim.spoken = {}
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! Hold, Hold Left Control to strike repeatedly." })
    sim.menu = { "done\tnumbox\tAttackTurboBox\tAttackTurbo\tAuto-Fire\tAttackTurbo\tHold" }
    sim.host.tick(0.016, 0)
    eq(#sim.spoken, 1)
    focus(sim, "slider", "MusicVolumeSlider", "MusicVolume", "Music Volume", "MusicVolume", "30%")
    sim.menu = { "edit\tslider\tMusicVolumeSlider\tMusicVolume\tMusic Volume\tMusicVolume\t30%" }
    sim.spoken = {}
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! 30%" })
end)

test("a button reads its text and the description of the text id it shows", function()
    local sim = setup()
    focus(sim, "button", "ResumeButton", "", "Continue", "PauseScreen_Resume", "")
    eq(sim.spoken, { "! Continue, button, close this screen and proceed." })
end)

test("a value the config cannot give falls back to the text shown", function()
    local sim = setup()
    focus(sim, "dropdown", "ResolutionDropdown", "Resolution", "Resolution", "", "1920 x 1080")
    eq(sim.spoken, { "! Resolution, choice, 1920 x 1080" })
end)

test("at the main menu, Backspace and the side arrows are given to the game as Escape, A and D", function()
    local sim = setup()
    sim.G.GameState = nil
    local pressed = {}
    sim.G.Hades2AccessNative.press_key = function(code)
        pressed[#pressed + 1] = code
    end
    sim.host.tick(0.016, 0)
    for _, code in ipairs({ 51, 123, 124 }) do
        sim.events = { "key " .. code .. " down 0 0" }
        sim.host.tick(0.016, 0)
    end
    eq(pressed, { 53, 0, 2 })
    ok(sim.swallowed:find("k123:0", 1, true), sim.swallowed)
end)

test("in play, with no menu up, the arrows and Backspace are the game's", function()
    local sim = setup()
    sim.host.tick(0.016, 0)
    ok(not sim.swallowed:find("k123", 1, true) and not sim.swallowed:find("k51", 1, true), sim.swallowed)
end)

test("a choice whose option has no description reads its current choice's help", function()
    local sim = setup()
    focus(sim, "numbox", "AttackTurboBox", "AttackTurbo", "Auto-Fire", "AttackTurbo", "Hold")
    eq(sim.spoken, { "! Auto-Fire, choice, Hold, Hold Left Control to strike repeatedly." })
end)

test("a toggle's change is followed through its config option", function()
    local sim = setup()
    focus(sim, "button", "MonoSoundButton", "MonoSound", "Mono Sound", "MonoSound", "")
    sim.config.MonoSound = true
    for _ = 1, 6 do
        sim.host.tick(0.016, 0)
    end
    eq(sim.spoken[#sim.spoken], "! on")
end)

test("value reports for other controls, or that change nothing, are not spoken", function()
    local sim = setup()
    focus(sim, "numbox", "AttackTurboBox", "AttackTurbo", "Auto-Fire", "AttackTurbo", "Hold")
    sim.spoken = {}
    for _ = 1, 10 do
        sim.menu = {
            "value\tslider\tOptionSlider\tBrightness\tBrightness\tBrightness\t50%",
            "value\tnumbox\tAttackTurboBox\tAttackTurbo\tAuto-Fire\tAttackTurbo\tHold",
        }
        sim.host.tick(0.016, 0)
    end
    eq(sim.spoken, {})
end)

local function ticks(sim, count)
    for _ = 1, count do
        sim.host.tick(0.016, 0)
    end
end

test("a key binding row reads its control and what it is bound to on the device in use", function()
    local sim = setup()
    sim.controls = "Rush\t{RU}\t32,129\t\t50\t\nAttack2\t{A2}\t\t0\t52\t\n"
    focus(sim, "remap", "controlButton3", "Rush", "Dash", "", "")
    eq(sim.spoken, { "! Dash, button, Space, Left Shift" })
    focus(sim, "remap", "controlButton4", "Attack2", "Attack", "", "")
    eq(sim.spoken, { "! Attack, button, Left Mouse Button" })
    sim.gamepad = true
    focus(sim, "remap", "controlButton3", "Rush", "Dash", "", "")
    eq(sim.spoken, { "! Dash, button, A" })
end)

test("while a row waits for its key, the prompt is read and the mod takes no keys", function()
    local sim = setup()
    sim.G.GameState = nil
    sim.controls = "Rush\t{RU}\t32\t\t50\t\n"
    focus(sim, "remap", "controlButton3", "Rush", "Dash", "", "")
    ticks(sim, 6)
    ok(sim.swallowed:find("k123:0", 1, true), sim.swallowed)
    sim.controls = "Rush\t{RU}\t32\t\t50\tremap\n"
    sim.spoken = {}
    ticks(sim, 7)
    eq(sim.spoken, { "! Press Any Key or Button" })
    eq(sim.swallowed, "")
    sim.controls = "Rush\t{RU}\t81\t\t50\t\n"
    sim.spoken = {}
    ticks(sim, 7)
    eq(sim.spoken, { "! Q" })
    ok(sim.swallowed:find("k123:0", 1, true), sim.swallowed)
end)

test("a control glyph in game text is spoken as what the game draws for it", function()
    local sim = setup()
    sim.controls = "Use\t{I}\t69\t\t55\t\nAttack2\t{A2}\t81\t0\t52\t\n"
    focus(sim, "button", "HelpButton", "", "Press {I} or {A2}", "", "")
    eq(sim.spoken, { "! Press E or Q, button" })
    sim.config.UseMouse = true
    focus(sim, "button", "HelpButton", "", "Press {I} or {A2}", "", "")
    eq(sim.spoken, { "! Press E or Left Mouse Button, button" })
    sim.gamepad = true
    focus(sim, "button", "HelpButton", "", "Press {I} or {A2}", "", "")
    eq(sim.spoken, { "! Press Right Bumper or X, button" })
end)

test("a save slot reads its number, summary and God Mode, and its delete button names the slot", function()
    local sim = setup()
    local slots = { { true, true, "God Mode" }, { true, false, "God Mode" }, { false, false, "God Mode" } }
    sim.G.Hades2AccessNative.save_slot = function(index)
        return table.unpack(slots[index])
    end
    local summary = "region: \\n {#NameHighlightFormat}EREBUS \\break 30  \\break 30 nights: \\n "
        .. "{#NameHighlightFormat}128 \\break 30  \\break 30 "
    focus(sim, "button", "ProfileButton", "Profile1", summary, "", "", "1")
    eq(sim.spoken, { "! Slot 1, region: EREBUS. nights: 128, God Mode: on, button" })
    focus(sim, "button", "ProfileButton", "Profile2", summary, "", "", "2")
    eq(sim.spoken, { "! Slot 2, region: EREBUS. nights: 128, God Mode: off, button" })
    focus(sim, "button", "ProfileButton", "", "( Empty Save Slot )", "", "", "3")
    eq(sim.spoken, { "! Slot 3, ( Empty Save Slot ), button" })
    focus(sim, "button", "DeleteButton", "", "", "", "", "1")
    eq(sim.spoken, { "! Delete slot 1, button" })
end)

test("a focus move to a component that names nothing is silent", function()
    local sim = setup()
    focus(sim, "button", "", "", "", "", "")
    eq(sim.spoken, {})
end)

test("the first focus on a new screen is spoken once it holds, so a passing one is not", function()
    local sim = setup()
    sim.time = 10
    focus(sim, "button", "PlayGameButton", "", "Play", "", "", "0", "a1")
    eq(sim.spoken, {})
    sim.time = 10.2
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! Play, button" })
    focus(sim, "button", "SettingsButton", "", "Options", "", "", "0", "a1")
    eq(sim.spoken, { "! Options, button" })
    focus(sim, "button", "ConfirmButton", "", "OK", "", "", "0", "b2")
    sim.time = 10.25
    focus(sim, "button", "ProfileButton", "", "( Empty Save Slot )", "", "", "3", "c3")
    sim.time = 10.3
    sim.host.tick(0.016, 0)
    eq(sim.spoken, {})
    sim.time = 10.4
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! Slot 3, ( Empty Save Slot ), button" })
end)


test("a new screen's text is read before its focus, and text it changes later is read", function()
    local sim = setup()
    sim.time = 10
    sim.menu_texts = "TitleText\t\tPaused\nDescriptionBox\tPauseScreen_Resume\tclose this screen and proceed.\n"
    focus(sim, "button", "ResumeButton", "", "Continue", "PauseScreen_Resume", "", "0", "a1")
    sim.time = 10.2
    ticks(sim, 1)
    eq(sim.spoken, { "! Paused, Continue, button, close this screen and proceed." })
    sim.spoken = {}
    sim.menu_texts = "TitleText\t\tPaused\nLastSaveTimeHint\tPauseScreen_GiveUp_DeathArea\tthe night is young and cannot be undone.\n"
    ticks(sim, 6)
    eq(sim.spoken, { "the night is young and cannot be undone." })
    sim.spoken = {}
    ticks(sim, 6)
    eq(sim.spoken, {})
end)

test("the save slots' God Mode labels are not read as the screen's text", function()
    local sim = setup()
    sim.G.Hades2AccessNative.save_slot = function()
        return true, true, "God Mode"
    end
    sim.time = 10
    sim.menu_texts = "TitleText\t\tchoose a save slot\nEasyModeLabel\tProfileScreen_InProgressSave_EasyMode\tGod Mode\n"
        .. "EasyModeLabel\tProfileScreen_InProgressSave_EasyMode\tGod Mode\n"
    focus(sim, "button", "ProfileButton", "Profile1", "nights: 127", "", "", "1", "c3")
    sim.time = 10.2
    ticks(sim, 1)
    eq(sim.spoken, { "! choose a save slot, Slot 1, nights: 127, God Mode: on, button" })
end)

test("a dialog's message is read with its first button", function()
    local sim = setup()
    sim.time = 10
    sim.menu_texts = "TitleText\t\tQuit for Now?\nPromptText\t\tYou will return to the Main Menu.\n"
    focus(sim, "button", "ConfirmButton", "", "OK", "", "", "0", "d4")
    sim.time = 10.2
    ticks(sim, 1)
    eq(sim.spoken, { "! Quit for Now?, You will return to the Main Menu., OK, button" })
end)

test("a screen reopened is new again: its text comes before its focus", function()
    local sim = setup()
    sim.time = 10
    sim.menu_texts = "TitleText\t\tPaused\n"
    focus(sim, "button", "ResumeButton", "", "Continue", "", "", "0", "a1")
    sim.time = 10.2
    ticks(sim, 6)
    sim.menu_texts = nil
    ticks(sim, 6)
    sim.menu_texts = "TitleText\t\tPaused\n"
    focus(sim, "button", "ResumeButton", "", "Continue", "", "", "0", "a1")
    eq(sim.spoken, {})
    sim.time = 10.4
    ticks(sim, 1)
    eq(sim.spoken, { "! Paused, Continue, button" })
end)

test("text about the focused item follows it, the screen's own text comes first", function()
    local sim = setup()
    sim.time = 10
    sim.menu_texts = "TitleText\t\tPaused\nLastSaveTimeHint\t\tprogress saved 27 minutes ago.\n"
    focus(sim, "button", "ExitButton", "", "Quit", "", "", "0", "a1")
    sim.time = 10.2
    ticks(sim, 1)
    eq(sim.spoken, { "! Paused, Quit, button, progress saved 27 minutes ago." })
end)

test("controller buttons are named as the pictures the game draws", function()
    local sim = setup()
    sim.gamepad = true
    sim.controls = "Use\t{I}\t69\t\t50\t\nStart\t{ST}\t0\t\t44\t\n"
    sim.config.ControlsStyle = "ControlsStyle_Auto"
    sim.gamepad_type = 2
    focus(sim, "button", "HelpButton", "", "Press {I} or {ST}", "", "", "")
    eq(sim.spoken, { "! Press A or Menu, button" })
    sim.gamepad_type = 7
    focus(sim, "button", "HelpButton", "", "Press {I} or {ST}", "", "", "")
    eq(sim.spoken, { "! Press Cross or Options, button" })
    sim.config.ControlsStyle = "ControlsStyle_TypeC"
    focus(sim, "button", "HelpButton", "", "Press {I} or {ST}", "", "", "")
    eq(sim.spoken, { "! Press A or Plus, button" })
    sim.config.ControlsStyle = "ControlsStyle_Auto"
    sim.gamepad_type = 1
    focus(sim, "button", "HelpButton", "", "Press {I} or {ST}", "", "", "")
    eq(sim.spoken, { "! Press A or Start, button" })
end)

