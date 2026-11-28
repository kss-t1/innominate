--[=[---------------------------------------------------------------------
  TabGroupFinder — the Group Finder tab (design/2.0.1.md §5, in the Guild
  group): the dungeon checklist, your roles, and the guildmates who
  ticked the same dungeons. What it shows is GroupFinder.lua's.

  WHAT IT SHOWS

  Left, the checklist: a row per dungeon with a box, its name, the levels
  it is run at and how many guildmates are looking for it. A click on the
  row ticks or unticks it. It shows the dungeons at your level and for
  your faction (a little either side of its range); "Show all levels"
  shows the rest, and a dungeon you ticked is always shown. A dungeon
  the beta list does not have yet (Upper Blackrock Spire) is marked with
  a question mark after its levels and says so in its tooltip.

  Right, for each dungeon you ticked: its name, how the queue stands
  ("1 tank, 1 healer, 2 DPS - you're the 5th"), and each guildmate who
  ticked it, with their roles, level and class (read off the guild
  roster, not from what they announced). A click on a name opens a menu
  with Whisper and Invite to group.

  Above them, your roles (Tank, Healer, DPS: any number) and Leave all.
  Below, the chat-notice option and the last action's outcome. A tick
  needs a role: without one, the status line says so.

  pane.layout is where each part went (T.layout), for the tests.
  ns.GroupFinderTab (T) also holds what the Battleground Finder tab
  shares: placing parts, the rows' boxes, the guildmate menu, the
  names of classes.
-----------------------------------------------------------------------]=]

local _, ns = ...

local S  = ns.Skin
local UI = ns.UI
local GF = ns.GroupFinder

local T = {}
ns.GroupFinderTab = T

local CARD_H   = 150
local TOP      = CARD_H + 6         -- where the lists start
local BOTTOM_H = 24                 -- the notice row
local GAP      = 6
local LEFT_W   = 322

-- English keys (ns.Lkey), translated where they are shown: the pane's
-- message, a dim row, the status line (ns.L[text]).
local NOT_IN_GUILD = ns.Lkey("You're not in a guild.")
local READING      = ns.Lkey("Reading the guild roster…")
local HINT         = ns.Lkey("Click a name to whisper or invite.")

T.TEXT = {
    notInGuild = NOT_IN_GUILD, reading = READING, hint = HINT,
    nothingTicked = ns.Lkey("Tick the dungeons you want to run on the left."),
    nothingTicked2 = ns.Lkey("Guildmates looking for the same ones show up here."),
    noRole = ns.Lkey("Choose a role above to look for a group."),
    none = ns.Lkey("Nobody else is looking yet."),
    nothingAtLevel = ns.Lkey("No dungeons at your level: tick Show all levels."),
}

-- A box, the dungeon, its levels, the guildmates looking for it.
local LIST_COLUMNS = {
    { width = 22 },
    { fill = true },
    { width = 46, justify = "RIGHT" },
    { width = 44, justify = "RIGHT" },
}

-- Roles (up to three icons), the guildmate, level, class.
local MATCH_COLUMNS = {
    { width = 50 },
    { fill = true },
    { width = 30, justify = "RIGHT" },
    { width = 58 },
}

T.LIST_COLUMNS, T.MATCH_COLUMNS = LIST_COLUMNS, MATCH_COLUMNS

-- The last action's outcome, already coloured; kept across refreshes.
local status

-- Recruitment needs are separate from the player's own queued roles.
-- They are local to this pane/session: no new comms or saved data.
local NEED_ORDER = { "T", "H", "D" }
local NEED_LABEL = { T = "Tank", H = "Healer", D = "DPS" }

local function needCount(needs)
    local n = 0
    for _, role in ipairs(NEED_ORDER) do
        n = n + (needs[role] or 0)
    end
    return n
end

