-- INNOMINATE / Guild rank administration, secure click route for WoW Forever.
-- The actual rank lives on Blizzard's guild server. This module does not
-- modify or forge guild roster records or bypass guild permissions.
-- WoW Forever protects C_GuildInfo.Promote/Demote from insecure Lua. Instead,
-- a real click on a SecureActionButtonTemplate executes Blizzard's native
-- /gpromote or /gdemote guild command, as in the supported GuildAtlas route.
-- A separate confirmation click avoids trying to execute secure actions from
-- an ordinary actionMenu callback. No Communities UI needs to be opened.
local _, ns = ...
local A = {}
ns.RankAdmin = A

local CLOCK_LIMIT = 12
local MAX_RANK_STEPS = 12
local MAX_MACRO = 255
local active = nil
local dialog, watcher
local blockedDuringAttempt = false

local function say(message, warn)
    ns.print(message, warn and (ns.C and ns.C.warn) or (ns.C and ns.C.ok))
end

local function inCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown()
end

local function short(name)
    return ns.shortName and ns.shortName(name) or name
end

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
    if name:find("[\r\n%z\1-\31\127]") or name:match("^%s") or name:match("%s$") then
        return false
    end
    return true
end

-- For a target at rank 9, moving to rank 8 requires ONE /gpromote.
-- Multiple steps are sent only on a deliberately confirmed user click.
function A.commandFor(name, oldRank, desiredRank)
    oldRank, desiredRank = tonumber(oldRank), tonumber(desiredRank)
    if not validName(name) or not oldRank or not desiredRank or oldRank == desiredRank then
        return nil, "Nieprawidlowa nazwa lub ranga."
    end
    local steps = math.abs(desiredRank - oldRank)
    if steps < 1 or steps > MAX_RANK_STEPS then return nil, "Zbyt wiele poziomow rangi na jedno polecenie." end
    local kind = desiredRank < oldRank and "promote" or "demote"
    local line = (kind == "promote" and "/gpromote " or "/gdemote ") .. name
    local lines = {}
    for i = 1, steps do lines[i] = line end
    local command = table.concat(lines, "\n")
    if #command > MAX_MACRO then return nil, "Za dluga komenda. Zmien range etapami." end
    return command, kind, steps
end

local function currentRank(name)
    -- Read the server's native roster first; INNOMINATE's synced copy may
    -- legitimately take a few moments to catch up with GUILD_ROSTER_UPDATE.
    if type(GetNumGuildMembers) == "function" and type(GetGuildRosterInfo) == "function" then
        local ok, count = pcall(GetNumGuildMembers)
        if ok and type(count) == "number" then
            for i = 1, math.min(count, 2000) do
                local got, n, _, index = pcall(GetGuildRosterInfo, i)
                if got and type(n) == "string" and n == name and type(index) == "number" then
                    return index
                end
            end
        end
    end
    local m = member(name)
    return m and tonumber(m.rankIndex) or nil
end

local function requestRoster()
    if type(GuildRoster) == "function" then
        pcall(GuildRoster)
    elseif C_GuildInfo and type(C_GuildInfo.GuildRoster) == "function" then
        pcall(C_GuildInfo.GuildRoster)
    end
end

local function stopTracking(message, warn)
    if watcher then watcher:SetScript("OnUpdate", nil) end
    active = nil
    if message then say(message, warn) end
end

-- Called only outside combat.  Unlike v1.5.24, prepare the command
-- *before* a protected click: setting macrotext in PreClick proved unreliable
-- with the Forever client's secure execution order.
local function armSecure(command)
    if not dialog or not dialog.apply or inCombat() then return false end
    local button = dialog.apply
    local ok = pcall(function()
        button:SetAttribute("type", "macro")
        button:SetAttribute("macrotext", command)
    end)
    return ok
end

