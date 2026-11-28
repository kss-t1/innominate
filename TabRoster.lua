--[[---------------------------------------------------------------------
  Guild Roster tab — every guild member with their role, and the place
  to set your own.

  Roles live in Config's shared copy, which every client running the
  addon keeps and syncs. This tab only shows them and asks Config to
  change one; Config answers at once, saved or refused, and the change
  goes to everyone online with the addon. The click still reports on a
  status line, so a refusal is never mistaken for a save.

  Who may do what is Store.can's call: your own role ("setOwn") is the
  row of buttons at the top; someone else's ("editOthers") is a click on
  their row. Config checks both again, as does every client the change
  reaches, so the checks here only decide what to offer.

  Only the latest change owns the status line (an officer working down
  the roster). An earlier one's failure is still never dropped: it stays
  on the line under the latest and goes to chat, as does any failure
  that arrives while the line is not on screen.

  The counts line counts what the offline and search filters leave, not
  the role filter: filtered by role it would read "Tanks 4 · Healers 0 ·
  DPS 0", which says nothing the list does not.

  ALTS (2.0)

  The guild's alt links (Alts.lua) show on the rows, dimly after the
  name: a linked alt says whose it is ("alt of Mirelle Hart"), its main
  how many it has ("+2 alts"), and the tooltip of either lists the
  player's characters. Only a link both ends agree on counts (Alts'
  rule), so a character naming a main that doesn't list it (a forged
  claim, or a link still settling) shows nothing.

  "Mains only" folds each linked alt into its main: one row per player,
  online when any of their characters is (the zone cell then says which:
  "Durotar · on Ostrik Fell"), and found by a search for any of their
  characters' names. It is saved, as Show offline is.

  YOUR CHARACTERS (the button on the counts line, or /fg alts) opens
  a card over the list: this WoW account's characters in this guild, from
  the account's own list (Alts.mine), so it is right before any link has
  settled. It says which is the main, whether each link has settled and,
  if not, whose login it waits for ("waiting for Mirelle Hart to log
  in"), and offers Make main (Alts.setMain) on the others, after a yes: a
  new main settles every link again as each character logs in. Each
  line's tooltip says all of it, and whose alt it is, in case the line is
  cut.

  LAYOUT

  Everything fits the window's narrowest pane (606 x 410) and uses the
  room when the window is bigger. The name column is NAME_W there, room
  for a name and its cue, and takes half of the width past it in steps
  of NAME_STEP (up to NAME_MAX); the zone column takes the rest. The
  search box grows from SEARCH_W to SEARCH_MAX. The card shows as many
  characters as leave the list LIST_MIN_H, and scrolls the rest.
-----------------------------------------------------------------------]]

local _, ns = ...
local L = ns.L

local S = ns.Skin

-- Role icon, Class icon, Name, Level, Rank, Role, GS, Zone.
-- Class icons use a standard WoW UI atlas without any extra image assets.
-- The
-- name column's width follows the pane (fitColumns, see LAYOUT above);
-- the zone fills what is left.
local NAME_W, NAME_MAX, NAME_STEP = 170, 260, 10

local function columnsFor(nameWidth)
    return {
        S.ROLE_COLUMN,
        { width = 23, justify = "CENTER" },
        { width = nameWidth },
        { width = 40, justify = "CENTER" },
        { width = 102 },
        { width = 70 },
        { width = 64, justify = "CENTER" }, -- INNOMINATE GS (standalone)
        { fill = true },
    }
end

-- The pane's width at the window's narrowest (780 x 500), which NAME_W
-- and SEARCH_W are sized for.
local NARROW_W = 606

-- The search box, at the narrowest and at the most, and its placeholder
-- (the Skin's, shown while it is empty).
local SEARCH_W, SEARCH_MAX = 110, 180
local SEARCH_HINT = ns.Lkey("Search names")

-- Where the list starts, under the three rows of controls (and the card,
-- when it is open, CARD_GAP above it).
-- Reserve a separate row for guild invitations below the class/level filters.
local LIST_TOP = 92

-- The "Your role" buttons. "-" is no role, the tag's own spelling of it.
local OWN_ROLES = {
    { key = "T", label = ns.Lkey("Tank") },
    { key = "H", label = ns.Lkey("Healer") },
    { key = "D", label = ns.Lkey("DPS") },
    { key = "-", label = ns.Lkey("None") },
}

-- Sortable columns, by their place in the columns, and how each compares
-- two members. desc: the order a first click gives (highest level, and
-- the Guild Master, first). Ties fall back to the name.
local SORTS = {
    [2] = { key = "class", label = "KL" },
    [3] = { key = "name",  label = ns.Lkey("Name") },
    [4] = { key = "level", label = ns.Lkey("Level"), desc = true },
    [5] = { key = "rank",  label = ns.Lkey("Rank") },
    [6] = { key = "role",  label = ns.Lkey("Role") },
    [7] = { key = "gs",    label = "GS", desc = true },
    [8] = { key = "zone",  label = ns.Lkey("Zone") },
}
local SORT_BY_KEY = {}
for col, s in pairs(SORTS) do
    s.col = col
    SORT_BY_KEY[s.key] = s
end

local ARROW_UP   = "|TInterface\\Buttons\\Arrow-Up-Up:12:12:0:-2|t"
local ARROW_DOWN = "|TInterface\\Buttons\\Arrow-Down-Up:12:12:0:2|t"

local ROLE_FILTERS = {
    { key = "all",  label = ns.Lkey("All"),     width = 69 },
    { key = "T",    label = ns.Lkey("Tank"),    width = 52 },
    { key = "H",    label = ns.Lkey("Healer"),  width = 56 },
    { key = "D",    label = ns.Lkey("DPS"),     width = 44 },
    { key = "none", label = ns.Lkey("No role"), width = 62 },
}

-- Graphic role buttons use the same game atlas and cells as ForeverGuild.
local ROLE_ART = "Interface\\LFGFrame\\UI-LFG-ICON-ROLES"
local ROLE_ART_CELL = { T = {0,1}, H = {1,0}, D = {1,1} }
local function addRoleArt(button, key)
    local cell = ROLE_ART_CELL[key]
    if not cell then return end
    local art = button:CreateTexture(nil, "OVERLAY")
    art:SetSize(20, 20)
    art:SetPoint("CENTER")
    art:SetTexture(ROLE_ART)
    local unit = 67 / 256
    art:SetTexCoord(cell[1]*unit, (cell[1]+1)*unit, cell[2]*unit, (cell[2]+1)*unit)
    button.roleArt = art
    button.label:SetText("")
end

local CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local CLASS_LABELS = { WARRIOR="Warrior", PALADIN="Paladin", HUNTER="Hunter", ROGUE="Rogue", PRIEST="Priest", SHAMAN="Shaman", MAGE="Mage", WARLOCK="Warlock", DRUID="Druid" }
local CLASS_COORDS = {
    WARRIOR={0,.25,0,.25}, MAGE={.25,.5,0,.25}, ROGUE={.5,.75,0,.25}, DRUID={.75,1,0,.25},
    HUNTER={0,.25,.25,.5}, SHAMAN={.25,.5,.25,.5}, PRIEST={.5,.75,.25,.5}, WARLOCK={.75,1,.25,.5},
    PALADIN={0,.25,.5,.75},
}
local CLASS_ATLAS = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"
local LEVEL_FILTERS = {
    { id="all", label="Wszystkie poziomy" },
    { id="1-9", label="Poziom 1-9", low=1, high=9 },
    { id="10-19", label="Poziom 10-19", low=10, high=19 },
    { id="20-29", label="Poziom 20-29", low=20, high=29 },
    { id="30-39", label="Poziom 30-39", low=30, high=39 },
    { id="40-49", label="Poziom 40-49", low=40, high=49 },
    { id="50-59", label="Poziom 50-59", low=50, high=59 },
    { id="60", label="Poziom 60", low=60, high=60 },
}
local ONLINE_FILTERS = {
    { id="all", label="Wszyscy" },
    { id="online", label="Online" },
    { id="offline", label="Offline" },
}

local function classIconString(class)
    class = type(class) == "string" and class:upper() or ""
    local t = (CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]) or CLASS_COORDS[class]
    if not t then return "" end
    -- WoW font-string inline texture markup accepts atlas pixel cropping.
    return ("|T%s:15:15:0:0:256:256:%d:%d:%d:%d|t"):format(CLASS_ATLAS,
        math.floor(t[1]*256), math.floor(t[2]*256), math.floor(t[3]*256), math.floor(t[4]*256))
