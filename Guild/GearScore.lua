
--[[
INNOMINATE  /  GearScore v3                                  WoW Forever
Dokumentacja i pełny kod modułu Guild/GearScore.lua z wersji 1.14.0-beta12

Plik działa w ramach addona INNOMINATE. Wymaga jego przestrzeni nazw ns,
obsługi zdarzeń, bazy gildii i API WoW. Do przeczytania wystarczy edytor
tekstu. Przy instalacji ręcznej zmień nazwę na GearScore.lua i zastąp
plik w Innominate/Guild. Nie ładuj obu kopii, bo zdarzenia zarejestrują się dwukrotnie.

01  Co oznacza wynik
GS mierzy założony sprzęt według skali gildii. Gra dostarcza dane o przedmiotach.
Wagi i mnożniki ustala ten moduł. Wyników nie należy porównywać 1 do 1 z innymi
addonami. Nie ma osobnych punktów za enchanty, bonusy zestawów, statystyki,
klasę, specjalizację ani BiS. Moduł nie określa minimum GS na rajd.

02  Dwa wyniki z jednego skanu
L = poziom przedmiotu (ilvl), w = waga slotu, q = współczynnik jakości.
GS = zaokrąglenie sumy wszystkich L × w × q × 1,35, maksymalnie 10 000.
Średni ilvl = zaokrąglenie sumy L × w podzielonej przez sumę zajętych wag.
Jakość i 1,35 wpływają tylko na GS. Puste sloty nie zwiększają mianownika.
Oba wyniki są zaokrąglane dopiero na końcu przez floor(x + 0,5).

Przykład kontrolny dla trzech przedmiotów o ilvl 60
  niebieski napierśnik    60 × 1,20 × 1,00 × 1,35 =  97,200
  zielony pierścień       60 × 0,55 × 0,88 × 1,35 =  39,204
  epicka broń 2H          60 × 1,95 × 1,12 × 1,35 = 176,904
  razem                                            313,308 → 313 GS
  średni ilvl             (72 + 33 + 117) / 3,70 = 60
W beta11 ten zestaw dawał 236 GS przy standardowym układzie API.
Przy prawidłowym rozpoznaniu 2H oraz jednakowej jakości i ilvl broń 2H daje tyle samo co dwie zajęte ręce.
Pusta druga ręka przy broni 1H nie otrzymuje punktów.
]]
-- INNOMINATE GearScore (standalone, original calculation).
-- Copyright-independent implementation: does not require or call Gearscore_Forever.
-- Uses public equipment/item-level APIs. NOT numerically equivalent to another
-- addon's proprietary GearScore formula; all guild peers must run this revision.
-- Records are self-reported, cached locally, and are not proof of item ownership.
local _, ns = ...
local G = {}
ns.GS = G
G.dataRevision = 0

local PREFIX = "InnominateGS"
local WIRE_VERSION = "3"     -- reject packets from earlier Gearscore_Forever bridge
local FORMULA_VERSION = 3   -- old cached GS values are not comparable
local MAX_SCORE, MAX_ILVL = 10000, 999
local AGE_DAYS = 7
local MIN_SEND_INTERVAL, REANNOUNCE = 120, 1800
local lastSent, lastRequest = 0, 0
local lastReportedScore, lastReportedIlvl
local queued, pendingForce, pendingCombat = false, false, false
local retryCount = 0
local sendQueued = false
local queueOwn
local inspecting

-- Deliberately simple, auditable original score:
-- sum(itemLevel * slotWeight * qualityFactor * 1.35), rounded to integer.
-- Missing slots give 0; two-hand weapon fills the weight of both hand slots.
-- Necks, rings and trinkets receive lower weights than chest/legs/weapons.
-- There is no hardcoded item database and no dependency on Gearscore_Forever.

