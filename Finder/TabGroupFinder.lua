--[=[---------------------------------------------------------------------
  TabGroupFinder — the Group Finder tab: listed groups for dungeons (here),
  leveling (TabLevelFinder) and PvP (TabBGFinder). Each section is one
  page, styled after Raid Signups: the shown listings as cards on the left
  (one icon per place, free ones bright), the chosen one (or the form for
  a new one) on the right. ns.GroupFinderTab (T) holds the sections.
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local S  = ns.Skin
local UI = ns.UI
local GF = ns.GroupFinder
local Time = ns.Time

local T = {}
ns.GroupFinderTab = T

-- d, l, b: { strict, size, slots, levels(a) }. strict: the size is the
-- role slots' sum (dungeons).
T.sections = {
    d = {
        strict = true, size = 5, slots = { T = 1, H = 1, D = 3 },
        levels = function(d) return ("%d-%d%s"):format(d.min, d.max, d.live == false and "?" or "") end,
    },
}

-- ---------------------------------------------------------------------
-- Guild chat: the announcements, coloured where they are read
-- ---------------------------------------------------------------------

-- Do not transmit WoW texture/colour escape sequences in public chat.
-- The plain text is readable by older clients and by players without the addon.
local CHAT_ICONS = {
    LFG = "Interface\\Icons\\INV_Misc_GroupLooking",
    LFM = "Interface\\AddOns\\Innominate\\Assets\\PhoenixIcon.tga",
}
local CHAT_COLORS = { LFG = "|cff65d6ff", LFM = "|cffffb74d" }
local ROLE_COLORS = { Tank = "|cff55aaff", Healer = "|cffffffff", DPS = "|cffff5555" }
local function colorRoles(text)
    -- The chat font has no inline bold markup. Uppercase + contrast instead.
    return (text:gsub("(%d*%s*)(%a+)", function(n, word)
        local color = ROLE_COLORS[word]
        if not color then return n .. word end
        return "|r" .. color .. n .. word:upper() .. "|r|cffb8b8b8"
    end))
end
function T.decorateAnnouncement(message)
    if type(message) ~= "string" or not ns.usable(message) then return nil end
    -- Preserve rank icons if a different chat filter has already prepended them.
    local prefix = ""
    while message:sub(1, 2) == "|T" do
        local first, rest = message:match("^(|T[^|]+|t%s*)(.*)$")
        if not first then break end
        prefix, message = prefix .. first, rest
    end
    local mode, body = message:match("^%[INNOMINATE%] (LF[GM]): (.+)$")
    if not mode or body:find("|", 1, true) then return nil end
    local destination, detail = body:match("^(.-) %- (.+)$")
    if not destination then return nil end
    local label = mode == "LFG" and "Rola: " or "Szukamy: "
    if mode == "LFG" and destination:match("^Levelowanie ") and detail:sub(1,5)=="Cel: " then label="Cel: " end
    if detail:sub(1, #label) ~= label then return nil end
    return prefix .. "|T" .. CHAT_ICONS[mode] .. ":16:16:0:0|t " .. CHAT_COLORS[mode]
        .. "[" .. mode .. "]|r |cffffe2a0" .. destination .. "|r  |cffb8b8b8- "
        .. label .. colorRoles(detail:sub(#label + 1)) .. "|r"
end

local function finderChatFilter(_, _, message, author, ...)
    local decorated = T.decorateAnnouncement(message)
    if not decorated or not ns.Access.allowed() then return false end
    return false, decorated, author, ...
end

do
    local addFilter = ChatFrame_AddMessageEventFilter
        or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
    if addFilter then pcall(addFilter, "CHAT_MSG_GUILD", finderChatFilter) end
end
-- ---------------------------------------------------------------------
-- A page: group cards on the left, the picked group (or the form) right
-- ---------------------------------------------------------------------

local refresh

local LIST_W    = 330
local TOP       = 30
local GAP       = 6
local BOX_H     = 22
local CHOICE_H  = 32
local CARD_H    = 72
local CARD_GAP  = 6
local DAY_H     = 20
local ICON      = 18
local MAX_ICONS = 10
local FIELD_X   = 96
local ROW       = 28
local MAX_DAYS  = 13
local FIELDS_W  = 330   -- the form's fields; the places list fills the rest

local ACT_COLUMNS    = { { width = 22 }, { fill = true }, { width = 50, justify = "RIGHT" } }
local PLAYER_COLUMNS = { S.ROLE_COLUMN, { fill = true }, { width = 30, justify = "RIGHT" } }

local ROLE_SHEET = "Interface\\LFGFrame\\UI-LFG-ICON-ROLES"
local ROLE_CUT = {
    T = { 0, 67/256, 67/256, 134/256 },
    H = { 67/256, 134/256, 0, 67/256 },
    D = { 67/256, 134/256, 67/256, 134/256 },
}
local ANY_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local TICK     = "Interface\\RaidFrame\\ReadyCheck-Ready"
local GREEN_BG = { 0.035, 0.16, 0.075, 0.98 }

-- A role's icon, or a question mark for a place any role can take.
local function roleTexture(tex, role)
    local c = ROLE_CUT[role]
    if c then
        tex:SetTexture(ROLE_SHEET)
        tex:SetTexCoord(c[1], c[2], c[3], c[4])
    else
        tex:SetTexture(ANY_ICON)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end

local function tooltip(frame, title, lines)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1, 1, true)
        for _, line in ipairs(lines) do
            GameTooltip:AddLine(line, S.colour.dim[1], S.colour.dim[2], S.colour.dim[3], true)
        end
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function say(pane, ok, text)
    pane.statusText = (ok and ns.C.ok or ns.C.warn) .. (text or "") .. "|r"
    refresh(pane)
end

local function reply(pane, done)
    return function(ok, why, id)
        if ok and done then done(id) end
        say(pane, ok, ok and L["Saved."] or why)
    end
end

local function dim(text)
    return S.hex.dim .. text .. "|r"
end

local ONLINE_DOT = "|TInterface\\FriendsFrame\\StatusIcon-Online:12:12|t"

local function isOnline(name)
    local m = ns.Store.member(name)
    return m ~= nil and m.online == true
end

-- Class-coloured after a green dot while online; greyed while offline.
local function nameOnline(name)
    local m = ns.Store.member(name)
    if m and m.online then return ONLINE_DOT .. " " .. UI.classColoured(name, m.class) end
    return dim(ns.shortName(name))
end

local function onlineCount(v)
    local n = 0
    for _, p in ipairs(v.players) do
        if isOnline(p.player) then n = n + 1 end
    end
    return n
end

-- "Teraz od 20:05" once started, else "20:00  za 3 godz.".
local function whenText(v)
    if v.start <= ns.now() then
        return S.hex.ok .. L["Now"] .. "|r " .. dim(L["since %s"]:format(Time.clock(v.start, true)))
    end
    return Time.clock(v.start, true) .. "  " .. dim(Time.fromNow(v.start))
end

local function dayName(t)
    local n = Time.dayNumber(t) - Time.dayNumber(ns.now())
    return n == 0 and L["Today"] or (n == 1 and L["Tomorrow"] or Time.day(t))
end

local function freeCount(v)
    return math.max(0, v.size - #v.players)
end

-- Places a player of this role could still take.
local function freeFor(v, role)
    return math.max(0, v.slots[role] - v.counts[role]) + math.max(0, v.any - v.anyUsed)
end

-- Every place in order (tanks, healers, DPS, any role): { role, p }, p
-- the player in it or nil. Fills them as GroupFinder counts them.
local function places(v)
    local byRole, any = { T = {}, H = {}, D = {} }, {}
    for _, p in ipairs(v.players) do
        local list = #byRole[p.role] < v.slots[p.role] and byRole[p.role] or any
        list[#list + 1] = p
    end
    local out = {}
    for _, role in ipairs(GF.ROLES) do
        for i = 1, v.slots[role] do out[#out + 1] = { role = role, p = byRole[role][i] } end
    end
    for i = 1, math.max(v.any, #any) do out[#out + 1] = { p = any[i] } end
    return out
end

local function slotsText(v)
    local bits = {}
    for _, role in ipairs(GF.ROLES) do
        if v.slots[role] > 0 then
            bits[#bits + 1] = ("%s %d/%d"):format(S.roleIcon(role), v.counts[role], v.slots[role])
        end
    end
    if v.any > 0 then bits[#bits + 1] = L["Any role %d/%d"]:format(v.anyUsed, v.any) end
    return table.concat(bits, "   ")
end

local function freeText(v)
    local n = freeCount(v)
    return n > 0 and (S.hex.ok .. L["%d free"]:format(n) .. "|r") or dim(L["Full"])
end

-- ---------------------------------------------------------------------
-- The cards
-- ---------------------------------------------------------------------

local function cardTooltip(v)
    return function(t)
        local gold, text, dimC = S.colour.gold, S.colour.text, S.colour.dim
        t:AddLine(GF.activityNames(v.section, v.acts), gold[1], gold[2], gold[3], true)
        t:AddLine(Time.format(v.start, true) .. ", " .. Time.fromNow(v.start), 1, 1, 1)
        if v.note ~= "" then t:AddLine(v.note, text[1], text[2], text[3], true) end
        for _, p in ipairs(v.players) do
            t:AddLine(S.roleIcon(p.role) .. " " .. nameOnline(p.player))
        end
        t:AddLine(L["Leader: %s"]:format(nameOnline(v.lister)), dimC[1], dimC[2], dimC[3])
    end
end

local function newCard(parent, pane)
    local c = S.card(parent, "")
    c.when = S.text(c.body, "", false)
    c.when:SetPoint("TOPLEFT", c.body, "TOPLEFT", 2, 0)
    c.when:SetPoint("RIGHT", c.body, "RIGHT", 0, 0)
    c.when:SetWordWrap(false)

    c.strip = CreateFrame("Frame", nil, c.body)
    c.strip:SetPoint("TOPLEFT", c.when, "BOTTOMLEFT", 0, -4)
    c.strip:SetPoint("RIGHT", c.body, "RIGHT", 0, 0)
    c.strip:SetHeight(ICON)
    c.icons = {}
    c.free = S.text(c.strip, "", false, "GameFontNormalSmall")
    c.free:SetPoint("RIGHT", c.strip, "RIGHT", 0, 0)
    c.summary = S.text(c.strip, "", false)
    c.summary:SetPoint("LEFT", c.strip, "LEFT", 0, 0)
    c.summary:SetPoint("RIGHT", c.free, "LEFT", -GAP, 0)
    c.summary:SetWordWrap(false)

    c.pill = S.pill(c, "", "dim")
    c.pill:SetPoint("TOPRIGHT", c, "TOPRIGHT", -8, -6)
    c.mark = c:CreateTexture(nil, "ARTWORK")
    c.mark:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    c.mark:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 0, 0)
    c.mark:SetWidth(3)

    -- The whole card is the button.
    c.hit = CreateFrame("Button", nil, c)
    c.hit:SetAllPoints(c)
    c.hit.band = c.hit:CreateTexture(nil, "HIGHLIGHT")
    c.hit.band:SetAllPoints(c.hit)
    c.hit.band:SetColorTexture(S.colour.gold[1], S.colour.gold[2], S.colour.gold[3], 0.07)
    c.hit:SetScript("OnClick", function(self)
        local id, d = self.id, pane.draft
        local function pick()
            pane.selected, pane.statusText, pane.draft = id, nil, nil
            refresh(pane)
        end
        if d and (d.changed or (pane.note:GetText() or "") ~= d.note) then
            UI.confirm(L["Discard this listing?"], pick)
        else
            pick()
        end
    end)
    c.hit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        self.tooltip(GameTooltip)
        GameTooltip:Show()
    end)
    c.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)

    return c
end

-- One icon per place: free ones bright, taken ones faded with a tick.
-- A big group (a battleground) gets its counts as text instead.
local function paintStrip(c, v)
    local list = places(v)
    local big = #list > MAX_ICONS
    c.free:SetText(freeText(v))
    c.summary:SetShown(big)
    c.summary:SetText(big and slotsText(v) or "")
    local shown, x, last = big and 0 or #list, 0, nil
    for i = 1, shown do
        local place, icon = list[i], c.icons[i]
        if not icon then
            icon = { tex = c.strip:CreateTexture(nil, "ARTWORK"), tick = c.strip:CreateTexture(nil, "OVERLAY") }
            icon.tex:SetSize(ICON, ICON)
            icon.tick:SetSize(11, 11)
            icon.tick:SetTexture(TICK)
            icon.tick:SetPoint("BOTTOMRIGHT", icon.tex, "BOTTOMRIGHT", 3, -2)
            c.icons[i] = icon
        end
        if last and place.role ~= last then x = x + 5 end
        last = place.role
        icon.tex:ClearAllPoints()
        icon.tex:SetPoint("LEFT", c.strip, "LEFT", x, 0)
        roleTexture(icon.tex, place.role)
        icon.tex:SetDesaturated(place.p ~= nil)
        icon.tex:SetAlpha(place.p and 0.35 or 1)
        icon.tex:Show()
        icon.tick:SetShown(place.p ~= nil)
        x = x + ICON + 2
    end
    for i = shown + 1, #c.icons do
        c.icons[i].tex:Hide()
        c.icons[i].tick:Hide()
    end
end

local function paintCard(c, v, selected)
    c:SetTitle(GF.activityNames(v.section, v.acts))
    local pill = v.mine and { L["Yours"], "gold" } or (v.myRole and { L["Joined"], "ok" })
    c.pill:SetShown(pill ~= nil)
    if pill then
        c.pill:SetText(pill[1])
        c.pill:SetColour(pill[2])
    end
    c.title:SetPoint("RIGHT", c, "RIGHT", -((pill and c.pill:GetWidth() or 0) + 16), 0)
    local when = whenText(v) .. dim("  ·  ") .. L["Leader: %s"]:format(nameOnline(v.lister))
    if #v.players > 0 then
        when = when .. dim("  ·  " .. L["%d/%d online"]:format(onlineCount(v), #v.players))
    end
    c.when:SetText(when)
    paintStrip(c, v)

    local open = freeCount(v) > 0
    local tone = open and S.colour.ok or S.colour.gold
    c.title:SetTextColor(unpack(tone))
    c:SetBackdropColor(unpack(open and GREEN_BG or S.colour.bgRaised))
    c:SetBackdropBorderColor(tone[1], tone[2], tone[3], selected and 1 or 0.45)
    c.mark:SetColorTexture(tone[1], tone[2], tone[3], 0.9)
    c.mark:SetShown(selected)
    c.hit.id, c.hit.tooltip = v.id, cardTooltip(v)
end

local function drawCards(pane, listings)
    local cards = pane.cards
    local child = cards.child
    local y, day, h = 0, nil, 0
    for i, v in ipairs(listings) do
        local d = Time.dayNumber(v.start)
        if d ~= day then
            day, h = d, h + 1
            local fs = cards.days[h]
            if not fs then
                fs = S.text(child, "", false, "GameFontNormal")
                fs:SetTextColor(unpack(S.colour.gold))
                cards.days[h] = fs
            end
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", child, "TOPLEFT", 4, -y - 3)
            fs:SetText(dayName(v.start))
            fs:Show()
            y = y + DAY_H
        end
        local c = cards.pool[i]
        if not c then
            c = newCard(child, pane)
            cards.pool[i] = c
        end
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
        c:SetPoint("RIGHT", child, "RIGHT", 0, 0)
        c:SetHeight(CARD_H)
        paintCard(c, v, v.id == pane.selected)
        c:Show()
        y = y + CARD_H + CARD_GAP
    end
    for i = #listings + 1, #cards.pool do cards.pool[i]:Hide() end
    for i = h + 1, #cards.days do cards.days[i]:Hide() end
    cards.empty:SetShown(#listings == 0)
    child:SetHeight(math.max(1, y))
    cards.bar:Sync()
end

-- ---------------------------------------------------------------------
-- The picked group
-- ---------------------------------------------------------------------

local function joinButton(parent, role)
    local b = S.button(parent, "", 100, CHOICE_H)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetSize(24, 24)
    b.icon:SetPoint("LEFT", b, "LEFT", 6, 0)
    roleTexture(b.icon, role)
    b.label:SetFontObject("GameFontNormal")
    b.label:ClearAllPoints()
    b.label:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 6, 1)
    b.label:SetText(S.roleHex[role] .. S.roleLabel[role] .. "|r")
    b.sub = S.text(b, "", false)
    b.sub:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT", 6, -1)
    return b
end

local function buildDetail(pane)
    local d = CreateFrame("Frame", nil, pane)
    d:SetPoint("TOPLEFT", pane, "TOPLEFT", LIST_W + 2 * GAP, -TOP)
    d:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    pane.detail = d

    d.empty = S.text(d, L["Pick a group on the left, or list a new one."], true, "GameFontHighlight")
    d.empty:SetPoint("TOPLEFT", d, "TOPLEFT", 4, -8)
    d.empty:SetPoint("RIGHT", d, "RIGHT", -4, 0)

    d.head = CreateFrame("Frame", nil, d)
    d.head:SetAllPoints(d)

    d.announce = S.button(d.head, L["Announce /g"], 84, BOX_H, "primary")
    d.announce:SetPoint("TOPRIGHT", d, "TOPRIGHT", 0, 0)
    d.announce:SetScript("OnClick", function()
        local ok, why = GF.announce(pane.selected)
        say(pane, ok, ok and L["Announced in guild chat."] or why)
    end)
    tooltip(d.announce, L["Announce /g"], { L["Posts this group once to guild chat. Shared cooldown: 30 seconds."] })
    d.cancel = S.button(d.head, L["Cancel group"], 96, BOX_H, "danger")
    d.cancel:SetPoint("RIGHT", d.announce, "LEFT", -4, 0)
    d.cancel:SetScript("OnClick", function()
        local id = pane.selected
        UI.confirm(L["Cancel this group? It disappears for everyone."], function() GF.cancel(id, reply(pane)) end)
    end)
    d.edit = S.button(d.head, L["Edit"], 64, BOX_H)
    d.edit:SetPoint("RIGHT", d.cancel, "LEFT", -4, 0)
    d.edit:SetScript("OnClick", function()
        local v = GF.listing(pane.selected)
        if v then pane.openForm(v) end
    end)

    d.title = S.heading(d.head, "", 15)
    d.title:SetPoint("TOPLEFT", d, "TOPLEFT", 4, -2)
    d.title:SetJustifyH("LEFT")
    d.title:SetWordWrap(false)
    d.state = S.pill(d.head, "", "ok")
    d.state:SetPoint("LEFT", d.title, "RIGHT", GAP, 0)
    d.info = S.text(d.head, "", false)
    d.info:SetPoint("TOPLEFT", d, "TOPLEFT", 4, -28)
    d.info:SetPoint("RIGHT", d, "RIGHT", -4, 0)
    d.info:SetWordWrap(true)

    d.joinLabel = S.text(d.head, L["Join as"], true)
    d.joinLabel:SetPoint("TOPLEFT", d, "TOPLEFT", 4, -80)
    d.join = {}
    for i, role in ipairs(GF.ROLES) do
        local b = joinButton(d.head, role)
        b:SetPoint("TOPLEFT", d, "TOPLEFT", FIELD_X + (i - 1) * 104, -70)
        b:SetScript("OnClick", function() GF.join(pane.selected, role, reply(pane)) end)
        d.join[role] = b
    end
    d.leave = S.button(d.head, L["Leave"], 96, CHOICE_H, "danger")
    d.leave:SetPoint("TOPLEFT", d, "TOPLEFT", FIELD_X + 3 * 104 + 8, -70)
    d.leave:SetScript("OnClick", function() GF.leave(pane.selected, reply(pane)) end)

    d.box = CreateFrame("Frame", nil, d.head, "BackdropTemplate")
    S.panel(d.box, true)
    d.box:SetPoint("TOPLEFT", d, "TOPLEFT", 0, -112)
    d.box:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", 0, 0)
    d.boxTitle = S.text(d.box, L["Lineup"], false, "GameFontNormal")
    d.boxTitle:SetTextColor(unpack(S.colour.gold))
    d.boxTitle:SetPoint("TOPLEFT", d.box, "TOPLEFT", 8, -8)
    d.count = S.pill(d.box, "", "gold")
    d.count:SetPoint("LEFT", d.boxTitle, "RIGHT", GAP, 0)
    d.players = UI.newList(d.box)
    d.players:SetColumns(PLAYER_COLUMNS)
    d.players.frame:SetPoint("TOPLEFT", d.box, "TOPLEFT", 4, -28)
    d.players.frame:SetPoint("BOTTOMRIGHT", d.box, "BOTTOMRIGHT", -4, 4)
end

local function playerRows(pane, v)
    local rows = {}
    local me = ns.me()
    for _, place in ipairs(places(v)) do
        local p = place.p
        if p then
            local m = ns.Store.member(p.player)
            local name = nameOnline(p.player)
            if me and ns.Realms.same(p.player, me) then name = name .. "  " .. S.hex.gold .. L["(you)"] .. "|r" end
            local row = { cells = { S.roleIcon(p.role), name, m and m.level or "" } }
            if v.mine and not (me and ns.Realms.same(p.player, me)) then
                row.onClick = function(data)
                    UI.actionMenu(data.frame, ns.shortName(p.player), { {
                        label = L["Remove from the group"],
                        onClick = function() GF.remove(v.id, p.player, reply(pane)) end,
                    } })
                end
            end
            rows[#rows + 1] = row
        else
            local free = place.role and L["Free place"] or L["Free place, any role"]
            rows[#rows + 1] = { cells = { place.role and S.roleIcon(place.role) or ("|T" .. ANY_ICON .. ":14:14|t"),
                S.hex.ok .. free .. "|r", "" } }
        end
    end
    return rows
end

local function drawDetail(pane, v, why)
    local d = pane.detail
    d.empty:SetShown(v == nil)
    d.head:SetShown(v ~= nil)
    if not v then return end
    for _, b in ipairs({ d.edit, d.cancel, d.announce }) do b:SetShown(v.mine) end

    d.title:SetWidth(0)
    d.title:SetText(GF.activityNames(v.section, v.acts))
    local open = freeCount(v) > 0
    d.state:SetText(open and L["Open"] or L["Full"])
    d.state:SetColour(open and "ok" or "gold")
    local dw = tonumber(d:GetWidth()) or 0
    if dw <= 0 then dw = 400 end
    local room = dw - (tonumber(d.state:GetWidth()) or 0) - GAP - 8 - (v.mine and 260 or 0)
    local tw = d.title.GetUnboundedStringWidth and d.title:GetUnboundedStringWidth() or d.title:GetStringWidth()
    d.title:SetWidth(math.max(1, math.min(math.ceil(tonumber(tw) or 0), room)))

    local when = v.start <= ns.now() and whenText(v)
        or (S.hex.gold .. dayName(v.start) .. ", " .. Time.clock(v.start, true) .. "|r  ·  " .. Time.fromNow(v.start))
    local parts = { when, L["%d-man"]:format(v.size), L["Leader: %s"]:format(nameOnline(v.lister)) }
    local lines = { table.concat(parts, "  ·  ") }
    if v.note ~= "" then lines[#lines + 1] = dim(v.note) end
    if v.removedMe then lines[#lines + 1] = ns.C.warn .. L[GF.TEXT.REMOVED] .. "|r" end
    d.info:SetText(table.concat(lines, "\n"))

    for _, role in ipairs(GF.ROLES) do
        local b, free = d.join[role], freeFor(v, role)
        if v.myRole == role then
            b.sub:SetText(S.hex.gold .. L["Joined"] .. "|r")
        else
            b.sub:SetText(free > 0 and (S.hex.ok .. L["%d free"]:format(free) .. "|r") or dim(L["Full"]))
        end
        S.setSelected(b, v.myRole == role)
        b:SetEnabled(why == nil and not v.removedMe and v.myRole ~= role and GF.roleOpen(v, role))
    end
    d.leave:SetEnabled(v.myRole ~= nil)

    d.count:SetText(("%d/%d"):format(#v.players, v.size))
    d.count:SetColour(open and "gold" or "ok")
    d.players:SetRows(playerRows(pane, v))
end

-- ---------------------------------------------------------------------
-- The form
-- ---------------------------------------------------------------------

-- The form's start from its day (0 today) and clock.
local function draftStart(d)
    return Time.atClock(Time.addDays(ns.now(), d.day), d.hour, d.min)
end

local function newDraft(section)
    local def = T.sections[section]
    local w = Time.realm(ns.now() + 3600)
    return {
        now = true, acts = {}, day = Time.dayNumber(ns.now() + 3600) - Time.dayNumber(ns.now()), hour = w.hour, min = 0,
        size = def.size, slots = { T = def.slots.T, H = def.slots.H, D = def.slots.D }, note = "",
    }
end

local function editDraft(v)
    local w = Time.realm(v.start)
    local d = {
        id = v.id, acts = {}, day = Time.dayNumber(v.start) - Time.dayNumber(ns.now()),
        hour = w.hour, min = w.min, size = v.size, slots = { T = v.slots.T, H = v.slots.H, D = v.slots.D }, note = v.note,
    }
    for _, n in ipairs(v.acts) do d.acts[n] = true end
    -- A start the steppers can't show (seconds, as a Teraz group's) is
    -- kept while they still show it.
    d.was, d.wasClock = v.start, draftStart(d)
    return d
end

local function draftDef(pane)
    local d, def = pane.draft, T.sections[pane.section]
    local acts = {}
    for n in pairs(d.acts) do acts[#acts + 1] = n end
    table.sort(acts)
    local size = def.strict and (d.slots.T + d.slots.H + d.slots.D) or d.size
    local start = draftStart(d)
    if d.was and start == d.wasClock then start = d.was end
    return { section = pane.section, now = d.now, acts = acts, start = start, size = size, slots = d.slots,
        note = pane.note:GetText() or "" }
end

-- A label (optional) and - value + at x, y in the form's body.
local function stepper(parent, pane, x, y, label, width, step)
    local s = {}
    if label then
        s.label = S.text(parent, label, true)
        s.label:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y - 5)
    end
    s.minus = S.button(parent, "-", BOX_H, BOX_H)
    s.minus:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    s.box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    S.panel(s.box, true)
    s.box:SetSize(width, BOX_H)
    s.box:SetPoint("LEFT", s.minus, "RIGHT", 2, 0)
    s.value = S.text(s.box, "", false)
    s.value:SetPoint("CENTER", s.box, "CENTER", 0, 0)
    s.plus = S.button(parent, "+", BOX_H, BOX_H)
    s.plus:SetPoint("LEFT", s.box, "RIGHT", 2, 0)
    s.minus:SetScript("OnClick", function() step(-1); pane.draft.changed = true; refresh(pane) end)
    s.plus:SetScript("OnClick", function() step(1); pane.draft.changed = true; refresh(pane) end)
    s.right = x + 2 * BOX_H + width + 4
    function s:SetShown(on)
        if self.label then self.label:SetShown(on) end
        for _, part in ipairs({ self.minus, self.box, self.plus }) do part:SetShown(on) end
    end
    return s
end

local function buildForm(pane)
    local def = T.sections[pane.section]
    local f = S.card(pane, L["New listing"])
    f:SetPoint("TOPLEFT", pane, "TOPLEFT", LIST_W + 2 * GAP, -TOP)
    f:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    pane.form = f
    local b = f.body
    local function draft() return pane.draft end

    local y = 4
    f.whenLabel = S.text(b, L["When"], true)
    f.whenLabel:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -y - 5)
    f.now = S.button(b, L["Now"], 80, BOX_H)
    f.now:SetPoint("TOPLEFT", b, "TOPLEFT", FIELD_X, -y)
    f.now:SetScript("OnClick", function() draft().now, draft().changed = true, true; refresh(pane) end)
    f.later = S.button(b, L["Later"], 80, BOX_H)
    f.later:SetPoint("LEFT", f.now, "RIGHT", 4, 0)
    f.later:SetScript("OnClick", function() draft().now, draft().changed = false, true; refresh(pane) end)
    y = y + ROW
    f.nowHint = S.text(b, L["The group starts as soon as you save it."], true)
    f.nowHint:SetPoint("TOPLEFT", b, "TOPLEFT", FIELD_X, -y - 5)
    f.nowHint:SetWidth(FIELDS_W - FIELD_X)
    f.day = stepper(b, pane, FIELD_X, y, L["Day"], 120, function(n)
        draft().day = math.max(math.min(0, draft().day), math.min(MAX_DAYS, draft().day + n))
    end)
    y = y + ROW
    f.hour = stepper(b, pane, FIELD_X, y, L["Time"], 36, function(n) draft().hour = (draft().hour + n) % 24 end)
    f.min = stepper(b, pane, f.hour.right + 10, y, nil, 36, function(n)
        -- Back onto the quarter hours from a Teraz group's odd minute.
        local m = draft().min
        local q = n > 0 and math.floor(m / 15) + 1 or math.ceil(m / 15) - 1
        draft().min = (q * 15) % 60
    end)
    if not def.strict then
        y = y + ROW
        f.size = stepper(b, pane, FIELD_X, y, L["Group size"], 36, function(n)
            local d = draft()
            d.size = math.max(math.max(2, d.slots.T + d.slots.H + d.slots.D), math.min(ns.Config.finderLimits.size, d.size + n))
        end)
    end
    f.slots = {}
    for _, role in ipairs(GF.ROLES) do
        y = y + ROW
        f.slots[role] = stepper(b, pane, FIELD_X, y, S.roleText(role), 36, function(n)
            local d = draft()
            local others = d.slots.T + d.slots.H + d.slots.D - d.slots[role]
            local room = def.strict and ns.Config.finderLimits.size or d.size
            local low = def.strict and math.max(0, 2 - others) or 0
            d.slots[role] = math.max(low, math.min(room - others, d.slots[role] + n))
        end)
    end

    y = y + ROW + 4
    f.roleLabel = S.text(b, L["Your role"], true)
    f.roleLabel:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -y - 10)
    f.role = {}
    for i, role in ipairs(GF.ROLES) do
        local r = S.button(b, "", 40, CHOICE_H)
        r.icon = r:CreateTexture(nil, "OVERLAY")
        r.icon:SetSize(25, 25)
        r.icon:SetPoint("CENTER", r, "CENTER", 0, 0)
        roleTexture(r.icon, role)
        r:SetPoint("TOPLEFT", b, "TOPLEFT", FIELD_X + (i - 1) * 44, -y)
        tooltip(r, S.roleLabel[role], {})
        r:SetScript("OnClick", function()
            draft().role, draft().changed = draft().role ~= role and role or nil, true
            refresh(pane)
        end)
        f.role[role] = r
    end

    y = y + CHOICE_H + 10
    f.noteLabel = S.text(b, L["Note"], true)
    f.noteLabel:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -y - 5)
    pane.note = S.editBox(b, FIELDS_W - FIELD_X - 10, BOX_H)
    pane.note:SetPoint("TOPLEFT", b, "TOPLEFT", FIELD_X, -y)
    pane.note:SetMaxLetters(ns.Config.finderLimits.note)

    f.save = S.button(b, L["Save"], 110, 26, "primary")
    f.save:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    f.save:SetScript("OnClick", function()
        local d, listing = pane.draft, draftDef(pane)
        local function done(id)
            pane.draft, pane.selected = nil, id or d.id
        end
        if d.id then
            GF.edit(d.id, listing, reply(pane, done))
        else
            GF.create(listing, d.role, reply(pane, done))
        end
    end)
    f.back = S.button(b, L["Back"], 110, 26)
    f.back:SetPoint("LEFT", f.save, "RIGHT", 8, 0)
    f.back:SetScript("OnClick", function() pane.draft = nil; pane.statusText = nil; refresh(pane) end)

    -- The places to go, right of the fields.
    pane.list = UI.newList(b)
    pane.list:SetColumns(ACT_COLUMNS)
    pane.list.frame:SetPoint("TOPLEFT", b, "TOPLEFT", FIELDS_W, 0)
    pane.list.frame:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)

    function pane.openForm(v)
        pane.draft = v and editDraft(v) or newDraft(pane.section)
        if not v then pane.selected = nil end
        pane.note:SetText(v and v.note or "")
        pane.statusText = nil
        refresh(pane)
    end
end

local function paintBoxes(list)
    for _, data in ipairs(list.rows or {}) do
        local r = data.frame
        if r then
            if data.check ~= nil then
                if not r.tick then
                    r.tick = S.checkbox(r, "", function() return false end, function() end)
                    r.tick:SetPoint("LEFT", r, "LEFT", 2, 0)
                    -- Only paints: the row takes the click.
                    r.tick:EnableMouse(false)
                end
                r.tick:SetChecked(data.check and true or false)
                r.tick:Show()
            elseif r.tick then
                r.tick:Hide()
            end
        end
    end
end

local function drawForm(pane)
    local d, def, f = pane.draft, T.sections[pane.section], pane.form
    local level = GF.level()

    local rows = { { header = true, cells = { "", L["Pick up to 5 places"], L["Levels"] } } }
    local ticked = 0
    for _ in pairs(d.acts) do ticked = ticked + 1 end
    for _, a in ipairs(GF.activities(pane.section)) do
        local on = d.acts[a.n] == true
        local fits = not (level and a.min and a.max) or (level >= a.min - 2 and level <= a.max + 2)
        rows[#rows + 1] = {
            check = on,
            cells = { "", (on and S.hex.gold or (fits and "" or S.hex.dim)) .. L[a.name] .. ((on or not fits) and "|r" or ""),
                def.levels(a) },
            onClick = function()
                if on then
                    d.acts[a.n] = nil
                elseif ticked < ns.Config.finderLimits.acts then
                    d.acts[a.n] = true
                end
                d.changed = true
                refresh(pane)
            end,
        }
    end
    pane.list:SetRows(rows)
    paintBoxes(pane.list)

    f:SetTitle(d.id and L["Edit listing"] or L["New listing"])
    local later = not d.now
    for _, part in ipairs({ f.whenLabel, f.now, f.later }) do part:SetShown(not d.id) end
    S.setSelected(f.now, not later)
    S.setSelected(f.later, later)
    f.nowHint:SetShown(not later)
    f.day:SetShown(later)
    f.hour:SetShown(later)
    f.min:SetShown(later)
    f.day.value:SetText(dayName(Time.addDays(ns.now(), d.day)))
    f.hour.value:SetText(("%02d"):format(d.hour))
    f.min.value:SetText(("%02d"):format(d.min))
    if f.size then f.size.value:SetText(tostring(d.size)) end
    for _, role in ipairs(GF.ROLES) do
        f.slots[role].value:SetText(tostring(d.slots[role]))
        f.role[role]:SetShown(not d.id)
        S.setSelected(f.role[role], d.role == role)
    end
    f.roleLabel:SetShown(not d.id)
    f.save:SetEnabled(ticked > 0)
end

-- ---------------------------------------------------------------------
-- Building and drawing a page
-- ---------------------------------------------------------------------

local function build(pane)
    pane.new = S.button(pane, L["New listing"], 150, 24, "primary")
    pane.new:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, 0)
    pane.new:SetScript("OnClick", function() pane.openForm() end)
    pane.status = S.text(pane, "", true)
    pane.status:SetPoint("LEFT", pane.new, "RIGHT", 10, 0)
    pane.status:SetPoint("RIGHT", pane, "RIGHT", -4, 0)
    pane.status:SetJustifyH("RIGHT")
    pane.status:SetWordWrap(false)

    local cards = CreateFrame("ScrollFrame", nil, pane)
    cards:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -TOP)
    cards:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 0, 0)
    cards:SetWidth(LIST_W - S.SCROLL_BAR_W - 4)
    cards.child = CreateFrame("Frame", nil, cards)
    cards.child:SetSize(LIST_W - S.SCROLL_BAR_W - 4, 1)
    cards:SetScrollChild(cards.child)
    cards.offset = 0
    cards.bar = S.scrollBar(pane, cards)
    cards.bar:SetPoint("TOPLEFT", cards, "TOPRIGHT", 4, 0)
    cards.bar:SetPoint("BOTTOMLEFT", cards, "BOTTOMRIGHT", 4, 0)
    cards:EnableMouseWheel(true)
    cards:SetScript("OnMouseWheel", function(self, delta)
        S.scrollTo(self, S.scrollOffset(self) - (tonumber(delta) or 0) * S.SCROLL_STEP)
    end)
    cards.pool, cards.days = {}, {}
    cards.empty = S.text(cards.child, L["No groups listed yet. List the first one!"], true, "GameFontHighlight")
    cards.empty:SetPoint("TOPLEFT", cards.child, "TOPLEFT", 6, -8)
    cards.empty:SetPoint("RIGHT", cards.child, "RIGHT", -6, 0)
    pane.cards = cards

    pane.message = S.text(pane, "", true, "GameFontHighlight")
    pane.message:SetPoint("LEFT", pane, "LEFT", 30, 20)
    pane.message:SetPoint("RIGHT", pane, "RIGHT", -30, 20)
    pane.message:SetJustifyH("CENTER")

    buildDetail(pane)
    buildForm(pane)
end

local function drawList(pane, why)
    local listings = GF.listings(pane.section)
    local selected
    for _, v in ipairs(listings) do
        if v.id == pane.selected then selected = v end
    end
    if not selected then pane.selected = nil end
    drawCards(pane, listings)
    drawDetail(pane, selected, why)
end

refresh = function(pane)
    local why = GF.block()
    local reading = not ns.myGuild() or why == GF.TEXT.READING
    local editing = not reading and pane.draft ~= nil
    pane.message:SetShown(reading)
    pane.message:SetText(not ns.myGuild() and L["You're not in a guild."] or L[GF.TEXT.READING])
    pane.new:SetShown(not reading)
    pane.status:SetShown(not reading)
    pane.form:SetShown(editing)
    pane.cards:SetShown(not reading)
    pane.detail:SetShown(not reading and not editing)
    if reading then
        pane.cards.bar:Hide()
        return
    end

    pane.new:SetEnabled(why == nil and not pane.draft)
    pane.status:SetText(pane.statusText or (why and dim(L[why]) or ""))
    drawList(pane, why)
    if editing then drawForm(pane) end
end

-- ---------------------------------------------------------------------
-- The tab: one page per section
-- ---------------------------------------------------------------------

local SECTION_NAMES = { d = ns.Lkey("DUNGEONS"), l = ns.Lkey("LEVELING"), b = ns.Lkey("PvP / BG") }
local SECTION_ICONS = {
    d = "Interface\\Icons\\INV_Misc_Key_03",
    l = "Interface\\Icons\\INV_Misc_Map_01",
    b = "Interface\\Icons\\Ability_DualWield",
}

T.tab = {
    id      = "groupfinder",
    label   = ns.Lkey("Group Finder"),
    short   = "Finder",
    group   = "guild",
    icon    = "Interface\\Icons\\INV_Misc_GroupLooking",
    order   = 6,
}
local activeFinderPane
function T.tab.build(pane)
    activeFinderPane=pane
    pane.finderPage=T.requestedPage or "d"
    T.requestedPage=nil
    pane.finderButtons={}
    for i,key in ipairs({"d","l","b"}) do
        local b=S.button(pane,L[SECTION_NAMES[key]],150,28)
        b:SetPoint("TOPLEFT",pane,"TOPLEFT",(i-1)*158,0)
        b.icon=b:CreateTexture(nil,"OVERLAY")
        b.icon:SetSize(20,20)
        b.icon:SetPoint("RIGHT",b.label,"LEFT",-6,0)
        b.icon:SetTexture(SECTION_ICONS[key])
        b.icon:SetTexCoord(0.08,0.92,0.08,0.92)
        b.label:ClearAllPoints()
        b.label:SetPoint("CENTER",b,"CENTER",13,0)
        b:SetScript("OnClick",function() pane.finderPage=key; UI.showTab("groupfinder") end)
        pane.finderButtons[key]=b
    end
    pane.finderChildren={}
end
function T.tab.refresh(pane)
    local key=pane.finderPage or "d"
    for k,b in pairs(pane.finderButtons) do S.setSelected(b,k==key) end
    for k,child in pairs(pane.finderChildren) do if k~=key then child:Hide() end end
    local child=pane.finderChildren[key]
    if not child then
        child=CreateFrame("Frame",nil,pane)
        child:SetPoint("TOPLEFT",pane,"TOPLEFT",0,-35)
        child:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT",0,0)
        child.section=key
        pane.finderChildren[key]=child
        build(child)
    end
    child:Show(); refresh(child)
end
UI.registerTab(T.tab)
UI.command("bg", function()
    T.requestedPage="b"
    UI.open("groupfinder")
    if activeFinderPane then
        activeFinderPane.finderPage="b"
        T.requestedPage=nil
        UI.showTab("groupfinder")
    end
end)
