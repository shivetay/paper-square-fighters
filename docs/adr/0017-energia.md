# ADR 0017: Energia na szybkie mecze z człowiekiem

- **Status:** przyjęty
- **Data:** 2026-12-22
- **Issue:** brak

## Kontekst

Właściciel chce limitu meczów: gracz może stoczyć 25 pojedynków, energia odnawia się z czasem, a można ją też kupić
albo dostać za reklamę (2 za obejrzenie). `docs/01-koncepcja.md` wymieniał „energię czy limit meczów” wśród rzeczy,
których gra świadomie nie robi. Punkty rankingu się sumują ([ADR 0011](0011-ranking-punktowy-roczny.md)), więc kto
zagra więcej meczów, może zdobyć więcej punktów, i kupiona energia pośrednio pomaga w rankingu.

## Decyzja

- **Koszt:** 1 energia za szybki mecz z człowiekiem, wspólna pula dla Momentu i Szału. Bot (także ten z kolejki),
  wyzwania, mecze w grupie, turniej i trening są darmowe.
- **Pojemność i odnawianie:** 25, nowy gracz zaczyna z pełną. Jedna wraca co 20 minut, od zera do pełna w 8 h 20 min.
- **Pobranie:** na starcie odliczania, gdy obaj gracze potwierdzili gotowość. Szukanie rywala i mecz, który przepadł
  wcześniej, nic nie kosztują. Wyjście w trakcie meczu nie zwraca energii.
- **Bez energii** nie ma wejścia do kolejki rankingowej.
- **Reklama:** 2 energii, najwyżej 5 reklam dziennie.
- **Zakup:** jeden pakiet, 25 energii za 4,99 zł, najwyżej 1 dziennie.
- Energia z reklam i pakietu może przekroczyć 25; odnawianie wtedy stoi.
- **Dzienny limit reklam i pakietów ogranicza przewagę kupowaną za pieniądze.** Nie usuwa jej: to świadome odstępstwo
  od zasady „nigdy przewagi”, z górną granicą. Energia nie wpływa na przebieg pojedynku.
- **Kolejność:** najpierw energia z odnawianiem, znacznik i kartka w menu, potem reklama, na końcu zakup.
  Reklamę i zakup potwierdza serwer ([ADR 0004](0004-platnosci-sklepy-i-reklamy-ssv.md)).
- **Limit włącza ustawienie serwera** `--runtime.env ENERGY=on`. Lokalnie jest włączony. Testerzy dostają go dopiero
  razem z reklamą za energię, bo wcześniej mogliby tylko czekać, a to zaburzyłoby pomiar retencji.

## Rozważane opcje

- **Limit tylko na mecze rankingowe** (wybrana): gracz bez energii nadal ma w co grać.
- **Limit na wszystkie mecze** (odrzucona): blokowałby grę ze znajomymi i trening.
- **Energia bez dziennego limitu dokupowania** (odrzucona): miejsce w rankingu można by kupować bez końca.
- **Mecze za dokupioną energię bez punktów** (odrzucona): dwa rodzaje meczów w jednej kolejce są niejasne dla gracza.
- **Zapis energii w kliencie** (odrzucona): gracz mógłby ją sobie dopisać.

## Konsekwencje

- Serwer: `server/src/energy.ts`, RPC `get_energy`, sprawdzenie przy wejściu do kolejki i opłata w pętli meczu.
  Kolejka drużynowa Nakamy jest zamknięta, bo prowadzi do tych samych meczów i omijałaby sprawdzenie.
- **Storage zapisuje tylko serwer.** Nakama domyślnie pozwala graczowi tworzyć własne rekordy, więc nowe konto mogło
  wpisać sobie dowolną energię. Zapis i kasowanie storage przez klienta są odrzucane.
- Gracz z ostatnią energią może stać w dwóch kolejkach naraz. Mecz, na który mu nie starczy, przepada, a rywal wraca
  do kolejki i nie płaci.
- Gdy baza nie zapisze opłaty, mecz odbywa się bez niej.
- Nowe dane gracza: liczba energii i czas. Znikają razem z kontem.
- Usunięcie konta daje pełną energię, ale kasuje punkty rankingu.
- Klient: znacznik przy awatarze i kartka „Energy”. Na serwerze bez limitu znacznik jest ukryty.
- Do zrobienia: reklama nagradzana (konto AdMob, zgoda, potwierdzenie na serwerze; trzeba sprawdzić, czy Nakama
  zweryfikuje podpis Google), zakup (`in_app_purchase`, produkt w Google Play), włączenie limitu w `deploy/`.

## Dotknięte dokumenty

- `docs/01-koncepcja.md`: zasada uczciwości i lista rzeczy, których gra nie robi.
- `docs/02-architektura.md`: sekcja o energii i zapis storage.
- `docs/03-monetyzacja.md`: zasada nadrzędna, źródła, ceny, reklamy nagradzane.
- `docs/04-roadmapa.md`: kolejność reklamy i zakupu energii.
- `CLAUDE.md`, `AGENTS.md`, `README.md`: zasada uczciwości, mapa plików, status.
