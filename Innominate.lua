--[=[---------------------------------------------------------------------
  ForeverGuild+ — the guild's roster with roles, its raid groups, a
  builder for them, raid events with signups, a lineup and attendance,
  bounties on enemy players, and an excommunication list whose players'
  chat and invites are hidden. For WoW: Forever.

  /fg              open the window
  /fg help         everything else

  WHERE THE DATA LIVES

  Nowhere in the guild itself: on Forever an addon can't write the
  guild information text or officer notes (C_GuildInfo.SetNote is kept
  for the Blizzard UI). So every client running the addon keeps a copy
  of everything it shares, in SavedVariables: the Guild Master's
  permissions and personal grants, the raid groups and who is on them,
  every member's role, the raid events with their signups, lineups,
  attendance records and finals, every character's alt link, the
  bounties with their claims and verdicts, and the excommunication
  list. The copies are kept in step over addon messages (protocol 4),
  newest change winning (Config.lua), and the tabs read them through
  Store.lua, which joins them to the guild roster. Bounty.lua prints the
  bounty notices. Each player's own blocklist is never shared: it stays
  in this client's SavedVariables (Blacklist.lua), and so does this
  account's own list of its characters (below).

  WHO CAN CHANGE WHAT

  Nobody else needs to be online for a change: every client checks who
  made it, against its own read of the roster, before taking it into its
  copy. Permissions only from the Guild Master; a raid group only from a
  builder; a role from the member themselves (while the Guild Master
  allows that) or from a role editor; a raid event, a lineup place or an
  attendance record from those with the Raid leader right, a signup and
  an alt link from the character itself; a bounty from a poster or a
  bounty manager, a claim from the claimer, a verdict from another
  bounty manager; the excommunication list from those the Guild Master
  lets keep it.

  FOREVER

  WoW: Forever (game version 1.60.1, interface 16001) keeps Retail
  Midnight's add-on restrictions: no combat log, secret values in
  restricted states, addon messaging lockdown, protected guild-note
  writes. Character names are two words ("Malietho Solin") and
  UnitName("player") returns only the first, so this client learns its
  own full name by GUID. All of that is handled here, once, for every
  other file.
-----------------------------------------------------------------------]=]

local ADDON_NAME, ns = ...
local L = ns.L

ns.ADDON_NAME = ADDON_NAME
ns.LITE = false

local getMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
ns.VERSION  = (getMetadata and getMetadata(ADDON_NAME, "Version")) or "1.4.1"

-- Addon message prefix (16 characters at most). Shared by every client
-- of this addon, and by nothing else: the older addon this one grew out
-- of used another prefix, so the two never hear each other. Changing it
-- splits the guild in two.
ns.PREFIX   = "ForeverGuild"

-- Protocol major. A client ignores any message with a different one.
-- This addon starts at 4: the message formats are the ones the raid
-- events, signups, lineup places, attendance records, finals and alt
-- links settled on, and the prefix alone keeps other addons out.
ns.PROTOCOL = "4"

ns.C = {
    accent = "|cff7ec8e3",
    warn   = "|cffff6b63",
    ok     = "|cff8fd694",
    dim    = "|cff9d9d9d",
}

function ns.print(msg, colour)
    print((colour or ns.C.accent) .. "INNOMINATE:|r " .. msg)
end

--- Realm time: comparable across clients, unlike anyone's local clock.
function ns.now()
    return GetServerTime and GetServerTime() or time()
end

--- A value this addon may look at. Midnight's restricted states hand
--- addons "secret values" that may be shown but not read; :sub,
--- strsplit or == on one is an error. Every value read from a unit, a
--- chat event or the roster goes through this first.
function ns.usable(value)
    if value == nil then
        return false
    end

    if issecretvalue and issecretvalue(value) then
        return false
    end

    return true
end

-- ---------------------------------------------------------------------
-- Names
--
-- Everything is keyed by "Name-Realm", the form the guild roster and
-- addon messages use. Forever names are two words with a space; never
-- split a name at a space, only at the hyphen before the realm.
--
-- The realm here is the internal server this character is on (one of the
-- several a Forever realm joins together, Realms.lua): the game hands a
-- name without it exactly when the character is on our own server, so
-- that is what completes one. Which servers belong together, and whether
-- two names are one character, is Realms.lua's.
-- ---------------------------------------------------------------------

local realm

function ns.realm()
    if not realm or realm == "" then
        realm = (GetNormalizedRealmName and GetNormalizedRealmName())
            or ((GetRealmName and GetRealmName() or ""):gsub("[%s%-]", ""))
    end

    return realm
end

function ns.fullName(name)
    if type(name) ~= "string" or name == "" then
        return nil
    end

    if name:find("-", 1, true) then
        return name
    end

    return name .. "-" .. ns.realm()
end

function ns.shortName(name)
    if type(name) ~= "string" then
        return "?"
    end

    return Ambiguate and Ambiguate(name, "short") or (name:match("^([^-]+)") or name)
end

