# ADR 0028: Samouczek: dwa pierwsze mecze z botem i karteczki

- **Status:** przyjęty
- **Data:** 2026-12-24
- **Issue:** brak

## Kontekst

Nowy gracz klikał „Quick match” i od razu trafiał na człowieka, nie wiedząc, kiedy tapnąć. Gra niczego nie
tłumaczyła. Mecz online liczy serwer i nie da się go zatrzymać na czytanie, bo po drugiej stronie czeka rywal.

## Decyzja

- **Rozgrzewka:** dopóki gracz nie rozegra do końca 2 meczów z botem, „Quick match” otwiera mecz z łatwym botem
  w telefonie, w wybranym trybie, bez serwera i energii. Liczą się wszystkie tryby i „Play vs bot”, a przerwany
  mecz nie. Pod przyciskiem stoi „warm-up vs bot · 1 of 2”. Grupy i turnieje działają bez zmian.
- **„Next match”** po 1. meczu daje drugi mecz z botem. Po ostatnim kartka wyniku mówi „You’re ready! Real players
  next.”, a przycisk szuka człowieka, ze zwykłą kontrolą energii.
- **Obecni gracze:** punkty w rankingu w którymkolwiek trybie kończą rozgrzewkę i samouczek. Menu sprawdza to
  w tle, a klik „Quick match” czeka na odpowiedź najwyżej 1,5 s. Bez serwera rozgrzewka zostaje.
- **Karteczki** pokazują się raz, w chwili, gdy są potrzebne:

| Karteczka | Kiedy | Mecz stoi |
|---|---|---|
| Moment, Szał albo Combo | przed odliczaniem pierwszego meczu w trybie | tak |
| Nokaut | przed odliczaniem następnego meczu | tak |
| Okrąg | na starcie pierwszego okręgu, potem okrąg rusza od zapowiedzi | tak |
| Wynik tapu | 3 s po objaśnionym Momencie | nie |
| „Last one counts double!” | przy Momencie Finałowym (tylko tryb Moment), nie w meczu z karteczką trybu Moment | nie |

- **Przed meczem online** karteczka niewidzianego trybu i okręgu pokazuje się w menu.
- **Postęp** jest na urządzeniu i zostaje po usunięciu konta. Przycisku „Skip” nie ma.

## Rozważane opcje

- **Mecz z botem w telefonie** (wybrana): można go zatrzymać, działa offline i nie wymaga zmian serwera.
- **Mecz z botem na serwerze** (odrzucona): serwer nie pauzuje meczu, a pauza sterowana przez klienta osłabiłaby
  ochronę przed oszustwami.
- **Przycisk „Skip”** (odrzucona): karteczek jest mało i są krótkie, a obecnych graczy rozpoznaje ranking.

## Konsekwencje

- Zmienia się tylko klient. Serwer, protokół i zasady gry zostają bez zmian.
- Licznik i widziane karteczki są tylko lokalne. Gracz może je zmienić, ale zyska najwyżej wcześniejszy mecz
  z człowiekiem.
- Nowy telefon gracza bez punktów zaczyna rozgrzewkę od nowa.
- Nowa zasada albo tryb wymaga sprawdzenia, czy karteczki dalej mówią prawdę.

## Dotknięte dokumenty

- `docs/01-koncepcja.md`: sekcja „Samouczek”, szybki mecz w „Trybach rozgrywki”.
- `AGENTS.md`, `README.md`: mapa plików, status.
