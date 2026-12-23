-- INNOMINATE / Przypisz swoj lup -- two synced NEED picks per raid.
local _, ns = ...
local S, UI, SR = ns.Skin, ns.UI, ns.SoftRes
local T = {}
local selectedId, shownEvent, chosenGroup = nil, nil, nil
local status = ""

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
            out[#out+1] = {key=g.label,label=g.label}
        end
    end
    out[#out+1] = {key="none",label="Bez przydzielonej grupy"}
    return out
end
local function groupOf(ev, name)
    if not ev or not ns.EventGroups then return "Bez grupy" end
    local players = ns.EventGroups.players(ev)
    local p=ns.Alts.playerOf(name)
    local info=players[ns.Store.bare(p)]
    return info and info.group or "Bez grupy"
end
local function matchingGroup(group)
    return chosenGroup=="all" or (chosenGroup=="none" and group=="Bez grupy") or chosenGroup==group
end
local function hintText(item)
    return item and (S.hex.ok..SR.itemText(item).."|r") or (S.hex.olympus.."Wpisz ID lub link item|r")
end

local function refresh(pane)
    local ev=selectedEvent(eligible())
    local id=ev and ev.id
    if shownEvent ~= id then
        shownEvent=id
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
    pane.lock:SetEnabled(ready and ev.at>ns.now() and not ev.cancelled)
    pane.lock:SetText(SR.manualLock(id) and "Odblokuj zmiany" or "Blokuj zmiany")
    pane.status:SetText(status)
    pane.note:SetText("SoftRes 1 i 2 są równorzędne. Wybierz do dwóch różnych przedmiotów. Zasady znajdziesz w Regulaminie.\nRezerwuj w aktywnej grupie przed startem rajdu i przed blokadą Opiekuna lub Rady.")
    local ownGroup = assigned and assigned.group or "brak przydzialu"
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

    local rows={{header=true,cells={"PRZEDMIOT", "REZERWUJACY / FREKWENCJA", "RANGA / GRUPA"}}}
    local claims=SR.claimants(id)
    local ids={}
    for item in pairs(claims) do ids[#ids+1]=item end
    table.sort(ids)
    for _,item in ipairs(ids) do
        local filtered={}
        for _,r in ipairs(claims[item]) do
            local group=groupOf(ev,r.player)
            if matchingGroup(group) then
                r.group=group
                filtered[#filtered+1]=r
            end
        end
        if #filtered>0 then
            local itemLink="item:"..item
            local function tooltip(tip)
                -- Native WoW item tooltip, including quality-coloured name and stats.
                if tip.SetHyperlink then
                    local ok=pcall(tip.SetHyperlink,tip,itemLink)
                    if ok then return end
                end
                tip:AddLine(SR.itemText(item),1,0.82,0.35)
            end
            rows[#rows+1]={header=true,highlight=true,
                cells={SR.itemText(item),"",("%d chetnych"):format(#filtered)},tooltip=tooltip}
            for k,r in ipairs(filtered) do
                local member=ns.Store.member(r.player)
                local colored=UI.classColoured(r.player,member and member.class)
                local pct=SR.attendanceText(r.player)
                rows[#rows+1]={highlight=true,
                    cells={r.leader and "|cffffcc44RL • SoftRes|r" or "Rezerwacja SR",
                        colored.."  |cffb0d3a9"..pct.."|r",
                        ns.Distribution.rankText(r.rank).."  /  "..r.group.."  / SoftRes "..r.slot},
                    tooltip=function(tip)
                        tip:AddLine(SR.itemText(item),1,0.82,0.35)
                        tip:AddLine(ns.Store.bare(r.player).." - "..r.rank,0.9,0.8,0.4)
                        tip:AddLine("Grupa: "..r.group,1,1,1)
                        tip:AddLine("Frekwencja z 90 dni: "..pct,0.65,0.85,0.68)
                        tip:AddLine("Pierwszeństwo SR ma wyłącznie prowadzący tej grupy.",1,1,1,true)
                        tip:AddLine("Przydzial potwierdza lider rajdu.",0.85,0.85,0.78)
                    end}
            end
        end
    end
    if #rows==1 then rows[#rows+1]={cells={"","Brak rezerwacji w wybranej grupie", ""}} end
    pane.list:SetRows(rows)
end

local function build(pane)
    pane.title=S.heading(pane,"PRZYPISZ SWOJ LUP",16)
    pane.title:SetPoint("TOPLEFT",pane,"TOPLEFT",2,-2)

    local function tool(label,x,fn)
        local b=S.button(pane,label,132,24)
        b:SetPoint("TOPRIGHT",pane,"TOPRIGHT",x,0)
        b:SetScript("OnClick",fn)
    end
    tool("Katalog łupów",-284,function() ns.Distribution.catalog(pane) end)
    tool("Test solo",-142,function() ns.Distribution.open("test") end)
    tool("Podział łupów",0,function() ns.Distribution.open("",selectedId) end)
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
            options[#options+1]={label=g.label,onClick=function() chosenGroup=key;UI.refresh() end}
        end
        UI.actionMenu(self,"Filtr grup rajdowych",options)
    end)
    pane.explain=S.text(pane,"Shift+klik na przedmiocie w grze, gdy pole jest aktywne; albo wklej link / wpisz ID (np. z Wowhead).",true)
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
    pane.save:SetPoint("TOPLEFT",pane.choose,"BOTTOMLEFT",0,-113)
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
    pane.lock:SetScript("OnClick",function()
        local ev=selectedEvent(eligible())
        if not ev then return end
        local wanted=not SR.manualLock(ev.id)
        UI.confirm((wanted and "Zablokowac" or "Odblokowac").." rezerwacje dla rajdu '"..ev.title.."' dla calej gildii?",function()
            SR.setLocked(ev.id,wanted,function(ok,why)
                status=ok and (wanted and "Opiekun lub Rada – rezerwacje zablokowane." or "Opiekun lub Rada – rezerwacje odblokowane.") or (why or "Blad blokady.")
                UI.refresh()
            end)
        end)
    end)
    pane.status=S.text(pane,"",true)
    pane.status:SetPoint("TOPLEFT",pane.save,"BOTTOMLEFT",0,-8)
    pane.status:SetPoint("RIGHT",pane,"RIGHT",-5,0)
    pane.status:SetHeight(16)
    pane.note=S.text(pane,"",true)
    pane.note:SetPoint("TOPLEFT",pane.save,"BOTTOMLEFT",0,-30)
    pane.note:SetPoint("RIGHT",pane,"RIGHT",-6,0)
    pane.note:SetHeight(34)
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
    pane.list:SetColumns({{width=220},{fill=true},{width=286}})
end
T.tab={id="softres",label="Przypisz swoj lup",short="SoftRes",group="raids",
    icon="Interface\\Icons\\INV_Misc_Bag_10",order=11,build=build,refresh=refresh}
UI.registerTab(T.tab)