local function verify()
    if not active or not active.sent then return end
    local r = currentRank(active.name)
    if r == active.desired then
        stopTracking("Ranga gildyjna " .. short(active.name) .. " zostala potwierdzona: " .. active.label .. ".")
        return
    end
    local direction = active.desired < active.old and -1 or 1
    if type(r) == "number" and (r - active.old) * direction > 0 then
        -- A real change occurred, but the target is several steps away.
        -- A new hardware click is needed for every further rank level.
        if watcher then watcher:SetScript("OnUpdate", nil) end
        active.old = r
        active.sent = false
        active.command = (active.kind == "promote" and "/gpromote " or "/gdemote ")
            .. (ns.addressName and ns.addressName(active.name) or active.name)
        if not armSecure(active.command) then
            stopTracking("Awans czesciowo potwierdzony; nie mozna przygotowac kolejnego kroku. Otworz menu ponownie.", true)
            return
        end
        if dialog then
            dialog.desc:SetText(short(active.name) .. "\nPozostalo "
                .. math.abs(active.desired - r) .. " stopien/stopnie do rangi " .. active.label
                .. ".\nKliknij ponownie, aby wykonac kolejny krok.")
            dialog:Show()
        end
        say("Zmiana jednego stopnia zostala potwierdzona. Kliknij ponownie, aby kontynuowac.")
    end
end

local function startTracking()
    if not active or active.sent then return end
    active.sent = true
    active.started = GetTime()
    active.elapsed = 0
    active.lastRequest = 0
    blockedDuringAttempt = false
    if dialog then dialog:Hide() end
    say("Podjeto probe wykonania komendy dla " .. short(active.name)
        .. ". Czekam na potwierdzenie serwera (samo klikniecie nie oznacza awansu).")
    requestRoster()
    watcher = watcher or CreateFrame("Frame")
    watcher:SetScript("OnUpdate", ns.Performance.script("OnUpdate RankAdmin", function(_, elapsed)
        if not active or not active.sent then
            watcher:SetScript("OnUpdate", nil)
            return
        end
        active.elapsed = (active.elapsed or 0) + (elapsed or 0)
        if active.elapsed >= 0.4 then
            active.elapsed = 0
            verify()
        end
        if active and active.sent and GetTime() - active.started > CLOCK_LIMIT then
            local cmd = active.command
            stopTracking("Serwer nie potwierdzil zmiany rangi. "
                .. (blockedDuringAttempt and "Klient zglosil blokade akcji addonu. " or "")
                .. "Sprobuj wpisac recznie na czacie: " .. cmd
                .. ". Jesli reczne polecenie dziala, blokowany jest sposob wykonania przez addon.", true)
        elseif active and active.sent and GetTime() - active.started > active.lastRequest + 2 then
            active.lastRequest = GetTime() - active.started
            requestRoster()
        end
    end))
end

