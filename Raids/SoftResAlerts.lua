-- INNOMINATE: lightweight SoftRes drop notifications. A deferred snapshot
-- is prepared outside combat; loot callbacks never resolve alts, walk
-- raid rosters, rebuild event views, rank reservations or elect announcers.
-- The loot window is read ONLY after an explicit Master Looter click.
-- CHAT_MSG_LOOT is not observed. A single M message per matching item
-- notifies members of the same planned group in the actual party/raid.
local _, ns = ...
local SR = ns.SoftRes
local PREFIX = "INNOMSR1"
local registered = false
local snapshot, queued, delayed, lastBuild = nil, false, false, nil
local rosterDirty = true
local recent = {}
local MIN_REFRESH = 10
local DUP_SECONDS = 25

local MASTER = (Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter) or 2
local function groupChannel()
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
end
local function inRaidInstance()
    if not groupChannel() or not IsInInstance then return false end
    local inside, kind = IsInInstance()
    return ns.usable(inside) and ns.usable(kind) and inside == true and (kind == "raid" or kind == "party")
end
local function playerKey(name)
    return ns.Realms.key(ns.Alts.playerOf(ns.Store.canonical(name) or name))
end
local function senderKey(name)
    return type(name)=="string" and ns.Realms.key(ns.Store.canonical(name) or name) or nil
end
local function unitGuid(unit)
    local guid=unit and UnitGUID and UnitGUID(unit)
    return ns.usable(guid) and guid or nil
end
local function masterUnit()
    local method, partyID, raidID
    if C_PartyInfo and C_PartyInfo.GetLootMethod then
        method,partyID,raidID=C_PartyInfo.GetLootMethod()
    elseif GetLootMethod then
        method,partyID,raidID=GetLootMethod()
    end
    if not ns.usable(method) or (method~=MASTER and method~="master") then return nil end
    partyID=ns.usable(partyID) and tonumber(partyID) or nil
    raidID=ns.usable(raidID) and tonumber(raidID) or nil
    if raidID and raidID>=1 then return "raid"..raidID end
    if partyID==0 then return "player" end
    if partyID and partyID>=1 then return "party"..partyID end
    if IsMasterLooter then
        local yes=IsMasterLooter()
        if ns.usable(yes) and yes then return "player" end
    end
end
local function isMaster()
    local unit=masterUnit()
    if unit=="player" then return true end
    local guid=unitGuid(unit)
    return guid~=nil and guid==unitGuid("player")
