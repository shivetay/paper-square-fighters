# ADR 0026: Znajomi i dodawanie ich do grup

- **Status:** przyjęty
- **Data:** 2026-12-23
- **Issue:** #22

## Kontekst

Do grupy wchodziło się tylko kodem ([ADR 0014](0014-grupy-graczy.md)), a listy znajomych nie było. Po pierwszych
grach z dwoma graczami właściciel chce w zakładce Groups zapraszać znajomych, widzieć ich listę i dodawać ich
do grup. ADR 0014 odrzucił zaproszenia po nicku, bo wymagają skrzynki i pozwalają zaczepiać obcych. Tutaj
wracamy do nich, z limitami i blokadą.

## Decyzja

- **Zaproszenie** po dokładnym nicku, bez wyszukiwarki i podpowiedzi. Wielkość liter bez znaczenia.
- **Odpowiedź:** „Accept”, „Decline” albo „Block”. Zaproszenie w obie strony od razu daje znajomość.
- **Blokada:** kolejne zaproszenia od tego gracza nie docierają, a serwer mu o tym nie mówi. Zdejmuje ją
  zaproszenie go przez blokującego.
- **Limity:** 50 znajomych, 20 wysłanych i 50 otrzymanych zaproszeń bez odpowiedzi.
- **Dodanie do grupy:** od razu, bez pytania, bo gracz przyjął już znajomość i może wyjść. Dodaje każdy członek,
  ale tylko własnych znajomych. Limity z ADR 0014 zostają: 10 graczy w grupie, 5 grup na gracza.
- **Informacja o zaproszeniu:** liczba na przycisku „Groups” w menu, odświeżana przy wejściu do menu. Push to #24.
- **Ekran Groups** od góry: „Create group”, grupy, zaproszenia, „Invite friend” i znajomi, „Join with code”.
- **Relacja:** uzupełnia [ADR 0014](0014-grupy-graczy.md) i zmienia z niego odrzucenie zaproszeń po nicku.
  Wejście kodem zostaje.

## Rozważane opcje

- **Osobny kod znajomego** (odrzucona): drugi kod obok kodu grupy myli, a nick jest już unikalny.
- **Zgoda na każde dodanie do grupy** (odrzucona): druga skrzynka zaproszeń dla ludzi, którzy już się znają.
- **Dodaje tylko właściciel** (odrzucona): każdy członek i tak może wysłać kod.

## Konsekwencje

- Serwer: `server/src/friends.ts`, RPC `list_friends`, `update_friends` i `add_group_friend`. Relacje trzyma Nakama.
- Wbudowane dodawanie, usuwanie, blokowanie i import znajomych jest zamknięte. Wcześniej było otwarte.
- Nowe dane gracza: znajomi, zaproszenia i blokady. Widzą je tylko obie strony, a blokadę tylko serwer. Znikają
  razem z kontem. Powiadomienia, które Nakama przy tym zapisuje, serwer od razu kasuje, bo zawierają nazwę gracza.
- Zaproszenie zdradza, czy nick istnieje. To samo pokazuje już zmiana nicku.
- Usunięty z grupy może wrócić, jeśli doda go znajomy, który w niej jest. Właściciel może usunąć go ponownie.
- Dwie relacje zapisane w tej samej chwili kolidują w bazie Nakamy, więc serwer ponawia zapis.
- Aplikacja na starszym serwerze pokazuje grupy, a zamiast znajomych komunikat o błędzie.
- Status online, wyzwania (#80) i bilans (#25) zostają na później.

## Dotknięte dokumenty

- `docs/02-architektura.md`: sekcja „Grupy, znajomi i wyzwania”, struktura repo.
- `docs/04-roadmapa.md`: etap 3.
- `docs/adr/0014-grupy-graczy.md`: status.
- `AGENTS.md`, `README.md`: mapa plików, status.
