-- INNOMINATE / Rankingi Zakonu v1.10.0 - virtual rows + craft read coverage
-- Original WoW UI using INNOMINATE's Skin and List components.
local _, ns = ...
local R, S, UI = ns.Rankings, ns.Skin, ns.UI
local state = { category = "pvp", pvpMetric = "pvp", mode = { pvp = "all", craft = "contest", gs = "all", legacy = "all", quests = "all" } }
local GOLD, SILVER, BRONZE = "|cfff3cd63", "|cffcbd8df", "|cffcf955b"
local MEDAL = {
    "Interface\\AddOns\\Innominate\\Assets\\RankMedalGold.tga",
    "Interface\\AddOns\\Innominate\\Assets\\RankMedalSilver.tga",
    "Interface\\AddOns\\Innominate\\Assets\\RankMedalBronze.tga",
}
local LABEL = { pvp = "HONOR KILLS", world = "WORLD HONORABLE KILLS", kd = "OPEN WORLD K/D",
    craft = "RZEMIOSLO", gs = "GEARSCORE", legacy = "DZIEDZICTWO ZAKONU", quests = "UKONCZONE QUESTY" }
local UNIT = { pvp = "HK", world = "WHK", kd = "K/D", craft = "PKT", gs = "GS", legacy = "LVL", quests = "questow" }
local function unit(cat, value)
    if cat ~= "quests" then return UNIT[cat] end
    local n = tonumber(value) or 0
    if n == 1 then return "quest" end
    local last, lastTwo = n % 10, n % 100
    if last >= 2 and last <= 4 and not (lastTwo >= 12 and lastTwo <= 14) then return "questy" end
    return "questow"
end
local function gold(text) return GOLD..tostring(text).."|r" end
local function dim(text) return "|cff859b8d"..tostring(text).."|r" end
local function age(at)
    if not at then return "-" end
    local d = math.max(0, (ns.now and ns.now() or time()) - at)
    if d >= 86400 then return math.floor(d/86400).." dni temu" end
    if d >= 3600 then return math.floor(d/3600).." godz. temu" end
    return math.floor(d/60).." min temu"
end
local function nameOf(name, row)
    local n = ns.Store.bare(name)
    if UI.classColoured and row and row.member then
        return UI.classColoured(n, row.member.class)
    end
    return n
end
local function fmt(v)
    return tostring(v or 0)
end
-- Visible only in the crafting ranking. Uses the already-built profile:
-- no roster scan, profession scan, timers or network requests here.
-- A read means a saved profession snapshot exists for that character;
-- it does NOT guarantee that every profession was discovered in that snapshot.
local function craftCoverage(profile)
    if type(profile) ~= "table" or type(profile.characters) ~= "table" then return nil end
    local total = #profile.characters
    if total < 1 then return nil end
    local count = math.min(total, math.max(0, tonumber(profile.scanned) or 0))
    local plain = tostring(count).."/"..tostring(total)
    return plain, (count < total and "|cffffa85a"..plain.."|r" or dim(plain)), count < total
end
local function detailNote()
    if state.category == "pvp" then
        if state.pvpMetric == "world" then return "World Honorable Kills: statystyka 381. Suma maina i odczytanych altow." end
        if state.pvpMetric == "kd" then return "K/D = suma World HK / suma zgonow od przeciwnej frakcji (318). Bez zgonow: INF." end
        if state.mode.pvp == "contest" then return "HK od pierwszego odczytu. Main + potwierdzone alty, wynik moze byc czesciowy." end
        return "Laczne HK maina i potwierdzonych altow. Postacie musza zalogowac sie z addonem."
    elseif state.category == "craft" then
        if state.mode.craft == "contest" then return "Konkurs: tylko profesje craftowe, bez zbieractwa. Main + alty; kolejne po 300/300." end
        return "Suma 6 profesji craftowych maina i altow. Bez zbieractwa i pobocznych."
    elseif state.category == "quests" then
        return "Ukonczone questy: suma maina i potwierdzonych altow. Brak odczytu = wynik czesciowy."
    elseif state.category == "legacy" then
        return "Main + alty potwierdzone przez obie postacie. Brak linkow? /inno rankingi alty; /inno altsrepair na mainie i altach."
    end
    return "INNOMINATE GS: ostatni raport z wlasnego kalkulatora. Nie jest identyczny z GearScore Forever."
