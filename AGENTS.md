# AGENTS.md: mapa repozytorium dla agentów

Krótki przewodnik po kodzie Paper Square Fighters. Zasady pracy (serwer jako źródło prawdy, jedno
źródło zasad gry, bezpieczeństwo, PR-y) są w `CLAUDE.md`. Opis gry i stan etapów: `README.md`.

## Stack

- Klient: **Flutter** (Dart), iOS, Android i web do testów; rysowanie przez `CustomPainter`
- Serwer: **Nakama 3.43**, moduł w TypeScript (esbuild do jednego `build/index.js`)
- Baza: **PostgreSQL**, używana tylko przez Nakamę
- Prototyp: zwykły JS w przeglądarce, zasady importowane z `server/src`

## Mapa katalogów

| Ścieżka | Co tu jest |
|---|---|
| `server/src/board.ts` | **Zasady planszy**: wzrost, atak, odcięte kratki, nokaut (źródło prawdy) |
| `server/src/moment.ts` | **Moment**: ocena tapu, rozstrzyganie, harmonogram z ziarna |
| `server/src/frenzy.ts` | **Szał**: kolejność tapów w ticku, wypełnianie kartki i szpica, dogrywka, tempo bota (ADR 0009, 0020) |
| `server/src/combo.ts` | **Combo**: seria PERFECT, mnożnik, plansza A3 (ADR 0019) |
| `server/src/tap.ts` | Walidacja wiadomości: tap Momentu, paczka `{n}` Szału, limity, flaga równego tapowania |
| `server/src/match.ts` | **Mecz autorytatywny**: pętla 10 ticków/s, opcodes, synchronizacja zegara, bot na serwerze |
| `server/src/ranking.ts` | **Ranking punktowy** (ADR 0011): punkty 3/1/0, rodzaj meczu, limit pary na dobę, zapis tablic w `finish` |
| `server/src/hall_of_fame.ts` | **Hall of Fame** (ADR 0024): zapis top 10 roku przy zerowaniu tablic, RPC `get_hall_of_fame` |
| `server/src/profile.ts` | **Profil** (ADR 0012): zasady nicku, awatar, usuwanie konta, hooki logowania |
| `server/src/groups.ts` | **Grupy** (ADR 0014): nazwa, kod, członkowie, następca właściciela, RPC |
| `server/src/friends.ts` | **Znajomi** (ADR 0026): zaproszenia po nicku, przyjęcie, odmowa, blokada, limity, RPC |
| `server/src/room.ts` | **Wyzwanie przez link** (ADR 0029): pokój na 24 godziny, obecność, para, mecz i rewanż, limit nowych pokoi, RPC |
| `server/src/codes.ts` | Kody grup i pokoi: losowanie i sprawdzanie tekstu od gracza |
| `server/src/group_ranking.ts` | **Ranking grupy** (ADR 0014): punkty z meczów w grupie, limit pary, tabela, kasowanie po wyjściu |
| `server/src/tournament.ts` | **Turniej w grupie** (ADR 0015): poczekalnia, drabinka, remisy, nieobecni, awans, sprzątanie po graczu |
| `server/src/energy.ts` | **Energia** (ADR 0017): odnawianie, opłata za szybki mecz, sprawdzenie przy wejściu do kolejki |
| `server/src/purchases.ts` | **Zakupy**: RPC i powiadomienia o zwrotach; zakupy na stałe, „Bez reklam” (ADR 0033) i pakiety stylistyczne (ADR 0036): kto korzysta z zakupu, przeniesienie, zwrot |
| `server/src/entitlements.ts` | Uprawnienia gracza z zakupów na stałe: wiersz na produkt w storage |
| `server/src/group_places.ts` | **Miejsca w grupie** (ADR 0034): pakiety po 6 miejsc, limit grupy i jego samonaprawa, zwrot |
| `server/src/google_purchases.ts` | Wspólna część zakupów: pytanie do Google, limit prób, wiersz zakupu w storage |
| `server/src/cosmetics.ts` | **Kosmetyki** (ADR 0022, 0023, 0025): lista awatarów, emotek, kartek, stylów rysowania i motywów (`PAID_THEMES`), zawartość pakietów (`STYLE_PACKS`, ADR 0036), posiadanie, wybór gracza |
| `server/src/google.ts` | Powiązanie konta z Google i przejście na zapisany profil (ADR 0013) |
| `server/src/main.ts` | Rejestracja meczu, matchmakera, RPC (`create_bot_match`, RPC pokoju, `get_hall_of_fame`, `get_profile`, `update_profile`, `delete_account`, RPC grup), leaderboardów `moment_points`, `frenzy_points` i `combo_points` (zapis tylko serwer, reset co rok) |
| `server/test/` | Testy zasad (`node:test`) |
| `server/run-local.ps1` | Lokalny serwer bez Dockera: przenośny PostgreSQL i Nakama w `.local/` |
| `docker-compose.yml` | To samo w Dockerze |
| `deploy/` | Serwery na VPS: produkcja i testy, Caddy (HTTPS), kopie zapasowe, alarmy, skrypt wdrożenia; opis w `deploy/README.md` |
| `client/lib/game/` | Port zasad w Dart (trening offline) |
| `client/lib/ads/` | Reklamy AdMob: zgoda gracza ([ADR 0018](docs/adr/0018-zgoda-na-reklamy.md)), start SDK i banery w czterech miejscach ([ADR 0016](docs/adr/0016-reklamy-w-czterech-miejscach.md)); prawdziwe tylko w release na Androidzie |
| `client/lib/update/forced_update.dart`, `update_required_screen.dart` | Wymuszona aktualizacja z Google Play ([ADR 0021](docs/adr/0021-wymuszona-aktualizacja.md)): sprawdzanie, blokada gry i jej ekran; tylko release na Androidzie |
| `client/lib/menu_gate.dart` | Czekanie na menu: formularz zgody, blokada aktualizacji i pytanie o raporty awarii pokazują się po jednym i nie w meczu |
| `client/lib/crash/` | Raporty awarii w Crashlytics ([ADR 0027](docs/adr/0027-raporty-awarii-i-statystyki.md)): zgoda i jej okno, start SDK, łapanie błędów, ekran i tryb do raportu; tylko release na Androidzie. Nowy ekran dostaje trasę z `CrashPlace` |
| `client/lib/net/nakama_service.dart` | Logowanie, kolejka z botem po 10 s, synchronizacja zegara, tapy |
| `client/lib/net/server_endpoint.dart` | Porty, TLS i klucz serwera zależnie od adresu |
| `client/lib/net/account.dart` | Sesja REST konta urządzenia i profil (nick, awatar, Google, usuwanie konta) |
| `client/lib/net/google_token.dart` | Pytanie gracza o konto Google (tylko Android) |
| `client/lib/net/device_id.dart` | Trwały identyfikator konta w bezpiecznym magazynie |
| `client/lib/profile_screen.dart` | Ekran profilu: nick, awatar, 6 emotek, kartka i styl rysowania |
| `client/lib/net/ranking.dart` | Odczyt tablic rankingu (top 100, gracz z sąsiadami) i punktów z `RESULT` |
| `client/lib/ranking_screen.dart` | Ekran rankingu: rok, zakładki Moment / Frenzy, top 100, własna pozycja |
| `client/lib/hall_of_fame_screen.dart` | Hall of Fame: mistrzowie lat na tęczowych kartach (`ui/holo_card.dart`) |
| `client/lib/net/purchases.dart`, `purchases/`, `ui/store_card.dart`, `ui/more_places.dart` | Zakupy: RPC, Google Play Billing (`billing.dart`), wspólny stan produktu (`store_item.dart`, na stałe: `permanent_item.dart`), „Bez reklam” (`remove_ads.dart`) i pakiety (`style_pack.dart`) razem w sklepie (`shop_purchases.dart`) oraz miejsca na ekranie grupy (`group_places.dart`) |
| `client/lib/net/energy.dart`, `ui/energy.dart` | Energia: odczyt z serwera, znacznik w menu i kartka ze stanem |
| `client/lib/net/cosmetics.dart`, `cosmetics_choice.dart` | Kosmetyki: ta sama lista co na serwerze, RPC, wybór na urządzeniu i zgranie go z serwerem |
| `client/lib/shop_screen.dart` | Sklep: zakładki Avatars, Emotes, Boards, Pens, Themes ([ADR 0025](docs/adr/0025-motywy-gry.md)) |
| `client/lib/theme_preview_screen.dart` | Podgląd motywu ze sklepu: menu i plansza, bez zapisu ([ADR 0025](docs/adr/0025-motywy-gry.md)) |
| `client/lib/ui/pens.dart`, `ui/board_paper.dart` | Style rysowania kratek i kartki planszy |
| `client/lib/ui/palette.dart` | Paleta motywu (`context.palette`): kolory interfejsu, gracza i rywala ([ADR 0025](docs/adr/0025-motywy-gry.md)) |
| `client/lib/ui/materials.dart` | Materiał motywu (`palette.material`): okna, podkłady awatarów, wypełnienia, kreska, duży napis, ikony; deski, tabliczka i kreda ([ADR 0025](docs/adr/0025-motywy-gry.md)) |
| `client/lib/ui/surface.dart` | Tło ekranu zależne od motywu (zeszyt, tablica, deski, mur) ([ADR 0025](docs/adr/0025-motywy-gry.md)) |
| `client/lib/net/groups.dart`, `friends.dart` | RPC grup i znajomych |
| `client/lib/groups_screen.dart`, `group_screen.dart` | Lista grup ze znajomymi i ekran grupy; kartki z pytaniami w `ui/group_notes.dart` i `ui/friend_notes.dart` |
| `client/lib/tournament_screen.dart`, `net/tournament.dart` | Turniej: poczekalnia, drabinka odświeżana co 2 s, samo wejście do swojego meczu; rysunek drabinki w `ui/bracket.dart` |
| `client/lib/room_screen.dart`, `net/rooms.dart` | Wyzwanie ([ADR 0029](docs/adr/0029-wyzwanie-przez-link.md)): wysłanie linku, wejście kodem, pokój odpytywany co 2 s, samo wejście do meczu i rewanż |
| `client/lib/room_links.dart` | Linki `/c/<kod>` odebrane przez Fluttera; czekają na koniec meczu. Intent-filter tylko w `android/app/src/release/` |
| `client/lib/online_screen.dart` | Ekran meczu online (stan tylko z serwera) |
| `client/lib/training_screen.dart` | Trening offline z botem w telefonie |
| `client/lib/frenzy_training_screen.dart` | Trening offline w trybie Szał |
| `client/lib/ui/tutorial_note.dart` | Karteczki samouczka i pauza meczu z botem; postęp w `feedback/settings.dart` ([ADR 0028](docs/adr/0028-samouczek-dwa-mecze-z-botem.md)) |
| `client/lib/ui/board_view.dart` | Plansza (obrócona tak, by własna baza była na dole) |
| `client/lib/ui/tap_button.dart` | Okrąg Momentu (przycisk TAP) |
| `client/tool/online_smoke.dart` | Dwóch klientów bez ekranu gra przez serwer |
| `client/tool/room_smoke.dart` | Pokój wyzwania na żywym serwerze: para, brak rywala, rewanż, blokada, limit, usunięcie konta |
| `client/tool/profile_smoke.dart` | Profil na żywym serwerze: nick, próby ominięcia RPC, usunięcie konta |
| `client/tool/friends_smoke.dart` | Znajomi na żywym serwerze: zaproszenia, blokada, limity przy żądaniach naraz, dodanie do grupy, próby ominięcia RPC |
| `client/tool/groups_smoke.dart` | Grupy na żywym serwerze: role, limity przy równoległych wejściach, próby ominięcia RPC |
| `client/tool/tournament_smoke.dart` | Turnieje na żywym serwerze: 10 graczy oraz remisy i nieobecny (do 2,5 min) |
| `prototype/` | Prototyp w przeglądarce (`match.js`, `frenzy.js`, `template.html`, `build.mjs`) |
| `docs/` | Koncepcja, architektura, monetyzacja, roadmapa, konkurencja |
| `docs/WYDANIE.md`, `docs/opisy-play/` | Proces wydania Android i opisy wersji do Google Play |
| `tools/` | `version.py` (wersja w `pubspec.yaml`, changelog), `play_upload.py` (test wewnętrzny), `drive_upload.py` (debug APK na Dysk Google), `upload_key.ps1` (klucz wysyłania i jego sekrety), testy narzędzi |
| `.github/workflows/` | `ci.yml` (testy), `prepare-release.yml`, `tag-release.yml`, `release.yml` (AAB, Google Play), `debug-apk.yml` (debug APK na żądanie) |
| `docs/adr/` | Decyzje (ADR) |
| `docs/PRACA-Z-AI.md` | Który skill kiedy |
| `.claude/` | Reguły routingu agentów, agenci, skille |
| `.cursor/` | Reguły Cursora i Bugbota, odsyłają do `CLAUDE.md` |
| `.local/` | Pobrane binaria serwera i dane bazy (poza gitem) |

