# ADR 0035: Ranking nie zeruje się na koniec 2026

- **Status:** przyjęty
- **Data:** 2026-12-28
- **Issue:** brak

## Kontekst

Tablice punktów zerują się co roku 31.12 o północy czasu polskiego ([ADR 0011](0011-ranking-punktowy-roczny.md)).
Ranking działa dopiero od grudnia 2026. Właściciel zdecydował 2026-12-28, że pierwszego zerowania nie będzie.

## Decyzja

- **Zerowanie 31.12.2026 jest pominięte** we wszystkich trybach. Punkty i wygrane z 2026 liczą się dalej w 2027.
- **Pierwsze zerowanie: 31.12.2027**, potem co roku jak dotąd. Harmonogram: `0 23 31 12 * 2027-2099` (UTC).
- **Hall of Fame nie ma roku 2026** ([ADR 0024](0024-hall-of-fame.md)). Pierwsi mistrzowie to rok 2027, z punktami
  zebranymi od startu rankingu.

## Rozważane opcje

- **Skrypt SQL przy zatrzymanej Nakamie** (wybrana): Nakama nie zmienia harmonogramu istniejącej tablicy i czyta go
  tylko przy starcie, a każdy wynik ma w bazie własny termin wygaśnięcia. Skrypt przesuwa oba naraz.
- **Sama zmiana w kodzie:** odrzucona. Działa tylko na nowej bazie.
- **Usunięcie tablic i utworzenie ich od nowa:** odrzucona. Kasuje wyniki.

## Konsekwencje

- `RESET_SCHEDULE` w `server/src/ranking.ts` dotyczy nowych baz. Istniejące zmienia `deploy/ranking-2026.sql`
  ([instrukcja](../../deploy/README.md#ranking-bez-zerowania-na-koniec-2026)), **przed 31.12.2026 23:00 UTC**.
  Potem punkty są już wyzerowane i skrypt nie wystarczy.
- Skrypt wymaga krótkiego zatrzymania Nakamy, co przerywa trwające mecze. Nowy moduł serwera nie jest potrzebny.
- Baza odtworzona z kopii sprzed uruchomienia skryptu wymaga go ponownie.
- Nagłówek rankingu w aplikacji pokaże od 1 stycznia rok 2027, choć punkty obejmują też 2026.

## Dotknięte dokumenty

- `docs/02-architektura.md`: harmonogram zerowania.
- `docs/04-roadmapa.md`: termin pierwszego zerowania.
- ADR 0011 i ADR 0024: odsyłacz do tej decyzji.
