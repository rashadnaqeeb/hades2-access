-- The boon tray (ScreenData.TraitTrayScreen, ShowTraitTrayScreen): the
-- game's Boon Info, opened with that control during a run and from boon
-- choices and shops.
--
-- Its tabs are screen.ItemCategories, less the locked ones: Boons, Boons
-- Extra (boons past the first 28, only when there are that many), Arcana
-- and Vows. The game switches them with its MenuLeft and MenuRight
-- controls; its previous and next buttons and the tab buttons themselves
-- are left out. A switch (TraitTrayScreenShowCategory) fades the old items
-- out, waits, then makes the new ones, so the screen is held (not ready)
-- until it returns.
--
-- Each item is a component with TraitData. On the Boons tabs, the HUD's own
-- trait components come first (screen.Components.ActiveTrait<name>: the
-- slotted ones in the HUD's order, such as the aspect and familiar, then
-- the rest, such as the keepsake and hex), then the tray's icons
-- (screen.Icons, made in the game's order, so read by id); on the other
-- tabs, only the icons. Hovering an item (TraitTrayIconButtonMouseOver)
-- shows its details on a pin (screen.Pins[button.PinIndex]), filled by
-- SetTraitTrayDetails: title, rank or rarity, description, stat lines,
-- flavor. The item is read from the pin, with the silent tooltips the game
-- hangs on the item itself (boosted luck, a fated keepsake) as notes.
-- Pinning (the game's confirm on an item) only keeps details on screen for
-- comparing, so items are not pressed. Hovering the item the game already
-- hovers (screen.MouseOverButton, where it puts its cursor on opening a
-- tab) takes its pin down again, so landing there hovers nothing.
--
-- During a run (not at the Crossroads, where none of it applies), before
-- the game's tabs comes one of the mod's own, Status: the run's state as
-- the HUD shows it (mod.ui.run_status), each line read live. The game
-- knows nothing of it: it is open while status_open names this tray,
-- during which the game shows its first tab. The tray opens on it (the
-- game's own first tab is beneath). Shift+Tab or the left bumper from the
-- game's first tab opens it; Tab or the right bumper from the game's last
-- tab opens it too, while the game wraps to its first tab beneath. From
-- it, Tab or the right bumper shows the game's first tab, already there,
-- and Shift+Tab or the left bumper lets the game wrap to its last.
--
-- On the Boons tabs the element counts panel is a line after the items,
-- read from the hero's counts: the game's text for it only spaces them out.
-- The buttons beside them are close and, for a hex or a familiar with
-- upgrades, Info, which acts on the item the game's cursor is on.

local controls = require("core.graph.controls")
local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local run_status = require("mod.ui.run_status")
local tabs = require("mod.ui.tabs")
local textboxes = require("mod.textboxes")

local adapter = { name = "TraitTrayScreen" }

-- The tabs that show the hero's traits, with the HUD's components.
local TRAIT_TABS = { TraitTrayShowTraits = true, TraitTrayShowOverflowTraits = true }

local switching = tabs.switching(adapter.name, { "TraitTrayScreenShowCategory" })
adapter.ready = switching.ready

local status_open = nil -- the instance key of the tray showing Status
local opened = nil -- the instance key of the tray seen last, to open each new one on Status

function adapter.load(host)
    switching.load(host)
    status_open, opened = nil, nil
end

local function showing_status(screen)
    return run_status.available() and status_open ~= nil
        and status_open == game.instance_key(adapter.name, screen)
end

-- The game's tab, counted after Status when there is a run.
function adapter.tab(screen)
    local tab = tabs.tab(screen)
    if not tab then
        return nil
    end
    if not run_status.available() then
        return tab
    end
    local instance = game.instance_key(adapter.name, screen)
    if opened ~= instance then
        opened, status_open = instance, instance
    end
    if showing_status(screen) then
        return { key = "status", label = message.t("tray.status"), index = 1, count = tab.count + 1 }
    end
    tab.index, tab.count = tab.index + 1, tab.count + 1
    return tab
end

function adapter.switch_tab(screen, direction)
    if not run_status.available() then
        return false
    end
    if showing_status(screen) then
        status_open = nil
        -- Right: the game's first tab is already shown. Left: the game
        -- wraps from it to its last.
        return direction > 0
    end
    local tab = tabs.tab(screen)
    if not tab then
        return false
    end
    if direction < 0 and tab.index == 1 then
        status_open = game.instance_key(adapter.name, screen)
        return true
    elseif direction > 0 and tab.index == tab.count then
        -- The game wraps to its first tab beneath Status.
        status_open = game.instance_key(adapter.name, screen)
        return false
    end
    return false
end

local function trait_tab(screen)
    local category = (screen.ItemCategories or {})[screen.ActiveCategoryIndex]
    return type(category) == "table" and TRAIT_TABS[category.DisplayFunctionName] == true
end

-- The items shown, in order: { key, component } each.
local function items(screen)
    local list = {}
    if trait_tab(screen) then
        local hud = rawget(_G, "HUDScreen")
        local slots = type(hud) == "table" and hud.SlottedTraitOrder or {}
        local order = {}
        for index, slot in ipairs(slots) do
            order[slot] = index
        end
        local hud_items = {}
        for key, component in pairs(screen.Components or {}) do
            if type(key) == "string" and key:find("^ActiveTrait") and type(component) == "table"
                and type(component.TraitData) == "table" then
                local slot = order[component.TraitData.Slot]
                hud_items[#hud_items + 1] = {
                    key = key,
                    component = component,
                    rank = slot or (#slots + 1 + (component.ActiveOffsetIndex or 0)),
                }
            end
        end
        table.sort(hud_items, function(a, b)
            if a.rank ~= b.rank then
                return a.rank < b.rank
            end
            return a.key < b.key
        end)
        for _, entry in ipairs(hud_items) do
            list[#list + 1] = entry
        end
    end
    local ids = {}
    for id, component in pairs(screen.Icons or {}) do
        if type(component) == "table" and type(component.TraitData) == "table" then
            ids[#ids + 1] = id
        end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        list[#list + 1] = { key = "icon" .. id, component = screen.Icons[id] }
    end
    return list
end

-- The text a pin's component shows, as its last box, or nil.
local function shown_box(component)
    return type(component) == "table" and textboxes.shown(component.Id) or nil
end

local function shown(component)
    local box = shown_box(component)
    return box and textboxes.message(box) or nil
end

-- An item (mod.ui.info) from a pin's components; the button's silent
-- tooltips are its notes, less its copies of the pin's text.
local function pin_item(button, pin)
    local parts = pin.Components
    local details = shown_box(parts.DetailsBacking)
    local item = {
        name = shown(parts.TitleBox),
        rarity = shown(parts.RarityBox),
        description = message.join("words", details and textboxes.message(details), shown(parts.BlessingBacking)),
        flavor = shown(parts.FlavorText),
        lines = {},
        notes = {},
    }
    if details and details.value ~= nil then
        item.data = { [details.key or "TooltipData"] = details.value }
    end
    local copies = { [details and details.text or ""] = true }
    for n = 1, 2 do
        local left = shown_box(parts["StatlineBackings" .. n .. "Left"])
        local right = shown_box(parts["StatlineBackings" .. n .. "Right"])
        if left and right then
            item.lines[#item.lines + 1] = textboxes.stat_line(left, right)
            copies[left.text] = true
        end
    end
    for _, box in ipairs(textboxes.boxes(button.Id)) do
        if box.hidden and not box.faded and type(box.text) == "string" and not copies[box.text] then
            item.notes[#item.notes + 1] = textboxes.message(box)
        end
    end
    return item
end

local function item_of(component)
    local screen = game.screen(adapter.name)
    local pin = screen and component.PinIndex and (screen.Pins or {})[component.PinIndex]
    local item
    if type(pin) == "table" and pin.Button == component and type(pin.Components) == "table" then
        item = pin_item(component, pin)
    else
        -- No pin: the game shows at most MaxPins.
        item = { lines = {}, notes = {} }
    end
    local data = component.TraitData
    if not item.name and type(data.Name) == "string" then
        item.name = message.game(data.Name)
    end
    if component.ShrineDisabled then
        item.disabled = message.game("ShrineLevel0")
    end
    return item
end

-- The elements in the panel's order (ElementalTooltipHeader).
local ELEMENTS = { "Earth", "Water", "Air", "Fire", "Aether" }

local function element_counts()
    local run = rawget(_G, "CurrentRun")
    local counts = type(run) == "table" and type(run.Hero) == "table" and run.Hero.Elements or {}
    local parts = {}
    for _, element in ipairs(ELEMENTS) do
        parts[#parts + 1] = message.join("words", message.raw(tostring(counts[element] or 0)), message.game(element))
    end
    return message.join("list", table.unpack(parts))
end

local function skip_button(key, component)
    return component.TraitData ~= nil or key == "ScrollLeft" or key == "ScrollRight"
        or (type(key) == "string" and key:find("^Category") ~= nil)
end

-- Each line read afresh whenever it is spoken, and spoken again when it
-- changes while the cursor is on it (a value part, which is live).
local function build_status(b)
    for _, line in ipairs(run_status.LINES) do
        if line.read() then
            b:add("status:" .. line.key, controls.make("text", { value = line.read }))
        end
    end
end

function adapter.build(screen, b, name)
    if showing_status(screen) then
        build_status(b)
        return
    end
    local entries = {}
    for _, entry in ipairs(items(screen)) do
        local key, id = entry.key, entry.component.Id
        local find = function(live)
            if key:find("^icon") then
                return (live.Icons or {})[id]
            end
            return (live.Components or {})[key]
        end
        local fields = game.bind(name, find, { ref = id, land_group = "items", press = false, hover = false })
        fields.land = function()
            local component, live = game.component(name, find)
            if component and live.MouseOverButton == component then
                game.hovered(name, component)
            elseif component then
                game.hover(name, component)
            end
        end
        entries[#entries + 1] = {
            key = key,
            control = info.control(function()
                local component = game.component(name, find)
                return component and item_of(component) or nil
            end, fields),
        }
    end
    local panel = screen.Components and screen.Components.ElementPanel
    if trait_tab(screen) and type(panel) == "table" and game.visible(panel) then
        entries[#entries + 1] = { key = "elements", control = controls.line(element_counts) }
    end
    local buttons = fallback.buttons(screen, name, { hover = false, skip = skip_button })
    b:columns("tray", { entries, buttons })
end

return adapter
