--[=[---------------------------------------------------------------------
  TabRaids — the Raid Signups tab: the guild's raid events, signups and
  lineup; signing up; and, for Raid leaders, setting events up, placing
  players and inviting them.

  Everything is read from Raids.lua on every refresh and never kept here;
  every change goes through Raids (or Invite.players), which check it and
  have the last word: what they refuse shows on the tab's status line.
  Times are the realm's clock (Time.lua).

  Left: the events (one line each, cards once the pane is wider than
  900 px), or Past raids. Right: the picked event's header, your signup
  bar, then Signed up (by status and role, No answer folded) and the
  Lineup (Confirmed above Bench). A player in the lineup shows only
  there; one whose newer signup says they can't come gets a red pill and
  their place counts as open. Raid leaders drag players between the
  columns (one Raids.setLane per drop) or use the row menu, the Event
  menu (Edit, Cancel, Delete, Announce, Confirm all) and "Invite N
  online".

  A hidden raid team's name shows only to builders, and Announce never
  puts it in guild chat.

  THE SIGNUP BAR only edits the current character. Linked alts share one place.

  THE FORM (New event / Edit): title, date, time, length, size, team,
  note and, for a new event, Repeat weekly (1 to 8). Editing a series
  changes this event or this and later ones; an edit sends only the
  fields the form changed. Once anyone has signed up, the start moves at
  most 72 hours (Raids' rule); the form then offers "Cancel and create a
  new event".
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local S  = ns.Skin
local UI = ns.UI

local T = {}
ns.RaidsTab = T

local TAB_ID = "raids"

-- Sizes, in pixels. A list's rows are the skin's 20 px, on a panel 8 px
-- taller (S.LIST_INSET).
local BOX_H      = 22    -- buttons and edit boxes
local CHOICE_H   = 32    -- the status choices and the role buttons
local LINE_H     = 14    -- a line of small text
local TITLE_H    = 16    -- a column's title
local STEP       = 4     -- between the members of a set
local GAP        = 6     -- between neighbouring controls
local COL_GAP    = 10    -- between the event list and the right side
local LIST_GAP   = 8     -- between the two columns
local CELL_GAP   = 6     -- UI.newList's space between cells, and its rows' inset

-- The event list: a third of the pane, within these; wider than
-- CARDS_FROM, the pane lists events as cards.
local LEFT_MIN, LEFT_MAX = 176, 236
local function eventWidth(w)
    local base=math.min(LEFT_MAX,math.max(LEFT_MIN,math.floor(w*.28)))
    return math.max(LEFT_MIN,base-math.min(36,math.max(0,math.floor((w-700)*.16))))
end
local CARDS_FROM         = 900
local CARD_H, CARD_GAP   = 64, 6

local NEW_W      = 142
local BRING_W    = 190
local SAVE_W     = 128
local ROLE_W     = 40
local PILL_PAD   = 6     -- S.pill's room each side of its text
local FORM_MAX_W = 560
local CONFIRMED_SHARE = 0.6   -- of the lineup column's height, the rest the Bench's

-- The form's fields, from the left of its card's body.
local FIELD_X   = 86
local DAY_W     = 96
local HOUR_W    = 48
local MINUTE_W  = 36
local LENGTH_W  = 70
local WEEKS_W   = 100
local TEAM_W    = 130
local SIZES     = { 10, 20, 25, 40 }
local SIZE_W    = 28
local MAX_SIZE  = 40
local MIN_DUR, MAX_DUR, DUR_STEP = 30, 600, 30
local MAX_WEEKS = 8
local TITLE_MAX, NOTE_MAX, SIGNUP_NOTE = 32, 80, 60
-- An event's fields the form edits.
local FORM_FIELDS = { "raidType", "title", "at", "dur", "size", "team", "note" }

--- A file-scope table of English words read in the player's language:
--- the fields named (every field when names is nil) go through L as they
--- are read, so the Language setting, loaded after this file, is the one
--- they follow (Locales/Locale.lua). The English is marked with
--- ns.Lkey where it is written.
local function localized(t, names)
    local english = {}
    for k, v in pairs(t) do
        english[k] = v
    end

    return setmetatable({}, {
        __index = function(_, k)
            local v = english[k]
            if type(v) == "string" and (names == nil or names[k]) then
                return L[v]
            end

            return v
        end,
    })
end

local STATUS_ORDER = { "y", "n" }
local STATUS_WORDS = { label = true, word = true, tip = true }
local STATUS = {
    y = localized({ label = ns.Lkey("Coming"), word = ns.Lkey("Coming"), colour = "ok",
        tip = ns.Lkey("You're coming.") }, STATUS_WORDS),
    m = localized({ label = ns.Lkey("Tentative"), word = ns.Lkey("Tentative"), colour = "gold",
        tip = ns.Lkey("You might come.") }, STATUS_WORDS),
    l = localized({ label = ns.Lkey("Late"), word = ns.Lkey("Late"), colour = "gold",
        tip = ns.Lkey("You're coming, but late.") }, STATUS_WORDS),
    n = { label = "Chetny na rezerwe", word = "Chetny na rezerwe", colour = "gold", tip = "Zgloszenie. Dopiero Opiekun lub Rada przydziela do rezerwy rajdu." },
}
-- Your pill, as Raids.event's mine.pill names it (in English: shown
-- through L, pillOf).
local PILL_COLOUR = {
    Confirmed = "ok", Bench = "gold", Coming = "ok", Tentative = "gold", Late = "gold", ["Can't"] = "gold", ["Reserve candidate"] = "gold",
}
local STATE_WORDS = { label = true }
local STATE = {
    upcoming  = localized({ label = ns.Lkey("Upcoming"),  colour = "text" }, STATE_WORDS),
    live      = localized({ label = ns.Lkey("Live"),      colour = "ok" }, STATE_WORDS),
    ended     = localized({ label = ns.Lkey("Ended"),     colour = "dim" }, STATE_WORDS),
    cancelled = localized({ label = ns.Lkey("Cancelled"), colour = "olympus" }, STATE_WORDS),
}
local ROLE_PLURAL = localized({
    T = ns.Lkey("Tanks"), H = ns.Lkey("Healers"), D = ns.Lkey("DPS"), none = ns.Lkey("No role"),
})
-- A drop's or a menu pick's outcome: the player's short name, then where to.
local LANE_DONE = {
    c = ns.Lkey("%s: Confirmed."), b = ns.Lkey("%s: on the Bench."), ["-"] = ns.Lkey("%s: back to signed up."),
}

local TEXT = localized({
    newEvent      = ns.Lkey("New event"),
    past          = ns.Lkey("Past raids"),
    event         = ns.Lkey("Event"),
    role          = ns.Lkey("Role"),
    offRole       = ns.Lkey("Off role"),
    lineup        = "Sklad rajdu",
    unassigned    = "Bez przydzialu",
    save          = ns.Lkey("Save"),
    notePlace     = ns.Lkey("Note (optional)"),
    signedUp      = ns.Lkey("Signed up"),
    confirmed     = ns.Lkey("Confirmed"),
    bench         = ns.Lkey("Bench"),
    cantCome      = "Rezerwa",
    coming        = ns.Lkey("Coming"),
    late          = ns.Lkey("Late"),
    tentative     = ns.Lkey("Tentative"),
    cant          = "Rezerwa",
    noAnswer      = ns.Lkey("No answer"),
    show          = ns.Lkey("click to show"),
    hide          = ns.Lkey("click to hide"),
    nobodyYet     = ns.Lkey("Nobody has signed up yet."),
    noneConfirmed = ns.Lkey("Nobody confirmed yet."),
    noneBench     = ns.Lkey("Nobody on the Bench."),
    noPast        = ns.Lkey("No past raids in your copy."),
    noUpcoming    = ns.Lkey("No raids coming up."),
    pick          = ns.Lkey("Choose Coming or Bench, choose a specialization and click Save. GS will be recalculated."),
    unsaved       = ns.Lkey("Not saved yet: Save signs you up."),
    asking        = ns.Raids.ASKING,
    empty         = ns.Raids.EMPTY,
    emptyHint     = ns.Lkey("Use New event to create one."),
    notInGuild    = ns.Raids.NOT_IN_GUILD,
    notOnRoster   = ns.Raids.NOT_ON_ROSTER,
    cancelled     = ns.Raids.CANCELLED,
    over          = ns.Raids.OVER,
    alreadyCancelled = ns.Lkey("It's cancelled already."),
    nobodyToPlace = ns.Lkey("Nobody signed up is waiting for a place."),
    newTitle      = ns.Lkey("New raid event"),
    editTitle     = ns.Lkey("Edit raid event"),
    create        = ns.Lkey("Create"),
    saveEvent     = ns.Lkey("Save"),
    close         = ns.Lkey("Close"),
    recreate      = ns.Lkey("Cancel and create a new event"),
    titlePlace    = ns.Lkey("Onyxia's Lair, Barrow Deeps…"),
    formNote      = ns.Lkey("Optional: what to bring, where to meet"),
    noTeam        = ns.Lkey("No team"),
    hiddenTeam    = ns.Lkey("A hidden team"),
    hiddenTip     = ns.Lkey("A hidden team: only those who build raid teams see its name. Members see the raid without it, and Announce leaves it out."),
    once          = ns.Lkey("Once"),
    thisEvent     = ns.Lkey("This event"),
    laterToo      = ns.Lkey("This and later"),
    movesLimited  = ns.Lkey("Players have signed up: the start can move at most 72 hours."),
    wouldBeOver   = ns.Lkey("That raid would be over already."),
    announced     = ns.Lkey("Announced in guild chat."),
    notAnnounced  = ns.Lkey("Guild chat didn't take the line just now: try again in a moment."),
    chatLocked    = ns.Lkey("Chat is locked during this fight: announce it once the fight is over."),
    -- A signup a Raid leader imported from forevercommunity.org.
    site          = ns.Lkey("site"),
    fromSite      = ns.Lkey("Signed up on forevercommunity.org, put in by %s. Their own signup in game replaces it."),
})
T.TEXT = TEXT

-- What the tab keeps between refreshes: the event on the right, the list
-- shown, No answer unfolded, the last action's outcome ({ text, ok, id }:
-- id the event it was about, nil for any), the signup bar's drafts (event
-- id -> { status, role, bring, note, dirty }) and the open form's draft.
local selectedId
local showPast     = false
local noAnswerOpen = false
local status
local drafts       = {}
local form
local raidSubview  = "signup"   -- signup | manage

local widgets       -- pane.widgets, once built
local redraw        -- the window's refresh (defined once the tab is built)

-- What one refresh reads once and every row then asks (emptied as each
-- refresh starts): mine, this account's characters (names without realm
-- -> true); lastRole, the role this character last signed up with (false
-- for none).
local cache = {}

-- ---------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------

local bare = ns.Store.bare

local function short(name)
    return type(name) == "string" and ns.shortName(name) or ""
end

local function dim(text)
    return S.hex.dim .. tostring(text) .. "|r"
end

--- This account's characters here, names without realm -> true: the
--- local list (Alts.mine, so before any link has settled too), this
--- character, and those linked to its player.
local function myNames()
    if not cache.mine then
        local Alts, set = ns.Alts, {}
        for _, c in ipairs(Alts.mine()) do
            set[bare(c.name)] = true
        end
        local me = ns.me()
        if type(me) == "string" then
            set[bare(me)] = true
        end
        for _, c in ipairs(Alts.charactersOf(Alts.myPlayer())) do
            set[bare(c)] = true
        end
        cache.mine = set
    end

    return cache.mine
end