end

local FAILED  = ns.Lkey("The role couldn't be saved.")

-- How long a result stays on the status line, in seconds. A failure
-- stays longer: it is the one the player has to act on.
local SHOW_SAVED  = 5
local SHOW_FAILED = 60

-- How long a saved role is shown over a roster that hasn't caught up.
-- Normally the roster moves within seconds and ends it sooner; this only
-- bounds a write the roster never reflects.
local HOLD_SAVED = 60

-- The status line's two lines, beside the role buttons and above the
-- filter row.
local STATUS_HEIGHT = 26

-- A "Your role" button that can't be clicked, faded.
local DISABLED_ALPHA = 0.45

-- Your characters: the toggle's width; the card's rows, and what the
-- card has round them (its title, the note line under the rows and its
-- bottom padding); the gap to the list under it, which keeps at least
-- LIST_MIN_H (six rows and its insets) however many characters there are.
local CHARS_W     = 110
local CHAR_ROW_H  = 20
local NOTE_H      = 16
local CARD_CHROME = 26 + NOTE_H + 8
local CARD_GAP    = 6
local LIST_MIN_H  = 6 * S.ROW_HEIGHT + S.LIST_INSET

-- A character's line in the card: the name, the level, then its pill and
-- what it waits for, and Make main at the right.
local CHAR_PAD, CHAR_NAME_W, CHAR_LEVEL_W = 6, 170, 30
local MAKE_W = 164

-- How long Make main's result stays on the card's note line.
local SHOW_MAIN = 10

-- Marked keys (ns.Lkey), translated where they are shown (L[...]).
local CHARS_TIP = ns.Lkey("This WoW account's characters in the guild: which is your main, and whether each one's alt link has settled. A character on another WoW account is another player.")
local MAINS_TIP = ns.Lkey("One row per player: each linked alt is folded into its main, which says how many it has and where the player is.")
local MAKE_TIP = ns.Lkey("Your characters' alt links settle again as each one logs in.")
local NOTE_DEFAULT = ns.Lkey("A character shows here once you've logged in on it with the addon.")
local NOTE_ASKING  = ns.Lkey("Asking the guild for its copy: links may still change.")
local NONE_YET     = ns.Lkey("None of this account's characters is known in this guild yet.")
local MAIN_FAILED  = ns.Lkey("That character couldn't be made your main.")

-- Filters, for this session.
local roleFilter = "all"
local query      = ""
local classFilter = "all"
local levelFilter = "all"
local onlineFilter = "all"

local function filterDef(defs, id)
    for _, def in ipairs(defs) do
        if def.id == id then return def end
    end
    return defs[1]
end

local function paintClassButton(button, selected)
    if not button then return end
    if button.selectedShade then
        button.selectedShade:SetShown(selected and true or false)
    end
    for _, edge in ipairs(button.selectedEdges or {}) do
        edge:Hide()
    end
    if button.classIcon then
        button.classIcon:SetAlpha(selected and 1 or 0.7)
    end
end

-- The latest role change asked for from this tab: { op, id, pending,
-- ok, reason, expires }. Only the latest owns the status line, so an
-- answer to an earlier click arriving late cannot overwrite it.
local status
local lastRequest = 0

-- The newest change on its way per member: [fullName] = { id, role }.
-- An answer to an older one for the same member is moot: a later click
-- took it back.
local pending = {}

-- Roles saved from here that the roster hasn't caught up with yet:
-- [fullName] = { role, was = the stored role when the answer came,
-- expires }.
local held = {}

-- The latest failure of a change that no longer owned the status line
-- when its answer came: { target, reason, expires }.
local lastFailure

-- The pane, and whether its last refresh showed the status line (not an
-- explanation in its place): together, whether a failure is seen there.
local rosterPane

-- 1.9.20: Guild Roster is a deliberately relaxed display. Data in the
-- authoritative Store remains current for permission checks; this tab may
-- display online/ranks/new members up to 60 seconds late. No private ticker.
local ROSTER_VIEW_INTERVAL = 60
local viewCache = { painted = false, dirty = true, at = -math.huge, generation = 0 }
local function invalidateRosterView()
    viewCache.generation = viewCache.generation + 1
    viewCache.dirty = true
end
ns.Roster = ns.Roster or {}
ns.Roster.invalidateView = invalidateRosterView
ns.Roster.viewInterval = ROSTER_VIEW_INTERVAL

local statusShown = false

-- Is the Your characters card open (this session: /fg alts opens
-- it), and the latest Make main's result for its note line: { text, ok,
-- expires }.
local charactersShown = false
local charStatus

-- ---------------------------------------------------------------------
-- Saving a role
-- ---------------------------------------------------------------------

local function roleOf(key)
    return key ~= "-" and key or nil
end

local function redraw()
    invalidateRosterView()
    if ns.UI.refresh then
        ns.UI.refresh()
    end
end

