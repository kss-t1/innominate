-- INNOMINATE LITE: local characters and main/alt links only.
-- No raid/loot/attunement queries, timers or raid team lists.
local _, ns = ...
local S, UI = ns.Skin, ns.UI
local T = {}; ns.CharactersTab = T
local listRev = nil
local function mine()
    return ns.Alts and ns.Alts.mine and ns.Alts.mine() or {}
end
local function redraw(pane)
    local chars = mine()
    local rows = { {header=true, cells={"POSTAC", "POZIOM", "MAIN / ALT", "STATUS"}} }
    for _, e in ipairs(chars) do
        local state = e.isMain and "Main" or (e.linked and "Alt (powiazany)" or "Alt")
        if e.here then state = state .. " - aktywna" end
        rows[#rows+1] = {id=e.guid, cells={
            ns.shortName(e.name), tostring(e.level or "?"), state,
            e.onRoster and "W gildii" or "Poza lista gildii",
        }, selected=pane.selected==e.guid,
        onClick=function()pane.selected=e.guid;redraw(pane)end}
    end
    pane.list:SetRows(rows)
    pane.note:SetText(#chars == 0 and "Postacie pojawia sie po zalogowaniu i odczycie danych gildii."
        or "Wybierz postac. Ustawienie maina wymaga, aby byla na liscie gildii.")
    local chosen
    for _,e in ipairs(chars) do if e.guid==pane.selected then chosen=e;break end end
    pane.makeMain:SetEnabled(chosen and chosen.onRoster and not chosen.isMain or false)
    pane.makeMain.guid = chosen and chosen.guid
end
function T.build(pane)
    local title=S.heading(pane, "MOJE POSTACIE - LITE", 18)
    title:SetPoint("TOPLEFT",pane,"TOPLEFT",4,-4)
    local desc=S.text(pane,"Postacie, powiazania main/alt i podstawowe dane. Usunieto wszelkie informacje rajdowe.",true)
    desc:SetPoint("TOPLEFT",pane,"TOPLEFT",4,-34)
    desc:SetPoint("RIGHT",pane,"RIGHT",-4,0)
    pane.list=UI.newList(pane)
    pane.list.frame:SetPoint("TOPLEFT",pane,"TOPLEFT",0,-68)
    pane.list.frame:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT",0,49)
    pane.list:SetColumns({{fill=true},{width=78},{width=190},{width=165}})
    pane.note=S.text(pane,"",true)
    pane.note:SetPoint("BOTTOMLEFT",pane,"BOTTOMLEFT",3,13)
    pane.note:SetPoint("RIGHT",pane,"RIGHT",-150,0)
    pane.makeMain=S.button(pane,"Ustaw jako main",142,24)
    pane.makeMain:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT",-2,3)
    pane.makeMain:SetScript("OnClick",function(self)
        if not self.guid or not ns.Alts or not ns.Alts.setMain then return end
        ns.Alts.setMain(self.guid,function(ok,why)
            ns.print(ok and "Zmieniono postac glowna." or tostring(why or "Nie mozna zmienic maina."),not ok and ns.C.warn or nil)
            redraw(pane)
        end)
    end)
end
function T.refresh(pane) if pane and pane.list then redraw(pane) end end
UI.registerTab({id="characters",label="Moje postacie",short="Characters",group="guild",
    icon="Interface\\Icons\\INV_Misc_Book_09",build=T.build,refresh=T.refresh})
