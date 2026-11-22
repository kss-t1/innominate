-- INNOMINATE 1.9.19: manually compose leveling announcements for /g only.
local _,ns=...
local F,GF,T,S,UI=ns.LevelFinder,ns.GroupFinder,ns.GroupFinderTab,ns.Skin,ns.UI
local P={}; ns.LevelFinderTab=P
local function label(parent,text,x,y,dim)
 local l=S.text(parent,text,dim);l:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y);return l
end
local function button(parent,text,w,x,y,fn,variant)
 local b=S.button(parent,text,w,25,variant);b:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y);b:SetScript("OnClick",fn);return b
end
function P.build(p)
 local d=F.draft
 if GF.groupSize()>1 then d.mode="LFM" end
 p.card=S.card(p,"Levelowanie - ogloszenia na czat gildii")
 T.put(p,p.card,{x=0,r=0,y=0,h=143});local b=p.card.body
 p.lfg=button(b,"LFG - szukam party",180,0,0,function() d.mode="LFG";P.refresh(p) end)
 p.lfm=button(b,"LFM - szukam graczy",180,188,0,function() d.mode="LFM";P.refresh(p) end)
 label(b,"Roznica poziomow:",0,36,true)
 p.r3=button(b,"+/- 3 lvl",90,120,31,function() d.range=3;P.refresh(p) end)
 p.r5=button(b,"+/- 5 lvl",90,218,31,function() d.range=5;P.refresh(p) end)
 p.levelText=label(b,"",320,38,false)
 label(b,"Cel wyprawy:",0,75,true)
 p.any=button(b,"Dowolna kraina",144,120,69,function() d.kind="A";P.refresh(p) end)
 p.zones=button(b,"Wybrane krainy",144,272,69,function() d.kind="Z";P.refresh(p) end)
 p.all=S.checkbox(p,"Pokaz wszystkie krainy",function() return p.showAll==true end,function(v) p.showAll=v end,function() P.refresh(p) end)
 p.all:SetPoint("TOPLEFT",p,"TOPLEFT",0,-150)
 p.zoneList=UI.newList(p);p.zoneList:SetColumns({{width=22},{fill=true},{width=64,justify="RIGHT"}})
 T.put(p,p.zoneList.frame,{x=0,w=300,y=178,b=40})
 p.info=S.text(p,"",true)
 p.info:SetPoint("TOPLEFT",p,"TOPLEFT",318,-185)
 p.info:SetPoint("RIGHT",p,"RIGHT",-8,0)
 p.info:SetWordWrap(true)
 p.info:SetJustifyH("LEFT")
 p.state=S.text(p,"Tylko reczne ogloszenia /g",true)
 p.state:SetPoint("BOTTOMLEFT",p,"BOTTOMLEFT",0,9)
 p.announce=S.button(p,"OGLOS /g",134,30,"primary")
 p.announce:SetPoint("BOTTOMRIGHT",p,"BOTTOMRIGHT",0,0)
 p.announce:SetScript("OnClick",function()
  if InCombatLockdown and InCombatLockdown() then ns.print("Oglos poza walka.",ns.C.warn);return end
  if not ns.myGuild() then ns.print("Nie jestes w gildii.",ns.C.warn);return end
  local msg,why=F.announcement()
  if not msg then ns.print(why,ns.C.warn);return end
  if type(SendChatMessage)=="function" then SendChatMessage(msg,"GUILD")
  else ns.print("Czat gildyjny niedostepny.",ns.C.warn) end
 end)
 T.tooltip(p.announce,"Oglos /g",{"Wysyla tylko wybrany tekst na czat gildii.","Nie rozpoczyna wyszukiwania i nie wysyla pakietow addonowych."})
end
function P.refresh(p)
 local d=F.draft;local lvl=GF.level();local group=GF.groupSize()
 if group>1 and d.mode=="LFG" then d.mode="LFM" end
 p.lfg:SetEnabled(group==1)
 for _,v in ipairs({{p.lfg,d.mode=="LFG"},{p.lfm,d.mode=="LFM"},{p.r3,d.range==3},{p.r5,d.range==5},{p.any,d.kind=="A"},{p.zones,d.kind=="Z"}}) do S.setSelected(v[1],v[2]) end
 p.levelText:SetText(lvl and ("Lvl "..lvl.."  |  "..F.rangeText(lvl,d.range)) or "Poziom: ?")
 local n=0;for _ in pairs(d.zones) do n=n+1 end
 p.zones:SetText("Wybrane krainy ("..n..")")
 p.all:Sync()
 local rows={{header=true,cells={"","KRAINA","LVL"}}}
 for _,z in ipairs(F.zones) do
  if p.showAll or d.zones[z.n] or (lvl and z.min and lvl>=z.min and lvl<=z.max) then
   local id=z.n
   rows[#rows+1]={id=id,check=d.zones[id] and d.kind=="Z" or false,
    cells={"",z.name,z.min and (z.min.."-"..z.max) or "?"},
    onClick=function() local ok,why=F.toggleZone(id);if not ok and why then ns.print(why,ns.C.warn) end;P.refresh(p) end}
  end
 end
 p.zoneList:SetRows(rows);T.paintBoxes(p.zoneList)
 local msg,why=F.announcement()
 p.info:SetText("|cffffd58cPODGLAD OGLOSZENIA|r\n\n"..(msg or why or "Wybierz ustawienia").."\n\nWylaczono automatyczne wyszukiwanie i oglaszanie.\nNie pobiera ani nie porownuje zgloszen innych graczy.")
 p.announce:SetEnabled(msg~=nil)
end
