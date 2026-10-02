-- Message: text to speak, resolved only when spoken.
--
-- A message is built from parts and turned into text by resolve(), at the
-- moment it is spoken, so the same message follows a language change. Kinds:
-- - message.t(key, vars): the mod's own string from the "ui" table;
--   message.localized(table, key, vars) for another table.
-- - message.game(key, options): the game's own text for a text id, filled
--   in at resolve time (see core.gametext). options: description (the
--   entry's description rather than its name), data (the namespaces its
--   placeholders read, such as { TooltipData = trait }), literal (an id
--   that is not a text entry is spoken as written). Game text is passed
--   through, never re-translated.
-- - message.raw(text, vars): text that is already in the player's language,
--   such as a name read from the game.
-- - message.join(punctuation, ...): parts joined, skipping nil and empty
--   ones. punctuation names what joins them in the player's language
--   (core.locale.punctuation): "list" between items or facts ("a, b"),
--   "words" between words ("Rare with Zeus"; no space in Chinese). Never a
--   literal separator: languages punctuate differently. a .. b joins two
--   messages as "words".
-- Variables are messages too (any other value is shown with tostring), and
-- are resolved when the template is.
--
-- Resolving cleans game markup (core.text). Compose with join and vars,
-- never by resolving parts and gluing strings: that freezes the language
-- and skips cleaning. resolve() belongs only at the edge, where text is
-- spoken or logged.

local locale = require("core.locale")
local text = require("core.text")

local message = {}

local Message = {}
Message.__index = Message

-- How game text and markup are resolved; the mod sets these.
local game_lookup = nil
local markup_resolver = nil

-- game_lookup(key, options) returns the game's finished text for a key, or
-- nil. markup_resolver(kind, name) is passed to core.text.clean for other
-- text.
function message.configure(options)
    game_lookup = options.game
    markup_resolver = options.markup
end

local function new(fields)
    return setmetatable(fields, Message)
end

function message.is(value)
    return getmetatable(value) == Message
end

local function to_message(value)
    if value == nil then
        return nil
    end
    if message.is(value) then
        return value
    end
    return new({ kind = "raw", text = tostring(value) })
end

local function wrap_vars(vars)
    if not vars then
        return nil
    end
    local wrapped = {}
    for name, value in pairs(vars) do
        wrapped[name] = to_message(value)
    end
    return wrapped
end

function message.raw(source, vars)
    if source == nil then
        return message.empty
    end
    return new({ kind = "raw", text = tostring(source), vars = wrap_vars(vars) })
end

function message.localized(table_name, key, vars)
    return new({ kind = "localized", table_name = table_name, key = key, vars = wrap_vars(vars) })
end

function message.t(key, vars)
    return message.localized("ui", key, vars)
end

function message.game(key, options)
    return new({ kind = "game", key = key, options = options })
end

message.empty = new({ kind = "raw", text = "" })

function message.join(punctuation, ...)
    assert(locale.PUNCTUATION[punctuation], "message.join: unknown punctuation " .. tostring(punctuation))
    local parts = {}
    for i = 1, select("#", ...) do
        local part = to_message((select(i, ...)))
        if part and not (part.kind == "raw" and part.text == "" and not part.vars) then
            parts[#parts + 1] = part
        end
    end
    if #parts == 0 then
        return message.empty
    end
    if #parts == 1 then
        return parts[1]
    end
    return new({ kind = "join", parts = parts, punctuation = punctuation })
end

Message.__concat = function(a, b)
    return message.join("words", a, b)
end

-- Every message a message is built from, at any depth (the parts of joins
-- and the variables of templates), joins left out: for finding what a
-- composed text refers to, such as the keywords in its game text.
function message.leaves(msg, into)
    into = into or {}
    if not message.is(msg) then
        return into
    end
    if msg.kind == "join" then
        for _, part in ipairs(msg.parts) do
            message.leaves(part, into)
        end
        return into
    end
    into[#into + 1] = msg
    for _, value in pairs(msg.vars or {}) do
        message.leaves(value, into)
    end
    return into
end

-- The text before cleaning: templates filled, game text looked up.
function Message:resolve_raw()
    local kind = self.kind
    if kind == "join" then
        -- A part that already ends a clause ("upgrades.") is followed by
        -- only the space between words, not a second mark.
        local texts = {}
        for _, part in ipairs(self.parts) do
            local resolved = part:resolve()
            if resolved ~= "" then
                if #texts > 0 then
                    local ended = text.ends_clause(texts[#texts])
                    texts[#texts + 1] = locale.punctuation(ended and "words" or self.punctuation)
                end
                texts[#texts + 1] = resolved
            end
        end
        return table.concat(texts)
    end
    if kind == "game" then
        return game_lookup and game_lookup(self.key, self.options) or ""
    end
    local template, language
    if kind == "raw" then
        template = self.text
    elseif kind == "localized" then
        template, language = locale.get(self.table_name, self.key)
        template = template or self.key
    end
    return locale.format(template, self.vars, function(value)
        return value:resolve()
    end, language)
end

-- The text to speak: resolved, with markup cleaned (game text arrives
-- finished).
function Message:resolve()
    if self.kind == "join" or self.kind == "game" then
        return self:resolve_raw()
    end
    return text.clean(self:resolve_raw(), markup_resolver)
end

Message.__tostring = function(self)
    return self:resolve()
end

return message
