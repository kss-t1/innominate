-- Static guide, built on first visit. Independent of raid and loot sessions.
local _,ns=...
local L=ns.L
local S=ns.Skin
local function build(pane)
    local colors={Warrior="c79c6e",Paladin="f58cba",Hunter="abd473",Rogue="fff569",
        Priest="ffffff",Shaman="0070de",Mage="69ccf0",Warlock="9482c9",Druid="ff7d0a"}
    local tags={}
    for name,hex in pairs(colors) do
        local c=RAID_CLASS_COLORS and RAID_CLASS_COLORS[name:upper()]
        if c and c.colorStr then hex=c.colorStr:sub(-6)
        elseif c and c.r then hex=("%02x%02x%02x"):format(math.floor(c.r*255+.5),math.floor(c.g*255+.5),math.floor(c.b*255+.5)) end
        tags[name]="|cff"..hex..name.."|r"
    end
    for _,r in ipairs({"Pogromca","Arcyrzemieslnik","Czempion","Zdobywca","Straznik","Czeladnik","Towarzysz","Bezimienny","Rada","Opiekun"}) do
        tags[r]=ns.Distribution.rankText(r)
    end
    for name,hex in pairs({Tank="559fff",Heal="44dd66",DPS="ff5252",SoftRes="ffd476",Need="77ec94",Greed="84baff",Pass="adb1b9"}) do
        tags[name]="|cff"..hex..name.."|r"
    end
    local function paint(t) return (t:gsub("{([^}]+)}",tags)) end
    local title=S.heading(pane,L["Loot rules"],18)
    title:SetPoint("TOPLEFT",4,-4)
    local legend=S.text(pane,paint("{Tank}     •     {Heal}     •     {DPS}"),false,"GameFontHighlight")
    legend:SetPoint("TOPRIGHT",-18,-7)
    local feed=CreateFrame("ScrollFrame",nil,pane)
    feed:SetPoint("TOPLEFT",4,-70)
    feed:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT",-18,5)
    local body=CreateFrame("Frame",nil,feed)
    body:SetSize(1,1)
    feed:SetScrollChild(body)
    feed.child,feed.offset=body,0
    local bar=S.scrollBar(pane,feed)
    bar:SetPoint("TOPRIGHT",pane,"TOPRIGHT",-3,-70)
    bar:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT",-3,5)
    feed:EnableMouseWheel(true)
    feed:SetScript("OnMouseWheel",function(self,d) S.scrollTo(self,S.scrollOffset(self)-d*S.SCROLL_STEP*2) end)
    local rows,links={},{}
    local function row(text,kind)
        local fs
        if kind then fs=S.heading(body,paint(text),kind==1 and 16 or 14)
        else fs=S.text(body,paint(text),false,"GameFontHighlight") end
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        fs:SetSpacing(3)
        local r={fs=fs,kind=kind}
        rows[#rows+1]=r
        return r
    end
    local function section(short,name)
        local r=row(L[name],1)
        local b=S.button(pane,L[short],110,26)
        b:SetScript("OnClick",function() S.scrollTo(feed,r.y or 0) end)
        links[#links+1]=b
    end
    local function h(t) row(L[t],2) end
    local function p(t)
        t=L[t]
        if t:match("^{DPS}") or t:match("^{Tank}") or t:match("^{Heal}") then
            for part in t:gmatch("[^\n]+") do row(part) end
        else row(t) end
    end

    section("Rules and choices","|cffff5050SIGNING UP FOR A RAID MEANS ACCEPTING THE LOOT RULES|r")
    p("|cffff6565By signing up for a raid you declare that you have read the loot rules and fully accept them.|r")
    h("{Opiekun} and {Rada}")
    p("{Opiekun} never has priority because of the role. The same rules apply as to the other players with the highest active rank. Rada members get no extra privilege for the role either.")
    h("Two reservations for the raid leader")
    p("Only the person leading this raid group has top priority for two different items reserved before the raid. It is the reward for leading. It may be a Rada member, {Opiekun} or another appointed player. In \"Raid Groups\" mark this person as RL before the distribution starts.")
    p("Example. One of the four Rada members leads the raid. {Opiekun} is in the group too. Only the leader has priority in {SoftRes}. The other three Rada members and the Opiekun follow the normal rules. The leader gets no extra reservations and no priority in {Need} or {Greed}.")
    h("|cffff922dLegendary items   •   90-day activity only|r")
    p("Nobody, the leader included, may reserve a legendary item or assign it to themselves. To claim a legendary, choose {Need}. If you don't need it, choose {Pass}. Priority goes to the highest attendance in approved raids of the last 90 days. Rank, role and SoftRes do not affect the result.")
    p("You can check attendance in \"Raid Attendance\". Approved late arrivals, early leaves and bench also count as activity. With identical attendance only the players with the best result roll. Missing data for a claimant holds the recommendation. If the winner is the Master Looter, keep the result. Another Master Looter must hand over the legendary.")
    h("01   How to claim a regular item")
    p("{SoftRes}   >   {Need}   >   {Greed}   >   {Pass}")
    p("Choose one option for each item and click \"Submit choices\". If you change your mind, submit again before voting closes. \"Pass on everything\" marks a pass on all items. You can then change single choices.")
    h("{SoftRes}   •   top priority, up to two items")
    p("Before the raid open \"Assign your loot\", choose the event and check the group. Insert an item from the catalog, paste a link or type the ID and click \"Save reservations\". SoftRes 1 and SoftRes 2 have the same value. You can reserve one or two different items. The same item does not give two chances.")
    p("Reservations apply to the active lineup of the chosen raid. The bench has no active claim. Changes end when the raid starts, or earlier when the Opiekun or Rada locks them. Before the start, check that you see your entry by the right item.")
    p("When the item drops, click {SoftRes}. The entry on the list alone does not replace an answer. A valid {SoftRes} beats every {Need} and {Greed}, also with a lower rank or lighter armor. You must still be able to use the item. After the leader's priority, several reservations are decided by fit, armor, rank and a roll if needed.")
    h("{Need}   •   badly needed for Main Spec")
    p("Choose it when the item matters a lot for your main set for the role agreed with the RL. Example: you tank with a shield and need it to survive the fight. If someone uses a valid reservation, their claim is considered first.")
    h("{Greed}   •   a regular upgrade or Off Spec")
    p("Choose it for a smaller upgrade, a set for your second specialization or an alternative set. Both reasons go to the same pool. Example: you heal the raid but are collecting a weapon to play as {DPS}. Tell the ML which specialization you need it for.")
    h("{Pass}   •   I don't need it")
    p("You give up this item, even if you have a reservation. You don't take part in the roll. No answer is not a claim either. If nobody claims, the Master Looter may skip the item.")

    section("Ranks and roll","02   What decides with the same choice")
    p("First we pick the highest pool with eligible players. Only within it do we compare the next criteria. Once one player gains the edge, later criteria don't change the result.")
    h("1   Use and armor")
    p("Main use beats secondary use. For example a bow used for dealing damage has priority over a bow worn only for stats. With the same use, the class's primary armor type has priority. An asterisk in the ML panel marks lighter armor.")
    h("2   Guild rank")
    p("I       {Pogromca}   =   {Arcyrzemieslnik}   =   {Czempion}\nThe top tier takes effect for the whole Order once the first Pogromca rank is earned. Until then these three have the same priority as the highest active tier.")
    p("II      {Zdobywca}   =   {Straznik}   =   {Czeladnik}\nThis tier takes effect with the first Zdobywca in the Order. Before that these three have the same priority as Towarzysz.")
    p("III     {Towarzysz}\nAhead of tier IV with the same choice, use and armor.")
    p("IV     {Bezimienny}\nCan beat a higher rank with a valid reservation, a higher choice category or a better fit.")
    p("The PvE, PvP and crafting paths within a tier are equal. You can check ranks in \"Raid Groups\". {Opiekun} and {Rada} count the same as the highest active tier. The ML assigns an unknown rank by hand.")
    h("3   Roll 1-100 and ties")
    p("A single eligible winner gets the recommendation without a roll. With equal priority the ML clicks \"Start roll\". Wait for the window, then click \"Roll 1-100\" or type /roll 1-100. The first valid result in the active round counts.")
    p("With results 91, 91 and 87 only the two players with 91 roll again. In the new round their new results count. The Master Looter approves the final award.")

    section("Classes and specs","03   Classes and specializations at raid level")
    p("For each specialization you'll find the items it has priority for within the same pool. The class color helps find a character, and the role color tells sets apart. {Tank}: defense. {Heal}: healing. {DPS}: damage. 1H means a one-handed weapon, 2H two-handed, and dual wield two 1H weapons.")
    h("{Warrior}   •   Plate")
    p("{Tank}   Protection: a shield with block, a 1H weapon for tanking, Plate with Defense, avoidance and damage reduction.\n{DPS}   Arms: 2H swords, axes and maces and polearms for dealing damage. Priority for Plate with strength and melee attack bonuses.\n{DPS}   Fury: two 1H weapons for dual wield, or a 2H weapon with a declared 2H set. Bows, crossbows and guns are secondary for all three specializations.")
    h("{Paladin}   •   Plate")
    p("{Tank}   Protection: a shield with block, a 1H sword, axe or mace for tanking, and defensive Plate.\n{Heal}   Holy: a 1H mace or sword and a shield with a healing bonus. Priority for healer Plate.\n{DPS}   Retribution: 2H swords, axes, maces and polearms with strength or melee damage bonuses. No priority for tank and healer shields.")
    h("{Hunter}   •   Mail")
    p("{DPS}   Beast Mastery (BM): priority for bows, crossbows and guns. Mail with Agility, Ranged Attack Power and pet bonuses. A melee weapon for stats is secondary.\n{DPS}   Marksmanship (MM): the same priority for bows, crossbows and guns as BM. Mail with Agility, shot bonuses and Ranged Attack Power. A melee weapon is secondary.\n{DPS}   Survival (SV): priority for 2H or dual wield weapons. Polearms, staves, swords and axes fit a 2H set. Two 1H swords, 1H axes, daggers or fist weapons fit dual wield. Both hands are Main Spec. Bows, crossbows and guns are secondary. SV has no priority for them.")
    h("{Shaman}   •   Mail")
    p("{DPS}   Enhancement: axes, maces, staves or fist weapons for melee. Mail with physical bonuses and melee hit effects.\n{DPS}   Elemental: a staff, or a 1H weapon and a shield, with a spell damage bonus, especially Nature. Caster Mail.\n{Heal}   Restoration: a staff, or a 1H weapon and a shield, with a healing bonus. Mail with Healing and mana regeneration. A shield with block goes to the tank first.")
    h("{Rogue}   •   Leather")
    p("{DPS}   Assassination: daggers for both hands, Leather with Agility, and poison and melee attack bonuses.\n{DPS}   Combat: two 1H weapons for physical damage, including swords, axes, maces and fist weapons. The off-hand weapon has full Main Spec priority.\n{DPS}   Subtlety: daggers for dagger attacks, a second 1H weapon and Leather with Agility. Bows, crossbows and guns are secondary for all specializations.")
    h("{Druid}   •   Leather")
    p("{Tank}   Feral Bear: defensive Leather, tank jewelry and weapons with DPS and survivability bonuses. Staves, polearms and 2H maces with strength (STR) are also Main Spec. No shields or block bonuses.\n{DPS}   Feral Cat: polearms, staves and 2H maces with high DPS and Strength (STR) or Agility (AGI) are the main Main Spec weapons. Missing AGI does not lower the priority of a weapon with STR. The primary armor is Leather with Agility. For a polearm with AGI you have the same priority as {Hunter} Survival.\n{DPS}   Balance: a staff, dagger or 1H mace with an off-hand item. Leather and jewelry with spell, Arcane or Nature bonuses.\n{Heal}   Restoration: a staff or a 1H weapon with an off-hand item, Leather and jewelry that favor Healing and mana regeneration.")
    h("{Priest}   •   Cloth")
    p("{Heal}   Discipline: a staff or a 1H mace with an off-hand item, Cloth and trinkets for healing, shields and mana regeneration.\n{Heal}   Holy: a staff or a 1H weapon with an off-hand item, Cloth and jewelry with Healing. With general healing bonuses Holy and Discipline are equal.\n{DPS}   Shadow: weapons, wands, Cloth and trinkets with Shadow Damage, Spell Damage and effects that boost damage over time.")
    h("{Mage}   •   Cloth")
    p("{DPS}   Arcane: caster weapons, Cloth and jewelry with Arcane Damage. {Druid} Balance can also use an Arcane bonus.\n{DPS}   Fire: items with Fire Damage and effects that boost fire spells. Equal priority with other fire-based specializations.\n{DPS}   Frost: items with Frost Damage and frost spell effects. All three specializations have equal access to staves, 1H swords, daggers, wands and off-hand items with general Spell Damage.")
    h("{Warlock}   •   Cloth")
    p("{DPS}   Affliction: Shadow Damage and trinkets that boost damage over time.\n{DPS}   Demonology: gear with demon and spell damage bonuses.\n{DPS}   Destruction: Fire Damage in a fire set or Shadow Damage in a shadow set. All three specializations have priority for Cloth and equal access to staves, 1H swords, daggers, wands and caster off-hand items.")

    section("Gear","04   How to judge an item")
    h("Primary armor")
    p("Cloth      {Mage}   •   {Priest}   •   {Warlock}\nLeather   {Rogue}   •   {Druid}\nMail        {Hunter}   •   {Shaman}\nPlate       {Warrior}   •   {Paladin}")
    p("For your class's armor you choose {Need} or {Greed}. For lighter armor you can choose {Greed} or use a valid {SoftRes}, but not {Need}. Within the same pool and use, lighter armor goes to its primary classes first. A class cannot claim a heavier type it doesn't use. Cloaks, rings, necklaces and trinkets have no Cloth priority.")
    h("Weapons and off-hand items")
    p("Bows, crossbows and guns: {Hunter} Beast Mastery and Marksmanship have priority. {Hunter} Survival, {Warrior} and {Rogue} have secondary use. With the same choice they can get the weapon only when no eligible BM or MM is left.")
    p("A 2H mace with high DPS and Strength. {Druid} Feral Cat, {Warrior} Arms and {Paladin} Retribution choose {Need}. All have main use. Rank decides, and with equal rank a roll.")
    p("A polearm with Agility: {Druid} Feral and {Hunter} Survival have equal priority. {Hunter} BM and MM using the bonuses are in the secondary group.")
    p("Off-hand means the second hand. Off Spec means the second specialization. {Hunter} Survival with dual wield can claim {Need} for a second 1H weapon. A weapon for the second specialization's set is claimed with {Greed}.")
    p("Staves, wands, maces and off-hand items for casters: judge the spell effects. {Warrior}, {Paladin} and {Shaman} can wear shields. Block matters for a tank with a shield, and a healing bonus for a healer.")
    h("Stats and special effects")
    p("{Heal}   When the healing bonus clearly exceeds the spell damage bonus, healers have priority. With a general bonus we allow equal use by casters and healers.")
    p("{Tank}   Defense, damage reduction and avoidance support survivability. Stamina alone is not enough for priority. Check whether the character uses the specific effect, e.g. block.")
    p("{DPS}   A bonus to one school of magic gives priority to that school's specializations. With general Spell Damage casters are equal. Ranged Attack Power gives priority to BM and MM, and melee attack bonuses go to melee players first.")
    p("Trinkets and jewelry: check what triggers the effect. A melee hit, a shot, a spell, a heal and taking damage are different conditions. Check how it works in druid form. For tokens, relics and sets, verify the class list and what the exchange gives.")

    section("Examples and ML","05   Example decisions and Master Loot")
    h("The same item, a different choice")
    p("A bow. Both players click {Need}. {Hunter} MM with the rank {Bezimienny} has priority over {Hunter} SV with the rank {Zdobywca}. If SV has a valid {SoftRes} and MM chooses {Need}, SV wins. With two regular reservations MM has priority, unless SV leads this group.")
    p("Leather with Agility. {Hunter} has a valid {SoftRes} and {Rogue} chooses {Need}. {Hunter} wins, because their claim is in a higher pool.")
    p("The same Leather without reservations. {Hunter} can choose {Greed} and {Rogue} chooses {Need}. {Rogue} with the rank {Bezimienny} wins over {Hunter} with the rank {Towarzysz}, because Leather is the rogue's primary armor. Two valid reservations with equal use are decided the same way.")
    p("A ring with a healing bonus. With two {Need} claims, {Priest} Holy has priority over {Mage} using only a small damage bonus.")
    p("A ring with Agility. Two equal {SoftRes} claims, the same use, ranks {Straznik} and {Czeladnik}. Both players roll. The reservation number and when it was saved do not affect the result.")
    p("A one-handed weapon. {Warrior} Fury needs it for the off hand and clicks {Need}. {Paladin} Holy wants it for a second set and clicks {Greed}. {Warrior} wins regardless of rank.")
    h("Leader's guide")
    p("1. Agree roles and specializations before the raid. In this version the leader who starts the session must also be the Master Looter. In AUTO mode open the loot after the fight and choose the raid from the menu. In MANUAL mode click the scan button. You change the mode in the \"Assign your loot\" tab. Alternatively use the panel: in \"Assign your loot\" choose the right raid with locked reservations and click \"Loot distribution\". Leave the loot window open.")
    p("2. Before the first roll or award, set the highest active tier in this session. Click the \"Max\" button from Towarzysz through Zdobywca to Pogromca. Check the RL's name. If you see \"No RL bonus\", check the leader's mark in the group and open the distribution again. Fill in your own answers through \"My choices\", check the counter and close the choices.")
    p("3. For a legendary, compare attendance. For each regular item choose \"Use\". The profiles are General, Healing, Tank, Physical, Magic and School / effect. Changing the profile removes the manual fits for that item. For special effects read the item description.")
    p("4. Click the {Hunter} class name to choose BM (Beast Mastery), MM (Marksmanship) or SV (Survival). For a {Druid} with the {DPS} role choose Feral or Balance. For an unknown rank click its name. Check all pages of the list. Set the tiers before the first roll or award.")
    p("5. Click a player's fit field. Main means full use, Secondary means partial benefit, Excluded removes the claim from the contest. For {Greed} check the declared second specialization. A question mark needs the ML's decision.")
    p("6. Click \"Approve priorities\". If there are equal candidates, start a roll. Check the recipient, award the item and confirm receipt only after checking the game message. The command /inno loot test lets you practice these steps without handing out real loot.")
    p("The addon uses the data about the item, class, role and the leader's decisions. It does not judge talents, the size of an upgrade or how every effect works. Report doubts before the choices close.")

    local last
    local function layout()
        local width=math.floor(feed:GetWidth())
        if width<40 then return end
        if width~=last then
            last=width
            local w=math.floor((width-24)/#links)
            for i,b in ipairs(links) do
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT",pane,"TOPLEFT",4+(i-1)*(w+6),-33)
                b:SetWidth(w)
            end
            body:SetWidth(width)
            local y=4
            for _,r in ipairs(rows) do
                if r.kind then y=y+(r.kind==1 and 16 or 6) end
                r.y=y-4
                local fs=r.fs
                fs:ClearAllPoints()
                fs:SetPoint("TOPLEFT",body,"TOPLEFT",4,-y)
                fs:SetWidth(width-14)
                fs:SetHeight(0)
                local height=math.ceil(fs:GetStringHeight())+4
                fs:SetHeight(height)
                y=y+height+8
            end
            body:SetHeight(y+12)
        end
        S.scrollTo(feed,S.scrollOffset(feed))
    end
    feed:SetScript("OnSizeChanged",layout)
    pane:HookScript("OnShow",layout)
    layout()
end
ns.UI.registerTab({id="lootRules",label=ns.Lkey("Loot rules"),short="Lupy",group="rules",order=2,
    icon="Interface\\AddOns\\Innominate\\Assets\\RankMedalGold.tga",build=build,refresh=function() end})
