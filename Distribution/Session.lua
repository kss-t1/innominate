-- INNOMINATE • event-driven loot session. No SavedVariables, timers or raid polling.
local _,ns=...
local L=ns.L
local D=ns.Distribution
local prefix="INNODIST4"
local wire=CreateFrame("Frame")
local bare=ns.Store.bare
local function warn(t) ns.print(t,ns.C.warn) end
local function raid() return IsInRaid and IsInRaid() end
local function party()
    if raid() or not IsInGroup() then return false end
    local n=GetNumGroupMembers()
    return n>=2 and n<=5
end
local function grouped() return raid() or party() end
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
        local compact=full:gsub(" ","")
        local matches=name==compact or normalized(bare(raw))==compact or name==full or name==dashed or base==full or name==first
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
-- Active loot is independent of background guild synchronization.
local function disabled()
    return ns.settings and ns.settings.disableAllTransfers==true
end
local function send(s,body,target)
    if disabled() then return false end
    if s.test or not IsInGroup() or (s.party and (not party() or s.channel~=channel())) then return false end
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
local lastRx
local registered
function D.status()
    local s=D.s
    local net=disabled() and L["PAUSED"] or L["on"]
    ns.print(L["Loot | network: %s | prefix: %s | %s"]:format(net,L[registered or "no API"],channel()))
    if party() then
        local u=master()
        ns.print(L["Party: %d | ML: %s | ML is the leader: %s"]:format(GetNumGroupMembers(),u and UnitName(u) or L["none"],(u and UnitIsGroupLeader(u)) and L["yes"] or L["no"]))
    end
    ns.print(L["Receiving: %s"]:format(lastRx or L["No transmission from the RL"]))
    if not s then return ns.print(L["No session. RL: /inno loot scan with the loot open."]) end
    if s.test then return ns.print(L["Local test. Type /inno loot stop."]) end
    if s.host then
        ns.print(s.srInfo or L["Session without SoftRes."])
        ns.print(L["RL: others' windows %d/%d, %d/%d answers. %s"]:format(s.opened or 0,#s.players-1,D.responses(s),#s.players,(s.lost or s.changedLoot) and L["Outdated list. Open the loot and choose a new scan."] or s.closed and L["Choices closed."] or L["Choices open. /inno loot resend"]))
    else
        ns.print(L["Player: %d/%d items. %s"]:format(s.received,#s.items,s.received==#s.items and L["Show the window: /inno loot"] or L["Ask the RL for /inno loot resend"]))
    end
end
local function validLoot(s)
    if s.lost or s.changedLoot or GetNumLootItems()<1 then return false end
    for _,it in ipairs(s.items) do
        if it.done or GetLootSlotLink(it.slot)~=it.link then return false end
    end
    return true
end
local function sameGroup(s)
    if #s.players~=GetNumGroupMembers() or s.channel~=channel() then return false end
    local units={}
    for i,p in ipairs(s.players) do
        local guid=UnitGUID(p.unit)
        if not ns.usable(guid) then return false end
        units[guid]=p.unit
    end
    for _,p in ipairs(s.players) do if not units[p.guid] then return false end end
    for _,p in ipairs(s.players) do p.unit=units[p.guid] end
    return true
end
local function publish(s)
    local ids,all={},{}
    for i,it in ipairs(s.items) do
        ids[i]=it.id
        local bits={}
        for k,p in ipairs(s.players) do
            bits[k]=(it.sr[k] and "1" or "0")..(D.canUse(it,p) and "1" or "0")
        end
        all[i]=(it.legendary and "1" or "0")..table.concat(bits)
    end
    local csv=table.concat(ids,",")
    local header="B|"..csv.."|"..(s.title.." / "..s.boss):gsub("|",""):sub(1,100)
    local compact="K|"..#s.players.."|"..csv.."|"..packMask(table.concat(all))
    local frames={header}
    if #compact+#s.id+1<=250 then frames[2]=compact
    else
        for i=1,#all,6 do
            frames[#frames+1]="J|"..#s.players.."|"..i.."|"..packMask(table.concat(all,"",i,math.min(i+5,#all)))
        end
    end
    local function broadcast()
        for _,msg in ipairs(frames) do if not send(s,msg) then return false end end
        return true
    end
    s.publishCount=(s.publishCount or 0)+1
    local version=s.publishCount
    if not broadcast() then return false end
    C_Timer.After(1.5,function()
        if D.s~=s or s.closed or s.publishCount~=version or InCombatLockdown() or not authorized() then return end
        if validLoot(s) and sameGroup(s) and not broadcast() then warn(L["Copy failed. /inno loot resend"]) end
    end)
    return true
end
local function stale(s)
    return s and s.host and not s.test and (s.lost or s.changedLoot)
end
function D.restartScan()
    local s=D.s
    if not stale(s) or s.pending or s.rolling then return warn(L["Check the active session and the award."]) end
    if not authorized() or InCombatLockdown() or GetNumLootItems()<1 then return warn(L["Open the loot as RL and ML after combat."]) end
    local votes=D.responses(s)
    ns.UI.confirm(L["The loot changed or was opened again. End the old session and choose the raid again? Answers lost: %d."]:format(votes),function()
        if D.s~=s or s.pending or s.rolling or not authorized() or InCombatLockdown() or GetNumLootItems()<1 then return end
        if votes~=D.responses(s) then return warn(L["The number of answers changed. Check the votes and scan again."]) end
        D.finish()
        D.scanRaidLoot()
    end)
end
function D.resend()
    local s=D.s
    if stale(s) then return D.restartScan() end
    if not s or s.test or not s.host or s.closed or s.lost or not authorized() then
        return warn(L["Resending needs open loot and the RL's active choices."])
    end
    if s.nextSend and GetTime()<s.nextSend then return warn(L["Wait 3 seconds."]) end
    if not sameGroup(s) then return warn(L["The lineup changed. Start a new session."]) end
    local current=roster()
    if not current or #current~=#s.players then return warn(L["Check the lineup and start a new session."]) end
    for i,p in ipairs(current) do
        if p.guid~=s.players[i].guid then return warn(L["The lineup changed. Start a new session."]) end
    end
    for _,it in ipairs(s.items) do
        if it.done or GetLootSlotLink(it.slot)~=it.link then return warn(L["The loot changed. Start a new session."]) end
    end
    s.nextSend=GetTime()+3
    if not publish(s) then return warn(L["Could not resend. Check the network settings."]) end
    ns.print(L["Windows sent again. Votes kept."])
    D.draw()
end
local scanButton,scanMenu,scanOptions,lootOpen
local function scanLabel()
    if scanButton then
        local role=party() and L["Party: "] or "RL: "
        scanButton.label:SetText(role..(stale(D.s) and L["New scan"] or D.s and L["Send again"] or L["Scan loot / SoftRes"]))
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
local function source(slot)
    if not GetLootSourceInfo then return end
    local ok,guid=pcall(GetLootSourceInfo,slot)
    if not ok then return end
    if ns.usable(guid) and type(guid)=="string" and guid~="" then return guid end
end
local function slotItem(slot)
    local link=GetLootSlotLink(slot)
    local id=link and tonumber(link:match("item:(%d+)"))
    local _,_,_,fourth,quality=GetLootSlotInfo(slot)
    if type(quality)~="number" then quality=fourth end
    if type(quality)=="number" and quality>=(GetLootThreshold and GetLootThreshold() or 2) then
        if not id then
            local kind=GetLootSlotType and GetLootSlotType(slot)
            if kind and kind==(LOOT_SLOT_ITEM or 1) then return nil,nil,nil,true end
            return
        end
        return id,link,quality
    end
end
-- A session with no unfinished item in the open loot belongs to another
-- corpse. Its pending award or roll can no longer complete, so neither counts.
local function leftover(s)
    if not s or s.test then return false end
    if not s.host then return true end
    for slot=1,GetNumLootItems() do
        local link,guid=GetLootSlotLink(slot),source(slot)
        for _,it in ipairs(s.items) do
            if link and not it.done and it.link==link and (not guid or not it.source or guid==it.source) then return false end
        end
    end
    return true
end
local prompt="INNOMINATE_LOOT_START"
local generation=0
local pendingScan
local function cancelScan()
    if pendingScan then pendingScan:Cancel(); pendingScan=nil end
end
StaticPopupDialogs[prompt]={
    text="",button1="",button2="",timeout=0,hideOnEscape=true,
    OnAccept=function(_,token)
        if token==generation and not D.s then D.start() end
    end,
}
local function showPrompt(token)
    local dialog=StaticPopupDialogs[prompt]
    dialog.text=L["INNOMINATE   •   Start the loot distribution without SoftRes?\nFor SR, cancel and choose the raid through RL: Scan loot or the SoftRes tab."]
    dialog.button1=L["Without SR"]
    dialog.button2=CANCEL or L["Cancel"]
    return StaticPopup_Show(prompt,nil,nil,token)
end
function D.autoScan()
    if party() then return not (ns.db and ns.db.manualPartyLoot) end
    return not (ns.db and ns.db.manualRaidLoot)
end
function D.toggleScan()
    if not ns.db then return end
    if party() then ns.db.manualPartyLoot=D.autoScan() else ns.db.manualRaidLoot=D.autoScan() end
    if not D.autoScan() and grouped() then
        cancelScan()
        generation=generation+1
        if scanMenu and scanMenu.items==scanOptions then scanMenu:Hide() end
    end
    ns.print(D.autoScan() and L["Automatic scan on. Open the loot and choose the event."] or L["Automatic scan off. Click Scan loot."])
end
local function opened(token,attempt)
    if grouped() and not D.autoScan() then return end
    if token~=generation or InCombatLockdown() or not IsInGroup() or not authorized() then return end
    for i=1,GetNumLootItems() do
        if slotItem(i) then
            if D.s and not leftover(D.s) then return end
            if grouped() then D.scanRaidLoot()
            elseif not showPrompt(token) then warn(L["Use /inno loot."]) end
            return
        end
    end
    if (attempt or 0)<4 then
        C_Timer.After(0.35,function() opened(token,(attempt or 0)+1) end)
    end
end
function D.start(id)
    StaticPopup_Hide(prompt)
    if D.s then return D.draw() end
    if disabled() then return warn(L["Transmission is off in the INNOMINATE settings."]) end
    if not authorized() then return warn(L["A session is opened by the group leader who is Master Looter."]) end
    if InCombatLockdown() then return warn(L["Wait until combat ends."]) end
    local ev=id and ns.Raids.event(id)
    if id and (not ev or ev.cancelled or not ns.Config.compared()) then return warn(L["Check the event and the guild sync."]) end
    local players,me=roster()
    if not players then return warn(L["Incomplete lineup data."]) end
    local claims,leader,groupLabel,owners={},nil,nil,{}
    if ev then
        local final=ns.Config.item(ns.Config.finalKey(id))
        if (final and final.final) or ns.Raids.stateOf(ev)=="ended" then return warn(L["The raid has ended or been approved."]) end
        if not ns.SoftRes.isLocked(ev) then
            return warn(L["Before distributing, lock reservations or wait for the event to start."])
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
        if not own or own.reserve then return warn(L["You are not in an active group of this event."]) end
        groupLabel=own.group
        claims=ns.SoftRes.claimants(id,ev,groups)
        for _,p in ipairs(players) do
            local g=groups[p.key]
            p.eligible=g and not g.reserve and g.group==own.group and g.groupId==own.groupId
            if p.eligible and g.raidLeader then
                if leader then return warn(L["Ambiguous RL. Check the group lineup."]) end
                leader=p.index
            end
        end
    end
    local s={party=party(),id=tostring(ns.now())..tostring(math.floor(GetTime()*1000)%100000),host=true,channel=channel(),
        players=players,leader=leader,me=me,choices={},items={},index=1,view="leader",title=ev and ev.title or L["Group without reservations"],
        boss=(UnitIsDead and UnitIsDead("target") and UnitName("target") or L["Loot drop"]) }
    for slot=1,GetNumLootItems() do
        local itemID,link,quality,missing=slotItem(slot)
        if missing then return warn(L["WoW gave no link in slot %d. Scan again in a moment."]:format(slot)) end
        if itemID then
            local it=D.item(itemID)
            it.source=source(slot)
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
    if #s.items==0 then return warn(L["Open the boss loot. No items above the ML threshold."]) end
    if #s.items>12 then return warn(L["A session holds at most 12 items."]) end
    D.s=s
    scanLabel()

    wire:RegisterEvent("LOOT_SLOT_CLEARED")
    if not publish(s) then D.finish();return warn(L["Communication error. Start the session again."]) end
    if grouped() then
        C_Timer.After(5,function()
            if D.s==s and not s.closed and not s.opened and #s.players>1 then
                warn(L["Nobody confirmed the window. Check /inno loot status for the RL and a player."])
            end
        end)
    end
    if ev then
        local hits,seen=0,{}
        for _,it in ipairs(s.items) do
            if not seen[it.id] then
                seen[it.id]=true
                for _ in pairs(it.sr) do hits=hits+1 end
            end
        end
        s.srInfo=L["SoftRes: %s / %s - matching reservations: %d"]:format(ev.title,groupLabel or L["Group"],hits)
        ns.print(s.srInfo)
    end
    D.draw()
end
-- Explicit fallback independent of the delayed automatic popup.
local function manualScan(id,choose)
    if not grouped() or not UnitIsGroupLeader("player") then return warn(L["Only the group leader can scan loot."]) end
    if InCombatLockdown() then return warn(L["Wait until combat ends."]) end
    if not ns.Access.allowed() then return warn(L["INNOMINATE guild access is required."]) end
    if not authorized() then return warn(L["Make the group leader the Master Looter."]) end
    if GetNumLootItems()<1 then return warn(L["Open the boss loot window and scan again."]) end
    local s=D.s
    local old=leftover(s)
    if stale(s) and not old then return D.restartScan() end
    if s and not old then
        if s.test or not s.host or s.closed or s.lost then
            D.draw()
            return warn(L["End the previous session before scanning (/inno loot stop)."])
        end
        return D.resend()
    end
    generation=generation+1
    StaticPopup_Hide(prompt)
    if not choose then
        if old then D.finish() end
        return D.start(id)
    end
    local token=generation
    local isParty=party()
    local options={}
    local function run(eventId)
        if token~=generation or isParty~=party() then return warn(L["The loot window changed. Scan again."]) end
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
            options[#options+1]={label="SR: "..ev.title.." / "..ns.Time.format(ev.at).." / "..(active and own.group or L["Not in the lineup"]),
                disabled=not active, onClick=function() run(eventId) end}
    end
    options[#options+1]={label=L["Send without SoftRes"],onClick=function()
        ns.UI.confirm(L["Send the loot WITHOUT reservations? To use SR, cancel, lock changes and choose the raid."],function() run(nil) end)
    end}
    scanOptions=options
    if isParty then
        local drops={}
        for slot=1,GetNumLootItems() do
            local itemID,link=slotItem(slot)
            if itemID then drops[#drops+1]=link end
        end
        scanMenu=D.partyMenu(options,drops)
    else
        scanMenu=ns.UI.actionMenu(scanButton or UIParent,L["Loot distribution - choose the raid"],options)
    end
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
            GameTooltip:AddLine(L["Click: choose a raid with SR or send without SR. Drag with the left button."],1,1,1)
            GameTooltip:AddLine(L["In an active session it resends without deleting votes."],1,1,1)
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
    for i=1,#s.items do if not s.choices[i] then return warn(L["Choose an option for each item."]) end end
    local a=table.concat(s.choices)
    if s.party and (not party() or not sameGroup(s)) then return warn(L["The party lineup changed. A new scan is needed."]) end
    if s.host then
        if not D.accept(s,s.players[s.me],a) then return warn(L["Choice not allowed."]) end
        s.view="leader"
    elseif not send(s,"A|"..a,s.direct and s.owner or nil) then return warn(L["Choices not sent."]) end
    s.submitted=true
    D.draw()
end
function D.closeVotes(s)
    if not s.host or s~=D.s or s.closed then return end
    if stale(s) then return warn(L["Outdated list. Choose New scan."]) end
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
        if not send(s,"V|"..i.."|"..table.concat(values)) then warn(L["Could not send the roll results."]) end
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
        if not ok then warn(L["Use /roll 1-100 in chat."]) end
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
    if not s.test and (not authorized() or not send(s,"R|"..i.."|"..table.concat(bits))) then return warn(L["The roll did not start."]) end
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
    changed(s,s.index,L["Skipped"])
end
function D.award(s,i,player)
    if D.s~=s or not s.host or not s.closed or s.pending or s.rolling then return end
    local it=s.items[i]
    local _,best=D.standings(s,i)
    if not best or best~=player or it.done then return end
    if not s.test and it.legendary and player.index==s.me then
        return warn(L["You cannot award a legendary to yourself. Keep the result and ask another Master Looter to hand out the item."])
    end
    if s.test then
        changed(s,i,"Test • "..bare(player.name))
        D.victory(s,i,player,it.rolls[player.index])
        return
    end
    if InCombatLockdown() or not authorized() or stale(s) or (s.party and (not party() or not sameGroup(s))) or GetLootSlotLink(it.slot)~=it.link then
        return warn(L["The loot window or permissions changed. Award stopped."])
    end
    if not GetMasterLootCandidate or not GiveMasterLoot then return warn(L["The client has no Master Loot functions."]) end
    local pick
    for k=1,40 do
        local name=GetMasterLootCandidate(it.slot,k)
        if name and find(s,name)==player then
            if pick then return warn(L["Ambiguous recipient."]) end
            pick=k
        end
    end
    if not pick or UnitGUID(player.unit)~=player.guid then return warn(L["Check the recipient and the group lineup."]) end
    D.lockRanks(s,i)
    s.pending=i
    it.intended=player
    local ok,res=pcall(GiveMasterLoot,it.slot,pick)
    if not ok or res==false then s.pending=nil; it.intended=nil; warn(L["The client refused the award."]) end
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
        return warn(L["Result not sent. Check communication."])
    end
    it.verify=nil
    it.done=bare(p.name)
    D.draw(true)
    D.victory(s,i,p,score)
end
-- A participant can request a retransmission from the group leader.
-- Accept only the current leader/ML and roster members of the active session.
local waiting,lastReply
function D.request()
    if not grouped() or UnitIsGroupLeader("player") or InCombatLockdown() or not ns.Access.allowed() then
        return warn(L["Requests are only for group members after combat."])
    end
    if D.s and (D.s.test or D.s.host) then return warn(L["End the test or your own session."]) end
    if waiting then return ns.print(L["Fetching the loot from the RL."]) end
    if not send({id="0",channel=channel()},"Q") then return warn(L["Request not sent. Check transmission."]) end
    local token={}
    waiting=token
    ns.print(L["Request sent on the group channel."])
    C_Timer.After(4,function()
        if waiting~=token then return end
        waiting=nil
        warn(L["No complete reply from the RL. /inno loot status - %s"]:format(lastRx or L["No transmission from the RL"]))
    end)
end
local function received(s)
    D.draw()
    waiting=nil
    if not s.ack and D.frame and D.frame:IsShown() then
        s.ack=send(s,"H")
    end
end
local function packet(from,msg,ch)
    local id,body=msg:match("^(%d+)|(.+)$")
    if not id then return end
    local s=D.s
    local direct=ch=="WHISPER"
    if id=="0" and body=="Q" and (direct or ch==channel()) and grouped() and UnitIsGroupLeader("player") and ns.Access.allowed() then
        if lastReply and GetTime()-lastReply<1 then return end
        local players=s and s.host and not s.test and s.players or roster()
        if not players or not senderPlayer(players,from) then return end
        lastReply=GetTime()
        local reason
        if not s or not s.host or s.test then reason=L["The RL has not started a session. /inno loot scan is needed."]
        elseif s.closed then reason=L["The RL closed the choices."]
        elseif not authorized() or InCombatLockdown() then reason=L["The RL must be ML and out of combat."]
        elseif not validLoot(s) then reason=L["Old list. The RL must reopen the loot and check the scan."]
        elseif not sameGroup(s) then reason=L["The lineup changed. The RL must start a new session."]
        elseif not publish(s) then reason=L["Send error on the RL's side."] end
        if reason then
            warn(reason)
            send({id="0",channel=channel()},"Z|"..reason)
        end
        return
    end
    if id=="0" and waiting and ch==channel() and body:sub(1,2)=="Z|" then
        local players=roster()
        local p=players and senderPlayer(players,from)
        if p and UnitIsGroupLeader(p.unit) and UnitGUID(p.unit)==p.guid then
            waiting=nil
            lastRx=body:sub(3):gsub("|","")
            warn(lastRx)
        end
        return
    end
    if (direct or (ch==channel() and body=="H")) and s and s.host and not s.test then
        if not grouped() or s.channel~=channel() then return end
        local p=senderPlayer(s.players,from)
        if not p or UnitGUID(p.unit)~=p.guid or p.index==s.me then return end
        if body=="H" and id==s.id then
            if not p.opened then
                p.opened=true
                s.opened=(s.opened or 0)+1
                if not s.closed and s.view=="leader" and s.openCounter then s.openCounter:SetText(L["Others' windows: %d / %d"]:format(s.opened,#s.players-1)) end
            end
            return
        end
        if not body:match("^A|[SNGP]+$") then return end
        ch=channel()
    elseif direct then
        if not raid() or not body:match("^[BIL]|") then return end
        ch=channel()
    end
    if ch~=channel() then lastRx=L["Other channel: %s"]:format(tostring(ch));return end
    if body:sub(1,2)=="J|" then
        if not s or s.id~=id or s.host or s.test or s.closed or not ownerPacket(s,from) then return end
        local count,start,encoded=body:match("^J|(%d+)|(%d+)|([%w_%-]+)$")
        start=tonumber(start)
        if tonumber(count)~=#s.players or (start~=1 and start~=7) or start>#s.items then return end
        local width=2*#s.players+1
        local n=math.min(6,#s.items-start+1)
        if #encoded~=math.ceil(n*width/6) then return end
        local bits=unpackMask(encoded)
        for k=0,n-1 do
            local pos=k*width+1
            packet(from,id.."|"..(bits:sub(pos,pos)=="1" and "L" or "I").."|"..(start+k).."|"..bits:sub(pos+1,pos+width-1),ch)
        end
        return
    end
    if body:sub(1,2)=="K|" then
        if s and (s.host or s.test or (s.id==id and (s.closed or s.received==#s.items))) then return end
        local count,csv,encoded=body:match("^K|(%d+)|([%d,]+)|([%w_%-]+)$")
        count=tonumber(count)
        if not count or count<1 or count>40 or count~=GetNumGroupMembers() then lastRx=L["Different group size"];return end
        local n=0
        for num in csv:gmatch("%d+") do
            if #num>8 or tonumber(num)<1 then return end
            n=n+1
        end
        local width=2*count+1
        if n<1 or n>12 or #encoded~=math.ceil(n*width/6) then return end
        if not s or s.id~=id then
            packet(from,id.."|B|"..csv.."|"..L["Loot distribution"],ch)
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
        if s and (s.host or s.test) then if s.test then warn(L["A solo test is running. /inno loot stop, then /inno loot request."]) end;return end
        if s and s.id==id and s.owner==from and not waiting then return end
        lastRx=L["Start from %s"]:format(from)
        if not ns.Access.allowed() then lastRx=L["No guild access"];return end
        local u=master()
        if raid() and (not u or not UnitIsGroupLeader(u)) and GetRaidRosterInfo then
            for i=1,GetNumGroupMembers() do
                local ml=select(11,GetRaidRosterInfo(i))
                if (ml==true or ml==1) and UnitIsGroupLeader("raid"..i) then u="raid"..i;break end
            end
        end
        if not u or not UnitIsGroupLeader(u) then lastRx=L["RL not found as Master Looter"];return end
        if UnitIsUnit(u,"player") then return end
        local guid=UnitGUID(u)
        if not ns.usable(guid) then lastRx=L["No leader GUID"];return end
        local gm=ns.Store.memberByGUID(guid)
        local people,me=roster()
        if not people then lastRx=L["Incomplete lineup"];return warn(L["Incomplete lineup. Ask the RL to send again."]) end
        local sender=senderPlayer(people,from)
        if not sender or sender.guid~=guid or UnitGUID(sender.unit)~=guid then
            lastRx=L["The sender does not clearly match the RL: %s"]:format(from)
            return
        end
        local known=not gm and ns.Store.member(sender.name)
        if not gm and not (known and known.guid==guid) and (not UnitIsInMyGuild or not UnitIsInMyGuild(u)) then
            return warn(L["The RL's guild is not confirmed. Check the guild list and ask for a resend."])
        end
        if s and s.id==id and s.ownerGUID==guid then
            if direct then s.direct=true end
            if waiting and not s.closed and s.received==#s.items then s.ack=nil;received(s) end
            return
        end
        if s and D.frame then D.hidePopup(); D.frame:Hide() end
        local t={party=party(),id=id,direct=direct,ownerGUID=guid,owner=from,channel=ch,players=people,me=me,title=title:gsub("|",""),items={},choices={},view="player",received=0}
        for number in csv:gmatch("%d+") do
            if #t.items>=12 or #number>8 then return end
            local it=D.item(tonumber(number)); it.sr={};it.rolls={}
            t.items[#t.items+1]=it
        end
        if #t.items>0 then
            D.s=t
            C_Timer.After(3,function()
                if D.s==t and not t.closed and t.received<#t.items then
                    warn(L["Incomplete loot (%d/%d). Click Player in Assign your loot or /inno loot request."]:format(t.received,#t.items))
                end
            end)
        end
        return
    end
    if not s or s.test or s.id~=id or s.channel~=ch then
        if not s and body:match("^[IL]|") and not lastRx then lastRx=L["Item data without a start. /inno loot request"] end
        return
    end
    if s.host then
        local a=body:match("^A|([SNGP]+)$")
        if not a or s.closed or stale(s) or (s.party and not sameGroup(s)) then return end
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
        if s.received==#s.items then lastRx=L["All data from %s"]:format(from);received(s) end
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
        if s.items[i] then s.items[i].done=L["Finished"]; if s.request==i then s.request=nil end; D.draw(true) end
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
    local function ensurePrefix()
        local check=C_ChatInfo and C_ChatInfo.IsAddonMessagePrefixRegistered or IsAddonMessagePrefixRegistered
        if check and check(prefix) then registered="OK";return end
        local ok,result=pcall(register,prefix)
        registered=ok and tostring(result) or ns.Lkey("error")
    end
    ensurePrefix()
    if ns.onReady then ns.onReady(function()
        if registered=="false" or registered==ns.Lkey("error") or (C_ChatInfo and C_ChatInfo.IsAddonMessagePrefixRegistered) then ensurePrefix() end
    end) end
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
        if grouped() then
            if not authorized() then
                if party() and ns.Access.allowed() then warn(L["Party: make the leader the Master Looter."]) end
                return
            end
            -- Button visibility never requires a loot slot read.
            showScan()
            if stale(D.s) then
                local s=D.s
                D.draw(true)
                local token=generation
                C_Timer.After(0.3,function()
                    if token~=generation or s~=D.s or not s.lost or s.changedLoot or s.pending or s.closed or not authorized() or InCombatLockdown() then return end
                    if not sameGroup(s) then return end
                    local n=0
                    for i=1,GetNumLootItems() do if slotItem(i) then n=n+1 end end
                    if n~=#s.items then return end
                    for _,it in ipairs(s.items) do
                        if it.done or not it.source or source(it.slot)~=it.source or GetLootSlotLink(it.slot)~=it.link then return end
                    end
                    s.lost=nil
                    wire:RegisterEvent("LOOT_SLOT_CLEARED")
                    scanLabel()
                    D.resend()
                    D.draw(true)
                end)
            end
            if not D.autoScan() then return end
            if InCombatLockdown() then
                wire:RegisterEvent("PLAYER_REGEN_ENABLED")
                return
            end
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
    elseif e=="PLAYER_REGEN_ENABLED" then
        wire:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if lootOpen and grouped() then opened(generation) end
        return
    elseif e=="LOOT_CLOSED" then
        wire:UnregisterEvent("PLAYER_REGEN_ENABLED")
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
            warn(L["The WoW loot closed. Open the same corpse. If the list stays old, choose New scan."])
            D.draw(true)
        end
        return
    end
    if e=="CHAT_MSG_ADDON" then
        if ns.usable(a) and a==prefix and ns.usable(b) and ns.usable(c) and ns.usable(d) then
            if disabled() then
                if b:match("^%d+|B|") then lastRx=L["Transmission paused"];warn(L["Loot receiving paused. Turn on transmission and ask the RL to resend."]) end
                return
            end
            local ok,err=pcall(packet,d,b,c)
            if not ok then
                lastRx=L["Receive error: %s"]:format(tostring(err):sub(1,180))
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
                changed(s,i,L["Slot emptied"])
            end
        end
    end
end)
