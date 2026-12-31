-- Two views of one session. Widgets are pooled and built on the first explicit open.
local _,ns=...
local L=ns.L
local D,S,UI=ns.Distribution,ns.Skin,ns.UI
local gold,green,red="|cffffd476","|cff77ec94","|cffff8b72"
local muted="|cffadb1b9"
local role={T="|cff559fffTank|r",H="|cff44dd66Heal|r",D="|cffff5252DPS|r"}
local rankColors={
    pogromca="ff8585",arcyrzemieslnik="ff8585",czempion="ff8585",champion="ff8585",
    bezimienny="ffff00",towarzysz="44dd55",zdobywca="d87919",czeladnik="d87919",
    straznik="d87919",["strażnik"]="d87919",rada="bd77ed",opiekun="b52b35",
}
local rankLetters={["ą"]="a",["ć"]="c",["ę"]="e",["ł"]="l",["ń"]="n",["ó"]="o",["ś"]="s",["ź"]="z",["ż"]="z",["Ą"]="A",["Ć"]="C",["Ę"]="E",["Ł"]="L",["Ń"]="N",["Ó"]="O",["Ś"]="S",["Ź"]="Z",["Ż"]="Z"}
function D.rankText(rank)
    if not rank or rank=="" then return "—" end
    if rank:lower()=="gm" then rank="Opiekun" end
    local key=D.rankKey(rank)
    return "|cff"..(rankColors[key] or "e6deca")..rank:gsub("[\194-\223][\128-\191]",rankLetters).."|r"
end
local function classText(p,text)
    local c=RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.class]
    if c and c.colorStr then return "|c"..c.colorStr..text.."|r" end
    if c and c.r then
        return ("|cff%02x%02x%02x%s|r"):format(math.floor(c.r*255+.5),math.floor(c.g*255+.5),math.floor(c.b*255+.5),text)
    end
    return gold..text.."|r"
end
local function className(p)
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[p.class]) or p.class or "—"
end
local tint={S=gold,N=green,G="|cff84baff",P=muted}
local function pos(w,parent,x,y,width,height)
    w:ClearAllPoints()
    w:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y-parent.bannerSpace)
    w:SetSize(width,height)
    w:Show()
    return w
end
function D.window(width,height)
    local f=CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
    -- The opaque part of the guild artwork occupies 1168 x 89 pixels.
    local bh=math.floor((width-2)*89/1168+.5)
    f.bannerSpace=bh+1
    height=height+f.bannerSpace
    f:SetSize(width,height)
    f:SetScale(math.min(1, (UIParent:GetWidth()-16)/width,(UIParent:GetHeight()-16)/height))
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",function(w) w:StartMoving() end)
    f:SetScript("OnDragStop",function(w) w:StopMovingOrSizing() end)
    S.panel(f)
    f:SetBackdropColor(.012,.054,.038,.99)
    f:SetBackdropBorderColor(0,0,0,0)
    local band=f:CreateTexture(nil,"ARTWORK")
    band:SetPoint("TOPLEFT",f,"TOPLEFT",1,-1)
    band:SetSize(width-2,bh)
    band:SetTexture("Interface\\AddOns\\Innominate\\Assets\\Banner.tga")
    band:SetTexCoord(0,1168/2048,0,89/128)
    local accent=f:CreateTexture(nil,"OVERLAY")
    accent:SetPoint("BOTTOMLEFT",band,"BOTTOMLEFT",0,0)
    accent:SetSize(width-2,1)
    accent:SetColorTexture(.92,.73,.27,.5)
    local rim=CreateFrame("Frame",nil,f,"BackdropTemplate")
    rim:SetPoint("TOPLEFT",f,"TOPLEFT",-5,5)
    rim:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",5,-5)
    rim:SetBackdrop({edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",edgeSize=24,tile=true,tileSize=32,
        insets={left=0,right=0,top=0,bottom=0}})
    rim:SetBackdropBorderColor(.90,.73,.41,.88)
    rim:SetFrameLevel(f:GetFrameLevel()+30)
    rim:EnableMouse(false)
    f.ornamentEdge=rim
    f.pool={}
    return f
