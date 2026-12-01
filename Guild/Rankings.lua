-- INNOMINATE / Rankingi Zakonu v1.9.38.1 - persistence patch
-- Independent data collector; GuildHall and MostWantedForever sources were
-- reviewed for API behaviour, but no third-party code or textures are embedded.
-- All values shared over guild chat are self-reported, not authoritative.
local _, ns = ...
local R = {}
ns.Rankings = R

local PREFIX, VERSION = "INNORANK", "R2"
local STAT_QUESTS = 98
local MAX_HK, MAX_SKILL = 50000000, 1000
local SEND_GAP, REANNOUNCE, QUERY_GAP = 180, 5400, 1800
local lastSent, lastQuery, lastPayload, queued = 0, 0, nil, false
local lastQuestPayload, lastQuestSent = nil, 0
local loaded = false
R.dataRevision = 0
local standingsCache -- Only one category's view retained at a time.
local function rankingsChanged()
    R.dataRevision = R.dataRevision + 1
    standingsCache = nil
    if ns.notify then ns.notify("stats") end
end

-- Game skill line IDs (data, not copied code). First 9: primary trades,
-- last three: secondary trades. Primary=up to two professions per character.
-- Profession labels are deliberately English; skill line IDs, not names,
-- identify and score professions. Polish localization only affects display.
R.SKILLS = {
    {171,"Alchemy",true}, {164,"Blacksmithing",true}, {333,"Enchanting",true},
    {202,"Engineering",true}, {182,"Herbalism",true}, {165,"Leatherworking",true},
    {186,"Mining",true}, {393,"Skinning",true}, {197,"Tailoring",true},
    {185,"Cooking",false}, {129,"First Aid",false}, {356,"Fishing",false},
}
local allowed = {}
for _, v in ipairs(R.SKILLS) do allowed[v[1]] = v end
-- Only MAIN crafting professions contribute to either craft ranking.
-- Gathering (Herbalism/Mining/Skinning) and secondary skills (Cooking,
-- First Aid, Fishing) can be displayed, but MUST NOT contribute points.
-- The table is keyed by the game's stable skill-line IDs, not translated names.
local CRAFT_POINTS = {
    [171] = true, -- Alchemy
    [164] = true, -- Blacksmithing
    [333] = true, -- Enchanting
    [202] = true, -- Engineering
    [165] = true, -- Leatherworking
    [197] = true, -- Tailoring
}
R.CRAFT_POINTS = CRAFT_POINTS
local function now() return ns.now and ns.now() or (GetServerTime and GetServerTime()) or time() end
local function valid(n, max)
    if not ns.usable(n) then return nil end
    n = tonumber(n)
    if not n or n ~= n or n < 0 or n > max or n ~= math.floor(n) then return nil end
    return n
end
-- Ranking snapshots live in SavedVariables, independently of the Config
-- sync engine.  Old clients used <internal server>/<guild>, while newer
-- clients use <realm group>/<guild>.  The generic Realms.migrate() migrates
-- db.cache but NOT this table.  Before 1.9.48, an existing ranking under
-- the earlier key was silently invisible after the realm key changed.
-- Only merge keys proven to belong to the same realm/guild, or a key
-- previously observed for this same character GUID in this same guild.
local lastGuildBookKey
local function mergeRankingBooks(dst, src)
    if type(dst) ~= "table" or type(src) ~= "table" or dst == src then return false end
    local changed = false
    for name, incoming in pairs(src) do
        if type(name) == "string" and type(incoming) == "table" then
            local existing = dst[name]
            if type(existing) ~= "table" then
                dst[name] = incoming
                changed = true
            else
                -- HK, World HK, deaths and quests are lifetime counters:
                -- do not replace a larger recorded value with an older one.
                for _, field in ipairs({"hk", "worldHK", "oppositeDeaths", "quests"}) do
                    local n, old = valid(incoming[field], MAX_HK), valid(existing[field], MAX_HK)
                    if n and (old == nil or n > old) then
                        existing[field] = n
                        changed = true
                    end
                end
                local oldFirst, newFirst = valid(existing.firstHK, MAX_HK), valid(incoming.firstHK, MAX_HK)
                if newFirst and (not oldFirst or newFirst < oldFirst) and
                    (not existing.hk or newFirst <= existing.hk) then
                    existing.firstHK = newFirst
                    existing.firstAt = incoming.firstAt or existing.firstAt
                    changed = true
                end
                -- The newer profession snapshot describes the currently
                -- known skill set. Never mix old and new professions.
                local stampOld, stampNew = tonumber(existing.at) or 0, tonumber(incoming.at) or 0
                if type(incoming.skills) == "table" and
                    (type(existing.skills) ~= "table" or stampNew > stampOld) then
                    existing.skills = incoming.skills
                    changed = true
                end
                if stampNew > stampOld then
                    existing.at = stampNew
                    changed = true
                end
                if (tonumber(incoming.questsAt) or 0) > (tonumber(existing.questsAt) or 0) then
                    existing.questsAt = incoming.questsAt
                end
                if incoming.selfReported then existing.selfReported = true end
            end
        end
    end
    return changed