--- One plain guild-chat message; artwork is added only on the receiving client.
--- Selecting several dungeons means alternatives, not several separate groups.
local function selectedDungeons()
    local out = {}
    for _, d in ipairs(GF.dungeons()) do
        if GF.isTicked("d", d.n) then out[#out + 1] = d end
    end
    return out
end

local function roleList(roles)
    local out = {}
    for _, role in ipairs(NEED_ORDER) do
        if (roles or ""):find(role, 1, true) then out[#out + 1] = NEED_LABEL[role] end
    end
    return table.concat(out, " / ")
end

function T.announcement(dungeons, count, needs, mode, roles)
    -- Retain the old single-dungeon call shape for local callers.
    if dungeons.name then dungeons = { dungeons } end
    count = math.max(1, tonumber(count) or 1)
    needs = needs or {}
    mode = mode == "LFG" and "LFG" or "LFM"
    if #dungeons == 0 then return nil, "Najpierw zaznacz dungeon na liscie." end
    if mode == "LFG" and count ~= 1 then return nil, "LFG jest dostepne tylko podczas gry solo." end

    local smallest, largest, capacity = math.huge, 0, dungeons[1].size or 5
    local sameSize = true
    for _, d in ipairs(dungeons) do
        local size = d.size or 5
        local free = size - count
        if free <= 0 then return nil, "Grupa jest juz pelna dla: " .. ns.L[d.name] end
        smallest, largest = math.min(smallest, free), math.max(largest, free)
        if size ~= capacity then sameSize = false end
    end

    local detail
    if mode == "LFG" then
        local text = roleList(roles)
        if text == "" then return nil, "Wybierz przynajmniej jedna swoja role." end
        detail = " - Rola: " .. text
    else
        local total = needCount(needs)
        if total > smallest then
            return nil, ("Wybrano %d graczy, ale najmniejszy dungeon ma %d wolnych miejsc."):format(total, smallest)
        end
        local wanted = {}
        for _, role in ipairs(NEED_ORDER) do
            local n = needs[role] or 0
            if n > 0 then wanted[#wanted + 1] = n .. " " .. NEED_LABEL[role] end
        end
        if total == 0 then
            wanted[1] = (sameSize and tostring(smallest) or (smallest .. "-" .. largest)) .. " dowolne role"
        elseif total < largest then
            local extra = sameSize and tostring(smallest-total) or ((smallest-total) .. "-" .. (largest-total))
            wanted[#wanted + 1] = extra .. " dowolne"
        end
        detail = " - Szukamy: " .. table.concat(wanted, ", ")
    end

    local function line(short)
        local names = {}
        for _, d in ipairs(dungeons) do
            local name = short and (d.short or ns.L[d.name]) or ns.L[d.name]
            if mode == "LFM" and not sameSize then
                name = name .. (" (%d/%d)"):format(count, d.size or 5)
            end
            names[#names + 1] = name
        end
        local progress = mode == "LFM" and sameSize and (" (%d/%d)"):format(count, capacity) or ""
        return ("[INNOMINATE] %s: %s%s%s"):format(mode, table.concat(names, " / "), progress, detail)
    end
    local msg = line(false)
    if #msg > 255 then msg = line(true) end
    if #msg > 255 then return nil, "Ogloszenie jest za dlugie. Zaznacz mniej dungeonow." end
    return msg
end

-- The same roles apply to each alternative; the smallest group sets the limit.
local function availableForSelection()
    local capacity = math.huge
    local selected = selectedDungeons()
    for _, d in ipairs(selected) do capacity = math.min(capacity, d.size or 5) end
    if #selected == 0 then capacity = 5 end
    return math.max(0, capacity - GF.groupSize()), #selected > 0
end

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

local function syncNeeds(pane)
    local free = availableForSelection()
    local total = needCount(pane.needs)
    for _, role in ipairs(NEED_ORDER) do
        local control = pane.needControls[role]
        control.value:SetText(tostring(pane.needs[role]))
        control.minus:SetEnabled(pane.needs[role] > 0)
        control.plus:SetEnabled(total < free)
    end
    pane.resetNeeds:SetEnabled(total > 0)
    local caption
    if total > free then
        caption = "Za duzo rol!"
    elseif total == 0 then
        caption = "0 = dowolne role (LFM)"
    elseif total < free then
        caption = ("Nieprzypisane miejsca: %d"):format(free - total)
    else
        caption = "Wybrano wszystkie miejsca"
    end
    pane.needHint:SetText(caption)
end

-- ---------------------------------------------------------------------
-- Shared with the Battleground Finder
-- ---------------------------------------------------------------------

--- Pin a frame where a layout entry { x, r, y, b, w, h } says: pixels in
--- from the pane's left, right, top and bottom edges, and the size where
--- one side alone is pinned.
function T.put(pane, frame, at)
    frame:ClearAllPoints()

    local x, r, y, b = at.x, at.r, at.y, at.b
    local top, bottom = y ~= nil, b ~= nil
    local vy = top and -y or b

    if x and r then
        if top and bottom then
            frame:SetPoint("TOPLEFT", pane, "TOPLEFT", x, -y)
            frame:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -r, b)
        else
            local edge = top and "TOP" or "BOTTOM"
            frame:SetPoint(edge .. "LEFT", pane, edge .. "LEFT", x, vy)
            frame:SetPoint(edge .. "RIGHT", pane, edge .. "RIGHT", -r, vy)
        end
    else
        local side = x and "LEFT" or "RIGHT"
        local dx = x or -r
        if top and bottom then
            frame:SetPoint("TOP" .. side, pane, "TOP" .. side, dx, -y)
            frame:SetPoint("BOTTOM" .. side, pane, "BOTTOM" .. side, dx, b)
        else
            local edge = top and "TOP" or "BOTTOM"
            frame:SetPoint(edge .. side, pane, edge .. side, dx, vy)
        end
    end

    if at.w then
        frame:SetWidth(at.w)
    end
    if at.h then
        frame:SetHeight(at.h)
    end
end

--- Every part of a pane at its place in layout L, the rest hidden.
--- Placed again only when the layout's shape changed; pane.layout is
--- what was placed last.
function T.apply(pane, L, shape)
    if pane.shape ~= shape then
        pane.shape = shape
        for key, frame in pairs(pane.parts) do
            if L[key] then
                T.put(pane, frame, L[key])
            end
        end
        pane.layout = L
    end

    for key, frame in pairs(pane.parts) do
        frame:SetShown(pane.layout[key] ~= nil)
    end
end

--- The whole pane is one message (not in a guild, roster not read): an
--- English key, translated here.
function T.showMessage(pane, text)
    for _, frame in pairs(pane.parts) do
        frame:Hide()
    end
    pane.shape = nil
    pane.layout = nil
    pane.message:SetText(ns.L[text])
    pane.message:Show()
end

--- A dim row: text is an English key (translated here) or a line
--- already in the player's language.
function T.dimRow(text)
    return { cells = { S.hex.dim .. ns.L[text] .. "|r" } }
end

--- The message a pane shows in place of its parts, centred.
function T.messageText(pane)
    pane.message = S.text(pane, "", true, "GameFontHighlight")
    pane.message:SetPoint("LEFT", pane, "LEFT", 30, 20)
    pane.message:SetPoint("RIGHT", pane, "RIGHT", -30, 20)
    pane.message:SetJustifyH("CENTER")
    pane.message:Hide()
end

--- A tooltip on a frame: title, then lines.
function T.tooltip(frame, title, lines)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1, 1, true)
        for _, line in ipairs(lines) do
            GameTooltip:AddLine(line, S.colour.dim[1], S.colour.dim[2], S.colour.dim[3], true)
        end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

--- A list's rows that carry data.check get a box on the row, painted by
--- the skin's checkbox and left to the row's click: a row without it
--- hides the box. Call after the list's SetRows.
function T.paintBoxes(list)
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

--- "Warrior" for the class file token WARRIOR.
function T.className(class)
    if not (ns.usable(class) and type(class) == "string" and class ~= "") then
        return ""
    end

    local names = LOCALIZED_CLASS_NAMES_MALE
    if type(names) == "table" and type(names[class]) == "string" then
        return names[class]
    end

    return class:sub(1, 1):upper() .. class:sub(2):lower()
end

--- The roles as the icons of a list cell.
function T.roleIcons(roles)
    local out = ""
    for c in (roles or ""):gmatch(".") do
        out = out .. S.roleIcon(c)
    end

    return out
end

--- A guildmate's cells under the MATCH_COLUMNS: roles (or, for the
--- Battleground Finder, the Healer flag), name in the class colour (dim
--- while already in our group), level and class.
function T.memberCells(m, roleCell)
    local mem = m.member or {}
    local name
    if m.inGroup then
        name = S.hex.dim .. ns.shortName(m.name) .. "|r"
    else
        name = UI.classColoured(m.name, mem.class)
    end

    return { roleCell, name, tostring(mem.level or "?"), T.className(mem.class) }
end

--- The tooltip of a guildmate's row.
function T.memberTooltip(m, extra)
    return function(tip)
        local gold, dim, text = S.colour.gold, S.colour.dim, S.colour.text
        local mem = m.member or {}
        tip:AddLine(ns.shortName(m.name), gold[1], gold[2], gold[3])
        tip:AddLine(ns.L["Level %s %s"]:format(tostring(mem.level or "?"), T.className(mem.class)), text[1], text[2], text[3])
        if extra then
            tip:AddLine(extra, text[1], text[2], text[3], true)
        end
        if m.inGroup then
            tip:AddLine(ns.L["Already in your group."], dim[1], dim[2], dim[3])
        else
            tip:AddLine(ns.L["Click to whisper or invite."], dim[1], dim[2], dim[3])
        end
    end
end

--- Whisper and Invite to group for a guildmate row.
function T.memberMenu(rowFrame, m)
    local why
    if m.inGroup then
        why = ns.L["They're in your group already."]
    elseif not GF.mayInvite() then
        why = GF.TEXT.cantLead
    end

    UI.actionMenu(rowFrame, ns.shortName(m.name), {
        { label = ns.L["Whisper"], onClick = function() GF.whisper(m.name) end },
        { label = ns.L["Invite to group"], disabled = why ~= nil, tip = why and ns.L[why],
          onClick = function() GF.invite(m.name) end },
    })
end

-- ---------------------------------------------------------------------
-- Words
-- ---------------------------------------------------------------------

-- English keys, translated where the line is built.
local ORDINAL = { ns.Lkey("1st"), ns.Lkey("2nd"), ns.Lkey("3rd"), ns.Lkey("4th"), ns.Lkey("5th") }

--- "1 tank, 1 healer, 3 DPS" from a summary (only the roles anyone plays).
function T.rolePhrase(s)
    local parts = {}
    if s.T > 0 then
        parts[#parts + 1] = (s.T == 1 and ns.L["%d tank"] or ns.L["%d tanks"]):format(s.T)
    end
    if s.H > 0 then
        parts[#parts + 1] = (s.H == 1 and ns.L["%d healer"] or ns.L["%d healers"]):format(s.H)
    end
    if s.D > 0 then
        parts[#parts + 1] = ns.L["%d DPS"]:format(s.D)
    end

    return table.concat(parts, ", ")
end

--- How a dungeon's queue stands, in one line.
function T.queueLine(s)
    if s.others == 0 then
        return T.TEXT.none
    end

    local line = T.rolePhrase(s)
    if s.nth <= #ORDINAL then
        line = ns.L["%s — you're the %s"]:format(line, ns.L[ORDINAL[s.nth]])
    else
        line = ns.L["%s — %d others, enough for a group"]:format(line, s.others)
    end
    if s.ready then
        line = line .. " " .. S.hex.ok .. ns.L["(a full group is ready)"] .. "|r"
    end

    return line
end

--- "13-19", with a question mark where the range is an estimate.
function T.levels(d)
    return ("%d-%d%s"):format(d.min, d.max, d.live == false and "?" or "")
end

-- ---------------------------------------------------------------------
-- Layout
-- ---------------------------------------------------------------------

--- Where each part of the pane goes: key -> { x, r, y, b, w, h }, pixels
--- in from the pane's left, right, top and bottom edges.
function T.layout()
    return {
        card   = { x = 0,           r = 0, y = 0,   h = CARD_H },
        list   = { x = 0,           w = LEFT_W, y = TOP, b = BOTTOM_H + GAP },
        match  = { x = LEFT_W + GAP, r = 0, y = TOP, b = BOTTOM_H + GAP },
        status = { x = 340,         r = 166, b = 0, h = BOTTOM_H },
        announce = { r = 6, b = 1, w = 152, h = 29 },
    }
end

-- ---------------------------------------------------------------------
-- The tab
-- ---------------------------------------------------------------------

local refresh

--- The status line's reporter: text is an English key (a reason
--- GroupFinder gives) or a line already in the player's language.
local function reporter(pane)
    return function(ok, text)
        status = (ok and ns.C.ok or ns.C.warn) .. (text and ns.L[text] or "") .. "|r"
        refresh(pane)
    end
end

local function dungeonTooltip(d, others)
    return function(tip)
        local gold, dim, text = S.colour.gold, S.colour.dim, S.colour.text
        tip:AddLine(ns.L[d.name], gold[1], gold[2], gold[3])
        tip:AddLine(ns.L["Levels %d-%d, %d players"]:format(d.min, d.max, d.size or 5), text[1], text[2], text[3])
        if d.side then
            tip:AddLine(d.side == "Horde" and ns.L["Horde only."] or ns.L["Alliance only."], dim[1], dim[2], dim[3])
        end
        if d.live == false then
            tip:AddLine(ns.L["Not on the beta dungeon list yet: its levels are an estimate."], dim[1], dim[2], dim[3], true)
        end
        tip:AddLine("Zaznacz dungeon, aby przygotowac ogloszenie /g.", text[1], text[2], text[3], true)
    end
end

local function showAll()
    return ns.settings and ns.settings.finderShowAll == true
end

local function checklistRows(pane)
    local rows = { { header = true, cells = { "", ns.L["Dungeon"], ns.L["Levels"], "" } } }
    local say = pane.say
    local shown = GF.visibleDungeons(showAll())
    -- No scanning for players or other group-finder broadcasts.

    for _, d in ipairs(shown) do
        local on = GF.isTicked("d", d.n)
        local others = 0
        local name = on and (S.hex.gold .. ns.L[d.name] .. "|r") or ns.L[d.name]

        rows[#rows + 1] = {
            id = d.n,
            check = on,
            cells = {
                "", name, T.levels(d),
                "",
            },
            tooltip = dungeonTooltip(d, others),
            onClick = function()
                local ok, why = GF.tick("d", d.n, not GF.isTicked("d", d.n))
                if ok then
                    status = nil
                    refresh(pane)
                else
                    say(false, why)
                end
            end,
        }
    end

    if #shown == 0 then
        rows[#rows + 1] = T.dimRow(T.TEXT.nothingAtLevel)
    end

    return rows
end

--- "Looking as Tank, DPS."
local function rolesLine(m)
    local names = {}
    for c in m.roles:gmatch(".") do
        names[#names + 1] = ns.L[S.roleLabel[c]]
    end

    return ns.L["Looking as %s."]:format(table.concat(names, ", "))
end

local function previewText(pane)
    local selected=selectedDungeons()
    if #selected==0 then
        return "|cffffd58cPODGLAD OGLOSZENIA /g|r\n\nWybierz dungeon na liscie po lewej.\n\nTylko reczne ogloszenia. Brak kolejek i powiadomien."
    end
    local msg,why=T.announcement(selected,GF.groupSize(),pane.needs,pane.mode,GF.roles())
    return "|cffffd58cPODGLAD OGLOSZENIA /g|r\n\n"..(msg or why or "Uzupelnij role.")
        .."\n\nWiadomosc wysylana tylko przyciskiem OGLOS /g.\nBrak automatycznego szukania graczy."
end

local function build(pane)
    local parts = {}
    pane.parts = parts
    pane.say = reporter(pane)

    pane.card = S.card(pane, "Dungeony - wybierz tryb i role")
    parts.card = pane.card
    local body = pane.card.body

    pane.mode = GF.groupSize() > 1 and "LFM" or "LFG"
    pane.lfg = S.button(body, "LFG - szukam grupy", 166, 24)
    pane.lfg:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    pane.lfg:SetScript("OnClick", function() pane.mode="LFG"; refresh(pane) end)
    pane.lfm = S.button(body, "LFM - szukam graczy", 166, 24)
    pane.lfm:SetPoint("LEFT",pane.lfg,"RIGHT",8,0)
    pane.lfm:SetScript("OnClick", function() pane.mode="LFM"; refresh(pane) end)
    local ownLabel=S.text(body,"Twoja rola:",false)
    ownLabel:SetPoint("TOPLEFT",body,"TOPLEFT",0,-35)
    pane.roleBoxes = {}
    for i, role in ipairs(S.roleOrder) do
        local box = S.checkbox(body, S.roleText(role),
            function() return GF.hasRole(role) end,
            function(v)
                local ok, why = GF.setRole(role, v)
                if not ok then
                    pane.say(false, why)
                end
            end,
            function() refresh(pane) end)
        box:SetPoint("TOPLEFT", body, "TOPLEFT", 102 + (i - 1) * 92, -32)
        T.tooltip(box, ns.L[S.roleLabel[role]], { ns.L["Tick every role you can play; guildmates see them next to your name."] })
        pane.roleBoxes[role] = box
    end

    pane.showAll = S.checkbox(body, ns.L["Show all levels"],
        function() return showAll() end,
        function(v) if ns.settings then ns.settings.finderShowAll = v end end,
        function() refresh(pane) end)
    pane.showAll:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -87)
    T.tooltip(pane.showAll, ns.L["Show all levels"],
        { ns.L["List every dungeon, whatever your level. The ones you ticked are always shown."] })

    -- A separate row: who is missing, not what roles I can play.
    pane.needs = { T = 0, H = 0, D = 0 }
    pane.needControls = {}
    pane.needLabels = {}
    local needLabel = S.text(body, "Brakujace role:", false)
    pane.needLabels[#pane.needLabels+1]=needLabel
    needLabel:SetPoint("TOPLEFT", body, "TOPLEFT", 2, -62)
    for i, roleKey in ipairs(NEED_ORDER) do
        local role = roleKey
        local x = 125 + (i - 1) * 103
        local label = S.text(body, S.roleText(role), false)
        pane.needLabels[#pane.needLabels+1]=label
        label:SetPoint("TOPLEFT", body, "TOPLEFT", x, -54)
        local minus = S.button(body, "-", 22, 19)
        minus:SetPoint("TOPLEFT", body, "TOPLEFT", x, -69)
        local value = S.text(body, "0", false)
        value:SetPoint("LEFT", minus, "RIGHT", 3, 0)
        value:SetWidth(22)
        value:SetJustifyH("CENTER")
        local plus = S.button(body, "+", 22, 19)
        plus:SetPoint("LEFT", value, "RIGHT", 3, 0)
        pane.needControls[role] = { value = value, minus = minus, plus = plus }
        minus:SetScript("OnClick", function()
            pane.needs[role] = math.max(0, pane.needs[role] - 1)
            syncNeeds(pane)
        end)
        plus:SetScript("OnClick", function()
            if needCount(pane.needs) < availableForSelection() then
                pane.needs[role] = pane.needs[role] + 1
            end
            syncNeeds(pane)
        end)
    end
    pane.resetNeeds = S.button(body, "Wyzeruj", 68, 20)
    pane.resetNeeds:SetPoint("TOPLEFT", body, "TOPLEFT", 438, -69)
    pane.resetNeeds:SetScript("OnClick", function()
        for _, role in ipairs(NEED_ORDER) do pane.needs[role] = 0 end
        syncNeeds(pane)
    end)
    pane.needHint = S.text(body, "", true)
    pane.needHint:SetPoint("TOPLEFT", body, "TOPLEFT", 222, -91)
    pane.needHint:SetPoint("RIGHT", body, "RIGHT", -4, 0)
    pane.needHint:SetWordWrap(false)
    syncNeeds(pane)
    -- The current party size affects only the local announcement form.
    ns.on("GROUP_ROSTER_UPDATE", function()
        if pane:IsVisible() then syncNeeds(pane) end
    end)

    pane.announceGuild = S.button(pane, "OGLOS /g", 152, 29, "primary")
    parts.announce = pane.announceGuild
    T.tooltip(pane.announceGuild, "Ogloszenie na /g", {
        "Zaznacz jeden lub kilka dungeonow po lewej.",
        "Wybierz tryb LFG lub LFM u gory.",
        "Wszystkie zaznaczone trafia do jednej wiadomosci.",
        "Brak wyszukiwania, list kolejek i automatycznych ogloszen.",
    })
    pane.announceGuild:SetScript("OnClick", function(self)
        if not ns.myGuild() then ns.print("Nie jestes w gildii.", ns.C.warn); return end
        local function send(mode, only)
            if not ns.myGuild() then ns.print("Nie jestes w gildii.", ns.C.warn); return end
            if type(InCombatLockdown) == "function" and InCombatLockdown() then
                ns.print("Wyslij ogloszenie poza walka.", ns.C.warn); return
            end
            local targets = selectedDungeons()
            if only then
                if not GF.isTicked("d", only.n) then
                    ns.print("Ten dungeon nie jest juz zaznaczony.", ns.C.warn); return
                end
                targets = { only }
            end
            local msg, why = T.announcement(targets, GF.groupSize(), pane.needs, mode, GF.roles())
            if not msg then
                ns.print(why, ns.C.warn)
                syncNeeds(pane)
                return
            end
            if type(SendChatMessage) == "function" then
                SendChatMessage(msg, "GUILD")
            else
                ns.print("Wysylanie ogloszen jest niedostepne.", ns.C.warn)
            end
        end
        send(pane.mode)

    end)

    pane.leave = S.button(body, "Wyczysc dungeony", 122, 24)
    pane.leave:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
    pane.leave:SetScript("OnClick", function()
        for n in pairs(GF.ticked("d")) do GF.tick("d", n, false) end
        status = nil
        refresh(pane)
    end)

    pane.list = UI.newList(pane)
    pane.list:SetColumns(LIST_COLUMNS)
    parts.list = pane.list.frame

    pane.preview = S.text(pane, "", true)
    pane.preview:SetWordWrap(true)
    pane.preview:SetJustifyH("LEFT")
    pane.preview:SetJustifyV("TOP")
    parts.match = pane.preview

    pane.status = S.text(pane, "", true)
    pane.status:SetWordWrap(false)
    pane.status:SetJustifyH("RIGHT")
    parts.status = pane.status

    T.messageText(pane)
end

refresh = function(pane)
    if not ns.myGuild() then
        return T.showMessage(pane, NOT_IN_GUILD)
    end

    local me = ns.me()
    if not (me and ns.Store.member(me)) then
        return T.showMessage(pane, READING)
    end
    pane.message:Hide()

    T.apply(pane, T.layout(), "main")
    pane.status:ClearAllPoints()
    pane.status:SetPoint("BOTTOMLEFT",pane,"BOTTOMLEFT",350,4)
    pane.status:SetPoint("RIGHT",pane.announceGuild,"LEFT",-8,0)
    pane.status:SetHeight(19)

    for _, box in pairs(pane.roleBoxes) do
        box:Sync()
    end
    pane.showAll:Sync()
    if GF.groupSize()>1 and pane.mode=="LFG" then pane.mode="LFM" end
    pane.lfg:SetEnabled(GF.groupSize()==1)
    S.setSelected(pane.lfg,pane.mode=="LFG")
    S.setSelected(pane.lfm,pane.mode=="LFM")
    -- Recruitment controls are live only in LFM; own roles remain visible.
    for _,control in pairs(pane.needControls) do
        control.minus:SetShown(pane.mode=="LFM")
        control.plus:SetShown(pane.mode=="LFM")
        control.value:SetShown(pane.mode=="LFM")
    end
    for _,label in ipairs(pane.needLabels or {}) do label:SetShown(pane.mode=="LFM") end
    pane.resetNeeds:SetShown(pane.mode=="LFM")
    pane.needHint:SetShown(pane.mode=="LFM")
    pane.leave:SetEnabled(next(GF.ticked("d"))~=nil)

    pane.list:SetRows(checklistRows(pane))
    T.paintBoxes(pane.list)
    pane.preview:SetText(previewText(pane))

    pane.status:SetText(status or (S.hex.dim .. "Tylko reczne ogloszenia /g" .. "|r"))
    local _, selected = availableForSelection()
    pane.announceGuild:SetEnabled(selected)
    local n = #selectedDungeons()
    pane.announceGuild:SetText(n > 0 and ("OGLOS /g (" .. n .. ")") or "OGLOS /g")
    syncNeeds(pane)
end

--- For the tests: the tab's own build and refresh, and its status line.
T.build, T.refresh = build, function(pane) return refresh(pane) end

function T.status()
    return status
end

function T.clearStatus()
    status = nil
end

T.tab = {
    id      = "groupfinder",
    label   = ns.Lkey("Group Finder"),
    short   = "Finder",
    group   = "guild",
    icon    = "Interface\\Icons\\INV_Misc_GroupLooking",
    order   = 6,
    build   = build,
    refresh = refresh,
}
local activeFinderPane
local function buildFinder(pane)
    activeFinderPane=pane
    pane.finderPage=T.requestedPage or "d"
    T.requestedPage=nil
    pane.finderButtons={}
    for i,key in ipairs({"d","l","b"}) do
        local names={d="DUNGEONY",l="LEVELOWANIE",b="PvP / BG"}
        local b=S.button(pane,names[key],150,28)
        b:SetPoint("TOPLEFT",pane,"TOPLEFT",(i-1)*158,0)
        b:SetScript("OnClick",function() pane.finderPage=key; UI.showTab("groupfinder") end)
        pane.finderButtons[key]=b
    end
    pane.finderChildren={}
end
local function refreshFinder(pane)
    local key=pane.finderPage or "d"
    for k,b in pairs(pane.finderButtons) do S.setSelected(b,k==key) end
    for k,child in pairs(pane.finderChildren) do if k~=key then child:Hide() end end
    local def=key=="d" and T or (key=="l" and ns.LevelFinderTab or ns.BGFinderTab)
    local child=pane.finderChildren[key]
    if not child then
        child=CreateFrame("Frame",nil,pane)
        child:SetPoint("TOPLEFT",pane,"TOPLEFT",0,-35)
        child:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT",0,0)
        pane.finderChildren[key]=child
        def.build(child)
    end
    child:Show(); def.refresh(child)
end
T.tab.build=buildFinder; T.tab.refresh=refreshFinder
UI.registerTab(T.tab)
UI.command("lfgdiag", function() GF.report() end)
UI.command("bg", function()
    T.requestedPage="b"
    UI.open("groupfinder")
    if activeFinderPane then
        activeFinderPane.finderPage="b"
        T.requestedPage=nil
        UI.showTab("groupfinder")
    end
end)
