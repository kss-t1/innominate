-- INNOMINATE 1.9.19: Leveling is only a /g announcement draft.
local _,ns=...
local GF=ns.GroupFinder
local F={}; ns.LevelFinder=F
local MAX_ZONES=5
local source = {
 {"Dun Morogh",1,14},{"Durotar",1,14},{"Elwynn Forest",1,14},{"Mulgore",1,14},{"Teldrassil",1,14},{"Tirisfal Glades",1,14},{"Zephras Isle",1,14},
 {"Darkshore",8,24},{"Loch Modan",8,24},{"Silverpine Forest",8,24},{"Westfall",8,24},{"The Barrens",8,30},{"Redridge Mountains",13,30},{"Stonetalon Mountains",13,32},
 {"Ashenvale",18,34},{"Duskwood",18,34},{"Hillsbrad Foothills",18,34},{"Wetlands",18,34},{"Thousand Needles",23,40},{"Alterac Mountains",28,44},{"Arathi Highlands",28,44},{"Desolace",28,44},{"Stranglethorn Vale",28,50},
 {"Badlands",33,50},{"Dustwallow Marsh",33,50},{"Swamp of Sorrows",33,50},{"Riverglades",33,54},{"Feralas",38,54},{"Tanaris",38,54},{"The Hinterlands",38,54},
 {"Azshara",43,60},{"Blasted Lands",43,60},{"Searing Gorge",43,60},{"Un'Goro Crater",45,60},{"Felwood",46,60},{"Burning Steppes",48,60},{"Western Plaguelands",48,60},{"Silithus",53,60},{"Eastern Plaguelands",53,63},{"Winterspring",53,63},{"Mount Hyjal",55,60},
 {"Deadwind Pass"},{"Moonglade"},{"Shen'dralas"},
}
F.zones={};for i,z in ipairs(source) do F.zones[i]={n=i,name=z[1],min=z[2],max=z[3]} end
F.MAX_ZONES=MAX_ZONES
F.draft={mode="LFG",range=3,kind="A",zones={}}
local function count(t) local n=0;for _ in pairs(t) do n=n+1 end;return n end
function F.rangeText(level,r)
  level=tonumber(level) or 1
  return math.max(1,level-r).."-"..math.min(60,level+r)
end
function F.zoneNames(q)
  local list={}
  for _,z in ipairs(F.zones) do if q.zones[z.n] then list[#list+1]=z.name end end
  return table.concat(list," / ")
end
function F.toggleZone(n)
  n=tonumber(n)
  if not F.zones[n] then return false,"Nieprawidlowa kraina." end
  local d=F.draft
  if d.zones[n] then d.zones[n]=nil
  elseif count(d.zones)<MAX_ZONES then d.zones[n]=true
  else return false,"Mozesz wybrac maksymalnie 5 krain." end
  d.kind="Z"
  return true
end
function F.announcement()
  local d=F.draft
  local level=GF.level()
  if not ns.myGuild() or not level then return nil,"Poczekaj na dane postaci i gildii." end
  local group=GF.groupSize()
  if group>=5 then return nil,"Druzyna jest juz pelna." end
  if d.mode=="LFG" and group>1 then return nil,"Jestes w party. Wybierz LFM." end
  if d.kind=="Z" and not next(d.zones) then return nil,"Wybierz krainy lub Dowolna kraina." end
  local where=d.kind=="A" and "Dowolna kraina" or F.zoneNames(d)
  local detail=d.mode=="LFM" and ("Szukamy: "..(5-group).." graczy") or "Cel: questy i XP"
  local msg=("[INNOMINATE] %s: Levelowanie %s (lvl %s) - %s"):format(d.mode,where,F.rangeText(level,d.range),detail)
  if #msg>255 then return nil,"Ogloszenie za dlugie. Wybierz mniej krain." end
  return msg
end
-- Compatibility-only; all automatic searches, match lists and sends are removed.
function F.active() return nil end
function F.list() return {} end
function F.start() return false,"Wyszukiwanie automatyczne wylaczone. Uzyj OGLOS /g." end
function F.stop() return nil end
function F.tick() return nil end
function F.reset() return nil end
