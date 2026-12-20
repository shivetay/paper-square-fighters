# Review w Paper Square Fighters (Cursor Bugbot)

Zasady review są wspólne dla Cursora i Claude Code. Źródłem prawdy są `CLAUDE.md` (sekcje
„Bezpieczeństwo” i „Review”) oraz skille w `.claude/skills/`: `security-review/SKILL.md`
(lista kontrolna i wagi uwag), `pvp-anti-cheat/SKILL.md` i `user-data-privacy/SKILL.md`.
Przeczytaj je przed review. Gdy ten plik i `CLAUDE.md` się różnią, wygrywa `CLAUDE.md`.

## Kolejność

1. **Bezpieczeństwo najpierw.** Czy zmiana pozwala graczowi wpłynąć na wynik, ranking albo planszę
   inaczej niż jednym tapem w Momencie, albo ujawnia dane lub sekrety?
2. Potem poprawność, zgodność zasad w TS (`server/src`) i Dart (`client/lib/game`), determinizm,
   testy, na końcu styl.

## Wagi uwag

- 🔴 **Krytyczne (blokuje merge):** sekret w repo (klucz serwera produkcji, klucz HTTP runtime,
  hasło konsoli lub bazy); klient wybierający kratkę albo zgłaszający wynik; ranking zapisywany
  przez RPC z danymi od klienta; tap przyjęty bez walidacji (typ, Moment, jeden tap, czas);
  handler Nakamy jako funkcja anonimowa (serwer nie wystartuje); tokeny albo dane osobowe w logach.
- 🟠 **Ważne (poprawić przed merge):** zmiana zasad w TS bez zmiany portu w Dart i testów; brak
  limitu częstotliwości wiadomości; mecz z botem wpływający na ranking; zależność bez przypiętej
  wersji; nowe dane o graczu bez opisu w PR.
- 🟡 **Drobne:** reszta.

Każdą uwagę 🔴/🟠 opisz konkretnie: plik i linia, scenariusz nadużycia (np. „klient wysyła
`TAP` z `at` równym `perfectAt` po otrzymaniu `MOMENT_RESULT` przeciwnika”) i propozycja
poprawki. Nie zgłaszaj hipotez bez śladu w kodzie.

## Na co patrzeć szczególnie

- `server/src/match.ts`: walidacja opcode'ów, okno wiarygodności `at`, jeden tap na Moment,
  rozłączenia, walkower, strona gracza przydzielana przez serwer.
- `server/src/main.ts`: RPC walidują wejście; nikt nie wybiera przeciwnika ani wyniku.
- `client/lib/net/`: tylko publiczny klucz serwera, brak logowania tokenów i treści wiadomości.
- `docker-compose.yml`, `server/run-local.ps1`: hasła tylko lokalne, porty konsoli nie dla świata.

Odpowiadaj po polsku, jak w reszcie projektu.
