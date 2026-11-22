--[=[---------------------------------------------------------------------
  TabBGFinder — the Battleground Finder tab (design/2.0.1.md §6, in the
  PvP group): battlegrounds to tick, the Healer flag, the guildmates
  queued for each, Form premade.

  WHAT IT SHOWS

  Top, the battleground list: a row each with a box, its name, the level
  it takes, how many are queued against its team size ("7 of 10", you
  counted when you ticked it) and how many of them are healers. A click
  on the row ticks or unticks it; one below the level it takes says so
  on the status line. Above it, the Healer flag ("I'm healing") that
  rides with your queue, and Leave all.

  Middle, for each battleground you ticked: how the queue stands, then
  each guildmate queued for it (healers first), their level and class
  from the guild roster. A click on a name opens Whisper / Invite to
  group.

  Under them, Form premade: a button for each battleground you ticked.
  It invites everyone queued for it through Invite.players (a party of
  five first, the rest once it is a raid); a battleground whose queue
  takes a group of less than a team (Alterac Valley takes five) gets
  that many and the line says so. Invite.players is a Raid leader's, so
  the buttons are disabled for everyone else, with the reason as their
  tooltip. Below, the chat-notice option ("Warsong Gulch has 10 - form
  up!") and the last action's outcome.

  pane.layout is where each part went (T.layout), for the tests. What is
  shared with the Group Finder tab is ns.GroupFinderTab's.
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local S  = ns.Skin
local UI = ns.UI
local GF = ns.GroupFinder
local G  = ns.GroupFinderTab

local T = {}
ns.BGFinderTab = T

local ROW_H      = S.ROW_HEIGHT
local LIST_INSET = S.LIST_INSET

local CARD_H    = 193
local TOP       = CARD_H + 6
local NOTICE_H  = 24
local BUTTON_H  = 24
local BUTTON_W  = 140
local BUTTON_GAP = 6
local PER_ROW   = 4                       -- 4 x 140 + 3 x 6 fits the 606 px pane
local MAX_LIST_ROWS = 6                   -- battlegrounds shown before the list scrolls
local GAP       = 6

-- English keys (ns.Lkey), translated where they are shown (the Group
-- Finder tab's showMessage and dimRow, the status line).
local NOT_IN_GUILD = ns.Lkey("You're not in a guild.")
local READING      = ns.Lkey("Reading the guild roster…")
local HINT         = ns.Lkey("Click a name to whisper or invite.")

T.TEXT = {
    notInGuild = NOT_IN_GUILD, reading = READING, hint = HINT,
    nothingTicked = ns.Lkey("Tick the battlegrounds you want to queue for above."),
    nothingTicked2 = ns.Lkey("Guildmates queued for the same ones show up here."),
    none = ns.Lkey("Nobody else is queued yet."),
}

-- A box, the battleground, its level, the queue against the team size,
-- the healers.
local LIST_COLUMNS = {
    { width = 22 },
    { fill = true },
    { width = 50, justify = "RIGHT" },
    { width = 76, justify = "RIGHT" },
    { width = 56, justify = "RIGHT" },
}

-- The healer flag, the guildmate, level, class.
local MATCH_COLUMNS = {
    { width = 28 },
    { fill = true },
    { width = 30, justify = "RIGHT" },
    { width = 58 },
}

T.LIST_COLUMNS, T.MATCH_COLUMNS = LIST_COLUMNS, MATCH_COLUMNS

local status

-- ---------------------------------------------------------------------
-- Layout
-- ---------------------------------------------------------------------

--- How many rows of Form premade buttons n ticked battlegrounds need.
function T.premadeRows(n)
    return math.max(1, math.ceil(n / PER_ROW))
end

--- The height of the battleground list for count entries: its header and
--- a row each (six at most, then it scrolls).
function T.listHeight(count)
    return (math.min(count, MAX_LIST_ROWS) + 1) * ROW_H + LIST_INSET
end

--- Where each part of the pane goes: key -> { x, r, y, b, w, h }, pixels
--- in from the pane's left, right, top and bottom edges. count: the
--- battlegrounds on the list; premade: rows of Form premade buttons.
function T.layout(count, premade)
    return {
        card={x=0,r=0,y=0,h=CARD_H},
        list={x=0,r=0,y=TOP,b=NOTICE_H+GAP},
        status={x=0,r=0,b=0,h=NOTICE_H},
    }
end

-- ---------------------------------------------------------------------
-- Rows
-- ---------------------------------------------------------------------

local refresh

--- The status line's reporter: text is an English key (a reason
--- GroupFinder gives) or a line already in the player's language.
local function reporter(pane)
    return function(ok, text)
        status = (ok and ns.C.ok or ns.C.warn) .. (text and L[text] or "") .. "|r"
        refresh(pane)
    end
end

local function bgTooltip(bg, s)
    return function(tip)
        local gold, dim, text = S.colour.gold, S.colour.dim, S.colour.text
        tip:AddLine(L[bg.name], gold[1], gold[2], gold[3])
        tip:AddLine(L["%d against %d, level %d and up."]:format(bg.team, bg.team, bg.min), text[1], text[2], text[3])
        if bg.maxGroup and bg.maxGroup < bg.team then
            tip:AddLine(L["The queue takes a group of %d at most, so a premade here is %d."]:format(bg.maxGroup, bg.maxGroup),
                dim[1], dim[2], dim[3], true)
        end
        tip:AddLine(s.queued == 0 and L["Nobody in the guild is queued for it."]
            or L["%d of the guild queued for it."]:format(s.queued), text[1], text[2], text[3], true)
    end
end

--- "7 of 10", green once the team is full.
local function queuedText(s)
    local text = L["%d of %d"]:format(s.queued, s.team)
    if s.queued >= s.team and s.team > 0 then
        return S.hex.ok .. text .. "|r"
    elseif s.queued == 0 then
        return S.hex.dim .. text .. "|r"
    end

    return text
end

local function listRows(pane)
    local rows={{header=true,cells={"",L["Battleground"],L["Level"],"WYBOR", ""}}}
    for _,bg in ipairs(GF.battlegrounds()) do
        local on=GF.isTicked("b",bg.n)
        rows[#rows+1]={id=bg.n,check=on,
            cells={"",on and (S.hex.gold..L[bg.name].."|r") or L[bg.name],("%d+"):format(bg.min),on and "Wybrany" or "", ""},
            onClick=function()
                local ok,why=GF.tick("b",bg.n,not GF.isTicked("b",bg.n))
                if not ok then pane.say(false,why) else status=nil;refresh(pane) end
            end,
        }
    end
    return rows
end

--- How a battleground's queue stands, in one line.
function T.queueLine(bg, s)
    local line = L["%d of %d queued"]:format(s.queued, s.team)
    if s.healers > 0 then
        line = line .. " " .. (s.healers == 1 and L["(%d healer)"] or L["(%d healers)"]):format(s.healers)
    end

    if s.queued >= s.team and s.team > 0 then
        line = line .. " — " .. S.hex.ok .. L["a full team: form up!"] .. "|r"
    elseif s.team > 0 then
        line = L["%s — %d more for a full team"]:format(line, s.team - s.queued)
    end
    if s.others == 0 then
        line = T.TEXT.none
    end

    return line
end

local function matchRows(pane)
    local rows = {}

    for _, bg in ipairs(GF.battlegrounds()) do
        if GF.isTicked("b", bg.n) then
            local s = GF.bgSummary(bg.n)
            rows[#rows + 1] = { header = true, cells = { L[bg.name] } }
            rows[#rows + 1] = G.dimRow(T.queueLine(bg, s))

            for _, m in ipairs(GF.matches("b", bg.n)) do
                rows[#rows + 1] = {
                    cells = G.memberCells(m, m.healer and S.roleIcon("H") or ""),
                    tooltip = G.memberTooltip(m, m.healer and L["Bringing a healer."] or nil),
                    onClick = function(_, _, rowFrame)
                        G.memberMenu(rowFrame, m)
                    end,
                }
            end
        end
    end

    if #rows == 0 then
        rows[1] = G.dimRow(T.TEXT.nothingTicked)
        rows[2] = G.dimRow(T.TEXT.nothingTicked2)
    end

    return rows
end

-- ---------------------------------------------------------------------
-- Form premade
-- ---------------------------------------------------------------------

local function premadeTooltip(bg, s, may)
    return function(frame)
        GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Form premade: %s"]:format(L[bg.name]), 1, 1, 1, 1, true)
        if not may then
            GameTooltip:AddLine(L[GF.TEXT.cantLead], S.colour.dim[1], S.colour.dim[2], S.colour.dim[3], true)
        elseif s.others == 0 then
            GameTooltip:AddLine(L[GF.TEXT.nobody]:format(L[bg.name]), S.colour.dim[1], S.colour.dim[2], S.colour.dim[3], true)
        else
            GameTooltip:AddLine(L["Invites the %d guildmates queued, healers first, and makes the group a raid when it needs one."]
                :format(s.others), S.colour.dim[1], S.colour.dim[2], S.colour.dim[3], true)
            if bg.maxGroup and bg.maxGroup < bg.team then
                GameTooltip:AddLine(L["%s takes a group of %d at most; the rest queue on their own."]
                    :format(L[bg.name], bg.maxGroup), S.colour.dim[1], S.colour.dim[2], S.colour.dim[3], true)
            end
        end
        GameTooltip:Show()
    end
end

local function premadeButton(pane, i)
    local b = pane.buttons[i]
    if b then
        return b
    end

    b = S.button(pane.premade, "", BUTTON_W, BUTTON_H, "primary")
    b:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    pane.buttons[i] = b

    return b
end

--- The Form premade buttons, one per ticked battleground. Returns how many.
local function placeButtons(pane)
    -- Anyone's (no right): only leading the group, or being in none.
    local may = GF.mayInvite() and true or false
    local i = 0
    for _, bg in ipairs(GF.battlegrounds()) do
        if GF.isTicked("b", bg.n) then
            i = i + 1
            local s = GF.bgSummary(bg.n)
            local b = premadeButton(pane, i)
            local col, row = (i - 1) % PER_ROW, math.floor((i - 1) / PER_ROW)

            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", pane.premade, "TOPLEFT", col * (BUTTON_W + BUTTON_GAP), -row * (BUTTON_H + 2))
            b:SetText(L["Form premade: %s"]:format(bg.short or bg.name))
            b:SetEnabled(may and s.others > 0)
            -- A disabled button still shows its reason.
            if b.SetMotionScriptsWhileDisabled then
                b:SetMotionScriptsWhileDisabled(true)
            end
            b.bg = bg.n
            b:SetScript("OnClick", function()
                local ok, text = GF.formPremade(bg.n)
                pane.say(ok, text)
                if text then
                    ns.print(text, ok and ns.C.ok or ns.C.warn)
                end
            end)
            b:SetScript("OnEnter", premadeTooltip(bg, s, may))
            b:Show()
        end
    end

    for j = i + 1, #pane.buttons do
        pane.buttons[j].bg = nil
        pane.buttons[j]:Hide()
    end

    return i
end

-- PvP announcement is local text composed at the user's request, no extra comms.
-- Chat messages do not accept raw pipe characters as separators. This helper
-- guarantees a short, plain-text announcement. It does not send addon traffic.
local function plainChat(text)
    return tostring(text or ""):gsub("[\r\n\t]", " ")
end
local function icon(path, size)
    return "|T"..path..":"..tostring(size or 14).."|t"
end
local function cc(hex, text)
    return "|cff"..hex..tostring(text).."|r"
end
local BRACKETS = {"AUTO", "10-19", "20-29", "30-39", "40-49", "50-59", "51-60", "60"}
local NEED_KEYS = {"H", "D", "T"}
local NEED_LABEL = {H="Healer",D="DPS",T="Tank"}
local function bgNames()
    local selected = {}
    for _, bg in ipairs(GF.battlegrounds()) do
        if GF.isTicked("b",bg.n) then selected[#selected+1]=bg.short or bg.name end
    end
    return selected
end
-- Size is a recruitment target, not a BG queue restriction. In particular
-- AV only permits a premade of five to queue together; larger recruiting
-- targets are explicitly NOT a promise that all can queue as one premade.
local PARTY_SIZES = {5, 10, 15}
local function bestTarget(actual)
    for _, n in ipairs(PARTY_SIZES) do
        if n >= actual then return n end
    end
    return 15
end
local function effectiveBracket(index)
    if index ~= 1 then return BRACKETS[index] end
    local level = GF.level()
    if not level then return "?" end
    if level >= 60 then return "60" end
    for _,bg in ipairs(GF.battlegrounds()) do
        if GF.isTicked("b",bg.n) and bg.short=="AV" and level>=51 then return "51-60" end
    end
    if level >= 51 and level <= 59 then return "50-59" end
    local low=math.floor(level/10)*10
    return tostring(low).."-"..tostring(low+9)
end
function T.announcement(pane)
    local selected = bgNames()
    if #selected == 0 then return nil, "Zaznacz co najmniej jedno BG z listy." end
    local mode = pane.pvpMode
    local party = GF.groupSize()
    if mode == "LFG" and party > 1 then return nil,"Masz juz party: uzyj LFM." end
    if party > 15 then return nil,"Grupa liczy ponad 15 osob." end
    if party > pane.partyTarget then return nil,"Wybierz rozmiar grupy wiekszy od party." end
    local level = effectiveBracket(pane.bracketIndex)
    local who = ns.shortName and ns.shortName(ns.me() or "") or "Gracz"
    local head = icon("Interface\\Icons\\INV_BannerPVP_02",14).." [ZAKON PVP]"
    local bg = table.concat(selected,"/")
    local msg
    if mode == "LFM" then
        local missing = {}
        for _,key in ipairs(NEED_KEYS) do
            local count = pane.needPvP[key] or 0
            if count > 0 then
                local glyph = key == "H" and "Spell_Nature_HealingTouch" or (key == "D" and "Ability_Rogue_Eviscerate" or "Ability_Warrior_DefensiveStance")
                local label = key == "H" and "Healer" or (key == "D" and "DPS" or "Tank")
                missing[#missing+1] = icon("Interface\\Icons\\"..glyph,14)..label..":"..count
            end
        end
        local request = #missing>0 and table.concat(missing," ") or "dowolne role"
        msg = ("%s LFM %s - lvl %s - Grupa %d/%d - Szukamy: %s - /w %s"):format(head,bg,level,party,pane.partyTarget,request,who)
    else
        local roles = {}
        if GF.healer() then roles[#roles+1] = icon("Interface\\Icons\\Spell_Nature_HealingTouch",14).."Healer" end
        if pane.ownDPS then roles[#roles+1] = icon("Interface\\Icons\\Ability_Rogue_Eviscerate",14).."DPS" end
        if pane.ownTank then roles[#roles+1] = icon("Interface\\Icons\\Ability_Warrior_DefensiveStance",14).."Tank" end
        if #roles == 0 then return nil,"Wybierz swoja role." end
        msg = ("%s LFG %s - lvl %s - Grupa %d/%d - Rola: %s - /w %s"):format(head,bg,level,party,pane.partyTarget,table.concat(roles,"/"),who)
    end
    msg = plainChat(msg)
    if #msg > 245 then
        msg = msg:gsub("|T.-|t","") -- Preserve complete role names when the chat length limit is reached.
    end
    if #msg > 250 then return nil,"Zbyt dlugie ogloszenie. Wybierz mniej BG." end
    return msg
end
local function syncPvPControls(pane)
    if not pane.pvpLFG then return end
    local size = GF.groupSize()
    if size>pane.partyTarget then pane.partyTarget=bestTarget(size) end
    -- The user chooses only 5, 10, or 15, never arbitrary sizes.
    local remaining = math.max(0,pane.partyTarget-size)
    for _,key in ipairs(NEED_KEYS) do
        local used=0;for _,other in ipairs(NEED_KEYS) do if other~=key then used=used+pane.needPvP[other] end end
        pane.needPvP[key]=math.max(0,math.min(pane.needPvP[key],remaining-used))
    end
    S.setSelected(pane.pvpLFG,pane.pvpMode=="LFG")
    S.setSelected(pane.pvpLFM,pane.pvpMode=="LFM")
    pane.pvpLFG:SetEnabled(size<=1)
    pane.partyText:SetText(("Grupa: %d/%d"):format(size,pane.partyTarget))
    -- Target is useful in both LFG and LFM; selected button stays highlighted.
    for _, n in ipairs(PARTY_SIZES) do
        local button=pane.partyButtons[n]
        S.setSelected(button,pane.partyTarget==n)
        button:SetEnabled(n>=size)
    end
    pane.bracketLabel:SetText("Poziom: "..effectiveBracket(pane.bracketIndex))
    pane.healer:Sync();pane.dps:Sync();pane.tank:Sync()
    local needCount=0
    for _,key in ipairs(NEED_KEYS) do needCount=needCount+(pane.needPvP[key] or 0) end
    pane.needTitle:SetShown(pane.pvpMode=="LFM")
    for _,key in ipairs(NEED_KEYS) do
        local ctrl=pane.needButtons[key]
        ctrl.caption:SetShown(pane.pvpMode=="LFM")
        ctrl.minus:SetShown(pane.pvpMode=="LFM")
        ctrl.plus:SetShown(pane.pvpMode=="LFM")
        ctrl.value:SetShown(pane.pvpMode=="LFM")
        ctrl.value:SetText(tostring(pane.needPvP[key] or 0))
        ctrl.minus:SetEnabled(pane.needPvP[key]>0)
        ctrl.plus:SetEnabled(needCount<math.max(0,pane.partyTarget-size))
    end
    pane.selectedBG:SetText("Wybrane BG: "..(#bgNames()>0 and table.concat(bgNames(),", ") or "brak"))
    pane.announce:SetEnabled(#bgNames()>0 and size<=15 and
        (pane.pvpMode~="LFG" or (GF.healer() or pane.ownDPS or pane.ownTank)))
end

-- ---------------------------------------------------------------------
-- The tab
-- ---------------------------------------------------------------------

local function build(pane)
    local parts = {}
    pane.parts = parts
    pane.say = reporter(pane)
    pane.buttons = {}

    pane.card = S.card(pane, L["Battleground Finder"])
    parts.card = pane.card
    local body = pane.card.body

    pane.pvpMode=GF.groupSize()>1 and "LFM" or "LFG"
    pane.partyTarget=5
    pane.bracketIndex=1
    pane.needPvP={H=0,D=0,T=0}
    pane.needButtons={}
    pane.ownDPS=true; pane.ownTank=false
    pane.pvpLFG=S.button(body,"LFG - szukam druzyny",190,23)
    pane.pvpLFG:SetPoint("TOPLEFT",body,"TOPLEFT",0,0)
    pane.pvpLFG:SetScript("OnClick",function() pane.pvpMode="LFG"; refresh(pane) end)
    pane.pvpLFM=S.button(body,"LFM - szukam graczy",190,23)
    pane.pvpLFM:SetPoint("LEFT",pane.pvpLFG,"RIGHT",8,0)
    pane.pvpLFM:SetScript("OnClick",function() pane.pvpMode="LFM"; refresh(pane) end)

    local roleLabel=S.text(body,"Moje role:",true)
    roleLabel:SetPoint("TOPLEFT",body,"TOPLEFT",0,-37)
    pane.healer = S.checkbox(body, S.roleText("H") .. " Healer",
        function() return GF.healer() end,
        function(v) GF.setHealer(v) end,
        function() refresh(pane) end)
    pane.healer:SetPoint("TOPLEFT", body, "TOPLEFT", 100, -30)
    pane.dps=S.checkbox(body,S.roleText("D").." DPS",function() return pane.ownDPS end,
        function(value) pane.ownDPS=value end,function() refresh(pane) end)
    pane.dps:SetPoint("TOPLEFT",body,"TOPLEFT",260,-30)
    pane.tank=S.checkbox(body,S.roleText("T").." Tank",function() return pane.ownTank end,
        function(value) pane.ownTank=value end,function() refresh(pane) end)
    pane.tank:SetPoint("TOPLEFT",body,"TOPLEFT",382,-30)
    G.tooltip(pane.healer, L["Healer flag"],
        { "Rola bedzie widoczna tylko w Twoim ogloszeniu /g." })

    pane.leave = S.button(body, "Wyczysc BG", 95, 22)
    pane.leave:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
    pane.leave:SetScript("OnClick", function()
        for n in pairs(GF.ticked("b")) do GF.tick("b", n, false) end
        status = nil
        refresh(pane)
    end)


    pane.needTitle=S.text(body,"Szukamy:",true)
    pane.needTitle:SetPoint("TOPLEFT",body,"TOPLEFT",0,-73)
    for i,key in ipairs(NEED_KEYS) do
        local k=key
        local x=95+(i-1)*156
        local caption=S.text(body,NEED_LABEL[k],false)
        caption:SetPoint("TOPLEFT",body,"TOPLEFT",x,-61)
        local minus=S.button(body,"-",23,19)
        minus:SetPoint("TOPLEFT",body,"TOPLEFT",x,-78)
        local value=S.text(body,"0",false)
        value:SetWidth(27);value:SetJustifyH("CENTER")
        value:SetPoint("LEFT",minus,"RIGHT",4,0)
        local plus=S.button(body,"+",23,19)
        plus:SetPoint("LEFT",value,"RIGHT",4,0)
        minus:SetScript("OnClick",function() pane.needPvP[k]=math.max(0,pane.needPvP[k]-1);syncPvPControls(pane) end)
        plus:SetScript("OnClick",function()
            local sum=0;for _,role in ipairs(NEED_KEYS) do sum=sum+pane.needPvP[role] end
            if sum<math.max(0,pane.partyTarget-GF.groupSize()) then pane.needPvP[k]=pane.needPvP[k]+1 end
            syncPvPControls(pane)
        end)
        pane.needButtons[k]={minus=minus,value=value,plus=plus,caption=caption}
    end
    pane.partyText=S.text(body,"Grupa: 1/5",false)
    pane.partyText:SetPoint("TOPLEFT",body,"TOPLEFT",0,-115)
    pane.partyText:SetWidth(93)
    pane.partyButtons={}
    for i,n in ipairs(PARTY_SIZES) do
        local count=n
        local button=S.button(body,tostring(n).." os.",43,22)
        button:SetPoint("TOPLEFT",body,"TOPLEFT",96+(i-1)*48,-111)
        button:SetScript("OnClick",function()
            pane.partyTarget=count
            syncPvPControls(pane)
        end)
        pane.partyButtons[n]=button
    end
    pane.bracketMinus=S.button(body,"<",23,22)
    pane.bracketMinus:SetPoint("TOPLEFT",body,"TOPLEFT",246,-111)
    pane.bracketLabel=S.text(body,"Poziom: AUTO",false)
    pane.bracketLabel:SetWidth(112)
    pane.bracketLabel:SetPoint("LEFT",pane.bracketMinus,"RIGHT",7,0)
    pane.bracketPlus=S.button(body,">",23,22)
    pane.bracketPlus:SetPoint("LEFT",pane.bracketLabel,"RIGHT",5,0)
    pane.bracketMinus:SetScript("OnClick",function() pane.bracketIndex=(pane.bracketIndex-2+#BRACKETS)%#BRACKETS+1;syncPvPControls(pane) end)
    pane.bracketPlus:SetScript("OnClick",function() pane.bracketIndex=pane.bracketIndex%#BRACKETS+1;syncPvPControls(pane) end)
    pane.selectedBG=S.text(body,"Wybrane BG: brak",true)
    pane.selectedBG:SetPoint("TOPLEFT",body,"TOPLEFT",0,-143)
    pane.selectedBG:SetWidth(425)
    pane.selectedBG:SetWordWrap(false)
    pane.announce=S.button(body,"OGLOS /g",124,26,"primary")
    pane.announce:SetPoint("TOPRIGHT",body,"TOPRIGHT",0,-139)
    pane.announce:SetScript("OnClick",function()
        if ns.Performance.inCombat() then ns.print("Ogloszenie wyslij po walce.",ns.C.warn);return end
        if not ns.myGuild() then ns.print("Nie jestes w gildii.",ns.C.warn);return end
        local msg,why=T.announcement(pane)
        if not msg then ns.print(why,ns.C.warn);return end
        if type(SendChatMessage)~="function" then
            ns.print("Czat gildyjny jest niedostepny.",ns.C.warn);return
        end
        local ok,err=pcall(SendChatMessage,msg,"GUILD")
        if not ok then
            local plain = msg:gsub("|T.-|t", "")
            ok,err=pcall(SendChatMessage,plain,"GUILD")
        end
        if not ok then
            ns.print("Nie udalo sie wyslac ogloszenia PvP: "..tostring(err),ns.C.warn)
        else
            ns.print("Ogloszenie PvP przekazane na czat gildii.",ns.C.ok)
        end
    end)

    -- Light, event-based update of the actual current group count, also when
    -- someone joins/leaves while this sub-tab is open. No polling and no sync.
    if ns.on then
        ns.on("GROUP_ROSTER_UPDATE", function()
            if pane:IsVisible() then
                if GF.groupSize()>1 and pane.pvpMode=="LFG" then pane.pvpMode="LFM" end
                syncPvPControls(pane)
            end
        end)
    end

    pane.list = UI.newList(pane)
    pane.list:SetColumns(LIST_COLUMNS)
    parts.list = pane.list.frame

    pane.status = S.text(pane, "", true)
    pane.status:SetWordWrap(false)
    pane.status:SetJustifyH("RIGHT")
    parts.status = pane.status

    G.messageText(pane)
end

refresh = function(pane)
    if not ns.myGuild() then
        return G.showMessage(pane, NOT_IN_GUILD)
    end

    local me = ns.me()
    if not (me and ns.Store.member(me)) then
        return G.showMessage(pane, READING)
    end
    pane.message:Hide()

    local count=#GF.battlegrounds()
    G.apply(pane,T.layout(count,0),"manual")
    if GF.groupSize()>1 and pane.pvpMode=="LFG" then pane.pvpMode="LFM" end
    syncPvPControls(pane)
    pane.leave:SetEnabled(next(GF.ticked("b"))~=nil)

    pane.list:SetRows(listRows(pane))
    G.paintBoxes(pane.list)
    pane.status:SetText(status or (S.hex.dim.."Tylko reczne ogloszenia /g - bez kolejek i automatycznych zaproszen.|r"))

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
    id      = "bgfinder",
    label   = ns.Lkey("BG Finder"),
    short   = "BG",
    group   = "pvp",
    icon    = "Interface\\Icons\\Achievement_BG_winWSG",
    order   = 6,
    build   = build,
    refresh = refresh,
}
-- Integrated into Group Finder as its PvP sub-tab. No separate sidebar entry.