--- The name to address a player by in a whisper or an invite: by name
--- alone on your own realm (the server rejects "Name Surname-OwnRealm"),
--- with the realm for anyone else's.
function ns.addressName(name)
    if not name then
        return name
    end

    if Ambiguate then
        return Ambiguate(name, "none")
    end

    local suffix = "-" .. ns.realm()
    if name:sub(-#suffix) == suffix then
        return name:sub(1, -#suffix - 1)
    end

    return name
end

-- Explicit user click only. Prefer the current PartyInfo API; do not
-- route through the chat edit box, macros, timers or the invite queue.
function ns.invitePlayer(name)
    if not ns.usable(name) or type(name) ~= "string" then return false end
    local target = name:match("^%s*(.-)%s*$")
    -- A blank realm in the internal Name-Realm key leaves a trailing
    -- separator. Never pass that separator to the invitation API.
    target = target:gsub("%-+%s*$", ""):gsub("%s+$", "")
    if target == "" or target:find("[%c|]") then return false end
    -- Forever uses two-word character names. Strip only our own realm,
    -- never split at a space or discard another realm's suffix.
    local base, suffix = target:match("^(.*)%-([^%-]+)$")
    local ownRealm = ns.realm()
    if base and ownRealm and suffix:lower():gsub("%s", "") == ownRealm:lower():gsub("[%s%-]", "") then
        target = base
    end
    local fn = C_PartyInfo and C_PartyInfo.InviteUnit
    if type(fn) ~= "function" then fn = InviteUnit end
    if type(fn) ~= "function" then
        ns.print("Klient nie udostepnia API zaproszen.")
        return false
    end
    local ok, err = pcall(fn, target)
    if not ok then
        ns.print("Zaproszenie nie zostalo wykonane: " .. tostring(err))
        return false
    end
    return true -- request submitted, not confirmation of group membership
end

--- This character's GUID, or nil if the client will not show it.
function ns.myGUID()
    local guid = UnitGUID("player")

    return ns.usable(guid) and guid or nil
end

--- This character's own full name, as everyone else sees it.
--
-- Not UnitName("player") alone: on Forever it returns only the first
-- name. The full one is learned by GUID (from our own guild roster row,
-- in Store) and remembered per GUID, so a session has it from the start.
function ns.me()
    return ns.selfName or ns.fullName(UnitName("player"))
end

--- Record the full name this character goes by. True if it changed.
function ns.learnSelfName(name)
    name = ns.fullName(name)

    if not name or name == ns.selfName then
        return false
    end

    ns.selfName = name

    local guid = ns.myGUID()
    if ns.db and guid then
        ns.db.selfNames[guid] = name
    end

    return true
end

--- This character's guild name, or nil.
function ns.myGuild()
    local guild = IsInGuild() and GetGuildInfo("player")

    return (type(guild) == "string" and guild ~= "") and guild or nil
end

--- Key for per-guild cached data: the realm (not the internal server,
--- Realms.lua) and guild name, so an account's characters on two servers
--- of one guild share it.
function ns.guildKey()
    local guild = ns.myGuild()

    return guild and ns.Realms.guildKey(guild, ns.realm()) or nil
end

-- ---------------------------------------------------------------------
-- This account's characters
--
-- SavedVariables are per WoW account, so every character that logs in on
-- this account reads and writes the same file: ns.db.characters is the
-- account's own list of its characters, by GUID, and ns.db.mains which
-- of them is the main in each guild. Local only, never sent: what the
-- guild sees is each character's own alt link (Config's L items, which
-- Alts.lua publishes). Two WoW licences are two files, so two players.
--
--   ns.db.characters[GUID] = { name = "First Last-Realm", class (the
--       class file token), level, guildKey (ns.guildKey() when its row
--       was last read), seen (ns.now() when its row was first read) }
--   ns.db.mains[guildKey]  = GUID
--
-- Seeded at ADDON_LOADED from selfNames (the name alone), and taken
-- afresh from our own guild roster row every time Store reads it,
-- whether or not the name is new (ns.rememberSelf). Never keyed or
-- written from ns.me() alone: until the roster has been read, that is a
-- first name.
--
-- The main is decided once, the first time it is asked for in that guild
-- once our own roster row has been read (ns.mainGUID): the highest-level
-- character this account has there, ties to the one seen first. "Has
-- there" is what the roster shows, by GUID and at the roster's level, of
-- every character the account knows: one known by name alone from
-- before 2.0 counts as much as one that has logged in since, so the
-- first 2.0 login on a bank alt doesn't make it the main, and one that
-- has left the guild doesn't count. After that only "Make main"
-- (ns.setMainGUID) changes it, so an alt outlevelling its main never
-- turns the player into someone else. A main that has left the guild
-- stays the main until then: the alt links say who is waiting for whom.
-- ---------------------------------------------------------------------

--- Our own guild roster row, as Store read it ({ name, class, level }):
--- this character's entry in the account's list, taken afresh. True if
--- anything in it changed.
function ns.rememberSelf(row)
    local guid = ns.myGUID()
    local list = ns.db and ns.db.characters
    local name = type(row) == "table" and ns.fullName(row.name) or nil
    if not (guid and type(list) == "table" and name) then
        return false
    end

    local c = list[guid]
    if type(c) ~= "table" then
        c = {}
        list[guid] = c
    end

    local class = type(row.class) == "string" and row.class or c.class
    local level = tonumber(row.level) or c.level
    local key   = ns.guildKey() or c.guildKey
    local changed = c.name ~= name or c.class ~= class or c.level ~= level or c.guildKey ~= key
        or c.seen == nil

    c.name, c.class, c.level, c.guildKey = name, class, level, key
    c.seen = c.seen or ns.now()

    return changed
end

--- This account's characters in a guild (guildKey; ns.guildKey() when
--- nil), as copies, by name: { guid, name, class, level, guildKey, seen }.
--- Only those whose roster row was read there: a name learned before 2.0
--- counts once that character has logged in again.
function ns.myCharacters(guildKey)
    guildKey = guildKey or ns.guildKey()
    local list = ns.db and ns.db.characters
    local out = {}
    if not guildKey or type(list) ~= "table" then
        return out
    end

    for guid, c in pairs(list) do
        if type(guid) == "string" and type(c) == "table" and c.guildKey == guildKey and type(c.name) == "string" then
            out[#out + 1] = {
                guid = guid, name = c.name, class = c.class, level = c.level, guildKey = c.guildKey, seen = c.seen,
            }
        end
    end

    table.sort(out, function(a, b)
        if a.name ~= b.name then
            return a.name < b.name
        end

        return a.guid < b.guid
    end)

    return out
end

--- Would a make a better main than b: a higher level, then seen first.
--- Anything else is left to the list's order (by name).
local function betterMain(a, b)
    local la, lb = tonumber(a.level) or 0, tonumber(b.level) or 0
    if la ~= lb then
        return la > lb
    end

    local sa, sb = tonumber(a.seen) or math.huge, tonumber(b.seen) or math.huge

    return sa < sb
end

--- This account's characters the roster shows in the guild we are in,
--- by GUID, at the roster's level (whatever the account's list last saw),
--- by name: { guid, name, level, seen }.
local function onRosterHere(db)
    local out = {}
    for guid, c in pairs(db.characters) do
        local m = type(guid) == "string" and type(c) == "table" and ns.Store.memberByGUID(guid)
        if m then
            out[#out + 1] = { guid = guid, name = m.name, level = m.level, seen = c.seen }
        end
    end

    table.sort(out, function(a, b)
        if a.name ~= b.name then
            return a.name < b.name
        end

        return a.guid < b.guid
    end)

    return out
end

--- The GUID of this account's main in a guild (guildKey; ns.guildKey()
--- when nil), or nil while the account has no character there. Decided
--- once, in that guild, once our own roster row has been read this
--- session, then kept (see above). Asked for anywhere else (a guild we
--- are not in, or before the roster is read), the best of the account's
--- list there is the answer, but nothing is kept: only that guild's
--- roster knows all of the account's characters in it.
function ns.mainGUID(guildKey)
    guildKey = guildKey or ns.guildKey()
    local db = ns.db
    if not guildKey or not db or type(db.mains) ~= "table" or type(db.characters) ~= "table" then
        return nil
    end

    local main = db.mains[guildKey]
    if type(main) == "string" and type(db.characters[main]) == "table" then
        return main
    end

    local Store = ns.Store
    local here = guildKey == ns.guildKey() and Store ~= nil and Store.selfRead() == true

    local best
    for _, c in ipairs(here and onRosterHere(db) or ns.myCharacters(guildKey)) do
        if not best or betterMain(c, best) then
            best = c
        end
    end

    if not best then
        return nil
    end

    if here then
        db.mains[guildKey] = best.guid
    end

    return best.guid
