-- INNOMINATE Guild Statistics. Independent of GuildAtlas and its saved data.
-- Uses the already collected INNOMINATE guild roster, not another addon's code.
local _, ns = ...
local S, UI = ns.Skin, ns.UI
local Stats = {}
ns.StatisticsTab = Stats

local CLASS_ORDER = {"WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID"}
local CLASS_NAMES = {WARRIOR="Warrior", PALADIN="Paladin", HUNTER="Hunter", ROGUE="Rogue", PRIEST="Priest", SHAMAN="Shaman", MAGE="Mage", WARLOCK="Warlock", DRUID="Druid"}
local CLASS_SHORT = {WARRIOR="WAR", PALADIN="PAL", HUNTER="HUN", ROGUE="ROG", PRIEST="PRI", SHAMAN="SHA", MAGE="MAG", WARLOCK="WLO", DRUID="DRU"}
local CLASS_RGB = {WARRIOR={0.76,0.61,0.43}, PALADIN={0.96,0.55,0.73}, HUNTER={0.67,0.83,0.45}, ROGUE={1,0.96,0.41}, PRIEST={0.88,0.88,0.88}, SHAMAN={0.04,0.44,0.88}, MAGE={0.27,0.78,0.91}, WARLOCK={0.58,0.51,0.80}, DRUID={1,0.49,0.04}}
local LEVEL_NAMES = {"1-9", "10-19", "20-29", "30-39", "40-49", "50-59", "60+"}
local ACTIVITY_NAMES = {"Dzis", "-1 dzien", "-2 dni", "-3 dni", "-4 dni", "-5 dni", "-6 dni"}
local ACTIVITY_COLORS = {{0.20,0.75,0.35}, {0.35,0.68,0.34}, {0.44,0.65,0.33}, {0.52,0.62,0.31}, {0.61,0.60,0.29}, {0.68,0.57,0.28}, {0.72,0.52,0.25}}
local RANK_COLORS = {{0.85,0.68,0.25},{0.74,0.69,0.55},{0.56,0.68,0.42},{0.34,0.66,0.52},{0.47,0.56,0.75}}
local CACHE_SECONDS = 18
local snapshot, lastSnapshot, cachedRosterRevision, cachedActivityRevision, cachedDay, cachedGuild

local function addText(parent, template, size, r, g, b)
    local t = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    t:SetTextColor(r or 0.88, g or 0.80, b or 0.64)
    t:SetJustifyH("LEFT")
    t:SetWordWrap(false)
    return t
end

