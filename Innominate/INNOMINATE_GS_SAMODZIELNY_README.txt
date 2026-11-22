INNOMINATE 1.5.3 - SAMODZIELNY GEARSCORE (test)

INSTALACJA:
1. Zamknij gre. Wykonaj kopie AddOns/Innominate i folderu WTF.
2. Usun poprzedni folder AddOns/Innominate i rozpakuj nowy ZIP do Interface/AddOns.
3. Folder Gearscore_Forever NIE JEST POTRZEBNY. Mozesz go wylaczyc/usunac,
   ale zachowaj kopie, jesli korzystales z jego odrebnych funkcji.
4. Uruchom gre, wpisz /innominate gs.
5. Otworz Liste czlonkow lub Rankingi Zakonu -> GearScore.

KOMENDY:
/innominate gs           - skan wlasnego wyposazenia
/innominate gs sync      - popros gildie o odswiezenie wynikow
/innominate gs on/off    - wlacz lub wylacz publikowanie wlasnego GS
/innominate gs inspect   - sproboj sprawdzic zaznaczonego bliskiego gracza

WAZNE:
- WLASNY WSKAZNIK: INNOMINATE GS to wlasna formula bazujaca na ilvl,
  jakosci i wagach slotow. Nie bedzie liczbowo identyczna z GearScore Forever.
- Stare wyniki v1 GearScore Forever sa odrzucane, bo nie sa porownywalne.
- Skan wyposazenia wymaga wczytania danych przedmiotow z serwera;
  przy brakujacym cache sprobuj ponownie po kilku sekundach.
- Wyniki innych graczy pochodza z raportow ich addonow, zatem nie sa dowodem
  autentycznosci. Nie wymagaj automatycznie GS do przyjecia na rajd.
- Inspekcja dziala jedynie po otwarciu zgody na inspekcje pobliskiego celu;
  klient Forever moze ograniczyc dane chronione i nie zapewnia sukcesu.
- Do synchronizacji wszyscy powinni miec v1.5.3 lub nowszy zgodny protokol.
- Nie wymaga innych addonow. Samodzielny folder: Innominate.
- To wersja testowa. Wyniki i komunikacja wymagaja testow w grze.

SKROT METODY:
INNO GS = round(1.35 * suma(ilvl * waga slotu * waga jakosci)).
Sredni ilvl = round(suma(ilvl * waga slotu) / suma(wag zajetych slotow)).
Wagi zdefiniowane sa w GearScore.lua; 2H zajmuje laczna wage main+offhand.
Puste sloty nie podnosza GS. Nie ma drugiego kalkulatora w paczce.
