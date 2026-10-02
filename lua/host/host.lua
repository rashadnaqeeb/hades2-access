-- The Lua host: the small, permanent part of the mod in each Lua environment.
--
-- The native core runs this file in every fresh environment (startup and
-- each save load) and calls Hades2AccessHost.tick(dt, generation) every
-- frame. The host:
-- - loads the module (lua/mod/main.lua and what it requires), reloads it on
--   /reload when its files changed, and disposes the old one first;
-- - keeps the wraps of game functions: each wrapped function is replaced
--   once by a forwarder that calls the current module's handlers, so a
--   reload changes the handlers without wrapping anything twice. When the
--   game re-runs its scripts (the generation changes), its fresh functions
--   are wrapped again;
-- - runs every call into the module under xpcall, logging each distinct
--   error once.
-- Running this file again keeps the host's state, which is how /reload
-- applies a changed host. Native functions are looked up in
-- Hades2AccessNative at each call, since a reloaded native core replaces
-- that table.

local H = rawget(_G, "Hades2AccessHost")
if type(H) ~= "table" then
    H = {}
    rawset(_G, "Hades2AccessHost", H)
end

H.wraps = H.wraps or {} -- path -> { path, original, forwarder, missing }
H.handlers = H.handlers or {} -- path -> { before = fn, after = fn } from the current module
H.loads = H.loads or 0
H.errors = H.errors or {} -- context and first line of the error -> count

-- The native table, looked up at each access.
H.native = setmetatable({}, {
    __index = function(_, name)
        local native = rawget(_G, "Hades2AccessNative")
        return native and native[name]
    end,
})

function H.log(text)
    local log = H.native.log
    if log then
        log(text)
    end
end

-- Logs an error, with its traceback, the first time it is seen; repeats
-- (the same context and first line) are only counted.
function H.report(context, err)
    local text = tostring(err)
    local key = context .. ": " .. text:match("^[^\n]*")
    local count = H.errors[key]
    H.errors[key] = (count or 0) + 1
    if not count then
        H.log("error: " .. context .. ": " .. text)
    end
end

local function traceback(err)
    return debug.traceback(tostring(err), 2)
end

-- Calls fn(...) under xpcall; reports and returns nil on error.
function H.call(context, fn, ...)
    local results = table.pack(xpcall(fn, traceback, ...))
    if not results[1] then
        H.report(context, results[2])
        return nil
    end
    return table.unpack(results, 2, results.n)
end

-- Wraps --------------------------------------------------------------------

-- The table holding a dotted path's last part, and that part.
local function locate(path)
    local parent = _G
    local last = nil
    for part in path:gmatch("[^.]+") do
        if last then
            parent = type(parent) == "table" and rawget(parent, last) or nil
            if parent == nil then
                return nil
            end
        end
        last = part
    end
    return parent, last
end

local function install(wrap)
    local parent, key = locate(wrap.path)
    local current = parent and parent[key]
    if current == wrap.forwarder then
        return
    end
    if type(current) ~= "function" then
        if not wrap.missing then
            wrap.missing = true
            H.log("warn: cannot wrap " .. wrap.path .. ": not a function")
        end
        return
    end
    wrap.missing = false
    wrap.original = current
    parent[key] = wrap.forwarder
end

local function make_forwarder(wrap)
    local path = wrap.path
    return function(...)
        local handlers = H.handlers[path]
        if handlers and handlers.before then
            H.call("before " .. path, handlers.before, ...)
        end
        if not (handlers and handlers.after) then
            return wrap.original(...)
        end
        local results = table.pack(wrap.original(...))
        H.call("after " .. path, handlers.after, results, ...)
        return table.unpack(results, 1, results.n)
    end
end

-- Makes the game function at `path` (a global, or a dotted path such as
-- "ScreenData.Foo.Bar") call handlers.before(...) before it runs and
-- handlers.after(results, ...) after, with results packed. The module calls
-- this while loading; its handlers are dropped when it is disposed.
function H.wrap(path, handlers)
    local wrap = H.wraps[path]
    if not wrap then
        wrap = { path = path }
        wrap.forwarder = make_forwarder(wrap)
        H.wraps[path] = wrap
    end
    H.handlers[path] = handlers
    install(wrap)
end

local function reinstall_wraps()
    for _, wrap in pairs(H.wraps) do
        install(wrap)
    end
end

-- The module -----------------------------------------------------------------

