# ADR 0015: Turniej pucharowy w grupie

- **Status:** przyjęty, uzupełniony przez [ADR 0034](0034-dodatkowe-miejsca-w-grupie.md) (do 10 graczy także w większej grupie)
- **Data:** 2026-12-22
- **Issue:** #84

## Kontekst

Grupa ma własną tabelę ([ADR 0014](0014-grupy-graczy.md)), ale brakowało w niej meczów, które dają punkty.
Właściciel chce turnieju z drabinką dla całej grupy (do 10 graczy). Wyzwania 1 na 1 (#80) zostają osobno.

## Decyzja

- **Na żywo:** wszyscy grają od razu, turniej trwa około 5 minut.
- **Poczekalnia:** turniej zakłada dowolny członek i wybiera tryb. Zaczyna zakładający, od 3 graczy. W grupie jest
  jeden turniej naraz, poczekalnia wygasa po 10 minutach.
- **Drabinkę losuje serwer.** Wolne losy są w pierwszej rundzie, tyle, żeby dalej została potęga dwójki. Później
  wolny los zdarza się tylko wtedy, gdy w jakiejś parze odpadli obaj i liczba graczy jest nieparzysta.
  Przegrany odpada, bez meczu o 3. miejsce. Następna runda rusza, gdy skończą się wszystkie mecze bieżącej.
- **Remis:** powtórka bez punktów, po drugim remisie awansuje osoba wylosowana przez serwer.
- **Nieobecny:** kto nie wejdzie do meczu w 15 s, odpada, a rywal awansuje bez punktów. Gdy nie wejdzie nikt, odpadają
  obaj. Wyjście w trakcie meczu to walkower z punktami.
- **Punkty w tabeli grupy:** 3 za wygrany mecz i 3 za wygranie turnieju, w którym zagrało od 4 osób. Premia wymaga
  choć jednego wygranego meczu z punktami, więc limit pary i flaga autoklikera obejmują też ją.
- **Drabinkę widzą tylko członkowie grupy.** Wynik ostatniego turnieju zostaje do następnego.

## Rozważane opcje

- **Mecze na raty, np. doba na mecz** (odrzucona): wymaga powiadomień push, których nie ma.
- **Dokładnie 10 graczy** (odrzucona): jedna nieobecna osoba blokowałaby turniej.
- **Osobny mecz Nakamy jako poczekalnia, ze stałym połączeniem** (odrzucona): drugie gniazdo obok meczu i obsługa
  zerwanych połączeń. Drabinka w storage, odświeżana przez klienta co 2 s, przeżywa zerwanie sieci bez dodatkowego kodu.
- **Turnieje wbudowane w Nakamę** (odrzucona): to tablice wyników z terminem, bez drabinki.

## Konsekwencje

- Mecz pary to zwykły mecz z parametrami `group` i `tournament`; sam zgłasza wynik na koniec.
- Restart serwera kasuje mecze, więc przerywa turniej. Zdobyte punkty zostają.
- Ekran nie gaśnie graczowi, który czeka na mecz albo gra (`wakelock_plus`, bez uprawnień aplikacji). Kto sam zablokuje
  telefon albo wyjdzie z ekranu turnieju, może przegapić mecz.
- Po wyjściu z grupy albo usunięciu konta identyfikator gracza znika z drabinek; zostaje „Former player”.
  Gdy ktoś taki wygra trwający mecz, wynik zostaje, ale do następnej rundy nikt z tej pary nie przechodzi.

## Dotknięte dokumenty

- `docs/02-architektura.md`: sekcja „Grupy, znajomi i wyzwania”, struktura repo.
- `docs/04-roadmapa.md`: etap 3.
- `docs/adr/0014-grupy-graczy.md`: źródła punktów w tabeli grupy.