--[[
03  SLOTS — pary {numer slotu w WoW, waga}
  1 głowa 1,00       2 szyja 0,55       3 ramiona 0,80
  5 klatka 1,20      6 pas 0,75         7 nogi 1,10
  8 stopy 0,75       9 nadgarstki 0,55 10 dłonie 0,75
 11 i 12 pierścienie po 0,55           13 i 14 trinkety po 0,70
 15 plecy 0,55      16 główna ręka 1,10  17 druga ręka 0,85
 18 broń dystansowa lub relikt 0,55
Koszula (4) i tabard (19) są pominięte. Wyjątek dla 2H opisuje scanUnit.
]]
local SLOTS = {
    {1,1.00}, {2,0.55}, {3,0.80}, {5,1.20}, {6,0.75},
    {7,1.10}, {8,0.75}, {9,0.55}, {10,0.75}, {11,0.55},
    {12,0.55}, {13,0.70}, {14,0.70}, {15,0.55},
    {16,1.10}, {17,0.85}, {18,0.55},
}

--[[
04  QUALITY — identyfikatory jakości z API gry
0 szary, 1 biały, 2 zielony, 3 niebieski, 4 epicki, 5 legendarny,
6 artefakt, 7 dziedziczony. Brak jakości daje kod 1, nieznany kod daje
mnożnik 1,00. Współczynniki są zapisane poniżej w składni Lua.
]]
local QUALITY = { [0]=0.65, [1]=0.76, [2]=0.88, [3]=1.00,
                  [4]=1.12, [5]=1.20, [6]=1.20, [7]=1.12 }
local TWO_HAND_TYPES = { INVTYPE_2HWEAPON=true }

local function now()
    return ns.now and ns.now() or (GetServerTime and GetServerTime()) or time()
end
local function valid(n, limit)
    n = tonumber(n)
    if not n or n ~= n or n < 0 or n > limit or n ~= math.floor(n) then return nil end
    return n
end

--[[
05  Pamięć wyników
Klucz to gildia i ujednolicona nazwa postaci. Rekord zawiera GS, średni ilvl,
czas lokalnego zapisu, źródło (self, guild lub inspect) oraz wersję wzoru.
Identyczny raport z tego samego źródła w ciągu 120 s nie odświeża rekordu.
Zmiana zwiększa dataRevision i powiadamia interfejs. G.get pomija stare
wersje wzoru. Zmieniając skalę, należy zmienić również wersję komunikatów.

Roster i grupy używają G.format. Po ponad 7 dniach pojawia się szare ~,
bez kasowania wyniku. Ranking pobiera score i at przez G.get. Wiersz zapisu
w Raids/TabRaids.lua odczytuje GS zapisanej postaci przez get(name), a rangę
może pobrać z maina. Ten wiersz drukuje liczbę bez znacznika ~.
]]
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
local function save(name, score, ilvl, source)
    local records, full = guildScores(), canonical(name)
    score, ilvl = valid(score, MAX_SCORE), valid(ilvl, MAX_ILVL)
    if not records or not full or not score or score == 0 or not ilvl then return end
    local old, stamp = records[full], now()
    if old and old.formula == FORMULA_VERSION
        and old.score == score and old.ilvl == ilvl and old.source == source
        and stamp - (tonumber(old.at) or 0) < 120 then return end
    records[full] = { score=score, ilvl=ilvl, at=stamp,
                      source=source, formula=FORMULA_VERSION }
    G.dataRevision = G.dataRevision + 1
    if ns.notify then ns.notify("stats") end
end
function G.get(name)
    local scores = guildScores()
    local entry = scores and scores[canonical(name)]
    -- Historical v1 values were calculated by a different addon and MUST NOT
    -- appear beside INNOMINATE GS values on a single leaderboard.
    return entry and entry.formula == FORMULA_VERSION and entry or nil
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
        tip:AddLine("INNOMINATE GS: brak danych", 0.7, 0.7, 0.7, true)
        return
    end
    tip:AddLine("INNOMINATE GS: "..entry.score.." | sredni ilvl: "..entry.ilvl, 0.92, 0.75, 0.36)
    local seconds = math.max(0, now() - (tonumber(entry.at) or now()))
    local ago = seconds < 3600 and (math.floor(seconds/60).." min temu")
        or (seconds < 86400 and (math.floor(seconds/3600).." godz. temu"))
        or (math.floor(seconds/86400).." dni temu")
    tip:AddLine("Ostatni odczyt: "..ago..(entry.source=="inspect" and " (inspekcja)" or ""),
        0.6,0.7,0.65)
    tip:AddLine("Wlasny przelicznik INNOMINATE; nie porownuj 1:1 z GearScore Forever.",
        0.55,0.65,0.6,true)
