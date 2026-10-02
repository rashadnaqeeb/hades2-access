-- Cleaning game text for speech.
--
-- Game text carries display markup: formats ({#BoldFormat}, {#Prev}),
-- variables ({$Keywords.Spell}, {$TooltipData.StatDisplay1}, and
-- [label]{$Keywords.X}, which shows the label instead), icons
-- ({!Icons.Health}), includes ({^...}), control glyphs ({I}, {SI}, {A2}),
-- inline images (@GUI\Icons\GhostPack), layout codes (\Column 400), escaped
-- brackets, and line breaks written as real newlines, as a backslash and n,
-- or as the layout code \break with a spacing (\break 30).
--
-- clean(text, resolve) removes the markup and tidies spacing. `resolve`, if
-- given, is called as resolve(kind, name) for variables ("var"), icons
-- ("icon"), includes ("include") and glyphs ("glyph"), and returns the words
-- to speak in its place, or nil to drop it. The module knows nothing about
-- the game; the mod supplies the resolver.
--
-- Patterns here use explicit byte classes, never %s, %a, %w, %c, %p, %u or
-- %l: those depend on the C locale, and on macOS %s matched byte 0xA0 inside
-- UTF-8 letters and corrupted them.

local text = {}

-- Spacing: ASCII whitespace and the no-break space.
local SPACE = "[ \t\r\n\f\v]"
local NBSP = "\194\160"

local SIGILS = { ["$"] = "var", ["!"] = "icon", ["^"] = "include" }

local function replace_braces(source, resolve)
    -- A bracketed label before a keyword is the word to show for it, as in
    -- "[Elenden Trödler]{$Keywords.Broker}".
    source = source:gsub("%[([^%[%]\\]+)%]{%$Keywords%.[^{}]*}", "%1")
    return (source:gsub("{([#$!^]?)([^{}]*)}", function(sigil, body)
        if sigil == "#" then
            return ""
        end
        local kind = SIGILS[sigil]
        if not kind then
            -- Control glyphs are one capital and up to two capitals or digits.
            if body:find("^[A-Z][A-Z0-9]?[A-Z0-9]?$") then
                kind = "glyph"
            else
                return nil
            end
        end
        local words = resolve and resolve(kind, body)
        if type(words) == "string" then
            -- A value stands in the sentence as written ("50%", "Omega-
            -- Blitz"); an icon or glyph replaces a picture, so it gets
            -- spaces of its own.
            if kind == "var" then
                return words
            end
            return " " .. words .. " "
        end
        return ""
    end))
end

-- A line break: a sentence break unless the text before already ends in
-- punctuation.
local function break_lines(source)
    source = source:gsub("\\n", "\n"):gsub("\\break" .. SPACE .. "*%-?[0-9]*", "\n")
    -- A break with nothing after it ends nothing.
    source = source:gsub(SPACE .. "+$", "")
    return (source:gsub("([^\n]?)" .. SPACE .. "*\n[\n \t\r\f\v]*", function(before)
        if before == "" then
            return ""
        end
        if before:find("^[.,;:!?]$") then
            return before .. " "
        end
        return before .. ". "
    end))
end

function text.clean(source, resolve)
    if source == nil then
        return ""
    end
    source = tostring(source)
    source = replace_braces(source, resolve)
    -- Inline images: an @ and a path up to the next space.
    source = source:gsub("@[^ \t\r\n]+", " ")
    source = break_lines(source)
    -- Layout codes such as \Column 400, and escaped brackets.
    source = source:gsub("\\([A-Za-z]+)" .. SPACE .. "?%-?[0-9]*", " ")
    source = source:gsub("\\([%[%]])", "%1")
    source = source:gsub(NBSP, " ")
    source = source:gsub(SPACE .. "+", " ")
    -- Spaces left before punctuation by removed markup.
    source = source:gsub(" ([.,;:!?])", "%1")
    source = source:gsub("^ ", ""):gsub(" $", "")
    if not source:find("[0-9A-Za-z\128-\255]") then
        return ""
    end
    return source
end

-- Trims ASCII whitespace from both ends.
function text.trim(source)
    return (source:gsub("^" .. SPACE .. "+", ""):gsub(SPACE .. "+$", ""))
end

return text
