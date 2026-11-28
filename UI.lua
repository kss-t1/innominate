--[[---------------------------------------------------------------------
  UI — the window, its sidebar and footer, the widgets every tab shares,
  the dialogs, and the slash commands.

  Each tab is its own file (TabRoster, TabGroups, TabBuilder,
  TabBounties, TabManageBounties, TabExcom, TabManager, and 2.0's Raid
  Signups and Attendance) that registers itself here with UI.registerTab
  and draws only inside the pane it is handed. The window owns what is
  the same on every tab: the header bar with the title, the sidebar, the
  footer that says where the shared copy came from and the Refresh button.
  The INNOMINATE window has a fixed layout and only shrinks when needed
  to fit a small display.

  A tab is built the first time it is shown, not at login: most sessions
  never open the window, and the Builder and Manager are opened by few.
  Only the tab on screen is refreshed, on every change signal
  (ns.notify) and on a ticker that runs only while the window is open,
  so "3 min ago" in the footer stays true without anything else waking.

  A tab's own build and refresh run protected: an error in one is
  reported the way the client reports any error, and the window, its
  footer and the other tabs carry on working.

  THE SIDEBAR (2.0)

  The tabs are listed down the left, in groups: Guild (My Characters,
  Guild Roster, Guild Bank, Group Finder, Professions, Layers), Raids
  (Raid Signups, Raid Groups, Raid Builder, Attendance, Loot History),
  PvP (Bounties, Manage Bounties, BG Finder), Rules (Excommunication),
  Admin (Export, Guild Manager, Import). A tab
  registers its group and its icon (a 16 px texture: a path or a file
  id; one the client won't take is left out, the label staying where it
  is). Within a group the tabs in ORDER go first, in its order (1.3.5:
  the Guild and Raids groups), then the rest A to Z by label, then id
  (2.0.1: the order field a tab may still register no longer decides;
  1.3.5 moved Raid Groups and Raid Builder to Raids). A tab with no group
  (or one this file doesn't know) is listed after the groups, with no
  caption: Settings, open to every member, is alone down there. Each
  entry is 28 px, or less (never under 16) when the window is too short
  for them all (2.0.1's tabs at 780 x 500; 1.1.0's Export and Import
  made the Guild Master's nineteen with Settings, 17 px each, and 1.3.5's
  Admin buttons, 16 px each): the active one has a gold bar on its
  left, the hover face and a gold label; the mouse over another lays a
  faint band on it. A group's dim caption shows only while one of its
  tabs does. A label too long for the sidebar ends in an ellipsis, with
  the whole one as its tooltip. window.tabLayout records what was drawn,
  in order: { id, group, x, y, width, label } (y down from the
  sidebar's top).

  HIDDEN TABS

  A tab may register shown(): Raid Builder and Manage Bounties are only
  in the sidebar for those who hold the right. Excommunication registers
  none and is in everyone's: anyone may keep a blocklist, in a guild or
  not, and every member sees the guild's list. Until the roster has been
  read nobody's rank is known, so a gated tab counts as shown then, and
  the window puts "Reading the guild roster…" where its pane goes (the
  tab itself is not built until it is known). So it does while the
  client says we're in a guild but not yet which. The window never moves
  anyone off a tab without saying so, and never tells anyone they lack a
  right because their rank is still loading:

    opening the window on a tab that is hidden    the first tab, quietly;
                                                  the remembered tab is
                                                  kept, and opened as soon
                                                  as it is shown, unless a
                                                  tab was clicked meanwhile
    UI.open / a slash command for a hidden tab    the reason in chat, then
                                                  the roster ("Still
                                                  loading your guild
                                                  rank…": opened once it is)
    ...or a click, for one only waiting           the tab once its right
                                                  is known, else the
                                                  reason then, once
    the tab on screen loses its right             "<tab> closed: you no
                                                  longer have the right.",
                                                  once; the first tab (the
                                                  Builder's draft is kept)

  "The first tab" is the Roster while it is in the sidebar (My
  Characters is listed above it), else the first entry that is.

  The sidebar is laid out on refresh and on show. Window dimensions are fixed.

  THE WINDOW

  Fixed layout: 1170 x 815 UI units. On small displays only its scale
  decreases, keeping the whole interface within the screen. Users can
  move it, but not resize it. On large monitors its scale stays at 1.

  LISTS

  UI.newList is the one list every tab draws rows with: a raised panel,
  a scroll frame, the skin's flat scrollbar and a pool of 20 px rows laid
  out by columns. Rows are pinned to both edges of the scroll child,
  which follows the scroll frame's width; fixed-width rows ran under the
  scrollbar in the sister addon once the window was resized. Rows are
  striped in pairs (the count starting again after each header row and
  blank spacer row), a clickable row lights under the mouse, a selected
  one has the hover face and a 3 px gold bar on its left, and header rows
  are small gold capitals. The list keeps its place across refreshes
  (ScrollToTop goes back to the start).

  A list whose rows may be dragged sets list.drag = function(rowData)
  returning what the drag carries (nil: that row can't be dragged); the
  rest is DragDrop.lua's. While a drag is on, every list row's click is
  ignored (until the frame after it ends), and the list it came from
  keeps its rows as they were until it ends, however often its tab
  redraws them.
-----------------------------------------------------------------------]]

local _, ns = ...
local L = ns.L

local UI = {}
ns.UI = UI

local S = ns.Skin

-- INNOMINATE: fixed window dimensions. Every player sees the exact same
-- layout (1170 x 815 UI units); only the uniform scale can go below 1
-- when UIParent is too small to hold the window with a safety margin.
local DEFAULT_W, DEFAULT_H = 1170, 815
local SCREEN_MARGIN = 20

local TICK_SECONDS = 5

-- (1.4.1) The tabs whose redraw is costly and whose clock-driven text
-- moves by the minute at the finest: on the ticker they redraw every
-- CALM_SECONDS, unless the mouse has been over the window within
-- ACTIVE_SECONDS (a status line then clears on time, a countdown moves
-- every tick). A change in the guild's data redraws at once, as before.
local CALM_SECONDS   = 30
local ROSTER_TICK_SECONDS = 60
local ROSTER_NOTIFY_GAP   = 10
local ACTIVE_SECONDS = 90
local CALM = {
    manager = true, professions = true, rankings = true, raids = true, loot = true, builder = true, groups = true, attendance = true, softres = true,
}
local lastDraw, lastActive = -math.huge, -math.huge

local ROW_HEIGHT = S.ROW_HEIGHT
-- Inset of a row's outermost cells from its edges, and the space kept
-- between neighbouring cells.
local PAD, GAP   = 6, 6
-- The scrollbar's inset from a list panel's right edge; the scroll area
-- ends as far again short of the bar.
local LIST_BAR_GAP = 3

-- The header bar across the top, the sidebar down the left, and where a
-- tab's pane goes: in from the sidebar and the right edge, under the
-- header, above the footer row.
local HEADER_H  = 90
local SIDEBAR_W = 186
local PANE_X, PANE_GAP, FOOTER_H = 12, 10, 40

-- The sidebar's insides: where the first caption goes, a caption's and
-- an entry's height, the space between two groups, the icon, where the
-- label starts and the room kept to its right, and the active bar.
local NAV_TOP     = 10
local CAPTION_H   = 18
local ENTRY_H     = 28
local MIN_ENTRY_H = 16      -- 1.3.5: the Guild Master's twenty fit 780 x 500 (1.1.0's nineteen: 17)
local GROUP_GAP   = 6
local ICON_X, ICON_SIZE = 14, 16
local LABEL_X     = ICON_X + ICON_SIZE + 8
local LABEL_RIGHT = 8
local ACTIVE_BAR  = 4

-- The sidebar's groups, in order. The labels are keys, drawn as L[label]
-- (plain literals here).
local GROUPS = {
    { key = "guild", label = "Guild" },
    { key = "raids", label = "Raids" },
    { key = "pvp",   label = "PvP" },
    { key = "rules", label = "Rules" },
    { key = "admin", label = "Admin" },
}
-- The same labels, marked for the coverage check (tests/guild/check_locale.js).
ns.Lkey("Guild")
ns.Lkey("Raids")
ns.Lkey("PvP")
ns.Lkey("Rules")
ns.Lkey("Admin")
local GROUP_RANK = {}
for i, g in ipairs(GROUPS) do
    GROUP_RANK[g.key] = i
end

-- 1.3.5: the order inside a group, by tab id, for the tabs listed here;
-- the rest of a group comes after them, A to Z.
local ORDER = {
    statistics = 0, characters = 1, roster = 2, groupfinder = 3, professions = 4, rankings = 5,
    raids = 1, groups = 2, builder = 3, attendance = 4, softres = 5, bossProgress = 6, loot = 7,
    rulesTree = 0, guildCode = 1,
    transfer = 0, recruitment = 1, manager = 2, optimization = 3, settings = 4,
}

-- Where a tab whose file registers no group goes (the Guild Manager's
-- file is the last to learn about groups).
local KNOWN = {
    manager = { group = "admin", icon = "Interface\\Icons\\INV_Misc_Gear_01" },
}

-- The tab the window opens on when nothing else is asked for.
local HOME = "statistics"

local WAITING_TEXT = ns.Lkey("Reading the guild roster…")

local window, ticker, menu, actions

-- Registered tabs in sidebar order: { def = what the tab registered,
-- button, pane, built, broken, visible, waiting, held }. The tab's own
-- table is never written to.
local entries = {}
local byId    = {}
local current

-- A tab clicked (or shown by code) since the window opened: the window
-- then stays where the player put it.
local userPicked = false
-- A tab UI.open asked for while the rank was still loading: opened, or
-- its reason printed, once the rank is known.
local pending

local NO_CELLS = {}

-- ---------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------

--- Call a tab's build or refresh with its pane. True if it ran without
--- an error.
local function protected(fn, pane)
    if not fn then
        return true
    end

    local handler = geterrorhandler and geterrorhandler()
    if not handler then
        -- Outside the client (tests): unprotected, so it fails loudly.
        fn(pane)

        return true
    end

    -- xpcall, not pcall: the handler runs where the error happened, so
    -- the report carries the tab's own stack, not this line's. A closure
    -- because Lua 5.1's xpcall passes no arguments on.
    return (xpcall(function() fn(pane) end, handler))
end

--- What a tab's shown() or noAccess() returns, protected the same way:
--- nil if it raised an error (reported, as above).
local function ask(fn)
    local handler = geterrorhandler and geterrorhandler()
    if not handler then
        return fn()
    end

    local ok, result = xpcall(fn, handler)

    return ok and result or nil
end

--- "5 min", "3 h", "1 day", "4 days": how long, never under a minute.
local function span(seconds)
    if seconds < 3600 then
        return string.format(L["%d min"], math.floor(seconds / 60))
    elseif seconds < 86400 then
        return string.format(L["%d h"], math.floor(seconds / 3600))
    end

    local days = math.floor(seconds / 86400)

    return days == 1 and L["1 day"] or string.format(L["%d days"], days)
end

--- A realm time as the tabs show it: "just now", "5 min ago", "3 h ago",
--- "2 days ago", or "in 3 days" for one still to come. Within a minute
--- either way is "just now": another client's clock can be a little
--- ahead of ours.
function UI.ago(t)
    t = tonumber(t)
    if not t then
        return ""
    end

    local seconds = ns.now() - t
    if seconds > -60 and seconds < 60 then
        return L["just now"]
    elseif seconds < 0 then
        return L["in %s"]:format(span(-seconds))
    end

    return L["%s ago"]:format(span(seconds))
end

--- "Thrall" in Thrall's class colour; uncoloured if the class is unknown.
function UI.classColoured(fullName, classFile)
    local short  = ns.shortName(fullName)
    local colour = ns.usable(classFile) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]

    if colour and colour.colorStr then
        return "|c" .. colour.colorStr .. short .. "|r"
    elseif colour and colour.r then
        -- Clients old enough to have no colorStr still have r, g, b.
        return string.format("|cff%02x%02x%02x", math.floor(colour.r * 255 + 0.5),
            math.floor(colour.g * 255 + 0.5), math.floor(colour.b * 255 + 0.5)) .. short .. "|r"
    end

    return short
end

-- ---------------------------------------------------------------------
-- Footer
-- ---------------------------------------------------------------------

local function sourceText()
    if not ns.myGuild() then
        return L["Not in a guild"]
    end

    local kind, asOf, from = ns.Store.source()

    if kind == "shared" then
        if not asOf then
            return L["Nothing saved yet"]
        end

        return L["Last change by %s · %s"]:format(from and ns.shortName(from) or L["someone"], UI.ago(asOf))
    end

    return L["Asking the guild for roles and raid groups…"]
end

local function footerText()
    return sourceText()
end

-- ---------------------------------------------------------------------
-- List widget
-- ---------------------------------------------------------------------

local List = {}
List.__index = List

-- Where each column's text starts and ends, as anchor points on the row:
-- columns before the fill column count from the row's left edge, those
-- after it from the right, and the fill column takes what is between.
-- Anchors rather than pixel positions, so cells follow the row when the
-- window is resized without being laid out again.
local function columnEdges(columns)
    local fill
    for i, c in ipairs(columns) do
        if c.fill then
            fill = i
            break
        end
    end

    local edges = {}
    local x = PAD
    for i = 1, fill and (fill - 1) or #columns do
        local w = columns[i].width or 80
        edges[i] = { left = { "LEFT", x }, right = { "LEFT", x + w - GAP } }
        x = x + w
    end

    if fill then
        local xr = PAD
        for i = #columns, fill + 1, -1 do
            local w = columns[i].width or 80
            edges[i] = { left = { "RIGHT", -(xr + w - GAP) }, right = { "RIGHT", -xr } }
            xr = xr + w
        end
        edges[fill] = { left = { "LEFT", x }, right = { "RIGHT", -xr } }
    end

    return edges
end

--- Is a drag on? (DragDrop loads after this file.)
local function dragging()
    return ns.DragDrop ~= nil and ns.DragDrop.active() ~= nil
end

local function newRow(list, i)
    local content = list.content

    -- Pinned to both edges of the scroll child, not given a width.
    local r = CreateFrame("Button", nil, content)
    r:SetHeight(ROW_HEIGHT)
    r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
    r:SetPoint("RIGHT", content, "RIGHT", 0, 0)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.list = list

    -- Every other row a shade lighter, under the bands below.
    r.zebra = r:CreateTexture(nil, "BACKGROUND", nil, -1)
    r.zebra:SetAllPoints()
    r.zebra:SetColorTexture(S.colour.text[1], S.colour.text[2], S.colour.text[3], 0.035)
    r.zebra:Hide()

    r.band = r:CreateTexture(nil, "BACKGROUND")
    r.band:SetAllPoints()
    r.band:Hide()

    -- A gold bar on the left of a selected row, so selection reads even
    -- where the band colour is close to the panel's.
    r.mark = r:CreateTexture(nil, "BORDER")
    r.mark:SetColorTexture(S.colour.gold[1], S.colour.gold[2], S.colour.gold[3], 0.9)
    r.mark:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
    r.mark:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
    r.mark:SetWidth(3)
    r.mark:Hide()

    r.hover = r:CreateTexture(nil, "BORDER")
    r.hover:SetAllPoints()
    r.hover:SetColorTexture(S.colour.gold[1], S.colour.gold[2], S.colour.gold[3], 0.07)
    r.hover:Hide()

    r.cells, r.ends = {}, {}

    r:SetScript("OnClick", function(self, button)
        -- The click that ends or cancels a drag is no click.
        if ns.DragDrop and ns.DragDrop.blocksClicks() then
            return
        end

        local data = self.data
        if data and data.onClick then
            data.onClick(data, button, self)
        end
    end)

    r:SetScript("OnEnter", function(self)
        local data = self.data
        if not data or dragging() then
            return
        end

        -- Only rows that do something on a click look clickable.
        if data.onClick or data.highlight then
            self.hover:Show()
        end

        if data.tooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            data.tooltip(GameTooltip)
            GameTooltip:Show()
        end
    end)

    r:SetScript("OnLeave", function(self)
        self.hover:Hide()
        GameTooltip:Hide()
    end)

    -- The drag opt-in (list.drag): what this row carries, read from its
    -- data as it is when the drag starts.
    r:SetScript("OnDragStart", function(self)
        local data, l = self.data, self.list
        if not (data and l.drag and ns.DragDrop) or data.header then
            return
        end

        local payload = l.drag(data)
        if payload ~= nil then
            self.hover:Hide()
            GameTooltip:Hide()
            ns.DragDrop.start(payload, self, l)
        end
    end)
    r:SetScript("OnDragStop", function(self)
        if ns.DragDrop then
            ns.DragDrop.release(self)
        end
    end)

    list.pool[i] = r

    return r
end

local function styleCells(r, header)
    for _, fs in ipairs(r.cells) do
        -- Font first: setting a font object resets the text colour too.
        fs:SetFontObject(header and "GameFontNormalSmall" or "GameFontHighlightSmall")
        fs:SetTextColor(unpack(header and S.colour.gold or S.colour.text))
    end
end

--- A blank row between sections (TabGroups' between teams): it starts
--- the stripes again rather than taking one.
local function isSpacer(data)
    if data.header or data.onClick or data.tooltip then
        return false
    end

    for _, text in pairs(data.cells or NO_CELLS) do
        if text ~= "" then
            return false
        end
    end

    return true
end

local function drawRow(list, r, data, striped)
    local columns, edges = list.columns, list.edges
    local n      = #columns
    local cells  = data.cells or NO_CELLS
    local header = data.header and true or false

    -- New columns: every cell's anchors are recomputed.
    if r.version ~= list.version then
        r.version = list.version
        r.ends = {}
    end

    local created = false
    for i = #r.cells + 1, n do
        local fs = S.text(r, "", false, "GameFontHighlightSmall")
        -- One line per row; what does not fit ends in an ellipsis.
        fs:SetWordWrap(false)
        r.cells[i] = fs
        created = true
    end

    if created or r.header ~= header then
        styleCells(r, header)
        r.header = header
    end

    for i = 1, n do
        local fs   = r.cells[i]
        local text = cells[i]

        if text == nil then
            fs:Hide()
        else
            -- A cell spans the columns after it that the row leaves nil:
            -- a header row with a single cell runs the whole width.
            local last = i
            while last < n and cells[last + 1] == nil do
                last = last + 1
            end

            if r.ends[i] ~= last then
                r.ends[i] = last
                local from, to = edges[i].left, edges[last].right
                fs:ClearAllPoints()
                fs:SetPoint("LEFT", r, from[1], from[2], 0)
                fs:SetPoint("RIGHT", r, to[1], to[2], 0)
                fs:SetJustifyH(columns[i].justify or "LEFT")
            end

            -- Header rows in small capitals, their colours and icons kept.
            fs:SetText(header and S.caps(tostring(text)) or tostring(text))
            fs:Show()
        end
    end

    -- Cells left over from a list that once had more columns.
    for i = n + 1, #r.cells do
        r.cells[i]:Hide()
    end

    local padL, padT, padR, padB = 0, 0, 0, 0
    if data.bandPad then
        padL = tonumber(data.bandPad[1]) or 0
        padT = tonumber(data.bandPad[2]) or 0
        padR = tonumber(data.bandPad[3]) or 0
        padB = tonumber(data.bandPad[4]) or 0
    end
    if r.bandPadL ~= padL or r.bandPadT ~= padT or r.bandPadR ~= padR or r.bandPadB ~= padB then
        r.bandPadL, r.bandPadT, r.bandPadR, r.bandPadB = padL, padT, padR, padB
        r.band:ClearAllPoints()
        r.band:SetPoint("TOPLEFT", r, "TOPLEFT", padL, -padT)
        r.band:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", padR, padB)
    end

    if data.fillColor then
        r.band:SetColorTexture(unpack(data.fillColor))
        r.band:Show()
    elseif header then
        r.band:SetColorTexture(S.colour.gold[1], S.colour.gold[2], S.colour.gold[3], 0.08)
        r.band:Show()
    elseif data.selected then
        r.band:SetColorTexture(unpack(S.colour.bgHover))
        r.band:Show()
    else
        r.band:Hide()
    end

    r.zebra:SetShown(striped and not header and not data.fillColor)
    r.mark:SetShown(data.selected and not data.noMark and true or false)

    if not data.onClick then
        r.hover:Hide()
    end

    -- A list that turned draggable after this row was made.
    if list.drag and not r.dragReady then
        r:RegisterForDrag("LeftButton")
        r.dragReady = true
    end
end

--- The columns, left to right: { width = n, justify = "LEFT"|"CENTER"|"RIGHT" }
--- or { fill = true } for the one that takes the room left over.
function List:SetColumns(columns)
    self.columns = columns or { { fill = true } }
    self.edges   = columnEdges(self.columns)
    self.version = self.version + 1

    if self.rows then
        self:SetRows(self.rows)
    end
end

-- 1.10.0: Opt-in virtual rows for giant read-only lists (Rankingi Zakonu).
-- Rows outside the viewport keep their data in self.rows; only a small fixed
-- pool of frames/fonts is created, so a 500-member guild isn't 500 UI rows.
-- The scrolling child still has the FULL height for the existing scrollbar.
function List:SetVirtualized(enabled)
    self.virtualized = enabled and true or false
    self.visibleRows = nil
    if self.rows then self:SetRows(self.rows) end
end

function List:DrawVisible()
    if not self.virtualized then return end
    if ns.DragDrop and ns.DragDrop.holds(self) then return end
    local rows = self.rows or {}
    local offset = math.max(0, tonumber(self.scroll.offset) or 0)
    local viewHeight = math.max(ROW_HEIGHT, tonumber(self.scroll:GetHeight()) or 0)
    local first = math.max(1, math.floor(offset / ROW_HEIGHT) - 1)
    local last = math.min(#rows, math.floor((offset + viewHeight) / ROW_HEIGHT) + 3)
    if first == self.visibleFirst and last == self.visibleLast
        and self.visibleRows == rows and self.visibleVersion == self.version then
        return
    end
    self.visibleFirst, self.visibleLast = first, last
    self.visibleRows, self.visibleVersion = rows, self.version

    local used = 0
    for index = first, last do
        used = used + 1
        local data = rows[index]
        local r = self.pool[used] or newRow(self, used)
        -- Pool position differs from the logical position inside the
        -- scroll child. Re-anchor only when this frame is recycled.
        if r.logicalIndex ~= index then
            r.logicalIndex = index
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
            r:SetPoint("RIGHT", self.content, "RIGHT", 0, 0)
            if GameTooltip and GameTooltip.GetOwner and GameTooltip:GetOwner() == r then
                GameTooltip:Hide()
            end
        end
        r.data = data
        data.frame = r
        drawRow(self, r, data, self.stripes and self.stripes[index])
        r:Show()
    end
    for i = used + 1, #self.pool do
        local r = self.pool[i]
        r.data = nil
        r:Hide()
    end
end

--- Draw these rows, reusing the pooled ones. Each row table also gets
--- .frame, the row it is drawn on (an anchor for a menu, say). While a
--- drag that started on one of this list's rows is on, the rows are kept
--- as they are and these are drawn once it ends (list.deferred).
function List:SetRows(rows)
    rows = rows or {}

    if ns.DragDrop and ns.DragDrop.holds(self) then
        self.deferred = rows

        return
    end
    self.deferred = nil
    self.rows = rows

    if self.virtualized then
        -- Keep the same zebra/header/spacer rules as the original list.
        -- This O(n) arithmetic pass creates NO frames and no font strings.
        local stripe, stripes = 0, {}
        for i, data in ipairs(rows) do
            if data.header or isSpacer(data) then stripe = 0
            else stripe = stripe + 1 end
            stripes[i] = stripe > 0 and stripe % 2 == 0
        end
        self.stripes = stripes
        self.visibleRows = nil
        self.content:SetHeight(math.max(1, #rows * ROW_HEIGHT))
        self.bar:Sync()
        self:DrawVisible()
        return
    end

    -- Striped in pairs: the second row of each pair, counted from the
    -- last header or spacer.
    local stripe = 0
    for i, data in ipairs(rows) do
        local r = self.pool[i] or newRow(self, i)
        r.data = data
        data.frame = r
        if data.header or isSpacer(data) then
            stripe = 0
        else
            stripe = stripe + 1
        end
        drawRow(self, r, data, stripe > 0 and stripe % 2 == 0)
        r:Show()
    end

    for i = #rows + 1, #self.pool do
        local r = self.pool[i]
        r.data = nil
        r:Hide()
    end

    self.content:SetHeight(math.max(1, #rows * ROW_HEIGHT))
    -- The bar follows the new height; a place past the new end comes
    -- back to it, any other place is kept.
    self.bar:Sync()
end

--- Back to the first row (after a filter change, say). The list keeps
--- its place across ordinary refreshes.
function List:ScrollToTop()
    S.scrollTo(self.scroll, 0)
end

--- Where the list is scrolled to, in pixels from the top.
function List:GetScroll()
    return S.scrollOffset(self.scroll)
end

--- Scroll to y pixels from the top (kept within the rows).
function List:SetScroll(y)
    return S.scrollTo(self.scroll, y)
end

function UI.newList(parent)
    local list = setmetatable({ pool = {}, version = 0 }, List)

    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    S.panel(frame, true)
    list.frame = frame

    -- No template: the skin's own flat bar, on the right.
    local scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(S.SCROLL_BAR_W + 2 * LIST_BAR_GAP), 4)
    scroll.offset = 0
    list.scroll = scroll

    -- A scroll child has no width of its own, so it follows the scroll
    -- frame's: the rows are pinned to its edges and resize with it.
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(math.max(1, scroll:GetWidth()), 1)
    scroll:SetScrollChild(content)
    scroll.child = content
    list.content = content

    local bar = S.scrollBar(frame, scroll)
    bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -LIST_BAR_GAP, -4)
    bar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -LIST_BAR_GAP, 4)
    list.bar = bar

    scroll:SetScript("OnSizeChanged", function(_, width)
        content:SetWidth(math.max(1, width or 1))
        bar:Sync()
        list:DrawVisible()
    end)
    -- S.scrollTo is used for wheel, scrollbar drag, paging and code-driven
    -- scrolling. OnVerticalScroll also covers internal bar range clamps.
    scroll:SetScript("OnVerticalScroll", function()
        list:DrawVisible()
    end)
    frame:HookScript("OnShow", function() list:DrawVisible() end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        S.scrollTo(self, S.scrollOffset(self) - (tonumber(delta) or 0) * S.SCROLL_STEP)
    end)

    list:SetColumns({ { fill = true } })

    return list
end

-- ---------------------------------------------------------------------
-- Dialogs
--
-- Every text goes in as an argument to the dialog's "%s", never as the
-- format itself, so a "%" in a name, a reason or the Discord channel
-- prints as itself. What a button does travels in the popup's data, not
-- in the definition: one definition serves every caller.
-- ---------------------------------------------------------------------

StaticPopupDialogs["FOREVERGUILD_CONFIRM"] = {
    text         = "%s",
    button1      = YES or "Yes",
    button2      = NO or "No",
    -- StaticPopup_Show's data argument: the function to run on Yes.
    OnAccept     = function(_, onAccept)
        if onAccept then
            onAccept()
        end
    end,
    timeout      = 0,
    whileDead    = true,
    hideOnEscape = true,
    -- Stay clear of the popup slots Blizzard's own dialogs use first.
    preferredIndex = 3,
}

-- A question with a named answer ("Claim"), for UI.ask.
StaticPopupDialogs["FOREVERGUILD_CLAIM"] = {
    text         = "%s",
    button1      = "Claim",
    button2      = CANCEL or "Cancel",
    OnAccept     = function(_, onAccept)
        if onAccept then
            onAccept()
        end
    end,
    timeout      = 0,
    whileDead    = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

-- Something to read before going on (what to do after a claim): one
-- button, and Escape doesn't dismiss it unread.
StaticPopupDialogs["FOREVERGUILD_INFO"] = {
    text         = "%s",
    button1      = OKAY or "Okay",
    timeout      = 0,
    whileDead    = true,
    hideOnEscape = false,
    preferredIndex = 3,
}

--- Ask a yes/no question; onAccept runs on Yes.
function UI.confirm(text, onAccept)
    StaticPopup_Show("FOREVERGUILD_CONFIRM", text, nil, onAccept)
end

--- Ask a question whose answer is a named button (acceptLabel, "Claim"
--- if nil) beside Cancel; onAccept runs on that button only.
function UI.ask(text, acceptLabel, onAccept)
    StaticPopupDialogs.FOREVERGUILD_CLAIM.button1 = acceptLabel or L["Claim"]
    StaticPopup_Show("FOREVERGUILD_CLAIM", text, nil, onAccept)
end

--- Tell the player something they need to read: one Okay button.
function UI.info(text)
    StaticPopup_Show("FOREVERGUILD_INFO", text)
end

-- ---------------------------------------------------------------------
-- Action menu (a member's right-click) and the role menu
-- ---------------------------------------------------------------------

local function placeAtCursor(frame, anchor)
    frame:ClearAllPoints()

    if anchor and anchor.IsMouseOver and not anchor:IsMouseOver() then
        frame:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    else
        local scale = UIParent:GetEffectiveScale()
        if not scale or scale <= 0 then
            scale = 1
        end
        local x, y = GetCursorPosition()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (x or 0) / scale - 8, (y or 0) / scale + 8)
    end
end

--- Both menus shut: their items are a snapshot of the tab that opened
--- them, so they never outlive it on screen.
local function closeMenus()
    if menu then
        menu:Hide()
    end
    if actions then
        actions:Hide()
    end
end

-- The action menu's buttons: never narrower than this, and as wide as
-- the longest label needs ("Approve Malietho Solin…") up to the most;
-- the menu keeps a margin round them, and room for its title.
local ACTION_MIN_W, ACTION_MAX_W = 120, 300
local ACTION_LABEL_PAD           = 16
local ACTION_MARGIN              = 20
local ACTION_TITLE_PAD           = 36

--- A small menu of actions at the cursor. items: { { label, onClick,
--- disabled = bool, tip = text } }. A disabled line still shows its tip
--- (why it is disabled). Returns the menu frame.
function UI.actionMenu(anchor, title, items)
    if not actions then
        actions = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        S.panel(actions, true)
        actions:SetWidth(140)
        actions:SetFrameStrata("FULLSCREEN_DIALOG")
        actions:SetClampedToScreen(true)
        actions:EnableMouse(true)
        actions:Hide()
        actions.title = S.text(actions, "", true)
        actions.title:SetPoint("TOPLEFT", actions, "TOPLEFT", 10, -10)
        actions.title:SetPoint("RIGHT", actions, "RIGHT", -26, 0)
        actions.title:SetWordWrap(false)
        S.closeButton(actions)
        actions.buttons = {}
        tinsert(UISpecialFrames, "InnominateActionMenu")
        _G.InnominateActionMenu = actions
    end

    -- The role menu and this one never show together.
    if menu then
        menu:Hide()
    end

    actions.title:SetText(title or "")

    local y, widest = -30, 0
    for i, item in ipairs(items) do
        local b = actions.buttons[i]
        if not b then
            b = S.button(actions, "", ACTION_MIN_W, 20)
            -- The skin's hover look, kept under the tooltip set below.
            b.skinEnter, b.skinLeave = b:GetScript("OnEnter"), b:GetScript("OnLeave")
            -- The client runs a disabled button's OnEnter only when told
            -- to, and a disabled line's tip is the reason it is disabled.
            if b.SetMotionScriptsWhileDisabled then
                b:SetMotionScriptsWhileDisabled(true)
            end
            actions.buttons[i] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOP", actions, "TOP", 0, y)
        b:SetText(item.label)
        b:SetEnabled(not item.disabled)
        b:SetScript("OnClick", function()
            actions:Hide()
            if item.onClick then
                item.onClick()
            end
        end)
        b:SetScript("OnEnter", function(self)
            if self.skinEnter then
                self.skinEnter(self)
            end
            if item.tip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(item.tip, 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave", function(self)
            if self.skinLeave then
                self.skinLeave(self)
            end
            GameTooltip:Hide()
        end)
        b:Show()
        widest = math.max(widest, tonumber(b.label:GetStringWidth()) or 0)
        y = y - 22
    end
    for i = #items + 1, #actions.buttons do
        actions.buttons[i]:Hide()
    end

    -- Every button as wide as the longest label, and the menu round them
    -- (and its title, up to the same limit).
    local buttonW = math.min(ACTION_MAX_W, math.max(ACTION_MIN_W, math.ceil(widest) + ACTION_LABEL_PAD))
    for i = 1, #items do
        actions.buttons[i]:SetWidth(buttonW)
    end
    local titleW = tonumber(actions.title:GetStringWidth()) or 0
    actions:SetWidth(math.min(ACTION_MAX_W + ACTION_MARGIN,
        math.max(buttonW + ACTION_MARGIN, math.ceil(titleW) + ACTION_TITLE_PAD)))

    actions:SetHeight(-y + 6)
    placeAtCursor(actions, anchor)
    actions:Show()
    actions:Raise()
    actions.items = items

    return actions
end

--- The column of a list row the mouse is over, or nil: for a header row
--- whose cells do different things (the roster's sort).
function UI.cellUnderMouse(rowFrame)
    if type(rowFrame) ~= "table" or type(rowFrame.cells) ~= "table" then
        return nil
    end

    for i, fs in ipairs(rowFrame.cells) do
        if fs:IsShown() and fs.IsMouseOver and fs:IsMouseOver() then
            return i
        end
    end

    return nil
end

local function buildMenu()
    menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    S.panel(menu, true)
    menu:SetWidth(120)
    -- Above the window, which sits at HIGH.
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    menu:Hide()

    local title = S.text(menu, L["Set role"], true)
    title:SetPoint("TOPLEFT", menu, "TOPLEFT", 10, -10)

    S.closeButton(menu)

    menu.buttons = {}
    local y = -30

    local function choice(key, role, label)
        local b = S.button(menu, label, 100, 20)
        b:SetPoint("TOP", menu, "TOP", 0, y)
        b:SetScript("OnClick", function()
            -- Hidden before the callback, so the callback may open it again.
            local pick = menu.onPick
            menu.onPick = nil
            menu:Hide()
            if pick then
                pick(role)
            end
        end)
        menu.buttons[key] = b
        y = y - 22
    end

    for _, role in ipairs(S.roleOrder) do
        choice(role, role, S.roleText(role))
    end
    choice("clear", nil, L["Clear"])

    menu:SetHeight(-y + 6)
end

--- A small flyout: Tank / Healer / DPS / Clear. onPick gets "T", "H",
--- "D" or nil, once, and the flyout closes. It opens at the cursor when
--- the anchor is what was just clicked (the usual case), under the anchor
--- otherwise. A list row table stands for the row it is drawn on.
function UI.roleMenu(anchor, onPick)
    if not menu then
        buildMenu()
    end
    if actions then
        actions:Hide()
    end

    if type(anchor) == "table" and not anchor.GetCenter then
        anchor = anchor.frame
    end

    menu.onPick = onPick
    menu:ClearAllPoints()

    if anchor and not anchor:IsMouseOver() then
        menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    else
        local scale = UIParent:GetEffectiveScale()
        if not scale or scale <= 0 then
            scale = 1
        end
        local x, y = GetCursorPosition()
        menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (x or 0) / scale - 8, (y or 0) / scale + 8)
    end

    menu:Show()
    menu:Raise()

    return menu
end

-- ---------------------------------------------------------------------
-- Which tabs are in the sidebar
-- ---------------------------------------------------------------------

--- The label a tab is shown by, in the player's language: tabs register
--- the English (ns.Lkey) and it is translated here, where it is drawn.
local function labelOf(e)
    local label = e.def.label
    if type(label) == "string" then
        return L[label]
    end

    return e.def.id
end

--- The sidebar group a tab is in (a key of GROUPS), or nil for none.
local function groupOf(e)
    local g = e.def.group
    if g == nil and KNOWN[e.def.id] then
        g = KNOWN[e.def.id].group
    end

    return GROUP_RANK[g] and g or nil
end

local function iconOf(e)
    local icon = e.def.icon
    if icon == nil and KNOWN[e.def.id] then
        icon = KNOWN[e.def.id].icon
    end

    return icon
end

--- Has the roster been read far enough to know this character's rank?
local function rosterRead()
    local me = ns.me()

    return me ~= nil and ns.Store.member(me) ~= nil
end

--- Is this tab in the sidebar, and is it only there because the roster
--- has not been read yet (waiting)? A tab with no shown() always is.
local function gate(e)
    -- Only the navigation/UI is optional. Store/Config still read the roster
    -- for permissions, ranks, stats and synchronization.
    if e.def.id == "roster" and ns.settings and ns.settings.disableRosterTab == true then
        return false, false
    end
    local shown = e.def.shown
    if not shown then
        return true, false
    end

    -- Nobody's rank is known yet: not "no right", just not yet. Nor is
    -- it while the client says we're in a guild but not yet which (the
    -- name can lag at login).
    if not ns.myGuild() then
        if IsInGuild() then
            return true, true
        end

        return false, false
    end

    if not rosterRead() then
        return true, true
    end

    return ask(shown) and true or false, false
end

--- Why a hidden tab can't be opened, and whether that is only because
--- the rank is still loading (it may yet open by itself).
local function closedReason(e)
    if not ns.myGuild() then
        if IsInGuild() then
            return L["Still loading your guild rank…"], true
        end

        return L["You're not in a guild."], false
    end

    if not (rosterRead() and ns.Config.synced()) then
        return L["Still loading your guild rank…"], true
    end

    local why = e.def.noAccess and ask(e.def.noAccess)
    if type(why) == "string" and why ~= "" then
        return why, false
    end

    return L["You can't open %s."]:format(labelOf(e)), false
end

--- The tab the window falls back to (a tab not asked for, a hidden one,
--- nothing remembered): the Roster, while it is in the sidebar, else the
--- first entry that is. (My Characters is listed above it.)
local function firstShown()
    local home = byId[HOME]
    if home and home.visible then
        return home
    end

    for _, e in ipairs(entries) do
        if e.visible then
            return e
        end
    end

    return nil
end

--- Sidebar order: by group, then ORDER, then label A to Z (case aside),
--- then id.
local function tabBefore(a, b)
    local ga = GROUP_RANK[groupOf(a)] or (#GROUPS + 1)
    local gb = GROUP_RANK[groupOf(b)] or (#GROUPS + 1)
    if ga ~= gb then
        return ga < gb
    end

    local oa, ob = ORDER[a.def.id] or math.huge, ORDER[b.def.id] or math.huge
    if oa ~= ob then
        return oa < ob
    end

    local la, lb = labelOf(a):lower(), labelOf(b):lower()
    if la ~= lb then
        return la < lb
    end

    return a.def.id < b.def.id
end

-- ---------------------------------------------------------------------
-- The sidebar
-- ---------------------------------------------------------------------

--- An entry's look: the active one with its bar, the hover face and a
--- gold label; another under the mouse with a faint band.
local function paintEntry(b)
    local active = b.selected == true
    b.bar:SetShown(active)
    b.band:SetShown(active)
    b.label:SetTextColor(unpack((active or b.hovered) and S.colour.gold or S.colour.text))
end

-- Only the hovered entry animates, for 0.16 s; no permanent OnUpdate.
local function fadeEntry(b, target)
    b.hoverFrom = b.hoverGlow:GetAlpha()
    b.hoverElapsed = 0
    b.hoverGlow:Show()
    b:SetScript("OnUpdate", ns.Performance.script("OnUpdate UI sidebar hover", function(self, elapsed)
        self.hoverElapsed = self.hoverElapsed + elapsed
        local t = math.min(1, self.hoverElapsed / 0.16)
        local eased = 1 - (1-t)*(1-t)
        self.hoverGlow:SetAlpha(self.hoverFrom + (target-self.hoverFrom)*eased)
        if t >= 1 then
            self:SetScript("OnUpdate", nil)
            if target == 0 then self.hoverGlow:Hide() end
        end
    end))
end

--- The tab's icon, or none (and nothing drawn) if the client won't take it.
local function setIcon(b, icon)
    local ok, set = false, nil
    if icon ~= nil then
        ok, set = pcall(b.icon.SetTexture, b.icon, icon)
    end

    if ok and set ~= false then
        if icon == "Interface\\AddOns\\Innominate\\Assets\\TabRoster.tga" or icon == "Interface\\AddOns\\Innominate\\Assets\\TabProfessions.tga" then
            b.icon:SetTexCoord(0, 1, 0, 1)
            b.icon:SetSize(20, 20)
        else
            b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            b.icon:SetSize(ICON_SIZE, ICON_SIZE)
        end
        b.icon:Show()
    else
        b.icon:Hide()
    end
end

--- The entry's label, whole if it fits, else cut to an ellipsis with the
--- whole one kept for its tooltip.
local function fitLabel(b, text)
    local fs = b.label
    fs:SetWidth(0)
    b:SetText(text)

    local room = SIDEBAR_W - LABEL_X - LABEL_RIGHT
    local w = tonumber(fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()) or 0
    if w > room then
        fs:SetWidth(room)
        b.fullLabel = text
    else
        b.fullLabel = nil
    end
end

--- Which tabs are in the sidebar, and where: by group, each group under
--- its caption.
local function layoutTabs()
    if not window then
        return
    end

    -- Sorted again by the label as shown: the language is only known
    -- once the settings have loaded, after the tabs registered.
    table.sort(entries, tabBefore)

    local list, keys = {}, {}
    for _, e in ipairs(entries) do
        e.visible, e.waiting = gate(e)
        if e.visible then
            list[#list + 1] = e
            keys[#keys + 1] = e.def.id .. "\031" .. tostring(groupOf(e)) .. "\031" .. labelOf(e)
        elseif e.button:IsShown() then
            e.button:Hide()
        end
    end
    local signature = tostring(window:GetHeight()) .. "\030" .. table.concat(keys, "\030")
    if window.innoLayoutSignature == signature then return end
    window.innoLayoutSignature = signature

    -- The entries' height: 28 px, or less (not under 16) when that many
    -- would run past the sidebar's foot (2.0.1's tabs at 780 x 500).
    local fixed, last = NAV_TOP, false
    for i, e in ipairs(list) do
        local g = groupOf(e)
        if g ~= last then
            fixed = fixed + (i > 1 and GROUP_GAP or 0) + ((g and window.captions[g]) and CAPTION_H or 0)
            last = g
        end
    end
    local entryH = ENTRY_H
    local height = tonumber(window:GetHeight())
    if height and #list > 0 then
        local room = height - HEADER_H - 1 - fixed
        if #list * ENTRY_H > room then
            entryH = math.max(MIN_ENTRY_H, math.floor(room / #list))
        end
    end
    window.entryHeight = entryH

    local side = window.sidebar
    local layout, captioned = {}, {}
    local y, group = NAV_TOP, false
    for i, e in ipairs(list) do
        local g = groupOf(e)
        if g ~= group then
            if i > 1 then
                y = y + GROUP_GAP
            end
            group = g
            local caption = g and window.captions[g]
            if caption then
                caption:SetText(S.caps(L[GROUPS[GROUP_RANK[g]].label]))
                caption:ClearAllPoints()
                caption:SetPoint("TOPLEFT", side, "TOPLEFT", ICON_X, -y - 4)
                caption:Show()
                captioned[g] = true
                y = y + CAPTION_H
            end
        end

        local b = e.button
        fitLabel(b, labelOf(e))
        b:SetHeight(entryH)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", side, "TOPLEFT", 0, -y)
        b:SetPoint("RIGHT", side, "RIGHT", 0, 0)
        b:Show()

        layout[#layout + 1] = { id = e.def.id, group = g, x = 0, y = y, width = SIDEBAR_W, label = labelOf(e) }
        y = y + entryH
    end

    for key, caption in pairs(window.captions) do
        if not captioned[key] then
            caption:Hide()
        end
    end

    window.tabLayout = layout
end

--- The tab on screen: its pane, or the roster-reading note in its place
--- while it waits. Built the first time it is drawn.
local function present()
    local e = current
    local waiting = e ~= nil and e.waiting == true

    for _, other in ipairs(entries) do
        local on = other == e and not waiting
        if other.pane:IsShown() ~= on then
            other.pane:SetShown(on)
        end
    end
    window.waitPane:SetShown(waiting)

    if e and not waiting and not e.built then
        -- Marked built before it runs: a build that fails half way is not
        -- run again over its own leftovers, and its tab stops refreshing
        -- rather than raising the same error every few seconds.
        e.built = true
        if not protected(e.def.build, e.pane) then
            e.broken = true
            local note = S.text(e.pane, L["This tab hit an error. /reload to try again."], true)
            note:SetPoint("CENTER")
        end
    end
end

--- Put a tab on screen. Never writes the remembered tab: the callers
--- that mean to (a click, UI.open) do. A drag in progress ends with the
--- tab it was on.
local function showEntry(e)
    -- A deliberate tab switch should show a fresh roster immediately;
    -- global notifications and hovering should not rebuild it.

    if e ~= current and ns.DragDrop then
        ns.DragDrop.cancel("tab")
    end
    closeMenus()
    current = e

    for _, other in ipairs(entries) do
        other.button.selected = other == e
        paintEntry(other.button)
    end

    present()
end

--- After a layout: the tab on screen still allowed, or the first one in
--- its place (saying why if a right was lost); the remembered tab once
--- it shows, unless the player has picked one since the window opened.
local function settle()
    if current and not current.visible then
        if current.held then
            ns.print(L["%s closed: you no longer have the right."]:format(labelOf(current)), ns.C.warn)
        end
        current = nil
    end

    local want = byId[ns.settings.windowTab]
    if want and not want.visible then
        want = nil
    end

    if not current then
        local e = want or firstShown()
        if e then
            showEntry(e)
        end
    elseif want and want ~= current and not userPicked then
        showEntry(want)
    end

    -- Asked for while the rank was loading (or the roster unread, the tab
    -- only waiting): opened (above) once shown on its right, or the
    -- reason now that it is known, and the tab on screen remembered.
    local p = pending and byId[pending]
    if p and p == current and not p.waiting then
        pending = nil
    elseif p and not p.visible then
        local why, loading = closedReason(p)
        if not loading then
            pending = nil
            ns.print(why, ns.C.warn)
            if current then
                ns.settings.windowTab = current.def.id
            end
        end
    elseif pending and not p then
        pending = nil
    end

    for _, e in ipairs(entries) do
        -- Shown on its right, not just while the roster was being read.
        e.held = e.visible and not e.waiting
    end
end

--- A hidden tab was asked for: say why in chat, and remember it if it
--- may yet open by itself. Returns the tab to show instead.
local function refuse(e)
    local why, loading = closedReason(e)
    ns.print(why, ns.C.warn)

    local first = firstShown()
    if loading then
        ns.settings.windowTab = e.def.id
        pending = e.def.id
        userPicked = false
    elseif first then
        ns.settings.windowTab = first.def.id
    end

    return first
end

-- ---------------------------------------------------------------------
-- Window
-- ---------------------------------------------------------------------

local function remember()
    local point, _, relative, x, y = window:GetPoint()
    ns.settings.windowPos = { point, relative, x, y }
end

-- Only SHRINK on small viewports. Use UIParent dimensions (UI units), not
-- physical monitor pixels, to honour the player's existing WoW UI Scale.
-- SetScale preserves the proportions of text, art, navigation and panels.
local function fitWindowToScreen()
    if not window then return 1 end
    local screenW = UIParent:GetWidth()
    local screenH = UIParent:GetHeight()
    if not screenW or not screenH or screenW <= 0 or screenH <= 0 then
        window:SetScale(1)
        return 1
    end

    local usableW = math.max(1, screenW - SCREEN_MARGIN * 2)
    local usableH = math.max(1, screenH - SCREEN_MARGIN * 2)
    local maxFit = math.min(usableW / DEFAULT_W, usableH / DEFAULT_H)
    local preferred = tonumber(ns.settings.windowScale) or 1
    preferred = math.max(0.55, math.min(1.25, preferred))
    local scale = math.max(0.20, math.min(preferred, maxFit))
    window:SetScale(scale)
    return scale
end

--- Where a tab's pane goes (and the note shown in its place).
local function placePane(f)
    f:SetPoint("TOPLEFT", window, "TOPLEFT", SIDEBAR_W + PANE_X, -(HEADER_H + PANE_GAP))
    f:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -PANE_X, FOOTER_H)
end

local function makeTabFrames(e)
    local id = e.def.id

    -- Its place comes from layoutTabs.
    local b = CreateFrame("Button", nil, window.sidebar)
    b:SetHeight(ENTRY_H)
    b:RegisterForClicks("LeftButtonUp")

    b.band = b:CreateTexture(nil, "BACKGROUND")
    b.band:SetAllPoints()
    b.band:SetColorTexture(0.10, 0.31, 0.17, 0.85)
    b.band:Hide()
    b.hoverGlow = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.hoverGlow:SetAllPoints()
    b.hoverGlow:SetColorTexture(0.31, 0.43, 0.19, 0.35)
    b.hoverGlow:SetAlpha(0)
    b.hoverGlow:Hide()

    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetColorTexture(0.85, 0.73, 0.30, 0.96)
    b.bar:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.bar:SetWidth(ACTIVE_BAR)
    b.bar:Hide()

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ICON_SIZE, ICON_SIZE)
    b.icon:SetPoint("LEFT", b, "LEFT", ICON_X, 0)

    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.label:SetPoint("LEFT", b, "LEFT", LABEL_X, 0)
    b.label:SetJustifyH("LEFT")
    b.label:SetWordWrap(false)

    function b:SetText(t)
        self.label:SetText(t)
    end

    b:SetScript("OnClick", function()
        UI.showTab(id)
    end)
    -- The hover band, and a cut label's whole one.
    b:SetScript("OnEnter", function(self)
        self.hovered = true
        fadeEntry(self, 1)
        paintEntry(self)
        if self.fullLabel then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.fullLabel, 1, 1, 1)
            GameTooltip:Show()
            self.tipShown = true
        end
    end)
    b:SetScript("OnLeave", function(self)
        self.hovered = false
        fadeEntry(self, 0)
        paintEntry(self)
        if self.tipShown then
            self.tipShown = false
            GameTooltip:Hide()
        end
    end)

    b:SetScript("OnHide", function(self)
        self.hovered = false
        self:SetScript("OnUpdate", nil)
        self.hoverGlow:SetAlpha(0)
        self.hoverGlow:Hide()
        paintEntry(self)
    end)
    b:SetText(labelOf(e))
    setIcon(b, iconOf(e))
    b.selected = false
    paintEntry(b)
    b:Hide()
    e.button = b

    local pane = CreateFrame("Frame", nil, window)
    placePane(pane)
    pane:Hide()
    e.pane = pane

    window.tabButtons[id] = b
    window.panes[id]      = pane
end

-- The window may be resized from the bottom-right corner; panes stay anchored.

local function build()
    if window then
        return window
    end

    window = CreateFrame("Frame", "InnominateFrame", UIParent, "BackdropTemplate")
    S.panel(window)
    -- One outer rim only; avoid overlapping the banner.
    window:SetBackdropBorderColor(0, 0, 0, 0)
    -- Rich variant C: one clean matte under one atmospheric artwork layer.
    -- This hides the game world fully, avoids doubled backgrounds and keeps the
    -- content readable even over the scenic panel art.
    local matte = window:CreateTexture(nil, "BACKGROUND", nil, -1)
    matte:SetColorTexture(0.010, 0.042, 0.033, 0.96)
    matte:SetPoint("TOPLEFT", window, "TOPLEFT", 1, -1)
    matte:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -1, 1)
    window.innominateMatte = matte

    -- Soft scenic texture under every panel; actual controls stay interactive.
    local backdropArt = window:CreateTexture(nil, "BACKGROUND", nil, 0)
    backdropArt:SetTexture("Interface\\AddOns\\Innominate\\Assets\\Panel.tga")
    backdropArt:SetPoint("TOPLEFT", window, "TOPLEFT", 2, -2)
    backdropArt:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -2, 2)
    backdropArt:SetAlpha(0.24)
    window.innominateArt = backdropArt

    -- Very faint, atmospheric phoenix watermark.
    local watermark = window:CreateTexture(nil, "BACKGROUND", nil, 2)
    watermark:SetTexture("Interface\\AddOns\\Innominate\\Assets\\Phoenix.tga")
    watermark:SetSize(300, 167)
    watermark:SetPoint("TOPRIGHT", window, "TOPRIGHT", -150, -120)
    watermark:SetVertexColor(0.35, 0.82, 0.45, 0.035)
    window.innominateWatermark = watermark
    window:Hide()
    window.tabButtons, window.panes = {}, {}
    window.tabLayout = {}

    -- v1.5.17: the art has a fixed native aspect ratio, so the handle
    -- scales every element uniformly instead of stretching the banner.
    ns.settings.windowSize = nil
    window:SetSize(DEFAULT_W, DEFAULT_H)
    local initialScale = fitWindowToScreen()

    local pos = ns.settings.windowPos
    if pos and pos[1] and initialScale >= 1 then
        window:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
    else
        -- Saved coordinates from large monitors may be outside smaller
        -- screens, so always center the window when it must shrink.
        window:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end

    -- HIGH, not DIALOG: the confirm popups are DIALOG and must sit above.
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:SetResizable(false)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        remember()
    end)
    table.insert(UISpecialFrames, "InnominateFrame")   -- Escape closes it

    -- The header bar: a faint gold fade, the title, the guild's name, the
    -- close button; a rule under it.
    local band = window:CreateTexture(nil, "BACKGROUND", nil, 1)
    band:SetPoint("TOPLEFT", window, "TOPLEFT", 1, -1)
    band:SetPoint("TOPRIGHT", window, "TOPRIGHT", -1, -1)
    band:SetHeight(HEADER_H - 1)
    band:SetTexture("Interface\\AddOns\\Innominate\\Assets\\Banner.tga")
    -- v1.5.10: native 1168x89 user artwork is stored without scaling
    -- at top-left of a 2048x128 RGBA TGA. Draw only the 1168x89 region;
    -- this avoids the text and character distortion of previous banners.
    band:SetTexCoord(0, 1168 / 2048, 0, 89 / 128)
    band:SetVertexColor(1, 1, 1, 0.99)
    window.headerBand = band

    -- INNOMINATE 1.4.8: the complete banner includes the phoenix and
    -- entire ornate wordmark. Do not draw a second phoenix or title on top.
    -- Header stays one texture to prevent overlapping labels / cut-off art.

    local accent = window:CreateTexture(nil, "ARTWORK")
    -- Softened accent under the banner: less bright and only 1 px tall.
    accent:SetColorTexture(0.92, 0.73, 0.27, 0.28)
    accent:SetPoint("BOTTOMLEFT", band, "BOTTOMLEFT", 1, 1)
    accent:SetPoint("BOTTOMRIGHT", band, "BOTTOMRIGHT", -1, 1)
    accent:SetHeight(1)

    local rule = S.rule(window)
    rule:SetPoint("TOPLEFT", window, "TOPLEFT", 1, -HEADER_H)
    rule:SetPoint("TOPRIGHT", window, "TOPRIGHT", -1, -HEADER_H)
    rule:SetAlpha(0.18)
    window.headerRule = rule

    window.close = S.closeButton(window)
    window.close:ClearAllPoints()
    window.close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -9, -9)
    -- Keep the close control above the decorative rim, not behind it.
    window.close:SetFrameLevel(window:GetFrameLevel() + 31)

    -- Small 1:1 control above X: restore the original 1170x815 layout
    -- at 100% scale without stretching the HD banner. On screens too
    -- small to fit it, fitWindowToScreen applies the necessary cap.
    local resetScale = S.button(window, "1:1", 31, 18)
    resetScale:SetPoint("TOPRIGHT", window.close, "BOTTOMRIGHT", 0, -5)
    resetScale:SetFrameLevel(window:GetFrameLevel() + 31)
    resetScale:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:SetText("Oryginalny rozmiar okna", 1, 0.82, 0.35)
        GameTooltip:AddLine("Przywroc skale 100% i wycentruj okno INNOMINATE.", 0.86, 0.86, 0.82, true)
        GameTooltip:AddLine("Na malym ekranie rozmiar zostanie automatycznie dopasowany.", 0.65, 0.75, 0.69, true)
        GameTooltip:Show()
    end)
    resetScale:HookScript("OnLeave", function() GameTooltip:Hide() end)
    resetScale:SetScript("OnClick", function()
        ns.settings.windowScale = 1
        fitWindowToScreen()
        window:ClearAllPoints()
        window:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        remember()
    end)
    window.resetScaleButton = resetScale

    -- The ornate INNOMINATE / ZAKON BEZIMIENNYCH title is part of
    -- Assets/Banner.tga. The former guild-name text on the right is removed.

    -- The sidebar: down the left under the header, a shade off the
    -- window's face, a rule on its right; a caption per group.
    local side = CreateFrame("Frame", nil, window)
    side:SetPoint("TOPLEFT", window, "TOPLEFT", 1, -HEADER_H)
    side:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 1, 1)
    side:SetWidth(SIDEBAR_W - 1)
    side.bg = side:CreateTexture(nil, "BACKGROUND")
    side.bg:SetAllPoints()
    side.bg:SetColorTexture(0.012, 0.067, 0.048, 0.94)
    side.edge = side:CreateTexture(nil, "ARTWORK")
    side.edge:SetColorTexture(S.colour.edge[1], S.colour.edge[2], S.colour.edge[3], 0.35)
    side.edge:SetWidth(1)
    side.edge:SetPoint("TOPRIGHT", side, "TOPRIGHT", 0, 0)
    side.edge:SetPoint("BOTTOMRIGHT", side, "BOTTOMRIGHT", 0, 0)
    window.sidebar = side

    -- Dark, fully opaque base across the footer gap and sidebar gutter.
    -- Drawn behind tab content so it does not affect clicks or text.
    local contentMatte = window:CreateTexture(nil, "BACKGROUND", nil, 3)
    contentMatte:SetPoint("TOPLEFT", window, "TOPLEFT", SIDEBAR_W, -HEADER_H)
    contentMatte:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -1, FOOTER_H)
    contentMatte:SetColorTexture(0.010, 0.051, 0.038, 0.99)
    window.innominateContentMatte = contentMatte

    local footerFrame = CreateFrame("Frame", nil, window)
    footerFrame:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", SIDEBAR_W + 1, 1)
    footerFrame:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -1, 1)
    footerFrame:SetHeight(FOOTER_H - 1)
    footerFrame:SetFrameLevel(window:GetFrameLevel() + 25)
    window.footerFrame = footerFrame

    local footerBand = footerFrame:CreateTexture(nil, "BACKGROUND")
    footerBand:SetTexture("Interface\\AddOns\\Innominate\\Assets\\Footer.tga")
    footerBand:SetAllPoints()
    footerBand:SetAlpha(1)
    window.footerBand = footerBand

    local footerMatte = footerFrame:CreateTexture(nil, "BORDER")
    footerMatte:SetColorTexture(0.01, 0.05, 0.04, 0.62)
    footerMatte:SetAllPoints()
    window.footerMatte = footerMatte

    local footerRule = footerFrame:CreateTexture(nil, "ARTWORK")
    footerRule:SetColorTexture(0.86, 0.66, 0.23, 0.40)
    footerRule:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 0, 0)
    footerRule:SetPoint("TOPRIGHT", footerFrame, "TOPRIGHT", 0, 0)
    footerRule:SetHeight(1)
    window.footerRule = footerRule

    window.captions = {}
    for _, g in ipairs(GROUPS) do
        local caption = S.text(side, S.caps(L[g.label]), true, "GameFontNormalSmall")
        caption:SetTextColor(unpack(S.colour.dim))
        caption:Hide()
        window.captions[g.key] = caption
    end

    -- Where a gated tab's pane goes until the roster says who may see it.
    local wait = CreateFrame("Frame", nil, window)
    placePane(wait)
    wait.text = S.text(wait, L[WAITING_TEXT], true, "GameFontHighlight")
    wait.text:SetPoint("CENTER")
    wait:Hide()
    window.waitPane = wait

    local refresh = S.button(window.footerFrame or window, L["Refresh"], 100, 25)
    refresh:SetPoint("RIGHT", window.footerFrame or window, "RIGHT", -10, 0)
    refresh:SetScript("OnClick", function()
        ns.Comms.refresh()
    end)
    window.refreshButton = refresh

    window.musicButton = nil
    window.footer = S.text(window.footerFrame or window, "", true)
    window.footer:SetPoint("LEFT", window.footerFrame or window, "LEFT", 12, 0)
    window.footer:SetPoint("RIGHT", refresh, "LEFT", -14, 0)
    window.footer:SetWordWrap(false)

    -- Proportional scale handle: visual size can change from this corner,
    -- but the 1168x89 banner and the layout retain their exact proportions.
    local resize = CreateFrame("Button", nil, window)
    resize:SetSize(23, 23)
    resize:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -3, 3)
    resize:SetFrameLevel(window:GetFrameLevel() + 33)
    resize:EnableMouse(true)
    resize:RegisterForClicks("LeftButtonUp")
    resize:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resize:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    resize:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resize:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Skala okna INNOMINATE", 1, 0.83, 0.36)
        GameTooltip:AddLine("Przeciagnij rog, aby powiekszyc lub pomniejszyc cale okno.", 0.85, 0.85, 0.85, true)
        GameTooltip:Show()
    end)
    resize:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local dragX, dragY, dragScale
    local function stopScaling()
        resize:SetScript("OnUpdate", nil)
        dragX, dragY, dragScale = nil, nil, nil
        remember()
    end
    resize:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        dragX, dragY = GetCursorPosition()
        dragScale = tonumber(ns.settings.windowScale) or window:GetScale() or 1
        self:SetScript("OnUpdate", ns.Performance.script("OnUpdate UI resize", function()
            if not dragX then return end
            local x, y = GetCursorPosition()
            local uiScale = (UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
            uiScale = math.max(0.01, uiScale)
            local dx = (x - dragX) / uiScale / DEFAULT_W
            local dy = (dragY - y) / uiScale / DEFAULT_H
            ns.settings.windowScale = math.max(0.55, math.min(1.25, dragScale + (dx + dy) * 0.5))
            fitWindowToScreen()
        end))
    end)
    resize:SetScript("OnMouseUp", function() stopScaling() end)
    resize:HookScript("OnHide", function() if dragX then stopScaling() end end)
    window.resizeGrip = resize

    for _, e in ipairs(entries) do
        makeTabFrames(e)
    end
    layoutTabs()

    -- Re-evaluate the scale whenever the screen or WoW UI Scale changes.
    -- There is no auto-enlargement on large screens.
    local screenEvents = CreateFrame("Frame", nil, UIParent)
    screenEvents:RegisterEvent("DISPLAY_SIZE_CHANGED")
    screenEvents:RegisterEvent("UI_SCALE_CHANGED")
    screenEvents:SetScript("OnEvent", ns.Performance.script("UI screen resize event", function()
        local scale = fitWindowToScreen()
        if scale < 1 then
            window:ClearAllPoints()
            window:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        end
    end))
    window.screenEvents = screenEvents

    window:SetScript("OnShow", function(self)
        if ns.NetworkControl and ns.settings and ns.settings.pauseTransfersWhenHidden then ns.NetworkControl.refreshMode(true) end
        local scale = fitWindowToScreen()
        if scale < 1 then
            self:ClearAllPoints()
            self:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        end
        if ns.Store.requestRosterIfStale then
            ns.Store.requestRosterIfStale(60)
        else
            ns.Store.requestRoster()
        end
        if ns.settings and ns.settings.pauseTransfersWhenHidden then
            -- Light one-off catch-up, deferred out of combat; no extra ticker.
            if ns.Performance and ns.Performance.defer then
                ns.Performance.defer("wake-background-statistics", function()
                    if ns.UI.isWindowVisible() then
                        if ns.Rankings and ns.Rankings.refreshSelf then ns.Rankings.refreshSelf(false) end
                        if ns.GS and ns.GS.refreshSelf then ns.GS.refreshSelf(false) end
                    end
                end)
            end
        end

        if ticker then
            ticker:Cancel()
        end
        ticker = ns.Performance.ticker("Timer UI:1836", TICK_SECONDS, function()
            UI.tick()
        end)
        lastActive = GetTime()
        if self.musicButton and ns.Music then
            self.musicButton:SetText(ns.Music.playing and "Wylacz klimat" or "Wlacz klimat")
        end

        -- A fresh opening: the remembered tab if it is shown, else the
        -- first one, quietly (see settle).
        userPicked = false
        current = nil
        UI.refresh()
    end)

    -- The mouse over the window (or a child of it): the player is using
    -- it, and the ticker redraws every time (UI.tick). Looked at twice a
    -- second, nothing made.
    local looked = 0
    window:HookScript("OnUpdate", ns.Performance.script("OnUpdate UI window", function(self, elapsed)
        looked = looked + (elapsed or 0)
        if looked >= 0.5 then
            looked = 0
            if self.IsMouseOver and self:IsMouseOver() then
                lastActive = GetTime()
            end
        end
    end))

    window:SetScript("OnHide", function()
        if ns.NetworkControl then ns.NetworkControl.refreshMode(false) end
        if ticker then
            ticker:Cancel()
            ticker = nil
        end
        -- Escape, the close button or a slash command: a drag ends here.
        if ns.DragDrop then
            ns.DragDrop.cancel("hide")
        end
        closeMenus()
        pending = nil
    end)

    -- v1.5.15: GuildAtlas-style outer border must be on a SEPARATE
    -- overlay. The ordinary SetBackdrop() on the window is under the
    -- opaque banner and green content surfaces, so its ornament disappears.
    -- This edge-only, mouse-transparent overlay is drawn above those
    -- surfaces and never covers them with another background texture.
    local ornamentEdge = CreateFrame("Frame", nil, window, "BackdropTemplate")
    ornamentEdge:SetPoint("TOPLEFT", window, "TOPLEFT", -5, 5)
    ornamentEdge:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", 5, -5)
    ornamentEdge:SetBackdrop({
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        edgeSize = 24,
        tile = true,
        tileSize = 32,
        insets = { left = 0, right = 0, top = 0, bottom = 0 },
    })
    ornamentEdge:SetBackdropBorderColor(0.90, 0.73, 0.41, 0.88)
    ornamentEdge:SetFrameLevel(window:GetFrameLevel() + 30)
    ornamentEdge:EnableMouse(false)
    window.ornamentEdge = ornamentEdge

    return window
