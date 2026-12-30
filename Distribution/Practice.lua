-- Standalone fixtures, never sent to other clients. No access to game loot or saved settings.
local _,ns=...
local L=ns.L
local D=ns.Distribution
function D.practice()
    local s={test=true,host=true,title="Barrow Deeps   /   "..L["Group BD-1"],boss=L["Crypt Warden"],
        index=1,me=1,players={},items={},choices={},view="player"}
    local sample={
        {"Ama Lwieserca","DRUID","D","Zdobywca",2},
        {"Kakaowy Ambush","ROGUE","D","Zdobywca",2,"SPPP"},
        {"Fudi Thornheart","WARRIOR","T","Towarzysz",3,"NSPP"},
        {"Ogniu","MAGE","D","Bezimienny",4,"GPNN"},
        {"Elarion","HUNTER","D","Straznik",2,"PPNG"},
        {"Mirwen","PRIEST","H","Zdobywca",2,"PPGS"},
        {"Alena","PALADIN","H","Towarzysz",3,"PGPG"},
        {"Torwin","WARRIOR","T","Pogromca",1,"PNPP"},
        {"Varis","WARLOCK","D","Czeladnik",2,"PPGG"},
        {"Nira","ROGUE","D","Towarzysz",3,"NPGP"}}
    for i,v in ipairs(sample) do
        s.players[i]={index=i,name=v[1],class=v[2],role=v[3],rank=v[4],priority=v[5],answer=v[6]}
    end
    local function drop(name,info,icon,sr,a)
        s.items[#s.items+1]={name=name,info=info,icon="Interface\\Icons\\"..icon,sr=sr,armor=a,rolls={}}
    end
    drop("|cffc078ff"..L["Warden's Talon"].."|r",L["Ring   •   +18 Agility"],"INV_Jewelry_Ring_15",{[1]=true,[2]=true})
    drop("|cffc078ff"..L["Crypt Pauldrons"].."|r",L["Plate   •   +20 Stamina"],"INV_Shoulder_14",{[3]=true},4)
    drop("|cff559eff"..L["Shroud of the Depths"].."|r",L["Back   •   +15 Agility"],"INV_Misc_Cape_18",{})
    drop("|cffc078ff"..L["Dusk Scepter"].."|r",L["Main hand   •   +24 Intellect"],"INV_Staff_13",{[6]=true})
    return s
end

function D.practiceWeapons()
    local s=D.practice()
    s.title=L["Priority test"]
    s.boss=L["Weapons and armor"]
    s.weapons=true
    s.players={
        {index=1,name="Ama Lwieserca",class="DRUID",role="D",rank="Towarzysz",build="Feral"},
        {index=2,name="Kakaowy Ambush",class="ROGUE",role="D",rank="Bezimienny",answer="NPNP"},
        {index=3,name="Torwin",class="WARRIOR",role="D",rank="Straznik",answer="SPPP"},
        {index=4,name="Elarion",class="HUNTER",role="D",rank="Towarzysz",build="MM",answer="NNSP"},
        {index=5,name="Nira",class="HUNTER",role="D",rank="Towarzysz",build="Survival",answer="NNPP"},
        {index=6,name="Mirwen",class="PRIEST",role="H",rank="Bezimienny",answer="PPPN"},
        {index=7,name="Ogniu",class="MAGE",role="D",rank="Czeladnik",answer="PPPN"}}
    s.items={
        {name=L["Scout's Bow"],weapon=2,info=L["Bow • ranged DPS"],icon=132222,sr={[3]=true},rolls={}},
        {name=L["Hunter's Glaive"],weapon=6,info=L["Polearm • +25 Agility"],icon=135128,sr={},rolls={}},
        {name=L["Tracker's Gloves"],armor=2,info=L["Leather • +16 Agility"],icon=132939,sr={[4]=true},rolls={}},
        {name=L["Healer's Ring"],profile=2,info=L["Healing +45 • damage +12"],icon=133345,sr={},rolls={}}}
    return s
end

function D.practiceReward()
    local s=D.practice()
    s.reward,s.leader,s.title,s.boss,s.first,s.elite=true,2,L["RL and legendary test"],"RL • Nira",true,true
    s.players={}
    for i,r in ipairs({"Opiekun","Rada","Rada","Rada","Rada","Pogromca","Bezimienny"}) do
        s.players[i]={index=i,name=({"Ama","Nira","Fudi","Ogniu","Elarion","Torwin","Mirwen"})[i],
            class="ROGUE",role="D",rank=r,activity=({.70,.80,.65,.45,.55,.85,.95})[i]}
        if i>1 then s.players[i].answer="SSNN" end
    end
    for i,it in ipairs(s.items) do
        it.info=L["Ring • simulation"]
        it.icon=s.items[1].icon
        it.armor=nil
        it.sr={}
        if i<3 then
            it.name="|cffc078ff"..L["Reservation %d"]:format(i).."|r"
            for k=1,#s.players do it.sr[k]=true end
        elseif i==3 then it.name="|cffc078ff"..L["Regular Need"].."|r"
        else it.name="|cffff922d"..L["Legend of the Order"].."|r";it.legendary=true end
    end
    return s
end