end

-- Returns item level/quality/type from the WoW item cache. The cache is allowed
-- to be incomplete shortly after login; a partial set never replaces a valid GS.

--[[
06  Poprawiony odczyt typu przedmiotu
GetItemInfo zwraca liczbę sztuk na ósmej pozycji i typ wyposażenia na dziewiątej.
pcall dodaje z przodu flagę powodzenia. Obie ścieżki odczytu pomijają teraz
liczbę sztuk, więc INVTYPE_2HWEAPON uruchamia doliczenie wagi drugiej ręki.
Wersja 3 odrzuca starsze raporty i zapisane wyniki, aby nie mieszać skal.
Po aktualizacji całej gildii użyj /innominate gs sync, by zebrać nowe wyniki.

Najpierw pobieramy poziom bazowy. Dodatni szczegółowy ilvl ma pierwszeństwo.
Poziom spoza (0, 999] oznacza brak prawidłowych danych. Gdy klient nie zna
przedmiotu, moduł próbuje zlecić pobranie jego danych według ID.
]]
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
    local detailed = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
    if type(detailed)=="function" then
        local worked, actual = pcall(detailed, link)
        if worked and tonumber(actual) and tonumber(actual)>0 then level=tonumber(actual) end
    end
    if not level or level <= 0 or level > MAX_ILVL then return nil end
    return level, tonumber(quality) or 1, equipLoc
end


--[[
07  Skan wyposażenia
Brak linku oznacza pusty slot. Link bez danych blokuje cały wynik, aby nie
zapisać zaniżonego GS. Dla INVTYPE_2HWEAPON w slocie 16 dodatkowe 0,85
przysługuje tylko po udanym odczycie potwierdzającym pusty slot 17.
G.calculateUnit(unit) zwraca GS i ilvl lub nil, nil i opis problemu.
]]
local function scanUnit(unit)
    if type(GetInventoryItemLink) ~= "function" then
        return nil, nil, "Brak API ekwipunku w kliencie gry."
    end
    local total, weightedLevels, levelWeight, equipped, unknown = 0,0,0,0,0
    for _, spec in ipairs(SLOTS) do
        local slot, weight = spec[1],spec[2]
        local ok,link = pcall(GetInventoryItemLink, unit, slot)
        if not ok then return nil,nil,"Nie mozna odczytac ekwipunku tej postaci." end
        if link then
            equipped=equipped+1
            local ilvl, quality, equipLoc = itemData(link)
            if not ilvl then
                unknown=unknown+1
            else
                local factor=QUALITY[quality] or 1
                local effective=weight
                if slot==16 and TWO_HAND_TYPES[equipLoc] then
                    -- No off-hand item in this setup: two-hand item takes its
                    -- weight. Avoid artificially penalising 2H weapon builds.
                    local okOff, hasOff = pcall(GetInventoryItemLink, unit, 17)
                    if okOff and not hasOff then effective=effective+0.85 end
                end
                total=total + ilvl * effective * factor * 1.35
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
    local score=math.floor(total+0.5)
    local ilvl=math.floor(weightedLevels/levelWeight+0.5)
    return math.min(MAX_SCORE,score),math.min(MAX_ILVL,ilvl)
end
G.calculateUnit = scanUnit
function G.calculateOwn() return scanUnit("player") end