--- Is this player ours (this account's)? Its main, or one of this
--- account's characters whose link hasn't settled yet (it is a player of
--- its own until then).
local function isMine(player)
    if type(player) ~= "string" then
        return false
    end

    local mine = ns.Alts.myPlayer()

    return (type(mine) == "string" and bare(player) == bare(mine)) or myNames()[bare(player)] == true
end

--- An outcome worded for chat ("invited 3 for ...") as a sentence.
local function sentence(text)
    return (tostring(text or ""):gsub("^%l", string.upper))
end

--- The status line's text goes through L: Raids' reasons (Raids.NOT_READY,
--- a refusal's why) are English keys; text already in the player's
--- language reads as itself.
local function setStatus(text, ok, id)
    status = text and { text = L[text], ok = ok and true or false, id = id } or nil
end

--- "3 h", "1 h 30 min", "45 min".
local function lengthText(minutes)
    minutes = math.floor(tonumber(minutes) or 0)
    local h, m = math.floor(minutes / 60), minutes % 60
    if h == 0 then
        return ("%d min"):format(m)
    end
    if m == 0 then
        return ("%d h"):format(h)
    end

    return ("%d h %d min"):format(h, m)
end

--- A start in short, on the realm's clock: "8 PM", "8:30 PM" (or "20:00").
--- w: its reading on that clock (Time.realm), when the caller has it.
local function shortClock(t, w)
    w = w or ns.Time.realm(t)
    if ns.Time.military() then
        return ("%02d:%02d"):format(w.hour, w.min)
    end

    local h, half = (w.hour + 11) % 12 + 1, w.hour < 12 and "AM" or "PM"
    if w.min == 0 then
        return ("%d %s"):format(h, half)
    end

    return ("%d:%02d %s"):format(h, w.min, half)
end

--- When an event is, from now: "in 2 days", "on now, ends in 2 hours",
--- "ended 3 days ago".
local function relativeText(ev)
    if ev.state == "live" then
        return L["on now, ends %s"]:format(ns.Time.fromNow(ev.ends))
    end
    if ev.state == "ended" then
        return L["ended %s"]:format(ns.Time.fromNow(ev.ends))
    end

    return ns.Time.fromNow(ev.at)
end

--- May this character see hidden raid teams (those who build them)?
local function seesHidden()
    local me = ns.me()

    return me ~= nil and ns.Store.member(me) ~= nil and ns.Store.can(me, "build") and true or false
end

--- Raid team id as held, or nil; and whether it is hidden.
local function teamOf(id)
    local g = id and ns.Config.groupView(id)
    if not g then
        return nil
    end

    return g, not g.visible
end

--- The name of raid team id as this viewer may see it, or nil: a hidden
--- team is a builder's work in progress, named only to those who build
--- raid teams (as Raid Groups and Attendance have it), never in guild
--- chat (public: guild chat is everyone's).
local function teamName(id, public)
    local g, hidden = teamOf(id)
    if not g or (hidden and (public or not seesHidden())) then
        return nil
    end

    return g.name
end

--- The raid teams to pick from, A to Z by name, the id breaking a tie
--- (the owner's rule for every list of raid teams); hidden ones only for
--- those who build them.
local function teams()
    local list = ns.Store.groups(seesHidden())
    table.sort(list, function(a, b)
        local x, y = ns.Store.fold(a.name or ""), ns.Store.fold(b.name or "")
        if x ~= y then
            return x < y
        end

        return a.id < b.id
    end)

    return list
end

-- A font string to measure text with, per font.
local probes = {}

local ROLE_ICON_TEXTURE = "Interface\\LFGFrame\\UI-LFG-ICON-ROLES"
local ROLE_ICON_COORDS = {
    T = {0, 67/256, 67/256, 134/256},
    H = {67/256, 134/256, 0, 67/256},
    D = {67/256, 134/256, 67/256, 134/256},
}

local function applyRoleTexture(tex, role)
    local c = role and ROLE_ICON_COORDS[role]
    tex:SetTexture(ROLE_ICON_TEXTURE)
    if c then
        tex:SetTexCoord(c[1], c[2], c[3], c[4])
        tex:Show()
    else
        tex:Hide()
    end
end

local function textWidth(text, font)
    font = font or "GameFontHighlightSmall"
    local fs = probes[font]
    if not fs then
        fs = UIParent:CreateFontString(nil, "OVERLAY", font)
        fs:SetAlpha(0)
        probes[font] = fs
    end
    fs:SetText(text or "")
    local w = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()

    return math.ceil(tonumber(w) or 0)
end

--- How wide S.pill draws this text.
local function pillWidth(text)
    return textWidth(text, "GameFontNormalSmall") + 2 * PILL_PAD
end

--- Is chat held back now (Midnight's messaging lockdown: a boss fight, a
--- match)? Nothing an addon sends then goes out.
local function chatLocked()
    local f = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if type(f) ~= "function" then
        return false
    end

    local ok, locked = pcall(f)

    return ok and ns.usable(locked) and locked == true
end

--- One line in guild chat: true if the game took it (ask chatLocked
--- first: what is sent in a lockdown never goes out).
local function sendChat(text)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if send then
        return (pcall(send, text, "GUILD"))
    end

    return false
end

--- A tooltip for a widget the skin made (its own OnEnter keeps the look).
local function tip(widget, text)
    widget:HookScript("OnEnter", function(self)
        local t = type(text) == "function" and text(self) or text
        if t and t ~= "" then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(t, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    widget:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

--- Keep a box's own text while it is typed in: a refresh writing the
--- draft back would move the cursor.
local function trackFocus(box)
    box:HookScript("OnEditFocusGained", function(self)
        self.focused = true
    end)
    box:HookScript("OnEditFocusLost", function(self)
        self.focused = false
    end)
end

local function letGo(box)
    if box then
        box.focused = false
        box:ClearFocus()
    end
end

local function setBox(box, text)
    if not box.focused then
        box:SetText(text or "")
    end
end

-- ---------------------------------------------------------------------
-- Widgets of our own
-- ---------------------------------------------------------------------

--- A small arrow pointing down on a button: it opens a menu. Four thin
--- bars, widest on top (no font glyph, no texture file), at the right end
--- or, centred, as the whole face; gold, dim while disabled.
local function caret(b, centred)
    b.caret = {}
    for i, width in ipairs({ 7, 5, 3, 1 }) do
        local t = b:CreateTexture(nil, "OVERLAY")
        t:SetSize(width, 1)
        if centred then
            t:SetPoint("TOP", b, "CENTER", 0, 3 - i)
        else
            t:SetPoint("TOP", b, "RIGHT", -11, 3 - i)
        end
        b.caret[i] = t
    end

    local function paint(self)
        local c = self:IsEnabled() and S.colour.gold or S.colour.dim
        for _, t in ipairs(self.caret) do
            t:SetColorTexture(c[1], c[2], c[3], 0.9)
        end
    end
    hooksecurefunc(b, "SetEnabled", paint)
    paint(b)

    if not centred then
        b.label:ClearAllPoints()
        b.label:SetPoint("CENTER", b, "CENTER", -6, 0)
    end
end

--- A pill to pick (Coming, Tentative, ...): its colour's tint, stronger
--- and edged while it is the one picked. b:SetSelected(v).
local function choicePill(parent, text, colour, tipText)
    local variant = colour == "ok" and "primary" or "plain"
    local width = math.max(118, textWidth(text, "GameFontNormal") + 56)
    local b = S.button(parent, text, width, CHOICE_H, variant)
    b.colour = colour
    b.label:SetFontObject("GameFontNormal")
    b.label:ClearAllPoints()
    b.label:SetPoint("CENTER", b, "CENTER", 9, 0)
    b.label:SetJustifyH("CENTER")
    b.label:SetShadowColor(0, 0, 0, 0.95)
    b.label:SetShadowOffset(1, -1)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("RIGHT", b.label, "LEFT", -5, 0)
    if text == "Rezerwa" or text == "Chetny na rezerwe" then
        b.icon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Waiting")
    else
        b.icon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    end

    b:SetScript("OnEnter", function(self)
        if tipText then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(tipText, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    function b:SetSelected(v)
        S.setSelected(self, v)
        if self.icon then
            self.icon:SetAlpha(v and 1 or 0.92)
        end
    end

    b:SetSelected(false)
    return b
end

--- Pills on a list's rows: a row whose data has .pill = { text, colour }
--- gets one at its right end, in the last column, which its cell leaves
--- empty. The list draws text alone, so this list's SetRows draws its
--- pills after the rows, every time: those a drag held back included.
local function withPills(list)
    local setRows = list.SetRows
    function list:SetRows(rows)
        setRows(self, rows)
        for _, r in ipairs(self.pool) do
            local want = r.data and r.data.pill
            if want then
                if not r.rowPill then
                    r.rowPill = S.pill(r, "", "dim")
                    r.rowPill:SetPoint("RIGHT", r, "RIGHT", -CELL_GAP, 0)
                end
                r.rowPill:SetColour(want.colour)
                r.rowPill:SetText(want.text)
                r.rowPill:Show()
            elseif r.rowPill then
                r.rowPill:Hide()
            end
        end
    end

    return list
end

--- A value with a button on each side: { minus, value (a raised box with
--- .text), plus }. onStep(-1 or 1).
local function stepper(parent, valueW, less, more, onStep)
    local s = { valueW = valueW }
    s.minus = S.button(parent, less, BOX_H, BOX_H)
    s.plus = S.button(parent, more, BOX_H, BOX_H)
    s.value = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    S.panel(s.value, true)
    s.value.text = S.text(s.value, "", false)
    s.value.text:SetPoint("LEFT", s.value, "LEFT", 3, 0)
    s.value.text:SetPoint("RIGHT", s.value, "RIGHT", -3, 0)
    s.value.text:SetWordWrap(false)
    s.value.text:SetJustifyH("CENTER")
    s.minus:SetScript("OnClick", function() onStep(-1) end)
    s.plus:SetScript("OnClick", function() onStep(1) end)

    return s
end

local function stepperWidth(valueW)
    return 2 * BOX_H + valueW + 2 * 2
end

-- ---------------------------------------------------------------------
-- Layout
-- ---------------------------------------------------------------------

--- Where everything goes in a pane W x H: name -> { x, y, w, h }, pixels
--- from the pane's top left (y down). opts: manage (the right holder's
--- Event and Invite), noteLines (lines under the event list), eventW,
--- inviteW, roleLabelW and choiceW (key -> width), the measured widths.
--- L.leftW, L.cards (events as cards), L.x0 and L.rw (the right side).
function T.layout(W, H, opts)
    local o = opts or {}
    local L = {}
    local leftW = eventWidth(W)
    L.leftW, L.cards = leftW, W > CARDS_FROM

    -- Left: Past raids and New event, the events, the note under them.
    -- The checkbox's square (14 of its 24 px) lines up with the list.
    L.past = { x = -5, y = -1, w = 24, h = 24 }
    L.newEvent = { x = leftW - NEW_W - 2, y = BOX_H + GAP, w = NEW_W, h = BOX_H }
    local lines = tonumber(o.noteLines) or 0
    local noteH = lines > 0 and (lines * LINE_H + GAP) or 0
    local top = 2 * (BOX_H + GAP)
    L.events = { x = 0, y = top, w = leftW, h = H - top - noteH }
    L.note = { x = 0, y = H - noteH + GAP, w = leftW, h = math.max(0, noteH - GAP) }
    L.paneMessage = { x = 0, y = math.floor(H / 2) - 30, w = W, h = 60 }

    -- The right side.
    local x0 = leftW + COL_GAP
    local rw = W - x0
    L.x0, L.rw = x0, rw
    L.message = { x = x0, y = math.floor(H / 2) - 30, w = rw, h = 60 }

    -- Header, line 1: the title and its state pill (L.title is their
    -- room); the right holder's Event menu and Invite at the right end.
    local right = W
    if o.manage then
        local inviteW, eventW = o.inviteW or 112, o.eventW or 64
        L.invite = { x = W - inviteW, y = 0, w = inviteW, h = BOX_H }
        L.eventMenu = { x = L.invite.x - GAP - eventW, y = 0, w = eventW, h = BOX_H }
        right = L.eventMenu.x - GAP
    end
    L.title = { x = x0, y = 3, w = right - x0, h = TITLE_H }
    -- Line 2: when, how long, the size, the team, by whom, the note.
    L.details = { x = x0, y = BOX_H + 4, w = rw, h = LINE_H }
    L.hover = { x = x0, y = 0, w = right - x0, h = BOX_H + 4 + LINE_H }

    -- The signup bar, row 1: the attendance choice only.
    local y1 = L.details.y + LINE_H + GAP + 44
    local x = x0
    L.choices = {}
    for _, key in ipairs(STATUS_ORDER) do
        local w = (o.choiceW and o.choiceW[key]) or 60
        L.choices[key] = { x = x, y = y1, w = w, h = CHOICE_H }
        x = x + w + STEP
    end

    L.gsHint={x=x+6,y=y1+6,w=math.max(1,W-x-6),h=LINE_H}
    -- Row 2: main spec and off spec side by side.
    local y2 = y1 + CHOICE_H + 8
    local roleLabelW = 60
    L.roleLabel = { x = x0, y = y2 + 3, w = roleLabelW, h = LINE_H }
    local roleX = x0 + roleLabelW + STEP
    L.roles = {}
    for _, role in ipairs(S.roleOrder) do
        L.roles[role] = { x = roleX, y = y2, w = ROLE_W, h = CHOICE_H }
        roleX = roleX + ROLE_W + STEP
    end
    local offLabelW = 52
    roleX = roleX + GAP + 8
    L.offLabel = { x = roleX, y = y2 + 3, w = offLabelW, h = LINE_H }
    local offX = roleX + offLabelW + STEP
    L.offRoles = {}
    for _, role in ipairs(S.roleOrder) do
        L.offRoles[role] = { x = offX, y = y2, w = ROLE_W, h = CHOICE_H }
        offX = offX + ROLE_W + STEP
    end

    -- Row 3: explicit class specialization of the logged-in character.
    local y3 = y2 + CHOICE_H + 10
    L.bringLabel = { x = x0, y = y3 + 3, w = 94, h = LINE_H }
    L.bringButtons = { x = x0 + 98, y = y3, w = rw - 98, h = BOX_H*2+4 }

    -- Row 4: note and Save.
    local y4 = y3 + BOX_H*2 + 12
    L.save = { x = W - SAVE_W, y = y4, w = SAVE_W, h = BOX_H }
    L.noteBox = { x = x0, y = y4, w = rw - SAVE_W - GAP, h = BOX_H }

    -- The two columns: Signed up, and the Lineup (Confirmed over the
    -- Bench); the status line under them.
    local yt = y4 + BOX_H + GAP + 2
    local colW = math.floor((rw - LIST_GAP) / 2)
    local x2 = W - colW
    L.colW, L.x2 = colW, x2
    L.signedTitle = { x = x0, y = yt, w = colW, h = TITLE_H }
    L.confTitle = { x = x2, y = yt, w = colW, h = TITLE_H }
    -- Extra line for "Zmien grupe" and "Grupy..." controls. Keeping
    -- them outside the header prevents overlap on narrow displays.
    local yl = yt + TITLE_H + 12
    local listsH = H - LINE_H - 2 - yl
    L.signed = { x = x0, y = yl, w = colW, h = listsH }
    local confH = math.floor((listsH - TITLE_H - GAP) * CONFIRMED_SHARE)
    L.confirmed = { x = x2, y = yl, w = colW, h = confH }
    L.benchTitle = { x = x2, y = yl + confH + 4, w = colW, h = TITLE_H }
    L.bench = { x = x2, y = yl + confH + TITLE_H + GAP, w = colW, h = listsH - confH - TITLE_H - GAP }
    L.status = { x = x0, y = H - LINE_H, w = rw, h = LINE_H }

    -- The form, in the right side's place.
    L.form = { x = x0, y = 0, w = math.min(rw, FORM_MAX_W), h = H }

    return L
end

--- Where the form's fields go in its card's body, w x h (as T.layout's).
function T.formLayout(w, h)
    local L = {}
    local X = FIELD_X

    local function labelAt(key, y)
        L[key] = { x = 0, y = y + 4, w = X - 4, h = LINE_H }
    end

    local y = 0
    labelAt("titleLabel", y)
    L.titleBox = { x = X, y = y, w = w - X - 86 - STEP, h = BOX_H }
    L.suggest = { x = w - 86, y = y, w = 86, h = BOX_H }

    y = y + BOX_H + GAP
    labelAt("dayLabel", y)
    L.day = { x = X, y = y, valueW = DAY_W }

    y = y + BOX_H + GAP
    labelAt("timeLabel", y)
    L.hour = { x = X, y = y, valueW = HOUR_W }
    L.minute = { x = X + stepperWidth(HOUR_W) + GAP, y = y, valueW = MINUTE_W }

    y = y + BOX_H + GAP
    labelAt("lengthLabel", y)
    L.length = { x = X, y = y, valueW = LENGTH_W }
    local sx = X + stepperWidth(LENGTH_W) + 8
    L.sizeLabel = { x = sx, y = y + 4, w = 48, h = LINE_H }
    sx = sx + 50
    L.sizes = {}
    for i = 1, #SIZES do
        L.sizes[i] = { x = sx, y = y, w = SIZE_W, h = BOX_H }
        sx = sx + SIZE_W + 3
    end
    L.sizeBox = { x = sx + 1, y = y, w = 32, h = BOX_H }

    y = y + BOX_H + GAP
    labelAt("teamLabel", y)
    L.team = { x = X, y = y, w = TEAM_W, h = BOX_H }
    local rx = X + TEAM_W + 8
    L.weeksLabel = { x = rx, y = y + 4, w = 66, h = LINE_H }
    L.weeks = { x = rx + 68, y = y, valueW = WEEKS_W }

    y = y + BOX_H + GAP
    labelAt("noteLabel", y)
    L.noteBox = { x = X, y = y, w = w - X, h = BOX_H }

    y = y + BOX_H + GAP
    L.preview = { x = 0, y = y + 2, w = w, h = LINE_H }
    L.timeNote = { x = 0, y = y + 2 + LINE_H + 2, w = w, h = 2 * LINE_H }

    y = y + 2 + LINE_H + 2 + 2 * LINE_H + GAP
    labelAt("scopeLabel", y)
    L.scopeThis = { x = X, y = y, w = 100, h = BOX_H }
    L.scopeLater = { x = X + 100 + GAP, y = y, w = 110, h = BOX_H }

    -- At the bottom: what the last try said, then the buttons.
    L.submit = { x = 0, y = h - BOX_H, w = 80, h = BOX_H }
    L.close = { x = 80 + GAP, y = h - BOX_H, w = 70, h = BOX_H }
    local rcx = 80 + GAP + 70 + GAP
    L.recreate = { x = rcx, y = h - BOX_H, w = math.max(60, math.min(200, w - rcx)), h = BOX_H }
    L.formStatus = { x = 0, y = h - BOX_H - 4 - 2 * LINE_H, w = w, h = 2 * LINE_H }

    return L
end

local function place(frame, r, rel)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", rel, "TOPLEFT", r.x, -r.y)
    frame:SetSize(r.w, r.h)
end

local function placeStepper(s, r, rel)
    s.minus:ClearAllPoints()
    s.minus:SetPoint("TOPLEFT", rel, "TOPLEFT", r.x, -r.y)
    s.value:ClearAllPoints()
    s.value:SetPoint("TOPLEFT", rel, "TOPLEFT", r.x + BOX_H + 2, -r.y)
    s.value:SetSize(s.valueW, BOX_H)
    s.plus:ClearAllPoints()
    s.plus:SetPoint("TOPLEFT", rel, "TOPLEFT", r.x + BOX_H + 2 + s.valueW + 2, -r.y)
end

-- ---------------------------------------------------------------------
-- Reading the copy
-- ---------------------------------------------------------------------

--- The later events of ev's series, not over and not cancelled ("this
--- and later" changes them too). upcoming: Raids.events() when the
--- caller has it already.
local function laterInSeries(ev, upcoming)
    local n = 0
    if not ev.series then
        return n
    end
    for _, other in ipairs(upcoming or ns.Raids.events()) do
        if other.id ~= ev.id and other.series == ev.series and other.at > ev.at and other.state ~= "cancelled" then
            n = n + 1
        end
    end

    return n
end

--- Has anyone signed up for this event, or been placed (the 72 hours)?
local function hasParts(ev)
    local c = ev.counts
    if c.coming + c.tentative + c.late + c.cant + c.confirmed + c.bench > 0 then
        return true
    end

    return ns.Config.each("M", function() end, ev.id) > 0
end

--- The role a new signup of this character starts with: its role on the
--- roster, else the last it signed up with (Raids' own default; read
--- once a refresh).
local function defaultRole(me)
    local m = ns.Store.member(me)
    if m and m.tag and m.tag.role then
        return m.tag.role
    end

    if cache.lastRole == nil then
        local mine, newest = bare(me), nil
        ns.Config.each("N", function(_, n, _, who)
            if who == mine and n.role and (not newest or n.t > newest.t) then
                newest = n
            end
        end)
        cache.lastRole = newest and newest.role or false
    end

    return cache.lastRole or nil
end

--- The signup bar's draft for an event: what was chosen and not saved,
--- else the signup as held (see THE SIGNUP BAR): the newest of this
--- account's for it, the one that counts and your pill shows, whichever
--- of your characters made it.
local function draftFor(ev)
    local d = drafts[ev.id]
    if d and d.dirty then
        return d
    end

    local me = ns.me()
    local held = ev.mine and ev.mine.signup
    d = { id = ev.id, dirty = false }
    if held and ns.Realms.same(held.char,me) and ns.Realms.same(held.bring or held.char,me) then
        d.status, d.role, d.offRole, d.note = held.status, held.role, held.offRole, held.note or ""
        d.gsSpec = held.gsSpec
    else
        d.note = ""
    end
    drafts[ev.id] = d

    return d
end

--- The bar's draft for event id (selectedId when nil): as the last
--- refresh drew it, for the bar's own clicks and keys (no new read of the
--- copy on every key typed in the note); nil without one.
local function barDraft(id)
    id = id or selectedId
    if not id then
        return nil
    end
    if drafts[id] then
        return drafts[id]
    end

    local ev = ns.Raids.event(id)

    return ev and draftFor(ev) or nil
end

--- Whom "Invite N online" invites, from the event as shown: Raids.invitees'
--- rule (those confirmed who can come; while nobody is, those signed up
--- Coming or Late, each with the character they bring), without reading
--- the copy again on every refresh. The click asks Raids itself.
local function inviteesOf(ev, roster)
    return ns.Raids.invitees(ev.id, ev, roster)
end

-- ---------------------------------------------------------------------
-- Actions
-- ---------------------------------------------------------------------

local function saveSignup(ev)
    local d = drafts[ev.id]
    if not (d and d.status) then
        return
    end
    if not ns.GearProfiles.allowed(d.gsSpec) or not d.role then
        setStatus(ns.L["Choose the character's specialization."], false, ev.id)
        redraw()
        return
    end
    local ok,why=ns.Raids.signUp(ev.id,{status=d.status,role=d.role,offRole=d.offRole or false,
        gsSpec=d.gsSpec,note=d.note or ""})
    if ok then
        d.dirty = false
        local text
        if d.role then
            text = L["Signed up for %s: %s (%s)."]:format(ev.title, STATUS[d.status].word, S.roleLabel[d.role])
        else
            text = L["Signed up for %s: %s."]:format(ev.title, STATUS[d.status].word)
        end
        local record=ns.Config.item(ns.Config.signupKey(ev.id,ns.me()))
        if record and record.gsScore then
            text=short(ns.me()).." / "..ns.GearProfiles.name(record.gsSpec).." / GS "..record.gsScore.." - "..STATUS[d.status].word
        end
        setStatus(text, true, ev.id)
    else
        setStatus(why, false, ev.id)
    end
    redraw()
end

-- This hook is bound after the event-group functions below are loaded;
-- confirmation and event groups stay in the same shared Config store.
local ensureEventGroupForConfirmation
local raidGroupsFor, assignToRaidGroup, removeRaidGroup, removePlayerFromEventGroups, moveToRaidGroup

--- One drop or menu pick: one place in the lineup (Raids.setLane).
local function setLane(id, player, lane)
    local ok, why = ns.EventGroups.trackMove(id, player, function()
        local accepted, reason = ns.Raids.setLane(id, player, lane)
        if not accepted then return false, reason end
        local ev = ns.Raids.event(id)
        local message = L[LANE_DONE[lane]]:format(short(player))
        if lane == "c" and ensureEventGroupForConfirmation then
            local grouped, detail = ensureEventGroupForConfirmation(ev, player)
            if grouped == false then return false, message .. " | " .. tostring(detail) end
        elseif ev and ns.Store.can(ns.me(), "build") then
            local reserve
            if lane == "b" then
                for _, g in ipairs(raidGroupsFor(ev)) do if g.reserve then reserve = g.id; break end end
            end
            local grouped, detail
            if reserve then grouped, detail = assignToRaidGroup(ev, player, reserve)
            else grouped, detail = removePlayerFromEventGroups(ev, player) end
            if not grouped then return false, message .. " | " .. tostring(detail) end
        end
        return true, message
    end)
    setStatus(why, ok, id)
    redraw()

    return ok
end

local function confirmAll(ev, withLate)
    local Raids = ns.Raids
    local before = Raids.event(ev.id)
    local ok, why = Raids.confirmAll(ev.id, withLate)
    if ok then
        local after = Raids.event(ev.id) or before
        if ensureEventGroupForConfirmation and after and after.counts.confirmed > 0 then
            ensureEventGroupForConfirmation(after)
        end
        local c = after.counts.confirmed - before.counts.confirmed
        local b = after.counts.bench - before.counts.bench
        if c + b == 0 then
            setStatus(TEXT.nobodyToPlace, true, ev.id)
        else
            setStatus(L["Confirmed %d, %d to the Bench."]:format(c, b), true, ev.id)
        end
    else
        setStatus(why, false, ev.id)
    end
    redraw()
end

--- The guild line: "Molten Core (Main Raid): Fri Oct 23, 8:00 PM realm
--- time, in 2 days. Sign up with /fg raids" ("on now, ends in 2
--- hours" once it has started; a hidden team left out). Well under
--- chat's 255: the title is 32 at most, a team's name too.
local function announceText(ev)
    local team = ev.team and teamName(ev.team, true)
    if team then
        return L["%s (%s): %s realm time, %s. Sign up with /fg raids"]:format(ev.title, team, ns.Time.format(ev.at),
            relativeText(ev))
    end

    return L["%s: %s realm time, %s. Sign up with /fg raids"]:format(ev.title, ns.Time.format(ev.at), relativeText(ev))
end

local function announce(ev)
    -- Before the first compare the copy may be last session's: a raid
    -- moved or cancelled since would be announced as it was.
    if ns.Raids.readiness() ~= "ready" then
        setStatus(ns.Raids.NOT_READY, false, ev.id)
    elseif chatLocked() then
        setStatus(TEXT.chatLocked, false, ev.id)
    elseif sendChat(announceText(ev)) then
        setStatus(TEXT.announced, true, ev.id)
    else
        setStatus(TEXT.notAnnounced, false, ev.id)
    end
    redraw()
end

local function cancelEvent(ev, scope, later)
    local when = ns.Time.format(ev.at)
    local what
    if scope ~= "later" then
        what = L["Cancel %s on %s? It stays listed as cancelled, and those going are told."]:format(ev.title, when)
    elseif later == 1 then
        what = L["Cancel %s on %s, and the later one in its series? It stays listed as cancelled, and those going are told."]
            :format(ev.title, when)
    else
        what = L["Cancel %s on %s, and the %d later ones in its series? It stays listed as cancelled, and those going are told."]
            :format(ev.title, when, later)
    end
    UI.confirm(what, function()
        local ok, why = ns.Raids.cancel(ev.id, nil, scope)
        if ok then
            setStatus(L["Cancelled %s."]:format(ev.title), true, ev.id)
        else
            setStatus(why, false, ev.id)
        end
        redraw()
    end)
end

--- The attendance a delete takes with it: the final (or the corrections
--- before one) and how many players it marks, and how many records of
--- the raid are held. Config drops them with the event, for everyone.
local function attendanceOf(ev)
    local Config = ns.Config
    local f = Config.item(Config.finalKey(ev.id))
    local marked, seen = 0, {}
    for _, map in ipairs({ f and f.marks or {}, f and f.fixes or {} }) do
        for name in pairs(map) do
            if not seen[name] then
                seen[name] = true
                marked = marked + 1
            end
        end
    end

    return f, marked, Config.each("W", function() end, ev.id)
end

--- What Delete takes, for its tip in the Event menu and its question.
local function deleteWhat(ev)
    local f, marked, records = attendanceOf(ev)
    if f and f.final then
        if marked == 1 then
            return L["its signups, its lineup and its final attendance (%d player marked)"]:format(marked)
        end

        return L["its signups, its lineup and its final attendance (%d players marked)"]:format(marked)
    elseif f or records > 0 then
        return L["its signups, its lineup and the attendance recorded for it"]
    end

    return nil
end

local function deleteEvent(ev)
    local what = deleteWhat(ev)
    local text
    if what then
        text = L["Delete %s on %s? %s go with it, for everyone, and can't be brought back."]:format(ev.title,
            ns.Time.format(ev.at), sentence(what))
    else
        text = L["Delete %s on %s? Its signups and lineup go with it, for everyone."]:format(ev.title,
            ns.Time.format(ev.at))
    end
    if ev.state == "upcoming" or ev.state == "live" then
        text = text .. " " .. L["Cancel keeps it, shown as cancelled."]
    end
    UI.confirm(text, function()
        local ok, why = ns.Raids.remove(ev.id)
        if ok then
            setStatus(L["Deleted %s."]:format(ev.title), true)
            if selectedId == ev.id then
                selectedId = nil
            end
        else
            setStatus(why, false, ev.id)
        end
        redraw()
    end)
end

local function invite(ev)
    local ok, msg = ns.Invite.players(ns.Raids.invitees(ev.id), ev.title)
    setStatus(sentence(msg), ok, ev.id)
    redraw()
end

-- ---------------------------------------------------------------------
-- The form's draft
-- ---------------------------------------------------------------------

--- Today on the realm's clock at 8 PM, or tomorrow once that is near.
local function defaultStart()
    local now = ns.now()
    local at = ns.Time.atClock(now, 20, 0)
    if at <= now + 30 * 60 then
        at = ns.Time.addDays(at, 1)
    end

    return at
end

local function openForm(mode, ev)
    if widgets then
        letGo(widgets.form.titleBox)
        letGo(widgets.form.noteBox)
        letGo(widgets.form.sizeBox)
        letGo(widgets.view.note)
    end

    if mode == "edit" and ev then
        form = {
            mode = "edit", id = ev.id, series = ev.series, raidType = ev.raidType, title = ev.title, at = ev.at, dur = ev.dur, size = ev.size,
            team = ev.team, note = ev.note or "", weeks = 1, scope = "this", parts = hasParts(ev),
            later = laterInSeries(ev),
        }
        -- The event as the form found it: Save sends only what differs
        -- (see formDef), and what the form leaves alone follows the event.
        form.orig = {}
        for _, k in ipairs(FORM_FIELDS) do
            form.orig[k] = form[k]
        end
    else
        form = {
            mode = "new", title = "", at = defaultStart(), dur = 180, size = 25, team = nil, note = "", weeks = 1,
            scope = "this", later = 0,
        }
    end
    redraw()
end

local function closeForm()
    if widgets then
        letGo(widgets.form.titleBox)
        letGo(widgets.form.noteBox)
        letGo(widgets.form.sizeBox)
    end
    form = nil
end

--- A change in the form: what the last try said is old news.
local function edited()
    if form then
        form.status, form.tooFar = nil, false
    end
    redraw()
end

--- What Raids is asked for: a new event's every field; an edit's only
--- those the form changed from the event as it found it (Raids keeps the
--- rest as each event has it: "this and later" never puts this event's
--- title, team, length, size or note on a later one the officer didn't
--- change, nor a field another officer changed meanwhile back). team =
--- false takes the team off.
local function formDef(f, forEdit)
    if not forEdit then
        return { raidType = f.raidType, title = f.title, at = f.at, dur = f.dur, size = f.size, note = f.note, team = f.team }
    end

    local def, orig = {}, f.orig or {}
    for _, k in ipairs(FORM_FIELDS) do
        if f[k] ~= orig[k] then
            def[k] = f[k]
        end
    end
    if def.team == nil and f.team ~= orig.team then
        def.team = false
    end

    return def
end

local function createdText(def, n)
    if n > 1 then
        return L["Created %s, %s, and %d more a week apart."]:format(def.title, ns.Time.format(def.at), n - 1)
    end

    return L["Created %s, %s."]:format(def.title, ns.Time.format(def.at))
end

local function submitForm()
    local f = form
    if not f then
        return
    end

    local Raids = ns.Raids
    if f.mode == "new" then
        local def = formDef(f, false)
        local ok, ids = Raids.create(def, nil, f.weeks)
        if ok then
            closeForm()
            showPast = false
            selectedId = ids[1]
            setStatus(createdText(def, #ids), true)
        else
            f.status, f.statusOk = ids, false
        end
    else
        local ok, why = Raids.edit(f.id, formDef(f, true), nil, f.scope)
        if ok then
            closeForm()
            setStatus(L["Saved %s."]:format(f.title), true, f.id)
        else
            f.status, f.statusOk = why, false
            f.tooFar = why == Raids.TOO_FAR
        end
    end
    redraw()
end

--- After a move of more than 72 hours was refused: a new event (or a new
--- weekly series as long as what it replaces) at the form's time, then
--- the old one cancelled (the new one first: a refusal changes nothing).
local function recreate()
    local f = form
    if not (f and f.mode == "edit") then
        return
    end

    local Raids = ns.Raids
    local old = Raids.event(f.id)
    if not old then
        f.status, f.statusOk = Raids.NO_EVENT, false
        redraw()

        return
    end

    local weeks = 1
    if f.scope == "later" then
        weeks = math.min(MAX_WEEKS, 1 + (f.later or 0))
    end

    local what
    if weeks > 1 then
        what = L["Cancel %s on %s and the later ones in its series, and create %d new events weekly from %s? Those signed up sign up again for the new one."]
            :format(old.title, ns.Time.format(old.at), weeks, ns.Time.format(f.at))
    else
        what = L["Cancel %s on %s and create a new event on %s? Those signed up sign up again for the new one."]
            :format(old.title, ns.Time.format(old.at), ns.Time.format(f.at))
    end

    UI.confirm(what, function()
        if form ~= f then
            return
        end

        local def = formDef(f, false)
        local ok, ids = Raids.create(def, nil, weeks)
        if not ok then
            f.status, f.statusOk, f.tooFar = ids, false, false
            redraw()

            return
        end

        local cancelled, why = Raids.cancel(f.id, nil, f.scope)
        closeForm()
        selectedId = ids[1]
        if cancelled then
            setStatus(L["%s The old one is cancelled."]:format(createdText(def, #ids)), true)
        else
            setStatus(L["%s The old one couldn't be cancelled: %s"]:format(createdText(def, #ids), L[tostring(why)]), false)
        end
        redraw()
    end)
end

-- ---------------------------------------------------------------------
-- Rows
-- ---------------------------------------------------------------------

--- Where you stand, as your pill says it (Raids' mine.pill), or nil: a
--- place in the lineup you have since said you can't come to is no
--- place (it counts as open, and no alert comes for it), so Raids says
--- Can't for it.
local function minePill(ev)
    return ev.mine and ev.mine.pill or nil
end

local function eventTooltip(ev)
    return function(t)
        local gold, text, dimC = S.colour.gold, S.colour.text, S.colour.dim
        t:AddLine(ev.title, gold[1], gold[2], gold[3])
        t:AddLine(ns.Time.format(ev.at) .. ", " .. relativeText(ev), 1, 1, 1)
        if ns.Time.differs(ev.at) then
            t:AddLine(L["Your time: %s"]:format(ns.Time.localText(ev.at)), dimC[1], dimC[2], dimC[3])
        end
        local team = ev.team and teamName(ev.team)
        local sizeLine
        if team then
            sizeLine = L["%s, %d-man, %s"]:format(lengthText(ev.dur), ev.size, team)
        else
            sizeLine = L["%s, %d-man"]:format(lengthText(ev.dur), ev.size)
        end
        t:AddLine(sizeLine, text[1], text[2], text[3])
        local c = ev.counts
        local roster = ns.EventGroups.roster(ev)
        t:AddLine(("Sklad %d/%d * Przyjda %d * Rezerwa %d"):format(roster.active, roster.capacity, c.coming+c.late,  #roster.reserve), text[1], text[2], text[3], true)
        if ev.state == "cancelled" then
            t:AddLine(L["Cancelled."], S.colour.olympus[1], S.colour.olympus[2], S.colour.olympus[3])
        end
        if ev.signupLocked then t:AddLine("Zapisy zamkniete przez GM",1,0.32,0.27) end
        local mine = minePill(ev)
        if mine then
            t:AddLine(L["You: %s"]:format(L[mine]), gold[1], gold[2], gold[3])
        end
        if ev.note and ev.note ~= "" then
            t:AddLine(ev.note, text[1], text[2], text[3], true)
        end
        t:AddLine(L["Set up by %s"]:format(short(ev.creator)), dimC[1], dimC[2], dimC[3])
    end
end

--- Your pill on an event's row (or the cancelled one), and the cell for
--- its column: "" under a pill, a dim dash with none.
local function pillOf(ev, asking)
    local p
    local mine = minePill(ev)
    if ev.state == "cancelled" then
        p = { text = STATE.cancelled.label, colour = "olympus" }
    elseif mine then
        p = { text = mine, colour = PILL_COLOUR[mine] or "dim" }
    end
    -- Raids names your pill in English (PILL_COLOUR's keys): it shows in
    -- the player's language.
    if p and mine and p.text == mine then
        p.text = L[mine]
    end
    if p and asking then
        p.colour = "dim"
    end

    return p, p and "" or dim("—")
end

local function eventRow(ev, asking, manage, w)
    local when, title = shortClock(ev.at, w), ns.Raids.displayTitle(ev)
    if asking or ev.state == "cancelled" or ev.state == "ended" then
        when, title = dim(when), dim(title)
    elseif ev.state == "live" then
        when = S.hex.ok .. when .. "|r"
    end
    local pill, cell = pillOf(ev, asking)
    local id = ev.id

    return {
        cells    = { when, title, cell },
        selected = id == selectedId,
        pill     = pill,
        eventId  = id,
        tooltip  = eventTooltip(ev),
        onClick  = function(_, button, frame)
            T.select(id, true)
            if button == "RightButton" and manage and widgets then
                T.eventMenu(frame)
            end
        end,
    }
end

--- The rows of the event list: a header per realm day, the events.
local function eventRows(list, asking, manage)
    local rows = {}
    if asking then
        rows[#rows + 1] = { cells = { dim(TEXT.asking) } }
    end

    -- One reading of the realm's clock per event, for its day and its time.
    local day
    for _, ev in ipairs(list) do
        local w = ns.Time.realm(ev.at)
        local d = ("%d-%d-%d"):format(w.year, w.month, w.day)
        if d ~= day then
            day = d
            rows[#rows + 1] = { header = true, cells = { ns.Time.day(ev.at) } }
        end
        rows[#rows + 1] = eventRow(ev, asking, manage, w)
    end

    if #list == 0 and not asking then
        rows[#rows + 1] = { cells = { dim(showPast and TEXT.noPast or TEXT.noUpcoming) } }
    end

    return rows
end

--- Shared group assignments for raid events. Forward declare before the
-- lineup menu captures these functions (they are defined later).
local selectedGroupByEvent = {}

-- The lineup menu on a row (those with the right): the same as a drop.
function T.checkDuplicates(id,player)
    local p,why=ns.Raids.duplicatePlan(id,player)
    if not p then UI.info(why) return end
    local notes={}
    for _,line in ipairs(p.conflicts) do notes[#notes+1]=ns.L["Two or more lineups, fix by hand: %s"]:format(line) end
    for _,line in ipairs(p) do notes[#notes+1]=ns.L["Sign out: %s"]:format(line) end
    if p.keep then table.insert(notes,1,ns.L["Stays in the lineup: %s"]:format(p.keep)) end
    if #p.edits==0 and #p.conflicts==0 then
        UI.info((p.keep and notes[1].."\n" or (player and ns.L["No active lineup."].."\n" or ""))..ns.L["No duplicates to remove (Wednesday to Tuesday)."])
        return
    end
    local pages={""}
    for _,line in ipairs(notes) do
        if #pages[#pages]+#line>480 and pages[#pages]~="" then pages[#pages+1]="" end
        pages[#pages]=pages[#pages]..line.."\n"
    end
    local function show(i)
        local text=ns.L["Same raid (Wednesday to Tuesday)  %d/%d"]:format(i,#pages).."\n"..pages[i]
        if i<#pages then
            UI.ask(text,ns.L["Next"],function() C_Timer.After(0,function() show(i+1) end) end)
        elseif #p.edits==0 then UI.info(text)
        else
            UI.confirm(text..ns.L["Remove these signups and reserve places from every page (%d)? The lineups stay."]:format(#p.edits),function()
                local ok,msg=ns.Raids.applyDuplicates(id,player,p.signature)
                setStatus(msg,ok,id)
                redraw()
            end)
        end
    end
    show(1)
end

local function laneMenu(id, player, from, groupId, isLeader)
    return function(_, _, frame)
        local items = {}
        if from ~= "b" then
            items[#items + 1] = { label = L["To the Bench"], onClick = function() setLane(id, player, "b") end }
        end
        if from == "c" or from == "b" then
            items[#items + 1] = { label = L["Back to signed up"], onClick = function() setLane(id, player, "-") end }
        end
        if ns.Raids.canManage() and ns.Store.can(ns.me(), "build") then
            local ev = ns.Raids.event(id)
            if ns.Raids.canManageReserve() then
                items[#items+1]={label=ns.L["Check this player's duplicates"],onClick=function() T.checkDuplicates(id,player) end}
            end
            if ev and removePlayerFromEventGroups then
                items[#items + 1] = { label = "Usun z grup rajdowych", onClick = function()
                    setLane(id, player, "-")
                end }
            end
            if groupId and from=="c" then
                items[#items+1]={label=isLeader and "Usun oznaczenie Raid Leader" or "Ustaw jako Raid Leader",onClick=function()
                    local ok,why=ns.EventGroups.setLeader(ns.Raids.event(id),groupId,not isLeader and player or nil)
                    setStatus(why or (ok and "Zapisano Raid Leadera." or "Nie zapisano Raid Leadera."),ok,id); redraw()
                end}
            end
            for _, group in ipairs(raidGroupsFor and raidGroupsFor(ev) or {}) do
                local groupId, groupName = group.id, group.label
                items[#items + 1] = {
                    label = "Przypisz do " .. groupName,
                    onClick = function()
                        local ok, reason = moveToRaidGroup(ev, player, groupId)
                        setStatus(reason, ok)
                        redraw()
                    end,
                }
            end
        end
        UI.actionMenu(frame, short(player), items)
    end
end

--- What a dragged row carries: who, how the ghost shows them, where from.
local function payload(id, player, role, from)
    local m = ns.Store.member(player)

    return { name = player, player = player, role = role, class = m and m.class, from = from, event = id }
end

--- Show the raid character first. Placement, rank and attendance stay player-based.
local RAID_RANK_COLORS = {
    pogromca="ff8585",arcyrzemieslnik="ff8585",["arcyrzemieślnik"]="ff8585",czempion="ff8585",champion="ff8585",
    ["bezimienny"]="ffff00", ["towarzysz"]="44dd55",
    ["zdobywca"]="d87919", ["straznik"]="d87919", ["strażnik"]="d87919", ["czeladnik"]="d87919",
    ["rada"]="bd77ed", ["opiekun"]="b52b35",
}
local function rolePairText(role, offRole)
    local bits = {}
    if offRole then bits[#bits + 1] = "OS " .. S.roleIcon(offRole) end
    return #bits > 0 and table.concat(bits, " ") or nil
end

function T.raidCharacterTip(t, player, name, signup)
    name = name or player
    t:AddLine(short(name), 1, 1, 1)
    if bare(name) ~= bare(player) then t:AddLine(ns.L["Main: %s"]:format(short(player))) end
    t:AddLine(ns.L["Raid character level: %s"]:format(tostring(ns.Raids.raidLevel(ns.Store.member(name)) or "-")))
    if signup and signup.gsSpec then
        t:AddLine(ns.L["At signup: %s"]:format(ns.GearProfiles.name(signup.gsSpec)),1,.83,.4)
        ns.GS.signupTip(t,signup)
    elseif signup then t:AddLine(ns.L["No data. The player must sign up again with a specialization."],1,.78,.3,true)
    elseif ns.GS and ns.GS.tooltip then ns.GS.tooltip(t, name) end
end

local function nameCell(player, extras, gearCharacter, role, offRole, raidLeader, signup)
    local name = gearCharacter or player
    local character = ns.Store.member(name)
    local cell = UI.classColoured(name, character and character.class)
    -- Keep the signup snapshot ahead of optional rank/OS/level in narrow rows.
    local badge
    if signup and signup.gsSpec then
        badge="|cffe4c46b"..ns.GearProfiles.name(signup.gsSpec)..(signup.gsFit and ("  GS "..signup.gsScore) or "  GS v4*").."|r"
    elseif signup then
        badge="|cffddaa66"..ns.L["No spec/GS"].."|r"
    else
        badge="GS "..ns.GS.format(name)
    end
    cell=badge.."   "..cell
    if raidLeader then cell="|cffff5555RL|r "..cell end
    local specText = rolePairText(role, offRole)
    if specText then cell = cell .. "  |cffc8e6c9" .. specText .. "|r" end
    local level = ns.Raids.raidLevel(character)
    cell = cell .. (level and level > 0 and (" |cffffffffLv %d|r"):format(level) or " |cff879387Lv -|r")
    local member = character
    if bare(name) ~= bare(player) then
        cell = cell .. dim(" (main: " .. short(player) .. ")")
        member = ns.Store.member(player)
    end
    local rank = member and member.rankName
    if type(rank) == "string" and rank ~= "" then
        local color = RAID_RANK_COLORS[rank:lower()] or "aab7aa"
        cell = cell .. " |cff" .. color .. rank .. "|r"
    end
    if isMine(player) then cell = cell .. dim(L[" (you)"]) end
    cell = cell .. "  |cffb0d3a9Fr " .. (ns.SoftRes and ns.SoftRes.attendanceText(player) or "—") .. "|r"
    if extras and #extras > 0 then
        cell = cell .. S.hex.dim .. "  ·  " .. table.concat(extras, "  ·  ") .. "|r"
    end
    return cell
end

local function signupTooltip(s, statusWord)
    return function(t)
        local text, dimC = S.colour.text, S.colour.dim
        T.raidCharacterTip(t, s.player, s.bring or s.char, s)
        local specLine = statusWord .. (s.role and (" · MS: " .. S.roleLabel[s.role]) or "") .. (s.offRole and (" · OS: " .. S.roleLabel[s.offRole]) or "")
        t:AddLine(specLine, text[1], text[2], text[3])
        if bare(s.char) ~= bare(s.player) then
            t:AddLine(L["Signed up on %s"]:format(short(s.char)), dimC[1], dimC[2], dimC[3])
        end
        if s.bring and bare(s.bring) ~= bare(s.char) then
            t:AddLine(L["Bringing %s"]:format(short(s.bring)), text[1], text[2], text[3])
        end
        if s.late then
            t:AddLine(L["Signed up after the start."], dimC[1], dimC[2], dimC[3])
        end
        if s.via == "site" then
            t:AddLine(TEXT.fromSite:format(short(s.by)), dimC[1], dimC[2], dimC[3], true)
        end
        if s.note and s.note ~= "" then
            t:AddLine(s.note, text[1], text[2], text[3], true)
        end
    end
end

local function signupRow(s, ev, edit, statusWord)
    local extras = {}
    if s.via == "site" then
        extras[#extras + 1] = TEXT.site
    end
    if s.late then
        extras[#extras + 1] = L["late signup"]
    end
    if s.note and s.note ~= "" then
        extras[#extras + 1] = s.note
    end

    return {
        cells   = { S.roleIcon(s.role), nameCell(s.player, extras, s.bring or s.char, s.role, s.offRole,nil,s) },
        tooltip = signupTooltip(s, statusWord),
        onClick = edit and laneMenu(ev.id, s.player, "s") or nil,
        drag    = edit and payload(ev.id, s.player, s.role, "s") or nil,
    }
end

local raidRoleOrder = { T = 1, H = 2, D = 3 }
local function byRoleThenName(a, b)
    local x, y = raidRoleOrder[a.role] or 4, raidRoleOrder[b.role] or 4
    if x ~= y then
        return x < y
    end

    return a.player < b.player
end

--- Signed up: Coming by role, then Late, Tentative, Can't, No answer.
-- Decorate display rows only. Keep the original tooltip and drag/click handlers.
function T.markAssignment(row, player, other)
    local label = ns.Raids.assignmentLabel(other, player)
    if not label then return row end
    row.cells[2] = "|cffff3030[!]|r " .. row.cells[2]
    local original = row.tooltip
    row.tooltip = function(t)
        t:AddLine(ns.L["Already in a lineup at another time"], 1, 0.2, 0.2)
        t:AddLine(label, 1, 0.85, 0.55, true)
        if original then
            t:AddLine(" ")
            original(t)
        end
    end
    return row
end

local function signedRows(ev, edit, roster, other)
    local rows = {}
    roster = roster or ns.EventGroups.roster(ev)
    local s = {y={},m={},l={},n={}}
    local function assigned(player)
        local key = ns.Realms.key(ns.Alts.playerOf(ns.Store.canonical(player) or player))
        return roster.assigned[key] ~= nil or roster.reserveKeys[key] == true
    end
    for _, code in ipairs({"y","m","l","n"}) do
        for _, p in ipairs(ev.signups[code] or {}) do
            if not assigned(p.player) then s[code][#s[code]+1]=p end
        end
    end
    if not edit and #roster.waiting > 0 then
        for _, p in ipairs(roster.waiting) do
            if p.signup then
                local code=p.signup.status or "y"; if not assigned(p.player) then s[code][#s[code]+1]=p.signup end
            end
        end
    end

    local byRole = { T = {}, H = {}, D = {}, none = {} }
    for _, x in ipairs(s.y) do
        local list = byRole[x.role] or byRole.none
        list[#list + 1] = x
    end
    for _, key in ipairs({ "T", "H", "D", "none" }) do
        local list = byRole[key]
        if #list > 0 then
            rows[#rows + 1] = { header = true, cells = { ("%s · %s  %d"):format(TEXT.coming, ROLE_PLURAL[key], #list) } }
            for _, x in ipairs(list) do
                rows[#rows + 1] = T.markAssignment(signupRow(x, ev, edit, TEXT.coming), x.player, other)
            end
        end
    end

    for _, group in ipairs({ { "l", TEXT.late }, { "m", TEXT.tentative }, { "n", "OCZEKUJACY (zgloszenia rezerwowe)" } }) do
        local list = {}
        for _, x in ipairs(s[group[1]]) do
            list[#list + 1] = x
        end
        if #list > 0 then
            table.sort(list, byRoleThenName)
            rows[#rows + 1] = { header = true, cells = { ("%s  %d"):format(group[2], #list) } }
            for _, x in ipairs(list) do
                rows[#rows + 1] = T.markAssignment(signupRow(x, ev, edit, STATUS[group[1]].word), x.player, other)
            end
        end
    end

    if #ev.noAnswer > 0 then
        rows[#rows + 1] = {
            header  = true,
            cells   = { ("%s  %d  (%s)"):format(TEXT.noAnswer, #ev.noAnswer, noAnswerOpen and TEXT.hide or TEXT.show) },
            noAnswer = true,
            onClick = function()
                noAnswerOpen = not noAnswerOpen
                redraw()
            end,
            tooltip = function(t)
                t:AddLine(L["The raid team's members who haven't signed up."], 1, 1, 1, true)
            end,
        }
        if noAnswerOpen then
            for _, x in ipairs(ev.noAnswer) do
                rows[#rows + 1] = T.markAssignment({
                    unanswered = true,
                    cells   = { S.roleIcon(x.role), nameCell(x.player, nil, x.player, x.role, x.offRole) },
                    onClick = edit and laneMenu(ev.id, x.player, "a") or nil,
                    drag    = edit and payload(ev.id, x.player, x.role, "a") or nil,
                }, x.player, other)
            end
        end
    end

    if #rows == 0 then
        rows[1] = { cells = { "", dim(TEXT.nobodyYet) } }
    end

    return rows
end

local function placeRow(p, ev, edit)
    local extras = {}
    local sgn = p.signup
    if sgn and sgn.via == "site" then
        extras[#extras + 1] = TEXT.site
    end
    if not sgn then
        extras[#extras + 1] = L["not signed up"]
    elseif sgn.status ~= "y" and not p.cant then
        extras[#extras + 1] = STATUS[sgn.status].word
    end
    if sgn and sgn.note and sgn.note ~= "" then
        extras[#extras + 1] = sgn.note
    end

    return {
        cells   = { S.roleIcon(p.role), nameCell(p.player, extras, sgn and (sgn.bring or sgn.char) or p.player, p.role, p.offRole, p.raidLeader,sgn), p.cant and "" or nil },
        pill    = p.cant and { text = TEXT.cantCome, colour = "olympus" } or nil,
        cant    = p.cant,
        tooltip = function(t)
            local text, dimC = S.colour.text, S.colour.dim
            T.raidCharacterTip(t, p.player, sgn and (sgn.bring or sgn.char), sgn)
            local specLine = (p.lane == "c" and "Sklad rajdu" or "Rezerwa") .. (p.role and (" · MS: " .. S.roleLabel[p.role]) or "") .. (p.offRole and (" · OS: " .. S.roleLabel[p.offRole]) or "")
            t:AddLine(specLine, text[1], text[2], text[3])
            if p.raidLeader then t:AddLine("Raid Leader",1,0.3,0.3) end
            if p.cant then
                t:AddLine(L["Said they can't come, after being placed: an open place."], S.colour.olympus[1],
                    S.colour.olympus[2], S.colour.olympus[3], true)
            end
            if sgn and sgn.note and sgn.note ~= "" then
                t:AddLine(sgn.note, text[1], text[2], text[3], true)
            end
            t:AddLine(L["Placed by %s"]:format(short(p.by)), dimC[1], dimC[2], dimC[3])
        end,
        onClick = edit and laneMenu(ev.id, p.player, p.lane, p.groupId, p.raidLeader) or nil,
        drag    = edit and payload(ev.id, p.player, p.role, p.lane) or nil,
    }
end

local function laneRows(list, ev, edit, empty, other)
    -- Order only the display copy; do not alter the shared roster.
    local ordered = {}
    for i, p in ipairs(list) do ordered[i] = p end
    table.sort(ordered, function(a,b)
        if not not a.raidLeader ~= not not b.raidLeader then
            return not not a.raidLeader
        end
        return byRoleThenName(a,b)
    end)
    local rows = {}
    for _, p in ipairs(ordered) do
        rows[#rows + 1] = T.markAssignment(placeRow(p, ev, edit), p.player, other)
    end
    if #rows == 0 then
        rows[1] = { cells = { "", dim(empty) } }
    end

    return rows
end

-- ---------------------------------------------------------------------
-- Drag and drop
-- ---------------------------------------------------------------------

--- May the lineup of the event on screen be changed from here, now?
local function lineupOpen(ev)
    return ev ~= nil and ns.Raids.readiness() == "ready" and ns.Raids.canManage() and ev.state ~= "cancelled"
        and ev.state ~= "ended"
end

--- Does lane ("c", "b"; "-" for the Signed up column) take this payload:
--- a player of the event on screen, from another column or lane?
local function takes(p, lane)
    if type(p) ~= "table" or p.event == nil or p.event ~= selectedId or type(p.player) ~= "string" then
        return false
    end
    if lane == "-" then
        return p.from == "c" or p.from == "b"
    end

    return p.from ~= lane
end

--- A column (or lane) to drop on. Whether the lineup may change is what
--- the last refresh found (widgets.editable: the event's id): asked on
--- every frame of a drag, it must be cheap, and Raids.setLane checks it
--- all again on the drop.
local function dropTarget(frame, lane)
    ns.DragDrop.target(frame, {
        scope   = TAB_ID,
        accepts = function(p)
            return takes(p, lane) and widgets ~= nil and widgets.editable ~= nil and widgets.editable == p.event
        end,
        drop    = function(p)
            setLane(p.event, p.player, lane)
        end,
    })
end

local function rowPayload(data)
    return data.drag
end

-- ---------------------------------------------------------------------
-- The tab
-- ---------------------------------------------------------------------

local function label(parent, text)
    local fs = S.text(parent, text, true)
    fs:SetWordWrap(false)

    return fs
end

local function columnTitle(parent, text)
    local fs = S.text(parent, text, false, "GameFontNormal")
    fs:SetTextColor(unpack(S.colour.gold))
    fs:SetWordWrap(false)

    return fs
end

local function newGroupBox(parent)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    S.panel(box, true)
    box.title = columnTitle(box, "")
    box.title:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -8)
    box.pill = S.pill(box, "", "dim")
    box.pill:SetPoint("LEFT", box.title, "RIGHT", GAP, 0)
    box.list = withPills(UI.newList(box))
    box.list:SetColumns({ S.ROLE_COLUMN, { fill = true } })
    box.list.drag = function(data)
        return rowPayload and rowPayload(data) or nil
    end
    local function wheel(_, delta)
        local host = box:GetParent() and box:GetParent():GetParent()
        if host then
            S.scrollTo(host, S.scrollOffset(host) - (tonumber(delta) or 0) * S.SCROLL_STEP)
        end
    end
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", wheel)
    box.list.frame:EnableMouseWheel(true)
    box.list.frame:SetScript("OnMouseWheel", wheel)
    box.list.scroll:SetScript("OnMouseWheel", wheel)
    return box
end

local function newCard(parent)
    local c = S.card(parent, "")
    c.when = S.text(c.body, "", false)
    c.when:SetPoint("TOPLEFT", c.body, "TOPLEFT", 2, 0)
    c.when:SetPoint("RIGHT", c.body, "RIGHT", 0, 0)
    c.when:SetWordWrap(false)
    c.counts = S.text(c.body, "", true)
    c.counts:SetPoint("TOPLEFT", c.when, "BOTTOMLEFT", 0, -3)
    c.counts:SetPoint("RIGHT", c.body, "RIGHT", 0, 0)
    c.counts:SetWordWrap(false)
    c.pill = S.pill(c, "", "dim")
    c.pill:SetPoint("TOPRIGHT", c, "TOPRIGHT", -8, -6)
    c.mark = c:CreateTexture(nil, "ARTWORK")
    c.mark:SetColorTexture(S.colour.gold[1], S.colour.gold[2], S.colour.gold[3], 0.9)
    c.mark:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    c.mark:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 0, 0)
    c.mark:SetWidth(3)
    c.mark:Hide()

    -- The whole card is the button.
    c.hit = CreateFrame("Button", nil, c)
    c.hit:SetAllPoints(c)
    c.hit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    c.hit.band = c.hit:CreateTexture(nil, "HIGHLIGHT")
    c.hit.band:SetAllPoints(c.hit)
    c.hit.band:SetColorTexture(S.colour.gold[1], S.colour.gold[2], S.colour.gold[3], 0.07)
    c.hit:SetScript("OnClick", function(self, button)
        if self.eventId then
            T.select(self.eventId, true)
            if button == "RightButton" and self.manage then
                T.eventMenu(self)
            end
        end
    end)
    c.hit:SetScript("OnEnter", function(self)
        if self.tooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            self.tooltip(GameTooltip)
            GameTooltip:Show()
        end
    end)
    c.hit:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    return c
end

local function buildForm(root, w)
    local f = S.card(root, TEXT.newTitle)
    w.form = f
    local b = f.body

    f.titleLabel = label(b, L["Title"])
    f.titleBox = S.editBox(b, 200, BOX_H, TEXT.titlePlace)
    f.titleBox:SetMaxLetters(TITLE_MAX)
    trackFocus(f.titleBox)
    f.titleBox:SetScript("OnTextChanged", function(self, userInput)
        if userInput and form then
            form.title = self:GetText() or ""
            form.status, form.tooFar = nil, false
        end
    end)
    f.suggest = S.button(b, ns.L["Pick"], 86, BOX_H)
    tip(f.suggest,ns.L["Pick the raid type. You can change the title freely afterwards."])
    f.suggest:SetScript("OnClick", function(self)
        local items = {}
        for _, raid in ipairs(ns.Raids.types) do
            local v=raid
            items[#items+1]={label=v.texture..L[v.name],onClick=function()
                if not form then return end
                letGo(f.titleBox)
                local stock=not form.title:find("%S")
                for _,old in ipairs(ns.Raids.types) do
                    if form.title==L[old.name] then stock=true end
                end
                if stock then
                    form.title=L[v.name]
                    f.titleBox:SetText(form.title)
                end
                form.raidType=v.code
                if form.mode=="new" then
                    letGo(f.sizeBox)
                    form.size=v.size
                end
                edited()
            end}
        end
        UI.actionMenu(self,ns.L["Raid type"],items)
    end)

    f.dayLabel = label(b, L["Date"])
    f.day = stepper(b, DAY_W, "<", ">", function(delta)
        if form then
            form.at = ns.Time.addDays(form.at, delta)
            edited()
        end
    end)

    f.timeLabel = label(b, L["Time"])
    f.hour = stepper(b, HOUR_W, "-", "+", function(delta)
        if form then
            local t = ns.Time.realm(form.at)
            form.at = ns.Time.atClock(form.at, (t.hour + delta) % 24, t.min)
            edited()
        end
    end)
    f.minute = stepper(b, MINUTE_W, "-", "+", function(delta)
        if form then
            local t = ns.Time.realm(form.at)
            local m
            if delta > 0 then
                m = (math.floor(t.min / 5) * 5 + 5) % 60
            else
                m = (math.ceil(t.min / 5) * 5 - 5) % 60
            end
            form.at = ns.Time.atClock(form.at, t.hour, m)
            edited()
        end
    end)

    f.lengthLabel = label(b, L["Length"])
    f.length = stepper(b, LENGTH_W, "-", "+", function(delta)
        if form then
            local d = form.dur
            if delta > 0 then
                d = math.floor(d / DUR_STEP) * DUR_STEP + DUR_STEP
            else
                d = math.ceil(d / DUR_STEP) * DUR_STEP - DUR_STEP
            end
            form.dur = math.max(MIN_DUR, math.min(MAX_DUR, d))
            edited()
        end
    end)

    f.sizeLabel = label(b, L["Size"])
    f.sizes = {}
    for i, n in ipairs(SIZES) do
        local s = S.button(b, ("%d"):format(n), SIZE_W, BOX_H)
        s.size = n
        s:SetScript("OnClick", function(self)
            if form then
                letGo(f.sizeBox)
                form.size = self.size
                edited()
            end
        end)
        f.sizes[i] = s
    end
    f.sizeBox = S.editBox(b, 32, BOX_H)
    f.sizeBox:SetNumeric(true)
    f.sizeBox:SetMaxLetters(2)
    f.sizeBox:SetJustifyH("CENTER")
    trackFocus(f.sizeBox)
    f.sizeBox:SetScript("OnTextChanged", function(self, userInput)
        local n = tonumber(self:GetText())
        if userInput and form and n and n >= 1 and n <= MAX_SIZE and n == math.floor(n) then
            form.size = n
            form.status, form.tooFar = nil, false
        end
    end)

    f.teamLabel = label(b, L["Team"])
    f.team = S.button(b, "", TEAM_W, BOX_H)
    caret(f.team)
    f.team.label:SetWidth(TEAM_W - 30)
    f.team.label:SetWordWrap(false)
    tip(f.team, function(self)
        return self.hidden and TEXT.hiddenTip or L["The raid team: its members who haven't signed up are listed."]
    end)
    f.team:SetScript("OnClick", function(self)
        local items = { { label = TEXT.noTeam, onClick = function()
            if form then
                form.team = nil
                edited()
            end
        end } }
        for _, g in ipairs(teams()) do
            local id, size = g.id, g.size
            items[#items + 1] = {
                label = g.name .. (g.visible and "" or dim(L[" (hidden)"])),
                onClick = function()
                    if form then
                        form.team = id
                        -- A team's raid is the team's size, until changed.
                        form.size = math.max(1, math.min(MAX_SIZE, size or form.size))
                        letGo(f.sizeBox)
                        edited()
                    end
                end,
            }
        end
        UI.actionMenu(self, L["Raid team"], items)
    end)

    f.weeksLabel = label(b, L["Repeat"])
    f.weeks = stepper(b, WEEKS_W, "-", "+", function(delta)
        if form then
            form.weeks = math.max(1, math.min(MAX_WEEKS, form.weeks + delta))
            edited()
        end
    end)
    tip(f.weeks.plus, L["Repeat weekly: this many raids, a week apart on the realm's clock."])

    f.noteLabel = label(b, L["Note"])
    f.noteBox = S.editBox(b, 200, BOX_H, TEXT.formNote)
    f.noteBox:SetMaxLetters(NOTE_MAX)
    trackFocus(f.noteBox)
    f.noteBox:SetScript("OnTextChanged", function(self, userInput)
        if userInput and form then
            form.note = self:GetText() or ""
            form.status, form.tooFar = nil, false
        end
    end)

    f.preview = S.text(b, "", false)
    f.preview:SetWordWrap(false)
    f.timeNote = S.text(b, "", true)
    f.timeNote:SetWordWrap(true)
    if f.timeNote.SetMaxLines then
        f.timeNote:SetMaxLines(2)
    end

    f.scopeLabel = label(b, L["Change"])
    f.scopeThis = S.button(b, TEXT.thisEvent, 100, BOX_H)
    f.scopeThis:SetScript("OnClick", function()
        if form then
            form.scope = "this"
            edited()
        end
    end)
    f.scopeLater = S.button(b, TEXT.laterToo, 110, BOX_H)
    f.scopeLater:SetScript("OnClick", function()
        if form then
            form.scope = "later"
            edited()
        end
    end)

    f.formStatus = S.text(b, "", false)
    f.formStatus:SetWordWrap(true)
    if f.formStatus.SetMaxLines then
        f.formStatus:SetMaxLines(2)
    end

    f.submit = S.button(b, TEXT.create, 80, BOX_H, "primary")
    f.submit:SetScript("OnClick", function()
        letGo(f.titleBox)
        letGo(f.noteBox)
        letGo(f.sizeBox)
        submitForm()
    end)
    f.close = S.button(b, TEXT.close, 70, BOX_H)
    f.close:SetScript("OnClick", function()
        closeForm()
        redraw()
    end)
    f.recreate = S.button(b, TEXT.recreate, 190, BOX_H, "danger")
    f.recreate.label:SetWordWrap(false)
    f.recreate:SetScript("OnClick", recreate)

    f:Hide()
end

-- Lua lexical-scope fix. The "Grupy..." callback below must
-- capture this local declaration, not look up an undefined global.
local makeTeamsFromConfirmed, createEmptyRaidGroups, createReserveGroup, repairRaidGroupSizes

local function raidGroupCapacity(ev)
    return math.max(1,math.min(MAX_SIZE,math.floor(tonumber(ev.size) or 10)))
end

local function build(pane)
    local w = {}
    widgets = w
    pane.widgets = w

    local root = CreateFrame("Frame", nil, pane)
    root:SetAllPoints(pane)
    w.root = root

    -- Left: Past raids, New event, the events (rows, or cards when wide),
    -- the note under them.
    w.past = S.checkbox(root, TEXT.past, function() return showPast end, function(v)
        showPast = v and true or false
        selectedId = nil
    end, function() redraw() end)

    w.newEvent = S.button(root, TEXT.newEvent, NEW_W, BOX_H, "primary")
    w.newEvent:SetScript("OnClick", function()
        openForm("new")
    end)
    tip(w.newEvent, L["Set up a raid event: when, how long, how many, which team."])

    w.events = withPills(UI.newList(root))
    w.events.timeW, w.events.pillW = 0, 0

    w.cards = CreateFrame("ScrollFrame", nil, root)
    w.cards.child = CreateFrame("Frame", nil, w.cards)
    w.cards.child:SetSize(1, 1)
    w.cards:SetScrollChild(w.cards.child)
    w.cards.offset = 0
    w.cards.bar = S.scrollBar(root, w.cards)
    w.cards:EnableMouseWheel(true)
    w.cards:SetScript("OnMouseWheel", function(self, delta)
        S.scrollTo(self, S.scrollOffset(self) - (tonumber(delta) or 0) * S.SCROLL_STEP)
    end)
    w.cards.pool = {}
    w.cards.empty = S.text(w.cards.child, "", true)
    w.cards.empty:SetPoint("TOPLEFT", w.cards.child, "TOPLEFT", 6, -6)
    w.cards:Hide()
    w.cards.bar:Hide()

    w.note = S.text(root, "", true)
    w.note:SetWordWrap(true)
    w.note:SetJustifyV("TOP")

    -- The whole pane is one line (not in a guild).
    w.paneMessage = S.text(root, "", true, "GameFontHighlight")
    w.paneMessage:SetJustifyH("CENTER")
    w.paneMessage:Hide()

    -- The right side when there is no event to show.
    w.message = S.text(root, "", true, "GameFontHighlight")
    w.message:SetJustifyH("CENTER")
    w.message:SetWordWrap(true)
    w.message:Hide()

    -- The event on the right: hidden as a unit.
    local v = CreateFrame("Frame", nil, root)
    v:SetAllPoints(root)
    w.view = v

    v.title = S.heading(v, "", 14)
    v.title:SetJustifyH("LEFT")
    v.title:SetWordWrap(false)
    v.state = S.pill(v, "", "text")
    v.state:SetPoint("LEFT", v.title, "RIGHT", GAP, 0)
    v.details = S.text(v, "", true)
    v.details:SetWordWrap(false)
    v.hover = CreateFrame("Frame", nil, v)
    v.hover:EnableMouse(true)
    v.hover:SetScript("OnEnter", function(self)
        if self.ev then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            eventTooltip(self.ev)(GameTooltip)
            local d = S.colour.dim
            GameTooltip:AddLine(L[ns.Time.isRealm() and ns.Time.NOTE or ns.Time.LOCAL_NOTE], d[1], d[2], d[3], true)
            GameTooltip:Show()
        end
    end)
    v.hover:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    v.eventMenu = S.button(v, TEXT.event, 64, BOX_H)
    caret(v.eventMenu)
    v.eventMenu:SetScript("OnClick", function(self)
        T.eventMenu(self)
    end)
    v.invite = S.button(v, "", 112, BOX_H)
    v.invite:SetScript("OnClick", function()
        local ev = selectedId and ns.Raids.event(selectedId)
        if ev then
            invite(ev)
        end
    end)
    v.modeSignup = S.button(v, "Zapisy", 120, 30)
    v.modeSignup:SetScript("OnClick", function()
        raidSubview = "signup"
        redraw()
    end)
    v.modeManage = S.button(v, "Zarzadzanie", 145, 30)
    v.modeManage:SetScript("OnClick", function()
        raidSubview = "manage"
        redraw()
    end)
    tip(v.modeManage, "Widok dla Rady / Opiekuna: szybkie rozdzielanie zapisanych do grup i rezerwy.")
    v.history = S.button(v, "Historia zmian (10)", 150, 30)
    v.history:SetScript("OnClick", function(self)
        if not selectedId then return end
        local entries = {}
        for _, entry in ipairs(ns.EventGroups.moveHistory(selectedId)) do
            local stamp = date("%d.%m %H:%M:%S", entry.at)
            local detail = short(entry.player) .. ": " .. entry.from .. " -> " .. entry.to
            entries[#entries+1] = { label = detail, disabled = true,
                tip = stamp .. "\n" .. detail .. "\nPrzeniosl: " .. short(entry.by) .. (entry.partial and "\nZmiana czesciowa." or "") }
        end
        if #entries == 0 then entries[1] = { label = "Brak zapisanych zmian", disabled = true } end
        UI.actionMenu(self, "Ostatnie 10 zmian (lokalne)", entries)
    end)
    tip(v.history, "Ostatnie 10 zmian przydzialow w tym rajdzie na tym koncie. Najedz na wpis, aby zobaczyc skad, dokad i kto przeniosl postac.")
    tip(v.invite, function(self)
        local plan = self.plan
        if not plan then
            return nil
        end
        local lines = { "Zaprasza tylko uczestnikow przypisanych do aktywnych grup. Bez rezerwy." }
        local function names(list)
            local out = {}
            for i = 1, math.min(#list, 8) do
                out[i] = short(list[i])
            end
            if #list > 8 then
                out[#out + 1] = L["%d more"]:format(#list - 8)
            end
            return table.concat(out, ", ")
        end
        -- What the click would do: nobody is invited until then.
        if #plan.invite > 0 then
            lines[#lines + 1] = L["Will invite: %s"]:format(names(plan.invite))
        end
        if #plan.already > 0 then
            lines[#lines + 1] = L["Already with you: %s"]:format(names(plan.already))
        end
        if #plan.offline > 0 then
            lines[#lines + 1] = L["Not online: %s"]:format(names(plan.offline))
        end
        return table.concat(lines, "\n")
    end)

    v.withdraw = S.button(v, "Wypisz sie", 118, 25, "danger")
    tip(v.withdraw, "Wycofaj swoj zapis na ten rajd. Mozesz zapisac sie ponownie.")
    v.withdraw:SetScript("OnClick", function()
        local id = selectedId
        local ev = id and ns.Raids.event(id)
        if not ev then return end
        UI.confirm("Wypisac sie z rajdu " .. ev.title .. "?", function()
            local ok, why = ns.Raids.withdraw(id)
            if ok then drafts[id] = nil end
            setStatus(ok and "Wypisano z rajdu." or why, ok, id)
            redraw()
        end)
    end)
    -- The signup bar.
    v.gsHint=label(v,"")
    v.choices = {}
    for _, key in ipairs(STATUS_ORDER) do
        local st = STATUS[key]
        local c = choicePill(v, st.label, st.colour, st.tip)
        c.status = key
        if key == "y" then c:SetWidth(124) elseif key == "n" then c:SetWidth(158) end
        c.label:SetFontObject(GameFontNormal)
        c:SetScript("OnClick", function(self)
            local d = barDraft()
            if d then
                d.status, d.dirty = self.status, true
                setStatus(nil)
                redraw()
            end
        end)
        v.choices[key] = c
    end
    v.roleLabel = label(v, TEXT.role)
    v.roles = {}
    for _, role in ipairs(S.roleOrder) do
        local r = S.button(v, "", ROLE_W, CHOICE_H)
        r.role = role
        r.icon = r:CreateTexture(nil, "OVERLAY")
        r.icon:SetSize(25, 25)
        r.icon:SetPoint("CENTER", r, "CENTER", 0, 0)
        applyRoleTexture(r.icon, role)
        r.label:SetText("")
        tip(r, S.roleLabel[role])
        r:SetScript("OnClick", function(self)
            local d = barDraft()
            if d then
                -- The role picked again: none.
                d.role = d.role ~= self.role and self.role or nil
                if d.gsSpec and ns.GearProfiles.role(d.gsSpec)~=d.role then d.gsSpec=nil end
                d.dirty = true
                setStatus(nil)
                redraw()
            end
        end)
        v.roles[role] = r
    end
    v.offLabel = label(v, TEXT.offRole)
    v.offRoles = {}
    for _, role in ipairs(S.roleOrder) do
        local r = S.button(v, "", ROLE_W, CHOICE_H)
        r.role = role
        r.icon = r:CreateTexture(nil, "OVERLAY")
        r.icon:SetSize(25, 25)
        r.icon:SetPoint("CENTER", r, "CENTER", 0, 0)
        applyRoleTexture(r.icon, role)
        r.label:SetText("")
        tip(r, "Offspec: " .. S.roleLabel[role])
        r:SetScript("OnClick", function(self)
            local d = barDraft()
            if d then
                d.offRole = d.offRole ~= self.role and self.role or nil
                d.dirty = true
                setStatus(nil)
                redraw()
            end
        end)
        v.offRoles[role] = r
    end

    v.bring = S.button(v, "", BRING_W, BOX_H)
    v.bring:Hide()
    v.bringLabel = label(v, ns.L["Specialization"])
    v.bringButtons = {}
    v.bringScroll = CreateFrame("ScrollFrame", nil, v)
    v.bringChild = CreateFrame("Frame", nil, v.bringScroll)
    v.bringChild:SetSize(1,1)
    v.bringScroll:SetScrollChild(v.bringChild)
    v.bringScroll.child = v.bringChild
    v.bringScroll.offset = 0
    v.bringBar = S.scrollBar(v, v.bringScroll)
    v.bringScroll:EnableMouseWheel(true)
    v.bringScroll:SetScript("OnMouseWheel", function(self, delta)
        S.scrollTo(self, S.scrollOffset(self)-delta*(BOX_H+4))
    end)

    v.note = S.editBox(v, 120, BOX_H, TEXT.notePlace)
    v.note:SetMaxLetters(SIGNUP_NOTE)
    trackFocus(v.note)
    v.note:SetScript("OnTextChanged", function(self, userInput)
        if not userInput then
            return
        end
        -- The draft of the event the box shows (drawEvent binds it).
        local d = barDraft(self.eventId)
        if d then
            d.note, d.dirty = self:GetText() or "", true
            -- Save at once, not at the next refresh: a note alone is a
            -- change to save.
            v.save:SetEnabled(v.writable == true and d.status ~= nil and d.role ~= nil and d.gsSpec~=nil)
        end
    end)

    v.save = S.button(v, TEXT.save, SAVE_W, BOX_H, "primary")
    tip(v.save,ns.L["Recalculate GS and sign up the logged-in character. Put on your raid gear."])
    v.save:SetScript("OnClick", function()
        letGo(v.note)
        local ev = selectedId and ns.Raids.event(selectedId)
        if ev then
            saveSignup(ev)
        end
    end)
    -- Enter in the note: Save, when there is something to save (for the
    -- event the box shows: the one on the right).
    v.note:SetScript("OnEnterPressed", function(self)
        letGo(self)
        if v.save:IsEnabled() and self.eventId == selectedId then
            v.save:Click()
        end
    end)

    -- The columns.
    v.signedTitle = columnTitle(v, TEXT.signedUp)
    v.signedCount = S.text(v, "", true)
    v.signedCount:SetTextColor(unpack(S.colour.gold))
    v.signedCount:SetPoint("LEFT", v.signedTitle, "RIGHT", GAP, 0)
    v.signed = UI.newList(v)
    v.signed:SetColumns({ S.ROLE_COLUMN, { fill = true } })
    v.signed.drag = rowPayload

    local cantW = pillWidth(TEXT.cantCome) + CELL_GAP
    v.confTitle = columnTitle(v, TEXT.confirmed)
    v.confTitle:SetWidth(195)
    v.confPill = S.pill(v, "", "gold")
    v.confPill:SetPoint("LEFT", v.confTitle, "RIGHT", GAP, 0)
    v.groupSelect = S.button(v, "Zmien grupe", 105, 21)
    v.groupSelect:SetScript("OnClick", function(self)
        local ev = selectedId and ns.Raids.event(selectedId)
        if not ev then return end
        local entries = { { label = "Wszystkie grupy", onClick = function()
            selectedGroupByEvent[ev.id] = "all"
            redraw()
        end } }
        local roster = ns.EventGroups.roster(ev)
        local known = roster.groups
        for _, g in ipairs(known) do
            local gid, label = g.id, g.label
            entries[#entries + 1] = { label = label .. " (" .. tostring(#roster.rows[g.id]) .. "/" .. tostring(g.size) .. ")",
                onClick = function() selectedGroupByEvent[ev.id] = gid; redraw() end }
        end
        if #known > 0 then
            entries[#entries+1] = {label="Bez przydzialu", onClick=function()
                selectedGroupByEvent[ev.id] = "unassigned"; redraw()
            end}
        end
        UI.actionMenu(self, "Potwierdzeni - wybierz grupe", entries)
    end)
    v.reserveRemaining = S.button(v,"Przenies reszte na rezerwe",190,21)
    v.reserveRemaining:SetScript("OnClick",function()
        local id=selectedId
        if not id then return end
        UI.confirm("Przeniesc wszystkie pozostale zapisy na rezerwe? Sklad aktywnych grup nie zmieni sie.",function()
            local ok,why=ns.Raids.reserveRemaining(id)
            setStatus(why,ok,id); redraw()
        end)
    end)
    tip(v.reserveRemaining,"Przenosi nieprzypisanych graczy jednym zapisem. Nie zaprasza rezerwowych.")
    v.clearReserve=S.button(v,"Wyczysc rezerwe",120,21)
    v.clearReserve:SetScript("OnClick",function()
        local id=selectedId
        if not id then return end
        UI.confirm("Przywrocic wszystkich rezerwowych do zapisanych? Aktywny sklad nie zmieni sie.",function()
            local ok,why=ns.Raids.clearReserve(id)
            setStatus(why,ok,id); redraw()
        end)
    end)
    tip(v.clearReserve,"Usuwa przydzial rezerwowy, zachowuje pierwotne zgloszenie i Main/Off spec.")
    v.makeGroups = S.button(v,"Uklad grup",86,21)
    v.makeGroups:SetScript("OnClick",function(self)
        local ev=selectedId and ns.Raids.event(selectedId)
        if not ev then return end
        local entries={}
        local existing = raidGroupsFor(ev)
        local remain = 0
        for slot=1,10 do if not ns.Config.groupView(slot) then remain=remain+1 end end
        entries[#entries+1] = {label="Dodaj 1 pusta grupe", disabled=remain<1,
            onClick=function()
                local ok,why=createEmptyRaidGroups(ev,1)
                setStatus(why,ok); redraw()
            end}
        for n=2,10 do
            local number=n
            entries[#entries+1]={label="Dodaj "..n.." puste grupy",disabled=remain<n,
                onClick=function()
                    UI.confirm("Dodac "..number.." pustych grup dla "..ev.title.."? Zadne zapisy nie beda przenoszone.",function()
                        local ok,why=createEmptyRaidGroups(ev,number)
                        setStatus(why,ok); redraw()
                    end)
                end}
        end
        local hasReserve, wrongSize=false,false
        local capacity=raidGroupCapacity(ev)
        for _,g in ipairs(existing) do
            if g.reserve then hasReserve=true
            elseif g.size~=capacity then wrongSize=true end
        end
        if wrongSize then
            entries[#entries+1]={label="Dostosuj rozmiary grup do rajdu ("..capacity..")",
                onClick=function()
                    UI.confirm("Ustawic limit "..capacity.." osob dla kazdej aktywnej grupy? Sklady i rezerwa zostana zachowane.",function()
                        local ok,why=repairRaidGroupSizes(ns.Raids.event(ev.id))
                        setStatus(why,ok,ev.id); redraw()
                    end)
                end}
        end
        entries[#entries+1]={label="Utworz rezerwe (nie raiduje)",disabled=hasReserve or remain<1,
            onClick=function()
                local ok,why=createReserveGroup(ev)
                setStatus(why,ok); redraw()
            end}
        if #existing==0 and #ev.lineup.c>0 then
            entries[#entries+1]={label="Przenies stary sklad do grupy",disabled=remain<1,
                onClick=function()
                    local ok,why=makeTeamsFromConfirmed(ev,1)
                    setStatus(why,ok); redraw()
                end}
        end
        for _, group in ipairs(raidGroupsFor(ev)) do
            local id, name = group.id, group.label
            entries[#entries+1] = { label="Usun " .. name .. "...", onClick=function()
                UI.confirm("Usunac " .. name .. "? Zapisy i potwierdzenia graczy zostana zachowane.", function()
                    local ok, reason = removeRaidGroup(id)
                    if selectedGroupByEvent[ev.id] == id then selectedGroupByEvent[ev.id] = "all" end
                    setStatus(reason,ok)
                    redraw()
                end)
            end }
        end
        local linked={}
        for _,other in ipairs(ns.Raids.events({all=true})) do
            for _,group in ipairs(ns.EventGroups.forEvent(other)) do linked[group.id]=true end
        end
        for slot=1,10 do
            local g=ns.Config.groupView(slot)
            if g and not linked[slot] and not ns.EventGroups.parseName(g.name) then
                local gid,label=slot,ns.EventGroups.displayName(g.name)
                entries[#entries+1]={label="Polacz istniejaca: "..label,onClick=function()
                    UI.confirm("Powiazac grupe "..label.." z rajdem "..ev.title.."? Zachowa wszystkich czlonkow.",function()
                        local ok,why=ns.EventGroups.relink(ns.Raids.event(ev.id),gid)
                        setStatus(why or (ok and "Powiazano grupe." or "Nie powiazano grupy."),ok,ev.id); redraw()
                    end)
                end}
            end
        end
        entries[#entries+1]={label="Zarzadzaj recznie w Planerze",onClick=function() UI.showTab("builder") end}
        UI.actionMenu(self,"Grupy rajdowe: dodaj / usun / edytuj",entries)
    end)
    v.confirmed = withPills(UI.newList(v))
    v.confirmed:SetColumns({ S.ROLE_COLUMN, { fill = true }, { width = cantW } })
    v.confirmed.drag = rowPayload

    v.benchTitle = columnTitle(v, TEXT.bench)
    v.benchPill = S.pill(v, "", "gold")
    v.benchPill:SetPoint("LEFT", v.benchTitle, "RIGHT", GAP, 0)
    v.bench = withPills(UI.newList(v))
    v.bench:SetColumns({ S.ROLE_COLUMN, { fill = true }, { width = cantW } })
    v.bench.drag = rowPayload

    v.groupsScroll = CreateFrame("ScrollFrame", nil, v)
    v.groupsChild = CreateFrame("Frame", nil, v.groupsScroll)
    v.groupsChild:SetSize(1, 1)
    v.groupsScroll:SetScrollChild(v.groupsChild)
    v.groupsScroll.child = v.groupsChild
    v.groupsScroll.offset = 0
    v.groupsBar = S.scrollBar(v, v.groupsScroll)
    v.groupsBar:SetWidth(14)
    v.groupsBar.thumb:SetWidth(14)
    v.groupsBar:SetFrameLevel(v.groupsScroll:GetFrameLevel() + 5)
    v.groupsBar.track:SetColorTexture(0.35, 0.28, 0.12, 0.5)
    v.groupsScroll:EnableMouseWheel(true)
    v.groupsScroll:SetScript("OnMouseWheel", function(self, delta)
        S.scrollTo(self, S.scrollOffset(self) - (tonumber(delta) or 0) * S.SCROLL_STEP)
    end)
    v.groupsScroll:SetScript("OnShow", function(self)
        if self.flatBar then self.flatBar:Sync() end
    end)
    v.groupsScroll:SetScript("OnVerticalScroll", function() end)
    v.groupsChild:EnableMouseWheel(true)
    v.groupsChild:SetScript("OnMouseWheel", function(_, delta)
        S.scrollTo(v.groupsScroll, S.scrollOffset(v.groupsScroll) - (tonumber(delta) or 0) * S.SCROLL_STEP)
    end)
    v.groupBoxes = {}
    v.groupsNote = S.text(v, "", true)
    v.groupsNote:SetWordWrap(true)

    dropTarget(v.signed.frame, "-")
    dropTarget(v.confirmed.frame, "c")
    dropTarget(v.bench.frame, "b")

    -- What the last action said (or why nothing can be done), and its
    -- whole text on hover when it is cut.
    w.status = S.text(root, "", true)
    w.status:SetWordWrap(false)
    w.statusHover = CreateFrame("Frame", nil, root)
    w.statusHover:SetAllPoints(w.status)
    w.statusHover:EnableMouse(true)
    w.statusHover:SetScript("OnEnter", function(self)
        local text = w.status:GetText()
        if text and text ~= "" then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(text, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    w.statusHover:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    buildForm(root, w)

    -- Widths the layout needs, measured once.
    w.measured = { choiceW = {}, roleLabelW = textWidth(TEXT.role), eventW = textWidth(TEXT.event, "GameFontNormalSmall") + 32,
        inviteW = textWidth(L["Invite %d online"]:format(40), "GameFontNormalSmall") + 16 }
    for key, c in pairs(v.choices) do
        w.measured.choiceW[key] = c:GetWidth()
    end

    -- The pane resized: everything placed again.
    root:SetScript("OnSizeChanged", function()
        if w.lastOpts then
            T.apply(pane, w.lastOpts)
        end
    end)
end

-- ---------------------------------------------------------------------
-- Placing
-- ---------------------------------------------------------------------

--- The pane's size, or the window's smallest pane's while unknown.
local function paneSize(pane)
    local W, H = tonumber(pane:GetWidth()) or 0, tonumber(pane:GetHeight()) or 0
    if W < 1 or H < 1 then
        return 606, 410
    end

    return math.floor(W + 0.5), math.floor(H + 0.5)
end

--- Everything placed where T.layout says for this pane now (opts as it
--- takes them), again only when the pane's size or the shape changed.
--- pane.layout is what was placed.
function T.apply(pane, opts)
    local w = pane.widgets
    local W, H = paneSize(pane)
    local key = ("%d:%d:%s:%s:%d"):format(W, H, opts.manage and "m" or "-", raidSubview or "signup", opts.noteLines or 0)
    w.lastOpts = opts
    if w.placedKey == key then
        return pane.layout
    end
    w.placedKey = key

    local m = w.measured
    local L = T.layout(W, H, {
        manage = opts.manage, noteLines = opts.noteLines, choiceW = m.choiceW, roleLabelW = m.roleLabelW,
        eventW = m.eventW, inviteW = m.inviteW,
    })
    pane.layout = L
    local root, v = w.root, w.view

    place(w.past, L.past, root)
    place(w.newEvent, L.newEvent, root)
    place(w.events.frame, L.events, root)
    -- The cards: a scroll frame on the list's place, its bar on the right.
    local e = L.events
    w.cards:ClearAllPoints()
    w.cards:SetPoint("TOPLEFT", root, "TOPLEFT", e.x, -e.y)
    w.cards:SetSize(e.w - S.SCROLL_BAR_W - 4, e.h)
    w.cards.child:SetWidth(e.w - S.SCROLL_BAR_W - 4)
    w.cards.bar:ClearAllPoints()
    w.cards.bar:SetPoint("TOPRIGHT", root, "TOPLEFT", e.x + e.w, -e.y)
    w.cards.bar:SetHeight(e.h)
    place(w.note, L.note, root)
    place(w.paneMessage, L.paneMessage, root)
    place(w.message, L.message, root)

    v.title:ClearAllPoints()
    v.title:SetPoint("TOPLEFT", root, "TOPLEFT", L.title.x, -L.title.y)
    v.title:SetHeight(L.title.h)
    place(v.details, L.details, root)
    place(v.hover, L.hover, root)
    if L.eventMenu then
        place(v.eventMenu, L.eventMenu, root)
        place(v.invite, L.invite, root)
    end
    local mode = (opts.manage and raidSubview == "manage") and "manage" or "signup"

    v.modeSignup:ClearAllPoints()
    v.modeSignup:SetPoint("TOPLEFT", root, "TOPLEFT", L.x0, -(L.details.y + LINE_H + 5))
    v.modeManage:ClearAllPoints()
    v.modeManage:SetPoint("LEFT", v.modeSignup, "RIGHT", 4, 0)
    v.modeSignup:SetShown(opts.manage)
    v.modeManage:SetShown(opts.manage)
    v.withdraw:ClearAllPoints()
    v.withdraw:SetPoint("TOPRIGHT", root, "TOPLEFT", L.x0 + L.rw, -(L.details.y + LINE_H + 5))
    v.withdraw:SetShown(mode == "signup")
    v.history:ClearAllPoints()
    v.history:SetPoint("TOPRIGHT", root, "TOPLEFT", L.x0 + L.rw, -(L.details.y + LINE_H + 5))
    v.history:SetShown(mode == "manage")
    S.setSelected(v.modeSignup, mode == "signup")
    S.setSelected(v.modeManage, mode == "manage")

    local extraH = L.bench.h + TITLE_H + GAP
    if mode == "signup" then
        for key, c in pairs(v.choices) do c:Show(); place(c, L.choices[key], root) end
        v.gsHint:Show(); place(v.gsHint,L.gsHint,root)
        v.roleLabel:Show(); place(v.roleLabel, L.roleLabel, root)
        for role, r in pairs(v.roles) do r:Show(); place(r, L.roles[role], root) end
        v.offLabel:Show(); place(v.offLabel, L.offLabel, root)
        for role, r in pairs(v.offRoles) do r:Show(); place(r, L.offRoles[role], root) end
        v.bring:Hide()
        v.bringLabel:Show(); place(v.bringLabel, L.bringLabel, root)
        place(v.bringScroll, {x=L.bringButtons.x,y=L.bringButtons.y,w=L.bringButtons.w-16,h=L.bringButtons.h}, root)
        v.bringScroll:Show()
        v.bringBar:ClearAllPoints()
        v.bringBar:SetPoint("TOPRIGHT", root, "TOPLEFT", L.bringButtons.x+L.bringButtons.w, -L.bringButtons.y)
        v.bringBar:SetHeight(L.bringButtons.h)
        v.note:Show(); place(v.note, L.noteBox, root)
        v.save:Show(); place(v.save, L.save, root)

        local gained=math.min(LEFT_MAX,math.max(LEFT_MIN,math.floor(W*.28)))-L.leftW
        local signedW = math.floor((L.rw - LIST_GAP - gained) * 0.50) + gained
        local confW = L.rw - LIST_GAP - signedW
        local signedX = L.x0
        local confX = L.x0 + signedW + LIST_GAP
        local titleY = L.signedTitle.y
        local listY = L.signed.y
        local listH = L.signed.h

        v.signedTitle:ClearAllPoints()
        v.signedTitle:SetPoint("TOPLEFT", root, "TOPLEFT", signedX, -titleY)
        v.confTitle:Show()
        v.confTitle:ClearAllPoints()
        v.confTitle:SetPoint("TOPLEFT", root, "TOPLEFT", confX, -titleY)
        v.confTitle:SetWidth(math.max(1, confW - 76))
        v.confPill:ClearAllPoints()
        v.confPill:SetPoint("TOPRIGHT", root, "TOPLEFT", confX + confW - 2, -titleY)
        place(v.signed.frame, { x = signedX, y = listY, w = signedW, h = listH }, root)
        v.confirmed.frame:Hide(); v.bench.frame:Hide(); v.benchTitle:Hide(); v.benchPill:Hide(); v.groupSelect:Hide(); v.makeGroups:Hide()
        v.groupsNote:Hide(); v.reserveRemaining:Hide(); v.clearReserve:Hide()
        v.groupsScroll:Show(); v.groupsBar:Show(); v.confPill:Show()
        v.groupsScroll:ClearAllPoints()
        v.groupsScroll:SetPoint("TOPLEFT", root, "TOPLEFT", confX, -(listY))
        v.groupsScroll:SetSize(math.max(1, confW - 20), L.confirmed.h + extraH)
        v.groupsBar:ClearAllPoints()
        v.groupsBar:SetPoint("TOPRIGHT", root, "TOPLEFT", confX + confW, -(listY))
        v.groupsBar:SetHeight(L.confirmed.h + extraH)
    else
        v.gsHint:Hide()
        for _, c in pairs(v.choices) do c:Hide() end
        v.roleLabel:Hide(); for _, r in pairs(v.roles) do r:Hide() end
        v.offLabel:Hide(); for _, r in pairs(v.offRoles) do r:Hide() end
        v.bring:Hide(); v.bringLabel:Hide(); v.bringScroll:Hide(); v.bringBar:Hide(); for _, b in ipairs(v.bringButtons or {}) do b:Hide() end; v.note:Hide(); v.save:Hide();
        v.confTitle:Hide(); v.groupSelect:Hide(); v.benchTitle:Hide(); v.bench.frame:Hide(); v.confirmed.frame:Hide(); v.confPill:Hide(); v.benchPill:Hide()

        local bodyTop = L.details.y + LINE_H + GAP + 44
        local titleY = bodyTop
        local gained=math.min(LEFT_MAX,math.max(LEFT_MIN,math.floor(W*.28)))-L.leftW
        local signedW = math.floor((L.rw - LIST_GAP - gained) * 0.54) + gained
        local manageW = L.rw - LIST_GAP - signedW
        local manageX = L.x0 + signedW + LIST_GAP
        -- Reserve actions occupy their own line, independent of the number of signups.
        local headingH = math.max(TITLE_H, v.signedTitle:GetStringHeight(), v.signedCount:GetStringHeight())
        local actionsY = titleY + math.ceil(headingH) + 6
        local actionsH = math.max(22, math.ceil(math.max(v.clearReserve.label:GetStringHeight(), v.reserveRemaining.label:GetStringHeight())) + 8)
        local actionsGap = 6
        local clearW = math.floor((signedW - actionsGap) * 0.38)
        local signedY = actionsY + actionsH + 5
        local signedRect = { x = L.x0, y = signedY, w = signedW, h = math.max(1, H - signedY - LINE_H) }
        v.signedTitle:ClearAllPoints()
        v.signedTitle:SetPoint("TOPLEFT", root, "TOPLEFT", L.x0, -titleY)
        place(v.signed.frame, signedRect, root)
        v.reserveRemaining:ClearAllPoints()
        v.reserveRemaining:SetSize(signedW - clearW - actionsGap, actionsH)
        v.reserveRemaining:SetPoint("TOPRIGHT", root, "TOPLEFT", L.x0 + signedW, -actionsY)
        v.reserveRemaining:Show()
        v.clearReserve:ClearAllPoints()
        v.clearReserve:SetSize(clearW, actionsH)
        v.clearReserve:SetPoint("TOPLEFT", root, "TOPLEFT", L.x0, -actionsY)
        v.clearReserve:Show()

        v.makeGroups:Show()
        v.makeGroups:ClearAllPoints()
        v.makeGroups:SetPoint("TOPRIGHT", root, "TOPLEFT", L.x0 + L.rw, -titleY + 2)
        v.groupsNote:Show()
        v.groupsNote:ClearAllPoints()
        v.groupsNote:SetPoint("TOPLEFT", root, "TOPLEFT", manageX, -titleY + 2)
        v.groupsNote:SetPoint("RIGHT", v.makeGroups, "LEFT", -6, 0)
        v.groupsNote:SetHeight(LINE_H * 2)
        v.groupsScroll:Show(); v.groupsBar:Show()
        v.groupsScroll:ClearAllPoints()
        v.groupsScroll:SetPoint("TOPLEFT", root, "TOPLEFT", manageX, -(titleY + TITLE_H + 4))
        v.groupsScroll:SetSize(math.max(1, manageW - 20), H - (titleY + TITLE_H + 4) - LINE_H)
        v.groupsBar:ClearAllPoints()
        v.groupsBar:SetPoint("TOPRIGHT", root, "TOPLEFT", manageX + manageW, -(titleY + TITLE_H + 4))
        v.groupsBar:SetHeight(H - (titleY + TITLE_H + 4) - LINE_H)
    end

    place(w.status, L.status, root)

    -- The form's card, and its fields in its body.
    local f = w.form
    place(f, L.form, root)
    local bw, bh = L.form.w - 16, L.form.h - 26 - 8
    local FL = T.formLayout(bw, bh)
    pane.formLayout = FL
    local b = f.body
    for _, k in ipairs({ "titleLabel", "dayLabel", "timeLabel", "lengthLabel", "sizeLabel", "teamLabel", "weeksLabel",
        "noteLabel", "scopeLabel" }) do
        place(f[k], FL[k], b)
    end
    place(f.titleBox, FL.titleBox, b)
    place(f.suggest, FL.suggest, b)
    placeStepper(f.day, FL.day, b)
    placeStepper(f.hour, FL.hour, b)
    placeStepper(f.minute, FL.minute, b)
    placeStepper(f.length, FL.length, b)
    for i, s in ipairs(f.sizes) do
        place(s, FL.sizes[i], b)
    end
    place(f.sizeBox, FL.sizeBox, b)
    place(f.team, FL.team, b)
    placeStepper(f.weeks, FL.weeks, b)
    place(f.noteBox, FL.noteBox, b)
    place(f.preview, FL.preview, b)
    place(f.timeNote, FL.timeNote, b)
    place(f.scopeThis, FL.scopeThis, b)
    place(f.scopeLater, FL.scopeLater, b)
    place(f.formStatus, FL.formStatus, b)
    place(f.submit, FL.submit, b)
    place(f.close, FL.close, b)
    place(f.recreate, FL.recreate, b)

    return L
end

-- ---------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------

--- Columns for the event list's rows: as wide as the widest start and
--- pill on them (set again only when those change).
local function eventColumns(list, rows)
    local timeW, pillW = 0, textWidth("—") + CELL_GAP
    for _, r in ipairs(rows) do
        if r.eventId then
            timeW = math.max(timeW, textWidth(r.cells[1]))
            if r.pill then
                pillW = math.max(pillW, pillWidth(r.pill.text) + CELL_GAP)
            end
        end
    end
    timeW = timeW + CELL_GAP
    if list.timeW ~= timeW or list.pillW ~= pillW then
        list.timeW, list.pillW = timeW, pillW
        list:SetColumns({ { width = timeW }, { fill = true }, { width = pillW, justify = "RIGHT" } })
    end
end

--- Those confirmed who can come: a place whose newer signup says can't
--- come is an open one (the count pill, a card's counts).
local function confirmedCount(ev)
    local can = 0
    for _, p in ipairs(ev.lineup.c) do
        if not p.cant then
            can = can + 1
        end
    end

    return can
end

local function groupedCount(ev)
    return ns.EventGroups.roster(ev).active
end

-- Create real guild groups from an event, optionally leaving them empty.
-- Group assignments are shared with the Planner and the Guild Groups tab.
-- Both permissions are required, and the 10 slots are GLOBAL for the guild.
local function canManageEventGroups()
    local me=ns.me()
    return ns.Store.can(me,"build") and ns.Raids.canManageReserve()
end

local function eventGroupPrefix(ev)
    return ns.EventGroups.prefix(ev)
end

createEmptyRaidGroups = function(ev, wanted, withConfirmed)
    wanted=math.floor(tonumber(wanted) or 0)
    if not ev or wanted<1 or wanted>10 then return false,"Wybierz 1-10 grup." end
    if not canManageEventGroups() then
        return false,"Potrzebne prawa Lider rajdu i Ukladaj grupy rajdowe."
    end
    if not ns.Config.synced() then return false,"Trwa synchronizacja gildii." end

    local current=raidGroupsFor(ev)
    local existingNumbers={}
    for _,e in ipairs(current) do
        if not e.reserve then existingNumbers[e.number]=true end
    end
    local open={}
    for id=1,10 do
        if not ns.Config.groupView(id) then open[#open+1]=id end
    end
    if #open<wanted then
        return false,"Brak wolnych slotow: "..#open.." z 10. Inne wydarzenia tez korzystaja z tych miejsc."
    end
    local batches={}
    local prefix=eventGroupPrefix(ev)
    -- Each active group is an independent full-size raid team.
    local perGroup=raidGroupCapacity(ev)
    -- An event needs deterministic names even when it has zero players.
    for i=1,wanted do
        local number=1
        while existingNumbers[number] do number=number+1 end
        existingNumbers[number]=true
        local def={name=prefix..number,size=perGroup,visible=true,members={}}
        batches[#batches+1]={id=open[i],expected=false,def=def}
    end

    if withConfirmed then
        local confirmed, seen={},{}
        for _,e in ipairs(ev.lineup.c or {}) do
            local name=ns.Store.canonical(e.player)
            if not e.cant and name and ns.Store.member(name) and not seen[name] then
                seen[name]=true; confirmed[#confirmed+1]=name
            end
        end
        -- Never overflow the new group's capacity; leftover confirmed
        -- players remain unassigned, available in "Bez grupy".
        for i,name in ipairs(confirmed) do
            local place=(i-1)%wanted+1
            local members=batches[place].def.members
            local count=0
            for _ in pairs(members) do count=count+1 end
            if count<perGroup then members[name]=true end
        end
    end

    local okCount, why=0,nil
    ns.Config.setGroups(batches,function(_,ok,reason)
        if ok then okCount=okCount+1 else why=why or reason end
    end)
    if okCount ~= wanted then
        return false,"Zapisano "..okCount.."/"..wanted.." grup. "..tostring(why or "Zsynchronizuj dane i sprobuj ponownie.")
    end
    selectedGroupByEvent[ev.id]=batches[1].id
    return true,"Utworzono "..okCount..(withConfirmed and " grup z potwierdzonymi." or " pustych grup. Wybierz grupe i przypisz uczestnikow PPM.")
end

-- Explicit, one-off repair for groups created with the old divided limit.
-- Keep membership and leader metadata; do not resize reserve or other events.
repairRaidGroupSizes=function(ev)
    if not ev or ev.state=="ended" or ev.state=="cancelled" then
        return false,"Rajd nie istnieje lub jest zamkniety."
    end
    if not canManageEventGroups() or not ns.Config.synced() then
        return false,"Brak uprawnien albo trwa synchronizacja gildii."
    end
    local capacity=raidGroupCapacity(ev)
    local changes, skipped={},0
    for _,entry in ipairs(raidGroupsFor(ev)) do
        if not entry.reserve and entry.size~=capacity then
            local g=entry.group
            if entry.count>capacity then skipped=skipped+1
            else
                changes[#changes+1]={id=entry.id,expected={t=g.t,by=g.by},
                    def={name=g.name,size=capacity,visible=g.visible,members=g.members}}
            end
        end
    end
    local count, reason=0,nil
    if #changes>0 then
        ns.Config.setGroups(changes,function(_,ok,why)
            if ok then count=count+1 else reason=reason or why end
        end)
    end
    local message="Dostosowano "..count.." grup do limitu "..capacity.." osob."
    if skipped>0 then message=message.." Pominieto przepelnione grupy: "..skipped.."." end
    if count<#changes then message=message.." Nie zapisano wszystkich zmian: "..tostring(reason or "sprobuj ponownie") end
    return skipped==0 and count==#changes,message
end

makeTeamsFromConfirmed=function(ev,wanted)
    return createEmptyRaidGroups(ev,wanted,true)
end

createReserveGroup = function(ev)
    if not ev or not canManageEventGroups() or not ns.Config.synced() then
        return false,"Brak uprawnien albo trwa synchronizacja gildii."
    end
    for _,g in ipairs(raidGroupsFor(ev)) do
        if g.reserve then return false,"Rezerwa juz istnieje. Mozesz przypisac do niej graczy." end
    end
    local free
    for id=1,10 do if not ns.Config.groupView(id) then free=id; break end end
    if not free then return false,"Brak wolnego slotu (limit 10 grup lacznie)." end
    local members={}
    local n=0
    for _,entry in ipairs(ev.lineup.b or {}) do
        local who=ns.Store.canonical(entry.player)
        if who and ns.Store.member(who) and n<40 and not members[who] then
            members[who]=true; n=n+1
        end
    end
    local ok,why
    ns.Config.setGroup(free,{ name=ns.EventGroups.reserveName(ev), size=40,
        visible=true, members=members },function(yes,reason) ok=yes;why=reason end,false)
    return ok==true, ok and ("Utworzono rezerwe: "..n.." graczy. Rezerwa nie liczy sie jako raidujaca.")
        or (why or "Nie udalo sie zapisac rezerwy.")
end

-- The FIRST confirmation creates Group 1 automatically; only a manager
-- with both rights may publish Config groups. Further placements stay
-- manual (PPM on confirmed, choose a group), except when a selected
-- group explicitly identifies a destination.
ensureEventGroupForConfirmation=function(ev,player)
    if not ev or not ev.lineup or #(ev.lineup.c or {})==0 then return true end
    if not canManageEventGroups() then return true end
    if not ns.Config.synced() then return false,"Nie zsynchronizowano jeszcze grup rajdowych." end
    local groups=raidGroupsFor(ev)
    local activeGroups=0
    for _,g in ipairs(groups) do if not g.reserve then activeGroups=activeGroups+1 end end
    if activeGroups == 0 then
        -- A group appears in "Grupy rajdowe" as soon as anyone is
        -- confirmed, even if the event has only one player.
        return createEmptyRaidGroups(ev,1,true)
    end
    if player then
        local selected=selectedGroupByEvent[ev.id]
        for _,g in ipairs(groups) do
            if g.id==selected then
                return assignToRaidGroup(ev,player,selected)
            end
        end
    end
    return true
end

-- These groups share Config's single guild-wide store with the Builder.
-- An event group is named by its creation pattern; changing that prefix
-- in the Builder breaks the association, but NOT the stored membership.
raidGroupsFor = function(ev)
    return ns.EventGroups.forEvent(ev)
end

-- Only actual raid leaders with delegated Builder rights (or GM) can
-- change the shared roster, and Config authorises every change again.
assignToRaidGroup = function(ev, player, targetId)
    if not (ns.Store.can(ns.me(),"build") and ns.Raids.canManage()) then
        return false,"Brak uprawnien do ukladu grup rajdowych."
    end
    if not ns.Config.synced() then return false,"Trwa synchronizacja gildii." end
    local canonical = ns.Alts.playerOf(ns.Store.canonical(player))
    if not canonical then return false,"Nieznana postac." end
    local playerKey = ns.Realms.key(canonical)
    local choices = raidGroupsFor(ev)
    local target
    for _, entry in ipairs(choices) do if entry.id == targetId then target = entry end end
    if not target then return false,"Wybrana grupa juz nie istnieje." end
    local roster = ns.EventGroups.roster(ev, choices)
    local current = roster.assigned[playerKey]
    if current ~= target and #roster.rows[targetId] >= target.size then
        return false,"Grupa jest pelna. Zmien rozmiar w Planerze."
    end
    local changes = {}
    for _, entry in ipairs(choices) do
        local g = entry.group
        local copy, changed = {}, false
        local leader = ns.EventGroups.leaderOf(g)
        if entry == target then
            -- Config enforces the physical size too. Rebuild only the edited
            -- destination from the same unique, non-withdrawn rows as the UI.
            for _, row in ipairs(roster.rows[targetId]) do
                if ns.Realms.key(row.player) == playerKey then
                    if row.raidLeader then leader = canonical end
                else
                    copy[row.storedName] = true
                end
            end
            copy[canonical] = true
            changed = not (g.members and g.members[canonical])
            for name, yes in pairs(g.members or {}) do
                if yes and not copy[name] then changed = true; break end
            end
        else
            for name, yes in pairs(g.members or {}) do
                if yes then
                    if ns.Realms.key(ns.Alts.playerOf(ns.Store.canonical(name) or name)) == playerKey then
                        changed = true
                    else copy[name] = true end
                end
            end
        end
        if changed then changes[#changes+1] = {id=entry.id, expected={t=g.t, by=g.by},
            def={name=g.name,size=g.size,visible=g.visible,members=copy,raidLeader=leader or false}} end
    end
    if #changes == 0 then return true,"Gracz juz nalezy do wybranej grupy." end
    local refused, reason
    ns.Config.setGroups(changes,function(_,ok,why)
        if not ok then refused=true; reason=reason or why end
    end)
    if refused then return false,"Nie wszystkie zmiany zostaly przyjete: "..tostring(reason) end
    return true,"Przypisano "..ns.shortName(canonical).." do "..target.label.."."
end

removeRaidGroup = function(id)
    if not (ns.Store.can(ns.me(),"build") and ns.Raids.canManage()) then
        return false,"Brak uprawnien do usuwania grup."
    end
    local g=ns.Config.groupView(id)
    if not g then return false,"Grupa juz nie istnieje." end
    local accepted,reason
    ns.Config.setGroup(id,false,function(ok,why) accepted=ok; reason=why end,{t=g.t,by=g.by})
    if not accepted then return false,reason or "Nie mozna usunac grupy." end
    return true,"Grupa usunieta. Zapisy graczy nie zostaly zmienione."
end


removePlayerFromEventGroups = function(ev, player)
    if not (ns.Store.can(ns.me(),"build") and ns.Raids.canManage()) then
        return false,"Brak uprawnien do zmian grup rajdowych."
    end
    if not ns.Config.synced() then return false,"Trwa synchronizacja gildii." end
    local canonical = ns.Store.canonical(player)
    if not canonical then return false,"Nieznana postac." end
    local playerKey = ns.Realms.key(ns.Alts.playerOf(canonical))
    local choices = raidGroupsFor(ev)
    local changes = {}
    for _, entry in ipairs(choices) do
        local g = entry.group
        local copy, changed = {}, false
        for name, yes in pairs(g.members or {}) do
            if yes then
                if ns.Realms.key(ns.Alts.playerOf(name)) == playerKey then changed=true else copy[name]=true end
            end
        end
        if changed then
            changes[#changes+1] = {id=entry.id, expected={t=g.t,by=g.by},
                def={name=g.name,size=g.size,visible=g.visible,members=copy}}
        end
    end
    if #changes == 0 then return true,"Gracz nie byl przypisany do zadnej grupy." end
    local refused, reason
    ns.Config.setGroups(changes,function(_,ok,why)
        if not ok then refused=true; reason=reason or why end
    end)
    if refused then return false, reason or "Nie mozna zaktualizowac grup." end
    return true, "Usunieto przypisanie do grupy."
end

-- PPM and drag use the same route, including a capacity check before
-- touching the player's lineup. The audit reads the final effective state.
moveToRaidGroup = function(ev, player, targetId)
    return ns.EventGroups.trackMove(ev.id, player, function()
        if not canManageEventGroups() or not ns.Config.synced() then
            return false, "Brak uprawnien albo trwa synchronizacja gildii."
        end
        local fresh = ns.Raids.event(ev.id)
        local canonical = ns.Store.canonical(player)
        if not fresh or not canonical then return false, "Nieznana postac lub wydarzenie." end
        local roster = ns.EventGroups.roster(fresh)
        local target
        for _, entry in ipairs(roster.groups) do if entry.id == targetId then target = entry; break end end
        if not target then return false, "Wybrana grupa juz nie istnieje." end
        local key = ns.Realms.key(ns.Alts.playerOf(canonical))
        local current = roster.assigned[key]
        if (not current or current.id ~= targetId) and #roster.rows[targetId] >= target.size then
            return false, "Grupa jest pelna. Zmien rozmiar w Planerze."
        end
        -- Each active group is a separate raid. Only the destination's
        -- capacity matters; the event's size is not a combined limit.
        local ok, why = ns.Raids.setLane(ev.id, player, target.reserve and "b" or "c")
        if not ok then return false, why end
        return assignToRaidGroup(fresh, player, targetId)
    end)
end

local function eventGroupLists(ev, roster)
    roster = roster or ns.EventGroups.roster(ev)
    local reserve
    for _, g in ipairs(roster.groups) do if g.reserve then reserve=g end end
    return roster.groups, reserve, roster.rows, roster.waiting, roster.reserve
end

local function ensureGroupBox(pool, parent, idx)
    local box = pool[idx]
    if not box then
        box = newGroupBox(parent)
        pool[idx] = box
    end
    return box
end

local function drawOfficerGroups(v, ev, edit, roster, other)
    local groups, reserve, groupedRows, unassigned, bench = eventGroupLists(ev, roster)
    local ordered = {}
    for _, g in ipairs(groups) do
        if not g.reserve then ordered[#ordered+1] = g end
    end
    table.sort(ordered, function(a,b) return (a.number or 999) < (b.number or 999) end)

    local root = v.groupsChild
    local rightW = math.max(1, (tonumber(v.groupsScroll:GetWidth()) or 1) - 2)
    local y = 0
    local idx = 1

    local function drawBox(title, rows, pillText, pillColour, dropFn)
        local box = ensureGroupBox(v.groupBoxes, root, idx)
        idx = idx + 1
        local rowCount = math.max(1, #rows)
        local listH = math.max(56, rowCount * 20 + 10)
        local totalH = listH + 30
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -y)
        box:SetSize(rightW, totalH)
        box.title:SetText(title)
        if pillText and pillText ~= "" then
            box.pill:SetText(pillText)
            box.pill:SetColour(pillColour or "gold")
            box.pill:Show()
        else
            box.pill:Hide()
        end
        box.list.frame:ClearAllPoints()
        box.list.frame:SetPoint("TOPLEFT", box, "TOPLEFT", 6, -24)
        box.list.frame:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -6, 6)
        local needsPill=false
        for _,row in ipairs(rows) do if row.pill then needsPill=true;break end end
        if needsPill~=box.reservePill then
            box.reservePill=needsPill
            local cols={S.ROLE_COLUMN,{fill=true}}
            if needsPill then cols[3]={width=pillWidth(TEXT.cantCome)+CELL_GAP} end
            box.list:SetColumns(cols)
        end
        box.list:SetRows(rows)
        box.dropFn = edit and dropFn or nil
        if not box.dropBound then
            box.dropBound = true
            ns.DragDrop.target(box.list.frame, {
                scope = TAB_ID,
                accepts = function(p)
                    return box.dropFn~=nil and type(p) == "table" and p.event == selectedId and widgets ~= nil and widgets.editable ~= nil and widgets.editable == p.event
                end,
                drop = function(p)
                    if box.dropFn then box.dropFn(p) end
                end,
            })
        end
        y = y + totalH + 8
        box:Show()
        return box
    end

    if edit and #unassigned > 0 then
        drawBox("Bez przydzialu (stare zapisy)", laneRows(unassigned, ev, edit, "Brak nieprzypisanych", other),
            tostring(#unassigned), "gold", nil)
    elseif #ordered == 0 then
        drawBox("Brak grup rajdowych", {{cells={"", dim("Oczekiwanie na przydzial")}}}, "", "dim", nil)
    end

    for _, g in ipairs(ordered) do
        local members = groupedRows[g.id] or {}
        local colour = (#members > (g.size or 0)) and "olympus" or ((#members == (g.size or 0) and #members > 0) and "ok" or "gold")
        drawBox(g.label, laneRows(members, ev, edit, TEXT.noneConfirmed, other), ("%d/%d"):format(#members, g.size or 0), colour,
            function(p)
                local ok, why = moveToRaidGroup(ev, p.player, g.id)
                setStatus(why, ok)
                redraw()
            end)
    end

    local reserveId = reserve and reserve.id or nil
    drawBox("Rezerwa", laneRows(bench, ev, edit, TEXT.noneBench, other),
        ("%d"):format(#bench), #bench > 0 and "gold" or "dim",
        function(p)
            local ok, why
            if reserveId then
                ok, why = moveToRaidGroup(ev, p.player, reserveId)
            else
                setLane(ev.id, p.player, "b")
                return
            end
            setStatus(why, ok)
            redraw()
        end)

    for i = idx, #v.groupBoxes do
        v.groupBoxes[i]:Hide()
    end
    root:SetSize(math.max(1, rightW), math.max(1, y))
    if v.groupsScroll.UpdateScrollChildRect then v.groupsScroll:UpdateScrollChildRect() end
    S.scrollTo(v.groupsScroll, S.scrollOffset(v.groupsScroll))
    v.groupsBar:Sync()
    local hint
    if #ordered == 0 then
        hint = "Brak grup rajdowych. Sklad jest pokazany bez przydzialu do grup."
    else
        hint = "Sklad rajdu opiera sie na grupach rajdowych. Rezerwa nie jest zapraszana."
    end
    if #unassigned > 0 and #ordered > 0 then
        hint = hint .. " Nieprzypisani: " .. tostring(#unassigned) .. "."
    end
    v.groupsNote:SetText(hint)
end

local function drawCards(w, list, asking, manage, rosters)
    local cards = w.cards
    local child = cards.child
    local width = tonumber(child:GetWidth()) or 1

    -- A line at the top while asking (the cards so far, dimmed, under
    -- it) or when there are none.
    local text
    if asking then
        text = TEXT.asking
    elseif #list == 0 then
        text = showPast and TEXT.noPast or TEXT.noUpcoming
    end
    cards.empty:SetShown(text ~= nil)
    cards.empty:SetText(text or "")
    local y = text and (LINE_H + 2 * GAP) or 0

    for i, ev in ipairs(list) do
        local c = cards.pool[i]
        if not c then
            c = newCard(child)
            cards.pool[i] = c
        end
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
        c:SetSize(width, CARD_H)
        c:SetTitle(ev.title)
        c.title:SetText(ns.Raids.displayTitle({raidType=ev.raidType,title=S.caps(ev.title)}))
        local active = not asking and (ev.state == "upcoming" or ev.state == "live")
        local closed = ev.signupLocked or ev.state == "cancelled"
        local tone = (active or ev.state == "cancelled") and (closed and S.colour.olympus or S.colour.ok) or S.colour.gold
        c.title:SetTextColor(unpack(tone))
        if active or ev.state == "cancelled" then
            if closed then c:SetBackdropColor(0.19,0.045,0.045,0.98)
            else c:SetBackdropColor(0.035,0.16,0.075,0.98) end
        else c:SetBackdropColor(unpack(S.colour.bgRaised)) end
        local pill = pillOf(ev, asking)
        if active and ev.signupLocked then pill = {text="ZAMKNIETE", colour="olympus"} end
        if pill then
            c.pill:SetColour(pill.colour)
            c.pill:SetText(pill.text)
            c.pill:Show()
        else
            c.pill:Hide()
        end
        c.title:SetPoint("RIGHT", c, "RIGHT", -((pill and c.pill:GetWidth() or 0) + 16), 0)
        local when = ns.Time.format(ev.at) .. " · " .. relativeText(ev)
        c.when:SetText((asking or ev.state ~= "upcoming" and ev.state ~= "live") and dim(when) or when)
        local n = ev.counts
        local roster = ns.EventGroups.roster(ev)
        rosters[ev.id] = roster
        c.counts:SetText(("Sklad %d/%d  ·  Przyjda %d  ·  Rez %d"):format(roster.active, roster.capacity,
            n.coming + n.late, #roster.reserve))
        local selected = ev.id == selectedId
        c.mark:SetShown(selected)
        local e = S.colour.edge
        if active or ev.state == "cancelled" then
            c:SetBackdropBorderColor(tone[1],tone[2],tone[3],selected and 1 or 0.48)
            c.mark:SetColorTexture(tone[1],tone[2],tone[3],0.9)
        else
            c.mark:SetColorTexture(unpack(S.colour.gold))
            if selected then c:SetBackdropBorderColor(unpack(S.colour.edgeLit))
            else c:SetBackdropBorderColor(e[1], e[2], e[3], 0.25) end
        end
        c.hit.eventId, c.hit.manage, c.hit.tooltip = ev.id, manage, eventTooltip(ev)
        c:Show()
        y = y + CARD_H + CARD_GAP
    end
    for i = #list + 1, #cards.pool do
        cards.pool[i]:Hide()
        cards.pool[i].hit.eventId = nil
    end

    child:SetHeight(math.max(1, #list > 0 and (y - CARD_GAP) or y))
    cards.bar:Sync()
end

local function noteText()
    local lines = {}
    local right = ns.Raids.rightNote()
    if right then
        lines[#lines + 1] = right
    end
    if not ns.Time.isRealm() then
        lines[#lines + 1] = L[ns.Time.LOCAL_NOTE]
    end

    return table.concat(lines, "\n"), lines
end

--- How many lines the note takes in a column this wide: a tenth more
--- than its width, as the client wraps at words, not mid-word.
local function noteLines(lines, width)
    local n = 0
    for _, text in ipairs(lines) do
        n = n + math.max(1, math.ceil(textWidth(text) * 1.1 / math.max(1, width)))
    end

    return n
end

local function detailsText(ev)
    local when = ns.Time.format(ev.at)
    if not ns.Time.isRealm() then
        when = L["%s (your local time)"]:format(when)
    end
    local parts = { when, relativeText(ev), lengthText(ev.dur), L["%d-man"]:format(ev.size) }
    local team = ev.team and teamName(ev.team)
    if team then
        parts[#parts + 1] = team
    end
    parts[#parts + 1] = L["by %s"]:format(short(ev.creator))
    if ev.note and ev.note ~= "" then
        parts[#parts + 1] = ev.note
    end

    return table.concat(parts, " · ")
end

local function drawEvent(w, ev, L, ready, manage, list, rosters)
    local v = w.view
    local Raids = ns.Raids
    local me = ns.me()
    local onRoster = me ~= nil and ns.Store.member(me) ~= nil
    local open = ev.state ~= "cancelled" and ev.state ~= "ended"
    local writable = ready and onRoster and open and not ev.signupLocked
    local edit = lineupOpen(ev) and raidSubview == "manage"
    local roster = rosters[ev.id] or ns.EventGroups.roster(ev)
    rosters[ev.id] = roster
    w.editable = edit and ev.id or nil
    local levelError=onRoster and Raids.levelError(ev,me)
    v.writable = writable and not levelError
    v.withdraw:SetEnabled(writable and ev.mine ~= nil and (ev.mine.signup ~= nil or ev.mine.lane ~= nil))

    -- The header: the title as wide as its text, within its room, so the
    -- state pill sits right after it.
    v.title:SetWidth(0)
    v.title:SetText(ns.Raids.displayTitle(ev))
    local st = STATE[ev.state] or STATE.upcoming
    v.state:SetText(ev.signupLocked and open and "Zapisy zamkniete" or st.label)
    v.state:SetColour(ev.signupLocked and open and "olympus" or st.colour)
    local room = L.title.w - (tonumber(v.state:GetWidth()) or 0) - GAP
    local tw = v.title.GetUnboundedStringWidth and v.title:GetUnboundedStringWidth() or v.title:GetStringWidth()
    v.title:SetWidth(math.max(1, math.min(math.ceil(tonumber(tw) or 0), room)))
    v.details:SetText(detailsText(ev))
    v.hover.ev = ev

    v.eventMenu:SetShown(manage)
    v.invite:SetShown(manage)
    if manage then
        v.eventMenu:SetEnabled(ready)
        local plan = ns.Invite.plan(inviteesOf(ev, roster))
        v.invite.plan = plan
        v.invite:SetText(ns.L["Invite %d online"]:format(#plan.invite))
        v.invite:SetEnabled(ready and open and #plan.invite > 0)
    end

    -- The signup bar.
    local d = draftFor(ev)
    if levelError then
        local lvl=Raids.raidLevel(ns.Store.member(me))
        v.gsHint:SetText("|cffff926b"..ns.L["Level 60 required  /  Your level: %s"]:format(lvl or "?").."|r")
    elseif not ready then
        v.gsHint:SetText(ns.L["Guild sync in progress..."])
    elseif ev.signupLocked or not open then
        v.gsHint:SetText(ns.L["Signups closed"])
    elseif not d.gsSpec then
        v.gsHint:SetText(ns.L["Choose a specialization. GS is recalculated when you sign up."])
    else
        v.gsHint:SetText("|cffe4c46b"..ns.GearProfiles.name(d.gsSpec).."|r  /  "..ns.L["Save recalculates GS from the gear you wear."])
    end
    for key, c in pairs(v.choices) do
        c:SetEnabled(writable)
        c:SetSelected(d.status == key)
    end
    for role, r in pairs(v.roles) do
        r:SetEnabled(writable)
        S.setSelected(r, d.role == role)
    end
    for role, r in pairs(v.offRoles) do
        r:SetEnabled(writable)
        S.setSelected(r, d.offRole == role)
    end
    if raidSubview ~= "manage" or not manage then
        local width = math.max(1, v.bringScroll:GetWidth())
        local x,y=0,0
        local choices=ns.GearProfiles.choices()
        for i,m in ipairs(choices) do
            local b=v.bringButtons[i]
            if not b then
                b=S.button(v.bringChild,"",96,BOX_H)
                b.label:SetWordWrap(false)
                b:SetScript("OnClick",function(self)
                    local draft=barDraft()
                    if draft and self.specCode then
                        draft.gsSpec,draft.dirty=self.specCode,true
                        draft.role=ns.GearProfiles.role(self.specCode)
                        setStatus(nil); redraw()
                    end
                end)
                v.bringButtons[i]=b
            end
            b.specCode=m
            local text=ns.GearProfiles.name(m)
            local bw=math.min(width,math.max(96,textWidth(text,"GameFontNormalSmall")+22))
            if x>0 and x+bw>width then x=0; y=y+BOX_H+4 end
            b:SetText(text); b.label:SetWidth(math.max(1,bw-12))
            place(b,{x=x,y=y,w=bw,h=BOX_H},v.bringChild)
            b:SetEnabled(writable); S.setSelected(b,d.gsSpec==m); b:Show()
            x=x+bw+4
        end
        for i=#choices+1,#v.bringButtons do v.bringButtons[i]:Hide() end
        v.bringChild:SetSize(width,y+BOX_H)
        if v.bringScroll.UpdateScrollChildRect then v.bringScroll:UpdateScrollChildRect() end
        v.bringBar:Sync()
    end
    -- The note box is the event's it was typed for: another event on the
    -- right lets it go (a click on a row leaves an edit box its focus), so
    -- its text is never shown, nor typed on, under another event's header.
    if v.note.eventId ~= ev.id then
        letGo(v.note)
        v.note.eventId = ev.id
    end
    setBox(v.note, d.note)
    v.note:SetEnabled(writable)
    v.save:SetEnabled(v.writable and d.status ~= nil and d.role ~= nil and d.gsSpec~=nil)

    -- The columns / subviews.
    local other = Raids.displayAssignments(ev, list, rosters)
    local rows = signedRows(ev, edit, roster, other)
    local waiting = 0
    for _, row in ipairs(rows) do if row.drag or row.tooltip and not row.header and not row.unanswered then waiting=waiting+1 end end
    v.signedCount:SetText(tostring(waiting))
    v.signed:SetRows(rows)

    local mode = (manage and raidSubview == "manage") and "manage" or "signup"
    if mode == "signup" then
        local can = roster.active
        v.confTitle:SetText(TEXT.lineup)
        v.confPill:SetText(("%d/%d"):format(can, roster.capacity))
        v.confPill:SetColour(can > roster.capacity and "olympus" or (can == roster.capacity and "ok" or "gold"))
        v.reserveRemaining:Hide(); v.clearReserve:Hide()
        drawOfficerGroups(v, ev, false, roster, other)
        v.makeGroups:SetShown(false)
        v.groupSelect:SetShown(false)
    else
        v.makeGroups:SetShown(edit and ns.Store.can(me, "build"))
        v.reserveRemaining:SetShown(edit)
        v.reserveRemaining:SetEnabled(edit and ns.Config.synced())
        v.clearReserve:SetShown(edit and ns.Store.can(me,"build"))
        local reserveCount=#roster.reserve
        for _,g in ipairs(roster.groups) do if g.reserve then reserveCount=math.max(reserveCount,g.count or 0) end end
        v.clearReserve:SetEnabled(edit and ns.Config.synced() and reserveCount>0)
        drawOfficerGroups(v, ev, edit, roster, other)
    end

    -- The status line: the last action on this event, else why nothing
    -- can be done, else what the bar waits for.
    local text, colour
    if status and (status.id == nil or status.id == ev.id) then
        text, colour = status.text, status.ok and ns.C.ok or ns.C.warn
    elseif not ready then
        text = TEXT.asking
    elseif not onRoster then
        text = TEXT.notOnRoster
    elseif ev.state == "cancelled" then
        text = TEXT.cancelled
    elseif ev.state == "ended" then
        text = TEXT.over
    elseif ev.signupLocked then
        text, colour = "Zapisy zamkniete przez GM.", ns.C.warn
    elseif levelError then
        text,colour=levelError,ns.C.warn
    elseif ev.mine and ev.mine.signup and not ns.Realms.same(ev.mine.signup.char,me) then
        text,colour=ns.L["Signed up: %s. Save as %s to replace that character."]:format(short(ev.mine.signup.char),short(me)),S.hex.gold
    elseif d.status and not d.gsSpec then
        text,colour=ns.L["Choose a specialization for %s. GS is recalculated when you sign up."]:format(short(me)),S.hex.gold
    elseif d.status then
        text,colour=ns.L["%s / %s - Save recalculates GS from the gear you wear."]:format(short(me),ns.GearProfiles.name(d.gsSpec)),S.hex.gold
    elseif not d.status then
        text = TEXT.pick
    end

    return text, colour
end

local function drawForm(w, L)
    local f, fm = w.form, form
    local Time = ns.Time
    f:SetTitle(fm.mode == "edit" and TEXT.editTitle or TEXT.newTitle)

    setBox(f.titleBox, fm.title)
    local raid=fm.raidType and ns.Raids.typeOf(fm)
    f.suggest:SetText(raid and (raid.texture..ns.L[({B="Barrow",H="Hyjal",O="Onyxia"})[raid.code]]) or ns.L["Pick"])
    f.day.value.text:SetText(Time.day(fm.at))
    local t = Time.realm(fm.at)
    f.hour.value.text:SetText(Time.hourText(t.hour, true))
    f.minute.value.text:SetText((":%02d"):format(t.min))
    f.length.value.text:SetText(lengthText(fm.dur))
    for _, s in ipairs(f.sizes) do
        S.setSelected(s, s.size == fm.size)
    end
    setBox(f.sizeBox, ("%d"):format(fm.size))
    -- A hidden team said so on the button (its tip: who sees its name).
    local g, hidden = teamOf(fm.team)
    local teamText = TEXT.noTeam
    if fm.team then
        teamText = teamName(fm.team) or (hidden and TEXT.hiddenTeam) or ns.L["Team %d"]:format(fm.team)
        if g and hidden and seesHidden() then
            teamText = teamText .. dim(ns.L[" (hidden)"])
        end
    end
    f.team:SetText(teamText)
    f.team.hidden = g ~= nil and hidden
    setBox(f.noteBox, fm.note)

    local isNew = fm.mode == "new"
    f.weeksLabel:SetShown(isNew)
    for _, part in ipairs({ f.weeks.minus, f.weeks.value, f.weeks.plus }) do
        part:SetShown(isNew)
    end
    f.weeks.value.text:SetText(fm.weeks == 1 and TEXT.once or ns.L["%d weeks"]:format(fm.weeks))
    f.weeks.minus:SetEnabled(fm.weeks > 1)
    f.weeks.plus:SetEnabled(fm.weeks < MAX_WEEKS)
    f.length.minus:SetEnabled(fm.dur > MIN_DUR)
    f.length.plus:SetEnabled(fm.dur < MAX_DUR)

    -- What it comes to: the start and end, from now; then the clock's
    -- note, your own time where it differs, the 72 hours.
    local ends = fm.at + fm.dur * 60
    local preview
    if ends <= ns.now() then
        preview = ns.C.warn .. TEXT.wouldBeOver .. "|r"
    else
        preview = ns.L["%s to %s · %s"]:format(Time.format(fm.at, true), Time.clock(ends, true), Time.fromNow(fm.at))
        if isNew and fm.weeks > 1 then
            preview = ns.L["%s · %d raids, weekly"]:format(preview, fm.weeks)
        end
    end
    f.preview:SetText(preview)
    local notes = {}
    if Time.differs(fm.at, true) then
        notes[#notes + 1] = ns.L["Your time: %s."]:format(Time.localText(fm.at, true))
    end
    if fm.mode == "edit" and fm.parts then
        notes[#notes + 1] = TEXT.movesLimited
    end
    notes[#notes + 1] = ns.L[Time.isRealm() and Time.NOTE or Time.LOCAL_NOTE]
    f.timeNote:SetText(table.concat(notes, " "))

    -- This event, or this and the later ones of its series.
    local scoped = fm.mode == "edit" and (fm.later or 0) > 0
    f.scopeLabel:SetShown(scoped)
    f.scopeThis:SetShown(scoped)
    f.scopeLater:SetShown(scoped)
    if scoped then
        S.setSelected(f.scopeThis, fm.scope ~= "later")
        S.setSelected(f.scopeLater, fm.scope == "later")
    end

    f.submit:SetText(isNew and TEXT.create or TEXT.saveEvent)
    f.submit:SetEnabled(ns.Raids.readiness() == "ready")
    f.recreate:SetShown(fm.tooFar == true)
    if fm.status then
        -- Raids' reasons are English keys: shown in the player's language.
        f.formStatus:SetText((fm.statusOk and ns.C.ok or ns.C.warn) .. ns.L[fm.status] .. "|r")
    else
        f.formStatus:SetText("")
    end
end

--- Which event is on the right: the one picked while it is listed, else
--- your next raid if it is, else the first.
local function settle(list)
    for _, ev in ipairs(list) do
        if ev.id == selectedId then
            return ev
        end
    end

    selectedId = nil
    if not showPast then
        local nextUp = ns.Raids.nextFor()
        for _, ev in ipairs(list) do
            if nextUp and ev.id == nextUp.id then
                selectedId = ev.id
                return ev
            end
        end
    end

    local first = list[1]
    selectedId = first and first.id or nil

    return first
end

local function refresh(pane)
    local w = pane.widgets
    if not w then
        return
    end
    local Raids = ns.Raids
    local v = w.view
    w.editable = nil
    cache = {}

    local readiness = Raids.readiness()
    if readiness == "noguild" then
        T.apply(pane, { manage = false, noteLines = 0 })
        for _, part in ipairs({ w.past, w.newEvent, w.events.frame, w.cards, w.cards.bar, w.note, w.message, v, w.form,
            w.status }) do
            part:Hide()
        end
        w.paneMessage:SetText(TEXT.notInGuild)
        w.paneMessage:Show()
        closeForm()

        return
    end
    w.paneMessage:Hide()

    local asking = readiness == "asking"
    local ready = readiness == "ready"
    local manage = Raids.canManageReserve() and true or false
    if not manage then
        raidSubview = "signup"
    end
    if form and not manage then
        closeForm()
    end
    -- The event being edited: gone (the form closed, saying so), or read
    -- again below for what the form says of it.
    local editing = form and form.mode == "edit" and Raids.event(form.id)
    if form and form.mode == "edit" and not editing then
        closeForm()
        setStatus(Raids.NO_EVENT, false)
    end

    local note, lines = noteText()
    local W = paneSize(pane)
    local leftW = eventWidth(W)
    local L = T.apply(pane, { manage = manage, noteLines = #lines > 0 and noteLines(lines, leftW) or 0 })
    w.note:SetText(note)
    w.note:SetShown(note ~= "")

    -- Left.
    w.past:Show()
    w.past:Sync()
    w.newEvent:SetShown(manage)
    w.newEvent:SetEnabled(ready)

    local list = Raids.events({ past = showPast })
    if not showPast then
        -- Stable chronological order within open and closed sections.
        table.sort(list, function(a,b)
            local ac = a.signupLocked or a.state == "cancelled"
            local bc = b.signupLocked or b.state == "cancelled"
            if ac ~= bc then return not ac end
            if a.at ~= b.at then return a.at < b.at end
            return a.id < b.id
        end)
    end
    local ev = settle(list)

    -- Someone may have signed up for the event being edited since the
    -- form opened (the 72 hours), or a later one of its series been
    -- cancelled (this and later).
    if form and editing then
        form.parts = hasParts(editing)
        form.later = laterInSeries(editing, (not showPast) and list or nil)
        -- What the form has left alone follows the event: another
        -- officer's change shows, and Save never sends the old value back
        -- (formDef sends what the form changed). A box being typed in
        -- keeps its own text.
        local boxes = { title = w.form.titleBox, note = w.form.noteBox, size = w.form.sizeBox }
        for _, k in ipairs(FORM_FIELDS) do
            local held = editing[k]
            if k == "note" then
                held = held or ""
            end
            if form[k] == form.orig[k] and held ~= form.orig[k] and not (boxes[k] and boxes[k].focused) then
                form[k], form.orig[k] = held, held
            end
        end
    end

    local rosters = {} -- share projections only within this redraw
    if L.cards then
        w.events.frame:Hide()
        w.cards:Show()
        drawCards(w, list, asking, manage, rosters)
    else
        w.cards:Hide()
        w.cards.bar:Hide()
        w.events.frame:Show()
        local rows = eventRows(list, asking, manage)
        eventColumns(w.events, rows)
        w.events:SetRows(rows)
    end

    -- Right: the form, the event, or a message.
    local text, colour
    if form then
        v:Hide()
        w.message:Hide()
        w.form:Show()
        drawForm(w, L)
        if status and status.id == nil then
            text, colour = status.text, status.ok and ns.C.ok or ns.C.warn
        end
    elseif ev then
        w.form:Hide()
        w.message:Hide()
        v:Show()
        text, colour = drawEvent(w, ev, L, ready, manage, list, rosters)
    else
        w.form:Hide()
        v:Hide()
        local msg
        if asking then
            msg = TEXT.asking
        elseif showPast then
            msg = TEXT.noPast
        else
            msg = TEXT.empty .. (manage and ("\n" .. TEXT.emptyHint) or "")
        end
        w.message:SetText(msg)
        w.message:Show()
        if status then
            text, colour = status.text, status.ok and ns.C.ok or ns.C.warn
        end
    end

    w.status:SetText(text and ((colour or S.hex.dim) .. text .. "|r") or "")
    w.status:Show()
end

-- ---------------------------------------------------------------------
-- What the other parts of the tab, and the tests, call
-- ---------------------------------------------------------------------

--- Show this event on the right (byClick: the player picked it, and the
--- last action's outcome is old news).
function T.select(id, byClick)
    if byClick then
        setStatus(nil)
    end
    selectedId = id
    redraw()
end

function T.selected()
    return selectedId
end

--- Show event id on the right whatever was picked before, as a raid
--- alert's "Open Raid Signups" asks (UI.open then draws it): the list it
--- is in (Past raids only for one that is over), the form closed. False
--- if this copy doesn't hold it.
function T.show(id)
    local ev = type(id) == "string" and ns.Raids.event(id)
    if not ev then
        return false
    end

    closeForm()
    showPast = ev.state == "ended"
    selectedId = id
    setStatus(nil)

    return true
end

--- The Event menu for the event on screen (those with the right).
function T.eventMenu(anchor)
    local Raids = ns.Raids
    local ev = selectedId and Raids.event(selectedId)
    if not (ev and Raids.canManage()) then
        return nil
    end

    local over, cancelled = ev.state == "ended", ev.state == "cancelled"
    -- Started by the clock: a cancelled raid's start passes too, and only
    -- the Guild Master deletes it then (Raids.remove's rule).
    local started = ns.now() >= ev.at
    local gm = ns.Store.isGM(ns.me())
    local later = laterInSeries(ev)
    local closed = cancelled and TEXT.alreadyCancelled or (over and TEXT.over) or nil
    local what = deleteWhat(ev)

    local items = {
        { label = L["Edit…"], onClick = function() openForm("edit", ev) end,
          tip = L["Change the title, time, length, size, team or note."] },
        { label = L["Cancel…"], disabled = closed ~= nil, tip = closed or L["Kept and shown as cancelled; those going are told."],
          onClick = function() cancelEvent(ev, "this") end },
    }
    if gm then
        items[#items+1] = { label = ev.signupLocked and "Otworz zapisy" or "Zamknij zapisy (LOCK)",
            disabled = closed ~= nil, tip = closed or "Tylko GM. Zmiana dotyczy tego rajdu.",
            onClick = function()
                local ok, why = Raids.setSignupLocked(ev.id, not ev.signupLocked)
                setStatus(ok and (ev.signupLocked and "Zapisy otwarte." or "Zapisy zamkniete.") or why, ok, ev.id)
                redraw()
            end }
    end
    if Raids.canManageReserve() and ns.Store.can(ns.me(), "build") then
        items[#items+1]={label=ns.L["Check this raid's duplicates"],disabled=closed~=nil,
            tip=ns.L["Everyone in this event. The same raid, Wednesday to Tuesday. A preview first."],
            onClick=function() T.checkDuplicates(ev.id) end}
        items[#items+1] = { label = "Porzadkuj rezerwe...",
            disabled = ev.state ~= "upcoming",
            tip = "Usun z rezerwy tego rajdu osoby z aktywnego skladu wybranego innego rajdu. Tylko na zadanie.",
            onClick = function()
                local choices = {}
                for _, other in ipairs(Raids.events()) do
                    if other.id ~= ev.id and other.state == "upcoming" then
                        local targetId, targetTitle, targetAt = other.id, other.title, other.at
                        choices[#choices+1] = {label = targetTitle .. " - " .. ns.Time.format(targetAt),
                            tip = "Sklad tego rajdu ma pierwszenstwo przed rezerwa " .. ev.title,
                            onClick = function()
                                UI.confirm("Usunac z rezerwy " .. ev.title .. " (" .. ns.Time.format(ev.at) .. ") osoby z aktywnego skladu " .. targetTitle .. " (" .. ns.Time.format(targetAt) .. ")? Pierwotne zapisy i oba sklady zostana zachowane.", function()
                                    local ok, why = Raids.removeReserveOverlap(ev.id, targetId)
                                    setStatus(why, ok, ev.id); redraw()
                                end)
                            end}
                    end
                end
                if #choices == 0 then choices[1] = {label="Brak innych zaplanowanych rajdow",disabled=true} end
                UI.actionMenu(anchor, "Wybierz sklad nadrzedny", choices)
            end}
    end
    if later > 0 then
        items[#items + 1] = { label = L["Cancel this and %d later…"]:format(later), disabled = closed ~= nil, tip = closed,
            onClick = function() cancelEvent(ev, "later", later) end }
    end
    local deleteTip
    if started and not gm then
        deleteTip = cancelled and Raids.DELETE_STARTED or Raids.DELETE_GM
        deleteTip = L[deleteTip]
    else
        deleteTip = L["Gone for everyone, with %s."]:format(what or L["its signups and lineup"])
    end
    items[#items + 1] = { label = L["Delete…"], disabled = started and not gm, tip = deleteTip,
        onClick = function() deleteEvent(ev) end }
    local locked = chatLocked()
    items[#items + 1] = { label = L["Announce in guild chat"], disabled = closed ~= nil or locked,
        tip = closed or (locked and TEXT.chatLocked) or announceText(ev), onClick = function() announce(ev) end }

    -- Before this session's first compare (a right-click on a row; the
    -- Event button is off then): nothing, and why. The copy may be last
    -- session's, so Raids refuses its writes, and Announce would tell the
    -- guild a raid as it was.
    if Raids.readiness() ~= "ready" then
        for _, item in ipairs(items) do
            item.disabled, item.tip = true, L[Raids.NOT_READY]
        end
    end

    return UI.actionMenu(anchor, ev.title, items)
end

--- The open form's draft (the tests read it), or nil.
function T.form()
    return form
end

--- The last action's outcome: text, ok.
function T.status()
    return status and status.text, status and status.ok
end

--- New event (as its button does).
function T.newEvent()
    openForm("new")
end

redraw = function()
    UI.refresh()
end

-- Everyone's tab: no shown(). Kept in T.tab for the tests.
T.tab = {
    id      = "raids",
    label   = ns.Lkey("Raid Signups"),
    short   = "Signups",
    group   = "raids",
    icon    = "Interface\\Icons\\INV_Misc_Note_02",
    order   = 10,
    build   = build,
    refresh = refresh,
}
UI.registerTab(T.tab)
