--[=[---------------------------------------------------------------------
  Raids — raid events, signups and the lineup, over Config's shared copy
  (E, N and M items). TabRaids shows them; RaidAlert and Attendance read
  them too.

  Everyone sees everything and signs up their own characters. Raid
  leaders (Store.can "raids") create, edit, cancel and delete events and
  place players in the lineup.

  THE RULES HERE are for our own edits only; Config checks what every
  receiver can check alike, and never these:

    - Writes wait for this session's first compare (Config.compared).
    - At most 40 events not over and not cancelled.
    - Repeat weekly: 1 to 8 events a week apart on the realm's clock
      (Time.weekly keeps 8:00 PM across daylight saving).
    - Once anyone has signed up or been placed, the start moves at most
      72 hours (Raids.TOO_FAR), never once the raid has started:
      signups carry the start they were made for.
    - Cancel keeps the event; Delete (before the start, the GM any time)
      takes its signups, lineup, records and final with it. Edit and
      cancel take a scope: "this" or "later" in its series.
    - A signup after the start is late. A character may bring one of the
      player's own characters (itself by default).
    - The lineup is one M per player. Confirm all places everyone signed
      up and not yet placed: Confirmed up to the size, the rest stay signed up.

  WHAT IS SHOWN: per player (Alts.playerOf), the newest signup wins, but
  a signup made in game always beats one a Raid leader imported from
  forevercommunity.org (via "site"). A player in the lineup shows only
  there, flagged cant when a newer signup says they can't come (that
  place counts as open). Raids.event(id) and Raids.events({ past })
  return the views TabRaids draws.
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local Raids = {}
ns.Raids = Raids

local DAY          = 24 * 60 * 60
local MAX_OPEN     = 40             -- events not over and not cancelled
local MAX_WEEKS    = 8
local MAX_MOVE     = 72 * 60 * 60   -- once anyone has signed up or been placed
local AHEAD        = 120 * DAY      -- Config's bounds on a start, from the event's created
local EARLY        = DAY
local DEFAULT_DUR  = 180
local DEFAULT_SIZE = 25
local MIN_DUR      = 30
local MAX_DUR      = 600
local MAX_SIZE     = 40
local MAX_TEAM     = 9
local TITLE_MAX    = 32
local NOTE_MAX     = 80
local SIGNUP_NOTE  = 60
local LOCK_MARK = " RAIDLOCK1"
local function hasSignupLock(e)
    return e and type(e.note)=="string" and e.note:find("RAIDLOCK1",1,true) ~= nil or false
end

local STATUS = { y = true, m = true, l = true, n = true }
local ROLES  = { T = true, H = true, D = true }
local LANES  = { c = true, b = true, ["-"] = true }
local ROLE_ORDER = { T = 1, H = 2, D = 3 }
-- Your pill's words stay English here (TabRaids keys its colours by them,
-- and shows them through L).
local PILLS = { y = ns.Lkey("Coming"), m = ns.Lkey("Tentative"), l = ns.Lkey("Late"), n = ns.Lkey("Reserve candidate") }

-- Stable type codes travel with the shared event, like the existing locks.
-- Keep the type out of the title and strip the tag from player-facing notes.
Raids.types = {
    {code="B",key="barrow",name="Barrow Deeps",size=10,icon="INV_Misc_Root_02"},
    {code="H",key="hyjal",name="Hyjal Summit",size=20,icon="Spell_Nature_Regeneration"},
    {code="O",key="onyxia",name="Onyxia's Lair",size=40,icon="INV_Misc_Head_Dragon_01"},
}
local byCode={}
for _,v in ipairs(Raids.types) do
    byCode[v.code]=v
    v.texture="|TInterface\\Icons\\"..v.icon..":15:15|t "
end
local function storedType(e)
    -- Anywhere in the note: 1.12.0 appends its lock marks after the tag.
    return e.raidType or (e.note or ""):match("#RT:([BHO])")
end
-- A missing roster level may still be available for a visible unit.
-- Require a matching GUID, never resolve a name through the linked main.
function Raids.raidLevel(m)
    if not m then return nil end
    local level = tonumber(m.level)
    if level and level > 0 then return level end
    if m.guid and UnitTokenFromGUID and UnitGUID and UnitLevel then
        local unit = UnitTokenFromGUID(m.guid)
        if ns.usable(unit) and unit then
            local guid = UnitGUID(unit)
            if ns.usable(guid) and guid == m.guid then
                local value = UnitLevel(unit)
                level = ns.usable(value) and tonumber(value)
                if level and level > 0 then return level end
            end
        end
    end
end

-- Explicit type only. typeOf also infers types from free-form titles.
function Raids.requires60(e)
    local code = storedType(e)
    return code == "B" or code == "H" or code == "O"
end

function Raids.levelError(e, name)
    if not Raids.requires60(e) then return end
    local level = Raids.raidLevel(ns.Store.member(name))
    if not level then
        return L["%s: no level data. Level 60 is required. Refresh the guild list."]:format(ns.shortName(name))
    end
    if level ~= 60 then
        return L["%s is level %d. This raid requires level 60."]:format(ns.shortName(name), level)
    end
end

local function plainNote(note)
    return (note or ""):gsub("%s*#RT:[BHO]","")
end
function Raids.typeOf(e)
    local code=storedType(e)
    if byCode[code] then return byCode[code] end
    local s=" "..(e.title or ""):lower():gsub("[^a-z]+"," ").." "
    local found
    for _,v in ipairs(Raids.types) do
        if s:find(" "..v.key.." ",1,true) or (v.code=="B" and s:find(" bd ",1,true)) then
            if found then return nil end
            found=v
        end
    end
    return found
end
function Raids.displayTitle(e)
    local v=Raids.typeOf(e)
    return (v and v.texture or "")..e.title
end
local function sealType(f)
    if not f.raidType then return true end
    f.note=ns.Store.clean(f.note,NOTE_MAX)
    local note=f.note..(f.note~="" and " " or "").."#RT:"..f.raidType
    if ns.Store.clean(note,NOTE_MAX)~=note then return false end
    f.note=note
    return true
end

