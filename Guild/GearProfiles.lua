-- Local GS v5 tuning. Short profile IDs are part of the wire format.
local _,ns=...
local L=ns.L
local P={known={UNK=true}}
ns.GearProfiles=P
local trees={
 DRUID={"BAL","CAT","RST"}, HUNTER={"BMA","MMK","SUR"},
 MAGE={"ARC","FIR","FRO"}, PALADIN={"HPL","PPL","RET"},
 PRIEST={"DIS","HPR","SHA"}, ROGUE={"ASS","COM","SUB"},
 SHAMAN={"ELE","ENH","RSH"}, WARLOCK={"AFF","DEM","DES"},
 WARRIOR={"ARM","FUR","PRO"}
}
local function read(f,...)
    if type(f)=="function" then
        local ok,a,b=pcall(f,...)
        if ok then return a,b end
    end
end
local function config(unit)
    if unit~="player" then
        return Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID or -1
    end
    local id=read(C_ClassTalents and C_ClassTalents.GetActiveConfigID)
    if id then return id end
    local api=C_SpecializationInfo
    if api then return read(api.GetCombatConfigIDForSpecGroup,read(api.GetActiveSpecGroup)) end
end
local function dominant(unit)
    local t=C_Traits
    if not t then return end
    local id=config(unit)
    local info=id and read(t.GetConfigInfo,id)
    local tree=info and info.treeIDs and info.treeIDs[1]
    if not tree then return end
    local groups=read(t.GetGroupDisplayInfoByTreeID,tree)
    local nodes=read(t.GetTreeNodes,tree)
    if not groups or #groups~=3 or not nodes then return end
    local order,points={},{}
    for i,g in ipairs(groups) do
        if not g.groupID then return end
        order[i]={key=g.groupID,pos=g.orderIndex or i}
        points[g.groupID]=0
    end
    table.sort(order,function(a,b) return a.pos<b.pos end)
    for _,node in ipairs(nodes) do
        local data=read(t.GetNodeInfo,id,node)
        if data and data.isVisible~=false then
            local spent=tonumber(data.ranksPurchased) or 0
            if spent<=0 then spent=tonumber(data.activeRank) or 0 end
            for _,key in ipairs(data.groupIDs or {}) do
                if points[key] then points[key]=points[key]+spent; break end
            end
        end
    end
    local best,winner=0,nil
    for i,g in ipairs(order) do
        local n=points[g.key]
        if n>best then best,winner=n,i elseif n==best then winner=nil end
    end
    return winner
end
local function options(unit)
    local _,class=read(UnitClass,unit)
    return trees[class],class
end
function P.choose(arg)
    local list,class=options("player")
    local me=ns.me()
    if not me or not ns.db or not list then return L["No character data."] end
    local choice=arg:upper()
    ns.db.gsProfiles=ns.db.gsProfiles or {}
    local db=ns.db.gsProfiles
    local valid=choice=="AUTO" or (class=="DRUID" and choice=="BEAR")
    for _,p in ipairs(list) do if p==choice then valid=true end end
    if not valid then
        return L["Profile: %s. /inno gs profile AUTO, %s"]:format(db[me] or "AUTO",table.concat(list,", ")..(class=="DRUID" and ", BEAR" or ""))
    end
    db[me]=choice
    return L["GS profile: %s"]:format(choice),true
end
function P.detect(unit)
    local list,class=options(unit)
    if not list then return "UNK" end
    local manual=unit=="player" and ns.db and ns.db.gsProfiles and ns.db.gsProfiles[ns.me()]
    if manual and manual~="AUTO" and P.known[manual] then return manual end
    local index=dominant(unit)
    if class=="DRUID" and index==2 and read(UnitGroupRolesAssigned,unit)=="TANK" then return "BEAR" end
    return list[index] or "UNK"
end

-- Relative usefulness per stat. No assumption that rating equals a percentage.
local weights={}
local function group(ids,base)
    for id in ids:gmatch("%S+") do
        local w={}
        for k,v in pairs(base) do w[k]=v end
        weights[id]=w
        P.known[id]=true
    end
end
group("ARM FUR RET ENH COM ASS SUB CAT",{str=1,agi=.7,ap=.85,crit=.9,hit=1,exp=1,haste=.8,dps=1,sta=.2})
for _,id in ipairs({"CAT","ASS","SUB","COM"}) do weights[id].agi=1;weights[id].str=.6 end
weights.CAT.feral=1
weights.CAT.str=.85
weights.ENH.sp=.55
weights.RET.sp=.4
group("PRO PPL BEAR",{sta=1,armor=1,def=1,dodge=1,parry=.95,block=.9,str=.6,agi=.65,hit=.7,exp=.8,ap=.4,dps=.6,crit=.35})
weights.BEAR.parry=0
weights.BEAR.block=0
weights.BEAR.agi=1
weights.BEAR.feral=.7
weights.PPL.sp=.6
group("BMA MMK SUR",{agi=1,rap=1,ap=.85,crit=.95,hit=1,rhit=1,haste=.8,sta=.2,int=.25})
group("AFF DEM DES ARC FIR FRO ELE BAL SHA",{sp=1,int=.7,spi=.3,sta=.2,haste=.9,crit=.8,hit=1,shit=1,mp5=.25})
weights.AFF.crit=.45
weights.AFF.shadow=1
weights.DEM.sta=.55
weights.DEM.shadow=.85
weights.DEM.fire=.65
weights.DES.fire=1
weights.DES.shadow=.85
weights.DES.crit=1
weights.SHA.shadow=1
weights.FIR.fire=1
weights.FRO.frost=1
weights.ARC.arcane=1
weights.BAL.arcane=.85
weights.BAL.nature=.9
weights.ELE.nature=1
group("RST RSH DIS HPR HPL",{heal=1,sp=.65,int=.9,spi=.8,mp5=1,crit=.55,haste=.7,sta=.2})
weights.HPL.crit=.95
function P.statWeight(profile,k)
    return weights[profile] and weights[profile][k] or 0
