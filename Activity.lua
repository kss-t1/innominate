-- Daily guild activity, v1.7.5. Uses existing roster reads, never requests one.
-- Per UTC day: union of character IDs, max of actually observed online counts.
-- All transport is low-priority, bounded, staggered and uses the existing token bucket.
local _, ns = ...
local A = { revision = 0 }
ns.Activity = A
local DAY, KEEP, LIMIT, TAG = 86400, 7, 2000, "J"
local MAX_PAYLOAD, PERIOD, STEP, REPAIR_AFTER = 225, 1200, 60, 7200
local function today(stamp) return math.floor((stamp or ns.now()) / DAY) end
local function allowed() return ns.db and ns.Access.allowed() and ns.guildKey() end
local function changed() A.revision = A.revision + 1 end
local function validID(id)
    return type(id) == "string" and #id <= 100 and #id > 2 and not id:find("[,;%c]")
        and (id:match("^Player%-%w[%w%-]*$") or id:sub(1,2) == "N:")
end
local function charID(m)
    if validID(m.guid) then return m.guid end
    local id = type(m.name)=="string" and "N:"..m.name
    return validID(id) and id or nil
end
local function newDay() return {ids={}, sent={}, n=0, approx=false} end
local function put(d,id)
    if not validID(id) or d.ids[id] or d.n >= LIMIT then return false end
    d.ids[id], d.n = true, d.n+1
    return true
end
local function prune(h,t)
    local dirty = false
    for k in pairs(h) do
        local x=tonumber(k)
        if not x or x<t-KEEP+1 or x>t then h[k]=nil; dirty=true end
    end
    if dirty then changed() end
end
local function history(create, t)
    local key = allowed()
    if not key then return nil end
    local db=ns.db
    if not db.activityV2 then
        if not create then return nil end
        db.activityV2={}
    end
    if not db.activityV2[key] and create then
        local h={}
        local old=db.activityDaily and db.activityDaily[key]
        -- Previous versions inferred days from last logon; retain them, labelled estimated.
        if type(old)=="table" then
            for k,ids in pairs(old) do
                local day=tonumber(k)
                if day and day>=t-KEEP+1 and day<=t and type(ids)=="table" then
                    local d=newDay()
                    for id,seen in pairs(ids) do
                        if seen==true and type(id)=="string" then
                            local v=validID(id) and id or "N:"..id
                            put(d,v)
                        end
                    end
                    if d.n>0 then d.approx=true; h[tostring(day)]=d end
                end
            end
        end
        db.activityV2[key]=h
        -- Legacy data remains untouched for rollback; only v2 is updated.
        changed()
    end
    return db.activityV2[key],key
end
local function getDay(h,k)
    if not h[k] then h[k]=newDay() end
    return h[k]
end
local lastPrune, lastGuild, lastLocalDay, lastLocalGuild, rolloverAttempt, rolloverGuild
function A.recordRoster(members,stamp)
    local t=today(stamp)
    local h,g=history(true,t)
    if not h or not members or #members==0 then return end
    lastLocalDay,lastLocalGuild=t,g
    if lastPrune~=t or lastGuild~=g then prune(h,t); lastPrune,lastGuild=t,g end
    local key=tostring(t)
    local d=getDay(h,key)
    local online,dirty=0,false
    for _,m in ipairs(members) do
        if m.online then
            online=online+1
            -- Existing daily IDs have already passed validation. Avoid two
            -- pattern checks for every unchanged online member on each scan.
            if not (m.guid and d.ids[m.guid]) then
                local id=charID(m)
                if id and not d.ids[id] and put(d,id) then dirty=true end
            end
        end
    end
    -- Record only the simultaneous count in this actual full-roster observation.
    if online<=LIMIT and (d.peak==nil or online>d.peak) then d.peak=online; dirty=true end
    if dirty then changed() end
end

-- Build mappings only when the statistics tab requests them. Confirmed current
-- alt links are used; unlinked/unknown characters count as separate players.
function A.daily(members,stamp,checkpoint)
    local t=today(stamp)
    local h=history(true,t) or {}
    local aliases,players={},{}
    for _,m in ipairs(members or {}) do
        if checkpoint then checkpoint() end
        local id=charID(m)
        if id and m.name then aliases["N:"..m.name]=id end
    end
    for _,m in ipairs(members or {}) do
        if checkpoint then checkpoint() end
        local id=charID(m)
        if id and m.name then
            local main=ns.Alts and ns.Alts.playerOf(m.name) or m.name
            players[id]=(main and aliases["N:"..main]) or (main and "N:"..main) or id
        end
    end
    local out={}
    for i=1,KEEP do
        local d=h[tostring(t-i+1)]
        local chars,people,nc,np={},{},0,0
        if d then
            for id in pairs(d.ids) do
                if checkpoint then checkpoint() end
                local cid=aliases[id] or id
                if not chars[cid] then chars[cid]=true; nc=nc+1 end
                local pid=players[cid] or cid
                if not people[pid] then people[pid]=true; np=np+1 end
            end
        end
        out[i]={characters=nc,players=np,alts=math.max(0,nc-np),peak=d and d.peak,known=d~=nil,approx=d and d.approx or false}
    end
    return out
