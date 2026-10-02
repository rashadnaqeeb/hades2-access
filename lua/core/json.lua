-- JSON for the mod's own files: string tables and settings.
--
-- decode(text) returns a value, or nil and an error with a byte position.
-- Objects become tables keyed by string, arrays become sequences, null
-- becomes json.null. encode(value) writes objects with keys sorted, one
-- pair per line, so files diff cleanly; a table is an array when its keys
-- are exactly 1..n and it is not empty.

local json = {}

json.null = setmetatable({}, { __tostring = function() return "null" end })

local escapes = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

local function utf8_char(code)
    if code < 0x80 then
        return string.char(code)
    elseif code < 0x800 then
        return string.char(0xC0 + math.floor(code / 0x40), 0x80 + code % 0x40)
    elseif code < 0x10000 then
        return string.char(0xE0 + math.floor(code / 0x1000), 0x80 + math.floor(code / 0x40) % 0x40, 0x80 + code % 0x40)
    end
    return string.char(
        0xF0 + math.floor(code / 0x40000),
        0x80 + math.floor(code / 0x1000) % 0x40,
        0x80 + math.floor(code / 0x40) % 0x40,
        0x80 + code % 0x40
    )
end

local Decoder = {}
Decoder.__index = Decoder

function Decoder:fail(message)
    error({ json_error = message .. " at byte " .. self.pos }, 0)
end

function Decoder:skip()
    local _, finish = self.text:find("^[ \t\r\n]*", self.pos)
    self.pos = finish + 1
end

function Decoder:string()
    local parts = {}
    local pos = self.pos + 1
    while true do
        local start, finish, chunk, special = self.text:find('^([^"\\]*)(["\\]?)', pos)
        if not start or special == "" then
            self.pos = pos
            self:fail("unterminated string")
        end
        parts[#parts + 1] = chunk
        pos = finish + 1
        if special == '"' then
            break
        end
        local kind = self.text:sub(pos, pos)
        if kind == "u" then
            local hex = self.text:match("^%x%x%x%x", pos + 1)
            if not hex then
                self.pos = pos
                self:fail("bad unicode escape")
            end
            local code = tonumber(hex, 16)
            pos = pos + 5
            if code >= 0xD800 and code <= 0xDBFF then
                local low = self.text:match("^\\u(%x%x%x%x)", pos)
                if low then
                    code = 0x10000 + (code - 0xD800) * 0x400 + (tonumber(low, 16) - 0xDC00)
                    pos = pos + 6
                end
            end
            parts[#parts + 1] = utf8_char(code)
        elseif escapes[kind] then
            parts[#parts + 1] = escapes[kind]
            pos = pos + 1
        else
            self.pos = pos
            self:fail("bad escape")
        end
    end
    self.pos = pos
    return table.concat(parts)
end

function Decoder:value()
    self:skip()
    local char = self.text:sub(self.pos, self.pos)
    if char == "{" then
        local object = {}
        self.pos = self.pos + 1
        self:skip()
        if self.text:sub(self.pos, self.pos) == "}" then
            self.pos = self.pos + 1
            return object
        end
        while true do
            self:skip()
            if self.text:sub(self.pos, self.pos) ~= '"' then
                self:fail("expected a key")
            end
            local key = self:string()
            self:skip()
            if self.text:sub(self.pos, self.pos) ~= ":" then
                self:fail("expected ':'")
            end
            self.pos = self.pos + 1
            object[key] = self:value()
            self:skip()
            local next_char = self.text:sub(self.pos, self.pos)
            self.pos = self.pos + 1
            if next_char == "}" then
                return object
            elseif next_char ~= "," then
                self.pos = self.pos - 1
                self:fail("expected ',' or '}'")
            end
        end
    elseif char == "[" then
        local array = {}
        self.pos = self.pos + 1
        self:skip()
        if self.text:sub(self.pos, self.pos) == "]" then
            self.pos = self.pos + 1
            return array
        end
        while true do
            array[#array + 1] = self:value()
            self:skip()
            local next_char = self.text:sub(self.pos, self.pos)
            self.pos = self.pos + 1
            if next_char == "]" then
                return array
            elseif next_char ~= "," then
                self.pos = self.pos - 1
                self:fail("expected ',' or ']'")
            end
        end
    elseif char == '"' then
        return self:string()
    end
    local number = self.text:match("^-?%d+%.?%d*[eE]?[-+]?%d*", self.pos)
    if number and number ~= "" and number ~= "-" then
        self.pos = self.pos + #number
        local value = tonumber(number)
        if value == nil then
            self:fail("bad number")
        end
        return value
    end
    for word, value in pairs({ ["true"] = true, ["false"] = false, ["null"] = json.null }) do
        if self.text:sub(self.pos, self.pos + #word - 1) == word then
            self.pos = self.pos + #word
            return value
        end
    end
    self:fail("unexpected character")
end

function json.decode(text)
    if type(text) ~= "string" then
        return nil, "not text"
    end
    local decoder = setmetatable({ text = text, pos = 1 }, Decoder)
    local ok, result = pcall(function()
        local value = decoder:value()
        decoder:skip()
        if decoder.pos <= #text then
            decoder:fail("trailing text")
        end
        return value
    end)
    if ok then
        return result
    end
    if type(result) == "table" and result.json_error then
        return nil, result.json_error
    end
    error(result, 0)
end

local function encode_string(text)
    return '"' .. text:gsub('[\0-\31"\\]', function(char)
        local named = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
        return named[char] or string.format("\\u%04x", char:byte())
    end) .. '"'
end

local function is_array(value)
    local count = 0
    for _ in pairs(value) do
        count = count + 1
    end
    return count > 0 and count == #value
end

local function encode(value, indent)
    local kind = type(value)
    if value == json.null or value == nil then
        return "null"
    elseif kind == "boolean" then
        return tostring(value)
    elseif kind == "number" then
        if value ~= value or value == math.huge or value == -math.huge then
            return "null"
        end
        if value == math.floor(value) and math.abs(value) < 2 ^ 53 then
            return string.format("%d", value)
        end
        return string.format("%.14g", value)
    elseif kind == "string" then
        return encode_string(value)
    elseif kind == "table" then
        local inner = indent .. "  "
        if is_array(value) then
            local items = {}
            for i = 1, #value do
                items[i] = encode(value[i], inner)
            end
            return "[" .. table.concat(items, ", ") .. "]"
        end
        local keys = {}
        for key in pairs(value) do
            if type(key) ~= "string" then
                error("json: object keys must be strings", 0)
            end
            keys[#keys + 1] = key
        end
        if #keys == 0 then
            return "{}"
        end
        table.sort(keys)
        local lines = {}
        for i, key in ipairs(keys) do
            lines[i] = inner .. encode_string(key) .. ": " .. encode(value[key], inner)
        end
        return "{\n" .. table.concat(lines, ",\n") .. "\n" .. indent .. "}"
    end
    error("json: cannot encode a " .. kind, 0)
end

function json.encode(value)
    return encode(value, "")
end

return json
