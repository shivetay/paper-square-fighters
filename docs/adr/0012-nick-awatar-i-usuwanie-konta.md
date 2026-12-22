# ADR 0012: Nick, awatar i usuwanie konta

- **Status:** przyjęty
- **Data:** 2026-12-21
- **Issue:** #13

## Kontekst

Konto urządzenia było nowe przy każdym uruchomieniu aplikacji, więc punkty rankingu
([ADR 0011](0011-ranking-punktowy-roczny.md)) przepadały po zamknięciu gry. Ranking pokazywał nazwę
konta nadaną przez Nakamę, a awatar nie był zapisywany. Sklepy i RODO wymagają ścieżki usunięcia konta.

## Decyzja

- **Konto jest trwałe.** Losowy identyfikator (128 bitów) leży w Keychain / Keystore
  (`flutter_secure_storage`). W przeglądarce, używanej tylko do testów, konto jest nowe przy każdym uruchomieniu.
- **Nick na start jest losowy**, np. `InkFox4821`. Gracz zmienia go w profilu.
- **Zasady nicku:** 3–16 znaków, litery bez polskich znaków, cyfry i `_`; unikalny bez względu na wielkość
  liter; filtr wulgaryzmów po polsku i angielsku; zmiana raz na 7 dni, pierwsza od razu.
- **Nick i awatar zapisuje tylko serwer**, przez RPC `update_profile`. Wbudowane `UpdateAccount` i
  `DeleteAccount` Nakamy oraz logowanie inne niż kontem urządzenia są odrzucane, bo omijają filtr albo czyszczenie danych.
  Odrzucane jest też dopinanie i odpinanie sposobów logowania (`Link*`, `Unlink*`); Google obsługują osobne RPC ([ADR 0013](0013-powiazanie-konta-z-google.md)).
- **Usuwanie konta** jest w ustawieniach, po dwóch potwierdzeniach (RPC `delete_account`). Usuwa konto,
  storage gracza, rekordy tablic i historię par (`ranking_pairs`). Nie da się go cofnąć, a nick jest od razu wolny.
  Mecz rankingowy, który kończy się po usunięciu konta, nie zapisuje jego danych; rywal dostaje swoje punkty.

## Rozważane opcje

- **Nick przy pierwszym uruchomieniu** (odrzucona): opóźnia pierwszy mecz.
- **Nicki nieunikalne z numerem** (odrzucona): trudniej znaleźć znajomego i odróżnić graczy w rankingu.
- **Dowolnie częsta zmiana nicku** (odrzucona): ułatwia podszywanie się i ucieczkę przed zgłoszeniami.

## Konsekwencje

- Nazwa konta w Nakamie to nick małymi literami (unikalność pilnuje baza), a pisownia gracza jest w `displayName`.
- Rekord tablicy trzyma nazwę z chwili zapisu punktów, więc klient dobiera aktualne nicki po `userId`.
- Widoczność: nick i awatar widzi każdy gracz; czas ostatniej zmiany nicku tylko serwer.
- Android nie robi kopii zapasowej aplikacji (`allowBackup="false"`): klucz z Keystore nie przenosi się na nowy
  telefon. Bez powiązania z Google ([ADR 0013](0013-powiazanie-konta-z-google.md)) odinstalowanie gry na Androidzie
  oznacza utratę konta.
- Każde nowe miejsce z danymi gracza musi trafić do `delete_account`.
- Lista wulgaryzmów (`server/src/profile.ts`) jest krótka i wymaga uzupełniania po testach z graczami.

## Dotknięte dokumenty

- `docs/02-architektura.md`: sekcja „Konta”.
- `docs/04-roadmapa.md`: etap 2 (konto, nick, logowanie Google na Androidzie), etap 3.
