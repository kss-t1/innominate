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
    for _,r in ipairs({"Pogromca","Arcyrzemieślnik","Czempion","Zdobywca","Strażnik","Czeladnik","Towarzysz","Bezimienny","Rada","Opiekun"}) do
        tags[r]=ns.Distribution.rankText(r)
    end
    for name,hex in pairs({Tank="559fff",Heal="44dd66",DPS="ff5252",SoftRes="ffd476",Need="77ec94",Greed="84baff",Pass="adb1b9"}) do
        tags[name]="|cff"..hex..name.."|r"
    end
    local function paint(t) return (t:gsub("{([^}]+)}",tags)) end
    local title=S.heading(pane,"Rozdawanie łupu",18)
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

    section("Zasady i wybory","|cffff5050ZAPIS NA RAJD OZNACZA AKCEPTACJĘ ZASAD PODZIAŁU ŁUPU|r")
    p("|cffff6565Zapisując się na rajd, oświadczasz, że zapoznałeś się z zasadami podziału łupu i w pełni je akceptujesz.|r")
    h("{Opiekun} i {Rada}")
    p("{Opiekun} nigdy nie ma pierwszeństwa z racji swojej funkcji. Obowiązują go te same zasady co pozostałych graczy z najwyższą aktywną rangą. Członkowie Rady również nie mają dodatkowego przywileju za samą funkcję.")
    h("Dwie rezerwacje prowadzącego rajd")
    p("Wyłącznie osoba prowadząca tę grupę rajdową ma najwyższe pierwszeństwo do dwóch różnych przedmiotów, które zarezerwowała przed rajdem. To nagroda za prowadzenie. Może to być członek Rady, {Opiekun} lub inny wyznaczony gracz. W „Grupach rajdowych” oznaczcie tę osobę jako RL przed rozpoczęciem rozdania.")
    p("Przykład. Rajd prowadzi jeden z czterech członków Rady. W grupie jest też {Opiekun}. Tylko prowadzący ma pierwszeństwo w {SoftRes}. Pozostałe trzy osoby z Rady i Opiekun podlegają zwykłym zasadom. Prowadzący nie dostaje dodatkowych rezerwacji ani pierwszeństwa w {Need} lub {Greed}.")
    h("|cffff922dPrzedmioty legendarne   •   wyłącznie aktywność z 90 dni|r")
    p("Nikt, również prowadzący, nie może zarezerwować ani samodzielnie przypisać sobie przedmiotu legendarnego. Aby zgłosić się po legendę, wybierz {Need}. Jeżeli jej nie potrzebujesz, wybierz {Pass}. O pierwszeństwie decyduje najwyższa frekwencja w zatwierdzonych rajdach z ostatnich 90 dni. Ranga, funkcja i SoftRes nie wpływają na wynik.")
    p("Frekwencję sprawdzisz w „Obecności na rajdach”. Do aktywności liczą się również zatwierdzone spóźnienia, wcześniejsze wyjścia i rezerwa. Przy identycznej frekwencji rzucają tylko osoby z najlepszym wynikiem. Brak danych u chętnego wstrzymuje rekomendację. Jeżeli zwycięzcą jest Master Looter, zachowajcie wynik. Przekazanie legendy musi wykonać inny Master Looter.")
    h("01   Jak zgłosić się po zwykły przedmiot")
    p("{SoftRes}   >   {Need}   >   {Greed}   >   {Pass}")
    p("Wybierz jedną opcję przy każdym przedmiocie i kliknij „Zatwierdź wybory”. Jeśli zmienisz zdanie, zatwierdź ponownie przed zamknięciem głosowania. „Pass na wszystko” zaznacza rezygnację przy wszystkich pozycjach. Potem możesz zmienić pojedyncze wybory.")
    h("{SoftRes}   •   najwyższy priorytet, do dwóch przedmiotów")
    p("Przed rajdem otwórz „Przypisz swój łup”, wybierz wydarzenie i sprawdź grupę. Wstaw przedmiot z katalogu, wklej link lub wpisz ID i kliknij „Zapisz rezerwacje”. SoftRes 1 i SoftRes 2 mają tę samą wartość. Możesz zarezerwować jeden lub dwa różne przedmioty. Ten sam przedmiot nie daje dwóch szans.")
    p("Rezerwacje dotyczą aktywnego składu wybranego rajdu. Rezerwa nie ma aktywnego zgłoszenia. Zmiany kończą się wraz ze startem rajdu lub wcześniejszą blokadą ze strony Opiekuna lub Rady. Przed startem sprawdź, czy widzisz swój wpis przy właściwym przedmiocie.")
    p("Gdy przedmiot wypadnie, kliknij {SoftRes}. Sam wpis na liście nie zastępuje odpowiedzi. Ważny {SoftRes} wygrywa z każdym {Need} i {Greed}, także przy niższej randze lub lżejszym pancerzu. Nadal musisz móc używać przedmiotu. Po uwzględnieniu pierwszeństwa prowadzącego przy kilku rezerwacjach rozstrzygamy dopasowanie, pancerz, rangę i ewentualny roll.")
    h("{Need}   •   bardzo potrzebuję na Main Spec")
    p("Wybierz, gdy przedmiot ma duże znaczenie dla Twojego podstawowego zestawu na rolę ustaloną z RL. Przykład – tankujesz z tarczą i potrzebujesz jej do przeżycia walki. Jeśli ktoś skorzysta z ważnej rezerwacji, jego zgłoszenie rozpatrujemy pierwsze.")
    h("{Greed}   •   zwykły upgrade lub Off Spec")
    p("Wybierz przy mniejszym ulepszeniu, zestawie na drugą specjalizację lub alternatywnym zestawie. Oba powody trafiają do wspólnej puli. Przykład – leczysz rajd, a kompletujesz broń do gry jako {DPS}. Powiedz ML, na jaką specjalizację jej potrzebujesz.")
    h("{Pass}   •   nie potrzebuję")
    p("Rezygnujesz z tego przedmiotu, również jeśli masz rezerwację. Nie bierzesz udziału w rzucie. Brak odpowiedzi także nie jest zgłoszeniem. Jeżeli nikt się nie zgłosi, Master Looter może pominąć przedmiot.")

    section("Rangi i roll","02   Co decyduje przy takim samym wyborze")
    p("Najpierw wybieramy najwyższą pulę z uprawnionymi graczami. Dopiero wewnątrz niej porównujemy kolejne kryteria. Jeżeli jeden gracz uzyskuje przewagę, dalsze kryteria nie zmieniają wyniku.")
    h("1   Przeznaczenie i pancerz")
    p("Główne zastosowanie wygrywa z pobocznym. Przykładowo łuk służący do zadawania obrażeń ma pierwszeństwo przed łukiem noszonym jedynie dla statystyk. Przy takim samym zastosowaniu pierwszeństwo ma podstawowy typ pancerza klasy. Gwiazdka w panelu ML oznacza lżejszy pancerz.")
    h("2   Ranga gildyjna")
    p("I       {Pogromca}   =   {Arcyrzemieślnik}   =   {Czempion}\nNajwyższy poziom wchodzi w życie w całym Zakonie po zdobyciu pierwszej rangi Pogromcy. Do tego czasu ta trójka ma taki sam priorytet jak najwyższy aktywny poziom.")
    p("II      {Zdobywca}   =   {Strażnik}   =   {Czeladnik}\nTen poziom wchodzi w życie wraz z pierwszym Zdobywcą w Zakonie. Wcześniej ta trójka ma taki sam priorytet jak Towarzysz.")
    p("III     {Towarzysz}\nWyprzedza poziom IV przy takim samym wyborze, przeznaczeniu i pancerzu.")
    p("IV     {Bezimienny}\nMoże wygrać z wyższą rangą dzięki ważnej rezerwacji, wyższej kategorii wyboru lub lepszemu dopasowaniu.")
    p("Ścieżki PvE, PvP i rzemiosła w obrębie poziomu są równorzędne. Rangi sprawdzisz w „Grupach rajdowych”. {Opiekun} i {Rada} są traktowani na równi z najwyższym aktywnym poziomem. Nieznaną rangę ML przypisuje ręcznie.")
    h("3   Rzut 1–100 i remis")
    p("Jedyny uprawniony zwycięzca otrzymuje rekomendację bez rzutu. Przy równym priorytecie ML klika „Rozpocznij roll”. Poczekaj na okno, a potem kliknij „Rzuć 1–100” albo wpisz /roll 1-100. Liczy się pierwszy prawidłowy wynik w aktywnej rundzie.")
    p("Przy wynikach 91, 91 i 87 ponownie rzucają tylko dwie osoby z 91. W nowej rundzie liczą się ich nowe wyniki. Ostateczny przydział zatwierdza Master Looter.")

    section("Klasy i spec.","03   Klasy i specjalizacje na poziomie rajdowym")
    p("Przy każdej specjalizacji znajdziesz przedmioty z pierwszeństwem w tej samej puli. Kolor klasy ułatwia odnalezienie postaci, a kolor roli odróżnia zestawy. {Tank} – obrona. {Heal} – leczenie. {DPS} – obrażenia. 1H oznacza broń jednoręczną, 2H dwuręczną, a dual wield dwie bronie 1H.")
    h("{Warrior}   •   Plate")
    p("{Tank}   Protection – tarcza z blokiem, broń 1H do tankowania, Plate z Defense, unikami i redukcją obrażeń.\n{DPS}   Arms – miecze, topory i buławy 2H oraz polearmy do zadawania obrażeń. Pierwszeństwo do Plate z siłą i premiami do ataków wręcz.\n{DPS}   Fury – obie bronie 1H do dual wield albo broń 2H przy zadeklarowanym zestawie 2H. Łuk, kusza i broń palna są poboczne dla wszystkich trzech specjalizacji.")
    h("{Paladin}   •   Plate")
    p("{Tank}   Protection – tarcza z blokiem, miecz, topór lub buława 1H do tankowania oraz defensywne Plate.\n{Heal}   Holy – buława lub miecz 1H i tarcza z premią do leczenia. Pierwszeństwo do Plate dla healera.\n{DPS}   Retribution – miecze, topory, buławy 2H i polearmy z siłą lub premiami do obrażeń wręcz. Bez pierwszeństwa do tarcz tanka i healera.")
    h("{Hunter}   •   Mail")
    p("{DPS}   Beast Mastery (BM) – pierwszeństwo do łuków, kusz i broni palnej. Mail z Agility, Ranged Attack Power i premiami dla zwierzęcia. Broń wręcz dla statystyk jest poboczna.\n{DPS}   Marksmanship (MM) – takie samo pierwszeństwo do łuków, kusz i broni palnej jak BM. Mail z Agility, premiami do strzałów i Ranged Attack Power. Broń wręcz jest poboczna.\n{DPS}   Survival (SV) – pierwszeństwo do broni 2H lub dual wield. Do zestawu 2H pasują polearmy, kostury, miecze i topory. Do dual wield pasują dwa miecze 1H, topory 1H, sztylety lub broń pięściowa. Obie ręce należą do Main Spec. Łuki, kusze i broń palna są poboczne. SV nie ma do nich pierwszeństwa.")
    h("{Shaman}   •   Mail")
    p("{DPS}   Enhancement – topory, buławy, kostury lub broń pięściowa do walki wręcz. Mail z premiami fizycznymi i efektami trafień wręcz.\n{DPS}   Elemental – kostur albo broń 1H i tarcza z premią do obrażeń zaklęć, zwłaszcza Nature. Mail dla castera.\n{Heal}   Restoration – kostur albo broń 1H i tarcza z premią do leczenia. Mail z Healing i regeneracją many. Tarcza z blokiem ma pierwszeństwo u tanka.")
    h("{Rogue}   •   Leather")
    p("{DPS}   Assassination – sztylety do obu rąk, Leather z Agility oraz premie do trucizn i ataków wręcz.\n{DPS}   Combat – dwie bronie 1H do obrażeń fizycznych, w tym miecze, topory, buławy i broń pięściowa. Broń do drugiej ręki ma pełny priorytet Main Spec.\n{DPS}   Subtlety – sztylety do ataków wymagających sztyletu, druga broń 1H oraz Leather z Agility. Łuki, kusze i broń palna są poboczne dla wszystkich specjalizacji.")
    h("{Druid}   •   Leather")
    p("{Tank}   Feral Bear – defensywne Leather, biżuteria tanka i broń z DPS oraz premiami do przeżywalności. Kostury, polearmy i buławy 2H z siłą (STR) również należą do Main Spec. Bez tarcz i premii do bloku.\n{DPS}   Feral Cat – polearmy, kostury i buławy 2H z wysokim DPS oraz Strength (STR) lub Agility (AGI) to broń główna na Main Spec. Brak AGI nie obniża priorytetu broni z STR. Pancerz podstawowy to Leather z Agility. Do polearmu z AGI masz taki sam priorytet jak {Hunter} Survival.\n{DPS}   Balance – kostur, sztylet lub buława 1H z przedmiotem do drugiej ręki. Leather i biżuteria z premiami do zaklęć, Arcane lub Nature.\n{Heal}   Restoration – kostur albo broń 1H z przedmiotem do drugiej ręki, Leather i biżuteria z przewagą Healing oraz regeneracją many.")
    h("{Priest}   •   Cloth")
    p("{Heal}   Discipline – kostur albo buława 1H z przedmiotem do drugiej ręki, Cloth i trinkety na leczenie, osłony oraz regenerację many.\n{Heal}   Holy – kostur lub broń 1H z przedmiotem do drugiej ręki, Cloth i biżuteria z Healing. Przy uniwersalnych premiach do leczenia Holy i Discipline są równorzędne.\n{DPS}   Shadow – broń, różdżki, Cloth i trinkety z Shadow Damage, Spell Damage i efektami wzmacniającymi obrażenia okresowe.")
    h("{Mage}   •   Cloth")
    p("{DPS}   Arcane – broń czarującego, Cloth i biżuteria z Arcane Damage. Premię do Arcane może również wykorzystać {Druid} Balance.\n{DPS}   Fire – przedmioty z Fire Damage oraz efekty wzmacniające czary ognia. Równy priorytet z innymi specjalizacjami opartymi na ogniu.\n{DPS}   Frost – przedmioty z Frost Damage i efektami czarów mrozu. Wszystkie trzy specjalizacje mają równy dostęp do kosturów, mieczy 1H, sztyletów, różdżek i przedmiotów do drugiej ręki z uniwersalnym Spell Damage.")
    h("{Warlock}   •   Cloth")
    p("{DPS}   Affliction – Shadow Damage oraz trinkety wzmacniające obrażenia okresowe.\n{DPS}   Demonology – wyposażenie z premiami do demona i obrażeń zaklęć.\n{DPS}   Destruction – Fire Damage w zestawie ognia lub Shadow Damage w zestawie cienia. Wszystkie trzy specjalizacje mają pierwszeństwo do Cloth i równy dostęp do kosturów, mieczy 1H, sztyletów, różdżek i przedmiotów do drugiej ręki dla casterów.")

    section("Ekwipunek","04   Jak ocenić przedmiot")
    h("Pancerz podstawowy")
    p("Cloth      {Mage}   •   {Priest}   •   {Warlock}\nLeather   {Rogue}   •   {Druid}\nMail        {Hunter}   •   {Shaman}\nPlate       {Warrior}   •   {Paladin}")
    p("W obrębie tej samej puli i zastosowania lżejszy pancerz rozpatrujemy po klasach podstawowych. Klasa nie może zgłosić się po cięższy typ, którego nie używa. Peleryna, pierścień, naszyjnik i trinket nie mają pierwszeństwa Cloth.")
    h("Broń i przedmioty trzymane w drugiej ręce")
    p("Łuk, kusza i broń palna – pierwszeństwo mają {Hunter} Beast Mastery i Marksmanship. {Hunter} Survival, {Warrior} i {Rogue} mają zastosowanie poboczne. Przy tym samym wyborze mogą otrzymać broń dopiero wtedy, gdy zabraknie uprawnionych BM i MM.")
    p("Buława 2H z wysokim DPS i Strength. {Druid} Feral Cat, {Warrior} Arms i {Paladin} Retribution wybierają {Need}. Wszyscy mają główne zastosowanie. Decyduje ranga, a przy równej randze rozstrzyga roll.")
    p("Polearm z Agility – {Druid} Feral i {Hunter} Survival mają równorzędne pierwszeństwo. {Hunter} BM i MM korzystający z bonusów jest w grupie pobocznej.")
    p("Off-hand oznacza drugą rękę. Off Spec oznacza drugą specjalizację. {Hunter} Survival z dual wield może zgłosić {Need} do drugiej broni 1H. Broń do zestawu drugiej specjalizacji zgłasza przez {Greed}.")
    p("Kostur, różdżka, buława i przedmiot do drugiej ręki dla castera – oceń efekty zaklęć. Tarcze mogą nosić {Warrior}, {Paladin} i {Shaman}. Blok jest istotny dla tanka z tarczą, a premia do leczenia dla healera.")
    h("Statystyki i efekty specjalne")
    p("{Heal}   Gdy bonus do leczenia wyraźnie przewyższa premię do obrażeń zaklęć, pierwszeństwo mają healerzy. Przy uniwersalnym bonusie dopuszczamy równorzędne zastosowanie przez casterów i healerów.")
    p("{Tank}   Defense, redukcja obrażeń i uniki wspierają przeżywalność. Sama Stamina nie wystarcza do przyznania pierwszeństwa. Sprawdź, czy postać korzysta z konkretnego efektu, np. bloku.")
    p("{DPS}   Premia do jednej szkoły magii daje pierwszeństwo specjalizacjom tej szkoły. Przy uniwersalnym Spell Damage casterzy są równorzędni. Ranged Attack Power daje pierwszeństwo BM i MM, a premie do ataków wręcz trafiają w pierwszej kolejności do graczy melee.")
    p("Trinkety i biżuteria – sprawdź, co wywołuje efekt. Trafienie wręcz, strzał, czar, leczenie i otrzymanie obrażeń to różne warunki. Sprawdź działanie w formie druida. Przy tokenach, reliktach i zestawach zweryfikuj listę klas oraz wynik wymiany.")

    section("Przykłady i ML","05   Przykładowe decyzje i obsługa Master Loot")
    h("Ten sam przedmiot, inny wybór")
    p("Łuk. Obaj gracze klikają {Need}. {Hunter} MM z rangą {Bezimienny} ma pierwszeństwo przed {Hunter} SV z rangą {Zdobywca}. Jeśli SV ma ważny {SoftRes}, a MM wybiera {Need}, wygrywa SV. Przy dwóch zwykłych rezerwacjach pierwszeństwo ma MM, chyba że SV jest prowadzącym tej grupy.")
    p("Leather z Agility. {Hunter} ma ważny {SoftRes}, a {Rogue} wybiera {Need}. Wygrywa {Hunter}, ponieważ jego zgłoszenie należy do wyższej puli.")
    p("Ten sam Leather. Oboje klikają {Need}. {Rogue} z rangą {Bezimienny} wygrywa przed {Hunter} z rangą {Towarzysz}, ponieważ Leather to jego podstawowy pancerz. Tak samo rozstrzygamy dwie ważne rezerwacje przy równym zastosowaniu.")
    p("Pierścień z premią do leczenia. Przy dwóch zgłoszeniach {Need} pierwszeństwo ma {Priest} Holy przed {Mage} korzystającym wyłącznie z małej premii do obrażeń.")
    p("Pierścień z Agility. Dwa równorzędne zgłoszenia {SoftRes}, takie samo zastosowanie, rangi {Strażnik} i {Czeladnik}. Obaj gracze rzucają. Numer rezerwacji i czas jej zapisania nie wpływają na wynik.")
    p("Broń jednoręczna. {Warrior} Fury potrzebuje jej do drugiej ręki i klika {Need}. {Paladin} Holy chce ją do drugiego zestawu i klika {Greed}. Wygrywa {Warrior} niezależnie od rangi.")
    h("Instrukcja prowadzącego")
    p("1. Ustal role i specjalizacje przed rajdem. W tej wersji lider uruchamiający sesję musi też być Master Looterem. Otwórz łup po walce. W „Przypisz swój łup” wybierz właściwy rajd z zablokowanymi rezerwacjami i kliknij „Podział łupów”. Pozostaw okno łupu otwarte.")
    p("2. Przed pierwszym rzutem lub przydziałem ustaw najwyższy aktywny poziom w tej sesji. Klikaj przycisk „Max” od Towarzysza przez Zdobywcę do Pogromcy. Sprawdź nazwę RL. Jeżeli widzisz „Bez premii RL”, sprawdź oznaczenie prowadzącego w grupie i ponownie otwórz rozdanie. Uzupełnij własne odpowiedzi przez „Moje wybory”, sprawdź licznik i zamknij wybory.")
    p("3. Przy legendzie porównaj frekwencję. Dla każdego zwykłego przedmiotu wybierz „Cel”. Profile obejmują Ogólne, Leczenie, Tank, Fizyczne, Magia i Szkoła / efekt. Zmiana profilu usuwa ręczne dopasowania tej pozycji. Przy efektach specjalnych przeczytaj opis przedmiotu.")
    p("4. Klikaj nazwę klasy {Hunter}, aby wybrać BM (Beast Mastery), MM (Marksmanship) lub SV (Survival). Dla klasy {Druid} z rolą {DPS} wybierz Feral lub Balance. Przy nieznanej randze kliknij jej nazwę. Sprawdź wszystkie strony listy. Ustal poziomy przed pierwszym rzutem lub przydziałem.")
    p("5. Kliknij pole dopasowania gracza. Główne oznacza pełne zastosowanie, Poboczne oznacza częściową korzyść, Wykluczony usuwa zgłoszenie z rywalizacji. Przy {Greed} sprawdź zgłoszoną drugą specjalizację. Znak zapytania wymaga decyzji ML.")
    p("6. Kliknij „Zatwierdź priorytety”. Jeśli są równorzędni kandydaci, rozpocznij roll. Sprawdź odbiorcę, przydziel przedmiot i potwierdź odbiór dopiero po sprawdzeniu komunikatu gry. Funkcja „Test solo” pozwala przećwiczyć te kroki bez rozdawania prawdziwego łupu.")
    p("Addon korzysta z danych o przedmiocie, klasie, roli i decyzjach prowadzącego. Nie ocenia samodzielnie talentów, wielkości ulepszenia ani działania każdego efektu. Wątpliwości zgłoś przed zamknięciem wyborów.")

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
ns.UI.registerTab({id="lootRules",label="Rozdawanie łupu",short="Łupy",group="rules",order=2,
    icon="Interface\\AddOns\\Innominate\\Assets\\RankMedalGold.tga",build=build,refresh=function() end})