end

--- "Make main": this account's character guid becomes its main in the
--- guild (guildKey; ns.guildKey() when nil). It must be one of the
--- account's characters there: last read in that guild, or, in the guild
--- we are in, on its roster by GUID (one known by name alone from 1.x,
--- not logged in on 2.0 yet, as ns.mainGUID weighs it). True if it is the
--- main now.
function ns.setMainGUID(guid, guildKey)
    guildKey = guildKey or ns.guildKey()
    local db = ns.db
    local c = db and type(db.characters) == "table" and type(guid) == "string" and db.characters[guid]
    if not guildKey or type(c) ~= "table" or type(db.mains) ~= "table" then
        return false
    end
    local here = guildKey == ns.guildKey() and ns.Store ~= nil and ns.Store.memberByGUID(guid) ~= nil
    if c.guildKey ~= guildKey and not here then
        return false
    end

    if db.mains[guildKey] ~= guid then
        db.mains[guildKey] = guid
        ns.notify()
    end

    return true
end

-- ---------------------------------------------------------------------
-- Events
--
-- One frame, any number of handlers per event, so each file listens for
-- what it needs without knowing who else does.
-- ---------------------------------------------------------------------

local frame    = CreateFrame("Frame")
local handlers = {}
local handlerLabels = {}
local function callbackLabel(prefix, fn, index)
    local place
    if type(debug) == "table" and type(debug.getinfo) == "function" then
        local ok, info = pcall(debug.getinfo, fn, "S")
        if ok and type(info) == "table" and type(info.short_src) == "string" then
            place = (info.short_src:match("([^/\\]+)$") or info.short_src):gsub("%.lua$", "")
            if type(info.linedefined) == "number" and info.linedefined > 0 then
                place = place .. ":" .. info.linedefined
            end
        end
    end
    return prefix .. " " .. (place or ("#" .. index))
end

