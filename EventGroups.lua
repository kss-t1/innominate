-- INNOMINATE: stable event-linked raid groups and non-raiding reserve.
local _, ns = ...
local G = {}
ns.EventGroups = G

local function clean(title)
    return ns.Store.cleanGroupName(title or "Rajd")
end
-- An event ID begins with a timestamp, followed by the creator's name.
-- The old last-four-characters shortcut would collide on every event
-- created by the same person. A six-digit base36 timestamp is stable,
-- compact and distinct for raids created seconds apart.
local function eventTag(ev)
    local n = tonumber(type(ev.id)=="string" and ev.id:match("^(%d+)")) or 0
    local alphabet="0123456789abcdefghijklmnopqrstuvwxyz"
    local out=""
    repeat
        local remainder=n%36
        out=alphabet:sub(remainder+1,remainder+1)..out
        n=math.floor(n/36)
    until n==0
    return out:sub(-6)
end
-- Event ID stays in the stored guild group name to avoid mixing raids.
-- Only the presentation layer hides this non-user-facing fragment.
function G.displayName(value)
    if type(value) ~= "string" then return value end
    return (value:gsub("#[0-9a-z]+(%s*/%s*)", "%1"))
end
function G.prefix(ev)
    if not ev or not ev.id then return nil end
    return ns.Store.clean(clean(ev.title),6) .. "#" .. eventTag(ev) .. " / Grupa "
end
function G.reserveName(ev)
    if not ev or not ev.id then return nil end
    return ns.Store.clean(clean(ev.title),6) .. "#" .. eventTag(ev) .. " / Rezerwa"
end
function G.forEvent(ev)
    local out = {}
    if not ev or not ns.Config then return out end
    local newPrefix = G.prefix(ev)
    local legacyPrefix = clean(ev.title):sub(1,13):match("^(.-)%s*$") .. " / Grupa "
    local oldPrefix = (ev.title or "") .. " / Grupa "
    for id=1,10 do
        local g = ns.Config.groupView(id)
        if g and type(g.name) == "string" then
            local reserve = g.name == G.reserveName(ev)
                or g.name == (clean(ev.title):sub(1,13):match("^(.-)%s*$") .. " / Rezerwa")
            local n
            if not reserve then
                for _, prefix in ipairs({newPrefix, legacyPrefix, oldPrefix}) do
                    if g.name:sub(1,#prefix) == prefix then
                        n = tonumber(g.name:sub(#prefix + 1))
                        if n then break end
                    end
                end
            end
            if reserve or n then
                local count = 0
                for _ in pairs(g.members or {}) do count = count + 1 end
                out[#out+1] = { id=id, number=n or 999, label=reserve and "Rezerwa (nie raiduje)" or ("Grupa " .. n),
                    group=g, count=count, size=g.size or 10, reserve=reserve }
            end
        end
    end
    table.sort(out,function(a,b) return a.number < b.number end)
    return out
end
function G.players(ev)
    local result = {}
    for _, group in ipairs(G.forEvent(ev)) do
        for member in pairs(group.group.members or {}) do
            local player=ns.Alts.playerOf(ns.Store.canonical(member))
            local key=ns.Store.bare(player)
            local prev=result[key]
            if not prev or (prev.reserve and not group.reserve) then
                result[key]={player=player, reserve=group.reserve, group=group.label}
            end
        end
    end
    return result
end


-- Approved raid groups are temporary: the signed F record is their
-- permanent attendance snapshot. The event E stays for 90-day history.
-- An older untagged group could belong to multiple same-title raids,
-- therefore only groups carrying this event's unique tag are removed.
local cleanupBusy = false
function G.cleanupFinalized()
    if cleanupBusy or not ns.Config or not ns.Config.compared() then return 0 end
    if not (ns.Store and ns.Store.can(ns.me(), "build")) then return 0 end
    cleanupBusy = true
    local changes = {}
    local used = {}
    ns.Config.each("E", function(_, ev)
        if not ev.removed then
            local f = ns.Config.item(ns.Config.finalKey(ev.id))
            if f and f.final then
                local prefix, reserve = G.prefix(ev), G.reserveName(ev)
                for _, entry in ipairs(G.forEvent(ev)) do
                    local name = entry.group.name or ""
                    if (name:sub(1,#prefix)==prefix or name==reserve) and not used[entry.id] then
                        used[entry.id] = true
                        changes[#changes+1] = {
                            id=entry.id, def=false,
                            expected={ t=entry.group.t, by=entry.group.by },
                        }
                    end
                end
            end
        end
    end)
    local count = 0
    if #changes > 0 then
        ns.Config.setGroups(changes, function(_, ok)
            if ok then count = count + 1 end
        end)
    end
    cleanupBusy = false
    return count
end

-- The officer who logs on later also cleans up any confirmed groups
-- left by a raid leader without build permissions. Coalesce messages.
local cleanupScheduled = false
local lastRevision
ns.onChange(function()
    if not (ns.Store and ns.Store.can(ns.me(), "build")) then lastRevision=nil; return end
    local revision=ns.Config.performanceRevision()
    if revision==lastRevision and ns.notifiedItemsOnly() then return end
    if cleanupScheduled then return end
    cleanupScheduled = true
    C_Timer.After(2, function()
        cleanupScheduled = false
        local function run()
            if not ns.Access.allowed() then return end
            lastRevision=ns.Config.performanceRevision()
            G.cleanupFinalized()
        end
        if ns.Performance.inCombat() then ns.Performance.defer("group-cleanup",run) else run() end
    end)
end)
