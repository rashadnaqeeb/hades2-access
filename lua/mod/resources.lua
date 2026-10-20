-- The game's resources (Ashes, Psyche, Gold, Moon Dust ...), as the mod
-- speaks them in prices.

local gametext = require("mod.gametext")
local message = require("core.message")

local resources = {}

local function global(name)
    return rawget(_G, name)
end

-- The game's short name for a resource: its CostTextId ("Gold" for Money)
-- when it has one, else its own entry.
function resources.name(resource)
    local data = (global("ResourceData") or {})[resource]
    local short = type(data) == "table" and data.CostTextId or nil
    if type(short) == "string" and gametext.has(short) then
        return message.game(short)
    end
    return message.game(resource)
end

-- A price: each resource's amount and name ("150 Gold, 1 Ashes"), in name
-- order, or nil for none. costs: resource name -> amount.
function resources.price(costs)
    if type(costs) ~= "table" then
        return nil
    end
    local names = {}
    for name in pairs(costs) do
        names[#names + 1] = name
    end
    table.sort(names)
    local parts = {}
    for _, name in ipairs(names) do
        parts[#parts + 1] = message.t("state.price", { n = costs[name], resource = resources.name(name) })
    end
    return #parts > 0 and message.join("list", table.unpack(parts)) or nil
end

-- How much of a resource the player has, as an amount and its name.
function resources.held(resource)
    local amount = global("GetResourceAmount")
    return message.t("state.price", { n = amount and amount(resource) or 0, resource = resources.name(resource) })
end

-- Whether the player has every amount of a price (the game's HasResources).
function resources.affordable(costs)
    local has = global("HasResources")
    return has == nil or has(costs) == true
end

return resources
