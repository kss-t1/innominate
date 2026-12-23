-- INNOMINATE SoftRes: two NEED reservations per player and raid.
-- Uses the already authenticated, synchronised N signup note on the wire,
-- so no extra protocol kind and no unauthorized writes of other players.
-- An entry is an expressed preference, NEVER an automatic loot transfer.
local _, ns = ...
local SR = {}
ns.SoftRes = SR
local MAX_NOTE = 60
local TAG = "%s*%(SR:%d+:%d+%)"
local function strip(note)
    return (tostring(note or ""):gsub(TAG, "")):match("^%s*(.-)%s*$") or ""
end
function SR.parse(note)
    local a,b = tostring(note or ""):match("%(SR:(%d+):(%d+)%)")
    return tonumber(a) or 0,tonumber(b) or 0
end
function SR.keepTag(note, oldNote)
    local a,b=SR.parse(oldNote)
    local body=strip(note)
    if a==0 and b==0 then return body end
    local suffix=("(SR:%d:%d)"):format(a,b)
    if note and tostring(note):find("%(SR:%d+:%d+%)") then
        return tostring(note)
    end
    return body..(body~="" and " " or "")..suffix
end
function SR.itemID(value)
    if type(value)=="number" then value=tostring(value) end
    if type(value)~="string" then return nil end
    local id=value:match("|Hitem:(%d+)") or value:match("item:(%d+)")
        or value:match("[?&]item=(%d+)") or value:match("/item/(%d+)")
        or value:match("/item=(%d+)")
        or value:match("^%s*(%d+)%s*$")
    if not id and GetItemInfo then
        -- Exact cached item names can work too; links and numeric IDs
        -- remain supported when the item isn't yet cached on this client.
        local ok, _, link = pcall(GetItemInfo, value)
        if ok and type(link)=="string" then id=link:match("item:(%d+)") end
    end
    id=tonumber(id)
    return id and id>=1 and id<=99999999 and math.floor(id)==id and id or nil
end
-- Event-level lock (synchronised using the standard raid event record).
function SR.manualLock(id)
    local e = id and ns.Config.item(ns.Config.eventKey(id))
    return e and type(e.note)=="string" and e.note:find("SRLOCK1",1,true) ~= nil or false
end
-- One status function is the single source of truth for both buttons
-- and the explanatory label. A player who is not in the lineup is not
-- shown a red "blocked" warning; only raid start or officer lock is red.
local function assignedGroup(ev, player)
    if not ev or not ns.EventGroups then return nil end
    local who = ns.Store.bare(ns.Alts.playerOf(player or ns.me()))
    if not who or who == "" then return nil end
    local map = ns.EventGroups.players(ev)
    return map[who]
end

function SR.canManageLock(player)
    local me = player or ns.me()
    if not me or not ns.Store.can(me, "raids") then return false end
    if ns.Store.isGM(me) then return true end
    local member = ns.Store.member(me)
    return member and ns.Store.fold(member.rankName or "") == "rada" or false
end

function SR.status(id, player)
    local ev = id and ns.Raids.event(id)
    if not ev then return "unavailable", "brak rajdu" end
    if ev.cancelled then return "unavailable", "anulowany rajd" end
    local f = ns.Config.item(ns.Config.finalKey(id))
    if f and f.final then return "unavailable", "rajd juz zatwierdzony" end
    if SR.manualLock(id) then return "locked", "blokada Opiekuna lub Rady" end
    -- Early attendance approval does NOT count as start. A raid becomes
    -- red/blocked only once it is actually live or already ended.
    local raidState = ns.Raids and ns.Raids.stateOf and ns.Raids.stateOf(ev) or (((tonumber(ev.at) or 0) <= ns.now()) and "live" or "upcoming")
    if raidState == "live" or raidState == "ended" then
        return "locked", "raid sie rozpoczal"
    end
    local assigned = assignedGroup(ev, player)
    if not assigned then return "unavailable", "nie ma Ciebie w grupie" end
    if assigned.reserve then return "unavailable", "jestes na rezerwie" end
    return "open", nil, assigned
