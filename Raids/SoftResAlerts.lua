-- INNOMINATE: reserved item drop alerts, scoped to the actual active raid
-- and to members of the matching INNOMINATE planned group.
-- Loot observation is best-effort: the WoW client must expose its loot
-- window or CHAT_MSG_LOOT; addon never distributes or assigns any loot.
local _, ns = ...
local SR = ns.SoftRes
local PREFIX = "INNOMSR1" -- <= 16 bytes, private addon channel
local recent, proposals = {}, {}
local registered = false

local function raidCount()
    if type(IsInRaid)=="function" and not IsInRaid() then return 0 end
    if type(GetNumRaidMembers)=="function" then return tonumber(GetNumRaidMembers()) or 0 end
    if type(GetNumGroupMembers)=="function" then return tonumber(GetNumGroupMembers()) or 0 end
    return 0
end
local function raidRoster()
    local result = {}
    if not GetRaidRosterInfo then return result end
    for i=1,raidCount() do
        local name=GetRaidRosterInfo(i)
        if name and name~="" then result[#result+1]=name end
    end
    return result
end
local function meKey()
    local me=ns.me()
    return me and ns.Store.bare(ns.Alts.playerOf(me)) or nil
end
local function groupInfo(ev)
    return ns.EventGroups and ns.EventGroups.players(ev) or {}
end
local function inRaidInstance()
    if raidCount() == 0 or not IsInInstance then return false end
    local inside, kind = IsInInstance()
    return ns.usable(inside) and ns.usable(kind) and inside == true and kind == "raid"
end

local cache
local function invalidate() cache = nil end
ns.onIfExists("GROUP_ROSTER_UPDATE", invalidate)
ns.onIfExists("PLAYER_ENTERING_WORLD", invalidate)
ns.onIfExists("ZONE_CHANGED_NEW_AREA", invalidate)
ns.onIfExists("PLAYER_GUILD_UPDATE", invalidate)
-- Config revision catches changes synchronously, before delayed ns.notify.
-- Roster/alt changes also invalidate the view.
ns.onChange(function()
    if not ns.notifiedItemsOnly() then invalidate() end
end)
local function activeContext()
    if not inRaidInstance() then return nil end
    local now, who = ns.now(), meKey()
    if not who then return nil end
    local rev = ns.Config.performanceRevision()
    if cache and cache.who == who and cache.rev == rev and cache.guild == ns.guildKey()
        and now < cache.expires then return cache end
    local c = {who=who, rev=rev, guild=ns.guildKey(), expires=now+30, events={}, byItem={}}
    for k, t in pairs(recent) do if now-t >= 25 then recent[k]=nil end end
    for k, t in pairs(proposals) do if now-t >= 25 then proposals[k]=nil end end
    local roster = raidRoster()
    for _, ev in ipairs(ns.Raids.events()) do
        if not ev.cancelled and ev.ends then
            if ev.at > now then c.expires = math.min(c.expires, ev.at) end
            if ev.at <= now and now < ev.ends then
                c.expires = math.min(c.expires, ev.ends)
                local players = groupInfo(ev)
                local mine = players[who]
                if mine and not mine.reserve then
                    -- Require another live raid member from this planning group.
                    local same = 0
                    for _, name in ipairs(roster) do
                        local p = players[ns.Store.bare(ns.Alts.playerOf(name))]
                        if p and p.group == mine.group and not p.reserve then same = same+1 end
                    end
                    if same >= 2 then
                        local ctx = {ev=ev, group=mine.group, players=players, byItem={}}
                        c.events[ev.id] = ctx
                        for _, r in ipairs(SR.reservations(ev.id)) do
                            local p = players[ns.Store.bare(ns.Alts.playerOf(r.player))]
                            if p and not p.reserve and p.group == mine.group then
                                local list = ctx.byItem[r.item] or {}
                                ctx.byItem[r.item] = list
                                list[#list+1] = r.player
                                if not c.byItem[r.item] then c.byItem[r.item] = ctx end
                            end
                        end
                    end
                end
            end
        end
    end
    c.rev = ns.Config.performanceRevision()
    cache = c
    return c
end
local function activeMatch(item, eventID)
    if not item then return nil end
    local c = activeContext()
    local ctx = c and (eventID and c.events[eventID] or not eventID and c.byItem[item])
    local list = ctx and ctx.byItem[item]
    if list then return ctx.ev, ctx.group, ctx.players, list end
end
local function raidHas(sender)
    local bare=ns.Store.bare(sender)
    for _,player in ipairs(raidRoster()) do
        if ns.Store.bare(player)==bare then return true end
    end
    return false
end
local function play()
    if type(PlaySound)=="function" then
        local id=(SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959
        pcall(PlaySound,id,"Master")
    end
end
local function show(id,ev,group)
    ns.print("Rezerwowany lup: "..SR.itemText(id).." | "..ev.title.." | "..group,ns.C.ok)
    play()
end
local function sendAddon(msg,channel,target)
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return false end
    local fn=(C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if type(fn)=="function" and registered then pcall(fn,PREFIX,msg,channel,target) end
end
local function sendChat(msg,channel,target)
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return end
    if type(SendChatMessage)=="function" then pcall(SendChatMessage,msg,channel,nil,target) end
end
local function itemLink(id)
    if type(GetItemInfo)=="function" then
        local ok,_,link=pcall(GetItemInfo,id)
        if ok and type(link)=="string" then return link end
    end
    return SR.itemText(id)
end
local function alert(item,fromLootWindow,eventID)
    local ev,group,players,interested=activeMatch(item,eventID)
    if not ev or not group then return end
    local me=meKey()
    local now=ns.now()
    local key=ev.id..":"..group..":"..tostring(item)
    -- A loot window and a chat notification frequently describe the same drop.
    if recent[key] and now - recent[key] < 25 then return end
    -- Never announce if this client isn't a member of an actual raid.
    local roster=raidRoster()
    if #roster==0 then return end
    local inGroup={}
    local allSame=true
    for _,name in ipairs(roster) do
        local k=ns.Store.bare(ns.Alts.playerOf(name))
        local p=players[k]
        if p and p.group==group and not p.reserve then
            inGroup[#inGroup+1]=name
        else
            allSame=false
        end
    end
    if #inGroup==0 then return end
    -- Select exactly one announcer for this planned group in the live
    -- raid (raid leader, then assistant, then lexical name). Otherwise
    -- CHAT_MSG_LOOT would cause every member to send /raid at once.
    local announcer,bestRank
    for _,name in ipairs(inGroup) do
        local rank=0
        if GetRaidRosterInfo then
            for i=1,raidCount() do
                local who,r=GetRaidRosterInfo(i)
                if who and ns.Store.bare(who)==ns.Store.bare(name) then
                    rank=tonumber(r) or 0;break
                end
            end
        end
        if not announcer or rank>bestRank or (rank==bestRank and ns.Store.bare(name)<ns.Store.bare(announcer)) then
            announcer,bestRank=name,rank
        end
    end
    if ns.Store.bare(announcer)~=ns.Store.bare(ns.me()) then
        -- An opener who is not the announcer can ask it to publish the
        -- item before anyone receives it. CHAT_MSG_LOOT waits for the
        -- elected announcer, avoiding ten duplicate requests per drop.
        if fromLootWindow and (not proposals[key] or now-proposals[key]>=25) then
            proposals[key]=now
            sendAddon("P:"..ev.id..":"..item,"RAID")
        end
        return
    end
    recent[key]=now
    local message="[INNOMINATE] Rezerwowany lup "..itemLink(item).."! Rajd: "..ev.title.." / "..group.." ("..#interested.." rezerwacji)."
    if allSame then
        -- /raid can address only the entire live raid. Use it only when
        -- every player in that live raid is also in the same planning group.
        sendChat(message,"RAID")
        sendAddon("D:"..ev.id..":"..item,"RAID")
    else
        -- WoW has no /raid subgroup chat. Restrict the alert to matching
        -- players via whispers + addon whispers for their sound effect.
        for _,name in ipairs(inGroup) do
            if ns.Store.bare(name)~=ns.Store.bare(ns.me()) then
                sendChat(message,"WHISPER",name)
                sendAddon("D:"..ev.id..":"..item,"WHISPER",name)
            end
        end
    end
    if me then show(item,ev,group) end
end

-- Loot window: the drop can be seen before any player wins it.
ns.onIfExists("LOOT_OPENED",function()
    if not inRaidInstance() or not (GetNumLootItems and GetLootSlotLink) then return end
    local n=math.min(tonumber(GetNumLootItems()) or 0,24)
    for slot=1,n do
        local link=GetLootSlotLink(slot)
        local id=SR.itemID(link)
        if id then alert(id,true) end
    end
end)
-- Fallback for clients where no accessible loot window is opened by us.
ns.onIfExists("CHAT_MSG_LOOT",function(text)
    if not inRaidInstance() or not ns.usable(text) or type(text)~="string" then return end
    for id in text:gmatch("|Hitem:(%d+)") do
        alert(tonumber(id),false)
    end
end)

ns.onIfExists("CHAT_MSG_ADDON",function(prefix,payload,channel,sender)
    if ns.NetworkControl and not ns.NetworkControl.canReceive() then return end
    if not ns.usable(prefix) or prefix~=PREFIX or not inRaidInstance() or not ns.usable(payload) or not ns.usable(sender) or type(payload)~="string" or not raidHas(sender) then return end
    local kind,id,item=payload:match("^([DP]):([%w%.]+):(%d+)$")
    item=tonumber(item)
    if not kind or not id or not item then return end
    local ev,group,groupPlayers=activeMatch(item,id)
    if not ev then return end
    local senderP=groupPlayers[ns.Store.bare(ns.Alts.playerOf(sender))]
    if not senderP or senderP.reserve or group~=senderP.group then return end
    if kind=="P" then
        -- An elected group announcer handles a proposal once. alert()
        -- rechecks the current raid, membership and elected announcer.
        alert(item,false,id)
        return
    end
    local key=id..":"..group..":"..item
    local now=ns.now()
    if recent[key] and now-recent[key]<25 then return end
    recent[key]=now
    show(item,ev,group)
end)

local function register()
    local fn=(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
    if type(fn)=="function" then
        local ok,res=pcall(fn,PREFIX)
        registered=ok and res~=false
    end
end
ns.onIfExists("PLAYER_LOGIN",register)
if IsLoggedIn and IsLoggedIn() then register() end
