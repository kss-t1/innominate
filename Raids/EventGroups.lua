-- INNOMINATE: stable event-linked raid groups and non-raiding reserve.
local _, ns = ...
local G = {}
ns.EventGroups = G

local function clean(title)
    return ns.Store.cleanGroupName(title or "Rajd")
end
-- An event ID begins with a timestamp, followed by the creator's name.
-- The old last-four-characters shortcut would collide on every event
-- created by the same person. A six-digit base36 timestamp is stable,
-- compact and distinct for raids created seconds apart.
local function eventTag(ev)
    local n = tonumber(type(ev.id)=="string" and ev.id:match("^(%d+)")) or 0
    local alphabet="0123456789abcdefghijklmnopqrstuvwxyz"
    local out=""
    repeat
        local remainder=n%36
        out=alphabet:sub(remainder+1,remainder+1)..out
        n=math.floor(n/36)
    until n==0
    return out:sub(-6)
end
-- Event ID stays in the stored guild group name to avoid mixing raids.
-- Only the presentation layer hides this non-user-facing fragment.
-- Compact name metadata fits the existing 24-character group field. Older
-- tagged names remain readable. The stable tag is not part of the editor.
function G.parseName(value)
    if type(value) ~= "string" then return nil end
    local label, tag, number, leader = value:match("^(.-)#([0-9a-z]+)/g(%d+)!?(%d*)$")
    if tag then return tag, tonumber(number), label, tonumber(leader) end
    label, tag = value:match("^(.-)#([0-9a-z]+)/r$")
    if tag then return tag, 999, label end
    local tail
    label, tag, number, tail = value:match("^(.-)#([0-9a-z]+)%s*/%s*Grupa%s+(%d+)(.*)$")
    if tag then
        local n=tonumber(number)
        return tag,n, label:gsub("%s*/%s*$", "") .. " / Grupa " .. number .. tail
    end
    label, tag = value:match("^(.-)#([0-9a-z]+)%s*/%s*Rezerwa$")
    if tag then return tag,999,label .. " / Rezerwa" end
end
function G.displayName(value)
    if type(value) ~= "string" then return value end
    local tag, _, label = G.parseName(value)
    return tag and label or value
