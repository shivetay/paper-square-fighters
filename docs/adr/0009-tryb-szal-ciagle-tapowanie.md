# ADR 0009: Tryb Szał (ciągłe tapowanie)

- **Status:** przyjęty, punkt 2 zastąpiony przez [ADR 0020](0020-szal-wypelnianie-i-szpica.md)
- **Data:** 2026-12-21
- **Issue:** brak

## Kontekst

Koncepcja odkładała tryb Szał na „później” (ciągłe tapowanie, osobna kolejka, dogrywka). W szkielecie
serwera zostało `mode: frenzy` (`server/src/match.ts`, `server/src/main.ts`), ale bez zasad w docs.
Właściciel chce Szał teraz, przed domknięciem etapu 1 (dźwięk, testy z graczami).

Filar 1 koncepcji mówi „jeden przycisk, jeden tap, gracz nie spamuje” ([01-koncepcja](../01-koncepcja.md#filary)).
Tryb Moment go spełnia. Szał jest świadomym wyjątkiem, w osobnym trybie, więc główny tryb zostaje bez zmian.

## Decyzja

1. **Walka:** brak wzrostu automatycznego i Momentów, start z samą bazą. Walka trwa **30 s**.
2. **Tap:** każdy przyjęty tap zamalowuje **1 kratkę** według reguły ataku (`pickTarget`, zob.
   [reguła wyboru kratki](../01-koncepcja.md#reguła-wyboru-kratki)). Serwer woła `claim` (`applyTap`),
   nie `claimMany`: ta ostatnia dla jednej kratki zamalowałaby też piramidę pod czubkiem
   ([ADR 0008](0008-wzrost-rzedami-od-bazy.md)). Reguła ataku sama nie zmienia się w tym ADR-ze.
3. **Dogrywka:** tylko przy remisie w kratkach po 30 s. Trwa do **15 s**, a tap daje **2 kratki**.
   Kończy ją nokaut albo koniec czasu: więcej kratek wygrywa, po równo remis. Bez remisu mecz kończy się po 30 s.
4. **Nokaut** w każdej chwili kończy mecz, jak w trybie Moment.
5. **Protokół:** klient wysyła `TAP {n}` (opcode 1) co **100 ms**, a `n` to liczba tapów z ostatnich 100 ms.
   `n` jest liczbą całkowitą; serwer obcina wartość do zakresu 0–2, a wartość nie będącą liczbą całkowitą odrzuca.
   TAP w Szale nie liczy się do ogólnego limitu **8 wiadomości/s** i ma własny limit **12 wiadomości/s**.
6. **Anty-cheat:** najwyżej **12 tapów/s** na gracza (okno przesuwne 1 s). Nadmiar odrzucany po cichu.
   Flaga do przeglądu (log serwera: id meczu i strona, bez danych osobowych) przy zbyt równych odstępach
   między paczkami i tapami. Bez automatycznego bana. Ten limit zastępuje dotychczasowe 15 tapów/s we
   wszystkich dokumentach. Zmienny koszt tapu odłożony do sprawdzenia w prototypie (wariacja).
7. **Determinizm:** kolejność rozliczania tapów obu graczy w jednym ticku jest naprzemienna. Przy równej
   liczbie tapów zaczyna strona wybrana z `rng(seed meczu)` i numeru ticku. Bez `Math.random()`.
8. **Ranking:** na razie osobna kolejka matchmakera `mode: frenzy`, bez rankingu, jak tryb Moment dziś.
   `frenzy_rating` dochodzi w etapie 2 razem z rankingiem głównym.
   Ten punkt zastąpiony przez [ADR 0011](0011-ranking-punktowy-roczny.md): tablica `frenzy_points`, bez ratingu.
9. **Bot:** stałe tempo zależne od poziomu: łatwy 5 tapów/s, normalny 7, trudny 9, z lekkim losowym
   rozrzutem. Losowość bota jest wyjątkiem od zasady determinizmu, tak jak precyzja bota w Momencie.
   Mecze z botem nie wpływają na ranking.
10. **Zakres:** serwer (zasady w TS i testy), port w Dart (`client/lib/game/`) do treningu offline,
    prototyp przeglądarkowy, klient: przełącznik „Moment / Szał” w menu przy szybkim meczu i treningu,
    ekran Szału bez okręgu Momentu, z dużym przyciskiem TAP i licznikiem tapów/s. Dźwięk poza tym ADR-em.

## Rozważane opcje

- **Szał jako osobny tryb z przełącznikiem** (wybrany): tryb Moment zostaje głównym, a Szał nie łamie
  filaru 1 w trybie głównym.
- **Szał zamiast Momentu**: odrzucona, bo sprzeczna z filarem 1 i z wynikiem decyzji właściciela.
- **`claimMany` na każdy tap**: odrzucona. Dla jednej kratki zamalowałaby też piramidę pod czubkiem,
  a tap ma dać jedną kratkę.
- **Dogrywka po 30 s zawsze**: odrzucona. Dogrywka tylko przy remisie, do 15 s.
- **Jedna wiadomość na każdy tap**: odrzucona. Przy 12 tapach/s to ponad 8 wiadomości/s, czyli ponad ogólny
  limit. Paczka co 100 ms mieści się w osobnym limicie.
- **Limit 15 tapów/s**: zastąpiony przez 12 tapów/s.
- **Ranking Szału od razu** (`frenzy_rating`): odrzucona na teraz, dochodzi w etapie 2.
- **`Math.random()` do kolejności tapów**: odrzucona. Łamie zasadę determinizmu z `CLAUDE.md`.

## Konsekwencje

- Gra: dwa tryby. Szał to 30 s tapowania bez wzrostu i Momentów. Zwycięża, kto zamaluje więcej kratek.
  Nokaut i dogrywka dają wynik przy remisie. Okrąg Momentu w Szale się nie pojawia.
- Kod (do zrobienia w implementacji, nie w tym ADR-ze): w `server/src/match.ts` kolejność tapów ma być
  z `rng`, a nie z `Math.random()`. Dogrywka ma startować tylko przy remisie, a obecnie przechodzi po 30 s
  zawsze. Limit tapów ma wynosić 12/s, a nie 15. Port Dart i prototyp dostają te same zasady i testy.
- Protokół: w Szale TAP niesie `{n}` (0–2) zamiast `{momentId, at}`. Nowy opcode nie jest potrzebny.
  Limit ogólny 8/s bez zmian, dla TAP w Szale osobny 12/s.
- Bezpieczeństwo: klient wysyła tylko liczbę tapów, kratki wybiera serwer. Limit 12/s i flaga do przeglądu
  dotyczą tapowania, a nie wyniku. Brak danych osobowych w logach flagi.
- Trudniejsze: balans Szału (tempo bota, długość dogrywki) zostaje do strojenia po testach z graczami.
- Dalej (tickety): serwer i testy; port Dart; prototyp; ekran i przełącznik w kliencie; dźwięk osobno.

## Dotknięte dokumenty

- `docs/01-koncepcja.md`: tabela trybów, filar 1, przebieg meczu, sekcja Szał (zasady, dogrywka, bot, ekran).
- `docs/02-architektura.md`: TAP `{n}` w Szale, limity, antycheat, ranking Szału.
- `docs/04-roadmapa.md`: Szał w etapie 1 jako punkt w toku, usunięta sekcja „Później”.
- `README.md`: wzmianka o Szale jako „później”. Poza zakresem tej zmiany, do aktualizacji osobno.
