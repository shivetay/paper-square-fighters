# ADR 0007: Kratki z wygranego Momentu: połowa do przodu, reszta na boki

- **Status:** przyjęty; podział kratek i kratki z boku zastąpione przez [ADR 0008](0008-wzrost-rzedami-od-bazy.md)
- **Data:** 2026-12-21
- **Issue:** brak

## Kontekst

Wygrany Moment brał kratki jedna po drugiej według reguły ataku (`pickTarget` w `server/src/board.ts`):
kratka przeciwnika, potem najbliżej jego bazy. PERFEKT (5 kratek) wbijał więc prostą linię w stronę
bazy rywala, a boki frontu wypełniał tylko wzrost automatyczny. Właściciel chciał, żeby trafienie
poszerzało też front.

## Decyzja

Wygrany Moment i bonus za falstart (`claimMany`) biorą `n` kratek tak:

1. **Do przodu:** pierwsze `⌈n/2⌉` kratek po kolei według reguły ataku (bez zmian).
2. **Na boki:** pozostałe kratki wokół ostatniej z nich (czubka), wśród kratek na granicy terenu:
   najbliżej czubka (odległość Manhattan), potem kratka przeciwnika przed pustą, potem bliżej rzędu
   własnej bazy, bliżej środka, lewa przed prawą z perspektywy gracza (`pickNear`).

PERFEKT: 3 do przodu i 2 na boki, DOBRZE: 2 i 1, OK: 1 i 1. Moment Finałowy (×2) liczy z podwojonej
liczby. Tryb Szał zostaje przy jednej kratce na tap według reguły ataku. Odcinanie terenu bez zmian.

## Rozważane opcje

Symulacja: 300 meczów z botem na scenariusz w silniku prototypu (`prototype/match.js`, z bonusem za falstart liczonym osobno, jak na serwerze); „70 vs 70” to
typowy błąd tapu gracza i bota w ms.

| Reguła | Równi (70/70): KO | Lepszy (35/70): KO | Dużo lepszy (20/140): KO | Śr. wynik na punkty (równi) |
|---|---|---|---|---|
| Linia (dotychczas) | 110 | 181 | 272 | 44:29 |
| Grot: 1 do przodu, reszta wokół | 0 | 0 | 25 | 52:40 |
| **Połowa do przodu, reszta na boki** | 12 | 52 | 194 | 49:32 |

- **Połowa do przodu, reszta na boki** (wybrana): front się poszerza, a nokaut zostaje nagrodą za
  wyraźną przewagę. Wynik meczu (kto wygrywa) prawie się nie zmienia.
- **Grot** (najpierw uzgodniony): nokaut prawie znika, mecz kończy się na punkty. To zmienia charakter
  gry („w końcu zalewa bazę rywala”).
- **Linia**: odrzucona, boki frontu wypełniał tylko wzrost.

## Konsekwencje

- Gra: mniej nokautów między równymi graczami (z ok. 1/3 meczów do ok. 1/25), średni czas nokautu
  rośnie z ok. 24 s do ok. 27 s. Więcej meczów kończy się na punkty.
- Kod: `claimMany` i nowe `pickNear` w `server/src/board.ts` oraz port w `client/lib/game/board.dart`
  z tymi samymi testami (`server/test/board.test.ts`, `client/test/board_test.dart`). Szał w
  `server/src/match.ts` woła `claim` zamiast `claimMany`. Prototyp bierze regułę z TS.
- Protokół i bezpieczeństwo: bez zmian. Kratki dalej wybiera wyłącznie serwer.

## Dotknięte dokumenty

- `docs/01-koncepcja.md`: reguła wyboru kratki (atak z Momentu) i wynik symulacji.
