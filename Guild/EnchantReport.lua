-- Permanent enhancements only. Snapshot is tied to the same equipment as GS.
local _,ns=...
local L=ns.L
local E={}
ns.Enchants=E
local slots={1,2,3,15,5,9,10,7,8,16,17,18}
local names={ns.Lkey("Head"),ns.Lkey("Neck"),ns.Lkey("Shoulders"),ns.Lkey("Cloak"),ns.Lkey("Chest"),ns.Lkey("Wrists"),
    ns.Lkey("Hands"),ns.Lkey("Legs"),ns.Lkey("Feet"),ns.Lkey("Main hand"),ns.Lkey("Off hand"),ns.Lkey("Ranged")}
-- Pair two 3-bit grades per character. 0 excluded, 1 missing, 2 unknown,
-- 3 unsuitable, 4 low, 5 suitable, 6 top tier, 7 reserved.
local alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local function pair(s,i)
    local n=alphabet:find(s:sub(i,i),1,true)
    if n then return math.floor((n-1)/8),(n-1)%8 end
end
function E.valid(s)
    if type(s)~="string" or #s~=6 then return false end
    for i=1,6 do
        local a,b=pair(s,i)
        if not a or a==7 or b==7 then return false end
    end
    return true
end
function E.pack(grades)
    local out={}
    for i=1,12,2 do
        local n=1+8*(grades[slots[i]] or 0)+(grades[slots[i+1]] or 0)
        out[#out+1]=alphabet:sub(n,n)
    end
    return table.concat(out)
end

-- High-tier thresholds by slot and effect, not a global BiS ranking.
-- Reference: method.gg/wow-forever/list-of-all-consumables-and-enchants-in-wow-forever
local caps={
 [2]={agi=5,str=5,def=5,sp=6,heal=11},
 [15]={agi=5,armor=70,dodge=1},
 [5]={all=4,sta=10,int=10},
 [9]={agi=9,str=9,int=9,sta=9,sp=16,heal=24,def=4,mp5=4},
 [10]={str=15,agi=15,heal=35,haste=1,fire=20,frost=20,shadow=20,nature=20,arcane=20},
 [8]={agi=7,sta=7,spi=5},
 INVTYPE_SHIELD={sta=12,spi=9,crit=1},INVTYPE_HOLDABLE={spi=12,int=9},
 INVTYPE_2HWEAPON={agi=25,str=25,heal=100,sp=65,int=9,spi=9},
 weapon={agi=15,str=15,heal=55,sp=30,int=22,spi=22},
}
-- Fallbacks for classic IDs when localized tooltip text cannot be read.
local legacy={
 [1891]={"all",4},[928]={"all",3},[866]={"int",10},[847]={"int",3},
 [1887]={"agi",7},[929]={"sta",7},[1885]={"str",9},[1886]={"sta",9},
 [1883]={"int",7},[1884]={"spi",9},[2564]={"agi",15},[2563]={"str",15},
 [2646]={"agi",25},[2505]={"sp",30},[2504]={"heal",55},
 [1900]={"crusader",1},[911]={"speed",1},
}
local effects={
 {"all stats","all"},{"all attributes","all"},{"agility","agi"},{"strength","str"},
 {"stamina","sta"},{"intellect","int"},{"spirit","spi"},{"healing power","heal"},
 {"healing spells","heal"},{"spell power","sp"},{"spell damage","sp"},{"spellpower","sp"},
 {"defense","def"},{"defence","def"},{"armor","armor"},{"dodge","dodge"},
 {"critical strike","crit"},{"haste","haste"},{"mana per 5","mp5"},
 {"arcane damage","arcane"},{"nature damage","nature"},{"shadow damage","shadow"},
 {"fire damage","fire"},{"frost damage","frost"},
}
local function effect(unit,slot)
    local data=C_TooltipInfo.GetInventoryItem(unit,slot)
    for _,line in ipairs(data.lines) do
        local s=(line.leftText or ""):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):lower()
        local v=s:match("^%s*enchanted:%s*(.+)") or s:match("^%s*enchant:%s*(.+)")
        if v then
            if v:find("crusader",1,true) then return "crusader",1 end
            if v:find("speed",1,true) and slot==8 then return "speed",1 end
            if v:find("threat",1,true) and slot==10 then return "threat",2 end
            if v:find("mining") or v:find("herbalism") or v:find("skinning") then return "trade",1 end
            if v:find(" and ") or v:find(",") or v:find("/",1,true) then return end
            local n=tonumber(v:match("(%d+)"))
            if n then
                for _,entry in ipairs(effects) do
                    if v:find(entry[1],1,true) then return entry[2],n end
                end
            end
        end
    end