function ns.on(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        frame:RegisterEvent(event)
    end

    table.insert(handlers[event], fn)
    handlerLabels[event] = handlerLabels[event] or {}
    handlerLabels[event][#handlers[event]] = callbackLabel("Hook " .. event, fn, #handlers[event])
end

--- Listen for an event this client may not have. Registering an unknown
--- event is an error that would stop the calling file loading, so it is
--- tried once under pcall and skipped where refused.
function ns.onIfExists(event, fn)
    if handlers[event] then
        table.insert(handlers[event], fn)
        handlerLabels[event] = handlerLabels[event] or {}
        handlerLabels[event][#handlers[event]] = callbackLabel("Hook " .. event, fn, #handlers[event])
        return true
    end

    if not pcall(frame.RegisterEvent, frame, event) then
        return false
    end

    handlers[event] = { fn }
    handlerLabels[event] = { callbackLabel("Hook " .. event, fn, 1) }
    return true
end

-- While a timed test is active, measure each registered callback and the
-- whole dispatcher separately. No sampling: even a rare expensive CHAT_MSG_ADDON
-- callback should be visible. No extra profiling when the watch is off.
frame:SetScript("OnEvent", function(_, event, ...)
    if ns.Access and not ns.Access.allowed()
        and event ~= "ADDON_LOADED"
        and event ~= "PLAYER_LOGIN"
        and event ~= "PLAYER_GUILD_UPDATE"
        and event ~= "GUILD_ROSTER_UPDATE"
        and event ~= "PLAYER_ENTERING_WORLD" then
        return
    end
    local perf = ns.Performance
    if perf and perf.isWatching and perf.isWatching() then
        local started = perf.begin()
        local names = handlerLabels[event]
        for i, fn in ipairs(handlers[event]) do
            perf.call((names and names[i]) or ("Hook " .. event .. " #" .. i), fn, ...)
        end
        perf.finish("Event total " .. event, started)
    else
        for _, fn in ipairs(handlers[event]) do fn(...) end
    end
end)

-- 1.6.7: defer non-urgent background work while fighting, drain gradually.
ns.Performance = {}
function ns.Performance.inCombat()
    return (InCombatLockdown and InCombatLockdown())
        or (UnitAffectingCombat and UnitAffectingCombat("player")) or false
end

-- 1.9.16: passive operation timings plus optional, bounded hitch diagnostics.
-- No additional guild queries, no automatic GC, no full-time OnUpdate.
-- The frame interval is NOT a CPU usage percentage or proof of causation.
local perfRows, perfSlow = {}, {}
local previousReportedMemory
local SLOW_LIMIT, EVENT_LIMIT = 16, 12
local watch = { running = false, frames = 0 }
-- Loot events are OBSERVATION ONLY during a perf watch. No suppression,
-- pauses, throttling or backlog release depends on looting in 1.9.33.
local lootLastAt = 0
local function lootNearby()
    return lootLastAt > 0 and GetTime() - lootLastAt <= 1.25
end
local function markLoot()
    if not watch.running then return end
    lootLastAt = GetTime()
    watch.lootEvents = (watch.lootEvents or 0) + 1
end
-- No bag scan, no additional OnUpdate and no loot data inspection.
ns.onIfExists("LOOT_READY", markLoot)
ns.onIfExists("LOOT_OPENED", markLoot)
ns.onIfExists("LOOT_CLOSED", markLoot)
-- Used by targeted event/Comms probes; they add no timings while idle.
function ns.Performance.isWatching() return watch.running == true end
-- Only the opt-in test times callbacks. Timer wrappers preserve the normal
-- timer implementation and never change how gameplay callbacks are scheduled.
function ns.Performance.call(label, fn, ...)
    if not watch.running then return fn(...) end
    local started = ns.Performance.begin()
    local result = fn(...)
    ns.Performance.finish(label, started)
    return result
end
function ns.Performance.after(label, delay, fn)
    -- Do not allocate a measurement closure for timers created outside tests.
    if not watch.running then return C_Timer.After(delay, fn) end
    return C_Timer.After(delay, function(...)
        return ns.Performance.call(label, fn, ...)
    end)
end
function ns.Performance.ticker(label, seconds, fn, iterations)
    return C_Timer.NewTicker(seconds, function(...)
        return ns.Performance.call(label, fn, ...)
    end, iterations)
end
function ns.Performance.script(label, fn)
    return function(...)
        return ns.Performance.call(label, fn, ...)
    end
end
local watchFrame
local function appendBounded(items, entry, maxEntries)
    if #items >= maxEntries then table.remove(items, 1) end
    items[#items + 1] = entry
end

function ns.Performance.begin()
    if type(debugprofilestop) == "function" then return debugprofilestop() end
    return GetTime() * 1000
end
function ns.Performance.finish(kind, started)
    if type(started) ~= "number" then return end
    local ended = type(debugprofilestop) == "function" and debugprofilestop() or GetTime() * 1000
    local spent = math.max(0, ended - started)
    local row = perfRows[kind]
    if not row then
        row = { calls = 0, sum = 0, max = 0 }
        perfRows[kind] = row
    end
    row.calls, row.sum = row.calls + 1, row.sum + spent
    if spent > row.max then row.max = spent end
    local now = GetTime()
    if not row.recentFrom or now - row.recentFrom >= 60 then
        row.recentFrom, row.recentCalls, row.recentMax, row.recentSum = now, 0, 0, 0
    end
    row.recentCalls = row.recentCalls + 1
    row.recentSum = row.recentSum + spent
    if spent > row.recentMax then row.recentMax = spent end

    if watch.running then
        local op = watch.operations[kind]
        if not op then
            op = {kind = kind, calls = 0, sum = 0, max = 0}
            watch.operations[kind] = op
        end
        op.calls, op.sum = op.calls + 1, op.sum + spent
        if spent > op.max then op.max = spent end
        -- Only ops completed between two OnUpdate callbacks are attached
        -- to the next frame interval. This remains a correlation, not proof.
        watch.frameOpTotal = watch.frameOpTotal + spent
        if spent >= 1.0 then
            appendBounded(watch.recentOps, {at = now - watch.startClock, kind = kind, ms = spent}, 48)
        end
        if spent > watch.frameOpMax then
            watch.frameOpMax, watch.frameOpKind = spent, kind
        end
        if spent >= 10 then
            watch.slowOps = watch.slowOps + 1
            if spent > watch.maxOp then watch.maxOp = spent end
        end
    end
    if spent >= 10 then
        appendBounded(perfSlow, { kind = kind, ms = spent, at = now }, SLOW_LIMIT)
    end
end

local function addonMemoryMB()
    -- Do NOT call this on OnUpdate. The WoW API recalculates addon memory.
    if type(UpdateAddOnMemoryUsage) ~= "function" or type(GetAddOnMemoryUsage) ~= "function" then return nil end
    UpdateAddOnMemoryUsage()
    local kb = GetAddOnMemoryUsage("Innominate")
    if type(kb) == "number" then return kb / 1024 end
end
local function luaMemoryMB()
    if type(collectgarbage) ~= "function" then return nil end
    local ok, kb = pcall(collectgarbage, "count")
    if ok and type(kb) == "number" then return kb / 1024 end
end

local function sampleLua(t)
    local memory = luaMemoryMB()
    if not memory or not watch.running then return end
    watch.luaSamples = watch.luaSamples + 1
    watch.lowLuaMB = math.min(watch.lowLuaMB or memory, memory)
    watch.highLuaMB = math.max(watch.highLuaMB or memory, memory)
    if watch.lastLuaMB then
        local change = memory - watch.lastLuaMB
        if change > watch.biggestRiseMB then watch.biggestRiseMB = change end
        if change <= -5 then
            local drop = -change
            watch.gcDrops = watch.gcDrops + 1
            if drop > watch.maxDropMB then watch.maxDropMB = drop end
            local nearHitch = watch.lastHitchTime and math.abs(t - watch.lastHitchTime) <= 1.0
            if nearHitch then watch.dropNearHitch = watch.dropNearHitch + 1 end
            appendBounded(watch.dropLog, { at = t, mb = drop, from = watch.lastLuaMB, to = memory,
                near = nearHitch and true or false }, EVENT_LIMIT)
        end
    end
    watch.lastLuaMB = memory
    watch.luaSampleAt = t
end
local function sampleQueue()
    if not (ns.Config and ns.Config.answerQueueStats) then return end
    local waiting, peak, _, bytes, peakBytes, processed, maxAge, oldest, errors = ns.Config.answerQueueStats()
    if type(waiting) ~= "number" then return end
    watch.queueSamples = watch.queueSamples + 1
    watch.queueLast = waiting
    watch.queueMax = math.max(watch.queueMax, waiting)
    watch.queueMaxBytes = math.max(watch.queueMaxBytes, bytes or 0)
    watch.queueOldest = math.max(watch.queueOldest, oldest or 0)
    watch.queueProcessed = processed or 0
    watch.queueErrors = errors or 0
end
local function stopWatch()
    if not watch.running then return end
    -- Remove the frame callback first; memory recalculation can be costly.
    watch.running = false
    if watchFrame then watchFrame:SetScript("OnUpdate", nil) end
    watch.endAddonMB = addonMemoryMB()
    watch.endLuaMB = luaMemoryMB()
    if ns.Config and ns.Config.answerQueueStats then
        local waiting, _, _, bytes, _, processed, _, _, _, arrived, slices, paused = ns.Config.answerQueueStats()
        watch.queueLast, watch.queueLastBytes = waiting, bytes
        watch.queueEndProcessed, watch.queueEndArrived = processed, arrived
        watch.queueEndSlices, watch.queueEndPaused = slices, paused
    end
end
function ns.Performance.watch(seconds)
    if type(CreateFrame) ~= "function" then
        print("INNOMINATE: pomiar klatek nie jest dostepny w tym kliencie.")
        return
    end
    stopWatch()
    lootLastAt = 0
    seconds = math.max(15, math.min(600, tonumber(seconds) or 60))
    watch = {running = true, seconds = 0, duration = seconds, frames = 0,
        over20 = 0, hitches = 0, over50 = 0, over100 = 0, max = 0,
        maxOp = 0, slowOps = 0, frameMatches = 0, framesLog = {}, dropLog = {},
        frameOpTotal = 0, frameOpMax = 0, frameOpKind = nil, operations = {},
        recentOps = {}, startClock = GetTime(),
        startLuaMB = luaMemoryMB(), startAddonMB = addonMemoryMB(),
        gcDrops = 0, maxDropMB = 0, biggestRiseMB = 0, dropNearHitch = 0,
        lootEvents = 0, lootFrames = 0,
        lootHitches = 0, lootOver50 = 0, lootOver100 = 0, lootMax = 0,
        queueSamples = 0, queueMax = 0, queueMaxBytes = 0, queueOldest = 0,
        luaSamples = 0, luaSampleAt = 0, queueSampleAt = 0}
    watch.lastLuaMB = watch.startLuaMB
    watch.lowLuaMB, watch.highLuaMB = watch.startLuaMB, watch.startLuaMB
    if ns.Config and ns.Config.answerQueueStats then
        local waiting, _, _, bytes, _, processed, _, _, _, arrived, slices, paused = ns.Config.answerQueueStats()
        watch.queueStart, watch.queueStartBytes, watch.queueStartProcessed = waiting, bytes, processed
        watch.queueStartArrived, watch.queueStartSlices, watch.queueStartPaused = arrived, slices, paused
    end
    sampleQueue()
    if not watchFrame then watchFrame = CreateFrame("Frame") end
    watchFrame:SetScript("OnUpdate", function(_, elapsed)
        if type(elapsed) ~= "number" or elapsed < 0 then return end
        watch.seconds = watch.seconds + elapsed
        watch.frames = watch.frames + 1
        local ms = elapsed * 1000
        if ms > watch.max then watch.max = ms end
        if ms >= 20 then watch.over20 = watch.over20 + 1 end
        if ms >= 35 then watch.hitches = watch.hitches + 1 end
        if ms >= 50 then watch.over50 = watch.over50 + 1 end
        if ms >= 100 then watch.over100 = watch.over100 + 1 end
        local nearLoot = lootNearby()
        if nearLoot then
            watch.lootFrames = watch.lootFrames + 1
            if ms > watch.lootMax then watch.lootMax = ms end
            if ms >= 35 then watch.lootHitches = watch.lootHitches + 1 end
            if ms >= 50 then watch.lootOver50 = watch.lootOver50 + 1 end
            if ms >= 100 then watch.lootOver100 = watch.lootOver100 + 1 end
        end
        if ms >= 35 then
            local matched = watch.frameOpMax >= 10
            if matched then watch.frameMatches = watch.frameMatches + 1 end
            watch.lastHitchTime = watch.seconds
            local log = watch.framesLog
            -- Operations completed in the last 150 ms. A nearby completion
            -- is only a correlation, not an attribution of the whole frame.
            local nearby, top = 0, nil
            for _, op in ipairs(watch.recentOps) do
                if op.at <= watch.seconds and watch.seconds - op.at <= 0.15 then
                    nearby = nearby + 1
                    if not top or op.ms > top.ms then top = op end
                end
            end
            appendBounded(log, {at = watch.seconds, ms = ms,
                kind = watch.frameOpKind, op = watch.frameOpMax,
                total = watch.frameOpTotal, nearby = nearby,
                nearbyKind = top and top.kind, nearbyMs = top and top.ms,
                luaMB = watch.lastLuaMB, nearLoot = nearLoot}, EVENT_LIMIT)
        end
        watch.frameOpTotal, watch.frameOpMax, watch.frameOpKind = 0, 0, nil
        -- Read-only total Lua memory. Sample once per second and on hitches;
        -- no automatic collectgarbage("collect") and no per-frame addon scan.
        if ms >= 35 or watch.seconds - watch.luaSampleAt >= 1.0 then
            sampleLua(watch.seconds)
        end
        if watch.seconds - watch.queueSampleAt >= 1.0 then
            watch.queueSampleAt = watch.seconds
            sampleQueue()
        end
        if watch.seconds >= watch.duration then
            stopWatch()
            print("INNOMINATE: test zakonczony. /inno perf = podsumowanie, /inno perf details = zdarzenia.")
        end
    end)
    print(("INNOMINATE: test uruchomiony na %d s; lokalnie, bez wymuszonego GC. /inno perf stop = stop."):format(seconds))
end
function ns.Performance.stopWatch()
    if not watch.running then
        print("INNOMINATE: test nie jest aktywny. Wyniki: /inno perf.")
        return
    end
    stopWatch()
    print("INNOMINATE: pomiar zatrzymany. /inno perf lub /inno perf details.")
end
function ns.Performance.reset()
    stopWatch()
    perfRows, perfSlow, previousReportedMemory = {}, {}, nil
    watch = { running = false, frames = 0 }
    if ns.Config and ns.Config.resetCacheStats then ns.Config.resetCacheStats() end
    if ns.Config and ns.Config.resetAnswerBuildStats then ns.Config.resetAnswerBuildStats() end
    print("INNOMINATE: lokalne pomiary wyzerowane. Nie zmieniono danych gildii.")
end
local function sortedWatchOps()
    local ops = {}
    for _, row in pairs(watch.operations or {}) do ops[#ops + 1] = row end
    table.sort(ops, function(a, b) return a.sum > b.sum end)
    return ops
end
function ns.Performance.reportDetails()
    if watch.frames == 0 then
        print("INNOMINATE: brak testu. Rozpocznij /inno perf watch 300.")
        return
    end
    print(("INNOMINATE %s - szczegoly testu %.1fs%s")
        :format(ns.VERSION or "?", watch.seconds, watch.running and " (trwa)" or ""))
    local ops = sortedWatchOps()
    print("  Najkosztowniejsze zmierzone operacje w tescie (wg sumy czasu):")
    print("  Event sampled = co 20. zdarzenie; sumy probkowane, nie caly koszt eventu.")
    for i = 1, math.min(15, #ops) do
        local e = ops[i]
        print(("    %s: %d razy, suma %.1fms, max %.2fms")
            :format(e.kind, e.calls, e.sum, e.max))
    end
    if #ops == 0 then print("    Brak operacji objetych pomiarem.") end
    print("  Hook = odbiorca zdarzenia; Timer = zaplanowana praca; Notify = odbiorca zmian.")
    print("  UI refresh total / UI tick = praca widocznego panelu.")
    print("  Pomiar obejmuje te sciezki tylko przy wlaczonym watch; nie profiluje silnika WoW ani innych addonow.")
    print("  Ostatnie dlugie klatki (czas klatki nie oznacza CPU addonu):")
    for _, e in ipairs(watch.framesLog or {}) do
        local op = e.kind and ("; operacja w oknie: %s %.2fms (wszystkie zmierzone %.1fms)")
            :format(e.kind, e.op, e.total) or "; brak zmierzonej operacji w oknie"
        local nearby = e.nearbyKind and ("; w 150ms: " .. e.nearbyKind .. (" %.2fms (%d oper.)"):format(e.nearbyMs or 0, e.nearby or 0)) or ""
        print(("    +%.1fs: klatka %.1fms%s%s%s"):format(e.at, e.ms,
            e.nearLoot and "; blisko lootowania" or "", op, nearby))
    end
    print("  Ostatnie spadki pamieci calego Lua >=5MB (mogly dotyczyc innych addonow):")
    for _, e in ipairs(watch.dropLog or {}) do
        print(("    +%.1fs: %.1f -> %.1fMB (spadek %.1fMB)%s")
            :format(e.at, e.from, e.to, e.mb,
                e.near and "; blisko przyciecia (<=1s)" or ""))
    end
    if #watch.dropLog == 0 then print("    Brak spadkow >=5MB w probkach.") end
    print("  Zbieznosc czasowa nie dowodzi, ze GC/INNOMINATE wywolaly przyciecie.")
    print("  Uwaga: zagniezdzone operacje moga nakladac sie na siebie; nie sumuj ich kosztow.")
end
function ns.Performance.report()
    print(("INNOMINATE %s - lokalny czas operacji (od resetu):"):format(ns.VERSION or "?"))
    local keys = {}
    for kind in pairs(perfRows) do keys[#keys + 1] = kind end
    table.sort(keys)
    for _, kind in ipairs(keys) do
        local row = perfRows[kind]
        local recent = row.recentFrom and GetTime() - row.recentFrom < 60
        local recentMax = recent and row.recentMax or 0
        print(("  %s: %d wywolan, max %.2f ms, suma %.1f ms, ostatnie 60s max %.2f ms")
            :format(kind, row.calls, row.max, row.sum, recentMax))
    end
    if #perfSlow > 0 then
        print("  Ostatnie dlugie operacje (>=10 ms):")
        for _, e in ipairs(perfSlow) do
            print(("    %s: %.2f ms, %.0f s temu")
                :format(e.kind, e.ms, math.max(0, GetTime() - e.at)))
        end
    end
    if #keys == 0 then print("  Brak pomiarow. Wykonaj test po kilku minutach gry.") end
    if ns.Config and ns.Config.syncSchedulerStats then
        local waiting, peak, ticks, resumes, stops, maxTick, maxJob, peakPerTick = ns.Config.syncSchedulerStats()
        print(("  Sync smooth: kolejka %d (szczyt %d), cykle %d, operacje %d, przerwy budzetu %d, max cykl %.2fms, max praca %.2fms, max prac/cykl %d")
            :format(waiting, peak, ticks, resumes, stops, maxTick, maxJob, peakPerTick))
    end
    if ns.Config and ns.Config.syncLaneStats then
        local rows, slowLane, slowMs = ns.Config.syncLaneStats()
        print(("  Smooth Sync lanes (od /reload): najdluzsza %s %.2fms")
            :format(tostring(slowLane or "brak"), slowMs or 0))
        for _, lane in ipairs(rows) do
            print(("    %s: %d wywolan, suma %.1fms, max %.2fms, >=3ms %d, >=8ms %d")
                :format(lane.lane, lane.calls, lane.sum, lane.max, lane.over3, lane.over8))
        end
    end
    if ns.Store and ns.Store.rosterScanStats then
        local reads, lastCount, peakCount, ages = ns.Store.rosterScanStats()
        print(("  Roster Lite: snapshoty %d, ostatnio %d, max czlonkow %d, pominiete odczyty wieku offline %d")
            :format(reads, lastCount, peakCount, ages))
    end
    if watch.frames > 0 then
        print(("  Test: %.1fs, %d klatek, >=20ms: %d, >=35ms: %d, >=50ms: %d, >=100ms: %d, max %.1fms%s")
            :format(watch.seconds, watch.frames, watch.over20, watch.hitches,
                watch.over50, watch.over100, watch.max, watch.running and " (TRWA)" or ""))
        print(("  Zmierzone operacje >=10ms: %d (max %.2fms); zbiezne z klatka >=35ms: %d")
            :format(watch.slowOps, watch.maxOp, watch.frameMatches))
        print(("  LOOT (pomiar, bez blokowania): %d zdarzen, %d klatek w 1.25s, >=35ms: %d, >=50ms: %d, >=100ms: %d, max %.1fms")
            :format(watch.lootEvents or 0, watch.lootFrames or 0,
                watch.lootHitches or 0, watch.lootOver50 or 0,
                watch.lootOver100 or 0, watch.lootMax or 0))
        if watch.startLuaMB and (watch.endLuaMB or watch.lastLuaMB) then
            print(("  Lua ogolem: %.1f -> %.1fMB (min %.1f, max %.1f); probki %d")
                :format(watch.startLuaMB, watch.endLuaMB or watch.lastLuaMB,
                    watch.lowLuaMB or 0, watch.highLuaMB or 0, watch.luaSamples))
            print(("  Spadki Lua >=5MB: %d (max %.1fMB), blisko przyciecia <=1s: %d, max wzrost miedzy probkami %.1fMB")
                :format(watch.gcDrops, watch.maxDropMB, watch.dropNearHitch, watch.biggestRiseMB))
        end
        if watch.startAddonMB then
            print(("  INNOMINATE: %.1f -> %s MB (pomiar tylko poczatku/konca)")
                :format(watch.startAddonMB,
                    watch.endAddonMB and ("%.1f"):format(watch.endAddonMB) or "w trakcie"))
        end
        if watch.queueSamples > 0 then
            print(("  Kolejka Config w tescie: start %s, koniec %s, max zaobserwowane %d, bajty max %d KB, najstarsze oczekiw. %.1fs")
                :format(tostring(watch.queueStart or "?"), tostring(watch.queueLast or "?"),
                    watch.queueMax, math.floor(watch.queueMaxBytes / 1024 + 0.5), watch.queueOldest))
            if watch.queueStartProcessed and watch.queueEndProcessed then
                local consumed = math.max(0, watch.queueEndProcessed - watch.queueStartProcessed)
                print(("  Config: przetworzono %d odpowiedzi podczas testu")
                    :format(consumed))
                if watch.queueStartArrived and watch.queueEndArrived then
                    local arrived = math.max(0, watch.queueEndArrived - watch.queueStartArrived)
                    print(("  Config w tescie: przyszlo %d, przetworzono %d; tempo %.2f / %.2f wiad./s")
                        :format(arrived, consumed, arrived / math.max(1, watch.seconds),
                            consumed / math.max(1, watch.seconds)))
                end
                if watch.queueStartPaused and watch.queueEndPaused then
                    print(("  Config: synchronizacja w walce bez pauzy; fragmentow przetwarzania %d")
                        :format(math.max(0, (watch.queueEndSlices or 0) - (watch.queueStartSlices or 0))))
                end
            end
        end
        print("  Dokladne zdarzenia: /inno perf details")
    end
    if ns.Store and ns.Store.rosterBuildStats then
        local reused, created, total = ns.Store.rosterBuildStats()
        print(("  Ostatnia pelna lista gildii: %d ponownie uzytych, %d nowych/zmienionych, %d razem")
            :format(reused, created, total))
    end
    if ns.Config and ns.Config.combatFlowStats then
        local a, y, p, r, audit, maintenance = ns.Config.combatFlowStats()
        print(("  Sync w walce (od /reload): odpowiedzi A %d, zapytania Y %d, przygotowanie %d, porownania %d, audyt %d, utrzymanie %d")
            :format(a or 0, y or 0, p or 0, r or 0, audit or 0, maintenance or 0))
    end
    if ns.Config and ns.Config.pruneFlowStats then
        local calls, rounds, retries, pruneSlices, expirySlices, planned = ns.Config.pruneFlowStats()
        print(("  Config prune incremental: sprawdzenia %d, skany %d, restarty %d, porcje prune %d, expiry %d, max zmian %d")
            :format(calls, rounds, retries, pruneSlices, expirySlices, planned))
    end
    if ns.Config and ns.Config.answerBuildStats then
        local builds, hits, enc, cached, done, restart, cancelled,
            indexY, encodeY, heldY, peakKeys, peakBytes = ns.Config.answerBuildStats()
        print(("  Config answer incremental: indeksy %d, trafienia %d, zakodowane %d, cache %d, odpowiedzi %d, restart %d, przerwane %d")
            :format(builds, hits, enc, cached, done, restart, cancelled))
        print(("  Config answer etapy: przerwania indeks %d, kodowanie %d, held %d, max rekordow %d, max wiadomosc %.1fKB")
            :format(indexY, encodeY, heldY, peakKeys, peakBytes / 1024))
    end
    if ns.Config and ns.Config.answerQueueStats then
        local waiting, peak, duplicates, bytes, peakBytes, processed, maxAge, oldest, errors,
            arrived, slices, paused, pauses,
            ticks, budgetStops, maxTickMs, maxSliceMs, peakSteps, longSlices, completed = ns.Config.answerQueueStats()
        print(("  Sync Config: %d w kolejce, szczyt %d, duplikaty %d, przetworzone %d, bledy %d")
            :format(waiting, peak, duplicates, processed or 0, errors or 0))
        if bytes then
            print(("  Sync Config payload: teraz %.1fKB, szczyt %.1fKB, najstarszy %.1fs, max czas oczekiwania %.1fs")
                :format(bytes/1024, (peakBytes or 0)/1024, oldest or 0, maxAge or 0))
            print(("  Sync Config od /reload: przyjeto %d, fragmentow %d; brak pauzy w walce")
                :format(arrived or 0, slices or 0))
            print(("  Sync 1.9.29: cykle %d, przerwy budzetu %d, max cykl %.2fms, max krok %.2fms, max kroki/cykl %d, kroki >=3ms %d")
                :format(ticks or 0, budgetStops or 0, maxTickMs or 0, maxSliceMs or 0,
                    peakSteps or 0, longSlices or 0))
        end
    end
    if ns.Config and ns.Config.askQueueStats then
        local queued, peak, received, coalesced, completed, errors, slices, maxWait = ns.Config.askQueueStats()
        print(("  Zapytania Config Y: w kolejce %d (szczyt %d), odebrane %d, polaczone %d, zakonczone %d, bledy %d")
            :format(queued, peak, received, coalesced, completed, errors))
        print(("  Zapytania Config Y: kroki %d, maksymalny czas obslugi %.1fs")
            :format(slices, maxWait))
    end
    if ns.Config and ns.Config.adoptionDiagnostics then
        local runs, complete, cancelled, unchanged, postponed, accepted = ns.Config.adoptionDiagnostics()
        print(("  Adopt GM: skany %d, zakonczone %d, anulowane %d, pominiete %d, odroczone %d, przejete %d")
            :format(runs, complete, cancelled, unchanged, postponed, accepted))
    end
    if ns.Config and ns.Config.cacheStats then
        local c = ns.Config.cacheStats()
        print(("  Cache Config: indeksy utworzone %d, trafienia %d; kontrole wygasania %d, pominiete %d")
            :format(c.kindBuilds or 0, c.kindHits or 0, c.pruneChecks or 0, c.pruneSkipped or 0))
    end
    if GetAddOnMemoryUsage and UpdateAddOnMemoryUsage then
        local mb = addonMemoryMB()
        if mb then
            print(("  Pamiec dodatku (bez wymuszania GC): %.2f MB"):format(mb))
            if previousReportedMemory then
                print(("  Zmiana od poprzedniego /inno perf: %+.2f MB"):format(mb - previousReportedMemory))
            end
            previousReportedMemory = mb
        end
    end
    print("  Test nie wymusza GC i nie wysyla zadnych dodatkowych danych do gildii.")
end

do
    local jobs, order, head, tail = {}, {}, 1, 0
    local scheduled = false
    local function pump()
        scheduled = false
        if ns.Performance.inCombat() then return end
        local start = GetTime()
        local count = 0
        while head <= tail and count < 2 do
            local key = order[head]
            order[head], head = nil, head + 1
            local job = jobs[key]
            jobs[key] = nil
            if job and ns.Access.allowed() and job.guild == ns.guildKey() then
                local ok, err = pcall(job.fn)
                if not ok and geterrorhandler then geterrorhandler()(err) end
            end
            count = count + 1
            if ns.Performance.inCombat() or GetTime()-start > 0.004 then break end
        end
        if head > tail then
            order, head, tail = {}, 1, 0
        elseif not ns.Performance.inCombat() then
            scheduled = true
            C_Timer.After(0.2, pump)
        end
    end
    function ns.Performance.defer(key, fn)
        if not jobs[key] then
            tail = tail + 1
            order[tail] = key
        end
        jobs[key] = { fn=fn, guild=ns.guildKey() }
        if not scheduled and not ns.Performance.inCombat() then
            scheduled = true
            C_Timer.After(0.2, pump)
        end
    end
    ns.onIfExists("PLAYER_REGEN_ENABLED", function()
        if not scheduled and head <= tail then
            scheduled = true
            C_Timer.After(0.8, pump)
        end
    end)
    ns.onIfExists("PLAYER_GUILD_UPDATE", function()
        -- Clear any queued work from a guild we no longer belong to.
        for key, job in pairs(jobs) do
            if not ns.Access.allowed() or job.guild ~= ns.guildKey() then jobs[key] = nil end
        end
    end)
end

-- "Something a viewer would see has changed." Coalesced: a burst of
-- roster updates or guild messages rebuilds the window once.
local listeners    = {}
local listenerLabels = {}
local notifyQueued = false

function ns.onChange(fn)
    table.insert(listeners, fn)
    listenerLabels[#listeners] = callbackLabel("Notify", fn, #listeners)
end

-- (1.4.1) Whether everything behind the coming round was Config's items
-- changing (ns.notify("items")), and nothing else: the roster, the rank
-- history, our rights and the rest notify plainly. Config skips its
-- check of every item's author on such a round unless the perms moved.
local otherQueued = false
local configQueued = false
local itemsOnly   = false
local lightOnly   = false

-- Notifications about peer presence and self-reported statistics must not
-- trigger a full authorization check of the shared Config database.
function ns.notify(why)
    if why == "items" then
        configQueued = true
    elseif why ~= "stats" and why ~= "peer" then
        otherQueued = true
    end

    if notifyQueued then return end
    notifyQueued = true
    C_Timer.After(0.50, function()
        notifyQueued = false
        itemsOnly = not otherQueued
        lightOnly = not otherQueued and not configQueued
        otherQueued, configQueued = false, false
        if ns.Performance.isWatching() then
            for i, fn in ipairs(listeners) do
                ns.Performance.call(listenerLabels[i] or ("Notify #" .. i), fn)
            end
        else
            for _, fn in ipairs(listeners) do fn() end
        end
        itemsOnly, lightOnly = false, false
    end)
end

--- Is it safe to skip a full Config item-authorization scan this round?
function ns.notifiedItemsOnly()
    return itemsOnly
end
--- Did only presence/stats change (no Config items, rank or permissions)?
function ns.notifiedLightOnly()
    return lightOnly
end

-- Run once the player exists: realm, guild and GUID are unknown at
-- ADDON_LOADED.
local readyFns = {}

function ns.onReady(fn)
    table.insert(readyFns, fn)
end

-- Low-bandwidth control. Local and account-wide; never changes other members.
ns.NetworkControl = {}
local NC = ns.NetworkControl
function NC.windowVisible()
    return ns.UI and ns.UI.isWindowVisible and ns.UI.isWindowVisible() == true
end
function NC.canTransfer()
    local s = ns.settings
    if s and s.disableAllTransfers == true then return false end
    if s and s.pauseTransfersWhenHidden == true and not NC.windowVisible() then return false end
    return true
end
-- Separate CPU throttling from the wire switch. This only hibernates
-- non-essential background jobs, not encounter/loot/raid-event handlers.
function NC.sleepBackground()
    return ns.settings and ns.settings.pauseTransfersWhenHidden == true and not NC.windowVisible() or false
end
function NC.canSend() return NC.canTransfer() end
function NC.canReceive() return NC.canTransfer() end
local lastResumeSync
function NC.refreshMode(wasHidden)
    if NC.canTransfer() and wasHidden and ns.Alts and ns.Alts.networkResume then
        ns.Alts.networkResume()
    end
    if ns.Comms and ns.Comms.clearPending and not NC.canTransfer() then
        ns.Comms.clearPending()
    elseif ns.Comms and ns.Comms.refresh and NC.canTransfer() and wasHidden then
        -- Opening/closing the panel repeatedly should not trigger a full
        -- roster and 16-bucket Config comparison on every open.
        local now = GetTime()
        if not lastResumeSync or now - lastResumeSync >= 300 then
            lastResumeSync = now
            C_Timer.After(1 + math.random() * 2, function()
                if NC.canTransfer() then ns.Comms.refresh(true) end
            end)
        end
    end
end

-- ---------------------------------------------------------------------
-- Saved state
-- ---------------------------------------------------------------------

local DEFAULTS = {
    minimap      = true,
    minimapAngle = 200,
    windowTab    = "statistics",
    -- Roster tab: show offline members too.
    showOffline  = true,
    disableRosterTab = false, -- Hide UI only; shared roster/permissions remain active.
    -- Roster tab: the column it is sorted by, and whether reversed.
    rosterSort     = "name",
    rosterSortDesc = false,
    -- Hide chat and group invites from players on the guild's
    -- PvP target alerts are opt-in; keep explicit existing preferences.
    pauseTransfersWhenHidden = false, -- Opt-in: silence sync while UI is closed.
    disableAllTransfers = false,      -- Opt-in: no automatic addon exchange even with UI open.
    -- Call to Arms (CallToArms.lua): the on-screen button, and the raid
    -- warning, sound and popup when a guildmate calls, and the map pin.
    -- ctaPos is where the button was dragged (nil: under the minimap).
    -- 1.3.5: the alerts and the pin start off; each member turns them on.
    ctaButton      = true,
    ctaAlerts      = false,
    ctaPin         = false,
    -- Raid alerts (RaidAlert.lua), for raids you are signed up for or in
    -- the lineup of: "full" (a chat line, a raid warning, a sound and a
    -- popup), "chat" (the line alone) or "off"; and how many minutes
    -- before the start the first one comes (30, 15, 10 or 5; a second
    -- comes at the start).
    raidAlerts     = "full",
    raidAlertLead  = 15,

}

ns.on("ADDON_LOADED", function(name)
    if name ~= ADDON_NAME then
        return
    end

    ForeverGuildDB = ForeverGuildDB or {}
    local db = ForeverGuildDB

    db.settings = db.settings or {}
    for k, v in pairs(DEFAULTS) do
        if db.settings[k] == nil then
            db.settings[k] = v
        end
    end

    -- 1.3.5: Call to Arms alerts and the map pin go off once, however
    -- they were set before; ticked again after this, they stay on.
    if not db.ctaAlertsOff then
        db.settings.ctaAlerts = false
        db.settings.ctaPin    = false
        db.ctaAlertsOff       = true
    end

    -- guildKey -> what this client last saw of that guild's data
    -- (Store and Comms own the shape).
    db.cache     = db.cache or {}
    db.selfNames = db.selfNames or {}

    -- This account's characters and its main in each guild (THIS
    -- ACCOUNT'S CHARACTERS, below). Every character whose full name was
    -- learned before 2.0 is in selfNames: it starts the list, by name
    -- alone, until its own roster row is read.
    db.characters = type(db.characters) == "table" and db.characters or {}
    db.mains      = type(db.mains) == "table" and db.mains or {}
    for guid, name in pairs(db.selfNames) do
        if type(guid) == "string" and type(name) == "string" and type(db.characters[guid]) ~= "table" then
            db.characters[guid] = { name = name }
        end
    end

    ns.db       = db
    ns.settings = db.settings
end)

ns.on("PLAYER_LOGIN", function()
    local guid = ns.myGUID()
    if guid and ns.db.selfNames[guid] then
        ns.selfName = ns.db.selfNames[guid]
    end

    if ns.Performance.isWatching() then
        for i, fn in ipairs(readyFns) do
            ns.Performance.call(callbackLabel("Ready", fn, i), fn)
        end
    else
        for _, fn in ipairs(readyFns) do fn() end
    end
end)
