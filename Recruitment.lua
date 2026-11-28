-- INNOMINATE v1.5.27: recruitment, welcome messages and guild chat badges.
-- All management settings are GM-authored and mirrored over GUILD addon messages.
-- Saved ad macros are local to the player's account, not broadcast.
local _, ns = ...
local R = {}
ns.Recruitment = R

local PREFIX = "INNOREC27"
local DEFAULT_WELCOME = "Welcome %s to the guild!"
R.ADVERT_MAX = 255 -- single SendChatMessage, also WoW Forever macro character limit
local ICONS = {
    GM = "GM_Icon.blp", OFFICER = "Officer1_Icon.blp", GUILD = "GF_Icon.blp",
    FOUND = "SF_Icon.blp", LEVEL = "Sixty_Icon.blp", SKULL = "Skull_Icon.blp",
    QUILL = "The_Creator_Quill_256.blp", COUNCIL_O = "Council_O.tga", MASTER_CRAFTER = "Master_Crafter.tga",
    RANK_R = "Rank_R.tga", POGROMCA = "Pogromca_Icon.tga", NONE = "",
}
R.icons = ICONS
R.iconOrder = { "NONE", "GM", "OFFICER", "GUILD", "FOUND", "LEVEL", "SKULL", "QUILL", "COUNCIL_O", "MASTER_CRAFTER", "RANK_R", "POGROMCA" }
local KEYS = { accessRank = true, welcome = true, welcomeText = true, icons = true, altIcons = true }
for i=0,9 do KEYS["badge"..i] = true end
local function sameGuild() return ns.Access and ns.Access.allowed() and ns.guildKey() ~= nil end
local function isGM() return sameGuild() and ns.Store and ns.Store.isGM(ns.me()) == true end
R.isGM = isGM
local function tidy(s, limit)
    s = tostring(s or ""):gsub("[%c]", " "):match("^%s*(.-)%s*$") or ""
    return s:sub(1, limit or 200)
end
local function guildStore()
    if not ns.db or not sameGuild() then return nil end
    ns.db.innoRecruitment = type(ns.db.innoRecruitment) == "table" and ns.db.innoRecruitment or {}
    local key = ns.guildKey()
    if type(ns.db.innoRecruitment[key]) ~= "table" then
        ns.db.innoRecruitment[key] = { accessRank=1, welcome=false, welcomeText=DEFAULT_WELCOME,
            icons=true, altIcons=true, badges={ [0]="GM", [1]="OFFICER" }, stamps={} }
    end
    local s = ns.db.innoRecruitment[key]
    s.badges = type(s.badges) == "table" and s.badges or {}
    s.stamps = type(s.stamps) == "table" and s.stamps or {}
    if s.accessRank == nil then s.accessRank=1 end
    if s.welcomeText == nil then s.welcomeText=DEFAULT_WELCOME end
    if s.altIcons == nil then s.altIcons=true end
    if s.iconBadgeRev ~= 30 and ns.Store and ns.Store.isGM(ns.me()) then
        for _, rank in ipairs(ns.Store.ranks() or {}) do
            local rankName = tostring(rank.name or ""):lower()
            local idx = tonumber(rank.index)
            if idx and idx >= 0 and idx <= 9 then
                local current = s.badges[idx]
                local replacement = nil
                if rankName:find("rada") and (current == nil or current == "NONE" or current == "OFFICER") then
                    replacement = "COUNCIL_O"
                elseif rankName:find("straznik") and (current == nil or current == "NONE") then
                    replacement = "COUNCIL_O"
                elseif rankName:find("arcyrzemieslnik") and (current == nil or current == "NONE") then
                    replacement = "MASTER_CRAFTER"
                end
                if replacement then
                    s.badges[idx] = replacement
                    s.stamps["badge"..idx] = math.max(time(), (s.stamps["badge"..idx] or 0)+1)
                end
            end
        end
        s.iconBadgeRev = 30
    end
    return s
