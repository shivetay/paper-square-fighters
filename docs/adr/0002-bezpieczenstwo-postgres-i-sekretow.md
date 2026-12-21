# ADR 0002: Bezpieczeństwo PostgreSQL i sekretów na produkcji

- **Status:** proponowany
- **Data:** 2026-12-20
- **Issue:** brak

## Kontekst

PostgreSQL służy wyłącznie Nakamie (`CLAUDE.md`). Na produkcji ta baza trzyma konta, postęp, ranking i zakupy.
Serwer stoi na VPS (ADR 0001), więc odpowiedzialność za sieć, sekrety i kopie leży po stronie projektu.
Lokalne hasła z `docker-compose.yml` i `server/run-local.ps1` służą tylko do pracy lokalnej (`CLAUDE.md`, „Bezpieczeństwo”).

## Decyzja

**Sieć**

- Port PostgreSQL 5432 nie jest publikowany na hosta. Baza działa tylko w prywatnej sieci Dockera.
- Grupa firewalla VPS Hostinger otwiera tylko porty 22 (SSH tylko kluczem, logowanie hasłem wyłączone), 80 i 443.
- Konsola Nakamy (7351) wiąże się z `127.0.0.1`. Dostęp tylko przez tunel SSH. Domyślne dane konsoli są zmienione.

**Sekrety**

- Sekrety leżą w `.env` na serwerze, nigdy w git:
  - silne, losowe hasło do bazy,
  - osobny użytkownik bazy dla Nakamy (nie superuser `postgres`),
  - `socket.server_key`, `session.encryption_key`, `session.refresh_encryption_key`, `runtime.http_key`,
  - login i hasło do konsoli.
- Do aplikacji trafia tylko `server_key`. Pozostałe nigdy nie trafiają do klienta.

**Dane i kopie**

- Szyfrowanie w spoczynku: zaszyfrowany wolumen (LUKS) albo zarządzana baza.
- Kopie: nocny zaszyfrowany `pg_dump` albo archiwizacja WAL (wal-g lub pgBackRest), wysyłana poza VPS
  (np. do magazynu kompatybilnego z S3). Cotygodniowy backup całego dysku w Hostingerze to tylko dodatkowa siatka bezpieczeństwa.
- Odtworzenie z kopii testujemy przed wydaniem i okresowo.
- Wersje obrazów są przypięte. Aktualizacje robimy regularnie.

**Minimalizacja danych**

- Nigdy nie przechowujemy danych kart. Płatności obsługują sklepy (ADR 0004).
- W bazie są tylko identyfikatory dostawców i nick.
- Usuwanie konta (RPC, RODO i wymóg Google Play) usuwa wszystkie dane gracza z bazy i z kopii w ustalonym terminie.

## Rozważane opcje

- **Zarządzany PostgreSQL**: później, przy przejściu z jednego VPS. Na start za drogo i zbędne.
- **Samodzielny PostgreSQL na VPS z powyższymi zasadami** (wybrana): najtańsze, pod kontrolą projektu.

## Konsekwencje

- Produkcyjny `docker-compose` różni się od lokalnego: brak publikacji portów, Caddy, `.env` spoza repo.
- Ktoś musi pilnować aktualizacji, kopii i testu odtwarzania. To zadanie operacyjne, nie kodowe.
- Przed wdrożeniem trzeba sprawdzić skill `security-review` i `user-data-privacy` na produkcyjnej konfiguracji.

## Dotknięte dokumenty

- `docs/02-architektura.md`: wiersz Baza z odnośnikiem do tego ADR-u.
