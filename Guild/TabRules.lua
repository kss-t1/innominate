-- INNOMINATE: the two poster tabs under Rules, each one image scaled to fit.
local _, ns = ...

local ASSETS = "Interface\\AddOns\\Innominate\\Assets\\"

-- margin: room left around the image; upscale: may grow past its own size.
local function imageTab(def, art, w, h, margin, upscale)
    def.build = function(pane)
        local image = pane:CreateTexture(nil, "ARTWORK")
        image:SetTexture(ASSETS .. art)
        image:SetPoint("CENTER", pane, "CENTER", 0, 0)
        local function resize()
            local scale = math.min(math.max(8, pane:GetWidth() - margin) / w,
                math.max(8, pane:GetHeight() - margin) / h)
            if not upscale then scale = math.min(1, scale) end
            image:SetSize(w * scale, h * scale)
        end
        pane:HookScript("OnSizeChanged", resize)
        pane:HookScript("OnShow", resize)
        resize()
    end
    def.refresh = function() end
    def.group = "rules"
    ns.UI.registerTab(def)
end

imageTab({ id = "rulesTree", label = "Drzewo Rang", short = "Drzewo Rang", order = 0,
    icon = ASSETS .. "RankTreeIcon.tga" }, "RankTree.tga", 850, 638, 8, false)
imageTab({ id = "guildCode", label = "Kodeks Zakonu", short = "Kodeks", order = 1,
    icon = ASSETS .. "GuildCodeIcon.tga" }, "GuildCode.tga", 1024, 768, 28, true)
