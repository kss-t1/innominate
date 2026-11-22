-- INNOMINATE v1.5.40 - Kodeks Zakonu: full HD poster only.
local _, ns = ...
local art = "Interface\\AddOns\\Innominate\\Assets\\GuildCode.tga"
local function build(pane)
    local image=pane:CreateTexture(nil,"ARTWORK")
    image:SetTexture(art)
    image:SetPoint("CENTER",pane,"CENTER",0,0)
    image:SetTexCoord(0,1,0,1)
    local function resize()
        local w=math.max(8,pane:GetWidth()-28)
        local h=math.max(8,pane:GetHeight()-28)
        -- Source is 1024x768 (4:3); fit BOTH dimensions, never crop.
        -- Keep full quality: no resampling or altered original asset.
        local scale=math.min(w/1024,h/768)
        image:SetSize(1024*scale,768*scale)
    end
    pane:HookScript("OnSizeChanged",resize)
    pane:HookScript("OnShow",resize)
    resize()
end
ns.UI.registerTab({id="guildCode",label="Kodeks Zakonu",short="Kodeks",group="rules",order=1,
    icon="Interface\\AddOns\\Innominate\\Assets\\GuildCodeIcon.tga",build=build,
    refresh=function() end})
