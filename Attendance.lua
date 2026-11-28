--[=[---------------------------------------------------------------------
  Attendance — who came to each raid: recorded from the raid group by
  those with the Raid leader right, derived from what they saw, finalized
  and corrected. Config keeps the shared items (W records, F finals:
  Config.lua's header); TabAttendance shows them.

  RECORDING

  On the client of a character with the Raid leader right (only a right
  holder's record counts: every client checks it). Not gated on this
  session's first compare; only the commits are.

    - A sample is taken at the event's start plus a multiple of five
      minutes, from 15 minutes before the start to its end (at + dur: the
      look that falls in the five seconds after it still takes that
      mark), and once more 30 seconds after the group changes
      (GROUP_ROSTER_UPDATE; one waits at a time). After a /reload, or
      taken up again, a mark already sampled isn't taken twice. Only while
      in a raid group of our own
      (IsInRaid(LE_PARTY_CATEGORY_HOME)), not in a battleground's or the
      dungeon finder's group (IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) nor in
      a battleground or an arena (IsInInstance), and once our own full
      name is known (Store.member(ns.me())).
    - If any raid member's GUID (UnitGUID("raidN")) is withheld (a
      secret value, inside an encounter say), the whole sample is skipped:
      nothing is counted, and it is tried again when combat ends
      (PLAYER_REGEN_ENABLED), when the encounter does (ENCOUNTER_END), or
      at the next look (every five seconds). A guess at who was there would
      mark someone absent. Only members who are connected (UnitIsConnected)
      count as seen, and only those on the roster (by GUID): names never
      decide anything (UnitName gives first names only).
    - One event at a time: of the events in their window (not cancelled),
      the one whose team members, signups (and the characters they bring)
      and lineup overlap the raid group most, with at least 3 of them in it
      or a quarter of the group; else nothing is recorded. A tie keeps the
      event already being recorded, then the earlier, then the lower id.

  THE RECORD

  Kept in SavedVariables (ns.db.cache[guildKey].attendance, by the W key),
  so a /reload carries on where it was; one started on another computer
  carries on from our record in the copy. Minutes are counted from the
  event's start: n samples, cover = { first, last } (our own samples'),
  and per character seen (by name without realm) its first and last
  minute and how often. It is committed as our W:

    - only when no lock is in force (InChatMessagingLockdown() and
      InCombatLockdown() both false: a change sent inside one would wait in
      Comms' queue anyway), and only after this session's first compare;
    - when the set of characters seen grows, or 15 minutes after the last
      commit, and once more when recording ends (the window over, the
      group left, another event taken up);
    - at most one W per key waiting in Comms' queue: a newer commit takes
      the place of one still waiting, or of what is left of one half sent
      (Config.put's replace, Comms' slots);
    - naming at most 80 characters, Config's cap on a record: a raid of
      40 and everyone who swapped in or out of it in an evening (a swap
      makes 41 seen, and every one of them is named). Past 80, the 80
      whose leaving out would cost the most: first those who would be
      marked absent or no answer for it (Confirmed, signed up coming or
      late, a team member who never signed up), then anyone else, the
      Bench last (excused, seen or not); the most often seen first
      within each. Our own record keeps every one.

  WHAT IS DERIVED (the live view, and what finalizing takes)

  Coverage is the union of the recorders' covers; players are those
  signed up coming, tentative or late, those in the lineup (Confirmed or
  Bench), and those seen. A character seen is credited to the player
  whose signup for this event brings it, else to its player
  (Alts.playerOf), else to itself.

    x  excused: on the Bench
    p  present: first seen no later than 15 minutes after coverage began
       (or after the start, if it began before)
    l  late: first seen after that
    e  left early: last seen more than 15 minutes before coverage ended
       (so a raid that clears early, everyone leaving at once, marks
       nobody); it takes the place of p and l
    a  absent: never seen, and Confirmed, or signed up coming or late,
       unless they said they can't come before the start; only when the
       coverage within the raid (0 to dur) is at least half of it
    n  no answer: an event with a team, a member of it (by player) who
       never signed up, was never placed, never seen; counted like absent,
       shown apart; on the same condition

  Never seen and none of those: not listed. No record at all: "Not
  recorded" (recorded false), and nothing is derived but the Bench.

  FINALIZING AND CORRECTIONS

  F holds its own start (set once), title and team, the marks derived
  when it was finalized (final = true), and the corrections (fixes) by
  player. The mark shown is the correction, else the final's mark (or,
  before the final, the live one); Clear takes the correction away. A
  correction before there is an F makes one, not final, with
  corrections only; finalizing keeps every correction. Marks and
  corrections hold player names, folded through Alts.playerOf when they
  are read (two names of one player: the correction first, then the most
  present mark).

  Finalizing by itself, only at the event's end plus 30 minutes, after
  this session's first compare, within 7 days of the start, on a client
  holding a record of its own of at least one sample (and none of ours
  waiting to go): the recorder with the lowest name of those online
  first; the others 5 minutes later, if there is still no final. With no
  record anywhere, a right holder finalizes by hand. By hand, too, only
  once the raid is over: a final is never made by itself again, so one
  made while the raid runs would leave out everyone seen after it.

  API

    Attendance.forEvent(id) -> { id, title, at, dur, team, state, ends,
        recorded, final, corrected, recorders = { { name, n, cover } },
        samples, coverage = { first, last, minutes }, players = { {
        player, mark, auto, fix, first, last, chars, status, lane,
        records (the mark the records give now: a final's auto may be
        older) } } by name, marks = { [player] = mark }, counts,
        seenOnly = { { player,
        first, last, chars } } (seen by a record the final came before:
        no mark) } or nil
    Attendance.mark(id, player, mark | nil, cb)      a correction; nil clears it
    Attendance.markMany(id, { [player] = mark | false }, cb)   several, one change
    Attendance.markConfirmedPresent(id, cb)          "Mark all confirmed present"
    Attendance.addPlayer(id, player, mark, cb)       "Add player…": any roster member
    Attendance.finalize(id, cb)
    Attendance.summary({ days = 30 | 60 | 90, team }) -> per player { player,
        events, totalEvents, p, l, e, a, x, noAnswer, pct }, by pct
        then name; pct = (p + l + e) / (all finalized raids - explicitly excused)
    Attendance.recording() -> { id, event, n, seen } while recording; else
        nil, and the reason when in an event's raid without recording (and
        that event)
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local Attendance = {}
ns.Attendance = Attendance

local TICK            = 5             -- seconds between looks at the raid
local EVERY           = 5 * 60        -- samples fall on the start plus a multiple of this
local BEFORE          = 15 * 60       -- the window opens this long before the start
local AFTER_CHANGE    = 30            -- a sample this long after the group changes
local LOOK_AGAIN      = 30            -- no event matched the group: look again after this
local COMMIT_EVERY    = 15 * 60
local NEAR_START      = 15            -- minutes (present / late)
local NEAR_END        = 15            -- minutes (left early)
local FINALIZE_AFTER  = 30 * 60       -- past the event's end
local FINALIZE_WAIT   = 5 * 60        -- for those who are not the lowest-named recorder
local FINALIZE_WITHIN = 7 * 24 * 60 * 60
local FINALIZE_LOOK   = 30            -- seconds between looks for an event to finalize
local KEEP            = 7 * 24 * 60 * 60   -- a local record, past its event's start
local MIN_OVERLAP     = 3
local MIN_SHARE       = 0.25
local MIN_MINUTE      = -60           -- Config's bounds on a record's minutes
local MAX_MINUTE      = 720
local MAX_SEEN        = 80            -- ...on the characters one names (40 and their swaps)
local MAX_MARKS       = 80

local FIX = { p = true, l = true, e = true, a = true, x = true }
-- Two marks for one player (an alt's and its main's, folded): the most
-- present wins.
local RANK = { p = 1, l = 2, e = 3, x = 4, a = 5, n = 6 }

-- Reasons and refusals: compared as they are (the pill's colour, the
-- tests), translated where they are shown (TabAttendance: L[why]).
Attendance.NO_RIGHT     = ns.Lkey("Not recording: this character has no Raid leader right.")
Attendance.NO_MATCH     = ns.Lkey("Not recording: no raid event matches this group.")
Attendance.NOT_KNOWN    = ns.Lkey("Not recording yet: the guild roster hasn't been read.")
Attendance.HIDDEN       = ns.Lkey("Recording paused: the game is hiding the raid's members for now.")
Attendance.NOT_RECORDED = ns.Lkey("Not recorded")
Attendance.NO_EVENT     = ns.Lkey("That raid isn't in your copy any more.")
Attendance.NOT_STARTED  = ns.Lkey("That raid hasn't started yet.")
Attendance.NOT_OVER     = ns.Lkey("That raid isn't over yet: its attendance is still being recorded.")
Attendance.BAD_MARK     = ns.Lkey("Present, late, left early, absent or excused?")
Attendance.BAD_PLAYER   = ns.Lkey("That isn't a guild member.")
Attendance.TOO_MANY     = ns.Lkey("That raid has 80 corrections already.")

-- This session: the event being recorded, a sample waiting after a group
-- change, one skipped for secret values, when to look again for a match,
-- why we aren't recording (and for which event), and when we last looked
-- for something to finalize.
local state = { id = nil, extraAt = nil, retry = false, lookAt = 0, why = nil, whyEvent = nil, finalizeAt = 0 }

local function noop() end

local function fail(cb, why)
    cb(false, why)

    return false, why
end

local function bare(name)
    return ns.Store.bare(name)
end

local function count(t)
    local n = 0
    for _ in pairs(t or {}) do
        n = n + 1
    end

    return n
end

-- ---------------------------------------------------------------------
-- The local record
-- ---------------------------------------------------------------------

--- Our records in the guild we are in (ns.db.cache[guildKey]
--- .attendance, by W key), or nil outside a guild.
local function records(readOnly)
    local gk = ns.guildKey()
    local cache = ns.db and ns.db.cache
    if not gk or type(cache) ~= "table" then
        return nil
    end

    local entry = cache[gk]
    if type(entry) ~= "table" then
        if readOnly then return nil end
        entry = {}
        cache[gk] = entry
    end
    if type(entry.attendance) ~= "table" then
        if readOnly then return nil end
        entry.attendance = {}
    end

    return entry.attendance
end

--- Our record of event e (by me) and its key: the one saved, else one
--- carried on from our W in the copy (another computer's), else a new one.
local function recordFor(e, me)
    local list = records()
    local key = list and ns.Config.recordKey(e.id, me)
    if not key then
        return nil
    end

    local rec = list[key]
    if type(rec) ~= "table" or rec.id ~= e.id or type(rec.seen) ~= "table" then
        rec = { id = e.id, at = e.at, n = 0, seen = {}, sentN = 0, sentAt = 0 }
        local held = ns.Config.item(key)
        if held and type(held.n) == "number" then
            rec.at, rec.n, rec.sentN = held.at, held.n, held.n
            rec.cover = held.cover and { first = held.cover.first, last = held.cover.last } or nil
            for name, s in pairs(held.seen or {}) do
                rec.seen[name] = { first = s.first, last = s.last, count = s.count }
            end
        end
        list[key] = rec
    end

    return rec, key
end

--- Is a lock in force: combat, or messaging lockdown? A change sent now
--- would only wait in the queue.
local function locked()
    if InCombatLockdown and InCombatLockdown() then
        return true
    end

    return C_ChatInfo ~= nil and C_ChatInfo.InChatMessagingLockdown ~= nil
        and C_ChatInfo.InChatMessagingLockdown() == true
end

--- The characters rec saw, as our W for event e names them: every one,
--- or past MAX_SEEN (Config's cap) the MAX_SEEN whose leaving out would
--- cost the most (see THE RECORD): first those who would be marked absent
--- or no answer for it (Confirmed, signed up coming or late, a team member
--- who never signed up), then anyone else (a present mark lost), and
--- those on the Bench last (excused, seen or not); the most often seen
--- first within each, then by name. Our own record keeps them all.
local function seenToSend(rec, e)
    local list = {}
    for name, s in pairs(rec.seen) do
        list[#list + 1] = { name = name, s = s, stake = 2 }
    end

    if #list > MAX_SEEN then
        local Config, Alts, Store = ns.Config, ns.Alts, ns.Store
        local signups, places = {}, {}
        Config.each("N", function(_, n) signups[#signups + 1] = n end, e.id)
        Config.each("M", function(_, m) places[#places + 1] = m end, e.id)
        local bySignup, byPlace = ns.Raids.foldSignups(signups), ns.Raids.foldPlaces(places)

        -- Whose each character is, as the derivation will say (WHAT IS
        -- DERIVED): the player whose signup brings it, else its player.
        local broughtBy = {}
        for _, s in pairs(bySignup) do
            local n = s.item
            if n.bring and bare(n.bring) ~= bare(n.char) then
                broughtBy[bare(n.bring)] = s.player
            end
        end
        local team = {}
        if e.team then
            for _, m in ipairs(Store.groupMembers(e.team)) do
                team[bare(Alts.playerOf(m.name))] = true
            end
        end

        for _, entry in ipairs(list) do
            local k = bare(broughtBy[entry.name] or Alts.playerOf(Store.canonical(entry.name)))
            local place, s = byPlace[k], bySignup[k]
            local lane, status = place and place.item.lane, s and s.item.status
            if lane == "b" then
                entry.stake = 3
            elseif lane == "c" or status == "y" or status == "l" or (team[k] and not s) then
                entry.stake = 1
            end
        end

        table.sort(list, function(a, b)
            if a.stake ~= b.stake then
                return a.stake < b.stake
            end
            if a.s.count ~= b.s.count then
                return a.s.count > b.s.count
            end

            return a.name < b.name
        end)
    end

    local out = {}
    for i = 1, math.min(#list, MAX_SEEN) do
        local s = list[i].s
        out[list[i].name] = { first = s.first, last = s.last, count = s.count }
    end

    return out
end

--- Does rec want committing now (see THE RECORD)?
local function due(rec, now)
    if rec.done or rec.n < 1 or not rec.cover or (rec.n == (rec.sentN or 0) and not rec.fresh) then
        return false
    end

    return rec.fresh or rec.ended or now - (rec.sentAt or 0) >= COMMIT_EVERY
end

--- Commit rec as our W, if nothing stands in the way. True if put.
local function commit(rec, key, now)
    local Config = ns.Config
    local e = Config.item(Config.eventKey(rec.id))
    -- Deleted, or past the horizon: there is nothing to send it to.
    if not e or e.removed or e.at < now - KEEP then
        rec.done = true

        return false
    end

    if locked() or not Config.compared() then
        return false
    end

    local ok = Config.put(key, {
        at = rec.at, n = rec.n, cover = { first = rec.cover.first, last = rec.cover.last }, seen = seenToSend(rec, e),
    }, nil, { replace = true, urgent = false })

    if ok then
        rec.sentN, rec.sentAt, rec.fresh = rec.n, now, false
        if rec.ended then
            rec.done = true
        end
    end

    return ok
end

--- Recording of the current event ends: committed once more (now, or as
--- soon as the lock lifts).
local function stop(now)
    local id = state.id
    state.id = nil
    if not id then
        return
    end

    local list = records()
    local key = list and ns.Config.recordKey(id, ns.me())
    local rec = key and list[key]
    if type(rec) ~= "table" then
        return
    end

    rec.ended = true
    if rec.n == (rec.sentN or 0) and not rec.fresh then
        rec.done = true
    elseif due(rec, now) then
        commit(rec, key, now)
    end
end

--- Commit every record of ours that wants it, and drop the old ones.
local function flush(now)
    local list = records(true)
    if not list then
        return
    end

    local Config = ns.Config
    for key, rec in pairs(list) do
        if type(rec) ~= "table" or type(rec.at) ~= "number" or rec.at < now - KEEP then
            list[key] = nil
        else
            local _, _, who = Config.keyKind(key)
            -- Ours, by this character: another character's waits for its own session.
            if who == bare(ns.me()) and due(rec, now) then
                commit(rec, key, now)
            end
        end
    end
end

-- ---------------------------------------------------------------------
-- Sampling
-- ---------------------------------------------------------------------

--- In a raid group of our own, not a battleground's or the dungeon
--- finder's, and not in a battleground or an arena?
local function inOwnRaid()
    local home = LE_PARTY_CATEGORY_HOME or 1
    local instance = LE_PARTY_CATEGORY_INSTANCE or 2

    if not (IsInRaid and IsInRaid(home) == true) then
        return false
    end
    if IsInGroup and IsInGroup(instance) == true then
        return false
    end

    local _, kind = (IsInInstance or noop)()
    if ns.usable(kind) and (kind == "pvp" or kind == "arena") then
        return false
    end

    return true
end

--- The raid group as it stands: { names = full names of the roster
--- members connected in it, size }, or nil when any member's GUID (or
--- whether they are connected) is withheld: all or nothing.
local function readRaid()
    local n = GetNumGroupMembers and GetNumGroupMembers(LE_PARTY_CATEGORY_HOME or 1)
    n = ns.usable(n) and tonumber(n) or 0

    local names = {}
    for i = 1, n do
        local unit = "raid" .. i
        local guid = UnitGUID(unit)
        if not ns.usable(guid) then
            return nil
        end

        local connected = true
        if UnitIsConnected then
            connected = UnitIsConnected(unit)
            if connected ~= nil and not ns.usable(connected) then
                return nil
            end
        end

        if connected then
            local m = ns.Store.memberByGUID(guid)
            if m then
                names[#names + 1] = m.name
            end
        end
    end

    return { names = names, size = n }
end

--- The events in their recording window now (not cancelled), as copies.
--- Those near their window are read from the copy at most once a minute
--- (and again as soon as anything changes: ns.onChange drops them), not
--- on every look: Config.each walks the whole copy.
local near = { list = nil, at = 0 }

local function windows(now)
    if not near.list or now - near.at >= 60 or now < near.at then
        local list = {}
        ns.Config.each("E", function(_, e)
            if not e.removed and not e.cancelled and now + 60 >= e.at - BEFORE and now - 60 <= e.at + e.dur * 60 then
                list[#list + 1] = { id = e.id, at = e.at, dur = e.dur, team = e.team, title = e.title }
            end
        end)
        near.list, near.at = list, now
    end

    -- One look past the end, so the last mark (at + dur) is taken
    -- whenever in those five seconds the look falls.
    local out = {}
    for _, e in ipairs(near.list) do
        if now >= e.at - BEFORE and now <= e.at + e.dur * 60 + TICK then
            out[#out + 1] = e
        end
    end

    return out
end

--- Everyone event e concerns, by name without realm, as themselves and as
--- their player: its team's members, those signed up and whom they bring,
--- its lineup.
local function peopleOf(e)
    local set = {}
    local function add(name)
        if type(name) == "string" then
            set[bare(name)] = true
            set[bare(ns.Alts.playerOf(name))] = true
        end
    end

    if e.team then
        for _, m in ipairs(ns.Store.groupMembers(e.team)) do
            add(m.name)
        end
    end

    local Config = ns.Config
    Config.each("N", function(_, n)
        add(n.char)
        add(n.bring)
    end, e.id)
    Config.each("M", function(_, m)
        if m.lane ~= "-" then
            add(ns.Store.canonical(m.player))
        end
    end, e.id)

    return set
end

--- The event the raid group is for (see RECORDING), and its overlap; nil
--- when none overlaps enough.
local function pick(list, raid)
    local best, bestN
    for _, e in ipairs(list) do
        local set = peopleOf(e)
        local n = 0
        for _, name in ipairs(raid.names) do
            if set[bare(name)] or set[bare(ns.Alts.playerOf(name))] then
                n = n + 1
            end
        end

        local better = not best or n > bestN
        if best and n == bestN then
            if (e.id == state.id) ~= (best.id == state.id) then
                better = e.id == state.id
            elseif e.at ~= best.at then
                better = e.at < best.at
            else
                better = e.id < best.id
            end
        end
        if better then
            best, bestN = e, n
        end
    end

    if best and bestN > 0 and (bestN >= MIN_OVERLAP or bestN >= MIN_SHARE * raid.size) then
        return best, bestN
    end

    return nil, bestN
end

--- One sample of the raid group into rec, at now.
local function sample(rec, raid, now)
    local minute = math.floor((now - rec.at) / 60)
    minute = math.max(MIN_MINUTE, math.min(MAX_MINUTE, minute))

    rec.n = rec.n + 1
    if rec.cover then
        rec.cover.first = math.min(rec.cover.first, minute)
        rec.cover.last = math.max(rec.cover.last, minute)
    else
        rec.cover = { first = minute, last = minute }
    end

    for _, name in ipairs(raid.names) do
        local b = bare(name)
        local s = rec.seen[b]
        if s then
            s.first = math.min(s.first, minute)
            s.last = math.max(s.last, minute)
            s.count = s.count + 1
        else
            rec.seen[b] = { first = minute, last = minute, count = 1 }
            rec.fresh = true
        end
    end
end

--- Look at the raid: sample it if one is due, commit what wants it.
--- force: a sample now whatever the schedule (one skipped for secret
--- values, a lock lifted).
local function tick(force)
    if not ns.db or not ns.Config or not ns.Store then
        return
    end

    local Config, Store = ns.Config, ns.Store
    local now = ns.now()
    local ownRaid = inOwnRaid()
    -- Out of raids, retain the ability to send/expire pending records,
    -- but stop scanning the whole local attendance history every 5 s.
    if ownRaid or state.id or not state.idleFlushAt or now >= state.idleFlushAt then
        flush(now)
        state.idleFlushAt = now + 60
    end

    if not (IsInGuild() and ns.guildKey()) then
        stop(now)
        state.why, state.whyEvent = nil, nil

        return
    end

    -- Out of a raid group of our own (most of the time): nothing to look
    -- at, and the copy isn't read.
    if not ownRaid then
        stop(now)
        state.retry, state.extraAt = false, nil
        state.why, state.whyEvent = nil, nil

        return
    end

    local list = windows(now)
    if #list == 0 then
        stop(now)
        state.why, state.whyEvent = nil, nil

        return
    end

    local me = ns.me()
    if not Store.member(me) then
        state.why, state.whyEvent = Attendance.NOT_KNOWN, nil

        return
    end

    -- Is a sample due: the current event's next five-minute mark, a group
    -- change, a retry, or (recording nothing) a look for a match?
    local current
    for _, e in ipairs(list) do
        if e.id == state.id then
            current = e
        end
    end
    local forced = force or state.retry or (state.extraAt ~= nil and GetTime() >= state.extraAt)
    local wanted = forced
    if not wanted then
        if current then
            local rec = recordFor(current, me)
            local slot = math.floor((now - current.at) / EVERY)
            wanted = rec ~= nil and (rec.slot == nil or slot > rec.slot)
        else
            wanted = GetTime() >= state.lookAt
        end
    end
    if not wanted then
        return
    end

    local raid = readRaid()
    if not raid then
        state.retry = true
        state.why, state.whyEvent = Attendance.HIDDEN, current

        return
    end
    state.retry, state.extraAt = false, nil

    local e = pick(list, raid)
    if not e then
        stop(now)
        state.lookAt = GetTime() + LOOK_AGAIN
        state.why, state.whyEvent = Attendance.NO_MATCH, nil

        return
    end

    if not Store.can(me, "raids") then
        stop(now)
        state.lookAt = GetTime() + LOOK_AGAIN
        state.why, state.whyEvent = Attendance.NO_RIGHT, e

        return
    end

    if state.id and state.id ~= e.id then
        stop(now)
    end

    local rec, key = recordFor(e, me)
    if not rec then
        return
    end
    rec.ended, rec.done = false, false
    state.id = e.id
    state.why, state.whyEvent = nil, nil

    -- Taken up again (a /reload, the group rejoined) within a five-minute
    -- slot already sampled: the next mark is soon enough, unless the
    -- group changed or a sample was skipped.
    local slot = math.floor((now - e.at) / EVERY)
    if forced or rec.slot == nil or slot > rec.slot then
        sample(rec, raid, now)
        rec.slot = math.max(rec.slot or slot, slot)
    end

    if due(rec, now) then
        commit(rec, key, now)
    end
end

-- ---------------------------------------------------------------------
-- Deriving
-- ---------------------------------------------------------------------

--- Everything held of one event, or of all (id nil): signups, lineup
--- places and records of at least one sample, by event id. Config's
--- items: read, never changed. A record of samples always says what
--- they covered (Config refuses one that doesn't); one that somehow
--- doesn't is left out, rather than leave the coverage unknown.
local function partsOf(id)
    local Config = ns.Config
    local signups, places, recs = {}, {}, {}
    local function into(t, which, item)
        local list = t[which]
        if not list then
            list = {}
            t[which] = list
        end
        list[#list + 1] = item
    end

    Config.each("N", function(_, n, which) into(signups, which, n) end, id)
    Config.each("M", function(_, m, which) into(places, which, m) end, id)
    Config.each("W", function(_, w, which)
        if w.n >= 1 and w.cover then
            into(recs, which, w)
        end
    end, id)

    return signups, places, recs
end

--- What the records of event e say (see WHAT IS DERIVED): { marks =
--- { [player without realm] = mark }, rows = { [same] = { player, mark,
--- first, last, chars, status, lane } }, recorders, samples, coverage,
--- recorded }.
local function derive(e, signups, places, recs)
    local Alts, Store = ns.Alts, ns.Store
    local at = e.at

    -- Coverage, and every character seen, in minutes from e's start (a
    -- record made for another start is moved to this one).
    local recorders, samples, spans = {}, 0, {}
    local coverFirst, coverLast
    local seen = {}
    for _, w in ipairs(recs or {}) do
        local shift = math.floor((w.at - at) / 60 + 0.5)
        samples = samples + w.n
        local cover = w.cover and { first = w.cover.first + shift, last = w.cover.last + shift } or nil
        recorders[#recorders + 1] = { name = w.recorder, n = w.n, cover = cover }
        if cover then
            spans[#spans + 1] = cover
            coverFirst = math.min(coverFirst or cover.first, cover.first)
            coverLast = math.max(coverLast or cover.last, cover.last)
        end
        for name, s in pairs(w.seen or {}) do
            local cur = seen[name]
            local first, last = s.first + shift, s.last + shift
            if cur then
                cur.first, cur.last = math.min(cur.first, first), math.max(cur.last, last)
            else
                seen[name] = { first = first, last = last }
            end
        end
    end
    table.sort(recorders, function(a, b) return bare(a.name) < bare(b.name) end)

    -- How much of the raid itself (0 to dur) the covers span together.
    table.sort(spans, function(a, b) return a.first < b.first end)
    local covered, from, to = 0, nil, nil
    for _, s in ipairs(spans) do
        local first, last = math.max(0, s.first), math.min(e.dur, s.last)
        if first <= last then
            if from and first <= to then
                to = math.max(to, last)
            else
                if from then
                    covered = covered + (to - from)
                end
                from, to = first, last
            end
        end
    end
    if from then
        covered = covered + (to - from)
    end
    local enough = covered * 2 >= e.dur

    local bySignup = ns.Raids.foldSignups(signups)
    local byPlace = ns.Raids.foldPlaces(places)

    -- The character a signup brings is that player's.
    local broughtBy = {}
    for _, s in pairs(bySignup) do
        local n = s.item
        if n.bring and bare(n.bring) ~= bare(n.char) then
            broughtBy[bare(n.bring)] = s.player
        end
    end

    local seenBy = {}
    for name, s in pairs(seen) do
        local full = Store.canonical(name)
        local player = broughtBy[name] or Alts.playerOf(full)
        local k = bare(player)
        local p = seenBy[k]
        if p then
            p.first, p.last = math.min(p.first, s.first), math.max(p.last, s.last)
            p.chars[#p.chars + 1] = full
        else
            seenBy[k] = { player = player, first = s.first, last = s.last, chars = { full } }
        end
    end

    local players = {}
    for k, s in pairs(bySignup) do
        if s.item.status ~= "n" then
            players[k] = s.player
        end
    end
    for k, p in pairs(byPlace) do
        if p.item.lane == "c" or p.item.lane == "b" then
            players[k] = p.player
        end
    end
    for k, p in pairs(seenBy) do
        players[k] = p.player
    end
    -- Include members manually assigned in the Planner, even if they
    -- never used raid signups. The special reserve is excused, not absent.
    local eventGroups = ns.EventGroups and ns.EventGroups.players(e) or {}
    for k, p in pairs(eventGroups) do
        players[k] = p.player
    end

    local marks, rows = {}, {}
    for k, player in pairs(players) do
        local place, s, saw = byPlace[k], bySignup[k], seenBy[k]
        local lane = place and place.item.lane or nil
        local status = s and s.item.status or nil
        local mark
        if (eventGroups[k] and eventGroups[k].reserve) or lane == "b" then
            mark = "x"
        elseif saw then
            if saw.last < coverLast - NEAR_END then
                mark = "e"
            elseif saw.first <= math.max(0, coverFirst) + NEAR_START then
                mark = "p"
            else
                mark = "l"
            end
        elseif enough and (eventGroups[k] or lane == "c" or status == "y" or status == "l")
            and not (status == "n" and s.item.t < at) then
            mark = "a"
        end

        if mark then
            marks[k] = mark
        end
        if mark or eventGroups[k] then
            rows[k] = {
                player = player, mark = mark, first = saw and saw.first, last = saw and saw.last,
                chars = saw and saw.chars or {}, status = status, lane = lane,
                group = eventGroups[k] and eventGroups[k].group,
            }
        end
    end

    -- A team's members who never answered, never came.
    if e.team and enough then
        for _, m in ipairs(Store.groupMembers(e.team)) do
            local player = Alts.playerOf(m.name)
            local k = bare(player)
            if not players[k] and not bySignup[k] and not marks[k] then
                marks[k] = "n"
                rows[k] = { player = player, mark = "n", chars = {} }
            end
        end
    end

    return {
        marks = marks, rows = rows, recorders = recorders, samples = samples, recorded = #recorders > 0,
        coverage = coverFirst and { first = coverFirst, last = coverLast, minutes = covered } or nil,
    }
end

--- A final's marks or corrections ({ [name without realm] = mark }) by
--- player, as the links stand now: player without realm -> { player,
--- mark, names = { stored name, ... } }. Two names of one player: the
--- most present mark.
local function fold(map)
    local out = {}
    for name, mark in pairs(map or {}) do
        local player = ns.Alts.playerOf(ns.Store.canonical(name))
        local k = bare(player)
        local cur = out[k]
        if not cur then
            out[k] = { player = player, mark = mark, names = { name } }
        else
            cur.names[#cur.names + 1] = name
            if (RANK[mark] or 9) < (RANK[cur.mark] or 9) then
                cur.mark = mark
            end
        end
    end

    return out
end

local function eventItem(id)
    local Config = ns.Config
    local e = Config.item(Config.eventKey(id))

    return (e and not e.removed) and e or nil
end

--- The view of one event (Attendance.forEvent's), from its parts.
local function viewOf(id, e, f, signups, places, recs, now)
    local d = e and derive(e, signups, places, recs)
        or { marks = {}, rows = {}, recorders = {}, samples = 0, recorded = false }

    local auto = fold((f and f.final) and f.marks or d.marks)
    local fixes = fold(f and f.fixes or {})

    local out = {
        id = id, title = (e and e.title) or (f and f.title) or "", at = (e and e.at) or (f and f.at),
        dur = e and e.dur or nil, team = (f and f.final and f.team) or (e and e.team) or (f and f.team),
        state = (f and f.final) and "ended" or (e and ns.Raids.stateOf(e, now) or "ended"), recorded = d.recorded, final = f ~= nil and f.final,
        corrected = f ~= nil, recorders = d.recorders, samples = d.samples, coverage = d.coverage,
        players = {}, marks = {}, counts = { p = 0, l = 0, e = 0, a = 0, x = 0, n = 0 },
    }
    out.ends = e and (e.at + e.dur * 60) or out.at

    local keys = {}
    for k in pairs(auto) do
        keys[k] = true
    end
    for k in pairs(fixes) do
        keys[k] = true
    end

    for k in pairs(keys) do
        local a, fx = auto[k], fixes[k]
        local mark = (fx and fx.mark) or (a and a.mark)
        local row = d.rows[k] or {}
        local entry = {
            player = (fx and fx.player) or (a and a.player) or row.player, mark = mark,
            auto = a and a.mark or nil, fix = fx and fx.mark or nil,
            first = row.first, last = row.last, chars = row.chars or {}, status = row.status, lane = row.lane,
            group = row.group, records = d.marks[k],
        }
        out.players[#out.players + 1] = entry
        out.marks[entry.player] = mark
        out.counts[mark] = (out.counts[mark] or 0) + 1
    end
    table.sort(out.players, function(x, y) return x.player < y.player end)

    -- Seen by the records, but not in the final (a record that came after
    -- it): apart, with no mark, so the tab can say so; nothing counts
    -- them until the raid is finalized again.
    out.seenOnly = {}
    -- A newly planned raid may have only Planner participants. Do not
    -- invent a presence mark before it has actually been approved.
    local indexed = {}
    for _,v in ipairs(out.players) do indexed[bare(v.player)] = true end
    for key, row in pairs(d.rows or {}) do
        if not indexed[key] and row.group then
            out.players[#out.players+1] = { player=row.player, chars=row.chars or {},
                mark=nil, group=row.group, status=row.status, lane=row.lane }
        end
    end
    table.sort(out.players,function(a,b) return a.player < b.player end)
    if f and f.final then
        for k, row in pairs(d.rows) do
            if not keys[k] and row.first then
                out.seenOnly[#out.seenOnly + 1] = { player = row.player, first = row.first, last = row.last,
                    chars = row.chars or {} }
            end
        end
        table.sort(out.seenOnly, function(x, y) return x.player < y.player end)
    end

    return out
end

--- One event's attendance (see API), or nil when neither the event nor
--- its final is held.
function Attendance.forEvent(id)
    local Config = ns.Config
    if type(id) ~= "string" or not Config.eventKey(id) then
        return nil
    end

    local e = eventItem(id)
    local f = Config.item(Config.finalKey(id))
    if not e and not f then
        return nil
    end

    local signups, places, recs = partsOf(id)

    return viewOf(id, e, f, signups[id], places[id], recs[id], ns.now())
end

--- Every player's attendance over the last days (30, 60 or 90; 30 when
--- nil), of every event of one team, or of all (opts.team nil): see API.
function Attendance.summary(opts)
    opts = type(opts) == "table" and opts or {}
    local Config = ns.Config
    local days = tonumber(opts.days) or 30
    local team = tonumber(opts.team)
    local now = ns.now()
    local from = now - days * 24 * 60 * 60

    local events, finals = {}, {}
    Config.each("F", function(_, f, id)
        finals[id] = f
    end)
    Config.each("E", function(_, e)
        if not e.removed and not e.cancelled and e.at >= from
            and ((finals[e.id] and finals[e.id].final) or e.at + e.dur * 60 <= now) then
            events[e.id] = e
        end
    end)

    local signups, places, recs = partsOf(nil)
    local byPlayer = {}
    local totalFinalized = 0 -- guild-wide (or selected team), never per player

    local ids = {}
    for id in pairs(events) do
        ids[#ids + 1] = id
    end
    for id, f in pairs(finals) do
        if not events[id] and not eventItem(id) and f.at >= from and f.at <= now then
            ids[#ids + 1] = id
        end
    end

    for _, id in ipairs(ids) do
        local e, f = events[id], finals[id]
        local view = viewOf(id, e, f, signups[id], places[id], recs[id], now)
        -- Do not count any draft observations in guild attendance totals.
        -- An authorised raid leader must explicitly finalise the event.
        if view.final and (team == nil or view.team == team) then
            totalFinalized = totalFinalized + 1
            for _, p in ipairs(view.players) do
                -- Planner-only entries may be present without an approved
                -- mark; never count them as participation or index nil.
                local m = p.mark
                if m == "p" or m == "l" or m == "e" or m == "a" or m == "x" or m == "n" then
                    local k = bare(p.player)
                    local s = byPlayer[k]
                    if not s then
                        s = { player = p.player, events = 0, p = 0, l = 0, e = 0, a = 0, x = 0, noAnswer = 0 }
                        byPlayer[k] = s
                    end
                    s.events = s.events + 1
                    if m == "n" then
                        s.noAnswer = s.noAnswer + 1
                    else
                        s[m] = s[m] + 1
                    end
                end
            end
        end
    end

    local out = {}
    for _, s in pairs(byPlayer) do
        -- Everyone is measured against the same set of finalized raids.
        -- Example: two guild raids, present at both = 100%; one = 50%.
        -- Explicitly excused raids remain outside a player's denominator.
        local counted = totalFinalized - s.x
        s.totalEvents = totalFinalized
        s.pct = counted > 0 and (s.p + s.l + s.e) / counted or nil
        out[#out + 1] = s
    end
    table.sort(out, function(a, b)
        local x, y = a.pct or -1, b.pct or -1
        if x ~= y then
            return x > y
        end

        return a.player < b.player
    end)

    return out
end

--- While recording: { id, event (a copy), n, seen }. Else nil, and the
--- reason when in an event's raid without recording (and that event).
function Attendance.recording()
    if state.id then
        local list = records()
        local key = list and ns.Config.recordKey(state.id, ns.me())
        local rec = key and list[key]
        if type(rec) == "table" then
            return { id = state.id, event = eventItem(state.id), n = rec.n, seen = count(rec.seen) }
        end
    end

    return nil, state.why, state.whyEvent and eventItem(state.whyEvent.id) or nil
end

-- ---------------------------------------------------------------------
-- Corrections and finalizing
-- ---------------------------------------------------------------------

local function ready()
    local Config, Store = ns.Config, ns.Store
    if not IsInGuild() then
        return false, ns.Raids.NOT_IN_GUILD
    end
    if not Config.compared() then
        return false, ns.Raids.NOT_READY
    end

    local me = ns.me()
    if not Store.member(me) then
        return false, ns.Raids.NOT_ON_ROSTER
    end
    if not Store.can(me, "raids") then
        return false, ns.Raids.NOT_RAIDS
    end

    return true
end

--- Put event id's F: with opts.final, finalized (marks opts.marks, and
--- the event's title and team as they are now); with opts.change, the
--- corrections changed (change(fixes) edits a copy). Every correction is
--- kept; the start is the final's own once there is one (Config.put).
local function putFinal(id, opts, cb)
    local Config = ns.Config
    local e = eventItem(id)
    local f = Config.item(Config.finalKey(id))
    if not e and not f then
        return fail(cb, Attendance.NO_EVENT)
    end

    local fixes = {}
    for name, mark in pairs(f and f.fixes or {}) do
        fixes[name] = mark
    end
    if opts.change then
        opts.change(fixes)
    end
    if count(fixes) > MAX_MARKS then
        return fail(cb, Attendance.TOO_MANY)
    end

    local item = {
        at = f and f.at or e.at,
        title = (f and not opts.final and f.title) or (e and e.title) or (f and f.title) or "",
        team = nil,
        final = (opts.final or (f and f.final)) and true or false,
        marks = opts.marks or (f and f.marks) or {},
        fixes = fixes,
    }
    if f and not opts.final then
        item.team = f.team
    elseif e then
        item.team = e.team
    else
        item.team = f.team
    end

    -- Nothing held, nothing to clear: nothing to send.
    if not f and not opts.final and count(fixes) == 0 then
        cb(true)

        return true
    end

    return Config.put(Config.finalKey(id), item, cb)
end

--- Corrections for several players of event id, in one change: marks =
--- { [player] = "p" | "l" | "e" | "a" | "x" | false (clear) }. A player is
--- any of their characters (folded as the links stand). cb(ok, why).
function Attendance.markMany(id, marks, cb)
    cb = cb or noop

    local ok, why = ready()
    if not ok then
        return fail(cb, why)
    end
    if type(id) ~= "string" or type(marks) ~= "table" then
        return fail(cb, Attendance.NO_EVENT)
    end

    local wanted = {}
    for player, mark in pairs(marks) do
        if type(player) ~= "string" or (mark ~= false and not FIX[mark]) then
            return fail(cb, Attendance.BAD_MARK)
        end
        wanted[bare(ns.Alts.playerOf(ns.Store.canonical(player)))] = mark
    end

    return putFinal(id, {
        change = function(fixes)
            -- Every stored name of a player goes (an alt's, before the link
            -- settled); the correction is kept under the player.
            for name in pairs(fixes) do
                local k = bare(ns.Alts.playerOf(ns.Store.canonical(name)))
                if wanted[k] ~= nil then
                    fixes[name] = nil
                end
            end
            for k, mark in pairs(wanted) do
                if mark then
                    fixes[k] = mark
                end
            end
        end,
    }, cb)
end

--- One correction (mark nil: Clear correction). cb(ok, why).
function Attendance.mark(id, player, mark, cb)
    if type(player) ~= "string" then
        cb = cb or noop

        return fail(cb, Attendance.BAD_PLAYER)
    end

    -- false, not nil, in the map: Clear.
    local value = mark
    if value == nil then
        value = false
    end

    return Attendance.markMany(id, { [player] = value }, cb)
end

--- "Add player…": a roster member the records missed, with a mark
--- (present when nil). cb(ok, why).
function Attendance.addPlayer(id, player, mark, cb)
    cb = cb or noop

    local m = type(player) == "string" and ns.Store.member(player)
    if not m then
        return fail(cb, Attendance.BAD_PLAYER)
    end

    return Attendance.mark(id, m.name, mark or "p", cb)
end

--- "Mark all confirmed present": everyone on Confirmed who can come, one
--- change. cb(ok, why).
-- Explicit mass approval. Includes confirmed, current raid groups and
-- signed players coming/late, never reserve/bench or declined players.
-- Every mark is a correction: it only counts in statistics after finalizing.
function Attendance.markAllPresent(id, cb)
    cb = cb or noop
    local ev = ns.Raids.event(id)
    if not ev then return fail(cb, Attendance.NO_EVENT) end
    local marks, excluded = {}, {}
    for _,entry in ipairs(ev.lineup.b or {}) do
        excluded[bare(ns.Alts.playerOf(entry.player))] = true
    end
    local groups = ns.EventGroups and ns.EventGroups.players(ev) or {}
    local assignedGroups = ns.EventGroups and ns.EventGroups.forEvent(ev) or {}
    if #assignedGroups > 0 then
        -- With linked Planner groups, that exact roster is the source
        -- of the mass-confirmation list, not older signups/bench places.
        for _,player in pairs(groups) do
            if not player.reserve then marks[player.player] = "p" end
        end
    else
        for _,entry in ipairs(ev.lineup.c or {}) do
            if not entry.cant then marks[entry.player] = "p" end
        end
        for _,status in ipairs({ "y", "l" }) do
            for _,entry in ipairs(ev.signups[status] or {}) do
                marks[entry.player] = "p"
            end
        end
        for _,entry in ipairs(ev.lineup.b or {}) do
            excluded[bare(ns.Alts.playerOf(entry.player))] = true
        end
        for name in pairs(marks) do
            if excluded[bare(ns.Alts.playerOf(name))] then marks[name] = nil end
        end
    end
    if not next(marks) then return fail(cb,"Brak uczestnikow do potwierdzenia.") end
    return Attendance.markMany(id, marks, cb)
end

function Attendance.markConfirmedPresent(id, cb)
    cb = cb or noop

    local ev = ns.Raids.event(id)
    if not ev then
        return fail(cb, Attendance.NO_EVENT)
    end

    local marks = {}
    for _, entry in ipairs(ev.lineup.c) do
        if not entry.cant then
            marks[entry.player] = "p"
        end
    end

    return Attendance.markMany(id, marks, cb)
end

--- Finalize event id: the marks derived now become its final's, every
--- correction kept. Once the raid is over: a final made while it runs
--- would leave out everyone its records see after, and it is never made
--- by itself again (a final, once there, is final). cb(ok, why).
function Attendance.finalize(id, cb, force)
    cb = cb or noop

    local ok, why = ready()
    if not ok then
        return fail(cb, why)
    end

    local e = eventItem(id)
    if not e then
        return fail(cb, Attendance.NO_EVENT)
    end
    local now = ns.now()
    if now < e.at and (not force or not ns.Store.isGM(ns.me())) then
        return fail(cb, Attendance.NOT_STARTED)
    end
    if now < e.at + e.dur * 60 then
        -- Forced early finalization is a GM-only action. Other raid
        -- leaders may still collect/correct attendance but not lock it.
        if not force then return fail(cb, Attendance.NOT_OVER) end
        if not ns.Store.isGM(ns.me()) then return fail(cb, "Tylko Opiekun GM moze wymusic zatwierdzenie.") end
    end

    local signups, places, recs = partsOf(id)
    local d = derive(e, signups[id], places[id], recs[id])

    return putFinal(id, { final = true, marks = d.marks }, function(saved, reason)
        if saved and ns.EventGroups and ns.EventGroups.cleanupFinalized then
            ns.EventGroups.cleanupFinalized()
        end
        cb(saved, reason)
    end)
end

-- When to look again for something to finalize; and whether anything has
-- changed since the last look (ns.onChange), which makes it look now.
local finalizing = { dirty = true, next = 0 }

--- On a recorder's client: finalize what is due (see FINALIZING). The
--- copy is read only when something changed, or a time worked out at the
--- last look has come.
local function autoFinalize(now)
    local Config, Store = ns.Config, ns.Store
    if not Config.compared() then
        return
    end

    local me = ns.me()
    if not (Store.member(me) and Store.can(me, "raids")) then
        return
    end

    if not finalizing.dirty and now < finalizing.next then
        return
    end
    finalizing.dirty, finalizing.next = false, math.huge
    local function later(t)
        finalizing.next = math.min(finalizing.next, t)
    end

    local mine, ids = bare(me), {}
    Config.each("W", function(_, w, id, who)
        if who == mine and w.n >= 1 then
            ids[#ids + 1] = id
        end
    end)

    local list = records() or {}
    for _, id in ipairs(ids) do
        local e = eventItem(id)
        local f = Config.item(Config.finalKey(id))
        local rec = list[Config.recordKey(id, me)]
        local waiting = type(rec) == "table" and not rec.done and rec.n > (rec.sentN or 0)
        local at = e and (e.at + e.dur * 60 + FINALIZE_AFTER)
        if e and not e.cancelled and not (f and f.final) and now <= e.at + FINALIZE_WITHIN then
            if now < at then
                later(at)
            elseif waiting then
                -- Ours still has samples to send: once it has gone.
                later(now + FINALIZE_LOOK)
            else
                -- The lowest-named recorder online goes first.
                local lowest
                Config.each("W", function(_, w)
                    local m = Store.member(w.recorder)
                    local online = bare(w.recorder) == mine or (m ~= nil and m.online)
                    if w.n >= 1 and online and (not lowest or bare(w.recorder) < lowest) then
                        lowest = bare(w.recorder)
                    end
                end, id)

                if lowest == mine or now >= at + FINALIZE_WAIT then
                    Attendance.finalize(id)
                else
                    later(at + FINALIZE_WAIT)
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------

-- 1.9.11: one adaptive clock rather than a permanently active 5s ticker.
-- Raid roster events wake it immediately; reminders and Config sync live
-- in their own modules and are not paused by this attendance optimization.
local clockGeneration, clockDue = 0, nil
local function scheduleAttendance(delay)
    local due = GetTime() + delay
    if clockDue and clockDue <= due then return end
    clockGeneration = clockGeneration + 1
    local generation = clockGeneration
    clockDue = due
    C_Timer.After(delay, function()
        if generation ~= clockGeneration then return end
        clockDue = nil
        local start = ns.Performance.begin()
        tick(false)
        ns.Performance.finish("Attendance", start)
        scheduleAttendance((inOwnRaid() or state.id or state.retry) and TICK or 60)
    end)
end
scheduleAttendance(TICK)

-- Do not invalidate the raid windows on unrelated peer/stats refreshes.
ns.onChange(function()
    if ns.notifiedLightOnly and ns.notifiedLightOnly() then return end
    near.list = nil
    finalizing.dirty = true
    if inOwnRaid() then scheduleAttendance(0.5) end
end)

-- A raid group can form after a long idle: wake at once, then continue
-- with the original 5s sampling resolution. Never turn this on for BGs.
ns.onIfExists("GROUP_ROSTER_UPDATE", function()
    if inOwnRaid() and not state.extraAt then
        state.extraAt = GetTime() + AFTER_CHANGE
    end
    scheduleAttendance(0.3)
end)
ns.onIfExists("PLAYER_ENTERING_WORLD", function() scheduleAttendance(1) end)
ns.onIfExists("ZONE_CHANGED_NEW_AREA", function()
    if inOwnRaid() or state.id then scheduleAttendance(1) end
end)

-- Wake when a raid lock lifts; omitted if completely idle.
local function unlocked()
    if inOwnRaid() or state.id or state.retry then
        local start = ns.Performance.begin()
        tick(state.retry)
        ns.Performance.finish("Attendance", start)
        scheduleAttendance(TICK)
    end
end
ns.onIfExists("PLAYER_REGEN_ENABLED", unlocked)
ns.onIfExists("ENCOUNTER_END", unlocked)

-- Tests drive these by hand.
Attendance.tick = tick
