-- INNOMINATE 1.5.33: optional launcher for Titan Panel (LibDataBroker).
-- Titan 9.3.5 bundles an LDB display. Nothing loads without that library.
local _, ns = ...
local icon = "Interface\\AddOns\\Innominate\\Assets\\PhoenixIcon.tga"
local created = false
local function register()
    if created or not ns.UI then return end
    local stub = _G.LibStub
    local broker = stub and stub.GetLibrary and stub:GetLibrary("LibDataBroker-1.1", true)
    if not broker or type(broker.NewDataObject) ~= "function" then return end
    local entry = broker.GetDataObjectByName and broker:GetDataObjectByName("INNOMINATE") or nil
    if not entry then
        entry = broker:NewDataObject("INNOMINATE", {
            type = "launcher", text = "INNOMINATE", label = "INNOMINATE",
            icon = icon,
            OnClick = function(_, button)
                if button == "RightButton" then ns.UI.open("raids")
                else ns.UI.toggle() end
            end,
            OnTooltipShow = function(tooltip)
                tooltip:AddLine("INNOMINATE", 1, .78, .36)
                tooltip:AddLine("Lewy: otworz / zamknij; prawy: zapisy na rajdy", .8, .8, .8)
            end,
        })
    end
    created = entry ~= nil
end
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, evt, name)
    if evt == "PLAYER_LOGIN" or (evt == "ADDON_LOADED" and name and name:lower():find("titan",1,true)) then
        register()
    end
end)
if ns.onReady then ns.onReady(register) end
