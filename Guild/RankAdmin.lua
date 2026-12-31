-- INNOMINATE 1.15.0 / One secure guild command per player click.
local _, ns = ...
local L = ns.L
local A = {}
ns.RankAdmin = A

local CLOCK_LIMIT = 6
local MAX_RANK_STEPS = 12

local active = nil
local dialog

local function say(message, warn)
    ns.print(message, warn and (ns.C and ns.C.warn) or (ns.C and ns.C.ok))
end

local function inCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown()
end

local short = ns.shortName

local function member(name)
    return ns.Store and ns.Store.member and ns.Store.member(name) or nil
end

local function rankOfMe()
    local me = ns.me and ns.me()
    local m = me and member(me)
    return m and tonumber(m.rankIndex), m
end

function A.nativeFlags(index)
    index = tonumber(index)
    if not index or not C_GuildInfo or type(C_GuildInfo.GuildControlGetRankFlags) ~= "function" then
        return nil
    end
    local ok, flags = pcall(C_GuildInfo.GuildControlGetRankFlags, index + 1)
    if not ok or type(flags) ~= "table" then return nil end
    return {promote = flags[5] == true, demote = flags[6] == true}
end

local function hasRight(kind)
    local rank = rankOfMe()
    if rank == nil then return false end
    if rank == 0 then return true end
    local api = kind == "promote" and "CanGuildPromote" or "CanGuildDemote"
    if type(_G[api]) == "function" then
        local ok, value = pcall(_G[api])
        if ok then return value == true end
    end
    local flags = A.nativeFlags(rank)
    if flags then return flags[kind] == true end
    return false
end

function A.canView()
    return hasRight("promote") or hasRight("demote")
end

function A.canChoose(target)
    if not A.canView() or type(target) ~= "table" or type(target.name) ~= "string" then return false end
    local meRank, me = rankOfMe()
    local targetRank = tonumber(target.rankIndex)
    if not meRank or not targetRank or targetRank == 0 then return false end
    if me and target.name == me.name then return false end
    return meRank < targetRank
end

local function validName(name)
    if type(name) ~= "string" or #name < 2 or #name > 48 then return false end
    if name:find("[/%[%]|;]") or name:find("[\r\n%z\1-\31\127]") or name:match("^%s") or name:match("%s$") then
        return false
    end
    return true
end

-- For a target at rank 9, moving to rank 8 requires ONE /gpromote.
function A.commandFor(name, oldRank, desiredRank)
    oldRank, desiredRank = tonumber(oldRank), tonumber(desiredRank)
    if not validName(name) or not oldRank or not desiredRank or oldRank == desiredRank then
        return nil, L["Invalid name or rank."]
    end
    local steps = math.abs(desiredRank - oldRank)
    if steps < 1 or steps > MAX_RANK_STEPS then return nil, L["Too many rank levels for one command."] end
    local kind = desiredRank < oldRank and "promote" or "demote"
    local line = (kind == "promote" and "/gpromote " or "/gdemote ") .. name
    return line, kind, steps
end

local function currentRank(name)
    -- Read the server's native roster first; INNOMINATE's synced copy may
    -- legitimately take a few moments to catch up with GUILD_ROSTER_UPDATE.
    if type(GetNumGuildMembers) == "function" and type(GetGuildRosterInfo) == "function" then
        local ok, count = pcall(GetNumGuildMembers)
        if ok and type(count) == "number" then
            for i = 1, math.min(count, 2000) do
                local got, n, _, index = pcall(GetGuildRosterInfo, i)
                if got and type(n) == "string" and (n == name or (ns.Store.canonical and ns.Store.canonical(n) == name)) and type(index) == "number" then
                    return index
                end
            end
        end
    end
    return nil
end

local function requestRoster()
    if type(GuildRoster) == "function" then
        pcall(GuildRoster)
    elseif C_GuildInfo and type(C_GuildInfo.GuildRoster) == "function" then
        pcall(C_GuildInfo.GuildRoster)
    end
end

local function stopTracking(message, warn)
    active = nil
    if dialog and not inCombat() then
        dialog.apply:SetAttribute("macrotext", nil)
        dialog:Hide()
    end
    if message then say(message, warn) end