--- A role saved from here for name that the roster hasn't caught up
--- with: true and the role while it holds, else false. It ends as soon
--- as the stored role moves off what it was when the answer came (to
--- the saved role, or to someone else's later change), or on expiry.
local function heldRole(name, stored)
    local h = held[name]
    if not h then
        return false
    end

    if stored ~= h.was or GetTime() >= h.expires then
        held[name] = nil

        return false
    end

    return true, h.role
end

--- The role to show for a member: one just saved, else the stored one.
--- Second value: whether it is known (stored roles may not be yet).
local function shownRole(name, stored, known)
    local holding, saved = heldRole(name, stored)
    if holding then
        return saved, true
    end

    return stored, known
end

local function failureText(name, reason)
    local why = reason or L[FAILED]
    if name == ns.me() then
        return L["Your role wasn't saved: %s"]:format(why)
    end

    return L["%s's role wasn't saved: %s"]:format(ns.shortName(name), why)
end

--- Would a failure answered now be seen on the status line?
local function onScreen()
    return statusShown and rosterPane ~= nil and rosterPane:IsVisible() and true or false
end

--- Would giving name this role change nothing? Measured against the
--- change already on its way for them, if there is one, so a second
--- click can take back the first; else against what is shown.
local function unchanged(name, role)
    local p = pending[name]
    if p then
        return p.role == role
    end

    local shown, known = shownRole(name, ns.Store.tagOf(name).role, ns.Store.source() ~= "none")

    -- Unknown roles (nothing shared yet) are never "the same".
    return known and shown == role
end

--- An answer to request id, for op.
local function finish(id, op, ok, reason)
    local name = op.target

    local p = pending[name]
    if not p or p.id ~= id then
        return
    end
    pending[name] = nil

    if ok then
        local was = ns.Store.tagOf(name).role
        held[name] = (was ~= op.role) and { role = op.role, was = was, expires = GetTime() + HOLD_SAVED } or nil
    end

    local current = status ~= nil and status.id == id
    if current then
        status.pending = false
        status.ok      = ok and true or false
        status.reason  = reason
        status.expires = GetTime() + (ok and SHOW_SAVED or SHOW_FAILED)
    elseif not ok then
        -- A later click (for someone else) has the line: keep this one
        -- under it, or "Saved Jaina's role." would be all an editor saw
        -- after Thrall's failed.
        lastFailure = { target = name, reason = reason, expires = GetTime() + SHOW_FAILED }
    end

    -- Chat keeps what the line can't: a second superseded failure, or one
    -- from a menu opened while the line is hidden.
    if not ok and not (current and onScreen()) then
        ns.print(failureText(name, reason), ns.C.warn)
    end

    redraw()
end

local function submitRole(name, role)
    lastRequest = lastRequest + 1
    local id = lastRequest
    local op = { kind = "role", target = name, role = role }
    local answered = false

    status = { op = op, id = id, pending = true }
    pending[name] = { id = id, role = role }

    -- Asking again for this member is the answer to their failure.
    if lastFailure and lastFailure.target == name then
        lastFailure = nil
    end

    ns.Config.setRole(name, role, function(ok, reason)
        -- One answer per request: a second one changes nothing.
        if answered then
            return
        end
        answered = true

        finish(id, op, ok, reason)
    end)

    redraw()
end

local function pickOwn(role)
    local me = ns.me()

    -- Disabled buttons do not click, but Config's check is the real one;
    -- this only avoids asking for what would be refused.
    if not me or not ns.Store.member(me) or not ns.Store.can(me, "setOwn") then
        return
    end

    if unchanged(me, role) then
        return
    end

    submitRole(me, role)
end

--- Invite to the group, the game's own way for the client in use.
local function invite(name)
    return ns.invitePlayer(name)
end

local function whisper(name)
    local target = ns.addressName(name)
    if ChatFrame_SendTell then
        ChatFrame_SendTell(target)
    elseif ChatFrame_OpenChat then
        ChatFrame_OpenChat("/w " .. target .. " ")
    end
end

local openMenu

--- Right-click on a member: invite, whisper, and set their role for those
--- who may. With Mains only, a main whose player is on one of its alts
--- (e.via) is reached there: the invite and the whisper go to that alt.
local function memberMenu(rowFrame, e, ctx)
    local m = e.m
    local anchor = (type(rowFrame) == "table" and rowFrame.SetPoint) and rowFrame or ctx.listFrame
    local on     = e.via or m
    local isMe   = on.name == ctx.me
    local offline = not e.online
    local why = isMe and L["That's you."] or (offline and L["They're offline."] or nil)

    local items = {
        { label = ns.L["Invite to group"], disabled = why ~= nil, tip = why, onClick = function() invite(on.name) end },
        { label = L["Whisper"],         disabled = why ~= nil, tip = why, onClick = function() whisper(on.name) end },
    }
    if ctx.canEdit and m.name ~= ctx.me then
        items[#items + 1] = { label = L["Set role…"], onClick = function() openMenu(anchor, m.name, ctx.listFrame) end }
    end
    if ns.RankAdmin and ns.RankAdmin.canChoose(m) then
        items[#items + 1] = {
            label = "Zmien range gildyjna...",
            tip = "Wybierz range i potwierdz ja zabezpieczonym przyciskiem INNOMINATE. Bez okna gildii.",
            onClick = function() ns.RankAdmin.choose(anchor, m) end,
        }
    end

    local title = m.short or ns.shortName(m.name)
    if e.via then
        title = L["%s · on %s"]:format(title, ns.shortName(e.via.name))
    end
    ns.UI.actionMenu(anchor, title, items)
end

openMenu = function(rowFrame, name, listFrame)
    -- The list hands back the row; anchor to it when it is a frame, to
    -- the list otherwise.
    local anchor = (type(rowFrame) == "table" and rowFrame.SetPoint) and rowFrame or listFrame

    ns.UI.roleMenu(anchor, function(role)
        if not ns.Store.can(ns.me(), "editOthers") or unchanged(name, role) then
            return
        end

        submitRole(name, role)
    end)
end

--- The latest change's progress or result, "" once it has expired.
local function currentLine()
    if not status then
        return ""
    end

    local own   = status.op.target == ns.me()
    local who   = ns.shortName(status.op.target)

    if status.pending then
        return S.hex.text .. (own and L["Saving…"] or L["Saving %s's role…"]:format(who)) .. "|r"
    end

    if GetTime() >= status.expires then
        status = nil

        return ""
    end

    if status.ok then
        return S.hex.ok .. (own and L["Saved."] or L["Saved %s's role."]:format(who)) .. "|r"
    end

    return ns.C.warn .. (status.reason or L[FAILED]) .. "|r"
end

local function statusLine()
    local line = currentLine()

    if lastFailure and GetTime() >= lastFailure.expires then
        lastFailure = nil
    end

    if lastFailure then
        local failed = ns.C.warn .. failureText(lastFailure.target, lastFailure.reason) .. "|r"
        -- The latest first: it is one short phrase, and the failure is in
        -- chat and the tooltip in full if the second line cuts it.
        line = line ~= "" and (line .. "\n" .. failed) or failed
    end

    return line
end

-- ---------------------------------------------------------------------
-- Alt links
-- ---------------------------------------------------------------------

--- Who is whose on the roster now, by the guild's links (both ends, as
--- Alts.mainOf has it): mainOf[alt] = its main's name; altsOf[main] =
--- its alts' records, by name (the roster's order); byName[name] = the
--- record. Empty of links where there is no Alts (a partial TOC).
local function linksOf(members, checkpoint)
    local out = { mainOf = {}, altsOf = {}, byName = {} }
    for _, m in ipairs(members) do
        out.byName[m.name] = m
        if checkpoint then checkpoint() end
    end

    local Alts = ns.Alts
    if not (Alts and Alts.mainOf) then
        return out
    end

    for _, m in ipairs(members) do
        local main = Alts.mainOf(m.name)
        if checkpoint then checkpoint() end
        if main and out.byName[main] then
            out.mainOf[m.name] = main
            local list = out.altsOf[main]
            if not list then
                list = {}
                out.altsOf[main] = list
            end
            list[#list + 1] = m
        end
    end

    return out
end

--- The dim cue after a name: whose alt it is, or how many alts it has.
local function altCue(m, links)
    local main = links.mainOf[m.name]
    if main then
        return S.hex.dim .. " " .. L["alt of %s"]:format(ns.shortName(main)) .. "|r"
    end

    local n = links.altsOf[m.name] and #links.altsOf[m.name] or 0
    if n > 0 then
        return S.hex.dim .. " " .. (n == 1 and L["+%d alt"] or L["+%d alts"]):format(n) .. "|r"
    end

    return ""
end

--- One of a player's characters, as their tooltip lists it: the name,
--- the level, whether it is the main, and where it is.
local function characterLine(c, isMain, me)
    local where = c.online and ((c.zone and c.zone ~= "") and c.zone or L["online"]) or L["offline"]

    return "  " .. ns.UI.classColoured(c.name, c.class)
        .. (c.name == me and (S.hex.dim .. " " .. L["(you)"] .. "|r") or "")
        .. S.hex.dim .. "  " .. (c.level and (tostring(c.level) .. " · ") or "")
        .. (isMain and (L["main"] .. " · ") or "") .. where .. "|r"
end

-- ---------------------------------------------------------------------
-- Rows
-- ---------------------------------------------------------------------

--- One row's player: the member, and where they are. With Mains only a
--- main stands for its alts too: online when one of them is (via: that
--- alt, whose zone it shows).
local function entryFor(m, links, mainsOnly)
    local e = { m = m, online = m.online and true or false, zone = m.zone }

    if mainsOnly and not e.online then
        for _, a in ipairs(links.altsOf[m.name] or {}) do
            if a.online then
                e.online, e.zone, e.via = true, a.zone, a
                break
            end
        end
    end

    return e
end

local function matches(m)
    local short = (m.short or ns.shortName(m.name)):lower()

    -- Plain find: a name is text, not a pattern.
    return short:find(query, 1, true) ~= nil
end

local function passesFilters(e, links, mainsOnly)
    if onlineFilter == "online" and not e.online then return false end
    if onlineFilter == "offline" and e.online then return false end
    local cls = type(e.m.class) == "string" and e.m.class:upper() or ""
    if classFilter ~= "all" and cls ~= classFilter then return false end
    if levelFilter ~= "all" then
        local level = tonumber(e.m.level)
        local wanted = filterDef(LEVEL_FILTERS, levelFilter)
        if not level or not wanted.low or level < wanted.low or level > wanted.high then return false end
    end
    if query ~= "" and not matches(e.m) then
        -- Mains only: a player is found by any of their characters.
        local found = false
        if mainsOnly then
            for _, a in ipairs(links.altsOf[e.m.name] or {}) do
                if matches(a) then
                    found = true
                    break
                end
            end
        end
        if not found then
            return false
        end
    end

    return true
end

local function passesRole(role)
    if roleFilter == "all" then
        return true
    elseif roleFilter == "none" then
        return role == nil
    end

    return role == roleFilter
end

local function addLine(tip, text, colour, wrap)
    tip:AddLine(text, colour[1], colour[2], colour[3], wrap)
end

local function tooltipFor(e, tag, role, known, ctx, editable)
    local m = e.m
    local isMe = m.name == ctx.me
    -- Whom the row's menu reaches: with Mains only, the alt the player is
    -- on (see memberMenu).
    local reachesMe = (e.via or m).name == ctx.me

    return function(tip)
        tip:AddLine(ns.UI.classColoured(m.name, m.class))
        addLine(tip, m.rankName or "", S.colour.dim)
        if ns.GS and ns.GS.tooltip then
            ns.GS.tooltip(tip, m.name)
        end

        if not known then
            addLine(tip, L["Role and raid groups aren't loaded yet."], S.colour.dim, true)
        else
            addLine(tip, L["Role: %s"]:format(role and S.roleText(role) or (S.hex.dim .. L["not set"] .. "|r")), S.colour.text)

            if not ctx.known then
                -- A role saved from here, before any were shared.
                addLine(tip, L["Raid groups aren't loaded yet."], S.colour.dim, true)
            else
                -- Only the groups this viewer may see: hidden ones are for
                -- builders, and ctx.groups already leaves them out for others.
                local names = {}
                for _, g in ipairs(ctx.groups) do
                    if tag.groups[g.id] then
                        names[#names + 1] = g.name .. (g.visible and "" or (S.hex.dim .. " " .. L["(hidden)"] .. "|r"))
                    end
                end

                if #names > 0 then
                    addLine(tip, L["Raid groups: %s"]:format(table.concat(names, ", ")), S.colour.text, true)
                else
                    addLine(tip, L["Not in a raid group."], S.colour.dim)
                end
            end
        end

        -- The player's characters, as the guild's links have them: the
        -- main first, then the alts by name.
        local links  = ctx.links
        local main   = links.mainOf[m.name]
        local player = main or m.name
        local alts   = links.altsOf[player]
        if alts and #alts > 0 then
            local first = links.byName[player]
            if main then
                addLine(tip, L["Alt of %s"]:format(ns.UI.classColoured(main, first and first.class)), S.colour.text)
            end
            addLine(tip, L["Characters:"], S.colour.dim)
            if first then
                addLine(tip, characterLine(first, true, ctx.me), S.colour.text)
            end
            for _, a in ipairs(alts) do
                addLine(tip, characterLine(a, false, ctx.me), S.colour.text)
            end
        end

        if ns.RankAdmin and ns.RankAdmin.canChoose(m) then
            addLine(tip, "PPM: wybierz range gildyjna (uprawnieni oficerowie / GM).", S.colour.dim)
        end
        if editable then
            addLine(tip, L["Click to set their role."], S.colour.dim)
        elseif isMe and ctx.canSetOwn then
            addLine(tip, L["Set your role with the buttons at the bottom."], S.colour.dim)
        end
        -- Not on a row that reaches you (your own, or with Mains only your
        -- main's while you are on its alt): its menu says "That's you."
        if not reachesMe then
            addLine(tip, L["Right-click to invite or whisper."], S.colour.dim)
        end
    end
end

local function memberRow(e, tag, role, known, ctx)
    local m = e.m
    local isMe = m.name == ctx.me
    -- Your own row is set from the top buttons, not a menu.
    local editable = ctx.canEdit and not isMe

    local name = ns.UI.classColoured(m.name, m.class)
    if isMe then
        name = name .. S.hex.dim .. " " .. L["(you)"] .. "|r"
    end
    name = name .. altCue(m, ctx.links)

    -- No icon for a role that isn't known yet: it would be a guess.
    local icon     = known and S.roleIcon(role) or ""
    local roleCell = known and S.roleText(role) or (S.hex.dim .. "?|r")
    local where = e.online and (e.zone or "") or (S.hex.dim .. L["offline"] .. "|r")
    if e.via then
        -- Mains only: the player is on one of the alts.
        where = where .. S.hex.dim .. " · " .. L["on %s"]:format(ns.shortName(e.via.name)) .. "|r"
    end

    local row = {
        cells    = { icon, classIconString(m.class), name, m.level and tostring(m.level) or "", m.rankName or "", roleCell,
            ns.GS and ns.GS.format(m.name) or "-", where },
        -- Your own row; with Mains only, your player's while you are on
        -- one of its alts (whose own row it stands for).
        selected = isMe or (ctx.mainsOnly and ctx.links.mainOf[ctx.me] == m.name),
        tooltip  = tooltipFor(e, tag, role, known, ctx, editable),
    }

    -- UI.newList calls onClick(row, button, rowFrame): the frame the row
    -- is drawn on comes third. Right-click: the member menu, for everyone;
    -- left-click: the role menu, for role editors.
    row.onClick = function(clicked, button, rowFrame)
        if button == "RightButton" then
            memberMenu(rowFrame or clicked, e, ctx)
        elseif editable then
            openMenu(rowFrame or clicked, m.name, ctx.listFrame)
        end
    end

    return row
end

-- Total membership figures must not change when a player filters by
-- role, search, offline visibility, or "Mains only". Count real guild
-- roster character records including those offline (and alts).
local function memberTotals(members)
    local online = 0
    for _, m in ipairs(members) do
        if m.online then
            online = online + 1
        end
    end
    return online, #members
end

local function countsLine(counts, known, online, total)
    if not known then
        return S.hex.dim .. L["Asking the guild for everyone's roles…"] .. "|r"
    end

    -- The icons here too: the line doubles as the key to the list's.
    return S.roleIcon("T") .. " " .. S.roleHex.T .. L["Tanks"] .. "|r " .. counts.T
        .. " · " .. S.roleIcon("H") .. " " .. S.roleHex.H .. L["Healers"] .. "|r " .. counts.H
        .. " · " .. S.roleIcon("D") .. " " .. S.roleHex.D .. L["DPS"] .. "|r " .. counts.D
        .. " · " .. S.hex.dim .. L["No role"] .. "|r " .. counts.none
        .. "   ·   |cff83e2a0Online:|r " .. online
        .. "   ·   |cffe5c67eW Zakonie:|r " .. total
end

-- ---------------------------------------------------------------------
-- The tab
-- ---------------------------------------------------------------------

--- Enable and mark a "Your role" button. S.setSelected paints the label
--- gold or dim whatever the enabled state, undoing the Skin's disabled
--- dimming, so that goes back on after it; and a dim label alone is also
--- how an enabled, unselected button looks, so a disabled one fades too.
--- (Neither is touched by the hover scripts, so both survive a hover.)
local function markOwnButton(b, enabled, selected)
    b:SetEnabled(enabled)
    S.setSelected(b, selected)

    if not enabled then
        b.label:SetTextColor(unpack(S.colour.dim))
    end
    b:SetAlpha(enabled and 1 or DISABLED_ALPHA)
    if b.roleArt then b.roleArt:SetAlpha(selected and 1 or 0.65) end
end

-- ---------------------------------------------------------------------
-- Sorting
-- ---------------------------------------------------------------------

local function sortState()
    local s = SORT_BY_KEY[ns.settings and ns.settings.rosterSort] or SORT_BY_KEY.name

    return s, (ns.settings and ns.settings.rosterSortDesc) and true or false
end

--- Sort by key; the same key again reverses it.
local function setSort(key)
    local s = SORT_BY_KEY[key]
    if not s or not ns.settings then
        return
    end

    if ns.settings.rosterSort == key then
        ns.settings.rosterSortDesc = not ns.settings.rosterSortDesc
    else
        ns.settings.rosterSort = key
        ns.settings.rosterSortDesc = s.desc and true or false
    end

    redraw()
end

local function nameKey(m)
    return (m.short or ns.shortName(m.name)):lower()
end

--- The value a row sorts on, and whether it is missing (missing ones go
--- last whichever way the column runs).
local function sortValue(e, key)
    local m = e.m
    if key == "class" then
        local c = type(m.class) == "string" and m.class:upper() or nil
        return c, c == nil
    elseif key == "level" then
        return m.level, m.level == nil
    elseif key == "gs" then
        local entry = ns.GS and ns.GS.get(m.name)
        return entry and entry.score, entry == nil
    elseif key == "rank" then
        return m.rankIndex, m.rankIndex == nil
    elseif key == "role" then
        -- Uses the same effective role as the actual roster cell, even
        -- during a just-saved local role update. Unknown roles sort last.
        return e.sortRoleOrder, e.sortRoleOrder == nil
    elseif key == "zone" then
        -- Offline members show "offline", not where they logged out; a
        -- player on an alt (Mains only), the alt's zone.
        local z = e.online and e.zone and e.zone ~= "" and e.zone:lower() or nil
        return z, z == nil
    end

    return nameKey(m), false
end

local function sortEntries(list, checkpoint)
    local s, desc = sortState()
    for _, e in ipairs(list) do
        e.cachedSortValue, e.cachedSortMissing = sortValue(e, s.key)
        e.cachedNameKey = nameKey(e.m)
        if checkpoint then checkpoint() end
    end
    table.sort(list, function(a, b)
        local va, ma = a.cachedSortValue, a.cachedSortMissing
        local vb, mb = b.cachedSortValue, b.cachedSortMissing

        if ma ~= mb then
            return mb
        end
        if not ma and va ~= vb then
            if desc then
                return va > vb
            end
            return va < vb
        end

        local na, nb = a.cachedNameKey, b.cachedNameKey
        if na ~= nb then
            return na < nb
        end

        return a.m.name < b.m.name
    end)

    return list
end

--- The header row: each sortable label marked when it is the sort, and a
--- click on one sorts by it.
local function headerRow()
    local s, desc = sortState()
    local cells = { "", "KL", L["Name"], L["Level"], L["Rank"], L["Role"], "GS", L["Zone"] }

    for col, def in pairs(SORTS) do
        if def == s then
            cells[col] = L[def.label] .. " " .. (desc and ARROW_DOWN or ARROW_UP)
        end
    end

    return {
        header  = true,
        cells   = cells,
        onClick = function(_, _, rowFrame, col)
            local def = SORTS[col or ns.UI.cellUnderMouse(rowFrame)]
            if def then
                setSort(def.key)
            end
        end,
        tooltip = function(tip)
            tip:AddLine("Kliknij KL (klasa), nazwe, poziom, range, role, GS lub kraine, aby sortowac.", 1, 1, 1)
            tip:AddLine(L["Click again to reverse."], S.colour.dim[1], S.colour.dim[2], S.colour.dim[3])
        end,
    }
end

-- ---------------------------------------------------------------------
-- Layout: the room the pane has
-- ---------------------------------------------------------------------

--- The name column and the search box for the pane's width (see LAYOUT
--- in the header). The columns are set again only when the name column's
--- step changes, not on every pixel of a resize.
local function fitColumns(pane)
    local extra = math.max(0, math.floor((tonumber(pane:GetWidth()) or 0) - NARROW_W))
    local grow = math.floor(extra / 2 / NAME_STEP) * NAME_STEP
    local nameW = NAME_W + math.min(NAME_MAX - NAME_W, grow)

    if pane.nameWidth ~= nameW then
        pane.nameWidth = nameW
        pane.list:SetColumns(columnsFor(nameW))
    end

    pane.search:SetWidth(SEARCH_W + math.min(SEARCH_MAX - SEARCH_W, extra))
end

--- The list under the controls, or under the card when it is open.
local function placeList(pane, cardH)
    local top = LIST_TOP + (cardH > 0 and (cardH + CARD_GAP) or 0)
    pane.list.frame:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -top)
end

--- The card as tall as its characters, as far as that leaves the list
--- LIST_MIN_H; the rest scroll.
local function layoutCard(pane)
    local card = pane.characters
    if not (card and card:IsShown()) then
        placeList(pane, 0)

        return
    end

    local h = tonumber(pane:GetHeight()) or 0
    local fit = math.max(1, math.floor((h - LIST_TOP - CARD_GAP - LIST_MIN_H - CARD_CHROME) / CHAR_ROW_H))
    local cardH = CARD_CHROME + math.min(pane.charCount or 0, fit) * CHAR_ROW_H

    card:SetHeight(cardH)
    placeList(pane, cardH)

    card.child:SetWidth(math.max(1, tonumber(card.scroll:GetWidth()) or 1))
    card.bar:Sync()
end

-- ---------------------------------------------------------------------
-- Your characters
-- ---------------------------------------------------------------------

--- Make main, once the player says yes: the result goes on the card's
--- note line.
local function askMakeMain(e)
    local Alts = ns.Alts
    if not (Alts and Alts.setMain and type(e) == "table" and e.guid) then
        return
    end

    local who = ns.shortName(e.name)
    ns.UI.confirm(L["Make %s your main in this guild?"]:format(who) .. "\n\n" .. L[MAKE_TIP], function()
        local ok, why = Alts.setMain(e.guid)
        charStatus = {
            ok      = ok and true or false,
            text    = ok and L["%s is your main now."]:format(who) or (why or L[MAIN_FAILED]),
            expires = GetTime() + (ok and SHOW_MAIN or SHOW_FAILED),
        }
        redraw()
    end)
end

--- What a character's line says: its pill (word, colour) and the rest.
--- hereName is the character logged in now: its own link goes out once
--- this session's compare has had its answers, so it never waits for
--- itself to log in.
local function characterState(e, hereName)
    local word, colour
    if e.isMain then
        word, colour = L["Main"], "gold"
    elseif e.linked then
        word, colour = L["Linked"], "ok"
    else
        word, colour = L["Alt"], "dim"
    end

    local detail = ""
    if not e.onRoster then
        detail = L["not on the guild roster"]
    elseif e.waiting then
        if e.waiting == hereName then
            detail = L["waiting for the guild to answer"]
        else
            detail = L["waiting for %s to log in"]:format(ns.shortName(e.waiting))
        end
    end

    return word, colour, detail
end

--- A character's line in full, for its tooltip (at the window's narrowest
--- a long name in what it waits for is cut): the character, whose it is
--- and what it waits for. mainName: the main the card lists; a list can
--- lack it (a main this account knows only by name, from before 2.0).
local function characterTip(tip, e, mainName, hereName)
    tip:SetText(ns.UI.classColoured(e.name, e.class) .. (e.here and (S.hex.dim .. " " .. L["(you)"] .. "|r") or ""), 1, 1, 1)

    local main = mainName and ns.shortName(mainName) or L["your main"]
    local what
    if e.isMain then
        what = L["Your main in this guild."]
    elseif e.linked then
        what = L["Linked as an alt of %s."]:format(main)
    else
        what = L["An alt of %s, not linked yet."]:format(main)
    end
    addLine(tip, what, S.colour.text, true)

    local _, _, detail = characterState(e, hereName)
    if detail ~= "" then
        addLine(tip, detail:sub(1, 1):upper() .. detail:sub(2) .. ".", S.colour.dim, true)
    end
