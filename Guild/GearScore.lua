-- INNOMINATE GS v5. Local profile adjustment, one compact guild report.
local _, ns = ...
local L = ns.L
local G = {}
ns.GS = G
G.dataRevision = 0

local PREFIX = "InnominateGS"
local profiles=ns.GearProfiles
local WIRE_VERSION = "5"     -- reject packets from earlier Gearscore_Forever bridge
local FORMULA_VERSION = 5   -- old cached GS values are not comparable
local MAX_SCORE, MAX_ILVL = 10000, 999
local AGE_DAYS = 7
local lastSent,uiPending=nil,false
local inspecting

local SLOTS = {
    {1,1.00}, {2,0.55}, {3,0.80}, {5,1.20}, {6,0.75},
    {7,1.10}, {8,0.75}, {9,0.55}, {10,0.75}, {11,0.55},
    {12,0.55}, {13,0.70}, {14,0.70}, {15,0.55},
    {16,1.10}, {17,0.85}, {18,0.55},
}

-- Classic/TacoTip scale, compared against AotcGG 1.1.0-20261229.
-- Slot ids remain separate even for two identical rings or trinkets.
local weights={
 HEAD=1,NECK=.5625,SHOULDER=.75,CHEST=1,ROBE=1,WAIST=.75,LEGS=1,
 FEET=.75,WRIST=.5625,HAND=.75,FINGER=.5625,TRINKET=.5625,CLOAK=.5625,
 WEAPON=1,WEAPONMAINHAND=1,WEAPONOFFHAND=1,SHIELD=1,HOLDABLE=1,
 TWOHWEAPON=2,["2HWEAPON"]=2,RANGED=.3164,RANGEDRIGHT=.3164,THROWN=.3164,RELIC=.3164
}
local function points(level,q,loc)
    local w=weights[loc:gsub("^INVTYPE_","")] or 0
    local scale=1
    if q==5 then q,scale=4,1.3
    elseif q==7 then q,level=3,187.05
    elseif q==0 or q==1 then q,scale=2,.005 end
    local offset,divisor
    if q==4 and level<100 then offset,divisor=.25,1.6275
    elseif q==4 then offset,divisor=26,1.2
    elseif q==3 then offset,divisor=.75,1.8
    elseif q==2 then offset,divisor=8,2
    else return 0,w end
    return math.max(0,math.floor((level-offset)/divisor*w*1.8618*scale)),w
end

function G.signupTip(t,r)
    if r.gsFit then
        t:AddLine(L["GS Classic: %d / ilvl %d"]:format(r.gsScore,r.gsLevel),1,.84,.4)
        if r.gsFit>0 then t:AddLine(L["INNOMINATE rating for the profile: %d"]:format(r.gsFit),.76,.91,.78) end
    else
        t:AddLine(L["Old GS v4: %d. Sign up again to recalculate GS."]:format(r.gsScore),1,.74,.35,true)
    end
    ns.Enchants.tooltip(t,r.gsEnchant)
end

local function now()
    return ns.now and ns.now() or (GetServerTime and GetServerTime()) or time()
end
local function valid(n, limit)
    n = tonumber(n)
    if not n or n ~= n or n < 0 or n > limit or n ~= math.floor(n) then return nil end
    return n
end

local function guildScores()
    if not ns.db or not ns.guildKey then return nil end
    local key = ns.guildKey()
    if not key then return nil end
    ns.db.gs = type(ns.db.gs) == "table" and ns.db.gs or {}
    if type(ns.db.gs[key]) ~= "table" then ns.db.gs[key] = {} end
    return ns.db.gs[key]
end
local function canonical(name)
    if type(name) ~= "string" or name == "" then return nil end
    if ns.Store and ns.Store.canonical then return ns.Store.canonical(name) end
    return name
end
-- Keep the same character's last report across roster rebuilds. Only
-- normalize realm spelling, never substitute a main or another realm.
local indexedScores, reports
local function reportKey(full)
    if type(full) ~= "string" then return end
    local character, realm = full:match("^([^-]+)%-(.+)$")
    if character then return character:lower() .. "-" .. ns.Realms.fold(realm) end
    return full:lower()
end
local function remember(full, entry)
    if type(entry) ~= "table" or entry.formula ~= FORMULA_VERSION or not entry.score then return end
    local key = reportKey(full)
    if not key then return end
    local prev = reports[key]
    if not prev or (tonumber(entry.at) or 0) >= (tonumber(prev.at) or 0) then
        reports[key] = entry
    end
end

