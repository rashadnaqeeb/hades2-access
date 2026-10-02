-- Conversations (ScreenData.Dialog, opened by PlayTextLines).
--
-- The game shows one line at a time (DisplayTextLine), as text boxes on
-- components it makes for that line: the speaker's nameplate (NameplateId)
-- and the line itself (BackgroundId). A line added to the one shown
-- (Append) changes the line's text box in place. Each line is spoken as it
-- appears, "speaker: line" (narration has no speaker), interrupting the line
-- before: the player has moved on. An appended part is spoken alone.
--
-- Lines are spoken only while the game's Subtitles setting is on, so a
-- player who turned subtitles off hears the voice acting alone (the game
-- shows the conversation's text either way). A line with no voice (no cue,
-- or the empty cue) is spoken regardless, or it would be lost; such lines
-- often ask the question choices answer.
--
-- Lines move on with the game's own keys; the mod takes no keys while a
-- line is shown. A line can offer choices (at most two, screen.ChoiceIds,
-- not among the screen's Components), and they are buttons the cursor
-- moves between, left to right as shown. The game takes a choice only by
-- a click or by its hotkey control (the first choice's Cancel, the
-- second's Confirm; each choice's text shows its glyph), so a choice is
-- taken by pressing its control the player's way.
--
-- The screen never starts the game's input loop, so it is ready at once,
-- and the screens beneath get no cursor while it is open.

local controls = require("core.graph.controls")
local game = require("mod.ui.game")
local game_controls = require("mod.controls")
local message = require("core.message")
local speech = require("mod.speech")
local textboxes = require("mod.textboxes")

local adapter = { name = "Dialog", covers = true }

-- Whether the line the game is showing has a voice, set as the game starts
-- showing it, before its text box is made.
local voiced = true

-- The line last spoken: its component and text, so a line is spoken once.
local spoken = { id = nil, text = nil }

local function has_voice(line)
    local cue = type(line) == "table" and line.Cue or nil
    return cue ~= nil and cue ~= "/EmptyCue"
end

function adapter.load(host)
    voiced = true
    spoken = { id = nil, text = nil }
    host.wrap("DisplayTextLine", {
        before = function(_, _, line)
            voiced = has_voice(line)
        end,
    })
end

function adapter.ready()
    return true
end

-- The line's text box as shown: what it says, or nil before it is made.
local function line_box(screen)
    local boxes = textboxes.boxes(screen.BackgroundId)
    local box = boxes[#boxes]
    if box and (box.text ~= nil or box.raw ~= nil) and not box.hidden then
        return box
    end
    return nil
end

function adapter.watch(screen)
    local box = line_box(screen)
    if not box then
        return
    end
    local text = box.text or box.raw
    if spoken.id == screen.BackgroundId and spoken.text == text then
        return
    end
    spoken.id, spoken.text = screen.BackgroundId, text
    if voiced and game.option("Subtitles") == false then
        return
    end
    local line = textboxes.message(box)
    local speaker = screen.NameplateId and textboxes.text(screen.NameplateId) or nil
    if speaker and speaker:resolve() ~= "" then
        line = message.t("dialog.line", { speaker = speaker, text = line })
    end
    speech.say(line, { interrupt = true })
end

-- The choices shown, left to right: { id, hotkey } each.
local function choices(screen)
    local list = {}
    local layout = type(screen.ComponentData) == "table" and screen.ComponentData.ChoiceButtons or {}
    for index, id in ipairs(type(screen.ChoiceIds) == "table" and screen.ChoiceIds or {}) do
        local data = layout[index] or {}
        local hotkeys = type(data.Data) == "table" and data.Data.ControlHotkeys or {}
        list[#list + 1] = { id = id, hotkey = hotkeys[1], x = data.X or index }
    end
    table.sort(list, function(a, b)
        return a.x < b.x
    end)
    return list
end

function adapter.owns(screen)
    return #choices(screen) > 0
end

function adapter.build(screen, b)
    for _, choice in ipairs(choices(screen)) do
        b:add("choice" .. choice.id, controls.button({
            label = textboxes.text(choice.id),
            ref = choice.id,
            activate = function()
                if choice.hotkey then
                    game_controls.press(choice.hotkey)
                end
            end,
        }))
    end
end

return adapter