--[[
08  Wysyłka i odświeżenie własnej postaci
Wynik zapisujemy lokalnie po znalezieniu postaci w spisie gildii. Na kanał
addonów GUILD trafia komunikat o prefiksie InnominateGS, np. 3;313;60.
Treść zawiera wersję protokołu, GS i średni ilvl. Nie zawiera listy sprzętu.
Zwykle obowiązuje 120 s przerwy między raportami. Zmieniony wynik w tym
oknie może zostać wysłany później. Po 1800 s można ponowić niezmieniony
raport. Polecenie on zeruje lastSent. Wyłączenie wysyłki nie kasuje danych.
]]

local function messageSend(msg)
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return false end
    if not ns.Access.allowed() then return false end
    if not ns.myGuild or not ns.myGuild() then return false end
    if ns.settings and ns.settings.gsShare == false then return false end
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    if not send then return false end
    local ok, result = pcall(send, PREFIX, msg, "GUILD")
    return ok and result~=false
end
function G.refreshSelf(force)
    if ns.NetworkControl and ns.NetworkControl.sleepBackground() then return false end
    if not ns.Access.allowed() then return false end
    if ns.Performance.inCombat() then
        pendingCombat = true
        pendingForce = pendingForce or force == true
        return false, "GS zostanie przeliczony po walce."
    end
    local score, ilvl, errorText = G.calculateOwn()
    if not score or score==0 or not ilvl then return false, errorText or "Brak danych GS." end
    local me=ns.me and ns.me()
    local mine=me and ns.Store and ns.Store.member and ns.Store.member(me)
    if not mine then return false,"Czekam na pelny spis gildii." end
    save(mine.name,score,ilvl,"self")
    local stamp=now()
    local changed=score~=lastReportedScore or ilvl~=lastReportedIlvl
    if ns.settings and ns.settings.gsShare~=false
        and (changed or force or stamp-lastSent>=REANNOUNCE) then
        if stamp-lastSent >= MIN_SEND_INTERVAL then
            if messageSend(WIRE_VERSION..";"..score..";"..ilvl) then
                lastSent=stamp
                lastReportedScore,lastReportedIlvl=score,ilvl
            end
        elseif changed and not sendQueued and C_Timer and C_Timer.After then
            -- A new score inside the broadcast cooldown is sent later,
            -- not held until the next 30-minute heartbeat.
            sendQueued=true
            ns.Performance.after("Timer GearScore:213", MIN_SEND_INTERVAL-(stamp-lastSent)+1,function()
                sendQueued=false
                if ns.settings and ns.settings.gsShare~=false then queueOwn(1) end
            end)
        end
    end
    return true,score,ilvl
end


--[[
09  Kolejka
Wiele zdarzeń może skorzystać z jednego zaplanowanego przeliczenia.
Walka odkłada pracę. Po nieudanym odświeżeniu kolejka przewiduje do trzech
ponowień z kolejnymi opóźnieniami 8, 16 i 24 s.
]]
queueOwn = function(delay, force, retry)
    if ns.NetworkControl and ns.NetworkControl.sleepBackground() then return end
    pendingForce = pendingForce or force == true
    if not retry then retryCount = 0 end
    if ns.Performance.inCombat() then pendingCombat = true; return end
    if queued or not (C_Timer and C_Timer.After) then return end
    queued = true
    ns.Performance.after("Timer GearScore:229", delay or 3, function()
        queued = false
        if not ns.Access.allowed() then pendingForce=false; pendingCombat=false; return end
        if ns.Performance.inCombat() then pendingCombat=true; return end
        pendingCombat = false
        local requested = pendingForce
        pendingForce = false
        local ok = G.refreshSelf(requested)
        if not ok and retryCount < 3 then
            retryCount=retryCount+1
            queueOwn(8*retryCount, requested, true)
        end
    end)
end

