# ADR 0005: Wydania Android przez GitHub Actions na test wewnętrzny Google Play

- **Status:** proponowany
- **Data:** 2026-12-21
- **Issue:** brak

## Kontekst

Etap 4 roadmapy zakłada test zamknięty w Google Play, a testerzy potrzebują wersji wcześniej. Castle
Defender ma sprawdzony proces: PR „Wydanie X.Y.Z”, tag, debug APK i podpisany AAB wgrywany przez API na test
wewnętrzny. Ta gra ma klienta we Flutterze zamiast Godota. iOS na razie pomijamy.

## Decyzja

1. Wersja żyje w `client/pubspec.yaml` (`X.Y.Z+N`), versionCode `N = MAJOR*10000 + MINOR*100 + PATCH`
   (MINOR i PATCH < 100). Changelog generuje się ze scalonych PR-ów (`tools/changelog.py`, `tools/version.py`).
2. Tag `vX.Y.Z` uruchamia `release.yml`: testy z `ci.yml`, GitHub Release z opisem, AAB podpisany
   kluczem wysyłania i wgrany na test wewnętrzny. Debug APK powstaje tylko na żądanie, w osobnym
   `debug-apk.yml` (zmiana z 2026-12-23; wcześniej budował go każdy tag i dołączał do Release).
3. Debug APK ma identyfikator z sufiksem `.debug` i własną nazwę, więc stoi obok wersji ze sklepu.
4. Play App Signing: Google trzyma klucz aplikacji, CI ma tylko klucz wysyłania (sekrety repozytorium).
5. Konto usługi CI publikuje tylko na ścieżki testowe. Nie ma klucza: GitHub loguje się krótkim tokenem,
   a Google wpuszcza tylko przebiegi z tagu w tym repozytorium. Promocję na test zamknięty i produkcję robi właściciel w Play Console.
6. Adres serwera wchodzi do buildu przez `--dart-define=NAKAMA_HOST` ze zmiennych repozytorium:
   `NAKAMA_HOST_TEST` dla debug APK, `NAKAMA_HOST` dla AAB.

## Rozważane opcje

- **GitHub Actions + Android Publisher API** (wybrana): ten sam proces i te same narzędzia co w Castle
  Defender, bez nowych zależności w aplikacji.
- **fastlane supply**: odrzucony. Dodatkowy Ruby w CI, a skrypt Pythona już działa w drugiej grze.
- **Ręczne wgrywanie AAB**: zostaje tylko dla pierwszej wersji, której API nie przyjmie.

## Konsekwencje

- Każdy versionCode Google Play przyjmuje raz, więc wersję podbija się przed każdym wgraniem.
- Debug APK jest wolniejszy niż release. Odczucie tapu i FPS testujemy na wersji z testu wewnętrznego.
- Publiczny serwer testowy wymaga TLS i własnego klucza serwera w kliencie. To osobna zmiana.
- Powstaje CI (`ci.yml`) i sprawdza to samo co tabela „Weryfikacja” w `CLAUDE.md`.

## Dotknięte dokumenty

- `docs/WYDANIE.md`: przebieg wydania i jednorazowa konfiguracja.
- `docs/04-roadmapa.md`: etap 4, test wewnętrzny Google Play gotowy wcześniej.
- `README.md`, `AGENTS.md`, `CLAUDE.md`: odnośniki do procesu i CI.
