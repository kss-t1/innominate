--[=[---------------------------------------------------------------------
  TabGroupFinder — the Group Finder tab: listed groups for dungeons (here),
  leveling (TabLevelFinder) and PvP (TabBGFinder). Each section is one
  page: the shown listings on the left, the chosen one (or the form for a
  new one) on the right. ns.GroupFinderTab (T) holds the sections.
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

local LIST_W   = 360
local TOP      = 30
local GAP      = 6
local MAX_DAYS = 13

local LIST_COLUMNS   = { { width = 92 }, { fill = true }, { width = 84 }, { width = 40, justify = "RIGHT" } }
local ACT_COLUMNS    = { { width = 22 }, { fill = true }, { width = 50, justify = "RIGHT" } }
local PLAYER_COLUMNS = { S.ROLE_COLUMN, { fill = true }, { width = 30, justify = "RIGHT" } }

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
-- A page
-- ---------------------------------------------------------------------

local refresh

local function tooltip(frame, title, lines)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1, 1, true)
        for _, line in ipairs(lines) do
            GameTooltip:AddLine(line, S.colour.dim[1], S.colour.dim[2], S.colour.dim[3], true)
        end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function say(pane, ok, text)
    pane.statusText = (ok and ns.C.ok or ns.C.warn) .. (text or "") .. "|r"
    refresh(pane)
end

local function reply(pane, done)
    return function(ok, why)
        if ok and done then done() end
        say(pane, ok, ok and L["Saved."] or why)
    end
end

local function dimRow(text)
    return { cells = { S.hex.dim .. text .. "|r" } }
end

local function placesText(v)
    return ("%d/%d"):format(#v.players, v.size)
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

-- The form's start from its day (0 today) and clock.
local function draftStart(d)
    return Time.atClock(Time.addDays(ns.now(), d.day), d.hour, d.min)
end

local function newDraft(section)
    local def = T.sections[section]
    local w = Time.realm(ns.now() + 3600)
    return {
        acts = {}, day = Time.dayNumber(ns.now() + 3600) - Time.dayNumber(ns.now()), hour = w.hour, min = 0,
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
    return d
end

local function draftDef(pane)
    local d, def = pane.draft, T.sections[pane.section]
    local acts = {}
    for n in pairs(d.acts) do acts[#acts + 1] = n end
    table.sort(acts)
    local size = def.strict and (d.slots.T + d.slots.H + d.slots.D) or d.size
    return { section = pane.section, acts = acts, start = draftStart(d), size = size, slots = d.slots,
        note = pane.note:GetText() or "" }
end

local function stepper(parent, pane, x, y, label, width, step)
    local s = {}
    s.label = S.text(parent, label, true)
    s.label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y - 4)
    s.minus = S.button(parent, "-", 22, 20)
    s.minus:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 74, -y)
    s.value = S.text(parent, "", false)
    s.value:SetPoint("LEFT", s.minus, "RIGHT", 3, 0)
    s.value:SetWidth(width)
    s.value:SetJustifyH("CENTER")
    s.plus = S.button(parent, "+", 22, 20)
    s.plus:SetPoint("LEFT", s.value, "RIGHT", 3, 0)
    s.minus:SetScript("OnClick", function() step(-1); refresh(pane) end)
    s.plus:SetScript("OnClick", function() step(1); refresh(pane) end)
    function s:SetShown(on)
        for _, part in ipairs({ self.label, self.minus, self.value, self.plus }) do part:SetShown(on) end
    end
    return s
end

local function buildDetail(pane)
    local d = CreateFrame("Frame", nil, pane)
    d:SetPoint("TOPLEFT", pane, "TOPLEFT", LIST_W + GAP, -TOP)
    d:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    pane.detail = d

    d.empty = S.text(d, L["Pick a group on the left, or list a new one."], true)
    d.empty:SetPoint("TOPLEFT", d, "TOPLEFT", 4, -8)
    d.empty:SetPoint("RIGHT", d, "RIGHT", -4, 0)
    d.empty:SetJustifyH("LEFT")

    d.title = S.heading(d, "", 15)
    d.title:SetPoint("TOPLEFT", d, "TOPLEFT", 4, -2)
    d.title:SetPoint("RIGHT", d, "RIGHT", -4, 0)
    d.title:SetJustifyH("LEFT")
    d.info = S.text(d, "", false)
    d.info:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -6)
    d.info:SetPoint("RIGHT", d, "RIGHT", -4, 0)
    d.info:SetJustifyH("LEFT")
    d.info:SetWordWrap(true)

    d.players = UI.newList(d)
    d.players:SetColumns(PLAYER_COLUMNS)
    d.players.frame:SetPoint("TOPLEFT", d, "TOPLEFT", 0, -92)
    d.players.frame:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", 0, 64)

    d.join = {}
    for i, role in ipairs(GF.ROLES) do
        local b = S.button(d, "", 96, 26)
        b:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", (i - 1) * 100, 32)
        b:SetScript("OnClick", function() GF.join(pane.selected, role, reply(pane)) end)
        d.join[role] = b
    end
    d.leave = S.button(d, L["Leave"], 96, 26, "danger")
    d.leave:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 300, 32)
    d.leave:SetScript("OnClick", function() GF.leave(pane.selected, reply(pane)) end)

    d.edit = S.button(d, L["Edit"], 96, 26)
    d.edit:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 0, 0)
    d.edit:SetScript("OnClick", function()
        local v = GF.listing(pane.selected)
        if v then pane.draft = editDraft(v); pane.note:SetText(v.note); refresh(pane) end
    end)
    d.cancel = S.button(d, L["Cancel group"], 96, 26, "danger")
    d.cancel:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 100, 0)
    d.cancel:SetScript("OnClick", function()
        local id = pane.selected
        UI.confirm(L["Cancel this group? It disappears for everyone."], function() GF.cancel(id, reply(pane)) end)
    end)
    d.announce = S.button(d, L["Announce /g"], 96, 26, "primary")
    d.announce:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 200, 0)
    d.announce:SetScript("OnClick", function()
        local ok, why = GF.announce(pane.selected)
        say(pane, ok, ok and L["Announced in guild chat."] or why)
    end)
    tooltip(d.announce, L["Announce /g"], { L["Posts this group once to guild chat. Shared cooldown: 30 seconds."] })
