# Reguły pracy z AI: Paper Square Fighters

Ten plik czyta agent AI (Claude Code, Cursor i inne) na początku każdej sesji. Opis gry i instrukcja
uruchomienia są w `README.md`, mapa kodu w `AGENTS.md`. Tu są zasady, których agent ma się trzymać.

## Projekt w skrócie

- Mobilna gra 1v1 (iOS i Android). Kartka w kratkę 13×18 (w Combo 19×26), teren rośnie sam, a w Momentach gracz
  oddaje jeden precyzyjny tap. Mecz trwa 30–40 s. Zasady: `docs/01-koncepcja.md`.
- **Klient: Flutter (Dart)** w `client/`, rysowanie przez `CustomPainter`, bez silnika gier.
- **Serwer: Nakama 3.43** z modułem TypeScript w `server/`. Mecz jest autorytatywny: serwer liczy
  wzrost, ocenia tapy i decyduje o wyniku. Baza: PostgreSQL używany wyłącznie przez Nakamę.
- **Prototyp w przeglądarce** w `prototype/` korzysta z tych samych zasad co serwer (`server/src`).
- Wersji Fluttera, Nakamy ani nowych zależności nie zmieniasz bez zgody właściciela.

## Zasady nadrzędne

1. **Serwer jest jedynym źródłem prawdy.** Klient wysyła tylko tap z czasem w zegarze serwera
   (`{momentId, at}`), a w trybie Szał tylko liczbę tapów z ostatnich 100 ms (`{n}`). Nie wybiera
   kratki, nie zgłasza wyniku, nie ustawia rankingu.
   Szczegóły: `docs/02-architektura.md` i skill `pvp-anti-cheat`.
2. **Zasady gry mają jedno źródło: `server/src/board.ts`, `moment.ts`, `frenzy.ts` (Szał) i `combo.ts` (Combo).** Port w Dart
   (`client/lib/game/`) służy tylko treningowi offline i musi dawać te same wyniki. Zmieniasz zasady
   w TS, a w tej samej zmianie poprawiasz port w Dart, testy po obu stronach i `docs/01-koncepcja.md`.
   Prototyp bierze zasady z TS sam, wystarczy przebudować go (`node prototype/build.mjs`).
3. **Determinizm.** Harmonogram Momentów i plansza wynikają z ziarna meczu i tapów. Losowość
   w zasadach idzie przez `rng(seed)` z `moment.ts`, nie przez `Math.random()`. Wyjątek: precyzja
   bota i wybór ziarna w `matchInit`.
4. **Uczciwość gry.** Bez ulepszeń, power-upów i przewagi w meczu za pieniądze. Monetyzacja to tylko
   kosmetyki, reklamy (`docs/03-monetyzacja.md`) i energia z dziennym limitem dokupowania
   ([ADR 0017](docs/adr/0017-energia.md)). Mecze z botem nie wpływają na ranking.
5. **Pracuj etapami** z `docs/04-roadmapa.md`. Jeden etap albo jedna poprawka to jedna spójna zmiana.
   Po etapie zaktualizuj sekcję „Status” w `README.md`. Nie zaczynaj kolejnego etapu bez zgody.

## Styl kodu

- **Nazwy w kodzie i teksty w UI po angielsku, komentarze po polsku.** Gra ma tylko angielski interfejs,
  bez systemu tłumaczeń ([ADR 0010](docs/adr/0010-interfejs-tylko-po-angielsku.md)).
- **TypeScript (serwer):** `strict`, bez `any` poza parsowaniem danych od klienta (tam od razu
  walidujesz). Nakama w JS wymaga, by każdy rejestrowany handler (mecz, RPC, hooki) był **nazwaną
  funkcją najwyższego poziomu**. Funkcja strzałkowa przekazana w `registerRpc` czy
  `registerMatchmakerMatched` kończy się błędem przy starcie serwera.
- **Dart (klient):** zero ostrzeżeń w `flutter analyze` (informacje o przestarzałym `material.dart`
  zostają do osobnej migracji). Rysowanie w `client/lib/ui/`, sieć w `client/lib/net/`, ekrany
  w `client/lib/*_screen.dart`.
- **Pomiar tapu:** tap łapiesz w `Listener.onPointerDown`, nie w `GestureDetector.onTap`, bo gest
  czeka na rozstrzygnięcie i dokłada opóźnienie. Precyzja oceny to dziesiątki milisekund.
- **Martwy kod usuwasz zawsze, w tej samej zmianie**, razem z wywołaniami, komentarzami i testami.
  Nie zostawiasz kodu zakomentowanego ani za flagą. Martwy kod spoza zakresu zmiany wymieniasz
  w opisie PR i usuwasz osobnym PR-em.