-- What the tabs say, and why a write was refused (worded for their
-- status lines). English keys: callers compare them (why == Raids.TOO_FAR)
-- and show them through L where they draw them (Locales/Locale.lua).
Raids.ASKING        = ns.Lkey("Asking the guild for raids…")
Raids.EMPTY         = ns.Lkey("No raids scheduled yet. Officers with Raid leader create them.")
Raids.NOT_IN_GUILD  = ns.Lkey("You're not in a guild.")
Raids.NOT_READY     = ns.Lkey("Still asking the guild for its raids. Try again in a moment.")
Raids.NOT_ON_ROSTER = ns.Lkey("The guild roster hasn't loaded yet. Try again in a moment.")
Raids.NOT_RAIDS     = ns.Lkey("You can't set up raid events.")
Raids.NO_EVENT      = ns.Lkey("That raid isn't in your copy any more.")
Raids.CANCELLED     = ns.Lkey("That raid has been cancelled.")
Raids.OVER          = ns.Lkey("That raid is over.")
Raids.STARTED       = ns.Lkey("That raid has started, so its start can't move any more.")
Raids.TOO_FAR       = ns.Lkey("Players have signed up, so this raid can move at most 72 hours. Cancel it and create a new event instead.")
Raids.TOO_MANY      = ns.Lkey("There are 40 raids coming up already. Cancel one, or wait for one to end.")
Raids.BAD_TITLE     = ns.Lkey("Give the raid a title.")
Raids.BAD_START     = ns.Lkey("Pick a start time for the raid.")
Raids.PAST          = ns.Lkey("That raid would be over already.")
Raids.BAD_AHEAD     = ns.Lkey("A raid can be set up at most 120 days ahead.")
Raids.BAD_DUR       = ns.Lkey("A raid lasts 30 to 600 minutes.")
Raids.BAD_SIZE      = ns.Lkey("A raid holds 1 to 40 players.")
Raids.BAD_TEAM      = ns.Lkey("That raid team doesn't exist.")
Raids.BAD_WEEKS     = ns.Lkey("Repeat weekly for 1 to 8 weeks.")
Raids.BAD_SCOPE     = ns.Lkey("Change this event, or this and the later ones in its series.")
Raids.BAD_STATUS    = ns.Lkey("Coming, tentative, late or can't come?")
Raids.BAD_ROLE      = ns.Lkey("That isn't a role.")
Raids.BAD_BRING     = ns.Lkey("You can only bring one of your own characters in the guild.")
Raids.BAD_LANE      = ns.Lkey("That isn't a place in the lineup.")
Raids.BAD_PLAYER    = ns.Lkey("That isn't a guild member.")
Raids.DELETE_GM     = ns.Lkey("Only the Guild Master can delete a raid that has started. Cancel it instead.")
Raids.DELETE_STARTED = ns.Lkey("Only the Guild Master can delete a raid that has started.")   -- one cancelled already
Raids.RIGHT_ON      = ns.Lkey("Raid leader is on %s, not this character.")

local function noop() end

local function fail(cb, why)
    cb(false, why)

    return false, why
end

local bare = ns.Store.bare

local function copy(t)
    local out = {}
    for k, v in pairs(t) do
        out[k] = v
    end

    return out
end

--- upcoming, live, ended or cancelled, at now.
function Raids.stateOf(e, now)
    now = now or ns.now()
    if e.cancelled then
        return "cancelled"
    end
    if now < e.at then
        return "upcoming"
    end
    if now < e.at + e.dur * 60 then
        return "live"
    end

    return "ended"
end

local function over(e, now)
    return now >= e.at + e.dur * 60
end

--- May we write now (and, with needRight, set up raid events)? true, or
--- false and why.
local function ready(needRight)
    local Config, Store = ns.Config, ns.Store
    if not IsInGuild() then
        return false, Raids.NOT_IN_GUILD
    end
    if not Config.compared() then
        return false, Raids.NOT_READY
    end

    local me = ns.me()
    if not Store.member(me) then
        return false, Raids.NOT_ON_ROSTER
    end
    if needRight and not Store.can(me, "raids") then
        return false, Raids.NOT_RAIDS
    end

    return true
end

--- What the tabs show before anything else: "noguild" (with
--- Raids.NOT_IN_GUILD), "asking" (Raids.ASKING: before this session's
--- first compare, the list so far dimmed), or "ready".
function Raids.readiness()
    if not IsInGuild() then
        return "noguild", Raids.NOT_IN_GUILD
    end
    if not ns.Config.compared() then
        return "asking", Raids.ASKING
    end

    return "ready"
end

--- May this character set up raid events?
function Raids.canManage()
    local me = ns.me()

    return ns.Store.member(me) ~= nil and ns.Store.can(me, "raids")
end

-- Officer-only manual reserve operations, matching the raid management UI.
function Raids.canManageReserve()
    local me = ns.me()
    local member = ns.Store.member(me)
    local rank = member and (member.rankName or ""):lower() or ""
    return Raids.canManage() and (ns.Store.isGM(me) or rank == "rada" or rank == "opiekun")
end

--- "Raid leader is on <main>, not this character." on an alt of a player
--- whose main has the right and this character hasn't; else nil.
function Raids.rightNote()
    local me = ns.me()
    if not ns.Store.member(me) or ns.Store.can(me, "raids") then
        return nil
    end

    local main = ns.Alts.myPlayer()
    if main and bare(main) ~= bare(me) and ns.Store.can(main, "raids") then
        return L[Raids.RIGHT_ON]:format(ns.shortName(main))
    end

    return nil
end

-- ---------------------------------------------------------------------
-- Reading the copy
-- ---------------------------------------------------------------------

--- A copy of the event held for id, or nil (none, or deleted).
local function eventOf(id)
    local key = type(id) == "string" and ns.Config.eventKey(id)
    local e = key and ns.Config.item(key)
    if not e or e.removed then
        return nil
    end

    return e
end

