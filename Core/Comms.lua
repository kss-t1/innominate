--[=[---------------------------------------------------------------------
  Comms — the guild addon channel: who has the addon, and the messages
  between clients.

  S announces presence (Guild Master capability, GUID, rank-history and
  activity support), never the addon version; Q asks for presence.

  THE THROTTLE: the client allows a short burst per prefix, then about
  one message a second, and silently drops the rest (which looks like
  the addon forgetting things). Everything goes through one queue that
  spends tokens at that rate, changes first. A message holds 255 bytes,
  so long ones travel in numbered chunks.

  SLOTS: at most one message of a slot waits in the queue; a newer one
  replaces what is left of the older (receivers drop a message whose
  chunks stop coming, after CHUNK_TTL). Without it, a record committed
  again during messaging lockdown would go out once per commit.
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local C = {}
ns.Comms = C

local BURST           = 2
local DIRECT_MAX      = 240         -- a whole message up to this long goes as it is
local CHUNK_SIZE      = 200
local MAX_CHUNKS      = 400         -- 80 KB: past any guild's data, so anything longer is junk
local MAX_PARTIALS    = 24          -- unfinished long messages kept per sender (one per bucket, and some)
local CHUNK_TTL       = 120         -- since the last piece arrived
local BUSY            = 40          -- queued messages: about 40 s of sending at our rate
local STATUS_EVERY    = 20 * 60     -- operational presence for guild synchronization
local PEER_TTL        = 28 * 60     -- keep compatibility with older clients
local ROSTER_GRACE    = 60          -- the roster can lag a fresh login by this much
local QUERY_EVERY     = 60

local SendAddon = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage

-- What the channel is actually doing, for /fg comms. Counted, not
-- logged: the question is always "is anything going out, is anything
-- coming in, and if not, where does it stop".
C.stats = {
    sent = 0, refused = 0, dropped = 0, lockdownWaits = 0, replaced = 0,
    lastResult = nil, lastError = nil,
    largeSent = 0, chunksSent = 0, reassembled = 0, chunksExpired = 0,
    heard = 0, ignored = {}, lastFrom = nil, lastTag = nil, lastAt = nil,
}

-- News-only transport counters. No scanning or logging of other traffic.
C.newsWire = {queued=0, sent=0, failed=0, complete=0, incomplete=0,
    requestsIn=0, chunksIn=0, wholeIn=0, expired=0}
local nw = C.newsWire
local function finishNews(item, ok)
    local g = item.newsGroup
    if not g then return end
    item.newsGroup = nil
    g.remaining = g.remaining - 1
    if ok then nw.sent=nw.sent+1 else nw.failed=nw.failed+1; g.failed=true end
    if g.remaining == 0 then
        g.done = true
        if g.failed then nw.incomplete=nw.incomplete+1 else nw.complete=nw.complete+1 end
    end
end

local queue  = {}
local tokens = BURST

local peerTable = {}        -- fullName -> { caps, heard, guid, hist, activity }
local ready     = false     -- the login status has gone out
local announced = false     -- ...to the guild we are in now
local lastCaps              -- caps in the last status we sent
local lastStatusAt = 0
local statusItem            -- that status, while it waits in the queue

local partials   = {}       -- sender .. "#" .. msgid -> half-received message
local finished   = {}       -- the same key -> GetTime() it was put back together
local partialsBy = {}       -- sender -> how many of those

local msgSeq = math.random(1, 99999)

local lastQueryReply

local dispatch              -- assigned below the handlers it calls
-- Cache only canonicalized sender names (not permission decisions).
-- A roster/guild change invalidates it; all authorization remains live.
local senderNames, senderNamesCount, senderRosterVersion, senderGuild = {}, 0, nil, nil
local function canonicalSender(sender)
    local rosterVersion = ns.Store.rosterRevision and ns.Store.rosterRevision() or 0
    local guild = ns.guildKey()
    if senderRosterVersion ~= rosterVersion or senderGuild ~= guild then
        senderNames, senderNamesCount = {}, 0
        senderRosterVersion, senderGuild = rosterVersion, guild
    end
    local full = senderNames[sender]
    if not full then
        full = ns.Store.canonical(ns.fullName(sender))
        if full then
            if senderNamesCount >= 600 then
                senderNames, senderNamesCount = {}, 0
            end
            senderNames[sender] = full
            senderNamesCount = senderNamesCount + 1
        end
    end
    return full
end

local function ignore(reason)
    C.stats.ignored[reason] = (C.stats.ignored[reason] or 0) + 1
end

-- An error in another module's handler must not stop the others or a
-- ticker: it is reported, and we carry on.
local function safeCall(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        local handler = geterrorhandler and geterrorhandler()
        if handler then
            handler(err)
        else
            error(err, 0)
        end
    end
end

-- Where to end a piece of s running from i to at most j: j, or a little
-- before it, so a UTF-8 character is never cut in two. Half a character
-- is not valid text, and the server may refuse the message carrying it.
local function utf8End(s, i, j)
    while j > i and j < #s do
        local b = s:byte(j + 1)
        if b < 128 or b >= 192 then
            break
        end
        j = j - 1
    end

    return j
end

function C.clearPending()
    for _, item in ipairs(queue) do item.done = true; if item.newsGroup then finishNews(item, false) end end
    wipe(queue)
    wipe(partials)
    wipe(partialsBy)
    wipe(finished)
end

-- ---------------------------------------------------------------------
-- Queue
-- ---------------------------------------------------------------------

-- Midnight blocks addon messages in some states (in combat in an
-- instance, during an encounter). The client says so where it can.
local function lockedDown()
    return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
        and C_ChatInfo.InChatMessagingLockdown() == true
end

local function flush()
    if ns.NetworkControl and not ns.NetworkControl.canSend() then
        if queue[1] then C.clearPending() end
        return
    end
    if not ns.Access.allowed() then
        -- Drop old queued messages so they cannot leak after a guild switch.
        for _, item in ipairs(queue) do item.done = true; if item.newsGroup then finishNews(item, false) end end
        wipe(queue)
        return
    end
    if lockedDown() then
        -- Everything waits; the ticker tries again every second.
        if queue[1] then
            C.stats.lockdownWaits = C.stats.lockdownWaits + 1
        end

        return
    end

    while tokens >= 1 and queue[1] do
        local item = queue[1]

        -- Refused a moment ago: wait for the ticker. Every send() flushes,
        -- and the pieces of one long message are queued in the same
        -- instant; counted there, five pieces would use up the front
        -- item's five tries at once and drop it.
        if item.refusedAt and GetTime() - item.refusedAt < 1 then
            return
        end

        -- Newer clients return a result code (0 is success), older ones a
        -- boolean or nothing. A refusal is usually the throttle and
        -- passes, so the item stays at the front; but one that can never
        -- go would hold up everything behind it, so after five tries, a
        -- second apart, it is dropped.
        local ok, result = pcall(SendAddon, ns.PREFIX, item.text, "GUILD")
        C.stats.lastResult = ok and tostring(result) or "error"
        if not ok then
            C.stats.lastError = tostring(result)
        end

        if not ok or result == false or (type(result) == "number" and result ~= 0) then
            C.stats.refused = C.stats.refused + 1
            item.tries = (item.tries or 0) + 1
            item.refusedAt = GetTime()
            if item.tries < 5 then
                return
            end

            table.remove(queue, 1)
            item.done = true
            C.stats.dropped = C.stats.dropped + 1
            if item.newsGroup then finishNews(item, false) end
        else
            C.stats.sent = C.stats.sent + 1
            table.remove(queue, 1)
            item.done = true
            -- When it actually left: lockdown can hold an item for minutes,
            -- and nothing can answer it before this (Config.compared).
            item.sentAt = GetTime()
            if item.newsGroup then finishNews(item, true) end
        end

        tokens = tokens - 1
    end
end

--- Queue one guild message. Returns the queued item (item.done once it
--- has gone or been dropped; item.sentAt, the GetTime() it went, only if
--- it went; item.replaced if a newer message of its slot took its place),
--- or nil if there is nowhere to send it.
local function send(text, urgent, slot, newsGroup)
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return nil end
    if not ns.Access.allowed() or not IsInGuild() then
        return nil
    end

    local item = { text = ns.PROTOCOL .. ";" .. text, urgent = urgent, slot = slot, newsGroup = newsGroup }
    if newsGroup then nw.queued = nw.queued+1 end

    if urgent then
        -- Behind the urgent items already waiting, so they still leave in
        -- the order they were queued (the chunks of one message included).
        local pos = 1
        while queue[pos] and queue[pos].urgent do
            pos = pos + 1
        end
        table.insert(queue, pos, item)
    else
        queue[#queue + 1] = item
    end

    flush()

    return item
end

--- Is our queue backed up, so that an answer queued now would leave stale?
function C.busy()
    return #queue > BUSY
end

-- Activity traffic never blocks the existing queue. It may also be sent
-- during combat when WoW permits it; ChatMessagingLockdown is respected.
-- A single bounded packet spends an existing token only when sent immediately.
function C.tryBackgroundDirect(tag, payload)
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return false end
    if not ns.Access.allowed() or not IsInGuild() or lockedDown()
        or queue[1] or tokens < 1 then return false end
    if type(tag) ~= "string" or not tag:match("^%u$") or type(payload) ~= "string" then return false end
    local text = ns.PROTOCOL .. ";" .. tag .. ";" .. payload
    if #text > DIRECT_MAX then return false end
    local ok, result = pcall(SendAddon, ns.PREFIX, text, "GUILD")
    C.stats.lastResult = ok and tostring(result) or "error"
    if not ok or result == false or (type(result) == "number" and result ~= 0) then
        C.stats.refused = C.stats.refused + 1
        if not ok then C.stats.lastError = tostring(result) end
        return false
    end
    tokens = tokens - 1
    C.stats.sent = C.stats.sent + 1
    return true
end

local function splitPayload(payload)
    local chunks, i, len = {}, 1, #payload

    while i <= len do
        local j = utf8End(payload, i, math.min(i + CHUNK_SIZE - 1, len))
        chunks[#chunks + 1] = payload:sub(i, j)
        i = j + 1
    end

    return chunks
end

--- Take every queued piece of slot's message out (the slot's older
--- message, whole or what is left of it): done, never sent.
local function unqueue(slot)
    local any = false

    for i = #queue, 1, -1 do
        local item = queue[i]
        if item.slot == slot then
            table.remove(queue, i)
            item.done, item.replaced = true, true
            if item.newsGroup then finishNews(item, false) end
            any = true
        end
    end

    if any then
        C.stats.replaced = (C.stats.replaced or 0) + 1
    end
end

--- Send "<tag>;<payload>" to the guild, in chunks if it will not fit in
--- one message. channel must be "GUILD": nothing else is sent.
-- @param urgent queue at the front (changes someone is waiting to see).
-- @param slot (optional) any value: a message queued before with the same
--   slot and still waiting, whole or in part, is taken out first (see
--   the header).
-- @return the last queued item, or nil if nothing could be queued.
function C.sendLarge(tag, payload, channel, _, urgent, slot)
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return nil end
    if not ns.Access.allowed() then return nil end
    if channel ~= "GUILD" then
        return nil
    end

    payload = payload or ""

    if slot ~= nil then
        unqueue(slot)
    end

    if #(ns.PROTOCOL .. ";" .. tag .. ";" .. payload) <= DIRECT_MAX then
        local group = tag == "F" and {remaining=1} or nil
        local item = send(tag .. ";" .. payload, urgent, slot, group)
        if item then item.newsTransfer=group end
        return item
    end

    local chunks = splitPayload(payload)
    if #chunks > MAX_CHUNKS then
        C.stats.dropped = C.stats.dropped + 1

        return nil
    end

    msgSeq = msgSeq % 99999 + 1
    local id, last = tostring(msgSeq), nil
    local group = tag == "F" and {remaining=#chunks} or nil

    for i, chunk in ipairs(chunks) do
        last = send("K;" .. id .. ";" .. i .. ";" .. #chunks .. ";" .. tag .. ";" .. chunk, urgent, slot, group)
        if not last then
            return nil
        end
        C.stats.chunksSent = C.stats.chunksSent + 1
    end
    C.stats.largeSent = C.stats.largeSent + 1
    if last then last.newsTransfer=group end

    return last
end

-- ---------------------------------------------------------------------
-- Long messages, the receiving side
-- ---------------------------------------------------------------------

local function dropPartial(key)
    local p = partials[key]
    if not p then
        return
    end

    partials[key] = nil
    partialsBy[p.sender] = (partialsBy[p.sender] or 1) - 1
    if partialsBy[p.sender] <= 0 then
        partialsBy[p.sender] = nil
    end
end

local starts = {}           -- tag -> fn(first piece, sender): a long message has begun

--- Call fn(first piece, sender) as the first piece of a long message with
--- this tag arrives, minutes before the whole of it at our send rate.
function C.onStart(tag, fn)
    starts[tag] = fn
end

local function onChunk(sender, rest, channel)
    local id, i, n, tag, chunk = rest:match("^(%d+);(%d+);(%d+);(%u);(.*)$")
    i, n = tonumber(i), tonumber(n)

    if not id or not i or not n or tag == "K" or n < 1 or n > MAX_CHUNKS or i < 1 or i > n then
        ignore("K malformed")

        return
    end

    if tag == "F" then nw.chunksIn=nw.chunksIn+1 end

    -- Ignore old version-audit snapshots before allocating chunk buffers.
    if tag == "V" then
        ignore("retired audit packet")
        return
    end

    local key = sender .. "#" .. id
    local p = partials[key]

    -- A late repeat of a piece of a message already put back together
    -- would otherwise start a new one and hold a slot till CHUNK_TTL.
    if not p and finished[key] and GetTime() - finished[key] < CHUNK_TTL then
        ignore("K: piece of a finished message")

        return
    end

    -- The same id for a different message: the sender reloaded and its
    -- counter came round again. Start over.
    if p and (p.n ~= n or p.tag ~= tag) then
        dropPartial(key)
        p = nil
    end

    if not p then
        if (partialsBy[sender] or 0) >= MAX_PARTIALS then
            ignore("K: too many unfinished messages")

            return
        end

        p = { n = n, got = 0, parts = {}, tag = tag, channel = channel, sender = sender }
        partials[key] = p
        partialsBy[sender] = (partialsBy[sender] or 0) + 1
    end

    p.last = GetTime()

    if p.parts[i] then
        return
    end

    p.parts[i] = chunk
    p.got = p.got + 1
    if i == 1 and starts[tag] then
        safeCall(starts[tag], chunk, sender)
    end

    if p.got < n then
        return
    end

    dropPartial(key)
    finished[key] = GetTime()
    C.stats.reassembled = C.stats.reassembled + 1
    dispatch(tag, table.concat(p.parts, "", 1, n), p.channel, sender)
end

-- A piece that never came (dropped by the throttle, or the sender logged
-- off) would keep the rest in memory for the session.
local function expirePartials()
    local now = GetTime()

    for key, p in pairs(partials) do
        if now - p.last > CHUNK_TTL then
            if p.tag == "F" then nw.expired=nw.expired+1 end
            dropPartial(key)
            C.stats.chunksExpired = C.stats.chunksExpired + 1
        end
    end

    for key, at in pairs(finished) do
        if now - at > CHUNK_TTL then
            finished[key] = nil
        end
    end
end

-- ---------------------------------------------------------------------
-- Presence
-- ---------------------------------------------------------------------

--- This client's caps letters, as its status sends them: g for the Guild
--- Master. (That it keeps the rank history goes in a field after the
--- GUID: 1.2.0 marks the Guild Master only for caps of exactly "g".)
function C.caps()
    local me = ns.me()

    return (me and ns.Store.isGM(me)) and "g" or ""
end

-- The GUID rides along so a client recognises its own status coming back
-- on the guild channel under a name it has not learned yet (Forever's
-- surnames: UnitName gives only the first name).
local function statusText(caps)
    -- Keep the legacy field positions so older clients can still learn
    -- presence and rank-history support. "-" is NOT a version number.
    -- Extra 'a' declares activity-sync support without comparing versions.
    return "S;-;" .. caps .. ";" .. (ns.myGUID() or "-") .. ";h;a"
end

local function sendStatus()
    local caps = C.caps()
    lastCaps, lastStatusAt = caps, GetTime()
    local text = statusText(caps)

    -- A status still waiting in the queue is rewritten rather than
    -- joined by a second one.
    if statusItem and not statusItem.done then
        statusItem.text = ns.PROTOCOL .. ";" .. text

        return
    end

    statusItem = send(text)
end

--- Clients with the addon heard in the last 15 minutes and still online.
--- Someone heard in the last minute counts whatever the roster says: the
--- roster lags behind a fresh login.
function C.peers()
    local out, now, me = {}, GetTime(), ns.me()

    for name, p in pairs(peerTable) do
        local m = ns.Store.member(name)
        local online = (m and m.online) or now - p.heard <= ROSTER_GRACE

        if name ~= me and online and now - p.heard <= PEER_TTL then
            out[name] = p
        end
    end

    return out
end

--- Is a client of 1.2.0 or before online (its status without h)? It
--- judges an item by its author's rank now, not when it was made, so the
--- Guild Master's client still makes over for it what it would refuse.
function C.oldPeers()
    for _, p in pairs(C.peers()) do
        if not p.hist then
            return true
        end
    end

    return false
end

-- ---------------------------------------------------------------------
-- Receiving presence. We deliberately never read or store a peer's version.
-- ---------------------------------------------------------------------

local function onStatus(sender, rest)
    -- The first field is a legacy placeholder; ignore it even if an older
    -- client still sends a numeric version. Do not compare software versions.
    local _, caps, guid, hist, activityFlag = strsplit(";", rest)

    -- A status may reach us under the sender's correct full name before
    -- this client knows its own name. Accept only a GUID confirmed by roster.
    local mine = ns.myGUID()
    if mine and guid == mine then
        local m = ns.Store.member(sender)
        if not (m and m.guid == mine) then
            ignore("status claiming our GUID")
            return
        end
        ignore("own status, by GUID")
        if ns.learnSelfName(sender) then ns.notify() end
        return
    end

    caps = (type(caps) == "string" and caps:match("^%a*$")) and caps or ""
    local was = peerTable[sender]
    local histSupport = hist == "h"
    local activitySupport = activityFlag == "a" or (was and was.activity == true) or false
    peerTable[sender] = {
        caps = caps, heard = GetTime(),
        guid = (guid and guid ~= "-" and guid ~= "") and guid or nil,
        hist = histSupport, activity = activitySupport,
    }

    local m = ns.Store.member(sender)
    if m and not m.online then
        local now = GetTime()
        if not C.lastPeerRosterRequest or now - C.lastPeerRosterRequest >= 60 then
            C.lastPeerRosterRequest = now
            ns.Store.requestRoster()
        end
    end

    if not was or was.caps ~= caps or was.hist ~= histSupport or was.activity ~= activitySupport then
        ns.notify("peer")
    end
end

-- Older clients with the activity module do not advertise capability 'a'.
-- Learning it from their actual activity packet avoids a version check.
function C.markActivity(sender)
    local p = peerTable[sender]
    if p then p.activity = true end
end

local function onQuery()
    if lastQueryReply and GetTime() - lastQueryReply < QUERY_EVERY then
        ignore("Q: answered one recently")

        return
    end

    lastQueryReply = GetTime()

    -- Everyone answers a query, so spread the answers out.
    ns.Performance.after("Timer Comms:557", 0.5 + math.random() * 3.5, sendStatus)
end

-- Tags this file handles, and those a test build sent (N, D, U, W, R: the
-- officer-note tags and writes Forever blocked), which nobody may take over.
local OWN_TAGS = { S = true, Q = true, V = true, K = true, N = true, D = true, U = true, W = true, R = true }

local handlers = {}         -- tag -> other modules' fns, in the order registered

--- Hand every whole message with this tag to fn(payload, sender, channel):
--- payload the text after the tag (a long one put back together first),
--- sender a full name, channel "GUILD". It has already passed the rules
--- every message here does: never our own, only on the guild channel.
-- @param tag one capital letter Comms does not use itself
function C.on(tag, fn)
    if type(tag) ~= "string" or not tag:match("^%u$") or OWN_TAGS[tag] or type(fn) ~= "function" then
        error("Comms.on needs a one-letter tag Comms doesn't use itself (got " .. tostring(tag)
            .. ") and a function", 2)
    end

    local list = handlers[tag]
    if not list then
        list = {}
        handlers[tag] = list
    end
    list[#list + 1] = fn
end

-- Every message, whole: straight from the event, or put back together
-- from its chunks.
dispatch = function(tag, rest, channel, sender)
    -- Only sample whole-message dispatch while a perf watch is active;
    -- shared traffic and chunk reassembly may otherwise hide hot handlers.
    local perf = ns.Performance
    local started = perf and perf.isWatching and perf.isWatching() and perf.begin()
    if tag == "S" then
        onStatus(sender, rest)
    elseif tag == "Q" then
        onQuery()
    elseif tag == "V" then
        -- Retired peer-version audit protocol. Never respond to old scans.
        return
    elseif tag == "K" then
        onChunk(sender, rest, channel)
    elseif handlers[tag] then
        if tag == "F" then
            nw.wholeIn=nw.wholeIn+1
            if rest == "?" then nw.requestsIn=nw.requestsIn+1 end
        end
        -- One handler's error is reported and the others still run.
        for _, fn in ipairs(handlers[tag]) do
            safeCall(fn, rest, sender, channel)
        end
    else
        ignore("unknown tag " .. tag)
    end
    if started then perf.finish("Comms " .. tag, started) end
end

local lastRawSender, lastRawChannel
ns.on("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
    if ns.NetworkControl and not ns.NetworkControl.canReceive() then return end
    if not ns.usable(prefix) or prefix ~= ns.PREFIX then
        return
    end

    local st = C.stats
    st.heard  = st.heard + 1
    st.lastAt = GetTime()

    if not ns.usable(text) or not ns.usable(channel) or not ns.usable(sender)
        or type(text) ~= "string" or type(channel) ~= "string" then
        ignore("unreadable message")

        return
    end

    if sender ~= lastRawSender or channel ~= lastRawChannel then
        lastRawSender, lastRawChannel = sender, channel
        st.lastFrom = tostring(sender) .. " (" .. channel .. ")"
    end
    st.lastTag  = text:match("^%d+;(%u)") or "?"

    -- As our roster has it: another client may spell the realm otherwise.
    sender = canonicalSender(sender)
    if not sender or sender == ns.me() then
        ignore("own message")

        return
    end

    if channel ~= "GUILD" then
        ignore("channel " .. channel)

        return
    end

    local proto, body = text:match("^([^;]*);(.*)$")
    if proto ~= ns.PROTOCOL then
        ignore("protocol " .. tostring(proto))

        return
    end

    -- Parsed by hand rather than split on every ";": a payload may hold
    -- one (a raid group's name, in Config's), so only the tag is split off.
    local tag, rest = body:match("^(%u)(.*)$")
    if tag and rest ~= "" then
        rest = rest:match("^;(.*)$")
    end
    if not tag or not rest then
        ignore("malformed")

        return
    end

    dispatch(tag, rest, channel, sender)
end)

-- ---------------------------------------------------------------------
-- Refresh and the report
-- ---------------------------------------------------------------------

--- Ask everyone for fresh status, and compare the shared data with
--- them. Says what it did unless quiet: a silent button is
--- indistinguishable from a broken one.
function C.refresh(quiet)
    if ns.NetworkControl and not ns.NetworkControl.canTransfer() then
        if not quiet then ns.print("Synchronizacja wylaczona w Optymalizacji.",ns.C.warn) end
        return
    end
    if not ns.Access.check(not quiet) then return end
    ns.Store.requestRoster()

    if not IsInGuild() then
        if not quiet then
            ns.print(L["you're not in a guild, so there's no one to ask."], ns.C.warn)
        end

        return
    end

    ready, announced = true, true
    send("Q")
    sendStatus()

    local Config = ns.Config
    if Config and Config.request then
        Config.request()
    end

    if quiet then
        return
    end

    if lockedDown() then
        ns.print(L["asked the guild for fresh status, roles and raid groups. It goes out when messaging lockdown ends. /fg comms shows what comes back."])
    else
        ns.print(L["asked the guild for fresh status, roles and raid groups. /fg comms shows what comes back."])
    end
end

local function ago(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds < 120 then
        return L["%ds ago"]:format(seconds)
    end

    return L["%d min ago"]:format(math.floor(seconds / 60))
end

local function shortOr(name, none)
    return name and ns.shortName(name) or none
end

--- The raid groups in Config.stamps().groups that aren't tombstones.
local function liveGroups(groups)
    local count = 0
    for _, g in pairs(type(groups) == "table" and groups or {}) do
        if not g.deleted then
            count = count + 1
        end
    end

    return count
end

--- /fg comms. Run on two clients that can't see each other, it shows
--- which side the messages stop on.
function C.report()
    local st = C.stats
    local registered = C_ChatInfo and C_ChatInfo.IsAddonMessagePrefixRegistered
        and C_ChatInfo.IsAddonMessagePrefixRegistered(ns.PREFIX)

    ns.print(string.format(L["me: %s (GUID %s)%s"], tostring(ns.me()), ns.myGUID() and L["known"] or L["hidden"],
        C.caps() == "g" and L["; Guild Master"] or ""))
    -- The internal server this client is on and the guild's (Realms.lua):
    -- two clients that can't hear each other show here whether they are
    -- on two servers, and how each spells the other's.
    local R = ns.Realms
    local servers = {}
    for _, s in pairs(R.guildServers()) do
        servers[#servers + 1] = s
    end
    table.sort(servers)
    ns.print(string.format(L["server: %s (%s realm); the guild's servers: %s; names two members share: %d; roster rows left out under a name already taken: %d"],
        tostring(ns.realm()), R.label(ns.realm()), table.concat(servers, ", "), R.stats.shared, R.stats.duplicates))
    ns.print(string.format(L["prefix %s registered: %s; guild: %s; messaging lockdown: %s"],
        ns.PREFIX, tostring(registered), tostring(ns.myGuild()), lockedDown() and L["YES"] or L["no"]))
    ns.print(string.format(L["out: %d sent, %d refused, %d dropped, %d queued, %d tokens; last result %s%s; waited out lockdown %d times"],
        st.sent, st.refused, st.dropped, #queue, math.floor(tokens), tostring(st.lastResult),
        st.lastError and (" (" .. st.lastError .. ")") or "", st.lockdownWaits))
    ns.print(string.format(L["long messages: %d sent in %d chunks; %d put back together, %d expired unfinished"],
        st.largeSent, st.chunksSent, st.reassembled, st.chunksExpired))

    local ignored = {}
    for reason, n in pairs(st.ignored) do
        ignored[#ignored + 1] = reason .. " " .. n
    end
    table.sort(ignored)

    ns.print(string.format(L["in: %d heard; last %s from %s %s; ignored: %s"],
        st.heard, tostring(st.lastTag), tostring(st.lastFrom),
        st.lastAt and ago(GetTime() - st.lastAt) or L["never"],
        #ignored > 0 and table.concat(ignored, ", ") or L["none"]))

    local names, peers = {}, C.peers()
    for name in pairs(peers) do
        names[#names + 1] = name
    end
    table.sort(names)

    local list = {}
    for _, name in ipairs(names) do
        local p = peers[name]
        list[#list + 1] = string.format("%s%s, %s", ns.shortName(name), p.caps == "g" and " [GM]" or "",
            ago(GetTime() - p.heard))
    end
    ns.print(string.format(L["others with the addon (%d): %s"], #names,
        #list > 0 and table.concat(list, "; ") or L["none heard yet"]))

    -- Config's side of the channel: whether what guildmates send is being
    -- taken, or refused as not theirs to change.
    local cs = ns.Config and ns.Config.stats
    if type(cs) == "table" then
        local n = function(v) return math.floor(tonumber(v) or 0) end

        local kind, asOf, from = ns.Store.source()
        if kind == "shared" then
            ns.print(string.format(L["shared data: last changed by %s, %s."], shortOr(from, L["nobody yet"]),
                asOf and ago(ns.now() - asOf) or L["never"]))
        else
            ns.print(L["shared data: still asking the guild."])
        end

        ns.print(string.format(L["received: %d taken, %d refused (%d no newer, %d malformed); last from %s, %s."],
            n(cs.accepted), n(cs.rejected), n(cs.stale), n(cs.malformed),
            shortOr(cs.lastFrom, L["nobody yet"]), tonumber(cs.lastAt) and ago(ns.now() - cs.lastAt) or L["never"]))
        local list, heldN = {}, 0
        if ns.Config.heldReport then
            list, heldN = ns.Config.heldReport(4)
        end
        if heldN > 0 then
            local parts = {}
            for _, h in ipairs(list) do
                parts[#parts + 1] = L["%s by %s (%s)"]:format(h.key, tostring(h.by), h.why)
            end
            ns.print(string.format(L["held aside: %d; %s"], heldN, table.concat(parts, "; ")), ns.C.warn)
        end

        if ns.Config.stamps and ns.Config.summary then
            local st, sum = ns.Config.stamps(), ns.Config.summary()
            ns.print(string.format("Dane: %d grup raidowych, %d rol.",
                n(liveGroups(st.groups)), n(st.roles)))
            -- The raid events and what hangs off them, the alt
            -- links, and what the whole copy weighs: a first install is
            -- sent all of it, at about a message a second.
            ns.print(string.format(L["raids: %d events (%d upcoming, %d cancelled), %d signups, %d lineup places, %d attendance records, %d finalized; %d alt links."],
                n(st.events), n(sum.raidsUpcoming), n(st.cancelled), n(st.signups), n(st.lineup),
                n(st.records), n(st.finals), n(st.links)))
            -- Loot history, professions, craft requests.
            ns.print(string.format(L["loot: %d sessions, %d drops, %d edits, %d audit entries; %d professions; craft requests: %d (%d open), %d claims."],
                n(st.lootSessions), n(st.drops), n(st.lootEdits), n(st.audits),
                n(st.professions), n(st.requests), n(st.requestsOpen), n(st.craftClaims)))
            if ns.Config.sizes then
                ns.print(string.format(L["shared copy: %.1f KB on the wire; %d queued messages replaced by newer ones."],
                    n(ns.Config.sizes().total) / 1024, n(C.stats.replaced)))
            end
        end

        ns.print(string.format(L["compares: asked %d times; answered %d buckets, %d left to someone else, %d sent back."],
            n(cs.asked), n(cs.answers), n(cs.suppressed), n(cs.sentBack)))

        -- Items whose sender cannot have made them: someone writing
        -- another member's name into a change they send.
        local forged = n(cs.forged)
        if forged > 0 then
            ns.print(string.format(L["  of those refused, %d named an author who didn't send them."], forged), ns.C.warn)
        end
    else
        ns.print(L["shared data: the Config module isn't loaded."])
    end
end

-- ---------------------------------------------------------------------
-- Timers and login
-- ---------------------------------------------------------------------

ns.Performance.ticker("Timer Comms:857", 1, function()
    if ns.NetworkControl and not ns.NetworkControl.canTransfer() then return end
    tokens = math.min(BURST, tokens + 1)
    flush()
    expirePartials()
end)

ns.Performance.ticker("Timer Comms:864", 30, function()
    if ns.NetworkControl and not ns.NetworkControl.canTransfer() then return end
    local now, changed = GetTime(), false

    for name, p in pairs(peerTable) do
        if now - p.heard > PEER_TTL then
            peerTable[name] = nil
            changed = true
        end
    end

    if ready and IsInGuild() and now - lastStatusAt >= STATUS_EVERY then
        sendStatus()
    end

    if changed then
        ns.notify()
    end
end)

-- Something changed (the roster, usually): we may have become the Guild
-- Master, or stopped being it.
ns.onChange(function()
    if ready and IsInGuild() and C.caps() ~= lastCaps then
        sendStatus()
    end
end)

-- Joined a guild mid-session, or the guild was not yet known at login.
-- Left one: everyone we knew was in it.
ns.on("PLAYER_GUILD_UPDATE", function()
    if not ready then
        return
    end

    if IsInGuild() then
        if not announced then
            announced = true
            ns.Performance.after("Timer Comms:902", 2, function()
                if IsInGuild() then
                    C.refresh(true)
                end
            end)
        end
    elseif announced then
        announced = false
        wipe(peerTable)
        ns.notify()
    end
end)

ns.onReady(function()
    -- Retired version-audit history is not needed by any remaining module.
    -- Preserve all other guild cache fields and SavedVariables.
    if ns.db and type(ns.db.cache) == "table" then
        for _, entry in pairs(ns.db.cache) do
            if type(entry) == "table" then entry.versions = nil end
        end
    end
    local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
    if register then
        register(ns.PREFIX)
    end

    -- A moment for the guild to be known and the world to load. The query
    -- goes with our status, so the list of who has the addon fills now
    -- rather than at everyone's next heartbeat.
    ns.Performance.after("Timer Comms:931", 5, function()
        ready = true
        if IsInGuild() then
            announced = true
            send("Q")
            sendStatus()
        end
    end)
end)
