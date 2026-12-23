# ADR 0019: Tryb Combo (serie PERFECT z mnożnikiem)

- **Status:** przyjęty
- **Data:** 2026-12-22
- **Issue:** brak

## Kontekst

Koncepcja ma dwa tryby: Moment (główny) i Szał ([01-koncepcja](../01-koncepcja.md#tryby-gry), [ADR 0009](0009-tryb-szal-ciagle-tapowanie.md)).
Właściciel chce trzeciego trybu opartego na Momencie, w którym kolejne PERFECT-y się nawarstwiają.
Mnożnik ma być wart czegoś na większej planszy: „żeby mnożnik dało się wykorzystać na większej planszy”.
Dlatego w tym trybie plansza rośnie do A3. Moment i Szał zostają na 13×18 (A4).

## Decyzja

1. **Tryb `mode: combo`, oparty na Momencie.** Te same progi ocen i siły, ten sam harmonogram Momentów,
   30 s walki, Finał przy remisie w kratkach i falstart +1, jak w [trybie Moment](../01-koncepcja.md#moment).
2. **Seria PERFECT.** Pierwszy PERFECT w serii ma mnożnik **x1**, drugi **x2**, trzeci **x4**, czwarty
   i kolejne **x8** (limit). Każda inna ocena albo brak tapu zeruje serię.
   Serię liczy się z własnych PERFECT-ów: własny PERFECT podtrzymuje serię, nawet gdy rywal trafił dokładniej.
   Kratki dostaje tylko zwycięzca Momentu.
3. **Mnożnik działa na siłę zwycięzcy**, czyli na to, jak daleko idzie czubek. Piramida pod nim wynika z reguły planszy
   i nie jest mnożona osobno. Liczy się mnożnik, który miał jego PERFECT w serii. Przy innej ocenie mnożnik wynosi x1, bo seria się zeruje.
   Gdy oceny są równe, najpierw działa zwykła zasada −1 siły, potem mnożnik. Bonus za falstart nie jest mnożony.
4. **Moment Finałowy bez własnego x2.** Podwójna siła ostatniego Momentu walki obowiązuje tylko w trybie
   Moment ([01-koncepcja](../01-koncepcja.md#moment)). W Combo jest to zwykły Moment, liczy się tylko seria.
5. **Plansza i tempo.** W Combo plansza to **A3: 19×26** kratek. Moment i Szał zostają na 13×18.
   Wzrost automatyczny to **1 kratka co 0,3 s** dla każdego gracza, zamiast 0,6 s. Rytm jest wspólny dla obu graczy.
6. **HUD.** Przy przycisku TAP widać mnożnik następnego PERFECT gracza. Przy awatarze rywala widać mnożnik rywala.
   Od drugiego PERFECT w serii nad planszą błyska „COMBO ×2!”, a nad awatarem gracza stoi kartonik z mnożnikiem, dopóki seria trwa.
7. **Gdzie działa:** szybki mecz (z człowiekiem i z botem), trening offline, grupy, turnieje i prototyp.
   Osobna tablica `combo_points` (3/1/0 punktów, limit pary na dobę, roczne zerowanie jak w [ADR 0011](0011-ranking-punktowy-roczny.md)).
   Mecze z botem nie wpływają na ranking. Energia jak w innych trybach ([ADR 0017](0017-energia.md)).
8. **Protokół.** Klient nadal wysyła tylko `{momentId, at}`. Serię liczy serwer i odsyła jej stan w `MOMENT_RESULT`.
   Kontrola wiarygodności tapów bez zmian ([02-architektura](../02-architektura.md#moment-w-sieci)).
9. **Wdrożenie:** najpierw serwer, potem aplikacja. Stary serwer potraktowałby `combo` jak Moment na planszy 13×18.

### Dane z symulacji

Przybliżona symulacja (235–300 meczów na wynik, bez x2 w finale, uproszczony model błędu tapu).
Błąd tapu 70/70 ms albo 35/35 ms (obaj gracze) i liczba nokautów; w ostatniej kolumnie zapełnienie kartki przy 70/70 ms.

| Wariant | Nokauty 70/70 ms | Nokauty 35/35 ms | Zapełnienie 70/70 ms |
|---|---|---|---|
| 13×18, mnożnik do x4 | 25% | 70% | 81% |
| 19×26, mnożnik do x4 | 11% | 44% | 58% |
| 19×26, mnożnik do x8 | 11% | 53% | 58% |
| 19×26, do x4, wzrost co 0,3 s | 11% | 44% | 66% |
| **19×26, do x8, wzrost co 0,3 s (wybrany)** | **11–12%** | **53%** | **66%** |

Wiersz wybrany (240–290 meczów na wynik): nokauty przy 35 ms przeciwko 70 ms wynoszą 42–43%.
Lepszy gracz (35 ms przeciwko 70 ms) wygrywa 82–83% meczów w każdym wariancie.
Sprawdzenie stron na osobnych ziarnach (1200 meczów, 35/35 ms): strona A wygrywa 48%, co mieści się w granicach przypadku; nokauty 47–54%.

Dla porównania dzisiejszy Moment (1000 meczów): 6% nokautów przy 70/70 ms i 11% przy 35/35 ms.

## Rozważane opcje

- **Trzeci tryb z serią PERFECT na Momencie** (wybrany): nagroda za serię bez zmiany zasad Momentu i Szału.
- **x2 od pierwszego PERFECT na A4**: odrzucona. Przy błędzie 70/70 ms daje 73% nokautów.
- **Mnożnik na planszy 13×18**: odrzucona. Zostaje dla trybu Moment bez zmian.
- **Limit x4 na A3**: odrzucona, wybrano limit x8.
- **x2 Momentu Finałowego mnożone z serią**: odrzucona. Razem dawałoby nawet x16.

## Konsekwencje

- Gra: trzy tryby. Combo to Moment z serią PERFECT, mnożnikiem i większą planszą A3.
  Mnożnik jest nagrodą w meczu, a nie płatnym ulepszeniem (zgodnie z uczciwością gry w `CLAUDE.md`).
- Kod: nowy plik `server/src/combo.ts` (seria, mnożnik, A3),
  `server/src/match.ts` (tryb `combo`, plansza 19×26, wzrost co 0,3 s), `server/src/ranking.ts` i `main.ts`
  (tablica `combo_points`), port Dart w `client/lib/game/`, prototyp, klient: przełącznik trzech trybów i HUD.
- Dane gracza: `delete_account` ([ADR 0012](0012-nick-awatar-i-usuwanie-konta.md)) kasuje też wpis w `combo_points`.
- Protokół: `mode: combo` i stan serii w `MOMENT_RESULT`. Klient nie wysyła nowych danych.
- Bezpieczeństwo: klient nadal wysyła tylko tap. Ryzyko: oszust z samymi PERFECT-ami zyskuje tu więcej niż w Momencie,
  bo seria mnoży siłę. Chroni ta sama kontrola tapów co w Momencie ([02-architektura](../02-architektura.md#antycheat)).
- Trudniejsze: na A3 kratki na telefonie są mniejsze o ok. 30%. Czytelność, FPS i odczucie tapu sprawdza
  właściciel na telefonie. Balans (mnożniki, limit, tempo 0,3 s) do strojenia po testach z graczami.
- Zgodność: starsza aplikacja nie zna trybu `combo`. Gdy bieżący albo ostatni turniej grupy jest w Combo, jej ekran
  tej grupy pokaże błąd do czasu aktualizacji.

## Dotknięte dokumenty

- `docs/01-koncepcja.md`: tabela trybów, plansza (wyjątek A3), wzrost co 0,3 s w Combo, Moment Finałowy,
  sekcja „Tryb Combo”, tryby rozgrywki i przełącznik.
- `docs/02-architektura.md`: `MOMENT_RESULT` z serią, antycheat, `combo_points`, pliki serwera.
- `docs/04-roadmapa.md`: Combo w etapie 1 i pytania o balans.
- `README.md`: sekcja Status.
- `AGENTS.md` i `CLAUDE.md`: lista plików zasad (`server/src/combo.ts`), tabela weryfikacji.
- `docs/adr/README.md`: wiersz w indeksie.
