--[[---------------------------------------------------------------------
  Invite — "invite everyone online" for a raid event or a raid group, and
  the line in guild chat that says so.

  Invite.players(names, label) is a raid leader's (the Raid leader
  right): a raid event's invites (Invite.event(id) takes them from
  Raids.invitees: those confirmed, else those coming or late).
  Invite.group(id) is a builder's: it checks the build right, then
  invites the raid group's members as Invite.players does (the same
  choice of character, the same queue), whatever the Raid leader right.

  WHOM

  Each name is a player (any of their characters), or { player, bring },
  bring the character their signup brings. Of bring and the player's
  characters (Alts.charactersOf: the main, then the linked alts), the
  first one online is invited. A player any of whose characters is
  already in our group is left out: by GUID, each raidN / partyN unit's
  against the roster's (unit names are first names only on Forever),
  and, where the client still answers it, by name. Ourselves too. A
  player with no character online is skipped, and named in what comes
  back. (The invite flow is still to be confirmed in game.)

  A party holds five, so for more than that the first four are invited,
  the party becomes a raid as soon as one of them joins (only a leader
  may convert it), and then the rest are invited. Someone who never
  accepts holds nothing up: after a minute what is left is dropped, and
  said in chat.

  The guild line goes out once per click, from inside the click (the
  game may want a key press or click behind chat an addon sends).
-----------------------------------------------------------------------]]

local _, ns = ...
local L = ns.L

local Invite = {}
ns.Invite = Invite

local PARTY_SIZE = 5
local GIVE_UP    = 60
local NAMED      = 5        -- skipped players named in the line; the rest counted

local NOT_RAIDS   = ns.Lkey("Only those with Raid leader can invite for a raid.")
local NOT_BUILDER = ns.Lkey("Only raid builders can invite a raid group.")
local NOT_LEADING = ns.Lkey("You need to lead the group (or be an assistant) to invite.")

local queue     = {}        -- names still to invite once we are a raid
local queuedFor             -- what they are invited for, for the messages
local queuedAt

local function bare(name)
    return ns.Store.bare(name)
end

local function sendChat(text, channel)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if send then
        pcall(send, text, channel)
    end
end

local function inviteName(name)
    local target = ns.addressName(name)
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        C_PartyInfo.InviteUnit(target)
    elseif InviteUnit then
        InviteUnit(target)
    end
end

local function convertToRaid()
    if C_PartyInfo and C_PartyInfo.ConvertToRaid then
        C_PartyInfo.ConvertToRaid()
    elseif ConvertToRaid then
        ConvertToRaid()
    end
end

local function groupSize()
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0

    return math.max(n, 1)
end

local function inRaid()
    return IsInRaid and IsInRaid() and true or false
end

local function inGroup()
    return (IsInGroup and IsInGroup()) or (GetNumGroupMembers and GetNumGroupMembers() > 0) or false
end

local function leads()
    if not inGroup() then
        return true
    end

    return (UnitIsGroupLeader and UnitIsGroupLeader("player"))
        or (UnitIsGroupAssistant and UnitIsGroupAssistant("player")) or false
end

--- The GUIDs of everyone in our group, ourselves included: those the
--- client lets us read.
local function groupGUIDs()
    local set = {}
    local mine = ns.myGUID()
    if mine then
        set[mine] = true
    end

    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    n = ns.usable(n) and tonumber(n) or 0
    local raid = inRaid()
    for i = 1, n do
        local guid = UnitGUID(raid and ("raid" .. i) or ("party" .. i))
        if ns.usable(guid) then
            set[guid] = true
        end
    end

    return set
end

--- Already with us: a character whose roster GUID is in our group; or,
--- where the client still answers it, in the party or raid by name.
local function withUs(name, guids)
    local m = ns.Store.member(name)
    if m and m.guid and guids[m.guid] then
        return true
    end

    local target = ns.addressName(name)

    return (UnitInRaid and UnitInRaid(target)) or (UnitInParty and UnitInParty(target)) or false
end

