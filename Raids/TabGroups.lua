--[[---------------------------------------------------------------------
  TabGroups — the Raid Groups tab: each raid team and who is on it, from
  the saved shared copy, never a builder's draft. Hidden teams show only
  to builders, who can click a team to open it in Raid Builder.

  Before the guild has answered a first install's compare, a team says
  its members haven't loaded and shows "?" for the count: an empty-
  looking team that is really full would be wrong.

  Teams are listed by name, A to Z, the number breaking a tie.
-----------------------------------------------------------------------]]

local _, ns = ...
local L = ns.L

local S = ns.Skin

-- Role icon, name, level, role, GS, then the fill column (online/offline; a
-- header's counts). The icon has a column of its own so names line up
-- whether or not their row has one (see Skin), and it sets the names in
-- from their team's header. A header's title spans the first four, so
-- their widths split the header between title and counts: these leave
-- the title room for a 24-character name plus "40-man · hidden", and the
-- counts about 290 px at the window's minimum size (780 x 500: rows of
-- 576 px for their cells). 2.0's header rows are small capitals, which
-- the title's 280 px still hold.
local COLUMNS = {
    S.ROLE_COLUMN,
    { width = 258 },
    { width = 32, justify = "CENTER" },
    { width = 58, justify = "CENTER" },
    { width = 96 }, -- Ranga gildyjna
    { width = 50, justify = "CENTER" }, -- INNOMINATE GS
    { width = 60, justify = "CENTER" }, -- Frekwencja (90 dni)
    { fill = true, justify = "RIGHT" },
}

-- Under a team's header, in the name column. Looked up where drawn, in
-- the language of the moment.
local NOT_LOADED_TEXT = ns.Lkey("Members aren't loaded yet: still asking the guild.")
local NOBODY_TEXT     = ns.Lkey("Nobody on this team yet.")

-- ---------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------

local function levelText(level)
    return (type(level) == "number" and level > 0) and ("%d"):format(level) or ""
end

local joinAnd = ns.joinAnd

--- A team's name as the A-to-Z rule compares it: case-folded (Store.fold,
--- as Store.groups sorts).
local function folded(name)
    local fold = ns.Store.fold
    name = type(name) == "string" and name or ""

    return fold and fold(name) or name:lower()
end

--- The teams ({ id, name, ... } each) by name A to Z, the id breaking a
--- tie. A new list; the one given is left alone.
local function byName(groups)
    local out = {}
    for i, g in ipairs(groups) do
        out[i] = g
    end

    table.sort(out, function(a, b)
        local x, y = folded(a.name), folded(b.name)
        if x ~= y then
            return x < y
        end

        return a.id < b.id
    end)

    return out
end

