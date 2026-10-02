-- Logging. The mod points the sink at the native log; with no sink (as in
-- unit tests) lines are dropped. Debug lines are written only while
-- log.debug_enabled is true.

local log = { debug_enabled = false }

local sink = nil
local said = {}

function log.set_sink(fn)
    sink = fn
end

local function write(level, message, ...)
    if not sink then
        return
    end
    if select("#", ...) > 0 then
        message = string.format(message, ...)
    end
    sink(level .. ": " .. tostring(message))
end

function log.info(message, ...)
    write("info", message, ...)
end

function log.warn(message, ...)
    write("warn", message, ...)
end

function log.error(message, ...)
    write("error", message, ...)
end

function log.debug(message, ...)
    if log.debug_enabled then
        write("debug", message, ...)
    end
end

-- Warns once per key for as long as the module is loaded, for problems that
-- would otherwise repeat every frame (a missing string, a missing game
-- function).
function log.warn_once(key, message, ...)
    if said[key] then
        return
    end
    said[key] = true
    write("warn", message, ...)
end

-- Logs an error caught at an entry point, with its traceback, the first
-- time it is seen: a broken screen fails the same way every frame. Repeats
-- (the same context and first line) are dropped.
function log.report(context, err)
    local text = tostring(err)
    local key = "error:" .. context .. ": " .. text:match("^[^\n]*")
    if said[key] then
        return
    end
    said[key] = true
    write("error", "%s: %s", context, text)
end

return log