end
local function groupMembers()
    local out={}
    local function add(unit,name)
        local guid=unitGuid(unit)
        if not ns.usable(name) or type(name)~="string" or name=="" then
            local member=guid and ns.Store.memberByGUID and ns.Store.memberByGUID(guid)
            name=member and member.name
        end
        if unit=="player" then name=ns.me() end
        if not name or not guid then return end
        local k,sk=playerKey(name),senderKey(name)
        if k and sk then out[#out+1]={key=k,sender=sk,guid=guid} end
    end
    if groupChannel()=="RAID" then
        local count=(GetNumRaidMembers and GetNumRaidMembers()) or (GetNumGroupMembers and GetNumGroupMembers()) or 0
        if GetRaidRosterInfo and ns.usable(count) then
            for i=1,math.min(40,tonumber(count) or 0) do add("raid"..i,GetRaidRosterInfo(i)) end
        end
    else
        add("player",ns.me())
        local n=GetNumSubgroupMembers and GetNumSubgroupMembers()
        if not ns.usable(n) then
            local total=GetNumGroupMembers and GetNumGroupMembers()
            n=ns.usable(total) and math.max(0,(tonumber(total) or 1)-1) or 0
        end
        for i=1,math.min(4,tonumber(n) or 0) do add("party"..i) end
    end
    return out
end
local function rebuild()
    if not inRaidInstance() or not ns.Access.allowed() then snapshot=nil; return end
    local me=ns.me()
    local key=me and playerKey(me)
    if not key then snapshot=nil; return end
    local now=ns.now()
    local c={events={}, guild=ns.guildKey(), character=me}
    local live=groupMembers()
    for _,ev in ipairs(ns.Raids.events()) do
        if not ev.cancelled and ev.ends and ev.ends>now then
            local roster=ns.EventGroups.roster(ev)
            local group=roster.assigned[key]
            if group and not group.reserve then
                local senders, liveKeys, same={},{},0
                for _,m in ipairs(live) do
                    local assigned=roster.assigned[m.key]
                    if assigned and assigned.id==group.id and m.sender then
                        senders[m.sender]=m.guid; liveKeys[m.key]=true; same=same+1
                    end
                end
                if same>=2 then
                    local ctx={id=ev.id,title=ev.title,group=group.label,at=ev.at,ends=ev.ends,items={},senders=senders,same=same}
                    for _,row in ipairs(roster.rows[group.id] or {}) do
                        local signup=row.signup
                        if signup and signup.status~="n" and not row.cant and liveKeys[playerKey(row.player)] then
                            local a,b=SR.parse(signup.note)
                            for _,item in ipairs({a,b}) do
                                if item>0 then
                                    local list=ctx.items[item] or {}
                                    list[#list+1]=ns.shortName(row.player); ctx.items[item]=list
                                end
                            end
                        end
                    end
                    c.events[ctx.id]=ctx
                end
            end
        end
    end
    -- No TTL-driven rebuilding. The time bounds are checked at alert time.
    -- Include upcoming events so crossing the start time needs no timer.
    c.rev=ns.Config.performanceRevision()
    snapshot=c; rosterDirty=false; lastBuild=GetTime()
    for k,t in pairs(recent) do if now-t>=DUP_SECONDS then recent[k]=nil end end
end
local requestRefresh
requestRefresh=function()
    if not inRaidInstance() or not ns.Access.allowed() then
        snapshot=nil; rosterDirty=true; lastBuild=nil
        return
    end
    if queued or delayed then return end
    local wait=lastBuild and MIN_REFRESH-(GetTime()-lastBuild) or 0
    if wait>0 then
        -- A single trailing update after actual changes; never a ticker.
        delayed=true
        ns.Performance.after("SoftRes refresh delay",wait,function()
            delayed=false; requestRefresh()
        end)
        return
    end
    queued=true
    ns.Performance.defer("softres-alert-cache",function()
        queued=false
        ns.Performance.call("SoftRes alert cache",rebuild)
    end)
end
local function contextChanged()
    snapshot=nil; rosterDirty=true; lastBuild=nil; recent={}
    -- Existing deferred jobs are guild-scoped and may be discarded on a
    -- guild switch; allow the new context to enqueue its own job.
    queued=false
    requestRefresh()
end
ns.onIfExists("PLAYER_ENTERING_WORLD",contextChanged)
ns.onIfExists("ZONE_CHANGED_NEW_AREA",contextChanged)
ns.onIfExists("PLAYER_GUILD_UPDATE",contextChanged)
ns.onIfExists("GROUP_ROSTER_UPDATE",function()
    rosterDirty=true; requestRefresh()
end)
ns.onReady(requestRefresh)
ns.onChange(function()
    if ns.notifiedLightOnly and ns.notifiedLightOnly() then return end
    if not inRaidInstance() then return end
    if not snapshot or rosterDirty or not ns.notifiedItemsOnly()
        or snapshot.rev~=ns.Config.performanceRevision() then requestRefresh() end
end)

local function currentSnapshot()
    local c=snapshot
    if not c or not next(c.events) or not inRaidInstance() then return nil end
    if c.guild~=ns.guildKey() or c.character~=ns.me() then return nil end
    return c
end
local function live(ctx,now)
    return ctx and now>=ctx.at and now<ctx.ends
end
local function show(item,ctx,now)
    local k=ctx.id..":"..item
    if recent[k] and now-recent[k]<DUP_SECONDS then return false end
    recent[k]=now
    local itemText=SR.itemText(item)
    local text="SoftRes NEED: "..itemText
    local names=ctx.items[item]
    local brief=table.concat(names,", ",1,math.min(3,#names))
    if #names>3 then brief=brief.." +"..(#names-3) end
    ns.print(text.." | "..ctx.title.." | "..ctx.group.." | "..table.concat(names,", "),ns.C.ok)
    local warning=text.." - "..brief
    if RaidNotice_AddMessage and RaidWarningFrame then
        pcall(RaidNotice_AddMessage,RaidWarningFrame,warning,ChatTypeInfo and ChatTypeInfo["RAID_WARNING"])
    elseif UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage(warning,1,0.82,0.2)
    end
    if type(PlaySound)=="function" then
        pcall(PlaySound,(SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959,"Master")
    end
    return true
end
local function broadcast(item,ctx)
    if rosterDirty or not registered then return false end
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return false end
    local fn=(C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    local channel=groupChannel()
    if type(fn)=="function" and channel then
        local ok,result=pcall(fn,PREFIX,"M:"..ctx.id..":"..item,channel)
        return ok and result~=false
    end
    return false
end
-- Select a single active event. If equally plausible events overlap, do
-- not announce a drop to a possibly unrelated planning group.
local function pickContext(c,now)
    local best,tied
    for _,ctx in pairs(c.events) do
        if live(ctx,now) then
            if not best or ctx.same>best.same then best,tied=ctx,false
            elseif ctx.same==best.same then tied=true end
        end
    end
    if tied then return nil,"Niejednoznaczny rajd: dwa wydarzenia pasuja do tej grupy." end
    return best,"Brak aktywnego rajdu powiazanego z Twoja grupa."
end
local lootOpen=false
local scanButton
local function scan()
    if not lootOpen or not inRaidInstance() or not isMaster() then return end
    if ns.Performance.inCombat() then
        ns.print("Sprawdz SoftRes po zakonczeniu walki.",ns.C.warn); return
    end
    if not ns.Access.allowed() or not ns.Config.compared() then
        ns.print("SoftRes: poczekaj na synchronizacje gildii.",ns.C.warn); return
    end
    local c=currentSnapshot()
    if not c or rosterDirty or c.rev~=ns.Config.performanceRevision() then
        ns.Performance.call("SoftRes manual cache",rebuild)
        c=currentSnapshot()
    end
    if not c then ns.print("SoftRes: brak danych aktywnej grupy rajdowej.",ns.C.warn); return end
    local now=ns.now()
    local ctx,why=pickContext(c,now)
    if not ctx then ns.print("SoftRes: "..why,ns.C.warn); return end
    if not GetNumLootItems or not GetLootSlotLink then return end
    local count=GetNumLootItems()
    if not ns.usable(count) then return end
    local matched,notified,failed=0,0,0
    local seen={}
    for slot=1,math.min(tonumber(count) or 0,40) do
        local link=GetLootSlotLink(slot)
        if ns.usable(link) and type(link)=="string" then
            local id=tonumber(link:match("|Hitem:(%d+)"))
            if id and ctx.items[id] and not seen[id] then
                seen[id]=true; matched=matched+1
                if show(id,ctx,now) then
                    notified=notified+1
                    if not broadcast(id,ctx) then failed=failed+1 end
                end
            end
        end
    end
    if matched==0 then ns.print("SoftRes: brak zarezerwowanych przedmiotow w tym lupie.",ns.C.ok)
    elseif notified==0 then ns.print("SoftRes: powiadomienia juz wyslano (blokada 25 s).",ns.C.ok) end
    if failed>0 then ns.print("SoftRes: powiadomienie lokalne; komunikat grupowy niedostepny.",ns.C.warn) end
end
local function makeButton()
    if scanButton or not CreateFrame or not UIParent then return end
    scanButton=CreateFrame("Button",nil,UIParent,"UIPanelButtonTemplate")
    scanButton:SetSize(164,26)
    scanButton:SetText("Sprawdz SoftRes")
    scanButton:SetFrameStrata("DIALOG")
    scanButton:SetClampedToScreen(true)
    scanButton:SetScript("OnClick",function() ns.Performance.call("SoftRes manual scan",scan) end)
    scanButton:SetScript("OnEnter",function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:AddLine("SoftRes - reczne sprawdzenie lupu")
        GameTooltip:AddLine("Sprawdza aktualne okno lupu i powiadamia Twoja grupe. Bez automatycznego skanowania.",1,1,1,true)
        GameTooltip:Show()
    end)
    scanButton:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
    scanButton:Hide()
end
local function updateButton()
    if not lootOpen or not inRaidInstance() or not isMaster() then
        if scanButton then scanButton:Hide() end
        return
    end
    makeButton()
    if not scanButton then return end
    scanButton:ClearAllPoints()
    if LootFrame then scanButton:SetPoint("TOPLEFT",LootFrame,"BOTTOMLEFT",0,-4)
    else scanButton:SetPoint("CENTER",UIParent,"CENTER",0,-140) end
    scanButton:Show()
end
-- Opening loot only toggles the button. Never read loot slots here.
ns.onIfExists("LOOT_OPENED",function() lootOpen=true; updateButton() end)
ns.onIfExists("LOOT_CLOSED",function() lootOpen=false; if scanButton then scanButton:Hide() end end)
ns.onIfExists("PARTY_LOOT_METHOD_CHANGED",updateButton)
ns.onIfExists("PLAYER_ENTERING_WORLD",function() lootOpen=false; if scanButton then scanButton:Hide() end end)
ns.onIfExists("PLAYER_LOGIN",makeButton)
if IsLoggedIn and IsLoggedIn() then makeButton() end
-- Only manual M notifications are accepted. Old automatic D messages
-- cannot trigger this version. Check the sender is the current master.
ns.onIfExists("CHAT_MSG_ADDON",function(prefix,payload,channel,sender)
    if not ns.usable(prefix) or prefix~=PREFIX or rosterDirty then return end
    if ns.NetworkControl and not ns.NetworkControl.canReceive() then return end
    if not ns.usable(payload) or type(payload)~="string" or not ns.usable(sender) then return end
    if not ns.usable(channel) or channel~=groupChannel() then return end
    local c=currentSnapshot()
    if not c or c.rev~=ns.Config.performanceRevision() then return end
    local id,item=payload:match("^M:([%w%.]+):(%d+)$")
    item=tonumber(item)
    local ctx=id and c.events[id]
    local now=ns.now()
    if not item or not live(ctx,now) or not ctx.items[item] then return end
    local master=unitGuid(masterUnit())
    if master and ctx.senders[senderKey(sender)]==master then show(item,ctx,now) end
end)
local function register()
    local fn=(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
    if type(fn)=="function" then
        local ok,res=pcall(fn,PREFIX); registered=ok and res~=false
    end
end
ns.onIfExists("PLAYER_LOGIN",register)
if IsLoggedIn and IsLoggedIn() then register() end
