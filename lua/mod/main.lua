-- The mod's entry point, loaded by the Lua host (lua/host/host.lua), which
-- calls load(host) once, tick(dt) every frame, and dispose() before a
-- reload or after a failed load. Dispose must undo everything load set up
-- outside the module (wraps go with the host's handlers; native state such
-- as swallowed keys is undone here), or a reload doubles it.
--
-- The tick runs one ordered pipeline: language, input, then the systems
-- later phases add (screens, world, audio).

local json = require("core.json")
local language = require("mod.language")
local locale = require("core.locale")
local log = require("core.log")
local input = require("mod.input")
local native = require("mod.native")
local settings = require("mod.settings")
local speech = require("mod.speech")

local main = {}

function main.load()
    log.set_sink(function(line)
        native.log(line)
    end)
    language.load()
    settings.load()
    input.load()
    speech.load(input)
    log.info("module loaded")
end

function main.tick()
    language.tick()
    input.tick()
end

function main.dispose()
    input.dispose()
end

function main.describe()
    return "language: " .. locale.language() .. "\n" .. input.describe()
end

-- Development requests from the dev server: "action" with an action id;
-- "setting" with nothing (list all), a path (show one), or a path and a
-- JSON value (set it).
function main.dev(kind, argument)
    if kind == "action" then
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