end

--- The card's line for character i, made the first time it is needed.
local function charRow(card, i)
    local r = card.rows[i]
    if r then
        return r
    end

    -- Both top corners, the line's own height under them.
    r = CreateFrame("Frame", nil, card.child)
    r:SetHeight(CHAR_ROW_H)
    r:SetPoint("TOPLEFT", card.child, "TOPLEFT", 0, -(i - 1) * CHAR_ROW_H)
    r:SetPoint("TOPRIGHT", card.child, "TOPRIGHT", 0, -(i - 1) * CHAR_ROW_H)

    -- Striped as the lists are.
    r.zebra = r:CreateTexture(nil, "BACKGROUND")
    r.zebra:SetAllPoints()
    r.zebra:SetColorTexture(S.colour.text[1], S.colour.text[2], S.colour.text[3], 0.035)

    -- The line in full on hover; Make main has a tooltip of its own.
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
        if not self.entry then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        characterTip(GameTooltip, self.entry, self.mainName, self.hereName)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    r.name = S.text(r, "", false)
    r.name:SetPoint("LEFT", r, "LEFT", CHAR_PAD, 0)
    r.name:SetWidth(CHAR_NAME_W)
    r.name:SetWordWrap(false)

    r.level = S.text(r, "", false)
    r.level:SetPoint("LEFT", r, "LEFT", CHAR_PAD + CHAR_NAME_W, 0)
    r.level:SetWidth(CHAR_LEVEL_W)
    r.level:SetJustifyH("CENTER")

    r.pill = S.pill(r, "", "dim")
    r.pill:SetPoint("LEFT", r, "LEFT", CHAR_PAD + CHAR_NAME_W + CHAR_LEVEL_W + 8, 0)

    r.make = S.button(r, L["Make main"], MAKE_W, 18)
    r.make:SetPoint("RIGHT", r, "RIGHT", -CHAR_PAD, 0)
    -- The row's character as it is when clicked: rows are reused.
    r.make:SetScript("OnClick", function(self)
        askMakeMain(self:GetParent().entry)
    end)
    r.make:HookScript("OnEnter", function(self)
        local e = self:GetParent().entry
        if not e then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Make %s your main"]:format(ns.shortName(e.name)), 1, 1, 1)
        GameTooltip:AddLine(L[MAKE_TIP], S.colour.dim[1], S.colour.dim[2], S.colour.dim[3], true)
        GameTooltip:Show()
    end)
    r.make:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    r.detail = S.text(r, "", true)
    r.detail:SetPoint("LEFT", r.pill, "RIGHT", 6, 0)
    r.detail:SetPoint("RIGHT", r.make, "LEFT", -8, 0)
    r.detail:SetWordWrap(false)

    card.rows[i] = r

    return r
