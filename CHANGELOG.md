# Changelog

Wszystkie istotne zmiany w grze. Format według [Keep a Changelog](https://keepachangelog.com/pl/1.1.0/),
wersje według [SemVer](https://semver.org/lang/pl/). Przed 1.0.0 wersje mają postać `0.x.y`, a numer
kolejnego wydania wybiera właściciel.

Sekcje wydań generują się ze scalonych PR-ów (`tools/changelog.py`): jeden PR to jeden wpis z tytułu PR,
a podsekcję (Dodane, Zmienione, Naprawione, Usunięte) wybiera prefiks gałęzi albo etykieta. Sekcja
„Nieopublikowane” zostaje na ręczne wyjątki. Jak wydać: [docs/WYDANIE.md](docs/WYDANIE.md).

## [Nieopublikowane]

## [1.1.0] - 2026-12-30

### Dodane

- Wyzwij znajomego przez link i zagraj 1 na 1 (#23) (#134)

### Zmienione

- Linki do wyzwań otwierają stronę z kodem (#23) (#133)

## [1.0.2] - 2026-12-29

### Naprawione

- Reklamy korzystają z aplikacji AdMob połączonej ze sklepem (#131)

## [1.0.1] - 2026-12-28

### Dodane

- Pokaż wersję gry na dole ustawień (#129)

### Zmienione

- Strona w Google Play pokazuje tryb Combo, opis wersji 1.0.0 (#126)
- Budowa aplikacji nie kończy się brakiem miejsca (#125)

### Naprawione

- Mecz online nie zakłada konta drugi raz obok menu (#127)
- Szukanie rywala nie zawiesza się po zerwaniu połączenia (#128)

## [1.0.0] - 2026-12-28

### Dodane

- Kartonik combo rusza się i zmienia kolor wraz z mnożnikiem (#103)
- Nowe plansze i style rysowania kratek w sklepie (#104)
- Hall of Fame: mistrzowie każdego roku na tęczowych kartach (#105)
- Motywy całej gry i tablica kredowa (#106)
- Nowy gracz zaczyna od dwóch meczów z botem i karteczek z zasadami (#110)
- Raporty awarii ze sklepowej wersji gry, za zgodą gracza (#111)
- Nocne kopie zapasowe serwera i test odtworzenia (#21) (#113)
- Gra sama wraca do meczu po utracie zasięgu (#19) (#116)
- Powiadomienie, gdy serwer gry przestanie działać (#21) (#117)
- Ranking nie zeruje się na koniec 2026 (#120)
- Gracz może kupić „Bez reklam” (na razie wyłączone) (#119)
- Miejsca w grupie i pakiety stylistyczne w sklepie (na razie wyłączone) (#121)

### Zmienione

- Changelog 0.2.0 wspomina o awatarze i emotkach rywala (#102)
- Raporty awarii w Crashlytics i statystyki z własnego serwera (ADR 0027) (#109)
- Wyzwanie przez link: ustalenia i zakres (ADR 0029) (#112)
- Instrukcja kopii: klucz zgodny z serwerem (#21) (#114)
- Kopie zapasowe działają: aktualna lista braków serwera (#21) (#115)
- Alarmy serwera działają: aktualna instrukcja i lista braków (#21) (#118)

### Naprawione

- Gra nie traci sesji na słabym zasięgu (#123)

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