local function save(name, score, ilvl, source, profile, at, ench, fit)
    local records, full = guildScores(), canonical(name)
    score, ilvl = valid(score, MAX_SCORE), valid(ilvl, MAX_ILVL)
    if not profiles.known[profile] or not records or not full or not score or score == 0 or not ilvl then return end
    local old, stamp = records[full], at or now()
    if source=="self" and old and old.source=="self" and old.formula==FORMULA_VERSION
        and old.score==score and old.ilvl==ilvl and old.profile==profile and old.ench==ench and old.fit==fit then old.at=stamp; return end
    if source=="inspect" and old and old.formula==FORMULA_VERSION and old.source=="guild"
        and stamp-(old.at or 0)<1800 then return end
    if source=="guild" and old and old.formula == FORMULA_VERSION and old.profile==profile
        and old.fit==fit and old.ench==ench and old.score == score and old.ilvl == ilvl and old.source == source
        and stamp - (tonumber(old.at) or 0) < 120 then return end
    records[full] = { score=score, ilvl=ilvl, at=stamp,
                      source=source, fit=fit, ench=ench, formula=FORMULA_VERSION, profile=profile }
    if indexedScores == records then remember(full, records[full]) end
    G.dataRevision = G.dataRevision + 1
    if ns.Performance.inCombat() then uiPending=true
    elseif ns.notify then ns.notify("stats") end
end
function G.get(name)
    local scores = guildScores()
    local full = canonical(name)
    if not scores or not full then return end
    if indexedScores ~= scores then
        indexedScores, reports = scores, {}
        for savedName, entry in pairs(scores) do remember(savedName, entry) end
    end
    return reports[reportKey(full)]
end
function G.format(name)
    local entry = G.get(name)
    if not entry then return "|cff7e8580-|r" end
    local old = now() - (tonumber(entry.at) or 0) > AGE_DAYS*86400
    return old and ("|cff8e998d~"..entry.score.."|r")
               or ("|cffe4c46b"..entry.score.."|r")
end
function G.tooltip(tip, name)
    local entry = G.get(name)
    if not entry then
        tip:AddLine(L["INNOMINATE GS: no data. Read at login, on signup or in My Characters."], 0.7, 0.7, 0.7, true)
        return
    end
    tip:AddLine(L["GS Classic: %d | average ilvl: %d"]:format(entry.score,entry.ilvl), 0.92, 0.75, 0.36)
    tip:AddLine(L["GS v5 profile: %s"]:format(entry.profile),0.8,0.9,0.8)
    if entry.fit and entry.fit>0 then tip:AddLine(L["INNOMINATE rating for the profile: %d"]:format(entry.fit),.76,.91,.78) end
    ns.Enchants.tooltip(tip,entry.ench)
    local seconds = math.max(0, now() - (tonumber(entry.at) or now()))
    local ago = seconds < 3600 and (math.floor(seconds/60).." min temu")
        or (seconds < 86400 and (math.floor(seconds/3600).." godz. temu"))
        or (math.floor(seconds/86400).." dni temu")
    tip:AddLine("Ostatni odczyt: "..ago..(entry.source=="inspect" and " (inspekcja)" or ""),
        0.6,0.7,0.65)
end

-- Returns item level/quality/type from the WoW item cache. The cache is allowed
-- to be incomplete shortly after login; a partial set never replaces a valid GS.

local function itemData(link)
    if type(link) ~= "string" then return nil end
    local getter = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if type(getter) ~= "function" then return nil end
    local ok, name, _, quality, baseLevel, _, _, _, _, equipLoc = pcall(getter, link)
    -- A few Forever clients expose both APIs; try legacy as a fallback if
    -- the newer entry point is temporarily unavailable.
    if (not ok or not name) and type(GetItemInfo)=="function" and GetItemInfo~=getter then
        ok, name, _, quality, baseLevel, _, _, _, _, equipLoc = pcall(GetItemInfo, link)
    end
    if not ok or not name then
        local id = tonumber(link:match("item:(%d+)"))
        if id and C_Item and type(C_Item.RequestLoadItemDataByID)=="function" then
            pcall(C_Item.RequestLoadItemDataByID, id)
        end
        return nil
    end
    local level = tonumber(baseLevel)
    if not level or level <= 0 or level > MAX_ILVL then return nil end
    if not tonumber(quality) or type(equipLoc)~="string" or equipLoc=="" then return nil end
    return level, tonumber(quality), equipLoc
end


