-- Settings: a typed tree, kept in one flat JSON file of dotted keys.
--
-- Categories hold settings and other categories; a setting's path is the
-- dotted chain of keys, such as "speech.interrupt_focus". Each kind checks
-- its values: bool, int (clamped to min and max), choice (one of a list of
-- ids), text, and bindings (a list of chord strings). Setting a value saves
-- the whole file at once (or at the end of a batch). Keys in the file that
-- no setting claims are kept and written back, so a file from a newer or
-- older version of the mod loses nothing; a setting created after loading
-- (a dynamic subtree) takes its value from them.
--
-- The store reads and writes through functions it is given, so it knows
-- nothing about files. Labels are not kept here: a setting's or category's
-- label is the string keyed by its path in the "settings" table.

local json = require("core.json")
local log = require("core.log")

local settings = {}

local Store = {}
Store.__index = Store

local Category = {}
Category.__index = Category

local Setting = {}
Setting.__index = Setting

-- Each kind: check(setting, value) returns the value to keep, or nil if it
-- is not valid.
local kinds = {}

function kinds.bool(_, value)
    if type(value) == "boolean" then
        return value
    end
end

function kinds.int(setting, value)
    if type(value) ~= "number" or value ~= math.floor(value) then
        return nil
    end
    if setting.min and value < setting.min then
        value = setting.min
    end
    if setting.max and value > setting.max then
        value = setting.max
    end
    return value
end

function kinds.choice(setting, value)
    for _, id in ipairs(setting.choices) do
        if id == value then
            return value
        end
    end
end

function kinds.text(_, value)
    if type(value) == "string" then
        return value
    end
end

function kinds.bindings(_, value)
    if type(value) ~= "table" then
        return nil
    end
    local copy = {}
    for i, chord in ipairs(value) do
        if type(chord) ~= "string" then
            return nil
        end
        copy[i] = chord
    end
    return copy
end

local function copy_value(value)
    if type(value) ~= "table" then
        return value
    end
    local copy = {}
    for i, item in ipairs(value) do
        copy[i] = item
    end
    return copy
end

local function same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then
        return a == b
    end
    if #a ~= #b then
        return false
    end
    for i = 1, #a do
        if a[i] ~= b[i] then
            return false
        end
    end
    return true
end

-- io: { read = function() -> text or nil, write = function(text) -> true or nil, err }
function settings.new(io)
    local store = setmetatable({ io = io, by_path = {}, unknown = {}, loaded = false, batching = 0, dirty = false }, Store)
    store.root = setmetatable({ store = store, key = nil, path = nil, children = {}, by_key = {} }, Category)
    return store
end

local function child_path(category, key)
    if category.path then
        return category.path .. "." .. key
    end
    return key
end

local function add(category, child)
    assert(not category.by_key[child.key], "settings: duplicate key " .. child.path)
    category.by_key[child.key] = child
    category.children[#category.children + 1] = child
end

-- A child category, created if missing.
function Category:category(key)
    local existing = self.by_key[key]
    if existing then
        assert(getmetatable(existing) == Category, "settings: " .. existing.path .. " is not a category")
        return existing
    end
    local child = setmetatable(
        { store = self.store, key = key, path = child_path(self, key), children = {}, by_key = {} },
        Category
    )
    add(self, child)
    return child
end

local function define(category, kind, key, default, options)
    local setting = setmetatable({
        store = category.store,
        kind = kind,
        key = key,
        path = child_path(category, key),
        listeners = {},
    }, Setting)
    for name, value in pairs(options or {}) do
        setting[name] = value
    end
    setting.default = kinds[kind](setting, default)
    assert(setting.default ~= nil, "settings: bad default for " .. setting.path)
    setting.value = copy_value(setting.default)
    add(category, setting)
    local store = category.store
    store.by_path[setting.path] = setting
    -- Created after loading: take the value the file had for it.
    local saved = store.unknown[setting.path]
    if saved ~= nil then
        store.unknown[setting.path] = nil
        setting:apply(saved)
    end
    return setting
end

function Category:bool(key, default)
    return define(self, "bool", key, default)
end

-- options: { min = n, max = n, step = n }
function Category:int(key, default, options)
    return define(self, "int", key, default, options)
end

-- choices: a list of ids
function Category:choice(key, default, choices)
    return define(self, "choice", key, default, { choices = choices })
end

function Category:text(key, default)
    return define(self, "text", key, default)
end

-- A list of chord strings, such as { "Ctrl+Shift+R" }.
function Category:bindings(key, default)
    return define(self, "bindings", key, default)
end

function Setting:get()
    return copy_value(self.value)
end

-- The key of the setting's label in the "settings" string table.
function Setting:label_key()
    return self.path
end

-- Sets a value without saving; true if it changed. Invalid values are
-- logged and ignored.
function Setting:apply(value)
    local checked = kinds[self.kind](self, value)
    if checked == nil then
        log.warn("settings: ignoring invalid value for %s", self.path)
        return false
    end
    if same(checked, self.value) then
        return false
    end
    self.value = checked
    for _, listener in ipairs(self.listeners) do
        listener(copy_value(checked))
    end
    return true
end

-- Sets and saves; true if the value changed.
function Setting:set(value)
    local changed = self:apply(value)
    if changed then
        self.store:changed()
    end
    return changed
end

function Setting:reset()
    return self:set(copy_value(self.default))
end

-- Calls fn(value) after each change.
function Setting:on_change(fn)
    self.listeners[#self.listeners + 1] = fn
end

function Store:find(path)
    return self.by_path[path]
end

-- Every setting, in tree order.
function Store:all()
    local list = {}
    local function walk(category)
        for _, child in ipairs(category.children) do
            if getmetatable(child) == Category then
                walk(child)
            else
                list[#list + 1] = child
            end
        end
    end
    walk(self.root)
    return list
end

-- The file's text for the current values and the unknown keys.
function Store:serialize()
    local values = {}
    for path, value in pairs(self.unknown) do
        values[path] = value
    end
    for path, setting in pairs(self.by_path) do
        values[path] = setting.value
    end
    return json.encode(values) .. "\n"
end

-- Reads the file and applies it; settings defined later pick up their
-- values too. A missing file leaves the defaults; a damaged one is logged
-- and replaced at the next save.
function Store:load()
    self.loaded = true
    local source = self.io.read()
    if source == nil then
        return
    end
    local values, err = json.decode(source)
    if type(values) ~= "table" then
        log.error("settings: the file is damaged (%s); using defaults", tostring(err))
        return
    end
    for path, value in pairs(values) do
        local setting = self.by_path[path]
        if setting then
            setting:apply(value)
        else
            self.unknown[path] = value
        end
    end
    if self:serialize() ~= source then
        self:save()
    end
end

function Store:save()
    local ok, err = self.io.write(self:serialize())
    if not ok then
        log.error("settings: cannot save: %s", tostring(err))
    end
    self.dirty = false
end

function Store:changed()
    -- Saving before the file is read would overwrite it with defaults.
    if self.batching > 0 or not self.loaded then
        self.dirty = true
    else
        self:save()
    end
end

-- Runs fn, saving once at the end if anything changed.
function Store:batch(fn)
    self.batching = self.batching + 1
    local ok, err = pcall(fn)
    self.batching = self.batching - 1
    if self.batching == 0 and self.dirty then
        self:save()
    end
    if not ok then
        error(err, 0)
    end
end

return settings
