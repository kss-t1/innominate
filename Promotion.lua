-- INNOMINATE 1.6.4: rank promotion banner; includes changes made while offline.
-- The last CONFIRMED rank is kept account-wide in SavedVariables, indexed by
-- guild and character GUID. The server roster is read afresh on each login
-- before a comparison is made. Once displayed, a promotion is acknowledged
-- immediately so a reload/login at the same rank never repeats it.
local _, ns = ...
local frame, hideTimer
local ICON = "Interface\\AddOns\\Innominate\\Assets\\PromotionPopup.tga"
local lastKey = nil

local function close()
    if hideTimer and hideTimer.Cancel then hideTimer:Cancel() end
    hideTimer = nil
    if frame then frame:Hide() end
end

local function popup(rank)
    if not frame then
        frame = CreateFrame("Frame", "INNOMINATE_PromotionPopup", UIParent)
        frame:SetSize(600, 450)
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        frame:SetFrameStrata("FULLSCREEN_DIALOG")
        frame:SetClampedToScreen(true)

        local art = frame:CreateTexture(nil, "ARTWORK")
        art:SetAllPoints()
        art:SetTexture(ICON)
        frame.background = art

        -- The art now has an EMPTY green-and-gold plaque. This title is
        -- actual UI text, so it can show any rank, not "Nowa ranga".
        local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
        label:SetPoint("TOP", frame, "TOP", 0, -297)
        label:SetWidth(415)
        label:SetHeight(44)
        label:SetJustifyH("CENTER")
        label:SetJustifyV("MIDDLE")
        label:SetTextColor(1, 0.84, 0.46, 1)
        label:SetShadowOffset(2, -2)
        label:SetShadowColor(0, 0, 0, 1)
        if label.GetFont and label.SetFont then
            local font = label:GetFont()
            if font then pcall(label.SetFont, label, font, 33, "OUTLINE") end
        end
        frame.rank = label

        local x = CreateFrame("Button", nil, frame)
        x:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -16, -22)
        x:SetSize(36, 34)
        x:SetScript("OnClick", close)
        x:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    end

    frame.rank:SetText(rank)
    frame:Show()
    if hideTimer and hideTimer.Cancel then hideTimer:Cancel() end
    -- Advancement art stays visible until the player closes it.
    if PlaySound then pcall(PlaySound, 888, "Master") end
end

local function currentRank()
    if not (ns.db and ns.guildKey and ns.myGUID and ns.Store) then return nil end
    local guild, guid = ns.guildKey(), ns.myGUID()
    if not guild or not guid then return nil end
    -- A remembered/cached guild member is not enough on the first login:
    -- wait for this session's fresh guild roster row (by player GUID).
    if ns.Store.selfRead and not ns.Store.selfRead() then return nil end
    local member
    if ns.Store.memberByGUID then member = ns.Store.memberByGUID(guid) end
    if not member and ns.Store.member then member = ns.Store.member(ns.me()) end
    if not member or type(member.rankName) ~= "string" or member.rankName == "" then return nil end
    local index = tonumber(member.rankIndex)
    if not index then return nil end
    return guild .. "|" .. guid, { index = index, name = member.rankName }
end

local function check()
    local key, current = currentRank()
    if not key then return end
    ns.db.promotionSeen = type(ns.db.promotionSeen) == "table" and ns.db.promotionSeen or {}
    local saved = ns.db.promotionSeen
    local prev = saved[key]

    if type(prev) ~= "table" or type(prev.name) ~= "string" then
        -- First install/first observation: no reliable previous rank to
        -- compare, so do not invent an offline promotion.
        saved[key] = current
        lastKey = key
        return
    end
    local oldIndex = tonumber(prev.index)
    local nameChanged = prev.name ~= current.name
    local indexChanged = oldIndex ~= current.index
    if not nameChanged and not indexChanged then return end

    -- A smaller WoW guild rank index is an upward promotion. The saved
    -- value belongs to the PREVIOUS session too, so this also detects
    -- promotions made while the character was offline.
    local promoted = oldIndex and current.index < oldIndex
    saved[key] = current
    lastKey = key
    if promoted then popup(current.name) end
end

-- Record the final rank before logging out. This ensures the next login
-- has a durable baseline even if the player spent too little time online
-- for the periodic comparison to run.
local function rememberLogout()
    local key, current = currentRank()
    if not key then return end
    ns.db.promotionSeen = type(ns.db.promotionSeen) == "table" and ns.db.promotionSeen or {}
    local old = ns.db.promotionSeen[key]
    -- If an unacknowledged promotion happened just before logout, the
    -- previous rank must survive for the next login popup.
    if type(old) == "table" and tonumber(old.index) and current.index < tonumber(old.index) then
        return
    end
    ns.db.promotionSeen[key] = current
end

ns.onReady(function()
    lastKey = nil
    -- Store.onReady runs first; its fresh roster may still arrive later.
    ns.Performance.after("Timer Promotion:124", 2, check)
    if C_Timer.NewTicker then ns.Performance.ticker("Timer Promotion:125", 10, check) end
end)
ns.on("GUILD_ROSTER_UPDATE", function() ns.Performance.after("Timer Promotion:127", 1, check) end)
ns.on("PLAYER_GUILD_UPDATE", function() ns.Performance.after("Timer Promotion:128", 1, check) end)
ns.on("PLAYER_ENTERING_WORLD", function() ns.Performance.after("Timer Promotion:129", 3, check) end)
ns.on("PLAYER_LOGOUT", rememberLogout)
if ns.onChange then ns.onChange(check) end