--- What inviting these would do: { invite = { character, ... } (the one
--- to invite of each player), already = { player, ... } (with us), offline
--- = { player, ... } (no character online) }. names as Invite.players
--- takes them; our own player is left out, and each player counts once.
function Invite.plan(names)
    local Store, Alts = ns.Store, ns.Alts
    local me = ns.me()
    -- Players by Realms.key: two who share a name on two servers are two.
    local mine = ns.Realms.key(Alts.playerOf(me))
    local guids = groupGUIDs()
    local out = { invite = {}, already = {}, offline = {} }
    local seen = {}

    for _, entry in ipairs(type(names) == "table" and names or {}) do
        local player = type(entry) == "table" and entry.player or entry
        local bring = type(entry) == "table" and entry.bring or nil
        if type(player) == "string" then
            local who = Alts.playerOf(Store.canonical(player))
            local k = ns.Realms.key(who)
            if not seen[k] then
                seen[k] = true

                local chars = {}
                if type(bring) == "string" then
                    chars[1] = bring
                end
                for _, c in ipairs(Alts.charactersOf(who)) do
                    chars[#chars + 1] = c
                end

                local ours = k == mine
                local here = false
                for _, c in ipairs(chars) do
                    if ns.Realms.same(c, me) then
                        ours = true
                    end
                    if withUs(c, guids) then
                        here = true
                    end
                end

                if not ours then
                    if here then
                        out.already[#out.already + 1] = who
                    else
                        local target
                        for _, c in ipairs(chars) do
                            local m = Store.member(c)
                            if m and m.online then
                                target = m.name
                                break
                            end
                        end

                        if target then
                            out.invite[#out.invite + 1] = target
                        else
                            out.offline[#out.offline + 1] = who
                        end
                    end
                end
            end
        end
    end

    return out
end

--- " Not online: A, B and 3 more." for the players skipped, or "".
local function skipped(plan)
    local n = #plan.offline
    if n == 0 then
        return ""
    end

    local names = {}
    for i = 1, math.min(n, NAMED) do
        names[i] = ns.shortName(plan.offline[i])
    end

    local text = " " .. L["Not online: %s"]:format(table.concat(names, ", "))
    if n > NAMED then
        text = text .. " " .. L["and %d more"]:format(n - NAMED)
    end

    return text .. "."
end

--- The online members of raid group id we would invite: one character
--- each (alt-aware), not us, not already with us; by role, then name.
function Invite.candidates(id)
    local names = {}
    for _, m in ipairs(ns.Store.groupMembers(id)) do
        names[#names + 1] = m.name
    end

    return Invite.plan(names).invite
end

local function groupNamed(id)
    for _, g in ipairs(ns.Store.groups(true)) do
        if g.id == tonumber(id) then
            return g
        end
    end
end

local function drainQueue()
    if #queue == 0 then
        return
    end

    if not inRaid() then
        return
    end

    for _, name in ipairs(queue) do
        inviteName(name)
    end
    ns.print(L["invited %d more for %s."]:format(#queue, queuedFor or L["the raid"]))
    wipe(queue)
end

--- The invites themselves, for whoever may send them (Invite.players,
--- Invite.group, Invite.premade): leading the group, then as the header
--- says. what names them in the guild's chat line ("Raid invites").
local function invite(names, label, what)
    if not leads() then
        return false, L[NOT_LEADING]
    end

    local plan = Invite.plan(names)
    local list = plan.invite
    if #list == 0 then
        return false, L["Nobody in %s is online to invite."]:format(label) .. skipped(plan)
    end

    local room = PARTY_SIZE - groupSize()
    local now  = list
    wipe(queue)

    -- More than a party holds: four now, the rest once it is a raid.
    if not inRaid() and #list > room then
        now = {}
        for i, name in ipairs(list) do
            if i <= room then
                now[#now + 1] = name
            else
                queue[#queue + 1] = name
            end
        end
        queuedFor, queuedAt = label, GetTime()

        -- Already a party we lead, with room or not: make it a raid now.
        if inGroup() and UnitIsGroupLeader and UnitIsGroupLeader("player") then
            convertToRaid()
        end
    end

    for _, name in ipairs(now) do
        inviteName(name)
    end

    sendChat(L["%s going out for %s (%d online)."]:format(what or L["Raid invites"], label, #list), "GUILD")

    local msg = L["invited %d for %s."]:format(#now, label)
    if #queue > 0 then
        msg = msg .. " " .. L["%d more once the party becomes a raid."]:format(#queue)
    end

    return true, msg .. skipped(plan)
end

--- Invite these players (see WHOM) for label (an event's title). A raid
--- organiser's. Returns ok and what was done (or why not), worded for
--- chat.
function Invite.players(names, label)
    local me = ns.me()
    if not (me and ns.Store.can(me, "raids")) then
        return false, L[NOT_RAIDS]
    end

    label = (type(label) == "string" and label ~= "") and label or L["the raid"]

    return invite(names, label)
end

--- Invite these guildmates for a battleground premade (label: the
--- battleground). Anyone's, the owner said (2026-10-25): no right
--- needed, only leading the group (or not being in one). The Battleground
--- Finder's Form premade.
function Invite.premade(names, label)
    label = (type(label) == "string" and label ~= "") and label or L["a battleground"]

    return invite(names, label, L["Premade invites"])
end

--- Invite for raid event id: those confirmed, else those coming or late
--- (Raids.invitees), as Invite.players.
function Invite.event(id)
    local e = ns.Raids.event(id)
    if not e then
        return false, ns.Raids.NO_EVENT
    end

    return Invite.players(ns.Raids.invitees(id), e.title)
end

--- What Invite.event(id) would do now (Invite.plan's): for the "Invite N
--- online" button.
function Invite.planEvent(id)
    return Invite.plan(ns.Raids.invitees(id))
end

--- Invite every online member of raid group id. A builder's. Returns ok
--- and what was done (or why not), worded for chat.
function Invite.group(id)
    local me = ns.me()
    if not (me and ns.Store.can(me, "build")) then
        return false, L[NOT_BUILDER]
    end

    local g = groupNamed(id)
    if not g then
        return false, L["That raid group doesn't exist."]
    end

    if not leads() then
        return false, L[NOT_LEADING]
    end

    local names = {}
    for _, m in ipairs(ns.Store.groupMembers(id)) do
        names[#names + 1] = m.name
    end

    return invite(names, g.name)
end

-- Someone joined: convert if we can, and send the rest once we're a raid.
ns.onIfExists("GROUP_ROSTER_UPDATE", function()
    if #queue == 0 then
        return
    end

    if not inRaid() and groupSize() > 1 and UnitIsGroupLeader and UnitIsGroupLeader("player") then
        convertToRaid()
        C_Timer.After(1, drainQueue)

        return
    end

    drainQueue()
end)

C_Timer.NewTicker(5, function()
    if #queue > 0 and queuedAt and GetTime() - queuedAt > GIVE_UP then
        ns.print(L["nobody joined in time, so %d invites for %s weren't sent."]:format(#queue, queuedFor or L["the raid"]),
            ns.C.warn)
        wipe(queue)
    end
end)