end
function E.grade(unit,slot,link,loc,profile)
    if slot==18 then
        if loc~="INVTYPE_RANGED" and loc~="INVTYPE_RANGEDRIGHT" then return end
        local get=C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
        if not get then return end
        local ok,_,_,_,_,_,class,sub=pcall(get,link)
        if not ok or class~=2 or (sub~=2 and sub~=3 and sub~=18) then return end
    elseif slot==16 or slot==17 then
        if not loc or not (loc:find("WEAPON",1,true) or loc=="INVTYPE_SHIELD" or loc=="INVTYPE_HOLDABLE") then return end
        local get=C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
        if get then
            local ok,_,_,_,_,_,class,sub=pcall(get,link)
            if ok and class==2 and sub==20 then return end
        end
    elseif slot~=1 and slot~=3 and slot~=7 and not caps[slot] then return end
    local id=tonumber(link:match("item:%d+:(%d+)")) or 0
    -- Shoulder enhancements vary with content. Never require an unverified slot.
    if slot==3 then return end
    if id==0 then return 1 end
    if profile=="UNK" then return 2 end
    local ok,k,n
    if C_TooltipInfo and C_TooltipInfo.GetInventoryItem then ok,k,n=pcall(effect,unit,slot) end
    if not ok or not k then
        local row=legacy[id]
        if not row then return 2 end
        k,n=row[1],row[2]
    end
    local role=ns.GearProfiles.role(profile)
    if k=="trade" then return 3 end
    if k=="speed" and slot==8 then return 5 end
    if k=="threat" and slot==10 then return role=="T" and 6 or 3 end
    if k=="crusader" then return ns.GearProfiles.statWeight(profile,"str")>0 and 5 or 2 end
    local limit=caps[slot] or caps[loc] or ((slot==16 or slot==17) and caps.weapon)
    local max=limit and limit[k]
    if not max or n<=0 or n>max then return 2 end
    local w=k=="all" and 1 or ns.GearProfiles.statWeight(profile,k)
    if w==0 then return 3 end
    if n==max and w>=.7 then return 6 end
    return n>=max*.6 and 5 or 4
end
local function summary(s)
    if not E.valid(s) then return end
    local categories={{},{},{},{},{},{}}
    local total=0
    for i=1,6 do
        local a,b=pair(s,i)
        local function add(g,j)
            if g==0 then return end
            total=total+1
            local list=categories[g]
            list[#list+1]=L[names[j]]
        end
        add(a,2*i-1)
        add(b,2*i)
    end
    if total>0 then return total-#categories[1],total,categories end
end
local labels={ns.Lkey("Missing"),ns.Lkey("Not rated"),ns.Lkey("Unsuitable"),ns.Lkey("Weak"),ns.Lkey("Suitable"),ns.Lkey("Max for the effect")}
local colors={"ff6868","b9b9b9","ff9944","ffda55","77baff","70eb84"}
function E.tooltip(t,s)
    local n,count,rows=summary(s)
    if not n then
        t:AddLine(s and L["Enchants: no slots to rate"] or L["Enchants: no data. Sign up again or re-read GS."],.7,.7,.7,true)
        return
    end
    t:AddLine(L["Enchants: %d/%d  (%d%%)"]:format(n,count,math.floor(n*100/count+.5)),1,.85,.4)
    for _,i in ipairs({1,3,4,2,5,6}) do
        if #rows[i]>0 then
            t:AddLine(("|cff%s%s (%d)|r  %s"):format(colors[i],L[labels[i]],#rows[i],table.concat(rows[i],", ")),.91,.92,.9,true)
        end
    end
    t:AddLine(L["The percentage is completeness. Rated by the GS profile."],.66,.73,.7,true)
end