end

local function ready(a)
    local me = rankOfMe()
    return a and not a.sent and not inCombat() and me and me < a.old and me < a.desired
        and hasRight(a.kind) and currentRank(a.name) == a.old
end

local function arm()
    local a = active
    if not ready(a) then
        stopTracking(L["Check the rank and rights in the guild window (J)."], true)
        return
    end
    dialog.apply:SetAttribute("macrotext", a.command)
    dialog.label:SetText(a.kind == "promote" and L["Promote 1 step"] or L["Demote 1 step"])
    dialog.desc:SetText(L["%s\nTarget: %s   |   Steps left: %d\nOne click changes the rank by one step."]:format(ns.Store.bare(a.name), a.label, math.abs(a.desired-a.old)))
    dialog:Show()
end

local function verify()
    local a = active
    if not a or not a.sent then return end
    local r = currentRank(a.name)
    if not r or r == a.old then return end
    if r ~= a.old + (a.kind == "promote" and -1 or 1) then
        stopTracking(L["Unexpected rank change. Check the guild list (J)."], true)
    elseif r == a.desired then
        stopTracking(L["Rank confirmed for %s: %s."]:format(short(a.name), a.label))
    elseif inCombat() then
        stopTracking(L["One step confirmed. Continue after combat."], true)
    else
        a.old, a.sent = r, false
        arm()
    end
end

local function startTracking()
    local a = active
    if not a or a.sent then return end
    local token = {}
    a.sent = token
    dialog:Hide()
    dialog.apply:SetAttribute("macrotext", nil)
    say(L["Checking the rank: %s."]:format(short(a.name)))
    ns.Performance.after("Timer RankAdmin confirmation", CLOCK_LIMIT, function()
        if active ~= a or a.sent ~= token then return end
        verify()
        if active == a and a.sent == token then
            stopTracking(L["No confirmation. Check the rank under J before retrying. Manual command: %s"]:format(a.command), true)
        end
    end)
    requestRoster()
    verify()
end

local function makeDialog()
    if dialog then return dialog end
    if inCombat() then return nil end
    local f = CreateFrame("Frame", "InnominateRankSecureConfirm", UIParent, "BackdropTemplate,SecureHandlerStateTemplate")
    f:SetSize(480, 192)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 13,
        insets = {left=5, right=5, top=5, bottom=5}})
    f:SetBackdropColor(0.014, 0.055, 0.039, 0.98)
    f:SetBackdropBorderColor(0.77, 0.57, 0.22, 0.96)
    f:EnableMouse(true)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", f, "TOP", 0, -16)
    title:SetText(L["INNOMINATE - RANK CHANGE"])
    f.title = title

    local desc = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -49)
    desc:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -49)
    desc:SetHeight(60)
    desc:SetJustifyH("CENTER")
    desc:SetJustifyV("MIDDLE")
    f.desc = desc

    local apply = CreateFrame("Button", nil, f, "SecureActionButtonTemplate,BackdropTemplate")
    apply:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    apply:SetAttribute("type", "macro")
    apply:SetAttribute("useOnKeyDown", false)
    f:SetAttribute("_onstate-combat", [[
        if newstate == "locked" then self:Hide() end
    ]])
    RegisterStateDriver(f, "combat", "[combat] locked; free")
    apply:SetSize(196, 29)
    apply:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 24, 20)
    apply:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Tooltips\\UI-Tooltip-Border", edgeSize=10})
    apply:SetBackdropColor(0.045, 0.19, 0.115, 0.98)
    apply:SetBackdropBorderColor(0.76, 0.63, 0.26, 0.94)
    local label = apply:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("CENTER")
    f.label = label
    apply:SetScript("PreClick", function(self)
        if inCombat() or not active then return end
        if not ready(active) or self:GetAttribute("macrotext") ~= active.command then
            stopTracking(L["The rank or rights changed. Open the menu again."], true)
        end
    end)
    apply:SetScript("PostClick", function(_, button, down)
        if button == "LeftButton" and not down and not inCombat() then startTracking() end
    end)

    local cancel = CreateFrame("Button", nil, f, "BackdropTemplate")
    cancel:SetSize(130, 29)
    cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -24, 20)
    cancel:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",
        edgeFile="Interface\\Tooltips\\UI-Tooltip-Border", edgeSize=10,
        insets={left=3,right=3,top=3,bottom=3}})
    cancel:SetBackdropColor(0.08, 0.07, 0.045, 0.98)
    cancel:SetBackdropBorderColor(0.45, 0.39, 0.22, 0.85)
    local cancelLabel = cancel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    cancelLabel:SetPoint("CENTER")
    cancelLabel:SetText(L["Cancel"])
    cancel:SetScript("OnClick", function()
        if not inCombat() then stopTracking() end
    end)

    f.apply = apply
    f.cancel = cancel
    f:Hide()
    dialog = f
    return f
