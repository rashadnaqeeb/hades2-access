-- The Fated List (ScreenData.QuestLog, OpenQuestLogScreen): prophecies to
-- fulfil for rewards.
--
-- The prophecies are Components["QuestButton<i>"] up to screen.NumItems:
-- those fulfilled and not yet claimed, then those under way, then those
-- claimed (GameState.QuestStatus "CashedOut"), each with Data (QuestData,
-- after its SetupEvents). The game shows ItemsPerPage from ScrollOffset
-- (QuestLogUpdateVisibility); landing on one on another page turns to it.
-- Pressing a fulfilled one claims its reward (CashOutQuest); a claimed one
-- with a scene plays it again (QuestLogPlayInterstitial).
--
-- Hovering one shows its description, reward and a checklist of what it
-- asks (ShowQuestProgress), paged in columns, each entry a mark (done or
-- not) and the thing asked for, or a count against its goal. The
-- checklist is worked out from the prophecy's requirements as
-- ShowQuestProgress does, so all of it is read, not only the page shown.

local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local resources = require("mod.resources")

local adapter = { name = "QuestLog" }

local function global(name)
    return rawget(_G, name)
end

local function status(data)
    local statuses = (global("GameState") or {}).QuestStatus
    return type(statuses) == "table" and statuses[data.Name] or nil
end

-- The game's own test, given the prophecy's requirements as the game
-- passes them (none at all for some).
local function eligible(data, requirements)
    local check = global("IsGameStateEligible")
    return check ~= nil and check(data, requirements) == true
end

-- The value a requirement checks, as ShowQuestProgress finds it.
local function checked_value(requirement)
    local value = _G
    for _, step in ipairs(requirement.Path or requirement.PathTrue or requirement.PathFalse or {}) do
        value = type(value) == "table" and value[step] or nil
        if value == nil then
            break
        end
    end
    if requirement.UseLength then
        local count = 0
        for _ in pairs(type(value) == "table" and value or {}) do
            count = count + 1
        end
        return count
    elseif requirement.CountOf ~= nil then
        local count = 0
        for _, key in ipairs(requirement.CountOf) do
            if type(value) == "table" and value[key] then
                count = count + 1
            end
        end
        return count
    end
    return value
end

-- A checklist entry: what is asked and whether it is done. A stand-in
-- with no words ("???") is spoken as unknown.
local function entry(name, done)
    if name:resolve() == "" then
        name = message.t("quest.unknown")
    end
    return message.join("list", name, message.t(done and "quest.done" or "quest.not_done"))
end

-- What the checklist names for a key: the key's game text, or the
-- prophecy's stand-in while it is not done (IncompleteName, such as "???").
local function named(data, key, done, unrevealed)
    if unrevealed and data.MetaUpgradeNotUnlockedName then
        return message.game(data.MetaUpgradeNotUnlockedName)
    end
    if not done and data.IncompleteName then
        return message.game(data.IncompleteName)
    end
    return message.game(tostring(key), { literal = true })
end

local function checklist(data)
    local complete = eligible(data, data.CompleteGameStateRequirements)
    if data.CustomCompleteString and complete then
        return { message.game(data.CustomCompleteString) }
    elseif data.CustomIncompleteString and not complete then
        return { message.game(data.CustomIncompleteString) }
    end
    local lines = {}
    local cards = (global("GameState") or {}).MetaUpgradeState or {}
    for _, requirement in ipairs(data.DisplayedCompleteGameStateRequirements or data.CompleteGameStateRequirements or {}) do
        local value = checked_value(requirement)
        if requirement.Value ~= nil then
            local current = tonumber(value) or 0
            lines[#lines + 1] = message.join("list",
                message.t("quest.count", { current = current, goal = requirement.Value }),
                current >= requirement.Value and message.t("quest.done") or nil)
        elseif requirement.PathTrue then
            local path = requirement.PathTrue
            local key = data.DisplaySemiFinalRequirementKey and path[#path - 1] or path[#path]
            local done = value ~= nil and value ~= false
            lines[#lines + 1] = entry(named(data, key, done), done)
        elseif requirement.HasAll or requirement.HasAny then
            local substitutes = requirement.AllowSubstitutions or {}
            for _, key in ipairs(requirement.HasAll or requirement.HasAny) do
                local done = type(value) == "table" and (value[key] or (requirement.HasAll and value[substitutes[key]]))
                done = done ~= nil and done ~= false
                local card = cards[key]
                lines[#lines + 1] = entry(named(data, key, done, type(card) == "table" and not card.Unlocked), done)
            end
        end
    end
    return lines
end

local function quest_item(name, key)
    local button = game.component(name, key)
    local data = button and button.Data
    if type(data) ~= "table" then
        return nil
    end
    local item = {
        name = message.game(data.Name),
        description = message.game(data.Name, { description = true }),
        lines = checklist(data),
        notes = {},
    }
    if status(data) == "CashedOut" then
        item.state = message.t("quest.claimed")
    else
        if eligible(data, data.CompleteGameStateRequirements) then
            item.state = message.t("quest.fulfilled")
        end
        if data.RewardResourceName then
            item.value = message.t("item.reward",
                { reward = resources.price({ [data.RewardResourceName] = data.RewardResourceAmount or 1 }) })
        end
    end
    return item
end

-- Lands on a prophecy, turning the page to it first.
local function land(name, key)
    local button, screen = game.component(name, key)
    if not button then
        return
    end
    local per_page = type(screen.ItemsPerPage) == "number" and screen.ItemsPerPage or 12
    local offset = math.floor(((button.Index or 1) - 1) / per_page) * per_page
    local update = global("QuestLogUpdateVisibility")
    if offset ~= screen.ScrollOffset and update then
        screen.ScrollOffset = offset
        update(screen)
    end
    game.hover(name, button)
end

local SKIP = { ScrollUp = true, ScrollDown = true, ScrollLeft = true, ScrollRight = true }

local function skip_button(key)
    return SKIP[key] or (type(key) == "string" and (key:find("^QuestButton") or key:find("^SpecialIcon")) ~= nil)
end

function adapter.build(screen, b, name)
    for index = 1, type(screen.NumItems) == "number" and screen.NumItems or 0 do
        local key = "QuestButton" .. index
        if type((screen.Components or {})[key]) == "table" then
            local fields = game.bind(name, key, { land_group = "quests" })
            fields.land = function()
                land(name, key)
            end
            b:add(key, info.control(function()
                return quest_item(name, key)
            end, fields))
        end
    end
    for _, button in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(button.key, button.control)
    end
end

return adapter