end

local function buildForm(pane)
    local f = CreateFrame("Frame", nil, pane)
    f:SetPoint("TOPLEFT", pane, "TOPLEFT", LIST_W + GAP, -TOP)
    f:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    pane.form = f
    local function draft() return pane.draft end

    f.title = S.heading(f, "", 15)
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -2)
    f.hint = S.text(f, L["Tick up to 5 places on the left."], true)
    f.hint:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -24)

    f.day = stepper(f, pane, 4, 48, L["Day"], 110, function(n)
        draft().day = math.max(math.min(0, draft().day), math.min(MAX_DAYS, draft().day + n))
    end)
    f.hour = stepper(f, pane, 4, 76, L["Hour"], 40, function(n) draft().hour = (draft().hour + n) % 24 end)
    f.min = stepper(f, pane, 190, 76, L["Minute"], 40, function(n) draft().min = (draft().min + 15 * n) % 60 end)
    f.size = stepper(f, pane, 4, 104, L["Group size"], 40, function(n)
        local d = draft()
        d.size = math.max(math.max(2, d.slots.T + d.slots.H + d.slots.D), math.min(ns.Config.finderLimits.size, d.size + n))
    end)
    f.slots = {}
    for i, role in ipairs(GF.ROLES) do
        f.slots[role] = stepper(f, pane, 4, 104 + i * 28, S.roleText(role), 40, function(n)
            local d, def = draft(), T.sections[pane.section]
            local others = d.slots.T + d.slots.H + d.slots.D - d.slots[role]
            local room = def.strict and ns.Config.finderLimits.size or d.size
            local low = def.strict and math.max(0, 2 - others) or 0
            d.slots[role] = math.max(low, math.min(room - others, d.slots[role] + n))
        end)
    end

    f.roleLabel = S.text(f, L["Your role"], true)
    f.roleLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -224)
    f.role = {}
    for i, role in ipairs(GF.ROLES) do
        local b = S.button(f, S.roleText(role), 80, 22)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", 78 + (i - 1) * 84, -220)
        b:SetScript("OnClick", function()
            draft().role = draft().role ~= role and role or nil
            refresh(pane)
        end)
        f.role[role] = b
    end

    f.noteLabel = S.text(f, L["Note"], true)
    f.noteLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -256)
    pane.note = S.editBox(f, 300, 22)
    pane.note:SetPoint("TOPLEFT", f, "TOPLEFT", 78, -252)
    pane.note:SetMaxLetters(ns.Config.finderLimits.note)

    f.save = S.button(f, L["Save"], 110, 26, "primary")
    f.save:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    f.save:SetScript("OnClick", function()
        local d, def = pane.draft, draftDef(pane)
        local function done() pane.draft = nil end
        if d.id then
            GF.edit(d.id, def, reply(pane, done))
        else
            GF.create(def, d.role, reply(pane, done))
        end
    end)
    f.back = S.button(f, L["Back"], 110, 26)
    f.back:SetPoint("LEFT", f.save, "RIGHT", 8, 0)
    f.back:SetScript("OnClick", function() pane.draft = nil; pane.statusText = nil; refresh(pane) end)