local function makeDialog()
    if dialog then return dialog end
    if inCombat() then return nil end
    local f = CreateFrame("Frame", "InnominateRankSecureConfirm", UIParent, "BackdropTemplate")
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
    title:SetText("INNOMINATE - ZMIANA RANGI")
    f.title = title

    local desc = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -49)
    desc:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -49)
    desc:SetHeight(60)
    desc:SetJustifyH("CENTER")
    desc:SetJustifyV("MIDDLE")
    f.desc = desc

    -- The secure action is armed by A.prepare(), while not in combat.
    -- Only a physical click executes the already prepared /gpromote or
    -- /gdemote. It is NOT a direct protected Lua call.
    local apply = CreateFrame("Button", nil, f, "SecureActionButtonTemplate,BackdropTemplate")
    apply:SetSize(196, 29)
    apply:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 24, 20)
    apply:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",
        edgeFile="Interface\\Tooltips\\UI-Tooltip-Border", edgeSize=10,
        insets={left=3,right=3,top=3,bottom=3}})
    apply:SetBackdropColor(0.045, 0.19, 0.115, 0.98)
    apply:SetBackdropBorderColor(0.76, 0.63, 0.26, 0.94)
    local label = apply:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("CENTER")
    label:SetText("Zatwierdz zmiane rangi")
    apply:RegisterForClicks("AnyDown", "AnyUp")
    apply:SetAttribute("type", "macro")
    apply:SetAttribute("macrotext", "")
    -- There is intentionally NO PreClick SetAttribute; v1.5.24 prepared
    -- the command too late on some clients and produced false confirmations.
    apply:SetScript("PostClick", function(self, _, down)
        if down then return end
        if not active then return end
        if not inCombat() then pcall(self.SetAttribute, self, "macrotext", "") end
        if inCombat() then
            say("Nie mozna zmieniac rang podczas walki.", true)
            return
        end
        startTracking()
        verify()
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
    cancelLabel:SetText("Anuluj")
    cancel:SetScript("OnClick", function()
        if active and not active.sent then active = nil end
        if not inCombat() then pcall(apply.SetAttribute, apply, "macrotext", "") end
        f:Hide()
    end)

    f.apply = apply
    f.cancel = cancel
    f:Hide()
    dialog = f
    return f
end

function A.prepare(name, desiredRank, desiredName)
    if active and active.sent then
        say("Poczekaj na potwierdzenie poprzedniej zmiany rangi.", true)
        return
    end
    if inCombat() then
        say("Zmiana rangi jest dostepna poza walka.", true)
        return
    end
    local current = member(name)
    if not A.canChoose(current) then
        say("Nie masz praw do zmiany rangi tej postaci.", true)
        return
    end
    local meRank = rankOfMe()
    local oldRank = tonumber(current.rankIndex)
    desiredRank = tonumber(desiredRank)
    if not desiredRank or desiredRank <= meRank or desiredRank == oldRank then
        say("Nieprawidlowa docelowa ranga.", true)
        return
    end
    local command, kind, steps = A.commandFor(current.name, oldRank, desiredRank)
    if not command then
        say("Nie moge przygotowac polecenia: " .. tostring(kind), true)
        return
    end
    if not hasRight(kind) then
        say("Twoja ranga gildyjna nie ma prawa do tej operacji.", true)
        return
    end
    local f = makeDialog()
    if not f then
        say("Nie mozna utworzyc przycisku podczas walki.", true)
        return
    end
    -- Send ONE rank step per genuine click; the client may ignore later
    -- lines in a multi-line guild macro. After roster confirmation the
    -- next step is offered as a fresh click.
    local oneStep = (kind == "promote" and "/gpromote " or "/gdemote ")
        .. (ns.addressName and ns.addressName(current.name) or current.name)
    active = {name=current.name, old=oldRank, desired=desiredRank, label=desiredName,
        command=oneStep, kind=kind, steps=steps}
    if not armSecure(oneStep) then
        active = nil
        say("Nie mozna uzbroic bezpiecznego przycisku gildii. Sprobuj recznego /gpromote lub /gdemote.", true)
        return
    end
    f.desc:SetText(short(current.name) .. "\n" .. (current.rankName or "Ranga " .. oldRank)
        .. "  >  " .. desiredName .. "  (" .. steps .. " stopien/stopnie)\n"
        .. "Kliknij, aby sprobowac wykonac 1 stopien. Serwer musi potwierdzic zmiane.")
    f:Show()
end

function A.choose(anchor, target)
    if not A.canChoose(target) then return end
    local meRank = rankOfMe()
    local title = "Ranga gildii: " .. short(target.name)
    local options = {}
    for _, rank in ipairs(ns.Store.ranks() or {}) do
        local index = tonumber(rank.index)
        if index and index > meRank and index > 0 then
            local desired = rank.name or ("Ranga "..index)
            local command, kind = A.commandFor(target.name, target.rankIndex, index)
            options[#options + 1] = {
                label = (index == target.rankIndex and "* " or "  ") .. desired,
                disabled = index == target.rankIndex or not command or not hasRight(kind) or inCombat(),
                tip = "Zmien range z INNOMINATE. Wymaga osobnego klikniecia zatwierdzajacego.",
                onClick = function() A.prepare(target.name, index, desired) end,
            }
        end
    end
    if #options == 0 then options[1] = {label = "Brak dostepnych rang", disabled = true} end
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
    say("Otworz oryginalne okno gildii klawiszem J, by nadac uprawnienia rangom.", true)
end

local events = CreateFrame("Frame")
events:RegisterEvent("GUILD_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("ADDON_ACTION_BLOCKED")
events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
events:SetScript("OnEvent", function(_, event, culprit, protectedCall)
    if event == "GUILD_ROSTER_UPDATE" then
        verify()
    elseif (event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN")
        and active and active.sent then
        local c = tostring(culprit or "")
        local api = tostring(protectedCall or "")
        if c:find("Innominate") or c:find("INNOMINATE")
            or api:find("Guild") or api:find("macro") then
            blockedDuringAttempt = true
        end
    elseif event == "PLAYER_REGEN_DISABLED" and dialog and dialog:IsShown() then
        if active and not active.sent then active = nil end
        dialog:Hide()
        say("Okno zmian rang zamkniete na czas walki.", true)
    end
end)
