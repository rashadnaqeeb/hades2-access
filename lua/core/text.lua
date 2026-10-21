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
-- clean(text, resolve) removes the markup and tidies spacing, and settles
-- words written with an optional ending ("Boon(s)", "God(dess)"). `resolve`, if
-- given, is called as resolve(kind, name) for variables ("var"), icons
-- ("icon"), includes ("include"), glyphs ("glyph") and inline images
-- ("image", by the image's file name: LoadingSymbol_01), and returns the
-- words to speak in its place, or nil to drop it. The module knows nothing
-- about the game; the mod supplies the resolver.
--
-- Patterns here use explicit byte classes, never %s, %a, %w, %c, %p, %u or
-- %l: those depend on the C locale, and on macOS %s matched byte 0xA0 inside
-- UTF-8 letters and corrupted them.

local locale = require("core.locale")
local plural = require("core.plural")

local text = {}

-- Spacing: ASCII whitespace and the no-break space.
local SPACE = "[ \t\r\n\f\v]"
local NBSP = "\194\160"
local BULLET = "\194\183"

local SIGILS = { ["$"] = "var", ["!"] = "icon", ["^"] = "include" }

-- The text at `at`, past spaces and formats.
local function next_text(source, at)
    local rest = source:sub(at)
    repeat
        local before = rest
        rest = rest:gsub("^" .. SPACE .. "+", ""):gsub("^{#[^{}]*}", "")
    until rest == before
    return rest
end

local WORD_BYTE = "[0-9A-Za-z\128-\255]"

-- Whether the text at `at` (past spaces and formats, a variable there
-- filled in) names what `words` name: an icon drawn before its own name
-- ("{!Icons.ManaCrystal} Grasp", "{!Icons.ToolRodIcon}
-- {$...ToolFishingRod.Name}") is not named twice. The name may be the
-- singular or plural ("Fangs" before "Fang"), or, for a name of several
-- words, longer in its last word ("Full Moon" before "Full Moonglow"); a
-- one-word name must match whole ("Life" before "Lifeless" stays).
local function named_after(source, at, words, resolve)
    if words == "" then
        return false
    end
    local rest = next_text(source, at)
    local body, after = rest:match("^{%$([^{}]*)}()")
    if body and resolve then
        local value = resolve("var", body)
        rest = (type(value) == "string" and value or "") .. rest:sub(after)
    end
    if rest:sub(1, #words) == words and not rest:sub(#words + 1, #words + 1):find(WORD_BYTE) then
        return true
    end
    local head, last = words:match("^(.-)([^ ]+)$")
    local word = rest:sub(1, #head) == head and rest:sub(#head + 1):match("^(" .. WORD_BYTE .. "+)")
    if not word then
        return false
    end
    for _, ending in ipairs({ "s", "es" }) do
        if word .. ending == last or last .. ending == word then
            return true
        end
    end
    return head ~= "" and word:sub(1, #last) == last
end

-- Whether another icon the resolver names follows at `at`, past spaces
-- and formats: icons in a row are a list ("Earth, Water, Air").
local function icon_after(source, at, resolve)
    local body = next_text(source, at):match("^{!([^{}]*)}")
    return body ~= nil and type(resolve("icon", body)) == "string"
end

-- Whether a keyword label ("{$Keywords.RecipeSpell}:") follows at `at`,
-- past spaces and formats: a new part of the text, which the game sets off
-- with the picture before it ("12{!Icons.Clock} Recipe: Brew...").
local function label_after(source, at)
    local rest = source:sub(at)
    repeat
        local before = rest
        rest = rest:gsub("^" .. SPACE .. "+", ""):gsub("^{#[^{}]*}", "")
    until rest == before
    local after = rest:match("^{%$Keywords%.[^{}]*}()")
    if not after then
        return false
    end
    return rest:sub(after):gsub("^{#[^{}]*}", ""):sub(1, 1) == ":"
end

local function replace_braces(source, resolve)
    -- A bracketed label before a keyword is the word to show for it, as in
    -- "[Elenden Trödler]{$Keywords.Broker}".
    source = source:gsub("%[([^%[%]\\]+)%]{%$Keywords%.[^{}]*}", "%1")
    return (source:gsub("{([#$!^]?)([^{}]*)}()", function(sigil, body, after)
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
        if kind == "icon" and type(words) == "string" and named_after(source, after, words, resolve) then
            return ""
        end
        if type(words) == "string" then
            -- A value stands in the sentence as written ("50%", "Omega-
            -- Blitz"); an icon or glyph replaces a picture, so it gets
            -- spaces of its own.
            if kind == "var" then
                return words
            end
            if kind == "icon" and label_after(source, after) then
                return " " .. words .. ", "
            end
            -- An icon standing for a line break is the break alone.
            if words == "\n" then
                return words
            end
            if kind == "icon" and icon_after(source, after, resolve) then
                return " " .. words .. locale.punctuation("list")
            end
            return " " .. words .. " "
        end
        return ""
    end))
end

-- Marks that end a clause, after which a line break needs no sentence
-- break of its own: ASCII, and the full-width forms Chinese, Japanese and
-- Korean text uses (。、！？：；，．) and the ellipsis.
local END_MARKS = {
    "\227\128\130", "\227\128\129", "\239\188\129", "\239\188\159", "\239\188\154",
    "\239\188\155", "\239\188\140", "\239\188\142", "\226\128\166",
}

-- Whether text ends in one of those marks.
function text.ends_clause(before)
    if before:find("[.,;:!?]$") then
        return true
    end
    for _, mark in ipairs(END_MARKS) do
        if before:sub(-#mark) == mark then
            return true
        end
    end
    return false
end

-- A line break: the language's sentence break (locale "sentence"), or
-- only the space between words when the text before already ends in a
-- mark.
local function break_lines(source)
    source = source:gsub("\\n", "\n"):gsub("\\break" .. SPACE .. "*%-?[0-9]*", "\n")
    -- A middle dot starting the text or a line is a bullet ("· Found
    -- using..."); inside a word it stays ("N·mare").
    source = source:gsub("^" .. SPACE .. "*" .. BULLET .. SPACE .. "*", ""):gsub("\n" .. SPACE .. "*" .. BULLET .. SPACE .. "*", "\n")
    -- A break with nothing after it ends nothing.
    source = source:gsub(SPACE .. "+$", "")
    local original = source
    return (original:gsub("()" .. SPACE .. "*\n[\n \t\r\f\v]*", function(at)
        if at == 1 then
            return ""
        end
        if text.ends_clause(original:sub(1, at - 1)) then
            return locale.punctuation("words")
        end
        return locale.punctuation("sentence")
    end))
end

-- Letters: ASCII and the bytes of UTF-8 letters.
local LETTERS = "A-Za-z\128-\255"

-- A word written with an optional ending in brackets, as the game writes a
-- count it does not pluralize ("3 Boon(s)", "Begegnung(en)") or a choice of
-- words ("God(dess)"). After a number, the language's plural form for it
-- decides: its "one" form is the word alone, any other takes the ending.
-- With no number, the ending is joined on. (Not right for an ending that
-- replaces the word's own, as Portuguese "região(ões)".)
local function settle_endings(source)
    return (source:gsub("()([" .. LETTERS .. "]+)%(([" .. LETTERS .. "]+)%)", function(at, word, ending)
        local n = source:sub(1, at - 1):match("([0-9]+) $")
        if n then
            local language = locale.language()
            if plural.forms(language)[plural.form(language, tonumber(n))] == "one" then
                return word
            end
        end
        return word .. ending
    end))
end

-- A single line break wrapping a sentence, as written: a space before it,
-- after a lowercase word ("influences your \n {RU} Dash", English only).
-- Lists of prompts are written "Talk\n {SI} Salute" and still break, and a
-- break after markup ("12{!Icons.Clock}\n") is not a wrap.
local function join_wraps(source)
    return (source:gsub("([a-z]) +\\n *([^\\\n])", "%1 %2"):gsub("([a-z]) +\n *([^\n])", "%1 %2"))
end

function text.clean(source, resolve)
    if source == nil then
        return ""
    end
    source = tostring(source)
    source = join_wraps(source)
    source = replace_braces(source, resolve)
    -- Inline images: an @ and a path up to the next space.
    source = source:gsub("@([^ \t\r\n]*)", function(path)
        local words = resolve and resolve("image", path:match("([^\\/]+)$") or path)
        return " " .. (words or "") .. " "
    end)
    source = break_lines(source)
    -- Layout codes such as \Column 400, and escaped brackets.
    source = source:gsub("\\([A-Za-z]+)" .. SPACE .. "?%-?[0-9]*", " ")
    source = source:gsub("\\([%[%]])", "%1")
    source = source:gsub(NBSP, " ")
    source = source:gsub(SPACE .. "+", " ")
    -- Spaces left before punctuation and inside brackets by removed markup.
    source = source:gsub(" ([.,;:!?%)%]])", "%1")
    source = source:gsub("([%(%[]) ", "%1")
    source = source:gsub("^ ", ""):gsub(" $", "")
    source = settle_endings(source)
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
