-- INNOMINATE • guild raid preparation sheet. No inventory reads or network traffic.
local _,ns=...
local L=ns.L
local S=ns.Skin
local function profiles()
    local physical="Natural Aggression / Natural Precision"
    local titan="Natural Precision / of the Titans"
    local power="Supreme Power"
    local wisdom="Distilled Wisdom"
    local mongoose,agi="Elixir of the Mongoose","Elixir of Greater Agility"
    local bear,str="Elixir of the Grizzly","Elixir of Greater Strength"
    local strength=str.." / Juju Power"
    local cleric,clericLow="Greater Cleric's Elixir","Cleric's Elixir / Lesser Cleric's Elixir"
    local mageblood,mageLow="Greater Mageblood Elixir","Mageblood / Lesser Mageblood"
    local arcane,arcLow="Greater Arcane Elixir","Arcane Elixir / Lesser Arcane Elixir"
    local armor,armorLow="Elixir of the Phalanx / Gift of Arthas","Elixir of Greater Fortitude / Greater Defense"
    local holy,shadow,nature="Elixir of Holy Power","Elixir of Shadow Power","Elixir of Nature Power"
    local fish,steak,soup,turtle="Baked Salmon","Swiftstrike Steak","Nightfin Soup / Sage's Tea","Savory Turtle Stew"
    local lobster=fish.." / Lobster Stew"
    local stones="Elemental Sharpening Stone / Dense Sharpening Stone / Dense Weightstone"
    local manaOil,wizard="Mana Oil","Wizard Oil"
    local frenzy,rage,spell,mana,shield="Major Frenzy Potion","Mighty Rage Potion","Major Spellblasting Potion","Major Mana Potion","Greater Stoneshield Potion"
    local caster=spell.."; "..mana
    local ranged=mana.."; "..frenzy
    local sapper="Goblin Sapper Charge"
    local rune="Demonic Rune"
    local mind=rune.."; Cerebral Cortex Compound"
    local juju="Juju Power; Juju Might; ROIDS; "
    local hunter="Juju Might; Ground Scorpok Assay; "..sapper
    local dynamite="SAF-T Clever Dynamite"
    local function heal(food)
        return {wisdom,cleric,clericLow,mageblood,mageLow,food or soup,manaOil,mana,rune.."; Major Mender's Potion"}
    end
    local function tank(pot,extras)
        return {titan,bear,str,armor,armorLow,turtle,stones,pot,extras}
    end
    local function magic(second,food,oil,pot,extras)
        return {power,arcane,arcLow,second,"—",food,oil,pot,extras}
    end
    local arms={physical,mongoose,agi,bear,strength,"Smoked Desert Dumplings",stones,frenzy.."; "..rage,juju..sapper}
    local bm={"Natural Aggression / Distilled Wisdom",mongoose,agi,mageblood,"Juju Might",steak,manaOil,ranged,hunter}
    local rogue={physical,mongoose,agi,bear,strength,steak,"Deadly Poison IV + Instant Poison VI; "..stones,frenzy,"Thistle Tea; Juju Might; Dragonbreath Chili; "..sapper}
    local fire=magic("Elixir of Fire Power",fish,"Wizard Oil; Scroll of Imbue Greater Flame / Frost",caster,sapper.."; "..dynamite)
    local lock=magic(shadow,fish,L["Wizard Oil / Major Firestone or Major Spellstone (by Fire/Shadow Brand)"],caster,mind.."; "..sapper)
    local priest=heal()
    return {
        {"Warrior","c79c6e",{{"Arms","D",arms},{"Fury","D",arms},{"Protection","T",tank(shield.."; "..rage,juju..sapper)}}},
        {"Paladin","f58cba",{
            {"Holy","H",heal(soup.." / Bat Hachee |cff8fe8ac(+20 Intellect)|r")},
            {"Protection","T",{"Supreme Power / of the Titans",arcane,arcLow,holy,"—",fish.." / "..turtle,wizard,spell,sapper.."; Juju Might"}},
            {"Retribution","D",{power,mongoose.." / "..arcane.." / "..holy,agi,bear,strength,"Lobster Stew","Shadow Oil / Brilliant Wizard Oil / "..stones,spell.."; "..frenzy,"Juju Power; ROIDS; "..sapper}}}},
        {"Hunter","abd473",{{"Beast Mastery","D",bm},{"Marksmanship","D",bm},
            {"Survival","D",{physical.." / Distilled Wisdom "..L["(melee variant)"],mongoose,agi,bear,"Juju Might",steak,stones.." "..L["on the melee weapon (melee weave)"],ranged,hunter}}}},
        {"Rogue","fff569",{{"Assassination","D",rogue},{"Combat","D",rogue},{"Subtlety","D",rogue}}},
        {"Priest","ffffff",{{"Holy","H",priest},{"Discipline","H",priest},{"Shadow","D",magic(shadow,fish,wizard,spell,mind)}}},
        {"Shaman","0070de",{
            {"Elemental","D",magic(nature,fish,wizard,caster,rune.."; Elixir of Sages / Sages "..L["(if listed in the set)"])},
            {"Enhancement","D",{power.." / "..physical,mongoose,agi,bear,strength,"Bat Hachee / "..steak,L["Windfury / Rockbiter (by weapon and group); stone/oil, if compatible"],ranged,"Juju Power; ROIDS; Juju Might; "..sapper}},
            {"Restoration","H",heal()}}},
        {"Mage","69ccf0",{{"Arcane","D",magic("Elixir of the Owl",lobster,wizard,caster,rune.."; "..sapper.."; "..dynamite)},{"Fire","D",fire},{"Frost","D",fire}}},
        {"Warlock","9482c9",{{"Affliction","D",lock},{"Demonology","D",lock},{"Destruction","D",lock}}},
        {"Druid","ff7d0a",{
            {"Balance","D",magic(nature,lobster,wizard,caster,mind.."; "..dynamite)},
            {"Feral Cat","D",{physical,mongoose,agi,bear,strength,steak,stones,frenzy.."; "..rage,"Thistle Tea; Juju Power; Ground Scorpok Assay; "..sapper}},
            {"Feral Bear","T",tank(rage.."; "..shield,juju.."Lung Juice Cocktail")},
            {"Restoration","H",heal()}}}
    }
