INNOMINATE LITE 1.10.3
- Profesje: lekki odczyt metadanych co 45-50 min, bez skanowania receptur.
- Rankingi: odczyt umiejetnosci nie czesciej niz co 45 min.
- Moje postacie: fallback z zapisanych danych rankingowych, nieznany limit jako ?.
- Awans/degradacja: natywna komenda czatu, Enter przez gracza, jeden stopien i potwierdzenie rostra.
- Brak stalego OnUpdate dla zmian rang.
- Zachowane ustawienia transferu i pozostale moduly 1.10.2.

## 1.10.2 - Alty / rankingi / lista czlonkow

- Zachowano silnik synchronizacji i cache rankingow z 1.10.0.
- Przywrocono pelna liste czlonkow i szczegolowe Moje postacie z 1.9.25, bez raidow.
- Lista czlonkow korzysta z wirtualnych wierszy, aby nie tworzyc setek fontow i ramek naraz.
- Naprawa oglaszania wlasnych linkow L po wznowieniu transmisji z 1.10.1.
- Licznik potwierdzonych i oczekujacych altow w Dziedzictwie i diagnostyce.
- /inno rankingi alty, /inno altsdiag, /inno altsrepair.
- Ograniczono pasywne przebudowy Moje postacie do 30 s przy niezmienionych danych.



### 1.10.0 (2026-11-22)
- Virtualized Rankings visible rows (full dataset retained).
- Sliced large rank-history H sync processing; immediate small rank notices retained.
- No protocol changes.