local function fill(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetColorTexture(r, g, b, a or 1)
    return t
end

local ACTIVITY_MODES = {
    {key="characters", label="Postacie", detail="Aktywne postacie"},
    {key="players", label="Gracze", detail="Gracze (main + alty)"},
    {key="alts", label="Alty", detail="Zaobserwowane alty z potwierdzonym powiazaniem"},
    {key="peak", label="Rekord online", detail="Rekord jednoczesnie online"},
}
local function activitySeries(members, checkpoint)
    local days = ns.Activity.daily(members,nil,checkpoint)
    local out = {}
    for _, mode in ipairs(ACTIVITY_MODES) do
        local series = {}
        for i,label in ipairs(ACTIVITY_NAMES) do
            local day=days[i]
            local v=day[mode.key]
            series[i]={name=label,short=label,count=v or 0,
                unknown=(mode.key=="peak" and v==nil) or (mode.key~="peak" and not day.known),
                estimated=mode.key~="peak" and day.approx, detail=mode.detail,rgb=ACTIVITY_COLORS[i]}
        end
        out[mode.key]=series
    end
    return out
end

local function compute(checkpoint)
    local now = GetTime()
    local rosterRevision = ns.Store.rosterRevision()
    local activityRevision = ns.Activity.revision
    local day = math.floor(ns.now() / 86400)
    local guild = ns.guildKey()
    -- Check cache *before* Store.members(), which copies the guild member
    -- array. A visible window can refresh more often than these data change.
    if snapshot and lastSnapshot and now - lastSnapshot < CACHE_SECONDS
        and cachedRosterRevision == rosterRevision
        and cachedActivityRevision == activityRevision and cachedDay == day and cachedGuild == guild then
        return snapshot
    end
    local members = ns.Store.members()
    local c, levels, ranks = {}, {0,0,0,0,0,0,0}, {}
    local total, online, sumLevel, validLevels = #members, 0, 0, 0

    for _, member in ipairs(members) do
        if checkpoint then checkpoint() end
        local level = tonumber(member.level)
        if level and level > 0 then
            sumLevel, validLevels = sumLevel + level, validLevels + 1
            local ix = level >= 60 and 7 or math.max(1, math.floor(level / 10) + 1)
            levels[ix] = levels[ix] + 1
        end
        local class = type(member.class) == "string" and member.class:upper() or nil
        if class and class ~= "" then c[class] = (c[class] or 0) + 1 end
        local rank = tonumber(member.rankIndex)
        if rank then
            local item = ranks[rank] or {index=rank, name=tostring(member.rankName or ("Ranga "..rank)), count=0}
            item.count = item.count + 1
            ranks[rank] = item
        end
        if member.online then online = online + 1 end
    end

    local classes = {}
    for _, key in ipairs(CLASS_ORDER) do
        classes[#classes + 1] = {name=CLASS_NAMES[key], short=CLASS_SHORT[key], key=key, count=c[key] or 0, rgb=CLASS_RGB[key]}
        c[key] = nil
    end
    for key, count in pairs(c) do
        classes[#classes + 1] = {name=key, short=key:sub(1,3), count=count, rgb={0.55,0.64,0.51}}
    end
    local levelItems, activityItems, rankItems = {}, activitySeries(members, checkpoint), {}
    for ix, label in ipairs(LEVEL_NAMES) do
        levelItems[ix] = {name=label, short=label, count=levels[ix], rgb={0.83,0.62,0.22}}
    end
    for _, item in pairs(ranks) do rankItems[#rankItems + 1] = item end
    table.sort(rankItems, function(a,b) return a.index < b.index end)
    for ix,item in ipairs(rankItems) do
        item.short = (#item.name > 6 and item.name:sub(1,5).."." or item.name)
        item.rgb = RANK_COLORS[math.min(ix, #RANK_COLORS)]
    end
    snapshot = {total=total, online=online, avg=validLevels>0 and (sumLevel/validLevels) or nil,
                validLevels=validLevels, classes=classes, levels=levelItems, activity=activityItems, ranks=rankItems}
    lastSnapshot, cachedRosterRevision, cachedActivityRevision, cachedDay, cachedGuild = now, rosterRevision, activityRevision, day, guild
    return snapshot
end

-- Reusable data source for tests and future guild reports.
Stats.snapshot = compute

local function newCard(pane, title)
    local frame = CreateFrame("Frame", nil, pane, "BackdropTemplate")
    -- GuildAtlas-inspired dark inset, using the WoW client's own backdrop
    -- texture and the INNOMINATE emerald/gold palette.
    S.panel(frame, true)
    frame:SetBackdropColor(0.018, 0.075, 0.058, 0.97)
    frame:SetBackdropBorderColor(0.50, 0.42, 0.22, 0.85)
    local titleText = addText(frame, "GameFontNormalSmall", nil, 0.97, 0.77, 0.30)
    titleText:SetPoint("TOPLEFT", frame, "TOPLEFT", 11, -10)
    titleText:SetText(title)
    local line = fill(frame, "ARTWORK", 0.72, 0.57, 0.25, 0.65)
    line:SetPoint("TOPLEFT", frame, "TOPLEFT", 9, -27)
    line:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -9, -27)
    line:SetHeight(1)
    frame.bars = {}
    return frame
end

local function makeBar(card)
    local bar = CreateFrame("Frame", nil, card)
    bar.bg = fill(bar, "BACKGROUND", 0.12,0.19,0.15,0.8)
    bar.bg:SetPoint("BOTTOM", bar, "BOTTOM", 0, 28)
    bar.fill = fill(bar,"ARTWORK",0.72,0.60,0.28,1)
    bar.fill:SetPoint("BOTTOM",bar.bg,"BOTTOM",0,0)
    bar.count = addText(bar,"GameFontNormalSmall",nil,0.94,0.90,0.79)
    bar.count:SetJustifyH("CENTER")
    bar.count:SetPoint("BOTTOM",bar.fill,"TOP",0,3)
    bar.label = addText(bar,"GameFontHighlightSmall",nil,0.80,0.76,0.65)
    bar.label:SetJustifyH("CENTER")
    bar.label:SetPoint("BOTTOM", bar, "BOTTOM", 0, 2)
    bar.icon = bar:CreateTexture(nil,"OVERLAY")
    bar.icon:SetSize(14,14)
    bar.icon:SetPoint("BOTTOM",bar,"BOTTOM",0,17)
    bar:EnableMouse(true)
    bar:SetScript("OnEnter", function(self)
        if not self.data then return end
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:AddLine(tostring(self.data.name),1,0.82,0.4)
        if self.data.unknown then
            GameTooltip:AddLine("Brak zapisanych danych",0.9,0.9,0.9)
        else
            GameTooltip:AddLine((self.data.detail or "Postacie")..": "..tostring(self.data.count),0.9,0.9,0.9)
            if self.data.estimated then GameTooltip:AddLine("Czesc danych odtworzona z ostatniego logowania",0.85,0.68,0.35,true) end
        end
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return bar
end

local function drawCard(card, data, showClasses, checkpoint)
    local n = math.max(1, #data)
    local w = math.max(220,card:GetWidth() - 22)
    local h = math.max(card.activityControls and 100 or 150,card:GetHeight() - 39 - (card.activityControls and 28 or 0))
    local step = w/n
    local bw = math.min(36, math.max(9,step-9))
    local maxBar = math.max(card.activityControls and 30 or 65,h-63)
    local maximum = 1
    for _,entry in ipairs(data) do maximum = math.max(maximum,entry.count or 0) end
    for i=1,math.max(n,#card.bars) do
        if checkpoint then checkpoint() end
        if not card.bars[i] then card.bars[i] = makeBar(card) end
        local bar = card.bars[i]
        local entry = data[i]
        bar:SetShown(entry ~= nil)
        if entry then
            bar.data = entry
            bar:ClearAllPoints()
            bar:SetSize(math.max(14,step-2), h)
            bar:SetPoint("BOTTOMLEFT",card,"BOTTOMLEFT",11+(i-1)*step,8)
            local bh = math.max(2, math.floor((entry.count or 0)/maximum * maxBar + 0.5))
            bar.bg:SetSize(bw,maxBar)
            bar.fill:SetSize(bw,bh)
            local rgb = entry.rgb or {0.75,0.60,0.24}
            bar.fill:SetColorTexture(rgb[1],rgb[2],rgb[3],0.98)
            bar.count:SetText(entry.unknown and "-" or (tostring(entry.count or 0)..(entry.estimated and "*" or "")))
            bar.fill:SetShown(not entry.unknown)
            bar.count:ClearAllPoints()
            bar.count:SetPoint("BOTTOM", entry.unknown and bar.bg or bar.fill, entry.unknown and "BOTTOM" or "TOP", 0, 3)
            bar.label:SetText(entry.short or entry.name or "")
            bar.label:SetWidth(math.max(14,step-2))
            bar.icon:SetShown(showClasses and type(entry.key)=="string")
            if showClasses and type(entry.key)=="string" then
                local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[entry.key]
                if coords then
                    bar.icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
                    bar.icon:SetTexCoord(coords[1],coords[2],coords[3],coords[4])
                else
                    bar.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                    bar.icon:SetTexCoord(0,1,0,1)
                end
            end
        end
    end
end

function Stats.build(pane)
    pane.heading = S.heading(pane,"STATYSTYKI ZAKONU",18)
    pane.heading:SetPoint("TOPLEFT",pane,"TOPLEFT",7,-5)
    pane.subtitle = addText(pane,"GameFontHighlightSmall",nil,0.75,0.76,0.66)
    pane.subtitle:SetPoint("TOPLEFT",pane.heading,"BOTTOMLEFT",1,-7)
    pane.subtitle:SetText("KRONIKI ZAKONU  *  NASI TOWARZYSZE W LICZBACH")
    pane.summary = addText(pane,"GameFontNormal",nil,0.90,0.81,0.62)
    pane.summary:SetPoint("TOPLEFT",pane,"TOPLEFT",8,-70)
    pane.hint = addText(pane,"GameFontHighlightSmall",nil,0.72,0.77,0.69)
    pane.hint:SetPoint("TOPRIGHT",pane,"TOPRIGHT",-9,-71)
    pane.hint:SetText("Statystyki wszystkich postaci, takze altow")

    pane.cards = {
        newCard(pane,"CZLONKOWIE WEDLUG KLASY"),
        newCard(pane,"CZLONKOWIE WEDLUG POZIOMU"),
        newCard(pane,"AKTYWNOSC DZIENNA (7 DNI)"),
        newCard(pane,"CZLONKOWIE WEDLUG RANGI"),
    }
    local activityCard=pane.cards[3]
    activityCard.activityControls=true
    pane.activityMode="characters"
    pane.activityButtons={}
    local x=10
    for _,mode in ipairs(ACTIVITY_MODES) do
        local key=mode.key
        local w=key=="peak" and 106 or 76
        local b=S.button(activityCard,mode.label,w,22)
        b:SetPoint("TOPLEFT",activityCard,"TOPLEFT",x,-34)
        b:SetScript("OnClick",function()
            pane.activityMode=key
            Stats.refresh(pane)
        end)
        pane.activityButtons[key]=b
        x=x+w+5
    end
    pane.motto = CreateFrame("Frame",nil,pane,"BackdropTemplate")
    S.panel(pane.motto,true)
    pane.motto:SetBackdropColor(0.026,0.079,0.055,0.92)
    pane.motto:SetBackdropBorderColor(0.48,0.38,0.18,0.70)
    pane.mottoText = addText(pane.motto,"GameFontNormal",nil,0.90,0.75,0.41)
    pane.mottoText:SetPoint("CENTER",pane.motto,"CENTER",0,1)
    pane.mottoText:SetJustifyH("CENTER")
    pane.mottoText:SetText("Imiona przemijaja. Czyny pozostaja. Jeden sztandar. Jeden Zakon.")
    pane.activityNote = addText(pane,"GameFontHighlightSmall",nil,0.69,0.74,0.65)
    pane.activityNote:SetPoint("BOTTOMLEFT",pane,"BOTTOMLEFT",8,13)
    pane.activityNote:SetText("Dane z obserwacji online (UTC), nie pelna historia logowan. Alty = potwierdzone powiazania. * = szacunek; - = brak danych.")
end

function Stats.refresh(pane)
    if not pane or not pane.cards then return end
    local width = math.max(700,pane:GetWidth() or 940)
    local height = math.max(520,pane:GetHeight() or 670)
    local function key()
        return table.concat({tostring(ns.guildKey()), tostring(ns.Store.rosterRevision()), tostring(ns.Activity.revision), tostring(math.floor(ns.now()/86400)), tostring(math.floor(GetTime()/18))}, "|")
    end
    local wanted = key()
    if pane.statsKey ~= wanted then
        if not ns.UIWork.pending("statistics", wanted) then
            ns.UIWork.start("statistics", wanted, function() return key() == wanted end,
                function() return compute(ns.UIWork.checkpoint) end,
                function(data) pane.statsData, pane.statsKey = data, wanted; Stats.refresh(pane) end)
        end
        return
    end
    local data = pane.statsData
    -- On the UI ticker only redraw bars when the data or actual pane size changes.
    if pane.lastRendered == data and pane.lastWidth == width and pane.lastHeight == height and pane.lastActivityMode == pane.activityMode then return end
    local mode = pane.activityMode
    local paintKey = "paint|" .. wanted .. "|" .. tostring(width) .. "|" .. tostring(height) .. "|" .. tostring(mode)
    if ns.UIWork.pending("statistics", paintKey) then return end
    local function validPaint()
        return key() == wanted and pane.statsData == data and pane.activityMode == mode
            and math.max(700,pane:GetWidth() or 940) == width
            and math.max(520,pane:GetHeight() or 670) == height
    end
    -- A cancelled partial paint must never be mistaken for a complete render.
    pane.lastRendered = nil
    ns.UIWork.start("statistics", paintKey, validPaint, function()
    local checkpoint = ns.UIWork.checkpoint
    local gap, left = 10, 6
    local cardW = (width - left*2 - gap)/2
    local available = height - 95 - 55 - 20
    local cardH = math.max(170,available/2-6)
    for i,card in ipairs(pane.cards) do
        checkpoint()
        card:ClearAllPoints()
        card:SetSize(cardW,cardH)
        local x = left + ((i-1)%2)*(cardW+gap)
        local y = -96 - math.floor((i-1)/2)*(cardH+10)
        card:SetPoint("TOPLEFT",pane,"TOPLEFT",x,y)
    end
    checkpoint()
    pane.motto:ClearAllPoints()
    pane.motto:SetPoint("BOTTOMLEFT",pane,"BOTTOMLEFT",left,34)
    pane.motto:SetSize(width - 2*left,36)
    pane.summary:SetText(("W Zakonie: %d  |  Online: %d  |  Sredni poziom: %s"):
        format(data.total,data.online,data.avg and string.format("%.1f",data.avg) or "brak danych"))
    if data.total == 0 then pane.hint:SetText("Oczekiwanie na dane gildii")
    else pane.hint:SetText("Postacie wraz z altami  *  Dane z listy gildii") end
    drawCard(pane.cards[1],data.classes,true,checkpoint)
    drawCard(pane.cards[2],data.levels,false,checkpoint)
    for key,b in pairs(pane.activityButtons) do checkpoint(); S.setSelected(b,key==mode) end
    drawCard(pane.cards[3],data.activity[mode],false,checkpoint)
    drawCard(pane.cards[4],data.ranks,false,checkpoint)
    end, function()
        pane.lastRendered, pane.lastWidth, pane.lastHeight, pane.lastActivityMode = data, width, height, mode
    end)
end

UI.registerTab({
    id="statistics", label="Statystyki", short="Statystyki", group="guild",
    icon="Interface\\AddOns\\Innominate\\Assets\\Statistics.tga",
    build=Stats.build, refresh=Stats.refresh,
})
