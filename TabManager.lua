--[=[---------------------------------------------------------------------
  TabManager — the Guild Manager tab: the Guild Master's settings for
  the whole addon and a look at the storage they live in. (This
  client's own options are the Settings tab's, since 2.0.1.)

  WHAT IT CHANGES

    Ranks            which guild ranks may set other members' roles,
                     build raid groups, post bounties, manage bounties
                     (judge claims, remove anyone's), excommunicate, set
                     up raid events (the events, the lineup, recording
                     and correcting attendance), and (1.3.5) call to arms.
    Own role         whether members may set their own role.
    Bounty channel   the Discord channel claimers post their screenshot
                     in, named in every bounty message.
    Personal grants  one member given any of those seven rights, whatever
                     their rank. Rights are a character's own: an alt
                     linked to a right holder has only its own, and the
                     list offers its main's in one click (LINKED ALTS).
    Addon request    (1.3.6) the message the Addon Audit whispers to a
                     member asked to get the addon: the Guild Master's
                     words, or the default. Saved at once with Save
                     message, apart from the draft; Use the default
                     goes back to it.
    Remove all       the permissions, the raid groups, every role, every
                     raid event with its signups and attendance, every
                     alt link, every bounty and the excommunication list,
                     and 2.0.1's loot history, threshold, attunements,
                     professions and craft requests, for a guild that is
                     done with the addon.
                     Each member's own blocklist stays: it is theirs,
                     not the guild's, and never in the shared copy.

  Everyone can open the tab and read the settings, since "why can't I
  set my role?" is answered here, but only the Guild Master can change
  them. The disabled controls are for the reader, not the defence: every
  client checks for itself that a settings change came from the Guild
  Master (Config).

  A DRAFT, NOT LIVE EDITS

  Ticking a box or typing the channel changes a draft; nothing is saved
  until Save settings. A save reaches everyone online at once, and half
  a set of permissions should never be live. The draft holds only what
  this tab edits (the seven rank sets, own role, the channel), and Save
  stores only that (Config's perms item, and its J for Call to Arms, in
  the same message): each raid group is an item of
  its own, so one a builder saved while the Guild Master was still
  ticking boxes is kept rather than reverted. While the draft has no
  edits of its own it follows what is stored, so settings that reach
  this client after the tab is open (from a guildmate, at login) show at
  once. The channel box keeps what is being typed: a refresh writes the
  draft back into it only while it is not being typed in, and leaving it
  puts back the cleaned name Config would store.

  STORAGE

  Everything is in the shared copy every client running the addon keeps
  and syncs over addon messages (Config.lua): saving is instant and
  needs nobody else online. The permissions and the personal grants are
  one item, the Guild Master's; a grant saves that item at once, apart
  from the draft, with the ranks as they are stored. The Storage lines
  say who changed something last and when, and who else online runs the
  addon.

  The tab is one scrolling column: ten ranks, the grants and the storage
  lines do not fit the window's smallest size side by side. Its content
  is 592 wide there (2.0's 606 pane less the scroll bar; 1.x's was 522),
  and the rank and grant tables are laid out to fit that (W.layout, for
  the tests). The scroll bar is the skin's own flat one, and the grants
  are plain rows rather than the shared list widget: a list nested in
  this scroll would catch the mouse wheel and stop the page scrolling
  under it.

  LINKED ALTS

  Rights stay with the character that holds them (design/2.0.md §1): a
  raid leader who brings an alt can't set up the raid, place the lineup
  or record attendance on it. So under the grants come each right
  holder's linked alts (the guild's two-sided links, Alts: both
  characters' links agree and both are on the roster; a one-sided claim
  is no link) that lack a right their main holds, by rank, by grant or
  as the Guild Master: under a line naming their main ("Your linked
  alts" when it is one of this WoW account's characters, whichever of
  them is on), each with the rights it lacks and, for the Guild Master,
  one click: "Give the same rights", the alt's own grant
  (Config.setGrant, as Grant… saves one) with every right its main
  holds and it doesn't added to the ones it has. Nothing is taken from
  it, and the link and the rights are checked again at the click. An
  alt that holds them all needs nothing and is not listed. Past
  ALTS_SHOWN alts the list waits behind its header (a guild whose ranks
  give a right to most members but not to alts would otherwise bury the
  page under a line per alt); a click on the header shows or hides it.
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local S  = ns.Skin
local UI = ns.UI

local ROW_H   = 24      -- a rank row: the checkbox's frame is 24 high
local LINE_H  = 15      -- one line of small text
local GRANT_H = 18      -- a grant row: plain rows of the tab's own, not a list (1.x's list rows were 18)
local HEAD_H  = 24      -- a section heading and its rule
local GAP     = 12      -- above each section
local BAR_W   = 8
local WHEEL   = 40      -- pixels per mouse-wheel notch

-- The seven rights, in the rank table's order. field: the rank set in the
-- perms; key: the rank row's checkbox; letter: the personal grant; head:
-- the rank table's two-line header; label: the Grant… menu's line;
-- short: the grants table's header and the revoke menu's word; verb,
-- word and what: how messages say it. The newest go last (Raid leader,
-- 2.0; Call to Arms, 1.3.5, kept in Config's J item rather than the
-- perms), so the columns guild masters know stay where they were. The words
-- are keys (ns.Lkey), looked up where they are shown: L[r.head].
local RIGHTS = {
    { field = "ranksEdit",      key = "edit",   letter = "e", head = ns.Lkey("Set others'\nroles"),
      label = ns.Lkey("Edit others' roles"), short = ns.Lkey("Roles"),   verb = ns.Lkey("set other members' roles"),
      word = ns.Lkey("a role editor"), what = ns.Lkey("role editor") },
    { field = "ranksBuild",     key = "build",  letter = "b", head = ns.Lkey("Build raid\ngroups"),
      label = ns.Lkey("Build raid groups"),  short = ns.Lkey("Builder"), verb = ns.Lkey("build raid groups"),
      word = ns.Lkey("a raid builder"), what = ns.Lkey("raid builder") },
    { field = "ranksRaids",     key = "raids",  letter = "r", head = ns.Lkey("Raid\nleader"),
      label = ns.Lkey("Raid leader"),        short = ns.Lkey("Leader"),  verb = ns.Lkey("set up raids"),
      word = ns.Lkey("a raid leader"), what = ns.Lkey("raid leader") },
    { field = "ranksCta",       key = "cta",    letter = "c", head = ns.Lkey("Call to\nArms"),
      label = ns.Lkey("Call to Arms"),       short = ns.Lkey("CTA"),     verb = ns.Lkey("call to arms"),
      word = ns.Lkey("allowed to call to arms"), what = ns.Lkey("Call to Arms caller") },
}

-- The grants table's columns, and the order of the Grant… and revoke
-- menus: builder first, as the grants were always listed, then the rest
-- in the rank table's order. Also the order a linked alt's line names
-- the rights it lacks (LINKED ALTS).
local GRANT_ORDER = { "b", "e", "r", "c" }

local RIGHT = {}           -- letter -> its RIGHTS entry
for _, r in ipairs(RIGHTS) do
    RIGHT[r.letter] = r
end

-- Store.can's name for each right, by grant letter: what "Give the same
-- rights" asks of a main and its alt, whatever road the right came by.
local CAN = { b = "build", e = "editOthers", r = "raids", c = "cta" }

-- Linked alts listed under the grants before the list waits behind its
-- header (LINKED ALTS).
local ALTS_SHOWN = 6

-- Ranks table: the rank name, then the seven checkbox columns (each
-- RANK_W wide, its box centred under the header). Seven end at 582 px
-- and the grants' at 548: inside the 2.0 window's narrowest pane (about
-- 606 px, less the scroll bar), not the 1.x window's 522. (1.3.5's
-- seventh took them from 72 and 62.)
local RANK_NAME_X, RANK_NAME_W = 4, 112
local RANK_X0, RANK_W          = 120, 66
local RANK_HEAD_H              = 2 * LINE_H + 2
local RANK_X = {}
for i = 1, #RIGHTS do
    RANK_X[i] = RANK_X0 + (i - 1) * RANK_W