end
local function build(pane)
    pane.title = S.heading(pane, "RANKINGI ZAKONU", 16)
    pane.title:SetPoint("TOPLEFT", pane, "TOPLEFT", 1, -1)
    pane.sub = S.text(pane, "KRONIKI CHWALY  *  NAJLEPSI Z NAJLEPSZYCH", true)
    pane.sub:SetPoint("TOPLEFT", pane.title, "BOTTOMLEFT", 1, -4)

    pane.tabs = {}
    local kinds = { {"pvp","PvP"}, {"craft","Rzemioslo"}, {"gs","GearScore"}, {"legacy","Dziedzictwo"}, {"quests","Questy"} }
    for i, info in ipairs(kinds) do
        local btn = S.button(pane, info[2], info[1] == "legacy" and 104 or 96, 23)
        btn:SetPoint("TOPLEFT", pane, "TOPLEFT", (i-1)*102 + (i==5 and 8 or 0), -50)
        btn:SetScript("OnClick", function()
            state.category = info[1]
            UI.refresh()
        end)
        pane.tabs[info[1]] = btn
    end
    pane.pvpModes = {}
    local pvpTabs = { {"pvp", "Honor Kills", 106}, {"world", "World HK", 106} }
    local px = 0
    for _, info in ipairs(pvpTabs) do
        local metric = info[1]
        local btn = S.button(pane, info[2], info[3], 23)
        btn:SetPoint("TOPLEFT", pane, "TOPLEFT", px, -80)
        btn:SetScript("OnClick", function() state.pvpMetric = metric; state.category = "pvp"; UI.refresh() end)
        pane.pvpModes[metric] = btn
        px = px + info[3] + 7
    end
    pane.mode = S.button(pane, "", 158, 23)
    pane.mode:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -104, -50)
    pane.mode:SetScript("OnClick", function()
        if state.category == "pvp" then
            state.mode.pvp = state.mode.pvp == "all" and "contest" or "all"
        elseif state.category == "craft" then
            state.mode.craft = state.mode.craft == "contest" and "total" or "contest"
        end
        UI.refresh()
    end)
    pane.sync = S.button(pane, "Odswiez", 98, 23)
    pane.sync:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -2, -50)
    pane.sync:SetScript("OnClick", function()
        pane.rankForce = (pane.rankForce or 0) + 1
        R.refreshSelf(true)
        local ok, message = R.request()
        ns.print(message, ok and ns.C.ok or ns.C.warn)
        UI.refresh()
    end)

    pane.cards = {}
    local ccol = { {0.96,0.78,0.35},{0.74,0.82,0.85},{0.75,0.48,0.29} }
    for i=1,3 do
        local card = CreateFrame("Frame", nil, pane, "BackdropTemplate")
        S.panel(card, true)
        card:SetHeight(114)
        card:SetBackdropBorderColor(ccol[i][1], ccol[i][2], ccol[i][3], 0.95)
        card.stripe = card:CreateTexture(nil, "ARTWORK")
        card.stripe:SetColorTexture(ccol[i][1], ccol[i][2], ccol[i][3], 0.8)
        card.stripe:SetPoint("TOPLEFT",card,"TOPLEFT",3,-3)
        card.stripe:SetPoint("TOPRIGHT",card,"TOPRIGHT",-3,-3)
        card.stripe:SetHeight(i == 1 and 3 or 2)
        card.medal = card:CreateTexture(nil,"ARTWORK")
        card.medal:SetTexture(MEDAL[i])
        card.medal:SetSize(68,68)
        card.medal:SetPoint("TOP",card,"TOP",0,-6)
        card.who = S.text(card,"",false,"GameFontNormal")
        card.who:SetPoint("TOPLEFT",card,"TOPLEFT",5,-78)
        card.who:SetPoint("TOPRIGHT",card,"TOPRIGHT",-5,-78)
        card.who:SetJustifyH("CENTER")
        card.who:SetWordWrap(false)
        card.value = S.text(card,"",false,"GameFontNormalSmall")
        card.value:SetPoint("TOPLEFT",card,"TOPLEFT",5,-95)
        card.value:SetPoint("TOPRIGHT",card,"TOPRIGHT",-5,-95)
        card.value:SetJustifyH("CENTER")
        pane.cards[i] = card
    end
    local function layout()
        local width = math.max(570, pane:GetWidth())
        -- Fifth tab needs more space; on smaller windows place actions on
        -- the second line, still clear of the two PvP metric buttons.
        local actionY = width < 790 and -80 or -50
        pane.mode:ClearAllPoints()
        pane.mode:SetPoint("TOPRIGHT",pane,"TOPRIGHT",-104,actionY)
        pane.sync:ClearAllPoints()
        pane.sync:SetPoint("TOPRIGHT",pane,"TOPRIGHT",-2,actionY)
        local w = math.floor((width-16)/3)
        for i, card in ipairs(pane.cards) do
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", pane, "TOPLEFT", (i-1)*(w+8), -115)
            card:SetWidth(w)
        end
    end
    layout()
    pane:HookScript("OnSizeChanged", layout)

    -- Personal standing is a separate band under the TOP 3 podium.
    pane.myRank = CreateFrame("Frame", nil, pane, "BackdropTemplate")
    S.panel(pane.myRank, true)
    pane.myRank:SetBackdropColor(0.035, 0.115, 0.077, 0.97)
    pane.myRank:SetBackdropBorderColor(0.75, 0.57, 0.22, 0.90)
    pane.myRank:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -237)
    pane.myRank:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -237)
    pane.myRank:SetHeight(35)
    pane.myRank.label = S.text(pane.myRank, "TWOJA POZYCJA", false, "GameFontNormal")
    pane.myRank.label:SetTextColor(0.96, 0.77, 0.36)
    pane.myRank.label:SetPoint("LEFT", pane.myRank, "LEFT", 14, 0)
    pane.myRank.value = S.text(pane.myRank, "", false, "GameFontNormal")
    pane.myRank.value:SetPoint("LEFT", pane.myRank, "LEFT", 156, 0)
    pane.myRank.value:SetPoint("RIGHT", pane.myRank, "RIGHT", -14, 0)
    pane.myRank.value:SetJustifyH("LEFT")
    pane.myRank.value:SetWordWrap(false)

    pane.summary = S.text(pane,"",true)
    pane.summary:SetPoint("TOPLEFT", pane, "TOPLEFT", 2, -283)
    pane.list = UI.newList(pane)
    -- Virtualized read-only leaderboard: only visible rows get WoW frames.
    pane.list:SetVirtualized(true)
    pane.list.frame:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -301)
    pane.list.frame:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 58)
    pane.list:SetColumns({ {width=44, justify="CENTER"}, {fill=true}, {width=108,justify="RIGHT"}, {width=110,justify="RIGHT"} })
    pane.listCraftColumns = false
    pane.note = S.text(pane,"",true)
    pane.note:SetPoint("BOTTOMLEFT",pane,"BOTTOMLEFT",3,38)
    pane.note:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT",-3,38)
    pane.note:SetWordWrap(false)
    pane.share = S.button(pane,"",172,20)
    pane.share:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT",-3,10)
    pane.share:SetScript("OnClick",function()
        R.setSharing(not R.sharing())
        UI.refresh()
    end)
    pane.foot = S.text(pane,"Wyniki orientacyjne, nagrody zatwierdza Rada.",true)
    pane.foot:SetPoint("BOTTOMLEFT",pane,"BOTTOMLEFT",2,13)
    pane.foot:SetPoint("RIGHT",pane.share,"LEFT",-8,0)
    pane.foot:SetWordWrap(false)
