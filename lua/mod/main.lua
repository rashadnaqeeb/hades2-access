-- The mod's entry point, loaded by the Lua host (lua/host/host.lua), which
-- calls load(host) once, tick(dt) every frame, and dispose() before a
-- reload or after a failed load. Dispose must undo everything load set up
-- outside the module (wraps go with the host's handlers; native state such
-- as swallowed keys is undone here), or a reload doubles it.
--
-- The tick runs one ordered pipeline: language, the C++ menus, screens
-- (which decide the live input categories), input, then the systems later
-- phases add (world, audio). Each stage runs under the host's error guard
-- on its own, so a failing stage (a broken screen) never stops the others
-- (the keys).

local gametext = require("mod.gametext")
local json = require("core.json")
local language = require("mod.language")
local locale = require("core.locale")
local log = require("core.log")
local message = require("core.message")
local input = require("mod.input")
local menus = require("mod.ui.menus")
local native = require("mod.native")
local presentation = require("mod.ui.presentation")
local screens = require("mod.ui.screens")
local settings = require("mod.settings")
local speech = require("mod.speech")
local textboxes = require("mod.textboxes")
local world_floating = require("mod.world.floating")
local world_list = require("mod.world.list")
local world_prompts = require("mod.world.prompts")

local main = {}

local host = nil

-- The tick's stages, in order.
local STAGES = {
    { "language tick", language.tick },
    { "menus tick", menus.tick },
    { "screens tick", screens.tick },
    { "input tick", input.tick },
}

function main.load(loading_host)
    host = loading_host
    log.set_sink(function(line)
        native.log(line)
    end)
    language.load()
    settings.load()
    input.load()
    speech.load(input)
    textboxes.load(host)
    presentation.load()
    menus.load(input)
    screens.load(input, host)
    world_list.load(input)
    world_prompts.load(host)
    world_floating.load(host)
    log.info("module loaded")
end

function main.tick()
    for _, stage in ipairs(STAGES) do
        host.call(stage[1], stage[2])
    end
end

function main.dispose()
    input.dispose()
end

function main.describe()
    return table.concat({
        "language: " .. locale.language(),
        gametext.describe(),
        textboxes.describe(),
        input.describe(),
    }, "\n")
end

-- Development requests from the dev server: "action" with an action id;
-- "setting" with nothing (list all), a path (show one), or a path and a
-- JSON value (set it); "gui" for the open screens and the focused graph;
-- "world" for the teleport list's things in the room; "teleport" with a
-- thing's id, to teleport there as the list would; "text" with a text
-- id, for its name and description as the mod speaks them.
function main.dev(kind, argument)
    if kind == "gui" then
        return screens.describe()
    elseif kind == "world" then
        return world_list.describe()
    elseif kind == "teleport" then
        return world_list.go(argument)
    elseif kind == "text" then
        return message.game(argument or ""):resolve() .. "\n" .. message.game(argument or "", { description = true }):resolve()
    elseif kind == "action" then
        return input.fire(argument)
    elseif kind == "setting" then
        local path, value = (argument or ""):match("^([^ ]*) ?(.*)$")
        if path == "" then
            local lines = {}
            for _, setting in ipairs(settings.store:all()) do
                lines[#lines + 1] = setting.path .. " = " .. json.encode(setting:get())
            end
            return table.concat(lines, "\n")
        end
        local setting = settings.store:find(path)
        if not setting then
            return "no setting " .. path
        end
        if value ~= "" then
            local decoded, err = json.decode(value)
            if decoded == nil then
                return "bad value: " .. tostring(err)
            end
            setting:set(decoded)
        end
        return setting.path .. " = " .. json.encode(setting:get())
    end
    return "unknown request " .. tostring(kind)
end

return main