end

function SR.canReserve(id, player)
    local state, reason, assigned = SR.status(id, player)
    return state == "open", reason, assigned
end

function SR.setLocked(id, wanted, cb)
    cb=cb or function() end
    if not SR.canManageLock() then return cb(false,"Rezerwacje może zablokować Opiekun lub członek Rady z uprawnieniami rajdowymi.") end
    local e=ns.Raids.event(id)
    if not e or e.cancelled then return cb(false,"Rajd nie istnieje.") end
    if e.at <= ns.now() then return cb(false,"Rajd juz sie rozpoczal.") end
    if not ns.Config.compared() then return cb(false,"Brak synchronizacji danych gildii.") end
    return ns.Raids.edit(id,{srLock=not not wanted},cb)
end

local pctCache = {at=0, values={}}
local function attendanceStats()
    local now=ns.now()
    if now >= pctCache.at + 15 or pctCache.at == 0 then
        pctCache.at=now
        pctCache.values={}
        if ns.Attendance and ns.Attendance.summary and ns.Config.compared() then
            for _,r in ipairs(ns.Attendance.summary({days=90})) do
                pctCache.values[ns.Store.bare(r.player)]=r.pct
            end
        end
    end
    return pctCache.values
end
function SR.attendancePercent(name)
    local key=ns.Store.bare(ns.Alts.playerOf(name))
    return attendanceStats()[key]
end
function SR.attendanceText(name)
    local pct=SR.attendancePercent(name)
    return pct and ("%d%%"):format(math.floor(pct*100+0.5)) or "—"
end

function SR.mine(id)
    local me=ns.me()
    if not me or not id then return 0,0 end
    local rec=ns.Config.item(ns.Config.signupKey(id,me))
    return SR.parse(rec and rec.note)
end
function SR.quality(id)
    local get=(C_Item and C_Item.GetItemInfo) or GetItemInfo
    if get then
        local _,_,q=get(id)
        return q
    end
end
function SR.save(id,first,second,cb)
    cb=cb or function() end
    if not id then return cb(false,"Wybierz rajd.") end
    local ev=ns.Raids.event(id)
    if not ev or ev.cancelled then return cb(false,"Rajd nie istnieje.") end
    local allowed, reason = SR.canReserve(id, ns.me())
    if not allowed then
        return cb(false, reason == "raid sie rozpoczal" and "Rezerwacje dla tego rajdu zostaly zablokowane."
            or reason == "blokada Opiekuna lub Rady" and "Rezerwacje zablokowane przez Opiekuna lub Radę."
            or reason == "nie ma Ciebie w grupie" and "Nie mozesz rezerwowac lupu, bo nie ma Ciebie w tej grupie rajdowej."
            or reason == "jestes na rezerwie" and "Nie mozesz rezerwowac lupu z grupy rezerwowej."
            or "Rezerwacje dla tego rajdu sa niedostepne.")
    end
    if not ns.Config.compared() then return cb(false,"Czekam na synchronizacje gildii.") end
    local x=(first=="" or first==nil) and 0 or SR.itemID(first)
    local y=(second=="" or second==nil) and 0 or SR.itemID(second)
    if x==nil or y==nil then return cb(false,"Wpisz ID lub wklej link do przedmiotu (maksymalnie dwa).") end
    for _,item in ipairs({x,y}) do
        if item>0 then
            local quality=SR.quality(item)
            if quality==5 then return cb(false,"Przedmiotów legendarnych nie można rezerwować. Decyduje frekwencja z 90 dni.") end
            if quality==nil then return cb(false,"Brak danych o jakości #"..item..". Otwórz link do przedmiotu i ponów zapis.") end
        end
    end
    if x~=0 and x==y then return cb(false,"Wybierz dwa rozne przedmioty.") end
    local me=ns.me()
    if not me or not ns.Store.member(me) then return cb(false,"Postac musi nalezec do gildii.") end
    local existing=ns.Config.item(ns.Config.signupKey(id,me))
    local body=strip(existing and existing.note)
    local suffix=(x==0 and y==0) and "" or ("(SR:%d:%d)"):format(x,y)
    local note=body..(body~="" and suffix~="" and " " or "")..suffix
    if #note>MAX_NOTE then return cb(false,"Za dluga notatka rajdowa: skroc ja w Zapisach na rajdy.") end
    -- A player placed by the planner needs no separate signup first.
    -- For such a player create the ordinary self-owned signup, visible to
    -- all clients, while preserving the raid-group assignment.
    local mineStatus = existing and existing.status or "y"
    local minePlayer = ns.Store.bare(ns.Alts.playerOf(me))
    local assigned = ns.EventGroups and ns.EventGroups.players(ev)[minePlayer]
    if assigned and mineStatus == "n" then mineStatus = "y" end
    return ns.Raids.signUp(id,{status=mineStatus,note=note,srReplace=true},cb)
