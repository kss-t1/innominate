-- INNOMINATE: tree of ranks, graphics without duplicate application chrome.
local _, ns = ...
local R = {}
local art = "Interface\\AddOns\\Innominate\\Assets\\RankTree.tga"
function R.build(pane)
    pane.image = pane:CreateTexture(nil, "ARTWORK")
    pane.image:SetTexture(art)
    pane.image:SetPoint("CENTER",pane,"CENTER",0,0)
    pane.image:SetTexCoord(0,1,0,1)
    pane.image:SetSize(850,638)
    local function size()
        local w,h=pane:GetWidth()-8,pane:GetHeight()-8
        local scale=math.min(1,w/850,h/638)
        pane.image:SetSize(850*scale,638*scale)
    end
    pane:HookScript("OnSizeChanged",size)
    size()
end
ns.UI.registerTab({id="rulesTree",label="Drzewo Rang",short="Drzewo Rang",group="rules",order=0,
    icon="Interface\\AddOns\\Innominate\\Assets\\RankTreeIcon.tga",build=R.build,
    refresh=function() end})