end
local function makeRows(rankings, cat, mode)
    local craftColumns = cat == "craft"
    local rows = {}
    local now = ns.now and ns.now() or time()
    if craftColumns then
        rows[#rows+1] = { header=true, cells={"#", "POSTAC", "WYNIK", "ODCZYT", "AKTUALIZACJA"} }
    else
        rows[#rows+1] = { header=true, cells={"#", "POSTAC", "WYNIK", "AKTUALIZACJA"} }
    end
    for _, e in ipairs(rankings) do
        ns.UIWork.checkpoint()
        local rank = e.place
        local marker = rank <= 3 and ("|T"..MEDAL[rank]..":17:17|t") or tostring(rank).."."
        local color = rank==1 and GOLD or (rank==2 and SILVER or (rank==3 and BRONZE or "|cffeee2cc"))
        local stamp = (cat == "legacy") and "lista gildii" or (e.at and age(e.at) or "-")
        if e.at and (now - e.at > 7*86400) then stamp = "~"..stamp end
        local suffix = ""
        if (cat ~= "gs") and e.profile and #e.profile.characters > 1 then
            suffix = dim(" (+"..(#e.profile.characters-1).." alt)")
        end
        if cat=="quests" and e.profile and e.profile.scanned<#e.profile.characters then suffix=suffix..dim(" [czesciowy]") end
        local readColor
        if craftColumns then
            local _, colorText = craftCoverage(e.profile)
            readColor = colorText
        end
        local cells = { marker, nameOf(e.name,e)..suffix,
            color..R.displayValue(cat,e.value,e.profile).." "..unit(cat,e.value).."|r" }
        if craftColumns then
            cells[#cells+1] = readColor or dim("-")
        end
        cells[#cells+1] = dim(stamp)
        rows[#rows+1] = {
            cells=cells,
            tooltip=function(tip)
                tip:AddLine(ns.Store.bare(e.name),0.98,0.78,0.32)
                tip:AddLine("Miejsce: "..rank.."    Wynik: "..R.displayValue(cat,e.value,e.profile).." "..unit(cat,e.value),0.9,0.85,0.68)
                -- R.detail() explains the craft coverage and any missing
                -- character snapshots; avoid duplicating tooltip lines here.
                if cat=="gs" then
                    if ns.GS and ns.GS.tooltip then ns.GS.tooltip(tip,e.name) end
                else R.detail(tip,e.name,cat,mode) end
            end,
        }
    end
    if #rankings==0 then
        rows[#rows+1] = { cells={"",dim("Brak danych. Czekamy na wyniki od czlonkow Zakonu.")} }
    end
    return rows
end
local function dataKey(cat, mode, force)
    return table.concat({tostring(ns.guildKey()), tostring(ns.me()), cat, tostring(mode),
        tostring(ns.Store.rosterRevision()), tostring(R.dataRevision),
        tostring(ns.Config and ns.Config.performanceRevision and ns.Config.performanceRevision() or 0),
        tostring(ns.GS and ns.GS.dataRevision or 0), tostring(force or 0)}, "|")
end
local function refresh(pane)
    if not pane.tabs then return end
    local cat = state.category == "pvp" and state.pvpMetric or state.category
    local mode = state.mode[cat]
    -- Allocate a dedicated coverage column ONLY when switching to/from
    -- Rzemioslo; do not rebuild table columns on ordinary data refreshes.
    local craftColumns = cat == "craft"
    if pane.listCraftColumns ~= craftColumns then
        pane.listCraftColumns = craftColumns
        if craftColumns then
            pane.list:SetColumns({ {width=44,justify="CENTER"}, {fill=true},
                {width=94,justify="RIGHT"}, {width=86,justify="CENTER"},
                {width=110,justify="RIGHT"} })
        else
            pane.list:SetColumns({ {width=44,justify="CENTER"}, {fill=true},
                {width=108,justify="RIGHT"}, {width=110,justify="RIGHT"} })
        end
    end
    for id, btn in pairs(pane.tabs) do S.setSelected(btn,id==state.category) end
    for id, btn in pairs(pane.pvpModes) do
        btn:SetShown(state.category == "pvp")
        S.setSelected(btn,id==state.pvpMetric)
    end
    if cat == "gs" then
        pane.mode:SetText("Ostatni pomiar")
        pane.mode:SetEnabled(false)
    elseif cat == "legacy" then
        pane.mode:SetText("Poziomy: suma")
        pane.mode:SetEnabled(false)
    elseif cat == "quests" then
        pane.mode:SetText("Questy: suma")
        pane.mode:SetEnabled(false)
    elseif cat == "world" or cat == "kd" then
        pane.mode:SetText(cat == "world" and "World HK: suma" or "K/D: suma")
        pane.mode:SetEnabled(false)
    else
        pane.mode:SetEnabled(true)
        pane.mode:SetText(cat == "pvp" and (mode == "all" and "HK: lacznie" or "HK: od pomiaru")
            or (mode == "contest" and "Craft: konkurs" or "Craft: suma"))
    end
    pane.share:SetText(R.sharing() and "Udostepnianie: TAK" or "Udostepnianie: NIE")
    -- Bounded session cache: one completed view per category/mode.
    -- Never reuse a view across guilds or characters.
    local identity = tostring(ns.guildKey()) .. "|" .. tostring(ns.me())
    if pane.rankIdentity ~= identity then
        pane.rankIdentity, pane.rankViews = identity, {}
        pane.rendered, pane.loadingKey = nil, nil
    end
    local slot = cat .. "|" .. tostring(mode)
    local force = pane.rankForce or 0
    local key = dataKey(cat, mode, force)
    local prepared = pane.rankViews[slot]
    local stale = not prepared or prepared.key ~= key or GetTime() - prepared.at >= 60
    if stale then
        if not prepared then
            if pane.loadingKey ~= slot then
                pane.loadingKey = slot
                pane.list:SetRows({{cells={"",dim("Przygotowywanie rankingu...")}}})
                pane.myRank.value:SetText("")
                pane.summary:SetText(dim("Przygotowywanie rankingu..."))
                for _, card in ipairs(pane.cards) do card.medal:Hide(); card.who:SetText(""); card.value:SetText("") end
                pane.rendered = nil
            end
        end
        if not ns.UIWork.pending("rankings", key) then
            ns.UIWork.start("rankings", key, function()
                return pane.rankIdentity == identity and dataKey(cat, mode, pane.rankForce or 0) == key
                    and (state.category == "pvp" and state.pvpMetric or state.category) == cat and state.mode[cat] == mode
            end, function()
                local rankings = R.standings(cat, mode, ns.UIWork.checkpoint)
                return {key=key,cat=cat,mode=mode,rankings=rankings,rows=makeRows(rankings,cat,mode),at=GetTime()}
            end, function(result)
                pane.rankViews[slot] = result
                UI.refresh()
            end)
        end
    end
    if not prepared then return end
    local status = stale and "  |  " .. dim("Ostatni wynik - aktualizacja...") or ""
    if pane.rendered == prepared then
        if pane.rankStatus ~= status then
            pane.summary:SetText(prepared.summary .. status)
            pane.rankStatus = status
        end
        return
    end
    local rankings = prepared.rankings
    local myself = ns.me and ns.me()
    local ownMember = myself and ns.Store.member(myself)
    local ownName = ownMember and ownMember.name or myself
    local profileOwner = nil
    if ownName and (cat == "craft" or cat == "legacy" or cat == "pvp" or cat == "world" or cat == "kd" or cat == "quests") then
        profileOwner = R.craftOwner(ownName)
    end
    local mine
    for _, entry in ipairs(rankings) do
        if ownName and entry.name == ownName then
            mine = entry
            break
        elseif profileOwner and entry.name == profileOwner then
            mine = entry
            break
        elseif profileOwner and entry.profile and entry.profile.characters then
            for _, char in ipairs(entry.profile.characters) do
                if char == ownName then mine = entry; break end
            end
            if mine then break end
        end
    end
    if mine then
        local tint = mine.place == 1 and GOLD or (mine.place == 2 and SILVER or (mine.place == 3 and BRONZE or "|cffe6d4ac"))
        local suffix = (cat ~= "gs") and " (main + alty)" or ""
        local ownRead = cat == "craft" and craftCoverage(mine.profile)
        pane.myRank.value:SetText(tint.."#"..tostring(mine.place).."|r   "
            ..nameOf(mine.name, mine)..suffix.."    |cffffdc83"..R.displayValue(cat,mine.value,mine.profile).." "..unit(cat,mine.value).."|r"
            ..(ownRead and ("    "..dim("Odczyt ")..ownRead) or ""))
    else
        pane.myRank.value:SetText(dim("Poza rankingiem - brak Twojego wyniku"))
    end
    local summary = tostring(#rankings)..((cat ~= "gs") and " graczy z wynikiem" or " postaci z wynikiem")
    if cat == "legacy" then
        local links = ns.Alts and ns.Alts.linkStats and ns.Alts.linkStats()
        if links then
            summary = summary .. ("  |  potwierdzone alty: %d  |  oczekujace: %d")
                :format(links.confirmedAlts, links.pendingAlts)
        end
    end
    prepared.summary = gold(LABEL[cat]).."    "..dim(summary)
    pane.summary:SetText(prepared.summary .. status)
    pane.rankStatus = status
    local help = detailNote()
    if (cat == "world" or cat == "kd") and #rankings == 0 then
        help = help.."  Brak odczytu? /innominate rankingi statpvp"
    end
    if cat=="quests" and #rankings==0 then help=help.." /innominate rankingi statquests" end
    pane.note:SetText(dim(help))
    for i, card in ipairs(pane.cards) do
        local e = rankings[i]
        card.medal:SetShown(e ~= nil)
        local place = e and e.place or i
        if e and place <= 3 then
            card.medal:SetTexture(MEDAL[place])
            local shades = { {0.96,0.78,0.35}, {0.74,0.82,0.85}, {0.75,0.48,0.29} }
            local c = shades[place]
            card.stripe:SetColorTexture(c[1], c[2], c[3], 0.85)
            card:SetBackdropBorderColor(c[1], c[2], c[3], 0.95)
        else
            local shades = { {0.96,0.78,0.35}, {0.74,0.82,0.85}, {0.75,0.48,0.29} }
            local c = shades[i]
            card.stripe:SetColorTexture(c[1], c[2], c[3], 0.85)
            card:SetBackdropBorderColor(c[1], c[2], c[3], 0.95)
        end
        card.who:SetText(e and nameOf(e.name,e) or dim("Brak uczestnika"))
        local c = place == 1 and GOLD or (place == 2 and SILVER or BRONZE)
        local cardRead = cat == "craft" and e and craftCoverage(e.profile)
        card.value:SetText(e and (c..R.displayValue(cat,e.value,e.profile).." "..unit(cat,e.value).."|r"
            ..(cardRead and ("  "..dim("Odczyt ")..cardRead) or "")) or "")
    end
    pane.list:SetRows(prepared.rows)
    pane.loadingKey = nil
    pane.rendered = prepared
end
UI.registerTab({
    id="rankings", label="Rankingi Zakonu", short="rankingi", group="guild",
    icon="Interface\\AddOns\\Innominate\\Assets\\RankingsTrophy.tga", build=build, refresh=refresh,
})
