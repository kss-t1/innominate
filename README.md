# INNOMINATE

Addon gildii **INNOMINATE** (Zakon Bezimiennych) dla WoW: Forever. Działa
tylko na postaciach w tej gildii. Interfejs jest po polsku (bez polskich
liter, których nie ma w czcionkach klienta).

Zawiera m.in.: listę członków, Moje postacie i alty, profesje i receptury,
rankingi, statystyki, szukanie drużyny (grupy na dungeony, levelowanie i PvP
z zapisami), zapisy na rajdy, grupy rajdowe, planer rajdów, frekwencję, SoftRes, podział łupów, postępy bossów,
GearScore z raportem enchantów, rekrutację, kodeks, drzewo rang, zasady
rozdawania łupu i wymogi na rajd, aktualności Zakonu oraz zarząd
gildii.

## Instalacja

1. Pobierz `Innominate-vX.Y.Z.zip` z najnowszego wydania:
   [Releases](https://github.com/kss-t1/innominate/releases/latest).
2. Zamknij grę. Usuń stary folder `Interface/AddOns/Innominate`.
3. Rozpakuj ZIP do folderu `Interface/AddOns` klienta WoW: Forever. Powinien
   powstać plik `Interface/AddOns/Innominate/Innominate.toc`.
4. Nie usuwaj `WTF/Account/<KONTO>/SavedVariables/Innominate.lua`: tam są
   zapisane Twoje postacie, alty i ustawienia.

Lista zmian każdej wersji jest w opisie jej wydania.

## Komendy

`/innominate`, `/inno` i `/fg` działają tak samo. `/inno help` wypisuje listę.

| Komenda | |
|---|---|
| `/inno` | Otwórz lub zamknij okno |
| `/inno statistics` | Statystyki Zakonu |
| `/inno characters` | Moje postacie i alty |
| `/inno roster` | Lista członków gildii |
| `/inno altsdiag` | Sprawdź synchronizację altów |
| `/inno altsrepair` | Ponów publikację powiązania aktywnej postaci |
| `/inno newsdiag` | Diagnostyka synchronizacji aktualności |
| `/inno prof` | Profesje i receptury |
| `/inno profrefresh` | Ręczne odświeżenie moich profesji (4 min) |
| `/inno rankingi` | Rankingi Zakonu |
| `/inno finder` | Szukanie drużyny: grupy na dungeony, levelowanie i PvP |
| `/inno bg` | Szukanie drużyny: PvP / BG |
| `/inno raids` | Zapisy na rajdy |
| `/inno groups` | Grupy rajdowe |
| `/inno builder` | Planer rajdów |
| `/inno attendance` | Frekwencja |
| `/inno softres` | SoftRes |
| `/inno loot` | Podział łupów |
| `/inno loot test` | Próba podziału łupów bez prawdziwego łupu |
| `/inno loot scan` / `resend` / `stop` / `reset` | RL + Master Looter: skan łupu, ponowna wysyłka, koniec sesji, reset okna |
| `/inno loot request` / `status` | Gracz: poproś RL o okno wyborów; stan sesji |
| `/inno export` | Eksport grup rajdowych na stronę |
| `/inno gs` | GearScore |
| `/inno gs profile [spec]` | Profil specjalizacji do oceny GS |
| `/inno manager` | Zarząd gildii |
| `/inno optimization` | Optymalizacja |
| `/inno settings` | Ustawienia |
| `/inno refresh` | Odśwież roster i synchronizację |
| `/inno comms` | Diagnostyka komunikacji |
| `/inno perf [watch 300\|summary\|details\|reset\|stop]` | Wydajność: pomiar i podsumowanie |
| `/inno perf export` / `exportfull` | Raport wydajności do skopiowania (skrócony / pełny) |
| `/inno perf test [300] [noreload]` | Cały test jedną komendą: `/reload`, pomiar, raport z `/inno comms` |
| `/inno selftest` | Sprawdzenie danych synchronizacji, tylko odczyt |
| `/inno minimap` | Pokaż/ukryj przycisk przy minimapie |

## Dla deweloperów

- Kod jest w folderach według funkcji: `Core/` (przestrzeń nazw, roster,
  synchronizacja), `UI/` (okno, skórka, ustawienia, zarząd), `Data/`,
  `Raids/`, `Distribution/` (podział łupów), `Professions/`, `Guild/`, `Finder/`, a do tego
  `Locales/` i `Assets/`. `Innominate.toc` w katalogu głównym określa
  kolejność ładowania; nowy plik dopisz do niego, inaczej gra go nie wczyta.
- Synchronizacja przez kanał GUILD: prefiks `ForeverGuild`, protokół 4,
  SavedVariables `ForeverGuildDB`. Nazwy zostały po oryginalnym addonie
  (ForeverGuild+) dla zgodności; nie zmieniaj ich.
- Teksty widoczne dla gracza idą przez `L["English"]`, polskie tłumaczenia są
  w `Locales/pl/Polski.lua`. Jak dodać język: nagłówek `Locales/Locale.lua`.

### Wydanie

1. Podnieś `## Version:` w `Innominate.toc` i zrób commit.
2. Utwórz tag z opisem zmian i wypchnij go:

   ```sh
   git tag -a --cleanup=verbatim v1.12.0 -F notes.md   # treść tagu = lista zmian
   git push origin v1.12.0
   ```

3. GitHub Actions (`.github/workflows/release.yml`) sprawdza, czy tag zgadza się
   z wersją w `.toc`, buduje `Innominate-v1.12.0.zip` z addonem w folderze
   `Innominate/` i publikuje wydanie z opisem z tagu.

Do paczki nie trafiają pliki oznaczone `export-ignore` w `.gitattributes`.
Lokalny podgląd paczki:
`git archive --format=zip --prefix=Innominate/ -o test.zip HEAD`.
