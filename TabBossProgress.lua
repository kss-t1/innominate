local _, ns = ...
local S,UI=ns.Skin,ns.UI
local T={}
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
    for _,r in ipairs(ns.BossProgress.list()) do
        local date=date and date("%d.%m.%Y %H:%M",r.at or 0) or "-"
        list[#list+1]={cells={r.name or "?",r.instance or "?",r.count or 1,date}}
    end
    if #list==1 then list[#list+1]={cells={"Brak zaliczonych bossow.","","",""}} end
    pane.list:SetRows(list)
end
ns.BossProgressTab = {build=build,refresh=refresh}
-- Now a sub-tab inside Attendance. No separate entry in the sidebar.
