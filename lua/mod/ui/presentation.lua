-- How the UI speaks, in one place: the announcer's wording (positions,
-- expansion) and the navigator's hooks (speech, the clock, the tooltip
-- delay, error reports).
--
-- The player's settings for these belong here when they come: whether to
-- speak roles and positions (the announcer's filter hook), and whether and
-- after how long to speak tooltips (tooltip_delay returning nil for never).
-- Each is read when used, so a changed setting applies at once.

local announcer = require("core.graph.announcer")
local log = require("core.log")
local message = require("core.message")
local native = require("mod.native")
local speech = require("mod.speech")

local presentation = {}

-- Seconds between a readout and its keyword definitions.
local TOOLTIP_DELAY = 3

function presentation.load()
    announcer.configure({
        position = function(index, count)
            return message.t("ui.position", { index = index, count = count })
        end,
        expansion = function(expanded)
            return message.t(expanded and "ui.expanded" or "ui.collapsed")
        end,
        report = log.report,
    })
end

-- The hooks for a core.graph.navigator.
function presentation.navigator_hooks()
    return {
        say = function(msg, options)
            speech.say(msg, options)
        end,
        clock = function()
            return native.clock()
        end,
        tooltip_delay = function()
            return TOOLTIP_DELAY
        end,
        report = log.report,
    }
end

return presentation