end

-- Grants table: x of the role icon, the name (to G_NAME_END), and the
-- seven rights' columns. The icon has a column of its own, the skin's
-- role column as the lists on the other tabs use it, so the names line
-- up whether or not the member has a role, and with the names there.
local G_ICON     = 6
local G_NAME     = G_ICON + S.ROLE_COLUMN.width
local G_NAME_END = 150
local G_X0, G_W  = 156, 56
local G_X = {}
for i = 1, #GRANT_ORDER do
    G_X[i] = G_X0 + (i - 1) * G_W
end

-- Storage: the explanation first, two lines at the window's narrowest,
-- then one line each.
local STORAGE_LINES = 6
local INTRO_H       = LINE_H * 2

-- Keys, looked up where shown (L[INTRO]).
local INTRO = ns.Lkey("Settings are shared between everyone running the addon, and saved on each of their computers. A guildmate who logs in gets them from whoever is online.")

local REMOVED = ns.Lkey("All INNOMINATE shared settings, roles, raid groups, raid events and character links are removed.")

local W = {}             -- the widgets, made once by build()
local draft              -- the unsaved edits: the seven rank sets, ownRole, discord
local base               -- the stored permissions the draft was built from
local saving   = false   -- a Save settings is out
local removing = false   -- a Remove all is out
local saveMsg, grantMsg, removeMsg   -- each action's last result: { text, colour }
-- The linked alts under the grants: nil while ALTS_SHOWN decides whether
-- they show, true or false once their header has been clicked.
local altsOpen

-- Assigned further down. Declared here because the actions and the
-- controls built before it all call it.
local refresh

-- ---------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------

local function canManage()
    local me = ns.me()

    return me ~= nil and ns.Store.can(me, "manage") == true
end

--- The settings as stored: this client's copy of the shared config.
local function storedConfig()
    return ns.Config.get()
end

local function count(t)
    local n = 0
    for _ in pairs(t or {}) do
        n = n + 1
    end

    return n
end

local function copySet(set)
    local out = {}
    for k, v in pairs(set or {}) do
        if v then
            out[k] = true
        end
    end

    return out
end

--- A member's seven grant letters, copied: { b, e, m, p, r, x, c = true? }.
local function flagsOf(name)
    local flags = ns.Store.tagOf(name).flags or {}
    local out = {}
    for _, letter in ipairs(GRANT_ORDER) do
        out[letter] = flags[letter] == true or nil
    end

    return out
end

local function anyFlag(flags)
    for _, letter in ipairs(GRANT_ORDER) do
        if flags[letter] then
            return true
        end
    end

    return false
end

--- The guild's rank indexes as a set, or nil while the ranks are not
--- known (nil means "don't filter", never "no ranks").
local function knownRanks()
    local ranks = ns.Store.ranks()
    if #ranks == 0 then
        return nil
    end

    local set = {}
    for _, r in ipairs(ranks) do
        set[r.index] = true
    end

    return set
end

