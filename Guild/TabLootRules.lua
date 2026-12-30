-- Static guide, built on first visit. Independent of raid and loot sessions.
local _,ns=...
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
    local title=S.heading(pane,"Rozdawanie lupu",18)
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
        local r=row(name,1)
        local b=S.button(pane,short,110,26)
        b:SetScript("OnClick",function() S.scrollTo(feed,r.y or 0) end)
        links[#links+1]=b
    end
    local function h(t) row(t,2) end
    local function p(t)
        if t:match("^{DPS}") or t:match("^{Tank}") or t:match("^{Heal}") then
            for part in t:gmatch("[^\n]+") do row(part) end
        else row(t) end
    end

    section("Zasady i wybory","|cffff5050ZAPIS NA RAJD OZNACZA AKCEPTACJE ZASAD PODZIALU LUPU|r")
    p("|cffff6565Zapisujac sie na rajd, oswiadczasz, ze zapoznales sie z zasadami podzialu lupu i w pelni je akceptujesz.|r")
    h("{Opiekun} i {Rada}")
    p("{Opiekun} nigdy nie ma pierwszenstwa z racji swojej funkcji. Obowiazuja go te same zasady co pozostalych graczy z najwyzsza aktywna ranga. Czlonkowie Rady rowniez nie maja dodatkowego przywileju za sama funkcje.")
    h("Dwie rezerwacje prowadzacego rajd")
    p("Wylacznie osoba prowadzaca te grupe rajdowa ma najwyzsze pierwszenstwo do dwoch roznych przedmiotow, ktore zarezerwowala przed rajdem. To nagroda za prowadzenie. Moze to byc czlonek Rady, {Opiekun} lub inny wyznaczony gracz. W „Grupach rajdowych” oznaczcie te osobe jako RL przed rozpoczeciem rozdania.")
    p("Przyklad. Rajd prowadzi jeden z czterech czlonkow Rady. W grupie jest tez {Opiekun}. Tylko prowadzacy ma pierwszenstwo w {SoftRes}. Pozostale trzy osoby z Rady i Opiekun podlegaja zwyklym zasadom. Prowadzacy nie dostaje dodatkowych rezerwacji ani pierwszenstwa w {Need} lub {Greed}.")
    h("|cffff922dPrzedmioty legendarne   •   wylacznie aktywnosc z 90 dni|r")
    p("Nikt, rowniez prowadzacy, nie moze zarezerwowac ani samodzielnie przypisac sobie przedmiotu legendarnego. Aby zglosic sie po legende, wybierz {Need}. Jezeli jej nie potrzebujesz, wybierz {Pass}. O pierwszenstwie decyduje najwyzsza frekwencja w zatwierdzonych rajdach z ostatnich 90 dni. Ranga, funkcja i SoftRes nie wplywaja na wynik.")
    p("Frekwencje sprawdzisz w „Obecnosci na rajdach”. Do aktywnosci licza sie rowniez zatwierdzone spoznienia, wczesniejsze wyjscia i rezerwa. Przy identycznej frekwencji rzucaja tylko osoby z najlepszym wynikiem. Brak danych u chetnego wstrzymuje rekomendacje. Jezeli zwyciezca jest Master Looter, zachowajcie wynik. Przekazanie legendy musi wykonac inny Master Looter.")
    h("01   Jak zglosic sie po zwykly przedmiot")
    p("{SoftRes}   >   {Need}   >   {Greed}   >   {Pass}")
    p("Wybierz jedna opcje przy kazdym przedmiocie i kliknij „Zatwierdz wybory”. Jesli zmienisz zdanie, zatwierdz ponownie przed zamknieciem glosowania. „Pass na wszystko” zaznacza rezygnacje przy wszystkich pozycjach. Potem mozesz zmienic pojedyncze wybory.")
    h("{SoftRes}   •   najwyzszy priorytet, do dwoch przedmiotow")
    p("Przed rajdem otworz „Przypisz swoj lup”, wybierz wydarzenie i sprawdz grupe. Wstaw przedmiot z katalogu, wklej link lub wpisz ID i kliknij „Zapisz rezerwacje”. SoftRes 1 i SoftRes 2 maja te sama wartosc. Mozesz zarezerwowac jeden lub dwa rozne przedmioty. Ten sam przedmiot nie daje dwoch szans.")
    p("Rezerwacje dotycza aktywnego skladu wybranego rajdu. Rezerwa nie ma aktywnego zgloszenia. Zmiany koncza sie wraz ze startem rajdu lub wczesniejsza blokada ze strony Opiekuna lub Rady. Przed startem sprawdz, czy widzisz swoj wpis przy wlasciwym przedmiocie.")
    p("Gdy przedmiot wypadnie, kliknij {SoftRes}. Sam wpis na liscie nie zastepuje odpowiedzi. Wazny {SoftRes} wygrywa z kazdym {Need} i {Greed}, takze przy nizszej randze lub lzejszym pancerzu. Nadal musisz moc uzywac przedmiotu. Po uwzglednieniu pierwszenstwa prowadzacego przy kilku rezerwacjach rozstrzygamy dopasowanie, pancerz, range i ewentualny roll.")
    h("{Need}   •   bardzo potrzebuje na Main Spec")
    p("Wybierz, gdy przedmiot ma duze znaczenie dla Twojego podstawowego zestawu na role ustalona z RL. Przyklad – tankujesz z tarcza i potrzebujesz jej do przezycia walki. Jesli ktos skorzysta z waznej rezerwacji, jego zgloszenie rozpatrujemy pierwsze.")
    h("{Greed}   •   zwykly upgrade lub Off Spec")
    p("Wybierz przy mniejszym ulepszeniu, zestawie na druga specjalizacje lub alternatywnym zestawie. Oba powody trafiaja do wspolnej puli. Przyklad – leczysz rajd, a kompletujesz bron do gry jako {DPS}. Powiedz ML, na jaka specjalizacje jej potrzebujesz.")
    h("{Pass}   •   nie potrzebuje")
    p("Rezygnujesz z tego przedmiotu, rowniez jesli masz rezerwacje. Nie bierzesz udzialu w rzucie. Brak odpowiedzi takze nie jest zgloszeniem. Jezeli nikt sie nie zglosi, Master Looter moze pominac przedmiot.")

    section("Rangi i roll","02   Co decyduje przy takim samym wyborze")
    p("Najpierw wybieramy najwyzsza pule z uprawnionymi graczami. Dopiero wewnatrz niej porownujemy kolejne kryteria. Jezeli jeden gracz uzyskuje przewage, dalsze kryteria nie zmieniaja wyniku.")
    h("1   Przeznaczenie i pancerz")
    p("Glowne zastosowanie wygrywa z pobocznym. Przykladowo luk sluzacy do zadawania obrazen ma pierwszenstwo przed lukiem noszonym jedynie dla statystyk. Przy takim samym zastosowaniu pierwszenstwo ma podstawowy typ pancerza klasy. Gwiazdka w panelu ML oznacza lzejszy pancerz.")
    h("2   Ranga gildyjna")
    p("I       {Pogromca}   =   {Arcyrzemieslnik}   =   {Czempion}\nNajwyzszy poziom wchodzi w zycie w calym Zakonie po zdobyciu pierwszej rangi Pogromcy. Do tego czasu ta trojka ma taki sam priorytet jak najwyzszy aktywny poziom.")
    p("II      {Zdobywca}   =   {Straznik}   =   {Czeladnik}\nTen poziom wchodzi w zycie wraz z pierwszym Zdobywca w Zakonie. Wczesniej ta trojka ma taki sam priorytet jak Towarzysz.")
    p("III     {Towarzysz}\nWyprzedza poziom IV przy takim samym wyborze, przeznaczeniu i pancerzu.")
    p("IV     {Bezimienny}\nMoze wygrac z wyzsza ranga dzieki waznej rezerwacji, wyzszej kategorii wyboru lub lepszemu dopasowaniu.")
    p("Sciezki PvE, PvP i rzemiosla w obrebie poziomu sa rownorzedne. Rangi sprawdzisz w „Grupach rajdowych”. {Opiekun} i {Rada} sa traktowani na rowni z najwyzszym aktywnym poziomem. Nieznana range ML przypisuje recznie.")
    h("3   Rzut 1–100 i remis")
    p("Jedyny uprawniony zwyciezca otrzymuje rekomendacje bez rzutu. Przy rownym priorytecie ML klika „Rozpocznij roll”. Poczekaj na okno, a potem kliknij „Rzuc 1–100” albo wpisz /roll 1-100. Liczy sie pierwszy prawidlowy wynik w aktywnej rundzie.")
    p("Przy wynikach 91, 91 i 87 ponownie rzucaja tylko dwie osoby z 91. W nowej rundzie licza sie ich nowe wyniki. Ostateczny przydzial zatwierdza Master Looter.")

    section("Klasy i spec.","03   Klasy i specjalizacje na poziomie rajdowym")
    p("Przy kazdej specjalizacji znajdziesz przedmioty z pierwszenstwem w tej samej puli. Kolor klasy ulatwia odnalezienie postaci, a kolor roli odroznia zestawy. {Tank} – obrona. {Heal} – leczenie. {DPS} – obrazenia. 1H oznacza bron jednoreczna, 2H dwureczna, a dual wield dwie bronie 1H.")
    h("{Warrior}   •   Plate")
    p("{Tank}   Protection – tarcza z blokiem, bron 1H do tankowania, Plate z Defense, unikami i redukcja obrazen.\n{DPS}   Arms – miecze, topory i bulawy 2H oraz polearmy do zadawania obrazen. Pierwszenstwo do Plate z sila i premiami do atakow wrecz.\n{DPS}   Fury – obie bronie 1H do dual wield albo bron 2H przy zadeklarowanym zestawie 2H. Luk, kusza i bron palna sa poboczne dla wszystkich trzech specjalizacji.")
    h("{Paladin}   •   Plate")
    p("{Tank}   Protection – tarcza z blokiem, miecz, topor lub bulawa 1H do tankowania oraz defensywne Plate.\n{Heal}   Holy – bulawa lub miecz 1H i tarcza z premia do leczenia. Pierwszenstwo do Plate dla healera.\n{DPS}   Retribution – miecze, topory, bulawy 2H i polearmy z sila lub premiami do obrazen wrecz. Bez pierwszenstwa do tarcz tanka i healera.")
    h("{Hunter}   •   Mail")
    p("{DPS}   Beast Mastery (BM) – pierwszenstwo do lukow, kusz i broni palnej. Mail z Agility, Ranged Attack Power i premiami dla zwierzecia. Bron wrecz dla statystyk jest poboczna.\n{DPS}   Marksmanship (MM) – takie samo pierwszenstwo do lukow, kusz i broni palnej jak BM. Mail z Agility, premiami do strzalow i Ranged Attack Power. Bron wrecz jest poboczna.\n{DPS}   Survival (SV) – pierwszenstwo do broni 2H lub dual wield. Do zestawu 2H pasuja polearmy, kostury, miecze i topory. Do dual wield pasuja dwa miecze 1H, topory 1H, sztylety lub bron piesciowa. Obie rece naleza do Main Spec. Luki, kusze i bron palna sa poboczne. SV nie ma do nich pierwszenstwa.")
    h("{Shaman}   •   Mail")
    p("{DPS}   Enhancement – topory, bulawy, kostury lub bron piesciowa do walki wrecz. Mail z premiami fizycznymi i efektami trafien wrecz.\n{DPS}   Elemental – kostur albo bron 1H i tarcza z premia do obrazen zaklec, zwlaszcza Nature. Mail dla castera.\n{Heal}   Restoration – kostur albo bron 1H i tarcza z premia do leczenia. Mail z Healing i regeneracja many. Tarcza z blokiem ma pierwszenstwo u tanka.")
    h("{Rogue}   •   Leather")
    p("{DPS}   Assassination – sztylety do obu rak, Leather z Agility oraz premie do trucizn i atakow wrecz.\n{DPS}   Combat – dwie bronie 1H do obrazen fizycznych, w tym miecze, topory, bulawy i bron piesciowa. Bron do drugiej reki ma pelny priorytet Main Spec.\n{DPS}   Subtlety – sztylety do atakow wymagajacych sztyletu, druga bron 1H oraz Leather z Agility. Luki, kusze i bron palna sa poboczne dla wszystkich specjalizacji.")
    h("{Druid}   •   Leather")
    p("{Tank}   Feral Bear – defensywne Leather, bizuteria tanka i bron z DPS oraz premiami do przezywalnosci. Kostury, polearmy i bulawy 2H z sila (STR) rowniez naleza do Main Spec. Bez tarcz i premii do bloku.\n{DPS}   Feral Cat – polearmy, kostury i bulawy 2H z wysokim DPS oraz Strength (STR) lub Agility (AGI) to bron glowna na Main Spec. Brak AGI nie obniza priorytetu broni z STR. Pancerz podstawowy to Leather z Agility. Do polearmu z AGI masz taki sam priorytet jak {Hunter} Survival.\n{DPS}   Balance – kostur, sztylet lub bulawa 1H z przedmiotem do drugiej reki. Leather i bizuteria z premiami do zaklec, Arcane lub Nature.\n{Heal}   Restoration – kostur albo bron 1H z przedmiotem do drugiej reki, Leather i bizuteria z przewaga Healing oraz regeneracja many.")
    h("{Priest}   •   Cloth")
    p("{Heal}   Discipline – kostur albo bulawa 1H z przedmiotem do drugiej reki, Cloth i trinkety na leczenie, oslony oraz regeneracje many.\n{Heal}   Holy – kostur lub bron 1H z przedmiotem do drugiej reki, Cloth i bizuteria z Healing. Przy uniwersalnych premiach do leczenia Holy i Discipline sa rownorzedne.\n{DPS}   Shadow – bron, rozdzki, Cloth i trinkety z Shadow Damage, Spell Damage i efektami wzmacniajacymi obrazenia okresowe.")
    h("{Mage}   •   Cloth")
    p("{DPS}   Arcane – bron czarujacego, Cloth i bizuteria z Arcane Damage. Premie do Arcane moze rowniez wykorzystac {Druid} Balance.\n{DPS}   Fire – przedmioty z Fire Damage oraz efekty wzmacniajace czary ognia. Rowny priorytet z innymi specjalizacjami opartymi na ogniu.\n{DPS}   Frost – przedmioty z Frost Damage i efektami czarow mrozu. Wszystkie trzy specjalizacje maja rowny dostep do kosturow, mieczy 1H, sztyletow, rozdzek i przedmiotow do drugiej reki z uniwersalnym Spell Damage.")
    h("{Warlock}   •   Cloth")
    p("{DPS}   Affliction – Shadow Damage oraz trinkety wzmacniajace obrazenia okresowe.\n{DPS}   Demonology – wyposazenie z premiami do demona i obrazen zaklec.\n{DPS}   Destruction – Fire Damage w zestawie ognia lub Shadow Damage w zestawie cienia. Wszystkie trzy specjalizacje maja pierwszenstwo do Cloth i rowny dostep do kosturow, mieczy 1H, sztyletow, rozdzek i przedmiotow do drugiej reki dla casterow.")

    section("Ekwipunek","04   Jak ocenic przedmiot")
    h("Pancerz podstawowy")
    p("Cloth      {Mage}   •   {Priest}   •   {Warlock}\nLeather   {Rogue}   •   {Druid}\nMail        {Hunter}   •   {Shaman}\nPlate       {Warrior}   •   {Paladin}")
    p("Na pancerz swojej klasy wybierasz {Need} lub {Greed}. Na lzejszy pancerz mozesz wybrac {Greed} lub uzyc waznego {SoftRes}, ale nie {Need}. W obrebie tej samej puli i zastosowania lzejszy pancerz rozpatrujemy po klasach podstawowych. Klasa nie moze zglosic sie po ciezszy typ, ktorego nie uzywa. Peleryna, pierscien, naszyjnik i trinket nie maja pierwszenstwa Cloth.")
    h("Bron i przedmioty trzymane w drugiej rece")
    p("Luk, kusza i bron palna – pierwszenstwo maja {Hunter} Beast Mastery i Marksmanship. {Hunter} Survival, {Warrior} i {Rogue} maja zastosowanie poboczne. Przy tym samym wyborze moga otrzymac bron dopiero wtedy, gdy zabraknie uprawnionych BM i MM.")
    p("Bulawa 2H z wysokim DPS i Strength. {Druid} Feral Cat, {Warrior} Arms i {Paladin} Retribution wybieraja {Need}. Wszyscy maja glowne zastosowanie. Decyduje ranga, a przy rownej randze rozstrzyga roll.")
    p("Polearm z Agility – {Druid} Feral i {Hunter} Survival maja rownorzedne pierwszenstwo. {Hunter} BM i MM korzystajacy z bonusow jest w grupie pobocznej.")
    p("Off-hand oznacza druga reke. Off Spec oznacza druga specjalizacje. {Hunter} Survival z dual wield moze zglosic {Need} do drugiej broni 1H. Bron do zestawu drugiej specjalizacji zglasza przez {Greed}.")
    p("Kostur, rozdzka, bulawa i przedmiot do drugiej reki dla castera – ocen efekty zaklec. Tarcze moga nosic {Warrior}, {Paladin} i {Shaman}. Blok jest istotny dla tanka z tarcza, a premia do leczenia dla healera.")
    h("Statystyki i efekty specjalne")
    p("{Heal}   Gdy bonus do leczenia wyraznie przewyzsza premie do obrazen zaklec, pierwszenstwo maja healerzy. Przy uniwersalnym bonusie dopuszczamy rownorzedne zastosowanie przez casterow i healerow.")
    p("{Tank}   Defense, redukcja obrazen i uniki wspieraja przezywalnosc. Sama Stamina nie wystarcza do przyznania pierwszenstwa. Sprawdz, czy postac korzysta z konkretnego efektu, np. bloku.")
    p("{DPS}   Premia do jednej szkoly magii daje pierwszenstwo specjalizacjom tej szkoly. Przy uniwersalnym Spell Damage casterzy sa rownorzedni. Ranged Attack Power daje pierwszenstwo BM i MM, a premie do atakow wrecz trafiaja w pierwszej kolejnosci do graczy melee.")
    p("Trinkety i bizuteria – sprawdz, co wywoluje efekt. Trafienie wrecz, strzal, czar, leczenie i otrzymanie obrazen to rozne warunki. Sprawdz dzialanie w formie druida. Przy tokenach, reliktach i zestawach zweryfikuj liste klas oraz wynik wymiany.")

    section("Przyklady i ML","05   Przykladowe decyzje i obsluga Master Loot")
    h("Ten sam przedmiot, inny wybor")
    p("Luk. Obaj gracze klikaja {Need}. {Hunter} MM z ranga {Bezimienny} ma pierwszenstwo przed {Hunter} SV z ranga {Zdobywca}. Jesli SV ma wazny {SoftRes}, a MM wybiera {Need}, wygrywa SV. Przy dwoch zwyklych rezerwacjach pierwszenstwo ma MM, chyba ze SV jest prowadzacym tej grupy.")
    p("Leather z Agility. {Hunter} ma wazny {SoftRes}, a {Rogue} wybiera {Need}. Wygrywa {Hunter}, poniewaz jego zgloszenie nalezy do wyzszej puli.")
    p("Ten sam Leather bez rezerwacji. {Hunter} moze wybrac {Greed}, a {Rogue} wybiera {Need}. {Rogue} z ranga {Bezimienny} wygrywa przed {Hunter} z ranga {Towarzysz}, poniewaz Leather to jego podstawowy pancerz. Tak samo rozstrzygamy dwie wazne rezerwacje przy rownym zastosowaniu.")
    p("Pierscien z premia do leczenia. Przy dwoch zgloszeniach {Need} pierwszenstwo ma {Priest} Holy przed {Mage} korzystajacym wylacznie z malej premii do obrazen.")
    p("Pierscien z Agility. Dwa rownorzedne zgloszenia {SoftRes}, takie samo zastosowanie, rangi {Straznik} i {Czeladnik}. Obaj gracze rzucaja. Numer rezerwacji i czas jej zapisania nie wplywaja na wynik.")
    p("Bron jednoreczna. {Warrior} Fury potrzebuje jej do drugiej reki i klika {Need}. {Paladin} Holy chce ja do drugiego zestawu i klika {Greed}. Wygrywa {Warrior} niezaleznie od rangi.")
    h("Instrukcja prowadzacego")
    p("1. Ustal role i specjalizacje przed rajdem. W tej wersji lider uruchamiajacy sesje musi tez byc Master Looterem. W trybie AUTO otworz lup po walce i wybierz raid z menu. W trybie RECZNY kliknij przycisk skanowania. Tryb zmienisz w zakladce „Przypisz swoj lup”. Alternatywnie skorzystaj z panelu. W „Przypisz swoj lup” wybierz wlasciwy rajd z zablokowanymi rezerwacjami i kliknij „Podzial lupow”. Pozostaw okno lupu otwarte.")
    p("2. Przed pierwszym rzutem lub przydzialem ustaw najwyzszy aktywny poziom w tej sesji. Klikaj przycisk „Max” od Towarzysza przez Zdobywce do Pogromcy. Sprawdz nazwe RL. Jezeli widzisz „Bez premii RL”, sprawdz oznaczenie prowadzacego w grupie i ponownie otworz rozdanie. Uzupelnij wlasne odpowiedzi przez „Moje wybory”, sprawdz licznik i zamknij wybory.")
    p("3. Przy legendzie porownaj frekwencje. Dla kazdego zwyklego przedmiotu wybierz „Cel”. Profile obejmuja Ogolne, Leczenie, Tank, Fizyczne, Magia i Szkola / efekt. Zmiana profilu usuwa reczne dopasowania tej pozycji. Przy efektach specjalnych przeczytaj opis przedmiotu.")
    p("4. Klikaj nazwe klasy {Hunter}, aby wybrac BM (Beast Mastery), MM (Marksmanship) lub SV (Survival). Dla klasy {Druid} z rola {DPS} wybierz Feral lub Balance. Przy nieznanej randze kliknij jej nazwe. Sprawdz wszystkie strony listy. Ustal poziomy przed pierwszym rzutem lub przydzialem.")
    p("5. Kliknij pole dopasowania gracza. Glowne oznacza pelne zastosowanie, Poboczne oznacza czesciowa korzysc, Wykluczony usuwa zgloszenie z rywalizacji. Przy {Greed} sprawdz zgloszona druga specjalizacje. Znak zapytania wymaga decyzji ML.")
    p("6. Kliknij „Zatwierdz priorytety”. Jesli sa rownorzedni kandydaci, rozpocznij roll. Sprawdz odbiorce, przydziel przedmiot i potwierdz odbior dopiero po sprawdzeniu komunikatu gry. Komenda /inno loot test pozwala przecwiczyc te kroki bez rozdawania prawdziwego lupu.")
    p("Addon korzysta z danych o przedmiocie, klasie, roli i decyzjach prowadzacego. Nie ocenia samodzielnie talentow, wielkosci ulepszenia ani dzialania kazdego efektu. Watpliwosci zglos przed zamknieciem wyborow.")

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
ns.UI.registerTab({id="lootRules",label="Rozdawanie lupu",short="Lupy",group="rules",order=2,
    icon="Interface\\AddOns\\Innominate\\Assets\\RankMedalGold.tga",build=build,refresh=function() end})
