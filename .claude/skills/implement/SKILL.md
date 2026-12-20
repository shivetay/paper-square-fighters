---
name: implement
description: >
  Takes a GitHub issue from first read to an open, watched PR: grilling, branch, test-first code,
  checks, security review, PR. Use when asked to do, take or fix an issue or ticket ("zrób #12",
  "weź ticket"), or to build a spec's tickets.
---

# Implement

## Steps

1. **Fetch the issue** (GitHub MCP `issue_read` or `gh issue view`: body and comments) and state
   its number and title. When the reference is ambiguous, ask which issue.
2. **Grill.** Call the Skill tool with "grilling". Continue only once its frontier is empty, the
   owner confirmed, the "Ustalenia" comment is on the issue and the ADRs are written.
3. **Branch** from the current `origin/main`, or from the unmerged branch the work builds on, with a
   descriptive name (`feat/...`, `fix/...`, `docs/...`; rules in `CLAUDE.md`). A session that came
   with a random branch name works on the descriptive one.
4. **Map the change across layers.** The rules live twice: `server/src/board.ts` and
   `server/src/moment.ts` are the source of truth, `client/lib/game/board.dart` and
   `client/lib/game/moment.dart` are their Dart port for offline training, and `prototype/` inlines
   the server's TS. A rule change touches all three; a protocol change (opcode, payload, RPC)
   touches `server/src/match.ts` / `main.ts`, `client/lib/net/nakama_service.dart` and
   `docs/02-architektura.md` together. For every value the client sends, name the server check
   that validates it (`pvp-anti-cheat`); when none exists, adding it is part of this ticket.
5. **Build test-first** at the seams agreed in the grilling: call the Skill tool with "tdd".
   A decision that surfaces mid-build (a new mechanic, a number nobody settled) stops the build:
   grill that one question, then continue.
6. **Check** only what the diff touches:
   - docs only (`*.md`, `docs/`, skills): no tests;
   - `server/src`: `cd server && npm test && npm run build`, then `node prototype/build.mjs` and
     `node --test prototype/match.test.mjs` (the prototype inlines the server rules);
   - `prototype/` only: `node prototype/build.mjs` and `node --test prototype/match.test.mjs`;
   - `client/`: `flutter analyze` and `flutter test` in `client/`;
   - match loop, protocol or `nakama_service.dart`: also a running server
     (`powershell -File server/run-local.ps1` or `docker compose up`) and
     `dart run tool/online_smoke.dart` in `client/`.
   Read the output, not the exit code. When a tool cannot run here (no Flutter SDK, no server), say
   so in the summary and in the PR, and list what ran and what was skipped. Gdy powstanie CI, its
   result replaces the local list as the gate.
7. **Update docs**: `README.md` "Status" and `docs/04-roadmapa.md` after a stage; ADRs and design
   docs through the `adr` skill; `README.md` "Struktura repozytorium" or the structure section of
   `docs/02-architektura.md` when a key file appears.
8. **Review your own diff**: security first with the `security-review` skill (and `/security-review`
   when the diff touches `server/src/match.ts`, `main.ts`, RPCs, opcodes, `nakama_service.dart`,
   auth, keys, `docker-compose.yml` or `run-local.ps1`), then correctness, determinism, parity
   between the TS and Dart rules, tests and style.
9. **Ship**: small Polish commits, push, PR to `main` (to the parent branch when step 3 branched off
   an unmerged branch; retarget to `main` once the parent is merged) with a Polish player-facing
   title ending with the GitHub issue number in parentheses, e.g. "Moment: zmyłka w połowie
   zaciskania (#14)". `Closes #N` only when the merge fully closes the issue. In the PR body list
   what was checked and what was not. Subscribe to the PR and work every review comment (and,
   gdy powstanie CI, every CI failure) with new commits on the same branch.

Done when: the PR is open, every check from step 6 passed or its skip is explained in the PR, and
the PR is watched.