end

function A.prepare(name, desiredRank, desiredName)
    if active and active.sent then
        say(L["Wait for the previous rank change to be confirmed."], true)
        return
    end
    if inCombat() then
        say(L["Rank changes are available out of combat."], true)
        return
    end
    local current = member(name)
    if not A.canChoose(current) then
        say(L["You have no rights to change this character's rank."], true)
        return
    end
    local meRank = rankOfMe()
    local oldRank = tonumber(current.rankIndex)
    desiredRank = tonumber(desiredRank)
    if not desiredRank or desiredRank <= meRank or desiredRank == oldRank then
        say(L["Invalid target rank."], true)
        return
    end
    local command, kind = A.commandFor(ns.Store.bare(current.name), oldRank, desiredRank)
    if not command then
        say(L["Cannot prepare the command: %s"]:format(tostring(kind)), true)
        return
    end
    if not hasRight(kind) then
        say(L["Your guild rank has no right to do this."], true)
        return
    end
    local f = makeDialog()
    if not f then
        say(L["Cannot create the button during combat."], true)
        return
    end
    active = {name=current.name, old=oldRank, desired=desiredRank,
        label=desiredName or tostring(desiredRank), command=command, kind=kind}
    arm()
end

function A.choose(anchor, target)
    if not A.canChoose(target) then return end
    local meRank = rankOfMe()
    local title = L["Guild rank: %s"]:format(short(target.name))
    local options = {}
    for _, rank in ipairs(ns.Store.ranks() or {}) do
        local index = tonumber(rank.index)
        if index and index > meRank and index > 0 then
            local desired = rank.name or L["Rank %d"]:format(index)
            local command, kind = A.commandFor(target.name, target.rankIndex, index)
            options[#options + 1] = {
                label = (index == target.rankIndex and "* " or "  ") .. desired,
                disabled = index == target.rankIndex or not command or not hasRight(kind) or inCombat(),
                tip = L["Change the rank from INNOMINATE. Confirm each step separately."],
                onClick = function() A.prepare(target.name, index, desired) end,
            }
        end
    end
    if #options == 0 then options[1] = {label = L["No ranks available"], disabled = true} end
    ns.UI.actionMenu(anchor, title, options)
end

-- This button intentionally stays separate. Rank permissions are assigned
-- through the game's server-controlled guild settings, not the addon DB.
-- Keep the original Guild & Communities shortcut used from Zarzad gildii,
-- while choosing a rank from Lista czlonkow no longer opens it.
function A.openGuild()
    if type(GuildFrame_LoadUI) == "function" then pcall(GuildFrame_LoadUI) end
    if GuildFrame and type(ShowUIPanel) == "function" then
        local ok = pcall(ShowUIPanel, GuildFrame)
        if ok then return end
    end
    if type(ToggleGuildFrame) == "function" then
        local ok = pcall(ToggleGuildFrame)
        if ok then return end
    end
    if type(ToggleFriendsFrame) == "function" then
        local ok = pcall(ToggleFriendsFrame, 3)
        if ok then return end
    end
    say(L["Open the original guild window with J to give ranks their rights."], true)
end

local events = CreateFrame("Frame")
events:RegisterEvent("GUILD_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "GUILD_ROSTER_UPDATE" then
        if active and active.sent then verify() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if active and not active.sent then
            active = nil
            say(L["Rank change cancelled for combat."], true)
        end
    elseif dialog and not active then
        stopTracking()
    end
end)
