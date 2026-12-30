-- Raid duplicates: a player in more than one lineup of the same raid in one
-- reset week (Wednesday to Tuesday). A raid's type comes from its event
-- (Raids.typeOf), before any guess from its title.
local _, ns = ...
local L = ns.L
local R,G,C = ns.Raids,ns.EventGroups,ns.Config
local function instance(e)
    local v=R.typeOf(e)
    return v and v.key
end
local function week(t)
    return ns.Time.dayNumber(t)-(ns.Time.realm(t).wday-4)%7
end
local function key(name)
    return ns.Realms.key(ns.Alts.playerOf(ns.Store.canonical(name) or name) or name)
end
local function when(e)
    return e.title.." ("..ns.Time.format(e.at,true)..")"
end
local function eligible(e)
    if not e or e.removed or e.cancelled or R.stateOf(e)=="ended" then return false end
    local f=C.item(C.finalKey(e.id))
    return not (f and f.final)
end
-- Only matching events with actual groups need a projection on assignment.
function R.otherGroups(e)
    local found={}
    local kind=instance(e)
    if not kind or not eligible(e) then return found end
    local w=week(e.at)
    C.each("E",function(_,other)
        if other.id==e.id or instance(other)~=kind or not eligible(other)
            or week(other.at)~=w or #G.forEvent(other)==0 then return end
        local r=G.roster(R.event(other.id))
        for _,g in ipairs(r.groups) do
            if not g.reserve then
                local label=when(other).." / "..g.label
                local gone={}
                for name in pairs(C.leavingGroup(g.id) or {}) do gone[key(name)]=true end
                for _,row in ipairs(r.rows[g.id]) do
                    if not row.cant and not gone[key(row.player)] then found[key(row.player)]=label end
                end
            end
        end
    end)
    return found
end
-- UI only. Keep the write-time otherGroups check independent of these snapshots.
local cache
local empty = {}
local function dirty(bucket)
    bucket.since = bucket.since or GetTime()
end

function R.invalidateAssignments(k)
    if not cache then return end
    if not k or k:sub(1,2)=="L:" or k=="P" then cache=nil return end
    local id = k:match("^[NM]:([^:]+):") or k:match("^[EF]:(.+)$")
    local group = k:match("^G%d+$")
    if not id and not group then return end
    for _,b in pairs(cache.buckets) do
        local old = b.events[id]
        if old then old.changed=true end
        -- An edited event can enter a different week or instance.
        if old or group or k:sub(1,2)=="E:" or k:sub(1,2)=="F:" then dirty(b) end
    end
end

local function matches(old, groups)
    if not old or old.changed or #old.groups ~= #groups then return false end
    for i,g in ipairs(groups) do
        if old.groups[i] ~= g.group then return false end
    end
    return true
end

local function project(e, groups, roster)
    local entry={groups={}, players={}}
    for i,g in ipairs(groups) do
        entry.groups[i]=g.group
        if not g.reserve then
            roster=roster or G.roster(e,groups)
            local label=when(e).." / "..g.label
            for _,row in ipairs(roster.rows[g.id]) do
                if not row.cant then entry.players[key(row.player)]=label end
            end
        end
    end
    return entry
end

local function rebuild(b, list, rosters)
    local events, index, expires = {}, {}, math.huge
    for _,e in ipairs(list) do
        -- The visible events list already excludes finalized and removed raids.
        if not e.cancelled and e.state~="ended" and instance(e)==b.kind and week(e.at)==b.week then
            local current = rosters[e.id]
            local groups = current and current.groups or G.forEvent(e)
            local entry = b.events[e.id]
            if not matches(entry,groups) then entry=project(e,groups,current) end
            events[e.id]=entry
            expires=math.min(expires,e.ends)
            for player,label in pairs(entry.players) do
                local hit=index[player]
                if not hit then index[player]={id=e.id,label=label}
                elseif not hit.second then hit.second=label end
            end
        end
    end
    b.events,b.index,b.expires,b.since=events,index,expires,nil
end

local function wake(b)
    b.pending=nil
    if cache and cache.active==b and b.since and ns.UI.currentTab()=="raids" then
        ns.UI.refresh()
    end
end

function R.displayAssignments(e,list,rosters)
    local kind=instance(e)
    if not kind or e.cancelled or e.state=="ended" then return empty end
    local now,guild,auth=ns.now(),ns.guildKey(),ns.Store.authorizationRevision()
    local reset=week(now)
    if not cache or cache.guild~=guild or cache.auth~=auth or cache.reset~=reset then
        cache={guild=guild,auth=auth,reset=reset,buckets={},count=0}
    end
    local w=week(e.at)
    local token=kind..":"..w
    local b=cache.buckets[token]
    if not b then
        -- Bound memory even when browsing many weeks of scheduled events.
        if cache.count>=8 then
            local oldest
            for k,v in pairs(cache.buckets) do
                if not oldest or v.used<cache.buckets[oldest].used then oldest=k end
            end
            cache.buckets[oldest]=nil
            cache.count=cache.count-1
        end
        b={kind=kind,week=w,events={}}
        cache.buckets[token]=b
        cache.count=cache.count+1
    end
    local time=GetTime()
    b.used=time
    cache.active=b
    local refresh=not b.index or now>=b.expires or not b.events[e.id]
    if b.since and not refresh then
        local delay=0.3-(time-b.since)
        if delay>0.00001 then
            if not b.pending then
                b.pending=true
                ns.Performance.after("Raid markers debounce",delay,function() wake(b) end)
            end
        else refresh=true end
    end
    if refresh then ns.Performance.call("Raid markers rebuild",rebuild,b,list,rosters) end
    return {index=b.index,selected=e.id}
end