end
local function reset(f)
    for _,p in pairs(f.pool) do
        for j=1,p.used do p[j]:Hide() end
        p.used=0
    end
end
local function take(f,key,make)
    local p=f.pool[key] or {used=0}
    f.pool[key]=p
    p.used=p.used+1
    if not p[p.used] then p[p.used]=make() end
    return p[p.used]
end
local function label(f,x,y,w,text,size)
    local o=take(f,"font"..(size or 0),function()
        local t=size and S.heading(f,"",size) or S.text(f,"",false,"GameFontHighlight")
        t:SetWordWrap(false)
        return t
    end)
    o:SetJustifyH("LEFT")
    o:SetText(text)
    return pos(o,f,x,y,w,22)
end
local function button(f,x,y,w,t,fn,active,style,h)
    local b=take(f,style or "plain",function() return S.button(f,"",w,26,style) end)
    b:SetText(t)
    b:SetScript("OnClick",fn)
    b:SetEnabled(active~=false)
    return pos(b,f,x,y,w,h or 28)
end
local function strip(f,x,y,w,h,r,g,b)
    local t=take(f,"bg",function()return f:CreateTexture(nil,"BACKGROUND")end)
    t:SetColorTexture(r or .032,g or .099,b or .072,1)
    pos(t,f,x,y,w,h)
end
local function icon(f,x,y,w,it)
    local b=take(f,"icon",function()
        local a=CreateFrame("Button",nil,f)
        a.art=a:CreateTexture(nil,"ARTWORK")
        a.art:SetAllPoints()
        a:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            if self.item.id then GameTooltip:SetHyperlink(self.item.link or ("item:"..self.item.id))
            else GameTooltip:SetText(self.item.name); GameTooltip:AddLine(self.item.info) end
            GameTooltip:Show()
        end)
        a:SetScript("OnLeave",function()GameTooltip:Hide()end)
        return a
    end)
    b.item=it
    b.art:SetTexture(it.icon)
    pos(b,f,x,y,w,w)
end
D.widgets={reset=reset,label=label,button=button,strip=strip,icon=icon}
local function pages(f,x,y,n,page,fn)
    local function move(delta) return function()fn(page+delta)end end
    button(f,x,y,28,"<",move(-1),page>1)
    label(f,x+36,y+3,56,page.." / "..n)
    button(f,x+82,y,28,">",move(1),page<n)