end

local function drawCharacter(card, i, e, hereName, mainName)
    local r = charRow(card, i)
    r.entry, r.hereName, r.mainName = e, hereName, mainName

    r.name:SetText(ns.UI.classColoured(e.name, e.class) .. (e.here and (S.hex.dim .. " " .. L["(you)"] .. "|r") or ""))
    r.level:SetText(e.level and tostring(e.level) or "")

    local word, colour, detail = characterState(e, hereName)
    r.pill:SetText(word)
    r.pill:SetColour(colour)
    r.detail:SetText(detail ~= "" and (S.hex.dim .. detail .. "|r") or "")

    -- Make main on the others, while they are in the guild.
    r.make:SetShown(not e.isMain and e.onRoster and true or false)
    r.zebra:SetShown(i % 2 == 0)
    r:Show()
end

--- The note under the characters: why there are none, Make main's
--- result for a while, else how a character comes to be listed.
local function noteText(why)
    if why then
        return S.hex.dim .. why .. "|r"
    end

    if charStatus and GetTime() >= charStatus.expires then
        charStatus = nil
    end
    if charStatus then
        return (charStatus.ok and S.hex.ok or ns.C.warn) .. charStatus.text .. "|r"
    end

    local Config = ns.Config
    if Config and Config.compared and not Config.compared() then
        return S.hex.dim .. L[NOTE_ASKING] .. "|r"
    end

    return S.hex.dim .. L[NOTE_DEFAULT] .. "|r"