local function scanUnit(unit,selected)
    if type(GetInventoryItemLink) ~= "function" then
        return nil, nil, "Brak API ekwipunku w kliencie gry."
    end
    local profile=selected or profiles.detect(unit)
    local _,class,classID=UnitClass(unit)
    local hunter=classID==3 or class=="HUNTER"
    local grades,values,mods,two={},{},{},{}
    local rated=profile~="UNK"
    local total, weightedLevels, levelWeight, equipped, unknown = 0,0,0,0,0
    for _, spec in ipairs(SLOTS) do
        local slot, weight = spec[1],spec[2]
        local ok,link = pcall(GetInventoryItemLink, unit, slot)
        if not ok then return nil,nil,"Nie mozna odczytac ekwipunku tej postaci." end
        if not link and type(GetInventoryItemID)=="function" then
            local okID,id=pcall(GetInventoryItemID,unit,slot)
            if okID and id and id~=0 then unknown=unknown+1 end
        end
        if link then
            equipped=equipped+1
            local ilvl, quality, equipLoc = itemData(link)
            if not ilvl then
                unknown=unknown+1
            else
                grades[slot]=ns.Enchants.grade(unit,slot,link,equipLoc,profile)
                local value,w=points(ilvl,quality,equipLoc)
                values[slot],two[slot]=value,w==2
                local effective=weight
                if slot==16 and w==2 and not GetInventoryItemLink(unit,17) then effective=weight+.85 end
                local fit,loaded=profiles.factor(link,slot,profile,unit=="player",ilvl*effective)
                if loaded==false then rated=false end
                mods[slot]=math.max(.90,math.min(1.08,fit))
                weightedLevels=weightedLevels + ilvl * effective
                levelWeight=levelWeight + effective
            end
        end
    end
    if unknown>0 then
        return nil,nil,"Wczytuje dane "..unknown.." przedmiotow - sprobuj za chwile."
    end
    if equipped==0 or levelWeight==0 then
        return nil,nil,"Nie znaleziono wyposazenia do obliczen."
    end
    local half=two[17] or (two[16] and values[17]~=nil)
    local adjusted=0
    local function add(slot)
        local value=values[slot]
        if not value then return end
        if slot==16 or slot==17 then
            if hunter then value=value*.3164 end
            if half then value=value*.5 end
        elseif hunter and slot==18 then value=value*5.3224 end
        total=total+value
        adjusted=adjusted+value*mods[slot]
    end
    add(17)
    for _,spec in ipairs(SLOTS) do if spec[1]~=17 then add(spec[1]) end end
    local score=math.floor(total)
    if score<1 then return nil,nil,L["No items that score in GS Classic."] end
    local fit=rated and math.min(MAX_SCORE,math.floor(adjusted+.5)) or 0
    local ilvl=math.floor(weightedLevels/levelWeight+0.5)
    return math.min(MAX_SCORE,score),math.min(MAX_ILVL,ilvl),nil,profile,ns.Enchants.pack(grades),fit
end
G.calculateUnit = scanUnit
function G.calculateOwn() return scanUnit("player") end


local function messageSend(msg)
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return false end
    if not ns.Access.allowed() then return false end
    if not ns.myGuild or not ns.myGuild() then return false end
    if ns.settings and ns.settings.gsShare == false then return false end
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    if not send then return false end
    local ok, result = pcall(send, PREFIX, msg, "GUILD")
    return ok and result~=false and (type(result)~="number" or result==0)
end
-- Separate per-character display preference. No ticker, queries or echoes.
local function specTable()
    local guild=ns.guildKey()
    if not guild or not ns.db then return end
    ns.db.rosterSpecs=ns.db.rosterSpecs or {}
    local all=ns.db.rosterSpecs
    all[guild]=all[guild] or {}
    return all[guild]
end
local function storeSpec(name,code,stamp)
    local db=specTable()
    if not db then return false end
    local old=db[name]
    if old and stamp<old.t then return false end
    db[name]={code=code,t=stamp}
    if old and old.code==code then return false end
    if ns.Roster and ns.Roster.invalidateView then ns.Roster.invalidateView() end
    if ns.Performance.inCombat() then uiPending=true
    elseif ns.notify then ns.notify("stats") end
    return true
end
function G.mySpec()
    local db=specTable()
    local entry=db and db[ns.me()]
    return entry and entry.code or "AUTO"
end
function G.pickSpec(code)
    local me=ns.me()
    if not me or not ns.Store.member(me) or (code~="AUTO" and not profiles.allowed(code)) then return false end
    if code==G.mySpec() then return false end
    local stamp=now()
    if not storeSpec(me,code,stamp) then return false end
    if not messageSend("S1;"..code..";"..stamp) then return true,L["Spec saved only locally."] end
    return true
