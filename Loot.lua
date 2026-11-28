--[=[---------------------------------------------------------------------
  Loot — the raid's loot history (design/2.0.1.md §1): recording by the
  master looter inside the instance, Raid leaders' edits, the audit log,
  the views by raid, player and item, and the export. TabLoot shows it.
  ForeverGuild 2.0.1.

  THE DATA

  Config's shared copy (FOR THE 2.0.1 MODULES in Config.lua's header):
  loot sessions (D, the master looter's own), loot edits (U, any Raid
  leader's), audit entries (Z, each its author's, written once) and the
  guild's loot threshold (Q). Keys from Config.lootId, lootKey,
  lootEditKey, auditKey and thresholdKey; fresh ones from
  Config.newLootSession, newDropRef and newAuditKey; read through
  Config.item and Config.each; written through Config.put and putMany.

  A session's bosses are its sources, in the order they first gave a
  drop. The FIRST is always the instance's own name ("Onyxia's Lair"):
  the source of trash and of a kill the client gave no encounter for, and
  the one place every client can read which raid the session was in.
  A drop names its source by place in that list (0: unknown).

  RECORDING (only the raid's master looter, inside the raid instance)

  This client records when ALL of these hold, and Loot.status() says
  which doesn't, for the Loot History screen:

    - it is in a raid instance (IsInInstance, "raid");
    - the loot method is Master looter (C_PartyInfo.GetLootMethod; the
      old global GetLootMethod where the client still has it) and the
      master looter is this character (the raid index it names, by GUID);
    - this character holds Raid leader (Store.can "raids"), as every
      client checks on receipt. The master looter always should.

  With any other method, or a master looter without the right, nothing
  is recorded. A different master looter records for the raid.

  The session. Opened when those hold, closed when the character is no
  longer in that instance. A wipe and the run back inside 30 minutes
  take the session up again; so does a /reload or a relog (the local
  record is kept in SavedVariables, and failing that our own open
  session in the shared copy), unless the session is over twelve hours
  old: that is another raid's (a relog the next week, inside the same
  instance), closed, and a new one opened. The local record is what is worked on
  (drops, who they went to, what is waiting to be sent); it goes to the
  shared copy as the session's D item, in full, whenever it changed: not
  inside an encounter or in combat (messaging lockdown holds addon
  messages), not before this session's first compare, at most every 20
  seconds, and at once when the session closes. A session with no drop
  is never sent. Past 150 drops (Config's cap) the session is closed and
  a new one carries on.

  The drops. Every corpse loot window opened (LOOT_OPENED, not one from
  a container): each item slot at or above the guild's threshold
  (Config.lootThreshold, Rare unset) is recorded once as a drop,
  Undistributed ("-"), with its source: the boss of the last successful
  ENCOUNTER_END within 20 minutes in this instance, else the instance.
  A corpse opened again gives no second drop (its GUID, the item and
  its place among that corpse's like items name a slot). Every game
  value goes through ns.usable first.

  Who got it:

    Assigned ("a")   the master-loot assignment is hooked: GiveMasterLoot
                     (slot, candidate index) is observed (hooksecurefunc;
                     the addon never calls it), and once LOOT_SLOT_CLEARED
                     for that slot comes within a few seconds the drop is
                     the candidate's. Until then it is pending, and a
                     refused assignment (full bags, too far) simply never
                     clears.
    Traded ("t")     the master looter loots an item to themselves
                     (assigned to themselves, or a slot cleared without
                     an assignment), which does NOT make it theirs: it is
                     held and stays Undistributed. A trade that then
                     completes inside the instance with that item on our
                     side makes the trade partner its recipient. The
                     trade is read as the client gives it: the partner is
                     the unit "npc" at TRADE_SHOW (by GUID against the
                     roster, else its name), our side is snapshotted
                     whenever it changes, and the trade counts at
                     UI_INFO_MESSAGE with ERR_TRADE_COMPLETE (TRADE_CLOSED
                     comes first). The oldest held drop of that item goes
                     first.
    anything else    stays Undistributed. Every drop is always listed.

  Leaving. The group breaking up while undistributed drops remain (the
  group gone, or down to 60% of its largest of five or more) warns the
  master looter, and so does leaving the instance with some left. After
  leaving, nothing more is recorded. A held, undistributed drop that is
  then traded is NOT counted as distributed (guild rule: no trades after
  leaving the instance): the audit log gets a "Traded after leaving the
  instance" entry (Z with the flag l, the partner in its reason), the
  drop stays Undistributed until a Raid leader decides. Closed sessions
  are watched for this for four hours.

  EDITING (Raid leaders)

  A Raid leader's edit is a U item (any Raid leader's, newest wins) that
  restates the whole drop, and an audit entry Z written with it in one
  change: who (the entry's author), when (its key's moment), what (the
  drop before and after), and an optional reason. The shown state of a
  drop is the newest edit, else the raw record. A drop a Raid leader
  adds (a missed one) has a ref of its own ("<stamp>.<hhhh>") and no raw
  record. Delete is an edit to "x": the entry stays, hidden, with its
  audit trail. States: - Undistributed, a Assigned, t Traded, g Given
  (a Raid leader's choice), d Disenchanted, b Banked, r Rotted,
  x Deleted.

  API (all on ns.Loot)

  Recording
    Loot.status() -> { state, text, name, instance, session, waiting }
        state: "noguild" | "idle" (not in a raid instance) | "unknown"
        (our own name isn't known yet) | "nomaster" (another loot method)
        | "other" (name: the master looter, when known) | "noright" |
        "recording". text: why, for the screen. waiting: recording, but
        the guild hasn't answered yet, so nothing is sent.
    Loot.current() -> { sid, instance, instanceName, drops, undistributed,
        sent } for the open session, or nil.
    Loot.tick(), Loot.flush(force): the clock's look; send what changed.
    Loot.undistributed() -> how many drops of the open session.
  Reading (the shared copy; cached until it changes, Loot.forget())
    Loot.sessions() -> newest first { sid, created, looter, instance,
        event, eventTitle, title, instanceName, closed, bosses, drops =
        { drop }, byRef, counts = { total, distributed, undistributed,
        other, flagged } }
        drop = { sid, ref, index, item, boss, bossName, state, to (bare),
        base = { item, boss, state, to } or nil, added, edited, editor,
        editedAt, audits = { audit }, flagged, deleted }
        audit = { key, sid, ref, at, author, before, after, flag,
        reason, t, item }
    Loot.session(sid), Loot.log({ since }) -> every audit entry, newest
        first. Loot.forCharacter(name) and Loot.forPlayer(name) -> the
        drops a character (its alts folded) was given: { drop, session }.
  Writing (each takes cb(ok, why), returns ok, why)
    Loot.setRecipient(sid, ref, to, reason, cb)   Given to someone
    Loot.mark(sid, ref, "d" | "b" | "r", reason, cb)
    Loot.delete(sid, ref, reason, cb)
    Loot.addDrop(sid, { item, boss, to }, reason, cb) -> ok, why, ref
    Loot.setThreshold(quality, cb)
  For the forevercommunity.org import (1.1.0, CommunityImport.lua)
    Loot.planEdit(sid, ref, state, to) -> after, before, or nil and why:
        an edit checked as the ones above, written nowhere
    Loot.editEntries(sid, ref, after, before, reason) -> the U and Z to put
  Export
    Loot.export({ sid, since }) -> text, { rows, left, nameless }  the
        site's loot import format (design/2.0.1-research/loot.md §9)
-----------------------------------------------------------------------]=]

local _, ns = ...

local Loot = {}
ns.Loot = Loot

local LOOT_HISTORY_DISABLED = true

local HOUR = 60 * 60
local DAY  = 24 * HOUR

local TICK           = 5             -- seconds between looks
local SEND_EVERY     = 20            -- a changed session goes out this often at most
local RETRY_AFTER    = 60            -- ...and after a refusal not before this
local KILL_WINDOW    = 20 * 60       -- a kill names the loot opened this soon after...
local KILL_NEAR      = 3 * 60        -- ...any corpse this soon, later only its own (sourceFor)
local RESUME_WITHIN  = 12 * HOUR     -- a session of this instance taken up again
local REOPEN_WITHIN  = 30 * 60       -- ...one already closed, for a wipe and the run back
local WATCH_FOR      = 4 * HOUR      -- a closed session watched for trades after leaving
local UNSENT_KEEP    = 7 * DAY       -- a local record still unsent
local PENDING_TTL    = 6             -- seconds an assignment waits for its slot to clear
local TRADE_TTL      = 20            -- seconds a closed trade can still complete
local WARN_AGAIN     = 10 * 60
local BREAKUP        = 0.6           -- the group at this share of its largest...
local MIN_GROUP      = 5             -- ...of at least this many
local MASTER         = (Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter) or 2
local ITEM_SLOT      = (Enum and Enum.LootSlotType and Enum.LootSlotType.Item) or 1
local TRADE_SLOTS    = 6

--- A table of English words (keys of ns.L) that reads in the player's
--- language: each word is translated when it is read, never at load
--- (the Language setting isn't there yet). Only for words that are
--- shown: pairs and ipairs see nothing in it.
local function translated(words)
    return setmetatable({}, {
        __index = function(_, k)
            local w = words[k]

            return w ~= nil and ns.L[w] or nil
        end,
    })
end
Loot.translated = translated

Loot.STATES = translated({
    ["-"] = ns.Lkey("Undistributed"), a = ns.Lkey("Master loot"), t = ns.Lkey("Traded"), g = ns.Lkey("Given"),
    d = ns.Lkey("Disenchanted"), b = ns.Lkey("Banked"), r = ns.Lkey("Rotted"), x = ns.Lkey("Deleted"),
})

-- The refusals stay English (they are compared: CommunityImport, the
-- tests); the screen shows them as L[why].
Loot.NOT_IN_GUILD  = ns.Lkey("You are not in a guild.")
Loot.NOT_READY     = ns.Lkey("The guild hasn't answered yet. Try again in a moment.")
Loot.NOT_ON_ROSTER = ns.Lkey("The guild roster hasn't loaded yet. Try again in a moment.")
Loot.NOT_LEADER    = ns.Lkey("Only a Raid leader can record or edit loot, or set the loot threshold.")
Loot.NO_SESSION    = ns.Lkey("That raid isn't in your copy any more.")
Loot.NO_DROP       = ns.Lkey("That drop isn't in your copy any more.")
Loot.NOTHING       = ns.Lkey("That is how it already is.")
Loot.BAD_TO        = ns.Lkey("Pick who got it.")
Loot.BAD_ITEM      = ns.Lkey("Shift-click the item into the box, or type its number.")
Loot.BAD_BOSS      = ns.Lkey("That raid has no such source.")
Loot.BAD_STATE     = ns.Lkey("Disenchanted, Banked or Rotted?")
Loot.BAD_QUALITY   = ns.Lkey("The threshold is a quality from Poor (0) to Heirloom (7).")
Loot.DELETED       = ns.Lkey("That drop is deleted already.")
Loot.TOO_SOON      = ns.Lkey("That is a second drop in the same second. Wait a moment, then add it.")

Loot.REASONS = translated({
    noguild  = ns.Lkey("You are not in a guild."),
    unknown  = ns.Lkey("Waiting for the guild roster before recording."),
    nomaster = ns.Lkey("Loot isn't set to Master looter, so nothing is recorded."),
    other    = ns.Lkey("%s is the master looter, so their addon records the loot."),
    nobody   = ns.Lkey("Someone else is the master looter, so their addon records the loot."),
    noright  = ns.Lkey("This character is the master looter but has no Raid leader right, so nothing is recorded."),
    recording = ns.Lkey("Recording loot: every drop at %s or better."),
})

Loot.QUALITY = translated({
    [0] = ns.Lkey("Poor"), ns.Lkey("Common"), ns.Lkey("Uncommon"), ns.Lkey("Rare"), ns.Lkey("Epic"),
    ns.Lkey("Legendary"), ns.Lkey("Artifact"), ns.Lkey("Heirloom"),
})

local function noop() end

--- Is this Config's refusal "past the 180 days kept"?
function Loot.isGone(why)
    return type(why) == "string" and why:find("past the 180 days", 1, true) ~= nil
end

local function fail(cb, why)
    cb(false, why)

    return false, why
end

local function bare(name)
    return ns.Store.bare(name)
end

local function clean(text, max)
    return ns.Store.clean(text, max)
end

--- Run fn(...) the way the client would run an event handler of ours:
--- an error is reported and never stops the handlers after it.
local function guarded(fn)
    return function(...)
        local handler = geterrorhandler and geterrorhandler()
        if not handler then
            -- Outside the client (tests): unprotected, so it fails loudly.
            return fn(...)
        end

        local args = { ... }
        local n = select("#", ...)
        xpcall(function() return fn(unpack(args, 1, n)) end, handler)
    end
end

-- This session's working state (nothing here is saved): the slots of the
-- loot window open now, assignments waiting for their slot to clear, the
-- trade in progress, when the group last made us warn, and the corpses
-- seen (a corpse keeps the source it first had).
local run = { slots = {}, pending = {}, trade = nil, corpse = {}, warned = {}, lockAt = nil }

-- ---------------------------------------------------------------------
-- The local record
-- ---------------------------------------------------------------------

--- Our local loot record in the guild we are in (ns.db.cache[guildKey]
--- .loot): { sessions = { [sid] = session }, current = sid, kill = {
--- name, at, instance }, flags = { { sid, ref, item, to } } }, or nil
--- outside a guild. Made only when asked for (create): a character that
--- never records keeps nothing in its SavedVariables.
local function store(create)
    local gk = ns.guildKey()
    local cache = ns.db and ns.db.cache
    if not gk or type(cache) ~= "table" then
        return nil
    end

    local entry = cache[gk]
    if type(entry) ~= "table" then
        if not create then
            return nil
        end
        entry = {}
        cache[gk] = entry
    end
    if type(entry.loot) ~= "table" then
        if not create then
            return nil
        end
        entry.loot = {}
    end

    local l = entry.loot
    if type(l.sessions) ~= "table" then
        l.sessions = {}
    end
    if type(l.flags) ~= "table" then
        l.flags = {}
    end

    return l
end

--- The open local session, and the record it is in.
local function current()
    local l = store()
    if not l or not l.current then
        return nil
    end

    local L = l.sessions[l.current]
    if type(L) ~= "table" or type(L.drops) ~= "table" or L.closed then
        l.current = nil

        return nil
    end

    return L, l
end

--- Is a lock in force: combat, or messaging lockdown? A change sent now
--- would only wait in Comms' queue.
local function locked()
    if InCombatLockdown and InCombatLockdown() then
        return true
    end

    return C_ChatInfo ~= nil and C_ChatInfo.InChatMessagingLockdown ~= nil
        and C_ChatInfo.InChatMessagingLockdown() == true
end

local function canSend()
    local Config, Store = ns.Config, ns.Store
    if not Config.compared() then
        return false
    end
    if locked() then
        return false
    end

    local me = ns.me()

    return Store.member(me) ~= nil and Store.can(me, "raids")
end

-- ---------------------------------------------------------------------
-- Where we are, and who the master looter is
-- ---------------------------------------------------------------------

--- In a raid instance? inside, its name and its id (a number 1 to
--- 9999999 or nil).
local function inRaidInstance()
    if not IsInInstance then
        return false
    end

    local inside, kind = IsInInstance()
    if not ns.usable(inside) or not ns.usable(kind) or not inside or kind ~= "raid" then
        return false
    end

    local name, id
    if GetInstanceInfo then
        local n, _, _, _, _, _, _, i = GetInstanceInfo()
        name = (ns.usable(n) and type(n) == "string" and n ~= "") and n or nil
        i = ns.usable(i) and tonumber(i) or nil
        id = (i and i >= 1 and i <= 9999999 and i == math.floor(i)) and i or nil
    end

    return true, name, id
end

--- The roster member of a unit, or nil.
local function memberOfUnit(unit)
    local guid = UnitGUID and UnitGUID(unit)
    if not ns.usable(guid) then
        return nil, nil
    end

    return ns.Store.memberByGUID(guid), guid
end

--- Who masters the loot: "none" (another loot method), "me", "other"
--- (and the master looter's full name when we can tell) or nil when the
--- game won't say.
local function masterLooter()
    local method, partyID, raidID
    if C_PartyInfo and C_PartyInfo.GetLootMethod then
        method, partyID, raidID = C_PartyInfo.GetLootMethod()
    elseif GetLootMethod then
        method, partyID, raidID = GetLootMethod()
    end
    if not ns.usable(method) then
        return nil
    end
    if method ~= MASTER and method ~= "master" then
        return "none"
    end

    local mine = ns.myGUID()
    partyID = ns.usable(partyID) and tonumber(partyID) or nil
    raidID = ns.usable(raidID) and tonumber(raidID) or nil

    local unit
    if raidID and raidID >= 1 then
        unit = "raid" .. raidID
    elseif partyID == 0 then
        return "me"
    elseif partyID then
        unit = "party" .. partyID
    end

    if unit then
        local m, guid = memberOfUnit(unit)
        if guid and mine and guid == mine then
            return "me"
        end
        if guid then
            return "other", m and m.name or nil
        end
    end

    if IsMasterLooter and IsMasterLooter() == true then
        return "me"
    end

    return "other", nil
end

--- The raid event this raid belongs to (2.0's choice: the one Attendance
--- records, else the one live now that fits), or nil.
local function currentEvent(instanceName)
    local ok, id = pcall(function()
        local rec = ns.Attendance and ns.Attendance.recording and ns.Attendance.recording()
        if rec and rec.id then
            return rec.id
        end

        local live = {}
        for _, e in ipairs(ns.Raids and ns.Raids.events and ns.Raids.events({}) or {}) do
            if e.state == "live" and not e.cancelled then
                live[#live + 1] = e
            end
        end
        if #live == 1 then
            return live[1].id
        end
        local want = instanceName and instanceName:lower()
        for _, e in ipairs(live) do
            if want and e.title and e.title:lower():find(want, 1, true) then
                return e.id
            end
        end

        return nil
    end)

    return ok and id or nil
end

--- What this client is doing about the loot (see the header): { state,
--- text, name, instance, session, waiting }.
function Loot.status()
    if LOOT_HISTORY_DISABLED then
        return { state = "disabled", text = "Historia lupow jest wylaczona w tej wersji addonu." }
    end
    if not ns.myGuild() then
        return { state = "noguild", text = Loot.REASONS.noguild }
    end

    local inside, iname = inRaidInstance()
    if not inside then
        return { state = "idle" }
    end

    local out = { instance = iname }
    local me = ns.me()
    if not ns.Store.member(me) then
        out.state, out.text = "unknown", Loot.REASONS.unknown

        return out
    end

    local who, name = masterLooter()
    if who == "none" or who == nil then
        out.state, out.text = "nomaster", Loot.REASONS.nomaster
    elseif who == "other" then
        out.state, out.name = "other", name
        out.text = name and Loot.REASONS.other:format(ns.shortName(name)) or Loot.REASONS.nobody
    elseif not ns.Store.can(me, "raids") then
        out.state, out.text = "noright", Loot.REASONS.noright
    else
        local L = current()
        out.state, out.session = "recording", L and L.sid or nil
        out.waiting = not ns.Config.compared()
        out.text = Loot.REASONS.recording:format(Loot.QUALITY[ns.Config.lootThreshold()] or "?")
    end

    return out
end

-- ---------------------------------------------------------------------
-- Sessions
-- ---------------------------------------------------------------------

--- The index of a source in the session's list (added when new; 0 past
--- Config's 40).
local function bossIndex(L, name)
    name = clean(name or "", ns.Config.limits.bossName)
    if name == "" then
        return 0
    end

    for i, b in ipairs(L.bosses) do
        if b == name then
            return i
        end
    end
    if #L.bosses >= ns.Config.limits.bosses then
        return 0
    end

    L.bosses[#L.bosses + 1] = name

    return #L.bosses
end

--- A local session from our own D in the copy (the local record was
--- lost): its drops have no slots, so the first window adopts them.
local function fromCopy(sid, item)
    local L = {
        sid = sid, created = item.created, instance = item.instance, event = item.event, closed = false,
        bosses = {}, drops = {}, keyless = true, dirty = false, sentAt = 0, peak = 0,
    }
    for i, b in ipairs(item.bosses or {}) do
        L.bosses[i] = b
    end
    L.instanceName = L.bosses[1]
    for i, d in ipairs(item.drops or {}) do
        L.drops[i] = { item = d.item, boss = d.boss, state = d.state, to = d.to, held = d.state == "-" or nil }
    end

    return L
end

--- Open the session for this instance: take up a recent one, or our own
--- open one in the copy, or make a new one. Returns it.
local function open(iname, iid)
    local l = store(true)
    if not l then
        return nil
    end

    local now = ns.now()
    local Config = ns.Config

    local best
    for _, L in pairs(l.sessions) do
        if type(L) == "table" and type(L.drops) == "table" and L.created and now - L.created <= RESUME_WITHIN
            and (iid and L.instance == iid or (not iid and not L.instance and L.instanceName == iname))
            and (not L.closed or now - (L.closedAt or 0) <= REOPEN_WITHIN)
            and #L.drops < Config.limits.drops
            and (not best or L.created > best.created) then
            best = L
        end
    end

    if not best then
        local me = bare(ns.me())
        Config.each("D", function(_, item, which, who)
            if who == me and not item.closed and item.created and now - item.created <= RESUME_WITHIN
                and not l.sessions[which] and (item.instance == iid) and (not best or item.created > best.created) then
                best = fromCopy(which, item)
            end
        end)
    end

    if best then
        -- One that was closed (a wipe and the run back) is open again in
        -- the copy too, once it is sent.
        if best.closed then
            best.dirty = true
        end
        best.closed, best.closedAt = false, nil
        l.sessions[best.sid] = best
        l.current = best.sid
        if best.instanceName == nil then
            best.instanceName = best.bosses[1]
        end

        return best
    end

    local sid = Config.newLootSession()
    if not sid then
        return nil
    end

    local created = Config.splitId(sid)
    local L = {
        sid = sid, created = created, instance = iid, closed = false, bosses = {}, drops = {}, dirty = false,
        sentAt = 0, peak = 0,
    }
    bossIndex(L, iname or "Raid")
    L.instanceName = L.bosses[1]
    L.event = currentEvent(iname)
    l.sessions[sid] = L
    l.current = sid

    return L
end

--- How many drops of L are still Undistributed.
local function undistributedIn(L)
    local n = 0
    for _, d in ipairs(L.drops) do
        if d.state == "-" then
            n = n + 1
        end
    end

    return n
end

function Loot.undistributed()
    local L = current()

    return L and undistributedIn(L) or 0
end

local function warn(text)
    ns.print(text, ns.C.warn)
    if RaidNotice_AddMessage and RaidWarningFrame then
        pcall(RaidNotice_AddMessage, RaidWarningFrame, "INNOMINATE: " .. text,
            ChatTypeInfo and ChatTypeInfo["RAID_WARNING"])
    end
end

--- The session ends (we left the instance, or it rolled over): kept for
--- the trades-after-leaving watch, sent closed if it holds a drop.
local function close(L, l, why)
    L.closed, L.closedAt = true, ns.now()
    l.current = nil
    -- Full, inside a window: its slots keep their drops (each names its
    -- own session), so what is handed out of them still counts.
    if why ~= "full" then
        run.slots, run.pending = {}, {}
    end

    if #L.drops == 0 then
        l.sessions[L.sid] = nil

        return
    end

    L.dirty = true
    local left = undistributedIn(L)
    if left > 0 and why ~= "full" then
        warn((left == 1
            and ns.L["%d drop from %s is still undistributed. A Raid leader can settle it in Loot History."]
            or ns.L["%d drops from %s are still undistributed. A Raid leader can settle them in Loot History."]):format(
            left, L.instanceName or ns.L["the raid"]))
    end
end

--- The corpse-and-item a drop came from (base: "<corpse>:<item>"), from
--- its key ("<base>:<n>") where an older record has no base.
local function baseOf(d)
    return d.base or (type(d.key) == "string" and d.key:match("^(.*):%d+$")) or nil
end

--- Make a drop of L from item id, with its source; or find the one it
--- already is; or one a copy of ours left without a slot. A window's
--- like slots (base: the corpse and the item) are the drops of that base
--- still in the corpse (none of whose slots has cleared) in order, then
--- the rest: the nth like slot is the nth of those, in L or in an
--- earlier session of this raid that filled up. So a corpse opened again
--- after one of two like items was handed out shows the other. Returns
--- the drop and the session it is in, or nil when L is full.
local function record(L, itemId, bossName, base, nth)
    local l = store()
    local list, total = {}, 0
    for _, S in pairs(l and l.sessions or {}) do
        if type(S) == "table" and type(S.drops) == "table" and S.instance == L.instance
            and (S == L or (S.created or 0) >= L.created - RESUME_WITHIN) then
            list[#list + 1] = S
        end
    end
    table.sort(list, function(a, b) return (a.created or 0) < (b.created or 0) end)
    local inside, out = {}, {}
    for _, S in ipairs(list) do
        for _, d in ipairs(S.drops) do
            if baseOf(d) == base then
                total = total + 1
                local into = d.cleared and out or inside
                into[#into + 1] = { d, S }
            end
        end
    end
    -- Then the ones whose slots cleared: a window that shows more like
    -- items than the corpse should still hold makes no second drop.
    for _, e in ipairs(out) do
        inside[#inside + 1] = e
    end
    if inside[nth] then
        return inside[nth][1], inside[nth][2]
    end
    -- Taken up from the copy: a drop of the same item and source that has
    -- no slot yet is this one. A kill seen since names its own source, so
    -- an earlier boss's drop of the same item is never taken for it.
    if L.keyless then
        local want = clean(bossName or "", ns.Config.limits.bossName)
        local any = false
        for _, d in ipairs(L.drops) do
            if not baseOf(d) and d.state == "-" then
                if d.item == itemId and (L.bosses[d.boss] == want or want == L.bosses[1]) then
                    d.base, d.key = base, base .. ":" .. (total + 1)

                    return d, L
                end
                any = true
            end
        end
        if not any then
            L.keyless = nil
        end
    end

    if #L.drops >= ns.Config.limits.drops then
        return nil
    end

    local d = { item = itemId, boss = bossIndex(L, bossName), state = "-", base = base, key = base .. ":" .. (total + 1) }
    L.drops[#L.drops + 1] = d
    L.dirty = true
    if not L.event then
        L.event = currentEvent(L.instanceName)
    end

    return d, L
end

-- ---------------------------------------------------------------------
-- The loot window
-- ---------------------------------------------------------------------

local function itemIdOf(link)
    if not ns.usable(link) or type(link) ~= "string" then
        return nil
    end

    local id = tonumber(link:match("item:(%d+)"))

    return (id and id >= 1 and id <= 9999999) and id or nil
end

--- The quality of loot slot n (the fifth value GetLootSlotInfo gives),
--- else of its link's item.
local function slotQuality(slot, link)
    local q = select(5, GetLootSlotInfo(slot))
    if ns.usable(q) and tonumber(q) then
        return tonumber(q)
    end
    if GetItemInfo then
        local _, _, quality = GetItemInfo(link)
        if ns.usable(quality) and tonumber(quality) then
            return tonumber(quality)
        end
    end

    return nil
end

--- The creature (or object) a corpse's GUID names: its id, the sixth
--- part ("Creature-0-4379-409-1-11502-0000A1B2C3": 11502), else nil.
local function npcOf(guid)
    return type(guid) == "string" and guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-") or nil
end

--- The source the loot of the corpse guid has: its kill, else the
--- instance. A kill names the corpses looted in the first minutes after
--- it (the boss, and adds that died in the fight); after that, up to
--- KILL_WINDOW, only corpses of a creature it already named, or the
--- first corpse looted at all if none was (the boss, looted late).
--- Trash pulled after the kill is the instance's.
local function sourceFor(L, guid)
    local l = store()
    if guid and run.corpse[guid] then
        return run.corpse[guid]
    end

    local kill = l and l.kill
    local name = L.bosses[1]
    local now = ns.now()
    if kill and now - kill.at <= KILL_WINDOW and kill.instance == L.instance then
        local npc = npcOf(guid)
        if type(kill.npcs) ~= "table" then
            kill.npcs = {}
        end
        if now - kill.at <= KILL_NEAR then
            name = kill.name
            if npc then
                kill.npcs[npc] = true
            end
        elseif npc and (kill.npcs[npc] or next(kill.npcs) == nil) then
            name = kill.name
            kill.npcs[npc] = true
        end
    end
    if guid then
        run.corpse[guid] = name
    end

    return name
end

--- What stands for the corpse when the game gives no GUID: the last
--- kill ("?<its moment>"). A corpse opened again before the next kill is
--- the same; a later boss's copy of the same item is a drop of its own.
local function noCorpse()
    local l = store()
    local kill = l and l.kill
    local _, _, iid = inRaidInstance()

    return "?" .. ((kill and kill.instance == iid and tonumber(kill.at)) or 0)
end

local function onLootOpened(_, fromItem)
    if LOOT_HISTORY_DISABLED then return end
    run.slots = {}

    if fromItem == true or not inRaidInstance() then
        return
    end
    if not current() then
        Loot.tick()
    end

    local L = current()
    if not L or Loot.status().state ~= "recording" then
        return
    end
    if not (GetNumLootItems and GetLootSlotInfo and GetLootSlotLink) then
        return
    end

    local n = GetNumLootItems()
    n = ns.usable(n) and tonumber(n) or 0
    local threshold = ns.Config.lootThreshold()
    local seen = {}
    for slot = 1, n do
        local kind = GetLootSlotType and GetLootSlotType(slot) or ITEM_SLOT
        local link = GetLootSlotLink(slot)
        local id = (ns.usable(kind) and kind == ITEM_SLOT) and itemIdOf(link) or nil
        local quality = id and slotQuality(slot, link)
        if id and quality and quality >= threshold then
            local guid = GetLootSourceInfo and GetLootSourceInfo(slot)
            guid = (ns.usable(guid) and type(guid) == "string" and guid ~= "") and guid or nil
            local same = (guid or noCorpse()) .. ":" .. id
            seen[same] = (seen[same] or 0) + 1
            local d, owner = record(L, id, sourceFor(L, guid), same, seen[same])
            if not d then
                -- Config's 150: this raid carries on in a new session.
                local iname, iid = L.instanceName, L.instance
                close(L, store(), "full")
                L = open(iname, iid)
                if not L then
                    return
                end
                d, owner = record(L, id, sourceFor(L, guid), same, seen[same])
            end
            if d then
                run.slots[slot] = { drop = d, session = owner }
            end
        end
    end
end

--- GiveMasterLoot(slot, candidate index), seen (not called) by us: the
--- assignment is pending until the slot clears.
local function onGive(slot, index)
    if LOOT_HISTORY_DISABLED then return end
    local entry = run.slots[slot]
    if not entry or entry.drop.state ~= "-" then
        return
    end

    local name
    if GetMasterLootCandidate then
        name = GetMasterLootCandidate(slot, index)
    end
    run.pending[slot] = { entry = entry, name = ns.usable(name) and name or nil, at = GetTime() }
end

--- A name from the game (a candidate, a trade partner) as the items
--- hold it: without realm, as the roster spells it where we know the
--- member; a first name alone only when one member has it.
local function bareName(raw)
    if not ns.usable(raw) or type(raw) ~= "string" or raw == "" then
        return nil
    end

    local Store = ns.Store
    local m = Store.member(ns.fullName(raw))
    if m then
        return bare(m.name)
    end

    local text = bare(raw)
    if not text:find(" ", 1, true) then
        local only, many
        for _, member in ipairs(Store.members()) do
            if bare(member.name):match("^(%S+)") == text then
                many = only ~= nil
                only = member
            end
        end
        if only and not many then
            return bare(only.name)
        end
        -- Two members with that first name: whose it is we can't tell.
        if many then
            return nil
        end
    end

    text = clean(text, 64)

    return text ~= "" and text or nil
end

--- The group's unit tokens: raid1.. in a raid (ourselves among them),
--- else ourselves and party1...
local function groupUnits()
    local units = {}
    local n = GetNumGroupMembers and GetNumGroupMembers()
    n = ns.usable(n) and tonumber(n) or 0
    if IsInRaid and IsInRaid() == true then
        for i = 1, n do
            units[#units + 1] = "raid" .. i
        end

        return units
    end

    units[1] = "player"
    for i = 1, math.max(0, n - 1) do
        units[#units + 1] = "party" .. i
    end

    return units
end

--- A master-loot candidate as the drop holds it. The client gives a
--- first name alone (Forever), so the candidate is found in the group
--- first: the one unit of that name, by its GUID (ourselves, a member,
--- else a guest by the name the client gives it). Two in the group of
--- that name: whose it is we can't tell (nil). A full name, or a name
--- nobody in the group has: as bareName reads it. True as a second
--- result when it is ourselves: by GUID or Realms.same, never by the name
--- alone, which a guildmate on another server may share.
local function candidateName(raw)
    if not ns.usable(raw) or type(raw) ~= "string" or raw == "" then
        return nil
    end

    local me = ns.me()
    local text = bare(raw)
    -- (A name the game hands without a server is on ours.)
    if me and (raw == me or ns.Realms.same(ns.fullName(raw), me)) then
        return bare(me), true
    end
    if text:find(" ", 1, true) then
        return bareName(raw)
    end

    local found, many
    for _, unit in ipairs(groupUnits()) do
        local name = UnitName and UnitName(unit)
        if ns.usable(name) and name == text then
            many = found ~= nil
            found = unit
        end
    end
    if many then
        return nil
    end
    if not found then
        return bareName(raw)
    end

    local guid = UnitGUID and UnitGUID(found)
    guid = ns.usable(guid) and guid or nil
    if found == "player" or (guid and guid == ns.myGUID()) then
        return me and bare(me) or nil, true
    end
    local m = guid and ns.Store.memberByGUID(guid)
    if m then
        return bare(m.name)
    end

    -- A guest: the name the client gives (with its family name where it
    -- has one), never a member's of the same first name.
    local full = GetUnitName and GetUnitName(found, true)
    full = (ns.usable(full) and type(full) == "string") and clean(bare(full), 64) or ""

    return full ~= "" and full or clean(text, 64)
end

local function onSlotCleared(slot)
    local p = run.pending[slot]
    run.pending[slot] = nil
    local entry = run.slots[slot]
    run.slots[slot] = nil
    if not entry then
        return
    end

    local d = entry.drop
    -- Out of the corpse: opened again, its like slots are the others.
    d.cleared = true
    local seen = p and GetTime() - p.at <= PENDING_TTL and p.entry == entry
    local to, self
    if seen then
        to, self = candidateName(p.name)
    end
    if to and not self then
        d.state, d.to, d.held = "a", to, nil
        entry.session.dirty = true

        return
    end

    -- To ourselves, or taken some way we didn't see: in our bags, to be
    -- traded, and not distributed. (An assignment whose candidate we
    -- couldn't name leaves it as it was.)
    if d.state == "-" and (to or not seen) then
        d.held = true
    end
end

local function onLootClosed()
    if LOOT_HISTORY_DISABLED then return end
    run.slots, run.pending = {}, {}
end

local function onEncounterEnd(_, name, _, _, success)
    if not ns.usable(name) or not ns.usable(success) or tonumber(success) ~= 1 or type(name) ~= "string" then
        return
    end

    -- Only a raid we are recording is told of its kills.
    local L, l = current()
    if not L then
        return
    end

    local _, _, iid = inRaidInstance()
    l.kill = { name = clean(name, ns.Config.limits.bossName), at = ns.now(), instance = iid }
end

-- ---------------------------------------------------------------------
-- Trades
-- ---------------------------------------------------------------------

local function snapshotTrade()
    local t = run.trade
    if not t or not GetTradePlayerItemLink then
        return
    end

    local mine = {}
    for slot = 1, TRADE_SLOTS do
        local id = itemIdOf(GetTradePlayerItemLink(slot))
        if id then
            mine[#mine + 1] = id
        end
    end
    t.mine = mine
end

local function partnerOfTrade()
    local m = memberOfUnit("npc")
    if m then
        return bare(m.name)
    end

    local name = GetUnitName and GetUnitName("npc", true)
    if not ns.usable(name) then
        name = UnitName and UnitName("npc")
    end

    return bareName(name)
end

local function onTradeShow()
    run.trade = { partner = partnerOfTrade(), mine = {}, open = true }
    snapshotTrade()
end

local function onTradeChanged()
    if run.trade and run.trade.open then
        snapshotTrade()
    end
end

local function onTradeClosed()
    local t = run.trade
    if t then
        t.open, t.closedAt = false, GetTime()
    end
end

local function onTradeCancelled()
    run.trade = nil
end

--- Add a flag for a held drop of a closed session traded after leaving.
local function raiseFlag(l, L, index, d, partner)
    l.flags[#l.flags + 1] = {
        sid = L.sid, ref = tostring(index), item = d.item, boss = d.boss, to = partner, at = ns.now(),
    }
    d.held = nil
    ns.print(ns.L["%s was traded after leaving the instance (to %s). That is against the guild rule: it stays undistributed and the Raid leaders can see it in Loot History."]:format(
            Loot.itemName(d.item), partner or ns.L["someone"]), ns.C.warn)
end

--- A trade completed: offered items that are held drops become Traded
--- (inside the instance), or a flag (after leaving it).
local function tradeDone(trade)
    local l = store()
    if not l then
        return
    end

    local inside, _, iid = inRaidInstance()
    local L = current()
    local live = L and inside and (not iid or not L.instance or iid == L.instance)

    for _, id in ipairs(trade.mine or {}) do
        if live then
            for _, d in ipairs(L.drops) do
                if d.item == id and d.state == "-" and d.held then
                    if trade.partner then
                        d.state, d.to, d.held = "t", trade.partner, nil
                        L.dirty = true
                    end
                    break
                end
            end
        else
            local now = ns.now()
            local order = {}
            for _, S in pairs(l.sessions) do
                if type(S) == "table" and S.closed and S.closedAt and now - S.closedAt <= WATCH_FOR then
                    order[#order + 1] = S
                end
            end
            table.sort(order, function(a, b) return a.created < b.created end)

            local done
            for _, S in ipairs(order) do
                for index, d in ipairs(S.drops) do
                    if not done and d.item == id and d.state == "-" and d.held then
                        raiseFlag(l, S, index, d, trade.partner)
                        done = true
                    end
                end
            end
        end
    end
end

local function onInfoMessage(...)
    local complete = ERR_TRADE_COMPLETE
    if not complete then
        return
    end

    local hit
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if ns.usable(v) and v == complete then
            hit = true
        end
    end
    if not hit then
        return
    end

    local t = run.trade
    run.trade = nil
    if t and (t.open or (t.closedAt and GetTime() - t.closedAt <= TRADE_TTL)) then
        tradeDone(t)
    end
end

-- ---------------------------------------------------------------------
-- Sending
-- ---------------------------------------------------------------------

--- L as the D item Config takes.
local function itemOf(L)
    local drops, bosses = {}, {}
    for i, d in ipairs(L.drops) do
        drops[i] = { item = d.item, boss = d.boss, state = d.state, to = d.to }
    end
    for i, b in ipairs(L.bosses) do
        bosses[i] = b
    end

    return {
        instance = L.instance, event = L.event, closed = L.closed == true, bosses = bosses, drops = drops,
    }
end

local function send(L, now)
    local Config = ns.Config
    local key = Config.lootKey(L.sid)
    if not key then
        L.dirty = false

        return
    end

    local ok, why = Config.put(key, itemOf(L), noop, { urgent = false, replace = true })
    if ok then
        L.dirty, L.sentAt, L.failedAt, L.why = false, now, nil, nil
        Loot.forget()
    else
        L.failedAt, L.why = now, why
        -- Past its 180 days: nothing to keep.
        if Loot.isGone(why) then
            L.dirty = false
        end
    end
end

--- The audit entries waiting to go (trades after leaving).
local function sendFlags(l, now)
    local Config = ns.Config
    local keep = {}
    for _, f in ipairs(l.flags) do
        local L = l.sessions[f.sid]
        local done
        -- It waits for its session to be sent, while there is one to send
        -- (the flag itself needs nothing of it), and is never dropped
        -- unsent but for its 180 days, or a week that no send has taken.
        if (L and L.dirty) or (f.failedAt and now - f.failedAt < RETRY_AFTER) then
            done = f.at ~= nil and now - f.at > UNSENT_KEEP
        else
            local state = { item = f.item, boss = f.boss or 0, state = "-" }
            local zkey = Config.newAuditKey(f.sid, f.ref)
            if zkey then
                local ok, why = Config.put(zkey, {
                    before = state, after = state, flag = "l", reason = f.to and ("Traded to " .. f.to) or "Traded",
                }, noop, { urgent = false })
                if ok then
                    done = true
                    Loot.forget()
                else
                    f.failedAt = now
                    done = Loot.isGone(why) or (f.at ~= nil and now - f.at > UNSENT_KEEP)
                end
            end
        end
        if not done then
            keep[#keep + 1] = f
        end
    end
    l.flags = keep
end

--- Send what changed (force: whatever the clock says; a lock still
--- holds it back).
function Loot.flush(force)
    local l = store()
    if not l or not canSend() then
        return
    end

    local now = ns.now()
    for _, L in pairs(l.sessions) do
        if type(L) == "table" and L.dirty and (L.closed or force or now - (L.sentAt or 0) >= SEND_EVERY)
            and (not L.failedAt or now - L.failedAt >= RETRY_AFTER or force) then
            send(L, now)
        end
    end

    if #l.flags > 0 then
        sendFlags(l, now)
    end
end

-- ---------------------------------------------------------------------
-- The clock
-- ---------------------------------------------------------------------

local function breakingUp(L)
    local n = GetNumGroupMembers and GetNumGroupMembers()
    n = ns.usable(n) and tonumber(n) or 0
    L.peak = math.max(L.peak or 0, n)

    local left = undistributedIn(L)
    if left == 0 then
        return
    end

    local gone = n == 0 or (L.peak >= MIN_GROUP and n <= L.peak * BREAKUP)
    if not gone then
        return
    end

    local now = GetTime()
    local w = run.warned[L.sid]
    if w and w.left == left and now - w.at < WARN_AGAIN then
        return
    end

    run.warned[L.sid] = { at = now, left = left }
    warn((left == 1 and ns.L["The group is breaking up with %d undistributed drop."]
        or ns.L["The group is breaking up with %d undistributed drops."]):format(left))
end

--- A look: the session opens or closes with the instance, a group
--- breaking up is warned about, and what changed is sent.
function Loot.tick()
    if not ns.Access.allowed() then return end
    local l = store()
    local inside, iname, iid = inRaidInstance()
    if not l and not inside then
        return
    end

    local now = ns.now()

    -- Old local records go (a flag waiting to go needs nothing of its
    -- session: sendFlags).
    for sid, S in pairs(l and l.sessions or {}) do
        if type(S) ~= "table" or type(S.drops) ~= "table" then
            l.sessions[sid] = nil
        elseif S.closed and S.closedAt and not S.dirty and now - S.closedAt > WATCH_FOR then
            l.sessions[sid] = nil
        elseif S.closed and S.closedAt and now - S.closedAt > UNSENT_KEEP then
            l.sessions[sid] = nil
        end
    end

    -- A pending assignment that never cleared.
    local t = GetTime()
    for slot, p in pairs(run.pending) do
        if t - p.at > PENDING_TTL then
            run.pending[slot] = nil
        end
    end

    -- Out of the instance, or into another; or a session so old that it
    -- is another raid's (a relog the next week, inside the same instance).
    local L = current()
    if L and (not inside or (iid and L.instance and iid ~= L.instance) or now - L.created > RESUME_WITHIN) then
        close(L, l)
        L = nil
    end

    if inside and not L and Loot.status().state == "recording" then
        L = open(iname, iid)
    end

    if L then
        -- The instance's name or id wasn't known when the session opened.
        if (L.bosses[1] == "Raid" and iname and clean(iname, ns.Config.limits.bossName) ~= "Raid")
            or (not L.instance and iid) then
            if iname and L.bosses[1] == "Raid" then
                L.bosses[1] = clean(iname, ns.Config.limits.bossName)
                L.instanceName = L.bosses[1]
            end
            L.instance = L.instance or iid
            L.dirty = #L.drops > 0 or L.dirty
        end
        if not L.event then
            L.event = currentEvent(L.instanceName)
            if L.event and #L.drops > 0 then
                L.dirty = true
            end
        end
        breakingUp(L)
    end

    Loot.flush(false)
end

--- A change in where we are or who masters the loot: look now, not at
--- the next five seconds.
local function look()
    Loot.tick()
end

-- 1.9.11: adaptive raid-loot clock. No full session scan every 5 seconds
-- while questing or doing PvP, but unfinished session/flags still retry.
local lootClockGeneration, lootClockDue = 0, nil
local function lootInterval()
    local inside = inRaidInstance()
    if inside then return TICK end
    local l = store()
    if not l then return 60 end
    if l.current or (l.flags and #l.flags > 0) then return 10 end
    for _, session in pairs(l.sessions or {}) do
        if type(session) == "table" and session.dirty then return 10 end
    end
    return 60
end
local function scheduleLoot(delay)
    local due = GetTime() + delay
    if lootClockDue and lootClockDue <= due then return end
    lootClockGeneration = lootClockGeneration + 1
    local generation = lootClockGeneration
    lootClockDue = due
    C_Timer.After(delay, guarded(function()
        if generation ~= lootClockGeneration then return end
        lootClockDue = nil
        if ns.db and ns.Config then
            local start = ns.Performance.begin()
            Loot.tick()
            ns.Performance.finish("Loot", start)
        end
        scheduleLoot(lootInterval())
    end))
end
local function wakeLoot()
    local start = ns.Performance.begin()
    look()
    ns.Performance.finish("Loot", start)
    scheduleLoot(lootInterval())
end
scheduleLoot(TICK)

ns.onIfExists("PLAYER_ENTERING_WORLD", guarded(wakeLoot))
ns.onIfExists("ZONE_CHANGED_NEW_AREA", guarded(wakeLoot))
ns.onIfExists("GROUP_ROSTER_UPDATE", guarded(wakeLoot))
ns.onIfExists("PARTY_LOOT_METHOD_CHANGED", guarded(wakeLoot))
ns.onIfExists("PLAYER_REGEN_ENABLED", guarded(function() Loot.flush(false) end))
ns.onIfExists("ENCOUNTER_END", guarded(function(...)
    onEncounterEnd(...)
    Loot.flush(false)
end))
ns.onIfExists("LOOT_OPENED", guarded(onLootOpened))
ns.onIfExists("LOOT_SLOT_CLEARED", guarded(onSlotCleared))
ns.onIfExists("LOOT_CLOSED", guarded(onLootClosed))
ns.onIfExists("TRADE_SHOW", guarded(onTradeShow))
ns.onIfExists("TRADE_PLAYER_ITEM_CHANGED", guarded(onTradeChanged))
ns.onIfExists("TRADE_ACCEPT_UPDATE", guarded(onTradeChanged))
ns.onIfExists("TRADE_CLOSED", guarded(onTradeClosed))
ns.onIfExists("TRADE_REQUEST_CANCEL", guarded(onTradeCancelled))
local safeInfoMessage = guarded(onInfoMessage)
ns.onIfExists("UI_INFO_MESSAGE", function(...)
    if not run.trade then return end
    safeInfoMessage(...)
end)

-- The assignment, observed: GiveMasterLoot is the game's, and never
-- called from here. Hooked once, as soon as the game has it.
local hooked = false
local function hookGive()
    if not hooked and hooksecurefunc and GiveMasterLoot then
        hooked = pcall(hooksecurefunc, "GiveMasterLoot", guarded(onGive))
    end
end
hookGive()
ns.onReady(hookGive)

--- The open session as the screen shows it, or nil.
function Loot.current()
    local L = current()
    if not L then
        return nil
    end

    return {
        sid = L.sid, instance = L.instance, instanceName = L.instanceName, drops = #L.drops,
        undistributed = undistributedIn(L), sent = not L.dirty, event = L.event, why = L.why,
    }
end

-- ---------------------------------------------------------------------
-- Items
-- ---------------------------------------------------------------------

local QUALITY_HEX = {
    [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "00ccff",
}
Loot.QUALITY_HEX = QUALITY_HEX

local asked = {}

--- An item's name and quality, from the game when it knows the item;
--- else "Item 16800" and nil (and the game is asked to load it).
function Loot.itemInfo(id)
    local name, quality
    if GetItemInfo then
        local ok, n, _, q = pcall(GetItemInfo, "item:" .. tostring(id))
        if ok and ns.usable(n) and type(n) == "string" then
            name = n
            quality = ns.usable(q) and tonumber(q) or nil
        end
    end
    if not name and not asked[id] then
        asked[id] = true
        if C_Item and C_Item.RequestLoadItemDataByID then
            pcall(C_Item.RequestLoadItemDataByID, id)
        end
    end

    return name or ns.L["Item %s"]:format(tostring(id)), quality, name ~= nil
end

function Loot.itemName(id)
    return (Loot.itemInfo(id))
end

--- The item id in a link, a number typed, or "item:123"; or nil.
function Loot.parseItem(text)
    if type(text) == "number" then
        return (text >= 1 and text <= 9999999 and text == math.floor(text)) and text or nil
    end
    if type(text) ~= "string" then
        return nil
    end

    local id = tonumber(text:match("item:(%d+)")) or tonumber(text:match("^%s*(%d+)%s*$"))

    return (id and id >= 1 and id <= 9999999) and id or nil
end

-- ---------------------------------------------------------------------
-- Reading the shared copy
-- ---------------------------------------------------------------------

local cache = {}

--- The next read looks at the copy again (it, or the roster, changed).
function Loot.forget()
    cache = {}
end

ns.onChange(function()
    if ns.notifiedLightOnly and ns.notifiedLightOnly() then return end
    cache = {}
end)

local function stateCopy(s)
    return s and { item = s.item, boss = s.boss, state = s.state, to = s.to } or nil
end

--- The title a session is shown by: its raid event's, else its instance.
local function titleOf(S)
    return S.eventTitle or S.instanceName or "Raid"
end

local function refStamp(ref)
    return tonumber(tostring(ref):match("^(%d+)%."))
end

--- Every session in the copy, newest first (see the header).
function Loot.sessions()
    if cache.sessions then
        return cache.sessions
    end

    local Config, Store = ns.Config, ns.Store
    local list, byId = {}, {}
    Config.each("D", function(_, item, which)
        local S = {
            sid = which, created = item.created, looter = Store.canonical(item.looter or item.by), instance = item.instance,
            -- (Vouched for by the Guild Master's client: its author left or lost Raid leader.)
            vouchedBy = item.looter and bare(item.looter) ~= bare(item.by) and Store.canonical(item.by) or nil,
            event = item.event, closed = item.closed, bosses = item.bosses, t = item.t, drops = {}, byRef = {},
            counts = { total = 0, distributed = 0, undistributed = 0, other = 0, flagged = 0 },
        }
        S.instanceName = item.bosses[1]
        if item.event then
            local e = Config.item(Config.eventKey(item.event))
            S.eventTitle = (e and not e.removed and e.title) or nil
        end
        S.title = titleOf(S)
        for i, d in ipairs(item.drops) do
            local ref = tostring(i)
            local drop = {
                sid = which, ref = ref, index = i, item = d.item, boss = d.boss, state = d.state, to = d.to,
                base = stateCopy(d), added = false, edited = false, audits = {},
            }
            S.drops[i] = drop
            S.byRef[ref] = drop
        end
        list[#list + 1] = S
        byId[which] = S
    end)

    -- Edits: one item for each ref (U:<sid>:<ref>), the newest of its
    -- Raid leaders' by Config's own rule.
    local edits = {}
    Config.each("U", function(_, item, which, ref)
        if byId[which] then
            edits[which .. ":" .. ref] = item
        end
    end)

    local added = {}
    for key, u in pairs(edits) do
        local S = byId[key:match("^(.*):[^:]+$")]
        local ref = u.ref
        local drop = S.byRef[ref]
        if not drop and not ref:match("^%d+$") then
            drop = { sid = S.sid, ref = ref, item = u.item, boss = u.boss, state = u.state, added = true, audits = {} }
            S.byRef[ref] = drop
            added[#added + 1] = { S = S, drop = drop }
        end
        if drop then
            drop.item, drop.boss, drop.state, drop.to = u.item, u.boss, u.state, u.to
            drop.edited, drop.editor, drop.editedAt = true, Store.canonical(u.by), u.t
        end
    end
    table.sort(added, function(a, b)
        local x, y = refStamp(a.drop.ref) or 0, refStamp(b.drop.ref) or 0
        if x ~= y then
            return x < y
        end

        return a.drop.ref < b.drop.ref
    end)
    for _, a in ipairs(added) do
        a.drop.index = #a.S.drops + 1
        a.S.drops[a.drop.index] = a.drop
    end

    -- Audit entries.
    local log = {}
    Config.each("Z", function(key, z)
        local e = {
            key = key, ref = z.ref, at = z.at, author = Store.canonical(z.author or z.by),
            vouchedBy = z.author and bare(z.author) ~= bare(z.by) and Store.canonical(z.by) or nil,
            before = stateCopy(z.before), after = stateCopy(z.after), flag = z.flag, reason = z.reason, t = z.t,
            item = z.after.item, created = z.created, looter = z.looter,
        }
        e.sid = z.created .. ":" .. z.looter
        log[#log + 1] = e
        local S = byId[e.sid]
        local drop = S and S.byRef[e.ref]
        if drop then
            drop.audits[#drop.audits + 1] = e
        end
    end)
    table.sort(log, function(a, b)
        if a.at ~= b.at then
            return a.at > b.at
        end

        return a.key > b.key
    end)

    for _, S in ipairs(list) do
        for _, drop in ipairs(S.drops) do
            table.sort(drop.audits, function(a, b)
                if a.at ~= b.at then
                    return a.at < b.at
                end

                return a.key < b.key
            end)
            drop.bossName = drop.boss and drop.boss > 0 and S.bosses[drop.boss] or nil
            drop.deleted = drop.state == "x"
            for _, z in ipairs(drop.audits) do
                if z.flag then
                    drop.flagged = true
                end
            end
            local c = S.counts
            if drop.flagged then
                c.flagged = c.flagged + 1
            end
            if not drop.deleted then
                c.total = c.total + 1
                if drop.state == "-" then
                    c.undistributed = c.undistributed + 1
                elseif drop.state == "a" or drop.state == "t" or drop.state == "g" then
                    c.distributed = c.distributed + 1
                else
                    c.other = c.other + 1
                end
            end
        end
    end

    table.sort(list, function(a, b)
        if a.created ~= b.created then
            return a.created > b.created
        end

        return a.sid > b.sid
    end)

    cache.sessions, cache.log, cache.byId = list, log, byId

    return list
end

--- One session by id, or nil.
function Loot.session(sid)
    Loot.sessions()

    return cache.byId[sid]
end

--- Every audit entry in the copy, newest first; { since = t } only those
--- written at or after t.
function Loot.log(opts)
    Loot.sessions()

    local since = opts and opts.since
    if not since then
        return cache.log
    end

    local out = {}
    for _, e in ipairs(cache.log) do
        if e.at >= since then
            out[#out + 1] = e
        end
    end

    return out
end

--- The drops a character was given (assigned, traded or given), the
--- newest first: { drop, session }. forPlayer folds the character's
--- alts in.
function Loot.forCharacter(name, alts)
    local mine = {}
    if alts then
        for _, full in ipairs(ns.Alts.charactersOf(name)) do
            mine[bare(full)] = true
        end
    end
    mine[bare(name)] = true

    local out = {}
    for _, S in ipairs(Loot.sessions()) do
        for _, drop in ipairs(S.drops) do
            if drop.to and mine[drop.to] and (drop.state == "a" or drop.state == "t" or drop.state == "g") then
                out[#out + 1] = { drop = drop, session = S }
            end
        end
    end

    return out
end

function Loot.forPlayer(name)
    return Loot.forCharacter(name, true)
end

-- ---------------------------------------------------------------------
-- Raid leaders' edits
-- ---------------------------------------------------------------------

--- Can this client write loot edits now? ok, or false and why.
function Loot.ready()
    if not ns.myGuild() then
        return false, Loot.NOT_IN_GUILD
    end
    if not ns.Config.compared() then
        return false, Loot.NOT_READY
    end

    local me = ns.me()
    if not ns.Store.member(me) then
        return false, Loot.NOT_ON_ROSTER
    end
    if not ns.Store.can(me, "raids") then
        return false, Loot.NOT_LEADER
    end

    return true
end

local function putEdit(sid, ref, edit, before, reason, cb)
    local Config = ns.Config
    local ukey = Config.lootEditKey(sid, ref)
    local zkey = Config.newAuditKey(sid, ref)
    if not ukey or not zkey then
        return fail(cb, Loot.NOT_ON_ROSTER)
    end

    return Config.putMany({
        { ukey, { item = edit.item, boss = edit.boss, state = edit.state, to = edit.to } },
        { zkey, { before = before, after = stateCopy(edit), reason = clean(reason or "", Config.limits.reason) } },
    }, function(ok, why)
        if ok then
            Loot.forget()
        end
        cb(ok, why)
    end)
end

--- The drop and its session, or false and why, for an edit.
local function target(sid, ref)
    local ok, why = Loot.ready()
    if not ok then
        return nil, why
    end

    -- An edit is judged against the copy as it is now.
    Loot.forget()

    local S = Loot.session(sid)
    if not S then
        return nil, Loot.NO_SESSION
    end

    local d = S.byRef[tostring(ref)]
    if not d then
        return nil, Loot.NO_DROP
    end

    return d, S
end

local function change(sid, ref, state, to, reason, cb)
    cb = cb or noop
    local d, S = target(sid, ref)
    if not d then
        return fail(cb, S)
    end
    if d.deleted then
        return fail(cb, Loot.DELETED)
    end

    local after = { item = d.item, boss = d.boss, state = state, to = to }
    if after.state == d.state and after.to == d.to then
        return fail(cb, Loot.NOTHING)
    end

    return putEdit(sid, tostring(ref), after, stateCopy(d), reason, cb)
end

--- Change who got a drop: Given (g) to a character (its name; the roster's
--- spelling or any name a guest goes by).
function Loot.setRecipient(sid, ref, to, reason, cb)
    cb = cb or noop
    if type(to) ~= "string" or to == "" then
        return fail(cb, Loot.BAD_TO)
    end

    to = clean(bare(to), 64)
    if to == "" then
        return fail(cb, Loot.BAD_TO)
    end

    Loot.forget()
    local d = Loot.session(sid) and Loot.session(sid).byRef[tostring(ref)]
    if d and d.to == to and (d.state == "a" or d.state == "t" or d.state == "g") then
        return fail(cb, Loot.NOTHING)
    end

    return change(sid, ref, "g", to, reason, cb)
end

--- Mark a drop Disenchanted, Banked or Rotted.
function Loot.mark(sid, ref, state, reason, cb)
    cb = cb or noop
    if state ~= "d" and state ~= "b" and state ~= "r" then
        return fail(cb, Loot.BAD_STATE)
    end

    return change(sid, ref, state, nil, reason, cb)
end

--- Delete a wrong entry (it stays, hidden, with its audit trail).
function Loot.delete(sid, ref, reason, cb)
    return change(sid, ref, "x", nil, reason, cb)
end

--- Add a drop the recording missed: def = { item (id, link or text),
--- boss (a place in the raid's sources, default 0), to (optional: Given,
--- else Undistributed) }. Returns ok, why, ref.
function Loot.addDrop(sid, def, reason, cb)
    cb = cb or noop
    def = def or {}

    local ok, why = Loot.ready()
    if not ok then
        return fail(cb, why)
    end

    Loot.forget()
    local S = Loot.session(sid)
    if not S then
        return fail(cb, Loot.NO_SESSION)
    end

    local item = Loot.parseItem(def.item)
    if not item then
        return fail(cb, Loot.BAD_ITEM)
    end

    local boss = def.boss == nil and 0 or tonumber(def.boss)
    if not boss or boss ~= math.floor(boss) or boss < 0 or boss > #S.bosses then
        return fail(cb, Loot.BAD_BOSS)
    end

    local to
    if def.to ~= nil and def.to ~= "" then
        to = clean(bare(def.to), 64)
        if to == "" then
            return fail(cb, Loot.BAD_TO)
        end
    end

    local ref = ns.Config.newDropRef(sid)
    if not ref then
        return fail(cb, Loot.NOT_ON_ROSTER)
    end
    -- A ref is a moment, and no edit or audit entry of it may be stamped
    -- before it: a second drop in the same second is given the next
    -- second's, which is still to come.
    if (refStamp(ref) or 0) > ns.now() then
        return fail(cb, Loot.TOO_SOON)
    end

    local after = { item = item, boss = boss, state = to and "g" or "-", to = to }
    local done, reasonWhy = putEdit(sid, ref, after, nil, reason, cb)

    return done, reasonWhy, ref
end

--- The guild's loot threshold: a quality, 0 (Poor) to 7.
function Loot.setThreshold(quality, cb)
    cb = cb or noop
    quality = tonumber(quality)
    if not quality or quality ~= math.floor(quality) or quality < 0 or quality > 7 then
        return fail(cb, Loot.BAD_QUALITY)
    end

    local ok, why = Loot.ready()
    if not ok then
        return fail(cb, why)
    end

    return ns.Config.put(ns.Config.thresholdKey(), { quality = quality }, function(done, because)
        if done then
            Loot.forget()
        end
        cb(done, because)
    end)
end

-- ---------------------------------------------------------------------
-- Imported corrections (1.1.0, CommunityImport)
-- ---------------------------------------------------------------------

--- What one imported correction of a drop would put, by the rules of the
--- edits above, against the copy as Loot.sessions last read it (the
--- caller checks Loot.ready and calls Loot.forget once, not per drop):
--- state "g" (given, to a name: the roster's spelling or any a guest goes
--- by), "d", "b", "r" or "x" (deleted). Returns the drop's state after
--- and before ({ item, boss, state, to }), or nil and why (Loot.NOTHING:
--- it is so already). Never writes.
function Loot.planEdit(sid, ref, state, to)
    local S = Loot.session(sid)
    if not S then
        return nil, Loot.NO_SESSION
    end

    local d = S.byRef[tostring(ref)]
    if not d then
        return nil, Loot.NO_DROP
    end
    if d.deleted then
        return nil, Loot.DELETED
    end

    if state == "g" then
        to = type(to) == "string" and clean(bare(to), 64) or ""
        if to == "" then
            return nil, Loot.BAD_TO
        end
        if d.to == to and (d.state == "a" or d.state == "t" or d.state == "g") then
            return nil, Loot.NOTHING
        end
    elseif state == "d" or state == "b" or state == "r" or state == "x" then
        to = nil
    else
        return nil, Loot.BAD_STATE
    end

    if state == d.state and to == d.to then
        return nil, Loot.NOTHING
    end

    return { item = d.item, boss = d.boss, state = state, to = to }, stateCopy(d)
end

--- The drop's edit (U) and its audit entry (Z) for that change, as the
--- edits above put them, for one Config.putMany: two { key, item }; or
--- nil when no audit key can be had (our own name not known yet).
function Loot.editEntries(sid, ref, after, before, reason)
    local Config = ns.Config
    local ukey = Config.lootEditKey(sid, ref)
    local zkey = Config.newAuditKey(sid, ref)
    if not ukey or not zkey then
        return nil
    end

    return { ukey, { item = after.item, boss = after.boss, state = after.state, to = after.to } },
        { zkey, { after = stateCopy(after), before = before, reason = clean(reason or "", Config.limits.reason) } }
end

-- ---------------------------------------------------------------------
-- The export
-- ---------------------------------------------------------------------

local RESPONSE = { a = "Master loot", t = "Traded", g = "Raid leader" }

--- A CSV field: quoted when it holds a comma, a quote or a space at
--- an end.
local function field(text)
    text = tostring(text):gsub("[\r\n]", " ")
    if text:find('[,"]') then
        return '"' .. text:gsub('"', '""') .. '"'
    end

    return text
end

--- The site's loot import (/admin/loot): a header row, then one row per
--- drop that has a recipient, as "First Last", dated in UTC. A drop's
--- time is its raid's start plus its place in the list (a drop added
--- later: the moment it was added): the same on every export, so
--- importing twice, or an overlapping range, adds nothing. opts = { sid
--- = one raid, since = server time }. Returns text, { rows, left,
--- nameless } (left: drops without a recipient or deleted; nameless:
--- rows whose item the game hasn't told us the name of).
--- Who else a shown drop was given to before its last edit (the raw
--- record's recipient, and every recipient its audit trail names), as
--- "A, B", or nil when it never had another.
local function formerly(d)
    local seen, out = { [d.to or ""] = true }, {}
    local function add(state)
        local to = type(state) == "table" and state.to or nil
        if to and to ~= "" and not seen[to] and RESPONSE[state.state] then
            seen[to] = true
            out[#out + 1] = to
        end
    end
    add(d.base)
    for _, a in ipairs(d.audits or {}) do
        add(a.before)
        add(a.after)
    end

    return #out > 0 and table.concat(out, ", ") or nil
end

function Loot.export(opts)
    opts = opts or {}

    local lines = { "Date,Player,Item,Item ID,Response,Cost,Boss,Instance" }
    local info = { rows = 0, left = 0, nameless = 0, changed = 0 }
    local list = Loot.sessions()
    for i = #list, 1, -1 do
        local S = list[i]
        if (not opts.sid or opts.sid == S.sid) and (not opts.since or S.created >= opts.since) then
            for index, d in ipairs(S.drops) do
                if RESPONSE[d.state] and d.to then
                    local at = refStamp(d.ref) or (S.created + index - 1)
                    local name, _, known = Loot.itemInfo(d.item)
                    if not known then
                        info.nameless = info.nameless + 1
                        -- The site reads this file: its placeholder stays
                        -- English whatever the language setting.
                        name = "Item " .. tostring(d.item)
                    end
                    local response, was = RESPONSE[d.state], formerly(d)
                    if was then
                        -- The site files an award once per player, item and
                        -- second: an earlier import's award to the one it
                        -- was given before stays there. Say so at review.
                        response = response .. " (was " .. was .. ")"
                        info.changed = info.changed + 1
                    end
                    lines[#lines + 1] = table.concat({
                        date("!%Y-%m-%d %H:%M:%S", at), field(d.to), field(name), d.item, field(response), 0,
                        field(d.bossName or ""), field(S.instanceName or ""),
                    }, ",")
                    info.rows = info.rows + 1
                elseif not d.deleted then
                    info.left = info.left + 1
                end
            end
        end
    end

    return table.concat(lines, "\n"), info
end

