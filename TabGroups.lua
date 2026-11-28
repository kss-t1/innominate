--[[---------------------------------------------------------------------
  TabGroups — the Raid Groups tab: each raid team and who is on it.

  Drawn from what is saved, never from anyone's draft: the teams and
  their members come from the guild's shared copy (Config), so every
  member sees the same teams, and a builder's half-finished work in Raid
  Builder shows up here only once it is saved.

  Hidden teams are a builder's work in progress. Only those who can build
  see them, marked "hidden"; everyone else sees the visible ones only.
  A builder can click a team's header to open it in Raid Builder.

  A first install holds nothing until the guild has answered its first
  compare. Until then each team says its members haven't loaded rather
  than "nobody", and shows "?" where the count would be: an
  empty-looking team that is really full is wrong.

  2.0: every list of raid teams goes by name, A to Z (the owner's rule),
  the number breaking a tie: the teams here, and the teams in a member's
  tooltip. Store.groups already sorts so; the tab sorts again, so its
  order never rests on that. A member's tooltip says whose alt they are,
  or lists their alts, from the guild's two-sided alt links (Alts.lua).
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
    { width = 164 },
    { width = 32, justify = "CENTER" },
    { width = 62 },
    { width = 54, justify = "CENTER" }, -- INNOMINATE GS
    { width = 67, justify = "CENTER" }, -- Frekwencja (90 dni)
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

--- "A", "A and B", "A, B and C".
local function joinAnd(list)
    if #list <= 1 then
        return list[1] or ""
    end

    return L["%s and %s"]:format(table.concat(list, ", ", 1, #list - 1), list[#list])
end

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

--- { T, H, D, none } counts for a team's members.
local function roleCounts(members)
    local n = { T = 0, H = 0, D = 0, none = 0 }
    for _, m in ipairs(members) do
        local role = m.tag and m.tag.role
        if role == "T" or role == "H" or role == "D" then
            n[role] = n[role] + 1
        else
            n.none = n.none + 1
        end
    end

    return n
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
        tip:AddLine(ns.EventGroups.displayName(g.name), S.colour.gold[1], S.colour.gold[2], S.colour.gold[3])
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
        tip:AddLine(L["Role: %s"]:format(S.roleText(tag.role)), 1, 1, 1)
        if ns.GS and ns.GS.tooltip then ns.GS.tooltip(tip, m.name) end
        tip:AddLine("Frekwencja (90 dni, zatwierdzone rajdy): " ..
            (ns.SoftRes and ns.SoftRes.attendanceText(m.name) or "—"), 0.72, 0.87, 0.68)
        altLines(tip, m.name)

        -- Only the teams this viewer may see: a member's hidden teams stay
        -- hidden in their tooltip too. A to Z, as every list of teams.
        local teams = {}
        for _, g in ipairs(ordered) do
            if groups[g.id] then
                teams[#teams + 1] = ns.EventGroups.displayName(g.name)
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
    local target = ns.addressName and ns.addressName(name) or name
    local fn = C_PartyInfo and C_PartyInfo.InviteUnit or InviteUnit
    if type(fn) ~= "function" then
        ns.print("Ten klient WoW nie udostepnia funkcji zapraszania do party/rajdu.", ns.C.warn)
        return
    end
    local ok, err = pcall(fn, target)
    if ok then
        ns.print("Proba zaproszenia " .. (ns.shortName and ns.shortName(name) or name)
            .. " do obecnej grupy/rajdu. Gracz musi zaakceptowac zaproszenie.")
    else
        ns.print("Nie udalo sie zaprosic " .. target .. ": " .. tostring(err), ns.C.warn)
    end
end

-- Open a whisper to the selected guildmate without sending any text.
-- ns.addressName preserves WoW Forever's two-part character names.
local function raidWhisper(name)
    local target = ns.addressName and ns.addressName(name) or name
    if type(ChatFrame_SendTell) == "function" then
        ChatFrame_SendTell(target)
    elseif type(ChatFrame_OpenChat) == "function" then
        ChatFrame_OpenChat("/w " .. target .. " ")
    else
        ns.print("Klient WoW nie udostepnia funkcji otwierania szeptu.", ns.C.warn)
    end
end

local function memberRow(m, me, ordered, position)
    local isMe = m.name == me
    local role = m.tag and m.tag.role
    local name = ns.UI.classColoured(m.name, m.class)
    if isMe then
        name = name .. S.hex.dim .. " " .. L["(you)"] .. "|r"
    end

    return {
        cells = {
            S.roleIcon(role),
            name,
            levelText(m.level),
            S.roleText(role),
            ns.GS and ns.GS.format(m.name) or "-",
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
            ns.UI.actionMenu(rowFrame, ns.shortName and ns.shortName(m.name) or m.name, {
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
            })
        end,
    }
end

local function headerRow(g, members, mine, canBuild, known)
    local title = ns.EventGroups.displayName(g.name) .. "  ·  " .. L["%d-man"]:format(g.size)
    if not g.visible then
        title = title .. S.hex.dim .. "  ·  " .. L["hidden"] .. "|r"
    end

    local id = g.id

    return {
        header   = true,
        -- The title spans the icon, name, level and role columns (the list
        -- runs a cell over the nil cells after it); the counts sit on the
        -- right.
        cells    = { title, nil, nil, nil, "GS", "Frek. %", countsText(members, g.size, known) },
        selected = mine,
        noMark   = true,
        -- Explicit header fill replaces the globally-bright header band.
        fillColor = { 0.078, 0.097, 0.050, 0.98 },
        -- Left: open it in Raid Builder. Right: invite or open.
        onClick  = canBuild and function(_, button, rowFrame)
            local function open()
                if ns.Builder then
                    ns.Builder.select(id)
                end
                ns.UI.showTab("builder")
            end

            if button == "RightButton" then
                local n = #ns.Invite.candidates(id)
                ns.UI.actionMenu(rowFrame, ns.EventGroups.displayName(g.name), {
                    { label = L["Invite online (%d)"]:format(n), disabled = n == 0,
                      tip = n == 0 and L["Nobody on this team is online, or they're with you already."] or
                        L["Invites them and says so in guild chat."],
                      onClick = function()
                          local ok, why = ns.Invite.group(id)
                          ns.print(why, not ok and ns.C.warn or nil)
                      end },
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
        local members = Store.groupMembers(g.id)
        local isMine  = myGroups[g.id] == true

        if isMine then
            mine[#mine + 1] = ns.EventGroups.displayName(g.name)
        end
        if not g.visible then
            hidden = hidden + 1
        end

        if i > 1 then
            rows[#rows + 1] = { cells = { "" } }
        end

        local block = { start = #rows + 1 }
        rows[#rows + 1] = headerRow(g, members, isMine, canBuild, known)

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
