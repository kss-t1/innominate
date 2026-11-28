--[=[---------------------------------------------------------------------
  Store — the data layer the tabs read: the guild roster, and for each
  member the tag Config's shared copy gives them.

  A TAG

    { role = "T" | "H" | "D" | nil, groups = { [id] = true },
      flags = { b = true?, e = true?, m = true?, p = true?, r = true?, x = true?, c = true? } }

  role from the member's role item, groups from the raid groups whose
  member lists hold them, flags from the Guild Master's personal grants
  (b may build raid groups, e may set others' roles, p may post bounties,
  m may manage them, r may set up raid events, x may excommunicate, and
  1.3.5's c may call to arms, kept in an item of its own: Config's J).
  Nothing of it is in the guild itself: on Forever addons can't write
  the guild information or the officer notes, so Config keeps it all,
  replicated between everyone running the addon. Config calls
  Store.retag whenever its items change, and every roster read takes the
  tags afresh. Store.tagBody, the tag as the export writes it, stays
  role, groups and b/e only: docs/14's contract.

  RIGHTS (Store.can)

    editOthers    set others' roles       GM, ranksEdit, an e grant
    build         build raid groups       GM, ranksBuild, a b grant
    raids         set up raid events      GM, ranksRaids, an r grant: events,
                                          the lineup, recording and
                                          correcting attendance, invites
    postBounty    post bounties           GM, ranksBounty, a p grant, or manageBounty
    manageBounty  judge and remove them   GM, ranksBountyMgr, an m grant
    excom         excommunicate           GM, ranksExcom, an x grant
    cta           call to arms (1.3.5)    GM, J's ranks, a c grant (J's names)
    setOwn        set your own role       while the perms allow it, or editOthers
    manage        the Guild Master alone

  Rights are a character's own: an officer's alt has only what its own
  rank and grants give it, whatever its alt link says.

  CHANGES IN LEADERSHIP (the rank history)

  The Guild Master passes the guild on, an officer is demoted, someone
  leaves: what they made while they had the right must stay good on every
  client, and what they make after must not. So an item is judged by its
  author's rank at the moment it was made (Store.canAt, Store.isGMAt,
  Store.memberAt; Config's mayAuthor passes the item's stamp), with the
  perms in force now. Store.can and Store.isGM are the same for now.

  Each read of the roster notes who changed rank, joined or left since
  the last one: a change, { f, r, lo, at }, the rank before and after
  (LEFT for out of the guild), its moment known to lie after lo (the last
  read that saw the old rank) and no later than at (the first that saw
  the new one). Saved per guild (ns.db.cache[guildKey].ranks, by GUID),
  and shared, so a client that was offline, or a first install, knows
  when it happened too:

    H;n^<change>^...          the changes a read just saw, at once
    H;q^<digest>              once a session: "send yours if it differs"
    H;a^<asker>^<digest>^...  an answer: the whole history

  A change two clients saw narrows to where both windows agree. An item
  made inside a window, its last second included, counts as made by
  either rank (nobody can say which).

  Nobody's word can raise a rank, since anyone can send H: a guildmate's
  change counts only where this client could not have seen it itself
  (mergeEntries). Our own reads decide from the moment of the last one
  on; a change a guildmate saw since then decides nothing: our roster is
  asked for again, and what its subject makes meanwhile, if it took a
  rank away, waits for our read (Store.unsettled; Config holds it, and
  decides once our read shows the change, or DOUBT has passed without
  it). The old Guild Master's own client goes by a rank it heard he
  lost, so he can't save over the new one in the meantime. A change
  further back counts only for a time this client was not reading the
  roster (h.watch: a gap between its sessions, or before its first, as
  on a first install), and our own reads still decide from the first one
  after it; or if the Guild Master sent it. Nobody else's word about
  themselves counts.

  A rank moved in Guild Control (the same names in another order) is a
  move: the perms' rank sets saved before it follow their rank to its
  new place (Store.rankSetNow), as the game's own permissions do, and
  the Guild Master's client saves the perms again as laid out now, so a
  client of 1.2.0, which reads them by index, reads the same. Each
  client sees a move in its own reads; only the Guild Master's word adds
  one. A rename moves nothing.

  TEXT

  Store.clean(s, max) is the one cleaner for every free-text field Config
  replicates (bounty targets and notes, the Discord channel, reasons,
  excommunicated names): every client must clean a text to the same
  bytes, or their copies never compare equal. Store.fold(s) is the
  case-fold excommunication keys use: an explicit byte map, never the
  locale's.

  THE ROSTER

  GetNumGuildMembers / GetGuildRosterInfo respect the guild frame's
  "show offline" toggle. With it off a read sees only who is online; so
  each read turns it on for the length of one synchronous call and puts
  it back.

  In a restricted state the client may hand over secret values. A read
  on which a name or a rank is withheld is not taken at all: "can't read
  it" must never pass for "gone", or every right that comes with a rank
  would vanish with it.

  Our own row (matched by GUID) teaches this client its full name
  (ns.learnSelfName), and is this account's record of the character
  (ns.rememberSelf, ForeverGuild.lua): both on every read.

  RAID TEAMS

  Store.groups lists them by name, A to Z (the owner's rule for every
  list of raid teams), the id breaking a tie.
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local Store = {}
ns.Store = Store

local MAX_GROUPS = 10
local MAX_NAME   = 24

-- Roster reads, at most this often unless forced: GUILD_ROSTER_UPDATE
-- arrives in bursts (logins, zone changes) and each read walks the guild.
local READ_GAP = 6

