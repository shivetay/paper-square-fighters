---
name: to-spec
description: Turn a grilled conversation into a spec published as a GitHub issue.
disable-model-invocation: true
---

# To spec

Synthesize what the conversation already settled into a spec. Run no new interview: when a gap
shows up while writing, stop and call the Skill tool with "grilling" for that gap only.

## Steps

1. **Read the ground.** The code the feature touches (`README.md` "Struktura repozytorium",
   `docs/02-architektura.md`), the design docs and the ADRs in `docs/adr/` for the area. Use the
   project's own words: Moment, PERFEKT / DOBRZE / OK / PUDŁO / FALSTART, granica, wzrost
   automatyczny, atak, nokaut, Finał, tryb Moment / Szał, ligi (`docs/01-koncepcja.md`,
   `server/src/moment.ts`, `server/src/board.ts`).
2. **Propose the test seams.** A **seam** is the public boundary the tests observe: a rules module
   (`board`, `moment`), the match loop driven through its handlers, never a widget's internals.
   Prefer existing seams and the highest one possible; the ideal number is one. Give each seam one
   line on what it catches and what it misses, and confirm them with the owner.
3. **Draft the spec** from the template, in Polish, and show it to the owner.
4. **Publish after approval** as a GitHub issue in `shivetay/paper-square-fighters`. Use only labels
   that already exist in the repo. Post the issue link in the chat.

Done when: the issue exists, every decision in it is either in the spec or linked to an ADR, and
every seam was confirmed.

## Template

```markdown
## Problem

Problem z perspektywy gracza.

## Rozwiązanie

Rozwiązanie z perspektywy gracza.

## Historyjki gracza

1. Jako <gracz w szybkim meczu / gracz w treningu offline / wyzywający znajomego>, chcę <funkcja>, żeby <korzyść>.
(Długa lista, wszystkie przypadki: pierwsze uruchomienie, mecz z botem, wysoki ping, rozłączenie, remis i Finał, nokaut, leworęczni.)

## Decyzje implementacyjne

- Moduły do zbudowania lub zmiany i ich interfejsy (bez ścieżek plików i kodu: szybko się starzeją).
- Zmiany zasad: serwer (źródło prawdy), port w Dart, prototyp.
- Zmiany protokołu: opcody, treść wiadomości, RPC, dane w storage i leaderboardach Nakamy.
- Linki do ADR-ów: `docs/adr/NNNN-...md`.

## Decyzje testowe

- Szwy testowe (uzgodnione) i co każdy łapie.
- Determinizm: ten sam seed → ten sam harmonogram Momentów i ta sama plansza.
- Te same przypadki w testach serwera i klienta.
- Wzór: podobne istniejące testy w `server/test/` i `client/test/`.

## Bezpieczeństwo

Co klient może wysłać, a czego nie; co liczy albo weryfikuje serwer; wpływ na ranking. „Nie dotyczy”, gdy nie dotyczy.

## Poza zakresem

## Uwagi
```