## Gdzie szukać mechanik

- **Wybór kratki, nokaut:** `server/src/board.ts` (i `client/lib/game/board.dart`)
- **Ocena tapu, siła, Finał:** `server/src/moment.ts`, przebieg w `match.ts` (`loopMoment`)
- **Szał:** `server/src/frenzy.ts` (i `client/lib/game/frenzy.dart`), przebieg w `match.ts` (`loopFrenzy`), limity w `tap.ts`
- **Combo:** `server/src/combo.ts`, przebieg w `match.ts` (tryb `combo`), zasady w `docs/01-koncepcja.md` (sekcja Tryb Combo)
- **Protokół klient–serwer:** opcodes w `match.ts` (`OP`) i `client/lib/net/nakama_service.dart` (`Op`), opis w `docs/02-architektura.md`
- **Ranking:** `server/src/ranking.ts`, wywołanie w `finish` w `match.ts`, tablice w `main.ts`; klient: `client/lib/net/ranking.dart` i `ranking_screen.dart`
- **Bot:** serwer w `match.ts` (`botSigmaMs`, `announce`; w Szale `botTapsPerS`), offline w `training_screen.dart` i `game/frenzy.dart`, prototyp w `prototype/match.js` i `prototype/frenzy.js`

## Testy i weryfikacja

```bash
cd server && npm test && npm run build
cd client && flutter analyze && flutter test
node prototype/build.mjs && node --test prototype/match.test.mjs
```

Mecz online (serwer musi działać):

```powershell
powershell -File server/run-local.ps1
```

```bash
cd client && dart run tool/online_smoke.dart
```

## Twarde reguły (skrót)

1. Serwer liczy wszystko; klient wysyła tylko `{momentId, at}`, a w Szale `{n}`.
2. Zasady zmieniasz w `server/src`, a w tej samej zmianie port w Dart, testy i dokumentację.
3. Handlery Nakamy to nazwane funkcje najwyższego poziomu.
4. Bez sekretów w repo; w kliencie tylko publiczny klucz serwera.
5. Jedna spójna zmiana na gałąź, PR po polsku, merge do `main` robi właściciel.
6. Przed „gotowe” uruchamiasz kroki dotknięte zmianą (tabela w `CLAUDE.md`).
