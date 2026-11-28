--[=[---------------------------------------------------------------------
  RaidAlert — "your raid is about to start", on whichever character of
  the account is logged in; and the notices about raid events in chat.

  WHO

  This account is going to an event (not cancelled) when one of its
  signups or lineup places says so (Raids.standing): a signup (by the
  character, or the one it brings) or a place of a character in the
  account's own list (Alts.mine), or of its player (Alts.myPlayer). Local
  data, so no link has to have settled. Going: placed on Confirmed or the
  Bench without a newest signup of can't come, or signed up coming,
  tentative or late.

  On a character outside that guild (in no guild, or another), the guild's
  copy as this account last saved it (ns.db.cache[guildKey].shared, read
  as it is, never changed) for every guild one of the account's
  characters is in: the alert says "(from your last session on <char>)",
  the last of the account's characters seen in that guild. No notices
  there: guild messages don't reach it.

  WHEN

  settings.raidAlertLead minutes before the start (30, 15, 10 or 5; 15
  when unset) and at the start. A login or /reload inside the window (the
  lead to 30 minutes after the start) alerts once ("started 10 minutes
  ago" past the start): from ns.onChange and a ticker, never at
  PLAYER_LOGIN (the guild may not be known yet), and in a guild only once
  this session's first compare has had its answers (Config.compared): the
  copy saved last session may hold a raid moved or cancelled since, and
  would alert at its old time. Once per event per moment for the whole
  account, whichever character is on: ns.db.raidAlerted[id .. ":" ..
  lead] and [id .. ":0"] (the start), each the start it was given for,
  dropped 7 days after it (as its signups are). A raid moved after one
  was given gets it again for its new start.

  HOW

  settings.raidAlerts: "full" (default) a chat line, a raid warning, the
  raid warning sound, the client's icon flashing, and a popup (its text
  says where the player stands: "You're confirmed as Healer, bringing
  Mirelle Hart." / "You're on the bench." / "You're on Ostrik Fell." when
  on another character than the one they bring; "Open Raid Signups",
  which shows that raid there, or, from another guild's saved copy, Okay
  alone: that character's tab isn't the guild's).
  The popup waits for the end of combat (PLAYER_REGEN_ENABLED) while
  InCombatLockdown(); the warning and the sound don't. "chat": the line
  alone. "off": nothing.

  NOTICES

  From Config.onTakenBatch, for changes received as they happened (C),
  never for what a compare's answers pass on: one line per kind of change
  per message, so a Repeat weekly of eight says it once ("new raids:
  Onyxia's Lair, Fri Oct 23, 8:00 PM, and 7 more weekly"). New events,
  to everyone; cancelled and moved ones, only to those going. None for an
  event already started.
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local RaidAlert = {}
ns.RaidAlert = RaidAlert

local TICK         = 10                 -- seconds between looks
local AFTER_START  = 30 * 60            -- the start's alert is still said this long after
local KEEP         = 7 * 24 * 60 * 60   -- a raidAlerted entry, past its event's start
local LEADS        = { [30] = true, [15] = true, [10] = true, [5] = true }
local DEFAULT_LEAD = 15
local POPUP        = "FOREVERGUILD_RAID_ALERT"
local POPUP_AWAY   = "FOREVERGUILD_RAID_ALERT_AWAY"   -- from another guild's saved copy: Okay alone

-- English, marked with ns.Lkey: read through L where the alert is worded.
local ROLE_NAMES   = { T = ns.Lkey("Tank"), H = ns.Lkey("Healer"), D = ns.Lkey("DPS") }
local STATUS_NAMES = { y = ns.Lkey("coming"), m = ns.Lkey("tentative"), l = ns.Lkey("late") }

-- For the tests and /fg comms.
RaidAlert.stats = { alerts = 0, popups = 0, notices = 0 }

local ready = false       -- PLAYER_LOGIN has passed
local lastPrune = nil
local lastLook = 0        -- GetTime() of the last look (at most one a second)
local waitingPopup        -- a popup held back until combat ends: { which, text, data }

local function bare(name)
    return ns.Store.bare(name)
end

local function short(name)
    return ns.shortName(name)
end

local function copy(t)
    local out = {}
    for k, v in pairs(t) do
        out[k] = v
    end

    return out
end

--- The lead in minutes (one of LEADS, else the default).
function RaidAlert.lead()
    local v = ns.settings and tonumber(ns.settings.raidAlertLead)

    return (v and LEADS[v]) and v or DEFAULT_LEAD
end

--- "full", "chat" or "off" (anything else: "full").
function RaidAlert.mode()
    local v = ns.settings and ns.settings.raidAlerts
    if v == "chat" or v == "off" then
        return v
    end

    return "full"
end

--- The account's alerts already given (see WHEN), or nil before
--- SavedVariables are read.
local function given()
    local db = ns.db
    if not db then
        return nil
    end
    if type(db.raidAlerted) ~= "table" then
        db.raidAlerted = {}
    end

    return db.raidAlerted
end

-- ---------------------------------------------------------------------
-- Who: this account's characters and player in a guild
-- ---------------------------------------------------------------------

--- This account's characters (names without realm -> true) and player
--- (its main) in a guild, from the local list; in the guild we are in,
--- with what the links add.
local function accountIn(gk)
    local chars = {}
    for _, c in ipairs(ns.myCharacters(gk)) do
        chars[bare(c.name)] = true
    end

    local guid = ns.mainGUID(gk)
    local list = ns.db and ns.db.characters
    local main = guid and type(list) == "table" and list[guid]
    local player = type(main) == "table" and main.name or nil

    if gk == ns.guildKey() then
        for _, c in ipairs(ns.Alts.mine()) do
            chars[bare(c.name)] = true
        end
        local me = ns.me()
        if ns.Store.member(me) then
            chars[bare(me)] = true
        end
        player = ns.Alts.myPlayer()
        for _, c in ipairs(ns.Alts.charactersOf(player)) do
            chars[bare(c)] = true
        end
    end

    if player then
        chars[bare(player)] = true
    end

    return chars, player and bare(player) or nil
end

--- The character logged in now, by its full name when this account has
--- ever learned it.
local function current()
    local guid = ns.myGUID()
    local list = ns.db and ns.db.characters
    local c = guid and type(list) == "table" and list[guid]
    if type(c) == "table" and type(c.name) == "string" then
        return c.name
    end

    return ns.me()
end

--- The last of this account's characters seen in a guild (for "from
--- your last session on <char>"): the one whose row was read there last.
local function lastOn(gk)
    local name = ns.db and type(ns.db.lastOn) == "table" and ns.db.lastOn[gk]

    return type(name) == "string" and name or nil
end

--- Is event e's alert window (lead seconds before the start to 30
--- minutes after it) open at now, or within margin seconds of it?
local function near(e, now, lead, margin)
    margin = margin or 0
    return type(e) == "table" and not e.removed and not e.cancelled and type(e.at) == "number"
        and type(e.id) == "string" and now + margin >= e.at - lead and now - margin <= e.at + AFTER_START
end

-- What is read from the copies is kept a minute (and dropped as soon as
-- anything changes: ns.onChange), not read on every look: Config.each
-- walks the whole copy. MARGIN: how far ahead and back it reaches, so
-- each look in that minute only has to check the clock.
local MARGIN = 60
local LONGEST_LEAD = 30 * 60
local soon = { list = nil, at = 0 }                      -- the guild's events that could be near
local kept = { list = nil, at = 0, lead = nil, gk = nil }  -- going()'s answer

local function soonEvents(now)
    local revision = ns.Config.performanceRevision()
    local guild = ns.guildKey()
    if not soon.list or soon.guild ~= guild or soon.revision ~= revision
        or now - soon.at >= MARGIN or now < soon.at then
        local list = {}
        ns.Config.each("E", function(_, e)
            if near(e, now, LONGEST_LEAD, MARGIN) then
                list[#list + 1] = copy(e)
            end
        end)
        soon.list, soon.at, soon.guild = list, now, guild
        soon.revision = ns.Config.performanceRevision()
    end

    return soon.list
end

--- The events this account is going to whose alert window is open now
--- or within MARGIN: { e, standing, player, from } each, from the copy of
--- the guild we are in (Config) and, for every other guild of the
--- account's characters, from its saved copy (from names the character
--- that saw it last). nil while we are in a guild whose name isn't known
--- yet.
local function going(now, lead)
    local out = {}
    local gk = ns.guildKey()
    if IsInGuild() and not gk then
        return nil
    end

    -- The guild's copy as saved last session may be out of date (see
    -- WHEN): nothing until the first compare has had its answers.
    local Config = ns.Config
    if gk and not Config.compared() then
        return nil
    end

    if gk then
        local events = {}
        for _, e in ipairs(soonEvents(now)) do
            if near(e, now, lead, MARGIN) then
                events[#events + 1] = e
            end
        end

        if #events > 0 then
            local chars, player = accountIn(gk)
            for _, e in ipairs(events) do
                local signups, places = {}, {}
                Config.each("N", function(_, n) signups[#signups + 1] = n end, e.id)
                Config.each("M", function(_, m) places[#places + 1] = m end, e.id)
                local s = ns.Raids.standing(signups, places, chars, player)
                if s.going then
                    out[#out + 1] = { e = e, standing = s, player = player }
                end
            end
        end
    end

    -- The other guilds this account has characters in: their saved copies.
    local seen = {}
    local cache = ns.db and ns.db.cache
    for _, c in pairs(ns.db and ns.db.characters or {}) do
        local other = type(c) == "table" and c.guildKey
        local entry = type(other) == "string" and other ~= gk and not seen[other] and type(cache) == "table" and cache[other]
        if entry and type(entry.shared) == "table" then
            seen[other] = true
            local events, signups, places, wanted = {}, {}, {}, {}
            for key, item in pairs(entry.shared) do
                if type(key) == "string" and key:sub(1, 2) == "E:" and near(item, now, lead, MARGIN) then
                    events[#events + 1] = item
                    wanted[item.id] = true
                end
            end

            if #events > 0 then
                for key, item in pairs(entry.shared) do
                    local kind, which = Config.keyKind(key)
                    if wanted[which] and (kind == "N" or kind == "M") then
                        local t = kind == "N" and signups or places
                        t[which] = t[which] or {}
                        t[which][#t[which] + 1] = item
                    end
                end
                local chars, player = accountIn(other)
                for _, e in ipairs(events) do
                    local s = ns.Raids.standing(signups[e.id], places[e.id], chars, player)
                    if s.going then
                        out[#out + 1] = { e = copy(e), standing = s, player = player, from = lastOn(other) or player }
                    end
                end
            end
        end
    end

    return out
end

-- ---------------------------------------------------------------------
-- How
-- ---------------------------------------------------------------------

--- Where the player stands, in a sentence or two (see HOW).
local function standingText(g)
    local s = g.standing
    local n = s.signup
    local bring = n and (n.bring or n.char) or nil
    local role = n and n.role and ROLE_NAMES[n.role] and L[ROLE_NAMES[n.role]] or nil

    -- One sentence per case (a translation may order its words its own way).
    local text
    if s.lane == "c" then
        if role and bring then
            text = L["You're confirmed as %s, bringing %s."]:format(role, short(bring))
        elseif role then
            text = L["You're confirmed as %s."]:format(role)
        elseif bring then
            text = L["You're confirmed, bringing %s."]:format(short(bring))
        else
            text = L["You're confirmed."]
        end
    elseif s.lane == "b" then
        text = L["You're on the bench."]
    else
        local as = L[STATUS_NAMES[n and n.status] or STATUS_NAMES.y]
        if role and bring then
            text = L["You're signed up as %s (%s), bringing %s."]:format(as, role, short(bring))
        elseif role then
            text = L["You're signed up as %s (%s)."]:format(as, role)
        elseif bring then
            text = L["You're signed up as %s, bringing %s."]:format(as, short(bring))
        else
            text = L["You're signed up as %s."]:format(as)
        end
    end

    -- On another character than the one they bring (or, placed without a
    -- signup, than the player).
    local want = bring or g.player
    local now = current()
    if want and now and bare(want) ~= bare(now) then
        text = text .. " " .. L["You're on %s."]:format(short(now))
    end

    return text
end

-- "Open Raid Signups" opens the tab on the raid the alert is about (data
-- = { id }), whatever was picked there before.
StaticPopupDialogs[POPUP] = {
    text           = "%s",
    button1        = ns.Lkey("Open Raid Signups"),   -- set in the player's language as it shows (showPopup)
    button2        = OKAY or "Okay",
    timeout        = 0,
    whileDead      = true,
    hideOnEscape   = true,
    preferredIndex = 3,
    OnAccept = function(_, data)
        local id = type(data) == "table" and data.id or nil
        if id and ns.RaidsTab and ns.RaidsTab.show then
            ns.RaidsTab.show(id)
        end
        if ns.UI and ns.UI.open then
            ns.UI.open("raids")
        end
    end,
}

-- An alert from another guild's saved copy: this character's tab is
-- another guild's (or none), so there is nothing to open.
StaticPopupDialogs[POPUP_AWAY] = {
    text           = "%s",
    button1        = OKAY or "Okay",
    timeout        = 0,
    whileDead      = true,
    hideOnEscape   = true,
    preferredIndex = 3,
}

local function showPopup(which, text, data)
    if InCombatLockdown and InCombatLockdown() then
        waitingPopup = { which = which, text = text, data = data }

        return
    end

    waitingPopup = nil
    RaidAlert.stats.popups = RaidAlert.stats.popups + 1
    -- The button's words, in the language chosen now (the dialog is
    -- defined while the files load, before the setting is read).
    if which == POPUP and StaticPopupDialogs[POPUP] then
        StaticPopupDialogs[POPUP].button1 = L["Open Raid Signups"]
    end
    StaticPopup_Show(which, text, nil, data)
end

--- Say it: moment "lead" (before the start) or "start" (at it, or past).
local function alert(g, moment, now)
    local e = g.e
    local head
    if moment == "lead" then
        head = L["%s starts in %s"]:format(e.title, ns.Time.span(e.at - now))
    elseif now - e.at < 60 then
        head = L["%s is starting now"]:format(e.title)
    else
        head = L["%s started %s ago"]:format(e.title, ns.Time.span(now - e.at))
    end

    local where = standingText(g)
    local from = g.from and (" " .. L["(from your last session on %s)"]:format(short(g.from))) or ""
    RaidAlert.stats.alerts = RaidAlert.stats.alerts + 1

    ns.print(L["raid: %s (%s). %s%s"]:format(head, ns.Time.clock(e.at), where, from), ns.C.warn)

    if RaidAlert.mode() ~= "full" then
        return
    end

    if RaidNotice_AddMessage and RaidWarningFrame then
        pcall(RaidNotice_AddMessage, RaidWarningFrame, head .. ".", ChatTypeInfo and ChatTypeInfo["RAID_WARNING"])
    end
    if PlaySound then
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
    end
    if FlashClientIcon then
        pcall(FlashClientIcon)
    end

    showPopup(g.from and POPUP_AWAY or POPUP, head .. ". " .. where .. from, { id = e.id })
end

--- Look for an alert due now (see WHEN), and give it once.
function RaidAlert.check()
    if not ns.Access.allowed() then return end
    if not ready or not ns.db or not ns.Config or RaidAlert.mode() == "off" then
        return
    end
    if GetTime() - lastLook < 1 then
        return
    end
    lastLook = GetTime()

    local now = ns.now()
    local done = given()
    if not lastPrune or now < lastPrune or now - lastPrune >= 60 then
        lastPrune = now
        for key, at in pairs(done) do
            if type(at) ~= "number" or at < now - KEEP then done[key] = nil end
        end
    end

    local lead = RaidAlert.lead()
    local gk = ns.guildKey()
    local list = kept.list
    if not (list and kept.lead == lead and kept.gk == gk and now >= kept.at and now - kept.at < MARGIN) then
        list = going(now, lead * 60)
        if not list then
            return
        end

        table.sort(list, function(a, b)
            if a.e.at ~= b.e.at then
                return a.e.at < b.e.at
            end

            return a.e.id < b.e.id
        end)
        kept.list, kept.at, kept.lead, kept.gk = list, now, lead, gk
    end

    -- The kept list reaches a minute either way: only those whose window
    -- is open now. A moment counts as given for the start it was given
    -- for: a raid moved since is told again, for its new start.
    for _, g in ipairs(list) do
        local e = g.e
        local early, start = e.id .. ":" .. lead, e.id .. ":0"
        if near(e, now, lead * 60) then
            if now < e.at then
                if done[early] ~= e.at then
                    done[early] = e.at
                    alert(g, "lead", now)
                end
            elseif done[start] ~= e.at then
                -- Past the start the early one has nothing left to say.
                done[start] = e.at
                done[early] = e.at
                alert(g, "start", now)
            end
        end
    end
end

-- ---------------------------------------------------------------------
-- Notices
-- ---------------------------------------------------------------------

--- Is this account going to event e of the guild we are in?
local function goingTo(e)
    local Config = ns.Config
    local signups, places = {}, {}
    Config.each("N", function(_, n) signups[#signups + 1] = n end, e.id)
    Config.each("M", function(_, m) places[#places + 1] = m end, e.id)
    local chars, player = accountIn(ns.guildKey())

    return ns.Raids.standing(signups, places, chars, player).going
end

local function byStart(a, b)
    if a.at ~= b.at then
        return a.at < b.at
    end

    return a.id < b.id
end

--- "and 7 more weekly" / "and 2 more" / "" for a group of events.
local function more(list)
    if #list < 2 then
        return ""
    end

    local series = list[1].series
    for _, e in ipairs(list) do
        if not series or e.series ~= series then
            series = nil
        end
    end

    if series then
        return L[", and %d more weekly"]:format(#list - 1)
    end

    return L[", and %d more"]:format(#list - 1)
end

local function say(text)
    RaidAlert.stats.notices = RaidAlert.stats.notices + 1
    ns.print(text)
end

--- One message's raid events taken: a line per kind of change.
local function notices(events)
    local now = ns.now()
    local news, cancelled, moved = {}, {}, {}

    for _, ev in ipairs(events) do
        local a, b = ev.after, ev.before
        if ev.live and type(ev.key) == "string" and ev.key:sub(1, 2) == "E:" and type(a) == "table"
            and not a.removed and type(a.at) == "number" and a.at > now then
            if not b then
                -- Fresh: an event's first version is stamped when it was made.
                if not a.cancelled and a.t == a.created then
                    news[#news + 1] = a
                end
            elseif not b.removed then
                if a.cancelled and not b.cancelled then
                    cancelled[#cancelled + 1] = a
                elseif not a.cancelled and a.at ~= b.at then
                    moved[#moved + 1] = { id = a.id, at = a.at, was = b.at, title = a.title, series = a.series }
                end
            end
        end
    end

    if #news > 0 then
        table.sort(news, byStart)
        local e = news[1]
        if #news == 1 then
            say(L["new raid: %s, %s, by %s. /fg raids"]:format(e.title, ns.Time.format(e.at), short(e.creator)))
        else
            say(L["new raids: %s, %s%s. /fg raids"]:format(e.title, ns.Time.format(e.at), more(news)))
        end
    end

    local mine = {}
    for _, e in ipairs(cancelled) do
        if goingTo(e) then
            mine[#mine + 1] = e
        end
    end
    if #mine > 0 then
        table.sort(mine, byStart)
        local e = mine[1]
        if #mine == 1 then
            say(L["raid cancelled: %s, %s."]:format(e.title, ns.Time.format(e.at)))
        else
            say(L["raids cancelled: %s, %s%s."]:format(e.title, ns.Time.format(e.at), more(mine)))
        end
    end

    mine = {}
    for _, m in ipairs(moved) do
        if goingTo(m) then
            mine[#mine + 1] = m
        end
    end
    if #mine > 0 then
        table.sort(mine, byStart)
        local m = mine[1]
        if #mine == 1 then
            say(L["raid moved: %s is now %s (was %s)."]:format(m.title, ns.Time.format(m.at), ns.Time.format(m.was)))
        else
            say(L["raids moved: %s is now %s (was %s)%s."]:format(m.title, ns.Time.format(m.at), ns.Time.format(m.was),
                more(mine)))
        end
    end
end

-- ---------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------

if ns.Config and ns.Config.onTakenBatch then
    ns.Config.onTakenBatch(notices)
end

-- The last of this account's characters seen in each guild, for the
-- alerts read from a saved copy. Anything may have changed: the events
-- near now are read again.
ns.onChange(function()
    if ns.notifiedLightOnly and ns.notifiedLightOnly() then return end
    -- Event index depends only on guild, Config revision and time;
    -- roster/alt changes still invalidate personal standing immediately.
    kept.list = nil

    local gk = ns.guildKey()
    if gk and ns.db and ns.Store.selfRead() and ns.Store.member(ns.me()) then
        ns.db.lastOn = type(ns.db.lastOn) == "table" and ns.db.lastOn or {}
        ns.db.lastOn[gk] = ns.me()
    end

    -- Alert delivery remains on the existing ten-second ticker.
end)

C_Timer.NewTicker(TICK, function()
    local start = ns.Performance.begin()
    RaidAlert.check()
    ns.Performance.finish("RaidAlert", start)
end)

ns.onIfExists("PLAYER_REGEN_ENABLED", function()
    if waitingPopup then
        showPopup(waitingPopup.which, waitingPopup.text, waitingPopup.data)
    end
end)

ns.onReady(function()
    ready = true
end)
