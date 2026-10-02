-- The unit test runner, for stock Lua 5.2 (scripts/test.sh).
--
-- Each test file gets a fresh environment and a fresh module cache, and
-- loads modules the way the Lua host does in the game: `require("core.text")`
-- reads lua/core/text.lua and runs it in its own environment. Module
-- environments see only what the game's sandbox has, so a module that
-- reaches for io, os or package fails here too.
--
-- A test file calls test(name, function) for each test, using the
-- assertions below. Failures are reported with the file and test name; the
-- exit status is 1 if any test failed.

local sandbox = {}
for name, value in pairs(_G) do
    sandbox[name] = value
end
for _, name in ipairs({ "io", "os", "package", "require", "dofile", "loadfile", "module" }) do
    sandbox[name] = nil
end

local function read(path)
    local file = io.open(path, "rb")
    if not file then
        return nil
    end
    local text = file:read("*a")
    file:close()
    return text
end

-- A module loader like the host's, reading from the repository.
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
        local source = read(path)
        if not source then
            error("cannot find module '" .. name .. "' at " .. path, 2)
        end
        local env = setmetatable({ require = require }, { __index = sandbox })
        local chunk, err = load(source, "@" .. path, "t", env)
        if not chunk then
            error(err, 0)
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

local function show(value)
    if type(value) == "string" then
        return string.format("%q", value)
    end
    return tostring(value)
end

-- Deep equality for plain tables.
local function same(a, b)
    if a == b then
        return true
    end
    if type(a) ~= "table" or type(b) ~= "table" then
        return false
    end
    for key, value in pairs(a) do
        if not same(value, b[key]) then
            return false
        end
    end
    for key in pairs(b) do
        if a[key] == nil then
            return false
        end
    end
    return true
end

local assertions = {}

function assertions.eq(actual, expected, message)
    if not same(actual, expected) then
        error((message and message .. ": " or "") .. "expected " .. show(expected) .. ", got " .. show(actual), 2)
    end
end

function assertions.ok(value, message)
    if not value then
        error(message or "expected a true value", 2)
    end
end

-- Asserts that fn raises an error containing `fragment`.
function assertions.fails(fn, fragment)
    local ok, err = pcall(fn)
    if ok then
        error("expected an error", 2)
    end
    if fragment and not tostring(err):find(fragment, 1, true) then
        error("expected an error containing " .. show(fragment) .. ", got " .. show(tostring(err)), 2)
    end
end

local passed, failed = 0, 0

for _, path in ipairs(arg) do
    local tests = {}
    local env = setmetatable({
        require = make_require(),
        test = function(name, fn)
            tests[#tests + 1] = { name = name, fn = fn }
        end,
    }, { __index = function(_, key)
        if assertions[key] then
            return assertions[key]
        end
        return _G[key]
    end })
    local source = read(path)
    local chunk, err = source and load(source, "@" .. path, "t", env)
    if not chunk then
        failed = failed + 1
        print("FAIL " .. path .. ": " .. tostring(err or "cannot read"))
    else
        local ok, load_err = xpcall(chunk, debug.traceback)
        if not ok then
            failed = failed + 1
            print("FAIL " .. path .. ": " .. load_err)
        end
        for _, case in ipairs(tests) do
            local case_ok, case_err = xpcall(case.fn, debug.traceback)
            if case_ok then
                passed = passed + 1
            else
                failed = failed + 1
                print("FAIL " .. path .. " :: " .. case.name .. "\n  " .. case_err:gsub("\n", "\n  "))
            end
        end
    end
end

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then
    os.exit(1)
end
