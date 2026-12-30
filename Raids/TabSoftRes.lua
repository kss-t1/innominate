-- INNOMINATE / Przypisz swoj lup -- two synced NEED picks per raid.
local _, ns = ...
local L = ns.L
local S, UI, SR = ns.Skin, ns.UI, ns.SoftRes
local T = {}
local selectedId, shownEvent, chosenGroup = nil, nil, nil
local status = ""
local bossKey,waiting,queued=0,{},false

local function eligible()
    local events = {}
    local now = ns.now()
    for _,ev in ipairs(ns.Raids.events()) do
        -- Keep the raid visible through the live encounter, even if locked.
        local f = ns.Config.item(ns.Config.finalKey(ev.id))
        if not ev.cancelled and not (f and f.final) and ev.ends and ev.ends > now then
            events[#events+1] = ev
        end
    end
    return events
end
local function selectedEvent(events)
    for _,ev in ipairs(events) do
        if ev.id == selectedId then return ev end
    end
    selectedId = events[1] and events[1].id or nil
    return events[1]
end
local function groupOptions(ev)
    local out = { {key="all",label="Wszystkie grupy"} }
    if ev and ns.EventGroups then
        for _,g in ipairs(ns.EventGroups.forEvent(ev)) do
            out[#out+1] = {key=g.id,label=g.label}
        end
    end
    return out
end
local function itemLabel(id)
    if not id then return "|cffffcf70"..L["Type an item ID or link"].."|r" end
    local it=ns.Distribution.item(id)
    if not it.link then waiting[id]=true end
    return ("|T%s:18:18:0:0:64:64:4:60:4:60|t  %s"):format(it.icon,it.name)
end
local function hintText(id)
    local label=itemLabel(id)
    if id then label=label.."   |cff9eb8a8"..ns.Distribution.sourceFor(id).name.."|r" end
    return label
end
local function loaded(id,ok)
    if not waiting[id] or queued or ok==false or UI.currentTab()~="softres" then return end
    queued=true
    C_Timer.After(0.15,function()
        queued=false
        if UI.currentTab()=="softres" then UI.refresh() end
    end)
end
ns.onIfExists("GET_ITEM_INFO_RECEIVED",loaded)
ns.onIfExists("ITEM_DATA_LOAD_RESULT",loaded)

local function drawClaims(pane,ev,positions)
    local buckets,ordered={},{}
    local claims=SR.claimants(ev and ev.id)
    for id,players in pairs(claims) do
        local keep={}
        for _,r in ipairs(players) do
            local pos=positions[r.key]
            if chosenGroup=="all" or (pos and chosenGroup==pos.groupId) then
                r.group=pos and pos.group or L["No group"]
                keep[#keep+1]=r
            end
        end
        if #keep>0 then
            local src=ns.Distribution.sourceFor(id)
            local b=buckets[src.order]
            if not b then
                b={src=src,items={},count=0}
                buckets[src.order]=b
                ordered[#ordered+1]=b
            end
            b.items[#b.items+1]={id=id,players=keep,hasRL=keep[1].leader==true}
            b.count=b.count+#keep
        end
    end
    table.sort(ordered,function(a,b)return a.src.order<b.src.order end)
    if not buckets[bossKey] then bossKey=0 end
    pane.boss:SetText(bossKey==0 and L["All bosses"] or buckets[bossKey].src.name)
    pane.boss:SetEnabled(#ordered>0)
    pane.sources=ordered
    local rows={}
    for _,bucket in ipairs(ordered) do
        local src=bucket.src
        if bossKey==0 or bossKey==src.order then
            table.sort(bucket.items,function(a,b)
                if a.hasRL~=b.hasRL then return a.hasRL end
                if #a.players~=#b.players then return #a.players>#b.players end
                return a.id<b.id
            end)
            rows[#rows+1]={header=true,fillColor={0.31,0.24,0.09,0.58},
                cells={src.name.."    |cffb1bda8"..src.raid.."|r",nil,
                    [3]=L["Items: %d"]:format(#bucket.items),[4]=L["Reservations: %d"]:format(bucket.count)}}
            for j,entry in ipairs(bucket.items) do
                local id,n=entry.id,#entry.players
                local label=itemLabel(id)
                local bg=j%2==1 and {0.08,0.21,0.16,0.55} or {0.035,0.11,0.09,0.55}
                for k,r in ipairs(entry.players) do
                    local member=ns.Store.member(r.player)
                    local name=UI.classColoured(r.player,member and member.class)
                    local pct=SR.attendanceText(r.player)
                    local lead=r.leader and "|cffffcf58RL|r  " or ""
                    rows[#rows+1]={highlight=true,fillColor=bg,cells={
                        k==1 and label or "",
                        k==1 and ((n>1 and "|cffffbf68" or "|cff88dfa4")..n.."|r") or "",
                        lead..name.."   |cffaccab6"..pct.."|r",
                        ns.Distribution.rankText(r.rank),r.group.."   |cff98b0a6SR "..r.slot.."|r"},
                        tooltip=function(tip)
                            if tip.SetHyperlink then pcall(tip.SetHyperlink,tip,"item:"..id) end
                            tip:AddLine(src.name.."   /   #"..id,1,0.82,0.35)
                            tip:AddLine(lead..name.."   /   "..r.group.."   /   SR "..r.slot,1,1,1)
                            tip:AddLine(L["90-day attendance: %s"]:format(pct),0.65,0.85,0.68)
                        end}
                end
            end
        end
    end
    if #rows>0 then
        table.insert(rows,1,{header=true,cells={L["Item"],L["Claims"],L["Player / 90-day attendance"],L["Rank"],L["Group / SR"]}})
    else
        rows[1]={cells={ev and L["No reservations in the chosen group."] or L["No raids available."]}}
    end
    pane.list:SetRows(rows)
end

local function refresh(pane)
    local ev=selectedEvent(eligible())
    local id=ev and ev.id
    waiting={}
    pane.raidTitle=ev and ev.title
    pane.scanMode:SetText(ns.Distribution.autoScan() and L["RL scan: AUTO"] or L["RL scan: MANUAL"])
    local positions=ev and ns.EventGroups.players(ev) or {}
    if shownEvent ~= id then
        shownEvent=id
        bossKey=0
        pane.list:ScrollToTop()
        chosenGroup="all"
        local a,b=SR.mine(id)
        pane.items[1]:SetText(a>0 and tostring(a) or "")
        pane.items[2]:SetText(b>0 and tostring(b) or "")
        status=""
    end
    pane.choose:SetText(ev and (ev.title.."  -  "..ns.Time.format(ev.at)) or "Brak dostepnych rajdow")
    local groups=groupOptions(ev)
    local activeGroup=groups[1]
    for _,g in ipairs(groups) do if g.key==chosenGroup then activeGroup=g;break end end
    chosenGroup=activeGroup.key
    pane.group:SetText("Grupa: "..activeGroup.label)
    local state, denyReason, assigned = SR.status(id, ns.me())
    local ready=ev and ns.Config.compared() or false
    pane.save:SetEnabled(ready and state == "open")
    pane.clear:SetEnabled(ready and state == "open")
    local canManage=SR.canManageLock()
    pane.lock:SetShown(canManage)
    pane.lock:SetEnabled(ready and SR.canToggle(ev))
    pane.lock:SetText(SR.isLocked(ev) and L["Unlock changes"] or L["Lock changes"])
    pane.status:SetText(status)
    pane.note:SetText(L["Choose up to 2 different items before reservations lock. Both SR slots have the same priority."])
    local own=assigned or positions[ns.Store.bare(ns.Alts.playerOf(ns.me())) or ""]
    local ownGroup=own and own.group or L["not assigned"]
    pane.raidDetails:SetText(ev and ("RAJD: "..ev.title.."  /  "..ns.Time.format(ev.at)..
        "    |    FILTR: "..activeGroup.label.."  |  TWOJA: "..ownGroup) or "Brak wybranego rajdu")
    local stateText
    if state == "locked" then
        stateText = S.hex.olympus.."REZERWACJE ZABLOKOWANE|r ("..(denyReason or "blokada")..")"
    elseif state == "open" then
        local groupLabel = assigned and assigned.group or "Twoja grupa"
        stateText = S.hex.ok.."ZAPISY OTWARTE|r - mozna rezerwowac dla: "..groupLabel
    else
        stateText = (S.hex.warn or S.hex.gold).."REZERWACJE NIEDOSTEPNE|r ("..(denyReason or "brak dostepu")..")"
    end
    pane.lockState:SetText(stateText)
    for i=1,2 do
        local input=pane.items[i]:GetText() or ""
        pane.hints[i]:SetText(input=="" and "" or hintText(SR.itemID(input)))
    end

    drawClaims(pane,ev,positions)
end

local function build(pane)
    pane.title=S.heading(pane,"PRZYPISZ SWOJ LUP",16)
    pane.title:SetPoint("TOPLEFT",pane,"TOPLEFT",2,-2)

    local function tool(label,x,fn)
        local b=S.button(pane,label,132,24)
        b:SetPoint("TOPRIGHT",pane,"TOPRIGHT",x,0)
        b:SetScript("OnClick",fn)
        return b
    end
    tool(L["Loot catalog"],-284,function() ns.Distribution.catalog(pane) end)
    pane.scanMode=tool(L["RL scan"],-142,function()
        ns.Distribution.toggleScan()
        UI.refresh()
    end)
    pane.scanMode:HookScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText(L["Loot scan: RL + Master Looter"])
        GameTooltip:AddLine(L["AUTO: opening the loot shows the raid choice."],1,1,1)
        GameTooltip:AddLine(L["MANUAL: click the button by the loot or type /inno loot scan."],1,1,1)
        GameTooltip:AddLine(L["Click to change the mode. The setting is saved."],1,0.83,0.4)
        GameTooltip:Show()
    end)
    pane.scanMode:HookScript("OnLeave",function()GameTooltip:Hide()end)
    tool(L["Loot distribution"],0,function() ns.Distribution.open("",selectedId) end)
    pane.choose=S.button(pane,"Wybierz rajd",350,24)
    pane.choose:SetPoint("TOPLEFT",pane.title,"BOTTOMLEFT",0,-12)
    pane.choose:SetScript("OnClick",function(self)
        local options={}
        for _,ev in ipairs(eligible()) do
            local id=ev.id
            options[#options+1]={label=ev.title.." - "..ns.Time.format(ev.at),
                onClick=function() selectedId=id; UI.refresh() end}
        end
        if #options==0 then options[1]={label="Brak rajdow",disabled=true} end
        UI.actionMenu(self,"Rezerwacje: wybierz rajd",options)
    end)
    pane.group=S.button(pane,"Grupa: Wszystkie",195,24)
    pane.group:SetPoint("LEFT",pane.choose,"RIGHT",8,0)
    pane.group:SetScript("OnClick",function(self)
        local ev=selectedEvent(eligible())
        local options={}
        for _,g in ipairs(groupOptions(ev)) do
            local key=g.key
            options[#options+1]={label=g.label,onClick=function() chosenGroup=key;bossKey=0;pane.list:ScrollToTop();UI.refresh() end}
        end
        UI.actionMenu(self,"Filtr grup rajdowych",options)
    end)
    pane.boss=S.button(pane,L["All bosses"],212,24)
    pane.boss:SetPoint("LEFT",pane.group,"RIGHT",8,0)
    pane.boss:SetScript("OnClick",function(self)
        local function choose(key)
            bossKey=key
            pane.list:ScrollToTop()
            UI.refresh()
        end
        local opts={{label=L["All bosses"],onClick=function()choose(0)end}}
        for _,b in ipairs(pane.sources or {}) do
            local src=b.src
            opts[#opts+1]={label=src.name.."  /  "..src.raid.."  ("..b.count..")",onClick=function()choose(src.order)end}
        end
        UI.actionMenu(self,L["Bosses with reservations"],opts)
    end)
    pane.explain=S.text(pane,L["Pick an item from the catalog, or click the field and Shift+click, paste a link or type an ID."],true)
    pane.explain:SetPoint("TOPLEFT",pane.choose,"BOTTOMLEFT",0,-13)
    pane.explain:SetPoint("RIGHT",pane,"RIGHT",-6,0)
    pane.explain:SetWordWrap(false)
    pane.items,pane.hints={},{}
    for i=1,2 do
        local label=S.text(pane,"SoftRes "..i,false)
        label:SetPoint("TOPLEFT",pane.choose,"BOTTOMLEFT",0,-38-(i-1)*34)
        local box=S.editBox(pane,275,23,"ID albo Shift+klik przedmiot")
        box:SetMaxLetters(255)
        box:SetPoint("LEFT",label,"RIGHT",12,0)
        pane.items[i]=box
        local hint=S.text(pane,"",true)
        hint:SetPoint("LEFT",box,"RIGHT",12,0)
        hint:SetPoint("RIGHT",pane,"RIGHT",-5,0)
        hint:SetWordWrap(false)
        pane.hints[i]=hint
        box:SetScript("OnTextChanged",function()
            local input=box:GetText() or ""
            hint:SetText(input=="" and "" or hintText(SR.itemID(input)))
        end)
        box:SetScript("OnReceiveDrag",function(self)
            if not GetCursorInfo then return end
            local kind,itemID,link=GetCursorInfo()
            if kind=="item" and itemID then
                self:SetText(type(link)=="string" and link or tostring(itemID))
                if ClearCursor then ClearCursor() end
            end
        end)
    end
    local function insertLink(link)
        if type(link)~="string" or not pane:IsShown() or UI.currentTab()~="softres" then return end
        if not SR.itemID(link) then return end
        for _,box in ipairs(pane.items) do
            if box:HasFocus() then box:SetText(link);return end
        end
    end
    if hooksecurefunc then
        if ChatEdit_InsertLink then pcall(hooksecurefunc,"ChatEdit_InsertLink",insertLink) end
        if ChatFrameUtil and ChatFrameUtil.InsertLink then
            pcall(hooksecurefunc,ChatFrameUtil,"InsertLink",insertLink)
        end
    end

    pane.save=S.button(pane,"Zapisz rezerwacje",162,25,"primary")
    pane.save:SetPoint("TOPLEFT",pane.choose,"BOTTOMLEFT",0,-98)
    pane.save:SetScript("OnClick",function()
        local ev=selectedEvent(eligible())
        if not ev then status="Wybierz rajd.";UI.refresh();return end
        SR.save(ev.id,pane.items[1]:GetText(),pane.items[2]:GetText(),function(ok,why)
            status=ok and "Rezerwacje zapisane i wyslane do gildii." or (why or "Nie udalo sie zapisac.")
            if not ok then ns.print(status,ns.C.warn) end
            UI.refresh()
        end)
    end)
    pane.clear=S.button(pane,"Wyczysc obie",122,25)
    pane.clear:SetPoint("LEFT",pane.save,"RIGHT",8,0)
    pane.clear:SetScript("OnClick",function()
        local ev=selectedEvent(eligible())
        if not ev then return end
        UI.confirm("Usunac obie swoje rezerwacje dla "..ev.title.."?",function()
            SR.save(ev.id,"","",function(ok,why)
                if ok then
                    pane.items[1]:SetText("");pane.items[2]:SetText("")
                    status="Rezerwacje usuniete."
                else status=why or "Nie udalo sie usunac." end
                UI.refresh()
            end)
        end)
    end)
    pane.lock=S.button(pane,"Blokuj zmiany",148,25,"danger")
    pane.lock:SetPoint("LEFT",pane.clear,"RIGHT",8,0)
    -- Both controls are visible without opening the loot window.
    local request=S.button(pane,L["Player: /inno loot request"],196,25,"primary")
    request:SetPoint("LEFT",pane.lock,"RIGHT",10,0)
    request:SetScript("OnClick",function() ns.Distribution.request() end)
    local scan=S.button(pane,"RL: /inno loot scan",170,25,"primary")
    scan:SetPoint("LEFT",request,"RIGHT",8,0)
    scan:SetScript("OnClick",function() ns.Distribution.scanRaidLoot() end)
    pane.lock:SetScript("OnClick",function()
        local ev=selectedEvent(eligible())
        if not ev then return end
        local wanted=not SR.isLocked(ev)
        UI.confirm((wanted and L["Lock reservations for the raid '%s' for all active groups?"] or L["Unlock reservations for the raid '%s' for all active groups?"]):format(ev.title),function()
            SR.setLocked(ev.id,wanted,function(ok,why)
                status=ok and (wanted and L["Opiekun or Rada - reservations locked."] or L["Opiekun or Rada - reservations unlocked."]) or (why or L["Lock error."])
                UI.refresh()
            end)
        end)
    end)
    pane.status=S.text(pane,"",true)
    pane.status:SetPoint("TOPLEFT",pane.save,"BOTTOMLEFT",0,-8)
    pane.status:SetPoint("RIGHT",pane,"RIGHT",-5,0)
    pane.status:SetHeight(16)
    pane.note=S.text(pane,"",true)
    pane.note:SetPoint("TOPLEFT",pane.save,"BOTTOMLEFT",0,-26)
    pane.note:SetPoint("RIGHT",pane,"RIGHT",-6,0)
    pane.note:SetHeight(17)
    pane.note:SetJustifyV("TOP")
    pane.note:SetWordWrap(true)
    pane.lockState=S.text(pane,"",true)
    pane.lockState:SetPoint("TOPLEFT",pane.note,"BOTTOMLEFT",0,-3)
    pane.lockState:SetHeight(16)
    pane.raidDetails=S.text(pane,"",true)
    pane.raidDetails:SetPoint("TOPLEFT",pane.lockState,"BOTTOMLEFT",0,-7)
    pane.raidDetails:SetPoint("RIGHT",pane,"RIGHT",-6,0)
    pane.raidDetails:SetHeight(18)
    pane.list=UI.newList(pane)
    pane.list.frame:SetPoint("TOPLEFT",pane.raidDetails,"BOTTOMLEFT",0,-7)
    pane.list.frame:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT",0,0)
    pane.list:SetColumns({{fill=true},{width=79,justify="CENTER"},{width=206},{width=140},{width=165}})
    pane.list:SetVirtualized(true)
end
T.tab={id="softres",label="Przypisz swoj lup",short="SoftRes",group="raids",
    icon="Interface\\Icons\\INV_Misc_Bag_10",order=11,build=build,refresh=refresh}
UI.registerTab(T.tab)