--- The signups and lineup places held, by event id: of one event, or of
--- every one (id nil). The items are Config's own: read, never changed.
local function partsOf(id)
    local Config = ns.Config
    local signups, places = {}, {}

    Config.each("N", function(_, n, which)
        local list = signups[which]
        if not list then
            list = {}
            signups[which] = list
        end
        list[#list + 1] = n
    end, id)

    Config.each("M", function(_, m, which)
        local list = places[which]
        if not list then
            list = {}
            places[which] = list
        end
        list[#list + 1] = m
    end, id)

    return signups, places
end

--- Is signup a newer than b (b may be nil)? On the same stamp, the
--- greater character's name.
local function newerSignup(a, b)
    if not b then
        return true
    end
    -- The player's own, made in game, before one made for them on
    -- forevercommunity.org, as Config keeps them.
    if a.via ~= b.via then
        return a.via == nil
    end
    if a.t ~= b.t then
        return a.t > b.t
    end

    return bare(a.char) > bare(b.char)
end

--- The newest signup of each player (by Alts.playerOf of its character):
--- player without realm (Realms.key: with it when two members share the
--- name on two servers) -> { player = full name, item }.
local function signupsByPlayer(list)
    local out = {}

    for _, n in ipairs(list or {}) do
        local player = ns.Alts.playerOf(n.char)
        local k = ns.Realms.key(player)
        local cur = out[k]
        if not cur or newerSignup(n, cur.item) then
            out[k] = { player = player, item = n }
        end
    end

    return out
end

--- The newest lineup place of each player, the names folded as they are
--- read: player without realm -> { player = full name, item }.
local function placesByPlayer(list)
    local out = {}

    for _, m in ipairs(list or {}) do
        local player = ns.Alts.playerOf(ns.Store.canonical(m.player))
        local k = bare(player)
        local cur = out[k]
        if not cur or m.t > cur.item.t or (m.t == cur.item.t and m.player > cur.item.player) then
            out[k] = { player = player, item = m }
        end
    end

    return out
end

local function placed(p)
    return p ~= nil and (p.item.lane == "c" or p.item.lane == "b")
end

--- The same two folds, for Attendance: a list of signups (or lineup
--- places) of one event -> player without realm -> { player, item }.
function Raids.foldSignups(list)
    return signupsByPlayer(list)
end

function Raids.foldPlaces(list)
    return placesByPlayer(list)
end

--- A member's role on the roster (their R item), or nil.
local function rosterRole(name)
    local m = ns.Store.member(name)

    return m and m.tag and m.tag.role or nil
end

local WITHDRAW_MARK = "INNOWITHDRAW1"
local function withdrawn(n)
    return n ~= nil and n.status == "n" and type(n.note) == "string"
        and n.note:sub(1, #WITHDRAW_MARK) == WITHDRAW_MARK
end
-- Officers only publish their own M record. Never rewrite another player's N.
function Raids.isWithdrawn(n, place)
    return withdrawn(n) or (place and place.lane=="x" and (not n or place.t>=n.t)) or false
end

local function signupEntry(player, n, e)
    return {
        gsSpec=n.gsSpec, gsScore=n.gsScore, gsLevel=n.gsLevel, gsEnchant=n.gsEnchant, gsFit=n.gsFit,
        player = player, char = n.char, bring = n.bring or n.char, role = n.role, offRole = n.offRole, note = n.note or "",
        status = n.status, signed = n.signed, late = n.signed ~= nil and n.signed > e.at, t = n.t,
        via = n.via, by = n.by,
    }
end

local function bySignupOrder(a, b)
    local x, y = a.signed or math.huge, b.signed or math.huge
    if x ~= y then
        return x < y
    end
    if a.t ~= b.t then
        return a.t < b.t
    end

    return a.player < b.player
end

local function byRoleThenName(a, b)
    local x, y = ROLE_ORDER[a.role] or 4, ROLE_ORDER[b.role] or 4
    if x ~= y then
        return x < y
    end

    return a.player < b.player
end

--- How this account (or a player) stands in one event, from its signups
--- and lineup places (lists of items: Config's, or a saved copy's read
--- as it is), chars (names without realm -> true: its characters) and
--- player (its main, without realm). Local data only, so it works before
--- any link has settled:
---   { signup = the newest signup whose character, or the one it brings,
---     is one of chars; lane = "c", "b", "-" or nil (the newest place of
---     the player or one of chars); place; cant (that signup says can't
---     come, and is newer than the place); going (RaidAlert's rule:
---     signed up coming, tentative or late, or placed on Confirmed or the
---     Bench without a newest signup of can't come) }.
function Raids.standing(signups, places, chars, player)
    local best
    for _, n in ipairs(signups or {}) do
        local mine = type(n) == "table" and type(n.char) == "string" and type(n.t) == "number"
            and (chars[bare(n.char)] or (type(n.bring) == "string" and chars[bare(n.bring)]))
        if mine and newerSignup(n, best) then
            best = n
        end
    end

    local place
    for _, m in ipairs(places or {}) do
        local mine = type(m) == "table" and type(m.player) == "string" and type(m.t) == "number"
            and (m.player == player or chars[m.player])
        if mine and (not place or m.t > place.t) then
            place = m
        end
    end

    local lane = place and place.lane or nil
    if lane=="x" then lane=nil end
    if Raids.isWithdrawn(best, place) then
        return { signup = best, place = place, lane = nil, going = false, cant = true, withdrawn = true }
    end
    local going
    if best then
        going = best.status ~= "n"
    else
        going = lane == "c" or lane == "b"
    end

    return {
        signup = best, place = place, lane = lane, going = going,
        cant = best ~= nil and best.status == "n" and (place == nil or best.t > place.t),
    }
end

--- This account's characters and player here, for Raids.standing: the
--- local list (Alts.mine), this character once its full name is known,
--- and whatever is linked to the player.
local function myContext()
    local chars = {}
    for _, c in ipairs(ns.Alts.mine()) do
        chars[bare(c.name)] = true
    end

    local me = ns.me()
    if ns.Store.member(me) then
        chars[bare(me)] = true
    end

    local player = ns.Alts.myPlayer()
    for _, c in ipairs(ns.Alts.charactersOf(player)) do
        chars[bare(c)] = true
    end

    return { chars = chars, player = player and bare(player), name = player }
end

--- An event as the tabs show it (see the header), from a copy of its E
--- and the lists of its signups and places.
local function view(e, signups, places, now, ctx)
    local ev = copy(e)
    -- SR lock is stored inside the existing synchronised event note.
    -- Hide this control marker from all ordinary raid descriptions.
    ev.signupLocked = hasSignupLock(e)
    ev.raidType = storedType(e)
    ev.note = plainNote(ev.note):gsub("%s*SRLOCK1", ""):gsub("%s*SROPEN1", ""):gsub("%s*RAIDLOCK1", "")
    ev.state = Raids.stateOf(e, now)
    ev.ends = e.at + e.dur * 60

    local bySignup = signupsByPlayer(signups)
    local byPlace = placesByPlayer(places)

    ev.withdrawnPlayers = {}
    ev.clearedReserve = {}
    for k,p in pairs(byPlace) do
        local signup=bySignup[k]
        if p.item.lane=="x" and (not signup or p.item.t>=signup.item.t) then
            ev.withdrawnPlayers[k]=true
        end
        if p.item.lane=="-" and (not signup or p.item.t >= signup.item.t) then ev.clearedReserve[k]=true end
    end
    for _, entry in pairs(bySignup) do
        if withdrawn(entry.item) then ev.withdrawnPlayers[bare(entry.player)] = true end
    end
    ev.lineup = { c = {}, b = {} }
    local openTaken = 0
    for k, p in pairs(byPlace) do
        if placed(p) and not ev.withdrawnPlayers[bare(p.player)] then
            local s = bySignup[k]
            local entry = {
                player = p.player, lane = p.item.lane, t = p.item.t, by = p.item.by,
                signup = s and signupEntry(s.player, s.item, e) or nil,
                cant = s ~= nil and s.item.status == "n" and s.item.t > p.item.t,
            }
            entry.role = (entry.signup and entry.signup.role) or rosterRole(p.player)
            entry.offRole = entry.signup and entry.signup.offRole or nil
            local list = ev.lineup[entry.lane]
            list[#list + 1] = entry
            if entry.lane == "c" and not entry.cant then
                openTaken = openTaken + 1
            end
        end
    end
    table.sort(ev.lineup.c, byRoleThenName)
    table.sort(ev.lineup.b, byRoleThenName)

    ev.signups = { y = {}, m = {}, l = {}, n = {} }
    for k, s in pairs(bySignup) do
        if not placed(byPlace[k]) and not withdrawn(s.item) and not ev.withdrawnPlayers[k] then
            local list = ev.signups[s.item.status]
            list[#list + 1] = signupEntry(s.player, s.item, e)
        end
    end
    for k,p in pairs(byPlace) do
        if p.item.lane=="-" and not bySignup[k] and not ev.withdrawnPlayers[bare(p.player)] then
            ev.signups.y[#ev.signups.y+1]={player=p.player,char=p.player,bring=p.player,role=rosterRole(p.player),status="y",note="Przywrocony przez oficera",t=p.item.t,by=p.item.by}
        end
    end
    for _, list in pairs(ev.signups) do
        table.sort(list, bySignupOrder)
    end

    -- A team's members who neither signed up nor were placed.
    ev.noAnswer = {}
    if e.team then
        local seen = {}
        for _, m in ipairs(ns.Store.groupMembers(e.team)) do
            local player = ns.Alts.playerOf(m.name)
            local k = bare(player)
            if not seen[k] and not bySignup[k] and not placed(byPlace[k]) then
                seen[k] = true
                ev.noAnswer[#ev.noAnswer + 1] = { player = player, role = rosterRole(player) }
            end
        end
        table.sort(ev.noAnswer, byRoleThenName)
    end

    ev.counts = {
        coming = #ev.signups.y, tentative = #ev.signups.m, late = #ev.signups.l, cant = #ev.signups.n,
        confirmed = #ev.lineup.c, bench = #ev.lineup.b, noAnswer = #ev.noAnswer,
        open = math.max(0, e.size - openTaken),
    }

    -- Where this account stands (the tab's pill).
    if ctx then
        local s = Raids.standing(signups, places, ctx.chars, ctx.player)
        local mine = {
            player = ctx.name, status = s.signup and s.signup.status or nil, lane = s.lane, cant = s.cant,
            signup = s.signup and signupEntry(ns.Alts.playerOf(s.signup.char), s.signup, e) or nil,
        }
        -- A place whose newer signup says can't come is no place (it
        -- counts as open, and no alert comes for it): Can't.
        if s.withdrawn then
            mine.status, mine.lane, mine.signup, mine.pill = nil, nil, nil, nil
            mine.withdrawn = true
        elseif s.cant then
            mine.pill = PILLS.n
        elseif s.lane == "c" then
            mine.pill = ns.Lkey("Confirmed")
        elseif s.lane == "b" then
            mine.pill = ns.Lkey("Bench")
        elseif mine.status then
            mine.pill = PILLS[mine.status]
        end
        ev.mine = mine
    end

    return ev
end

--- One event as the tabs show it (see the header), or nil.
function Raids.event(id)
    local e = eventOf(id)
    if not e then
        return nil
    end

    local signups, places = partsOf(id)

    return view(e, signups[id], places[id], ns.now(), myContext())
end

--- The events not over yet, soonest first; with opts.past those over,
--- newest first (cancelled ones with either, by when they were to be).
function Raids.events(opts)
    local past = type(opts) == "table" and opts.past == true
    local all = type(opts)=="table" and opts.all==true
    local now = ns.now()
    local signups, places = partsOf(nil)
    local ctx = myContext()
    local out = {}

    ns.Config.each("E", function(_, e)
        -- Once final attendance has been approved, the event belongs to
        -- Attendance / Past Raids, not the signup/planning interface.
        local f = ns.Config.item(ns.Config.finalKey(e.id))
        if not e.removed and not (f and f.final) and (all or over(e, now) == past) then
            out[#out + 1] = view(copy(e), signups[e.id], places[e.id], now, ctx)
        end
    end)

    table.sort(out, function(a, b)
        if a.at ~= b.at then
            if past then
                return a.at > b.at
            end

            return a.at < b.at
        end

        return a.id < b.id
    end)

    return out
end

--- The next event, not cancelled and not over, that a player is going to
--- (Raids.standing's rule): this account's player when nil. nil if none.
function Raids.nextFor(player)
    local ctx
    if player == nil then
        ctx = myContext()
    else
        local chars = {}
        for _, c in ipairs(ns.Alts.charactersOf(player)) do
            chars[bare(c)] = true
        end
        ctx = { chars = chars, player = bare(ns.Alts.playerOf(player)) }
    end

    local now = ns.now()
    local signups, places = partsOf(nil)
    local best

    ns.Config.each("E", function(_, e)
        local f = ns.Config.item(ns.Config.finalKey(e.id))
        if not e.removed and not e.cancelled and not (f and f.final) and not over(e, now) then
            local s = Raids.standing(signups[e.id], places[e.id], ctx.chars, ctx.player)
            if s.going and (not best or e.at < best.at or (e.at == best.at and e.id < best.id)) then
                best = e
            end
        end
    end)

    return best and Raids.event(best.id) or nil
end

--- How many events are not over and not cancelled (the cap counts these).
local function openCount(now)
    local n = 0
    ns.Config.each("E", function(_, e)
        local f = ns.Config.item(ns.Config.finalKey(e.id))
        if not e.removed and not e.cancelled and not (f and f.final) and not over(e, now) then
            n = n + 1
        end
    end)

    return n
end

-- ---------------------------------------------------------------------
-- Events: create, edit, cancel, delete
-- ---------------------------------------------------------------------

--- def's fields, cleaned and checked, over base's (the event being
--- edited, or nil for a new one): { title, at, dur, size, team, note },
--- or nil and why.
local function fields(def, base)
    local Store = ns.Store
    base = base or {}
    local out = {}

    out.raidType=def.raidType or storedType(base)
    if out.raidType and not byCode[out.raidType] then return nil,L["Unknown raid type."] end
    if def.title ~= nil then
        out.title = Store.clean(def.title, TITLE_MAX)
    else
        out.title = base.title or ""
    end
    if out.title == "" then
        return nil, Raids.BAD_TITLE
    end

    local at = def.at
    if at == nil then
        at = base.at
    end
    at = tonumber(at)
    if not at or at ~= at then
        return nil, Raids.BAD_START
    end
    out.at = math.floor(at)

    local dur = def.dur
    if dur == nil then
        dur = base.dur or DEFAULT_DUR
    end
    dur = tonumber(dur)
    if not dur or dur ~= math.floor(dur) or dur < MIN_DUR or dur > MAX_DUR then
        return nil, Raids.BAD_DUR
    end
    out.dur = dur

    local size = def.size
    if size == nil then
        size = base.size or DEFAULT_SIZE
    end
    size = tonumber(size)
    if not size or size ~= math.floor(size) or size < 1 or size > MAX_SIZE then
        return nil, Raids.BAD_SIZE
    end
    out.size = size

    -- false or 0: no team. A team must exist when it is chosen; an edit
    -- leaving a team that has since been deleted as it was may keep it.
    local team = def.team
    if team == nil then
        out.team = base.team
    elseif team == false or team == 0 or team == "" then
        out.team = nil
    else
        team = tonumber(team)
        if not team or team ~= math.floor(team) or team < 1 or team > MAX_TEAM then
            return nil, Raids.BAD_TEAM
        end
        if team ~= base.team and not ns.Config.groupView(team) then
            return nil, Raids.BAD_TEAM
        end
        out.team = team
    end

    if def.note ~= nil then
        out.note = plainNote(Store.clean(def.note, NOTE_MAX)):gsub("%s*SROPEN1",""):gsub("%s*SRLOCK1","")
    else
        out.note = plainNote(base.note)
    end

    return out
end

--- The E item put for an event: its fields, and what an edit keeps.
local function eventItem(f, series, cancelled)
    return {
        title = f.title, at = f.at, dur = f.dur, size = f.size, team = f.team, note = f.note,
        series = series, cancelled = cancelled and true or false,
    }
end

--- Has anyone signed up for, or been placed in, event id?
local function hasParts(id)
    local Config = ns.Config
    if Config.each("N", noop, id) > 0 then
        return true
    end

    return Config.each("M", noop, id) > 0
end

--- Create a raid event: def = { title, at (server time: the form's realm
--- date and time through Time), dur (minutes, 180), size (25), team (a
--- raid group's id, or nil), note }; weeks: 1 to 8 events, a week apart
--- on the realm's clock (Repeat weekly), nil for one. One change.
--- cb(true, ids) and returns true, ids (the new events' ids, in order),
--- or false and why.
function Raids.create(def, cb, weeks)
    cb = cb or noop

    local ok, why = ready(true)
    if not ok then
        return fail(cb, why)
    end

    if weeks == nil then
        weeks = 1
    end
    weeks = tonumber(weeks)
    if not weeks or weeks ~= math.floor(weeks) or weeks < 1 or weeks > MAX_WEEKS then
        return fail(cb, Raids.BAD_WEEKS)
    end

    if type(def) ~= "table" then
        return fail(cb, Raids.BAD_TITLE)
    end
    local f, bad = fields(def, nil)
    if not f then
        return fail(cb, bad)
    end

    local now = ns.now()
    if not sealType(f) then return fail(cb,L["Shorten the raid note to 74 characters."]) end
    if f.at + f.dur * 60 <= now then
        return fail(cb, Raids.PAST)
    end

    -- A week apart on the realm's clock, each within Config's bounds: a
    -- start at most 120 days after the event was made.
    local ats = { f.at }
    for k = 1, weeks - 1 do
        ats[k + 1] = ns.Time.weekly(f.at, k)
    end
    if ats[weeks] > now + AHEAD then
        return fail(cb, Raids.BAD_AHEAD)
    end

    if openCount(now) + weeks > MAX_OPEN then
        return fail(cb, Raids.TOO_MANY)
    end

    local Config = ns.Config
    local ids = Config.newEventIds(weeks)
    if #ids < weeks then
        return fail(cb, Raids.NOT_ON_ROSTER)
    end

    local series = weeks > 1 and ids[1] or nil
    local list = {}
    for k = 1, weeks do
        local item = eventItem(f, series, false)
        item.at = ats[k]
        list[k] = { Config.eventKey(ids[k]), item }
    end

    local put, putWhy = Config.putMany(list)
    if not put then
        return fail(cb, putWhy)
    end

    cb(true, ids)

    return true, ids
end

--- The events a scope covers: the event itself ("this", or nil), or with
--- "later" the events of its series from it on, not over. Copies, by
--- start. nil and why for another scope.
local function scoped(e, scope, now, keep)
    if scope ~= nil and scope ~= "this" and scope ~= "later" then
        return nil, Raids.BAD_SCOPE
    end

    local out = { e }
    if scope == "later" and e.series then
        ns.Config.each("E", function(_, other)
            if other.id ~= e.id and not other.removed and other.series == e.series and other.at > e.at
                and not over(other, now) and (not keep or keep(other)) then
                out[#out + 1] = copy(other)
            end
        end)
    end

    table.sort(out, function(a, b)
        if a.at ~= b.at then
            return a.at < b.at
        end

        return a.id < b.id
    end)

    return out
end

--- Edit a raid event: def's fields as create's (those left out stay as
--- they are; team = false for none). scope: "this" (nil) or "later" (and
--- the later events in its series that aren't cancelled: the same fields,
--- and a moved start moved alike on the realm's clock, Time.moveLike).
--- One change, all or nothing. cb(ok, why).
function Raids.edit(id, def, cb, scope)
    cb = cb or noop

    local ok, why = ready(true)
    if not ok then
        return fail(cb, why)
    end

    local e = eventOf(id)
    if not e then
        return fail(cb, Raids.NO_EVENT)
    end
    if type(def) ~= "table" then
        return fail(cb, Raids.BAD_TITLE)
    end
    if def.srLock ~= nil and (type(def.srLock) ~= "boolean" or not (ns.SoftRes and ns.SoftRes.canManageLock())) then
        return fail(cb, "Tylko GM lub Rada z prawami rajdowymi moze blokowac rezerwacje NEED.")
    end

    if def.srLock ~= nil and (scope=="later" or not ns.SoftRes.canToggle(e)) then
        return fail(cb, L["Choose one active raid."])
    end
    if def.signupLock ~= nil and (type(def.signupLock) ~= "boolean" or not ns.Store.isGM(ns.me())) then
        return fail(cb, "Tylko GM moze zamykac lub otwierac zapisy.")
    end
    if def.signupLock ~= nil and (e.cancelled or over(e, ns.now()) or scope == "later") then
        return fail(cb, "Blokada dotyczy jednego aktywnego rajdu.")
    end

    local now = ns.now()
    local targets, bad = scoped(e, scope, now, function(other) return not other.cancelled end)
    if not targets then
        return fail(cb, bad)
    end

    local f, badField = fields(def, e)
    if not f then
        return fail(cb, badField)
    end

    local Config = ns.Config
    local list = {}
    for _, target in ipairs(targets) do
        local g = f
        if target ~= e then
            local tf, tbad = fields(def, target)
            if not tf then
                return fail(cb, tbad)
            end
            g = tf
            g.at = (f.at ~= e.at) and ns.Time.moveLike(target.at, e.at, f.at) or target.at
        end

        -- Ordinary form edits cannot accidentally remove a shared SoftRes lock.
        local reopened = target.note and target.note:find("SROPEN1",1,true)
        if def.srLock ~= nil then reopened = not def.srLock end
        reopened = reopened and g.at==target.at and Raids.stateOf(target,now)=="live"
        local locked = type(target.note) == "string" and target.note:find("SRLOCK1", 1, true) ~= nil
        if def.srLock ~= nil then locked = def.srLock end
        local signupLocked = hasSignupLock(target)
        if def.signupLock ~= nil then signupLocked = def.signupLock end
        g.note = tostring(g.note or ""):gsub("%s*SRLOCK1", ""):gsub("%s*SROPEN1", ""):gsub("%s*RAIDLOCK1", "")
        if locked or reopened then
            if #g.note > NOTE_MAX - 8 then
                return fail(cb, "Za dluga notatka rajdu do zapisania blokady. Skroc notatke.")
            end
            g.note = g.note .. (locked and " SRLOCK1" or " SROPEN1")
        end
        if signupLocked then
            if #g.note > NOTE_MAX - #LOCK_MARK then
                return fail(cb, "Za dluga notatka rajdu do zapisania blokady. Skroc notatke.")
            end
            g.note = g.note .. LOCK_MARK
        end

        if not sealType(g) then return fail(cb,L["The note is too long. Shorten it to save the raid type and locks."]) end
        if g.at ~= target.at then
            if now >= target.at then
                return fail(cb, Raids.STARTED)
            end
            if math.abs(g.at - target.at) > MAX_MOVE and hasParts(target.id) then
                return fail(cb, Raids.TOO_FAR)
            end
            if g.at < target.created - EARLY or g.at > target.created + AHEAD then
                return fail(cb, Raids.BAD_AHEAD)
            end
            if g.at + g.dur * 60 <= now then
                return fail(cb, Raids.PAST)
            end
        end

        list[#list + 1] = { Config.eventKey(target.id), eventItem(g, target.series, target.cancelled) }
    end

    return Config.putMany(list, cb)
end

function Raids.setSignupLocked(id, wanted, cb)
    if not ns.Store.isGM(ns.me()) then return fail(cb or noop, "Tylko GM moze zmienic blokade zapisow.") end
    return Raids.edit(id, {signupLock = not not wanted}, cb, "this")
end

--- Cancel a raid event (kept, shown as cancelled): "this" (nil) or
--- "later" (and the later events in its series). One change. cb(ok, why).
function Raids.cancel(id, cb, scope)
    cb = cb or noop

    local ok, why = ready(true)
    if not ok then
        return fail(cb, why)
    end

    local e = eventOf(id)
    if not e then
        return fail(cb, Raids.NO_EVENT)
    end

    local now = ns.now()
    if over(e, now) then
        return fail(cb, Raids.OVER)
    end

    local targets, bad = scoped(e, scope, now, function(other) return not other.cancelled end)
    if not targets then
        return fail(cb, bad)
    end

    local Config = ns.Config
    local list = {}
    for _, target in ipairs(targets) do
        if not target.cancelled then
            list[#list + 1] = { Config.eventKey(target.id), eventItem(target, target.series, true) }
        end
    end

    if #list == 0 then
        cb(true)

        return true
    end

    return Config.putMany(list, cb)
end

--- Finalized events are already archived for planning. Reject explicit deletion even for GM.
function Raids.remove(id, cb, permanent)
    cb = cb or noop

    local ok, why = ready(true)
    if not ok then
        return fail(cb, why)
    end

    local e = eventOf(id)
    if not e then
        return fail(cb, Raids.NO_EVENT)
    end

    local finished = ns.Config.item(ns.Config.finalKey(id))
    if finished and finished.final then
        if not permanent then
            -- Already archived by the presence of the final (F) record.
            cb(true)
            return true
        end
        -- The final may have arrived while the delete dialog was open.
        return fail(cb, L["A raid with approved attendance cannot be deleted."])
    end

    if ns.now() >= e.at and not ns.Store.isGM(ns.me()) then
        -- "Cancel it instead" means nothing for one cancelled already.
        return fail(cb, e.cancelled and Raids.DELETE_STARTED or Raids.DELETE_GM)
    end

    return ns.Config.put(ns.Config.eventKey(id), { removed = true }, cb)
end

-- ---------------------------------------------------------------------
-- Signups
-- ---------------------------------------------------------------------

--- The role this character signs up with when none is given: its role on
--- the roster, else the last it signed up with (any event).
local function defaultRole(me)
    local role = rosterRole(me)
    if role then
        return role
    end

    local mine, newest = bare(me), nil
    ns.Config.each("N", function(_, n, _, who)
        if who == mine and n.role and (not newest or n.t > newest.t) then
            newest = n
        end
    end)

    return newest and newest.role or nil
end

function Raids.signUp(id, def, cb)
    cb = cb or noop

    local ok, why = ready(false)
    if not ok then
        return fail(cb, why)
    end

    local e = eventOf(id)
    if not e then
        return fail(cb, Raids.NO_EVENT)
    end
    if e.cancelled then
        return fail(cb, Raids.CANCELLED)
    end
    if over(e, ns.now()) then
        return fail(cb, Raids.OVER)
    end

    def = type(def) == "table" and def or {}
    local Config, me = ns.Config, ns.me()
    local key = Config.signupKey(id, me)
    local held = Config.item(key)
    if hasSignupLock(e) and not (def.srReplace and held) then
        return fail(cb, "Zapisy zamkniete przez GM.")
    end

    local status = def.status
    if status == nil then
        status = held and held.status
    end
    if not STATUS[status] then
        return fail(cb, Raids.BAD_STATUS)
    end

    local role = def.role
    if role == false or role == "" or role == "-" then
        role = nil
    elseif role == nil then
        if held then
            role = held.role
        else
            role = defaultRole(me)
        end
    elseif not ROLES[role] then
        return fail(cb, Raids.BAD_ROLE)
    end

    local offRole = def.offRole
    if offRole == false or offRole == "" or offRole == "-" then
        offRole = nil
    elseif offRole == nil then
        offRole = held and held.offRole or nil
    elseif not ROLES[offRole] then
        return fail(cb, Raids.BAD_ROLE)
    end

    local withdraw=def.withdraw and status=="n" and def.note==WITHDRAW_MARK
    local bring=me
    local spec,score,level,ench,fit
    if not withdraw then
        if def.bring and def.bring~=me then return fail(cb,Raids.BAD_BRING) end
        local reason = Raids.levelError(e, me)
        if reason then return fail(cb, reason) end
        if def.srReplace then
            if not held or not held.gsSpec or held.bring~=me or held.note==WITHDRAW_MARK then
                return fail(cb,L["First sign up for the raid on this character and choose a specialization."])
            end
            local active=Raids.event(id)
            local current=active and active.mine and active.mine.signup
            if not current or not ns.Realms.same(current.char,me) then
                return fail(cb,L["Edit SoftRes on the character signed up for the raid."])
            end
            status,role,offRole=held.status,held.role,held.offRole
            -- With signups locked only the SR tag may change. Active group
            -- assignment determines loot eligibility even for a reserve signup.
            if status=="n" and not hasSignupLock(e) and ns.SoftRes.canReserve(id,me) then status="y" end
            spec,score,level,ench,fit=held.gsSpec,held.gsScore,held.gsLevel,held.gsEnchant,held.gsFit
        else
            spec=def.gsSpec
            if not ns.GearProfiles.allowed(spec) then return fail(cb,L["Choose a specialization of your class."]) end
            if role~=ns.GearProfiles.role(spec) then return fail(cb,L["The role does not match the specialization."]) end
        end
    end

    local note = def.note
    if note == nil then
        note = held and held.note or ""
    elseif not def.srReplace and ns.SoftRes and ns.SoftRes.keepTag then
        note = ns.SoftRes.keepTag(note, held and held.note or "")
    end
    -- The marker is reserved for the explicit withdrawal operation. A fresh
    -- ordinary signup (including reserve) must not inherit it.
    if not def.withdraw and note:sub(1, #WITHDRAW_MARK) == WITHDRAW_MARK then
        note = note:sub(#WITHDRAW_MARK + 1):gsub("^%s+", "")
    end
    if #note > SIGNUP_NOTE - (offRole and 7 or 0) then
        return fail(cb,"Notatka wraz z rezerwacjami przekracza limit 60 znakow. Skroc notatke.")
    end
    -- A player cannot bypass SoftRes eligibility by manually inserting
    -- an (SR:item:item) marker into the ordinary signup note. Status,
    -- role, bring and regular note changes remain available to all.
    if ns.SoftRes and ns.SoftRes.parse then
        local oldA,oldB = ns.SoftRes.parse(held and held.note)
        local newA,newB = ns.SoftRes.parse(note)
        if oldA ~= newA or oldB ~= newB then
            local allowed, reason = ns.SoftRes.canReserve(id, me)
            if not allowed then
                return fail(cb,"Nie mozna zmienic NEED: "..(reason or "brak uprawnien")..".")
            end
        end
    end

    if not withdraw and not def.srReplace then
        score,level,ench,fit=ns.GS.forSignup(spec)
        if not score then return fail(cb,level) end
    end
    local _, places = partsOf(id)
    local p = placesByPlayer(places[id])[bare(ns.Alts.playerOf(me))]
    local dismissed = p and p.item.lane=="x" and (not held or held.t<=p.item.t) and p.item.t
    return Config.put(key, {
        gsSpec=spec, gsScore=score, gsLevel=level, gsEnchant=ench, gsFit=fit,
        afterDismissal = dismissed or nil, status = status, role = role, offRole = offRole, bring = bring, note = ns.Store.clean(note, SIGNUP_NOTE), at = e.at,
    }, cb)
end

--- Withdraw this account using an existing status/note record. This preserves
--- protocol and SavedVariables, and prevents an older alt signup resurfacing.
function Raids.withdraw(id, cb)
    local ev = Raids.event(id)
    if not ev or not ev.mine or (not ev.mine.signup and not ev.mine.lane) then
        return fail(cb or noop, "Nie jestes zapisany na ten rajd.")
    end
    local s = ev.mine.signup
    -- A different character may have published in the same server second.
    -- Do not report a successful withdrawal if that newer alt record still wins.
    local ok, why = Raids.signUp(id, { status = "n", role = s and s.role or false,
        offRole = false, bring = false, note = WITHDRAW_MARK, withdraw = true })
    if ok then
        local updated = Raids.event(id)
        if not (updated and updated.mine and updated.mine.withdrawn) then
            ok, why = false, "Nowszy zapis innej postaci: ponow wypisanie za chwile."
        end
    end
    if cb then cb(ok, why) end
    return ok, why
end

-- ---------------------------------------------------------------------
-- The lineup
-- ---------------------------------------------------------------------

-- Planner writes may add multiple players. Fold their signups once.
function Raids.checkAddedLevels(e, added)
    if not Raids.requires60(e) then return end
    local records = {}
    ns.Config.each("N", function(_, n) records[#records + 1] = n end, e.id)
    local byPlayer = signupsByPlayer(records)
    for k, name in pairs(added) do
        local entry = byPlayer[k]
        local signup = entry and entry.item
        local reason = Raids.levelError(e, signup and (signup.bring or signup.char) or name)
        if reason then return reason end
    end
end

--- The lane a player holds now, all of their places folded (nil: none).
local function laneOf(id, player, needSignup)
    local signups, places = partsOf(id)
    local k=ns.Realms.key(player)
    local p = placesByPlayer(places[id])[bare(player)]
    local signup=needSignup and signupsByPlayer(signups[id])[k]
    return p and p.item.lane or nil, signup and signup.item
end

--- Place a player in event id's lineup: lane "c" (Confirmed), "b"
--- (Bench) or "-" (back to signed up). player: any of their characters
--- (the place is the player's, Alts.playerOf). One change. cb(ok, why).
function Raids.setLane(id, player, lane, cb)
    cb = cb or noop

    local ok, why = ready(true)
    if not ok then
        return fail(cb, why)
    end

    if not LANES[lane] then
        return fail(cb, Raids.BAD_LANE)
    end
    if lane == "b" and not Raids.canManageReserve() then
        return fail(cb, "Tylko Opiekun lub Rada moze przydzielac rezerwe.")
    end

    local e = eventOf(id)
    if not e then
        return fail(cb, Raids.NO_EVENT)
    end
    if e.cancelled then
        return fail(cb, Raids.CANCELLED)
    end
    if over(e, ns.now()) then
        return fail(cb, Raids.OVER)
    end

    local m = type(player) == "string" and ns.Store.member(player)
    if not m then
        return fail(cb, Raids.BAD_PLAYER)
    end
    local who = ns.Alts.playerOf(m.name)

    local checkLevel = lane == "c" and Raids.requires60(e)
    local now, signup = laneOf(id, who, lane=="-" or checkLevel)
    local signupT = lane=="-" and signup and signup.t or nil
    if checkLevel then
        local reason = Raids.levelError(e, signup and (signup.bring or signup.char) or m.name)
        if reason then return fail(cb, reason) end
    end
    if lane=="c" then
        local conflict=Raids.otherGroup(e,who)
        if conflict then return fail(cb,conflict) end
    end
    -- Already there (or never placed, and going back to signed up).
    if now == lane and lane ~= "-" then
        cb(true)

        return true
    end

    return ns.Config.put(ns.Config.musterKey(id, who), { lane = lane, at = e.at, reserveResetAt=signupT }, cb)
end

--- Confirm all Coming (withLate: Coming and Late): everyone signed up so
--- who is not on Confirmed or the Bench yet goes to Confirmed while the
--- event has room (those confirmed who said they can't come leave theirs
--- open), the rest remain signed up, in the order they signed up. One change.
--- cb(ok, why).
function Raids.confirmAll(id, withLate, cb)
    cb = cb or noop

    local ok, why = ready(true)
    if not ok then
        return fail(cb, why)
    end

    local ev = Raids.event(id)
    if not ev then
        return fail(cb, Raids.NO_EVENT)
    end
    if ev.cancelled then
        return fail(cb, Raids.CANCELLED)
    end
    if ev.state == "ended" then
        return fail(cb, Raids.OVER)
    end

    local candidates = {}
    for _, s in ipairs(ev.signups.y) do
        candidates[#candidates + 1] = s
    end
    if withLate then
        for _, s in ipairs(ev.signups.l) do
            candidates[#candidates + 1] = s
        end
    end
    table.sort(candidates, bySignupOrder)

    local confirmed = 0
    for _, entry in ipairs(ev.lineup.c) do
        if not entry.cant then
            confirmed = confirmed + 1
        end
    end

    -- The legacy manual bulk-confirm action must respect the combined
    -- capacity of independent active teams, not one team's size.
    local capacity = ns.EventGroups.roster(ev).capacity
    local Config, list = ns.Config, {}
    local other=Raids.otherGroups(ev)
    for _, s in ipairs(candidates) do
        if confirmed >= capacity then break end
        local conflict=Raids.levelError(ev, s.bring or s.char or s.player) or Raids.otherGroup(ev,s.player,other)
        if conflict then return fail(cb,conflict) end
        confirmed = confirmed + 1
        list[#list + 1] = { Config.musterKey(id, s.player), { lane = "c", at = ev.at } }
    end

    if #list == 0 then
        cb(true)

        return true
    end

    return Config.putMany(list, cb)
end

-- Move unassigned signups and legacy unassigned placements to reserve in
-- a single Config transaction. Active group members are never touched.
function Raids.reserveRemaining(id)
    if not Raids.canManageReserve() then return false,"Tylko Opiekun lub Rada moze przydzielac rezerwe." end
    local ok, why = ready(true)
    if not ok then return false, why end
    local ev = Raids.event(id)
    if not ev then return false, Raids.NO_EVENT end
    if ev.cancelled or ev.state == "cancelled" then return false, Raids.CANCELLED end
    if ev.state == "ended" then return false, Raids.OVER end
    if not ns.Config.synced() then return false,"Trwa synchronizacja gildii." end
    local roster = ns.EventGroups.roster(ev)
    local list, changed, seen = {}, {}, {}
    local activeGroups=0
    for _,g in ipairs(roster.groups) do if not g.reserve then activeGroups=activeGroups+1 end end
    if activeGroups==0 then return false,"Brak rozpoznanej grupy rajdowej. Najpierw przywroc lub przypisz grupe w Uklad grup." end
    -- A detached legacy group is ambiguous: protect its members rather
    -- than accidentally moving them. Other tagged events stay independent.
    local protected={}
    for slot=1,10 do
        local g=ns.Config.groupView(slot)
        if g and not ns.EventGroups.parseName(g.name) and not g.name:match(" / Rezerwa$") then
            for name,yes in pairs(g.members or {}) do
                if yes then protected[ns.Realms.key(ns.Alts.playerOf(ns.Store.canonical(name) or name))]=true end
            end
        end
    end
    local function add(p, from)
        local name = ns.Alts.playerOf(ns.Store.canonical(p.player) or p.player)
        local key = ns.Realms.key(name)
        if not key or seen[key] or roster.assigned[key] or roster.reserveKeys[key] or protected[key] or (ev.withdrawnPlayers and ev.withdrawnPlayers[bare(name)]) then return end
        seen[key] = true
        list[#list+1] = {ns.Config.musterKey(id, name), {lane="b", at=ev.at}}
        changed[#changed+1] = {player=name, from=from}
    end
    for _, status in ipairs({"y", "l", "m", "n"}) do
        for _, p in ipairs(ev.signups[status] or {}) do add(p, status == "n" and "Zapis rezerwowy" or "Zapisy") end
    end
    for _, p in ipairs(roster.waiting) do add(p, "Bez przydzialu") end
    if #list == 0 then return true, "Brak pozostalych zapisow do przeniesienia." end
    ok, why = ns.Config.putMany(list)
    if not ok then return false, why end
    for i=math.max(1,#changed-9),#changed do
        local p=changed[i]
        ns.EventGroups.recordMove(id,p.player,p.from,"Rezerwa",false)
    end
    return true, ("Przeniesiono na rezerwe: %d."):format(#changed)
end

-- Explicitly clear only the effective reserve. One batch of group edits
-- (if a physical reserve exists) and one batch of lineup edits.
function Raids.clearReserve(id)
    if not Raids.canManageReserve() then return false,"Tylko Opiekun lub Rada moze zmieniac rezerwe." end
    local ok,why=ready(true); if not ok then return false,why end
    local ev=Raids.event(id)
    if not ev or ev.state=="ended" or ev.state=="cancelled" then return false,"Rajd zamkniety lub niedostepny." end
    if not ns.Store.can(ns.me(),"build") or not ns.Config.synced() then return false,"Brak uprawnien lub trwa synchronizacja." end
    local roster=ns.EventGroups.roster(ev)
    local batch,edits,seen={},{},{}
    for _,p in ipairs(roster.reserve) do
        local key=ns.Realms.key(ns.Alts.playerOf(p.player))
        if not seen[key] then
            seen[key]=true
            edits[#edits+1]={ns.Config.musterKey(id,p.player),{lane="-",at=ev.at,reserveResetAt=p.signup and p.signup.t}}
        end
    end
    for _,g in ipairs(roster.groups) do
        if g.reserve then
            if next(g.group.members or {}) then
                batch[#batch+1]={id=g.id,expected={t=g.group.t,by=g.group.by},def={name=g.group.name,size=g.group.size,visible=g.group.visible,members={}}}
            end
        end
    end
    if #batch==0 and #edits==0 then return true,"Rezerwa jest pusta." end
    ok,why=ns.Config.clearRaidReserve(batch,edits)
    if not ok then return false,why end
    for i=math.max(1,#roster.reserve-9),#roster.reserve do ns.EventGroups.recordMove(id,roster.reserve[i].player,"Rezerwa","Zapisy",false) end
    return true,("Przywrocono do zapisow: %d."):format(#edits)
end

-- Explicit, one-shot cleanup between two events chosen by an officer.
-- The confirmed target wins over a reserve placement in the source.
-- No background work, no automatic matching by title, no signup deletion.
function Raids.removeReserveOverlap(sourceId, targetId)
    if not Raids.canManageReserve() or not ns.Store.can(ns.me(), "build") then
        return false, "Tylko Opiekun lub Rada z uprawnieniami do grup."
    end
    local ok, why = ready(true)
    if not ok then return false, why end
    if not ns.Config.synced() then return false, "Trwa synchronizacja gildii." end
    if sourceId == targetId then return false, "Wybierz dwa rozne rajdy." end
    local source, target = Raids.event(sourceId), Raids.event(targetId)
    if not source or not target or source.state ~= "upcoming" or target.state ~= "upcoming" then
        return false, "Oba rajdy musza byc zaplanowane i jeszcze nierozpoczete."
    end
    for _, id in ipairs({sourceId, targetId}) do
        local f = ns.Config.item(ns.Config.finalKey(id))
        if f and f.final then return false, "Frekwencja rajdu jest juz zatwierdzona." end
    end
    local G, Config = ns.EventGroups, ns.Config
    local a, b = G.roster(source), G.roster(target)
    local function key(name)
        return ns.Realms.key(ns.Alts.playerOf(ns.Store.canonical(name) or name) or name)
    end
    local confirmed, targetGroups, sourceActive = {}, {}, {}
    for _, g in ipairs(b.groups) do
        targetGroups[g.id] = true
        if not g.reserve then
            for _, row in ipairs(b.rows[g.id] or {}) do
                local k = key(row.player)
                if k and not row.cant then confirmed[k] = true end
            end
        end
    end
    for _, g in ipairs(a.groups) do
        if targetGroups[g.id] then return false, "Niejasne powiazanie grup. Najpierw popraw Uklad grup." end
        if not g.reserve then
            for _, row in ipairs(a.rows[g.id] or {}) do
                local k = key(row.player); if k then sourceActive[k] = true end
            end
        end
    end
    local edits, batch, removed, seen = {}, {}, {}, {}
    for _, row in ipairs(a.reserve) do
        local k = key(row.player)
        if k and confirmed[k] and not sourceActive[k] and not seen[k] then
            seen[k] = true
            edits[#edits+1] = {Config.musterKey(sourceId,row.player), {lane="-",at=source.at,reserveResetAt=row.signup and row.signup.t}}
            removed[#removed+1] = row.player
        end
    end
    if #edits == 0 then return true, "Brak wspolnych rezerwowych do usuniecia." end
    local wantedTag = G.parseName(G.reserveName(source))
    for _, g in ipairs(a.groups) do
        if g.reserve then
            local members, changed = {}, false
            for name, yes in pairs(g.group.members or {}) do
                if yes then
                    if seen[key(name)] then changed=true else members[name]=true end
                end
            end
            if changed then
                if not wantedTag or G.parseName(g.group.name) ~= wantedTag then
                    return false, "Stara rezerwa bez pewnego powiazania. Uporzadkuj Uklad grup recznie."
                end
                batch[#batch+1] = {id=g.id,expected={t=g.group.t,by=g.group.by},
                    def={name=g.group.name,size=g.group.size,visible=g.group.visible,members=members}}
            end
        end
    end
    ok, why = Config.clearRaidReserve(batch, edits)
    if not ok then return false, why end
    table.sort(removed)
    for i=math.max(1,#removed-9),#removed do
        G.recordMove(sourceId,removed[i],"Rezerwa","Zapisy (sklad innego rajdu)",false)
    end
    return true, ("Usunieto z rezerwy: %d. Zapisy i drugi sklad zachowane."):format(#removed)
end

--- Whom to invite for event id (Invite.players takes the list): those
--- Confirmed who can come; when nobody is, those signed up Coming or Late.
--- Each { player, bring }, bring the character their signup brings.
function Raids.invitees(id, snapshot, projection)
    local ev = snapshot or Raids.event(id)
    local out = {}
    if not ev then return out end
    local roster = projection or ns.EventGroups.roster(ev)
    for _, g in ipairs(roster.groups) do
        if not g.reserve then
            for _, p in ipairs(roster.rows[g.id] or {}) do
                if not p.cant then out[#out+1] = {player=p.player, bring=p.signup and p.signup.bring} end
            end
        end
    end
    return out
end
