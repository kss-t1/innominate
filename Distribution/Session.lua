-- INNOMINATE • event-driven loot session. No SavedVariables, timers or raid polling.
local _,ns=...
local D=ns.Distribution
local prefix="INNODIST4"
local wire=CreateFrame("Frame")
local bare=ns.Store.bare
local function warn(t) ns.print(t,ns.C.warn) end
local function raid() return IsInRaid and IsInRaid() end
local function channel()
    if LE_PARTY_CATEGORY_INSTANCE and LE_PARTY_CATEGORY_HOME and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
        and not IsInGroup(LE_PARTY_CATEGORY_HOME) then return "INSTANCE_CHAT" end
    return raid() and "RAID" or "PARTY"
end
local function master()
    local fn=(C_PartyInfo and C_PartyInfo.GetLootMethod) or GetLootMethod
    if not fn then return end
    local method,partyID,raidID=fn()
    if method~="master" and method~=((Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter) or 2) then return end
    if raid() and raidID and raidID>0 then return "raid"..raidID end
    if partyID==0 then return "player" end
    if partyID and partyID>0 then return "party"..partyID end
    if IsMasterLooter and IsMasterLooter() then return "player" end
end
local function authorized()
    local u=master()
    return u and UnitIsUnit(u,"player") and UnitIsGroupLeader("player") and ns.Access.allowed()
end
-- Forever: the surname may be UnitName's second return, separated
-- by a space in the guild roster and by a dash in unit APIs.
local function textName(v)
    if ns.usable(v) and type(v)=="string" and v~="" then return v end
end
local function normalized(v)
    v=textName(v)
    if not v then return "" end
    return (v:lower():gsub("^%s+",""):gsub("[%s%-]+$",""):gsub("%s+"," "))
end
local function unitNames(unit,member,own,i)
    local guild=member and textName(member.name)
    local first,last
    if UnitName then first,last=UnitName(unit) end
    first,last=textName(first),textName(last)
    local joined=first
    if first and last and not first:find(" ",1,true) and not last:find("%d") and
        (not GetRealmName or normalized(last)~=normalized(GetRealmName())) then joined=first.." "..last end
    local row=raid() and GetRaidRosterInfo and textName(GetRaidRosterInfo(i))
    local api=GetUnitName and textName(GetUnitName(unit,true))
    local name=guild or (own and textName(ns.me())) or row or joined or api
    if not name then return end
    local full=normalized(bare(name))
    if not full:find(" ",1,true) then
        for _,v in ipairs({row or "",joined or ""}) do
            local expanded=normalized(bare(v))
            if expanded:find(" ",1,true) and expanded:match("^%S+")==full then
                full=expanded
                if not guild then name=v end
                break
            end
        end
    end
    return name,full
end
local function roster()
    local people,me={},nil
    local n=GetNumGroupMembers()
    for i=1,n do
        local unit=raid() and ("raid"..i) or (i==1 and "player" or "party"..(i-1))
        local guid=UnitGUID(unit)
        if not ns.usable(guid) then return end
        local m=ns.Store.memberByGUID(guid)
        local own=UnitIsUnit(unit,"player")
        local name,full=unitNames(unit,m,own,i)
        if not ns.usable(name) or not ns.usable(guid) then return end
        if own then me=i end
        local _,class=UnitClass(unit)
        local role=UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit)
        local main=ns.Alts.playerOf(name) or name
        local priority,rank=ns.SoftRes.priority(main)
        people[i]={index=i,unit=unit,guid=guid,name=name,full=full,key=bare(main),class=class,
            priority=priority,rank=rank,role=({TANK="T",HEALER="H",DAMAGER="D"})[role] or (m and m.tag and m.tag.role) or "?"}
    end
    if me then
        -- Party indices are relative to the local character. Give every client the same order.
        local own=people[me]
        table.sort(people,function(a,b)return a.guid<b.guid end)
        for i,p in ipairs(people) do p.index=i end
        return people,own.index
    end
end
local function find(s,name)
    if type(name)~="string" then return end
    local hit
    for _,p in ipairs(s.players) do
        if ns.Realms.same(name,p.name) then
            if hit then return end
            hit=p
        end
    end
    return hit