end
local function guildBook()
    if not (ns.db and ns.guildKey) then return nil end
    local key = ns.guildKey()
    if not key then return nil end
    local store = ns.db.innominateRankings
    if type(store) ~= "table" then
        store = {}
        ns.db.innominateRankings = store
    end
    local guild = ns.myGuild and ns.myGuild()
    local guid = ns.myGUID and ns.myGUID()
    local bindings = ns.db.innominateRankingsKeys
    if type(bindings) ~= "table" then
        bindings = {}
        ns.db.innominateRankingsKeys = bindings
    end
    local previous = type(guid) == "string" and bindings[guid] or nil
    local previousKey = type(previous) == "table" and previous.guild == guild and previous.key or nil
    -- An unresolved realm is a temporary condition, not a new guild.
    -- Keep using the previously verified key for this same character.
    if key:sub(1, 10) == "any realm/" and previousKey and
        previousKey:sub(1, 10) ~= "any realm/" then
        key = previousKey
    end
    if type(store[key]) ~= "table" then store[key] = {} end
    local dst = store[key]
    local changed = false
    if previousKey and previousKey ~= key and type(store[previousKey]) == "table" then
        changed = mergeRankingBooks(dst, store[previousKey]) or changed
        -- Keep the old key for rollback; do not risk deleting an old copy.
    end
    -- Migrate only the old per-server keys whose realm classification
    -- matches this exact destination. No cross-faction/realm mixing.
    if lastGuildBookKey ~= key then
        local sources = {}
        for candidate, records in pairs(store) do
            if candidate ~= key and type(records) == "table" and
                ns.Realms and ns.Realms.migratedKey and
                ns.Realms.migratedKey(candidate) == key then
                sources[#sources+1] = candidate
            end
        end
        -- A few Forever sessions learned the real realm only after the
        -- first guild scan. Recover their provisional book ONLY if it has
        -- this very character's roster-confirmed name (not by guild name
        -- alone, which could collide between different realm groups).
        if key:sub(1, 10) ~= "any realm/" and type(guild) == "string" then
            local provisional = "any realm/" .. guild
            local old = store[provisional]
            local self = ns.me and ns.me()
            local verified = self and ns.Store and ns.Store.member and ns.Store.member(self)
            if type(old) == "table" and verified and type(old[verified.name]) == "table" then
                sources[#sources+1] = provisional
            end
        end
        for _, candidate in ipairs(sources) do
            changed = mergeRankingBooks(dst, store[candidate]) or changed
        end
        lastGuildBookKey = key
    end
    if type(guid) == "string" and type(guild) == "string" and guild ~= "" then
        if not previousKey or previousKey ~= key then
            bindings[guid] = {guild = guild, key = key}
        end
    end
    if changed then
        R.dataRevision = R.dataRevision + 1
        standingsCache = nil
    end
    return dst
end
local function memberName(name)
    local m = ns.Store and ns.Store.member and ns.Store.member(name)
    return m and m.name or nil
end
function R.get(name)
    local book = guildBook()
    local canonical = memberName(name)
    return book and canonical and book[canonical] or nil
end
local function ownName()
    local full = ns.me and ns.me()
    return full and memberName(full) or nil
end

-- No claim is made that a client can reconstruct HK earned before its first
-- trustworthy reading; contest baseline is explicitly the first scan.
function R.readHK()
    if type(GetPVPLifetimeStats) ~= "function" then return nil end
    local ok, hk = pcall(GetPVPLifetimeStats)
    return ok and valid(hk, MAX_HK) or nil
end

-- WoW Forever Statistics. GetStatistic expects a STATISTIC ACHIEVEMENT ID,
-- not the old 1551 identifier that v1.5.28 incorrectly used for World HK.
-- Forever statistic: World Honorable Kills = 381;
-- Total deaths from opposite faction = 318.
-- Missing data stays nil, never silently replaced with zero.
local STAT_WORLD_HK, STAT_OPPOSITE_DEATHS = 381, 318
R.STAT_WORLD_HK, R.STAT_OPPOSITE_DEATHS = STAT_WORLD_HK, STAT_OPPOSITE_DEATHS
local function readStatistic(id)
    if type(GetStatistic) ~= "function" then return nil end
    local ok, raw = pcall(GetStatistic, id)
    if not ok or not ns.usable(raw) then return nil end
    if type(raw) == "string" then
        -- Grouped digits in the localized statistics pane may contain commas,
        -- periods or spaces. Treat any other text (like "--") as unavailable.
        raw = raw:gsub("[,%s%.]", "")
        if raw == "" or not raw:match("^%d+$") then return nil end
    end
    return valid(raw, MAX_HK)
end
function R.readQuests()
    return readStatistic(STAT_QUESTS)
end
-- Some Forever UI builds expose the world count as four regional
-- criteria rather than an aggregate. Prefer the aggregate (381) and only
-- use category entries when the API explicitly advertises the criteria.
local function readWorldHK()
    local total = readStatistic(STAT_WORLD_HK)
    if total ~= nil then return total end
    if type(GetAchievementNumCriteria) ~= "function" then return nil end
    local ok, count = pcall(GetAchievementNumCriteria, STAT_WORLD_HK)
    if not ok or type(count) ~= "number" or count < 2 or count > 8 then return nil end
    local sum = 0
    for i=1,count do
        if type(GetStatistic) ~= "function" then return nil end
        local success, value = pcall(GetStatistic, STAT_WORLD_HK, i)
        if not success or not ns.usable(value) then return nil end
        if type(value)=="string" then
            value=value:gsub("[,%s%.]", "")
            if not value:match("^%d+$") then return nil end
        end
        value=valid(value, MAX_HK)
        if value==nil then return nil end
        sum=sum+value
    end
    return valid(sum, MAX_HK)
end
function R.readWorldStats()
    return readWorldHK(), readStatistic(STAT_OPPOSITE_DEATHS)
end

-- Diagnostic is intentionally local: no query to the guild and no fabricated
-- standings. A GM can check the live values with /innominate statpvp.
function R.worldStatsDiagnostic()
    local function rawString(id)
        if type(GetStatistic) ~= "function" then return "API niedostepne" end
        local ok, value = pcall(GetStatistic, id)
        if not ok then return "blad API" end
        if not ns.usable(value) then return "brak danych" end
        return tostring(value)
    end
    local world, deaths = R.readWorldStats()
    local name = ownName()
    local stored = name and R.get(name) or nil
    return "GetStatistic(381)="..rawString(381)..", GetStatistic(318)="..rawString(318)
        .."; odczyt="..(world and tostring(world) or "brak").."/"..(deaths and tostring(deaths) or "brak")
        .."; zapis="..(stored and stored.worldHK and tostring(stored.worldHK) or "brak")
        .."/"..(stored and stored.oppositeDeaths and tostring(stored.oppositeDeaths) or "brak")
end

local function skillInfo(id)
    if not (C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID) then return nil end
    local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, id)
    if ok and type(info) == "table" and not info.isHeader then
        return valid(info.rank, MAX_SKILL)
    end