end

-- One pass over the raid records per config revision, only on demand.
local signupIndex,indexGuild,indexRevision
function G.rosterSpecs(checkpoint)
    local C,guild=ns.Config,ns.guildKey()
    local revision=C.dataRevision()
    if not signupIndex or guild~=indexGuild or revision~=indexRevision then
        local active,latest={},{}
        C.each("E",function(_,e)
            checkpoint()
            if not e.removed and not e.cancelled then active[e.id]=true end
        end)
        C.each("N",function(key,n,id)
            checkpoint()
            if not active[id] or not n.char or not n.gsSpec or n.gsSpec=="UNK" or ns.Raids.isWithdrawn(n) then return end
            local name=canonical(n.char)
            if not name then return end
            local old=latest[name]
            if not old or n.t>old.t or (n.t==old.t and key>old.key) then
                latest[name]={code=n.gsSpec,t=n.t,key=key}
            end
        end)
        signupIndex,indexGuild,indexRevision=latest,guild,revision
    end
    local db,auto=specTable() or {},signupIndex
    return function(m)
        local entry=db[m.name]
        if not entry or entry.code=="AUTO" then entry=auto[m.name] end
        if entry and profiles.forClass(m.class,entry.code) then return profiles.name(entry.code) end
    end
end

-- Signup uses the chosen
-- raid profile without changing the character's normal profile preference.
function G.forSignup(code)
    if not profiles.allowed(code) then return nil,L["Choose a specialization of your class."] end
    if ns.settings and ns.settings.gsShare==false then return nil,L["GS sharing is off. Type /inno gs on."] end
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return nil,L["Turn on data exchange before signing up."] end
    if ns.Performance.inCombat() then return nil,L["Signing up needs a current GS. Try after combat."] end
    profiles.resetCache()
    local score,ilvl,why,_,ench,fit=scanUnit("player",code)
    if not score or score<1 or not ilvl or ilvl<1 then return nil,why or L["Could not recalculate GS."] end
    return score,ilvl,ench,fit
end

function G.recordSignup(item)
    if not item.gsFit then return end
    local prev=G.get(item.char)
    if prev and prev.at and prev.at>item.t then return end
    save(item.char,item.gsScore,item.gsLevel,"signup",item.gsSpec,item.t,item.gsEnchant,item.gsFit)
end

local loginDone,waitingCombat,loginAttempts=false,false,0
-- force: the player asked, so send even an unchanged GS and the stored spec (others may have missed them).
function G.manual(force)
    if ns.Performance.inCombat() then return false,L["GS update is available after combat."] end
    local me=ns.me()
    if not me or not ns.Store.member(me) then return false,L["Waiting for the guild roster."] end
    profiles.resetCache()
    local profile=profiles.detect("player")
    local score,ilvl,why,_,ench,fit=scanUnit("player",profile)
    if not score or score<1 or not ilvl or ilvl<1 then return false,why or L["No GS."] end
    if not guildScores() then return false,L["Waiting for guild data."] end
    save(me,score,ilvl,"self",profile,nil,ench,fit)
    loginDone=true
    local stamp=now()
    local msg=("GS %d / ilvl %d / %s"):format(score,ilvl,profiles.name(profile))
    local wire=table.concat({WIRE_VERSION,score,ilvl,profile,ench,fit},";")
    local key=ns.guildKey()
    ns.db.sentGS=ns.db.sentGS or {}
    ns.db.sentGS[key]=ns.db.sentGS[key] or {}
    local sent=ns.db.sentGS[key]
    if not force and sent[me]==wire then return true,L["%s - no changes."]:format(msg) end
    if not lastSent or stamp-lastSent>=120 then
        if messageSend(wire) then
            local spec=force and (specTable() or {})[me]
            if spec then messageSend("S1;"..spec.code..";"..spec.t) end
            sent[me]=wire
            lastSent=stamp
            return true,L["%s - sent to the guild."]:format(msg)
        end
        return true,L["%s - saved locally."]:format(msg)
    end
    return true,L["%s - local only, sending is limited to once per 120 s."]:format(msg)
end

