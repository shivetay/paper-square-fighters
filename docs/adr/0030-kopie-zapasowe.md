# ADR 0030: Kopie zapasowe w Cloudflare R2, szyfrowane kluczem właściciela

- **Status:** przyjęty
- **Data:** 2026-12-27
- **Issue:** #21

## Kontekst

[ADR 0002](0002-bezpieczenstwo-postgres-i-sekretow.md) wymaga szyfrowanych kopii poza VPS i testu odtworzenia, ale
zostawia otwarte miejsce, częstotliwość i klucze. Dotąd kopii nie było.

Sama baza nie wystarcza: `SERVER_KEY` z `.env` jest wbudowany w wydane aplikacje. Po jego utracie zainstalowane
wersje gry nie połączą się z nowym serwerem.

## Decyzja

- **Zakres:** baza produkcyjna (`pg_dump`), `.env` i `nakama.yml` w jednym archiwum. Serwera testowego nie kopiujemy.
- **Częstotliwość:** co noc o 4:00 czasu polskiego. W najgorszym razie tracimy dobę gry.
- **Miejsce:** Cloudflare R2, prywatny bucket z jurysdykcją EU.
- **Szyfrowanie:** `age`, na VPS leży tylko klucz publiczny. Prywatny ma wyłącznie właściciel, w dwóch miejscach.
- **Przechowywanie:** 30 dni, potem kopie kasuje reguła R2. Blokada na 29 dni chroni je przed skasowaniem z VPS.
- **Alarm:** healthchecks.io wysyła e-mail, gdy kopia się nie uda albo nie zgłosi. Nie dostaje danych graczy.
- **Test odtworzenia:** jedno polecenie odtwarza najnowszą kopię w tymczasowej bazie na VPS. Po uruchomieniu kopii,
  przed wydaniem i co kwartał. Klucz przychodzi z komputera właściciela i nie jest zapisywany na VPS.
- **Polityka prywatności** wymienia Cloudflare i 30 dni, zanim powstanie pierwsza kopia produkcji.

## Rozważane opcje

- **Cloudflare R2** (wybrana): do 10 GB za darmo, jurysdykcja EU, blokada plików.
- **Backblaze B2** (odrzucona): podobna, bez przewagi dla tego projektu.
- **Archiwizacja WAL** (odrzucona na teraz): traci minuty zamiast doby, ale jest trudniejsza w obsłudze.
  Do rozważenia, gdy w grze pojawią się zakupy.
- **Klucz symetryczny na VPS** (odrzucona): włamanie na VPS otwierałoby też wszystkie kopie.

## Konsekwencje

- Utrata klucza prywatnego oznacza utratę wszystkich kopii.
- Dane usuniętego gracza znikają z kopii po 30 dniach. Po odtworzeniu wracają konta usunięte od ostatniej kopii;
  jeśli stara baza jest czytelna, usuwamy je ponownie.
- Podczas testu odtworzenia klucz jest w pamięci VPS, więc testu nie uruchamiamy przy podejrzeniu włamania.
- Na VPS dochodzą pakiety Ubuntu `age` i `rclone` oraz plik `backup.env` z dostępem do bucketu.
- CI sprawdza kopię i odtworzenie na prawdziwym PostgreSQL, z katalogiem zamiast R2.
- Monitoring i szyfrowanie dysku zostają w issue #21.

## Dotknięte dokumenty

- `docs/02-architektura.md`: wiersz Baza i struktura repozytorium.
- `deploy/README.md`: uruchomienie kopii, test i odtworzenie po awarii.