## Wydajność i odczucia na telefonie

- Docelowo 60 FPS. Ekran meczu odświeża się co klatkę (`Ticker`), więc nie twórz w `build()`
  i `paint()` niczego ciężkiego.
- Każdy tap ma natychmiastową odpowiedź w kliencie (wibracja, dźwięk), ale ocena i kolor kratek
  przychodzą z serwera.
- Cele dotyku mają co najmniej 48×48 dp. Przycisk TAP nie stoi przy krawędzi ekranu (gesty systemowe).

## Weryfikacja przed zgłoszeniem „gotowe”

Uruchamiasz tylko to, na co diff może wpłynąć. CI (`.github/workflows/ci.yml`) jest siatką
bezpieczeństwa, nie zastępuje lokalnego sprawdzenia.

| Diff dotyka | Co uruchomić |
|---|---|
| Tylko `*.md`, `docs/`, `.claude/`, `.cursor/` | Nic |
| `server/src/board.ts`, `moment.ts`, `frenzy.ts`, `combo.ts` (zasady) | `cd server && npm test`, `flutter test` w `client/`, `node prototype/build.mjs` i `node --test prototype/match.test.mjs` |
| `server/src/match.ts`, `main.ts` (mecz, RPC) | `npm test` i `npm run build`, restart serwera (`server/run-local.ps1`), potem `dart run tool/online_smoke.dart` w `client/` |
| `client/lib/net/` | `flutter analyze`, `flutter test`, `dart run tool/online_smoke.dart` przy działającym serwerze |
| `client/lib/` (ekrany, rysowanie) | `flutter analyze`, `flutter test` i zrzut ekranu (`flutter build web` i podgląd albo emulator) |
| `prototype/` | `node prototype/build.mjs`, `node --test prototype/match.test.mjs` |
| `tools/`, `.github/workflows/`, `client/android/` | `python -m unittest discover -s tools -p "test_*.py"`, `python tools/version.py check`; przy `client/android/` także `flutter build apk --debug` |

W podsumowaniu i w PR piszesz, co uruchomiłeś, a co pominąłeś i dlaczego. Gdy czegoś nie dało się
uruchomić (brak serwera, Fluttera, telefonu), piszesz to wprost i nie twierdzisz, że działa.
Czego nie da się sprawdzić bez telefonu (odczucie tapu, wibracja, FPS), zostaje do ręcznego testu
właściciela.

## Git i współpraca

- **Gałęzie:** `<typ>/<krótki-opis>`, małymi literami w kebab-case, bez polskich znaków. Typ to
  `feat`, `fix`, `ci`, `docs`, `chore`, `refactor` albo `test`. Losowe nazwy są zakazane: gdy sesja
  dostała taką gałąź, utwórz opisową od aktualnego `main`.
- **Commity po polsku**, w trybie rozkazującym, małe i logiczne.
- **PR po polsku**: tytuł krótko, z perspektywy gracza albo procesu, bez prefiksu typu. Opis: co,
  dlaczego, jak sprawdzone, czego nie dało się sprawdzić, link do issue (`Closes #N` tylko wtedy,
  gdy merge faktycznie domyka issue).
- **Powiązane zmiany odbijasz od niescalonej gałęzi**, na której się opierają, a PR kierujesz do
  tej gałęzi. Stos scala się od góry. Zmiany z bazy wciągasz merge'em, nie rebase'em.
- **Merge do `main` robi wyłącznie właściciel.** Agent nie merguje, nie pushuje na `main`, nie tworzy
  tagów i nie zamyka issues, których kod nie trafił na `main`.
- **Najpierw zapytaj**, gdy chodzi o: zasady i balans gry (progi ocen, siła, tempo, rozmiar planszy),
  kolejność etapów, nowe zależności, zmianę wersji Fluttera lub Nakamy, uprawnienia aplikacji,
  usługi zewnętrzne (reklamy, analityka, push, logowanie) i hosting.
- **Niejasne się grilluje.** Przy tickecie, niejasnej prośbie i przed decyzją projektową uruchom
  skill `grilling`: sam ustal fakty (issue, kod, `docs/`, ADR-y), pytaj w rundach z rekomendacją
  i nie pisz kodu przed potwierdzeniem. Decyzje trudne do odwrócenia idą do ADR-a (skill `adr`,
  `docs/adr/`). Mapa przepływu: `docs/PRACA-Z-AI.md`.

## Bezpieczeństwo

Klient (telefon gracza) nie jest zaufany. Szczegóły w skillach `pvp-anti-cheat`, `user-data-privacy`
i `security-review`; wczytaj je przy każdej pracy, której dotyczą.

