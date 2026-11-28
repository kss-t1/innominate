-- 1.6.7: Attunement scans and publishing disabled; historical guild sheets are read-only.
local _, ns = ...
local L = ns.L

local Attunements = {}
ns.Attunements = Attunements

Attunements.STATE = { DONE = "done", NO = "no", UNKNOWN = "unknown" }
local STATE = Attunements.STATE

-- ---------------------------------------------------------------------
-- The shipped list
-- ---------------------------------------------------------------------

function Attunements.list()
    return (ns.AttunementData and ns.AttunementData.list) or {}
end

function Attunements.count()
    return #Attunements.list()
end

function Attunements.entry(i)
    return Attunements.list()[i]
end

-- Disabled: never query bags, bank, keyring or quests.
function Attunements.isDone() return nil end
function Attunements.scan() return {done={}, known={}} end

-- ---------------------------------------------------------------------
-- Reading the guild's
-- ---------------------------------------------------------------------

--- A character's set (a copy of its T item), or nil: it has not published
--- one. The name is full or without realm.
function Attunements.sheet(char)
    local Config = ns.Config
    local key = type(char) == "string" and Config.attunementKey(char)

    return key and Config.item(key) or nil
end

--- Every set held, by the character's name without realm. One pass over
--- the copy: a view of the whole guild reads this, not sheet() per name.
function Attunements.sheets()
    local out = {}
    ns.Config.each("T", function(_, item, who)
        out[who] = item
    end)

    return out
end

--- Entry i's state in a set (nil: no set): "done", "no" or "unknown".
function Attunements.state(sheet, i)
    local Config = ns.Config
    if type(sheet) ~= "table" then
        return STATE.UNKNOWN
    elseif Config.bitSet(sheet.done, i) then
        return STATE.DONE
    elseif Config.bitSet(sheet.known, i) then
        return STATE.NO
    end

    return STATE.UNKNOWN
end

--- Every entry's state in a set, in the list's order.
function Attunements.states(sheet)
    local out = {}
    for i = 1, Attunements.count() do
        out[i] = Attunements.state(sheet, i)
    end

    return out
end

-- No live scan: UI falls back to previously published sheets.
function Attunements.live() return nil end
function Attunements.publish() return false end
