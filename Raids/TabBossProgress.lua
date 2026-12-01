-- Boss progress from ENCOUNTER_END; per player, stored across logins.
-- Individual client only claims its own kills. Later synced guild views
-- can use these records; do not infer other players' participation.
local _, ns = ...
local S,UI=ns.Skin,ns.UI
local B={}
local function data()
    if not ns.db then return end
    ns.db.bossProgress=ns.db.bossProgress or {}
    return ns.db.bossProgress
end
function B.mine()
    local d=data();local id=ns.myGUID()
    return d and id and d[id] or {}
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
local function build(pane)
    pane.title=S.heading(pane,"POSTEPY BOSSOW",16)
    pane.title:SetPoint("TOPLEFT",pane,"TOPLEFT",2,-2)
    pane.help=S.text(pane,"Zaliczone zabojstwa bossow wykryte przez Twojego klienta (ENCOUNTER_END). Bez automatycznego przypisywania innym graczom.",true)
    pane.help:SetPoint("TOPLEFT",pane.title,"BOTTOMLEFT",0,-12)
    pane.help:SetPoint("RIGHT",pane,"RIGHT",-8,0)
    pane.help:SetHeight(40)
    pane.help:SetWordWrap(true)
    pane.list=UI.newList(pane)
    pane.list.frame:SetPoint("TOPLEFT",pane,"TOPLEFT",0,-80)
    pane.list.frame:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT",0,0)
    pane.list:SetColumns({{fill=true},{width=240},{width=85},{width=130}})
end
local function refresh(pane)
    local list={{header=true,cells={"BOSS","INSTANCJA","ZABOJSTWA","OSTATNIO"}}}
    for _,r in ipairs(B.list()) do
        local date=date and date("%d.%m.%Y %H:%M",r.at or 0) or "-"
        list[#list+1]={cells={r.name or "?",r.instance or "?",r.count or 1,date}}
    end
    if #list==1 then list[#list+1]={cells={"Brak zaliczonych bossow.","","",""}} end
    pane.list:SetRows(list)
end
ns.BossProgressTab = {build=build,refresh=refresh}
-- Now a sub-tab inside Attendance. No separate entry in the sidebar.
