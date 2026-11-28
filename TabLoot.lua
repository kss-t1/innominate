--[[---------------------------------------------------------------------
  TabLoot — the Loot History tab (design/2.0.1.md §1, in the Raids group):
  what dropped in each raid and who got it, by raid, by player and by
  item, Raid leaders' right-click edits, the audit log, the guild's loot
  threshold and the export for the site.

  Everyone sees it; Raid leaders edit it. What it shows is Loot.lua's
  (recorded by each raid's master looter, edited by Raid leaders, every
  change in the audit log: see that file). This tab only reads it and
  asks Loot for a change; every client the change reaches checks it again.

  THE VIEWS (a row of buttons, top left)

    Raids    the raids down the left, newest first (the date, its raid
             event's title or its instance, how many drops); beside the
             one picked: when, who was master looter, how the drops
             went, and each drop (item, source, who got it).
    Players  everyone who was given anything, alts folded under their
             main, most first; beside the one picked: what they got.
    Items    each item that dropped, with how often; beside it: each
             drop of it.
    Log      every change any Raid leader made, newest first: when, who,
             what (the item and the state before and after) and why.

  FILTERS (second row)

    a search over item, player, source and raid; the period (all 180
    days, the last 7, 30 or 90 days); and which drops: All, Undistributed,
    Given out (assigned, traded or given), Not given (disenchanted,
    banked or rotted), Flagged (traded after leaving the instance),
    Deleted. A deleted drop is hidden but for the last.

  A DROP

    Left-click a drop to show its history under it (every change: who,
    when, from and to, why); its tooltip is the item with the same. A
    "*" before who got it says a Raid leader changed it. Raid leaders
    right-click a drop for the edits:

      Change who got it…   a picker of the roster, alts folded under
                           their main (or any name, for a guest)
      Disenchanted / Banked / Rotted…
      Delete this entry…
      Show / Hide history

    each of which asks for an optional reason (60 characters) before it
    is saved; and "Add a missed drop…" on the raid shown (an item pasted
    or typed, its source, who got it if anyone). Every one is also an
    audit entry, signed by whoever made it.

  THE REST

    The header pill says whether this client is recording the loot; the
    line under the filters says why it is not (another loot method, not
    the master looter, without Raid leader, the roster not read yet), or
    what is being recorded now. "Records: Rare+" is the guild's
    threshold: every drop at that quality or better is recorded; Raid
    leaders pick another from its menu. Export opens a copy box with the
    drops in the site's loot import format (this raid, the last 30 days
    or all 180).

  BEFORE THE GUILD HAS ANSWERED

    Outside a guild it says so. Before this session's first compare,
    "Asking the guild for loot…" with what is here so far dimmed. Once
    it has answered with nothing held: no loot recorded yet, and how it
    is recorded.

  THE PANE

    606 x 410 at the window's smallest: the list of raids (players,
    items) 200 wide, a third of the pane when it is wider (at most 300),
    the rest for the drops. What is shown is worked out again when
    something changed (ns.onChange), a filter changes, or after 30
    seconds; the pill and the line under the filters every time.
-----------------------------------------------------------------------]]

local _, ns = ...
local L = ns.L

local S = ns.Skin
local Loot = ns.Loot

local T = {}
ns.LootTab = T

local DAY = 24 * 60 * 60

local VIEW_W, VIEW_H, VIEW_GAP = 64, 22, 4
local FILTER_Y, FILTER_H = -(VIEW_H + 6), 22
local BANNER_Y, BANNER_H = -(VIEW_H + 6 + FILTER_H + 4), 16
local BODY_GAP = 4
local SEARCH_W, PERIOD_W, SHOW_W, THRESHOLD_W, EXPORT_W = 150, 100, 112, 124, 64
local LEFT_MIN_W, LEFT_MAX_W, LEFT_SHARE = 200, 300, 0.33
local DETAIL_GAP = 10
local TITLE_Y, LINE_Y, ACTION_Y = -2, { -22, -38 }, -58
local LIST_TOP_ACTION, LIST_TOP = -86, -62
local BUTTON_H = 22
local ADD_W = 130
local CACHE_SECONDS = 30
local OPEN_FOR = 12 * 60 * 60        -- a raid not closed by then is over
local DIM_ALPHA = 0.55
local SHOW_SAVED, SHOW_FAILED = 8, 30

-- Labels are English keys (ns.Lkey), translated where they are drawn.
local VIEWS = {
    { key = "raids",   label = ns.Lkey("Raids") },
    { key = "players", label = ns.Lkey("Players") },
    { key = "items",   label = ns.Lkey("Items") },
    { key = "log",     label = ns.Lkey("Log") },
}

local PERIODS = {
    { days = 0,  label = ns.Lkey("All 180 days") },
    { days = 7,  label = ns.Lkey("Last 7 days") },
    { days = 30, label = ns.Lkey("Last 30 days") },
    { days = 90, label = ns.Lkey("Last 90 days") },
}

local SHOWS = {
    { key = "all",     label = ns.Lkey("All drops") },
    { key = "open",    label = ns.Lkey("Undistributed") },
    { key = "given",   label = ns.Lkey("Given out") },
    { key = "other",   label = ns.Lkey("Not given"), tip = ns.Lkey("Disenchanted, banked or rotted.") },
    { key = "flagged", label = ns.Lkey("Flagged"), tip = ns.Lkey("Traded after leaving the instance.") },
    { key = "deleted", label = ns.Lkey("Deleted") },
}

local THRESHOLDS = { 1, 2, 3, 4, 5 }

