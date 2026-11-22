INNOMINATE — RANKINGI ZAKONU v1.5.4 (wersja testowa)

INSTALACJA
1. Zamknij WoW Forever.
2. Zachowaj kopie folderu Innominate i folderu WTF.
3. Usun lub przenies stary folder AddOns\Innominate.
4. Rozpakuj jedyny folder Innominate z ZIP do _forever_\Interface\AddOns.
5. Uruchom gre i wpisz /innominate, otworz Rankingi Zakonu.
6. Wszyscy raportujacy gracze musza uzywac kompatybilnego INNOMINATE v1.5.4.

FUNKCJE
- Trzy rankingi: PvP HK, Rzemioslo, GearScore.
- Osobne medale zloto/srebro/braz, tabela wynikow i podium TOP 3.
- Remisy wspoldziela miejsce. Miejsca w tabeli nadawane metodą 1,1,3.
- PvP: HK lacznie lub przyrost od pierwszego zarejestrowanego odczytu.
- Craft: jeden wynik dla maina i jego zweryfikowanych altow w gildii.
  W OBU trybach punktowane sa WYLACZNIE glowne profesje wytworcze:
  Alchemia, Kowalstwo, Zaklinanie, Inzynieria, Kaletnictwo, Krawiectwo.
  Wykluczone: Zielarstwo, Gornictwo, Skorowanie oraz poboczne
  Gotowanie, Pierwsza pomoc i Wedkarstwo. Sa widoczne w podgladzie,
  ale nie powiekszaja wyniku w zadnym rankingu.
  Z kazdej punktowanej profesji bierze sie najwyzszy skill z maina
  i powiazanych altow (nigdy nie liczymy duplikatow).
  Konkurs: 2 najlepsze punktowane profesje; gdy obie osiagnely 300,
  doliczana jest kolejna najwyzsza CRAFTOWA profesja z maina/alta.
  Jesli kolejna tez ma 300, doliczana jest nastepna, itd.
  Wersja 'suma' liczy wszystkie unikalne profesje WYTWORCZE grupy
  main+alty (6 dopuszczonych rodzajow).
- GearScore: samodzielny kalkulator INNOMINATE GS; wyniki nie sa identyczne z GearScore Forever.
- Ostatni zapis gracza jest przechowywany w SavedVariables, rowniez gdy jest offline.
- Wyniki wysylane do gildii maksymalnie raz na 70 s po zmianach;
  co ok. 30 min odswiezane sa niezmienione dane.
- /innominate rankingi — otwiera Ranking.
- /innominate rankingi sync — prosi o odswiezenie (maks. raz na 10 min).
- /innominate rankingi on / off — wlacza lub wylacza udostepnianie.

WAZNE OGRANICZENIA
- Honorable Kills w grze nie musza aktualizowac sie natychmiast. Wersja
  konkursowa NIE odtwarza statystyk od dnia rozpoczecia konkursu, lecz dopiero
  od pierwszego poprawnego pomiaru w tej wersji addonu.
- Kazda postac musi zalogowac sie z INNOMINATE, by udostepnic swoje wyniki.
- Nie ma sposobu na zdalny odczyt prawdziwego GS/profesji kazdego czlonka bez
  wspolpracy jego klienta lub jego zgody na inspekcje. Dane sa raportowane
  przez graczy i nie powinny automatycznie przesadzac o nagrodach.
- PvP i GS sa per postac, natomiast Crafting jest per zweryfikowana
  grupa main+alty. Lacznie sa liczone tylko postacie w tej samej gildii,
  ktore maja poprawne, obustronne powiazanie (Moje postacie).
- Same podobne nicki nie lacza postaci. Jesli link jeszcze nie zostal
  potwierdzony, alt pojawi sie tymczasowo jako osobny gracz.
- Kazdy alt powinien przynajmniej raz zalogowac sie z addonem i opublikowac
  swoje profesje; opuszczenie gildii lub usuniecie powiazania wylacza
  jego wynik z sumy. Powiazanie dwoch kont wymaga osobnej procedury. Dostepnosc danych moze zalezec
  od tego, czy API WoW Forever udostepnia w danej chwili skille i HK.
- Nie rozpowszechniaj prywatnej paczki z cudzymi addonami bez zgody autorow.

PRZYKLADOWY TEST
A: /innominate rankingi (otworz); /innominate rankingi sync
B: Zainstaluj te sama wersje, otworz panel, zmien profesje lub wejdz w PvP;
A: Odswiez liste, sprawdz punktacje obu graczy i medale TOP 3.
Na prawdziwym serwerze sprawdz, czy komunikacja gildyjna dziala.

WERSJA 1.5.4 — POPRAWKA ALTOW I NAZW PROFESJI
- Zakladki profesji pokazuja nazwy angielskie (np. Leatherworking, Skinning).
- Wlasne postacie na tym samym koncie, rozpoznane po GUID, trafiaja
  do jednego rankingu craftu od razu, nawet gdy link gildyjny czeka
  na ponowne zalogowanie maina.
- U innych graczy obustronne potwierdzenie linkow nadal jest wymagane
  ze wzgledow bezpieczenstwa. Zaloguj maina, potem alta, aby linki
  rozpropagowaly sie w gildii.
- Ta sama profesja na mainie i alcie liczona jest raz: najwyzszy skill.
- Zbieractwo oraz umiejetnosci poboczne nadal daja zero punktow.
