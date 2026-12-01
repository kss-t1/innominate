-- GM-only configuration of recruitment access and chat badges.
local _,ns=...
local R,S,UI=ns.Recruitment,ns.Skin,ns.UI
local function register(sec)
    sec.hint("Ikonki czatu moze wlaczyc, wylaczyc i zmienic TYLKO Opiekun (GM). Pozostale rangi maja podglad.")
    local accessRow=CreateFrame("Frame",nil,sec.content)
    accessRow:SetHeight(27)
    local accessLabel=S.text(accessRow,"Rekrutacja dostepna do rangi:",false)
    accessLabel:SetPoint("LEFT",accessRow,"LEFT",0,0)
    local access=S.button(accessRow,"",202,23)
    access:SetPoint("LEFT",accessRow,"LEFT",205,0)
    access:SetScript("OnClick",function(self)
        if not R.isGM() then return end
        local opts={}
        for _,def in ipairs(ns.Store.ranks()) do
            local index=def.index
            opts[#opts+1]={label=def.name.." ("..tostring(index)..")",onClick=function()
                local ok,why=R.set("accessRank",index)
                if not ok then ns.print(why,ns.C.warn) end
                access:SetText(def.name)
            end}
        end
        UI.actionMenu(self,"Oficerowie z dostepem",opts)
    end)
    sec.place(accessRow,32,0,true,function()
        local s=R.config() or {}
        local idx=tonumber(s.accessRank) or 1
        local label="Ranga "..tostring(idx)
        for _,def in ipairs(ns.Store.ranks()) do if def.index==idx then label=def.name end end
        access:SetText(label)
        access:SetEnabled(R.isGM())
    end)

    local icons=sec.choice("Ikonki na czacie","(wymagany INNOMINATE u odbiorcy)",{
        {key=false,label="Wylaczone",width=94}, {key=true,label="Wlaczone",width=94}},
        function() return (R.config() or {}).icons==true end,
        function(v) local ok,why=R.set("icons",v); if not ok then ns.print(why,ns.C.warn) end end,
        R.isGM)
    local alts=sec.choice("Ikona maina na altach","(tylko potwierdzone polaczenia)",{
        {key=false,label="Nie",width=65},{key=true,label="Tak",width=65}},
        function() return (R.config() or {}).altIcons==true end,
        function(v) local ok,why=R.set("altIcons",v); if not ok then ns.print(why,ns.C.warn) end end,
        R.isGM)
    sec.hint("Ikony z iRC (lokalne wyswietlanie): wybierz symbol dla kazdej rangi gildyjnej.")
    for i=0,9 do
        local rank=i
        local row=CreateFrame("Frame",nil,sec.content)
        row:SetHeight(27)
        local caption=S.text(row,"",false)
        caption:SetPoint("LEFT",row,"LEFT",6,0)
        caption:SetWidth(190)
        local texture=row:CreateTexture(nil,"ARTWORK")
        texture:SetSize(20,20)
        texture:SetPoint("LEFT",row,"LEFT",197,0)
        local btn=S.button(row,"",180,22)
        btn:SetPoint("LEFT",texture,"RIGHT",9,0)
        btn:SetScript("OnClick",function(self)
            if not R.isGM() then return end
            local menu={}
            for _,id in ipairs(R.iconOrder) do
                local k=id
                menu[#menu+1]={label=k,onClick=function()
                    local ok,why=R.set("badge"..tostring(rank),k)
                    if not ok then ns.print(why,ns.C.warn) end
                    local s=R.config() or {}
                    local current=s.badges and s.badges[rank] or "NONE"
                    btn:SetText(current or "NONE")
                    texture:SetTexture(R.iconPath(current))
                    texture:SetShown(R.iconPath(current)~=nil)
                end}
            end
            UI.actionMenu(self,"Ikona rangi",menu)
        end)
        sec.place(row,29,0,true,function()
            local name="Ranga "..rank
            for _,def in ipairs(ns.Store.ranks()) do if def.index==rank then name=def.name;break end end
            caption:SetText(name)
            local s=R.config() or {}
            local id=s.badges and s.badges[rank] or "NONE"
            texture:SetTexture(R.iconPath(id))
            texture:SetShown(R.iconPath(id)~=nil)
            btn:SetText(id)
            btn:SetEnabled(R.isGM())
        end)
    end
    sec.hint("Rekrutacja: makra osobiste, powitanie synchronizowane, ikony widoczne tylko z INNOMINATE.")
end
ns.Settings.section("recruitment", "Rekrutacja i ikonki rang", 45, register)
