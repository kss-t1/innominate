--[[---------------------------------------------------------------------
  TabAttendance — the Attendance tab: who came to each raid, and every
  player's attendance over the last 30, 60 or 90 days.

  Everyone sees it; those with the Raid leader right correct it. What it
  shows is Attendance.lua's (recorded from the raid group by those with
  the right, derived from their records, finalized, corrected: see that
  file). This tab only reads it, and asks Attendance for a change; every
  client the change reaches checks it again.

  TWO VIEWS

    Players  every player's attendance over the last 30, 60 or 90 days,
             of every raid or of one raid team's (A to Z): raids,
             present, late, left early, absent, no answer, excused, and
             the share they were there (present, late or left early, of
             the raids that count: excused ones don't, no answer counts
             like absent), the highest first. A player's alts are folded
             into them: the row is the player's, its tooltip lists their
             characters.
    Raids    the raids down the left: the one going on now at the top
             (from 15 minutes before its start, when recording begins),
             then those held in the last 90 days (a final's horizon),
             newest first; cancelled ones never. Beside them the raid
             picked: when, who recorded it, how many samples, how much of
             it they covered, and each player's mark: the final one, the
             one its records give so far (not final yet), or "Not
             recorded" for everyone expected (Confirmed, signed up) when
             nobody recorded it. A correction shows with a *. Beside it
             how they signed up: their place on the lineup, else their
             answer ("Can't come", in red, for a place whose player then
             said so). The pane cuts what doesn't fit: the raid's lines
             come whole in their tooltip.

  THOSE WITH THE RIGHT

  A click (or right-click) on a player: Present, Late, Left early,
  Absent, Excused, or Clear correction. "Add player…" adds a guild member
  the records missed, by name (present; correct the mark after).
  "Finalize", once the raid is over, makes the marks as they stand the
  final ones, every correction kept (until then its records still come,
  and no final is made by itself once there is one); "Finalize again"
  while the raid's records are still held, for a record that came after
  the final (a player it saw who isn't in the final says so). "Confirmed
  present", for a raid nobody recorded, marks everyone on Confirmed
  present once the raid is over (until then a record may still come, and
  a correction would outweigh it). The line beside the buttons says what
  happened (whole on hover), and a failure goes to chat as well. The raid
  shown stays once one of these is started on it, as if it was picked.
  Members see the same, without the menus; on an alt whose main has the
  right the line says so (Raids.rightNote).

  THE HEADER PILL

  "Recording attendance" while this client records (Attendance.
  recording), or the reason it doesn't while in a raid's group (no right
  on this character, no raid matches the group, the roster not read yet,
  the game hiding the raid's members). Nothing otherwise.

  BEFORE THE GUILD HAS ANSWERED

  As Raid Signups: not in a guild, it says so; before this session's
  first compare, "Asking the guild for raids…" with what is here so far
  dimmed, the changes waiting. Once it has answered, with no raid to
  show: "No raids held yet." (or "No raids in the last 90 days.", when
  only older ones are held), and the next raid to come; with none to come
  and none ever held, that officers with Raid leader create them in Raid
  Signups.

  THE PANE

  606 x 410 at the window's smallest. Players: the numbers in fixed
  columns, the name taking what is left (140 px there). Raids: the list
  of raids 210 wide (a third of the pane once it is wider, at most 300),
  the raid in the rest.

  What each view shows is worked out again when something changed
  (ns.onChange: this tab redraws itself then, as UI.refresh, which runs
  first, still had the old), when a filter or the raid picked changes,
  or after 30 seconds (the clock alone moves a raid from live to over);
  the window's 5-second ticker otherwise redraws what it has. Reading
  every raid of 90 days walks the whole copy several times. The pill is
  read every time: it is this client's own state.
-----------------------------------------------------------------------]]

local _, ns = ...
local L = ns.L

local S = ns.Skin

local Tab = {}
ns.AttendanceTab = Tab

local DAY = 24 * 60 * 60

-- The pane's top row: the two views on the left, the pill on the right.
-- Under it the Players view's filters, and the Raids view's lists.
local VIEW_W, VIEW_H, VIEW_GAP = 72, 22, 4
local BODY_Y          = -(VIEW_H + 6)
local FILTER_H        = 22
local PLAYERS_LIST_Y  = -(FILTER_H + 6)
local DAY_W, DAY_GAP  = 60, 4
local TEAM_W          = 150
local PILL_ROOM       = 12              -- kept clear between the views and the pill

-- The Raids view: the list of raids, then the raid picked, from the top:
-- its title and pill, three lines, the action row, the Add player row
-- while it is open, the players.
local RAIDS_MIN_W, RAIDS_MAX_W, RAIDS_SHARE = 210, 300, 0.34
local DETAIL_GAP     = 10
local LINE_Y         = { -24, -40, -56 }
local ACTION_Y       = -74
local BUTTON_H       = 22
local ROW_STEP       = 26
local FINALIZE_W, ADD_W, CONFIRM_W, BUTTON_GAP = 92, 86, 120, 6
local CONFIRM_ALL_W, FORCE_W, DELETE_W = 156, 113, 79
local ADD_BUTTON_W, CANCEL_W = 56, 60
local STATUS_H       = 26

local DAYS        = { 30, 60, 90 }
local SOON        = 15 * 60             -- "now" from this long before a start (recording begins)
local LIST_DAYS   = 90                  -- the Raids view: raids of this many days (a final's horizon)
local RECORDS_KEPT = 7 * DAY            -- records, signups and the lineup: past the start (Config)
local CACHE_SECONDS = 30
local DIM_ALPHA   = 0.55                -- what is here so far, before the guild has answered
local SHOW_SAVED, SHOW_FAILED = 8, 30

-- Words written here at file scope are keys (ns.Lkey), translated where
-- they are drawn: L[v.label], L[MARK_TEXT[m]], L[STANDING_TEXT[k]].
local VIEWS = {
    { key = "players", label = ns.Lkey("Players") },
    { key = "raids",   label = ns.Lkey("Raids") },
}

-- Marks: the order a raid's players are listed in, their words and colours.
local MARK_RANK = { p = 1, l = 2, e = 3, a = 4, n = 5, x = 6 }
local MARK_TEXT = {
    p = ns.Lkey("Present"), l = ns.Lkey("Late"), e = ns.Lkey("Left early"), a = ns.Lkey("Absent"),
    n = ns.Lkey("No answer"), x = ns.Lkey("Excused"),
}
local MARK_HEX  = { p = S.hex.ok, l = S.hex.gold, e = S.hex.gold, a = S.hex.olympus, n = S.hex.olympus, x = S.hex.dim }
local COUNT_ORDER = { "p", "l", "e", "a", "n", "x" }
-- What may be corrected to: every mark but no answer, which is derived.
local FIXES = { "p", "l", "e", "a", "x" }

local STANDING_TEXT = {
    c = ns.Lkey("Confirmed"), b = ns.Lkey("Bench"), y = ns.Lkey("Coming"), m = ns.Lkey("Tentative"),
    l = ns.Lkey("Late"), n = ns.Lkey("Can't"),
}

local ARROW_DOWN = "Interface\\Buttons\\Arrow-Down-Up"

-- The tab's words, in English (keys: ns.Lkey, or another area's constant).
-- TEXT.X reads them in the player's language, looked up on every read: at
-- file scope the Language setting isn't loaded yet.
local TEXT_EN = {
    NOT_IN_GUILD    = ns.Raids.NOT_IN_GUILD,
    ASKING          = ns.Raids.ASKING,
    NONE_YET        = ns.Lkey("No raids held yet."),
    NONE_LATELY     = ns.Lkey("No raids in the last 90 days."),
    CREATE          = ns.Lkey("Officers with Raid leader create them in Raid Signups."),
    NEXT            = ns.Lkey("The next: %s, %s."),
    NO_PLAYERS      = ns.Lkey("Nobody's attendance in the last %d days."),
    NO_PLAYERS_TEAM = ns.Lkey("Nobody's attendance for %s in the last %d days."),
    SO_FAR          = ns.Lkey("Nothing here so far."),
    NO_RAIDS        = ns.Lkey("None in the last 90 days."),
    PICK            = ns.Lkey("Pick a raid on the left."),
    GONE            = ns.Lkey("That raid isn't in your copy any more."),
    NOBODY          = ns.Lkey("Nobody signed up or seen."),
    RECORDING       = ns.Lkey("Recording attendance"),
    NOT_RECORDED    = ns.Attendance.NOT_RECORDED,
    NOT_YET         = ns.Lkey("Not recorded yet."),
    NOBODY_RECORDED = ns.Lkey("Not recorded: nobody with Raid leader recorded it."),
    RECORDS_GONE    = ns.Lkey("Its records are gone: they're kept 7 days after the raid."),
    MEMBER_NOTE     = ns.Lkey("Officers with Raid leader correct attendance."),
    ALL_TEAMS       = ns.Lkey("All teams"),
    PLAYERS         = ns.Lkey("%d players"),
    ONE_PLAYER      = ns.Lkey("1 player"),
    FINALIZE        = ns.Lkey("Finalize"),
    FINALIZE_AGAIN  = ns.Lkey("Finalize again"),
    ADD             = ns.Lkey("Add player…"),
    CONFIRMED       = ns.Lkey("Confirmed present"),
    ADD_PLACEHOLDER = ns.Lkey("A guild member's name"),
    FINALIZE_ASK    = ns.Lkey("Finalize the attendance of %s (%s)? The marks as they stand now become the final ones; every correction stays."),
    FINALIZE_AGAIN_ASK = ns.Lkey("Finalize %s again? The marks are taken again from its records as they are now; every correction stays."),
    FINALIZED       = ns.Lkey("Finalized."),
    FINAL_GONE      = ns.Lkey("Finalized: there are no records to take its marks from again."),
    NO_EVENT        = ns.Attendance.NO_EVENT,
    NOT_STARTED     = ns.Attendance.NOT_STARTED,
    FINALIZE_LATER  = ns.Lkey("Once the raid is over: until then its attendance is still being recorded, and a final made now would leave out everyone seen after it."),
    SEEN_NOT_FINAL  = ns.Lkey("Seen, but not in the final: it was made before this record came."),
    RECORDS_NOW     = ns.Lkey("The records now say %s: the final was made before a record came."),
    SEEN_AGAIN      = ns.Lkey("Finalize again marks them from the records."),
    CONFIRMED_ASK   = ns.Lkey("Mark everyone on Confirmed for %s present (%d)? Each is a correction you can clear."),
    CONFIRMED_DONE  = ns.Lkey("Marked %d present."),
    CONFIRMED_NONE  = ns.Lkey("Nobody on Confirmed can come."),
    CONFIRMED_LATER = ns.Lkey("Once the raid is over: until then, someone with Raid leader may still record it."),
    CONFIRMED_TIP   = ns.Lkey("Marks everyone on Confirmed present: a correction each, which you can clear."),
    CANT_COME       = ns.Lkey("Can't come"),
    MARKED          = ns.Lkey("%s: %s."),
    CLEARED         = ns.Lkey("Correction cleared for %s."),
    NOTHING_TO_CLEAR = ns.Lkey("Nothing is corrected for %s."),
    ADDED           = ns.Lkey("%s added, present."),
    ADD_EMPTY       = ns.Lkey("Type a guild member's name."),
    ADD_NONE        = ns.Lkey("No guild member is called %s."),
    ADD_SEVERAL     = ns.Lkey("%d guild members match %s: %s. Type more of the name."),
    CORRECT_TIP     = ns.Lkey("Click to correct."),
    COUNTED         = ns.Lkey("Present, late and left early count as there; absent and no answer as not; excused raids don't count."),
}
local TEXT = setmetatable({}, {
    __index = function(_, key)
        local en = TEXT_EN[key]

        return en and L[en]
    end,
})
Tab.TEXT = TEXT

-- This session's choices: the view, the Players view's period and raid
-- team (nil: all), the raid picked (and whether the player picked it, or
-- the tab did: the first listed, the one going on now once there is one),
-- the Add player row open, and the last change's result ({ ok, text,
-- expires }).
local view     = "players"
local days     = 30
local team     = nil
local selected = nil
local chosen   = false
local adding   = false
local status   = nil

