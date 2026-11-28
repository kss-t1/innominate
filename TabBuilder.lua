--[[---------------------------------------------------------------------
  TabBuilder — the Raid Builder tab: a board of raid teams. Create them,
  name and size them, show or hide them, drag players onto them, and
  export them for the website.

  ONE STORE, ONE SAVE

  A raid team is one item in the guild's shared copy (Config.lua): its
  name, size, visibility and members together. Saving is instant, here,
  and the addon passes it on to everyone running it. Nobody else has to
  be online. Save writes every team that changed in one commit (one
  message every client takes whole, Config.setGroups). A team Config
  refuses (more members than places, a new one with no number free)
  stays in the draft; and so does the team a player moves to it from,
  so a move is never half saved (the player off every team). The teams
  such a Save did write start the draft afresh, as storage has them.

  WHY A DRAFT

  Nothing is saved while the builder works. Every drop and every click
  edits a draft, a copy of the stored data, and Save turns the
  difference into one item per raid team that changed. A team with
  changes Save would send has a gold dot on its card.

  THREE COPIES

  The draft, the base (storage as it was when the draft was taken) and
  storage as it is now. An edit is the draft differing from the base; a
  save is due where an edited thing still differs from storage. What the
  builder never touched is never written, even if storage has moved on
  since: Save keeps another builder's change to a team, or to who is on
  it, that this builder left alone, rather than putting the old value
  back. For members that is per member and team: a team's saved list
  is storage's list now plus this builder's own adds, less its own
  removes, never the draft's whole list, which would quietly take off
  someone another builder put on meanwhile. A move from one team to
  another is a remove and an add, nothing more.

  The draft follows storage (is rebuilt from it) whenever nothing is
  unsaved, so an idle builder always sees the latest saved teams. Once
  edited it holds still; if storage moves underneath it anyway (another
  builder saved), it says so.

  NUMBERS

  + New team takes the lowest number with no team in the draft or in
  storage. A deleted team's number is free at once: its delete is an
  item every client keeps, so no stale copy can bring the old team
  back. A new team whose number is taken by the time it is saved
  (another builder made one there meanwhile) moves to one still free,
  its members with it, instead of overwriting what is there. Numbers are
  for the wire; the board shows teams by name, A to Z (the owner's rule
  for every list of raid teams), the number breaking a tie.

  LOADED FIRST

  A first install holds nothing until the guild has answered its first
  compare (Config.synced). A draft taken before then would show every
  team empty, so until then the board does not open.

  "Unsaved" is computed, not flagged: there are unsaved edits exactly
  when Save would change something. Undoing an edit by hand, or another
  builder saving the same change, makes it clean again.

  THE BOARD (2.0)

  Left, the roster: a role filter, a search box and "Hide players
  already on a team" (on any team, in the draft), then the list. Right,
  the board: a scrollable grid of team cards, two columns at the
  window's smallest and three once a third fits. A card is compact (the
  name, filled/size, T/H/D pills, a "Hidden" badge, the gold dot); one
  card at a time is open, the board's whole width, with its players by
  role and its editor (name, size, visible, delete). A click on a card's
  header opens it, or closes it again. "+ New team" is the last card.

  Drag a player from the roster onto a card to add them, from one card
  onto another to move them, from a card back onto the roster to take
  them off. Every drop edits the draft (B.add, B.remove). A card that
  already holds the player takes no drop, nor does one scrolled out of
  the board's view (DragDrop's clip). The board scrolls by itself while
  the cursor is near its top or bottom. 1.x's clicks still work: a click
  on a roster row puts them on the open team, a click on one of its
  players takes them off.

  Both lists start each member's row with their role icon, in a column
  of its own (S.ROLE_COLUMN, as in every list of members): a member with
  no role leaves it empty, and their name still starts where everyone
  else's does.

  The model is ns.Builder, apart from the widgets, so it can be tested
  without a window and so the Raid Groups tab can open a team here.
-----------------------------------------------------------------------]]

local _, ns = ...
local L = ns.L

local S = ns.Skin
local UI = ns.UI  -- Explicit local; PPM on team headers must not access nil global UI.

local B = {}
ns.Builder = B

local MAX_GROUPS   = 10
local DEFAULT_SIZE = 20
local MAX_SIZE     = 40
local SIZES        = { 10, 20, 25, 40 }

-- Keys (docs/localization.md): each is looked up with L[...] where it is
-- used, in the language of the moment.
local NO_NUMBER  = ns.Lkey("No raid group number is free: all nine are in use.")
local MOVED      = ns.Lkey("Raid group number %d was taken since you started: Save puts %s on %d instead.")
local STUCK      = ns.Lkey("%s wasn't saved: its number, %d, was taken since you started, and no other is free.")
local OVERFULL   = ns.Lkey("%s has %d members for %d places: Save refuses it until you take some off or raise its size.")
local HELD_WARN  = ns.Lkey("%s waits for %s: %s moves from one to the other, so Save keeps both until %s can be saved.")
local HELD       = ns.Lkey("%s wasn't saved: %s moves from it to %s, which wasn't.")

local EMPTY = {}

-- The draft: { cfg = { groups = { [id] = { id, name, size, visible } } },
-- members = { [fullName] = { [groupId] = true } } }. nil until the tab
-- first needs it.
local draft
-- Storage when the draft was taken, in the same shape: { groups,
-- members }. What the builder has edited is what differs.
local base
-- The same, as one string, to notice storage moving.
local baseSig
-- The open team (1.x's selected group): the card shown open on the board.
local selectedId
-- The builder closed every card: no team opens by itself until one is
-- clicked (or made, or asked for from Raid Groups).
local closed = false
-- A team to bring into the board's view on its next draw.
local reveal
-- Saves finish at once (Config answers before it returns); the view
-- still asks, so it reads the same as before a save.
local saving = false
-- The last Save / Export message, already coloured.
local status
-- Why + New team made nothing, until the next edit.
local slotNote

-- Per-client, persisted history of the last five planner changes. This is
-- deliberately a LOCAL editing trail: it does not claim to be a server log.
local historyMuted = false
local function addHistory(action, text, name, from, to)
    if historyMuted or not ns.settings then return end
    local list = ns.settings.builderRecent
    if type(list) ~= "table" then list = {}; ns.settings.builderRecent = list end
    table.insert(list, 1, { at = ns.now and ns.now() or time(), action=action,
        text=text, name=name, from=from, to=to })
    while #list > 5 do table.remove(list) end
end

function B.recent()
    return (ns.settings and ns.settings.builderRecent) or {}
end

--- Has this client heard the guild's copy (or waited long enough to know
--- there is none)? Before that, every team looks empty.
local function loaded()
    return ns.Config.synced()
end

--- The guild's raid teams as this client holds them. Our own saves are
--- in it at once: Config applies a change here before passing it on.
local function storedConfig()
    return ns.Config.get()
end

-- ---------------------------------------------------------------------
-- Sets and signatures
-- ---------------------------------------------------------------------

local function copySet(set)
    local out = {}
    for k in pairs(set or EMPTY) do
        out[k] = true
    end

    return out
end

local function sameSet(a, b)
    a, b = a or EMPTY, b or EMPTY
    for k in pairs(a) do
        if not b[k] then
            return false
        end
    end
    for k in pairs(b) do
        if not a[k] then
            return false
        end
    end

    return true
end

local function copySets(sets)
    local out = {}
    for name, set in pairs(sets) do
        out[name] = copySet(set)
    end

    return out
end

local function countOf(set)
    local n = 0
    for _ in pairs(set or EMPTY) do
        n = n + 1
    end

    return n
end

local function defOf(g)
    return g and { id = g.id, name = g.name, size = g.size, visible = g.visible and true or false } or nil
end

local function defsOf(groups)
    local out = {}
    for id, g in pairs(groups or EMPTY) do
        out[id] = defOf(g)
    end

    return out
end

--- Two group definitions (either may be nil) that would be saved alike.
local function sameDef(a, b, id)
    if not a or not b then
        return a == b
    end

    local clean = ns.Store.cleanGroupName

    return a.size == b.size
        and (a.visible and true or false) == (b.visible and true or false)
        and clean(a.name, id) == clean(b.name, id)
end

