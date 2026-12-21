# Praca z AI: który skill kiedy

Mapa przepływu pracy agentów (Claude Code, Cursor) w Paper Square Fighters. Zasady są w `CLAUDE.md`,
skille w `.claude/skills/`. Tu jest tylko odpowiedź na pytanie „od czego zacząć”.

## Główna ścieżka: ticket → PR

1. **Ticket na GitHubie** → agent uruchamia `implement`, a ten zaczyna od `grilling`: czyta issue,
   kod, `docs/` i ADR-y, a potem zadaje pytania w rundach. Przy każdym pytaniu podaje rekomendację,
   a „tak” ją akceptuje. Zawsze jest co najmniej jedna runda. Kod powstaje dopiero po potwierdzeniu.
2. **Ustalenia** trafiają do komentarza w issue. Decyzje trudne do odwrócenia albo zmieniające
   projekt gry dostają ADR (`adr`) w `docs/adr/`, a skill aktualizuje dotknięty dokument w `docs/`.
3. **Kod test-first** (`tdd`): zasady w `server/src` z testem w `server/test`, port w Dart z testem
   w `client/test`. Potem tylko kroki dotknięte zmianą (tabela „Weryfikacja” w `CLAUDE.md`), review
   bezpieczeństwa (`security-review`) i PR.
4. **Stos gałęzi** scalasz od góry: najpierw odbity PR do gałęzi bazowej, potem bazową do `main`.

## Większy pomysł: rozmowa → specyfikacja → tickety

1. `/grill-me`: wywiad o pomyśle, aż wszystkie decyzje będą ustalone (ADR-y po drodze).
2. `/to-spec`: specyfikacja jako issue na GitHubie (synteza, bez nowego wywiadu).
3. `/to-tickets`: rozbicie na pionowe plasterki jako sub-issues z „Blokowane przez”.
   Pokazuje rozbicie do akceptacji, zanim cokolwiek opublikuje.
4. Każdy ticket osobno przez `implement`, najlepiej w świeżej sesji.

## Pozostałe

| Skill | Kiedy |
|---|---|
| `/handoff` | Przekazanie pracy innej sesji, narzędziu albo człowiekowi |
| `writing-for-agents` | Zmiana skilli, `CLAUDE.md`, `AGENTS.md`, `.cursor/` albo tego pliku |
| `security-review`, `pvp-anti-cheat`, `user-data-privacy` | Bezpieczeństwo (`CLAUDE.md`) |
| skille gamedev | Wczytują się same przy pasującym zadaniu (tabela w `CLAUDE.md`) |

Skille z `/` na początku wywołujesz ręcznie. Pozostałe agent wczytuje sam, gdy pasują do zadania.

## Źródła prawdy

- **Decyzja:** ADR w `docs/adr/`. **Specyfikacja gry:** `docs/` (idzie za ADR-ami).
  **Stan gry:** kod na `main` i `README.md`.
- **Zasady gry w kodzie:** `server/src/board.ts` i `moment.ts`; port w Dart musi się z nimi zgadzać.