end
function R.config() return guildStore() end
function R.canUse()
    local rank = ns.Store and ns.Store.rankOf(ns.me())
    local s = guildStore()
    return rank ~= nil and s and rank <= (tonumber(s.accessRank) or 1)
end
function R.iconPath(id)
    local name = ICONS[id]
    if not name or name == "" then return nil end
    return "Interface\\AddOns\\Innominate\\Assets\\ChatBadges\\"..name
end
local function validate(key,value)
    if not KEYS[key] then return nil end
    if key == "accessRank" then
        local n=tonumber(value)
        if not n or n ~= math.floor(n) or n<0 or n>9 then return nil end
        return n
    end
    if key == "welcome" or key == "icons" or key == "altIcons" then
        if value==true or value=="1" then return true end
        if value==false or value=="0" then return false end
        return nil
    end
    if key == "welcomeText" then
        if type(value)~="string" then return nil end
        value=tidy(value,180)
        if value=="" or value:find("[|\n\r]") then return nil end
        return value
    end
    if key:match("^badge%d$") then
        if type(value)=="string" and ICONS[value] ~= nil then return value end
    end
    return nil
end
local function getSetting(s,key)
    local idx=key:match("^badge(%d)$")
    return idx and (s.badges[tonumber(idx)] or "NONE") or s[key]
end
local function applySetting(s,key,value,stamp)
    if key:match("^badge%d$") then
        s.badges[tonumber(key:sub(-1))]=value
    else
        s[key]=value
    end
    s.stamps[key]=stamp
