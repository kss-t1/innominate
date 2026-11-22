--[=[---------------------------------------------------------------------
  Alts — whose characters are whose: this account's own list, and the
  guild's shared, two-sided alt links.

  THIS ACCOUNT'S CHARACTERS

  SavedVariables are per WoW account, so every character of the account
  reads and writes one file: ns.db.characters (ForeverGuild.lua) is
  the account's own list of its characters, and ns.db.mains which of them
  is the main in each guild, decided once and changed only by "Make main"
  (Alts.setMain). Local, and it needs no link: Alts.mine() and
  Alts.myPlayer() read it, so a raid alert or a signup knows this
  account's characters before anyone else's client could. In the guild
  we are in that list takes in, too, every character of the account the
  roster has by GUID though it hasn't logged in on 2.0 yet (known by
  name alone from 1.x): the main may be one of them.

  THE GUILD'S LINKS

  What the guild sees is each character's own alt link, Config's L item
  L:<name without realm>, which only that character may write:

    { name = its full name, guid, main = its main's name without realm
      (its own, on a main), alts = { names without realm } (on a main
      only), t, by }

  Nobody can claim another player's character, because a link takes both
  ends. C is an alt of M (Alts.linked) only when

    C ~= M, L:C.main == M, L:M.main == M, C is in L:M.alts,
    and both are on the roster.

  A link whose GUID isn't the one the roster has under its name counts
  for nothing: the character that wrote it is gone (deleted, or renamed)
  and its name may be someone else's now. Nor does a new character that
  takes a freed name inherit the old one's list of alts.

  A change of main therefore settles as each character logs in again;
  Alts.mine() says which character it waits for. Two WoW licences are two
  files, and so two players: nothing links them.

  PUBLISHING

  A character publishes its link once this session's first compare has
  had its answers (Config.compared) and its own roster row has been read
  (Store.selfRead: its full name and its place in the account's list are
  known), which covers joining the guild mid-session; again whenever this
  account's main or its list of characters in the guild changes; and
  after a remove all (Config.onReset), which wipes links with the rest.
  An alt's says its main. A main's lists the alts: this account's
  characters in the guild that are on the roster, together with those its
  own link already lists that still name it as main and are on the
  roster, so the main logging in on a second computer (with another copy
  of the list) never shrinks it. At most 20, by name. An unchanged link
  is not sent again.

  READING

  Alts.playerOf(name) is the player a character is: its main when linked,
  else itself. Views that keep player names (lineup places, the marks of
  a final, the attendance summary) fold them through it when they are
  read, never only when written, so a link that settles later, or a Make
  main, folds the old ones too.

  Alts.linked(alt, main), Alts.mainOf(name) (the main when linked, else
  nil), Alts.isAlt(name), Alts.charactersOf(player) (the main, then its
  linked alts by name), Alts.mine() (this account's characters in this
  guild: { guid, name, class, level, isMain, linked, here, onRoster,
  waiting }; waiting is the character that has to log in for its link to
  settle), Alts.myPlayer() (this account's main here, by name, from the
  local list; ns.me() when there is none), Alts.setMain(guid, cb).
  Names come back as this client's roster spells them.
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local Alts = {}
ns.Alts = Alts

-- An English key: returned as it is, translated where it is shown (L[why]).
local NOT_MINE = ns.Lkey("That isn't one of your characters in this guild.")

local index         -- { claim, alts } read off the L items; nil until asked for again
local indexFor      -- the guild key it was read for
local published = {}    -- guild key -> what was published there this session (wanted's signature)

local function noop() end

local function bare(name)
    return ns.Store.bare(name)
end

--- The links are read again next time: an L item, the roster or the
--- guild may have changed.
local function forget()
    index = nil
end

--- The links as the shared copy holds them: claim[character] = the main
--- its link names; alts[main] = the set its link lists (mains only).
--- Names without realm.
local function links()
    local gk = ns.guildKey()
    if index and indexFor == gk then
        return index
    end

    local claim, alts = {}, {}
    local Config = ns.Config
    if Config and Config.each then
        Config.each("L", function(_, item, which)
            -- Another character's GUID under that name: not its link (see
            -- the header).
            local m = item.guid and ns.Store.member(item.name)
            if m and m.guid and m.guid ~= item.guid then
                return
            end

            claim[which] = item.main
            if item.main == which then
                local set = {}
                for _, a in ipairs(item.alts or {}) do
                    set[a] = true
                end
                alts[which] = set
            end
        end)
    end

    index, indexFor = { claim = claim, alts = alts }, gk

    return index
end

local function onRoster(name)
    return ns.Store.member(name) ~= nil
end

--- Is alt linked to main (names without realm)? Both ends, both on the
--- roster (the header's rule).
local function linkedBare(alt, main, ix)
    if type(alt) ~= "string" or type(main) ~= "string" or alt == main then
        return false
    end

    local set = ix.alts[main]

    return ix.claim[alt] == main and ix.claim[main] == main and set ~= nil and set[alt] == true
        and onRoster(alt) and onRoster(main)
end

--- Is alt an alt of main, as the guild's links say (both ends agreeing)?
function Alts.linked(alt, main)
    if type(alt) ~= "string" or type(main) ~= "string" then
        return false
    end

    return linkedBare(bare(alt), bare(main), links())
end

--- The main of a linked alt, as the roster spells it; nil for a main, a
--- character not linked, or anything that isn't a name.
function Alts.mainOf(name)
    if type(name) ~= "string" then
        return nil
    end

    local ix = links()
    local c = bare(name)
    local m = ix.claim[c]
    if m and linkedBare(c, m, ix) then
        return ns.Store.canonical(m)
    end

    return nil
end

function Alts.isAlt(name)
    return Alts.mainOf(name) ~= nil
end

--- The player a character is: its main when linked, else itself (as the
--- roster spells it, a name without realm made a full one).
function Alts.playerOf(name)
    if type(name) ~= "string" then
        return name
    end

    return Alts.mainOf(name) or ns.Store.canonical(name)
end

--- A player's characters: the main first, then its linked alts by name.
--- A character no link joins to anyone is its own one character.
function Alts.charactersOf(player)
    if type(player) ~= "string" then
        return {}
    end

    local main = Alts.playerOf(player)
    local m = bare(main)
    local ix = links()

    local list = {}
    for a in pairs(ix.alts[m] or {}) do
        if linkedBare(a, m, ix) then
            list[#list + 1] = ns.Store.canonical(a)
        end
    end
    table.sort(list)
    table.insert(list, 1, main)

    return list
end

-- ---------------------------------------------------------------------
-- This account's characters (local)
-- ---------------------------------------------------------------------

--- One of this account's characters as the roster has it now (by GUID,
--- which survives a rename), else as the account last saw it; and
--- whether it is on the roster. A roster row by that name but with
--- another GUID is someone else's character now (ours was renamed or
--- deleted): not ours.
local function nameOf(c)
    local Store = ns.Store
    local m = c.guid and Store.memberByGUID(c.guid)
    if m then
        return m.name, true
    end

    local named = Store.member(c.name)
    if named and (named.guid == nil or named.guid == c.guid) then
        return named.name, true
    end

    return c.name, false
end

--- This account's characters in guild gk: those last read there (the
--- local list, ns.myCharacters), and, in the guild we are in, every other
--- character of the account the roster has by GUID: one known by name
--- alone from 1.x (selfNames), which has not logged in on 2.0 yet, or
--- one last read in another guild. ns.mainGUID weighs those too, so the
--- main is always among them. { guid, name, class, level, guildKey,
--- seen }, by name then GUID.
local function ours(gk)
    local list = ns.myCharacters(gk)
    local db = ns.db
    if gk == nil or gk ~= ns.guildKey() or not (db and type(db.characters) == "table") then
        return list
    end

    local have = {}
    for _, c in ipairs(list) do
        have[c.guid] = true
    end
    local added = false
    for guid, c in pairs(db.characters) do
        local m = type(guid) == "string" and not have[guid] and type(c) == "table" and ns.Store.memberByGUID(guid)
        if m then
            added = true
            list[#list + 1] = {
                guid = guid, name = m.name, class = m.class or c.class, level = m.level or c.level, guildKey = gk,
                seen = c.seen,
            }
        end
    end
    if added then
        table.sort(list, function(a, b)
            if a.name ~= b.name then
                return a.name < b.name
            end

            return a.guid < b.guid
        end)
    end

    return list