-- A client may fire GUILD_ROSTER_UPDATE for our own "show offline" flip.
-- Taken as news, that is a read, a flip, an echo and another read every
-- READ_GAP seconds forever. Fired inside the flip it is simply ignored;
-- one arriving this soon after a flipping read could be the echo or real
-- news (the server's answer at login, say), so it earns one more look
-- later, and a look that was itself such a second look earns none.
local TOGGLE_ECHO = 0.5

local ROLE_ORDER = { T = 1, H = 2, D = 3 }

-- Roster state, replaced whole by each read.
local members    = {}      -- array, sorted by name
local rosterRevision = 0   -- changes only when visible roster data changes
local authRevision = 0     -- only changes relevant to membership/ranks/author rights
function Store.rosterRevision() return rosterRevision end
function Store.authorizationRevision() return authRevision end
local byName     = {}      -- full name -> member
local byGUID     = {}      -- GUID -> member
local signatures = {}      -- full name -> what a viewer would see, for change detection
local ranksSeen  = {}      -- rank index -> rank name, as the roster reports them

local lastRead             -- GetTime() of the last read, for the debounce
local selfRead     = false    -- our own row has been read this session
local readQueued   = false
local reading      = false    -- inside a read: any roster event is our own flip
local echoUntil    = 0        -- GetTime() until which an event may be our flip's echo
local echoFromLook = false    -- that window was opened by a second look
local lookQueued   = false
local rosterEventQueued = false
local rosterReadSerial = 0
local changedRowsScratch = {}
-- A lightweight raw snapshot for identical GUILD_ROSTER_UPDATE bursts.
-- Keep rank history and activity timestamps even when the UI-derived
-- member arrays need no rebuild. This never persists to SavedVariables.
local lastRows
-- Two private snapshot banks: never overwrite the last accepted read.
local rowBanks = { { pool = {}, rows = {}, present = {}, byGuid = {} }, { pool = {}, rows = {}, present = {}, byGuid = {} } }
-- LITE: the obsolete last-offline age is not used by any active module,
-- UI, permission check, rank history or synchronization path. Avoid
-- calling GetGuildRosterLastOnline for every offline guild member.
-- The authoritative name/GUID/rank/online fields are still read afresh.
local rosterScan = { reads = 0, lastCount = 0, peakCount = 0, ignoredAges = 0 }
function Store.rosterScanStats()
    return rosterScan.reads, rosterScan.lastCount, rosterScan.peakCount, rosterScan.ignoredAges
end
local noteRanks               -- the rank history's part of a read (below)
local lastBuildStats = { reused = 0, created = 0, total = 0 }
function Store.rosterBuildStats()
    return lastBuildStats.reused, lastBuildStats.created, lastBuildStats.total
end

-- ---------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------

--- A string the client gave us that we may look at, or nil.
local function clientString(value)
    if not ns.usable(value) or type(value) ~= "string" then
        return nil
    end

    return value
end

local function deepCopy(value)
    if type(value) ~= "table" then
        return value
    end

    local out = {}
    for k, v in pairs(value) do
        out[k] = deepCopy(v)
    end

    return out
end

--- The members of a numeric set, ascending, as one string of digits.
local function digitsOf(set, from, to)
    local out = {}

    if type(set) == "table" then
        for i = from, to do
            if set[i] then
                out[#out + 1] = tostring(i)
            end
        end
    end

    return table.concat(out)
end

--- Cut a UTF-8 string to at most max characters, never inside one.
local function cutChars(s, max)
    local count = 0

    for i = 1, #s do
        local b = s:byte(i)
        -- Continuation bytes (10xxxxxx) belong to the character before.
        if b < 0x80 or b >= 0xC0 then
            count = count + 1
            if count > max then
                return s:sub(1, i - 1)
            end
        end
    end

    return s
end

--- The one cleaner for replicated free text: the wire's separators
--- (, ^ ~ = |) and [ ] and control characters out, runs of white space
--- made one space, trimmed, cut to max UTF-8 characters and trimmed
--- again. Idempotent: clean(clean(s, n), n) == clean(s, n). Anything not
--- a readable string is "".
function Store.clean(s, max)
    s = clientString(s) or ""

    s = s:gsub("[,%^~=|%[%]%c]", "")
    s = s:gsub("%s+", " ")
    s = s:match("^%s*(.-)%s*$")
    s = cutChars(s, max or 60):match("^(.-)%s*$")

    return s
end

--- A chat message as typed (1.3.6's addon request message): its commas
--- and the like kept, a chat escape's | and control characters taken
--- out, spaces run together, cut to max characters (200 when not given)
--- and to the 255 bytes a whisper holds.
function Store.cleanMessage(s, max)
    s = clientString(s) or ""

    s = s:gsub("[|%c]", " ")
    s = s:gsub("%s+", " ")
    s = s:match("^%s*(.-)%s*$")
    local n = max or 200
    s = cutChars(s, n)
    while #s > 255 do
        n = n - 1
        s = cutChars(s, n)
    end

    return (s:match("^(.-)%s*$"))
end

--- Case-folded for comparing names: ASCII A-Z to a-z, and the two-byte
--- UTF-8 Latin-1 capitals (C3 80 to C3 9E, except C3 97, the
--- multiplication sign) to their small letters. A byte map of its own:
--- string.lower follows the C locale, and two clients must fold a key
--- the same way.
local FOLD_ASCII, FOLD_LATIN = {}, {}
for b = 65, 90 do
    FOLD_ASCII[string.char(b)] = string.char(b + 32)
end
for c = 0x80, 0x9E do
    if c ~= 0x97 then
        FOLD_LATIN[string.char(0xC3, c)] = string.char(0xC3, c + 0x20)
    end
end

function Store.fold(s)
    if type(s) ~= "string" then
        return s
    end

    -- Nothing to fold (most keys): the string itself, nothing made.
    if not s:find("[A-Z\195]") then
        return s
    end

    -- Two pattern passes, not a table and a string per byte (1.4.1).
    -- No capital in the first pattern is a byte of a two-byte letter,
    -- and "\195" followed by a byte of the range is always one letter.
    return (s:gsub("[A-Z]", FOLD_ASCII):gsub("\195[\128-\150\152-\158]", FOLD_LATIN))
end

-- Build the folded sort key only when a member record is constructed.
-- table.sort compares each member many times; lowercasing inside the
-- comparator allocates strings repeatedly on every roster update.
local function byShortName(a, b)
    local x, y = a.sortKey or a.short:lower(), b.sortKey or b.short:lower()
    if x ~= y then
        return x < y
    end

    return a.name < b.name
end

local function byRoleThenName(a, b)
    local x, y = ROLE_ORDER[a.tag.role] or 4, ROLE_ORDER[b.tag.role] or 4
    if x ~= y then
        return x < y
    end

    return byShortName(a, b)
end

-- ---------------------------------------------------------------------
-- Tags
-- ---------------------------------------------------------------------

function Store.emptyTag()
    return { role = nil, groups = {}, flags = {} }
end

--- A tag as one short string: role (or -), group digits, grant letters.
--- "" for no tag. What the export and the change detection compare.
--- Only the b and e grants, on purpose: this is the export's tag format
--- (docs/14), and the bounty and excommunication rights (p, m, x) are
--- not part of it.
function Store.tagBody(tag)
    if type(tag) ~= "table" then
        return ""
    end

    local role   = ROLE_ORDER[tag.role] and tag.role or nil
    local groups = digitsOf(tag.groups, 1, MAX_GROUPS)
    local flags  = type(tag.flags) == "table" and tag.flags or {}
    local grants = (flags.b and "b" or "") .. (flags.e and "e" or "")

    if not role and groups == "" and grants == "" then
        return ""
    end

    return (role or "-") .. groups .. grants
end

local function tagFor(full)
    local Config = ns.Config
    if Config and Config.tagFor then
        return Config.tagFor(full)
    end

    return Store.emptyTag()
end

-- ---------------------------------------------------------------------
-- Settings (Config keeps them; Store reads them)
-- ---------------------------------------------------------------------

function Store.cleanGroupName(name, id)
    name = clientString(name) or ""

    -- On Config's wire ^ separates items, "," an item's values and ~ a
    -- list's, and | starts a chat escape. The wire format leaves out [
    -- and ] as well, and every client must clean a name to the same bytes.
    name = name:gsub("[%^%[%],~|%c]", "")
    name = name:gsub("%s+", " ")
    name = name:match("^%s*(.-)%s*$")
    -- Cutting can leave a space at the new end.
    name = cutChars(name, MAX_NAME):match("^(.-)%s*$")

    if name == "" then
        id = tonumber(id)
        return id and ("Group %d"):format(math.floor(id)) or "Group"
    end

    return name
end

--- The settings before anyone has saved any, and while Config is not
--- loaded yet: no rank has a right beyond the GM's, members set their own
--- role, and there are no raid groups.
local function defaultConfig()
    return {
        present        = false,
        ranksEdit      = {},
        ranksBuild     = {},
        ranksRaids     = {},
        ranksCta       = {},
        ownRole        = true,
        discord        = "#bounties",
        grants         = {},
        groups         = {},
    }
end

--- Config's settings as they stand: a copy.
local function currentConfig()
    local get = ns.Config and ns.Config.get
    local cfg = type(get) == "function" and get() or nil

    return type(cfg) == "table" and cfg or defaultConfig()
end

function Store.copyConfig(cfg)
    return deepCopy(type(cfg) == "table" and cfg or defaultConfig())
end

-- ---------------------------------------------------------------------
-- Roster
-- ---------------------------------------------------------------------

--- What a viewer of this member would see, as one string.
local function signatureOf(m)
    -- Same byte-for-byte signature, without a temporary array per member.
    return tostring(m.rankIndex) .. "\031" .. (m.rankName or "") .. "\031"
        .. tostring(m.level) .. "\031" .. (m.class or "") .. "\031"
        .. (m.online and "1" or "0") .. "\031" .. (m.zone or "") .. "\031"
        .. (m.guid or "") .. "\031" .. Store.tagBody(m.tag)
end

--- Run fn with offline members visible. True as a second result if the
--- setting had to be flipped.
local function withOfflineMembers(fn)
    local previous = GetGuildRosterShowOffline and GetGuildRosterShowOffline()
    local flipped  = false

    if SetGuildRosterShowOffline and previous ~= true then
        SetGuildRosterShowOffline(true)
        flipped = true
    end

    local ok, result = pcall(fn)

    -- Put the player's guild window back the way they left it.
    if flipped and previous ~= nil then
        SetGuildRosterShowOffline(previous)
    end

    if not ok then
        error(result, 0)
    end

    return result, flipped
end

--- A value the client gave us but will not let us look at: a secret, as
--- opposed to nil. The two must never be confused (see readRows).
--- The roster rows. rows.partial: a name or rank was withheld, and taken
--- as it stands the member would leave the roster, or lose their rank
--- and every right that comes with it.
local function readRows()
    local bank = rowBanks[1].rows == lastRows and rowBanks[2] or rowBanks[1]
    local rows, pool, present, byGuid = bank.rows, bank.pool, bank.present, bank.byGuid
    local total = GetNumGuildMembers and GetNumGuildMembers()
    total = ns.usable(total) and tonumber(total) or 0
    local usable, rosterInfo = ns.usable, GetGuildRosterInfo
    -- Classic clients without secret values can use type checks directly.
    -- On restricted clients keep every original secret-value guard.
    local plain = not issecretvalue
    local valueType, toNumber = type, tonumber
    local function stringValue(v)
        if (plain or usable(v)) and valueType(v) == "string" then return v end
    end
    local n, ignored = 0, 0
    local previousCount = #rows
    local membershipChanged = false
    rows.partial = nil

    -- Classic/Forever: choose the fast path once per snapshot, not once
    -- per member. Keep all rows and the same normalized field values.
    if plain then
        for i = 1, total do
            local name, rankName, rankIndex, level, _, zone, _, _, isOnline, _, classFile, _, _, _, _, _, guid = rosterInfo(i)
            if valueType(name) == "string" and name ~= "" then
                n = n + 1
                local r = pool[n]
                if not r then r = {}; pool[n] = r end
                if isOnline == false then ignored = ignored + 1 end
                r.name = name
                r.rankName = valueType(rankName) == "string" and rankName or nil
                r.rankIndex, r.level = toNumber(rankIndex), toNumber(level)
                r.zone = valueType(zone) == "string" and zone or nil
                r.class = valueType(classFile) == "string" and classFile or nil
                local normalizedGUID = valueType(guid) == "string" and guid or nil
                if r.guid ~= normalizedGUID then membershipChanged = true end
                r.guid = normalizedGUID
                r.online = isOnline and true or false
                r.full = nil
                rows[n] = r
            end
        end
    else
        for i = 1, total do
            local name, rankName, rankIndex, level, _, zone, _, _, isOnline, _, classFile, _, _, _, _, _, guid = rosterInfo(i)
            local nameOK, rankOK = usable(name), usable(rankIndex)
            if (name ~= nil and not nameOK) or (rankIndex ~= nil and not rankOK) then
                rows.partial = true
            end
            if nameOK and valueType(name) == "string" and name ~= "" then
                local onlineOK = usable(isOnline)
                if onlineOK and not isOnline then ignored = ignored + 1 end
                n = n + 1
                local r = pool[n]
                if not r then r = {}; pool[n] = r end
                r.name = name
                r.rankName = stringValue(rankName)
                r.rankIndex = rankOK and toNumber(rankIndex) or nil
                r.level = usable(level) and toNumber(level) or nil
                r.zone = stringValue(zone)
                local normalizedGUID = stringValue(guid)
                if r.guid ~= normalizedGUID then membershipChanged = true end
                r.class, r.guid = stringValue(classFile), normalizedGUID
                r.online = onlineOK and isOnline and true or false
                r.full = nil
                rows[n] = r
            end
        end
    end
    -- Rebuild the GUID presence set only when this bank changed identity
    -- or size. Unchanged members need no hash-table clearing/reinsertion.
    -- A reused pool row beyond the previous logical length is covered by
    -- the count check; duplicates are still represented as a set.
    if membershipChanged or n ~= previousCount then
        for guid in pairs(present) do present[guid] = nil end
        for guid in pairs(byGuid) do byGuid[guid] = nil end
        bank.uniqueGUIDs = true
        for i = 1, n do
            local row = rows[i]
            local guid = row.guid
            if guid then
                if byGuid[guid] then bank.uniqueGUIDs = false end
                present[guid], byGuid[guid] = true, row
            else
                bank.uniqueGUIDs = false
            end
        end
    end
    for i = #rows, n + 1, -1 do rows[i] = nil end
    -- Release obsolete records after a guild shrinks; bound retained memory.
    for i = #pool, n + 64, -1 do pool[i] = nil end
    rows.present = present
    rows.byGuid, rows.uniqueGUIDs = byGuid, bank.uniqueGUIDs
    rosterScan.reads = rosterScan.reads + 1
    rosterScan.ignoredAges = rosterScan.ignoredAges + ignored
    rosterScan.lastCount = n
    if n > rosterScan.peakCount then rosterScan.peakCount = n end
    return rows
end

local function clearRoster()
    local had = #members > 0
    lastRows = nil

    members, byName, signatures, ranksSeen = {}, {}, {}, {}
    byGUID = {}
    ns.Realms.index(byName)

    if had then
        rosterRevision = rosterRevision + 1
        authRevision = authRevision + 1
        ns.notify()
    end
end

--- secondLook: this read is the one more look an event in the echo
--- window earned (see TOGGLE_ECHO).
local function readRoster(secondLook)
    lastRead = GetTime()
    rosterReadSerial = rosterReadSerial + 1

    if IsInGuild and not IsInGuild() then
        clearRoster()

        return
    end

    local snapshotStart = ns.Performance.begin()
    reading = true
    local ok, rows, flipped = pcall(withOfflineMembers, readRows)
    reading = false
    ns.Performance.finish("Roster snapshot", snapshotStart)

    if not ok then
        error(rows, 0)
    end

    if flipped then
        echoUntil    = GetTime() + TOGGLE_ECHO
        echoFromLook = secondLook and true or false
    end

    -- No rows while in a guild: the client has not loaded the roster yet.
    -- Keep what we had rather than announce that everyone left.
    if #rows == 0 then
        lastRows = nil
        return
    end

    -- Something on this read was withheld (a secret value, in a
    -- restricted state): keep the last full read, as above, and emit no
    -- changes. The next read that sees everything goes through as usual.
    if rows.partial then
        lastRows = nil
        return
    end

    local myGUID  = ns.myGUID()
    local changed = false

    -- Our own row carries our full name, surname and all; and it is this
    -- account's record of the character, taken afresh on every read
    -- whether or not the name is new (a level, a class, the guild).
    -- A unique GUID index is already built by the private snapshot bank.
    -- Preserve the original order for incomplete/duplicate GUID snapshots.
    local function remember(r)
        if ns.learnSelfName(r.name) then changed = true end
        selfRead = true
        if ns.rememberSelf(r) then changed = true end
    end
    if myGUID and rows.uniqueGUIDs then
        local own = rows.byGuid[myGUID]
        if own then remember(own) end
    elseif myGUID then
        for _, r in ipairs(rows) do
            if r.guid == myGUID then remember(r) end
        end
    end

    -- A roster update with unchanged member identities and rank indices
    -- only changes visible fields (online, zone, level, offline days).
    -- Update those records in place: no full roster rebuild, sorting,
    -- Realms.index, tag allocation or GUID index reconstruction. Rank
    -- history still observes every read and detects changed guild rank
    -- layouts, preserving permission checks. The shortcut is deliberately
    -- conservative: reordered rows, missing names, duplicates, guild
    -- changes and rank changes always use the full safe path.
    local compareStart = ns.Performance.begin()
    local oldRows = lastRows
    local stable = oldRows and #oldRows == #rows and #members > 0
        and ns.Realms.stats.duplicates == 0
    local same = stable
    local changedRows, changedCount = changedRowsScratch, 0
    if stable then
        for i = 1, #rows do
            local a, b = rows[i], oldRows[i]
            local m = b.full and byName[b.full]
            if not m or m.guid ~= a.guid or a.name ~= b.name
                or a.rankName ~= b.rankName or a.rankIndex ~= b.rankIndex
                or a.guid ~= b.guid then
                stable, same = false, false
                break
            end
            a.full = b.full
            if a.level ~= b.level or a.zone ~= b.zone or a.online ~= b.online
                or a.class ~= b.class then
                same = false
                changedCount = changedCount + 1
                changedRows[changedCount] = a
            end
        end
    end

    -- WoW may reorder guild roster rows when members change online/zone.
    -- If the first positional check failed, recognize the same members by
    -- unique GUID before taking the expensive full rebuild path. Only use
    -- the shortcut with complete, unique identities and unchanged ranks.
    -- Missing/duplicate GUIDs and any actual membership/rank change still
    -- follow the safe full rebuild and historical permission checks.
    if not stable and oldRows and #oldRows == #rows and #members > 0
        and ns.Realms.stats.duplicates == 0 then
        local previousByGuid = oldRows.byGuid
        if oldRows.uniqueGUIDs and rows.uniqueGUIDs then
            stable, same = true, true
            changedCount = 0
            for _, current in ipairs(rows) do
                local prior = current.guid and previousByGuid[current.guid]
                local priorMember = prior and prior.full and byName[prior.full]
                if not priorMember or priorMember.guid ~= current.guid
                    or current.name ~= prior.name or current.rankIndex ~= prior.rankIndex
                    or current.rankName ~= prior.rankName then
                    stable, same = false, false
                    break
                end
                current.full = prior.full
                if current.level ~= prior.level or current.zone ~= prior.zone
                    or current.online ~= prior.online or current.class ~= prior.class
                    then
                    same = false
                    changedCount = changedCount + 1
                    changedRows[changedCount] = current
                end
            end
        end
    end

    ns.Performance.finish("Roster compare", compareStart)
    if stable then
        lastRows = rows
        local started = ns.Performance.begin()
        if not same then
            for i = 1, changedCount do
                local r = changedRows[i]
                local m = byName[r.full]
                if m.level ~= r.level or m.zone ~= r.zone or m.online ~= r.online
                    or m.class ~= r.class then
                    m.level, m.zone, m.online = r.level, r.zone, r.online
                    m.class = r.class
                    local sig = signatureOf(m)
                    if sig ~= signatures[m.name] then
                        signatures[m.name] = sig
                        changed = true
                    end
                end
            end
        end
        for k in pairs(changedRows) do changedRows[k] = nil end
        ns.Performance.finish("Roster incremental", started)
        if ns.Activity then
            local activityStart = ns.Performance.begin()
            ns.Activity.recordRoster(members)
            ns.Performance.finish("Roster activity", activityStart)
        end
        local startHistory = ns.Performance.begin()
        if noteRanks(byName, byGUID, rows.present) then
            changed = true
            authRevision = authRevision + 1
        end
        ns.Performance.finish("Roster rank history", startHistory)
        if changed then rosterRevision = rosterRevision + 1; ns.notify() end
        return
    end

    for k in pairs(changedRows) do changedRows[k] = nil end
    local startResolve = ns.Performance.begin()
    local list, map, sigs, ranks, nextGUID = {}, {}, {}, {}, {}
    local Realms = ns.Realms
    local idsStart = ns.Performance.begin()
    local ids = Realms.learnIds(rows)
    ns.Performance.finish("Roster realm IDs", idsStart)
    local dropped, duplicateGUID = 0, false
    local buildStart = ns.Performance.begin()
    local reused, created = 0, 0

    for _, r in ipairs(rows) do
        -- As the game hands it: bare for our own server (Realms.rowName).
        local full = Realms.rowName(r.name, r.guid, ids)
        -- Cache the resolved full name on this transient snapshot. A
        -- later status-only update can safely use the existing index.
        r.full = full

        if full and map[full] then
            dropped = dropped + 1
        end

        if full and not map[full] then
            -- Reuse a complete unchanged record even on the full-build
            -- path (join, rank change, reordered roster). This avoids
            -- rebuilding 200+ records, signatures and sort keys when one
            -- guildmate changes rank. NEVER mutate a previous rank record:
            -- noteRanks uses the old GUID index as its before-image.
            local prev = (r.guid and byGUID[r.guid]) or byName[full]
            local eligible = prev and prev.name == full and prev.guid == r.guid
            local intact = eligible and prev.rankIndex == r.rankIndex
                and prev.rankName == r.rankName and prev.level == r.level
                and prev.class == r.class and prev.online == r.online
                and prev.zone == r.zone
            local m, sig
            if intact then
                m = prev
                sig = signatures[full] or signatureOf(prev)
                reused = reused + 1
            else
                local tag = eligible and prev.tag or tagFor(full)
                local short = eligible and prev.short or ns.shortName(full)
                m = {
                    name      = full,
                    short     = short,
                    sortKey   = (eligible and prev.sortKey) or short:lower(),
                    rankIndex = r.rankIndex,
                    rankName  = r.rankName,
                    level     = r.level,
                    class     = r.class,
                    online    = r.online,
                    zone      = r.zone,
                    guid      = r.guid,
                    tag       = tag,
                }
                sig = signatureOf(m)
                created = created + 1
            end

            list[#list + 1] = m
            map[full]       = m
            if m.guid then
                if nextGUID[m.guid] then duplicateGUID = true end
                nextGUID[m.guid] = m
            end
            sigs[full]      = sig

            if sig ~= signatures[full] then
                changed = true
            end

            if r.rankIndex and r.rankName then
                ranks[r.rankIndex] = r.rankName
            end
        end
    end

    ns.Performance.finish("Roster build", buildStart)
    lastBuildStats = { reused = reused, created = created, total = #list }
    -- Someone left: every remaining name matched, but there are fewer.
    if #list ~= #members then
        changed = true
    end

    local sortStart = ns.Performance.begin()
    local sameNames = #list == #members
    if sameNames then
        for i = 1, #members do
            if not map[members[i].name] then sameNames = false; break end
        end
    end
    if sameNames then
        for i = 1, #members do list[i] = map[members[i].name] end
    else
        table.sort(list, byShortName)
    end
    ns.Performance.finish("Roster sort", sortStart)

    -- Retain the previous name index to decide whether rebuilding the
    -- cross-realm name maps can make any difference. Rank, online and
    -- level changes never affect the canonical-name mapping.
    local oldNames = byName
    local namesChanged = #list ~= #members or not Realms.ready()
    local authChanged = #list ~= #members
    if not namesChanged then
        for full in pairs(map) do
            if not oldNames[full] then
                namesChanged = true
                authChanged = true
                break
            end
        end
    end
    members, byName, signatures, ranksSeen = list, map, sigs, ranks
    lastRows = rows
    -- Activity uses the existing full roster read; no extra guild request.
    if ns.Activity then ns.Activity.recordRoster(list) end

    -- Two rows under one full name: the game handed two members of one
    -- name without their servers. The first is kept; /fg comms counts it.
    Realms.stats.duplicates = dropped

    local before = byGUID
    byGUID = nextGUID
    if duplicateGUID then
        byGUID = {}
        for _, m in pairs(map) do
            if m.guid then byGUID[m.guid] = m end
        end
    end

    -- Names, and the servers the guild is on, for Realms.canonical and
    -- Realms.key. A name two members now share moves Config's keys.
    if namesChanged then
        local indexStart = ns.Performance.begin()
        if Realms.index(map) then
            changed = true
            authChanged = true
        end
        ns.Performance.finish("Roster realm index", indexStart)
    end
    ns.Performance.finish("Roster derived", startResolve)

    -- Who changed rank, joined or left since the last read, and a rank
    -- moved in Guild Control: the rank history (CHANGES IN LEADERSHIP).
    -- Every row's GUID goes along, a row left out above included: that
    -- member is still in the guild.
    local present = rows.present
    local startHistory = ns.Performance.begin()
    if noteRanks(map, before, present) then
        changed = true
        authChanged = true
    end
    ns.Performance.finish("Roster rank history", startHistory)
    if authChanged then authRevision = authRevision + 1 end

    if changed then
        rosterRevision = rosterRevision + 1
        ns.notify()
    end
end

--- Every member's tag taken afresh from Config. Config calls this after
--- its items change, and notifies the window itself.
function Store.retag()
    for _, m in ipairs(members) do
        m.tag = tagFor(m.name)
        signatures[m.name] = signatureOf(m)
    end
end

function Store.requestRosterIfStale(age)
    if selfRead and #members > 0 and lastRead
        and GetTime() - lastRead < (tonumber(age) or 60) then
        return false
    end
    Store.requestRoster()
    return true
end

function Store.requestRoster()
    if C_GuildInfo and C_GuildInfo.GuildRoster then
        C_GuildInfo.GuildRoster()
    elseif GuildRoster then
        GuildRoster()
    end
end

function Store.refresh(force)
    if not force and lastRead and GetTime() - lastRead < READ_GAP then
        if not readQueued then
            readQueued = true
            ns.Performance.after("Timer Store:852", READ_GAP - (GetTime() - lastRead), function()
                local function run()
                    readQueued = false
                    -- Recheck debounce after any intervening authoritative read.
                    ns.Performance.call("Roster deferred refresh", Store.refresh)
                end
                if ns.Config and ns.Config.scheduleFrameWork then
                    ns.Config.scheduleFrameWork(run, "roster")
                else run() end
            end)
        end

        return
    end

    local started = ns.Performance.begin()
    readRoster()
    ns.Performance.finish("Roster", started)
end

--- Has our own roster row (by GUID) been read this session? Our full
--- name, and this account's record of the character, are known from then.
function Store.selfRead()
    return selfRead
end

function Store.members()
    -- A copy of the array (the records are shared): callers sort it.
    local out = {}
    for i, m in ipairs(members) do
        out[i] = m
    end

    return out
end

--- A name without its server: "Malietho Solin-CAMWOWUS1Realm2PvP" -> "Malietho Solin".
function Store.bare(name)
    return ns.Realms.bare(name)
end

--- The name as this client's roster has it (Realms.canonical). A name
--- from another internal server carries that server's name; one this
--- client holds without the roster's server (a name from an item, typed,
--- or spelt another way) is matched by the character's name alone, as
--- long as only one member has that name. Anything else is returned as
--- it came.
function Store.canonical(name)
    name = clientString(name)
    if not name then
        return name
    end

    return ns.Realms.canonical(name)
end

function Store.member(fullName)
    fullName = clientString(fullName)

    return fullName and byName[Store.canonical(fullName)] or nil
end

--- The member whose roster row carries this GUID, or nil.
function Store.memberByGUID(guid)
    guid = clientString(guid)

    return guid and byGUID[guid] or nil
end

function Store.ranks()
    local out = {}
    local n   = GuildControlGetNumRanks and GuildControlGetNumRanks()
    n = ns.usable(n) and tonumber(n) or 0

    if n > 0 and GuildControlGetRankName then
        for i = 1, n do
            -- GuildControl ranks are 1-based; the roster's are 0-based.
            local name = clientString(GuildControlGetRankName(i))
            if not name or name == "" then
                name = ranksSeen[i - 1] or L["Rank %d"]:format(i - 1)
            end

            out[#out + 1] = { index = i - 1, name = name }
        end

        return out
    end

    for i = 0, 9 do
        if ranksSeen[i] then
            out[#out + 1] = { index = i, name = ranksSeen[i] }
        end
    end

    return out
end

function Store.config()
    -- A copy: drafts edit what they get, and that must never reach the
    -- settings Config holds.
    return Store.copyConfig(currentConfig())
end

function Store.tagOf(fullName)
    local m = Store.member(fullName)
    if m then
        return deepCopy(m.tag)
    end

    -- Not on the roster we have (yet): Config may still know them.
    fullName = clientString(fullName)
    if fullName then
        return tagFor(ns.fullName(fullName))
    end

    return Store.emptyTag()
end

--- Where the roles and groups shown come from: "shared" with when the
--- newest of them was changed and by whom, or "none" while this client
--- is still finding out (no copy saved, and the guild not heard from).
function Store.source()
    local Config = ns.Config
    if not (Config and Config.synced and Config.synced()) then
        return "none", nil, nil
    end

    local newest = Config.stamps().newest

    return "shared", newest and newest.t, newest and newest.by
end

--- The raid groups, { id, size, visible, name } each, by name A to Z
--- (case-folded), the id breaking a tie: the owner's rule for every list
--- of raid teams. Hidden ones only with includeHidden.
function Store.groups(includeHidden)
    local cfg = currentConfig()
    local out = {}

    for n = 1, MAX_GROUPS do
        local g = cfg.groups[n]
        if g and (includeHidden or g.visible) then
            out[#out + 1] = { id = n, size = g.size, visible = g.visible, name = g.name }
        end
    end

    table.sort(out, function(a, b)
        local x, y = Store.fold(a.name or ""), Store.fold(b.name or "")
        if x ~= y then
            return x < y
        end

        return a.id < b.id
    end)

    return out
end

--- The members of raid group id who are on the roster, by role then name.
function Store.groupMembers(id)
    id = tonumber(id)
    local out = {}

    local g = id and ns.Config and ns.Config.groupView and ns.Config.groupView(id)
    if g then
        for name in pairs(g.members) do
            local m = byName[name]
            if m then
                out[#out + 1] = m
            end
        end
    end

    table.sort(out, byRoleThenName)

    return out
end

-- ---------------------------------------------------------------------
-- The rank history (CHANGES IN LEADERSHIP in the header)
-- ---------------------------------------------------------------------

local LEFT          = -1            -- the "rank" of someone out of the guild
local KEEP_CHANGES  = 8             -- a member's newest changes, kept
local KEEP_LEFT     = 400 * 86400   -- a departed member's, kept this long after they left
local KEEP_WATCH    = 200           -- our reading sessions kept (h.watch); before them counts as unwatched
local DOUBT         = 60            -- seconds a newer change a guildmate saw holds off our own read
local GRACE         = 120           -- an item made this long before a session's last read had time to reach it
local ASK_AFTER     = 5             -- after the session's first read, ask the guild for its history
local ASK_TRIES     = 12            -- ...looking again this often for someone to ask
local ANSWER_STEP   = 3             -- seconds between answerers, by their place
local ANSWER_PLACES = 4             -- from this place on, a client answers only if nobody else has
local MAX_ENTRIES   = 3000          -- in one message: past any guild's history

-- 1.10.0: history H messages may carry thousands of rank transitions.
-- An ordinary short rank change remains synchronous for prompt security;
-- full-history answers/digests are processed in a single ordered worker.
-- The received wire format, permission checks and merge rules stay intact.
local historyAsync = { jobs = {}, active = nil, sliceAt = 0, yieldOK = false }
function historyAsync.checkpoint()
    if not historyAsync.yieldOK then return end
    local now = (type(debugprofilestop) == "function" and debugprofilestop()) or GetTime() * 1000
    if now - historyAsync.sliceAt >= 0.25 then
        coroutine.yield()
        historyAsync.sliceAt = (type(debugprofilestop) == "function" and debugprofilestop()) or GetTime() * 1000
    end
end

local loose                         -- outside a known guild: this session's alone
local checked   = setmetatable({}, { __mode = "k" })   -- history tables cleaned this session
local nameIndex, nameIndexOf        -- members by name without server, and for which table
local asked     = false             -- this session has asked the guild for its history
local pendingHistory = {}           -- asker (our spelling) -> { theirs = digest, since }
local answeredAt = {}               -- asker -> GetTime() an answer to them was last heard
local toldBack  = {}                -- answerers we sent what we knew beyond their answer
local lastNoted                     -- server time of this session's last read
local watching  = false             -- this session's reads have a span in h.watch
local heardOf   = {}                -- GUID -> a change a guildmate saw since our last read (never saved)

local function byAt(a, b)
    if a.at ~= b.at then
        return a.at < b.at
    end

    return (a.lo or 0) < (b.lo or 0)
end

local function int(v, lo, hi)
    v = tonumber(v)

    return (v and v == math.floor(v) and v >= lo and v <= hi) and v or nil
end

--- A change as kept, or nil: { f, r, lo, at }, the rank before and
--- after (LEFT for out of the guild), both as the ranks were laid out at
--- at, and the moment known only to lie after lo and no later than at.
local function cleanChange(c)
    if type(c) ~= "table" then
        return nil
    end

    local f, r = int(c.f, LEFT, 255), int(c.r, LEFT, 255)
    local lo, at = int(c.lo, 0, 2 ^ 31), int(c.at, 1, 2 ^ 31)
    if not (f and r and lo and at) or f == r or lo > at then
        return nil
    end

    return { f = f, r = r, lo = lo, at = at }
end

--- A rank move as kept, or nil: { p = { [old index] = new index }, lo,
--- at }, every index of the layout before it named once.
local function cleanMove(mv)
    if type(mv) ~= "table" or type(mv.p) ~= "table" then
        return nil
    end

    local lo, at = int(mv.lo, 0, 2 ^ 31), int(mv.at, 1, 2 ^ 31)
    if not (lo and at) or lo > at then
        return nil
    end

    local p, taken = {}, {}
    for old, new in pairs(mv.p) do
        old, new = int(old, 0, 255), int(new, 0, 255)
        if not (old and new) or taken[new] then
            return nil
        end
        p[old], taken[new] = new, true
    end

    return next(p) ~= nil and { p = p, lo = lo, at = at } or nil
end

--- SavedVariables are a file anyone can edit: once a session, keep only
--- what reads right, and forget whoever left the guild long ago.
local function cleanHistory(h)
    local now = ns.now()
    local kept = {}

    for guid, e in pairs(type(h.members) == "table" and h.members or {}) do
        if type(guid) == "string" and type(e) == "table" then
            local ch = {}
            for _, c in ipairs(type(e.ch) == "table" and e.ch or {}) do
                c = cleanChange(c)
                if c then
                    ch[#ch + 1] = c
                end
            end
            table.sort(ch, byAt)
            while #ch > KEEP_CHANGES do
                table.remove(ch, 1)
            end

            local last = ch[#ch]
            if not (last and last.r == LEFT and now - last.at > KEEP_LEFT) then
                local r = int(e.r, LEFT, 255)
                kept[guid] = {
                    name = type(e.name) == "string" and e.name or nil,
                    r = r, seen = int(e.seen, 0, 2 ^ 31) or 0, ch = ch,
                    first = r and int(e.first, 0, 2 ^ 31) or nil,
                }
            end
        end
    end

    -- Our reading sessions: whole, in order, overlaps joined.
    local watch = {}
    for _, s in ipairs(type(h.watch) == "table" and h.watch or {}) do
        local from, to = type(s) == "table" and int(s.from, 0, 2 ^ 31), type(s) == "table" and int(s.to, 0, 2 ^ 31)
        if from and to and from <= to and now - to <= KEEP_LEFT then
            watch[#watch + 1] = { from = from, to = to }
        end
    end
    table.sort(watch, function(a, b) return a.from < b.from end)
    local joined = {}
    for _, s in ipairs(watch) do
        local prev = joined[#joined]
        if prev and s.from <= prev.to then
            prev.to = math.max(prev.to, s.to)
        else
            joined[#joined + 1] = s
        end
    end
    while #joined > KEEP_WATCH do
        table.remove(joined, 1)
    end
    h.watch = joined

    local moves = {}
    for _, mv in ipairs(type(h.moves) == "table" and h.moves or {}) do
        mv = cleanMove(mv)
        if mv then
            moves[#moves + 1] = mv
        end
    end
    table.sort(moves, byAt)

    local layout = nil
    if type(h.layout) == "table" then
        layout = {}
        for i = 0, 255 do
            if type(h.layout[i]) ~= "string" then
                break
            end
            layout[i] = h.layout[i]
        end
    end

    h.members, h.moves, h.layout = kept, moves, layout
    h.layoutSeen = int(h.layoutSeen, 0, 2 ^ 31)
    nameIndex = nil
end

--- This guild's rank history, as saved (ns.db.cache[guildKey].ranks):
---   members[GUID] = { name, r, seen, first, ch = { change, ... } }: the
---     rank our last read saw (r, at seen, as laid out then), when our
---     reads first saw them (first), the full name with its server (for
---     someone who left), and the changes, oldest first
---   moves = { move, ... }, layout = { [index] = rank name }, layoutSeen
---   watch = { { from, to }, ... }: when this client was reading the
---     roster, a span a session, oldest first
local function history()
    local key   = ns.guildKey and ns.guildKey()
    local cache = ns.db and ns.db.cache
    local h

    if key and type(cache) == "table" then
        local entry = cache[key]
        if type(entry) ~= "table" then
            entry = {}
            cache[key] = entry
        end
        if type(entry.ranks) ~= "table" then
            entry.ranks = {}
        end
        h = entry.ranks
    else
        loose = loose or {}
        h = loose
    end

    if not checked[h] then
        checked[h] = true
        cleanHistory(h)
    end

    return h
end

--- Index i, as the ranks were laid out at t, as they are laid out now:
--- every rank move since applied in turn.
local function forward(h, i, t)
    if i == nil or i == LEFT then
        return i
    end

    for _, mv in ipairs(h.moves) do
        if mv.at > t then
            i = mv.p[i] or i
        end
    end

    return i
end

--- Index i of today's layout, as the ranks were laid out at t.
local function backward(h, i, t)
    if i == nil or i == LEFT then
        return i
    end

    for n = #h.moves, 1, -1 do
        local mv = h.moves[n]
        if mv.at > t then
            for old, new in pairs(mv.p) do
                if new == i then
                    i = old
                    break
                end
            end
        end
    end

    return i
end

--- The history of name: the entry, the roster row if on it, and the
--- GUID. A name with its server is only that server's member (spelt any
--- way), never a namesake on another server; someone who left is found
--- by the name and server they had, or by the name alone when only one
--- entry has it.
local function entryOf(h, name)
    if type(name) ~= "string" then
        return nil, nil, nil
    end

    local Realms = ns.Realms
    local m = (Realms.serverOf(name) == nil or Realms.onRoster(name)) and Store.member(name) or nil
    if m then
        return m.guid and h.members[m.guid] or nil, m, m.guid
    end

    if nameIndexOf ~= h or not nameIndex then
        nameIndex, nameIndexOf = {}, h
        for guid, e in pairs(h.members) do
            if e.name then
                local b = Realms.bare(e.name)
                nameIndex[b] = nameIndex[b] or {}
                table.insert(nameIndex[b], guid)
            end
        end
        -- The same order on every client, whatever pairs() walks in.
        for _, list in pairs(nameIndex) do
            table.sort(list)
        end
    end

    local list = nameIndex[Realms.bare(name)] or {}
    local server = Realms.serverOf(name)
    if server then
        for _, guid in ipairs(list) do
            local e = h.members[guid]
            local theirs = e and Realms.serverOf(e.name)
            if theirs and Realms.fold(theirs) == Realms.fold(server) then
                return e, byGUID[guid], guid
            end
        end
    end
    if #list == 1 then
        return h.members[list[1]], byGUID[list[1]], list[1]
    end

    return nil, nil, nil
end

--- A change a guildmate saw since our last read, still waiting for our
--- own read to show it, if it took a rank away (a demotion, or leaving);
--- else nil.
local function lowering(c)
    if not c or math.floor(ns.now()) - c.heard >= DOUBT then
        return nil
    end
    if c.r == LEFT or (c.f ~= LEFT and c.r > c.f) then
        return c
    end

    return nil
end

--- The ranks name may have held at server time t, as the ranks are laid
--- out now: one, or two across a change whose moment is known only to
--- lie between two reads, its last second included (either counts).
--- LEFT: out of the guild. nil: nothing is known of them (not on the
--- roster, no history). Our own reads decide from the moment of the last
--- one on: what a guildmate saw since decides nothing (observe), except
--- on our own character's client, which goes by a rank it heard it lost.
local function ranksAt(name, t)
    local h = history()
    local e, m, guid = entryOf(h, name)

    local myGUID = ns.myGUID and ns.myGUID()
    local down = guid and guid == myGUID and lowering(heardOf[guid])
    if down and t > down.lo then
        return { forward(h, down.r, down.at) }
    end

    if not e or #e.ch == 0 then
        if m then
            return { m.rankIndex }
        end

        return e and e.r and { forward(h, e.r, e.seen) } or nil
    end

    local ch = e.ch
    if e.r and t > e.seen then
        return { forward(h, e.r, e.seen) }
    end

    for n = #ch, 1, -1 do
        local c = ch[n]
        if t > c.at then
            return { forward(h, c.r, c.at) }
        elseif t > c.lo or t == c.at then
            return { forward(h, c.f, c.at), forward(h, c.r, c.at) }
        end
    end

    return { forward(h, ch[1].f, ch[1].at) }
end

--- The change in e that c is another client's sight of (the same ranks,
--- their windows overlapping), narrowed to where both windows agree:
--- "narrowed", or "same" if it already was; nil if e has none. Narrowing
--- only ever takes a rank away from a window, so anyone's word will do.
local function narrowInto(e, c)
    for _, x in ipairs(e.ch) do
        if x.f == c.f and x.r == c.r then
            if x.lo == c.lo and x.at == c.at then
                return "same"
            end
            local lo, at = math.max(x.lo, c.lo), math.min(x.at, c.at)
            if lo < at then
                if lo == x.lo and at == x.at then
                    return "same"
                end
                x.lo, x.at = lo, at
                table.sort(e.ch, byAt)

                return "narrowed"
            end
        end
    end

    return nil
end

--- Merge change c into entry e: narrowed into the same change (above),
--- or added. True if e changed.
local function addChange(e, c)
    local how = narrowInto(e, c)
    if how then
        return how == "narrowed"
    end

    e.ch[#e.ch + 1] = c
    table.sort(e.ch, byAt)
    while #e.ch > KEEP_CHANGES do
        table.remove(e.ch, 1)
    end

    return true
end

--- Our read sees rank for entry e (GUID guid): a change since what we
--- knew is recorded (and returned), narrowed by what a guildmate saw of
--- it. Unless a guildmate saw it the other way round lately (doubt, the
--- second result): the roster we read may still lag behind theirs, so
--- this read is not taken for them, and the roster is asked for again.
--- Past DOUBT our read stands, and what they said is forgotten.
local function observe(h, e, guid, rank, now)
    local heard = heardOf[guid]
    if heard then
        if forward(h, heard.r, heard.at) == rank then
            heardOf[guid] = nil
        elseif now - heard.heard < DOUBT then
            return nil, true
        else
            heardOf[guid], heard = nil, nil
        end
    end

    local cur = e.r
    if #h.moves > 0 then cur = forward(h, cur, e.seen) end
    if not e.first then
        e.first = now
    end
    if cur == nil or rank == cur then
        e.r, e.seen = rank, now

        return nil, false
    end

    local c = { f = cur, r = rank, lo = e.seen, at = now }
    if heard and forward(h, heard.f, heard.at) == cur and math.max(c.lo, heard.lo) < math.min(c.at, heard.at) then
        c.lo, c.at = math.max(c.lo, heard.lo), math.min(c.at, heard.at)
    end
    addChange(e, c)
    e.r, e.seen = rank, now

    return c, false
end

--- A change as sent: "m,<GUID>,<f>,<r>,<lo>,<at>", and ",<name>" for
--- someone who left (the name is how their items name them).
local function memberText(guid, c, name)
    local text = ("m,%s,%d,%d,%d,%d"):format(guid, c.f, c.r, c.lo, c.at)

    return name and (text .. "," .. name) or text
end

--- A rank move as sent: "l,<lo>,<at>,<old>:<new>/..." by old index.
local function moveText(mv)
    local pairsOf = {}
    for old, new in pairs(mv.p) do
        pairsOf[#pairsOf + 1] = ("%d:%d"):format(old, new)
    end
    table.sort(pairsOf)

    return ("l,%d,%d,%s"):format(mv.lo, mv.at, table.concat(pairsOf, "/"))
end

--- The whole history as sent, and its digest (without the names, which
--- two clients may spell apart): every client holding the same changes
--- has the same one.
local function entries()
    local h = history()
    local list, bare = {}, {}

    local guids = {}
    local scanned = 0
    for guid in pairs(h.members) do
        guids[#guids + 1] = guid
        scanned = scanned + 1
        if scanned % 8 == 0 then historyAsync.checkpoint() end
    end
    historyAsync.checkpoint()
    local sortStarted = ns.Performance.begin()
    table.sort(guids)
    ns.Performance.finish("History H sort GUIDs", sortStarted)
    historyAsync.checkpoint()

    for rankIndex, guid in ipairs(guids) do
        historyAsync.checkpoint()
        local e = h.members[guid]
        if e then
            local last = e.ch[#e.ch]
            local name = (last and last.r == LEFT) and e.name or nil
            for n, c in ipairs(e.ch) do
                local encoded = memberText(guid, c)
                bare[#bare + 1] = encoded
                list[#list + 1] = name and (encoded .. "," .. name) or encoded
                historyAsync.checkpoint()
            end
        end
    end
    for _, mv in ipairs(h.moves) do
        historyAsync.checkpoint()
        local encoded = moveText(mv)
        list[#list + 1] = encoded
        bare[#bare + 1] = encoded
    end

    historyAsync.checkpoint()
    local sortStarted = ns.Performance.begin()
    table.sort(bare)
    ns.Performance.finish("History H sort digest", sortStarted)
    historyAsync.checkpoint()
    -- Same DJB2 digest and same wire format. Three bytes at a time:
    -- the largest intermediate is below 2^53 even on Lua 5.1 doubles.
    local d, chars = 5381, 0
    local byte = string.byte
    for _, text in ipairs(bare) do
        local len = #text
        local i = 1
        while i + 2 <= len do
            local a, b, c = byte(text, i, i + 2)
            d = (d * 35937 + a * 1089 + b * 33 + c) % 4294967296
            i, chars = i + 3, chars + 3
            if chars >= 48 then chars = 0; historyAsync.checkpoint() end
        end
        while i <= len do
            d = (d * 33 + byte(text, i)) % 4294967296
            i, chars = i + 1, chars + 1
        end
        d = (d * 33 + 10) % 4294967296
        chars = chars + 1
        if chars >= 48 then chars = 0; historyAsync.checkpoint() end
    end

    return list, ("%04x%04x"):format(math.floor(d / 65536), math.floor(d % 65536))
end

local function sendHistory(payload, urgent)
    local comms = ns.Comms
    if not (comms and comms.sendLarge) or (IsInGuild and not IsInGuild()) then
        return nil
    end

    local started = ns.Performance.begin()
    local result = comms.sendLarge("H", payload, "GUILD", nil, urgent)
    ns.Performance.finish("History H send", started)
    return result
end

--- Rank index i as laid out at fromT, as laid out at toT.
local function relaid(h, i, fromT, toT)
    return backward(h, forward(h, i, fromT), toT)
end

--- The server time of our last read (this session's, or the last one
--- saved), or nil if this client never read this guild's roster.
local function lastRead(h)
    local s = h.watch[#h.watch]

    return s and s.to or nil
end

--- The gap in our watching that holds t: the end of the session before
--- it (0 if none), and the start of the one after; nil if a session of
--- ours holds t. (A t past our last read is in no gap: see mergeEntries.)
local function gapAt(h, t)
    local prev = 0
    for _, s in ipairs(h.watch) do
        if t < s.from then
            return prev, s.from
        end
        if t <= s.to then
            return nil, nil
        end
        prev = s.to
    end

    return nil, nil
end

--- A guildmate's change c, just taken into e for a gap in our watching
--- that ends at g1 (our first read after it): if what our own reads say
--- of g1 differs from where c leaves them, the change between, as nobody
--- recorded it. So a guildmate's word counts in the gap alone: from g1
--- on, our own reads decide. Before our reads first saw them (or if they
--- never did) they were not in the guild.
local function bridge(h, e, c, g1)
    if not g1 then
        return
    end

    local after
    for _, x in ipairs(e.ch) do
        if x ~= c and x.at > c.at then
            if x.at <= g1 then
                return
            end
            after = after or x
        end
    end

    local ours
    if not e.first or g1 < e.first then
        ours = LEFT
    elseif after then
        ours = relaid(h, after.f, after.at, g1)
    elseif e.r then
        ours = relaid(h, e.r, e.seen, g1)
    else
        return
    end

    local f = relaid(h, c.r, c.at, g1)
    if f ~= ours and c.at < g1 then
        addChange(e, { f = f, r = ours, lo = c.at, at = g1 })
    end
end

--- Forget what guildmates saw that our reads never showed within DOUBT
--- (observe), and let what waited on it (Store.unsettled) be decided.
local function lapse()
    local now, any = math.floor(ns.now()), false
    for guid, c in pairs(heardOf) do
        if now - c.heard >= DOUBT then
            heardOf[guid] = nil
            any = true
        end
    end
    if any then
        ns.notify()
    end
end

--- Take a guildmate's entries (texts, from index first; sender: who sent
--- them). True if our history changed. What anyone saw may narrow a
--- change we hold (it only ever takes a rank away from a window). A
--- change since our last read decides nothing yet: it waits for our own
--- read, asked for now (observe). Any other change counts only for a
--- time this client was not watching the roster (a gap between our
--- sessions, or before our first: a first install has nobody else to go
--- by), and our own reads still decide from the first one after it
--- (bridge); except the Guild Master's (by our own read), who may author
--- anything anyway. Nobody else's word about themselves counts at all,
--- and a rank move only the Guild Master's: each client sees the moves
--- itself, and a forged one would hand a rank set to another rank.
local function mergeEntries(texts, first, sender)
    local h = history()
    local now = math.floor(ns.now())
    local any, ask = false, false
    local last = lastRead(h)

    local from = type(sender) == "string" and Store.member(sender) or nil
    local trusted = from ~= nil and Store.isGM(sender)
    local selfGUID = from and from.guid

    for n = first, math.min(#texts, first + MAX_ENTRIES - 1) do
        historyAsync.checkpoint()
        local text = texts[n]
        local guid, f, r, lo, at, name = text:match("^m,(Player%-%d+%-%x+),(%-?%d+),(%-?%d+),(%d+),(%d+),?(.*)$")
        local c = guid and (trusted or guid ~= selfGUID) and cleanChange({ f = f, r = r, lo = lo, at = at })
        if c and c.at <= now + 300 then
            name = (name ~= "" and #name <= 80 and not name:find("[%c,%^]")) and name or nil
            local e = h.members[guid]
            local how = e and narrowInto(e, c)
            if how == "narrowed" then
                any = true
            elseif how == "same" then
                -- Nothing new.
            elseif not last or c.at > last then
                local was = heardOf[guid]
                if not was or c.at >= was.at then
                    c.heard = now
                    heardOf[guid] = c
                    ask = true
                end
            else
                local g0, g1 = gapAt(h, c.at)
                if g0 or trusted then
                    if g0 and not trusted then
                        c.lo = math.max(c.lo, g0)
                    end
                    if not e then
                        e = { name = name, seen = 0, ch = {} }
                        h.members[guid] = e
                        nameIndex = nil
                    elseif name and not e.name then
                        e.name = name
                        nameIndex = nil
                    end
                    if addChange(e, c) then
                        any = true
                        bridge(h, e, c, g1)
                    end
                end
            end
        else
            local mlo, mat, body = text:match("^l,(%d+),(%d+),([%d:/]+)$")
            local p = {}
            for old, new in (body or ""):gmatch("(%d+):(%d+)") do
                p[tonumber(old)] = tonumber(new)
            end
            local mv = mlo and cleanMove({ p = p, lo = mlo, at = mat })
            if mv and mv.at <= now + 300 then
                -- The same move seen by two clients: the same ranks moved,
                -- their windows overlapping (or the very same).
                local same = nil
                local shape = moveText({ p = mv.p, lo = 0, at = 0 })
                for _, x in ipairs(h.moves) do
                    if moveText({ p = x.p, lo = 0, at = 0 }) == shape and ((x.lo == mv.lo and x.at == mv.at)
                        or math.max(x.lo, mv.lo) < math.min(x.at, mv.at)) then
                        same = x
                        break
                    end
                end
                if not same then
                    if trusted and last and mv.at <= last then
                        h.moves[#h.moves + 1] = mv
                        table.sort(h.moves, byAt)
                        any = true
                    end
                elseif same.lo ~= math.max(same.lo, mv.lo) or same.at ~= math.min(same.at, mv.at) then
                    same.lo, same.at = math.max(same.lo, mv.lo), math.min(same.at, mv.at)
                    table.sort(h.moves, byAt)
                    any = true
                end
            end
        end
    end

    if ask then
        Store.requestRoster()
        ns.Performance.after("Timer Store:1695", DOUBT + 1, lapse)
        ns.notify()
    end
    if any then
        authRevision = authRevision + 1
        ns.notify()
    end

    return any
end

--- Is a layout of rank names the one before it with ranks moved: the
--- same names, each once, some at another index? Then old index -> new.
local function moved(old, new, count)
    -- Identical layouts cannot move a rank. Avoid three temporary maps.
    if old[count] == nil then
        local identical = true
        for i = 0, count - 1 do
            if old[i] ~= new[i] then identical = false; break end
        end
        if identical then return nil end
    end
    local at = {}
    for i = 0, count - 1 do
        if at[new[i]] then
            return nil
        end
        at[new[i]] = i
    end

    local p, seen, any = {}, {}, false
    for i = 0, count - 1 do
        local name = old[i]
        if name == nil or seen[name] or at[name] == nil then
            return nil
        end
        seen[name] = true
        p[i] = at[name]
        any = any or p[i] ~= i
    end
    if old[count] ~= nil then
        return nil
    end

    return any and p or nil
end

--- A roster read's part in the history (readRoster calls it with the
--- members read, and the GUID of every row it saw: a row left out under
--- a name another row took is still in the guild). Changes of rank,
--- joining and leaving, a rank moved in Guild Control, recorded and told
--- to the guild; and the read is part of this session's span of watching
--- (h.watch). True if anything changed.
local rankWireNames = setmetatable({}, { __mode = "k" })
local rankWireRealm
noteRanks = function(map, before, present)
    local h = history()
    local now = math.floor(ns.now())
    local told, any, doubt = {}, false, false

    -- Someone this history has no entry for, though our last read this
    -- session had them (the history began afresh since: a new saved
    -- table): that read is where their entry starts.
    for guid, was in pairs(lastNoted and before or {}) do
        if not h.members[guid] and was.rankIndex then
            h.members[guid] = { name = ns.fullName(was.name), r = was.rankIndex, seen = lastNoted, first = lastNoted, ch = {} }
            nameIndex = nil
        end
    end
    lastNoted = now

    -- This session's span: from its first read to its last.
    local span = h.watch[#h.watch]
    if watching and span then
        span.to = math.max(span.to, now)
    else
        watching = true
        h.watch[#h.watch + 1] = { from = now, to = now }
        while #h.watch > KEEP_WATCH do
            table.remove(h.watch, 1)
        end
    end

    -- A rank moved: the same names in another order. (A rename leaves
    -- the order, and the rights stay with the index.)
    local count = GuildControlGetNumRanks and GuildControlGetNumRanks()
    count = ns.usable(count) and tonumber(count) or 0
    local names = count > 0 and GuildControlGetRankName and {} or nil
    for i = 1, names and count or 0 do
        local name = clientString(GuildControlGetRankName(i))
        if not name or name == "" then
            names = nil
            break
        end
        names[i - 1] = name
    end
    if names then
        local p = h.layout and moved(h.layout, names, count)
        if p then
            local mv = { p = p, lo = h.layoutSeen or now, at = now }
            h.moves[#h.moves + 1] = mv
            table.sort(h.moves, byAt)
            told[#told + 1] = moveText(mv)
            any = true
        end
        h.layout, h.layoutSeen = names, now
    end

    present = present or {}
    local noMoves = #h.moves == 0
    local realm = ns.realm()
    if rankWireRealm ~= realm then
        rankWireNames = setmetatable({}, { __mode = "k" })
        rankWireRealm = realm
    end
    local realmSuffix = "-" .. realm
    for _, m in pairs(map) do
        if m.guid and m.rankIndex then
            present[m.guid] = true
            local e = h.members[m.guid]
            -- When the stored wire name equals the full roster name, it
            -- is already normalized (realm suffix present). Otherwise
            -- retain the original normalization, including realm changes.
            local wire = rankWireNames[m]
            if not wire then
                wire = m.name
                if not wire:find("-", 1, true) then wire = wire .. realmSuffix end
                rankWireNames[m] = wire
            end
            if not e then
                h.members[m.guid] = { name = wire, r = m.rankIndex, seen = now, first = now, ch = {} }
                heardOf[m.guid] = nil
                nameIndex = nil
            else
                if e.name ~= wire then
                    e.name = wire
                    nameIndex = nil
                end
                -- Exact unchanged-rank branch of observe; keep timestamps
                -- and fall back for every reported change or rank move.
                if noMoves and not heardOf[m.guid] and e.r == m.rankIndex then
                    e.first = e.first or now
                    e.seen = now
                else
                    local c, d = observe(h, e, m.guid, m.rankIndex, now)
                    if c then
                        told[#told + 1] = memberText(m.guid, c)
                        any = true
                    end
                    doubt = doubt or d
                end
            end
        end
    end

    -- Gone from the roster: only someone no row of this read had at all,
    -- whom our reads saw in the guild.
    for guid, e in pairs(h.members) do
        if not present[guid] and e.r ~= nil and forward(h, e.r, e.seen) ~= LEFT then
            local c, d = observe(h, e, guid, LEFT, now)
            if c then
                told[#told + 1] = memberText(guid, c, e.name)
                any = true
            end
            doubt = doubt or d
        end
    end

    if doubt then
        Store.requestRoster()
    end
    if #told > 0 then
        sendHistory("n^" .. table.concat(told, "^"), true)
    end

    -- Once a session, the guild's history: what changed while we were
    -- away, or all of it on a first install. Once someone is there to
    -- answer (their status may take a while to come).
    if not asked then
        asked = true
        local function ask(tries)
            if ns.Comms and ns.Comms.peers and next(ns.Comms.peers()) ~= nil then
                local guild = ns.guildKey()
                historyAsync.jobs[#historyAsync.jobs + 1] = { guild = guild, work = function()
                    local _, digest = entries()
                    if guild == ns.guildKey() then sendHistory("q^" .. digest) end
                end }
                historyAsync.schedule()
            elseif tries < ASK_TRIES then
                ns.Performance.after("Timer Store:1848", ASK_AFTER, function()
                    ask(tries + 1)
                end)
            end
        end
        ns.Performance.after("Timer Store:1853", ASK_AFTER, function()
            ask(1)
        end)
    end

    return any
end

--- Our place among the clients online that keep the history (their
--- status says so: a client of 1.2.0 can't answer) to answer asker's
--- question: the Guild Master's first, whose word counts most (see
--- mergeEntries), then by name. The first answers soonest.
local function placeFor(asker)
    local me = ns.me() or ""
    if Store.isGM(me) then
        return 0
    end

    local names, gm = { me }, false
    for name, p in pairs(ns.Comms and ns.Comms.peers and ns.Comms.peers() or {}) do
        if name ~= asker and p.hist then
            if Store.isGM(name) then
                gm = true
            else
                names[#names + 1] = name
            end
        end
    end
    table.sort(names)

    for i, name in ipairs(names) do
        if name == me then
            return i - 1 + (gm and 1 or 0)
        end
    end

    return #names
end

--- H: the rank history.
---   n^<entry>^...                 changes our read just saw
---   q^<digest>                    "send me your history if it differs"
---   a^<asker>^<digest>^<entry>... an answer: the whole of it
local function onHistory(payload, sender, channel)
    if channel ~= "GUILD" or type(payload) ~= "string" or type(sender) ~= "string" then
        return
    end

    local parts = {}
    for part in (payload .. "^"):gmatch("([^%^]*)%^") do
        parts[#parts + 1] = part
        if #parts % 4 == 0 then historyAsync.checkpoint() end
    end

    historyAsync.checkpoint()
    local mode = parts[1]
    if mode == "n" then
        mergeEntries(parts, 2, sender)
    elseif mode == "q" then
        local theirs = parts[2]
        if type(theirs) ~= "string" or not theirs:match("^%x%x%x%x%x%x%x%x$") then
            return
        end
        local list, digest = entries()
        if #list == 0 or digest == theirs then
            return
        end
        if pendingHistory[sender] then
            pendingHistory[sender].theirs = theirs

            return
        end
        -- The first places answer unless someone answered as they would
        -- have; a later one only if nobody has answered at all by its
        -- turn (the first may be clients that hold nothing to say).
        local place = placeFor(sender)
        local p = { theirs = theirs, since = GetTime(), late = place >= ANSWER_PLACES }
        pendingHistory[sender] = p
        local answerGuild = ns.guildKey()
        ns.Performance.after("Timer Store:1929", 1 + math.min(place, 20) * ANSWER_STEP + math.random(), function()
            if answerGuild ~= ns.guildKey() or pendingHistory[sender] ~= p then return end
            historyAsync.jobs[#historyAsync.jobs + 1] = { guild = answerGuild, work = function()
            if pendingHistory[sender] ~= p then
                return
            end
            pendingHistory[sender] = nil
            if p.late and (answeredAt[sender] or -math.huge) >= p.since then
                return
            end
            local now, d = entries()
            if #now > 0 and d ~= p.theirs then
                sendHistory("a^" .. sender .. "^" .. d .. "^" .. table.concat(now, "^"))
            end
            end }
            historyAsync.schedule()
        end)
    elseif mode == "a" then
        local asker, theirs = parts[2], parts[3]
        mergeEntries(parts, 4, sender)
        local _, digest = entries()

        -- Someone answered as we would have (or better): we say nothing.
        -- Unless the answer has changes of its sender's own, which count
        -- for nobody (mergeEntries) but from the Guild Master: those are
        -- ours to send.
        local from = Store.member(sender)
        local own = from and from.guid and history().members[from.guid]
        local whole = not (own and #own.ch > 0) or Store.isGM(sender)
        for name, p in pairs(pendingHistory) do
            if type(asker) == "string" and ns.Realms.same(name, asker) then
                answeredAt[name] = GetTime()
                if digest == theirs and whole then
                    pendingHistory[name] = nil
                end
            end
        end

        -- An answer to us, and we knew something it lacks: told back, once.
        local me = ns.me()
        if type(asker) == "string" and me and ns.Realms.same(asker, me) and digest ~= theirs and not toldBack[sender] then
            toldBack[sender] = true
            local list = entries()
            sendHistory("a^" .. sender .. "^" .. digest .. "^" .. table.concat(list, "^"))
        end
    end
end

-- Full-history replies and requests are queued, but each packet is
-- still checked by the original onHistory handler. No new transmissions.
-- The worker resumes in short pieces and processes packets in FIFO order.
function historyAsync.runMeasured()
    ns.Performance.call("Timer Store history H", historyAsync.run)
end
function historyAsync.enqueue()
    if ns.Config and ns.Config.scheduleFrameWork then
        ns.Config.scheduleFrameWork(historyAsync.runMeasured, "history")
    else historyAsync.runMeasured() end
end
function historyAsync.schedule()
    if historyAsync.scheduled then return end
    historyAsync.scheduled = true
    -- Share Config's FIFO budget rather than competing with its timer.
    -- Retain the existing history pacing and single worker.
    ns.Performance.after("Timer Store history H enqueue", 0.02, historyAsync.enqueue)
end

function historyAsync.run()
    historyAsync.scheduled = false
    if not ns.Access.allowed() then
        historyAsync.jobs, historyAsync.active = {}, nil
        return
    end
    if not historyAsync.active then
        local job = table.remove(historyAsync.jobs, 1)
        if not job then return end
        if job.guild ~= ns.guildKey() then
            if #historyAsync.jobs > 0 then historyAsync.schedule() end
            return
        end
        historyAsync.active = { guild = job.guild,
            thread = coroutine.create(job.work or function() onHistory(job.payload, job.sender, job.channel) end) }
    end
    local active = historyAsync.active
    if active.guild ~= ns.guildKey() then
        historyAsync.jobs, historyAsync.active = {}, nil
        return
    end
    local started = ns.Performance.begin()
    historyAsync.sliceAt = started
    historyAsync.yieldOK = true
    local ok, err = coroutine.resume(active.thread)
    historyAsync.yieldOK = false
    ns.Performance.finish("Store history H slice", started)
    if not ok then
        historyAsync.active = nil
        local handler = geterrorhandler and geterrorhandler()
        if handler then handler(err) end
    elseif coroutine.status(active.thread) == "dead" then
        historyAsync.active = nil
    end
    if historyAsync.active or #historyAsync.jobs > 0 then historyAsync.schedule() end
end

local function queuedHistory(payload, sender, channel)
    if channel ~= "GUILD" or type(payload) ~= "string" or type(sender) ~= "string" then return end
    -- Short changes affecting permissions have no background delay.
    if payload:sub(1, 2) == "n^" and #payload <= 400 then
        return onHistory(payload, sender, channel)
    end
    if payload:sub(1, 2) == "q^" then
        -- A repeated query from the same sender supersedes one that hasn't
        -- started yet. Preserve all full snapshots / actual rank changes.
        for i = #historyAsync.jobs, 1, -1 do
            local job = historyAsync.jobs[i]
            if job.sender == sender and job.payload and job.payload:sub(1, 2) == "q^" then
                job.payload = payload
                return
            end
        end
    end
    -- Bound untrusted requests without discarding rank changes or answers.
    if #historyAsync.jobs >= 128 and payload:sub(1, 2) == "q^" then return end
    historyAsync.jobs[#historyAsync.jobs + 1] = {
        payload = payload, sender = sender, channel = channel, guild = ns.guildKey()
    }
    historyAsync.schedule()
end

--- Rank index i as the ranks were laid out at server time t, as they are
--- laid out now (rank moves since applied).
function Store.rankNow(i, t)
    return forward(history(), i, t or 0)
end

--- A perms rank set ({ [index] = true }) as the ranks were laid out at
--- t, as they are laid out now: a fresh table.
function Store.rankSetNow(set, t)
    local h, out = history(), {}
    for i, on in pairs(type(set) == "table" and set or {}) do
        if on == true and type(i) == "number" then
            out[forward(h, i, t or 0)] = true
        end
    end

    return out
end

-- ---------------------------------------------------------------------
-- Permissions
--
-- Rank from the roster (every member can read every member's rank),
-- which ranks hold which right and the personal grants from Config's
-- perms. Every client runs this against its own read, for its own edits
-- and for everything it receives, so nobody's claim about themselves
-- ever counts. The rank is the history's (above): the roster's as we
-- read it (on our own character's client, a rank a guildmate saw us
-- lose since then); and for something made at a given moment
-- (Store.canAt), the rank held then.
-- ---------------------------------------------------------------------

--- A member's rank now (0 the Guild Master), or nil if not on the roster.
function Store.rankOf(fullName)
    if not Store.member(fullName) then
        return nil
    end

    local list = ranksAt(fullName, ns.now())
    local rank = list and list[#list]

    return rank ~= LEFT and rank or nil
end

function Store.isGM(fullName)
    return Store.rankOf(fullName) == 0
end

--- Does the perms' rank set hold this rank (as laid out now)? None does
--- while there are no perms, and perms saved before 1.1 have no bounty or
--- excommunication sets at all. A set saved before a rank moved holds
--- the rank where it was then.
local function ranked(p, set, rankIndex)
    if p == nil or type(p[set]) ~= "table" then
        return false
    end

    return p[set][backward(history(), rankIndex, tonumber(p.t) or 0)] == true
end

--- May someone at rank (as laid out now) do action, under perms p?
local function canAs(fullName, rank, action, p)
    if rank == nil or rank == LEFT then
        return false
    end

    local grant = p and type(p.grants) == "table" and p.grants[Store.canonical(fullName)] or nil
    local gm = rank == 0

    if action == "manage" then
        return gm
    elseif action == "editOthers" then
        return gm or ranked(p, "ranksEdit", rank) or (grant ~= nil and grant.e == true)
    elseif action == "build" then
        return gm or ranked(p, "ranksBuild", rank) or (grant ~= nil and grant.b == true)
    elseif action == "setOwn" then
        return p == nil or p.ownRole ~= false or canAs(fullName, rank, "editOthers", p)
    elseif action == "raids" then
        return gm or ranked(p, "ranksRaids", rank) or (grant ~= nil and grant.r == true)
    elseif action == "cta" then
        -- Not in the perms: an item of its own, which a 1.3.0 client skips.
        local j = ns.Config and ns.Config.ctaView and ns.Config.ctaView()
        return gm or ranked(j, "ranks", rank)
            or (j ~= nil and type(j.names) == "table" and j.names[Store.canonical(fullName)] == true)
    end

    return false
end

local function perms()
    return ns.Config and ns.Config.permsView and ns.Config.permsView()
end

function Store.can(fullName, action)
    return canAs(fullName, Store.rankOf(fullName), action, perms())
end

--- Could this name do action at server time t, by the rank held then and
--- the perms in force now? Across a change known only between two reads,
--- either rank counts. Someone since gone from the guild counts as they
--- were.
function Store.canAt(fullName, action, t)
    local p = perms()
    for _, rank in ipairs(ranksAt(fullName, t) or {}) do
        if canAs(fullName, rank, action, p) then
            return true
        end
    end

    return false
end

--- Was this name the Guild Master at server time t?
function Store.isGMAt(fullName, t)
    for _, rank in ipairs(ranksAt(fullName, t) or {}) do
        if rank == 0 then
            return true
        end
    end

    return false
end

--- Was this name in the guild at server time t?
function Store.memberAt(fullName, t)
    for _, rank in ipairs(ranksAt(fullName, t) or {}) do
        if rank ~= LEFT then
            return true
        end
    end

    return false
end

--- Has a guildmate seen this name lose a rank (or leave) that our own
--- roster read doesn't show yet? Then what they make waits for our read
--- (Config holds it, neither taken nor refused): our roster may lag, and
--- a guildmate's word alone decides nothing (mergeEntries). For DOUBT
--- seconds at most.
function Store.unsettled(fullName)
    local _, _, guid = entryOf(history(), fullName)

    return guid ~= nil and lowering(heardOf[guid]) ~= nil
end

--- Was this client reading the roster at server time t, and for long
--- enough after (GRACE) that anything made then had time to reach it?
--- An item made then that reaches it only now could have been made at
--- any time since (Config's arrival rule).
function Store.watched(t)
    t = tonumber(t)
    if not t then
        return false
    end

    for _, s in ipairs(history().watch) do
        if s.from <= t and t + GRACE <= s.to then
            return true
        end
    end

    return false
end

--- Has a rank moved in Guild Control since server time t?
function Store.movedSince(t)
    t = tonumber(t) or 0
    for _, mv in ipairs(history().moves) do
        if mv.at > t then
            return true
        end
    end

    return false
end

-- ---------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------

ns.on("GUILD_ROSTER_UPDATE", function()
    -- Fired from inside our own flip.
    if reading then
        return
    end

    if GetTime() < echoUntil then
        if not echoFromLook and not lookQueued then
            lookQueued = true
            local observedRead = lastRead
            ns.Performance.after("Timer Store:2162", READ_GAP, function()
                local function run()
                    lookQueued = false
                    -- Recheck after waiting in the shared frame queue.
                    if lastRead == observedRead or not lastRows then
                        local started = ns.Performance.begin()
                        readRoster(true)
                        ns.Performance.finish("Roster", started)
                    end
                end
                if ns.Config and ns.Config.scheduleFrameWork then
                    ns.Config.scheduleFrameWork(run, "roster")
                else run() end
            end)
        end

        return
    end

    -- Routine event bursts share one short, bounded deferred refresh.
    -- Initial login, explicit refreshes and rank/guild events retain their
    -- original path. A newer read supersedes this queued event.
    if not selfRead or not lastRows then
        Store.refresh()
        return
    end
    if readQueued or rosterEventQueued then return end
    rosterEventQueued = true
    local serial = rosterReadSerial
    ns.Performance.after("Roster event deferred enqueue", 0.05, function()
        local function run()
            rosterEventQueued = false
            if serial == rosterReadSerial then
                ns.Performance.call("Roster event deferred", Store.refresh)
            end
        end
        if ns.Config and ns.Config.scheduleFrameWork then
            ns.Config.scheduleFrameWork(run, "roster")
        else run() end
    end)
end)

-- Joined, left, or changed rank.
ns.on("PLAYER_GUILD_UPDATE", function()
    lastRows = nil -- guild switch must never reuse an earlier snapshot
    Store.requestRoster()
    Store.refresh()
end)

ns.onIfExists("GUILD_RANKS_UPDATE", function()
    Store.refresh()
end)

-- A session starts with nothing of ours read in it yet (Store.selfRead):
-- once in the game, and again each time a test starts one afresh in the
-- same Lua state.
ns.on("ADDON_LOADED", function(name)
    if name == ns.ADDON_NAME then
        selfRead = false
        -- Nor asked the guild for its rank history; and the saved table
        -- is read afresh.
        asked, pendingHistory, toldBack, answeredAt = false, {}, {}, {}
        loose, nameIndex, watching, heardOf = nil, nil, false, {}
        historyAsync.jobs, historyAsync.active = {}, nil
    end
end)

local historyRegistered = false

ns.onReady(function()
    if not historyRegistered and ns.Comms and ns.Comms.on then
        historyRegistered = true
        ns.Comms.on("H", queuedHistory)
    end

    Store.requestRoster()
    Store.refresh(true)
end)