end

--- The card, open or shut, and the list placed under it.
local function refreshCharacters(pane, onRoster)
    local card = pane.characters
    S.setSelected(pane.charsButton, charactersShown)

    if not charactersShown then
        card:Hide()
        placeList(pane, 0)

        return
    end

    local list, why = {}, nil
    local Alts = ns.Alts
    if not ns.myGuild() then
        why = L["You're not in a guild."]
    elseif not onRoster then
        why = L["Reading the guild roster…"]
    elseif Alts and Alts.mine then
        list = Alts.mine()
        if #list == 0 then
            why = L[NONE_YET]
        end
    end

    local hereName, mainName
    for _, e in ipairs(list) do
        if e.here then
            hereName = e.name
        end
        if e.isMain then
            mainName = e.name
        end
    end

    for i, e in ipairs(list) do
        drawCharacter(card, i, e, hereName, mainName)
    end
    for i = #list + 1, #card.rows do
        card.rows[i].entry = nil
        card.rows[i]:Hide()
    end
    card.child:SetHeight(math.max(1, #list * CHAR_ROW_H))
    card.note:SetText(noteText(why))

    pane.charCount = #list
    card:Show()
    layoutCard(pane)
end

local function buildCharacters(pane)
    local card = S.card(pane, L["Your characters"])
    card:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -LIST_TOP)
    card:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -LIST_TOP)
    card:SetHeight(CARD_CHROME)
    card.rows = {}

    -- The characters scroll, should there be more than the pane leaves
    -- room for; the note line stays under them.
    local scroll = CreateFrame("ScrollFrame", nil, card.body)
    scroll:SetPoint("TOPLEFT", card.body, "TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", card.body, "BOTTOMRIGHT", -(S.SCROLL_BAR_W + 4), NOTE_H)
    scroll.offset = 0

    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    scroll.child = child

    local bar = S.scrollBar(card.body, scroll)
    bar:SetPoint("TOPRIGHT", card.body, "TOPRIGHT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", card.body, "BOTTOMRIGHT", 0, NOTE_H)

    scroll:SetScript("OnSizeChanged", function(_, width)
        child:SetWidth(math.max(1, width or 1))
        bar:Sync()
    end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        S.scrollTo(self, S.scrollOffset(self) - (tonumber(delta) or 0) * S.SCROLL_STEP)
    end)
    card.scroll, card.child, card.bar = scroll, child, bar

    card.note = S.text(card.body, "", true)
    card.note:SetPoint("BOTTOMLEFT", card.body, "BOTTOMLEFT", CHAR_PAD, 2)
    card.note:SetPoint("BOTTOMRIGHT", card.body, "BOTTOMRIGHT", -CHAR_PAD, 2)
    card.note:SetWordWrap(false)

    card:Hide()
    pane.characters = card
end

-- For tests and the slash command: sort without a click; open the card.
ns.Roster = ns.Roster or {}
ns.Roster.setSort   = setSort
ns.Roster.sortState = function()
    local s, desc = sortState()

    return s.key, desc
end

--- /fg alts: the Your characters card, open (UI.open has put the
--- roster on screen).
ns.Roster.showCharacters = function()
    charactersShown = true
    redraw()
end

