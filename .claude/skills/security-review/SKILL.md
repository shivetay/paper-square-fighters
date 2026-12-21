---
name: security-review
description: >
  Lista kontrolna review pod kątem bezpieczeństwa w Paper Square Fighters: autorytatywna pętla
  meczu Nakamy, walidacja opcodów i RPC, wiarygodność tapów, limity, klucze i sekrety, ranking
  pisany tylko przez serwer, dane graczy w logach, z poziomami wagi uwag. Użyj przy każdym review
  PR i przed zgłoszeniem własnej zmiany jako gotowej, zwłaszcza gdy diff dotyka `server/src/`,
  `client/lib/net/`, logowania, kluczy, `docker-compose.yml` albo `server/run-local.ps1`.
---

# Review bezpieczeństwa

Review każdego PR zaczyna się od pytania: czy ta zmiana pozwala graczowi wpłynąć na wynik meczu,
ranking albo cudze konto inaczej niż jednym uczciwym tapem, albo ujawnia dane lub sekrety? Dopiero
potem poprawność i styl.

## Poziomy wagi

- **🔴 Krytyczne (blokuje merge):** wyciek sekretu (klucz serwera produkcyjnego, klucz HTTP
  runtime, hasło konsoli, hasło bazy), klient decydujący o kratce, wyniku, ocenie tapu albo zmianie
  rankingu, zapis do leaderboardu lub storage innego gracza z danych klienta, mecz z botem lub
  prywatny wpływający na ranking, RPC wykonujące akcję w imieniu innego `userId` z payloadu, wyjątek
  w `matchLoop` możliwy do wywołania złym payloadem (zrywa mecz obu graczom), dane osobowe lub
  tokeny w logach.
- **🟠 Ważne (poprawić przed merge):** brak walidacji typu i zakresu pola z payloadu, brak limitu
  rozmiaru lub częstotliwości wiadomości, tap przyjęty poza oknem wiarygodności, drugi tap na ten
  sam Moment zmieniający ocenę, brak testu dla nowej ścieżki walidacji, nowe pole o graczu bez opisu
  w PR, zależność bez przypiętej wersji.
- **🟡 Drobne:** komentarze, nazwy, nadmiarowe dane w wiadomości bez realnego skutku (np. pole
  odsyłane tylko nadawcy).

Uwagi 🔴 i 🟠 opisz konkretnie: plik i linia, scenariusz ataku („gracz B wysyła `TAP` z `at`
równym `perfectAt` zaraz po `MOMENT`…”) i propozycja poprawki. Nie zgłaszaj hipotez bez śladu w kodzie.

## Lista kontrolna

### Pętla meczu (`server/src/match.ts`)
- [ ] Stan planszy, harmonogram Momentów, oceny i wynik liczy tylko serwer; klient nie wysyła
      kratek, ocen ani wyniku.
- [ ] Każdy opcode od klienta ma listę dozwolonych pól, a każde pole sprawdzony typ i zakres
      (`Number(...)`, `isFinite`, istniejący `momentId`); nieznany opcode i zły JSON są ignorowane
      bez wyjątku.
- [ ] Wiadomości są przyjmowane tylko od graczy z `state.players` i tylko w fazie, która ich
      dotyczy (tap w `fight`/`final`, nie w `lobby`, `countdown`, `end`).
- [ ] `matchJoinAttempt` nie wpuszcza trzeciego gracza ani obcego do prywatnego meczu; ponowne
      dołączenie trafia w ten sam slot, nie tworzy drugiego.
- [ ] Limit rozmiaru i częstotliwości wiadomości na gracza (SYNC, TAP, REMATCH); tryb Szał:
      `TAP {n}` z `n` całkowitym 0–2, najwyżej 12 tapów/s w oknie przesuwnym, osobny limit 12 TAP/s
      obok ogólnego 8/s; flaga równego tapowania bez userId w logu.
- [ ] Logika zasad pozostaje deterministyczna (testy determinizmu przechodzą); losowość tylko
      z ziarna meczu.

### Tapy i zegar (patrz `pvp-anti-cheat`)
- [ ] Jeden tap na Moment, pierwszy wygrywa; kolejne nic nie zmieniają.
- [ ] `at` w oknie wiarygodności względem czasu odbioru i zmierzonego RTT
      (`docs/02-architektura.md#moment-w-sieci`); tap poza oknem to PUDŁO.
- [ ] Odpowiedź `SYNC` nie zdradza niczego poza czasem serwera; klient nie może przesunąć
      zegara meczu.

### RPC i matchmaker (`server/src/main.ts`)
- [ ] Każde RPC parsuje payload w `try/catch`, ma domyślne wartości i białą listę (jak `level`
      w `create_bot_match`); tożsamość bierze z `ctx.userId`, nigdy z payloadu.
- [ ] Właściwości matchmakera (`mode`, zakres ratingu) są walidowane po stronie serwera;
      rating do doboru czyta serwer, nie klient.
- [ ] Handlery zarejestrowane jako nazwane funkcje najwyższego poziomu (wymóg runtime JS Nakamy).

### Ranking, storage, zakupy
- [ ] Leaderboardy i storage z rankingiem lub bilansem pisze tylko serwer
      (`nk.leaderboardRecordWrite`, storage z `permissionWrite: 0`); klient nie ma uprawnień zapisu.
- [ ] Mecze z botem i prywatne (wyzwania) nie zmieniają rankingu; wynik zapisany raz na mecz.
- [ ] Zakupy i nagrody za reklamy weryfikuje serwer (walidacja paragonu, SSV), nie zgłoszenie
      klienta.

### Klucze, sekrety, konfiguracja
- [ ] W kliencie tylko publiczny klucz serwera Nakamy (`serverKey`); `defaultkey` dopuszczalny
      lokalnie, w produkcji podmieniony i czytany z konfiguracji builda, nie z repo.
- [ ] Klucz HTTP runtime, `session.encryption_key`, `refresh_encryption_key`, login i hasło
      konsoli (`admin`/`password` tylko lokalnie), hasło bazy: nigdy w kliencie, nigdy w repo poza
      lokalnymi wartościami deweloperskimi.
- [ ] Porty: konsola (7351) i gRPC (7349) nie są wystawione publicznie w produkcji; klient łączy
      się po TLS (`ssl: true`) poza lokalnym serwerem.
- [ ] Brak sekretów w diffie (klucze, hasła, keystore, `.env`, tokeny w URL-ach).

### Dane graczy (patrz `user-data-privacy`)
- [ ] Nowe dane o graczu są potrzebne, opisane w PR i kasowane razem z kontem.
- [ ] Brak tokenów sesji, identyfikatorów urządzeń, całych payloadów i odpowiedzi w `logger.*`
      na serwerze i w `print`/`debugPrint` w kliencie.

### Repo, CI, zależności
- [ ] Nowe zależności (npm, pub) mają zgodę właściciela i przypiętą wersję; obraz Nakamy
      w `docker-compose.yml` i wersja w `run-local.ps1` przypięte.
- [ ] Gdy powstanie CI: workflowy nie wypisują sekretów, nie używają `pull_request_target`
      z kodem z forka, akcje są przypięte do wersji.
- [ ] Zmiany uprawnień Androida (`AndroidManifest.xml`) i iOS (`Info.plist`) są uzasadnione w PR.

## Narzędzia

- Wbudowane `/security-review` (Claude Code) na diffie gałęzi.
- `cd server && npm test`: testy walidacji i determinizmu.
- `dart run tool/online_smoke.dart` w `client/` przy działającym serwerze: mecz dwóch klientów.

Zobacz też: `pvp-anti-cheat`, `user-data-privacy`.
