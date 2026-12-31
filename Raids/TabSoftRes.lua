-- INNOMINATE / Przypisz swoj lup -- two synced NEED picks per raid.
local _, ns = ...
local L = ns.L
local S, UI, SR = ns.Skin, ns.UI, ns.SoftRes
local T = {}
local selectedId, shownEvent, chosenGroup = nil, nil, nil
local status = ""
local waiting,queued={},false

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
            if not g.reserve then out[#out+1] = {key=g.id,label=g.label} end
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
    local compact=(pane:GetWidth() or 960)<810
    if pane.compactSR~=compact then
        pane.compactSR=compact
        pane.list:SetColumns(compact and {{fill=true},{width=42,justify="CENTER"},{width=142},{width=104},{width=80},{width=78}}
            or {{fill=true},{width=68,justify="CENTER"},{width=186},{width=124},{width=125},{width=116}})
    end
    local buckets,ordered={},{}
    local claims=SR.claimants(ev and ev.id,ev)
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
            if keep[1].leader then b.hasRL=true end
            b.count=b.count+#keep
        end
    end
    -- Keep bosses grouped, with the leader's reserved drops first.
    table.sort(ordered,function(a,b)
        if a.hasRL~=b.hasRL then return a.hasRL==true end
        return a.src.order<b.src.order
    end)
    local rows={}
    for _,bucket in ipairs(ordered) do
        local src=bucket.src
        table.sort(bucket.items,function(a,b)
            if a.hasRL~=b.hasRL then return a.hasRL end
            if #a.players~=#b.players then return #a.players>#b.players end
            return a.id<b.id
        end)
        rows[#rows+1]={header=true,fillColor={0.31,0.24,0.09,0.58},
            cells={src.name.."    |cffb1bda8"..src.raid.."|r",nil,
                [3]=L["Items: %d"]:format(#bucket.items),[5]=L["Reservations: %d"]:format(bucket.count)}}
        for j,entry in ipairs(bucket.items) do
            local id,n=entry.id,#entry.players
            local label=itemLabel(id)
            local bg=j%2==1 and {0.08,0.21,0.16,0.55} or {0.035,0.11,0.09,0.55}
            for k,r in ipairs(entry.players) do
                local char=r.char or r.player
                local member=ns.Store.member(char)
                local name=UI.classColoured(char,member and member.class)
                if r.leader then name="|cffff6969[RL]|r  "..name end
                local spec=r.gsSpec and ns.GearProfiles.name(r.gsSpec) or "-"
                local group=compact and r.group:gsub("^Grupa ","G") or r.group
                rows[#rows+1]={highlight=true,fillColor=bg,cells={
                    k==1 and label or "",
                    k==1 and ((n>1 and "|cffffbf68" or "|cff88dfa4")..n.."|r") or "",
                    name,spec,ns.Distribution.rankText(r.rank),group.."   |cff98b0a6SR "..r.slot.."|r"},
                    tooltip=function(tip)
                        if tip.SetHyperlink then pcall(tip.SetHyperlink,tip,"item:"..id) end
                        tip:AddLine(src.name.."   /   #"..id,1,0.82,0.35)
                        tip:AddLine(name.."   /   "..spec.."   /   "..r.group.."   /   SR "..r.slot,1,1,1)
                        tip:AddLine(L["90-day attendance: %s"]:format(SR.attendanceText(r.player)),0.65,0.85,0.68)
                    end}
            end
        end
    end
    if #rows>0 then
        table.insert(rows,1,{header=true,cells={L["Item"],compact and L["How many"] or L["Claims"],L["Player"],L["Specialization"],L["Rank"],compact and L["Gr. / SR"] or L["Group / SR"]}})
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
    local party=IsInGroup() and not IsInRaid()
    local mode=ns.Distribution.autoScan() and "|cff76ff98"..L["SCAN ON"].."|r" or "|cffff856e"..L["SCAN OFF"].."|r"
    pane.scanMode:SetText((party and L["Party"] or L["Raid"]).."  •  "..L["Automatic scan: %s"]:format(mode))
    local positions=ev and ns.EventGroups.players(ev) or {}
    if shownEvent ~= id then
        shownEvent=id
        pane.list:ScrollToTop()
        chosenGroup="all"
        local a,b=SR.mine(id)
        pane.items[1]:SetText(a>0 and tostring(a) or "")
        pane.items[2]:SetText(b>0 and tostring(b) or "")
        status=""
    end
    pane.choose:SetText(ev and (ev.title.."  -  "..ns.Time.format(ev.at)) or "Brak dostepnych rajdow")
    local groups=groupOptions(ev)
    -- First entry represents all groups. A single active roster needs no filter.
    local multiple=#groups>2
    pane.group:SetShown(multiple)
    if not multiple and chosenGroup~="all" then
        chosenGroup="all"
        pane.list:ScrollToTop()
    end
    local activeGroup=groups[1]
    for _,g in ipairs(groups) do if g.key==chosenGroup then activeGroup=g;break end end
    chosenGroup=activeGroup.key
    pane.group:SetText(activeGroup.label)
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
    pane.raidDetails:SetText(ev and (L["Your group: %s"]:format(ownGroup)..(multiple and "    |    "..L["Filter: %s"]:format(activeGroup.label) or "")) or L["No raid selected"])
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

    local catalog=S.button(pane,"|TInterface\\Icons\\INV_Misc_Book_09:18:18|t  |cffffda72"..L["LOOT CATALOG"].."|r",192,29,"primary")
    catalog:SetPoint("TOPRIGHT",pane,"TOPRIGHT",0,0)
    catalog:SetScript("OnClick",function() ns.Distribution.catalog(pane) end)
    pane.scanMode=S.button(pane,"",278,29)
    pane.scanMode:SetPoint("RIGHT",catalog,"LEFT",-12,0)
    pane.scanMode:SetScript("OnClick",function()
        ns.Distribution.toggleScan()
        UI.refresh()
    end)
    pane.scanMode:HookScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText(L["Automatic scan for the leader with Master Loot"])
        if ns.Distribution.autoScan() then
            GameTooltip:AddLine(L["Opening the loot shows the event choice."],1,1,1)
            GameTooltip:AddLine(L["Click to turn off the automatic scan."],1,0.83,0.4)
        else
            GameTooltip:AddLine(L["To start the distribution, click Scan loot."],1,1,1)
            GameTooltip:AddLine(L["Click to turn on the automatic scan."],1,0.83,0.4)
        end
        GameTooltip:Show()
    end)
    pane.scanMode:HookScript("OnLeave",function() GameTooltip:Hide() end)
    pane.choose=S.button(pane,L["Choose raid"],390,25)
    pane.choose:SetPoint("TOPLEFT",pane.title,"BOTTOMLEFT",0,-17)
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
    pane.group=S.button(pane,L["All groups"],195,24)
    pane.group:SetPoint("LEFT",pane.choose,"RIGHT",8,0)
    pane.group:SetScript("OnClick",function(self)
        local ev=selectedEvent(eligible())
        local options={}
        for _,g in ipairs(groupOptions(ev)) do
            local key=g.key
            options[#options+1]={label=g.label,onClick=function() chosenGroup=key;pane.list:ScrollToTop();UI.refresh() end}
        end
        UI.actionMenu(self,"Filtr grup rajdowych",options)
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
    local function lootAction(text,x,tip,fn)
        local b=S.button(pane,text,142,25,"primary")
        b:SetPoint("LEFT",pane.save,"LEFT",x,0)
        b:SetScript("OnClick",fn)
        b:HookScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            GameTooltip:SetText(text)
            GameTooltip:AddLine(tip,1,1,1,true)
            GameTooltip:Show()
        end)
        b:HookScript("OnLeave",function() GameTooltip:Hide() end)
        return b
    end
    lootAction(L["Scan loot"],618,L["Leader with Master Loot: open the loot, then choose the event."],function() ns.Distribution.scanRaidLoot() end)
    lootAction(L["Call loot"],466,L["Player: ask the leader to resend the choice window."],function() ns.Distribution.request() end)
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
    pane.compactSR=nil
    pane.list:SetVirtualized(true)
end
T.tab={id="softres",label="Przypisz swoj lup",short="SoftRes",group="raids",
    icon="Interface\\Icons\\INV_Misc_Bag_10",order=11,build=build,refresh=refresh}
UI.registerTab(T.tab)
