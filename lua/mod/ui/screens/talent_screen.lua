-- The Path of Stars (ScreenData.TalentScreen, OpenTalentScreen): the hex's
-- stars, opened by Selene's offering (TalentDrop) to spend points, and
-- read-only from the boon tray's Info on the hex.
--
-- The stars are CurrentRun.Hero.SlottedSpell.Talents: tiers (the game's
-- columns, 6 or 7), each a table of stars keyed by row (rows are sparse
-- and Nacelle's start at 0). One of four layouts is picked when the hex is
-- taken (SpellTalentData.TalentTreeStructures). A star links forward
-- (LinkTo, rows of the next tier) and back (LinkFrom, which CreateTalentTree
-- adds). Every tier 1 star can be chosen from the start, any other once a
-- star linking into it is learned, and a Bidirectional star (Nacelle's tier
-- 2) also once a star it links to is learned; UpdateTalentButtons marks a
-- star that can be chosen Valid. So a star can have several ways in (all
-- but Maze have some), and some lead nowhere.
--
-- Each star is a component, Components["TalentObject<tier>_<row>"], whose
-- Data is the star's table. Hovering one (MouseOverTalentButton) shows its
-- details in the screen's TitleBox, RarityBox, DetailsBacking and stat line
-- boxes (SetTraitTrayDetails), read from there. Pressing one
-- (OnTalentPressed) spends a point at once, for good; with points left the
-- tree is redrawn for the next, else the screen closes. The close button
-- works only when nothing is left to choose; Backspace presses it.
--
-- Each star has a coordinate: its tier, then its place in the tier counting
-- from the top. It reads its name, coordinate, rarity, state (learned,
-- chosen on this visit, available, locked), the coordinates it leads to,
-- then its description and stat lines. The hex itself stands before tier
-- 1: its name, description and the points left.
--
-- Arrows move in a grid: up and down within a tier; right to the first
-- star the current one leads to (presentation.star_links; for one leading
-- nowhere, or with it off, the same place in the next tier, or its last
-- star); left to the same place in the tier before, or its last star.

local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local presentation = require("mod.ui.presentation")
local textboxes = require("mod.textboxes")

local adapter = { name = "TalentScreen" }

local function run()
    local current = rawget(_G, "CurrentRun")
    return type(current) == "table" and current or nil
end

local function talents()
    local current = run()
    local spell = current and type(current.Hero) == "table" and current.Hero.SlottedSpell
    return type(spell) == "table" and type(spell.Talents) == "table" and spell.Talents or nil
end

-- The stars by tier, each tier a list in row order of { x, y, row, id },
-- and the same stars by id ("<tier>_<row>", as the components are named).
local function layout(tree)
    local tiers, by_id = {}, {}
    for x, tier in ipairs(tree) do
        local rows = {}
        for row, star in pairs(type(tier) == "table" and tier or {}) do
            if type(row) == "number" and type(star) == "table" then
                rows[#rows + 1] = row
            end
        end
        table.sort(rows)
        local list = {}
        for y, row in ipairs(rows) do
            local star = { x = x, y = y, row = row, id = x .. "_" .. row }
            list[y] = star
            by_id[star.id] = star
        end
        tiers[x] = list
    end
    return tiers, by_id
end

local function data_of(tree, star)
    return tree[star.x][star.row]
end

-- The stars of tier x at these rows, top first.
local function stars_at(by_id, x, rows)
    local stars, seen = {}, {}
    for _, row in pairs(type(rows) == "table" and rows or {}) do
        local star = by_id[x .. "_" .. tostring(row)]
        if star and not seen[star] then
            seen[star] = true
            stars[#stars + 1] = star
        end
    end
    table.sort(stars, function(a, b)
        return a.y < b.y
    end)
    return stars
end

local function leads_to(tree, by_id, star)
    return stars_at(by_id, star.x + 1, data_of(tree, star).LinkTo)
end

local function coordinate(star)
    return message.t("talent.coordinate", { x = star.x, y = star.y })
end

local function coordinates(stars)
    local list = {}
    for i, star in ipairs(stars) do
        list[i] = coordinate(star)
    end
    return message.join("list", table.unpack(list))
end

local function component_of(screen, star)
    local component = (screen.Components or {})["TalentObject" .. star.id]
    return type(component) == "table" and component or nil
end

local function learned(data)
    return data.Invested == true or data.QueuedInvested == true
end

local function state_of(component, data)
    if data.Invested then
        return message.t("talent.learned")
    elseif data.QueuedInvested then
        return message.t("talent.chosen")
    elseif component and component.Valid then
        return message.t("talent.available")
    end
    return message.t("state.locked")
end

-- Whether a star can be chosen now.
local function open_star(screen, tree, star)
    local component = component_of(screen, star)
    return component ~= nil and component.Valid == true and not learned(data_of(tree, star))
end

local function points(screen)
    local current = run()
    if screen.ReadOnly or not current or type(current.NumTalentPoints) ~= "number" then
        return nil
    end
    return message.t("talent.points", { n = current.NumTalentPoints + 1 })
end

local function text_of(screen, key)
    local component = (screen.Components or {})[key]
    if type(component) ~= "table" or #textboxes.lines(component.Id).visible == 0 then
        return nil
    end
    return textboxes.text(component.Id)
end

local function shown(screen, key)
    local component = (screen.Components or {})[key]
    local box = type(component) == "table" and textboxes.shown(component.Id)
    return box and textboxes.message(box) or nil, box
end

function adapter.title(screen)
    return message.join("list", text_of(screen, "TitleText"), text_of(screen, "FlavorText"), points(screen))
end

-- The star's details as the screen shows them for the hovered star, when
-- they are this star's.
local function details(screen, data, item)
    local description, box = shown(screen, "DetailsBacking")
    if not box or type(box.value) ~= "table" or box.value.Name ~= data.Name then
        return
    end
    item.data = { [box.key or "TooltipData"] = box.value }
    item.description = description
    item.rarity = shown(screen, "RarityBox")
    item.title = shown(screen, "TitleBox")
    local parts = screen.Components
    for _, pair in ipairs({ { "StatLineLeft", "StatLineRight" }, { "StatLineLeft2", "StatLineRight2" } }) do
        local left, right = parts[pair[1]], parts[pair[2]]
        local left_box = type(left) == "table" and game.visible(left) and textboxes.shown(left.Id)
        local right_box = type(right) == "table" and game.visible(right) and textboxes.shown(right.Id)
        if left_box and right_box then
            item.lines[#item.lines + 1] = textboxes.stat_line(left_box, right_box)
        end
    end
end

local function star_item(name, id)
    local screen, tree = game.screen(name), talents()
    if not screen or not tree then
        return nil
    end
    local _, by_id = layout(tree)
    local star = by_id[id]
    if not star then
        return nil
    end
    local data = data_of(tree, star)
    local item = { lines = {}, notes = {} }
    details(screen, data, item)
    local next_stars = leads_to(tree, by_id, star)
    item.name = message.join("list", item.title or message.game(tostring(data.Name)), coordinate(star))
    item.title = nil
    item.state = message.join("list", state_of(component_of(screen, star), data),
        #next_stars > 0 and message.t("talent.leads_to", { stars = coordinates(next_stars) }) or nil)
    return item
end

local function hex_item(name)
    local screen = game.screen(name)
    if not screen then
        return nil
    end
    return {
        name = text_of(screen, "SpellText"),
        value = points(screen),
        description = text_of(screen, "SpellDescription"),
        lines = {},
        notes = {},
    }
end

-- A star's control. Choosing says what became of the star, and the points
-- left when the screen stays open for more. Read-only, stars are not
-- pressed.
local function star_control(name, id, read_only)
    local fields = game.bind(name, "TalentObject" .. id, { press = not read_only })
    local press = fields.activate
    local points_before = nil
    if press then
        fields.activate = function()
            local current = run()
            points_before = current and current.NumTalentPoints
            press()
        end
        fields.feedback = function()
            local screen, tree = game.screen(name), talents()
            local star = tree and select(2, layout(tree))[id]
            if not screen or not star then
                return nil
            end
            local data = data_of(tree, star)
            local more = data.QueuedInvested and type(points_before) == "number" and points_before > 0
            return message.join("list", state_of(component_of(screen, star), data), more and points(screen) or nil)
        end
    end
    return info.control(function()
        return star_item(name, id)
    end, fields)
end

-- The first star that can be chosen, in tier order; else the first star.
local function start_star(screen, tree, tiers)
    for _, tier in ipairs(tiers) do
        for _, star in ipairs(tier) do
            if open_star(screen, tree, star) then
                return star
            end
        end
    end
    return tiers[1] and tiers[1][1]
end

local function connect_list(b, keys)
    for i, key in ipairs(keys) do
        if keys[i - 1] then
            b:connect(key, "up", keys[i - 1])
        end
        if keys[i + 1] then
            b:connect(key, "down", keys[i + 1])
        end
    end
end

local function build_grid(b, name, read_only, tree, tiers, by_id, start)
    local links = presentation.star_links()
    local key = function(star)
        return "star:" .. star.id
    end
    for x, tier in ipairs(tiers) do
        local keys = {}
        for y, star in ipairs(tier) do
            keys[y] = key(star)
            b:node(keys[y], star_control(name, star.id, read_only))
        end
        connect_list(b, keys)
        for y, star in ipairs(tier) do
            local before, after = tiers[x - 1], tiers[x + 1]
            if x == 1 then
                b:connect(key(star), "left", "hex")
            elseif before and #before > 0 then
                b:connect(key(star), "left", key(before[math.min(y, #before)]))
            end
            local next_star = links and leads_to(tree, by_id, star)[1] or nil
            if not next_star and after and #after > 0 then
                next_star = after[math.min(y, #after)]
            end
            if next_star then
                b:connect(key(star), "right", key(next_star))
            end
        end
    end
    if tiers[1] and tiers[1][1] then
        b:connect("hex", "right", key(tiers[1][1]))
    end
    return start and key(start)
end

function adapter.build(screen, b, name)
    local tree = talents()
    if not tree then
        return
    end
    local tiers, by_id = layout(tree)
    b:node("hex", info.control(function()
        return hex_item(name)
    end))
    local start = start_star(screen, tree, tiers)
    local read_only = screen.ReadOnly == true
    local start_key = build_grid(b, name, read_only, tree, tiers, by_id, start)
    if start_key then
        b:start(start_key)
    end
end

return adapter