-- The pane, once built.
local shown

local refresh

-- ---------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------

local function bare(name)
    return ns.Store.bare(name)
end

--- "A", "A and B", "A, B and C".
local function joinAnd(list)
    if #list <= 1 then
        return list[1] or ""
    end

    return L["%s and %s"]:format(table.concat(list, ", ", 1, #list - 1), list[#list])
end

-- Dim words written in place below (" (you)", "* corrected"): dim()
-- looks its text up, so they are keys; any other text reads as itself.
local DIM_WORDS = { ns.Lkey(" (you)"), ns.Lkey("* corrected") }

--- text dimmed, in the player's language when it is a key.
local function dim(text)
    return S.hex.dim .. L[text] .. "|r"
end

--- A player as the roster shows them: in their class colour, by name.
local function playerName(full)
    local m = ns.Store.member(full)

    return ns.UI.classColoured(m and m.name or full, m and m.class)
end

local function short(full)
    return ns.shortName(full) or full
end

--- "Oct 23": a raid's day on the realm's clock, for the narrow list.
local function dayText(at)
    local day = ns.Time.day(at)

    return day:match("^%a+ (.+)$") or day
end

--- "12" in the list's text colour, or a dim "0".
local function number(n)
    n = n or 0
    if n == 0 then
        return dim("0")
    end

    return ("%d"):format(n)
end

--- Attendance colour bands: 75-100 green, 50-74 yellow, 25-49 orange, 0-24 red.
-- Comparison uses the same rounded integer that the player sees.
local function pctText(pct)
    if pct == nil then return dim("—") end
    local shown = math.max(0, math.min(100, math.floor(pct * 100 + 0.5)))
    local hex
    if shown >= 75 then
        hex = S.hex.ok
    elseif shown >= 50 then
        hex = "|cffffdd55"   -- yellow
    elseif shown >= 25 then
        hex = "|cffff9933"   -- orange
    else
        hex = S.hex.olympus -- red
    end
    return hex .. tostring(shown) .. "%|r"
end

-- Minutes from the start, as the Seen column shows them: "-15", "0", "180".
local function minuteText(m)
    return ("%d"):format(math.floor(m))
end

--- "1 sample", "12 samples".
local function samplesText(n)
    return n == 1 and L["1 sample"] or L["%d samples"]:format(n)
end

--- Why a change can't be made from here now, or nil.
local function blocked()
    local state, why = ns.Raids.readiness()
    if state == "noguild" then
        return why
    elseif state == "asking" then
        return ns.Raids.NOT_READY
    end
    if not ns.Store.member(ns.me()) then
        return ns.Raids.NOT_ON_ROSTER
    end
    if not ns.Raids.canManage() then
        return ns.Raids.NOT_RAIDS
    end

    return nil
end

--- Run fn(pane) the way the window runs a tab's refresh: an error is
--- reported, never raised through the caller (a change signal's other
--- listeners, a button's click).
local function protected(fn, pane)
    local handler = geterrorhandler and geterrorhandler()
    if not handler then
        -- Outside the client (tests): unprotected, so it fails loudly.
        return fn(pane)
    end

    xpcall(function() fn(pane) end, handler)
end

--- Draw the pane again now, if it is on screen.
local function redraw()
    if shown and shown:IsVisible() then
        protected(refresh, shown)
    end
end

--- The raid shown is kept once something is started on it (Add player…,
--- a player's menu, Finalize, Confirmed present), as if it was picked:
--- the tab's own pick (the first listed) would move to a raid that comes
--- on now, and take the half-typed name or the menu's raid with it.
local function pin()
    if selected then
        chosen = true
    end
end

-- ---------------------------------------------------------------------
-- What the views show, worked out again only when it may have changed
-- ---------------------------------------------------------------------

-- [name] = { key, at, value, stale }
local cache = {}

local function cached(name, key, fn)
    local c = cache[name]
    local now = GetTime()
    if c and not c.stale and c.key == key and now >= c.at and now - c.at < CACHE_SECONDS then
        return c.value
    end

    local value = fn()
    cache[name] = { key = key, at = now, value = value }

    return value
end

--- Something changed: everything is worked out again at the next draw.
local function forget()
    for _, c in pairs(cache) do
        c.stale = true
    end
end

--- The raid teams this viewer sees (A to Z; hidden ones only for those
--- who build them, as everywhere else), and the one with this id.
local function teams()
    local me = ns.me()

    return ns.Store.groups(ns.Store.member(me) ~= nil and ns.Store.can(me, "build"))
end

local function teamOf(list, id)
    for _, g in ipairs(list) do
        if g.id == id then
            return g
        end
    end

    return nil
end

--- The raids the Raids view lists, as of now: { live = { ... }, past =
--- { ... }, next }, each { id, title, at, dur, team, state = "soon" |
--- "live" | "ended", final, corrected, recorded }. Live: from SOON before
--- the start to the end, soonest first. Past: held in the last LIST_DAYS
--- days, newest first. Cancelled raids never; a final whose raid this
--- copy lacks, from what the final says. For the pane with nothing to
--- show: next, the soonest raid still to come (title, at), and older,
--- whether any raid was held before those days.
local function raidList(now)
    local Config = ns.Config
    local finals, recorded, known = {}, {}, {}
    local nextRaid, older
    Config.each("F", function(_, f, id)
        finals[id] = f
    end)
    Config.each("W", function(_, w, id)
        if w.n >= 1 and w.cover then
            recorded[id] = true
        end
    end)

    local from = now - LIST_DAYS * DAY
    local live, past, upcoming = {}, {}, {}
    local function add(list, r)
        local f = finals[r.id]
        r.final = f ~= nil and f.final == true
        r.corrected = f ~= nil and next(f.fixes or {}) ~= nil
        r.recorded = recorded[r.id] == true
        list[#list + 1] = r
    end

    Config.each("E", function(_, e)
        known[e.id] = true
        if e.removed or e.cancelled then
            return
        end

        local r = { id = e.id, title = e.title, at = e.at, dur = e.dur, team = e.team }
        if now >= e.at + e.dur * 60 or (finals[e.id] and finals[e.id].final) then
            if e.at >= from then
                r.state = "ended"
                add(past, r)
            else
                older = true
            end
        elseif now >= e.at - SOON then
            r.state = now >= e.at and "live" or "soon"
            add(live, r)
        else
            r.state = "planned"
            add(upcoming, r)
            if not nextRaid or e.at < nextRaid.at or (e.at == nextRaid.at and e.id < nextRaid.id) then
                nextRaid = { id = e.id, title = e.title, at = e.at }
            end
        end
    end)

    for id, f in pairs(finals) do
        if not known[id] and f.at >= from and f.at <= now then
            add(past, { id = id, title = (f.title ~= "" and f.title) or L["Raid"], at = f.at, team = f.team, state = "ended" })
        end
    end

    table.sort(upcoming, function(a, b)
        if a.at ~= b.at then return a.at < b.at end
        return a.id < b.id
    end)
    table.sort(live, function(a, b)
        if a.at ~= b.at then
            return a.at < b.at
        end

        return a.id < b.id
    end)
    table.sort(past, function(a, b)
        if a.at ~= b.at then
            return a.at > b.at
        end

        return a.id < b.id
    end)

    return { live = live, past = past, upcoming = upcoming, next = nextRaid, older = older == true }
end

--- How each player stood for raid ev (Raids.event's view): player
--- without realm -> { player, lane, status, cant, role, signup }.
local function standingsOf(ev)
    local out = {}
    if not ev then
        return out
    end

    for _, lane in ipairs({ "c", "b" }) do
        for _, p in ipairs(ev.lineup[lane]) do
            out[bare(p.player)] = { player = p.player, lane = lane, cant = p.cant, role = p.role, signup = p.signup }
        end
    end
    for _, s in pairs(ev.signups) do
        for _, entry in ipairs(s) do
            local k = bare(entry.player)
            if not out[k] then
                out[k] = { player = entry.player, status = entry.status, role = entry.role, signup = entry }
            end
        end
    end

    return out
end

--- The raid picked, as the Raids view shows it: Attendance.forEvent's
--- view, with .rows (every player marked, then everyone expected and not
--- marked: on the lineup or signed up coming, tentative or late), each {
--- player, mark, auto, fix, first, last, chars, standing }, by mark then
--- name; .event (Raids.event's, or nil). nil when neither the raid nor
--- its final is held.
local function raidDetail(id)
    local v = ns.Attendance.forEvent(id)
    if not v then
        return nil
    end

    local ev = ns.Raids.event(id)
    local standings = standingsOf(ev)

    local rows, listed = {}, {}
    -- Until the raid is finalized, the Planner is the authoritative
    -- lineup whenever event-linked groups exist. A signup alone must
    -- not linger on the attendance screen after a player is removed.
    local groups = (ev and not v.final and ns.EventGroups)
        and ns.EventGroups.forEvent(ev) or {}
    if #groups > 0 then
        local previous={}
        for _, entry in ipairs(v.players) do
            previous[bare(entry.player)] = entry
        end
        for _, group in ipairs(groups) do
            for character in pairs(group.group.members or {}) do
                local player=ns.Alts.playerOf(ns.Store.canonical(character))
                local k=bare(player)
                local old=previous[k]
                if not listed[k] then
                    listed[k]=true
                    rows[#rows+1]={player=player,mark=old and old.mark or nil,
                        auto=old and old.auto or nil,fix=old and old.fix or nil,
                        first=old and old.first or nil,last=old and old.last or nil,
                        chars=old and old.chars or {},records=old and old.records or nil,
                        standing=standings[k],group=group.label}
                end
            end
        end
    else
        -- Finalized raids retain their saved snapshot after the
        -- temporary groups disappear; an ungrouped event uses signups.
        for _, entry in ipairs(v.players) do
            local k = bare(entry.player)
            listed[k] = true
            rows[#rows+1]={player=entry.player,mark=entry.mark,auto=entry.auto,
                fix=entry.fix,first=entry.first,last=entry.last,
                chars=entry.chars,records=entry.records,
                standing=standings[k],group=entry.group}
        end
        for _, entry in ipairs(v.seenOnly or {}) do
            local k=bare(entry.player)
            if not listed[k] then
                listed[k]=true
                rows[#rows+1]={player=entry.player,first=entry.first,
                    last=entry.last,chars=entry.chars,standing=standings[k]}
            end
        end
        if not v.final then
            for k, st in pairs(standings) do
                local expected=(st.lane=="c" and not st.cant) or st.lane=="b"
                    or (st.lane==nil and (st.status=="y" or st.status=="m" or st.status=="l"))
                if expected and not listed[k] then
                    listed[k]=true
                    rows[#rows+1]={player=st.player,chars={},standing=st}
                end
            end
        end
    end

    table.sort(rows, function(a, b)
        local x, y = MARK_RANK[a.mark] or 9, MARK_RANK[b.mark] or 9
        if x ~= y then
            return x < y
        end

        return bare(a.player) < bare(b.player)
    end)

    v.rows = rows
    v.event = ev

    return v
end

-- ---------------------------------------------------------------------
-- Changes
-- ---------------------------------------------------------------------

--- A change's result: on the line beside the buttons for a while, and a
--- failure in chat too (the line may cut it).
local function done(ok, text)
    -- A refusal's reason is a key (Attendance's, Raids', Config's); the
    -- tab's own lines come translated already and read as themselves.
    text = text and L[text]
    status ={ ok = ok and true or false, text = text or "", expires = GetTime() + (ok and SHOW_SAVED or SHOW_FAILED) }
    if not ok and text then
        ns.print(text, ns.C.warn)
    end

    forget()
    redraw()
end

local function correct(id, player, mark)
    local who = short(player)
    ns.Attendance.mark(id, player, mark, function(ok, why)
        if ok then
            done(true, mark and TEXT.MARKED:format(who, L[MARK_TEXT[mark]]) or TEXT.CLEARED:format(who))
        else
            done(false, why)
        end
    end)
end

--- The guild member a name typed into Add player means: the roster's
--- own spelling (full, or without the realm), else the one member whose
--- name, first name or surname starts so. nil and why otherwise.
local function findMember(text)
    local Store = ns.Store
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then
        return nil, TEXT.ADD_EMPTY
    end

    local m = Store.member(text)
    if m then
        return m
    end

    local q = text:lower()
    local exact, starts = {}, {}
    for _, member in ipairs(Store.members()) do
        local name = (member.short or short(member.name)):lower()
        if name == q then
            exact[#exact + 1] = member
        elseif name:sub(1, #q) == q or (" " .. name):find(" " .. q, 1, true) then
            starts[#starts + 1] = member
        end
    end

    local hits = #exact > 0 and exact or starts
    if #hits == 1 then
        return hits[1]
    elseif #hits == 0 then
        return nil, TEXT.ADD_NONE:format(text)
    end

    local names = {}
    for _, member in ipairs(hits) do
        names[#names + 1] = short(member.name)
    end
    table.sort(names)
    if #names > 3 then
        names = { names[1], names[2], names[3], L["%d more"]:format(#hits - 3) }
    end

    return nil, TEXT.ADD_SEVERAL:format(#hits, text, joinAnd(names))
end

local function addPlayer(id, text)
    local m, why = findMember(text)
    if not m then
        return done(false, why)
    end

    local who = short(ns.Alts.playerOf(m.name))
    ns.Attendance.addPlayer(id, m.name, "p", function(ok, err)
        if ok then
            adding = false
            if shown then
                local box = shown.raids.detail.addBox
                box:SetText("")
                box:ClearFocus()
            end
            done(true, TEXT.ADDED:format(who))
        else
            done(false, err)
        end
    end)
end

local function finalize(d)
    local text
    if d.final then
        text = TEXT.FINALIZE_AGAIN_ASK:format(d.title)
    else
        text = TEXT.FINALIZE_ASK:format(d.title, ns.Time.day(d.at))
    end

    local id = d.id
    ns.UI.confirm(text, function()
        ns.Attendance.finalize(id, function(ok, why)
            done(ok, ok and TEXT.FINALIZED or why)
        end)
    end)
end

--- Everyone on raid d's Confirmed who can come.
-- GM-only permanent deletion (event and associated attendance records)
local function deleteRaid(d)
    local id=d.id
    -- Linked groups have their own guild-wide Config slots. Remove only
    -- groups with the unique event identifier; a legacy title-only match
    -- could belong to another raid with the same title.
    local linked={}
    if d.event and ns.EventGroups then
        local prefix=ns.EventGroups.prefix(d.event)
        local reserve=ns.EventGroups.reserveName(d.event)
        for _,g in ipairs(ns.EventGroups.forEvent(d.event)) do
            local name=g.group.name or ""
            if name:sub(1,#prefix)==prefix or name==reserve then
                linked[#linked+1]={id=g.id,expected={t=g.group.t,by=g.group.by},def=false}
            end
        end
    end
    ns.UI.confirm("Usunac na stale rajd '" .. d.title .. "' i jego frekwencje oraz zapisy? Tego nie mozna cofnac.", function()
        if not ns.Store.isGM(ns.me()) then
            done(false,"Tylko Opiekun GM moze usuwac rajdy.")
            return
        end
        ns.Raids.remove(id,function(ok,why)
            if ok then
                local removed=0
                if #linked>0 then
                    ns.Config.setGroups(linked,function(_,accepted)
                        if accepted then removed=removed+1 end
                    end)
                end
                selected=nil;chosen=false;adding=false;forget()
                done(true,"Rajd i frekwencja usuniete. Usunieto tez "..removed.." powiazanych grup.")
            else
                done(false,why)
            end
        end, true) -- explicit permanent deletion; never from Planner/Signups
    end)
end

local function approveAll(d)
    local id=d.id
    ns.UI.confirm("Potwierdzic obecnosc wszystkich uczestnikow " .. d.title .. "? Rezerwa i lawka nie sa zaliczane.",function()
        ns.Attendance.markAllPresent(id,function(ok,why)
            done(ok,ok and "Potwierdzono wszystkich uczestnikow (wymaga finalizacji rajdu)." or why)
        end)
    end)
end

local function forceFinalize(d)
    if not ns.Store.isGM(ns.me()) then return done(false,"Tylko Opiekun GM moze wymusic zatwierdzenie.") end
    ns.UI.confirm("WYMUSIC zatwierdzenie rajdu '"..d.title.."' przed koncem? Pozniejsze pomiary nie dopisza sie do zatwierdzonej frekwencji automatycznie.",function()
        ns.Attendance.finalize(d.id,function(ok,why)
            done(ok,ok and "Frekwencja zatwierdzona przez GM (wymuszenie)." or why)
        end,true)
    end)
end

local function confirmedOf(d)
    local out = {}
    for _, entry in ipairs(d.event and d.event.lineup.c or {}) do
        if not entry.cant then
            out[#out + 1] = entry.player
        end
    end

    return out
end

local function confirmedPresent(d)
    local n = #confirmedOf(d)
    local id = d.id
    ns.UI.confirm(TEXT.CONFIRMED_ASK:format(d.title, n), function()
        ns.Attendance.markConfirmedPresent(id, function(ok, why)
            done(ok, ok and TEXT.CONFIRMED_DONE:format(n) or why)
        end)
    end)
end

--- A player's menu, for those who correct: the five marks, and Clear.
local function markMenu(anchor, entry, d)
    pin()
    local why = blocked()
    local whyText = why and L[why]
    local who = short(entry.player)
    local items = {}
    for _, m in ipairs(FIXES) do
        items[#items + 1] = {
            label = L[MARK_TEXT[m]], disabled = why ~= nil, tip = whyText,
            onClick = function() correct(d.id, entry.player, m) end,
        }
    end
    items[#items + 1] = {
        label = "Clear correction", disabled = why ~= nil or entry.fix == nil,
        tip = whyText or (entry.fix == nil and TEXT.NOTHING_TO_CLEAR:format(who)) or nil,
        onClick = function() correct(d.id, entry.player, nil) end,
    }
    -- Shown in the player's language (the line above is the one
    -- mutate_v6_tab_attendance.js edits, so it keeps its English).
    items[#items].label = L["Clear correction"]

    local title = who
    if entry.mark then
        local word = L[MARK_TEXT[entry.mark]]
        title = title .. " · " .. (entry.fix and L["%s (corrected)"]:format(word) or word)
    end

    return ns.UI.actionMenu(anchor, title, items)
end

-- ---------------------------------------------------------------------
-- The Players view
-- ---------------------------------------------------------------------

local PLAYER_COLUMNS = {
    { fill = true },
    { width = 74, justify = "CENTER" },  -- raids
    { width = 82, justify = "CENTER" },  -- present
    { width = 78, justify = "CENTER" },  -- late
    { width = 89, justify = "CENTER" },  -- left early
    { width = 84, justify = "CENTER" },  -- absent
    { width = 101, justify = "CENTER" }, -- no answer
    { width = 94, justify = "CENTER" },  -- excused
    { width = 72, justify = "CENTER" },  -- %
}
Tab.PLAYER_COLUMNS = PLAYER_COLUMNS

-- Column headings: keys, translated into the drawn copy at each draw.
local PLAYER_HEADER_EN = {
    ns.Lkey("Player"), ns.Lkey("Raids"), ns.Lkey("Present"), ns.Lkey("Late"), ns.Lkey("Left early"),
    ns.Lkey("Absent"), ns.Lkey("No answer"), ns.Lkey("Excused"), "%",
}
local PLAYER_HEADER = {}

--- Fill out with words, each in the player's language.
local function translated(out, words)
    for i, w in ipairs(words) do
        out[i] = L[w]
    end

    return out
end

local function addLine(tip, text, colour, wrap)
    tip:AddLine(text, colour[1], colour[2], colour[3], wrap)
end

local function playerTooltip(s, teamName)
    return function(tip)
        tip:AddLine(playerName(s.player))
        local chars = ns.Alts.charactersOf(s.player)
        if #chars > 1 then
            local names = {}
            for _, c in ipairs(chars) do
                names[#names + 1] = short(c)
            end
            addLine(tip, L["Characters: %s"]:format(table.concat(names, ", ")), S.colour.dim, true)
        end

        local period
        if teamName then
            period = s.events == 1 and L["1 raid in the last %d days (%s)"]:format(days, teamName)
                or L["%d raids in the last %d days (%s)"]:format(s.events, days, teamName)
        else
            period = s.events == 1 and L["1 raid in the last %d days"]:format(days)
                or L["%d raids in the last %d days"]:format(s.events, days)
        end
        addLine(tip, period, S.colour.text)
        if s.totalEvents then
            addLine(tip, ("Zatwierdzone rajdy w okresie: %d (wspolny mianownik)"):format(s.totalEvents), S.colour.dim)
        end
        local parts = {}
        for _, m in ipairs(COUNT_ORDER) do
            local n = m == "n" and s.noAnswer or s[m]
            if n and n > 0 then
                parts[#parts + 1] = L[MARK_TEXT[m]] .. " " .. n
            end
        end
        if #parts > 0 then
            addLine(tip, table.concat(parts, " · "), S.colour.text, true)
        end
        if s.pct then
            addLine(tip, L["There for %d%% of the raids that count."]:format(math.floor(s.pct * 100 + 0.5)), S.colour.gold)
        else
            addLine(tip, L["Only excused: nothing to count."], S.colour.dim)
        end
        addLine(tip, TEXT.COUNTED, S.colour.dim, true)
    end
end

local function playerRow(s, me, teamName)
    local name = playerName(s.player)
    local isMe = bare(s.player) == me
    if isMe then
        name = name .. dim(" (you)")
    end

    return {
        cells = {
            name, number(s.events), number(s.p), number(s.l), number(s.e), number(s.a), number(s.noAnswer),
            number(s.x), pctText(s.pct),
        },
        selected = isMe,
        tooltip = playerTooltip(s, teamName),
    }
end

local function teamLabel(list)
    local g = team and teamOf(list, team)

    return g and g.name or TEXT.ALL_TEAMS
end

local function teamMenu(anchor)
    local list = teams()
    local items = {
        { label = TEXT.ALL_TEAMS, onClick = function() Tab.setTeam(nil) end },
    }
    for _, g in ipairs(list) do
        local id = g.id
        items[#items + 1] = {
            label = g.visible and g.name or L["%s (hidden)"]:format(g.name),
            onClick = function() Tab.setTeam(id) end,
        }
    end

    return ns.UI.actionMenu(anchor, L["Raid team"], items)
end

local function drawPlayers(pane, state)
    local p = pane.players

    for _, b in ipairs(p.dayButtons) do
        S.setSelected(b, b.days == days)
    end

    -- A team since deleted (or hidden from us): every team again.
    local list = teams()
    if team and not teamOf(list, team) then
        team = nil
    end
    local teamName = team and teamLabel(list) or nil
    p.team:SetText(teamLabel(list))

    local summary = cached("players", days .. ":" .. tostring(team), function()
        return ns.Attendance.summary({ days = days, team = team })
    end)

    translated(PLAYER_HEADER, PLAYER_HEADER_EN)
    local me = bare(ns.Alts.myPlayer() or "")
    local rows = { { header = true, cells = PLAYER_HEADER } }
    for _, s in ipairs(summary) do
        rows[#rows + 1] = playerRow(s, me, teamName)
    end
    if #summary == 0 then
        local why
        if state == "asking" then
            why = TEXT.SO_FAR
        elseif teamName then
            why = TEXT.NO_PLAYERS_TEAM:format(teamName, days)
        else
            why = TEXT.NO_PLAYERS:format(days)
        end
        rows[2] = { cells = { dim(why) } }
    end
    p.list:SetRows(rows)
    p.list.frame:SetAlpha(state == "asking" and DIM_ALPHA or 1)

    if state == "asking" then
        p.count:SetText(dim(TEXT.ASKING))
    else
        p.count:SetText(#summary == 1 and TEXT.ONE_PLAYER or TEXT.PLAYERS:format(#summary))
    end
end

-- ---------------------------------------------------------------------
-- The Raids view
-- ---------------------------------------------------------------------

local RAID_COLUMNS = {
    { width = 46 },                       -- Oct 23
    { fill = true },                      -- the title
    { width = 40, justify = "RIGHT" },    -- Live, Soon, Final, Open, —
}
Tab.RAID_COLUMNS = RAID_COLUMNS

local ROSTER_COLUMNS = {
    { fill = true },                      -- the player
    { width = 82 },                       -- the mark ("Left early *")
    { width = 72, justify = "RIGHT" },    -- seen, minutes from the start
    { width = 72 },                       -- signed up as
}
Tab.ROSTER_COLUMNS = ROSTER_COLUMNS

local ROSTER_HEADER_EN = { ns.Lkey("Player"), ns.Lkey("Mark"), ns.Lkey("Seen (min)"), ns.Lkey("Signed up") }

--- A raid's word in the list, and its colour: going on now, starting
--- soon, final, open (marked, not final yet), or nothing recorded.
local function listStatus(r)
    if r.state == "planned" then
        return "Zaplanowany - do zatwierdzenia", S.hex.dim
    elseif r.state == "live" then
        return ns.Lkey("Live"), S.hex.ok
    elseif r.state == "soon" then
        return ns.Lkey("Soon"), S.hex.gold
    elseif r.final then
        return "Final", S.hex.gold
    elseif r.recorded or r.corrected then
        return ns.Lkey("Open"), S.hex.text
    end

    return "—", S.hex.dim
end

--- The same at the top of the raid, in words (in the player's language).
local function detailStatus(d, r)
    if r and r.state == "planned" then
        return "Zaplanowany - bez naliczania frekwencji", "dim"
    elseif r and r.state == "live" then
        return L["Live"], "ok"
    elseif r and r.state == "soon" then
        return L["Starting soon"], "gold"
    elseif d.final then
        return L["Final"], "gold"
    elseif d.recorded or d.corrected then
        return L["Not final yet"], "text"
    end

    return TEXT.NOT_RECORDED, "dim"
end

local function raidTooltip(r)
    return function(tip)
        tip:AddLine(r.title, S.colour.gold[1], S.colour.gold[2], S.colour.gold[3])
        addLine(tip, ns.Time.format(r.at), S.colour.text)
        local word = listStatus(r)
        local what
        if r.state == "planned" then
            what = "Rajd pojawia sie automatycznie po utworzeniu zapisow. Frekwencja zostanie zaliczona dopiero po zatwierdzeniu po rajdzie."
        elseif r.state == "live" then
            what = L["Going on now."]
        elseif r.state == "soon" then
            what = L["Starts %s; recording has begun."]:format(ns.Time.fromNow(r.at))
        elseif r.final then
            what = TEXT.FINALIZED
        elseif r.recorded then
            what = L["Recorded, not finalized yet."]
        elseif r.corrected then
            what = L["Corrected by hand, not finalized yet."]
        else
            what = L["Not recorded."]
        end
        addLine(tip, word ~= "—" and what or L["Not recorded."], S.colour.dim, true)
    end
end

local function raidRow(r)
    local word, hex = listStatus(r)
    local id = r.id

    return {
        cells = { dayText(r.at), r.title, hex .. L[word] .. "|r" },
        selected = id == selected,
        onClick = function()
            Tab.select(id)
        end,
        tooltip = raidTooltip(r),
    }
end

--- How a player signed up for the raid, as the Signed up column shows
--- it: their place on the lineup, else their answer. A place whose player
--- then said they can't come is "Can't come", in red (Raids counts that
--- place as open), which fits the column where "Confirmed (can't)"
--- would not at the smallest pane.
local function standingText(st)
    if not st then
        return ""
    end
    if st.lane and st.cant then
        return S.hex.olympus .. TEXT.CANT_COME .. "|r"
    end
    if st.lane then
        return L[STANDING_TEXT[st.lane]]
    end

    return STANDING_TEXT[st.status] and L[STANDING_TEXT[st.status]] or ""
end

--- The same in words, for the tooltip: "Confirmed, then can't come".
local function standingWords(st)
    if st.lane then
        local word = L[STANDING_TEXT[st.lane]]

        return st.cant and L["%s, then can't come"]:format(word) or word
    end

    return STANDING_TEXT[st.status] and L[STANDING_TEXT[st.status]] or ""
end

local function rosterTooltip(entry, d, manage)
    return function(tip)
        tip:AddLine(playerName(entry.player))

        if entry.mark then
            local how
            if entry.fix then
                how = L["corrected by an officer"]
                if entry.auto and entry.auto ~= entry.fix then
                    local said = L[MARK_TEXT[entry.auto]]
                    how = d.final and L["corrected by an officer (the final says %s)"]:format(said)
                        or L["corrected by an officer (the records say %s)"]:format(said)
                end
            elseif d.final then
                how = L["final"]
            else
                how = L["from the records so far, not final yet"]
            end
            tip:AddLine(MARK_HEX[entry.mark] .. L[MARK_TEXT[entry.mark]] .. "|r" .. S.hex.dim .. ": " .. how .. "|r", 1, 1, 1, true)
            -- A record that came after the final says otherwise.
            if d.final and not entry.fix and entry.records and entry.records ~= entry.auto then
                addLine(tip, TEXT.RECORDS_NOW:format(L[MARK_TEXT[entry.records]]), S.colour.gold, true)
                if manage then
                    addLine(tip, TEXT.SEEN_AGAIN, S.colour.dim, true)
                end
            end
        elseif entry.first and d.final then
            -- A record that came after the final saw them.
            addLine(tip, TEXT.SEEN_NOT_FINAL, S.colour.gold, true)
            if manage then
                addLine(tip, TEXT.SEEN_AGAIN, S.colour.dim, true)
            end
        elseif d.recorded or d.final then
            addLine(tip, L["Not seen, and not marked."], S.colour.dim)
        else
            addLine(tip, L["Not recorded."], S.colour.dim)
        end

        if entry.first then
            addLine(tip, L["Seen from %s to %s (%s to %s minutes from the start)"]:format(
                ns.Time.clock(d.at + entry.first * 60), ns.Time.clock(d.at + entry.last * 60),
                minuteText(entry.first), minuteText(entry.last)), S.colour.text, true)
        end

        local chars = {}
        for _, c in ipairs(entry.chars or {}) do
            if bare(c) ~= bare(entry.player) then
                chars[#chars + 1] = short(c)
            end
        end
        if #chars > 0 then
            addLine(tip, L["On %s"]:format(joinAnd(chars)), S.colour.text, true)
        end

        local st = entry.standing
        if st then
            local line = standingWords(st)
            local s = st.signup
            -- A role or a character brought means nothing for one who
            -- can't come.
            if s and s.status ~= "n" then
                if s.role then
                    line = L["%s as %s"]:format(line, L[S.roleLabel[s.role]])
                end
                if s.bring and bare(s.bring) ~= bare(s.char) then
                    line = L["%s, bringing %s"]:format(line, short(s.bring))
                end
                if s.late then
                    line = L["%s (signed up after the start)"]:format(line)
                end
            end
            addLine(tip, L["Signed up: %s"]:format(line), S.colour.dim, true)
        end

        if manage then
            addLine(tip, TEXT.CORRECT_TIP, S.colour.dim)
        end
    end
end

local function rosterRow(entry, d, manage, me, pane)
    local isMe = bare(entry.player) == me
    local name = playerName(entry.player)
    if isMe then
        name = name .. dim(" (you)")
    end

    local mark
    if entry.mark then
        mark = MARK_HEX[entry.mark] .. L[MARK_TEXT[entry.mark]] .. "|r" .. (entry.fix and dim(" *") or "")
    elseif d.recorded or d.final then
        mark = dim("—")
    else
        mark = dim(TEXT.NOT_RECORDED)
    end

    local seen = entry.first and L["%s to %s"]:format(minuteText(entry.first), minuteText(entry.last)) or ""

    local row = {
        cells = { name, mark, seen, entry.group or standingText(entry.standing) },
        selected = isMe,
        tooltip = rosterTooltip(entry, d, manage),
    }
    if manage then
        row.onClick = function(_, _, frame)
            markMenu(frame or pane, entry, d)
        end
    end

    return row
end

--- The raid's three lines: when; who recorded it, and how much; the
--- marks counted.
local function detailLines(d, r, now)
    local parts = { ns.Time.format(d.at) }
    if r and (r.state == "live" or r.state == "soon") then
        parts[1] = (r.state == "soon" and L["%s (starts %s)"] or L["%s (started %s)"]):format(parts[1], ns.Time.fromNow(d.at))
    end
    if d.dur then
        parts[#parts + 1] = ns.Time.span(d.dur * 60)
    end
    local g = d.team and teamOf(teams(), d.team)
    if g then
        parts[#parts + 1] = g.name
    end
    local when = table.concat(parts, " · ")

    local record
    if d.recorded then
        local names = {}
        for _, rec in ipairs(d.recorders) do
            names[#names + 1] = short(rec.name)
        end
        record = L["Recorded by %s · %s"]:format(joinAnd(names), samplesText(d.samples))
        if d.coverage and d.dur then
            record = record .. " · " .. L["%d of %d minutes"]:format(d.coverage.minutes, d.dur)
        end
    elseif r and (r.state == "live" or r.state == "soon") then
        record = TEXT.NOT_YET
    elseif now >= d.at + RECORDS_KEPT then
        record = TEXT.RECORDS_GONE
    else
        record = TEXT.NOBODY_RECORDED
    end

    local counts = {}
    for _, m in ipairs(COUNT_ORDER) do
        local n = d.counts[m] or 0
        if n > 0 then
            counts[#counts + 1] = MARK_HEX[m] .. L[MARK_TEXT[m]] .. "|r " .. n
        end
    end
    local unmarked, corrected = 0, false
    for _, entry in ipairs(d.rows) do
        if not entry.mark then
            unmarked = unmarked + 1
        end
        if entry.fix then
            corrected = true
        end
    end
    if unmarked > 0 then
        counts[#counts + 1] = dim(((d.recorded or d.final) and L["%d not marked"] or L["%d not recorded"]):format(unmarked))
    end
    if corrected then
        counts[#counts + 1] = dim("* corrected")
    end

    return when, dim(record), #counts > 0 and table.concat(counts, " · ") or dim(L["Nobody marked yet."])
end

--- The raid's three lines whole (at the smallest pane they are cut), each
--- with what goes with it: the time on this computer's clock and the
--- clock's note; each recorder's samples and minutes; until when a raid
--- not final yet can be finalized.
local function detailTooltip(detail)
    local d, r, texts = detail.d, detail.r, detail.texts
    if not (d and texts) then
        return
    end

    GameTooltip:SetOwner(detail.meta, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine(d.title, S.colour.gold[1], S.colour.gold[2], S.colour.gold[3])
    addLine(GameTooltip, texts[1], S.colour.text, true)
    if ns.Time.differs(d.at) then
        addLine(GameTooltip, L["Your time: %s"]:format(ns.Time.localText(d.at)), S.colour.dim)
    end
    addLine(GameTooltip, L[ns.Time.isRealm() and ns.Time.NOTE or ns.Time.LOCAL_NOTE], S.colour.dim, true)
    addLine(GameTooltip, texts[2], S.colour.dim, true)
    for _, rec in ipairs(d.recorders or {}) do
        local line = short(rec.name) .. ": " .. samplesText(rec.n)
        if rec.cover then
            line = L["%s (%s to %s min)"]:format(line, minuteText(rec.cover.first), minuteText(rec.cover.last))
        end
        addLine(GameTooltip, line, S.colour.text)
    end
    addLine(GameTooltip, texts[3], S.colour.text, true)
    if d.recorded and not d.final and r and r.state == "ended" then
        addLine(GameTooltip, L["Not final yet: finalize it by %s, when its records are dropped."]:format(
            ns.Time.day(d.at + RECORDS_KEPT)), S.colour.dim, true)
    end
    GameTooltip:Show()
end

--- What the action row holds: for those who correct, Finalize, Add
--- player… and (a raid nobody recorded) Confirmed present, the result
--- line after them; for everyone else a dim note.
local function drawActions(detail, d, r)
    local manage = ns.Raids.canManage()
    local why = blocked()
    local now = ns.now()

    detail.finalize:SetShown(manage)
    detail.add:SetShown(manage)
    detail.approveAll:SetShown(manage)
    local gm = ns.Store.isGM(ns.me())
    detail.force:SetShown(manage and gm)
    detail.delete:SetShown(manage and gm)
    detail.note:SetShown(not manage)

    if not manage then
        detail.confirm:Hide()
        detail.status:Hide()
        detail.statusHover:Hide()
        detail.note:SetText(dim(ns.Raids.rightNote() or TEXT.MEMBER_NOTE))
        return manage
    end

    -- Finalize: once the raid is over (a final made while it runs would
    -- leave out everyone seen after it, and none is made by itself once
    -- there is one); again while its records are held, for one finalized
    -- before a record came.
    local tip
    if why then
        tip = why
    elseif not d.dur then
        tip = TEXT.NO_EVENT
    elseif now < d.at then
        tip = TEXT.NOT_STARTED
    elseif d.ends and now < d.ends then
        tip = TEXT.FINALIZE_LATER
    elseif d.final and not (d.recorded or (r and r.state == "live")) then
        tip = TEXT.FINAL_GONE
    end
    detail.finalize:SetText(d.final and TEXT.FINALIZE_AGAIN or TEXT.FINALIZE)
    detail.finalize:SetEnabled(tip == nil)
    detail.finalize.tip = tip

    detail.add:SetEnabled(why == nil)
    detail.add.tip = why
    detail.approveAll:SetEnabled(why == nil and d.event ~= nil)
    detail.approveAll.tip = why or "Potwierdz uczestnikow z grup, zapisow i listy potwierdzonych; bez rezerwy."
    detail.force:SetEnabled(gm and why == nil and d.event ~= nil)
    detail.force.tip = "Tylko GM: wymus zatwierdzenie frekwencji w dowolnym momencie, takze przed startem."
    detail.delete:SetEnabled(gm and why == nil and d.event ~= nil)
    detail.delete.tip = "Tylko GM: trwale usun rajd i jego dane."

    -- Confirmed present: only for a raid nobody recorded (the records say
    -- who came otherwise), and once it is over: until then a record may
    -- still come (a recorder joining late), and a correction made now
    -- would outweigh what it says.
    local confirmTip
    local showConfirm = not d.recorded and d.event ~= nil
    if showConfirm then
        if why then
            confirmTip = why
        elseif now < d.ends then
            confirmTip = TEXT.CONFIRMED_LATER
        elseif #confirmedOf(d) == 0 then
            confirmTip = TEXT.CONFIRMED_NONE
        end
        detail.confirm:SetEnabled(confirmTip == nil)
        detail.confirm.tip = confirmTip or TEXT.CONFIRMED_TIP
    end
    detail.confirm:SetShown(showConfirm)

    -- Both ends on the button row's middle (a RIGHT on the raid itself
    -- would be the middle of the whole raid).
    detail.status:ClearAllPoints()
    detail.status:SetPoint("LEFT", showConfirm and detail.confirm or detail.add, "RIGHT", 8, 0)
    detail.status:SetPoint("RIGHT", detail, "TOPRIGHT", -2, ACTION_Y - BUTTON_H / 2)
    if status and GetTime() >= status.expires then
        status = nil
    end
    if status then
        detail.status:SetText((status.ok and S.hex.ok or ns.C.warn) .. status.text .. "|r")
    else
        detail.status:SetText("")
    end
    detail.status:Show()
    detail.statusHover:Show()

    return manage
end

local function drawDetail(pane, d, r, state)
    local detail = pane.raids.detail
    detail.d, detail.r = d, r

    if not d then
        detail.body:Hide()
        detail.empty:SetText(dim(selected and TEXT.GONE or (state == "asking" and TEXT.SO_FAR or TEXT.PICK)))
        detail.empty:Show()
        return
    end
    detail.empty:Hide()
    detail.body:Show()

    local now = ns.now()
    detail.title:SetText(d.title)
    local word, colour = detailStatus(d, r)
    detail.pill:SetText(word)
    detail.pill:SetColour(colour)

    local when, record, counts = detailLines(d, r, now)
    detail.lines[1]:SetText(when)
    detail.lines[2]:SetText(record)
    detail.lines[3]:SetText(counts)
    detail.texts = { when, record, counts }

    local manage = drawActions(detail, d, r)

    -- The Add player row, for those who correct, while it is open.
    local open = manage and adding
    detail.addBox:SetShown(open)
    detail.addGo:SetShown(open)
    detail.addCancel:SetShown(open)
    if open then
        local on = blocked() == nil
        local box = detail.addBox
        if box.SetEnabled then
            box:SetEnabled(on)
        elseif on then
            box:Enable()
        else
            box:Disable()
        end
        detail.addGo:SetEnabled(on)
    end

    local top = ACTION_Y - 2 * ROW_STEP - (open and ROW_STEP or 0)
    local list = detail.list
    list.frame:ClearAllPoints()
    list.frame:SetPoint("TOPLEFT", detail, "TOPLEFT", 0, top)
    list.frame:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", 0, 0)

    local me = bare(ns.Alts.myPlayer() or "")
    local rows = { { header = true, cells = translated({}, ROSTER_HEADER_EN) } }
    for _, entry in ipairs(d.rows) do
        rows[#rows + 1] = rosterRow(entry, d, manage, me, list.frame)
    end
    if #d.rows == 0 then
        rows[2] = { cells = { dim(TEXT.NOBODY) } }
    end
    list:SetRows(rows)
    list.frame:SetAlpha(state == "asking" and DIM_ALPHA or 1)
end

local function drawRaids(pane, state, raids)
    local r = pane.raids

    -- A raid the player picked stays picked while it is listed. Until
    -- they pick one, the first is shown: the one going on now, as soon as
    -- there is one, else the newest.
    local all = {}
    for _, x in ipairs(raids.live) do
        all[#all + 1] = x
    end
    for _, x in ipairs(raids.upcoming or {}) do
        all[#all + 1] = x
    end
    for _, x in ipairs(raids.past) do
        all[#all + 1] = x
    end
    local picked
    for _, x in ipairs(all) do
        if x.id == selected then
            picked = x
        end
    end
    if not (chosen and picked) then
        chosen = false
        picked = all[1]
        local id = picked and picked.id or nil
        if id ~= selected then
            adding = false
        end
        selected = id
    end

    local rows = {}
    if state == "asking" then
        rows[#rows + 1] = { cells = { dim(TEXT.ASKING) } }
    end
    if #raids.live > 0 then
        rows[#rows + 1] = { header = true, cells = { L["Now"] } }
        for _, x in ipairs(raids.live) do
            rows[#rows + 1] = raidRow(x)
        end
    end
    if # (raids.upcoming or {}) > 0 then
        rows[#rows + 1] = { header = true, cells = { "ZAPLANOWANE RAJDY" } }
        for _, x in ipairs(raids.upcoming) do
            rows[#rows + 1] = raidRow(x)
        end
    end
    rows[#rows + 1] = { header = true, cells = { L["Past raids"] } }
    for _, x in ipairs(raids.past) do
        rows[#rows + 1] = raidRow(x)
    end
    if #raids.past == 0 then
        rows[#rows + 1] = { cells = { dim(state == "asking" and TEXT.SO_FAR or TEXT.NO_RAIDS) } }
    end
    r.list:SetRows(rows)
    r.list.frame:SetAlpha(state == "asking" and DIM_ALPHA or 1)

    local d = picked and cached("detail", picked.id, function() return raidDetail(picked.id) end) or nil
    drawDetail(pane, d, picked, state)
end

-- ---------------------------------------------------------------------
-- The pill
-- ---------------------------------------------------------------------

local PILL_COLOUR = {}

local function pillTooltip(self)
    local tip = self.tip
    if not tip then
        return
    end

    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    for i, line in ipairs(tip) do
        if i == 1 then
            GameTooltip:AddLine(line, 1, 1, 1, true)
        else
            addLine(GameTooltip, line, S.colour.dim, true)
        end
    end
    GameTooltip:Show()
end

--- The pill: recording, or why not while in a raid's group; hidden
--- otherwise. Never wider than the room right of the views.
local function drawPill(pane)
    local A = ns.Attendance
    local rec, why, which = A.recording()
    local pill = pane.pill

    local text, colour, tip
    if rec then
        local e = rec.event
        text, colour = TEXT.RECORDING, "ok"
        tip = {
            (e and e.title or L["A raid"]) .. (e and (" · " .. ns.Time.format(e.at)) or ""),
            L["%s, %s seen so far."]:format(samplesText(rec.n),
                rec.seen == 1 and L["1 character"] or L["%d characters"]:format(rec.seen)),
            L["Sent to the guild when someone new is seen, every 15 minutes, and when the raid ends."],
        }
    elseif why then
        text, colour = why, PILL_COLOUR[why] or "olympus"
        -- why is Attendance's reason, compared as it is; shown translated.
        text = L[why]
        tip = { text }
        if which then
            tip[#tip + 1] = which.title .. " · " .. ns.Time.format(which.at)
        end
        local note = ns.Raids.rightNote()
        if why == A.NO_RIGHT and note then
            tip[#tip + 1] = note
        end
    end

    if not text then
        pill:Hide()
        pill.tip = nil
        return
    end

    -- Measured whole: a width left from a longer reason would cut it.
    pill.label:SetWidth(0)
    pill:SetText(text)
    pill:SetColour(colour)
    local room = (tonumber(pane:GetWidth()) or 0) - (#VIEWS * (VIEW_W + VIEW_GAP)) - PILL_ROOM
    if room > 40 and (tonumber(pill:GetWidth()) or 0) > room then
        pill:SetWidth(room)
        pill.label:SetWidth(room - 12)
    end
    pill.tip = tip
    pill:Show()
end

PILL_COLOUR[ns.Attendance.HIDDEN]    = "gold"
PILL_COLOUR[ns.Attendance.NOT_KNOWN] = "dim"

-- ---------------------------------------------------------------------
-- The tab
-- ---------------------------------------------------------------------

--- How wide the list of raids is in a pane w wide.
function Tab.raidsWidth(w)
    w = tonumber(w) or 0

    return math.floor(math.min(RAIDS_MAX_W, math.max(RAIDS_MIN_W, w * RAIDS_SHARE)))
end

local function layout(pane)
    local leftW = Tab.raidsWidth(pane:GetWidth())
    local r = pane.raids
    if r.leftW ~= leftW then
        r.leftW = leftW
        r.list.frame:SetWidth(leftW)
        r.detail:ClearAllPoints()
        r.detail:SetPoint("TOPLEFT", r, "TOPLEFT", leftW + DETAIL_GAP, 0)
        r.detail:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0)
    end
end

local function showMessage(pane, text)
    for _, b in ipairs(pane.views) do
        b:Hide()
    end
    pane.players:Hide()
    pane.raids:Hide()
    pane.message:SetText(text)
    pane.message:Show()
end

refresh = function(pane)
    shown = pane
    layout(pane)
    drawPill(pane)

    local state = ns.Raids.readiness()
    if state == "noguild" then
        return showMessage(pane, TEXT.NOT_IN_GUILD)
    end

    local raids = cached("list", "list", function() return raidList(ns.now()) end)
    if state == "ready" and #raids.live == 0 and #raids.past == 0 and #(raids.upcoming or {}) == 0 then
        local text = raids.older and TEXT.NONE_LATELY or TEXT.NONE_YET
        local soon = raids.next
        if soon then
            text = text .. " " .. TEXT.NEXT:format(soon.title, ns.Time.format(soon.at))
        elseif not raids.older then
            text = text .. " " .. TEXT.CREATE
        end
        return showMessage(pane, text)
    end

    pane.message:Hide()
    for _, b in ipairs(pane.views) do
        S.setSelected(b, b.key == view)
        b:Show()
    end

    if view == "raids" then
        pane.players:Hide()
        pane.raids:Show()
        drawRaids(pane, state, raids)
    else
        pane.raids:Hide()
        pane.players:Show()
        drawPlayers(pane, state)
    end
end

--- A skinned button whose tip (b.tip) shows on hover, also while it is
--- disabled (why it is).
local function tipButton(parent, text, w, variant)
    local b = S.button(parent, text, w, BUTTON_H, variant)
    if b.SetMotionScriptsWhileDisabled then
        b:SetMotionScriptsWhileDisabled(true)
    end
    b:HookScript("OnEnter", function(self)
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            -- A reason from Raids or Attendance is a key; the tab's own
            -- tips come translated already and read as themselves.
            GameTooltip:SetText(L[self.tip], 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    return b
end

local function buildPlayers(pane)
    local p = CreateFrame("Frame", nil, pane)
    p:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, BODY_Y)
    p:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    pane.players = p

    p.dayButtons = {}
    for i, n in ipairs(DAYS) do
        local b = S.button(p, L["%d days"]:format(n), DAY_W, FILTER_H)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", (i - 1) * (DAY_W + DAY_GAP), 0)
        b.days = n
        b:SetScript("OnClick", function(self)
            Tab.setDays(self.days)
        end)
        p.dayButtons[i] = b
    end

    -- The raid team: a menu of every team, A to Z.
    local teamX = #DAYS * (DAY_W + DAY_GAP) + 6
    p.team = S.button(p, TEXT.ALL_TEAMS, TEAM_W, FILTER_H)
    p.team:SetPoint("TOPLEFT", p, "TOPLEFT", teamX, 0)
    p.team.label:ClearAllPoints()
    p.team.label:SetPoint("LEFT", p.team, "LEFT", 8, 0)
    p.team.label:SetPoint("RIGHT", p.team, "RIGHT", -20, 0)
    p.team.label:SetWordWrap(false)
    p.team.arrow = p.team:CreateTexture(nil, "OVERLAY")
    p.team.arrow:SetSize(12, 12)
    p.team.arrow:SetPoint("RIGHT", p.team, "RIGHT", -6, -1)
    pcall(p.team.arrow.SetTexture, p.team.arrow, ARROW_DOWN)
    p.team:SetScript("OnClick", function(self)
        teamMenu(self)
    end)

    -- Both ends on the filter row's middle: a RIGHT on p itself would
    -- put the line's middle at the middle of the whole view.
    p.count = S.text(p, "", true)
    p.count:SetPoint("LEFT", p.team, "RIGHT", 10, 0)
    p.count:SetPoint("RIGHT", p, "TOPRIGHT", -2, -FILTER_H / 2)
    p.count:SetJustifyH("RIGHT")
    p.count:SetWordWrap(false)

    p.list = ns.UI.newList(p)
    p.list.frame:SetPoint("TOPLEFT", p, "TOPLEFT", 0, PLAYERS_LIST_Y)
    p.list.frame:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
    p.list:SetColumns(PLAYER_COLUMNS)

    p:Hide()
end

local function buildRaids(pane)
    local r = CreateFrame("Frame", nil, pane)
    r:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, BODY_Y)
    r:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    pane.raids = r

    r.list = ns.UI.newList(r)
    r.list.frame:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
    r.list.frame:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
    r.list:SetColumns(RAID_COLUMNS)

    local detail = CreateFrame("Frame", nil, r)
    r.detail = detail

    -- Shown instead of the raid when there is none to show. (Texts here
    -- hang from the top at both ends, TOPLEFT and TOPRIGHT, their own
    -- height under them.)
    detail.empty = S.text(detail, "", true, "GameFontHighlight")
    detail.empty:SetPoint("TOPLEFT", detail, "TOPLEFT", 2, -4)
    detail.empty:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -2, -4)

    local body = CreateFrame("Frame", nil, detail)
    body:SetAllPoints(detail)
    detail.body = body

    detail.pill = S.pill(body, "", "dim")
    detail.pill:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -2)

    detail.title = S.heading(body, "", 14)
    detail.title:SetPoint("TOPLEFT", body, "TOPLEFT", 2, -2)
    detail.title:SetPoint("TOPRIGHT", detail.pill, "TOPLEFT", -8, 0)
    detail.title:SetJustifyH("LEFT")
    detail.title:SetWordWrap(false)

    detail.lines = {}
    for i, y in ipairs(LINE_Y) do
        local fs = S.text(body, "", i == 2)
        fs:SetPoint("TOPLEFT", body, "TOPLEFT", 2, y)
        fs:SetPoint("TOPRIGHT", body, "TOPRIGHT", -2, y)
        fs:SetWordWrap(false)
        detail.lines[i] = fs
    end

    -- Everything the lines may cut, on hover.
    detail.meta = CreateFrame("Frame", nil, body)
    detail.meta:SetPoint("TOPLEFT", body, "TOPLEFT", 0, LINE_Y[1] + 2)
    detail.meta:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, LINE_Y[1] + 2)
    detail.meta:SetHeight(-LINE_Y[3] - (-LINE_Y[1]) + 14)
    detail.meta:EnableMouse(true)
    detail.meta:SetScript("OnEnter", function() detailTooltip(detail) end)
    detail.meta:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- The action row.
    detail.finalize = tipButton(body, TEXT.FINALIZE, FINALIZE_W, "primary")
    detail.finalize:SetPoint("TOPLEFT", body, "TOPLEFT", 0, ACTION_Y)
    detail.finalize:SetScript("OnClick", function()
        if detail.d then
            pin()
            finalize(detail.d)
        end
    end)

    detail.add = tipButton(body, TEXT.ADD, ADD_W)
    detail.add:SetPoint("LEFT", detail.finalize, "RIGHT", BUTTON_GAP, 0)
    detail.add:SetScript("OnClick", function()
        adding = not adding
        status = nil
        if adding then
            pin()
        end
        redraw()
        if adding then
            detail.addBox:SetFocus()
        end
    end)

    detail.confirm = tipButton(body, TEXT.CONFIRMED, CONFIRM_W)
    detail.confirm:SetPoint("LEFT", detail.add, "RIGHT", BUTTON_GAP, 0)
    detail.confirm:SetScript("OnClick", function()
        if detail.d then
            pin()
            confirmedPresent(detail.d)
        end
    end)

    detail.approveAll = tipButton(body, "Potwierdz wszystkich", CONFIRM_ALL_W, "primary")
    detail.approveAll:SetPoint("TOPLEFT",body,"TOPLEFT",0,ACTION_Y-ROW_STEP)
    detail.approveAll:SetScript("OnClick",function()
        if detail.d then pin(); approveAll(detail.d) end
    end)
    detail.force = tipButton(body,"Zatwierdz wymus",FORCE_W,"danger")
    detail.force:SetPoint("LEFT",detail.approveAll,"RIGHT",BUTTON_GAP,0)
    detail.force:SetScript("OnClick",function()
        if detail.d then pin(); forceFinalize(detail.d) end
    end)
    detail.delete = tipButton(body,"Usun rajd",DELETE_W,"danger")
    detail.delete:SetPoint("LEFT",detail.force,"RIGHT",BUTTON_GAP,0)
    detail.delete:SetScript("OnClick",function()
        if detail.d then pin(); deleteRaid(detail.d) end
    end)

    -- What the last change did: two lines at most, beside the buttons
    -- (at the smallest, beside Confirmed present, a narrow strip), and
    -- whole on hover, as the other tabs' status lines.
    detail.status = S.text(body, "", true)
    detail.status:SetHeight(STATUS_H)
    detail.status:SetJustifyV("MIDDLE")
    detail.status:SetWordWrap(true)
    if detail.status.SetMaxLines then
        detail.status:SetMaxLines(2)
    end
    detail.statusHover = CreateFrame("Frame", nil, body)
    detail.statusHover:SetAllPoints(detail.status)
    detail.statusHover:EnableMouse(true)
    detail.statusHover:SetScript("OnEnter", function(self)
        local text = detail.status:GetText()
        if text and text ~= "" then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(text, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    detail.statusHover:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- For everyone else, where the buttons go.
    detail.note = S.text(body, "", true)
    detail.note:SetPoint("TOPLEFT", body, "TOPLEFT", 2, ACTION_Y - 5)
    detail.note:SetPoint("TOPRIGHT", body, "TOPRIGHT", -2, ACTION_Y - 5)
    detail.note:SetWordWrap(false)

    -- Add player: a name, then Add (or Enter).
    local addY = ACTION_Y - 2 * ROW_STEP
    detail.addCancel = S.button(body, CANCEL or L["Cancel"], CANCEL_W, 22)
    detail.addCancel:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, addY)
    detail.addCancel:SetScript("OnClick", function()
        adding = false
        detail.addBox:SetText("")
        detail.addBox:ClearFocus()
        redraw()
    end)

    detail.addGo = S.button(body, L["Add"], ADD_BUTTON_W, 22, "primary")
    detail.addGo:SetPoint("RIGHT", detail.addCancel, "LEFT", -BUTTON_GAP, 0)
    detail.addGo:SetScript("OnClick", function()
        if detail.d then
            addPlayer(detail.d.id, detail.addBox:GetText())
        end
    end)

    detail.addBox = S.editBox(body, 200, 22, TEXT.ADD_PLACEHOLDER)
    detail.addBox:SetPoint("TOPLEFT", body, "TOPLEFT", 0, addY)
    detail.addBox:SetPoint("RIGHT", detail.addGo, "LEFT", -BUTTON_GAP, 0)
    detail.addBox:SetMaxLetters(48)
    detail.addBox:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if detail.d then
            addPlayer(detail.d.id, self:GetText())
        end
    end)

    detail.list = ns.UI.newList(body)
    detail.list:SetColumns(ROSTER_COLUMNS)

    for _, f in ipairs({ detail.addBox, detail.addGo, detail.addCancel, detail.confirm }) do
        f:Hide()
    end
    r:Hide()
end

local function build(pane)
    shown = pane

    pane.views = {}
    for i, v in ipairs(VIEWS) do
        local b = S.button(pane, L[v.label], VIEW_W, VIEW_H)
        b:SetPoint("TOPLEFT", pane, "TOPLEFT", (i - 1) * (VIEW_W + VIEW_GAP), 0)
        b.key = v.key
        b:SetScript("OnClick", function(self)
            Tab.setView(self.key)
        end)
        pane.views[i] = b
    end

    pane.pill = S.pill(pane, "", "ok")
    pane.pill:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -3)
    pane.pill:EnableMouse(true)
    pane.pill:SetScript("OnEnter", pillTooltip)
    pane.pill:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pane.pill:Hide()

    -- Not in a guild, or nothing held: one line in the middle.
    pane.message = S.text(pane, "", true, "GameFontHighlight")
    pane.message:SetPoint("LEFT", pane, "LEFT", 30, 20)
    pane.message:SetPoint("RIGHT", pane, "RIGHT", -30, 20)
    pane.message:SetJustifyH("CENTER")
    pane.message:Hide()

    buildPlayers(pane)
    buildRaids(pane)

    pane:SetScript("OnSizeChanged", function(self)
        layout(self)
        if self:IsVisible() then
            drawPill(self)
        end
    end)
end

-- Something changed: worked out again, and drawn again if on screen (the
-- window's own refresh ran before this, with what it had).
ns.onChange(function()
    forget()
    if ns.UI.currentTab() == "attendance" and shown and shown:IsShown() then
        redraw()
    end
end)

-- ---------------------------------------------------------------------
-- For the slash commands, other tabs and the tests
-- ---------------------------------------------------------------------

function Tab.view()
    return view
end

--- "players" or "raids".
function Tab.setView(key)
    if key ~= "players" and key ~= "raids" then
        return
    end

    view = key
    adding = false
    redraw()
end

function Tab.days()
    return days
end

--- 30, 60 or 90.
function Tab.setDays(n)
    for _, d in ipairs(DAYS) do
        if d == n then
            days = n
            redraw()
        end
    end
end

function Tab.team()
    return team
end

--- A raid team's id, or nil for every raid.
function Tab.setTeam(id)
    team = tonumber(id)
    redraw()
end

function Tab.selected()
    return selected
end

--- Pick a raid in the Raids view, as a click on it does (the Add player
--- row closes); nil: the tab picks again (the first listed).
function Tab.select(id)
    if id ~= selected then
        adding = false
    end
    selected = id
    chosen = id ~= nil
    redraw()
end

function Tab.status()
    return status
end

function Tab.clearStatus()
    status = nil
end

Tab.build, Tab.refresh = build, function(pane) return refresh(pane) end
Tab.forget = forget

-- Two lazily created sub-pages. Only the visible one is refreshed.
local function buildCombined(pane)
    pane.raidPages = {}
    pane.raidView = "attendance"
    pane.raidButtons = {}
    local choices = {{"attendance", "OBECNOSC NA RAJDACH"}, {"bosses", "POSTEPY BOSSOW"}}
    for i,item in ipairs(choices) do
        local id = item[1]
        local btn = S.button(pane, item[2], i == 1 and 214 or 185, 26)
        btn:SetPoint("TOPLEFT",pane,"TOPLEFT",(i-1)*223,0)
        btn:SetScript("OnClick",function()
            pane.raidView = id
            ns.UI.showTab("attendance")
        end)
        pane.raidButtons[id] = btn
    end
end
local function refreshCombined(pane)
    local selected = pane.raidView or "attendance"
    for id,btn in pairs(pane.raidButtons) do S.setSelected(btn,id == selected) end
    for id,child in pairs(pane.raidPages) do if id ~= selected then child:Hide() end end
    local child = pane.raidPages[selected]
    local def = selected == "bosses" and ns.BossProgressTab or Tab
    if not child then
        child = CreateFrame("Frame",nil,pane)
        child:SetPoint("TOPLEFT",pane,"TOPLEFT",0,-35)
        child:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT",0,0)
        pane.raidPages[selected] = child
        def.build(child)
    end
    child:Show()
    def.refresh(child)
end
-- Keep Tab.build and Tab.refresh available for existing raid tools/tests.
Tab.tab = {
    id      = "attendance",
    label   = ns.Lkey("Attendance"),
    group   = "raids",
    icon    = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    order   = 11,
    build   = buildCombined,
    refresh = refreshCombined,
}
ns.UI.registerTab(Tab.tab)