-- A rank set as a comparable string, "0125".
local function digits(set, known)
    local out = {}
    for i = 0, 9 do
        if set and set[i] and (not known or known[i]) then
            out[#out + 1] = tostring(i)
        end
    end

    return table.concat(out)
end

-- Ranks the guild no longer has are left out of the comparison: they
-- are dropped on save, and must not make an untouched page "unsaved".
-- The channel compares as Config would store it, so typing a space
-- after it, or emptying a box that held the default, is no edit.
local function permKey(t, known)
    local parts = {}
    for i, r in ipairs(RIGHTS) do
        parts[i] = digits(t[r.field], known)
    end
    parts[#parts + 1] = t.ownRole ~= false and "1" or "0"

    return table.concat(parts, "|")
end

local function permsOf(cfg)
    local out = { ownRole = cfg.ownRole ~= false }
    for _, r in ipairs(RIGHTS) do
        out[r.field] = copySet(cfg[r.field])
    end

    return out
end

local function isDirty(cfg)
    if not draft then
        return false
    end

    local known = knownRanks()

    return permKey(draft, known) ~= permKey(cfg or storedConfig(), known)
end

local function rebuildDraft(cfg)
    draft = permsOf(cfg)
    base  = permsOf(cfg)
end

--- Follow the stored settings, except while the Guild Master has edits
--- of their own. Anyone who cannot edit always sees what is stored.
--
-- "Has edits" is the draft against what it was built from, not against
-- what is stored now: compared with the latter, a clean draft would look
-- edited the moment newer settings arrived, and stop following.
local function syncDraft(cfg, editable)
    if not draft or not editable then
        return rebuildDraft(cfg)
    end

    local known = knownRanks()
    local key   = permKey(draft, known)

    -- Untouched, or the stored settings have caught up with the edits
    -- (the save landed): either way there is nothing of the GM's to keep.
    if key == permKey(base, known) or key == permKey(cfg, known) then
        rebuildDraft(cfg)
    end
end

--- What Save settings stores: the draft, less the ranks the guild no
--- longer has, or deleting a rank and later adding one would hand the
--- new rank the old one's rights without anyone ticking a box.
local function draftPerms()
    local known = knownRanks()
    local out   = permsOf(draft)

    if known then
        for _, r in ipairs(RIGHTS) do
            local set = out[r.field]
            for i in pairs(set) do
                if not known[i] then
                    set[i] = nil
                end
            end
        end
    end

    return out
end

--- Anything Remove all would take from the permissions: a raid group,
--- a personal grant, or settings other than the defaults it puts back.
local function hasSettings(cfg)
    if next(cfg.groups or {}) ~= nil or next(cfg.grants or {}) ~= nil or cfg.ownRole == false then
        return true
    end

    for _, r in ipairs(RIGHTS) do
        if digits(cfg[r.field]) ~= "" then
            return true
        end
    end

    return false
end

--- Anything at all for Remove all to take: the settings, a role, a
--- raid event
--- or anything of one. Not the alt links: Remove all takes them too, but
--- every character logged in publishes its own again at once (the Guild
--- Master's among them, design/2.0.md §2), so counting them would leave
--- the button on for good. 2.0.1: the loot history (sessions, edits,
--- audit entries), the loot threshold, craft requests and claims; not
--- attunements or professions, which each character publishes again as
--- it does its alt link; and the guild bank (a tab or the gold: it is
--- only shared again when someone opens the bank).
local function hasData(cfg)
    local stamps = ns.Config.stamps() or {}

    return hasSettings(cfg)
        or (stamps.roles or 0) > 0
        or (stamps.events or 0) > 0 or (stamps.signups or 0) > 0 or (stamps.lineup or 0) > 0
        or (stamps.records or 0) > 0 or (stamps.finals or 0) > 0
        or (stamps.lootSessions or 0) > 0 or (stamps.lootEdits or 0) > 0 or (stamps.audits or 0) > 0
        or stamps.threshold ~= nil
        or (stamps.requests or 0) > 0 or (stamps.craftClaims or 0) > 0
        or (stamps.bankTabs or 0) > 0 or stamps.bankGold ~= nil
end

local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function msgText(msg)
    if not msg then
        return ""
    end

    return (msg.colour or S.hex.dim) .. msg.text .. "|r"
end

-- Days as well as hours: the settings can sit unchanged for weeks.
local function ago(t)
    local s = math.max(0, ns.now() - t)

    if s < 90 then
        return L["just now"]
    elseif s < 3600 then
        return L["%d min ago"]:format(math.floor(s / 60 + 0.5))
    end

    local hours = math.floor(s / 3600 + 0.5)
    if hours < 24 then
        return L["%d h ago"]:format(hours)
    end

    local days = math.max(1, math.floor(s / 86400 + 0.5))

    return (days == 1 and L["%d day ago"] or L["%d days ago"]):format(days)
end

--- Grey out a control, label included: a checkbox's label is our own
--- fontstring and does not dim with the box.
local function enable(control, on)
    on = on and true or false

    -- SetEnabled first: the skin's buttons dim their label on it.
    if control.SetEnabled then
        control:SetEnabled(on)
    elseif on then
        control:Enable()
    else
        control:Disable()
    end

    if control.text then
        control.text:SetTextColor(unpack(on and S.colour.text or S.colour.dim))
    end

    -- The skin's edit box has no disabled look: one that refuses focus
    -- would still be a live raised panel. Off, it goes flat with a faded
    -- edge and dim text. Repainted on every call, so the edge is right
    -- whatever last touched it (lit while the GM is typing in it).
    if control.isEditBox then
        local edge = S.colour.edge
        control:SetTextColor(unpack(on and S.colour.text or S.colour.dim))
        control:SetBackdropColor(unpack(on and S.colour.bgRaised or S.colour.bg))
        if not on then
            control:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4] * 0.4)
        elseif control:HasFocus() then
            control:SetBackdropBorderColor(unpack(S.colour.edgeLit))
        else
            control:SetBackdropBorderColor(unpack(edge))
        end
    end
end

--- The one member a typed name means: an exact full or short name,
--- else the only short name containing it. nil and why otherwise.
local function findMember(typed)
    typed = trim(typed or "")
    if typed == "" then
        return nil, L["Type a member's name first."]
    end

    local text  = typed:lower()
    -- The typed text goes back into a message: a "|" in it would start
    -- an escape code there.
    local shown = typed:gsub("|", "||")
    local exact, partial = {}, {}

    for _, m in ipairs(ns.Store.members()) do
        local full  = m.name:lower()
        local short = ns.shortName(m.name):lower()

        if full == text or short == text then
            exact[#exact + 1] = m
        elseif short:find(text, 1, true) then
            partial[#partial + 1] = m
        end
    end

    local found = #exact > 0 and exact or partial
    if #found == 1 then
        return found[1]
    elseif #found == 0 then
        return nil, L["Nobody in the guild matches \"%s\"."]:format(shown)
    end

    return nil, L["%d members match \"%s\": type more of the name."]:format(#found, shown)
end

--- "a", "a and b", "a, b and c".
local function andList(list)
    if #list < 2 then
        return list[1] or ""
    end

    return L["%s and %s"]:format(table.concat(list, ", ", 1, #list - 1), list[#list])
end

--- The rights a member holds now, by whatever road (rank, grant, Guild
--- Master): { [letter] = true }.
local function rightsOf(name)
    local out = {}
    for _, letter in ipairs(GRANT_ORDER) do
        if ns.Store.can(name, CAN[letter]) then
            out[letter] = true
        end
    end

    return out
end

--- What "Give the same rights" adds to alt's grant: each right main
--- holds and alt doesn't, { [letter] = true } (empty: nothing to give).
local function sameRights(main, alt)
    local theirs, its = rightsOf(main), rightsOf(alt)
    local give = {}
    for _, letter in ipairs(GRANT_ORDER) do
        if theirs[letter] and not its[letter] then
            give[letter] = true
        end
    end

    return give
end

--- The right holders' linked alts that lack one of their main's rights
--- (LINKED ALTS): { { main = full name, alt = its roster record, give =
--- sameRights } }, the mains in roster order, each one's alts by name.
--- A main is a character no link makes an alt; its alts are the ones
--- both ends of a link agree on (Alts.charactersOf, Alts.linked).
local function linkedAlts()
    local Alts, Store = ns.Alts, ns.Store
    local out = {}
    if not (Alts and Alts.charactersOf and Alts.isAlt and Alts.linked) then
        return out
    end

    for _, m in ipairs(Store.members()) do
        if not Alts.isAlt(m.name) then
            local chars = Alts.charactersOf(m.name)
            for i = 2, #chars do
                local a = Store.member(chars[i])
                if a and Alts.linked(a.name, m.name) then
                    local give = sameRights(m.name, a.name)
                    if next(give) ~= nil then
                        out[#out + 1] = { main = m.name, alt = a, give = give }
                    end
                end
            end
        end
    end

    return out
end

-- ---------------------------------------------------------------------
-- Actions
-- ---------------------------------------------------------------------

local function save()
    if not canManage() or saving or not isDirty() or not knownRanks() then
        return
    end

    local perms = draftPerms()

    -- Config stores it here and tells everyone online at once. Its answer
    -- may come before setPerms returns: the flag is set first.
    saving  = true
    saveMsg = nil
    ns.Config.setPerms(perms.ranksEdit, perms.ranksBuild, perms.ownRole, nil, function(ok, reason)
        saving = false
        if ok then
            saveMsg = { text = L["Saved, and sent to everyone online with the addon."], colour = S.hex.ok }
        else
            saveMsg = { text = reason or L["Not saved."], colour = ns.C.warn }
        end
        refresh()
    end, {
        ranksRaids     = perms.ranksRaids,
        ranksCta       = perms.ranksCta,
    })

    refresh()
end

local function revert()
    -- Out of the channel box first: leaving it writes what was typed to
    -- the draft, which the rebuild then replaces.
    rebuildDraft(storedConfig())
    saveMsg = nil
    refresh()
end

--- Save one member's grants: flags is the whole set, { b, e, m, p, r, x },
--- or nil for none.
local function submitGrant(name, flags, okText)
    grantMsg = { text = L["Saving…"] }
    ns.Config.setGrant(name, flags, function(ok, reason)
        if ok then
            grantMsg = { text = okText, colour = S.hex.ok }
        else
            grantMsg = { text = reason or L["Not saved."], colour = ns.C.warn }
        end
        refresh()
    end)

    refresh()
end

--- Give one member one right. The grant menu's choice: every check is
--- made again here, at the click.
local function grant(name, letter)
    -- Before the guild has answered there is no list of grants to show,
    -- and no way to say a member has one already.
    if not canManage() or ns.Store.source() == "none" then
        return
    end

    local short, right = ns.shortName(name), RIGHT[letter]

    if ns.Store.isGM(name) then
        grantMsg = { text = L["%s is the Guild Master and can already do everything."]:format(short), colour = ns.C.warn }

        return refresh()
    end

    -- All seven copied before one is set: the item holds the member's
    -- whole set, and a flag left out would be revoked.
    local flags = flagsOf(name)
    if flags[letter] then
        grantMsg = { text = L["%s is already %s."]:format(short, L[right.word]) }

        return refresh()
    end

    W.search:SetText("")
    W.search:ClearFocus()

    flags[letter] = true
    submitGrant(name, flags, L["%s is now %s."]:format(short, L[right.word]))
end

--- Grant…: the member the box names, then a menu of the seven rights,
--- the ones they hold already greyed out.
local function grantMenu()
    if not canManage() or ns.Store.source() == "none" then
        return
    end

    local m, why = findMember(W.search:GetText())
    if not m then
        grantMsg = { text = why, colour = ns.C.warn }

        return refresh()
    end

    local name, short = m.name, ns.shortName(m.name)

    if ns.Store.isGM(name) then
        grantMsg = { text = L["%s is the Guild Master and can already do everything."]:format(short), colour = ns.C.warn }

        return refresh()
    end

    local flags = flagsOf(name)
    local items = {}
    for _, letter in ipairs(GRANT_ORDER) do
        local r = RIGHT[letter]
        local held = flags[letter] == true
        items[#items + 1] = {
            label    = L[r.label],
            letter   = letter,
            disabled = held,
            tip      = held and L["%s is already %s."]:format(short, L[r.word])
                or L["Lets %s %s, whatever their rank."]:format(short, L[r.verb]),
            onClick  = function() grant(name, r.letter) end,
        }
    end

    grantMsg = nil
    UI.actionMenu(W.grant, L["Grant %s"]:format(short), items)
    refresh()
end

--- Take one right back, after a yes. The flags are read again at the
--- yes: another grant may have been saved while the question was up.
local function revokeOne(name, letter)
    local short, right = ns.shortName(name), RIGHT[letter]

    UI.confirm(L["Revoke %s's personal grant to %s?\n\nWhat their rank allows still applies."]:format(
        short, L[right.verb]), function()
        if not canManage() then
            return
        end

        local flags = flagsOf(name)
        if not flags[letter] then
            grantMsg = { text = L["%s is not %s by a grant any more."]:format(short, L[right.word]) }

            return refresh()
        end

        flags[letter] = nil
        submitGrant(name, anyFlag(flags) and flags or nil,
            L["%s's grant to %s is revoked."]:format(short, L[right.verb]))
    end)
end

local function revokeAll(name)
    local flags = flagsOf(name)
    local short = ns.shortName(name)
    local what  = {}

    for _, letter in ipairs(GRANT_ORDER) do
        if flags[letter] then
            what[#what + 1] = L[RIGHT[letter].what]
        end
    end

    UI.confirm(L["Revoke %s's personal grants (%s)?\n\nWhat their rank allows still applies."]:format(
        short, table.concat(what, ", ")), function()
        if not canManage() then
            return
        end

        submitGrant(name, nil, L["%s's personal grants are revoked."]:format(short))
    end)
end

--- A grant row's click: revoke one of the rights held, or all of them.
local function revokeMenu(row, name)
    if not canManage() then
        return
    end

    local flags = flagsOf(name)
    local items = {}
    for _, letter in ipairs(GRANT_ORDER) do
        if flags[letter] then
            items[#items + 1] = {
                label   = L["Revoke %s"]:format(L[RIGHT[letter].short]),
                letter  = letter,
                tip     = L["Takes away the grant to %s. What their rank allows still applies."]:format(
                    L[RIGHT[letter].verb]),
                onClick = function() revokeOne(name, letter) end,
            }
        end
    end
    items[#items + 1] = {
        label   = L["Revoke all"],
        tip     = L["Takes away every personal grant %s holds."]:format(ns.shortName(name)),
        onClick = function() revokeAll(name) end,
    }

    UI.actionMenu(row, ns.shortName(name), items)
end

--- "Give the same rights": a linked alt's line clicked (LINKED ALTS).
--- The alt's own grant gets every right its main holds and it doesn't,
--- its other grants kept; the link and the rights are read again here,
--- at the click.
local function giveSame(main, alt)
    if not canManage() or ns.Store.source() == "none" then
        return
    end

    local mainShort, altShort = ns.shortName(main), ns.shortName(alt)

    if not (ns.Alts and ns.Alts.linked(alt, main)) then
        grantMsg = { text = L["%s isn't linked to %s any more: both their alt links have to say so."]:format(
            altShort, mainShort), colour = ns.C.warn }

        return refresh()
    end

    local give = sameRights(main, alt)
    if next(give) == nil then
        grantMsg = { text = L["%s already has every right %s has."]:format(altShort, mainShort) }

        return refresh()
    end

    -- The whole set, as grant() sends it: what the alt has, and the rest.
    local flags = flagsOf(alt)
    for letter in pairs(give) do
        flags[letter] = true
    end
    submitGrant(alt, flags, L["%s now has the same rights as %s."]:format(altShort, mainShort))
end

local function removeEverything()
    if not canManage() or removing then
        return
    end

    removing  = true
    removeMsg = { text = L["Removing…"] }

    -- Config's answer may come before resetAll returns.
    ns.Config.resetAll(function(ok, reason)
        removing = false
        if ok then
            removeMsg = { text = L[REMOVED], colour = S.hex.ok }
        else
            removeMsg = { text = reason or L["Nothing was removed."], colour = ns.C.warn }
        end
        refresh()
    end)

    refresh()
end

local function removeAll()
    if not canManage() or removing then
        return
    end

    UI.confirm("Usunac WSZYSTKIE wspolne dane INNOMINATE (role, grupy, rajdy, frekwencje, loot, profesje, linki altow, uprawnienia)? Dotyczy to calej gildii i jest nieodwracalne.",
        function()
            -- The second question waits a frame: asked from inside the
            -- first one's Yes, the same popup would be shown and then
            -- closed by the click that is still finishing.
            ns.Performance.after("Timer TabManager:836", 0, function()
                UI.confirm("Na pewno usunac wszystkie wspolne dane gildii? Nie mozna tego cofnac.",
                    removeEverything)
            end)
        end)
end

-- ---------------------------------------------------------------------
-- Rows
-- ---------------------------------------------------------------------

local function rankAllowed(index, field)
    if index == 0 then
        return true
    end

    return draft ~= nil and draft[field][index] == true
end

local function setRank(index, field, value)
    -- The boxes are disabled for anyone else; this is the backstop.
    if not canManage() or not draft or index == nil or index == 0 then
        return
    end

    draft[field][index] = value or nil
    saveMsg = nil
end

local function rankRow(i)
    local row = W.rankRows[i]
    if row then
        return row
    end

    row = CreateFrame("Frame", nil, W.content)
    row:SetHeight(ROW_H)

    row.name = S.text(row, "", false, "GameFontHighlight")
    row.name:SetPoint("LEFT", row, "LEFT", RANK_NAME_X, 0)
    row.name:SetWidth(RANK_NAME_W)
    row.name:SetWordWrap(false)

    -- The boxes read row.index when clicked: rows are reused, and a
    -- row's rank changes when the guild's ranks do. row.edit, row.build,
    -- Only active raid / guild administration rights are displayed.
    row.boxes = {}
    for c, r in ipairs(RIGHTS) do
        local field = r.field
        local box = S.checkbox(row, "",
            function() return rankAllowed(row.index, field) end,
            function(v) setRank(row.index, field, v) end,
            function() refresh() end)
        box:SetPoint("LEFT", row, "LEFT", RANK_X[c] + RANK_W / 2 - 12, 0)
        row[r.key] = box
        row.boxes[c] = box
    end

    W.rankRows[i] = row

    return row
end

local function paintBand(row)
    if row.header then
        row.band:SetColorTexture(S.colour.edge[1], S.colour.edge[2], S.colour.edge[3], 0.08)
        row.band:Show()
    else
        row.band:Hide()
    end
end

local function grantRow(i)
    local row = W.grantRows[i]
    if row then
        return row
    end

    row = CreateFrame("Button", nil, W.content)
    row:SetHeight(GRANT_H)

    row.band = row:CreateTexture(nil, "BACKGROUND")
    row.band:SetAllPoints()

    row.icon = S.text(row, "")
    row.icon:SetPoint("LEFT", row, "LEFT", G_ICON, 0)
    row.icon:SetWidth(G_NAME - G_ICON - 6)   -- the 6 px the lists keep between cells

    row.name = S.text(row, "")
    row.name:SetWordWrap(false)

    -- One cell per right, by grant letter.
    row.cell = {}
    for c, letter in ipairs(GRANT_ORDER) do
        local fs = S.text(row, "")
        fs:SetPoint("LEFT", row, "LEFT", G_X[c], 0)
        fs:SetWidth(G_W)
        fs:SetJustifyH("CENTER")
        fs:SetWordWrap(false)
        row.cell[letter] = fs
    end

    row.right = S.text(row, "", true)
    row.right:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.right:SetJustifyH("RIGHT")

    -- A linked alt's line (LINKED ALTS): its main and what it lacks, from
    -- where the rights' columns start up to the hint on the right.
    row.note = S.text(row, "", true)
    row.note:SetPoint("LEFT", row, "LEFT", G_X0, 0)
    row.note:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
    row.note:SetWordWrap(false)

    row:SetScript("OnEnter", function(self)
        if self.onClick then
            self.band:SetColorTexture(unpack(S.colour.bgHover))
            self.band:Show()
        end
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.tip.title, 1, 1, 1)
            for _, line in ipairs(self.tip.lines) do
                GameTooltip:AddLine(line, S.colour.text[1], S.colour.text[2], S.colour.text[3], true)
            end
            GameTooltip:Show()
            self.tipShown = true
        end
    end)
    row:SetScript("OnLeave", function(self)
        paintBand(self)
        if self.tipShown then
            self.tipShown = nil
            GameTooltip:Hide()
        end
    end)
    row:SetScript("OnClick", function(self)
        if self.onClick then
            self.onClick(self)
        end
    end)

    W.grantRows[i] = row

    return row
end

--- One grants row: the header, a member, a linked alt (note: its line
--- in place of the cells), or (message set) one line of text across the
--- table, starting where the names do. tip: { title, lines } on hover.
local function grantLine(i, line)
    local row = grantRow(i)
    row.header, row.onClick, row.tip = line.header == true, line.onClick, line.tip

    local colour = row.header and S.colour.gold or S.colour.text
    row.name:SetTextColor(unpack(colour))
    row.note:SetTextColor(unpack(row.header and S.colour.gold or S.colour.dim))
    row.note:SetText(line.note or "")

    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row, "LEFT", G_NAME, 0)
    if line.message then
        row.name:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        row.name:SetWidth(0)
    else
        row.name:SetWidth(G_NAME_END - G_NAME)
    end

    row.icon:SetText(line.icon or "")
    row.name:SetText(line.message or line.name or "")
    for _, letter in ipairs(GRANT_ORDER) do
        local fs = row.cell[letter]
        fs:SetTextColor(unpack(colour))
        fs:SetText(line.cells and line.cells[letter] or "")
    end
    row.right:SetText(line.right or "")

    paintBand(row)
    row:Show()

    return row
end

--- Is this character one of ours: the one logged in, or another of this
--- WoW account's characters in the guild (its local list, by GUID, so a
--- rename keeps it)? "Your" is the player's, whichever of them is on.
local function isMine(name)
    if name == ns.me() then
        return true
    end

    local m = ns.Store.member(name)
    if not (m and m.guid) then
        return false
    end
    -- Alts.mine: the local list, and the account's characters the roster
    -- has by GUID that haven't logged in on 2.0 yet.
    for _, c in ipairs(ns.Alts.mine()) do
        if c.guid == m.guid then
            return true
        end
    end

    return false
end

--- The line over one main's linked alts (LINKED ALTS): whose they are.
local function mainLine(main)
    local whose = isMine(main) and L["Your linked alts"] or L["%s's linked alts"]:format(ns.shortName(main))

    return { message = S.hex.dim .. whose .. "|r" }
end

--- A linked alt's line (LINKED ALTS), from linkedAlts()'s entry, under
--- its main's line: its role icon and name, the rights it lacks, and for
--- the Guild Master the one-click Give the same rights.
local function altLine(entry, manage)
    local main, alt = entry.main, entry.alt.name
    local mainShort, altShort = ns.shortName(main), ns.shortName(alt)

    local shorts, verbs = {}, {}
    for _, letter in ipairs(GRANT_ORDER) do
        if entry.give[letter] then
            shorts[#shorts + 1] = L[RIGHT[letter].short]
            verbs[#verbs + 1] = L[RIGHT[letter].verb]
        end
    end

    local lines = {
        L["%s is %s's alt: both their alt links say so. Rights are each character's own, so an alt holds none of its main's through the link."]:format(
            altShort, mainShort),
    }
    if manage then
        lines[2] = L["One click lets %s %s, as %s can, through a personal grant of its own (its other grants stay)."]:format(
            altShort, andList(verbs), mainShort)
    else
        lines[2] = L["%s can %s; %s can't."]:format(mainShort, andList(verbs), altShort)
    end

    return {
        icon    = S.roleIcon(ns.Store.tagOf(alt).role),
        name    = UI.classColoured(alt, entry.alt.class),
        note    = L["lacks %s"]:format(table.concat(shorts, ", ")),
        right   = manage and (S.hex.gold .. L["Give the same rights"] .. "|r") or "",
        onClick = manage and function() giveSame(main, alt) end or nil,
        tip     = { title = manage and L["Give the same rights"] or L["A linked alt"], lines = lines },
    }
end

-- ---------------------------------------------------------------------
-- Storage lines
-- ---------------------------------------------------------------------

--- The newest change to anything shared (a deleted group counts): its
--- stamp { t, by }, or nil when nothing has been saved.
local function lastChange()
    local stamps = ns.Config.stamps() or {}

    return stamps.newest
end

local function changeLine()
    local last = lastChange()
    if not last then
        return S.hex.dim .. L["Nothing saved yet."] .. "|r"
    end

    local who = type(last.by) == "string" and ns.shortName(last.by) or L["someone"]

    return L["Last change: %s, %s"]:format(who, ago(last.t))
end

--- Everyone else online running the addon: who the shared copy is
--- compared with.
local function peersLine()
    local names = {}
    for name in pairs((ns.Comms and ns.Comms.peers and ns.Comms.peers()) or {}) do
        names[#names + 1] = ns.shortName(name)
    end
    table.sort(names)

    return L["Others online with the addon: %s"]:format(
        #names > 0 and table.concat(names, ", ") or (S.hex.dim .. L["nobody"] .. "|r"))
end

local function sourceLine(source)
    if source == "shared" then
        return L["Saved on this computer, and kept in step with everyone online."]
    end

    return S.hex.dim .. L["Still asking the guild for its copy…"] .. "|r"
end

--- The Storage lines, in order: the explanation, the last change, the
--- raid groups, the roles, who else runs the addon, and this copy.
local function storageLines(cfg, source)
    local Store = ns.Store
    local lines = { L[INTRO], changeLine(), L["Raid groups defined: %d"]:format(count(cfg.groups)) }

    if source == "none" then
        lines[4] = L["Members with a role: %s"]:format(S.hex.dim .. L["not known yet"] .. "|r")
    else
        local n = 0
        for _, m in ipairs(Store.members()) do
            if m.tag and m.tag.role then
                n = n + 1
            end
        end
        lines[4] = L["Members with a role: %d of %d"]:format(n, #Store.members())
    end

    lines[5] = peersLine()
    lines[6] = sourceLine(source)

    return lines
end

-- ---------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------

local function syncBar()
    local range = W.scroll:GetVerticalScrollRange() or 0

    W.bar:SetMinMaxValues(0, range)
    W.bar:SetShown(range > 0)
    if W.scroll:GetVerticalScroll() > range then
        W.bar:SetValue(range)
    end
end

refresh = function()
    local content = W.content
    if not content then
        return
    end

    local Store    = ns.Store
    local cfg      = storedConfig()
    local manage   = canManage()
    local inGuild  = ns.myGuild() ~= nil
    local known    = knownRanks()
    local ranks    = Store.ranks()
    local source = Store.source()

    syncDraft(cfg, manage)

    local dirty = manage and isDirty(cfg)

    -- Everything is placed top-down on each refresh: the number of ranks
    -- and grants decides where every later section starts. A wide one
    -- runs to the right edge from its own top (TOPRIGHT, not RIGHT: the
    -- right edge's midpoint is the content's, half the page down, and
    -- with the top that would say how tall the row is).
    local y = 0
    local function place(region, x, height, wide)
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
        if wide then
            region:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, -y)
        end
        y = y + height
    end

    -- Who may change things --------------------------------------------
    local notice
    if not inGuild then
        notice = S.hex.dim .. L["You're not in a guild."] .. "|r"
    elseif not manage then
        notice = S.hex.dim .. L["Only the Guild Master can change these settings."] .. "|r"
    else
        notice = S.hex.dim .. L["Changes apply to the whole guild once you press Save settings."] .. "|r"
    end
    W.notice:SetText(notice)
    place(W.notice, 0, LINE_H + 2, true)

    -- Permissions -------------------------------------------------------
    y = y + GAP
    place(W.permHeading, 0, HEAD_H)

    W.colRank:SetShown(#ranks > 0)
    for _, head in ipairs(W.rankHeads) do
        head:SetShown(#ranks > 0)
    end
    W.gmNote:SetShown(#ranks > 0)
    W.noRanks:SetShown(#ranks == 0)

    if #ranks > 0 then
        place(W.colRank, RANK_NAME_X, 0)
        for c, head in ipairs(W.rankHeads) do
            place(head, RANK_X[c], c == #W.rankHeads and RANK_HEAD_H or 0)
        end
    else
        place(W.noRanks, 4, LINE_H + 4, true)
    end

    for i, rank in ipairs(ranks) do
        local row = rankRow(i)
        local gm  = rank.index == 0

        row.index = rank.index
        row:Show()
        place(row, 0, ROW_H, true)

        row.name:SetText(rank.name or "")
        for _, box in ipairs(row.boxes) do
            box:Sync()
            enable(box, manage and not gm)
        end
    end
    for i = #ranks + 1, #W.rankRows do
        W.rankRows[i]:Hide()
    end

    if #ranks > 0 then
        place(W.gmNote, RANK_NAME_X, LINE_H + 2, true)
    end

    y = y + 4
    place(W.ownRole, 0, ROW_H)
    W.ownRole:Sync()
    enable(W.ownRole, manage)
    place(W.ownHint, 30, LINE_H + 6, true)

    place(W.save, 0, 22 + 4)
    enable(W.save, manage and dirty and not saving and known ~= nil)
    enable(W.revert, manage and dirty and not saving)

    local status = ""
    if saving then
        status = S.hex.dim .. L["Saving…"] .. "|r"
    elseif saveMsg then
        status = msgText(saveMsg)
    elseif dirty then
        status = S.hex.gold .. L["Unsaved changes"] .. "|r"
    end
    W.saveStatus:SetText(status)

    -- Gildyjne prawa awansu / degradacji sa nadawane przez oryginalny
    -- system WoW (nie sa uprawnieniami roli INNOMINATE). W Forever
    -- addon nie moze bezposrednio zapisac flag ani rangi innej postaci.
    -- Pokaz rzeczywiste prawa i otworz oficjalny panel nadawania.
    local rankAdmin = ns.RankAdmin
    local showRankAdmin = inGuild and rankAdmin and rankAdmin.canView()
    W.nativeHeading:SetShown(showRankAdmin)
    W.nativeRule:SetShown(showRankAdmin)
    W.nativeHint:SetShown(showRankAdmin)
    W.nativeButton:SetShown(showRankAdmin)
    if showRankAdmin then
        y = y + GAP
        place(W.nativeHeading, 0, HEAD_H)
        W.nativeHint:SetText("Nadawanie prawa awansu i degradacji odbywa sie w oknie gildii WoW (J > Zarzadzanie rangami). Opcje Promote / Demote sa uprawnieniami serwera, nie samego addonu.")
        place(W.nativeHint, 0, 35, true)
        local visible = 0
        for i, rank in ipairs(ranks) do
            local row = W.nativeRankRows[i]
            if not row then
                row = S.text(content, "", true)
                row:SetWordWrap(false)
                W.nativeRankRows[i] = row
            end
            local flags = rankAdmin.nativeFlags(rank.index)
            local label = (rank.name or "Ranga") .. ":  "
            if rank.index == 0 then
                label = label .. "|cff8fe0a2GM - pelne uprawnienia|r"
            elseif flags then
                label = label .. (flags.promote and "|cff8fe0a2Awans TAK|r" or "|cffb2b6b0Awans NIE|r")
                    .. "  /  " .. (flags.demote and "|cff8fe0a2Degradacja TAK|r" or "|cffb2b6b0Degradacja NIE|r")
            else
                label = label .. "|cffb2b6b0Sprawdz w oknie gildii|r"
            end
            row:SetText(label)
            row:Show()
            place(row, 4, LINE_H + 2, true)
            visible = i
        end
        for i = visible + 1, #W.nativeRankRows do W.nativeRankRows[i]:Hide() end
        place(W.nativeButton, 4, 26)
        W.nativeButton:SetText(manage and "Nadaj prawa w gildii (J)" or "Zobacz prawa w gildii (J)")
        enable(W.nativeButton, true)
    else
        for _, row in ipairs(W.nativeRankRows) do row:Hide() end
    end

    -- Personal grants ---------------------------------------------------
    y = y + GAP
    place(W.grantHeading, 0, HEAD_H)

    W.grantHint:SetText(manage
        and L["Rights a member holds whatever their rank. Click a member to revoke one."]
        or L["Members the Guild Master gave a right of their own, whatever their rank."])
    place(W.grantHint, 0, LINE_H + 4, true)

    local n = 0
    if source == "none" then
        n = 1
        place(grantLine(n, { message = S.hex.dim .. L["Not known yet: still asking the guild."] .. "|r" }),
            0, GRANT_H, true)
    else
        local granted = {}
        for _, m in ipairs(Store.members()) do
            local tag   = Store.tagOf(m.name)
            local flags = tag.flags or {}
            if anyFlag(flags) then
                granted[#granted + 1] = { m = m, role = tag.role, flags = flags }
            end
        end

        if #granted == 0 then
            n = 1
            place(grantLine(n, { message = S.hex.dim .. L["Nobody has a personal grant."] .. "|r" }), 0, GRANT_H, true)
        else
            local heads = {}
            for _, letter in ipairs(GRANT_ORDER) do
                heads[letter] = L[RIGHT[letter].short]
            end
            n = 1
            place(grantLine(n, { header = true, name = L["Name"], cells = heads }), 0, GRANT_H, true)

            for _, g in ipairs(granted) do
                local name = g.m.name
                local cells = {}
                for _, letter in ipairs(GRANT_ORDER) do
                    cells[letter] = g.flags[letter] and L["yes"] or ""
                end
                n = n + 1
                place(grantLine(n, {
                    icon    = S.roleIcon(g.role),
                    name    = UI.classColoured(name, g.m.class),
                    cells   = cells,
                    right   = manage and L["revoke"] or "",
                    onClick = manage and function(row) revokeMenu(row, name) end or nil,
                }), 0, GRANT_H, true)
            end
        end

        -- The right holders' linked alts that lack one of their rights,
        -- under a header of their own (LINKED ALTS).
        local alts = linkedAlts()
        if #alts > 0 then
            local open = altsOpen
            if open == nil then
                open = #alts <= ALTS_SHOWN
            end

            n = n + 1
            place(grantLine(n, {
                header  = true,
                name    = L["Linked alts"],
                note    = open and L["Each holds only its own rights"]
                    or L["%d without all their main's rights: click to show"]:format(#alts),
                right   = open and L["hide"] or L["show"],
                onClick = function()
                    altsOpen = not open
                    refresh()
                end,
                tip     = { title = L["Linked alts"], lines = {
                    L["Alts of members who hold a right (by rank, a grant of their own, or as the Guild Master) that lack one their main holds. A link counts once both characters' alt links say so; rights are each character's own."],
                    manage and L["Click an alt to give it the same rights as its main."] or nil,
                } },
            }), 0, GRANT_H, true)

            if open then
                local main
                for _, a in ipairs(alts) do
                    if a.main ~= main then
                        main = a.main
                        n = n + 1
                        place(grantLine(n, mainLine(main)), 0, GRANT_H, true)
                    end
                    n = n + 1
                    place(grantLine(n, altLine(a, manage)), 0, GRANT_H, true)
                end
            end
        end
    end
    for i = n + 1, #W.grantRows do
        W.grantRows[i]:Hide()
    end

    local canGrant = manage and inGuild and source ~= "none"
    y = y + 6
    place(W.search, 0, 22 + 4)
    -- Focus goes before enable(): losing it runs the skin's focus-lost
    -- script, which paints the live edge back over the dimmed one.
    if not canGrant then
        W.search:ClearFocus()
    end
    enable(W.search, canGrant)
    enable(W.grant, canGrant)
    W.searchHint:SetShown((W.search:GetText() or "") == "")

    W.grantStatus:SetText(msgText(grantMsg))
    place(W.grantStatus, 0, LINE_H, true)

    -- Storage -----------------------------------------------------------
    y = y + GAP
    place(W.storeHeading, 0, HEAD_H)

    local lines = storageLines(cfg, source)
    for i, fs in ipairs(W.storage) do
        fs:SetText(lines[i] or "")
        place(fs, 0, i == 1 and (INTRO_H + 4) or LINE_H, true)
    end

    -- Room for the result's two lines under the button.
    y = y + 6
    place(W.removeAll, 0, 22 + 4 + LINE_H * 2)
    enable(W.removeAll, manage and inGuild and not removing and hasData(cfg))
    W.removeStatus:SetText(msgText(removeMsg))

    content:SetHeight(y + 8)
    syncBar()
end

-- ---------------------------------------------------------------------
-- Building
-- ---------------------------------------------------------------------

local function section(text)
    local heading = S.heading(W.content, text, 13)

    local rule = S.rule(W.content)
    rule:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -4)
    rule:SetPoint("RIGHT", W.content, "RIGHT", -4, 0)

    return heading
end

local function buildScroll(pane)
    local scroll = CreateFrame("ScrollFrame", nil, pane)
    scroll:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -(BAR_W + 6), 0)

    -- A scroll child has no width of its own: it follows the scroll
    -- frame's, so the full-width lines resize with the window.
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(math.max(1, scroll:GetWidth()), 1)
    scroll:SetScrollChild(content)

    local bar = CreateFrame("Slider", nil, pane)
    bar:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    bar:SetWidth(BAR_W)
    bar:SetOrientation("VERTICAL")
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    bar:EnableMouse(true)

    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(S.colour.edge[1], S.colour.edge[2], S.colour.edge[3], 0.10)

    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(S.colour.gold[1], S.colour.gold[2], S.colour.gold[3], 0.55)
    thumb:SetSize(BAR_W, 36)
    bar:SetThumbTexture(thumb)

    bar:SetScript("OnValueChanged", function(_, value)
        scroll:SetVerticalScroll(value)
    end)
    bar:Hide()

    W.scroll, W.content, W.bar = scroll, content, bar

    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        -- Through the bar, whose OnValueChanged moves the page, so the
        -- two never disagree.
        bar:SetValue(math.max(0, math.min(range, self:GetVerticalScroll() - delta * WHEEL)))
    end)
    scroll:SetScript("OnSizeChanged", function(_, width)
        content:SetWidth(math.max(1, width or 1))
        syncBar()
    end)
    scroll:SetScript("OnScrollRangeChanged", syncBar)
end

--- A tooltip on hover: a title, then wrapped lines (a function of
--- nothing returning them is read at each hover).
local function tooltip(frame, title, lines)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        for _, line in ipairs(type(lines) == "function" and lines() or lines) do
            GameTooltip:AddLine(line, S.colour.text[1], S.colour.text[2], S.colour.text[3], true)
        end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

local function build(pane)
    buildScroll(pane)

    local content = W.content
    W.rankRows, W.grantRows = {}, {}

    -- Where the tables' columns are, for the tests: every column must end
    -- inside the 592 px the content has at the window's smallest size.
    W.layout = {
        rankName   = { x = RANK_NAME_X, width = RANK_NAME_W },
        rankCols   = { unpack(RANK_X) },
        rankColW   = RANK_W,
        rankHeadH  = RANK_HEAD_H,
        grantName  = { x = G_NAME, right = G_NAME_END },
        grantCols  = { unpack(G_X) },
        grantColW  = G_W,
        grantOrder = { unpack(GRANT_ORDER) },
        -- 2.0: where a linked alt's line starts its note, and how many
        -- alt lines show before the list waits.
        altNote    = G_X0,
        altsShown  = ALTS_SHOWN,
    }

    W.notice = S.text(content, "")
    W.notice:SetWordWrap(false)

    -- Permissions -------------------------------------------------------
    W.permHeading = section(L["Permissions"])

    -- Two-line headers, bottom-aligned, so the one-line "Rank" sits on
    -- the line the boxes' labels end on.
    W.colRank = S.text(content, L["Rank"], true)
    W.colRank:SetHeight(2 * LINE_H)
    W.colRank:SetJustifyV("BOTTOM")

    W.rankHeads = {}
    for c, r in ipairs(RIGHTS) do
        local head = S.text(content, L[r.head], true)
        head:SetWidth(RANK_W)
        head:SetHeight(2 * LINE_H)
        head:SetJustifyH("CENTER")
        head:SetJustifyV("BOTTOM")
        W.rankHeads[c] = head
    end

    W.noRanks = S.text(content, L["The guild's ranks aren't loaded yet."], true)

    W.gmNote = S.text(content, L["The Guild Master rank always has every right."], true)
    W.gmNote:SetWordWrap(false)

    W.ownRole = S.checkbox(content, L["Members can set their own role"],
        function() return draft ~= nil and draft.ownRole end,
        function(v)
            if canManage() and draft then
                draft.ownRole = v
                saveMsg = nil
            end
        end,
        function() refresh() end)

    W.ownHint = S.text(content, L["When off, only role editors set roles, their own included."], true)
    W.ownHint:SetWordWrap(false)

    W.save = S.button(content, L["Save settings"], 110, 22)
    W.save:SetScript("OnClick", save)

    W.revert = S.button(content, L["Revert"], 70, 22)
    W.revert:SetPoint("LEFT", W.save, "RIGHT", 8, 0)
    W.revert:SetScript("OnClick", revert)

    W.saveStatus = S.text(content, "", true)
    W.saveStatus:SetPoint("LEFT", W.revert, "RIGHT", 10, 0)
    W.saveStatus:SetPoint("RIGHT", content, "RIGHT", -4, 0)
    W.saveStatus:SetWordWrap(false)

    -- WoW server rank rights are deliberately distinct from addon roles.
    -- These are read from the guild API and modified in the official UI.
    W.nativeHeading = S.heading(content, "Uprawnienia rang gildyjnych (WoW)", 13)
    W.nativeRule = S.rule(content)
    W.nativeRule:SetPoint("TOPLEFT", W.nativeHeading, "BOTTOMLEFT", 0, -4)
    W.nativeRule:SetPoint("RIGHT", content, "RIGHT", -4, 0)
    W.nativeHint = S.text(content, "", true)
    W.nativeHint:SetWordWrap(true)
    W.nativeHint:SetHeight(35)
    W.nativeRankRows = {}
    W.nativeButton = S.button(content, "Nadaj prawa w gildii (J)", 190, 23)
    W.nativeButton:SetScript("OnClick", function()
        if ns.RankAdmin and ns.RankAdmin.canView() then
            ns.RankAdmin.openGuild()
        end
    end)

    -- Personal grants ---------------------------------------------------
    W.grantHeading = section(L["Personal grants"])

    W.grantHint = S.text(content, "", true)
    W.grantHint:SetWordWrap(false)

    W.search = S.editBox(content, 160, 22)
    W.search:SetMaxLetters(48)
    W.search.isEditBox = true   -- enable() gives it the disabled look the skin lacks

    -- Says what the box is for, as the Roster and Builder search boxes
    -- do: without it the GM learns to type a name only from the error
    -- Grant… gives on an empty box.
    W.searchHint = S.text(W.search, L["Member name"], true)
    W.searchHint:SetPoint("LEFT", W.search, "LEFT", 6, 0)
    W.search:SetScript("OnTextChanged", function(self)
        W.searchHint:SetShown((self:GetText() or "") == "")
    end)
    W.search:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        grantMenu()
    end)

    W.grant = S.button(content, L["Grant…"], 80, 22)
    W.grant:SetPoint("LEFT", W.search, "RIGHT", 8, 0)
    W.grant:SetScript("OnClick", grantMenu)

    W.grantStatus = S.text(content, "", true)
    W.grantStatus:SetWordWrap(false)

    -- Storage -----------------------------------------------------------
    W.storeHeading = section(L["Storage"])

    W.storage = {}
    for i = 1, STORAGE_LINES do
        W.storage[i] = S.text(content, "", i == 1)
        W.storage[i]:SetWordWrap(i == 1)
    end

    -- The explanation is the one long line: it wraps, in a fixed height,
    -- so everything under it stays put whatever the window's width.
    W.storage[1]:SetHeight(INTRO_H)
    W.storage[1]:SetJustifyV("TOP")
    if W.storage[1].SetMaxLines then
        W.storage[1]:SetMaxLines(2)
    end

    W.removeAll = S.button(content, L["Remove all ForeverGuild+ data"], 220, 22)
    W.removeAll:SetScript("OnClick", removeAll)

    -- Under the button, full width, wrapping to two lines: a failure ends
    -- with its reason, the part the GM acts on, and beside the button
    -- there is no room for it.
    W.removeStatus = S.text(content, "", true)
    W.removeStatus:SetPoint("TOPLEFT", W.removeAll, "BOTTOMLEFT", 0, -4)
    W.removeStatus:SetPoint("RIGHT", content, "RIGHT", -4, 0)
    W.removeStatus:SetWordWrap(true)
    if W.removeStatus.SetMaxLines then
        W.removeStatus:SetMaxLines(2)
    end

    -- The controls, for anything that needs to reach them (the tests do).
    pane.widgets = W

    refresh()
end

ns.GuildManagerPage = {
    id      = "manager",
    label   = ns.Lkey("Guild Manager"),
    short   = "Manager",
    order   = 7,
    group   = "admin",
    icon    = "Interface\\Icons\\INV_Misc_Gear_01",
    build   = build,
    refresh = function() refresh() end,
}
