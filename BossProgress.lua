-- Boss progress from ENCOUNTER_END; per player, stored across logins.
-- Individual client only claims its own kills. Later synced guild views
-- can use these records; do not infer other players' participation.
local _, ns = ...
local B={}
ns.BossProgress=B
local function data()
    if not ns.db then return end
    ns.db.bossProgress=ns.db.bossProgress or {}
    return ns.db.bossProgress
end
function B.mine()
    local d=data();local id=ns.myGUID()
    return d and id and d[id] or {}
end
function B.count()
    local n=0; for _ in pairs(B.mine()) do n=n+1 end; return n
end
function B.list()
    local out={}
    for _,entry in pairs(B.mine()) do out[#out+1]=entry end
    table.sort(out,function(a,b) return (a.at or 0)>(b.at or 0) end)
    return out
end
local function completed(encounterID, bossName, difficulty, size, success)
    if tonumber(success)~=1 or not IsInRaid or not IsInRaid() then return end
    if not IsInInstance then return end
    local inside,kind=IsInInstance()
    if not inside or kind~="raid" then return end
    if not ns.guildKey() then return end
    local d=data(); local guid=ns.myGUID()
    if not d or not guid then return end
    local instanceName,instanceType,diff,_,_,_,_,instanceID=GetInstanceInfo()
    local id=tonumber(encounterID)
    if not id or id<1 then return end
    local key=tostring(instanceID or 0)..":"..tostring(id)..":"..tostring(difficulty or diff or 0)
    d[guid]=d[guid] or {}
    local row=d[guid][key]
    if row then
        if ns.now()-(row.at or 0)<300 then return end
        row.count=(row.count or 1)+1;row.at=ns.now()
    else d[guid][key]={name=bossName or "Boss",instance=instanceName or "Rajd",difficulty=difficulty or diff,
        encounter=id,instanceID=instanceID,at=ns.now(),count=1} end
    if ns.notify then ns.notify() end
end
ns.onIfExists("ENCOUNTER_END",completed)