--[[
10  Inspekcja i odbiór raportów
Inspekcja dotyczy wybranego członka gildii. INSPECT_READY musi odpowiadać
zapamiętanemu GUID, a cel musi pozostać ten sam. Zapis jest lokalny.
W tej wersji brak limitu czasu oczekiwania na INSPECT_READY.
Raport gildyjny pochodzi od nadawcy rozpoznanego w spisie. Moduł sprawdza
format i zakres liczb, lecz nie weryfikuje zdalnie posiadania przedmiotów.
Q to prośba o raport. Odpowiedzi są rozłożone w czasie, by ograniczyć ruch.
]]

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
    if msg=="Q" then
        if C_Timer and C_Timer.After then
            ns.Performance.after("Timer GearScore:277", 2+math.random()*12,function() queueOwn(1,true) end)
        end
        return
    end
    local ver,score,ilvl=msg:match("^(%d+);(%d+);(%d+)$")
    if ver~=WIRE_VERSION then return end
    if ns.me and m.name==ns.me() then return end
    save(m.name,score,ilvl,"guild")
end)

ns.onIfExists("INSPECT_READY",function(guid)
    if not inspecting or not guid or guid~=inspecting.guid then return end
    local name=inspecting.name
    inspecting=nil
    if ns.Performance.inCombat() or not UnitGUID or UnitGUID("target")~=guid then return end
    local score,ilvl=scanUnit("target")
    if score and ilvl then save(name,score,ilvl,"inspect") end
end)


--[[
11  Kiedy system pracuje
Po gotowości addona pierwszy skan jest planowany po około 8 s. Później
co 30 min uruchamia się kolejka z losowym opóźnieniem 1–46 s. Zmiana
sprzętu planuje skan po 3 s. Po walce zaległy skan czeka 3–6 s.
Nie ma skanowania wszystkich graczy w każdej klatce.
]]
local function registerPrefix()
    local reg=C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
    if reg then pcall(reg,PREFIX) end
end
ns.onReady(function()
    registerPrefix()
    if C_Timer and C_Timer.After then
        ns.Performance.after("Timer GearScore:303", 7,function() queueOwn(1) end)
    end
    if C_Timer and C_Timer.NewTicker then
        ns.Performance.ticker("Timer GearScore:306", 1800,function() queueOwn(1+math.random()*45) end)
    end
end)
ns.onIfExists("PLAYER_EQUIPMENT_CHANGED",function() queueOwn(3) end)
ns.onIfExists("PLAYER_REGEN_ENABLED",function()
    if pendingCombat then queueOwn(3+math.random()*3, pendingForce) end
end)


--[[
12  Komendy
/innominate gs          przelicz własny wynik i pokaż średni ilvl
/innominate gs on       włącz udostępnianie i spróbuj wysłać raport
/innominate gs off      wyłącz wysyłanie raportów i próśb Q
/innominate gs sync     poproś gildię o raporty, najwyżej raz na 10 min
/innominate gs inspect  sprawdź zaznaczonego członka gildii w zasięgu
]]
if ns.UI and ns.UI.command then
    ns.UI.command("gs",function(rest)
        local action=(rest or ""):lower():match("^%s*(.-)%s*$")
        if action=="off" or action=="wylacz" then
            ns.settings.gsShare=false
            ns.print("Udostepnianie INNOMINATE GS wylaczone.")
        elseif action=="on" or action=="wlacz" then
            ns.settings.gsShare=true
            lastSent=0
            local ok,a=G.refreshSelf(true)
            ns.print(ok and ("Udostepnianie GS wlaczone ("..a..").") or tostring(a))
        elseif action=="sync" then
            local stamp=now()
            if stamp-lastRequest < 600 then
                ns.print("Prosbe o GS mozna wyslac najwyzej raz na 10 minut.", ns.C.warn)
                return
            end
            if messageSend("Q") then
                lastRequest=stamp
                ns.print("Wyslano prosbe o GS do graczy z INNOMINATE.")
            else
                ns.print("Nie mozna wyslac prosby o GS.",ns.C.warn)
            end
        elseif action=="inspect" or action=="sprawdz" then
            local ok,msg=G.inspectTarget()
            ns.print(msg, ok and ns.C.ok or ns.C.warn)
        else
            local ok,score,ilvl=G.refreshSelf(false)
            if ok then
                ns.print("Twoj INNOMINATE GS: "..score.." (sredni ilvl "..ilvl..") | /innominate gs sync, on/off, inspect")
            else
                ns.print(tostring(score),ns.C.warn)
            end
        end
    end)
end
