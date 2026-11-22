--[=[---------------------------------------------------------------------
  Json — a strict JSON reader and writer, for the exchange with
  forevercommunity.org (CommunityExport.lua, CommunityImport.lua, and
  docs/forevercommunity-format.md, the contract). An addon cannot load a
  library, so it is written here, in Lua 5.1.

  READING: Json.decode(text, opts) -> value, or nil, why, at

  RFC 8259, and nothing past it:

    - one value, with only space, tab, line feed and carriage return
      around it and between its tokens; nothing after it
    - objects with string keys, each key once; arrays; strings; numbers;
      true, false and null
    - strings: no raw control character (U+0000 to U+001F), only the
      escapes \" \\ \/ \b \f \n \r \t and \uXXXX (a surrogate pair for a
      code point past U+FFFF, never half of one), and valid UTF-8 (no
      overlong form, no surrogate, nothing past U+10FFFF)
    - numbers: -?(0|[1-9][0-9]*)(.[0-9]+)?([eE][+-]?[0-9]+)?, finite, and
      at most 2^53 either way: every whole number up to there is exact in
      a double, the only number type the game's Lua has. Whole digits are
      compared as digits (2^53 + 1 is refused, never rounded); one with a
      point or an exponent must be under 2^53
    - opts.maxBytes (Json.MAX_BYTES) and opts.maxDepth (Json.MAX_DEPTH,
      arrays and objects inside each other) bound what is read, so no
      paste can run the reader out of memory or stack

  Anything else is refused: nil, a reason in plain words ("that isn't
  JSON: a string never ends, at character 812") and the byte it was
  found at. Never a Lua error.

  What comes back: an object is a table of its keys, an array a table
  1..n; Json.isObject and Json.isArray tell them apart (an empty one
  too). null is Json.NULL, inside arrays and objects alike, so an array
  never has a hole. Numbers are Lua numbers; -0 comes back as 0.

  WRITING: Json.encode(value) -> text, or nil and why

  Compact, on one line, the same bytes for the same data: object keys
  sorted (byte order), arrays in their own order. A table is an array
  when its keys are exactly 1..n (counted, never #), an object when its
  keys are all strings; an empty table is an array unless Json.object
  made it (or Json.decode read it as an object). Json.NULL is null.
  Strings: UTF-8 kept, a byte that is not part of valid UTF-8 replaced
  (U+FFFD); every control character, ", \ and | escaped ("|" starts an
  escape in a WoW edit box, so a raw one could change what is copied).
  Whole numbers up to 2^53 with no decimal point; others in the fewest
  digits that read back to the same double. Refused: NaN and infinity, a
  number past 2^53 (the reader would refuse it), a table holding itself,
  mixed or other keys, functions and the like.
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local Json = {}
ns.Json = Json

Json.MAX_BYTES = 1048576   -- 1 MiB: five times the largest paste the site expects
Json.MAX_DEPTH = 32
Json.MAX_INT   = 2 ^ 53

--- JSON null. A Lua table cannot hold nil.
Json.NULL = setmetatable({}, { __tostring = function() return "null" end })

local OBJECT = { __metatable = "Json.object" }
local ARRAY  = { __metatable = "Json.array" }

--- t marked as a JSON object (an empty one writes {}). Returns t.
function Json.object(t)
    return setmetatable(t or {}, OBJECT)
end

--- t marked as a JSON array. Returns t.
function Json.array(t)
    return setmetatable(t or {}, ARRAY)
end

function Json.isObject(v)
    return type(v) == "table" and getmetatable(v) == "Json.object"
end

function Json.isArray(v)
    return type(v) == "table" and getmetatable(v) == "Json.array"
end

-- ---------------------------------------------------------------------
-- UTF-8
-- ---------------------------------------------------------------------

--- The length of the valid UTF-8 sequence starting at byte i of s, or
--- nil: overlong forms, UTF-16 surrogates and code points past U+10FFFF
--- are not UTF-8.
local function sequenceAt(s, i)
    local c = s:byte(i)
    if c < 0x80 then
        return 1
    end

    local len
    if c >= 0xC2 and c <= 0xDF then
        len = 2
    elseif c >= 0xE0 and c <= 0xEF then
        len = 3
    elseif c >= 0xF0 and c <= 0xF4 then
        len = 4
    else
        return nil
    end

    if i + len - 1 > #s then
        return nil
    end
    for j = i + 1, i + len - 1 do
        local cc = s:byte(j)
        if cc < 0x80 or cc > 0xBF then
            return nil
        end
    end

    local c2 = s:byte(i + 1)
    if (c == 0xE0 and c2 < 0xA0) or (c == 0xED and c2 > 0x9F) or (c == 0xF0 and c2 < 0x90) or (c == 0xF4 and c2 > 0x8F) then
        return nil
    end

    return len
end

--- The first byte of s that is not part of valid UTF-8, or nil.
local function badByte(s)
    if not s:find("[\128-\255]") then
        return nil
    end

    local i, n = 1, #s
    while i <= n do
        local len = sequenceAt(s, i)
        if not len then
            return i
        end
        i = i + len
    end

    return nil
end

local REPLACEMENT = "\239\191\189"   -- U+FFFD

--- s with every byte that is not part of valid UTF-8 replaced.
local function cleanUTF8(s)
    if not badByte(s) then
        return s
    end

    local out, i, n = {}, 1, #s
    while i <= n do
        local len = sequenceAt(s, i)
        if len then
            out[#out + 1] = s:sub(i, i + len - 1)
            i = i + len
        else
            out[#out + 1] = REPLACEMENT
            i = i + 1
        end
    end

    return table.concat(out)
end

--- A code point as UTF-8.
local function utf8Of(cp)
    if cp < 0x80 then
        return string.char(cp)
    elseif cp < 0x800 then
        return string.char(0xC0 + math.floor(cp / 0x40), 0x80 + cp % 0x40)
    elseif cp < 0x10000 then
        return string.char(0xE0 + math.floor(cp / 0x1000), 0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
    end

    return string.char(0xF0 + math.floor(cp / 0x40000), 0x80 + math.floor(cp / 0x1000) % 0x40,
        0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
end

-- ---------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------

-- Thrown inside the reader, caught by Json.decode: { what, at }.
local Refusal = {}

local function refuse(what, at)
    error(setmetatable({ what = what, at = at }, Refusal), 0)
end

local ESCAPES = { [34] = '"', [92] = "\\", [47] = "/", [98] = "\b", [102] = "\f", [110] = "\n", [114] = "\r", [116] = "\t" }

local readValue   -- arrays and objects recurse into it

--- Past the whitespace from i: the next token's position.
local function skip(s, i)
    return s:match("^[ \t\n\r]*()", i)
end

--- Four hex digits at i, as a number, or a refusal.
local function hex4(s, i, at)
    local digits = s:match("^%x%x%x%x", i)
    if not digits then
        refuse(L["\\u is not followed by four hex digits"], at)
    end

    return tonumber(digits, 16)
end

--- The string whose opening quote is at i: its text, and the position
--- after its closing quote.
local function readString(s, i)
    local parts, j = {}, i + 1

    while true do
        local k = s:find('["\\%c]', j)
        if not k then
            refuse(L["a string never ends"], i)
        end
        if k > j then
            local chunk = s:sub(j, k - 1)
            local bad = badByte(chunk)
            if bad then
                refuse(L["a string is not valid UTF-8"], j + bad - 1)
            end
            parts[#parts + 1] = chunk
        end

        local c = s:byte(k)
        if c == 34 then
            return table.concat(parts), k + 1
        elseif c == 127 then
            -- DEL is a control character to Lua's %c, not to JSON.
            parts[#parts + 1] = "\127"
            j = k + 1
        elseif c ~= 92 then
            refuse(L["a control character is inside a string (write it as \\u00%02X)"]:format(c), k)
        else
            local e = s:byte(k + 1)
            if ESCAPES[e] then
                parts[#parts + 1] = ESCAPES[e]
                j = k + 2
            elseif e == 117 then
                local cp = hex4(s, k + 2, k)
                j = k + 6
                if cp >= 0xD800 and cp <= 0xDBFF then
                    -- The first half of a surrogate pair: the second must follow.
                    if s:sub(j, j + 1) ~= "\\u" then
                        refuse(L["half of a surrogate pair"], k)
                    end
                    local low = hex4(s, j + 2, j)
                    if low < 0xDC00 or low > 0xDFFF then
                        refuse(L["half of a surrogate pair"], k)
                    end
                    cp = 0x10000 + (cp - 0xD800) * 0x400 + (low - 0xDC00)
                    j = j + 6
                elseif cp >= 0xDC00 and cp <= 0xDFFF then
                    refuse(L["half of a surrogate pair"], k)
                end
                parts[#parts + 1] = utf8Of(cp)
            else
                refuse(L["an escape JSON doesn't have"], k)
            end
        end
    end
end

--- The number at i, and the position after it.
local function readNumber(s, i)
    local j = i
    if s:byte(j) == 45 then
        j = j + 1
    end

    local whole = s:match("^%d+", j)
    if not whole then
        refuse(L["a number has no digits"], i)
    end
    if #whole > 1 and whole:byte(1) == 48 then
        refuse(L["a number starts with a 0"], i)
    end
    j = j + #whole

    if s:byte(j) == 46 then
        local frac = s:match("^%d+", j + 1)
        if not frac then
            refuse(L["a number has no digits after its point"], i)
        end
        j = j + 1 + #frac
    end

    local e = s:byte(j)
    if e == 101 or e == 69 then
        j = j + 1
        local sign = s:byte(j)
        if sign == 43 or sign == 45 then
            j = j + 1
        end
        local exp = s:match("^%d+", j)
        if not exp then
            refuse(L["a number has no digits in its exponent"], i)
        end
        j = j + #exp
    end

    -- At most 2^53 either way. A whole number is compared digit by digit:
    -- every Lua reads 2^53 + 1 as something else (a double rounds it to
    -- 2^53, a 64-bit integer keeps it). Written with a point or an
    -- exponent, a number must be under 2^53.
    local n = tonumber(s:sub(i, j - 1))
    local plain = j == i + #whole + (s:byte(i) == 45 and 1 or 0)
    local tooBig
    if plain then
        tooBig = #whole > 16 or (#whole == 16 and whole > "9007199254740992")
    else
        tooBig = not n or n ~= n or n >= Json.MAX_INT or n <= -Json.MAX_INT
    end
    if tooBig then
        refuse(L["a number is larger than 2^53"], i)
    end
    if n == 0 then
        n = 0   -- -0 is the same number
    end

    return n, j
end

local function readArray(s, i, depth, opts)
    if depth >= opts.maxDepth then
        refuse(L["arrays and objects are nested more than %s deep"]:format(tostring(opts.maxDepth)), i)
    end

    local out, n = Json.array({}), 0
    local j = skip(s, i + 1)
    if s:byte(j) == 93 then
        return out, j + 1
    end

    while true do
        local v
        v, j = readValue(s, j, depth + 1, opts)
        n = n + 1
        out[n] = v
        j = skip(s, j)

        local c = s:byte(j)
        if c == 93 then
            return out, j + 1
        elseif c ~= 44 then
            refuse(L["an array is missing a comma or its ]"], j)
        end
        j = skip(s, j + 1)
    end
end

local function readObject(s, i, depth, opts)
    if depth >= opts.maxDepth then
        refuse(L["arrays and objects are nested more than %s deep"]:format(tostring(opts.maxDepth)), i)
    end

    local out = Json.object({})
    local j = skip(s, i + 1)
    if s:byte(j) == 125 then
        return out, j + 1
    end

    while true do
        if s:byte(j) ~= 34 then
            refuse(L["an object's key is not a string"], j)
        end

        local key, at = nil, j
        key, j = readString(s, j)
        if out[key] ~= nil then
            refuse(L['the key "%s" is in one object twice']:format(key), at)
        end

        j = skip(s, j)
        if s:byte(j) ~= 58 then
            refuse(L["a key is not followed by :"], j)
        end

        out[key], j = readValue(s, skip(s, j + 1), depth + 1, opts)
        j = skip(s, j)

        local c = s:byte(j)
        if c == 125 then
            return out, j + 1
        elseif c ~= 44 then
            refuse(L["an object is missing a comma or its }"], j)
        end
        j = skip(s, j + 1)
    end
end

readValue = function(s, i, depth, opts)
    local c = s:byte(i)

    if c == 123 then
        return readObject(s, i, depth, opts)
    elseif c == 91 then
        return readArray(s, i, depth, opts)
    elseif c == 34 then
        return readString(s, i)
    elseif c == 45 or (c and c >= 48 and c <= 57) then
        return readNumber(s, i)
    elseif s:sub(i, i + 3) == "true" then
        return true, i + 4
    elseif s:sub(i, i + 4) == "false" then
        return false, i + 5
    elseif s:sub(i, i + 3) == "null" then
        return Json.NULL, i + 4
    elseif not c then
        refuse(L["it ends where a value should be"], i)
    end

    refuse(L["there is something here that is no JSON value"], i)
end

--- text as a Lua value (see the header), or nil, why and the byte.
function Json.decode(text, opts)
    if type(text) ~= "string" then
        return nil, L["that isn't JSON: there is no text"], 1
    end

    opts = type(opts) == "table" and opts or {}
    local limits = {
        maxBytes = tonumber(opts.maxBytes) or Json.MAX_BYTES,
        maxDepth = tonumber(opts.maxDepth) or Json.MAX_DEPTH,
    }
    if #text > limits.maxBytes then
        return nil, L["that is too long: %d bytes, and at most %d are read"]:format(#text, limits.maxBytes), 1
    end

    local ok, value, at = pcall(function()
        local v, j = readValue(text, skip(text, 1), 0, limits)
        j = skip(text, j)
        if j <= #text then
            refuse(L["there is more after the end"], j)
        end

        return v, j
    end)

    if ok then
        return value
    end
    if getmetatable(value) == Refusal then
        return nil, L["that isn't JSON: %s, at character %d"]:format(value.what, value.at), value.at
    end

    -- Not one of ours: a fault in this file, never to be passed off as a
    -- reason about the paste.
    error(value, 0)
end

-- ---------------------------------------------------------------------
-- Writing
-- ---------------------------------------------------------------------

local function escapeChar(c)
    if c == '"' then
        return '\\"'
    elseif c == "\\" then
        return "\\\\"
    end

    return ("\\u%04X"):format(c:byte())
end

local function writeString(s)
    return '"' .. (cleanUTF8(s):gsub('[%c"\\|]', escapeChar)) .. '"'
end

local NUMBER_FORMATS = { "%.15g", "%.16g", "%.17g" }

local function writeNumber(v)
    if v ~= v or v == math.huge or v == -math.huge then
        return nil, "NaN and infinity have no JSON form"
    end
    if v == 0 then
        return "0"
    end
    if v > Json.MAX_INT or v < -Json.MAX_INT then
        return nil, "a number past 2^53 has no exact JSON form"
    end
    if v == math.floor(v) then
        return ("%.0f"):format(v)
    end

    for _, f in ipairs(NUMBER_FORMATS) do
        local text = f:format(v)
        if tonumber(text) == v then
            return text
        end
    end

    return ("%.17g"):format(v)
end

local writeValue   -- tables recurse into it

--- n if t's keys are exactly 1..n; 0 for an empty table; nil otherwise.
local function listLength(t)
    local count, max = 0, 0
    for k in pairs(t) do
        if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then
            return nil
        end
        count = count + 1
        if k > max then
            max = k
        end
    end

    return max == count and count or nil
end

local function writeTable(t, active)
    if active[t] then
        return nil, "a table holds itself"
    end
    active[t] = true

    local parts = {}
    local n = not Json.isObject(t) and listLength(t)
    if n then
        for i = 1, n do
            local text, why = writeValue(t[i], active)
            if not text then
                return nil, why
            end
            parts[i] = text
        end
        active[t] = nil

        return "[" .. table.concat(parts, ",") .. "]"
    end

    local keys = {}
    for k in pairs(t) do
        if type(k) ~= "string" then
            return nil, "an object's keys must all be strings"
        end
        keys[#keys + 1] = k
    end
    table.sort(keys)

    for i, k in ipairs(keys) do
        local text, why = writeValue(t[k], active)
        if not text then
            return nil, why
        end
        parts[i] = writeString(k) .. ":" .. text
    end
    active[t] = nil

    return "{" .. table.concat(parts, ",") .. "}"
end

writeValue = function(v, active)
    if v == Json.NULL then
        return "null"
    end

    local kind = type(v)
    if kind == "string" then
        return writeString(v)
    elseif kind == "number" then
        return writeNumber(v)
    elseif kind == "boolean" then
        return v and "true" or "false"
    elseif kind == "table" then
        return writeTable(v, active)
    end

    return nil, "a " .. kind .. " has no JSON form"
end

--- value as compact JSON (see the header), or nil and why.
function Json.encode(value)
    return writeValue(value, {})
end
