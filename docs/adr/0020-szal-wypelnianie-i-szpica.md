# ADR 0020: Szał wypełnia kartkę, potem przepycha szpicę

- **Status:** przyjęty
- **Data:** 2026-12-22
- **Issue:** brak

## Kontekst

W [ADR 0009](0009-tryb-szal-ciagle-tapowanie.md) każdy tap szedł według reguły ataku, czyli od pierwszej
sekundy cienką linią prosto na bazę rywala. Kartka zostawała prawie pusta, a gracze mijali się zamiast walczyć.
Właściciel chce, żeby Szał najpierw zapełniał całą kartkę, a po spotkaniu obaj gracze naraz wbijali szpicę
w teren rywala.

## Decyzja

1. **Wypełnianie:** do spotkania tap zamalowuje jedną pustą kratkę, rzędami od własnej bazy, od środka na boki.
   To ta sama reguła co wzrost w trybie Moment ([ADR 0008](0008-wzrost-rzedami-od-bazy.md)).
2. **Spotkanie:** chwila, w której na kartce nie ma już pustej kratki. Włącza się raz i trwa do końca meczu:
   kratki odcięte później przez szpicę są puste, ale nikt nie wraca do wypełniania.
3. **Szpica:** po spotkaniu tap przesuwa front w środkowej kolumnie o jedną kratkę w stronę bazy rywala
   i zabiera mu tę kratkę. Obie szpice idą tą samą kolumną, więc tap jednego cofa drugiego.
4. **Nokaut:** gdy szpica stoi pod bazą, kolejne 4 kratki otaczają bazę: kratka obok czubka i kratka obok
   bazy, najpierw z lewej, potem z prawej. Tap rywala odbiera najpierw ostatnią z tych kratek, więc liczy się
   tylko różnica tapów. Z frontu w połowie kartki nokaut wymaga 12 tapów przewagi (8 rzędów i 4 kratki wokół bazy).
5. **Bez dostępu do pustych kratek** (rywal otoczył je przed spotkaniem) tap od razu pcha szpicę, żeby nie przepadł.
6. Bez zmian: 30 s walki, dogrywka przy remisie z tapem za 2 kratki, limit 12 tapów/s, protokół, bot, ranking.

Zastępuje punkt 2 z ADR 0009 (kratka według reguły ataku). Reszta ADR 0009 obowiązuje.

## Rozważane opcje

- **Szpica szerokości 1** (wybrana): każdy przebity rząd zabiera rywalowi jedną kratkę.
- **Zabieranie całego rzędu** (odrzucona): nokaut byłby jeszcze szybszy.
- **Klin 1, 3, 5 kratek** (odrzucona): wolniejszy nokaut, do rozważenia, gdy szpica okaże się za szybka.
- **Szpice obok siebie, każda w swojej kolumnie** (odrzucona): gracze znów by się mijali.
- **Start szpicy przy pierwszym zetknięciu frontów** (odrzucona): na kartce zostawałyby luki.

## Konsekwencje

- Kartka zapełnia się po ok. 17 s, gdy obaj tapują 7 razy/s, i po ok. 10 s przy 12 tapach/s.
- Dwaj wolni gracze (5 tapów/s) spotykają się dopiero po ok. 23 s, więc na szpicę mają ok. 7 s.
- Szybszy gracz zajmuje więcej niż połowę i zaczyna szpicę bliżej bazy rywala.
- Gdy szpica otoczy bazę z jednej strony (2 tapy przed nokautem), rywal traci naraz prawie pół swojego terenu
  i go nie odzyska. Może jeszcze cofnąć szpicę i wygrać nokautem, na kratki już raczej nie.
- Bierny gracz przegrywa nokautem później niż dotąd: po zapełnieniu kartki, a nie po ok. 20 tapach.
- Bezpieczeństwo bez zmian: klient wysyła tylko `{n}`, kratki wybiera serwer.
- Trudniejsze: długość szpicy i próg nokautu zostają do strojenia po testach z graczami.

## Dotknięte dokumenty

- `docs/01-koncepcja.md`, `docs/04-roadmapa.md`, `README.md`, `AGENTS.md`.
