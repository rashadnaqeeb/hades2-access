-- The C++ menus: each focus event the native layer reports is spoken as a
-- control, its value read live from the game's config.

local ui = dofile("tests/ui.lua")

ui.TEXT.MusicVolume = { "Music Volume" }
ui.TEXT.AttackTurbo = { "Auto-Fire" }
ui.TEXT.TurboStyle_Hold = { "Hold", "Hold {TB} to strike repeatedly." }
ui.TEXT.TurboStyle_Off = { "Off" }
ui.TEXT.MonoSound = { "Mono Sound", "Audio plays back in one audio channel." }
ui.TEXT.PauseScreen_Resume = { "Continue", "close this screen and proceed." }

local function setup()
    local sim = ui.setup()
    sim.config = { MusicVolume = 0.30000001192093, AttackTurbo = "TurboStyle_Hold", MonoSound = false }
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
    eq(sim.spoken[#sim.spoken], "! Hold, Hold to strike repeatedly.")
end)

test("entering edit mode rereads the value, with a choice's help; leaving it is silent", function()
    local sim = setup()
    focus(sim, "numbox", "AttackTurboBox", "AttackTurbo", "Auto-Fire", "AttackTurbo", "Hold")
    sim.menu = { "edit\tnumbox\tAttackTurboBox\tAttackTurbo\tAuto-Fire\tAttackTurbo\tHold" }
    sim.spoken = {}
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! Hold, Hold to strike repeatedly." })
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
    eq(sim.spoken, { "! Auto-Fire, choice, Hold, Hold to strike repeatedly." })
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
