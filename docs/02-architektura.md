# 02. Architektura techniczna

## Stack

| Warstwa | Technologia | Dlaczego |
|---|---|---|
| Klient | **Flutter** (Dart), iOS + Android z jednego kodu | Szybki rendering 2D, jeden zespół na dwie platformy |
| Rendering planszy | `CustomPainter` (bez silnika gier) | Siatka 9×15 nie potrzebuje Flame; mniej zależności |
| Backend | **Nakama** (open source, Heroic Labs) | Gotowy matchmaking, mecze realtime liczone na serwerze, rankingi, znajomi, konta |
| Logika meczu | Moduł TypeScript uruchamiany w Nakamie | Serwer jest jedynym źródłem prawdy |
| Baza | PostgreSQL (lub CockroachDB) | Wymagana przez Nakamę |
| Hosting | Na start VPS z Dockerem (np. Hetzner), później Heroic Cloud | Tanio na starcie, prosta migracja |
| Reklamy | Google AdMob, później mediacja AppLovin MAX | Patrz [monetyzacja](03-monetyzacja.md) |
| Zakupy | `in_app_purchase` + walidacja paragonów w Nakamie | Nakama ma wbudowaną walidację Apple/Google |
| Analityka | Firebase Analytics + Crashlytics | Darmowe, standard |

Alternatywa rozważona: **Supabase** (Realtime + Edge Functions). Prostsze, ale brak autorytatywnej pętli meczu na serwerze i matchmakingu. Trzeba by je pisać samemu, a w grze opartej na szybkości tapów to klucz do uczciwości.

## Model meczu: autorytatywny serwer

```
Klient A ──tap──▶ ┐                    ┌──▶ stan planszy ──▶ Klient A
                  ├─ Nakama match loop ─┤
Klient B ──tap──▶ ┘   (10 ticków/s)     └──▶ stan planszy ──▶ Klient B
```

- Klient wysyła tylko zdarzenie „tap” (opcode `1`). Nie wysyła, którą kratkę zamalować.
- Serwer w pętli meczu (`matchLoop`, 10 Hz) zbiera tapy z ostatniego ticka, stosuje limit tempa, rozstrzyga je według [zasady tapu](01-koncepcja.md#zasada-tapu) i rozsyła różnicę stanu (opcode `2`).
- Kolejność tapów obu graczy w jednym ticku: przeplatane naprzemiennie, zaczynając od gracza z mniejszą liczbą tapów w tym ticku (losowo przy remisie). Uczciwe i deterministyczne.
- Klient od razu pokazuje animację tapu (przycisk, wibracja, dźwięk), ale kolor kratki pochodzi z serwera. Przy 100 ms ticku i typowym pingu 30–80 ms opóźnienie jest niezauważalne.

### Opcodes

| Kod | Kierunek | Treść |
|---|---|---|
| 1 `TAP` | klient → serwer | pusta lub `{n}` (liczba tapów z ostatnich ~50 ms, batching) |
| 2 `STATE_DELTA` | serwer → klienci | `{t, changes:[[x,y,owner]], scores:[a,b]}` |
| 3 `PHASE` | serwer → klienci | `countdown` / `fight` / `overtime` / `end` + czas |
| 4 `RESULT` | serwer → klienci | zwycięzca, powód (`ko`/`cells`/`draw`/`forfeit`), zmiana rankingu |
| 5 `REMATCH` | klient ↔ serwer | prośba o rewanż |

### Rozłączenie

- Do 5 s przerwy: mecz trwa, tapy rozłączonego się nie liczą.
- Powyżej 5 s lub opuszczenie meczu: walkower dla przeciwnika.

## Antycheat

- Logika wyłącznie na serwerze; klient nie może „wysłać planszy”.
- Limit 15 tapów/s (okno przesuwne 1 s) na gracza.
- Statystyka podejrzanych wzorców: zbyt równe odstępy między tapami (odchylenie standardowe < 3 ms przez cały mecz) oznacza flagę do przeglądu, nie automatyczny ban.
- Walidacja zakupów po stronie serwera.

## Ranking

- System **Glicko-2** (lepszy od Elo przy małej liczbie meczów nowych graczy).
- Start: 1500. Widoczne ligi zależne od ratingu: Ołówek < 1300, Długopis 1300–1599, Flamaster 1600–1899, Marker 1900–2199, Złote Pióro ≥ 2200.
- Rankingi Nakamy (`leaderboards`):
  - `global_rating` — wszech czasów, operator `set`.
  - `season_<n>` — resetowany co sezon (cron w definicji leaderboardu).
  - Opcjonalnie `country_<kod>` — ranking krajowy.
- Matchmaking: zapytanie z zakresem ratingu ±100, poszerzane co 3 s, po 10 s bot.

## Znajomi i wyzwania

- Znajomi Nakamy (`addFriends`), dodawanie po nicku lub kodzie znajomego.
- **Wyzwanie przez link:** klient tworzy prywatny mecz (RPC `create_challenge`) i dostaje kod. Link `https://<domena>/c/<kod>` otwiera aplikację (App Links / Universal Links) albo sklep, jeśli gry nie ma.
- Powiadomienie push do znajomego (Nakama notifications + FCM/APNs).
- Bilans z każdym znajomym (np. „Ty 12 : 9 Marek”) zapisywany w storage Nakamy.

## Konta

- Start bez rejestracji: konto urządzenia (`authenticateDevice`).
- Opcjonalne powiązanie z Apple / Google, żeby nie stracić postępu i kosmetyków.
- Nick unikalny, filtrowany pod kątem wulgaryzmów.

## Struktura repo

```
client/
  lib/
    main.dart            punkt wejścia, ekran gry (szkielet)
    game/board.dart      model planszy (współdzielona logika do prototypu offline i bota)
  pubspec.yaml
server/
  src/main.ts            rejestracja modułu, RPC, leaderboardy
  src/match.ts           pętla meczu (autorytatywna)
  src/board.ts           zasady planszy (czysta logika, testowalna)
  package.json, tsconfig.json
docker-compose.yml       Nakama + PostgreSQL lokalnie
```

Logika planszy istnieje w dwóch językach (TS na serwerze, Dart w kliencie dla trybu treningowego offline). Obie implementacje testujemy tym samym zestawem przypadków w JSON (`/shared/board-cases.json`, etap 1).

## Koszty startowe (szacunek)

| Pozycja | Koszt |
|---|---|
| Apple Developer Program | 99 USD / rok |
| Google Play Console | 25 USD jednorazowo |
| VPS pod Nakamę (4 vCPU, 8 GB) | ok. 10–20 EUR / mies. |
| Domena pod linki wyzwań | ok. 50 zł / rok |

Jedna instancja Nakamy obsłuży na start tysiące równoczesnych meczów 1v1 przy 10 Hz.
