# ADR 0014: Grupy graczy z własnym rankingiem

- **Status:** przyjęty, uzupełniony przez [ADR 0026](0026-znajomi.md) (zaproszenia po nicku) i [ADR 0034](0034-dodatkowe-miejsca-w-grupie.md) (dodatkowe miejsca)
- **Data:** 2026-12-22
- **Issue:** #79, #80, #81

## Kontekst

Etap 3 roadmapy zakładał listę znajomych i wyzwania przez link. Właściciel chce, żeby gracze zakładali własne
grupy, wyzywali się w nich i mieli ranking tylko dla grupy. Znajomych w grze jeszcze nie ma, push też nie,
a wyzwania nie dają punktów ([ADR 0011](0011-ranking-punktowy-roczny.md)). Wbudowane API grup Nakamy było
otwarte: zmodyfikowany klient mógł założyć grupę z dowolną nazwą.

## Decyzja

Grupa pokazuje tylko graczy i wyniki. Bez czatu.

**Grupy (#79)**

- **Wejście kodem**, od razu, bez zatwierdzania. Kod ma 8 znaków bez 0/O i 1/I, pokazywany jako `K7QX-2MPA`.
- **Limity:** 10 członków w grupie, 5 grup na gracza.
- **Właściciel** zmienia nazwę i kod, usuwa członków i kasuje grupę. Gdy odejdzie albo usunie konto, grupę
  przejmuje członek z najdłuższym stażem. Pusta grupa znika.
- **Usunięcie członka zmienia kod**, bo stary usunięty zna.
- **Nazwa:** 3–20 znaków (litery, także polskie, cyfry, spacja, `-`, `_`), filtr wulgaryzmów jak przy nicku. Nazwy
  mogą się powtarzać.
- **Widoczność:** grupę, kod i członków widzą tylko członkowie. Bez wyszukiwarki.
- **Wszystko robi serwer**, przez własne RPC. Wbudowane API grup i czatu jest zamknięte.

**Wyzwania w grupie (#80)**

- Tylko do członka, który jest online i nie gra. Kartka „Accept / Decline” przez 30 s; push zostaje w #24.
- Jedno aktywne wyzwanie na gracza, po odmowie albo braku odpowiedzi 30 s przerwy do tej samej osoby.
- Po „Accept” od razu odliczanie. Kto nie wejdzie w 10 s: mecz przepada bez punktów. Wyjście w trakcie to walkower.
- Do meczu wejdą tylko dwaj wskazani gracze. RPC `create_challenge`, które wpuszcza każdego, znika.

**Ranking grupy (#81)**

- Liczą się tylko wyzwania rzucone w tej grupie i mecze jej turniejów ([ADR 0015](0015-turniej-w-grupie.md)). Nie zmieniają rankingu globalnego.
- Punkty 3/1/0, osobno Moment i Szał, zerowanie raz w roku, jak w ADR 0011.
- Ta sama para dostaje punkty najwyżej za 5 meczów na dobę, osobno w każdej grupie i trybie.
- Odejście z grupy, usunięcie z niej i usunięcie konta kasuje punkty; po powrocie gracz zaczyna od 0. Limit pary
  przy tym się nie zeruje.
- Tabelę widzą tylko członkowie. Mecz z flagą autoklikera nie daje punktów nikomu.

## Rozważane opcje

- **Najpierw lista znajomych, potem grupy** (odrzucona): dwa mechanizmy zapraszania na start. #22 zostaje na później.
- **Zaproszenie po nicku** (odrzucona): wymaga skrzynki zaproszeń i pozwala zaczepiać obcych.
- **Mecze z kolejki liczone do rankingu grupy** (odrzucona): jeden mecz zmieniałby kilka tabel naraz.
- **Limit pary 3 jak w rankingu globalnym** (odrzucona): w małej grupie szybko się wyczerpuje.
- **Limit prób kodu** (odrzucona): 8 losowych znaków to 40 bitów, a nowe konto i tak omija limit na gracza.

## Konsekwencje

- Grupa to grupa Nakamy: jej `name` to kod (unikalność pilnuje baza), nazwa od gracza jest w `metadata.name`.
- Nakama kasuje grupy usuwanego właściciela, więc `delete_account` najpierw wychodzi ze wszystkich grup.
- Klucz członkostwa w Nakamie zawiera czas wejścia: dwa wejścia w tej samej chwili się wykluczają i serwer je ponawia.
- Punkty grupy leżą w storage serwera, nie w leaderboardzie Nakamy: leaderboard może czytać każdy gracz.
- Członkowie widzą swoje nicki i `userId`; identyfikator konta Google zostaje na serwerze.
- Ustawiane mecze kolegów w grupie są możliwe; limit pary tylko je ogranicza. Nie wpływają na ranking globalny.

## Dotknięte dokumenty

- `docs/02-architektura.md`: sekcja „Grupy, znajomi i wyzwania”, struktura repo.
- `docs/04-roadmapa.md`: etap 3.
