INNOMINATE LITE v1.9.27
=======================
Instalacja: zamknij WoW, ZASTAP caly folder Interface/AddOns/Innominate folderem z tej paczki.
Nie rozpakowuj paczki do wnetrza istniejacego folderu bez usuniecia
poprzednich plikow; beda tam zalegac stare pliki z rajdow.
NIE usuwaj WTF/SavedVariables/ForeverGuildDB.lua.

Usunieto aktywne moduly: Raid Signups, Raid Groups/Builder, Attendance,
RaidAlert, Loot History, SoftRes, Boss Progress, Guild Bank, raid-site
import/export, Raid Invitations, Raid Attunements i osobna Lista czlonkow.
Moje postacie: uproszczono do main/alt i poziomow.
Zostaja: statystyki gildii, lokalny roster do praw/rang, main/alt,
profesje, rankingi PvP/craft/GS, ogloszenia /g, zarzad gildii,
rekrutacja, zasady, synchronizacja, diagnostyka.

ZGODNOSC SIECIOWA: Lite zachowuje PREFIX i PROTOCOL normalnej wersji.
Wspolny silnik Config nadal potrafi przesylac starsze rekordy banku
oraz rajdow od innych klientow, ale Lite nie uruchamia zadnych
modulow rajdowych, ich timerow, alertow ani pobierania banku.
Celowo nie usuwa starych SavedVariables ani cudzych danych gildii.
Mieszanie Lite z pelnymi wersjami nie wymaga migracji protokolu.

Nie potwierdzono wydajnosci w prawdziwym kliencie WoW Forever.
Test: /inno perf reset; /free reset; /inno perf watch 300;
/inno perf; /inno perf details; /free report 20

1.9.27: plynnosc synchronizacji Y / A, rozkladanie pracy na klatki;
bez zwiekszania limitu komunikatow i bez zmian formatu danych.
