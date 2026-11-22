--[=[---------------------------------------------------------------------
  Realms — every question about servers, in one place.

  On WoW: Forever the realm a player picks (PvP, PvE, RP, RP-PvP) is
  several internal servers joined together, named like "CAMWOW US1 Realm
  2 PvP", "CAMWOW US1 Realm 4 PvP", "CAMWOW US2 Realm 6 PvP"
  (GetNormalizedRealmName gives them without spaces:
  "CAMWOWUS1Realm2PvP"). One guild has members on several of them, and
  the GUILD addon channel carries messages between them all. Seen in
  game on 2026-10-03: two guildmates whose clients said ClassicBetaPvP2
  and ClassicBetaPvP were on two servers of the beta's one realm, not two
  spellings of one server.

  The game hands a client a name WITHOUT the server when the character is
  on that client's own server (roster rows, message senders), and as
  "Name-Server" otherwise; ns.fullName completes a bare name with this
  client's own server (ns.realm()). Both stay exactly as they are: they
  are what tells two characters of the same name on two servers apart,
  and what a whisper or an invite needs (ns.addressName).

  WHICH SERVERS BELONG TOGETHER (Realms.ruleset, Realms.sameGroup)

  The forevercommunity.org rule (the site's armory-realms.ts), read off
  the server's name: the ruleset in its own words ("RP PvP" or "RPPvP"
  before "RP", "RP" before "PvP", then "Hardcore", then "PvE" or
  "Normal"), else from the realm number, 1 to 8: odd PvE, even PvP; and
  of one region (Realms.region: the US clusters together, Oceania's
  apart). A name that is not "... Realm <number> ..." says nothing (the beta's
  ClassicBetaPvP2). For those a guild is the signal: a guild is always
  on one realm, so every server its roster shows is one group, and names
  that differ only by a number at the end are taken as one realm's
  servers.

  THE SAME CHARACTER (Realms.canonical, Realms.key, Realms.same)

  Realms.canonical(name) is the name as this client's roster has it (a
  full name exactly, else one spelt with the server written another way,
  else, when only one member has that name, by the name alone).
  Realms.key(name) is how a name goes into anything every client must
  key alike (Config's keys, compare buckets): the name without its
  server, or with it when two members of the guild share the name on two
  servers. Realms.same(a, b) is "the same character", by key. Names
  inside items (lineups, attendance, loot recipients) stay without a
  server: a name two members share stays ambiguous there.

  WHAT IS PER GUILD, WHAT IS PER SERVER

  Realms.guildKey(guild, server) keys this account's saved data for a
  guild: by the realm (the group), never the internal server, so an
  account's characters on two servers of one guild share it ("PvP
  realms/Guild"; "any realm/Guild" for a server whose name says nothing).
  Realms.migrate moves what older versions saved under "<server>/<guild>"
  into it at load, merging, never dropping.

  Layers are per realm too (Realms.worldKey): a guild spanning servers,
  whose addon channel reaches all of them, is on connected servers that
  share one world, and the layer keys come from creature GUIDs, so two
  servers' facts cannot be mistaken for each other. What stays per server
  is a name's own server: completing a bare name, addressing a whisper or
  an invite.
-----------------------------------------------------------------------]=]

local _, ns = ...

local Realms = {}
ns.Realms = Realms

-- The site's rulesets, and how the key of a guild's saved data names them.
local LABELS = { pvp = "PvP", pve = "PvE", rp = "RP", rppvp = "RP-PvP", hardcore = "Hardcore" }
Realms.LABELS = LABELS

