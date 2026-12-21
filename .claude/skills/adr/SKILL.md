---
name: adr
description: >
  Records a settled decision as an ADR in `docs/adr/` and updates the design docs it touches. Use
  after grilling settles a hard-to-reverse or design-changing decision (game rules, timing numbers,
  ranking, architecture, network protocol, security, anti-cheat, monetization, rules of work), when
  a decision replaces an older ADR, or when the owner asks for an ADR.
---

# ADR

An **ADR** (Architecture Decision Record) is the source of truth for one decision: what was
decided, why, and what it changes. The design docs (`docs/0X-*.md`) follow the ADRs; the code
follows the docs. Whether something already *is* in the game is still decided by the code on `main`.

ADRs live in `docs/adr/`, are written in Polish and contain no personal data.

## Steps

1. **Number it.** List `docs/adr/`, take the next free four-digit number (the first ADR is `0001`;
   create the folder and its `README.md` index when they do not exist yet). File name:
   `NNNN-krotki-tytul.md` (kebab-case, no Polish characters).
2. **Write it** from the template below. Status `przyjęty` only when the owner confirmed the
   decision; otherwise `proponowany`. Fill "Rozważane opcje" with the options the grilling actually
   weighed, including the rejected ones and why.
3. **Supersede, never delete.** When the new ADR replaces an older one, change only the old one's
   status line to `zastąpiony przez [ADR NNNN](NNNN-....md)`. An accepted ADR's body stays as it
   was written.
4. **Update the design docs.** For every document listed under "Dotknięte dokumenty"
   (`docs/01-koncepcja.md`, `docs/02-architektura.md`, `docs/03-monetyzacja.md`,
   `docs/04-roadmapa.md`, `docs/05-konkurencja.md`, `README.md`):
   - make the smallest edit that brings the document in line with the decision, in its own style,
     with a link `([ADR NNNN](adr/NNNN-krotki-tytul.md))` next to the changed text;
   - a changed number (grade window, growth rate, Moment timing, board size) changes everywhere it
     is written: grep the docs for the old value;
   - describe something as already in the game (`README.md` "Status", `04-roadmapa.md` ✅) only
     once the code is on `main`.
5. **Index it.** Add a row to `docs/adr/README.md` (number, title, status, issue).
6. **Ship it with the change.** ADR and doc edits go in the same branch and PR as the code they
   decide. A decision with no code yet goes in its own `docs/...` branch and PR.

Done when: the ADR file exists, every affected document links to it, no document still states the
old decision, and the index row is there.

## Template

```markdown
# ADR NNNN: <tytuł decyzji>

- **Status:** proponowany | przyjęty | zastąpiony przez [ADR NNNN](NNNN-....md)
- **Data:** RRRR-MM-DD
- **Issue:** #N (albo „brak”)

## Kontekst

Jaki problem albo pytanie wymusiło decyzję. Fakty z kodu i dokumentacji, z linkami.

## Decyzja

Co ustalono, w trybie oznajmującym („PERFEKT to odchylenie do 40 ms”). Liczby dokładnie.

## Rozważane opcje

- **Opcja A** (wybrana): dlaczego.
- **Opcja B**: dlaczego odrzucona.

## Konsekwencje

Co się zmienia w grze, kodzie (serwer, klient, prototyp), protokole, danych graczy
i bezpieczeństwie; co staje się trudniejsze; co trzeba zrobić dalej (tickety).

## Dotknięte dokumenty

- `docs/0X-....md`: co w nim zmieniono.
```