end

--- This account's main in a guild: its GUID and name (see nameOf), or nil.
local function accountMain(gk)
    local guid = ns.mainGUID(gk)
    local list = ns.db and ns.db.characters
    local c = guid and type(list) == "table" and list[guid]
    if type(c) ~= "table" or type(c.name) ~= "string" then
        return nil
    end

    return guid, (nameOf({ guid = guid, name = c.name }))
end

--- This account's characters in this guild (the local list), the main
--- first, then by name: { guid, name, class, level, isMain, linked (its
--- link with the main has settled; the main's own link says it is main),
--- here (the character logged in now), onRoster, waiting (the
--- character that has to log in for the link to settle, or nil) }.
function Alts.mine()
    local out = {}
    local gk = ns.guildKey()
    if not gk then
        return out
    end

    local mainGUID, mainName = accountMain(gk)
    local m = mainName and bare(mainName)
    local here = ns.myGUID()
    local ix = links()

    for _, c in ipairs(ours(gk)) do
        local name, listed = nameOf(c)
        local b = bare(name)
        local e = {
            guid = c.guid, name = name, class = c.class, level = c.level, isMain = c.guid == mainGUID,
            here = c.guid == here, onRoster = listed, linked = false,
        }

        if e.isMain then
            e.linked = ix.claim[b] == b and listed
            if ix.claim[b] ~= b then
                e.waiting = name
            end
        elseif m then
            e.linked = linkedBare(b, m, ix)
            if not e.linked then
                local set = ix.alts[m]
                if ix.claim[b] ~= m then
                    e.waiting = name
                elseif ix.claim[m] ~= m or not (set and set[b]) then
                    e.waiting = mainName
                end
            end
        end

        out[#out + 1] = e
    end

    table.sort(out, function(a, b)
        if a.isMain ~= b.isMain then
            return a.isMain
        end
        if a.name ~= b.name then
            return a.name < b.name
        end

        return a.guid < b.guid
    end)

    return out
end

--- This account's player here: its main's full name, from the local
--- list (so it works before any link has settled); ns.me() while the
--- account has no character known in this guild.
function Alts.myPlayer()
    local gk = ns.guildKey()
    if gk then
        local _, name = accountMain(gk)
        if name then
            return name
        end
    end

    return ns.me()
end

--- "Make main": one of this account's characters in this guild becomes
--- its main. Local at once; this character's link says so as soon as it
--- may publish (the others' when each logs in). cb(ok, why).
function Alts.setMain(guid, cb)
    cb = cb or noop

    if not ns.setMainGUID(guid) then
        cb(false, NOT_MINE)

        return false, NOT_MINE
    end

    forget()
    Alts.check()
    cb(true)

    return true
end

-- ---------------------------------------------------------------------
-- Publishing our own link
-- ---------------------------------------------------------------------

--- What our link would rest on now, as a signature (the guild, this
--- character, the main, the rest of the account's characters there on
--- the roster), whether we are the main, the main's name, and the
--- others' names without realm; nil while any of it is unknown.
local function wanted()
    local Store, gk, me, guid = ns.Store, ns.guildKey(), ns.me(), ns.myGUID()
    if not (gk and guid and me and Store.member(me)) then
        return nil
    end

    local mainGUID, mainName = accountMain(gk)
    if not mainGUID then
        return nil
    end

    local guids, names = {}, {}
    for _, c in ipairs(ours(gk)) do
        local name, listed = nameOf(c)
        if listed and c.guid ~= guid then
            guids[#guids + 1] = c.guid
            names[#names + 1] = bare(name)
        end
    end
    table.sort(guids)

    return table.concat({ gk, guid, mainGUID, table.concat(guids, ",") }, "|"), mainGUID == guid, mainName, names
end

--- Our link: on an alt, its main; on the main, the alts (see the header).
local function linkItem(isMain, mainName, names)
    local me, guid = ns.me(), ns.myGUID()
    if not isMain then
        return { guid = guid, main = bare(mainName) }
    end

    local mine = bare(me)
    local set = {}
    for _, n in ipairs(names) do
        set[n] = true
    end

    -- Alts our link already lists, from another computer of this account:
    -- kept while they still name us and are in the guild. Only from a link
    -- of this character (its GUID ours), never one an earlier holder of
    -- the name left behind.
    local Config = ns.Config
    local held = Config.item(Config.linkKey(me))
    if held and held.main == mine and (held.guid == nil or held.guid == guid) then
        local ix = links()
        for _, a in ipairs(held.alts or {}) do
            if ix.claim[a] == mine and onRoster(a) then
                set[a] = true
            end
        end
    end

    local alts = {}
    for n in pairs(set) do
        alts[#alts + 1] = n
    end
    table.sort(alts)

    return { guid = guid, main = mine, alts = alts }
end

--- Publish our link if one of the moments in the header has come (and
--- the gate is open). True if a link was put (or found unchanged).
function Alts.check()
    local Config, Store = ns.Config, ns.Store
    if not (Config and Config.compared and Config.compared() and Store.selfRead()) then
        return false
    end

    local sig, isMain, mainName, names = wanted()
    local gk = ns.guildKey()
    if not sig or published[gk] == sig then
        return false
    end

    local ok = Config.put(Config.linkKey(ns.me()), linkItem(isMain, mainName, names))
    forget()
    if ok then
        published[gk] = sig
    end

    return ok and true or false
end

-- ---------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------

local Config = ns.Config
if Config and Config.onTaken then
    Config.onTaken(function(key)
        if type(key) == "string" and key:sub(1, 2) == "L:" then
            forget()
        end
    end)
end

-- A remove all takes every link: ours goes out again.
if Config and Config.onReset then
    Config.onReset(function()
        published = {}
        forget()
        Alts.check()
    end)
end

-- The roster, the copy or the account's list may have changed.
ns.onChange(function()
    forget()
    Alts.check()
end)
