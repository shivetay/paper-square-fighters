# ADR 0024: Hall of Fame, numer 1 każdego roku

- **Status:** przyjęty; pierwsi mistrzowie to rok 2027, nie 2026 ([ADR 0035](0035-ranking-bez-zerowania-2026.md))
- **Data:** 2026-12-23
- **Issue:** #69

## Kontekst

Tablice punktów zerują się raz w roku ([ADR 0011](0011-ranking-punktowy-roczny.md)) i po zerowaniu gracz nie
widzi już, kto wygrał. Issue #69 zakładało archiwum top 10 roku pokazywane na ekranie rankingu.

## Decyzja

- **Ekran Hall of Fame** otwiera się przyciskiem z pucharem w rankingu. Pokazuje tylko numer 1 każdego
  zakończonego roku: puchar, nick i rok, od najnowszego. Każdy tryb ma własną listę.
- **Wygląd:** każdy wpis to tęczowa karta, po której płyną kolory i przechodzi błysk. Pod palcem karta się
  przechyla. Przy wyłączonych animacjach w systemie karta stoi. Własna karta ma grubszą ramkę i dopisek „(you)”.
- **Serwer zapisuje top 10** każdego trybu (miejsce, punkty, wygrane), choć ekran pokazuje tylko pierwsze miejsce.
- **Zapis w chwili zerowania**, hookiem Nakamy. Gdy serwer wtedy nie działał, ostatni rok dopisuje się przy
  starcie. Każdy rok i tryb zapisuje się raz.
- **Wpis należy do gracza**, więc znika razem z kontem. Drugi gracz nie wchodzi na jego miejsce.
- **Nick jest aktualny**, jak w rankingu. W archiwum go nie ma.

## Rozważane opcje

- **Tylko numer 1 na ekranie, top 10 w bazie** (wybrana): prosty ekran, a podium da się dodać bez utraty lat.
- **Top 10 na ekranie** (z #69): odrzucona. Właściciel chce listy mistrzów.
- **Zapis samego numeru 1:** odrzucona. Reszty top 10 nie dałoby się później wygodnie odtworzyć.
- **Jeden rekord roku należący do systemu:** odrzucona. Usuwanie konta musiałoby wycinać gracza z cudzego rekordu.
- **Przechył karty z czujnika ruchu telefonu:** odrzucona. Wymaga nowej zależności.

## Konsekwencje

- Serwer: `server/src/hall_of_fame.ts`, storage `hall_of_fame` (wpisy graczy) i `hall_of_fame_years` (znacznik
  zapisanego roku), oba bez odczytu i zapisu dla klienta. RPC `get_hall_of_fame` tylko czyta.
- Pierwsi mistrzowie to rok 2026. Serwer z tą zmianą najlepiej wdrożyć przed 31.12.2026. Po wdrożeniu później
  rok dopisze się przy starcie serwera, o ile stanie się to przed kolejnym zerowaniem.
- Klient: `client/lib/hall_of_fame_screen.dart` i `client/lib/ui/holo_card.dart`.

## Dotknięte dokumenty

- `docs/01-koncepcja.md`: Hall of Fame przy rankingu szybkiego meczu.
- `docs/02-architektura.md`: archiwum roku i RPC.
- `docs/04-roadmapa.md`: etap 2.
