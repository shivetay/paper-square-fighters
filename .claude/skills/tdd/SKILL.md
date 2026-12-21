---
name: tdd
description: >
  Test-first red → green loop for Paper Square Fighters: `node:test` for the server rules and match
  loop, `flutter test` for the Dart client. Use when building or fixing game logic (board, cell
  choice, Moment grading, schedule, match loop, bot, clock sync), when a bug needs a regression
  test, or when the owner mentions TDD or red-green.
---

# TDD

One slice at a time: one failing test at an agreed seam, the least code that turns it green, repeat.

## The test harnesses

- **Server (source of truth).** Tests live in `server/test/<nazwa>.test.ts` (`node:test` +
  `node:assert/strict`), compiled by `tsconfig.test.json`. Run all: `cd server && npm test`.
  One file: `npx tsc -p tsconfig.test.json && node --test build-test/test/<nazwa>.test.js`.
  After green also run `npm run build`: the Nakama bundle (tsc + esbuild) must still build.
- **Prototype.** `node --test prototype/match.test.mjs` after `node prototype/build.mjs`; it runs
  the server's rules in the browser match flow.
- **Client.** Tests live in `client/test/<nazwa>_test.dart` (`package:flutter_test`). Run
  `flutter test` (one file: `flutter test test/<nazwa>_test.dart`) and `flutter analyze` in
  `client/`. Widget tests observe what the player sees (`find.text`, painted state through public
  APIs), never private fields.
- Test names and assertion messages in Polish. Copy the structure of a nearby test
  (`server/test/moment.test.ts`, `server/test/board.test.ts`).
- At the end run only what the diff touches (step "Check" in `implement`).

## Seams

A **seam** is the public interface a test observes:

- `board.ts` / `board.dart`: board setup, frontier, auto-growth cell choice, attack cell choice,
  cut-off cells, knockout;
- `moment.ts` / `moment.dart`: grading an offset (PERFEKT / DOBRZE / OK / PUDŁO / FALSTART),
  resolving a Moment, the seeded Moment schedule;
- `frenzy.ts` / `frenzy.dart`: resolving one tick of Szał taps (alternating order, seeded first side),
  overtime only on a tie, bot tap rate;
- the match loop in `match.ts` driven through its handlers with a stub dispatcher and fake ticks
  (taps in, opcodes out), when a ticket needs it;
- `NakamaService` clock-sync maths, as a pure function, never a live socket in a unit test.

Test only at seams agreed with the owner during grilling or `to-spec`.

## Rules of the loop

- **Red first.** Write the test, run it, see it fail for the reason you expect. A test that passes
  before the code exists proves nothing.
- **Green with the least code.** No speculative features, no code for the next test.
- **Both languages, same cases.** A rule change gets the same cases in `server/test` and
  `client/test`, with the same inputs and expected outputs, until the shared JSON case file
  (`/shared/board-cases.json`, planned in `docs/02-architektura.md`) exists; then add the case
  there instead.
- **Determinism is a test, not a hope.** For anything seeded (Moment schedule, bot), run it twice
  with the same seed and `assert` equal results; run with another seed and check they differ where
  they should. Same board state and same taps ⇒ same cells and same result. The match loop takes
  time from ticks and timestamps passed in, never from a wall clock or `Math.random()` inside the
  rule functions.
- **Timing at the edges.** Grade windows get boundary cases: exactly 40, 41, 100, 101, 200, 201 ms,
  early taps and the FALSTART threshold, late and missing taps, both players with the same grade.
- **Expected values come from an independent source**: a worked example, a number from the ticket,
  an ADR or `docs/01-koncepcja.md`, a known-good literal. An assertion that recomputes the value
  the way the code does passes by construction.
- **Refactor after green**, during self-review, with the tests staying green.

## Smells in a test

- It breaks on a refactor that kept behaviour (coupled to internals).
- It asserts a constant against itself (tautology).
- It sleeps or reads the real clock: flaky by design. Pass time in.
- All tests written first, all code after (horizontal slicing): it tests the imagined shape,
  not the behaviour.
