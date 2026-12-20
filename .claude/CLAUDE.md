# Claude Code: routing modeli (Paper Square Fighters)

Główne reguły projektu są w `CLAUDE.md` w katalogu głównym. Ten plik mówi tylko,
**którego agenta i modelu** używać.

## Tabela routingu

| Zadanie | Agent | Model | Uwagi |
| --- | --- | --- | --- |
| Analiza issue, triage, etykiety | `issue-triage` | `haiku` | Bez edycji kodu |
| Aktualizacja `docs/`, statusy, podsumowania PR | `issue-triage` | `haiku` | Krótkie diffy dokumentacji |
| Feature, bugfix, refactor, konflikty merge | `implementer` | `opus` | Kod klienta, serwera, testy |
| Niepewne albo mieszane (docs + kod) | `implementer` | `opus` | Gdy wchodzi logika gry albo sieć |
| Grillowanie ticketu albo pomysłu | sesja główna | — | Rozmowa z właścicielem, skill `grilling` |
| ADR i aktualizacja `docs/` | `issue-triage` | `haiku` | Skill `adr`, gdy decyzja już zapadła |

## Zasady

1. **Domyślnie lekki model** (`issue-triage`), jeśli nie trzeba zmieniać kodu.
2. **Silny model** (`implementer`) przy każdej zmianie w `server/`, `client/`, `prototype/`
   albo przy konfliktach merge.
3. Nie uruchamiaj `implementer` do samego czytania issue albo aktualizacji dokumentacji.
4. Nie uruchamiaj `issue-triage` do implementacji ani napraw błędów.

Agenci: `.claude/agents/issue-triage.md`, `.claude/agents/implementer.md`.
