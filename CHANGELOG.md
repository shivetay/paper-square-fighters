# Changelog

Wszystkie istotne zmiany w grze. Format według [Keep a Changelog](https://keepachangelog.com/pl/1.1.0/),
wersje według [SemVer](https://semver.org/lang/pl/). Przed 1.0.0 wersje mają postać `0.x.y`, a numer
kolejnego wydania wybiera właściciel.

Sekcje wydań generują się ze scalonych PR-ów (`tools/changelog.py`): jeden PR to jeden wpis z tytułu PR,
a podsekcję (Dodane, Zmienione, Naprawione, Usunięte) wybiera prefiks gałęzi albo etykieta. Sekcja
„Nieopublikowane” zostaje na ręczne wyjątki. Jak wydać: [docs/WYDANIE.md](docs/WYDANIE.md).

## [Nieopublikowane]

## [0.2.0] - 2026-12-23

### Dodane

- Gra wymaga najnowszej wersji z Google Play (#98)
- Udane combo widać na ekranie: błysk i kartonik z mnożnikiem (#100)
- Sklep z awatarami, emotkami i planszami (#38) (#97)
- Rywal widzi Twój awatar i emotki (#38) (#99)

## [0.1.0] - 2026-12-23

### Dodane

- Grywalny prototyp: Flutter i Nakama, mecz online i z botem (#51)
- Awatary graczy, szybkie wiadomości i twarze bota na ekranie meczu (#57)
- Odliczanie 3, 2, 1, START! narysowane długopisem (#58)
- Trafienie w Momencie poszerza front zamiast wbijać linię (#63)
- Plansza narysowana długopisem w zeszycie na całym ekranie (#62)
- Tryb Szał: ciągłe tapowanie online, w treningu i w prototypie (#66)
- Gra cała po angielsku (#68)
- Trwałe konto, nick i awatar gracza, usuwanie konta (#13) (#72)
- Gra online przez internet: serwer produkcyjny i testowy po HTTPS (#73)
- Powiązanie konta z Google na Androidzie (#74)
- Klucz do Google Play jednym poleceniem (#76)
- Logowanie Google w wersji ze sklepu (#78)
- Grupy graczy: załóż grupę i zaproś znajomych kodem (#79) (#82)
- Reklamy w menu, profilu, przy szukaniu rywala i po meczu (#86)
- Energia: 25 szybkich meczów, jeden wraca co 20 minut (#87)
- Zgoda na reklamy oraz polityka i regulamin w ustawieniach (#88)
- Własna domena paperfighters.com dla gry i strony (#89)
- Gracze na Androidzie widzą prawdziwe reklamy (#90)
- Szał: najpierw zapełnij kartkę, potem przepychaj szpicę (#91)
- Ikona gry i materiały strony w Google Play (#93)
- Tryb Combo: PERFECT-y z rzędu mnożą siłę na większej kartce (#92)

### Zmienione

- Decyzje o hostingu, bazie, logowaniu i płatnościach (#52)
- Identyfikator aplikacji com.papersquare przed publikacją w sklepach (#53)
- Wydania Android: debug APK do testów i test wewnętrzny Google Play (#54)
- Debug APK budowany na żądanie (#94)
- Wydanie znowu buduje AAB do Google Play (#95)

### Naprawione

- PERFEKT bez kratek: mecz z botem mówi, że bot trafił bliżej (#64)

