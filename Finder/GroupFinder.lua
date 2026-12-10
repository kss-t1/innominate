-- Group Finder is ONLY a local /g announcement composer.
-- No LFG network tags, receiving, matching, notification, ticker or automatic requests.
local _, ns = ...
local GF = {}
ns.GroupFinder = GF
local chosen = { d = {}, b = {} }
local function data() return ns.DungeonData or { dungeons={}, battlegrounds={} } end
function GF.dungeons() return data().dungeons end
function GF.battlegrounds() return data().battlegrounds end
local function find(list, n)
  n=tonumber(n)
  for _, entry in ipairs(list) do if entry.n == n then return entry end end
end
function GF.dungeon(n) return find(GF.dungeons(),n) end
function GF.battleground(n) return find(GF.battlegrounds(),n) end
function GF.entry(kind,n)
  if kind=="b" then return GF.battleground(n) end
  return GF.dungeon(n)
end
function GF.level()
  local lvl = UnitLevel and UnitLevel("player")
  return ns.usable(lvl) and type(lvl)=="number" and lvl>0 and lvl or nil
end
function GF.fits(d,level,side)
  if d.side and side and d.side~=side then return false end
  return level==nil or (level>=d.min-2 and level<=d.max+2)
end
function GF.visibleDungeons(showAll)
  local level=GF.level()
  local side=UnitFactionGroup and UnitFactionGroup("player")
  local out={}
  for _,d in ipairs(GF.dungeons()) do
    if showAll or chosen.d[d.n] or GF.fits(d,level,side) then out[#out+1]=d end
  end
  return out
end
function GF.cleanRoles(v)
  local set={}
  if type(v)=="string" then
    for c in v:gmatch(".") do set[c]=true end
  elseif type(v)=="table" then
    for k,on in pairs(v) do if on==true then set[k]=true end end
  end
  local out=""
  for _,k in ipairs({"T","H","D"}) do if set[k] then out=out..k end end
  return out
end
function GF.roles()
  local saved=ns.settings and ns.settings.finderRoles
  if type(saved)=="string" then return GF.cleanRoles(saved) end
  local me=ns.me and ns.me()
  local m=me and ns.Store and ns.Store.member and ns.Store.member(me)
  local role=m and m.tag and m.tag.role
  return (role=="T" or role=="H" or role=="D") and role or ""
end
function GF.hasRole(role) return GF.roles():find(role,1,true)~=nil end
function GF.setRoles(v)
  if ns.settings then ns.settings.finderRoles=GF.cleanRoles(v) end
  return true
end
function GF.setRole(role,on)
  if role~="T" and role~="H" and role~="D" then return false end
  local set={}
  for c in GF.roles():gmatch(".") do set[c]=true end
  set[role]=on and true or nil
  return GF.setRoles(set)
end
function GF.healer() return ns.settings and ns.settings.finderHealer==true or false end
function GF.setHealer(on) if ns.settings then ns.settings.finderHealer=on and true or false end end
function GF.groupSize()
  local n=GetNumGroupMembers and GetNumGroupMembers() or 0
  return math.max(1,ns.usable(n) and tonumber(n) or 0)
end
function GF.queued() return next(chosen.d)~=nil or next(chosen.b)~=nil end
function GF.isTicked(kind,n) return chosen[kind=="b" and "b" or "d"][tonumber(n)]==true end
function GF.ticked(kind)
  local result={}
  for n in pairs(chosen[kind=="b" and "b" or "d"]) do result[n]=true end
  return result
end
function GF.tick(kind,n,on)
  kind=kind=="b" and "b" or "d"
  n=tonumber(n)
  if not GF.entry(kind,n) then return false,"Nie ma takiej pozycji." end
  chosen[kind][n]=on and true or nil
  -- Local selection ONLY, no communications and no automatic queue.
  return true
end
function GF.clear() wipe(chosen.d);wipe(chosen.b) end

-- Shared account-wide 30s cooldown for all three manual guild announcements.
-- Checked only on a click; no timers, OnUpdate, packets or chat listeners.
local lastLocal
function GF.announceGuild(message, allowPlainFallback)
    local now = ns.now()
    local last = ns.db and tonumber(ns.db.finderLastGuildAnnouncement) or lastLocal
    if last and now >= last and now-last < 30 then
        return false, ("Poczekaj %d s przed kolejnym ogloszeniem."):format(math.ceil(30-(now-last)))
    end
    if type(SendChatMessage) ~= "function" then return false,"Czat gildyjny jest niedostepny." end
    local ok, err = pcall(SendChatMessage, message, "GUILD")
    if not ok and allowPlainFallback then
        ok, err = pcall(SendChatMessage, message:gsub("|T.-|t", ""), "GUILD")
    end
    if not ok then return false,"Nie udalo sie wyslac ogloszenia: " .. tostring(err) end
    lastLocal = now
    if ns.db then ns.db.finderLastGuildAnnouncement = now end
    return true
end
-- An old addon's /reload queue must NOT be resurrected or announced.
ns.onReady(function() if ns.db then ns.db.finder=nil end end)
