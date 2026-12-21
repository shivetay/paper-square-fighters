# ADR 0006: Potwierdzenie gotowości 5 s przed meczem z matchmakera

- **Status:** przyjęty
- **Data:** 2026-12-21
- **Issue:** brak

## Kontekst

Matchmaker paruje dwóch graczy i serwer od razu zaczyna odliczanie (`matchJoin` w
`server/src/match.ts`). Gracz, który odłożył telefon w trakcie szukania, przegrywa mecz bez gry, a jego
rywal dostaje pusty mecz zamiast prawdziwego. Właściciel chce przed meczem online przycisku
potwierdzenia: bez potwierdzenia w 5 s mecz przepada.

## Decyzja

1. Potwierdzenie dotyczy tylko meczu z matchmakera (dwóch ludzi). Mecz z botem na serwerze, mecz
   z botem offline i wyzwanie z linku startują jak dotąd, od odliczania.
2. Decyduje serwer. Nowa faza `ready` między `lobby` a `countdown`, trwa **5 s** (`READY_S`).
   Wchodzi, gdy obaj gracze są w meczu. Gdy obaj potwierdzą, od razu zaczyna się pełne 3 s odliczanie.
3. Nowy opcode **11 `READY`**. Klient → serwer bez treści (treść jest ignorowana): „Gotowy!”. Serwer
   przyjmuje go raz od gracza i tylko w fazie `ready`, pod tym samym limitem wiadomości co reszta.
   Serwer → klienci `{ready: userId[]}`: kto już potwierdził.
4. Bez potwierdzenia obu w 5 s mecz **przepada**: bez wyniku, bez walkowera, bez wpływu na ranking.
   Serwer rozsyła `PHASE {phase: "dropped", requeue: userId[]}` i kończy mecz. Gracz z `requeue`
   (ten, kto potwierdził) wraca do kolejki sam („Rywal nie potwierdził, szukam dalej…”), pozostali
   wracają do menu z kartką „Mecz przepadł”.
5. Odmowa to brak kliknięcia albo wyjście. Wyjście w fazie `ready` od razu kończy mecz jak w punkcie 4,
   a do kolejki wraca gracz, który został.
6. Sparowany gracz, który nie wszedł do meczu w **10 s** (`LOBBY_TIMEOUT_S`), też powoduje przepadnięcie
   meczu; obecny gracz wraca do kolejki. Dodane przy wdrożeniu, żeby gracz nie czekał w lobby bez końca.
7. Na razie bez kary za brak potwierdzenia.

## Rozważane opcje

- **Faza na serwerze z opcode'em** (wybrana): serwer jest jedynym źródłem prawdy, obaj klienci widzą
  ten sam stan, a przepadnięcie meczu nie zależy od klienta.
- **Tylko w kliencie** (klient sam wychodzi po 5 s): odrzucone. Rywal nie wie, czy drugi potwierdził,
  a wyjście w trakcie meczu liczy się jako walkower.
- **Walkower dla tego, kto potwierdził**: odrzucone. Daje wygraną bez gry i zachęca do zmowy
  (drugie konto, które nigdy nie potwierdza).
- **Przyciski „Gotowy” i „Odrzuć”**: odrzucone. Odmowa to brak kliknięcia albo wyjście, jeden przycisk
  wystarczy.

## Konsekwencje

- Protokół: nowa faza `ready`, nowa faza końcowa `dropped` i opcode 11. Klient bez obsługi `READY` nie
  zagra meczu z matchmakera, więc klient i serwer wchodzą razem.
- Klient: karta gotowości z awatarami, ptaszkiem przy tym, kto potwierdził, i paskiem 5 s; automatyczny
  powrót do kolejki; kartka „Mecz przepadł”.
- Bezpieczeństwo: klient może tylko potwierdzić siebie. Nie wpływa na wynik, ranking ani czas.
- Ryzyko otwarte: gracz może bez kary odrzucać mecze (np. słabszych rywali). Gdy będzie ranking,
  rozważyć licznik odrzuceń i krótką blokadę kolejki.
- Szybki mecz trwa o kilka sekund dłużej.

## Dotknięte dokumenty

- `docs/02-architektura.md`: fazy meczu, opcode `READY`, `PHASE` z `ready` i `dropped`, wyjście przed startem.
- `docs/01-koncepcja.md`: faza „Gotowość” w przebiegu meczu.
