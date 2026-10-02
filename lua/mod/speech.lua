-- Speech: the one way the mod speaks.
--
-- say(msg, options) speaks a core.message Message through the screen
-- reader. It never interrupts unless asked: focus moves and immediate
-- feedback to a key pass interrupt = true; everything else queues. The last
-- message spoken can be repeated, resolved again, so a repeat follows a
-- language change.
--
-- A bug that speaks every frame would flood the screen reader (one did,
-- at 600 messages a second, and crashed it), so speech is capped: past a
-- burst of messages within a second, the rest of that second is dropped and
-- the drop is logged.

local log = require("core.log")
local message = require("core.message")
local native = require("mod.native")

local speech = {}

local last = nil

-- At most this many messages in any one-second window.
local MAX_PER_SECOND = 40
local window = { start = -math.huge, count = 0 }

-- Whether one more message may be spoken now.
local function within_cap()
    local now = native.clock()
    if now - window.start >= 1 then
        window.start, window.count = now, 0
    end
    window.count = window.count + 1
    if window.count > MAX_PER_SECOND then
        log.warn_once("speech.cap", "speech: more than %d messages in a second; dropping the rest", MAX_PER_SECOND)
        return false
    end
    return true
end

-- options: interrupt (bool), no_repeat (bool: not offered for repeat).
function speech.say(msg, options)
    if not message.is(msg) then
        msg = message.raw(msg)
    end
    local text = msg:resolve()
    if text == "" or not within_cap() then
        return
    end
    native.speak(text, options ~= nil and options.interrupt == true)
    if not (options and options.no_repeat) then
        last = msg
    end
end

function speech.stop()
    native.stop()
end

function speech.repeat_last()
    if last then
        speech.say(last, { interrupt = true })
    else
        speech.say(message.t("speech.nothing_to_repeat"), { interrupt = true, no_repeat = true })
    end
end

-- The mod's own speech actions.
function speech.load(input)
    input.register({
        id = "speech.repeat",
        category = "global",
        bindings = { "Ctrl+Shift+R" },
        perform = speech.repeat_last,
    })
end

return speech