-- The group of a server whose name says nothing (the beta's).
local ANY = "any realm"

-- ---------------------------------------------------------------------
-- Server names
-- ---------------------------------------------------------------------

--- A server's name as compared: no spaces, hyphens, underscores or
--- apostrophes, any case.
function Realms.fold(server)
    if type(server) ~= "string" then
        return nil
    end

    return (server:gsub("[%s%-_']", "")):lower()
end

--- The words of a server's name, spaces put back where a compact name
--- ("CAMWOWUS1Realm2PvP") ran them together: around "Realm" and wherever
--- letters meet digits. Lowercase.
local function wordsOf(server)
    local s = server:gsub("[%-_]+", " ")
    s = s:gsub("[Rr][Ee][Aa][Ll][Mm]", " %0 ")
    s = s:gsub("(%a)(%d)", "%1 %2")
    s = s:gsub("(%d)(%a)", "%1 %2")

    local out = {}
    for w in s:lower():gmatch("%S+") do
        out[#out + 1] = w
    end

    return out
end

--- The ruleset a server's name says ("pvp", "pve", "rp", "rppvp" or
--- "hardcore"), or nil: one that is not "... Realm <number> ...", or one
--- whose ruleset neither its words nor its number (1 to 8) say.
function Realms.ruleset(server)
    if type(server) ~= "string" or server == "" then
        return nil
    end

    local words = wordsOf(server)
    local has, number = {}, nil
    for i, w in ipairs(words) do
        has[w] = true
        if w == "realm" and not number and words[i + 1] and words[i + 1]:match("^%d%d?%d?$") then
            number = tonumber(words[i + 1])
        end
        if w == "rp" and words[i + 1] == "pvp" then
            has.rppvp = true
        end
    end

    if not number then
        return nil
    end

    if has.rppvp then
        return "rppvp"
    elseif has.rp or has.roleplay then
        return "rp"
    elseif has.pvp then
        return "pvp"
    elseif has.hardcore then
        return "hardcore"
    elseif has.pve or has.normal then
        return "pve"
    elseif number >= 1 and number <= 8 then
        return number % 2 == 0 and "pvp" or "pve"
    end

    return nil
end

--- The region of a server's cluster: the letters of the word before
--- "Realm" ("us" for "CAMWOW US1 Realm 2 PvP", "au" for "CAMWOW AU1 Realm
--- 2 PvP"), "us" when the name has no cluster. The site lists Oceania's
--- servers apart (its oceania flag), so they are not taken as connected
--- to the US ones; guilds span the US1 and US2 clusters.
function Realms.region(server)
    if type(server) ~= "string" then
        return "us"
    end

    local words = wordsOf(server)
    for i, w in ipairs(words) do
        if w == "realm" and i >= 3 and words[i - 1]:match("^%d+$") then
            local letters = words[i - 2]:match("(%a%a)$")
            return letters or "us"
        end
    end

    return "us"
end

-- Both remembered per server name (false: the name says no ruleset):
-- a name always says the same, and every split into words is garbage.
do
    local function remembered(fn)
        local memo = {}

        return function(server)
            if type(server) ~= "string" then
                return fn(server)
            end

            local v = memo[server]
            if v == nil then
                v = fn(server)
                memo[server] = v == nil and false or v
            end

            return v or nil
        end
    end

    Realms.ruleset = remembered(Realms.ruleset)
    Realms.region  = remembered(Realms.region)
end

-- ---------------------------------------------------------------------
-- The roster's view: names and the servers the guild is on
-- ---------------------------------------------------------------------

local byName   = {}    -- full name -> true, as the roster has it
local byBare   = {}    -- name without server -> full name, or false when two share it
local byFolded = {}    -- name without server .. "-" .. folded server -> full name
local servers  = {}    -- folded server -> as the roster spells it
local sharedSig = ""   -- the names two members share, sorted: to tell a change
local ready    = false -- a roster with anyone on it has been read
local listeners = {}

-- For /fg comms: names two members share, and roster rows left out
-- because another row already had their full name (the game handing two
-- members of one name without their servers).
Realms.stats = { shared = 0, duplicates = 0 }

--- A name without its server: "Malietho Solin-CAMWOWUS1Realm2PvP" ->
--- "Malietho Solin" (a server's name, as the game writes it after a
--- name, has no hyphen).
function Realms.bare(name)
    if type(name) ~= "string" then
        return name
    end

    return name:match("^(.-)%-[^%-]+$") or name
end

--- The server part of a full name, or nil for a name without one.
function Realms.serverOf(name)
    return type(name) == "string" and name:match("^.-%-([^%-]+)$") or nil
end

--- Run fn() whenever the set of names two members share changes (Config
--- keys those by name and server, so it moves them).
function Realms.onShared(fn)
    listeners[#listeners + 1] = fn
end

--- Has a roster with anyone on it been read? Until then nobody is known
--- to share a name, and nothing keyed by Realms.key may be moved by it.
function Realms.ready()
    return ready
end

--- Take a roster read: map is full name -> anything (Store's members by
--- name). True if the names two members share changed. The listeners
--- hear that, and the first read with anyone on it (what was keyed
--- before it waited for it). An empty read (out of a guild, or the
--- roster cleared) forgets the names but tells nobody: it says nothing
--- about who shares a name.
function Realms.index(map)
    if next(map) == nil then
        byName, byBare, byFolded, servers = {}, {}, {}, {}
        Realms.stats.shared = 0
        ready = false

        return false
    end

    local names, bares, folded, seen = {}, {}, {}, {}

    for full in pairs(map) do
        names[full] = true

        local b = Realms.bare(full)
        bares[b] = (bares[b] == nil) and full or false

        local server = Realms.serverOf(full)
        if server then
            folded[b .. "-" .. Realms.fold(server)] = full
            seen[Realms.fold(server)] = server
        end
    end

    local shared = {}
    for b, full in pairs(bares) do
        if full == false then
            shared[#shared + 1] = b
        end
    end
    table.sort(shared)

    byName, byBare, byFolded, servers = names, bares, folded, seen
    Realms.stats.shared = #shared

    local sig, first = table.concat(shared, "\031"), not ready
    ready = true
    local changed = sig ~= sharedSig
    if not changed and not first then
        return false
    end

    sharedSig = sig
    for _, fn in ipairs(listeners) do
        fn()
    end

    return changed
end

--- A roster row's full name. As the game hands it: bare means our own
--- server, unless the row's GUID ("Player-<server id>-...") is one the
--- roster shows with another server's name. ids is what learnIds made of
--- this read's rows.
function Realms.rowName(raw, guid, ids)
    if type(raw) ~= "string" or raw == "" then
        return nil
    end

    if not raw:find("-", 1, true) and ids and type(guid) == "string" then
        local id = guid:match("^Player%-(%d+)%-")
        local server = id and ids[id]
        if server and server ~= ns.realm() then
            return raw .. "-" .. server
        end
    end

    return ns.fullName(raw)
end

--- Which server each GUID's server id is, from the rows that name their
--- server, and our own: { [id] = server }, an id two servers claim left out.
function Realms.learnIds(rows)
    local ids, clash = {}, {}

    local function learn(guid, server)
        local id = type(guid) == "string" and guid:match("^Player%-(%d+)%-")
        if not id or not server or clash[id] then
            return
        end
        if ids[id] and ids[id] ~= server then
            ids[id], clash[id] = nil, true
            return
        end
        ids[id] = server
    end

    -- Only rows that name their server teach anything: a bare row may be
    -- another server's handed without it (the capture of 2026-10-03), and
    -- taking it for ours would make its id a clash and unusable.
    learn(ns.myGUID and ns.myGUID(), ns.realm())
    for _, r in ipairs(rows) do
        if type(r.name) == "string" and Realms.serverOf(r.name) then
            learn(r.guid, Realms.serverOf(r.name))
        end
    end

    return ids
end

--- Is a name two members of the guild share (on two servers)?
function Realms.shared(name)
    return byBare[Realms.bare(name)] == false
end

--- The name as this client's roster has it: the full name if a member
--- has it; the member whose server is spelt another way ("CAMWOW US1
--- Realm 2 PvP" for "CAMWOWUS1Realm2PvP"); else, while only one member
--- has the name, that member. Anything else as it came, completed with
--- our own server.
function Realms.canonical(name)
    local full = ns.fullName(name)
    if not full then
        return full
    end

    if byName[full] then
        return full
    end

    local b, server = Realms.bare(full), Realms.serverOf(full)
    local spelt = server and byFolded[b .. "-" .. Realms.fold(server)]
    if spelt then
        return spelt
    end

    local hit = byBare[b]
    if hit then
        return hit
    end

    return full
end

--- How a name goes into a key every client builds alike: without its
--- server, or, when two members share the name, as the roster has it,
--- server and all. A shared name that came without a server stays
--- without: completing it with our own server would key it as our
--- server's namesake here and as another's on a client elsewhere.
function Realms.key(name)
    if type(name) ~= "string" then
        return name
    end

    local b = Realms.bare(name)
    if byBare[b] ~= false or b == name then
        return b
    end

    return Realms.canonical(name)
end

--- Is this full name a member on the roster now, its server spelt any
--- way? (Not matched by the name alone.)
function Realms.onRoster(name)
    if type(name) ~= "string" then
        return false
    end
    if byName[name] then
        return true
    end

    local server = Realms.serverOf(name)

    return server ~= nil and byFolded[Realms.bare(name) .. "-" .. Realms.fold(server)] ~= nil
end

--- The same character? Whatever server spelling each name has; two
--- members who share a name on two servers are not.
function Realms.same(a, b)
    return type(a) == "string" and type(b) == "string" and Realms.key(a) == Realms.key(b)
end

--- Does who, the name part of a key, name this character? Its key now,
--- or the name alone as keys had it before two members shared it.
function Realms.fits(name, who)
    return type(name) == "string" and type(who) == "string"
        and (who == Realms.key(name) or who == Realms.bare(name))
end

-- ---------------------------------------------------------------------
-- Groups
-- ---------------------------------------------------------------------

--- The servers this client knows are its guild's: every server its roster
--- shows, and its own (folded -> as spelt).
function Realms.guildServers()
    local out = {}
    for k, v in pairs(servers) do
        out[k] = v
    end

    local own = ns.realm()
    if own and own ~= "" then
        out[Realms.fold(own)] = own
    end

    return out
end

--- Are two servers of one realm? By their names' rulesets when both say
--- one; else both on our guild's roster (a guild is on one realm), or the
--- same name but for a number at the end (the beta's ClassicBetaPvP and
--- ClassicBetaPvP2).
function Realms.sameGroup(a, b)
    local fa, fb = Realms.fold(a), Realms.fold(b)
    if not fa or not fb or fa == "" or fb == "" then
        return false
    end
    if fa == fb then
        return true
    end

    local ra, rb = Realms.ruleset(a), Realms.ruleset(b)
    if ra and rb then
        return ra == rb and Realms.region(a) == Realms.region(b)
    end

    local ours = Realms.guildServers()
    if ours[fa] and ours[fb] then
        return true
    end

    return not ra and not rb and (fa:gsub("%d+$", "")) == (fb:gsub("%d+$", ""))
end

--- A server's realm as shown: "PvP", "RP-PvP", ..., or "?" when its name
--- says nothing.
function Realms.label(server)
    local r = Realms.ruleset(server)

    return r and LABELS[r] or "?"
end

--- What a server's realm is called in the keys of saved data: "PvP
--- realms" (in another region than the US, its letters first: "AU PvP
--- realms"), or nil when its name says nothing.
--- Remembered per server name (false: says nothing): the name never
--- changes what it says, and the key is asked for thousands of times a
--- refresh (1.4.1; working it out each time made most of the addon's
--- garbage).
local labelMemo = {}

local function groupLabel(server)
    if type(server) ~= "string" then
        return nil
    end

    local known = labelMemo[server]
    if known ~= nil then
        return known or nil
    end

    local label = false
    local r = Realms.ruleset(server)
    if r then
        local region = Realms.region(server)
        label = (region ~= "us" and (region:upper() .. " ") or "") .. LABELS[r] .. " realms"
    end
    labelMemo[server] = label

    return label or nil
end

-- Keys made, by server then guild: the same string every time, made once.
local keyMemo = {}

--- The key of this account's saved data for a guild (on server, which
--- defaults to ours): the same on every server of its realm.
function Realms.guildKey(guild, server)
    if type(guild) ~= "string" or guild == "" then
        return nil
    end

    server = server or ns.realm()
    local byGuild = type(server) == "string" and keyMemo[server]
    if byGuild and byGuild[guild] then
        return byGuild[guild]
    end

    local key = (groupLabel(server) or ANY) .. "/" .. guild
    if type(server) == "string" then
        byGuild = byGuild or {}
        keyMemo[server] = byGuild
        byGuild[guild] = key
    end

    return key
end

--- The key a layer graph is saved under, before its faction: the realm
--- ("PvP realms"), or the server itself when its name says nothing.
function Realms.worldKey(server)
    server = server or ns.realm()

    return groupLabel(server) or server
end

-- ---------------------------------------------------------------------
-- Saved data from older versions: per server, merged into per realm
-- ---------------------------------------------------------------------

--- The key a "<server>/<guild>" key of an older version becomes, or nil
--- for one that is already a realm's (its first part has a space).
function Realms.migratedKey(key)
    if type(key) ~= "string" then
        return nil
    end

    local server, guild = key:match("^([^/%s]+)/(.+)$")
    if not server then
        return nil
    end

    return Realms.guildKey(guild, server)
end

local function stamp(item)
    return type(item) == "table" and tonumber(item.t) or 0
end

--- A list ({ a, b, ... }) rather than a map keyed by ids or names.
local function isList(t)
    return t[1] ~= nil
end

--- Copy into dst what src has and dst lacks, and the same, all the way
--- down, for maps both have. dst wins where both have a value. Two lists
--- are never merged place by place (place 1 of one has nothing to do
--- with place 1 of the other): dst's stands, and mergeEntry joins the
--- lists it knows.
local function mergeInto(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then
            dst[k] = v
        elseif type(dst[k]) == "table" and type(v) == "table" and not isList(dst[k]) and not isList(v) then
            mergeInto(dst[k], v)
        end
    end
end

--- Loot's pending trade checks ({ { sid, ref, item, to, ... } }) of two
--- copies: all of both, each check once.
local function joinFlags(dst, src)
    local have = {}
    for _, f in ipairs(dst) do
        if type(f) == "table" then
            have[tostring(f.sid) .. "\0" .. tostring(f.ref)] = true
        end
    end
    for _, f in ipairs(src) do
        local k = type(f) == "table" and (tostring(f.sid) .. "\0" .. tostring(f.ref))
        if k and not have[k] then
            have[k] = true
            dst[#dst + 1] = f
        end
    end
end

--- Two saved copies of one guild's data made one: Config's items newest
--- by stamp (a compare puts right anything the guild holds newer), the
--- loot record's trade checks joined, every other table merged.
local function mergeEntry(dst, src)
    for field, v in pairs(src) do
        local d = dst[field]
        if d == nil then
            dst[field] = v
        elseif field == "shared" and type(d) == "table" and type(v) == "table" then
            for key, item in pairs(v) do
                if d[key] == nil or stamp(item) > stamp(d[key]) then
                    d[key] = item
                end
            end
        elseif type(d) == "table" and type(v) == "table" then
            if field == "loot" and type(d.flags) == "table" and type(v.flags) == "table" then
                joinFlags(d.flags, v.flags)
            end
            mergeInto(d, v)
        end
    end
end

--- The old keys of a table, sorted, each with its new key.
local function oldKeys(t)
    local out = {}
    for key in pairs(t) do
        local new = Realms.migratedKey(key)
        if new then
            out[#out + 1] = { old = key, new = new }
        end
    end
    table.sort(out, function(a, b) return a.old < b.old end)

    return out
end

-- The guilds whose mains on two servers were made one this load: realm
-- key -> the main kept (its GUID).
Realms.merged = {}

--- Of two characters (by GUID), the better main: a higher level, then
--- seen first, as ns.mainGUID weighs them.
local function betterMain(chars, a, b)
    local ca, cb = type(chars[a]) == "table" and chars[a] or {}, type(chars[b]) == "table" and chars[b] or {}
    local la, lb = tonumber(ca.level) or 0, tonumber(cb.level) or 0
    if la ~= lb then
        return la > lb and a or b
    end

    local sa, sb = tonumber(ca.seen) or math.huge, tonumber(cb.seen) or math.huge

    return sb < sa and b or a
end

--- Move everything an older version saved per server ("<server>/<guild>")
--- to the realm's key ("PvP realms/<guild>"): the guild's saved copies,
--- this account's characters and its mains, the last character on. Two
--- servers' copies of one guild are merged, never dropped. True if
--- anything moved.
function Realms.migrate(db)
    if type(db) ~= "table" then
        return false
    end

    local moved = false

    if type(db.cache) == "table" then
        for _, k in ipairs(oldKeys(db.cache)) do
            local src = db.cache[k.old]
            db.cache[k.old] = nil
            if type(src) == "table" then
                local dst = db.cache[k.new]
                if type(dst) == "table" then
                    mergeEntry(dst, src)
                else
                    db.cache[k.new] = src
                end
            end
            moved = true
        end
    end

    local chars = type(db.characters) == "table" and db.characters or {}
    for _, c in pairs(chars) do
        local new = type(c) == "table" and Realms.migratedKey(c.guildKey)
        if new then
            c.guildKey = new
            moved = true
        end
    end

    -- Two servers' mains for one guild: the one of the server this
    -- character is on (what the guild has been seeing from here), else
    -- the better by level. Either may have been a "Make main", so the
    -- player is told which was kept (Realms.merged, at login).
    if type(db.mains) == "table" then
        local here = {}
        for _, k in ipairs(oldKeys(db.mains)) do
            local guid, have = db.mains[k.old], db.mains[k.new]
            db.mains[k.old] = nil
            if type(guid) == "string" then
                local mine = Realms.fold(k.old:match("^([^/]+)/")) == Realms.fold(ns.realm and ns.realm() or nil)
                local keep = guid
                if type(have) == "string" and have ~= guid then
                    if here[k.new] then
                        keep = have
                    elseif not mine then
                        keep = betterMain(chars, have, guid)
                    end
                    Realms.merged[k.new] = keep
                end
                db.mains[k.new] = keep
                here[k.new] = here[k.new] or mine
            end
            moved = true
        end
    end

    if type(db.lastOn) == "table" then
        for _, k in ipairs(oldKeys(db.lastOn)) do
            if db.lastOn[k.new] == nil then
                db.lastOn[k.new] = db.lastOn[k.old]
            end
            db.lastOn[k.old] = nil
            moved = true
        end
    end

    return moved
end

-- After ForeverGuild.lua's own ADDON_LOADED, which makes ns.db.
ns.on("ADDON_LOADED", function(name)
    if name == ns.ADDON_NAME and ns.db then
        Realms.migrate(ns.db)
    end
end)

-- Once, at the login that merged them: which main was kept, so that a
-- player whose "Make main" was on the other server can make it again.
ns.onReady(function()
    local keys = {}
    for key in pairs(Realms.merged) do
        keys[#keys + 1] = key
    end
    table.sort(keys)

    local chars = ns.db and type(ns.db.characters) == "table" and ns.db.characters or {}
    for _, key in ipairs(keys) do
        local c = chars[Realms.merged[key]]
        local name = type(c) == "table" and type(c.name) == "string" and c.name or Realms.merged[key]
        ns.print(ns.L["Your mains on two servers of one realm were made one: %s is your main in %s now. Use \"Make main\" to choose another."]:format(name, key))
    end
    Realms.merged = {}
end)
