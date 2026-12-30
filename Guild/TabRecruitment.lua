-- Recruitment panel: officer/GM-only, locally stored chat announcements.
local _,ns=...
local R,S,UI=ns.Recruitment,ns.Skin,ns.UI
local CHANNEL_ORDER={"GUILD","GENERAL","TRADE","SAY","YELL","OFFICER"}
local selected=nil
local selectedChannel="GUILD"
local function showMessage(message,ok)
    ns.print(message,ok and ns.C.ok or ns.C.warn)
end
local function build(pane)
    pane.title=S.heading(pane,"REKRUTACJA ZAKONU",16)
    pane.title:SetPoint("TOPLEFT",pane,"TOPLEFT",3,-4)
    pane.help=S.text(pane,"Ogloszenia zapisane na tym koncie. Wysylka tylko po kliknieciu.",true)
    pane.help:SetPoint("TOPLEFT",pane.title,"BOTTOMLEFT",0,-5)

    pane.label1=S.text(pane,"Nazwa makra",false)
    pane.label1:SetPoint("TOPLEFT",pane,"TOPLEFT",5,-56)
    pane.name=S.editBox(pane,240,24,"np. Rekrutacja PvE")
    pane.name:SetPoint("TOPLEFT",pane,"TOPLEFT",91,-51)
    pane.name:SetMaxLetters(42)
    pane.channel=S.button(pane,"Gildia",146,24)
    pane.channel:SetPoint("LEFT",pane.name,"RIGHT",12,0)
    pane.channel:SetScript("OnClick",function(self)
        local opts={}
        for _,k in ipairs(CHANNEL_ORDER) do
            local key=k
            opts[#opts+1]={label=(selectedChannel==key and "* " or "  ")..R.channels[key], onClick=function()
                selectedChannel=key; pane.channel:SetText(R.channels[key])
            end}
        end
        UI.actionMenu(self,"Kanal ogloszenia",opts)
    end)
    pane.label2=S.text(pane,"Tekst",false)
    pane.label2:SetPoint("TOPLEFT",pane,"TOPLEFT",5,-89)
    -- Multiline editor: no horizontal cut-off of a long recruitment ad.
    -- The game still sends just one chat message, up to 255 bytes.
    pane.body=S.editBox(pane,510,64,"Ogloszenie na czat (maks. 255 bajtow)")
    pane.body:SetPoint("TOPLEFT",pane,"TOPLEFT",91,-83)
    pane.body:SetPoint("RIGHT",pane,"RIGHT",-5,0)
    pane.body:SetMultiLine(true)
    pane.body:SetTextInsets(7,7,5,5)
    pane.body:SetMaxLetters(R.ADVERT_MAX or 255)
    if pane.body.SetMaxBytes then pane.body:SetMaxBytes(R.ADVERT_MAX or 255) end
    pane.body:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    pane.counter=S.text(pane,"0 / 255 bajtow",true)
    pane.counter:SetPoint("TOPRIGHT",pane.body,"BOTTOMRIGHT",-3,-4)
    pane.counter:SetWordWrap(false)
    local function updateCounter()
        local n=#(pane.body:GetText() or "")
        pane.counter:SetText(n.." / 255 bajtow")
        if n>255 then pane.counter:SetTextColor(1,0.35,0.25)
        else pane.counter:SetTextColor(0.68,0.76,0.67) end
    end
    pane.body:SetScript("OnTextChanged",updateCounter)
    pane.save=S.button(pane,"Zapisz makro",118,24)
    pane.save:SetPoint("TOPLEFT",pane,"TOPLEFT",91,-172)
    pane.remove=S.button(pane,"Usun wybrane",118,24)
    pane.remove:SetPoint("LEFT",pane.save,"RIGHT",8,0)
    pane.send=S.button(pane,"Wyslij teraz",124,24)
    pane.send:SetPoint("LEFT",pane.remove,"RIGHT",8,0)
    pane.new=S.button(pane,"Nowe",92,24)
    pane.new:SetPoint("LEFT",pane.send,"RIGHT",8,0)

    local function choose(i)
        selected=i
        local row=i and R.adverts()[i]
        pane.name:SetText(row and row.name or "")
        pane.body:SetText(row and row.body or "")
        selectedChannel=row and row.channel or "GUILD"
        pane.channel:SetText(R.channels[selectedChannel] or "Gildia")
        pane:Refresh()
    end
    pane.save:SetScript("OnClick",function()
        local ok,why=R.saveAdvert(selected,pane.name:GetText(),pane.body:GetText(),selectedChannel)
        if not ok then showMessage(why,false); return end
        if not selected then selected=#R.adverts() end
        showMessage("Zapisano makro rekrutacyjne.",true)
        pane:Refresh()
    end)
    pane.remove:SetScript("OnClick",function()
        if R.deleteAdvert(selected) then choose(nil); showMessage("Usunieto makro.",true) end
    end)
    pane.send:SetScript("OnClick",function()
        if not selected then showMessage("Najpierw zapisz i wybierz ogloszenie.",false);return end
        local ok,why=R.sendAdvert(selected)
        if why then showMessage(why,ok) end
    end)
    pane.new:SetScript("OnClick",function() choose(nil) end)

    pane.listLabel=S.text(pane,"ZAPISANE OGLOSZENIA (kliknij, by edytowac)",false)
    pane.listLabel:SetPoint("TOPLEFT",pane,"TOPLEFT",3,-211)
    pane.list=UI.newList(pane)
    pane.list.frame:SetPoint("TOPLEFT",pane,"TOPLEFT",0,-232)
    pane.list.frame:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT",0,2)
    pane.list:SetColumns({{width=32,justify="CENTER"},{width=158},{width=86},{fill=true}})

    function pane:Refresh()
        local can=R.canUse()
        for _,w in ipairs({self.name,self.body,self.save,self.channel,self.new}) do w:SetEnabled(can) end
        self.send:SetEnabled(can and selected~=nil)
        self.remove:SetEnabled(can and selected~=nil)
        local saved=R.adverts()
        local rows={{header=true,cells={"#","NAZWA","KANAL","TRESC"}}}
        for i,a in ipairs(saved) do
            local idx=i
            rows[#rows+1]={selected=selected==idx,cells={tostring(i),a.name,R.channels[a.channel] or "?",a.body},
                onClick=function() choose(idx) end}
        end
        if #saved==0 then rows[#rows+1]={cells={"", "Brak ogloszen. Wprowadz i zapisz pierwsze makro."}} end
        self.list:SetRows(rows)
    end
    pane:Refresh()
end
UI.registerTab({id="recruitment",label="Rekrutacja",short="rekrutacja",group="admin",
    icon="Interface\\Icons\\INV_Letter_15",
    shown=function() return R.canUse() end,
    noAccess=function() return "Dostep do Rekrutacji nadaje Opiekun w Ustawieniach." end,
    build=build,refresh=function(pane) pane:Refresh() end})