-- A require for one module load: reads lua/<name>.lua through the native
-- layer and runs each file once, in its own environment over _G, so the
-- module's files never leave globals behind.
local function make_require()
    local cache = {}
    local loading = {}
    local function require(name)
        if cache[name] ~= nil then
            return cache[name]
        end
        if loading[name] then
            error("module '" .. name .. "' requires itself", 2)
        end
        local path = "lua/" .. name:gsub("%.", "/") .. ".lua"
        local source, err = H.native.read(path)
        if not source then
            error("cannot load module '" .. name .. "': " .. tostring(err), 2)
        end
        local env = setmetatable({ require = require }, { __index = _G })
        local chunk, compile_err = load(source, "@" .. path, "t", env)
        if not chunk then
            error(compile_err, 0)
        end
        loading[name] = true
        local value = chunk(name)
        loading[name] = nil
        if value == nil then
            value = true
        end
        cache[name] = value
        return value
    end
    return require
end

local function content_hash()
    local lua_hash = H.native.hash("lua") or "?"
    local locale_hash = H.native.hash("locale") or "?"
    return lua_hash .. "-" .. locale_hash
end

local function dispose()
    local module = H.module
    H.module = nil
    if module and module.dispose then
        H.call("module dispose", module.dispose)
    end
    H.handlers = {}
end

-- Loads the module afresh, disposing the current one first.
local function load_module()
    dispose()
    local hash = content_hash()
    local require = make_require()
    local ok, module = xpcall(require, traceback, "mod.main")
    if not ok then
        H.report("module load", module)
        H.module_hash = hash
        H.load_error = tostring(module)
        return false
    end
    H.loads = H.loads + 1
    H.module_hash = hash
    H.loaded_at = H.native.clock and H.native.clock() or 0
    H.load_error = nil
    H.errors = {}
    if module.load then
        local loaded, err = xpcall(module.load, traceback, H)
        if not loaded then
            H.report("module load", err)
            if module.dispose then
                H.call("module dispose", module.dispose)
            end
            H.handlers = {}
            H.load_error = tostring(err)
            return false
        end
    end
    H.module = module
    return true
end

-- Reloads the module if its files changed (always, if force). Returns a
-- one-line report.
function H.reload(force)
    if not force and H.module and content_hash() == H.module_hash then
        return "lua module: unchanged"
    end
    if load_module() then
        return "lua module: loaded (load " .. H.loads .. ")"
    end
    return "lua module: failed to load: " .. tostring(H.load_error)
end

function H.tick(dt, generation)
    -- In a reset environment the native table may not be back yet.
    if rawget(_G, "Hades2AccessNative") == nil then
        return
    end
    if generation ~= H.generation then
        H.generation = generation
        reinstall_wraps()
    end
    if not H.module and not H.load_error then
        load_module()
    end
    local module = H.module
    if module and module.tick then
        H.call("module tick", module.tick, dt)
    end
end

-- Development: a request from the dev server, passed to the module.
function H.dev(kind, argument)
    local module = H.module
    if not (module and module.dev) then
        return "no module loaded"
    end
    local ok, result = xpcall(module.dev, traceback, kind, argument)
    return ok and tostring(result) or ("error: " .. tostring(result))
end

-- The host and module state, for /module.
function H.describe()
    local lines = {
        "host: generation " .. tostring(H.generation) .. ", source " .. tostring(H.source_hash),
        "module: " .. (H.module and ("loaded, load " .. H.loads) or "not loaded")
            .. ", files " .. tostring(H.module_hash)
            .. ", loaded at " .. string.format("%.1f", H.loaded_at or 0) .. " s",
    }
    if H.load_error then
        lines[#lines + 1] = "load error: " .. H.load_error
    end
    local paths = {}
    for path, wrap in pairs(H.wraps) do
        paths[#paths + 1] = path .. (wrap.missing and " (missing)" or "") .. (H.handlers[path] and "" or " (no handlers)")
    end
    table.sort(paths)
    lines[#lines + 1] = "wraps: " .. (#paths > 0 and table.concat(paths, ", ") or "none")
    local errors = 0
    for _, count in pairs(H.errors) do
        errors = errors + count
    end
    lines[#lines + 1] = "errors since load: " .. errors
    local module = H.module
    if module and module.describe then
        local extra = H.call("module describe", module.describe)
        if extra then
            lines[#lines + 1] = tostring(extra)
        end
    end
    return table.concat(lines, "\n")
end

return H
