-- INNOMINATE. All mutable state belongs to the currently opened session.
local _,ns=...
local D={labels={S="SoftRes",N="Need",G="Greed",P="Pass"}}
ns.Distribution=D
local tier={S=1,N=2,G=3}
local armor={WARRIOR=4,PALADIN=4,HUNTER=3,SHAMAN=3,ROGUE=2,DRUID=2,MAGE=1,WARLOCK=1,PRIEST=1}
local slots={INVTYPE_HEAD=true,INVTYPE_SHOULDER=true,INVTYPE_CHEST=true,INVTYPE_ROBE=true,
 INVTYPE_WAIST=true,INVTYPE_LEGS=true,INVTYPE_FEET=true,INVTYPE_WRIST=true,INVTYPE_HAND=true}
-- Forever, raid level. WoW weapon subclass IDs. Unknown subtypes require ML review.
local types={
 DRUID={4,5,6,10,13,15}, HUNTER={0,1,2,3,6,7,8,10,13,15,16,18},
 MAGE={7,10,15,19}, PALADIN={0,1,4,5,6,7,8}, PRIEST={4,10,15,19},
 ROGUE={0,2,3,4,7,13,15,16,18}, SHAMAN={0,1,4,5,10,13,15},
 WARLOCK={7,10,15,19}, WARRIOR={0,1,2,3,4,5,6,7,8,10,13,15,16,18}}
local weapons={}
for class,ids in pairs(types) do
    for _,id in ipairs(ids) do
        weapons[id]=weapons[id] or {}
        weapons[id][class]=true
    end
end
local shield={WARRIOR=true,PALADIN=true,SHAMAN=true}
function D.canUse(item,p)
    local max=armor[p.class]
    if not max then return true end
    if item.shield then return shield[p.class]==true end
    if weapons[item.weapon] then return weapons[item.weapon][p.class]==true end
    return not item.armor or item.armor<=max
end
-- A prior reservation is distinct from an ordinary Need vote.
function D.canNeed(item,p)
    return D.canUse(item,p) and (not item.armor or item.armor==armor[p.class])
end
function D.canVote(it,p,a)
    if a=="P" then return true end
    if it.allowed==false or not D.canUse(it,p) then return false end
    if a=="N" then return D.canNeed(it,p) end
    if it.legendary then return false end
    return a=="G" or (a=="S" and it.sr and it.sr[p.index]==true)
end
function D.rankKey(rank)
    return (rank or ""):lower():gsub("Ż","z"):gsub("ż","z"):gsub("Ś","s"):gsub("ś","s")
end
function D.guild(p,active,elite)
    local k=D.rankKey(p.rank)
    local top=elite and 0 or active and 1 or 2
    if k=="pogromca" or k=="arcyrzemieslnik" or k=="czempion" or k=="champion"
        or k=="gm" or k=="opiekun" or k=="rada" then return top end
    if k=="zdobywca" or k=="straznik" or k=="czeladnik" then return (active or elite) and 1 or 2 end
    if k=="towarzysz" then return 2 end
    if k=="bezimienny" then return 3 end
    return p.manualRank
end
D.profiles={ns.Lkey("General"),ns.Lkey("Healing"),"Tank",ns.Lkey("Physical"),ns.Lkey("Magic"),ns.Lkey("School / effect")}
D.REVIEW=ns.Lkey("Fill in the ? fields • click a player's rank or fit")
D.NO_ATTENDANCE=ns.Lkey("No 90-day attendance. Check the approved raids. Award on hold.")
function D.rangedSecondary(it,p)
    local w=it.weapon
    return p.class=="HUNTER" and p.build=="Survival" and (w==2 or w==3 or w==18)
end
function D.fit(it,p,a)
    if D.rangedSecondary(it,p) then return it.fit and it.fit[p.index]==3 and 3 or 2 end
    if it.fit and it.fit[p.index] then return it.fit[p.index] end
    local c=p.class
    if not armor[c] then return 0 end
    local profile=it.profile or 1
    if a=="G" and (profile~=1 or it.weapon) and not (c=="HUNTER" and p.build and it.weapon and (profile==1 or profile==4)) then return 0 end
    if profile==6 then return 0 end
    if profile==2 or profile==3 then
        if p.role~="H" and p.role~="T" and p.role~="D" then return 0 end
        return p.role==(profile==2 and "H" or "T") and 1 or 2
    end
    if profile==4 and c=="DRUID" and p.role=="T" and (it.weapon==5 or it.weapon==6 or it.weapon==10) then return 1 end
    if profile==4 or profile==5 then
        if (c=="DRUID" and not p.build) or c=="SHAMAN" or c=="PALADIN" then return 0 end
        local magic=p.build=="Balance" or c=="MAGE" or c=="WARLOCK" or c=="PRIEST"
        if magic~=(profile==5) then return 2 end
    end
    local w=it.weapon
    if w==2 or w==3 or w==18 then
        if c~="HUNTER" or p.build=="Survival" then return 2 end
        return (p.build=="BM" or p.build=="MM") and 1 or 0
    end
    if w and c=="HUNTER" and p.build then return p.build=="Survival" and w~=16 and 1 or 2 end
    if w and c=="DRUID" and p.build then
        if profile==5 or p.build=="Feral" then return 1 end
        return profile==4 and 2 or 0
    end
    if w and w~=19 and (c=="HUNTER" or (c=="DRUID" and p.role=="D")) then return 0 end
    return 1
