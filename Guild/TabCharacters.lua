--[=[---------------------------------------------------------------------
  TabCharacters — this account's characters, their professions, their
  alt links, and the main selector.

  MY CHARACTERS

  This WoW account's characters in this guild (Alts.mine, the local list),
  the main first, then the alts by name, each with:
    - its level, class, rank and when it was last seen (online now, or the
      roster's last-online time), and for an alt whether its link has
      settled or whom it waits for to log in;
    - its professions, with skill and cap, and for one not scanned yet a
      reminder to open its window (the recipes are shared only once it
      was); its cooldowns as Ready or "in 2 days". They come from
      Professions.sheet(name) when that module has it, else straight from
      the shared copy's S items;
  Click a character to select it; Make main (or its right-click menu) asks
  first, then Alts.setMain. Only the roster's characters can be main.

  Everything is read from the shared copy on each refresh; nothing is
  kept. The pane is 606 x 410 at the window's smallest.
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local S = ns.Skin

local T = {}
ns.CharactersTab = T

-- Geometry (the pane is 606 x 410 at the window's smallest).
local STRIP_H      = 30     -- under the list in My Characters: the note and Make main
local MAKE_W       = 164

-- My Characters' columns: a label, the fill, and what sits on the right.
local LABEL_W, RIGHT_W = 90, 300
local MINE_COLUMNS = {
    { width = LABEL_W },
    { fill = true },
    { width = RIGHT_W, justify = "RIGHT" },
}

local SHOW_MAIN, SHOW_FAILED = 10, 60

-- English keys, translated where they are shown (L[MAKE_TIP]).
local MAKE_TIP = ns.Lkey("Your characters' alt links settle again as each one logs in.")
local MAIN_FAILED = ns.Lkey("That character couldn't be made your main.")
local NONE_YET = ns.Lkey("None of this account's characters is known in this guild yet.")
local NOTE_HINT = ns.Lkey("Click a character to select it. Make main is for the alts.")
local NOTE_ASKING = ns.Lkey("Asking the guild for its copy: professions may still change.")

local PROFESSION_NAMES = {
    [171] = "Alchemy", [164] = "Blacksmithing", [333] = "Enchanting", [202] = "Engineering",
    [182] = "Herbalism", [165] = "Leatherworking", [186] = "Mining", [393] = "Skinning",
    [197] = "Tailoring", [185] = "Cooking", [129] = "First Aid", [356] = "Fishing",
    [2937] = "Alchemy", [2938] = "Blacksmithing", [2939] = "Cooking", [2940] = "Enchanting",
    [2941] = "Engineering", [2942] = "First Aid", [2945] = "Leatherworking", [2946] = "Mining",
    [2948] = "Tailoring",
}

-- Client-native profession icon textures. No GuildAtlas code or assets needed.
local PROFESSION_ICONS = {
    [171]="Trade_Alchemy", [164]="Trade_BlackSmithing", [333]="Trade_Engraving",
    [202]="Trade_Engineering", [182]="Trade_Herbalism", [165]="Trade_LeatherWorking",
    [186]="Trade_Mining", [393]="INV_Misc_Pelt_Wolf_01", [197]="Trade_Tailoring",
    [185]="INV_Misc_Food_15", [129]="INV_Misc_Bandage_01", [356]="Trade_Fishing",
    [2937]="Trade_Alchemy", [2938]="Trade_BlackSmithing", [2939]="INV_Misc_Food_15",
    [2940]="Trade_Engraving", [2941]="Trade_Engineering", [2942]="INV_Misc_Bandage_01",
    [2945]="Trade_LeatherWorking", [2946]="Trade_Mining", [2948]="Trade_Tailoring",
}
local function withProfessionIcon(prof)
    local file = PROFESSION_ICONS[tonumber(prof.prof) or 0]
    if not file then
        local name = tostring(prof.name or ""):lower()
        for key, icon in pairs({alchemy="Trade_Alchemy",blacksmithing="Trade_BlackSmithing",
            enchanting="Trade_Engraving",engineering="Trade_Engineering",herbalism="Trade_Herbalism",
            leatherworking="Trade_LeatherWorking",mining="Trade_Mining",skinning="INV_Misc_Pelt_Wolf_01",
            tailoring="Trade_Tailoring",cooking="INV_Misc_Food_15",["first aid"]="INV_Misc_Bandage_01",
            fishing="Trade_Fishing"}) do
            if name == key then file = icon break end
        end
    end
    return file and ("|TInterface\\Icons\\%s:16:16:0:0|t  "):format(file) or ""
end

local selected        -- the GUID of the character selected in My Characters
local status          -- Make main's result: { ok, text, expires }
local roster          -- guid -> { at, seconds }: the roster's last-online times, kept a minute
local LAST_KEEP = 60

local bare = ns.Store.bare

local function fold(s)
    local fn = ns.Store.fold

    return fn and fn(s or "") or (s or ""):lower()
end

local function settings()
    return ns.settings or {}
end

local function addLine(tip, text, colour, wrap)
    colour = colour or S.colour.text
    tip:AddLine(text, colour[1], colour[2], colour[3], wrap)
end

--- A tooltip for a control: its title, then a dim line.
local function explain(frame, title, text)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(title, 1, 1, 1)
        GameTooltip:AddLine(text, S.colour.dim[1], S.colour.dim[2], S.colour.dim[3], true)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

-- ---------------------------------------------------------------------
-- Who may see the guild's, and which view is on
-- ---------------------------------------------------------------------

function T.view() return "mine" end

-- ---------------------------------------------------------------------
-- Reading what a character is
-- ---------------------------------------------------------------------

--- The class as a word: the client's name for it, else the token.
local function className(token)
    if type(token) ~= "string" or token == "" then
        return nil
    end

    local names = _G.LOCALIZED_CLASS_NAMES_MALE
    if type(names) == "table" and type(names[token]) == "string" then
        return names[token]
    end

    return token:sub(1, 1):upper() .. token:sub(2):lower()
end

--- Seconds since the roster says this character was last online (nil:
--- not told). Looked up by GUID in the roster's rows, and kept a minute.
local function rosterSince(guid)
    if type(guid) ~= "string" then
        return nil
    end

    roster = roster or {}
    local kept = roster[guid]
    if kept and GetTime() - kept.at < LAST_KEEP then
        return kept.seconds
    end

    local lastOnline = (C_GuildInfo and C_GuildInfo.GetGuildRosterLastOnline) or GetGuildRosterLastOnline
    if type(lastOnline) ~= "function" or type(GetNumGuildMembers) ~= "function" or type(GetGuildRosterInfo) ~= "function" then
        return nil
    end

    local seconds
    local total = GetNumGuildMembers()
    total = ns.usable(total) and tonumber(total) or 0
    for i = 1, total do
        local _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, g = GetGuildRosterInfo(i)
        if ns.usable(g) and g == guid then
            local ok, years, months, days, hours = pcall(lastOnline, i)
            if ok and ns.usable(years) and ns.usable(months) and ns.usable(days) and ns.usable(hours) then
                seconds = (((tonumber(years) or 0) * 365 + (tonumber(months) or 0) * 30 + (tonumber(days) or 0)) * 24
                    + (tonumber(hours) or 0)) * 3600
            end
            break
        end
    end

    roster[guid] = { at = GetTime(), seconds = seconds }

    return seconds
end

--- "online now", "last seen 3 days ago", or "" when nothing says.
local function seenText(e, m)
    if e.here or (m and m.online) then
        return L["online now"]
    end

    local since = rosterSince(e.guid)
    if since then
        return L["last seen %s"]:format((since < 3600) and L["under an hour ago"] or ns.UI.ago(ns.now() - since))
    end

    return ""
end

--- A profession's name: the shipped catalogue's, else the game's skill
--- line, else its number.
local function professionName(prof)
    local data = ns.RecipeData and ns.RecipeData.professions and ns.RecipeData.professions[prof]
    if data and type(data.name) == "string" and data.name ~= "" then
        return data.name
    end

    return PROFESSION_NAMES[prof] or L["Profession %s"]:format(tostring(prof))
end

--- A cooldown's name: the spell's, else "cooldown".
local function cooldownName(spell)
    local name
    if C_Spell and C_Spell.GetSpellName then
        local ok, r = pcall(C_Spell.GetSpellName, spell)
        name = ok and ns.usable(r) and r or nil
    elseif GetSpellInfo then
        local ok, r = pcall(GetSpellInfo, spell)
        name = ok and ns.usable(r) and r or nil
    end

    return type(name) == "string" and name ~= "" and name or L["cooldown"]
end

--- A cooldown's ready time as the views say it: "Ready" or "in 2 days".
local function readyWord(readyAt)
    if readyAt <= ns.now() then
        return S.hex.ok .. L["Ready"] .. "|r"
    end

    return ns.UI.ago(readyAt)
end

--- Every character's professions, read straight from the shared copy
--- (bare name -> { { prof, name, skill, max, scanned, cooldowns = {
--- { label, readyAt } } } }, A to Z): what Professions.sheet gives, for a
--- client whose Professions module has no such call.
local function directProfessions()
    local out = {}
    ns.Config.each("S", function(_, item, who)
        if not item.removed then
            local list = out[who] or {}
            out[who] = list
            local cds = {}
            for spell, at in pairs(item.cooldowns or {}) do
                cds[#cds + 1] = { label = cooldownName(spell), readyAt = at, spell = spell }
            end
            table.sort(cds, function(a, b)
                if a.readyAt ~= b.readyAt then
                    return a.readyAt < b.readyAt
                end

                return a.spell < b.spell
            end)
            list[#list + 1] = {
                prof = item.prof, name = professionName(item.prof), skill = item.skill, max = item.max,
                scanned = item.scanned == true, cooldowns = cds,
            }
        end
    end)

    for _, list in pairs(out) do
        table.sort(list, function(a, b)
            if a.name ~= b.name then
                return a.name < b.name
            end

            return a.prof < b.prof
        end)
    end

    return out
end

--- A character's professions (see directProfessions for the shape): the
--- Professions module's sheet, else the direct read; {} for none.
local function professionsOf(name, direct)
    local P = ns.Professions
    local list
    if P and type(P.sheet) == "function" then
        local ok, result = pcall(P.sheet, name)
        if ok and type(result) == "table" then list = result end
    end
    if not list then
        direct.map = direct.map or directProfessions()
        list = direct.map[bare(name)] or {}
    end
    -- Reuse existing ranking snapshots, including offline alts, without scanning.
    local R = ns.Rankings
    local rec = R and R.get and R.get(name)
    if not rec or type(rec.skills) ~= "table" then return list end
    local out, seen = {}, {}
    for _, prof in ipairs(list) do
        local copy = {}
        for k,v in pairs(prof) do copy[k] = v end
        local rank = rec.skills[prof.prof]
        if rank and rec.at and (not prof.t or rec.at > prof.t) then
            copy.skill = rank
            if copy.max and copy.max < rank then copy.max = nil end
        end
        seen[prof.prof] = true
        out[#out+1] = copy
    end
    for _, skill in ipairs(R.SKILLS or {}) do
        local id = skill[1]
        if not seen[id] and rec.skills[id] then
            out[#out+1] = {prof=id,name=professionName(id),skill=rec.skills[id],scanned=false,cooldowns={}}
        end
    end
    return out
end

--- "Arcanite Ready, Elemental in 2 days": a profession's cooldowns, soonest first.
local function cooldownText(prof)
    local parts = {}
    for _, c in ipairs(prof.cooldowns or {}) do
        parts[#parts + 1] = L[c.label] .. " " .. readyWord(c.readyAt)
    end

    return table.concat(parts, ", ")
end

-- ---------------------------------------------------------------------
-- My Characters: the rows
-- ---------------------------------------------------------------------

--- What an alt's line says about its link: nothing for the main.
local function linkText(e, hereName)
    if not e.onRoster then
        return L["not on the guild roster"]
    elseif e.waiting then
        if e.waiting == hereName then
            return L["waiting for the guild to answer"]
        end

        return L["waiting for %s to log in"]:format(ns.shortName(e.waiting))
    end

    return ""
end

local function title(e)
    local text = ns.UI.classColoured(e.name, e.class)
    if e.isMain then
        text = text .. S.hex.gold .. "   " .. L["Main"] .. "|r"
    elseif e.linked then
        text = text .. S.hex.ok .. "   " .. L["Alt, linked"] .. "|r"
    else
        text = text .. S.hex.dim .. "   " .. L["Alt"] .. "|r"
    end
    if e.here then
        text = text .. S.hex.dim .. "   " .. L["(you)"] .. "|r"
    end

    return text
end

--- "Level 60 Warrior · Officer · online now".
local function detailText(e, m)
    local parts = {}
    local level = (m and m.level) or e.level
    local class = className((m and m.class) or e.class)
    if level then
        parts[#parts + 1] = class and L["Level %s %s"]:format(tostring(level), class) or L["Level %s"]:format(tostring(level))
    elseif class then
        parts[#parts + 1] = class
    end
    if m and m.rankName then
        parts[#parts + 1] = m.rankName
    end
    local seen = seenText(e, m)
    if seen ~= "" then
        parts[#parts + 1] = seen
    end

    return table.concat(parts, " · ")
end

local function characterTip(e, m, hereName, mainName)
    return function(tip)
        tip:AddLine(ns.UI.classColoured(e.name, e.class) .. (e.here and (S.hex.dim .. " " .. L["(you)"] .. "|r") or ""), 1, 1, 1)
        local what
        local main = mainName and ns.shortName(mainName) or L["your main"]
        if e.isMain then
            what = L["Your main in this guild."]
        elseif e.linked then
            what = L["Linked as an alt of %s."]:format(main)
        else
            what = L["An alt of %s, not linked yet."]:format(main)
        end
        addLine(tip, what, S.colour.text, true)

        local link = linkText(e, hereName)
        if link ~= "" then
            addLine(tip, link:sub(1, 1):upper() .. link:sub(2) .. ".", S.colour.dim, true)
        end

        local detail = detailText(e, m)
        if detail ~= "" then
            addLine(tip, detail, S.colour.dim, true)
        end
        if not e.isMain and e.onRoster then
            addLine(tip, L["Right-click to make it your main."], S.colour.dim)
        end
    end
end

--- Make main, once the player says yes. The result goes on the strip.
local function askMakeMain(e)
    local Alts = ns.Alts
    if not (Alts and Alts.setMain and type(e) == "table" and e.guid) then
        return
    end

    local who = ns.shortName(e.name)
    ns.UI.confirm(L["Make %s your main in this guild?"]:format(who) .. "\n\n" .. L[MAKE_TIP], function()
        local ok, why = Alts.setMain(e.guid)
        status = {
            ok = ok and true or false,
            text = ok and L["%s is your main now."]:format(who) or L[why or MAIN_FAILED],
            expires = GetTime() + (ok and SHOW_MAIN or SHOW_FAILED),
        }
        ns.notify()
        if T.pane then
            T.refresh(T.pane)
        end
    end)
end

local function canMakeMain(e)
    return type(e) == "table" and not e.isMain and e.onRoster and true or false
end

local function canForget(e)
    return type(e) == "table" and not e.here and not e.isMain and not e.onRoster
        and ns.Alts.canForget(e.guid) and true or false
end

local function askForget(e)
    if not canForget(e) then return end
    local who = ns.shortName(e.name)
    ns.UI.confirm("Usunac alta " .. who .. " z lokalnej listy? Nie usuwa postaci w grze ani historii gildii.", function()
        local ok, why = ns.Alts.forgetCharacter(e.guid)
        if ok then selected = nil end
        status = {ok=ok, text=ok and ("Usunieto alta: " .. who) or why,
            expires=GetTime() + (ok and SHOW_MAIN or SHOW_FAILED)}
        if T.pane then T.refresh(T.pane) end
    end)
end

--- The rows of one character.
local function characterRows(e, ctx)
    local rows = {}
    local m = ns.Store.member(e.name)
    local who = bare(e.name)

    local function pick()
        selected = e.guid
        T.refresh(T.pane)
    end

    rows[#rows + 1] = {
        header = true,
        cells = { title(e), nil, (e.here or (m and m.online)) and (S.hex.ok..L["ONLINE"].."|r") or seenText(e,m) },
        selected = selected == e.guid,
        onClick = function(_, button, frame)
            pick()
            if button == "RightButton" then
                if canMakeMain(e) then
                    ns.UI.actionMenu(frame, ns.shortName(e.name), {
                        { label = L["Make main"], tip = L[MAKE_TIP], onClick = function() askMakeMain(e) end },
                    })
                elseif canForget(e) then
                    ns.UI.actionMenu(frame, ns.shortName(e.name), {
                        { label = "Usun alta", onClick = function() askForget(e) end },
                    })
                end
            end
        end,
        tooltip = characterTip(e, m, ctx.hereName, ctx.mainName),
    }

    local level=(e.here and UnitLevel and UnitLevel("player")) or (m and m.level) or e.level
    local rank=m and m.rankName or "-"
    local class=className((m and m.class) or e.class) or "-"
    rows[#rows+1]={cells={S.hex.gold..L["Lvl %s"]:format(tostring(level or "-")).."|r",class,
        L["Rank"].."   "..ns.Distribution.rankText(rank)}}
    local gear=ns.GS.get(e.name)
    local place=ctx.ranks and ctx.ranks.gs[m and m.name or e.name]
    local gearRank=gear and place and (L["GS ranking"].."   "..S.hex.gold.."#"..place.."|r") or
        (gear and (ctx.ranks and L["Outside the ranking"] or L["Loading the ranking..."]) or (e.here and L["Update GS"] or L["Log in on this character"]))
    rows[#rows+1]={cells={"GearScore",gear and (S.hex.gold.."GS "..gear.score.."|r  /  ilvl "..gear.ilvl.."  /  "..(gear.profile and ns.GearProfiles.name(gear.profile) or "-")) or L["No data"],
        gearRank},
        tooltip=function(tip) ns.GS.tooltip(tip,e.name) end}
    local link = linkText(e, ctx.hereName)
    if link ~= "" then
        rows[#rows + 1] = { cells = { S.hex.dim .. L["Link"] .. "|r", S.hex.dim .. link .. "|r" } }
    end

    -- Professions: skill and cap; a reminder, or the cooldowns.
    local profs = professionsOf(e.name, ctx.direct)
    local saved=ns.db and ns.db.localProfessionScans
    local localScans=saved and saved[e.guid]
    if #profs > 0 then
        for i, prof in ipairs(profs) do
            local right
            local localOnly=not prof.scanned and localScans and localScans[prof.prof]
            if localOnly then
                right=L["Recipes saved locally"]
            elseif not prof.scanned and ns.RecipeData and ns.RecipeData.professions[prof.prof] then
                local name=L[prof.name]
                if e.here then
                    ctx.missing[#ctx.missing+1]=name
                    right=S.hex.gold..(ctx.active and L["Open the %s window now"]:format(name) or L["Click Load professions and open %s"]:format(name)).."|r"
                else
                    right=S.hex.dim..L["Log in on this character and open %s once the scan is on."]:format(name).."|r"
                    ctx.other=ctx.other+1
                end
            else
                right = cooldownText(prof)
            end
            rows[#rows + 1] = {
                cells = { i == 1 and L["Professions"] or "", withProfessionIcon(prof) .. L[prof.name] .. "  " .. prof.skill .. " / " .. (prof.max or "?"), right },
                tooltip = function(tip)
                    tip:AddLine(L[prof.name], 1, 1, 1)
                    addLine(tip, prof.max and L["Skill %d of %d."]:format(prof.skill, prof.max) or ("Skill: " .. prof.skill .. " (max: ?)"), S.colour.text)
                    if localOnly then
                        addLine(tip,L["Recipes saved locally."],S.colour.dim)
                    elseif not prof.scanned and ns.RecipeData and ns.RecipeData.professions[prof.prof] then
                        addLine(tip, L["Not scanned yet: open this profession's window on %s and its recipes are shared with the guild."]
                            :format(ns.shortName(e.name)), S.colour.text, true)
                    elseif prof.scanned then
                        addLine(tip, L["Recipes shared with the guild."], S.colour.dim)
                    end
                    local cds = cooldownText(prof)
                    if cds ~= "" then
                        addLine(tip, L["Cooldowns: %s"]:format(cds), S.colour.text, true)
                    end
                end,
            }
        end
    else
        rows[#rows + 1] = { cells = { L["Professions"], S.hex.dim .. L["None shared yet: they come when this character logs in with the addon."] .. "|r" } }
    end



    return rows
end

local columnsKey

--- Columns for the list, set again only when they differ.
local function setColumns(pane, key, columns)
    if columnsKey ~= key then
        columnsKey = key
        pane.list:SetColumns(columns)
    end
end

local function showMessage(pane, text)
    pane.rankBand:Hide()
    pane.list.frame:Hide()
    pane.summary:Hide()
    pane.strip:Hide()
    pane.message:SetText(text)
    pane.message:Show()
end

--- The strip under My Characters: Make main for the selected character,
--- its note beside it.
local function drawStrip(pane, entry, asking)
    local note
    if status and GetTime() >= status.expires then
        status = nil
    end
    if status then
        note = (status.ok and S.hex.ok or ns.C.warn) .. status.text .. "|r"
    elseif entry and entry.isMain then
        note = S.hex.dim .. L["%s is your main."]:format(ns.shortName(entry.name)) .. "|r"
    elseif entry and not entry.onRoster then
        note = S.hex.dim .. L["%s isn't on the guild roster, so it can't be your main."]:format(ns.shortName(entry.name)) .. "|r"
    elseif entry then
        note = S.hex.dim .. L["Make %s your main?"]:format(ns.shortName(entry.name)) .. "|r"
    elseif asking then
        note = S.hex.dim .. L[NOTE_ASKING] .. "|r"
    else
        note = S.hex.dim .. L[NOTE_HINT] .. "|r"
    end

    pane.note:SetText(note)
    pane.makeMain.entry = entry
    pane.makeMain:SetEnabled(canMakeMain(entry))
    pane.forgetAlt.entry = entry
    pane.forgetAlt:SetEnabled(canForget(entry))
    pane.strip:Show()
end

-- Use the guild board's rankings and tie rules. Only prepare these while
-- My Characters is open, in slices, never once per alt.
local boards={{"pvp",ns.Lkey("HK")},{"world",ns.Lkey("World HK")},{"craft",ns.Lkey("Crafting")},{"legacy",ns.Lkey("Legacy")},{"quests",ns.Lkey("Quests")}}
local rankAssets="Interface\\AddOns\\Innominate\\Assets\\"
local rankIcons={"Ability_DualWield","INV_Misc_Map_01","Trade_BlackSmithing","INV_Misc_Book_09","INV_Scroll_03"}
local podium={
    {"Gold",1,.82,.29}, {"Silver",.85,.92,1}, {"Bronze",1,.62,.36},
}
local function buildRanks(pane)
    local band=CreateFrame("Frame",nil,pane)
    pane.rankBand=band
    band:SetPoint("TOPLEFT",pane,"TOPLEFT",0,-76)
    band:SetPoint("TOPRIGHT",pane,"TOPRIGHT",0,-76)
    band:SetHeight(94)
    local trophy=band:CreateTexture(nil,"ARTWORK")
    trophy:SetTexture(rankAssets.."RankingsTrophy.tga")
    trophy:SetSize(22,22)
    trophy:SetPoint("TOPLEFT",band,"TOPLEFT",0,0)
    local title=S.heading(band,L["YOUR PLACES IN THE GUILD"],13)
    title:SetPoint("LEFT",trophy,"RIGHT",6,0)
    local note=S.text(band,L["Main + alts"],true)
    note:SetPoint("RIGHT",band,"TOPRIGHT",-3,-11)
    local line=S.rule(band)
    line:SetPoint("LEFT",title,"RIGHT",10,0)
    line:SetPoint("RIGHT",note,"LEFT",-10,0)
    band.cards={}
    for i,cat in ipairs(boards) do
        local c=CreateFrame("Frame",nil,band,"BackdropTemplate")
        S.panel(c,true)
        c.icon=c:CreateTexture(nil,"ARTWORK")
        c.caption=S.heading(c,L[cat[2]],12)
        c.caption:SetWordWrap(false)
        c.caption:SetTextColor(.88,.89,.80)
        c.value=S.heading(c,"...",26)
        c.value:SetShadowColor(0,0,0,1)
        c.value:SetShadowOffset(1,-2)
        c.value:SetWordWrap(false)
        c:EnableMouse(true)
        c:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            GameTooltip:SetText(L[cat[2]])
            GameTooltip:AddLine(self.tip or L["Loading the ranking..."],1,.84,.47)
            GameTooltip:AddLine(L["Guild rankings  /  Main + alts"],.78,.82,.76)
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave",function() GameTooltip:Hide() end)
        band.cards[i]=c
    end
    local function layout()
        local width=math.max(1,band:GetWidth())
        local gap=6
        local step=(width+gap)/#boards
        local compact=step<158
        for i,c in ipairs(band.cards) do
            local x=math.floor((i-1)*step)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT",band,"TOPLEFT",x,-26)
            c:SetSize(math.max(1,math.floor(i*step)-gap-x),68)
            c.icon:ClearAllPoints()
            c.caption:ClearAllPoints()
            c.value:ClearAllPoints()
            if compact then
                c.caption:SetPoint("TOP",c,"TOP",0,-8)
                c.icon:SetSize(26,26)
                c.icon:SetPoint("RIGHT",c,"CENTER",-16,-10)
                c.value:SetPoint("CENTER",c,"CENTER",16,-10)
            else
                local shift=math.floor((step-150)/2)
                c.icon:SetSize(42,42)
                c.icon:SetPoint("LEFT",c,"LEFT",shift+6,0)
                c.caption:SetPoint("TOP",c,"TOP",23,-9)
                c.value:SetPoint("CENTER",c,"CENTER",23,-10)
            end
        end
    end
    band:SetScript("OnSizeChanged",layout)
    layout()
    band:Hide()
end
local function paintRanks(pane,ranks)
    local band=pane.rankBand
    band:Show()
    for i,cat in ipairs(boards) do
        local c=band.cards[i]
        local n=ranks and ranks[cat[1]]
        local medal=podium[n]
        if medal then
            local r,g,b=medal[2],medal[3],medal[4]
            c.icon:SetTexture(rankAssets.."RankMedal"..medal[1]..".tga")
            c.icon:SetTexCoord(0,1,0,1)
            c:SetBackdropColor(r*.16,g*.14,b*.12,.98)
            c:SetBackdropBorderColor(r,g,b,1)
            c.value:SetTextColor(r,g,b)
        else
            c.icon:SetTexture("Interface\\Icons\\"..rankIcons[i])
            c.icon:SetTexCoord(.07,.93,.07,.93)
            c:SetBackdropColor(.028,.098,.069,.98)
            c:SetBackdropBorderColor(.67,.53,.26,.72)
            if n then c.value:SetTextColor(1,.88,.56) else c.value:SetTextColor(.54,.61,.55) end
        end
        c.icon:SetAlpha(n and 1 or .42)
        c.value:SetText(n and ("#"..n) or (ranks and "-" or "..."))
        c.tip=n and L["Place in the guild: %d"]:format(n) or (ranks and L["No score in this category"] or L["Loading the ranking..."])
    end
end
local function prepareRanks(pane,identity,key)
    local W,R=ns.UIWork,ns.Rankings
    if pane.rankIdentity~=identity then pane.rankIdentity=identity;pane.mineRanks=nil end
    if not W or not R or not ns.UI.isWindowVisible() or ns.UI.currentTab()~="characters" then return end
    if pane.mineRanks and pane.mineRanks.key==key then return end
    -- Combine bursts of roster and guild reports into one refresh.
    if pane.mineRanks and GetTime()-pane.mineRanks.at<10 then
        if not pane.rankTimer then
            pane.rankTimer=true
            C_Timer.After(10-(GetTime()-pane.mineRanks.at)+0.1,function()
                pane.rankTimer=nil
                if ns.UI.isWindowVisible() and ns.UI.currentTab()=="characters" then T.refresh(pane) end
            end)
        end
        return
    end
    if W.pending("characters",identity) then return end
    W.start("characters",identity,function()return pane.rankIdentity==identity end,function()
        local me=ns.me()
        local m=ns.Store.member(me)
        local own=m and m.name or me
        local owner=R.craftOwner(own)
        local data={gs={},key=key}
        for _,cat in ipairs(boards) do
            local id=cat[1]
            local board=R.standings(id,id=="craft" and "total" or "all",W.checkpoint)
            for _,row in ipairs(board) do
                W.checkpoint()
                if row.name==owner or row.name==own then data[id]=row.place;break end
                for _,char in ipairs(row.profile and row.profile.characters or {}) do
                    if char==own then data[id]=row.place;break end
                end
                if data[id] then break end
            end
        end
        for _,row in ipairs(R.standings("gs","all",W.checkpoint)) do
            W.checkpoint()
            data.gs[row.name]=row.place
        end
        return data
    end,function(result)
        result.at=GetTime()
        pane.mineRanks=result
        pane._mineStamp=nil
        T.refresh(pane)
    end)
end
local function drawMine(pane, list)
    list = list or (ns.Alts and ns.Alts.mine and ns.Alts.mine() or {})
    if #list == 0 then
        showMessage(pane, L[NONE_YET])

        return
    end

    local hereName, mainName
    for _, e in ipairs(list) do
        if e.here then
            hereName = e.name
        end
        if e.isMain then
            mainName = e.name
        end
    end

    local ctx = {
        hereName = hereName, mainName = mainName, ranks=pane.mineRanks, direct = {}, missing = {}, other=0, active=pane.scanActive,
    }

    local rows, pick = {}, nil
    paintRanks(pane,ctx.ranks)
    for i, e in ipairs(list) do
        if i > 1 then
            rows[#rows + 1] = { cells = { "" } }
        end
        if e.guid == selected then
            pick = e
        end
        for _, r in ipairs(characterRows(e, ctx)) do
            rows[#rows + 1] = r
        end
    end
    if not pick then
        selected = nil
    end

    setColumns(pane, "mine", MINE_COLUMNS)
    pane.list:SetRows(rows)

    local parts = { ns.Locale.characterCount(#list) }
    if #ctx.missing>0 then
        parts[#parts+1]=(ctx.active and S.hex.gold or ns.C.warn)
            ..(ctx.active and L["Scan on - open the window: "] or L["Recipes not scanned: "])
            ..table.concat(ctx.missing,", ").."|r"
    elseif ctx.active then
        parts[#parts+1]=S.hex.gold..L["Scan on - open a profession window to refresh its recipes."].."|r"
    end
    if ctx.other>0 then parts[#parts+1]=L["To scan on other characters: %d"]:format(ctx.other) end
    pane.summary:SetText(table.concat(parts, "  ·  "))
    pane.summary:Show()

    drawStrip(pane, pick, ns.Config.compared and not ns.Config.compared())
end

--- Place the list under the controls, over the strip in My Characters.
local function placeList(pane, withStrip)
    pane.list.frame:ClearAllPoints()
    pane.list.frame:SetPoint("TOPLEFT", pane.rankBand, "BOTTOMLEFT", 0, -7)
    pane.list.frame:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, withStrip and STRIP_H or 0)
end

function T.refresh(pane)
    pane = pane or T.pane
    if not pane or not pane.list then return end
    local me = ns.me()
    if not ns.myGuild() then
        showMessage(pane, L["You're not in a guild."])
        return
    end
    if not (me and ns.Store.member(me)) then
        showMessage(pane, L["Reading the guild roster…"])
        return
    end
    -- Low-priority window updates need not recreate profession rows every
    -- five seconds. Data changes invalidate this stamp immediately; even
    -- unchanged data is painted at most once per 30 seconds while visible.
    local gk = ns.guildKey and ns.guildKey() or ""
    local rev = ns.Store.rosterRevision and ns.Store.rosterRevision() or 0
    local cfg = ns.Config and ns.Config.performanceRevision and ns.Config.performanceRevision() or 0
    local main = ns.mainGUID and ns.mainGUID() or ""
    local transfer = not ns.NetworkControl or ns.NetworkControl.canTransfer()
    local stamp = tostring(gk) .. ":" .. tostring(rev) .. ":" .. tostring(cfg)
        .. ":" .. tostring(main) .. ":" .. tostring(transfer)
    stamp = stamp .. ":" .. tostring(ns.GS.dataRevision) .. ":" .. tostring(ns.Rankings and ns.Rankings.dataRevision or 0)
    prepareRanks(pane,tostring(gk)..":"..tostring(me)..":"..tostring(main),stamp)
    if ns.Professions and ns.Professions.scanStatus then
        local revision,left=ns.Professions.scanStatus()
        pane.scanActive=left>0
        stamp=stamp..":"..revision..":"..tostring(pane.scanActive)
    end
    local now = GetTime()
    if pane._mineStamp == stamp and pane._selectedGUID==selected and now - (pane._minePainted or 0) < 30 then return end
    pane._selectedGUID=selected
    pane._mineStamp, pane._minePainted = stamp, now
    pane.message:Hide()
    pane.list.frame:Show()
    placeList(pane, true)
    local mine = ns.Alts and ns.Alts.mine and ns.Alts.mine() or {}
    drawMine(pane, mine)
    if pane.linkStatus then
        local awaiting, verified = 0, 0
        for _, e in ipairs(mine) do
            if e.onRoster and e.linked then verified = verified + 1 end
            if e.onRoster and not e.linked then awaiting = awaiting + 1 end
        end
        local transfer = ns.NetworkControl and not ns.NetworkControl.canTransfer()
        pane.linkStatus:SetText(transfer
            and "|cffffa85aSynchronizacja jest wstrzymana w Optymalizacji. Inni gracze nie odbiora powiazan.|r"
            or ("Powiazania gildyjne: %d potwierdzonych, %d oczekuje na logowanie lub synchronizacje."):format(verified, awaiting))
    end
end

local function build(pane)
    T.pane = pane
    pane.title = S.heading(pane, "MOJE POSTACIE", 16)
    pane.title:SetPoint("TOPLEFT", pane, "TOPLEFT", 62, -2)
    pane.portrait = pane:CreateTexture(nil, "ARTWORK")
    pane.portrait:SetSize(52, 52)
    pane.portrait:SetPoint("TOPLEFT", pane, "TOPLEFT", 2, -2)
    pane:HookScript("OnShow", function()
        if SetPortraitTexture then SetPortraitTexture(pane.portrait, "player") end
    end)
    if SetPortraitTexture then SetPortraitTexture(pane.portrait, "player") end
    pane.loadProfessions = S.button(pane, L["Refresh my professions"], 180, 25)
    pane.loadProfessions:SetPoint("TOPLEFT", pane, "TOPLEFT", 255, 0)
    pane.loadProfessions:SetFrameLevel(pane:GetFrameLevel() + 10)
    pane.loadProfessions:Show()
    pane.loadProfessions:SetScript("OnClick", function()
        if ns.Professions and ns.Professions.refreshMine and ns.Professions.refreshMine() then
            pane._mineStamp = nil
            T.refresh(pane)
        end
    end)
    pane.updateGS=S.button(pane,L["Update GS"],148,25)
    pane.updateGS:SetPoint("LEFT",pane.loadProfessions,"RIGHT",10,0)
    pane.updateGS:SetFrameLevel(pane:GetFrameLevel()+10)
    pane.updateGS:SetScript("OnClick",function()
        local ok,msg=ns.GS.manual(true)
        ns.print(msg,ok and ns.C.ok or ns.C.warn)
        pane._mineStamp=nil
        T.refresh(pane)
    end)
    pane.summary = S.text(pane, "", true)
    pane.summary:SetPoint("TOPLEFT", pane, "TOPLEFT", 62, -32)
    pane.summary:SetPoint("RIGHT", pane, "RIGHT", -4, 0)
    pane.summary:SetWordWrap(false)
    pane.linkStatus = S.text(pane, "", true)
    pane.linkStatus:SetPoint("TOPLEFT", pane, "TOPLEFT", 62, -52)
    pane.linkStatus:SetPoint("RIGHT", pane, "RIGHT", -4, 0)
    pane.linkStatus:SetWordWrap(false)
    buildRanks(pane)
    pane.list = ns.UI.newList(pane)
    columnsKey = nil
    pane.list.frame:SetPoint("TOPLEFT", pane.rankBand, "BOTTOMLEFT", 0, -7)
    pane.list.frame:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 32)
    pane.list:SetColumns(MINE_COLUMNS)
    columnsKey = "mine"
    pane.strip = CreateFrame("Frame", nil, pane)
    pane.strip:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 0, 0)
    pane.strip:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    pane.strip:SetHeight(STRIP_H)
    local bg = pane.strip:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.013, 0.070, 0.051, 0.99)
    pane.makeMain = S.button(pane.strip, L["Make main"], MAKE_W, 22)
    pane.makeMain:SetPoint("RIGHT", pane.strip, "RIGHT", 0, 0)
    pane.makeMain:SetScript("OnClick", function(self) askMakeMain(self.entry) end)
    explain(pane.makeMain, L["Make main"], L[MAKE_TIP])
    pane.forgetAlt = S.button(pane.strip, "Usun alta", 116, 22, "danger")
    pane.forgetAlt:SetPoint("RIGHT", pane.makeMain, "LEFT", -6, 0)
    pane.forgetAlt:SetScript("OnClick", function(self) askForget(self.entry) end)
    explain(pane.forgetAlt, "Usun alta", "Tylko wlasny alt spoza aktualnej listy gildii. Bez skanowania i usuwania historii.")
    pane.note = S.text(pane.strip, "", true)
    pane.note:SetPoint("LEFT", pane.strip, "LEFT", 2, 0)
    pane.note:SetPoint("RIGHT", pane.forgetAlt, "LEFT", -8, 0)
    pane.note:SetWordWrap(false)
    pane.message = S.text(pane, "", true, "GameFontHighlight")
    pane.message:SetPoint("LEFT", pane, "LEFT", 30, 20)
    pane.message:SetPoint("RIGHT", pane, "RIGHT", -30, 20)
    pane.message:SetJustifyH("CENTER")
    pane.message:Hide()
end

ns.UI.registerTab({
    id      = "characters",
    label   = ns.Lkey("My Characters"),
    short   = "Characters",
    group   = "guild",
    icon    = "Interface\\Icons\\INV_Misc_Book_09",
    order   = 4,
    build   = build,
    refresh = T.refresh,
})

-- Explicit diagnostics; no automatic polling or guild-wide mutations.
ns.UI.command("altsdiag", function()
    local D = ns.Alts and ns.Alts.diagnostics and ns.Alts.diagnostics()
    if not D then return end
    ns.print(("Alty: %d / %d lokalnie potwierdzonych; %d linkow L i %d mainow w kopii gildii; %d postaci w rosterze.")
        :format(D.localConfirmed, D.localCount, D.guildClaims, D.guildMains, D.members))
    ns.print(("Ranking: %d potwierdzonych altow innych graczy, %d niekompletnych powiazan.")
        :format(D.verifiedGuildAlts or 0, D.pendingGuildAlts or 0))
    ns.print(("Synchronizacja: %s; przesyl: %s.")
        :format(D.ready and "porownana" or "jeszcze trwa", D.transferable and "wlaczony" or "WSTRZYMANY"))
    for _, e in ipairs(D.characters) do
        local wait = e.waiting and (" -> czeka na " .. ns.shortName(e.waiting)) or ""
        ns.print("  " .. ns.shortName(e.name) .. ": "
            .. (e.isMain and "MAIN" or "ALT") .. ", "
            .. (e.linked and "powiazana" or "NIEPOTWIERDZONA") .. wait)
    end
end)
ns.UI.command("altsrepair", function()
    local ok, why = ns.Alts.repair()
    ns.print(why, ok and ns.C.ok or ns.C.warn)
end)
