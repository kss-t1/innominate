-- INNOMINATE SoftRes: two NEED reservations per player and raid.
-- Uses the already authenticated, synchronised N signup note on the wire,
-- so no extra protocol kind and no unauthorized writes of other players.
-- An entry is an expressed preference, NEVER an automatic loot transfer.
local _, ns = ...
local L = ns.L
local SR = {}
ns.SoftRes = SR
local MAX_NOTE = 60
local TAG = "%s*%(SR:%d+:%d+%)"
local function strip(note)
    return (tostring(note or ""):gsub(TAG, "")):match("^%s*(.-)%s*$") or ""
end
-- Alliance guild: accept legacy Horde head picks without rewriting synced notes.
local function allianceItem(id)
    return id == 18422 and 18423 or id
end
function SR.parse(note)
    local a,b = tostring(note or ""):match("%(SR:(%d+):(%d+)%)")
    a,b = allianceItem(tonumber(a) or 0), allianceItem(tonumber(b) or 0)
    if a == 18423 and b == a then b = 0 end
    return a,b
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
    id=allianceItem(tonumber(id))
    return id and id>=1 and id<=99999999 and math.floor(id)==id and id or nil
end
-- Event-level lock (synchronised using the standard raid event record).
function SR.manualLock(id)
    local e = id and ns.Config.item(ns.Config.eventKey(id))
    return e and type(e.note)=="string" and e.note:find("SRLOCK1",1,true) ~= nil or false
end
function SR.isLocked(ev,raw)
    if not ev then return false end
    local state=ns.Raids.stateOf(ev)
    raw=raw or ns.Config.item(ns.Config.eventKey(ev.id))
    if state=="ended" or (raw and raw.note and raw.note:find("SRLOCK1",1,true)) then return true end
    return state=="live" and not (raw and raw.note and raw.note:find("SROPEN1",1,true))
end
function SR.canToggle(ev)
    if not ev or ev.cancelled or ns.Raids.stateOf(ev)=="ended" then return false end
    local f=ns.Config.item(ns.Config.finalKey(ev.id))
    return not (f and f.final)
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
    if SR.manualLock(id) then return "locked", L["locked by the Opiekun or Rada"] end
    if SR.isLocked(ev) then
        return "locked", "raid sie rozpoczal"
    end
    local assigned = assignedGroup(ev, player)
    if not assigned then return "unavailable", "nie ma Ciebie w grupie" end
    if assigned.reserve then return "unavailable", "jestes na rezerwie" end
    if not player or ns.Realms.same(player,ns.me()) then
        local signup=ev.mine and ev.mine.signup
        if not signup or not signup.gsSpec then return "unavailable",L["add your specialization and GS in the raid signup"] end
        if not ns.Realms.same(signup.char,ns.me()) then return "unavailable",L["log in on %s"]:format(ns.shortName(signup.char)) end
    end
    return "open", nil, assigned
end

function SR.canReserve(id, player)
    local state, reason, assigned = SR.status(id, player)
    return state == "open", reason, assigned
end

function SR.setLocked(id, wanted, cb)
    cb=cb or function() end
    if not SR.canManageLock() then return cb(false,L["Reservations can be locked by the Opiekun or a Rada member with raid rights."]) end
    local e=ns.Raids.event(id)
    if not e or e.cancelled then return cb(false,"Rajd nie istnieje.") end
    if not SR.canToggle(e) then return cb(false,L["The raid has ended or been approved."]) end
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
            or reason == L["locked by the Opiekun or Rada"] and L["Reservations locked by the Opiekun or Rada."]
            or reason == "nie ma Ciebie w grupie" and "Nie mozesz rezerwowac lupu, bo nie ma Ciebie w tej grupie rajdowej."
            or reason == "jestes na rezerwie" and "Nie mozesz rezerwowac lupu z grupy rezerwowej."
            or reason or L["Reservations for this raid are unavailable."])
    end
    if not ns.Config.compared() then return cb(false,"Czekam na synchronizacje gildii.") end
    local x=(first=="" or first==nil) and 0 or SR.itemID(first)
    local y=(second=="" or second==nil) and 0 or SR.itemID(second)
    if x==nil or y==nil then return cb(false,"Wpisz ID lub wklej link do przedmiotu (maksymalnie dwa).") end
    for _,item in ipairs({x,y}) do
        if item>0 then
            local quality=SR.quality(item)
            if quality==5 then return cb(false,L["Legendary items cannot be reserved. 90-day attendance decides."]) end
            if quality==nil then return cb(false,L["No quality data for #%s. Open the item link and save again."]:format(item)) end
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
    -- A loot-only edit preserves the active signup and its GS.
    local mineStatus = existing and existing.status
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
    return priority(m), (m and ns.Store.isGM(name)) and "Opiekun" or (m and m.rankName or L["Other rank"])
end
function SR.reservations(id,ev,groups)
    local out={}
    if not id then return out end
    ev=ev or ns.Raids.event(id)
    if not ev then return out end
    local latest={}
    local groupPlayers = groups or ns.EventGroups and ns.EventGroups.players(ev,true) or {}
    -- Fold before parsing SR: an older alt must not keep a reservation
    -- after the active signup changes to a character with no SR.
    local records={}
    ns.Config.each("N",function(_,n) records[#records+1]=n end,id)
    for _,winner in pairs(ns.Raids.foldSignups(records)) do
        local n,player=winner.item,winner.player
        local key=ns.Store.bare(player)
        local position=groupPlayers[key]
        local a,b=SR.parse(n.note)
        if position and not position.reserve and not ns.Raids.isWithdrawn(n)
            and (a>0 or b>0) then
            latest[key]={char=n.char,gsSpec=n.gsSpec,player=player,a=a,b=b,leader=position.raidLeader,signed=n.signed or n.t}
        end
    end
    for key,entry in pairs(latest) do
        local player,a,b=entry.player,entry.a,entry.b
        local score,rank=SR.priority(player)
        for slot,item in ipairs({a,b}) do
            if item>0 and (slot==1 or b~=a) and SR.quality(item)~=5 then
                out[#out+1]={item=item,slot=slot,player=player,char=entry.char,gsSpec=entry.gsSpec,
                    leader=entry.leader,priority=score,rank=rank,signed=entry.signed, key=key}
            end
        end
    end
    table.sort(out,function(a,b)
        if a.item~=b.item then return a.item<b.item end
        if (not not a.leader)~=(not not b.leader) then return not not a.leader end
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
function SR.claimants(id,ev,groups)
    local out={}
    for _,r in ipairs(SR.reservations(id,ev,groups)) do
        local list=out[r.item] or {}
        out[r.item]=list
        list[#list+1]=r
    end
    return out
end