local function joinAnd(list)
    if #list <= 1 then
        return list[1] or ""
    end

    return L["%s and %s"]:format(table.concat(list, ", ", 1, #list - 1), list[#list])
end

local function redraw()
    if ns.UI and ns.UI.refresh then
        ns.UI.refresh()
    end
end

--- Member -> set of group ids, from the groups' own member lists.
local function setsOf(groups)
    local sets = {}

    for id, g in pairs(groups or EMPTY) do
        for name in pairs(g.members or EMPTY) do
            local set = sets[name] or {}
            sets[name] = set
            set[id] = true
        end
    end

    return sets
end

--- One string standing for group definitions plus who is on them.
local function signature(groups, sets)
    local clean = ns.Store.cleanGroupName
    local parts = {}

    for id = 1, MAX_GROUPS do
        local g = groups and groups[id]
        if g then
            parts[#parts + 1] = ("%d=%d,%s,%s"):format(id, g.size, g.visible and "v" or "h", clean(g.name, id))
        end
    end

    local names = {}
    for name, set in pairs(sets) do
        if next(set) then
            names[#names + 1] = name
        end
    end
    table.sort(names)

    for _, name in ipairs(names) do
        local ids = {}
        for id = 1, MAX_GROUPS do
            if sets[name][id] then
                ids[#ids + 1] = id
            end
        end
        parts[#parts + 1] = name .. "=" .. table.concat(ids)
    end

    return table.concat(parts, "\n")
end

local function storedSignature()
    local groups = storedConfig().groups

    return signature(groups, setsOf(groups))
end

-- ---------------------------------------------------------------------
-- A to Z
-- ---------------------------------------------------------------------

--- A team's name as the A-to-Z rule compares it: case-folded (Store.fold,
--- the same fold Store.groups sorts by).
local function folded(name)
    local fold = ns.Store.fold
    name = type(name) == "string" and name or ""

    return fold and fold(name) or name:lower()
end

--- The ids of these teams ({ [id] = { name, ... } }) by name A to Z, the
--- id breaking a tie: the owner's rule for every list of raid teams.
local function idsAZ(groups)
    local ids = {}
    for id in pairs(groups or EMPTY) do
        ids[#ids + 1] = id
    end

    table.sort(ids, function(a, b)
        local x, y = folded(groups[a].name), folded(groups[b].name)
        if x ~= y then
            return x < y
        end

        return a < b
    end)

    return ids
end

--- The first team A to Z: the one the board opens by itself.
local function firstGroup()
    return idsAZ(draft.cfg.groups)[1]
end

local function keepSelection()
    if selectedId and draft.cfg.groups[selectedId] then
        return
    end

    selectedId = (not closed) and firstGroup() or nil
end

-- ---------------------------------------------------------------------
-- Raid group numbers
-- ---------------------------------------------------------------------

--- The lowest number with no group in claimed or in storage, or nil.
local function freeSlot(claimed, stored)
    for id = 1, MAX_GROUPS do
        if not claimed[id] and not stored[id] then
            return id
        end
    end

    return nil
end

--- The numbers this draft holds a group on.
local function draftIds()
    local out = {}
    for id in pairs(draft.cfg.groups) do
        out[id] = true
    end

    return out
end

--- Groups this draft made whose number storage has given to something
--- else since + New team picked it. Each gets the lowest number still
--- free (to), or to = nil when none is. { { from, to, name } }, by from.
local function clashes()
    local out = {}
    if not draft then
        return out
    end

    local stored  = storedConfig().groups
    local claimed = draftIds()

    for id = 1, MAX_GROUPS do
        local g = draft.cfg.groups[id]
        if g and not base.groups[id] and stored[id] then
            local to = freeSlot(claimed, stored)
            if to then
                claimed[to] = true
            end
            out[#out + 1] = { from = id, to = to, name = g.name }
        end
    end

    return out
end

--- Move a group of this draft's making to another number, with the
--- members this builder put on it.
local function moveGroup(from, to)
    local g = draft.cfg.groups[from]
    draft.cfg.groups[from] = nil

    g.id = to
    if g.name == "Group " .. from then
        g.name = "Group " .. to
    end
    draft.cfg.groups[to] = g

    for _, set in pairs(draft.members) do
        if set[from] then
            set[from] = nil
            set[to] = true
        end
    end

    if selectedId == from then
        selectedId = to
    end
end

--- Before anything is saved: move every new group whose number was taken
--- meanwhile. Returns { [id] = reason } for those left with nowhere to go.
local function placeNewGroups()
    local stuck = {}

    for _, c in ipairs(clashes()) do
        if c.to then
            moveGroup(c.from, c.to)
        else
            stuck[c.from] = L[STUCK]:format(c.name, c.from)
        end
    end

    return stuck
end

-- ---------------------------------------------------------------------
-- What Save writes
-- ---------------------------------------------------------------------

--- Who group id holds after Save: storage's list now, plus those this
--- builder put on it, less those it took off (draft against base).
--- Someone no longer on the roster comes off: they have left the guild,
--- and would only take a place nobody sees.
local function mergedMembers(id, storedGroup)
    local out = {}
    local roster = #ns.Store.members() > 0

    for name in pairs(storedGroup and storedGroup.members or EMPTY) do
        local was  = base.members[name] or EMPTY
        local mine = draft.members[name] or EMPTY

        if not (was[id] and not mine[id]) and (not roster or ns.Store.member(name)) then
            out[name] = true
        end
    end

    for name, mine in pairs(draft.members) do
        local was = base.members[name] or EMPTY
        if mine[id] and not was[id] then
            out[name] = true
        end
    end

    return out
end

--- Every raid group Save would change, by id: { id, def = { name, size,
--- visible, members } }, or def = false to delete it. Each is one item of
--- the shared copy, so a builder saving one group never touches another.
function B.buildDefs()
    local out = {}
    if not draft then
        return out
    end

    local now = storedConfig().groups or EMPTY

    for id = 1, MAX_GROUPS do
        local mine, was, stored = draft.cfg.groups[id], base.groups[id], now[id]

        if was and not mine then
            -- Deleted here.
            if stored then
                out[#out + 1] = { id = id, def = false }
            end
        elseif mine then
            -- A definition this builder left alone is storage's, another
            -- builder's change to it included; one storage has deleted
            -- meanwhile stays deleted unless this builder edited it.
            -- Not "x and stored or mine": stored is nil for a group deleted
            -- meanwhile, and that would fall through to the draft's copy.
            local def = mine
            if sameDef(mine, was, id) then
                def = stored
            end

            if def then
                local members = mergedMembers(id, stored)
                local same = stored and sameDef(def, stored, id) and sameSet(members, stored.members)

                if not same then
                    out[#out + 1] = {
                        id  = id,
                        def = { name = def.name, size = def.size, visible = def.visible and true or false,
                                members = members },
                    }
                end
            end
        end
    end

    return out
end

--- Kept for the view and the tests: member changes are part of each
--- group's item now, so there are no writes of their own.
function B.buildOps()
    return {}
end

function B.isDirty()
    return draft ~= nil and #B.buildDefs() > 0
end

--- The teams Save would write: { [id] = true }, the cards with a gold dot.
function B.changed()
    local out = {}
    for _, d in ipairs(B.buildDefs()) do
        out[d.id] = true
    end

    return out
end

-- ---------------------------------------------------------------------
-- The model
-- ---------------------------------------------------------------------

--- Throw the draft away and copy storage again (Revert).
function B.rebuild()
    local groups = storedConfig().groups or {}
    local sets   = setsOf(groups)

    draft    = { cfg = { groups = defsOf(groups) }, members = copySets(sets) }
    base     = { groups = defsOf(groups), members = sets }
    baseSig  = signature(groups, sets)
    keepSelection()

    return draft
end

local function current()
    return draft or B.rebuild()
end

--- Follow storage while there is nothing unsaved; hold still otherwise.
function B.sync()
    if not draft or not B.isDirty() then
        B.rebuild()
    else
        keepSelection()
    end

    return draft
end

--- Storage changed since this (edited) draft was taken from it.
function B.stale()
    return draft ~= nil and baseSig ~= nil and baseSig ~= storedSignature()
end

function B.draft()
    return draft
end

--- The open team's id (the selected group of 1.x), or nil.
function B.selected()
    return selectedId
end

--- Open team id on the board (and bring it into view); nil closes them
--- all, as B.collapse does.
function B.select(id)
    selectedId = tonumber(id)
    closed = selectedId == nil
    reveal = selectedId
    if draft then
        keepSelection()
    end
end

--- Close the open card: none is open until one is clicked again.
function B.collapse()
    selectedId = nil
    closed = true
end

--- The draft's team ids by name, A to Z (the id breaking a tie): the
--- board's order.
function B.teams()
    return idsAZ(current().cfg.groups)
end

function B.group(id)
    return id and current().cfg.groups[id] or nil
end

function B.isIn(name, id)
    local set = current().members[name]

    return (set and set[id]) and true or false
end

--- A new group on the lowest number free for one. Returns the id, or nil
--- and why no number is free.
function B.newGroup()
    local d = current()

    local id = freeSlot(draftIds(), storedConfig().groups or EMPTY)
    if not id then
        return nil, L[NO_NUMBER]
    end

    d.cfg.groups[id] = { id = id, size = DEFAULT_SIZE, visible = false, name = "Group " .. id }
    addHistory("new", "Utworzono Group " .. id)
    selectedId = id
    closed = false
    reveal = id

    return id
end

--- Delete a group, and take everyone off it.
function B.deleteGroup(id)
    local d = current()
    if not (id and d.cfg.groups[id]) then
        return false
    end

    addHistory("delete", "Usunieto: " .. tostring(ns.EventGroups.displayName(d.cfg.groups[id].name)))
    d.cfg.groups[id] = nil
    for _, set in pairs(d.members) do
        set[id] = nil
    end
    keepSelection()

    return true
end

function B.rename(id, name)
    local g = B.group(id)
    if not g then
        return false
    end

    name = ns.Store.cleanGroupName(name, id)
    local previous = g.name or ""
    local token, ending = previous:match("#([0-9a-z]+)(%s*/%s*Grupa%s+%d+)$")
    local reserve = not token and previous:match("#([0-9a-z]+)%s*/%s*Rezerwa$")
    if token then
        local prefix = name:match("^(.-)%s*/%s*Grupa%s+%d+$") or name
        local suffix = "#" .. token .. ending
        -- 24 visible characters in the shared store's cleanGroupName.
        g.name = ns.Store.cleanGroupName(prefix:sub(1, math.max(1,24-#suffix)) .. suffix, id)
    elseif reserve then
        local prefix = name:match("^(.-)%s*/%s*Rezerwa$") or name
        local suffix = "#" .. reserve .. " / Rezerwa"
        g.name = ns.Store.cleanGroupName(prefix:sub(1, math.max(1,24-#suffix)) .. suffix, id)
    else
        g.name = name
    end

    return true
end

--- Size 1-40, whole numbers only. False (and no change) otherwise.
function B.resize(id, size)
    local g = B.group(id)
    size = tonumber(size)

    if not g or not size or size ~= math.floor(size) or size < 1 or size > MAX_SIZE then
        return false
    end

    g.size = math.floor(size)

    return true
end

function B.setVisible(id, visible)
    local g = B.group(id)
    if not g then
        return false
    end

    g.visible = visible and true or false

    return true
end

function B.add(name, id)
    local d = current()
    if not (name and id and d.cfg.groups[id]) then
        return false
    end

    local set = d.members[name]
    if not set then
        set = {}
        d.members[name] = set
    end
    if not set[id] then
        addHistory("add", ns.shortName(name) .. " -> " .. ns.EventGroups.displayName(d.cfg.groups[id].name), name, nil, id)
    end
    set[id] = true

    return true
end

function B.remove(name, id)
    local set = current().members[name]
    if not (set and id and set[id]) then
        return false
    end

    local group = draft.cfg.groups[id]
    addHistory("remove", ns.shortName(name) .. " usuniety z " .. (group and ns.EventGroups.displayName(group.name) or tostring(id)), name, id, nil)
    set[id] = nil

    return true
end

--- Move name from team from to team to: a remove and an add on the
--- draft, nothing else (the three-way merge already reads a move off the
--- base). False, and no change, if to is from, not in the draft, or holds
--- them already. Someone taken off from meanwhile still goes onto to.
function B.move(name, from, to)
    if from == to or not B.group(to) or B.isIn(name, to) then
        return false
    end

    historyMuted = true
    B.remove(name, from)
    local ok = B.add(name, to)
    historyMuted = false
    if ok then
        local source = from and B.group(from)
        local target = B.group(to)
        addHistory("move", ns.shortName(name) .. ": " ..
            (source and ns.EventGroups.displayName(source.name) or "Lista") .. " -> " .. (target and ns.EventGroups.displayName(target.name) or tostring(to)),
            name, from, to)
    end
    return ok
end

--- The teams Save can't write, among defs: a new one whose number is
--- taken with no other free (stuck: { [id] = true or why }), or one with
--- more members than places (Config refuses it). { [id] = true }.
local function refusedOf(defs, stuck)
    local out = {}
    for _, d in ipairs(defs) do
        if stuck[d.id] or (d.def and countOf(d.def.members) > d.def.size) then
            out[d.id] = true
        end
    end

    return out
end

--- A move is two teams' items, a remove from one and an add to the
--- other. Where the team a player moves to can't be saved, the team they
--- leave isn't written either: else they would drop off every team, for
--- the whole guild, while the draft still shows them on the other. Kept
--- back in the draft, its dot on, until both can go (and so on, for a
--- team the one kept back takes someone from). { [id] = { name, to } },
--- name the player moving, to the team kept waiting for.
local function heldBack(defs, refused)
    local now = storedConfig().groups or EMPTY
    local held = {}

    -- Who is on the number before Save: nobody, on a team this draft made.
    local function before(d)
        if d.def and not base.groups[d.id] then
            return EMPTY
        end
        local g = now[d.id]

        return (g and g.members) or EMPTY
    end
    -- A team not going out that takes name on.
    local function taker(name)
        for _, d in ipairs(defs) do
            if (refused[d.id] or held[d.id]) and d.def and d.def.members[name] and not before(d)[name] then
                return d
            end
        end

        return nil
    end

    local more = true
    while more do
        more = false
        for _, d in ipairs(defs) do
            if not refused[d.id] and not held[d.id] then
                for name in pairs(before(d)) do
                    local to = not (d.def and d.def.members[name]) and taker(name)
                    if to then
                        held[d.id] = { name = name, to = to.id }
                        more = true
                        break
                    end
                end
            end
        end
    end

    return held
end

--- A team's name as Save's sentences say it: the draft's, else storage's.
local function teamTitle(id)
    local g = (draft and draft.cfg.groups[id]) or (storedConfig().groups or EMPTY)[id]

    return ns.EventGroups.displayName(ns.Store.cleanGroupName(g and g.name, id))
end

--- What may go wrong in Save, as plain sentences, given what it would
--- change (computed here when left out). Those about one team go by its
--- name, A to Z (as every list of raid teams), a team's own together.
function B.warnings(defs)
    defs = defs or B.buildDefs()

    local out = {}

    if B.stale() and #defs > 0 then
        out[#out + 1] = L["Someone else saved raid groups since you started: Save keeps their changes, and yours where you both changed the same thing."]
    end

    local named = {}
    local function about(id, name, text)
        named[#named + 1] = { id = id, key = folded(name), seq = #named + 1, text = text }
    end

    local stuck = {}
    for _, c in ipairs(clashes()) do
        about(c.from, c.name, c.to and L[MOVED]:format(c.from, c.name, c.to) or L[STUCK]:format(c.name, c.from))
        if not c.to then
            stuck[c.from] = true
        end
    end

    for _, d in ipairs(defs) do
        if d.def then
            local n = countOf(d.def.members)
            if n > d.def.size then
                local name = ns.Store.cleanGroupName(d.def.name, d.id)
                about(d.id, name, L[OVERFULL]:format(name, n, d.def.size))
            end
        end
    end

    -- A team kept back, its player moving to one of those.
    local held = heldBack(defs, refusedOf(defs, stuck))
    for _, d in ipairs(defs) do
        local h = held[d.id]
        if h then
            local name, to = teamTitle(d.id), teamTitle(h.to)
            about(d.id, name, L[HELD_WARN]:format(name, to, ns.shortName(h.name) or h.name, to))
        end
    end

    table.sort(named, function(a, b)
        if a.key ~= b.key then
            return a.key < b.key
        end
        if a.id ~= b.id then
            return a.id < b.id
        end

        return a.seq < b.seq
    end)
    for _, w in ipairs(named) do
        out[#out + 1] = w.text
    end

    return out
end

local function firstReason(reasons)
    if #reasons == 0 then
        return L["no reason given"]
    elseif #reasons == 1 then
        return reasons[1]
    end

    return L["%s (and %d more)"]:format(reasons[1], #reasons - 1)
end

-- Save's one commit: Config.setGroups(list, answer), list = { { id, def,
-- expected } ... } as Config.setGroup takes each, answer(i, ok, reason)
-- per entry, every change that passes in one C message. A Config without
-- it (the 1.x suites' stand-in) takes each team as its own
-- Config.setGroup, as 1.x did.

--- Write these definitions: in one commit where Config can (above), else
--- one Config.setGroup each. answer(ok, reason) once per definition, in
--- their order, whichever way they went. A team kept back for a move
--- (heldBack) isn't sent.
local function write(defs, stuck, answer)
    local results, batch, at = {}, {}, {}
    local held = heldBack(defs, refusedOf(defs, stuck))

    for i, d in ipairs(defs) do
        if stuck[d.id] then
            results[i] = { false, stuck[d.id] }
        elseif held[d.id] then
            local h = held[d.id]
            results[i] = { false, L[HELD]:format(teamTitle(d.id), ns.shortName(h.name) or h.name, teamTitle(h.to)) }
        else
            -- A group this draft made must still find its number free.
            local expected = nil
            if d.def and not base.groups[d.id] then
                expected = false
            end
            batch[#batch + 1] = { id = d.id, def = d.def, expected = expected }
            at[#batch] = i
        end
    end

    local Config = ns.Config
    local setGroups = Config.setGroups
    if #batch > 0 and type(setGroups) == "function" then
        setGroups(batch, function(j, ok, reason)
            if at[j] then
                results[at[j]] = { ok and true or false, reason }
            end
        end)
    else
        for j, w in ipairs(batch) do
            Config.setGroup(w.id, w.def, function(ok, reason)
                results[at[j]] = { ok and true or false, reason }
            end, w.expected)
        end
    end

    for i = 1, #defs do
        local r = results[i] or { false, L["no answer"] }
        answer(r[1], r[2], defs[i])
    end
end

--- The teams a Save wrote while others waited (ids, a set): storage holds
--- them as written, so the base and the draft take them from it. The
--- builder's next edits of them are read off what was saved, and our own
--- save is not "someone else's" (B.stale); the teams still waiting keep
--- their edits.
local function rebase(ids)
    local stored = storedConfig().groups or EMPTY
    local sets = setsOf(stored)

    for id in pairs(ids) do
        base.groups[id] = defOf(stored[id])
        draft.cfg.groups[id] = defOf(stored[id])
        for _, set in pairs(base.members) do
            set[id] = nil
        end
        for _, set in pairs(draft.members) do
            set[id] = nil
        end
        for name, set in pairs(sets) do
            if set[id] then
                base.members[name] = base.members[name] or {}
                base.members[name][id] = true
                draft.members[name] = draft.members[name] or {}
                draft.members[name][id] = true
            end
        end
    end

    baseSig = signature(base.groups, base.members)
    keepSelection()
end

--- Save the draft: one shared item per raid team that changed, all in one
--- commit where Config can. Every answer comes at once. done(okCount,
--- failCount, reasons) after the last. Returns how many changes were made
--- or refused (0 if none).
function B.save(done)
    if not draft then
        return 0
    end

    if not loaded() then
        status = ns.C.warn .. L["Not saved: still asking the guild for its raid groups."] .. "|r"

        return 0
    end

    -- A new group whose number was taken meanwhile moves first, so what
    -- is worked out below is for the number it will have.
    local stuck = placeNewGroups()
    local defs  = B.buildDefs()
    local n     = #defs

    if n == 0 then
        status = S.hex.dim .. L["Nothing to save."] .. "|r"

        return 0
    end

    local okCount, reasons, seen, saved = 0, {}, {}, {}

    write(defs, stuck, function(ok, reason, d)
        if ok then
            okCount = okCount + 1
            saved[d.id] = true
        else
            reason = tostring(reason or L["no reason given"])
            if not seen[reason] then
                seen[reason] = true
                reasons[#reasons + 1] = reason
            end
        end
    end)

    local failCount = n - okCount
    if failCount == 0 then
        status = ns.C.ok .. (n == 1 and L["Saved %d raid group."] or L["Saved %d raid groups."]):format(n) .. "|r"
        -- What is saved is what the builder sees: start again from it.
        B.rebuild()
    else
        status = ns.C.warn .. (n == 1 and L["%d of %d raid group not saved: %s"]
            or L["%d of %d raid groups not saved: %s"]):format(failCount, n, firstReason(reasons)) .. "|r"
        if okCount > 0 then
            rebase(saved)
        end
    end

    if done then
        done(okCount, failCount, reasons)
    end
    redraw()

    return n
end

function B.isSaving()
    return saving
end

function B.isWaiting()
    return false
end

function B.status()
    return status
end

--- Open the website export. It is built from storage, so with unsaved
--- edits it is not what the builder sees here: say so, here and in the
--- export window's own note line.
function B.export()
    local note

    if B.isDirty() then
        note = L["This is the saved data: your unsaved changes in Raid Builder are not in it. Save first to include them."]
        status = S.hex.gold .. L["The export shows the saved raid groups, not your unsaved changes."] .. "|r"
    end

    ns.Export.show(note)
end

--- The line beside the buttons: the last result, then whether anything
--- is unsaved.
function B.statusLine(dirty)
    local parts = {}

    if status then
        parts[#parts + 1] = status
    end

    if dirty then
        parts[#parts + 1] = S.hex.gold .. L["Unsaved changes"] .. "|r"
    end

    return table.concat(parts, "  ·  ")
end

-- ---------------------------------------------------------------------
-- Who may build (for those who may not)
-- ---------------------------------------------------------------------

local function whoCanBuild()
    local Store = ns.Store
    local cfg   = storedConfig()
    local ranks = {}

    for _, r in ipairs(Store.ranks()) do
        if r.index ~= 0 and cfg.ranksBuild and cfg.ranksBuild[r.index] then
            ranks[#ranks + 1] = r.name or L["rank %d"]:format(r.index)
        end
    end

    if #ranks == 1 then
        return L["You can't build raid groups.\n\nThey are built by the Guild Master, the %s rank, and people the Guild Master has granted it to."]:format(ranks[1])
    elseif #ranks > 1 then
        return L["You can't build raid groups.\n\nThey are built by the Guild Master, the ranks %s, and people the Guild Master has granted it to."]:format(joinAnd(ranks))
    end

    return L["You can't build raid groups.\n\nThey are built by the Guild Master and people the Guild Master has granted it to."]
end

--- Why the board cannot be shown, or nil when it can.
local function blockedReason()
    local Store = ns.Store
    local me    = ns.me()

    if not ns.myGuild() then
        return L["You're not in a guild."]
    end

    if not (me and Store.can(me, "build")) then
        return whoCanBuild()
    end

    -- Before the guild has answered, every team looks empty, and a save
    -- worked out from that would take everyone off.
    if not loaded() then
        return L["Still asking the guild for its raid groups.\n\nEveryone running the addon keeps a copy; yours is being compared with theirs. This takes a few seconds after you log in."]
    end

    return nil
end

-- ---------------------------------------------------------------------
-- The tab: the roster on the left, the board of teams on the right
-- ---------------------------------------------------------------------

-- The roster's column: 180 wide in the window's smallest pane (606), a
-- quarter of any width past that, up to 240. Its rows are then 162 wide,
-- as 1.x's were at its own smallest, so the name keeps its 94 px.
local ROSTER_W, ROSTER_MAX = 180, 240
local PANE_MIN   = 606
local COLUMN_GAP = 8            -- between the roster and the board
local BOTTOM     = 30           -- Save, Revert, Export, Invite and the status under both
local WARN_H     = 30           -- the warnings (or the hint) over the board: two lines
local LIST_TOP   = -74          -- the roster list, under its filters

-- The board: cards CARD_GAP apart and INSET in from its edges; a compact
-- card is CARD_H high and at least CARD_MIN_W wide (a third column comes
-- only when it fits at that width); the open card's editor is EDIT_H high
-- above its list of players; PAD is a card's text in from its edges.
local CARD_H     = 52
local CARD_MIN_W = 176
local CARD_GAP   = 8
local INSET      = 2
local EDIT_H     = 64
local PAD        = 10
local COLS_MIN, COLS_MAX = 2, 3

-- Labels are keys, looked up where drawn (L[f.label]). A role's letter
-- is what is shown; f.role is the stored value.
local FILTERS = {
    { label = ns.Lkey("All") },
    { label = ns.Lkey("T"), role = "T", tip = ns.Lkey("Tanks only") },
    { label = ns.Lkey("H"), role = "H", tip = ns.Lkey("Healers only") },
    { label = ns.Lkey("D"), role = "D", tip = ns.Lkey("DPS only") },
}

local ROLE_LETTER = { T = ns.Lkey("T"), H = ns.Lkey("H"), D = ns.Lkey("D") }
local ROLE_KEYS   = { "T", "H", "D", "none" }
local ROLE_PLURAL = { T = ns.Lkey("Tanks"), H = ns.Lkey("Healers"), D = ns.Lkey("DPS"), none = ns.Lkey("No role") }

local HIDE_IN = ns.Lkey("Hide players already on a team")

local roleFilter        -- nil: every role
local searchText = ""

local function levelText(level)
    return (type(level) == "number" and level > 0) and ("%d"):format(level) or ""
end

--- A size the client gives (GetWidth, GetHeight) as a number: 0 where it
--- won't say, as for any game value.
local function measure(v)
    return (ns.usable(v) and tonumber(v)) or 0
end

local function afterEdit()
    -- The last result is old news after an edit; a save still out is not.
    if not saving then
        status = nil
    end
    slotNote = nil
    redraw()
end

--- Keep the box's own text while it is being typed in: a refresh writing
--- the cleaned value back would move the cursor and eat a trailing space.
local function trackFocus(box)
    box:HookScript("OnEditFocusGained", function(self)
        self.focused = true
    end)
    box:HookScript("OnEditFocusLost", function(self)
        self.focused = false
        redraw()
    end)
end

local function letGo(box)
    box.focused = false
    box:ClearFocus()
end

--- Is a drag on, or did one just end (its release is no click)?
local function clicksBlocked()
    return ns.DragDrop ~= nil and ns.DragDrop.blocksClicks()
end

local function dragging()
    return ns.DragDrop ~= nil and ns.DragDrop.active() ~= nil
end

local function tipLine(tip, text, colour, wrap)
    local c = colour or S.colour.text
    tip:AddLine(text, c[1], c[2], c[3], wrap)
end

--- The names of the teams in set ({ [id] = true }, the draft's), A to Z.
local function teamNames(set)
    local groups = {}
    for id in pairs(set or EMPTY) do
        local g = draft.cfg.groups[id]
        if g then
            groups[id] = g
        end
    end

    local out = {}
    for _, id in ipairs(idsAZ(groups)) do
        out[#out + 1] = groups[id].name
    end

    return out
end

--- A member's alts, or whose alt they are, for a tooltip (from the
--- guild's two-sided links; nothing where Alts is not loaded).
local function altLines(tip, name)
    local Alts = ns.Alts
    if not (Alts and Alts.playerOf and Alts.charactersOf) then
        return
    end

    local player = Alts.playerOf(name)
    local chars  = Alts.charactersOf(player)
    if type(chars) ~= "table" or #chars < 2 then
        return
    end

    local others = {}
    for i = 2, #chars do
        if chars[i] ~= name then
            others[#others + 1] = ns.shortName(chars[i])
        end
    end

    if player ~= name then
        tipLine(tip, L["Alt of %s"]:format(ns.shortName(player)), S.colour.dim)
        if #others > 0 then
            tipLine(tip, L["Other alts: %s"]:format(table.concat(others, ", ")), S.colour.dim, true)
        end
    elseif #others > 0 then
        tipLine(tip, L["Alts: %s"]:format(table.concat(others, ", ")), S.colour.dim, true)
    end
end

--- The roster row's last cell: on how many teams (in the draft), green
--- when the open team is one of them; nothing for none.
local function teamsCell(set, openId)
    local n = countOf(set)
    if n == 0 then
        return ""
    end

    return ((openId and set[openId]) and S.hex.ok or S.hex.dim) .. n .. "|r"
end

--- Per team in the draft, its roster members by role: { total, T, H, D,
--- none }. Off-roster names are left out, as the lists leave them out.
local function teamCounts()
    local out = {}
    for id in pairs(draft.cfg.groups) do
        out[id] = { total = 0, T = 0, H = 0, D = 0, none = 0 }
    end

    for _, m in ipairs(ns.Store.members()) do
        local set = draft.members[m.name]
        if set then
            local role = m.tag and m.tag.role
            local key = (role == "T" or role == "H" or role == "D") and role or "none"
            for id in pairs(set) do
                local c = out[id]
                if c then
                    c.total = c.total + 1
                    c[key] = c[key] + 1
                end
            end
        end
    end

    return out
end

local function fillText(n, size)
    local fill = ("%d/%d"):format(n, size)
    if n > size then
        fill = ns.C.warn .. fill .. "|r"
    end

    return fill
end

-- ---------------------------------------------------------------------
-- Drops
-- ---------------------------------------------------------------------

--- Does this card take what is dragged: a player not on its team yet?
local function cardTakes(card, payload)
    local id = card.groupId
    if type(payload) ~= "table" or type(payload.name) ~= "string" or not id or not B.group(id) then
        return false
    end

    return not B.isIn(payload.name, id)
end

--- A player dropped on a card: onto its team, off the one it came from.
local function dropOnCard(card, payload)
    if not cardTakes(card, payload) then
        return
    end

    local id, ok = card.groupId, false
    if payload.from then
        ok = B.move(payload.name, payload.from, id)
    else
        ok = B.add(payload.name, id)
    end
    if ok then
        afterEdit()
    end
end

--- A player dragged off a team, dropped on the roster: off that team.
local function rosterTakes(payload)
    return type(payload) == "table" and type(payload.name) == "string" and payload.from ~= nil
        and B.isIn(payload.name, payload.from)
end

local function dropOnRoster(payload)
    if rosterTakes(payload) and B.remove(payload.name, payload.from) then
        afterEdit()
    end
end

-- ---------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------

local function drawRoster(ed, id, g)
    local rows   = {}
    local hideOn = ns.settings.builderHideIn

    for _, b in ipairs(ed.filters) do
        S.setSelected(b, b.role == roleFilter)
    end
    -- The setting outlives a /reload; a new checkbox starts unticked.
    ed.hideIn:Sync()

    for _, m in ipairs(ns.Store.members()) do
        local set   = draft.members[m.name]
        local inIt  = (id and set and set[id]) and true or false
        local onAny = next(set or EMPTY) ~= nil
        local role  = m.tag and m.tag.role
        local short = m.short or ns.shortName(m.name)

        if (not roleFilter or role == roleFilter)
            and (searchText == "" or short:lower():find(searchText, 1, true))
            and not (hideOn and onAny) then
            local name = m.name

            rows[#rows + 1] = {
                cells    = {
                    S.roleIcon(role),
                    ns.UI.classColoured(m.name, m.class),
                    teamsCell(set, id),
                },
                -- What a drag carries (UI.newList's opt-in, below).
                member   = name,
                role     = role,
                class    = m.class,
                selected = inIt,
                onClick  = (id and not inIt) and function()
                    if B.add(name, id) then
                        afterEdit()
                    end
                end or nil,
                tooltip  = function(tip)
                    tip:AddLine(short, 1, 1, 1)
                    tip:AddLine(L["Role: %s"]:format(S.roleText(role)), 1, 1, 1)
                    if m.rankName then
                        tipLine(tip, m.rankName, S.colour.dim)
                    end
                    altLines(tip, name)
                    local teams = teamNames(draft.members[name])
                    if #teams > 0 then
                        tipLine(tip, L["On %s."]:format(joinAnd(teams)), S.colour.text, true)
                    end
                    local hint
                    if g and inIt then
                        hint = L["On %s. Drag them onto another team to put them there too."]:format(ns.EventGroups.displayName(g.name))
                    elseif g then
                        hint = L["Click to put them on %s, or drag them onto any team."]:format(ns.EventGroups.displayName(g.name))
                    else
                        hint = L["Drag them onto a team to put them on it."]
                    end
                    tipLine(tip, hint, S.colour.gold, true)
                end,
            }
        end
    end

    if #rows == 0 then
        rows[1] = { cells = { "", S.hex.dim .. L["Nobody matches."] .. "|r" } }
    end

    ed.roster:SetRows(rows)
end

local function drawMembers(ed, id, g)
    if not g then
        ed.members:SetRows({ { cells = { "", S.hex.dim .. L["No raid team open."] .. "|r" } } })

        return
    end

    local byRole = { T = {}, H = {}, D = {}, none = {} }

    for _, m in ipairs(ns.Store.members()) do
        local set = draft.members[m.name]
        if set and set[id] then
            local role   = m.tag and m.tag.role
            local bucket = byRole[(role and byRole[role]) and role or "none"]
            bucket[#bucket + 1] = m
        end
    end

    local rows = {}
    for _, key in ipairs(ROLE_KEYS) do
        local bucket = byRole[key]
        if #bucket > 0 then
            rows[#rows + 1] = { header = true, cells = { L[ROLE_PLURAL[key]] .. "  " .. #bucket } }

            for _, m in ipairs(bucket) do
                local name = m.name
                local role = m.tag and m.tag.role
                rows[#rows + 1] = {
                    cells   = {
                        S.roleIcon(role),
                        ns.UI.classColoured(m.name, m.class),
                        levelText(m.level),
                        m.online and (S.hex.ok .. L["online"] .. "|r") or (S.hex.dim .. L["offline"] .. "|r"),
                    },
                    member  = name,
                    role    = role,
                    class   = m.class,
                    team    = id,
                    onClick = function()
                        if B.remove(name, id) then
                            afterEdit()
                        end
                    end,
                    tooltip = function(tip)
                        tip:AddLine(m.short or ns.shortName(m.name), 1, 1, 1)
                        altLines(tip, name)
                        tipLine(tip, L["Drag onto another team to move them there, or onto the roster to take them off. Click to take them off %s."]:format(ns.EventGroups.displayName(g.name)),
                            S.colour.gold, true)
                    end,
                }
            end
        end
    end

    if #rows == 0 then
        rows[1] = { cells = { "", S.hex.dim .. L["Nobody yet: drag players here from the roster."] .. "|r" } }
    end

    ed.members:SetRows(rows)
end

local function drawFields(ed, g)
    if not g then
        return
    end

    if not ed.name.focused then
        ed.name:SetText(ns.EventGroups.displayName(g.name))
    end
    if not ed.size.focused then
        ed.size:SetText(("%d"):format(g.size))
    end
    for _, b in ipairs(ed.sizeButtons) do
        S.setSelected(b, b.size == g.size)
    end
    ed.visible:Sync()
end

--- Everything a card's header says, in full: on a narrow board its name
--- can lose its end.
local function cardTooltip(card)
    local id = card.groupId
    local g  = id and B.group(id)
    if not g then
        return
    end

    local n = card.counts or { total = 0, T = 0, H = 0, D = 0, none = 0 }
    GameTooltip:SetOwner(card.head, "ANCHOR_RIGHT")
    GameTooltip:AddLine(ns.EventGroups.displayName(g.name), S.colour.gold[1], S.colour.gold[2], S.colour.gold[3])
    tipLine(GameTooltip, (g.visible and L["%d-man"] or L["%d-man, hidden from members"]):format(g.size), S.colour.dim)
    if n.total > g.size then
        tipLine(GameTooltip, L["%d on the team: %d over its size"]:format(n.total, n.total - g.size), S.colour.olympus)
    else
        GameTooltip:AddLine(L["%d of %d places filled"]:format(n.total, g.size), 1, 1, 1)
    end
    tipLine(GameTooltip, L["Tanks %d · Healers %d · DPS %d · No role %d"]:format(n.T, n.H, n.D, n.none))
    if card.dot:IsShown() then
        tipLine(GameTooltip, L["Unsaved changes: Save sends them."], S.colour.gold)
    end
    GameTooltip:AddLine(id == selectedId and L["Click to close it."] or L["Click to open it: its players and settings."],
        1, 1, 1, true)
    GameTooltip:Show()
end

local function newCard(ed, slot)
    local card = S.card(ed.content)
    card:EnableMouse(true)
    card.slot = slot

    -- The compact card is its header: a click opens the team, or closes it.
    local head = CreateFrame("Button", nil, card)
    head:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
    head:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, 0)
    head:SetHeight(CARD_H)
    head:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    card.head = head

    head.hover = head:CreateTexture(nil, "BACKGROUND")
    head.hover:SetAllPoints()
    head.hover:SetColorTexture(S.colour.gold[1], S.colour.gold[2], S.colour.gold[3], 0.07)
    head.hover:Hide()

    -- The open card: a gold bar down its left, as a selected row has.
    card.mark = card:CreateTexture(nil, "BORDER")
    card.mark:SetColorTexture(S.colour.gold[1], S.colour.gold[2], S.colour.gold[3], 0.9)
    card.mark:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
    card.mark:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 0, 0)
    card.mark:SetWidth(3)
    card.mark:Hide()

    -- Unsaved changes: a gold dot before the name.
    card.dot = head:CreateTexture(nil, "OVERLAY")
    card.dot:SetSize(6, 6)
    card.dot:SetPoint("TOPLEFT", head, "TOPLEFT", PAD, -14)
    card.dot:SetColorTexture(S.colour.gold[1], S.colour.gold[2], S.colour.gold[3], 1)
    card.dot:Hide()

    card.name = S.text(head, "", false, "GameFontNormal")
    card.name:SetTextColor(unpack(S.colour.gold))
    card.name:SetWordWrap(false)

    card.hidden = S.pill(head, L["Hidden"], "dim")
    card.hidden:SetPoint("TOPRIGHT", head, "TOPRIGHT", -PAD, -8)

    card.pills = {}
    for _, role in ipairs(S.roleOrder) do
        card.pills[role] = S.pill(head, role, S.roleColour[role])
    end

    card.fill = S.text(head, "", false, "GameFontHighlightSmall")
    card.fill:SetPoint("TOPRIGHT", head, "TOPRIGHT", -PAD, -32)
    card.fill:SetJustifyH("RIGHT")

    head:SetScript("OnClick", function(self, button)
        if clicksBlocked() then
            return
        end
        local id = card.groupId
        if not id then
            return
        end
        if button == "RightButton" then
            local g = B.group(id)
            if g then
                UI.confirm("Usunac druzyne " .. ns.EventGroups.displayName(g.name) ..
                    "? Czlonkowie zostana z niej wypisani po zapisaniu zmian.", function()
                        if B.deleteGroup(id) then afterEdit() end
                    end)
            end
            return
        end

        letGo(ed.name)
        letGo(ed.size)
        if id == selectedId then
            B.collapse()
        else
            B.select(id)
        end
        redraw()
        -- Its tooltip says open or close: say it again, for what it is now.
        if self:IsMouseOver() then
            cardTooltip(card)
        end
    end)
    head:SetScript("OnEnter", function(self)
        if dragging() then
            return
        end
        self.hover:Show()
        cardTooltip(card)
    end)
    head:SetScript("OnLeave", function(self)
        self.hover:Hide()
        GameTooltip:Hide()
    end)

    -- Somewhere to drop a player: this tab's, inside the board's view.
    if ns.DragDrop then
        ns.DragDrop.target(card, {
            scope   = "builder",
            clip    = ed.scroll,
            accepts = function(payload) return cardTakes(card, payload) end,
            drop    = function(payload) dropOnCard(card, payload) end,
        })
    end

    ed.cards[slot] = card

    return card
end

local function drawCard(card, g, counts, changed, open)
    card.groupId = g.id
    card.counts  = counts

    card.name:SetText(ns.EventGroups.displayName(g.name))
    card.hidden:SetShown(not g.visible)
    -- The name ends where the badge starts (in an ellipsis if it must):
    -- both its anchors on its top edge, its own height under them.
    card.name:ClearAllPoints()
    card.name:SetPoint("TOPLEFT", card.head, "TOPLEFT", PAD + 10, -10)
    if g.visible then
        card.name:SetPoint("TOPRIGHT", card.head, "TOPRIGHT", -PAD, -10)
    else
        card.name:SetPoint("TOPRIGHT", card.hidden, "TOPLEFT", -4, -2)
    end

    card.fill:SetText(fillText(counts.total, g.size))

    local x = PAD
    for _, role in ipairs(S.roleOrder) do
        local pill = card.pills[role]
        pill:SetText(L[ROLE_LETTER[role]] .. " " .. counts[role])
        pill:SetColour(counts[role] > 0 and S.roleColour[role] or "dim")
        pill:ClearAllPoints()
        pill:SetPoint("TOPLEFT", card.head, "TOPLEFT", x, -30)
        x = x + measure(pill:GetWidth()) + 4
    end

    card.dot:SetShown(changed and true or false)
    card.mark:SetShown(open and true or false)
    local e = open and S.colour.edgeLit or S.colour.edge
    card:SetBackdropBorderColor(e[1], e[2], e[3], open and e[4] or 0.25)
    card:Show()
end

--- The cards, A to Z: one per team in the draft, the rest put away.
local function drawCards(ed, counts, changed)
    local ids = idsAZ(draft.cfg.groups)
    local shown = {}

    for slot, id in ipairs(ids) do
        local card = ed.cards[slot] or newCard(ed, slot)
        drawCard(card, draft.cfg.groups[id], counts[id], changed[id], id == selectedId)
        shown[slot] = card
    end
    for slot = #ids + 1, #ed.cards do
        local card = ed.cards[slot]
        card.groupId = nil
        card:Hide()
    end

    ed.shownCards = shown
    ed.newGroup:SetShown(#ids < MAX_GROUPS)
end

--- The board's width: the scroll frame's once the client has laid it out.
local function boardWidth(ed)
    local w = measure(ed.scroll:GetWidth())
    if w <= 1 then
        w = PANE_MIN - ROSTER_W - COLUMN_GAP - (S.SCROLL_BAR_W + 6)
    end

    return w
end

--- How many columns a board this wide (inside its insets) takes: two at
--- the least, a third once three cards fit at CARD_MIN_W.
local function columnsFor(inner)
    local cols = COLS_MIN
    while cols < COLS_MAX and inner - cols * CARD_GAP >= (cols + 1) * CARD_MIN_W do
        cols = cols + 1
    end

    return cols
end

--- The open card's height: its header, the editor and every player row
--- (the list never scrolls by itself: the board does).
local function openHeight(ed)
    local rows = #(ed.members.rows or EMPTY)

    return CARD_H + EDIT_H + math.max(1, rows) * S.ROW_HEIGHT + S.LIST_INSET + PAD
end

--- Bring a card into the board's view: all of it if it fits, else its
--- top at the view's top (as much of it as fits).
local function revealCard(ed, card)
    local view = measure(ed.scroll:GetHeight())
    local at   = S.scrollOffset(ed.scroll)
    local top, h = card.boardY or 0, card.boardH or CARD_H

    if top - INSET < at then
        S.scrollTo(ed.scroll, top - INSET)
    elseif top + h + INSET > at + view then
        S.scrollTo(ed.scroll, math.min(top - INSET, top + h + INSET - view))
    end
end

--- Where every card goes: A to Z in rows of two (or three), the open card
--- across the whole board in its place, then + New team; the editor in
--- the open card; the content as tall as all that.
local function layoutBoard(ed)
    if not ed.shownCards then
        return
    end

    local W     = boardWidth(ed)
    local inner = W - 2 * INSET
    local cols  = columnsFor(inner)
    local cardW = math.floor((inner - (cols - 1) * CARD_GAP) / cols)
    local y, col = INSET, 0

    local function nextRow()
        if col > 0 then
            y = y + CARD_H + CARD_GAP
            col = 0
        end
    end

    local function place(f, x, w, h)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", ed.content, "TOPLEFT", x, -y)
        f:SetSize(w, h)
        f.boardY, f.boardH = y, h
    end

    ed.openCard = nil
    for _, card in ipairs(ed.shownCards) do
        if card.groupId == selectedId then
            nextRow()
            local h = openHeight(ed)
            place(card, INSET, inner, h)
            ed.openCard = card
            y = y + h + CARD_GAP
        else
            place(card, INSET + col * (cardW + CARD_GAP), cardW, CARD_H)
            col = col + 1
            if col == cols then
                nextRow()
            end
        end
    end

    if ed.newGroup:IsShown() then
        place(ed.newGroup, INSET + col * (cardW + CARD_GAP), cardW, CARD_H)
        col = col + 1
    end
    nextRow()

    -- The editor and the players go in the open card, under its header.
    local card = ed.openCard
    if card then
        local listH = openHeight(ed) - CARD_H - EDIT_H - PAD
        ed.members.frame:SetHeight(listH)
        ed.detail:ClearAllPoints()
        ed.detail:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -CARD_H)
        ed.detail:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, -CARD_H)
        ed.detail:SetHeight(EDIT_H + listH + PAD)
        ed.detail:Show()
    else
        ed.detail:Hide()
    end

    local height = math.max(1, y - CARD_GAP + INSET)
    ed.content:SetHeight(height)
    -- What was drawn, for the tests: { cols, cardW, width, height }.
    ed.layout = { cols = cols, cardW = cardW, width = W, height = height }
    ed.bar:Sync()

    if reveal then
        for _, c in ipairs(ed.shownCards) do
            if c.groupId == reveal then
                revealCard(ed, c)
            end
        end
        reveal = nil
    end
end

--- The roster's width for a pane this wide.
local function rosterWidth(ed)
    local w = measure(ed:GetWidth())
    if w <= 1 then
        w = PANE_MIN
    end

    return math.max(ROSTER_W, math.min(ROSTER_MAX, ROSTER_W + math.floor((w - PANE_MIN) / 4)))
end

--- "Hide players already on a team": its label is the box's to hover
--- and click, as far as the roster's edge (the label starts just past
--- the box and ends there).
local function fitHideIn(ed)
    local box = ed.hideIn
    if box and ed.split.at then
        box:SetHitRectInsets(0, -math.max(0, ed.split.at - measure(box:GetWidth())), 0, 0)
    end
end

local function placeSplit(ed)
    local w = rosterWidth(ed)
    if ed.split.at == w then
        return
    end

    ed.split.at = w
    ed.split:ClearAllPoints()
    ed.split:SetPoint("TOPLEFT", ed, "TOPLEFT", w, 0)
    ed.split:SetPoint("BOTTOMLEFT", ed, "BOTTOMLEFT", w, 0)
    fitHideIn(ed)
end

local function build(pane)
    local UI = ns.UI

    pane.message = S.text(pane, "", true, "GameFontHighlight")
    pane.message:SetPoint("LEFT", pane, "LEFT", 30, 30)
    pane.message:SetPoint("RIGHT", pane, "RIGHT", -30, 30)
    pane.message:SetJustifyH("CENTER")
    pane.message:Hide()

    -- Everything else, so a "you can't" message can hide it in one go.
    local ed = CreateFrame("Frame", nil, pane)
    ed:SetAllPoints(pane)
    pane.editor = ed
    ed.cards = {}

    -- The roster's right edge: the board starts COLUMN_GAP past it.
    ed.split = CreateFrame("Frame", nil, ed)
    ed.split:SetWidth(1)
    placeSplit(ed)

    -- Roster: filters, search, "hide those already on a team" -----------
    ed.filters = {}
    local filterX=0
    for i, f in ipairs(FILTERS) do
        local fw = i==1 and 66 or 30
        local b = S.button(ed, i==1 and "Wszyscy" or L[f.label], fw, 20)
        b:SetPoint("TOPLEFT", ed, "TOPLEFT", filterX, 0)
        filterX = filterX + fw + 3
        b.role = f.role
        b:SetScript("OnClick", function(self)
            roleFilter = self.role
            ed.roster:ScrollToTop()
            redraw()
        end)
        if f.tip then
            b:HookScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(L[f.tip])
                GameTooltip:Show()
            end)
            b:HookScript("OnLeave", function()
                GameTooltip:Hide()
            end)
        end
        ed.filters[i] = b
    end

    ed.search = S.editBox(ed, ROSTER_W, 20, L["Search"])
    ed.search:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, -24)
    ed.search:SetPoint("TOPRIGHT", ed.split, "TOPLEFT", 0, -24)
    ed.search:SetScript("OnTextChanged", function(self)
        searchText = (self:GetText() or ""):lower()
        ed.roster:ScrollToTop()
        redraw()
    end)

    -- Its own row, so the label can be cut off at the roster's edge rather
    -- than run under the board.
    local hideRow = CreateFrame("Frame", nil, ed)
    hideRow:SetHeight(24)
    hideRow:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, -46)
    hideRow:SetPoint("TOPRIGHT", ed.split, "TOPLEFT", 0, -46)

    ed.hideIn = S.checkbox(hideRow, L[HIDE_IN],
        function() return ns.settings.builderHideIn end,
        function(v) ns.settings.builderHideIn = v end,
        redraw)
    ed.hideIn:SetPoint("LEFT", hideRow, "LEFT", 0, 0)
    ed.hideIn.text:SetFontObject("GameFontHighlightSmall")
    ed.hideIn.text:SetTextColor(unpack(S.colour.text))
    ed.hideIn.text:SetPoint("RIGHT", hideRow, "RIGHT", 0, 1)
    ed.hideIn.text:SetWordWrap(false)
    -- At the roster's narrowest the label is cut short: the whole of it,
    -- and what it does, on hover.
    ed.hideIn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L[HIDE_IN], 1, 1, 1)
        tipLine(GameTooltip, L["Anyone on a team, as your draft has them, is left out of the list."], S.colour.text,
            true)
        GameTooltip:Show()
    end)
    ed.hideIn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    fitHideIn(ed)

    ed.roster = UI.newList(ed)
    ed.roster.frame:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, LIST_TOP)
    ed.roster.frame:SetPoint("BOTTOMRIGHT", ed.split, "BOTTOMLEFT", 0, BOTTOM)
    -- The name takes what is left, so on a narrow window it ends in an
    -- ellipsis. No Role column: the icon says the role (the tooltip
    -- spells it out), and the name needs the room. The last column: on
    -- how many teams.
    ed.roster:SetColumns({ S.ROLE_COLUMN, { fill = true }, { width = 34, justify = "RIGHT" } })
    ed.roster.drag = function(row)
        if not row.member then
            return nil
        end

        return { name = row.member, role = row.role, class = row.class }
    end
    -- A player dragged off a team, let go over the roster: off it.
    if ns.DragDrop then
        ns.DragDrop.target(ed.roster.frame, { scope = "builder", accepts = rosterTakes, drop = dropOnRoster })
    end

    -- The warnings over the board, or a hint while there are none -------
    ed.warn = S.text(ed, "", false)
    ed.warn:SetPoint("TOPLEFT", ed.split, "TOPRIGHT", COLUMN_GAP - 1, 0)
    ed.warn:SetPoint("TOPRIGHT", ed, "TOPRIGHT", 0, 0)
    if ed.warn.SetMaxLines then
        ed.warn:SetMaxLines(2)
    end

    ed.history = S.button(ed, "Historia (5)", 112, 20)
    ed.history:SetPoint("TOPRIGHT", ed, "TOPRIGHT", 0, -1)
    ed.warn:ClearAllPoints()
    ed.warn:SetPoint("TOPLEFT", ed.split, "TOPRIGHT", COLUMN_GAP - 1, 0)
    ed.warn:SetPoint("RIGHT", ed.history, "LEFT", -8, 0)
    ed.history:SetScript("OnClick", function(self)
        local items = {}
        local history = B.recent()
        if #history == 0 then
            items[1] = { label = "Brak zmian w lokalnej historii.", disabled = true }
        else
            for _, entry in ipairs(history) do
                local record = entry
                local when = date and date("%H:%M", record.at) or ""
                items[#items+1] = { label = when .. "  " .. tostring(record.text), disabled = true }
            end
            local last = history[1]
            if last.action == "move" and last.from and B.isIn(last.name, last.to)
                and B.group(last.from) then
                items[#items + 1] = { label = "Cofnij ostatnie przeniesienie (wymaga Zapisz)",
                    onClick = function()
                        UI.confirm("Cofnac przeniesienie " .. ns.shortName(last.name) .. "?", function()
                            if B.isIn(last.name, last.to) and B.group(last.from)
                                and B.move(last.name, last.to, last.from) then
                                afterEdit()
                            end
                        end)
                    end }
            end
        end
        UI.actionMenu(self, "5 ostatnich zmian (lokalnie)", items)
    end)

    -- Several at once run past its two lines on a narrow board: every one
    -- of them, each on a line of its own, on hover.
    ed.warnHover = CreateFrame("Frame", nil, ed)
    ed.warnHover:SetPoint("TOPLEFT", ed.warn, "TOPLEFT", 0, 0)
    ed.warnHover:SetPoint("BOTTOMRIGHT", ed.warn, "BOTTOMRIGHT", 0, 0)
    ed.warnHover:EnableMouse(true)
    ed.warnHover:SetScript("OnEnter", function(self)
        local list = ed.warnLines
        if not list or #list == 0 or (ed.warn.IsTruncated and not ed.warn:IsTruncated()) then
            return
        end

        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(list[1], 1, 1, 1, 1, true)
        for i = 2, #list do
            GameTooltip:AddLine(list[i], 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    ed.warnHover:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- The board: a scroll frame of cards, the skin's flat bar -----------
    local board = CreateFrame("Frame", nil, ed)
    board:SetPoint("TOPLEFT", ed.split, "TOPRIGHT", COLUMN_GAP - 1, -WARN_H)
    board:SetPoint("BOTTOMRIGHT", ed, "BOTTOMRIGHT", 0, BOTTOM)
    ed.board = board

    local scroll = CreateFrame("ScrollFrame", nil, board)
    scroll:SetPoint("TOPLEFT", board, "TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", board, "BOTTOMRIGHT", -(S.SCROLL_BAR_W + 6), 0)
    scroll.offset = 0
    ed.scroll = scroll

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(math.max(1, measure(scroll:GetWidth())), 1)
    scroll:SetScrollChild(content)
    scroll.child = content
    ed.content = content

    ed.bar = S.scrollBar(board, scroll)
    ed.bar:SetPoint("TOPRIGHT", board, "TOPRIGHT", -3, 0)
    ed.bar:SetPoint("BOTTOMRIGHT", board, "BOTTOMRIGHT", -3, 0)

    local function wheel(delta)
        S.scrollTo(scroll, S.scrollOffset(scroll) - (tonumber(delta) or 0) * S.SCROLL_STEP)
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta) wheel(delta) end)
    scroll:SetScript("OnSizeChanged", function(_, width)
        content:SetWidth(math.max(1, measure(width)))
        layoutBoard(ed)
    end)
    ed:SetScript("OnSizeChanged", function()
        placeSplit(ed)
    end)

    -- + New team: the last card ------------------------------------------
    ed.newGroup = S.button(content, L["+ New team"], CARD_MIN_W, CARD_H)
    ed.newGroup:SetScript("OnClick", function()
        if clicksBlocked() then
            return
        end
        letGo(ed.name)
        letGo(ed.size)
        local id, why = B.newGroup()
        if id then
            afterEdit()
        else
            slotNote = why
            redraw()
        end
    end)

    -- The open card's editor and players ---------------------------------
    -- One, drawn over whichever card is open: above the cards (made after
    -- it, at a lower level), so its own widgets get the clicks.
    local detail = CreateFrame("Frame", nil, content)
    detail:SetFrameLevel((tonumber(content:GetFrameLevel()) or 0) + 4)
    detail:Hide()
    ed.detail = detail

    local rule = S.rule(detail)
    rule:SetPoint("TOPLEFT", detail, "TOPLEFT", PAD, 0)
    rule:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -PAD, 0)

    local nameLabel = S.text(detail, L["Name"], true)
    nameLabel:SetPoint("TOPLEFT", detail, "TOPLEFT", PAD, -14)

    ed.name = S.editBox(detail, 150, 22)
    ed.name:SetPoint("TOPLEFT", detail, "TOPLEFT", PAD + 34, -8)
    ed.name:SetMaxLetters(24)
    trackFocus(ed.name)
    ed.name:SetScript("OnTextChanged", function(self, userInput)
        -- Our own SetText arrives with userInput false and is no edit. A
        -- new name can move the card to another place A to Z: it is
        -- brought into view again, and the box being typed in with it.
        if userInput and selectedId and B.rename(selectedId, self:GetText()) then
            reveal = selectedId
            afterEdit()
        end
    end)

    ed.visible = S.checkbox(detail, L["Visible to members"],
        function()
            local g = B.group(selectedId)

            return g and g.visible
        end,
        function(v)
            B.setVisible(selectedId, v)
        end,
        afterEdit)
    ed.visible:SetPoint("LEFT", ed.name, "RIGHT", 10, 0)

    local sizeLabel = S.text(detail, L["Size"], true)
    sizeLabel:SetPoint("TOPLEFT", detail, "TOPLEFT", PAD, -42)

    ed.sizeButtons = {}
    for i, size in ipairs(SIZES) do
        local b = S.button(detail, ("%d"):format(size), 30, 22)
        b:SetPoint("TOPLEFT", detail, "TOPLEFT", PAD + 34 + (i - 1) * 33, -36)
        b.size = size
        b:SetScript("OnClick", function(self)
            letGo(ed.size)
            if B.resize(selectedId, self.size) then
                afterEdit()
            end
        end)
        ed.sizeButtons[i] = b
    end

    ed.size = S.editBox(detail, 34, 22)
    ed.size:SetPoint("TOPLEFT", detail, "TOPLEFT", PAD + 34 + #SIZES * 33 + 4, -36)
    ed.size:SetNumeric(true)
    ed.size:SetMaxLetters(2)
    ed.size:SetJustifyH("CENTER")
    trackFocus(ed.size)
    ed.size:SetScript("OnTextChanged", function(self, userInput)
        -- Taken as typed: clicking Save does not take focus from the box,
        -- so waiting for Enter could save the old size. Out of range
        -- (0, 41+) waits for a valid number and is put back on focus loss.
        if userInput and selectedId and B.resize(selectedId, self:GetText()) then
            afterEdit()
        end
    end)

    ed.delete = S.button(detail, L["Delete team"], 100, 22, "danger")
    ed.delete:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -PAD, -36)
    ed.delete:SetScript("OnClick", function()
        local id = selectedId
        local g  = B.group(id)
        if not g then
            return
        end

        UI.confirm(L["Delete the raid group %s? Everyone on it is taken off it when you save."]:format(ns.EventGroups.displayName(g.name)),
            function()
                if B.deleteGroup(id) then
                    afterEdit()
                end
            end)
    end)

    ed.members = UI.newList(detail)
    ed.members.frame:SetPoint("TOPLEFT", detail, "TOPLEFT", PAD, -EDIT_H)
    ed.members.frame:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -PAD, -EDIT_H)
    ed.members.frame:SetHeight(S.ROW_HEIGHT + S.LIST_INSET)
    ed.members:SetColumns({ S.ROLE_COLUMN, { fill = true }, { width = 26, justify = "CENTER" },
        { width = 46, justify = "RIGHT" } })
    ed.members.drag = function(row)
        if not row.member then
            return nil
        end

        return { name = row.member, role = row.role, class = row.class, from = row.team }
    end
    -- The list is as tall as its rows: the wheel scrolls the board.
    if ed.members.scroll then
        ed.members.scroll:SetScript("OnMouseWheel", function(_, delta) wheel(delta) end)
    end
    -- Rows held back during a drag from this list arrive when it ends: the
    -- open card is then laid out again for them.
    local setRows = ed.members.SetRows
    ed.members.SetRows = function(self, rows)
        setRows(self, rows)
        if not self.deferred then
            layoutBoard(ed)
        end
    end

    -- Save, Revert, Export, Invite --------------------------------------
    ed.save = S.button(ed, L["Save"], 70, 22, "primary")
    ed.save:SetPoint("BOTTOMLEFT", ed, "BOTTOMLEFT", 0, 0)
    ed.save:SetScript("OnClick", function()
        letGo(ed.name)
        letGo(ed.size)
        B.save()
        redraw()
    end)

    ed.revert = S.button(ed, L["Revert"], 70, 22)
    ed.revert:SetPoint("LEFT", ed.save, "RIGHT", 6, 0)
    ed.revert:SetScript("OnClick", function()
        letGo(ed.name)
        letGo(ed.size)
        -- Only the draft: a save already sent goes on regardless.
        B.rebuild()
        if not saving then
            status = nil
        end
        slotNote = nil
        redraw()
    end)

    ed.export = S.button(ed, L["Export to website"], 130, 22)
    ed.export:SetPoint("LEFT", ed.revert, "RIGHT", 6, 0)
    ed.export:SetScript("OnClick", function()
        B.export()
        redraw()
    end)

    -- The open team's online members, as saved, and a line in guild chat.
    ed.invite = S.button(ed, L["Invite online"], 96, 22)
    ed.invite:SetPoint("LEFT", ed.export, "RIGHT", 6, 0)
    ed.invite:SetScript("OnClick", function()
        local id = selectedId
        if not id then
            return
        end
        local ok, why = ns.Invite.group(id)
        status = (ok and ns.C.ok or ns.C.warn) .. why .. "|r"
        redraw()
    end)
    ed.invite:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Invite the open team's online members, as saved, and announce it in guild chat."],
            1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    ed.invite:SetScript("OnLeave", function() GameTooltip:Hide() end)

    ed.status = S.text(ed, "", true)
    ed.status:SetPoint("LEFT", ed.invite, "RIGHT", 10, 0)
    -- Level with the buttons: half their height above the pane's bottom.
    ed.status:SetPoint("RIGHT", ed, "BOTTOMRIGHT", 0, 11)
    -- Two lines fit beside the buttons. A failure's reason comes last and
    -- is the part that says what to do, so it wraps rather than being cut.
    ed.status:SetWordWrap(true)
    if ed.status.SetMaxLines then
        ed.status:SetMaxLines(2)
    end

    -- Anything longer still (several reasons on a narrow window) is
    -- there in full on hover.
    ed.statusHover = CreateFrame("Frame", nil, ed)
    ed.statusHover:SetPoint("TOPLEFT", ed.status, "TOPLEFT", 0, 0)
    ed.statusHover:SetPoint("BOTTOMRIGHT", ed.status, "BOTTOMRIGHT", 0, 0)
    ed.statusHover:EnableMouse(true)
    ed.statusHover:SetScript("OnEnter", function(self)
        local text = ed.status:GetText()
        if not text or text == "" or (ed.status.IsTruncated and not ed.status:IsTruncated()) then
            return
        end

        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(text, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    ed.statusHover:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

local function refresh(pane)
    local blocked = blockedReason()

    pane.message:SetShown(blocked ~= nil)
    pane.editor:SetShown(blocked == nil)
    if blocked then
        -- The draft is kept: a permission that flickers during a roster
        -- re-read must not cost the builder their edits.
        pane.message:SetText(blocked)

        return
    end

    B.sync()

    local ed = pane.editor
    placeSplit(ed)

    local id = selectedId
    local g  = id and draft.cfg.groups[id] or nil
    local defs = B.buildDefs()
    local changed = {}
    for _, d in ipairs(defs) do
        changed[d.id] = true
    end

    drawRoster(ed, id, g)
    drawCards(ed, teamCounts(), changed)
    drawFields(ed, g)
    drawMembers(ed, id, g)
    layoutBoard(ed)

    local lines = {}
    if slotNote then
        lines[#lines + 1] = ns.C.warn .. slotNote .. "|r"
    end
    for _, w in ipairs(B.warnings(defs)) do
        lines[#lines + 1] = ns.C.warn .. w .. "|r"
    end
    if #lines == 0 then
        -- Nothing wrong: what the board is for, and that a drop is no save.
        lines[1] = S.hex.dim .. (next(draft.cfg.groups) == nil
            and L["Create a raid team with + New team, then drag players onto it."]
            or L["Drag players onto a team, from one team to another, or back to the roster to take them off. Nothing is sent until you Save."])
            .. "|r"
    end
    ed.warnLines = lines
    ed.warn:SetText(table.concat(lines, "  "))

    local dirty = #defs > 0
    ed.save:SetEnabled(dirty and not saving)
    ed.revert:SetEnabled(dirty)
    -- Invites go by the saved team, not the draft.
    ed.invite:SetEnabled(g ~= nil and ns.Invite ~= nil and ns.Config.groupView ~= nil
        and ns.Config.groupView(id) ~= nil and #ns.Invite.candidates(id) > 0)
    ed.status:SetText(B.statusLine(dirty))
end

-- Only in the sidebar for those who may build: the Guild Master, the
-- ranks the perms name and anyone granted it. The draft is kept while
-- the tab is hidden, should the right come back.
ns.UI.registerTab({
    id       = "builder",
    label    = ns.Lkey("Raid Builder"),
    short    = "Builder",
    group    = "raids",     -- 1.3.5: under Raids (it was Guild's)
    icon     = "Interface\\Icons\\INV_Misc_Wrench_01",
    order    = 3,
    shown    = function() return ns.Store.can(ns.me(), "build") end,
    noAccess = function() return L["You can't build raid groups."] end,
    build    = build,
    refresh  = refresh,
})