-- The costly pass (members copy, alt links, filters, GS cells, sort,
-- row/tooltip closures and SetRows) only runs after a meaningful change
-- and at most once per minute for passive updates. A user action can force
-- it immediately; return to this tab also forces a fresh view.
local function refresh(pane, forced)
    local Store = ns.Store
    local now = GetTime()
    local rosterRev = Store.rosterRevision and Store.rosterRevision() or 0
    local configRev = ns.Config and ns.Config.performanceRevision and ns.Config.performanceRevision() or 0
    local gsRev = ns.GS and ns.GS.dataRevision or 0
    local rankRev = ns.Rankings and ns.Rankings.dataRevision or 0
    local guild = ns.guildKey and ns.guildKey() or ns.myGuild()
    local withinInterval = now - viewCache.at < ROSTER_VIEW_INTERVAL

    if not forced and not viewCache.dirty and viewCache.painted then
        -- Don't rebuild just because the global UI ticker or Config
        -- received an unrelated notification. Slow roster changes are OK.
        if withinInterval then
            return
        end
        -- No actual data changed: keep the existing rendered/ordered
        -- rows, even after the interval. Only update the check timestamp.
        if viewCache.rosterRev == rosterRev
            and viewCache.configRev == configRev
            and viewCache.gsRev == gsRev
            and viewCache.rankRev == rankRev
            and viewCache.guild == guild then
            viewCache.at = now
            return
        end
    end
    if forced then invalidateRosterView() end
    local generation = viewCache.generation
    local key = table.concat({generation, rosterRev, configRev, gsRev, rankRev, tostring(guild)}, ":")
    local function valid()
        return viewCache.generation == generation
            and Store.rosterRevision() == rosterRev
            and (ns.Config and ns.Config.performanceRevision and ns.Config.performanceRevision() or 0) == configRev
            and (ns.GS and ns.GS.dataRevision or 0) == gsRev
            and (ns.Rankings and ns.Rankings.dataRevision or 0) == rankRev
            and (ns.guildKey and ns.guildKey() or ns.myGuild()) == guild
    end
    if ns.UIWork.pending("roster", key) then return end
    if not viewCache.painted or viewCache.guild ~= guild then
        pane.list:SetRows({{cells={"", "", "Przygotowywanie listy..."}}})
        viewCache.painted = false
    end
    local me    = ns.me()
    local mine  = me and Store.member(me)
    local members = Store.members()
    local mainsOnly = ns.settings.rosterMainsOnly == true

    local ctx = {
        me        = me,
        known     = Store.source() ~= "none",
        canSetOwn = mine ~= nil and Store.can(me, "setOwn"),
        canEdit   = mine ~= nil and Store.can(me, "editOthers"),
        listFrame = pane.list.frame,
        mainsOnly = mainsOnly,
    }
    -- Hidden groups only for those who build them.
    ctx.groups = Store.groups(mine ~= nil and Store.can(me, "build"))

    fitColumns(pane)

    -- Your role: the one on its way if you just picked one, else the one
    -- shown in your row; none marked while it is not known.
    local myKey
    if mine then
        local p = pending[me]
        if p then
            myKey = p.role or "-"
        else
            local role, known = shownRole(me, Store.tagOf(me).role, ctx.known)
            if known then
                myKey = role or "-"
            end
        end
    end

    for _, b in ipairs(pane.ownButtons) do
        markOwnButton(b, ctx.canSetOwn, b.key == myKey)
    end

    statusShown = false
    if not ns.myGuild() then
        pane.status:SetText(S.hex.dim .. L["You're not in a guild."] .. "|r")
    elseif not mine then
        pane.status:SetText(S.hex.dim .. L["Reading the guild roster…"] .. "|r")
    elseif not ctx.canSetOwn then
        pane.status:SetText(S.hex.dim .. L["Only role editors can set roles here."] .. "|r")
    else
        pane.status:SetText(statusLine())
        statusShown = true
    end

    for _, b in ipairs(pane.filterButtons) do
        S.setSelected(b, b.key == roleFilter)
    end
    if pane.classAll then S.setSelected(pane.classAll, classFilter == "all") end
    for _, b in ipairs(pane.classButtons or {}) do
        local selected = (b.key == classFilter)
        S.setSelected(b, selected)
        paintClassButton(b, selected)
    end
    if pane.levelDrop then pane.levelDrop:SetText(filterDef(LEVEL_FILTERS, levelFilter).label) end
    for _, b in ipairs(pane.onlineButtons or {}) do
        S.setSelected(b, b.key == onlineFilter)
    end
    pane.mainsOnly:Sync()

    ns.UIWork.start("roster", key, valid, function()
    local checkpoint = ns.UIWork.checkpoint
    ctx.links = linksOf(members, checkpoint)
    -- The players to list: every member, or with Mains only every one
    -- who is no linked alt (an alt is its main's row then).
    local shown = {}
    for _, m in ipairs(members) do
        checkpoint()
        if not (mainsOnly and ctx.links.mainOf[m.name]) then
            local e = entryFor(m, ctx.links, mainsOnly)
            if passesFilters(e, ctx.links, mainsOnly) then
                shown[#shown + 1] = e
            end
        end
    end
    -- Order roles as Tank, Healer, DPS, then Bez roli. Clicking the
    -- "Rola" header a second time reverses it, like every other column.
    -- The server may not have shared role information yet: then no
    -- invented "no role" order is assigned to unknown characters.
    local roleOrder = { T = 1, H = 2, D = 3 }
    for _, e in ipairs(shown) do
        checkpoint()
        local tag = e.m.tag or Store.tagOf(e.m.name)
        local role, known = shownRole(e.m.name, tag.role, ctx.known)
        e.sortTag = tag
        e.sortRoleValue = role
        e.sortRoleKnown = known
        e.sortRoleOrder = known and (roleOrder[role] or 4) or nil
    end
    sortEntries(shown, checkpoint)

    local rows   = { headerRow() }
    local counts = { T = 0, H = 0, D = 0, none = 0 }

    for _, e in ipairs(shown) do
        checkpoint()
        local m = e.m
        -- The record's own tag: tagOf would copy it, for every member,
        -- on every redraw.
        local tag = e.sortTag
        local role, known = e.sortRoleValue, e.sortRoleKnown
        local key = role or "none"
        counts[key] = (counts[key] or 0) + 1

        if passesRole(role) then
            rows[#rows + 1] = memberRow(e, tag, role, known, ctx)
        end
    end

    if #rows == 1 then
        local why
        if not ns.myGuild() then
            why = L["You're not in a guild."]
        elseif #members == 0 then
            why = L["Reading the guild roster…"]
        else
            why = L["No one matches these filters."]
        end
        rows[2] = { cells = { "", "", S.hex.dim .. why .. "|r" } }
    end

    local online, total = memberTotals(members)
    return {rows=rows, counts=counts, online=online, total=total}
    end, function(result)
    local paintStart = ns.Performance.begin()
    pane.list:SetRows(result.rows)
    pane.counts:SetText(countsLine(result.counts, ctx.known, result.online, result.total))
    pane.hint:SetText("")

    refreshCharacters(pane, mine ~= nil)
    viewCache.painted = true
    viewCache.dirty = false
    viewCache.at = now
    viewCache.rosterRev = rosterRev
    viewCache.configRev = configRev
    viewCache.gsRev = gsRev
    viewCache.rankRev = rankRev
    viewCache.guild = guild
    ns.Performance.finish("UI roster commit", paintStart)
    end)
end

--- A tooltip for a control: its title, then a dim line.
local function explain(frame, title, text)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(title, 1, 1, 1)
        GameTooltip:AddLine(text, S.colour.dim[1], S.colour.dim[2], S.colour.dim[3], true)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

local function build(pane)
    rosterPane = pane

    local label = S.text(pane, L["Your role:"], false, "GameFontHighlight")
    label:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 2, 9)

    -- Narrow buttons, to leave the status line beside them room.
    pane.ownButtons = {}
    local x = 74
    for _, r in ipairs(OWN_ROLES) do
        local b = S.button(pane, L[r.label], 56, 28)
        b:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", x, 3)
        b.rosterBright = true
        b.key = r.key
        addRoleArt(b, r.key)
        if b.roleArt then explain(b, L[r.label], "Wybierz swoja role.") end
        b:SetScript("OnClick", function(self)
            pickOwn(roleOf(self.key))
        end)
        pane.ownButtons[#pane.ownButtons + 1] = b
        x = x + 60
    end

    -- Progress of a role change, or why the buttons are off. At the
    -- window's narrowest (the 606 px pane) one line here is about 280 px:
    -- the longer failure reasons need two, and a failure is the
    -- part the player has to read. Centred on the buttons when it is one.
    local last = pane.ownButtons[#pane.ownButtons]
    pane.status = S.text(pane, "", true)
    pane.status:SetPoint("TOPLEFT", last, "TOPRIGHT", 10, (STATUS_HEIGHT - 28) / 2)
    pane.status:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -2, 0)
    pane.status:SetHeight(STATUS_HEIGHT)
    pane.status:SetJustifyV("MIDDLE")
    pane.status:SetWordWrap(true)
    if pane.status.SetMaxLines then
        pane.status:SetMaxLines(2)
    end

    -- Anything longer still (a failure under the latest change, on a
    -- narrow window) is there in full on hover.
    pane.statusHover = CreateFrame("Frame", nil, pane)
    pane.statusHover:SetAllPoints(pane.status)
    pane.statusHover:EnableMouse(true)
    pane.statusHover:SetScript("OnEnter", function(self)
        local text = pane.status:GetText()
        if not text or text == "" or (pane.status.IsTruncated and not pane.status:IsTruncated()) then
            return
        end

        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(text, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    pane.statusHover:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    pane.filterButtons = {}
    x = 0
    for _, f in ipairs(ROLE_FILTERS) do
        local b = S.button(pane, L[f.label], f.width, 20)
        b:SetPoint("TOPLEFT", pane, "TOPLEFT", x, -4)
        b.key = f.key
        b.rosterBright = true
        addRoleArt(b, f.key)
        if b.roleArt then explain(b, L[f.label], "Filtruj wedlug roli.") end
        b:SetScript("OnClick", function(self)
            roleFilter = self.key
            refresh(pane, true)
        end)
        pane.filterButtons[#pane.filterButtons + 1] = b
        x = x + f.width + 4
    end

    pane.mainsOnly = S.checkbox(pane, L["Mains only"],
        function() return ns.settings.rosterMainsOnly == true end,
        function(v) ns.settings.rosterMainsOnly = v end,
        function() refresh(pane, true) end)
    pane.mainsOnly:SetPoint("TOPLEFT", pane, "TOPLEFT", x + 8, -2)
    explain(pane.mainsOnly, L["Mains only"], L[MAINS_TIP])

    -- SEARCH_W at the window's narrowest, clear of Mains only's label;
    -- wider with the pane (fitColumns). The Skin keeps the placeholder in
    -- step with the text, this script's changes included.
    pane.search = S.editBox(pane, SEARCH_W, 20, L[SEARCH_HINT])
    pane.search:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -4)
    pane.search:SetMaxLetters(40)

    pane.search:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        query = (text:gsub("^%s+", ""):gsub("%s+$", "")):lower()
        -- The client may fire this as the box first shows, before the
        -- list below exists.
        if pane.list then
            refresh(pane, true)
        end
    end)

    -- Row four: class icons and last-online / level filters, in the
    -- GuildAtlas spirit but using the existing INNOMINATE UI components.
    pane.classLabel = S.text(pane, "Klasa:", false)
    pane.classLabel:SetPoint("TOPLEFT", pane, "TOPLEFT", 3, -61)
    pane.classAll = S.button(pane, "Wszystkie", 86, 22)
    pane.classAll.rosterBright = true
    pane.classAll:SetPoint("TOPLEFT", pane, "TOPLEFT", 43, -54)
    pane.classAll:SetScript("OnClick", function()
        classFilter = "all"
        pane.list:ScrollToTop()
        refresh(pane, true)
    end)
    pane.classButtons = {}
    local cx = 134
    for _, key in ipairs(CLASS_ORDER) do
        local b = S.button(pane, "", 23, 22)
        b:SetPoint("TOPLEFT", pane, "TOPLEFT", cx, -54)
        b.key = key
        b.rosterBright = true
        b.selectedShade = b:CreateTexture(nil, "ARTWORK", nil, 0)
        b.selectedShade:SetColorTexture(0.48, 0.67, 0.46, 0.55)
        b.selectedShade:SetPoint("TOPLEFT", 1, -1)
        b.selectedShade:SetPoint("BOTTOMRIGHT", -1, 1)
        b.selectedShade:Hide()

        -- Four solid overlay edges: no texture path or mouse-intercepting frame.
        b.selectedEdges = {}
        for _, side in ipairs({"TOP", "BOTTOM", "LEFT", "RIGHT"}) do
            local edge = b:CreateTexture(nil, "OVERLAY", nil, 5)
            edge:SetColorTexture(1, 0.24, 0.14, 1)
            if side == "TOP" or side == "BOTTOM" then
                edge:SetPoint(side .. "LEFT", b, side .. "LEFT")
                edge:SetPoint(side .. "RIGHT", b, side .. "RIGHT")
                edge:SetHeight(2)
            else
                edge:SetPoint("TOP" .. side, b, "TOP" .. side)
                edge:SetPoint("BOTTOM" .. side, b, "BOTTOM" .. side)
                edge:SetWidth(2)
            end
            edge:Hide()
            b.selectedEdges[#b.selectedEdges + 1] = edge
        end

        b.classIcon = b:CreateTexture(nil, "ARTWORK")
        b.classIcon:SetSize(20, 20)
        b.classIcon:SetPoint("CENTER")
        b.classIcon:SetTexture(CLASS_ATLAS)
        b.classIcon:SetDrawLayer("ARTWORK", 1)
        local coords = (CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[key]) or CLASS_COORDS[key]
        if coords then b.classIcon:SetTexCoord(coords[1], coords[2], coords[3], coords[4]) end
        b.classIcon:SetAlpha(0.95)
        explain(b, CLASS_LABELS[key], "Pokaz tylko postacie tej klasy.")
        b:SetScript("OnClick", function(self)
            classFilter = (classFilter == self.key) and "all" or self.key
            pane.list:ScrollToTop()
            refresh(pane, true)
        end)
        pane.classButtons[#pane.classButtons + 1] = b
        cx = cx + 26
    end

    pane.levelDrop = S.button(pane, "Wszystkie poziomy", 144, 22)
    pane.levelDrop:SetPoint("TOPLEFT", pane, "TOPLEFT", cx + 10, -54)
    pane.levelDrop:SetScript("OnClick", function(self)
        local items = {}
        for _, def in ipairs(LEVEL_FILTERS) do
            local d = def
            items[#items+1] = { label = (levelFilter == d.id and "* " or "  ") .. d.label,
                onClick = function()
                    levelFilter = d.id
                    pane.list:ScrollToTop()
                    refresh(pane, true)
                end }
        end
        ns.UI.actionMenu(self, "Filtr poziomu", items)
    end)

    pane.onlineButtons = {}
    local previous = pane.levelDrop
    for _, def in ipairs(ONLINE_FILTERS) do
        local b = S.button(pane, def.label, 60, 22)
        b:SetPoint("LEFT", previous, "RIGHT", previous == pane.levelDrop and 10 or 4, 0)
        b.key = def.id
        b.rosterBright = true
        b:SetScript("OnClick", function(self)
            onlineFilter = self.key
            pane.list:ScrollToTop()
            refresh(pane, true)
        end)
        pane.onlineButtons[#pane.onlineButtons + 1] = b
        previous = b
    end

    -- The counts line, the click hint and, at the right, the Your
    -- characters toggle; the counts stop short of the hint.
    pane.charsButton = S.button(pane, L["Your characters"], CHARS_W, 20)
    pane.charsButton:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -29)
    pane.charsButton:SetScript("OnClick", function()
        charactersShown = not charactersShown
        refresh(pane, true)
    end)
    explain(pane.charsButton, L["Your characters"], L[CHARS_TIP])

    pane.hint = S.text(pane, "", true)
    pane.hint:SetPoint("TOPRIGHT", pane.charsButton, "TOPLEFT", -8, -5)
    pane.hint:SetJustifyH("RIGHT")

    pane.counts = S.text(pane, "", false)
    pane.counts:SetPoint("TOPLEFT", pane, "TOPLEFT", 2, -34)
    pane.counts:SetPoint("TOPRIGHT", pane.hint, "TOPLEFT", -8, 0)
    pane.counts:SetWordWrap(false)

    pane.list = ns.UI.newList(pane)
    -- Reuse only visible row frames in a 500+ member guild.  Clicks,
    -- tooltips and role menus still read the current row's data.
    pane.list:SetVirtualized(true)
    pane.list.frame:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -LIST_TOP)
    pane.list.frame:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 38)
    pane.nameWidth = NAME_W
    pane.list:SetColumns(columnsFor(NAME_W))

    buildCharacters(pane)

    -- A resize: the columns, the search box and the card follow.
    pane:HookScript("OnSizeChanged", function(self)
        fitColumns(self)
        layoutCard(self)
    end)
end

-- Everyone's: the first tab, and where a hidden one falls back to.
ns.UI.registerTab({
    id      = "roster",
    label   = ns.Lkey("Guild Roster"),
    short   = "Roster",
    group   = "guild",
    icon    = "Interface\\AddOns\\Innominate\\Assets\\TabRoster.tga",
    order   = 1,
    build   = build,
    refresh = refresh,
})
