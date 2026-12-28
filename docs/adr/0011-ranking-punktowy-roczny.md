# ADR 0011: Ranking punktowy zerowany raz w roku

- **Status:** przyjęty; pierwsze zerowanie dopiero 31.12.2027 ([ADR 0035](0035-ranking-bez-zerowania-2026.md))
- **Data:** 2026-12-21
- **Issue:** brak (powiązane: #15 matchmaking bez rankingu, #69 archiwum zwycięzców roku)

## Kontekst

Koncepcja i architektura zakładały ranking Glicko-2 z ligami (Ołówek, Długopis, Flamaster, Marker,
Złote Pióro), sezonami `season_<n>` i `frenzy_season_<n>`, ratingiem `global_rating` i `frenzy_rating`
oraz dobór rywali z zakresem ±100 ([docs/02-architektura.md](../02-architektura.md), sekcja Ranking).
Właściciel chce prostej tablicy wyników, którą widać od razu i którą zeruje się raz w roku. Glicko-2
i ligi są dla niego zbyt skomplikowane na tę skalę. Żaden kod rankingu nie jest jeszcze na `main`.

## Decyzja

- **Ranking to tablica punktów, nie rating.** Wygrana daje 3 punkty, remis 1, przegrana i walkower 0.
  Wynik nigdy nie spada.
- **Osobne tablice dla trybów:** leaderboardy Nakamy `moment_points` (Moment) i `frenzy_points` (Szał).
  Operator `incr`, sortowanie malejąco.
- **Bez sezonów i lig.** Obie tablice zerują się raz w roku o północy z 31.12 na 01.01 czasu polskiego.
  Harmonogram Nakamy: `0 23 31 12 *` (UTC). Każdy gracz zaczyna rok od 0.
- **Remis punktowy:** wyżej stoi gracz z większą liczbą wygranych (`subscore` = liczba wygranych).
  Przy równej liczbie wygranych wyżej jest ten, kto pierwszy doszedł do wyniku (kolejność zapisu w Nakamie).
- **Punkty tylko za mecz z matchmakera** (dwóch ludzi). Bez punktów: mecz z botem, wyzwanie (prywatny)
  i mecz przepadły na potwierdzeniu gotowości (`dropped`, [ADR 0006](0006-potwierdzenie-gotowosci-przed-meczem.md)).
- **Limit farmienia:** ta sama para graczy dostaje punkty najwyżej za 3 mecze na dobę. Kolejne mecze
  się rozgrywają, ale bez punktów. Limit liczy się osobno dla każdego trybu (Moment i Szał).
- **Autoklikier w Szale:** mecz Szału, w którym serwer oflagował gracza (flaga z
  [ADR 0009](0009-tryb-szal-ciagle-tapowanie.md), punkt 7), nie daje punktów nikomu. Log do przeglądu
  bez danych osobowych.
- **Wiadomość `RESULT` (opcode 4)** w meczu rankingowym dostaje pole
  `points: {<userId>: {gained, total, blocked?}}`. Ekran wyniku pokazuje np. „+3 · 42 pts”.
  Gdy mecz nie dał punktów przez limit pary albo flagę autoklikera, `blocked` (`pair_limit`/`flagged`)
  dopisuje powód: „+0 · 42 pts (pair limit)”, „+0 · 42 pts (under review)”.
- **Ekran rankingu w kliencie:** zakładki Moment / Frenzy, nagłówek z bieżącym rokiem, top 100
  i własna pozycja z sąsiadami. Wiersz: miejsce, nick, punkty, wygrane. Własny wiersz zakreślony.
  Bez serwera pokazuje kartkę „No connection”. Pasek w menu pokazuje własne punkty w trybie wybranym
  przełącznikiem, a tap otwiera ranking.
- **Nick na liście:** aktualny nick gracza ([ADR 0012](0012-nick-awatar-i-usuwanie-konta.md)). Bez awatarów na liście.
- **Matchmaking bez rankingu:** pierwszy wolny rywal z kolejki (#15). Bot po 10 s bez zmian.
- **Zapis tylko przez serwer.** Klient nie wysyła wyniku ani punktów. Zapis tablic robi serwer w `finish`,
  raz na mecz.

## Rozważane opcje

- **Glicko-2 z ligami i sezonami** (dotychczasowy plan): odrzucona. Właściciel chce prostej tablicy
  zerowanej raz w roku, a ligi i sezony to dodatkowe pojęcia bez wartości dla tej gry.
- **Dobór rywali po ratingu ±100:** odrzucony razem z ratingiem. Matchmaking bierze pierwszego wolnego
  rywala (#15).
- **Tablica punktów z sezonami kwartalnymi lub miesięcznymi:** nie rozważana. Właściciel wybrał jeden
  reset w roku.
- **Osobny ranking Szału z ratingiem:** odrzucony. Szał ma własną tablicę punktów (`frenzy_points`),
  tak jak Moment ma `moment_points`.

## Konsekwencje

- Gra: każdy gracz ma roczną tablicę punktów w każdym trybie. Zerowanie co roku daje nowy start, bez
  wpływu na poprzedni rok poza archiwum (#69).
- Czas zerowania: cron `0 23 31 12 *` działa w UTC. 31 grudnia w Polsce zawsze obowiązuje czas zimowy
  (CET, UTC+1), więc to zawsze 00:00 01.01 czasu polskiego.
- Kod (do zrobienia w osobnej implementacji, nie w tym ADR-ze): leaderboardy `moment_points` i `frenzy_points`
  z operatorem `incr` i harmonogramem resetu; zapis w `finish` z limitem 3 meczów na parę na dobę; pole
  `points` w `RESULT`; ekran rankingu w kliencie (`client/lib/`); matchmaking bez zakresu ratingu.
- Protokół: opcode 4 `RESULT` dostaje pole `points` (zob. [docs/02-architektura.md](../02-architektura.md)).
- Bezpieczeństwo: punkty i tablice pisze tylko serwer. Mecz z botem, wyzwanie i `dropped` nie zmieniają
  tablic. Flaga autoklikera blokuje punkty dla obu graczy, bez bana.
- Doba w limicie 3 meczów na parę to ostatnie 24 h (okno kroczące), niezależne od strefy czasowej.
  Wpis w logu flagi bez userId i nicku, zgodnie z `security-review`.
- Dalej (tickety): implementacja serwera i testy; ekran rankingu i pasek w klientie; port Dart tylko tam,
  gdzie dotyczy treningu offline (ranking tego nie dotyczy); archiwum zwycięzców roku (#69); usuwanie
  rekordów rankingu przy usuwaniu konta, dług do czasu powstania ścieżki usuwania konta.

## Dotknięte dokumenty

- `docs/01-koncepcja.md`: tryby (ranking), ekran końca (punkty w `RESULT`), bot, Szał, powtarzalność.
- `docs/02-architektura.md`: opcode `RESULT`, sekcja Ranking, matchmaking.
- `docs/03-monetyzacja.md`: karnet sezonowy zależy od decyzji o sezonach; kosmetyki za ligi i sezony.
- `docs/04-roadmapa.md`: etap 2 (tablica punktów zamiast Glicko-2), etap 5 (bez lig i sezonu 1).
- `docs/adr/0009-tryb-szal-ciagle-tapowanie.md`: punkt 8 zastąpiony tym ADR-em.
