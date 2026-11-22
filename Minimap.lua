--[[---------------------------------------------------------------------
  Minimap — a button on the minimap's rim, and the add-on compartment.

  The same hand-built button as SystematicLayers rather than LibDBIcon,
  because an addon here cannot pull in a library and the button is
  small: the classic tracking-border ring, the guild tabard icon, a drag
  that moves it round the rim, and the angle kept in saved settings.

    left-click   open or close the window
    right-click  the Guild Manager tab
    drag         move it round the minimap

  Golden minimap rim shows the INNOMINATE symbol without layer markers.

  The tooltip answers what a raider most often opens the window for
  without opening it: what role am I down as, which raid groups am I
  in, the next raid I'm going to (2.0: when it starts on the realm's
  clock, and where I stand in it), and how many bounties are open (and,
  for those who approve claims, how many wait for it).

  On clients with the add-on compartment (the dropdown by the minimap
  on modern clients), the TOC's AddonCompartmentFunc lines put the addon
  there too, whether or not the rim button is shown. A client without
  one ignores those lines.

  2.0's look: the ring stays (it is what says "minimap button"), the
  glow under the mouse is the theme's gold rather than the stock blue,
  the icon is round where the client can mask a texture (cut square to
  the ring's opening where it can't), and it sinks a pixel while pressed.
-----------------------------------------------------------------------]]

local _, ns = ...
local L = ns.L

local M = {}
ns.Minimap = M

local S = ns.Skin

local ICON = "Interface\\AddOns\\Innominate\\Assets\\PhoenixIcon.tga"
local GLOW = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight"
local ROUND_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

-- The client's Lua 5.1 has math.atan2; Lua 5.3 (the test harness) moved
-- the two-argument form into math.atan.
local atan2 = math.atan2 or math.atan

local button

local function place()
    local angle  = math.rad(ns.settings.minimapAngle or 200)
    local radius = (Minimap:GetWidth() / 2) + 5

    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function onDragUpdate()
    local mx, my = Minimap:GetCenter()
    if not mx then
        return
    end

    local cx, cy = GetCursorPosition()
    local scale  = Minimap:GetEffectiveScale()
    if not scale or scale <= 0 then
        scale = 1
    end

    ns.settings.minimapAngle = math.deg(atan2(cy / scale - my, cx / scale - mx))
    place()
end

local function onClick(_, mouse)
    if not ns.Access.check(true) then return end
    if mouse == "RightButton" then
        ns.UI.open("manager")
    else
        ns.UI.toggle()
    end
end

--- The names of the raid groups you are in that you may see: a hidden
--- group is for builders, so a member on one is not told it exists.
--- What the button and the compartment say on hover.
function M.tooltip(tip)
    local gold, dim = S.colour.gold, S.colour.dim

    tip:AddLine("INNOMINATE LITE | " .. ns.VERSION, gold[1], gold[2], gold[3])

    local me = ns.me()
    if not ns.myGuild() then
        tip:AddLine(L["You're not in a guild."], 1, 1, 1)
    elseif ns.Store.source() == "none" then
        -- The guild hasn't answered yet: "no role" would be a guess, not
        -- an answer.
        tip:AddLine(L["Wczytywanie danych Zakonu..."], dim[1], dim[2], dim[3], true)
    elseif me then
        local tag = ns.Store.tagOf(me)
        tip:AddLine(L["Your role: %s"]:format(S.roleText(tag.role)), 1, 1, 1)


    end


    tip:AddLine(L["Left-click: open ForeverGuild+"], 0.6, 0.6, 0.6)
    tip:AddLine(L["Right-click: Guild Manager"], 0.6, 0.6, 0.6)
end

local function showTooltip(owner)
    if not ns.Access.allowed() then return end
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    M.tooltip(GameTooltip)
    GameTooltip:Show()
end

--- The icon round, where the client can mask a texture; nothing (the
--- square cut stays) where it can't.
local function roundIcon(icon)
    if not button.CreateMaskTexture then
        return false
    end

    local ok, mask = pcall(button.CreateMaskTexture, button)
    if not ok or type(mask) ~= "table" then
        return false
    end
    if not pcall(mask.SetTexture, mask, ROUND_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE") then
        return false
    end
    mask:SetAllPoints(icon)

    return (pcall(icon.AddMaskTexture, icon, mask))
end

local function build()
    if button or not Minimap then
        return
    end

    button = CreateFrame("Button", "InnominateMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")

    -- The theme's gold under the mouse: a HIGHLIGHT-layer texture, which
    -- the client shows and hides by itself.
    local glow = button:CreateTexture(nil, "HIGHLIGHT")
    glow:SetTexture(GLOW)
    glow:SetAllPoints()
    glow:SetBlendMode("ADD")
    glow:SetVertexColor(S.colour.gold[1], S.colour.gold[2], S.colour.gold[3], 1)
    button.glow = glow

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetSize(23, 23)
    icon:SetPoint("TOPLEFT", 4, -4)
    -- Trim the icon's own frame so it sits inside the ring.
    icon:SetTexCoord(0, 1, 0, 1)
    button.icon = icon
    roundIcon(icon)

    local ring = button:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetSize(53, 53)
    ring:SetPoint("TOPLEFT")
    button.ring = ring

    -- Pressed: the icon sinks a pixel.
    button:SetScript("OnMouseDown", function()
        icon:SetPoint("TOPLEFT", 5, -5)
    end)
    button:SetScript("OnMouseUp", function()
        icon:SetPoint("TOPLEFT", 4, -4)
    end)

    button:SetScript("OnClick", onClick)
    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", ns.Performance.script("OnUpdate Minimap drag", onDragUpdate))
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    button:SetScript("OnEnter", showTooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    place()
    M.refresh()
end

--- Show or hide the button per ns.settings.minimap.
function M.refresh()
    if not button then
        return
    end

    button:SetShown(ns.Access.allowed() and ns.settings.minimap and true or false)

    -- One clear, neutral gold minimap rim, independent of legacy layers.
    button.ring:SetVertexColor(0.95, 0.82, 0.43)
end

ns.onReady(build)

-- The add-on compartment calls these by name, from the TOC. Global by
-- necessity, and prefixed so nothing else could own the same names.
function ForeverGuild_OnCompartmentClick(_, mouse)
    if not ns.Access.check(true) then return end
    onClick(nil, mouse)
end

function ForeverGuild_OnCompartmentEnter(_, frame)
    if not ns.Access.allowed() then return end
    showTooltip(frame)
end

function ForeverGuild_OnCompartmentLeave()
    GameTooltip:Hide()
end