end

local function build(pane)
    pane.new = S.button(pane, L["New listing"], 150, 24, "primary")
    pane.new:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, 0)
    pane.new:SetScript("OnClick", function()
        pane.draft = newDraft(pane.section)
        pane.note:SetText("")
        pane.statusText = nil
        refresh(pane)
    end)
    pane.status = S.text(pane, "", true)
    pane.status:SetPoint("LEFT", pane.new, "RIGHT", 10, 0)
    pane.status:SetPoint("RIGHT", pane, "RIGHT", -4, 0)
    pane.status:SetJustifyH("RIGHT")
    pane.status:SetWordWrap(false)

    pane.list = UI.newList(pane)
    pane.list.frame:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -TOP)
    pane.list.frame:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 0, 0)
    pane.list.frame:SetWidth(LIST_W)

    pane.message = S.text(pane, "", true, "GameFontHighlight")
    pane.message:SetPoint("LEFT", pane, "LEFT", 30, 20)
    pane.message:SetPoint("RIGHT", pane, "RIGHT", -30, 20)
    pane.message:SetJustifyH("CENTER")

    buildDetail(pane)
    buildForm(pane)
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

    local rows = { { header = true, cells = { "", L["Place"], L["Levels"] } } }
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
                refresh(pane)
            end,
        }
    end
    pane.list:SetColumns(ACT_COLUMNS)
    pane.list:SetRows(rows)
    paintBoxes(pane.list)

    f.title:SetText(d.id and L["Edit listing"] or L["New listing"])
    f.day.value:SetText(d.day == 0 and L["Today"] or (d.day == 1 and L["Tomorrow"] or Time.day(Time.addDays(ns.now(), d.day))))
    f.hour.value:SetText(("%02d"):format(d.hour))
    f.min.value:SetText(("%02d"):format(d.min))
    f.size:SetShown(not def.strict)
    f.size.value:SetText(tostring(d.size))
    for _, role in ipairs(GF.ROLES) do f.slots[role].value:SetText(tostring(d.slots[role])) end
    for _, role in ipairs(GF.ROLES) do
        f.role[role]:SetShown(not d.id)
        S.setSelected(f.role[role], d.role == role)
    end
    f.roleLabel:SetShown(not d.id)
    f.save:SetEnabled(ticked > 0)
end

