# ADR 0008: Wzrost automatyczny rzędami od bazy

- **Status:** przyjęty
- **Data:** 2026-12-21
- **Issue:** brak

## Kontekst

Wzrost automatyczny (`grow` w `server/src/board.ts`) brał pustą kratkę z granicy najbliżej własnej
bazy w odległości Manhattan. Teren rósł trójkątem wokół bazy, a rogi kartki przy bazie zostawały
puste. Właściciel chciał, żeby teren wypełniał kartkę od dołu do góry, na całą szerokość.

Tempo wzrostu (1 kratka co 0,6 s, pauza na Momenty) daje w 30-sekundowej walce około 35–40 kratek
na gracza, czyli około 3 rzędy z 9 na połowę kartki.

## Decyzja

Wzrost automatyczny wybiera pustą kratkę z granicy według klucza:

1. najbliżej rzędu własnej bazy (`|y − y_bazy|`), więc najpierw cały rząd bazy, potem kolejny;
2. w rzędzie bliżej środkowej kolumny (od środka na boki);
3. lewa przed prawą z perspektywy gracza.

Tempo wzrostu zostaje (1 kratka co 0,6 s). Kratki z Momentu bez zmian
([ADR 0007](0007-kratki-z-momentu-do-przodu-i-na-boki.md)).

## Rozważane opcje

- **Rzędami od bazy, od środka na boki** (wybrana): pas na całą szerokość, prosta reguła.
- **Rzędami ze środkiem lekko z przodu** (łuk): odrzucona, mniej czytelna, a efekt podobny.
- **Szybszy wzrost, żeby fronty spotkały się na środku** (po ok. 20 s albo 10 s): odłożona. To osobna
  decyzja o balansie, do policzenia symulacją.

Symulacja: 300 meczów z botem na scenariusz w silniku prototypu, kratki z Momentu według ADR 0007.

| Wzrost | Równi (70/70): KO | Lepszy (35/70): KO | Dużo lepszy (20/140): KO | Śr. wynik na punkty (równi) |
|---|---|---|---|---|
| Plama wokół bazy (dotychczas) | 12 | 52 | 194 | 49:32 |
| **Rzędami od bazy** | 3 | 20 | 143 | 52:38 |

## Konsekwencje

- Gra: teren to pas przez całą szerokość kartki. Szeroki pas zasłania bazę, więc nokautów jest mniej
  (dużo lepszy gracz: z ok. 65% do ok. 48% meczów). Kto wygrywa, prawie się nie zmienia.
- Kod: klucz wzrostu w `pickTarget` (`server/src/board.ts`) i w porcie `client/lib/game/board.dart`,
  testy po obu stronach. Prototyp bierze regułę z TS.
- Protokół i bezpieczeństwo: bez zmian.

## Dotknięte dokumenty

- `docs/01-koncepcja.md`: wzrost automatyczny, reguła wyboru kratki i wynik symulacji.