end
function D.item(id)
    local get=(C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name,link,q,level,_,typ,sub,_,equip,icon,_,category,kind=get(id)
    local instant=(C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if instant and (not category or not kind or not equip or equip=="") then
        local _,_,detail,slot,tex,cat,subID=instant(id)
        sub,equip,icon,category,kind=detail or sub,slot or equip,tex or icon,cat or category,subID or kind
    end
    local color=({[2]="1eff00",[3]="559eff",[4]="c078ff",[5]="ff922d"})[q] or "eeeeee"
    return {id=id,legendary=q==5,name="|cff"..color..(name or ns.L["Item #%d"]:format(id)).."|r",link=link,
        icon=icon or 134400,info=(sub or typ or "")..(level and ("   •   ilvl "..level) or ""),
        weapon=category==2 and kind or nil,shield=category==4 and kind==6,
        armor=category==4 and slots[equip] and kind and kind>=1 and kind<=4 and kind or nil}
end
function D.accept(s,p,answer)
    if s.closed or not p or #answer~=#s.items then return false end
    for i,it in ipairs(s.items) do
        local a=answer:sub(i,i)
        if not D.canVote(it,p,a) then return false end
    end
    p.answer=answer
    return true
end
function D.responses(s)
    local n=0
    for _,p in ipairs(s.players) do if p.answer then n=n+1 end end
    return n
end
function D.standings(s,i)
    local it=s.items[i]
    local list,review,missing={},false,false
    for _,p in ipairs(s.players) do
        local a=p.answer and p.answer:sub(i,i)
        if tier[a] then
            local fit=D.fit(it,p,a)
            if not D.canVote(it,p,a) then fit=3 end
            local guild=D.guild(p,s.first,s.elite)
            local lighter=it.armor and armor[p.class] and it.armor<armor[p.class]
            local rank=tier[a]*10000+fit*1000+(lighter and 100 or 0)+(guild or 9)
            if it.legendary then
                lighter=false
                fit=(not D.canNeed(it,p) or a~="N") and 3 or 1
                if fit~=3 and not p.activity then missing=true end
                rank=1-(p.activity or 0)
            elseif a=="S" and p.index==s.leader and it.sr and it.sr[p.index] and fit~=3 then
                rank=0
                fit=1
            end
            if fit==3 then rank=99999
            elseif not it.legendary and rank~=0 and (fit==0 or not guild) then review=true end
            list[#list+1]={p=p,a=a,rank=rank,fit=fit,light=lighter,guild=guild,roll=it.rolls[p.index]}
        end
    end
    table.sort(list,function(a,b)
        if a.rank~=b.rank then return a.rank<b.rank end
        if a.roll~=b.roll then return (a.roll or 0)>(b.roll or 0) end
        return a.p.name<b.p.name
    end)
    local contenders={}
    if not s.closed then return list,nil,contenders,ns.L["Choosing in progress"] end
    if missing then return list,nil,contenders,ns.L[D.NO_ATTENDANCE] end
    if review and list[1] and list[1].rank~=0 then return list,nil,contenders,ns.L[D.REVIEW] end
    if not list[1] or list[1].fit==3 then return list,nil,contenders,ns.L["No claimants"] end
    if (not s.test or s.weapons or s.reward) and not it.checked then return list,nil,contenders,it.legendary and ns.L["Check 90-day attendance and approve priorities."] or ns.L["Check use, specializations and ranks. Approve priorities."] end
    for _,r in ipairs(list) do
        if r.rank==list[1].rank and (not it.pool or it.pool[r.p.index]) then contenders[#contenders+1]=r end
    end
    if #contenders==1 then return list,contenders[1].p,contenders,it.legendary and ns.L["90-day attendance"] or list[1].rank==0 and ns.L["Leader's SoftRes"] or ns.L["Priority by the loot rules"] end
    for _,r in ipairs(contenders) do
        if not r.roll then return list,nil,contenders,it.pool and ns.L["Waiting for /roll 1-100"] or ns.L["Equal priority • start a roll"] end
    end
    local tied={}
    for _,r in ipairs(contenders) do if r.roll==contenders[1].roll then tied[#tied+1]=r end end
    if #tied>1 then return list,nil,tied,ns.L["Tie • roll again"] end
    return list,contenders[1] and contenders[1].p,contenders,ns.L["Higher roll"]
end
function D.record(s,n,value)
    local it=s.rolling and s.items[s.rolling]
    if not it or not it.pool[n] or it.rolls[n] or value<1 or value>100 then return end
    it.rolls[n]=value
    for k in pairs(it.pool) do if not it.rolls[k] then return end end
    s.rolling=nil
end
function D.lockRanks(s,i)
    s.lockRanks=true
    local it=s.items[i]
    it.fit=it.fit or {}
    for _,p in ipairs(s.players) do
        if p.answer and tier[p.answer:sub(i,i)] then
            it.fit[p.index]=D.fit(it,p,p.answer:sub(i,i))
            if p.manualRank then p.fixed=true end
            if p.build then p.buildFixed=true end
        end
    end
end