- Nigdy nie commituj sekretów: kluczy serwera Nakamy innych niż lokalny `defaultkey`, klucza HTTP
  runtime, hasła konsoli, haseł bazy, keystore'ów, `.env`. Nie wklejaj ich do PR, issue ani komentarzy.
- W kliencie jest tylko publiczny klucz serwera (`serverKey`). Klucz HTTP runtime i konsola admina
  nigdy nie trafiają do aplikacji.
- Każda wiadomość od klienta (opcode, RPC) jest walidowana na serwerze: typy, zakresy, jeden tap na
  Moment, wiarygodność czasu tapu, limit częstotliwości.
- Ranking i leaderboardy zapisuje tylko serwer, nigdy RPC z wynikiem podanym przez klienta.
- Bez danych osobowych, tokenów sesji i całych wiadomości od klienta w logach serwera i klienta.
- Domyślne hasła z `docker-compose.yml` i `server/run-local.ps1` służą tylko do pracy lokalnej.
  Wdrożenie dostaje własne, poza repozytorium.

## Review

Każde review (Twojego PR przed zgłoszeniem i cudzego) zaczyna się od bezpieczeństwa według skilla
`security-review`, potem poprawność, zgodność zasad TS i Dart, testy, na końcu styl. Cursor dostaje
te same zasady przez `.cursor/rules/paper-square-fighters.mdc` i `.cursor/BUGBOT.md`, które tylko
odsyłają tutaj i do skilli.

- Uwagi oznaczasz wagą: 🔴 krytyczne (blokuje merge), 🟠 ważne (poprawić przed merge), 🟡 drobne.
  Sekret w repo, wynik albo ranking ustawiany przez klienta, wybór kratki przez klienta i brak
  walidacji tapu na serwerze to zawsze 🔴.
- Każdą uwagę 🔴/🟠 opisujesz konkretnie: plik i linia, scenariusz nadużycia, propozycja poprawki.
- PR, który dotyka `server/`, `client/lib/net/`, logowania albo konfiguracji serwera, ma w opisie
  sekcję „Bezpieczeństwo”: co klient może, a czego nie, i jak to sprawdzono.

## Skille AI

Skille są w `.claude/skills/`. Claude Code wczytuje je sam, gdy pasują do zadania. Własne skille
przeniesiono z projektu Castle Defender i dostosowano do Fluttera i Nakamy. Skille z
[gamedev-skills/awesome-gamedev-agent-skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills)
(Apache-2.0, commit `c6ca6c4`, licencja i NOTICE obok) są skopiowane bez zmian; przykłady z Godota
traktuj jako ilustrację zasad, nie jako kod do przeniesienia.

| Skill | Do czego tutaj |
|---|---|
| `grilling`, `/grill-me` | Wywiad w rundach z rekomendacją przed pracą: ticket, niejasna prośba, decyzja projektowa |
| `adr` | Zapis decyzji w `docs/adr/NNNN-tytul.md` i poprawka dotkniętych `docs/0X-*.md` |
| `implement` | Issue → grillowanie → gałąź → TDD → sprawdzenia → review → PR |
| `tdd` | Pętla red → green: `server/test`, `client/test`, te same przypadki w TS i Dart, determinizm z ziarna |
| `/to-spec`, `/to-tickets` | Rozmowa → specyfikacja w issue → pionowe tickety z „Blokowane przez” |
| `/handoff`, `writing-for-agents` | Przekazanie sesji; pisanie skilli i `CLAUDE.md` |
| `security-review` | Lista kontrolna review z wagami 🔴/🟠/🟡: pętla meczu, opcodes, RPC, ranking, klucze Nakamy, logi |
| `pvp-anti-cheat` | Uczciwe 1v1: tylko `{momentId, at}` (w Szale `{n}`), jeden tap na Moment, limit 12 tapów/s w Szale, okno RTT, flagi nieludzkiej precyzji, bot bez rankingu |
| `user-data-privacy` | Konta, nick, RODO i usuwanie konta, logi bez danych osobowych, zgoda na reklamy, sekrety |
| `game-ui-ux` (upstream, EN) | Układ ekranów na telefonie: safe area, skalowanie, kontrast, kolor nie jako jedyny sygnał |
| `performance-optimization` (upstream, EN) | Budżet klatki: zmierz, znajdź wąskie gardło, napraw, zmierz ponownie; throttling na telefonie |

Zasady:

- Gdy skill jest sprzeczny z tym plikiem, wygrywa `CLAUDE.md`.
- Własne skille zmieniasz jak zwykły kod: osobny PR i opis zmiany. Skille z upstreamu aktualizujesz,
  kopiując nowe wersje i podając w commicie nowy hash.