end
local function memberNames(members)
    local names={}
    for name,yes in pairs(members or {}) do if yes then names[#names+1]=name end end
    table.sort(names,function(a,b)
        local aa,bb=ns.Store.bare(a),ns.Store.bare(b)
        if aa~=bb then return aa<bb end
        return a<b
    end)
    return names
end
function G.leaderOf(group)
    if not group then return nil end
    local _, n, _, index=G.parseName(group.name)
    if not index or n==999 then return nil end
    return memberNames(group.members)[index]
end
function G.linkedName(tag,n,label,index)
    local suffix="#"..tag..(n==999 and "/r" or ("/g"..n))
    -- Reserve room for leader metadata so setting/removing a leader doesn't truncate a custom name.
    local limit=24-#suffix-(n~=999 and 3 or 0)
    if index and n~=999 then suffix=suffix.."!"..index end
    label=ns.Store.clean((label or (n==999 and "Rezerwa" or "Grupa "..n)):gsub("#", ""),math.max(1,limit))
    if label=="" then label=n==999 and "Rezerwa" or "Grupa "..n end
    return label..suffix
end
function G.renameName(old,name)
    local tag,n=G.parseName(old)
    if not tag then return ns.Store.cleanGroupName(name) end
    if name==G.displayName(old) then return old end
    return G.linkedName(tag,n,name)
end
-- Only explicit user edits write leader metadata. Preserve the actual
-- person (not the old index) when members are added, removed or reordered.
function G.prepareGroupName(name,members,current,leader)
    local tag,n,label,index=G.parseName(name)
    if not tag or n==999 then return name end
    local oldTag,oldN=G.parseName(current and current.name)
    if leader==nil and oldTag==tag and oldN==n then leader=G.leaderOf(current) end
    if leader==nil and index then leader=memberNames(members)[index] end
    if not leader and not index and not (current and G.leaderOf(current)) then return name end
    local selected
    if type(leader)=="string" then
        for i,member in ipairs(memberNames(members)) do
            if ns.Realms.same(member,leader) then selected=i; break end
        end
    end
    if not name:match("/g%d+") and label:match(" / Grupa "..n.."$") then label="Grupa "..n end
    return G.linkedName(tag,n,label,selected)
end
function G.prefix(ev)
    if not ev or not ev.id then return nil end
    return ns.Store.clean(clean(ev.title),6) .. "#" .. eventTag(ev) .. " / Grupa "
end
function G.reserveName(ev)
    if not ev or not ev.id then return nil end
    return ns.Store.clean(clean(ev.title),6) .. "#" .. eventTag(ev) .. " / Rezerwa"
end
function G.forEvent(ev)
    local out = {}
    if not ev or not ns.Config then return out end
    local wanted=eventTag(ev)
    local legacy=clean(ev.title):sub(1,13):match("^(.-)%s*$")
    for id=1,10 do
        local g = ns.Config.groupView(id)
        if g and type(g.name) == "string" then
            local tag,n,label=G.parseName(g.name)
            if tag then
                if tag~=wanted then n=nil end
            else
                -- Older untagged names, including the duplicated slash
                -- produced by the former editor. Never use a tagged name
                -- from a different event as a fallback.
                local prefix,tail=g.name:match("^(.-)%s*/%s*Grupa%s+(%d+)$")
                if prefix then prefix=prefix:gsub("%s*/%s*$", "") end
                if prefix==legacy or prefix==ev.title then n=tonumber(tail) end
                if g.name==legacy.." / Rezerwa" or g.name==ev.title.." / Rezerwa" then n=999 end
            end
            if n then
                local count=0
                for _,yes in pairs(g.members or {}) do if yes then count=count+1 end end
                local default="Grupa "..n
                local shown=not g.name:match("/g%d+") and label and label:match(" / Grupa "..n.."$") and default or label or default
                out[#out+1]={id=id,number=n,label=n==999 and "Rezerwa" or shown,group=g,count=count,size=g.size or 10,reserve=n==999}
            end
        end
    end
    table.sort(out,function(a,b) if a.number==b.number then return a.id<b.id end return a.number<b.number end)
    return out
end
function G.relink(ev,id)
    if not ev or ev.state=="ended" or ev.state=="cancelled" or not ns.Raids.canManage() or not ns.Store.can(ns.me(),"build") or not ns.Config.synced() then return false,"Brak uprawnien lub rajd zamkniety." end
    local g=ns.Config.groupView(id)
    if not g then return false,"Grupa nie istnieje." end
    local tag=G.parseName(g.name)
    if tag and tag~=eventTag(ev) then return false,"Grupa jest przypisana do innego wydarzenia." end
    for _,other in ipairs(ns.Raids.events({all=true})) do
        if other.id~=ev.id then
            for _,entry in ipairs(G.forEvent(other)) do
                if entry.id==id then return false,"Grupa jest powiazana z innym rajdem." end
            end
        end
    end
    local used={}
    for _,entry in ipairs(G.forEvent(ev)) do
        if entry.id==id then return true,"Grupa juz polaczona." end
        used[entry.number]=true
    end
    local n=1; while used[n] do n=n+1 end
    return ns.Config.setGroup(id,{name=G.linkedName(eventTag(ev),n,G.displayName(g.name)),size=g.size,visible=g.visible,members=g.members},nil,{t=g.t,by=g.by})
end
function G.setLeader(ev,id,player)
    if not ev or ev.state=="ended" or ev.state=="cancelled" or not ns.Raids.canManage() or not ns.Store.can(ns.me(),"build") or not ns.Config.synced() then return false,"Brak uprawnien lub rajd zamkniety." end
    for _,entry in ipairs(G.forEvent(ev)) do
        if entry.id==id and not entry.reserve then
            local g=entry.group
            local target=false
            if player then
                for name,yes in pairs(g.members or {}) do
                    if yes and ns.Realms.same(ns.Alts.playerOf(name),ns.Alts.playerOf(player)) then target=name; break end
                end
                if not target then return false,"Gracz nie nalezy do tej grupy." end
            end
            local name=g.name
            if not G.parseName(name) then name=G.linkedName(eventTag(ev),entry.number,G.displayName(name)) end
            return ns.Config.setGroup(id,{name=name,size=g.size,visible=g.visible,members=g.members,raidLeader=target},nil,{t=g.t,by=g.by})
        end
    end
    return false,"Nie znaleziono grupy."
end
function G.players(ev,withLeader)
    local result, active = {}, false
    for _, group in ipairs(G.forEvent(ev)) do
        if not group.reserve then active=true end
        local lead=withLeader and not group.reserve and G.leaderOf(group.group)
        local leaderKey=lead and ns.Store.bare(ns.Alts.playerOf(ns.Store.canonical(lead)))
        for member in pairs(group.group.members or {}) do
            local player=ns.Alts.playerOf(ns.Store.canonical(member))
            local key=ns.Store.bare(player)
            local prev=result[key]
            if not (ev.withdrawnPlayers and ev.withdrawnPlayers[key]) and (not prev or (prev.reserve and not group.reserve)) then
                result[key]={player=player, reserve=group.reserve, group=group.label,groupId=group.id,groupNumber=group.number,raidLeader=leaderKey==key}
            end
        end
    end
    return result, active
end


-- The shared Config groups are the source of the active raid roster.
-- Legacy lanes remain for old clients, attendance and recovering old
-- unassigned signups. No network writes or timers during this projection.
function G.roster(ev, linkedGroups)
    local r = {groups=linkedGroups or G.forEvent(ev), rows={}, assigned={}, waiting={}, reserve={}, active=0, occupied=0, capacity=0, reserveKeys={}}
    local function key(name)
        return ns.Realms.key(ns.Alts.playerOf(ns.Store.canonical(name) or name))
    end
    local byPlayer = {}
    for _, lane in ipairs({"c", "b"}) do
        for _, p in ipairs(ev.lineup[lane] or {}) do byPlayer[key(p.player)] = p end
    end
    for _, status in ipairs({"y", "m", "l", "n"}) do
        for _, p in ipairs(ev.signups[status] or {}) do
            byPlayer[key(p.player)] = {player=p.player, signup=p, role=p.role, offRole=p.offRole, cant=false}
        end
    end
    -- Non-reserve groups come first, then reserve. An account counts once.
    for _, g in ipairs(r.groups) do
        if not g.reserve then r.capacity = r.capacity + g.size end
        local rows = {}; r.rows[g.id] = rows
        local leader=G.leaderOf(g.group)
        local leaderKey=leader and key(leader)
        for name, yes in pairs(g.group.members or {}) do
            local player = ns.Alts.playerOf(ns.Store.canonical(name) or name) or name
            local k = key(player)
            if yes and k and not r.assigned[k] and not (ev.withdrawnPlayers and ev.withdrawnPlayers[ns.Store.bare(player)]) then
                local src = byPlayer[k]
                local m = ns.Store.member(player)
                local cant = src and (src.cant or (not src.lane and src.signup and src.signup.status == "n" and
                    (src.signup.t or 0) > (g.group.t or 0))) or false
                local p = {player=player, signup=src and src.signup, role=src and src.role or (m and m.tag and m.tag.role),
                    offRole=src and src.offRole, cant=cant, by=src and src.by or g.group.by,
                    lane=g.reserve and "b" or "c", raidLeader=not g.reserve and leaderKey==k, groupId=g.id, storedName=leaderKey==k and leader or name}
                r.assigned[k] = g
                rows[#rows+1] = p
                if g.reserve then r.reserve[#r.reserve+1] = p
                else r.occupied=r.occupied+1; if not p.cant then r.active=r.active+1 end end
            end
        end
        table.sort(rows,function(a,b) return a.player<b.player end)
    end
    for _, p in ipairs(ev.lineup.c or {}) do
        if not r.assigned[key(p.player)] then r.waiting[#r.waiting+1]=p end
    end
    for _, p in ipairs(ev.lineup.b or {}) do
        if not r.assigned[key(p.player)] then r.reserve[#r.reserve+1]=p end
    end
    -- Status n is a player's willingness to be a substitute, not a placement.
    -- Only an explicit group or M lane b belongs in the official reserve.
    for _, p in ipairs(r.reserve) do r.reserveKeys[key(p.player)] = true end
    -- Before groups are created, show the nominal single-raid size.
    if r.capacity == 0 then r.capacity = ev.size or 0 end
    return r
end


-- Local, account-wide audit of explicit moves in this guild. Do not add
-- another protocol or periodic roster scan for a ten-entry UI history.
local function historyBucket(id, create)
    local db, guild = ns.db, ns.guildKey()
    if not db or not guild or not id then return nil end
    if create then
        db.raidMoveHistory = db.raidMoveHistory or {}
        db.raidMoveHistory[guild] = db.raidMoveHistory[guild] or {}
    end
    local raids = db.raidMoveHistory and db.raidMoveHistory[guild]
    if not raids then return nil end
    if create then
        raids[id] = raids[id] or { entries = {} }
    end
    return raids[id], raids
end

function G.moveHistory(id)
    local record = historyBucket(id, false)
    return record and record.entries or {}
end

-- Read the actual effective placement, including the virtual reserve.
local function location(id, player)
    local ev=ns.Raids.event(id)
    if not ev then return nil end
    local key=ns.Realms.key(ns.Alts.playerOf(ns.Store.canonical(player) or player))
    local roster=G.roster(ev)
    local group=roster.assigned[key]
    if group then return group.reserve and "Rezerwa" or group.label end
    if roster.reserveKeys[key] then return "Rezerwa" end
    return "Zapisy"
end

-- Used by a successful bulk action; no event rescan per history entry.
function G.recordMove(id, player, before, after, partial)
    if before == after then return end
    local record, raids = historyBucket(id, true)
    if record then
        local now = ns.now()
        record.updated = now
        table.insert(record.entries, 1, { at=now, by=ns.me(), player=player,
            from=before, to=after, partial=partial })
        while #record.entries > 10 do table.remove(record.entries) end
        -- Bound retained events; prune only when a real move is made.
        local count, oldest, oldestTime = 0, nil, math.huge
        for eventId, r in pairs(raids) do
            if eventId ~= id and (tonumber(r.updated) or 0) < now - 90*86400 then
                raids[eventId] = nil
            else
                count = count + 1
                if eventId ~= id and (tonumber(r.updated) or 0) < oldestTime then
                    oldest, oldestTime = eventId, tonumber(r.updated) or 0
                end
            end
        end
        if count > 100 and oldest then raids[oldest] = nil end
    end
end

function G.trackMove(id, player, action)
    local before = location(id, player)
    local ok, why = action()
    local after = location(id, player)
    if before and after and before ~= after then
        G.recordMove(id, player, before, after, not ok)
    end
    return ok, why
end

-- Approved raid groups are temporary: the signed F record is their
-- permanent attendance snapshot. The event E stays for 90-day history.
-- An older untagged group could belong to multiple same-title raids,
-- therefore only groups carrying this event's unique tag are removed.
local cleanupBusy = false
function G.cleanupFinalized()
    if cleanupBusy or not ns.Config or not ns.Config.compared() then return 0 end
    if not (ns.Store and ns.Store.can(ns.me(), "build")) then return 0 end
    cleanupBusy = true
    local changes = {}
    local used = {}
    ns.Config.each("E", function(_, ev)
        if not ev.removed then
            local f = ns.Config.item(ns.Config.finalKey(ev.id))
            if f and f.final then
                local prefix, reserve = G.prefix(ev), G.reserveName(ev)
                for _, entry in ipairs(G.forEvent(ev)) do
                    local name = entry.group.name or ""
                    if G.parseName(name)==eventTag(ev) and not used[entry.id] then
                        used[entry.id] = true
                        changes[#changes+1] = {
                            id=entry.id, def=false,
                            expected={ t=entry.group.t, by=entry.group.by },
                        }
                    end
                end
            end
        end
    end)
    local count = 0
    if #changes > 0 then
        ns.Config.setGroups(changes, function(_, ok)
            if ok then count = count + 1 end
        end)
    end
    cleanupBusy = false
    return count
end

-- The officer who logs on later also cleans up any confirmed groups
-- left by a raid leader without build permissions. Coalesce messages.
local cleanupScheduled = false
local lastRevision
ns.onChange(function()
    if not (ns.Store and ns.Store.can(ns.me(), "build")) then lastRevision=nil; return end
    local revision=ns.Config.performanceRevision()
    if revision==lastRevision and ns.notifiedItemsOnly() then return end
    if cleanupScheduled then return end
    cleanupScheduled = true
    C_Timer.After(2, function()
        cleanupScheduled = false
        local function run()
            if not ns.Access.allowed() then return end
            lastRevision=ns.Config.performanceRevision()
            G.cleanupFinalized()
        end
        if ns.Performance.inCombat() then ns.Performance.defer("group-cleanup",run) else run() end
    end)
end)