end
local keys={
 AGILITY="agi",STRENGTH="str",STAMINA="sta",INTELLECT="int",SPIRIT="spi",
 ATTACK_POWER="ap",FERAL_ATTACK_POWER="feral",RANGED_ATTACK_POWER="rap",
 SPELL_POWER="sp",SPELL_DAMAGE_DONE="sp",SPELL_HEALING_DONE="heal",
 HIT_RATING="hit",HIT_SPELL_RATING="shit",HIT_MELEE_RATING="hit",HIT_RANGED_RATING="rhit",
 EXPERTISE_RATING="exp",CRIT_RATING="crit",CRIT_SPELL_RATING="crit",HASTE_RATING="haste",
 DEFENSE_SKILL_RATING="def",DODGE_RATING="dodge",PARRY_RATING="parry",
 BLOCK_RATING="block",BLOCK_VALUE="block",MANA_REGENERATION="mp5",DAMAGE_PER_SECOND="dps",
 ARMOR="armor",SHADOW_DAMAGE="shadow",FIRE_DAMAGE="fire",FROST_DAMAGE="frost",
 NATURE_DAMAGE="nature",ARCANE_DAMAGE="arcane"
}
local scales={ap=.5,rap=.5,feral=.5,armor=.025,heal=.55,dps=.6,mp5=2}
local aliases={RESISTANCE0_NAME="armor"}
for token,k in pairs(keys) do
    aliases["ITEM_MOD_"..token.."_SHORT"]=k
    aliases["ITEM_MOD_"..token]=k
end
local cache={}
function P.factor(link,slot,profile,own,budget)
    local w=weights[profile]
    local enchanted=(tonumber(link:match("item:%d+:(%d+)")) or 0)>0
    local bonus=enchanted and .025 or 0
    if not w then return 1+bonus end
    local prev=own and cache[slot]
    if prev and prev.budget==budget and prev.link==link and prev.profile==profile then return prev.value end
    local stats=read(C_Item and C_Item.GetItemStats or GetItemStats,link)
    if type(stats)~="table" and type(GetItemStats)=="function" then stats=read(GetItemStats,link) end
    if type(stats)~="table" then return 1+bonus,false end
    local useful,total=0,0
    for key,n in pairs(stats) do
        local k=aliases[key]
        if k and type(n)=="number" and n>0 then
            local weight=w[k] or 0
            if k=="dps" and w.rap then weight=slot==18 and 1 or 0 end
            if k~="armor" or w.armor then
                local cost=n*(scales[k] or 1)
                useful=useful+cost*weight
                total=total+cost
            end
        end
    end
    if total==0 then return 1+bonus,true end
    -- Bounded adjustment: -15% to +10%, plus 2.5% per enchanted item.
    local density=useful/(useful+math.max(1,budget)*.35)
    local factor=.85+.19*useful/total+.06*density+bonus
    if own then cache[slot]={link=link,profile=profile,value=factor,budget=budget} end
    return factor
end

P.names={
 BAL="Balance",CAT="Cat",BEAR="Bear",RST="Restoration",
 BMA="Beast Mastery",MMK="Marksmanship",SUR="Survival",
 ARC="Arcane",FIR="Fire",FRO="Frost",HPL="Holy",PPL="Protection",RET="Retribution",
 DIS="Discipline",HPR="Holy",SHA="Shadow",ASS="Assassination",COM="Combat",SUB="Subtlety",
 ELE="Elemental",ENH="Enhancement",RSH="Restoration",AFF="Affliction",DEM="Demonology",DES="Destruction",
 ARM="Arms",FUR="Fury",PRO="Protection",UNK="Undetermined"
}
function P.name(code) return L[P.names[code]] end
function P.forClass(class,code)
    if class=="DRUID" and code=="BEAR" then return true end
    for _,id in ipairs(trees[class] or {}) do if code==id then return true end end
    return false
end
function P.choices()
    local list,class=options("player")
    if class=="DRUID" then return {"BAL","CAT","BEAR","RST"} end
    return list or {}
end
function P.allowed(code)
    for _,id in ipairs(P.choices()) do if id==code then return true end end
    return false
end
function P.role(code)
    if code=="BEAR" or code=="PRO" or code=="PPL" then return "T" end
    if code=="RST" or code=="RSH" or code=="HPL" or code=="HPR" or code=="DIS" then return "H" end
    return "D"
end
function P.resetCache() cache={} end
