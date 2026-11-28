-- INNOMINATE 1.9.19: Group Finder is ONLY a local /g announcement composer.
-- No LFG network tags, receiving, matching, notification, ticker or automatic requests.
local _, ns = ...
local GF = {}
ns.GroupFinder = GF
local chosen = { d = {}, b = {} }
GF.stats = { sent = 0, heard = 0, dropped = 0, malformed = 0 }
GF.TEXT = {
  notInGuild = "You're not in a guild.", noRole = "Choose your role first: Tank, Healer or DPS.",
  full = "You're already in a full group.", inBG = "You're inside a battleground.",
  cantLead = "You need to lead the group (or be an assistant) to invite.",
  nobody = "Nobody else is queued for %s.",
}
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
-- Manual player actions only; no automatic invites or network queues.
function GF.mayInvite()
  if not IsInGroup or not IsInGroup() then return true end
  return (UnitIsGroupLeader and UnitIsGroupLeader("player")) or
         (UnitIsGroupAssistant and UnitIsGroupAssistant("player")) or false
end
function GF.invite(name) return ns.invitePlayer(name) end
function GF.whisper(name)
  local target = ns.addressName(name)
  if not target then return end
  if ChatFrame_SendTell then ChatFrame_SendTell(target)
  elseif ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. target .. " ") end
end
function GF.inBattleground()
  if not IsInInstance then return false end
  local inside,kind=IsInInstance()
  return inside and kind=="pvp" or false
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
-- Legacy API is inert in 1.9.19; compatibility with older UI callers.
function GF.announce() return nil end
function GF.changed() return nil end
function GF.checkGroup() return nil end
function GF.entries() return {} end
function GF.counts() return {} end
function GF.matches() return {} end
function GF.summary() return {others=0,T=0,H=0,D=0,nth=1,ready=false} end
function GF.bgSummary(n)
  local bg=GF.battleground(n)
  return {queued=0,others=0,healers=0,team=bg and bg.team or 0}
end
function GF.formPremade() return false,"Automatyczne zapraszanie jest wylaczone. Uzyj OGLOS /g." end
function GF.report()
  ns.print("LFG/LFM: tryb tylko ogloszen /g. Kolejki, dopasowanie, odbieranie i powiadomienia sa wylaczone.")
end
-- An old addon's /reload queue must NOT be resurrected or announced.
ns.onReady(function() if ns.db then ns.db.finder=nil end end)