end
local function sendWire(message)
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return false end
    if not sameGuild() then return false end
    local send=(C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if type(send)~="function" then return false end
    local ok,result=pcall(send, PREFIX, message, "GUILD")
    return ok and result~=false
end
local function serialize(value)
    if type(value)=="boolean" then return value and "1" or "0" end
    return tostring(value)
end
-- A complete badge snapshot fits in one packet, avoiding partial settings
-- when a busy guild drops individual messages. The GM remains authoritative.
local function publishBadges()
    if not isGM() then return end
    local s=guildStore(); if not s then return end
    local stamp=time()
    for i=0,9 do stamp=math.max(stamp, (s.stamps["badge"..i] or 0)) end
    local ids, names = {}, {}
    for i=0,9 do
        ids[#ids+1]=s.badges[i] or "NONE"
        s.stamps["badge"..i]=stamp
    end
    for _,rank in ipairs(ns.Store.ranks() or {}) do
        local idx=tonumber(rank.index)
        local name=tostring(rank.name or ""):lower()
        if idx and idx>=0 and idx<=9 and name~="" and not name:find("[,;\t]") then
            names[#names+1]=idx..":"..name
        end
    end
    s.badgeNames=nil -- GM uses own current rank indices
    local packet="B2\t"..stamp.."\t"..table.concat(ids,",").."\t"..table.concat(names,";")
    if #packet>240 then packet="B2\t"..stamp.."\t"..table.concat(ids,",").."\t" end
    return sendWire(packet)
end
local function publish(key)
    local s=guildStore(); if not s then return end
    local v=getSetting(s,key)
    local t=s.stamps[key] or 0
    sendWire("S\t"..tostring(t).."\t"..key.."\t"..serialize(v))
end
function R.set(key,value)
    if not isGM() then return false,"Tylko Opiekun (GM) moze zmieniac ustawienia ikon i rekrutacji." end
    local valid=validate(key,value)
    if valid==nil then return false,"Nieprawidlowa wartosc ustawienia." end
    local s=guildStore()
    if not s then return false,"Brak gildii." end
    local stamp=math.max(time(), (s.stamps[key] or 0)+1)
    applySetting(s,key,valid,stamp)
    publish(key)
    if key:match("^badge%d$") then publishBadges() end
    if ns.notify then ns.notify("stats") end
    return true
end
function R.adverts()
    if not ns.db then return {} end
    ns.db.innoAdverts = type(ns.db.innoAdverts)=="table" and ns.db.innoAdverts or {}
    local key=ns.guildKey()
    if not key then return {} end
    ns.db.innoAdverts[key] = type(ns.db.innoAdverts[key])=="table" and ns.db.innoAdverts[key] or {}
    return ns.db.innoAdverts[key]
end
R.channels = { GUILD = "Gildia", OFFICER="Oficerski", SAY="Mow", YELL="Krzycz", GENERAL="General", TRADE="Trade" }
function R.saveAdvert(index,name,body,channel)
    if not R.canUse() then return false,"Brak prawa do rekrutacji." end
    if not R.channels[channel] then return false,"Nieznany kanal." end
    name=tidy(name,42)
    if type(body) ~= "string" then return false,"Nieprawidlowy tekst ogloszenia." end
    -- One chat message supports 255 bytes. Never cut a message in silence:
    -- Polish diacritics can take more than one byte in UTF-8.
    body=tidy(body, 4000)
    if name=="" or body=="" then return false,"Podaj nazwe i tresc ogloszenia." end
    if #body > R.ADVERT_MAX then
        return false,"Wiadomosc ma "..#body.." bajtow. Maksimum czatu WoW to 255 bajtow; skroc tekst."
    end
    if body:find("[|\n\r]") then return false,"Niedozwolone znaki w ogloszeniu." end
    local list=R.adverts()
    if index and list[index] then list[index]={name=name,body=body,channel=channel}; return true end
    if #list>=12 then return false,"Mozna zapisac maksymalnie 12 ogloszen." end
    list[#list+1]={name=name,body=body,channel=channel}
    return true
end
function R.deleteAdvert(index)
    if not R.canUse() then return false end
    local list=R.adverts()
    if type(index)~="number" or not list[index] then return false end
    table.remove(list,index)
    return true
end
local function channelId(name)
    local fn=GetChannelName
    if type(fn)~="function" then return nil end
    local n=fn(name)
    return type(n)=="number" and n>0 and n or nil
end
function R.sendAdvert(index)
    if not R.canUse() then return false,"Brak uprawnien." end
    if type(InCombatLockdown)=="function" and InCombatLockdown() then return false,"Sprobuj poza walka." end
    local a=R.adverts()[index]
    if type(a)~="table" or type(a.body)~="string" then return false,"Nie wybrano ogloszenia." end
    local channel=a.channel
    local message=tidy(a.body, 4000)
    if #message > R.ADVERT_MAX then
        return false,"Zapisane ogloszenie przekracza limit 255 bajtow. Edytuj je przed wyslaniem."
    end
    local fn=SendChatMessage
    if type(fn)~="function" then return false,"Klient nie udostepnia wysylania wiadomosci." end
    local ok
    if channel=="GENERAL" or channel=="TRADE" then
        local id=channelId(channel=="GENERAL" and "General" or "Trade")
        if not id then return false,"Nie jestes na kanale "..channel.."." end
        ok=pcall(fn,message,"CHANNEL",nil,id)
    else
        ok=pcall(fn,message,channel)
    end
    if not ok then return false,"Gra odrzucila probe wyslania. Sprobuj wpisac wiadomosc recznie." end
    return true,"Wyslano polecenie czatu. Serwer moze ograniczyc spam lub zablokowac wiadomosc."
end
-- Chat badge rendering only on this client (recipients need the addon too).
local function rankForIcon(name)
    local member=ns.Store and ns.Store.member(name)
    local rank=member and tonumber(member.rankIndex) or (ns.Store and ns.Store.rankOf(name))
    local rankName=member and member.rankName
    local s=guildStore()
    if not s then return nil end
    if s.altIcons and ns.Alts and ns.Alts.playerOf then
        local main=ns.Alts.playerOf(name)
        if main and main~=name then
            local m=ns.Store.member(main)
            if m and tonumber(m.rankIndex)~=nil and (rank==nil or tonumber(m.rankIndex)<tonumber(rank)) then
                rank=m.rankIndex
                rankName=m.rankName
            end
        end
    end
    -- Use the rank name from the live roster to resolve the GM's layout,
    -- in case the locally cached indexes have shifted after a rank change.
    local label=type(rankName)=="string" and rankName:lower() or nil
    local mapped=label and s.badgeNames and s.badgeNames[label]
    if mapped~=nil then rank=mapped end
    return tonumber(rank),label
end
local function badgeFilter(_,event,message,author,...)
    if not sameGuild() then return false end
    local s=guildStore()
    if not s or not s.icons or type(message)~="string" or type(author)~="string" then return false end
    local rank,label=rankForIcon(author)
    local id=rank and s.badges[rank]
    -- Safe migration of the reported legacy mix-up until the GM snapshot arrives.
    if not s.badgeSnapshotV2 and label=="rada" and id=="POGROMCA" and not isGM() then id="RANK_R" end
    local path=id and R.iconPath(id)
    if not path then return false end
    return false, "|T"..path..":14:14:0:0|t "..message, author, ...
end
local CHAT_EVENTS={"CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_PARTY", "CHAT_MSG_RAID", "CHAT_MSG_WHISPER"}

-- Roster change tracking. First roster read initializes baseline; never
-- welcome every character from a 300+ member guild at login.
local previousGuild, previousRoster, lastWelcomes, lastSent = nil,nil,{},0
local function electedGreeter(list)
    if not R.canUse() then return false end
    local settings = guildStore()
    local limit = tonumber(settings and settings.accessRank) or 1
    local bestName, bestRank
    for _, m in ipairs(list) do
        local rank = tonumber(m.rankIndex)
        if m.online and rank and rank <= limit then
            if not bestRank or rank < bestRank or (rank == bestRank and m.name < bestName) then
                bestName, bestRank = m.name, rank
            end
        end
    end
    return bestName ~= nil and bestName == ns.me()
end
local previousRevision
local function rosterChanged()
    if not sameGuild() then previousGuild=nil; previousRoster=nil; previousRevision=nil; return end
    local key=ns.guildKey()
    local revision=ns.Store and ns.Store.rosterRevision and ns.Store.rosterRevision()
    if revision ~= nil and previousGuild == key and previousRoster and previousRevision == revision then return end
    local current={}; local members=ns.Store and ns.Store.members() or {}
    if #members==0 then return end
    previousRevision=revision
    for _,m in ipairs(members) do current[m.name]=true end
    if previousGuild~=key or not previousRoster then
        previousGuild=key; previousRoster=current; return
    end
    local newNames={}
    for name in pairs(current) do
        if not previousRoster[name] then newNames[#newNames+1]=name end
    end
    previousRoster=current
    if #newNames==0 or not R.canUse() or not guildStore().welcome then return end
    if not electedGreeter(members) then return end
    table.sort(newNames)
    for _,name in ipairs(newNames) do
        local now=time()
        if now-lastSent>=5 and now-(lastWelcomes[name] or 0)>3600 then
            lastWelcomes[name]=now; lastSent=now
            local first=ns.Store.bare(name)
            local text=(guildStore().welcomeText or DEFAULT_WELCOME):gsub("%%s",function() return first end)
            if type(SendChatMessage)=="function" then pcall(SendChatMessage,tidy(text,240),"GUILD") end
            break -- do not flood chat when the roster receives a batch update
        end
    end
end
local scanQueued=false
local function scanSoon()
    if scanQueued then return end
    scanQueued=true
    ns.Performance.after("Timer Recruitment:316", 1.5,function() scanQueued=false; rosterChanged() end)
end
ns.UI.command("ikony",function()
    local gm=isGM()
    local ok=gm and publishBadges() or (not gm and sendWire("Q2"))
    ns.print(ok and (gm and "Wyslano komplet ikon rang." or "Wyslano prosbe o synchronizacje ikon rang.") or "Nie udalo sie wyslac synchronizacji ikon.")
end)
local lastRequest=0
local lastBadgeReply, lastFullReply = 0, 0
local gotBadgeSnapshot=false
ns.on("PLAYER_LOGIN",function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    elseif RegisterAddonMessagePrefix then
        RegisterAddonMessagePrefix(PREFIX)
    end
    if ChatFrame_AddMessageEventFilter then
        for _,ev in ipairs(CHAT_EVENTS) do ChatFrame_AddMessageEventFilter(ev,badgeFilter) end
    end
    ns.Performance.after("Timer Recruitment:335", 4,function()
        scanSoon()
        if sameGuild() then
            if isGM() then publishBadges() else sendWire("Q"); sendWire("Q2") end
        end
        -- Finite retries only, with jitter to avoid a login burst.
        for _,delay in ipairs({20,60,120}) do
            ns.Performance.after("Timer Recruitment:342", delay+math.random(0,10),function()
                if sameGuild() and not isGM() and not gotBadgeSnapshot then sendWire("Q2") end
            end)
        end
    end)
end)
ns.on("GUILD_ROSTER_UPDATE",scanSoon)
ns.on("PLAYER_GUILD_UPDATE",scanSoon)
ns.on("CHAT_MSG_ADDON",function(prefix,payload,distribution,sender)
    if ns.NetworkControl and not ns.NetworkControl.canReceive() then return end
    if prefix~=PREFIX or distribution~="GUILD" or not sameGuild() or type(payload)~="string" then return end
    if payload=="Q" or payload=="Q2" then
        if isGM() then
            local t=time()
            if t-lastBadgeReply>=3 then lastBadgeReply=t; publishBadges() end
            if payload=="Q" and t-lastFullReply>=15 then
                lastFullReply=t
                local delay=0
                for key in pairs(KEYS) do
                    local k=key
                    delay=delay+0.35
                    ns.Performance.after("Timer Recruitment:363", delay,function() if isGM() then publish(k) end end)
                end
            end
        end
        return
    end
    if #payload>250 then return end
    if payload:sub(1,3)=="B2\t" then
        if not sender or not ns.Store.isGM(sender) or isGM() then return end
        local stamp,raw,layout=payload:match("^B2\t(%d+)\t([^\t]+)\t(.*)$")
        stamp=tonumber(stamp)
        if not stamp then return end
        local ids={}
        for id in raw:gmatch("[^,]+") do
            if ICONS[id]==nil then return end
            ids[#ids+1]=id
        end
        if #ids~=10 then return end
        local s=guildStore(); if not s then return end
        for i=0,9 do if stamp<(s.stamps["badge"..i] or 0) then return end end
        local names={}
        for entry in layout:gmatch("[^;]+") do
            local idx,name=entry:match("^(%d):(.+)$")
            if idx and name then names[name]=tonumber(idx) end
        end
        local changed=not s.badgeSnapshotV2
        for i=0,9 do
            if s.badges[i]~=ids[i+1] then changed=true end
            applySetting(s,"badge"..i,ids[i+1],stamp)
        end
        for name,idx in pairs(names) do if not s.badgeNames or s.badgeNames[name]~=idx then changed=true end end
        for name in pairs(s.badgeNames or {}) do if names[name]==nil then changed=true end end
        s.badgeNames=names
        s.badgeSnapshotV2=true
        gotBadgeSnapshot=true
        if changed and ns.notify then ns.notify("stats") end
        return
    end
    local stamp,key,value=payload:match("^S\t(%d+)\t([%w]+)\t(.*)$")
    if not stamp or not KEYS[key] or not sender or not ns.Store.isGM(sender) then return end
    local s=guildStore()
    stamp=tonumber(stamp)
    if not stamp or stamp<(s.stamps[key] or 0) then return end
    local valid=validate(key,value)
    if valid==nil then return end
    applySetting(s,key,valid,stamp)
    if ns.notify then ns.notify("stats") end
end)
