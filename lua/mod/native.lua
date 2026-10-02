-- The native functions (native/core/src/bridge.rs), looked up in the
-- Hades2AccessNative table at each access: a reloaded native core replaces
-- the table, so a function kept from an old one would reach the old core.
-- Calling a function the native layer does not have raises an error naming
-- it.

return setmetatable({}, {
    __index = function(_, name)
        local native = rawget(_G, "Hades2AccessNative")
        local fn = native and native[name]
        if fn == nil then
            error("native function " .. tostring(name) .. " is not available", 2)
        end
        return fn
    end,
})
