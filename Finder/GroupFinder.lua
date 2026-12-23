-- Group listings: a member lists a dungeon run, leveling or PvP for a set
-- time, others take a place in it with a role. Kept and synced by Config
-- (C listings, Y places); read only when the tab draws.
local _, ns = ...
local L = ns.L
local GF = {}
ns.GroupFinder = GF

local Config = ns.Config
local bare = ns.Store.bare
local LIM = Config.finderLimits

GF.ROLES = { "T", "H", "D" }

-- English keys, translated where they are shown.
GF.TEXT = {
    NO_LISTING = ns.Lkey("That group listing is gone."),
    NO_PLACE   = ns.Lkey("There's no free place for that role."),
    REMOVED    = ns.Lkey("The lister removed you from this group."),
    READING    = ns.Lkey("Reading the guild roster…"),
    NO_ACTS    = ns.Lkey("Pick at least one place to go."),
    PAST       = ns.Lkey("Pick a time in the future."),
    TOO_FAR    = ns.Lkey("A group can be listed at most 14 days ahead."),
    FULL       = ns.Lkey("The group is full."),
    NOT_IN     = ns.Lkey("You aren't in this group."),
}
local TEXT = GF.TEXT

local function data() return ns.DungeonData or { dungeons = {}, battlegrounds = {} } end

-- A zone's place in this list is its id in saved listings: add at the end only.
local ZONES = {
    {"Dun Morogh",1,14},{"Durotar",1,14},{"Elwynn Forest",1,14},{"Mulgore",1,14},{"Teldrassil",1,14},{"Tirisfal Glades",1,14},{"Zephras Isle",1,14},
    {"Darkshore",8,24},{"Loch Modan",8,24},{"Silverpine Forest",8,24},{"Westfall",8,24},{"The Barrens",8,30},{"Redridge Mountains",13,30},{"Stonetalon Mountains",13,32},
    {"Ashenvale",18,34},{"Duskwood",18,34},{"Hillsbrad Foothills",18,34},{"Wetlands",18,34},{"Thousand Needles",23,40},{"Alterac Mountains",28,44},{"Arathi Highlands",28,44},{"Desolace",28,44},{"Stranglethorn Vale",28,50},
    {"Badlands",33,50},{"Dustwallow Marsh",33,50},{"Swamp of Sorrows",33,50},{"Riverglades",33,54},{"Feralas",38,54},{"Tanaris",38,54},{"The Hinterlands",38,54},
    {"Azshara",43,60},{"Blasted Lands",43,60},{"Searing Gorge",43,60},{"Un'Goro Crater",45,60},{"Felwood",46,60},{"Burning Steppes",48,60},{"Western Plaguelands",48,60},{"Silithus",53,60},{"Eastern Plaguelands",53,63},{"Winterspring",53,63},{"Mount Hyjal",55,60},
    {"Deadwind Pass"},{"Moonglade"},{"Shen'dralas"},
}
local zones = {}
for i, z in ipairs(ZONES) do zones[i] = { n = i, name = z[1], min = z[2], max = z[3] } end

--- What a section's listings can name: dungeons, zones or battlegrounds.
function GF.activities(section)
    if section == "l" then return zones end
    if section == "b" then return data().battlegrounds end
    return data().dungeons
end

function GF.activity(section, n)
    for _, a in ipairs(GF.activities(section)) do
        if a.n == n then return a end
    end
end