local function playerRows(pane, v)
    local rows = {}
    local me = ns.me()
    for _, p in ipairs(v.players) do
        local m = ns.Store.member(p.player)
        local row = { cells = { S.roleIcon(p.role), UI.classColoured(p.player, m and m.class), m and m.level or "" } }
        if v.mine and not ns.Realms.same(p.player, me) then
            row.onClick = function(data)
                UI.actionMenu(data.frame, ns.shortName(p.player), { {
                    label = L["Remove from the group"],
                    onClick = function() GF.remove(v.id, p.player, reply(pane)) end,
                } })
            end
        end
        rows[#rows + 1] = row
    end
    if #rows == 0 then rows[1] = dimRow(L["Nobody has joined yet."]) end
    return rows
end

local function drawDetail(pane, v, why)
    local d = pane.detail
    local shown = v ~= nil
    d.empty:SetShown(not shown)
    for _, part in ipairs({ d.title, d.info, d.players.frame, d.leave }) do part:SetShown(shown) end
    for _, b in pairs(d.join) do b:SetShown(shown) end
    for _, b in ipairs({ d.edit, d.cancel, d.announce }) do b:SetShown(shown and v.mine) end
    if not shown then return end

    d.title:SetText(GF.activityNames(v.section, v.acts))
    local lines = {
        Time.format(v.start, true) .. "   " .. S.hex.dim .. L["Listed by %s"]:format(ns.shortName(v.lister)) .. "|r",
        L["Places %s"]:format(placesText(v)) .. "   " .. slotsText(v),
    }
    if v.note ~= "" then lines[#lines + 1] = S.hex.dim .. v.note .. "|r" end
    if v.removedMe then lines[#lines + 1] = ns.C.warn .. L[GF.TEXT.REMOVED] .. "|r" end
    d.info:SetText(table.concat(lines, "\n"))
    d.players:SetRows(playerRows(pane, v))

    for _, role in ipairs(GF.ROLES) do
        local b = d.join[role]
        b:SetText(v.myRole == role and (S.roleIcon(role) .. " " .. L["Joined"]) or (S.roleIcon(role) .. " " .. L["Join"]))
        b:SetEnabled(why == nil and not v.removedMe and v.myRole ~= role and GF.roleOpen(v, role))
    end
    d.leave:SetEnabled(v.myRole ~= nil)
end

local function drawList(pane, why)
    local listings = GF.listings(pane.section)
    local rows = { { header = true, cells = { L["When"], L["Place"], L["Lister"], L["Places"] } } }
    local selected
    for _, v in ipairs(listings) do
        if v.id == pane.selected then selected = v end
        rows[#rows + 1] = {
            selected = v.id == pane.selected,
            cells = { Time.shortDay(v.start) .. " " .. Time.clock(v.start, true), GF.activityNames(v.section, v.acts, true),
                ns.shortName(v.lister), placesText(v) },
            onClick = function() pane.selected = v.id; pane.statusText = nil; refresh(pane) end,
        }
    end
    if #listings == 0 then rows[2] = dimRow(L["No groups listed yet."]) end
    pane.list:SetColumns(LIST_COLUMNS)
    pane.list:SetRows(rows)
    paintBoxes(pane.list)
    if not selected then pane.selected = nil end
    drawDetail(pane, selected, why)
end

refresh = function(pane)
    local why = GF.block()
    local reading = not ns.myGuild() or why == GF.TEXT.READING
    pane.message:SetShown(reading)
    pane.message:SetText(not ns.myGuild() and L["You're not in a guild."] or L[GF.TEXT.READING])
    for _, part in ipairs({ pane.new, pane.status, pane.list.frame }) do part:SetShown(not reading) end
    pane.detail:SetShown(not reading and not pane.draft)
    pane.form:SetShown(not reading and pane.draft ~= nil)
    if reading then return end

    pane.new:SetEnabled(why == nil and not pane.draft)
    pane.status:SetText(pane.statusText or (why and (S.hex.dim .. L[why] .. "|r") or ""))
    if pane.draft then drawForm(pane) else drawList(pane, why) end
end

-- ---------------------------------------------------------------------
-- The tab: one page per section
-- ---------------------------------------------------------------------

local SECTION_NAMES = { d = ns.Lkey("DUNGEONS"), l = ns.Lkey("LEVELING"), b = ns.Lkey("PvP / BG") }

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
