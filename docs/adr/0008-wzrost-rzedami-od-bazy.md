# ADR 0008: Wzrost rzędami od bazy i piramida z kratek z Momentu

- **Status:** przyjęty
- **Data:** 2026-12-21
- **Issue:** brak

## Kontekst

Wzrost automatyczny (`grow` w `server/src/board.ts`) brał pustą kratkę z granicy najbliżej własnej
bazy w odległości Manhattan. Teren rósł trójkątem wokół bazy, a rogi kartki przy bazie zostawały
puste. Właściciel chciał, żeby teren wypełniał kartkę od dołu do góry, na całą szerokość.

Kratki z Momentu, które szły na boki (ADR 0007), robiły poprzeczki przy czubku. Właściciel narysował
wzór: teren to piramida, której zbocza idą od krawędzi kartki do czubka.

Tempo wzrostu (1 kratka co 0,6 s, pauza na Momenty) daje w 30-sekundowej walce około 35–40 kratek
na gracza, czyli około 3 rzędy z 9 na połowę kartki.

## Decyzja

Wzrost automatyczny wybiera pustą kratkę z granicy według klucza:

1. najbliżej rzędu własnej bazy (`|y − y_bazy|`), więc najpierw cały rząd bazy, potem kolejny;
2. w rzędzie bliżej środkowej kolumny (od środka na boki);
3. lewa przed prawą z perspektywy gracza.

Tempo wzrostu zostaje (1 kratka co 0,6 s).

Kratki z wygranego Momentu i bonusu (zmienia podział i kratki z boku z
[ADR 0007](0007-kratki-z-momentu-do-przodu-i-na-boki.md)):

1. **Czubek ⌈2n/3⌉ do przodu** według reguły ataku (zamiast ⌈n/2⌉). Ostatnia kratka to czubek.
2. **Cała piramida pod czubkiem:** zamalowana zostaje każda kratka z granicy terenu, dla której
   `|y − y_bazy| + |x − x_czubka| < |y_czubka − y_bazy|` (zbocza 45° od czubka do krawędzi kartki),
   także kratki przeciwnika, z odcinaniem jak zwykle. Kolejność (`pickSlope`): najmniejsza ta suma, potem
   kratka przeciwnika przed pustą, bliżej środka, lewa przed prawą z perspektywy gracza.

Siła oceny (PERFEKT 5, DOBRZE 3, OK 2, Finałowy ×2) mówi więc, jak daleko idzie czubek (4, 2, 2, ×2),
a liczba kratek zależy od tego, ile miejsca jest pod piramidą: wczesny PERFEKT daje kilkanaście kratek,
późny kilka. `MOMENT_RESULT.cells` i wynik w treningu podają faktyczną liczbę zamalowanych kratek.

## Rozważane opcje

- **Wzrost rzędami od bazy, od środka na boki** (wybrany): pas na całą szerokość, prosta reguła.
- **Rzędami ze środkiem lekko z przodu** (łuk): odrzucona, mniej czytelna, a efekt podobny.
- **Szybszy wzrost, żeby fronty spotkały się na środku** (po ok. 20 s albo 10 s): odłożona. To osobna
  decyzja o balansie, do policzenia symulacją.

- **Piramida, połowa do przodu** (dokładnie wzór z rysunku): odrzucona po symulacji. Szeroka podstawa
  zasłania bazę i nokaut prawie znika (dużo lepszy gracz: 28% meczów, równi: 0).
- **Piramida, ⅔ do przodu, reszta po 1 kratce**: nokaut jak w wariancie wybranym, ale piramida rosła po
  jednej kratce na Moment. Właściciel widział tylko środek i pojedyncze kratki z boku.
- **Czubek ⅔ do przodu i cała piramida pod nim** (wybrana): tap widać jako piramidę od razu, nokaut
  identyczny jak wyżej (zależy od czubka), a kartka zapełnia się do końca meczu.
- **Cała piramida z czubkiem 3 albo 5 do przodu**: przy 3 nokaut prawie znika, przy 5 zdarza się w co
  trzecim meczu równych graczy.

Symulacja: 300 meczów z botem na scenariusz w silniku prototypu.

| Wzrost / kratki z Momentu | Równi (70/70): KO | Lepszy (35/70): KO | Dużo lepszy (20/140): KO | Śr. wynik na punkty (równi) |
|---|---|---|---|---|
| Plama / połowa do przodu, reszta przy czubku (ADR 0007) | 12 | 52 | 194 | 49:32 |
| Rzędami / połowa do przodu, reszta przy czubku | 3 | 20 | 143 | 52:38 |
| Rzędami / piramida, połowa do przodu | 0 | 14 | 85 | 52:41 |
| Rzędami / piramida, ⅔ do przodu, reszta po 1 | 27 | 91 | 240 | 50:36 |
| Rzędami / cała piramida, czubek 3 | 0 | 13 | 85 | 106:50 |
| **Rzędami / cała piramida, czubek ⅔ (4 przy PERFEKT)** | 27 | 91 | 240 | 140:62 |
| Rzędami / cała piramida, czubek 5 | 107 | 183 | 282 | 153:67 |

## Konsekwencje

- Gra: teren to pas przez całą szerokość kartki, a każdy wygrany Moment dokłada piramidę pod czubkiem.
  Pod koniec meczu kartka jest prawie pełna (ok. 200 z 234 kratek). Nokaut przy przewadze jest częstszy
  niż w ADR 0007 (dużo lepszy gracz: z ok. 65% do ok. 80% meczów, równi: z 4% do 9%). Kto wygrywa,
  prawie się nie zmienia.
- Kod: klucz wzrostu w `pickTarget`, `claimMany` (czubek i piramida) i `pickSlope` zamiast `pickNear`
  (`server/src/board.ts`) oraz port w `client/lib/game/board.dart`, testy po obu stronach. Prototyp
  bierze regułę z TS. Animacja z kreskowanych kratek rozlewa piramidę od bazy w najwyżej 0,3 s.
- Protokół: `MOMENT_RESULT.cells` to teraz liczba kratek zamalowanych przez zwycięzcę, a nie siła oceny
  (`server/src/match.ts`, `docs/02-architektura.md`). Pola i opcode bez zmian.
- Bezpieczeństwo: bez zmian. Kratki wybiera wyłącznie serwer.

## Dotknięte dokumenty

- `docs/01-koncepcja.md`: wzrost automatyczny, kratki z wygranego Momentu, rozstrzygnięcie i wynik symulacji.
- `docs/02-architektura.md`: znaczenie `cells` w `MOMENT_RESULT`.