function GF.activityNames(section, acts, short)
    local names = {}
    for _, n in ipairs(acts) do
        local a = GF.activity(section, n)
        if a then names[#names + 1] = short and (a.short or a.name) or L[a.name] end
    end
    return table.concat(names, " / ")
end

function GF.level()
    local lvl = UnitLevel and UnitLevel("player")
    return ns.usable(lvl) and type(lvl) == "number" and lvl > 0 and lvl or nil
end

--- Why this character can't list or join now (an English key), or nil.
function GF.block()
    local me = ns.me()
    if not (me and ns.Store.member(me)) then return TEXT.READING end
end

local function fail(cb, why)
    why = L[why]
    if cb then cb(false, why) end
    return false, why
end

local shown = Config.finderShown

-- A player fills their role's slot while it has room, else a free place.
local function count(v)
    v.counts, v.anyUsed = { T = 0, H = 0, D = 0 }, 0
    v.any = v.size - v.slots.T - v.slots.H - v.slots.D
    for _, p in ipairs(v.players) do
        if v.counts[p.role] < v.slots[p.role] then
            v.counts[p.role] = v.counts[p.role] + 1
        else
            v.anyUsed = v.anyUsed + 1
        end
    end
end

local function view(item, id)
    local me = ns.me()
    local mine = me and bare(me)
    local v = {
        id = id, lister = item.lister, section = item.section, acts = item.acts, start = item.start,
        size = item.size, slots = item.slots, note = item.note or "", players = {},
        mine = mine ~= nil and bare(item.lister) == mine,
    }
    if item.solo then
        v.solo = true
        v.role = item.slots.T == 1 and "T" or (item.slots.H == 1 and "H" or "D")
        v.players[1] = { player = item.lister, role = v.role, t = item.created }
        count(v)
        return v
    end
    local out = {}
    for _, n in ipairs(item.out) do out[n] = true end
    v.removedMe = mine ~= nil and out[mine] == true
    local recorded = {}
    Config.each("Y", function(_, y, _, who)
        recorded[who] = true
        if not y.withdrawn and not out[who] then
            v.players[#v.players + 1] = { player = y.player, role = y.role, t = y.t }
            if who == mine then v.myRole = y.role end
        end
    end, id)
    -- An explicit signup or withdrawal always overrides the leader's snapshot.
    for _, m in ipairs(item.party or {}) do
        if not recorded[m.name] and not out[m.name] then
            local player = ns.Store.canonical and ns.Store.canonical(m.name) or m.name
            v.players[#v.players + 1] = { player = player, role = m.role, t = item.created, imported = true }
            if m.name == mine then v.myRole = m.role end
        end
    end
    table.sort(v.players, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        return a.player < b.player
    end)
    count(v)
    return v
end

--- The shown listings of a section, soonest first.
function GF.listings(section)
    local out = {}
    Config.each("C", function(_, item, id)
        if item.section == section and shown(item) then out[#out + 1] = view(item, id) end
    end)
    table.sort(out, function(a, b)
        if a.start ~= b.start then return a.start < b.start end
        return a.id < b.id
    end)
    return out
end

function GF.listing(id)
    local item = Config.item(Config.finderKey(id))
    return item and shown(item) and view(item, id) or nil
end

--- Is there a place for role in v, not counting our own?
function GF.roleOpen(v, role)
    if v.solo then return false end
    local others = { size = v.size, slots = v.slots, players = {} }
    for _, p in ipairs(v.players) do
        if bare(p.player) ~= bare(ns.me() or "") then others.players[#others.players + 1] = p end
    end
    count(others)
    return others.counts[role] < v.slots[role] or others.anyUsed < others.any
end

-- def: section, acts (list), start, size, slots { T, H, D }, note, now (it's
-- listed to start at once: no time to check). An edit (created, was: the
-- listing's) may keep a start already past.
local function checked(def, created, was)
    if #def.acts == 0 then return TEXT.NO_ACTS end
    if def.now then return end
    if def.start ~= was and def.start <= ns.now() then return TEXT.PAST end
    if def.start > (created or ns.now()) + LIM.ahead then return TEXT.TOO_FAR end
end

--- List a new group; role (optional): our own place in it. def.now:
--- it starts at once. cb(ok, why, id).
function GF.create(def, role, cb)
    local why = GF.block() or checked(def)
    if why then return fail(cb, why) end
    if role and def.slots[role] == 0 and def.size == def.slots.T + def.slots.H + def.slots.D then
        return fail(cb, TEXT.NO_PLACE)
    end
    local lid = Config.newFinderListing()
    if not lid then return fail(cb, TEXT.READING) end
    -- Receivers refuse a start before the created stamp, which may be ahead of now.
    if def.now then def.start = Config.splitId(lid) end
    local list = { { Config.finderKey(lid), {
        section = def.section, acts = def.acts, start = def.start, size = def.size, slots = def.slots,
        solo = def.solo, note = def.note, party = def.party, out = {},
    } } }
    if role and not def.solo then list[2] = { Config.finderJoinKey(lid, ns.me()), { role = role } } end
    return Config.putMany(list, function(ok, err)
        if cb then cb(ok, err, lid) end
    end)
end

local function own(id, cb)
    local key = Config.finderKey(id)
    local item = key and Config.item(key)
    if not item or not shown(item) then return nil, fail(cb, TEXT.NO_LISTING) end
    return key, item
end

function GF.edit(id, def, cb)
    local why = GF.block()
    if why then return fail(cb, why) end
    local key, item = own(id, cb)
    if not key then return false end
    if (item.solo or false) ~= (def.solo or false) then return fail(cb, TEXT.NO_LISTING) end
    why = checked(def, item.created, item.start)
    if why then return fail(cb, why) end
    item.acts, item.start, item.size, item.slots, item.note = def.acts, def.start, def.size, def.slots, def.note
    return Config.put(key, item, cb)
end

function GF.cancel(id, cb)
    local key, item = own(id, cb)
    if not key then return false end
    item.cancelled = true
    return Config.put(key, item, cb)
end

--- Take a player's place away (the lister only).
function GF.remove(id, player, cb)
    local key, item = own(id, cb)
    if not key then return false end
    if item.solo then return fail(cb, TEXT.NOT_IN) end
    item.out[#item.out + 1] = bare(player)
    return Config.put(key, item, cb)
end

function GF.join(id, role, cb)
    local why = GF.block()
    if why then return fail(cb, why) end
    local v = GF.listing(id)
    if not v then return fail(cb, TEXT.NO_LISTING) end
    if v.removedMe then return fail(cb, TEXT.REMOVED) end
    if not GF.roleOpen(v, role) then return fail(cb, TEXT.NO_PLACE) end
    return Config.put(Config.finderJoinKey(id, ns.me()), { role = role }, cb)
end

function GF.leave(id, cb)
    local v = GF.listing(id)
    if not (v and v.myRole) then return fail(cb, TEXT.NOT_IN) end
    return Config.put(Config.finderJoinKey(id, ns.me()), { withdrawn = true }, cb)
end

-- "Tank" etc. stay English: the chat filter (TabGroupFinder) colours them.
local ROLE_WORD = { T = "Tank", H = "Healer", D = "DPS" }

--- The /g line for a listing: "[INNOMINATE] LFM: <where>, <when> - <looking for>: ...".
function GF.announcement(v)
    if v.solo then
        local function line(short)
            return ("[INNOMINATE] LFG: %s, %s - %s%s"):format(
                GF.activityNames(v.section, v.acts, short), ns.Time.format(v.start, true),
                L["Role: "], ROLE_WORD[v.role])
        end
        local msg = line(false)
        if #msg > 255 then msg = line(true) end
        return msg
    end
    local wanted = {}
    for _, role in ipairs(GF.ROLES) do
        local n = v.slots[role] - v.counts[role]
        if n > 0 then wanted[#wanted + 1] = n .. " " .. ROLE_WORD[role] end
    end
    local free = v.any - v.anyUsed
    if free > 0 then wanted[#wanted + 1] = L["any role: %d"]:format(free) end
    if #wanted == 0 then return nil, L[TEXT.FULL] end
    local function line(short)
        return ("[INNOMINATE] LFM: %s, %s - %s%s"):format(GF.activityNames(v.section, v.acts, short),
            ns.Time.format(v.start, true), L["Looking for: "], table.concat(wanted, ", "))
    end
    local msg = line(false)
    if #msg > 255 then msg = line(true) end
    return msg
end

function GF.announce(id)
    local v = GF.listing(id)
    if not v then return false, L[TEXT.NO_LISTING] end
    local msg, why = GF.announcement(v)
    if not msg then return false, why end
    return GF.announceGuild(msg)
end

-- Shared account-wide 30s cooldown for all three manual guild announcements.
-- Checked only on a click; no timers, OnUpdate, packets or chat listeners.
local lastLocal
function GF.announceGuild(message)
    local now = ns.now()
    local last = ns.db and tonumber(ns.db.finderLastGuildAnnouncement) or lastLocal
    if last and now >= last and now-last < 30 then
        return false, ("Poczekaj %d s przed kolejnym ogloszeniem."):format(math.ceil(30-(now-last)))
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if type(send) ~= "function" then return false,"Czat gildyjny jest niedostepny." end
    local ok, err = pcall(send, message, "GUILD")
    if not ok then return false,"Nie udalo sie wyslac ogloszenia: " .. tostring(err) end
    lastLocal = now
    if ns.db then ns.db.finderLastGuildAnnouncement = now end
    return true
end

-- The lister hears who takes or gives up a place.
Config.onTaken(function(key, before, after, live)
    if not live or Config.keyKind(key) ~= "Y" then return end
    local me = ns.me()
    if not me or bare(after.by) == bare(me) or after.lister ~= bare(me) then return end
    local item = Config.item(Config.finderKey(select(2, Config.keyKind(key))))
    if not item or item.solo or not shown(item) then return end
    local where = GF.activityNames(item.section, item.acts, true)
    if not after.withdrawn and (not before or before.withdrawn or before.role ~= after.role) then
        ns.print(L["%s joined your group %s as %s."]:format(bare(after.by), where, L[ROLE_WORD[after.role]]), ns.C.ok)
    elseif after.withdrawn and before and not before.withdrawn then
        ns.print(L["%s left your group %s."]:format(bare(after.by), where))
    end
end)

-- An old addon's /reload queue must NOT be resurrected or announced.
ns.onReady(function() if ns.db then ns.db.finder=nil end end)