end

local function build(pane)
    local data=profiles()
    local role={D="|cffff5252DPS|r",T="|cff559fffTank|r",H="|cff44dd66Heal|r"}
    local ci,si=1,1
    local _,own=UnitClass("player")
    local classButtons,specButtons={},{}
    local function anchor(o,parent,x,y)
        o:ClearAllPoints()
        o:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    end
    local title=S.heading(pane,L["Raid requirements"],18)
    anchor(title,pane,4,4)
    local intro=S.text(pane,L["Choose a class and specialization"],true)
    intro:SetPoint("TOPRIGHT",pane,"TOPRIGHT",-10,-8)
    local feed=CreateFrame("ScrollFrame",nil,pane)
    local body=CreateFrame("Frame",nil,feed)
    body:SetSize(1,1)
    feed:SetScrollChild(body)
    feed.child,feed.offset=body,0
    local bar=S.scrollBar(pane,feed)
    feed:EnableMouseWheel(true)
    feed:SetScript("OnMouseWheel",function(f,d) S.scrollTo(f,S.scrollOffset(f)-d*S.SCROLL_STEP*2) end)
    local function text()
        local t=S.text(body,"",false,"GameFontHighlight")
        t:SetWordWrap(true)
        t:SetJustifyH("LEFT")
        t:SetSpacing(3)
        return t
    end
    local function field(t,value,x,y,w)
        anchor(t,body,x,y)
        t:SetWidth(w)
        t:SetHeight(0)
        t:SetText(value)
        local h=math.ceil(t:GetStringHeight())+3
        t:SetHeight(h)
        return h
    end
    local name=S.heading(body,"",16)
    local divider=S.rule(body)
    local rows={}
    for i,l in ipairs({"Flask",L["Elixirs"],L["Elixir 1"],L["Elixir 2"],L["Food"],L["Oil / stone / imbue"],L["Potions"],L["Extras"]}) do
        local bg=body:CreateTexture(nil,"BACKGROUND")
        bg:SetColorTexture(.12,.26,.19,i==2 and .55 or i%2==0 and .28 or .14)
        rows[i]={bg=bg,label=l,left=text(),a=text(),b=text()}
    end
    local footer=text()
    local function render()
        local width=math.floor(pane:GetWidth())-22
        if width<330 then return end
        local class=data[ci]
        local spec=class[3][si]
        local values=spec[3]
        local cols=width>=800 and 9 or width>=450 and 5 or 3
        local bw=math.floor((width-4*(cols-1))/cols)
        for i,b in ipairs(classButtons) do
            anchor(b,pane,4+((i-1)%cols)*(bw+4),34+math.floor((i-1)/cols)*31)
            b:SetWidth(bw)
            S.setSelected(b,i==ci)
        end
        local top=34+math.ceil(9/cols)*31
        local count=#class[3]
        local per=width<560 and 2 or count
        local sw=math.min(218,math.floor((width-6*(per-1))/per))
        for i,b in ipairs(specButtons) do
            if i<=count then
                anchor(b,pane,4+((i-1)%per)*(sw+6),top+math.floor((i-1)/per)*31)
                b:SetWidth(sw)
                b:SetText(class[3][i][1])
                S.setSelected(b,si==i)
                b:Show()
            else b:Hide() end
        end
        top=top+math.ceil(count/per)*31+7
        anchor(feed,pane,4,top)
        feed:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT",-18,4)
        bar:ClearAllPoints()
        bar:SetPoint("TOPRIGHT",pane,"TOPRIGHT",-3,-top)
        bar:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT",-3,4)
        body:SetWidth(width)
        local y=field(name,class.color..class[1].."|r   /   "..spec[1].."    •    "..role[spec[2]],3,3,width-8)+12
        anchor(divider,body,0,y)
        divider:SetWidth(width)
        y=y+9
        local x=math.min(187,math.floor(width*.26))
        local half=math.floor((width-x)/2)
        for i,r in ipairs(rows) do
            local h=field(r.left,"|cffffd476"..r.label.."|r",10,y+10,x-17)
            if i>=2 and i<=4 then
                local a,b
                if i==2 then a,b="|cff94e4ae"..L["Optimal / stack"].."|r","|cff9ecbff"..L["Budget"].."|r"
                else a,b=values[i*2-4],values[i*2-3] end
                h=math.max(h,field(r.a,a,x,y+10,half-14),field(r.b,b,x+half,y+10,half-10))
            else
                h=math.max(h,field(r.a,values[i==1 and 1 or i+1],x,y+10,width-x-12))
                r.b:Hide()
            end
            h=math.max(38,h+18)
            anchor(r.bg,body,0,y)
            r.bg:SetSize(width,h)
            y=y+h+3
        end
        y=y+10
        local note="|cffabbeb3"..L["The / sign separates variants. A dash means no budget substitute is given."].."|r"
        y=y+field(footer,note,6,y,width-12)
        body:SetHeight(y+14)
        S.scrollTo(feed,0)
    end
    for i,c in ipairs(data) do
        local token=c[1]:upper()
        if own==token then ci=i end
        local color=RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
        c.color="|cff"..(color and color.colorStr and color.colorStr:sub(-6) or c[2])
        local b=S.button(pane,c.color..c[1].."|r",86,26)
        classButtons[i]=b
        b:SetScript("OnClick",function() ci,si=i,1;render() end)
    end
    for i=1,4 do
        local b=S.button(pane,"",150,26)
        specButtons[i]=b
        b:SetScript("OnClick",function() si=i;render() end)
    end
    pane:HookScript("OnSizeChanged",render)
    pane:HookScript("OnShow",render)
    render()
end
ns.UI.registerTab({id="raidPrep",label=ns.Lkey("Raid requirements"),short="Wymogi",group="rules",order=3,
    icon="Interface\\Icons\\INV_Potion_76",build=build,refresh=function() end})
