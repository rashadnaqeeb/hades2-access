-- The mod's settings, saved in hades2access-settings.json beside the game's
-- saves and the mod's log. Features add their own settings to the tree when
-- they load (see core.settings); the file is read first, and settings added
-- afterwards take their saved values.

local core_settings = require("core.settings")
local log = require("core.log")
local native = require("mod.native")

local FILE = "settings.json"

local settings = {}

function settings.load()
    settings.store = core_settings.new({
        read = function()
            local text, err = native.read_data(FILE)
            if err then
                log.error("settings: cannot read: %s", tostring(err))
            end
            return text
        end,
        write = function(text)
            return native.write_data(FILE, text)
        end,
    })
    settings.store:load()
end

-- A category of the tree by dotted path, created if missing.
function settings.category(path)
    local category = settings.store.root
    for key in path:gmatch("[^.]+") do
        category = category:category(key)
    end
    return category
end

return settings
