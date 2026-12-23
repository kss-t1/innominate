-- INNOMINATE • manual loot session. No SavedVariables, timers or raid polling.
local _,ns=...
local D=ns.Distribution
local prefix="INNODIST4"
local wire=CreateFrame("Frame")
local bare=ns.Store.bare
local function warn(t) ns.print(t,ns.C.warn) end
local function raid() return IsInRaid and IsInRaid() end
local function channel() return raid() and "RAID" or "PARTY" end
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
local function roster()
    local people,me={},nil
    local n=GetNumGroupMembers()
    for i=1,n do
        local unit=raid() and ("raid"..i) or (i==1 and "player" or "party"..(i-1))
        local guid=UnitGUID(unit)
        local m=guid and ns.Store.memberByGUID(guid)
        local own=UnitIsUnit(unit,"player")
        local name=own and ns.me() or (m and m.name) or (raid() and GetRaidRosterInfo(i)) or (GetUnitName and GetUnitName(unit,true))
        if not ns.usable(name) or not ns.usable(guid) then return end
        if own then me=i end
        local _,class=UnitClass(unit)
        local role=UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit)
        local main=ns.Alts.playerOf(name) or name
        local priority,rank=ns.SoftRes.priority(main)
        people[i]={index=i,unit=unit,guid=guid,name=name,key=bare(main),class=class,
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
local function send(s,body)
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return false end
    if s.test or not IsInGroup() then return false end
    local fn=(C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    local msg=s.id.."|"..body
    if not fn or #msg>250 then return false end
    local ok,res=pcall(fn,prefix,msg,s.channel)
    return ok and res~=false and (type(res)~="number" or res==0)
end
local function publish(s)
    local ids={}
    for i,it in ipairs(s.items) do ids[i]=it.id end
    if not send(s,"B|"..table.concat(ids,",").."|"..(s.title.."   /   "..s.boss):gsub("|",""):sub(1,110)) then return false end
    for i,it in ipairs(s.items) do
        local bits={}
        for k,p in ipairs(s.players) do
            bits[k]=(it.sr[k] and "1" or "0")..(D.canNeed(it,p) and "1" or "0")
        end
        if not send(s,(it.legendary and "L|" or "I|")..i.."|"..table.concat(bits)) then return false end
    end
    return true
end
function D.finish()
    local s=D.s
    if s and s.host and not s.test then send(s,"E") end
    D.hidePopup()
    D.s=nil
    wire:UnregisterEvent("CHAT_MSG_SYSTEM")
    wire:UnregisterEvent("LOOT_SLOT_CLEARED")
    wire:UnregisterEvent("LOOT_CLOSED")
    if D.frame then D.frame:Hide() end
end
function D.start(id)
    if D.s then return D.draw() end
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return warn("Transmisja wyłączona w ustawieniach INNOMINATE.") end
    if not authorized() then return warn("Sesję otwiera lider grupy z funkcją Master Looter.") end
    if InCombatLockdown() then return warn("Poczekaj do zakończenia walki.") end
    local ev=id and ns.Raids.event(id)
    if id and (not ev or ev.cancelled or not ns.Config.compared()) then return warn("Sprawdź wydarzenie i synchronizację gildii.") end
    local players,me=roster()
    if not players then return warn("Brak pełnych danych składu.") end
    local claims,leader={}
    if ev then
        if ns.SoftRes.status(id,ns.me())~="locked" then
            return warn("Przed podziałem zamknij rezerwacje lub poczekaj na start wydarzenia.")
        end
        local groups=ns.EventGroups.players(ev,true)
        local own=groups[players[me].key]
        if not own or own.reserve then return warn("Nie należysz do aktywnej grupy tego wydarzenia.") end
        claims=ns.SoftRes.claimants(id)
        for _,p in ipairs(players) do
            local g=groups[p.key]
            p.eligible=g and not g.reserve and g.group==own.group and g.groupId==own.groupId
            if p.eligible and g.raidLeader then
                if leader then return warn("Niejednoznaczny RL. Sprawdź skład grupy.") end
                leader=p.index
            end
        end
    end
    local s={id=tostring(ns.now())..tostring(math.floor(GetTime()*1000)%100000),host=true,channel=channel(),
        players=players,leader=leader,me=me,choices={},items={},index=1,view="leader",title=ev and ev.title or "Grupa bez rezerwacji",
        boss=(UnitIsDead and UnitIsDead("target") and UnitName("target") or "Łup") }
    for slot=1,GetNumLootItems() do
        local link=GetLootSlotLink(slot)
        local itemID=link and tonumber(link:match("item:(%d+)"))
        local _,_,_,_,quality=GetLootSlotInfo(slot)
        if itemID and (quality or 0)>=(GetLootThreshold and GetLootThreshold() or 2) then
            local it=D.item(itemID)
            it.slot,it.link,it.sr,it.rolls=slot,link,{},{}
            it.legendary=it.legendary or quality==5
            if it.legendary and not s.attendanceRead then
                s.attendanceRead=true
                for _,p in ipairs(players) do p.activity=ns.SoftRes.attendancePercent(p.name) end
            end
            for _,claim in ipairs(not it.legendary and claims[itemID] or {}) do
                for _,p in ipairs(players) do
                    if p.eligible and claim.key==p.key then it.sr[p.index]=true end
                end
            end
            s.items[#s.items+1]=it
        end
    end
    if #s.items==0 then return warn("Otwórz łup bossa. Brak przedmiotów powyżej progu ML.") end
    if #s.items>12 then return warn("Limit sesji testowej to 12 pozycji.") end
    D.s=s
    wire:RegisterEvent("LOOT_CLOSED")
    wire:RegisterEvent("LOOT_SLOT_CLEARED")
    if not publish(s) then D.finish();return warn("Błąd komunikacji. Uruchom sesję ponownie.") end
    D.draw()
end
function D.submit(s)
    if s~=D.s or s.closed then return end
    for i=1,#s.items do if not s.choices[i] then return warn("Wybierz opcję dla każdego przedmiotu.") end end
    local a=table.concat(s.choices)
    if s.host then
        if not D.accept(s,s.players[s.me],a) then return warn("Niedozwolony wybór.") end
        s.view="leader"
    elseif not send(s,"A|"..a) then return warn("Nie wysłano wyborów.") end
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
        if not send(s,"V|"..i.."|"..table.concat(values)) then warn("Nie udało się rozesłać wyników rolla.") end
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
        if not ok then warn("Użyj /roll 1–100 na czacie.") end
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
    if not s.test and (not authorized() or not send(s,"R|"..i.."|"..table.concat(bits))) then return warn("Nie rozpoczęto rolla.") end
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
    if s.rolling==i then stopRoll();s.rolling=nil;s.request=nil end
    if D.popupIndex==i then D.hidePopup() end
    if not s.test then send(s,"D|"..i) end
    D.draw()
end
function D.skip(s)
    if s~=D.s or not s.host or not s.closed or s.pending or s.rolling or s.items[s.index].done then return end
    changed(s,s.index,"Pominięto")
end
function D.award(s,i,player)
    if D.s~=s or not s.host or not s.closed or s.pending or s.rolling then return end
    local it=s.items[i]
    local _,best=D.standings(s,i)
    if not best or best~=player or it.done then return end
    if not s.test and it.legendary and player.index==s.me then
        return warn("Nie możesz przekazać sobie legendy. Zachowaj wynik i poproś innego Master Lootera o wydanie przedmiotu.")
    end
    if s.test then
        changed(s,i,"Test • "..bare(player.name))
        D.victory(s,i,player,it.rolls[player.index])
        return
    end
    if InCombatLockdown() or not authorized() or s.lost or GetLootSlotLink(it.slot)~=it.link then
        return warn("Zmieniło się okno łupu lub uprawnienia. Przydział zatrzymany.")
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
    if not pick or UnitGUID(player.unit)~=player.guid then return warn("Sprawdź odbiorcę i skład grupy.") end
    D.lockRanks(s,i)
    s.pending=i
    it.intended=player
    local ok,res=pcall(GiveMasterLoot,it.slot,pick)
    if not ok or res==false then s.pending=nil; it.intended=nil; warn("Klient odrzucił przydział.") end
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
        return warn("Nie wysłano wyniku. Sprawdź komunikację.")
    end
    it.verify=nil
    it.done=bare(p.name)
    D.draw(true)
    D.victory(s,i,p,score)
end
local function packet(from,msg,ch)
    local id,body=msg:match("^(%d+)|(.+)$")
    if not id or ch~=channel() then return end
    local s=D.s
    local csv,title=body:match("^B|([%d,]+)|(.*)$")
    if csv then
        if (s and (s.host or s.test)) or not ns.Access.allowed() then return end
        local u=master()
        if not u or not UnitIsGroupLeader(u) or UnitIsUnit(u,"player") then return end
        local gm=ns.Store.memberByGUID(UnitGUID(u))
        if not gm or not ns.Realms.same(gm.name,from) then return end
        if s and D.frame then D.hidePopup(); D.frame:Hide() end
        local people,me=roster()
        if not people then return end
        local t={id=id,owner=from,channel=ch,players=people,me=me,title=title:gsub("|",""),items={},choices={},view="player",received=0}
        for number in csv:gmatch("%d+") do
            if #t.items>=12 or #number>8 then return end
            local it=D.item(tonumber(number)); it.sr={};it.rolls={}
            t.items[#t.items+1]=it
        end
        if #t.items>0 then D.s=t end
        return
    end
    if not s or s.test or s.id~=id or s.channel~=ch then return end
    if s.host then
        local a=body:match("^A|([SNGP]+)$")
        if not a or s.closed then return end
        local p=find(s,from)
        if p and UnitGUID(p.unit)==p.guid and D.accept(s,p,a) then
            if s.view=="leader" and s.counter then
                s.counter:SetText("|cffffd476Odpowiedzi   "..D.responses(s).." / "..#s.players)
            end
        end
        return
    end
    if not ns.Realms.same(from,s.owner) then return end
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
        if s.received==#s.items then D.draw() end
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
        if s.items[i] then s.items[i].done="Zakończono"; if s.request==i then s.request=nil end; D.draw(true) end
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
    if not s.rolling then stopRoll();results(s,i) end
    D.draw(true)
    D.refreshPopup(s,i)
end
local register=(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
if register then pcall(register,prefix) end
wire:RegisterEvent("CHAT_MSG_ADDON")
wire:SetScript("OnEvent",function(_,e,a,b,c,d)
    if e=="CHAT_MSG_ADDON" then
        if ns.usable(a) and a==prefix and ns.usable(b) and ns.usable(c) and ns.usable(d)
            and (not ns.NetworkControl or ns.NetworkControl.canReceive()) then packet(d,b,c) end
        return
    end
    local s=D.s
    if not s or s.test then return end
    if e=="CHAT_MSG_SYSTEM" and s.rolling and ns.usable(a) then systemRoll(s,a)
    elseif e=="LOOT_CLOSED" then s.lost=true;D.draw(true)
    elseif e=="LOOT_SLOT_CLEARED" then
        for i,it in ipairs(s.items) do
            if it.slot==a and not it.done then
                if s.pending==i then
                    s.pending=nil
                    it.verify=it.intended
                    it.intended=nil
                end
                changed(s,i,"Slot opróżniony")
            end
        end
    end
end)