end

-- ---------------------------------------------------------------------
-- Tabs
-- ---------------------------------------------------------------------

--- Add a tab: { id, label, short, group, icon, shown = fn,
--- noAccess = fn, build = fn(pane), refresh = fn(pane) }. short: a
--- second name a slash command finds it by ("claims"). group: its
--- sidebar group ("guild", "raids", "pvp", "rules", "admin"); icon: a
--- texture path or file id for its 16 px icon. shown: is the tab in the
--- sidebar for this player (nil: always); noAccess: why not, for UI.open
--- to print. build runs once, the first time the tab is shown; refresh
--- on every UI.refresh while it is the tab on screen. Registering an id
--- again replaces its functions, labels, group and icon, keeping its
--- pane.
function UI.registerTab(def)
    assert(type(def) == "table" and type(def.id) == "string", "UI.registerTab needs { id = \"...\" }")
    assert(def.shown == nil or type(def.shown) == "function", "UI.registerTab: shown must be a function")
    assert(def.noAccess == nil or type(def.noAccess) == "function", "UI.registerTab: noAccess must be a function")
    assert(def.group == nil or type(def.group) == "string", "UI.registerTab: group must be a string")

    local e = byId[def.id]
    if e then
        e.def = def
        if window then window.innoLayoutSignature = nil end
        if e.button then
            e.button:SetText(labelOf(e))
            setIcon(e.button, iconOf(e))
        end
    else
        e = { def = def, built = false }
        byId[def.id] = e
        entries[#entries + 1] = e
        if window then
            makeTabFrames(e)
        end
    end

    table.sort(entries, tabBefore)
    if window then
        layoutTabs()
    end
end

--- The id of the tab on screen, or nil while the window is shut (what
--- DragDrop's targets are scoped by).
function UI.currentTab()
    if not window or not window:IsShown() or not current then
        return nil
    end

    return current.def.id
end

--- Show one tab's pane and mark its entry, remembering the choice: a
--- click in the sidebar, or code acting for the player. An unknown id
--- shows the first tab; a hidden one says why (as UI.open does).
function UI.showTab(id)
    if not ns.Access.check(true) then return end
    if ns.AdminPages then id = ns.AdminPages.route(id) end
    if not window then
        local e = byId[id] or byId[HOME] or entries[1]
        if e then
            ns.settings.windowTab = e.def.id
        end

        return
    end

    userPicked = true
    pending = nil
    layoutTabs()

    local e = byId[id]
    if e and not e.visible then
        e = refuse(e)
    elseif not e then
        e = firstShown()
    end
    if not e then
        return
    end

    if pending == nil then
        ns.settings.windowTab = e.def.id
        -- Shown only while the roster is read: its right, or why not,
        -- once the rank is known (settle).
        if e.waiting then
            pending = e.def.id
        end
    end

    showEntry(e)
    UI.refresh()
end

--- The ticker's redraw: skipped on a calm tab (CALM) the player isn't
--- using, unless CALM_SECONDS have gone since the last one.
function UI.tick()
    if not ns.Access.allowed() then
        UI.hide()
        return
    end
    if not window or not window:IsShown() then
        return
    end

    local e, now = current, GetTime()
    if window.IsMouseOver and window:IsMouseOver() then
        lastActive = now
    end
    if e and e.def.id == "roster" then
        -- The guild roster is permitted to lag; active mouse hovering
        -- must not turn it back into a 5-second rebuild loop.
        if now - lastDraw < ROSTER_TICK_SECONDS then return end
    elseif e and CALM[e.def.id] and now - lastActive >= ACTIVE_SECONDS and now - lastDraw < CALM_SECONDS then
        return
    end

    UI.refresh()
end

--- Redraw the sidebar, the footer and the tab on screen. Cheap when the
--- window is shut.
function UI.refresh()
    if not ns.Access.allowed() then
        UI.hide()
        return
    end
    if not window or not window:IsShown() then
        return
    end
    lastDraw = GetTime()

    layoutTabs()
    settle()
    present()

    if window.refreshButton then
        window.refreshButton:SetShown(not (current and (current.def.id == "characters" or current.def.id == "roster")))
    end
    window.footer:SetText(footerText())
    if window.musicButton and ns.Music then
        window.musicButton:SetText(ns.Music.playing and "Wylacz klimat" or "Wlacz klimat")
    end

    local e = current
    if e and e.built and not e.broken and not e.waiting and e.def.refresh then
        local started = ns.Performance and ns.Performance.begin and ns.Performance.begin()
        protected(e.def.refresh, e.pane)
        if started and ns.Performance and ns.Performance.finish then
            ns.Performance.finish("UI " .. e.def.id, started)
        end
    end
end

-- UI refresh contains layout work outside the individually profiled tab.
-- Wrap the whole call only during the optional test.
local unprofiledRefresh = UI.refresh
function UI.refresh(...)
    return ns.Performance.call("UI refresh total", unprofiledRefresh, ...)
end

-- Hide an already built window without opening or constructing it.
function UI.isWindowVisible() return window ~= nil and window:IsShown() == true end

function UI.hide()
    if window and window:IsShown() then window:Hide() end
end

function UI.toggle()
    if not ns.Access.check(true) then return end
    build()

    if window:IsShown() then
        window:Hide()
    else
        window:Show()
    end
end

--- Open the window, on this tab if given (else the one last shown). A
--- tab the player can't open says why in chat, and the roster opens.
function UI.open(tabId)
    if not ns.Access.check(true) then return end
    if ns.AdminPages then tabId = ns.AdminPages.route(tabId) end
    build()

    local e = tabId and byId[tabId]
    if e then
        userPicked = false
        pending = nil
        layoutTabs()

        if e.visible then
            ns.settings.windowTab = e.def.id
            -- Only waiting for the roster: the tab once its right is
            -- known, or the reason (settle), never a silent move.
            if e.waiting then
                pending = e.def.id
            end
        else
            e = refuse(e)
        end
    end

    if not window:IsShown() then
        -- OnShow opens the remembered tab, or the first one.
        window:Show()

        return
    end

    if e then

        showEntry(e)
    end
    UI.refresh()
end

ns.onChange(function()
    if not window or not window:IsShown() then return end
    -- Keep permission validation in Store/Config untouched. On the
    -- deliberately slow roster display, a flood of notifications need
    -- not rebuild even the surrounding sidebar every half-second.
    if current and current.def.id == "roster"
        and GetTime() - lastDraw < ROSTER_NOTIFY_GAP then return end
    UI.refresh()
end)

-- ---------------------------------------------------------------------
-- Commands
-- ---------------------------------------------------------------------

-- 2.0: "raids" is Raid Signups now (it was an alias of Raid Groups, which
-- "teams" now is), and "attendance" the Attendance tab.
-- 2.0.1: My Characters ("characters", which opened the roster's Your
-- characters card before; "alts" still does), Professions ("prof"), the
-- Group Finder ("finder"), Loot History ("loot") and the BG Finder ("bg"),
-- and Settings ("settings", or "options"; both used to open the Guild
-- Manager, whose This client section moved there), and the Guild Bank
-- ("bank").
-- 1.1.0: forevercommunity.org's Export ("exportall": /fg export is still the
-- raid groups for systematic.gg) and Import.
local TAB_COMMANDS = {
    manager = true, characters = true, roster = true, statistics = true, prof = true,
    finder = true, bg = true, settings = true, optimization = true,
    raids = true, groups = true, builder = true, attendance = true, loot = true, softres = true,
}
local ALIASES = {
    chars           = "characters",
    teams = "groups", signup = "raids", signups = "raids", bossprogress = "attendance",
    mychars         = "characters",
    stats           = "statistics",
    bgfinder        = "bg",
    pvp             = "bg",
    statystyki      = "statistics",
    professions     = "prof",
    profession      = "prof",
    crafts          = "prof",
    groupfinder     = "finder",
    lfg             = "finder",
    battlegrounds   = "bg",
    battleground    = "bg",
    manage          = "manager",
    options         = "settings",
    optymalizacja   = "optimization",
    transferdanych  = "transfer",
}

-- Commands other files own (UI.command): name -> fn(rest, whole message).
-- 2.0.1: Layers ("layers", and "hop") has subcommands of its own.
local commands = {}

--- Make /fg <name> run fn(rest, msg): rest is what follows the name,
--- msg the whole message. Taken before the tabs' own commands.
function UI.command(name, fn)
    assert(type(name) == "string" and type(fn) == "function", "UI.command needs a name and a function")
    commands[name] = fn
end

--- The tab a command names: its id, else the tab whose short label it is
--- ("claims" for Manage Bounties).
local function tabFor(cmd)
    if byId[cmd] then
        return cmd
    end

    for _, e in ipairs(entries) do
        if type(e.def.short) == "string" and e.def.short:lower() == cmd then
            return e.def.id
        end
    end

    return cmd
end

-- Each line: the command as typed (never translated), then what it does
-- in the player's language. Keep README.md's command table in step.
local function help()
    ns.print("INNOMINATE " .. ns.VERSION)
    print("  /innominate               Otworz lub zamknij okno")
    print("  /innominate statistics    Statystyki Zakonu")
    print("  /innominate characters    Moje postacie i alty")
    print("  /innominate roster        Lista czlonkow gildii")
    print("  /inno altsdiag            Sprawdz synchronizacje altow")
    print("  /inno altsrepair          Ponow publikacje powiazania aktywnej postaci")
    print("  /innominate prof          Profesje i receptury")
    print("  /inno profrefresh         Reczne odswiezenie moich profesji (4 min)")
    print("  /innominate finder        Reczne ogloszenia do /g")
    print("  /innominate bg            Ogloszenia PvP / BG")
    print("  /innominate manager       Zarzad gildii")
    print("  /innominate optimization  Optymalizacja")
    print("  /innominate settings      Ustawienia")
    print("  /innominate refresh       Odswiez roster i synchronizacje")
    print("  /innominate comms         Diagnostyka komunikacji")
    print("  /inno perf [watch 300|summary|details|export|reset|stop]  Wydajnosc")
    print("  /innominate minimap       Pokaz/ukryj przycisk mapy")
    print("  /innominate raids         Zapisy na rajdy")
    print("  /innominate attendance    Frekwencja")
    print("  /innominate groups        Grupy rajdowe")
    print("  /innominate builder       Planer rajdow")
    print("  /innominate export        Eksport grup rajdowych na strone")
    print("  /innominate softres       SoftRes")
    print("  /innominate loot          Historia lupow")
    print("  /innominate gs            GearScore")
end

-- The slash command globals the client looks up by name. Written
-- through _G to say they are meant to be global.
_G.SLASH_FOREVERGUILD1 = "/innominate"
_G.SLASH_FOREVERGUILD2 = "/inno"
_G.SLASH_FOREVERGUILD3 = "/fg"
SlashCmdList["FOREVERGUILD"] = function(msg)
    if not ns.Access.check(true) then return end
    msg = ns.usable(msg) and msg or ""
    -- Only the first word is a command; nothing here takes a name, so
    -- there is no two-word name to keep whole.
    local cmd = (msg:match("^%s*(%S*)") or ""):lower()
    cmd = ALIASES[cmd] or cmd

    if cmd == "" then
        UI.toggle()
    elseif commands[cmd] then
        commands[cmd](msg:match("^%s*%S+%s*(.-)%s*$") or "", msg)
    elseif TAB_COMMANDS[cmd] then
        UI.open(tabFor(cmd))
    elseif cmd == "alts" then
        UI.open("characters")
    elseif cmd == "export" then
        -- Raid groups as JSON for the website (Export.lua), as Raid Builder's button.
        ns.Export.show()
    elseif cmd == "invite" then
        -- Invites need a raid event or group: Invite.lua runs them from the
        -- "Invite N online" buttons on Raid Signups and Raid Groups.
        UI.open("raids")
        ns.print("Zaproszenia: przycisk zaproszenia w Zapisach na rajdy lub w Grupach rajdowych.")
    elseif cmd == "bank" or cmd == "exportall" or cmd == "import" or cmd == "transfer" then
        ns.print("Ten modul nie jest dostepny w tej wersji addonu.", ns.C.warn)
    elseif cmd == "cta" or cmd == "calltoarms" or cmd == "arms" then
        ns.print("Wezwanie Zakonu zostalo usuniete z tej wersji addonu.", ns.C.warn)
    elseif cmd == "music" or cmd == "muzyka" then
        ns.print("Muzyka zostala usunieta z tej wersji addonu.", ns.C.warn)
    elseif cmd == "comms" then
        ns.Comms.report()
    elseif cmd == "perf" then
        local sub = (msg:match("^%s*%S+%s+(%S+)") or ""):lower()
        if sub == "watch" then
            local duration = tonumber(msg:match("^%s*%S+%s+%S+%s+(%d+)"))
            ns.Performance.watch(duration or 60)
        elseif sub == "stop" then
            ns.Performance.stopWatch()
        elseif sub == "export" or sub == "exportfull" then
            ns.Performance.export(sub == "exportfull")
        elseif sub == "summary" then
            ns.Performance.reportSummary()
        elseif sub == "details" then
            ns.Performance.reportDetails()
        elseif sub == "reset" then
            ns.Performance.reset()
        else
            ns.Performance.report()
        end
    elseif cmd == "profrefresh" then
        if ns.Professions and ns.Professions.refreshMine then
            ns.Professions.refreshMine()
        end
    elseif cmd == "refresh" then
        ns.Comms.refresh()
    elseif cmd == "minimap" then
        ns.settings.minimap = not ns.settings.minimap
        ns.Minimap.refresh()
        ns.print(ns.settings.minimap and L["minimap button shown."] or L["minimap button hidden."])
        -- Settings' checkbox shows the same setting.
        ns.notify()
    else
        help()
    end
end
