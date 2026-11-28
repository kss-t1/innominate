# INNOMINATE - historia zmian

Szczegolowe notatki do kazdego wydania: pliki `CHANGELOG_v*.txt` i `POPRAWKI_*.txt`.
Brak notatek poprzedniego autora dla 1.10.9-1.10.11 i 1.11.0.

## Niewydane

- Usunieto pozostalosci edycji LITE: komunikat "usunieto z edycji LITE" przy
  `/inno invite` i `/inno export`, naglowek pomocy "RAIDS".
- `/inno export` otwiera eksport grup rajdowych na strone (jak przycisk w Planerze rajdow).
- `/inno invite` otwiera Zapisy na rajdy; zaproszenia wysyla sie przyciskami
  w Zapisach na rajdy i Grupach rajdowych.
- `/inno bank`, `exportall`, `import`, `transfer`: "modul nie jest dostepny w tej wersji".
- Pomoc `/inno` zawiera `builder` i `export`.
- Etykiety "Zapros do druzyny" i "Wczytanie profesji" wracaja do tlumaczen
  (`Invite to group`, `Refresh my professions`).
  Podpowiedzi w Profesjach odwoluja sie teraz do przycisku "Wczytanie profesji".
- Usunieto jezyk hiszpanski (`Locales/es/`), pozostalosc po oryginalnym addonie.
  Domyslnym jezykiem jest polski. Mechanizm tlumaczen zostaje: nowy jezyk to nowa
  tabela w `Locales/Locale.lua` i pliki w `Locales/<kod>/` (opis w naglowku pliku).
  Sekcja "Jezyk" w Ustawieniach pojawi sie, gdy bedzie wiecej niz jeden jezyk.

## 1.11.3 - Opoznienie rosteru

- Zwykle zdarzenia GUILD_ROSTER_UPDATE grupowane przez 50 ms.
- Aktualizacja rosteru dotyka tylko zmienionych rekordow.
- Nowy pomiar "Roster event deferred" w `/inno perf`.

## 1.11.2 - Budzet klatki

- Roster: indeks GUID w istniejacym przebiegu.
- Realms: bez powtornego rozpoznania serwera.
- Rekrutacja: wybor osoby witajacej bez sortowania.

## 1.11.1 - Anti-Stutter

- Historia rang: budzet 0.35 ms, czestsze punkty oddania sterowania.
- RaidAlert: cache listy wydarzen, czyszczenie alertow raz na minute.

## 1.10.14 - Integracja rajdow (edycja pelna)

- Koniec edycji LITE (`ns.LITE = false`).
- Z FULL 1.0.1 przeniesiono: zapisy na rajdy, grupy rajdowe, planer, zaproszenia,
  frekwencje, alerty rajdowe, loot, SoftRes, postepy bossow, atunementy i eksport.
- Przywrocono prawa "Ukladaj grupy rajdowe" i "Lider rajdu".
- Nowa sekcja "Powiadomienia o rajdach" w Ustawieniach.
- Bez banku gildii i prywatnych dokonan.
- Format ForeverGuildDB i protokol 4 bez zmian.

## 1.10.13 - Anti-Stutter

- Podwojne bufory snapshotu rosteru, mniej alokacji i sortowania.
- Krotsze porcje historii rang (0.45 ms).

## 1.10.12

- Pusty sufiks serwera przy publikacji profesji i identyfikacji postaci.
- Filtr listy czlonkow: Wszyscy / Online / Offline.

## 1.10.6-1.10.8 - Zaproszenia

- Zaproszenie do druzyny z menu listy czlonkow, profesji i LFG (`C_PartyInfo.InviteUnit`).
- Dwuczlonowe nazwy Forever; bez pustego sufiksu serwera.

## 1.10.4-1.10.5 - Profesje i rangi

- Automatyczne skanowanie po otwarciu okna profesji (limit 60 min, porcje po 5 receptur).
- Zmiany rang: addon pokazuje komende `/gpromote` / `/gdemote` do samodzielnego wpisania.
- `/innoprofdiag`.

## 1.10.3

- Profesje i rankingi: odczyt umiejetnosci nie czesciej niz co 45 min.
- Brak stalego OnUpdate dla zmian rang.

## 1.10.2 - Alty / rankingi / lista czlonkow

- Przywrocono pelna liste czlonkow i szczegolowe Moje postacie z 1.9.25.
- Lista czlonkow korzysta z wirtualnych wierszy.
- Naprawa oglaszania wlasnych linkow L po wznowieniu transmisji (1.10.1).
- `/inno rankingi alty`, `/inno altsdiag`, `/inno altsrepair`.

## 1.10.0 (2026-11-22)

- Rankingi rysuja tylko widoczne wiersze.
- Historia rang H przetwarzana porcjami; pilne zmiany rang bez czekania.
- Bez zmian protokolu.
