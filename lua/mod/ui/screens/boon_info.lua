-- The boon list (ScreenData.BoonInfo, ShowBoonInfoScreen), opened by a boon
-- choice's Offerings button and by a Codex entry's boon info button.
--
-- The screen pages through a god's boons a few at a time
-- (screen.TraitList, NumPerPage from StartingIndex), destroying and
-- rebuilding the page's entries each turn. The mod lists every boon at
-- once: moving onto one that is not on the page turns the page with the
-- screen's own BoonInfoScreenNext and BoonInfoScreenPrevious, then reads
-- it. Each entry is a container in screen.TraitContainers whose
-- PurchaseButton holds the boon's text boxes and TraitData, and whose
-- TitleBox holds its name; the list keeps every page's containers, the
-- live ones last.
--
-- Hovering an entry fills the requirements panel (RequirementsText), a
-- frame later: a header such as "One of the following" and one line per
-- boon, owned ones shown only by colour, so the mod says which you have. A
-- boon with none shows "(None In Particular)", left unsaid (decision,
-- player): silence says the same. The panel's heading ("Offering
-- Requirements") is said as one word before its first line, "requires".
-- The screen's buttons (return, the tooltip toggle, pin) are a list to the
-- right; the page buttons are left out, since pages turn by themselves.

local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local textboxes = require("mod.textboxes")
local trait = require("mod.ui.trait")

local adapter = { name = "BoonInfo" }

local PAGE_BUTTONS = { PageUp = true, PageDown = true }

function adapter.title(screen)
    local title = screen.Components.TitleText
    return title and textboxes.text(title.Id) or nil
end

-- The live entry for a boon, or nil when it is not on the page. The game
-- appends each page's entries to TraitContainers and never removes the
-- destroyed ones, so only the newest page's worth are live.
local function container_for(screen, name)
    local containers = screen.TraitContainers or {}
    local oldest = math.max(1, #containers - (screen.NumPerPage or 3) + 1)
    for i = #containers, oldest, -1 do
        local container = containers[i]
        if container.TraitName == name and container.PurchaseButton then
            return container
        end
    end
    return nil
end

local function page_of(screen, index)
    return math.floor((index - 1) / screen.NumPerPage)
end

local function current_page(screen)
    return page_of(screen, screen.StartingIndex)
end

-- Turns the screen to the page holding entry `index`.
local function bring(screen, index)
    local next_page, previous_page = rawget(_G, "BoonInfoScreenNext"), rawget(_G, "BoonInfoScreenPrevious")
    game.turn_to(page_of(screen, index), function()
        return current_page(screen)
    end, function(delta)
        if delta > 0 then
            next_page(screen, screen.Components.PageDown)
        else
            previous_page(screen, screen.Components.PageUp)
        end
    end)
end

-- The requirements panel, for the entry the game's cursor is on.
local function requirements(screen)
    local panel = screen.Components.RequirementsText
    local has = rawget(_G, "HeroHasTrait")
    local lines = {}
    for _, box in ipairs(panel and textboxes.boxes(panel.Id) or {}) do
        if type(box.text) == "string" and not box.faded and box.text ~= "BoonInfo_NoRequirements" then
            local line = textboxes.message(box)
            local name = type(box.value) == "table" and box.value.TraitName
            if name and has and has(name) then
                line = message.join("list", line, message.t("state.owned"))
            end
            lines[#lines + 1] = line
        end
    end
    if #lines == 0 then
        return nil
    end
    -- The game heads the panel "Offering Requirements"; one word says it.
    lines[1] = message.join("words", message.t("boon.requires"), lines[1])
    return message.join("list", table.unpack(lines, 1, #lines))
end

local function boon_item(name)
    local screen = game.screen(adapter.name)
    local container = screen and container_for(screen, name)
    if not container then
        return { name = message.game(name) }
    end
    local button = container.PurchaseButton
    local item = trait.item(textboxes.boxes(button.Id), {
        name = textboxes.text(container.TitleBox.Id),
        data = button.TraitData,
        source = screen.LootName,
    })
    -- The game marks a boon a prophecy asks for with a picture only
    -- (BoonInfoScreen's QuestIcon), by this test.
    local state = rawget(_G, "GameState") or {}
    local quest = rawget(_G, "HasActiveQuestForName")
    if quest and not (state.TraitsTaken or {})[name] and not (state.ItemInteractions or {})[name] and quest(name) then
        item.state = message.join("list", item.state, message.game("TraitQuestItem"))
    end
    if screen.SelectedItem == button then
        item.panel = requirements(screen)
    end
    return item
end

function adapter.build(screen, b, name)
    local boons = {}
    for index, trait_name in ipairs(screen.TraitList or {}) do
        boons[#boons + 1] = {
            key = "boon:" .. trait_name,
            control = info.control(function()
                return boon_item(trait_name)
            end, game.bind(name, function(live)
                bring(live, index)
                local container = container_for(live, trait_name)
                return container and container.PurchaseButton
            end, { ref = trait_name, land_group = "boons", press = false })),
        }
    end
    local buttons = fallback.buttons(screen, name, {
        hover = false,
        skip = function(key)
            return PAGE_BUTTONS[key]
        end,
    })
    b:columns("boon_info", { boons, buttons })
end

return adapter