end
-- Priorytet w SoftRes na podstawie aktualnej rangi (zmiany zatwierdza lider).
-- Trzy rangi pierwszego poziomu sa rownorzedne na rajdach.
local function priority(m)
    -- Pre-raid hints only. ML confirms the actual hierarchy during distribution.
    return ns.Distribution.guild({rank=m and m.rankName},false) or 99
end
function SR.priority(name)
    local m=ns.Store.member(name)
    return priority(m), (m and ns.Store.isGM(name)) and "Opiekun" or (m and m.rankName or "Inna ranga")
end
function SR.reservations(id)
    local out={}
    if not id then return out end
    local ev=ns.Raids.event(id)
    if not ev then return out end
    local latest={}
    local groupPlayers = ns.EventGroups and ns.EventGroups.players(ev,true) or {}
    ns.Config.each("N",function(_,n)
        local a,b=SR.parse(n.note)
        if a==0 and b==0 then return end
        if n.status=="n" then a,b=0,0 end
        local player=ns.Alts.playerOf(n.char)
        local key=ns.Store.bare(player)
        local position=groupPlayers[key]
        -- Deleted/bench players cannot retain an active NEED claim.
        if not position or position.reserve then return end
        local stamp=tonumber(n.t or n.signed) or 0
        local prev=latest[key]
        if not prev or stamp>prev.stamp or (stamp==prev.stamp and n.char<prev.char) then
            latest[key]={stamp=stamp,char=n.char,player=player,a=a,b=b,leader=position.raidLeader,signed=n.signed or n.t}
        end
    end,id)
    for key,entry in pairs(latest) do
        local player,a,b=entry.player,entry.a,entry.b
        local score,rank=SR.priority(player)
        for slot,item in ipairs({a,b}) do
            if item>0 and (slot==1 or b~=a) and SR.quality(item)~=5 then
                out[#out+1]={item=item,slot=slot,player=player,char=entry.char,
                    leader=entry.leader,priority=score,rank=rank,signed=entry.signed, key=key}
            end
        end
    end
    table.sort(out,function(a,b)
        if a.item~=b.item then return a.item<b.item end
        if a.leader~=b.leader then return not not a.leader end
        if a.priority~=b.priority then return a.priority<b.priority end
        if a.signed~=b.signed then return (tonumber(a.signed) or 0)<(tonumber(b.signed) or 0) end
        return a.player<b.player
    end)
    return out
end
function SR.itemText(id)
    local name
    if GetItemInfo then
        local ok, result=pcall(GetItemInfo,id)
        if ok then name=result end
    end
    return (name and (name.." (#"..id..")")) or ("Przedmiot #"..id)
end
function SR.claimants(id)
    local out={}
    for _,r in ipairs(SR.reservations(id)) do
        local list=out[r.item] or {}
        out[r.item]=list
        list[#list+1]=r
    end
    return out
end
