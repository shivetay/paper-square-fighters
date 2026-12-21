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

1. **Do przodu ⌈2n/3⌉** według reguły ataku (zamiast ⌈n/2⌉). Ostatnia to czubek.
2. **Reszta w piramidę** (`pickSlope`): pusta kratka albo kratka przeciwnika z granicy o najmniejszej
   sumie `|y − y_bazy| + |x − x_czubka|`, potem kratka przeciwnika przed pustą, bliżej środka, lewa przed
   prawą z perspektywy gracza.

PERFEKT: 4 do przodu i 1 do piramidy, DOBRZE 2 i 1, OK 2 i 0. Finałowy (×2) liczy z podwojonej liczby.

## Rozważane opcje

- **Wzrost rzędami od bazy, od środka na boki** (wybrany): pas na całą szerokość, prosta reguła.
- **Rzędami ze środkiem lekko z przodu** (łuk): odrzucona, mniej czytelna, a efekt podobny.
- **Szybszy wzrost, żeby fronty spotkały się na środku** (po ok. 20 s albo 10 s): odłożona. To osobna
  decyzja o balansie, do policzenia symulacją.

- **Piramida, połowa do przodu** (dokładnie wzór z rysunku): odrzucona po symulacji. Szeroka podstawa
  zasłania bazę i nokaut prawie znika (dużo lepszy gracz: 28% meczów, równi: 0).
- **Piramida, ⅔ do przodu** (wybrana): piramida rośnie wolniej (1 kratka na PERFEKT), ale nokaut
  zostaje nagrodą za przewagę.

Symulacja: 300 meczów z botem na scenariusz w silniku prototypu.

| Wzrost / kratki z Momentu | Równi (70/70): KO | Lepszy (35/70): KO | Dużo lepszy (20/140): KO | Śr. wynik na punkty (równi) |
|---|---|---|---|---|
| Plama / połowa do przodu, reszta przy czubku (ADR 0007) | 12 | 52 | 194 | 49:32 |
| Rzędami / połowa do przodu, reszta przy czubku | 3 | 20 | 143 | 52:38 |
| Rzędami / piramida, połowa do przodu | 0 | 14 | 85 | 52:41 |
| **Rzędami / piramida, ⅔ do przodu** | 27 | 91 | 240 | 50:36 |

## Konsekwencje

- Gra: teren to pas przez całą szerokość kartki z piramidą pod grotem. Nokaut przy przewadze jest
  częstszy niż w ADR 0007 (dużo lepszy gracz: z ok. 65% do ok. 80% meczów, równi: z 4% do 9%). Kto
  wygrywa, prawie się nie zmienia.
- Kod: klucz wzrostu w `pickTarget`, podział w `claimMany` i `pickSlope` zamiast `pickNear`
  (`server/src/board.ts`) oraz port w `client/lib/game/board.dart`, testy po obu stronach. Prototyp
  bierze regułę z TS.
- Protokół i bezpieczeństwo: bez zmian.

## Dotknięte dokumenty

- `docs/01-koncepcja.md`: wzrost automatyczny, kratki z wygranego Momentu i wynik symulacji.