--- Whose alt a member is, or their alts, for a tooltip: from the guild's
--- two-sided links (nothing where Alts isn't loaded, or nothing links).
local function altLines(tip, name)
    local Alts = ns.Alts
    if not (Alts and Alts.playerOf and Alts.charactersOf) then
        return
    end

    local player = Alts.playerOf(name)
    local chars  = Alts.charactersOf(player)
    if type(chars) ~= "table" or #chars < 2 then
        return
    end

    local others = {}
    for i = 2, #chars do
        if chars[i] ~= name then
            others[#others + 1] = ns.shortName(chars[i])
        end
    end

    local dim = S.colour.dim
    if player ~= name then
        tip:AddLine(L["Alt of %s"]:format(ns.shortName(player)), dim[1], dim[2], dim[3])
        if #others > 0 then
            tip:AddLine(L["Other alts: %s"]:format(table.concat(others, ", ")), dim[1], dim[2], dim[3], true)
        end
    elseif #others > 0 then
        tip:AddLine(L["Alts: %s"]:format(table.concat(others, ", ")), dim[1], dim[2], dim[3], true)
    end
end

-- Use the role selected for this raid, not the guild role, when known.
local function displayRole(m)
    if m.raidSignup then return m.raidRole end
    return m.tag and m.tag.role
end

local roleOrder = { T=1, H=2, D=3 }
local function memberOrder(a, b)
    if not not a.raidLeader ~= not not b.raidLeader then
        return not not a.raidLeader
    end
    local ar, br = roleOrder[displayRole(a)] or 4, roleOrder[displayRole(b)] or 4
    if ar ~= br then return ar < br end
    local an, bn = folded(a.name), folded(b.name)
    if an ~= bn then return an < bn end
    return a.name < b.name
end

--- { T, H, D, none } counts for a team's members.
local function roleCounts(members)
    local n = { T = 0, H = 0, D = 0, none = 0 }
    for _, m in ipairs(members) do
        local role = displayRole(m)
        if role == "T" or role == "H" or role == "D" then
            n[role] = n[role] + 1
        else
            n.none = n.none + 1
        end
    end

    return n
end

local function raidMemberKey(name)
    local canonical = ns.Store.canonical(name) or name
    local player = ns.Alts.playerOf(canonical) or canonical
    return ns.Realms.key(player)
end

local function eventRoleMaps()
    local out,reserves,titles,events={},{},{},{}
    if not (ns.Raids and ns.Raids.events and ns.EventGroups and ns.EventGroups.roster) then return out,reserves,titles,events end
    for _,ev in ipairs(ns.Raids.events({all=true})) do
        if ev.state~="cancelled" then
            local roster=ns.EventGroups.roster(ev)
            for _,group in ipairs(roster.groups) do
                local groupId=group.id
                if not group.reserve then
                    out[groupId]=out[groupId] or {}
                    events[groupId]=ev.id
                    titles[groupId]=ev.title.." / "..group.label
                    for _,row in ipairs(roster.rows[groupId] or {}) do
                        out[groupId][raidMemberKey(row.player)]={signup=row.signup,role=row.role,offRole=row.offRole,leader=row.raidLeader,eventId=ev.id,groupId=groupId}
                    end
                end
            end
            if #roster.reserve>0 then
                local members={}
                for _,row in ipairs(roster.reserve) do
                    local m=ns.Store.member(row.signup and row.signup.bring or row.player) or ns.Store.member(row.player)
                    if m then
                        local copy={}; for k,v in pairs(m) do copy[k]=v end
                        copy.snapshot=row.signup; copy.raidRole=row.role; copy.raidOffRole=row.offRole; copy.raidSignup=true
                        members[#members+1]=copy
                    end
                end
                if #members>0 then reserves[#reserves+1]={name=ev.title.." / Rezerwa",members=members} end
            end
        end
    end
    return out,reserves,titles,events
end

local function applyRaidRoles(members, roleMap)
    if not roleMap then return members end
    local out = {}
    for i, m in ipairs(members) do
        local copy = {}
        for k, v in pairs(m) do copy[k] = v end
        local info = roleMap[raidMemberKey(m.name)]
        if info then
            copy.snapshot=info.signup
            local signed=info.signup and ns.Store.member(info.signup.bring or info.signup.char)
            if signed then
                copy.name,copy.short,copy.class,copy.level,copy.online=signed.name,signed.short,signed.class,signed.level,signed.online
            end
            copy.raidRole = info.role
            copy.raidOffRole = info.offRole
            copy.raidSignup=true; copy.raidLeader=info.leader; copy.raidEventId=info.eventId; copy.raidGroupId=info.groupId
        end
        out[i] = copy
    end
    return out
end

local function raidSpecText(mainRole, offRole)
    local parts = {}
    if mainRole then parts[#parts + 1] = S.roleIcon(mainRole) end
    if offRole then parts[#parts + 1] = "OS "..S.roleIcon(offRole) end
    return #parts > 0 and table.concat(parts, " ") or (S.hex.dim .. "—|r")
end

--- "20/20 · Tanks 2 · Healers 5 · DPS 13", the fill in red past the size,
--- or a dim "?/20" while the members are not known.
--- The fill leads: a cell too narrow for the line loses its end to the
--- ellipsis, and the fill is the figure that matters.
local function countsText(members, size, known)
    if not known then
        return S.hex.dim .. ("?/%d"):format(size) .. "|r"
    end

    local n    = roleCounts(members)
    local fill = ("%d/%d"):format(#members, size)
    if #members > size then
        fill = S.hex.olympus .. fill .. "|r"
    end

    return L["%s · Tanks %d · Healers %d · DPS %d"]:format(fill, n.T, n.H, n.D)
end

--- Everything the header says, in full: on a narrow window its counts
--- cell can still lose its end.
local function headerTooltip(g, members, known, canBuild)
    return function(tip)
        tip:AddLine((g.displayTitle or ns.EventGroups.displayName(g.name)), S.colour.gold[1], S.colour.gold[2], S.colour.gold[3])
        tip:AddLine((g.visible and L["%d-man"] or L["%d-man, hidden from members"]):format(g.size),
            S.colour.dim[1], S.colour.dim[2], S.colour.dim[3])

        if known then
            local n, count = roleCounts(members), #members
            if count > g.size then
                tip:AddLine(L["%d on the team: %d over its size"]:format(count, count - g.size),
                    S.colour.olympus[1], S.colour.olympus[2], S.colour.olympus[3])
            else
                tip:AddLine(L["%d of %d places filled"]:format(count, g.size), 1, 1, 1)
            end
            tip:AddLine(L["Tanks %d · Healers %d · DPS %d · No role %d"]:format(n.T, n.H, n.D, n.none),
                S.colour.text[1], S.colour.text[2], S.colour.text[3])
        else
            tip:AddLine(L["Members aren't loaded yet."], S.colour.dim[1], S.colour.dim[2], S.colour.dim[3])
        end

        if canBuild then
            tip:AddLine(L["Click to edit it in Raid Builder."], 1, 1, 1)
        end
    end
end

--- ordered: the teams this viewer may see, A to Z.
local function memberTooltip(m, ordered)
    return function(tip)
        local tag = m.tag or {}
        local groups = tag.groups or {}

        tip:AddLine(m.short or ns.shortName(m.name), 1, 1, 1)
        if m.rankName then
            tip:AddLine(m.rankName, S.colour.dim[1], S.colour.dim[2], S.colour.dim[3])
        end
        local mainRole = displayRole(m)
        local offRole = m.raidOffRole
        local roleLabel = S.roleText(mainRole)
        if offRole then roleLabel = roleLabel .. " / " .. S.roleText(offRole) end
        tip:AddLine("Main spec: "..S.roleText(mainRole),1,1,1)
        if offRole then tip:AddLine("Off spec: "..S.roleText(offRole),1,1,1) end
        if m.raidLeader then tip:AddLine("Raid Leader",1,0.3,0.3) end
        if m.snapshot and m.snapshot.gsSpec then
            tip:AddLine(L["At signup: %s"]:format(ns.GearProfiles.name(m.snapshot.gsSpec)),1,.83,.4)
            ns.GS.signupTip(tip,m.snapshot)
        elseif ns.GS and ns.GS.tooltip then ns.GS.tooltip(tip, m.name) end
        tip:AddLine("Frekwencja (90 dni, zatwierdzone rajdy): " ..
            (ns.SoftRes and ns.SoftRes.attendanceText(m.name) or "—"), 0.72, 0.87, 0.68)
        altLines(tip, m.name)

        -- Only the teams this viewer may see: a member's hidden teams stay
        -- hidden in their tooltip too. A to Z, as every list of teams.
        local teams = {}
        for _, g in ipairs(ordered) do
            if groups[g.id] then
                teams[#teams + 1] = (g.displayTitle or ns.EventGroups.displayName(g.name))
            end
        end
        if #teams > 0 then
            tip:AddLine(L["Raid groups: %s"]:format(table.concat(teams, ", ")),
                S.colour.text[1], S.colour.text[2], S.colour.text[3], true)
        end
    end
end

-- Invites go to the player's *current* party or raid.  An INNOMINATE
-- planning group is not a live WoW raid, so never claim this moves members
-- automatically into their planned raid team.
local function raidInvite(name)
    if type(name) ~= "string" or name == "" then return end
    if type(InCombatLockdown) == "function" and InCombatLockdown() then
        ns.print("Zapraszanie do grupy nie jest dostepne podczas walki.", ns.C.warn)
        return
    end
    local grouped = (type(IsInGroup) == "function" and IsInGroup())
        or (type(GetNumGroupMembers) == "function" and GetNumGroupMembers() > 0)
    if grouped and not ((type(UnitIsGroupLeader) == "function" and UnitIsGroupLeader("player"))
        or (type(UnitIsGroupAssistant) == "function" and UnitIsGroupAssistant("player"))) then
        ns.print("Aby zapraszac do obecnej grupy/rajdu, musisz byc liderem lub asystentem.", ns.C.warn)
        return
    end
    if ns.invitePlayer(name) then
        ns.print("Proba zaproszenia " .. (ns.shortName and ns.shortName(name) or name)
            .. " do obecnej grupy/rajdu. Gracz musi zaakceptowac zaproszenie.")
    else
        ns.print("Nie udalo sie wyslac zaproszenia: " .. name, ns.C.warn)
    end
end

-- Open a whisper to the selected guildmate without sending any text.
-- ns.addressName preserves WoW Forever's two-part character names.
local function raidWhisper(name)
    local target = ns.addressName(name)
    if not target then return end
    if type(ChatFrame_SendTell) == "function" then
        ChatFrame_SendTell(target)
    elseif type(ChatFrame_OpenChat) == "function" then
        ChatFrame_OpenChat("/w " .. target .. " ")
    else
        ns.print("Klient WoW nie udostepnia funkcji otwierania szeptu.", ns.C.warn)
    end
end

local RAID_RANK_COLORS = {
    pogromca="ff8585",arcyrzemieslnik="ff8585",["arcyrzemieślnik"]="ff8585",czempion="ff8585",champion="ff8585",
    bezimienny = "ffff00", towarzysz = "44dd55",
    zdobywca = "d87919", straznik = "d87919", ["strażnik"] = "d87919", czeladnik = "d87919",
    rada = "bd77ed", opiekun = "b52b35",
}
local function rankText(m)
    local rank = m.rankName
    if type(rank) ~= "string" or rank == "" then return S.hex.dim .. "—|r" end
    return "|cff" .. (RAID_RANK_COLORS[rank:lower()] or "aab7aa") .. rank .. "|r"
end

local function memberRow(m, me, ordered, position)
    local isMe = m.name == me
    local role = displayRole(m)
    local offRole = m.raidOffRole
    local name = ns.UI.classColoured(m.name, m.class)
    if m.snapshot and m.snapshot.gsSpec then name=name.."  |cffe4c46b"..ns.GearProfiles.name(m.snapshot.gsSpec).."|r" end
    if m.raidLeader then name = name .. " |cffff5555[Raid Leader]|r" end
    if isMe then
        name = name .. S.hex.dim .. " " .. L["(you)"] .. "|r"
    end

    return {
        cells = {
            S.roleIcon(role),
            name,
            levelText(m.level),
            raidSpecText(role, offRole),
            rankText(m),
            m.snapshot and (m.snapshot.gsFit and tostring(m.snapshot.gsScore) or (m.snapshot.gsScore and "v4*" or "-")) or ns.GS.format(m.name),
            ns.SoftRes and ns.SoftRes.attendanceText(m.name) or "—",
            m.online and (S.hex.ok .. L["online"] .. "|r") or (S.hex.dim .. L["offline"] .. "|r"),
        },
        selected = isMe,
        noMark   = true,
        -- The whole row frame is inset by paintGroupCards (not just this band).
        -- Solid, modestly darker green gives visible group interiors without
        -- letting striped, hover or selected fills cross the card outline.
        fillColor = isMe and { 0.042, 0.180, 0.096, 0.97 }
                         or ((position or 1) % 2 == 0
                             and { 0.024, 0.083, 0.055, 0.97 }
                             or { 0.020, 0.070, 0.047, 0.97 }),
        tooltip  = memberTooltip(m, ordered),
        onClick = function(_, button, rowFrame)
            if button ~= "RightButton" then return end
            local isSelf = me ~= nil and m.name == me
            local unavailable = isSelf or not m.online
            local items = {
                {
                    label = "Zapros do party / rajdu",
                    disabled = unavailable,
                    tip = isSelf and "Nie mozesz zaprosic siebie."
                        or (not m.online and "Postac jest offline."
                        or "Zaprasza do Twojej aktualnej grupy lub rajdu (nie do samej grupy planowania)."),
                    onClick = function() raidInvite(m.name) end,
                },
                {
                    label = "Napisz szept",
                    disabled = isSelf,
                    tip = isSelf and "To Twoja postac." or "Otwiera szept do tej postaci. Niczego nie wysyla automatycznie.",
                    onClick = function() raidWhisper(m.name) end,
                },
            }
            if m.raidEventId and m.raidGroupId and ns.Raids.canManage() and ns.Store.can(me,"build") then
                items[#items+1]={label=m.raidLeader and "Usun oznaczenie Raid Leader" or "Ustaw jako Raid Leader",onClick=function()
                    local ok,why=ns.EventGroups.setLeader(ns.Raids.event(m.raidEventId),m.raidGroupId,not m.raidLeader and m.name or nil)
                    ns.print(why or (ok and "Zapisano Raid Leadera." or "Nie zapisano Raid Leadera."),not ok and ns.C.warn or nil)
                    ns.UI.refresh()
                end}
            end
            ns.UI.actionMenu(rowFrame,ns.shortName(m.name),items)
        end,
    }
end

local function headerRow(g, members, mine, canBuild, known, action)
    local title = (g.displayTitle or ns.EventGroups.displayName(g.name)) .. "  ·  " .. L["%d-man"]:format(g.size)
    if not g.visible then
        title = title .. S.hex.dim .. "  ·  " .. L["hidden"] .. "|r"
    end

    local id = g.id

    return {
        header   = true,
        -- The title spans the icon, name, level and role columns (the list
        -- runs a cell over the nil cells after it); the counts sit on the
        -- right.
        cells    = { title, nil, action and "" or nil, nil, L["Rank"], "GS", L["Att. %"], countsText(members, g.size, known) },
        selected = mine,
        noMark   = true,
        -- Explicit header fill replaces the globally-bright header band.
        fillColor = { 0.078, 0.097, 0.050, 0.98 },
        -- Left: open it in Raid Builder. Right: invite or open.
        onClick  = canBuild and not g.virtual and function(_, button, rowFrame)
            local function open()
                if ns.Builder then
                    ns.Builder.select(id)
                end
                ns.UI.showTab("builder")
            end

            if button == "RightButton" then
                ns.UI.actionMenu(rowFrame, (g.displayTitle or ns.EventGroups.displayName(g.name)), {
                    { label = L["Invite only this group"], disabled = not action, onClick = action },
                    { label = L["Open in Raid Builder"], onClick = open },
                })
            else
                open()
            end
        end or nil,
        tooltip  = headerTooltip(g, members, known, canBuild),
    }
end

-- ---------------------------------------------------------------------
-- The tab
-- ---------------------------------------------------------------------

-- Each raid group uses a single narrow, muted frame. Previously the
-- GuildAtlas-style 12px backdrop and an extra bright 2px stripe were
-- stacked on the existing list header, producing very thick yellow lines.
-- Keep real list rows and scrolling untouched; draw only a 1px outline
-- above them, and an unobtrusive dark fill underneath.
local function paintGroupCards(pane, blocks, rowCount)
    pane.groupCards = pane.groupCards or {}
    local container = pane.list.content
    local rowH = S.ROW_HEIGHT
    for i, block in ipairs(blocks) do
        local card = pane.groupCards[i]
        if not card then
            card = CreateFrame("Frame", nil, container)
            card:EnableMouse(false)
            card.fill = card:CreateTexture(nil, "BACKGROUND")
            card.fill:SetAllPoints(card)
            card.fill:SetColorTexture(0.024, 0.079, 0.055, 0.98)

            -- A separate, mouse-transparent outline stays visible even
            -- over the striped member rows. No bright double top border.
            card.outline = CreateFrame("Frame", nil, card)
            card.outline:SetAllPoints(card)
            card.outline:EnableMouse(false)
            local function line(point, thickness, rgba)
                local t = card.outline:CreateTexture(nil, "ARTWORK")
                t:SetColorTexture(rgba[1], rgba[2], rgba[3], rgba[4])
                if point == "TOP" then
                    t:SetPoint("TOPLEFT", card.outline, "TOPLEFT", 1, -1)
                    t:SetPoint("TOPRIGHT", card.outline, "TOPRIGHT", -1, -1)
                    t:SetHeight(thickness)
                elseif point == "BOTTOM" then
                    t:SetPoint("BOTTOMLEFT", card.outline, "BOTTOMLEFT", 1, 1)
                    t:SetPoint("BOTTOMRIGHT", card.outline, "BOTTOMRIGHT", -1, 1)
                    t:SetHeight(thickness)
                elseif point == "LEFT" then
                    t:SetPoint("TOPLEFT", card.outline, "TOPLEFT", 1, -1)
                    t:SetPoint("BOTTOMLEFT", card.outline, "BOTTOMLEFT", 1, 1)
                    t:SetWidth(thickness)
                else
                    t:SetPoint("TOPRIGHT", card.outline, "TOPRIGHT", -1, -1)
                    t:SetPoint("BOTTOMRIGHT", card.outline, "BOTTOMRIGHT", -1, 1)
                    t:SetWidth(thickness)
                end
            end
            line("TOP", 1, {0.72, 0.57, 0.29, 0.48})
            line("BOTTOM", 1, {0.72, 0.57, 0.29, 0.52})
            line("LEFT", 1, {0.67, 0.53, 0.27, 0.34})
            line("RIGHT", 1, {0.67, 0.53, 0.27, 0.34})
            pane.groupCards[i] = card
        end
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", container, "TOPLEFT", 2, -((block.start - 1) * rowH))
        card:SetPoint("TOPRIGHT", container, "TOPRIGHT", -2, -((block.start - 1) * rowH))
        card:SetHeight((block.finish - block.start + 1) * rowH)
        card:SetFrameLevel(container:GetFrameLevel() + 1)
        card.outline:SetFrameLevel(container:GetFrameLevel() + 4)
        if block.action then
            if not card.invite then
                card.invite = S.button(card, L["Invite"], 78, rowH-3)
                card.invite:SetPoint("TOPLEFT", card, "TOPLEFT", 293, -2)
            end
            card.invite:SetFrameLevel(container:GetFrameLevel()+6)
            card.invite:SetScript("OnClick", block.action)
            card.invite:Show()
        elseif card.invite then
            card.invite:Hide()
            card.invite:SetScript("OnClick", nil)
        end
        card:Show()
    end
    for i=#blocks + 1, #pane.groupCards do
        pane.groupCards[i]:Hide()
    end
    -- Avoid full-width row backgrounds leaking past the group border.
    -- In the old code only r.band was padded; r.zebra and r.hover still
    -- covered the entire scroll child, and header band leaked at both ends.
    -- Move the *row frames* inside each group instead, after SetRows().
    local inside = {}
    for _, block in ipairs(blocks) do
        for i = block.start, block.finish do inside[i] = true end
    end
    for i=1, math.min(rowCount or 0, #pane.list.pool) do
        local row = pane.list.pool[i]
        row:ClearAllPoints()
        if inside[i] then
            row:SetPoint("TOPLEFT", container, "TOPLEFT", 4, -((i - 1) * rowH))
            row:SetPoint("RIGHT", container, "RIGHT", -4, 0)
        else
            -- The empty space between groups remains list-wide dark.
            row:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -((i - 1) * rowH))
            row:SetPoint("RIGHT", container, "RIGHT", 0, 0)
        end
        row:SetFrameLevel(container:GetFrameLevel() + 3)
    end
end

local function showMessage(pane, text)
    pane.list.frame:Hide()
    pane.summary:Hide()
    if pane.groupCards then
        for _, card in ipairs(pane.groupCards) do card:Hide() end
    end
    pane.message:SetText(text)
    pane.message:Show()
end

local function build(pane)
    pane.summary = S.text(pane, "", true)
    pane.summary:SetPoint("TOPLEFT", pane, "TOPLEFT", 2, -2)
    pane.summary:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -2, -2)
    pane.summary:SetWordWrap(false)

    pane.list = ns.UI.newList(pane)
    pane.list.frame:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -20)
    pane.list.frame:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    pane.list:SetColumns(COLUMNS)

    -- The shared S.panel skin gives *every* list a 12px ornate gold edge.
    -- On this tab it collided with the individual team's gold 1px outline:
    -- the resulting left edge looked like a thick gold selection marker.
    -- Replace the actual backdrop, not a BACKGROUND texture hidden under it.
    pane.list.frame:SetBackdrop({ bgFile = S.FLAT })
    pane.list.frame:SetBackdropColor(0.003, 0.016, 0.013, 1.0)

    -- Centred in the pane, for when there is nothing to list.
    pane.message = S.text(pane, "", true, "GameFontHighlight")
    pane.message:SetPoint("LEFT", pane, "LEFT", 30, 20)
    pane.message:SetPoint("RIGHT", pane, "RIGHT", -30, 20)
    pane.message:SetJustifyH("CENTER")
    pane.message:Hide()
end

local function refresh(pane)
    local Store = ns.Store
    local me    = ns.me()

    if not ns.myGuild() then
        showMessage(pane, L["You're not in a guild."])

        return
    end

    local canBuild = (me and Store.can(me, "build")) and true or false
    local groups   = byName(Store.groups(canBuild))
    local raidRoleMaps, reserves, titles, events = eventRoleMaps()
    for _,g in ipairs(groups) do g.displayTitle=titles[g.id] end
    for i=#groups,1,-1 do
        local _,number=ns.EventGroups.parseName(groups[i].name)
        if number==999 or groups[i].name:match(" / Rezerwa$") then table.remove(groups,i) end
    end
    for i,r in ipairs(reserves) do groups[#groups+1]={id=-i,name=r.name,size=#r.members,visible=true,virtual=true,members=r.members} end

    -- A first install holds nothing until the guild answers: "no raid
    -- groups" would be a guess, not an answer.
    if #groups == 0 and Store.source() == "none" then
        showMessage(pane, L["Still asking the guild for its raid groups…"])

        return
    end

    if #groups == 0 then
        showMessage(pane, canBuild and L["No raid groups yet.\nCreate one in Raid Builder."]
            or L["No raid groups yet.\nAsk a raid builder to create one in Raid Builder."])

        return
    end

    pane.message:Hide()
    pane.list.frame:Show()
    pane.summary:Show()

    local myGroups = (me and Store.tagOf(me).groups) or {}
    local rows, mine, hidden, blocks = {}, {}, 0, {}
    -- Still asking the guild: what we hold may be only part of it.
    local known = Store.source() ~= "none"

    for i, g in ipairs(groups) do
        local members = g.virtual and g.members or applyRaidRoles(Store.groupMembers(g.id), raidRoleMaps[g.id])
        table.sort(members, memberOrder)
        local isMine  = myGroups[g.id] == true

        if isMine then
            mine[#mine + 1] = (g.displayTitle or ns.EventGroups.displayName(g.name))
        end
        if not g.visible then
            hidden = hidden + 1
        end

        if i > 1 then
            rows[#rows + 1] = { cells = { "" } }
        end

        local block = { start = #rows + 1 }
        if known and #members > 0 and ns.Invite.canTeam(g) then
            local team, eventId = g, events[g.id]
            block.action = function() ns.Invite.askTeam(team, eventId) end
        end
        rows[#rows + 1] = headerRow(g, members, isMine, canBuild and not g.virtual, known, block.action)

        if not known then
            rows[#rows + 1] = { cells = { "", S.hex.dim .. L[NOT_LOADED_TEXT] .. "|r" },
                fillColor = { 0.020, 0.070, 0.047, 0.97 } }
        elseif #members == 0 then
            rows[#rows + 1] = { cells = { "", S.hex.dim .. L[NOBODY_TEXT] .. "|r" },
                fillColor = { 0.020, 0.070, 0.047, 0.97 } }
        end
        for position, m in ipairs(members) do
            rows[#rows + 1] = memberRow(m, me, groups, position)
        end
        block.finish = #rows
        blocks[#blocks + 1] = block
    end

    pane.list:SetRows(rows)
    paintGroupCards(pane, blocks, #rows)

    -- The warning leads: the summary is one line, and what does not fit
    -- is cut from the end.
    local parts = {}
    if not known then
        parts[1] = ns.C.warn .. L["Still asking the guild for the raid groups"] .. "|r"
    end
    parts[#parts + 1] = #groups == 1 and L["1 raid group"] or L["%d raid groups"]:format(#groups)
    if #mine > 0 then
        parts[#parts + 1] = L["you're in %s"]:format(joinAnd(mine))
    end
    if hidden > 0 then
        parts[#parts + 1] = S.hex.dim .. L["%d hidden from members"]:format(hidden) .. "|r"
    end
    pane.summary:SetText(table.concat(parts, "  ·  "))
end

ns.UI.registerTab({
    id      = "groups",
    label   = ns.Lkey("Raid Groups"),
    short   = "Groups",
    group   = "raids",      -- 1.3.5: under Raids (it was Guild's)
    icon    = "Interface\\AddOns\\Innominate\\Assets\\RaidGroupsIcon.tga",
    order   = 2,
    build   = build,
    refresh = refresh,
})
