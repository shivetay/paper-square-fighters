# Paper Square Fighters

Mobilna gra 1v1 na iOS i Androida. Kartka w kratkę, dwóch graczy, jeden przycisk. Kratki same rosną w stronę przeciwnika, a w kluczowych momentach każdy gracz oddaje **jeden precyzyjny tap**. Kto trafi lepiej, ten wypycha front i zalewa bazę rywala. Mecz trwa 30–40 sekund.

Bez ulepszeń, bez power-upów, bez pay-to-win. Liczy się tylko wyczucie chwili.

Obok jest alternatywny tryb **Szał**: ciągłe tapowanie, gracze wypełniają kartkę, a potem przepychają szpicę na środku ([ADR 0009](docs/adr/0009-tryb-szal-ciagle-tapowanie.md), [ADR 0020](docs/adr/0020-szal-wypelnianie-i-szpica.md)). Trzeci tryb, **Combo**, to Moment na większej kartce, w którym kolejne PERFECT-y z rzędu mają siłę ×1, ×2, ×4, ×8 ([ADR 0019](docs/adr/0019-tryb-combo.md)).

## Jak to wygląda

```
┌───────────────────┐
│ · · · · B · · · · │  ← baza gracza B (góra)
│ · · · · ▒ · · · · │
│ · · · · · · · · · │
│ · · · · · · · · · │
│ · · · · █ · · · · │
│ · · · █ █ █ · · · │
│ · · · · A · · · · │  ← baza gracza A (dół)
│              (◯TAP)│ ← okrąg zaciska się na przycisku: tapnij w punkt
└───────────────────┘
```

Odliczanie 3, 2, 1, START! Teren obu graczy rośnie sam. Co kilka sekund przychodzi **Moment**: wokół przycisku zaciska się okrąg i trzeba tapnąć dokładnie wtedy, gdy dotknie przycisku. Lepsze trafienie (PERFEKT, DOBRZE, OK) wygrywa Moment i zamalowuje kilka kratek naraz. Gdy twoje kratki otoczą bazę przeciwnika, wygrywasz przez nokaut.

## Dokumentacja

| Dokument | Zawartość |
|---|---|
| [01 Koncepcja i zasady](docs/01-koncepcja.md) | Tryby Moment (v1), Szał i Combo, plansza, ocena tapu, warunki zwycięstwa |
| [02 Architektura](docs/02-architektura.md) | Flutter + Nakama, mecz liczony na serwerze, synchronizacja zegara, antycheat, ranking, wyzwania |
| [03 Monetyzacja](docs/03-monetyzacja.md) | Kosmetyki, edytor kolorów, awatary, jakie reklamy i gdzie, ceny |
| [04 Roadmapa](docs/04-roadmapa.md) | Etapy od prototypu do wydania w sklepach |
| [05 Konkurencja](docs/05-konkurencja.md) | Podobne gry i czym się różnimy |
| [Wydanie](docs/WYDANIE.md) | Debug APK do testów, AAB na test wewnętrzny Google Play, konfiguracja kluczy |

## Struktura repozytorium

```
prototype/   grywalny prototyp w przeglądarce
client/   aplikacja Flutter (iOS, Android)
server/   moduł gry dla Nakamy (TypeScript): logika meczu, ranking
docs/     dokumentacja projektowa
tools/    wersja, changelog i wgrywanie do Google Play (Python)
.github/  CI i wydania (GitHub Actions)
docker-compose.yml   lokalny serwer Nakama + PostgreSQL
```

## Prototyp w przeglądarce (gracz vs bot)

Otwórz `prototype/index.html`. Nic nie trzeba instalować. Zasady pochodzą z `server/src`, więc po zmianie kodu trzeba przebudować plik:

```bash
node prototype/build.mjs
node --test prototype/match.test.mjs
```

## Szybki start (serwer lokalnie)

Bez Dockera (Windows): skrypt pobiera przenośny PostgreSQL i Nakamę do `.local/`, buduje moduł gry i uruchamia serwer.

```powershell
powershell -File server/run-local.ps1
```

Z Dockerem:

```bash
cd server && npm install && npm run build
cd .. && docker compose up
```

Konsola Nakamy: http://localhost:7351 (admin / password, tylko lokalnie).

## Szybki start (klient)

```bash
cd client
flutter pub get
flutter run                 # telefon lub emulator Androida (serwer pod 10.0.2.2)
flutter run -d chrome       # przeglądarka, do szybkich testów
```

Na telefonie w tej samej sieci wpisz w ustawieniach adres IP komputera z serwerem (pole jest tylko
w buildzie debug) albo uruchom `flutter run --dart-define=NAKAMA_HOST=192.168.x.x`.

