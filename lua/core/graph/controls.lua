-- Control types and the controls screens build from them.
--
-- A control type is a value, not a class: its key (for the player's
-- announcement settings), the order its parts are spoken in, and the parts
-- every control of the type shares (the role word, such as "button").
--
-- controls.make(type_key, spec) turns a spec into a control (see
-- core.graph.builder). Spec fields that become parts, each a Message, a
-- string, or a function returning one or nil (functions are read when
-- spoken, so they follow the game):
--   label        the name (the first part)
--   value        a level, count, amount or setting value (live)
--   selected     non-empty when this is the chosen option (live); also
--                where a fresh screen lands
--   state        equipped, locked, purchased and the like (live)
--   disabled     non-empty when it cannot be used now (live)
--   description  what it does
--   details      everything further (stat lines, flavor)
--   panel        what the screen shows beside the control once the cursor
--                is on it, often a frame later (an info panel) (live)
--   tooltips     explanations of terms in the text (keyword definitions),
--                spoken after a pause (core.graph.announcer.deferred)
--   parts        extra parts, appended as given
--   source       a function returning a snapshot of the game thing the
--                control reads, taken once per readout and passed to every
--                part function, so a control built from one game table
--                reads it once rather than once per part
-- Every other field (activate, adjust, feedback, land, ref, land_group)
-- is copied onto the control as is. feedback, a function returning what to
-- say after activate or adjust, defaults to the value for toggles, sliders
-- and choices.

local message = require("core.message")

local controls = {}

-- Part kinds in the order most types speak them. "position" (the
-- automatic "n of m") ends the readout (decision, player); only the
-- tooltips, spoken after a pause, come later.
local ORDER = { "label", "role", "value", "selected", "state", "disabled", "description", "details", "panel",
    "position", "tooltips" }

local function role(key)
    return { kind = "role", text = message.t("role." .. key) }
end

controls.types = {
    -- A plain action.
    button = { key = "button", order = ORDER, parts = { role("button") } },
    -- A game item: a boon, keepsake, card, resource. Its name says what it
    -- is, so no role word.
    item = { key = "item", order = ORDER },
    -- On or off.
    toggle = { key = "toggle", order = ORDER, parts = { role("toggle") } },
    -- A value changed with left and right.
    slider = { key = "slider", order = ORDER, parts = { role("slider") } },
    -- One of several options, cycled with left and right.
    choice = { key = "choice", order = ORDER, parts = { role("choice") } },
    -- A tab of a screen.
    tab = { key = "tab", order = ORDER, parts = { role("tab") } },
    -- A line of text to read.
    text = { key = "text", order = ORDER },
    -- An expandable group header; its state word comes from the announcer.
    group = { key = "group", order = ORDER },
}

local PART_FIELDS = {
    { field = "label", kind = "label" },
    { field = "value", kind = "value", live = true },
    { field = "selected", kind = "selected", live = true },
    { field = "state", kind = "state", live = true },
    { field = "disabled", kind = "disabled", live = true },
    { field = "description", kind = "description" },
    { field = "details", kind = "details" },
    { field = "panel", kind = "panel", live = true },
    { field = "tooltips", kind = "tooltips" },
}

local FEEDS_BACK_VALUE = { toggle = true, slider = true, choice = true }

local PART_FIELD_SET = { parts = true, type = true }
for _, entry in ipairs(PART_FIELDS) do
    PART_FIELD_SET[entry.field] = true
end

function controls.make(type_key, spec)
    local type_ = controls.types[type_key]
    assert(type_, "controls: unknown type " .. tostring(type_key))
    local control = { type = type_, parts = {} }
    for _, entry in ipairs(PART_FIELDS) do
        local text = spec[entry.field]
        if text ~= nil then
            control.parts[#control.parts + 1] = {
                kind = entry.kind,
                text = text,
                live = entry.live and type(text) == "function",
            }
        end
    end
    for _, part in ipairs(spec.parts or {}) do
        control.parts[#control.parts + 1] = part
    end
    for field, value in pairs(spec) do
        if not PART_FIELD_SET[field] then
            control[field] = value
        end
    end
    if control.feedback == nil and FEEDS_BACK_VALUE[type_key] and type(spec.value) == "function" then
        control.feedback = spec.value
    end
    return control
end

for key in pairs(controls.types) do
    controls[key] = function(spec)
        return controls.make(key, spec)
    end
end

-- A control whose label is a Message or string, for a quick text line.
function controls.line(text)
    return controls.make("text", { label = text })
end

return controls