function R.assignmentLabel(found,player)
    if found.selected and type(found.index)=="table" then
        local hit=found.index[key(player)]
        if not hit then return end
        if hit.id==found.selected then return hit.second end
        return hit.label
    end
    if next(found) then return found[key(player)] end
end
function R.otherGroup(e,player,found)
    local label=R.assignmentLabel(found or R.otherGroups(e),player)
    if label then return L["%s already has a lineup: %s"]:format(player, label) end
end

-- Also protect direct Planner edits to event-linked groups.
function G.checkNewMembers(item,current)
    local tag,n=G.parseName(item.name)
    if not tag or n==999 then return end
    local prior=current and not current.deleted and G.parseName(current.name)==tag and current.members or {}
    local added={}
    for name in pairs(item.members) do if not prior[name] then added[key(name)]=name end end
    if not next(added) then return end
    local event
    C.each("E",function(_,e)
        if eligible(e) and G.parseName(G.reserveName(e))==tag then event=e end
    end)
    if event and instance(event) then
        local reason=R.checkAddedLevels(event,added)
        if reason then return reason end
        local found=R.otherGroups(event)
        for _,name in pairs(added) do
            local why=R.otherGroup(event,name,found)
            if why then return why end
        end
    end
end

function R.duplicatePlan(id,player)
    if not R.canManageReserve() or not ns.Store.can(ns.me(),"build") then
        return nil,L["You need the reserve and group rights."]
    end
    if R.readiness()~="ready" or not C.synced() then return nil,L["Wait for the sync to finish."] end
    local base=R.event(id)
    if not eligible(base) then return nil,L["That raid isn't available any more."] end
    local kind,w=instance(base),week(base.at)
    if not kind then return nil,L["Edit the event and pick its raid type (with the icon)."] end
    local events,active,scope,owners={},{},{},{}
    for _,ev in ipairs(R.events()) do
        if eligible(ev) and instance(ev)==kind and week(ev.at)==w then
            local r=G.roster(ev)
            local data={ev=ev,r=r,players={},remove={}}
            events[#events+1]=data
            local function add(p)
                local k=key(p.player)
                data.players[k]=p
                if ev.id==id then scope[k]=true end
                return k
            end
            for _,list in pairs(ev.signups) do for _,p in ipairs(list) do add(p) end end
            for _,p in ipairs(r.waiting) do add(p) end
            for _,p in ipairs(r.reserve) do add(p) end
            for _,g in ipairs(r.groups) do
                if owners[g.id] then return nil,L["A group matches several raids. Fix its link in the group layout."] end
                owners[g.id]=ev.id
                if not g.reserve then
                    for _,p in ipairs(r.rows[g.id]) do
                        local k=add(p)
                        if not p.cant then
                            active[k]=active[k] or {}
                            table.insert(active[k],when(ev).." / "..g.label)
                        end
                    end
                end
            end
        end
    end
    local plan={groups={},edits={},moves={},conflicts={},lines={}}
    local only=player and key(player)
    if only and scope[only] and active[only] and #active[only]==1 then plan.keep=player.." - "..active[only][1] end
    for k,list in pairs(active) do
        if scope[k] and (not only or k==only) and #list>1 then
            plan.conflicts[#plan.conflicts+1]=k..": "..table.concat(list," + ")
        end
    end
    for _,d in ipairs(events) do
        local ev=d.ev
        local names={}
        for k,p in pairs(d.players) do
            local g=d.r.assigned[k]
            if scope[k] and (not only or only==k) and active[k] and #active[k]==1
                and ev.state=="upcoming" and (not g or g.reserve) then
                if k~=ns.Store.bare(p.player) then return nil,L["Ambiguous name: %s"]:format(p.player) end
                local s=p.signup or p
                d.remove[k]=true
                names[#names+1]=p.player
                plan.edits[#plan.edits+1]={C.musterKey(ev.id,p.player),
                    {lane="x",at=ev.at,reserveResetAt=math.max(s.t or 0,p.t or 0)}}
                plan.moves[#plan.moves+1]={ev.id,p.player,p.lane=="b" and "Rezerwa" or "Zapisy"}
                plan.lines[#plan.lines+1]=table.concat({ev.id,when(ev),p.player,s.t or 0,p.t or 0,active[k][1]},"|")
            end
        end
        if #names>0 then
            table.sort(names)
            plan[#plan+1]=when(ev).." - "..table.concat(names,", ")
            for _,g in ipairs(d.r.groups) do
                if g.reserve then
                    local keep,changed={},false
                    for name,yes in pairs(g.group.members) do
                        if d.remove[key(name)] then changed=true else keep[name]=yes end
                    end
                    if changed then
                        if not G.parseName(g.group.name) then return nil,L["Link the old reserve to its raid first."] end
                        plan.groups[#plan.groups+1]={id=g.id,expected={t=g.group.t,by=g.group.by},
                            def={name=g.group.name,size=g.group.size,visible=g.group.visible,members=keep}}
                        plan.lines[#plan.lines+1]=g.id.."|"..g.group.t.."|"..g.group.by
                    end
                end
            end
        end
    end
    table.sort(plan.lines)
    plan.signature=table.concat(plan.lines,"\n")
    return plan
end
function R.applyDuplicates(id,player,signature)
    local p,why=R.duplicatePlan(id,player)
    if not p then return false,why end
    if p.signature~=signature or #p.edits==0 then return false,L["The lineup or signups have changed. Check again."] end
    local ok,reason=C.clearRaidReserve(p.groups,p.edits)
    if not ok then return false,reason end
    for _,m in ipairs(p.moves) do G.recordMove(m[1],m[2],m[3],"Wypisany - inny sklad",false) end
    return true,L["Duplicates removed: %d"]:format(#p.edits)
end