-- Optional explicit inspection of a nearby guild member. Automatic roster
-- inspection is neither permitted nor reliable; remote results use guild sync.
function G.inspectTarget()
    if inspecting then return false,"Trwa poprzednia inspekcja." end
    if not UnitExists or not UnitExists("target") then
        return false,"Zaznacz czlonka gildii jako cel."
    end
    if InCombatLockdown and InCombatLockdown() then
        return false,"Inspekcja niedostepna podczas walki."
    end
    if type(CanInspect)=="function" and not CanInspect("target",false) then
        return false,"Cel jest poza zasiegiem inspekcji."
    end
    local name=UnitName and UnitName("target")
    local member=name and ns.Store and ns.Store.member and ns.Store.member(name)
    local guid=UnitGUID and UnitGUID("target")
    if not member or not guid then return false,"Wybierz czlonka swojej gildii." end
    if type(NotifyInspect)~="function" then return false,"Klient nie udostepnia inspekcji." end
    inspecting={guid=guid,name=member.name,started=now()}
    local ok=pcall(NotifyInspect,"target")
    if not ok then inspecting=nil; return false,"Nie udalo sie rozpoczac inspekcji." end
    return true,"Inspekcja wyslana. Wynik pojawi sie po wczytaniu ekwipunku."
end

ns.on("CHAT_MSG_ADDON",function(prefix,msg,channel,sender)
    if ns.NetworkControl and not ns.NetworkControl.canReceive() then return end
    if not ns.usable(prefix) or prefix~=PREFIX or not ns.usable(channel)
        or channel~="GUILD" or not ns.usable(sender) or not ns.usable(msg)
        or type(sender)~="string" or type(msg)~="string" then return end
    local m=ns.Store and ns.Store.member and ns.Store.member(sender)
    if not m then return end
    if ns.me and m.name==ns.me() then return end
    if msg:sub(1,3)=="S1;" then
        local code,stamp=msg:match("^S1;(%u%u%u%u?);(%d+)$")
        stamp=tonumber(stamp)
        if stamp and stamp>0 and stamp<=now()+30 and (code=="AUTO" or profiles.forClass(m.class,code)) then
            storeSpec(m.name,code,stamp)
        end
        return
    end
    local ver,score,ilvl,profile,ench,fit=msg:match("^(%d+);(%d+);(%d+);(%u%u%u%u?);([%w_-]+);(%d+)$")
    fit=valid(fit,MAX_SCORE)
    if ver~=WIRE_VERSION or not fit or not ns.Enchants.valid(ench) then return end
    save(m.name,score,ilvl,"guild",profile,nil,ench,fit)
end)

ns.onIfExists("INSPECT_READY",function(guid)
    if not inspecting or not guid or guid~=inspecting.guid then return end
    local name=inspecting.name
    inspecting=nil
    if ns.Performance.inCombat() or not UnitGUID or UnitGUID("target")~=guid then return end
    local score,ilvl,_,profile,ench,fit=scanUnit("target")
    if score and ilvl then save(name,score,ilvl,"inspect",profile,nil,ench,fit) end
end)


local function registerPrefix()
    local reg=C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
    if reg then pcall(reg,PREFIX) end
end
-- One login report per UI session. Do not poll on zoning or gear swaps.
local function loginScan()
    if loginDone then return end
    if ns.Performance.inCombat() then waitingCombat=true;return end
    waitingCombat=false
    loginAttempts=loginAttempts+1
    if ns.Access.allowed() and G.manual() then return end
    if loginAttempts<6 then C_Timer.After(math.min(12,2^loginAttempts),loginScan) end
end
ns.onReady(function()
    registerPrefix()
    C_Timer.After(3,loginScan)
end)
ns.onIfExists("PLAYER_REGEN_ENABLED",function()
    if waitingCombat and not loginDone then waitingCombat=false;C_Timer.After(1,loginScan) end
    if uiPending and ns.notify then uiPending=nil; ns.notify("stats") end
end)

if ns.UI and ns.UI.command then
    ns.UI.command("gs",function(rest)
        local action=(rest or ""):lower():match("^%s*(.-)%s*$")
        if action=="profile" or action:match("^profile%s") then
            local msg=profiles.choose(action:match("^profile%s*(.*)$"))
            ns.print(msg)

        elseif action=="off" or action=="wylacz" then
            ns.settings.gsShare=false
            ns.print("Udostepnianie INNOMINATE GS wylaczone.")
        elseif action=="on" or action=="wlacz" then
            ns.settings.gsShare=true
            ns.print(L["GS sharing on."])
        elseif action=="sync" then
            ns.print(L["Guild-wide sync is off. Use /inno gs or My Characters."])
        elseif action=="inspect" or action=="sprawdz" then
            local ok,msg=G.inspectTarget()
            ns.print(msg, ok and ns.C.ok or ns.C.warn)
        else
            local ok,msg=G.manual(true)
            ns.print(msg,ok and ns.C.ok or ns.C.warn)
        end
    end)
end