end
-- Dungeon preview. The leader explicitly chooses the event before publishing.
local partyPicker
function D.partyMenu(options,drops)
    local f=partyPicker or D.window(550,354)
    partyPicker=f
    f.items=options
    local function draw(page)
        reset(f)
        strip(f,10,5,530,40)
        label(f,20,14,450,L["PARTY   /   MASTER LOOTER   /   %d players"]:format(GetNumGroupMembers()),16)
        button(f,494,11,36,"X",function() f:Hide() end,true,"danger")
        label(f,22,55,500,gold..L["Loot from the ML threshold: %d   •   Choose an event to send the windows."]:format(#drops))
        label(f,22,81,505,drops[1] and (drops[1]..(#drops>1 and ("  +"..(#drops-1)) or "")) or red..L["No loot from the ML threshold. Scan again."])
        local n=#options-1
        if n==0 then
            label(f,22,130,505,L["No events with locked SoftRes."])
            label(f,22,158,505,L["Lock changes in Assign your loot and scan again."])
        end
        for i=(page-1)*5+1,math.min(n,page*5) do
            local opt=options[i]
            button(f,20,112+((i-1)%5)*32,510,opt.label,function()
                f:Hide()
                opt.onClick()
            end,#drops>0 and not opt.disabled,"primary")
        end
        if n>5 then pages(f,21,282,math.ceil(n/5),page,draw) end
        button(f,155,282,145,L["Scan again"],D.scanRaidLoot)
        button(f,308,282,222,L["Send without SoftRes"],function()
            f:Hide()
            options[#options].onClick()
        end,#drops>0,"danger")
        label(f,20,319,510,muted..L["Keep the WoW loot open. The item award is real."])
        f:Show()
        f:Raise()
    end
    draw(1)
    return f
end
local function reserves(it)
    local n=0
    for _ in pairs(it.sr) do n=n+1 end
    return n
end
local function display(p)
    return classText(p,ns.Store.bare(p.name))
end
local function participant(f,s)
    local p=s.players[s.me]
    local page=s.page or 1
    local count=0
    for _,drop in ipairs(s.items) do if drop.sr[s.me] then count=count+1 end end
    label(f,22,92,720,L["Choose for each item"].."   •   SoftRes   ›   Need   ›   Greed   ›   Pass",14)
    if #s.items>4 then pages(f,855,88,math.ceil(#s.items/4),page,function(n)s.page=n;D.draw()end) end
    for i=(page-1)*4+1,math.min(page*4,#s.items) do
        local it=s.items[i]
        local y=124+((i-1)%4)*91
        strip(f,18,y,944,86)
        icon(f,29,y+13,58,it)
        label(f,100,y+14,345,it.name,15)
        label(f,100,y+43,340,muted..it.info)
        local need=D.canVote(it,p,"N")
        local greed=D.canVote(it,p,"G")
        local note=(it.sr[s.me] and green..L["Your SoftRes"] or gold..L["Reservations"]).."  •  "..reserves(it)
        if it.legendary then note=gold..L["Legendary • 90-day attendance • Need or Pass"] end
        label(f,450,y+7,495,it.done or (note..(need and "" or greed and gold.."   "..L["Lighter armor: no Need"] or red.."   "..L["Pass only"])))
        for j,a in ipairs({"S","N","G","P"}) do
            local on=s.choices[i]==a
            local ok=not s.closed and not it.done and D.canVote(it,p,a)
            button(f,449+(j-1)*126,y+37,119,(on and "• " or "")..D.labels[a],function()
                s.choices[i]=a;s.submitted=false;D.draw()
            end,ok,on and "primary" or nil,36)
        end
    end
    strip(f,18,494,944,45,.064,.127,.087)
    label(f,30,506,690,display(p).."   •   "..classText(p,className(p)).." / "..(role[p.role] or "—").."   •   "..D.rankText(p.rank).."   •   SR: "..count.."   •   "..(s.closed and L["Choices closed"] or s.submitted and L["Sent"] or L["Choices open"]))
    button(f,755,502,195,L["Pass on everything"],function()
        for i=1,#s.items do s.choices[i]="P" end
        s.submitted=false; D.draw()
    end,not s.closed)
    button(f,718,552,242,L["Submit choices"],function()D.submit(s)end,not s.closed,"primary",36)
end
local function leader(f,s)
    local i=s.index
    local it=s.items[i]
    local list,best,pool,why=D.standings(s,i)
    local responses=D.responses(s)
    -- Display reservations even before a response. Keep the ranked list
    -- untouched for deciding eligibility, rolls and awards.
    local rows={}
    for _,r in ipairs(list) do rows[#rows+1]=r end
    if not it.legendary then
        for _,p in ipairs(s.players) do
            local a=p.answer and p.answer:sub(i,i)
            if it.sr[p.index] and (not a or a=="P") then
                rows[#rows+1]={p=p,srOnly=true,choice=a=="P" and "Pass" or (s.closed and L["No vote"] or L["Waiting"])}
            end
        end
    end
    local page=math.ceil(i/4)
    label(f,22,96,139,L["Loot drop"].."   •   "..#s.items,15)
    if #s.items>4 then pages(f,161,90,math.ceil(#s.items/4),page,function(n)s.index=(n-1)*4+1;s.row=1;D.draw()end) end
    for k=(page-1)*4+1,math.min(page*4,#s.items) do
        local v=s.items[k]
        local y=129+((k-1)%4)*90
        strip(f,18,y,260,85,k==i and .078 or .032,k==i and .18 or .099,.072)
        icon(f,25,y+20,44,v)
        label(f,77,y+7,196,v.name)
        label(f,77,y+30,196,v.done or (v.legendary and gold..L["Legendary • 90 days"] or "SoftRes  •  "..reserves(v)))
        button(f,77,y+54,184,k==i and L["Selected"] or L["Select"],function()
            s.index=k;s.row=1;D.draw()
        end,true,k==i and "primary" or nil,24)
    end
    strip(f,289,94,671,76)
    icon(f,299,103,56,it)
    label(f,369,102,375,it.name,16)
    label(f,369,130,375,it.info)
    s.counter=label(f,750,102,206,gold..L["Answers   %d / %d"]:format(responses,#s.players))
    s.openCounter=label(f,750,130,206,s.closed and L["Closed"] or s.test and "Test" or L["Others' windows: %d / %d"]:format(s.opened or 0,#s.players-1))
    local edit=s.closed and not (s.pending or s.lost or it.pool or it.done or s.rolling)
    local function resetChecks()
        for _,v in ipairs(s.items) do if not v.pool and not v.done then v.checked=nil end end
        D.draw()
    end
    local xs={297,436,554,687,780,833,955}
    local function line(y,cols)
        for j,z in ipairs(cols) do label(f,xs[j],y,xs[j+1]-xs[j]-4,z) end
    end
    strip(f,289,176,671,26,.105,.143,.082)
    line(178,{gold..L["Player"],gold..L["Rank"],gold..L["Class / role"],gold..L["Choice"],gold.."Roll",gold..(it.legendary and L["Activity"] or L["Fit"])})
    local pg=s.row or 1
    local max=math.max(1,math.ceil(#rows/8))
    pg=math.min(pg,max)
    if #rows==0 then label(f,302,226,605,muted..L["No claims for this item."]) end
    for n=(pg-1)*8+1,math.min(pg*8,#rows) do
        local r=rows[n]
        local p=r.p
        local y=205+((n-1)%8)*28
        if best==p then strip(f,289,y,671,26,.035,.18,.082)
        elseif n%2==1 then strip(f,289,y,671,26) end
        local cls=classText(p,className(p))
        if r.srOnly then
            line(y+1,{display(p),D.rankText(p.rank),cls,gold.."SR|r","—",muted..r.choice})
        else
            local manual=not it.legendary and not D.guild({rank=p.rank},s.first,s.elite)
            local level=it.legendary and "" or ({[0]="I","II","III","IV"})[r.guild] or "?"
            local name=D.rankText(p.rank)
            local build=not it.legendary and (p.class=="HUNTER" or (p.class=="DRUID" and p.role=="D"))
            if build then
                local spec=p.build or role[p.role] or "?"
                if spec=="Survival" then spec="SV" end
                button(f,554,y,130,cls.." / "..spec,function()
                    if p.class=="HUNTER" then p.build=({BM="MM",MM="Survival",Survival="BM"})[p.build] or "BM"
                    else p.build=p.build=="Feral" and "Balance" or "Feral" end
                    for _,v in ipairs(s.items) do if v.fit and not v.pool and not v.done then v.fit[p.index]=nil end end
                    resetChecks()
                end,edit and not p.buildFixed,nil,25)
            end
            line(y+1,{display(p),manual and "" or name.." "..level,build and "" or cls.." / "..(role[p.role] or "—"),tint[r.a]..((r.a=="S" and p.index==s.leader) and "SR • RL" or (it.sr[p.index] and r.a~="S" and ("SR/"..D.labels[r.a])) or D.labels[r.a]),r.roll or "—",""})
            if manual then
                button(f,436,y,114,name.." "..level,function()
                    local top=s.elite and 0 or s.first and 1 or 2
                    p.manualRank=(not p.manualRank or p.manualRank==3) and top or p.manualRank+1
                    resetChecks()
                end,edit and not p.fixed,nil,25)
            end
            local desc=L[({[0]="? Check","Main use","Secondary","Excluded"})[r.fit]]
            if it.legendary and r.fit~=3 then desc=p.activity and ("%.2f%%"):format(p.activity*100) or L["No data"]
            elseif r.rank==0 and not it.legendary then desc=L["Leader's SR"]
            elseif r.light and r.fit~=3 then desc=desc.." *" end
            if it.legendary then label(f,833,y+1,120,desc)
            else button(f,833,y,120,desc,function()
                it.fit=it.fit or {}
                if (r.a=="S" and p.index==s.leader) then it.fit[p.index]=r.fit==3 and 1 or 3
                else it.fit[p.index]=D.rangedSecondary(it,p) and (r.fit==3 and 2 or 3) or r.fit%3+1 end
                it.checked=nil;D.draw()
            end,edit and D.canVote(it,p,r.a),nil,25) end
        end
    end
    label(f,299,433,540,it.legendary and L["90 days • no SR or ranks • a roll breaks ties"] or
        (s.leader and ("RL • "..ns.Store.bare(s.players[s.leader].name)) or L["No RL bonus"]).."   •   "..L["SR › Need › Greed › use › armor › rank › roll"])
    button(f,297,462,152,s.elite and "Max I • Pogromca" or s.first and "Max II • Zdobywca" or "Max III • Towarzysz",function()
        if s.elite then s.first,s.elite=false,false
        elseif s.first then s.elite=true
        else s.first=true end
        for _,p in ipairs(s.players) do p.manualRank=nil end
        resetChecks()
    end,not s.lockRanks and not s.pending and not s.rolling and not s.lost)
    button(f,457,462,226,it.legendary and L["Attendance • 90 days"] or L["Use: %s"]:format(L[D.profiles[it.profile or 1]]),function()
        it.profile=(it.profile or 1)%#D.profiles+1
        it.fit=nil;it.checked=nil;D.draw()
    end,edit and not it.legendary)
    button(f,691,462,262,it.checked and L["Priorities approved"] or L["Approve priorities"],function()
        it.checked=true;D.draw()
    end,edit and not it.checked and #list>0 and why~=L[D.REVIEW] and why~=L[D.NO_ATTENDANCE],"primary")
    if max>1 then pages(f,847,434,max,pg,function(n)s.row=n;D.draw()end) end
    strip(f,18,499,943,40,.045,.119,.078)
    label(f,30,508,920,(it.verify and (L["Check receipt: %s"]:format(display(it.verify)).."   •   "..it.name)) or it.done or ((s.lost or s.changedLoot) and red..L["Old loot list. With the corpse open, choose New scan."]) or
        (s.pending and L["Waiting for the game to confirm"]) or
        (best and green..L["Proposal"].."   •   "..display(best).."     "..why) or why,14)
    local ownLegend=it.legendary and not s.test and best and best.index==s.me
    local ready=s.closed and not it.done and not s.pending and not s.lost
    button(f,18,552,168,L["Close choices"],function()
        if responses<#s.players then
            UI.confirm(L["Answers are missing. Close choices without them?"],function()D.closeVotes(s)end)
        else D.closeVotes(s) end
    end,not s.closed and not s.lost,nil,36)
    button(f,195,552,162,s.rolling and L["Roll again"] or L["Start roll"],function()
        if s.rolling then D.retryRoll(s) else D.roll(s) end
    end,ready and (s.rolling==i or (not s.rolling and not best and #pool>1)),nil,36)
    if it.verify then
        button(f,366,552,257,L["Confirm receipt"],function()
            UI.confirm(L["Check the game chat. Did %s receive %s? Confirming announces the result to the whole group."]:format(ns.Store.bare(it.verify.name),it.name),function() D.announceWinner(s,i) end)
        end,true,"primary",36)
    else
    button(f,366,552,257,ownLegend and L["A second ML is required"] or s.test and L["Simulate award"] or L["Award item"],function()
        if best then D.hidePopup(); UI.confirm((s.test and "TEST • " or "")..it.name.."  →  "..ns.Store.bare(best.name).."?",function()D.award(s,i,best)end) end
    end,ready and not ownLegend and not s.rolling and best~=nil,"primary",36)
    end
    button(f,632,552,127,L["Skip"],function()D.skip(s)end,ready and not s.rolling,nil,36)
    button(f,768,552,193,L["End session"],function()
        UI.confirm(L["Close the session and delete the current choices?"],function()if D.s==s then D.finish() end end)
    end,true,"danger",36)
end
function D.draw(quiet)
    local s=D.s
    if not s or (quiet and (not D.frame or not D.frame:IsShown())) then return end
    local f=D.frame or D.window(980,638)
    D.frame=f; reset(f)
    strip(f,10,5,960,48,.045,.107,.077)
    label(f,22,19,535,(s.party and L["PARTY"].."   /   " or "")..(s.view=="leader" and L["LOOT MASTER"] or L["LOOT DISTRIBUTION"]),18)
    if s.host then
        if s.view=="leader" and not s.test then
            if s.lost or s.changedLoot then button(f,431,16,145,L["New scan"],D.restartScan)
            elseif not s.closed then button(f,431,16,145,L["Send again"],D.resend) end
            button(f,583,16,137,L["Show choices"],function()D.draw()end)
        end
        button(f,729,16,169,s.view=="player" and (s.party and L["ML panel"] or L["RL panel"]) or L["My choices"],function()
            s.view=s.view=="leader" and "player" or "leader";D.draw()
        end)
    end
    button(f,914,16,40,"X",function()if s.test then D.finish() else f:Hide() end end,true,"danger")
    label(f,20,61,937,(s.test and gold..L["SOLO TEST"].."   •   |r" or "")..s.title..(s.boss and ("   /   "..s.boss) or "").."   /   "..L["%d players"]:format(#s.players))
    if s.view=="player" then participant(f,s) else leader(f,s) end
    if s.latest and s.items[s.latest].pool then
        local index=s.latest
        button(f,18,598,176,s.request and L["Your roll"] or L["Roll results"],function() D.showRoll(s,index) end,true,"primary")
        label(f,207,601,512,s.items[index].name)
    else
        label(f,22,600,726,muted..(s.test and L["Simulation • sample data, nothing sent or saved"] or L["The leader approves decisions.   /inno loot   •   back to the session"]))
    end
    if s.test then
        button(f,384,16,170,s.reward and L["Basic test"] or L["RL and legendary test"],function()
            D.hidePopup();D.s=s.reward and D.practice() or D.practiceReward();D.draw()
        end)
        button(f,563,16,156,s.weapons and L["Basic test"] or L["Weapons test"],function()
            D.hidePopup();D.s=s.weapons and D.practice() or D.practiceWeapons();D.draw()
        end)
        button(f,760,598,200,L["Start over"],function() D.hidePopup();D.s=s.reward and D.practiceReward() or s.weapons and D.practiceWeapons() or D.practice();D.draw() end)
    elseif not s.host then button(f,760,598,200,L["Leave the view"],function()D.finish()end) end
    f:Show()
    if not quiet and f.Raise then f:Raise() end
end
function D.open(mode,id)
    if D.s then
        if D.s.request then D.showRoll(D.s,D.s.request) end
        if D.s.received and D.s.received~=#D.s.items then
            D.finish();ns.print(L["Incomplete session. Ask the leader to open it again."]);return
        end
        return D.draw()
    end
    if mode=="test" then D.s=D.practice();D.draw();return end
    if not id and IsInGroup() and not IsInRaid() and UnitIsGroupLeader("player") then return D.scanRaidLoot() end
    local ev=id and ns.Raids.event(id)
    UI.confirm(L["Read the open loot and start a session?"].."\n"..(ev and ev.title or L["No reservations • choose an event in the SoftRes tab to use SR."]),function() D.start(id) end)
end
UI.command("loot",function(arg)
    if arg=="request" then D.request() elseif arg=="status" then D.status() elseif arg=="reset" then D.resetScan() elseif arg=="scan" then D.scanRaidLoot() elseif arg=="resend" then D.resend() elseif arg=="stop" then if D.s then D.finish() end else D.open(arg) end
end)

-- One reusable, movable foreground window. No countdown, polling or saved history.
local function center(f,y,text,size,x,width)
    local t=label(f,x or 16,y,width or 508,text,size)
    t:SetJustifyH("CENTER")
    t:SetHeight((size or 13)+9)
end
local function popup()
    local f=D.popup or D.window(540,394)
    D.popup=f
    reset(f)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:Show()
    f:Raise()
    button(f,490,9,34,"X",D.hidePopup,true,"danger",24)
    return f
end
function D.hidePopup()
    D.popupIndex=nil
    if D.popup then D.popup:Hide() end
end
function D.refreshPopup(s,i)
    if D.popupIndex==i and D.popup and D.popup:IsShown() then D.showRoll(s,i,true) end
end
function D.showRoll(s,i,keepPage)
    if D.s~=s then return end
    local it=s.items[i]
    if not it or not it.pool then return end
    local f=popup()
    D.popupIndex=i
    local rows,high,tied,complete={},0,0,true
    for k,p in ipairs(s.players) do
        if it.pool[k] then
            rows[#rows+1]=p
            local score=it.rolls[k]
            if not score then complete=false
            elseif score>high then high=score;tied=1
            elseif score==high then tied=tied+1 end
        end
    end
    table.sort(rows,function(a,b)
        local x,y=it.rolls[a.index] or 0,it.rolls[b.index] or 0
        if x~=y then return x>y end
        return a.name<b.name
    end)
    center(f,9,(s.test and L["SOLO TEST"].."   •   " or "").."ROLL   /   1–100",16)
    strip(f,15,42,510,75,.074,.137,.096)
    icon(f,24,50,59,it)
    label(f,98,52,414,it.name,16)
    label(f,98,81,414,it.info)
    local text=L["Waiting for results"]
    if s.request==i then text=green..L["Your turn   •   click the button below"].."|r"
    elseif complete and tied>1 then text=gold..L["Tie   •   the leader starts a tiebreak"].."|r"
    elseif complete and rows[1] then text=L["Highest roll"].."   •   "..display(rows[1]).."   "..high.." / 100"
    elseif it.done then text=it.done end
    center(f,122,text,14)
    local total=math.max(1,math.ceil(#rows/6))
    local pg=keepPage and math.min(total,f.pg or 1) or 1
    f.pg=pg
    for j=(pg-1)*6+1,math.min(pg*6,#rows) do
        local p=rows[j]
        local y=153+((j-1)%6)*26
        local value=it.rolls[p.index]
        if complete and value==high then strip(f,15,y,510,25,.07,.21,.11)
        elseif j%2==1 then strip(f,15,y,510,25) end
        label(f,25,y+1,236,display(p)..(p.index==s.me and "  "..L["(you)"] or ""))
        label(f,267,y+1,132,D.rankText(p.rank))
        label(f,405,y+1,108,value and (gold..value.." / 100") or muted..L["Waiting"])
    end
    if total>1 then pages(f,19,339,total,pg,function(n) f.pg=n;D.showRoll(s,i,true) end) end
    local can=s.request==i and not it.done
    button(f,143,331,254,can and L["Roll 1-100"] or L["Back to the loot"],function()
        if can then D.throw(s,i) else D.hidePopup() end
    end,true,"primary",39)
end
function D.victory(s,i,p,value)
    if D.s~=s then return end
    local it=s.items[i]
    D.popupIndex=nil
    local f=popup()
    center(f,8,s.test and L["SOLO TEST"].."   •   "..L["CONGRATULATIONS!"] or L["CONGRATULATIONS!"],21)
    center(f,42,p.index==s.me and green..L["Your loot!"].."|r" or L["Winner"],14)
    center(f,69,display(p),20)
    strip(f,216,108,108,108,.89,.65,.23)
    strip(f,218,110,104,104,.06,.042,.018)
    icon(f,222,114,96,it)
    center(f,227,it.name,18)
    center(f,259,value and (gold..L["Winning roll"].."   •   "..value.." / 100|r") or green..L["Priority without a roll"].."|r",16)
    center(f,292,s.test and L["Simulation   •   the item was not handed over"] or L["Receipt confirmed by the leader"])
    button(f,151,335,238,L["Back to the loot"],D.hidePopup,true,"primary",36)
    if PlaySound then pcall(PlaySound,(SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST) or 888,"SFX") end
end
