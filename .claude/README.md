# .claude/

Konfiguracja Claude Code i skilli AI dla tego repo.

| Ścieżka | Rola |
|---|---|
| `CLAUDE.md` | Routing agentów i modeli (główne zasady są w rootowym `CLAUDE.md`) |
| `agents/` | Agenci pomocniczy: `implementer`, `issue-triage` |
| `skills/` | Skille wczytywane przy pasującym zadaniu (praca z AI, bezpieczeństwo, gamedev) |
| `launch.json` | Podgląd wersji web klienta w Claude Code (serwuje `client/build/web`) |

Przy sprzeczności skill ↔ `CLAUDE.md` w rootcie wygrywa rootowy `CLAUDE.md`.
Mapa kodu: rootowy `AGENTS.md`.