end
local function readSkillsRaw()
    if not C_SkillInfo then return nil end
    local out, count = {}, 0
    for _, s in ipairs(R.SKILLS) do
        local rank = skillInfo(s[1])
        if rank and rank > 0 then out[s[1]] = rank; count = count + 1 end
    end
    -- On Forever some skill panels require enumeration if the ID query
    -- has not returned entries yet; don't replace known data with emptiness.
    if count == 0 and C_SkillInfo.GetNumSkillLines and C_SkillInfo.GetSkillLineInfo then
        local ok, n = pcall(C_SkillInfo.GetNumSkillLines)
        if ok and ns.usable(n) and type(n) == "number" then
            for index=1, math.min(math.max(0,n), 350) do
                local success, info = pcall(C_SkillInfo.GetSkillLineInfo, index)
                if success and type(info) == "table" and not info.isHeader then
                    local id = valid(info.skillID, 2000)
                    local rank = valid(info.rank, MAX_SKILL)
                    if id and allowed[id] and rank and rank > 0 then
                        if not out[id] then count = count + 1 end
                        out[id] = rank
                    end
                end
            end
        end
    end
    return count > 0 and out or nil
end
-- Reuse the existing ranking timer; roster/skill events must not cause extra scans.
local lastSkillRead, skillOwner, cachedSkills = nil, nil, nil
function R.readSkills()
    local owner = ownName()
    if not owner then return nil end
    if owner ~= skillOwner then
        lastSkillRead, cachedSkills, skillOwner = nil, nil, owner
    end
    if InCombatLockdown and InCombatLockdown() then return cachedSkills end
    local t = GetTime()
    if lastSkillRead and t - lastSkillRead < 2700 then return cachedSkills end
    lastSkillRead = t
    local read = readSkillsRaw()
    if read then cachedSkills = read end
    return cachedSkills
