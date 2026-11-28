--[=[---------------------------------------------------------------------
  Professions — every character's professions (design/2.0.1.md §4):
  scanning the tradeskill window, cooldowns, the guild recipe directory,
  and craft requests with their claims.
  ForeverGuild 2.0.1.

  THE DATA

  Config's shared copy (FOR THE 2.0.1 MODULES in Config.lua's header):
  professions (S, each character's own: skill, the recipes known as bits
  over DataRecipes.lua's catalogue plus ids outside it, cooldowns' ready
  times), craft requests (O, the requester's) and claims (I, the
  crafter's). Keys from Config.professionKey, requestId, requestKey and
  craftClaimKey; fresh request ids from Config.newRequest; bitsets
  through Config.bits, bitSet and bitList.

  THE IDS

  A profession is its skill line id (171 Alchemy, 164 Blacksmithing, 333
  Enchanting, 202 Engineering, 165 Leatherworking, 186 Mining, 197
  Tailoring, 185 Cooking, 129 First Aid; 182 Herbalism, 393 Skinning,
  and 356 Fishing, which have no craft recipes). Forever has a skill line of its own for each
  tier (2937 for Alchemy); RecipeData.children maps it to its parent, so
  both are the same profession. A recipe is its recipe spell id, the
  number C_TradeSkillUI.GetAllRecipeIDs gives (design/2.0.1-research/
  recipes.md); its bit in the shared set is its place in the profession's
  catalogue (RecipeData.professions[prof].recipes), counted from 1.

  MANUAL SNAPSHOTS (INNOMINATE Lite 1.9.34)

  A character publishes its own sheet, nobody else's, only after explicit
  action (Professions.refreshMine / button or /inno profrefresh). Pressing
  refresh activates a temporary 4-minute capture window. Each profession
  opened in that period is read once in small batches; its saved sheet
  remains searchable when the crafter is offline. Linked/guild/NPC windows
  are never scanned as the player's own. Login, skill changes and opening
  profession windows WITHOUT opting in do NOT rescan or republish data.

  Recipes live in Config's per-guild SavedVariables cache, and a successful
  scan modifies only the changed profession entries. A new client can still
  receive already published snapshots from online guild peers, with the
  existing low-priority Config sync; online status comes from Store roster.

  Nothing is sent that the guild's copy holds already (a cooldown is only
  sent when it has moved by more than 90 seconds; one that is ready is
  not sent at all: no entry is "Ready").

  COOLDOWNS

  C_TradeSkillUI.GetRecipeCooldown(recipe) while there is no window to
  ask is untested on Forever; the spell cooldown (C_Spell.GetSpellCooldown,
  or the old global) is the fallback. A cooldown on the crafted item
  (Salt Shaker, Snowmaster 9000) is read from the item when it is in the
  bags. Every transmute shares one cooldown: one ready time per group
  (RecipeData.groups), keyed by the group's first spell. All of it under
  pcall, and through ns.usable (a restricted state hands out secret
  values).

  FOR THE TABS

    Professions.sheet(name)        a character's professions
    Professions.mine()             ...ours
    Professions.unscanned(name)    the names of its professions not
                                   scanned yet
    Professions.directory(opts)    recipes someone can craft
    Professions.crafters(spell)    the players who can, online first, alts
                                   folded into their player
    Professions.search(text, prof) the whole catalogue, for a request
    Professions.requests()         craft requests with their claims
    Professions.post, setState, claim, withdraw
                                   our own changes of them
    Professions.cooldownText(t)    "Ready" or "in 2 days"

  Wording and numbers the tab and the tests share are in
  Professions.TEXT.
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local Config, Store, Alts = ns.Config, ns.Store, ns.Alts
local RecipeData = ns.RecipeData

local Professions = {}
ns.Professions = Professions

local DAY = 24 * 60 * 60

local SCAN_DELAY    = 0.65      -- settle the manually opened skill window
local RETRY_DELAY   = 10
local RETRY_TRIES   = 30
local SLACK         = 90        -- a cooldown read this close to the one shared is the same
local MANUAL_WINDOW = 240       -- 4 minutes to open each desired profession
local SCAN_BATCH    = 5        -- bound synchronous GetRecipeInfo calls per frame
local SCAN_STEP     = 0.025     -- resume on a later frame, not a giant batch
local MAX_REAGENT_READS = 400   -- missing schematic data only, after explicit scan
local REAGENT_STEP  = 3        -- throttle reagent data reads further
local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"

-- English keys (ns.Lkey): the calls below return them as they are, and
-- whoever shows one translates it there (L[why]).
local TEXT = {
    NO_GUILD    = ns.Lkey("You're not in a guild."),
    ASKING      = ns.Lkey("Still asking the guild what it holds. Try again in a moment."),
    NO_NAME     = ns.Lkey("Your character's name isn't known yet. Try again in a moment."),
    NO_REQUEST  = ns.Lkey("That request isn't there any more."),
    NOT_OPEN    = ns.Lkey("That request isn't open."),
    NOT_LEARNED = ns.Lkey("That recipe isn't on your sheet. Press Refresh my professions, then open the profession window."),
    OWN_CHAR    = ns.Lkey("That's your own request."),
    CLAIMED     = ns.Lkey("You've already said you'll make that."),
    NO_CLAIM    = ns.Lkey("You haven't said you'll make that."),
    NEEDS_ONE   = ns.Lkey("Pick a recipe or an item."),
    BAD_QTY     = ns.Lkey("How many: a whole number, 1 to 200."),
    BAD_TIP     = ns.Lkey("The tip is a whole number of gold, 0 to 999999."),
    READY       = ns.Lkey("Ready"),
}
Professions.TEXT = TEXT

-- The professions' names (DataRecipes.lua's, which stay English: they are
-- matched against the game's own) as keys, so a view can show
-- L[Professions.name(prof)].
Professions.NAME_KEYS = {
    ns.Lkey("Alchemy"), ns.Lkey("Blacksmithing"), ns.Lkey("Enchanting"), ns.Lkey("Engineering"),
    ns.Lkey("Herbalism"), ns.Lkey("Leatherworking"), ns.Lkey("Mining"), ns.Lkey("Skinning"),
    ns.Lkey("Tailoring"), ns.Lkey("Cooking"), ns.Lkey("First Aid"), ns.Lkey("Fishing"),
}

-- ---------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------

local function bare(name)
    return Store.bare(name)
end

local function noop() end

--- fn(...) under pcall: its first four results, or nothing at all when it
--- errors or is not there (an API Forever's client may not have).
local function call(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end

    local ok, a, b, c, d = pcall(fn, ...)
    if not ok then
        return nil
    end

    return a, b, c, d
end

local function pack(...)
    return { n = select("#", ...), ... }
end

--- A number a game call gave, if it is a usable one.
local function number(value)
    if type(value) == "number" and ns.usable(value) and value == value then
        return value
    end

    return nil
end

local function text(value)
    if type(value) == "string" and ns.usable(value) then
        return value
    end

    return nil
end

local function clock()
    return ns.now()
end

local function profName(prof)
    local data = RecipeData.professions[prof]

    return (data and data.name) or RecipeData.gathering[prof]
end

local function hasProfession(prof)
    return RecipeData.professions[prof] ~= nil or RecipeData.gathering[prof] ~= nil
end

--- A skill line id as the game reports it (a Forever tier's own, or the
--- classic one) -> the profession it is, or nil for one we don't share
--- (e.g. Archaeology). Fishing (356) is supported as a skill-only entry.
local function profOf(id)
    id = number(id)
    if not id then
        return nil
    end

    id = RecipeData.children[id] or id
    if hasProfession(id) then
        return id
    end

    return nil
end

local NAME_TO_PROF
local function profByName(name)
    name = text(name)
    if not name then
        return nil
    end

    if not NAME_TO_PROF then
        NAME_TO_PROF = { Smelting = 186 }
        for id, data in pairs(RecipeData.professions) do
            NAME_TO_PROF[data.name] = id
        end
        for id, nm in pairs(RecipeData.gathering) do
            NAME_TO_PROF[nm] = id
        end
    end

    return NAME_TO_PROF[name]
end

-- ---------------------------------------------------------------------
-- The catalogue
-- ---------------------------------------------------------------------

-- spell -> { prof, bit }; item id -> { spell, ... }; lowercase names
local lookup, byItem, lowered

local function buildLookup()
    lookup, byItem, lowered = {}, {}, {}
    for _, prof in ipairs(RecipeData.order) do
        local data = RecipeData.professions[prof]
        if data then
            local low = {}
            lowered[prof] = low
            for bit, spell in ipairs(data.recipes) do
                if not lookup[spell] then
                    lookup[spell] = { prof = prof, bit = bit }
                end
                low[bit] = (data.names[bit] or ""):lower()
                local item = data.items[bit]
                if item and item > 0 then
                    byItem[item] = byItem[item] or {}
                    byItem[item][#byItem[item] + 1] = spell
                end
            end
        end
    end
end

--- The catalogue's entry for a recipe: { spell, prof, bit, name, item,
--- cooldown (seconds, or nil), group (the key its cooldown is shared
--- under) }, or nil for a recipe outside it.
function Professions.recipe(spell)
    if not lookup then
        buildLookup()
    end

    local at = lookup[spell]
    if not at then
        return nil
    end

    local data = RecipeData.professions[at.prof]
    local item = data.items[at.bit]

    return {
        spell = spell, prof = at.prof, bit = at.bit, name = data.names[at.bit], item = item > 0 and item or nil,
        cooldown = data.cooldowns[spell], group = RecipeData.groups[spell] or spell,
    }
end

--- The recipes whose product is this item (spell ids), if the catalogue
--- has any.
function Professions.recipesFor(item)
    if not lookup then
        buildLookup()
    end

    return byItem[item] or {}
end

--- The key a recipe's cooldown is shared under (the group's, or its own).
function Professions.cooldownKey(spell)
    return RecipeData.groups[spell] or spell
end

local sharing

--- Does this recipe's cooldown belong to a group (every transmute)?
function Professions.sharesCooldown(spell)
    if not sharing then
        sharing = {}
        for member, key in pairs(RecipeData.groups) do
            sharing[member] = true
            sharing[key] = true
        end
    end

    return sharing[spell] == true
end

local GROUP_LABEL = { [17187] = ns.Lkey("Transmutes") }

--- A cooldown key in words: "Transmutes", "Mooncloth" (an English key or a
--- recipe's name: shown as L[label]).
function Professions.cooldownLabel(key)
    local r = Professions.recipe(key)

    return GROUP_LABEL[key] or (r and r.name) or L["Recipe %s"]:format(tostring(key))
end

--- Professions with recipes, in the directory's order: { { prof, name } }.
function Professions.list()
    local out = {}
    for _, prof in ipairs(RecipeData.order) do
        out[#out + 1] = { prof = prof, name = profName(prof) }
    end

    return out
end

Professions.name = profName

-- ---------------------------------------------------------------------
-- Item names, reagents
-- ---------------------------------------------------------------------

local requested = {}   -- ids asked for this session: asked once
local pending   = {}   -- ...whose answer hasn't come yet (Professions.arrived)
local names     = {}   -- id -> name, every name the client has given (1.4.0)

--- An item's name if the client has it; the first miss asks for it (the
--- name comes later: GET_ITEM_INFO_RECEIVED). A name found is kept for
--- the session (item names never change in one), so a search over the
--- whole catalogue asks the client once per item, not once per keystroke.
--- A miss is never kept: the name is looked up again until it comes.
function Professions.itemName(id)
    id = number(id)
    if not id then
        return nil
    end

    local known = names[id]
    if known then
        return known
    end

    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name = text(call(get, id))
    if name then
        names[id] = name
        pending[id] = nil

        return name
    end

    if not requested[id] and C_Item and C_Item.RequestLoadItemDataByID then
        requested[id] = true
        pending[id] = true
        call(C_Item.RequestLoadItemDataByID, id)
    end

    return nil
end

--- An item the client has just loaded (GET_ITEM_INFO_RECEIVED): true
--- when it is one itemName asked for and was still waiting on, which is
--- then no longer waited on; false for any other (a tooltip, the bags,
--- loot, another addon), which changes nothing this module shows.
function Professions.arrived(id)
    id = number(id)
    if id and pending[id] then
        pending[id] = nil

        return true
    end

    return false
end

--- Whether itemName can ask the client for an item at all; without
--- that, no arrival can be told from another (Professions.arrived).
function Professions.asks()
    return C_Item ~= nil and C_Item.RequestLoadItemDataByID ~= nil
end

local function reagentsDb()
    local db = ns.db
    if type(db) ~= "table" then
        return nil
    end
    if type(db.reagents) ~= "table" then
        db.reagents = {}
    end

    return db.reagents
end

local function reagentsText(list)
    local parts = {}
    for _, r in ipairs(list) do
        parts[#parts + 1] = ("%d:%d"):format(r.item, r.qty)
    end

    return table.concat(parts, "~")
end

local function reagentsFrom(str)
    local out = {}
    if type(str) ~= "string" then
        return out
    end

    for item, qty in str:gmatch("(%d+):(%d+)~?") do
        out[#out + 1] = { item = tonumber(item), qty = tonumber(qty) }
    end

    return out
end

--- A recipe's reagents from the tradeskill API: { { item, qty } }, or nil
--- when the client won't say (no window, no data).
local function readSchematic(spell)
    local T = C_TradeSkillUI
    if not T or type(T.GetRecipeSchematic) ~= "function" then
        return nil
    end

    local s = call(T.GetRecipeSchematic, spell, false)
    if type(s) ~= "table" or not ns.usable(s) or type(s.reagentSlotSchematics) ~= "table" then
        return nil
    end

    local out = {}
    for _, slot in ipairs(s.reagentSlotSchematics) do
        local first = type(slot.reagents) == "table" and slot.reagents[1]
        local item = first and number(first.itemID)
        local qty = number(slot.quantityRequired)
        if item and qty and qty >= 1 then
            out[#out + 1] = { item = item, qty = qty }
        end
    end

    return #out > 0 and out or nil
end

--- A recipe's reagents, { { item, qty, name }, ... } (name when the
--- client knows the item): from the window if it will say, else what an
--- earlier scan on this computer kept; empty when neither knows.
function Professions.reagents(spell)
    local list = readSchematic(spell)
    local db = reagentsDb()
    if list and db then
        db[spell] = reagentsText(list)
    elseif db then
        list = reagentsFrom(db[spell])
    end
    list = list or {}

    local out = {}
    for i, r in ipairs(list) do
        out[i] = { item = r.item, qty = r.qty, name = Professions.itemName(r.item) }
    end

    return out
end

-- ---------------------------------------------------------------------
-- Reading the game: professions, the window, cooldowns
-- ---------------------------------------------------------------------

--- This character's professions from the game: { { prof, name, skill,
--- max } } in the directory's order, or nil when the client has no
--- GetProfessions. Fishing (356) is included; Archaeology is left out.
-- Metadata only. No recipe enumeration, item cache or cooldown polling.
local function firstNumber(...)
    for i=1,select("#", ...) do
        local n = number((select(i, ...)))
        if n and n > 0 then return n end
    end
end
local function skillCap(info)
    if type(info) ~= "table" or not ns.usable(info) then return nil end
    return firstNumber(info.maxRank, info.maxSkillLevel, info.maxSkill, info.maxValue,
        info.maxSkillRank, info.skillCap, info.maxSkillLineRank, info.maxLevel, info.maxRankValue)
end
local function extraCap(id, rank)
    local T = C_TradeSkillUI
    local info = T and call(T.GetProfessionInfoBySkillLineID, id)
    local cap = skillCap(info)
    if cap and cap >= rank and cap <= 1000 then return cap end
end
local function windowBase()
    local T = C_TradeSkillUI
    if not T then return nil end
    local base = call(T.GetBaseProfessionInfo)
    local child = call(T.GetChildProfessionInfo)
    local function resolve(v)
        if type(v) ~= "table" or not ns.usable(v) then return nil end
        return profOf(v.professionID) or profOf(v.parentProfessionID) or profOf(v.skillLineID)
            or profOf(v.skillLine) or profByName(v.professionName or v.name)
    end
    local prof = resolve(base) or resolve(child)
    local name, rank, cap = call(GetTradeSkillLine)
    if not name then name, rank, cap = call(T.GetTradeSkillLine) end
    prof = prof or profByName(name)
    if not prof then return nil end
    local function level(v)
        if type(v) == "table" and ns.usable(v) then return firstNumber(v.skillLevel, v.rank, v.skillRank, v.skillLineRank) end
    end
    return {professionID=prof, skillLevel=level(base) or level(child) or number(rank),
        maxSkillLevel=skillCap(base) or skillCap(child) or number(cap)}
end
local function classicMetadata()
    local out = {}
    if not (C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID) then return nil end
    for _, id in ipairs({171,164,333,202,165,197,185,129,186,182,393,356}) do
        local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, id)
        if ok and type(info) == "table" and not info.isHeader then
            local rank = number(info.rank)
            local cap = skillCap(info) or (rank and extraCap(id, rank))
            if rank and rank > 0 and rank <= 1000 then
                out[#out+1] = {prof=id, name=profName(id), skill=rank,
                    max=cap and cap >= rank and cap <= 1000 and cap or nil}
            end
        end
    end
    if type(GetNumSkillLines)=="function" and type(GetSkillLineInfo)=="function" then
        local n = math.min(number(call(GetNumSkillLines)) or 0, 200)
        local byID = {}
        for _, v in ipairs(out) do byID[v.prof]=v end
        for i=1,n do
            local ok,name,header,_,rank,_,_,cap = pcall(GetSkillLineInfo,i)
            local id = ok and not header and profByName(name)
            rank,cap = number(rank),number(cap)
            if id and rank and rank>0 and cap and cap>=rank and cap<=1000 then
                if byID[id] then byID[id].max=byID[id].max or cap
                else out[#out+1]={prof=id,name=profName(id),skill=rank,max=cap} end
            end
        end
    end
    return #out > 0 and out or nil
end

local localMetadata, localMetadataAt
function Professions.readProfessions()
    if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then
        return classicMetadata()
    end

    -- (Every result, holes and all: call() keeps four.)
    local got = pack(pcall(GetProfessions))
    local out, seen = {}, {}
    for i = 2, got.n do
        local index = number(got[i])
        if index then
            -- (pcall itself: call() keeps four results, and the skill line is the seventh.)
            local ok, name, _, rank, max, _, _, skillLine = pcall(GetProfessionInfo, index)
            if not ok then
                name, skillLine = nil, nil
            end
            local prof = profOf(skillLine) or profByName(name)
            if prof and not seen[prof] then
                seen[prof] = true
                rank, max = number(rank) or 0, number(max)
                out[#out + 1] = { prof = prof, name = profName(prof), skill = rank, max = max and max >= rank and max or nil }
            end
        end
    end

    if #out == 0 then return classicMetadata() end
    out.completeNative = true
    local place = {}
    for i, prof in ipairs(RecipeData.order) do
        place[prof] = i
    end
    table.sort(out, function(a, b)
        local pa, pb = place[a.prof] or 99, place[b.prof] or 99
        if pa ~= pb then
            return pa < pb
        end

        return a.prof < b.prof
    end)

    return out
end

--- The recipes the open tradeskill window shows as learned: { prof, skill,
--- max, learned = { [spell] = true } }, or nil and why ("none": no
--- window, "linked": someone else's list, "unknown": a profession we
--- don't share, "waiting": the window has not loaded its recipes yet).
function Professions.readWindow()
    local T = C_TradeSkillUI
    if not T or type(T.GetAllRecipeIDs) ~= "function" or type(T.GetRecipeInfo) ~= "function" then
        return nil, "none"
    end

    if call(T.IsTradeSkillLinked) == true or call(T.IsTradeSkillGuild) == true or call(T.IsNPCCrafting) == true then
        return nil, "linked"
    end

    local base = windowBase()
    if type(base) ~= "table" or not ns.usable(base) then
        return nil, "none"
    end

    local prof = profOf(base.professionID) or profOf(base.parentProfessionID) or profByName(base.professionName)
    if not prof then
        -- No profession shown at all (the client answers with zeros) is no window.
        if (number(base.professionID) or 0) == 0 and (text(base.professionName) or "") == "" then
            return nil, "none"
        end

        return nil, "unknown"
    end

    local all = call(T.GetAllRecipeIDs)
    if type(all) ~= "table" or #all == 0 then
        return nil, "waiting"
    end

    local learned, seen, count = {}, 0, 0
    for _, id in ipairs(all) do
        local spell = number(id)
        local info = spell and call(T.GetRecipeInfo, spell)
        if type(info) == "table" and ns.usable(info) then
            seen = seen + 1
            if info.learned == true or info.isLearned == true then
                learned[number(info.recipeID) or spell] = true
                count = count + 1
            end
        end
    end
    if seen == 0 then
        return nil, "waiting"
    end

    local skill, max = number(base.skillLevel), number(base.maxSkillLevel)

    return { prof = prof, skill = skill, max = max, learned = learned, count = count, all = all }
end

--- The old craft window (Enchanting, on a client that still has one).
function Professions.readCraft()
    if type(GetNumCrafts) ~= "function" or type(GetCraftItemLink) ~= "function" then
        return nil, "none"
    end

    local name, rank, max = call(GetCraftDisplaySkillLine)
    local prof = profByName(name) or 333
    local n = number(call(GetNumCrafts)) or 0
    if n == 0 then
        return nil, "waiting"
    end

    local learned, count = {}, 0
    for i = 1, n do
        local link = text(call(GetCraftItemLink, i))
        local id = link and tonumber(link:match("enchant:(%d+)"))
        if id then
            learned[id] = true
            count = count + 1
        end
    end

    return { prof = prof, skill = number(rank), max = number(max), learned = learned, count = count }
end

--- Seconds left on a recipe's cooldown (0: ready), or nil when nothing
--- can say. The tradeskill API first, then the spell's own cooldown.
local function recipeLeft(spell)
    local T = C_TradeSkillUI
    if T and type(T.GetRecipeCooldown) == "function" then
        local ok, left = pcall(T.GetRecipeCooldown, spell)
        if ok then
            if left == nil then
                return 0
            end
            left = number(left)
            if left then
                return math.max(0, left)
            end
        end
    end

    local start, duration
    if C_Spell and type(C_Spell.GetSpellCooldown) == "function" then
        local info = call(C_Spell.GetSpellCooldown, spell)
        if type(info) == "table" and ns.usable(info) then
            start, duration = number(info.startTime), number(info.duration)
        end
    elseif type(GetSpellCooldown) == "function" then
        local s, d = call(GetSpellCooldown, spell)
        start, duration = number(s), number(d)
    end
    if not start or not duration then
        return nil
    end
    if start == 0 or duration == 0 then
        return 0
    end

    return math.max(0, start + duration - GetTime())
end

--- Seconds left on a crafted item's cooldown, nil when it isn't in the
--- bags or the client won't say.
local function itemLeft(item)
    local count = C_Item and number(call(C_Item.GetItemCount, item))
    if not count or count < 1 then
        return nil
    end

    local get = (C_Item and C_Item.GetItemCooldown) or (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    local start, duration = call(get, item)
    start, duration = number(start), number(duration)
    if not start or not duration then
        return nil
    end
    if start == 0 or duration == 0 then
        return 0
    end

    return math.max(0, start + duration - GetTime())
end

-- ---------------------------------------------------------------------
-- Our own sheets
-- ---------------------------------------------------------------------

-- Scans made this session: [prof] = { learned = set, known = bits string,
-- extra = { ids }, skill, max }. The copy holds the same, but a Remove
-- all takes it, and this puts it back.
local scans = {}
local scanRevision = 0
local scanGuild

local dirty = false         -- a pass that could not be made yet
local retries = 0
local lastPublishError
local passTimer = false

local function myName()
    local me = ns.me()

    return me and Store.member(me) and me or nil
end

local function ownItem(prof)
    local me = ns.me()
    local key = me and Config.professionKey(me, prof)

    return key and Config.item(key) or nil
end

--- Does the sheet `item` (or this session's scan) say the character
--- knows the recipe `spell` of profession prof?
local function sheetKnows(item, spell)
    if not item or item.removed or not item.scanned then
        return false
    end

    if not lookup then
        buildLookup()
    end
    local at = lookup[spell]
    if at and at.prof == item.prof and Config.bitSet(item.known, at.bit) then
        return true
    end
    for _, id in ipairs(item.extra or {}) do
        if id == spell then
            return true
        end
    end

    return false
end

--- Bits and extra ids of a scan: the learned recipes of the profession
--- over its catalogue, and the ones outside it.
local function scanBits(scan)
    if not lookup then
        buildLookup()
    end

    local bits, extra = {}, {}
    for spell in pairs(scan.learned) do
        local at = lookup[spell]
        if at and at.prof == scan.prof then
            bits[#bits + 1] = at.bit
        else
            extra[#extra + 1] = spell
        end
    end
    table.sort(extra)

    return Config.bits(bits, Config.limits.recipeBits) or "", extra
end

--- The cooldowns to share for profession prof: { [key] = readyAt }, in the
--- future only. knows(spell) says which recipes the character has;
--- held is the sheet shared now (its cooldown is kept while a read is
--- within SLACK of it, or fails).
local function readCooldowns(prof, knows, held)
    local data = RecipeData.professions[prof]
    local out = {}
    if not data then
        return out
    end

    local now = clock()
    local heldCds = (held and held.cooldowns) or {}
    local keys, done = {}, {}
    for spell in pairs(data.cooldowns) do
        if knows(spell) then
            local key = RecipeData.groups[spell] or spell
            keys[#keys + 1] = { key = key, spell = spell }
        end
    end
    table.sort(keys, function(a, b)
        if a.key ~= b.key then
            return a.key < b.key
        end

        return a.spell < b.spell
    end)

    for _, k in ipairs(keys) do
        if not done[k.key] then
            local item = RecipeData.itemCooldowns[k.spell]
            local left
            if item then
                left = itemLeft(item)
            else
                left = recipeLeft(k.spell)
            end
            local kept = heldCds[k.key]
            if left ~= nil then
                done[k.key] = true
                if left > 0 then
                    local at = now + math.ceil(left)
                    if kept and kept > now and math.abs(kept - at) <= SLACK then
                        at = kept
                    end
                    out[k.key] = at
                end
            elseif kept and kept > now then
                -- Nothing could say: what we shared still stands.
                out[k.key] = kept
            end
        end
    end

    return out
end

--- Are two sheets the same to share? (Ready cooldowns count for nothing.)
local function sameSheet(held, w, now)
    if not held or held.removed then
        return false
    end
    if held.skill ~= w.skill or held.max ~= w.max or held.scanned ~= w.scanned or (held.known or "") ~= (w.known or "") then
        return false
    end

    local a, b = held.extra or {}, w.extra or {}
    if #a ~= #b then
        return false
    end
    for i = 1, #a do
        if a[i] ~= b[i] then
            return false
        end
    end

    local count = 0
    for key, at in pairs(w.cooldowns) do
        count = count + 1
        if held.cooldowns[key] ~= at then
            return false
        end
    end
    for _, at in pairs(held.cooldowns or {}) do
        if at > now then
            count = count - 1
        end
    end

    return count == 0
end

--- What this character's sheet of profession `p` ({ prof, skill, max })
--- should say now.
local function wantedSheet(p, held, now)
    local scan = scans[p.prof]
    -- GetProfessions' skill is the character's own; the window's may be
    -- a tier's.
    local w = { skill = p.skill or (scan and scan.skill), max = p.max or (scan and scan.max) }
    w.skill = w.skill or (held and held.skill) or 0
    w.max = math.max(w.max or (held and held.max) or w.skill, w.skill)

    local knows
    if RecipeData.gathering[p.prof] then
        w.scanned, w.known, w.extra = true, "", {}
        knows = function() return false end
    elseif scan then
        w.scanned, w.known, w.extra = true, scan.known, scan.extra
        knows = function(spell) return scan.learned[spell] == true end
    elseif held and held.scanned and not held.removed then
        w.scanned, w.known, w.extra = true, held.known, held.extra or {}
        knows = function(spell) return sheetKnows(held, spell) end
    else
        w.scanned, w.known, w.extra = false, "", {}
        knows = function() return false end
    end

    w.cooldowns = w.scanned and readCooldowns(p.prof, knows, held) or {}

    return w, sameSheet(held, w, now)
end

--- Share our professions: each one's skill, what a scan found, the
--- cooldowns; a dropped one taken off. One change for all. reason:
--- "skills" (SKILL_LINES_CHANGED) lets an empty read count as no
--- professions. Returns ok, why; a pass that could not be made yet is
--- made again as soon as it can.
function Professions.publish(reason)
    if not ns.myGuild() then
        return false, TEXT.NO_GUILD
    end
    local me = myName()
    if not me then
        dirty = true
        return false, TEXT.NO_NAME
    end
    local compared = Config.compared()
    -- An explicit completed scan is authoritative for the owner only.
    -- Before comparison, do not publish unscanned placeholders or removals.
    if not compared and not next(scans) then
        dirty = true
        return false, TEXT.ASKING
    end

    local now = clock()
    local read = Professions.readProfessions()
    local list = {}
    if read then
        for _, p in ipairs(read) do
            list[#list + 1] = p
        end
    end
    -- What was scanned this session stands even where the game's list
    -- doesn't say (no GetProfessions).
    local present = {}
    for _, p in ipairs(list) do present[p.prof] = true end
    for prof, scan in pairs(scans) do
        if not present[prof] and scan.skill then
            list[#list + 1] = { prof = prof, name = profName(prof), skill = scan.skill, max = scan.max }
        end
    end

    local changes, held = {}, {}
    local mine = {}
    for _, p in ipairs(list) do
        mine[p.prof] = true
        local current = ownItem(p.prof)
        held[p.prof] = current
        local w, same = wantedSheet(p, current, now)
        if not same and (compared or scans[p.prof]) then
            changes[#changes + 1] = { Config.professionKey(me, p.prof), {
                skill = w.skill, max = w.max, scanned = w.scanned, known = w.known, extra = w.extra, cooldowns = w.cooldowns,
            } }
        end
    end

    -- A profession we no longer have. An empty read counts only when the
    -- game said the skills changed: at login it can come before they load.
    if compared and read and read.completeNative and reason == "skills" then
        Config.each("S", function(key, item, _, who)
            local prof = tonumber(who)
            if not mine[prof] and not item.removed then
                scans[prof] = nil
                changes[#changes + 1] = { key, { removed = true } }
            end
        end, bare(me))
    end

    if #changes == 0 then
        dirty = false

        return true
    end

    local ok, why = Config.putMany(changes)
    dirty = not ok
    if not ok then
        if lastPublishError ~= why then
            lastPublishError = why
            ns.print("Publikacja profesji: " .. tostring(why), ns.C.warn)
        end
    else
        lastPublishError = nil
    end
    if not ok then
        return false, why
    end

    return true
end

local function runPass(reason)
    local ok = Professions.publish(reason)
    if not ok and dirty then
        retries = retries + 1
        if retries <= RETRY_TRIES and not passTimer then
            passTimer = true
            ns.Performance.after("Timer Professions:938", RETRY_DELAY, function()
                passTimer = false
                runPass(reason)
            end)
        end
    else
        retries = 0
    end
    return ok
end

--- Keep the reagents of these recipes (from the window, a few dozen at a
--- time, so a big profession is no hitch). One the window won't say yet
--- is looked at again by the next scan.
function Professions.cacheReagents(pending, from)
    local db = reagentsDb()
    if not db or (InCombatLockdown and InCombatLockdown()) then
        return
    end

    local last = math.min(#pending, from + REAGENT_STEP - 1)
    for i = from, last do
        local spell = pending[i]
        if db[spell] == nil then
            local list = readSchematic(spell)
            if list then
                db[spell] = reagentsText(list)
            end
        end
    end
    if last < #pending then
        ns.Performance.after("Timer Professions:981", 0.05, function()
            Professions.cacheReagents(pending, last + 1)
        end)
    end
end

--- Persist a manually collected sheet using the existing SavedVariables
--- Config cache. Only missing reagent metadata is collected, in small chunks.
local function saveScan(scan)
    localMetadata = Professions.readProfessions() or localMetadata
    localMetadataAt = GetTime()
    scan.known, scan.extra = scanBits(scan)
    scanGuild = ns.guildKey()
    scans[scan.prof] = scan
    scanRevision = scanRevision + 1
    local guid = ns.myGUID and ns.myGUID()
    if guid and ns.db then
        ns.db.localProfessionScans = ns.db.localProfessionScans or {}
        local byChar = ns.db.localProfessionScans
        byChar[guid] = byChar[guid] or {}
        byChar[guid][scan.prof] = {skill=scan.skill, max=scan.max, count=scan.count, t=clock()}
    end

    local db = reagentsDb()
    if db then
        local pending, queued = {}, {}
        local function want(spell)
            if db[spell] == nil and not queued[spell] and #pending < MAX_REAGENT_READS then
                queued[spell] = true
                pending[#pending + 1] = spell
            end
        end
        for spell in pairs(scan.learned) do want(spell) end
        for _, id in ipairs(scan.all or {}) do
            local spell = number(id)
            if spell then want(spell) end
        end
        if #pending > 0 then Professions.cacheReagents(pending, 1) end
    end

    local ok = runPass("manual")
    if ns.notify then ns.notify("items") end
    return ok
end

--- Legacy public call remains available for compatibility/tests, but NO
--- login/window/skill event invokes it automatically in Lite 1.9.34.
function Professions.scanWindow()
    local scan, why = Professions.readWindow()
    if not scan and why == "none" then scan, why = Professions.readCraft() end
    if not scan then return nil, why end
    saveScan(scan)
    return scan
end

local manualUntil, manualSerial, manualBusy = 0, 0, false
local manualSeen = {}
local manualFailures = 0
local windowStamp = 0
local autoSession = false
local AUTO_INTERVAL = 3600
local function combat() return InCombatLockdown and InCombatLockdown() end
local function autoRecords()
    local guid = ns.myGUID and ns.myGUID()
    if not guid or not ns.db then return nil end
    ns.db.professionAutoAt = ns.db.professionAutoAt or {}
    local records = ns.db.professionAutoAt
    records[guid] = records[guid] or {}
    return records[guid]
end
local function eligible(prof)
    if manualSeen[prof] or not RecipeData.professions[prof] then return false end
    if not autoSession then return true end
    local records = autoRecords()
    return not records or not records[prof] or clock() - records[prof] >= AUTO_INTERVAL
end

local function manualActive()
    return GetTime() < manualUntil
end

--- Returns the last successful manual update of this character; one
--- small timestamp per character, not a duplicated recipe database.
function Professions.lastManualRefresh()
    local guid = ns.myGUID and ns.myGUID()
    local records = ns.db and ns.db.professionRefreshAt
    return guid and type(records) == "table" and records[guid] or nil
end

local function finishManual(scan, serial)
    if serial ~= manualSerial or not manualActive() or combat() then
        manualBusy = false
        return
    end
    manualBusy = false
    if manualSeen[scan.prof] then return end
    manualSeen[scan.prof] = true
    manualFailures = 0
    local ok = saveScan(scan)
    local records = autoRecords()
    if records then records[scan.prof] = clock() end
    local guid = ns.myGUID and ns.myGUID()
    if guid and ns.db then
        ns.db.professionRefreshAt = ns.db.professionRefreshAt or {}
        ns.db.professionRefreshAt[guid] = clock()
    end
    ns.print(("Profesja %s: zapisano %d znanych receptur. %s")
        :format(profName(scan.prof) or tostring(scan.prof), scan.count or 0,
        ok and "Synchronizowane sa tylko zmiany." or "Synchronizacja oczekuje na dane gildii."), ns.C.ok)
    if not autoSession then ns.print("Mozesz otworzyc kolejna profesje przez najblizsze 4 minuty.") end
end

local tryManualScan
tryManualScan = function()
    if not manualActive() or manualBusy or combat() or not ns.myGuild() then return end
    local serial = manualSerial
    local T = C_TradeSkillUI
    local why = "waiting"
    if T and type(T.GetAllRecipeIDs) == "function" and type(T.GetRecipeInfo) == "function" then
        if call(T.IsTradeSkillLinked) == true or call(T.IsTradeSkillGuild) == true
            or call(T.IsNPCCrafting) == true then
            return  -- another character's, guild's, or NPC's crafting
        end
        local base = windowBase()
        if T.IsTradeSkillReady and call(T.IsTradeSkillReady) == false then base = nil end
        if type(base) == "table" and ns.usable(base) then
            local prof = profOf(base.professionID) or profOf(base.parentProfessionID)
                or profByName(base.professionName)
            if prof and eligible(prof) then
                local all = call(T.GetAllRecipeIDs)
                if type(all) ~= "table" or #all == 0 then
                    why = "waiting"
                else
                    manualBusy = true
                    local scan = {prof = prof, skill = number(base.skillLevel or base.rank),
                        max = number(base.maxSkillLevel or base.maxSkillRank or base.maxRank), learned = {}, count = 0, all = all}
                    local pos, seen = 1, 0
                    local function step()
                        if serial ~= manualSerial then return end
                        if not manualActive() or combat() then
                            manualBusy = false
                            return
                        end
                        local stop = math.min(#all, pos + SCAN_BATCH - 1)
                        local started = debugprofilestop and debugprofilestop()
                        for i = pos, stop do
                            local spell = number(all[i])
                            local info = spell and call(T.GetRecipeInfo, spell)
                            if type(info) == "table" and ns.usable(info) then
                                seen = seen + 1
                                if info.learned == true or info.isLearned == true then
                                    scan.learned[spell] = true
                                    scan.count = scan.count + 1
                                end
                            end
                            if started and debugprofilestop() - started >= 0.5 then stop = i; break end
                        end
                        pos = stop + 1
                        if pos <= #all then
                            ns.Performance.after("Timer Professions manual batch", SCAN_STEP, step)
                        elseif seen > 0 and seen >= math.ceil(#all * 0.95) then
                            finishManual(scan, serial)
                        else
                            -- Do not overwrite a complete saved sheet with a
                            -- partial / still loading recipe listing.
                            manualBusy = false
                            ns.print("Lista receptur jest niepelna. Zachowano poprzedni zapis; otworz ponownie okno profesji.", ns.C.warn)
                        end
                    end
                    -- Always yield once, so the button handler stays fast.
                    ns.Performance.after("Timer Professions manual batch", SCAN_STEP, step)
                    return
                end
            elseif prof then
                return
            end
        end
    end
    -- Old-style Enchanting/Craft UI: do not use the old synchronous
    -- scan here; handle its recipe links in bounded slices too.
    local craftName, craftRank, craftMax
    if type(GetCraftDisplaySkillLine) == "function" then
        craftName, craftRank, craftMax = call(GetCraftDisplaySkillLine)
    end
    local craftProf = profByName(craftName) or (text(craftName) and 333 or nil)
    local count = craftProf and number(call(GetNumCrafts)) or 0
    if craftProf and count and count > 0 and eligible(craftProf)
        and type(GetCraftItemLink) == "function" then
        manualBusy = true
        local scan = {prof = craftProf, skill = number(craftRank), max = number(craftMax),
            learned = {}, count = 0}
        local pos = 1
        local function craftStep()
            if serial ~= manualSerial then return end
            if not manualActive() or combat() then
                manualBusy = false
                return
            end
            local stop = math.min(count, pos + SCAN_BATCH - 1)
            local started = debugprofilestop and debugprofilestop()
            for i = pos, stop do
                local link = text(call(GetCraftItemLink, i))
                local id = link and tonumber(link:match("enchant:(%d+)"))
                if id and not scan.learned[id] then
                    scan.learned[id] = true
                    scan.count = scan.count + 1
                end
                if started and debugprofilestop() - started >= 0.5 then stop = i; break end
            end
            pos = stop + 1
            if pos <= count then
                ns.Performance.after("Timer Professions manual craft", SCAN_STEP, craftStep)
            elseif scan.count > 0 then
                finishManual(scan, serial)
            else
                manualBusy = false
                ns.print("Nie udalo sie odczytac receptur. Zachowano poprzedni zapis.", ns.C.warn)
            end
        end
        ns.Performance.after("Timer Professions manual craft", SCAN_STEP, craftStep)
        return
    end
    if why == "waiting" and manualFailures < 3 then
        manualFailures = manualFailures + 1
        ns.Performance.after("Timer Professions manual waiting", 0.8, function()
            if serial == manualSerial and manualActive() then tryManualScan() end
        end)
    end
end

--- User opt-in: one click arms capture; opening each profession for the
--- next four minutes records it once. No recurring scans outside the window.
function Professions.refreshMine()
    if not ns.myGuild() then
        ns.print("Najpierw dolacz do gildii.", ns.C.warn)
        return false
    end
    if combat() then ns.print("Wczytaj profesje poza walka.", ns.C.warn); return false end
    autoSession = false
    manualSerial = manualSerial + 1
    manualUntil = GetTime() + MANUAL_WINDOW
    manualSeen, manualFailures, manualBusy = {}, 0, false
    retries, lastPublishError = 0, nil
    ns.print("Wczytywanie profesji: otworz kolejno okna receptur w ciagu 4 minut. Po zakonczeniu skanowanie zostanie wylaczone.", ns.C.ok)
    -- A manually dropped profession has no window to open. Reconcile
    -- only actual skill/removal changes already recorded in our cached
    -- sheets; do not publish unscanned placeholders for every new user.
    local read = Professions.readProfessions()
    if read then
        localMetadata, localMetadataAt = read, GetTime()
        local guid = ns.myGUID and ns.myGUID()
        if guid and ns.db then
            ns.db.manualProfessionMetadata = ns.db.manualProfessionMetadata or {}
            ns.db.manualProfessionMetadata[guid] = read
        end
        if ns.Rankings and ns.Rankings.refreshProfessionSkills then
            ns.Rankings.refreshProfessionSkills(read)
        end
        runPass("skills")
        if ns.notify then ns.notify("stats") end
    end
    -- Also works when the profession window is already open.
    ns.Performance.after("Timer Professions manual start", SCAN_STEP, function()
        if manualActive() then tryManualScan() end
    end)
    return true
end

-- Only actual opening events arm automatic capture; list updates never
-- start new work. Manual refresh can still explicitly override the limit.
local function windowEvent()
    if combat() then return end
    if manualBusy then
        manualSerial = manualSerial + 1
        manualBusy = false
    end
    if not manualActive() then return end
    windowStamp = windowStamp + 1
    local mine, serial = windowStamp, manualSerial
    ns.Performance.after("Timer Professions window", SCAN_DELAY, function()
        if mine == windowStamp and serial == manualSerial and manualActive() then
            if not localMetadataAt or GetTime() - localMetadataAt >= 2700 then
                localMetadata = Professions.readProfessions() or localMetadata
                localMetadataAt = GetTime()
            end
            tryManualScan()
        end
    end)
end
local updatePending = false
local function updateWindow()
    if updatePending or manualBusy or combat() or not manualActive() then return end
    updatePending = true
    local serial = manualSerial
    ns.Performance.after("Timer Professions list ready", SCAN_DELAY, function()
        updatePending = false
        if serial == manualSerial and manualActive() and not manualBusy then tryManualScan() end
    end)
end
local function closeWindow()
    if manualActive() or autoSession or manualBusy then
        windowStamp = windowStamp + 1
        manualSerial = manualSerial + 1
        manualBusy = false
        if autoSession then manualUntil = 0 end
    end
end

-- ---------------------------------------------------------------------
-- Reading the copy: sheets, and who can craft what
-- ---------------------------------------------------------------------

--- The decoded bits of a set: fn(i) for each bit set, in order (the
--- same bits as Config.bitList, without its cost: this runs over every
--- character of the guild).
local DIGIT = {}
for i = 1, #DIGITS do
    DIGIT[DIGITS:sub(i, i)] = i - 1
end

local function eachBit(bits, fn)
    for d = 1, #bits do
        local v = DIGIT[bits:sub(d, d)]
        if v and v > 0 then
            local base = (d - 1) * 6
            for b = 0, 5 do
                if math.floor(v / 2 ^ b) % 2 == 1 then
                    fn(base + b + 1)
                end
            end
        end
    end
end
Professions.eachBit = eachBit

-- { sig, byRecipe = { [spell] = { sheet, ... } }, sheets = { [bare] =
-- { sheet, ... } }, knownOf = { [bare] = { [spell] = true } } }, a sheet
-- being { char, prof, item }, one table per shared sheet. (1.4.1: a
-- recipe's list holds the sheets themselves, not a table per character
-- and recipe, and what each character knows is worked out only for the
-- names asked about, knownOf: the index was 8 to 14 MB in a busy guild,
-- more than the rest of the addon together.)
local index

local function signature()
    local n, sum = 0, 0
    Config.each("S", function(_, item)
        n = n + 1
        sum = sum + (item.t % 1000003)
    end)

    return n .. ":" .. sum
end

local function buildIndex()
    -- Do not walk every profession sheet for a signature when nothing in
    -- Config has changed. When it has, the existing S-sheet signature
    -- still prevents rebuilding for unrelated raid/config changes.
    local rev = Config.dataRevision()
    local gk = ns.guildKey()
    if index and index.cfgRev == rev and index.scanRevision == scanRevision and index.guild == gk then return index end
    local sig = signature()
    if index and index.sig == sig and index.scanRevision == scanRevision and index.guild == gk then
        index.cfgRev = rev
        return index
    end

    local ix = { sig = sig, cfgRev = rev, scanRevision = scanRevision, guild = gk, byRecipe = {}, sheets = {}, knownOf = {} }
    -- What each character knows so far, while the index is built: a
    -- recipe on two of its sheets is listed once. Dropped after.
    local known = {}
    local me = myName()
    local own = me and bare(me)
    local localScans = scanGuild == gk and scans or {}
    local function addSheet(item, which, who)
        if item.removed then
            return
        end

        local prof = tonumber(who)
        ix.sheets[which] = ix.sheets[which] or {}
        local sheets = ix.sheets[which]
        local sheet = { char = item.by, prof = prof, item = item }
        sheets[#sheets + 1] = sheet

        local data = RecipeData.professions[prof]
        if not (item.scanned and data) then
            return
        end

        local mine = known[which]
        if not mine then
            mine = {}
            known[which] = mine
        end
        local function add(spell)
            if not mine[spell] then
                mine[spell] = true
                local list = ix.byRecipe[spell]
                if not list then
                    list = {}
                    ix.byRecipe[spell] = list
                end
                list[#list + 1] = sheet
            end
        end
        eachBit(item.known or "", function(i)
            local spell = data.recipes[i]
            if spell then
                add(spell)
            end
        end)
        for _, spell in ipairs(item.extra or {}) do
            add(spell)
        end
    end
    Config.each("S", function(_, item, which, who)
        if not (own and which == own and localScans[tonumber(who)]) then addSheet(item, which, who) end
    end)
    if own then
        for prof, scan in pairs(localScans) do
            addSheet({by=me, prof=prof, skill=scan.skill or 0, max=scan.max or scan.skill or 0, scanned=true, known=scan.known, extra=scan.extra, cooldowns={}, t=clock()}, own, prof)
        end
    end

    index = ix

    return ix
end

--- Every recipe a character (by name without realm) knows, as its sheets
--- in ix say: { [spell] = true }, worked out once per index and name.
local function knownOf(ix, which)
    local k = ix.knownOf[which]
    if k then
        return k
    end

    k = {}
    for _, s in ipairs(ix.sheets[which] or {}) do
        local item, data = s.item, RecipeData.professions[s.prof]
        if item.scanned and data then
            eachBit(item.known or "", function(i)
                local spell = data.recipes[i]
                if spell then
                    k[spell] = true
                end
            end)
            for _, spell in ipairs(item.extra or {}) do
                k[spell] = true
            end
        end
    end
    ix.knownOf[which] = k

    return k
end

--- The index as it stands now (checked against the guild's copy once):
--- for a caller that asks about many recipes in a row, to pass to
--- Professions.crafters, which otherwise checks it again on every call.
Professions.index = buildIndex

--- Does this character (a name, full or without realm) know the recipe,
--- as its shared sheet says?
function Professions.knows(name, spell)
    if type(name) ~= "string" then
        return false
    end

    return knownOf(buildIndex(), bare(name))[spell] == true
end

--- A character's professions, as it shares them: { { prof, name, skill,
--- max, scanned, recipes (how many it knows), cooldowns = { { key,
--- label, readyAt, ready, text } }, t } }, in the directory's order; none
--- for a character that shares none.
function Professions.sheet(name)
    if type(name) ~= "string" then
        return {}
    end

    local list = {}
    Config.each("S", function(_, item, _, who)
        if not item.removed then list[#list+1] = {prof=tonumber(who), item=item} end
    end, bare(name))

    local place = {}
    for i, prof in ipairs(RecipeData.order) do
        place[prof] = i
    end
    local out, now = {}, clock()
    for _, s in ipairs(list) do
        local item = s.item
        local count = 0
        if item.scanned then
            eachBit(item.known or "", function() count = count + 1 end)
            count = count + #(item.extra or {})
        end

        local cds = {}
        local keys = {}
        for key in pairs(item.cooldowns or {}) do
            keys[#keys + 1] = key
        end
        table.sort(keys)
        for _, key in ipairs(keys) do
            local at = item.cooldowns[key]
            cds[#cds + 1] = {
                key = key, label = Professions.cooldownLabel(key), readyAt = at, ready = at <= now,
                text = Professions.cooldownText(at),
            }
        end

        out[#out + 1] = {
            prof = s.prof, name = profName(s.prof) or L["Profession %s"]:format(tostring(s.prof)), skill = item.skill, max = item.max,
            scanned = item.scanned == true, recipes = count, cooldowns = cds, t = item.t,
        }
    end
    if bare(name) == bare(ns.me()) then
        local byID = {}
        for _, p in ipairs(out) do byID[p.prof] = p end
        local guid = ns.myGUID and ns.myGUID()
        local saved = guid and ns.db and ns.db.localProfessionScans and ns.db.localProfessionScans[guid]
        for id, v in pairs(saved or {}) do
            local p = byID[id]
            if not p then
                p = {prof=id,name=profName(id),skill=v.skill or 0,max=v.max,cooldowns={}}
                out[#out+1], byID[id] = p, p
            end
            if not p.scanned or (v.t or 0) >= (p.t or 0) then
                p.scanned, p.recipes, p.t = true, v.count, v.t
                if v.max and v.max >= p.skill then p.max = v.max end
            end
        end
        for _, v in ipairs(localMetadata or (guid and ns.db and ns.db.manualProfessionMetadata and ns.db.manualProfessionMetadata[guid]) or {}) do
            local p = byID[v.prof]
            if not p then
                p = {prof=v.prof,name=v.name,skill=v.skill,cooldowns={},scanned=RecipeData.gathering[v.prof] ~= nil}
                out[#out+1], byID[v.prof] = p, p
            end
            p.skill = v.skill
            if v.max then p.max = v.max elseif p.max and p.max < p.skill then p.max = nil end
        end
    end
    table.sort(out, function(a, b)
        local pa, pb = place[a.prof] or 99, place[b.prof] or 99
        if pa ~= pb then
            return pa < pb
        end

        return a.prof < b.prof
    end)

    return out
end

--- Our own professions: sheet(ns.me()).
function Professions.mine()
    local me = ns.me()

    return me and Professions.sheet(me) or {}
end

--- The names of a character's professions it has not scanned (its
--- window never opened since it learned them, or since this addon came),
--- which have recipes to scan.
function Professions.unscanned(name)
    local out = {}
    for _, s in ipairs(Professions.sheet(name)) do
        if not s.scanned and RecipeData.professions[s.prof] then
            out[#out + 1] = s.name
        end
    end

    return out
end

--- "Ready" when the time is past (or there is none), else "in 2 days"
--- (translated: L[TEXT.READY] is what a view compares it with).
function Professions.cooldownText(readyAt)
    if not readyAt or readyAt <= clock() then
        return L[TEXT.READY]
    end

    return ns.Time.fromNow(readyAt)
end

--- Who can craft a recipe: { { player (the main, or the character itself),
--- via (the character that knows it, the online one first), online (any
--- of the player's characters is), whisper (an online character of the
--- player, or nil), skill, max, readyAt (that character's cooldown, or
--- nil), cooldown (it has one), chars (every character of the player that
--- knows it), class, level } }, online first, then the higher skill, then
--- the name.
function Professions.crafters(spell, ix)
    local entries = (ix or buildIndex()).byRecipe[spell]
    if not entries then
        return {}
    end

    local key = Professions.cooldownKey(spell)
    local data = Professions.recipe(spell)
    local hasCooldown = data and data.cooldown ~= nil
    local byPlayer, out = {}, {}
    for _, e in ipairs(entries) do
        local m = Store.member(e.char)
        if m then
            -- The roster's spelling, not the item's: it is what a whisper
            -- or an invite to a member on another server needs.
            local char = m.name
            local player = Alts.playerOf(char)
            local p = byPlayer[player]
            if not p then
                p = { player = player, chars = {}, online = false }
                byPlayer[player] = p
                out[#out + 1] = p
            end
            p.chars[#p.chars + 1] = char

            local better = not p.via or (m.online and not p.viaOnline)
                or (m.online == p.viaOnline and (e.item.skill or 0) > (p.skill or 0))
            if better then
                p.via, p.viaOnline, p.skill, p.max = char, m.online and true or false, e.item.skill, e.item.max
                p.readyAt = e.item.cooldowns and e.item.cooldowns[key] or nil
                p.class, p.level = m.class, m.level
            end
        end
    end

    for _, p in ipairs(out) do
        table.sort(p.chars)
        p.cooldown = hasCooldown
        p.online = p.viaOnline
        p.whisper = p.viaOnline and p.via or nil
        if not p.online then
            for _, c in ipairs(Alts.charactersOf(p.player)) do
                local m = Store.member(c)
                if m and m.online then
                    p.online, p.whisper = true, c
                    break
                end
            end
        end
    end

    table.sort(out, function(a, b)
        if a.online ~= b.online then
            return a.online
        end
        if (a.skill or 0) ~= (b.skill or 0) then
            return (a.skill or 0) > (b.skill or 0)
        end

        return Store.fold(a.player) < Store.fold(b.player)
    end)

    return out
end

--- How many players can craft a recipe, and how many of them are online,
--- as #crafters(spell, ix) and its entries' online say, without building
--- the list: for a view that counts every recipe in the catalogue (1.4.1;
--- the lists were 60 MB a minute with the Professions tab open). pass:
--- a table kept across the recipes of one count (Professions.newPass),
--- which remembers each character's player and who is online. here,
--- when given, gets [player] = true for every online one.
function Professions.newPass()
    return { chars = {}, alts = {}, seen = {}, on = {}, list = {}, n = 0 }
end

function Professions.counts(spell, ix, pass, here)
    local entries = (ix or buildIndex()).byRecipe[spell]
    if not entries then
        return 0, 0
    end

    pass = pass or Professions.newPass()
    pass.n = pass.n + 1
    local stamp, chars, seen, on, list = pass.n, pass.chars, pass.seen, pass.on, pass.list
    local players = 0
    for _, e in ipairs(entries) do
        local c = chars[e.char]
        if c == nil then
            local m = Store.member(e.char)
            c = m and { player = Alts.playerOf(m.name), online = m.online and true or false } or false
            chars[e.char] = c
        end
        if c then
            local p = c.player
            if seen[p] ~= stamp then
                seen[p] = stamp
                players = players + 1
                list[players] = p
            end
            if c.online then
                on[p] = stamp
            end
        end
    end

    local online = 0
    for i = 1, players do
        local p = list[i]
        local isOn = on[p] == stamp
        if not isOn then
            -- Another of the player's characters online (crafters).
            local alt = pass.alts[p]
            if alt == nil then
                alt = false
                for _, c in ipairs(Alts.charactersOf(p)) do
                    local m = Store.member(c)
                    if m and m.online then
                        alt = true
                        break
                    end
                end
                pass.alts[p] = alt
            end
            isOn = alt
        end
        if isOn then
            online = online + 1
            if here then
                here[p] = true
            end
        end
        list[i] = nil
    end

    return players, online
end

local function wordsOf(textIn)
    local words = {}
    for w in (textIn or ""):lower():gmatch("%S+") do
        words[#words + 1] = w
    end

    return words
end

local function matches(words, ...)
    for _, w in ipairs(words) do
        local found = false
        for i = 1, select("#", ...) do
            local hay = select(i, ...)
            if hay and hay ~= "" and hay:find(w, 1, true) then
                found = true
                break
            end
        end
        if not found then
            return false
        end
    end

    return true
end

local function nameOfSpell(spell, info)
    if info then return info.name, false end
    local get = C_Spell and C_Spell.GetSpellName
    local name = get and text(call(get, spell))
    return name or L["Recipe %s"]:format(tostring(spell)), not name
end

-- One cached directory view. Unresolved names cannot be cached; they may
-- arrive asynchronously through GET_ITEM_INFO_RECEIVED.
local lastDirectory = {}

--- Recipes someone in the guild can craft: { { spell, prof, name, item,
--- cooldown } }, by name. opts: text (the recipe's name or its product's,
--- every word), prof (a profession), onlineOnly (a crafter, or an alt of
--- one, is online). Returns the list.
function Professions.directory(opts)
    opts = opts or {}
    local ix = buildIndex()
    local onlineOnly = opts.onlineOnly and true or false
    local lang = ns.Locale and ns.Locale.active and ns.Locale.active() or nil
    local rev = Config.dataRevision()
    local roster = ns.Store.rosterRevision and ns.Store.rosterRevision() or 0
    local d = lastDirectory
    if d.rows and d.ix == ix and d.text == opts.text and d.prof == opts.prof
        and d.onlineOnly == onlineOnly and d.lang == lang and d.rev == rev
        and (not onlineOnly or d.roster == roster) then
        return d.rows
    end

    local words = wordsOf(opts.text)
    local rows, complete = {}, true
    for spell, entries in pairs(ix.byRecipe) do
        local info = Professions.recipe(spell)
        local prof = info and info.prof or entries[1].prof
        if not opts.prof or opts.prof == prof then
            local name, unresolved = nameOfSpell(spell, info)
            local product = (#words > 0 and info and info.item) and Professions.itemName(info.item) or nil
            if unresolved or (#words > 0 and info and info.item and not product) then
                complete = false
            end
            if matches(words, name:lower(), product and product:lower() or nil) then
                rows[#rows + 1] = {
                    spell = spell, prof = prof, name = name, item = info and info.item or nil,
                    cooldown = info and info.cooldown or nil, low = name:lower(),
                }
            end
        end
    end

    table.sort(rows, function(a, b)
        if a.low ~= b.low then return a.low < b.low end
        return a.spell < b.spell
    end)
    if onlineOnly then
        local kept, pass = {}, Professions.newPass()
        for _, r in ipairs(rows) do
            local _, active = Professions.counts(r.spell, ix, pass)
            if active > 0 then kept[#kept + 1] = r end
        end
        rows = kept
    end
    if complete then
        lastDirectory = { rows = rows, ix = ix, text = opts.text, prof = opts.prof,
            onlineOnly = onlineOnly, lang = lang, rev = rev, roster = roster }
    else
        lastDirectory = {}
    end
    return rows
end

--- The whole catalogue, for a request: { { spell, prof, name, item,
--- crafters (how many players) } }, those with crafters first, then the
--- name starting with the text, then by name. At most `limit` (all when
--- nil). opts as directory's text and prof.
function Professions.search(textIn, prof, limit)
    if not lookup then
        buildLookup()
    end

    local ix = buildIndex()
    local words = wordsOf(textIn)
    local rows = {}
    for _, p in ipairs(RecipeData.order) do
        local data = RecipeData.professions[p]
        if data and (not prof or prof == p) then
            local low = lowered[p]
            for bit, spell in ipairs(data.recipes) do
                if lookup[spell].prof == p and lookup[spell].bit == bit then
                    local item = data.items[bit]
                    local product = (#words > 0 and item > 0) and Professions.itemName(item) or nil
                    if matches(words, low[bit], product and product:lower() or nil) then
                        local entries = ix.byRecipe[spell]
                        rows[#rows + 1] = {
                            spell = spell, prof = p, name = data.names[bit], item = item > 0 and item or nil,
                            low = low[bit], has = entries ~= nil and 1 or 0,
                            starts = (words[1] and low[bit]:sub(1, #words[1]) == words[1]) and 1 or 0,
                        }
                    end
                end
            end
        end
    end

    table.sort(rows, function(a, b)
        if a.has ~= b.has then
            return a.has > b.has
        end
        if a.starts ~= b.starts then
            return a.starts > b.starts
        end
        if a.low ~= b.low then
            return a.low < b.low
        end

        return a.spell < b.spell
    end)

    if limit and #rows > limit then
        for i = #rows, limit + 1, -1 do
            rows[i] = nil
        end
    end

    return rows
end

-- ---------------------------------------------------------------------
-- Craft requests
-- ---------------------------------------------------------------------

--- Can we write to the guild's copy now: "ready", or "noguild" /
--- "asking" and why. A request is counted against the five open ones from
--- what the copy holds, so it waits for the first compare.
function Professions.readiness()
    if not ns.myGuild() then
        return "noguild", TEXT.NO_GUILD
    end
    if not Config.compared() then
        return "asking", TEXT.ASKING
    end

    return "ready"
end

--- The bare names of this account's characters in the guild we are in,
--- and of the one logged in.
local function accountNames()
    local set = {}
    local me = ns.me()
    if me then
        set[bare(me)] = true
    end
    for _, c in ipairs(Alts.mine()) do
        set[bare(c.name)] = true
    end

    return set
end

local function requestName(item)
    if item.recipe then
        local r = Professions.recipe(item.recipe)
        if r then
            return r.name, r
        end
    end
    if item.item then
        local name = Professions.itemName(item.item)
        local from = Professions.recipesFor(item.item)[1]
        local r = from and Professions.recipe(from)
        if r then
            return r.name, r
        end

        return name or L["item %s"]:format(tostring(item.item)), nil
    end
    if item.recipe then
        return nameOfSpell(item.recipe, nil), nil
    end

    return "?", nil
end

--- The spell(s) a request asks for: its recipe, else the recipes whose
--- product is its item.
local function requestSpells(item)
    if item.recipe then
        return { item.recipe }
    end

    return item.item and Professions.recipesFor(item.item) or {}
end

--- Every craft request held: { { rid, key, created, requester, player,
--- state, open, prof, recipe, item, qty, mats, tip, note, name, expires,
--- claims = { { crafter, t, mine } }, claimed (we have claimed it), own
--- (asked by the character logged in), account (by one of this account's
--- characters), canMake (this character knows what it asks for) } }; the
--- open ones first, each group newest first.
function Professions.requests()
    local claims = {}
    Config.each("I", function(_, item, rid, crafter)
        if not item.withdrawn then
            claims[rid] = claims[rid] or {}
            local list = claims[rid]
            list[#list + 1] = { crafter = item.by, t = item.t }
        end
    end)

    local me = ns.me()
    local names = accountNames()
    -- What this character knows, looked up once rather than per request.
    local myKnown = me and knownOf(buildIndex(), bare(me)) or nil
    local out = {}
    Config.each("O", function(key, item, rid)
        local name, r = requestName(item)
        local list = claims[rid] or {}
        table.sort(list, function(a, b)
            if a.t ~= b.t then
                return a.t < b.t
            end

            return a.crafter < b.crafter
        end)

        local mineClaim = false
        for _, c in ipairs(list) do
            c.mine = me ~= nil and bare(c.crafter) == bare(me)
            mineClaim = mineClaim or c.mine
        end

        local canMake = false
        if myKnown then
            for _, spell in ipairs(requestSpells(item)) do
                if myKnown[spell] then
                    canMake = true
                    break
                end
            end
        end

        out[#out + 1] = {
            rid = rid, key = key, created = item.created, requester = item.by, player = Alts.playerOf(item.by),
            state = item.state, open = item.state == "o", prof = item.prof or (r and r.prof) or nil,
            recipe = item.recipe, item = item.item, qty = item.qty, mats = item.mats, tip = item.tip, note = item.note,
            name = name, expires = item.created + Config.limits.craftKeep, claims = list, claimed = mineClaim,
            own = me ~= nil and bare(item.by) == bare(me), account = names[bare(item.by)] == true, canMake = canMake,
            t = item.t,
        }
    end)

    table.sort(out, function(a, b)
        if a.open ~= b.open then
            return a.open
        end
        if a.created ~= b.created then
            return a.created > b.created
        end

        return a.rid < b.rid
    end)

    return out
end

--- One request, as requests() gives it, or nil.
function Professions.request(rid)
    for _, v in ipairs(Professions.requests()) do
        if v.rid == rid then
            return v
        end
    end

    return nil
end

--- How many requests this character has open.
function Professions.openCount()
    local n = 0
    for _, v in ipairs(Professions.requests()) do
        if v.open and v.own then
            n = n + 1
        end
    end

    return n
end

--- Ask the guild for something. spec: { recipe and/or item, prof, qty
--- (1), mats ("h" I have them, "n" need them; "n"), tip (gold, 0), note }.
--- cb(ok, why, rid). Returns ok, why, rid. Config refuses a sixth open
--- request.
function Professions.post(spec, cb)
    cb = cb or noop
    local function fail(why)
        cb(false, why)

        return false, why
    end

    local state, whyNot = Professions.readiness()
    if state ~= "ready" then
        return fail(whyNot)
    end
    spec = type(spec) == "table" and spec or {}
    if not spec.recipe and not spec.item then
        return fail(TEXT.NEEDS_ONE)
    end

    local prof = spec.prof
    if not prof and spec.recipe then
        local r = Professions.recipe(spec.recipe)
        prof = r and r.prof or nil
    end
    local item = spec.item
    if not item and spec.recipe then
        local r = Professions.recipe(spec.recipe)
        item = r and r.item or nil
    end

    local rid = Config.newRequest()
    if not rid then
        return fail(TEXT.NO_NAME)
    end

    local ok, why = Config.put(Config.requestKey(rid), {
        state = "o", recipe = spec.recipe, item = item, prof = prof, qty = spec.qty or 1, mats = spec.mats or "n",
        tip = spec.tip or 0, note = spec.note or "",
    })
    cb(ok, why, rid)

    return ok, why, rid
end

--- Mark our request done ("d") or cancelled ("c"): only the character
--- that asked. Returns ok, why.
function Professions.setState(rid, state, cb)
    cb = cb or noop
    local function fail(why)
        cb(false, why)

        return false, why
    end

    if state ~= "d" and state ~= "c" then
        return fail(TEXT.NOT_OPEN)
    end
    local key = Config.requestKey(rid)
    local item = key and Config.item(key)
    if not item then
        return fail(TEXT.NO_REQUEST)
    end
    if item.state ~= "o" then
        return fail(TEXT.NOT_OPEN)
    end

    item.state = state
    local ok, why = Config.put(key, item)
    cb(ok, why)

    return ok, why
end

--- Why we can't say we'll make a request (a view from requests()), or nil.
function Professions.claimBlock(v)
    if not v or not v.open then
        return TEXT.NOT_OPEN
    end
    if v.own then
        return TEXT.OWN_CHAR
    end
    if v.claimed then
        return TEXT.CLAIMED
    end

    -- A request we can tell the recipes of: it has to be one we know.
    local spells = requestSpells(v)
    if #spells > 0 and not v.canMake then
        return TEXT.NOT_LEARNED
    end

    return nil
end

--- "I'll make it": a claim on the request, from this character. Returns
--- ok, why.
function Professions.claim(rid, cb)
    cb = cb or noop
    local function fail(why)
        cb(false, why)

        return false, why
    end

    local state, whyNot = Professions.readiness()
    if state ~= "ready" then
        return fail(whyNot)
    end
    local v = Professions.request(rid)
    if not v then
        return fail(TEXT.NO_REQUEST)
    end
    local why = Professions.claimBlock(v)
    if why then
        return fail(why)
    end

    local ok, reason = Config.put(Config.craftClaimKey(rid, ns.me()), { withdrawn = false })
    cb(ok, reason)

    return ok, reason
end

--- Take our claim back. Returns ok, why.
function Professions.withdraw(rid, cb)
    cb = cb or noop
    local key = ns.me() and Config.craftClaimKey(rid, ns.me())
    local held = key and Config.item(key)
    if not held or held.withdrawn then
        cb(false, TEXT.NO_CLAIM)

        return false, TEXT.NO_CLAIM
    end

    local ok, why = Config.put(key, { withdrawn = true })
    cb(ok, why)

    return ok, why
end

--- The open requests this character can make and has not claimed, newest
--- first (the tab's pill).
function Professions.forMe()
    local out = {}
    for _, v in ipairs(Professions.requests()) do
        if v.open and not v.own and not v.account and v.canMake and not v.claimed then
            out[#out + 1] = v
        end
    end

    return out
end

-- ---------------------------------------------------------------------
-- Notices
-- ---------------------------------------------------------------------

--- Does this client say a craft request or a claim in chat? The
--- A Settings option (nil: yes).
function Professions.noticesOn()
    return not (ns.settings and ns.settings.craftNotices == false)
end

local function short(name)
    return ns.shortName(name) or name
end

local function goldText(tip)
    return tip and tip > 0 and (", " .. L["tip %sg"]:format(tostring(tip))) or ""
end

local function requestNotice(rid, before, after, live)
    if not live or before ~= nil or after.state ~= "o" or not Professions.noticesOn() then
        return
    end

    local me = ns.me()
    if not me or bare(after.by) == bare(me) or accountNames()[bare(after.by)] then
        return
    end

    local knows = false
    for _, spell in ipairs(requestSpells(after)) do
        if Professions.knows(me, spell) then
            knows = true
            break
        end
    end
    if not knows then
        return
    end

    local name = requestName(after)
    local what = after.qty > 1 and (after.qty .. "x " .. name) or name
    ns.print(L["%s asks for %s%s%s. Open the Professions tab to say you'll make it."]:format(short(after.by),
        what, goldText(after.tip), after.mats == "n" and L[", needs the materials"] or ""))
end

local function claimNotice(key, before, after, live)
    if not live or after.withdrawn or (before and not before.withdrawn) or not Professions.noticesOn() then
        return
    end

    local rid = select(2, Config.keyKind(key))
    local request = rid and Config.item(Config.requestKey(rid))
    local me = ns.me()
    if not request or request.state ~= "o" or not me or bare(request.by) ~= bare(me) then
        return
    end

    ns.print(L["%s will make your %s."]:format(short(after.by), (requestName(request))), ns.C.ok)
end

Config.onTaken(function(key, before, after, live)
    local kind, which = Config.keyKind(key)
    if kind == "O" then
        requestNotice(which, before, after, live)
    elseif kind == "I" then
        claimNotice(key, before, after, live)
    end
end)

-- ---------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------

ns.onIfExists("TRADE_SKILL_SHOW", windowEvent)
ns.onIfExists("TRADE_SKILL_LIST_UPDATE", updateWindow)
ns.onIfExists("TRADE_SKILL_DATA_SOURCE_CHANGED", updateWindow)
ns.onIfExists("CRAFT_SHOW", windowEvent)
ns.onIfExists("TRADE_SKILL_CLOSE", closeWindow)
ns.onIfExists("CRAFT_CLOSE", closeWindow)

-- A sparse metadata pass: one character only, no recipe/cooldown scanning.
-- Existing scanned recipe data is copied unchanged; no tombstones from partial APIs.
local function metadataPass()
    if (InCombatLockdown and InCombatLockdown()) or not ns.myGuild() then return false end
    local list = Professions.readProfessions()
    localMetadata = list or localMetadata
    localMetadataAt = GetTime()
    if (ns.NetworkControl and not ns.NetworkControl.canTransfer())
        or not ns.Access.allowed() or not Config.compared() then return false end
    local me = myName()
    if not me then return false end
    local changes = {}
    for _, p in ipairs(list or {}) do
        local held = ownItem(p.prof)
        local old = held and not held.removed and held or nil
        local cap = p.max or (old and old.max)
        -- Do not fabricate a skill cap. Rank-only data is shown from Rankings.
        if cap and cap >= p.skill and (not old or old.skill ~= p.skill or old.max ~= cap) then
            changes[#changes+1] = {Config.professionKey(me,p.prof), {
                skill=p.skill, max=cap, scanned=RecipeData.gathering[p.prof] ~= nil or (old and old.scanned or false),
                known=old and old.known or "", extra=old and old.extra or {},
                cooldowns=old and old.cooldowns or {},
            }}
        end
    end
    if #changes > 0 then return Config.putMany(changes, nil, {urgent=false}) end
    return list ~= nil
end

-- No scheduled profession metadata reads in manual-only mode.

-- No SKILL_LINES_CHANGED or periodic recipe/cooldown polling.
-- The already synchronized profession snapshots stay in Config's
-- SavedVariables cache and are consulted on demand, even when offline.
-- A manual snapshot waiting for the first Config comparison may retry.
ns.onChange(function()
    if dirty and not passTimer and retries < RETRY_TRIES then
        passTimer = true
        ns.Performance.after("Timer Professions manual retry changed", 2, function()
            passTimer = false
            if dirty then runPass("manual") end
        end)
    end
end)

--- For the tests: forget the item names kept this session (in game a
--- name, once seen, never goes).
function Professions.forgetNames()
    names = {}
end

--- For the tests: forget what this session scanned and cached.
function Professions.forget()
    scans, index = {}, nil
    scanRevision = scanRevision + 1
    dirty, retries, passTimer = false, 0, false
    windowStamp = windowStamp + 1
    requested, pending, names = {}, {}, {}
    manualSerial, manualUntil, manualBusy, manualSeen, manualFailures =
        manualSerial + 1, 0, false, {}, 0
end

-- One-shot diagnostics: no polling and no network traffic.
_G.SLASH_INNOPROFDIAG1 = "/innoprofdiag"
SlashCmdList.INNOPROFDIAG = function()
    local T = C_TradeSkillUI
    local function describe(label, v)
        if type(v) ~= "table" or not ns.usable(v) then ns.print(label .. ": brak"); return end
        local keys = {}
        for k,x in pairs(v) do
            if type(k)=="string" and ns.usable(x) and (type(x)=="number" or type(x)=="string" or type(x)=="boolean") then
                keys[#keys+1]=k .. "=" .. tostring(x)
            end
        end
        table.sort(keys); ns.print(label .. ": " .. table.concat(keys, ", "))
    end
    describe("Skill Cooking", C_SkillInfo and call(C_SkillInfo.GetSkillLineInfoByID,185))
    describe("Base", T and call(T.GetBaseProfessionInfo))
    describe("Child", T and call(T.GetChildProfessionInfo))
    describe("Profession Cooking", T and call(T.GetProfessionInfoBySkillLineID,185))
    local all = T and call(T.GetAllRecipeIDs)
    ns.print("RecipeIDs=" .. tostring(type(all)=="table" and #all or 0) .. "; legacy=" .. tostring(call(GetNumTradeSkills)))
    if type(all)=="table" and all[1] then describe("Recipe example", call(T.GetRecipeInfo,all[1])) end
    local name, rank, cap = call(GetTradeSkillLine)
    ns.print("Legacy line: " .. tostring(name) .. " / " .. tostring(rank) .. " / " .. tostring(cap))
end
