-- Administration navigation: reuse the original pages as lazily built
-- children. Only the page on screen is refreshed; no new timers or comms.
local _, ns = ...
local UI, S, L = ns.UI, ns.Skin, ns.L
local A = {}
ns.AdminPages = A

local manager = { id = "manager", selected = "manager", pages = {
    { def = ns.GuildManagerPage, label = "Zarzad gildii", width = 150 },
} }

local function allowed(page)
    return not page.def.shown or page.def.shown() == true
end

local function findPage(group, id)
    for _, page in ipairs(group.pages) do
        if page.def.id == id then return page end
    end
end

local function refreshGroup(group, pane)
    if not pane.adminButtons then return end
    local page = findPage(group, group.selected)
    -- A lost permission immediately hides a restricted page.
    if not page or not allowed(page) then
        if not page or (ns.myGuild() and ns.me() and ns.Store.member(ns.me())) then
            group.selected = group.pages[1].def.id
        end
        page = group.pages[1]
    end
    if not allowed(page) then page = nil end

    for _, p in ipairs(group.pages) do
        local id = p.def.id
        local button = pane.adminButtons[id]
        button:SetShown(allowed(p))
        S.setSelected(button, p == page)
        local child = pane.adminChildren[id]
        if child and p ~= page and child:IsShown() then
            if child.copy and child.copy.edit then child.copy.edit:ClearFocus() end
            if child.paste and child.paste.edit then child.paste.edit:ClearFocus() end
            child:Hide()
        end
    end
    if not page then return end
    local id = page.def.id
    local child = pane.adminChildren[id]
    if not child then
        child = CreateFrame("Frame", nil, pane)
        child:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -34)
        child:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
        pane.adminChildren[id] = child
        -- Do not retry a partially built view on every refresh.
        local ok, err = pcall(page.def.build, child)
        if not ok then
            child.adminBroken = true
            local note = S.text(child, "Blad zakladki. Uzyj /reload, aby sprobowac ponownie.", true)
            note:SetPoint("CENTER")
            geterrorhandler()(err)
        end
    end
    child:Show()
    if not child.adminBroken and page.def.refresh then page.def.refresh(child) end
end

local function buildGroup(group, pane)
    pane.adminButtons, pane.adminChildren = {}, {}
    local x = 0
    for _, page in ipairs(group.pages) do
        local id = page.def.id
        local button = S.button(pane, page.label, page.width, 24)
        button:SetPoint("TOPLEFT", pane, "TOPLEFT", x, 0)
        button:SetScript("OnClick", function()
            if not allowed(page) then return end
            group.selected = id
            -- The normal UI path also dismisses any open row menu.
            UI.showTab(group.id)
        end)
        pane.adminButtons[id] = button
        x = x + page.width + 8
    end
    local line = S.rule(pane)
    line:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -29)
    line:SetPoint("RIGHT", pane, "RIGHT", 0, 0)
end

local managerDef = ns.GuildManagerPage
UI.registerTab({
    id = manager.id, label = managerDef.label, short = managerDef.short,
    group = managerDef.group, icon = managerDef.icon,
    build = function(pane) buildGroup(manager, pane) end,
    refresh = function(pane) refreshGroup(manager, pane) end,
})

-- Compatibility: preserve the existing slash commands and direct UI calls.
function A.route(id)
    if id == "exportall" or id == "import" or id == "transfer" then
        return manager.id
    elseif id == "audit" then
        -- Redirect old saved audit navigation to the remaining manager page.
        return manager.id
    end
    return id
end

ns.on("ADDON_LOADED", function(name)
    if name ~= ns.ADDON_NAME or not ns.settings then return end
    local id = ns.settings.windowTab
    if id == "import" or id == "exportall" or id == "transfer" then
        ns.settings.windowTab = "statistics"
    elseif id == "audit" then
        manager.selected = "manager"
        ns.settings.windowTab = manager.id
    elseif id == "achievements" then
        -- Retired in 1.9.15: open guild statistics instead of a dead tab.
        ns.settings.windowTab = "statistics"
    end
end)

-- Standalone Optymalizacja: this remains a personal setting, available
-- to all guild members regardless of their administrative rank.
local function line(parent, text, x, y)
    local fs = S.text(parent, text, true)
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    fs:SetPoint("RIGHT", parent, "RIGHT", -12, 0)
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    return fs
end
local function buildOptimization(pane)
    local title = S.heading(pane, "Optymalizacja", 16)
    title:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -2)
    local intro = line(pane, "Ustawienia indywidualne - nie zmieniaja konfiguracji innych czlonkow Zakonu.", 0, 30)
    intro:SetHeight(30)

    local panel = CreateFrame("Frame", nil, pane, "BackdropTemplate")
    S.panel(panel, true)
    panel:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -67)
    panel:SetPoint("RIGHT", pane, "RIGHT", 0, 0)
    panel:SetHeight(410)
    local netTitle = S.heading(panel, "Synchronizacja - tryb oszczedny", 14)
    netTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -16)
    local netRule = S.rule(panel)
    netRule:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -38)
    netRule:SetPoint("RIGHT", panel, "RIGHT", -14, 0)
    local pauseHidden = S.checkbox(panel, "Wstrzymaj synchronizacje i statystyki w tle, gdy okno jest schowane",
        function() return ns.settings.pauseTransfersWhenHidden == true end,
        function(value)
            ns.settings.pauseTransfersWhenHidden = value
            if ns.NetworkControl then ns.NetworkControl.refreshMode(true) end
        end)
    pauseHidden:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -53)
    pane.pauseHidden = pauseHidden
    local pauseDesc = line(panel,
        "Wstrzymuje wymiane danych oraz automatyczne odczyty rankingow, GS i wyszukiwania. Lokalna obserwacja online nadal dziala, bez dodatkowych odczytow gildii.",40,88)
    pauseDesc:SetHeight(52)
    local fullStop = S.checkbox(panel, "Calkowicie wylacz wymiane danych addonu (nawet przy otwartym oknie)",
        function() return ns.settings.disableAllTransfers == true end,
        function(value)
            ns.settings.disableAllTransfers = value
            if ns.NetworkControl then ns.NetworkControl.refreshMode(not value) end
        end)
    fullStop:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -166)
    pane.fullStop = fullStop
    local fullDesc = line(panel,
        "Blokuje automatyczne wysylanie i odbior wszystkich kanalow INNOMINATE. Dane lokalne nadal dzialaja, lecz synchronizacja gildii bedzie nieaktualna.",40,199)
    fullDesc:SetHeight(38)
    pane.transferStatus = S.text(panel, "", true)
    pane.transferStatus:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 14, 11)

end
UI.registerTab({
    id = "optimization", label = "Optymalizacja", group = "admin",
    icon = "Interface\\Icons\\INV_Misc_Wrench_01",
    build = buildOptimization,
    refresh = function(pane)
        if pane.pauseHidden then pane.pauseHidden:Sync() end
        if pane.fullStop then pane.fullStop:Sync() end
        if pane.transferStatus then
            pane.transferStatus:SetText(ns.settings.disableAllTransfers and "Transmisja: CALKOWICIE WYLACZONA"
                or (ns.settings.pauseTransfersWhenHidden and "Transmisja: tylko przy otwartym panelu"
                or "Transmisja: normalna"))
        end
    end,
})