-- TEXT.X reads in the player's language when it is read (Loot.translated).
local TEXT = Loot.translated({
    NOT_IN_GUILD  = Loot.NOT_IN_GUILD,
    ASKING        = ns.Lkey("Asking the guild for loot…"),
    NONE_YET      = ns.Lkey("No loot recorded yet."),
    HOW           = ns.Lkey("Each raid's master looter's addon records every drop at %s or better, with Loot set to Master looter."),
    NO_RAIDS      = ns.Lkey("No raids match."),
    NO_PLAYERS    = ns.Lkey("Nobody was given anything that matches."),
    NO_ITEMS      = ns.Lkey("No items match."),
    NO_LOG        = ns.Lkey("No changes recorded."),
    PICK          = ns.Lkey("Pick one on the left."),
    NO_DROPS      = ns.Lkey("Nothing matches in this one."),
    SO_FAR        = ns.Lkey("Nothing here so far."),
    NO_HISTORY    = ns.Lkey("No changes recorded."),
    RECORDING     = ns.Lkey("Recording loot"),
    NOT_RECORDING = ns.Lkey("Not recording"),
    CLICK_HISTORY = ns.Lkey("Click for its history."),
    CLICK_EDIT    = ns.Lkey("Click for its history, right-click to change it."),
    UNDISTRIBUTED = ns.Lkey("Undistributed"),
    RECORDS       = ns.Lkey("Records: %s+"),
    THRESHOLD_TIP = ns.Lkey("Drops at this quality or better are recorded. Raid leaders can change it."),
    THRESHOLD_NOTE = ns.Lkey("Only a Raid leader can change the threshold."),
    EXPORT        = ns.Lkey("Export"),
    EXPORT_TIP    = ns.Lkey("The drops as text for the site's loot import (systematic.gg > Admin > Loot)."),
    ADD           = ns.Lkey("Add a missed drop…"),
    ADD_TIP       = ns.Lkey("A drop the recording missed: an item, its source and who got it."),
    SEARCH        = ns.Lkey("Search item, player or source"),
    EDITED        = ns.Lkey("A Raid leader changed this."),
    FLAGGED       = ns.Lkey("Traded after leaving the instance"),
    SAVED         = ns.Lkey("Saved."),
    -- (editMenu's tip for a deleted drop, shown as L[off].)
    ENTRY_DELETED = ns.Lkey("That entry is deleted."),
    UNKNOWN       = "—",
})
T.TEXT = TEXT

local view, search, period, show = "raids", "", 0, "all"
local picked = {}
local expanded
local status
local shown

local refresh

-- ---------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------

local function bare(name)
    return ns.Store.bare(name)
end

local function dim(text)
    return S.hex.dim .. text .. "|r"
end

local function short(full)
    return ns.shortName(full) or full
end

--- Oct 23: a day on the realm's clock for the narrow list.
local function dayText(at)
    local day = ns.Time.day(at)

    return day:match("^%a+ (.+)$") or day
end

--- "Oct 23 8:00 PM".
local function stampText(at)
    return dayText(at) .. " " .. ns.Time.clock(at)
end

local function plural(n, one, many)
    return n == 1 and one or many
end

--- A character by name without realm, in its class colour.
local function nameText(name)
    local full = ns.Store.canonical(name)
    local m = ns.Store.member(full)

    return ns.UI.classColoured(m and m.name or full, m and m.class)
end

--- The player a recipient is (alts fold under their main), by name
--- without realm.
local function playerOf(name)
    return bare(ns.Alts.playerOf(ns.Store.canonical(name)))
end

local function itemText(id)
    local name, quality, known = Loot.itemInfo(id)
    local hex = quality and Loot.QUALITY_HEX[quality]
    if not known then
        return dim(name)
    end

    return hex and ("|cff%s%s|r"):format(hex, name) or name
end

local function stateWords(state, to)
    if state == "a" or state == "t" or state == "g" then
        return to and short(ns.Store.canonical(to)) or "?"
    end

    return Loot.STATES[state] or "?"
end

--- Who got it, as the list shows it.
local function gotText(d)
    local text
    if d.state == "a" or d.state == "t" or d.state == "g" then
        text = nameText(d.to)
        if d.state == "t" then
            text = text .. dim(L[" (traded)"])
        end
    elseif d.state == "-" then
        text = S.hex.gold .. TEXT.UNDISTRIBUTED .. "|r"
        if d.flagged then
            text = text .. S.hex.olympus .. " !|r"
        end
    else
        text = dim(Loot.STATES[d.state] or "?")
    end

    return d.edited and (dim("* ") .. text) or text
end

--- Why a change can't be made from here now, or nil.
local function blocked()
    local ok, why = Loot.ready()

    return (not ok) and why or nil
end

local function canEdit()
    return blocked() == nil
end

local function protected(fn, pane)
    local handler = geterrorhandler and geterrorhandler()
    if not handler then
        return fn(pane)
    end

    xpcall(function() fn(pane) end, handler)
end

local function redraw()
    if shown and shown:IsVisible() then
        protected(refresh, shown)
    end
end

-- ---------------------------------------------------------------------
-- What the views show, worked out again only when it may have changed
-- ---------------------------------------------------------------------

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

local function forget()
    for _, c in pairs(cache) do
        c.stale = true
    end
end
T.forget = forget

local function showMatch(d)
    if show == "deleted" then
        return d.deleted
    elseif d.deleted then
        return false
    elseif show == "open" then
        return d.state == "-"
    elseif show == "given" then
        return d.state == "a" or d.state == "t" or d.state == "g"
    elseif show == "other" then
        return d.state == "d" or d.state == "b" or d.state == "r"
    elseif show == "flagged" then
        return d.flagged == true
    end

    return true
end

--- Does the search text (lower case) occur in the drop's item, recipient
--- (and their player), source or raid?
local function searchMatch(Sx, d, needle)
    if needle == "" then
        return true
    end

    local parts = { (Loot.itemName(d.item)), d.bossName, Sx.title, Sx.instanceName, Loot.STATES[d.state] }
    if d.to then
        parts[#parts + 1] = d.to
        parts[#parts + 1] = playerOf(d.to)
    end

    for _, p in ipairs(parts) do
        if p and p:lower():find(needle, 1, true) then
            return true
        end
    end

    return false
end

--- { entries = { { S, d } } in order, raids = { {S, matches} }, players,
--- items }: everything the three views and the log list, for the
--- filters as they stand.
local function model()
    local since = period > 0 and (ns.now() - period * DAY) or nil
    local needle = (search or ""):lower():match("^%s*(.-)%s*$")
    local filtered = needle ~= "" or show ~= "all"

    local entries, raids = {}, {}
    local players, playerList, items, itemList = {}, {}, {}, {}
    for _, Sx in ipairs(Loot.sessions()) do
        if not since or Sx.created >= since then
            local matches = {}
            for _, d in ipairs(Sx.drops) do
                if showMatch(d) and searchMatch(Sx, d, needle) then
                    local e = { S = Sx, d = d }
                    matches[#matches + 1] = e
                    entries[#entries + 1] = e

                    local it = items[d.item]
                    if not it then
                        it = { id = d.item, name = Loot.itemName(d.item), list = {}, raids = {} }
                        items[d.item] = it
                        itemList[#itemList + 1] = it
                    end
                    it.list[#it.list + 1] = e
                    it.raids[Sx.sid] = true

                    if d.to and (d.state == "a" or d.state == "t" or d.state == "g") then
                        local p = playerOf(d.to)
                        local pl = players[p]
                        if not pl then
                            pl = { name = p, list = {}, raids = {}, chars = {} }
                            players[p] = pl
                            playerList[#playerList + 1] = pl
                        end
                        pl.list[#pl.list + 1] = e
                        pl.raids[Sx.sid] = true
                        pl.chars[d.to] = true
                    end
                end
            end
            if #matches > 0 or not filtered then
                raids[#raids + 1] = { S = Sx, list = matches }
            end
        end
    end

    table.sort(playerList, function(a, b)
        if #a.list ~= #b.list then
            return #a.list > #b.list
        end

        return a.name:lower() < b.name:lower()
    end)
    table.sort(itemList, function(a, b)
        local x, y = a.name:lower(), b.name:lower()
        if x ~= y then
            return x < y
        end

        return a.id < b.id
    end)

    return { entries = entries, raids = raids, players = playerList, items = itemList }
end

local function currentModel()
    return cached("model", table.concat({ search, period, show }, "|"), model)
end

-- ---------------------------------------------------------------------
-- Text for a drop's history
-- ---------------------------------------------------------------------

--- "Undistributed", "Thrall Doomhammer (Given)" for a state { state, to }.
local function sideText(s)
    if not s then
        return L["nothing"]
    end

    if s.state == "a" or s.state == "t" or s.state == "g" then
        return stateWords(s.state, s.to) .. " (" .. Loot.STATES[s.state] .. ")"
    end

    return Loot.STATES[s.state] or "?"
end

--- One audit entry, whole.
local function auditText(z, withItem)
    local head = stampText(z.at) .. " · " .. short(z.author)
        .. (z.vouchedBy and L[" (vouched for by %s)"]:format(short(z.vouchedBy)) or "") .. ": "
    local body
    if z.flag then
        body = TEXT.FLAGGED
    elseif z.before then
        body = sideText(z.before) .. " → " .. sideText(z.after)
    else
        body = L["added: %s"]:format(sideText(z.after))
    end
    if withItem then
        body = Loot.itemName(z.item) .. " · " .. body
    end
    if z.reason and z.reason ~= "" then
        body = body .. " (" .. z.reason .. ")"
    end

    return head .. body
end
T.auditText = auditText

local function addLine(tip, text, colour, wrap)
    colour = colour or S.colour.text
    tip:AddLine(text, colour[1], colour[2], colour[3], wrap)
end

local function dropTooltip(Sx, d, manage)
    return function(tip)
        local ok = tip.SetHyperlink and pcall(tip.SetHyperlink, tip, "item:" .. d.item)
        if not ok then
            tip:SetText(Loot.itemName(d.item), 1, 1, 1)
        end

        addLine(tip, " ", S.colour.dim)
        addLine(tip, Sx.title .. " · " .. stampText(Sx.created), S.colour.gold, true)
        if d.bossName then
            addLine(tip, L["From %s"]:format(d.bossName), S.colour.text, true)
        end
        if d.base then
            addLine(tip, L["Recorded: %s (%s)"]:format(sideText(d.base), short(Sx.looter)), S.colour.dim, true)
        else
            addLine(tip, L["Added by a Raid leader"], S.colour.dim, true)
        end
        if d.edited then
            addLine(tip, L["Now: %s"]:format(sideText(d)), S.colour.text, true)
            addLine(tip, TEXT.EDITED, S.colour.dim, true)
        end
        for _, z in ipairs(d.audits) do
            addLine(tip, auditText(z), z.flag and S.colour.olympus or S.colour.dim, true)
        end
        addLine(tip, manage and TEXT.CLICK_EDIT or TEXT.CLICK_HISTORY, S.colour.dim, true)
    end
end

-- ---------------------------------------------------------------------
-- The editor (a Raid leader's change, asking for a reason)
-- ---------------------------------------------------------------------

local editor

local EDITOR_W = 380

local function pickerRows(filter)
    local Store, Alts = ns.Store, ns.Alts
    local needle = (filter or ""):lower():match("^%s*(.-)%s*$")

    local players = {}
    for _, m in ipairs(Store.members()) do
        local p = bare(Alts.playerOf(m.name))
        local g = players[p]
        if not g then
            g = { name = p, members = {} }
            players[p] = g
        end
        g.members[#g.members + 1] = m
    end

    local list = {}
    for _, g in pairs(players) do
        list[#list + 1] = g
    end
    table.sort(list, function(a, b)
        local x, y = a.name:lower(), b.name:lower()
        if x ~= y then
            return x < y
        end

        return a.name < b.name
    end)

    local rows, exact = {}, false
    for _, g in ipairs(list) do
        table.sort(g.members, function(a, b)
            local am, bm = bare(a.name) == g.name, bare(b.name) == g.name
            if am ~= bm then
                return am
            end

            return bare(a.name):lower() < bare(b.name):lower()
        end)

        local hit = needle == ""
        for _, m in ipairs(g.members) do
            local b = bare(m.name)
            if needle ~= "" and b:lower():find(needle, 1, true) then
                hit = true
            end
            if b:lower() == needle then
                exact = true
            end
        end
        if hit then
            for i, m in ipairs(g.members) do
                local b = bare(m.name)
                local text = ns.UI.classColoured(m.name, m.class)
                if i > 1 or bare(m.name) ~= g.name then
                    text = "    " .. text .. dim(L["  alt of %s"]:format(short(g.name)))
                end
                rows[#rows + 1] = { name = b, text = text }
            end
        end
    end

    -- A name nobody has: a guest. Offered when nothing matches, or the
    -- text is two words (a whole name): not for every part of a name.
    return rows, needle ~= "" and not exact and (#rows == 0 or needle:find(" ", 1, true) ~= nil)
end

local function editorStatus(text)
    if editor then
        -- A refusal is an English key (Loot.BAD_TO...): shown as L[text].
        editor.error:SetText(text and L[text] or "")
    end
end

local function drawPicker()
    local f = editor
    if not f or not f.pick then
        return
    end

    local filter = f.filterBox:GetText() or ""
    local members, offerGuest = pickerRows(filter)
    local rows = {}
    if f.mode == "add" then
        rows[#rows + 1] = {
            cells = { dim(L["No one yet (Undistributed)"]) },
            selected = f.choice == nil,
            onClick = function()
                f.choice = nil
                drawPicker()
            end,
        }
    end
    for _, r in ipairs(members) do
        local name = r.name
        rows[#rows + 1] = {
            cells = { r.text },
            selected = f.choice == name,
            onClick = function()
                f.choice = name
                drawPicker()
            end,
        }
    end
    if offerGuest then
        local typed = ns.Store.clean((filter:match("^%s*(.-)%s*$")), 64)
        if typed ~= "" then
            rows[#rows + 1] = {
                cells = { S.hex.gold .. L["Use %s"]:format(typed) .. "|r" .. dim(L[" (not in the guild)"]) },
                selected = f.choice == typed,
                onClick = function()
                    f.choice = typed
                    drawPicker()
                end,
            }
        end
    end
    f.pick:SetRows(rows)
end

local function bossLabel(Sx, index)
    if index and index > 0 and Sx.bosses[index] then
        return Sx.bosses[index]
    end

    return L["Unknown"]
end

local function buildEditor()
    if editor then
        return editor
    end

    local f = CreateFrame("Frame", "InnominateLootEditor", UIParent, "BackdropTemplate")
    S.panel(f)
    f:SetSize(EDITOR_W, 400)
    f:SetPoint("CENTER")
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    table.insert(UISpecialFrames, "InnominateLootEditor")

    S.closeButton(f)

    f.title = S.heading(f, "", 16)
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    f.title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -34, -12)
    f.title:SetJustifyH("LEFT")
    f.title:SetWordWrap(false)

    f.sub = S.text(f, "", true)
    f.sub:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -38)
    f.sub:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -38)
    f.sub:SetWordWrap(true)

    f.itemLabel = S.text(f, L["Item"], true)
    f.itemBox = S.editBox(f, EDITOR_W - 28, 22, L["Shift-click an item here, or type its number"])
    f.itemBox:SetMaxLetters(120)
    f.bossLabel = S.text(f, L["Source"], true)
    f.bossBtn = S.button(f, "", EDITOR_W - 28, 22)
    f.pickLabel = S.text(f, L["Who got it"], true)
    f.filterBox = S.editBox(f, EDITOR_W - 28, 22, L["Type to find a name"])
    f.filterBox:SetMaxLetters(64)
    f.pick = ns.UI.newList(f)
    f.pick:SetColumns({ { fill = true } })
    f.reasonLabel = S.text(f, L["Reason (optional)"], true)
    f.reasonBox = S.editBox(f, EDITOR_W - 28, 22, L["Why?"])
    f.reasonBox:SetMaxLetters(ns.Config.limits.reason)
    f.error = S.text(f, "", false)
    f.error:SetTextColor(unpack(S.colour.olympus))
    f.error:SetWordWrap(true)

    f.save = S.button(f, L["Save"], 90, 22, "primary")
    f.cancel = S.button(f, CANCEL or L["Cancel"], 80, 22)
    f.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 12)
    f.save:SetPoint("RIGHT", f.cancel, "LEFT", -8, 0)
    f.cancel:SetScript("OnClick", function() f:Hide() end)

    f.filterBox:SetScript("OnTextChanged", function()
        drawPicker()
    end)
    f.itemBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    f.reasonBox:SetScript("OnEnterPressed", function() f.save:Click() end)
    f.bossBtn:SetScript("OnClick", function(self)
        local Sx = f.session
        if not Sx then
            return
        end

        local items = { { label = L["Unknown"], onClick = function() f.boss = 0 self:SetText(L["Unknown"]) end } }
        for i, name in ipairs(Sx.bosses) do
            items[#items + 1] = { label = name, onClick = function() f.boss = i self:SetText(name) end }
        end
        ns.UI.actionMenu(self, L["Source"], items)
    end)

    f.save:SetScript("OnClick", function()
        local mode, Sx = f.mode, f.session
        if not mode or not Sx then
            return
        end

        local reason = f.reasonBox:GetText() or ""
        local function finished(ok, why)
            if ok then
                f:Hide()
                T.report(true, TEXT.SAVED)
                forget()
                redraw()
            else
                editorStatus(why)
            end
        end

        editorStatus("")
        if mode == "recipient" then
            if not f.choice then
                return editorStatus(Loot.BAD_TO)
            end
            Loot.setRecipient(Sx.sid, f.ref, f.choice, reason, finished)
        elseif mode == "mark" then
            Loot.mark(Sx.sid, f.ref, f.state, reason, finished)
        elseif mode == "delete" then
            Loot.delete(Sx.sid, f.ref, reason, finished)
        elseif mode == "add" then
            Loot.addDrop(Sx.sid, { item = f.itemBox:GetText(), boss = f.boss, to = f.choice }, reason, finished)
        end
    end)

    -- A shift-clicked item goes into the item box while it has the
    -- keyboard, as the client's chat box takes it.
    local function insert(text)
        if f:IsShown() and f.mode == "add" and f.itemBox:HasFocus() and type(text) == "string" then
            f.itemBox:SetText(text)
        end
    end
    if hooksecurefunc then
        if ChatEdit_InsertLink then
            pcall(hooksecurefunc, "ChatEdit_InsertLink", insert)
        end
        if ChatFrameUtil and ChatFrameUtil.InsertLink then
            pcall(hooksecurefunc, ChatFrameUtil, "InsertLink", insert)
        end
    end

    editor = f

    return f
end

local TITLES = {
    recipient = ns.Lkey("Change who got it"),
    mark = ns.Lkey("Mark %s"),
    delete = ns.Lkey("Delete this entry"),
    add = ns.Lkey("Add a missed drop"),
}

--- Lay out the editor for a mode and show it. mode: "recipient", "mark"
--- (state d, b or r), "delete" or "add". Sx: the raid; d: the drop (not
--- for add).
function T.openEditor(mode, Sx, d, state)
    local f = buildEditor()
    f.mode, f.session, f.ref, f.state = mode, Sx, d and d.ref or nil, state
    f.choice, f.boss = nil, 0
    f.filterBox:SetText("")
    f.itemBox:SetText("")
    f.reasonBox:SetText("")
    editorStatus("")

    if mode == "mark" then
        f.title:SetText(L[TITLES.mark]:format(Loot.STATES[state]))
    else
        f.title:SetText(L[TITLES[mode]])
    end

    if mode == "add" then
        f.sub:SetText(Sx.title .. " · " .. stampText(Sx.created))
        f.bossBtn:SetText(L["Unknown"])
    else
        f.sub:SetText(Loot.itemName(d.item) .. " · " .. sideText(d))
    end

    local withPicker = mode == "recipient" or mode == "add"
    local y = -64
    local function place(frame, h, gap)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y)
        frame:Show()
        y = y - h - (gap or 6)
    end

    for _, w in ipairs({ f.itemLabel, f.itemBox, f.bossLabel, f.bossBtn, f.pickLabel, f.filterBox, f.pick.frame }) do
        w:Hide()
    end
    if mode == "add" then
        place(f.itemLabel, 12, 2)
        place(f.itemBox, 22)
        place(f.bossLabel, 12, 2)
        place(f.bossBtn, 22)
    end
    if withPicker then
        f.pickLabel:SetText(mode == "add" and L["Who got it, if anyone"] or L["Who got it"])
        place(f.pickLabel, 12, 2)
        place(f.filterBox, 22)
        f.pick.frame:ClearAllPoints()
        f.pick.frame:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y)
        f.pick.frame:SetSize(EDITOR_W - 28, mode == "add" and 110 or 168)
        f.pick.frame:Show()
        y = y - (mode == "add" and 110 or 168) - 6
    end
    place(f.reasonLabel, 12, 2)
    place(f.reasonBox, 22)
    f.error:ClearAllPoints()
    f.error:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y)
    f.error:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, y)
    f.error:SetHeight(28)
    y = y - 34

    f:SetHeight(-y + 40)
    if mode == "recipient" then
        f.choice = d.to
    end
    drawPicker()
    f:Show()
    f:Raise()

    return f
end

function T.editor()
    return editor
end

-- ---------------------------------------------------------------------
-- The right-click menu
-- ---------------------------------------------------------------------

local function toggleHistory(Sx, d)
    local key = Sx.sid .. "|" .. d.ref
    expanded = expanded ~= key and key or nil
    redraw()
end

local function editMenu(anchor, Sx, d)
    local why = blocked()
    local gone = d.deleted and "That entry is deleted." or nil
    local off = why or gone
    local tip = off and L[off]
    local items = {
        { label = L["Change who got it…"], disabled = off ~= nil, tip = tip, onClick = function() T.openEditor("recipient", Sx, d) end },
        { label = L["Disenchanted…"], disabled = off ~= nil, tip = tip, onClick = function() T.openEditor("mark", Sx, d, "d") end },
        { label = L["Banked…"], disabled = off ~= nil, tip = tip, onClick = function() T.openEditor("mark", Sx, d, "b") end },
        { label = L["Rotted…"], disabled = off ~= nil, tip = tip, onClick = function() T.openEditor("mark", Sx, d, "r") end },
        { label = L["Delete this entry…"], disabled = off ~= nil, tip = tip, onClick = function() T.openEditor("delete", Sx, d) end },
        { label = expanded == Sx.sid .. "|" .. d.ref and L["Hide history"] or L["Show history"],
            onClick = function() toggleHistory(Sx, d) end },
    }

    return ns.UI.actionMenu(anchor, Loot.itemName(d.item), items)
end

-- ---------------------------------------------------------------------
-- The rows
-- ---------------------------------------------------------------------

local DROP_COLUMNS = {
    { fill = true },
    { width = 100 },
    { width = 164 },
}
T.DROP_COLUMNS = DROP_COLUMNS

local LEFT_COLUMNS = {
    { width = 42 },
    { fill = true },
    { width = 34, justify = "RIGHT" },
}
T.LEFT_COLUMNS = LEFT_COLUMNS

local NAME_COLUMNS = {
    { fill = true },
    { width = 34, justify = "RIGHT" },
}
T.NAME_COLUMNS = NAME_COLUMNS

local LOG_COLUMNS = {
    { width = 96 },
    { width = 96 },
    { fill = true },
    { width = 130 },
}
T.LOG_COLUMNS = LOG_COLUMNS

local function historyRows(rows, d)
    if #d.audits == 0 then
        rows[#rows + 1] = { cells = { "    " .. dim(TEXT.NO_HISTORY) } }
        return
    end

    for _, z in ipairs(d.audits) do
        local text = auditText(z)
        rows[#rows + 1] = {
            cells = { "    " .. (z.flag and (S.hex.olympus .. text .. "|r") or dim(text)) },
            tooltip = function(tip)
                tip:SetText(auditText(z, true), 1, 1, 1, 1, true)
            end,
        }
    end
end

--- The drops of entries as rows: with the raid in the second column
--- (withRaid) for the player and item views.
local function dropRows(entries, withRaid, manage)
    local rows = {}
    for _, e in ipairs(entries) do
        local Sx, d = e.S, e.d
        local key = Sx.sid .. "|" .. d.ref
        local where
        if withRaid then
            where = dayText(Sx.created) .. " " .. (d.bossName or dim(TEXT.UNKNOWN))
        else
            where = d.bossName or dim(TEXT.UNKNOWN)
        end

        rows[#rows + 1] = {
            cells = { itemText(d.item), where, gotText(d) },
            selected = expanded == key,
            tooltip = dropTooltip(Sx, d, manage),
            onClick = function(_, button, frame)
                if button == "RightButton" and manage then
                    editMenu(frame or shown, Sx, d)
                else
                    toggleHistory(Sx, d)
                end
            end,
        }
        if expanded == key then
            historyRows(rows, d)
        end
    end

    return rows
end

-- ---------------------------------------------------------------------
-- The log
-- ---------------------------------------------------------------------

local function logRows()
    local since = period > 0 and (ns.now() - period * DAY) or nil
    local needle = (search or ""):lower():match("^%s*(.-)%s*$")
    local rows = {}
    for _, z in ipairs(Loot.log({ since = since })) do
        local text = auditText(z, true)
        local Sx = Loot.session(z.sid)
        local keep = show ~= "flagged" or z.flag ~= nil
        if show == "deleted" then
            keep = z.after.state == "x"
        end
        if keep and (needle == "" or text:lower():find(needle, 1, true) or (Sx and Sx.title:lower():find(needle, 1, true))) then
            local change
            if z.flag then
                change = S.hex.olympus .. Loot.itemName(z.item) .. ": " .. TEXT.FLAGGED:lower() .. "|r"
            elseif z.before then
                change = Loot.itemName(z.item) .. ": " .. sideText(z.before) .. " → " .. sideText(z.after)
            else
                change = L["%s: added, %s"]:format(Loot.itemName(z.item), sideText(z.after))
            end
            rows[#rows + 1] = {
                cells = { stampText(z.at), short(z.author), change, dim(z.reason or "") },
                tooltip = function(tip)
                    tip:SetText(auditText(z, true), 1, 1, 1, 1, true)
                    addLine(tip, (Sx and Sx.title or L["A raid you no longer have"]) .. (Sx and (" · " .. stampText(Sx.created)) or ""),
                        S.colour.dim, true)
                end,
            }
        end
    end

    return rows
end

-- ---------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------

local function bannerText()
    local st = Loot.status()
    if st.state == "idle" or st.state == "noguild" then
        return nil
    end
    if st.state == "recording" then
        local cur = Loot.current()
        local text = st.text
        if cur then
            text = ("%s %s: %d %s%s."):format(TEXT.RECORDING, cur.instanceName or "", cur.drops,
                plural(cur.drops, L["drop"], L["drops"]),
                cur.undistributed > 0 and L[", %d undistributed"]:format(cur.undistributed) or "")
        end
        if st.waiting then
            text = text .. " " .. L["Sent once the guild has answered."]
        end

        return S.hex.ok .. text .. "|r"
    end

    return S.hex.gold .. st.text .. "|r"
end

local function drawPill(pane)
    local st = Loot.status()
    local pill = pane.pill
    if st.state == "idle" or st.state == "noguild" then
        pill:Hide()
        pill.tip = nil

        return
    end

    if st.state == "recording" then
        pill:SetColour("ok")
        pill:SetText(TEXT.RECORDING)
    else
        pill:SetColour(st.state == "noright" and "olympus" or "gold")
        pill:SetText(TEXT.NOT_RECORDING)
    end
    pill.tip = st.text
    pill:Show()
end

local function thresholdLabel()
    return TEXT.RECORDS:format(Loot.QUALITY[ns.Config.lootThreshold()] or "?")
end

local function listLabel(items, key)
    for _, it in ipairs(items) do
        if it.key == key or it.days == key then
            return L[it.label]
        end
    end

    return "?"
end

local function pickFrom(list, idOf, kind)
    local want = picked[kind]
    for _, e in ipairs(list) do
        if idOf(e) == want then
            return e
        end
    end

    return list[1]
end

--- Fill the detail pane: title, two lines, optional action, the list.
local function drawDetail(detail, title, lines, rows, header, columns, action, dimmed)
    detail.title:SetText(title or "")
    for i, fs in ipairs(detail.lines) do
        fs:SetText(lines and lines[i] or "")
    end

    detail.add:SetShown(action ~= nil)
    if action then
        detail.add.tip = L[action.tip]
        detail.add:SetEnabled(action.enabled)
    end

    local top = action and LIST_TOP_ACTION or LIST_TOP
    detail.list.frame:ClearAllPoints()
    detail.list.frame:SetPoint("TOPLEFT", detail, "TOPLEFT", 0, top)
    detail.list.frame:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", 0, 0)

    detail.list:SetColumns(columns)
    local all = { { header = true, cells = header } }
    for _, r in ipairs(rows) do
        all[#all + 1] = r
    end
    detail.list:SetRows(all)
    detail.list.frame:SetAlpha(dimmed and DIM_ALPHA or 1)
end

local function sessionLines(Sx)
    local c = Sx.counts
    -- (A raid whose master looter never closed it, a day on, is over.)
    local over = Sx.closed or ns.now() - Sx.created > OPEN_FOR
    local first = L["%s · master looter %s · %s"]:format(ns.Time.format(Sx.created), short(Sx.looter),
        over and L["closed"] or L["open"])
    if Sx.vouchedBy then
        first = first .. " · " .. L["vouched for by %s"]:format(short(Sx.vouchedBy))
    end
    local parts = { plural(c.total, L["%d drop"], L["%d drops"]):format(c.total) }
    if c.distributed > 0 then
        parts[#parts + 1] = L["%d given out"]:format(c.distributed)
    end
    if c.undistributed > 0 then
        parts[#parts + 1] = L["%d undistributed"]:format(c.undistributed)
    end
    if c.other > 0 then
        parts[#parts + 1] = L["%d disenchanted, banked or rotted"]:format(c.other)
    end
    local second = table.concat(parts, ", ")
    if c.flagged > 0 then
        second = second .. S.hex.olympus .. L["; %d traded after leaving"]:format(c.flagged) .. "|r"
    end

    return { first, second }
end

local function emptyText(kind)
    if kind == "raids" then return TEXT.NO_RAIDS end
    if kind == "players" then return TEXT.NO_PLAYERS end
    if kind == "items" then return TEXT.NO_ITEMS end

    return TEXT.NO_LOG
end

local function drawMaster(pane, state)
    local m = currentModel()
    local manage = canEdit()
    local dimmed = state == "asking"
    local master, detail = pane.master, pane.detail

    local leftRows, current, entries = {}, nil, {}
    local title, lines, action, header, withRaid

    if view == "raids" then
        for _, r in ipairs(m.raids) do
            local Sx = r.S
            leftRows[#leftRows + 1] = {
                cells = { dayText(Sx.created), Sx.title, tostring(#r.list) },
                selected = false,
                sid = Sx.sid,
            }
        end
        current = pickFrom(m.raids, function(r) return r.S.sid end, "raids")
        if current then
            picked.raids = current.S.sid
            entries = current.list
            title, lines = current.S.title, sessionLines(current.S)
            action = {
                tip = blocked() or TEXT.ADD_TIP, enabled = manage,
                Sx = current.S,
            }
        end
        header, withRaid = { L["Item"], L["Source"], L["Got it"] }, false
    elseif view == "players" then
        local mine = bare(ns.Alts.myPlayer() or "")
        for _, p in ipairs(m.players) do
            leftRows[#leftRows + 1] = {
                cells = { nameText(p.name) .. (p.name == mine and dim(L[" (you)"]) or ""), tostring(#p.list) }, key = p.name,
            }
        end
        current = pickFrom(m.players, function(p) return p.name end, "players")
        if current then
            picked.players = current.name
            entries = current.list
            title = short(ns.Store.canonical(current.name))
            local chars = {}
            for c in pairs(current.chars) do
                chars[#chars + 1] = c
            end
            table.sort(chars)
            local raids = 0
            for _ in pairs(current.raids) do
                raids = raids + 1
            end
            local n = #current.list
            local got = n == 1 and (raids == 1 and L["%d item from %d raid"] or L["%d item from %d raids"])
                or (raids == 1 and L["%d items from %d raid"] or L["%d items from %d raids"])
            lines = {
                got:format(n, raids),
                #chars > 1 and L["Characters: %s"]:format(table.concat(chars, ", ")) or "",
            }
        end
        header, withRaid = { L["Item"], L["Raid"], L["Got it"] }, true
    else
        for _, it in ipairs(m.items) do
            leftRows[#leftRows + 1] = { cells = { itemText(it.id), tostring(#it.list) }, key = it.id }
        end
        current = pickFrom(m.items, function(it) return it.id end, "items")
        if current then
            picked.items = current.id
            entries = current.list
            title = Loot.itemName(current.id)
            local raids = 0
            for _ in pairs(current.raids) do
                raids = raids + 1
            end
            local n = #current.list
            local seen = n == 1 and (raids == 1 and L["%d drop in %d raid"] or L["%d drop in %d raids"])
                or (raids == 1 and L["%d drops in %d raid"] or L["%d drops in %d raids"])
            lines = {
                seen:format(n, raids),
                "",
            }
        end
        header, withRaid = { L["Item"], L["Raid"], L["Got it"] }, true
    end

    -- The left list.
    local columns = view == "raids" and LEFT_COLUMNS or NAME_COLUMNS
    master.list:SetColumns(columns)
    if #leftRows == 0 then
        local text = state == "asking" and TEXT.SO_FAR or emptyText(view)
        master.list:SetRows({ { cells = { dim(text) } } })
    else
        for _, r in ipairs(leftRows) do
            local key = r.sid or r.key
            r.selected = (view == "raids" and picked.raids == key) or (view == "players" and picked.players == key)
                or (view == "items" and picked.items == key)
            r.onClick = function()
                T.select(key)
            end
        end
        master.list:SetRows(leftRows)
    end
    master.list.frame:SetAlpha(dimmed and DIM_ALPHA or 1)

    -- The detail.
    detail.empty:SetShown(current == nil)
    detail.body:SetShown(current ~= nil)
    if not current then
        detail.empty:SetText(#leftRows == 0 and "" or TEXT.PICK)

        return
    end

    local rows = dropRows(entries, withRaid, manage)
    if #rows == 0 then
        rows[1] = { cells = { dim(TEXT.NO_DROPS) } }
    end
    if action then
        detail.add.Sx = action.Sx
    end
    drawDetail(detail, title, lines, rows, header, DROP_COLUMNS, action, dimmed)
end

local function drawLog(pane, state)
    local rows = logRows()
    local list = pane.log.list
    local all = { { header = true, cells = { L["When"], L["Who"], L["Change"], L["Why"] } } }
    for _, r in ipairs(rows) do
        all[#all + 1] = r
    end
    if #rows == 0 then
        all[2] = { cells = { dim(state == "asking" and TEXT.SO_FAR or TEXT.NO_LOG) } }
    end
    list:SetRows(all)
    list.frame:SetAlpha(state == "asking" and DIM_ALPHA or 1)
end

local function drawBanner(pane, state)
    local text
    if status and GetTime() < status.expires then
        text = (status.ok and S.hex.ok or S.hex.olympus) .. L[status.text] .. "|r"
    else
        status = nil
        text = bannerText()
        if state == "asking" then
            text = dim(TEXT.ASKING) .. (text and ("  " .. text) or "")
        end
    end

    pane.banner:SetText(text or "")
    pane.banner:SetShown(text ~= nil)
    pane.bannerOn = text ~= nil
end

local function layout(pane)
    local width = pane:GetWidth()
    local leftW = math.max(LEFT_MIN_W, math.min(LEFT_MAX_W, math.floor((tonumber(width) or 0) * LEFT_SHARE)))
    local topY = BANNER_Y - (pane.bannerOn and (BANNER_H + BODY_GAP) or 0)

    pane.body:ClearAllPoints()
    pane.body:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, topY)
    pane.body:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)

    local m = pane.master
    if m.leftW ~= leftW then
        m.leftW = leftW
        m.list.frame:SetWidth(leftW)
        pane.detail:ClearAllPoints()
        pane.detail:SetPoint("TOPLEFT", m, "TOPLEFT", leftW + DETAIL_GAP, 0)
        pane.detail:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", 0, 0)
    end
end

function T.leftWidth(w)
    return math.max(LEFT_MIN_W, math.min(LEFT_MAX_W, math.floor((tonumber(w) or 0) * LEFT_SHARE)))
end

local function showMessage(pane, text)
    for _, b in ipairs(pane.views) do
        b:Hide()
    end
    for _, w in ipairs(pane.filters) do
        w:Hide()
    end
    pane.body:Hide()
    pane.banner:Hide()
    pane.message:SetText(text)
    pane.message:Show()
end

refresh = function(pane)
    shown = pane

    if not ns.myGuild() then
        return showMessage(pane, TEXT.NOT_IN_GUILD)
    end

    local state = ns.Config.compared() and "ready" or "asking"
    local empty = state == "ready" and #Loot.sessions() == 0
    if empty then
        local text = TEXT.NONE_YET .. " " .. TEXT.HOW:format(Loot.QUALITY[ns.Config.lootThreshold()] or L["Rare"])
        local st = Loot.status()
        if st.text and st.state ~= "recording" and st.state ~= "idle" then
            text = text .. " " .. st.text
        end
        showMessage(pane, text)
        drawPill(pane)
        drawBanner(pane, state)

        return
    end

    pane.message:Hide()
    pane.body:Show()
    for _, b in ipairs(pane.views) do
        S.setSelected(b, b.key == view)
        b:Show()
    end
    for _, w in ipairs(pane.filters) do
        w:Show()
    end

    drawPill(pane)
    drawBanner(pane, state)
    layout(pane)

    pane.periodBtn:SetText(listLabel(PERIODS, period))
    pane.showBtn:SetText(listLabel(SHOWS, show))
    pane.thresholdBtn:SetText(thresholdLabel())
    pane.exportBtn:SetEnabled(true)
    if pane.searchBox:GetText() ~= search then
        pane.searchBox:SetText(search)
    end

    local logOn = view == "log"
    pane.log:SetShown(logOn)
    pane.master:SetShown(not logOn)
    if logOn then
        drawLog(pane, state)
    else
        drawMaster(pane, state)
    end

end

-- ---------------------------------------------------------------------
-- Controls
-- ---------------------------------------------------------------------

function T.report(ok, text)
    -- text: shown as L[text] (a refusal is an English key: Loot.NOT_READY...).
    status = { ok = ok, text = text, expires = GetTime() + (ok and SHOW_SAVED or SHOW_FAILED) }
    if not ok then
        ns.print(L[text], ns.C.warn)
    end
    redraw()
end

local function menuOf(anchor, title, items, current, apply)
    local out = {}
    for _, it in ipairs(items) do
        local key = it.key or it.days
        out[#out + 1] = {
            label = (key == current and "• " or "") .. L[it.label],
            tip = it.tip and L[it.tip],
            onClick = function() apply(key) end,
        }
    end

    return ns.UI.actionMenu(anchor, title, out)
end

local function thresholdMenu(anchor)
    local can = canEdit()
    local why = L[blocked() or TEXT.THRESHOLD_NOTE]
    local current = ns.Config.lootThreshold()
    local items = {}
    for _, q in ipairs(THRESHOLDS) do
        items[#items + 1] = {
            label = (q == current and "• " or "") .. L["%s and better"]:format(Loot.QUALITY[q]),
            disabled = not can, tip = (not can) and why or nil,
            onClick = function()
                Loot.setThreshold(q, function(ok, reason)
                    T.report(ok, ok and L["Now recording %s and better."]:format(Loot.QUALITY[q]) or reason)
                end)
            end,
        }
    end

    return ns.UI.actionMenu(anchor, L["Records"], items)
end

function T.view()
    return view
end

function T.setView(key)
    for _, v in ipairs(VIEWS) do
        if v.key == key then
            view = key
            redraw()
        end
    end
end

function T.search()
    return search
end

function T.setSearch(text)
    search = type(text) == "string" and text or ""
    forget()
    redraw()
end

function T.period()
    return period
end

function T.setPeriod(days)
    for _, p in ipairs(PERIODS) do
        if p.days == days then
            period = days
            forget()
            redraw()
        end
    end
end

function T.show()
    return show
end

function T.setShow(key)
    for _, s in ipairs(SHOWS) do
        if s.key == key then
            show = key
            forget()
            redraw()
        end
    end
end

--- Pick a raid (its session id), a player (their name) or an item (its
--- number) in the view shown, as a click on it does.
function T.select(key)
    if view == "raids" then
        picked.raids = key
    elseif view == "players" then
        picked.players = key
    elseif view == "items" then
        picked.items = key
    end
    redraw()
end

function T.selected()
    return picked[view]
end

function T.expanded()
    return expanded
end

--- Show a drop's history (or hide it), as a click on it does.
function T.expand(sid, ref)
    expanded = sid and (sid .. "|" .. ref) or nil
    redraw()
end

function T.status()
    return status
end

function T.clearStatus()
    status = nil
end

-- ---------------------------------------------------------------------
-- The export window
-- ---------------------------------------------------------------------

local exporter

local EXPORT_RANGES = {
    { key = "raid",  label = ns.Lkey("This raid") },
    { key = "month", label = ns.Lkey("Last 30 days") },
    { key = "all",   label = ns.Lkey("All 180 days") },
}
local export = { range = "all" }

local function exportOptions()
    if export.range == "raid" and export.sid then
        return { sid = export.sid }
    elseif export.range == "month" then
        return { since = ns.now() - 30 * DAY }
    end

    return {}
end

local function fillExport()
    local w = exporter
    if not w then
        return
    end

    Loot.forget()
    local text, info = Loot.export(exportOptions())
    w.payload = text
    w.edit:SetText(text)
    ns.Skin.scrollTo(w.scroll, 0)

    local summary = plural(info.rows, L["%d row"], L["%d rows"]):format(info.rows)
    if info.left > 0 then
        summary = summary .. plural(info.left, L[", %d left out (no one got it)"],
            L[", %d left out (no one got them)"]):format(info.left)
    end
    w.summary:SetText(summary)
    local note = ""
    if (info.changed or 0) > 0 then
        note = plural(info.changed,
            L["%d drop was given to someone new (Response: \"was ...\"). Already imported? Remove the old award on the site."],
            L["%d drops were given to someone new (Response: \"was ...\"). Already imported? Remove the old award on the site."]
        ):format(info.changed)
    end
    if info.nameless > 0 then
        note = (note ~= "" and note .. " " or "") .. plural(info.nameless,
            L["%d item has no name yet (the game hasn't loaded it): they are exported as Item <number>. Reopen this after hovering them."],
            L["%d items have no name yet (the game hasn't loaded them): they are exported as Item <number>. Reopen this after hovering them."]
        ):format(info.nameless)
    end
    w.note:SetText(note)
    for _, b in ipairs(w.ranges) do
        S.setSelected(b, b.key == export.range)
        b:SetEnabled(b.key ~= "raid" or export.sid ~= nil)
    end
end

local function buildExport()
    if exporter then
        return exporter
    end

    local w = CreateFrame("Frame", "InnominateLootExportFrame", UIParent, "BackdropTemplate")
    S.panel(w)
    w:SetSize(640, 460)
    w:SetPoint("CENTER")
    w:SetFrameStrata("DIALOG")
    w:SetToplevel(true)
    w:SetClampedToScreen(true)
    w:SetMovable(true)
    w:EnableMouse(true)
    w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", w.StartMoving)
    w:SetScript("OnDragStop", w.StopMovingOrSizing)
    w:Hide()
    table.insert(UISpecialFrames, "InnominateLootExportFrame")

    local HEADER_H = 40
    local band = w:CreateTexture(nil, "BACKGROUND", nil, 1)
    band:SetPoint("TOPLEFT", w, "TOPLEFT", 1, -1)
    band:SetPoint("TOPRIGHT", w, "TOPRIGHT", -1, -1)
    band:SetHeight(HEADER_H - 1)
    S.gradient(band, S.colour.gold, 0.14, 0.02)

    local close = S.closeButton(w)
    close:ClearAllPoints()
    close:SetPoint("RIGHT", w, "TOPRIGHT", -10, -HEADER_H / 2)

    local title = S.heading(w, L["Export loot to the website"], 18)
    title:SetPoint("LEFT", w, "TOPLEFT", 16, -HEADER_H / 2)

    local rule = S.rule(w)
    rule:SetPoint("TOPLEFT", w, "TOPLEFT", 1, -HEADER_H)
    rule:SetPoint("TOPRIGHT", w, "TOPRIGHT", -1, -HEADER_H)

    w.ranges = {}
    local x = 14
    for _, r in ipairs(EXPORT_RANGES) do
        local b = S.button(w, L[r.label], 96, 22)
        b:SetPoint("TOPLEFT", w, "TOPLEFT", x, -(HEADER_H + 10))
        b.key = r.key
        b:SetScript("OnClick", function(self)
            export.range = self.key
            fillExport()
        end)
        w.ranges[#w.ranges + 1] = b
        x = x + 100
    end

    w.summary = S.text(w, "", false, "GameFontHighlight")
    w.summary:SetPoint("TOPLEFT", w, "TOPLEFT", 14, -(HEADER_H + 40))
    w.summary:SetPoint("TOPRIGHT", w, "TOPRIGHT", -14, -(HEADER_H + 40))

    w.note = S.text(w, "", true)
    w.note:SetPoint("TOPLEFT", w.summary, "BOTTOMLEFT", 0, -4)
    w.note:SetPoint("TOPRIGHT", w.summary, "BOTTOMRIGHT", 0, -4)

    local box = CreateFrame("Frame", nil, w, "BackdropTemplate")
    S.panel(box, true)
    box:SetPoint("TOPLEFT", w, "TOPLEFT", 12, -(HEADER_H + 82))
    box:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -12, 44)

    local scroll = CreateFrame("ScrollFrame", "InnominateLootExportScroll", w)
    scroll:SetPoint("TOPLEFT", box, "TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -(S.SCROLL_BAR_W + 12), 6)
    scroll:SetFrameLevel(box:GetFrameLevel() + 1)
    scroll.offset = 0

    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(ChatFontNormal)
    edit:SetMaxLetters(0)
    edit:SetWidth(580)
    edit:SetScript("OnEscapePressed", function() w:Hide() end)
    edit:SetScript("OnTextChanged", function(self, byUser)
        if byUser and w.payload then
            self:SetText(w.payload)
            self:HighlightText()
        end
    end)
    scroll:SetScrollChild(edit)
    scroll.child = edit
    w.edit, w.scroll = edit, scroll

    local bar = S.scrollBar(box, scroll)
    bar:SetPoint("TOPRIGHT", box, "TOPRIGHT", -4, -6)
    bar:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -4, 6)
    w.bar = bar
    scroll:SetScript("OnSizeChanged", function(_, width)
        edit:SetWidth(math.max(1, width))
        bar:Sync()
    end)
    scroll:SetScript("OnScrollRangeChanged", function() bar:Sync() end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        S.scrollTo(self, S.scrollOffset(self) - (tonumber(delta) or 0) * S.SCROLL_STEP)
    end)

    local closeBtn = S.button(w, L["Close"], 80, 22)
    closeBtn:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -12, 12)
    closeBtn:SetScript("OnClick", function() w:Hide() end)

    local again = S.button(w, L["Select all"], 90, 22, "primary")
    again:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
    again:SetScript("OnClick", function()
        edit:SetFocus()
        edit:HighlightText()
    end)

    local hint = S.text(w, L["Select all, copy (Ctrl+C), and paste it into the site's Admin > Loot import."], true)
    hint:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 14, 18)
    hint:SetPoint("BOTTOMRIGHT", again, "BOTTOMLEFT", -10, 6)

    exporter = w

    return w
end

--- Open the export window (the raid shown, when there is one, is a
--- choice).
function T.openExport(range)
    local w = buildExport()
    export.sid = view == "raids" and picked.raids or nil
    export.range = range or ((view == "raids" and export.sid) and "raid" or "all")
    fillExport()
    w:Show()
    w:Raise()
    w.edit:SetFocus()
    w.edit:HighlightText()

    return w
end

function T.exporter()
    return exporter
end

-- ---------------------------------------------------------------------
-- Building the pane
-- ---------------------------------------------------------------------

local function tipButton(parent, text, w, variant)
    local b = S.button(parent, text, w, BUTTON_H, variant)
    if b.SetMotionScriptsWhileDisabled then
        b:SetMotionScriptsWhileDisabled(true)
    end
    b:HookScript("OnEnter", function(self)
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    return b
end

local function buildMaster(pane)
    local m = CreateFrame("Frame", nil, pane.body)
    m:SetAllPoints(pane.body)
    pane.master = m

    m.list = ns.UI.newList(m)
    m.list.frame:SetPoint("TOPLEFT", m, "TOPLEFT", 0, 0)
    m.list.frame:SetPoint("BOTTOMLEFT", m, "BOTTOMLEFT", 0, 0)
    m.list.frame:SetWidth(LEFT_MIN_W)
    m.list:SetColumns(LEFT_COLUMNS)

    local detail = CreateFrame("Frame", nil, m)
    pane.detail = detail

    detail.empty = S.text(detail, "", true, "GameFontHighlight")
    detail.empty:SetPoint("TOPLEFT", detail, "TOPLEFT", 2, -4)
    detail.empty:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -2, -4)

    local body = CreateFrame("Frame", nil, detail)
    body:SetAllPoints(detail)
    detail.body = body

    detail.title = S.heading(body, "", 14)
    detail.title:SetPoint("TOPLEFT", body, "TOPLEFT", 2, TITLE_Y)
    detail.title:SetPoint("TOPRIGHT", body, "TOPRIGHT", -2, TITLE_Y)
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

    detail.add = tipButton(body, TEXT.ADD, ADD_W + 20, "primary")
    detail.add:SetPoint("TOPLEFT", body, "TOPLEFT", 0, ACTION_Y)
    detail.add:SetScript("OnClick", function(self)
        if self.Sx and canEdit() then
            T.openEditor("add", self.Sx)
        end
    end)

    detail.list = ns.UI.newList(body)
    detail.list:SetColumns(DROP_COLUMNS)
    detail.list.frame:SetPoint("TOPLEFT", body, "TOPLEFT", 0, LIST_TOP)
    detail.list.frame:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)

    detail.add:Hide()
end

local function buildLog(pane)
    local l = CreateFrame("Frame", nil, pane.body)
    l:SetAllPoints(pane.body)
    pane.log = l

    l.list = ns.UI.newList(l)
    l.list.frame:SetAllPoints(l)
    l.list:SetColumns(LOG_COLUMNS)
    l:Hide()
end

local function build(pane)
    shown = pane

    pane.views = {}
    for i, v in ipairs(VIEWS) do
        local b = S.button(pane, L[v.label], VIEW_W, VIEW_H)
        b:SetPoint("TOPLEFT", pane, "TOPLEFT", (i - 1) * (VIEW_W + VIEW_GAP), 0)
        b.key = v.key
        b:SetScript("OnClick", function(self)
            T.setView(self.key)
        end)
        pane.views[i] = b
    end

    pane.pill = S.pill(pane, "", "ok")
    pane.pill:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -3)
    pane.pill:EnableMouse(true)
    pane.pill:SetScript("OnEnter", function(self)
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
            GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    pane.pill:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pane.pill:Hide()

    -- Filters.
    pane.filters = {}
    pane.searchBox = S.editBox(pane, SEARCH_W, FILTER_H, TEXT.SEARCH)
    pane.searchBox:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, FILTER_Y)
    pane.searchBox:SetMaxLetters(40)
    pane.searchBox:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        if text ~= search then
            search = text
            forget()
            redraw()
        end
    end)
    pane.searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    pane.searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    pane.filters[#pane.filters + 1] = pane.searchBox

    pane.periodBtn = S.button(pane, "", PERIOD_W, FILTER_H)
    pane.periodBtn:SetPoint("LEFT", pane.searchBox, "RIGHT", 4, 0)
    pane.periodBtn:SetScript("OnClick", function(self)
        menuOf(self, L["Period"], PERIODS, period, function(days) T.setPeriod(days) end)
    end)
    pane.filters[#pane.filters + 1] = pane.periodBtn

    pane.showBtn = tipButton(pane, "", SHOW_W, "plain")
    pane.showBtn:SetPoint("LEFT", pane.periodBtn, "RIGHT", 4, 0)
    pane.showBtn:SetScript("OnClick", function(self)
        menuOf(self, L["Show"], SHOWS, show, function(key) T.setShow(key) end)
    end)
    pane.filters[#pane.filters + 1] = pane.showBtn

    pane.exportBtn = tipButton(pane, TEXT.EXPORT, EXPORT_W, "plain")
    pane.exportBtn:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, FILTER_Y)
    pane.exportBtn.tip = TEXT.EXPORT_TIP
    pane.exportBtn:SetScript("OnClick", function() T.openExport() end)
    pane.filters[#pane.filters + 1] = pane.exportBtn

    pane.thresholdBtn = tipButton(pane, "", THRESHOLD_W, "plain")
    pane.thresholdBtn:SetPoint("RIGHT", pane.exportBtn, "LEFT", -4, 0)
    pane.thresholdBtn.tip = TEXT.THRESHOLD_TIP
    pane.thresholdBtn:SetScript("OnClick", function(self) thresholdMenu(self) end)
    pane.filters[#pane.filters + 1] = pane.thresholdBtn

    -- The line under the filters: why we aren't recording, or what is.
    pane.banner = S.text(pane, "", true)
    pane.banner:SetPoint("TOPLEFT", pane, "TOPLEFT", 2, BANNER_Y)
    pane.banner:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -2, BANNER_Y)
    pane.banner:SetWordWrap(false)
    pane.banner:Hide()

    pane.message = S.text(pane, "", true, "GameFontHighlight")
    pane.message:SetPoint("LEFT", pane, "LEFT", 30, 20)
    pane.message:SetPoint("RIGHT", pane, "RIGHT", -30, 20)
    pane.message:SetJustifyH("CENTER")
    pane.message:Hide()

    pane.body = CreateFrame("Frame", nil, pane)
    pane.body:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, BANNER_Y)
    pane.body:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)

    buildMaster(pane)
    buildLog(pane)

    pane:SetScript("OnSizeChanged", function(self)
        if self.body then
            layout(self)
        end
    end)
end

-- Something changed: worked out again, and drawn again if on screen.
ns.onChange(function()
    forget()
    if ns.UI.currentTab() == "loot" then
        redraw()
    end
end)

-- An item's name arrived from the game.
local namesQueued = false
local function namesCame()
    if ns.UI.currentTab() ~= "loot" then
        if next(cache) then cache = {} end
        return
    end
    if namesQueued then
        return
    end

    namesQueued = true
    C_Timer.After(0.5, function()
        namesQueued = false
        forget()
        if ns.UI.currentTab() == "loot" then
            redraw()
        end
    end)
end
ns.onIfExists("GET_ITEM_INFO_RECEIVED", namesCame)
ns.onIfExists("ITEM_DATA_LOAD_RESULT", namesCame)

-- /fg loot opens this tab: UI.lua's TAB_COMMANDS names it.

T.build, T.refresh = build, function(pane) return refresh(pane) end
T.model = currentModel

-- Everyone's tab: no shown().
T.tab = {
    id      = "loot",
    label   = "Historia rozdanych lupow",
    short   = "Loot",
    group   = "raids",
    icon    = "Interface\\Icons\\INV_Misc_Bag_10",
    order   = 12,
    build   = build,
    refresh = refresh,
}
-- Usunieto pozycje Historia rozdanych lupow z menu.
-- Silnik Loot.lua pozostaje zaladowany dla pozostalych mechanizmow addonu.

-- FULL v1.0.1: restore the raid loot history navigation.
-- History UI intentionally not registered; Loot backend retained.