end
-- Use a unique roster identity for addon traffic. Never infer a loot
-- recipient from a partial name: GiveMasterLoot keeps its strict lookup.
local function senderPlayer(players,raw)
    local name=normalized(raw)
    if name=="" then return end
    local base=normalized(bare(raw))
    local hit
    for _,p in ipairs(players) do
        local full=p.full or normalized(bare(p.name))
        local first=full:match("^%S+")
        local dashed=full:gsub(" ","-")
        local matches=name==full or name==dashed or base==full or name==first
            or name:sub(1,#dashed+1)==dashed.."-"
        if not matches and first and name:sub(1,#first+1)==first.."-" then
            local suffix=name:sub(#first+2)
            matches=suffix:find("%d") or suffix=="realm" or (GetRealmName and suffix==normalized(GetRealmName()))
                or (ns.realm and suffix==normalized(ns.realm()))
        end
        if matches then
            if hit then return end
            hit=p
        end
    end
    return hit
end
local function ownerPacket(s,from)
    if from==s.owner then return true end
    local p=senderPlayer(s.players,from)
    return p and p.guid==s.ownerGUID and UnitGUID(p.unit)==p.guid
end
local function send(s,body,target)
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return false end
    if s.test or not IsInGroup() then return false end
    local fn=(C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    local msg=s.id.."|"..body
    if not fn or #msg>250 then return false end
    local ok,res
    if target then ok,res=pcall(fn,prefix,msg,"WHISPER",target)
    else ok,res=pcall(fn,prefix,msg,s.channel) end
    local codes=Enum and Enum.SendAddonMessageResult
    return ok and res~=false and (type(res)~="number" or res==0 or (codes and res==codes.Success))
end
-- A single compact repair frame for common raids. Same session ID, order
-- and eligibility as the original packets. Older clients ignore K.
local alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local function packMask(bits)
    return ((bits..string.rep("0",(6-#bits%6)%6)):gsub("......",function(b)
        local n=tonumber(b,2)+1
        return alphabet:sub(n,n)
    end))
end
local function unpackMask(encoded)
    return (encoded:gsub(".",function(c)
        local v=alphabet:find(c,1,true)-1
        local b=""
        for j=1,6 do b=(v%2==1 and "1" or "0")..b;v=math.floor(v/2) end
        return b
    end))
end
local lastRx="Brak transmisji od RL"
local registered="brak API"
function D.status()
    local s=D.s
    local net=(ns.NetworkControl and not ns.NetworkControl.canReceive()) and "WSTRZYMANA" or "wlaczona"
    ns.print("Loot beta36 | siec: "..net.." | prefiks: "..registered.." | "..channel())
    ns.print("Odbior: "..lastRx)
    if not s then return ns.print("Brak sesji. RL: /inno loot scan przy otwartym lupie.") end
    if s.test then return ns.print("Test lokalny. Wpisz /inno loot stop.") end
    if s.host then
        ns.print(s.srInfo or "Sesja bez SoftRes.")
        ns.print("RL: okna innych "..(s.opened or 0).."/"..(#s.players-1)..", "..D.responses(s).."/"..#s.players.." odpowiedzi. "..((s.lost or s.changedLoot) and "Nieaktualna lista. Otworz lup i wybierz nowy skan." or s.closed and "Wybory zamkniete." or "Wybory otwarte. /inno loot resend"))
    else
        ns.print("Gracz: "..s.received.."/"..#s.items.." przedmiotow. "..(s.received==#s.items and "Pokaz okno: /inno loot" or "Popros RL o /inno loot resend"))
    end
end
local function publish(s,target)
    local ids,all={},{}
    for i,it in ipairs(s.items) do ids[i]=it.id end
    if not send(s,"B|"..table.concat(ids,",").."|"..(s.title.."   /   "..s.boss):gsub("|",""):sub(1,110),target) then return false end
    for i,it in ipairs(s.items) do
        local bits={}
        for k,p in ipairs(s.players) do
            bits[k]=(it.sr[k] and "1" or "0")..(D.canUse(it,p) and "1" or "0")
        end
        all[i]=(it.legendary and "1" or "0")..table.concat(bits)
        if not send(s,(it.legendary and "L|" or "I|")..i.."|"..table.concat(bits),target) then return false end
    end
    if target then return true end
    local csv=table.concat(ids,",")
    local compact="K|"..#s.players.."|"..csv.."|"..packMask(table.concat(all))
    s.publishCount=(s.publishCount or 0)+1
    local version=s.publishCount
    C_Timer.After(1.5,function()
        if D.s~=s or s.closed or s.lost or s.publishCount~=version or InCombatLockdown() or not authorized() then return end
        for _,it in ipairs(s.items) do if it.done then return end end
        if #compact+#s.id+1<=250 then
            if not send(s,compact) then warn("Nie wyslano kopii. W razie potrzeby /inno loot resend.") end
        end
    end)
    return true
end
local function stale(s)
    return s and s.host and not s.test and (s.lost or s.changedLoot)
end
function D.restartScan()
    local s=D.s
    if not stale(s) or s.pending or s.rolling then return warn("Sprawdz aktywna sesje i przydzial.") end
    if not authorized() or InCombatLockdown() or GetNumLootItems()<1 then return warn("Otworz lup jako RL i ML po walce.") end
    local votes=D.responses(s)
    ns.UI.confirm("Lup zmieniony lub otwarty ponownie. Zakonczyc stara sesje i wybrac raid od nowa? Utracisz odpowiedzi: "..votes..".",function()
        if D.s~=s or s.pending or s.rolling or not authorized() or InCombatLockdown() or GetNumLootItems()<1 then return end
        if votes~=D.responses(s) then return warn("Zmienila sie liczba odpowiedzi. Sprawdz glosy i ponow skan.") end
        D.finish()
        D.scanRaidLoot()
    end)
end
function D.resend()
    local s=D.s
    if stale(s) then return D.restartScan() end
    if not s or s.test or not s.host or s.closed or s.lost or not authorized() then
        return warn("Ponawianie wymaga otwartego lupu i aktywnych wyborow RL.")
    end
    if s.nextSend and GetTime()<s.nextSend then return warn("Odczekaj 3 sekundy.") end
    local current=roster()
    if not current or #current~=#s.players then return warn("Sprawdz sklad i rozpocznij nowa sesje.") end
    for i,p in ipairs(current) do
        if p.guid~=s.players[i].guid then return warn("Zmieniony sklad. Rozpocznij nowa sesje.") end
    end
    for _,it in ipairs(s.items) do
        if it.done or GetLootSlotLink(it.slot)~=it.link then return warn("Lup ulegl zmianie. Rozpocznij nowa sesje.") end
    end
    s.nextSend=GetTime()+3
    if not publish(s) then return warn("Nie udalo sie ponowic transmisji. Sprawdz ustawienia sieci.") end
    ns.print("Ponowiono wysylke okien. Zachowano glosy.")
    D.draw()
end
local scanButton,scanMenu,scanOptions,lootOpen
local function scanLabel()
    if scanButton then
        scanButton.label:SetText(stale(D.s) and "RL: Nowy skan" or D.s and "RL: Wyslij ponownie" or "RL: Skanuj lup / SoftRes")
    end
end
function D.finish()
    local s=D.s
    if s and s.host and not s.test then send(s,"E") end
    D.hidePopup()
    D.s=nil
    scanLabel()
    wire:UnregisterEvent("CHAT_MSG_SYSTEM")
    wire:UnregisterEvent("LOOT_SLOT_CLEARED")

    if D.frame then D.frame:Hide() end
end
local function slotItem(slot)
    local link=GetLootSlotLink(slot)
    local id=link and tonumber(link:match("item:(%d+)"))
    if not id then return end
    local _,_,_,fourth,quality=GetLootSlotInfo(slot)
    if type(quality)~="number" then quality=fourth end
    if type(quality)=="number" and quality>=(GetLootThreshold and GetLootThreshold() or 2) then
        return id,link,quality
    end
end
local prompt="INNOMINATE_LOOT_START"
local generation=0
local pendingScan
local function cancelScan()
    if pendingScan then pendingScan:Cancel(); pendingScan=nil end
end
StaticPopupDialogs[prompt]={
    text="INNOMINATE   •   Rozpoczac podzial lupu bez SoftRes?\nZ SR anuluj i wybierz raid przez RL: Skanuj lup lub zakladke SoftRes.",
    button1="Bez SR",button2=CANCEL or "Anuluj",timeout=0,hideOnEscape=true,
    OnAccept=function(_,token)
        if token==generation and not D.s then D.start() end
    end,
}
function D.autoScan()
    return not (ns.db and ns.db.manualRaidLoot)
end
function D.toggleScan()
    if not ns.db then return end
    ns.db.manualRaidLoot=D.autoScan()
    if not D.autoScan() and raid() then
        cancelScan()
        generation=generation+1
        if scanMenu and scanMenu.items==scanOptions then scanMenu:Hide() end
    end
    ns.print(D.autoScan() and "Auto: po otwarciu lupu pojawi sie wybor raidu." or "Reczny: kliknij RL: Skanuj lup / SoftRes.")
end
local function opened(token)
    if raid() and not D.autoScan() then return end
    if token~=generation or InCombatLockdown() or not IsInGroup() or not authorized() then return end
    if D.s and not (D.s.host and D.s.lost) then return end
    for i=1,GetNumLootItems() do
        if slotItem(i) then
            if D.s then
                D.draw()
                warn("Lup ponownie otwarty. Kliknij RL: Nowy skan.")
            elseif raid() then D.scanRaidLoot()
            elseif not StaticPopup_Show(prompt,nil,nil,token) then warn("Uzyj /inno loot.") end
            return
        end
    end
end
function D.start(id)
    StaticPopup_Hide(prompt)
    if D.s then return D.draw() end
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return warn("Transmisja wylaczona w ustawieniach INNOMINATE.") end
    if not authorized() then return warn("Sesje otwiera lider grupy z funkcja Master Looter.") end
    if InCombatLockdown() then return warn("Poczekaj do zakonczenia walki.") end
    local ev=id and ns.Raids.event(id)
    if id and (not ev or ev.cancelled or not ns.Config.compared()) then return warn("Sprawdz wydarzenie i synchronizacje gildii.") end
    local players,me=roster()
    if not players then return warn("Brak pelnych danych skladu.") end
    local claims,leader,groupLabel,owners={},nil,nil,{}
    if ev then
        local final=ns.Config.item(ns.Config.finalKey(id))
        if (final and final.final) or ns.Raids.stateOf(ev)=="ended" then return warn("Rajd zakonczony lub zatwierdzony.") end
        if not ns.SoftRes.isLocked(ev) then
            return warn("Przed podzialem zamknij rezerwacje lub poczekaj na start wydarzenia.")
        end
        local groups=ns.EventGroups.players(ev,true)
        -- Match the guild account (including linked alts) within this
        -- event. A short or duplicated name cannot claim another player's SR.
        local byGuid,byFull={},{}
        for key,g in pairs(groups) do
            local member=ns.Store.member(g.player or key)
            if member and member.guid then byGuid[member.guid]=key end
            local full=normalized(key)
            if byFull[full]==nil then byFull[full]=key else byFull[full]=false end
        end
        for _,p in ipairs(players) do
            local key=byGuid[p.guid] or byFull[normalized(p.key)] or byFull[p.full]
            if key then
                if owners[key]~=nil then
                    owners[key]=false
                else
                    owners[key]=p
                end
                p.key=key
            end
        end
        local own=groups[players[me].key]
        if not own or own.reserve then return warn("Nie nalezysz do aktywnej grupy tego wydarzenia.") end
        groupLabel=own.group
        claims=ns.SoftRes.claimants(id,ev,groups)
        for _,p in ipairs(players) do
            local g=groups[p.key]
            p.eligible=g and not g.reserve and g.group==own.group and g.groupId==own.groupId
            if p.eligible and g.raidLeader then
                if leader then return warn("Niejednoznaczny RL. Sprawdz sklad grupy.") end
                leader=p.index
            end
        end
    end
    local s={id=tostring(ns.now())..tostring(math.floor(GetTime()*1000)%100000),host=true,channel=channel(),
        players=players,leader=leader,me=me,choices={},items={},index=1,view="leader",title=ev and ev.title or "Grupa bez rezerwacji",
        boss=(UnitIsDead and UnitIsDead("target") and UnitName("target") or "Lup") }
    for slot=1,GetNumLootItems() do
        local itemID,link,quality=slotItem(slot)
        if itemID then
            local it=D.item(itemID)
            it.slot,it.link,it.sr,it.rolls=slot,link,{},{}
            it.legendary=it.legendary or quality==5
            if it.legendary and not s.attendanceRead then
                s.attendanceRead=true
                for _,p in ipairs(players) do p.activity=ns.SoftRes.attendancePercent(p.name) end
            end
            for _,claim in ipairs(not it.legendary and claims[itemID] or {}) do
                local p=owners[claim.key]
                if p==false then
                    -- Two linked characters present: use the actual signup GUID only.
                    local registeredChar=ns.Store.member(claim.char)
                    if registeredChar and registeredChar.guid then
                        for _,candidate in ipairs(players) do
                            if candidate.key==claim.key and candidate.guid==registeredChar.guid then p=candidate;break end
                        end
                    end
                end
                if p and p.eligible then it.sr[p.index]=true end
            end
            s.items[#s.items+1]=it
        end
    end
    if #s.items==0 then return warn("Otworz lup bossa. Brak przedmiotow powyzej progu ML.") end
    if #s.items>12 then return warn("Limit sesji testowej to 12 pozycji.") end
    D.s=s
    scanLabel()

    wire:RegisterEvent("LOOT_SLOT_CLEARED")
    if not publish(s) then D.finish();return warn("Blad komunikacji. Uruchom sesje ponownie.") end
    if ev then
        local hits,seen=0,{}
        for _,it in ipairs(s.items) do
            if not seen[it.id] then
                seen[it.id]=true
                for _ in pairs(it.sr) do hits=hits+1 end
            end
        end
        s.srInfo=("SoftRes: %s / %s - pasujace rezerwacje: %d"):format(ev.title,groupLabel or "Grupa",hits)
        ns.print(s.srInfo)
    end
    D.draw()
end
-- Explicit fallback independent of the delayed automatic popup.
local function manualScan(id,choose)
    if not raid() or not UnitIsGroupLeader("player") then return warn("Tylko lider raidu moze skanowac lup.") end
    if InCombatLockdown() then return warn("Poczekaj do zakonczenia walki.") end
    if not ns.Access.allowed() then return warn("Wymagany dostep gildyjny INNOMINATE.") end
    if not authorized() then return warn("Ustaw lidera raidu jako Master Lootera.") end
    if GetNumLootItems()<1 then return warn("Otworz okno lupu bossa i ponow skan.") end
    local s=D.s
    if stale(s) then return D.restartScan() end
    if s then
        if s.test or not s.host or s.closed or s.lost then
            D.draw()
            return warn("Zakoncz poprzednia sesje przed skanem (/inno loot stop).")
        end
        return D.resend()
    end
    generation=generation+1
    StaticPopup_Hide(prompt)
    if not choose then return D.start(id) end
    local token=generation
    local options={}
    local function run(eventId)
        if token~=generation then return warn("Okno lupu zmienilo sie. Ponow skan.") end
        manualScan(eventId,false)
    end
    -- Only build full signup views when a raid is selected in D.start.
    local candidates={}
    local now=ns.now()
    ns.Config.each("E",function(_,ev)
        if ev.removed or ev.cancelled or ev.at+ev.dur*60<=now or not ns.SoftRes.isLocked(ev,ev) then return end
        local f=ns.Config.item(ns.Config.finalKey(ev.id))
        if not (f and f.final) then candidates[#candidates+1]=ev end
    end)
    table.sort(candidates,function(a,b) return a.at<b.at or (a.at==b.at and a.id<b.id) end)
    for _,ev in ipairs(candidates) do
            local eventId=ev.id
            local own=ns.EventGroups.players(ev,false)[bare(ns.Alts.playerOf(ns.me()) or ns.me())]
            local active=own and not own.reserve
            options[#options+1]={label="SR: "..ev.title.." / "..ns.Time.format(ev.at).." / "..(active and own.group or "Poza skladem"),
                disabled=not active, onClick=function() run(eventId) end}
    end
    options[#options+1]={label="Wyslij bez SoftRes",onClick=function() run(nil) end}
    scanOptions=options
    scanMenu=ns.UI.actionMenu(scanButton or UIParent,"Podzial lupu - wybierz raid",options)
end
function D.scanRaidLoot()
    manualScan(nil,true)
end
local function placeScan(b)
    b:ClearAllPoints()
    local pos=ns.db and ns.db.lootScanPos
    if pos and tonumber(pos.x) and tonumber(pos.y) then
        b:SetPoint("CENTER",UIParent,"CENTER",pos.x,pos.y)
    elseif LootFrame and LootFrame:IsShown() then
        b:SetPoint("BOTTOM",LootFrame,"TOP",0,5)
    else
        b:SetPoint("TOP",UIParent,"TOP",0,-55)
    end
end
function D.resetScan()
    if ns.db then ns.db.lootScanPos=nil end
    if scanButton then placeScan(scanButton) end
end
local function showScan()
    if not scanButton then
        local b=ns.Skin.button(UIParent,"",208,32,"primary")
        b:SetFrameStrata("DIALOG")
        b:SetMovable(true)
        b:SetClampedToScreen(true)
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart",function(self)
            self.dragging=true
            self:StartMoving()
        end)
        local function stop(self)
            if not self.dragging then return end
            self.dragging=nil
            self:StopMovingOrSizing()
            local x,y=self:GetCenter()
            local cx,cy=UIParent:GetCenter()
            if ns.db and x and y then ns.db.lootScanPos={x=x-cx,y=y-cy} end
        end
        b:SetScript("OnDragStop",stop)
        b:HookScript("OnHide",stop)
        b:SetScript("OnClick",D.scanRaidLoot)
        b:HookScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_BOTTOM")
            GameTooltip:SetText("INNOMINATE - Need / Greed / Pass")
            GameTooltip:AddLine("Kliknij: wybierz raid z SR lub wyslij bez SR. Przeciagnij lewym przyciskiem.",1,1,1)
            GameTooltip:AddLine("W aktywnej sesji ponawia wysylke bez kasowania glosow.",1,1,1)
            GameTooltip:Show()
        end)
        b:HookScript("OnLeave",function() GameTooltip:Hide() end)
        scanButton=b
    end
    if not scanButton:IsShown() or not scanButton.placed then
        placeScan(scanButton)
        scanButton.placed=true
    end
    scanLabel()
    scanButton:Show()
end
function D.submit(s)
    if s~=D.s or s.closed then return end
    for i=1,#s.items do if not s.choices[i] then return warn("Wybierz opcje dla kazdego przedmiotu.") end end
    local a=table.concat(s.choices)
    if s.host then
        if not D.accept(s,s.players[s.me],a) then return warn("Niedozwolony wybor.") end
        s.view="leader"
    elseif not send(s,"A|"..a,s.direct and s.owner or nil) then return warn("Nie wyslano wyborow.") end
    s.submitted=true
    D.draw()
end
function D.closeVotes(s)
    if not s.host or s~=D.s or s.closed then return end
    s.closed=true
    if not s.test then send(s,"C") end
    D.draw()
end
local function stopRoll()
    wire:UnregisterEvent("CHAT_MSG_SYSTEM")
end
-- Publish a single complete result sheet per round, never a polling stream.
local function results(s,i)
    local it=s.items[i]
    if s.rolling or it.published then return end
    it.published=true
    if not s.test then
        local values={}
        for n=1,#s.players do values[n]=("%03d"):format(it.rolls[n] or 0) end
        if not send(s,"V|"..i.."|"..table.concat(values)) then warn("Nie udalo sie rozeslac wynikow rolla.") end
    end
end
function D.throw(s,i)
    if s~=D.s or s.request~=i then return end
    s.request=nil
    if s.test then
        D.record(s,s.me,94)
        results(s,i)
    else
        local ok=pcall(RandomRoll,1,100)
        if not ok then warn("Uzyj /roll 1–100 na czacie.") end
    end
    D.draw(true)
    D.refreshPopup(s,i)
end
function D.roll(s)
    if s~=D.s or not s.host or not s.closed or s.rolling then return end
    local i=s.index
    local it=s.items[i]
    local _,winner,rows=D.standings(s,i)
    if it.done or winner or #rows<2 then return end
    local bits={}
    for j=1,#s.players do bits[j]="0" end
    for _,r in ipairs(rows) do bits[r.p.index]="1" end
    if not s.test and (not authorized() or not send(s,"R|"..i.."|"..table.concat(bits))) then return warn("Nie rozpoczeto rolla.") end
    D.lockRanks(s,i); it.pool,it.rolls,s.rolling={}, {},i
    for _,r in ipairs(rows) do it.pool[r.p.index]=true end
    s.request=it.pool[s.me] and i or nil
    s.latest=i
    it.published=nil
    if s.test then
        for k,r in ipairs(rows) do
            if r.p.index~=s.me then D.record(s,r.p.index,math.max(1,89-k)) end
        end
        results(s,i)
    else
        wire:RegisterEvent("CHAT_MSG_SYSTEM")
    end
    D.draw()
    D.showRoll(s,i)
end
function D.retryRoll(s)
    if not s.rolling or (not s.test and not authorized()) then return end
    local i,request=s.rolling,s.request
    s.index=i
    s.rolling=nil
    s.request=nil
    D.roll(s)
    if not s.rolling and not s.test then
        -- A failed retry must not invalidate a pending roll.
        s.rolling,s.request=i,request
    end
end
local function changed(s,i,state)
    s.items[i].done=state
    if not s.closed and s.host and not s.test then s.changedLoot=true;scanLabel() end
    if s.rolling==i then stopRoll();s.rolling=nil;s.request=nil end
    if D.popupIndex==i then D.hidePopup() end
    if not s.test then send(s,"D|"..i) end
    D.draw()
end
function D.skip(s)
    if s~=D.s or not s.host or not s.closed or s.pending or s.rolling or s.items[s.index].done then return end
    changed(s,s.index,"Pominieto")
end
function D.award(s,i,player)
    if D.s~=s or not s.host or not s.closed or s.pending or s.rolling then return end
    local it=s.items[i]
    local _,best=D.standings(s,i)
    if not best or best~=player or it.done then return end
    if not s.test and it.legendary and player.index==s.me then
        return warn("Nie mozesz przekazac sobie legendy. Zachowaj wynik i popros innego Master Lootera o wydanie przedmiotu.")
    end
    if s.test then
        changed(s,i,"Test • "..bare(player.name))
        D.victory(s,i,player,it.rolls[player.index])
        return
    end
    if InCombatLockdown() or not authorized() or s.lost or GetLootSlotLink(it.slot)~=it.link then
        return warn("Zmienilo sie okno lupu lub uprawnienia. Przydzial zatrzymany.")
    end
    if not GetMasterLootCandidate or not GiveMasterLoot then return warn("Brak funkcji Master Loot w kliencie.") end
    local pick
    for k=1,40 do
        local name=GetMasterLootCandidate(it.slot,k)
        if name and find(s,name)==player then
            if pick then return warn("Niejednoznaczny odbiorca.") end
            pick=k
        end
    end
    if not pick or UnitGUID(player.unit)~=player.guid then return warn("Sprawdz odbiorce i sklad grupy.") end
    D.lockRanks(s,i)
    s.pending=i
    it.intended=player
    local ok,res=pcall(GiveMasterLoot,it.slot,pick)
    if not ok or res==false then s.pending=nil; it.intended=nil; warn("Klient odrzucil przydzial.") end
    D.draw()
end
-- A cleared slot alone does not prove the recipient. This is a notice only.
function D.announceWinner(s,i)
    if s~=D.s or not s.host or s.test or not authorized() then return end
    local it=s.items[i]
    local p=it and it.verify
    if not p then return end
    local score=it.rolls[p.index]
    if not send(s,"W|"..i.."|"..p.index.."|"..(score or 0)) then
        return warn("Nie wyslano wyniku. Sprawdz komunikacje.")
    end
    it.verify=nil
    it.done=bare(p.name)
    D.draw(true)
    D.victory(s,i,p,score)
end
-- A participant can request a private retransmission from the raid leader.
-- Accept only the current leader/ML and roster members of the active session.
local requestAt=-100
function D.request()
    if not raid() or UnitIsGroupLeader("player") or InCombatLockdown() or not ns.Access.allowed() then
        return warn("Prosba tylko dla uczestnika raidu po walce.")
    end
    if D.s and (D.s.test or D.s.host) then return warn("Zakoncz test lub wlasna sesje.") end
    if GetTime()-requestAt<5 then return warn("Odczekaj 5 sekund.") end
    for i=1,GetNumGroupMembers() do
        local u="raid"..i
        if UnitIsGroupLeader(u) then
            local gm=ns.Store.memberByGUID(UnitGUID(u))
            local name=gm and bare(gm.name) or (GetUnitName and GetUnitName(u,true)) or UnitName(u)
            if not ns.usable(name) then break end
            requestAt=GetTime()
            if send({id="0"},"Q",name) then
                return ns.print("Poproszono RL o okno lupu. Brak okna? /inno loot status")
            end
            return warn("Nie wyslano prosby. Sprawdz transmisje.")
        end
    end
    warn("Nie wykryto lidera raidu.")
end
local function received(s)
    D.draw()
    if not s.ack and D.frame and D.frame:IsShown() then
        s.ack=send(s,"H",s.owner)
    end
end
local function packet(from,msg,ch)
    local id,body=msg:match("^(%d+)|(.+)$")
    if not id then return end
    local s=D.s
    local direct=ch=="WHISPER"
    if direct and s and s.host and not s.test then
        if not raid() or s.channel~=channel() then return end
        local p=senderPlayer(s.players,from)
        if not p or UnitGUID(p.unit)~=p.guid or p.index==s.me then return end
        if body=="H" and id==s.id then
            if not p.opened then
                p.opened=true
                s.opened=(s.opened or 0)+1
                if not s.closed and s.view=="leader" and s.openCounter then s.openCounter:SetText("Okna innych: "..s.opened.." / "..(#s.players-1)) end
            end
            return
        end
        if id=="0" and body=="Q" then
            if s.closed or stale(s) or InCombatLockdown() or not authorized() then return end
            if p.lastQuery and GetTime()-p.lastQuery<5 then return end
            p.lastQuery=GetTime()
            if #s.players~=GetNumGroupMembers() then return end
            for _,member in ipairs(s.players) do if UnitGUID(member.unit)~=member.guid then return end end
            for _,it in ipairs(s.items) do if it.done or GetLootSlotLink(it.slot)~=it.link then return end end
            if not publish(s,from) then warn("Blad wysylki prywatnej do "..from) end
            return
        end
        if not body:match("^A|[SNGP]+$") then return end
        ch=channel()
    elseif direct then
        if not raid() or not body:match("^[BIL]|") then return end
        ch=channel()
    end
    if ch~=channel() then lastRx="Inny kanal: "..tostring(ch);return end
    if body:sub(1,2)=="K|" then
        if s and (s.host or s.test or (s.id==id and (s.closed or s.received==#s.items))) then return end
        local count,csv,encoded=body:match("^K|(%d+)|([%d,]+)|([%w_%-]+)$")
        count=tonumber(count)
        if not count or count<1 or count>40 or count~=GetNumGroupMembers() then lastRx="Rozny rozmiar grupy";return end
        local n=0
        for num in csv:gmatch("%d+") do
            if #num>8 or tonumber(num)<1 then return end
            n=n+1
        end
        local width=2*count+1
        if n<1 or n>12 or #encoded~=math.ceil(n*width/6) then return end
        if not s or s.id~=id then
            packet(from,id.."|B|"..csv.."|Podzial lupu",ch)
            s=D.s
        end
        if not s or s.id~=id or not ownerPacket(s,from) or #s.items~=n or #s.players~=count then return end
        local bits=unpackMask(encoded)
        for i,it in ipairs(s.items) do
            if not it.received then
                local pos=(i-1)*width+1
                packet(from,id.."|"..(bits:sub(pos,pos)=="1" and "L" or "I").."|"..i.."|"..bits:sub(pos+1,pos+width-1),ch)
            end
        end
        return
    end
    local csv,title=body:match("^B|([%d,]+)|(.*)$")
    if csv then
        if s and (s.host or s.test) then if s.test then warn("Trwa test solo. /inno loot stop, potem /inno loot request.") end;return end
        lastRx="Start od "..from
        if not ns.Access.allowed() then lastRx="Brak dostepu gildyjnego";return end
        local u=master()
        if raid() and (not u or not UnitIsGroupLeader(u)) and GetRaidRosterInfo then
            for i=1,GetNumGroupMembers() do
                local ml=select(11,GetRaidRosterInfo(i))
                if (ml==true or ml==1) and UnitIsGroupLeader("raid"..i) then u="raid"..i;break end
            end
        end
        if not u or not UnitIsGroupLeader(u) then lastRx="Nie wykryto RL jako Master Lootera";return end
        if UnitIsUnit(u,"player") then return end
        local guid=UnitGUID(u)
        if not ns.usable(guid) then lastRx="Brak GUID lidera";return end
        local gm=ns.Store.memberByGUID(guid)
        local people,me=roster()
        if not people then lastRx="Niepelny sklad";return warn("Niepelny sklad. Popros RL o ponowienie wysylki.") end
        local sender=senderPlayer(people,from)
        if not sender or sender.guid~=guid or UnitGUID(sender.unit)~=guid then
            lastRx="Nadawca nie pasuje jednoznacznie do RL: "..from
            return
        end
        local known=not gm and ns.Store.member(sender.name)
        if not gm and not (known and known.guid==guid) and (not UnitIsInMyGuild or not UnitIsInMyGuild(u)) then
            return warn("Nie potwierdzono gildii RL. Sprawdz liste gildii i popros o ponowienie.")
        end
        if s and s.id==id and s.ownerGUID==guid then
            if direct then s.direct=true end
            if not s.closed and not s.submitted and s.received==#s.items then received(s) end
            return
        end
        if s and D.frame then D.hidePopup(); D.frame:Hide() end
        local t={id=id,direct=direct,ownerGUID=guid,owner=from,channel=ch,players=people,me=me,title=title:gsub("|",""),items={},choices={},view="player",received=0}
        for number in csv:gmatch("%d+") do
            if #t.items>=12 or #number>8 then return end
            local it=D.item(tonumber(number)); it.sr={};it.rolls={}
            t.items[#t.items+1]=it
        end
        if #t.items>0 then
            D.s=t
            C_Timer.After(3,function()
                if D.s==t and not t.closed and t.received<#t.items then
                    warn(("Niepelny lup (%d/%d). Kliknij Gracz w Przypisz swoj lup lub /inno loot request."):format(t.received,#t.items))
                end
            end)
        end
        return
    end
    if not s or s.test or s.id~=id or s.channel~=ch then
        if not s and body:match("^[IL]|") and lastRx=="Brak transmisji od RL" then lastRx="Dane przedmiotu bez startu. /inno loot request" end
        return
    end
    if s.host then
        local a=body:match("^A|([SNGP]+)$")
        if not a or s.closed then return end
        local p=senderPlayer(s.players,from)
        if p and UnitGUID(p.unit)==p.guid and D.accept(s,p,a) then
            if s.view=="leader" and s.counter then
                s.counter:SetText("|cffffd476Odpowiedzi   "..D.responses(s).." / "..#s.players)
                if not s.voteRefresh then
                    s.voteRefresh=true
                    C_Timer.After(0.25,function()
                        s.voteRefresh=nil
                        if D.s==s and not s.closed and s.view=="leader" then D.draw(true) end
                    end)
                end
            end
        end
        return
    end
    if not ownerPacket(s,from) then return end
    if body=="E" then D.finish();return end
    if body=="C" then s.closed=true;D.draw(true);return end
    local pos,who,score=body:match("^W|(%d+)|(%d+)|(%d+)$")
    if pos then
        local k,n,val=tonumber(pos),tonumber(who),tonumber(score)
        local item,p=s.items[k],s.players[n]
        if item and item.done and not item.announced and p and val<=100 and (val==0 or not item.published or item.rolls[n]==val) then
            item.announced=true
            item.done=bare(p.name)
            D.draw(true)
            D.victory(s,k,p,val>0 and val or nil)
        end
        return
    end
    local ri,values=body:match("^V|(%d+)|(%d+)$")
    if ri then
        local k=tonumber(ri)
        local item=s.items[k]
        if not item or not item.pool or item.done or #values~=3*#s.players then return end
        local rolls={}
        for n=1,#s.players do
            local v=tonumber(values:sub(3*n-2,3*n))
            if item.pool[n] then
                if v<1 or v>100 then return end
                rolls[n]=v
            end
        end
        item.rolls=rolls
        item.published=true
        if s.request==k then s.request=nil end
        D.draw(true)
        D.refreshPopup(s,k)
        return
    end
    local op,idx,mask=body:match("^([ILR])|(%d+)|([01]+)$")
    local i=tonumber(idx)
    local it=i and s.items[i]
    if (op=="I" or op=="L") and it and not it.received and #mask==2*#s.players then
        it.legendary=op=="L"
        for k=1,#s.players do if mask:sub(2*k-1,2*k-1)=="1" then it.sr[k]=true end end
        it.allowed=mask:sub(2*s.me,2*s.me)=="1"
        it.received=true
        s.received=s.received+1
        if s.received==#s.items then lastRx="Komplet danych od "..from;received(s) end
    elseif op=="R" and it and not it.done and #mask==#s.players then
        s.closed=true
        it.pool,it.rolls,it.published={},{},nil
        for n=1,#s.players do if mask:sub(n,n)=="1" then it.pool[n]=true end end
        s.request=it.pool[s.me] and i or nil
        s.latest=i
        D.draw(true)
        if s.request then D.showRoll(s,i) else D.refreshPopup(s,i) end
    elseif body:match("^D|%d+$") then
        i=tonumber(body:sub(3))
        if D.popupIndex==i then D.hidePopup() end
        if s.items[i] then s.items[i].done="Zakonczono"; if s.request==i then s.request=nil end; D.draw(true) end
    end
end
local function systemRoll(s,msg)
    local fmt=RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
    local pat=fmt:gsub("%%[1-4]%$","%%"):gsub("([%(%)%.%-%+%?%*%[%]%^%$])","%%%1"):gsub("%%s","(.+)"):gsub("%%d","(%%d+)")
    local name,num,lo,hi=msg:match("^"..pat.."$")
    if lo~="1" or hi~="100" then return end
    local p=find(s,name)
    if not p or UnitGUID(p.unit)~=p.guid then return end
    local i=s.rolling
    if not s.items[i].pool[p.index] or s.items[i].rolls[p.index] then return end
    D.record(s,p.index,tonumber(num))
    if p.index==s.me then s.request=nil end
    -- Record every roll immediately, coalesce only intermediate UI rebuilds.
    if not s.rolling then
        s.rollRefresh=nil
        stopRoll()
        results(s,i)
        D.draw(true)
        D.refreshPopup(s,i)
    elseif not s.rollRefresh then
        local ticket={}
        s.rollRefresh=ticket
        C_Timer.After(0.1,function()
            if s.rollRefresh~=ticket then return end
            s.rollRefresh=nil
            if D.s==s and s.rolling==i then
                D.draw(true)
                D.refreshPopup(s,i)
            end
        end)
    end
end
local register=(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
if register then
    local ok,result=pcall(register,prefix)
    registered=ok and tostring(result) or "blad"
end
wire:RegisterEvent("LOOT_OPENED")
wire:RegisterEvent("LOOT_CLOSED")
wire:RegisterEvent("CHAT_MSG_ADDON")
wire:SetScript("OnEvent",function(_,e,a,b,c,d)
    if e=="LOOT_OPENED" then
        generation=generation+1
        if not IsInGroup() or not UnitIsGroupLeader("player") then return end
        cancelScan()
        lootOpen=true
        if raid() then
            if not authorized() then return end
            -- Button visibility never requires a loot slot read.
            showScan()
            if stale(D.s) then D.draw(true);return end
            if not D.autoScan() or InCombatLockdown() then return end
        end
        local token=generation
        local function check()
            if token~=generation or not lootOpen then return end
            pendingScan=nil
            opened(token)
        end
        if C_Timer.NewTimer then pendingScan=C_Timer.NewTimer(0.15,check)
        else C_Timer.After(0.15,check) end
        return
    elseif e=="LOOT_CLOSED" then
        cancelScan()
        lootOpen=false
        wire:UnregisterEvent("LOOT_SLOT_CLEARED")
        if scanMenu and scanMenu.items==scanOptions then scanMenu:Hide() end
        scanMenu,scanOptions=nil,nil
        if scanButton then scanButton:Hide() end
        generation=generation+1
        StaticPopup_Hide(prompt)
        if D.s and D.s.host and not D.s.test and not D.s.lost then
            D.s.lost=true
            warn("Zamknieto lup WoW. Zakoncz sesje i otworz lup ponownie przed nowym skanem.")
            D.draw(true)
        end
        return
    end
    if e=="CHAT_MSG_ADDON" then
        if ns.usable(a) and a==prefix and ns.usable(b) and ns.usable(c) and ns.usable(d) then
            if ns.NetworkControl and not ns.NetworkControl.canReceive() then
                if b:match("^%d+|B|") then lastRx="Transmisja wstrzymana";warn("Odbior lupu wstrzymany. Wlacz transmisje lub otworz panel INNOMINATE i popros RL o ponowienie.") end
                return
            end
            local ok,err=pcall(packet,d,b,c)
            if not ok then
                lastRx="Blad odbioru: "..tostring(err):sub(1,180)
                warn(lastRx)
            end
        end
        return
    end
    local s=D.s
    if not s or s.test then return end
    if e=="CHAT_MSG_SYSTEM" and s.rolling and ns.usable(a) then systemRoll(s,a)

    elseif e=="LOOT_SLOT_CLEARED" then
        for i,it in ipairs(s.items) do
            if it.slot==a and not it.done then
                if s.pending==i then
                    s.pending=nil
                    it.verify=it.intended
                    it.intended=nil
                end
                changed(s,i,"Slot oprozniony")
            end
        end
    end
end)
