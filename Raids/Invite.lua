--[[---------------------------------------------------------------------
  Invite — "invite everyone online" for a raid event (Invite.event, a
  Raid leader's) or a raid group (Invite.group, a builder's), and the
  line in guild chat that says so.

  WHOM: each name is a player, or { player, bring }. Of bring and the
  player's characters (Alts.charactersOf) the first online is invited. A
  player already in our group (by GUID: unit names are first names only
  on Forever) is left out; one with no character online is skipped and
  named in the result.

  A party holds five: the first four are invited, the party becomes a
  raid once one joins, then the rest are invited. After a minute what is
  left is dropped and said in chat. The guild line goes out from inside
  the click (the game may require a hardware event).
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

local function sendChat(text, channel)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if send then
        pcall(send, text, channel)
    end
end

local function inviteName(name)
    return ns.invitePlayer(name)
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

    local target = ns.inviteTarget(name)
    if not target then return false end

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
                            if m and m.online and (not bring or ns.Realms.same(c,bring)) then
                                target = m.name
                                break
                            end
                        end

                        if target then
                            out.invite[#out.invite + 1] = target
                        else
                            out.offline[#out.offline + 1] = bring or who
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

-- Scope invitations to the saved characters of one team. Never substitute
-- another online character or fall back to the event-wide signup list.
local queuedScope
function Invite.canTeam(g)
    if not g or g.virtual or not g.id or g.id <= 0 then return false end
    local _, number = ns.EventGroups.parseName(g.name)
    if number == 999 or g.name:match(" / Rezerwa$") then return false end
    local me = ns.me()
    if not me then return false end
    if ns.Store.can(me,"build") then return true end
    if not g.visible then return false end
    if ns.Store.can(me,"raids") then return true end
    local leader = ns.EventGroups.leaderOf(ns.Config.groupView(g.id))
    return leader and ns.Realms.same(me,leader)
end

local function teamPlan(scope)
    local g = ns.Config.groupView(scope.id)
    if not g or g.name ~= scope.name then return end
    local def
    for _, team in ipairs(ns.Store.groups(true)) do
        if team.id == scope.id then def = team; break end
    end
    if not Invite.canTeam(def) then return end
    local allowed
    if scope.event then
        local ev = ns.Raids.event(scope.event)
        if not ev or ev.state == "cancelled" then return end
        allowed = {}
        for _, row in ipairs(ns.EventGroups.roster(ev).rows[scope.id] or {}) do
            if not row.cant and row.lane == "c" then
                allowed[ns.Realms.key(row.player)] = row.signup and row.signup.bring or true
            end
        end
    end
    local out = {invite={},offline={},already={}}
    local seen, guids = {}, groupGUIDs()
    local mine = ns.Realms.key(ns.Alts.playerOf(ns.me()))
    for _, m in ipairs(ns.Store.groupMembers(scope.id)) do
        local key = ns.Realms.key(ns.Alts.playerOf(m.name))
        local signed=allowed and allowed[key]
        local target=m
        if type(signed)=="string" then
            target=ns.Store.member(signed)
            if target and ns.Realms.key(ns.Alts.playerOf(target.name))~=key then target=nil end
        end
        if g.members[m.name] and key and key~=mine and not seen[key] and target
            and (not allowed or signed) and (not scope.targets or scope.targets[target.name]) then
            if target.online then
                seen[key]=true
                local list=withUs(target.name,guids) and out.already or out.invite
                list[#list+1]=target.name
            else
                out.offline[#out.offline+1]=target.name
            end
        end
    end
    return out
end

function Invite.candidates(id)
    local g = ns.Config.groupView(id)
    local plan = g and teamPlan({id=id,name=g.name})
    return plan and plan.invite or {}
end

local function drainQueue()
    if #queue == 0 then
        return
    end

    if not inRaid() then
        return
    end

    local valid
    if queuedScope then
        valid = {}
        local plan = leads() and teamPlan(queuedScope)
        if plan then
            for _, name in ipairs(plan.invite) do valid[name] = true end
        end
    end
    local submitted, failed = 0, 0
    for _, name in ipairs(queue) do
        if not valid or valid[name] then
            if inviteName(name) then submitted = submitted + 1 else failed = failed + 1 end
        end
    end
    ns.print(L["invited %d more for %s."]:format(submitted, queuedFor or L["the raid"]))
    if failed > 0 then ns.print("Nie wyslano zaproszen: " .. failed, ns.C.warn) end
    wipe(queue)
end

--- The invites themselves, for whoever may send them (Invite.players,
--- Invite.group): leading the group, then as the header
--- says.
local function invite(names, label, scope)
    if not leads() then
        return false, L[NOT_LEADING]
    end

    if #queue > 0 and (scope or queuedScope) then
        return false, L["Invites to %s are under way. Wait until they finish."]:format(queuedFor)
    end
    local plan
    if scope then
        plan = teamPlan(scope)
        if not plan then return false, L["The group or permissions changed. Refresh the list."] end
    else
        plan = Invite.plan(names)
    end
    local list = plan.invite
    if #list == 0 then
        return false, L["Nobody in %s is online to invite."]:format(label) .. skipped(plan)
    end

    local room = PARTY_SIZE - groupSize()
    queuedScope = scope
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

    local submitted, failed = 0, 0
    for _, name in ipairs(now) do
        if inviteName(name) then submitted = submitted + 1 else failed = failed + 1 end
    end
    if submitted == 0 and not inGroup() then wipe(queue) end
    if submitted == 0 and #queue == 0 then
        return false, "Nie wyslano zaproszen. Sprawdz komunikaty klienta WoW."
    end
    if not scope or scope.announce then sendChat(L["%s going out for %s (%d online)."]:format(L["Raid invites"], label, submitted + #queue), "GUILD") end

    local msg = L["invited %d for %s."]:format(submitted, label)
    if failed > 0 then msg = msg .. " Nie wyslano: " .. failed .. "." end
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

--- Invite for raid event id: those confirmed, else those coming or late
--- (Raids.invitees), as Invite.players.
function Invite.event(id)
    local e = ns.Raids.event(id)
    if not e then
        return false, ns.Raids.NO_EVENT
    end

    return Invite.players(ns.Raids.invitees(id), e.title)
end

function Invite.group(id)
    local g = ns.Config.groupView(id)
    if not g then return false, L["That raid group doesn't exist."] end
    return invite(nil, ns.EventGroups.displayName(g.name), {id=id,name=g.name,announce=true})
end

function Invite.askTeam(g, eventId)
    local scope = {id=g.id, name=g.name, event=eventId}
    local label = g.displayTitle or ns.EventGroups.displayName(g.name)
    if not leads() then ns.print(L[NOT_LEADING], ns.C.warn); return end
    local plan = teamPlan(scope)
    if not plan then ns.print(L["Refresh the group list."], ns.C.warn); return end
    if #plan.invite == 0 then
        ns.print(L["Nobody online to invite: %s"]:format(label), ns.C.warn)
        return
    end
    scope.targets = {}
    for _,name in ipairs(plan.invite) do scope.targets[name] = true end
    ns.UI.ask(L["Invite only the members of group %s?\nTo invite: %d"]:format(label,#plan.invite),
        L["Invite"], function()
            local ok, msg = invite(nil, label, scope)
            ns.print(msg, not ok and ns.C.warn or nil)
        end)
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