end

-- Compact direct messages: day;peak-or-minus;estimated;CSV of stable identifiers.
-- A packet is independently mergeable, so loss/duplicates/out-of-order are safe.
local function merge(payload)
    if type(payload)~="string" or #payload>MAX_PAYLOAD then return end
    local k,p,a,list=payload:match("^(%d+);([%d%-]+);([01]);(.*)$")
    if not k then return end
    local day,peak,t=tonumber(k),tonumber(p),today()
    if not day or day<t-KEEP+1 or day>t or (p~="-" and (not peak or peak<0 or peak>LIMIT or peak%1~=0)) then return end
    local ids={}
    for id in list:gmatch("[^,]+") do
        if not validID(id) then return end
        ids[#ids+1]=id
    end
    if #ids==0 and peak==nil then return end
    local h=history(true,t)
    if not h then return end
    local d=getDay(h,tostring(day))
    local dirty, heardAt=false, ns.now()
    for _,id in ipairs(ids) do
        if put(d,id) then dirty=true end
        if d.ids[id] then d.sent[id]=heardAt end
    end
    if peak and (not d.peak or peak>d.peak) then d.peak=peak; dirty=true end
    if peak and (not d.sentPeak or peak>=d.sentPeak) then d.sentPeak=peak; d.sentPeakAt=heardAt end
    if a=="1" and not d.approx then d.approx=true; dirty=true end
    if dirty then changed() end
end
local function receive(payload,sender)
    local g=allowed()
    if not g or not ns.Store.member(sender) or type(payload)~="string" or #payload>MAX_PAYLOAD then return end
    if ns.Comms.markActivity then ns.Comms.markActivity(sender) end
    -- 1.9.35: Small activity packets are mergeable immediately, including
    -- while fighting. Do not queue up to 96 messages until combat ends.
    merge(payload)
end
ns.Comms.on(TAG,receive)

-- Elect among clients that explicitly support activity syncing, without
-- inspecting addon version strings. Older clients are recognized as soon
-- as they actually send an activity packet.
local function leader()
    local me=ns.me()
    if not me then return false,false end
    local first,has=me,false
    for name,p in pairs(ns.Comms.peers()) do
        if p.activity == true then
            has=true
            if name<first then first=name end
        end
    end
    return first==me,has
end
local function packet(k,d,ids,start)
    local header=k..";"..tostring(d.peak or "-")..";"..(d.approx and "1" or "0")..";"
    local parts,size,i={},#header,start
    while i<=#ids do
        local id=ids[i]
        local n=#id+(#parts>0 and 1 or 0)
        if size+n>MAX_PAYLOAD then break end
        parts[#parts+1]=id; size=size+n; i=i+1
    end
    return header..table.concat(parts,","),i,parts
end
local function send(k,d,ids,start)
    local payload,nextIndex,parts=packet(k,d,ids,start)
    if #parts==0 and d.peak==nil then return false,nextIndex end
    if not ns.Comms.tryBackgroundDirect(TAG,payload) then return false,start end
    local sentAt=ns.now()
    for _,id in ipairs(parts) do if d.ids[id] then d.sent[id]=sentAt end end
    if d.peak then d.sentPeak=d.peak; d.sentPeakAt=sentAt end
    return true,nextIndex
end
-- A single sync pass runs inside a coroutine. Do not stretch an unsent-ID
-- scan across one WoW frame when many historical characters are recorded.
-- The worker resumes on later frames; nothing is sent or discarded early.
local function activitySlice() coroutine.yield() end
local function unsent(h,t)
    local cutoff=ns.now()-REPAIR_AFTER
    -- First prefer new observations. Then slowly repair observations that have
    -- not been heard on the channel for a long time (e.g. a former leader
    -- was offline). Receiving a packet suppresses duplicate retransmission.
    for pass=1,2 do
        for offset=0,KEEP-1 do
            local k=tostring(t-offset); local d=h[k]
            if d then
                local ids={}
                local inspected = 0
                for id in pairs(d.ids) do
                    inspected = inspected + 1
                    if inspected % 48 == 0 then activitySlice() end
                    local at=d.sent[id]
                    if not at or (pass==2 and (tonumber(at) or 0)<cutoff) then
                        ids[#ids+1]=id
                        -- A wire packet holds just a handful of IDs. Do not
                        -- allocate and sort a multi-thousand-ID array to send
                        -- only the first two or three entries.
                        if #ids>=8 then break end
                    end
                end
                local peakPending=d.peak~=nil and (d.sentPeak==nil or d.peak>d.sentPeak
                    or (pass==2 and (d.sentPeakAt or 0)<cutoff))
                if #ids>0 or peakPending then
                    table.sort(ids)
                    return k,d,ids
                end
            end
        end
    end
end
-- Two incremental packets at most per 10-minute round per client, with random
-- phase. Heard IDs cancel pending deltas. One elected online client additionally
-- replays a rolling, bounded history for late joiners; never a full burst.
local nextDelta, remaining = 0,0
local syncGuild, replayDay, replay, replayIndex, replayToday, replayPause
local function reset(g,t)
    syncGuild=g; nextDelta=ns.now()+math.random(60,PERIOD); remaining=0
    replayDay,replay,replayIndex,replayToday,replayPause=0,nil,1,t,0
end
local function replayOne(h,t)
    if replayToday~=t then replayDay,replay,replayIndex,replayToday,replayPause=0,nil,1,t,0 end
    if ns.now() < (replayPause or 0) then return end
    for _=1,KEEP do
        local k=tostring(t-replayDay); local d=h[k]
        if d and (d.n>0 or d.peak~=nil) then
            if not replay then
                replay={}
                local inspected = 0
                for id in pairs(d.ids) do
                    replay[#replay+1] = id
                    inspected = inspected + 1
                    if inspected % 48 == 0 then activitySlice() end
                end
                -- Replay is a set union; ordering IDs is unnecessary. The
                -- snapshot stays unchanged until all its packets are sent.
                replayIndex=1
            end
            local ok,idx=send(k,d,replay,replayIndex)
            if ok then
                replayIndex=idx
                if replayIndex>#replay then
                    replayDay=(replayDay+1)%KEEP; replay=nil
                    if replayDay==0 then replayPause=ns.now()+PERIOD end
                end
            end
            return
        end
        replayDay=(replayDay+1)%KEEP; replay=nil; replayIndex=1
        if replayDay==0 then replayPause=ns.now()+PERIOD; return end
    end
end
local function syncWork()
    if ns.NetworkControl and ns.NetworkControl.sleepBackground() then return end
    -- Keep the usual 60-second cadence in combat; never rush to catch up.
    local g=allowed()
    if not g then syncGuild=nil; return end
    local now,t=ns.now(),today()
    local h=history(true,t)
    if not h then return end
    if syncGuild~=g then reset(g,t) end
    -- A continuously online roster might not fire an update at midnight.
    -- At most one local cached-roster read per UTC day; no server request.
    if (lastLocalDay~=t or lastLocalGuild~=g) and (rolloverAttempt~=t or rolloverGuild~=g)
        and ns.Store.selfRead and ns.Store.selfRead() and ns.Store.refresh then
        rolloverAttempt,rolloverGuild=t,g
        ns.Store.refresh()
    end
    if lastPrune~=t or lastGuild~=g then prune(h,t); lastPrune,lastGuild=t,g end
    local isLeader,hasPeer=leader()
    if not hasPeer then return end
    if now>=nextDelta then nextDelta=now+PERIOD; remaining=2 end
    if remaining>0 then
        local k,d,ids=unsent(h,t)
        if not k then remaining=0
        elseif send(k,d,ids,1) then remaining=remaining-1; return end
    end
    if isLeader then replayOne(h,t) end
end
-- Keep one in-flight activity pass. One resume per frame, including during
-- combat, without another guild query, message or catch-up burst.
local activityWorker, activityGuild
local function resumeActivity()
    if not activityWorker then return end
    if not ns.Access.allowed() or ns.guildKey() ~= activityGuild
        or (ns.NetworkControl and ns.NetworkControl.sleepBackground()) then
        activityWorker, activityGuild = nil, nil
        return
    end
    local ok, err = coroutine.resume(activityWorker)
    if not ok then
        activityWorker, activityGuild = nil, nil
        local handler = geterrorhandler and geterrorhandler()
        if handler then handler(err) end
        return
    end
    if coroutine.status(activityWorker) == "dead" then
        activityWorker, activityGuild = nil, nil
    else
        ns.Performance.after("Timer Activity slice", 0.03, resumeActivity)
    end
end
function A.syncTick()
    if activityWorker then return end
    if ns.NetworkControl and ns.NetworkControl.sleepBackground() then return end
    if not allowed() then return end
    activityGuild = ns.guildKey()
    activityWorker = coroutine.create(syncWork)
    resumeActivity()
end
ns.onReady(function()
    ns.Performance.after("Timer Activity:299", math.random(5,STEP),function()
        A.syncTick()
        ns.Performance.ticker("Timer Activity:301", STEP,A.syncTick)
    end)
end)
