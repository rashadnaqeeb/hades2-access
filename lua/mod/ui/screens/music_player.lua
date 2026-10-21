-- The Music Maker (ScreenData.MusicPlayer, OpenMusicPlayerScreen): songs to
-- buy, then play at the Crossroads.
--
-- The songs are mod.ui.upgrade_list's, all in screen.AvailableItems (bought
-- or not: GameState.WorldUpgrades), paged by MusicPlayerUpdateVisibility. A
-- song for sale reads its price and "new" until hovered (MouseOverMusicPlayerItem
-- marks it viewed); a bought one "playing" when it is the one playing
-- (GameState.MusicPlayerSongName, unless other music has taken over,
-- CurrentRun.SuppressAmbientMusic). Pressing a bought song plays it, or
-- stops it if it is playing (SelectMusicPlayerItem); buying one closes the
-- screen for its scene and opens it again. The cursor starts on the song
-- playing, as the game's does.
--
-- Randomize (MusicPlayerShuffle) plays a song from the shuffled playlist;
-- it is among the buttons below, with Forget-Me-Not (the game's ItemPin,
-- for a song for sale, acting on the one hovered). Whatever starts or stops
-- a song, the change is said ("playing In the Darkness", "stopped").

local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local message = require("core.message")
local speech = require("mod.speech")
local upgrade_list = require("mod.ui.upgrade_list")

local adapter = { name = "MusicPlayer" }

local function global(name)
    return rawget(_G, name)
end

local fresh = nil -- the song hovered last, when it was unviewed until then
local heard = nil -- { instance, song } of the song last said to be playing

-- The song playing from the Music Maker, or nil.
local function playing()
    local run = global("CurrentRun") or {}
    if run.SuppressAmbientMusic == "MusicPlayer" then
        return nil
    end
    return (global("GameState") or {}).MusicPlayerSongName
end

function adapter.load(host)
    fresh, heard = nil, nil
    host.wrap("MouseOverMusicPlayerItem", {
        before = function(button)
            local data = type(button) == "table" and button.Data
            if type(data) ~= "table" or button.Purchased then
                return
            end
            local viewed = (global("GameState") or {}).WorldUpgradesViewed
            fresh = not (type(viewed) == "table" and viewed[data.Name]) and data.Name or nil
        end,
    })
end

function adapter.title()
    return message.game("MusicPlayer")
end

-- Says when the song playing changes, however it changed.
function adapter.watch(screen, name)
    local instance = game.instance_key(name, screen)
    local song = playing() or false
    if heard == nil or heard.instance ~= instance then
        heard = { instance = instance, song = song }
        return
    end
    if heard.song ~= song then
        heard.song = song
        speech.say(song and message.t("music.playing_song", { name = message.game(song) }) or message.t("music.stopped"),
            { interrupt = true })
    end
end

local list = upgrade_list.new({
    update = "MusicPlayerUpdateVisibility",
    per_page = 8,
    owned = function(data)
        return ((global("GameState") or {}).WorldUpgrades or {})[data.Name] ~= nil
    end,
    bought = function(song)
        return playing() == song and message.t("music.playing") or nil
    end,
    new = function(song)
        return fresh == song
    end,
})

local SKIP = { ScrollUp = true, ScrollDown = true }

local function skip_button(key, component)
    return SKIP[key] or upgrade_list.is_item(component)
end

function adapter.build(screen, b, name)
    local start = list.add(screen, b, name, playing())
    if start then
        b:start(start)
    end
    for _, entry in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(entry.key, entry.control)
    end
end

return adapter
