-- Reading a boon (or any trait) from the text boxes a screen drew for it.
--
-- Screens that show boons (boon choice, the boon list behind Offerings and
-- the Codex, the boon tray, shops) draw the same pieces with the boon
-- screen's text formats, in different orders. The boxes are sorted by what
-- they are, not where they come:
-- - a silent tooltip (transparent) is a note;
-- - after the description, two boxes with the same text id, the second
--   with UseDescription, are a stat line ("Damage:" "+30%");
-- - a box with UseDescription is the description (a Chaos boon has two);
-- - a rarity text ("Boon_Rare", a talent rank, the trait's custom rarity
--   name) is the kind;
-- - the trait's flavor or signoff text is the flavor;
-- - the first other text is the name, unless the screen gives one; any
--   later one is taken as flavor, then as a further line.

local message = require("core.message")
local textboxes = require("mod.textboxes")

local trait = {}

local function is_rarity(text, data)
    return text:find("^Boon_") ~= nil or text:find("^TraitLevel_Talent") ~= nil
        or (data ~= nil and text == data.CustomRarityName)
end

local function namespaces(box)
    if box.value == nil then
        return nil
    end
    return { [box.key or "TooltipData"] = box.value }
end

-- The gods a duo pairs, other than `source` (a loot name such as
-- "ZeusUpgrade"), as a Message naming them, or nil. A duo requires one boon
-- from each of its gods (TraitRequirements[name].OneFromEachSet); the game
-- names a boon's god with GetLootSourceName.
function trait.partners(name, source)
    local requirements = (rawget(_G, "TraitRequirements") or {})[name]
    local source_of = rawget(_G, "GetLootSourceName")
    local sets = type(requirements) == "table" and requirements.OneFromEachSet
    if type(sets) ~= "table" or not source_of then
        return nil
    end
    local names, seen = {}, { [source or ""] = true }
    for _, set in ipairs(sets) do
        local first = type(set) == "table" and set[1]
        local ok, god = pcall(source_of, first, { ForBoonInfo = true })
        if ok and type(god) == "string" and not seen[god] then
            seen[god] = true
            names[#names + 1] = message.game(god)
        end
    end
    if #names == 0 then
        return nil
    end
    return message.join(", ", table.unpack(names))
end

-- An item (mod.ui.info) from a component's boxes. options: name (a Message
-- when the screen draws the name elsewhere), data (the trait's table, for
-- its flavor and custom rarity texts), source (the loot name of the god
-- whose screen this is: a duo names its other god).
function trait.item(boxes, options)
    options = options or {}
    local data = options.data
    local flavor_ids = {}
    if type(data) == "table" then
        for _, field in ipairs({ "FlavorText", "SignoffText" }) do
            if type(data[field]) == "string" then
                flavor_ids[data[field]] = true
            end
        end
    end
    local item = { name = options.name, lines = {}, notes = {} }
    local descriptions = {}
    local i = 1
    while i <= #boxes do
        local box, next_box = boxes[i], boxes[i + 1]
        local text = box.text
        if box.faded or type(text) ~= "string" then
            i = i + 1
        elseif box.hidden then
            item.notes[#item.notes + 1] = textboxes.message(box)
            i = i + 1
        elseif #descriptions > 0 and next_box and next_box.text == text and not box.description
            and next_box.description and not next_box.hidden then
            item.lines[#item.lines + 1] = message.join(" ", textboxes.message(box), textboxes.message(next_box))
            i = i + 2
        else
            local msg = textboxes.message(box)
            if box.description then
                descriptions[#descriptions + 1] = msg
                item.data = item.data or namespaces(box)
            elseif is_rarity(text, data) then
                item.kind = msg
            elseif flavor_ids[text] then
                item.flavor = msg
            elseif not item.name then
                item.name = msg
                item.data = namespaces(box) or item.data
            elseif not item.flavor then
                item.flavor = msg
            else
                item.lines[#item.lines + 1] = msg
            end
            i = i + 1
        end
    end
    item.description = message.join(" ", table.unpack(descriptions))
    local base = type(data) == "table" and type(data.Name) == "string" and (rawget(_G, "TraitData") or {})[data.Name]
    if type(base) == "table" and base.IsDuoBoon then
        local partners = trait.partners(data.Name, options.source)
        if partners then
            item.kind = message.join(" ", item.kind, message.t("item.with", { names = partners }))
        end
    end
    return item
end

return trait
