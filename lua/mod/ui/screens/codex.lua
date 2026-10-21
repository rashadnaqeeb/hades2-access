-- The Codex (ScreenData.Codex, OpenCodexScreen): the game's Book of
-- Shadows, an entry for every character, foe, weapon, familiar and place
-- met.
--
-- Its chapters are tabs: screen.UnlockedChapterNames (CodexOrdering.Order,
-- less those with nothing unlocked), the one shown
-- CodexStatus.SelectedChapterName, titled by CodexData[chapter].TitleText.
-- The game switches them with its MenuLeft and MenuRight controls
-- (CodexPrevChapter, CodexNextChapter) and the chapter buttons, all through
-- CodexOpenChapter, which fades the old entries out, waits, then makes the
-- new ones; the screen is held until it returns. The chapter, scroll and
-- previous and next buttons are left out.
--
-- A chapter's entries are screen.ActiveEntries, each Components[name] with
-- EntryName, EntryData and EntryIndex. The game shows MaxVisibleEntries at
-- a time from ScrollOffset (CodexUpdateVisibility); landing on one on
-- another page turns to it the same way, so the entries are one list. The
-- cursor starts on the entry the game chose (CodexStatus.SelectedEntryNames:
-- the last one read, a fresh unlock, or the one standing nearby).
--
-- Hovering an entry (MouseOverCodexEntry) opens it (CodexOpenEntry,
-- screen.OpenEntryName), marking it read (GameState.CodexEntriesViewed);
-- an unread entry is "new" until another is opened. An entry's parts
-- (EntryData.Entries) unlock one by one, and each part's text repeats the
-- one before and adds to it, so the game shows only the newest unlocked
-- part, then a mark: complete (a picture only, not read: decision, player),
-- or "More is to be learned". Both are worked out from the data as
-- CodexOpenEntry does. A foe's chapter adds its vanquished count
-- (InitKillCountText).
--
-- Characters have a bond track (CreateRelationshipBar, CreateGiftTrack,
-- once the bond track is unlocked): a row of hearts drawn as pictures only,
-- and a hint beneath (RelationshipBarHint) saying what the next heart needs,
-- or why it is locked. The hearts are read as "x of y": those filled (the
-- gift events had) of every heart on the track, counted from the gift
-- events as CreateGiftTrack sorts them, not from the pictures, which show
-- one locked heart for all of them and pad a completed track (Hecate's)
-- with 16 more; then "locked" when no heart can be earned now. Decision
-- (player): no words for the row's other marks (the divider where the
-- closer track begins, the repeatable heart).
--
-- The boon list button (the game's MenuInfo control) acts on the entry
-- open, so it keeps the game's cursor where it is.

local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local tabs = require("mod.ui.tabs")
local textboxes = require("mod.textboxes")

local adapter = { name = "Codex" }

local function global(name)
    return rawget(_G, name)
end

local fresh = nil -- the entry last opened, when it was unread until then

local switching = tabs.switching(adapter.name, { "CodexOpenChapter" })
adapter.ready = switching.ready

function adapter.load(host)
    switching.load(host)
    fresh = nil
    host.wrap("CodexOpenEntry", {
        before = function(screen, button)
            if type(button) ~= "table" or type(screen) ~= "table" or screen.OpenEntryName == button.EntryName then
                return
            end
            local viewed = (global("GameState") or {}).CodexEntriesViewed
            fresh = not (type(viewed) == "table" and viewed[button.EntryName]) and button.EntryName or nil
        end,
    })
end

local function status()
    local codex = global("CodexStatus")
    return type(codex) == "table" and codex or {}
end

local function chapter_data(chapter)
    local data = global("CodexData")
    return type(data) == "table" and data[chapter] or nil
end

function adapter.title()
    return message.game("Codex")
end

function adapter.tab(screen)
    local chapter = status().SelectedChapterName
    local data = chapter_data(chapter)
    if type(data) ~= "table" then
        return nil
    end
    local chapters = type(screen.UnlockedChapterNames) == "table" and screen.UnlockedChapterNames or {}
    local index = 0
    for i, name in ipairs(chapters) do
        if name == chapter then
            index = i
        end
    end
    return { key = chapter, label = message.game(data.TitleText), index = index, count = #chapters }
end

local function eligible(source, requirements)
    if requirements == nil or (global("SessionState") or {}).CodexDebugUnlocked then
        return true
    end
    local check = global("IsGameStateEligible")
    return check ~= nil and check(source, requirements) == true
end

-- The newest unlocked part's text, and the game's note that more is to be
-- learned while a part is locked, as CodexOpenEntry shows them.
local function entry_text(screen, data)
    local text, complete = nil, true
    for _, part in ipairs(type(data.Entries) == "table" and data.Entries or {}) do
        if eligible(screen, part.UnlockGameStateRequirements) then
            text = part.HelpTextId or part.Text
        else
            complete = false
        end
    end
    return text and message.game(text), not complete and message.game("Codex_Custom_Story_Requirement") or nil
end

-- A foe's vanquished count, as InitKillCountText counts it.
local function kill_count(data)
    local first = type(data.Entries) == "table" and data.Entries[1]
    local requirement = first and (first.UnlockGameStateRequirements or {})[1]
    local kills = (global("GameState") or {}).EnemyKills or {}
    local count = 0
    for _, enemy in ipairs(type(requirement) == "table" and requirement.SumOf or {}) do
        count = count + (kills[enemy] or 0)
    end
    return message.game("Codex_EnemyStats", { data = { TempTextData = { KillCount = count } } })
end

-- Where a character's gift events are, as CreateGiftTrack finds them: the
-- character standing nearby, else its data.
local function gift_source(name)
    local find, run, enemies = global("GetClosestUnitOfType"), global("CurrentRun"), global("ActiveEnemies")
    if find and type(run) == "table" and type(run.Hero) == "table" and type(enemies) == "table" then
        local nearby = enemies[find({ Id = run.Hero.ObjectId, DestinationName = name })]
        if type(nearby) == "table" then
            return nearby
        end
    end
    for _, table_name in ipairs({ "EnemyData", "LootData", "ConsumableData" }) do
        local data = global(table_name)
        if type(data) == "table" and type(data[name]) == "table" then
            return data[name]
        end
    end
    return nil
end

-- The hearts of a character's track, as CreateGiftTrack sorts its gift
-- events: "x of y", then "locked" when none can be earned now.
local function hearts(name)
    local narrative = (global("NarrativeData") or {})[name]
    if type(narrative) ~= "table" then
        return nil
    end
    local entry = narrative.GiftTrackEntryName or name
    local events = (global("NarrativeData") or {})[entry] or narrative
    local source = gift_source(entry)
    local sets = type(source) == "table" and source.GiftTextLineSets
    if type(sets) ~= "table" then
        return nil
    end
    local record = (global("GameState") or {}).TextLinesRecord or {}
    local filled, total, open = 0, 0, false
    for _, event_name in ipairs(events.GiftTextLinePriorities or {}) do
        local event = sets[event_name]
        if type(event) == "table" and event.OnGiftTrack then
            if record[event.Name] then
                filled, total = filled + 1, total + 1
            elseif not (event.AltEvent and record[event.AltEvent]) then
                total = total + 1
                if not event.AlwaysLocked and (event.GameStateRequirements == nil
                    or eligible(source, event.GameStateRequirements)) then
                    open = true
                end
            end
        end
    end
    if narrative.SpecialKeepsakeEventRequirements and eligible(narrative, narrative.SpecialKeepsakeEventRequirements) then
        filled, total = filled + 1, total + 1
    end
    if total == 0 then
        return nil
    end
    return message.join("list", message.t("codex.hearts", { n = filled, total = total }),
        filled < total and not open and message.t("codex.locked") or nil)
end

-- The text a component of the screen shows, while it is shown.
local function shown(screen, key)
    local component = (screen.Components or {})[key]
    if type(component) ~= "table" or not game.visible(component) then
        return nil
    end
    local box = textboxes.shown(component.Id)
    return box and textboxes.message(box) or nil
end

-- The bond track, while the entry is open and the game drew one for it.
local function bond(screen, name)
    if screen.OpenEntryName ~= name or type((screen.Components or {}).RelationshipIcons) ~= "table" then
        return nil
    end
    return message.join("list", hearts(name), shown(screen, "RelationshipBarHint"))
end

local function entry_item(name, entry_name)
    local entry, screen = game.component(name, entry_name)
    local data = entry and entry.EntryData
    if type(data) ~= "table" then
        return nil
    end
    local text, unfinished = entry_text(screen, data)
    local chapter = chapter_data(entry.ChapterName)
    return {
        name = message.game(entry_name),
        rarity = unfinished,
        value = function()
            local live = game.screen(name)
            if type(chapter) == "table" and chapter.ShowKillCount then
                return kill_count(data)
            end
            return live and bond(live, entry_name) or nil
        end,
        state = function()
            return fresh == entry_name and message.t("state.new") or nil
        end,
        description = text,
    }
end

-- Lands on an entry, turning the page to it first.
local function land(name, entry_name)
    local entry, screen = game.component(name, entry_name)
    if not entry then
        return
    end
    local per_page = type(screen.MaxVisibleEntries) == "number" and screen.MaxVisibleEntries or 11
    local offset = math.floor(((entry.EntryIndex or 1) - 1) / per_page) * per_page
    local update = global("CodexUpdateVisibility")
    if offset ~= screen.ScrollOffset and update then
        screen.ScrollOffset = offset
        update(screen)
    end
    game.hover(name, entry)
end

local SKIP = { ScrollUp = true, ScrollDown = true, ScrollLeft = true, ScrollRight = true }

local function skip_button(key, component)
    return SKIP[key] or component.EntryName ~= nil or component.ChapterName ~= nil
end

function adapter.build(screen, b, name)
    for _, entry_name in ipairs(type(screen.ActiveEntries) == "table" and screen.ActiveEntries or {}) do
        if type((screen.Components or {})[entry_name]) == "table" then
            local fields = game.bind(name, entry_name, { ref = "entry:" .. entry_name, land_group = "entries", press = false })
            fields.land = function()
                land(name, entry_name)
            end
            b:add(entry_name, info.control(function()
                return entry_item(name, entry_name)
            end, fields))
        end
    end
    local selected = (status().SelectedEntryNames or {})[status().SelectedChapterName]
    if selected then
        b:start(selected)
    end
    for _, button in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(button.key, button.control)
    end
end

return adapter
