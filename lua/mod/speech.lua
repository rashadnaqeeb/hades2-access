-- Speech: the one way the mod speaks.
--
-- say(msg, options) speaks a core.message Message through the screen
-- reader. It never interrupts unless asked: focus moves and immediate
-- feedback to a key pass interrupt = true; everything else queues. The last
-- message spoken can be repeated, resolved again, so a repeat follows a
-- language change.

local message = require("core.message")
local native = require("mod.native")

local speech = {}

local last = nil

-- options: interrupt (bool), no_repeat (bool: not offered for repeat).
function speech.say(msg, options)
    if not message.is(msg) then
        msg = message.raw(msg)
    end
    local text = msg:resolve()
    if text == "" then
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