Menu ma szybki mecz (kolejka, po 10 s bot na serwerze) i grę z botem offline (3 poziomy,
wybierane twarzą bota). Test meczu online bez ekranu: `dart run tool/online_smoke.dart` w `client/`.

## Status

Etap 1: grywalny prototyp. Działa mecz online przez Nakamę (gracz vs gracz i gracz vs bot na serwerze), trening offline we Flutterze i prototyp w przeglądarce. Plansza 13×18 w proporcjach A4. Ekran główny ma wygląd zeszytu (kratka, margines, odręczny font Patrick Hand) i pasek gracza z punktami rankingu, ustawieniami i rysowanym awatarem. Konto urządzenia jest trwałe: losowy nick na start, zmiana nicku raz na 7 dni i awatar w profilu, usuwanie konta w ustawieniach ([ADR 0012](docs/adr/0012-nick-awatar-i-usuwanie-konta.md)). Na Androidzie profil można powiązać z Google i odzyskać na nowym telefonie ([ADR 0013](docs/adr/0013-powiazanie-konta-z-google.md)); działa w debug APK z serwerem testowym, na produkcji ruszy po pierwszym wgraniu AAB do sklepu. Ekran meczu pokazuje awatary obu stron, twarz bota zależną od poziomu i emotki z gotowej listy; w meczu online rywal widzi awatar i emotki gracza (najwyżej 3 na 10 s). Szybki mecz z człowiekiem zaczyna się potwierdzeniem gotowości (5 s, bez potwierdzenia mecz przepada bez wyniku, [ADR 0006](docs/adr/0006-potwierdzenie-gotowosci-przed-meczem.md)); szukanie rywala, odliczanie i wynik po meczu są na wydartych kartkach. Po utracie zasięgu aplikacja sama wraca do meczu, na co serwer daje 10 s ([ADR 0031](docs/adr/0031-powrot-do-meczu.md)); do sprawdzenia na telefonie. Plansza meczu to kratka zeszytu na całym ekranie: kratki kreskowane długopisem dopisują się na oczach gracza, a przejęte najpierw znikają pod gumką. Wydania Android gotowe: tag `vX.Y.Z` buduje debug APK do testów i wgrywa AAB na test wewnętrzny Google Play ([docs/WYDANIE.md](docs/WYDANIE.md)); CI sprawdza serwer, klienta i prototyp przy każdym PR. Tryb Szał (ciągłe tapowanie, wypełnianie kartki i szpica, [ADR 0009](docs/adr/0009-tryb-szal-ciagle-tapowanie.md), [ADR 0020](docs/adr/0020-szal-wypelnianie-i-szpica.md)) działa online, z botem na serwerze, w treningu offline i w prototypie: przełącznik „Moment / Szał” w menu, 30 s walki, dogrywka 15 s tylko przy remisie, limit 12 tapów/s na serwerze. Ranking punktowy ([ADR 0011](docs/adr/0011-ranking-punktowy-roczny.md)) działa: osobne tablice Momentu i Szału (3 pkt za wygraną, 1 za remis, tylko mecze z matchmakera, najwyżej 3 punktowane mecze pary na dobę), zerowane o północy z 31.12 na 01.01 (pierwszy raz na koniec 2027, [ADR 0035](docs/adr/0035-ranking-bez-zerowania-2026.md)), ekran rankingu z top 100 i własną pozycją oraz punkty na kartce wyniku. Gracze zakładają grupy i wchodzą do nich kodem (10 miejsc, do 5 grup, [ADR 0014](docs/adr/0014-grupy-graczy.md)); grupa ma własną tabelę wyników i turniej pucharowy na żywo dla 3–10 graczy ([ADR 0015](docs/adr/0015-turniej-w-grupie.md)), a wyzwania 1 na 1 w grupie są w planie. W zakładce Groups gracz zaprasza znajomych po nicku, widzi ich listę i dodaje ich do grup ([ADR 0026](docs/adr/0026-znajomi.md)); liczbę zaproszeń pokazuje przycisk w menu. Interfejs gry i prototyp są tylko po angielsku ([ADR 0010](docs/adr/0010-interfejs-tylko-po-angielsku.md)). Dźwięk i wibracje: efekty syntetyczne z `tools/sounds.py` (tap, tap Szału, PERFECT!, zamalowanie kratek, odliczanie, START, wynik meczu), mocna podwójna wibracja za PERFECT!, przełączniki „Sound” i „Vibration” w ustawieniach zapisane na urządzeniu. Serwer produkcyjny i testowy działają na VPS po HTTPS ([deploy/README.md](deploy/README.md)); produkcja ma nocne szyfrowane kopie poza VPS ([ADR 0030](docs/adr/0030-kopie-zapasowe.md)). Domena gry to `paperfighters.com`: działają pod nią strona z polityką prywatności i oba serwery. Reklamy AdMob bez nagród mają cztery stałe miejsca (menu, profil, szukanie rywala, pod kartką wyniku) i nie blokują ekranu; na Androidzie release ma prawdziwe reklamy, a debug testowe, iOS czeka ([ADR 0016](docs/adr/0016-reklamy-w-czterech-miejscach.md)). Przed startem reklam gra zbiera zgodę gracza, a polityka prywatności, regulamin i zmiana zgody są w ustawieniach ([ADR 0018](docs/adr/0018-zgoda-na-reklamy.md)). Szybki mecz z człowiekiem kosztuje 1 z 25 energii, która wraca co 20 minut; stan pokazuje znacznik przy awatarze ([ADR 0017](docs/adr/0017-energia.md)). Limit działa na razie tylko na serwerze lokalnym, a reklama i zakup energii są w planie. Tryb Combo (serie PERFECT z mnożnikiem, plansza A3, [ADR 0019](docs/adr/0019-tryb-combo.md)) działa online, z botem na serwerze, w treningu offline, w grupach i turniejach oraz w prototypie; ma własną tablicę punktów. Do sprawdzenia na telefonie: czytelność mniejszych kratek i płynność. Na Androidzie wersja ze sklepu wymusza aktualizację do najnowszej dostępnej dla gracza ([ADR 0021](docs/adr/0021-wymuszona-aktualizacja.md)); do sprawdzenia na teście wewnętrznym. Menu ma sklep z awatarami, emotkami, kartkami planszy i stylami rysowania kratek ([ADR 0022](docs/adr/0022-sklep-z-kosmetykami.md), [ADR 0023](docs/adr/0023-plansze-i-style-rysowania.md)): 4 awatary, 7 emotek, kratka i długopis są darmowe, a reszta ma podpis „Coming soon”. Zakupy „Bez reklam” ([ADR 0033](docs/adr/0033-zakup-bez-reklam.md)), 6 miejsc na stałe w grupie ([ADR 0034](docs/adr/0034-dodatkowe-miejsca-w-grupie.md)) i pakiety stylistyczne w sklepie ([ADR 0036](docs/adr/0036-pakiety-stylistyczne.md): awatary, emotki, kartki, style rysowania i motywy) na Androidzie są gotowe w kodzie, ale wyłączone do czasu konfiguracji Google Play na serwerze ([deploy/README.md](deploy/README.md)); do sprawdzenia na telefonie. Sklep ma też motywy gry ([ADR 0025](docs/adr/0025-motywy-gry.md)): Notebook (darmowy, domyślny), Chalkboard, Wood i Brick wall (płatne). Motyw zmienia materiał całej gry: okna, awatary i rysunki (w Wood deski i wyryte rysunki, w Chalkboard i Brick wall tabliczki w drewnianej ramce i kreda), a kartki planszy działają tylko w Notebooku. Awatary i emotki do motywów to następna zmiana. Do sprawdzenia na telefonie: płynność i ikony paska systemowego w płatnych motywach. Sześć emotek na mecz gracz wybiera w profilu; posiadanie sprawdza serwer. Nowy gracz ma samouczek ([ADR 0028](docs/adr/0028-samouczek-dwa-mecze-z-botem.md)): dwa pierwsze szybkie mecze są z łatwym botem w telefonie, a karteczki tłumaczą zasady w trakcie gry; do sprawdzenia z graczami. Wersja ze sklepu na Androida wysyła za zgodą gracza raporty awarii do Firebase Crashlytics ([ADR 0027](docs/adr/0027-raporty-awarii-i-statystyki.md)): pyta raz, po pierwszym meczu, a w ustawieniach jest przełącznik „Crash reports”; do sprawdzenia na teście wewnętrznym. Wyzwanie znajomego przez link ([ADR 0029](docs/adr/0029-wyzwanie-przez-link.md)) działa na serwerze i w aplikacji: pokój z kodem na 24 godziny, mecz bez punktów i energii, rewanż; strona `paperfighters.com/c/<kod>` i `assetlinks.json` działają na produkcji; do sprawdzenia w wersji z Google Play: otwieranie gry z linku. Do zrobienia w etapie 1: docelowe dźwięki zamiast syntetycznych, testy z graczami (patrz [roadmapa](docs/04-roadmapa.md)).