end
local function sameSkills(a,b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for k,v in pairs(a) do if b[k] ~= v then return false end end
    for k,v in pairs(b) do if a[k] ~= v then return false end end
    return true
end
local function skillWire(data)
    local chunks = {}
    for _, s in ipairs(R.SKILLS) do
        local v = data and valid(data[s[1]], MAX_SKILL)
        if v and v > 0 then chunks[#chunks+1] = tostring(s[1]) .. ":" .. tostring(v) end
    end
    return table.concat(chunks, ",")
end
local function parseSkills(raw)
    if type(raw) ~= "string" or #raw > 210 or not raw:match("^[%d:,]*$") then return nil end
    local out = {}
    if raw == "" then return out end
    local seen = 0
    for piece in raw:gmatch("[^,]+") do
        local sid, srank = piece:match("^(%d+):(%d+)$")
        local id, rank = sid and tonumber(sid), srank and tonumber(srank)
        if not id or not allowed[id] or not rank or rank < 1 or rank > MAX_SKILL or out[id] then return nil end
        seen = seen + 1
        if seen > #R.SKILLS then return nil end
        out[id] = rank
    end
    if skillWire(out) ~= raw then return nil end
    return out
end
local function send(msg)
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return false end
    if not ns.Access.allowed() then return false end
    if not ns.myGuild or not ns.myGuild() or ns.settings and ns.settings.rankingsShare == false then return false end
    local fn = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    if not fn then return false end
    local ok, sent = pcall(fn, PREFIX, msg, "GUILD")
    return ok and sent ~= false
end
local function broadcastQuest(rec, force)
    local t=now()
    local quest=rec.quests~=nil and ("QC|"..tostring(rec.quests)) or nil
    if quest and t-lastQuestSent>=SEND_GAP and (force or quest~=lastQuestPayload or t-lastQuestSent>=REANNOUNCE) then
        if send(quest) then lastQuestPayload,lastQuestSent=quest,t end
    end
end
local function broadcast(rec, force)
    if not rec then return false end
    broadcastQuest(rec,force)
    local data = VERSION .. "|" .. (rec.hk ~= nil and tostring(rec.hk) or "-") .. "|"
        .. (rec.firstHK ~= nil and tostring(rec.firstHK) or "-") .. "|"
        .. (rec.worldHK ~= nil and tostring(rec.worldHK) or "-") .. "|"
        .. (rec.oppositeDeaths ~= nil and tostring(rec.oppositeDeaths) or "-") .. "|"
        .. (rec.skills and skillWire(rec.skills) or "")
    if #data > 240 then return false end
    local t = now()
    if t - lastSent < SEND_GAP then return false end
    if not force and lastPayload == data and t - lastSent < REANNOUNCE then return false end
    if send(data) then
        -- Keep pre-1.5.28 clients up to date for their existing HK/craft
        -- leaderboards while new clients receive R2 world statistics.
        local r1 = "R1|" .. (rec.hk ~= nil and tostring(rec.hk) or "-") .. "|"
            .. (rec.firstHK ~= nil and tostring(rec.firstHK) or "-") .. "|"
            .. (rec.skills and skillWire(rec.skills) or "")
        if #r1 <= 240 then send(r1) end
        lastSent, lastPayload = t, data
        return true
    end
    return false
end

function R.refreshProfessionSkills(list)
    local book, name = guildBook(), ownName()
    if not book or not name or type(list) ~= "table" then return false end
    local r = book[name] or {}
    local skills = {}
    if not list.completeNative then
        for id, rank in pairs(r.skills or {}) do skills[id] = rank end
    end
    for _, p in ipairs(list) do
        local id, rank = tonumber(p.prof), tonumber(p.skill)
        if id and rank and rank > 0 and rank <= MAX_SKILL then
            for _, def in ipairs(R.SKILLS) do
                if def[1] == id then skills[id] = rank; break end
            end
        end
    end
    if not sameSkills(skills, r.skills) then
        r.skills, r.at, r.selfReported = skills, now(), true
        book[name] = r
        rankingsChanged()
        broadcast(r, false)
    end
    return true
end

function R.refreshSelf(force)
    if ns.NetworkControl and ns.NetworkControl.sleepBackground() then return false end
    if not ns.Access.allowed() then return false end
    local book, name = guildBook(), ownName()
    if not (book and name) then return false end
    local old = book[name]
    local r = type(old) == "table" and old or {}
    local hk = R.readHK()
    local skills = R.readSkills() -- cached for 45 minutes; no recipe reads
    local worldHK, oppositeDeaths = R.readWorldStats()
    local quests = R.readQuests()
    -- Ignore a transient zero/decrease while the game's PvP stats load.
    -- Honorable kills are cumulative, so a legitimate reading should never fall.
    if hk ~= nil and r.hk ~= nil and hk < r.hk then hk = nil end
    if hk == nil and skills == nil and worldHK == nil and oppositeDeaths == nil
        and quests == nil and not r.skills and r.hk == nil and r.worldHK == nil and r.oppositeDeaths == nil and r.quests == nil then return false end
    local changed = false
    if hk ~= nil then
        -- A new first read is the start of our contest observation.
        -- Zero is accepted only if the current character has no earlier HK.
        if r.firstHK == nil and hk > 0 then r.firstHK, r.firstAt = hk, now(); changed = true end
        if r.hk ~= hk then r.hk = hk; changed = true end
    end
    if worldHK ~= nil and (r.worldHK == nil or worldHK >= r.worldHK) and worldHK ~= r.worldHK then
        r.worldHK, changed = worldHK, true
    end
    if oppositeDeaths ~= nil and (r.oppositeDeaths == nil or oppositeDeaths >= r.oppositeDeaths)
        and oppositeDeaths ~= r.oppositeDeaths then
        r.oppositeDeaths, changed = oppositeDeaths, true
    end
    if quests ~= nil and (r.quests == nil or quests >= r.quests) then
        if quests ~= r.quests then r.quests,changed=quests,true end
        r.questsAt=now()
    end
    if skills and not sameSkills(skills, r.skills) then r.skills, changed = skills, true end
    if changed or not r.at then r.at = now() end
    r.selfReported = true
    book[name] = r
    if changed then rankingsChanged() end
    broadcast(r, force)
    return true
end
local function queue(delay)
    if ns.NetworkControl and ns.NetworkControl.sleepBackground() then return end
    if queued then return end
    queued = true
    if C_Timer and C_Timer.After then
        ns.Performance.after("Timer Rankings:308", delay or 6, function() queued = false; R.refreshSelf(false) end)
    else queued = false end
end

local function receive(sender, msg)
    if msg == "Q" then
        if C_Timer and C_Timer.After then ns.Performance.after("Timer Rankings:314", 7 + math.random(0,65), function() R.refreshSelf(true) end) end
        return
    end
    if type(msg) ~= "string" or #msg > 240 then return end
    local questRaw=msg:match("^QC|(%d+)$")
    if questRaw then
        local quests=valid(questRaw,MAX_HK)
        local book,name=guildBook(),memberName(sender)
        if not quests or not book or not name or name==ownName() then return end
        local r=type(book[name])=="table" and book[name] or {}
        if r.quests~=nil and quests<r.quests then return end
        local changed=r.quests~=quests
        r.quests,r.questsAt,r.selfReported=quests,now(),true
        book[name]=r
        if changed then rankingsChanged() end
        return
    end
    local parts = {}
    for part in (msg .. "|"):gmatch("([^|]*)|") do parts[#parts+1] = part end
    local ver = parts[1]
    if (ver ~= "R1" or #parts ~= 4) and (ver ~= VERSION or #parts ~= 6) then return end
    local hkstr, basestr = parts[2], parts[3]
    local hk = hkstr == "-" and nil or valid(hkstr, MAX_HK)
    local baseline = basestr == "-" and nil or valid(basestr, MAX_HK)
    if hkstr ~= "-" and hk == nil then return end
    if basestr ~= "-" and baseline == nil then return end
    if baseline and (not hk or baseline > hk) then return end
    local worldHK, oppositeDeaths
    if ver == VERSION then
        local wk, deaths = parts[4], parts[5]
        worldHK = wk == "-" and nil or valid(wk, MAX_HK)
        oppositeDeaths = deaths == "-" and nil or valid(deaths, MAX_HK)
        if wk ~= "-" and worldHK == nil then return end
        if deaths ~= "-" and oppositeDeaths == nil then return end
    end
    local skills = parseSkills(parts[ver == VERSION and 6 or 4])
    if not skills then return end
    if hk == nil and worldHK == nil and oppositeDeaths == nil and next(skills) == nil then return end
    local book, name = guildBook(), memberName(sender)
    if not book or not name or name == ownName() then return end
    local old = book[name]
    local r = type(old) == "table" and old or {}
    -- Old R1 clients may still be installed: do not erase R2 statistics
    -- when receiving an older packet or transiently unknown counter.
    local changed = false
    if hk ~= nil and (r.hk == nil or hk >= r.hk) and hk ~= r.hk then r.hk, changed = hk, true end
    if baseline ~= nil and (r.firstHK == nil or baseline < r.firstHK) then r.firstHK, changed = baseline, true end
    if worldHK ~= nil and (r.worldHK == nil or worldHK >= r.worldHK) and worldHK ~= r.worldHK then
        r.worldHK, changed = worldHK, true
    end
    if oppositeDeaths ~= nil and (r.oppositeDeaths == nil or oppositeDeaths >= r.oppositeDeaths)
        and oppositeDeaths ~= r.oppositeDeaths then
        r.oppositeDeaths, changed = oppositeDeaths, true
    end
    if next(skills) ~= nil and not sameSkills(r.skills,skills) then r.skills, changed = skills, true end
    r.at, r.selfReported = now(), true
    book[name] = r
    if changed then rankingsChanged() end
end

ns.onIfExists("CHAT_MSG_ADDON", function(prefix, msg, channel, sender)
    if ns.NetworkControl and not ns.NetworkControl.canReceive() then return end
    if not ns.usable(prefix) or prefix ~= PREFIX
        or not ns.usable(channel) or channel ~= "GUILD"
        or not ns.usable(sender) or not ns.usable(msg) then return end
    if not memberName(sender) then return end
    receive(sender, msg)
end)
local function register()
    local fn = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
    if fn then pcall(fn, PREFIX) end
end
function R.request()
    local t = now()
    if lastQuery > 0 and t - lastQuery < QUERY_GAP then
        return false, "Prosba o odswiezenie najwyzej raz na 30 minut."
    end
    if send("Q") then lastQuery = t; return true, "Wyslano prosbe o aktualizacje rankingow." end
    return false, "Nie mozna teraz wyslac prosby do gildii."
end
function R.setSharing(v)
    if not ns.settings then return end
    ns.settings.rankingsShare = v and true or false
    if v then lastSent = 0; R.refreshSelf(true) end
end
function R.sharing()
    return not (ns.settings and ns.settings.rankingsShare == false)
end

local function rated(v, max) return valid(v, max) or 0 end

-- The shared guild main/alt links require confirmation from both characters.
-- In "Moje postacie", however, this account already knows its characters by
-- GUID, even while the shared link says "waiting for main to log in". Use
-- that *local, GUID-verified* ownership to show one craft entry immediately.
-- Never infer ownership from similar names, guild ranks or other accounts.
local function ownCraftGroup()
    local alts, store = ns.Alts, ns.Store
    if not (alts and alts.mine and alts.myPlayer and store and store.memberByGUID) then
        return nil, nil, nil
    end
    local main = memberName(alts.myPlayer())
    if not main then return nil, nil, nil end
    local mine = alts.mine()
    if type(mine) ~= "table" then return nil, nil, nil end
    -- Require the saved main GUID to match the roster's GUID.
    local mainVerified = false
    for _, c in ipairs(mine) do
        if type(c) == "table" and c.isMain and c.onRoster and type(c.guid) == "string" then
            local m = store.memberByGUID(c.guid)
            if m and m.name == main then mainVerified = true; break end
        end
    end
    if not mainVerified then return nil, nil, nil end
    local owners, names, seen = {}, {}, {}
    for _, c in ipairs(mine) do
        if type(c) == "table" and c.onRoster and type(c.guid) == "string" then
            local m = store.memberByGUID(c.guid)
            if m and m.name and not seen[m.name] then
                -- The roster GUID, not a claimed or merely similar name,
                -- proves this character belongs to this account.
                seen[m.name] = true
                owners[m.name] = main
                names[#names+1] = m.name
            end
        end
    end
    return owners, names, main
end

function R.craftOwner(name, localOwners)
    local canonical = memberName(name) or name
    if localOwners == nil then localOwners = ownCraftGroup() end
    if localOwners and localOwners[canonical] then
        return localOwners[canonical]
    end
    local alts = ns.Alts
    return (alts and alts.playerOf and alts.playerOf(canonical)) or canonical
end

-- One craft profile per player: highest skill for each DISTINCT skill line
-- across the main + verified alts (and this account's GUID-verified alts).
-- The underlying book stays per CHARACTER; PvP and GearScore are unaffected.
function R.craftProfile(name, localOwners, localNames, localMain)
    if localOwners == nil then
        localOwners, localNames, localMain = ownCraftGroup()
    end
    local alts = ns.Alts
    local main = R.craftOwner(name, localOwners)
    local linked = (alts and alts.charactersOf and alts.charactersOf(main)) or {main}
    local chars, seen = {}, {}
    local function include(char)
        local canonical = memberName(char)
        if canonical and not seen[canonical] then
            seen[canonical] = true
            chars[#chars+1] = canonical
        end
    end
    include(main)
    for _, char in ipairs(linked) do include(char) end
    if localNames and main == localMain then
        for _, char in ipairs(localNames) do include(char) end
    end
    -- The main is always shown first, then the other owned characters.
    if #chars > 2 then table.sort(chars, function(a,b)
        if a == main then return true end
        if b == main then return false end
        return a < b
    end) end
    local skills, sources, at, scanned = {}, {}, nil, 0
    for _, char in ipairs(chars) do
        local rec = R.get(char)
        if rec and type(rec.skills) == "table" then
            scanned = scanned + 1
            if type(rec.at) == "number" and (not at or rec.at > at) then at = rec.at end
            for id, rank in pairs(rec.skills) do
                id = tonumber(id)
                rank = valid(rank, MAX_SKILL)
                if id and allowed[id] and rank and rank > 0
                    and (not skills[id] or rank > skills[id]) then
                    skills[id], sources[id] = rank, char
                end
            end
        end
    end
    if scanned == 0 then return nil end
    return { main=main, characters=chars, scanned=scanned, skills=skills, sources=sources, at=at }
end

function R.levelProfile(name, localOwners, localNames, localMain)
    if localOwners == nil then
        localOwners, localNames, localMain = ownCraftGroup()
    end
    local main = R.craftOwner(name, localOwners)
    local alts = ns.Alts
    local linked = (alts and alts.charactersOf and alts.charactersOf(main)) or {main}
    local chars, seen = {}, {}
    local function include(char)
        local canonical = memberName(char)
        if canonical and not seen[canonical] then
            seen[canonical] = true
            chars[#chars+1] = canonical
        end
    end
    include(main)
    for _, char in ipairs(linked) do include(char) end
    if localNames and main == localMain then
        for _, char in ipairs(localNames) do include(char) end
    end
    if #chars > 2 then table.sort(chars, function(a,b)
        if a == main then return true end
        if b == main then return false end
        return a < b
    end) end
    local total, counted, members = 0, 0, {}
    for _, char in ipairs(chars) do
        local m = ns.Store and ns.Store.member and ns.Store.member(char) or nil
        local level = m and tonumber(m.level) or nil
        if level and level > 0 then
            total = total + level
            counted = counted + 1
            members[#members+1] = { name = char, level = level, class = m.class, zone = m.zone, online = m.online }
        end
    end
    if counted == 0 then return nil end
    return { main=main, characters=chars, counted=counted, members=members, totalLevel=total, at=nil }
end

-- All PvP rankings are PER PLAYER, never per alt. Scores are computed
-- from the same verified main/alt grouping used by Craft / Dziedzictwo.
-- Missing snapshots are not silently taken as zero; the number of read
-- characters is displayed in the tooltip. Deaths=0 and WorldHK>0 is INF.
function R.pvpProfile(name, category, mode, localOwners, localNames, localMain)
    local base = R.levelProfile(name, localOwners, localNames, localMain)
    if not base then return nil end
    local kills, deaths, scanned, at, members = 0, 0, 0, nil, {}
    for _, char in ipairs(base.characters) do
        local r = R.get(char)
        if r then
            local k, d
            if category == "pvp" then
                if mode == "contest" then
                    if r.hk ~= nil and r.firstHK ~= nil then k = math.max(0,r.hk-r.firstHK) end
                else
                    k = r.hk
                end
            else
                k = r.worldHK
                if category == "kd" then d = r.oppositeDeaths end
            end
            -- A K/D ratio must sum kills and deaths across the SAME
            -- measured characters to avoid misleading partial ratios.
            if k ~= nil and (category ~= "kd" or d ~= nil) then
                kills = kills + k
                if d ~= nil then deaths = deaths + d end
                scanned = scanned + 1
                members[#members+1] = {name=char, kills=k, deaths=d}
                if type(r.at)=="number" and (at == nil or r.at>at) then at=r.at end
            end
        end
    end
    if scanned == 0 then return nil end
    local score = kills
    if category == "kd" then
        score = deaths == 0 and (kills > 0 and math.huge or 0) or (kills/deaths)
    end
    return {main=base.main, characters=base.characters, scanned=scanned,
        members=members, kills=kills, deaths=deaths, value=score, at=at}
end

function R.questProfile(name, localOwners, localNames, localMain)
    local base=R.levelProfile(name,localOwners,localNames,localMain)
    if not base then return nil end
    local total,scanned,at,members=0,0,nil,{}
    for _,char in ipairs(base.characters) do
        local r=R.get(char)
        local value=r and valid(r.quests,MAX_HK)
        if value~=nil then
            total=total+value; scanned=scanned+1
            members[#members+1]={name=char,quests=value}
            if type(r.questsAt)=="number" and (not at or r.questsAt>at) then at=r.questsAt end
        end
    end
    if scanned==0 then return nil end
    return {main=base.main,characters=base.characters,scanned=scanned,members=members,value=total,at=at}
end
function R.displayValue(category, value, profile)
    if category == "kd" then
        if profile and profile.deaths == 0 and profile.kills > 0 then return "INF" end
        return string.format("%.2f", tonumber(value) or 0)
    end
    return tostring(value or 0)
end

function R.craftScore(record, mode)
    local skills = record and record.skills
    if type(skills) ~= "table" then return nil end
    local crafting, total = {}, 0
    -- Score only actual main crafting skills from this character + verified alts.
    -- "Total" and "Contest" MUST use the exact same allowlist, so the
    -- alternate leaderboard cannot accidentally reward gathering professions.
    for _, s in ipairs(R.SKILLS) do
        local id = s[1]
        if CRAFT_POINTS[id] then
            local rank = rated(skills[id], MAX_SKILL)
            if rank > 0 then
                crafting[#crafting+1] = rank
                total = total + rank
            end
        end
    end
    if mode == "total" then return total > 0 and total or nil end
    table.sort(crafting, function(a,b) return a > b end)
    if #crafting == 0 then return nil end
    local first, second = crafting[1], crafting[2] or 0
    local score = first + second
    -- Contest: first two highest craft skills always count.
    -- Once both reach 300, count the next distinct craft profession;
    -- continue only while each extra one also reaches 300. Skills gathered
    -- by linked alts follow the same rule and duplicates are already merged
    -- by R.craftProfile (highest rank of each skill ID per player).
    if first >= 300 and second >= 300 then
        for i=3, #crafting do
            local v = crafting[i]
            score = score + v
            if v < 300 then break end
        end
    end
    return score
end
function R.value(name, category, mode)
    if category == "gs" then
        local data = ns.GS and ns.GS.get and ns.GS.get(name)
        return data and valid(data.score, 10000) or nil, data and data.at or nil
    end
    if category == "craft" then
        local profile = R.craftProfile(name)
        return profile and R.craftScore(profile, mode) or nil, profile and profile.at or nil
    elseif category == "legacy" then
        local profile = R.levelProfile(name)
        return profile and profile.totalLevel or nil, profile and profile.at or nil
    end
    if category == "quests" then
        local profile=R.questProfile(name)
        return profile and profile.value, profile and profile.at
    end
    local r = R.get(name)
    if not r then return nil end
    if category == "pvp" then
        if r.hk == nil then return nil end
        if mode == "contest" then
            if r.firstHK == nil then return nil end
            return math.max(0, r.hk - r.firstHK), r.at
        end
        return r.hk, r.at
    end
end
function R.standings(category, mode, checkpoint)
    local rows = {}
    if not ns.Store then return rows end
    local nowTime = GetTime()
    local rosterVersion = ns.Store.rosterRevision and ns.Store.rosterRevision() or 0
    local configVersion = ns.Config and ns.Config.performanceRevision and ns.Config.performanceRevision() or 0
    local gsVersion = ns.GS and ns.GS.dataRevision or 0
    local guildKey = ns.guildKey and ns.guildKey() or nil
    if standingsCache and standingsCache.guildKey == guildKey
        and standingsCache.category == category and standingsCache.mode == mode
        and standingsCache.rosterVersion == rosterVersion
        and standingsCache.configVersion == configVersion
        and standingsCache.rankVersion == R.dataRevision
        and standingsCache.gsVersion == gsVersion
        and nowTime - standingsCache.at < 12 then
        return standingsCache.rows
    end
    local seenPlayers = {}
    -- One lookup per refresh, not one per guild member.
    local localOwners, localNames, localMain
    if category == "craft" or category == "legacy" or category == "pvp" or category == "world" or category == "kd" or category == "quests" then
        localOwners, localNames, localMain = ownCraftGroup()
        -- false prevents repeatedly rebuilding the local GUID index for every roster entry.
        if localOwners == nil then localOwners = false end
    end
    for _, m in ipairs(ns.Store.members()) do
        if checkpoint then checkpoint() end
        if category == "craft" or category == "legacy" or category == "pvp" or category == "world" or category == "kd" or category == "quests" then
            local player = R.craftOwner(m.name, localOwners)
            -- Show ONE row for the main and all its owned characters.
            if not seenPlayers[player] then
                seenPlayers[player] = true
                local profile, value
                if category == "craft" then
                    profile = R.craftProfile(player, localOwners, localNames, localMain)
                    value = profile and R.craftScore(profile, mode)
                elseif category == "legacy" then
                    profile = R.levelProfile(player, localOwners, localNames, localMain)
                    value = profile and profile.totalLevel
                elseif category == "quests" then
                    profile = R.questProfile(player,localOwners,localNames,localMain)
                    value = profile and profile.value
                else
                    profile = R.pvpProfile(player, category, mode, localOwners, localNames, localMain)
                    value = profile and profile.value
                end
                if value ~= nil and (value > 0 or category == "kd" or category == "quests") then
                    rows[#rows+1] = {
                        name = player,
                        member = ns.Store.member(player) or m,
                        value = value,
                        at = profile.at,
                        profile = profile,
                    }
                end
            end
        else
            -- PvP and GS remain per character; a main and an alt are
            -- separate combat/gear records, even if craft is shared.
            local value, at = R.value(m.name, category, mode)
            if value and value > 0 then
                rows[#rows+1] = { name=m.name, member=m, value=value, at=at }
            end
        end
    end
    if checkpoint then checkpoint() end
    table.sort(rows, function(a,b)
        if a.value ~= b.value then return a.value > b.value end
        return a.name < b.name
    end)
    if checkpoint then checkpoint() end
    local place = 0
    for i, row in ipairs(rows) do
        if i == 1 or row.value ~= rows[i-1].value then place = i end
        row.place = place
    end
    standingsCache = { guildKey = guildKey, category = category, mode = mode,
        rosterVersion = rosterVersion, configVersion = configVersion,
        rankVersion = R.dataRevision, gsVersion = gsVersion,
        at = nowTime, rows = rows }
    return rows
end
function R.detail(tip, name, category, mode)
    local profile = category == "craft" and R.craftProfile(name)
        or (category == "legacy" and R.levelProfile(name))
        or (category == "quests" and R.questProfile(name))
        or ((category == "pvp" or category == "world" or category == "kd")
            and R.pvpProfile(name, category, mode)) or nil
    local r = profile or R.get(name)
    if not r then return end
    if category == "quests" then
        tip:AddLine("Main: "..ns.Store.bare(r.main),0.96,0.80,0.38)
        tip:AddLine("Odczytane postacie: "..r.scanned.." / "..#r.characters,0.64,0.83,0.70)
        for _,c in ipairs(r.members) do tip:AddLine(ns.Store.bare(c.name)..": "..c.quests.." questow",0.84,0.86,0.71) end
        if r.scanned<#r.characters then tip:AddLine("Wynik czesciowy: nie wszystkie alty maja odczyt.",1,0.55,0.25,true) end
    elseif category == "pvp" or category == "world" or category == "kd" then
        tip:AddLine("Main: "..ns.Store.bare(r.main), 0.96,0.80,0.38)
        tip:AddLine("Odczytane postacie: "..r.scanned.." / "..#r.characters, 0.64,0.83,0.70)
        for _, c in ipairs(r.members) do
            local value = ns.Store.bare(c.name)..": "..tostring(c.kills)
            if category == "kd" then value = value.." World HK / "..tostring(c.deaths).." deaths"
            elseif category == "world" then value = value.." World HK"
            else value = value.." HK" end
            tip:AddLine(value,0.84,0.86,0.71)
        end
        if category == "kd" then
            tip:AddLine("Lacznie "..r.kills.." World HK / "..r.deaths.." deaths",0.99,0.84,0.51)
        end
        if r.scanned < #r.characters then tip:AddLine("Wynik czesciowy: nie wszystkie alty maja odczyt.",1,0.55,0.25,true) end
    elseif category == "craft" and type(r.skills) == "table" then
        tip:AddLine("Rzemioslo gracza: "..ns.Store.bare(r.main), 0.96,0.80,0.38)
        tip:AddLine("Postaci z odczytem: "..r.scanned.." / "..#r.characters,0.64,0.83,0.70)
        if r.scanned < #r.characters then
            tip:AddLine("Wynik czesciowy - nie wszystkie postacie maja zapis profesji.",1,0.55,0.25,true)
        end
        tip:AddLine("Odczyt postaci nie gwarantuje wykrycia kazdej profesji.",0.66,0.75,0.64,true)
        for _, s in ipairs(R.SKILLS) do
            local skill = r.skills[s[1]]
            if skill then
                local src = r.sources and r.sources[s[1]]
                local counted = CRAFT_POINTS[s[1]]
                local label = s[2]..": "..skill..(src and " ("..ns.Store.bare(src)..")" or "")
                if not counted then label = label.." [niepunktowane]" end
                if counted then
                    tip:AddLine(label, 0.96,0.83,0.52)
                else
                    tip:AddLine(label, 0.56,0.62,0.58)
                end
            end
        end
        tip:AddLine("Punktowane: Alchemy, Blacksmithing, Enchanting, Engineering, Leatherworking, Tailoring.", 0.83,0.74,0.49,true)
        tip:AddLine("Zbieractwo i profesje poboczne sa wylaczone z obu rankingow.", 0.66,0.75,0.64,true)
        tip:AddLine("Kazda profesja liczona raz - najwyzszy poziom ze wszystkich altow.",0.66,0.75,0.64,true)
    elseif category == "legacy" and type(r.members) == "table" then
        tip:AddLine("Laczny poziom gracza: "..ns.Store.bare(r.main), 0.96,0.80,0.38)
        tip:AddLine("Postaci w rankingu: "..r.counted.." / "..#r.characters, 0.64,0.83,0.70)
        for _, info in ipairs(r.members) do
            local label = ns.Store.bare(info.name)..": "..tostring(info.level).." lvl"
            if info.online then
                tip:AddLine(label.." [online]", 0.86,0.89,0.74)
            else
                tip:AddLine(label, 0.86,0.89,0.74)
            end
        end
        tip:AddLine("Suma obejmuje maina i potwierdzone alty w gildii.", 0.66,0.75,0.64, true)
    end
    if r.at then tip:AddLine("Ostatni zapis: "..math.floor(math.max(0,now()-r.at)/3600).." godz. temu",0.58,0.67,0.61) end
    if category ~= "legacy" then
        tip:AddLine("Wynik raportowany przez addon gracza; wymaga weryfikacji przy nagrodach.",0.6,0.65,0.63,true)
    end
end
ns.onReady(function()
    loaded = true
    register()
    if C_Timer and C_Timer.After then ns.Performance.after("Timer Rankings:818", 12 + math.random(0,85), function() R.refreshSelf(true) end) end
    if C_Timer and C_Timer.NewTicker then ns.Performance.ticker("Timer Rankings:819", 900, function() R.refreshSelf(false) end) end
end)
ns.onIfExists("GUILD_ROSTER_UPDATE", function() queue(8) end)
-- Profession reads are intentionally not triggered by skill-up events.
ns.onIfExists("PLAYER_PVP_KILLS_CHANGED", function() queue(6) end)
-- Quest turn-ins only read one counter, never rescan professions or PvP.
local questQueued=false
ns.onIfExists("QUEST_TURNED_IN",function()
    if ns.NetworkControl and ns.NetworkControl.sleepBackground() then return end
    if questQueued or not loaded or not (C_Timer and C_Timer.After) then return end
    questQueued=true
    ns.Performance.after("Timer Rankings:830", 15,function()
        questQueued=false
        if not ns.Access.allowed() then return end
        local book,name=guildBook(),ownName()
        local quests=R.readQuests()
        if not book or not name or quests==nil then return end
        local r=type(book[name])=="table" and book[name] or {}
        if r.quests~=nil and quests<r.quests then return end
        local changed=r.quests~=quests
        r.quests,r.questsAt,r.selfReported=quests,now(),true
        book[name]=r
        if changed then rankingsChanged() end
        broadcastQuest(r,false)
    end)
end)
ns.onIfExists("PLAYER_ENTERING_WORLD", function() if loaded then queue(10) end end)

ns.UI.command("rankingi", function(rest)
    local x = (rest or ""):lower():match("^%s*(.-)%s*$")
    if x == "off" then R.setSharing(false); ns.print("Udostepnianie rankingow wylaczone.")
    elseif x == "on" then R.setSharing(true); ns.print("Udostepnianie rankingow wlaczone.")
    elseif x == "sync" then local _, msg = R.request(); ns.print(msg)
    elseif x == "statpvp" or x == "diagnostyka" then
        R.refreshSelf(true)
        ns.print("PvP: "..R.worldStatsDiagnostic())
    elseif x == "alty" or x == "alts" then
        local a = ns.Alts and ns.Alts.linkStats and ns.Alts.linkStats()
        if a then
            ns.print(("Rankingi/alty: %d potwierdzonych altow, %d oczekujacych, %d rekordow L, %d mainow.")
                :format(a.confirmedAlts, a.pendingAlts, a.claims, a.mains))
            if a.confirmedAlts == 0 then
                ns.print("Brak potwierdzonych linkow innych graczy: nie mozna bezpiecznie sumowac ich poziomow. Wymagane ogloszenie powiazan z obu postaci.")
            end
        end
    elseif x == "statquests" then
        local q=R.readQuests()
        ns.print("Questy (statystyka 98): "..(q~=nil and tostring(q) or "brak danych"))
        R.refreshSelf(true)
    else ns.UI.open("rankings") end
end)
