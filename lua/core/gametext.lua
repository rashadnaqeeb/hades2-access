-- Filling in the game's text the way its engine does.
--
-- The game's Lua never builds the text a player sees: it hands the engine a
-- text id and a data table (a text box's LuaKey and LuaValue), and the
-- engine fills placeholders such as {$TooltipData.NewTotal[1]:P} from it.
-- This module does the same, given the text entries (read from the game's
-- text files by the native layer) and the game's globals:
-- - {$Ns.path} looks the path up in the data passed for namespace Ns
--   (TooltipData, TempTextData, ...), else in the global Ns (Keywords,
--   TraitData, CurrentRun, ...). Paths index tables by name and by number:
--   NewTotal[1], ActivationRequirements.[1].Value, ActivationRequirements.1.
--   A step that is all digits is a number.
-- - A number is written plainly, ":P" as a signed percentage (+30%), ":F"
--   as a percentage (30%). The values are already in percent units.
-- - A string that is itself a text id is replaced by that entry's display
--   name, filled in with the same data, and a string holding markup is
--   filled in too. That is how {$Keywords.Echo} becomes "Blitz".
-- - Keywords met along the way are collected, so their definitions (the
--   keyword entry's description) can be offered as details.
-- Icons are spoken as words when the mod's icon table names them, and
-- otherwise dropped with the rest of the markup (core.text). The icon
-- function is given the set of entries being read, outermost to innermost:
-- an entry's own name often shows its icon too ("{!Icons.Health} Life"),
-- and an icon whose words are the entry being read is dropped. A control
-- glyph ({I}) is spoken as what that control is bound to, when the mod can
-- tell.
--
-- Patterns here use explicit byte classes (see core.text).

local text = require("core.text")

local gametext = {}

local MAX_DEPTH = 8

local Resolver = {}
Resolver.__index = Resolver

-- options:
--   entry(id) -> display_name, description (strings or nil; nothing when
--     the id is unknown)
--   global(name) -> the game's global value
--   icon(name) -> words for an icon ("Health" for {!Icons.Health}), or nil
--   glyph(code) -> words for a control glyph ("E" for {I}, given "I"), or nil
function gametext.new(options)
    return setmetatable({ options = options, reading = {} }, Resolver)
end

-- Splits "A.B[1].[2].C" into { "A", "B", 1, 2, "C" }.
local function parse_path(path)
    local steps = {}
    for segment in path:gmatch("[^.]+") do
        local name, rest = segment:match("^([^%[]*)(.*)$")
        if name:find("^[0-9]+$") then
            steps[#steps + 1] = tonumber(name)
        elseif name ~= "" then
            steps[#steps + 1] = name
        end
        for index in rest:gmatch("%[([0-9]+)%]") do
            steps[#steps + 1] = tonumber(index)
        end
    end
    return steps
end

local function format_number(value, style)
    local rounded = math.floor(value * 100 + 0.5) / 100
    local body
    if rounded == math.floor(rounded) then
        body = string.format("%d", rounded)
    else
        body = (string.format("%.2f", rounded):gsub("0+$", ""))
    end
    if style == "P" then
        return (rounded > 0 and "+" or "") .. body .. "%"
    elseif style == "F" then
        return body .. "%"
    end
    return body
end

-- The value at a placeholder's path, or nil.
function Resolver:lookup(path, data)
    local steps = parse_path(path)
    if #steps == 0 then
        return nil
    end
    local value
    if data and data[steps[1]] ~= nil then
        value = data[steps[1]]
    else
        local ok, global = pcall(self.options.global, steps[1])
        value = ok and global or nil
    end
    for i = 2, #steps do
        if type(value) ~= "table" then
            return nil
        end
        value = value[steps[i]]
    end
    return value
end

-- The template for an id: its description or display name, or nil if the
-- id is unknown.
function Resolver:template(id, description)
    local ok, name, desc = pcall(self.options.entry, id)
    if not ok then
        return nil
    end
    if description then
        return desc
    end
    return name
end

-- Expands an entry's template, marking the entry as being read meanwhile.
function Resolver:expand_entry(id, template, context, depth)
    local outer = self.reading[id]
    self.reading[id] = true
    local ok, result = pcall(self.expand, self, template, context, depth)
    self.reading[id] = outer
    if not ok then
        error(result, 0)
    end
    return result
end

-- Fills in and cleans a template. context: { data = namespaces -> tables,
-- keywords = list to collect keyword ids into, or nil }.
function Resolver:expand(template, context, depth)
    depth = depth or 0
    if template == nil then
        return ""
    end
    if depth > MAX_DEPTH then
        return text.clean(template)
    end
    return text.clean(template, function(kind, name)
        return self:resolve_markup(kind, name, context, depth)
    end)
end

-- Words for one piece of markup (see core.text.clean), or nil to drop it.
function Resolver:resolve_markup(kind, name, context, depth)
    if kind == "icon" then
        local icon = name:match("^Icons%.(.+)$")
        if not icon then
            -- An icon named by a variable ({!TempTextData.ResourceIcon})
            -- holds an image path: named as an inline image is.
            local value = self:lookup(name, context.data)
            icon = type(value) == "string" and (value:match("([^\\/]+)$") or value) or name
        end
        return self.options.icon and self.options.icon(icon, self.reading) or nil
    end
    -- An inline image is named in the same table as icons, by its file name.
    if kind == "image" then
        return self.options.icon and self.options.icon(name, self.reading) or nil
    end
    if kind == "glyph" then
        return self.options.glyph and self.options.glyph(name) or nil
    end
    if kind ~= "var" then
        return nil
    end
    local path, style = name:match("^([^:]+):?([A-Za-z]*)$")
    if not path then
        return nil
    end
    local keyword = path:match("^Keywords%.(.+)$")
    local value = self:lookup(path, context.data)
    if keyword and context.keywords and value ~= nil then
        local list = context.keywords
        local seen = false
        for _, known in ipairs(list) do
            seen = seen or known == value
        end
        if not seen then
            list[#list + 1] = value
        end
    end
    if type(value) == "number" then
        return format_number(value, style)
    end
    if type(value) ~= "string" or value == "" then
        return nil
    end
    local nested = self:template(value, false)
    if nested ~= nil then
        return self:expand_entry(value, nested, context, depth + 1)
    end
    if value:find("{", 1, true) then
        return self:expand(value, context, depth + 1)
    end
    return value
end

-- The cleaned text of an entry. options: description (bool), data (the
-- namespaces), keywords (a list to collect into), literal (an unknown id
-- is shown as written, as the engine shows text that is not an id).
function Resolver:text(id, options)
    options = options or {}
    local template = self:template(id, options.description)
    if template == nil then
        if options.literal and not options.description then
            template = id
        else
            return ""
        end
    end
    return self:expand_entry(id, template, { data = options.data, keywords = options.keywords })
end

return gametext
